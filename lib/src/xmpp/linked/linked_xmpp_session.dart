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
  });

  static const Duration _connectTimeout = Duration(seconds: 45);
  static const Duration _mamQueryTimeout = Duration(seconds: 30);
  static const int _mamPageSize = 100;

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
  final Logger _log = Logger('LinkedXmppSession');
  final AsyncQueue _bootstrapOperations = AsyncQueue();
  final AsyncQueue _closeOperations = AsyncQueue();
  final Map<
    String,
    ({
      LinkedXmppMessageDelivery delivery,
      LinkedXmppMamSyncPhase phase,
      DateTime catchUpSince,
    })
  >
  _mamQueries =
      <
        String,
        ({
          LinkedXmppMessageDelivery delivery,
          LinkedXmppMamSyncPhase phase,
          DateTime catchUpSince,
        })
      >{};
  late final _LinkedXmppMamIngestionBarrier _mamIngestionBarrier =
      _LinkedXmppMamIngestionBarrier(isActiveQuery: _mamQueries.containsKey);
  final Map<String, Completer<void>> _mamPageCompletions =
      <String, Completer<void>>{};
  final Map<String, String> _lastIngestedMamIds = <String, String>{};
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
        _LinkedXmppMamResultGate(
          accountJid: account.accountJid,
          isActiveQuery: _mamQueries.containsKey,
        ),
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
      _mamQueries.clear();
      _mamPageCompletions.clear();
      _lastIngestedMamIds.clear();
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
      final archiveQuery = _mamQueries[queryId];
      if (archiveQuery == null) {
        return;
      }
      delivery = archiveQuery.delivery;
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
          await _onMamMessageIngested(
            queryId: queryId,
            mamId: mamId,
            occurredAt: mam?.delay?.timestamp,
          );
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
        await _syncArchive(mamManager, streamEpoch: streamEpoch);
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
      final catchUpSince = account.linkedAt.toUtc();
      state = LinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
        phase: LinkedXmppMamSyncPhase.baselineInProgress,
        catchUpSince: catchUpSince,
        updatedAt: DateTime.timestamp(),
      );
      await database.saveLinkedXmppMamSyncState(state);
      if (!_isCurrentStream(streamEpoch)) return;
    } else {
      state = storedState;
    }

    var cursor = state.phase == LinkedXmppMamSyncPhase.baselineInProgress
        ? state.archiveCursor
        : null;
    final seenCursors = <String>{};
    if (cursor != null) {
      seenCursors.add(cursor);
    }
    while (_isCurrentStream(streamEpoch)) {
      final page = await _queryArchivePage(
        manager: manager,
        delivery: switch (state.phase) {
          LinkedXmppMamSyncPhase.baselineInProgress =>
            LinkedXmppMessageDelivery.historical,
          LinkedXmppMamSyncPhase.established =>
            LinkedXmppMessageDelivery.catchUp,
        },
        phase: state.phase,
        catchUpSince: state.catchUpSince,
        after: cursor,
        start:
            state.phase == LinkedXmppMamSyncPhase.established && cursor == null
            ? state.catchUpSince
            : null,
        end: state.phase == LinkedXmppMamSyncPhase.baselineInProgress
            ? state.catchUpSince
            : null,
        streamEpoch: streamEpoch,
      );
      if (!_isCurrentStream(streamEpoch)) return;
      final nextCursor = page.lastIngestedMamId ?? cursor;
      if (page.complete) {
        if (state.phase == LinkedXmppMamSyncPhase.baselineInProgress) {
          final establishedState = LinkedXmppMamSyncState(
            principalJid: principalJid,
            accountJid: account.accountJid,
            phase: LinkedXmppMamSyncPhase.established,
            catchUpSince: state.catchUpSince,
            updatedAt: DateTime.timestamp(),
          );
          await database.saveLinkedXmppMamSyncState(establishedState);
          if (!_isCurrentStream(streamEpoch)) return;
          state = establishedState;
          cursor = null;
          continue;
        }
        return;
      }
      if (nextCursor == null || !seenCursors.add(nextCursor)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      cursor = nextCursor;
    }
  }

  Future<({bool complete, String? lastIngestedMamId})> _queryArchivePage({
    required mox.MAMManager manager,
    required LinkedXmppMessageDelivery delivery,
    required LinkedXmppMamSyncPhase phase,
    required DateTime catchUpSince,
    String? after,
    DateTime? start,
    DateTime? end,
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
    _mamQueries[queryId] = (
      delivery: delivery,
      phase: phase,
      catchUpSince: catchUpSince,
    );
    _mamPageCompletions[queryId] = pageCompletion;
    try {
      final result = await _untilStopped(
        manager
            .queryArchive(
              options: mox.MAMQueryOptions(
                formType: mox.mamXmlns,
                forceForm: true,
                queryId: queryId,
                start: start,
                end: end,
              ),
              rsm: mox.ResultSetManagement(after: after, max: _mamPageSize),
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
        if (!_isLegacyOmemoKeyTransport(message.message)) {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.archive,
          );
        }
        await _onMamMessageIngested(
          queryId: queryId,
          mamId: mamId,
          occurredAt: message.delay?.timestamp,
        );
        handledIds.add(mamId);
      }
      return (
        complete: result.complete,
        lastIngestedMamId: _lastIngestedMamIds[queryId],
      );
    } on TimeoutException catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } on mox.StanzaError catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } on StateError catch (error) {
      throw LinkedXmppAccountException(LinkedXmppAccountFailure.archive, error);
    } finally {
      _mamQueries.remove(queryId);
      _mamIngestionBarrier.finishQuery(queryId);
      if (identical(_mamPageCompletions[queryId], pageCompletion)) {
        _mamPageCompletions.remove(queryId);
      }
      _lastIngestedMamIds.remove(queryId);
      _handledMamIds.remove(queryId);
    }
  }

  bool _isLegacyOmemoKeyTransport(mox.Stanza stanza) {
    final encrypted = stanza.firstTag(
      'encrypted',
      xmlns: LegacyOmemoCodec.namespace,
    );
    return encrypted != null &&
        const LegacyOmemoCodec().isKeyTransport(encrypted);
  }

  Future<void> _onMamMessageIngested({
    required String queryId,
    required String mamId,
    required DateTime? occurredAt,
  }) async {
    if (_phase == _LinkedXmppSessionPhase.stopped) {
      return;
    }
    final query = _mamQueries[queryId];
    if (query == null) {
      return;
    }
    final occurredAtUtc = occurredAt?.toUtc();
    final catchUpSince =
        query.phase == LinkedXmppMamSyncPhase.established &&
            occurredAtUtc != null &&
            occurredAtUtc.isAfter(query.catchUpSince)
        ? occurredAtUtc
        : query.catchUpSince;
    _mamQueries[queryId] = (
      delivery: query.delivery,
      phase: query.phase,
      catchUpSince: catchUpSince,
    );
    await database.saveLinkedXmppMamSyncState(
      LinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
        archiveCursor: query.phase == LinkedXmppMamSyncPhase.baselineInProgress
            ? mamId
            : null,
        phase: query.phase,
        catchUpSince: catchUpSince,
        updatedAt: DateTime.timestamp(),
      ),
    );
    _lastIngestedMamIds[queryId] = mamId;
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

  static const int _handlerPriority = 0x7fffffff;

  final String accountJid;
  final bool Function(String queryId) isActiveQuery;

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => <mox.StanzaHandler>[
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
