// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

final class _RecipientSuggestionWatch {
  _RecipientSuggestionWatch(
    Stream<Set<TableUpdate>> updates,
    Future<List<EmailRecipientSuggestion>> Function() read,
  ) {
    var revision = 0;
    _subscription = updates
        .where(_affectsRecipientData)
        .map((_) {
          _latest = null;
          return ++revision;
        })
        .startWith(revision)
        .asyncMapSample((version) async {
          final result = await Result.capture(read());
          if (version != revision) return;
          _latest = result;
          for (final output in _listeners) {
            result.addTo(output);
          }
        })
        .listen(
          null,
          onDone: () {
            for (final output in _listeners) {
              output.close();
            }
          },
        );
  }

  final _listeners = <MultiStreamController<List<EmailRecipientSuggestion>>>{};
  Result<List<EmailRecipientSuggestion>>? _latest;
  late final StreamSubscription<void> _subscription;

  void attach(
    MultiStreamController<List<EmailRecipientSuggestion>> listener,
    void Function() onEmpty,
  ) {
    _listeners.add(listener);
    _latest?.addTo(listener);
    listener.onCancel = () async {
      _listeners.remove(listener);
      if (_listeners.isEmpty) {
        onEmpty();
        await _subscription.cancel();
      }
    };
  }
}

bool _affectsRecipientData(Set<TableUpdate> changes) =>
    changes.any((change) => change is! _RosterPresenceUpdate);

