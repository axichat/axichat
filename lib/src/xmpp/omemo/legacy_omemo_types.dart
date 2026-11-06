// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';

Uint8List _copyLegacyOmemoBytes(Iterable<int> bytes) =>
    Uint8List.fromList(bytes.toList(growable: false));

enum LegacyOmemoTrustLevel {
  undecided,
  trusted,
  verified,
  untrusted,
  compromised;

  bool get permitsEncryption => this == trusted || this == verified;

  bool get isVerified => this == verified;
}

enum LegacyOmemoFailure {
  invalidAccount,
  pepUnavailable,
  cancelled,
  malformedEnvelope,
  invalidBundle,
  notEncryptedForDevice,
  missingSession,
  noUsableRecipients,
  untrustedDevice,
  staleFingerprint,
  compromisedDevice,
  decryptionFailed,
  recipientKeyUnavailable,
  snapshotKeyUnavailable,
  sessionRepairRequired,
  duplicateMessage,
  tooManyDevices,
  preparationTimedOut,
}

final class LegacyOmemoException implements Exception {
  const LegacyOmemoException(this.failure, {this.address, this.cause});

  final LegacyOmemoFailure failure;
  final LegacyOmemoDeviceAddress? address;
  final Object? cause;

  @override
  String toString() {
    final target = address == null ? '' : ' for $address';
    final detail = cause == null ? '' : ': $cause';
    return 'LegacyOmemoException(${failure.name})$target$detail';
  }
}

final class LegacyOmemoDeviceAddress {
  factory LegacyOmemoDeviceAddress({
    required String jid,
    required int deviceId,
  }) {
    final bareJid = validatedBareAddress(jid);
    final normalizedJid = normalizedAddressKey(bareJid);
    if (normalizedJid == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    if (!isValidDeviceId(deviceId)) {
      throw RangeError.range(deviceId, 1, maxDeviceId, 'deviceId');
    }
    return LegacyOmemoDeviceAddress._(jid: normalizedJid, deviceId: deviceId);
  }

  const LegacyOmemoDeviceAddress._({required this.jid, required this.deviceId});

  static const int maxDeviceId = 0x7fffffff;

  final String jid;
  final int deviceId;

  static bool isValidDeviceId(int deviceId) =>
      deviceId > 0 && deviceId <= maxDeviceId;

  signal.SignalProtocolAddress get signalAddress =>
      signal.SignalProtocolAddress(jid, deviceId);

  @override
  bool operator ==(Object other) =>
      other is LegacyOmemoDeviceAddress &&
      other.jid == jid &&
      other.deviceId == deviceId;

  @override
  int get hashCode => Object.hash(jid, deviceId);

  @override
  String toString() => '$jid:$deviceId';
}

final class LegacyOmemoLocalDevice {
  LegacyOmemoLocalDevice({
    required this.deviceId,
    required this.registrationId,
    required Uint8List identityKeyPair,
    this.publicationClaimed = false,
  }) : _identityKeyPair = _copyLegacyOmemoBytes(identityKeyPair) {
    if (!LegacyOmemoDeviceAddress.isValidDeviceId(deviceId)) {
      throw RangeError.range(
        deviceId,
        1,
        LegacyOmemoDeviceAddress.maxDeviceId,
        'deviceId',
      );
    }
    if (!LegacyOmemoDeviceAddress.isValidDeviceId(registrationId)) {
      throw RangeError.range(
        registrationId,
        1,
        LegacyOmemoDeviceAddress.maxDeviceId,
        'registrationId',
      );
    }
    if (_identityKeyPair.isEmpty) {
      throw ArgumentError.value(identityKeyPair, 'identityKeyPair');
    }
  }

  final int deviceId;
  final int registrationId;
  final bool publicationClaimed;
  final Uint8List _identityKeyPair;

  Uint8List get identityKeyPair => _copyLegacyOmemoBytes(_identityKeyPair);

  LegacyOmemoLocalDevice copyWith({bool? publicationClaimed}) =>
      LegacyOmemoLocalDevice(
        deviceId: deviceId,
        registrationId: registrationId,
        identityKeyPair: _identityKeyPair,
        publicationClaimed: publicationClaimed ?? this.publicationClaimed,
      );
}

final class LegacyOmemoTrust extends Equatable {
  const LegacyOmemoTrust({
    required this.address,
    required this.fingerprint,
    required this.level,
    required this.active,
    this.label,
  });

