// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

const String _contactSyncSnapshotBootstrapOperationName =
    'ContactDirectoryStorage.bootstrapContactSnapshotOnNegotiations';
mixin ContactDirectoryStorage
    on
        XmppBase,
        BaseStreamService,
        MessageService,
        PubSubService,
        RosterService {
  AsyncQueue _contactSyncOperations = AsyncQueue();
  final _confirmedContactEdits = <String, ContactSyncPayload>{};
  ContactsPubSubManager? get _contactsManager =>
      _connection.getManager<ContactsPubSubManager>();

  Stream<List<ContactDirectoryEntry>> contactDirectoryStream({
    Iterable<String> Function(List<ContactDirectoryEntry>)? detailWindow,
  }) {
    return createSingleItemStream<List<ContactDirectoryEntry>, XmppDatabase>(
      watchFunction: (db) async =>
          db.watchContactDirectoryEntries(detailWindow: detailWindow),
    );
  }

  Stream<Set<String>> contactRosterAccountsStream() =>
      createSingleItemStream<Set<String>, XmppDatabase>(
        watchFunction: (db) async {
          final principal = myJid;
          if (principal == null) throw XmppAbortedException();
          return db
              .watchLinkedXmppAccounts(principalJid: principal)
              .map(
                (accounts) => {
                  principal,
                  for (final account in accounts) account.accountJid,
                },
              );
        },
      );

  Future<List<ContactDirectoryEntry>> loadContactDirectorySnapshot() async {
    return await _dbOpReturning<XmppDatabase, List<ContactDirectoryEntry>>(
      (db) => db.getContactDirectoryEntries(),
    );
  }

  Stream<Map<String, String>> contactFolderRulesStream() {
    return createSingleItemStream<Map<String, String>, XmppDatabase>(
      watchFunction: (db) async => db.watchActiveContactFolderRules(),
    );
  }

  bool canManageChatContact(Chat chat) {
    if (validatedBareAddress(myJid) == null ||
        chat.type != ChatType.chat ||
        chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread ||
        chat.isAxiImServerAnnouncementThread ||
        validatedBareAddress(chat.accountJid) == null ||
        validatedRosterAddress(chat.peerJid) == null ||
        chat.accountJid == chat.peerJid) {
      return false;
    }
    return chat.defaultTransport.isEmail || chat.defaultTransport.isXmpp;
  }

  bool canEditRosterForAccount(String accountJid) =>
      isRosterEditable(accountJid);

  Future<Chat> loadLinkedRosterConversation({
    required String accountJid,
    required String peerJid,
  }) async {
    final principalJid = validatedBareAddress(myJid);
    final account = validatedBareAddress(accountJid);
    final peer = validatedRosterAddress(peerJid);
    if (principalJid == null ||
        account == null ||
        peer == null ||
        account == principalJid) {
      throw XmppContactDirectoryException();
    }
    return _dbOpReturning<XmppDatabase, Chat>((db) async {
      final roster = await db.getLinkedXmppRoster(account);
      final key = RosterItem.addressKeyFor(peer);
      if (!roster.any(
        (item) => !item.isRoom && RosterItem.addressKeyFor(item.peerJid) == key,
      )) {
        throw XmppContactDirectoryException();
      }
      return db.ensureXmppChat(accountJid: account, peerJid: peer);
    });
  }

  Future<void> setLinkedRosterContact({
    required String accountJid,
    required String peerJid,
    required bool contact,
    String? title,
  }) => _rosterEdits.run(
    () => _editLinkedRosterContact(
      accountJid: accountJid,
      peerJid: peerJid,
      contact: contact,
      title: title,
    ),
  );

  Future<void> renameLinkedRosterContact({
    required String accountJid,
    required String peerJid,
    required String title,
  }) => _rosterEdits.run(
    () => _editLinkedRosterContact(
      accountJid: accountJid,
      peerJid: peerJid,
      title: title,
    ),
  );

  Future<void> _editLinkedRosterContact({
    required String accountJid,
    required String peerJid,
    bool? contact,
    String? title,
  }) async {
    final epoch = lifecycleEpoch;
    final peer = contact == true
        ? validatedAccountAddress(peerJid)
        : validatedRosterAddress(peerJid);
    if (sameBareAddress(accountJid, myJid) ||
        peer == null ||
        sameBareAddress(peer, accountJid)) {
      throw XmppContactDirectoryException();
    }
    mox.XmppRosterItem? entry(List<mox.XmppRosterItem> roster) =>
        roster.where((item) => sameBareAddress(peer, item.jid)).firstOrNull;
    try {
      final connection = _rosterEditConnection(accountJid, epoch);
      void requireCurrent() =>
          _requireCurrentRosterEdit(accountJid, epoch, connection);
      if (await isRosterRoom(accountJid: accountJid, peerJid: peer)) {
        throw XmppContactDirectoryException();
      }
      requireCurrent();
      final current = entry(await connection.refreshLinkedRoster());
      requireCurrent();
      if (contact case final expected?) {
        if ((current != null) == expected) return;
        await connection.writeLinkedRosterMembership(
          peerJid: peer,
          title: expected ? (title?.trim() ?? '') : null,
        );
        requireCurrent();
        final confirmed = entry(await connection.refreshLinkedRoster());
        requireCurrent();
        if ((confirmed != null) != expected) {
          throw XmppContactDirectoryException();
        }
        if (expected) await connection.requestSubscription(peer);
      } else {
        if (title == null || current == null) {
          throw XmppContactDirectoryException();
        }
        if (!await connection.renameRosterItem(peer, title)) {
          throw XmppContactDirectoryException();
        }
        requireCurrent();
        final confirmed = entry(await connection.refreshLinkedRoster());
        requireCurrent();
        if (confirmed == null || (confirmed.name ?? '') != title) {
          throw XmppContactDirectoryException();
        }
      }
    } on XmppRosterException {
      throw XmppContactDirectoryException();
    } on TimeoutException {
      throw XmppContactDirectoryException();
    } on SocketException {
      throw XmppContactDirectoryException();
    }
  }

  Future<void> setChatContact({required String chatId, required bool contact}) {
    final operationEpoch = lifecycleEpoch;
    return _runRosterEdit(() async {
      _requireChatSettingsSession(operationEpoch);
      final chat = await applyStoredChatSettings(
        await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getChat(chatId)),
      );
      _requireChatSettingsSession(operationEpoch);
      if (chat == null || !canManageChatContact(chat)) {
        throw XmppContactDirectoryException();
      }
      final peerJid = validatedRosterAddress(chat.peerJid);
      if (peerJid == null) throw XmppContactDirectoryException();
      if (chat.defaultTransport.isXmpp &&
          !sameBareAddress(chat.accountJid, myJid)) {
        final accountJid = validatedBareAddress(chat.accountJid);
        if (accountJid == null) throw XmppContactDirectoryException();
        await _editLinkedRosterContact(
          accountJid: accountJid,
          peerJid: peerJid,
          contact: contact,
          title: chat.title,
        );
        return;
      }
      _requireContactConnection(operationEpoch);
      if (contact == chat.savedContact) return;
      if (contact) {
        if (chat.defaultTransport.isXmpp) {
          final account = validatedBareAddress(chat.accountJid);
          if (account == null || !isPrincipalXmppChatActionTarget(chat)) {
            throw XmppContactDirectoryException();
          }
          final title = chat.contactDisplayName?.trim();
          final result = await _addRosterContact(
            accountJid: account,
            jid: peerJid,
            title: title != null && title.isNotEmpty ? title : chat.title,
            epoch: operationEpoch,
          );
          if (result == RosterContactAddResult.room) {
            throw XmppContactDirectoryException();
          }
          _requireChatSettingsSession(operationEpoch);
        }
        await addManualContact(address: peerJid, displayName: chat.title);
        return;
      }
      final rosterItem = await _dbOpReturning<XmppDatabase, RosterItem?>(
        (db) => db.getRosterContact(peerJid),
      );
      _requireChatSettingsSession(operationEpoch);
      if (rosterItem != null && !sameBareAddress(chat.accountJid, myJid)) {
        throw XmppContactDirectoryException();
      }
      await _removeSavedContact(peerJid, operationEpoch);
    });
  }

  Future<void> removeSavedContact({required String address}) {
    final operationEpoch = lifecycleEpoch;
    final peerJid = validatedRosterAddress(address);
    if (peerJid == null) throw XmppContactDirectoryException();
    return _runRosterEdit(() => _removeSavedContact(peerJid, operationEpoch));
  }

  Future<void> _removeSavedContact(String peerJid, int operationEpoch) async {
    _requireContactConnection(operationEpoch);
    final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getAllChats(),
    );
    _requireContactConnection(operationEpoch);
    for (final chat in chats) {
      if (chat.type != ChatType.chat ||
          chat.isDetachedArchive ||
          chat.isAxichatWelcomeThread ||
          chat.isAxiImServerAnnouncementThread ||
          (chat.defaultTransport.isXmpp &&
              !sameBareAddress(chat.accountJid, myJid)) ||
          chat.accountJid == chat.peerJid ||
          !sameBareAddress(chat.peerJid, peerJid) ||
          !chat.savedContact) {
        continue;
      }
      await setChatRequestPlacement(
        chatId: chat.chatId,
        placement: ChatRequestPlacement.chats,
      );
      _requireContactConnection(operationEpoch);
    }
    final rosterItem = await _dbOpReturning<XmppDatabase, RosterItem?>(
      (db) => db.getRosterContact(peerJid),
    );
    _requireContactConnection(operationEpoch);
    if (rosterItem != null) {
      final account = validatedBareAddress(myJid);
      if (account == null) throw XmppContactDirectoryException();
      final connection = _rosterEditConnection(account, operationEpoch);
      final current = await connection.refreshServerRoster();
      _requireCurrentRosterEdit(account, operationEpoch, connection);
      if (_rosterEntry(current, peerJid) != null) {
        await removeFromRoster(jid: peerJid);
        _requireCurrentRosterEdit(account, operationEpoch, connection);
      }
    }
    await deactivatePrivateContact(address: peerJid);
  }

  void _requireContactConnection(int epoch) {
    if (epoch != lifecycleEpoch || !protocolActionsReady || myJid == null) {
      throw XmppContactDirectoryException();
    }
  }

  Future<void> addManualContact({
    required String address,
    String? displayName,
  }) => _editContact(
    address,
    manual: true,
    rename: displayName == null || displayName.trim().isEmpty
        ? null
        : () => displayName.trim(),
  );

  Future<void> deactivateManualContact({required String address}) =>
      deactivatePrivateContact(address: address);

  Future<void> deactivatePrivateContact({required String address}) =>
      _editContact(address, manual: false);

  Future<void> setContactFavorited({
    required String address,
    required bool favorited,
  }) => _editContact(address, favorite: favorited);

  @override
  Future<void> renameChatContact({
    required String jid,
    required String displayName,
  }) async {
    try {
      final epoch = lifecycleEpoch;
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(jid),
      );
      _requireChatSettingsSession(epoch);
      if (chat == null || chat.chatId != jid) {
        throw XmppContactDirectoryException();
      }
      if (chat.rosterContact != null) {
        if (chat.defaultTransport.isXmpp &&
            !sameBareAddress(chat.accountJid, myJid)) {
          final accountJid = validatedBareAddress(chat.accountJid);
          final peerJid = validatedRosterAddress(chat.peerJid);
          if (accountJid == null || peerJid == null) {
            throw XmppContactDirectoryException();
          }
          await renameLinkedRosterContact(
            accountJid: accountJid,
            peerJid: peerJid,
            title: displayName,
          );
          return;
        }
        if (!isPrincipalXmppChatActionTarget(chat) ||
            chat.type != ChatType.chat ||
            chat.isSelfChat) {
          throw XmppContactDirectoryException();
        }
        await renameRosterContact(jid: chat.peerJid!, title: displayName);
        return;
      }
      final trimmed = displayName.trim();
      await _dbOpReturning<XmppDatabase, void>(
        (db) => db.updateChatContactDisplayName(
          jid: chat.chatId,
          displayName: trimmed.isEmpty ? null : trimmed,
        ),
      );
    } on XmppRosterException {
      throw XmppContactDirectoryException();
    } on XmppUnknownException catch (error) {
      if (error.wrapped is SqliteException ||
          error.wrapped is FileSystemException) {
        throw XmppContactDirectoryException();
      }
      rethrow;
    }
  }

  Future<void> setContactDisplayNameOverride({
    required String address,
    required String? displayName,
  }) => _editContact(address, rename: () => displayName?.trim());

  Future<void> setContactDetailField({
    required String address,
    required String fieldId,
    required ContactDetailFieldKind kind,
    required String? label,
    required String value,
    required int sortOrder,
  }) => _editContact(
    address,
    field: (now, source) => ContactSyncFieldPayload(
      fieldId: fieldId.trim(),
      kind: kind,
      label: label?.trim(),
      value: value.trim(),
      sortOrder: sortOrder,
      active: true,
      updatedAt: now,
      sourceId: source,
    ),
  );

  Future<void> removeContactDetailField({
    required String address,
    required ContactDetailFieldEntry field,
  }) => _editContact(
    address,
    field: (now, source) => ContactSyncFieldPayload(
      fieldId: field.fieldId,
      kind: field.kind,
      label: field.label,
      value: field.value,
      sortOrder: field.sortOrder,
      active: false,
      updatedAt: now,
      sourceId: source,
    ),
  );

  Future<void> setContactFolderRule({
    required String address,
    required String collectionId,
  }) async {
    if (collectionId.trim().isEmpty) throw XmppContactDirectoryException();
    await _editContact(address, folder: () => collectionId.trim());
  }

  Future<void> clearContactFolderRule({required String address}) =>
      _editContact(address, folder: () => null);

  Future<void> _editContact(
    String address, {
    bool? manual,
    bool? favorite,
    String? Function()? rename,
    String? Function()? folder,
    ContactSyncFieldPayload Function(DateTime, String)? field,
  }) async {
    final epoch = lifecycleEpoch;
    final streamEpoch = _bootstrapOperationEpoch;
    void requireConnection() {
      _requireContactConnection(epoch);
      if (streamEpoch != _bootstrapOperationEpoch) {
        throw XmppContactDirectoryException();
      }
    }

    requireConnection();
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty || validatedRosterAddress(address) == null) {
      throw XmppContactDirectoryException();
    }
    await _contactSyncOperations.run(() async {
      requireConnection();
      final manager = _contactsManager;
      if (manager == null) throw XmppContactDirectoryException();
      try {
        await manager.ensureNode().timeout(PubSubManager.itemRequestTimeout);
        requireConnection();
        final server = await manager.readItem(
          ContactSyncPayload.itemIdFor(addressKey: key),
        );
        if (!server.success) throw XmppContactDirectoryException();
        requireConnection();
        final prior = server.item?.mergeConfirmed(_confirmedContactEdits[key]);
        final name = rename == null ? prior?.displayNameOverride : rename();
        final collection = folder == null
            ? prior?.folderCollectionId
            : folder();
        final isManual = manual ?? prior?.manual ?? false;
        final isFavorite = favorite ?? prior?.favorited ?? false;
        final source = await _ensureChatSettingsSourceId(epoch);
        final clock = DateTime.timestamp().toUtc();
        final now = prior == null ? clock : prior.nextRevision(clock);
        final changedField = field?.call(now, source);
        if (changedField != null &&
            (changedField.fieldId.isEmpty || changedField.value.isEmpty)) {
          throw XmppContactDirectoryException();
        }
        final fields = [
          for (final entry
              in prior?.fields ?? const <ContactSyncFieldPayload>[])
            if (entry.fieldId != changedField?.fieldId) entry,
          ?changedField,
        ];
        final payload = ContactSyncPayload(
          addressKey: key,
          active: manual == false
              ? false
              : isManual ||
                    isFavorite ||
                    (name?.isNotEmpty ?? false) ||
                    collection != null ||
                    fields.any((f) => f.active),
          manual: isManual,
          favorited: isFavorite,
          displayNameOverride: name,
          folderCollectionId: collection,
          updatedAt: now,
          activeUpdatedAt: now,
          manualUpdatedAt: manual != null ? now : prior?.manualUpdatedAt,
          favoriteUpdatedAt: favorite != null ? now : prior?.favoriteUpdatedAt,
          displayNameUpdatedAt: rename != null
              ? now
              : prior?.displayNameUpdatedAt,
          folderRuleUpdatedAt: folder != null
              ? now
              : prior?.folderRuleUpdatedAt,
          sourceId: source,
          fields: fields,
        );
        requireConnection();
        if (!await manager.publishEntry(payload)) {
          throw XmppContactDirectoryException();
        }
        requireConnection();
        _confirmedContactEdits[key] = payload;
        await _applyContactSyncUpdate(payload);
      } on XmppAbortedException {
        throw XmppContactDirectoryException();
      } on StanzaQueueOverflowException {
        throw XmppContactDirectoryException();
      } on TimeoutException {
        throw XmppContactDirectoryException();
      }
    });
  }

  ({int epoch, Future<bool> future})? _contactSnapshot;
  Future<bool> syncContactsSnapshot() {
    final epoch = _bootstrapOperationEpoch;
    final pending = _contactSnapshot;
    if (pending?.epoch == epoch) return pending!.future;
    final future = _syncContactsSnapshot(epoch).whenComplete(() {
      if (_contactSnapshot?.epoch == epoch) _contactSnapshot = null;
    });
    _contactSnapshot = (epoch: epoch, future: future);
    return future;
  }

  @override
  Future<void> restoreContactFolderRules() async {
    final manager = _contactsManager;
    if (manager == null) return;
    final epoch = _bootstrapOperationEpoch;
    if (!manager.coversStream(epoch)) await syncContactsSnapshot();
    if (!manager.coversStream(epoch)) throw XmppSyncIncompleteException();
  }

  Future<bool> _syncContactsSnapshot(int epoch) async {
    try {
      if (_bootstrapRunAborted(epoch)) return false;
      await database;
      if (_bootstrapRunAborted(epoch)) return false;
      final support = await refreshPubSubSupport();
      if (_bootstrapRunAborted(epoch)) return false;
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'contact sync',
      );
      if (!decision.isAllowed) {
        return false;
      }
      final manager = _contactsManager;
      if (manager == null) {
        return false;
      }
      await manager.ensureNode().timeout(PubSubManager.itemRequestTimeout);
      if (_bootstrapRunAborted(epoch)) return false;
      await manager.subscribe().timeout(PubSubManager.itemRequestTimeout);
      if (_bootstrapRunAborted(epoch)) return false;
      final revision = manager.nodeSession.subscriptionRevision;
      final snapshot = await manager.fetchAllWithStatus();
      var complete = snapshot.isComplete;
      for (final item in snapshot.items) {
        if (_bootstrapRunAborted(epoch)) return false;
        if (!await _receiveContactUpdate(item, epoch)) complete = false;
      }
      if (!complete ||
          _bootstrapRunAborted(epoch) ||
          manager.nodeSession.subscriptionRevision != revision) {
        return false;
      }
      manager.recordCoverage(epoch, revision);
      return manager.coversStream(epoch);
    } on TimeoutException {
      return false;
    } on XmppAbortedException {
      return false;
    }
  }

  @override
  Future<void> _reset() async {
    _confirmedContactEdits.clear();
    _contactSyncOperations = AsyncQueue();
    await super._reset();
  }

  Future<bool> _receiveContactUpdate(ContactSyncPayload incoming, int epoch) =>
      _contactSyncOperations.run(() async {
        if (_bootstrapRunAborted(epoch)) return false;
        final known = _confirmedContactEdits[incoming.addressKey];
        var merged = incoming.mergeConfirmed(known);
        final manager = _contactsManager;
        if (!identical(merged, incoming) ||
            (known != null &&
                known.updatedAt == incoming.updatedAt &&
                known.sourceId != incoming.sourceId)) {
          if (manager == null || !protocolActionsReady) return false;
          final read = await manager.readItem(incoming.itemId);
          if (_bootstrapRunAborted(epoch) || !read.success) return false;
          final server = read.item;
          if (server == null) {
            _confirmedContactEdits.remove(incoming.addressKey);
            return true;
          }
          merged = server.mergeConfirmed(merged);
          if (!identical(server, merged)) {
            final accepted = await manager.publishEntry(merged);
            if (_bootstrapRunAborted(epoch)) return false;
            if (!accepted) {
              final confirmation = await manager.readItem(incoming.itemId);
              final saved = confirmation.item;
              if (_bootstrapRunAborted(epoch) ||
                  !confirmation.success ||
                  saved == null ||
                  !identical(saved.mergeConfirmed(merged), saved)) {
                return false;
              }
              merged = saved;
            }
          }
        }
        if (known != null) _confirmedContactEdits[incoming.addressKey] = merged;
        await _applyContactSyncUpdate(merged);
        return !_bootstrapRunAborted(epoch);
      });

  Future<void> _applyContactSyncUpdate(ContactSyncPayload payload) =>
      _dbOp<XmppDatabase>((db) async {
        await db.applyPrivateContactMutation(
          addressKey: payload.addressKey,
          active: payload.active,
          manual: payload.manual,
          favorited: payload.favorited,
          displayNameOverride: payload.displayNameOverride,
          folderCollectionId: payload.folderCollectionId,
          updatedAt: payload.updatedAt.toUtc(),
          activeUpdatedAt: payload.activeUpdatedAt?.toUtc(),
          manualUpdatedAt: payload.manualUpdatedAt?.toUtc(),
          favoriteUpdatedAt: payload.favoriteUpdatedAt?.toUtc(),
          displayNameUpdatedAt: payload.displayNameUpdatedAt?.toUtc(),
          folderRuleUpdatedAt: payload.folderRuleUpdatedAt?.toUtc(),
          sourceId: payload.sourceId,
        );
        for (final field in payload.fields) {
          await db.applyPrivateContactDetailFieldMutation(
            addressKey: payload.addressKey,
            fieldId: field.fieldId,
            kind: field.kind,
            label: field.label,
            value: field.value,
            sortOrder: field.sortOrder,
            active: field.active,
            updatedAt: field.updatedAt.toUtc(),
            sourceId: field.sourceId,
          );
        }
      }, awaitDatabase: true);

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _contactSyncSnapshotBootstrapOperationName,
        finishAfterManualRefresh: true,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _contactSyncSnapshotBootstrapOperationName,
        run: () async {
          if (_contactsManager?.coversStream(_bootstrapOperationEpoch) !=
              true) {
            await syncContactsSnapshot();
          }
        },
      ),
    );
    manager.registerHandler<ContactSyncUpdatedEvent>((event) async {
      await _receiveContactUpdate(event.payload, _bootstrapOperationEpoch);
    });
  }

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => <mox.XmppManagerBase>[
    ...super.pubSubFeatureManagers,
    ContactsPubSubManager(),
  ];

  @override
  List<String> get discoFeatures => <String>[
    ...super.discoFeatures,
    contactsNotifyFeature,
  ];
}
