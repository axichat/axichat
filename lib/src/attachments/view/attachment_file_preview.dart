// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/view/attachment_pdf_preview.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/file_type_detector.dart';
import 'package:axichat/src/common/media_decode_safety.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:charset_converter/charset_converter.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:video_player/video_player.dart';

export 'package:axichat/src/attachments/view/attachment_pdf_preview.dart';

enum AttachmentPreviewKind {
  image,
  video,
  pdf,
  calendar,
  text,
  unsupported;

  bool get isDocument => switch (this) {
    pdf || calendar || text => true,
    image || video || unsupported => false,
  };

  bool get opensDialog => switch (this) {
    AttachmentPreviewKind.image ||
    AttachmentPreviewKind.video ||
    AttachmentPreviewKind.pdf ||
    AttachmentPreviewKind.calendar ||
    AttachmentPreviewKind.text ||
    AttachmentPreviewKind.unsupported => true,
  };
}

const int _attachmentVideoPreviewMaxBytes = 64 * 1024 * 1024;
const int _attachmentVideoMaxPixels = 32 * 1024 * 1024;
const int _attachmentVideoMinBytes = 1;
const int _attachmentVideoMinDimensionPixels = 1;
const double _attachmentVideoMinDimension = 1.0;
const Duration _attachmentVideoInitTimeout = Duration(seconds: 3);
const String _attachmentPreviewDecodeGuardPrefix = 'attachment-preview:';

bool get supportsAttachmentVideoPlayback {
  if (kIsWeb) return true;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS => true,
    TargetPlatform.fuchsia ||
    TargetPlatform.linux ||
    TargetPlatform.windows => false,
  };
}

class AttachmentPreviewData {
  const AttachmentPreviewData._({
    required this.file,
    required this.attachment,
    required this.report,
    required this.kind,
    this.intrinsicSize,
    this.textContent,
    this.calendarModel,
    this.truncatedText = false,
  });

  factory AttachmentPreviewData.image({
    required File file,
    required Attachment attachment,
    required FileTypeReport report,
    Size? intrinsicSize,
  }) => AttachmentPreviewData._(
    file: file,
    attachment: attachment,
    report: report,
    kind: AttachmentPreviewKind.image,
    intrinsicSize: intrinsicSize,
  );

  factory AttachmentPreviewData.video({
    required File file,
    required Attachment attachment,
    required FileTypeReport report,
  }) => AttachmentPreviewData._(
    file: file,
    attachment: attachment,
    report: report,
    kind: AttachmentPreviewKind.video,
  );

  factory AttachmentPreviewData.pdf({
    required File file,
    required Attachment attachment,
    required FileTypeReport report,
  }) => AttachmentPreviewData._(
    file: file,
    attachment: attachment,
    report: report,
    kind: AttachmentPreviewKind.pdf,
  );

  factory AttachmentPreviewData.text({
    required File file,
    required Attachment attachment,
    required FileTypeReport report,
    required String textContent,
    required bool truncated,
  }) => AttachmentPreviewData._(
    file: file,
    attachment: attachment,
    report: report,
    kind: AttachmentPreviewKind.text,
    textContent: textContent,
    truncatedText: truncated,
  );

  factory AttachmentPreviewData.calendar({
    required File file,
    required Attachment attachment,
    required FileTypeReport report,
    required CalendarModel model,
    required String textContent,
  }) => AttachmentPreviewData._(
    file: file,
    attachment: attachment,
    report: report,
    kind: AttachmentPreviewKind.calendar,
    calendarModel: model,
    textContent: textContent,
  );

  factory AttachmentPreviewData.unsupported({
    required File file,
    required Attachment attachment,
    required FileTypeReport report,
  }) => AttachmentPreviewData._(
    file: file,
    attachment: attachment,
    report: report,
    kind: AttachmentPreviewKind.unsupported,
  );

  final File file;
  final Attachment attachment;
  final FileTypeReport report;
  final AttachmentPreviewKind kind;
  final Size? intrinsicSize;
  final String? textContent;
  final CalendarModel? calendarModel;
  final bool truncatedText;
}

class AttachmentPreviewDialogAction {
  const AttachmentPreviewDialogAction({
    required this.iconData,
    required this.tooltip,
    required this.onPressed,
    this.destructive = false,
    this.enabled = true,
  });

  final IconData iconData;
  final String tooltip;
  final FutureOr<void> Function(
    BuildContext context,
    ValueChanged<String> reportFailure,
  )
  onPressed;
  final bool destructive;
  final bool enabled;
}

Future<AttachmentPreviewData?> resolveAttachmentPreviewData({
  required File file,
  required Attachment attachment,
  FileTypeReport? typeReport,
}) async {
  final report =
      typeReport ??
      await inspectFileType(
        file: file,
        declaredMimeType: attachment.mimeType,
        fileName: attachment.fileName,
      );
  final kind = resolveAttachmentPreviewKind(
    report: report,
    fileName: attachment.fileName,
    path: attachment.path,
    declaredMimeType: attachment.mimeType,
  );
  if (kind == null) {
    return null;
  }
  switch (kind) {
    case AttachmentPreviewKind.image:
      final intrinsicSize = await resolveAttachmentPreviewSize(
        attachment: attachment,
        file: file,
      );
      return AttachmentPreviewData.image(
        file: file,
        attachment: attachment,
        report: report,
        intrinsicSize: intrinsicSize,
      );
    case AttachmentPreviewKind.video:
      return AttachmentPreviewData.video(
        file: file,
        attachment: attachment,
        report: report,
      );
    case AttachmentPreviewKind.pdf:
      return AttachmentPreviewData.pdf(
        file: file,
        attachment: attachment,
        report: report,
      );
    case AttachmentPreviewKind.calendar:
    case AttachmentPreviewKind.text:
      final textContent = await readAttachmentTextPreview(file);
      if (kind == AttachmentPreviewKind.calendar && !textContent.truncated) {
        try {
          final model = const CalendarIcsCodec().decode(
            textContent.content,
            validateInput: true,
            preserveCancelled: true,
            preserveImportedDates: true,
          );
          if (model.tasks.isNotEmpty || model.dayEvents.isNotEmpty) {
            return AttachmentPreviewData.calendar(
              file: file,
              attachment: attachment,
              report: report,
              model: const CalendarIcsCodec().toLocalSchedulingModel(model),
              textContent: textContent.content,
            );
          }
        } on FormatException {
          return AttachmentPreviewData.text(
            file: file,
            attachment: attachment,
            report: report,
            textContent: textContent.content,
            truncated: textContent.truncated,
          );
        }
      }
      return AttachmentPreviewData.text(
        file: file,
        attachment: attachment,
        report: report,
        textContent: textContent.content,
        truncated: textContent.truncated,
      );
    case AttachmentPreviewKind.unsupported:
      return AttachmentPreviewData.unsupported(
        file: file,
        attachment: attachment,
        report: report,
      );
  }
}

