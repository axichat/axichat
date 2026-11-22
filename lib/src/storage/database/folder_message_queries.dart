// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

mixin _FolderMessageQueries on _$XmppDrift, _EmailRecipientQueries {
  JoinedSelectStatement<HasResultSet, dynamic> _folderMessageItemsQuery(
    String collectionId, {
    String? chatId,
    required bool includeInactive,
    required bool ordered,
  });

  Future<List<FolderMessageItem>> _folderMessageItemsSnapshot(
    String collectionId, {
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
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
    final recipient =
        _recipientMessages(
          chatId: chatId,
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
        )..where(
          _recipientRuleMembership(Variable(collectionId)) & collectionActive,
        );
    final contact =
        select(messages).join([
          innerJoin(chats, chats.chatId.equalsExp(messages.chatId)),
        ])..where(
          collectionActive &
              chats.provisional.equals(false) &
              chats.type.equals(ChatType.groupChat.index).not() &
              messages.retracted.equals(false) &
              existsQuery(
                select(privateContactRecords)..where(
                  (entry) =>
                      entry.active.equals(true) &
                      entry.folderCollectionId.equals(collectionId) &
                      (entry.addressKey.equalsExp(chats.peerJid.lower()) |
                          entry.addressKey.equalsExp(
                            chats.emailAddress.lower(),
                          )),
                ),
              ),
        );
    if (chatId != null && chatId.trim().isNotEmpty) {
      contact.where(messages.chatId.equals(chatId.trim()));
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
    final knownSenderContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    chatsAccessor._knownSender.writeInto(knownSenderContext);
    final savedContactContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    chatsAccessor._savedContact.writeInto(savedContactContext);
    final nonSpamContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    chatsAccessor._hasNonSpamMessages.writeInto(nonSpamContext);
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
  ${chatColumns.join(', ')},
  CASE WHEN ranked.source = 2 THEN (${knownSenderContext.sql}) END AS contact_known_sender,
  CASE WHEN ranked.source = 2 THEN (${savedContactContext.sql}) END AS contact_saved,
  CASE WHEN ranked.source = 2 THEN (${nonSpamContext.sql}) END AS contact_has_non_spam,
  folder_preview.error AS preview_error, folder_preview.retracted AS preview_retracted,
  folder_preview.timestamp AS preview_timestamp, ${ChatsAccessor._hasPreviewMediaSql('folder_preview')} AS preview_has_media,
  folder_preview.subject AS preview_subject, folder_preview.body AS preview_body,
  json_extract(folder_preview.pseudo_message_data, '\$.emailTextSource') AS preview_text_source,
  folder_preview.delta_msg_id AS preview_delta_msg_id,
  folder_preview.delta_chat_id AS preview_delta_chat_id
FROM ranked
LEFT JOIN messages ON messages.stanza_i_d = ranked.message_stanza_id
  AND messages.chat_jid = ranked.chat_id
LEFT JOIN chats ON chats.jid = ranked.chat_id
LEFT JOIN messages folder_preview ON ranked.source = 2 AND folder_preview.rowid = (
  ${chatsAccessor._previewRowIdSql}
)
WHERE folder_rank = 1
  ${search.isEmpty ? '' : '''AND (
    moor_contains(messages.subject, ?) OR moor_contains(messages.body, ?)
    OR moor_contains(chats.title, ?) OR moor_contains(ranked.chat_id, ?)
    OR moor_contains(ranked.reference_id, ?)
  )'''}
ORDER BY timestamp_us $order, reference_id $order, chat_id $order, message_stanza_id $order
${limit == null ? '' : 'LIMIT ?'}
''',
      variables: [
        Variable<String>(candidates),
        ...knownSenderContext.introducedVariables,
        ...savedContactContext.introducedVariables,
        ...nonSpamContext.introducedVariables,
        if (search.isNotEmpty)
          for (var index = 0; index < 5; index++) Variable<String>(search),
        if (limit != null) Variable<int>(limit),
      ],
      readsFrom: {..._recipientReadTables, ...chatsAccessor._previewTables},
    );
    return selectable.map((row) {
      final source = row.read<int>('source');
      final message = row.readNullable<String>('message_stanza_id') == null
          ? null
          : messages.map(row.data, tablePrefix: 'messages');
      final chat = row.readNullable<String>('chats.jid') == null
          ? null
          : chats.map(row.data, tablePrefix: 'chats');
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
        chat: source == 2
            ? chatsAccessor._withReadModel(
                chat: chat,
                knownSender:
                    row.readNullable<bool>('contact_known_sender') == true,
                savedContact: row.readNullable<bool>('contact_saved') == true,
                hasNonSpamMessages:
                    row.readNullable<bool>('contact_has_non_spam') == true,
                errorIndex: row.readNullable<int>('preview_error'),
                retracted: row.readNullable<bool>('preview_retracted') == true,
                previewTimestamp: row.readNullable<DateTime>(
                  'preview_timestamp',
                ),
                hasPreviewMedia:
                    row.readNullable<bool>('preview_has_media') == true,
                subject: row.readNullable<String>('preview_subject'),
                body: row.readNullable<String>('preview_body'),
                source: EmailTextSource.fromStoredName(
                  row.readNullable<String>('preview_text_source'),
                ),
                previewDeltaMsgId: row.readNullable<int>(
                  'preview_delta_msg_id',
                ),
                previewDeltaChatId: row.readNullable<int>(
                  'preview_delta_chat_id',
                ),
              )
            : chat,
        isContactRuleDerived: source == 2,
      );
    }).get();
  });
}
