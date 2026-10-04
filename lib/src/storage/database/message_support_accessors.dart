// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

@DriftAccessor(tables: [MessageAttachments])
class MessageAttachmentsAccessor
    extends BaseAccessor<MessageAttachmentData, $MessageAttachmentsTable>
    with _$MessageAttachmentsAccessorMixin {
  MessageAttachmentsAccessor(super.attachedDatabase);

  @override
  $MessageAttachmentsTable get table => messageAttachments;

  @override
  Future<MessageAttachmentData?> selectOne(Object value) => (select(
    table,
  )..where((tbl) => tbl.id.equals(value as int))).getSingleOrNull();

  Future<List<MessageAttachmentData>> selectForMessage(
    String messageId, {
    required String chatId,
  }) =>
      (select(table)
            ..where(
              (tbl) =>
                  (tbl.chatId.equals(chatId) & tbl.messageId.equals(messageId)),
            )
            ..orderBy([
              (tbl) => OrderingTerm(
                expression: tbl.sortOrder,
                mode: OrderingMode.asc,
              ),
            ]))
          .get();

  Future<List<MessageAttachmentData>> selectForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) {
    final ids = messageIds.toList(growable: false);
    if (ids.isEmpty) return Future.value(const []);
    return (select(table)
          ..where(
            (tbl) => (tbl.chatId.equals(chatId) & tbl.messageId.isIn(ids)),
          )
          ..orderBy([
            (tbl) =>
                OrderingTerm(expression: tbl.sortOrder, mode: OrderingMode.asc),
          ]))
        .get();
  }

  Future<void> deleteForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) {
    final ids = messageIds.toList(growable: false);
    if (ids.isEmpty) return Future.value();
    return (delete(table)..where(
          (tbl) => (tbl.chatId.equals(chatId) & tbl.messageId.isIn(ids)),
        ))
        .go();
  }

  Future<List<MessageAttachmentData>> selectForGroup(
    String transportGroupId, {
    required String chatId,
  }) =>
      (select(table)
            ..where(
              (tbl) =>
                  tbl.chatId.equals(chatId) &
                  tbl.transportGroupId.equals(transportGroupId),
            )
            ..orderBy([
              (tbl) => OrderingTerm(
                expression: tbl.sortOrder,
                mode: OrderingMode.asc,
              ),
            ]))
          .get();

  Future<int> nextSortOrder(String messageId, {required String chatId}) async {
    final query = selectOnly(table)
      ..addColumns([table.sortOrder.max()])
      ..where(
        (table.chatId.equals(chatId) & table.messageId.equals(messageId)),
      );
    final row = await query.getSingleOrNull();
    final maxOrder = row?.read(table.sortOrder.max()) ?? -1;
    return maxOrder + 1;
  }

  @override
  Future<void> deleteOne(Object value) =>
      (delete(table)..where((tbl) => tbl.id.equals(value as int))).go();

  Future<void> deleteForMessage(String messageId, {required String chatId}) =>
      (delete(table)..where(
            (tbl) =>
                (tbl.chatId.equals(chatId) & tbl.messageId.equals(messageId)),
          ))
          .go();
}

@DriftAccessor(tables: [MessageShares])
class MessageSharesAccessor
    extends BaseAccessor<MessageShareData, $MessageSharesTable>
    with _$MessageSharesAccessorMixin {
  MessageSharesAccessor(super.attachedDatabase);

  @override
  $MessageSharesTable get table => messageShares;

  @override
  Future<MessageShareData?> selectOne(String shareId) => (select(
    table,
  )..where((tbl) => tbl.shareId.equals(shareId))).getSingleOrNull();

  Future<MessageShareData?> selectByToken(String token) => (select(
    table,
  )..where((tbl) => tbl.subjectToken.equals(token))).getSingleOrNull();

  Future<void> updateOriginator(
    String shareId, {
    required int originatorDcAccountId,
    required int originatorDcMsgId,
  }) => (update(table)..where((tbl) => tbl.shareId.equals(shareId))).write(
    MessageSharesCompanion(
      originatorDcAccountId: Value(originatorDcAccountId),
      originatorDcMsgId: Value(originatorDcMsgId),
    ),
  );

  Future<void> updateSubject(String shareId, String? subject) =>
      (update(table)..where((tbl) => tbl.shareId.equals(shareId))).write(
        MessageSharesCompanion(subject: Value(subject)),
      );

  @override
  Future<void> deleteOne(String shareId) =>
      (delete(table)..where((tbl) => tbl.shareId.equals(shareId))).go();
}

@DriftAccessor(tables: [MessageParticipants])
class MessageParticipantsAccessor
    extends BaseAccessor<MessageParticipantData, $MessageParticipantsTable>
    with _$MessageParticipantsAccessorMixin {
  MessageParticipantsAccessor(super.attachedDatabase);

  @override
  $MessageParticipantsTable get table => messageParticipants;

  @override
  Future<MessageParticipantData?> selectOne((String, String) key) =>
      (select(table)..where(
            (tbl) => tbl.shareId.equals(key.$1) & tbl.contactJid.equals(key.$2),
          ))
          .getSingleOrNull();

  @override
  Future<void> deleteOne((String, String) key) =>
      (delete(table)..where(
            (tbl) => tbl.shareId.equals(key.$1) & tbl.contactJid.equals(key.$2),
          ))
          .go();

  Future<List<MessageParticipantData>> selectByShare(String shareId) =>
      (select(table)..where((tbl) => tbl.shareId.equals(shareId))).get();
}

