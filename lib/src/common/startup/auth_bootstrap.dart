// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/storage/credential_store.dart';

enum AuthBootstrapAction { recoverPendingLogout, attemptStoredLogin }

final class AuthBootstrap {
  AuthBootstrap({required AuthBootstrapAction? pendingAction})
    : _pendingAction = pendingAction;

  AuthBootstrapAction? _pendingAction;

  AuthBootstrapAction? takePendingAction() {
    final action = _pendingAction;
    _pendingAction = null;
    return action;
  }
}

Future<AuthBootstrap> resolveAuthBootstrap(
  CredentialStore credentialStore,
) async {
  final RegisteredCredentialKey rememberMeChoiceKey =
      CredentialStore.registerKey('remember_me_choice');
  final Future<String?> rememberMeFuture = credentialStore.read(
    key: rememberMeChoiceKey,
  );
  final RegisteredCredentialKey pendingLogoutKey = CredentialStore.registerKey(
    'logout_in_progress_v1',
  );
  final Future<String?> pendingLogoutFuture = credentialStore.read(
    key: pendingLogoutKey,
  );
  final String? rememberMeRaw = await rememberMeFuture;
  final bool hasPendingLogout = await pendingLogoutFuture != null;
  if (hasPendingLogout) {
    return AuthBootstrap(
      pendingAction: AuthBootstrapAction.recoverPendingLogout,
    );
  }
  final bool rememberMe = _parseBoolOrNull(rememberMeRaw) ?? true;
  if (!rememberMe) return AuthBootstrap(pendingAction: null);

  final RegisteredCredentialKey jidKey = CredentialStore.registerKey('jid');
  final RegisteredCredentialKey passwordKey = CredentialStore.registerKey(
    'password',
  );
  final RegisteredCredentialKey passwordPreHashedKey =
      CredentialStore.registerKey('password_prehashed_v1');

  final Future<String?> storedJidFuture = credentialStore.read(key: jidKey);
  final Future<String?> storedPasswordFuture = credentialStore.read(
    key: passwordKey,
  );
  final Future<String?> storedPasswordPreHashedFuture = credentialStore.read(
    key: passwordPreHashedKey,
  );

  final String? storedJid = await storedJidFuture;
  final String? storedPassword = await storedPasswordFuture;
  final String? storedPasswordPreHashedRaw =
      await storedPasswordPreHashedFuture;
  final bool? storedPasswordPreHashed = _parseBoolOrNull(
    storedPasswordPreHashedRaw,
  );

  return AuthBootstrap(
    pendingAction:
        storedJid != null &&
            storedPassword != null &&
            storedPasswordPreHashed != null
        ? AuthBootstrapAction.attemptStoredLogin
        : null,
  );
}

bool? _parseBoolOrNull(String? raw) {
  if (raw == null) return null;
  final normalized = raw.toLowerCase().trim();
  if (normalized == 'true') return true;
  if (normalized == 'false') return false;
  return null;
}
