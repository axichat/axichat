// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:ffi/ffi.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart' show getSaveLocation;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:posix/posix.dart' as posix;
import 'package:posix/src/stat/linux.dart' show LinuxStatStruct;
import 'package:posix/src/stat/mac.dart' show MacStatStruct;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

const int defaultExportPickerBytesMaxSize = 256 * 1024 * 1024;

enum ExportStage {
  selecting,
  reading,
  decoding,
  preparing,
  encoding,
  writing;

  String label(AppLocalizations l10n) => switch (this) {
    selecting => l10n.transferStageSelecting,
    reading => l10n.transferStageReading,
    decoding => l10n.transferStageDecoding,
    preparing => l10n.transferStagePreparing,
    encoding => l10n.transferStageEncoding,
    writing => l10n.transferStageWriting,
  };
}

enum ExportSaveOutcome { saved, cancelled, empty }

class ExportCancelledException implements Exception {
  const ExportCancelledException();
}

class ExportSaveResult {
  const ExportSaveResult(
    this.outcome, {
    this.filename,
    this.destination,
    String? requestedFilename,
  }) : _requestedFilename = requestedFilename;

  final ExportSaveOutcome outcome;
  final String? filename;
  final String? destination;
  final String? _requestedFilename;

  bool canOpenDestination(TargetPlatform platform, {bool folderOnly = false}) {
    final location = destination;
    if (outcome != ExportSaveOutcome.saved || location == null) return false;
    return switch (platform) {
      TargetPlatform.android =>
        !folderOnly && Uri.tryParse(location)?.scheme == 'content',
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => p.isAbsolute(location),
      TargetPlatform.iOS || TargetPlatform.fuchsia => false,
    };
  }

  Future<bool> openDestination(
    TargetPlatform platform, {
    bool folderOnly = false,
  }) async {
    final location = destination;
    if (location == null ||
        !canOpenDestination(platform, folderOnly: folderOnly)) {
      return false;
    }
    if (platform == TargetPlatform.android) {
      try {
        return await ExportDestination._channel.invokeMethod<bool>(
              'viewDocument',
              {'location': location, 'requestedFilename': _requestedFilename},
            ) ==
            true;
      } on PlatformException {
        return false;
      } on MissingPluginException {
        return false;
      }
    }
    if (!folderOnly && await _launchDestination(Uri.file(location))) {
      return true;
    }
    return _launchDestination(Uri.directory(p.dirname(location)));
  }

