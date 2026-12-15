// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:drift/drift.dart';
import 'package:equatable/equatable.dart';

@DataClassName('PinnedMessageEntry')
@TableIndex(
  name: 'idx_pinned_messages_chat_pinned',
  columns: {#chatId, #active, #pinnedAt, #messageStanzaId},
)
class PinnedMessages extends Table {
  TextColumn get messageStanzaId => text()();

  TextColumn get chatId => text()();

  DateTimeColumn get pinnedAt => dateTime()();

  BoolColumn get active => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>>? get primaryKey => {messageStanzaId, chatId};
}

@DataClassName('PinEntry')
@TableIndex(
  name: 'idx_message_pins_chat_reference',
  columns: {#chatId, #messageReferenceId},
)
@TableIndex(
  name: 'idx_message_pins_chat_active_pinned',
  columns: {#chatId, #active, #pinnedAt, #messageReferenceId},
)
class MessagePins extends Table {
  TextColumn get chatId => text()();

  TextColumn get messageReferenceId => text()();

  TextColumn get messageStanzaId => text().nullable()();

  TextColumn get messageOriginId => text().nullable()();

  TextColumn get messageMucStanzaId => text().nullable()();

  TextColumn get pinnerJid => text()();

  DateTimeColumn get pinnedAt => dateTime()();

  BoolColumn get active => boolean().withDefault(const Constant(true))();

  BoolColumn get identityVerified =>
      boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>>? get primaryKey => {
    chatId,
    messageReferenceId,
    pinnerJid,
  };
}

final class PinnedMessageAggregate extends Equatable {
  const PinnedMessageAggregate({
    required this.chatId,
    required this.messageReferenceId,
    this.messageStanzaId,
    this.messageOriginId,
    this.messageMucStanzaId,
    required this.pinnedAt,
    required this.pinCount,
    required this.pinnedBySelf,
  });

  final String chatId;
  final String messageReferenceId;
  final String? messageStanzaId;
  final String? messageOriginId;
  final String? messageMucStanzaId;
  final DateTime pinnedAt;
  final int pinCount;
  final bool pinnedBySelf;

  @override
  List<Object?> get props => [
    chatId,
    messageReferenceId,
    messageStanzaId,
    messageOriginId,
    messageMucStanzaId,
    pinnedAt,
    pinCount,
    pinnedBySelf,
  ];
}
