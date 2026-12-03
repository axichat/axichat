// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/attachments/view/attachment_file_preview.dart';
import 'package:axichat/src/chat/view/timeline/message/email_image_extension.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/bloc/attachment_gallery_bloc.dart'
    show AttachmentGalleryLayout;
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/file_name_safety.dart';
import 'package:axichat/src/common/file_type_detector.dart';
import 'package:axichat/src/common/media_decode_safety.dart';
import 'package:axichat/src/common/share_position.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart'
    show XmppFileTooBigException, XmppUnknownException;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:video_player/video_player.dart';

class _AttachmentFileNameText extends StatelessWidget {
  const _AttachmentFileNameText({
    required this.filename,
    required this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final String filename;
  final TextStyle style;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    final UnicodeSanitizedText sanitized = sanitizeUnicodeControls(filename);
    return Text(
      sanitized.value,
      maxLines: maxLines,
      overflow: overflow,
      style: style,
    );
  }
}

const int _attachmentImagePreviewMaxBytes = 16 * 1024 * 1024;
const int _attachmentImageMaxPixels = 16 * 1024 * 1024;
const int _attachmentImageMaxFrames = 60;
const int _attachmentImageMinDimension = 1;
const int _attachmentImageMinBytes = 1;
const int _attachmentImageMinFrameCount = 1;
const int _attachmentVideoPreviewMaxBytes = 64 * 1024 * 1024;
const int _attachmentVideoMaxPixels = 32 * 1024 * 1024;
const int _attachmentVideoMinDimensionPixels = 1;
const int _attachmentVideoMinBytes = 1;
const double _attachmentVideoMinDimension = 1.0;
const String _attachmentShareDirName = attachmentShareTempDirectoryName;
const String _attachmentShareDirPrefix = 'share_';
const int _attachmentShareNameMaxLength = 120;
const int _attachmentSaveNameMaxLength = _attachmentShareNameMaxLength;
const Duration _attachmentShareCleanupAge = Duration(days: 1);
const Duration _attachmentShareCleanupDelay = Duration(minutes: 10);
const bool _attachmentShareCleanupFollowLinks = false;
const double _attachmentImagePreviewMaxDevicePixelRatio = 2;
const int _attachmentImagePreviewMaxCacheDimension = 1280;
const Duration _attachmentImageDecodeTimeout = Duration(seconds: 2);
const Duration _attachmentVideoInitTimeout = Duration(seconds: 3);
const ImageDecodeLimits _attachmentImageDecodeLimits = ImageDecodeLimits(
  maxBytes: _attachmentImagePreviewMaxBytes,
  maxPixels: _attachmentImageMaxPixels,
  maxFrames: _attachmentImageMaxFrames,
  minDimension: _attachmentImageMinDimension,
  decodeTimeout: _attachmentImageDecodeTimeout,
  minBytes: _attachmentImageMinBytes,
  minFrames: _attachmentImageMinFrameCount,
);
const int _attachmentMillisecondsPerSecond = 1000;
const int _attachmentMacOsQuarantineRadix = 16;

void openSingleAttachmentComposeDraft({
  required BuildContext context,
  required FileMetadataData metadata,
}) {
  final metadataId = metadata.id.trim();
  if (metadataId.isEmpty || !context.mounted) return;
  openComposeDraft(
    context,
    jids: const [''],
    forwardedSourceAttachmentMetadataIds: [metadataId],
  );
}

List<AttachmentPreviewDialogAction> localAttachmentPreviewDialogActions({
  required BuildContext ownerContext,
  required File file,
  required FileMetadataData metadata,
  required FileTypeReport report,
  required AppLocalizations l10n,
  bool closeBeforeSend = true,
  bool enabled = true,
}) {
  return [
    AttachmentPreviewDialogAction(
      iconData: LucideIcons.save,
      tooltip: l10n.chatAttachmentExportConfirm,
      enabled: enabled,
      onPressed: (context, reportFailure) async {
        final allowed = await confirmExportAllowed(
          context,
          metadata: metadata,
          report: report,
          confirmLabel: l10n.chatAttachmentExportConfirm,
        );
        if (!context.mounted || !allowed) return;
        await saveAttachmentToDevice(
          context,
          file: file,
          filename: metadata.filename,
          onFailure: reportFailure,
        );
      },
    ),
    AttachmentPreviewDialogAction(
      iconData: LucideIcons.share2,
      tooltip: l10n.chatActionShare,
      enabled: enabled,
      onPressed: (context, reportFailure) async {
        final allowed = await confirmExportAllowed(
          context,
          metadata: metadata,
          report: report,
          confirmLabel: l10n.chatActionShare,
        );
        if (!context.mounted || !allowed) return;
        await shareAttachmentFromFile(
          context,
          file: file,
          filename: metadata.filename,
          onFailure: reportFailure,
        );
      },
    ),
    AttachmentPreviewDialogAction(
      iconData: LucideIcons.send,
      tooltip: l10n.commonSend,
      enabled: enabled,
      onPressed: (context, _) {
        if (closeBeforeSend) {
          Navigator.of(context).pop();
        }
        if (!ownerContext.mounted) return;
        openSingleAttachmentComposeDraft(
          context: ownerContext,
          metadata: metadata,
        );
      },
    ),
  ];
}

const String _attachmentMacOsQuarantineAgent = appDisplayName;
const String _attachmentMacOsQuarantineCommand = 'xattr';
const String _attachmentMacOsQuarantineWriteArg = '-w';
const String _attachmentMacOsQuarantineAttribute = 'com.apple.quarantine';
const String _attachmentMacOsQuarantineFlags = '0083';
const String _attachmentMacOsQuarantineSeparator = ';';
const String _attachmentMacOsQuarantineOrigin = '';
const String _attachmentWindowsZoneIdentifierSuffix = ':Zone.Identifier';
const String _attachmentWindowsZoneTransferHeader = '[ZoneTransfer]';
const String _attachmentWindowsZoneEntrySeparator = '\r\n';
const String _attachmentWindowsZoneIdLabel = 'ZoneId';
const String _attachmentWindowsZoneIdInternetValue = '3';
const String _attachmentWindowsZoneIdEntry =
    '$_attachmentWindowsZoneIdLabel=$_attachmentWindowsZoneIdInternetValue';
const String _attachmentWindowsZoneIdentifierContent =
    '$_attachmentWindowsZoneTransferHeader'
    '$_attachmentWindowsZoneEntrySeparator'
    '$_attachmentWindowsZoneIdEntry'
    '$_attachmentWindowsZoneEntrySeparator';
const String _mediaDecodeGuardKeyPrefix = 'attachment:';
const int _attachmentImagePreviewValidationCacheMaxEntries = 256;
const int _acknowledgedHighRiskAttachmentMaxEntries = 256;
final LinkedHashSet<String> _acknowledgedHighRiskAttachmentIds =
    LinkedHashSet<String>();
final LinkedHashSet<Object> _allowedImagePreviewValidationKeys =
    LinkedHashSet<Object>();

enum _FileAttachmentAction { download, save, share, preview }

extension _FileMetadataRiskExtension on FileMetadataData {
  FileTypeReport get declaredTypeReport => buildDeclaredFileTypeReport(
    declaredMimeType: mimeType,
    fileName: filename,
    path: path,
  );

  String get riskAcknowledgementId => id;
}

bool _hasAcknowledgedHighRisk(String? attachmentId) {
  final String? resolvedId = attachmentId?.trim();
  if (resolvedId == null || resolvedId.isEmpty) {
    return false;
  }
  return _acknowledgedHighRiskAttachmentIds.contains(resolvedId);
}

void _registerHighRiskAcknowledgement(String? attachmentId) {
  final String? resolvedId = attachmentId?.trim();
  if (resolvedId == null || resolvedId.isEmpty) {
    return;
  }
  _acknowledgedHighRiskAttachmentIds
    ..remove(resolvedId)
    ..add(resolvedId);
  _evictAcknowledgedHighRiskAttachmentIdsIfNeeded();
}

void _evictAcknowledgedHighRiskAttachmentIdsIfNeeded() {
  while (_acknowledgedHighRiskAttachmentIds.length >
      _acknowledgedHighRiskAttachmentMaxEntries) {
    _acknowledgedHighRiskAttachmentIds.remove(
      _acknowledgedHighRiskAttachmentIds.first,
    );
  }
}

Future<bool> _confirmHighRiskAction(
  BuildContext context, {
  required FileTypeReport report,
  required String? fileName,
  required String confirmLabel,
  required String? acknowledgementId,
  required bool requireConfirmation,
}) async {
  final FileOpenRisk risk = assessFileOpenRisk(
    report: report,
    fileName: fileName,
  );
  if (!risk.isWarning) {
    return true;
  }
  if (_hasAcknowledgedHighRisk(acknowledgementId)) {
    return true;
  }
  if (!requireConfirmation) {
    return false;
  }
  if (!context.mounted) {
    return false;
  }
  final l10n = context.l10n;
  final approved = await confirm(
    context,
    title: l10n.chatAttachmentHighRiskTitle,
    message: l10n.chatAttachmentHighRiskMessage,
    confirmLabel: confirmLabel,
    cancelLabel: l10n.commonGoBack,
    destructiveConfirm: true,
  );
  if (approved == true) {
    _registerHighRiskAcknowledgement(acknowledgementId);
    return true;
  }
  return false;
}

Future<bool> _confirmDownloadAllowed(
  BuildContext context, {
  required FileMetadataData metadata,
  required FileTypeReport? report,
  required bool requireConfirmation,
}) async {
  final FileTypeReport resolvedReport = report ?? metadata.declaredTypeReport;
  return _confirmHighRiskAction(
    context,
    report: resolvedReport,
    fileName: metadata.filename,
    confirmLabel: context.l10n.chatAttachmentDownload,
    acknowledgementId: metadata.riskAcknowledgementId,
    requireConfirmation: requireConfirmation,
  );
}

Future<bool> confirmExportAllowed(
  BuildContext context, {
  required FileMetadataData metadata,
  required FileTypeReport report,
  required String confirmLabel,
}) async {
  final declaredLabel = report.declaredLabel;
  final detectedLabel = report.detectedLabel;
  final hasMismatchWarning =
      report.hasMismatch && declaredLabel != null && detectedLabel != null;
  if (hasMismatchWarning) {
    final l10n = context.l10n;
    final approved = await confirm(
      context,
      title: l10n.chatAttachmentTypeMismatchTitle,
      message: l10n.chatAttachmentTypeMismatchMessage(
        declaredLabel,
        detectedLabel,
      ),
      confirmLabel: confirmLabel,
      destructiveConfirm: true,
    );
    if (approved != true || !context.mounted) {
      return false;
    }
  }
  if (!context.mounted) {
    return false;
  }
  return _confirmHighRiskAction(
    context,
    report: report,
    fileName: metadata.filename,
    confirmLabel: confirmLabel,
    acknowledgementId: metadata.riskAcknowledgementId,
    requireConfirmation: true,
  );
}

class AttachmentDownloadDelegate {
  const AttachmentDownloadDelegate(this._download);

  Future<bool?> downloadIfAllowed(
    BuildContext context,
    FileMetadataData? metadata,
  ) async {
    if (metadata == null) return false;
    if (!await _confirmDownloadAllowed(
          context,
          metadata: metadata,
          report: metadata.declaredTypeReport,
          requireConfirmation: true,
        ) ||
        !context.mounted) {
      return null;
    }
    return download();
  }

  final Future<bool> Function() _download;

  Future<bool> download() => _download();
}

class AttachmentMetadataReloadDelegate {
  const AttachmentMetadataReloadDelegate(
    this._reload, {
    this.usesLiveAvailability = false,
  });

  final Future<FileMetadataData?> Function() _reload;
  final bool usesLiveAvailability;

  Future<FileMetadataData?> reload() => _reload();
}

class AttachmentImagePermission {
  const AttachmentImagePermission({
    required this.onShowOnce,
    this.onAlwaysShow,
  });

  final VoidCallback onShowOnce;
  final Future<bool> Function()? onAlwaysShow;
}

class ChatAttachmentPreview extends StatefulWidget {
  const ChatAttachmentPreview({
    super.key,
    required this.metadata,
    this.metadataPending = false,
    required this.allowed,
    this.downloadDelegate,
    this.metadataReloadDelegate,
    this.onAllowPressed,
    this.imagePermission,
    this.restrictionReason,
    this.surfaceShape,
    this.maxWidthFraction,
    this.galleryTapMode = false,
    this.galleryLayout,
    this.galleryPreviewMissing = false,
    this.onGalleryPreviewMissing,
    this.onGalleryFileAvailable,
    this.messageDetails = const <InlineSpan>[],
    this.detailOpticalOffsetFactors = const <int, double>{},
  });

  final FileMetadataData? metadata;
  final bool metadataPending;
  final bool allowed;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate? metadataReloadDelegate;
  final VoidCallback? onAllowPressed;
  final AttachmentImagePermission? imagePermission;
  final String? restrictionReason;
  final OutlinedBorder? surfaceShape;
  final double? maxWidthFraction;
  final bool galleryTapMode;
  final AttachmentGalleryLayout? galleryLayout;
  final bool galleryPreviewMissing;
  final VoidCallback? onGalleryPreviewMissing;
  final VoidCallback? onGalleryFileAvailable;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  State<ChatAttachmentPreview> createState() => _ChatAttachmentPreviewState();
}

class _ChatAttachmentPreviewState extends State<ChatAttachmentPreview> {
  static final Map<String, bool> _fileExistsCacheByPath = <String, bool>{};
  static final Map<int, FileTypeReport> _typeReportCacheByKey =
      <int, FileTypeReport>{};

  Future<FileTypeReport>? _typeReportFuture;
  int? _typeReportKey;
  FileTypeReport? _resolvedTypeReport;
  int? _resolvedTypeReportKey;
  Future<bool>? _fileExistsFuture;
  int? _fileExistsKey;
  bool? _resolvedFileExists;
  int? _resolvedFileExistsKey;
  Future<bool>? _galleryFileExists;
  bool? _galleryFileAvailable;

  @override
  void initState() {
    super.initState();
    _checkGalleryFile();
  }

  @override
  void didUpdateWidget(covariant ChatAttachmentPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.metadata;
    final previousPath = previous?.path?.trim();
    final metadata = widget.metadata;
    if (previous?.id != metadata?.id ||
        previousPath != metadata?.path?.trim() ||
        (_galleryFileAvailable == false && !identical(previous, metadata)) ||
        oldWidget.metadataReloadDelegate?.usesLiveAvailability !=
            widget.metadataReloadDelegate?.usesLiveAvailability) {
      _checkGalleryFile();
    }
    if (oldWidget.metadataReloadDelegate?.usesLiveAvailability != true ||
        previous == null ||
        previousPath == null ||
        metadata?.id != previous.id ||
        metadata?.path != null) {
      return;
    }
    _typeReportCacheByKey.remove(
      _typeReportCacheKey(metadata: previous, file: File(previousPath)),
    );
    _clearTypeReportCache();
  }

  Future<void> _refreshMissingGalleryPreview(FileMetadataData metadata) async {
    if (widget.metadata?.id != metadata.id ||
        widget.metadata?.path != metadata.path) {
      return;
    }
    widget.onGalleryPreviewMissing?.call();
    setState(() => _checkGalleryFile(knownMissing: true));
    await _galleryFileExists;
  }

  void _checkGalleryFile({bool knownMissing = false}) {
    _galleryFileAvailable = null;
    var checkedMetadata = widget.metadata;
    final path = checkedMetadata?.path?.trim();
    final reload = widget.metadataReloadDelegate;
    if (path == null || path.isEmpty) {
      _galleryFileExists = null;
      return;
    }
    if (reload == null || !reload.usesLiveAvailability) {
      _galleryFileExists = knownMissing ? SynchronousFuture(false) : null;
      return;
    }
    final file = File(path);
    late final Future<bool> check;
    check = () async {
      var available = false;
      try {
        available = await file.exists();
        if (!mounted || !identical(_galleryFileExists, check)) {
          return available;
        }
        if (!available) {
          try {
            available = (await reload.reload())?.path?.trim() == path;
          } on XmppUnknownException {
            available = false;
          }
        }
        while (!available &&
            mounted &&
            identical(_galleryFileExists, check) &&
            !identical(checkedMetadata, widget.metadata)) {
          checkedMetadata = widget.metadata;
          available = await file.exists();
        }
        return available;
      } finally {
        if (mounted && identical(_galleryFileExists, check)) {
          _galleryFileAvailable = available;
          if (available && widget.galleryPreviewMissing) {
            widget.onGalleryFileAvailable?.call();
          }
        }
      }
    }();
    _galleryFileExists = check;
  }

  int _typeReportCacheKey({
    required FileMetadataData metadata,
    required File file,
  }) {
    return Object.hash(
      metadata.id,
      file.path,
      metadata.mimeType,
      metadata.filename,
      metadata.sizeBytes,
    );
  }

  Future<FileTypeReport> _resolveTypeReportFuture({
    required FileMetadataData metadata,
    required File file,
  }) {
    final nextKey = _typeReportCacheKey(metadata: metadata, file: file);
    final cachedReport = _typeReportCacheByKey[nextKey];
    if (cachedReport != null) {
      _resolvedTypeReport = cachedReport;
      _resolvedTypeReportKey = nextKey;
      return SynchronousFuture<FileTypeReport>(cachedReport);
    }
    final cachedFuture = _typeReportFuture;
    if (cachedFuture != null && _typeReportKey == nextKey) {
      return cachedFuture;
    }
    _typeReportKey = nextKey;
    final nextFuture = inspectFileType(
      file: file,
      declaredMimeType: metadata.mimeType,
      fileName: metadata.filename,
    );
    _typeReportFuture = nextFuture;
    unawaited(
      nextFuture.then<void>((report) {
        if (_typeReportKey != nextKey) return;
        _typeReportCacheByKey[nextKey] = report;
        _resolvedTypeReport = report;
        _resolvedTypeReportKey = nextKey;
      }, onError: (Object error, StackTrace stackTrace) {}),
    );
    return nextFuture;
  }

