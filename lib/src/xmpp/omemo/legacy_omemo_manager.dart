// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class LegacyOmemoEncryptionData implements mox.StanzaHandlerExtension {
  const LegacyOmemoEncryptionData({this.protectAction = false});

  final bool protectAction;
}

final class LegacyOmemoTransmissionData implements mox.StanzaHandlerExtension {
  mox.Stanza? transmittedStanza;
}

final class LegacyOmemoData implements mox.StanzaHandlerExtension {
  const LegacyOmemoData({
    required this.sender,
    required this.fingerprint,
    required this.trust,
  });

  final LegacyOmemoDeviceAddress sender;
  final String fingerprint;
  final LegacyOmemoTrust trust;
}

final class LegacyOmemoPublicationChangedEvent extends mox.XmppEvent {
  LegacyOmemoPublicationChangedEvent(this.manager, this.streamRevision);

  final LegacyOmemoManager manager;
  final int streamRevision;
}

final class LegacyOmemoManager extends mox.XmppManagerBase {
  LegacyOmemoManager({
    LegacyOmemoEngine? engine,
    required this.fallbackBody,
    required this.isMucJid,
    required this.canAutomaticallyRepair,
  }) : _initializedEngine = engine,
       super(managerId);

  static const String managerId = 'axi.omemo.legacy';

  LegacyOmemoEngine? _initializedEngine;
  final String fallbackBody;
  final bool Function(String jid) isMucJid;
  final Future<bool> Function(String accountJid, String peerJid)
  canAutomaticallyRepair;
  final LegacyOmemoCodec _codec = const LegacyOmemoCodec();
  final LegacyOmemoPepCodec _pepCodec = const LegacyOmemoPepCodec();
  final Set<String> _refreshedDeviceLists = <String>{};
  final Map<LegacyOmemoDeviceAddress, Future<bool>> _sessionPreparations =
      <LegacyOmemoDeviceAddress, Future<bool>>{};
  final Map<
    LegacyOmemoDeviceAddress,
    ({String? fingerprint, Future<void> work})
  >
  _repairs = {};
  final Set<LegacyOmemoDeviceAddress> _automaticRepairAttempts = {};
  final Map<String, Set<LegacyOmemoDeviceAddress>> _postponedRepairs = {};
  final AsyncQueue _publicationQueue = AsyncQueue();
  final Set<Completer<void>> _pepRequestAbortWaiters = <Completer<void>>{};
  ({int streamRevision, Future<void> operation, LegacyOmemoException? failure})?
  _ownDevicePublication;
  ({int streamRevision, LegacyOmemoDeviceList deviceList})?
  _pendingOwnDeviceListReconciliation;
  int? _ownDeviceReadyStreamRevision;
  ({int streamRevision, Future<void> operation})? _scheduledBundlePublication;
  int _bundleRevision = 0;
  int _publishedBundleRevision = 0;
  int _streamRevision = 0;
  int? _activePepStreamRevision;

  static const Duration _bundlePublicationCoalescingDelay = Duration(
    seconds: 1,
  );
  static const Duration _pepRequestTimeout = Duration(seconds: 30);
  static const Duration _publicationTimeout = Duration(minutes: 2);
  static const int _publicationMaximumAttempts = 3;
  final Object _publicationClockKey = Object();
  static const Duration _preparationTimeout = Duration(minutes: 1);
  final Object _preparationClockKey = Object();

  bool get ownDeviceReady =>
      _activePepStreamRevision != null &&
      _ownDeviceReadyStreamRevision == _activePepStreamRevision;

  bool isCurrentPublicationStream(int streamRevision) =>
      _isCurrentPepStream(streamRevision);

  Future<void> retryOwnDevicePublication() async {
    final streamRevision = _currentPepStreamRevision();
    final pending = _ownDevicePublication;
    if (pending?.streamRevision == streamRevision && pending!.failure != null) {
      final reconciliation = _pendingOwnDeviceListReconciliation;
      _ownDevicePublication = null;
      await _startOwnDevicePublication(
        streamRevision: streamRevision,
        skipWhenReady: false,
        retainFailure: true,
        operation: (revision) =>
            _publishOwnDeviceWithRecovery(pepStreamRevision: revision),
      );
      if (_pendingOwnDeviceListReconciliation == reconciliation) {
        _pendingOwnDeviceListReconciliation = null;
      }
    }
    await _requireOwnDeviceReady();
  }

  Future<T> _withPublicationAccess<T>(
    Future<T> Function(int streamRevision) operation,
  ) async {
    final streamRevision = _currentPepStreamRevision();
    return _publicationQueue.run(() async {
      _requirePepStream(streamRevision);
      final result = await operation(streamRevision);
      _requirePepStream(streamRevision);
      return result;
    });
  }

  bool get isInitialized => _initializedEngine != null;

  LegacyOmemoEngine get engine => _engine;

