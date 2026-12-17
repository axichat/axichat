// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

const String _blockingXmlns = 'urn:xmpp:blocking';
const String _reportingXmlns = 'urn:xmpp:reporting:1';
const String _reportingFeature = _reportingXmlns;
const String _reportingSpamReason = 'urn:xmpp:reporting:spam';
const String _reportingAbuseReason = 'urn:xmpp:reporting:abuse';
const String _stanzaIdXmlns = 'urn:xmpp:sid:0';
const String _blockTag = 'block';
const String _blockItemTag = 'item';
const String _blockingJidAttr = 'jid';
const String _reportTag = 'report';
const String _reportReasonAttr = 'reason';
const String _reportTextTag = 'text';
const String _stanzaIdTag = 'stanza-id';
const String _stanzaIdByAttr = 'by';
const String _stanzaIdIdAttr = 'id';
const String _blockingIqTypeSet = 'set';
const String _blockingPresenceUpdateFailureLog =
    'Failed to update presence for newly blocked contacts.';
const String _blocklistFetchOnLoginOperationName =
    'BlockingService.requestBlocklistOnLogin';
const String _addressBlockSyncSourceKeyName = 'address_block_sync_source_id';
const String _addressBlockPendingPublishesKeyName =
    'address_block_sync_pending_publishes';
const String _addressBlockPendingRetractionsKeyName =
    'address_block_sync_pending_retractions';
const String _addressBlockSnapshotAtKeyName =
    'address_block_sync_last_snapshot_at';
const String _addressBlockSnapshotIdsKeyName =
    'address_block_sync_last_snapshot_ids';
const String _addressBlockFlushPendingOperationName =
    'BlockingService.flushPendingAddressBlockSyncOnResume';
const String _addressBlockSnapshotBootstrapOperationName =
    'BlockingService.bootstrapAddressBlockSnapshotOnNegotiations';

final _addressBlockSyncSourceKey = XmppStateStore.registerKey(
  _addressBlockSyncSourceKeyName,
);
final _addressBlockPendingPublishesKey = XmppStateStore.registerKey(
  _addressBlockPendingPublishesKeyName,
);
final _addressBlockPendingRetractionsKey = XmppStateStore.registerKey(
  _addressBlockPendingRetractionsKeyName,
);
final _addressBlockSnapshotAtKey = XmppStateStore.registerKey(
  _addressBlockSnapshotAtKeyName,
);
final _addressBlockSnapshotIdsKey = XmppStateStore.registerKey(
  _addressBlockSnapshotIdsKeyName,
);

final _mailboxBlockSnapshotAtKey = XmppStateStore.registerKey(
  'mailbox_block_sync_last_snapshot_at',
);
final _mailboxBlockSnapshotIdsKey = XmppStateStore.registerKey(
  'mailbox_block_sync_last_snapshot_ids',
);

enum SpamReportReason { spam, abuse }

enum _AddressBlockSyncDecision { applyRemote, publishLocal, skip }

extension SpamReportReasonExtension on SpamReportReason {
  String get urn => switch (this) {
    SpamReportReason.spam => _reportingSpamReason,
    SpamReportReason.abuse => _reportingAbuseReason,
  };
}

final class SpamReportStanzaId {
  const SpamReportStanzaId({required this.by, required this.id});

  final String by;
  final String id;

  mox.XMLNode toXml() => mox.XMLNode.xmlns(
    tag: _stanzaIdTag,
    xmlns: _stanzaIdXmlns,
    attributes: {_stanzaIdByAttr: by, _stanzaIdIdAttr: id},
  );
}

mox.Stanza _blockCommand(Set<String> jids, {required bool blocked}) =>
    mox.Stanza.iq(
      type: 'set',
      children: [
        mox.XMLNode.xmlns(
          tag: blocked ? 'block' : 'unblock',
          xmlns: _blockingXmlns,
          children: [
            for (final jid in jids)
              mox.XMLNode(tag: 'item', attributes: {'jid': jid}),
          ],
        ),
      ],
    );

Future<mox.XMLNode> _sendBlockIq(
  Future<mox.XMLNode?> Function(mox.StanzaDetails) send,
  mox.Stanza iq,
) async {
  final response = await send(
    mox.StanzaDetails(iq, bypassQueue: true, shouldEncrypt: false),
  ).timeout(LinkedXmppBlockingManager._deadline);
  if (response == null ||
      (response.attributes['type'] != 'result' &&
          response.attributes['type'] != 'error')) {
    throw TimeoutException('No blocklist acknowledgement.');
  }
  if (response.attributes['type'] == 'error') {
    if (iq.attributes['type'] == 'get' &&
        response
                .firstTag('error')
                ?.firstTag(
                  'feature-not-implemented',
                  xmlns: 'urn:ietf:params:xml:ns:xmpp-stanzas',
                ) !=
            null) {
      throw XmppBlockUnsupportedException();
    }
    throw XmppBlocklistException();
  }
  return response;
}

final class LinkedXmppBlockingManager extends mox.BlockingManager {
  LinkedXmppBlockingManager({
    required this.isCurrentConnection,
    required this.streamEpoch,
    required this.save,
    required this.onAvailabilityChanged,
  });

  final bool Function() isCurrentConnection;
  final int? Function() streamEpoch;
  final Future<void> Function(Set<String>) save;
  final void Function() onAvailabilityChanged;
  final AsyncQueue _operations = AsyncQueue();
  final AsyncQueue _storage = AsyncQueue();
  Future<void>? _pushRefresh;
  static const _deadline = Duration(seconds: 15);
  mox.StreamNegotiationsDoneEvent? _negotiatedStream;
  int? _readyEpoch;
  int? _unsupportedEpoch;
  Set<String> _jids = {};

  bool get ready => _readyEpoch != null && _readyEpoch == streamEpoch();

  bool get hasResolvedSupport =>
      ready ||
      (_unsupportedEpoch != null && _unsupportedEpoch == streamEpoch());

  bool blocksIncomingPeer(String jid) =>
      ready && matchingXmppBlockRules(jid).any(_jids.contains);

  @override
  Future<bool> isSupported() async {
    final attributes = getAttributes();
    final disco = attributes.getManagerById<mox.DiscoManager>(mox.discoManager);
    if (disco == null) throw XmppBlockUnavailableException();
    final result = await disco.discoInfoQuery(
      attributes.getConnectionSettings().serverJid,
    );
    if (!result.isType<mox.DiscoInfo>()) throw XmppBlockUnavailableException();
    return result.get<mox.DiscoInfo>().features.contains(_blockingXmlns);
  }

