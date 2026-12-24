// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/common/authentication_validation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

final class LogoutBarrierStore {
  LogoutBarrierStore(this._storage);

  static const _storageKey = 'authentication.logout_pending.v2';

  final Storage _storage;

  bool deletionConfirmed(String token) =>
      _storage.read('authentication.deleted.$token') == true;

  Future<bool> confirmDeletion(String token) async {
    await _storage.write('authentication.deleted.$token', true);
    return deletionConfirmed(token);
  }

  Future<void> forgetDeletion(String token) =>
      _storage.delete('authentication.deleted.$token');

  bool isPending() => _storage.read(_storageKey) != null;

  Future<bool> writeAndConfirm() async {
    await _storage.write(_storageKey, true);
    return _storage.read(_storageKey) == true;
  }

  Future<bool> clear() async {
    await _storage.delete(_storageKey);
    return _storage.read(_storageKey) == null;
  }
}

final class AuthBootstrap {
  AuthBootstrap({
    required this.credentialStorageAvailable,
    required this.logoutBarrierStore,
    required bool shouldAttemptStoredLogin,
  }) : _shouldAttemptStoredLogin = shouldAttemptStoredLogin;

  final bool credentialStorageAvailable;
  final LogoutBarrierStore logoutBarrierStore;
  final bool _shouldAttemptStoredLogin;
  Future<void>? _startupRestoration;

  bool get canAttemptStoredLogin => _shouldAttemptStoredLogin;

  Future<void> restoreOnStartup(Future<void> Function() restore) {
    if (!_shouldAttemptStoredLogin) return Future<void>.value();
    final pending = _startupRestoration;
    if (pending != null) return pending;
    late final Future<void> restoration;
    restoration = Future<void>.value().then((_) => restore()).whenComplete(() {
      if (identical(_startupRestoration, restoration)) {
        _startupRestoration = null;
      }
    });
    _startupRestoration = restoration;
    return restoration;
  }
}

Future<AuthBootstrap> resolveAuthBootstrap(
  CredentialStore credentialStore, {
  required bool credentialStorageAvailable,
  required LogoutBarrierStore logoutBarrierStore,
}) async {
  AuthBootstrap unavailable() => AuthBootstrap(
    credentialStorageAvailable: false,
    logoutBarrierStore: logoutBarrierStore,
    shouldAttemptStoredLogin: false,
  );

  AuthBootstrap available({required bool shouldAttemptStoredLogin}) =>
      AuthBootstrap(
        credentialStorageAvailable: true,
        logoutBarrierStore: logoutBarrierStore,
        shouldAttemptStoredLogin: shouldAttemptStoredLogin,
      );

  if (!credentialStorageAvailable) {
    return unavailable();
  }

  final legacyPendingLogoutKey = CredentialStore.registerKey(
    'logout_in_progress_v1',
  );
  final legacyPendingLogout = await credentialStore.readResult(
    key: legacyPendingLogoutKey,
  );
  if (legacyPendingLogout is CredentialReadFailure) {
    return unavailable();
  }
  if (legacyPendingLogout is CredentialReadValue) {
    if (!await logoutBarrierStore.writeAndConfirm()) {
      throw StateError('Failed to confirm the durable logout barrier.');
    }
    if (!await credentialStore.delete(key: legacyPendingLogoutKey)) {
      return unavailable();
    }
    final migratedLegacyBarrier = await credentialStore.readResult(
      key: legacyPendingLogoutKey,
    );
    if (migratedLegacyBarrier is! CredentialReadAbsent) {
      return unavailable();
    }
  }
  if (logoutBarrierStore.isPending()) {
    return available(shouldAttemptStoredLogin: false);
  }

  final rememberMeResult = await credentialStore.readResult(
    key: rememberMeChoiceCredentialKey(),
  );
  if (rememberMeResult is CredentialReadFailure) {
    return unavailable();
  }
  final rememberMe =
      rememberMeResult is CredentialReadAbsent ||
      _parseBool(_credentialValue(rememberMeResult)) == true;
  if (!rememberMe) {
    return available(shouldAttemptStoredLogin: false);
  }

  final storedResults = await Future.wait<CredentialReadResult>([
    credentialStore.readResult(key: CredentialStore.registerKey('jid')),
    credentialStore.readResult(key: CredentialStore.registerKey('password')),
    credentialStore.readResult(
      key: CredentialStore.registerKey('password_prehashed_v1'),
    ),
  ]);
  if (storedResults.any((result) => result is CredentialReadFailure)) {
    return unavailable();
  }
  final storedPasswordPreHashed = _parseBool(
    _credentialValue(storedResults[2]),
  );
  final storedJid = _credentialValue(storedResults[0]);
  final storedPassword = _credentialValue(storedResults[1]);
  if (storedJid != null &&
      storedPassword != null &&
      storedPasswordPreHashed == null) {
    if (!await credentialStore.write(
      key: rememberMeChoiceCredentialKey(),
      value: 'false',
    )) {
      return unavailable();
    }
    for (final name in [
      'jid',
      'password',
      'password_prehashed_v1',
      'password_skipped_v1',
      'skipped_password_raw_v1',
    ]) {
      final key = CredentialStore.registerKey(name);
      if (!await credentialStore.delete(key: key) ||
          await credentialStore.readResult(key: key) is! CredentialReadAbsent) {
        return unavailable();
      }
    }
    return available(shouldAttemptStoredLogin: false);
  }
  return available(
    shouldAttemptStoredLogin: storedLoginCredentialsAreUsable(
      jid: storedJid,
      password: storedPassword,
      passwordPreHashed: storedPasswordPreHashed,
    ),
  );
}

String? _credentialValue(CredentialReadResult result) => switch (result) {
  CredentialReadValue(:final value) => value,
  CredentialReadAbsent() => null,
  CredentialReadFailure() => throw StateError(
    'Credential read failure was not handled.',
  ),
};

bool? _parseBool(String? raw) {
  if (raw == null) return null;
  final normalized = raw.toLowerCase().trim();
  if (normalized == 'true') return true;
  if (normalized == 'false') return false;
  return null;
}