  void _clearTypeReportCache() {
    _typeReportFuture = null;
    _typeReportKey = null;
    _resolvedTypeReport = null;
    _resolvedTypeReportKey = null;
  }

  Future<bool> _resolveFileExistsFuture(File file) {
    final path = file.path;
    final cachedExists = _fileExistsCacheByPath[path];
    if (cachedExists != null) {
      final nextKey = path.hashCode;
      _resolvedFileExists = cachedExists;
      _resolvedFileExistsKey = nextKey;
      return SynchronousFuture<bool>(cachedExists);
    }
    final nextKey = path.hashCode;
    final cachedFuture = _fileExistsFuture;
    if (cachedFuture != null && _fileExistsKey == nextKey) {
      return cachedFuture;
    }
    _fileExistsKey = nextKey;
    final nextFuture = file.exists();
    _fileExistsFuture = nextFuture;
    unawaited(
      nextFuture.then<void>((exists) {
        if (_fileExistsKey != nextKey) return;
        if (exists) {
          _fileExistsCacheByPath[path] = true;
        } else {
          _fileExistsCacheByPath.remove(path);
        }
        _resolvedFileExists = exists;
        _resolvedFileExistsKey = nextKey;
        if (!exists) {
          _clearTypeReportCache();
        }
      }, onError: (Object error, StackTrace stackTrace) {}),
    );
    return nextFuture;
  }

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final OutlinedBorder resolvedShape =
        widget.surfaceShape ??
        ContinuousRectangleBorder(borderRadius: context.radius);
    final maxWidthFraction =
        widget.maxWidthFraction ?? sizing.dialogMaxHeightFraction;
    return RepaintBoundary(
      child: _AttachmentSurfaceScope(
        galleryTapMode: widget.galleryTapMode,
        galleryLayout: widget.galleryLayout,
        galleryPreviewError: widget.galleryPreviewMissing
            ? context.l10n.chatAttachmentUnavailable
            : null,
        shape: resolvedShape,
        maxWidthFraction: maxWidthFraction,
        child: EmailImagePermissionActions(
          key: ValueKey(widget.metadata?.id),
          onShowOnce: widget.imagePermission?.onShowOnce,
          onAlwaysShow: widget.imagePermission?.onAlwaysShow,
          download: widget.downloadDelegate == null
              ? null
              : () => widget.downloadDelegate!.downloadIfAllowed(
                  context,
                  widget.metadata,
                ),
          attachmentBuilder: (context, controls, {required showControls}) {
            final permissionActions = widget.restrictionReason == null
                ? controls
                : null;
            final l10n = context.l10n;
            final colors = context.colorScheme;
            final onAllowPressed = widget.onAllowPressed;
            final downloadDelegate = widget.downloadDelegate;
            final allowed = widget.allowed && permissionActions == null;
            final metadata = widget.metadata;
            if (metadata == null) {
              if (widget.metadataPending) {
                return _AttachmentPendingPreviewFrame(
                  color: colors.primary,
                  galleryTapMode: widget.galleryTapMode,
                );
              }
              return _AttachmentError(message: l10n.chatAttachmentUnavailable);
            }
            final FileTypeReport declaredReport = metadata.declaredTypeReport;
            final path = metadata.path?.trim();
            final localFile = path == null || path.isEmpty ? null : File(path);
            if (localFile != null &&
                !(showControls && permissionActions != null)) {
              final galleryFileExists = _galleryFileExists;
              final fileExistsKey = localFile.path.hashCode;
              final cachedHasLocalFile = galleryFileExists != null
                  ? null
                  : _resolvedFileExistsKey == fileExistsKey
                  ? _resolvedFileExists
                  : _fileExistsCacheByPath[localFile.path];
              return FutureBuilder<bool>(
                future:
                    galleryFileExists ?? _resolveFileExistsFuture(localFile),
                initialData: cachedHasLocalFile ?? true,
                builder: (context, existsSnapshot) {
                  if (galleryFileExists != null ||
                      (permissionActions != null &&
                          cachedHasLocalFile == null)) {
                    if (existsSnapshot.connectionState !=
                        ConnectionState.done) {
                      return _AttachmentPendingPreviewFrame(
                        color: colors.primary,
                        galleryTapMode: widget.galleryTapMode,
                        metadata: galleryFileExists == null ? null : metadata,
                        details: widget.messageDetails,
                        detailOpticalOffsetFactors:
                            widget.detailOpticalOffsetFactors,
                      );
                    }
                    if (!widget.galleryPreviewMissing &&
                        (existsSnapshot.hasError ||
                            (galleryFileExists != null &&
                                existsSnapshot.data != true))) {
                      return _AttachmentError(
                        message: l10n.chatAttachmentUnavailable,
                      );
                    }
                  }
                  final hasLocalFile = galleryFileExists == null
                      ? existsSnapshot.data ?? true
                      : existsSnapshot.data == true;
                  final localFileConfirmed =
                      cachedHasLocalFile == true ||
                      (existsSnapshot.connectionState == ConnectionState.done &&
                          existsSnapshot.data == true);
                  if (hasLocalFile != true) {
                    _clearTypeReportCache();
                  }
                  if (hasLocalFile &&
                      (permissionActions == null || localFileConfirmed)) {
                    final typeReportKey = _typeReportCacheKey(
                      metadata: metadata,
                      file: localFile,
                    );
                    final cachedTypeReport =
                        _resolvedTypeReportKey == typeReportKey
                        ? _resolvedTypeReport
                        : _typeReportCacheByKey[typeReportKey];
                    final typeReportFuture = _resolveTypeReportFuture(
                      metadata: metadata,
                      file: localFile,
                    );
                    return FutureBuilder<FileTypeReport>(
                      future: typeReportFuture,
                      initialData: cachedTypeReport ?? declaredReport,
                      builder: (context, typeSnapshot) {
                        final FileTypeReport resolvedReport =
                            typeSnapshot.data ?? declaredReport;
                        final bool useDeclaredFallback =
                            !resolvedReport.hasReliableDetection;
                        final bool isImage =
                            resolvedReport.isDetectedImage ||
                            (useDeclaredFallback &&
                                resolvedReport.isDeclaredImage);
                        final bool isVideo =
                            resolvedReport.isDetectedVideo ||
                            (useDeclaredFallback &&
                                resolvedReport.isDeclaredVideo);
                        final Widget preview;
                        if (isImage) {
                          preview = _ImageAttachment(
                            metadata: metadata,
                            hasLocalFile: true,
                            downloadDelegate: downloadDelegate,
                            metadataReloadDelegate:
                                widget.metadataReloadDelegate,
                            onGalleryPreviewMissing:
                                widget.galleryLayout == null
                                ? null
                                : () => _refreshMissingGalleryPreview(metadata),
                            typeReport: resolvedReport,
                            galleryTapMode: widget.galleryTapMode,
                            messageDetails: widget.messageDetails,
                            detailOpticalOffsetFactors:
                                widget.detailOpticalOffsetFactors,
                          );
                        } else if (isVideo) {
                          preview = _VideoAttachment(
                            metadata: metadata,
                            hasLocalFile: true,
                            downloadDelegate: downloadDelegate,
                            metadataReloadDelegate:
                                widget.metadataReloadDelegate,
                            typeReport: resolvedReport,
                            galleryTapMode: widget.galleryTapMode,
                            messageDetails: widget.messageDetails,
                            detailOpticalOffsetFactors:
                                widget.detailOpticalOffsetFactors,
                          );
                        } else {
                          preview = _FileAttachment(
                            metadata: metadata,
                            hasLocalFile: true,
                            downloadDelegate: downloadDelegate,
                            metadataReloadDelegate:
                                widget.metadataReloadDelegate,
                            typeReport: resolvedReport,
                            galleryTapMode: widget.galleryTapMode,
                            messageDetails: widget.messageDetails,
                            detailOpticalOffsetFactors:
                                widget.detailOpticalOffsetFactors,
                          );
                        }
                        if (!widget.allowed || !localFileConfirmed) {
                          return preview;
                        }
                        return ComposerAttachmentDragSource(
                          metadataId: metadata.id,
                          fileName: metadata.filename,
                          child: preview,
                        );
                      },
                    );
                  }
                  if (!allowed) {
                    return _BlockedAttachment(
                      metadata: metadata,
                      galleryTapMode: widget.galleryTapMode,
                      onAllowPressed: onAllowPressed,
                      permissionActions: permissionActions,
                      restrictionReason: widget.restrictionReason,
                      messageDetails: widget.messageDetails,
                      detailOpticalOffsetFactors:
                          widget.detailOpticalOffsetFactors,
                    );
                  }
                  if (metadata.isImage) {
                    return _ImageAttachment(
                      metadata: metadata,
                      hasLocalFile: false,
                      downloadDelegate: downloadDelegate,
                      metadataReloadDelegate: widget.metadataReloadDelegate,
                      typeReport: declaredReport,
                      galleryTapMode: widget.galleryTapMode,
                      messageDetails: widget.messageDetails,
                      detailOpticalOffsetFactors:
                          widget.detailOpticalOffsetFactors,
                    );
                  }
                  if (metadata.isVideo) {
                    return _VideoAttachment(
                      metadata: metadata,
                      hasLocalFile: false,
                      downloadDelegate: downloadDelegate,
                      metadataReloadDelegate: widget.metadataReloadDelegate,
                      typeReport: declaredReport,
                      galleryTapMode: widget.galleryTapMode,
                      messageDetails: widget.messageDetails,
                      detailOpticalOffsetFactors:
                          widget.detailOpticalOffsetFactors,
                    );
                  }
                  return _FileAttachment(
                    metadata: metadata,
                    hasLocalFile: false,
                    downloadDelegate: downloadDelegate,
                    metadataReloadDelegate: widget.metadataReloadDelegate,
                    typeReport: declaredReport,
                    galleryTapMode: widget.galleryTapMode,
                    messageDetails: widget.messageDetails,
                    detailOpticalOffsetFactors:
                        widget.detailOpticalOffsetFactors,
                  );
                },
              );
            }
            if (!allowed) {
              return _BlockedAttachment(
                metadata: metadata,
                galleryTapMode: widget.galleryTapMode,
                onAllowPressed: onAllowPressed,
                permissionActions: permissionActions,
                restrictionReason: widget.restrictionReason,
                messageDetails: widget.messageDetails,
                detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
              );
            }
            if (metadata.isImage) {
              return _ImageAttachment(
                metadata: metadata,
                hasLocalFile: false,
                downloadDelegate: downloadDelegate,
                metadataReloadDelegate: widget.metadataReloadDelegate,
                typeReport: declaredReport,
                galleryTapMode: widget.galleryTapMode,
                messageDetails: widget.messageDetails,
                detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
              );
            }
            if (metadata.isVideo) {
              return _VideoAttachment(
                metadata: metadata,
                hasLocalFile: false,
                downloadDelegate: downloadDelegate,
                metadataReloadDelegate: widget.metadataReloadDelegate,
                typeReport: declaredReport,
                galleryTapMode: widget.galleryTapMode,
                messageDetails: widget.messageDetails,
                detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
              );
            }
            return _FileAttachment(
              metadata: metadata,
              hasLocalFile: false,
              downloadDelegate: downloadDelegate,
              metadataReloadDelegate: widget.metadataReloadDelegate,
              typeReport: declaredReport,
              galleryTapMode: widget.galleryTapMode,
              messageDetails: widget.messageDetails,
              detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
            );
          },
        ),
      ),
    );
  }
}

class _BlockedAttachment extends StatelessWidget {
  const _BlockedAttachment({
    required this.metadata,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
    this.galleryTapMode = false,
    this.onAllowPressed,
    this.permissionActions,
    this.restrictionReason,
  });

  final FileMetadataData metadata;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;
  final bool galleryTapMode;
  final VoidCallback? onAllowPressed;
  final Widget? permissionActions;
  final String? restrictionReason;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final galleryError = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryPreviewError;
    final caption = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing.s,
      children: [
        if (permissionActions == null)
          Text(
            l10n.chatAttachmentBlockedTitle,
            style: context.textTheme.small.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        _AttachmentFileNameText(
          filename: metadata.filename,
          style: context.textTheme.small.copyWith(
            color: colors.mutedForeground,
          ),
        ),
        if (permissionActions case final actions?)
          actions
        else ...[
          if (restrictionReason case final reason?)
            Text(reason, style: context.textTheme.small),
          if (onAllowPressed != null)
            AxiButton.primary(
              size: AxiButtonSize.sm,
              onPressed: onAllowPressed,
              child: Text(l10n.chatAttachmentLoad),
            ),
        ],
        if (messageDetails.isNotEmpty)
          _AttachmentTimelineDetails(
            details: messageDetails,
            detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          ),
        if (galleryError != null)
          Semantics(liveRegion: true, child: AxiErrorText(galleryError)),
      ],
    );
    final layout = _AttachmentSurfaceScope.maybeOf(context)?.galleryLayout;
    final surface = layout == null
        ? _AttachmentSurface(child: caption)
        : AttachmentGalleryCardContent(
            layout: layout,
            preview: Icon(
              LucideIcons.lock,
              size: context.sizing.iconButtonIconSize,
              color: colors.mutedForeground,
            ),
            caption: caption,
          );
    if (!galleryTapMode) {
      return surface;
    }
    return AttachmentPreviewTapTarget(
      onTap: onAllowPressed,
      label: context.l10n.chatAttachmentLoad,
      child: surface,
    );
  }
}

class _ImageAttachment extends StatefulWidget {
  const _ImageAttachment({
    required this.metadata,
    required this.hasLocalFile,
    this.downloadDelegate,
    this.metadataReloadDelegate,
    this.onGalleryPreviewMissing,
    this.typeReport,
    this.galleryTapMode = false,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
  });

  final FileMetadataData metadata;
  final bool hasLocalFile;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate? metadataReloadDelegate;
  final Future<void> Function()? onGalleryPreviewMissing;
  final FileTypeReport? typeReport;
  final bool galleryTapMode;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  State<_ImageAttachment> createState() => _ImageAttachmentState();
}

