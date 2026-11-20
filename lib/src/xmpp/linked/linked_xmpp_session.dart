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
    required this.onBlockingAvailabilityChanged,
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
  final void Function() onBlockingAvailabilityChanged;
  final void Function(LinkedXmppMamSyncState state) onMamSyncState;
  final HistoryImports historyImports;
  final Logger _log = Logger('LinkedXmppSession');
  final AsyncQueue _bootstrapOperations = AsyncQueue();
  final AsyncQueue _archiveOperations = AsyncQueue();
  final Set<String> _accountDiscoveryUsedCursors = <String>{};
  final Map<String, _LinkedXmppMamQueryPurpose> _mamQueries =
      <String, _LinkedXmppMamQueryPurpose>{};
  late final _LinkedXmppMamIngestionBarrier _mamIngestionBarrier =
      _LinkedXmppMamIngestionBarrier(isActiveQuery: _mamQueries.containsKey);
  late final _LinkedXmppMamResultGate _mamResultGate = _LinkedXmppMamResultGate(
    accountJid: account.accountJid,
    isActiveQuery: _mamQueries.containsKey,
  );
  final Map<String, Completer<void>> _mamPageCompletions =
      <String, Completer<void>>{};
  final _insertedMamIds = <String, Set<String>>{};
  final Map<String, Set<String>> _handledMamIds = <String, Set<String>>{};
  final Completer<void> _stopped = Completer<void>();
  final Completer<void> _firstNegotiation = Completer<void>();
  _LinkedXmppSessionPhase _phase = _LinkedXmppSessionPhase.idle;
  bool _archiveAvailable = false;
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
        await _untilStopped(_firstNegotiation.future.timeout(_connectTimeout));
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

    await connection.registerFeatureNegotiators(<mox.XmppFeatureNegotiatorBase>[
      XmppTlsRequirementNegotiator(),
      XmppStartTlsNegotiator(),
      mox.SaslScramNegotiator(30, '', '', mox.ScramHashType.sha512),
      mox.SaslScramNegotiator(20, '', '', mox.ScramHashType.sha256),
      mox.SaslScramNegotiator(10, '', '', mox.ScramHashType.sha1),
      mox.SaslPlainNegotiator(),
      mox.Sasl2Negotiator(),
      mox.Bind2Negotiator()..tag = 'axichat-linked',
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
      await connection.registerManagers(<mox.XmppManagerBase>[
        _mamIngestionBarrier,
        mox.DiscoManager(const <mox.Identity>[
          mox.Identity(category: 'client', type: 'pc'),
        ]),
        XmppKeepAliveManager(),
        LinkedXmppBlockingManager(
          streamEpoch: () =>
              outboundConnection != null && messageService.myJid == principalJid
              ? _negotiatedStreamEpoch
              : null,
          save: (jids) =>
              database.replaceLinkedXmppBlocks(account.accountJid, jids),
          onAvailabilityChanged: () {
            onBlockingAvailabilityChanged();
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
    _handledMamIds.clear();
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
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.connecting);
        } else if ((event.state == mox.XmppConnectionState.error ||
            event.state == mox.XmppConnectionState.notConnected)) {
          _pingController?.stop();
          _presenceManager?.discardPendingInitialPresence();
          _negotiatedStreamEpoch += 1;
          _archiveAvailable = false;
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.error);
        }
        continue;
      }
      if (event is mox.StreamNegotiationsDoneEvent) {
        await _connection?.completeReconnect();
        _archiveAvailable = false;
        _negotiatedStreamEpoch += 1;
        final streamEpoch = _negotiatedStreamEpoch;
        _phase = _LinkedXmppSessionPhase.syncing;
        onStatus(LinkedXmppAccountStatus.syncing);
        if (!_firstNegotiation.isCompleted) {
          if (account.authenticatedAt == null) {
            await database.markLinkedXmppAccountAuthenticated(
              principalJid: principalJid,
              accountJid: account.accountJid,
            );
          }
          _firstNegotiation.complete();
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
      final archivePurpose = _mamQueries[queryId];
      if (archivePurpose == null) {
        return;
      }
      final archiveMamId = mam?.mamId?.trim();
      if (archiveMamId == null || archiveMamId.isEmpty) {
        return;
      }
      mamId = archiveMamId;
      delivery = archivePurpose.delivery;
    } else {
      mamId = null;
      delivery = LinkedXmppMessageDelivery.live;
    }
    final outcome = await messageService.ingestLinkedXmppMessage(
      event: event,
      accountJid: account.accountJid,
      delivery: delivery,
    );

    if (queryId != null &&
        queryId.isNotEmpty &&
        _mamQueries.containsKey(queryId) &&
        mamId != null &&
        mamId.isNotEmpty) {
      if (outcome == LinkedXmppIngestionOutcome.insertedMessage) {
        _insertedMamIds.putIfAbsent(queryId, () => <String>{}).add(mamId);
      }
      switch (outcome) {
        case LinkedXmppIngestionOutcome.insertedMessage:
        case LinkedXmppIngestionOutcome.durableMessage:
        case LinkedXmppIngestionOutcome.durableMutation:
        case LinkedXmppIngestionOutcome.protocolOnly:
          _handledMamIds.putIfAbsent(queryId, () => <String>{}).add(mamId);
      }
    }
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
    fireAndForget(
      () => _resolveArchiveReadiness(connection, streamEpoch: streamEpoch),
      operationName: 'LinkedXmppSession.archiveBootstrap',
    );
    await Future.wait<bool>(<Future<bool>>[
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

  Future<void> _resolveArchiveReadiness(
    XmppConnection connection, {
    required int streamEpoch,
  }) async {
    final manager = connection.getManagerById<mox.MAMManager>(mox.mamManager);
    final disco = connection.getManagerById<mox.DiscoManager>(mox.discoManager);
    try {
      if (!_isCurrentStream(streamEpoch) || manager == null || disco == null) {
        return;
      }
      final bareArchiveSupported = await disco.supportsFeature(
        mox.JID.fromString(account.accountJid).toBare(),
        mox.mamXmlns,
      );
      if (!_isCurrentStream(streamEpoch)) return;
      if (!bareArchiveSupported && !await manager.isSupported()) {
        if (_isCurrentStream(streamEpoch)) _archiveAvailable = false;
        return;
      }
      _archiveAvailable = true;
      _startArchiveWhenReady(connection, streamEpoch);
    } on LinkedXmppAccountException catch (error, stackTrace) {
      if (_isCurrentStream(streamEpoch)) _archiveAvailable = false;
      _log.warning(
        'Linked XMPP archive synchronization failed; live traffic remains '
        'available.',
        error.wrapped,
        stackTrace,
      );
    } on Exception catch (error, stackTrace) {
      if (_isCurrentStream(streamEpoch)) _archiveAvailable = false;
      _log.warning(
        'Linked XMPP archive discovery failed; live traffic remains '
        'available.',
        error,
        stackTrace,
      );
    }
  }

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
      () => _archiveOperations.run(() async {
        if (_isCurrentStream(streamEpoch)) {
          await _syncArchive(
            manager,
            streamEpoch: streamEpoch,
            seenCursors: <String>{},
          );
        }
      }),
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
            before: state.phase.needsRecentWindow ? '' : state.archiveCursor!,
            pageSize: size,
            streamEpoch: streamEpoch,
          );
          if (!_isCurrentStream(streamEpoch)) {
            throw const HistoryImportUnavailable();
          }
          final recentPage = recentWindow.page;
          saving(recentPage.checked, recentPage.added);
          final beforeCursor = recentPage.firstId?.trim();
          final catchUpCursor = recentPage.lastId?.trim();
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

    var cursor = state.catchUpCursor?.trim();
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
        if (cursor == null ||
            error.wrapped != _LinkedXmppMamArchiveFailure.cursorNotFound) {
          rethrow;
        }
        final fallbackTimestamp = state.catchUpSince;
        if (fallbackTimestamp == null) {
          rethrow;
        }
        cursor = null;
        seenCursors.clear();
        continue;
      }
      if (!_isCurrentStream(streamEpoch)) return;
      final page = result.page;
      final nextCursor = page.lastId?.trim();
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
  }) => _archiveOperations.run(() async {
    if (!canQueryArchive) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    await _ensureArchiveBlocklist();
    final syncState = await database.getLinkedXmppMamSyncState(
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
    final beforeCursor = syncState.archiveCursor?.trim();
    if (beforeCursor == null || beforeCursor.isEmpty) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    _accountDiscoveryUsedCursors.add(beforeCursor);
    final result = await _fetchHistoricalArchivePage(
      before: beforeCursor,
      pageSize: pageSize,
    );
    final nextCursor = result.firstId?.trim();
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

  Future<MamPageResult> fetchHistoricalArchivePage({
    String? peerJid,
    required String before,
    required int pageSize,
  }) => _archiveOperations.run(
    () => _fetchHistoricalArchivePage(
      peerJid: peerJid,
      before: before,
      pageSize: pageSize,
    ),
  );

  Future<MamPageResult> _fetchHistoricalArchivePage({
    String? peerJid,
    required String before,
    required int pageSize,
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
      purpose: peerJid == null
          ? _LinkedXmppMamQueryPurpose.accountDiscovery
          : _LinkedXmppMamQueryPurpose.chatHistory,
      before: before,
      withJid: peerJid,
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
    _mamQueries[queryId] = purpose;
    _mamPageCompletions[queryId] = pageCompletion;
    final omemoManager = connection.getManager<LegacyOmemoManager>();
    omemoManager?.beginArchiveQuery(queryId);
    try {
      final result = await _untilStopped(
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
      );
      if (result == null || result.messages.length > pageSize) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      await _untilStopped(pageCompletion.future.timeout(_mamQueryTimeout));
      final handledIds = _handledMamIds.putIfAbsent(queryId, () => <String>{});
      for (final message in result.messages) {
        final mamId = message.id.trim();
        if (mamId.isEmpty) {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.archive,
          );
        }
        if (handledIds.contains(mamId)) continue;
        if (!const LegacyOmemoCodec().isProtocolOnlyArchiveStanza(
          message.message,
          isMucJid: omemoManager?.isMucJid,
        )) {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.archive,
          );
        }
        handledIds.add(mamId);
      }
      if (_mamResultGate.isUnstable(queryId)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      DateTime? newestServerTimestamp;
      for (final message in result.messages) {
        newestServerTimestamp = _newestMamServerTimestamp(
          newestServerTimestamp,
          message.delay?.timestamp,
        );
      }
      final rsm = result.rsm;
      return (
        page: MamPageResult(
          complete: result.complete,
          firstId: rsm?.first,
          lastId: rsm?.last,
          count: rsm?.count,
          checked: result.messages.length,
          added: _insertedMamIds[queryId]?.length ?? 0,
        ),
        hasMessages: result.messages.isNotEmpty,
        newestServerTimestamp: newestServerTimestamp,
      );
    } on TimeoutException catch (error) {
      if (_mamResultGate.isCursorNotFound(queryId)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
          _LinkedXmppMamArchiveFailure.cursorNotFound,
        );
      }
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } on mox.StanzaError catch (error) {
      if (_mamResultGate.isCursorNotFound(queryId)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
          _LinkedXmppMamArchiveFailure.cursorNotFound,
        );
      }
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
      _insertedMamIds.remove(queryId);
      _handledMamIds.remove(queryId);
      _mamResultGate.finishQuery(queryId);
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

final class _LinkedXmppMamResultGate extends mox.XmppManagerBase {
  _LinkedXmppMamResultGate({
    required this.accountJid,
    required this.isActiveQuery,
  }) : super('axi.linked.mam_result_gate');

  static const int _observerPriority = 0x7fffffff;
  static const int _handlerPriority = _observerPriority - 1;

  final String accountJid;
  final bool Function(String queryId) isActiveQuery;
  final Map<String, String> _queryIdsByStanzaId = <String, String>{};
  final Map<String, String> _stanzaIdsByQueryId = <String, String>{};
  final Set<String> _unstableQueryIds = <String>{};
  final Set<String> _cursorNotFoundQueryIds = <String>{};

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'iq',
      priority: _observerPriority,
      callback: _observeQuery,
    ),
  ];

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'iq',
      priority: _observerPriority,
      callback: _observeQueryTerminal,
    ),
    mox.StanzaHandler(
      stanzaTag: 'message',
      tagName: 'result',
      tagXmlns: mox.mamXmlns,
      priority: _handlerPriority,
      callback: _gateResult,
    ),
    mox.StanzaHandler(
      stanzaTag: 'iq',
      tagName: 'fin',
      tagXmlns: mox.mamXmlns,
      priority: _handlerPriority,
      callback: _gateFin,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  bool isUnstable(String queryId) => _unstableQueryIds.contains(queryId);

  bool isCursorNotFound(String queryId) =>
      _cursorNotFoundQueryIds.contains(queryId);

  void finishQuery(String queryId) {
    final stanzaId = _stanzaIdsByQueryId.remove(queryId);
    if (stanzaId != null) {
      _queryIdsByStanzaId.remove(stanzaId);
    }
    _unstableQueryIds.remove(queryId);
    _cursorNotFoundQueryIds.remove(queryId);
  }

  void reset() {
    _queryIdsByStanzaId.clear();
    _stanzaIdsByQueryId.clear();
    _unstableQueryIds.clear();
    _cursorNotFoundQueryIds.clear();
  }

  Future<mox.StanzaHandlerData> _observeQuery(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final query = stanza.firstTag('query', xmlns: mox.mamXmlns);
    final queryId = query?.attributes['queryid'] as String?;
    final stanzaId = stanza.id?.trim();
    if (queryId == null ||
        queryId.isEmpty ||
        stanzaId == null ||
        stanzaId.isEmpty ||
        !isActiveQuery(queryId)) {
      return state;
    }
    _queryIdsByStanzaId[stanzaId] = queryId;
    _stanzaIdsByQueryId[queryId] = stanzaId;
    return state;
  }

  Future<mox.StanzaHandlerData> _observeQueryTerminal(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final fin = stanza.firstTag('fin', xmlns: mox.mamXmlns);
    final queryIdFromFin = fin?.attributes['queryid'] as String?;
    final stanzaId = stanza.id?.trim();
    final queryId =
        queryIdFromFin ??
        (stanzaId == null ? null : _queryIdsByStanzaId[stanzaId]);
    if (queryId == null ||
        queryId.isEmpty ||
        !isActiveQuery(queryId) ||
        !_hasExpectedArchiveEnvelope(stanza)) {
      return state;
    }
    final stable = fin?.attributes['stable'] as String?;
    if (stable == 'false' || stable == '0') {
      _unstableQueryIds.add(queryId);
    }
    final error = stanza.firstTag('error');
    if (stanza.type == 'error' &&
        error?.firstTag('item-not-found', xmlns: mox.fullStanzaXmlns) != null) {
      _cursorNotFoundQueryIds.add(queryId);
    }
    return state;
  }

  Future<mox.StanzaHandlerData> _gateResult(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final result = stanza.firstTag('result', xmlns: mox.mamXmlns);
    final queryId = result?.attributes['queryid'] as String?;
    final archiveId = result?.attributes['id'] as String?;
    if (!_hasExpectedArchiveEnvelope(stanza) ||
        queryId == null ||
        queryId.isEmpty ||
        archiveId == null ||
        archiveId.isEmpty ||
        !isActiveQuery(queryId)) {
      state.done = true;
    }
    return state;
  }

  Future<mox.StanzaHandlerData> _gateFin(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final fin = stanza.firstTag('fin', xmlns: mox.mamXmlns);
    final queryId = fin?.attributes['queryid'] as String?;
    if (!_hasExpectedArchiveEnvelope(stanza) ||
        (queryId != null && queryId.isNotEmpty && !isActiveQuery(queryId))) {
      state.done = true;
    }
    return state;
  }

  bool _hasExpectedArchiveEnvelope(mox.Stanza stanza) {
    final recipient = stanza.to?.trim();
    if (recipient != null &&
        recipient.isNotEmpty &&
        !sameBareAddress(recipient, accountJid)) {
      return false;
    }
    final sender = stanza.from?.trim();
    if (sender == null ||
        sender.isEmpty ||
        sameBareAddress(sender, accountJid)) {
      return true;
    }
    final senderJid = parseJid(sender);
    final account = parseJid(accountJid);
    return senderJid != null &&
        account != null &&
        senderJid.local.isEmpty &&
        senderJid.domain.toLowerCase() == account.domain.toLowerCase();
  }
}
