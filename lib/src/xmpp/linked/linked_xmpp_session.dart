// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'linked_xmpp_inbox_service.dart';

enum _LinkedXmppSessionPhase {
  idle,
  initialConnecting,
  reconnecting,
  syncing,
  connected,
  stopped,
}

enum _LinkedXmppPumpWake { event, bootstrap }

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
    required this.buildInboundEncryptionManagers,
    required this.onStatus,
    required this.onMamSyncState,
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
  buildInboundEncryptionManagers;
  final void Function(LinkedXmppAccountStatus status) onStatus;
  final void Function(LinkedXmppMamSyncState state) onMamSyncState;
  final Logger _log = Logger('LinkedXmppSession');
  final AsyncQueue _bootstrapOperations = AsyncQueue();
  final AsyncQueue _archiveOperations = AsyncQueue();
  final AsyncQueue _closeOperations = AsyncQueue();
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
  final Map<String, Set<String>> _handledMamIds = <String, Set<String>>{};
  final Completer<void> _stopped = Completer<void>();
  final Completer<void> _firstNegotiation = Completer<void>();

  _LinkedXmppSessionPhase _phase = _LinkedXmppSessionPhase.idle;
  bool _bootstrapOnNegotiation = false;
  XmppConnection? _connection;
  _LinkedXmppPresenceManager? _presenceManager;
  StreamIterator<mox.XmppEvent>? _eventIterator;
  Future<void>? _eventPump;
  Future<void>? _connectionSetup;
  Future<moxlib.Result<bool, mox.XmppError>>? _initialConnect;
  StreamSubscription<mox.OmemoActivityEvent>? _omemoActivitySubscription;
  final List<Future<void>> _bootstrapResults = <Future<void>>[];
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

  bool get canRetireOwnEncryptionDevice =>
      _phase == _LinkedXmppSessionPhase.connected;

  bool get canQueryArchive => _phase == _LinkedXmppSessionPhase.connected;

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
    final setup = _setUpConnection();
    _connectionSetup = setup;
    return setup;
  }

  Future<void> _setUpConnection() async {
    final connection = await buildConnection();
    try {
      _throwIfStopped();
      connection.connectionSettings = XmppConnectionSettings(
        jid: mox.JID.fromString(account.accountJid),
        password: password,
        host: account.hostOverride,
        port: account.portOverride,
        endpointSecurity: switch (account.endpointSecurity) {
          LinkedXmppEndpointSecurity.startTls => XmppEndpointSecurity.startTls,
          LinkedXmppEndpointSecurity.directTls =>
            XmppEndpointSecurity.directTls,
          null => null,
        },
      );

      await connection
          .registerFeatureNegotiators(<mox.XmppFeatureNegotiatorBase>[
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
      _throwIfStopped();

      final encryptionManagers =
          await buildInboundEncryptionManagers?.call(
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
        presenceManager,
        PubSubManager(),
        mox.CarbonsManager(),
        ...encryptionManagers,
        _mamResultGate,
        mox.MAMManager(),
        mox.StableIdManager(),
        mox.DelayedDeliveryManager(),
        mox.MessageRepliesManager(),
        mox.MessageRetractionManager(),
        mox.LastMessageCorrectionManager(),
        mox.MessageReactionsManager(),
        mox.MessageProcessingHintManager(),
        mox.EmeManager(),
        XhtmlImManager(),
        mox.OOBManager(),
        mox.SFSManager(),
        mox.FileUploadNotificationManager(),
        mox.MessageManager(),
        OutboundXmlSanitizerManager(),
        _LinkedXmppOutboundMessageGate(),
      ]);
      _throwIfStopped();

      _connection = connection;
      _presenceManager = presenceManager;
      _omemoActivitySubscription = connection.omemoActivityStream.listen(
        messageService.emitOmemoActivity,
      );
      _pingController = XmppPingController(
        connection: () => connection,
        isConnected: () =>
            identical(_connection, connection) &&
            (_phase == _LinkedXmppSessionPhase.syncing ||
                _phase == _LinkedXmppSessionPhase.connected),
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
      _initialConnect = initialConnect;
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
      if (!identical(_connection, connection)) {
        try {
          await connection.disableReconnectAndQuiesce();
        } finally {
          await _disposeConnection(connection);
        }
      }
    }
  }

  Future<void> close() => _closeOperations.run(_close);

  Future<void> _close() async {
    _phase = _LinkedXmppSessionPhase.stopped;
    _pingController?.stop();
    _presenceManager?.discardPendingInitialPresence();
    _negotiatedStreamEpoch += 1;
    if (!_stopped.isCompleted) {
      _stopped.complete();
    }
    final iterator = _eventIterator;
    _eventIterator = null;
    try {
      if (iterator != null) {
        await iterator.cancel();
      }
    } finally {
      _mamIngestionBarrier.cancelPendingIngestions();
      _mamResultGate.reset();
      _mamQueries.clear();
      _mamPageCompletions.clear();
      _handledMamIds.clear();

      var quiescedConnection = _connection;
      try {
        if (quiescedConnection != null) {
          await quiescedConnection.disableReconnectAndQuiesce();
        }
        final setup = _connectionSetup;
        if (setup != null) {
          try {
            await setup;
          } on LinkedXmppAccountException {
          }
        }
        final adoptedConnection = _connection;
        if (adoptedConnection != null &&
            !identical(adoptedConnection, quiescedConnection)) {
          await adoptedConnection.disableReconnectAndQuiesce();
          quiescedConnection = adoptedConnection;
        }
        final initialConnect = _initialConnect;
        if (initialConnect != null) {
          await initialConnect;
        }
        await _bootstrapOperations.run(() async {});
        await _archiveOperations.run(() async {});
        _bootstrapResults.clear();
        final eventPump = _eventPump;
        _eventPump = null;
        if (eventPump != null) {
          try {
            await eventPump;
          } on LinkedXmppAccountException {
          }
        }
      } finally {
        final connection = _connection;
        _connection = null;
        _presenceManager = null;
        _connectionSetup = null;
        _initialConnect = null;
        _eventPump = null;
        _pingController = null;
        final omemoActivitySubscription = _omemoActivitySubscription;
        _omemoActivitySubscription = null;
        try {
          try {
            if (connection != null) {
              await _disposeConnection(connection);
            }
          } finally {
            await omemoActivitySubscription?.cancel();
          }
        } finally {
          _bootstrapResults.clear();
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
      final bootstrap = _bootstrapResults.isEmpty
          ? null
          : _bootstrapResults.first;
      if (bootstrap != null) {
        final wake = await Future.any(<Future<_LinkedXmppPumpWake>>[
          nextEvent.then((_) => _LinkedXmppPumpWake.event),
          bootstrap.then((_) => _LinkedXmppPumpWake.bootstrap),
        ]);
        if (wake == _LinkedXmppPumpWake.bootstrap) {
          if (_bootstrapResults.isNotEmpty &&
              identical(_bootstrapResults.first, bootstrap)) {
            _bootstrapResults.removeAt(0);
          }
          continue;
        }
      }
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
        _mamIngestionBarrier.acknowledgeIngestion(event);
        continue;
      }
      if (event is mox.AuthenticationFailedEvent) {
        throw LinkedXmppAccountException(
          LinkedXmppAccountFailure.authentication,
          event.saslError,
        );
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
      if (event is mox.ConnectionStateChangedEvent) {
        if (event.state == mox.XmppConnectionState.connecting &&
            _phase != _LinkedXmppSessionPhase.initialConnecting) {
          _pingController?.stop();
          _presenceManager?.discardPendingInitialPresence();
          _negotiatedStreamEpoch += 1;
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.connecting);
        } else if ((event.state == mox.XmppConnectionState.error ||
            event.state == mox.XmppConnectionState.notConnected)) {
          _pingController?.stop();
          _presenceManager?.discardPendingInitialPresence();
          _negotiatedStreamEpoch += 1;
          _phase = _LinkedXmppSessionPhase.reconnecting;
          onStatus(LinkedXmppAccountStatus.error);
        }
        continue;
      }
      if (event is mox.StreamNegotiationsDoneEvent) {
        await _connection?.completeReconnect();
        _negotiatedStreamEpoch += 1;
        final streamEpoch = _negotiatedStreamEpoch;
        if (!_firstNegotiation.isCompleted) {
          _firstNegotiation.complete();
        }
        if (_bootstrapOnNegotiation) {
          _bootstrapResults.add(
            _bootstrapOperations.run(() async {
              try {
                await _bootstrap(streamEpoch, event);
              } on LinkedXmppAccountException {
                if (_isCurrentStream(streamEpoch)) rethrow;
              } on LegacyOmemoException {
                if (_isCurrentStream(streamEpoch)) rethrow;
              }
            }),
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
    if (mam?.isFromMAM == true) {
      final archivePurpose = _mamQueries[queryId];
      if (archivePurpose == null) {
        return;
      }
      delivery = archivePurpose.delivery;
    } else {
      delivery = LinkedXmppMessageDelivery.live;
    }
    final outcome = await messageService.ingestLinkedXmppMessage(
      event: event,
      sourceAccountJid: account.accountJid,
      delivery: delivery,
    );

    final mamId = mam?.mamId;
    if (queryId != null &&
        queryId.isNotEmpty &&
        _mamQueries.containsKey(queryId) &&
        mamId != null &&
        mamId.isNotEmpty) {
      switch (outcome) {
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
    _phase = _LinkedXmppSessionPhase.syncing;
    onStatus(LinkedXmppAccountStatus.syncing);
    _pingController?.setConnected(true);
    final legacyOmemo = connection.getManagerById<LegacyOmemoManager>(
      LegacyOmemoManager.managerId,
    );
    final mamManager = await _prepareRequiredCapabilities(
      connection,
      streamEpoch: streamEpoch,
    );
    if (!_isCurrentStream(streamEpoch)) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final archiveReady = () async {
      try {
        await _archiveOperations.run(
          () => _syncArchive(mamManager, streamEpoch: streamEpoch),
        );
        return true;
      } on LinkedXmppAccountException catch (error, stackTrace) {
        if (error.reason != LinkedXmppAccountFailure.archive) rethrow;
        _log.warning(
          'Linked XMPP archive synchronization failed; retaining the live '
          'session for Carbons and a later stream-ready retry.',
          error.wrapped,
          stackTrace,
        );
        return false;
      }
    }();
    final readiness = await Future.wait<bool>(<Future<bool>>[
      archiveReady,
      _resolveOmemoReadiness(legacyOmemo),
    ]);
    if (!_isCurrentStream(streamEpoch)) return;
    final archiveSynchronized = readiness.first;
    final omemoReady = readiness.last;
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
      !archiveSynchronized
          ? LinkedXmppAccountStatus.archiveError
          : omemoReady
          ? LinkedXmppAccountStatus.connected
          : LinkedXmppAccountStatus.encryptionUnavailable,
    );
  }

  Future<mox.MAMManager> _prepareRequiredCapabilities(
    XmppConnection connection, {
    required int streamEpoch,
  }) async {
    final carbons = connection.getManagerById<mox.CarbonsManager>(
      mox.carbonsManager,
    );
    if (carbons == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.carbonsUnsupported,
      );
    }
    if (!await carbons.isSupported()) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.carbonsUnsupported,
      );
    }
    if (!_isCurrentStream(streamEpoch)) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    if (!await carbons.enableCarbons()) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    if (!_isCurrentStream(streamEpoch)) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final manager = connection.getManagerById<mox.MAMManager>(mox.mamManager);
    final disco = connection.getManagerById<mox.DiscoManager>(mox.discoManager);
    if (manager == null || disco == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.mamUnsupported,
      );
    }
    final bareArchiveSupported = await disco.supportsFeature(
      mox.JID.fromString(account.accountJid).toBare(),
      mox.mamXmlns,
    );
    if (!_isCurrentStream(streamEpoch)) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    if (!bareArchiveSupported && !await manager.isSupported()) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.mamUnsupported,
      );
    }
    return manager;
  }

  Future<bool> _resolveOmemoReadiness(LegacyOmemoManager? manager) async {
    if (manager == null) return true;
    try {
      await manager.ensureOwnDevicePublished();
      return true;
    } on LegacyOmemoException catch (error, stackTrace) {
      if (error.failure != LegacyOmemoFailure.pepUnavailable) rethrow;
      _log.warning(
        'Legacy OMEMO publication is unavailable for this linked account; '
        'continuing its inbound session without claiming encrypted-inbound '
        'readiness.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<void> _syncArchive(
    mox.MAMManager manager, {
    required int streamEpoch,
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
      final recentWindow = await _queryArchivePage(
        manager: manager,
        purpose: _LinkedXmppMamQueryPurpose.recentWindow,
        before: '',
        pageSize: _recentWindowPageSize,
        streamEpoch: streamEpoch,
      );
      if (!_isCurrentStream(streamEpoch)) return;
      final recentPage = recentWindow.page;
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
              beforeCursor.isEmpty)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      state = LinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
        archiveCursor: recentPage.complete ? null : beforeCursor,
        catchUpCursor: recentWindow.hasMessages ? catchUpCursor : null,
        phase: recentPage.complete
            ? LinkedXmppMamSyncPhase.recentWindowExhausted
            : LinkedXmppMamSyncPhase.recentWindowAvailable,
        catchUpSince: recentWindow.newestServerTimestamp,
        updatedAt: DateTime.timestamp(),
      );
      await _saveMamSyncState(state);
      if (!_isCurrentStream(streamEpoch)) return;
    }

    var cursor = state.catchUpCursor?.trim();
    final seenCursors = <String>{};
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
      cursor = nextCursor;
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
    );
  });

  Future<MamPageResult> fetchHistoricalArchivePage({
    String? recipientJid,
    required String before,
    required int pageSize,
  }) => _archiveOperations.run(
    () => _fetchHistoricalArchivePage(
      recipientJid: recipientJid,
      before: before,
      pageSize: pageSize,
    ),
  );

  Future<MamPageResult> _fetchHistoricalArchivePage({
    String? recipientJid,
    required String before,
    required int pageSize,
  }) async {
    if (!canQueryArchive) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final manager = _connection?.getManagerById<mox.MAMManager>(mox.mamManager);
    if (manager == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.mamUnsupported,
      );
    }
    final streamEpoch = _negotiatedStreamEpoch;
    final result = await _queryArchivePage(
      manager: manager,
      purpose: recipientJid == null
          ? _LinkedXmppMamQueryPurpose.accountDiscovery
          : _LinkedXmppMamQueryPurpose.chatHistory,
      before: before,
      withJid: recipientJid,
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
      if (result == null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      await _untilStopped(pageCompletion.future);
      final handledIds = _handledMamIds.putIfAbsent(queryId, () => <String>{});
      for (final message in result.messages) {
        final mamId = message.id.trim();
        if (mamId.isEmpty) {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.archive,
          );
        }
        if (handledIds.contains(mamId)) continue;
        if (!_isLinkedArchiveProtocolOnly(message.message)) {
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
      _mamIngestionBarrier.finishQuery(queryId);
      if (identical(_mamPageCompletions[queryId], pageCompletion)) {
        _mamPageCompletions.remove(queryId);
      }
      _handledMamIds.remove(queryId);
      _mamResultGate.finishQuery(queryId);
    }
  }

  bool _isLinkedArchiveProtocolOnly(mox.Stanza stanza) {
    final encrypted = stanza.firstTag(
      'encrypted',
      xmlns: LegacyOmemoCodec.namespace,
    );
    if (encrypted == null) return false;
    if (stanza.type == 'groupchat' ||
        const LegacyOmemoCodec().isKeyTransport(encrypted)) {
      return true;
    }
    final from = stanza.from;
    if (from == null || !mox.JID.isValidJID(from)) return false;
    return _connection
            ?.getManagerById<LegacyOmemoManager>(LegacyOmemoManager.managerId)
            ?.isMucJid(mox.JID.fromString(from).toBare().toString()) ==
        true;
  }

  Future<void> _saveMamSyncState(LinkedXmppMamSyncState state) async {
    await database.saveLinkedXmppMamSyncState(state);
    onMamSyncState(state);
  }

  bool _isAuthenticationError(mox.XmppError error) {
    if (error is mox.NegotiatorReturnedError) {
      final inner = error.error;
      return inner is mox.SaslNotAuthorizedError ||
          inner is mox.SaslCredentialsExpiredError ||
          inner is mox.SaslAccountDisabledError;
    }
    return error is mox.InvalidHandshakeCredentialsError;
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

final class _LinkedXmppOutboundMessageGate extends mox.XmppManagerBase {
  _LinkedXmppOutboundMessageGate() : super('axi.linked.inbound_only');

  static const int _handlerPriority = 0x7fffffff;

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'message',
      priority: _handlerPriority,
      callback: _cancelMessage,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  Future<mox.StanzaHandlerData> _cancelMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async => state
    ..cancel = true
    ..done = true
    ..cancelReason = Exception(
      'Linked XMPP account sessions are inbound-only.',
    );
}