AttachmentPreviewKind? resolveAttachmentPreviewKind({
  required FileTypeReport report,
  required String fileName,
  required String? path,
  required String? declaredMimeType,
}) {
  final useDeclaredFallback = !report.hasReliableDetection;
  if (report.isDetectedImage ||
      (useDeclaredFallback && report.isDeclaredImage)) {
    return AttachmentPreviewKind.image;
  }
  if (report.isDetectedVideo ||
      (useDeclaredFallback && report.isDeclaredVideo)) {
    return AttachmentPreviewKind.video;
  }
  final preferredMime = resolveAttachmentPreviewMime(
    report: report,
    fileName: fileName,
    path: path,
    declaredMimeType: declaredMimeType,
  );
  if (isAttachmentPdfPreviewType(preferredMime)) {
    return AttachmentPreviewKind.pdf;
  }
  if (preferredMime == 'text/calendar' ||
      attachmentPreviewExtensionFromName(fileName) == '.ics') {
    return AttachmentPreviewKind.calendar;
  }
  if (isAttachmentTextPreviewType(preferredMime, fileName)) {
    return AttachmentPreviewKind.text;
  }
  return null;
}

String? resolveAttachmentPreviewMime({
  required FileTypeReport report,
  required String fileName,
  required String? path,
  required String? declaredMimeType,
}) {
  final preferredMime = normalizedAttachmentPreviewMime(
    report.preferredMimeType,
  );
  if (!_isGenericAttachmentPreviewMime(preferredMime)) {
    return preferredMime;
  }
  final extensionMime = normalizedAttachmentPreviewMime(
    report.extensionMimeType,
  );
  if (!_isGenericAttachmentPreviewMime(extensionMime)) {
    return extensionMime;
  }
  final declaredMime = normalizedAttachmentPreviewMime(declaredMimeType);
  if (!_isGenericAttachmentPreviewMime(declaredMime)) {
    return declaredMime;
  }
  return extensionBasedAttachmentPreviewMime(fileName, path);
}

String? normalizedAttachmentPreviewMime(String? mime) {
  final normalized = mime?.split(';').first.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return null;
  return normalized;
}

bool _isGenericAttachmentPreviewMime(String? mime) =>
    mime == null || mime == 'application/octet-stream';

bool isAttachmentPdfPreviewType(String? mime) =>
    normalizedAttachmentPreviewMime(mime) == 'application/pdf';

bool isAttachmentTextPreviewType(String? mime, String filename) {
  const textMimeWhitelist = <String>{
    'application/json',
    'application/xml',
    'application/rss+xml',
    'application/atom+xml',
    'application/x-yaml',
    'application/x-ndjson',
    'application/javascript',
    'application/ecmascript',
    'application/xhtml+xml',
    'application/rtf',
  };
  const textExtensions = <String>{
    '.txt',
    '.md',
    '.log',
    '.csv',
    '.tsv',
    '.yaml',
    '.yml',
    '.json',
    '.xml',
    '.ini',
    '.cfg',
    '.rtf',
  };
  final normalizedMime = normalizedAttachmentPreviewMime(mime);
  if (normalizedMime != null && normalizedMime.startsWith('text/')) {
    return true;
  }
  if (normalizedMime != null && textMimeWhitelist.contains(normalizedMime)) {
    return true;
  }
  final extension = attachmentPreviewExtensionFromName(filename);
  if (extension != null && textExtensions.contains(extension)) {
    return true;
  }
  return false;
}

String? extensionBasedAttachmentPreviewMime(String fileName, String? path) {
  final extension =
      attachmentPreviewExtensionFromName(fileName) ??
      attachmentPreviewExtensionFromName(path ?? '');
  if (extension == null) return null;
  return switch (extension) {
    '.md' => 'text/markdown',
    '.csv' => 'text/csv',
    '.tsv' => 'text/tab-separated-values',
    '.json' => 'application/json',
    '.xml' => 'application/xml',
    '.txt' => 'text/plain',
    '.yaml' || '.yml' => 'text/yaml',
    '.log' => 'text/plain',
    '.ini' || '.cfg' => 'text/plain',
    '.rtf' => 'application/rtf',
    _ => null,
  };
}

String? attachmentPreviewExtensionFromName(String name) {
  final index = name.lastIndexOf('.');
  if (index == -1) return null;
  return name.substring(index).toLowerCase();
}

Future<AttachmentTextPreviewResult> readAttachmentTextPreview(File file) async {
  const maxTextPreviewBytes = 256 * 1024;
  const truncationSuffix = '\n…';
  late final int totalBytes;
  try {
    totalBytes = await file.length();
  } on Exception {
    return const AttachmentTextPreviewResult(content: '', truncated: false);
  }
  final readSize = math.min(totalBytes, maxTextPreviewBytes);
  final bytes = <int>[];
  final stream = file.openRead(0, readSize);
  await for (final chunk in stream) {
    bytes.addAll(chunk);
  }
  final truncated = totalBytes > bytes.length;
  final decoded = await decodeAttachmentTextWithFallback(
    Uint8List.fromList(bytes),
  );
  return AttachmentTextPreviewResult(
    content: truncated ? '$decoded$truncationSuffix' : decoded,
    truncated: truncated,
  );
}

Future<String> decodeAttachmentTextWithFallback(Uint8List bytes) async {
  if (Platform.isMacOS) {
    return _decodeAttachmentTextWithDartCodecs(bytes);
  }
  const candidates = <String>['utf-8', 'utf-16', 'iso-8859-1'];
  for (final encoding in candidates) {
    try {
      return await CharsetConverter.decode(encoding, bytes);
    } on Exception {
      continue;
    }
  }
  return _decodeAttachmentTextWithDartCodecs(bytes);
}

String _decodeAttachmentTextWithDartCodecs(Uint8List bytes) {
  final utf16 = _decodeUtf16WithBom(bytes) ?? _decodeLikelyUtf16(bytes);
  if (utf16 != null) {
    return utf16;
  }
  try {
    return const Utf8Decoder().convert(bytes);
  } on FormatException {
    return const Latin1Decoder().convert(bytes);
  }
}

