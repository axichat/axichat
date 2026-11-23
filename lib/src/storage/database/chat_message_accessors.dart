// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

extension _MessageTimelineTimestamp on $MessagesTable {
  CustomExpression<int> get _instantMicros => CustomExpression<int>(
    Messages.timestampMicrosSql.replaceAll(
      'timestamp',
      '$aliasedName.timestamp',
    ),
  );
}

@DriftAccessor(tables: [Messages])
class MessagesAccessor extends BaseAccessor<Message, $MessagesTable>
    with _$MessagesAccessorMixin {
  MessagesAccessor(super.attachedDatabase);

  @override
  $MessagesTable get table => messages;

  Stream<List<Message>> watchChat(String jid, {int limit = 50}) =>
      (select(table)
            ..where((table) => table.chatId.equals(jid))
            ..orderBy(
              attachedDatabase._timelineMessageOrdering(newestFirst: true),
            )
            ..limit(limit))
          .watch();

  Future<List<Message>> selectChatMessages(String jid) =>
      (select(table)
            ..where((table) => table.chatId.equals(jid))
            ..orderBy(
              attachedDatabase._timelineMessageOrdering(newestFirst: true),
            ))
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

mixin _RosterChatProjection on _$XmppDrift {
  String get principalAccountJid;

  Expression<bool> _principalRosterChat($ChatsTable chat) =>
      chat.accountJid.equals(principalAccountJid) &
      chat.type.equals(ChatType.chat.index) &
      chat.transport.equals(MessageTransport.xmpp.index) &
      chat.archiveSourceChatId.isNull() &
      chat.peerJid.equalsExp(chat.accountJid).not();

  Expression<bool> _rosterMatchesChat($ChatsTable chat) =>
      _principalRosterChat(chat) & roster.addressKey.equalsExp(chat.peerJid);

  Join _joinChatRoster($ChatsTable chat) =>
      leftOuterJoin(roster, _rosterMatchesChat(chat));

  GenerationContext get _rosterChatJoinContext {
    final context = GenerationContext.fromDb(this)..hasMultipleTables = true;
    _rosterMatchesChat(chats).writeInto(context);
    return context;
  }

  Chat? _mapChatWithRoster(QueryRow row) {
    if (row.readNullable<String>('chats.jid') == null) return null;
    final chat = chats.map(row.data, tablePrefix: 'chats');
    final jid = row.readNullable<String>('roster_jid');
    return jid == null
        ? chat
        : chat.copyWith(
            rosterContact: (jid: jid, title: row.read<String>('roster_title')),
          );
  }

  Chat? _chatWithRoster(TypedResult row, $ChatsTable table) {
    final chat = row.readTableOrNull(table);
    final item = row.readTableOrNull(roster);
    return item == null
        ? chat
        : chat?.copyWith(rosterContact: (jid: item.jid, title: item.title));
  }
}

@DriftAccessor(tables: [Chats])
class ChatsAccessor extends BaseAccessor<Chat, $ChatsTable>
    with _$ChatsAccessorMixin {
  ChatsAccessor(super.attachedDatabase);

  Set<TableInfo> get _previewTables => {
    attachedDatabase.messageCopies,
    attachedDatabase.messageParticipants,
    attachedDatabase.messageShares,
    attachedDatabase.messageAttachments,
    attachedDatabase.fileMetadata,
  };

  late final _previewRowId = CustomExpression<int>(
    '(${_latestPreviewRowSql()})',
    watchedTables: _previewTables,
  );

  String _latestPreviewRowSql() {
    final db = attachedDatabase;
    final candidate = alias(db.messages, 'm');
    final shared = GenerationContext.fromDb(db, supportsVariables: false)
      ..hasMultipleTables = true;
    db._sharedSentRowIds(chats.chatId).writeInto(shared);
    final excludedTypes = PseudoMessageType.values
        .where((type) => type.isSystemStatus || type.isHiddenInviteLifecycle)
        .map((type) => type.index)
        .join(', ');
    final snapshotSuffix = RegExp.escape(CalendarSnapshotCodec.fileExtension);
    final snapshotPath =
        '^(?:(?:[a-z][a-z0-9+.-]*:)?//[^/?#]*/|(?!([a-z][a-z0-9+.-]*:)?//))'
        '[^?#]*$snapshotSuffix(?:[?#]|\$)';
    String candidates(String scope) =>
        '''
      SELECT m.rowid AS id, ${candidate._instantMicros.content} AS time FROM messages m
      ${db._timelineCopyJoinSql}
      WHERE $scope
        AND (m.provider_spam = 0 OR chats.spam = 1)
        AND (mc.share_id IS NULL OR EXISTS (
          SELECT 1 FROM message_participants p
          WHERE p.share_id = mc.share_id AND p.contact_jid = chats.jid))
        AND (m.pseudo_message_type IS NULL OR m.pseudo_message_type NOT IN ($excludedTypes))
        AND NOT (lower(trim(coalesce(m.subject,''))) = '$multiDeviceSyncSubject'
          AND lower(trim(coalesce(m.body,''))) LIKE '$multiDeviceSyncBodyPrefix%')
        AND NOT EXISTS (SELECT 1 FROM file_metadata f WHERE f.id = trim(m.file_metadata_i_d)
          AND (lower(trim(f.mime_type)) = '${CalendarSnapshotCodec.mimeType}'
            OR lower(trim(f.filename)) LIKE '%${CalendarSnapshotCodec.fileExtension}'
            OR EXISTS (SELECT 1 FROM json_each(f.source_urls) url
              WHERE lower(trim(url.value)) REGEXP '$snapshotPath')))
    ''';
    return '''SELECT id FROM (
      ${candidates('m.chat_jid = chats.jid')}
      UNION ALL
      ${candidates('m.rowid IN (${shared.sql})')}
      ORDER BY time DESC, id DESC LIMIT 1
    )''';
  }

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
    return (table.type.equals(ChatType.chat.index) &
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
      predicate: table.archived.equals(true) & table.hidden.equals(false),
    );
    return _orderedQuery(
      predicate:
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

  Expression<bool> get _savedContact {
    final roster = attachedDatabase.roster;
    final contacts = attachedDatabase.privateContactRecords;
    final fields = attachedDatabase.privateContactDetailFields;
    return existsQuery(
          selectOnly(roster)
            ..addColumns([const Constant(1)])
            ..where(roster.addressKey.equalsExp(table.peerJid)),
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
    final attachments = attachedDatabase.messageAttachments;
    final metadata = attachedDatabase.fileMetadata;
    final linked = alias(attachments, 'preview_attachment');
    final firstLink = selectOnly(attachments)
      ..addColumns([attachments.id])
      ..where(
        attachments.chatId.equalsExp(previewMessage.chatId) &
            attachments.messageId.equalsExp(previewMessage.stanzaID),
      )
      ..orderBy([
        OrderingTerm.asc(attachments.sortOrder),
        OrderingTerm.asc(attachments.id),
      ])
      ..limit(1);
    final query =
        select(table).join([
          attachedDatabase._joinChatRoster(table),
          leftOuterJoin(
            previewMessage,
            previewMessage.rowId.equalsExp(_previewRowId),
          ),
          leftOuterJoin(
            linked,
            previewMessage.fileMetadataID.isNull() &
                linked.id.equalsExp(subqueryExpression<int>(firstLink)),
            useColumns: false,
          ),
          leftOuterJoin(
            metadata,
            metadata.id.equalsExp(previewMessage.fileMetadataID) |
                metadata.id.equalsExp(linked.fileMetadataId),
            useColumns: false,
          ),
        ])..addColumns([
          knownSender,
          savedContact,
          hasNonSpamMessages,
          linked.id,
          metadata.filename,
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
      final chat = attachedDatabase._chatWithRoster(row, table)!;
      final message = row.readTableOrNull(previewMessage);
      return chat.copyWith(
        knownSender: row.read(knownSender) == true,
        savedContact: row.read(savedContact) == true,
        hasNonSpamMessages: row.read(hasNonSpamMessages) == true,
        latestMessage: message,
        latestAttachment:
            message?.fileMetadataID != null || row.read(linked.id) != null
            ? (filename: row.read(metadata.filename))
            : null,
      );
    });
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
    final ids = Variable.withString(
      jsonEncode(jids),
    ).jsonEach(attachedDatabase);
    return _orderedQuery(
      predicate: table.chatId.isInQuery(
        selectOnly(ids)..addColumns([ids.value]),
      ),
    ).get();
  }

  Future<Chat?> selectOpen() => _orderedQuery(
    predicate: table.open.equals(true) & table.provisional.equals(false),
  ).getSingleOrNull();

  Future<Chat?> selectAccountChat({
    required String accountJid,
    required String peerJid,
    ChatType? type,
  }) => _orderedQuery(
    predicate:
        table.accountJid.equals(accountJid) &
        table.peerJid.equals(peerJid) &
        (type == null ? const Constant(true) : table.type.equals(type.index)),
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