  LegacyOmemoEngine get _engine {
    final engine = _initializedEngine;
    if (engine == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.missingSession);
    }
    return engine;
  }

  void initialize(LegacyOmemoEngine engine) {
    final initialized = _initializedEngine;
    if (initialized != null && initialized != engine) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    _initializedEngine = engine;
  }

  @override
  List<String> getDiscoFeatures() => const <String>[
    LegacyOmemoPepCodec.deviceListNotifyFeature,
  ];

  @override
  List<mox.StanzaHandler> getIncomingPreStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'message',
      callback: _onIncomingMessage,
      priority: -99,
    ),
  ];

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'message',
      callback: _onOutgoingMessage,
      priority: 100,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.StreamNegotiationsDoneEvent) {
      _abortPepStream();
      _streamRevision += 1;
      _activePepStreamRevision = _streamRevision;
      _clearOwnDevicePublicationState();
      _refreshedDeviceLists.clear();
      _automaticRepairAttempts.clear();
      _postponedRepairs.clear();
      if (_bundleRevision > _publishedBundleRevision) {
        _scheduleBundlePublication();
      }
    }
    if (event is mox.ConnectionStateChangedEvent &&
        event.state != mox.XmppConnectionState.connected &&
        _activePepStreamRevision != null) {
      _abortPepStream();
      _postponedRepairs.clear();
      _clearOwnDevicePublicationState();
    }
    if (event is mox.MAMQueryCompleteEvent) {
      final queryId = event.queryId;
      if (queryId != null) finishArchiveQuery(queryId);
    }
    if (event is mox.PubSubNotificationEvent &&
        event.item.node == LegacyOmemoPepCodec.deviceListNode &&
        event.item.payload != null) {
      await _applyDeviceListNotification(event);
    }
  }

  void beginArchiveQuery(String queryId) {
    _postponedRepairs.putIfAbsent(queryId, () => {});
  }

  void finishArchiveQuery(String queryId) {
    final postponed = _postponedRepairs.remove(queryId);
    if (postponed == null) return;
    for (final address in postponed) {
      unawaited(_automaticallyRepair(address));
    }
  }

  Future<void> _applyDeviceListNotification(
    mox.PubSubNotificationEvent event,
  ) async {
    if (!mox.JID.isValidJID(event.from)) return;
    final fromJid = mox.JID.fromString(event.from);
    if (fromJid != fromJid.toBare()) return;
    final from = fromJid.toString();
    final streamRevision = _activePepStreamRevision;
    if (streamRevision == null) return;
    late final LegacyOmemoDeviceList deviceList;
    try {
      deviceList = _pepCodec.decodeDeviceList(event.item.payload!);
    } on LegacyOmemoException catch (error, stackTrace) {
      logger.warning(
        'Ignoring invalid legacy OMEMO device-list event.',
        error,
        stackTrace,
      );
      return;
    }
    await _engine.applyDeviceList(bareJid: from, deviceList: deviceList);
    if (!_isCurrentPepStream(streamRevision)) {
      _refreshedDeviceLists.remove(from);
      return;
    }
    _refreshedDeviceLists.add(from);
    if (sameBareAddress(from, _engine.accountJid)) {
      if (await _engine.ownDeviceRetirementPending()) {
        await retireOwnDevice(publishedDeviceList: deviceList);
      } else if (_engine.shouldReannounceOwnDevice(deviceList)) {
        await ensureOwnDevicePublished(publishedDeviceList: deviceList);
      }
    }
  }

  Future<LegacyOmemoDeviceList> fetchDeviceList(
    String bareJid, {
    bool allowMissing = false,
  }) => _fetchDeviceListWithActivity(bareJid, allowMissing: allowMissing);

  Future<LegacyOmemoDeviceList> _fetchDeviceListWithActivity(
    String bareJid, {
    required bool allowMissing,
    int? pepStreamRevision,
  }) => _runWithActivity(
    mox.OmemoActivityOperation.fetchDeviceList,
    () => _fetchDeviceList(
      bareJid,
      allowMissing: allowMissing,
      pepStreamRevision: pepStreamRevision,
    ),
    jid: bareJid,
  );

  Future<LegacyOmemoDeviceList> _fetchDeviceList(
    String bareJid, {
    required bool allowMissing,
    int? pepStreamRevision,
  }) async {
    final streamRevision = pepStreamRevision ?? _currentPepStreamRevision();
    final jid = mox.JID.fromString(_normalizedLegacyOmemoManagerJid(bareJid));
    late final moxlib.Result<mox.PubSubError, List<mox.PubSubItem>> result;
    try {
      result = await _awaitPepRequest(
        () => _pubSubManager().getItems(
          jid,
          LegacyOmemoPepCodec.deviceListNode,
          maxItems: 1,
        ),
        streamRevision: streamRevision,
      );
    } on LegacyOmemoException catch (error) {
      if (allowMissing || error.failure != LegacyOmemoFailure.pepUnavailable) {
        rethrow;
      }
      throw LegacyOmemoException(
        LegacyOmemoFailure.recipientKeyUnavailable,
        cause: error,
      );
    }
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      final bool itemIsMissing =
          error is mox.ItemNotFoundError || error is mox.NoItemReturnedError;
      if (allowMissing && itemIsMissing) {
        final deviceList = await _rememberDeviceList(
          jid.toBare().toString(),
          LegacyOmemoDeviceList(const <int>[]),
          streamRevision,
        );
        return deviceList;
      }
      if (!allowMissing && itemIsMissing) {
        throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
      }
      throw LegacyOmemoException(
        allowMissing
            ? LegacyOmemoFailure.pepUnavailable
            : LegacyOmemoFailure.recipientKeyUnavailable,
        cause: error,
      );
    }
    final items = result.get<List<mox.PubSubItem>>();
    if (items.isNotEmpty && items.first.payload == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
    if (items.isEmpty) {
      if (allowMissing) {
        final deviceList = await _rememberDeviceList(
          jid.toBare().toString(),
          LegacyOmemoDeviceList(const <int>[]),
          streamRevision,
        );
        return deviceList;
      }
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }
    final deviceList = _pepCodec.decodeDeviceList(items.first.payload!);
    final remembered = await _rememberDeviceList(
      jid.toBare().toString(),
      deviceList,
      streamRevision,
    );
    return remembered;
  }

  Future<LegacyOmemoDeviceList> _rememberDeviceList(
    String bareJid,
    LegacyOmemoDeviceList deviceList,
    int streamRevision,
  ) async {
    await _engine.applyDeviceList(bareJid: bareJid, deviceList: deviceList);
    if (!_isCurrentPepStream(streamRevision)) {
      _refreshedDeviceLists.remove(bareJid);
      throw const LegacyOmemoException(LegacyOmemoFailure.cancelled);
    }
    _refreshedDeviceLists.add(bareJid);
    return deviceList;
  }

  Future<LegacyOmemoDeviceList> _deviceListForRecipients(
    String bareJid, {
    bool allowMissing = false,
  }) async {
    final normalizedJid = _normalizedLegacyOmemoManagerJid(bareJid);
    if (_refreshedDeviceLists.contains(normalizedJid)) {
      final cached = await _engine.cachedDeviceList(normalizedJid);
      if (cached != null) {
        cached.requireSupportedSize();
        return cached;
      }
    }
    final devices = await fetchDeviceList(
      normalizedJid,
      allowMissing: allowMissing,
    );
    devices.requireSupportedSize();
    return devices;
  }

  Future<void> ensureOwnDevicePublished({
    LegacyOmemoDeviceList? publishedDeviceList,
  }) => _requireOwnDeviceReady(publishedDeviceList: publishedDeviceList);

  Future<void> requireOwnDeviceReady() async {
    final streamRevision = _currentPepStreamRevision();
    final retirementPending = await _engine.ownDeviceRetirementPending();
    _requirePepStream(streamRevision);
    if (!retirementPending && _ownDeviceReadyStreamRevision == streamRevision) {
      return;
    }
    await _requireOwnDeviceReady();
  }

  Future<void> _requireOwnDeviceReady({
    LegacyOmemoDeviceList? publishedDeviceList,
  }) async {
    final streamRevision = _currentPepStreamRevision();
    final requiredBundleRevision = _bundleRevision;
    if (publishedDeviceList != null) {
      _pendingOwnDeviceListReconciliation = (
        streamRevision: streamRevision,
        deviceList: publishedDeviceList,
      );
    }

    while (true) {
      _requirePepStream(streamRevision);
      final pending = _ownDevicePublication;
      if (pending?.streamRevision == streamRevision) {
        await pending!.operation;
        continue;
      }

      final reconciliation = _pendingOwnDeviceListReconciliation;
      final deviceList = reconciliation?.streamRevision == streamRevision
          ? reconciliation!.deviceList
          : null;
      if (deviceList == null &&
          _ownDeviceReadyStreamRevision == streamRevision &&
          requiredBundleRevision <= _publishedBundleRevision) {
        return;
      }

      await _startOwnDevicePublication(
        streamRevision: streamRevision,
        skipWhenReady: deviceList == null,
        retainFailure: true,
        operation: (streamRevision) => _publishOwnDeviceWithRecovery(
          publishedDeviceList: deviceList,
          pepStreamRevision: streamRevision,
        ),
      );

      final latest = _pendingOwnDeviceListReconciliation;
      if (deviceList != null &&
          latest?.streamRevision == streamRevision &&
          identical(latest!.deviceList, deviceList)) {
        _pendingOwnDeviceListReconciliation = null;
      }
    }
  }

  Future<void> _startOwnDevicePublication({
    required int streamRevision,
    required bool skipWhenReady,
    bool retainFailure = false,
    required Future<void> Function(int streamRevision) operation,
  }) {
    late final Future<void> publication;
    publication = () async {
      try {
        await _publicationQueue.run(() async {
          _requirePepStream(streamRevision);
          if (skipWhenReady &&
              _ownDeviceReadyStreamRevision == streamRevision &&
              _bundleRevision <= _publishedBundleRevision) {
            return;
          }
          await operation(streamRevision);
          _requirePepStream(streamRevision);
          if (identical(_ownDevicePublication?.operation, publication)) {
            _ownDeviceReadyStreamRevision = streamRevision;
            getAttributes().sendEvent(
              LegacyOmemoPublicationChangedEvent(this, streamRevision),
            );
          }
        });
      } on LegacyOmemoException catch (error) {
        if (_isCurrentPepStream(streamRevision) &&
            identical(_ownDevicePublication?.operation, publication)) {
          if (error.failure != LegacyOmemoFailure.cancelled) {
            if (retainFailure) {
              _ownDevicePublication = (
                streamRevision: streamRevision,
                operation: publication,
                failure: error,
              );
            }
            getAttributes().sendEvent(
              LegacyOmemoPublicationChangedEvent(this, streamRevision),
            );
          }
        }
        rethrow;
      } finally {
        if (identical(_ownDevicePublication?.operation, publication) &&
            _ownDevicePublication?.failure == null) {
          _ownDevicePublication = null;
        }
      }
    }();
    _ownDevicePublication = (
      streamRevision: streamRevision,
      operation: publication,
      failure: null,
    );
    return publication;
  }

  Future<void> _publishOwnDeviceWithRecovery({
    LegacyOmemoDeviceList? publishedDeviceList,
    required int pepStreamRevision,
  }) => _runWithActivity(
    mox.OmemoActivityOperation.publishDeviceBundle,
    () => runZoned(() async {
      var retryDelay = _bundlePublicationCoalescingDelay;
      for (var attempt = 1; ; attempt += 1) {
        _requirePepStream(pepStreamRevision);
        _publicationTimeRemaining;
        try {
          await _ensureOwnDevicePublished(
            publishedDeviceList: attempt == 1 ? publishedDeviceList : null,
            pepStreamRevision: pepStreamRevision,
          );
          _publicationTimeRemaining;
          return;
        } on LegacyOmemoException catch (error, stackTrace) {
          if (error.failure == LegacyOmemoFailure.cancelled) rethrow;
          if (attempt >= _publicationMaximumAttempts ||
              !_canRetryPublication(error)) {
            logger.warning(
              'Legacy OMEMO device publication failed.',
              error,
              stackTrace,
            );
            rethrow;
          }
          logger.fine(
            'Retrying legacy OMEMO device publication after attempt $attempt.',
            error,
            stackTrace,
          );
          if (!await _waitForPepRetry(
            retryDelay,
            streamRevision: pepStreamRevision,
          )) {
            throw const LegacyOmemoException(LegacyOmemoFailure.cancelled);
          }
          retryDelay *= 2;
        }
      }
    }, zoneValues: {_publicationClockKey: Stopwatch()..start()}),
    jid: _engine.accountJid,
    deviceId: _engine.deviceId,
    retryable: true,
  );

  bool _canRetryPublication(LegacyOmemoException error) =>
      error.failure == LegacyOmemoFailure.pepUnavailable &&
      (error.cause is TimeoutException ||
          error.cause is SocketException ||
          error.cause is mox.UnknownPubSubError);

  Duration? get _publicationTimeRemaining {
    final clock = Zone.current[_publicationClockKey] as Stopwatch?;
    if (clock == null) return null;
    final remaining = _publicationTimeout - clock.elapsed;
    if (remaining <= Duration.zero) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: TimeoutException(
          'Legacy OMEMO device publication timed out.',
          _publicationTimeout,
        ),
      );
    }
    return remaining;
  }

  Future<void> _ensureOwnDevicePublished({
    LegacyOmemoDeviceList? publishedDeviceList,
    required int pepStreamRevision,
  }) async {
    final ownJid = mox.JID.fromString(_engine.accountJid);
    final published =
        publishedDeviceList ??
        await _fetchDeviceListWithActivity(
          _engine.accountJid,
          allowMissing: true,
          pepStreamRevision: pepStreamRevision,
        );
    if (await _engine.ownDeviceRetirementPending()) {
      await _retireOwnDevice(
        publishedDeviceList: published,
        pepStreamRevision: pepStreamRevision,
      );
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    if (!_engine.ownDevicePublicationClaimed &&
        published.deviceIds.contains(_engine.deviceId)) {
      await _engine.replaceUnpublishedDevice(
        reservedDeviceIds: published.deviceIds,
      );
    }
    await _publishCurrentBundle(pepStreamRevision);
    await _engine.claimOwnDevicePublication();
    final deviceList = _engine.deviceListForPublication(
      published,
      await _engine.pendingDeviceRemovalIds(),
    );
    await _publishOwnDeviceList(
      ownJid: ownJid,
      deviceList: deviceList,
      pepStreamRevision: pepStreamRevision,
    );
    await _engine.applyDeviceList(
      bareJid: _engine.accountJid,
      deviceList: deviceList,
    );
    for (final deviceId in await _engine.pendingDeviceRemovalIds()) {
      if (deviceId != _engine.deviceId) {
        await _retractOwnBundle(deviceId, pepStreamRevision);
      }
    }
    await _engine.completeDeviceListPublication();
  }

  Future<void> retireOwnDevice({LegacyOmemoDeviceList? publishedDeviceList}) {
    _clearOwnDevicePublicationState();
    return _withPublicationAccess(
      (streamRevision) => _retireOwnDevice(
        publishedDeviceList: publishedDeviceList,
        pepStreamRevision: streamRevision,
      ),
    );
  }

  Future<void> _retireOwnDevice({
    LegacyOmemoDeviceList? publishedDeviceList,
    required int pepStreamRevision,
  }) async {
    await _engine.beginOwnDeviceRetirement();
    final ownJid = mox.JID.fromString(_engine.accountJid);
    final published =
        publishedDeviceList ??
        await _fetchDeviceListWithActivity(
          _engine.accountJid,
          allowMissing: true,
          pepStreamRevision: pepStreamRevision,
        );
    final deviceList = _engine.deviceListForPublication(
      published,
      await _engine.pendingDeviceRemovalIds(),
    );
    await _publishOwnDeviceList(
      ownJid: ownJid,
      deviceList: deviceList,
      pepStreamRevision: pepStreamRevision,
    );
    await _engine.applyDeviceList(
      bareJid: _engine.accountJid,
      deviceList: deviceList,
    );

    await _retractOwnBundle(_engine.deviceId, pepStreamRevision);
  }

  Future<void> _retractOwnBundle(int deviceId, int pepStreamRevision) =>
      _runWithActivity(
        mox.OmemoActivityOperation.publishDeviceBundle,
        () async {
          final result = await _awaitPepRequest(
            () => _pubSubManager().retract(
              mox.JID.fromString(_engine.accountJid),
              _pepCodec.bundleNode(deviceId),
              LegacyOmemoPepCodec.currentItemId,
            ),
            streamRevision: pepStreamRevision,
          );
          if (result.isType<mox.PubSubError>() &&
              result.get<mox.PubSubError>() is! mox.ItemNotFoundError) {
            throw LegacyOmemoException(
              LegacyOmemoFailure.pepUnavailable,
              cause: result.get<mox.PubSubError>(),
            );
          }
        },
        jid: _engine.accountJid,
        deviceId: deviceId,
      );

  Future<void> _publishOwnDeviceList({
    required mox.JID ownJid,
    required LegacyOmemoDeviceList deviceList,
    required int pepStreamRevision,
  }) => _runWithActivity(
    mox.OmemoActivityOperation.publishDeviceBundle,
    () => _ensureOwnPepItem(
      pubSubManager: _pubSubManager(),
      ownJid: ownJid,
      node: LegacyOmemoPepCodec.deviceListNode,
      payload: _pepCodec.encodeDeviceList(deviceList),
      pepStreamRevision: pepStreamRevision,
      readBackMatches: (payload) => setEquals(
        _pepCodec.decodeDeviceList(payload).deviceIds,
        deviceList.deviceIds,
      ),
    ),
    jid: _engine.accountJid,
    deviceId: _engine.deviceId,
  );

  Future<void> prepareSessions(String peerJid) async {
    final normalizedPeerJid = _normalizedLegacyOmemoManagerJid(peerJid);
    await _recipientsFor(normalizedPeerJid);
  }

  Future<void> refreshTrust(
    String peerJid, {
    bool refresh = false,
  }) => _withPreparationDeadline(() async {
    for (final jid in <String>{
      _normalizedLegacyOmemoManagerJid(peerJid),
      _engine.accountJid,
    }) {
      final devices = refresh
          ? await fetchDeviceList(jid, allowMissing: true)
          : await _deviceListForRecipients(jid, allowMissing: true);
      devices.requireSupportedSize();
      for (final deviceId in devices.deviceIds) {
        _checkPreparationActive();
        if (jid == _engine.accountJid && deviceId == _engine.deviceId) continue;
        final address = LegacyOmemoDeviceAddress(jid: jid, deviceId: deviceId);
        try {
          if (refresh) {
            final bundle = await _fetchBundle(address);
            if (bundle == null) continue;
            final trust = await _engine.trustFor(address);
            if (trust == null ||
                trust.fingerprint != bundle.identityFingerprint) {
              await _engine.buildSession(
                address: address,
                bundle: bundle,
                rebuild: true,
                checkActive: _checkPreparationActive,
              );
              continue;
            }
          }
          await _prepareRecipientSession(address);
        } on LegacyOmemoException catch (error, stackTrace) {
          if (error.failure != LegacyOmemoFailure.invalidBundle) rethrow;
          logger.warning(
            'Skipping a legacy OMEMO device with an invalid bundle.',
            error,
            stackTrace,
          );
        }
      }
    }
  });

  Future<void> setTrust({
    required LegacyOmemoDeviceAddress address,
    required String expectedFingerprint,
    required LegacyOmemoTrustLevel level,
  }) async {
    await _engine.setTrust(
      address: address,
      expectedFingerprint: expectedFingerprint,
      level: level,
    );
  }

  Future<void> setLabel({
    required LegacyOmemoDeviceAddress address,
    required String expectedFingerprint,
    required String? label,
  }) => _engine.setLabel(
    address: address,
    expectedFingerprint: expectedFingerprint,
    label: label,
  );

  Future<void> repairSession(
    LegacyOmemoDeviceAddress address, {
    String? expectedFingerprint,
  }) async {
    final pending = _repairs[address];
    if (pending != null) {
      if (expectedFingerprint != null &&
          pending.fingerprint != null &&
          pending.fingerprint != expectedFingerprint) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.staleFingerprint,
          address: address,
        );
      }
      await pending.work;
      if (expectedFingerprint != null) {
        final trust = await _engine.trustFor(address);
        if (trust?.fingerprint != expectedFingerprint) {
          throw LegacyOmemoException(
            LegacyOmemoFailure.staleFingerprint,
            address: address,
          );
        }
      }
      return;
    }
    final operation = _runWithActivity(
      mox.OmemoActivityOperation.resetSession,
      () => _withPreparationDeadline(
        () => _repairSessionOnce(address, expectedFingerprint),
      ),
      jid: address.jid,
      deviceId: address.deviceId,
    );
    _repairs[address] = (fingerprint: expectedFingerprint, work: operation);
    try {
      await operation;
    } finally {
      if (identical(_repairs[address]?.work, operation)) {
        _repairs.remove(address);
      }
    }
  }

  Future<void> _repairSessionOnce(
    LegacyOmemoDeviceAddress address,
    String? expectedFingerprint,
  ) async {
    if (address == _engine.ownAddress) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final revision = _currentPepStreamRevision();
    final bundle = await _fetchBundle(address);
    if (bundle == null) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.recipientKeyUnavailable,
        address: address,
      );
    }
    _requirePepStream(revision);
    final envelope = await _engine.repairSession(
      address: address,
      bundle: bundle,
      expectedFingerprint: expectedFingerprint,
    );
    _requirePepStream(revision);
    await getAttributes().sendStanza(
      mox.StanzaDetails(
        mox.Stanza.message(
          to: address.jid,
          type: 'chat',
          children: [
            _codec.encode(envelope),
            mox.XMLNode.xmlns(tag: 'store', xmlns: 'urn:xmpp:hints'),
          ],
        ),
        awaitable: false,
        encrypted: true,
        shouldEncrypt: false,
      ),
    );
  }

  Future<void> _automaticallyRepair(LegacyOmemoDeviceAddress address) async {
    if (!_automaticRepairAttempts.add(address)) return;
    try {
      final revision = _currentPepStreamRevision();
      if (address == _engine.ownAddress ||
          !await canAutomaticallyRepair(_engine.accountJid, address.jid)) {
        _automaticRepairAttempts.remove(address);
        return;
      }
      _requirePepStream(revision);
      final trust = await _engine.trustFor(address);
      await repairSession(address, expectedFingerprint: trust?.fingerprint);
    } on LegacyOmemoException catch (error, stackTrace) {
      logger.fine(
        'Legacy OMEMO session needs explicit repair.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> regenerateDevice() async {
    _clearOwnDevicePublicationState();
    final streamRevision = _currentPepStreamRevision();
    await _startOwnDevicePublication(
      streamRevision: streamRevision,
      skipWhenReady: false,
      operation: _regenerateDevice,
    );
  }

  Future<void> _regenerateDevice(int pepStreamRevision) async {
    final published = await _fetchDeviceListWithActivity(
      _engine.accountJid,
      allowMissing: true,
      pepStreamRevision: pepStreamRevision,
    );
    await _runWithActivity(
      mox.OmemoActivityOperation.regenerateDevice,
      () => _engine.regenerateDevice(reservedDeviceIds: published.deviceIds),
      jid: _engine.accountJid,
      deviceId: _engine.deviceId,
    );
    await _publishOwnDeviceWithRecovery(
      publishedDeviceList: published,
      pepStreamRevision: pepStreamRevision,
    );
  }

  Future<void> _publishCurrentBundle(int pepStreamRevision) async {
    final revision = _bundleRevision;
    await _publishOwnBundleWithActivity(pepStreamRevision);
    if (revision > _publishedBundleRevision) {
      _publishedBundleRevision = revision;
    }
  }

  Future<void> _publishOwnBundleWithActivity(int pepStreamRevision) =>
      _runWithActivity(
        mox.OmemoActivityOperation.publishDeviceBundle,
        () => _publishOwnBundle(pepStreamRevision),
        jid: _engine.accountJid,
        deviceId: _engine.deviceId,
      );

  Future<void> _publishOwnBundle(int pepStreamRevision) async {
    if (await _engine.ownDeviceRetirementPending()) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final ownJid = mox.JID.fromString(_engine.accountJid);
    final bundle = await _engine.ownBundle();
    final pubSubManager = _pubSubManager();
    final node = _pepCodec.bundleNode(_engine.deviceId);
    await _ensureOwnPepItem(
      pubSubManager: pubSubManager,
      ownJid: ownJid,
      node: node,
      payload: _pepCodec.encodeBundle(bundle, advertiseProtectedContent: true),
      pepStreamRevision: pepStreamRevision,
      readBackMatches: (payload) =>
          _publishedBundleMatches(_pepCodec.decodeBundle(payload), bundle),
    );
  }

  Future<void> _ensureOwnPepItem({
    required PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required mox.XMLNode payload,
    required int pepStreamRevision,
    required bool Function(mox.XMLNode payload) readBackMatches,
  }) async {
    if (!await _publishedPepItemMatches(
      pubSubManager: pubSubManager,
      ownJid: ownJid,
      node: node,
      matches: readBackMatches,
      pepStreamRevision: pepStreamRevision,
    )) {
      await _publishOwnPepItem(
        pubSubManager: pubSubManager,
        ownJid: ownJid,
        node: node,
        payload: payload,
        pepStreamRevision: pepStreamRevision,
        readBackMatches: readBackMatches,
      );
      return;
    }
    if (!await _establishOpenPepAccess(
      pubSubManager: pubSubManager,
      ownJid: ownJid,
      node: node,
      pepStreamRevision: pepStreamRevision,
    )) {
      throw const LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: FormatException(
          'The server did not confirm open access to the OMEMO public-key node.',
        ),
      );
    }
  }

  Future<void> _publishOwnPepItem({
    required PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required mox.XMLNode payload,
    required int pepStreamRevision,
    required bool Function(mox.XMLNode payload) readBackMatches,
  }) async {
    final options = await _publishOptionsFor(
      pubSubManager,
      ownJid,
      pepStreamRevision,
    );
    final result = await _awaitPepRequest(
      () => pubSubManager.publishRaw(
        ownJid,
        node,
        payload,
        id: LegacyOmemoPepCodec.currentItemId,
        options: options,
        autoCreate: true,
        createNodeConfig: mox.NodeConfig(accessModel: mox.AccessModel.open),
      ),
      streamRevision: pepStreamRevision,
    );
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      if (error is! mox.MalformedResponseError ||
          !await _publishedPepItemMatches(
            pubSubManager: pubSubManager,
            ownJid: ownJid,
            node: node,
            matches: readBackMatches,
            pepStreamRevision: pepStreamRevision,
          )) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.pepUnavailable,
          cause: error,
        );
      }
    } else if (!result.get<bool>()) {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
    if (!await _establishOpenPepAccess(
      pubSubManager: pubSubManager,
      ownJid: ownJid,
      node: node,
      pepStreamRevision: pepStreamRevision,
    )) {
      throw const LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: FormatException(
          'The server did not confirm open access to the OMEMO public-key node.',
        ),
      );
    }
  }

  Future<bool> _establishOpenPepAccess({
    required PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required int pepStreamRevision,
  }) async {
    final accessModel = await _awaitPepRequest(
      () => pubSubManager.resolveAccessModelForNode(host: ownJid, node: node),
      streamRevision: pepStreamRevision,
    );
    if (accessModel == null) return false;
    if (accessModel == mox.AccessModel.open) {
      return true;
    }
    await _awaitPepRequest(
      () => pubSubManager.configure(
        ownJid,
        node,
        mox.NodeConfig(accessModel: mox.AccessModel.open),
      ),
      streamRevision: pepStreamRevision,
    );
    return await _awaitPepRequest(
          () =>
              pubSubManager.resolveAccessModelForNode(host: ownJid, node: node),
          streamRevision: pepStreamRevision,
        ) ==
        mox.AccessModel.open;
  }

  Future<bool> _publishedPepItemMatches({
    required mox.PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required bool Function(mox.XMLNode payload) matches,
    required int pepStreamRevision,
  }) async {
    final readBack = await _awaitPepRequest(
      () => pubSubManager.getItem(
        ownJid,
        node,
        LegacyOmemoPepCodec.currentItemId,
      ),
      streamRevision: pepStreamRevision,
    );
    if (readBack.isType<mox.PubSubError>()) {
      final error = readBack.get<mox.PubSubError>();
      if (error is mox.ItemNotFoundError || error is mox.NoItemReturnedError) {
        return false;
      }
      throw LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: error,
      );
    }
    final payload = readBack.get<mox.PubSubItem>().payload;
    if (payload == null) return false;
    try {
      return matches(payload);
    } on LegacyOmemoException {
      return false;
    }
  }

  bool _publishedBundleMatches(
    LegacyOmemoBundle first,
    LegacyOmemoBundle second,
  ) {
    if (!first.supportsProtectedContent ||
        first.signedPreKeyId != second.signedPreKeyId ||
        !listEquals(first.signedPreKeyPublic, second.signedPreKeyPublic) ||
        !listEquals(
          first.signedPreKeySignature,
          second.signedPreKeySignature,
        ) ||
        !listEquals(first.identityKey, second.identityKey)) {
      return false;
    }
    final firstPreKeys = first.preKeys;
    final secondPreKeys = second.preKeys;
    if (!setEquals(firstPreKeys.keys.toSet(), secondPreKeys.keys.toSet())) {
      return false;
    }
    for (final entry in firstPreKeys.entries) {
      if (!listEquals(entry.value, secondPreKeys[entry.key])) return false;
    }
    return true;
  }

  void _scheduleBundlePublication() {
    final streamRevision = _activePepStreamRevision;
    if (streamRevision == null ||
        _scheduledBundlePublication?.streamRevision == streamRevision ||
        (_ownDevicePublication?.streamRevision == streamRevision &&
            _ownDevicePublication?.failure != null)) {
      return;
    }
    final scheduled = _publishPendingBundles(streamRevision);
    _scheduledBundlePublication = (
      streamRevision: streamRevision,
      operation: scheduled,
    );
    unawaited(() async {
      var completedNormally = false;
      try {
        await scheduled;
        completedNormally = true;
      } on LegacyOmemoException catch (error, stackTrace) {
        if (error.failure != LegacyOmemoFailure.cancelled) {
          logger.fine(
            'Legacy OMEMO publication awaits explicit retry.',
            error,
            stackTrace,
          );
        }
      } finally {
        if (identical(_scheduledBundlePublication?.operation, scheduled)) {
          _scheduledBundlePublication = null;
          if (completedNormally &&
              _isCurrentPepStream(streamRevision) &&
              _bundleRevision > _publishedBundleRevision &&
              !await _engine.ownDeviceRetirementPending()) {
            _scheduleBundlePublication();
          }
        }
      }
    }());
  }

  Future<void> _publishPendingBundles(int streamRevision) async {
    while (_isCurrentPepStream(streamRevision) &&
        _bundleRevision > _publishedBundleRevision) {
      if (!await _waitForPepRetry(
        _bundlePublicationCoalescingDelay,
        streamRevision: streamRevision,
      )) {
        return;
      }
      if (await _engine.ownDeviceRetirementPending() ||
          await getAttributes().getConnection().getConnectionState() !=
              mox.XmppConnectionState.connected) {
        return;
      }
      _requirePepStream(streamRevision);
      await _requireOwnDeviceReady();
    }
  }

  Future<mox.StanzaHandlerData> _onIncomingMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final encrypted = stanza.firstTag(
      'encrypted',
      xmlns: LegacyOmemoCodec.namespace,
    );
    if (encrypted == null) return state;
    state
      ..done = true
      ..skip = true
      ..encrypted = true
      ..encryptionError = null;
    if (stanza.type == 'groupchat') return state;
    final from = stanza.from;
    if (from == null) return state;
    if (!mox.JID.isValidJID(from)) {
      return state;
    }
    final fromJid = mox.JID.fromString(from);
    if (isMucJid(fromJid.toBare().toString())) return state;
    final isKeyTransport = _codec.isKeyTransport(encrypted);

    try {
      final envelope = _codec.decode(encrypted);
      if (!isKeyTransport) {
        state.extensions.set(
          LegacyOmemoEnvelopeDigest(
            crypto.sha256
                .convert(utf8.encode(_codec.encode(envelope).toXml()))
                .toString(),
          ),
        );
      }
      final decryption = await _engine.decrypt(
        senderJid: fromJid.toBare().toString(),
        envelope: envelope,
      );
      _automaticRepairAttempts.remove(decryption.sender);
      for (final devices in _postponedRepairs.values) {
        devices.remove(decryption.sender);
      }
      if (decryption.consumedPreKeyId != null) {
        _bundleRevision += 1;
        _scheduleBundlePublication();
      }
      if (decryption.isKeyTransport) {
        return state
          ..done = true
          ..skip = true
          ..encrypted = true
          ..encryptionError = null;
      }
      state.extensions.set(
        LegacyOmemoData(
          sender: decryption.sender,
          fingerprint: decryption.fingerprint,
          trust: decryption.trust,
        ),
      );
      final plaintext = decryption.plaintext;
      if (plaintext == null) {
        throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
      }
      final children = stanza.children.where(_isOuterMessageSignal).toList();
      if (envelope.protectedContent) {
        final to = stanza.to;
        if (!sameBareAddress(to, _engine.accountJid) &&
            !sameBareAddress(from, _engine.accountJid)) {
          throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
        }
        children.addAll(
          LegacyOmemoContent.decode(
            plaintext,
            from: from,
            to: to,
            id: stanza.id,
          ),
        );
      } else {
        if (stanza.firstTag('replace', xmlns: mox.lmcXmlns) != null) {
          return state
            ..done = true
            ..skip = true
            ..encrypted = true
            ..encryptionError = null;
        }
        children.add(mox.XMLNode(tag: 'body', text: plaintext));
      }
      return state
        ..stanza = stanza.copyWith(children: children)
        ..done = false
        ..skip = false
        ..encrypted = true
        ..encryptionError = null;
    } on LegacyOmemoException catch (error, stackTrace) {
      final address = error.address;
      if (!isKeyTransport &&
          error.failure == LegacyOmemoFailure.sessionRepairRequired &&
          address != null) {
        final archive = state.extensions.get<mox.MAMContextData>();
        if (archive?.isFromMAM == true) {
          final queryId = archive?.queryId;
          if (queryId != null) _postponedRepairs[queryId]?.add(address);
        } else {
          unawaited(_automaticallyRepair(address));
        }
      }
      if (isKeyTransport) {
        logger.fine(
          'Skipping an undecryptable legacy OMEMO key transport.',
          error,
          stackTrace,
        );
        return state;
      }
      logger.fine(
        'Passing an undecryptable legacy OMEMO message to ingestion.',
        error,
        stackTrace,
      );
      return mox.StanzaHandlerData(
        false,
        false,
        stanza.copyWith(children: const <mox.XMLNode>[]),
        legacyOmemoFailureContext(state.extensions, stanza: stanza),
        encrypted: true,
        encryptionError: error,
      );
    }
  }

  Future<mox.StanzaHandlerData> _onOutgoingMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final encryption = state.extensions.get<LegacyOmemoEncryptionData>();
    if (encryption == null) {
      return state;
    }
    final provisionalError = const LegacyOmemoException(
      LegacyOmemoFailure.decryptionFailed,
    );
    state
      ..cancel = true
      ..cancelReason = provisionalError
      ..encryptionError = provisionalError;

    try {
      if (state.encrypted || stanza.to == null || stanza.type == 'groupchat') {
        throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
      }
      final to = mox.JID.fromString(stanza.to!).toBare();
      if (isMucJid(to.toString())) {
        throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
      }
      final peerJid = to.toString();
      normalizeReactionNamespace(stanza);
      final content = stanza.children
          .where((node) => !_isOuterMessageSignal(node))
          .toList();
      final envelope = await _withPreparationDeadline(() async {
        final recipients = await _recipientsFor(peerJid);
        final supportsContent =
            (encryption.protectAction ||
                content.any((node) => node.tag != 'body')) &&
            await _supportsProtectedContent(
              recipients,
              requireCapabilityLookup: encryption.protectAction,
            );
        if (encryption.protectAction && !supportsContent) {
          throw const LegacyOmemoException(
            LegacyOmemoFailure.noUsableRecipients,
          );
        }
        final String? plaintext;
        if (supportsContent) {
          final id = stanza.id;
          if (id == null || id.isEmpty) {
            throw const LegacyOmemoException(
              LegacyOmemoFailure.malformedEnvelope,
            );
          }
          plaintext = LegacyOmemoContent.encode(
            from: _engine.accountJid,
            to: peerJid,
            id: id,
            children: content,
          );
        } else {
          plaintext = stanza.firstTag('body')?.innerText();
        }
        if (plaintext == null ||
            !isWithinUtf8ByteLimit(
              plaintext,
              maxBytes: maxXmppStanzaBytes ~/ 2,
            )) {
          throw const LegacyOmemoException(
            LegacyOmemoFailure.malformedEnvelope,
          );
        }
        return _encryptTextWithSessionRepair(
          peerJid: peerJid,
          plaintext: plaintext,
          recipients: recipients,
          requiresProtectedContent: supportsContent,
        );
      });
      final transmission = state.extensions.get<LegacyOmemoTransmissionData>();
      final hasStorageHint = stanza.children.any(
        (child) =>
            child.xmlns == mox.messageProcessingHintsXmlns &&
            (child.tag == 'store' ||
                child.tag == 'no-store' ||
                child.tag == 'no-permanent-store'),
      );
      final children = stanza.children.where(_isOuterMessageSignal).toList()
        ..add(mox.XMLNode(tag: 'body', text: fallbackBody))
        ..add(_codec.encode(envelope))
        ..add(
          mox.XMLNode.xmlns(
            tag: 'encryption',
            xmlns: mox.emeXmlns,
            attributes: const <String, String>{
              'name': 'OMEMO',
              'namespace': LegacyOmemoCodec.namespace,
            },
          ),
        );
      if (!hasStorageHint &&
          !content.any(
            (node) =>
                node.tag == 'reactions' &&
                node.xmlns == mox.messageReactionsXmlns,
          )) {
        children.add(
          mox.XMLNode.xmlns(
            tag: 'store',
            xmlns: mox.messageProcessingHintsXmlns,
          ),
        );
      }
      final transmittedStanza = stanza.copyWith(children: children);
      transmission?.transmittedStanza = transmittedStanza;
      return state
        ..stanza = transmittedStanza
        ..encrypted = true
        ..cancel = false
        ..cancelReason = null
        ..encryptionError = null;
    } on LegacyOmemoException catch (error) {
      return state
        ..cancel = true
        ..cancelReason = error
        ..encryptionError = error;
    }
  }

  Future<bool> supportsProtectedChatContent(String peerJid) =>
      _withPreparationDeadline(
        () async => _supportsProtectedContent(await _recipientsFor(peerJid)),
      );

  Future<bool> _supportsProtectedContent(
    Set<LegacyOmemoDeviceAddress> recipients, {
    bool requireCapabilityLookup = true,
  }) async {
    var supportsProtectedContent = true;
    for (final address in recipients) {
      _checkPreparationActive();
      final LegacyOmemoBundle? bundle;
      try {
        bundle = await _fetchBundle(address);
      } on LegacyOmemoException catch (error) {
        if (requireCapabilityLookup ||
            error.failure != LegacyOmemoFailure.recipientKeyUnavailable) {
          rethrow;
        }
        return false;
      }
      final trust = await _engine.trustFor(address);
      if (bundle == null || !bundle.matchesTrustedIdentity(trust)) {
        if (!requireCapabilityLookup) return false;
        throw LegacyOmemoException(
          LegacyOmemoFailure.recipientKeyUnavailable,
          address: address,
        );
      }
      if (!bundle.supportsProtectedContent) supportsProtectedContent = false;
    }
    return supportsProtectedContent;
  }

  Future<Set<LegacyOmemoDeviceAddress>> _recipientsFor(
    String peerJid,
  ) => _withPreparationDeadline(() async {
    final recipients = <LegacyOmemoDeviceAddress>{};
    var hasUntrustedPeerDevice = false;
    var hasCompromisedPeerDevice = false;
    final peerDevices = await _deviceListForRecipients(peerJid);
    for (final deviceId in peerDevices.deviceIds) {
      _checkPreparationActive();
      if (sameBareAddress(peerJid, _engine.accountJid) &&
          deviceId == _engine.deviceId) {
        continue;
      }
      final address = LegacyOmemoDeviceAddress(
        jid: peerJid,
        deviceId: deviceId,
      );
      if (await _prepareRecipientSession(address)) {
        final trust = await _engine.trustFor(address);
        if (trust?.permitsEncryption == true) {
          recipients.add(address);
        } else if (trust?.level == LegacyOmemoTrustLevel.compromised) {
          hasCompromisedPeerDevice = true;
        } else if (trust != null) {
          hasUntrustedPeerDevice = true;
        }
      }
    }
    if (recipients.isEmpty) {
      if (hasCompromisedPeerDevice) {
        throw const LegacyOmemoException(LegacyOmemoFailure.compromisedDevice);
      }
      if (hasUntrustedPeerDevice) {
        throw const LegacyOmemoException(LegacyOmemoFailure.untrustedDevice);
      }
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }
    final ownDevices = await _deviceListForRecipients(
      _engine.accountJid,
      allowMissing: true,
    );
    for (final deviceId in ownDevices.deviceIds) {
      _checkPreparationActive();
      if (deviceId == _engine.deviceId) continue;
      final address = LegacyOmemoDeviceAddress(
        jid: _engine.accountJid,
        deviceId: deviceId,
      );
      if (await _prepareRecipientSession(address) &&
          (await _engine.trustFor(address))?.permitsEncryption == true) {
        recipients.add(address);
      }
    }
    return recipients;
  });

  Future<LegacyOmemoEnvelope> _encryptTextWithSessionRepair({
    required String peerJid,
    required String plaintext,
    required Set<LegacyOmemoDeviceAddress> recipients,
    required bool requiresProtectedContent,
  }) async {
    try {
      return await _engine.encryptText(
        plaintext: plaintext,
        protectedContent: requiresProtectedContent,
        recipients: recipients,
        checkActive: _checkPreparationActive,
      );
    } on LegacyOmemoException catch (error) {
      final address = error.address;
      if (error.failure != LegacyOmemoFailure.missingSession ||
          address == null) {
        rethrow;
      }
      await _engine.removeSession(address);
      if (!await _prepareRecipientSession(address)) {
        rethrow;
      }
      final repairedRecipients = await _recipientsFor(peerJid);
      if (requiresProtectedContent &&
          !await _supportsProtectedContent(repairedRecipients)) {
        throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
      }
      return _engine.encryptText(
        plaintext: plaintext,
        protectedContent: requiresProtectedContent,
        recipients: repairedRecipients,
        checkActive: _checkPreparationActive,
      );
    }
  }

  Future<bool> _prepareRecipientSession(
    LegacyOmemoDeviceAddress address,
  ) async {
    _checkPreparationActive();
    final pending = _sessionPreparations[address];
    if (pending != null) {
      final result = await pending;
      _checkPreparationActive();
      return result;
    }
    final operation = _prepareRecipientSessionOnce(address);
    _sessionPreparations[address] = operation;
    try {
      final result = await operation;
      _checkPreparationActive();
      return result;
    } finally {
      if (identical(_sessionPreparations[address], operation)) {
        _sessionPreparations.remove(address);
      }
    }
  }

  Future<bool> _prepareRecipientSessionOnce(
    LegacyOmemoDeviceAddress address,
  ) async {
    if (await _engine.hasSession(address)) return true;
    try {
      final bundle = await _fetchBundle(address);
      if (bundle == null) return false;
      await _runWithActivity(
        mox.OmemoActivityOperation.persistRatchets,
        () => _engine.buildSession(
          address: address,
          bundle: bundle,
          checkActive: _checkPreparationActive,
        ),
        jid: address.jid,
        deviceId: address.deviceId,
      );
      return true;
    } on LegacyOmemoException catch (error, stackTrace) {
      if (error.failure != LegacyOmemoFailure.missingSession &&
          error.failure != LegacyOmemoFailure.invalidBundle) {
        rethrow;
      }
      logger.warning(
        'Skipping a legacy OMEMO device with no usable bundle.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<LegacyOmemoBundle?> _fetchBundle(LegacyOmemoDeviceAddress address) =>
      _runWithActivity(
        mox.OmemoActivityOperation.fetchDeviceBundle,
        () => _fetchBundleWithoutActivity(address),
        jid: address.jid,
        deviceId: address.deviceId,
      );

  Future<LegacyOmemoBundle?> _fetchBundleWithoutActivity(
    LegacyOmemoDeviceAddress address,
  ) async {
    final streamRevision = _currentPepStreamRevision();
    late final moxlib.Result<mox.PubSubError, List<mox.PubSubItem>> result;
    try {
      result = await _awaitPepRequest(
        () => _pubSubManager().getItems(
          mox.JID.fromString(address.jid),
          _pepCodec.bundleNode(address.deviceId),
          maxItems: 1,
        ),
        streamRevision: streamRevision,
      );
    } on LegacyOmemoException catch (error) {
      if (error.failure != LegacyOmemoFailure.pepUnavailable) rethrow;
      throw LegacyOmemoException(
        LegacyOmemoFailure.recipientKeyUnavailable,
        address: address,
        cause: error,
      );
    }
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      if (error.indicatesMissingNode) return null;
      throw LegacyOmemoException(
        LegacyOmemoFailure.recipientKeyUnavailable,
        address: address,
        cause: error,
      );
    }
    final items = result.get<List<mox.PubSubItem>>();
    if (items.isEmpty || items.first.payload == null) {
      return null;
    }
    return _pepCodec.decodeBundle(items.first.payload!);
  }

  Future<T> _runWithActivity<T>(
    mox.OmemoActivityOperation operation,
    Future<T> Function() action, {
    String? jid,
    int? deviceId,
    bool retryable = false,
  }) async {
    if (Zone.current[_publicationClockKey] != null) return await action();
    final connection = getAttributes().getConnection();
    final operationToken = Object();
    final streamRevision = _activePepStreamRevision;
    LegacyOmemoException? failure;
    connection.emitOmemoActivity(
      XmppOmemoActivityEvent(
        operationToken: operationToken,
        retryable: retryable,
        operation: operation,
        stage: mox.OmemoActivityStage.start,
        jid: jid,
        deviceId: deviceId,
      ),
    );
    try {
      final result = await action();
      if (streamRevision != null) _requirePepStream(streamRevision);
      return result;
    } on LegacyOmemoException catch (error) {
      failure = error;
      rethrow;
    } finally {
      connection.emitOmemoActivity(
        XmppOmemoActivityEvent(
          operationToken: operationToken,
          retryable: retryable,
          operation: operation,
          stage: mox.OmemoActivityStage.end,
          jid: jid,
          deviceId: deviceId,
          error: failure,
          cancelled:
              failure?.failure == LegacyOmemoFailure.cancelled ||
              (streamRevision != null && !_isCurrentPepStream(streamRevision)),
        ),
      );
    }
  }

  Future<mox.PubSubPublishOptions?> _publishOptionsFor(
    mox.PubSubManager pubSubManager,
    mox.JID ownJid,
    int pepStreamRevision,
  ) async {
    final features = await _awaitPepRequest(
      () => pubSubManager.discoverFeatures(ownJid.toBare()),
      streamRevision: pepStreamRevision,
    );
    if (features?.contains(mox.pubsubPublishOptionsXmlns) ?? false) {
      return const mox.PubSubPublishOptions(accessModel: 'open');
    }
    return null;
  }

  int _currentPepStreamRevision() {
    final streamRevision = _activePepStreamRevision;
    if (streamRevision == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
    return streamRevision;
  }

  bool _isCurrentPepStream(int streamRevision) =>
      _activePepStreamRevision == streamRevision;

  void _requirePepStream(int streamRevision) {
    if (!_isCurrentPepStream(streamRevision)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.cancelled);
    }
  }

  Future<T> _awaitPepRequest<T>(
    Future<T> Function() request, {
    required int streamRevision,
  }) async {
    _requirePepStream(streamRevision);
    var timeout = _pepRequestTimeout;
    for (final remaining in <Duration?>[
      _publicationTimeRemaining,
      _preparationTimeRemaining,
    ]) {
      if (remaining != null && remaining < timeout) timeout = remaining;
    }
    final abort = Completer<void>();
    _pepRequestAbortWaiters.add(abort);
    try {
      final result = await Future.any(<Future<T>>[
        request().timeout(timeout),
        abort.future.then<T>(
          (_) => throw const LegacyOmemoException(LegacyOmemoFailure.cancelled),
        ),
      ]);
      _requirePepStream(streamRevision);
      _publicationTimeRemaining;
      _checkPreparationActive();
      return result;
    } on TimeoutException catch (error) {
      _requirePepStream(streamRevision);
      _checkPreparationActive();
      throw LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: error,
      );
    } on SocketException catch (error) {
      _requirePepStream(streamRevision);
      throw LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: error,
      );
    } finally {
      _pepRequestAbortWaiters.remove(abort);
    }
  }

  Future<T> _withPreparationDeadline<T>(Future<T> Function() operation) {
    if (Zone.current[_preparationClockKey] != null) {
      _checkPreparationActive();
      return operation();
    }
    final streamRevision = _currentPepStreamRevision();
    return runZoned(
      () async {
        _checkPreparationActive();
        final result = await operation();
        _checkPreparationActive();
        return result;
      },
      zoneValues: {
        _preparationClockKey: (
          clock: Stopwatch()..start(),
          streamRevision: streamRevision,
        ),
      },
    );
  }

  Duration? get _preparationTimeRemaining {
    final preparation =
        Zone.current[_preparationClockKey]
            as ({Stopwatch clock, int streamRevision})?;
    if (preparation == null) return null;
    _requirePepStream(preparation.streamRevision);
    final remaining = _preparationTimeout - preparation.clock.elapsed;
    if (remaining <= Duration.zero) {
      throw const LegacyOmemoException(LegacyOmemoFailure.preparationTimedOut);
    }
    return remaining;
  }

  void _checkPreparationActive() {
    _preparationTimeRemaining;
  }

  Future<bool> _waitForPepRetry(
    Duration delay, {
    required int streamRevision,
  }) async {
    if (!_isCurrentPepStream(streamRevision)) return false;
    final remaining = _publicationTimeRemaining;
    final retryDelay = remaining != null && remaining < delay
        ? remaining
        : delay;
    final abort = Completer<void>();
    _pepRequestAbortWaiters.add(abort);
    try {
      final elapsed = await Future.any<bool>(<Future<bool>>[
        Future<bool>.delayed(retryDelay, () => true),
        abort.future.then((_) => false),
      ]);
      if (!elapsed || !_isCurrentPepStream(streamRevision)) return false;
      _publicationTimeRemaining;
      return true;
    } finally {
      _pepRequestAbortWaiters.remove(abort);
    }
  }

  void _abortPepStream() {
    _activePepStreamRevision = null;
    final waiters = _pepRequestAbortWaiters.toList(growable: false);
    _pepRequestAbortWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) {
        waiter.complete();
      }
    }
  }

  void _clearOwnDevicePublicationState() {
    _ownDevicePublication = null;
    _pendingOwnDeviceListReconciliation = null;
    _ownDeviceReadyStreamRevision = null;
  }

  PubSubManager _pubSubManager() {
    final manager = getAttributes().getManagerById<PubSubManager>(
      mox.pubsubManager,
    );
    if (manager == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    return manager;
  }

  bool _isOuterMessageSignal(mox.XMLNode node) =>
      switch ((node.xmlns, node.tag)) {
        (
          mox.chatMarkersXmlns,
          'markable' || 'received' || 'displayed' || 'acknowledged',
        ) =>
          true,
        (mox.deliveryXmlns, 'request' || 'received') => true,
        (
          mox.chatStateXmlns,
          'active' || 'composing' || 'paused' || 'inactive' || 'gone',
        ) =>
          true,
        (
          mox.messageProcessingHintsXmlns,
          'store' || 'no-store' || 'no-permanent-store' || 'no-copy',
        ) =>
          true,
        (mox.stableIdXmlns, 'stanza-id' || 'origin-id') => true,
        (mox.delayedDeliveryXmlns, 'delay') => true,
        _ => false,
      };
}

String _normalizedLegacyOmemoManagerJid(String jid) {
  final normalized = normalizedBareAddressValue(jid);
  if (normalized == null) {
    throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
  }
  return normalized;
}
