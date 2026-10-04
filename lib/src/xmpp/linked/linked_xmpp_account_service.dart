// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:logging/logging.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:omemo_dart/omemo_dart.dart' as omemo show BTBVTrustState;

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
  passwordRequired,
  accountAlreadyLinked,
  accountNotFound,
  invalidEndpoint,
  credentialStorage,
  authentication,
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
  final Map<String, LinkedXmppPasswordPersistence> _passwordPersistences =
      <String, LinkedXmppPasswordPersistence>{};
  final Map<String, LinkedXmppMamSyncPhase> _archiveDiscoveryPhases =
      <String, LinkedXmppMamSyncPhase>{};
  final Map<String, _LinkedXmppHistorySession> _historySessions =
      <String, _LinkedXmppHistorySession>{};
  final StreamController<Map<String, LinkedXmppAccountStatus>>
  _statusController =
      StreamController<Map<String, LinkedXmppAccountStatus>>.broadcast(
        sync: true,
      );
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
      _replayingStateStream(
        source: _statusController.stream,
        snapshot: () => statuses,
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

  Future<T> _withOmemoManager<T>({
    required String accountJid,
    required Future<T> Function(LegacyOmemoManager manager) operation,
  }) {
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
    final connection = connectionForAccount(normalizedAccountJid);
    final manager = connection?.getManager<LegacyOmemoManager>();
    if (manager == null || !manager.isInitialized) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    return operation(manager);
  }

  Future<T> _withOmemoManagerForChat<T>({
    required Chat chat,
    required Future<T> Function(
      LegacyOmemoManager manager,
      String accountJid,
      String peerJid,
    )
    operation,
  }) {
    final principalJid = _principalJid;
    final accountJid = normalizedBareAddressValue(chat.accountJid);
    final peerJid = normalizedBareAddressValue(chat.peerJid);
    if (principalJid == null ||
        accountJid == null ||
        peerJid == null ||
        chat.accountJid != accountJid ||
        chat.peerJid != peerJid ||
        chat.type != ChatType.chat ||
        !chat.defaultTransport.isXmpp ||
        !chat.isLinkedXmppChat(principalJid)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    return _withOmemoManager<T>(
      accountJid: accountJid,
      operation: (manager) => operation(manager, accountJid, peerJid),
    );
  }

  Future<
    ({
      List<OmemoFingerprint> peerFingerprints,
      List<OmemoFingerprint> ownFingerprints,
      OmemoFingerprint currentFingerprint,
    })
  >
  fingerprintsForChat(Chat chat) => _withOmemoManagerForChat(
    chat: chat,
    operation: (manager, accountJid, peerJid) async {
      final fingerprints = await Future.wait<List<OmemoFingerprint>>(
        <Future<List<OmemoFingerprint>>>[
          legacyOmemoFingerprints(engine: manager.engine, jid: peerJid),
          legacyOmemoFingerprints(engine: manager.engine, jid: accountJid),
        ],
      );
      return (
        peerFingerprints: fingerprints.first,
        ownFingerprints: fingerprints.last,
        currentFingerprint: legacyOmemoCurrentFingerprint(manager.engine),
      );
    },
  );

  Future<void> populateTrustCacheForChat(Chat chat) =>
      _withOmemoManagerForChat<void>(
        chat: chat,
        operation: (manager, _, peerJid) => manager.refreshTrust(peerJid),
      );

  Future<void> setDeviceTrustForChat({
    required Chat chat,
    required OmemoFingerprint fingerprint,
    required omemo.BTBVTrustState trust,
  }) => _withOmemoManagerForChat<void>(
    chat: chat,
    operation: (manager, accountJid, peerJid) {
      final fingerprintJid = normalizedBareAddressValue(fingerprint.jid);
      if (fingerprintJid != accountJid && fingerprintJid != peerJid) {
        throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
      }
      return manager.setTrust(
        address: LegacyOmemoDeviceAddress(
          jid: fingerprintJid!,
          deviceId: fingerprint.deviceID,
        ),
        expectedFingerprint: fingerprint.fingerprint,
        level: legacyOmemoTrustLevelFor(trust),
      );
    },
  );

  Future<void> labelFingerprintForChat({
    required Chat chat,
    required OmemoFingerprint fingerprint,
    String? label,
  }) => _withOmemoManagerForChat<void>(
    chat: chat,
    operation: (manager, accountJid, peerJid) {
      final fingerprintJid = normalizedBareAddressValue(fingerprint.jid);
      if (fingerprintJid != accountJid && fingerprintJid != peerJid) {
        throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
      }
      return manager.engine.setLabel(
        address: LegacyOmemoDeviceAddress(
          jid: fingerprintJid!,
          deviceId: fingerprint.deviceID,
        ),
        expectedFingerprint: fingerprint.fingerprint,
        label: label,
      );
    },
  );

  Future<void> regenerateDeviceForChat(Chat chat) =>
      _withOmemoManagerForChat<void>(
        chat: chat,
        operation: (manager, _, _) => manager.regenerateDevice(),
      );

  Future<void> recreateSessionsForChat(Chat chat) =>
      _withOmemoManagerForChat<void>(
        chat: chat,
        operation: (manager, _, peerJid) async {
          await manager.removeSessions(peerJid);
          await manager.prepareSessions(peerJid);
        },
      );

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
        .map((statuses) => statuses[normalizedAccountJid])
        .distinct();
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

  Future<MamPageResult> loadOlderConversations({
    required String principalJid,
    required String accountJid,
  }) async {
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
    late final _LinkedXmppSession linkedSession;
    await _operations.run(() async {
      _ensureActivePrincipal(normalizedPrincipalJid);
      linkedSession = _archiveSessionFor(normalizedAccountJid);
    });
    final result = await linkedSession.loadOlderConversations(
      pageSize: _archiveDiscoveryPageSize,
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
    final nextCursor = result.firstId?.trim();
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

  Future<void> setForeground(bool foreground) => _operations.run(() async {
    _ensureNotClosed();
    _foreground = foreground;
    if (_lifecycle != _LinkedXmppAccountLifecycle.active) {
      return;
    }
    await _reconcileFromDatabaseLocked();
  });

  Future<void> deactivate() => _operations.run(
    () => _deactivateLocked(
      clearSessionPasswords: true,
      clearCredentialPolicy: true,
    ),
  );

  Future<void> addAccount({
    required String principalJid,
    required String accountJid,
    required String password,
    required bool rememberPassword,
    String? hostOverride,
    int? portOverride,
    LinkedXmppEndpointSecurity? endpointSecurity,
  }) => _operations.run(() async {
    _ensureNotClosed();
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final normalizedAccountJid = _normalizeLinkedAccountJid(accountJid);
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
  });

  Future<void> updateAccount({
    required String principalJid,
    required String accountJid,
    String? password,
    bool? rememberPassword,
    String? hostOverride,
    int? portOverride,
    LinkedXmppEndpointSecurity? endpointSecurity,
  }) => _operations.run(() async {
    _ensureNotClosed();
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

    await database.saveLinkedXmppAccount(
      LinkedXmppAccount(
        principalJid: existing.principalJid,
        accountJid: existing.accountJid,
        enabled: existing.enabled,
        hostOverride: endpoint.host,
        portOverride: endpoint.port,
        endpointSecurity: endpoint.security,
        linkedAt: existing.linkedAt,
      ),
    );
    if (resolvedRememberPassword == null) return;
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
  });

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
      ),
    );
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

  Future<void> close() => _operations.run(() async {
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
        _setStatus(account.accountJid, LinkedXmppAccountStatus.error);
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
        _setStatus(account.accountJid, LinkedXmppAccountStatus.needsPassword);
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
    var terminalStatus = LinkedXmppAccountStatus.error;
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
      if (error.reason == LinkedXmppAccountFailure.authentication) {
        terminalStatus = LinkedXmppAccountStatus.needsPassword;
      }
      _log.warning(
        'Linked XMPP account session failed (${error.reason.name}).',
        error.wrapped,
        stackTrace,
      );
    } finally {
      if (identical(_sessions[account.accountJid], session)) {
        _sessions.remove(account.accountJid);
        _discardHistorySessionsForAccount(account.accountJid);
        _setStatus(account.accountJid, terminalStatus);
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

  void _setStatus(String accountJid, LinkedXmppAccountStatus status) {
    if (_statuses[accountJid] == status) {
      return;
    }
    _statuses[accountJid] = status;
    _emitStatuses();
  }

  void _emitStatuses() {
    if (_lifecycle == _LinkedXmppAccountLifecycle.closed) {
      return;
    }
    _statusController.add(statuses);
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

  Stream<Map<String, T>> _replayingStateStream<T>({
    required Stream<Map<String, T>> source,
    required Map<String, T> Function() snapshot,
  }) {
    late final StreamController<Map<String, T>> controller;
    StreamSubscription<Map<String, T>>? subscription;
    controller = StreamController<Map<String, T>>(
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

  String _normalizePrincipalJid(String value) {
    final jid = parseJid(value);
    if (jid == null || jid.local.isEmpty || !jid.isBare()) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.invalidPrincipalJid,
      );
    }
    return normalizedBareAddressValue(jid.toString())!;
  }

  String _normalizeLinkedAccountJid(String value) {
    final jid = parseJid(value);
    if (jid == null || jid.local.isEmpty || !jid.isBare()) {
      throw const LinkedXmppAccountException(
        LinkedXmppAccountFailure.invalidAccountJid,
      );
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
