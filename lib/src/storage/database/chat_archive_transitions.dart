// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

extension _XmppDriftChatArchiveTransitions on XmppDrift {
  Future<Chat?> _transitionChatArchive({
    required Chat chat,
    required bool archived,
  }) async {
    final normalizedChat = await _normalizeXmppChatStorageIdentity(chat);
    if (normalizedChat.accountJid != null) {
      await (update(
        chats,
      )..where((row) => row.chatId.equals(normalizedChat.chatId))).write(
        ChatsCompanion(
          archived: Value(archived),
          archiveSourceChatId: const Value(null),
          open: archived ? const Value(false) : const Value.absent(),
        ),
      );
      return normalizedChat.copyWith(
        archived: archived,
        archiveSourceChatId: null,
        open: archived ? false : normalizedChat.open,
      );
    }

    if (archived) {
      if (normalizedChat.archived &&
          normalizedChat.archiveSourceChatId?.trim().isNotEmpty == true) {
        if (normalizedChat.open) {
          await (update(chats)
                ..where((row) => row.chatId.equals(normalizedChat.chatId)))
              .write(const ChatsCompanion(open: Value(false)));
        }
        return normalizedChat.copyWith(open: false);
      }
      return _detachChatArchive(normalizedChat);
    }
    if (!normalizedChat.archived &&
        normalizedChat.archiveSourceChatId == null) {
      return normalizedChat;
    }
    return _restoreChatArchive(normalizedChat);
  }

  Future<Chat> _normalizeXmppChatStorageIdentity(Chat chat) async {
    if (chat.accountJid == null && chat.peerJid == null) {
      return chat;
    }
    final normalized = _canonicalChatIdentity(chat);
    if (chat.archiveSourceChatId == null && (!chat.archived || !chat.open)) {
      return normalized;
    }
    await (update(chats)..where((row) => row.chatId.equals(chat.chatId))).write(
      ChatsCompanion(
        archiveSourceChatId: const Value(null),
        open: chat.archived ? const Value(false) : const Value.absent(),
      ),
    );
    return normalized.copyWith(
      archiveSourceChatId: null,
      open: chat.archived ? false : chat.open,
    );
  }

  Future<Chat> _detachChatArchive(Chat chat) async {
    final sourceJid = chat.chatId;
    if (sourceJid.trim().isEmpty) {
      throw StateError('Cannot archive a chat with an empty storage identity.');
    }
    final archiveId = const Uuid().v4().replaceAll('-', '');
    final archivedJid = '$sourceJid--arch--$archiveId';
    final archivedChat = chat.copyWith(
      chatId: archivedJid,
      archived: true,
      archiveSourceChatId: sourceJid,
      open: false,
    );

    await into(chats).insert(archivedChat);
    await _moveChatOwnedRows(
      fromJid: sourceJid,
      toJid: archivedJid,
      moveDraftReferences: false,
    );
    await (delete(chats)..where((row) => row.chatId.equals(sourceJid))).go();
    return archivedChat;
  }

  ({String accountJid, String peerJid})? _legacyEmailIdentity(Chat chat) {
    if (!chat.transport.isEmail ||
        chat.type != ChatType.chat ||
        chat.accountJid != null ||
        chat.peerJid != null) {
      return null;
    }
    final account = MessageTransport.email.addressKey(chat.emailFromAddress);
    final peer = MessageTransport.email.addressKey(chat.emailAddress);
    if (account == null ||
        account.isDeltaPlaceholderJid ||
        peer == null ||
        peer.isDeltaPlaceholderJid ||
        chat.contactJid != null &&
            MessageTransport.email.addressKey(chat.contactJid) != peer) {
      return null;
    }
    return (accountJid: account, peerJid: peer);
  }