class _ImageAttachmentState extends State<_ImageAttachment>
    with AutomaticKeepAliveClientMixin<_ImageAttachment> {
  var _downloading = false;
  String? _downloadError;
  bool _galleryActionInProgress = false;
  String? _galleryActionError;
  Future<({bool allowed, Size? size})>? _previewValidation;
  Object? _previewValidationRequestKey;

  bool get _encrypted =>
      widget.metadata.encryptionScheme?.trim().isNotEmpty == true;

  @override
  bool get wantKeepAlive =>
      _downloading ||
      _downloadError != null ||
      _galleryActionInProgress ||
      _galleryActionError != null;

  @override
  void didUpdateWidget(covariant _ImageAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPath = oldWidget.metadata.path?.trim();
    final nextPath = widget.metadata.path?.trim();
    if (oldPath != nextPath) {
      _previewValidation = null;
      _previewValidationRequestKey = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.colorScheme;
    final metadata = widget.metadata;
    final url = metadata.sourceUrls == null || metadata.sourceUrls!.isEmpty
        ? null
        : metadata.sourceUrls!.first;
    final path = metadata.path?.trim();
    final localFile = widget.hasLocalFile && path?.isNotEmpty == true
        ? File(path!)
        : null;
    final hasLocalFile = localFile != null;
    final canDownload = url != null || widget.downloadDelegate != null;
    if (!hasLocalFile && !canDownload) {
      return _AttachmentError(message: context.l10n.chatAttachmentUnavailable);
    }
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    if (!hasLocalFile) {
      if (_encrypted) {
        return _EncryptedAttachment(
          metadata: metadata,
          downloading: _downloading,
          error: _downloadError,
          galleryTapMode: widget.galleryTapMode,
          messageDetails: widget.messageDetails,
          detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
          onPressed: _downloading
              ? null
              : () => _downloadAttachment(
                  showFeedback: true,
                  requireConfirmation: true,
                ),
        );
      }
      return _RemoteImageAttachment(
        metadata: metadata,
        downloading: _downloading,
        error: _downloadError,
        galleryTapMode: widget.galleryTapMode,
        messageDetails: widget.messageDetails,
        detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
        onPressed: _downloading
            ? null
            : () => _downloadAttachment(
                showFeedback: true,
                requireConfirmation: true,
              ),
      );
    }
    final previewFile = localFile;
    final previewValidationFuture = _resolvePreviewValidation(
      previewFile,
      metadata: metadata,
    );
    return FutureBuilder<({bool allowed, Size? size})>(
      future: previewValidationFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.data?.allowed != true) {
          return _FileAttachment(
            metadata: metadata,
            hasLocalFile: hasLocalFile,
            downloadDelegate: widget.downloadDelegate,
            metadataReloadDelegate: widget.metadataReloadDelegate,
            typeReport: widget.typeReport,
            galleryTapMode: widget.galleryTapMode,
            messageDetails: widget.messageDetails,
            detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
          );
        }
        Future<void> openPreview() async {
          var exists = false;
          final onMissing = widget.onGalleryPreviewMissing;
          Future<void> checkFile() async {
            exists = await previewFile.exists();
            if (!exists && context.mounted) {
              await onMissing?.call();
            }
          }

          if (galleryLayout == null) {
            await checkFile();
          } else {
            await _runGalleryAction((_, _) => checkFile());
          }
          if (!exists || !context.mounted) return;
          await _openImagePreview(
            context,
            file: previewFile,
            metadata: metadata,
            typeReport: widget.typeReport,
            messageDetails: widget.messageDetails,
            detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
            wrapDetails: widget.galleryTapMode,
          );
        }

        final ready =
            snapshot.connectionState == ConnectionState.done &&
            snapshot.data?.allowed == true;
        final l10n = context.l10n;
        final galleryActions = galleryLayout == null
            ? null
            : !ready
            ? SizedBox.square(dimension: context.sizing.compactControlTapTarget)
            : _GalleryImageMenu(
                busy: _galleryActionInProgress,
                actions: [
                  AxiMenuAction(
                    key: (metadata.id, 'preview'),
                    icon: LucideIcons.eye,
                    label: l10n.chatAttachmentPreview,
                    enabled: !_galleryActionInProgress,
                    onPressed: openPreview,
                  ),
                  for (final action in localAttachmentPreviewDialogActions(
                    ownerContext: context,
                    file: previewFile,
                    metadata: metadata,
                    report: widget.typeReport ?? metadata.declaredTypeReport,
                    l10n: l10n,
                    closeBeforeSend: false,
                  ))
                    AxiMenuAction(
                      key: (metadata.id, action.iconData),
                      icon: action.iconData,
                      label: action.tooltip,
                      enabled: !_galleryActionInProgress && action.enabled,
                      onPressed: () => _runGalleryAction(action.onPressed),
                    ),
                ],
              );
        final frame = _ImageAttachmentFrame(
          metadata: metadata,
          intrinsicSize: snapshot.data?.size,
          galleryTapMode: widget.galleryTapMode,
          builder: (context, {required aspectRatio, required targetWidth}) {
            final cacheDimensions = _attachmentImageCacheDimensions(
              targetWidth: targetWidth,
              aspectRatio: aspectRatio,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              intrinsicWidth:
                  snapshot.data?.size?.width.toInt() ?? metadata.width,
              intrinsicHeight:
                  snapshot.data?.size?.height.toInt() ?? metadata.height,
              cover: widget.galleryTapMode,
            );
            final image = snapshot.connectionState != ConnectionState.done
                ? AspectRatio(
                    aspectRatio: aspectRatio,
                    child: Center(
                      child: AxiProgressIndicator(color: colors.primary),
                    ),
                  )
                : Image(
                    width: targetWidth,
                    image: cacheDimensions == null
                        ? FileImage(previewFile)
                        : ResizeImage(
                            FileImage(previewFile),
                            width: cacheDimensions.width,
                            height: cacheDimensions.height,
                            policy: ResizeImagePolicy.fit,
                          ),
                    fit: BoxFit.cover,
                    frameBuilder:
                        (context, child, frame, wasSynchronouslyLoaded) =>
                            frame != null || wasSynchronouslyLoaded
                            ? child
                            : AspectRatio(
                                aspectRatio: aspectRatio,
                                child: const Center(
                                  child: AxiProgressIndicator(),
                                ),
                              ),
                    errorBuilder: (_, _, _) => AspectRatio(
                      aspectRatio: aspectRatio,
                      child: const Center(
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  );
            final imageBox = SizedBox(
              width: targetWidth,
              height: widget.galleryTapMode
                  ? targetWidth / aspectRatio
                  : math.min(
                      targetWidth / aspectRatio,
                      context.sizing.attachmentImageMaxHeight,
                    ),
              child: image,
            );
            return _CaptionedAttachmentMedia(
              metadata: metadata,
              hasLocalFile: hasLocalFile,
              details: widget.messageDetails,
              detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
              media: galleryLayout == null
                  ? imageBox
                  : AttachmentPreviewTapTarget(
                      onTap: ready && !_galleryActionInProgress
                          ? openPreview
                          : null,
                      busy: !ready || _galleryActionInProgress,
                      label: l10n.chatAttachmentPreview,
                      child: imageBox,
                    ),
              galleryActions: galleryActions,
              galleryError: _galleryActionError,
              stackFit: widget.galleryTapMode
                  ? StackFit.expand
                  : StackFit.loose,
              trailing: widget.galleryTapMode
                  ? null
                  : AxiIconButton.ghost(
                      iconData: LucideIcons.eye,
                      icon: context.designMode.isRefined
                          ? Icon(
                              LucideIcons.eye,
                              color: context.chatTheme.mediaForeground,
                              size: context.sizing.iconButtonIconSize,
                              shadows:
                                  context.textTheme.attachmentMetadata.shadows,
                            )
                          : null,
                      color: context.designMode.isRefined
                          ? context.chatTheme.mediaForeground
                          : null,
                      hoverColor: context.designMode.isRefined
                          ? context.chatTheme.mediaForeground
                          : null,
                      pressedColor: context.designMode.isRefined
                          ? context.chatTheme.mediaForeground
                          : null,
                      semanticLabel: context.l10n.chatAttachmentPreview,
                      tooltip: context.l10n.chatAttachmentPreview,
                      onPressed:
                          snapshot.connectionState == ConnectionState.done
                          ? openPreview
                          : null,
                    ),
            );
          },
        );
        if (!widget.galleryTapMode || galleryLayout != null) {
          return frame;
        }
        return AttachmentPreviewTapTarget(
          onTap: snapshot.connectionState == ConnectionState.done
              ? openPreview
              : null,
          busy: snapshot.connectionState != ConnectionState.done,
          label: context.l10n.chatAttachmentPreview,
          child: frame,
        );
      },
    );
  }

  Future<void> _runGalleryAction(
    FutureOr<void> Function(BuildContext, ValueChanged<String>) onPressed,
  ) async {
    if (_galleryActionInProgress) return;
    setState(() {
      _galleryActionInProgress = true;
      _galleryActionError = null;
    });
    updateKeepAlive();
    try {
      await onPressed(context, (error) {
        if (mounted) setState(() => _galleryActionError = error);
      });
    } finally {
      if (mounted) {
        setState(() => _galleryActionInProgress = false);
        updateKeepAlive();
      }
    }
  }

  Future<({bool allowed, Size? size})> _resolvePreviewValidation(
    File file, {
    required FileMetadataData metadata,
  }) {
    final requestKey = _imagePreviewValidationRequestKey(
      file: file,
      metadata: metadata,
    );
    final cachedFuture = _previewValidation;
    if (cachedFuture != null && _previewValidationRequestKey == requestKey) {
      return cachedFuture;
    }
    _previewValidationRequestKey = requestKey;
    final nextFuture = _validatePreview(file, metadata: metadata);
    _previewValidation = nextFuture;
    return nextFuture;
  }

  Future<({bool allowed, Size? size})> _validatePreview(
    File file, {
    required FileMetadataData metadata,
  }) async {
    final allowed = await _isImagePreviewAllowed(file, metadata: metadata);
    final size = allowed
        ? await readEncodedImageSize(
            file,
            maxBytes: _attachmentImagePreviewMaxBytes,
            timeout: _attachmentImageDecodeTimeout,
          )
        : null;
    return (allowed: allowed, size: size);
  }

  Future<void> _downloadAttachment({
    required bool showFeedback,
    required bool requireConfirmation,
  }) async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _downloadError = null;
    });
    updateKeepAlive();
    final l10n = context.l10n;
    try {
      final allowed = await _confirmDownloadAllowed(
        context,
        metadata: widget.metadata,
        report: widget.typeReport,
        requireConfirmation: requireConfirmation,
      );
      if (!allowed || !mounted) return;
      final downloadDelegate = widget.downloadDelegate;
      if (downloadDelegate == null) {
        if (showFeedback) {
          _reportDownloadFailure(l10n.chatAttachmentUnavailable);
        }
        return;
      }
      final downloaded = await downloadDelegate.download();
      if (!mounted) return;
      if (!downloaded && showFeedback) {
        _reportDownloadFailure(l10n.chatAttachmentUnavailable);
      }
    } on XmppFileTooBigException catch (error) {
      if (!mounted) return;
      if (showFeedback) {
        _reportDownloadFailure(
          _attachmentTooLargeMessage(l10n, error.maxBytes),
        );
      }
    } on Exception {
      if (!mounted) return;
      if (showFeedback) {
        _reportDownloadFailure(l10n.chatAttachmentUnavailable);
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
        });
        updateKeepAlive();
      }
    }
  }

  void _reportDownloadFailure(String message) {
    if (!mounted) return;
    setState(() => _downloadError = message);
    updateKeepAlive();
  }
}

typedef _ImageAttachmentFrameBuilder =
    Widget Function(
      BuildContext context, {
      required double aspectRatio,
      required double targetWidth,
    });

class AttachmentPreviewFocus extends InheritedWidget {
  const AttachmentPreviewFocus({
    super.key,
    required this.focusNode,
    required super.child,
  });

  final FocusNode focusNode;

  static FocusNode? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AttachmentPreviewFocus>()
      ?.focusNode;

  @override
  bool updateShouldNotify(AttachmentPreviewFocus oldWidget) =>
      focusNode != oldWidget.focusNode;
}

