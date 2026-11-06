// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';

final class LegacyOmemoEngine {
  LegacyOmemoEngine._({
    required this.accountJid,
    required LegacyOmemoAccountStore store,
  }) : _store = store,
       _queue = _LegacyOmemoAccountQueue(),
       _random = Random.secure(),
       _payloadCipher = cryptography.AesGcm.with128bits();

  static const int publishedPreKeyCount = 100;
  static const String _snapshotKeyScope = 'urn:axi:personal-snapshot-key:1';
  static const int _snapshotKeyLength = 32;

  static Future<LegacyOmemoEngine> open({
    required String accountJid,
    required LegacyOmemoAccountStore store,
    Set<int> reservedDeviceIds = const <int>{},
  }) async {
    final normalizedAccountJid = _normalizedLegacyOmemoBareJid(accountJid);
    if (!sameBareAddress(normalizedAccountJid, store.accountJid)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final engine = LegacyOmemoEngine._(
      accountJid: normalizedAccountJid,
      store: store,
    );
    await engine._run(
      () => engine._initialize(reservedDeviceIds: reservedDeviceIds),
    );
    return engine;
  }

  final String accountJid;
  final LegacyOmemoAccountStore _store;
  final _LegacyOmemoAccountQueue _queue;
  final Random _random;
  final cryptography.AesGcm _payloadCipher;

  late LegacyOmemoLocalDevice _localDevice;
  late _LegacyOmemoSignalStore _signalStore;
  bool _initialized = false;

  Future<T> _run<T>(
    Future<T> Function() operation, {
    void Function()? checkActive,
  }) => _queue.run(() async {
    checkActive?.call();
    final previousLocalDevice = _initialized ? _localDevice : null;
    final previousSignalStore = _initialized ? _signalStore : null;
    var completed = false;
    try {
      final result = await _store.transaction(() async {
        checkActive?.call();
        final result = await operation();
        checkActive?.call();
        return result;
      });
      completed = true;
      return result;
    } finally {
      if (!completed) {
        if (previousLocalDevice == null || previousSignalStore == null) {
          _initialized = false;
        } else {
          _localDevice = previousLocalDevice;
          _signalStore = previousSignalStore;
          _initialized = true;
        }
      }
    }
  });

  int get deviceId => _localDevice.deviceId;

  LegacyOmemoDeviceAddress get ownAddress =>
      LegacyOmemoDeviceAddress(jid: accountJid, deviceId: deviceId);

  String get ownFingerprint => signal.IdentityKeyPair.fromSerialized(
    _localDevice.identityKeyPair,
  ).getPublicKey().getFingerprint();

  bool get ownDevicePublicationClaimed => _localDevice.publicationClaimed;

  bool shouldReannounceOwnDevice(LegacyOmemoDeviceList published) =>
      !published.deviceIds.contains(deviceId);

  LegacyOmemoDeviceList deviceListForPublication(
    LegacyOmemoDeviceList published,
    Set<int> pendingRemovalIds,
  ) => LegacyOmemoDeviceList(
    published.deviceIds
        .where((publishedId) => !pendingRemovalIds.contains(publishedId))
        .followedBy(
          pendingRemovalIds.contains(deviceId)
              ? const <int>[]
              : <int>[deviceId],
        ),
  );

  Future<Set<int>> pendingDeviceRemovalIds() =>
      _run(_store.loadPendingDeviceRemovalIds);

  Future<void> beginOwnDeviceRetirement() => _run(() async {
    final pending = await _store.loadPendingDeviceRemovalIds();
    await _store.savePendingDeviceRemovalIds(<int>{...pending, deviceId});
  });

  Future<void> cancelOwnDeviceRetirement() => _run(() async {
    final pending = await _store.loadPendingDeviceRemovalIds();
    if (!pending.contains(deviceId)) return;
    await _store.savePendingDeviceRemovalIds(<int>{
      ...pending.where((pendingDeviceId) => pendingDeviceId != deviceId),
    });
  });

  Future<bool> ownDeviceRetirementPending() => _run(
    () async => (await _store.loadPendingDeviceRemovalIds()).contains(deviceId),
  );

  Future<void> completeDeviceListPublication() => _run(() async {
    final pending = await _store.loadPendingDeviceRemovalIds();
    await _store.savePendingDeviceRemovalIds(<int>{
      if (pending.contains(deviceId)) deviceId,
    });
  });

  Future<void> claimOwnDevicePublication() => _run(() async {
    if (_localDevice.publicationClaimed) return;
    _localDevice = _localDevice.copyWith(publicationClaimed: true);
    await _store.saveLocalDevice(_localDevice);
  });

  Future<void> replaceUnpublishedDevice({
    required Set<int> reservedDeviceIds,
  }) => _run(() async {
    if (_localDevice.publicationClaimed) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final pendingDeviceRemovalIds = await _store.loadPendingDeviceRemovalIds();
    await _store.clear();
    _localDevice = await _generateLocalDevice(
      reservedDeviceIds: reservedDeviceIds,
    );
    _signalStore = _LegacyOmemoSignalStore(
      localDevice: _localDevice,
      store: _store,
    );
    _initialized = true;
    await _ensureSignedPreKey();
    await _topUpPreKeys();
    await _store.savePendingDeviceRemovalIds(pendingDeviceRemovalIds);
  });

  Future<void> _initialize({required Set<int> reservedDeviceIds}) async {
    final storedDevice = await _store.loadLocalDevice();
    _localDevice =
        storedDevice ??
        await _generateLocalDevice(reservedDeviceIds: reservedDeviceIds);
    _signalStore = _LegacyOmemoSignalStore(
      localDevice: _localDevice,
      store: _store,
    );
    _initialized = true;
    await _ensureSignedPreKey();
    await _topUpPreKeys();
  }

  Future<LegacyOmemoLocalDevice> _generateLocalDevice({
    required Set<int> reservedDeviceIds,
  }) async {
    var generatedDeviceId = signal.generateRegistrationId(true);
    while (reservedDeviceIds.contains(generatedDeviceId)) {
      generatedDeviceId = signal.generateRegistrationId(true);
    }
    final device = LegacyOmemoLocalDevice(
      deviceId: generatedDeviceId,
      registrationId: generatedDeviceId,
      identityKeyPair: signal.generateIdentityKeyPair().serialize(),
    );
    await _store.saveLocalDevice(device);
    return device;
  }

  Future<void> _ensureSignedPreKey() async {
    final signedPreKeyIds = await _store.loadSignedPreKeyIds();
    if (signedPreKeyIds.isNotEmpty) return;
    final identityKeyPair = await _signalStore.getIdentityKeyPair();
    final signedPreKey = signal.generateSignedPreKey(identityKeyPair, 1);
    await _store.saveSignedPreKey(signedPreKey.id, signedPreKey.serialize());
  }

  Future<void> _topUpPreKeys() async {
    final preKeyIds = <int>{...await _store.loadPreKeyIds()};
    var nextPreKeyId = preKeyIds.isEmpty ? 1 : preKeyIds.reduce(max) + 1;
    while (preKeyIds.length < publishedPreKeyCount) {
      if (nextPreKeyId >= signal.maxValue) nextPreKeyId = 1;
      final preKey = signal.generatePreKeys(nextPreKeyId, 1).single;
      if (preKeyIds.add(preKey.id)) {
        await _store.savePreKey(preKey.id, preKey.serialize());
      }
      nextPreKeyId++;
    }
  }

  Future<void> applyDeviceList({
    required String bareJid,
    required LegacyOmemoDeviceList deviceList,
  }) => _run(() async {
    final normalizedJid = _normalizedLegacyOmemoBareJid(bareJid);
    final trusts = await _store.loadTrusts(normalizedJid);
    final currentFingerprints = <int, String?>{};
    for (final trust in trusts) {
      final deviceId = trust.address.deviceId;
      if (!currentFingerprints.containsKey(deviceId)) {
        final identity = await _signalStore.getIdentity(
          trust.address.signalAddress,
        );
        currentFingerprints[deviceId] = identity?.getFingerprint();
      }
      final currentFingerprint = currentFingerprints[deviceId];
      final active =
          deviceList.deviceIds.contains(deviceId) &&
          currentFingerprint != null &&
          trust.fingerprint == currentFingerprint;
      if (trust.active != active) {
        await _store.saveTrust(trust.copyWith(active: active));
      }
    }
    await _store.saveDeviceList(normalizedJid, deviceList);
  });

  Future<LegacyOmemoDeviceList?> cachedDeviceList(String bareJid) =>
      _run(() => _store.loadDeviceList(_normalizedLegacyOmemoBareJid(bareJid)));

  Future<void> regenerateDevice({required Set<int> reservedDeviceIds}) =>
      _run(() async {
        final previousDeviceId = deviceId;
        final pendingDeviceRemovalIds = await _store
            .loadPendingDeviceRemovalIds();
        await _store.clear();
        _localDevice = await _generateLocalDevice(
          reservedDeviceIds: <int>{...reservedDeviceIds, previousDeviceId},
        );
        _signalStore = _LegacyOmemoSignalStore(
          localDevice: _localDevice,
          store: _store,
        );
        _initialized = true;
        await _ensureSignedPreKey();
        await _topUpPreKeys();
        await _store.savePendingDeviceRemovalIds(<int>{
          ...pendingDeviceRemovalIds,
          previousDeviceId,
        });
      });

  Future<LegacyOmemoBundle> ownBundle() => _run(() async {
    await _topUpPreKeys();
    final signedPreKeyIds = (await _store.loadSignedPreKeyIds()).toList()
      ..sort();
    if (signedPreKeyIds.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    final serializedSignedPreKey = await _store.loadSignedPreKey(
      signedPreKeyIds.last,
    );
    if (serializedSignedPreKey == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    final signedPreKey = signal.SignedPreKeyRecord.fromSerialized(
      serializedSignedPreKey,
    );

    final preKeyIds = (await _store.loadPreKeyIds()).toList()..sort();
    final preKeys = <int, Uint8List>{};
    for (final preKeyId in preKeyIds.take(publishedPreKeyCount)) {
      final serializedPreKey = await _store.loadPreKey(preKeyId);
      if (serializedPreKey == null) {
        throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
      }
      final preKey = signal.PreKeyRecord.fromBuffer(serializedPreKey);
      preKeys[preKey.id] = preKey.getKeyPair().publicKey.serialize();
    }
    if (preKeys.length != publishedPreKeyCount) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }

    final identityKeyPair = await _signalStore.getIdentityKeyPair();
    return LegacyOmemoBundle(
      signedPreKeyId: signedPreKey.id,
      signedPreKeyPublic: signedPreKey.getKeyPair().publicKey.serialize(),
      signedPreKeySignature: signedPreKey.signature,
      identityKey: identityKeyPair.getPublicKey().serialize(),
      preKeys: preKeys,
    );
  });

  Future<void> buildSession({
    required LegacyOmemoDeviceAddress address,
    required LegacyOmemoBundle bundle,
    int? preKeyId,
    bool rebuild = false,
    void Function()? checkActive,
  }) => _run(
    () => _buildSession(
      address: address,
      bundle: bundle,
      preKeyId: preKeyId,
      rebuild: rebuild,
    ),
    checkActive: checkActive,
  );

  Future<void> _buildSession({
    required LegacyOmemoDeviceAddress address,
    required LegacyOmemoBundle bundle,
    int? preKeyId,
    bool rebuild = false,
  }) async {
    _validateLegacyOmemoBundleKeys(bundle);
    if (!rebuild && await _signalStore.containsSession(address.signalAddress)) {
      return;
    }
    final availablePreKeyIds = bundle._preKeys.keys.toList()..sort();
    final selectedPreKeyId =
        preKeyId ??
        availablePreKeyIds[_random.nextInt(availablePreKeyIds.length)];
    final selectedPreKey = bundle._preKeys[selectedPreKeyId];
    if (selectedPreKey == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }

    try {
      _validateLegacyOmemoAgreementKey(bundle._identityKey);
      _validateLegacyOmemoAgreementKey(bundle._signedPreKeyPublic);
      _validateLegacyOmemoAgreementKey(selectedPreKey);
      final identity = signal.IdentityKey.fromBytes(bundle._identityKey, 0);
      final signalBundle = signal.PreKeyBundle(
        0,
        address.deviceId,
        selectedPreKeyId,
        signal.Curve.decodePoint(selectedPreKey, 0),
        bundle.signedPreKeyId,
        signal.Curve.decodePoint(bundle._signedPreKeyPublic, 0),
        bundle.signedPreKeySignature,
        identity,
      );
      await signal.SessionBuilder.fromSignalStore(
        _signalStore,
        address.signalAddress,
      ).processPreKeyBundle(signalBundle);
      final trust = await _signalStore.ensureTrust(address, identity);
      final deviceList = await _store.loadDeviceList(address.jid);
      final active = deviceList?.deviceIds.contains(address.deviceId) ?? false;
      if (trust.active != active) {
        await _store.saveTrust(trust.copyWith(active: active));
      }
    } on signal.InvalidKeyException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.invalidBundle,
        address: address,
        cause: error,
      );
    } on signal.UntrustedIdentityException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.untrustedDevice,
        address: address,
        cause: error,
      );
    }
  }

  Future<bool> hasSession(LegacyOmemoDeviceAddress address) =>
      _run(() => _signalStore.containsSession(address.signalAddress));

  Future<void> removeSession(LegacyOmemoDeviceAddress address) =>
      _run(() => _signalStore.deleteSession(address.signalAddress));

  Future<LegacyOmemoTrust?> trustFor(LegacyOmemoDeviceAddress address) =>
      _run(() async {
        final identity = await _signalStore.getIdentity(address.signalAddress);
        if (identity == null) return null;
        return _store.loadTrust(
          address: address,
          fingerprint: identity.getFingerprint(),
        );
      });

  Future<void> setTrust({
    required LegacyOmemoDeviceAddress address,
    required String expectedFingerprint,
    required LegacyOmemoTrustLevel level,
  }) => _run(() async {
    final identity = await _signalStore.getIdentity(address.signalAddress);
    if (identity == null) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: address,
      );
    }
    if (identity.getFingerprint() != expectedFingerprint) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.staleFingerprint,
        address: address,
      );
    }
    final trust = await _store.loadTrust(
      address: address,
      fingerprint: expectedFingerprint,
    );
    if (trust == null || !trust.active) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.staleFingerprint,
        address: address,
      );
    }
    await _store.saveTrust(
      LegacyOmemoTrust(
        address: address,
        fingerprint: identity.getFingerprint(),
        level: level,
        active: trust.active,
        label: trust.label,
      ),
    );
  });

  Future<void> setLabel({
    required LegacyOmemoDeviceAddress address,
    required String expectedFingerprint,
    required String? label,
  }) => _run(() async {
    final identity = await _signalStore.getIdentity(address.signalAddress);
    if (identity == null) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: address,
      );
    }
    if (identity.getFingerprint() != expectedFingerprint) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.staleFingerprint,
        address: address,
      );
    }
    final trust = await _store.loadTrust(
      address: address,
      fingerprint: identity.getFingerprint(),
    );
    if (trust == null) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: address,
      );
    }
    await _store.saveTrust(
      LegacyOmemoTrust(
        address: trust.address,
        fingerprint: trust.fingerprint,
        level: trust.level,
        active: trust.active,
        label: label,
      ),
    );
  });

  Future<LegacyOmemoEnvelope> repairSession({
    required LegacyOmemoDeviceAddress address,
    required LegacyOmemoBundle bundle,
    String? expectedFingerprint,
  }) => _run(() async {
    if (address == ownAddress) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final identity = await _signalStore.getIdentity(address.signalAddress);
    if ((expectedFingerprint != null &&
            bundle.identityFingerprint != expectedFingerprint) ||
        (identity != null &&
            identity.getFingerprint() != bundle.identityFingerprint)) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.staleFingerprint,
        address: address,
      );
    }
    final trust = await _store.loadTrust(
      address: address,
      fingerprint: bundle.identityFingerprint,
    );
    if (trust?.level == LegacyOmemoTrustLevel.compromised) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.compromisedDevice,
        address: address,
      );
    }
    await _buildSession(address: address, bundle: bundle, rebuild: true);
    return LegacyOmemoEnvelope(
      senderDeviceId: deviceId,
      keys: [
        await _encryptKey(
          address,
          signal.generateRandomBytes(LegacyOmemoCodec.contentKeyLength),
        ),
      ],
      iv: signal.generateRandomBytes(LegacyOmemoCodec.ivLength),
      payload: null,
    );
  });

  Future<LegacyOmemoEnvelope> encryptText({
    required String plaintext,
    required Iterable<LegacyOmemoDeviceAddress> recipients,
    void Function()? checkActive,
  }) => _run(
    () => _encryptText(
      plaintext: plaintext,
      recipients: recipients,
      checkActive: checkActive,
    ),
    checkActive: checkActive,
  );

  Future<LegacyOmemoEnvelope> _encryptText({
    required String plaintext,
    required Iterable<LegacyOmemoDeviceAddress> recipients,
    void Function()? checkActive,
  }) async {
    final contentKey = signal.generateRandomBytes(
      LegacyOmemoCodec.contentKeyLength,
    );
    final iv = signal.generateRandomBytes(LegacyOmemoCodec.ivLength);
    final secretBox = await _payloadCipher.encrypt(
      utf8.encode(plaintext),
      secretKey: cryptography.SecretKey(contentKey),
      nonce: iv,
    );
    if (secretBox.mac.bytes.length !=
        LegacyOmemoCodec.authenticationTagLength) {
      throw const LegacyOmemoException(LegacyOmemoFailure.decryptionFailed);
    }
    final keyAndTag = _copyLegacyOmemoBytes(<int>[
      ...contentKey,
      ...secretBox.mac.bytes,
    ]);
    return LegacyOmemoEnvelope(
      senderDeviceId: deviceId,
      keys: await _encryptKeyForRecipients(
        keyMaterial: keyAndTag,
        recipients: recipients,
        checkActive: checkActive,
      ),
      iv: iv,
      payload: _copyLegacyOmemoBytes(secretBox.cipherText),
    );
  }

  Future<bool> hasSnapshotForDevices(
    String context,
    Set<int> deviceIds, {
    void Function()? checkActive,
  }) => _run(() async {
    final cached = await _store.loadSnapshotKey('item:$context');
    if (cached == null) return false;
    if (cached.envelope.senderDeviceId == deviceId) {
      final publisher = await _store.loadSnapshotKey('publisher');
      if (publisher == null || publisher.digest != cached.digest) {
        return false;
      }
    }
    final fingerprints = await _snapshotFingerprints(
      deviceIds,
      checkActive: checkActive,
    );
    return cached.deviceFingerprints.length == fingerprints.length &&
        fingerprints.entries.every(
          (entry) => cached.deviceFingerprints[entry.key] == entry.value,
        );
  }, checkActive: checkActive);

  Future<Map<int, String>> _snapshotFingerprints(
    Set<int> deviceIds, {
    void Function()? checkActive,
  }) async {
    LegacyOmemoDeviceList(deviceIds).requireSupportedSize();
    final fingerprints = <int, String>{};
    for (final id in deviceIds) {
      checkActive?.call();
      if (id == deviceId) {
        fingerprints[id] = ownFingerprint;
      } else {
        final address = LegacyOmemoDeviceAddress(jid: accountJid, deviceId: id);
        final identity = await _signalStore.getIdentity(address.signalAddress);
        if (identity == null) {
          throw LegacyOmemoException(
            LegacyOmemoFailure.missingSession,
            address: address,
          );
        }
        fingerprints[id] = identity.getFingerprint();
      }
    }
    return fingerprints;
  }

  Future<LegacyOmemoSnapshot> encryptSnapshot({
    required String context,
    required String plaintext,
    required Iterable<LegacyOmemoDeviceAddress> recipients,
    void Function()? checkActive,
  }) => _run(() async {
    final ownRecipients = recipients.toSet();
    _requireSupportedRecipientCounts(ownRecipients);
    if (ownRecipients.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }
    if (context.isEmpty ||
        ownRecipients.any((address) => address.jid != accountJid)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    for (final recipient in ownRecipients) {
      checkActive?.call();
      await _validateRecipient(recipient);
    }
    final fingerprints = await _snapshotFingerprints(<int>{
      deviceId,
      ...ownRecipients.map((address) => address.deviceId),
    }, checkActive: checkActive);
    var key = await _store.loadSnapshotKey('publisher');
    if (key == null ||
        key.fingerprint != ownFingerprint ||
        !_sameSnapshotAudience(key.deviceFingerprints, fingerprints)) {
      key = await _createSnapshotKey(
        ownRecipients,
        fingerprints,
        checkActive: checkActive,
      );
    }
    final iv = signal.generateRandomBytes(LegacyOmemoCodec.ivLength);
    final encrypted = await cryptography.AesGcm.with256bits().encrypt(
      utf8.encode(plaintext),
      secretKey: cryptography.SecretKey(key._keyMaterial),
      nonce: iv,
      aad: _snapshotAad(context, key.digest),
    );
    await _store.saveSnapshotKey('item:$context', key);
    return LegacyOmemoSnapshot(
      keyEnvelope: key.envelope,
      iv: iv,
      payload: _copyLegacyOmemoBytes([
        ...encrypted.cipherText,
        ...encrypted.mac.bytes,
      ]),
    );
  }, checkActive: checkActive);

  Future<LegacyOmemoSnapshotKey> _createSnapshotKey(
    Set<LegacyOmemoDeviceAddress> recipients,
    Map<int, String> fingerprints, {
    void Function()? checkActive,
  }) async {
    final keyMaterial = signal.generateRandomBytes(_snapshotKeyLength);
    final envelope = await _encryptText(
      plaintext: jsonEncode(<String, Object>{
        'account': accountJid,
        'scope': _snapshotKeyScope,
        'key': base64Encode(keyMaterial),
        'devices': fingerprints.map(
          (id, fingerprint) => MapEntry(id.toString(), fingerprint),
        ),
      }),
      recipients: recipients,
      checkActive: checkActive,
    );
    final key = LegacyOmemoSnapshotKey(
      digest: await _snapshotDigest(envelope),
      fingerprint: ownFingerprint,
      deviceFingerprints: fingerprints,
      keyMaterial: keyMaterial,
      envelope: envelope,
    );
    await _store.saveSnapshotKey('publisher', key);
    await _store.saveSnapshotKey('key:${key.digest}', key);
    return key;
  }

  Future<bool> refreshSnapshotKey({
    required LegacyOmemoEnvelope envelope,
    required Iterable<LegacyOmemoDeviceAddress> recipients,
    void Function()? checkActive,
  }) => _run(() async {
    if (envelope.senderDeviceId != deviceId) return false;
    final publisher = await _store.loadSnapshotKey('publisher');
    if (publisher == null ||
        publisher.digest != await _snapshotDigest(envelope)) {
      return false;
    }
    final ownRecipients = recipients.toSet();
    _requireSupportedRecipientCounts(ownRecipients);
    if (ownRecipients.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }
    if (ownRecipients.any((address) => address.jid != accountJid)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    for (final recipient in ownRecipients) {
      checkActive?.call();
      await _validateRecipient(recipient);
    }
    await _createSnapshotKey(
      ownRecipients,
      await _snapshotFingerprints({
        deviceId,
        ...ownRecipients.map((address) => address.deviceId),
      }, checkActive: checkActive),
      checkActive: checkActive,
    );
    return true;
  }, checkActive: checkActive);

  Future<({String plaintext, int? consumedPreKeyId})> decryptSnapshot({
    required String context,
    required LegacyOmemoSnapshot envelope,
  }) => _run(() async {
    if (context.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }
    final keyEnvelope = envelope.keyEnvelope;
    final digest = await _snapshotDigest(keyEnvelope);
    final retainedKey = await _store.loadSnapshotKey('key:$digest');
    var key = retainedKey;
    int? consumedPreKeyId;
    if (key == null) {
      final LegacyOmemoDecryption decryption;
      try {
        decryption = await _decrypt(
          senderJid: accountJid,
          envelope: keyEnvelope,
        );
      } on LegacyOmemoException catch (error) {
        if (error.failure != LegacyOmemoFailure.decryptionFailed &&
            error.failure != LegacyOmemoFailure.missingSession &&
            error.failure != LegacyOmemoFailure.notEncryptedForDevice) {
          rethrow;
        }
        throw LegacyOmemoException(
          LegacyOmemoFailure.snapshotKeyUnavailable,
          address: error.address,
          cause: error,
        );
      }
      if (!decryption.trust.permitsEncryption || decryption.plaintext == null) {
        throw const LegacyOmemoException(LegacyOmemoFailure.untrustedDevice);
      }
      consumedPreKeyId = decryption.consumedPreKeyId;
      if (consumedPreKeyId != null) await _topUpPreKeys();
      try {
        final decoded = jsonDecode(decryption.plaintext!);
        if (decoded is! Map<String, dynamic> ||
            decoded['account'] != accountJid ||
            decoded['scope'] != _snapshotKeyScope ||
            decoded['key'] is! String ||
            decoded['devices'] is! Map<String, dynamic>) {
          throw const LegacyOmemoException(
            LegacyOmemoFailure.malformedEnvelope,
          );
        }
        final fingerprints = <int, String>{};
        for (final entry
            in (decoded['devices'] as Map<String, dynamic>).entries) {
          final id = int.tryParse(entry.key);
          if (id == null ||
              !LegacyOmemoDeviceAddress.isValidDeviceId(id) ||
              entry.value is! String ||
              fingerprints.containsKey(id)) {
            throw const LegacyOmemoException(
              LegacyOmemoFailure.malformedEnvelope,
            );
          }
          fingerprints[id] = entry.value as String;
        }
        final keyMaterial = base64Decode(decoded['key'] as String);
        if (keyMaterial.length != _snapshotKeyLength ||
            fingerprints[deviceId] != ownFingerprint ||
            fingerprints[keyEnvelope.senderDeviceId] !=
                decryption.fingerprint) {
          throw const LegacyOmemoException(LegacyOmemoFailure.staleFingerprint);
        }
        key = LegacyOmemoSnapshotKey(
          digest: digest,
          fingerprint: decryption.fingerprint,
          deviceFingerprints: fingerprints,
          keyMaterial: keyMaterial,
          envelope: keyEnvelope,
        );
      } on FormatException catch (error) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.malformedEnvelope,
          cause: error,
        );
      }
    }
    for (final entry in key.deviceFingerprints.entries) {
      if (entry.key == deviceId) {
        if (entry.value != ownFingerprint) {
          throw const LegacyOmemoException(LegacyOmemoFailure.staleFingerprint);
        }
        continue;
      }
      final address = LegacyOmemoDeviceAddress(
        jid: accountJid,
        deviceId: entry.key,
      );
      final trust = await _store.loadTrust(
        address: address,
        fingerprint: entry.value,
      );
      final identity = await _signalStore.getIdentity(address.signalAddress);
      if (trust == null ||
          !trust.permitsEncryption ||
          identity?.getFingerprint() != entry.value) {
        throw const LegacyOmemoException(LegacyOmemoFailure.untrustedDevice);
      }
    }
    try {
      final payload = envelope._payload;
      final tagStart =
          payload.length - LegacyOmemoCodec.authenticationTagLength;
      final plaintext = await cryptography.AesGcm.with256bits().decrypt(
        cryptography.SecretBox(
          payload.sublist(0, tagStart),
          nonce: envelope._iv,
          mac: cryptography.Mac(payload.sublist(tagStart)),
        ),
        secretKey: cryptography.SecretKey(key._keyMaterial),
        aad: _snapshotAad(context, digest),
      );
      final result = utf8.decode(plaintext);
      if (retainedKey == null) {
        await _store.saveSnapshotKey('key:$digest', key);
      }
      final itemKey = await _store.loadSnapshotKey('item:$context');
      if (itemKey?.digest != digest) {
        await _store.saveSnapshotKey('item:$context', key);
      }
      return (plaintext: result, consumedPreKeyId: consumedPreKeyId);
    } on cryptography.SecretBoxAuthenticationError catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.decryptionFailed,
        cause: error,
      );
    } on FormatException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.decryptionFailed,
        cause: error,
      );
    }
  });

  bool _sameSnapshotAudience(Map<int, String> first, Map<int, String> second) =>
      first.length == second.length &&
      first.entries.every((entry) => second[entry.key] == entry.value);

  List<int> _snapshotAad(String context, String digest) =>
      utf8.encode(jsonEncode([_snapshotKeyScope, accountJid, context, digest]));

  Future<String> _snapshotDigest(LegacyOmemoEnvelope envelope) async =>
      base64Encode(
        (await cryptography.Sha256().hash(
          utf8.encode(
            jsonEncode([
              _snapshotKeyScope,
              accountJid,
              const LegacyOmemoCodec().encode(envelope).toXml(),
            ]),
          ),
        )).bytes,
      );

  Future<List<LegacyOmemoEncryptedKey>> _encryptKeyForRecipients({
    required Uint8List keyMaterial,
    required Iterable<LegacyOmemoDeviceAddress> recipients,
    void Function()? checkActive,
  }) async {
    final uniqueRecipients = recipients.toSet();
    _requireSupportedRecipientCounts(uniqueRecipients);
    if (uniqueRecipients.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.noUsableRecipients);
    }

    for (final recipient in uniqueRecipients) {
      checkActive?.call();
      await _validateRecipient(recipient);
    }

    final keys = <LegacyOmemoEncryptedKey>[];
    for (final recipient in uniqueRecipients) {
      checkActive?.call();
      keys.add(await _encryptKey(recipient, keyMaterial));
    }
    return keys;
  }

  void _requireSupportedRecipientCounts(
    Iterable<LegacyOmemoDeviceAddress> recipients,
  ) {
    final devicesByJid = <String, Set<int>>{};
    for (final recipient in recipients) {
      final devices = devicesByJid.putIfAbsent(recipient.jid, () => <int>{});
      devices.add(recipient.deviceId);
      if (devices.length > LegacyOmemoDeviceList.maxDevices) {
        throw const LegacyOmemoException(LegacyOmemoFailure.tooManyDevices);
      }
    }
  }

  Future<LegacyOmemoEncryptedKey> _encryptKey(
    LegacyOmemoDeviceAddress recipient,
    Uint8List keyMaterial,
  ) async {
    try {
      final encrypted = await signal.SessionCipher.fromStore(
        _signalStore,
        recipient.signalAddress,
      ).encrypt(keyMaterial);
      return LegacyOmemoEncryptedKey(
        recipientDeviceId: recipient.deviceId,
        data: encrypted.serialize(),
        preKey: encrypted.getType() == signal.CiphertextMessage.prekeyType,
      );
    } on signal.UntrustedIdentityException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.untrustedDevice,
        address: recipient,
        cause: error,
      );
    } on signal.InvalidKeyException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: recipient,
        cause: error,
      );
    } on signal_error.InvalidMessageException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: recipient,
        cause: error,
      );
    } on signal.NoSessionException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: recipient,
        cause: error,
      );
    }
  }

  Future<void> _validateRecipient(LegacyOmemoDeviceAddress recipient) async {
    if (!await _signalStore.containsSession(recipient.signalAddress)) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: recipient,
      );
    }
    final identity = await _signalStore.getIdentity(recipient.signalAddress);
    if (identity == null) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.missingSession,
        address: recipient,
      );
    }
    if (recipient == ownAddress &&
        identity.getFingerprint() == ownFingerprint) {
      return;
    }
    final trust = await _signalStore.ensureTrust(recipient, identity);
    if (trust.level == LegacyOmemoTrustLevel.compromised) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.compromisedDevice,
        address: recipient,
      );
    }
    if (!trust.permitsEncryption) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.untrustedDevice,
        address: recipient,
      );
    }
  }

  Future<LegacyOmemoDecryption> decrypt({
    required String senderJid,
    required LegacyOmemoEnvelope envelope,
  }) => _run(() async {
    final decryption = await _decrypt(senderJid: senderJid, envelope: envelope);
    if (decryption.consumedPreKeyId != null) {
      await _topUpPreKeys();
    }
    return decryption;
  });

  Future<LegacyOmemoDecryption> _decrypt({
    required String senderJid,
    required LegacyOmemoEnvelope envelope,
  }) async {
    final sender = LegacyOmemoDeviceAddress(
      jid: senderJid,
      deviceId: envelope.senderDeviceId,
    );
    final candidates = envelope.keys
        .where((key) => key.recipientDeviceId == deviceId)
        .toList(growable: false);
    if (candidates.isEmpty) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.notEncryptedForDevice,
        address: sender,
      );
    }

    _LegacyOmemoUnwrappedKey? unwrapped;
    LegacyOmemoException? sessionFailure;
    LegacyOmemoException? duplicate;
    for (final candidate in candidates) {
      try {
        unwrapped = await _tryDecryptKey(
          sender: sender,
          encryptedKey: candidate,
        );
        if (unwrapped != null) break;
      } on LegacyOmemoException catch (error) {
        if (error.failure == LegacyOmemoFailure.sessionRepairRequired) {
          sessionFailure = error;
        } else if (error.failure == LegacyOmemoFailure.duplicateMessage) {
          duplicate = error;
        } else {
          rethrow;
        }
      }
    }
    if (unwrapped == null) {
      if (duplicate != null) throw duplicate;
      if (sessionFailure != null) throw sessionFailure;
      throw LegacyOmemoException(
        LegacyOmemoFailure.decryptionFailed,
        address: sender,
      );
    }

    final trust = await _signalStore.ensureTrust(sender, unwrapped.identity);
    if (trust.level == LegacyOmemoTrustLevel.compromised) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.compromisedDevice,
        address: sender,
      );
    }
    if (envelope._payload == null) {
      return LegacyOmemoDecryption.keyTransport(
        sender: sender,
        fingerprint: unwrapped.identity.getFingerprint(),
        trust: trust,
        consumedPreKeyId: unwrapped.consumedPreKeyId,
      );
    }
    if (unwrapped.keyMaterial.length !=
        LegacyOmemoCodec.contentKeyLength +
            LegacyOmemoCodec.authenticationTagLength) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.decryptionFailed,
        address: sender,
      );
    }

    final plaintext = await _decryptPayload(envelope, unwrapped.keyMaterial);
    return LegacyOmemoDecryption.message(
      sender: sender,
      fingerprint: unwrapped.identity.getFingerprint(),
      trust: trust,
      plaintext: plaintext,
      consumedPreKeyId: unwrapped.consumedPreKeyId,
    );
  }

  Future<String> _decryptPayload(
    LegacyOmemoEnvelope envelope,
    Uint8List keyMaterial,
  ) async {
    if (keyMaterial.length !=
            LegacyOmemoCodec.contentKeyLength +
                LegacyOmemoCodec.authenticationTagLength ||
        envelope._payload == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }
    final contentKey = keyMaterial.sublist(
      0,
      LegacyOmemoCodec.contentKeyLength,
    );
    final authenticationTag = keyMaterial.sublist(
      LegacyOmemoCodec.contentKeyLength,
    );
    try {
      final payloadCipher = envelope._iv.length == LegacyOmemoCodec.ivLength
          ? _payloadCipher
          : cryptography.AesGcm.with128bits(nonceLength: envelope._iv.length);
      final cleartext = await payloadCipher.decrypt(
        cryptography.SecretBox(
          envelope._payload,
          nonce: envelope._iv,
          mac: cryptography.Mac(authenticationTag),
        ),
        secretKey: cryptography.SecretKey(contentKey),
      );
      return utf8.decode(cleartext);
    } on cryptography.SecretBoxAuthenticationError catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.decryptionFailed,
        cause: error,
      );
    } on FormatException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.decryptionFailed,
        cause: error,
      );
    }
  }

  Future<_LegacyOmemoUnwrappedKey?> _tryDecryptKey({
    required LegacyOmemoDeviceAddress sender,
    required LegacyOmemoEncryptedKey encryptedKey,
  }) async {
    try {
      final cipher = signal.SessionCipher.fromStore(
        _signalStore,
        sender.signalAddress,
      );
      if (encryptedKey.preKey) {
        if (encryptedKey._data.isEmpty ||
            encryptedKey._data.first >> 4 !=
                signal.CiphertextMessage.currentVersion) {
          return null;
        }
        late final signal.PreKeySignalMessage message;
        try {
          final encoded = signal_proto.PreKeySignalMessage.fromBuffer(
            encryptedKey._data.sublist(1),
          );
          if (encoded.message.length <= 1 + signal.SignalMessage.macLength) {
            return null;
          }
          message = signal.PreKeySignalMessage(encryptedKey._data);
        } on protobuf.InvalidProtocolBufferException {
          return null;
        }
        final preKeyId = message.getPreKeyId();
        if (!preKeyId.isPresent) return null;
        _validateLegacyOmemoAgreementKey(message.getBaseKey().serialize());
        _validateLegacyOmemoAgreementKey(message.getIdentityKey().serialize());
        _validateLegacyOmemoSignalMessage(message.getWhisperMessage());
        final session = await _signalStore.loadSession(sender.signalAddress);
        if (!session.hasSessionState(
          message.getMessageVersion(),
          message.getBaseKey().serialize(),
        )) {
          await _signalStore.loadSignedPreKey(message.getSignedPreKeyId());
          await _signalStore.loadPreKey(preKeyId.value);
        }
        final identity = message.getIdentityKey();
        final storedIdentity = await _signalStore.getIdentity(
          sender.signalAddress,
        );
        if (storedIdentity != null && storedIdentity != identity) return null;
        final storedTrust = await _store.loadTrust(
          address: sender,
          fingerprint: identity.getFingerprint(),
        );
        if (storedTrust?.level == LegacyOmemoTrustLevel.compromised) {
          throw LegacyOmemoException(
            LegacyOmemoFailure.compromisedDevice,
            address: sender,
          );
        }
        return _LegacyOmemoUnwrappedKey(
          keyMaterial: await cipher.decrypt(message),
          identity: identity,
          consumedPreKeyId: preKeyId.value,
        );
      }

      if (encryptedKey._data.length <= 1 + signal.SignalMessage.macLength) {
        return null;
      }
      final message = signal.SignalMessage.fromSerialized(encryptedKey._data);
      _validateLegacyOmemoSignalMessage(message);
      if (await _signalStore.getIdentity(sender.signalAddress) == null) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.sessionRepairRequired,
          address: sender,
        );
      }
      late final Uint8List keyMaterial;
      try {
        keyMaterial = await cipher.decryptFromSignal(message);
      } on signal_error.InvalidMessageException catch (error) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.sessionRepairRequired,
          address: sender,
          cause: error,
        );
      } on signal.NoSessionException catch (error) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.sessionRepairRequired,
          address: sender,
          cause: error,
        );
      }
      final session = await _signalStore.loadSession(sender.signalAddress);
      final identity = session.sessionState.getRemoteIdentityKey();
      if (identity == null) {
        throw LegacyOmemoException(
          LegacyOmemoFailure.decryptionFailed,
          address: sender,
        );
      }
      return _LegacyOmemoUnwrappedKey(
        keyMaterial: keyMaterial,
        identity: identity,
        consumedPreKeyId: null,
      );
    } on signal_error.InvalidMessageException {
      return null;
    } on signal.InvalidKeyException {
      return null;
    } on signal.LegacyMessageException {
      return null;
    } on signal.DuplicateMessageException catch (error) {
      throw LegacyOmemoException(
        LegacyOmemoFailure.duplicateMessage,
        address: sender,
        cause: error,
      );
    } on signal.InvalidKeyIdException {
      return null;
    } on signal.UntrustedIdentityException {
      return null;
    } on signal.NoSessionException {
      return null;
    } on ArgumentError catch (error) {
      if (error.runtimeType != ArgumentError ||
          error.message != 'Invalid or corrupted pad block') {
        rethrow;
      }
      return null;
    }
  }
}