  Future<Chat?> _restoreChatArchive(Chat archivedChat) async {
    final sourceId = archivedChat.archiveSourceChatId;
    if (sourceId == null || sourceId.trim().isEmpty) {
      if (archivedChat.transport.isEmail &&
          archivedChat.type == ChatType.chat) {
        return null;
      }
      await (update(
        chats,
      )..where((row) => row.chatId.equals(archivedChat.chatId))).write(
        const ChatsCompanion(
          archived: Value(false),
          archiveSourceChatId: Value(null),
        ),
      );
      return archivedChat.copyWith(archived: false, archiveSourceChatId: null);
    }
    if (sourceId == archivedChat.chatId) {
      throw StateError('An archived chat cannot restore into itself.');
    }

    final Chat? liveChat;
    if (archivedChat.transport.isEmail && archivedChat.type == ChatType.chat) {
      final identity = _legacyEmailIdentity(archivedChat);
      if (identity == null) return null;
      archivedChat = archivedChat.copyWith(
        accountJid: identity.accountJid,
        peerJid: identity.peerJid,
      );
      liveChat = await chatsAccessor.selectAccountChat(
        accountJid: identity.accountJid,
        peerJid: identity.peerJid,
        includeListDetails: false,
      );
      if (liveChat == null && await getStoredChat(sourceId) != null) {
        return null;
      }
    } else {
      liveChat = await chatsAccessor.selectOne(sourceId);
    }
    final String targetId;
    if (liveChat == null) {
      targetId = sourceId;
      await into(chats).insert(
        archivedChat.copyWith(
          chatId: targetId,
          archived: false,
          archiveSourceChatId: null,
        ),
      );
    } else {
      targetId = liveChat.chatId;
      if (liveChat.isDetachedArchive) {
        throw StateError('Archive restore target is another detached archive.');
      }
      if (liveChat.accountJid != null) {
        if (archivedChat.accountJid == null) {
          throw StateError('Archive restore target has a different owner.');
        }
        final target = _canonicalChatIdentity(liveChat);
        if (target.type != ChatType.chat ||
            target.emailFromAddress != null &&
                MessageTransport.email.addressKey(target.emailFromAddress) !=
                    archivedChat.accountJid ||
            target.emailAddress != null &&
                MessageTransport.email.addressKey(target.emailAddress) !=
                    archivedChat.peerJid) {
          return null;
        }
        if (target.deltaChatId == null &&
            await countEmailChatAccounts(target.chatId) == 0) {
          await (update(
            chats,
          )..where((row) => row.chatId.equals(target.chatId))).write(
            ChatsCompanion(
              deltaChatId: Value(archivedChat.deltaChatId),
              emailAddress: Value(archivedChat.emailAddress),
              emailFromAddress: Value(archivedChat.emailFromAddress),
            ),
          );
        } else if (target.emailAddress == null &&
            archivedChat.emailAddress != null) {
          await (update(
            chats,
          )..where((row) => row.chatId.equals(target.chatId))).write(
            ChatsCompanion(emailAddress: Value(archivedChat.emailAddress)),
          );
        }
      }
    }

    await _moveChatOwnedRows(
      fromJid: archivedChat.chatId,
      toJid: targetId,
      moveDraftReferences: true,
    );
    if (liveChat != null) {
      await _writeMergedChatDerivedState(
        source: archivedChat,
        target: liveChat,
        targetJid: targetId,
      );
    }
    await (delete(
      chats,
    )..where((row) => row.chatId.equals(archivedChat.chatId))).go();
    final restored = await chatsAccessor.selectOne(targetId);
    if (restored == null) {
      throw StateError('Archive restore did not create a live chat.');
    }
    return restored;
  }

  Future<void> _writeMergedChatDerivedState({
    required Chat source,
    required Chat target,
    required String targetJid,
    bool archived = false,
  }) async {
    const summaryFilter = MessageTimelineFilter.allWithContact;
    final newestMessage = await getLastMessageForChat(
      targetJid,
      filter: summaryFilter,
    );
    var lastChange = target.lastChangeTimestamp;
    if (source.lastChangeTimestamp.isAfter(lastChange)) {
      lastChange = source.lastChangeTimestamp;
    }
    final newestTimestamp = newestMessage?.timestamp;
    if (newestTimestamp != null && newestTimestamp.isAfter(lastChange)) {
      lastChange = newestTimestamp;
    }
    await (update(chats)..where((row) => row.chatId.equals(targetJid))).write(
      ChatsCompanion(
        archived: Value(archived),
        archiveSourceChatId: const Value(null),
        open: archived ? const Value(false) : const Value.absent(),
        provisional: target.provisional && !source.provisional
            ? const Value(false)
            : const Value.absent(),
        unreadCount: Value(target.unreadCount + source.unreadCount),
        lastChangeTimestamp: Value(lastChange),
      ),
    );
  }

