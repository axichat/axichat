// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';

final class LegacyOmemoJsonStore implements LegacyOmemoAccountStore {
  static LegacyOmemoDevices readDevices({
    required String accountJid,
    required String peerJid,
    required String? stateJson,
  }) {
    final account = _normalizedLegacyOmemoBareJid(accountJid);
    final peer = _normalizedLegacyOmemoBareJid(peerJid);
    final state = stateJson == null
        ? _LegacyOmemoStoreState.empty()
        : _LegacyOmemoStoreState.fromJson(stateJson);
    List<LegacyOmemoDevice> devicesFor(String jid) {
      final devices = <LegacyOmemoDevice>[];
      final local = state.localDevice;
      final localFingerprint = local == null
          ? null
          : signal.IdentityKeyPair.fromSerialized(
              local.identityKeyPair,
            ).getPublicKey().getFingerprint();
      for (final trust in state.trusts.values.where(
        (trust) => trust.address.jid == jid,
      )) {
        if (jid == account &&
            local?.deviceId == trust.address.deviceId &&
            trust.fingerprint == localFingerprint) {
          continue;
        }
        devices.add(
          LegacyOmemoDevice(
            address: trust.address,
            active: trust.active,
            trust: trust,
          ),
        );
      }
      for (final id in state.deviceLists[jid]?.deviceIds ?? const <int>{}) {
        if (jid == account && local?.deviceId == id) continue;
        if (devices.any(
          (device) => device.address.deviceId == id && device.active,
        )) {
          continue;
        }
        devices.add(
          LegacyOmemoDevice(
            address: LegacyOmemoDeviceAddress(jid: jid, deviceId: id),
            active: true,
          ),
        );
      }
      if (jid == account && local != null) {
        final address = LegacyOmemoDeviceAddress(
          jid: account,
          deviceId: local.deviceId,
        );
        devices.add(
          LegacyOmemoDevice(
            address: address,
            active: true,
            current: true,
            trust: LegacyOmemoTrust(
              address: address,
              fingerprint: localFingerprint!,
              level: LegacyOmemoTrustLevel.trusted,
              active: true,
            ),
          ),
        );
      }
      devices.sort((a, b) {
        if (a.current != b.current) return a.current ? -1 : 1;
        if (a.active != b.active) return a.active ? -1 : 1;
        return a.address.deviceId.compareTo(b.address.deviceId);
      });
      return devices;
    }

    return LegacyOmemoDevices(
      accountJid: account,
      peerJid: peer,
      ownDevices: devicesFor(account),
      peerDevices: devicesFor(peer),
      peerDeviceList: state.deviceLists[peer],
    );
  }

  LegacyOmemoJsonStore({
    required this.accountJid,
    required Future<String?> Function() loadState,
    required Future<void> Function(String stateJson) saveState,
  }) : _loadState = loadState,
       _saveState = saveState;

  @override
  final String accountJid;
  final Future<String?> Function() _loadState;
  final Future<void> Function(String stateJson) _saveState;

  _LegacyOmemoStoreState? _state;
  int _transactionDepth = 0;
  bool _dirty = false;

  Future<_LegacyOmemoStoreState> _read() async {
    final cached = _state;
    if (cached != null) return cached;
    final encoded = await _loadState();
    final loaded = encoded == null
        ? _LegacyOmemoStoreState.empty()
        : _LegacyOmemoStoreState.fromJson(encoded);
    _state = loaded;
    return loaded;
  }

  Future<void> _persist(_LegacyOmemoStoreState state) async {
    if (_transactionDepth > 0) {
      _dirty = true;
      return;
    }
    var persisted = false;
    try {
      await _saveState(jsonEncode(state.toJson()));
      persisted = true;
    } finally {
      if (!persisted) _state = null;
    }
  }