@DriftAccessor(tables: [MessageCopies])
class MessageCopiesAccessor
    extends BaseAccessor<MessageCopyData, $MessageCopiesTable>
    with _$MessageCopiesAccessorMixin {
  MessageCopiesAccessor(super.attachedDatabase);

  @override
  $MessageCopiesTable get table => messageCopies;

  @override
  Future<MessageCopyData?> selectOne(int id) =>
      (select(table)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

  Future<void> insertForDeltaMessage(MessageCopiesCompanion data) =>
      into(table).insert(
        data,
        onConflict: DoUpdate.withExcluded(
          (old, excluded) =>
              MessageCopiesCompanion.custom(dcChatId: excluded.dcChatId),
          target: [table.dcMsgId, table.dcAccountId],
        ),
      );

  @override
  Future<void> deleteOne(int id) =>
      (delete(table)..where((tbl) => tbl.id.equals(id))).go();

  Future<MessageCopyData?> selectByDeltaMsgId(
    int deltaMsgId, {
    required int deltaAccountId,
  }) =>
      (select(table)..where(
            (tbl) =>
                tbl.dcMsgId.equals(deltaMsgId) &
                tbl.dcAccountId.equals(deltaAccountId),
          ))
          .getSingleOrNull();

  Future<String?> selectShareIdForDeltaMsg(
    int deltaMsgId, {
    required int deltaAccountId,
  }) async => (await selectByDeltaMsgId(
    deltaMsgId,
    deltaAccountId: deltaAccountId,
  ))?.shareId;

  Future<List<MessageCopyData>> selectByShare(String shareId) =>
      (select(table)..where((tbl) => tbl.shareId.equals(shareId))).get();
}

@DriftAccessor(tables: [Reactions, ReactionStates, Messages])
class ReactionsAccessor extends DatabaseAccessor<XmppDrift>
    with _$ReactionsAccessorMixin {
  ReactionsAccessor(super.attachedDatabase);

  Stream<List<Reaction>> watchChat(String jid) {
    final query = select(reactions).join([
      innerJoin(
        messages,
        (messages.chatId.equalsExp(reactions.chatId) &
            messages.stanzaID.equalsExp(reactions.messageID)),
      ),
    ])..where(messages.chatId.equals(jid));
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(reactions)).toList(),
    );
  }

  Future<List<Reaction>> selectByChat(String jid) {
    final query = select(reactions).join([
      innerJoin(
        messages,
        (messages.chatId.equalsExp(reactions.chatId) &
            messages.stanzaID.equalsExp(reactions.messageID)),
      ),
    ])..where(messages.chatId.equals(jid));
    return _mapReactions(query);
  }

  Future<List<Reaction>> _mapReactions(
    JoinedSelectStatement<HasResultSet, dynamic> query,
  ) async {
    final rows = await query.get();
    return rows.map((row) => row.readTable(reactions)).toList();
  }

  Future<List<Reaction>> selectByMessageAndSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) =>
      (select(reactions)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                    table.messageID.equals(messageId)) &
                table.senderJid.equals(senderJid),
          ))
          .get();

  Future<void> deleteByMessage(String messageId, {required String chatId}) =>
      (delete(reactions)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                table.messageID.equals(messageId)),
          ))
          .go();

  Future<void> deleteByMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) =>
      (delete(reactions)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                table.messageID.isIn(messageIds)),
          ))
          .go();

  Future<void> deleteByMessageAndSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) =>
      (delete(reactions)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                    table.messageID.equals(messageId)) &
                table.senderJid.equals(senderJid),
          ))
          .go();

  Future<ReactionState?> selectStateByMessageAndSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) =>
      (select(reactionStates)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                    table.messageID.equals(messageId)) &
                table.senderJid.equals(senderJid),
          ))
          .getSingleOrNull();

  Future<void> deleteStateByMessageAndSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) =>
      (delete(reactionStates)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                    table.messageID.equals(messageId)) &
                table.senderJid.equals(senderJid),
          ))
          .go();

  Future<void> upsertState({
    required String chatId,
    required String messageId,
    required String senderJid,
    required DateTime updatedAt,
    required bool identityVerified,
  }) => into(reactionStates).insertOnConflictUpdate(
    ReactionStatesCompanion.insert(
      chatId: chatId,
      messageID: messageId,
      senderJid: senderJid,
      updatedAt: updatedAt.toUtc(),
      identityVerified: Value(identityVerified),
    ),
  );

  Future<void> deleteStatesByMessage(
    String messageId, {
    required String chatId,
  }) =>
      (delete(reactionStates)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                table.messageID.equals(messageId)),
          ))
          .go();

  Future<void> deleteStatesByMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) =>
      (delete(reactionStates)..where(
            (table) =>
                (table.chatId.equals(chatId) &
                table.messageID.isIn(messageIds)),
          ))
          .go();
}

@DriftAccessor(tables: [Drafts])
class DraftsAccessor extends BaseAccessor<Draft, $DraftsTable>
    with _$DraftsAccessorMixin {
  DraftsAccessor(super.attachedDatabase);

  @override
  $DraftsTable get table => drafts;

  @override
  Future<Draft?> selectOne(int id) =>
      (select(table)..where((table) => table.id.equals(id))).getSingleOrNull();

  @override
  Future<void> deleteOne(int id) =>
      (delete(table)..where((item) => item.id.equals(id))).go();
}