  Future<void> _moveChatOwnedRows({
    required String fromJid,
    required String toJid,
    required bool moveDraftReferences,
  }) async {
    if (fromJid == toJid) {
      return;
    }
    await _moveEmailChatAccounts(fromJid: fromJid, toJid: toJid);
    await _moveMessages(fromJid: fromJid, toJid: toJid);
    await (update(notifications)..where((row) => row.chatId.equals(fromJid)))
        .write(NotificationsCompanion(chatId: Value(toJid)));
    if (moveDraftReferences) {
      await _moveDraftReferences(fromJid: fromJid, toJid: toJid);
    }
    await _moveDisplayedCursor(fromJid: fromJid, toJid: toJid);
    await _movePinnedMessages(fromJid: fromJid, toJid: toJid);
    await _moveMessagePins(fromJid: fromJid, toJid: toJid);
    await _moveMessageCollectionMemberships(fromJid: fromJid, toJid: toJid);
    await (update(meetings)..where((row) => row.sourceChatId.equals(fromJid)))
        .write(MeetingsCompanion(sourceChatId: Value(toJid)));
  }

  Future<void> _moveEmailChatAccounts({
    required String fromJid,
    required String toJid,
  }) async {
    final sourceRows = await (select(
      emailChatAccounts,
    )..where((row) => row.chatId.equals(fromJid))).get();
    for (final source in sourceRows) {
      final target =
          await (select(emailChatAccounts)..where(
                (row) =>
                    row.chatId.equals(toJid) &
                    row.deltaAccountId.equals(source.deltaAccountId) &
                    row.deltaChatId.equals(source.deltaChatId),
              ))
              .getSingleOrNull();
      await (delete(emailChatAccounts)..where(
            (row) =>
                row.chatId.equals(fromJid) &
                row.deltaAccountId.equals(source.deltaAccountId) &
                row.deltaChatId.equals(source.deltaChatId),
          ))
          .go();
      if (target == null) {
        await into(emailChatAccounts).insert(source.copyWith(chatId: toJid));
      }
    }
  }

  Future<void> _moveMessages({
    required String fromJid,
    required String toJid,
  }) async {
    await (update(messages)..where((row) => row.chatId.equals(fromJid))).write(
      MessagesCompanion(chatId: Value(toJid)),
    );
    await (update(messageAttachments)
          ..where((row) => row.chatId.equals(fromJid)))
        .write(MessageAttachmentsCompanion(chatId: Value(toJid)));
  }

  Future<void> _moveDraftReferences({
    required String fromJid,
    required String toJid,
  }) async {
    final storedDrafts = await (selectOnly(
      drafts,
    )..addColumns([drafts.id, drafts.jids, drafts.draftRecipients])).get();
    for (final draft in storedDrafts) {
      final draftJids = draft.readWithConverter(drafts.jids)!;
      final draftRecipients = draft.readWithConverter(drafts.draftRecipients)!;
      if (!draftJids.contains(fromJid) &&
          !draftRecipients.any((recipient) => recipient.jid == fromJid)) {
        continue;
      }
      final jids = <String>[];
      final seenJids = <String>{};
      for (final storedJid in draftJids) {
        final movedJid = storedJid == fromJid ? toJid : storedJid;
        if (seenJids.add(movedJid)) {
          jids.add(movedJid);
        }
      }

      DraftRecipientData? targetRecipient;
      for (final recipient in draftRecipients) {
        if (recipient.jid == toJid) {
          targetRecipient = recipient;
          break;
        }
      }
      final recipients = <DraftRecipientData>[];
      final recipientIndexes = <String, int>{};
      for (final recipient in draftRecipients) {
        final moved = recipient.jid == fromJid
            ? (targetRecipient ?? recipient.copyWith(jid: toJid))
            : recipient;
        final previousIndex = recipientIndexes[moved.jid];
        if (previousIndex == null) {
          recipientIndexes[moved.jid] = recipients.length;
          recipients.add(moved);
        } else if (recipient.jid == toJid) {
          recipients[previousIndex] = recipient;
        }
      }
      await draftsAccessor.updateOne(
        DraftsCompanion(
          id: Value(draft.read(drafts.id)!),
          jids: Value(jids),
          draftRecipients: Value(recipients),
        ),
      );
    }
  }

