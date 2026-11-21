// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

@DataClassName('LocalPromptStateRow')
class LocalPromptStates extends Table {
  TextColumn get accountJid => text()();

  TextColumn get promptId => text()();

  TextColumn get status => text()();

  IntColumn get updatedAtMillis => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {accountJid, promptId};
}

@DataClassName('EmailHistoryImportJournalRow')
class EmailHistoryImportJournalRows extends Table {
  @override
  String get tableName => 'email_history_import_journal';

  TextColumn get accountJid => text()();

  IntColumn get deltaAccountId => integer()();

  TextColumn get status => text()();

  IntColumn get watermarkDeltaMsgId => integer()();

  IntColumn get targetDeltaMsgId => integer()();

  IntColumn get lastProjectedDeltaMsgId => integer()();

  IntColumn get fetchCompletedValue =>
      integer().named('fetch_completed').withDefault(const Constant(0))();

  IntColumn get updatedAtMillis => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {accountJid, deltaAccountId};
}

@DriftAccessor(tables: [LocalPromptStates])
class LocalPromptStatesAccessor extends DatabaseAccessor<XmppDrift>
    with _$LocalPromptStatesAccessorMixin {
  LocalPromptStatesAccessor(super.attachedDatabase);

  Future<LocalPromptStateRow?> selectOne({
    required String accountJid,
    required String promptId,
  }) =>
      (select(localPromptStates)..where(
            (row) =>
                row.accountJid.equals(accountJid) &
                row.promptId.equals(promptId),
          ))
          .getSingleOrNull();

  Future<void> upsert(LocalPromptStateRow row) =>
      into(localPromptStates).insertOnConflictUpdate(row);
}

@DriftAccessor(tables: [EmailHistoryImportJournalRows])
class EmailHistoryImportJournalAccessor extends DatabaseAccessor<XmppDrift>
    with _$EmailHistoryImportJournalAccessorMixin {
  EmailHistoryImportJournalAccessor(super.attachedDatabase);

  Future<EmailHistoryImportJournalRow?> selectOne({
    required String accountJid,
    required int deltaAccountId,
  }) =>
      (select(emailHistoryImportJournalRows)..where(
            (row) =>
                row.accountJid.equals(accountJid) &
                row.deltaAccountId.equals(deltaAccountId),
          ))
          .getSingleOrNull();

  Future<void> upsert(EmailHistoryImportJournalRow row) =>
      into(emailHistoryImportJournalRows).insertOnConflictUpdate(row);

  Future<void> deleteOne({
    required String accountJid,
    required int deltaAccountId,
  }) =>
      (delete(emailHistoryImportJournalRows)..where(
            (row) =>
                row.accountJid.equals(accountJid) &
                row.deltaAccountId.equals(deltaAccountId),
          ))
          .go();
}

enum MailboxHistoryPhase {
  idle,
  inbox,
  folders,
  snapshot,
  scan,
  sent,
  chooseFolder,
  requestFolder,
}

@DataClassName('MailboxHistory')
class MailboxHistories extends Table {
  IntColumn get accountId => integer()();
  TextColumn get address => text()();
  IntColumn get phase => intEnum<MailboxHistoryPhase>()();
  IntColumn get allowance => integer().withDefault(const Constant(0))();
  TextColumn get inboxCursor => text().nullable()();
  BoolColumn get extendSent => boolean().withDefault(const Constant(false))();
  BoolColumn get background => boolean().withDefault(const Constant(false))();
  BoolColumn get live => boolean().withDefault(const Constant(false))();
  TextColumn get folder => text().nullable()();
  IntColumn get validity => integer().nullable()();
  IntColumn get indexedThrough => integer().withDefault(const Constant(0))();
  IntColumn get liveAfter => integer().nullable()();
  IntColumn get upper => integer().nullable()();
  IntColumn get beforeUid => integer().nullable()();
  IntColumn get cutoff => integer().nullable()();
  IntColumn get inboxChecked => integer().withDefault(const Constant(0))();
  IntColumn get sentChecked => integer().withDefault(const Constant(0))();
  IntColumn get added => integer().withDefault(const Constant(0))();
  IntColumn get unplaced => integer().withDefault(const Constant(0))();
  IntColumn get sentTotal => integer().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {accountId, address, background};
}

