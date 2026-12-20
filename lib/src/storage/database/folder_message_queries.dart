// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

const _folderUnreadKeyFunction = 'axi_folder_unread_key';

String? _folderUnreadKey(sqlite.SqliteArguments args) {
  final [
    account,
    peer,
    group,
    explicit,
    hasTimestamp,
    chatId,
    stanzaId,
    originId,
    sender,
    realSender,
    deltaChat,
    deltaMessage,
    received,
    pseudoType,
    attachment,
    subject,
    bodyPrefix,
  ] = args;
  if (account is! String ||
      account.trim().isEmpty ||
      peer is! String ||
      peer.trim().isEmpty) {
    return null;
  }
  final message = Message(
    chatId: chatId as String,
    stanzaID: stanzaId as String,
    originID: originId as String?,
    senderJid: sender as String,
    senderRealJid: realSender as String?,
    deltaChatId: deltaChat as int?,
    deltaMsgId: deltaMessage as int?,
    received: received == 1,
    pseudoMessageType: pseudoType == null
        ? null
        : PseudoMessageType.values[pseudoType as int],
    fileMetadataID: attachment as String?,
    subject: subject as String?,
    body: bodyPrefix as String?,
  );
  if (explicit != 1 &&
      (hasTimestamp != 1 ||
          message.collectionReference(isGroupChat: false) == null)) {
    return null;
  }
  if (!message.countsTowardUnread(
    accountJid: account,
    peerJid: peer,
    isGroupChat: !message.isEmailBacked && group == 1,
    myOccupantJid: null,
  )) {
    return null;
  }
  final emailGroup = message.emailRfcGroupKey;
  return emailGroup == null
      ? jsonEncode(['message', message.chatId, message.stanzaID])
      : jsonEncode(['email', message.chatId, emailGroup]);
}

