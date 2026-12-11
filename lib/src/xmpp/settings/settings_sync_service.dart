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
    if (_settingsSyncAccountJid != accountJid || _settingsSyncState == null) {
      _settingsSyncState = SettingsSyncState(
        current: Map.unmodifiable({
          for (final field in settings.entries)
            if (!pendingPatch.containsKey(field.key)) field.key: field.value,
        }),
        pendingPatch: const {},
      );
      _settingsSyncAccountJid = accountJid;
    }
    await _deleteLegacySettingsSnapshots();
    _emitSettingsSyncState();
  }

  @override
  Future<bool> applySettingsSyncPatchAndWait(Map<String, dynamic> patch) {
    final epoch = lifecycleEpoch;
    final streamEpoch = _bootstrapOperationEpoch;
    final accountJid = myJid;
    if (!protocolActionsReady || accountJid == null || patch.isEmpty) {
      return Future.value(false);
    }
    return _settingsSyncOperations.run(() async {
      bool ready() =>
          protocolActionsReady &&
          lifecycleEpoch == epoch &&
          streamEpoch == _bootstrapOperationEpoch &&
          sameBareAddress(myJid, accountJid);
      if (!ready()) return false;
      final manager = _settingsManager;
      if (manager == null) return false;
      try {
        final read = await manager.readCurrentSettings();
        if (!read.success || !ready()) return false;
        _applySettingsServerItem(read.item, accountJid);
        if (read.item != null && _settingsSyncState!.confirmsPatch(patch)) {
          return true;
        }
        if (!manager.nodeSession.nodeReady) {
          await manager
              .ensureNode(emitOperationEvents: false)
              .timeout(PubSubManager.itemRequestTimeout);
          if (!ready()) return false;
          final readAfterSetup = await manager.readCurrentSettings();
          if (!readAfterSetup.success || !ready()) return false;
          _applySettingsServerItem(readAfterSetup.item, accountJid);
          if (readAfterSetup.item != null &&
              _settingsSyncState!.confirmsPatch(patch)) {
            return true;
          }
        }
        final settings = {...?_settingsSyncState?.current, ...patch};
        final sourceId = await _ensureSettingsDeviceSourceId();
        if (!ready()) return false;
        final published = await manager.publishSettings(
          SettingsSyncPayload(
            settings: settings,
            updatedAt: DateTime.timestamp().toUtc(),
            sourceId: sourceId,
          ),
        );
        if (!published || !ready()) return false;
        _settingsSyncState = SettingsSyncState(
          current: settings,
          pendingPatch: const {},
        );
        _emitSettingsSyncState();
        return true;
      } on XmppAbortedException {
        return false;
      } on StanzaQueueOverflowException {
        return false;
      } on TimeoutException {
        return false;
      }
    });
  }

  Future<bool> syncSettingsSnapshot() {
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null || !protocolActionsReady) return Future.value(false);
    final epoch = lifecycleEpoch;
    final streamEpoch = _bootstrapOperationEpoch;
    bool isCurrent() =>
        protocolActionsReady &&
        epoch == lifecycleEpoch &&
        streamEpoch == _bootstrapOperationEpoch &&
        sameBareAddress(myJid, accountJid);
    if (!pubSubSupport.canUsePepNodes) return Future.value(true);
    final manager = _settingsManager;
    if (manager == null) return Future.value(true);
    return manager.syncOperation.run(
      visible: true,
      emit: manager.getAttributes().sendEvent,
      action: () async {
        await _ensureSettingsSubscription(manager, isCurrent);
        if (!isCurrent()) return false;
        final read = await _settingsSyncOperations.run(
          () => _reconcileSettingsSyncServerSnapshot(
            manager,
            accountJid: accountJid,
            isCurrent: isCurrent,
          ),
        );
        final subscriptionReady =
            manager.nodeSession.nodeReady &&
            manager.nodeSession.subscriptionReady;
        SafeLogging.traceRefresh(
          'settings sync subscriptionReady=$subscriptionReady readSuccess=$read',
        );
        return subscriptionReady && read && isCurrent();
      },
      succeeded: (success) => success,
    );
  }

  Future<void> _ensureSettingsSubscription(
    SettingsPubSubManager manager,
    bool Function() isCurrent,
  ) async {
    try {
      await manager
          .ensureNode(emitOperationEvents: false)
          .timeout(PubSubManager.itemRequestTimeout);
      if (!isCurrent()) return;
      await manager
          .subscribe(emitOperationEvents: false)
          .timeout(PubSubManager.itemRequestTimeout);
    } on XmppAbortedException {
      return;
    } on StanzaQueueOverflowException {
      return;
    } on TimeoutException {
      return;
    }
  }

  Future<bool> _reconcileSettingsSyncServerSnapshot(
    SettingsPubSubManager manager, {
    required String accountJid,
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return false;
    try {
      final snapshot = await manager.readCurrentSettings();
      SafeLogging.traceRefresh(
        'settings snapshot success=${snapshot.success} itemPresent=${snapshot.item != null}',
      );
      if (!snapshot.success || !isCurrent()) return false;
      _applySettingsServerItem(snapshot.item, accountJid);
      return true;
    } on XmppAbortedException {
      return false;
    } on StanzaQueueOverflowException {
      return false;
    }
  }

  Future<void> _refreshSettingsAfterNotification() async {
    final accountJid = myJid;
    final manager = _settingsManager;
    if (accountJid == null || manager == null) return;
    final epoch = lifecycleEpoch;
    final streamEpoch = _bootstrapOperationEpoch;
    await _settingsSyncOperations.run(
      () => _reconcileSettingsSyncServerSnapshot(
        manager,
        accountJid: accountJid,
        isCurrent: () =>
            protocolActionsReady &&
            epoch == lifecycleEpoch &&
            streamEpoch == _bootstrapOperationEpoch &&
            sameBareAddress(myJid, accountJid),
      ),
    );
  }

  void _applySettingsServerItem(SettingsSyncPayload? item, String accountJid) {
    if (item == null) {
      if (_settingsSyncAccountJid != accountJid) _settingsSyncState = null;
      _settingsSyncAccountJid = accountJid;
      return;
    }
    _settingsSyncAccountJid = accountJid;
    _settingsSyncState = SettingsSyncState(
      current: item.settings,
      pendingPatch: const {},
    );
    _emitSettingsSyncState();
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
      ..registerHandler<SettingsSyncUpdatedEvent>(
        (_) => _refreshSettingsAfterNotification(),
      )
      ..registerHandler<SettingsSyncRetractedEvent>(
        (_) => _refreshSettingsAfterNotification(),
      );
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
    await _settingsSyncUpdateController.close();
    _settingsSyncUpdateController = StreamController.broadcast();
    _settingsSyncOperations = AsyncQueue();
    await super._reset();
  }
}