String? _decodeUtf16WithBom(Uint8List bytes) {
  if (bytes.length < 2) {
    return null;
  }
  if (bytes[0] == 0xff && bytes[1] == 0xfe) {
    return _decodeUtf16(bytes, littleEndian: true, offset: 2);
  }
  if (bytes[0] == 0xfe && bytes[1] == 0xff) {
    return _decodeUtf16(bytes, littleEndian: false, offset: 2);
  }
  return null;
}

String? _decodeLikelyUtf16(Uint8List bytes) {
  if (bytes.length < 4) {
    return null;
  }
  final sampleLength = math.min(bytes.length - bytes.length.remainder(2), 128);
  final pairs = sampleLength ~/ 2;
  var evenNulls = 0;
  var oddNulls = 0;
  for (var i = 0; i < sampleLength; i += 2) {
    if (bytes[i] == 0) {
      evenNulls++;
    }
    if (bytes[i + 1] == 0) {
      oddNulls++;
    }
  }
  if (oddNulls > pairs ~/ 2) {
    return _decodeUtf16(bytes, littleEndian: true);
  }
  if (evenNulls > pairs ~/ 2) {
    return _decodeUtf16(bytes, littleEndian: false);
  }
  return null;
}

String _decodeUtf16(
  Uint8List bytes, {
  required bool littleEndian,
  int offset = 0,
}) {
  final codeUnits = <int>[];
  for (var i = offset; i + 1 < bytes.length; i += 2) {
    final codeUnit = littleEndian
        ? bytes[i] | (bytes[i + 1] << 8)
        : (bytes[i] << 8) | bytes[i + 1];
    codeUnits.add(codeUnit);
  }
  return String.fromCharCodes(codeUnits);
}

class AttachmentTextPreviewResult {
  const AttachmentTextPreviewResult({
    required this.content,
    required this.truncated,
  });

  final String content;
  final bool truncated;
}

Future<Size?> resolveAttachmentPreviewSize({
  required Attachment attachment,
  required File file,
}) async {
  final width = attachment.width;
  final height = attachment.height;
  if (width != null && height != null && width > 0 && height > 0) {
    return Size(width.toDouble(), height.toDouble());
  }
  const maxImageHeaderBytes = 16 * 1024 * 1024;
  if (attachment.sizeBytes > maxImageHeaderBytes) {
    return null;
  }
  return readEncodedImageSize(
    file,
    maxBytes: maxImageHeaderBytes,
    timeout: const Duration(seconds: 5),
  );
}

Attachment attachmentPreviewSourceFromMetadata({
  required FileMetadataData metadata,
  required File file,
}) {
  return Attachment(
    path: file.path,
    fileName: metadata.filename,
    sizeBytes: metadata.sizeBytes ?? 0,
    mimeType: metadata.mimeType,
    width: metadata.width,
    height: metadata.height,
    metadataId: metadata.id,
  );
}

Future<void> showAttachmentPreviewDialog({
  required BuildContext context,
  required AttachmentPreviewData data,
  required String closeTooltip,
  List<AttachmentPreviewDialogAction> actions =
      const <AttachmentPreviewDialogAction>[],
}) async {
  if (!context.mounted) return;
  await showFadeScaleDialog<void>(
    context: context,
    semanticsLabel: sanitizeUnicodeControls(data.attachment.fileName).value,
    barrierDismissible: true,
    builder: (dialogContext) {
      return AttachmentPreviewDialog(
        data: data,
        closeTooltip: closeTooltip,
        actions: actions,
      );
    },
  );
}

class AttachmentPreviewDialog extends StatelessWidget {
  const AttachmentPreviewDialog({
    super.key,
    required this.data,
    required this.closeTooltip,
    this.actions = const <AttachmentPreviewDialogAction>[],
  });