final class _LegacyOmemoUnwrappedKey {
  _LegacyOmemoUnwrappedKey({
    required Uint8List keyMaterial,
    required this.identity,
    required this.consumedPreKeyId,
  }) : keyMaterial = _copyLegacyOmemoBytes(keyMaterial);

  final Uint8List keyMaterial;
  final signal.IdentityKey identity;
  final int? consumedPreKeyId;
}

final class _LegacyOmemoAccountQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() operation) {
    final previous = _tail;
    final completed = Completer<void>();
    _tail = completed.future;
    return () async {
      try {
        await previous;
        return await operation();
      } finally {
        completed.complete();
      }
    }();
  }
}

final class _LegacyOmemoSignalStore implements signal.SignalProtocolStore {
  _LegacyOmemoSignalStore({
    required LegacyOmemoLocalDevice localDevice,
    required LegacyOmemoAccountStore store,
  }) : _localDevice = localDevice,
       _store = store;

  final LegacyOmemoLocalDevice _localDevice;
  final LegacyOmemoAccountStore _store;

  LegacyOmemoDeviceAddress _address(signal.SignalProtocolAddress address) =>
      LegacyOmemoDeviceAddress(
        jid: address.getName(),
        deviceId: address.getDeviceId(),
      );

  @override
  Future<signal.IdentityKeyPair> getIdentityKeyPair() async =>
      signal.IdentityKeyPair.fromSerialized(_localDevice.identityKeyPair);