  Future<mox.XMLNode> _request(mox.Stanza iq) =>
      _sendBlockIq(getAttributes().sendStanza, iq);

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.StreamNegotiationsDoneEvent) {
      _negotiatedStream = event;
    } else if (event is mox.ConnectingEvent ||
        (event is mox.ConnectionStateChangedEvent &&
            event.state != mox.XmppConnectionState.connected)) {
      _negotiatedStream = null;
    }
    await super.onXmppEvent(event);
  }

  Future<bool> _waitForReplay() async {
    final stream = getAttributes().getManagerById<mox.StreamManagementManager>(
      mox.smManager,
    );
    if (stream == null) return true;
    return stream.waitForReplay();
  }

  bool _isCurrentStream(int epoch, mox.StreamNegotiationsDoneEvent? event) =>
      identical(event, _negotiatedStream) &&
      isCurrentConnection() &&
      epoch == streamEpoch();

  Future<void> bootstrap(mox.StreamNegotiationsDoneEvent negotiation) async {
    final epoch = streamEpoch();
    if (epoch == null || !_isCurrentStream(epoch, negotiation)) return;
    if (!await _waitForReplay()) return;
    await _operations.run(() async {
      if (hasResolvedSupport) return;
      await _refresh(epoch, negotiation);
    });
  }

  Future<void> refresh() {
    final epoch = streamEpoch();
    final negotiation = _negotiatedStream;
    return _operations.run(() async {
      if (epoch == null || !_isCurrentStream(epoch, negotiation)) return;
      if (!await _waitForReplay().timeout(_deadline)) return;
      await _refresh(epoch, negotiation);
    });
  }

  Future<void> _refresh(
    int epoch,
    mox.StreamNegotiationsDoneEvent? negotiation,
  ) async {
    if (!_isCurrentStream(epoch, negotiation)) return;
    if (!ready && !await isSupported().timeout(_deadline)) {
      if (_isCurrentStream(epoch, negotiation) && _unsupportedEpoch != epoch) {
        _unsupportedEpoch = epoch;
        onAvailabilityChanged();
      }
      return;
    }
    if (_isCurrentStream(epoch, negotiation)) await _refreshSnapshot(epoch);
  }

  Future<void> _refreshSnapshot(int epoch) async {
    final negotiation = _negotiatedStream;
    final previous = _jids;
    final response = await _request(
      mox.Stanza.iq(
        type: 'get',
        children: [mox.XMLNode.xmlns(tag: 'blocklist', xmlns: _blockingXmlns)],
      ),
    );
    final list = response.firstTag('blocklist', xmlns: _blockingXmlns);
    final jids = list == null ? null : _blockItems(list);
    if (jids == null) throw XmppBlocklistException();
    if (!_isCurrentStream(epoch, negotiation) || !identical(previous, _jids)) {
      return;
    }
    final becameReady = !ready;
    _jids = jids;
    _readyEpoch = epoch;
    _unsupportedEpoch = null;
    try {
      await _saveSnapshot(epoch);
    } finally {
      if (becameReady && ready && _isCurrentStream(epoch, negotiation)) {
        onAvailabilityChanged();
      }
    }
  }

  Future<void> _saveSnapshot(int epoch) => _storage.run(() async {
    if (epoch != streamEpoch()) return;
    try {
      await save(_jids);
    } on SqliteException {
      throw XmppBlockSaveException();
    } on DriftRemoteException {
      throw XmppBlockSaveException();
    }
  });

  static Set<String>? _blockItems(mox.XMLNode list) {
    final jids = <String>{};
    for (final item in list.findTags('item')) {
      final jid = item.attributes['jid'];
      final parsed = jid is String ? normalizedBlockJid(jid) : null;
      if (parsed == null) return null;
      jids.add(parsed.toString());
    }
    return jids;
  }

  Future<void> setBlocked(String jid, {required bool blocked}) =>
      setItemsBlocked({jid}, blocked: blocked);

  Future<void> setItemsBlocked(Set<String> jids, {required bool blocked}) {
    if (jids.isEmpty) throw ArgumentError.value(jids, 'jids');
    final targets = <String>{};
    for (final raw in jids) {
      final target = normalizedBlockJid(raw);
      if (target == null) throw XmppBlockUnsupportedException();
      targets.add(target.toString());
    }
    final epoch = streamEpoch();
    return _operations.run(() async {
      if (epoch != null &&
          epoch == streamEpoch() &&
          _unsupportedEpoch == epoch) {
        throw XmppBlockUnsupportedException();
      }
      if (epoch == null || epoch != streamEpoch() || !ready) {
        throw XmppBlockUnavailableException();
      }
      final before = _jids;
      try {
        await _request(_blockCommand(targets, blocked: blocked));
      } on TimeoutException {
        return _confirmItems(epoch, targets, blocked: blocked);
      } on SocketException {
        throw XmppBlockUnconfirmedException();
      }
      if (epoch != streamEpoch()) throw XmppBlockUnconfirmedException();
      if (!identical(before, _jids) &&
          !targets.every((jid) => _jids.contains(jid) == blocked)) {
        return _confirmItems(epoch, targets, blocked: blocked);
      }
      try {
        _jids = blocked ? _jids.union(targets) : _jids.difference(targets);
        await _saveSnapshot(epoch);
      } on XmppBlockSaveException {
        _repairAfterSaveFailure(epoch);
        rethrow;
      }
    });
  }

  Future<void> _confirmItems(
    int epoch,
    Set<String> jids, {
    required bool blocked,
  }) async {
    if (epoch != streamEpoch()) throw XmppBlockUnconfirmedException();
    bool confirmed() =>
        epoch == streamEpoch() &&
        jids.every((jid) => _jids.contains(jid) == blocked);
    try {
      await _refreshSnapshot(epoch);
    } on TimeoutException {
      throw XmppBlockUnconfirmedException();
    } on SocketException {
      throw XmppBlockUnconfirmedException();
    } on XmppBlockSaveException {
      _repairAfterSaveFailure(epoch);
      if (confirmed()) rethrow;
      throw XmppBlockUnconfirmedException();
    } on XmppBlocklistException {
      throw XmppBlockUnconfirmedException();
    }
    if (!confirmed()) throw XmppBlockUnconfirmedException();
  }

  void _repairAfterSaveFailure(int epoch) {
    if (epoch != streamEpoch()) return;
    fireAndForget(
      refresh,
      operationName: 'LinkedXmppBlockingManager.reconcileAfterSaveFailure',
    );
  }

  Future<void> _refreshAfterPush() =>
      _pushRefresh ??= refresh().whenComplete(() => _pushRefresh = null);

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    for (final tag in ['block', 'unblock'])
      mox.StanzaHandler(
        stanzaTag: 'iq',
        tagName: tag,
        tagXmlns: _blockingXmlns,
        callback: _handlePush,
      ),
  ];

  Future<mox.StanzaHandlerData> _handlePush(
    mox.Stanza iq,
    mox.StanzaHandlerData state,
  ) async {
    final account = getAttributes().getConnectionSettings().jid;
    if (iq.type != 'set' ||
        iq.id == null ||
        (iq.from != null &&
            iq.from != account.toBare().toString() &&
            iq.from != account.domain)) {
      return state;
    }
    final epoch = streamEpoch();
    final previous = _jids;
    if (ready) {
      final block = iq.firstTag('block', xmlns: _blockingXmlns);
      final unblock = iq.firstTag('unblock', xmlns: _blockingXmlns);
      if (block != null && unblock == null) {
        final added = _blockItems(block);
        if (added != null && added.isNotEmpty) _jids = _jids.union(added);
      } else if (unblock != null && block == null) {
        final removed = _blockItems(unblock);
        if (unblock.children.isEmpty) {
          _jids = <String>{};
        } else if (removed != null && removed.isNotEmpty) {
          _jids = _jids.difference(removed);
        }
      }
    }
    if (epoch != null && !identical(previous, _jids)) {
      fireAndForget(() async {
        try {
          await _saveSnapshot(epoch);
        } finally {
          if (epoch == streamEpoch()) await _refreshAfterPush();
        }
      }, operationName: 'LinkedXmppBlockingManager.savePush');
    } else if (epoch != null) {
      fireAndForget(
        _refreshAfterPush,
        operationName: 'LinkedXmppBlockingManager.refresh',
      );
    }
    final stream = _negotiatedStream;
    if (stream != null && isCurrentConnection()) {
      fireAndForget(() async {
        if (!await _waitForReplay() ||
            !identical(stream, _negotiatedStream) ||
            !isCurrentConnection()) {
          return;
        }
        await getAttributes().sendStanza(
          mox.StanzaDetails(
            mox.Stanza.iq(type: 'result', id: iq.id, to: iq.from),
            awaitable: false,
            shouldEncrypt: false,
            bypassQueue: true,
          ),
        );
      }, operationName: 'LinkedXmppBlockingManager.acknowledgePush');
    }
    return state..done = true;
  }
}