  final LegacyOmemoDeviceAddress address;
  final String fingerprint;
  final LegacyOmemoTrustLevel level;
  final bool active;
  final String? label;

  bool get permitsEncryption => active && level.permitsEncryption;

  @override
  List<Object?> get props => [address, fingerprint, level, active, label];

  LegacyOmemoTrust copyWith({
    LegacyOmemoTrustLevel? level,
    bool? active,
    String? label,
  }) => LegacyOmemoTrust(
    address: address,
    fingerprint: fingerprint,
    level: level ?? this.level,
    active: active ?? this.active,
    label: label ?? this.label,
  );
}

final class LegacyOmemoDevice extends Equatable {
  const LegacyOmemoDevice({
    required this.address,
    required this.active,
    this.trust,
    this.current = false,
  });

  final LegacyOmemoDeviceAddress address;
  final LegacyOmemoTrust? trust;
  final bool active;
  final bool current;

  bool get needsReview =>
      active && trust?.level == LegacyOmemoTrustLevel.undecided;
  bool get canManage => active && !current && trust != null;
  bool get canRepair =>
      canManage && trust!.level != LegacyOmemoTrustLevel.compromised;

  @override
  List<Object?> get props => [address, trust, active, current];
}

final class LegacyOmemoDevices extends Equatable {
  LegacyOmemoDevices({
    required this.accountJid,
    required this.peerJid,
    required Iterable<LegacyOmemoDevice> ownDevices,
    required Iterable<LegacyOmemoDevice> peerDevices,
    this.peerDeviceList,
  }) : ownDevices = List.unmodifiable(ownDevices),
       peerDevices = List.unmodifiable(peerDevices);

  final String accountJid;
  final String peerJid;
  final List<LegacyOmemoDevice> ownDevices;
  final List<LegacyOmemoDevice> peerDevices;

  final LegacyOmemoDeviceList? peerDeviceList;

  bool get needsReview =>
      ownDevices.any((device) => device.needsReview) ||
      peerDevices.any((device) => device.needsReview);

  bool isVerified({
    required String senderJid,
    required int deviceId,
    required String fingerprint,
  }) {
    final List<LegacyOmemoDevice> devices;
    if (senderJid == accountJid) {
      devices = ownDevices;
    } else if (senderJid == peerJid) {
      devices = peerDevices;
    } else {
      return false;
    }
    return devices.any(
      (device) =>
          device.address.deviceId == deviceId &&
          device.trust?.fingerprint == fingerprint &&
          device.trust?.level == LegacyOmemoTrustLevel.verified,
    );
  }

  @override
  List<Object?> get props => [
    accountJid,
    peerJid,
    ownDevices,
    peerDevices,
    peerDeviceList?.deviceIds,
  ];
}

final class LegacyOmemoEncryptedKey {
  LegacyOmemoEncryptedKey({
    required this.recipientDeviceId,
    required Uint8List data,
    required this.preKey,
  }) : _data = _copyLegacyOmemoBytes(data) {
    if (!LegacyOmemoDeviceAddress.isValidDeviceId(recipientDeviceId)) {
      throw RangeError.range(
        recipientDeviceId,
        1,
        LegacyOmemoDeviceAddress.maxDeviceId,
        'recipientDeviceId',
      );
    }
    if (_data.isEmpty) {
      throw ArgumentError.value(data, 'data');
    }
  }

  final int recipientDeviceId;
  final Uint8List _data;
  final bool preKey;

  Uint8List get data => _copyLegacyOmemoBytes(_data);
}

final class LegacyOmemoEnvelope {
  LegacyOmemoEnvelope({
    required this.senderDeviceId,
    required Iterable<LegacyOmemoEncryptedKey> keys,
    required Uint8List iv,
    Uint8List? payload,
  }) : keys = List<LegacyOmemoEncryptedKey>.unmodifiable(keys),
       _iv = _copyLegacyOmemoBytes(iv),
       _payload = payload == null ? null : _copyLegacyOmemoBytes(payload) {
    if (!LegacyOmemoDeviceAddress.isValidDeviceId(senderDeviceId)) {
      throw RangeError.range(
        senderDeviceId,
        1,
        LegacyOmemoDeviceAddress.maxDeviceId,
        'senderDeviceId',
      );
    }
    if (this.keys.isEmpty) {
      throw ArgumentError.value(keys, 'keys');
    }
    if (_iv.length != LegacyOmemoCodec.ivLength &&
        _iv.length != LegacyOmemoCodec.legacyIvLength) {
      throw ArgumentError.value(iv, 'iv');
    }
  }

