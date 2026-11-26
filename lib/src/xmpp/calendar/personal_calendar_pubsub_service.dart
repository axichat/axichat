// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

const String _personalCalendarSnapshotSourceKeyName =
    'personal_calendar_snapshot_source_id';
const String _personalCalendarSnapshotMigrationKeyName =
    'personal_calendar_pubsub_migration_v1';
const String _personalCalendarSnapshotMigrationCompleteValue = 'complete';
const String _personalCalendarSnapshotBootstrapOperationName =
    'PersonalCalendarPubSubService.syncSnapshotOnNegotiations';

final _personalCalendarSnapshotSourceKey = XmppStateStore.registerKey(
  _personalCalendarSnapshotSourceKeyName,
);
final _personalCalendarSnapshotMigrationKey = XmppStateStore.registerKey(
  _personalCalendarSnapshotMigrationKeyName,
);

typedef PersonalCalendarModelReader = CalendarModel Function();
typedef PersonalCalendarModelApplier =
    Future<void> Function(CalendarModel model);
typedef PersonalCalendarSnapshotStatusHandler =
    Future<void> Function(CalendarSnapshotPublishStatus status);

enum PersonalCalendarSnapshotSyncSignalKind { bootstrap, refresh, publish }

final class PersonalCalendarSnapshotSyncSignal {
  PersonalCalendarSnapshotSyncSignal({
    required this.kind,
    this.remoteModel,
    Completer<CalendarSnapshotPublishStatus>? completer,
  }) : _completer = completer ?? Completer<CalendarSnapshotPublishStatus>();

  final Zone _requestZone = Zone.current;

  Future<CalendarSnapshotPublishStatus> handle(
    Future<CalendarSnapshotPublishStatus> Function(
      PersonalCalendarSnapshotSyncSignal,
    )
    action,
  ) => _requestZone.runUnary(action, this);

  final PersonalCalendarSnapshotSyncSignalKind kind;
  final CalendarModel? remoteModel;
  final Completer<CalendarSnapshotPublishStatus> _completer;

  Future<CalendarSnapshotPublishStatus> get result => _completer.future;

  void complete(CalendarSnapshotPublishStatus status) {
    if (_completer.isCompleted) {
      return;
    }
    _completer.complete(status);
  }

  void completeError(Object error, StackTrace stackTrace) {
    if (_completer.isCompleted) {
      return;
    }
    _completer.completeError(error, stackTrace);
  }
}

final class _PersonalCalendarSnapshotSyncRequest {
  const _PersonalCalendarSnapshotSyncRequest({
    required this.readModel,
    required this.applyModel,
    required this.origin,
    required this.onSnapshotPublishStatusChanged,
  });

  final PersonalCalendarModelReader readModel;
  final PersonalCalendarModelApplier applyModel;
  final CalendarSnapshotSyncOrigin origin;
  final PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged;
}

final class _PersonalCalendarSnapshotSyncResult {
  const _PersonalCalendarSnapshotSyncResult({
    required this.status,
    required this.remoteSnapshotFound,
  });

  final CalendarSnapshotPublishStatus status;
  final bool remoteSnapshotFound;
}