  Future<bool> _launchDestination(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

Future<ExportSaveResult> savePreparedExport({
  required String filename,
  required TargetPlatform platform,
  required Future<File?> Function(void Function(ExportStage, int?, int?) report)
  prepare,
  required String format,
  required AppLocalizations l10n,
  required NotificationService notifications,
  Future<bool> Function(String path)? confirmOverwrite,
  void Function(ExportStage stage, int? completed, int? total)? onProgress,
  Future<String?> Function(String filename, Uint8List? bytes)? pickExportPath,
  bool deleteSource = true,
  bool openFolderOnly = false,
}) async {
  onProgress?.call(ExportStage.selecting, null, null);
  final ExportDestination? destination;
  try {
    destination = await ExportDestination.select(
      filename: filename,
      platform: platform,
      pickExportPath: pickExportPath,
    );
  } on MissingPluginException {
    throw PlatformException(code: 'destination_unavailable');
  }
  if (destination == null) {
    return const ExportSaveResult(ExportSaveOutcome.cancelled);
  }
  final notificationId = notifications.beginTransferNotification(
    title: format,
    body: ExportStage.preparing.label(l10n),
    channelName: l10n.notificationChannelTransfers,
  );
  void report(ExportStage stage, int? completed, int? total) {
    onProgress?.call(stage, completed, total);
    notifications.updateTransferNotification(
      id: notificationId,
      title: format,
      body: total == null
          ? stage.label(l10n)
          : '${stage.label(l10n)} $completed/$total',
      completed: completed,
      total: total,
    );
  }

  File? source;
  var destinationLocation = destination.location;
  var written = false;
  try {
    report(ExportStage.preparing, null, null);
    source = await prepare(report);
    if (source == null) return const ExportSaveResult(ExportSaveOutcome.empty);
    final saved = await destination.write(
      source,
      confirmOverwrite: confirmOverwrite,
      onProgress: (completed, total) {
        report(ExportStage.writing, completed, total);
      },
    );
    destinationLocation = saved.location;
    written = true;
    final openLabel =
        !openFolderOnly &&
            platform == TargetPlatform.android &&
            Uri.tryParse(saved.location)?.scheme == 'content'
        ? l10n.commonOpen
        : null;
    notifications.completeTransferNotification(
      id: notificationId,
      title: l10n.transferSaved,
      filename: saved.filename,
      requestedFilename: filename,
      destination: saved.location,
      openLabel: openLabel,
      openFallback: openLabel == null
          ? null
          : l10n.transferOpenInFiles(saved.filename),
    );
    return ExportSaveResult(
      ExportSaveOutcome.saved,
      filename: saved.filename,
      destination: saved.location,
      requestedFilename: filename,
    );
  } on ExportCancelledException {
    return const ExportSaveResult(ExportSaveOutcome.cancelled);
  } on MissingPlatformDirectoryException {
    throw PlatformException(code: 'temporary_directory_unavailable');
  } on MissingPluginException {
    throw PlatformException(code: 'destination_unavailable');
  } finally {
    if (!written) notifications.cancelTransferNotification(notificationId);
    try {
      await destination.release();
    } on PlatformException {
    } on MissingPluginException {
    }
    if (deleteSource &&
        source != null &&
        !p.equals(
          source.absolute.path,
          File(destinationLocation).absolute.path,
        )) {
      try {
        if (await source.exists()) await source.delete();
      } on FileSystemException {
      }
    }
  }
}

class ExportDestination {
  ExportDestination._({
    required this.filename,
    required this.location,
    required TargetPlatform platform,
    String? handle,
  }) : _platform = platform,
       _handle = handle;

  static const MethodChannel _channel = MethodChannel('im.axi.axichat/exports');
  static final Map<String, void Function(int)> _nativeProgress = {};
  final String filename;
  final String location;
  final TargetPlatform _platform;
  final String? _handle;

  static Future<ExportDestination?> select({
    required String filename,
    required TargetPlatform platform,
    Future<String?> Function(String filename, Uint8List? bytes)? pickExportPath,
  }) async {
    if (exportSaveShouldWriteBytes(platform)) {
      final result = await _channel.invokeMapMethod<String, String>(
        'select',
        <String, String>{'filename': filename},
      );
      if (result == null) return null;
      final handle = result['handle'];
      final name = result['filename'];
      final location = result['location'];
      if (handle == null ||
          handle.isEmpty ||
          name == null ||
          name.isEmpty ||
          location == null ||
          location.isEmpty) {
        throw const FormatException('Invalid export destination');
      }
      return ExportDestination._(
        filename: name,
        location: location,
        platform: platform,
        handle: handle,
      );
    }
    final path = await (pickExportPath ?? _pickExportPath)(filename, null);
    if (path == null || path.isEmpty) return null;
    return ExportDestination._(
      filename: p.basename(path),
      location: path,
      platform: platform,
      handle: platform == TargetPlatform.macOS ? const Uuid().v4() : null,
    );
  }

  Future<({String filename, String location})> write(
    File source, {
    Future<bool> Function(String path)? confirmOverwrite,
    void Function(int, int)? onProgress,
  }) async {
    final total = await source.length();
    var completed = 0;
    onProgress?.call(completed, total);
    if (!exportSaveShouldWriteBytes(_platform) &&
        p.equals(source.absolute.path, File(location).absolute.path)) {
      onProgress?.call(total, total);
      return (filename: filename, location: location);
    }
    if (_platform == TargetPlatform.iOS || _platform == TargetPlatform.macOS) {
      final handle = _handle;
      if (handle == null) throw StateError('Missing destination handle');
      _channel.setMethodCallHandler((call) async {
        if (call.method != 'progress') return;
        final arguments = Map<Object?, Object?>.from(call.arguments as Map);
        final handle = arguments['handle'];
        final completed = arguments['completed'];
        if (handle is String && completed is int) {
          _nativeProgress[handle]?.call(completed);
        }
      });
      _nativeProgress[handle] = (completed) =>
          onProgress?.call(completed, total);
      try {
        final saved = await _channel
            .invokeMapMethod<String, String>('writeFile', {
              'handle': handle,
              'sourcePath': source.absolute.path,
              if (_platform == TargetPlatform.macOS)
                'destinationPath': this.location,
            });
        final name = saved?['filename'];
        final location = saved?['location'];
        if (name == null ||
            name.isEmpty ||
            location == null ||
            location.isEmpty) {
          throw PlatformException(code: 'invalid_saved_destination');
        }
        onProgress?.call(total, total);
        return (filename: name, location: location);
      } finally {
        _nativeProgress.remove(handle);
      }
    }
    if (exportSaveShouldWriteBytes(_platform)) {
      final handle = _handle;
      if (handle == null) throw StateError('Missing destination handle');
      await _channel.invokeMethod<void>('open', {'handle': handle});
      await for (final bytes in source.openRead()) {
        await _channel.invokeMethod<void>('write', {
          'handle': handle,
          'bytes': Uint8List.fromList(bytes),
        });
        completed += bytes.length;
        onProgress?.call(completed, total);
      }
      await _channel.invokeMethod<void>('finish', {'handle': handle});
      return (filename: filename, location: location);
    }
    Future<void> writeContents(File staging) async {
      completed = 0;
      final output = await staging.open(mode: FileMode.writeOnly);
      try {
        await for (final bytes in source.openRead()) {
          await output.writeFrom(bytes);
          completed += bytes.length;
          onProgress?.call(completed, total);
        }
        await output.flush();
      } finally {
        await output.close();
      }
    }

    await writeStagedExport(
      location,
      platform: _platform,
      confirmOverwrite: confirmOverwrite,
      write: writeContents,
    );
    return (filename: filename, location: location);
  }

  Future<void> release() async {
    if (exportSaveShouldWriteBytes(_platform)) {
      final handle = _handle;
      if (handle == null) throw StateError('Missing destination handle');
      await _channel.invokeMethod<void>('release', {'handle': handle});
    }
  }
}

class ExportSaveFileTooLargeException implements Exception {
  const ExportSaveFileTooLargeException({
    required this.byteCount,
    required this.maxBytes,
  });

  final int byteCount;
  final int maxBytes;
}

bool exportSaveShouldWriteBytes(TargetPlatform platform) {
  return switch (platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    TargetPlatform.fuchsia ||
    TargetPlatform.linux ||
    TargetPlatform.macOS ||
    TargetPlatform.windows => false,
  };
}

Future<void> writeStagedExport(
  String path, {
  required TargetPlatform platform,
  required Future<bool> Function(String path)? confirmOverwrite,
  required Future<void> Function(File staging) write,
}) async {
  if (platform != TargetPlatform.linux) {
    final staging = File(
      p.join(p.dirname(path), '.axichat-${const Uuid().v4()}.part'),
    );
    try {
      await write(staging);
      await staging.rename(path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
    return;
  }

  try {
    final original = _exportFileIdentity(path);
    if (original != null) {
      if (confirmOverwrite == null || !await confirmOverwrite(path)) {
        throw const ExportCancelledException();
      }
      if (_exportFileIdentity(path) != original) {
        throw FileSystemException('Export destination changed', path);
      }
    }

    final (fd, staging) = _openExportFile(File(path).parent);
    ({int device, int inode, int mode})? opened;
    bool ownsStagingFile() {
      if (opened == null) return false;
      final current = _exportFileIdentity(staging.path);
      return current != null &&
          current.device == opened.device &&
          current.inode == opened.inode;
    }

    try {
      opened = _exportDescriptorStat(fd);
      final descriptor = File(
        Platform.isLinux ? '/proc/self/fd/$fd' : '/dev/fd/$fd',
      );
      final file = descriptor.existsSync() ? descriptor : staging;
      if (file == staging) _requireProtectedExportPath(staging);
      const otherPermissions = posix.S_IRWXG | posix.S_IRWXO;
      if (opened.mode & otherPermissions != 0 || !ownsStagingFile()) {
        throw FileSystemException('Cannot secure export file', path);
      }
      await write(file);
      if (!ownsStagingFile()) {
        throw FileSystemException('Export staging file changed', path);
      }
      if (original == null) {
        _publishNewExport(staging.path, path);
      } else {
        if (_exportFileIdentity(path) != original) {
          throw FileSystemException('Export destination changed', path);
        }
        staging.renameSync(path);
      }
    } finally {
      try {
        if (ownsStagingFile()) staging.deleteSync();
      } on FileSystemException {
      } on posix.PosixException {
      } finally {
        posix.close(fd);
      }
    }
  } on posix.PosixException catch (error) {
    throw FileSystemException(
      'Cannot save export',
      path,
      OSError(error.message, error.code),
    );
  }
}

({int device, int inode, int mode}) _exportDescriptorStat(int fd) => using((
  arena,
) {
  final library = ffi.DynamicLibrary.process();
  if (Platform.isMacOS) {
    final stat = arena<MacStatStruct>();
    final fstat = library
        .lookupFunction<
          ffi.Int Function(ffi.Int, ffi.Pointer<MacStatStruct>),
          int Function(int, ffi.Pointer<MacStatStruct>)
        >(
          library.providesSymbol(r'fstat$INODE64') ? r'fstat$INODE64' : 'fstat',
        );
    if (fstat(fd, stat) == 0) {
      return (device: stat.ref.dev, inode: stat.ref.ino, mode: stat.ref.mode);
    }
  } else {
    const statVersion = 1;
    final stat = arena<LinuxStatStruct>();
    final fxstat = library
        .lookupFunction<
          ffi.Int Function(ffi.Int, ffi.Int, ffi.Pointer<LinuxStatStruct>),
          int Function(int, int, ffi.Pointer<LinuxStatStruct>)
        >('__fxstat');
    if (fxstat(statVersion, fd, stat) == 0) {
      return (device: stat.ref.dev, inode: stat.ref.ino, mode: stat.ref.mode);
    }
  }
  throw posix.PosixException('Cannot identify export file', posix.errno());
});

void _requireProtectedExportPath(File staging) {
  final user = posix.geteuid();
  var directory = '/';
  for (final component in p.split(staging.absolute.parent.path)) {
    directory = p.join(directory, component);
    final stat = posix.lstat(directory);
    final mode = stat.mode;
    if (component == '..' ||
        !mode.isDirectory ||
        (stat.uid != user && stat.uid != 0) ||
        (!mode.isSticky && (mode.isGroupWritable || mode.isOtherWritable))) {
      throw FileSystemException('Cannot secure export path', directory);
    }
  }
}

(int, File) _openExportFile(Directory parent) => using((arena) {
  final template = p
      .join(parent.path, '.axichat-XXXXXX')
      .toNativeUtf8(allocator: arena);
  final mkostemp = ffi.DynamicLibrary.process()
      .lookupFunction<
        ffi.Int Function(ffi.Pointer<Utf8>, ffi.Int),
        int Function(ffi.Pointer<Utf8>, int)
      >('mkostemp');
  final closeOnExec = Platform.isLinux ? 1 << 19 : 0x01000000;
  final fd = mkostemp(template, closeOnExec);
  if (fd < 0) {
    throw posix.PosixException('Cannot create staging file', posix.errno());
  }
  return (fd, File(template.toDartString()));
});

void _publishNewExport(String staging, String destination) {
  final library = ffi.DynamicLibrary.process();
  if (library.providesSymbol('renameat2')) {
    const atFdcwd = -100;
    const renameNoReplace = 1;
    final rename = library
        .lookupFunction<
          ffi.Int Function(
            ffi.Int,
            ffi.Pointer<Utf8>,
            ffi.Int,
            ffi.Pointer<Utf8>,
            ffi.UnsignedInt,
          ),
          int Function(int, ffi.Pointer<Utf8>, int, ffi.Pointer<Utf8>, int)
        >('renameat2');
    final error = using((arena) {
      final result = rename(
        atFdcwd,
        staging.toNativeUtf8(allocator: arena),
        atFdcwd,
        destination.toNativeUtf8(allocator: arena),
        renameNoReplace,
      );
      return result == 0 ? 0 : posix.errno();
    });
    if (error == 0) return;
    if (error != posix.ENOSYS &&
        error != posix.EINVAL &&
        error != posix.EOPNOTSUPP) {
      throw posix.PosixException('Cannot publish export', error);
    }
  }
  posix.link(staging, destination);
}

({int device, int inode, int size, DateTime modified, DateTime changed})?
_exportFileIdentity(String path) {
  final posix.Stat stat;
  try {
    stat = posix.lstat(path);
  } on posix.StatException catch (error) {
    if (error.code == posix.ENOENT) return null;
    rethrow;
  }
  if (!stat.mode.isFile) {
    throw FileSystemException('Expected a regular export file', path);
  }
  return (
    device: stat.deviceId,
    inode: stat.inode,
    size: stat.size,
    modified: stat.lastModified,
    changed: stat.lastStatusChange,
  );
}

Future<String?> _pickExportPath(String filename, Uint8List? bytes) async {
  if (bytes == null) {
    return (await getSaveLocation(suggestedName: filename))?.path;
  }
  final uri = await FilePicker.saveFile(fileName: filename, bytes: bytes);
  if (uri == null) return null;
  return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
}

Future<String?> saveFileWithPicker({
  required File file,
  required String filename,
  required TargetPlatform platform,
  Future<String?> Function(String filename, Uint8List? bytes)? pickExportPath,
  int? maxBytesForBytesSave,
}) async {
  if (!exportSaveShouldWriteBytes(platform)) {
    return (pickExportPath ?? _pickExportPath)(filename, null);
  }
  if (maxBytesForBytesSave != null) {
    final byteCount = await file.length();
    if (byteCount > maxBytesForBytesSave) {
      throw ExportSaveFileTooLargeException(
        byteCount: byteCount,
        maxBytes: maxBytesForBytesSave,
      );
    }
  }
  return (pickExportPath ?? _pickExportPath)(
    filename,
    await file.readAsBytes(),
  );
}

Future<String?> saveExportFileWithPicker({
  required File file,
  required String filename,
  required TargetPlatform platform,
  Future<bool> Function(String path)? confirmOverwrite,
  Future<String?> Function(String filename, Uint8List? bytes)? pickExportPath,
  int? maxBytesForBytesSave,
  bool deleteSource = false,
}) async {
  var savedSourceInPlace = false;
  try {
    final savePath = await saveFileWithPicker(
      file: file,
      filename: filename,
      platform: platform,
      pickExportPath: pickExportPath,
      maxBytesForBytesSave: maxBytesForBytesSave,
    );
    if (exportSaveShouldWriteBytes(platform)) {
      return savePath;
    }
    if (savePath == null || savePath.trim().isEmpty) {
      return savePath;
    }
    final destination = File(savePath);
    savedSourceInPlace = p.equals(destination.path, file.path);
    if (!savedSourceInPlace) {
      if (platform == TargetPlatform.linux) {
        try {
          await writeStagedExport(
            destination.path,
            platform: platform,
            confirmOverwrite: confirmOverwrite,
            write: (staging) => file.openRead().pipe(staging.openWrite()),
          );
        } on ExportCancelledException {
          return null;
        }
      } else {
        await file.copy(destination.path);
      }
    }
    return savePath;
  } finally {
    if (deleteSource && !savedSourceInPlace) {
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } on FileSystemException {
        // Export temp cleanup is best-effort.
      }
    }
  }
}