  @override
  Future<int> getLocalRegistrationId() async => _localDevice.registrationId;

  Future<LegacyOmemoTrust> ensureTrust(
    LegacyOmemoDeviceAddress address,
    signal.IdentityKey identity,
  ) async {
    final fingerprint = identity.getFingerprint();
    final existing = await _store.loadTrust(
      address: address,
      fingerprint: fingerprint,
    );
    if (existing != null) {
      return existing;
    }
    final peerTrusts = await _store.loadTrusts(address.jid);
    final deviceList = await _store.loadDeviceList(address.jid);
    final trust = LegacyOmemoTrust(
      address: address,
      fingerprint: fingerprint,
      level: peerTrusts.any((candidate) => candidate.level.isVerified)
          ? LegacyOmemoTrustLevel.undecided
          : LegacyOmemoTrustLevel.trusted,
      active: deviceList?.deviceIds.contains(address.deviceId) ?? false,
    );
    await _store.saveTrust(trust);
    return trust;
  }

  @override
  Future<bool> saveIdentity(
    signal.SignalProtocolAddress address,
    signal.IdentityKey? identityKey,
  ) async {
    if (identityKey == null) return false;
    final legacyAddress = _address(address);
    final existing = await getIdentity(address);
    if (existing != null &&
        existing.getFingerprint() != identityKey.getFingerprint()) {
      final oldTrust = await _store.loadTrust(
        address: legacyAddress,
        fingerprint: existing.getFingerprint(),
      );
      if (oldTrust != null && oldTrust.active) {
        await _store.saveTrust(oldTrust.copyWith(active: false));
      }
    }
    await _store.saveRemoteIdentity(legacyAddress, identityKey.serialize());
    await ensureTrust(legacyAddress, identityKey);
    return existing != identityKey;
  }