@DataClassName('SentHistoryEntry')
@TableIndex(
  name: 'idx_sent_history_window',
  columns: {#accountId, #address, #folder, #validity, #handled, #stamp, #uid},
)
class SentHistoryEntries extends Table {
  IntColumn get accountId => integer()();
  TextColumn get address => text()();
  TextColumn get folder => text()();
  IntColumn get validity => integer()();
  IntColumn get uid => integer()();
  IntColumn get stamp => integer()();
  TextColumn get reviewAlias => text().nullable()();
  BoolColumn get handled => boolean().withDefault(const Constant(false))();
  @override
  Set<Column<Object>> get primaryKey => {
    accountId,
    address,
    folder,
    validity,
    uid,
  };
}

class MailboxHistoryAliases extends Table {
  IntColumn get accountId => integer()();
  TextColumn get address => text()();
  TextColumn get alias => text()();
  @override
  Set<Column<Object>> get primaryKey => {accountId, address, alias};
}

mixin _MailboxHistoryQueries on _$XmppDrift {
  Future<bool> hasAccountConversations(
    String address,
    MessageTransport transport,
  ) async =>
      (await (select(chats)
                ..where(
                  (c) =>
                      c.accountJid.equals(address) &
                      switch (transport) {
                        MessageTransport.xmpp => c.transport.equals(
                          MessageTransport.xmpp.index,
                        ),
                        MessageTransport.email =>
                          c.transport.equals(MessageTransport.email.index) |
                              c.deltaChatId.isNotNull() |
                              c.emailAddress.isNotNull() |
                              c.emailFromAddress.isNotNull(),
                      },
                )
                ..limit(1))
              .get())
          .isNotEmpty;
  Future<MailboxHistory?> readMailboxHistory(
    int id,
    String address, {
    bool background = false,
  }) =>
      (select(mailboxHistories)..where(
            (s) =>
                s.accountId.equals(id) &
                s.address.equals(address) &
                s.background.equals(background),
          ))
          .getSingleOrNull();
  Future<void> writeMailboxHistory(MailboxHistory state) =>
      into(mailboxHistories).insertOnConflictUpdate(state);
  Future<int?> oldestLoadedEmail(int id, String address) async {
    final oldest = messages.timestamp.min();
    final query = selectOnly(messages)
      ..addColumns([oldest])
      ..join([innerJoin(chats, chats.chatId.equalsExp(messages.chatId))])
      ..where(
        messages.deltaAccountId.equals(id) &
            chats.accountJid.equals(address) &
            messages.deltaMsgId.isNotNull() &
            messages.pseudoMessageType.isNull() &
            messages.retracted.not(),
      );
    final date = (await query.getSingle()).read(oldest);
    return date == null ? null : date.millisecondsSinceEpoch ~/ 1000;
  }

  Future<void> indexSentEntries(List<SentHistoryEntry> entries) => batch(
    (b) => b.insertAll(
      sentHistoryEntries,
      entries,
      mode: InsertMode.insertOrIgnore,
    ),
  );
  Expression<bool> _pendingSent(MailboxHistory s) =>
      sentHistoryEntries.accountId.equals(s.accountId) &
      sentHistoryEntries.address.equals(s.address) &
      sentHistoryEntries.folder.equals(s.folder!) &
      sentHistoryEntries.validity.equals(s.validity!) &
      sentHistoryEntries.handled.not() &
      sentHistoryEntries.reviewAlias.isNull();
  Expression<bool> _inSentWindow(MailboxHistory s) {
    final forward = sentHistoryEntries.uid.isBiggerThanValue(s.liveAfter!);
    if (s.live || s.cutoff == null) return forward;
    return forward | sentHistoryEntries.stamp.isBiggerOrEqualValue(s.cutoff!);
  }

  Future<int?> olderSentBoundary(MailboxHistory s, int n) async {
    final cutoff = s.cutoff;
    final candidates =
        _pendingSent(s) &
        sentHistoryEntries.uid.isSmallerOrEqualValue(s.liveAfter!);
    final window = cutoff == null
        ? candidates
        : candidates & sentHistoryEntries.stamp.isSmallerThanValue(cutoff);
    final rows =
        await (select(sentHistoryEntries)
              ..where((_) => window)
              ..orderBy([
                (r) => OrderingTerm.desc(r.stamp),
                (r) => OrderingTerm.desc(r.uid),
              ])
              ..limit(n))
            .get();
    return rows.isEmpty ? null : rows.last.stamp;
  }

  Future<List<SentHistoryEntry>> nextSentEntries(MailboxHistory s, int n) =>
      (select(sentHistoryEntries)
            ..where((_) => _pendingSent(s) & _inSentWindow(s))
            ..orderBy([
              (r) => OrderingTerm.desc(r.stamp),
              (r) => OrderingTerm.desc(r.uid),
            ])
            ..limit(n))
          .get();
  Future<int> countSentEntries(MailboxHistory s) async {
    final count = sentHistoryEntries.uid.count();
    return (await (selectOnly(sentHistoryEntries)
              ..addColumns([count])
              ..where(_pendingSent(s) & _inSentWindow(s)))
            .getSingle())
        .read(count)!;
  }

  Future<List<String>> confirmedHistoryAliases(int id, String address) async =>
      (await (select(mailboxHistoryAliases)..where(
                (r) => r.accountId.equals(id) & r.address.equals(address),
              ))
              .get())
          .map((row) => row.alias)
          .toList();

  Future<List<String>> pendingHistoryAliases(MailboxHistory state) async {
    if (state.folder == null || state.validity == null) return [];
    final alias = sentHistoryEntries.reviewAlias;
    final rows =
        await (selectOnly(sentHistoryEntries, distinct: true)
              ..addColumns([alias])
              ..where(
                sentHistoryEntries.accountId.equals(state.accountId) &
                    sentHistoryEntries.address.equals(state.address) &
                    sentHistoryEntries.folder.equals(state.folder!) &
                    sentHistoryEntries.validity.equals(state.validity!) &
                    alias.isNotNull(),
              ))
            .get();
    return rows.map((r) => r.read(alias)!).toList()..sort();
  }

  Future<void> flagHistoryAlias(
    MailboxHistory state,
    int uid,
    String alias,
  ) async {
    await (update(sentHistoryEntries)
          ..where((r) => _pendingSent(state) & r.uid.equals(uid)))
        .write(SentHistoryEntriesCompanion(reviewAlias: Value(alias)));
  }

  Future<void> confirmHistoryAlias(MailboxHistory state, String alias) async {
    if (!(await pendingHistoryAliases(state)).contains(alias)) {
      throw const FormatException('Unknown history alias');
    }
    await into(mailboxHistoryAliases).insert(
      MailboxHistoryAliasesCompanion.insert(
        accountId: state.accountId,
        address: state.address,
        alias: alias,
      ),
      mode: InsertMode.insertOrIgnore,
    );
    await (update(sentHistoryEntries)..where(
          (r) =>
              r.accountId.equals(state.accountId) &
              r.address.equals(state.address) &
              r.reviewAlias.equals(alias),
        ))
        .write(const SentHistoryEntriesCompanion(reviewAlias: Value(null)));
  }

  Future<void> finishSentEntries(MailboxHistory s, List<int> uids) async {
    await (update(sentHistoryEntries)
          ..where((r) => _pendingSent(s) & r.uid.isIn(uids)))
        .write(const SentHistoryEntriesCompanion(handled: Value(true)));
  }
}