class AttachmentPreviewTapTarget extends StatefulWidget {
  const AttachmentPreviewTapTarget({
    super.key,
    required this.onTap,
    required this.label,
    required this.child,
    this.onLongPress,
    this.busy = false,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String label;
  final bool busy;
  final Widget child;

  @override
  State<AttachmentPreviewTapTarget> createState() =>
      _AttachmentPreviewTapTargetState();
}

class _AttachmentPreviewTapTargetState
    extends State<AttachmentPreviewTapTarget> {
  final _bounceController = AxiTapBounceController();
  final _focusNode = FocusNode(debugLabel: 'Attachment preview');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        !widget.busy && (widget.onTap != null || widget.onLongPress != null);
    final focusNode = AttachmentPreviewFocus.maybeOf(context) ?? _focusNode;
    return Semantics(
      label: widget.label,
      child: AxiButtonInteraction(
        enabled: enabled,
        busy: widget.busy,
        loading: widget.busy,
        focusNode: focusNode,
        onPressed: widget.onTap,
        onLongPress: widget.onLongPress,
        child: ShadGestureDetector(
          cursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          behavior: HitTestBehavior.opaque,
          hoverStrategies: ShadTheme.of(context).hoverStrategies,
          onTap: enabled
              ? widget.onTap
              : () => context.showDisabledActionFeedback(busy: widget.busy),
          onLongPress: enabled ? widget.onLongPress : null,
          onTapDown: enabled ? _bounceController.handleTapDown : null,
          onTapUp: enabled ? _bounceController.handleTapUp : null,
          onTapCancel: enabled ? _bounceController.handleTapCancel : null,
          child: AxiTapBounce(
            controller: _bounceController,
            enabled: enabled,
            child: ListenableBuilder(
              listenable: focusNode,
              builder: (context, child) => Material(
                color: Colors.transparent,
                shape: RoundedSuperellipseBorder(
                  borderRadius: context.radius,
                  side: context.borderSide.copyWith(
                    color: focusNode.hasPrimaryFocus
                        ? context.colorScheme.ring
                        : Colors.transparent,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: child,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _AttachmentPendingPreviewFrame extends StatelessWidget {
  const _AttachmentPendingPreviewFrame({
    required this.color,
    this.galleryTapMode = false,
    this.metadata,
    this.details = const [],
    this.detailOpticalOffsetFactors = const {},
  });

  final Color color;
  final bool galleryTapMode;
  final FileMetadataData? metadata;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  Widget build(BuildContext context) {
    final layout = _AttachmentSurfaceScope.maybeOf(context)?.galleryLayout;
    if (layout != null) {
      final metadata = this.metadata;
      if (metadata != null) {
        return _CaptionedAttachmentMedia(
          metadata: metadata,
          hasLocalFile: null,
          details: details,
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          media: Center(
            child: Semantics(
              label: context.l10n.chatAttachmentLoading,
              liveRegion: true,
              child: AxiProgressIndicator(color: color),
            ),
          ),
          galleryActions: metadata.isImage
              ? SizedBox.square(
                  dimension: context.sizing.compactControlTapTarget,
                )
              : null,
        );
      }
      return AttachmentGalleryCardContent(
        layout: layout,
        preview: Center(child: AxiProgressIndicator(color: color)),
        caption: Semantics(
          liveRegion: true,
          child: Text(
            context.l10n.chatAttachmentLoading,
            style: context.textTheme.metadata,
          ),
        ),
      );
    }
    if (context.designMode.isRefined && !galleryTapMode) {
      return _AttachmentSurface(
        child: Semantics(
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AxiProgressIndicator(color: color),
              SizedBox(width: context.spacing.s),
              Flexible(
                child: Text(
                  context.l10n.chatAttachmentLoading,
                  style: context.textTheme.supporting,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = _resolveAttachmentWidth(
          constraints,
          context,
          intrinsicWidth: null,
          minimumWidth: _attachmentMetadataOverlayMinWidth(context),
        );
        return _AttachmentMediaFrame(
          targetWidth: targetWidth,
          aspectRatio: galleryTapMode
              ? context.sizing.attachmentGalleryTileAspectRatio
              : _attachmentImageFallbackAspectRatio(),
          child: Center(
            child: Semantics(
              label: context.l10n.chatAttachmentLoading,
              liveRegion: true,
              child: AxiProgressIndicator(color: color),
            ),
          ),
        );
      },
    );
  }
}

class _ImageAttachmentFrame extends StatelessWidget {
  const _ImageAttachmentFrame({
    required this.metadata,
    this.intrinsicSize,
    this.galleryTapMode = false,
    required this.builder,
  });

  final FileMetadataData metadata;
  final Size? intrinsicSize;
  final bool galleryTapMode;
  final _ImageAttachmentFrameBuilder builder;

  @override
  Widget build(BuildContext context) {
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = _resolveAttachmentWidth(
          constraints,
          context,
          intrinsicWidth: null,
          minimumWidth: _attachmentMetadataOverlayMinWidth(context),
        );
        final aspectRatio = galleryTapMode
            ? context.sizing.attachmentGalleryTileAspectRatio
            : switch (intrinsicSize) {
                final size? when !size.isEmpty => size.aspectRatio,
                _ => _attachmentImageAspectRatio(metadata),
              };
        return _AttachmentMediaFrame(
          targetWidth: targetWidth,
          aspectRatio:
              galleryLayout == null &&
                  galleryTapMode &&
                  !context.designMode.isRefined
              ? aspectRatio
              : null,
          child: builder(
            context,
            aspectRatio: aspectRatio,
            targetWidth: galleryLayout == AttachmentGalleryLayout.list
                ? AttachmentGalleryCardContent._listThumbnailWidth(
                    context,
                    constraints
                        .deflate(EdgeInsets.all(context.spacing.s))
                        .maxWidth,
                  )
                : targetWidth,
          ),
        );
      },
    );
  }
}

class _AttachmentMediaFrame extends StatelessWidget {
  const _AttachmentMediaFrame({
    required this.targetWidth,
    required this.aspectRatio,
    required this.child,
  });

  final double targetWidth;
  final double? aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox(
        width: targetWidth,
        child: _AttachmentSurface(
          padding: EdgeInsets.zero,
          backgroundColor: Colors.transparent,
          borderSide: BorderSide.none,
          child: aspectRatio == null
              ? child
              : AspectRatio(aspectRatio: aspectRatio!, child: child),
        ),
      ),
    );
  }
}

class _AttachmentMediaLayers extends MultiChildRenderObjectWidget {
  _AttachmentMediaLayers({required Widget media, required Widget vignette})
    : super(children: [media, vignette]);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _AttachmentMediaLayersRenderObject(
        painter: _AttachmentVignettePainter.themed(context),
        vignetteFadeFactor: context.sizing.attachmentVignetteFadeFactor,
        captionColor: context.chatTheme.mediaOverlay,
        maxVignetteHeightFraction:
            context.sizing.attachmentVignetteMaxHeightFraction,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _AttachmentMediaLayersRenderObject renderObject,
  ) {
    renderObject
      ..painter = _AttachmentVignettePainter.themed(context)
      ..vignetteFadeFactor = context.sizing.attachmentVignetteFadeFactor
      ..captionColor = context.chatTheme.mediaOverlay
      ..maxVignetteHeightFraction =
          context.sizing.attachmentVignetteMaxHeightFraction;
  }
}

class _AttachmentMediaParentData extends ContainerBoxParentData<RenderBox> {}

class _AttachmentMediaLayersRenderObject extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _AttachmentMediaParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _AttachmentMediaParentData> {
  _AttachmentMediaLayersRenderObject({
    required _AttachmentVignettePainter painter,
    required double vignetteFadeFactor,
    required Color captionColor,
    required double maxVignetteHeightFraction,
  }) : _painter = painter,
       _vignetteFadeFactor = vignetteFadeFactor,
       _captionColor = captionColor,
       _maxVignetteHeightFraction = maxVignetteHeightFraction;

  _AttachmentVignettePainter _painter;
  double _vignetteFadeFactor;
  Color _captionColor;
  double _maxVignetteHeightFraction;

  set painter(_AttachmentVignettePainter value) {
    if (!value.shouldRepaint(_painter)) return;
    _painter = value;
    markNeedsPaint();
  }

  set vignetteFadeFactor(double value) {
    if (_vignetteFadeFactor == value) return;
    _vignetteFadeFactor = value;
    markNeedsPaint();
  }

  set captionColor(Color value) {
    if (_captionColor == value) return;
    _captionColor = value;
    markNeedsPaint();
  }

  set maxVignetteHeightFraction(double value) {
    if (_maxVignetteHeightFraction == value) return;
    _maxVignetteHeightFraction = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AttachmentMediaParentData) {
      child.parentData = _AttachmentMediaParentData();
    }
  }

  double _fadeHeight(double captionHeight, double? baseline) => math.max(
    captionHeight,
    _painter.curveDepth +
        (captionHeight - (baseline ?? 0)) * _vignetteFadeFactor,
  );

  double _vignetteTop(double mediaHeight, double captionHeight) =>
      captionHeight > mediaHeight * _maxVignetteHeightFraction
      ? mediaHeight
      : mediaHeight - captionHeight;

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    firstChild!.getMinIntrinsicWidth(height),
    lastChild!.getMinIntrinsicWidth(height),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    firstChild!.getMaxIntrinsicWidth(height),
    lastChild!.getMaxIntrinsicWidth(height),
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) {
    final mediaHeight = firstChild!.getMaxIntrinsicHeight(width);
    final vignetteHeight = lastChild!.getMaxIntrinsicHeight(width);
    return _vignetteTop(mediaHeight, vignetteHeight) + vignetteHeight;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : computeMaxIntrinsicWidth(constraints.maxHeight);
    return constraints.constrain(Size(width, computeMaxIntrinsicHeight(width)));
  }

  @override
  void performLayout() {
    final media = firstChild!;
    final vignette = lastChild!;
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : computeMaxIntrinsicWidth(constraints.maxHeight);
    vignette.layout(
      BoxConstraints.tightFor(width: width),
      parentUsesSize: true,
    );
    media.layout(
      BoxConstraints.tightFor(
        width: width,
      ).copyWith(maxHeight: constraints.maxHeight),
      parentUsesSize: true,
    );
    var vignetteTop = _vignetteTop(media.size.height, vignette.size.height);
    if (vignetteTop == media.size.height && constraints.hasBoundedHeight) {
      media.layout(
        BoxConstraints.tightFor(width: width).copyWith(
          maxHeight: math.max(0, constraints.maxHeight - vignette.size.height),
        ),
        parentUsesSize: true,
      );
      vignetteTop = media.size.height;
    }
    size = constraints.constrain(
      Size(width, vignetteTop + vignette.size.height),
    );
    (media.parentData! as _AttachmentMediaParentData).offset = Offset.zero;
    (vignette.parentData! as _AttachmentMediaParentData).offset = Offset(
      0,
      vignetteTop,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final media = firstChild!;
    final vignette = lastChild!;
    final mediaOffset =
        (media.parentData! as _AttachmentMediaParentData).offset;
    final vignetteOffset =
        (vignette.parentData! as _AttachmentMediaParentData).offset;
    context.paintChild(media, offset + mediaOffset);
    if (vignetteOffset.dy < media.size.height) {
      final fadeHeight = math.min(
        media.size.height * _maxVignetteHeightFraction,
        _fadeHeight(
          vignette.size.height,
          vignette.getDistanceToBaseline(
            TextBaseline.alphabetic,
            onlyReal: true,
          ),
        ),
      );
      context.canvas
        ..save()
        ..translate(offset.dx, offset.dy + media.size.height - fadeHeight);
      _painter.paint(context.canvas, Size(vignette.size.width, fadeHeight));
      context.canvas.restore();
    } else {
      context.canvas.drawRect(
        Rect.fromLTWH(
          offset.dx,
          offset.dy + media.size.height,
          vignette.size.width,
          vignette.size.height,
        ),
        Paint()..color = _captionColor,
      );
    }
    context.paintChild(vignette, offset + vignetteOffset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _AttachmentGalleryAspectFrame extends StatelessWidget {
  const _AttachmentGalleryAspectFrame({
    required this.galleryTapMode,
    required this.child,
  });

  final bool galleryTapMode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!galleryTapMode) return child;
    return LayoutBuilder(
      builder: (context, constraints) => ConstrainedBox(
        constraints: BoxConstraints(
          minHeight:
              constraints.maxWidth /
              context.sizing.attachmentGalleryTileAspectRatio,
        ),
        child: child,
      ),
    );
  }
}

double _attachmentImageFallbackAspectRatio() => 4 / 3;

double _attachmentImageAspectRatio(FileMetadataData metadata) {
  if (metadata.width != null && metadata.height != null) {
    final width = metadata.width!;
    final height = metadata.height!;
    if (width > 0 && height > 0) {
      return width / height;
    }
  }
  return _attachmentImageFallbackAspectRatio();
}

class _VideoAttachment extends StatefulWidget {
  const _VideoAttachment({
    required this.metadata,
    required this.hasLocalFile,
    this.downloadDelegate,
    this.metadataReloadDelegate,
    this.typeReport,
    this.galleryTapMode = false,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
  });

  final FileMetadataData metadata;
  final bool hasLocalFile;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate? metadataReloadDelegate;
  final FileTypeReport? typeReport;
  final bool galleryTapMode;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  State<_VideoAttachment> createState() => _VideoAttachmentState();
}

class _VideoAttachmentState extends State<_VideoAttachment>
    with AutomaticKeepAliveClientMixin<_VideoAttachment> {
  var _downloading = false;
  String? _downloadError;
  var _initFailed = false;
  VideoPlayerController? _controller;
  var _videoInitGeneration = 0;
  Future<void>? _playbackOperation;
  String? _playbackError;

  bool get _encrypted =>
      widget.metadata.encryptionScheme?.trim().isNotEmpty == true;

  @override
  bool get wantKeepAlive =>
      _downloading ||
      _downloadError != null ||
      _playbackOperation != null ||
      _playbackError != null;

  @override
  void initState() {
    super.initState();
    _initializeVideoIfAvailable();
  }

  @override
  void didUpdateWidget(covariant _VideoAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPath = oldWidget.metadata.path?.trim();
    final nextPath = widget.metadata.path?.trim();
    if (oldPath != nextPath) {
      _resetController();
      _initializeVideoIfAvailable();
    }
  }

  @override
  void dispose() {
    _resetController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final metadata = widget.metadata;
    final spacing = context.spacing;
    final url = metadata.sourceUrls == null || metadata.sourceUrls!.isEmpty
        ? null
        : metadata.sourceUrls!.first;
    final path = metadata.path?.trim();
    final localFile = widget.hasLocalFile && path?.isNotEmpty == true
        ? File(path!)
        : null;
    final hasLocalFile = localFile != null;
    final canDownload = url != null || widget.downloadDelegate != null;
    if (!hasLocalFile && !canDownload) {
      return _AttachmentError(message: context.l10n.chatAttachmentUnavailable);
    }
    if (!hasLocalFile) {
      if (_encrypted) {
        return _EncryptedAttachment(
          metadata: metadata,
          downloading: _downloading,
          error: _downloadError,
          galleryTapMode: widget.galleryTapMode,
          messageDetails: widget.messageDetails,
          detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
          onPressed: _downloading
              ? null
              : () => _downloadAttachment(
                  showFeedback: true,
                  requireConfirmation: true,
                ),
        );
      }
      return _RemoteVideoAttachment(
        metadata: metadata,
        downloading: _downloading,
        error: _downloadError,
        galleryTapMode: widget.galleryTapMode,
        messageDetails: widget.messageDetails,
        detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
        onPressed: _downloading
            ? null
            : () => _downloadAttachment(
                showFeedback: true,
                requireConfirmation: true,
              ),
      );
    }
    if (_initFailed) {
      return _FileAttachment(
        metadata: metadata,
        hasLocalFile: hasLocalFile,
        downloadDelegate: widget.downloadDelegate,
        metadataReloadDelegate: widget.metadataReloadDelegate,
        typeReport: widget.typeReport,
        galleryTapMode: widget.galleryTapMode,
        messageDetails: widget.messageDetails,
        detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
      );
    }

    final colors = context.colorScheme;
    final sizing = context.sizing;
    final controller = _controller;
    final initialized = controller?.value.isInitialized == true;
    final aspectRatio = widget.galleryTapMode
        ? sizing.attachmentGalleryTileAspectRatio
        : _videoAspectRatio(metadata: metadata, controller: controller);
    final actions = localAttachmentPreviewDialogActions(
      ownerContext: context,
      file: localFile,
      metadata: metadata,
      report: widget.typeReport ?? metadata.declaredTypeReport,
      l10n: context.l10n,
      closeBeforeSend: false,
      enabled: !_downloading,
    );
    final previewActions = [
      AttachmentPreviewDialogAction(
        iconData: LucideIcons.eye,
        tooltip: context.l10n.chatAttachmentPreview,
        enabled: initialized && !_downloading,
        onPressed: (_, reportFailure) => _openVideoPreview(localFile),
      ),
      ...actions,
    ];
    final actionButtons = widget.galleryTapMode
        ? null
        : Positioned(
            top: spacing.s,
            left: spacing.s,
            right: spacing.s,
            child: Align(
              alignment: Alignment.topRight,
              child: AttachmentPreviewActionRow(
                closeTooltip: context.l10n.commonClose,
                actions: previewActions,
                showClose: false,
              ),
            ),
          );

    final preview = LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = _resolveAttachmentWidth(
          constraints,
          context,
          intrinsicWidth: widget.galleryTapMode
              ? null
              : metadata.width?.toDouble(),
          minimumWidth: math.max(
            _attachmentMetadataOverlayMinWidth(context),
            widget.galleryTapMode
                ? _attachmentMetadataOverlayMinWidth(context)
                : _attachmentPreviewActionRowMinWidth(
                        context,
                        actionCount: previewActions.length,
                        showClose: false,
                      ) +
                      (spacing.s * 2),
          ),
        );
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox(
            width: targetWidth,
            child: _AttachmentSurface(
              padding: EdgeInsets.zero,
              backgroundColor: Colors.transparent,
              borderSide: BorderSide.none,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: _CaptionedAttachmentMedia(
                      metadata: metadata,
                      hasLocalFile: hasLocalFile,
                      details: widget.messageDetails,
                      detailOpticalOffsetFactors:
                          widget.detailOpticalOffsetFactors,
                      media: AspectRatio(
                        aspectRatio: aspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DecoratedBox(
                              decoration: ShapeDecoration(
                                color: colors.card,
                                shape: const RoundedRectangleBorder(),
                              ),
                            ),
                            if (controller == null)
                              Center(
                                child: AxiProgressIndicator(
                                  color: colors.primary,
                                ),
                              )
                            else
                              ValueListenableBuilder<VideoPlayerValue>(
                                valueListenable: controller,
                                builder: (context, value, child) {
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (value.isInitialized)
                                        VideoPlayer(controller)
                                      else
                                        Center(
                                          child: AxiProgressIndicator(
                                            color: colors.primary,
                                          ),
                                        ),
                                      if (value.isInitialized)
                                        Center(
                                          child: widget.galleryTapMode
                                              ? Icon(
                                                  value.isPlaying
                                                      ? LucideIcons.pause
                                                      : LucideIcons.play,
                                                  size:
                                                      sizing.iconButtonIconSize,
                                                )
                                              : AxiIconButton.ghost(
                                                  semanticLabel: value.isPlaying
                                                      ? context.l10n.commonPause
                                                      : context.l10n.commonPlay,
                                                  iconData: value.isPlaying
                                                      ? LucideIcons.pause
                                                      : LucideIcons.play,
                                                  loading:
                                                      _playbackOperation !=
                                                      null,
                                                  onPressed:
                                                      _playbackOperation == null
                                                      ? _togglePlayback
                                                      : null,
                                                ),
                                        ),
                                      if (value.isInitialized &&
                                          actionButtons != null)
                                        actionButtons,
                                    ],
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (controller != null)
                    ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (context, value, child) =>
                          _playbackError != null || value.hasError
                          ? ColoredBox(
                              color: colors.card,
                              child: Padding(
                                padding: EdgeInsets.all(spacing.s),
                                child: Semantics(
                                  liveRegion: true,
                                  child: AxiErrorText(
                                    _playbackError ??
                                        context.l10n.chatAttachmentUnavailable,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!widget.galleryTapMode) {
      return preview;
    }
    if (controller == null) return preview;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      child: preview,
      builder: (context, value, child) => AttachmentPreviewTapTarget(
        onTap: initialized && _playbackOperation == null
            ? _togglePlayback
            : null,
        onLongPress: initialized ? () => _openVideoPreview(localFile) : null,
        label: value.isPlaying
            ? context.l10n.attachmentPauseVideo
            : context.l10n.attachmentPlayVideo,
        busy: !initialized || _playbackOperation != null,
        child: child!,
      ),
    );
  }

  Future<void> _downloadAttachment({
    required bool showFeedback,
    required bool requireConfirmation,
  }) async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _downloadError = null;
    });
    updateKeepAlive();
    final l10n = context.l10n;
    try {
      final allowed = await _confirmDownloadAllowed(
        context,
        metadata: widget.metadata,
        report: widget.typeReport,
        requireConfirmation: requireConfirmation,
      );
      if (!allowed || !mounted) return;
      final downloadDelegate = widget.downloadDelegate;
      if (downloadDelegate == null) {
        if (showFeedback) {
          _reportDownloadFailure(l10n.chatAttachmentUnavailable);
        }
        return;
      }
      final downloaded = await downloadDelegate.download();
      if (!mounted) return;
      if (!downloaded && showFeedback) {
        _reportDownloadFailure(l10n.chatAttachmentUnavailable);
      }
    } on XmppFileTooBigException catch (error) {
      if (!mounted) return;
      if (showFeedback) {
        _reportDownloadFailure(
          _attachmentTooLargeMessage(l10n, error.maxBytes),
        );
      }
    } on Exception {
      if (!mounted) return;
      if (showFeedback) {
        _reportDownloadFailure(l10n.chatAttachmentUnavailable);
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
        });
        updateKeepAlive();
      }
    }
  }

  void _reportDownloadFailure(String message) {
    if (!mounted) return;
    setState(() => _downloadError = message);
    updateKeepAlive();
  }

  Future<void> _openVideoPreview(File file) async {
    final l10n = context.l10n;
    final toaster = ShadToaster.maybeOf(context);
    try {
      if (!await file.exists()) return;
      final report =
          widget.typeReport ??
          await inspectFileType(
            file: file,
            declaredMimeType: widget.metadata.mimeType,
            fileName: widget.metadata.filename,
          );
      if (!mounted) return;
      final previewData = await resolveAttachmentPreviewData(
        file: file,
        attachment: attachmentPreviewSourceFromMetadata(
          metadata: widget.metadata,
          file: file,
        ),
        typeReport: report,
      );
      if (!mounted) return;
      if (previewData == null || !previewData.kind.opensDialog) {
        _showToast(
          l10n,
          toaster,
          l10n.chatAttachmentUnavailable,
          destructive: true,
        );
        return;
      }
      final dialogActions = localAttachmentPreviewDialogActions(
        ownerContext: context,
        file: file,
        metadata: widget.metadata,
        report: report,
        l10n: l10n,
      );
      final inlineController = _controller;
      if (inlineController == null || !inlineController.value.isPlaying) {
        await showAttachmentPreviewDialog(
          context: context,
          data: previewData,
          closeTooltip: l10n.commonClose,
          actions: dialogActions,
        );
        return;
      }
      await inlineController.pause();
      if (!mounted) return;
      await showAttachmentPreviewDialog(
        context: context,
        data: previewData,
        closeTooltip: l10n.commonClose,
        actions: dialogActions,
      );
    } on Exception {
      if (!mounted) return;
      _showToast(
        l10n,
        toaster,
        l10n.chatAttachmentUnavailable,
        destructive: true,
      );
    }
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null || _playbackOperation != null) return;
    final operation = controller.value.isPlaying
        ? controller.pause()
        : controller.play();
    setState(() {
      _playbackOperation = operation;
      _playbackError = null;
    });
    updateKeepAlive();
    try {
      await operation;
    } on PlatformException {
      if (mounted && identical(_controller, controller)) {
        setState(() => _playbackError = context.l10n.chatAttachmentUnavailable);
      }
    } finally {
      if (mounted && identical(_playbackOperation, operation)) {
        setState(() => _playbackOperation = null);
        updateKeepAlive();
      }
    }
  }

  Future<void> _initializeVideoIfAvailable() async {
    final generation = ++_videoInitGeneration;
    _initFailed = false;
    if (!supportsAttachmentVideoPlayback) {
      _markVideoInitFailed(generation);
      return;
    }
    final guardKey = _mediaDecodeGuardKey(widget.metadata.id);
    if (!MediaDecodeGuard.instance.allowAttempt(guardKey)) {
      _markVideoInitFailed(generation);
      return;
    }
    final path = widget.metadata.path?.trim();
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (!await file.exists()) {
      _markVideoInitFailed(generation);
      return;
    }
    if (!_isActiveVideoInit(generation)) return;
    if (!_isVideoMetadataAllowed(widget.metadata)) {
      _markVideoInitFailed(generation);
      return;
    }
    final length = await _safeFileLength(file);
    if (!_isActiveVideoInit(generation)) return;
    if (length == null || length < _attachmentVideoMinBytes) {
      _markVideoInitFailed(generation);
      return;
    }
    if (length > _attachmentVideoPreviewMaxBytes) {
      _markVideoInitFailed(generation);
      return;
    }
    final controller = VideoPlayerController.file(file);
    _controller = controller;
    try {
      await controller.initialize().timeout(_attachmentVideoInitTimeout);
      if (!_isActiveVideoController(controller, generation)) return;
      final size = controller.value.size;
      if (!_isVideoFrameAllowed(size)) {
        _disposeVideoController(controller);
        MediaDecodeGuard.instance.registerFailure(guardKey);
        _markVideoInitFailed(generation);
        return;
      }
      MediaDecodeGuard.instance.registerSuccess(guardKey);
      setState(() {});
    } on Exception {
      if (!_isActiveVideoController(controller, generation)) return;
      _disposeVideoController(controller);
      MediaDecodeGuard.instance.registerFailure(guardKey);
      _markVideoInitFailed(generation);
    }
  }

  Future<int?> _safeFileLength(File file) async {
    try {
      return await file.length();
    } on Exception {
      return null;
    }
  }

  bool _isVideoMetadataAllowed(FileMetadataData metadata) {
    final sizeBytes = metadata.sizeBytes;
    if (sizeBytes != null && sizeBytes > _attachmentVideoPreviewMaxBytes) {
      return false;
    }
    final width = metadata.width;
    final height = metadata.height;
    if (width == null || height == null) {
      return true;
    }
    if (width < _attachmentVideoMinDimensionPixels ||
        height < _attachmentVideoMinDimensionPixels) {
      return true;
    }
    final pixelCount = width * height;
    return pixelCount <= _attachmentVideoMaxPixels;
  }

  bool _isVideoFrameAllowed(Size size) {
    final width = size.width;
    final height = size.height;
    if (width < _attachmentVideoMinDimension ||
        height < _attachmentVideoMinDimension) {
      return false;
    }
    final pixelCount = width * height;
    return pixelCount <= _attachmentVideoMaxPixels.toDouble();
  }

  void _markVideoInitFailed(int generation) {
    if (generation != _videoInitGeneration) return;
    if (!mounted) {
      _initFailed = true;
      return;
    }
    setState(() {
      _initFailed = true;
    });
  }

  bool _isActiveVideoInit(int generation) =>
      mounted && generation == _videoInitGeneration;

  bool _isActiveVideoController(
    VideoPlayerController controller,
    int generation,
  ) => _isActiveVideoInit(generation) && identical(_controller, controller);

  void _disposeVideoController(VideoPlayerController controller) {
    controller.dispose();
    if (identical(_controller, controller)) {
      _controller = null;
    }
  }

  void _resetController() {
    _videoInitGeneration++;
    _playbackOperation = null;
    _playbackError = null;
    final controller = _controller;
    if (controller == null) return;
    controller.dispose();
    _controller = null;
    _initFailed = false;
  }

  double _videoAspectRatio({
    required FileMetadataData metadata,
    required VideoPlayerController? controller,
  }) {
    const fallbackAspectRatio = 16 / 9;
    final controllerValue = controller?.value;
    final controllerRatio = controllerValue?.aspectRatio;
    if (controllerRatio != null && controllerRatio > 0) {
      return controllerRatio;
    }
    final width = metadata.width;
    final height = metadata.height;
    if (width != null && height != null && width > 0 && height > 0) {
      return width / height;
    }
    return fallbackAspectRatio;
  }
}

double _resolveAttachmentWidth(
  BoxConstraints constraints,
  BuildContext context, {
  required double? intrinsicWidth,
  double? minimumWidth,
}) {
  final scope = _AttachmentSurfaceScope.maybeOf(context);
  final sizing = context.sizing;
  final maxWidthFraction =
      scope?.maxWidthFraction ?? sizing.dialogMaxHeightFraction;
  final availableWidth = constraints.maxWidth.isFinite
      ? constraints.maxWidth
      : MediaQuery.sizeOf(context).width;
  final targetWidth = intrinsicWidth != null && intrinsicWidth > 0
      ? intrinsicWidth
      : math.min(sizing.dialogMaxWidth, availableWidth);
  final maxWidth = availableWidth * maxWidthFraction;
  final resolvedWidth = math.min(targetWidth, maxWidth);
  if (minimumWidth == null || minimumWidth <= 0) {
    return resolvedWidth;
  }
  return math.max(resolvedWidth, math.min(minimumWidth, maxWidth));
}

double _attachmentMetadataOverlayMinWidth(BuildContext context) =>
    context.sizing.attachmentPreviewExtent * 2;

double _attachmentPreviewActionRowMinWidth(
  BuildContext context, {
  required int actionCount,
  required bool showClose,
}) {
  final spacing = context.spacing;
  final sizing = context.sizing;
  final totalButtons = actionCount + (showClose ? 1 : 0);
  if (totalButtons <= 0) return 0;
  return (sizing.iconButtonTapTarget * totalButtons) +
      (spacing.xs * (totalButtons - 1));
}

({int width, int height})? _attachmentImageCacheDimensions({
  required double targetWidth,
  required double aspectRatio,
  required double devicePixelRatio,
  required int? intrinsicWidth,
  required int? intrinsicHeight,
  required bool cover,
}) {
  if (!targetWidth.isFinite ||
      targetWidth <= 0 ||
      !aspectRatio.isFinite ||
      aspectRatio <= 0 ||
      !devicePixelRatio.isFinite ||
      devicePixelRatio <= 0) {
    return null;
  }
  final targetHeight = targetWidth / aspectRatio;
  if (!targetHeight.isFinite || targetHeight <= 0) {
    return null;
  }
  final effectiveDevicePixelRatio = math.min(
    devicePixelRatio,
    _attachmentImagePreviewMaxDevicePixelRatio,
  );
  var desiredWidth = targetWidth * effectiveDevicePixelRatio;
  var desiredHeight = targetHeight * effectiveDevicePixelRatio;
  if (cover &&
      intrinsicWidth != null &&
      intrinsicWidth > 0 &&
      intrinsicHeight != null &&
      intrinsicHeight > 0) {
    final sourceAspectRatio = intrinsicWidth / intrinsicHeight;
    if (sourceAspectRatio > aspectRatio) {
      desiredWidth = desiredHeight * sourceAspectRatio;
    } else {
      desiredHeight = desiredWidth / sourceAspectRatio;
    }
  }
  var scale = 1.0;
  if (desiredWidth > _attachmentImagePreviewMaxCacheDimension) {
    scale = math.min(
      scale,
      _attachmentImagePreviewMaxCacheDimension / desiredWidth,
    );
  }
  if (desiredHeight > _attachmentImagePreviewMaxCacheDimension) {
    scale = math.min(
      scale,
      _attachmentImagePreviewMaxCacheDimension / desiredHeight,
    );
  }
  if (intrinsicWidth != null &&
      intrinsicWidth > 0 &&
      desiredWidth > intrinsicWidth) {
    scale = math.min(scale, intrinsicWidth / desiredWidth);
  }
  if (intrinsicHeight != null &&
      intrinsicHeight > 0 &&
      desiredHeight > intrinsicHeight) {
    scale = math.min(scale, intrinsicHeight / desiredHeight);
  }
  final cacheWidth = (desiredWidth * scale).ceil();
  final cacheHeight = (desiredHeight * scale).ceil();
  if (cacheWidth <= 0 || cacheHeight <= 0) {
    return null;
  }
  return (width: cacheWidth, height: cacheHeight);
}

Future<void> _openImagePreview(
  BuildContext context, {
  required File file,
  required FileMetadataData metadata,
  required bool wrapDetails,
  FileTypeReport? typeReport,
  List<InlineSpan> messageDetails = const <InlineSpan>[],
  Map<int, double> detailOpticalOffsetFactors = const <int, double>{},
}) async {
  await showFadeScaleDialog<void>(
    context: context,
    semanticsLabel: sanitizeUnicodeControls(metadata.filename).value,
    barrierDismissible: true,
    builder: (dialogContext) {
      return _ImageAttachmentPreviewDialog(
        composeContext: context,
        file: file,
        metadata: metadata,
        typeReport: typeReport,
        messageDetails: messageDetails,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        wrapDetails: wrapDetails,
      );
    },
  );
}

List<InlineSpan> _attachmentPreviewDetailsWithColor(
  List<InlineSpan> details,
  Color color, {
  Color? sourceColor,
  TextStyle? fallbackStyle,
}) {
  if (details.isEmpty) return details;
  return [
    for (final detail in details)
      if (detail is TextSpan &&
          (sourceColor == null ||
              detail.style?.color == null ||
              detail.style?.color == sourceColor))
        TextSpan(
          text: detail.text,
          children: detail.children,
          style: (detail.style ?? fallbackStyle)?.copyWith(
            color: color,
            shadows: fallbackStyle?.shadows,
          ),
          recognizer: detail.recognizer,
          mouseCursor: detail.mouseCursor,
          onEnter: detail.onEnter,
          onExit: detail.onExit,
          semanticsLabel: detail.semanticsLabel,
          locale: detail.locale,
          spellOut: detail.spellOut,
        )
      else
        detail,
  ];
}

class _ImageAttachmentPreviewDialog extends StatelessWidget {
  const _ImageAttachmentPreviewDialog({
    required this.composeContext,
    required this.file,
    required this.metadata,
    this.typeReport,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
    required this.wrapDetails,
  });

  final BuildContext composeContext;
  final File file;
  final FileMetadataData metadata;
  final FileTypeReport? typeReport;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;
  final bool wrapDetails;

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final spacing = context.spacing;
    final sizing = context.sizing;
    final intrinsic = _intrinsicSizeFrom(metadata);
    final l10n = context.l10n;
    final actions = localAttachmentPreviewDialogActions(
      ownerContext: composeContext,
      file: file,
      metadata: metadata,
      report: typeReport ?? metadata.declaredTypeReport,
      l10n: l10n,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final double availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : mediaSize.width;
        final double availableHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : mediaSize.height;
        final double maxWidth = math.max(0.0, availableWidth - spacing.xl);
        final double maxHeight = math.max(0.0, availableHeight - spacing.xl);
        final double actionRowHeight = sizing.iconButtonTapTarget;
        final double actionRowMinWidth = _attachmentPreviewActionRowMinWidth(
          context,
          actionCount: actions.length,
          showClose: true,
        );
        final double minimumPreviewWidth = math.max(
          _attachmentMetadataOverlayMinWidth(context),
          actionRowMinWidth +
              (context.designMode.isRefined ? spacing.s * 2 : 0),
        );
        final double metadataHeight = messageDetails.isEmpty
            ? sizing.attachmentPreviewMetadataHeight
            : sizing.attachmentPreviewDetailsHeight;
        final double previewMaxHeight = math.max(
          0.0,
          maxHeight - spacing.s - metadataHeight - spacing.s - actionRowHeight,
        );
        final double fallbackWidth = math.min(maxWidth, sizing.dialogMaxWidth);
        final double fallbackHeight = math.min(
          previewMaxHeight,
          fallbackWidth * sizing.dialogMaxHeightFraction,
        );
        final fittedImageSize = _fitWithinBounds(
          intrinsicSize: intrinsic,
          maxWidth: maxWidth,
          maxHeight: previewMaxHeight,
          fallbackWidth: fallbackWidth,
          fallbackHeight: fallbackHeight,
        );
        final contentWidth = _resolvePreviewContentWidth(
          imageWidth: fittedImageSize.width,
          minimumWidth: minimumPreviewWidth,
          maxWidth: maxWidth,
        );
        final imageSize = AttachmentImageViewer.resolveViewportSize(
          context,
          imageSize: _expandPreviewImageSizeForWidth(
            size: fittedImageSize,
            targetWidth: contentWidth,
            maxHeight: previewMaxHeight,
          ),
          maxWidth: contentWidth,
        );
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: maxHeight,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: contentWidth,
                    child: Center(
                      child: SizedBox(
                        width: imageSize.width,
                        height: imageSize.height,
                        child: AttachmentImageViewer(
                          key: ValueKey((metadata.id, file.path)),
                          label: sanitizeUnicodeControls(
                            metadata.filename,
                          ).value,
                          file: file,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: spacing.s),
                  SizedBox(
                    width: contentWidth,
                    child: _ImageAttachmentPreviewFooter(
                      metadata: metadata,
                      details: messageDetails,
                      detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                      wrapDetails: wrapDetails,
                      actions: actions,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ImageAttachmentPreviewFooter extends StatelessWidget {
  const _ImageAttachmentPreviewFooter({
    required this.metadata,
    required this.details,
    required this.detailOpticalOffsetFactors,
    required this.wrapDetails,
    required this.actions,
  });

  final FileMetadataData metadata;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;
  final bool wrapDetails;
  final List<AttachmentPreviewDialogAction> actions;

  @override
  Widget build(BuildContext context) {
    final ghostColors = AttachmentPreviewGhostColors.resolve(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AttachmentMetadataSummary(
          metadata: metadata,
          hasLocalFile: true,
          details: _attachmentPreviewDetailsWithColor(
            details,
            ghostColors.foreground,
          ),
          detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          wrapDetails: wrapDetails,
          foregroundColor: ghostColors.foreground,
          supportingColor: ghostColors.foreground,
        ),
        SizedBox(height: context.spacing.s),
        Center(
          child: AttachmentPreviewActionRow(
            closeTooltip: context.l10n.commonClose,
            actions: actions,
          ),
        ),
      ],
    );
    if (!context.designMode.isRefined) return content;
    return AxiModalSurface(
      backgroundColor: ghostColors.background,
      borderColor: Colors.transparent,
      padding: EdgeInsets.all(context.spacing.s),
      child: content,
    );
  }
}

Size? _intrinsicSizeFrom(FileMetadataData metadata) {
  final width = metadata.width;
  final height = metadata.height;
  if (width == null || height == null) return null;
  if (width <= 0 || height <= 0) return null;
  return Size(width.toDouble(), height.toDouble());
}

Size _fitWithinBounds({
  required Size? intrinsicSize,
  required double maxWidth,
  required double maxHeight,
  required double fallbackWidth,
  required double fallbackHeight,
}) {
  final cappedWidth = math.max(0.0, maxWidth);
  final cappedHeight = math.max(0.0, maxHeight);
  if (cappedWidth <= 0 || cappedHeight <= 0) {
    return Size(cappedWidth, cappedHeight);
  }
  if (intrinsicSize == null ||
      intrinsicSize.width <= 0 ||
      intrinsicSize.height <= 0) {
    final width = math.min(cappedWidth, fallbackWidth);
    final height = math.min(cappedHeight, fallbackHeight);
    return Size(width, height);
  }
  final aspectRatio = intrinsicSize.width / intrinsicSize.height;
  var width = math.min(intrinsicSize.width, cappedWidth);
  var height = width / aspectRatio;
  if (height > cappedHeight && cappedHeight > 0) {
    height = cappedHeight;
    width = height * aspectRatio;
  }
  return Size(width, height);
}

double _resolvePreviewContentWidth({
  required double imageWidth,
  required double minimumWidth,
  required double maxWidth,
}) {
  if (imageWidth <= 0 ||
      !imageWidth.isFinite ||
      minimumWidth <= 0 ||
      maxWidth <= 0) {
    return imageWidth;
  }
  return math.min(math.max(imageWidth, minimumWidth), maxWidth);
}

Size _expandPreviewImageSizeForWidth({
  required Size size,
  required double targetWidth,
  required double maxHeight,
}) {
  if (size.width <= 0 ||
      size.height <= 0 ||
      !size.width.isFinite ||
      !size.height.isFinite ||
      targetWidth <= 0 ||
      maxHeight <= 0) {
    return size;
  }
  if (size.width >= targetWidth) {
    return size;
  }
  final aspectRatio = size.width / size.height;
  if (!aspectRatio.isFinite || aspectRatio <= 0) {
    return size;
  }
  final expandedHeight = targetWidth / aspectRatio;
  if (expandedHeight <= maxHeight) {
    return Size(targetWidth, expandedHeight);
  }
  return size;
}

String _mediaDecodeGuardKey(String metadataId) =>
    '$_mediaDecodeGuardKeyPrefix$metadataId';

Future<bool> _isImagePreviewAllowed(
  File file, {
  required FileMetadataData metadata,
}) async {
  final guardKey = _mediaDecodeGuardKey(metadata.id);
  if (!MediaDecodeGuard.instance.allowAttempt(guardKey)) {
    return false;
  }
  late final FileStat stat;
  try {
    stat = await file.stat();
  } on FileSystemException {
    return false;
  }
  final cacheKey = _imagePreviewValidationCacheKey(
    file: file,
    metadata: metadata,
    stat: stat,
  );
  if (_allowedImagePreviewValidationKeys.remove(cacheKey)) {
    _allowedImagePreviewValidationKeys.add(cacheKey);
    return true;
  }
  final allowed = await isSafeImageFile(file, _attachmentImageDecodeLimits);
  if (!allowed) {
    MediaDecodeGuard.instance.registerFailure(guardKey);
    return false;
  }
  MediaDecodeGuard.instance.registerSuccess(guardKey);
  _rememberAllowedImagePreview(cacheKey);
  return true;
}

Object _imagePreviewValidationRequestKey({
  required File file,
  required FileMetadataData metadata,
}) {
  return (
    path: file.path,
    id: metadata.id.trim(),
    sizeBytes: metadata.sizeBytes,
    width: metadata.width,
    height: metadata.height,
    mimeType: metadata.mimeType?.trim().toLowerCase(),
  );
}

Object _imagePreviewValidationCacheKey({
  required File file,
  required FileMetadataData metadata,
  required FileStat stat,
}) {
  return (
    path: file.path,
    id: metadata.id.trim(),
    sizeBytes: metadata.sizeBytes,
    width: metadata.width,
    height: metadata.height,
    mimeType: metadata.mimeType?.trim().toLowerCase(),
    fileSize: stat.size,
    modifiedAt: stat.modified.millisecondsSinceEpoch,
  );
}

void _rememberAllowedImagePreview(Object key) {
  _allowedImagePreviewValidationKeys
    ..remove(key)
    ..add(key);
  while (_allowedImagePreviewValidationKeys.length >
      _attachmentImagePreviewValidationCacheMaxEntries) {
    _allowedImagePreviewValidationKeys.remove(
      _allowedImagePreviewValidationKeys.first,
    );
  }
}

class _FileAttachment extends StatefulWidget {
  const _FileAttachment({
    required this.metadata,
    required this.hasLocalFile,
    this.downloadDelegate,
    this.metadataReloadDelegate,
    this.typeReport,
    this.galleryTapMode = false,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
  });

  final FileMetadataData metadata;
  final bool hasLocalFile;
  final AttachmentDownloadDelegate? downloadDelegate;
  final AttachmentMetadataReloadDelegate? metadataReloadDelegate;
  final FileTypeReport? typeReport;
  final bool galleryTapMode;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  State<_FileAttachment> createState() => _FileAttachmentState();
}

class _AttachmentDownloadCancelledException implements Exception {
  const _AttachmentDownloadCancelledException();
}

class _FileAttachmentState extends State<_FileAttachment>
    with AutomaticKeepAliveClientMixin<_FileAttachment> {
  _FileAttachmentAction? _activeAction;
  late final AxiPopoverController _actionsController;
  String? _downloadedLocalPath;
  String? _missingLocalPath;
  String? _error;

  bool get _busy => _activeAction != null;

  String? get _effectiveLocalPath {
    if (widget.metadataReloadDelegate?.usesLiveAvailability == true) {
      final path = widget.metadata.path?.trim();
      return widget.hasLocalFile && path?.isNotEmpty == true ? path : null;
    }
    final downloadedPath = _downloadedLocalPath?.trim();
    if (downloadedPath?.isNotEmpty == true &&
        downloadedPath != _missingLocalPath) {
      return downloadedPath;
    }
    final metadataPath = widget.metadata.path?.trim();
    if (widget.hasLocalFile &&
        metadataPath?.isNotEmpty == true &&
        metadataPath != _missingLocalPath) {
      return metadataPath;
    }
    return null;
  }

  @override
  bool get wantKeepAlive => _busy || _error != null;

  @override
  void initState() {
    super.initState();
    _actionsController = AxiPopoverController();
  }

  @override
  void didUpdateWidget(covariant _FileAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metadata.id != widget.metadata.id ||
        oldWidget.metadata.path != widget.metadata.path) {
      _downloadedLocalPath = null;
      _missingLocalPath = null;
    }
  }

  @override
  void dispose() {
    _actionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final metadata = widget.metadata;
    final FileTypeReport report =
        widget.typeReport ?? metadata.declaredTypeReport;
    final url = metadata.sourceUrls == null || metadata.sourceUrls!.isEmpty
        ? null
        : metadata.sourceUrls!.first;
    final localPath = _effectiveLocalPath;
    final localFile = localPath == null ? null : File(localPath);
    final hasLocalFile = localFile != null;
    final canDownload = url != null || widget.downloadDelegate != null;
    final saveEnabled = hasLocalFile || canDownload;
    final shareEnabled = hasLocalFile || canDownload;
    final previewKind = resolveAttachmentPreviewKind(
      report: report,
      fileName: metadata.filename,
      path: metadata.path,
      declaredMimeType: metadata.mimeType,
    );
    final previewEnabled =
        (hasLocalFile || canDownload) && previewKind?.isDocument == true;
    final sendEnabled = metadata.id.trim().isNotEmpty;
    final String saveTooltip = hasLocalFile
        ? l10n.chatAttachmentExportConfirm
        : l10n.chatAttachmentDownloadAndSave;
    final String shareTooltip = hasLocalFile
        ? l10n.chatActionShare
        : l10n.chatAttachmentDownloadAndShare;
    final String previewTooltip = hasLocalFile
        ? l10n.chatAttachmentPreview
        : l10n.chatAttachmentDownloadAndPreview;
    final border = context.borderSide;
    final Widget attachmentIcon = DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.muted,
        shape: SquircleBorder(
          cornerRadius: context.radii.squircle,
          side: border,
        ),
      ),
      child: SizedBox.square(
        dimension: sizing.iconButtonTapTarget,
        child: Icon(LucideIcons.paperclip, size: sizing.iconButtonIconSize),
      ),
    );
    final sizeLabel = _formatAttachmentSize(
      bytes: metadata.sizeBytes,
      hasLocalFile: hasLocalFile,
      l10n: l10n,
    );
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    if (galleryLayout != null && !hasLocalFile) {
      return _GalleryDownloadCard(
        layout: galleryLayout,
        metadata: metadata,
        details: widget.messageDetails,
        icon: LucideIcons.paperclip,
        label: l10n.chatAttachmentDownload,
        downloading: _activeAction == _FileAttachmentAction.download,
        error: _error,
        onPressed: !_busy && widget.downloadDelegate != null
            ? _downloadFile
            : null,
      );
    }
    final fileNameStyle = context.designMode.isRefined
        ? context.textTheme.fieldLabel
        : context.textTheme.small.copyWith(fontWeight: FontWeight.w600);
    if (!hasLocalFile &&
        widget.downloadDelegate != null &&
        !widget.galleryTapMode) {
      return _AttachmentSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: spacing.xs,
          children: [
            _AttachmentFileNameText(
              filename: metadata.filename,
              style: fileNameStyle,
            ),
            Text(sizeLabel, style: context.textTheme.metadata),
            if (_error case final error?)
              Semantics(liveRegion: true, child: AxiErrorText(error)),
            AxiButton.primary(
              size: AxiButtonSize.sm,
              leading: Icon(
                LucideIcons.download,
                size: sizing.menuItemIconSize,
              ),
              loading: _activeAction == _FileAttachmentAction.download,
              onPressed: _busy ? null : _downloadFile,
              child: Text(
                _error == null ? l10n.commonDownload : l10n.commonRetry,
              ),
            ),
            if (widget.messageDetails.isNotEmpty)
              _AttachmentTimelineDetails(
                details: widget.messageDetails,
                detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
              ),
          ],
        ),
      );
    }
    final menuButton = AxiPopover(
      controller: _actionsController,
      closeOnTapOutside: true,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      popover: (context) {
        return AxiMenu(
          actions: [
            AxiMenuAction(
              key: (metadata.id, 'save'),
              icon: LucideIcons.save,
              label: saveTooltip,
              onPressed: () {
                _actionsController.hide();
                _saveAttachment();
              },
              enabled: saveEnabled && !_busy,
            ),
            AxiMenuAction(
              key: (metadata.id, 'share'),
              icon: LucideIcons.share2,
              label: shareTooltip,
              onPressed: () {
                _actionsController.hide();
                _shareAttachment();
              },
              enabled: shareEnabled && !_busy,
            ),
            AxiMenuAction(
              key: (metadata.id, 'send'),
              icon: LucideIcons.send,
              label: l10n.commonSend,
              onPressed: () {
                _actionsController.hide();
                _sendAttachment();
              },
              enabled: sendEnabled && !_busy,
            ),
            if (previewEnabled)
              AxiMenuAction(
                key: (metadata.id, 'preview'),
                icon: LucideIcons.eye,
                label: previewTooltip,
                onPressed: () {
                  _actionsController.hide();
                  _previewAttachment();
                },
                enabled: !_busy,
              ),
          ],
        );
      },
      child: AxiIconButton.raw(
        variant: galleryLayout == null
            ? AxiIconButtonVariant.ghost
            : AxiIconButtonVariant.secondary,
        iconData: Icons.more_horiz,
        semanticLabel: l10n.commonMoreOptions,
        tooltip: l10n.commonMoreOptions,
        loading: _busy,
        iconSize: galleryLayout == null
            ? sizing.menuItemIconSize
            : sizing.inputSuffixIconSize,
        buttonSize: galleryLayout == null
            ? sizing.menuItemHeight
            : sizing.compactControlSize,
        tapTargetSize: galleryLayout == null
            ? sizing.menuItemHeight
            : sizing.compactControlTapTarget,
        onPressed: _busy ? null : _actionsController.toggle,
      ),
    );
    if (widget.galleryTapMode) {
      if (galleryLayout != null) {
        return AttachmentPreviewTapTarget(
          onTap: _busy ? null : _handleGalleryFileTap,
          label: previewEnabled ? previewTooltip : l10n.commonMoreOptions,
          busy: _busy,
          onLongPress: _busy ? null : _actionsController.show,
          child: AttachmentGalleryCardContent(
            layout: galleryLayout,
            preview: attachmentIcon,
            filename: metadata.filename,
            caption: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.xxs,
              children: [
                _AttachmentMetadataSummary(
                  metadata: metadata,
                  hasLocalFile: hasLocalFile,
                  details: widget.messageDetails,
                  detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
                  wrapDetails: true,
                ),
                if (_error case final error?)
                  Semantics(liveRegion: true, child: AxiErrorText(error)),
              ],
            ),
            actions: (child: menuButton, width: sizing.compactControlTapTarget),
          ),
        );
      }
      return AttachmentPreviewTapTarget(
        onTap: _busy ? null : _handleGalleryFileTap,
        label: previewEnabled ? previewTooltip : l10n.commonMoreOptions,
        busy: _busy,
        onLongPress: _busy ? null : _actionsController.show,
        child: _AttachmentSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: spacing.s,
            children: [
              Wrap(
                spacing: spacing.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [attachmentIcon, menuButton],
              ),
              _AttachmentFileNameText(
                filename: metadata.filename,
                style: fileNameStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                sizeLabel,
                maxLines: context.designMode.isRefined ? null : 1,
                overflow: context.designMode.isRefined
                    ? TextOverflow.clip
                    : TextOverflow.ellipsis,
                style: context.designMode.isRefined
                    ? context.textTheme.metadata
                    : context.textTheme.small.copyWith(
                        color: colors.mutedForeground,
                      ),
              ),
              if (_error case final error?)
                Semantics(liveRegion: true, child: AxiErrorText(error)),
              if (widget.messageDetails.isNotEmpty)
                _AttachmentTimelineDetails(
                  details: widget.messageDetails,
                  detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
                ),
            ],
          ),
        ),
      );
    }
    return _AttachmentSurface(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.xs,
        children: [
          _AttachmentFileNameText(
            filename: metadata.filename,
            style: fileNameStyle,
          ),
          Text(sizeLabel, style: context.textTheme.metadata),
          if (_error case final error?)
            Semantics(liveRegion: true, child: AxiErrorText(error)),
          Wrap(
            spacing: spacing.xs,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (previewEnabled)
                AxiButton.outline(
                  size: AxiButtonSize.sm,
                  loading: _activeAction == _FileAttachmentAction.preview,
                  onPressed: _busy ? null : _previewAttachment,
                  child: Text(previewTooltip),
                )
              else if (saveEnabled)
                AxiButton.outline(
                  size: AxiButtonSize.sm,
                  loading: _activeAction == _FileAttachmentAction.save,
                  onPressed: _busy ? null : _saveAttachment,
                  child: Text(saveTooltip),
                ),
              menuButton,
            ],
          ),
          if (widget.messageDetails.isNotEmpty)
            _AttachmentTimelineDetails(
              details: widget.messageDetails,
              detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
            ),
        ],
      ),
    );
  }

  Future<void> _downloadFile() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _activeAction = _FileAttachmentAction.download;
      _error = null;
    });
    updateKeepAlive();
    try {
      final path = await _resolveLocalPathAfterConfirmation(
        requireConfirmation: true,
        typeReport: widget.typeReport,
      );
      if (path == null && mounted) {
        _reportFailure(l10n.chatAttachmentUnavailable);
      }
    } on _AttachmentDownloadCancelledException {
      return;
    } on XmppFileTooBigException catch (error) {
      if (mounted) {
        _reportFailure(_attachmentTooLargeMessage(l10n, error.maxBytes));
      }
    } on Exception {
      if (mounted) _reportFailure(l10n.chatAttachmentUnavailable);
    } finally {
      if (mounted) {
        setState(() => _activeAction = null);
        updateKeepAlive();
      }
    }
  }

  void _sendAttachment() {
    if (_busy) return;
    openSingleAttachmentComposeDraft(
      context: context,
      metadata: widget.metadata,
    );
  }

  void _handleGalleryFileTap() {
    if (_busy) return;
    _actionsController.toggle();
  }

  Future<void> _saveAttachment() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _error = null;
      _activeAction = _FileAttachmentAction.save;
    });
    updateKeepAlive();
    try {
      await saveAttachmentToDevice(
        context,
        filename: widget.metadata.filename,
        onFailure: _reportFailure,
        prepareFile: () async {
          final path = await _resolveLocalPath(
            existingPath: _effectiveLocalPath,
            requireConfirmation: true,
            typeReport: widget.typeReport,
          );
          if (!mounted) return null;
          if (path == null || path.trim().isEmpty) {
            _reportFailure(l10n.chatAttachmentUnavailable);
            return null;
          }
          final file = File(path);
          final report = await inspectFileType(
            file: file,
            declaredMimeType: widget.metadata.mimeType,
            fileName: widget.metadata.filename,
          );
          if (!mounted) return null;
          final allowed = await confirmExportAllowed(
            context,
            metadata: widget.metadata,
            report: report,
            confirmLabel: l10n.chatAttachmentExportConfirm,
          );
          if (!allowed) throw const ExportCancelledException();
          if (!mounted) return null;
          return file;
        },
      );
    } on _AttachmentDownloadCancelledException {
      return;
    } on XmppFileTooBigException catch (error) {
      if (!mounted) return;
      _reportFailure(_attachmentTooLargeMessage(l10n, error.maxBytes));
    } on Exception {
      if (!mounted) return;
      _reportFailure(l10n.chatAttachmentUnavailable);
    } finally {
      if (mounted) {
        setState(() {
          _activeAction = null;
        });
        updateKeepAlive();
      }
    }
  }

