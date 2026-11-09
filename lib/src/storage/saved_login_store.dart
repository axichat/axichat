// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:crypto/crypto.dart' as crypto;

enum SavedLoginAccess { online, offline, unavailable }

final class SavedLoginStore {
  const SavedLoginStore(this._credentials);

  final CredentialStore _credentials;

  RegisteredCredentialKey _key(String principalJid, String name) {
    final address = validatedAccountAddress(principalJid);
    if (address == null || address != principalJid) {
      throw const FormatException('Invalid principal account.');
    }
    final normalized = normalizedBareAddressValue(address);
    if (normalized == null) {
      throw const FormatException('Invalid principal account.');
    }
    final scope = crypto.sha256.convert(utf8.encode(normalized));
    return CredentialStore.registerKey('${name}_$scope');
  }

  Future<SavedLoginAccess> readAccess(String principalJid) async {
    return switch (await _credentials.readResult(
      key: _key(principalJid, 'saved_login_offline_v1'),
    )) {
      CredentialReadAbsent() => SavedLoginAccess.online,
      CredentialReadValue(value: 'true') => SavedLoginAccess.offline,
      CredentialReadValue(value: 'false') => SavedLoginAccess.online,
      CredentialReadFailure() ||
      CredentialReadValue() => SavedLoginAccess.unavailable,
    };
  }

  Future<bool> writeAccess(String principalJid, bool allowOffline) async {
    final key = _key(principalJid, 'saved_login_offline_v1');
    return _writeAndConfirm(key, allowOffline.toString());
  }

  Future<bool?> welcomeShown(String principalJid) async {
    final completed = await _credentials.readResult(
      key: _key(principalJid, 'saved_login_welcome_complete_v1'),
    );
    switch (completed) {
      case CredentialReadValue(value: 'true'):
        return true;
      case CredentialReadValue(value: 'false'):
        return false;
      case CredentialReadFailure() || CredentialReadValue():
        return null;
      case CredentialReadAbsent():
        break;
    }
    final legacy = await _credentials.readResult(
      key: CredentialStore.registerKey('account_welcome_shown_by_address_v1'),
    );
    switch (legacy) {
      case CredentialReadFailure():
        return null;
      case CredentialReadValue(:final value):
        try {
          final decoded = jsonDecode(value);
          if (decoded is! Map<String, dynamic>) return null;
          final address = normalizedBareAddressValue(principalJid);
          if (address == null) {
            throw const FormatException('Invalid principal account.');
          }
          if (decoded[address] == true) return true;
        } on FormatException {
          return null;
        }
      case CredentialReadAbsent():
        break;
    }
    return switch (await _credentials.readResult(
      key: _key(principalJid, 'saved_login_welcome_revision_v1'),
    )) {
      CredentialReadAbsent() => false,
      CredentialReadValue(value: '2') => true,
      CredentialReadFailure() || CredentialReadValue() => null,
    };
  }

  Future<bool> completeWelcome(String principalJid) => _writeAndConfirm(
    _key(principalJid, 'saved_login_welcome_complete_v1'),
    true.toString(),
  );

  Future<bool> clearPrincipal(String principalJid) async {
    var cleared = true;
    for (final name in [
      'saved_login_offline_v1',
      'saved_login_welcome_complete_v1',
      'saved_login_welcome_revision_v1',
    ]) {
      final key = _key(principalJid, name);
      if (!await _credentials.delete(key: key)) cleared = false;
      if (await _credentials.readResult(key: key) is! CredentialReadAbsent) {
        cleared = false;
      }
    }
    final legacyKey = CredentialStore.registerKey(
      'account_welcome_shown_by_address_v1',
    );
    switch (await _credentials.readResult(key: legacyKey)) {
      case CredentialReadAbsent():
        return cleared;
      case CredentialReadFailure():
        return false;
      case CredentialReadValue(:final value):
        try {
          final decoded = jsonDecode(value);
          if (decoded is! Map<String, dynamic>) return false;
          final principal = normalizedBareAddressValue(principalJid);
          if (principal == null) {
            throw const FormatException('Invalid principal account.');
          }
          if (decoded.containsKey(principal)) {
            decoded.remove(principal);
            if (!await _writeAndConfirm(legacyKey, jsonEncode(decoded))) {
              cleared = false;
            }
          }
        } on FormatException {
          return false;
        }
    }
    return cleared;
  }

  Future<bool> _writeAndConfirm(
    RegisteredCredentialKey key,
    String value,
  ) async {
    if (!await _credentials.write(key: key, value: value)) return false;
    return switch (await _credentials.readResult(key: key)) {
      CredentialReadValue(value: final stored) => stored == value,
      CredentialReadAbsent() || CredentialReadFailure() => false,
    };
  }
}