  @override
  Future<T> transaction<T>(Future<T> Function() operation) async {
    _transactionDepth++;
    var completed = false;
    try {
      final result = await operation();
      completed = true;
      return result;
    } finally {
      _transactionDepth--;
      if (_transactionDepth == 0) {
        if (!completed) {
          _state = null;
          _dirty = false;
        } else if (_dirty) {
          final state = await _read();
          var persisted = false;
          try {
            await _saveState(jsonEncode(state.toJson()));
            persisted = true;
          } finally {
            if (persisted) {
              _dirty = false;
            } else {
              _state = null;
              _dirty = false;
            }
          }
        }
      }
    }
  }

  @override
  Future<void> clear() async {
    final state = _LegacyOmemoStoreState.empty();
    _state = state;
    await _persist(state);
  }

  @override
  Future<LegacyOmemoSnapshotKey?> loadSnapshotKey(String context) async =>
      (await _read()).snapshotKeys[context];

  @override
  Future<void> saveSnapshotKey(
    String context,
    LegacyOmemoSnapshotKey key,
  ) async {
    final state = await _read();
    state.snapshotKeys[context] = key;
    await _persist(state);
  }

  @override
  Future<LegacyOmemoLocalDevice?> loadLocalDevice() async =>
      (await _read()).localDevice;

  @override
  Future<void> saveLocalDevice(LegacyOmemoLocalDevice device) async {
    final state = await _read();
    state.localDevice = device;
    await _persist(state);
  }

  @override
  Future<Uint8List?> loadPreKey(int preKeyId) async {
    final value = (await _read()).preKeys[preKeyId];
    return value == null ? null : _copyLegacyOmemoBytes(value);
  }

  @override
  Future<Set<int>> loadPreKeyIds() async =>
      Set<int>.of((await _read()).preKeys.keys);

  @override
  Future<void> savePreKey(int preKeyId, Uint8List serializedRecord) async {
    final state = await _read();
    state.preKeys[preKeyId] = _copyLegacyOmemoBytes(serializedRecord);
    await _persist(state);
  }

  @override
  Future<void> removePreKey(int preKeyId) async {
    final state = await _read();
    if (state.preKeys.remove(preKeyId) != null) await _persist(state);
  }

  @override
  Future<Uint8List?> loadSignedPreKey(int signedPreKeyId) async {
    final value = (await _read()).signedPreKeys[signedPreKeyId];
    return value == null ? null : _copyLegacyOmemoBytes(value);
  }

  @override
  Future<Set<int>> loadSignedPreKeyIds() async =>
      Set<int>.of((await _read()).signedPreKeys.keys);

  @override
  Future<void> saveSignedPreKey(
    int signedPreKeyId,
    Uint8List serializedRecord,
  ) async {
    final state = await _read();
    state.signedPreKeys[signedPreKeyId] = _copyLegacyOmemoBytes(
      serializedRecord,
    );
    await _persist(state);
  }

  @override
  Future<void> removeSignedPreKey(int signedPreKeyId) async {
    final state = await _read();
    if (state.signedPreKeys.remove(signedPreKeyId) != null) {
      await _persist(state);
    }
  }

  @override
  Future<Uint8List?> loadSession(LegacyOmemoDeviceAddress address) async {
    final value = (await _read()).sessions[address];
    return value == null ? null : _copyLegacyOmemoBytes(value);
  }

  @override
  Future<Set<int>> loadSessionDeviceIds(String bareJid) async {
    final normalizedJid = _normalizedLegacyOmemoBareJid(bareJid);
    return (await _read()).sessions.keys
        .where((address) => address.jid == normalizedJid)
        .map((address) => address.deviceId)
        .toSet();
  }

  @override
  Future<void> saveSession(
    LegacyOmemoDeviceAddress address,
    Uint8List serializedRecord,
  ) async {
    final state = await _read();
    state.sessions[address] = _copyLegacyOmemoBytes(serializedRecord);
    await _persist(state);
  }

  @override
  Future<void> removeSession(LegacyOmemoDeviceAddress address) async {
    final state = await _read();
    if (state.sessions.remove(address) != null) await _persist(state);
  }