  Future<void> _shareAttachment() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _error = null;
      _activeAction = _FileAttachmentAction.share;
    });
    updateKeepAlive();
    try {
      final path = await _resolveLocalPath(
        existingPath: _effectiveLocalPath,
        requireConfirmation: true,
        typeReport: widget.typeReport,
      );
      if (!mounted) return;
      final trimmedPath = path?.trim();
      if (trimmedPath == null || trimmedPath.isEmpty) {
        _reportFailure(l10n.chatAttachmentUnavailable);
        return;
      }
      final file = File(trimmedPath);
      final report = await inspectFileType(
        file: file,
        declaredMimeType: widget.metadata.mimeType,
        fileName: widget.metadata.filename,
      );
      if (!mounted) return;
      final allowed = await confirmExportAllowed(
        context,
        metadata: widget.metadata,
        report: report,
        confirmLabel: l10n.chatActionShare,
      );
      if (!allowed || !mounted) return;
      final approved = await _confirmAttachmentShare(context);
      if (!mounted) return;
      if (approved != true) return;
      await shareAttachmentFromFile(
        context,
        file: file,
        filename: widget.metadata.filename,
        skipConfirm: true,
        onFailure: _reportFailure,
      );
    } on _AttachmentDownloadCancelledException {
      return;
    } on XmppFileTooBigException catch (error) {
      if (!mounted) return;
      _reportFailure(_attachmentTooLargeMessage(l10n, error.maxBytes));
    } on Exception {
      if (!mounted) return;
      _reportFailure(l10n.chatAttachmentUnavailable);
    } finally {
      if (mounted) {
        setState(() {
          _activeAction = null;
        });
        updateKeepAlive();
      }
    }
  }

  Future<void> _previewAttachment() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _error = null;
      _activeAction = _FileAttachmentAction.preview;
    });
    updateKeepAlive();
    try {
      final path = await _resolveLocalPath(
        existingPath: _effectiveLocalPath,
        requireConfirmation: true,
        typeReport: widget.typeReport,
      );
      if (!mounted) return;
      final trimmedPath = path?.trim();
      if (trimmedPath == null || trimmedPath.isEmpty) {
        _reportFailure(l10n.chatAttachmentUnavailable);
        return;
      }
      final file = File(trimmedPath);
      final report = await inspectFileType(
        file: file,
        declaredMimeType: widget.metadata.mimeType,
        fileName: widget.metadata.filename,
      );
      if (!mounted) return;
      final allowed = await confirmExportAllowed(
        context,
        metadata: widget.metadata,
        report: report,
        confirmLabel: l10n.chatAttachmentPreview,
      );
      if (!allowed || !mounted) return;
      final previewData = await resolveAttachmentPreviewData(
        file: file,
        attachment: attachmentPreviewSourceFromMetadata(
          metadata: widget.metadata,
          file: file,
        ),
        typeReport: report,
      );
      if (!mounted) return;
      if (previewData == null || !previewData.kind.opensDialog) {
        _reportFailure(l10n.chatAttachmentUnavailable);
        return;
      }
      await showAttachmentPreviewDialog(
        context: context,
        data: previewData,
        closeTooltip: l10n.commonClose,
        actions: localAttachmentPreviewDialogActions(
          ownerContext: context,
          file: file,
          metadata: widget.metadata,
          report: report,
          l10n: l10n,
        ),
      );
    } on _AttachmentDownloadCancelledException {
      return;
    } on XmppFileTooBigException catch (error) {
      if (!mounted) return;
      _reportFailure(_attachmentTooLargeMessage(l10n, error.maxBytes));
    } on Exception {
      if (!mounted) return;
      _reportFailure(l10n.chatAttachmentUnavailable);
    } finally {
      if (mounted) {
        setState(() {
          _activeAction = null;
        });
        updateKeepAlive();
      }
    }
  }

  void _reportFailure(String message) {
    if (!mounted) return;
    setState(() => _error = message);
    updateKeepAlive();
  }

  Future<String?> _downloadAndResolvePath() async {
    final downloadDelegate = widget.downloadDelegate;
    final reloadDelegate = widget.metadataReloadDelegate;
    if (downloadDelegate == null || reloadDelegate == null) return null;
    final downloaded = await downloadDelegate.download();
    if (!mounted || !downloaded) return null;
    final refreshed = await reloadDelegate.reload();
    final refreshedPath = refreshed?.path?.trim();
    if (refreshedPath == null || refreshedPath.isEmpty) return null;
    final refreshedFile = File(refreshedPath);
    if (!await refreshedFile.exists()) return null;
    if (!reloadDelegate.usesLiveAvailability) {
      _downloadedLocalPath = refreshedFile.path;
      _missingLocalPath = null;
    }
    return refreshedFile.path;
  }

  Future<String?> _resolveLocalPath({
    required String? existingPath,
    bool requireConfirmation = false,
    FileTypeReport? typeReport,
  }) async {
    final resolvedExisting = existingPath?.trim();
    final existingFile = resolvedExisting == null || resolvedExisting.isEmpty
        ? null
        : File(resolvedExisting);
    if (await existingFile?.exists() ?? false) return existingFile!.path;
    if (!mounted) return null;
    if (context
            .getInheritedWidgetOfExactType<_AttachmentSurfaceScope>()
            ?.galleryLayout !=
        null) {
      final reloadDelegate = widget.metadataReloadDelegate;
      if (reloadDelegate != null && reloadDelegate.usesLiveAvailability) {
        await reloadDelegate.reload();
      } else {
        _missingLocalPath = resolvedExisting;
      }
      return null;
    }
    return _resolveLocalPathAfterConfirmation(
      requireConfirmation: requireConfirmation,
      typeReport: typeReport,
    );
  }

  Future<String?> _resolveLocalPathAfterConfirmation({
    required bool requireConfirmation,
    FileTypeReport? typeReport,
  }) async {
    final allowed = await _confirmDownloadAllowed(
      context,
      metadata: widget.metadata,
      report: typeReport,
      requireConfirmation: requireConfirmation,
    );
    if (!allowed || !mounted) {
      throw const _AttachmentDownloadCancelledException();
    }
    return _downloadAndResolvePath();
  }
}

