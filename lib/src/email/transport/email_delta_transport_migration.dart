// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/email/transport/email_delta_transport.dart';

final class EmailDeltaStorageRelocationCancelledException implements Exception {
  const EmailDeltaStorageRelocationCancelledException();
}

extension ReleasedDeltaStorageMigration on EmailDeltaTransport {
  static const _relocationFileName = 'axichat-storage-relocation.json';
  static final _releasedStorageMigrations = AsyncQueue();

  static Future<bool> isComplete(Directory accountsDirectory) async {
    final marker = File(p.join(accountsDirectory.path, _relocationFileName));
    if (!await marker.exists()) return true;
    final manifest = jsonDecode(await marker.readAsString());
    return manifest is Map<String, dynamic> &&
        manifest['version'] == 1 &&
        manifest['completed'] == true;
  }

  Future<void> _stageReleasedAccount(String prefix, String passphrase) =>
      _releasedStorageMigrations.run(() async {
        final source = await _deltaDatabaseFile(prefix);
        if (!await source.exists()) return;
        final destination = await _accountsDirectory(prefix);
        final lock = await File(
          '${source.path}.accounts-staging.lock',
        ).open(mode: FileMode.append);
        try {
          await lock.lock();
          await _copyReleasedAccount(source, destination, passphrase);
        } finally {
          await lock.close();
        }
      });

  Future<void> _copyReleasedAccount(
    File source,
    Directory destination,
    String passphrase,
  ) async {
    final staging = Directory('${source.path}.accounts-staging');
    await _discardReleasedStaging(staging);
    if (await destination.exists()) {
      if (await File(p.join(destination.path, _relocationFileName)).exists()) {
        return;
      }
      if (!await destination.list().isEmpty) {
        final accounts = await _delta.createAccounts(
          directory: destination.path,
        );
        try {
          if ((await accounts.accountIds()).isNotEmpty) return;
        } finally {
          await accounts.dispose();
        }
      }
      final retained = Directory('${source.path}.accounts-empty');
      if (await FileSystemEntity.type(retained.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Retained email account storage already exists',
          retained.path,
        );
      }
      await destination.rename(retained.path);
    }
    await staging.create();
    try {
      final copy = File(p.join(staging.path, 'email.db'));
      await _copyVerifiedFile(source, copy);
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final sidecar = File('${source.path}$suffix');
        if (await sidecar.exists()) {
          await _copyVerifiedFile(sidecar, File('${copy.path}$suffix'));
        }
      }
      final sourceBlobs = Directory('${source.path}-blobs');
      if (await FileSystemEntity.type(sourceBlobs.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw FileSystemException(
          'Email attachment storage is unavailable',
          sourceBlobs.path,
        );
      }
      final copiedBlobs = Directory('${copy.path}-blobs');
      final blobs = <String, String>{};
      await copiedBlobs.create();
      await for (final entity in sourceBlobs.list(
        recursive: true,
        followLinks: false,
      )) {
        final relative = p.relative(entity.path, from: sourceBlobs.path);
        final target = p.join(copiedBlobs.path, relative);
        if (entity is Directory) {
          await Directory(target).create(recursive: true);
        } else if (entity is File) {
          await File(target).parent.create(recursive: true);
          blobs[relative] = await _copyVerifiedFile(entity, File(target));
        } else {
          throw FileSystemException(
            'Unsupported email attachment entry',
            entity.path,
          );
        }
      }
      final original = await _delta.createContext(databasePath: copy.path);
      late final String signature;
      try {
        await original.open(passphrase: passphrase);
        signature = await _storageSignature(original, passphrase);
      } finally {
        await original.close();
      }
      final stagedAccounts = Directory(p.join(staging.path, 'accounts'));
      final accounts = await _delta.createAccounts(
        directory: stagedAccounts.path,
      );
      late final String relativeBlobDirectory;
      try {
        final accountId = await accounts.migrateAccount(copy.path);
        if (accountId != DeltaAccountDefaults.singleContextId) {
          throw StateError(
            'Released email account identity changed during migration',
          );
        }
        final context = accounts.contextFor(accountId);
        try {
          await context.open(passphrase: passphrase);
          await _validateStorageSignature(context, signature, passphrase);
          final blobDirectory = context.blobDirectoryPath;
          if (!p.isWithin(stagedAccounts.path, blobDirectory)) {
            throw StateError(
              'Migrated attachments are outside the account storage',
            );
          }
          relativeBlobDirectory = p.relative(
            blobDirectory,
            from: stagedAccounts.path,
          );
          await _validateMigratedBlobs(blobDirectory, blobs);
        } finally {
          await context.close();
        }
      } finally {
        await accounts.dispose();
      }
      await File(
        p.join(stagedAccounts.path, _relocationFileName),
      ).writeAsString(
        jsonEncode({
          'version': 1,
          'sourceDatabase': source.absolute.path,
          'blobDirectory': relativeBlobDirectory,
          'blobs': blobs,
          'signature': signature,
          'completed': false,
        }),
        flush: true,
      );
      await stagedAccounts.rename(destination.path);
    } finally {
      await _discardReleasedStaging(staging);
    }
  }

