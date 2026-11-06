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
  static const welcomeRevision = 2;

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
    return switch (await _credentials.readResult(
      key: _key(principalJid, 'saved_login_welcome_revision_v1'),
    )) {
      CredentialReadAbsent() => false,
      CredentialReadValue(:final value) when int.tryParse(value) != null =>
        int.parse(value) >= welcomeRevision,
      CredentialReadFailure() || CredentialReadValue() => null,
    };
  }

  Future<bool> completeWelcome(String principalJid) => _writeAndConfirm(
    _key(principalJid, 'saved_login_welcome_revision_v1'),
    welcomeRevision.toString(),
  );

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