mixin PersonalCalendarPubSubService
    on XmppBase, BaseStreamService, MessageService {
  String? _personalCalendarSnapshotSourceId;
  bool _personalCalendarSnapshotSourceLoaded = false;
  bool _personalCalendarSnapshotPublishRequested = false;
  bool _personalCalendarSnapshotRefreshRequested = false;
  Future<_PersonalCalendarSnapshotSyncResult>? _personalCalendarSnapshotTask;
  _PersonalCalendarSnapshotSyncRequest? _personalCalendarSnapshotRequest;
  final Queue<PersonalCalendarSnapshotSyncSignal>
  _pendingPersonalCalendarSnapshotSignals =
      Queue<PersonalCalendarSnapshotSyncSignal>();

  StreamController<PersonalCalendarSnapshotSyncSignal>?
  _personalCalendarSnapshotController;

  StreamController<PersonalCalendarSnapshotSyncSignal>
  get _personalCalendarSnapshotSignalController =>
      _personalCalendarSnapshotController ??=
          StreamController<PersonalCalendarSnapshotSyncSignal>.broadcast(
            onListen: _flushPendingPersonalCalendarSnapshotSignals,
          );

  CalendarSnapshotPubSubManager? get _personalCalendarSnapshotManager =>
      _connection.getManager<CalendarSnapshotPubSubManager>();

  @override
  Stream<PersonalCalendarSnapshotSyncSignal>
  get personalCalendarSnapshotStream =>
      _personalCalendarSnapshotSignalController.stream;

  @override
  Future<CalendarSnapshotPublishStatus> publishPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    required CalendarSnapshotSyncOrigin origin,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  }) async {
    final result = await _schedulePersonalCalendarSnapshotSync(
      readModel: readModel,
      applyModel: applyModel,
      origin: origin,
      publishIfChanged: true,
      onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
    );
    return result.status;
  }

  @override
  Future<CalendarSnapshotPublishStatus> syncPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    required CalendarSnapshotSyncOrigin origin,
    bool publishIfChanged = false,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  }) async {
    final result = await _schedulePersonalCalendarSnapshotSync(
      readModel: readModel,
      applyModel: applyModel,
      origin: origin,
      publishIfChanged: publishIfChanged,
      onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
    );
    return result.status;
  }

  @override
  Future<CalendarSnapshotPublishStatus> bootstrapPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  }) =>
      XmppPubSubOperation(
        calendarSnapshotPubSubNode,
        XmppOperationKind.pubSubCalendarSnapshot,
      ).run(
        visible: true,
        emit: emitXmppOperation,
        action: () => _bootstrapPersonalCalendarSnapshot(
          readModel: readModel,
          applyModel: applyModel,
          onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
        ),
        succeeded: (status) => status == CalendarSnapshotPublishStatus.idle,
      );

  Future<CalendarSnapshotPublishStatus> _bootstrapPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  }) async {
    if (await _isPersonalCalendarPubSubMigrationComplete()) {
      return syncPersonalCalendarSnapshot(
        readModel: readModel,
        applyModel: applyModel,
        origin: CalendarSnapshotSyncOrigin.bootstrap,
        publishIfChanged: true,
        onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
      );
    }

    final initial = await _schedulePersonalCalendarSnapshotSync(
      readModel: readModel,
      applyModel: applyModel,
      origin: CalendarSnapshotSyncOrigin.bootstrap,
      publishIfChanged: false,
      onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
    );
    if (initial.status != CalendarSnapshotPublishStatus.idle &&
        !initial.remoteSnapshotFound) {
      final mamOutcome = await rehydrateCalendarFromMam();
      if (!_canSeedPersonalCalendarPubSubAfterMam(mamOutcome)) {
        return initial.status;
      }
      final published = await _schedulePersonalCalendarSnapshotSync(
        readModel: readModel,
        applyModel: applyModel,
        origin: CalendarSnapshotSyncOrigin.bootstrap,
        publishIfChanged: true,
        onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
      );
      if (published.status == CalendarSnapshotPublishStatus.idle) {
        await _markPersonalCalendarPubSubMigrationComplete();
      }
      return published.status;
    }

    if (initial.remoteSnapshotFound) {
      final published = await _schedulePersonalCalendarSnapshotSync(
        readModel: readModel,
        applyModel: applyModel,
        origin: CalendarSnapshotSyncOrigin.bootstrap,
        publishIfChanged: true,
        onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
      );
      if (published.status == CalendarSnapshotPublishStatus.idle) {
        await _markPersonalCalendarPubSubMigrationComplete();
      }
      return published.status;
    }

    final mamOutcome = await rehydrateCalendarFromMam();
    if (!_canSeedPersonalCalendarPubSubAfterMam(mamOutcome)) {
      return CalendarSnapshotPublishStatus.pending;
    }
    final published = await _schedulePersonalCalendarSnapshotSync(
      readModel: readModel,
      applyModel: applyModel,
      origin: CalendarSnapshotSyncOrigin.bootstrap,
      publishIfChanged: true,
      onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
    );
    if (published.status == CalendarSnapshotPublishStatus.idle) {
      await _markPersonalCalendarPubSubMigrationComplete();
    }
    return published.status;
  }

  Future<_PersonalCalendarSnapshotSyncResult>
  _schedulePersonalCalendarSnapshotSync({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    required CalendarSnapshotSyncOrigin origin,
    required bool publishIfChanged,
    required PersonalCalendarSnapshotStatusHandler?
    onSnapshotPublishStatusChanged,
  }) {
    final CalendarSnapshotSyncOrigin? queuedOrigin =
        _personalCalendarSnapshotRequest?.origin;
    _personalCalendarSnapshotRequest = _PersonalCalendarSnapshotSyncRequest(
      readModel: readModel,
      applyModel: applyModel,
      origin: queuedOrigin?.merge(origin) ?? origin,
      onSnapshotPublishStatusChanged: onSnapshotPublishStatusChanged,
    );
    if (publishIfChanged) {
      _personalCalendarSnapshotPublishRequested = true;
    } else {
      _personalCalendarSnapshotRefreshRequested = true;
    }
    final activeTask = _personalCalendarSnapshotTask;
    if (activeTask != null) {
      return activeTask.then((result) async {
        if (_personalCalendarSnapshotPublishRequested ||
            _personalCalendarSnapshotRefreshRequested) {
          return _startPersonalCalendarSnapshotSyncTask();
        }
        return result;
      });
    }
    return _startPersonalCalendarSnapshotSyncTask();
  }

  Future<_PersonalCalendarSnapshotSyncResult>
  _startPersonalCalendarSnapshotSyncTask() {
    late final Future<_PersonalCalendarSnapshotSyncResult> task;
    task = _drainPersonalCalendarSnapshotSync().whenComplete(() {
      if (identical(_personalCalendarSnapshotTask, task)) {
        _personalCalendarSnapshotTask = null;
      }
    });
    _personalCalendarSnapshotTask = task;
    return task;
  }

  Future<_PersonalCalendarSnapshotSyncResult>
  _drainPersonalCalendarSnapshotSync({bool feedbackOwned = false}) async {
    var result = const _PersonalCalendarSnapshotSyncResult(
      status: CalendarSnapshotPublishStatus.idle,
      remoteSnapshotFound: false,
    );
    while (_personalCalendarSnapshotPublishRequested ||
        _personalCalendarSnapshotRefreshRequested) {
      if (_personalCalendarSnapshotRequest?.origin ==
          CalendarSnapshotSyncOrigin.bootstrap) {
        feedbackOwned = true;
      }
      if (!feedbackOwned &&
          _personalCalendarSnapshotRequest?.origin.emitsOperationEvents ==
              true) {
        return XmppPubSubOperation(
          calendarSnapshotPubSubNode,
          XmppOperationKind.pubSubCalendarSnapshot,
        ).run(
          visible: true,
          emit: emitXmppOperation,
          action: () => _drainPersonalCalendarSnapshotSync(feedbackOwned: true),
          succeeded: (value) =>
              value.status == CalendarSnapshotPublishStatus.idle,
        );
      }
      final publishIfChanged = _personalCalendarSnapshotPublishRequested;
      _personalCalendarSnapshotPublishRequested = false;
      _personalCalendarSnapshotRefreshRequested = false;
      final request = _personalCalendarSnapshotRequest;
      _personalCalendarSnapshotRequest = null;
      if (request == null) {
        return result;
      }
      result = await _syncPersonalCalendarSnapshotPass(
        request,
        publishIfChanged: publishIfChanged,
      );
    }
    return result;
  }

  Future<_PersonalCalendarSnapshotSyncResult> _syncPersonalCalendarSnapshotPass(
    _PersonalCalendarSnapshotSyncRequest request, {
    required bool publishIfChanged,
  }) async {
    final stream = _bootstrapOperationEpoch;
    if (!protocolActionsReady) {
      await _notifyPersonalCalendarSnapshotStatus(
        request,
        CalendarSnapshotPublishStatus.pending,
      );
      return const _PersonalCalendarSnapshotSyncResult(
        status: CalendarSnapshotPublishStatus.pending,
        remoteSnapshotFound: false,
      );
    }
    try {
      final support = await refreshPubSubSupport();
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'personal calendar sync',
      );
      if (!decision.isAllowed) {
        await _notifyPersonalCalendarSnapshotStatus(
          request,
          CalendarSnapshotPublishStatus.pending,
        );
        return const _PersonalCalendarSnapshotSyncResult(
          status: CalendarSnapshotPublishStatus.pending,
          remoteSnapshotFound: false,
        );
      }
      final manager = _personalCalendarSnapshotManager;
      if (manager == null) {
        await _notifyPersonalCalendarSnapshotStatus(
          request,
          CalendarSnapshotPublishStatus.pending,
        );
        return const _PersonalCalendarSnapshotSyncResult(
          status: CalendarSnapshotPublishStatus.pending,
          remoteSnapshotFound: false,
        );
      }
      manager.invalidateCoverage();
      SafeLogging.traceRefresh('calendar step=setup');
      await manager.ensureNode(emitOperationEvents: false);
      SafeLogging.traceRefresh('calendar step=subscribe');
      await manager.subscribe(emitOperationEvents: false);
      final revision = manager.nodeSession.subscriptionRevision;
      final sourceId = await _ensurePersonalCalendarSnapshotSourceId();
      SafeLogging.traceRefresh('calendar step=fetch');
      final snapshot = await manager.fetchSnapshotsWithStatus(
        sourceId: sourceId,
        emitOperationEvents: false,
      );
      if (!snapshot.isSuccess) {
        await _notifyPersonalCalendarSnapshotStatus(
          request,
          CalendarSnapshotPublishStatus.pending,
        );
        return const _PersonalCalendarSnapshotSyncResult(
          status: CalendarSnapshotPublishStatus.pending,
          remoteSnapshotFound: false,
        );
      }
      CalendarModel? remoteModel;
      for (final snapshot in snapshot.items) {
        remoteModel = remoteModel == null
            ? snapshot.model
            : remoteModel.mergeWith(snapshot.model);
      }
      if (remoteModel != null) {
        remoteModel = normalizeCalendarModelForSync(remoteModel);
      }
      final remoteSnapshotFound = remoteModel != null;
      final localModel = normalizeCalendarModelForSync(request.readModel());
      CalendarModel mergedModel;
      if (remoteModel == null || remoteModel.checksum == localModel.checksum) {
        mergedModel = localModel;
      } else {
        mergedModel = normalizeCalendarModelForSync(
          localModel.mergeWith(remoteModel),
        );
      }
      if (mergedModel.checksum != localModel.checksum) {
        await request.applyModel(mergedModel);
        mergedModel = normalizeCalendarModelForSync(request.readModel());
      }
      final shouldPublish =
          publishIfChanged &&
          (snapshot.currentChecksum != mergedModel.checksum ||
              snapshot.ownChecksum != mergedModel.checksum);
      var status = CalendarSnapshotPublishStatus.idle;
      if (shouldPublish) {
        final payload = await PersonalCalendarSnapshotPubSubPayload.create(
          model: mergedModel,
          updatedAt: DateTime.timestamp().toUtc(),
          sourceId: sourceId,
        );
        request.readModel();
        if (payload == null) {
          status = CalendarSnapshotPublishStatus.blocked;
        } else {
          SafeLogging.traceRefresh('calendar step=publish');
          if (!await manager.publishSnapshot(
            payload,
            validateOwner: request.readModel,
            emitOperationEvents: false,
          )) {
            status = CalendarSnapshotPublishStatus.pending;
          }
        }
      }
      if (status == CalendarSnapshotPublishStatus.idle &&
          (!manager.nodeSession.nodeReady ||
              !manager.nodeSession.subscriptionReady)) {
        status = CalendarSnapshotPublishStatus.pending;
      }
      if (status == CalendarSnapshotPublishStatus.idle &&
          stream == _bootstrapOperationEpoch) {
        manager.recordCoverage(stream, revision);
      }
      await _notifyPersonalCalendarSnapshotStatus(request, status);
      return _PersonalCalendarSnapshotSyncResult(
        status: status,
        remoteSnapshotFound: remoteSnapshotFound,
      );
    } on CalendarSnapshotTooLargeException {
      await _notifyPersonalCalendarSnapshotStatus(
        request,
        CalendarSnapshotPublishStatus.blocked,
      );
      return const _PersonalCalendarSnapshotSyncResult(
        status: CalendarSnapshotPublishStatus.blocked,
        remoteSnapshotFound: false,
      );
    } on XmppAbortedException {
      await _notifyPersonalCalendarSnapshotStatus(
        request,
        CalendarSnapshotPublishStatus.pending,
      );
      return const _PersonalCalendarSnapshotSyncResult(
        status: CalendarSnapshotPublishStatus.pending,
        remoteSnapshotFound: false,
      );
    } on TimeoutException {
      await _notifyPersonalCalendarSnapshotStatus(
        request,
        CalendarSnapshotPublishStatus.pending,
      );
      return const _PersonalCalendarSnapshotSyncResult(
        status: CalendarSnapshotPublishStatus.pending,
        remoteSnapshotFound: false,
      );
    }
  }

  Future<void> _syncPersonalCalendarSnapshotOnBootstrap() async {
    if (_personalCalendarSnapshotTask == null &&
        _personalCalendarSnapshotManager?.coversStream(
              _bootstrapOperationEpoch,
            ) ==
            true) {
      return;
    }
    final status = await _requestPersonalCalendarSnapshotSyncFromBloc(
      PersonalCalendarSnapshotSyncSignalKind.bootstrap,
    );
    if (status != CalendarSnapshotPublishStatus.idle) {
      throw XmppSyncIncompleteException();
    }
  }

  bool _canSeedPersonalCalendarPubSubAfterMam(CalendarMamOutcome outcome) {
    return switch (outcome) {
      CalendarMamOutcome.completed ||
      CalendarMamOutcome.skippedCoveredByGlobal ||
      CalendarMamOutcome.skippedUnsupported => true,
      CalendarMamOutcome.skippedUnauthorized ||
      CalendarMamOutcome.skippedInFlight ||
      CalendarMamOutcome.incomplete ||
      CalendarMamOutcome.failed => false,
    };
  }

  Future<void> _notifyPersonalCalendarSnapshotStatus(
    _PersonalCalendarSnapshotSyncRequest request,
    CalendarSnapshotPublishStatus status,
  ) async {
    final notify = request.onSnapshotPublishStatusChanged;
    if (notify != null) {
      await notify(
        status == CalendarSnapshotPublishStatus.idle &&
                (_personalCalendarSnapshotPublishRequested ||
                    _personalCalendarSnapshotRefreshRequested)
            ? CalendarSnapshotPublishStatus.pending
            : status,
      );
    }
  }

  Future<void> _handlePersonalCalendarSnapshotUpdate(
    PersonalCalendarSnapshotPubSubPayload payload,
  ) async {
    final operationEpoch = lifecycleEpoch;
    await _ensurePersonalCalendarSnapshotSourceLoaded();
    if (operationEpoch != lifecycleEpoch || _myJid == null) {
      return;
    }
    final sourceId = _validatedPersonalCalendarSnapshotSourceId(
      payload.sourceId,
    );
    if (sourceId != null && sourceId == _personalCalendarSnapshotSourceId) {
      return;
    }
    await _requestPersonalCalendarSnapshotSyncFromBloc(
      PersonalCalendarSnapshotSyncSignalKind.refresh,
      remoteModel: payload.model,
    );
  }

  Future<void> _handlePersonalCalendarSnapshotRetraction(String itemId) async {
    final normalized = itemId.trim();
    if (normalized.isNotEmpty &&
        normalized != PersonalCalendarSnapshotPubSubPayload.currentItemId) {
      return;
    }
    await _requestPersonalCalendarSnapshotSyncFromBloc(
      PersonalCalendarSnapshotSyncSignalKind.publish,
    );
  }

  Future<CalendarSnapshotPublishStatus>
  _requestPersonalCalendarSnapshotSyncFromBloc(
    PersonalCalendarSnapshotSyncSignalKind kind, {
    CalendarModel? remoteModel,
  }) async {
    final signal = PersonalCalendarSnapshotSyncSignal(
      kind: kind,
      remoteModel: remoteModel,
    );
    final controller = _personalCalendarSnapshotSignalController;
    if (!controller.hasListener) {
      _pendingPersonalCalendarSnapshotSignals.add(signal);
      return CalendarSnapshotPublishStatus.pending;
    }
    controller.add(signal);
    return signal.result.timeout(
      const Duration(seconds: 30),
      onTimeout: () => CalendarSnapshotPublishStatus.pending,
    );
  }

  void _flushPendingPersonalCalendarSnapshotSignals() {
    final controller = _personalCalendarSnapshotSignalController;
    while (controller.hasListener &&
        _pendingPersonalCalendarSnapshotSignals.isNotEmpty) {
      controller.add(_pendingPersonalCalendarSnapshotSignals.removeFirst());
    }
  }

  Future<String> _ensurePersonalCalendarSnapshotSourceId() async {
    await _ensurePersonalCalendarSnapshotSourceLoaded();
    if (!_personalCalendarSnapshotSourceLoaded ||
        !_canAccessPersonalCalendarSnapshotStateStore) {
      throw XmppAbortedException();
    }
    final existing = _personalCalendarSnapshotSourceId;
    if (existing != null) return existing;
    final generated = const Uuid().v4();
    final stored = await _dbOpReturning<XmppStateStore, bool>(
      (ss) =>
          ss.write(key: _personalCalendarSnapshotSourceKey, value: generated),
    );
    if (!stored) throw XmppAbortedException();
    _personalCalendarSnapshotSourceId = generated;
    return generated;
  }

  Future<void> _ensurePersonalCalendarSnapshotSourceLoaded() async {
    if (_personalCalendarSnapshotSourceLoaded ||
        !_canAccessPersonalCalendarSnapshotStateStore) {
      return;
    }
    try {
      final loaded = await _dbOpReturning<XmppStateStore, Object?>(
        (ss) => ss.read(key: _personalCalendarSnapshotSourceKey),
      );
      final normalized = _validatedPersonalCalendarSnapshotSourceId(loaded);
      if (loaded != null && normalized == null) return;
      _personalCalendarSnapshotSourceId = normalized;
      _personalCalendarSnapshotSourceLoaded = true;
    } on XmppAbortedException {
      return;
    }
  }

  bool get _canAccessPersonalCalendarSnapshotStateStore => _myJid != null;

  @override
  Future<bool> _isPersonalCalendarPubSubMigrationComplete() async {
    if (!_canAccessPersonalCalendarSnapshotStateStore) {
      return false;
    }
    try {
      final loaded = await _dbOpReturning<XmppStateStore, Object?>(
        (ss) => ss.read(key: _personalCalendarSnapshotMigrationKey),
      );
      return loaded?.toString().trim() ==
          _personalCalendarSnapshotMigrationCompleteValue;
    } on XmppAbortedException {
      return false;
    }
  }

  Future<void> _markPersonalCalendarPubSubMigrationComplete() async {
    if (!_canAccessPersonalCalendarSnapshotStateStore) {
      return;
    }
    try {
      await _dbOp<XmppStateStore>((ss) async {
        await ss.write(
          key: _personalCalendarSnapshotMigrationKey,
          value: _personalCalendarSnapshotMigrationCompleteValue,
        );
      }, awaitDatabase: true);
    } on XmppAbortedException {
      return;
    }
  }

  String? _validatedPersonalCalendarSnapshotSourceId(Object? raw) {
    if (raw is! String ||
        raw.isEmpty ||
        raw.trim() != raw ||
        raw == 'legacy' ||
        !isWithinUtf8ByteLimit(
          raw,
          maxBytes: calendarSnapshotPubSubSourceIdMaxBytes,
        )) {
      return null;
    }
    return raw;
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _personalCalendarSnapshotBootstrapOperationName,
        finishAfterManualRefresh: true,
        priority: 2,
        startAfter: const [_mamGlobalBootstrapOperationName],
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _personalCalendarSnapshotBootstrapOperationName,
        run: () async {
          await _syncPersonalCalendarSnapshotOnBootstrap();
        },
      ),
    );
    manager
      ..registerHandler<PersonalCalendarSnapshotPubSubUpdatedEvent>((
        event,
      ) async {
        await _handlePersonalCalendarSnapshotUpdate(event.payload);
      })
      ..registerHandler<PersonalCalendarSnapshotPubSubRetractedEvent>((
        event,
      ) async {
        await _handlePersonalCalendarSnapshotRetraction(event.itemId);
      });
  }

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => <mox.XmppManagerBase>[
    ...super.pubSubFeatureManagers,
    CalendarSnapshotPubSubManager(),
  ];

  @override
  List<String> get discoFeatures => <String>[
    ...super.discoFeatures,
    calendarSnapshotNotifyFeature,
  ];

  @override
  Future<void> _reset() async {
    _personalCalendarSnapshotSourceId = null;
    _personalCalendarSnapshotSourceLoaded = false;
    _personalCalendarSnapshotPublishRequested = false;
    _personalCalendarSnapshotRefreshRequested = false;
    _personalCalendarSnapshotRequest = null;
    _personalCalendarSnapshotTask = null;
    _pendingPersonalCalendarSnapshotSignals.clear();
    await super._reset();
  }
}
