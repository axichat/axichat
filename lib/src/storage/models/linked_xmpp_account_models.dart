// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:drift/drift.dart';

enum LinkedXmppEndpointSecurity { startTls, directTls }

enum LinkedXmppMamSyncPhase {
  baselineInProgress,

  established,

  recentWindowAvailable,

  recentWindowExhausted;

  bool get needsRecentWindow => this == baselineInProgress;

  bool get canDiscoverOlder => this == recentWindowAvailable;

  bool get hasCompleteLocalArchive =>
      this == established || this == recentWindowExhausted;
}

enum LinkedXmppPendingMutationKind { correction, retraction, reaction }

@DataClassName('LinkedXmppAccount')
class LinkedXmppAccounts extends Table {
  TextColumn get principalJid => text()();

  TextColumn get accountJid => text()();

  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  TextColumn get hostOverride => text().nullable()();

  IntColumn get portOverride => integer().nullable()();

  TextColumn get endpointSecurity =>
      textEnum<LinkedXmppEndpointSecurity>().nullable()();

  DateTimeColumn get authenticatedAt => dateTime().nullable()();

  DateTimeColumn get linkedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  @override
  Set<Column<Object>> get primaryKey => {principalJid, accountJid};

  @override
  List<String> get customConstraints => const [
    'CHECK (port_override IS NULL OR '
        '(port_override >= 1 AND port_override <= 65535))',
    'CHECK ((host_override IS NULL AND port_override IS NULL AND '
        'endpoint_security IS NULL) OR (host_override IS NOT NULL AND '
        'port_override IS NOT NULL AND endpoint_security IS NOT NULL))',
  ];
}

@DataClassName('LinkedXmppBlock')
class LinkedXmppBlocks extends Table {
  TextColumn get principalJid => text()();
  TextColumn get accountJid => text()();
  TextColumn get jid => text()();
  DateTimeColumn get blockedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  @override
  Set<Column<Object>> get primaryKey => {principalJid, accountJid, jid};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (principal_jid, account_jid) '
        'REFERENCES linked_xmpp_accounts (principal_jid, account_jid) '
        'ON DELETE CASCADE',
  ];
}

final class XmppPeerBlock {
  const XmppPeerBlock({
    required this.accountJid,
    required this.jid,
    required this.blockedAt,
  });
  final String accountJid;
  final String jid;
  final DateTime blockedAt;
}

@DataClassName('LinkedXmppRosterEntry')
class LinkedXmppRosterEntries extends Table {
  TextColumn get principalJid => text()();
  TextColumn get accountJid => text()();
  TextColumn get addressKey => text()();
  TextColumn get peerJid => text()();
  BoolColumn get isRoom => boolean().withDefault(const Constant(false))();
  TextColumn get title => text()();
  TextColumn get subscription => text()();
  DateTimeColumn get addedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {principalJid, accountJid, addressKey};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (principal_jid, account_jid) '
        'REFERENCES linked_xmpp_accounts (principal_jid, account_jid) '
        'ON DELETE CASCADE',
  ];
}

@DataClassName('LinkedXmppMamSyncState')
class LinkedXmppMamSyncStates extends Table {
  TextColumn get principalJid => text()();

  TextColumn get accountJid => text()();

  TextColumn get archiveCursor => text().nullable()();

  TextColumn get catchUpCursor => text().nullable()();

  TextColumn get phase => textEnum<LinkedXmppMamSyncPhase>()();

  DateTimeColumn get catchUpSince => dateTime().nullable()();

  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  @override
  Set<Column<Object>> get primaryKey => {principalJid, accountJid};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (principal_jid, account_jid) '
        'REFERENCES linked_xmpp_accounts (principal_jid, account_jid) '
        'ON DELETE CASCADE',
  ];
}

@DataClassName('LinkedXmppPendingMutation')
@TableIndex(
  name: 'linked_xmpp_pending_mutation_target',
  columns: {#principalJid, #accountJid, #chatId, #referenceId},
)
class LinkedXmppPendingMutations extends Table {
  TextColumn get principalJid => text()();

  TextColumn get accountJid => text()();

  TextColumn get chatId => text()();

  TextColumn get mutationId => text()();

  TextColumn get stanzaId => text().nullable()();

  TextColumn get referenceId => text()();

  TextColumn get senderJid => text()();

  TextColumn get kind => textEnum<LinkedXmppPendingMutationKind>()();

  TextColumn get body => text().nullable()();

  TextColumn get subject => text().nullable()();

  TextColumn get omemoFingerprint => text().nullable()();

  TextColumn get emojisJson => text().nullable()();

  DateTimeColumn get occurredAt => dateTime()();

  DateTimeColumn get delayedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {
    principalJid,
    accountJid,
    chatId,
    mutationId,
  };

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (principal_jid, account_jid) '
        'REFERENCES linked_xmpp_accounts (principal_jid, account_jid) '
        'ON DELETE CASCADE',
  ];
}