  static Future<void> _discardReleasedStaging(Directory staging) async {
    if (!await deleteAppOwnedDirectoryTree(
      directory: staging,
      expectedPath: staging.path,
    )) {
      throw FileSystemException(
        'Unsafe email migration staging path',
        staging.path,
      );
    }
  }

  Future<void> _finishReleasedAccountRelocation(
    String prefix,
    String passphrase,
    DeltaAccountsHandle accounts,
  ) async {
    final directory = await _accountsDirectory(prefix);
    final marker = File(p.join(directory.path, _relocationFileName));
    if (!await marker.exists()) return;
    final manifest =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    if (manifest['version'] != 1) {
      throw StateError('Unsupported email storage relocation version');
    }
    if (manifest['completed'] == true) return;
    final source = await _deltaDatabaseFile(prefix);
    if (manifest['sourceDatabase'] != source.absolute.path) {
      throw StateError(
        'Email storage relocation belongs to a different database',
      );
    }
    final ids = await accounts.accountIds();
    if (ids.length != 1 || ids.single != DeltaAccountDefaults.singleContextId) {
      throw StateError(
        'Email storage relocation has inconsistent account ownership',
      );
    }
    final blobs = Map<String, String>.from(manifest['blobs'] as Map);
    final context = accounts.contextFor(DeltaAccountDefaults.singleContextId);
    late final String blobDirectory;
    try {
      await context.open(passphrase: passphrase);
      await _validateStorageSignature(
        context,
        manifest['signature'] as String,
        passphrase,
      );
      blobDirectory = context.blobDirectoryPath;
      if (!p.isWithin(directory.path, blobDirectory) ||
          p.relative(blobDirectory, from: directory.path) !=
              manifest['blobDirectory']) {
        throw StateError(
          'Email storage relocation attachment directory changed',
        );
      }
      await _validateMigratedBlobs(blobDirectory, blobs);
    } finally {
      await context.close();
    }
    final paths = <String, String>{
      for (final relative in blobs.keys)
        p.join('${source.absolute.path}-blobs', relative): p.join(
          blobDirectory,
          relative,
        ),
    };
    final handler = _storageRelocationHandler;
    if (handler != null) {
      await handler(prefix, paths);
    } else {
      await _trackDatabaseOperation(() async {
        final database = await _databaseBuilder();
        await database.relocateFileMetadataPaths(paths);
      });
    }
    final completed = File('${marker.path}.completed');
    await completed.writeAsString(
      jsonEncode({...manifest, 'completed': true}),
      flush: true,
    );
    await completed.rename(marker.path);
  }

  static Future<String> _storageSignature(
    DeltaContextHandle context,
    String passphrase,
  ) async => Hmac(sha256, utf8.encode(passphrase))
      .convert(
        utf8.encode(
          jsonEncode({
            'purpose': 'axichat-email-storage-relocation-v1',
            'address': await context.getConfig(_deltaConfigKeyAddress),
            'configured': context.isConfigured,
            'maxMessageId': await context.maxMessageId(),
          }),
        ),
      )
      .toString();

  static Future<void> _validateStorageSignature(
    DeltaContextHandle context,
    String expected,
    String passphrase,
  ) async {
    final actual = await _storageSignature(context, passphrase);
    if (actual != expected) {
      throw StateError('Migrated email database failed validation');
    }
  }

  static Future<String> _copyVerifiedFile(File source, File target) async {
    if (await FileSystemEntity.type(source.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException(
        'Email storage must be a regular file',
        source.path,
      );
    }
    final digest = await sha256.bind(source.openRead()).first;
    await source.copy(target.path);
    final copiedFile = await target.open(mode: FileMode.append);
    try {
      await copiedFile.flush();
    } finally {
      await copiedFile.close();
    }
    if (await sha256.bind(target.openRead()).first != digest ||
        await sha256.bind(source.openRead()).first != digest) {
      throw FileSystemException(
        'Email storage changed while being copied',
        source.path,
      );
    }
    return digest.toString();
  }

  static Future<void> _validateMigratedBlobs(
    String directory,
    Map<String, String> blobs,
  ) async {
    for (final entry in blobs.entries) {
      final path = p.join(directory, entry.key);
      if (p.isAbsolute(entry.key) ||
          !p.isWithin(directory, path) ||
          await FileSystemEntity.type(path, followLinks: false) !=
              FileSystemEntityType.file ||
          (await sha256.bind(File(path).openRead()).first).toString() !=
              entry.value) {
        throw FileSystemException(
          'Migrated email attachment failed validation',
          path,
        );
      }
    }
  }
}
