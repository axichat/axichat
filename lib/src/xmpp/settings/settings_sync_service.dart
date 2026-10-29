// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

const String _settingsSyncSourceKeyName = 'settings_sync_source_id';
const String _settingsSyncSnapshotPayloadKeyName =
    'settings_sync_snapshot_payload';
const String _settingsSyncSnapshotUpdatedAtKeyName =
    'settings_sync_snapshot_updated_at';
const String _settingsSyncSnapshotSourceIdKeyName =
    'settings_sync_snapshot_source_id';
const String _settingsSyncSnapshotBootstrapOperationName =
    'SettingsSyncService.syncSettingsSnapshotOnNegotiations';

final _settingsSyncSourceKey = XmppStateStore.registerKey(
  _settingsSyncSourceKeyName,
);
final _settingsSyncSnapshotPayloadKey = XmppStateStore.registerKey(
  _settingsSyncSnapshotPayloadKeyName,
);
final _settingsSyncSnapshotUpdatedAtKey = XmppStateStore.registerKey(
  _settingsSyncSnapshotUpdatedAtKeyName,
);
final _settingsSyncSnapshotSourceIdKey = XmppStateStore.registerKey(
  _settingsSyncSnapshotSourceIdKeyName,
);

mixin SettingsSyncService on XmppBase, BaseStreamService {
  String? _settingsDeviceSourceId;
  String? _settingsSyncAccountJid;
  SettingsSyncState? _settingsSyncState;
  bool _settingsSyncServerSnapshotWasEmpty = false;
  AsyncQueue _settingsSyncOperations = AsyncQueue();
  StreamController<
    ({
      String accountJid,
      Map<String, dynamic> current,
      Map<String, dynamic> pendingPatch,
    })
  >
  _settingsSyncUpdateController = StreamController.broadcast();

  SettingsPubSubManager? get _settingsManager =>
      _connection.getManager<SettingsPubSubManager>();

  @override
  Stream<
    ({
      String accountJid,
      Map<String, dynamic> current,
      Map<String, dynamic> pendingPatch,
    })
  >
  get settingsSyncUpdateStream => _settingsSyncUpdateController.stream;

  @override
  Future<void> seedSettingsSyncSnapshot(
    Map<String, dynamic> settings, {
    required Map<String, dynamic> pendingPatch,
  }) async {
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null || !sameBareAddress(myJid, accountJid)) {
      throw XmppAbortedException();
    }
    final seeded = SettingsSyncState(
      current: Map<String, dynamic>.unmodifiable(settings),
      pendingPatch: Map<String, dynamic>.unmodifiable(pendingPatch),
    );
    final existing = _settingsSyncAccountJid == accountJid
        ? _settingsSyncState
        : null;
    var state = existing == null ? seeded : seeded.reconcile(existing.current);
    if (existing != null && _settingsSyncServerSnapshotWasEmpty) {
      state = SettingsSyncState(
        current: seeded.current,
        pendingPatch: seeded.current,
      );
    }
    _settingsSyncAccountJid = accountJid;
    _settingsSyncState = state;
    await _deleteLegacySettingsSnapshots();
    _emitSettingsSyncState();
    if (existing != null && state.hasPendingPatch) {
      _scheduleSettingsPublication(accountJid);
    }
  }

  @override
  Future<bool> applySettingsSyncPatch(Map<String, dynamic> patch) =>
      _applySettingsSyncPatch(patch, waitForConfirmation: false);

  @override
  Future<bool> applySettingsSyncPatchAndWait(Map<String, dynamic> patch) =>
      _applySettingsSyncPatch(patch, waitForConfirmation: true);

  Future<bool> _applySettingsSyncPatch(
    Map<String, dynamic> patch, {
    required bool waitForConfirmation,
  }) async {
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null ||
        patch.isEmpty ||
        !sameBareAddress(myJid, accountJid) ||
        _settingsSyncAccountJid != accountJid) {
      return false;
    }
    final state = _settingsSyncState;
    if (state == null) {
      return false;
    }
    _settingsSyncState = state.applyLocalPatch(patch);
    _emitSettingsSyncState();
    final publication = _scheduleSettingsPublication(accountJid);
    if (waitForConfirmation) {
      return _waitForSettingsConfirmation(
        settingsSyncUpdateStream.map((update) {
          if (update.accountJid != accountJid ||
              !sameBareAddress(myJid, accountJid)) {
            return false;
          }
          return SettingsSyncState(
                current: update.current,
                pendingPatch: update.pendingPatch,
              ).confirmsPatch(patch)
              ? true
              : null;
        }),
        publication: publication?.then(
          (published) =>
              published &&
              sameBareAddress(myJid, accountJid) &&
              _settingsSyncAccountJid == accountJid &&
              _settingsSyncState?.confirmsPatch(patch) == true,
        ),
      );
    }
    return true;
  }

  Future<bool>? _scheduleSettingsPublication(String accountJid) {
    if (!protocolActionsReady) return null;
    final publication = _settingsSyncOperations.run(() async {
      if (!protocolActionsReady || !sameBareAddress(myJid, accountJid)) {
        return false;
      }
      return _publishCurrentSettingsState(accountJid: accountJid);
    });
    unawaited(
      fireAndForget(() async {
        await publication;
      }, operationName: 'SettingsSyncService.publishPendingSettings'),
    );
    return publication;
  }

  Future<bool> syncSettingsSnapshot() =>
      _settingsSyncOperations.run(_syncSettingsSnapshot);

  Future<bool> _syncSettingsSnapshot() async {
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null) {
      return false;
    }
    try {
      if (!sameBareAddress(myJid, accountJid)) {
        return false;
      }
      final support = await refreshPubSubSupport();
      if (!sameBareAddress(myJid, accountJid)) {
        return false;
      }
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'settings sync',
      );
      if (!decision.isAllowed) {
        return true;
      }
      final manager = _settingsManager;
      if (manager == null) {
        return true;
      }
      await manager.ensureNode();
      await manager.subscribe();
      return await _reconcileSettingsSyncServerSnapshot(
        manager,
        accountJid: accountJid,
      );
    } on XmppAbortedException {
      return false;
    }
  }

  Future<bool> _reconcileSettingsSyncServerSnapshot(
    SettingsPubSubManager manager, {
    required String accountJid,
  }) async {
    if (!sameBareAddress(myJid, accountJid)) {
      return false;
    }
    final snapshot = await manager.fetchAllWithStatus();
    if (!snapshot.isSuccess || !sameBareAddress(myJid, accountJid)) {
      return false;
    }
    if (snapshot.items.isEmpty && !snapshot.isComplete) {
      return true;
    }
    final serverSnapshotWasEmpty = snapshot.items.isEmpty;
    final serverSettings = serverSnapshotWasEmpty
        ? const <String, dynamic>{}
        : snapshot.items.last.settings;
    final existing = _settingsSyncAccountJid == accountJid
        ? _settingsSyncState
        : null;
    final state = serverSnapshotWasEmpty
        ? SettingsSyncState(
            current: existing?.current ?? const <String, dynamic>{},
            pendingPatch: existing?.current ?? const <String, dynamic>{},
          )
        : (existing ??
                  const SettingsSyncState(
                    current: <String, dynamic>{},
                    pendingPatch: <String, dynamic>{},
                  ))
              .reconcile(serverSettings);
    _settingsSyncServerSnapshotWasEmpty = serverSnapshotWasEmpty;
    _settingsSyncAccountJid = accountJid;
    _settingsSyncState = state;
    _emitSettingsSyncState();
    if (!sameBareAddress(myJid, accountJid)) {
      return false;
    }
    if (!state.hasPendingPatch) {
      return true;
    }
    return _publishCurrentSettingsState(
      accountJid: accountJid,
      managerOverride: manager,
    );
  }

  Future<bool> _publishCurrentSettingsState({
    required String accountJid,
    SettingsPubSubManager? managerOverride,
  }) async {
    if (!sameBareAddress(myJid, accountJid) ||
        _settingsSyncAccountJid != accountJid) {
      return false;
    }
    final state = _settingsSyncState;
    if (state == null) {
      return false;
    }
    if (!state.hasPendingPatch) {
      return true;
    }
    final manager = switch (managerOverride) {
      final manager? => manager,
      null => _settingsManager,
    };
    if (manager == null) {
      return false;
    }
    final sentCurrent = state.current;
    final sourceId = await _ensureSettingsDeviceSourceId();
    if (!sameBareAddress(myJid, accountJid)) {
      return false;
    }
    final payload = SettingsSyncPayload(
      settings: sentCurrent,
      updatedAt: DateTime.timestamp().toUtc(),
      sourceId: sourceId,
    );
    try {
      await manager.ensureNode();
      if (!sameBareAddress(myJid, accountJid)) {
        return false;
      }
      final published = await manager.publishSettings(payload);
      if (!published || !sameBareAddress(myJid, accountJid)) {
        return false;
      }
      _settingsSyncServerSnapshotWasEmpty = false;
      final latest = _settingsSyncState;
      if (latest == null || _settingsSyncAccountJid != accountJid) {
        return false;
      }
      _settingsSyncState = latest.acknowledge(sentCurrent);
      _emitSettingsSyncState();
      return true;
    } on XmppAbortedException {
      return false;
    }
  }

  void _emitSettingsSyncState() {
    final accountJid = _settingsSyncAccountJid;
    final state = _settingsSyncState;
    if (accountJid == null || state == null) return;
    _settingsSyncUpdateController.add((
      accountJid: accountJid,
      current: state.current,
      pendingPatch: state.pendingPatch,
    ));
  }

  Future<void> _deleteLegacySettingsSnapshots() async {
    if (!isStateStoreReady || myJid == null) {
      return;
    }
    await _dbOp<XmppStateStore>((store) async {
      await store.delete(key: _settingsSyncSnapshotPayloadKey);
      await store.delete(key: _settingsSyncSnapshotUpdatedAtKey);
      await store.delete(key: _settingsSyncSnapshotSourceIdKey);
    });
  }

  Future<String> _ensureSettingsDeviceSourceId() async {
    final existing = _settingsDeviceSourceId?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    if (isStateStoreReady && myJid != null) {
      final stored = await _dbOpReturning<XmppStateStore, String?>((store) {
        final value = store
            .read(key: _settingsSyncSourceKey)
            ?.toString()
            .trim();
        if (value == null || value.isEmpty) {
          return null;
        }
        return clampUtf8Value(value, maxBytes: settingsSyncSourceIdMaxBytes);
      });
      if (stored != null && stored.isNotEmpty) {
        _settingsDeviceSourceId = stored;
        return stored;
      }
    }
    final generated = const Uuid().v4();
    _settingsDeviceSourceId = generated;
    if (isStateStoreReady && myJid != null) {
      await _dbOp<XmppStateStore>(
        (store) => store.write(key: _settingsSyncSourceKey, value: generated),
      );
    }
    return generated;
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _settingsSyncSnapshotBootstrapOperationName,
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _settingsSyncSnapshotBootstrapOperationName,
        run: () async {
          if (!await syncSettingsSnapshot()) {
            throw XmppSyncIncompleteException();
          }
        },
      ),
    );
    manager
      ..registerHandler<SettingsSyncUpdatedEvent>((_) async {
        await _settingsSyncOperations.run(() async {
          final settingsManager = _settingsManager;
          final accountJid = myJid;
          if (settingsManager != null && accountJid != null) {
            await _reconcileSettingsSyncServerSnapshot(
              settingsManager,
              accountJid: accountJid,
            );
          }
        });
      })
      ..registerHandler<SettingsSyncRetractedEvent>((_) async {
        await _settingsSyncOperations.run(() async {
          final settingsManager = _settingsManager;
          final accountJid = myJid;
          if (settingsManager != null && accountJid != null) {
            await _reconcileSettingsSyncServerSnapshot(
              settingsManager,
              accountJid: accountJid,
            );
          }
        });
      });
  }

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => <mox.XmppManagerBase>[
    ...super.pubSubFeatureManagers,
    SettingsPubSubManager(),
  ];

  @override
  List<String> get discoFeatures => <String>[
    ...super.discoFeatures,
    settingsNotifyFeature,
  ];

  @override
  Future<void> _reset() async {
    _settingsDeviceSourceId = null;
    _settingsSyncAccountJid = null;
    _settingsSyncState = null;
    _settingsSyncServerSnapshotWasEmpty = false;
    await _settingsSyncUpdateController.close();
    _settingsSyncUpdateController = StreamController.broadcast();
    _settingsSyncOperations = AsyncQueue();
    await super._reset();
  }
}
