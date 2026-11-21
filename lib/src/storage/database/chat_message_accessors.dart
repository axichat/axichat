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
    final providerPart = alias(attachedDatabase.messages, 'provider_spam_part');
    final originId = FunctionCallExpression<String>('trim', [
      message.originID,
      const Constant<String>(' <>'),
    ]);
    final providerGroup =
        message.providerSpam.equals(true) |
        existsQuery(
          select(providerPart)..where(
            (part) =>
                part.chatId.equalsExp(message.chatId) &
                part.providerSpam.equals(true) &
                part.originID.isInExp([
                  message.originID,
                  originId,
                  const Constant<String>('<') +
                      originId +
                      const Constant<String>('>'),
                ]) &
                part.senderJid.lower().equalsExp(message.senderJid.lower()),
          ),
        );
    final query =
        select(table).join([
          innerJoin(
            message,
            message.chatId.equalsExp(table.chatId) &
                providerGroup &
                CustomExpression<bool>(
                  attachedDatabase._visibleMessageSqlPredicate('spam_message'),
                ),
          ),
        ])..orderBy([
          OrderingTerm(
            expression: coalesce<DateTime>([
              message.timestamp,
              table.lastChangeTimestamp,
            ]),
            mode: OrderingMode.desc,
          ),
          OrderingTerm(expression: message.rowId, mode: OrderingMode.desc),
        ]);
    return query.watch().map((rows) {
      final grouped = <Object, ({Chat chat, List<Message> parts})>{};
      for (final row in rows) {
        final messagePart = row.readTable(message);
        final group = messagePart.emailRfcGroupKey;
        final Object key = switch (group) {
          null => (chatId: messagePart.chatId, stanzaId: messagePart.stanzaID),
          final String group => group,
        };
        grouped
            .putIfAbsent(
              key,
              () => (chat: row.readTable(table), parts: <Message>[]),
            )
            .parts
            .add(messagePart);
      }
      return List<SpamListEntry>.unmodifiable([
        for (final group in grouped.values)
          if (group.parts.any((part) => part.providerSpam))
            SpamListEntry(
              chat: group.chat,
              messages: List.unmodifiable(group.parts),
            ),
      ]);
    });
  }

  Stream<List<Chat>> watchRange({required int start, required int end}) =>
      _orderedRangeQuery(start: start, end: end).watch();

  Future<List<Chat>> selectRange({required int start, required int end}) =>
      _orderedRangeQuery(start: start, end: end).get();

  Stream<List<Chat>> watchHome({
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) => _homeQuery(
    recentLimit: recentLimit,
    unknownSenderPolicy: unknownSenderPolicy,
    ownedSenderAddresses: ownedSenderAddresses,
    requestPlacements: requestPlacements,
  ).watch();

  Future<List<Chat>> selectHome({
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) => _homeQuery(
    recentLimit: recentLimit,
    unknownSenderPolicy: unknownSenderPolicy,
    ownedSenderAddresses: ownedSenderAddresses,
    requestPlacements: requestPlacements,
  ).get();

  Expression<bool> _requestExpression({
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) {
    final placements = <String, Map<String, String>>{};
    for (final entry in requestPlacements.entries) {
      placements.putIfAbsent(
        entry.key.accountJid,
        () => {},
      )[entry.key.peerJid] = entry.value.name;
    }
    final placement = FunctionCallExpression<String>('json_extract', [
      Variable<String>(jsonEncode(placements)),
      const Constant<String>(r'$.') +
          FunctionCallExpression<String>('json_quote', [table.accountJid]) +
          const Constant<String>('.') +
          FunctionCallExpression<String>('json_quote', [table.peerJid]),
    ]);
    return table.emailGroupPlacement.equals(EmailGroupPlacement.request.index) |
        (table.type.equals(ChatType.chat.index) &
            _savedContact.not() &
            table.spam.equals(false) &
            coalesce<bool>([
              table.peerJid.equals(EndpointConfig.axiImDomain),
              const Constant(false),
            ]).not() &
            coalesce<bool>([
              table.accountJid.equalsExp(table.peerJid),
              const Constant(false),
            ]).not() &
            (coalesce<bool>([
                  placement.equals(ChatRequestPlacement.requests.name),
                  const Constant(false),
                ]) |
                (placement.isNull() &
                    table.providerInboxHistory.not() &
                    coalesce<bool>([
                      ownedSenderAddresses.entries.fold<Expression<bool>>(
                        const Constant(false),
                        (expression, entry) =>
                            expression |
                            (table.transport.equals(entry.key.index) &
                                table.peerJid.isIn(entry.value)),
                      ),
                      const Constant(false),
                    ]).not() &
                    _knownSender.not() &
                    Constant(
                      unknownSenderPolicy == UnknownSenderPolicy.requests,
                    ))));
  }

  Expression<bool> get _visibleNonSpam =>
      table.emailGroupPlacement
          .equals(EmailGroupPlacement.blocked.index)
          .not() &
      table.provisional.equals(false) &
      table.archived.equals(false) &
      table.hidden.equals(false) &
      table.spam.equals(false) &
      _hasNonSpamMessages;

  Stream<List<Chat>> watchMessageRequests({
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) => _orderedQuery(
    predicate:
        _visibleNonSpam &
        _requestExpression(
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
        ),
  ).watch();

  Stream<ChatUnreadCounts> watchUnreadCounts({
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) {
    final request = _requestExpression(
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
    );
    final chats = table.unreadCount.sum(filter: request.not());
    final requests = table.unreadCount.sum(filter: request);
    final query = selectOnly(table)
      ..addColumns([table.accountJid, table.transport, chats, requests])
      ..where(_visibleNonSpam)
      ..groupBy([table.accountJid, table.transport]);
    return query.watch().map((rows) {
      final byAccount =
          <
            ({String? accountJid, MessageTransport transport}),
            ({int chats, int requests})
          >{};
      var chatCount = 0;
      var requestCount = 0;
      for (final row in rows) {
        final accountJid = row.read(table.accountJid);
        final transport = row.read(table.transport);
        final counts = (
          chats: row.read(chats) ?? 0,
          requests: row.read(requests) ?? 0,
        );
        chatCount += counts.chats;
        requestCount += counts.requests;
        if (transport == null) {
          throw StateError("Unread aggregate has no transport");
        }
        byAccount[(
              accountJid: accountJid,
              transport: MessageTransport.values[transport],
            )] =
            counts;
      }
      return ChatUnreadCounts(
        chats: chatCount,
        requests: requestCount,
        byAccount: Map.unmodifiable(byAccount),
      );
    });
  }

  Selectable<Chat> _homeQuery({
    required int recentLimit,
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) {
    final eligible =
        _requestExpression(
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
        ).not() &
        _hasNonSpamMessages;
    final recentJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate:
          table.archived.equals(false) &
          table.spam.equals(false) &
          table.hidden.equals(false) &
          eligible,
    );
    final recentArchivedJids = _recentJidsQuery(
      recentLimit: recentLimit,
      predicate:
          table.archived.equals(true) &
          table.hidden.equals(false) &
          ((table.type.equalsValue(ChatType.archive) &
                      table.transport.equalsValue(MessageTransport.email) &
                      table.peerJid.isNull())
                  .not() |
              existsQuery(
                select(attachedDatabase.messages)
                  ..where((row) => row.chatId.equalsExp(table.chatId)),
              )),
    );
    return _orderedQuery(
      predicate:
          table.emailGroupPlacement.equals(EmailGroupPlacement.shared.index) &
          table.provisional.equals(false) &
          ((table.unreadCount.isBiggerThanValue(0) & eligible) |
              table.chatId.isInQuery(recentJids) |
              table.chatId.isInQuery(recentArchivedJids)),
    );
  }

  JoinedSelectStatement<$ChatsTable, Chat> _recentJidsQuery({
    required int recentLimit,
    required Expression<bool> predicate,
  }) {
    return selectOnly(table)
      ..addColumns([table.chatId])
      ..where(
        predicate &
            table.provisional.equals(false) &
            table.emailGroupPlacement.equals(EmailGroupPlacement.shared.index),
      )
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

  Expression<bool> get _savedContact {
    final roster = attachedDatabase.roster;
    final contacts = attachedDatabase.privateContactRecords;
    final fields = attachedDatabase.privateContactDetailFields;
    return existsQuery(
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
                  (contacts.manual.equals(true) |
                      contacts.favorited.equals(true) |
                      (contacts.displayNameOverride.isNotNull() &
                          contacts.displayNameOverride.length.isBiggerThanValue(
                            0,
                          )) |
                      existsQuery(
                        selectOnly(fields)
                          ..addColumns([const Constant(1)])
                          ..where(
                            fields.addressKey.equalsExp(contacts.addressKey) &
                                fields.active.equals(true),
                          ),
                      )),
            ),
        );
  }

  Expression<bool> get _knownSender {
    final messages = attachedDatabase.messages;
    return _savedContact |
        existsQuery(
          selectOnly(messages)
            ..addColumns([const Constant(1)])
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  messages.senderJid.equalsExp(table.accountJid) &
                  messages.pseudoMessageType.isNull(),
            ),
        );
  }

  Expression<bool> get _hasNonSpamMessages {
    final messages = attachedDatabase.messages;
    return existsQuery(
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
            ..where(
              messages.chatId.equalsExp(table.chatId) &
                  (messages.pseudoMessageType.isNull() |
                      messages.pseudoMessageType
                          .equalsValue(PseudoMessageType.emailEncryptionStatus)
                          .not()),
            ),
        ).not();
  }

  Selectable<Chat> _orderedQuery({
    Expression<bool>? predicate,
    int? limit,
    int? offset,
  }) {
    final knownSender = _knownSender;
    final savedContact = _savedContact;
    final hasNonSpamMessages = _hasNonSpamMessages;
    final previewMessage = alias(attachedDatabase.messages, 'chat_preview');
    const previewRowId = CustomExpression<int>(
      '(SELECT rowid FROM messages WHERE chat_jid = chats.jid AND timestamp = chats.last_change_timestamp ORDER BY rowid DESC LIMIT 1)',
    );
    final query =
        select(table).join([
          leftOuterJoin(
            previewMessage,
            previewMessage.rowId.equalsExp(previewRowId),
            useColumns: false,
          ),
        ])..addColumns([
          knownSender,
          savedContact,
          hasNonSpamMessages,
          previewMessage.subject,
          previewMessage.body,
          previewMessage.deltaMsgId,
          previewMessage.deltaChatId,
        ]);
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
    return query.map((row) {
      final chat = row.readTable(table);
      final subject = row.read(previewMessage.subject);
      final body = row.read(previewMessage.body);
      return _withReadModel(
        chat: chat,
        knownSender: row.read(knownSender) == true,
        savedContact: row.read(savedContact) == true,
        hasNonSpamMessages: row.read(hasNonSpamMessages) == true,
        subject: subject,
        body: body,
        previewDeltaMsgId: row.read(previewMessage.deltaMsgId),
        previewDeltaChatId: row.read(previewMessage.deltaChatId),
      );
    });
  }

  Chat _withReadModel({
    required Chat chat,
    required bool knownSender,
    required bool savedContact,
    required bool hasNonSpamMessages,
    required String? subject,
    required String? body,
    required int? previewDeltaMsgId,
    required int? previewDeltaChatId,
  }) => chat.copyWith(
    knownSender: knownSender,
    savedContact: savedContact,
    hasNonSpamMessages: hasNonSpamMessages,
    lastMessagePreview:
        (previewDeltaMsgId != null || previewDeltaChatId != null) &&
            ChatSubjectCodec.previewEmailText(
                  body: body?.trim(),
                  subject: subject,
                ) ==
                chat.lastMessage
        ? (subject: subject, body: ChatSubjectCodec.previewBodyText(body))
        : null,
  );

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
