// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:axichat/src/common/file_type_detector.dart';
import 'package:axichat/src/common/message_links.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/localization/app_localizations.dart';

class Attachment {
  const Attachment({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
    this.mimeType,
    this.width,
    this.height,
    this.caption,
    this.metadataId,
    this.sourceMetadata,
    this.fromDraftCopy = false,
  });

  final String path;
  final String fileName;
  final int sizeBytes;
  final String? mimeType;
  final int? width;
  final int? height;
  final String? caption;
  final String? metadataId;

  final FileMetadataData? sourceMetadata;

  final bool fromDraftCopy;

  Attachment forNewUpload({required String metadataId}) => Attachment(
    path: path,
    fileName: fileName,
    sizeBytes: sizeBytes,
    mimeType: mimeType,
    width: width,
    height: height,
    caption: caption,
    metadataId: metadataId,
  );

  Attachment copyWith({
    String? path,
    String? fileName,
    int? sizeBytes,
    String? mimeType,
    int? width,
    int? height,
    String? caption,
    String? metadataId,
    FileMetadataData? sourceMetadata,
  }) => Attachment(
    path: path ?? this.path,
    fileName: fileName ?? this.fileName,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    mimeType: mimeType ?? this.mimeType,
    width: width ?? this.width,
    height: height ?? this.height,
    caption: caption ?? this.caption,
    metadataId: switch (metadataId) {
      final id? => id,
      null => this.metadataId,
    },
    fromDraftCopy: fromDraftCopy,
    sourceMetadata: switch ((sourceMetadata, metadataId)) {
      (final metadata?, _) => metadata,
      (null, final id?) => this.sourceMetadata?.copyWith(id: id),
      (null, null) => this.sourceMetadata,
    },
  );

  static const Set<String> _imageExtensions = <String>{
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.bmp',
    '.tif',
    '.tiff',
    '.heic',
    '.heif',
    '.avif',
    '.gif',
  };

  bool get isImage {
    final normalizedMimeType = mimeType?.toLowerCase();
    if (normalizedMimeType != null) {
      return normalizedMimeType.startsWith('image/');
    }
    final extension = p.extension(fileName).isNotEmpty
        ? p.extension(fileName).toLowerCase()
        : p.extension(path).toLowerCase();
    return _imageExtensions.contains(extension);
  }

  bool get isGif {
    final normalizedMimeType = mimeType?.toLowerCase();
    if (normalizedMimeType != null) {
      return normalizedMimeType == 'image/gif';
    }
    final extension = p.extension(fileName).isNotEmpty
        ? p.extension(fileName).toLowerCase()
        : p.extension(path).toLowerCase();
    return extension == '.gif';
  }

  bool get isVideo =>
      mimeType != null && mimeType!.toLowerCase().startsWith('video/');

  bool get isAudio =>
      mimeType != null && mimeType!.toLowerCase().startsWith('audio/');
}

enum FileMetadataMediaKind { image, video, file }

enum FileMetadataDownloadCategory { image, video, document, archive }

enum AttachmentDownloadResolution {
  attachment,
  emailAttachment,
  emailLinkMedia;

  bool get usesFullEmailDownload => this == emailAttachment;

  bool get usesInboundAttachmentDownload => this != emailAttachment;

  bool needsEmailImagePermission(FileMetadataData? metadata) =>
      this == emailLinkMedia && metadata?.isImage == true;
}

extension FileMetadataDownloadCategoryTools on FileMetadataDownloadCategory {
  bool isAutoDownloadAllowed({
    required bool imagesEnabled,
    required bool videosEnabled,
    required bool documentsEnabled,
    required bool archivesEnabled,
  }) {
    return switch (this) {
      FileMetadataDownloadCategory.image => imagesEnabled,
      FileMetadataDownloadCategory.video => videosEnabled,
      FileMetadataDownloadCategory.document => documentsEnabled,
      FileMetadataDownloadCategory.archive => archivesEnabled,
    };
  }
}