  Future<void> _moveDisplayedCursor({
    required String fromJid,
    required String toJid,
  }) async {
    final source = await (select(
      mdsDisplayedCursors,
    )..where((row) => row.chatId.equals(fromJid))).getSingleOrNull();
    if (source == null) {
      return;
    }
    final target = await (select(
      mdsDisplayedCursors,
    )..where((row) => row.chatId.equals(toJid))).getSingleOrNull();
    var sourceWins = target == null;
    if (target != null) {
      final order = await compareChatMessageTimelineOrder(
        chatId: toJid,
        leftMessageId: source.messageStanzaId,
        rightMessageId: target.messageStanzaId,
      );
      sourceWins =
          order == 1 ||
          (order == null && source.updatedAt.isAfter(target.updatedAt));
    }
    await (delete(
      mdsDisplayedCursors,
    )..where((row) => row.chatId.equals(fromJid))).go();
    if (sourceWins) {
      await into(
        mdsDisplayedCursors,
      ).insertOnConflictUpdate(source.copyWith(chatId: toJid));
    }
  }

  Future<void> _movePinnedMessages({
    required String fromJid,
    required String toJid,
  }) async {
    final sourceRows = await (select(
      pinnedMessages,
    )..where((row) => row.chatId.equals(fromJid))).get();
    for (final source in sourceRows) {
      final reference = source.messageStanzaId;
      final target =
          await (select(pinnedMessages)..where(
                (row) =>
                    row.chatId.equals(toJid) &
                    row.messageStanzaId.equals(reference),
              ))
              .getSingleOrNull();
      if (target == null ||
          _archiveMutationSourceWins(
            sourceTimestamp: source.pinnedAt,
            sourceActive: source.active,
            targetTimestamp: target.pinnedAt,
            targetActive: target.active,
          )) {
        await into(pinnedMessages).insertOnConflictUpdate(
          PinnedMessageEntry(
            messageStanzaId: reference,
            chatId: toJid,
            pinnedAt: source.pinnedAt,
            active: source.active,
          ),
        );
      }
    }
    await (delete(
      pinnedMessages,
    )..where((row) => row.chatId.equals(fromJid))).go();
  }

  Future<void> _moveMessagePins({
    required String fromJid,
    required String toJid,
  }) async {
    final sourceRows = await (select(
      messagePins,
    )..where((row) => row.chatId.equals(fromJid))).get();
    final affectedReferences = <String>{};
    for (final source in sourceRows) {
      final reference = source.messageReferenceId;
      affectedReferences.add(reference);
      final moved = PinEntry(
        chatId: toJid,
        messageReferenceId: reference,
        messageStanzaId: source.messageStanzaId,
        messageOriginId: source.messageOriginId,
        messageMucStanzaId: source.messageMucStanzaId,
        pinnerJid: source.pinnerJid,
        pinnedAt: source.pinnedAt,
        active: source.active,
        identityVerified: source.identityVerified,
      );
      final target =
          await (select(messagePins)..where(
                (row) =>
                    row.chatId.equals(toJid) &
                    row.messageReferenceId.equals(reference) &
                    row.pinnerJid.equals(source.pinnerJid),
              ))
              .getSingleOrNull();
      if (target == null ||
          _archiveMutationSourceWins(
            sourceTimestamp: source.pinnedAt,
            sourceActive: source.active,
            targetTimestamp: target.pinnedAt,
            targetActive: target.active,
          )) {
        await into(messagePins).insertOnConflictUpdate(moved);
      }
    }
    await (delete(
      messagePins,
    )..where((row) => row.chatId.equals(fromJid))).go();
    for (final reference in affectedReferences) {
      await _rebuildArchivePinnedMessageAggregate(
        chatId: toJid,
        messageReferenceId: reference,
      );
    }
  }