mixin _FolderMessageQueries on _$XmppDrift, _EmailRecipientQueries {
  JoinedSelectStatement<HasResultSet, dynamic> _folderMessageItemsQuery(
    String collectionId, {
    required bool includeInactive,
    required bool ordered,
    String? chatId,
  });

  Stream<Map<String, int>> watchFolderUnreadCounts({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) {
    final rules = _ruleHeaders(emailRecipients);
    final recipient = selectOnly(messages)
      ..join([
        crossJoin(emailRecipients, useColumns: false),
        crossJoin(rules.keys, useColumns: false),
        crossJoin(chats, useColumns: false),
      ])
      ..addColumns([
        rules.keys.ref(recipientFolderRules.collectionId),
        messages.rowId,
        const Constant(0),
        const Constant(1),
      ])
      ..where(
        messages.displayed.equals(false) &
            emailRecipients.chatId.equalsExp(messages.chatId) &
            emailRecipients.messageId.equalsExp(messages.stanzaID) &
            rules.matches &
            chats.chatId.equalsExp(messages.chatId) &
            chats.accountJid.equalsExp(
              rules.keys.ref(recipientFolderRules.accountJid),
            ),
      );
    final ruleContext = _selectSourceContext(this, recipient);
    final visibleContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    _visibleRuleMessage(
      const CustomExpression<String>('hits.folder'),
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
    ).writeInto(visibleContext);
    final group = chats.type.equals(ChatType.groupChat.index);
    final bodyPrefix = CustomExpression<String>(
      'substr(ltrim(messages.body, ${ChatsAccessor._trimCharacters}), '
      '1, ${multiDeviceSyncBodyPrefix.length})',
    );
    final count = FunctionCallExpression<String>(_folderUnreadKeyFunction, [
      chats.accountJid,
      chats.peerJid,
      group,
      const CustomExpression<bool>('hits.manual'),
      messages.timestamp.isNotNull(),
      messages.chatId,
      messages.stanzaID,
      messages.originID,
      messages.senderJid,
      messages.senderRealJid,
      messages.deltaChatId,
      messages.deltaMsgId,
      messages.received,
      messages.pseudoMessageType,
      messages.fileMetadataID,
      messages.subject,
      bodyPrefix,
    ]).count(distinct: true);
    final countContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    count.writeInto(countContext);
    final query = customSelect(
      '''
WITH membership(folder, message_row, manual, by_rule) AS (
  SELECT m.collection_id, messages.rowid, 1, 0
  FROM messages CROSS JOIN message_collection_memberships m
  WHERE messages.displayed = 0 AND m.active = 1 AND m.chat_id = messages.chat_jid
    AND m.message_reference_id IN (messages.stanza_i_d, messages.origin_i_d, messages.muc_stanza_id)
  UNION ALL
  SELECT m.collection_id, messages.rowid, 1, 0
  FROM messages CROSS JOIN message_collection_memberships m
  WHERE messages.displayed = 0 AND m.active = 1 AND m.chat_id = messages.chat_jid
    AND m.delta_account_id = messages.delta_account_id AND m.delta_msg_id = messages.delta_msg_id
  UNION ALL
  SELECT c.folder_collection_id, messages.rowid, 0, 0
  FROM (SELECT DISTINCT chat_jid FROM messages WHERE displayed = 0) unread
  CROSS JOIN chats CROSS JOIN private_contact_records c CROSS JOIN messages
  WHERE chats.jid = unread.chat_jid AND chats.type != ?
    AND c.active = 1 AND c.folder_collection_id IS NOT NULL
    AND c.address_key IN (LOWER(chats.peer_jid), LOWER(chats.email_address))
    AND messages.chat_jid = unread.chat_jid AND messages.displayed = 0
  UNION ALL
  ${ruleContext.sql}
), hits AS (
  SELECT folder, message_row, MAX(manual) AS manual, MIN(by_rule) AS rule_only
  FROM membership GROUP BY folder, message_row
)
SELECT hits.folder, ${countContext.sql} AS unread
FROM hits CROSS JOIN messages CROSS JOIN chats
JOIN message_collections ON message_collections.id = hits.folder AND message_collections.active = 1
WHERE messages.rowid = hits.message_row AND chats.jid = messages.chat_jid
  AND messages.retracted = 0 AND messages.provider_spam = 0
  AND chats.provisional = 0 AND chats.hidden = 0 AND chats.spam = 0 AND chats.archived = 0
  AND (hits.rule_only = 0 OR (${visibleContext.sql}))
GROUP BY hits.folder
''',
      variables: [
        Variable<int>(ChatType.groupChat.index),
        ...ruleContext.introducedVariables,
        ...countContext.introducedVariables,
        ...visibleContext.introducedVariables,
      ],
      readsFrom: _recipientReadTables,
    );
    return _watchRecipientReadModel(() async {
      final rows = await query.get();
      return Map<String, int>.unmodifiable({
        for (final row in rows)
          if (row.read<int>('unread') > 0)
            row.read<String>('folder'): row.read<int>('unread'),
      });
    }).distinct(mapEquals);
  }

  Expression<bool> _visibleRuleMessage(
    Expression<String> collectionId, {
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<MessageTransport, Set<String>> ownedSenderAddresses,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) =>
      _isReceivedEmail &
      _hasExplicitFolderMembership(collectionId).not() &
      _recipientMessageVisible(
        unknownSenderPolicy: unknownSenderPolicy,
        ownedSenderAddresses: ownedSenderAddresses,
        requestPlacements: requestPlacements,
      );

  JoinedSelectStatement<HasResultSet, dynamic> _matchedRuleMessages({
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<MessageTransport, Set<String>> ownedSenderAddresses,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
    required String collectionId,
    String? chatId,
  }) {
    final rules = _ruleHeaders(emailRecipients, collectionId: collectionId);
    final folder = rules.keys.ref(recipientFolderRules.collectionId);
    final account = rules.keys.ref(recipientFolderRules.accountJid);
    final matches = selectOnly(rules.keys, distinct: true)
      ..join([crossJoin(emailRecipients, useColumns: false)])
      ..addColumns([
        folder,
        account,
        emailRecipients.chatId,
        emailRecipients.messageId,
      ])
      ..where(rules.matches);
    if (chatId != null) matches.where(emailRecipients.chatId.equals(chatId));
    final matched = Subquery(matches, 'matched_headers');
    final id = matched.ref(folder);
    return selectOnly(matched)
      ..join([
        crossJoin(messages, useColumns: true),
        crossJoin(chats, useColumns: false),
      ])
      ..where(
        messages.chatId.equalsExp(matched.ref(emailRecipients.chatId)) &
            messages.stanzaID.equalsExp(
              matched.ref(emailRecipients.messageId),
            ) &
            chats.chatId.equalsExp(messages.chatId) &
            chats.accountJid.equalsExp(matched.ref(account)) &
            _visibleRuleMessage(
              id,
              unknownSenderPolicy: unknownSenderPolicy,
              ownedSenderAddresses: ownedSenderAddresses,
              requestPlacements: requestPlacements,
            ),
      );
  }

  Future<List<FolderMessageItem>> _folderMessageItemsSnapshot(
    String collectionId, {
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    String? chatId,
    String query = '',
    bool ascending = false,
    int? limit,
  }) => transaction(() async {
    if (limit != null && limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Must be positive.');
    }
    final explicit = _folderMessageItemsQuery(
      collectionId,
      chatId: chatId,
      includeInactive: false,
      ordered: false,
    );
    final collectionActive = existsQuery(
      select(messageCollections)..where(
        (entry) => entry.id.equals(collectionId) & entry.active.equals(true),
      ),
    );
    final recipient = _matchedRuleMessages(
      collectionId: collectionId,
      chatId: chatId,
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
    )..where(collectionActive);
    final contact = select(chats).join([crossJoin(messages)])
      ..where(
        collectionActive &
            chats.provisional.equals(false) &
            chats.type.equals(ChatType.groupChat.index).not() &
            _contactRuleMembership(Variable(collectionId)) &
            messages.chatId.equalsExp(chats.chatId) &
            messages.retracted.equals(false),
      );
    if (chatId != null && chatId.trim().isNotEmpty) {
      contact.where(chats.chatId.equals(chatId.trim()));
    }
    final explicitContext = _selectSourceContext(this, explicit);
    final recipientContext = _selectSourceContext(this, recipient);
    final contactContext = _selectSourceContext(this, contact);
    final candidates = await _canonicalMessageCandidates(
      '''
SELECT 0 AS source,
  "message_collection_memberships.collection_id" AS collection_id,
  "message_collection_memberships.chat_id" AS chat_id,
  "message_collection_memberships.message_reference_id" AS reference_id,
  "message_collection_memberships.message_stanza_id" AS stanza_id,
  "message_collection_memberships.message_origin_id" AS origin_id,
  "message_collection_memberships.message_muc_stanza_id" AS muc_stanza_id,
  "message_collection_memberships.delta_account_id" AS delta_account_id,
  "message_collection_memberships.delta_msg_id" AS delta_msg_id,
  "message_collection_memberships.added_at" AS added_at,
  "messages.stanza_i_d" AS message_stanza_id,
  "messages.origin_i_d" AS raw_origin, "messages.sender_jid" AS raw_sender
FROM (${explicitContext.sql})
UNION ALL
SELECT 1, ?, "messages.chat_jid", NULL, NULL, NULL, NULL, NULL, NULL,
  "messages.timestamp", "messages.stanza_i_d", "messages.origin_i_d", "messages.sender_jid"
FROM (${recipientContext.sql})
UNION ALL
SELECT 2, ?, "messages.chat_jid", NULL, NULL, NULL, NULL, NULL, NULL,
  "messages.timestamp", "messages.stanza_i_d", "messages.origin_i_d", "messages.sender_jid"
FROM (${contactContext.sql})
''',
      variables: [
        ...explicitContext.introducedVariables,
        Variable<String>(collectionId),
        ...recipientContext.introducedVariables,
        Variable<String>(collectionId),
        ...contactContext.introducedVariables,
      ],
      timestampColumn: 'added_at',
    );
    final order = ascending ? 'ASC' : 'DESC';
    final search = query.trim().toLowerCase();
    final messageColumns = messages.$columns.map(
      (column) => 'messages."${column.$name}" AS "messages.${column.$name}"',
    );
    final chatColumns = chats.$columns.map(
      (column) => 'chats."${column.$name}" AS "chats.${column.$name}"',
    );
    final grouping = _messageGroupingSql(
      messages,
      (column) => 'messages."${column.$name}"',
    );
    final completeness = _messageContentRankSql(
      messages,
      (column) => 'messages."${column.$name}"',
    );
    final rosterJoin = _rosterChatJoinContext;
    final selectable = customSelect(
      '''
WITH candidates AS (
  ${_messageCandidatesSql(['source', 'collection_id', 'chat_id', 'reference_id', 'stanza_id', 'origin_id', 'muc_stanza_id', 'delta_account_id', 'delta_msg_id', 'added_at', 'timestamp_us', 'message_stanza_id', 'canonical_origin_id', 'canonical_sender_key'])}
), identified AS (
  SELECT candidates.source, candidates.collection_id, candidates.chat_id,
    CASE WHEN candidates.source = 0 THEN candidates.reference_id
      WHEN messages.delta_chat_id IS NOT NULL OR messages.delta_msg_id IS NOT NULL
        THEN canonical_origin_id ELSE TRIM(messages.stanza_i_d) END AS reference_id,
    candidates.stanza_id, candidates.origin_id, candidates.muc_stanza_id,
    candidates.delta_account_id, candidates.delta_msg_id, candidates.added_at,
    candidates.timestamp_us,
    candidates.message_stanza_id,
    CASE WHEN messages.stanza_i_d IS NULL THEN 'reference'
      ELSE ${grouping.kind} END AS group_kind,
    ${grouping.sender} AS group_sender,
    CASE WHEN messages.stanza_i_d IS NULL THEN candidates.reference_id
      ELSE ${grouping.reference} END AS group_reference,
    $completeness AS completeness,
    messages.stanza_i_d AS message_id
  FROM candidates
  LEFT JOIN messages ON messages.stanza_i_d = candidates.message_stanza_id
    AND messages.chat_jid = candidates.chat_id
  WHERE candidates.source = 0 OR (
    candidates.added_at IS NOT NULL AND (
      ((messages.delta_chat_id IS NOT NULL OR messages.delta_msg_id IS NOT NULL)
        AND canonical_origin_id IS NOT NULL)
      OR (messages.delta_chat_id IS NULL AND messages.delta_msg_id IS NULL
        AND LENGTH(TRIM(messages.stanza_i_d)) > 0)
    )
  )
), source_ranked AS (
  SELECT identified.*, ROW_NUMBER() OVER (
    PARTITION BY source, collection_id, chat_id,
      CASE WHEN source = 1 THEN 'recipient' ELSE group_kind END,
      CASE WHEN source = 1 THEN '' ELSE group_sender END,
      CASE WHEN source = 1 THEN reference_id ELSE group_reference END
    ORDER BY completeness DESC,
      CASE WHEN source != 1 THEN timestamp_us END DESC,
      CASE WHEN source = 0 THEN reference_id END DESC,
      CASE WHEN source = 2 THEN message_id END DESC,
      message_stanza_id ASC
  ) AS source_rank FROM identified
), ranked AS (
  SELECT source_ranked.*, ROW_NUMBER() OVER (
    PARTITION BY collection_id, chat_id, group_kind, group_sender, group_reference
    ORDER BY source ASC
  ) AS folder_rank FROM source_ranked WHERE source_rank = 1
)
SELECT ranked.*,
  ${messageColumns.join(', ')},
  ${chatColumns.join(', ')}, roster.jid AS roster_jid, roster.title AS roster_title
FROM ranked
LEFT JOIN messages ON messages.stanza_i_d = ranked.message_stanza_id
  AND messages.chat_jid = ranked.chat_id
LEFT JOIN chats ON chats.jid = ranked.chat_id
LEFT JOIN roster ON ${rosterJoin.sql}
WHERE folder_rank = 1
  ${search.isEmpty ? '' : '''AND (
    moor_contains(messages.subject, ?) OR moor_contains(messages.body, ?)
    OR moor_contains(chats.title, ?) OR moor_contains(roster.title, ?) OR moor_contains(chats.contact_display_name, ?) OR moor_contains(ranked.chat_id, ?)
    OR moor_contains(ranked.reference_id, ?)
  )'''}
ORDER BY timestamp_us $order, reference_id $order, chat_id $order, message_stanza_id $order
${limit == null ? '' : 'LIMIT ?'}
''',
      variables: [
        Variable<String>(candidates),
        ...rosterJoin.introducedVariables,
        if (search.isNotEmpty)
          for (var index = 0; index < 7; index++) Variable<String>(search),
        if (limit != null) Variable<int>(limit),
      ],
      readsFrom: _recipientReadTables,
    );
    final rows = await selectable.get();
    final contactIds = {
      for (final row in rows)
        if (row.read<int>('source') == 2) row.read<String>('chat_id'),
    };
    final contactChats = {
      for (final chat in await chatsAccessor.selectForJids(contactIds.toList()))
        chat.chatId: chat,
    };
    FolderMessageItem itemFromRow(QueryRow row) {
      final source = row.read<int>('source');
      final message = row.readNullable<String>('message_stanza_id') == null
          ? null
          : messages.map(row.data, tablePrefix: 'messages');
      final chat = source == 2
          ? contactChats[row.read<String>('chat_id')]
          : _mapChatWithRoster(row);
      if (source == 0) {
        return FolderMessageItem(
          collectionId: row.read<String>('collection_id'),
          chatId: row.read<String>('chat_id'),
          messageReferenceId: row.read<String>('reference_id'),
          messageStanzaId: row.readNullable<String>('stanza_id'),
          messageOriginId: row.readNullable<String>('origin_id'),
          messageMucStanzaId: row.readNullable<String>('muc_stanza_id'),
          deltaAccountId: row.readNullable<int>('delta_account_id'),
          deltaMsgId: row.readNullable<int>('delta_msg_id'),
          addedAt: row.read<DateTime>('added_at'),
          active: true,
          message: message,
          chat: chat,
        );
      }
      if (message == null || chat == null) {
        throw StateError('Derived folder entry has no owning message or chat.');
      }
      final reference = message.collectionReference(isGroupChat: false);
      if (reference == null) {
        throw StateError('Derived folder entry has no protocol reference.');
      }
      return FolderMessageItem(
        collectionId: row.read<String>('collection_id'),
        chatId: chat.chatId,
        messageReferenceId: reference.value,
        messageStanzaId: source == 2 && !message.isEmailBacked
            ? message.trimmedStanzaId
            : null,
        messageOriginId: source == 1 || message.isEmailBacked
            ? reference.value
            : message.trimmedOriginId,
        messageMucStanzaId: source == 2 ? message.trimmedMucStanzaId : null,
        deltaAccountId: source == 1 || message.deltaMsgId != null
            ? message.deltaAccountId
            : null,
        deltaMsgId: message.deltaMsgId,
        addedAt: row.read<DateTime>('added_at').toUtc(),
        active: true,
        message: message,
        chat: chat,
        isContactRuleDerived: source == 2,
      );
    }

    return rows.map(itemFromRow).toList(growable: false);
  });
}