class _GalleryDownloadCard extends StatelessWidget {
  const _GalleryDownloadCard({
    required this.layout,
    required this.metadata,
    required this.details,
    required this.icon,
    required this.label,
    required this.downloading,
    required this.error,
    required this.onPressed,
  });

  final AttachmentGalleryLayout layout;
  final FileMetadataData metadata;
  final List<InlineSpan> details;
  final IconData icon;
  final String label;
  final bool downloading;
  final String? error;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final galleryError =
        error ?? _AttachmentSurfaceScope.maybeOf(context)?.galleryPreviewError;
    return AttachmentPreviewTapTarget(
      onTap: onPressed,
      label: label,
      busy: downloading,
      child: AttachmentGalleryCardContent(
        layout: layout,
        filename: metadata.filename,
        preview: Icon(
          icon,
          size: sizing.iconButtonIconSize,
          color: context.colorScheme.mutedForeground,
        ),
        caption: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.spacing.xxs,
          children: [
            _AttachmentMetadataSummary(
              metadata: metadata,
              hasLocalFile: false,
              details: details,
              detailOpticalOffsetFactors: const {},
              wrapDetails: true,
            ),
            if (galleryError case final message?)
              Semantics(liveRegion: true, child: AxiErrorText(message)),
          ],
        ),
        actions: (
          width: sizing.compactControlTapTarget,
          child: AxiIconButton.secondary(
            iconData: LucideIcons.download,
            tooltip: label,
            semanticLabel: label,
            iconSize: sizing.inputSuffixIconSize,
            buttonSize: sizing.compactControlSize,
            tapTargetSize: sizing.compactControlTapTarget,
            loading: downloading,
            onPressed: downloading ? null : onPressed,
          ),
        ),
      ),
    );
  }
}

