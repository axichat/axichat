// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/email/transport/email_delta_transport.dart';

final class EmailDeltaStorageRelocationCancelledException implements Exception {
  const EmailDeltaStorageRelocationCancelledException();
}

enum EmailDeltaStorageRelocationException implements Exception {
  invalidManifest,
  unsupportedVersion,
  wrongDatabase,
}

extension ReleasedDeltaStorageMigration on EmailDeltaTransport {
  static const _relocationFileName = 'axichat-storage-relocation.json';
  static final _releasedStorageMigrations = AsyncQueue();

  static Future<bool> isComplete(
    Directory accountsDirectory, {
    required File sourceDatabase,
  }) async {
    try {
      final manifest = await _readReleasedRelocationManifest(
        accountsDirectory,
        sourceDatabase,
      );
      if (manifest == null) {
        return await FileSystemEntity.type(
              sourceDatabase.path,
              followLinks: false,
            ) ==
            FileSystemEntityType.notFound;
      }
      return manifest['completed'] == true;
    } on EmailDeltaStorageRelocationException {
      return false;
    } on FileSystemException {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> _readReleasedRelocationManifest(
    Directory accountsDirectory,
    File sourceDatabase,
  ) async {
    if (!p.equals(
      accountsDirectory.absolute.path,
      '${sourceDatabase.absolute.path}.accounts',
    )) {
      throw EmailDeltaStorageRelocationException.wrongDatabase;
    }
    final directoryType = await FileSystemEntity.type(
      accountsDirectory.path,
      followLinks: false,
    );
    if (directoryType != FileSystemEntityType.directory &&
        directoryType != FileSystemEntityType.notFound) {
      throw EmailDeltaStorageRelocationException.invalidManifest;
    }
    final marker = File(p.join(accountsDirectory.path, _relocationFileName));
    final markerType = await FileSystemEntity.type(
      marker.path,
      followLinks: false,
    );
    if (markerType == FileSystemEntityType.notFound) return null;
    if (markerType != FileSystemEntityType.file) {
      throw EmailDeltaStorageRelocationException.invalidManifest;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(await marker.readAsString());
    } on FormatException {
      throw EmailDeltaStorageRelocationException.invalidManifest;
    }
    if (decoded is! Map<String, dynamic> || decoded['completed'] is! bool) {
      throw EmailDeltaStorageRelocationException.invalidManifest;
    }
    if (decoded['version'] is! int || decoded['version'] != 1) {
      throw EmailDeltaStorageRelocationException.unsupportedVersion;
    }
    final recordedSource = decoded['sourceDatabase'];
    if (recordedSource is! String ||
        !p.isAbsolute(recordedSource) ||
        recordedSource.contains('\u0000') ||
        p.split(recordedSource).contains('..') ||
        p.basename(recordedSource) !=
            p.basename(sourceDatabase.absolute.path)) {
      throw EmailDeltaStorageRelocationException.wrongDatabase;
    }
    return decoded;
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
    final destinationType = await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );
    if (destinationType != FileSystemEntityType.notFound &&
        destinationType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Email account storage must be a directory',
        destination.path,
      );
    }
    Directory? retained;
    Directory? retainedFilesSource;
    if (destinationType == FileSystemEntityType.directory) {
      if (await _readReleasedRelocationManifest(destination, source) != null) {
        return;
      }
      retained = Directory(
        '${source.path}.accounts-${await destination.list().isEmpty ? 'empty' : 'released'}',
      );
      if (await FileSystemEntity.type(retained.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Retained email account storage already exists',
          retained.path,
        );
      }
      if (retained.path == '${source.path}.accounts-released') {
        retainedFilesSource = destination;
      }
    } else {
      final released = Directory('${source.path}.accounts-released');
      final releasedType = await FileSystemEntity.type(
        released.path,
        followLinks: false,
      );
      if (releasedType == FileSystemEntityType.directory) {
        retainedFilesSource = released;
      } else if (releasedType != FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Retained email account storage must be a directory',
          released.path,
        );
      }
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
      final retainedFiles = retainedFilesSource == null
          ? null
          : await _storageFileDigests(retainedFilesSource);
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
          'retainedAccountFiles': ?retainedFiles,
        }),
        flush: true,
      );
      if (retained != null) {
        await destination.rename(retained.path);
      }
      await stagedAccounts.rename(destination.path);
    } finally {
      await _discardReleasedStaging(staging);
    }
  }

  static Future<Map<String, String>> _storageFileDigests(
    Directory directory,
  ) async {
    final files = <String, String>{};
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) {
        files[p.relative(entity.path, from: directory.path)] =
            (await sha256.bind(entity.openRead()).first).toString();
      } else if (entity is! Directory) {
        throw FileSystemException(
          'Unsupported retained email storage entry',
          entity.path,
        );
      }
    }
    return files;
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
    final source = await _deltaDatabaseFile(prefix);
    final manifest = await _readReleasedRelocationManifest(directory, source);
    if (manifest == null || manifest['completed'] == true) return;
    final recordedSource = manifest['sourceDatabase'] as String;
    final signature = manifest['signature'];
    final relativeBlobDirectory = manifest['blobDirectory'];
    if (signature is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(signature) ||
        relativeBlobDirectory is! String ||
        !_validRelocationRelativePath(relativeBlobDirectory)) {
      throw EmailDeltaStorageRelocationException.invalidManifest;
    }
    final blobs = _readRelocationDigests(manifest['blobs']);
    final retainedFiles = manifest['retainedAccountFiles'];
    final retainedPaths = retainedFiles == null
        ? const <String, String>{}
        : _readRelocationDigests(retainedFiles);
    final ids = await accounts.accountIds();
    if (ids.length != 1 || ids.single != DeltaAccountDefaults.singleContextId) {
      throw EmailDeltaStorageRelocationException.wrongDatabase;
    }
    final context = accounts.contextFor(DeltaAccountDefaults.singleContextId);
    late final String blobDirectory;
    try {
      await context.open(passphrase: passphrase);
      await _validateStorageSignature(context, signature, passphrase);
      blobDirectory = context.blobDirectoryPath;
      if (!p.isWithin(directory.path, blobDirectory) ||
          p.relative(blobDirectory, from: directory.path) !=
              relativeBlobDirectory) {
        throw EmailDeltaStorageRelocationException.invalidManifest;
      }
      await _validateMigratedBlobs(blobDirectory, blobs);
    } finally {
      await context.close();
    }
    final retainedDirectory = '${source.absolute.path}.accounts-released';
    if (retainedFiles != null) {
      if (await FileSystemEntity.type(retainedDirectory, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw FileSystemException(
          'Retained email account storage is unavailable',
          retainedDirectory,
        );
      }
      await _validateMigratedBlobs(retainedDirectory, retainedPaths);
    }
    final paths = <String, String>{
      for (final relative in retainedPaths.keys)
        p.join('$recordedSource.accounts', relative): p.join(
          retainedDirectory,
          relative,
        ),
      for (final relative in retainedPaths.keys)
        p.join('$recordedSource.accounts-released', relative): p.join(
          retainedDirectory,
          relative,
        ),
      for (final relative in blobs.keys)
        p.join('$recordedSource-blobs', relative): p.join(
          blobDirectory,
          relative,
        ),
      for (final relative in blobs.keys)
        p.join('$recordedSource.accounts', relativeBlobDirectory, relative): p
            .join(blobDirectory, relative),
      for (final relative in retainedPaths.keys)
        p.join('${source.absolute.path}.accounts', relative): p.join(
          retainedDirectory,
          relative,
        ),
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

  static bool _validRelocationRelativePath(String value) =>
      value.isNotEmpty &&
      !p.isAbsolute(value) &&
      !value.contains('\u0000') &&
      p
          .split(value)
          .every(
            (segment) =>
                segment.isNotEmpty &&
                segment != '.' &&
                segment != '..' &&
                !segment.contains(':') &&
                p.windows.rootPrefix(segment).isEmpty,
          );

  static Map<String, String> _readRelocationDigests(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw EmailDeltaStorageRelocationException.invalidManifest;
    }
    final digests = <String, String>{};
    for (final entry in value.entries) {
      final digest = entry.value;
      if (!_validRelocationRelativePath(entry.key) ||
          digest is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
        throw EmailDeltaStorageRelocationException.invalidManifest;
      }
      digests[entry.key] = digest;
    }
    return digests;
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
      throw EmailDeltaStorageRelocationException.invalidManifest;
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
    if (await FileSystemEntity.type(directory, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw FileSystemException(
        'Migrated email storage is not a directory',
        directory,
      );
    }
    for (final entry in blobs.entries) {
      final path = p.join(directory, entry.key);
      if (!_validRelocationRelativePath(entry.key) ||
          !p.isWithin(directory, path)) {
        throw FileSystemException(
          'Invalid migrated email attachment path',
          path,
        );
      }
      var current = directory;
      for (final segment in p.split(entry.key)) {
        current = p.join(current, segment);
        final expectedType = current == path
            ? FileSystemEntityType.file
            : FileSystemEntityType.directory;
        if (await FileSystemEntity.type(current, followLinks: false) !=
            expectedType) {
          throw FileSystemException(
            'Unsafe migrated email attachment path',
            current,
          );
        }
      }
      if ((await sha256.bind(File(path).openRead()).first).toString() !=
          entry.value) {
        throw FileSystemException(
          'Migrated email attachment failed validation',
          path,
        );
      }
    }
  }
}
