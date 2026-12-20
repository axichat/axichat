// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/xmpp/message/account_mam_query_gate.dart';
import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:logging/logging.dart';
import 'package:drift/drift.dart' show Value;
import 'package:moxxmpp/moxxmpp.dart' as mox;

part 'linked_xmpp_session.dart';

enum LinkedXmppAccountStatus {
  disabled,
  paused,
  needsPassword,
  connecting,
  syncing,
  connected,
  encryptionUnavailable,
  error,
}

final class LinkedXmppConnectionSnapshot {
  LinkedXmppConnectionSnapshot(
    Map<String, LinkedXmppAccountStatus> statuses,
    Map<String, LinkedXmppAccountFailure> failures,
  ) : statuses = Map.unmodifiable(statuses),
      failures = Map.unmodifiable(failures);

  final Map<String, LinkedXmppAccountStatus> statuses;
  final Map<String, LinkedXmppAccountFailure> failures;
}

enum LinkedXmppPasswordPersistence {
  remembered,
  sessionOnly,
  missing,
  unavailable,
}

enum LinkedXmppAccountWarning { remoteDeviceRetirement }

enum LinkedXmppAccountFailure {
  invalidPrincipalJid,
  invalidAccountJid,
  principalAccountCannotBeLinked,
  axiImAccountCannotBeLinked,
  passwordRequired,
  accountAlreadyLinked,
  accountNotFound,
  invalidEndpoint,
  credentialStorage,
  authentication,
  certificate,
  timeout,
  connection,
  mamUnsupported,
  archive,
}

final class LinkedXmppAccountException implements Exception {
  const LinkedXmppAccountException(this.reason, [this.wrapped]);

  final LinkedXmppAccountFailure reason;
  final Object? wrapped;
}

enum _LinkedXmppAccountLifecycle { inactive, active, closed }

enum _LinkedXmppHistorySessionPhase { uninitialized, available, exhausted }

final class _LinkedXmppHistorySession {
  _LinkedXmppHistorySession({required this.accountJid, required this.peerJid});

  final String accountJid;
  final String peerJid;
  final AsyncQueue operations = AsyncQueue();
  final Set<String> usedBeforeCursors = <String>{};
  _LinkedXmppHistorySessionPhase phase =
      _LinkedXmppHistorySessionPhase.uninitialized;
  String? beforeCursor;

  bool matches({required String accountJid, required String peerJid}) =>
      this.accountJid == accountJid && this.peerJid == peerJid;
}

final class LinkedXmppAccountService implements LinkedXmppConnectionProvider {
  LinkedXmppAccountService({
    required XmppService principalService,
    required CredentialStore credentialStore,
    required FutureOr<XmppConnection> Function() buildConnection,
    FutureOr<List<mox.XmppManagerBase>> Function(
      String principalJid,
      String accountJid,
    )?
    buildEncryptionManagers,
  }) : _principalService = principalService,
       _credentialStore = credentialStore,
       _buildConnection = buildConnection,
       _buildEncryptionManagers = buildEncryptionManagers;

  static const int _archiveDiscoveryPageSize = 200;
  static const int _chatHistoryPageSize = 50;

  final XmppService _principalService;
  final CredentialStore _credentialStore;
  final FutureOr<XmppConnection> Function() _buildConnection;
  final FutureOr<List<mox.XmppManagerBase>> Function(
    String principalJid,
    String accountJid,
  )?
  _buildEncryptionManagers;
  final Logger _log = Logger('LinkedXmppAccountService');
  final AsyncQueue _operations = AsyncQueue();
  final Map<String, _LinkedXmppSession> _sessions =
      <String, _LinkedXmppSession>{};
  final Map<String, String> _sessionPasswords = <String, String>{};
  final Map<
    String,
    ({
      String password,
      String? hostOverride,
      int? portOverride,
      LinkedXmppEndpointSecurity? endpointSecurity,
    })
  >
  _rejectedAuthenticationConfigurations =
      <
        String,
        ({
          String password,
          String? hostOverride,
          int? portOverride,
          LinkedXmppEndpointSecurity? endpointSecurity,
        })
      >{};
  final Map<String, LinkedXmppAccountStatus> _statuses =
      <String, LinkedXmppAccountStatus>{};
  final Map<String, LinkedXmppAccountFailure> _connectionFailures = {};
  final Map<String, LinkedXmppPasswordPersistence> _passwordPersistences =
      <String, LinkedXmppPasswordPersistence>{};
  final Map<String, LinkedXmppMamSyncPhase> _archiveDiscoveryPhases =
      <String, LinkedXmppMamSyncPhase>{};
  final Map<String, _LinkedXmppHistorySession> _historySessions =
      <String, _LinkedXmppHistorySession>{};
  final _statusController =
      StreamController<LinkedXmppConnectionSnapshot>.broadcast(sync: true);
  final StreamController<Map<String, LinkedXmppPasswordPersistence>>
  _passwordPersistenceController =
      StreamController<Map<String, LinkedXmppPasswordPersistence>>.broadcast(
        sync: true,
      );
  final StreamController<Map<String, LinkedXmppMamSyncPhase>>
  _archiveDiscoveryPhaseController =
      StreamController<Map<String, LinkedXmppMamSyncPhase>>.broadcast(
        sync: true,
      );

  _LinkedXmppAccountLifecycle _lifecycle = _LinkedXmppAccountLifecycle.inactive;
  String? _principalJid;
  String? _credentialPolicyPrincipalJid;
  bool? _persistCredentials;
  bool _foreground = false;
  StreamIterator<List<LinkedXmppAccount>>? _accountIterator;

  Map<String, LinkedXmppAccountStatus> get statuses =>
      Map<String, LinkedXmppAccountStatus>.unmodifiable(_statuses);

  Stream<Map<String, LinkedXmppAccountStatus>> get statusStream =>
      connectionStream.map((snapshot) => snapshot.statuses);

  Stream<LinkedXmppConnectionSnapshot> get connectionStream =>
      _replayingStateStream(
        source: _statusController.stream,
        snapshot: () =>
            LinkedXmppConnectionSnapshot(_statuses, _connectionFailures),
      );

  @override
  XmppConnection? connectionForAccount(String accountJid) {
    try {
      final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
      return _sessions[normalizedAccountJid]?.outboundConnection;
    } on LinkedXmppAccountException {
      return null;
    }
  }

  Map<String, LinkedXmppPasswordPersistence> get passwordPersistences =>
      Map<String, LinkedXmppPasswordPersistence>.unmodifiable(
        _passwordPersistences,
      );

  Stream<Map<String, LinkedXmppPasswordPersistence>>
  get passwordPersistenceStream => _replayingStateStream(
    source: _passwordPersistenceController.stream,
    snapshot: () => passwordPersistences,
  );

  Map<String, LinkedXmppMamSyncPhase> get archiveDiscoveryPhases =>
      Map<String, LinkedXmppMamSyncPhase>.unmodifiable(_archiveDiscoveryPhases);

  Stream<Map<String, LinkedXmppMamSyncPhase>> get archiveDiscoveryPhaseStream =>
      _replayingStateStream(
        source: _archiveDiscoveryPhaseController.stream,
        snapshot: () => archiveDiscoveryPhases,
      );

