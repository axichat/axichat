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
  Future<Message?> selectOne(String stanzaId) => (select(
    table,
  )..where((table) => table.stanzaID.equals(stanzaId))).getSingleOrNull();

  Future<Message?> selectOneByStanzaId({
    required String chatId,
    required String stanzaId,
  }) =>
      (select(table)..where(
            (table) =>
                table.chatId.equals(chatId) & table.stanzaID.equals(stanzaId),
          ))
          .getSingleOrNull();

  Future<Message?> selectOneByOriginID(String originID) => (select(
    table,
  )..where((table) => table.originID.equals(originID))).getSingleOrNull();

  Future<Message?> selectOneByMucStanzaId(
    String mucStanzaId, {
    String? chatId,
  }) {
    final query = select(table)
      ..where((tbl) => tbl.mucStanzaId.equals(mucStanzaId));
    final normalizedChatJid = chatId?.trim();
    if (normalizedChatJid != null && normalizedChatJid.isNotEmpty) {
      query.where((tbl) => tbl.chatId.equals(normalizedChatJid));
    }
    return query.getSingleOrNull();
  }

  Future<void> updateTrust(int device, BTBVTrustState trust, bool trusted) =>
      (update(table)..where((table) => table.deviceID.equals(device))).write(
        MessagesCompanion(trust: Value(trust)),
      );

  @override
  Future<void> deleteOne(String stanzaId) =>
      (delete(table)..where((item) => item.stanzaID.equals(stanzaId))).go();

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
  Stream<List<Chat>> watchAll() => _orderedQuery().watch();

  @override
  Future<List<Chat>> selectAll() => _orderedQuery().get();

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
      predicate: table.archived.equals(true),
    );
    final recentSpamJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate: table.spam.equals(true),
    );
    return _orderedQuery(
      predicate:
          table.unreadCount.isBiggerThanValue(0) |
          table.chatId.isInQuery(recentJids) |
          table.chatId.isInQuery(recentArchivedJids) |
          table.chatId.isInQuery(recentSpamJids),
    );
  }

  JoinedSelectStatement<$ChatsTable, Chat> _recentJidsQuery({
    required int recentLimit,
    required Expression<bool> predicate,
  }) {
    return selectOnly(table)
      ..addColumns([table.chatId])
      ..where(predicate)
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
    final query = select(table).join(const []);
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
    return query.map((row) => row.readTable(table));
  }

  Selectable<Chat> _orderedRangeQuery({required int start, required int end}) {
    if (end > start) {
      return _orderedQuery(limit: end - start, offset: start);
    }
    return _orderedQuery();
  }

  Selectable<Chat> _unreadFolderBadgeQuery() =>
      _orderedQuery(predicate: table.unreadCount.isBiggerThanValue(0));

  Stream<Chat?> watchOne(String jid) =>
      _orderedQuery(predicate: table.chatId.equals(jid)).watchSingleOrNull();

  @override
  Future<Chat?> selectOne(String value) =>
      _orderedQuery(predicate: table.chatId.equals(value)).getSingleOrNull();

  Future<List<Chat>> selectForJids(List<String> jids) {
    if (jids.isEmpty) return Future.value(const []);
    return _orderedQuery(predicate: table.chatId.isIn(jids)).get();
  }

  Future<Chat?> selectOpen() =>
      _orderedQuery(predicate: table.open.equals(true)).getSingleOrNull();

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
