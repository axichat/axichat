// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'linked_xmpp_account_service.dart';

enum _LinkedXmppSessionPhase {
  idle,
  initialConnecting,
  reconnecting,
  syncing,
  connected,
  stopped,
}

enum _LinkedXmppMamArchiveFailure { cursorNotFound }

enum _LinkedXmppMamQueryPurpose {
  recentWindow,
  catchUp,
  chatHistory,
  accountDiscovery;

  LinkedXmppMessageDelivery get delivery => switch (this) {
    recentWindow ||
    chatHistory ||
    accountDiscovery => LinkedXmppMessageDelivery.historical,
    catchUp => LinkedXmppMessageDelivery.catchUp,
  };
}

final class _LinkedXmppArchivePage {
  _LinkedXmppArchivePage(this.purpose, this.onProgress);
  final _LinkedXmppMamQueryPurpose purpose;
  final HistorySaveProgress? onProgress;
  final handled = <String>{};
  final inserted = <String>{};

  void record(String id, LinkedXmppIngestionOutcome outcome) {
    final changed = handled.add(id);
    final added =
        outcome == LinkedXmppIngestionOutcome.insertedMessage &&
        inserted.add(id);
    if (changed || added) onProgress?.call(handled.length, inserted.length);
  }
}

final class _LinkedXmppSession {
  _LinkedXmppSession({
    required this.principalJid,
    required this.account,
    required this.password,
    required this.database,
    required this.messageService,
    required this.buildConnection,
    required this.buildEncryptionManagers,
    required this.onStatus,
    required this.onAvailabilityChanged,
    required this.onMamSyncState,
    required this.historyImports,
  });

  static const Duration _connectTimeout = Duration(seconds: 45);
  static const Duration _mamQueryTimeout = Duration(seconds: 30);
  static const int _recentWindowPageSize = 200;
  static const int _catchUpPageSize = 100;

  final String principalJid;
  final LinkedXmppAccount account;
  final String password;
  final XmppDatabase database;
  final MessageService messageService;
  final FutureOr<XmppConnection> Function() buildConnection;
  final FutureOr<List<mox.XmppManagerBase>> Function(
    String principalJid,
    String accountJid,
  )?
  buildEncryptionManagers;
  final void Function(LinkedXmppAccountStatus status) onStatus;
  final void Function() onAvailabilityChanged;
  final void Function(LinkedXmppMamSyncState state) onMamSyncState;
  final HistoryImports historyImports;
  final Logger _log = Logger('LinkedXmppSession');
  final AsyncQueue _bootstrapOperations = AsyncQueue();
  final AsyncQueue _archiveOperations = AsyncQueue();
  final Set<String> _accountDiscoveryUsedCursors = <String>{};
  final _mamQueries = <String, _LinkedXmppArchivePage>{};
  late final _LinkedXmppMamIngestionBarrier _mamIngestionBarrier =
      _LinkedXmppMamIngestionBarrier(isActiveQuery: _mamQueries.containsKey);
  late final AccountMamQueryGate _mamResultGate = AccountMamQueryGate(
    accountJid: () => account.accountJid,
  );
  final Map<String, Completer<void>> _mamPageCompletions =
      <String, Completer<void>>{};
  final Completer<void> _stopped = Completer<void>();
  Completer<void> _negotiation = Completer<void>();
  _LinkedXmppSessionPhase _phase = _LinkedXmppSessionPhase.idle;
  late bool _authenticationRecorded = account.authenticatedAt != null;
  late final LinkedXmppRosterStateManager _rosterState;
  bool _archiveAvailable = false;
  Future<bool>? _archiveDiscovery;
  Future<void>? _archiveCatchUp;
  int? _archiveStartedEpoch;
  bool _bootstrapOnNegotiation = false;
  XmppConnection? _connection;
  _LinkedXmppPresenceManager? _presenceManager;
  StreamIterator<mox.XmppEvent>? _eventIterator;
  Future<void>? _eventPump;
  StreamSubscription<mox.OmemoActivityEvent>? _omemoActivitySubscription;
  int _negotiatedStreamEpoch = 0;
  XmppPingController? _pingController;

  bool matches({
    required LinkedXmppAccount account,
    required String password,
  }) =>
      this.password == password &&
      this.account.principalJid == account.principalJid &&
      this.account.accountJid == account.accountJid &&
      this.account.enabled == account.enabled &&
      this.account.hostOverride == account.hostOverride &&
      this.account.portOverride == account.portOverride &&
      this.account.endpointSecurity == account.endpointSecurity;