  @override
  Future<bool> isTrustedIdentity(
    signal.SignalProtocolAddress address,
    signal.IdentityKey? identityKey,
    signal.Direction direction,
  ) async => true;

  @override
  Future<signal.IdentityKey?> getIdentity(
    signal.SignalProtocolAddress address,
  ) async {
    final serialized = await _store.loadRemoteIdentity(_address(address));
    return serialized == null
        ? null
        : signal.IdentityKey.fromBytes(serialized, 0);
  }

  @override
  Future<signal.PreKeyRecord> loadPreKey(int preKeyId) async {
    final serialized = await _store.loadPreKey(preKeyId);
    if (serialized == null) {
      throw signal.InvalidKeyIdException('Missing pre-key $preKeyId');
    }
    return signal.PreKeyRecord.fromBuffer(serialized);
  }

  @override
  Future<void> storePreKey(int preKeyId, signal.PreKeyRecord record) =>
      _store.savePreKey(preKeyId, record.serialize());

  @override
  Future<bool> containsPreKey(int preKeyId) async =>
      await _store.loadPreKey(preKeyId) != null;

  @override
  Future<void> removePreKey(int preKeyId) => _store.removePreKey(preKeyId);

  @override
  Future<signal.SignedPreKeyRecord> loadSignedPreKey(int signedPreKeyId) async {
    final serialized = await _store.loadSignedPreKey(signedPreKeyId);
    if (serialized == null) {
      throw signal.InvalidKeyIdException(
        'Missing signed pre-key $signedPreKeyId',
      );
    }
    return signal.SignedPreKeyRecord.fromSerialized(serialized);
  }

