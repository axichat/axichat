// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/email/models/email_attachment.dart';
import 'package:axichat/src/email/util/delta_message_ids.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

Future<void> storeFailedOutgoingEmail({
  required XmppDatabase database,
  required String? databasePrefix,
  required Chat chat,
  required int accountId,
  required int chatId,
  required String senderJid,
  String? body,
  String? subject,
  String? quotingStanzaId,
  ({String? messageId})? reply,
  String? localBodyOverride,
  String? htmlBody,
  EmailAttachment? attachment,
  String? attachmentMimeType,
}) async {
  if (!sameBareAddress(chat.accountJid, senderJid)) {
    throw StateError('Failed email sender does not own its conversation.');
  }
  FileMetadataData? metadata;
  if (attachment != null) {
    final directoryName = tryNormalizeAppOwnedPathSegment(databasePrefix);
    if (directoryName == null) {
      throw StateError('Invalid email attachment storage scope');
    }
    final directory = await appOwnedAttachmentStorageDirectory(
      directoryName,
      childDirectoryName: 'failed_email_attachments',
    );
    final metadataId = const Uuid().v4();
    final filename = sanitizeEmailAttachmentFilename(
      attachment.fileName,
      fallbackPath: attachment.path,
    );
    final stored = await File(
      attachment.path,
    ).copy(p.join(directory.path, '$metadataId-$filename'));
    metadata = FileMetadataData(
      id: metadataId,
      filename: filename,
      path: stored.path,
      mimeType: attachmentMimeType ?? attachment.mimeType,
      sizeBytes: await stored.length(),
      width: attachment.width,
      height: attachment.height,
    );
  }
  final displayBody = (localBodyOverride ?? body)?.trim();
  await database.transaction(() async {
    if (metadata != null) await database.saveFileMetadata(metadata);
    await database.saveMessage(
      Message(
        stanzaID: deviceLocalPendingDeltaMessageKey(
          accountId: accountId,
          chatId: chatId,
        ),
        senderJid: senderJid,
        chatId: chat.chatId,
        timestamp: DateTime.timestamp(),
        body: displayBody?.isNotEmpty == true ? displayBody : null,
        htmlBody: HtmlContentCodec.normalizeHtml(htmlBody),
        subject: subject,
        replyStanzaId: quotingStanzaId,
        pseudoMessageData: reply == null
            ? null
            : {'emailReplyMessageId': reply.messageId},
        error: MessageError.emailSendFailure,
        deltaChatId: chatId,
        deltaAccountId: accountId,
        fileMetadataID: metadata?.id,
      ),
      selfJid: senderJid,
    );
  });
}