  bool get canPersistPasswords => _persistCredentials == true;

  Stream<LinkedXmppAccountStatus?> watchStatus(String accountJid) {
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
    return statusStream
        .map(
          (statuses) => (
            statuses[normalizedAccountJid],
            _principalService
                    .linkedBlockingManager(normalizedAccountJid)
                    ?.ready ==
                true,
          ),
        )
        .distinct()
        .map((snapshot) => snapshot.$1);
  }

  Stream<List<LinkedXmppAccount>> watchAccounts(String principalJid) async* {
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final database = await _principalService.database;
    yield* database.watchLinkedXmppAccounts(
      principalJid: normalizedPrincipalJid,
    );
  }

  Future<MamPageResult> hydrateLatestHistoryForChatSession({
    required String sessionId,
    required Chat chat,
  }) {
    final scope = _linkedHistoryScope(chat);
    final historySession = _historySession(
      sessionId: sessionId,
      accountJid: scope.accountJid,
      peerJid: scope.peerJid,
    );
    return historySession.operations.run(
      () => _hydrateLatestHistory(
        sessionId: sessionId,
        historySession: historySession,
      ),
    );
  }

  Future<MamPageResult?> loadEarlierHistoryForChatSession({
    required String sessionId,
    required Chat chat,
  }) {
    final scope = _linkedHistoryScope(chat);
    final historySession = _historySession(
      sessionId: sessionId,
      accountJid: scope.accountJid,
      peerJid: scope.peerJid,
    );
    return historySession.operations.run(() async {
      if (historySession.phase ==
          _LinkedXmppHistorySessionPhase.uninitialized) {
        await _hydrateLatestHistory(
          sessionId: sessionId,
          historySession: historySession,
        );
      }
      if (!_historySessionIsCurrent(sessionId, historySession) ||
          historySession.phase == _LinkedXmppHistorySessionPhase.exhausted) {
        return null;
      }
      final beforeCursor = historySession.beforeCursor;
      if (beforeCursor == null || beforeCursor.isEmpty) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.archive,
        );
      }
      final linkedSession = _archiveSessionFor(historySession.accountJid);
      final result = await linkedSession.fetchHistoricalArchivePage(
        peerJid: historySession.peerJid,
        before: beforeCursor,
        pageSize: _chatHistoryPageSize,
      );
      if (!_historySessionIsCurrent(sessionId, historySession)) {
        return result;
      }
      _applyHistoryPageResult(
        historySession: historySession,
        previousCursor: beforeCursor,
        result: result,
      );
      return result;
    });
  }

  void disposeHistoryArchiveSession(String sessionId) {
    final normalizedSessionId = sessionId.trim();
    if (normalizedSessionId.isEmpty) return;
    _historySessions.remove(normalizedSessionId);
  }

  final historyImports = HistoryImports();

  bool canImportHistory(String accountJid) =>
      _sessions[accountJid]?.canImportHistory == true;

  Future<List<String>> refreshForHome() async {
    final targets = await _operations.run(() async {
      final principal = _principalJid;
      if (principal == null || !_foreground) {
        return <String, _LinkedXmppSession?>{};
      }
      _ensureActivePrincipal(principal);
      final db = await _principalService.database;
      final accounts = await db.getLinkedXmppAccounts(principalJid: principal);
      await _reconcileLocked(accounts);
      return {
        for (final account in accounts)
          if (account.enabled)
            account.accountJid: _sessions[account.accountJid],
      };
    });
    return _refreshSessions(targets, rosterOnly: false);
  }

  Future<bool?> refreshList({
    required String? accountJid,
    required bool rosterOnly,
  }) async {
    final principal = _principalJid;
    if (principal == null || !_foreground) return false;
    final db = await _principalService.database;
    final targets = <String, _LinkedXmppSession?>{};
    if (accountJid != null) {
      final account = await db.getLinkedXmppAccount(
        principalJid: principal,
        accountJid: accountJid,
      );
      if (account == null) return null;
      if (!account.enabled) return false;
      targets[accountJid] = _sessions[accountJid];
    } else {
      for (final account in await db.getLinkedXmppAccounts(
        principalJid: principal,
      )) {
        if (account.enabled) {
          targets[account.accountJid] = _sessions[account.accountJid];
        }
      }
    }
    if (targets.isEmpty) return null;
    _ensureActivePrincipal(principal);
    final failures = await _refreshSessions(targets, rosterOnly: rosterOnly);
    return failures.isEmpty &&
        _principalJid == principal &&
        (rosterOnly ||
            targets.values.every(
              (session) => session?.canQueryArchive == true,
            ));
  }

  Future<List<String>> _refreshSessions(
    Map<String, _LinkedXmppSession?> targets, {
    required bool rosterOnly,
  }) async {
    final results = await Future.wait(
      targets.entries.indexed.map((indexedTarget) async {
        final (index, target) = indexedTarget;
        final session = target.value;
        if (session == null) return target.key;
        final timer = SafeLogging.refreshDiagnosticsEnabled
            ? (Stopwatch()..start())
            : null;
        var succeeded = false;
        try {
          if (rosterOnly) {
            final connection = session.outboundConnection;
            if (connection == null) return target.key;
            await connection.refreshLinkedRoster();
          } else {
            await session.refreshForHome();
          }
          succeeded = true;
          return null;
        } on Exception catch (error, stack) {
          _log.fine('Linked XMPP home refresh failed.', error, stack);
          return target.key;
        } finally {
          SafeLogging.traceRefresh(
            'pull linked account=${index + 1} '
            'ms=${timer?.elapsedMilliseconds} success=$succeeded',
          );
        }
      }),
    );
    final failed = results.whereType<String>().toList(growable: false);
    SafeLogging.traceRefresh(
      'linked XMPP enabled=${targets.length} failed=${failed.length}',
    );
    return failed;
  }

  Future<void> importHistory(String accountJid, int limit) async {
    final principal = _principalJid;
    if (principal == null) throw const HistoryImportUnavailable();
    if (accountJid == principal) {
      return _principalService.importPrincipalHistory(accountJid, limit);
    }
    if (!canImportHistory(accountJid)) throw const HistoryImportUnavailable();
    if (_archiveDiscoveryPhases[accountJid]?.needsRecentWindow != false) {
      try {
        await _archiveSessionFor(accountJid).retryInitialArchive(limit);
        _ensureActivePrincipal(principal);
        return;
      } on XmppException {
        throw const HistoryImportUnavailable();
      } on LinkedXmppAccountException {
        throw const HistoryImportUnavailable();
      } on TimeoutException {
        throw const HistoryImportUnavailable();
      }
    }
    return historyImports.import(
      source: HistorySource(MessageTransport.xmpp, accountJid),
      limit: limit,
      fetch: (size, saving) async {
        try {
          _ensureActivePrincipal(principal);
          final page = await loadOlderConversations(
            principalJid: principal,
            accountJid: accountJid,
            pageSize: size,
            onProgress: saving,
          );
          _ensureActivePrincipal(principal);
          return HistoryPage(page.checked, page.added, page.complete);
        } on LinkedXmppAccountException {
          throw const HistoryImportUnavailable();
        } on XmppException {
          throw const HistoryImportUnavailable();
        } on TimeoutException {
          throw const HistoryImportUnavailable();
        }
      },
    );
  }

  Future<MamPageResult> loadOlderConversations({
    required String principalJid,
    required String accountJid,
    int pageSize = _archiveDiscoveryPageSize,
    HistorySaveProgress? onProgress,
  }) async {
    RangeError.checkValueInInterval(pageSize, 1, _archiveDiscoveryPageSize);
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
    late final _LinkedXmppSession linkedSession;
    await _operations.run(() async {
      _ensureActivePrincipal(normalizedPrincipalJid);
      linkedSession = _archiveSessionFor(normalizedAccountJid);
    });
    final result = await linkedSession.loadOlderConversations(
      pageSize: pageSize,
      onProgress: onProgress,
    );
    await _operations.run(() async {
      _ensureActivePrincipal(normalizedPrincipalJid);
      if (!identical(_sessions[normalizedAccountJid], linkedSession)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.connection,
        );
      }
    });
    return result;
  }

  Future<MamPageResult> _hydrateLatestHistory({
    required String sessionId,
    required _LinkedXmppHistorySession historySession,
  }) async {
    if (!_historySessionIsCurrent(sessionId, historySession)) {
      return const MamPageResult(complete: true);
    }
    switch (historySession.phase) {
      case _LinkedXmppHistorySessionPhase.available:
        return MamPageResult(
          complete: false,
          firstId: historySession.beforeCursor,
        );
      case _LinkedXmppHistorySessionPhase.exhausted:
        return const MamPageResult(complete: true);
      case _LinkedXmppHistorySessionPhase.uninitialized:
        break;
    }
    final principalJid = _principalJid;
    if (principalJid == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final database = await _principalService.database;
    final syncState = await database.getLinkedXmppMamSyncState(
      principalJid: principalJid,
      accountJid: historySession.accountJid,
    );
    if (!_historySessionIsCurrent(sessionId, historySession)) {
      return const MamPageResult(complete: true);
    }
    if (syncState?.phase.hasCompleteLocalArchive == true) {
      historySession.phase = _LinkedXmppHistorySessionPhase.exhausted;
      return const MamPageResult(complete: true);
    }
    final result = await _archiveSessionFor(historySession.accountJid)
        .fetchHistoricalArchivePage(
          peerJid: historySession.peerJid,
          before: '',
          pageSize: _chatHistoryPageSize,
        );
    if (!_historySessionIsCurrent(sessionId, historySession)) {
      return result;
    }
    _applyHistoryPageResult(historySession: historySession, result: result);
    return result;
  }

  void _applyHistoryPageResult({
    required _LinkedXmppHistorySession historySession,
    required MamPageResult result,
    String? previousCursor,
  }) {
    if (result.complete) {
      historySession
        ..phase = _LinkedXmppHistorySessionPhase.exhausted
        ..beforeCursor = null;
      return;
    }
    final nextCursor = result.firstId;
    if (nextCursor == null ||
        nextCursor.isEmpty ||
        nextCursor == previousCursor ||
        !historySession.usedBeforeCursors.add(nextCursor)) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    historySession
      ..phase = _LinkedXmppHistorySessionPhase.available
      ..beforeCursor = nextCursor;
  }

  _LinkedXmppHistorySession _historySession({
    required String sessionId,
    required String accountJid,
    required String peerJid,
  }) {
    final normalizedSessionId = sessionId.trim();
    if (normalizedSessionId.isEmpty) {
      throw ArgumentError.value(sessionId, 'sessionId');
    }
    final existing = _historySessions[normalizedSessionId];
    if (existing != null) {
      if (!existing.matches(accountJid: accountJid, peerJid: peerJid)) {
        throw StateError('Linked history session scope changed.');
      }
      return existing;
    }
    final created = _LinkedXmppHistorySession(
      accountJid: accountJid,
      peerJid: peerJid,
    );
    _historySessions[normalizedSessionId] = created;
    return created;
  }

  bool _historySessionIsCurrent(
    String sessionId,
    _LinkedXmppHistorySession session,
  ) => identical(_historySessions[sessionId.trim()], session);

  ({String accountJid, String peerJid}) _linkedHistoryScope(Chat chat) {
    final accountJid = normalizedBareAddressValue(chat.accountJid);
    final peerJid = normalizedBareAddressValue(chat.peerJid);
    final principalJid = _principalJid;
    if (principalJid == null ||
        !chat.isLinkedXmppChat(principalJid) ||
        chat.type != ChatType.chat ||
        accountJid == null ||
        peerJid == null) {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.archive);
    }
    return (accountJid: accountJid, peerJid: peerJid);
  }

  _LinkedXmppSession _archiveSessionFor(String accountJid) {
    final session = _sessions[accountJid];
    if (session == null || !session.canQueryArchive) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    return session;
  }

  void _ensureActivePrincipal(String principalJid) {
    if (_lifecycle != _LinkedXmppAccountLifecycle.active ||
        _principalJid != principalJid) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
  }

  Future<bool> configurePrincipalCredentialPersistence({
    required String principalJid,
    required bool persistCredentials,
  }) => _operations.run(() async {
    _ensureNotClosed();
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    if (_credentialPolicyPrincipalJid != normalizedPrincipalJid) {
      _sessionPasswords.clear();
      _rejectedAuthenticationConfigurations.clear();
    }
    _credentialPolicyPrincipalJid = normalizedPrincipalJid;
    _persistCredentials = persistCredentials;
    _passwordPersistences.clear();
    _emitPasswordPersistences();
    final database = await _principalService.database;
    await _primeCredentialStatesLocked(
      principalJid: normalizedPrincipalJid,
      accounts: await database.getLinkedXmppAccounts(
        principalJid: normalizedPrincipalJid,
      ),
    );
    return !_passwordPersistences.values.contains(
      LinkedXmppPasswordPersistence.unavailable,
    );
  });

  Future<void> activate({
    required String principalJid,
    required bool foreground,
  }) => _operations.run(() async {
    _ensureNotClosed();
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    if (_credentialPolicyPrincipalJid != normalizedPrincipalJid ||
        _persistCredentials == null) {
      throw StateError(
        'Linked XMPP credential persistence must be configured by '
        'authentication before activation.',
      );
    }
    await _deactivateLocked(
      clearSessionPasswords:
          _principalJid != null && _principalJid != normalizedPrincipalJid,
      clearCredentialPolicy: false,
    );
    _principalJid = normalizedPrincipalJid;
    _foreground = foreground;
    _lifecycle = _LinkedXmppAccountLifecycle.active;

    final database = await _principalService.database;
    final iterator = StreamIterator<List<LinkedXmppAccount>>(
      database.watchLinkedXmppAccounts(principalJid: normalizedPrincipalJid),
    );
    _accountIterator = iterator;
    if (await iterator.moveNext()) {
      await _reconcileLocked(iterator.current);
    }
    unawaited(_pumpAccountChanges(iterator));
  });

  Future<void> setForeground(bool foreground) {
    if (!foreground) cancelVerification();
    return _operations.run(() async {
      _ensureNotClosed();
      _foreground = foreground;
      if (_lifecycle != _LinkedXmppAccountLifecycle.active) {
        return;
      }
      await _reconcileFromDatabaseLocked();
    });
  }

  Future<void> deactivate() {
    cancelVerification();
    return _operations.run(
      () => _deactivateLocked(
        clearSessionPasswords: true,
        clearCredentialPolicy: true,
      ),
    );
  }

  Completer<void> _verificationCancellation = Completer<void>();

  void cancelVerification() {
    _verificationCancellation.complete();
    _verificationCancellation = Completer<void>();
  }

  Future<void> _verifyCredentials(
    LinkedXmppAccount account,
    String password,
    Completer<void> cancellation,
    Completer<void>? callerCancellation,
  ) async {
    _ensureActivePrincipal(account.principalJid);
    if (cancellation.isCompleted ||
        callerCancellation?.isCompleted == true ||
        !_foreground) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    final connection = await _buildConnection();
    try {
      await _LinkedXmppSession.configureLogin(connection, account, password);
      if (cancellation.isCompleted || callerCancellation?.isCompleted == true) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.connection,
        );
      }
      final result = await Future.any([
        connection.connect(
          shouldReconnect: false,
          waitForConnection: true,
          waitUntilLogin: true,
          enableReconnectOnSuccess: false,
        ),
        if (callerCancellation != null)
          callerCancellation.future.then(
            (_) => throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.connection,
            ),
          ),
        cancellation.future.then(
          (_) => throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.connection,
          ),
        ),
      ]).timeout(_LinkedXmppSession._connectTimeout);
      if (result.isType<mox.XmppError>()) {
        final error = result.get<mox.XmppError>();
        throw LinkedXmppAccountException(_connectionFailure(error), error);
      }
      if (!result.get<bool>()) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.authentication,
        );
      }
    } on TimeoutException {
      throw const LinkedXmppAccountException(LinkedXmppAccountFailure.timeout);
    } on HandshakeException {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.certificate,
      );
    } on SocketException {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    } finally {
      try {
        await connection.disableReconnectAndQuiesce();
        await connection.dispose();
      } finally {
        await connection.socketWrapper.closeStreams();
      }
    }
    if (cancellation.isCompleted || callerCancellation?.isCompleted == true) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.connection,
      );
    }
    _ensureActivePrincipal(account.principalJid);
  }

  static LinkedXmppAccountFailure _connectionFailure(mox.XmppError error) {
    if (_LinkedXmppSession._isAuthenticationError(error)) {
      return LinkedXmppAccountFailure.authentication;
    }
    if (error is mox.NegotiatorReturnedError) {
      return _connectionFailure(error.error);
    }
    if (error is mox.TimeoutError) return LinkedXmppAccountFailure.timeout;
    if (error is mox.StartTLSFailedError ||
        (error is mox.SocketError && error.event.error is HandshakeException)) {
      return LinkedXmppAccountFailure.certificate;
    }
    return LinkedXmppAccountFailure.connection;
  }

  Future<void> addAccount({
    required String principalJid,
    required String accountJid,
    required String password,
    required bool rememberPassword,
    String? hostOverride,
    int? portOverride,
    LinkedXmppEndpointSecurity? endpointSecurity,
    Completer<void>? callerCancellation,
  }) {
    final cancellation = _verificationCancellation;
    return _operations.run(() async {
      _ensureNotClosed();
      if (validatedAccountAddress(accountJid) == null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.invalidAccountJid,
        );
      }
      final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
      final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
      if (isAxiImAccountAddress(normalizedAccountJid)) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.axiImAccountCannotBeLinked,
        );
      }
      if (normalizedPrincipalJid == normalizedAccountJid) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.principalAccountCannotBeLinked,
        );
      }
      final normalizedPassword = _requiredPassword(password);
      final endpoint = _validateEndpoint(
        hostOverride: hostOverride,
        portOverride: portOverride,
        endpointSecurity: endpointSecurity,
      );
      final database = await _principalService.database;
      if (await database.getLinkedXmppAccount(
            principalJid: normalizedPrincipalJid,
            accountJid: normalizedAccountJid,
          ) !=
          null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.accountAlreadyLinked,
        );
      }

      final account = LinkedXmppAccount(
        principalJid: normalizedPrincipalJid,
        accountJid: normalizedAccountJid,
        enabled: true,
        hostOverride: endpoint.host,
        portOverride: endpoint.port,
        endpointSecurity: endpoint.security,
        linkedAt: DateTime.timestamp(),
        authenticatedAt: DateTime.timestamp(),
      );
      await _verifyCredentials(
        account,
        normalizedPassword,
        cancellation,
        callerCancellation,
      );
      await database.saveLinkedXmppAccount(account);
      try {
        await _storePasswordLocked(
          principalJid: normalizedPrincipalJid,
          accountJid: normalizedAccountJid,
          password: normalizedPassword,
          rememberPassword: rememberPassword,
        );
        await _principalService.applyCachedLinkedConversationAnnotations(
          accountJid: normalizedAccountJid,
        );
      } on LinkedXmppAccountException {
        await database.deleteLinkedXmppAccount(
          principalJid: normalizedPrincipalJid,
          accountJid: normalizedAccountJid,
        );
        rethrow;
      }
      _rejectedAuthenticationConfigurations.remove(normalizedAccountJid);
    });
  }

  Future<void> updateAccount({
    required String principalJid,
    required String accountJid,
    String? password,
    bool? rememberPassword,
    String? hostOverride,
    int? portOverride,
    LinkedXmppEndpointSecurity? endpointSecurity,
    Completer<void>? callerCancellation,
  }) {
    final cancellation = _verificationCancellation;
    return _operations.run(() async {
      _ensureNotClosed();
      if (validatedAccountAddress(accountJid) == null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.invalidAccountJid,
        );
      }
      final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
      final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
      final endpoint = _validateEndpoint(
        hostOverride: hostOverride,
        portOverride: portOverride,
        endpointSecurity: endpointSecurity,
      );
      final database = await _principalService.database;
      final existing = await database.getLinkedXmppAccount(
        principalJid: normalizedPrincipalJid,
        accountJid: normalizedAccountJid,
      );
      if (existing == null) {
        throw const LinkedXmppAccountException(
          LinkedXmppAccountFailure.accountNotFound,
        );
      }

      final passwordKey = linkedXmppPasswordCredentialKey(
        principalJid: normalizedPrincipalJid,
        accountJid: normalizedAccountJid,
      );
      final previousStoredPassword = await _readCredentialValue(passwordKey);
      final hadSessionPassword = _sessionPasswords.containsKey(
        normalizedAccountJid,
      );
      final previousSessionPassword = _sessionPasswords[normalizedAccountJid];
      String? resolvedPassword;
      bool? resolvedRememberPassword;
      if (password != null) {
        resolvedPassword = _requiredPassword(password);
        resolvedRememberPassword =
            rememberPassword ??
            (_persistCredentials == true &&
                previousStoredPassword?.isNotEmpty == true);
      } else if (rememberPassword != null) {
        resolvedPassword = previousSessionPassword;
        if (resolvedPassword?.isNotEmpty != true &&
            previousStoredPassword?.isNotEmpty == true) {
          resolvedPassword = previousStoredPassword;
        }
        if (resolvedPassword == null && rememberPassword) {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.passwordRequired,
          );
        }
        resolvedRememberPassword = rememberPassword;
      }

      var edited = existing.copyWith(
        hostOverride: Value(endpoint.host),
        portOverride: Value(endpoint.port),
        endpointSecurity: Value(endpoint.security),
      );
      final requiresVerification =
          password != null ||
          existing.hostOverride != endpoint.host ||
          existing.portOverride != endpoint.port ||
          existing.endpointSecurity != endpoint.security;
      if (requiresVerification) {
        final candidate =
            password ??
            await _readPasswordLocked(
              principalJid: normalizedPrincipalJid,
              accountJid: normalizedAccountJid,
            );
        if (candidate == null) {
          throw const LinkedXmppAccountException(
            LinkedXmppAccountFailure.passwordRequired,
          );
        }
        await _verifyCredentials(
          edited,
          candidate,
          cancellation,
          callerCancellation,
        );
        edited = edited.copyWith(authenticatedAt: Value(DateTime.timestamp()));
      }
      await database.saveLinkedXmppAccount(edited);
      if (resolvedRememberPassword != null) {
        try {
          if (resolvedPassword == null) {
            if (!await _credentialStore.delete(key: passwordKey)) {
              throw const LinkedXmppAccountException(
                LinkedXmppAccountFailure.credentialStorage,
              );
            }
            _sessionPasswords.remove(normalizedAccountJid);
          } else {
            await _storePasswordLocked(
              principalJid: normalizedPrincipalJid,
              accountJid: normalizedAccountJid,
              password: resolvedPassword,
              rememberPassword: resolvedRememberPassword,
            );
          }
        } on LinkedXmppAccountException {
          await database.saveLinkedXmppAccount(existing);
          final credentialRestored = previousStoredPassword == null
              ? await _credentialStore.delete(key: passwordKey)
              : await _credentialStore.write(
                  key: passwordKey,
                  value: previousStoredPassword,
                );
          if (hadSessionPassword) {
            _sessionPasswords[normalizedAccountJid] = previousSessionPassword!;
          } else {
            _sessionPasswords.remove(normalizedAccountJid);
          }
          if (!credentialRestored) {
            _setPasswordPersistence(
              normalizedAccountJid,
              LinkedXmppPasswordPersistence.unavailable,
            );
            throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.credentialStorage,
            );
          }
          _setPasswordPersistence(
            normalizedAccountJid,
            previousStoredPassword != null
                ? LinkedXmppPasswordPersistence.remembered
                : hadSessionPassword
                ? LinkedXmppPasswordPersistence.sessionOnly
                : LinkedXmppPasswordPersistence.missing,
          );
          rethrow;
        }
      }
      if (requiresVerification) {
        _rejectedAuthenticationConfigurations.remove(normalizedAccountJid);
      }
    });
  }

  Future<void> setEnabled({
    required String principalJid,
    required String accountJid,
    required bool enabled,
  }) => _operations.run(() async {
    _ensureNotClosed();
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
    final database = await _principalService.database;
    final existing = await database.getLinkedXmppAccount(
      principalJid: normalizedPrincipalJid,
      accountJid: normalizedAccountJid,
    );
    if (existing == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.accountNotFound,
      );
    }
    await database.saveLinkedXmppAccount(
      LinkedXmppAccount(
        principalJid: existing.principalJid,
        accountJid: existing.accountJid,
        enabled: enabled,
        hostOverride: existing.hostOverride,
        portOverride: existing.portOverride,
        endpointSecurity: existing.endpointSecurity,
        linkedAt: existing.linkedAt,
        authenticatedAt: existing.authenticatedAt,
      ),
    );
    if (!enabled &&
        _sessions[normalizedAccountJid]?.principalJid ==
            normalizedPrincipalJid) {
      await _stopSessionLocked(normalizedAccountJid);
      _setStatus(normalizedAccountJid, LinkedXmppAccountStatus.disabled);
    }
  });

  Future<LinkedXmppAccountWarning?> removeAccount({
    required String principalJid,
    required String accountJid,
  }) => _operations.run(() async {
    _ensureNotClosed();
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
    final database = await _principalService.database;
    final account = await database.getLinkedXmppAccount(
      principalJid: normalizedPrincipalJid,
      accountJid: normalizedAccountJid,
    );
    if (account == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.accountNotFound,
      );
    }
    LinkedXmppAccountWarning? warning;
    var credentialDeleted = true;
    try {
      final password = await _readPasswordLocked(
        principalJid: normalizedPrincipalJid,
        accountJid: normalizedAccountJid,
      );
      if (password == null) {
        warning = LinkedXmppAccountWarning.remoteDeviceRetirement;
      } else {
        await _retireAccountDevice(
          principalJid: normalizedPrincipalJid,
          account: account,
          password: password,
          database: database,
          onStatus: (status) => _setStatus(normalizedAccountJid, status),
        );
      }
    } on LinkedXmppAccountException catch (error, stackTrace) {
      warning = LinkedXmppAccountWarning.remoteDeviceRetirement;
      _log.warning(
        'Could not retire the linked OMEMO device before local unlink '
        '(${error.reason.name}).',
        error.wrapped,
        stackTrace,
      );
    } finally {
      try {
        await _stopSessionLocked(normalizedAccountJid);
      } finally {
        credentialDeleted = await _credentialStore.delete(
          key: linkedXmppPasswordCredentialKey(
            principalJid: normalizedPrincipalJid,
            accountJid: normalizedAccountJid,
          ),
        );
        if (credentialDeleted) {
          if (warning == null) {
            await database.deleteLinkedXmppAccountAndEncryptionState(
              principalJid: normalizedPrincipalJid,
              accountJid: normalizedAccountJid,
            );
          } else {
            await database.deleteLinkedXmppAccount(
              principalJid: normalizedPrincipalJid,
              accountJid: normalizedAccountJid,
            );
          }
          historyImports.forget(
            HistorySource(MessageTransport.xmpp, normalizedAccountJid),
          );
          _principalService.releaseLegacyOmemoEngineForAccount(
            principalJid: normalizedPrincipalJid,
            accountJid: normalizedAccountJid,
          );
          _rejectedAuthenticationConfigurations.remove(normalizedAccountJid);
        } else {
          await database.saveLinkedXmppAccount(
            LinkedXmppAccount(
              principalJid: account.principalJid,
              accountJid: account.accountJid,
              enabled: false,
              hostOverride: account.hostOverride,
              portOverride: account.portOverride,
              endpointSecurity: account.endpointSecurity,
              linkedAt: account.linkedAt,
              authenticatedAt: account.authenticatedAt,
            ),
          );
          _setPasswordPersistence(
            normalizedAccountJid,
            LinkedXmppPasswordPersistence.unavailable,
          );
        }
        _sessionPasswords.remove(normalizedAccountJid);
      }
    }
    if (!credentialDeleted) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.credentialStorage,
      );
    }
    return warning;
  });

  Future<void> deletePrincipalAccountCredentials(String principalJid) =>
      _operations.run(() async {
        _ensureNotClosed();
        final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
        final database = await _principalService.database;
        final accounts = await database.getLinkedXmppAccounts(
          principalJid: normalizedPrincipalJid,
        );
        try {
          for (final account in accounts) {
            try {
              final password = await _readPasswordLocked(
                principalJid: normalizedPrincipalJid,
                accountJid: account.accountJid,
              );
              if (password == null) continue;
              await _retireAccountDevice(
                principalJid: normalizedPrincipalJid,
                account: account,
                password: password,
                database: database,
                onStatus: (_) {},
              );
            } on LinkedXmppAccountException catch (error, stackTrace) {
              _log.warning(
                'Could not retire a linked OMEMO device before explicit '
                'principal-account deletion (${error.reason.name}).',
                error.wrapped,
                stackTrace,
              );
            }
          }
        } finally {
          final credentialDeletionResults = await Future.wait(
            accounts.map((account) async {
              var deleted = false;
              try {
                await _stopSessionLocked(account.accountJid);
              } finally {
                deleted = await _credentialStore.delete(
                  key: linkedXmppPasswordCredentialKey(
                    principalJid: normalizedPrincipalJid,
                    accountJid: account.accountJid,
                  ),
                );
                if (deleted) {
                  await database.deleteLinkedXmppAccountAndEncryptionState(
                    principalJid: normalizedPrincipalJid,
                    accountJid: account.accountJid,
                  );
                  _principalService.releaseLegacyOmemoEngineForAccount(
                    principalJid: normalizedPrincipalJid,
                    accountJid: account.accountJid,
                  );
                  _rejectedAuthenticationConfigurations.remove(
                    account.accountJid,
                  );
                }
                _sessionPasswords.remove(account.accountJid);
              }
              return deleted;
            }),
          );
          if (credentialDeletionResults.contains(false)) {
            throw const LinkedXmppAccountException(
              LinkedXmppAccountFailure.credentialStorage,
            );
          }
        }
      });

  Future<void> close() {
    cancelVerification();
    return _operations.run(() async {
      if (_lifecycle == _LinkedXmppAccountLifecycle.closed) {
        return;
      }
      await _deactivateLocked(
        clearSessionPasswords: true,
        clearCredentialPolicy: true,
      );
      _lifecycle = _LinkedXmppAccountLifecycle.closed;
      await _statusController.close();
      await _passwordPersistenceController.close();
      await _archiveDiscoveryPhaseController.close();
    });
  }

  Future<void> _pumpAccountChanges(
    StreamIterator<List<LinkedXmppAccount>> iterator,
  ) async {
    while (await iterator.moveNext()) {
      await _operations.run(() async {
        if (_lifecycle != _LinkedXmppAccountLifecycle.active ||
            !identical(_accountIterator, iterator)) {
          return;
        }
        await _reconcileFromDatabaseLocked();
      });
    }
  }

  Future<void> _reconcileFromDatabaseLocked() async {
    final principalJid = _principalJid;
    if (_lifecycle != _LinkedXmppAccountLifecycle.active ||
        principalJid == null) {
      return;
    }
    final database = await _principalService.database;
    await _reconcileLocked(
      await database.getLinkedXmppAccounts(principalJid: principalJid),
    );
  }

  Future<void> _reconcileLocked(List<LinkedXmppAccount> accounts) async {
    final principalJid = _principalJid;
    if (_lifecycle != _LinkedXmppAccountLifecycle.active ||
        principalJid == null) {
      return;
    }
    _principalService
        .updateLinkedSenderAddresses(principalJid, MessageTransport.xmpp, {
          for (final account in accounts)
            if (account.authenticatedAt != null) account.accountJid,
        });
    await _primeCredentialStatesLocked(
      principalJid: principalJid,
      accounts: accounts,
    );
    final database = await _principalService.database;
    final byJid = <String, LinkedXmppAccount>{
      for (final account in accounts) account.accountJid: account,
    };
    var archiveDiscoveryPhasesChanged = false;
    for (final account in accounts) {
      final syncState = await database.getLinkedXmppMamSyncState(
        principalJid: principalJid,
        accountJid: account.accountJid,
      );
      if (syncState == null) {
        archiveDiscoveryPhasesChanged =
            _archiveDiscoveryPhases.remove(account.accountJid) != null ||
            archiveDiscoveryPhasesChanged;
      } else {
        _setArchiveDiscoveryPhase(account.accountJid, syncState.phase);
      }
    }
    final discoveryPhaseCount = _archiveDiscoveryPhases.length;
    _archiveDiscoveryPhases.removeWhere(
      (accountJid, _) => !byJid.containsKey(accountJid),
    );
    if (archiveDiscoveryPhasesChanged ||
        _archiveDiscoveryPhases.length != discoveryPhaseCount) {
      _emitArchiveDiscoveryPhases();
    }
    for (final accountJid in _sessions.keys.toList(growable: false)) {
      final account = byJid[accountJid];
      if (account == null || !account.enabled || !_foreground) {
        await _stopSessionLocked(accountJid);
      }
    }

    for (final account in accounts) {
      if (!account.enabled) {
        _setStatus(account.accountJid, LinkedXmppAccountStatus.disabled);
        continue;
      }
      late final String? password;
      try {
        password = await _readPasswordLocked(
          principalJid: principalJid,
          accountJid: account.accountJid,
        );
      } on LinkedXmppAccountException catch (error, stackTrace) {
        if (error.reason != LinkedXmppAccountFailure.credentialStorage) rethrow;
        await _stopSessionLocked(account.accountJid);
        _log.warning(
          'Could not reconcile a linked account credential; retaining the '
          'database watcher so a later credential change can retry it.',
          error.wrapped,
          stackTrace,
        );
        _setStatus(
          account.accountJid,
          LinkedXmppAccountStatus.error,
          failure: error.reason,
        );
        continue;
      }
      if (password == null) {
        await _stopSessionLocked(account.accountJid);
        _setStatus(account.accountJid, LinkedXmppAccountStatus.needsPassword);
        continue;
      }
      final authenticationRejected = _authenticationRejectedFor(
        account: account,
        password: password,
      );
      if (authenticationRejected) {
        await _stopSessionLocked(account.accountJid);
        _setStatus(
          account.accountJid,
          LinkedXmppAccountStatus.needsPassword,
          failure: LinkedXmppAccountFailure.authentication,
        );
        continue;
      }
      if (!_foreground) {
        _setStatus(account.accountJid, LinkedXmppAccountStatus.paused);
        continue;
      }

      final current = _sessions[account.accountJid];
      if (current?.matches(account: account, password: password) == true) {
        continue;
      }
      await _stopSessionLocked(account.accountJid);
      late final _LinkedXmppSession session;
      session = _createSession(
        principalJid: principalJid,
        account: account,
        password: password,
        database: database,
        onStatus: (status) {
          if (identical(_sessions[account.accountJid], session)) {
            _setStatus(account.accountJid, status);
          }
        },
      );
      _sessions[account.accountJid] = session;
      unawaited(_startSession(account, session));
    }

    final accountJids = byJid.keys.toSet();
    final statusCount = _statuses.length;
    _statuses.removeWhere((accountJid, _) => !accountJids.contains(accountJid));
    if (_statuses.length != statusCount) {
      _connectionFailures.removeWhere((jid, _) => !accountJids.contains(jid));
      _emitStatuses();
    }
    final passwordPersistenceCount = _passwordPersistences.length;
    _passwordPersistences.removeWhere(
      (accountJid, _) => !accountJids.contains(accountJid),
    );
    if (_passwordPersistences.length != passwordPersistenceCount) {
      _emitPasswordPersistences();
    }
  }

  Future<void> _stopSessionLocked(String accountJid) async {
    _discardHistorySessionsForAccount(accountJid);
    final session = _sessions.remove(accountJid);
    if (session != null) {
      await session.close();
    }
  }

  Future<void> _startSession(
    LinkedXmppAccount account,
    _LinkedXmppSession session,
  ) async {
    LinkedXmppAccountFailure? failure;
    try {
      await session.start();
    } on LinkedXmppAccountException catch (error, stackTrace) {
      if (!identical(_sessions[account.accountJid], session)) {
        return;
      }
      if (error.reason == LinkedXmppAccountFailure.authentication) {
        _rejectedAuthenticationConfigurations[account.accountJid] = (
          password: session.password,
          hostOverride: account.hostOverride,
          portOverride: account.portOverride,
          endpointSecurity: account.endpointSecurity,
        );
      }
      failure = error.reason;
      _log.warning(
        'Linked XMPP account session failed (${error.reason.name}).',
        error.wrapped,
        stackTrace,
      );
    } finally {
      if (identical(_sessions[account.accountJid], session)) {
        _sessions.remove(account.accountJid);
        _discardHistorySessionsForAccount(account.accountJid);
        _setStatus(
          account.accountJid,
          failure == LinkedXmppAccountFailure.authentication
              ? LinkedXmppAccountStatus.needsPassword
              : LinkedXmppAccountStatus.error,
          failure: failure,
        );
        await session.close();
      }
    }
  }

  _LinkedXmppSession _createSession({
    required String principalJid,
    required LinkedXmppAccount account,
    required String password,
    required XmppDatabase database,
    required void Function(LinkedXmppAccountStatus status) onStatus,
  }) => _LinkedXmppSession(
    principalJid: principalJid,
    account: account,
    password: password,
    database: database,
    messageService: _principalService,
    buildConnection: _buildConnection,
    buildEncryptionManagers: _buildEncryptionManagers,
    onStatus: onStatus,
    onAvailabilityChanged: _emitStatuses,
    historyImports: historyImports,
    onMamSyncState: (state) =>
        _setArchiveDiscoveryPhase(account.accountJid, state.phase),
  );

  bool _authenticationRejectedFor({
    required LinkedXmppAccount account,
    required String password,
  }) {
    final rejected = _rejectedAuthenticationConfigurations[account.accountJid];
    if (rejected == null) {
      return false;
    }
    if (rejected.password == password &&
        rejected.hostOverride == account.hostOverride &&
        rejected.portOverride == account.portOverride &&
        rejected.endpointSecurity == account.endpointSecurity) {
      return true;
    }
    _rejectedAuthenticationConfigurations.remove(account.accountJid);
    return false;
  }

  Future<void> _retireAccountDevice({
    required String principalJid,
    required LinkedXmppAccount account,
    required String password,
    required XmppDatabase database,
    required void Function(LinkedXmppAccountStatus status) onStatus,
  }) async {
    final activeSession = _sessions[account.accountJid];
    if (activeSession?.matches(account: account, password: password) == true &&
        activeSession!.canRetireOwnEncryptionDevice) {
      await activeSession.retireOwnEncryptionDevice();
      await _stopSessionLocked(account.accountJid);
      return;
    }
    await _stopSessionLocked(account.accountJid);
    final retirementSession = _createSession(
      principalJid: principalJid,
      account: account,
      password: password,
      database: database,
      onStatus: onStatus,
    );
    try {
      await retirementSession.retireOwnEncryptionDevice();
    } finally {
      await retirementSession.close();
    }
  }

  Future<void> _deactivateLocked({
    required bool clearSessionPasswords,
    required bool clearCredentialPolicy,
  }) async {
    historyImports.clear();
    _lifecycle = _LinkedXmppAccountLifecycle.inactive;
    final iterator = _accountIterator;
    _accountIterator = null;
    final activeAccountJids = _sessions.keys.toList(growable: false);
    try {
      await Future.wait<void>(<Future<void>>[
        if (iterator != null) iterator.cancel(),
        ...activeAccountJids.map(_stopSessionLocked),
      ]);
    } finally {
      _sessions.clear();
      _historySessions.clear();
      _rejectedAuthenticationConfigurations.clear();
      _statuses.clear();
      _connectionFailures.clear();
      _archiveDiscoveryPhases.clear();
      _principalJid = null;
      if (clearSessionPasswords) {
        _sessionPasswords.clear();
      }
      if (clearCredentialPolicy) {
        _credentialPolicyPrincipalJid = null;
        _persistCredentials = null;
        _passwordPersistences.clear();
        _emitPasswordPersistences();
      }
      _emitStatuses();
      _emitArchiveDiscoveryPhases();
    }
  }

  Future<String?> _readPasswordLocked({
    required String principalJid,
    required String accountJid,
  }) async {
    if (_passwordPersistences[accountJid] ==
        LinkedXmppPasswordPersistence.unavailable) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.credentialStorage,
      );
    }
    final sessionPassword = _sessionPasswords[accountJid];
    if (sessionPassword != null && sessionPassword.isNotEmpty) {
      return sessionPassword;
    }
    if (!_passwordPersistences.containsKey(accountJid)) {
      await _refreshCredentialStateLocked(
        principalJid: principalJid,
        accountJid: accountJid,
      );
    }
    if (_passwordPersistences[accountJid] ==
        LinkedXmppPasswordPersistence.unavailable) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.credentialStorage,
      );
    }
    final refreshedSessionPassword = _sessionPasswords[accountJid];
    if (refreshedSessionPassword != null &&
        refreshedSessionPassword.isNotEmpty) {
      return refreshedSessionPassword;
    }
    return null;
  }

  Future<void> _primeCredentialStatesLocked({
    required String principalJid,
    required List<LinkedXmppAccount> accounts,
  }) async {
    for (final account in accounts) {
      if (_passwordPersistences.containsKey(account.accountJid)) continue;
      await _refreshCredentialStateLocked(
        principalJid: principalJid,
        accountJid: account.accountJid,
      );
    }
  }

  Future<void> _refreshCredentialStateLocked({
    required String principalJid,
    required String accountJid,
  }) async {
    if (_credentialPolicyPrincipalJid != principalJid ||
        _persistCredentials == null) {
      throw StateError(
        'Linked XMPP credential persistence is not configured for this '
        'principal.',
      );
    }
    final key = linkedXmppPasswordCredentialKey(
      principalJid: principalJid,
      accountJid: accountJid,
    );
    final hadSessionPassword = _sessionPasswords.containsKey(accountJid);
    final result = await _credentialStore.readResult(key: key);
    if (result case CredentialReadValue(:final value)) {
      _sessionPasswords.putIfAbsent(accountJid, () => value);
    }
    if (!_persistCredentials!) {
      final deleted = await _credentialStore.delete(key: key);
      if (!deleted) {
        if (!hadSessionPassword) {
          _sessionPasswords.remove(accountJid);
        }
        _log.warning(
          'Could not purge a persisted linked-account password for the '
          'active session-only principal.',
        );
        _setPasswordPersistence(
          accountJid,
          LinkedXmppPasswordPersistence.unavailable,
        );
        return;
      }
      if (result case CredentialReadFailure(:final error)) {
        _log.warning(
          'A linked-account password could not be read before its '
          'session-only purge.',
          error,
        );
      }
      _setPasswordPersistence(
        accountJid,
        _sessionPasswords.containsKey(accountJid)
            ? LinkedXmppPasswordPersistence.sessionOnly
            : LinkedXmppPasswordPersistence.missing,
      );
      return;
    }
    _setPasswordPersistence(accountJid, switch (result) {
      CredentialReadValue() => LinkedXmppPasswordPersistence.remembered,
      CredentialReadAbsent() =>
        _sessionPasswords.containsKey(accountJid)
            ? LinkedXmppPasswordPersistence.sessionOnly
            : LinkedXmppPasswordPersistence.missing,
      CredentialReadFailure(:final error) => _logCredentialReadFailure(error),
    });
  }

  Future<void> _storePasswordLocked({
    required String principalJid,
    required String accountJid,
    required String password,
    required bool rememberPassword,
  }) async {
    final key = linkedXmppPasswordCredentialKey(
      principalJid: principalJid,
      accountJid: accountJid,
    );
    if (_credentialPolicyPrincipalJid != principalJid ||
        _persistCredentials == null) {
      throw StateError(
        'Linked XMPP credential persistence is not configured for this '
        'principal.',
      );
    }
    final shouldPersist = rememberPassword && _persistCredentials!;
    final success = shouldPersist
        ? await _credentialStore.write(key: key, value: password)
        : await _credentialStore.delete(key: key);
    if (!success) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.credentialStorage,
      );
    }
    _sessionPasswords[accountJid] = password;
    _setPasswordPersistence(
      accountJid,
      shouldPersist
          ? LinkedXmppPasswordPersistence.remembered
          : LinkedXmppPasswordPersistence.sessionOnly,
    );
  }

  LinkedXmppPasswordPersistence _logCredentialReadFailure(Object error) {
    _log.warning(
      'Could not read the persisted password for a linked account.',
      error,
    );
    return LinkedXmppPasswordPersistence.unavailable;
  }

  void _setStatus(
    String accountJid,
    LinkedXmppAccountStatus status, {
    LinkedXmppAccountFailure? failure,
  }) {
    if (_statuses[accountJid] == status &&
        _connectionFailures[accountJid] == failure) {
      return;
    }
    if (failure == null) {
      _connectionFailures.remove(accountJid);
    } else {
      _connectionFailures[accountJid] = failure;
    }
    _statuses[accountJid] = status;
    _emitStatuses();
  }

  void _emitStatuses() {
    if (_lifecycle == _LinkedXmppAccountLifecycle.closed) {
      return;
    }
    _statusController.add(
      LinkedXmppConnectionSnapshot(_statuses, _connectionFailures),
    );
    _principalService.notifyLinkedBlockingAvailability();
  }

  void _setPasswordPersistence(
    String accountJid,
    LinkedXmppPasswordPersistence persistence,
  ) {
    if (_passwordPersistences[accountJid] == persistence) return;
    _passwordPersistences[accountJid] = persistence;
    _emitPasswordPersistences();
  }

  void _emitPasswordPersistences() {
    if (_lifecycle == _LinkedXmppAccountLifecycle.closed) return;
    _passwordPersistenceController.add(passwordPersistences);
  }

  void _setArchiveDiscoveryPhase(
    String accountJid,
    LinkedXmppMamSyncPhase phase,
  ) {
    if (_archiveDiscoveryPhases[accountJid] == phase) return;
    _archiveDiscoveryPhases[accountJid] = phase;
    _emitArchiveDiscoveryPhases();
  }

  void _emitArchiveDiscoveryPhases() {
    if (_lifecycle == _LinkedXmppAccountLifecycle.closed) return;
    _archiveDiscoveryPhaseController.add(archiveDiscoveryPhases);
  }

  Stream<T> _replayingStateStream<T>({
    required Stream<T> source,
    required T Function() snapshot,
  }) {
    late final StreamController<T> controller;
    StreamSubscription<T>? subscription;
    controller = StreamController<T>(
      sync: true,
      onListen: () {
        subscription = source.listen(
          controller.add,
          onError: (Object error, StackTrace stackTrace) =>
              controller.addError(error, stackTrace),
          onDone: controller.close,
        );
        controller.add(snapshot());
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  void _discardHistorySessionsForAccount(String accountJid) {
    _historySessions.removeWhere(
      (_, historySession) => historySession.accountJid == accountJid,
    );
  }

  String _normalizePrincipalJid(String value) => _normalizeAccountJid(
    value,
    const LinkedXmppAccountException(
      LinkedXmppAccountFailure.invalidPrincipalJid,
    ),
  );

  String _normalizeLinkedAccountJid(String value) => _normalizeAccountJid(
    value,
    const LinkedXmppAccountException(
      LinkedXmppAccountFailure.invalidAccountJid,
    ),
  );

  String _normalizeAccountJid(
    String value,
    LinkedXmppAccountException failure,
  ) {
    final jid = parseJid(value);
    if (jid == null || jid.local.isEmpty || !jid.isBare()) {
      throw failure;
    }
    return normalizedBareAddressValue(jid.toString())!;
  }

  String _requiredPassword(String value) {
    if (value.isEmpty) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.passwordRequired,
      );
    }
    return value;
  }

  ({String? host, int? port, LinkedXmppEndpointSecurity? security})
  _validateEndpoint({
    required String? hostOverride,
    required int? portOverride,
    required LinkedXmppEndpointSecurity? endpointSecurity,
  }) {
    final host = hostOverride?.trim();
    final configured =
        host?.isNotEmpty == true ||
        portOverride != null ||
        endpointSecurity != null;
    if (!configured) {
      return (host: null, port: null, security: null);
    }
    if (host == null ||
        host.isEmpty ||
        portOverride == null ||
        portOverride < 1 ||
        portOverride > 65535 ||
        endpointSecurity == null) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.invalidEndpoint,
      );
    }
    late final String normalizedHost;
    try {
      normalizedHost = xmppDomainToAscii(host);
    } on FormatException catch (error) {
      throw LinkedXmppAccountException(
        LinkedXmppAccountFailure.invalidEndpoint,
        error,
      );
    }
    return (
      host: normalizedHost,
      port: portOverride,
      security: endpointSecurity,
    );
  }

  void _ensureNotClosed() {
    if (_lifecycle == _LinkedXmppAccountLifecycle.closed) {
      throw StateError('LinkedXmppAccountService is closed.');
    }
  }

  Future<String?> _readCredentialValue(RegisteredCredentialKey key) async {
    final result = await _credentialStore.readResult(key: key);
    return switch (result) {
      CredentialReadValue(:final value) => value,
      CredentialReadAbsent() => null,
      CredentialReadFailure(:final error) => throw LinkedXmppAccountException(
        LinkedXmppAccountFailure.credentialStorage,
        error,
      ),
    };
  }
}
