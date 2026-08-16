// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:logging/logging.dart';
import 'package:moxlib/moxlib.dart' as moxlib;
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
  archiveError,
  mamUnsupported,
  carbonsUnsupported,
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
  carbonsUnsupported,
  archive,
}

final class LinkedXmppAccountException implements Exception {
  const LinkedXmppAccountException(this.reason, [this.wrapped]);

  final LinkedXmppAccountFailure reason;
  final Object? wrapped;
}

enum _LinkedXmppInboxLifecycle { inactive, active, closed }

final class _LinkedXmppOperationQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() operation) {
    final previous = _tail;
    final completion = Completer<void>();
    _tail = completion.future;
    return () async {
      try {
        await previous;
        return await operation();
      } finally {
        completion.complete();
      }
    }();
  }
}

final class LinkedXmppInboxService {
  LinkedXmppInboxService({
    required XmppService principalService,
    required CredentialStore credentialStore,
    required FutureOr<XmppConnection> Function() buildConnection,
    FutureOr<List<mox.XmppManagerBase>> Function(
      String principalJid,
      String accountJid,
    )?
    buildInboundEncryptionManagers,
  }) : _principalService = principalService,
       _credentialStore = credentialStore,
       _buildConnection = buildConnection,
       _buildInboundEncryptionManagers = buildInboundEncryptionManagers;

  final XmppService _principalService;
  final CredentialStore _credentialStore;
  final FutureOr<XmppConnection> Function() _buildConnection;
  final FutureOr<List<mox.XmppManagerBase>> Function(
    String principalJid,
    String accountJid,
  )?
  _buildInboundEncryptionManagers;
  final Logger _log = Logger('LinkedXmppInboxService');
  final _LinkedXmppOperationQueue _operations = _LinkedXmppOperationQueue();
  final Map<String, _LinkedXmppSession> _sessions =
      <String, _LinkedXmppSession>{};
  final Map<String, Future<void>> _sessionStarts = <String, Future<void>>{};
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

  _LinkedXmppInboxLifecycle _lifecycle = _LinkedXmppInboxLifecycle.inactive;
  String? _principalJid;
  String? _credentialPolicyPrincipalJid;
  bool? _persistCredentials;
  bool _foreground = false;
  StreamIterator<List<LinkedXmppAccount>>? _accountIterator;

  Map<String, LinkedXmppAccountStatus> get statuses =>
      Map<String, LinkedXmppAccountStatus>.unmodifiable(_statuses);

  Stream<Map<String, LinkedXmppAccountStatus>> get statusStream =>
      _statusController.stream;

  Map<String, LinkedXmppPasswordPersistence> get passwordPersistences =>
      Map<String, LinkedXmppPasswordPersistence>.unmodifiable(
        _passwordPersistences,
      );

  Stream<Map<String, LinkedXmppPasswordPersistence>>
  get passwordPersistenceStream => _passwordPersistenceController.stream;

  bool get canPersistPasswords => _persistCredentials == true;

  Stream<List<LinkedXmppAccount>> watchAccounts(String principalJid) async* {
    final normalizedPrincipalJid = _normalizePrincipalJid(principalJid);
    final database = await _principalService.database;
    yield* database.watchLinkedXmppAccounts(
      principalJid: normalizedPrincipalJid,
    );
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
    _lifecycle = _LinkedXmppInboxLifecycle.active;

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
    if (_lifecycle != _LinkedXmppInboxLifecycle.active) {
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
      linkedAccountJid: normalizedAccountJid,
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
            linkedAccountJid: normalizedAccountJid,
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
                    linkedAccountJid: account.accountJid,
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
    if (_lifecycle == _LinkedXmppInboxLifecycle.closed) {
      return;
    }
    await _deactivateLocked(
      clearSessionPasswords: true,
      clearCredentialPolicy: true,
    );
    _lifecycle = _LinkedXmppInboxLifecycle.closed;
    await _statusController.close();
    await _passwordPersistenceController.close();
  });

  Future<void> _pumpAccountChanges(
    StreamIterator<List<LinkedXmppAccount>> iterator,
  ) async {
    while (await iterator.moveNext()) {
      await _operations.run(() async {
        if (_lifecycle != _LinkedXmppInboxLifecycle.active ||
            !identical(_accountIterator, iterator)) {
          return;
        }
        await _reconcileFromDatabaseLocked();
      });
    }
  }

  Future<void> _reconcileFromDatabaseLocked() async {
    final principalJid = _principalJid;
    if (_lifecycle != _LinkedXmppInboxLifecycle.active ||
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
    if (_lifecycle != _LinkedXmppInboxLifecycle.active ||
        principalJid == null) {
      return;
    }
    await _primeCredentialStatesLocked(
      principalJid: principalJid,
      accounts: accounts,
    );
    final byJid = <String, LinkedXmppAccount>{
      for (final account in accounts) account.accountJid: account,
    };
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
        database: await _principalService.database,
        onStatus: (status) {
          if (identical(_sessions[account.accountJid], session)) {
            _setStatus(account.accountJid, status);
          }
        },
      );
      _sessions[account.accountJid] = session;
      _sessionStarts[account.accountJid] = _startSession(account, session);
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
    final session = _sessions.remove(accountJid);
    final start = _sessionStarts.remove(accountJid);
    try {
      if (session != null) {
        await session.close();
      }
    } finally {
      if (start != null) {
        await start;
      }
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
      } else if (error.reason == LinkedXmppAccountFailure.mamUnsupported) {
        terminalStatus = LinkedXmppAccountStatus.mamUnsupported;
      } else if (error.reason == LinkedXmppAccountFailure.carbonsUnsupported) {
        terminalStatus = LinkedXmppAccountStatus.carbonsUnsupported;
      }
      _log.warning(
        'Linked XMPP account session failed (${error.reason.name}).',
        error.wrapped,
        stackTrace,
      );
    } finally {
      if (identical(_sessions[account.accountJid], session)) {
        _sessions.remove(account.accountJid);
        _setStatus(account.accountJid, terminalStatus);
        _sessionStarts.remove(account.accountJid);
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
    buildInboundEncryptionManagers: _buildInboundEncryptionManagers,
    onStatus: onStatus,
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
    _lifecycle = _LinkedXmppInboxLifecycle.inactive;
    final iterator = _accountIterator;
    _accountIterator = null;
    final activeAccountJids = <String>{
      ..._sessions.keys,
      ..._sessionStarts.keys,
    };
    try {
      await Future.wait<void>(<Future<void>>[
        if (iterator != null) iterator.cancel(),
        ...activeAccountJids.map(_stopSessionLocked),
      ]);
    } finally {
      _sessions.clear();
      _sessionStarts.clear();
      _rejectedAuthenticationConfigurations.clear();
      _statuses.clear();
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
      linkedAccountJid: accountJid,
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
      linkedAccountJid: accountJid,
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
    if (_lifecycle == _LinkedXmppInboxLifecycle.closed) {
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
    if (_lifecycle == _LinkedXmppInboxLifecycle.closed) return;
    _passwordPersistenceController.add(passwordPersistences);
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
    if (_lifecycle == _LinkedXmppInboxLifecycle.closed) {
      throw StateError('LinkedXmppInboxService is closed.');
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
