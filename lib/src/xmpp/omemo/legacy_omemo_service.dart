// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

OmemoFingerprint legacyOmemoCurrentFingerprint(LegacyOmemoEngine engine) =>
    OmemoFingerprint(
      jid: engine.accountJid,
      fingerprint: engine.ownFingerprint,
      deviceID: engine.deviceId,
      trust: omemo.BTBVTrustState.blindTrust,
      trusted: true,
      enabled: true,
    );

OmemoFingerprint legacyOmemoTrustFingerprint(LegacyOmemoTrust trust) =>
    OmemoFingerprint(
      jid: trust.address.jid,
      fingerprint: trust.fingerprint,
      deviceID: trust.address.deviceId,
      trust: switch (trust.level) {
        LegacyOmemoTrustLevel.verified => omemo.BTBVTrustState.verified,
        LegacyOmemoTrustLevel.trusted => omemo.BTBVTrustState.blindTrust,
        LegacyOmemoTrustLevel.undecided ||
        LegacyOmemoTrustLevel.untrusted ||
        LegacyOmemoTrustLevel.compromised => omemo.BTBVTrustState.notTrusted,
      },
      trusted: trust.permitsEncryption,
      enabled: trust.active,
      label: trust.label,
    );

LegacyOmemoTrustLevel legacyOmemoTrustLevelFor(omemo.BTBVTrustState trust) =>
    switch (trust) {
      omemo.BTBVTrustState.notTrusted => LegacyOmemoTrustLevel.untrusted,
      omemo.BTBVTrustState.blindTrust => LegacyOmemoTrustLevel.trusted,
      omemo.BTBVTrustState.verified => LegacyOmemoTrustLevel.verified,
    };

Future<List<OmemoFingerprint>> legacyOmemoFingerprints({
  required LegacyOmemoEngine engine,
  required String jid,
}) async {
  final normalizedJid = normalizedBareAddressValue(jid);
  if (normalizedJid == null) {
    throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
  }
  final fingerprints = (await engine.trustsFor(normalizedJid))
      .where(
        (trust) =>
            trust.address != engine.ownAddress ||
            trust.fingerprint != engine.ownFingerprint,
      )
      .map(legacyOmemoTrustFingerprint)
      .toList(growable: true);
  if (sameBareAddress(normalizedJid, engine.accountJid)) {
    fingerprints.add(legacyOmemoCurrentFingerprint(engine));
  }
  fingerprints.sort((left, right) => left.deviceID.compareTo(right.deviceID));
  return fingerprints;
}

