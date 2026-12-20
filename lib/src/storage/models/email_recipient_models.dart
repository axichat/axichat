// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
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

final class RecipientRuleConditions extends Equatable {
  const RecipientRuleConditions._(this.senders, this.recipients);

  final List<String> senders;
  final List<String> recipients;

  String get firstAddress => senders.isEmpty ? recipients.first : senders.first;

  static String? address(String raw) {
    final value = validatedEmailAddress(raw)?.toLowerCase();
    return value != null && value.isValidEmailAddress ? value : null;
  }

  static RecipientRuleConditions? parse({
    required Iterable<String> senders,
    required Iterable<String> recipients,
  }) {
    final from = senders.map(address).toSet();
    final to = recipients.map(address).toSet();
    if ((from.isEmpty && to.isEmpty) ||
        from.contains(null) ||
        to.contains(null)) {
      return null;
    }
    return RecipientRuleConditions._(
      List.unmodifiable(from.cast<String>()),
      List.unmodifiable(to.cast<String>()),
    );
  }

  @override
  List<Object> get props => [senders, recipients];
}

final class RecipientFolderRule extends Equatable {
  const RecipientFolderRule({
    required this.ruleId,
    required this.updateId,
    required this.accountJid,
    required this.collectionId,
    required this.conditions,
    required this.updatedAtUs,
    required this.enabled,
    required this.deleted,
  });

  final String ruleId;
  final String updateId;
  final String accountJid;
  final String collectionId;
  final RecipientRuleConditions conditions;
  final int updatedAtUs;
  final bool enabled;
  final bool deleted;

  @override
  List<Object> get props => [
    ruleId,
    updateId,
    accountJid,
    collectionId,
    conditions,
    updatedAtUs,
    enabled,
    deleted,
  ];
}

@DataClassName('RecipientFolderRuleRecord')
@TableIndex(
  name: 'idx_recipient_folder_rules_match',
  columns: {#collectionId, #accountJid},
)
class RecipientFolderRules extends Table {
  TextColumn get ruleId => text()();
  TextColumn get updateId => text()();
  TextColumn get accountJid => text()();
  TextColumn get collectionId => text()();
  IntColumn get updatedAtUs => integer()();
  BoolColumn get enabled => boolean()();
  BoolColumn get deleted => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {ruleId};
}

@DataClassName('RecipientFolderRuleAddress')
@TableIndex(
  name: 'idx_recipient_folder_rule_address',
  columns: {#address, #fromSender, #ruleId},
)
class RecipientFolderRuleAddresses extends Table {
  TextColumn get ruleId => text().references(
    RecipientFolderRules,
    #ruleId,
    onDelete: KeyAction.cascade,
  )();
  BoolColumn get fromSender => boolean()();
  TextColumn get address => text()();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {ruleId, fromSender, address};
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
