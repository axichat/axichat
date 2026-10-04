// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models/file_models.dart';
import 'package:axichat/src/storage/models/message_collection_models.dart';
import 'package:drift/drift.dart';

extension MessageCollectionEntryX on MessageCollectionEntry {
  bool get isCustom => !isSystem;

  SystemMessageCollection? get systemCollection =>
      SystemMessageCollection.fromId(id);

  String get displayTitle {
    if (isCustom) {
      return id;
    }
    final normalized = title?.trim();
    if (normalized == null || normalized.isEmpty) {
      return systemCollection?.id ?? id;
    }
    return normalized;
  }
}

extension AttachmentGalleryQueries on XmppDrift {
  Stream<List<AttachmentGalleryItem>> watchAttachmentGallery({
    String? chatId,
    bool includeChat = true,
  }) {
    final trimmedJid = chatId?.trim();
    final messagesTable = messages;
    final messageAttachmentsTable = messageAttachments;
    final fileMetadataTable = fileMetadata;
    final chatsTable = chats;
    final joins = <Join>[
      leftOuterJoin(
        messageAttachmentsTable,
        messageAttachmentsTable.chatId.equalsExp(messagesTable.chatId) &
            messageAttachmentsTable.messageId.equalsExp(messagesTable.stanzaID),
      ),
      innerJoin(
        fileMetadataTable,
        fileMetadataTable.id.equalsExp(messageAttachmentsTable.fileMetadataId) |
            (messageAttachmentsTable.id.isNull() &
                fileMetadataTable.id.equalsExp(messagesTable.fileMetadataID)),
      ),
    ];
    if (includeChat) {
      joins.add(
        leftOuterJoin(
          chatsTable,
          chatsTable.chatId.equalsExp(messagesTable.chatId),
        ),
      );
    }
    final attachmentQuery = select(messagesTable).join(joins);
    attachmentQuery.where(messagesTable.retracted.equals(false));
    if (trimmedJid != null && trimmedJid.isNotEmpty) {
      attachmentQuery.where(messagesTable.chatId.equals(trimmedJid));
    }
    return attachmentQuery.watch().map((rows) {
      final items = rows
          .map(
            (row) => AttachmentGalleryItem(
              message: row.readTable(messagesTable),
              metadata: row.readTable(fileMetadataTable),
              chat: includeChat ? row.readTableOrNull(chatsTable) : null,
            ),
          )
          .toList(growable: false);
      return List.unmodifiable(items);
    });
  }
}
