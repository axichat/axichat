// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';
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
        final Object? decoded = jsonDecode(value.substring(_prefix.length));
        if (decoded
            case {
              'databasePrefix': final String databasePrefix,
              'area': final String areaName,
              'segments': final List<Object?> segments,
            }
            when decoded.length == 3 &&
                segments.every((part) => part is String)) {
          final area = AppOwnedStorageArea.values
              .where((area) => area.name == areaName)
              .singleOrNull;
          if (area != null) {
            final reference = AppOwnedFileReference.portable(
              databasePrefix: databasePrefix,
              area: area,
              segments: segments.cast<String>(),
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
  static final _log = Logger('AppOwnedFileScope');
  static final _sessionDirectory = RegExp(
    r'^session_[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  static final _avatarDirectory = RegExp(r'^[0-9a-f]{32}$');
  static final _avatarFile = RegExp(r'^[0-9a-f]{64}\.enc$');

  late final String _avatarScope = avatarAccountScope(databasePrefix);
  late final List<(AppOwnedStorageArea, List<String>)> _areaPrefixes = [
    for (final area in AppOwnedStorageArea.values)
      (area, p.split(p.relative(_areaRoot(area), from: root.path))),
  ];

  static String avatarAccountScope(String databasePrefix) => sha256
      .convert(utf8.encode('db:$databasePrefix'))
      .toString()
      .substring(0, 32);

  static String releasedAvatarAccountScope(String principalJid) {
    final principal = validatedBareAddress(principalJid);
    if (principal == null) {
      throw const FormatException('Invalid storage owner.');
    }
    return sha256
        .convert(utf8.encode('jid:$principal'))
        .toString()
        .substring(0, 32);
  }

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
      _avatarScope,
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

  Set<String> releasedStorageAliases(
    String value, {
    required String principalJid,
  }) {
    final location = _releasedLocation(
      AppOwnedFileReference.decode(value),
      principalJid: principalJid,
    );
    return {
      ...storageAliases(value),
      if (location != null) ...storageAliases(location.source),
    };
  }

  static bool _matchesPrefix(
    List<String> parts,
    int index,
    List<String> prefix,
  ) {
    for (var offset = 0; offset < prefix.length; offset++) {
      if (parts[index + offset] != prefix[offset]) return false;
    }
    return true;
  }

  ({String source, AppOwnedFileReference destination})? _releasedLocation(
    AppOwnedFileReference reference, {
    required String principalJid,
  }) {
    final path = reference.legacyPath;
    if (path == null || p.split(path).contains('..')) return null;
    final direct = referenceForPath(path);
    if (direct != null) {
      return (source: _portablePath(direct)!, destination: direct);
    }
    final parts = p.split(p.normalize(path));
    final candidates = <({String source, AppOwnedFileReference destination})>[];
    final legacyAvatarScope = releasedAvatarAccountScope(principalJid);
    void addCandidate(
      List<String> source,
      AppOwnedStorageArea area,
      List<String> segments,
    ) {
      if (segments.isEmpty ||
          !segments.every(AppOwnedFileReference._validSegment)) {
        return;
      }
      candidates.add((
        source: p.joinAll([root.path, ...source]),
        destination: AppOwnedFileReference.portable(
          databasePrefix: databasePrefix,
          area: area,
          segments: segments,
        ),
      ));
    }

    for (var index = 0; index < parts.length; index++) {
      for (final (area, prefix) in _areaPrefixes) {
        if (parts.length <= index + prefix.length) continue;
        if (!_matchesPrefix(parts, index, prefix)) continue;
        final segments = parts.sublist(index + prefix.length);
        addCandidate([...prefix, ...segments], area, segments);
      }
      if (parts[index] == 'attachments' &&
          parts.length > index + 2 &&
          _sessionDirectory.hasMatch(parts[index + 1])) {
        final session = parts[index + 1];
        final segments = parts.sublist(index + 2);
        addCandidate(
          ['attachments', session, ...segments],
          AppOwnedStorageArea.attachments,
          ['released_sessions', session, ...segments],
        );
      }
      if (parts.length == index + 5 &&
          parts[index] == 'avatars' &&
          parts[index + 1] == 'v2' &&
          parts[index + 2] == legacyAvatarScope &&
          _avatarDirectory.hasMatch(parts[index + 3]) &&
          _avatarFile.hasMatch(parts[index + 4])) {
        final segments = parts.sublist(index + 3);
        addCandidate(
          ['avatars', 'v2', legacyAvatarScope, ...segments],
          AppOwnedStorageArea.avatars,
          segments,
        );
      }
    }
    return candidates.length == 1 ? candidates.single : null;
  }

  Future<AppOwnedFileLocation> resolveReleasedReference(
    AppOwnedFileReference reference, {
    required String principalJid,
  }) async {
    final location = _releasedLocation(reference, principalJid: principalJid);
    final path = location?.source;
    return AppOwnedFileLocation(
      reference: reference,
      path: path != null && await _safeFilePath(path, allowMissing: false)
          ? path
          : null,
    );
  }

  Future<AppOwnedFileReference> migrateReleasedReference(
    String value, {
    required String principalJid,
  }) async {
    final reference = AppOwnedFileReference.decode(value);
    if (reference.isPortable || reference.legacyPath == null) return reference;
    final location = _releasedLocation(reference, principalJid: principalJid);
    if (location == null ||
        !await _safeFilePath(location.source, allowMissing: false)) {
      return reference;
    }
    if (p.equals(location.source, _portablePath(location.destination)!)) {
      return location.destination;
    }
    try {
      return await _copyReleasedFile(location.source, location.destination);
    } on FileSystemException catch (error) {
      _log.fine(
        'Released file is unavailable for migration.',
        error.runtimeType,
      );
      return reference;
    }
  }

  Future<AppOwnedFileReference> _copyReleasedFile(
    String sourcePath,
    AppOwnedFileReference destination,
  ) async {
    final source = File(sourcePath);
    final digest = (await sha256.bind(source.openRead()).first).toString();
    final segments = destination.segments!;
    final targetReference = AppOwnedFileReference.portable(
      databasePrefix: databasePrefix,
      area: destination.area!,
      segments: [
        ...segments.take(segments.length - 1),
        destination.area == AppOwnedStorageArea.avatars
            ? 'released_$digest.enc'
            : '$digest${p.extension(sourcePath)}',
      ],
    );
    final target = File(_portablePath(targetReference)!);
    if (!await _safeFilePath(target.path, allowMissing: true)) {
      throw const FileSystemException('Unsafe file migration destination.');
    }
    await target.parent.create(recursive: true);
    if (!await _safeFilePath(target.path, allowMissing: true)) {
      throw const FileSystemException('Unsafe file migration destination.');
    }
    Future<bool> existingTargetMatches() async {
      final type = await FileSystemEntity.type(target.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) return false;
      if (!await _safeFilePath(target.path, allowMissing: false) ||
          (await sha256.bind(target.openRead()).first).toString() != digest) {
        throw const FileSystemException(
          'Conflicting file migration destination.',
        );
      }
      return true;
    }

    if (await existingTargetMatches()) return targetReference;
    final staging = await target.parent.createTemp('.released-file-');
    final copy = File(p.join(staging.path, 'payload'));
    try {
      await source.copy(copy.path);
      final handle = await copy.open(mode: FileMode.append);
      try {
        await handle.flush();
      } finally {
        await handle.close();
      }
      if (!await _safeFilePath(sourcePath, allowMissing: false) ||
          (await sha256.bind(copy.openRead()).first).toString() != digest ||
          (await sha256.bind(source.openRead()).first).toString() != digest) {
        throw const FileSystemException(
          'Released file changed during migration.',
        );
      }
      if (!await existingTargetMatches()) await copy.rename(target.path);
      if (!await existingTargetMatches()) {
        throw const FileSystemException('File migration did not complete.');
      }
      return targetReference;
    } finally {
      try {
        if (await FileSystemEntity.type(staging.path, followLinks: false) ==
            FileSystemEntityType.directory) {
          if (await FileSystemEntity.type(copy.path, followLinks: false) ==
              FileSystemEntityType.file) {
            await copy.delete();
          }
          await staging.delete();
        }
      } on FileSystemException {
        _log.fine('File migration staging data could not be removed.');
      }
    }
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
    return AppOwnedFileLocation(
      reference: reference,
      path: await _safeFilePath(path, allowMissing: true) ? path : null,
    );
  }

  Future<bool> _safeFilePath(String path, {required bool allowMissing}) async {
    if (!p.isWithin(root.path, path)) return false;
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
          return false;
        }
      }
      return allowMissing ||
          await FileSystemEntity.type(path, followLinks: false) ==
              FileSystemEntityType.file;
    } on FileSystemException {
      return false;
    }
  }
}
