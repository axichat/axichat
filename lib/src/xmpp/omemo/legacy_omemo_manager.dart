// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class LegacyOmemoEncryptionData implements mox.StanzaHandlerExtension {
  const LegacyOmemoEncryptionData();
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

final class LegacyOmemoManager extends mox.XmppManagerBase {
  LegacyOmemoManager({
    LegacyOmemoEngine? engine,
    required this.fallbackBody,
    required this.isMucJid,
  }) : _initializedEngine = engine,
       super(managerId);

  static const String managerId = 'axi.omemo.legacy';

  LegacyOmemoEngine? _initializedEngine;
  final String fallbackBody;
  final bool Function(String jid) isMucJid;
  final LegacyOmemoCodec _codec = const LegacyOmemoCodec();
  final LegacyOmemoPepCodec _pepCodec = const LegacyOmemoPepCodec();
  final Set<String> _refreshedDeviceLists = <String>{};
  Future<void> _publicationAccess = Future<void>.value();
  Future<void>? _scheduledBundlePublication;
  int _bundleRevision = 0;
  int _publishedBundleRevision = 0;
  int _streamRevision = 0;

  static const Duration _bundlePublicationCoalescingDelay = Duration(
    seconds: 1,
  );

  Future<T> _withPublicationAccess<T>(Future<T> Function() operation) {
    final scheduled = _publicationAccess.then((_) => operation());
    _publicationAccess = scheduled
        .then<void>((_) {})
        .onError<Exception>((_, _) {});
    return scheduled;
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
      _streamRevision += 1;
      _refreshedDeviceLists.clear();
      if (_bundleRevision > _publishedBundleRevision) {
        _scheduleBundlePublication();
      }
    }
    if (event is mox.PubSubNotificationEvent &&
        event.item.node == LegacyOmemoPepCodec.deviceListNode &&
        event.item.payload != null) {
      await _applyDeviceListNotification(event);
    }
  }

  Future<void> _applyDeviceListNotification(
    mox.PubSubNotificationEvent event,
  ) async {
    if (!mox.JID.isValidJID(event.from)) return;
    final fromJid = mox.JID.fromString(event.from);
    if (fromJid != fromJid.toBare()) return;
    final from = fromJid.toString();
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
  }) => _runWithActivity(
    mox.OmemoActivityOperation.fetchDeviceList,
    () => _fetchDeviceList(bareJid, allowMissing: allowMissing),
    jid: bareJid,
  );

  Future<LegacyOmemoDeviceList> _fetchDeviceList(
    String bareJid, {
    required bool allowMissing,
  }) async {
    final jid = mox.JID.fromString(_normalizedLegacyOmemoManagerJid(bareJid));
    final result = await _pubSubManager().getItems(
      jid,
      LegacyOmemoPepCodec.deviceListNode,
      maxItems: 1,
    );
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      if (allowMissing && error is mox.ItemNotFoundError) {
        return _rememberDeviceList(
          jid.toBare().toString(),
          LegacyOmemoDeviceList(const <int>[]),
        );
      }
      throw LegacyOmemoException(
        LegacyOmemoFailure.pepUnavailable,
        cause: error,
      );
    }
    final items = result.get<List<mox.PubSubItem>>();
    if (items.isEmpty || items.first.payload == null) {
      if (allowMissing) {
        return _rememberDeviceList(
          jid.toBare().toString(),
          LegacyOmemoDeviceList(const <int>[]),
        );
      }
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }
    final deviceList = _pepCodec.decodeDeviceList(items.first.payload!);
    return _rememberDeviceList(jid.toBare().toString(), deviceList);
  }

  Future<LegacyOmemoDeviceList> _rememberDeviceList(
    String bareJid,
    LegacyOmemoDeviceList deviceList,
  ) async {
    await _engine.applyDeviceList(bareJid: bareJid, deviceList: deviceList);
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
      if (cached != null) return cached;
    }
    return fetchDeviceList(normalizedJid, allowMissing: allowMissing);
  }

  Future<void> ensureOwnDevicePublished({
    LegacyOmemoDeviceList? publishedDeviceList,
  }) => _withPublicationAccess(
    () => _ensureOwnDevicePublished(publishedDeviceList: publishedDeviceList),
  );

  Future<void> _ensureOwnDevicePublished({
    LegacyOmemoDeviceList? publishedDeviceList,
  }) async {
    final ownJid = mox.JID.fromString(_engine.accountJid);
    final published =
        publishedDeviceList ??
        await fetchDeviceList(_engine.accountJid, allowMissing: true);
    if (await _engine.ownDeviceRetirementPending()) {
      await _retireOwnDevice(publishedDeviceList: published);
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    if (!_engine.ownDevicePublicationClaimed &&
        published.deviceIds.contains(_engine.deviceId)) {
      await _engine.replaceUnpublishedDevice(
        reservedDeviceIds: published.deviceIds,
      );
    }
    await _publishCurrentBundle();
    await _engine.claimOwnDevicePublication();
    final deviceList = _engine.deviceListForPublication(
      published,
      await _engine.pendingDeviceRemovalIds(),
    );
    await _publishOwnDeviceList(ownJid: ownJid, deviceList: deviceList);
    await _engine.applyDeviceList(
      bareJid: _engine.accountJid,
      deviceList: deviceList,
    );
    for (final deviceId in await _engine.pendingDeviceRemovalIds()) {
      if (deviceId != _engine.deviceId) {
        await _retractOwnBundle(deviceId);
      }
    }
    await _engine.completeDeviceListPublication();
  }

  Future<void> retireOwnDevice({LegacyOmemoDeviceList? publishedDeviceList}) =>
      _withPublicationAccess(
        () => _retireOwnDevice(publishedDeviceList: publishedDeviceList),
      );

  Future<void> _retireOwnDevice({
    LegacyOmemoDeviceList? publishedDeviceList,
  }) async {
    await _engine.beginOwnDeviceRetirement();
    final ownJid = mox.JID.fromString(_engine.accountJid);
    final published =
        publishedDeviceList ??
        await fetchDeviceList(_engine.accountJid, allowMissing: true);
    final deviceList = _engine.deviceListForPublication(
      published,
      await _engine.pendingDeviceRemovalIds(),
    );
    await _publishOwnDeviceList(ownJid: ownJid, deviceList: deviceList);
    await _engine.applyDeviceList(
      bareJid: _engine.accountJid,
      deviceList: deviceList,
    );

    await _retractOwnBundle(_engine.deviceId);
  }

  Future<void> _retractOwnBundle(int deviceId) => _runWithActivity(
    mox.OmemoActivityOperation.publishDeviceBundle,
    () async {
      final result = await _pubSubManager().retract(
        mox.JID.fromString(_engine.accountJid),
        _pepCodec.bundleNode(deviceId),
        LegacyOmemoPepCodec.currentItemId,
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
  }) => _runWithActivity(
    mox.OmemoActivityOperation.publishDeviceBundle,
    () => _ensureOwnPepItem(
      pubSubManager: _pubSubManager(),
      ownJid: ownJid,
      node: LegacyOmemoPepCodec.deviceListNode,
      payload: _pepCodec.encodeDeviceList(deviceList),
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
    final peerDevices = await _deviceListForRecipients(normalizedPeerJid);
    for (final deviceId in peerDevices.deviceIds) {
      if (sameBareAddress(normalizedPeerJid, _engine.accountJid) &&
          deviceId == _engine.deviceId) {
        continue;
      }
      await _prepareRecipientSession(
        LegacyOmemoDeviceAddress(jid: normalizedPeerJid, deviceId: deviceId),
      );
    }

    final ownDevices = await _deviceListForRecipients(
      _engine.accountJid,
      allowMissing: true,
    );
    for (final deviceId in ownDevices.deviceIds) {
      if (deviceId == _engine.deviceId) continue;
      await _prepareRecipientSession(
        LegacyOmemoDeviceAddress(jid: _engine.accountJid, deviceId: deviceId),
      );
    }
  }

  Future<List<LegacyOmemoTrust>> trustsFor(String bareJid) =>
      _engine.trustsFor(bareJid);

  Future<void> setTrust({
    required LegacyOmemoDeviceAddress address,
    required LegacyOmemoTrustLevel level,
  }) async {
    final trust = await _engine.trustFor(address);
    await _engine.setTrust(
      address: address,
      level: level,
      active: trust?.active ?? true,
    );
  }

  Future<void> setLabel({
    required LegacyOmemoDeviceAddress address,
    required String? label,
  }) => _engine.setLabel(address: address, label: label);

  Future<void> removeSessions(String bareJid) => _runWithActivity(
    mox.OmemoActivityOperation.resetAllSessions,
    () => _engine.removeSessions(bareJid),
    jid: bareJid,
  );

  Future<void> regenerateDevice() => _withPublicationAccess(_regenerateDevice);

  Future<void> _regenerateDevice() async {
    final published = await fetchDeviceList(
      _engine.accountJid,
      allowMissing: true,
    );
    await _runWithActivity(
      mox.OmemoActivityOperation.regenerateDevice,
      () => _engine.regenerateDevice(reservedDeviceIds: published.deviceIds),
      jid: _engine.accountJid,
      deviceId: _engine.deviceId,
    );
    await _ensureOwnDevicePublished(publishedDeviceList: published);
  }

  Future<void> _publishCurrentBundle() async {
    final revision = _bundleRevision;
    await _publishOwnBundleWithActivity();
    if (revision > _publishedBundleRevision) {
      _publishedBundleRevision = revision;
    }
  }

  Future<void> _publishOwnBundleWithActivity() => _runWithActivity(
    mox.OmemoActivityOperation.publishDeviceBundle,
    _publishOwnBundle,
    jid: _engine.accountJid,
    deviceId: _engine.deviceId,
  );

  Future<void> _publishOwnBundle() async {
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
      payload: _pepCodec.encodeBundle(bundle),
      readBackMatches: (payload) =>
          _bundlesMatch(_pepCodec.decodeBundle(payload), bundle),
    );
  }

  Future<void> _ensureOwnPepItem({
    required PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required mox.XMLNode payload,
    required bool Function(mox.XMLNode payload) readBackMatches,
  }) async {
    if (!await _publishedPepItemMatches(
      pubSubManager: pubSubManager,
      ownJid: ownJid,
      node: node,
      matches: readBackMatches,
    )) {
      await _publishOwnPepItem(
        pubSubManager: pubSubManager,
        ownJid: ownJid,
        node: node,
        payload: payload,
        readBackMatches: readBackMatches,
      );
      return;
    }
    if (!await _establishOpenPepAccess(
      pubSubManager: pubSubManager,
      ownJid: ownJid,
      node: node,
    )) {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
  }

  Future<void> _publishOwnPepItem({
    required PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required mox.XMLNode payload,
    required bool Function(mox.XMLNode payload) readBackMatches,
  }) async {
    final options = await _publishOptionsFor(pubSubManager, ownJid);
    final result = await pubSubManager.publishRaw(
      ownJid,
      node,
      payload,
      id: LegacyOmemoPepCodec.currentItemId,
      options: options,
      autoCreate: true,
      createNodeConfig: mox.NodeConfig(accessModel: mox.AccessModel.open),
    );
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      if (error is! mox.MalformedResponseError ||
          !await _publishedPepItemMatches(
            pubSubManager: pubSubManager,
            ownJid: ownJid,
            node: node,
            matches: readBackMatches,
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
    )) {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
  }

  Future<bool> _establishOpenPepAccess({
    required PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
  }) async {
    final accessModel = await pubSubManager.resolveAccessModelForNode(
      host: ownJid,
      node: node,
    );
    if (accessModel == null) return false;
    if (accessModel == mox.AccessModel.open) {
      return true;
    }
    await pubSubManager.configure(
      ownJid,
      node,
      mox.NodeConfig(accessModel: mox.AccessModel.open),
    );
    return await pubSubManager.resolveAccessModelForNode(
          host: ownJid,
          node: node,
        ) ==
        mox.AccessModel.open;
  }

  Future<bool> _publishedPepItemMatches({
    required mox.PubSubManager pubSubManager,
    required mox.JID ownJid,
    required String node,
    required bool Function(mox.XMLNode payload) matches,
  }) async {
    final readBack = await pubSubManager.getItem(
      ownJid,
      node,
      LegacyOmemoPepCodec.currentItemId,
    );
    if (readBack.isType<mox.PubSubError>()) return false;
    final payload = readBack.get<mox.PubSubItem>().payload;
    if (payload == null) return false;
    try {
      return matches(payload);
    } on LegacyOmemoException {
      return false;
    }
  }

  bool _bundlesMatch(LegacyOmemoBundle first, LegacyOmemoBundle second) {
    if (first.signedPreKeyId != second.signedPreKeyId ||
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
    if (_scheduledBundlePublication != null) return;
    final requestedBundleRevision = _bundleRevision;
    final requestedStreamRevision = _streamRevision;
    final scheduled = _publishPendingBundleAfterDelay();
    _scheduledBundlePublication = scheduled;
    unawaited(() async {
      try {
        final shouldRetry = await scheduled;
        if (!identical(_scheduledBundlePublication, scheduled)) return;
        _scheduledBundlePublication = null;
        if (shouldRetry ||
            (_bundleRevision > _publishedBundleRevision &&
                (_bundleRevision != requestedBundleRevision ||
                    _streamRevision != requestedStreamRevision))) {
          _scheduleBundlePublication();
        }
      } finally {
        if (identical(_scheduledBundlePublication, scheduled)) {
          _scheduledBundlePublication = null;
        }
      }
    }());
  }

  Future<bool> _publishPendingBundleAfterDelay() async {
    await Future<void>.delayed(_bundlePublicationCoalescingDelay);
    if (_bundleRevision <= _publishedBundleRevision ||
        await _engine.ownDeviceRetirementPending() ||
        await getAttributes().getConnection().getConnectionState() !=
            mox.XmppConnectionState.connected) {
      return false;
    }
    final revision = _bundleRevision;
    try {
      await _withPublicationAccess(_publishOwnBundleWithActivity);
    } on LegacyOmemoException catch (error, stackTrace) {
      if (error.failure != LegacyOmemoFailure.pepUnavailable) rethrow;
      logger.warning(
        'Legacy OMEMO bundle publication remains pending.',
        error,
        stackTrace,
      );
      return false;
    }
    if (revision > _publishedBundleRevision) {
      _publishedBundleRevision = revision;
    }
    return _bundleRevision > _publishedBundleRevision;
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
      final decryption = await _engine.decrypt(
        senderJid: fromJid.toBare().toString(),
        envelope: envelope,
      );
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
      final children = _withoutEncryptedContent(
        stanza.children,
      ).toList(growable: true);
      children.add(mox.XMLNode(tag: 'body', text: decryption.plaintext));
      return state
        ..stanza = stanza.copyWith(children: children)
        ..done = false
        ..skip = false
        ..encrypted = true
        ..encryptionError = null;
    } on LegacyOmemoException catch (error, stackTrace) {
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
      return state
        ..done = false
        ..skip = false
        ..encrypted = true
        ..encryptionError = error;
    }
  }

  Future<mox.StanzaHandlerData> _onOutgoingMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    if (state.extensions.get<LegacyOmemoEncryptionData>() == null) {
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
      final plaintext = stanza.firstTag('body')?.innerText();
      if (plaintext == null) {
        throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
      }
      final recipients = await _recipientsFor(to.toString());
      final envelope = await _encryptTextWithSessionRepair(
        peerJid: to.toString(),
        plaintext: plaintext,
        recipients: recipients,
      );
      final hasStorageHint = stanza.children.any(
        (child) =>
            child.xmlns == mox.messageProcessingHintsXmlns &&
            (child.tag == 'store' ||
                child.tag == 'no-store' ||
                child.tag == 'no-permanent-store'),
      );
      final children = _withoutEncryptedContent(stanza.children)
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
      if (!hasStorageHint) {
        children.add(
          mox.XMLNode.xmlns(
            tag: 'store',
            xmlns: mox.messageProcessingHintsXmlns,
          ),
        );
      }
      final transmittedStanza = stanza.copyWith(children: children);
      state.extensions.get<LegacyOmemoTransmissionData>()?.transmittedStanza =
          transmittedStanza;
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

  Future<Set<LegacyOmemoDeviceAddress>> _recipientsFor(String peerJid) async {
    final recipients = <LegacyOmemoDeviceAddress>{};
    final peerDevices = await _deviceListForRecipients(peerJid);
    for (final deviceId in peerDevices.deviceIds) {
      if (sameBareAddress(peerJid, _engine.accountJid) &&
          deviceId == _engine.deviceId) {
        continue;
      }
      final address = LegacyOmemoDeviceAddress(
        jid: peerJid,
        deviceId: deviceId,
      );
      if (await _prepareRecipientSession(address) &&
          (await _engine.trustFor(address))?.permitsEncryption == true) {
        recipients.add(address);
      }
    }
    if (recipients.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }
    final ownDevices = await _deviceListForRecipients(
      _engine.accountJid,
      allowMissing: true,
    );
    for (final deviceId in ownDevices.deviceIds) {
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
  }

  Future<LegacyOmemoEnvelope> _encryptTextWithSessionRepair({
    required String peerJid,
    required String plaintext,
    required Set<LegacyOmemoDeviceAddress> recipients,
  }) async {
    try {
      return await _engine.encryptText(
        plaintext: plaintext,
        recipients: recipients,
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
      return _engine.encryptText(
        plaintext: plaintext,
        recipients: await _recipientsFor(peerJid),
      );
    }
  }

  Future<bool> _prepareRecipientSession(
    LegacyOmemoDeviceAddress address,
  ) async {
    if (await _engine.hasSession(address)) return true;
    try {
      final bundle = await _fetchBundle(address);
      await _runWithActivity(
        mox.OmemoActivityOperation.persistRatchets,
        () => _engine.buildSession(address: address, bundle: bundle),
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

  Future<LegacyOmemoBundle> _fetchBundle(LegacyOmemoDeviceAddress address) =>
      _runWithActivity(
        mox.OmemoActivityOperation.fetchDeviceBundle,
        () => _fetchBundleWithoutActivity(address),
        jid: address.jid,
        deviceId: address.deviceId,
      );

  Future<LegacyOmemoBundle> _fetchBundleWithoutActivity(
    LegacyOmemoDeviceAddress address,
  ) async {
    final result = await _pubSubManager().getItems(
      mox.JID.fromString(address.jid),
      _pepCodec.bundleNode(address.deviceId),
      maxItems: 1,
    );
    if (result.isType<mox.PubSubError>()) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: address,
        cause: result.get<mox.PubSubError>(),
      );
    }
    final items = result.get<List<mox.PubSubItem>>();
    if (items.isEmpty || items.first.payload == null) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: address,
      );
    }
    return _pepCodec.decodeBundle(items.first.payload!);
  }

  Future<T> _runWithActivity<T>(
    mox.OmemoActivityOperation operation,
    Future<T> Function() action, {
    String? jid,
    int? deviceId,
  }) async {
    final connection = getAttributes().getConnection();
    LegacyOmemoException? failure;
    connection.emitOmemoActivity(
      mox.OmemoActivityEvent(
        operation: operation,
        stage: mox.OmemoActivityStage.start,
        jid: jid,
        deviceId: deviceId,
      ),
    );
    try {
      return await action();
    } on LegacyOmemoException catch (error) {
      failure = error;
      rethrow;
    } finally {
      connection.emitOmemoActivity(
        mox.OmemoActivityEvent(
          operation: operation,
          stage: mox.OmemoActivityStage.end,
          jid: jid,
          deviceId: deviceId,
          error: failure,
        ),
      );
    }
  }

  Future<mox.PubSubPublishOptions?> _publishOptionsFor(
    mox.PubSubManager pubSubManager,
    mox.JID ownJid,
  ) async {
    final features = await pubSubManager.discoverFeatures(ownJid.toBare());
    if (features?.contains(mox.pubsubPublishOptionsXmlns) ?? false) {
      return const mox.PubSubPublishOptions(accessModel: 'open');
    }
    return null;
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

  List<mox.XMLNode> _withoutEncryptedContent(List<mox.XMLNode> children) =>
      children
          .where(
            (child) =>
                child.tag != 'body' &&
                child.xmlns != LegacyOmemoCodec.namespace &&
                child.xmlns != _xhtmlImXmlns &&
                child.xmlns != mox.oobDataXmlns &&
                child.xmlns != mox.sfsXmlns &&
                (child.xmlns != mox.fallbackIndicationXmlns ||
                    child.attributes['for'] == _replyXmlns),
          )
          .toList(growable: true);
}

String _normalizedLegacyOmemoManagerJid(String jid) {
  final normalized = normalizedBareAddressValue(jid);
  if (normalized == null) {
    throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
  }
  return normalized;
}
