// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:freezed_annotation/freezed_annotation.dart'
    show DeepCollectionEquality;

final class SettingsSyncState {
  const SettingsSyncState({required this.current, required this.pendingPatch});

  final Map<String, dynamic> current;
  final Map<String, dynamic> pendingPatch;

  bool get hasPendingPatch => pendingPatch.isNotEmpty;

  bool confirmsPatch(Map<String, dynamic> patch) => patch.entries.every(
    (entry) =>
        current.containsKey(entry.key) &&
        !pendingPatch.containsKey(entry.key) &&
        const DeepCollectionEquality().equals(current[entry.key], entry.value),
  );

  SettingsSyncState applyLocalPatch(Map<String, dynamic> patch) {
    if (patch.isEmpty) {
      return this;
    }
    return SettingsSyncState(
      current: Map<String, dynamic>.unmodifiable(<String, dynamic>{
        ...current,
        ...patch,
      }),
      pendingPatch: Map<String, dynamic>.unmodifiable(<String, dynamic>{
        ...pendingPatch,
        ...patch,
      }),
    );
  }

  SettingsSyncState reconcile(Map<String, dynamic> server) => SettingsSyncState(
    current: Map<String, dynamic>.unmodifiable(<String, dynamic>{
      ...server,
      ...pendingPatch,
    }),
    pendingPatch: pendingPatch,
  );

  SettingsSyncState acknowledge(Map<String, dynamic> sentCurrent) {
    const equality = DeepCollectionEquality();
    final remaining = Map<String, dynamic>.from(pendingPatch);
    for (final key in pendingPatch.keys) {
      if (sentCurrent.containsKey(key) &&
          current.containsKey(key) &&
          equality.equals(pendingPatch[key], sentCurrent[key]) &&
          equality.equals(current[key], sentCurrent[key])) {
        remaining.remove(key);
      }
    }
    return SettingsSyncState(
      current: current,
      pendingPatch: Map<String, dynamic>.unmodifiable(remaining),
    );
  }

  static Map<String, dynamic> pendingPatchFromLegacy({
    required Map<String, dynamic> current,
    required Map<String, dynamic>? confirmed,
  }) {
    const equality = DeepCollectionEquality();
    if (confirmed == null) {
      return const <String, dynamic>{};
    }
    return Map<String, dynamic>.unmodifiable(<String, dynamic>{
      for (final entry in current.entries)
        if (!equality.equals(entry.value, confirmed[entry.key]))
          entry.key: entry.value,
    });
  }
}

final class ChatSettingsSyncState {
  const ChatSettingsSyncState({
    required this.itemId,
    required this.accountJid,
    required this.addressKey,
    required this.settings,
  });

  final String itemId;
  final String? accountJid;
  final String addressKey;
  final SettingsSyncState settings;

  factory ChatSettingsSyncState.fromJson(Map<String, dynamic> json) {
    final rawItemId = json['item_id'];
    final rawAccountJid = json['account_jid'];
    final rawAddressKey = json['address_key'];
    final rawCurrent = json['current'];
    final rawPendingPatch = json['pending_patch'];
    if (rawItemId is! String ||
        (rawAccountJid != null && rawAccountJid is! String) ||
        rawAddressKey is! String ||
        rawCurrent is! Map ||
        rawPendingPatch is! Map) {
      throw const FormatException('Invalid stored chat settings state.');
    }
    final identity = ChatSettingsSyncIdentity(
      accountJid: rawAccountJid as String?,
      addressKey: rawAddressKey,
    );
    if (rawItemId.trim() != identity.itemId) {
      throw const FormatException('Stored chat settings identity changed.');
    }
    return ChatSettingsSyncState(
      itemId: identity.itemId,
      accountJid: identity.accountJid,
      addressKey: identity.addressKey,
      settings: SettingsSyncState(
        current: _settingsMapFromObject(rawCurrent),
        pendingPatch: _settingsMapFromObject(rawPendingPatch),
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'item_id': itemId,
    'account_jid': accountJid,
    'address_key': addressKey,
    'current': settings.current,
    'pending_patch': settings.pendingPatch,
  };
}

final class ChatSettingsSyncIdentity {
  ChatSettingsSyncIdentity({
    required String? accountJid,
    required String addressKey,
  }) : accountJid = _normalizedAccountJid(accountJid),
       addressKey = _requiredAddressKey(addressKey);

  final String? accountJid;
  final String addressKey;

  String get itemId {
    final identity = switch (accountJid) {
      final accountJid? => '$accountJid\u0000$addressKey',
      null => addressKey,
    };
    return 'chat-settings:${crypto.sha256.convert(utf8.encode(identity))}';
  }

  static String? _normalizedAccountJid(String? accountJid) {
    if (accountJid == null) {
      return null;
    }
    final normalized = normalizedBareAddressValue(accountJid);
    if (normalized == null) {
      throw const FormatException('Invalid chat settings account JID.');
    }
    return normalized;
  }

  static String _requiredAddressKey(String addressKey) {
    final normalized = normalizedAddressKey(addressKey);
    if (normalized == null) {
      throw const FormatException('Invalid chat settings address.');
    }
    return normalized;
  }
}

Map<String, dynamic> decodeSettingsSyncJson(String encoded) {
  final decoded = jsonDecode(encoded);
  if (decoded is! Map) {
    throw const FormatException('Expected a settings object.');
  }
  return _settingsMapFromObject(decoded);
}

Map<String, dynamic> _settingsMapFromObject(Map<dynamic, dynamic> value) =>
    Map<String, dynamic>.unmodifiable(<String, dynamic>{
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    });