mixin _EmailRecipientQueries on _$XmppDrift, _RosterChatProjection {
  @override
  ChatsAccessor get chatsAccessor;

  Future<Chat?> getChat(String chatId);
  Future<Message?> getMessageByStanzaID(
    String stanzaID, {
    required String chatId,
  });
  Future<MessageCollectionEntry?> getMessageCollection(String collectionId);
  Expression<bool> get _isReceivedEmail =>
      messages.senderJid.lower().equalsExp(chats.accountJid.lower()).not();

  ({Subquery<TypedResult> keys, Expression<bool> matches}) _ruleHeaders(
    $EmailRecipientsTable header, {
    String? collectionId,
  }) {
    final address = recipientFolderRuleAddresses;
    final rule = recipientFolderRules;
    final other = alias(address, 'other_condition');
    Expression<bool> hasCondition(bool sender) => existsQuery(
      select(other)..where(
        (entry) =>
            entry.ruleId.equalsExp(rule.ruleId) &
            entry.fromSender.equals(sender),
      ),
    );
    final pairedRule = rule.ruleId.iif(
      address.fromSender & hasCondition(false),
      const Constant<String>(null),
    );
    final eligible = selectOnly(rule, distinct: true)
      ..join([crossJoin(address, useColumns: false)])
      ..addColumns([
        rule.collectionId,
        rule.accountJid,
        address.address,
        address.fromSender,
        pairedRule,
      ])
      ..where(
        rule.enabled.equals(true) &
            rule.deleted.equals(false) &
            address.ruleId.equalsExp(rule.ruleId) &
            (address.fromSender | hasCondition(true).not()),
      );
    if (collectionId != null) {
      eligible.where(rule.collectionId.equals(collectionId));
    }
    final keys = Subquery(eligible, 'rule_headers');
    final recipient = alias(emailRecipients, 'rule_recipient');
    final matchesRecipient = existsQuery(
      select(recipient)..where(
        (entry) =>
            entry.chatId.equalsExp(header.chatId) &
            entry.messageId.equalsExp(header.messageId) &
            entry.kind.equalsValue(EmailRecipientKind.from).not() &
            existsQuery(
              select(other)..where(
                (condition) =>
                    condition.ruleId.equalsExp(keys.ref(pairedRule)) &
                    condition.fromSender.equals(false) &
                    condition.address.equalsExp(entry.address),
              ),
            ),
      ),
    );
    return (
      keys: keys,
      matches:
          keys.ref(address.address).equalsExp(header.address) &
          keys
              .ref(address.fromSender)
              .equalsExp(header.kind.equalsValue(EmailRecipientKind.from)) &
          (keys.ref(pairedRule).isNull() | matchesRecipient),
    );
  }

  Expression<bool> _recipientRuleMembership(
    Expression<String> collectionId, {
    $EmailRecipientsTable? header,
  }) {
    final rules = _ruleHeaders(header ?? emailRecipients);
    return _isReceivedEmail &
        existsQuery(
          selectOnly(rules.keys)
            ..addColumns([const Constant(1)])
            ..where(
              rules.keys
                      .ref(recipientFolderRules.collectionId)
                      .equalsExp(collectionId) &
                  rules.keys
                      .ref(recipientFolderRules.accountJid)
                      .equalsExp(chats.accountJid) &
                  rules.matches,
            ),
        ) &
        _hasExplicitFolderMembership(collectionId).not();
  }

  Expression<bool> _hasExplicitFolderMembership(
    Expression<String> collectionId, {
    bool activeOnly = false,
  }) {
    final entries = messageCollectionMemberships;
    final scope =
        entries.collectionId.equalsExp(collectionId) &
        entries.chatId.equalsExp(messages.chatId) &
        (activeOnly ? entries.active.equals(true) : const Constant(true));
    Expression<bool> matches(Expression<bool> reference) =>
        existsQuery(select(entries)..where((_) => scope & reference));
    return matches(entries.messageReferenceId.equalsExp(messages.stanzaID)) |
        matches(entries.messageReferenceId.equalsExp(messages.originID)) |
        matches(entries.messageReferenceId.equalsExp(messages.mucStanzaId)) |
        matches(
          entries.deltaAccountId.equalsExp(messages.deltaAccountId) &
              entries.deltaMsgId.equalsExp(messages.deltaMsgId),
        );
  }

  Expression<bool> _contactRuleMembership(Expression<String> collectionId) =>
      existsQuery(
        select(privateContactRecords)..where(
          (entry) =>
              entry.active.equals(true) &
              entry.folderCollectionId.equalsExp(collectionId) &
              (entry.addressKey.equalsExp(chats.peerJid.lower()) |
                  entry.addressKey.equalsExp(chats.emailAddress.lower())),
        ),
      );

  Expression<bool> _matchesRecipientHeader(Expression<String> collectionId) {
    final header = alias(emailRecipients, 'folder_header');
    return existsQuery(
      select(header)..where(
        (entry) =>
            entry.chatId.equalsExp(messages.chatId) &
            entry.messageId.equalsExp(messages.stanzaID) &
            _recipientRuleMembership(collectionId, header: entry),
      ),
    );
  }

  Expression<bool> _recipientFolderScope(Expression<String> collectionId) =>
      existsQuery(
        select(messageCollections)..where(
          (entry) =>
              entry.id.equalsExp(collectionId) & entry.active.equals(true),
        ),
      ) &
      (_hasExplicitFolderMembership(collectionId, activeOnly: true) |
          _matchesRecipientHeader(collectionId) |
          _contactRuleMembership(collectionId));

  static String _recipientAddress(String value) {
    final address = validatedEmailAddress(value)?.toLowerCase();
    if (address == null) {
      throw const FormatException('Invalid mail address.');
    }
    return address;
  }

  Expression<bool> _recipientSearchAccount(String value) {
    final account = validatedEmailAddress(value)?.toLowerCase();
    return account == null
        ? const Constant(false)
        : chats.accountJid.equals(account);
  }

  static bool _visibleRecipientMail(Chat chat, Message message) =>
      !chat.hidden &&
      !chat.spam &&
      !chat.isMessageRequest &&
      !message.retracted &&
      !message.providerSpam &&
      message.warning != MessageWarning.emailSpamQuarantined;

  Set<TableInfo<Table, Object?>> get _recipientReadTables => {
    messages,
    chats,
    emailRecipients,
    recipientFolderRules,
    recipientFolderRuleAddresses,
    messageCollectionMemberships,
    messageCollections,
    privateContactRecords,
    privateContactDetailFields,
    roster,
    linkedXmppRosterEntries,
    emailBlocklist,
  };

  Stream<T> _watchRecipientReadModel<T>(
    Future<T> Function() read, {
    Iterable<ResultSetImplementation<Object?, Object?>>? tables,
    Set<TableInfo<Table, Object?>> alsoWatch = const {},
  }) {
    final updates = tableUpdates(
      TableUpdateQuery.onAllTables({
        ...(tables ?? _recipientReadTables),
        ...alsoWatch,
      }),
    );
    return Stream.multi((listener) {
      final subscription = updates
          .where(_affectsRecipientData)
          .startWith(const <TableUpdate>{})
          .asyncMapSample((_) => read())
          .listen(
            listener.addSync,
            onError: listener.addErrorSync,
            onDone: listener.closeSync,
          );
      listener
        ..onCancel = subscription.cancel
        ..onPause = subscription.pause
        ..onResume = subscription.resume;
    }, isBroadcast: true);
  }

  Stream<List<TypedResult>> _watchRecipientSelection(
    JoinedSelectStatement<HasResultSet, dynamic> selection,
  ) => _watchRecipientReadModel(
    selection.get,
    tables: selection.constructQuery().watchedTables,
  );

  Future<String> _canonicalMessageCandidates(
    String sql, {
    required List<Variable> variables,
    String? timestampColumn,
  }) async {
    final rows = await customSelect(
      sql,
      variables: variables,
      readsFrom: _recipientReadTables,
    ).get();
    final origins = <String, String?>{};
    final senders = <String, String?>{};
    final candidates = <Map<String, Object?>>[];
    for (final row in rows) {
      final candidate = Map<String, Object?>.of(row.data);
      final origin = candidate.remove('raw_origin') as String?;
      final sender = candidate.remove('raw_sender') as String?;
      candidate['canonical_origin_id'] = origin == null
          ? null
          : origins.putIfAbsent(origin, () => genuineEmailMessageId(origin));
      candidate['canonical_sender_key'] = sender == null
          ? null
          : senders.putIfAbsent(sender, () => normalizedAddressValue(sender));
      if (timestampColumn != null) {
        candidate['timestamp_us'] = row
            .readNullable<DateTime>(timestampColumn)
            ?.microsecondsSinceEpoch;
      }
      candidates.add(candidate);
    }
    return jsonEncode(candidates);
  }

  Future<List<({Chat chat, Message message})>>
  getEmailMessagesMissingRecipients({
    required String accountJid,
    required int deltaAccountId,
    int? afterMessageId,
    int limit = 32,
  }) {
    final account = _recipientAddress(accountJid);
    final displayMetadata = FunctionCallExpression<String>('json_extract', [
      messages.pseudoMessageData,
      const Constant(r'$.emailDisplayMetadata'),
    ]);
    final query =
        select(messages).join([
          innerJoin(chats, chats.chatId.equalsExp(messages.chatId)),
        ])..where(
          chats.accountJid.equals(account) &
              messages.deltaAccountId.equals(deltaAccountId) &
              messages.deltaMsgId.isBiggerThanValue(0) &
              messages.retracted.equals(false) &
              (displayMetadata.isNull() |
                  notExistsQuery(
                    select(emailRecipients)..where(
                      (row) =>
                          row.chatId.equalsExp(messages.chatId) &
                          row.messageId.equalsExp(messages.stanzaID) &
                          row.kind.equalsValue(EmailRecipientKind.from),
                    ),
                  )),
        );
    if (afterMessageId != null) {
      query.where(messages.deltaMsgId.isBiggerThanValue(afterMessageId));
    }
    return (query
          ..orderBy([OrderingTerm.asc(messages.deltaMsgId)])
          ..limit(limit))
        .map(
          (row) =>
              (chat: row.readTable(chats), message: row.readTable(messages)),
        )
        .get();
  }

  Future<void> storeEmailRecipients({
    required String accountJid,
    required String chatId,
    required String messageId,
    required List<String> to,
    required List<String> cc,
    List<String>? from,
    ({String? fromName, List<String> subaddresses})? displayMetadata,
  }) async {
    final account = _recipientAddress(accountJid);
    final chat = await getChat(chatId);
    final message = await getMessageByStanzaID(messageId, chatId: chatId);
    if (chat == null ||
        message == null ||
        chat.accountJid != account ||
        !message.isEmailBacked) {
      throw const FormatException('Recipient metadata has no matching owner.');
    }
    final recipients = <EmailRecipientEntry>[
      for (final (kind, addresses) in [
        (EmailRecipientKind.to, to.map(_recipientAddress)),
        (EmailRecipientKind.cc, cc.map(_recipientAddress)),
        if (from != null)
          (
            EmailRecipientKind.from,
            from
                .map((author) => validatedEmailAddress(author)?.toLowerCase())
                .whereType<String>(),
          ),
      ])
        for (final address in addresses.toSet())
          EmailRecipientEntry(
            chatId: chatId,
            messageId: messageId,
            address: address,
            kind: kind,
          ),
    ];
    await transaction(() async {
      if (message.deltaAccountId case final int nativeAccountId
          when displayMetadata != null) {
        await customUpdate(
          r"""
UPDATE messages
SET pseudo_message_data = json_set(
    COALESCE(pseudo_message_data, '{}'), '$.emailDisplayMetadata', json(?)
)
WHERE chat_jid = ? AND stanza_i_d = ? AND delta_account_id = ?
""",
          variables: [
            Variable<String>(
              jsonEncode({
                'fromName': ?displayMetadata.fromName,
                'subaddresses': displayMetadata.subaddresses,
              }),
            ),
            Variable<String>(chatId),
            Variable<String>(messageId),
            Variable<int>(nativeAccountId),
          ],
          updates: {messages},
        );
      }
      final previous = delete(emailRecipients)
        ..where(
          (row) => row.chatId.equals(chatId) & row.messageId.equals(messageId),
        );
      if (from == null) {
        previous.where(
          (row) => row.kind.equalsValue(EmailRecipientKind.from).not(),
        );
      }
      await previous.go();
      for (final entry in recipients) {
        await into(emailRecipients).insertOnConflictUpdate(entry);
      }
    });
  }

  Stream<List<EmailRecipientEntry>> watchEmailRecipients({
    required String chatId,
    required String messageId,
  }) =>
      (select(emailRecipients)..where(
            (row) =>
                row.chatId.equals(chatId) &
                row.messageId.equals(messageId) &
                row.kind.equalsValue(EmailRecipientKind.from).not(),
          ))
          .watch();

  Expression<bool> _recipientMessageVisible({
    required UnknownSenderPolicy unknownSenderPolicy,
    required Map<MessageTransport, Set<String>> ownedSenderAddresses,
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) =>
      chatsAccessor
          ._requestExpression(
            unknownSenderPolicy: unknownSenderPolicy,
            ownedSenderAddresses: ownedSenderAddresses,
            requestPlacements: requestPlacements,
          )
          .not() &
      notExistsQuery(
        select(emailBlocklist)..where(
          (entry) =>
              entry.ruleId.equalsExp(messages.senderJid.lower()) |
              entry.ruleId.equalsExp(
                const Constant(EmailBlockRule.mailboxPrefix) +
                    chats.accountJid.lower() +
                    const Constant(' ') +
                    messages.senderJid.lower(),
              ),
        ),
      ) &
      messages.retracted.equals(false) &
      messages.providerSpam.equals(false) &
      messages.warning.equalsValue(MessageWarning.emailSpamQuarantined).not() &
      chats.spam.equals(false) &
      chats.hidden.equals(false);

  JoinedSelectStatement<HasResultSet, dynamic> _recipientMessages({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? accountJid,
    String? chatId,
    String? address,
    String query = '',
    bool bySender = false,
    bool includeFrom = false,
    EmailRecipientFilter? sender,
    List<Join<HasResultSet, Object?>> additionalJoins = const [],
    bool includeMessageData = true,
  }) {
    final joins = [
      if (!bySender)
        innerJoin(
          messages,
          emailRecipients.chatId.equalsExp(messages.chatId) &
              emailRecipients.messageId.equalsExp(messages.stanzaID),
          useColumns: includeMessageData,
        ),
      innerJoin(
        chats,
        chats.chatId.equalsExp(messages.chatId),
        useColumns: includeMessageData,
      ),
      if (includeMessageData) _joinChatRoster(chats),
      ...additionalJoins,
    ];
    final result = bySender
        ? (includeMessageData
              ? select(messages).join(joins)
              : selectOnly(messages).join(joins))
        : (includeMessageData
              ? select(emailRecipients).join(joins)
              : selectOnly(emailRecipients).join(joins));
    if (bySender) {
      result.where(
        chats.accountJid.isNotNull() &
            (messages.deltaChatId.isNotNull() |
                messages.deltaMsgId.isNotNull()),
      );
    }
    if (!bySender && !includeFrom) {
      result.where(
        emailRecipients.kind.equalsValue(EmailRecipientKind.from).not(),
      );
    }
    if (sender != null) {
      result.where(
        messages.senderJid.lower().equals(_recipientAddress(sender.address)),
      );
      if (sender.accountJid case final String senderAccount) {
        result.where(_recipientSearchAccount(senderAccount));
      }
    }
    result.where(
      _recipientMessageVisible(
        unknownSenderPolicy: unknownSenderPolicy,
        ownedSenderAddresses: ownedSenderAddresses,
        requestPlacements: requestPlacements,
      ),
    );
    if (accountJid != null) {
      result.where(_recipientSearchAccount(accountJid));
    }
    if (chatId != null) result.where(messages.chatId.equals(chatId));
    if (address != null) {
      result.where(emailRecipients.address.equals(_recipientAddress(address)));
    }
    if (query.trim().isNotEmpty) {
      final text = query.trim().toLowerCase();
      result.where(
        messages.body.lower().contains(text) |
            messages.subject.lower().contains(text),
      );
    }
    return result;
  }

  final _suggestionWatches = <String, _RecipientSuggestionWatch>{};

  Stream<List<EmailRecipientSuggestion>> watchEmailRecipientSuggestions({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
    String? accountJid,
    bool bySender = false,
  }) {
    final addressColumn = bySender
        ? messages.senderJid.lower()
        : emailRecipients.address;
    final selection =
        _recipientMessages(
            accountJid: accountJid,
            bySender: bySender,
            unknownSenderPolicy: unknownSenderPolicy,
            ownedSenderAddresses: ownedSenderAddresses,
            requestPlacements: requestPlacements,
            includeMessageData: false,
          )
          ..where(chats.accountJid.isNotNull())
          ..addColumns([chats.accountJid, addressColumn])
          ..groupBy([chats.accountJid, addressColumn])
          ..orderBy([
            OrderingTerm.asc(addressColumn),
            OrderingTerm.asc(chats.accountJid),
          ]);
    final query = selection.constructQuery();
    final key = jsonEncode([query.sql, query.boundVariables]);
    return Stream.multi((listener) {
      final watch = _suggestionWatches.putIfAbsent(
        key,
        () => _RecipientSuggestionWatch(
          connection.streamQueries.updatesForSync(
            TableUpdateQuery.onAllTables(query.watchedTables),
          ),
          () async => List<EmailRecipientSuggestion>.unmodifiable([
            for (final row in await selection.get())
              if (validatedEmailAddress(row.read(addressColumn))
                  case final address?)
                EmailRecipientSuggestion(
                  accountJid: row.read(chats.accountJid)!,
                  address: address,
                ),
          ]),
        ),
      );
      watch.attach(listener, () => _suggestionWatches.remove(key));
    }, isBroadcast: true);
  }

  Stream<List<EmailRecipientSearchResult>> watchEmailRecipientSearch({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? address,
    EmailRecipientFilter? sender,
    String? accountJid,
    String? chatId,
    String? collectionId,
    String query = '',
    bool ascending = false,
    int? limit,
  }) {
    if (address == null && sender == null) {
      throw ArgumentError('Select a sender or recipient.');
    }
    final selection = _recipientMessages(
      sender: sender,
      bySender: address == null,
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
      accountJid: accountJid,
      chatId: chatId,
      address: address,
      query: query,
    );
    if (collectionId != null) {
      selection.where(_recipientFolderScope(Variable(collectionId)));
    }
    if (limit != null) {
      return _pagedRecipientSearch(
        selection,
        address: address,
        ascending: ascending,
        limit: limit,
      );
    }
    selection.orderBy([
      OrderingTerm(
        expression: messages._instantMicros,
        mode: ascending ? OrderingMode.asc : OrderingMode.desc,
      ),
      OrderingTerm(expression: messages.stanzaID),
    ]);
    return _watchRecipientSelection(selection).map((rows) {
      final results = <(String, String, String), EmailRecipientSearchResult>{};
      for (final row in rows) {
        final chat = _chatWithRoster(row, chats)!;
        final message = row.readTable(messages);
        if (!_visibleRecipientMail(chat, message)) continue;
        final group = message.emailRfcGroupKey;
        final key = group == null
            ? (chat.chatId, 'message', message.stanzaID)
            : (chat.chatId, 'email', group);
        final existing = results[key];
        final result = EmailRecipientSearchResult(
          chat: chat,
          message: message,
          address: address == null
              ? message.senderJid
              : row.readTable(emailRecipients).address,
        );
        if (existing == null ||
            message.emailContentCompletenessRank >
                existing.message.emailContentCompletenessRank) {
          results[key] = result;
        }
      }
      return results.values.toList(growable: false);
    });
  }

  Stream<List<EmailRecipientSearchResult>> _pagedRecipientSearch(
    JoinedSelectStatement<HasResultSet, dynamic> selection, {
    required String? address,
    required bool ascending,
    required int limit,
  }) {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Must be positive.');
    }
    final context = _selectSourceContext(this, selection);
    final candidateSql =
        '''
SELECT DISTINCT "messages.chat_jid" AS chat_id, "messages.stanza_i_d" AS message_id,
  "messages.origin_i_d" AS raw_origin, "messages.sender_jid" AS raw_sender
FROM (${context.sql})
''';
    return _watchRecipientReadModel(() async {
      final rows = await _loadAddressSearchPage(
        candidateSql,
        variables: context.introducedVariables,
        ascending: ascending,
        messageIdAscending: true,
        limit: limit,
      );
      return rows.map((row) {
        final message = messages.map(row.data, tablePrefix: 'messages');
        return EmailRecipientSearchResult(
          chat: _mapChatWithRoster(row)!,
          message: message,
          address: address == null
              ? message.senderJid
              : _recipientAddress(address),
        );
      }).toList();
    });
  }

  Future<List<QueryRow>> _loadAddressSearchPage(
    String candidateSql, {
    required List<Variable> variables,
    required bool ascending,
    required bool messageIdAscending,
    required int limit,
  }) {
    final grouping = _messageGroupingSql(
      messages,
      (column) => 'messages."${column.$name}"',
    );
    final completeness = _messageContentRankSql(
      messages,
      (column) => 'messages."${column.$name}"',
    );
    final order = ascending ? 'ASC' : 'DESC';
    final idOrder = messageIdAscending ? 'ASC' : 'DESC';
    final messageColumns = messages.$columns.map(
      (column) => 'messages."${column.$name}" AS "messages.${column.$name}"',
    );
    final chatColumns = chats.$columns.map(
      (column) => 'chats."${column.$name}" AS "chats.${column.$name}"',
    );
    final rosterJoin = _rosterChatJoinContext;
    return transaction(() async {
      final candidates = await _canonicalMessageCandidates(
        candidateSql,
        variables: variables,
      );
      return customSelect(
        '''
WITH candidates AS (
  ${_messageCandidatesSql(['chat_id', 'message_id', 'canonical_origin_id', 'canonical_sender_key'])}
), matching AS (
  SELECT candidates.chat_id, candidates.message_id,
    ${messages._instantMicros.content} AS timestamp,
    ${grouping.kind} AS group_kind, ${grouping.sender} AS group_sender,
    ${grouping.reference} AS group_reference, $completeness AS completeness
  FROM candidates
  -- Keep candidate metadata outermost and use the composite message key.
  CROSS JOIN messages
  WHERE messages.chat_jid = candidates.chat_id AND messages.stanza_i_d = candidates.message_id
), ranked AS (
  SELECT matching.*,
    ROW_NUMBER() OVER (
      PARTITION BY chat_id, group_kind, group_sender, group_reference
      ORDER BY completeness DESC, timestamp $order, message_id $idOrder
    ) AS content_rank,
    FIRST_VALUE(timestamp) OVER (
      PARTITION BY chat_id, group_kind, group_sender, group_reference
      ORDER BY timestamp $order, message_id $idOrder
    ) AS first_match_timestamp,
    FIRST_VALUE(message_id) OVER (
      PARTITION BY chat_id, group_kind, group_sender, group_reference
      ORDER BY timestamp $order, message_id $idOrder
    ) AS first_match_id
  FROM matching
)
SELECT ${messageColumns.join(', ')}, ${chatColumns.join(', ')}, roster.jid AS roster_jid, roster.title AS roster_title
FROM ranked
JOIN messages ON messages.chat_jid = ranked.chat_id AND messages.stanza_i_d = ranked.message_id
JOIN chats ON chats.jid = ranked.chat_id
LEFT JOIN roster ON ${rosterJoin.sql}
WHERE content_rank = 1
ORDER BY first_match_timestamp $order, first_match_id $idOrder
LIMIT ?
''',
        variables: [
          Variable<String>(candidates),
          ...rosterJoin.introducedVariables,
          Variable<int>(limit),
        ],
        readsFrom: _recipientReadTables,
      ).get();
    });
  }

  JoinedSelectStatement<HasResultSet, dynamic> _ruleRows({
    bool includeDeleted = false,
    String? ruleId,
  }) {
    final query = select(recipientFolderRules).join([
      innerJoin(
        recipientFolderRuleAddresses,
        recipientFolderRuleAddresses.ruleId.equalsExp(
          recipientFolderRules.ruleId,
        ),
      ),
    ]);
    if (!includeDeleted) {
      query.where(recipientFolderRules.deleted.equals(false));
    }
    if (ruleId != null) query.where(recipientFolderRules.ruleId.equals(ruleId));
    return query
      ..orderBy([OrderingTerm.asc(recipientFolderRuleAddresses.position)]);
  }

  List<RecipientFolderRule> _readRules(List<TypedResult> rows) {
    final grouped =
        <RecipientFolderRuleRecord, List<RecipientFolderRuleAddress>>{};
    for (final row in rows) {
      grouped
          .putIfAbsent(row.readTable(recipientFolderRules), () => [])
          .add(row.readTable(recipientFolderRuleAddresses));
    }
    return grouped.entries.map((entry) {
      final row = entry.key;
      final conditions = RecipientRuleConditions.parse(
        senders: entry.value.where((a) => a.fromSender).map((a) => a.address),
        recipients: entry.value
            .where((a) => !a.fromSender)
            .map((a) => a.address),
      );
      if (conditions == null) {
        throw const FormatException('Invalid folder rule.');
      }
      return RecipientFolderRule(
        ruleId: row.ruleId,
        updateId: row.updateId,
        accountJid: row.accountJid,
        collectionId: row.collectionId,
        updatedAtUs: row.updatedAtUs,
        enabled: row.enabled,
        deleted: row.deleted,
        conditions: conditions,
      );
    }).toList()..sort(
      (a, b) => a.conditions.firstAddress.compareTo(b.conditions.firstAddress),
    );
  }

  Stream<List<RecipientFolderRule>> watchRecipientFolderRules() =>
      _ruleRows().watch().map(_readRules);

  Future<List<RecipientFolderRule>> getRecipientFolderRules({
    bool includeDeleted = false,
  }) async => _readRules(await _ruleRows(includeDeleted: includeDeleted).get());

  Stream<Set<String>> watchRecipientMessageFolders({
    required String chatId,
    required String messageId,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) {
    final selection =
        _recipientMessages(
          includeFrom: true,
          chatId: chatId,
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
          additionalJoins: [
            innerJoin(
              messageCollections,
              messageCollections.active.equals(true),
            ),
          ],
        )..where(
          messages.stanzaID.equals(messageId) &
              _recipientRuleMembership(messageCollections.id),
        );
    return _watchRecipientSelection(selection).map(
      (rows) => {
        for (final row in rows)
          if (_visibleRecipientMail(
            row.readTable(chats),
            row.readTable(messages),
          ))
            row.readTable(messageCollections).id,
      },
    );
  }

  Future<void> saveRecipientFolderRule(RecipientFolderRule rule) async {
    if (rule.ruleId.isEmpty ||
        rule.updateId.isEmpty ||
        rule.accountJid != _recipientAddress(rule.accountJid) ||
        rule.collectionId.isEmpty ||
        rule.updatedAtUs < 0) {
      throw const FormatException('Invalid recipient folder rule.');
    }
    await transaction(() async {
      final existing = _readRules(
        await _ruleRows(ruleId: rule.ruleId, includeDeleted: true).get(),
      ).singleOrNull;
      if (existing != null) {
        if (existing.updateId == rule.updateId) {
          if (existing != rule) {
            throw const FormatException('Inconsistent recipient rule update.');
          }
          return;
        }
        final order = rule.updatedAtUs.compareTo(existing.updatedAtUs);
        if (order < 0) return;
        if (order == 0) {
          if (existing.deleted && !rule.deleted) return;
          if (existing.deleted == rule.deleted &&
              rule.updateId.compareTo(existing.updateId) <= 0) {
            return;
          }
        }
      }
      await into(recipientFolderRules).insertOnConflictUpdate(
        RecipientFolderRuleRecord(
          ruleId: rule.ruleId,
          updateId: rule.updateId,
          accountJid: rule.accountJid,
          collectionId: rule.collectionId,
          enabled: rule.enabled,
          deleted: rule.deleted,
          updatedAtUs: rule.updatedAtUs,
        ),
      );
      if (existing?.conditions == rule.conditions) return;
      await (delete(
        recipientFolderRuleAddresses,
      )..where((row) => row.ruleId.equals(rule.ruleId))).go();
      await batch((batch) {
        batch.insertAll(recipientFolderRuleAddresses, [
          for (final (fromSender, addresses) in [
            (true, rule.conditions.senders),
            (false, rule.conditions.recipients),
          ])
            for (final (position, address) in addresses.indexed)
              RecipientFolderRuleAddress(
                ruleId: rule.ruleId,
                fromSender: fromSender,
                address: address,
                position: position,
              ),
        ]);
      });
    });
  }
}

GenerationContext _selectSourceContext(
  DatabaseConnectionUser database,
  JoinedSelectStatement<HasResultSet, dynamic> query,
) {
  final context = GenerationContext.fromDb(database)..hasMultipleTables = true;
  query.writeInto(context);
  return context;
}

String _messageCandidatesSql(List<String> columns) =>
    'SELECT ${columns.map((column) => "json_extract(value, '\$.$column') AS $column").join(', ')} FROM json_each(?)';

({String kind, String sender, String reference}) _messageGroupingSql(
  $MessagesTable messages,
  String Function(GeneratedColumn<Object>) column,
) {
  final email =
      '(${column(messages.deltaChatId)} IS NOT NULL OR ${column(messages.deltaMsgId)} IS NOT NULL)';
  final grouped =
      '$email AND canonical_origin_id IS NOT NULL AND canonical_sender_key IS NOT NULL';
  return (
    kind: "CASE WHEN $grouped THEN 'email' ELSE 'message' END",
    sender: "CASE WHEN $grouped THEN canonical_sender_key ELSE '' END",
    reference:
        'CASE WHEN $grouped THEN canonical_origin_id ELSE ${column(messages.stanzaID)} END',
  );
}

String _messageContentRankSql(
  $MessagesTable messages,
  String Function(GeneratedColumn<Object>) column,
) =>
    '''CASE WHEN ${column(messages.rfc822BodyStatus)} = ${EmailRfc822BodyStatus.hydrated.index} THEN 3
  WHEN LENGTH(TRIM(${column(messages.htmlBody)}, CHAR(9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288,65279))) > 0 THEN 2
  WHEN LENGTH(TRIM(${column(messages.body)}, CHAR(9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288,65279))) > 0 THEN 1
  ELSE 0 END''';