mixin BlockingService on XmppBase, BaseStreamService {
  XmppConnection? _connectionForAccount(String accountJid);

  Stream<List<({XmppPeerBlock entry, bool canUnblock})>>
  accountBlocklistStream() =>
      createSingleItemStream<
        List<({XmppPeerBlock entry, bool canUnblock})>,
        XmppDatabase
      >(
        watchFunction: (db) async => db
            .watchAccountBlocklist()
            .combineLatest(
              _linkedBlockingChanges.stream.startWith(null),
              (List<XmppPeerBlock> rows, _) => [
                for (final row in rows)
                  (
                    entry: row,
                    canUnblock:
                        row.accountJid == myJid ||
                        linkedBlockingManager(row.accountJid)?.ready == true,
                  ),
              ],
            )
            .distinct(listEquals),
      );

  StreamController<anti_abuse.AddressBlockSyncUpdate>
  _addressBlockSyncUpdateController =
      StreamController<anti_abuse.AddressBlockSyncUpdate>.broadcast();
  var _addressBlockPublicationQueue = AsyncQueue();
  int? _addressBlockSnapshotEpoch;
  String? _addressBlockSourceId;
  bool _pendingAddressBlockSyncLoaded = false;
  final Set<String> _pendingAddressBlockPublishes = <String>{};
  final Set<String> _pendingAddressBlockRetractions = <String>{};

  Stream<anti_abuse.AddressBlockSyncUpdate> get addressBlockSyncUpdateStream =>
      _addressBlockSyncUpdateController.stream;

  var _linkedBlockingChanges = StreamController<void>.broadcast();

  Stream<void> get blockAccountChanges =>
      createSingleItemStream<void, XmppDatabase>(
        watchFunction: (db) async {
          final principal = myJid;
          if (principal == null) return const Stream<void>.empty();
          return db
              .watchLinkedXmppAccounts(principalJid: principal)
              .map<void>((_) {})
              .merge(_linkedBlockingChanges.stream);
        },
      );

  void notifyLinkedBlockingAvailability() {
    if (!_linkedBlockingChanges.isClosed) _linkedBlockingChanges.add(null);
  }

  Stream<List<Chat>> blocklistCandidateChatsStream() =>
      createSingleItemStream<List<Chat>, XmppDatabase>(
        watchFunction: (db) async =>
            db.watchBlocklistCandidateChats().combineLatest(
              _linkedBlockingChanges.stream.startWith(null),
              (List<Chat> chats, _) =>
                  chats.where(_isBlocklistCandidate).toList(),
            ),
      );

  bool _isBlocklistCandidate(Chat chat) {
    if (chat.type == ChatType.groupChat) {
      return chat.defaultTransport.isEmail ||
          chat.accountJid == myJid && isPrincipalXmppChatActionTarget(chat);
    }
    return canManageChatBlock(chat);
  }

  void emitAddressBlockSyncUpdate(anti_abuse.AddressBlockSyncUpdate update) {
    if (_addressBlockSyncUpdateController.isClosed) return;
    _addressBlockSyncUpdateController.add(update);
  }

  Stream<List<AddressBlockEntry>> addressBlocklistStream() =>
      createPaginatedStream<AddressBlockEntry, XmppDatabase>(
        watchFunction: (db) async => db.watchAddressBlocks(),
        getFunction: (db) => db.getAddressBlocks(),
      );

  Future<bool> syncAddressBlockSnapshot() async {
    final epoch = lifecycleEpoch;
    final stream = _bootstrapOperationEpoch;
    if (!protocolActionsReady) return false;
    if (_addressBlockSnapshotEpoch == stream) {
      return true;
    }
    _addressBlockSnapshotEpoch = stream;
    try {
      await _ensurePendingAddressBlockSyncLoaded();
      if (!_canPublishAddressBlocks(epoch)) return false;
      final support = await refreshPubSubSupport();
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'address block sync',
      );
      if (!decision.isAllowed) {
        return true;
      }
      if (!_canPublishAddressBlocks(epoch)) return false;
      await _flushPendingAddressBlockSync();
      var complete = true;
      for (final manager in _addressBlockManagers) {
        if (!_canPublishAddressBlocks(epoch) || _bootstrapRunAborted(stream)) {
          return false;
        }
        if (manager.coversStream(stream)) continue;
        if (!await _syncAddressBlockNode(manager, epoch, stream)) {
          complete = false;
        }
      }
      return complete;
    } on XmppAbortedException {
      return false;
    } finally {
      if (_addressBlockSnapshotEpoch == stream) {
        _addressBlockSnapshotEpoch = null;
      }
    }
  }

  Future<bool> _syncAddressBlockNode(
    AddressBlockNodeManager manager,
    int epoch,
    int stream,
  ) async {
    bool streamIsCurrent() =>
        _canPublishAddressBlocks(epoch) && !_bootstrapRunAborted(stream);

    await manager.ensureNode();
    if (!streamIsCurrent()) return false;
    await manager.subscribe();
    if (!streamIsCurrent()) return false;
    final revision = manager.nodeSession.subscriptionRevision;
    final snapshot = await manager.fetchAllWithStatus();
    if (!streamIsCurrent() || !snapshot.isSuccess) {
      return false;
    }
    final mailbox = manager.nodeId == mailboxBlockPubSubNode;
    final atKey = mailbox
        ? _mailboxBlockSnapshotAtKey
        : _addressBlockSnapshotAtKey;
    final idsKey = mailbox
        ? _mailboxBlockSnapshotIdsKey
        : _addressBlockSnapshotIdsKey;
    final (
      previousSnapshotAt,
      previousSnapshotIds,
    ) = await _dbOpReturning<XmppStateStore, (DateTime?, Set<String>)>((store) {
      final ids = (store.read(key: idsKey) as List?)?.cast<Object?>();
      return (
        _parseAddressBlockSnapshotAt(store.read(key: atKey)),
        _normalizeAddressBlockSyncIds(ids).where(manager.owns).toSet(),
      );
    });
    final snapshotTimestamp = DateTime.timestamp().toUtc();
    final isSnapshotComplete = snapshot.isComplete;

    final remoteItems = snapshot.items;
    final remoteByAddress = <String, AddressBlockSyncPayload>{};
    for (final item in remoteItems) {
      final normalized = _normalizeAddressBlockAddress(item.address);
      if (normalized == null || normalized.isEmpty) {
        continue;
      }
      remoteByAddress[normalized] = item;
    }
    final remoteIds = remoteByAddress.keys.toSet();

    final localItems =
        await _dbOpReturning<XmppDatabase, List<AddressBlockEntry>>(
          (db) => db.getAddressBlocks(),
        );
    final localByAddress = <String, AddressBlockEntry>{};
    for (final item in localItems) {
      final normalized = _normalizeAddressBlockAddress(item.ruleId);
      if (normalized == null || !manager.owns(normalized)) {
        continue;
      }
      localByAddress[normalized] = item;
    }
    final localSourceId = await _ensureAddressBlockSourceId();

    for (final entry in remoteByAddress.entries) {
      if (!streamIsCurrent()) return false;
      final remoteAddress = entry.key;
      final remote = entry.value;
      if (_pendingAddressBlockRetractions.contains(remoteAddress)) {
        await retractAddressBlockSync(remoteAddress);
        continue;
      }
      final local = localByAddress[remoteAddress];
      if (local == null) {
        await _applyAddressBlockStatus(
          address: remoteAddress,
          blocked: true,
          updatedAt: remote.updatedAt,
          sourceId: remote.sourceId,
          origin: anti_abuse.SyncOrigin.remote,
        );
        continue;
      }
      final decision = _resolveAddressBlockSyncDecision(
        local: local,
        remote: remote,
        localSourceId: localSourceId,
      );
      switch (decision) {
        case _AddressBlockSyncDecision.applyRemote:
          await _applyAddressBlockStatus(
            address: remoteAddress,
            blocked: true,
            updatedAt: remote.updatedAt,
            sourceId: remote.sourceId,
            origin: anti_abuse.SyncOrigin.remote,
          );
        case _AddressBlockSyncDecision.publishLocal:
          await publishAddressBlockSync(local);
        case _AddressBlockSyncDecision.skip:
          continue;
      }
    }

    for (final entry in localByAddress.entries) {
      if (!streamIsCurrent()) return false;
      final address = entry.key;
      final local = entry.value;
      if (remoteByAddress.containsKey(address) || !isSnapshotComplete) {
        continue;
      }
      final confirm = await manager.readItem(address);
      if (!streamIsCurrent() || !confirm.success) return false;
      if (confirm.item != null) continue;
      if (_shouldApplyMissingAddressBlockDeletion(
        address: address,
        localUpdatedAt: local.blockedAt,
        entrySourceId: local.sourceId,
        localSourceId: localSourceId,
        lastSnapshotAt: previousSnapshotAt,
        previousSnapshotIds: previousSnapshotIds,
      )) {
        await _applyAddressBlockStatus(
          address: address,
          blocked: false,
          updatedAt: snapshotTimestamp,
          sourceId: localSourceId,
          origin: anti_abuse.SyncOrigin.remote,
        );
        continue;
      }
      await publishAddressBlockSync(local);
    }
    if (!streamIsCurrent()) return false;
    if (isSnapshotComplete) {
      await _dbOpReturning<XmppStateStore, void>(
        (store) => store.writeAll(
          data: {
            atKey: snapshotTimestamp.toIso8601String(),
            idsKey: remoteIds.toList(growable: false),
          },
        ),
      );
    }
    if (isSnapshotComplete && stream == _bootstrapOperationEpoch) {
      manager.recordCoverage(stream, revision);
    }
    return isSnapshotComplete;
  }

  Future<void> setAddressBlockStatus({
    required String address,
    required bool blocked,
  }) async {
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final epoch = lifecycleEpoch;
    final updatedAt = DateTime.timestamp().toUtc();
    final sourceId = await _ensureAddressBlockSourceId();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    await _applyAddressBlockStatus(
      address: normalized,
      blocked: blocked,
      updatedAt: updatedAt,
      sourceId: sourceId,
      origin: anti_abuse.SyncOrigin.local,
    );
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    if (blocked) {
      await _queueAddressBlockPublish(normalized);
    } else {
      await _queueAddressBlockRetraction(normalized);
    }
    if (_canPublishAddressBlocks(epoch)) {
      fireAndForget(
        _flushPendingAddressBlockSync,
        operationName: 'BlockingService.publishSavedAddressBlock',
      );
    }
  }

  Future<bool> hasGlobalEmailBlock(String sender) =>
      _dbOpReturning<XmppDatabase, bool>(
        (db) => db.isEmailAddressBlocked(sender),
      );

  Future<List<String>> savedAddressBlocks() =>
      _dbOpReturning<XmppDatabase, List<String>>(
        (db) async => (await db.getAddressBlocks())
            .map((entry) => entry.ruleId)
            .toList(growable: false),
      );

  Future<void> clearAddressBlocks() async {
    final items = await _dbOpReturning<XmppDatabase, List<AddressBlockEntry>>(
      (db) => db.getAddressBlocks(),
    );
    for (final entry in items) {
      await setAddressBlockStatus(address: entry.ruleId, blocked: false);
    }
  }

  Stream<List<BlocklistData>> blocklistStream({
    int start = 0,
    int end = basePageItemLimit,
  }) => createPaginatedStream<BlocklistData, XmppDatabase>(
    watchFunction: (db) async => db.watchBlocklist(start: start, end: end),
    getFunction: (db) => db.getBlocklist(start: start, end: end),
  );

  final Logger _blockingLogger = Logger('BlockingService');
  final Set<String> _blockedJids = <String>{};
  StreamSubscription<List<BlocklistData>>? _blocklistSubscription;
  bool _blocklistCacheReady = false;
  int _principalBlocklistRevision = 0;
  bool _spamReportingSupportResolved = false;
  bool _spamReportingSupported = false;

  List<AddressBlockNodeManager> get _addressBlockManagers => [
    ?_connection.getManager<AddressBlockPubSubManager>(),
    ?_connection.getManager<MailboxBlockPubSubManager>(),
  ];

  String? _normalizeAddressBlockAddress(String? address) =>
      normalizedAddressValue(address);

  void _startBlocklistCache() {
    if (_blocklistSubscription != null) {
      return;
    }
    _blocklistSubscription = blocklistStream().listen(_updateBlocklistCache);
  }

  Future<void> _updateBlocklistCache(List<BlocklistData> items) async {
    final previous = Set<String>.from(_blockedJids);
    final next = <String>{
      for (final entry in items) ?normalizedBlockJid(entry.jid)?.toString(),
    };
    _blockedJids
      ..clear()
      ..addAll(next);
    _blocklistCacheReady = true;
    scheduleForegroundNotificationSnapshotPublish();
    final newlyBlocked = next.difference(previous);
    if (newlyBlocked.isEmpty) {
      return;
    }
    try {
      await _dbOp<XmppDatabase>((db) async {
        for (final jid in newlyBlocked) {
          await db.updatePresence(
            jid: jid,
            presence: Presence.unavailable,
            status: null,
          );
        }
      });
    } catch (error, stackTrace) {
      _blockingLogger.warning(
        _blockingPresenceUpdateFailureLog,
        error,
        stackTrace,
      );
    }
  }

  Future<bool> isJidBlocked(String jid) async {
    if (_blocklistCacheReady) {
      return matchingXmppBlockRules(jid).any(_blockedJids.contains);
    }
    return _dbOpReturning<XmppDatabase, bool>((db) => db.isJidBlocked(jid));
  }

  Future<bool> isXmppChatPeerBlocked({required String chatId}) async {
    final db = await database;
    final chat = await db.getChat(chatId);
    if (chat == null ||
        (chat.type != ChatType.chat && chat.type != ChatType.groupChat) ||
        !chat.defaultTransport.isXmpp) {
      return false;
    }
    final account = validatedAccountAddress(chat.accountJid);
    final peer = validatedBareAddress(chat.peerJid);
    if (account == null || peer == null) {
      throw StateError('Missing chat blocklist identity.');
    }
    return isXmppPeerBlocked(account, peer);
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    _startBlocklistCache();
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _blocklistFetchOnLoginOperationName,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _blocklistFetchOnLoginOperationName,
        run: () async {
          _blockingLogger.info('Fetching blocklist...');
          await requestBlocklist();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _addressBlockSnapshotBootstrapOperationName,
        finishAfterManualRefresh: true,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _addressBlockSnapshotBootstrapOperationName,
        run: () async {
          if (_addressBlockManagers.any(
                (manager) => !manager.coversStream(_bootstrapOperationEpoch),
              ) &&
              !await syncAddressBlockSnapshot()) {
            throw XmppSyncIncompleteException();
          }
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _addressBlockFlushPendingOperationName,
        priority: 2,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName: _addressBlockFlushPendingOperationName,
        run: () async {
          await _flushPendingAddressBlockSync();
        },
      ),
    );
    manager
      ..registerHandler<mox.StreamNegotiationsDoneEvent>((_) async {
        _spamReportingSupportResolved = false;
      })
      ..registerHandler<AddressBlockSyncUpdatedEvent>((event) async {
        await _applyAddressBlockSyncUpdate(event.payload);
      })
      ..registerHandler<AddressBlockSyncRetractedEvent>((event) async {
        await _applyAddressBlockSyncRetraction(event.address);
      })
      ..registerHandler<mox.BlocklistBlockPushEvent>((event) async {
        _principalBlocklistRevision++;
        await _dbOp<XmppDatabase>((db) => db.blockJids(event.items));
      })
      ..registerHandler<mox.BlocklistUnblockPushEvent>((event) async {
        _principalBlocklistRevision++;
        await _dbOp<XmppDatabase>((db) => db.unblockJids(event.items));
      })
      ..registerHandler<mox.BlocklistUnblockAllPushEvent>((_) async {
        _principalBlocklistRevision++;
        await _dbOp<XmppDatabase>((db) => db.deleteBlocklist());
      });
  }

  @override
  Future<void> _reset() async {
    await _blocklistSubscription?.cancel();
    _blocklistSubscription = null;
    _blockedJids.clear();
    _blocklistCacheReady = false;
    _pendingAddressBlockPublishes.clear();
    _pendingAddressBlockRetractions.clear();
    _pendingAddressBlockSyncLoaded = false;
    _addressBlockSourceId = null;
    _addressBlockPublicationQueue = AsyncQueue();
    await super._reset();
  }

  @override
  List<mox.XmppManagerBase> get featureManagers => <mox.XmppManagerBase>[
    ...super.featureManagers,
    mox.BlockingManager(),
  ];

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => <mox.XmppManagerBase>[
    ...super.pubSubFeatureManagers,
    AddressBlockPubSubManager(),
    MailboxBlockPubSubManager(),
  ];

  @override
  List<String> get discoFeatures => <String>[
    ...super.discoFeatures,
    addressBlockNotifyFeature,
    mailboxBlockNotifyFeature,
  ];

  Future<void> publishAddressBlockSync(AddressBlockEntry entry) async {
    final epoch = lifecycleEpoch;
    await _queueAddressBlockPublish(entry.ruleId);
    if (_canPublishAddressBlocks(epoch)) await _flushPendingAddressBlockSync();
  }

  Future<void> retractAddressBlockSync(String address) async {
    final epoch = lifecycleEpoch;
    await _queueAddressBlockRetraction(address);
    if (_canPublishAddressBlocks(epoch)) await _flushPendingAddressBlockSync();
  }

  Future<void> _applyAddressBlockSyncUpdate(
    AddressBlockSyncPayload payload,
  ) async {
    final epoch = lifecycleEpoch;
    await _ensurePendingAddressBlockSyncLoaded();
    if (epoch != lifecycleEpoch) return;
    if (_pendingAddressBlockRetractions.contains(payload.address)) {
      await retractAddressBlockSync(payload.address);
      return;
    }

    final localEntry = await _dbOpReturning<XmppDatabase, AddressBlockEntry?>(
      (db) => db.getAddressBlockEntry(payload.address),
    );
    if (epoch != lifecycleEpoch) return;
    if (localEntry != null) {
      final decision = _resolveAddressBlockSyncDecision(
        local: localEntry,
        remote: payload,
        localSourceId: await _ensureAddressBlockSourceId(),
      );
      if (epoch != lifecycleEpoch) return;
      switch (decision) {
        case _AddressBlockSyncDecision.applyRemote:
          await _applyAddressBlockStatus(
            address: payload.address,
            blocked: true,
            updatedAt: payload.updatedAt,
            sourceId: payload.sourceId,
            origin: anti_abuse.SyncOrigin.remote,
          );
        case _AddressBlockSyncDecision.publishLocal:
          await publishAddressBlockSync(localEntry);
        case _AddressBlockSyncDecision.skip:
          return;
      }
      return;
    }

    await _applyAddressBlockStatus(
      address: payload.address,
      blocked: true,
      updatedAt: payload.updatedAt,
      sourceId: payload.sourceId,
      origin: anti_abuse.SyncOrigin.remote,
    );
    if (epoch == lifecycleEpoch) {
      await _clearPendingAddressBlockPublish(payload.address);
    }
  }

  Future<void> _applyAddressBlockSyncRetraction(String address) async {
    final epoch = lifecycleEpoch;
    await _ensurePendingAddressBlockSyncLoaded();
    if (epoch != lifecycleEpoch) return;
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    if (_pendingAddressBlockPublishes.contains(normalized)) {
      return;
    }
    final localEntry = await _dbOpReturning<XmppDatabase, AddressBlockEntry?>(
      (db) => db.getAddressBlockEntry(normalized),
    );
    if (epoch != lifecycleEpoch) return;
    if (localEntry == null) {
      await _clearPendingAddressBlockRetraction(normalized);
      return;
    }
    final sourceId = await _ensureAddressBlockSourceId();
    if (epoch != lifecycleEpoch) return;
    await _applyAddressBlockStatus(
      address: normalized,
      blocked: false,
      updatedAt: DateTime.timestamp().toUtc(),
      sourceId: sourceId,
      origin: anti_abuse.SyncOrigin.remote,
    );
    if (epoch == lifecycleEpoch) {
      await _clearPendingAddressBlockRetraction(normalized);
    }
  }

  _AddressBlockSyncDecision _resolveAddressBlockSyncDecision({
    required AddressBlockEntry local,
    required AddressBlockSyncPayload remote,
    required String localSourceId,
  }) {
    final localUpdatedAt = local.blockedAt.toUtc();
    final remoteUpdatedAt = remote.updatedAt.toUtc();
    if (localUpdatedAt.isBefore(remoteUpdatedAt)) {
      return _AddressBlockSyncDecision.applyRemote;
    }
    if (localUpdatedAt.isAfter(remoteUpdatedAt)) {
      return _AddressBlockSyncDecision.publishLocal;
    }
    final localSource = _normalizeAddressBlockSourceId(local.sourceId);
    if (localSource == remote.sourceId) {
      return _AddressBlockSyncDecision.skip;
    }
    if (localSourceId == localSource) {
      return _AddressBlockSyncDecision.publishLocal;
    }
    return _AddressBlockSyncDecision.applyRemote;
  }

  Future<void> _applyAddressBlockStatus({
    required String address,
    required bool blocked,
    required DateTime updatedAt,
    required String sourceId,
    required anti_abuse.SyncOrigin origin,
  }) async {
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    await _dbOpReturning<XmppDatabase, void>((db) async {
      if (blocked) {
        await db.addAddressBlock(
          normalized,
          blockedAt: updatedAt,
          sourceId: sourceId,
        );
      } else {
        await db.removeAddressBlock(normalized);
      }
    });
    scheduleForegroundNotificationSnapshotPublish();
    emitAddressBlockSyncUpdate(
      anti_abuse.AddressBlockSyncUpdate(
        address: normalized,
        blocked: blocked,
        updatedAt: updatedAt,
        sourceId: sourceId,
        origin: origin,
      ),
    );
  }

  String _normalizeAddressBlockSourceId(String? sourceId) {
    final normalized = sourceId?.trim();
    if (normalized == null || normalized.isEmpty) {
      return anti_abuse.syncLegacySourceId;
    }
    return normalized;
  }

  Future<String> _ensureAddressBlockSourceId() async {
    final cached = _addressBlockSourceId;
    if (cached != null) return cached;
    return _dbOpReturning<XmppStateStore, String>((ss) async {
      final stored = (ss.read(key: _addressBlockSyncSourceKey) as String?)
          ?.trim();
      if (stored != null && stored.isNotEmpty) {
        return _addressBlockSourceId = stored;
      }
      final generated = uuid.v4();
      await ss.write(key: _addressBlockSyncSourceKey, value: generated);
      return _addressBlockSourceId = generated;
    });
  }

  Future<void> _ensurePendingAddressBlockSyncLoaded() async {
    if (_pendingAddressBlockSyncLoaded) {
      return;
    }
    await _dbOpReturning<XmppStateStore, void>((ss) {
      final rawPublishes =
          (ss.read(key: _addressBlockPendingPublishesKey) as List?)
              ?.cast<Object?>();
      final rawRetractions =
          (ss.read(key: _addressBlockPendingRetractionsKey) as List?)
              ?.cast<Object?>();
      _pendingAddressBlockPublishes
        ..clear()
        ..addAll(_normalizeAddressBlockSyncIds(rawPublishes));
      _pendingAddressBlockRetractions
        ..clear()
        ..addAll(_normalizeAddressBlockSyncIds(rawRetractions));
      _pendingAddressBlockSyncLoaded = true;
    });
  }

  DateTime? _parseAddressBlockSnapshotAt(Object? raw) {
    final value = raw?.toString().trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  Iterable<String> _normalizeAddressBlockSyncIds(List<Object?>? raw) sync* {
    if (raw == null || raw.isEmpty) {
      return;
    }
    for (final entry in raw) {
      final normalized = _normalizeAddressBlockAddress(entry?.toString());
      if (normalized == null || normalized.isEmpty) {
        continue;
      }
      yield normalized;
    }
  }

  bool _shouldApplyMissingAddressBlockDeletion({
    required String address,
    required DateTime localUpdatedAt,
    required String? entrySourceId,
    required String localSourceId,
    required DateTime? lastSnapshotAt,
    required Set<String> previousSnapshotIds,
  }) {
    if (!previousSnapshotIds.contains(address)) {
      return false;
    }
    if (_pendingAddressBlockPublishes.contains(address)) {
      return false;
    }
    final normalizedSource = _normalizeAddressBlockSourceId(entrySourceId);
    if (normalizedSource != localSourceId) {
      return true;
    }
    if (lastSnapshotAt == null) {
      return false;
    }
    return !localUpdatedAt.toUtc().isAfter(lastSnapshotAt);
  }

  Future<void> _persistPendingAddressBlockSync() async {
    if (!_pendingAddressBlockSyncLoaded) {
      return;
    }
    await _dbOp<XmppStateStore>(
      (ss) async => ss.writeAll(
        data: {
          _addressBlockPendingPublishesKey: _pendingAddressBlockPublishes
              .toList(growable: false),
          _addressBlockPendingRetractionsKey: _pendingAddressBlockRetractions
              .toList(growable: false),
        },
      ),
      awaitDatabase: true,
    );
  }

  Future<void> _queueAddressBlockPublish(String address) async {
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final epoch = lifecycleEpoch;
    await _ensurePendingAddressBlockSyncLoaded();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    _pendingAddressBlockRetractions.remove(normalized);
    _pendingAddressBlockPublishes.add(normalized);
    await _persistPendingAddressBlockSync();
  }

  Future<void> _queueAddressBlockRetraction(String address) async {
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final epoch = lifecycleEpoch;
    await _ensurePendingAddressBlockSyncLoaded();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    _pendingAddressBlockPublishes.remove(normalized);
    _pendingAddressBlockRetractions.add(normalized);
    await _persistPendingAddressBlockSync();
  }

  Future<void> _clearPendingAddressBlockPublish(String address) async {
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final epoch = lifecycleEpoch;
    await _ensurePendingAddressBlockSyncLoaded();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final removed = _pendingAddressBlockPublishes.remove(normalized);
    if (!removed) {
      return;
    }
    await _persistPendingAddressBlockSync();
  }

  Future<void> _clearPendingAddressBlockRetraction(String address) async {
    final normalized = _normalizeAddressBlockAddress(address);
    if (normalized == null || normalized.isEmpty) {
      return;
    }
    final epoch = lifecycleEpoch;
    await _ensurePendingAddressBlockSyncLoaded();
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    final removed = _pendingAddressBlockRetractions.remove(normalized);
    if (!removed) {
      return;
    }
    await _persistPendingAddressBlockSync();
  }

  bool _canPublishAddressBlocks(int epoch) =>
      epoch == lifecycleEpoch && protocolActionsReady;

  Future<void> _flushPendingAddressBlockSync() {
    final epoch = lifecycleEpoch;
    return _addressBlockPublicationQueue.run(() async {
      if (_canPublishAddressBlocks(epoch)) {
        await _publishPendingAddressBlocks(epoch);
      }
    });
  }

  Future<void> _publishPendingAddressBlocks(int epoch) async {
    await _ensurePendingAddressBlockSyncLoaded();
    if (!_canPublishAddressBlocks(epoch) ||
        _pendingAddressBlockPublishes.isEmpty &&
            _pendingAddressBlockRetractions.isEmpty) {
      return;
    }
    final support = await refreshPubSubSupport();
    final decision = decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'address block sync',
    );
    if (!_canPublishAddressBlocks(epoch) || !decision.isAllowed) {
      return;
    }
    for (final manager in _addressBlockManagers) {
      if (!_canPublishAddressBlocks(epoch)) return;
      await _publishAddressBlockNode(manager, epoch);
    }
    if (_canPublishAddressBlocks(epoch)) {
      await _persistPendingAddressBlockSync();
    }
  }

  Future<void> _publishAddressBlockNode(
    AddressBlockNodeManager manager,
    int epoch,
  ) async {
    final pendingRetractions = _pendingAddressBlockRetractions
        .where(manager.owns)
        .toList(growable: false);
    final pendingPublishes = _pendingAddressBlockPublishes
        .where(manager.owns)
        .toList(growable: false);
    if (pendingRetractions.isEmpty && pendingPublishes.isEmpty) return;
    await manager.ensureNode();
    for (final address in pendingRetractions) {
      if (!_canPublishAddressBlocks(epoch)) return;
      if (!_pendingAddressBlockRetractions.contains(address)) continue;
      final retracted = await manager.retractBlock(address);
      if (retracted && _canPublishAddressBlocks(epoch)) {
        _pendingAddressBlockRetractions.remove(address);
      }
    }

    for (final address in pendingPublishes) {
      if (!_canPublishAddressBlocks(epoch)) return;
      if (!_pendingAddressBlockPublishes.contains(address)) continue;
      final localEntry = await _dbOpReturning<XmppDatabase, AddressBlockEntry?>(
        (db) => db.getAddressBlockEntry(address),
      );
      if (!_canPublishAddressBlocks(epoch)) return;
      if (localEntry == null) {
        _pendingAddressBlockPublishes.remove(address);
        continue;
      }
      final published = await manager.publishBlock(
        AddressBlockSyncPayload(
          address: localEntry.ruleId,
          updatedAt: localEntry.blockedAt.toUtc(),
          sourceId: _normalizeAddressBlockSourceId(localEntry.sourceId),
        ),
      );
      if (published && _canPublishAddressBlocks(epoch)) {
        _pendingAddressBlockPublishes.remove(address);
      }
    }
  }

  Completer<bool>? _archiveBlocklist;

  void _releaseArchiveBlocklist() {
    final pending = _archiveBlocklist;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    _archiveBlocklist = null;
  }

  Future<bool> _archiveBlocklistReady({bool retry = false}) async {
    final pending = _archiveBlocklist;
    if (pending == null) return true;
    if (!retry || !pending.isCompleted) return pending.future;
    if (await pending.future) return true;
    if (!identical(_archiveBlocklist, pending)) {
      return _archiveBlocklist?.future ?? false;
    }
    final next = Completer<bool>();
    _archiveBlocklist = next;
    try {
      await requestBlocklist();
    } on XmppException {
      return false;
    } on TimeoutException {
      return false;
    } on SocketException {
      return false;
    }
    return next.future;
  }

  Future<void> requestBlocklist() async {
    final pending = _archiveBlocklist;
    var ready = false;
    try {
      await _refreshPrincipalBlocklist(
        lifecycleEpoch,
        _bootstrapOperationEpoch,
      );
      ready = true;
    } on XmppBlockUnsupportedException {
      ready = true;
    } finally {
      if (pending != null && !pending.isCompleted) pending.complete(ready);
    }
  }

  Future<List<String>?> _refreshPrincipalBlocklist(
    int session,
    int stream, {
    bool Function(List<String>)? confirmsChange,
  }) async {
    bool current() =>
        session == lifecycleEpoch && stream == _bootstrapOperationEpoch;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!current()) throw XmppAbortedException();
      final revision = _principalBlocklistRevision;
      final snapshot = await _connection.requestBlocklist();
      if (!current()) throw XmppAbortedException();
      if (snapshot == null) return null;
      XmppException saveFailure() =>
          current() && (confirmsChange == null || confirmsChange(snapshot))
          ? XmppBlockSaveException()
          : XmppBlockUnconfirmedException();
      final saved = await _dbOpReturning<XmppDatabase, bool>((db) async {
        if (!current()) throw XmppAbortedException();
        if (revision != _principalBlocklistRevision) return false;
        _principalBlocklistRevision++;
        try {
          await db.replaceBlocklist(snapshot);
        } on SqliteException {
          throw saveFailure();
        } on DriftRemoteException {
          throw saveFailure();
        }
        return true;
      });
      if (!current()) throw XmppAbortedException();
      if (saved) return snapshot;
    }
    throw XmppBlockUnconfirmedException();
  }

  Future<void> _changePrincipalBlock({
    required Future<void> Function() change,
    required bool Function(List<String>) confirmed,
  }) async {
    final session = lifecycleEpoch;
    final stream = _bootstrapOperationEpoch;
    try {
      await change();
    } on XmppBlockUnconfirmedException {
      if (session != lifecycleEpoch || stream != _bootstrapOperationEpoch) {
        rethrow;
      }
      try {
        final snapshot = await _refreshPrincipalBlocklist(
          session,
          stream,
          confirmsChange: confirmed,
        );
        if (snapshot != null && confirmed(snapshot)) return;
      } on TimeoutException {
        throw XmppBlockUnconfirmedException();
      } on SocketException {
        throw XmppBlockUnconfirmedException();
      } on XmppBlockSaveException {
        rethrow;
      } on XmppAbortedException {
        throw XmppBlockUnconfirmedException();
      } on XmppBlocklistException {
        throw XmppBlockUnconfirmedException();
      }
      rethrow;
    }
  }

  Future<bool> _isBlockedInboundSender(
    mox.MessageEvent event,
    String? accountJid,
  ) async {
    if (accountJid == null) throw XmppAbortedException();
    final from = event.from;
    if (sameBareAddress(from.toBare().toString(), accountJid)) return false;
    final sender = from.toString();
    if (accountJid == _principalXmppAccountJidForAction()) {
      if (event.isFromMAM) {
        return _dbOpReturning<XmppDatabase, bool>(
          (db) => db.isJidBlocked(sender),
        );
      }
      return isJidBlocked(sender);
    }
    return linkedBlockingManager(accountJid)?.blocksIncomingPeer(sender) ==
        true;
  }

  Future<bool> isXmppPeerBlocked(String accountJid, String peerJid) async {
    if (accountJid == _principalXmppAccountJidForAction()) {
      return isJidBlocked(peerJid);
    }
    final manager = linkedBlockingManager(accountJid);
    if (manager != null && manager.ready) {
      return manager.blocksIncomingPeer(peerJid);
    }
    return _dbOpReturning<XmppDatabase, bool>(
      (db) => db.isLinkedXmppPeerBlocked(accountJid, peerJid),
    );
  }

  @override
  LinkedXmppBlockingManager? linkedBlockingManager(String accountJid) =>
      accountJid == myJid
      ? null
      : _connectionForAccount(
          accountJid,
        )?.getManagerById<LinkedXmppBlockingManager>(mox.blockingManager);

  Future<void> unblockLinkedAccountPeers(
    String accountJid,
    Set<String> jids,
  ) async {
    final manager = linkedBlockingManager(accountJid);
    if (manager == null) throw XmppBlockUnavailableException();
    await manager.setItemsBlocked(jids, blocked: false);
  }

  Future<void> blockAccountPeer({
    required String accountJid,
    required String jid,
    bool refreshFirst = false,
  }) async {
    final epoch = lifecycleEpoch;
    final principal = _principalXmppAccountJidForAction();
    if (!MessageTransport.xmpp.acceptsRecipientAddress(jid) ||
        sameBareAddress(accountJid, jid)) {
      throw XmppBlockUnsupportedException();
    }
    if (refreshFirst) {
      try {
        if (accountJid == principal) {
          bool covers(List<String> rules) =>
              matchingXmppBlockRules(jid).any(rules.contains);
          final snapshot = await _refreshPrincipalBlocklist(
            epoch,
            _bootstrapOperationEpoch,
            confirmsChange: covers,
          );
          if (snapshot == null) throw XmppBlockUnconfirmedException();
          if (covers(snapshot)) return;
        } else {
          final manager = linkedBlockingManager(accountJid);
          if (manager == null) throw XmppBlockUnavailableException();
          await manager.refresh();
          if (!manager.ready) throw XmppBlockUnavailableException();
          if (manager.blocksIncomingPeer(jid)) return;
        }
      } on TimeoutException {
        throw XmppBlockUnconfirmedException();
      } on SocketException {
        throw XmppBlockUnconfirmedException();
      }
    } else if (await isXmppPeerBlocked(accountJid, jid)) {
      return;
    }
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    if (accountJid == principal) {
      await block(jid: jid);
      return;
    }
    final manager = linkedBlockingManager(accountJid);
    if (manager == null) throw XmppBlockUnavailableException();
    await manager.setBlocked(jid, blocked: true);
  }

  Future<void> unblockAccountAddress({
    required String accountJid,
    required String jid,
    required bool refreshFirst,
  }) async {
    final epoch = lifecycleEpoch;
    final peer = normalizedBlockJid(jid);
    if (peer == null || peer.local.isEmpty || peer.resource.isNotEmpty) {
      throw XmppBlockUnsupportedException();
    }
    final bool domainBlocked;
    final bool hasAddressRule;
    try {
      if (accountJid == _principalXmppAccountJidForAction()) {
        if (!protocolActionsReady) throw XmppBlockUnavailableException();
        final rules = await _refreshPrincipalBlocklist(
          epoch,
          _bootstrapOperationEpoch,
          confirmsChange: (snapshot) => !snapshot.contains(jid),
        );
        if (rules == null) throw XmppBlockUnconfirmedException();
        domainBlocked = rules.contains(peer.domain);
        hasAddressRule = rules.contains(jid);
      } else {
        final manager = linkedBlockingManager(accountJid);
        if (manager == null) throw XmppBlockUnavailableException();
        if (refreshFirst) await manager.refresh();
        if (!manager.ready) throw XmppBlockUnavailableException();
        domainBlocked = manager.blocksIncomingPeer(peer.domain);
        hasAddressRule = manager._jids.contains(jid);
      }
    } on TimeoutException {
      throw XmppBlockUnconfirmedException();
    } on SocketException {
      throw XmppBlockUnconfirmedException();
    }
    if (epoch != lifecycleEpoch) throw XmppAbortedException();
    if (hasAddressRule) {
      await unblockAccountPeer(accountJid: accountJid, jid: jid);
    }
    if (domainBlocked) throw XmppBlockDomainCoveredException(peer.domain);
  }

  Future<void> unblockAccountPeer({
    required String accountJid,
    required String jid,
  }) async {
    if (accountJid == _principalXmppAccountJidForAction()) {
      await unblock(jid: jid);
      return;
    }
    final manager = linkedBlockingManager(accountJid);
    if (manager == null) throw XmppBlockUnavailableException();
    await manager.setBlocked(jid, blocked: false);
  }

  Future<void> block({required String jid}) async {
    final target = normalizedBlockJid(jid)?.toString();
    if (target == null) throw XmppBlockUnsupportedException();
    _blockingLogger.info('Requesting to block $target...');
    await _changePrincipalBlock(
      change: () => _connection.block(target),
      confirmed: (rules) => rules.contains(target),
    );
  }

  Future<bool> blockXmppChatPeer({required String chatId}) async {
    return _setXmppChatBlocked(chatId, blocked: true);
  }

  Future<void> blockAndReport({
    required String jid,
    required SpamReportReason reason,
    String? reportText,
    List<SpamReportStanzaId> stanzaIds = const <SpamReportStanzaId>[],
  }) async {
    final normalized = jid.trim();
    if (normalized.isEmpty) return;
    final manager = _connection.getManager<mox.BlockingManager>();
    if (manager == null) {
      throw XmppBlockUnsupportedException();
    }
    if (!await _ensureSpamReportingSupport()) {
      throw XmppSpamReportUnsupportedException();
    }
    final reportChildren = <mox.XMLNode>[
      for (final stanzaId in stanzaIds)
        if (stanzaId.by.trim().isNotEmpty && stanzaId.id.trim().isNotEmpty)
          stanzaId.toXml(),
      if (reportText != null && reportText.trim().isNotEmpty)
        mox.XMLNode(tag: _reportTextTag, text: (reportText.trim())),
    ];
    final reportNode = mox.XMLNode.xmlns(
      tag: _reportTag,
      xmlns: _reportingXmlns,
      attributes: {_reportReasonAttr: reason.urn},
      children: reportChildren,
    );
    final blockNode = mox.XMLNode.xmlns(
      tag: _blockTag,
      xmlns: _blockingXmlns,
      children: [
        mox.XMLNode(
          tag: _blockItemTag,
          attributes: {_blockingJidAttr: normalized},
          children: [reportNode],
        ),
      ],
    );
    if (await _connection.getConnectionState() != ConnectionState.connected) {
      throw XmppBlocklistException();
    }
    try {
      await _sendBlockIq(
        _connection.sendStanza,
        mox.Stanza.iq(type: _blockingIqTypeSet, children: [blockNode]),
      );
    } on TimeoutException {
      throw XmppBlockUnconfirmedException();
    } on SocketException {
      throw XmppBlockUnconfirmedException();
    } on XmppBlocklistException {
      throw XmppSpamReportException();
    }
  }

  Future<void> unblock({required String jid}) async {
    final target = normalizedBlockJid(jid)?.toString();
    if (target == null) throw XmppBlockUnsupportedException();
    _blockingLogger.info('Requesting to unblock $target...');
    await _changePrincipalBlock(
      change: () => _connection.unblock(target),
      confirmed: (rules) => !rules.contains(target),
    );
  }

  Future<bool> unblockXmppChatPeer({required String chatId}) async {
    return _setXmppChatBlocked(chatId, blocked: false);
  }

  Future<bool> _setXmppChatBlocked(
    String chatId, {
    required bool blocked,
  }) async {
    final epoch = lifecycleEpoch;
    final chat = await (await database).getChat(chatId);
    if (epoch != lifecycleEpoch ||
        chat == null ||
        chat.chatId != chatId ||
        !chat.defaultTransport.isXmpp ||
        !_isBlocklistCandidate(chat)) {
      return false;
    }
    final peer = normalizedBlockJid(chat.peerJid!);
    if (peer == null) return false;
    if (peer.local.isNotEmpty &&
        await isXmppPeerBlocked(chat.accountJid!, peer.domain)) {
      return false;
    }
    if (epoch != lifecycleEpoch) return false;
    if (chat.accountJid == myJid) {
      if (blocked) {
        await block(jid: chat.peerJid!);
      } else {
        await unblock(jid: chat.peerJid!);
      }
    } else {
      final manager = linkedBlockingManager(chat.accountJid!);
      if (manager == null) return false;
      await manager.setBlocked(chat.peerJid!, blocked: blocked);
    }
    return true;
  }

  Future<void> unblockAll() async {
    _blockingLogger.info('Requesting to unblock all...');
    await _changePrincipalBlock(
      change: _connection.unblockAll,
      confirmed: (rules) => rules.isEmpty,
    );
  }

  Future<bool> _ensureSpamReportingSupport() async {
    if (_spamReportingSupportResolved) {
      return _spamReportingSupported;
    }
    _spamReportingSupportResolved = true;
    _spamReportingSupported = true;
    return true;
  }
}
