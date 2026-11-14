// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

mixin _EmailRecipientQueries on _$XmppDrift {
  @override
  ChatsAccessor get chatsAccessor;

  Future<Chat?> getChat(String chatId);
  Future<Message?> getMessageByStanzaID(
    String stanzaID, {
    required String chatId,
  });
  Future<MessageCollectionEntry?> getMessageCollection(String collectionId);
  Expression<bool> _folderMessageJoinPredicate(
    $MessageCollectionMembershipsTable memberships,
    $MessagesTable messages,
  );

  Expression<bool> _recipientRuleMembership(Expression<String> collectionId) =>
      emailRecipients.deliveredAtUs.isNotNull() &
      existsQuery(
        select(recipientFolderRules)..where(
          (rule) =>
              rule.collectionId.equalsExp(collectionId) &
              rule.accountJid.equalsExp(chats.accountJid) &
              rule.address.equalsExp(emailRecipients.address) &
              rule.enabled.equals(true) &
              rule.deleted.equals(false) &
              rule.effectiveAtUs.isSmallerOrEqual(
                emailRecipients.deliveredAtUs,
              ) &
              _ruleAtDelivery,
        ),
      ) &
      notExistsQuery(
        select(messageCollectionMemberships)..where(
          (entry) =>
              entry.collectionId.equalsExp(collectionId) &
              _folderMessageJoinPredicate(
                messageCollectionMemberships,
                messages,
              ),
        ),
      );

  Expression<bool> _recipientFolderScope(Expression<String> collectionId) =>
      existsQuery(
        select(messageCollections)..where(
          (entry) =>
              entry.id.equalsExp(collectionId) & entry.active.equals(true),
        ),
      ) &
      (existsQuery(
            select(messageCollectionMemberships)..where(
              (entry) =>
                  entry.collectionId.equalsExp(collectionId) &
                  entry.active.equals(true) &
                  _folderMessageJoinPredicate(
                    messageCollectionMemberships,
                    messages,
                  ),
            ),
          ) |
          _recipientRuleMembership(collectionId) |
          existsQuery(
            select(privateContactRecords)..where(
              (entry) =>
                  entry.active.equals(true) &
                  entry.folderCollectionId.equalsExp(collectionId) &
                  (entry.addressKey.equalsExp(chats.peerJid.lower()) |
                      entry.addressKey.equalsExp(chats.emailAddress.lower())),
            ),
          ));

  static String _recipientAddress(String value) {
    final address = normalizedBareAddressValue(value);
    if (address == null || !address.isValidEmailAddress) {
      throw const FormatException('Invalid mail address.');
    }
    return address;
  }

  static bool _visibleRecipientMail(Chat chat, Message message) =>
      !chat.hidden &&
      !chat.spam &&
      !chat.isMessageRequest &&
      !message.retracted &&
      !message.providerSpam &&
      message.warning != MessageWarning.emailSpamQuarantined;

  Future<void> storeEmailRecipients({
    required String accountJid,
    required String chatId,
    required String messageId,
    required List<String> to,
    required List<String> cc,
    required DateTime? deliveredAt,
  }) async {
    final account = _recipientAddress(accountJid);
    final chat = await getChat(chatId);
    final message = await getMessageByStanzaID(messageId, chatId: chatId);
    if (chat == null ||
        message == null ||
        chat.accountJid != account ||
        !message.isEmailBacked ||
        message.isFromAccount(account)) {
      throw const FormatException('Recipient metadata has no matching owner.');
    }
    final recipients = <EmailRecipientEntry>[
      for (final (kind, addresses) in [
        (EmailRecipientKind.to, to),
        (EmailRecipientKind.cc, cc),
      ])
        for (final address in addresses.map(_recipientAddress).toSet())
          EmailRecipientEntry(
            chatId: chatId,
            messageId: messageId,
            address: address,
            kind: kind,
            deliveredAtUs: deliveredAt?.microsecondsSinceEpoch,
          ),
    ];
    await transaction(() async {
      final previous =
          await (select(emailRecipients)..where(
                (row) =>
                    row.chatId.equals(chatId) & row.messageId.equals(messageId),
              ))
              .get();
      int? confirmedDelivery;
      for (final entry in previous) {
        if (entry.deliveredAtUs != null) {
          confirmedDelivery = entry.deliveredAtUs;
          break;
        }
      }
      await (delete(emailRecipients)..where(
            (row) =>
                row.chatId.equals(chatId) & row.messageId.equals(messageId),
          ))
          .go();
      for (final entry in recipients) {
        await into(emailRecipients).insertOnConflictUpdate(
          confirmedDelivery == null
              ? entry
              : entry.copyWith(deliveredAtUs: Value(confirmedDelivery)),
        );
      }
    });
  }

  Stream<List<EmailRecipientEntry>> watchEmailRecipients({
    required String chatId,
    required String messageId,
  }) =>
      (select(emailRecipients)..where(
            (row) =>
                row.chatId.equals(chatId) & row.messageId.equals(messageId),
          ))
          .watch();

  JoinedSelectStatement<HasResultSet, dynamic> _recipientMessages({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? accountJid,
    String? chatId,
    String? address,
    String query = '',
    List<Join> additionalJoins = const [],
  }) {
    final result = select(messages).join([
      innerJoin(chats, chats.chatId.equalsExp(messages.chatId)),
      innerJoin(
        emailRecipients,
        emailRecipients.chatId.equalsExp(messages.chatId) &
            emailRecipients.messageId.equalsExp(messages.stanzaID),
      ),
      ...additionalJoins,
    ]);
    result.where(
      chatsAccessor
              ._requestExpression(
                unknownSenderPolicy: unknownSenderPolicy,
                requestPlacements: requestPlacements,
              )
              .not() &
          notExistsQuery(
            select(emailBlocklist)
              ..where((entry) => entry.address.equalsExp(messages.senderJid)),
          ) &
          notExistsQuery(
            select(blocklist)
              ..where((entry) => entry.jid.equalsExp(chats.peerJid)),
          ) &
          messages.retracted.equals(false) &
          messages.providerSpam.equals(false) &
          messages.warning
              .equalsValue(MessageWarning.emailSpamQuarantined)
              .not() &
          chats.spam.equals(false) &
          chats.hidden.equals(false),
    );
    if (accountJid != null) {
      result.where(chats.accountJid.equals(_recipientAddress(accountJid)));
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

  Stream<List<EmailRecipientSuggestion>> watchEmailRecipientSuggestions({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? accountJid,
  }) =>
      _recipientMessages(
        accountJid: accountJid,
        unknownSenderPolicy: unknownSenderPolicy,
        requestPlacements: requestPlacements,
      ).watch().map((rows) {
        final suggestions = <EmailRecipientSuggestion>{};
        for (final row in rows) {
          final chat = row.readTable(chats);
          final message = row.readTable(messages);
          if (!_visibleRecipientMail(chat, message)) continue;
          final account = chat.accountJid;
          if (account == null) continue;
          suggestions.add(
            EmailRecipientSuggestion(
              accountJid: account,
              address: row.readTable(emailRecipients).address,
            ),
          );
        }
        return suggestions.toList(growable: false)..sort((a, b) {
          final address = a.address.compareTo(b.address);
          return address == 0 ? a.accountJid.compareTo(b.accountJid) : address;
        });
      });

  Stream<List<EmailRecipientSearchResult>> watchEmailRecipientSearch({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    required String address,
    String? accountJid,
    String? chatId,
    String? collectionId,
    String query = '',
    bool ascending = false,
  }) {
    final selection = _recipientMessages(
      unknownSenderPolicy: unknownSenderPolicy,
      requestPlacements: requestPlacements,
      accountJid: accountJid,
      chatId: chatId,
      address: address,
      query: query,
    );
    selection.orderBy([
      OrderingTerm(
        expression: messages.timestamp,
        mode: ascending ? OrderingMode.asc : OrderingMode.desc,
      ),
      OrderingTerm(expression: messages.stanzaID),
    ]);
    if (collectionId != null) {
      selection.where(_recipientFolderScope(Variable(collectionId)));
    }
    return selection.watch().map((rows) {
      final results = <EmailRecipientSearchResult>[];
      for (final row in rows) {
        final chat = row.readTable(chats);
        final message = row.readTable(messages);
        if (!_visibleRecipientMail(chat, message)) continue;
        final existing = results.indexWhere(
          (result) =>
              result.message.chatId == message.chatId &&
              (result.message.stanzaID == message.stanzaID ||
                  result.message.hasSameEmailRfcGroup(message)),
        );
        final result = EmailRecipientSearchResult(
          chat: chat,
          message: message,
          address: row.readTable(emailRecipients).address,
        );
        if (existing < 0) {
          results.add(result);
        } else if (message.emailContentCompletenessRank >
            results[existing].message.emailContentCompletenessRank) {
          results[existing] = result;
        }
      }
      return results;
    });
  }

  static const _currentRule = CustomExpression<bool>('''
NOT EXISTS (
  SELECT 1 FROM recipient_folder_rules newer
  WHERE newer.rule_id = recipient_folder_rules.rule_id
    AND (newer.effective_at_us > recipient_folder_rules.effective_at_us
      OR (newer.effective_at_us = recipient_folder_rules.effective_at_us
        AND newer.updated_at_us > recipient_folder_rules.updated_at_us)
      OR (newer.effective_at_us = recipient_folder_rules.effective_at_us
        AND newer.updated_at_us = recipient_folder_rules.updated_at_us
        AND newer.revision_id > recipient_folder_rules.revision_id))
)
''');

  Stream<List<RecipientFolderRule>> watchRecipientFolderRules() =>
      (select(recipientFolderRules)
            ..where((rule) => _currentRule & rule.deleted.equals(false))
            ..orderBy([(rule) => OrderingTerm(expression: rule.address)]))
          .watch();

  Future<List<RecipientFolderRule>> getRecipientFolderRuleVersions() =>
      select(recipientFolderRules).get();

  Stream<Set<String>> watchRecipientMessageFolders({
    required String chatId,
    required String messageId,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) {
    final selection =
        _recipientMessages(
          chatId: chatId,
          unknownSenderPolicy: unknownSenderPolicy,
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
    return selection.watch().map(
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

  Stream<Map<String, Set<String>>> watchRecipientRuleFolderChats({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) {
    final selection =
        _recipientMessages(
          unknownSenderPolicy: unknownSenderPolicy,
          requestPlacements: requestPlacements,
          additionalJoins: [
            innerJoin(
              recipientFolderRules,
              recipientFolderRules.accountJid.equalsExp(chats.accountJid) &
                  recipientFolderRules.address.equalsExp(
                    emailRecipients.address,
                  ),
            ),
            innerJoin(
              messageCollections,
              messageCollections.id.equalsExp(
                    recipientFolderRules.collectionId,
                  ) &
                  messageCollections.active.equals(true),
            ),
          ],
        )..where(
          recipientFolderRules.enabled.equals(true) &
              recipientFolderRules.deleted.equals(false) &
              emailRecipients.deliveredAtUs.isNotNull() &
              recipientFolderRules.effectiveAtUs.isSmallerOrEqual(
                emailRecipients.deliveredAtUs,
              ) &
              _ruleAtDelivery &
              notExistsQuery(
                select(messageCollectionMemberships)..where(
                  (entry) =>
                      entry.collectionId.equalsExp(
                        recipientFolderRules.collectionId,
                      ) &
                      _folderMessageJoinPredicate(
                        messageCollectionMemberships,
                        messages,
                      ),
                ),
              ),
        );
    return selection.watch().map((rows) {
      final result = <String, Set<String>>{};
      for (final row in rows) {
        final chat = row.readTable(chats);
        final message = row.readTable(messages);
        if (!_visibleRecipientMail(chat, message)) continue;
        final rule = row.readTable(recipientFolderRules);
        result.putIfAbsent(rule.collectionId, () => {}).add(chat.chatId);
      }
      return result;
    });
  }

  Future<void> saveRecipientFolderRule(RecipientFolderRule rule) async {
    if (rule.ruleId.isEmpty ||
        rule.revisionId.isEmpty ||
        rule.accountJid != _recipientAddress(rule.accountJid) ||
        rule.address != _recipientAddress(rule.address) ||
        rule.collectionId.isEmpty ||
        rule.effectiveAtUs > rule.updatedAtUs) {
      throw const FormatException('Invalid recipient folder rule.');
    }
    final existing =
        await (select(recipientFolderRules)..where(
              (entry) =>
                  entry.ruleId.equals(rule.ruleId) &
                  entry.revisionId.equals(rule.revisionId),
            ))
            .getSingleOrNull();
    if (existing != null && existing != rule) {
      throw const FormatException('Inconsistent recipient rule revision.');
    }
    await into(
      recipientFolderRules,
    ).insert(rule, mode: InsertMode.insertOrIgnore);
  }

  static const _ruleAtDelivery = CustomExpression<bool>('''
NOT EXISTS (
  SELECT 1 FROM recipient_folder_rules newer
  WHERE newer.rule_id = recipient_folder_rules.rule_id
    AND newer.effective_at_us <= email_recipients.delivered_at_us
    AND (newer.effective_at_us > recipient_folder_rules.effective_at_us
      OR (newer.effective_at_us = recipient_folder_rules.effective_at_us
        AND newer.updated_at_us > recipient_folder_rules.updated_at_us)
      OR (newer.effective_at_us = recipient_folder_rules.effective_at_us
        AND newer.updated_at_us = recipient_folder_rules.updated_at_us
        AND newer.revision_id > recipient_folder_rules.revision_id))
)
''');

  Future<List<FolderMessageItem>> recipientRuleFolderMessageItems(
    String collectionId, {
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? chatId,
  }) async {
    final collection = await getMessageCollection(collectionId);
    if (collection?.active != true) return const [];
    final selection = _recipientMessages(
      chatId: chatId,
      unknownSenderPolicy: unknownSenderPolicy,
      requestPlacements: requestPlacements,
    )..where(_recipientRuleMembership(Variable(collectionId)));
    final items = <(String, String), FolderMessageItem>{};
    for (final row in await selection.get()) {
      final chat = row.readTable(chats);
      final message = row.readTable(messages);
      if (!_visibleRecipientMail(chat, message)) continue;
      final reference = message.collectionReference(isGroupChat: false);
      if (reference == null) continue;
      final key = (chat.chatId, reference.value);
      final existing = items[key];
      if (existing != null) {
        final stored = existing.message;
        if (stored == null) {
          throw StateError('Derived folder entry has no message.');
        }
        if (stored.emailContentCompletenessRank >=
            message.emailContentCompletenessRank) {
          continue;
        }
      }
      final received = row.readTable(emailRecipients).deliveredAtUs;
      if (received == null) continue;
      items[key] = FolderMessageItem(
        collectionId: collectionId,
        chatId: chat.chatId,
        messageReferenceId: reference.value,
        addedAt: DateTime.fromMicrosecondsSinceEpoch(received, isUtc: true),
        active: true,
        message: message,
        chat: chat,
        messageOriginId: reference.value,
        deltaAccountId: message.deltaAccountId,
        deltaMsgId: message.deltaMsgId,
      );
    }
    return items.values.toList(growable: false);
  }
}