  @override
  Future<void> removeSessions(String bareJid) async {
    final normalizedJid = _normalizedLegacyOmemoBareJid(bareJid);
    final state = await _read();
    final addresses = state.sessions.keys
        .where((address) => address.jid == normalizedJid)
        .toList(growable: false);
    if (addresses.isEmpty) return;
    for (final address in addresses) {
      state.sessions.remove(address);
    }
    await _persist(state);
  }

  @override
  Future<Uint8List?> loadRemoteIdentity(
    LegacyOmemoDeviceAddress address,
  ) async {
    final value = (await _read()).identities[address];
    return value == null ? null : _copyLegacyOmemoBytes(value);
  }

  @override
  Future<void> saveRemoteIdentity(
    LegacyOmemoDeviceAddress address,
    Uint8List serializedIdentity,
  ) async {
    final state = await _read();
    state.identities[address] = _copyLegacyOmemoBytes(serializedIdentity);
    await _persist(state);
  }

  @override
  Future<LegacyOmemoTrust?> loadTrust({
    required LegacyOmemoDeviceAddress address,
    required String fingerprint,
  }) async =>
      (await _read()).trusts[_LegacyOmemoTrustKey(
        address: address,
        fingerprint: fingerprint,
      )];

  @override
  Future<List<LegacyOmemoTrust>> loadTrusts(String bareJid) async {
    final normalizedJid = _normalizedLegacyOmemoBareJid(bareJid);
    return (await _read()).trusts.values
        .where((trust) => trust.address.jid == normalizedJid)
        .toList(growable: false);
  }

  @override
  Future<void> saveTrust(LegacyOmemoTrust trust) async {
    final state = await _read();
    state.trusts[_LegacyOmemoTrustKey(
          address: trust.address,
          fingerprint: trust.fingerprint,
        )] =
        trust;
    await _persist(state);
  }

  @override
  Future<LegacyOmemoDeviceList?> loadDeviceList(String bareJid) async =>
      (await _read()).deviceLists[_normalizedLegacyOmemoBareJid(bareJid)];

  @override
  Future<void> saveDeviceList(
    String bareJid,
    LegacyOmemoDeviceList deviceList,
  ) async {
    final state = await _read();
    state.deviceLists[_normalizedLegacyOmemoBareJid(bareJid)] = deviceList;
    await _persist(state);
  }

  @override
  Future<Set<int>> loadPendingDeviceRemovalIds() async =>
      Set<int>.of((await _read()).pendingDeviceRemovalIds);

  @override
  Future<void> savePendingDeviceRemovalIds(Set<int> deviceIds) async {
    final state = await _read();
    state.pendingDeviceRemovalIds
      ..clear()
      ..addAll(deviceIds);
    await _persist(state);
  }
}

final class _LegacyOmemoTrustKey {
  const _LegacyOmemoTrustKey({
    required this.address,
    required this.fingerprint,
  });

  final LegacyOmemoDeviceAddress address;
  final String fingerprint;

  @override
  bool operator ==(Object other) =>
      other is _LegacyOmemoTrustKey &&
      other.address == address &&
      other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(address, fingerprint);
}

final class _LegacyOmemoStoreState {
  _LegacyOmemoStoreState({
    required this.localDevice,
    required this.preKeys,
    required this.signedPreKeys,
    required this.sessions,
    required this.identities,
    required this.trusts,
    required this.deviceLists,
    required this.pendingDeviceRemovalIds,
    required this.snapshotKeys,
  });

  static const int version = 1;

  factory _LegacyOmemoStoreState.empty() => _LegacyOmemoStoreState(
    localDevice: null,
    preKeys: <int, Uint8List>{},
    signedPreKeys: <int, Uint8List>{},
    sessions: <LegacyOmemoDeviceAddress, Uint8List>{},
    identities: <LegacyOmemoDeviceAddress, Uint8List>{},
    trusts: <_LegacyOmemoTrustKey, LegacyOmemoTrust>{},
    deviceLists: <String, LegacyOmemoDeviceList>{},
    pendingDeviceRemovalIds: <int>{},
    snapshotKeys: <String, LegacyOmemoSnapshotKey>{},
  );

