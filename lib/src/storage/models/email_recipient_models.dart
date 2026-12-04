// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/storage/models/chat_models.dart';
import 'package:axichat/src/storage/models/message_models.dart';
import 'package:drift/drift.dart';
import 'package:equatable/equatable.dart';

enum EmailRecipientKind { to, cc, from }

@DataClassName('EmailRecipientEntry')
@TableIndex(
  name: 'idx_email_recipients_address_message',
  columns: {#address, #chatId, #messageId},
)
class EmailRecipients extends Table {
  TextColumn get chatId => text()();
  TextColumn get messageId => text()();
  TextColumn get address => text()();
  IntColumn get kind => intEnum<EmailRecipientKind>()();

  @override
  Set<Column<Object>> get primaryKey => {chatId, messageId, address, kind};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (chat_id, message_id) '
        'REFERENCES messages(chat_jid, stanza_i_d) ON UPDATE CASCADE ON DELETE CASCADE',
  ];
}

@DataClassName('RecipientFolderRule')
@TableIndex(
  name: 'idx_recipient_folder_rules_match',
  columns: {#accountJid, #address, #collectionId},
)
class RecipientFolderRules extends Table {
  TextColumn get ruleId => text()();
  TextColumn get updateId => text()();
  TextColumn get accountJid => text()();
  TextColumn get address => text()();
  TextColumn get collectionId => text()();
  IntColumn get updatedAtUs => integer()();
  BoolColumn get matchFrom => boolean().withDefault(const Constant(false))();
  TextColumn get recipientAddress => text().nullable()();
  BoolColumn get enabled => boolean()();
  BoolColumn get deleted => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {ruleId};
}

class EmailRecipientSuggestion extends Equatable {
  const EmailRecipientSuggestion({
    required this.accountJid,
    required this.address,
  });

  final String accountJid;
  final String address;

  @override
  List<Object?> get props => [accountJid, address];
}

class EmailRecipientFilter extends Equatable {
  const EmailRecipientFilter({required this.address, this.accountJid});

  final String address;
  final String? accountJid;

  EmailRecipientFilter inMailbox(String? mailbox) => mailbox == accountJid
      ? this
      : EmailRecipientFilter(address: address, accountJid: mailbox);

  @override
  List<Object?> get props => [address, accountJid];
}

class EmailRecipientSearchResult extends Equatable {
  const EmailRecipientSearchResult({
    required this.chat,
    required this.message,
    required this.address,
  });

  final Chat chat;
  final Message message;
  final String address;

  @override
  List<Object?> get props => [chat, message, address];
}
