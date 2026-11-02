// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

enum AppOwnedStorageArea {
  attachments,
  emailAccounts,
  emailRetained,
  releasedEmailBlobs,
  avatars,
}

final class AppOwnedFileReference {
  const AppOwnedFileReference.legacy(this.storageValue)
    : databasePrefix = null,
      area = null,
      segments = null;

  const AppOwnedFileReference._(
    this.storageValue,
    this.databasePrefix,
    this.area,
    this.segments,
  );

  static const _prefix = 'axichat-file:v1:';

  factory AppOwnedFileReference.portable({
    required String databasePrefix,
    required AppOwnedStorageArea area,
    required List<String> segments,
  }) {
    if (!_validDatabasePrefix(databasePrefix) ||
        segments.isEmpty ||
        !segments.every(_validSegment)) {
      throw const FormatException('Invalid app-owned file reference.');
    }
    final relative = List<String>.unmodifiable(segments);
    return AppOwnedFileReference._(
      '$_prefix${jsonEncode({'databasePrefix': databasePrefix, 'area': area.name, 'segments': relative})}',
      databasePrefix,
      area,
      relative,
    );
  }

  factory AppOwnedFileReference.decode(String value) {
    if (!value.startsWith('axichat-file:')) {
      return AppOwnedFileReference.legacy(value);
    }
    if (value.startsWith(_prefix)) {
      try {
        final decoded = jsonDecode(value.substring(_prefix.length));
        if (decoded is Map<String, dynamic> &&
            decoded.length == 3 &&
            decoded['databasePrefix'] is String &&
            decoded['segments'] is List &&
            (decoded['segments'] as List).every((part) => part is String)) {
          final area = AppOwnedStorageArea.values
              .where((area) => area.name == decoded['area'])
              .singleOrNull;
          if (area != null) {
            final reference = AppOwnedFileReference.portable(
              databasePrefix: decoded['databasePrefix'] as String,
              area: area,
              segments: List<String>.from(decoded['segments'] as List),
            );
            if (reference.storageValue == value) return reference;
          }
        }
      } on FormatException {
        return AppOwnedFileReference._(value, null, null, null);
      }
    }
    return AppOwnedFileReference._(value, null, null, null);
  }

  final String storageValue;
  final String? databasePrefix;
  final AppOwnedStorageArea? area;
  final List<String>? segments;

  bool get isPortable => area != null;

  String? get legacyPath =>
      !storageValue.startsWith('axichat-file:') &&
          p.isAbsolute(storageValue) &&
          !storageValue.contains('\u0000')
      ? storageValue
      : null;

  static bool _validDatabasePrefix(String value) =>
      value == value.trim() &&
      _validSegment(value) &&
      !value.contains('\\') &&
      !value.contains(':') &&
      p.windows.rootPrefix(value).isEmpty;

  static bool _validSegment(String value) =>
      value.isNotEmpty &&
      value != '.' &&
      value != '..' &&
      !value.contains('/') &&
      !value.contains('\u0000') &&
      (p.style != p.Style.windows ||
          (!value.contains('\\') && !value.contains(':')));

  @override
  bool operator ==(Object other) =>
      other is AppOwnedFileReference && storageValue == other.storageValue;

  @override
  int get hashCode => storageValue.hashCode;
}

final class AppOwnedFileLocation {
  const AppOwnedFileLocation({required this.reference, required this.path});

  factory AppOwnedFileLocation.fromStorage(String value) {
    final reference = AppOwnedFileReference.decode(value);
    return AppOwnedFileLocation(
      reference: reference,
      path: reference.legacyPath,
    );
  }

  final AppOwnedFileReference reference;
  final String? path;

  @override
  bool operator ==(Object other) =>
      other is AppOwnedFileLocation &&
      reference == other.reference &&
      path == other.path;

  @override
  int get hashCode => Object.hash(reference, path);
}

final class AppOwnedFileScope {
  AppOwnedFileScope({required this.databasePrefix, required Directory root})
    : root = Directory(p.normalize(root.path)) {
    if (!p.isAbsolute(root.path) ||
        !AppOwnedFileReference._validDatabasePrefix(databasePrefix)) {
      throw const FormatException('Invalid database storage scope.');
    }
  }