  final AttachmentPreviewData data;
  final String closeTooltip;
  final List<AttachmentPreviewDialogAction> actions;

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final spacing = context.spacing;
    final sizing = context.sizing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : mediaSize.width;
        final availableHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : mediaSize.height;
        final maxWidth = math.max(0.0, availableWidth - spacing.xl);
        final maxHeight = math.max(0.0, availableHeight - spacing.xl);
        final actionRowHeight = sizing.iconButtonTapTarget;
        final metadataHeight = sizing.attachmentPreviewMetadataHeight;
        final previewMaxHeight = math.max(
          0.0,
          maxHeight - spacing.s - metadataHeight - spacing.s - actionRowHeight,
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
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxWidth,
                      maxHeight:
                          data.kind == AttachmentPreviewKind.image ||
                              data.kind == AttachmentPreviewKind.unsupported
                          ? double.infinity
                          : previewMaxHeight,
                    ),
                    child: AttachmentPreviewContent(
                      data: data,
                      maxWidth: maxWidth,
                      maxHeight: data.kind == AttachmentPreviewKind.unsupported
                          ? double.infinity
                          : previewMaxHeight,
                    ),
                  ),
                  SizedBox(height: spacing.s),
                  SizedBox(
                    width: maxWidth,
                    child: AttachmentPreviewMetadataSummary(
                      attachment: data.attachment,
                      typeLabel:
                          data.kind == AttachmentPreviewKind.calendar &&
                              context.designMode.isRefined
                          ? context.l10n.homeRailCalendar
                          : null,
                    ),
                  ),
                  SizedBox(height: spacing.s),
                  AttachmentPreviewActionRow(
                    closeTooltip: closeTooltip,
                    actions: actions,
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

class AttachmentPreviewActionRow extends StatefulWidget {
  const AttachmentPreviewActionRow({
    super.key,
    required this.closeTooltip,
    required this.actions,
    this.showClose = true,
  });

  final String closeTooltip;
  final List<AttachmentPreviewDialogAction> actions;
  final bool showClose;

  @override
  State<AttachmentPreviewActionRow> createState() =>
      _AttachmentPreviewActionRowState();
}

class _AttachmentPreviewActionRowState extends State<AttachmentPreviewActionRow>
    with AutomaticKeepAliveClientMixin<AttachmentPreviewActionRow> {
  int? _activeActionIndex;
  String? _error;

  @override
  bool get wantKeepAlive => _activeActionIndex != null || _error != null;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final spacing = context.spacing;
    final colors = context.colorScheme;
    final ghostColors = AttachmentPreviewGhostColors.resolve(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error case final error?)
          ColoredBox(
            color: colors.card,
            child: Padding(
              padding: EdgeInsets.all(spacing.s),
              child: Semantics(liveRegion: true, child: AxiErrorText(error)),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: spacing.xs,
          runSpacing: spacing.xs,
          children: [
            for (final action in widget.actions.asMap().entries)
              AxiIconButton.ghost(
                iconData: action.value.iconData,
                semanticLabel: action.value.tooltip,
                tooltip: action.value.tooltip,
                color: action.value.destructive
                    ? colors.destructive
                    : ghostColors.foreground,
                backgroundColor: ghostColors.background,
                loading: _activeActionIndex == action.key,
                onPressed: action.value.enabled && _activeActionIndex == null
                    ? () => _runAction(action.key, action.value)
                    : null,
              ),
            if (widget.showClose)
              AxiIconButton.ghost(
                iconData: LucideIcons.x,
                autofocus: true,
                semanticLabel: widget.closeTooltip,
                tooltip: widget.closeTooltip,
                color: ghostColors.foreground,
                backgroundColor: ghostColors.background,
                onPressed: _activeActionIndex == null
                    ? () => Navigator.of(context).pop()
                    : null,
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _runAction(
    int index,
    AttachmentPreviewDialogAction action,
  ) async {
    if (_activeActionIndex != null) return;
    setState(() {
      _activeActionIndex = index;
      _error = null;
    });
    updateKeepAlive();
    try {
      await action.onPressed(context, _reportFailure);
    } on PlatformException {
      if (mounted) _reportFailure(context.l10n.chatAttachmentUnavailable);
    } on FileSystemException {
      if (mounted) _reportFailure(context.l10n.chatAttachmentUnavailable);
    } finally {
      if (mounted) {
        setState(() {
          _activeActionIndex = null;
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
}

class AttachmentPreviewMetadataSummary extends StatelessWidget {
  const AttachmentPreviewMetadataSummary({
    super.key,
    required this.attachment,
    this.typeLabel,
  });

  final Attachment attachment;
  final String? typeLabel;

  @override
  Widget build(BuildContext context) {
    final ghostColors = AttachmentPreviewGhostColors.resolve(context);
    final spacing = context.spacing;
    final sizeLabel = _formatAttachmentPreviewSize(
      context,
      attachment.sizeBytes,
    );
    final mimeType = typeLabel ?? attachment.mimeType?.trim();
    final detailText = mimeType == null || mimeType.isEmpty
        ? sizeLabel
        : '$sizeLabel - $mimeType';
    return AxiSelectionArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sanitizeUnicodeControls(attachment.fileName).value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.small.copyWith(
              color: ghostColors.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: spacing.xxs),
          Text(
            detailText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.small.copyWith(
              color: ghostColors.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class AttachmentPreviewContent extends StatelessWidget {
  const AttachmentPreviewContent({
    super.key,
    required this.data,
    required this.maxWidth,
    required this.maxHeight,
  });

  final AttachmentPreviewData data;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return switch (data.kind) {
      AttachmentPreviewKind.image => AttachmentImagePreviewContent(
        key: ValueKey((data.attachment.metadataId, data.file.path)),
        data: data,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      AttachmentPreviewKind.pdf => AttachmentPdfPreviewContent(
        file: data.file,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      AttachmentPreviewKind.text => AttachmentTextPreviewContent(
        textContent: data.textContent ?? '',
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      AttachmentPreviewKind.calendar =>
        context.designMode.isRefined
            ? AttachmentCalendarPreviewContent(
                key: ValueKey((data.attachment.metadataId, data.file.path)),
                model: data.calendarModel!,
                textContent: data.textContent!,
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              )
            : AttachmentTextPreviewContent(
                textContent: data.textContent!,
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
      AttachmentPreviewKind.video => AttachmentVideoPreviewContent(
        data: data,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      AttachmentPreviewKind.unsupported => AttachmentUnsupportedPreviewContent(
        fileName: data.attachment.fileName,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
    };
  }
}

class AttachmentImagePreviewContent extends StatelessWidget {
  const AttachmentImagePreviewContent({
    super.key,
    required this.data,
    required this.maxWidth,
    required this.maxHeight,
  });

  final AttachmentPreviewData data;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final targetSize = AttachmentImageViewer.resolveViewportSize(
      context,
      imageSize: AttachmentPreviewSize(
        intrinsicSize: data.intrinsicSize,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ).resolve(context),
      maxWidth: maxWidth,
    );
    return SizedBox(
      width: targetSize.width,
      height: targetSize.height,
      child: AttachmentImageViewer(
        label: sanitizeUnicodeControls(data.attachment.fileName).value,
        file: data.file,
      ),
    );
  }
}

class AttachmentImageViewer extends StatefulWidget {
  const AttachmentImageViewer({
    super.key,
    required this.label,
    required this.file,
  }) : _fullscreen = false;

  const AttachmentImageViewer._fullscreen({
    required this.label,
    required this.file,
  }) : _fullscreen = true;

  final String label;
  final File file;
  final bool _fullscreen;

  static const int _controlCount = 4;

  static Size resolveViewportSize(
    BuildContext context, {
    required Size imageSize,
    required double maxWidth,
  }) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final width = math.min(
      maxWidth,
      math.max(
        imageSize.width,
        sizing.iconButtonTapTarget * _controlCount +
            spacing.xs * (_controlCount - 1) +
            spacing.s * 2,
      ),
    );
    return Size(
      width,
      math.max(
        imageSize.height,
        sizing.iconButtonTapTarget + _controlsHeight(context, width),
      ),
    );
  }

  static double _controlsHeight(BuildContext context, double width) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final columns =
        ((width - spacing.s * 2 + spacing.xs) /
                (sizing.iconButtonTapTarget + spacing.xs))
            .floor()
            .clamp(1, _controlCount);
    final rows = (_controlCount / columns).ceil();
    return sizing.iconButtonTapTarget * rows +
        spacing.xs * (rows - 1) +
        spacing.s * 2;
  }

  @override
  State<AttachmentImageViewer> createState() => _AttachmentImageViewerState();
}

class _AttachmentImageViewerState extends State<AttachmentImageViewer> {
  final TransformationController _transform = TransformationController();
  final FocusNode _imageFocus = FocusNode(debugLabel: 'Attachment image');
  final FocusNode _fullscreenButtonFocus = FocusNode();
  static const double _zoomStep = 1.25;

  @override
  void didUpdateWidget(covariant AttachmentImageViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label ||
        oldWidget.file.path != widget.file.path) {
      _fitImage();
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    _imageFocus.dispose();
    _fullscreenButtonFocus.dispose();
    super.dispose();
  }

  void _setView(Size viewport, double scale, Offset translation) {
    final maximum = context.sizing.mediaPreviewMaxScale;
    final clampedScale = scale.clamp(1.0, maximum);
    _transform.value = Matrix4.diagonal3Values(clampedScale, clampedScale, 1)
      ..setTranslationRaw(
        translation.dx.clamp(viewport.width * (1 - clampedScale), 0.0),
        translation.dy.clamp(viewport.height * (1 - clampedScale), 0.0),
        0,
      );
  }

  void _zoom(Size viewport, double factor) {
    final scale = _transform.value.getMaxScaleOnAxis();
    final nextScale = (scale * factor).clamp(
      1.0,
      context.sizing.mediaPreviewMaxScale,
    );
    final center = viewport.center(Offset.zero);
    final sceneCenter = _transform.toScene(center);
    _setView(viewport, nextScale, center - sceneCenter * nextScale);
  }

  void _pan(Size viewport, Offset direction) {
    final translation = _transform.value.getTranslation();
    _setView(
      viewport,
      _transform.value.getMaxScaleOnAxis(),
      Offset(translation.x, translation.y) +
          Offset(
                direction.dx * viewport.width,
                direction.dy * viewport.height,
              ) /
              10,
    );
  }

  KeyEventResult _handleKey(KeyEvent event, Size viewport) {
    if (!_imageFocus.hasPrimaryFocus ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.add:
      case LogicalKeyboardKey.equal:
      case LogicalKeyboardKey.numpadAdd:
        _zoom(viewport, _zoomStep);
      case LogicalKeyboardKey.minus:
      case LogicalKeyboardKey.numpadSubtract:
        _zoom(viewport, 1 / _zoomStep);
      case LogicalKeyboardKey.digit0:
      case LogicalKeyboardKey.numpad0:
        _fitImage();
      case LogicalKeyboardKey.arrowLeft:
        _pan(viewport, const Offset(1, 0));
      case LogicalKeyboardKey.arrowRight:
        _pan(viewport, const Offset(-1, 0));
      case LogicalKeyboardKey.arrowUp:
        _pan(viewport, const Offset(0, 1));
      case LogicalKeyboardKey.arrowDown:
        _pan(viewport, const Offset(0, -1));
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _fitImage() => _transform.value = Matrix4.identity();

  Future<void> _enterFullscreen() async {
    final label = widget.label;
    final file = widget.file;
    TransitionRoute<void>? fullscreenRoute;
    await showFadeScaleDialog<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: false,
      barrierDismissible: false,
      requestFocus: true,
      semanticsLabel: label,
      onRouteCreated: (route) {
        if (route is TransitionRoute<void>) fullscreenRoute = route;
      },
      builder: (context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(
            LogicalKeyboardKey.escape,
            includeRepeats: false,
          ): () =>
              Navigator.of(context).maybePop(),
        },
        child: ColoredBox(
          color: context.colorScheme.background,
          child: SafeArea(
            child: SizedBox.expand(
              child: AttachmentImageViewer._fullscreen(
                label: label,
                file: file,
              ),
            ),
          ),
        ),
      ),
    );
    await fullscreenRoute?.completed;
    if (mounted) _fullscreenButtonFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = Size(
        constraints.maxWidth,
        math.max(
          0.0,
          constraints.maxHeight -
              AttachmentImageViewer._controlsHeight(
                context,
                constraints.maxWidth,
              ),
        ),
      );
      final l10n = context.l10n;
      final fullscreenLabel = widget._fullscreen
          ? l10n.attachmentExitFullscreen
          : l10n.attachmentEnterFullscreen;
      final maxScale = context.sizing.mediaPreviewMaxScale;
      final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
      final spacing = context.spacing;
      final ghostColors = AttachmentPreviewGhostColors.resolve(context);
      return ListenableBuilder(
        listenable: Listenable.merge([_transform, _imageFocus]),
        child: Image(
          excludeFromSemantics: true,
          fit: BoxFit.contain,
          errorBuilder: (context, _, _) => Center(
            child: Semantics(
              liveRegion: true,
              child: AxiErrorText(context.l10n.chatAttachmentUnavailable),
            ),
          ),
          image: resizeImageProviderToFit(
            provider: FileImage(widget.file),
            width: resolveImageCacheDimension(
              logicalExtent: viewport.width * maxScale,
              devicePixelRatio: devicePixelRatio,
            ),
            height: resolveImageCacheDimension(
              logicalExtent: viewport.height * maxScale,
              devicePixelRatio: devicePixelRatio,
            ),
          ),
        ),
        builder: (context, child) {
          final scale = _transform.value.getMaxScaleOnAxis();
          final translation = _transform.value.getTranslation();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Focus(
                  focusNode: _imageFocus,
                  autofocus: widget._fullscreen,
                  onKeyEvent: (_, event) => _handleKey(event, viewport),
                  child: Semantics(
                    container: true,
                    image: true,
                    label: widget.label,
                    hint: l10n.attachmentImageNavigationHint,
                    value: l10n.commonPercentLabel((scale * 100).round()),
                    increasedValue: l10n.commonPercentLabel(
                      ((scale * _zoomStep).clamp(
                                1.0,
                                context.sizing.mediaPreviewMaxScale,
                              ) *
                              100)
                          .round(),
                    ),
                    decreasedValue: l10n.commonPercentLabel(
                      ((scale / _zoomStep).clamp(
                                1.0,
                                context.sizing.mediaPreviewMaxScale,
                              ) *
                              100)
                          .round(),
                    ),
                    focusable: true,
                    focused: _imageFocus.hasPrimaryFocus,
                    onFocus: _imageFocus.requestFocus,
                    onIncrease: scale < context.sizing.mediaPreviewMaxScale
                        ? () => _zoom(viewport, _zoomStep)
                        : null,
                    onDecrease: scale > 1
                        ? () => _zoom(viewport, 1 / _zoomStep)
                        : null,
                    onScrollLeft: translation.x < 0
                        ? () => _pan(viewport, const Offset(1, 0))
                        : null,
                    onScrollRight: translation.x > viewport.width * (1 - scale)
                        ? () => _pan(viewport, const Offset(-1, 0))
                        : null,
                    onScrollUp: translation.y < 0
                        ? () => _pan(viewport, const Offset(0, 1))
                        : null,
                    onScrollDown: translation.y > viewport.height * (1 - scale)
                        ? () => _pan(viewport, const Offset(0, -1))
                        : null,
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: ShapeDecoration(
                        shape: RoundedSuperellipseBorder(
                          borderRadius: context.radius,
                          side: context.borderSide.copyWith(
                            color: _imageFocus.hasPrimaryFocus
                                ? context.colorScheme.ring
                                : Colors.transparent,
                          ),
                        ),
                      ),
                      child: InteractiveViewer(
                        transformationController: _transform,
                        minScale: 1,
                        maxScale: context.sizing.mediaPreviewMaxScale,
                        child: child!,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(spacing.s),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: spacing.xs,
                  runSpacing: spacing.xs,
                  children: [
                    AxiIconButton.ghost(
                      iconData: LucideIcons.zoomOut,
                      semanticLabel: l10n.attachmentZoomOut,
                      tooltip: l10n.attachmentZoomOut,
                      disabledReason: scale <= 1
                          ? l10n.attachmentAlreadyZoomedOut
                          : null,
                      color: ghostColors.foreground,
                      backgroundColor: ghostColors.background,
                      onPressed: scale > 1
                          ? () => _zoom(viewport, 1 / _zoomStep)
                          : null,
                    ),
                    AxiIconButton.ghost(
                      iconData: LucideIcons.zoomIn,
                      semanticLabel: l10n.attachmentZoomIn,
                      tooltip: l10n.attachmentZoomIn,
                      disabledReason: scale >= maxScale
                          ? l10n.attachmentAlreadyZoomedIn
                          : null,
                      color: ghostColors.foreground,
                      backgroundColor: ghostColors.background,
                      onPressed: scale < context.sizing.mediaPreviewMaxScale
                          ? () => _zoom(viewport, _zoomStep)
                          : null,
                    ),
                    AxiIconButton.ghost(
                      iconData: LucideIcons.scan,
                      semanticLabel: l10n.attachmentFitImage,
                      tooltip: l10n.attachmentFitImage,
                      color: ghostColors.foreground,
                      backgroundColor: ghostColors.background,
                      onPressed: _fitImage,
                    ),
                    AxiIconButton.ghost(
                      iconData: widget._fullscreen
                          ? LucideIcons.minimize2
                          : LucideIcons.maximize2,
                      semanticLabel: fullscreenLabel,
                      tooltip: fullscreenLabel,
                      color: ghostColors.foreground,
                      backgroundColor: ghostColors.background,
                      focusNode: _fullscreenButtonFocus,
                      onPressed: widget._fullscreen
                          ? () => Navigator.of(context).maybePop()
                          : _enterFullscreen,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

class AttachmentVideoPreviewContent extends StatefulWidget {
  const AttachmentVideoPreviewContent({
    super.key,
    required this.data,
    required this.maxWidth,
    required this.maxHeight,
  });

  final AttachmentPreviewData data;
  final double maxWidth;
  final double maxHeight;

  @override
  State<AttachmentVideoPreviewContent> createState() =>
      _AttachmentVideoPreviewContentState();
}

class _AttachmentVideoPreviewContentState
    extends State<AttachmentVideoPreviewContent> {
  VideoPlayerController? _controller;
  var _initFailed = false;
  var _videoInitGeneration = 0;
  Future<void>? _playbackOperation;
  String? _playbackError;

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  @override
  void didUpdateWidget(covariant AttachmentVideoPreviewContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.file.path == widget.data.file.path &&
        oldWidget.data.attachment.metadataId ==
            widget.data.attachment.metadataId) {
      return;
    }
    _resetController();
    _initializeVideo();
  }

  @override
  void dispose() {
    _resetController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initFailed) {
      return AttachmentUnsupportedPreviewContent(
        fileName: widget.data.attachment.fileName,
        maxWidth: widget.maxWidth,
        maxHeight: widget.maxHeight,
      );
    }

    final colors = context.colorScheme;
    final controller = _controller;
    final ghostColors = AttachmentPreviewGhostColors.resolve(context);
    final targetSize = AttachmentPreviewSize(
      intrinsicSize: _videoIntrinsicSize(controller),
      maxWidth: widget.maxWidth,
      maxHeight: widget.maxHeight,
      fallbackAspectRatio: 16 / 9,
    ).resolve(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: SizedBox(
        width: targetSize.width,
        height: context.designMode.isRefined ? null : targetSize.height,
        child: AxiModalSurface(
          backgroundColor: colors.card,
          padding: EdgeInsets.zero,
          child: controller == null
              ? SizedBox(
                  height: targetSize.height,
                  child: Center(
                    child: Semantics(
                      label: context.l10n.chatAttachmentLoading,
                      liveRegion: true,
                      child: AxiProgressIndicator(color: colors.primary),
                    ),
                  ),
                )
              : ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (context, value, child) {
                    if (context.designMode.isRefined) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: AspectRatio(
                              aspectRatio: targetSize.width / targetSize.height,
                              child: value.isInitialized
                                  ? VideoPlayer(controller)
                                  : Center(
                                      child: AxiProgressIndicator(
                                        color: colors.primary,
                                      ),
                                    ),
                            ),
                          ),
                          if (value.isInitialized)
                            _AttachmentVideoControls(
                              value: value,
                              loading: _playbackOperation != null,
                              enabled:
                                  _playbackOperation == null && !value.hasError,
                              onPlayPause: _togglePlayback,
                              onSeekBack: () =>
                                  _seekRelative(const Duration(seconds: -10)),
                              onSeekForward: () =>
                                  _seekRelative(const Duration(seconds: 10)),
                            ),
                          if (_playbackError != null || value.hasError)
                            Padding(
                              padding: EdgeInsets.all(context.spacing.s),
                              child: Semantics(
                                liveRegion: true,
                                child: AxiErrorText(
                                  _playbackError ??
                                      context.l10n.chatAttachmentUnavailable,
                                ),
                              ),
                            ),
                        ],
                      );
                    }
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (value.isInitialized)
                          VideoPlayer(controller)
                        else
                          Center(
                            child: AxiProgressIndicator(color: colors.primary),
                          ),
                        if (value.isInitialized)
                          Center(
                            child: AxiIconButton.ghost(
                              iconData: value.isPlaying
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              semanticLabel: value.isPlaying
                                  ? context.l10n.attachmentPauseVideo
                                  : context.l10n.attachmentPlayVideo,
                              tooltip: value.isPlaying
                                  ? context.l10n.attachmentPauseVideo
                                  : context.l10n.attachmentPlayVideo,
                              color: ghostColors.foreground,
                              backgroundColor: ghostColors.background,
                              loading: _playbackOperation != null,
                              onPressed: _playbackOperation == null
                                  ? _togglePlayback
                                  : null,
                            ),
                          ),
                        if (_playbackError != null || value.hasError)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: EdgeInsets.all(context.spacing.s),
                              child: ColoredBox(
                                color: colors.card,
                                child: Padding(
                                  padding: EdgeInsets.all(context.spacing.s),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: AxiErrorText(
                                      _playbackError ??
                                          context
                                              .l10n
                                              .chatAttachmentUnavailable,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }

  Future<void> _initializeVideo() async {
    final generation = ++_videoInitGeneration;
    _initFailed = false;
    if (!supportsAttachmentVideoPlayback) {
      _markInitFailed(generation);
      return;
    }
    final guardKey = _attachmentPreviewVideoGuardKey(widget.data);
    if (!MediaDecodeGuard.instance.allowAttempt(guardKey)) {
      _markInitFailed(generation);
      return;
    }
    final file = widget.data.file;
    if (!await file.exists()) {
      _markInitFailed(generation);
      return;
    }
    if (!_isActiveVideoInit(generation)) return;
    if (!_isVideoMetadataAllowed(widget.data.attachment)) {
      _markInitFailed(generation);
      return;
    }
    final length = await _safeFileLength(file);
    if (!_isActiveVideoInit(generation)) return;
    if (length == null ||
        length < _attachmentVideoMinBytes ||
        length > _attachmentVideoPreviewMaxBytes) {
      _markInitFailed(generation);
      return;
    }

    final controller = VideoPlayerController.file(file);
    _controller = controller;
    try {
      await controller.initialize().timeout(_attachmentVideoInitTimeout);
      if (!_isActiveVideoController(controller, generation)) return;
      if (!_isVideoFrameAllowed(controller.value.size)) {
        _disposeVideoController(controller);
        MediaDecodeGuard.instance.registerFailure(guardKey);
        _markInitFailed(generation);
        return;
      }
      MediaDecodeGuard.instance.registerSuccess(guardKey);
      setState(() {});
    } on Exception {
      if (!_isActiveVideoController(controller, generation)) return;
      _disposeVideoController(controller);
      MediaDecodeGuard.instance.registerFailure(guardKey);
      _markInitFailed(generation);
    }
  }

  Future<int?> _safeFileLength(File file) async {
    try {
      return await file.length();
    } on Exception {
      return null;
    }
  }

  bool _isVideoMetadataAllowed(Attachment attachment) {
    if (attachment.sizeBytes > _attachmentVideoPreviewMaxBytes) {
      return false;
    }
    final width = attachment.width;
    final height = attachment.height;
    if (width == null || height == null) return true;
    if (width < _attachmentVideoMinDimensionPixels ||
        height < _attachmentVideoMinDimensionPixels) {
      return true;
    }
    return width * height <= _attachmentVideoMaxPixels;
  }

  bool _isVideoFrameAllowed(Size size) {
    final width = size.width;
    final height = size.height;
    if (width < _attachmentVideoMinDimension ||
        height < _attachmentVideoMinDimension) {
      return false;
    }
    return width * height <= _attachmentVideoMaxPixels.toDouble();
  }

  Size? _videoIntrinsicSize(VideoPlayerController? controller) {
    final controllerValue = controller?.value;
    final controllerSize = controllerValue?.size;
    if (controllerSize != null &&
        controllerSize.width > 0 &&
        controllerSize.height > 0) {
      return controllerSize;
    }
    final width = widget.data.attachment.width;
    final height = widget.data.attachment.height;
    if (width != null && height != null && width > 0 && height > 0) {
      return Size(width.toDouble(), height.toDouble());
    }
    return null;
  }

  Future<void> _togglePlayback() => _runPlaybackAction(
    (controller) =>
        controller.value.isPlaying ? controller.pause() : controller.play(),
  );

  Future<void> _seekRelative(Duration offset) => _runPlaybackAction(
    (controller) => controller.seekTo(
      Duration(
        milliseconds: (controller.value.position + offset).inMilliseconds.clamp(
          0,
          controller.value.duration.inMilliseconds,
        ),
      ),
    ),
  );

  Future<void> _runPlaybackAction(
    Future<void> Function(VideoPlayerController) action,
  ) async {
    final controller = _controller;
    if (controller == null || _playbackOperation != null) return;
    final operation = action(controller);
    setState(() {
      _playbackOperation = operation;
      _playbackError = null;
    });
    try {
      await operation;
    } on PlatformException {
      if (mounted && identical(_controller, controller)) {
        setState(() => _playbackError = context.l10n.chatAttachmentUnavailable);
      }
    } finally {
      if (mounted && identical(_playbackOperation, operation)) {
        setState(() => _playbackOperation = null);
      }
    }
  }

  void _markInitFailed(int generation) {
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
}

class _AttachmentVideoControls extends StatelessWidget {
  const _AttachmentVideoControls({
    required this.value,
    required this.loading,
    required this.enabled,
    required this.onPlayPause,
    required this.onSeekBack,
    required this.onSeekForward,
  });

  final VideoPlayerValue value;
  final bool loading;
  final bool enabled;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekBack;
  final VoidCallback onSeekForward;

  static String _time(Duration duration) {
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (duration.inHours == 0) return '${duration.inMinutes}:$seconds';
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    return '${duration.inHours}:$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ColoredBox(
      color: context.colorScheme.card,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LinearProgressIndicator(
            value: value.duration.inMilliseconds > 0
                ? (value.position.inMilliseconds /
                          value.duration.inMilliseconds)
                      .clamp(0.0, 1.0)
                : 0,
            minHeight: context.sizing.progressIndicatorBarHeight,
            color: context.colorScheme.primary,
            backgroundColor: context.colorScheme.muted,
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.s),
            child: Row(
              children: [
                AxiIconButton.ghost(
                  iconData: value.isPlaying
                      ? LucideIcons.pause
                      : LucideIcons.play,
                  semanticLabel: value.isPlaying
                      ? l10n.attachmentPauseVideo
                      : l10n.attachmentPlayVideo,
                  tooltip: value.isPlaying
                      ? l10n.attachmentPauseVideo
                      : l10n.attachmentPlayVideo,
                  loading: loading,
                  onPressed: enabled ? onPlayPause : null,
                ),
                Expanded(
                  child: Text(
                    '${_time(value.position)} / ${_time(value.duration)}',
                    style: context.textTheme.metadata,
                  ),
                ),
                AxiIconButton.ghost(
                  iconData: Icons.replay_10,
                  semanticLabel: l10n.attachmentVideoBack,
                  tooltip: l10n.attachmentVideoBack,
                  onPressed: enabled && value.position > Duration.zero
                      ? onSeekBack
                      : null,
                ),
                AxiIconButton.ghost(
                  iconData: Icons.forward_10,
                  semanticLabel: l10n.attachmentVideoForward,
                  tooltip: l10n.attachmentVideoForward,
                  onPressed: enabled && value.position < value.duration
                      ? onSeekForward
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _attachmentPreviewVideoGuardKey(AttachmentPreviewData data) {
  final metadataId = data.attachment.metadataId?.trim();
  if (metadataId != null && metadataId.isNotEmpty) {
    return '$_attachmentPreviewDecodeGuardPrefix$metadataId';
  }
  return '$_attachmentPreviewDecodeGuardPrefix${data.file.path}';
}

class AttachmentCalendarPreviewContent extends StatefulWidget {
  const AttachmentCalendarPreviewContent({
    super.key,
    required this.model,
    required this.textContent,
    required this.maxWidth,
    required this.maxHeight,
  });

  final CalendarModel model;
  final String textContent;
  final double maxWidth;
  final double maxHeight;

  @override
  State<AttachmentCalendarPreviewContent> createState() =>
      _AttachmentCalendarPreviewContentState();
}

class _AttachmentCalendarPreviewContentState
    extends State<AttachmentCalendarPreviewContent> {
  bool _showText = false;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.maxWidth,
      height: widget.maxHeight,
      child: AxiModalSurface(
        backgroundColor: context.colorScheme.background,
        padding: EdgeInsets.all(context.spacing.m),
        child: Scrollbar(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CalendarAttachmentPreview(model: widget.model),
                SizedBox(height: context.spacing.m),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AxiButton.ghost(
                    onPressed: () => setState(() => _showText = !_showText),
                    child: Text(
                      _showText
                          ? context.l10n.attachmentCalendarHideSource
                          : context.l10n.attachmentCalendarShowSource,
                    ),
                  ),
                ),
                if (_showText) ...[
                  SizedBox(height: context.spacing.s),
                  SelectableText(
                    widget.textContent,
                    style: context.textTheme.supporting,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AttachmentTextPreviewContent extends StatelessWidget {
  const AttachmentTextPreviewContent({
    super.key,
    required this.textContent,
    required this.maxWidth,
    required this.maxHeight,
  });

  final String textContent;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    return SizedBox(
      width: maxWidth,
      height: maxHeight,
      child: AxiModalSurface(
        backgroundColor: colors.background,
        padding: EdgeInsets.all(spacing.m),
        child: Scrollbar(
          child: SingleChildScrollView(
            child: SelectableText(
              textContent,
              style: context.textTheme.p.copyWith(color: colors.foreground),
            ),
          ),
        ),
      ),
    );
  }
}

class AttachmentUnsupportedPreviewContent extends StatelessWidget {
  const AttachmentUnsupportedPreviewContent({
    super.key,
    required this.fileName,
    required this.maxWidth,
    required this.maxHeight,
  });

  final String fileName;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      child: AxiModalSurface(
        backgroundColor: colors.card,
        padding: EdgeInsets.all(spacing.m),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sanitizeUnicodeControls(fileName).value,
                style: context.textTheme.p,
              ),
              SizedBox(height: spacing.xs),
              Text(
                context.l10n.attachmentPreviewUnavailable,
                style: context.textTheme.small.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatAttachmentPreviewSize(BuildContext context, int bytes) {
  if (bytes <= 0) return context.l10n.chatAttachmentUnknownSize;
  final l10n = context.l10n;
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
  return '${value.toStringAsFixed(value >= 10 || unit == 0 ? 0 : 1)} ${units[unit]}';
}

class AttachmentPreviewSize {
  const AttachmentPreviewSize({
    required this.intrinsicSize,
    required this.maxWidth,
    required this.maxHeight,
    this.fallbackAspectRatio,
  });

  final Size? intrinsicSize;
  final double maxWidth;
  final double maxHeight;
  final double? fallbackAspectRatio;

  Size resolve(BuildContext context) {
    final cappedWidth = math.max(0.0, maxWidth);
    final cappedHeight = math.max(0.0, maxHeight);
    final size = intrinsicSize;
    if (size == null || size.width <= 0 || size.height <= 0) {
      final width = math.min(cappedWidth, context.sizing.dialogMaxWidth);
      final aspectRatio = fallbackAspectRatio;
      if (aspectRatio != null && aspectRatio > 0 && aspectRatio.isFinite) {
        var fallbackWidth = width;
        var fallbackHeight = fallbackWidth / aspectRatio;
        if (fallbackHeight > cappedHeight) {
          fallbackHeight = cappedHeight;
          fallbackWidth = fallbackHeight * aspectRatio;
        }
        return Size(fallbackWidth, fallbackHeight);
      }
      final height = math.min(cappedHeight, width);
      return Size(width, height);
    }
    return AttachmentPreviewScale(size, cappedWidth, cappedHeight).resolve();
  }
}

class AttachmentPreviewScale {
  const AttachmentPreviewScale(this.size, this.maxWidth, this.maxHeight);

  final Size size;
  final double maxWidth;
  final double maxHeight;

  Size resolve() {
    var width = size.width;
    var height = size.height;
    if (width <= 0 || height <= 0) {
      return Size(width, height);
    }
    final aspectRatio = size.width / size.height;
    if (width > maxWidth) {
      width = maxWidth;
      height = width / aspectRatio;
    }
    if (height > maxHeight) {
      height = maxHeight;
      width = height * aspectRatio;
    }
    return Size(width, height);
  }
}

class AttachmentPreviewGhostColors {
  const AttachmentPreviewGhostColors({
    required this.background,
    required this.foreground,
  });

  final Color background;
  final Color foreground;

  static AttachmentPreviewGhostColors resolve(BuildContext context) {
    final colors = context.colorScheme;
    final isDark = context.brightness == Brightness.dark;
    return AttachmentPreviewGhostColors(
      background: isDark ? colors.background : colors.foreground,
      foreground: isDark ? colors.foreground : colors.background,
    );
  }
}