mixin OmemoService on XmppBase, MucService {
  final Map<
    ({String principalJid, String accountJid}),
    Future<LegacyOmemoEngine>
  >
  _legacyOmemoEngines =
      <({String principalJid, String accountJid}), Future<LegacyOmemoEngine>>{};
  LegacyOmemoManager? _legacyOmemoManager;

  void _prepareLegacyOmemoManager() {
    _legacyOmemoManager = LegacyOmemoManager(
      fallbackBody: localizations.omemoFallbackBody,
      isMucJid: _isLegacyOmemoMucJid,
      canAutomaticallyRepair: _canAutomaticallyRepairLegacyOmemo,
    );
  }

  bool _isLegacyOmemoMucJid(String jid) =>
      roomStateFor(jid) != null || _isMucChatJid(jid);

  Future<bool> _canAutomaticallyRepairLegacyOmemo(
    String accountJid,
    String peerJid,
  ) async {
    final principalJid = myJid;
    if (principalJid == null) return false;
    if (accountJid == peerJid) return true;
    final db = await owner.database;
    if (accountJid == principalJid && await db.getRosterItem(peerJid) != null) {
      return true;
    }
    return db.hasSentXmppMessage(accountJid: accountJid, peerJid: peerJid);
  }

  Future<LegacyOmemoEngine> _legacyOmemoEngineFor({
    required String principalJid,
    required String accountJid,
  }) async {
    final normalizedPrincipalJid = _normalizedLegacyOmemoManagerJid(
      principalJid,
    );
    final normalizedAccountJid = _normalizedLegacyOmemoManagerJid(accountJid);
    final key = (
      principalJid: normalizedPrincipalJid,
      accountJid: normalizedAccountJid,
    );
    final existing = _legacyOmemoEngines[key];
    if (existing != null) return existing;

    final pending = _openLegacyOmemoEngine(
      principalJid: normalizedPrincipalJid,
      accountJid: normalizedAccountJid,
    );
    _legacyOmemoEngines[key] = pending;
    try {
      return await pending;
    } on Exception {
      if (identical(_legacyOmemoEngines[key], pending)) {
        _legacyOmemoEngines.remove(key);
      }
      rethrow;
    }
  }

  Future<LegacyOmemoEngine> _openLegacyOmemoEngine({
    required String principalJid,
    required String accountJid,
  }) async {
    emitOmemoActivity(
      mox.OmemoActivityEvent(
        operation: mox.OmemoActivityOperation.initializeRuntime,
        stage: mox.OmemoActivityStage.start,
        jid: accountJid,
      ),
      accountJid: accountJid,
    );
    LegacyOmemoException? failure;
    try {
      final database = await owner.database;
      final engine = await LegacyOmemoEngine.open(
        accountJid: accountJid,
        store: LegacyOmemoJsonStore(
          accountJid: accountJid,
          loadState: () => database.loadLegacyOmemoState(
            principalJid: principalJid,
            accountJid: accountJid,
          ),
          saveState: (stateJson) => database.saveLegacyOmemoState(
            principalJid: principalJid,
            accountJid: accountJid,
            stateJson: stateJson,
          ),
        ),
      );
      return engine;
    } on LegacyOmemoException catch (error) {
      failure = error;
      rethrow;
    } finally {
      emitOmemoActivity(
        mox.OmemoActivityEvent(
          operation: mox.OmemoActivityOperation.initializeRuntime,
          stage: mox.OmemoActivityStage.end,
          jid: accountJid,
          error: failure,
        ),
        accountJid: accountJid,
      );
    }
  }

  Future<LegacyOmemoEngine> _principalLegacyOmemoEngine() async {
    final accountJid = myJid;
    if (accountJid == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    return _legacyOmemoEngineFor(
      principalJid: accountJid,
      accountJid: accountJid,
    );
  }

  Future<void> _initializePrincipalLegacyOmemo() async {
    final manager = _legacyOmemoManager;
    if (manager == null) return;
    manager.initialize(await _principalLegacyOmemoEngine());
  }

  Future<List<mox.XmppManagerBase>> buildLegacyOmemoManagersForAccount(
    String principalJid,
    String accountJid,
  ) async {
    final engine = await _legacyOmemoEngineFor(
      principalJid: principalJid,
      accountJid: accountJid,
    );
    await engine.cancelOwnDeviceRetirement();
    return <mox.XmppManagerBase>[
      LegacyOmemoManager(
        engine: engine,
        fallbackBody: localizations.omemoFallbackBody,
        isMucJid: (_) => false,
        canAutomaticallyRepair: _canAutomaticallyRepairLegacyOmemo,
      ),
    ];
  }

  void releaseLegacyOmemoEngineForAccount({
    required String principalJid,
    required String accountJid,
  }) {
    _legacyOmemoEngines.remove((
      principalJid: _normalizedLegacyOmemoManagerJid(principalJid),
      accountJid: _normalizedLegacyOmemoManagerJid(accountJid),
    ));
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: LegacyOmemoManager.managerId,
        priority: 2,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
        },
        operationName: 'OmemoService.ensureOwnDevicePublished',
        run: () async {
          final legacyOmemoManager = _legacyOmemoManager;
          if (legacyOmemoManager?.isInitialized ?? false) {
            await legacyOmemoManager!.ensureOwnDevicePublished();
          }
        },
      ),
    );
    manager.registerHandler<mox.StanzaSendingCancelledEvent>((event) async {
      final stanzaId = event.data.stanza.id;
      final error = event.data.encryptionError;
      if (stanzaId == null || error is! LegacyOmemoException) return;
      final accountJid = myJid;
      if (accountJid == null) return;
      await _dbOp<XmppDatabase>((db) async {
        final message = await db.getMessageByAccountStanzaId(
          accountJid: accountJid,
          stanzaId: stanzaId,
        );
        if (message == null) return;
        await db.saveMessageError(
          chatId: message.chatId,
          error: MessageError.fromOmemo(error),
          messageId: message.stanzaID,
        );
      });
    });
  }

  @override
  List<mox.XmppManagerBase> get featureManagers {
    final managers = super.featureManagers;
    final manager = _legacyOmemoManager;
    if (manager != null) managers.add(manager);
    return managers;
  }

  Future<Chat> _encryptionChat(String chatId) async {
    final db = await owner.database;
    final chat = await db.getChat(chatId);
    if (myJid == null ||
        chat == null ||
        chat.type != ChatType.chat ||
        !chat.defaultTransport.isXmpp ||
        chat.accountJid == null ||
        chat.peerJid == null ||
        normalizedBareAddressValue(chat.accountJid) != chat.accountJid ||
        normalizedBareAddressValue(chat.peerJid) != chat.peerJid) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    return chat;
  }

  Stream<LegacyOmemoDevices> encryptionDevicesStream(String chatId) async* {
    final chat = await _encryptionChat(chatId);
    final principal = myJid;
    if (principal == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final db = await owner.database;
    yield* db
        .watchLegacyOmemoState(
          principalJid: principal,
          accountJid: chat.accountJid!,
        )
        .map(
          (json) => LegacyOmemoJsonStore.readDevices(
            accountJid: chat.accountJid!,
            peerJid: chat.peerJid!,
            stateJson: json,
          ),
        )
        .distinct();
  }

  Stream<XmppOperationEvent> encryptionRepairsStream(String chatId) async* {
    final chat = await _encryptionChat(chatId);
    yield* owner.xmppOperationStream.where(
      (event) =>
          event.kind == XmppOperationKind.omemoSessionRepair &&
          event.accountJid == chat.accountJid &&
          (event.trackingTarget?.jid == chat.peerJid ||
              event.trackingTarget?.jid == chat.accountJid),
    );
  }

  Future<T> _withChatEncryption<T>(
    String chatId,
    Future<T> Function(LegacyOmemoManager manager, Chat chat) action,
  ) async {
    final chat = await _encryptionChat(chatId);
    final messageService = owner;
    if (messageService is! MessageService) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final _XmppChatSendContext context;
    try {
      context = await messageService._resolveXmppChatSendContext(chatId);
    } on XmppMessageException {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
    final manager = context.connection.getManager<LegacyOmemoManager>();
    if (manager == null || !manager.isInitialized) {
      throw const LegacyOmemoException(LegacyOmemoFailure.pepUnavailable);
    }
    return action(manager, chat);
  }

  Future<void> refreshEncryptionDevices(String chatId) => _withChatEncryption(
    chatId,
    (manager, chat) => manager.refreshTrust(chat.peerJid!, refresh: true),
  );

  void _requireEncryptionDevice(Chat chat, LegacyOmemoDeviceAddress address) {
    if (address.jid != chat.accountJid && address.jid != chat.peerJid) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
  }

  Future<void> updateEncryptionTrust({
    required String chatId,
    required LegacyOmemoTrust device,
    required LegacyOmemoTrustLevel level,
  }) => _withChatEncryption(chatId, (manager, chat) {
    _requireEncryptionDevice(chat, device.address);
    return manager.setTrust(
      address: device.address,
      expectedFingerprint: device.fingerprint,
      level: level,
    );
  });

  Future<void> updateEncryptionDeviceLabel({
    required String chatId,
    required LegacyOmemoTrust device,
    required String label,
  }) => _withChatEncryption(chatId, (manager, chat) {
    _requireEncryptionDevice(chat, device.address);
    return manager.setLabel(
      address: device.address,
      expectedFingerprint: device.fingerprint,
      label: label,
    );
  });

  Future<void> repairEncryptionDevice({
    required String chatId,
    required LegacyOmemoTrust device,
  }) => _withChatEncryption(chatId, (manager, chat) {
    _requireEncryptionDevice(chat, device.address);
    return manager.repairSession(
      device.address,
      expectedFingerprint: device.fingerprint,
    );
  });

  Future<void> repairMessageEncryption({
    required String chatId,
    required String messageId,
  }) => _withChatEncryption(chatId, (manager, chat) async {
    final db = await owner.database;
    final message = await db.getMessageByAccountStanzaId(
      accountJid: chat.accountJid!,
      stanzaId: messageId,
    );
    if (message == null ||
        message.chatId != chatId ||
        message.error != MessageError.omemoSessionRepairRequired ||
        message.deviceID == null) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    final address = LegacyOmemoDeviceAddress(
      jid: message.senderJid,
      deviceId: message.deviceID!,
    );
    _requireEncryptionDevice(chat, address);
    final trust = await manager.engine.trustFor(address);
    await manager.repairSession(
      address,
      expectedFingerprint: trust?.fingerprint,
    );
  });

  Future<OmemoFingerprint?> getCurrentFingerprint() async {
    final accountJid = myJid;
    if (accountJid == null || !isDatabaseReady) return null;
    final engine = await _principalLegacyOmemoEngine();
    return legacyOmemoCurrentFingerprint(engine);
  }

  Future<List<OmemoFingerprint>> getFingerprints({required String jid}) async {
    final engine = await _principalLegacyOmemoEngine();
    return legacyOmemoFingerprints(engine: engine, jid: jid);
  }

  Future<void> populateTrustCache({required String jid}) async {
    if (connectionState != ConnectionState.connected) return;
    final manager = _legacyOmemoManager;
    if (manager == null || !manager.isInitialized) return;
    await manager.refreshTrust(jid);
  }

  Future<void> setDeviceTrust({
    required String jid,
    required int device,
    required String expectedFingerprint,
    required omemo.BTBVTrustState trust,
  }) async {
    final manager = _legacyOmemoManager;
    if (manager == null || !manager.isInitialized) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    await manager.setTrust(
      address: LegacyOmemoDeviceAddress(jid: jid, deviceId: device),
      expectedFingerprint: expectedFingerprint,
      level: legacyOmemoTrustLevelFor(trust),
    );
  }

  Future<void> labelFingerprint({
    required String jid,
    required int device,
    required String expectedFingerprint,
    String? label,
  }) async {
    final engine = await _principalLegacyOmemoEngine();
    await engine.setLabel(
      address: LegacyOmemoDeviceAddress(jid: jid, deviceId: device),
      expectedFingerprint: expectedFingerprint,
      label: label,
    );
  }

  Future<void> regenerateDevice() async {
    final manager = _legacyOmemoManager;
    if (manager == null || !manager.isInitialized) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    await manager.regenerateDevice();
  }

  Future<void> recreateSessions({required String jid}) async {
    if (connectionState != ConnectionState.connected) return;
    final manager = _legacyOmemoManager;
    if (manager == null || !manager.isInitialized) return;
    await manager.removeSessions(jid);
    await manager.prepareSessions(jid);
  }

  @override
  Future<void> _reset() async {
    await super._reset();
    _legacyOmemoManager = null;
    _legacyOmemoEngines.clear();
  }
}