({String downloadUrl, String key, String iv})? parseXmppEncryptedFileLink(
  String value,
) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'aesgcm' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  final fragment = uri.fragment;
  if ((fragment.length != 88 && fragment.length != 96) ||
      !RegExp(r'^[0-9a-fA-F]+$').hasMatch(fragment)) {
    return null;
  }
  final bytes = <int>[
    for (var i = 0; i < fragment.length; i += 2)
      int.parse(fragment.substring(i, i + 2), radix: 16),
  ];
  final ivLength = bytes.length - 32;
  return (
    downloadUrl: uri.replace(scheme: 'https').removeFragment().toString(),
    key: base64Encode(bytes.sublist(ivLength)),
    iv: base64Encode(bytes.sublist(0, ivLength)),
  );
}

extension FileMetadataTools on FileMetadataData {
  String? xmppAttachmentCaption(String? body) {
    final sources = sourceUrls;
    if (body == null ||
        sources == null ||
        sources.isEmpty ||
        isLinkMediaFileMetadata(id)) {
      return body;
    }
    final text = body.trimLeft();
    final newline = text.indexOf('\n');
    final firstLine = (newline < 0 ? text : text.substring(0, newline))
        .trimRight();
    final scheme = Uri.tryParse(firstLine)?.scheme;
    if (scheme != 'https' && scheme != 'http' && scheme != 'aesgcm') {
      return body;
    }
    if (!sources.contains(firstLine)) {
      final link = parseXmppEncryptedFileLink(firstLine);
      if (link == null ||
          link.key != encryptionKey ||
          link.iv != encryptionIV ||
          !sources.any(
            (source) =>
                source == link.downloadUrl || source == '${link.downloadUrl}#',
          )) {
        return body;
      }
    }
    final caption = newline < 0 ? '' : text.substring(newline + 1);
    return caption.trim().isEmpty ? null : caption;
  }

  bool hasDeclaredMimeType(String value) =>
      mimeType?.split(';').first.trim().toLowerCase() == value.toLowerCase();

  bool get isImage {
    const imageExtensions = <String>[
      '.png',
      '.jpg',
      '.jpeg',
      '.gif',
      '.webp',
      '.bmp',
      '.heic',
    ];
    final mime = mimeType?.toLowerCase();
    if (mime?.startsWith('image/') ?? false) return true;
    final name = filename.toLowerCase();
    return imageExtensions.any(name.endsWith);
  }

  bool get isVideo {
    const videoExtensions = <String>[
      '.mp4',
      '.mov',
      '.m4v',
      '.webm',
      '.mkv',
      '.avi',
      '.mpeg',
      '.mpg',
      '.3gp',
      '.3gpp',
    ];
    final mime = mimeType?.toLowerCase();
    if (mime?.startsWith('video/') ?? false) return true;
    final name = filename.toLowerCase();
    return videoExtensions.any(name.endsWith);
  }

  bool get isArchive {
    const archiveExtensions = <String>[
      '.zip',
      '.rar',
      '.7z',
      '.tar',
      '.gz',
      '.tgz',
      '.bz2',
      '.xz',
      '.jar',
    ];
    const archiveMimeTypes = <String>{
      'application/zip',
      'application/x-zip-compressed',
      'application/vnd.rar',
      'application/x-rar-compressed',
      'application/x-7z-compressed',
      'application/x-tar',
      'application/gzip',
      'application/x-gzip',
      'application/x-bzip2',
      'application/x-xz',
      'application/java-archive',
    };
    final mime = mimeType?.toLowerCase();
    if (mime != null && archiveMimeTypes.contains(mime)) {
      return true;
    }
    final name = filename.toLowerCase();
    return archiveExtensions.any(name.endsWith);
  }

