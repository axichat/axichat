// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

@DriftAccessor(tables: [Messages])
class MessagesAccessor extends BaseAccessor<Message, $MessagesTable>
    with _$MessagesAccessorMixin {
  MessagesAccessor(super.attachedDatabase);

  @override
  $MessagesTable get table => messages;

  Stream<List<Message>> watchChat(String jid, {int limit = 50}) =>
      (select(table)
            ..where((table) => table.chatId.equals(jid))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.timestamp,
                mode: OrderingMode.desc,
              ),
            ])
            ..limit(limit))
          .watch();

  Future<List<Message>> selectChatMessages(String jid) =>
      (select(table)
            ..where((table) => table.chatId.equals(jid))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.timestamp,
                mode: OrderingMode.desc,
              ),
            ]))
          .get();

  @override
  Future<Message?> selectOne(({String chatId, String stanzaId}) key) =>
      selectOneByStanzaId(chatId: key.chatId, stanzaId: key.stanzaId);

  Future<Message?> selectOneByStanzaId({
    required String chatId,
    required String stanzaId,
  }) =>
      (select(table)..where(
            (table) =>
                table.chatId.equals(chatId) & table.stanzaID.equals(stanzaId),
          ))
          .getSingleOrNull();

  Future<void> updateTrust(int device, BTBVTrustState trust, bool trusted) =>
      (update(table)..where((table) => table.deviceID.equals(device))).write(
        MessagesCompanion(trust: Value(trust)),
      );

  @override
  Future<void> deleteOne(({String chatId, String stanzaId}) key) =>
      (delete(table)..where(
            (item) =>
                item.chatId.equals(key.chatId) &
                item.stanzaID.equals(key.stanzaId),
          ))
          .go();

  Future<void> deleteChatMessages(String jid) =>
      (delete(table)..where((item) => item.chatId.equals(jid))).go();
}