class _GalleryImageMenu extends StatefulWidget {
  const _GalleryImageMenu({required this.actions, required this.busy});

  final List<AxiMenuAction> actions;
  final bool busy;

  @override
  State<_GalleryImageMenu> createState() => _GalleryImageMenuState();
}

class _GalleryImageMenuState extends State<_GalleryImageMenu> {
  final AxiPopoverController _controller = AxiPopoverController();
  final FocusNode _buttonFocus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    return AxiPopover(
      controller: _controller,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      popover: (_) => AxiMenu(actions: widget.actions),
      child: AxiIconButton.raw(
        variant: AxiIconButtonVariant.secondary,
        iconData: Icons.more_horiz,
        semanticLabel: l10n.commonMoreOptions,
        tooltip: l10n.commonMoreOptions,
        focusNode: _buttonFocus,
        iconSize: sizing.inputSuffixIconSize,
        buttonSize: sizing.compactControlSize,
        tapTargetSize: sizing.compactControlTapTarget,
        loading: widget.busy,
        onPressed: widget.busy ? null : _controller.toggle,
      ),
    );
  }
}

class _EncryptedAttachment extends StatelessWidget {
  const _EncryptedAttachment({
    required this.metadata,
    required this.downloading,
    this.error,
    this.galleryTapMode = false,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
    required this.onPressed,
  });

  final FileMetadataData metadata;
  final bool downloading;
  final String? error;
  final bool galleryTapMode;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final openLabel = galleryTapMode
        ? l10n.commonDownload
        : l10n.chatAttachmentPreview;
    final openTooltip = galleryTapMode
        ? l10n.chatAttachmentDownload
        : l10n.chatAttachmentDownloadAndPreview;
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    if (galleryLayout != null) {
      return _GalleryDownloadCard(
        layout: galleryLayout,
        metadata: metadata,
        details: messageDetails,
        icon: LucideIcons.fileLock,
        label: openTooltip,
        downloading: downloading,
        error: error,
        onPressed: onPressed,
      );
    }
    final sizeLabel = _formatAttachmentSize(
      bytes: metadata.sizeBytes,
      hasLocalFile: false,
      l10n: l10n,
    );
    final preview = LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = galleryTapMode
            ? availableWidth
            : availableWidth * sizing.dialogMaxHeightFraction;
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox(
            width: width,
            child: _AttachmentGalleryAspectFrame(
              galleryTapMode: galleryTapMode,
              child: _AttachmentSurface(
                backgroundColor: colors.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.m,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.lock,
                          size: sizing.iconButtonIconSize,
                          color: colors.mutedForeground,
                        ),
                        SizedBox(width: spacing.s),
                        Expanded(
                          child: _AttachmentFileNameText(
                            filename: metadata.filename,
                            style: context.textTheme.small.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      sizeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.small.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                    if (error case final message?)
                      Semantics(liveRegion: true, child: AxiErrorText(message)),
                    Align(
                      alignment: galleryTapMode
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: AxiTooltip(
                        builder: (_) => Text(openTooltip),
                        child: AxiButton(
                          variant: AxiButtonVariant.secondary,
                          loading: downloading,
                          leading: galleryTapMode
                              ? Icon(
                                  LucideIcons.download,
                                  size: sizing.menuItemIconSize,
                                )
                              : null,
                          onPressed: onPressed,
                          child: Text(
                            downloading && !galleryTapMode
                                ? l10n.chatAttachmentLoading
                                : openLabel,
                          ),
                        ),
                      ),
                    ),
                    if (messageDetails.isNotEmpty)
                      _AttachmentTimelineDetails(
                        details: messageDetails,
                        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!galleryTapMode) {
      return preview;
    }
    return AttachmentPreviewTapTarget(
      onTap: onPressed,
      label: openTooltip,
      busy: downloading,
      child: preview,
    );
  }
}

class _RemoteImageAttachment extends StatelessWidget {
  const _RemoteImageAttachment({
    required this.metadata,
    required this.downloading,
    this.error,
    this.galleryTapMode = false,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
    required this.onPressed,
  });

  final FileMetadataData metadata;
  final bool downloading;
  final String? error;
  final bool galleryTapMode;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final openLabel = galleryTapMode
        ? l10n.commonDownload
        : l10n.chatAttachmentPreview;
    final openTooltip = galleryTapMode
        ? l10n.chatAttachmentDownload
        : l10n.chatAttachmentDownloadAndPreview;
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    if (galleryLayout != null) {
      return _GalleryDownloadCard(
        layout: galleryLayout,
        metadata: metadata,
        details: messageDetails,
        icon: LucideIcons.image,
        label: openTooltip,
        downloading: downloading,
        error: error,
        onPressed: onPressed,
      );
    }
    final sizeLabel = _formatAttachmentSize(
      bytes: metadata.sizeBytes,
      hasLocalFile: false,
      l10n: l10n,
    );
    final preview = LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = galleryTapMode
            ? availableWidth
            : availableWidth * sizing.dialogMaxHeightFraction;
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox(
            width: width,
            child: _AttachmentGalleryAspectFrame(
              galleryTapMode: galleryTapMode,
              child: _AttachmentSurface(
                backgroundColor: colors.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.m,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.image,
                          size: sizing.iconButtonIconSize,
                          color: colors.mutedForeground,
                        ),
                        SizedBox(width: spacing.s),
                        Expanded(
                          child: _AttachmentFileNameText(
                            filename: metadata.filename,
                            maxLines: context.designMode.isRefined ? 2 : 1,
                            style: context.designMode.isRefined
                                ? context.textTheme.fieldLabel
                                : context.textTheme.small.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      sizeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.designMode.isRefined
                          ? context.textTheme.metadata
                          : context.textTheme.small.copyWith(
                              color: colors.mutedForeground,
                            ),
                    ),
                    if (error case final message?)
                      Semantics(liveRegion: true, child: AxiErrorText(message)),
                    Align(
                      alignment: galleryTapMode
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: AxiTooltip(
                        builder: (_) => Text(openTooltip),
                        child: AxiButton(
                          variant: AxiButtonVariant.secondary,
                          loading: downloading,
                          leading: galleryTapMode
                              ? Icon(
                                  LucideIcons.download,
                                  size: sizing.menuItemIconSize,
                                )
                              : null,
                          onPressed: onPressed,
                          child: Text(
                            downloading && !galleryTapMode
                                ? l10n.chatAttachmentLoading
                                : openLabel,
                          ),
                        ),
                      ),
                    ),
                    if (messageDetails.isNotEmpty)
                      _AttachmentTimelineDetails(
                        details: messageDetails,
                        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!galleryTapMode) {
      return preview;
    }
    return AttachmentPreviewTapTarget(
      onTap: onPressed,
      label: openTooltip,
      busy: downloading,
      child: preview,
    );
  }
}

class _RemoteVideoAttachment extends StatelessWidget {
  const _RemoteVideoAttachment({
    required this.metadata,
    required this.downloading,
    this.error,
    this.galleryTapMode = false,
    required this.messageDetails,
    required this.detailOpticalOffsetFactors,
    required this.onPressed,
  });

  final FileMetadataData metadata;
  final bool downloading;
  final String? error;
  final bool galleryTapMode;
  final List<InlineSpan> messageDetails;
  final Map<int, double> detailOpticalOffsetFactors;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final openLabel = l10n.attachmentDownloadVideo;
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    if (galleryLayout != null) {
      return _GalleryDownloadCard(
        layout: galleryLayout,
        metadata: metadata,
        details: messageDetails,
        icon: LucideIcons.video,
        label: openLabel,
        downloading: downloading,
        error: error,
        onPressed: onPressed,
      );
    }
    final sizeLabel = _formatAttachmentSize(
      bytes: metadata.sizeBytes,
      hasLocalFile: false,
      l10n: l10n,
    );
    final preview = LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = galleryTapMode
            ? availableWidth
            : availableWidth * sizing.dialogMaxHeightFraction;
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox(
            width: width,
            child: _AttachmentGalleryAspectFrame(
              galleryTapMode: galleryTapMode,
              child: _AttachmentSurface(
                backgroundColor: colors.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.m,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.video,
                          size: sizing.iconButtonIconSize,
                          color: colors.mutedForeground,
                        ),
                        SizedBox(width: spacing.s),
                        Expanded(
                          child: _AttachmentFileNameText(
                            filename: metadata.filename,
                            maxLines: context.designMode.isRefined ? 2 : 1,
                            style: context.designMode.isRefined
                                ? context.textTheme.fieldLabel
                                : context.textTheme.small.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      sizeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.designMode.isRefined
                          ? context.textTheme.metadata
                          : context.textTheme.small.copyWith(
                              color: colors.mutedForeground,
                            ),
                    ),
                    if (error case final message?)
                      Semantics(liveRegion: true, child: AxiErrorText(message)),
                    Align(
                      alignment: galleryTapMode
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: AxiTooltip(
                        builder: (_) => Text(openLabel),
                        child: AxiButton(
                          variant: AxiButtonVariant.secondary,
                          loading: downloading,
                          leading: galleryTapMode
                              ? Icon(
                                  LucideIcons.download,
                                  size: sizing.menuItemIconSize,
                                )
                              : null,
                          onPressed: onPressed,
                          child: Text(
                            downloading && !galleryTapMode
                                ? l10n.chatAttachmentLoading
                                : openLabel,
                          ),
                        ),
                      ),
                    ),
                    if (messageDetails.isNotEmpty)
                      _AttachmentTimelineDetails(
                        details: messageDetails,
                        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!galleryTapMode) {
      return preview;
    }
    return AttachmentPreviewTapTarget(
      onTap: onPressed,
      label: openLabel,
      busy: downloading,
      child: preview,
    );
  }
}

class _AttachmentTimelineDetails extends StatelessWidget {
  const _AttachmentTimelineDetails({
    required this.details,
    required this.detailOpticalOffsetFactors,
  });

  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  Widget build(BuildContext context) {
    if (details.isEmpty) {
      return const SizedBox.shrink();
    }
    if (context.designMode.isRefined &&
        _AttachmentSurfaceScope.maybeOf(context)?.galleryTapMode == true) {
      return Text.rich(
        TextSpan(children: details),
        style: context.textTheme.metadata,
      );
    }
    return ChatInlineDetails(
      details: details,
      detailOpticalOffsetFactors: detailOpticalOffsetFactors,
    );
  }
}

class _CaptionedAttachmentMedia extends StatelessWidget {
  const _CaptionedAttachmentMedia({
    required this.metadata,
    required this.hasLocalFile,
    required this.details,
    required this.detailOpticalOffsetFactors,
    required this.media,
    this.stackFit = StackFit.loose,
    this.trailing,
    this.galleryActions,
    this.galleryError,
  });

  final FileMetadataData metadata;
  final bool? hasLocalFile;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;
  final Widget media;
  final StackFit stackFit;
  final Widget? trailing;
  final Widget? galleryActions;
  final String? galleryError;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final galleryLayout = _AttachmentSurfaceScope.maybeOf(
      context,
    )?.galleryLayout;
    if (galleryLayout != null) {
      return AttachmentGalleryCardContent(
        layout: galleryLayout,
        preview: media,
        filename: metadata.filename,
        caption: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: spacing.xxs,
          children: [
            _AttachmentMetadataSummary(
              metadata: metadata,
              hasLocalFile: hasLocalFile,
              details: details,
              detailOpticalOffsetFactors: detailOpticalOffsetFactors,
              wrapDetails: true,
            ),
            if (galleryError case final error?)
              Semantics(liveRegion: true, child: AxiErrorText(error)),
          ],
        ),
        actions: galleryActions == null
            ? null
            : (
                child: galleryActions!,
                width: context.sizing.compactControlTapTarget,
              ),
      );
    }
    final curveDepth = spacing.m;
    final metadataSummary = _AttachmentMetadataSummary(
      metadata: metadata,
      hasLocalFile: hasLocalFile,
      details: context.designMode.isRefined
          ? _attachmentPreviewDetailsWithColor(
              details,
              context.chatTheme.mediaForeground,
              sourceColor: colors.foreground,
              fallbackStyle: context.textTheme.attachmentMetadata,
            )
          : details,
      detailOpticalOffsetFactors: detailOpticalOffsetFactors,
      foregroundColor: context.designMode.isRefined
          ? context.chatTheme.mediaForeground
          : colors.foreground,
      supportingColor: context.designMode.isRefined
          ? context.chatTheme.mediaForeground
          : colors.foreground,
      titleStyle: context.designMode.isRefined
          ? context.textTheme.attachmentTitle
          : null,
      metadataStyle: context.designMode.isRefined
          ? context.textTheme.attachmentMetadata
          : null,
    );
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.s,
        context.designMode.isRefined ? spacing.s : spacing.l + curveDepth,
        spacing.s,
        spacing.s,
      ),
      child: trailing == null
          ? metadataSummary
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: IgnorePointer(child: metadataSummary)),
                SizedBox(width: spacing.s),
                trailing!,
              ],
            ),
    );
    final caption = trailing == null ? IgnorePointer(child: content) : content;
    if (context.designMode.isRefined) {
      return _AttachmentMediaLayers(media: media, vignette: caption);
    }
    return Stack(
      fit: stackFit,
      children: [
        media,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: CustomPaint(
            painter: _AttachmentVignettePainter.themed(context),
            child: caption,
          ),
        ),
      ],
    );
  }
}

class _AttachmentVignettePainter extends CustomPainter {
  const _AttachmentVignettePainter({
    required this.topColor,
    required this.bottomColor,
    required this.curveDepth,
  });

  factory _AttachmentVignettePainter.themed(BuildContext context) =>
      _AttachmentVignettePainter(
        topColor:
            (context.designMode.isRefined
                    ? context.chatTheme.mediaOverlay
                    : context.colorScheme.card)
                .withValues(alpha: context.motion.hiddenOpacity),
        bottomColor:
            (context.designMode.isRefined
                    ? context.chatTheme.mediaOverlay
                    : context.colorScheme.card)
                .withValues(alpha: context.motion.attachmentVignetteOpacity),
        curveDepth: context.spacing.m,
      );

  final Color topColor;
  final Color bottomColor;
  final double curveDepth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final shaderTop = math.min(curveDepth, size.height);
    final shaderRect = Rect.fromLTWH(
      0,
      shaderTop,
      size.width,
      math.max(curveDepth, size.height - shaderTop),
    );
    final path = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(size.width / 2, curveDepth * 2, size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(shaderRect);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AttachmentVignettePainter oldDelegate) =>
      topColor != oldDelegate.topColor ||
      bottomColor != oldDelegate.bottomColor ||
      curveDepth != oldDelegate.curveDepth;
}

class AttachmentCaptionDetails extends StatelessWidget {
  const AttachmentCaptionDetails({
    super.key,
    required this.sizeLabel,
    required this.style,
    this.details = const [],
    this.pendingLabel,
  });

  final String sizeLabel;
  final TextStyle style;
  final List<InlineSpan> details;
  final String? pendingLabel;

