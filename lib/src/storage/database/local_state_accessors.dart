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