@DriftAccessor(tables: [Chats])
class ChatsAccessor extends BaseAccessor<Chat, $ChatsTable>
    with _$ChatsAccessorMixin {
  ChatsAccessor(super.attachedDatabase);

  @override
  $ChatsTable get table => chats;

  @override
  Stream<List<Chat>> watchAll() =>
      _orderedQuery(predicate: table.provisional.equals(false)).watch();

  @override
  Future<List<Chat>> selectAll() =>
      _orderedQuery(predicate: table.provisional.equals(false)).get();

  Stream<List<SpamListEntry>> watchSpamEntries() {
    final message = alias(attachedDatabase.messages, 'spam_message');
    final latest = const CustomExpression<int>(
      '(SELECT rowid FROM messages WHERE chat_jid = chats.jid ORDER BY timestamp DESC, rowid DESC LIMIT 1)',
    );
    final query =
        select(table).join([
            leftOuterJoin(
              message,
              message.chatId.equalsExp(table.chatId) &
                  ((table.spam.equals(true) & message.rowId.equalsExp(latest)) |
                      (table.spam.equals(false) &
                          message.providerSpam.equals(true))),
            ),
          ])
          ..where(table.spam.equals(true) | message.providerSpam.equals(true))
          ..orderBy([
            OrderingTerm(
              expression: coalesce<DateTime>([
                message.timestamp,
                table.lastChangeTimestamp,
              ]),
              mode: OrderingMode.desc,
            ),
          ]);
    return query
        .map((row) {
          final storedMessage = row.readTableOrNull(message);
          return SpamListEntry(
            chat: row.readTable(table),
            messages: storedMessage == null
                ? const <Message>[]
                : [storedMessage],
          );
        })
        .watch()
        .map((entries) {
          final grouped = <Object, SpamListEntry>{};
          for (final entry in entries) {
            final message = entry.message;
            if (!entry.isProviderSpam || message == null) {
              grouped[(chatId: entry.chat.chatId)] = entry;
              continue;
            }
            final rfcGroupKey = message.emailRfcGroupKey;
            final Object key;
            if (rfcGroupKey == null) {
              key = (chatId: message.chatId, stanzaId: message.stanzaID);
            } else {
              key = rfcGroupKey;
            }
            final previous = grouped[key];
            if (previous == null) {
              grouped[key] = entry;
            } else {
              grouped[key] = SpamListEntry(
                chat: entry.chat,
                messages: [...previous.messages, message],
              );
            }
          }
          return List<SpamListEntry>.unmodifiable(grouped.values);
        });
  }

  Stream<List<Chat>> watchRange({required int start, required int end}) =>
      _orderedRangeQuery(start: start, end: end).watch();

  Future<List<Chat>> selectRange({required int start, required int end}) =>
      _orderedRangeQuery(start: start, end: end).get();

  Stream<List<Chat>> watchHome({required int recentLimit}) =>
      _homeQuery(recentLimit: recentLimit).watch();

  Future<List<Chat>> selectHome({required int recentLimit}) =>
      _homeQuery(recentLimit: recentLimit).get();

  Selectable<Chat> _homeQuery({required int recentLimit}) {
    final recentJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate:
          table.archived.equals(false) &
          table.spam.equals(false) &
          table.hidden.equals(false),
    );
    final recentArchivedJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate: table.archived.equals(true) & table.hidden.equals(false),
    );
    final recentSpamJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate: table.spam.equals(true) & table.hidden.equals(false),
    );
    return _orderedQuery(
      predicate:
          table.provisional.equals(false) &
          (table.unreadCount.isBiggerThanValue(0) |
              table.chatId.isInQuery(recentJids) |
              table.chatId.isInQuery(recentArchivedJids) |
              table.chatId.isInQuery(recentSpamJids)),
    );
  }

  JoinedSelectStatement<$ChatsTable, Chat> _recentJidsQuery({
    required int recentLimit,
    required Expression<bool> predicate,
  }) {
    return selectOnly(table)
      ..addColumns([table.chatId])
      ..where(predicate & table.provisional.equals(false))
      ..orderBy([
        OrderingTerm(
          expression: table.lastChangeTimestamp,
          mode: OrderingMode.desc,
        ),
        OrderingTerm(expression: table.chatId, mode: OrderingMode.asc),
      ])
      ..limit(recentLimit);
  }

  Stream<List<Chat>> watchUnreadForFolderBadges() =>
      _unreadFolderBadgeQuery().watch();

  Future<List<Chat>> selectUnreadForFolderBadges() =>
      _unreadFolderBadgeQuery().get();

  Selectable<Chat> _orderedQuery({
    Expression<bool>? predicate,
    int? limit,
    int? offset,
  }) {
    final roster = attachedDatabase.roster;
    final contacts = attachedDatabase.privateContactRecords;
    final messages = attachedDatabase.messages;
    final knownSender =
        existsQuery(
          selectOnly(roster)
            ..addColumns([const Constant(1)])
            ..where(roster.jid.equalsExp(table.peerJid)),
        ) |
        existsQuery(
          selectOnly(contacts)
            ..addColumns([const Constant(1)])
            ..where(
              contacts.addressKey.equalsExp(table.peerJid) &
                  contacts.active.equals(true) &
                  contacts.manual.equals(true),
            ),
        ) |
        existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  messages.senderJid.equalsExp(table.accountJid) &
                  messages.pseudoMessageType.isNull(),
            ),
        );
    final hasNonSpamMessages =
        existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  messages.providerSpam.equals(false) &
                  (messages.pseudoMessageType.isNull() |
                      messages.pseudoMessageType
                          .equalsValue(PseudoMessageType.emailEncryptionStatus)
                          .not()),
            ),
        ) |
        existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(messages.chatId.equalsExp(table.chatId)),
        ).not();
    final query = select(table).join(const [])
      ..addColumns([knownSender, hasNonSpamMessages]);
    if (predicate != null) {
      query.where(predicate);
    }
    query.orderBy([
      OrderingTerm(
        expression: table.lastChangeTimestamp,
        mode: OrderingMode.desc,
      ),
      OrderingTerm(expression: table.chatId, mode: OrderingMode.asc),
    ]);
    if (limit != null) {
      query.limit(limit, offset: offset);
    }
    return query.map(
      (row) => row
          .readTable(table)
          .copyWith(
            knownSender: row.read(knownSender) == true,
            hasNonSpamMessages: row.read(hasNonSpamMessages) == true,
          ),
    );
  }

  Selectable<Chat> _orderedRangeQuery({required int start, required int end}) {
    if (end > start) {
      return _orderedQuery(
        predicate: table.provisional.equals(false),
        limit: end - start,
        offset: start,
      );
    }
    return _orderedQuery(predicate: table.provisional.equals(false));
  }

  Selectable<Chat> _unreadFolderBadgeQuery() => _orderedQuery(
    predicate:
        table.provisional.equals(false) &
        table.unreadCount.isBiggerThanValue(0),
  );

  Stream<Chat?> watchOne(String jid) =>
      _orderedQuery(predicate: table.chatId.equals(jid)).watchSingleOrNull();

  @override
  Future<Chat?> selectOne(String value) =>
      _orderedQuery(predicate: table.chatId.equals(value)).getSingleOrNull();

  Future<List<Chat>> selectForJids(List<String> jids) {
    if (jids.isEmpty) return Future.value(const []);
    return _orderedQuery(predicate: table.chatId.isIn(jids)).get();
  }

  Future<Chat?> selectOpen() => _orderedQuery(
    predicate: table.open.equals(true) & table.provisional.equals(false),
  ).getSingleOrNull();

  Future<Chat?> selectDirectChat({
    required String accountJid,
    required String peerJid,
  }) => _orderedQuery(
    predicate:
        table.accountJid.equals(accountJid) & table.peerJid.equals(peerJid),
  ).getSingleOrNull();

  Future<List<Chat>> closeOpen() =>
      (update(table)..where((table) => table.open.equals(true))).writeReturning(
        const ChatsCompanion(
          open: Value(false),
          chatState: Value(mox.ChatState.gone),
        ),
      );

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((item) => item.chatId.equals(value))).go();
}