  final int senderDeviceId;
  final List<LegacyOmemoEncryptedKey> keys;
  final Uint8List _iv;
  final Uint8List? _payload;

  Uint8List get iv => _copyLegacyOmemoBytes(_iv);

  Uint8List? get payload =>
      _payload == null ? null : _copyLegacyOmemoBytes(_payload);

  bool get isKeyTransport => _payload == null;
}

final class LegacyOmemoDeviceList {
  LegacyOmemoDeviceList(Iterable<int> deviceIds)
    : deviceIds = Set<int>.unmodifiable(deviceIds) {
    for (final deviceId in this.deviceIds) {
      if (!LegacyOmemoDeviceAddress.isValidDeviceId(deviceId)) {
        throw RangeError.range(
          deviceId,
          1,
          LegacyOmemoDeviceAddress.maxDeviceId,
          'deviceId',
        );
      }
    }
  }

  final Set<int> deviceIds;

  static const int maxDevices = 100;

  void requireSupportedSize() {
    if (deviceIds.length > maxDevices) {
      throw const LegacyOmemoException(LegacyOmemoFailure.tooManyDevices);
    }
  }

  List<int> get sortedDeviceIds => deviceIds.toList()..sort();
}

final class LegacyOmemoBundle {
  LegacyOmemoBundle({
    required this.signedPreKeyId,
    required Uint8List signedPreKeyPublic,
    required Uint8List signedPreKeySignature,
    required Uint8List identityKey,
    required Map<int, Uint8List> preKeys,
  }) : _signedPreKeyPublic = _copyLegacyOmemoBytes(signedPreKeyPublic),
       _signedPreKeySignature = _copyLegacyOmemoBytes(signedPreKeySignature),
       _identityKey = _copyLegacyOmemoBytes(identityKey),
       _preKeys = Map<int, Uint8List>.unmodifiable(
         preKeys.map(
           (preKeyId, preKey) =>
               MapEntry(preKeyId, _copyLegacyOmemoBytes(preKey)),
         ),
       ) {
    if (!isValidKeyId(signedPreKeyId)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    if (_signedPreKeyPublic.isEmpty ||
        _signedPreKeySignature.isEmpty ||
        _identityKey.isEmpty ||
        _preKeys.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    for (final entry in _preKeys.entries) {
      if (!isValidKeyId(entry.key) || entry.value.isEmpty) {
        throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
      }
    }
  }

  String get identityFingerprint =>
      signal.IdentityKey.fromBytes(_identityKey, 0).getFingerprint();

  static bool isValidKeyId(int keyId) =>
      keyId > 0 && keyId <= LegacyOmemoDeviceAddress.maxDeviceId;

  final int signedPreKeyId;
  final Uint8List _signedPreKeyPublic;
  final Uint8List _signedPreKeySignature;
  final Uint8List _identityKey;
  final Map<int, Uint8List> _preKeys;

  Uint8List get signedPreKeyPublic =>
      _copyLegacyOmemoBytes(_signedPreKeyPublic);

  Uint8List get signedPreKeySignature =>
      _copyLegacyOmemoBytes(_signedPreKeySignature);

  Uint8List get identityKey => _copyLegacyOmemoBytes(_identityKey);

  Map<int, Uint8List> get preKeys => Map<int, Uint8List>.unmodifiable(
    _preKeys.map(
      (preKeyId, preKey) => MapEntry(preKeyId, _copyLegacyOmemoBytes(preKey)),
    ),
  );
}

final class LegacyOmemoDecryption {
  LegacyOmemoDecryption._({
    required this.sender,
    required this.fingerprint,
    required this.trust,
    required this.consumedPreKeyId,
    this.plaintext,
  });

  factory LegacyOmemoDecryption.message({
    required LegacyOmemoDeviceAddress sender,
    required String fingerprint,
    required LegacyOmemoTrust trust,
    required String plaintext,
    required int? consumedPreKeyId,
  }) => LegacyOmemoDecryption._(
    sender: sender,
    fingerprint: fingerprint,
    trust: trust,
    consumedPreKeyId: consumedPreKeyId,
    plaintext: plaintext,
  );

  factory LegacyOmemoDecryption.keyTransport({
    required LegacyOmemoDeviceAddress sender,
    required String fingerprint,
    required LegacyOmemoTrust trust,
    required int? consumedPreKeyId,
  }) => LegacyOmemoDecryption._(
    sender: sender,
    fingerprint: fingerprint,
    trust: trust,
    consumedPreKeyId: consumedPreKeyId,
  );

  final LegacyOmemoDeviceAddress sender;
  final String fingerprint;
  final LegacyOmemoTrust trust;
  final int? consumedPreKeyId;
  final String? plaintext;

  bool get isKeyTransport => plaintext == null;
}

final class LegacyOmemoSnapshot {
  LegacyOmemoSnapshot({
    required this.keyEnvelope,
    required Uint8List iv,
    required Uint8List payload,
  }) : _iv = _copyLegacyOmemoBytes(iv),
       _payload = _copyLegacyOmemoBytes(payload) {
    if (_iv.length != LegacyOmemoCodec.ivLength ||
        _payload.length < LegacyOmemoCodec.authenticationTagLength ||
        keyEnvelope.isKeyTransport) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }
  }

  final LegacyOmemoEnvelope keyEnvelope;
  final Uint8List _iv;
  final Uint8List _payload;
  Uint8List get iv => _copyLegacyOmemoBytes(_iv);
  Uint8List get payload => _copyLegacyOmemoBytes(_payload);
}

final class LegacyOmemoSnapshotKey {
  LegacyOmemoSnapshotKey({
    required this.digest,
    required this.fingerprint,
    required this.envelope,
    required Map<int, String> deviceFingerprints,
    required Uint8List keyMaterial,
  }) : _keyMaterial = _copyLegacyOmemoBytes(keyMaterial),
       deviceFingerprints = Map<int, String>.unmodifiable(deviceFingerprints);

