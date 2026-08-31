// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const String emailAttachmentTempDirectoryName = 'email_attachments';
const String emailEncryptionKeyTempDirectoryName = 'email_encryption_keys';
const String attachmentShareTempDirectoryName = 'attachment_shares';
const String chatHistoryExportTempDirectoryName = 'chat_history_exports';
const String contactExportTempDirectoryName = 'contact_exports';
const String attachmentStorageDirectoryName = 'attachments';
const String composerAttachmentStagingDirectoryName = 'composer_staging';
const String composerAttachmentCommittedDirectoryName = 'composer_committed';
const String retainedEmailAttachmentDirectoryName = 'retained_email';
const String xmppEncryptedUploadTempDirectoryName = 'xmpp_encrypted_uploads';

Future<Directory> appOwnedAttachmentRootDirectory() async {
  final supportDirectory = await getApplicationSupportDirectory();
  return Directory(
    p.join(supportDirectory.path, attachmentStorageDirectoryName),
  );
}

Future<Directory> appOwnedTemporaryDirectory(
  String directoryName, {
  String? childDirectoryName,
}) async {
  final normalizedName = normalizeAppOwnedPathSegment(directoryName);
  final normalizedChildName = childDirectoryName == null
      ? null
      : normalizeAppOwnedPathSegment(childDirectoryName);
  final tempDirectory = await getTemporaryDirectory();
  final pathSegments = <String>[
    tempDirectory.path,
    normalizedName,
    ?normalizedChildName,
  ];
  return Directory(p.joinAll(pathSegments));
}

Future<Directory> appOwnedAttachmentStorageDirectory(
  String directoryName, {
  String? childDirectoryName,
}) async {
  final normalizedName = normalizeAppOwnedPathSegment(directoryName);
  final normalizedChildName = childDirectoryName == null
      ? null
      : normalizeAppOwnedPathSegment(childDirectoryName);
  final rootDirectory = await appOwnedAttachmentRootDirectory();
  final pathSegments = <String>[
    rootDirectory.path,
    normalizedName,
    ?normalizedChildName,
  ];
  final directory = Directory(p.joinAll(pathSegments));
  return directory.create(recursive: true);
}

String normalizeAttachmentStoragePrefix(String prefix) {
  const fallback = 'shared';
  const replacement = '_';
  final sanitizer = RegExp(r'[^a-zA-Z0-9_-]');
  final trimmed = prefix.trim();
  if (trimmed.isEmpty) {
    return fallback;
  }
  return trimmed.replaceAll(sanitizer, replacement);
}

String normalizeAppOwnedPathSegment(String pathSegment) {
  final trimmed = pathSegment.trim();
  if (trimmed.isEmpty ||
      trimmed == '.' ||
      trimmed == '..' ||
      p.basename(trimmed) != trimmed) {
    throw ArgumentError.value(
      pathSegment,
      'pathSegment',
      'Expected a single path segment.',
    );
  }
  return trimmed;
}

String? tryNormalizeAppOwnedPathSegment(String? pathSegment) {
  final trimmed = pathSegment?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  try {
    return normalizeAppOwnedPathSegment(trimmed);
  } on ArgumentError {
    return null;
  }
}

bool appOwnedPathsMatch({
  required String expectedPath,
  required String actualPath,
}) {
  final normalizedExpected = _normalizeAbsolutePath(expectedPath);
  final normalizedActual = _normalizeAbsolutePath(actualPath);
  if (normalizedExpected == null || normalizedActual == null) {
    return false;
  }
  return p.equals(normalizedExpected, normalizedActual);
}

bool appOwnedPathIsChildOf({
  required String rootPath,
  required String candidatePath,
}) {
  final normalizedRoot = _normalizeAbsolutePath(rootPath);
  final normalizedCandidate = _normalizeAbsolutePath(candidatePath);
  if (normalizedRoot == null || normalizedCandidate == null) {
    return false;
  }
  return p.isWithin(normalizedRoot, normalizedCandidate);
}