  final String databasePrefix;
  final Directory root;

  static String avatarAccountScope(String databasePrefix) => sha256
      .convert(utf8.encode('db:$databasePrefix'))
      .toString()
      .substring(0, 32);

  String _areaRoot(AppOwnedStorageArea area) => switch (area) {
    AppOwnedStorageArea.attachments => p.join(
      root.path,
      'attachments',
      databasePrefix,
    ),
    AppOwnedStorageArea.emailAccounts => p.join(
      root.path,
      '${databasePrefix}_email.axichat.drift.accounts',
    ),
    AppOwnedStorageArea.emailRetained => p.join(
      root.path,
      '${databasePrefix}_email.axichat.drift.accounts-released',
    ),
    AppOwnedStorageArea.releasedEmailBlobs => p.join(
      root.path,
      '${databasePrefix}_email.axichat.drift-blobs',
    ),
    AppOwnedStorageArea.avatars => p.join(
      root.path,
      'avatars',
      'v2',
      avatarAccountScope(databasePrefix),
    ),
  };

  AppOwnedFileReference? referenceForPath(String path) {
    if (!p.isAbsolute(path) || p.split(path).contains('..')) return null;
    final normalized = p.normalize(path);
    for (final area in AppOwnedStorageArea.values) {
      final areaRoot = _areaRoot(area);
      if (!p.isWithin(areaRoot, normalized)) continue;
      final segments = p.split(p.relative(normalized, from: areaRoot));
      if (!segments.every(AppOwnedFileReference._validSegment)) return null;
      return AppOwnedFileReference.portable(
        databasePrefix: databasePrefix,
        area: area,
        segments: segments,
      );
    }
    return null;
  }

  String? _portablePath(AppOwnedFileReference reference) {
    if (!reference.isPortable || reference.databasePrefix != databasePrefix) {
      return null;
    }
    final area = reference.area;
    final segments = reference.segments;
    if (area == null || segments == null) return null;
    final areaRoot = _areaRoot(area);
    final path = p.joinAll([areaRoot, ...segments]);
    return p.isWithin(areaRoot, path) ? path : null;
  }

  Set<String> storageAliases(String value) {
    final reference = AppOwnedFileReference.decode(value);
    final path = reference.isPortable
        ? _portablePath(reference)
        : reference.legacyPath;
    if (path == null) return {value};
    final portable = referenceForPath(path);
    if (portable == null) return {value};
    return {value, path, portable.storageValue};
  }

  bool pathsMatch(String left, String right) =>
      storageAliases(left).intersection(storageAliases(right)).isNotEmpty;

  Future<AppOwnedFileReference> referenceForStorage(String value) async {
    final reference = AppOwnedFileReference.decode(value);
    final legacyPath = reference.legacyPath;
    if (legacyPath == null) return reference;
    final portable = referenceForPath(legacyPath);
    if (portable == null || (await resolve(portable)).path == null) {
      return reference;
    }
    return portable;
  }

  Future<AppOwnedFileLocation> resolve(AppOwnedFileReference reference) async {
    final AppOwnedFileReference? portable;
    if (reference.isPortable) {
      portable = reference;
    } else {
      final legacyPath = reference.legacyPath;
      portable = legacyPath == null ? null : referenceForPath(legacyPath);
    }
    final path = portable == null ? null : _portablePath(portable);
    if (path == null) {
      return AppOwnedFileLocation(reference: reference, path: null);
    }
    try {
      final relative = p.split(p.relative(path, from: root.path));
      var current = root.path;
      for (final segment in relative) {
        current = p.join(current, segment);
        final type = await FileSystemEntity.type(current, followLinks: false);
        if (type == FileSystemEntityType.link ||
            (current != path &&
                type != FileSystemEntityType.directory &&
                type != FileSystemEntityType.notFound) ||
            (current == path &&
                type != FileSystemEntityType.file &&
                type != FileSystemEntityType.notFound)) {
          return AppOwnedFileLocation(reference: reference, path: null);
        }
      }
      return AppOwnedFileLocation(reference: reference, path: path);
    } on FileSystemException {
      return AppOwnedFileLocation(reference: reference, path: null);
    }
  }
}