  @override
  Future<List<signal.SignedPreKeyRecord>> loadSignedPreKeys() async {
    final ids = (await _store.loadSignedPreKeyIds()).toList()..sort();
    final records = <signal.SignedPreKeyRecord>[];
    for (final id in ids) {
      records.add(await loadSignedPreKey(id));
    }
    return records;
  }

  @override
  Future<void> storeSignedPreKey(
    int signedPreKeyId,
    signal.SignedPreKeyRecord record,
  ) => _store.saveSignedPreKey(signedPreKeyId, record.serialize());

  @override
  Future<bool> containsSignedPreKey(int signedPreKeyId) async =>
      await _store.loadSignedPreKey(signedPreKeyId) != null;

  @override
  Future<void> removeSignedPreKey(int signedPreKeyId) =>
      _store.removeSignedPreKey(signedPreKeyId);

  @override
  Future<signal.SessionRecord> loadSession(
    signal.SignalProtocolAddress address,
  ) async {
    final serialized = await _store.loadSession(_address(address));
    return serialized == null
        ? signal.SessionRecord()
        : signal.SessionRecord.fromSerialized(serialized);
  }

  @override
  Future<List<int>> getSubDeviceSessions(String name) async =>
      (await _store.loadSessionDeviceIds(
        _normalizedLegacyOmemoBareJid(name),
      )).toList()..sort();

  @override
  Future<void> storeSession(
    signal.SignalProtocolAddress address,
    signal.SessionRecord record,
  ) => _store.saveSession(_address(address), record.serialize());

  @override
  Future<bool> containsSession(signal.SignalProtocolAddress address) async =>
      await _store.loadSession(_address(address)) != null;

  @override
  Future<void> deleteSession(signal.SignalProtocolAddress address) =>
      _store.removeSession(_address(address));

  @override
  Future<void> deleteAllSessions(String name) =>
      _store.removeSessions(_normalizedLegacyOmemoBareJid(name));
}

String _normalizedLegacyOmemoBareJid(String jid) {
  final bareJid = validatedBareAddress(jid);
  final normalizedJid = normalizedAddressKey(bareJid);
  if (normalizedJid == null) {
    throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
  }
  return normalizedJid;
}