  @override
  Widget build(BuildContext context) {
    final pendingLabel = this.pendingLabel;
    return Semantics(
      container: true,
      child: Wrap(
        spacing: context.spacing.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (pendingLabel == null)
            Text(sizeLabel, style: style)
          else
            Stack(
              children: [
                Visibility.maintain(
                  visible: false,
                  child: ExcludeSemantics(child: Text(sizeLabel, style: style)),
                ),
                Positioned.fill(
                  child: Text(
                    pendingLabel,
                    style: style,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          for (final detail in details) Text.rich(detail, style: style),
        ],
      ),
    );
  }
}

class _AttachmentMetadataSummary extends StatelessWidget {
  const _AttachmentMetadataSummary({
    required this.metadata,
    required this.hasLocalFile,
    required this.details,
    required this.detailOpticalOffsetFactors,
    this.foregroundColor,
    this.supportingColor,
    this.titleStyle,
    this.metadataStyle,
    this.wrapDetails = false,
  });

  final FileMetadataData metadata;
  final bool? hasLocalFile;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;
  final Color? foregroundColor;
  final Color? supportingColor;
  final TextStyle? titleStyle;
  final TextStyle? metadataStyle;
  final bool wrapDetails;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final pendingLabel = hasLocalFile == null
        ? context.l10n.accessibilityLoadingLabel
        : null;
    final sizeLabel = _formatAttachmentSize(
      bytes: metadata.sizeBytes,
      hasLocalFile: hasLocalFile ?? true,
      l10n: context.l10n,
    );
    final resolvedForeground = foregroundColor ?? colors.foreground;
    final resolvedSupporting = supportingColor ?? colors.mutedForeground;
    if (wrapDetails || context.designMode.isRefined) {
      final supportingStyle = (metadataStyle ?? context.textTheme.metadata)
          .copyWith(color: resolvedSupporting);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.xs,
        children: [
          _AttachmentFileNameText(
            filename: metadata.filename,
            maxLines: 2,
            style: (titleStyle ?? context.textTheme.fieldLabel).copyWith(
              color: resolvedForeground,
            ),
          ),
          AttachmentCaptionDetails(
            sizeLabel: sizeLabel,
            details: details,
            style: supportingStyle,
            pendingLabel: pendingLabel,
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing.xxs,
      children: [
        _AttachmentFileNameText(
          filename: metadata.filename,
          maxLines: 2,
          style: context.textTheme.small.copyWith(
            color: resolvedForeground,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          pendingLabel ?? sizeLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.muted.copyWith(color: resolvedSupporting),
        ),
        if (details.isNotEmpty)
          _AttachmentTimelineDetails(
            details: details,
            detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          ),
      ],
    );
  }
}

class AttachmentGalleryCardContent extends StatelessWidget {
  const AttachmentGalleryCardContent({
    super.key,
    required this.layout,
    required this.preview,
    required this.caption,
    this.filename,
    this.actions,
  });

  final AttachmentGalleryLayout layout;
  final Widget preview;
  final Widget caption;
  final String? filename;
  final ({Widget child, double width})? actions;

  static double _listThumbnailWidth(BuildContext context, double width) =>
      math.min(context.sizing.listTileOneLineMinHeight, width / 2);

  bool _captionFitsBesideActions(BuildContext context, double width) {
    if (width < context.sizing.attachmentPreviewExtent) return false;
    final filename = this.filename;
    if (filename == null) return true;

    final style = DefaultTextStyle.of(context).style
        .merge(context.textTheme.fieldLabel)
        .copyWith(
          fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
        );
    final painter = TextPainter(
      text: TextSpan(
        text: sanitizeUnicodeControls(filename).value,
        style: style,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: width);
    final fits = !painter.didExceedMaxLines;
    painter.dispose();
    return fits;
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final actions = this.actions;
    return AxiModalSurface(
      backgroundColor: context.colorScheme.card,
      padding: EdgeInsets.all(spacing.s),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isList = layout == AttachmentGalleryLayout.list;
          final thumbnailWidth = isList
              ? _listThumbnailWidth(context, constraints.maxWidth)
              : null;
          final trailingActions =
              thumbnailWidth != null &&
              actions != null &&
              _captionFitsBesideActions(
                context,
                constraints.maxWidth -
                    thumbnailWidth -
                    actions.width -
                    spacing.s * 2,
              );
          final overlayActions =
              !isList &&
              actions != null &&
              constraints.maxWidth >=
                  sizing.iconButtonTapTarget + sizing.compactControlTapTarget;
          final thumbnail = SizedBox(
            width: thumbnailWidth,
            child: AspectRatio(
              aspectRatio: sizing.attachmentGalleryTileAspectRatio,
              child: ClipRect(
                child: ColoredBox(
                  color: context.colorScheme.muted,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      preview,
                      if (overlayActions)
                        Align(
                          alignment: AlignmentDirectional.topEnd,
                          child: actions.child,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: spacing.s,
            children: [
              if (isList)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.s,
                  children: [
                    thumbnail,
                    Expanded(child: caption),
                    if (trailingActions) actions.child,
                  ],
                )
              else ...[
                thumbnail,
                caption,
              ],
              if (actions != null && !trailingActions && !overlayActions)
                Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: actions.child,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AttachmentSurfaceScope extends InheritedWidget {
  const _AttachmentSurfaceScope({
    required this.galleryTapMode,
    required this.galleryLayout,
    required this.galleryPreviewError,
    required this.shape,
    required this.maxWidthFraction,
    required super.child,
  });

  final OutlinedBorder shape;
  final double maxWidthFraction;
  final bool galleryTapMode;
  final AttachmentGalleryLayout? galleryLayout;
  final String? galleryPreviewError;

  static _AttachmentSurfaceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AttachmentSurfaceScope>();

  @override
  bool updateShouldNotify(_AttachmentSurfaceScope oldWidget) =>
      galleryTapMode != oldWidget.galleryTapMode ||
      galleryLayout != oldWidget.galleryLayout ||
      galleryPreviewError != oldWidget.galleryPreviewError ||
      shape != oldWidget.shape ||
      maxWidthFraction != oldWidget.maxWidthFraction;
}

class _AttachmentSurface extends StatelessWidget {
  const _AttachmentSurface({
    required this.child,
    this.padding,
    this.backgroundColor,
    this.borderSide,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final BorderSide? borderSide;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final resolvedBackground = backgroundColor ?? colors.card;
    final resolvedBorder = borderSide ?? context.borderSide;
    final borderWidth = resolvedBorder.width;
    final scope = _AttachmentSurfaceScope.maybeOf(context);
    final OutlinedBorder baseShape =
        scope?.shape ?? ContinuousRectangleBorder(borderRadius: context.radius);
    final OutlinedBorder resolvedShape = baseShape.copyWith(
      side: resolvedBorder,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: resolvedBackground,
        shape: resolvedShape,
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: baseShape),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: (padding ?? EdgeInsets.all(spacing.m)).add(
            EdgeInsets.all(borderWidth),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _AttachmentError extends StatelessWidget {
  const _AttachmentError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final layout = _AttachmentSurfaceScope.maybeOf(context)?.galleryLayout;
    if (layout != null) {
      return AttachmentGalleryCardContent(
        layout: layout,
        preview: Icon(
          LucideIcons.fileWarning,
          size: sizing.iconButtonIconSize,
          color: colors.destructive,
        ),
        caption: Semantics(liveRegion: true, child: AxiErrorText(message)),
      );
    }
    return _AttachmentSurface(
      child: Row(
        children: [
          Icon(Icons.error_outline, size: sizing.iconButtonIconSize),
          SizedBox(width: spacing.s),
          Expanded(
            child: Text(
              message,
              style: context.textTheme.small.copyWith(
                color: colors.destructive,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> _confirmAttachmentShare(BuildContext context) async {
  final l10n = context.l10n;
  final approved = await confirm(
    context,
    title: l10n.chatActionShare,
    message: l10n.chatAttachmentExportMessage,
    confirmLabel: l10n.chatActionShare,
    cancelLabel: l10n.commonCancel,
    destructiveConfirm: false,
  );
  return approved == true;
}

Future<void> shareAttachmentFromFile(
  BuildContext context, {
  required File file,
  required String filename,
  bool skipConfirm = false,
  required ValueChanged<String> onFailure,
}) async {
  final l10n = context.l10n;
  if (!skipConfirm) {
    final confirmed = await _confirmAttachmentShare(context);
    if (!context.mounted) return;
    if (!confirmed) return;
  }
  final exists = await file.exists();
  if (!context.mounted) return;
  if (!exists) {
    onFailure(l10n.chatAttachmentUnavailableDevice);
    return;
  }
  if (defaultTargetPlatform == TargetPlatform.linux) {
    await saveAttachmentToDevice(
      context,
      file: file,
      filename: filename,
      skipConfirm: true,
      onFailure: onFailure,
    );
    return;
  }
  File? sharedFile;
  try {
    sharedFile = await _prepareShareAttachmentFile(
      file: file,
      filename: filename,
      fallbackName: l10n.chatAttachmentFallbackLabel,
    );
    if (!context.mounted) return;
    if (sharedFile == null) {
      onFailure(l10n.chatAttachmentUnavailable);
      return;
    }
    await SharePlus.instance.share(
      shareParamsForContext(context, files: <XFile>[XFile(sharedFile.path)]),
    );
  } on PlatformException {
    onFailure(l10n.chatAttachmentUnavailable);
  } on FileSystemException {
    onFailure(l10n.chatAttachmentUnavailable);
  } finally {
    if (sharedFile != null) {
      _scheduleShareCleanup(sharedFile);
    }
  }
}

Future<void> saveAttachmentToDevice(
  BuildContext context, {
  File? file,
  Future<File?> Function()? prepareFile,
  required String filename,
  bool skipConfirm = false,
  required ValueChanged<String> onFailure,
}) async {
  final l10n = context.l10n;
  if (!skipConfirm) {
    final approved = await confirm(
      context,
      title: l10n.chatAttachmentExportTitle,
      message: l10n.chatAttachmentExportMessage,
      confirmLabel: l10n.chatAttachmentExportConfirm,
      cancelLabel: l10n.chatAttachmentExportCancel,
      destructiveConfirm: false,
    );
    if (approved != true) {
      return;
    }
  }
  if (!context.mounted) return;
  final fallbackName = _resolveAttachmentFallbackName(
    fallbackPath: file == null ? '' : file.path,
    fallbackName: l10n.chatAttachmentFallbackLabel,
  );
  final resolvedName = sanitizeAttachmentFileName(
    rawName: filename,
    fallbackName: fallbackName,
    maxLength: _attachmentSaveNameMaxLength,
  );
  try {
    final result = await saveExportWithProgress(
      context,
      filename: resolvedName,
      format: p.extension(resolvedName).isEmpty
          ? resolvedName
          : p.extension(resolvedName).substring(1).toUpperCase(),
      prepare: (report) async {
        final File? source;
        if (prepareFile != null) {
          report(ExportStage.reading, null, null);
          try {
            source = await prepareFile();
          } on _AttachmentDownloadCancelledException {
            throw const ExportCancelledException();
          }
        } else {
          source = file;
        }
        if (source == null) return null;
        if (!await source.exists()) {
          onFailure(l10n.chatAttachmentUnavailableDevice);
          return null;
        }
        return source;
      },
      deleteSource: false,
      openFolderOnly: true,
    );
    if (result.outcome == ExportSaveOutcome.saved &&
        !exportSaveShouldWriteBytes(defaultTargetPlatform)) {
      final destination = result.destination;
      if (destination == null) throw StateError('Saved destination missing');
      await _applyDownloadProtections(File(destination));
    }
  } on PlatformException {
    onFailure(l10n.chatAttachmentUnavailable);
  } on FileSystemException {
    onFailure(l10n.chatAttachmentUnavailable);
  }
}

Future<File?> _prepareShareAttachmentFile({
  required File file,
  required String filename,
  required String fallbackName,
}) async {
  if (!await file.exists()) {
    return null;
  }
  final entityType = await FileSystemEntity.type(file.path, followLinks: false);
  if (entityType != FileSystemEntityType.file) {
    return null;
  }
  final shareDir = await _createAttachmentShareDir();
  final shareFileName = _sanitizeShareFileName(
    explicitName: filename,
    fallbackPath: file.path,
    fallbackName: fallbackName,
  );
  final sharePath = p.join(shareDir.path, shareFileName);
  final sharedFile = await file.copy(sharePath);
  await _applyDownloadProtections(sharedFile);
  return sharedFile;
}

Future<Directory> _createAttachmentShareDir() async {
  final shareRoot = await appOwnedTemporaryDirectory(_attachmentShareDirName);
  if (!await shareRoot.exists()) {
    await shareRoot.create(recursive: true);
  }
  await _cleanupAttachmentShareRoot(shareRoot);
  final timestamp = DateTime.now().microsecondsSinceEpoch;
  final shareDirName = '$_attachmentShareDirPrefix$timestamp';
  final shareDir = Directory(p.join(shareRoot.path, shareDirName));
  if (!await shareDir.exists()) {
    await shareDir.create(recursive: true);
  }
  return shareDir;
}

Future<void> _cleanupAttachmentShareRoot(Directory shareRoot) async {
  final cutoff = DateTime.now().subtract(_attachmentShareCleanupAge);
  try {
    await for (final entity in shareRoot.list(
      followLinks: _attachmentShareCleanupFollowLinks,
    )) {
      if (entity is! Directory) {
        continue;
      }
      final baseName = p.basename(entity.path);
      if (!baseName.startsWith(_attachmentShareDirPrefix)) {
        continue;
      }
      FileStat stat;
      try {
        stat = await entity.stat();
      } on Exception {
        continue;
      }
      if (stat.modified.isAfter(cutoff)) {
        continue;
      }
      try {
        await entity.delete(recursive: true);
      } on Exception {
        continue;
      }
    }
  } on Exception {
    return;
  }
}

String _sanitizeShareFileName({
  required String? explicitName,
  required String fallbackPath,
  required String fallbackName,
}) {
  final resolvedFallbackName = _resolveAttachmentFallbackName(
    fallbackPath: fallbackPath,
    fallbackName: fallbackName,
  );
  return sanitizeAttachmentFileName(
    rawName: explicitName,
    fallbackName: resolvedFallbackName,
    maxLength: _attachmentShareNameMaxLength,
  );
}

String _resolveAttachmentFallbackName({
  required String fallbackPath,
  required String fallbackName,
}) {
  final trimmedPath = fallbackPath.trim();
  if (trimmedPath.isNotEmpty) {
    return trimmedPath;
  }
  return fallbackName;
}

void _scheduleShareCleanup(File sharedFile) {
  final String parentName = p.basename(sharedFile.parent.path);
  if (!parentName.startsWith(_attachmentShareDirPrefix)) {
    return;
  }
  final Directory shareDir = sharedFile.parent;
  Timer(_attachmentShareCleanupDelay, () async {
    try {
      if (await shareDir.exists()) {
        await shareDir.delete(recursive: true);
      }
    } on Exception {
      return;
    }
  });
}

Future<void> _applyDownloadProtections(File destination) async {
  if (!await destination.exists()) {
    return;
  }
  if (Platform.isMacOS) {
    await _applyMacOsQuarantine(destination);
  }
  if (Platform.isWindows) {
    await _applyWindowsZoneIdentifier(destination);
  }
}

Future<void> _applyMacOsQuarantine(File destination) async {
  try {
    final value = _macOsQuarantineValue();
    await Process.run(_attachmentMacOsQuarantineCommand, [
      _attachmentMacOsQuarantineWriteArg,
      _attachmentMacOsQuarantineAttribute,
      value,
      destination.path,
    ]);
  } on Exception {
    return;
  }
}

Future<void> _applyWindowsZoneIdentifier(File destination) async {
  try {
    final zonePath =
        '${destination.path}$_attachmentWindowsZoneIdentifierSuffix';
    final zoneFile = File(zonePath);
    await zoneFile.writeAsString(_attachmentWindowsZoneIdentifierContent);
  } on Exception {
    return;
  }
}

String _macOsQuarantineValue() {
  final timestampSeconds =
      DateTime.now().millisecondsSinceEpoch ~/ _attachmentMillisecondsPerSecond;
  final timestampHex = timestampSeconds.toRadixString(
    _attachmentMacOsQuarantineRadix,
  );
  final parts = <String>[
    _attachmentMacOsQuarantineFlags,
    timestampHex,
    _attachmentMacOsQuarantineAgent,
    _attachmentMacOsQuarantineOrigin,
  ];
  return parts.join(_attachmentMacOsQuarantineSeparator);
}

void _showToast(
  AppLocalizations l10n,
  ShadToasterState? toaster,
  String message, {
  bool destructive = false,
}) {
  final toast = destructive
      ? FeedbackToast.error(title: l10n.toastWhoopsTitle, message: message)
      : FeedbackToast.info(title: l10n.toastHeadsUpTitle, message: message);
  toaster?.show(toast);
}

String _formatAttachmentSize({
  required int? bytes,
  required bool hasLocalFile,
  required AppLocalizations l10n,
}) {
  final status = hasLocalFile
      ? l10n.chatAttachmentOnThisDevice
      : l10n.chatAttachmentNotDownloadedYet;
  if (bytes == null || bytes <= 0) {
    return hasLocalFile
        ? '$status • ${l10n.chatAttachmentUnknownSize}'
        : status;
  }
  return '$status • ${_formatSize(bytes, l10n)}';
}

String _formatSize(int? bytes, AppLocalizations l10n) {
  if (bytes == null || bytes <= 0) return l10n.chatAttachmentUnknownSize;
  final units = [
    l10n.commonFileSizeUnitBytes,
    l10n.commonFileSizeUnitKilobytes,
    l10n.commonFileSizeUnitMegabytes,
    l10n.commonFileSizeUnitGigabytes,
    l10n.commonFileSizeUnitTerabytes,
  ];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 || unit == 0 ? 0 : 1)}\u00a0${units[unit]}';
}

String _attachmentTooLargeMessage(AppLocalizations l10n, int? maxBytes) {
  final resolvedLimit = maxBytes == null || maxBytes <= 0
      ? null
      : _formatSize(maxBytes, l10n);
  if (resolvedLimit == null) {
    return l10n.chatAttachmentTooLargeMessageDefault;
  }
  return l10n.chatAttachmentTooLargeMessage(resolvedLimit);
}