  factory _LegacyOmemoStoreState.fromJson(String encoded) {
    final json = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    final encodedVersion = json['version'];
    if (encodedVersion != null && encodedVersion != version) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final local = json['localDevice'] as Map?;
    final state = _LegacyOmemoStoreState.empty();
    if (local != null) {
      final value = local.cast<String, dynamic>();
      state.localDevice = LegacyOmemoLocalDevice(
        deviceId: value['deviceId'] as int,
        registrationId: value['registrationId'] as int,
        identityKeyPair: base64Decode(value['identityKeyPair'] as String),
        publicationClaimed: value['publicationClaimed'] as bool? ?? false,
      );
    }
    _decodeByteMap(json['preKeys'], state.preKeys);
    _decodeByteMap(json['signedPreKeys'], state.signedPreKeys);
    final snapshotKeys = json['snapshotKeys'] as Map?;
    if (snapshotKeys != null) {
      for (final entry in snapshotKeys.entries) {
        final value = entry.value as Map;
        state.snapshotKeys[entry.key as String] = LegacyOmemoSnapshotKey(
          digest: value['digest'] as String,
          fingerprint: value['fingerprint'] as String,
          envelope: _decodeSnapshotEnvelope(value['envelope'] as Map),
          deviceFingerprints: (value['deviceFingerprints'] as Map).map(
            (id, fingerprint) =>
                MapEntry(int.parse(id as String), fingerprint as String),
          ),
          keyMaterial: base64Decode(value['keyMaterial'] as String),
        );
      }
    }
    for (final value in (json['sessions'] as List? ?? const <Object>[])) {
      final entry = (value as Map).cast<String, dynamic>();
      state.sessions[_decodeAddress(entry)] = base64Decode(
        entry['record'] as String,
      );
    }
    for (final value in (json['identities'] as List? ?? const <Object>[])) {
      final entry = (value as Map).cast<String, dynamic>();
      state.identities[_decodeAddress(entry)] = base64Decode(
        entry['identity'] as String,
      );
    }
    for (final value in (json['trusts'] as List? ?? const <Object>[])) {
      final entry = (value as Map).cast<String, dynamic>();
      final address = _decodeAddress(entry);
      final fingerprint = entry['fingerprint'] as String;
      final trust = LegacyOmemoTrust(
        address: address,
        fingerprint: fingerprint,
        level: LegacyOmemoTrustLevel.values.byName(entry['level'] as String),
        active: entry['active'] as bool,
        label: entry['label'] as String?,
      );
      state.trusts[_LegacyOmemoTrustKey(
            address: address,
            fingerprint: fingerprint,
          )] =
          trust;
    }
    final deviceLists =
        (json['deviceLists'] as Map? ?? const <String, Object>{})
            .cast<String, dynamic>();
    for (final entry in deviceLists.entries) {
      state.deviceLists[entry.key] = LegacyOmemoDeviceList(
        (entry.value as List).cast<int>(),
      );
    }
    state.pendingDeviceRemovalIds.addAll(
      (json['pendingDeviceRemovalIds'] as List? ?? const <Object>[])
          .cast<int>(),
    );
    return state;
  }

