// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/file_type_detector.dart';
import 'package:axichat/src/email/service/attachment_optimizer.dart';
import 'package:axichat/src/share/bloc/share_intent_cubit.dart';
import 'package:path/path.dart' as p;

Future<List<Attachment>> prepareSharedAttachments({
  required List<ShareAttachmentPayload> attachments,
  required bool optimize,
}) async {
  ShareAttachmentPayload.validateCount(attachments.length);
  if (attachments.isEmpty) {
    return const <Attachment>[];
  }
  final prepared = <Attachment>[];
  try {
    for (final ShareAttachmentPayload attachment in attachments) {
      attachment.validatePath();
      final normalizedPath = _normalizeSharedAttachmentPath(attachment.path);
      final file = File(normalizedPath);
      final entityType = await FileSystemEntity.type(
        normalizedPath,
        followLinks: false,
      );
      if (entityType != FileSystemEntityType.file) {
        throw ShareIntentFailure.attachmentUnavailable;
      }
      final handle = await file.open();
      final int sizeBytes;
      try {
        sizeBytes = await handle.length();
      } finally {
        await handle.close();
      }
      final fileName = _resolveSharedAttachmentFileName(normalizedPath);
      final mimeType = await _resolveSharedAttachmentMimeType(
        fileName: fileName,
        path: normalizedPath,
        attachment: attachment,
      );
      prepared.add(
        Attachment(
          path: normalizedPath,
          fileName: fileName,
          sizeBytes: sizeBytes,
          mimeType: mimeType,
        ),
      );
    }
    if (optimize) {
      for (var index = 0; index < prepared.length; index += 1) {
        prepared[index] = await EmailAttachmentOptimizer.optimize(
          prepared[index],
        );
      }
    }
  } on FileSystemException {
    throw ShareIntentFailure.attachmentUnavailable;
  }
  return List<Attachment>.unmodifiable(prepared);
}

String _normalizeSharedAttachmentPath(String path) {
  if (!path.startsWith('file://')) {
    return path;
  }
  final uri = Uri.tryParse(path);
  if (uri == null ||
      !uri.isScheme('file') ||
      uri.authority.isNotEmpty ||
      !uri.hasAbsolutePath ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw ShareIntentFailure.attachmentUnavailable;
  }
  try {
    if (uri.pathSegments.any(
      (segment) => segment.contains('/') || segment.contains('\u0000'),
    )) {
      throw ShareIntentFailure.attachmentUnavailable;
    }
    return p.fromUri(uri);
  } on FormatException {
    throw ShareIntentFailure.attachmentUnavailable;
  }
}

String _resolveSharedAttachmentFileName(String path) {
  final baseName = p.basename(path);
  if (baseName.isNotEmpty) {
    return baseName;
  }
  return path;
}

Future<String> _resolveSharedAttachmentMimeType({
  required String fileName,
  required String path,
  required ShareAttachmentPayload attachment,
}) async {
  final resolvedMimeType = await resolveMimeTypeFromPath(
    path: path,
    fileName: fileName,
    declaredMimeType: attachment.type.mimeTypeFallback,
  );
  return resolvedMimeType ?? attachment.type.mimeTypeFallback;
}
