// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

const String _contactSyncPendingPublishesKeyName =
    'contact_sync_pending_publishes';
const String _contactSyncFlushPendingOperationName =
    'ContactDirectoryStorage.flushPendingContactSyncOnResume';
const String _contactSyncSnapshotBootstrapOperationName =
    'ContactDirectoryStorage.bootstrapContactSnapshotOnNegotiations';
final _contactSyncPendingPublishesKey = XmppStateStore.registerKey(
  _contactSyncPendingPublishesKeyName,
);

class _PendingContactPublish {
  _PendingContactPublish(this.renameRoster);
  final bool? renameRoster;
}

mixin ContactDirectoryStorage
    on
        XmppBase,
        BaseStreamService,
        MessageService,
        PubSubService,
        RosterService {
  AsyncQueue _contactSyncOperations = AsyncQueue();
  StreamSubscription<Object?>? _pendingContactSyncSubscription;
  int? _contactSyncWatchEpoch;
  Future<void>? _pendingContactSyncLoad;
  static final RegExp _pendingContactItemIdPattern = RegExp(
    r'^contact:[0-9a-f]{64}$',
  );
  final Map<String, _PendingContactPublish> _pendingContactPublishes = {};

  ContactsPubSubManager? get _contactsManager =>
      _connection.getManager<ContactsPubSubManager>();

  Stream<List<ContactDirectoryEntry>> contactDirectoryStream() {
    return createSingleItemStream<List<ContactDirectoryEntry>, XmppDatabase>(
      watchFunction: (db) async => db.watchContactDirectoryEntries(),
    );
  }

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

  final AsyncQueue _contactMembershipOperations = AsyncQueue();

  bool canManageChatContact(Chat chat) {
    if (validatedBareAddress(myJid) == null ||
        chat.type != ChatType.chat ||
        chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread ||
        chat.isAxiImServerAnnouncementThread ||
        validatedBareAddress(chat.accountJid) == null ||
        validatedBareAddress(chat.peerJid) == null ||
        chat.accountJid == chat.peerJid) {
      return false;
    }
    return chat.defaultTransport.isEmail ||
        isPrincipalXmppChatActionTarget(chat);
  }

  Future<void> setChatContact({required String chatId, required bool contact}) {
    final operationEpoch = lifecycleEpoch;
    return _contactMembershipOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      final chat = await applyStoredChatSettings(
        await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getChat(chatId)),
      );
      _requireChatSettingsSession(operationEpoch);
      if (chat == null || !canManageChatContact(chat)) {
        throw XmppContactDirectoryException();
      }
      if (contact == chat.savedContact) return;
      final peerJid = validatedBareAddress(chat.peerJid);
      if (peerJid == null) throw XmppContactDirectoryException();
      if (contact) {
        if (chat.defaultTransport.isXmpp) {
          if (!await addXmppChatPeerToRoster(chatId: chatId)) {
            throw XmppContactDirectoryException();
          }
          _requireChatSettingsSession(operationEpoch);
        }
        await addManualContact(address: peerJid, displayName: chat.title);
        return;
      }
      final rosterItem = await _dbOpReturning<XmppDatabase, RosterItem?>(
        (db) => db.getRosterItem(peerJid),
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
    final peerJid = validatedBareAddress(address);
    if (peerJid == null) throw XmppContactDirectoryException();
    return _contactMembershipOperations.run(
      () => _removeSavedContact(peerJid, operationEpoch),
    );
  }

  Future<void> _removeSavedContact(String peerJid, int operationEpoch) async {
    _requireChatSettingsSession(operationEpoch);
    final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getAllChats(),
    );
    _requireChatSettingsSession(operationEpoch);
    for (final chat in chats) {
      if (chat.type != ChatType.chat ||
          chat.isDetachedArchive ||
          chat.isAxichatWelcomeThread ||
          chat.isAxiImServerAnnouncementThread ||
          chat.accountJid == chat.peerJid ||
          !sameBareAddress(chat.peerJid, peerJid) ||
          !chat.savedContact) {
        continue;
      }
      await setChatRequestPlacement(
        chatId: chat.chatId,
        placement: ChatRequestPlacement.chats,
      );
      _requireChatSettingsSession(operationEpoch);
    }
    final rosterItem = await _dbOpReturning<XmppDatabase, RosterItem?>(
      (db) => db.getRosterItem(peerJid),
    );
    _requireChatSettingsSession(operationEpoch);
    if (rosterItem != null) {
      await removeFromRoster(jid: peerJid);
      _requireChatSettingsSession(operationEpoch);
    }
    await deactivatePrivateContact(address: peerJid);
  }

  Future<void> addManualContact({
    required String address,
    String? displayName,
  }) async {
    final operationEpoch = lifecycleEpoch;
    _requireChatSettingsSession(operationEpoch);
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty) {
      throw XmppContactDirectoryException();
    }
    final record = await _dbOpReturning<XmppDatabase, PrivateContactRecord?>(
      (db) => db.upsertManualPrivateContact(
        addressKey: key,
        displayName: displayName,
      ),
    );
    _requireChatSettingsSession(operationEpoch);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  Future<void> deactivateManualContact({required String address}) async {
    await deactivatePrivateContact(address: address);
  }

  Future<void> deactivatePrivateContact({required String address}) async {
    final operationEpoch = lifecycleEpoch;
    _requireChatSettingsSession(operationEpoch);
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty) {
      throw XmppContactDirectoryException();
    }
    final record = await _dbOpReturning<XmppDatabase, PrivateContactRecord?>(
      (db) => db.deactivateManualPrivateContact(addressKey: key),
    );
    _requireChatSettingsSession(operationEpoch);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  Future<void> setContactFavorited({
    required String address,
    required bool favorited,
  }) async {
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty) {
      throw XmppContactDirectoryException();
    }
    await _dbOp<XmppDatabase>(
      (db) => db.setContactFavorited(addressKey: key, favorited: favorited),
      awaitDatabase: true,
    );
    final record = await _loadPrivateContactRecord(key);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  @override
  Future<void> renameChatContact({
    required String jid,
    required String displayName,
  }) async {
    final epoch = lifecycleEpoch;
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(jid),
    );
    _requireChatSettingsSession(epoch);
    if (chat == null || chat.chatId != jid) {
      throw XmppContactDirectoryException();
    }
    if (chat.rosterName != null) {
      if (!isPrincipalXmppChatActionTarget(chat) ||
          chat.type != ChatType.chat ||
          chat.isSelfChat) {
        throw XmppContactDirectoryException();
      }
      await setContactDisplayNameOverride(
        address: chat.peerJid!,
        displayName: displayName,
      );
      return;
    }
    final trimmed = displayName.trim();
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatContactDisplayName(
        jid: chat.chatId,
        displayName: trimmed.isEmpty ? null : trimmed,
      ),
      awaitDatabase: true,
    );
  }

  Future<void> setContactDisplayNameOverride({
    required String address,
    required String? displayName,
  }) async {
    final epoch = lifecycleEpoch;
    _requireChatSettingsSession(epoch);
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty) {
      throw XmppContactDirectoryException();
    }
    await _dbOp<XmppDatabase>(
      (db) => db.setContactDisplayNameOverride(
        addressKey: key,
        displayName: displayName?.trim(),
      ),
      awaitDatabase: true,
    );
    _requireChatSettingsSession(epoch);
    final record = await _loadPrivateContactRecord(key);
    final roster = await _dbOpReturning<XmppDatabase, RosterItem?>(
      (db) => db.getRosterItem(key),
    );
    _requireChatSettingsSession(epoch);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
        renameRoster: roster != null,
      );
    }
  }

  Future<void> setContactDetailField({
    required String address,
    required String fieldId,
    required ContactDetailFieldKind kind,
    required String? label,
    required String value,
    required int sortOrder,
  }) async {
    final key = contactDirectoryAddressKey(address);
    final normalizedFieldId = fieldId.trim();
    final trimmedValue = value.trim();
    if (key.isEmpty || normalizedFieldId.isEmpty || trimmedValue.isEmpty) {
      throw XmppContactDirectoryException();
    }
    final now = DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.applyPrivateContactDetailFieldMutation(
        addressKey: key,
        fieldId: normalizedFieldId,
        kind: kind,
        label: label?.trim(),
        value: trimmedValue,
        sortOrder: sortOrder,
        active: true,
        updatedAt: now,
      ),
      awaitDatabase: true,
    );
    final record = await _loadPrivateContactRecord(key);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  Future<void> removeContactDetailField({
    required String address,
    required ContactDetailFieldEntry field,
  }) async {
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty || field.fieldId.trim().isEmpty) {
      throw XmppContactDirectoryException();
    }
    final now = DateTime.timestamp().toUtc();
    await _dbOp<XmppDatabase>(
      (db) => db.applyPrivateContactDetailFieldMutation(
        addressKey: key,
        fieldId: field.fieldId,
        kind: field.kind,
        label: field.label,
        value: field.value,
        sortOrder: field.sortOrder,
        active: false,
        updatedAt: now,
      ),
      awaitDatabase: true,
    );
    final record = await _loadPrivateContactRecord(key);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  Future<void> setContactFolderRule({
    required String address,
    required String collectionId,
  }) async {
    final key = contactDirectoryAddressKey(address);
    final normalizedCollectionId = collectionId.trim();
    if (key.isEmpty || normalizedCollectionId.isEmpty) {
      throw XmppContactDirectoryException();
    }
    await _dbOp<XmppDatabase>(
      (db) => db.setContactFolderRule(
        addressKey: key,
        collectionId: normalizedCollectionId,
      ),
      awaitDatabase: true,
    );
    final record = await _loadPrivateContactRecord(key);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  Future<void> clearContactFolderRule({required String address}) async {
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty) {
      throw XmppContactDirectoryException();
    }
    await _dbOp<XmppDatabase>(
      (db) => db.clearContactFolderRule(addressKey: key),
      awaitDatabase: true,
    );
    final record = await _loadPrivateContactRecord(key);
    if (record != null) {
      await _queueContactPublish(
        ContactSyncPayload.itemIdFor(addressKey: record.addressKey),
      );
    }
  }

  Future<void> syncContactsSnapshot() {
    final epoch = _bootstrapOperationEpoch;
    return _contactSyncOperations.run(() => _syncContactsSnapshot(epoch));
  }

  Future<void> _syncContactsSnapshot(int epoch) async {
    try {
      if (_bootstrapRunAborted(epoch)) return;
      await database;
      if (_bootstrapRunAborted(epoch)) return;
      await _watchPendingContactSync(epoch);
      await _ensurePendingContactSyncLoaded();
      await _flushPendingContactSync();
      if (_bootstrapRunAborted(epoch)) return;
      final support = await refreshPubSubSupport();
      if (_bootstrapRunAborted(epoch)) return;
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'contact sync',
      );
      if (!decision.isAllowed) {
        return;
      }
      final manager = _contactsManager;
      if (manager == null) {
        return;
      }
      await manager.ensureNode();
      if (_bootstrapRunAborted(epoch)) return;
      await manager.subscribe();
      if (_bootstrapRunAborted(epoch)) return;
      final snapshot = await manager.fetchAllWithStatus();
      if (_bootstrapRunAborted(epoch) || !snapshot.isSuccess) {
        return;
      }

      final localEntries = await _localContactSyncEntries(
        includeInactive: true,
      );
      if (_bootstrapRunAborted(epoch)) return;
      final localByItemId = <String, PrivateContactRecord>{
        for (final entry in localEntries)
          ContactSyncPayload.itemIdFor(addressKey: entry.addressKey): entry,
      };

      for (final remote in snapshot.items) {
        if (_bootstrapRunAborted(epoch)) return;
        final local = localByItemId.remove(remote.itemId);
        if (local == null) {
          await _applyContactSyncUpdate(remote);
          continue;
        }
        final syncDecision = _resolveContactSyncDecision(local, remote);
        if (syncDecision == _MessageCollectionSyncDecision.applyRemote) {
          await _applyContactSyncUpdate(remote);
          continue;
        }
        if (syncDecision == _MessageCollectionSyncDecision.publishLocal) {
          await _publishContactSyncEntry(
            local,
            managerOverride: manager,
            managerReady: true,
          );
        }
      }

      for (final local in localByItemId.values) {
        if (_bootstrapRunAborted(epoch)) return;
        await _publishContactSyncEntry(
          local,
          managerOverride: manager,
          managerReady: true,
        );
      }
      await _flushPendingContactSync(
        managerOverride: manager,
        managerReady: true,
      );
    } on XmppAbortedException {
      return;
    }
  }

  Future<void> _watchPendingContactSync(int epoch) async {
    if (_contactSyncWatchEpoch == epoch &&
        _pendingContactSyncSubscription != null) {
      return;
    }
    await _pendingContactSyncSubscription?.cancel();
    _pendingContactSyncSubscription = null;
    if (_bootstrapRunAborted(epoch)) return;
    final changes = await _dbOpReturning<XmppStateStore, Stream<Object?>?>(
      (store) => store.watch<Object?>(key: _contactSyncPendingPublishesKey),
    );
    if (changes == null || _bootstrapRunAborted(epoch)) return;
    _contactSyncWatchEpoch = epoch;
    _pendingContactSyncSubscription = changes.listen((_) {
      unawaited(_flushPendingContactChanges(epoch));
    });
  }

  Future<void> _flushPendingContactChanges(int epoch) async {
    if (_bootstrapRunAborted(epoch)) return;
    try {
      await _contactSyncOperations.run(() async {
        if (_bootstrapRunAborted(epoch)) return;
        await _flushPendingContactSync();
      });
    } on XmppException {
      return;
    }
  }

  @override
  Future<void> _reset() async {
    await _pendingContactSyncSubscription?.cancel();
    _pendingContactSyncSubscription = null;
    _contactSyncWatchEpoch = null;
    _contactSyncOperations = AsyncQueue();
    _pendingContactSyncLoad = null;
    _pendingContactPublishes.clear();
    await super._reset();
  }

  Future<PrivateContactRecord?> _loadPrivateContactRecord(
    String addressKey,
  ) async {
    return await _dbOpReturning<XmppDatabase, PrivateContactRecord?>(
      (db) => db.getPrivateContactRecord(addressKey),
    );
  }

  Future<void> _publishContactSyncEntry(
    PrivateContactRecord entry, {
    ContactsPubSubManager? managerOverride,
    bool managerReady = false,
  }) async {
    final epoch = _bootstrapOperationEpoch;
    final itemId = ContactSyncPayload.itemIdFor(addressKey: entry.addressKey);
    final revision = _pendingContactPublishes[itemId];
    if (_bootstrapRunAborted(epoch) || !_connection.hasConnectionSettings) {
      return;
    }
    try {
      final support = await refreshPubSubSupport();
      if (_bootstrapRunAborted(epoch)) return;
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'contact sync',
      );
      if (!decision.isAllowed) {
        return;
      }
      final manager = managerOverride ?? _contactsManager;
      if (manager == null) {
        await _queueContactPublish(itemId);
        return;
      }
      if (!managerReady) {
        await manager.ensureNode();
        if (_bootstrapRunAborted(epoch)) return;
        await manager.subscribe();
      }
      if (_bootstrapRunAborted(epoch)) return;
      final payload = await _buildContactPayload(entry);
      if (_bootstrapRunAborted(epoch)) return;
      final published = await manager.publishEntry(payload);
      if (_bootstrapRunAborted(epoch)) return;
      if (published) {
        final current = await _loadPrivateContactRecord(entry.addressKey);
        if (_bootstrapRunAborted(epoch)) return;
        if (current == entry &&
            (revision == null || !_needsRosterRename(revision, entry))) {
          if (_bootstrapRunAborted(epoch)) return;
          if (revision != null) {
            await _clearPendingContactPublish(itemId, revision);
          }
          return;
        }
      }
      await _queueContactPublish(itemId);
    } on XmppException {
      if (_bootstrapRunAborted(epoch)) return;
      await _queueContactPublish(itemId);
    }
  }

  Future<ContactSyncPayload> _buildContactPayload(
    PrivateContactRecord entry,
  ) async {
    final fields =
        await _dbOpReturning<
          XmppDatabase,
          List<PrivateContactDetailFieldEntry>
        >(
          (db) => db.getPrivateContactDetailFields(
            entry.addressKey,
            includeInactive: true,
          ),
        );
    return ContactSyncPayload(
      addressKey: entry.addressKey,
      active: entry.active,
      manual: entry.manual,
      favorited: entry.favorited,
      displayNameOverride: entry.displayNameOverride,
      folderCollectionId: entry.folderCollectionId,
      updatedAt: entry.updatedAt.toUtc(),
      activeUpdatedAt: entry.activeUpdatedAt?.toUtc(),
      manualUpdatedAt: entry.manualUpdatedAt?.toUtc(),
      favoriteUpdatedAt: entry.favoriteUpdatedAt?.toUtc(),
      displayNameUpdatedAt: entry.displayNameUpdatedAt?.toUtc(),
      folderRuleUpdatedAt: entry.folderRuleUpdatedAt?.toUtc(),
      sourceId: entry.sourceId ?? anti_abuse.syncLegacySourceId,
      fields: fields
          .map(
            (field) => ContactSyncFieldPayload(
              fieldId: field.fieldId,
              kind: field.kind,
              label: field.label,
              value: field.value,
              sortOrder: field.sortOrder,
              active: field.active,
              updatedAt: field.updatedAt.toUtc(),
              sourceId: field.sourceId ?? anti_abuse.syncLegacySourceId,
            ),
          )
          .toList(growable: false),
    );
  }

  Future<void> _applyContactSyncUpdate(ContactSyncPayload payload) async {
    await _dbOp<XmppDatabase>((db) async {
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
  }

  _MessageCollectionSyncDecision _resolveContactSyncDecision(
    PrivateContactRecord local,
    ContactSyncPayload remote,
  ) {
    final localUpdatedAt = local.updatedAt.toUtc();
    final remoteUpdatedAt = remote.updatedAt.toUtc();
    if (remoteUpdatedAt.isAfter(localUpdatedAt)) {
      return _MessageCollectionSyncDecision.applyRemote;
    }
    if (localUpdatedAt.isAfter(remoteUpdatedAt)) {
      return _MessageCollectionSyncDecision.publishLocal;
    }
    return _MessageCollectionSyncDecision.skip;
  }

  Future<List<PrivateContactRecord>> _localContactSyncEntries({
    bool includeInactive = false,
  }) async {
    return await _dbOpReturning<XmppDatabase, List<PrivateContactRecord>>(
      (db) => db.getPrivateContactRecords(includeInactive: includeInactive),
    );
  }

  Future<void> _ensurePendingContactSyncLoaded() async {
    final pending = _pendingContactSyncLoad;
    if (pending != null) {
      return pending;
    }
    final epoch = lifecycleEpoch;
    final load = _loadPendingContactSync(epoch);
    _pendingContactSyncLoad = load;
    try {
      await load;
    } on XmppException {
      if (identical(_pendingContactSyncLoad, load)) {
        _pendingContactSyncLoad = null;
      }
      rethrow;
    }
  }

  Future<void> _loadPendingContactSync(int epoch) async {
    final rawPublishes = await _dbOpReturning<XmppStateStore, Object?>(
      (store) => store.read(key: _contactSyncPendingPublishesKey),
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    if (rawPublishes != null && rawPublishes is! List) {
      throw XmppContactDirectoryException();
    }
    _pendingContactPublishes.clear();
    if (rawPublishes is List) {
      for (final raw in rawPublishes) {
        final parsed = switch (raw) {
          String id => (id, null),
          {'id': final String id, 'renameRoster': final bool rename} => (
            id,
            rename,
          ),
          _ => null,
        };
        if (parsed == null) continue;
        final (id, rename) = parsed;
        if (_pendingContactItemIdPattern.stringMatch(id) == id) {
          _pendingContactPublishes[id] = _PendingContactPublish(rename);
        }
      }
    }
  }

  Future<void> _persistPendingContactSync() async {
    if (_pendingContactSyncLoad == null) {
      return;
    }
    final saved = await _dbOpReturning<XmppStateStore, bool>(
      (ss) async => ss.write(
        key: _contactSyncPendingPublishesKey,
        value: [
          for (final entry in _pendingContactPublishes.entries)
            if (entry.value.renameRoster case final rename?)
              {'id': entry.key, 'renameRoster': rename}
            else
              entry.key,
        ],
      ),
    );
    if (!saved) throw XmppContactDirectoryException();
  }

  Future<void> _queueContactPublish(String itemId, {bool? renameRoster}) async {
    final epoch = lifecycleEpoch;
    if (_pendingContactItemIdPattern.stringMatch(itemId) != itemId) {
      throw XmppContactDirectoryException();
    }
    await _ensurePendingContactSyncLoaded();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final previous = _pendingContactPublishes[itemId];
    _pendingContactPublishes[itemId] = _PendingContactPublish(
      renameRoster ?? (previous == null ? false : previous.renameRoster),
    );
    await _persistPendingContactSync();
  }

  Future<void> _clearPendingContactPublish(
    String itemId,
    _PendingContactPublish revision,
  ) async {
    final epoch = lifecycleEpoch;
    if (_pendingContactItemIdPattern.stringMatch(itemId) != itemId) {
      throw XmppContactDirectoryException();
    }
    await _ensurePendingContactSyncLoaded();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    if (!identical(_pendingContactPublishes[itemId], revision)) return;
    _pendingContactPublishes.remove(itemId);
    await _persistPendingContactSync();
  }

  Future<void> _flushPendingContactSync({
    ContactsPubSubManager? managerOverride,
    bool managerReady = false,
  }) async {
    final epoch = _bootstrapOperationEpoch;
    await _ensurePendingContactSyncLoaded();
    if (_bootstrapRunAborted(epoch) || _pendingContactPublishes.isEmpty) return;
    final pendingPublishes = Map.of(_pendingContactPublishes);
    final localEntries = await _localContactSyncEntries(includeInactive: true);
    if (_bootstrapRunAborted(epoch)) return;
    final localByItemId = <String, PrivateContactRecord>{
      for (final entry in localEntries)
        ContactSyncPayload.itemIdFor(addressKey: entry.addressKey): entry,
    };
    for (final item in pendingPublishes.entries.toList()) {
      final localEntry = localByItemId[item.key];
      if (localEntry == null || !_needsRosterRename(item.value, localEntry)) {
        continue;
      }
      try {
        final roster = await _dbOpReturning<XmppDatabase, RosterItem?>(
          (db) => db.getRosterItem(localEntry.addressKey),
        );
        if (_bootstrapRunAborted(epoch)) return;
        if (!identical(_pendingContactPublishes[item.key], item.value)) {
          continue;
        }
        if (roster != null) {
          final name = localEntry.displayNameOverride ?? '';
          if (item.value.renameRoster == true ||
              roster.displayTitle != name ||
              _hasPendingRosterRename(roster.jid)) {
            await renameRosterContact(jid: roster.jid, title: name);
          }
        }
        if (_bootstrapRunAborted(epoch)) return;
        if (!identical(_pendingContactPublishes[item.key], item.value)) {
          continue;
        }
        final acknowledged = _PendingContactPublish(false);
        _pendingContactPublishes[item.key] = acknowledged;
        pendingPublishes[item.key] = acknowledged;
        await _persistPendingContactSync();
      } on XmppRosterException {
        continue;
      } on TimeoutException {
        continue;
      }
    }
    final support = await refreshPubSubSupport();
    if (_bootstrapRunAborted(epoch)) return;
    final decision = decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'contact sync',
    );
    if (!decision.isAllowed) return;
    final manager = managerOverride ?? _contactsManager;
    if (manager == null) return;
    if (!managerReady) {
      await manager.ensureNode();
      if (_bootstrapRunAborted(epoch)) return;
      await manager.subscribe();
    }
    if (_bootstrapRunAborted(epoch)) return;
    final completed = <String>{};
    for (final itemId in pendingPublishes.keys) {
      final localEntry = localByItemId[itemId];
      if (localEntry == null) {
        completed.add(itemId);
        continue;
      }
      final payload = await _buildContactPayload(localEntry);
      if (_bootstrapRunAborted(epoch)) return;
      final published = await manager.publishEntry(payload);
      if (_bootstrapRunAborted(epoch)) return;
      if (published &&
          !_needsRosterRename(pendingPublishes[itemId]!, localEntry) &&
          await _loadPrivateContactRecord(localEntry.addressKey) ==
              localEntry) {
        if (_bootstrapRunAborted(epoch)) return;
        completed.add(itemId);
      }
    }
    if (_bootstrapRunAborted(epoch) || completed.isEmpty) return;
    final removable = completed
        .where(
          (itemId) => identical(
            _pendingContactPublishes[itemId],
            pendingPublishes[itemId],
          ),
        )
        .toList(growable: false);
    if (removable.isEmpty) return;
    for (final itemId in removable) {
      _pendingContactPublishes.remove(itemId);
    }
    await _persistPendingContactSync();
  }

  bool _needsRosterRename(
    _PendingContactPublish pending,
    PrivateContactRecord entry,
  ) => pending.renameRoster ?? (entry.displayNameOverride?.isNotEmpty == true);

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _contactSyncSnapshotBootstrapOperationName,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _contactSyncSnapshotBootstrapOperationName,
        run: () async {
          await syncContactsSnapshot();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _contactSyncFlushPendingOperationName,
        priority: 2,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName: _contactSyncFlushPendingOperationName,
        run: () async {
          final epoch = _bootstrapOperationEpoch;
          await _watchPendingContactSync(epoch);
          await _contactSyncOperations.run(() async {
            if (_bootstrapRunAborted(epoch)) return;
            await _flushPendingContactSync();
          });
        },
      ),
    );
    manager.registerHandler<ContactSyncUpdatedEvent>((event) async {
      await _applyContactSyncUpdate(event.payload);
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