  FileMetadataMediaKind get mediaKind {
    if (isImage) return FileMetadataMediaKind.image;
    if (isVideo) return FileMetadataMediaKind.video;
    return FileMetadataMediaKind.file;
  }

  FileMetadataDownloadCategory get downloadCategory {
    if (isImage) return FileMetadataDownloadCategory.image;
    if (isVideo) return FileMetadataDownloadCategory.video;
    if (isArchive) return FileMetadataDownloadCategory.archive;
    return FileMetadataDownloadCategory.document;
  }

  String get normalizedFilename => filename.trim().toLowerCase();

  bool get canRememberRemoteImagePermission =>
      isImage && !isHighRiskForAutoDownload;

  bool get isHighRiskForAutoDownload {
    final report = buildDeclaredFileTypeReport(
      declaredMimeType: mimeType,
      fileName: filename,
      path: path,
    );
    final risk = assessFileOpenRisk(report: report, fileName: filename);
    return risk.isWarning;
  }
}

String? attachmentDownloadRestriction(
  Chat? chat,
  Message message, {
  required bool? blocked,
  required AppLocalizations l10n,
}) {
  if (chat == null || chat.chatId != message.chatId || chat.isDetachedArchive) {
    return l10n.chatAttachmentUnavailable;
  }
  if (chat.spam || message.providerSpam) return l10n.attachmentSpamRestriction;
  if (chat.isMessageRequest) return l10n.attachmentRequestRestriction;
  if (blocked == null) return l10n.chatAttachmentUnavailable;
  if (blocked) return l10n.attachmentBlockRestriction;
  return null;
}

bool allowsAttachmentAutoDownload({
  required Chat chat,
  required FileMetadataData metadata,
  required bool imagesEnabled,
  required bool videosEnabled,
  required bool documentsEnabled,
  required bool archivesEnabled,
  required bool chatBlocked,
  required bool requireKnownSize,
  required int maxBytes,
}) {
  if (chat.spam ||
      chat.isMessageRequest ||
      chatBlocked ||
      metadata.isHighRiskForAutoDownload) {
    return false;
  }
  final sizeBytes = metadata.sizeBytes;
  if (sizeBytes != null && sizeBytes > maxBytes) {
    return false;
  }
  if (requireKnownSize && sizeBytes == null) {
    return false;
  }
  return switch (chat.attachmentAutoDownload) {
    AttachmentAutoDownload.allowed => true,
    AttachmentAutoDownload.blocked => false,
    null => metadata.downloadCategory.isAutoDownloadAllowed(
      imagesEnabled: imagesEnabled,
      videosEnabled: videosEnabled,
      documentsEnabled: documentsEnabled,
      archivesEnabled: archivesEnabled,
    ),
  };
}

AttachmentDownloadResolution resolveAttachmentDownloadResolution({
  required Message message,
  required String? metadataId,
  Chat? chat,
  bool isEmailChat = false,
}) {
  final chatUsesEmail =
      isEmailChat || (chat?.defaultTransport.isEmail ?? false);
  final usesEmailProtocol =
      message.isEmailBacked ||
      (chatUsesEmail &&
          (message.hasRfc822BodyContent ||
              message.hasGeneratedEmailAttachmentCaption));
  if (!usesEmailProtocol) {
    return AttachmentDownloadResolution.attachment;
  }
  if (isLinkMediaFileMetadata(metadataId)) {
    return AttachmentDownloadResolution.emailLinkMedia;
  }
  return AttachmentDownloadResolution.emailAttachment;
}

String deltaFileMetadataId(int messageId) => 'dc-file-$messageId';

extension ChatAttachmentText on Chat {
  bool requiresSeparateAttachmentText({
    String? text,
    String? html,
    String? subject,
  }) =>
      type == ChatType.chat &&
      encryptionProtocol == EncryptionProtocol.omemo &&
      (text?.trim().isNotEmpty == true ||
          html?.trim().isNotEmpty == true ||
          subject?.trim().isNotEmpty == true);
}