  LegacyOmemoLocalDevice? localDevice;
  final Map<int, Uint8List> preKeys;
  final Map<int, Uint8List> signedPreKeys;
  final Map<LegacyOmemoDeviceAddress, Uint8List> sessions;
  final Map<LegacyOmemoDeviceAddress, Uint8List> identities;
  final Map<_LegacyOmemoTrustKey, LegacyOmemoTrust> trusts;
  final Map<String, LegacyOmemoDeviceList> deviceLists;
  final Set<int> pendingDeviceRemovalIds;
  final Map<String, LegacyOmemoSnapshotKey> snapshotKeys;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': version,
    'localDevice': localDevice == null
        ? null
        : <String, dynamic>{
            'deviceId': localDevice!.deviceId,
            'registrationId': localDevice!.registrationId,
            'identityKeyPair': base64Encode(localDevice!.identityKeyPair),
            'publicationClaimed': localDevice!.publicationClaimed,
          },
    'preKeys': _encodeByteMap(preKeys),
    'signedPreKeys': _encodeByteMap(signedPreKeys),
    'sessions': sessions.entries
        .map(
          (entry) => <String, dynamic>{
            ..._encodeAddress(entry.key),
            'record': base64Encode(entry.value),
          },
        )
        .toList(growable: false),
    'identities': identities.entries
        .map(
          (entry) => <String, dynamic>{
            ..._encodeAddress(entry.key),
            'identity': base64Encode(entry.value),
          },
        )
        .toList(growable: false),
    'trusts': trusts.values
        .map(
          (trust) => <String, dynamic>{
            ..._encodeAddress(trust.address),
            'fingerprint': trust.fingerprint,
            'level': trust.level.name,
            'active': trust.active,
            if (trust.label != null) 'label': trust.label,
          },
        )
        .toList(growable: false),
    'deviceLists': deviceLists.map(
      (jid, list) => MapEntry(jid, list.sortedDeviceIds),
    ),
    'pendingDeviceRemovalIds': pendingDeviceRemovalIds.toList()..sort(),
    'snapshotKeys': snapshotKeys.map(
      (context, key) => MapEntry(context, <String, Object>{
        'digest': key.digest,
        'fingerprint': key.fingerprint,
        'envelope': _encodeSnapshotEnvelope(key.envelope),
        'keyMaterial': base64Encode(key.keyMaterial),
        'deviceFingerprints': key.deviceFingerprints.map(
          (id, fingerprint) => MapEntry(id.toString(), fingerprint),
        ),
      }),
    ),
  };

  static Map<String, Object> _encodeSnapshotEnvelope(
    LegacyOmemoEnvelope envelope,
  ) => {
    'sender': envelope.senderDeviceId,
    'iv': base64Encode(envelope._iv),
    'payload': base64Encode(envelope._payload!),
    'keys': envelope.keys
        .map(
          (key) => <String, Object>{
            'recipient': key.recipientDeviceId,
            'data': base64Encode(key._data),
            'preKey': key.preKey,
          },
        )
        .toList(),
  };

  static LegacyOmemoEnvelope _decodeSnapshotEnvelope(Map value) =>
      LegacyOmemoEnvelope(
        senderDeviceId: value['sender'] as int,
        iv: base64Decode(value['iv'] as String),
        payload: base64Decode(value['payload'] as String),
        keys: (value['keys'] as List).map((encoded) {
          final key = encoded as Map;
          return LegacyOmemoEncryptedKey(
            recipientDeviceId: key['recipient'] as int,
            data: base64Decode(key['data'] as String),
            preKey: key['preKey'] as bool,
          );
        }).toList(),
      );

  static void _decodeByteMap(Object? encoded, Map<int, Uint8List> output) {
    final values = (encoded as Map? ?? const <String, Object>{})
        .cast<String, dynamic>();
    for (final entry in values.entries) {
      output[int.parse(entry.key)] = base64Decode(entry.value as String);
    }
  }

  static Map<String, String> _encodeByteMap(Map<int, Uint8List> values) =>
      values.map(
        (identifier, bytes) => MapEntry('$identifier', base64Encode(bytes)),
      );

  static LegacyOmemoDeviceAddress _decodeAddress(Map<String, dynamic> json) =>
      LegacyOmemoDeviceAddress(
        jid: json['jid'] as String,
        deviceId: json['deviceId'] as int,
      );

  static Map<String, dynamic> _encodeAddress(
    LegacyOmemoDeviceAddress address,
  ) => <String, dynamic>{'jid': address.jid, 'deviceId': address.deviceId};
}
