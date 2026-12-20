// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:typed_data';

import 'package:axichat/src/avatar/avatar_editor_mode.dart';
import 'package:axichat/src/avatar/avatar_image_utils.dart';
import 'package:axichat/src/avatar/avatar_templates.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart' show AvatarUploadPayload;
import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';

enum AvatarSource { upload, template }

class EditableAvatar {
  const EditableAvatar({
    required this.source,
    required this.payload,
    this.template,
    this.backgroundColor,
    this.cropRect,
    this.sourceBytes,
    this.sourceWidth,
    this.sourceHeight,
  });

  final AvatarSource source;
  final AvatarUploadPayload payload;
  final AvatarTemplate? template;
  final Color? backgroundColor;
  final Rect? cropRect;
  final Uint8List? sourceBytes;
  final int? sourceWidth;
  final int? sourceHeight;

  Uint8List get bytes => payload.bytes;

  static Future<EditableAvatar> fromUploadBytes({
    required Uint8List bytes,
    required int maxDimension,
    required int jpegQuality,
    required int targetSize,
    required int maxBytes,
    required int minJpegQuality,
    required int qualityStep,
  }) async {
    final upload = await prepareAvatarUpload(
      AvatarUploadPrepareRequest(
        bytes: bytes,
        maxDimension: maxDimension,
        jpegQuality: jpegQuality,
        targetSize: targetSize,
        maxBytes: maxBytes,
        minJpegQuality: minJpegQuality,
        qualityStep: qualityStep,
      ),
    );
    final prepared = upload.source;
    final width = prepared.width.toDouble();
    final height = prepared.height.toDouble();
    final side = width < height ? width : height;
    final left = (width - side) / 2;
    final top = (height - side) / 2;
    final cropRect = Rect.fromLTWH(left, top, side, side);
    return EditableAvatar(
      source: AvatarSource.upload,
      payload: _uploadPayload(upload.avatar),
      sourceBytes: prepared.bytes,
      sourceWidth: prepared.width,
      sourceHeight: prepared.height,
      cropRect: cropRect,
    );
  }

  static Future<EditableAvatar> fromTemplateBytes({
    required Uint8List bytes,
    required AvatarTemplate template,
    required Color background,
    required int targetSize,
    required int maxBytes,
    required double insetFraction,
    required int minJpegQuality,
    required int qualityStep,
    double cropSide = AvatarTemplate.defaultCropSide,
  }) async {
    final shouldInset = insetFraction > 0;
    final shouldFlatten =
        shouldInset || template.hasAlphaBackground || background.a > 0;
    final processed = await processAvatar(
      AvatarProcessRequest(
        bytes: bytes,
        cropLeft: 0,
        cropTop: 0,
        cropSide: cropSide,
        targetSize: targetSize,
        maxBytes: maxBytes,
        insetFraction: insetFraction,
        shouldInset: shouldInset,
        backgroundColor: background.toARGB32(),
        flattenBackground: shouldFlatten,
        minJpegQuality: minJpegQuality,
        qualityStep: qualityStep,
      ),
    );
    return EditableAvatar(
      source: AvatarSource.template,
      payload: _uploadPayload(processed),
      template: template,
      backgroundColor: background,
    );
  }

  static AvatarUploadPayload _uploadPayload(ProcessedAvatar processed) {
    final hash = sha1.convert(processed.bytes).toString();
    return AvatarUploadPayload(
      bytes: processed.bytes,
      mimeType: processed.mimeType,
      width: processed.width,
      height: processed.height,
      hash: hash,
    );
  }

  AvatarEditorMode get editorMode {
    if (source == AvatarSource.upload && sourceBytes != null) {
      return AvatarEditorMode.cropOnly;
    }
    final template = this.template;
    if (template == null ||
        template.category == AvatarTemplateCategory.abstract) {
      return AvatarEditorMode.none;
    }
    return AvatarEditorMode.colorOnly;
  }

  bool get usesTemplateBackground => template?.canCustomizeBackground ?? false;

  Rect? resolveCropRect({required double minCropSide}) =>
      cropRect ?? initialCropRect(minCropSide: minCropSide);

  Rect? initialCropRect({required double minCropSide}) {
    final width = sourceWidth?.toDouble();
    final height = sourceHeight?.toDouble();
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    final side = width < height ? width : height;
    final minSide = minCropSide < side ? minCropSide : side;
    final left = (width - minSide) / 2;
    final top = (height - minSide) / 2;
    return Rect.fromLTWH(left, top, minSide, minSide);
  }

  Rect constrainCropRect({required Rect rect, required double minCropSide}) {
    final width = sourceWidth?.toDouble();
    final height = sourceHeight?.toDouble();
    if (width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        !rect.isFinite) {
      return Rect.zero;
    }
    final maxSide = width < height ? width : height;
    final minSide = minCropSide < maxSide ? minCropSide : maxSide;
    final baseSide = rect.width > 0 && rect.height > 0
        ? (rect.width < rect.height ? rect.width : rect.height)
        : maxSide;
    final desiredSide = baseSide.clamp(minSide, maxSide);
    final maxLeft = width - desiredSide;
    final maxTop = height - desiredSide;
    final left = rect.left.isFinite
        ? rect.left.clamp(0.0, maxLeft)
        : (width - desiredSide) / 2;
    final top = rect.top.isFinite
        ? rect.top.clamp(0.0, maxTop)
        : (height - desiredSide) / 2;
    return Rect.fromLTWH(
      left.roundToDouble(),
      top.roundToDouble(),
      desiredSide.roundToDouble(),
      desiredSide.roundToDouble(),
    );
  }

  Future<EditableAvatar> rebuildUploadPayload({
    required Rect cropRect,
    required int targetSize,
    required int maxBytes,
    required double insetFraction,
    required int minJpegQuality,
    required int qualityStep,
    required Color backgroundColor,
  }) async {
    final source = sourceBytes;
    if (source == null || source.isEmpty) {
      throw const FormatException('Missing avatar source bytes.');
    }
    final applyTint = usesTemplateBackground;
    final paddingColor = applyTint ? backgroundColor : Colors.transparent;
    final shouldFlatten = applyTint && paddingColor.a > 0;
    final processed = await processAvatar(
      AvatarProcessRequest(
        bytes: source,
        cropLeft: cropRect.left,
        cropTop: cropRect.top,
        cropSide: cropRect.width,
        targetSize: targetSize,
        maxBytes: maxBytes,
        insetFraction: applyTint ? insetFraction : 0,
        shouldInset: applyTint,
        backgroundColor: paddingColor.toARGB32(),
        flattenBackground: shouldFlatten,
        minJpegQuality: minJpegQuality,
        qualityStep: qualityStep,
      ),
    );
    return copyWith(payload: _uploadPayload(processed), cropRect: cropRect);
  }

  EditableAvatar copyWith({
    AvatarSource? source,
    AvatarUploadPayload? payload,
    AvatarTemplate? template,
    Color? backgroundColor,
    Rect? cropRect,
    Uint8List? sourceBytes,
    int? sourceWidth,
    int? sourceHeight,
  }) {
    return EditableAvatar(
      source: source ?? this.source,
      payload: payload ?? this.payload,
      template: template ?? this.template,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      cropRect: cropRect ?? this.cropRect,
      sourceBytes: sourceBytes ?? this.sourceBytes,
      sourceWidth: sourceWidth ?? this.sourceWidth,
      sourceHeight: sourceHeight ?? this.sourceHeight,
    );
  }
}