Future<bool> deleteAppOwnedDirectoryTree({
  required Directory directory,
  required String expectedPath,
}) async {
  if (!appOwnedPathsMatch(
    expectedPath: expectedPath,
    actualPath: directory.path,
  )) {
    return false;
  }
  final normalizedPath = _normalizeAbsolutePath(expectedPath);
  if (normalizedPath == null) {
    return false;
  }
  final entityType = await FileSystemEntity.type(
    normalizedPath,
    followLinks: false,
  );
  if (entityType == FileSystemEntityType.notFound) {
    return true;
  }
  if (entityType != FileSystemEntityType.directory) {
    return false;
  }
  final rootDirectory = Directory(normalizedPath);
  await _deleteAppOwnedDirectoryContents(
    directory: rootDirectory,
    rootPath: normalizedPath,
  );
  await rootDirectory.delete();
  return true;
}

Future<bool> deleteAppOwnedFile({
  required File file,
  required String expectedPath,
}) async {
  if (!appOwnedPathsMatch(expectedPath: expectedPath, actualPath: file.path)) {
    return false;
  }
  final normalizedPath = _normalizeAbsolutePath(expectedPath);
  if (normalizedPath == null) {
    return false;
  }
  final entityType = await FileSystemEntity.type(
    normalizedPath,
    followLinks: false,
  );
  switch (entityType) {
    case FileSystemEntityType.notFound:
      return true;
    case FileSystemEntityType.file:
      await File(normalizedPath).delete();
      return true;
    case FileSystemEntityType.link:
      await Link(normalizedPath).delete();
      return true;
    case FileSystemEntityType.directory:
    case FileSystemEntityType.unixDomainSock:
    case FileSystemEntityType.pipe:
      return false;
  }
  return false;
}

Future<void> _deleteAppOwnedDirectoryContents({
  required Directory directory,
  required String rootPath,
}) async {
  await for (final entity in directory.list(followLinks: false)) {
    final entityPath = _normalizeAbsolutePath(entity.path);
    if (entityPath == null ||
        !appOwnedPathIsChildOf(rootPath: rootPath, candidatePath: entityPath)) {
      throw StateError('Refusing to delete unexpected path: ${entity.path}');
    }
    final entityType = await FileSystemEntity.type(
      entityPath,
      followLinks: false,
    );
    switch (entityType) {
      case FileSystemEntityType.notFound:
        continue;
      case FileSystemEntityType.file:
        await File(entityPath).delete();
      case FileSystemEntityType.link:
        await Link(entityPath).delete();
      case FileSystemEntityType.directory:
        final childDirectory = Directory(entityPath);
        await _deleteAppOwnedDirectoryContents(
          directory: childDirectory,
          rootPath: rootPath,
        );
        await childDirectory.delete();
      case FileSystemEntityType.unixDomainSock:
      case FileSystemEntityType.pipe:
        throw StateError(
          'Refusing to delete unsupported filesystem entity: $entityPath',
        );
    }
  }
}

String? _normalizeAbsolutePath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty || !p.isAbsolute(trimmed)) {
    return null;
  }
  return p.normalize(trimmed);
}

final class InMemoryStorage implements Storage {
  final Map<String, dynamic> _values = <String, dynamic>{};
  bool _closed = false;

  @override
  Future<void> clear() async {
    if (_closed) {
      return;
    }
    _values.clear();
  }

  @override
  Future<void> close() async {
    _values.clear();
    _closed = true;
  }

  @override
  Future<void> delete(String key) async {
    if (_closed) {
      return;
    }
    _values.remove(key);
  }

  @override
  dynamic read(String key) {
    if (_closed) {
      return null;
    }
    return _values[key];
  }

  @override
  Future<void> write(String key, dynamic value) async {
    if (_closed) {
      return;
    }
    _values[key] = value;
  }
}