  Future<void> start() async {
    try {
      _bootstrapOnNegotiation = true;
      await _connect();
      final eventPump = _eventPump;
      if (eventPump != null) {
        await eventPump;
      }
    } on LegacyOmemoException catch (error) {
      throw LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
        error,
      );
    }
  }

  XmppConnection? get outboundConnection =>
      _phase == _LinkedXmppSessionPhase.syncing ||
          _phase == _LinkedXmppSessionPhase.connected
      ? _connection
      : null;

  bool get canRetireOwnEncryptionDevice =>
      outboundConnection?.getManager<LegacyOmemoManager>()?.isInitialized ==
      true;

  bool get canQueryArchive => outboundConnection != null && _archiveAvailable;

  bool get canImportHistory =>
      canQueryArchive && _archiveStartedEpoch == _negotiatedStreamEpoch;

  Future<void> retireOwnEncryptionDevice() async {
    if (_phase == _LinkedXmppSessionPhase.idle) {
      await _connect();
      try {
        await _untilStopped(_negotiation.future.timeout(_connectTimeout));
      } on TimeoutException catch (error) {
        throw LinkedXmppAccountException(
          LinkedXmppAccountFailure.connection,
          error,
        );
      }
    } else if (!canRetireOwnEncryptionDevice) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final connection = _connection;
    if (connection == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final legacyOmemo = connection.getManagerById<LegacyOmemoManager>(
      LegacyOmemoManager.managerId,
    );
    if (legacyOmemo == null) return;
    try {
      await _untilStopped(legacyOmemo.retireOwnDevice());
    } on LegacyOmemoException catch (error) {
      throw LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
        error,
      );
    }
  }

  Future<void> _connect() {
    if (_phase != _LinkedXmppSessionPhase.idle) {
      throw StateError('A linked XMPP session can only be started once.');
    }
    _phase = _LinkedXmppSessionPhase.initialConnecting;
    onStatus(LinkedXmppAccountStatus.connecting);
    return _setUpConnection();
  }

  static Future<void> configureLogin(
    XmppConnection connection,
    LinkedXmppAccount account,
    String password,
  ) async {
    connection.connectionSettings = XmppConnectionSettings(
      jid: mox.JID.fromString(account.accountJid),
      password: password,
      host: account.hostOverride,
      port: account.portOverride,
      endpointSecurity: switch (account.endpointSecurity) {
        LinkedXmppEndpointSecurity.startTls => XmppEndpointSecurity.startTls,
        LinkedXmppEndpointSecurity.directTls => XmppEndpointSecurity.directTls,
        null => null,
      },
    );

    await connection.registerManagers([SessionStreamManagementManager()]);
    await connection.registerFeatureNegotiators(<mox.XmppFeatureNegotiatorBase>[
      XmppTlsRequirementNegotiator(),
      XmppStartTlsNegotiator(),
      mox.SaslScramNegotiator(30, '', '', mox.ScramHashType.sha512),
      mox.SaslScramNegotiator(20, '', '', mox.ScramHashType.sha256),
      mox.SaslScramNegotiator(10, '', '', mox.ScramHashType.sha1),
      mox.SaslPlainNegotiator(),
      mox.Sasl2Negotiator(),
      mox.Bind2Negotiator()..tag = 'axichat-linked',
      mox.StreamManagementNegotiator(),
      mox.ResourceBindingNegotiator(
        requestedResource: XmppService.generateResource(),
      ),
    ]);
  }

  Future<void> _setUpConnection() async {
    final connection = await buildConnection();
    XmppConnection? unownedConnection = connection;
    try {
      _throwIfStopped();
      await configureLogin(connection, account, password);
      _throwIfStopped();

      final encryptionManagers =
          await buildEncryptionManagers?.call(
            principalJid,
            account.accountJid,
          ) ??
          const <mox.XmppManagerBase>[];
      _throwIfStopped();
      final presenceManager = _LinkedXmppPresenceManager();
      bool isCurrentRosterStream() =>
          _phase != _LinkedXmppSessionPhase.stopped &&
          identical(_connection, connection) &&
          messageService.myJid == principalJid;
      _rosterState = LinkedXmppRosterStateManager(
        accountJid: account.accountJid,
        database: database,
        isCurrent: isCurrentRosterStream,
      );
      await connection.registerManagers(<mox.XmppManagerBase>[
        _mamIngestionBarrier,
        mox.DiscoManager(const <mox.Identity>[
          mox.Identity(category: 'client', type: 'pc'),
        ]),
        XmppKeepAliveManager(),
        XmppRosterManager(_rosterState, isCurrent: isCurrentRosterStream),
        LinkedXmppBlockingManager(
          streamEpoch: () =>
              outboundConnection != null && messageService.myJid == principalJid
              ? _negotiatedStreamEpoch
              : null,
          save: (jids) =>
              database.replaceLinkedXmppBlocks(account.accountJid, jids),
          onAvailabilityChanged: () {
            onAvailabilityChanged();
            _startArchiveWhenReady(connection, _negotiatedStreamEpoch);
          },
        ),
        presenceManager,
        PubSubManager(),
        ...encryptionManagers,
        _mamResultGate,
        ...buildDirectMessageManagers(),
        mox.EntityCapabilitiesManager(XmppService.entityCapabilitiesNode),
      ]);
      connection
          .getManager<mox.MessageManager>()
          ?.registerMessageSendingCallback(
            messageDeliveryReceiptRequestSendingCallback,
          );
      _throwIfStopped();

      _connection = connection;
      unownedConnection = null;
      _presenceManager = presenceManager;
      _omemoActivitySubscription = connection.omemoActivityStream.listen(
        (event) => messageService.emitOmemoActivity(
          event,
          accountJid: account.accountJid,
        ),
      );
      _pingController = XmppPingController(
        connection: () => connection,
        isConnected: () => identical(outboundConnection, connection),
        onConnectionFailure: () async {
          if (!identical(_connection, connection) ||
              _phase == _LinkedXmppSessionPhase.stopped) {
            return;
          }
          _pingController?.stop();
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.error);
          await connection.requestReconnect(ReconnectTrigger.autoFailure);
        },
        logger: _log,
        operationNamePrefix: 'LinkedXmppSession',
      );
      final iterator = StreamIterator<mox.XmppEvent>(
        connection.asBroadcastStream(),
      );
      _eventIterator = iterator;
      _eventPump = _pumpEvents(iterator);

      final initialConnect = connection.connect(
        shouldReconnect: true,
        waitUntilLogin: false,
        enableReconnectOnSuccess: true,
      );
      try {
        final result = await _untilStopped(
          initialConnect.timeout(_connectTimeout),
        );
        if (!result.isType<bool>() || !result.get<bool>()) {
          _log.fine(
            'Initial linked XMPP connection did not complete; retaining the '
            'session for its automatic reconnect policy.',
          );
        }
      } on TimeoutException catch (error, stackTrace) {
        Error.throwWithStackTrace(
          LinkedXmppAccountException(
            LinkedXmppAccountFailure.connection,
            error,
          ),
          stackTrace,
        );
      }
    } finally {
      final connectionToDispose = unownedConnection;
      if (connectionToDispose != null) {
        try {
          await connectionToDispose.disableReconnectAndQuiesce();
        } finally {
          await _disposeConnection(connectionToDispose);
        }
      }
    }
  }

  Future<void> close() async {
    if (_phase == _LinkedXmppSessionPhase.stopped) return;
    _phase = _LinkedXmppSessionPhase.stopped;
    _archiveAvailable = false;
    _pingController?.stop();
    _presenceManager?.discardPendingInitialPresence();
    _negotiatedStreamEpoch += 1;
    if (!_stopped.isCompleted) {
      _stopped.complete();
    }
    final iterator = _eventIterator;
    _eventIterator = null;
    final connection = _connection;
    _connection = null;
    _presenceManager = null;
    _eventPump = null;
    _pingController = null;
    final omemoActivitySubscription = _omemoActivitySubscription;
    _omemoActivitySubscription = null;
    _mamIngestionBarrier.cancelPendingIngestions();
    _mamResultGate.reset();
    _mamQueries.clear();
    _mamPageCompletions.clear();
    try {
      if (iterator != null) {
        await iterator.cancel();
      }
    } finally {
      try {
        if (connection != null) {
          await connection.disableReconnectAndQuiesce();
        }
      } finally {
        try {
          if (connection != null) {
            await _disposeConnection(connection);
          }
        } finally {
          await omemoActivitySubscription?.cancel();
        }
      }
    }
  }

  Future<void> _disposeConnection(XmppConnection connection) async {
    try {
      await connection.dispose();
    } finally {
      await connection.socketWrapper.closeStreams();
    }
  }

  Future<void> _pumpEvents(StreamIterator<mox.XmppEvent> iterator) async {
    Future<bool>? nextEvent;
    while (_phase != _LinkedXmppSessionPhase.stopped &&
        identical(_eventIterator, iterator)) {
      nextEvent ??= iterator.moveNext();
      final moved = await nextEvent;
      nextEvent = null;
      if (!moved) break;
      final event = iterator.current;
      if (_phase == _LinkedXmppSessionPhase.stopped ||
          !identical(_eventIterator, iterator)) {
        return;
      }
      if (event is mox.SubscriptionRequestReceivedEvent) {
        if (outboundConnection != null &&
            messageService.myJid == principalJid) {
          await database.saveRosterSubscriptionRequest(
            accountJid: account.accountJid,
            requesterJid: event.from.toBare().toString(),
          );
        }
        continue;
      }
      if (event is mox.SubscriptionRevocationRequestEvent) {
        final peer = validatedBareAddress(event.from.toBare().toString());
        if (peer != null &&
            outboundConnection != null &&
            messageService.myJid == principalJid) {
          await database.deleteInvite(
            accountJid: account.accountJid,
            jid: peer,
          );
        }
        continue;
      }
      if (event is mox.MessageEvent) {
        await _ingestMessage(event);
        final connection = _connection;
        if (connection != null) {
          await messageService.acknowledgeXmppMessage(
            event: event,
            accountJid: account.accountJid,
            connection: connection,
          );
        }
        _mamIngestionBarrier.acknowledgeIngestion(event);
        continue;
      }
      if (event is mox.DeliveryReceiptReceivedEvent ||
          event is mox.ChatMarkerEvent ||
          event is XmppTransportChatMarkerEvent ||
          event is mox.StanzaAckedEvent ||
          event is mox.StanzaSendingCancelledEvent) {
        await messageService.ingestLinkedXmppProtocolEvent(
          event: event,
          accountJid: account.accountJid,
        );
        continue;
      }
      if (event is mox.NonRecoverableErrorEvent) {
        throw LinkedXmppAccountException(
          _isAuthenticationError(event.error)
              ? LinkedXmppAccountFailure.authentication
              : LinkedXmppAccountFailure.connection,
          event.error,
        );
      }
      if (event is mox.MAMQueryCompleteEvent) {
        final completion = _mamPageCompletions.remove(event.queryId);
        if (completion != null && !completion.isCompleted) {
          completion.complete();
        }
        continue;
      }
      if (event is LegacyOmemoPublicationChangedEvent) {
        if (_phase == _LinkedXmppSessionPhase.connected &&
            identical(
              _connection?.getManager<LegacyOmemoManager>(),
              event.manager,
            ) &&
            event.manager.isCurrentPublicationStream(event.streamRevision)) {
          onStatus(
            event.manager.ownDeviceReady
                ? LinkedXmppAccountStatus.connected
                : LinkedXmppAccountStatus.encryptionUnavailable,
          );
        }
        continue;
      }
      if (event is mox.ConnectionStateChangedEvent) {
        if (event.state == mox.XmppConnectionState.connecting &&
            _phase != _LinkedXmppSessionPhase.initialConnecting) {
          _pingController?.stop();
          _presenceManager?.discardPendingInitialPresence();
          _negotiatedStreamEpoch += 1;
          _archiveAvailable = false;
          _archiveDiscovery = null;
          _archiveCatchUp = null;
          if (_negotiation.isCompleted) _negotiation = Completer<void>();
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.connecting);
        } else if ((event.state == mox.XmppConnectionState.error ||
            event.state == mox.XmppConnectionState.notConnected)) {
          _pingController?.stop();
          _presenceManager?.discardPendingInitialPresence();
          _negotiatedStreamEpoch += 1;
          _archiveAvailable = false;
          _archiveDiscovery = null;
          _archiveCatchUp = null;
          if (_negotiation.isCompleted) _negotiation = Completer<void>();
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.error);
        }
        continue;
      }
      if (event is mox.StreamNegotiationsDoneEvent) {
        if (!event.resumed) _rosterState.resetSnapshot();
        await _connection?.completeReconnect();
        _archiveAvailable = false;
        _archiveDiscovery = null;
        _archiveCatchUp = null;
        _negotiatedStreamEpoch += 1;
        final streamEpoch = _negotiatedStreamEpoch;
        _phase = _LinkedXmppSessionPhase.syncing;
        onStatus(LinkedXmppAccountStatus.syncing);
        if (!_negotiation.isCompleted) {
          if (!_authenticationRecorded) {
            await database.markLinkedXmppAccountAuthenticated(
              principalJid: principalJid,
              accountJid: account.accountJid,
            );
            _authenticationRecorded = true;
          }
          _negotiation.complete();
        }
        fireAndForget(
          () => messageService.retryPendingXmppAcknowledgementsForAccount(
            account.accountJid,
          ),
          operationName: 'LinkedXmppSession.retryPendingAcknowledgements',
        );
        if (_bootstrapOnNegotiation) {
          fireAndForget(
            () => _bootstrapOperations.run(() async {
              try {
                await _bootstrap(streamEpoch, event);
              } on LinkedXmppAccountException {
                if (_isCurrentStream(streamEpoch)) rethrow;
              } on LegacyOmemoException {
                if (_isCurrentStream(streamEpoch)) rethrow;
              }
            }),
            operationName: 'LinkedXmppSession.bootstrap',
          );
        }
      }
    }
    if (_phase != _LinkedXmppSessionPhase.stopped &&
        identical(_eventIterator, iterator)) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
  }

  Future<void> _ingestMessage(mox.MessageEvent event) async {
    final mam = event.extensions.get<mox.MAMContextData>();
    final queryId = mam?.queryId?.trim();
    final LinkedXmppMessageDelivery delivery;
    final String? mamId;
    if (mam?.isFromMAM == true) {
      final page = _mamQueries[queryId];
      if (page == null) {
        return;
      }
      final archiveMamId = mam?.mamId;
      if (archiveMamId == null ||
          archiveMamId.isEmpty ||
          page.handled.contains(archiveMamId)) {
        return;
      }
      mamId = archiveMamId;
      delivery = page.purpose.delivery;
    } else {
      mamId = null;
      delivery = LinkedXmppMessageDelivery.live;
    }
    final outcome = await messageService.ingestLinkedXmppMessage(
      event: event,
      accountJid: account.accountJid,
      delivery: delivery,
    );

    if (mamId != null) _mamQueries[queryId]?.record(mamId, outcome);
  }

  Future<void> _bootstrap(
    int streamEpoch,
    mox.StreamNegotiationsDoneEvent negotiation,
  ) async {
    final connection = _connection;
    if (connection == null || !_isCurrentStream(streamEpoch)) {
      return;
    }
    _pingController?.setConnected(true);
    final legacyOmemo = connection.getManagerById<LegacyOmemoManager>(
      LegacyOmemoManager.managerId,
    );
    final blocking = connection.getManagerById<LinkedXmppBlockingManager>(
      mox.blockingManager,
    );
    if (blocking != null) {
      fireAndForget(
        blocking.refresh,
        operationName: 'LinkedXmppSession.blocklistBootstrap',
      );
    }
    fireAndForget(() async {
      await _discoverArchive(connection, streamEpoch);
    }, operationName: 'LinkedXmppSession.archiveBootstrap');
    Future<void> refreshRoster() async {
      try {
        await connection.refreshLinkedRoster();
      } on XmppException {
      } on TimeoutException {
      }
    }

    await Future.wait<void>([
      if (!_rosterState.hasSnapshot) refreshRoster(),
      _attemptCarbons(connection),
      _resolveOmemoReadiness(legacyOmemo),
    ]);
    if (!_isCurrentStream(streamEpoch)) return;
    final presenceManager = _presenceManager;
    if (presenceManager == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    await presenceManager.releaseInitialPresence(negotiation);
    if (!_isCurrentStream(streamEpoch)) return;
    _phase = _LinkedXmppSessionPhase.connected;
    onStatus(
      legacyOmemo?.ownDeviceReady == true
          ? LinkedXmppAccountStatus.connected
          : LinkedXmppAccountStatus.encryptionUnavailable,
    );
  }

  Future<bool> _attemptCarbons(XmppConnection connection) async {
    final carbons = connection.getManagerById<mox.CarbonsManager>(
      mox.carbonsManager,
    );
    if (carbons == null) {
      return false;
    }
    try {
      if (!await carbons.isSupported()) {
        return false;
      }
      final enabled = await carbons.enableCarbons();
      return enabled;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Linked XMPP Carbons enablement failed; live sending remains '
        'available.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<bool> _discoverArchive(XmppConnection connection, int epoch) =>
      _archiveDiscovery ??= _resolveArchiveReadiness(connection, epoch);

  Future<bool> _resolveArchiveReadiness(
    XmppConnection connection,
    int epoch,
  ) async {
    final manager = connection.getManagerById<mox.MAMManager>(mox.mamManager);
    final disco = connection.getManagerById<mox.DiscoManager>(mox.discoManager);
    if (manager == null || disco == null) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    try {
      final bareSupported = await disco
          .supportsFeature(
            mox.JID.fromString(account.accountJid).toBare(),
            mox.mamXmlns,
          )
          .timeout(_mamQueryTimeout);
      final supported =
          bareSupported ||
          await manager.isSupported().timeout(_mamQueryTimeout);
      if (!_isCurrentStream(epoch)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.connection,
        );
      }
      _archiveAvailable = supported;
      if (supported) onAvailabilityChanged();
      _startArchiveWhenReady(connection, epoch);
      return supported;
    } on Exception {
      if (_isCurrentStream(epoch)) _archiveDiscovery = null;
      rethrow;
    }
  }

  Future<void> refreshForHome() async {
    if (_phase == _LinkedXmppSessionPhase.reconnecting) {
      await _connection?.requestReconnect(ReconnectTrigger.immediateRetry);
    }
    await _untilStopped(_negotiation.future.timeout(_connectTimeout));
    final connection = outboundConnection;
    if (connection == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final epoch = _negotiatedStreamEpoch;
    if (!await _untilStopped(_discoverArchive(connection, epoch))) return;
    final manager = connection.getManagerById<mox.MAMManager>(mox.mamManager);
    if (manager == null || !_isCurrentStream(epoch)) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    await _untilStopped(_catchUpArchive(manager, epoch));
  }

  Future<void> _catchUpArchive(mox.MAMManager manager, int epoch) =>
      _archiveCatchUp ??= _archiveOperations.run(() async {
        try {
          if (!_isCurrentStream(epoch)) {
            throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.connection,
            );
          }
          await _ensureArchiveBlocklist();
          await _syncArchive(
            manager,
            streamEpoch: epoch,
            seenCursors: <String>{},
          );
          if (!_isCurrentStream(epoch)) {
            throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.connection,
            );
          }
        } finally {
          if (_isCurrentStream(epoch)) _archiveCatchUp = null;
        }
      });

  void _startArchiveWhenReady(XmppConnection connection, int streamEpoch) {
    if (!_isCurrentStream(streamEpoch) ||
        !_archiveAvailable ||
        _archiveStartedEpoch == streamEpoch) {
      return;
    }
    final blocking = connection.getManagerById<LinkedXmppBlockingManager>(
      mox.blockingManager,
    );
    if (blocking != null && !blocking.hasResolvedSupport) return;
    final manager = connection.getManagerById<mox.MAMManager>(mox.mamManager);
    if (manager == null) return;
    _archiveStartedEpoch = streamEpoch;
    fireAndForget(
      () => _catchUpArchive(manager, streamEpoch),
      operationName: 'LinkedXmppSession.archiveCatchUp',
    );
  }

  Future<void> _ensureArchiveBlocklist() async {
    final blocking = outboundConnection
        ?.getManagerById<LinkedXmppBlockingManager>(mox.blockingManager);
    if (blocking == null || blocking.hasResolvedSupport) return;
    try {
      await blocking.refresh();
    } on Exception catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    }
    if (!blocking.hasResolvedSupport) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
  }

  Future<bool> _resolveOmemoReadiness(LegacyOmemoManager? manager) async {
    if (manager == null) return false;
    try {
      await manager.ensureOwnDevicePublished();
      return true;
    } on LegacyOmemoException catch (error, stackTrace) {
      _log.warning(
        'Legacy OMEMO publication is unavailable for this linked account; '
        'plaintext traffic remains available.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<void> retryInitialArchive(int limit) =>
      _archiveOperations.run(() async {
        final epoch = _negotiatedStreamEpoch;
        final manager = outboundConnection?.getManagerById<mox.MAMManager>(
          mox.mamManager,
        );
        if (!canQueryArchive || manager == null) {
          throw const HistoryImportUnavailable();
        }
        final saved = await database.getLinkedXmppMamSyncState(
          principalJid: principalJid,
          accountJid: account.accountJid,
        );
        if (!_isCurrentStream(epoch)) throw const HistoryImportUnavailable();
        if (saved?.phase.needsRecentWindow == false) return;
        await _ensureArchiveBlocklist();
        await _syncArchive(
          manager,
          streamEpoch: epoch,
          initialLimit: limit,
          seenCursors: <String>{},
        );
      });

  Future<void> _syncArchive(
    mox.MAMManager manager, {
    required int streamEpoch,
    required Set<String> seenCursors,
    int initialLimit = _recentWindowPageSize,
    bool drainCatchUp = false,
  }) async {
    final storedState = await database.getLinkedXmppMamSyncState(
      principalJid: principalJid,
      accountJid: account.accountJid,
    );
    if (!_isCurrentStream(streamEpoch)) return;
    late LinkedXmppMamSyncState state;
    if (storedState == null) {
      state = LinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
        phase: LinkedXmppMamSyncPhase.baselineInProgress,
        updatedAt: DateTime.timestamp(),
      );
      await _saveMamSyncState(state);
      if (!_isCurrentStream(streamEpoch)) return;
    } else {
      state = storedState;
      onMamSyncState(state);
    }

    if (state.phase.needsRecentWindow) {
      _accountDiscoveryUsedCursors.clear();
      await historyImports.import(
        source: HistorySource(MessageTransport.xmpp, account.accountJid),
        limit: initialLimit,
        fetch: (size, saving) async {
          final recentWindow = await _queryArchivePage(
            manager: manager,
            purpose: _LinkedXmppMamQueryPurpose.recentWindow,
            onProgress: saving,
            before: state.phase.needsRecentWindow ? '' : state.archiveCursor!,
            pageSize: size,
            streamEpoch: streamEpoch,
          );
          if (!_isCurrentStream(streamEpoch)) {
            throw const HistoryImportUnavailable();
          }
          final recentPage = recentWindow.page;
          final beforeCursor = recentPage.firstId;
          final catchUpCursor = recentPage.lastId;
          if (recentWindow.hasMessages &&
              (catchUpCursor == null || catchUpCursor.isEmpty)) {
            throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.archive,
            );
          }
          if (!recentPage.complete &&
              (!recentWindow.hasMessages ||
                  beforeCursor == null ||
                  beforeCursor.isEmpty ||
                  _accountDiscoveryUsedCursors.contains(beforeCursor))) {
            throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.archive,
            );
          }
          state = LinkedXmppMamSyncState(
            principalJid: principalJid,
            accountJid: account.accountJid,
            archiveCursor: recentPage.complete ? null : beforeCursor,
            catchUpCursor: state.phase.needsRecentWindow
                ? (recentWindow.hasMessages ? catchUpCursor : null)
                : state.catchUpCursor,
            phase: recentPage.complete
                ? LinkedXmppMamSyncPhase.recentWindowExhausted
                : LinkedXmppMamSyncPhase.recentWindowAvailable,
            catchUpSince: _newestMamServerTimestamp(
              state.catchUpSince,
              recentWindow.newestServerTimestamp,
            ),
            updatedAt: DateTime.timestamp(),
          );
          await _saveMamSyncState(state);
          if (!recentPage.complete) {
            _accountDiscoveryUsedCursors.add(beforeCursor!);
          }
          return HistoryPage(
            recentPage.checked,
            recentPage.added,
            recentPage.complete,
          );
        },
      );
      if (!_isCurrentStream(streamEpoch)) return;
    }

    var cursor = state.catchUpCursor;
    var restarted = false;
    if (cursor != null && cursor.isNotEmpty) {
      seenCursors.add(cursor);
    }
    while (_isCurrentStream(streamEpoch)) {
      late ({
        MamPageResult page,
        bool hasMessages,
        DateTime? newestServerTimestamp,
      })
      result;
      try {
        result = await _queryArchivePage(
          manager: manager,
          purpose: _LinkedXmppMamQueryPurpose.catchUp,
          after: cursor,
          start: cursor == null ? state.catchUpSince : null,
          pageSize: _catchUpPageSize,
          streamEpoch: streamEpoch,
        );
      } on LinkedXmppAccountException catch (error) {
        if (restarted ||
            cursor == null ||
            error.wrapped != _LinkedXmppMamArchiveFailure.cursorNotFound) {
          rethrow;
        }
        restarted = true;
        cursor = null;
        seenCursors.clear();
        continue;
      }
      if (!_isCurrentStream(streamEpoch)) return;
      final page = result.page;
      final nextCursor = page.lastId;
      if (result.hasMessages && (nextCursor == null || nextCursor.isEmpty)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      if (result.hasMessages && !seenCursors.add(nextCursor!)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      if (!page.complete && !result.hasMessages) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      state = LinkedXmppMamSyncState(
        principalJid: state.principalJid,
        accountJid: state.accountJid,
        archiveCursor: state.archiveCursor,
        catchUpCursor: result.hasMessages ? nextCursor : cursor,
        phase: state.phase,
        catchUpSince: _newestMamServerTimestamp(
          state.catchUpSince,
          result.newestServerTimestamp,
        ),
        updatedAt: DateTime.timestamp(),
      );
      await _saveMamSyncState(state);
      if (page.complete) return;
      if (drainCatchUp) {
        cursor = nextCursor;
        continue;
      }
      if (_isCurrentStream(streamEpoch)) {
        fireAndForget(
          () => _archiveOperations.run(() async {
            if (_isCurrentStream(streamEpoch)) {
              await _syncArchive(
                manager,
                streamEpoch: streamEpoch,
                seenCursors: seenCursors,
              );
            }
          }),
          operationName: 'LinkedXmppSession.continueArchiveCatchUp',
        );
      }
      return;
    }
  }

  DateTime? _newestMamServerTimestamp(DateTime? current, DateTime? candidate) {
    if (candidate == null) return current;
    if (current == null || candidate.isAfter(current)) {
      return candidate.toUtc();
    }
    return current.toUtc();
  }

  Future<MamPageResult> loadOlderConversations({
    required int pageSize,
    HistorySaveProgress? onProgress,
  }) => _archiveOperations.run(() async {
    if (!canQueryArchive) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    await _ensureArchiveBlocklist();
    var syncState = await database.getLinkedXmppMamSyncState(
      principalJid: principalJid,
      accountJid: account.accountJid,
    );
    if (syncState == null || syncState.phase.needsRecentWindow) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    if (syncState.phase.hasCompleteLocalArchive) {
      return const MamPageResult(complete: true);
    }
    if (!syncState.phase.canDiscoverOlder) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    final beforeCursor = syncState.archiveCursor;
    if (beforeCursor == null || beforeCursor.isEmpty) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    _accountDiscoveryUsedCursors.add(beforeCursor);
    late MamPageResult result;
    try {
      result = await _fetchArchivePage(
        purpose: _LinkedXmppMamQueryPurpose.accountDiscovery,
        before: beforeCursor,
        pageSize: pageSize,
        onProgress: onProgress,
      );
    } on LinkedXmppAccountException catch (error) {
      if (error.wrapped != _LinkedXmppMamArchiveFailure.cursorNotFound) rethrow;
      final manager = _connection?.getManagerById<mox.MAMManager>(
        mox.mamManager,
      );
      if (manager == null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.connection,
        );
      }
      await _syncArchive(
        manager,
        streamEpoch: _negotiatedStreamEpoch,
        seenCursors: {},
        drainCatchUp: true,
      );
      syncState = await database.getLinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
      );
      if (syncState == null || syncState.archiveCursor != beforeCursor) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      result = await _fetchArchivePage(
        purpose: _LinkedXmppMamQueryPurpose.accountDiscovery,
        before: '',
        end: syncState.catchUpSince,
        pageSize: pageSize,
        onProgress: onProgress,
      );
      _accountDiscoveryUsedCursors.clear();
    }
    final nextCursor = result.firstId;
    if (!result.complete &&
        (nextCursor == null ||
            nextCursor.isEmpty ||
            _accountDiscoveryUsedCursors.contains(nextCursor))) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    final nextState = LinkedXmppMamSyncState(
      principalJid: syncState.principalJid,
      accountJid: syncState.accountJid,
      archiveCursor: result.complete ? null : nextCursor,
      catchUpCursor: syncState.catchUpCursor,
      phase: result.complete
          ? LinkedXmppMamSyncPhase.recentWindowExhausted
          : LinkedXmppMamSyncPhase.recentWindowAvailable,
      catchUpSince: syncState.catchUpSince,
      updatedAt: DateTime.timestamp(),
    );
    await _saveMamSyncState(nextState);
    if (nextCursor != null) {
      _accountDiscoveryUsedCursors.add(nextCursor);
    }
    return MamPageResult(
      complete: result.complete,
      firstId: nextCursor,
      lastId: result.lastId,
      count: result.count,
      checked: result.checked,
      added: result.added,
    );
  });

  Future<void> catchUpConversation({
    required String peerJid,
    required int pageSize,
    required bool Function() isCurrent,
  }) {
    final epoch = _negotiatedStreamEpoch;
    bool current() => isCurrent() && _isCurrentStream(epoch);
    return _archiveOperations.run(() async {
      if (!current()) throw XmppAbortedException();
      final saved = await database.getLinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
      );
      if (!current()) throw XmppAbortedException();
      final since = saved?.catchUpSince?.toUtc();
      final cursor = since == null ? saved?.catchUpCursor : null;
      final latestOnly =
          since == null &&
          cursor == null &&
          (saved == null || saved.phase.needsRecentWindow);
      Future<MamPageResult> read(String? after) => _fetchArchivePage(
        peerJid: peerJid,
        start: since,
        before: latestOnly ? '' : null,
        after: after,
        pageSize: pageSize,
        purpose: latestOnly
            ? _LinkedXmppMamQueryPurpose.recentWindow
            : _LinkedXmppMamQueryPurpose.catchUp,
      );
      if (latestOnly) {
        await read(null);
        if (!current()) throw XmppAbortedException();
        return;
      }
      await catchUpMamPages(read, isCurrent: current, initialAfter: cursor);
    });
  }

  Future<MamPageResult> fetchHistoricalArchivePage({
    String? peerJid,
    required String before,
    required int pageSize,
  }) => _archiveOperations.run(
    () => _fetchArchivePage(
      purpose: peerJid == null
          ? _LinkedXmppMamQueryPurpose.accountDiscovery
          : _LinkedXmppMamQueryPurpose.chatHistory,
      peerJid: peerJid,
      before: before,
      pageSize: pageSize,
    ),
  );

  Future<MamPageResult> _fetchArchivePage({
    required _LinkedXmppMamQueryPurpose purpose,
    String? peerJid,
    DateTime? start,
    DateTime? end,
    String? after,
    String? before,
    required int pageSize,
    HistorySaveProgress? onProgress,
  }) async {
    if (!canQueryArchive) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    await _ensureArchiveBlocklist();
    final manager = _connection?.getManagerById<mox.MAMManager>(mox.mamManager);
    if (manager == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.mamUnsupported,
      );
    }
    final streamEpoch = _negotiatedStreamEpoch;
    final result = await _queryArchivePage(
      manager: manager,
      purpose: purpose,
      before: before,
      after: after,
      withJid: peerJid,
      start: start,
      end: end,
      onProgress: onProgress,
      pageSize: pageSize,
      streamEpoch: streamEpoch,
    );
    if (!_isCurrentStream(streamEpoch)) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    return result.page;
  }

  Future<
    ({MamPageResult page, bool hasMessages, DateTime? newestServerTimestamp})
  >
  _queryArchivePage({
    required mox.MAMManager manager,
    required _LinkedXmppMamQueryPurpose purpose,
    HistorySaveProgress? onProgress,
    String? before,
    String? after,
    DateTime? start,
    DateTime? end,
    String? withJid,
    required int pageSize,
    required int streamEpoch,
  }) async {
    final connection = _connection;
    if (connection == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final queryId = 'axi-linked-${connection.generateId()}';
    final pageCompletion = Completer<void>();
    final page = _LinkedXmppArchivePage(purpose, onProgress);
    _mamQueries[queryId] = page;
    _mamPageCompletions[queryId] = pageCompletion;
    final omemoManager = connection.getManager<LegacyOmemoManager>();
    omemoManager?.beginArchiveQuery(queryId);
    try {
      final result = await _mamResultGate.query(
        queryId,
        limit: pageSize,
        fetch: () => _untilStopped(
          manager
              .queryArchive(
                options: mox.MAMQueryOptions(
                  withJid: withJid == null ? null : mox.JID.fromString(withJid),
                  formType: mox.mamXmlns,
                  forceForm: true,
                  queryId: queryId,
                  start: start,
                  end: end,
                ),
                rsm: mox.ResultSetManagement(
                  before: before,
                  after: after,
                  max: pageSize,
                ),
                timeout: _mamQueryTimeout,
              )
              .timeout(_mamQueryTimeout),
        ),
      );
      if (result == null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      onProgress?.call(
        page.handled.length,
        page.inserted.length,
        page: (length: result.entries.length, complete: result.complete),
      );
      await waitForMamIngestion(
        pageCompletion.future,
        checked: () => page.handled.length,
        idleTimeout: _mamQueryTimeout,
        untilDisconnected: _untilStopped<void>,
      );
      DateTime? newestServerTimestamp;
      for (final entry in result.entries) {
        newestServerTimestamp = _newestMamServerTimestamp(
          newestServerTimestamp,
          entry.timestamp,
        );
        if (page.handled.contains(entry.id)) continue;
        final message = entry.message;
        if (message == null) {
          page.record(entry.id, LinkedXmppIngestionOutcome.skipped);
        } else if (MessageStanzaManager.consumesArchiveMessage(
          message,
          isMucJid: omemoManager?.isMucJid,
        )) {
          page.record(entry.id, LinkedXmppIngestionOutcome.protocolOnly);
        } else {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.archive,
          );
        }
      }
      final rsm = result.rsm;
      return (
        page: MamPageResult(
          complete: result.complete,
          firstId: rsm?.first,
          lastId: rsm?.last,
          count: rsm?.count,
          checked: result.entries.length,
          added: page.inserted.length,
        ),
        hasMessages: result.entries.isNotEmpty,
        newestServerTimestamp: newestServerTimestamp,
      );
    } on MamPageFailure catch (reason) {
      throw LinkedXmppAccountException(
        LinkedXmppAccountFailure.archive,
        reason == MamPageFailure.expiredCursor
            ? _LinkedXmppMamArchiveFailure.cursorNotFound
            : reason,
      );
    } on TimeoutException catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } on mox.StanzaError catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } on StateError catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } finally {
      _mamQueries.remove(queryId);
      omemoManager?.finishArchiveQuery(queryId);
      _mamIngestionBarrier.finishQuery(queryId);
      if (identical(_mamPageCompletions[queryId], pageCompletion)) {
        _mamPageCompletions.remove(queryId);
      }
    }
  }

  Future<void> _saveMamSyncState(LinkedXmppMamSyncState state) async {
    await database.saveLinkedXmppMamSyncState(state);
    onMamSyncState(state);
  }

  static bool _isAuthenticationError(mox.XmppError error) {
    if (error is mox.NegotiatorReturnedError) {
      return _isAuthenticationError(error.error);
    }
    return error is mox.SaslNotAuthorizedError ||
        error is mox.SaslCredentialsExpiredError ||
        error is mox.SaslAccountDisabledError ||
        error is mox.InvalidHandshakeCredentialsError;
  }

  bool _isCurrentStream(int streamEpoch) =>
      _phase != _LinkedXmppSessionPhase.stopped &&
      streamEpoch == _negotiatedStreamEpoch;

  Future<T> _untilStopped<T>(Future<T> operation) {
    final eventPump = _eventPump;
    return Future.any(<Future<T>>[
      operation,
      _stopped.future.then<T>(
        (_) => throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.connection,
        ),
      ),
      if (eventPump != null)
        eventPump.then<T>(
          (_) => throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.connection,
          ),
        ),
    ]);
  }

  void _throwIfStopped() {
    if (_phase == _LinkedXmppSessionPhase.stopped) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
  }
}