  Future<void> _rebuildArchivePinnedMessageAggregate({
    required String chatId,
    required String messageReferenceId,
  }) async {
    final rows =
        await (select(messagePins)
              ..where((row) => row.chatId.equals(chatId))
              ..where(
                (row) => row.messageReferenceId.equals(messageReferenceId),
              )
              ..orderBy([
                (row) => OrderingTerm(
                  expression: row.pinnedAt,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    if (rows.isEmpty) {
      return;
    }
    PinEntry? newestActive;
    PinEntry? clearMarker;
    for (final row in rows) {
      if (row.pinnerJid == XmppDrift._pinnedMessageClearAllMarkerPinnerJid) {
        clearMarker ??= row;
      } else if (row.active) {
        newestActive ??= row;
      }
    }
    final cleared =
        clearMarker != null &&
        (newestActive == null ||
            !clearMarker.pinnedAt.isBefore(newestActive.pinnedAt));
    final winner = cleared ? clearMarker : newestActive;
    if (winner == null) {
      await (delete(pinnedMessages)..where(
            (row) =>
                row.chatId.equals(chatId) &
                row.messageStanzaId.equals(messageReferenceId),
          ))
          .go();
      return;
    }
    await into(pinnedMessages).insertOnConflictUpdate(
      PinnedMessageEntry(
        messageStanzaId: messageReferenceId,
        chatId: chatId,
        pinnedAt: winner.pinnedAt,
        active: !cleared,
      ),
    );
  }

  Future<void> _moveMessageCollectionMemberships({
    required String fromJid,
    required String toJid,
  }) async {
    final sourceRows = await (select(
      messageCollectionMemberships,
    )..where((row) => row.chatId.equals(fromJid))).get();
    for (final source in sourceRows) {
      final reference = source.messageReferenceId;
      final moved = MessageCollectionMembershipEntry(
        collectionId: source.collectionId,
        chatId: toJid,
        messageReferenceId: reference,
        messageStanzaId: source.messageStanzaId,
        messageOriginId: source.messageOriginId,
        messageMucStanzaId: source.messageMucStanzaId,
        deltaAccountId: source.deltaAccountId,
        deltaMsgId: source.deltaMsgId,
        addedAt: source.addedAt,
        active: source.active,
      );
      final target =
          await (select(messageCollectionMemberships)..where(
                (row) =>
                    row.collectionId.equals(source.collectionId) &
                    row.chatId.equals(toJid) &
                    row.messageReferenceId.equals(reference),
              ))
              .getSingleOrNull();
      if (target == null ||
          _archiveMutationSourceWins(
            sourceTimestamp: source.addedAt,
            sourceActive: source.active,
            targetTimestamp: target.addedAt,
            targetActive: target.active,
          )) {
        await into(messageCollectionMemberships).insertOnConflictUpdate(moved);
      }
    }
    await (delete(
      messageCollectionMemberships,
    )..where((row) => row.chatId.equals(fromJid))).go();
  }

  bool _archiveMutationSourceWins({
    required DateTime sourceTimestamp,
    required bool sourceActive,
    required DateTime targetTimestamp,
    required bool targetActive,
  }) {
    final sourceUtc = sourceTimestamp.toUtc();
    final targetUtc = targetTimestamp.toUtc();
    return sourceUtc.isAfter(targetUtc) ||
        (sourceUtc.isAtSameMomentAs(targetUtc) &&
            !sourceActive &&
            targetActive);
  }
}