  final String digest;
  final String fingerprint;
  final LegacyOmemoEnvelope envelope;
  final Uint8List _keyMaterial;
  Uint8List get keyMaterial => _copyLegacyOmemoBytes(_keyMaterial);
  final Map<int, String> deviceFingerprints;
}

abstract interface class LegacyOmemoAccountStore {
  String get accountJid;

  Future<T> transaction<T>(Future<T> Function() operation);

  Future<void> clear();

  Future<LegacyOmemoLocalDevice?> loadLocalDevice();

  Future<void> saveLocalDevice(LegacyOmemoLocalDevice device);

  Future<Uint8List?> loadPreKey(int preKeyId);

  Future<Set<int>> loadPreKeyIds();

  Future<void> savePreKey(int preKeyId, Uint8List serializedRecord);

  Future<void> removePreKey(int preKeyId);

  Future<Uint8List?> loadSignedPreKey(int signedPreKeyId);

  Future<Set<int>> loadSignedPreKeyIds();

  Future<void> saveSignedPreKey(int signedPreKeyId, Uint8List serializedRecord);

  Future<void> removeSignedPreKey(int signedPreKeyId);

  Future<Uint8List?> loadSession(LegacyOmemoDeviceAddress address);

  Future<Set<int>> loadSessionDeviceIds(String bareJid);

  Future<void> saveSession(
    LegacyOmemoDeviceAddress address,
    Uint8List serializedRecord,
  );

  Future<void> removeSession(LegacyOmemoDeviceAddress address);

  Future<void> removeSessions(String bareJid);

  Future<Uint8List?> loadRemoteIdentity(LegacyOmemoDeviceAddress address);

  Future<void> saveRemoteIdentity(
    LegacyOmemoDeviceAddress address,
    Uint8List serializedIdentity,
  );

  Future<LegacyOmemoTrust?> loadTrust({
    required LegacyOmemoDeviceAddress address,
    required String fingerprint,
  });

  Future<List<LegacyOmemoTrust>> loadTrusts(String bareJid);

  Future<void> saveTrust(LegacyOmemoTrust trust);

  Future<LegacyOmemoDeviceList?> loadDeviceList(String bareJid);

  Future<void> saveDeviceList(String bareJid, LegacyOmemoDeviceList deviceList);

  Future<Set<int>> loadPendingDeviceRemovalIds();

  Future<void> savePendingDeviceRemovalIds(Set<int> deviceIds);

  Future<LegacyOmemoSnapshotKey?> loadSnapshotKey(String context);

  Future<void> saveSnapshotKey(String context, LegacyOmemoSnapshotKey key);
}