enum _LinkedXmppAvailability { withheld, announced }

final class _LinkedXmppPresenceManager extends mox.PresenceManager {
  mox.StreamNegotiationsDoneEvent? _pendingInitialPresence;
  _LinkedXmppAvailability _availability = _LinkedXmppAvailability.withheld;

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'presence',
      priority: mox.PresenceManager.presenceHandlerPriority + 1,
      callback: _gatePresenceProbe,
    ),
    ...super.getIncomingStanzaHandlers(),
  ];

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.StreamNegotiationsDoneEvent) {
      if (!event.resumed) {
        _availability = _LinkedXmppAvailability.withheld;
      }
      if (_availability == _LinkedXmppAvailability.withheld) {
        _pendingInitialPresence = event;
        return;
      }
    }
    await super.onXmppEvent(event);
  }

  Future<void> releaseInitialPresence(
    mox.StreamNegotiationsDoneEvent negotiation,
  ) async {
    if (_availability == _LinkedXmppAvailability.announced) return;
    if (!identical(_pendingInitialPresence, negotiation)) return;
    if (negotiation.resumed) {
      await sendInitialPresence();
    } else {
      await super.onXmppEvent(negotiation);
    }
    if (!identical(_pendingInitialPresence, negotiation)) return;
    _pendingInitialPresence = null;
    _availability = _LinkedXmppAvailability.announced;
  }

  void discardPendingInitialPresence() {
    _pendingInitialPresence = null;
  }

  Future<mox.StanzaHandlerData> _gatePresenceProbe(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    if (_availability == _LinkedXmppAvailability.withheld &&
        stanza.type == 'probe') {
      state.done = true;
    }
    return state;
  }
}

