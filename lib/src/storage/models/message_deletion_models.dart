// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:drift/drift.dart';

final class ChatDeletionSelection {
  ChatDeletionSelection({
    required this.chatId,
    required List<String> messageIds,
    this.archiveBefore,
    this.deletesFromMailbox = false,
  }) : messageIds = List.unmodifiable(messageIds);

  final String chatId;
  final List<String> messageIds;
  final DateTime? archiveBefore;
  final bool deletesFromMailbox;
}

@DataClassName('MessageDeletionRecord')
@TableIndex(
  name: 'message_deletions_conversation',
  columns: {#accountJid, #peerJid},
)
class MessageDeletions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get accountJid => text()();
  TextColumn get peerJid => text()();
  TextColumn get senderJid => text().nullable()();
  TextColumn get stanzaId => text().nullable()();
  TextColumn get omemoEnvelopeDigest => text().nullable()();
  TextColumn get originId => text().nullable()();
  TextColumn get mucStanzaId => text().nullable()();
  TextColumn get serverStanzaId => text().nullable()();
  TextColumn get serverStanzaBy => text().nullable()();
  DateTimeColumn get beforeArchiveTime => dateTime().nullable()();
  BoolColumn get removeChat => boolean().withDefault(const Constant(false))();
}