final class _LinkedXmppMamIngestionBarrier extends mox.XmppManagerBase {
  _LinkedXmppMamIngestionBarrier({required this.isActiveQuery})
    : super('axi.linked.mam_ingestion_barrier');

  final bool Function(String queryId) isActiveQuery;
  final Map<String, Future<void>> _queryTails = <String, Future<void>>{};
  final Map<mox.MessageEvent, Completer<void>> _ingestionAcknowledgements =
      Map<mox.MessageEvent, Completer<void>>.identity();

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) {
    if (event is mox.MessageEvent) {
      final queryId = event.extensions
          .get<mox.MAMContextData>()
          ?.queryId
          ?.trim();
      if (queryId == null || queryId.isEmpty || !isActiveQuery(queryId)) {
        return Future<void>.value();
      }
      final precedingIngestion = _queryTails[queryId] ?? Future<void>.value();
      final acknowledgement = Completer<void>();
      _ingestionAcknowledgements[event] = acknowledgement;
      _queryTails[queryId] = acknowledgement.future;
      return precedingIngestion;
    }
    if (event is mox.MAMQueryCompleteEvent) {
      final queryId = event.queryId?.trim();
      if (queryId == null || queryId.isEmpty || !isActiveQuery(queryId)) {
        return Future<void>.value();
      }
      return _queryTails.remove(queryId) ?? Future<void>.value();
    }
    return Future<void>.value();
  }

  void acknowledgeIngestion(mox.MessageEvent event) {
    _ingestionAcknowledgements.remove(event)?.complete();
  }

  void finishQuery(String queryId) {
    _queryTails.remove(queryId);
  }

  void cancelPendingIngestions() {
    for (final acknowledgement in _ingestionAcknowledgements.values) {
      acknowledgement.complete();
    }
    _ingestionAcknowledgements.clear();
    _queryTails.clear();
  }
}
