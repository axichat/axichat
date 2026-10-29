// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/generate_random.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:logging/logging.dart';

part 'xmpp_activity_state.dart';

class XmppActivityCubit extends Cubit<XmppActivityState> {
  static const Duration saveConfirmationRetention = Duration(seconds: 3);

  XmppActivityCubit({
    required XmppBase xmppBase,
    DateTime Function()? now,
    Duration completedRetention = const Duration(seconds: 1),
    Duration failedRetention = const Duration(seconds: 1),
  }) : _xmppBase = xmppBase,
       _now = now ?? DateTime.now,
       _completedRetention = completedRetention,
       _failedRetention = failedRetention,
       super(const XmppActivityState()) {
    _lifecycleEpoch = _xmppBase.lifecycleEpoch;
    _subscription = _xmppBase.xmppOperationStream.listen(_handleEvent);
    _connectivitySubscription = _xmppBase.connectivityStream.listen(
      _handleConnectionState,
    );
  }

  static const Duration _minimumInProgressDuration = Duration(
    milliseconds: 350,
  );
  static const Duration _idleCompletionDelay = Duration(milliseconds: 300);
  static const Duration _defaultOperationTimeout = Duration(minutes: 2);
  static const Duration _mamMucSyncTimeout = Duration(minutes: 10);
  static const Duration _longMamSyncTimeout = Duration(minutes: 20);
  static const Duration _emitCoalesceDelay = Duration(milliseconds: 16);

  final XmppBase _xmppBase;
  final DateTime Function() _now;
  final Duration _completedRetention;
  final Duration _failedRetention;
  final Map<_XmppOperationKey, _XmppOperationBatch> _activeOperations = {};
  final Map<String, Timer> _retentionTimers = {};
  final Map<String, Timer> _completionTimers = {};
  List<XmppOperation> _operations = const <XmppOperation>[];
  Timer? _emitTimer;
  late final StreamSubscription<XmppOperationEvent> _subscription;
  late final StreamSubscription<ConnectionState> _connectivitySubscription;
  Timer? _staleOperationTimer;
  late int _lifecycleEpoch;

  static final _logger = Logger('XmppActivityCubit');

  void _setOperations(List<XmppOperation> operations) {
    _operations = List.unmodifiable(operations);
    _scheduleStaleOperationDeadline();
    _emitTimer ??= Timer(_emitCoalesceDelay, () {
      _emitTimer = null;
      emit(state.copyWith(operations: _operations));
    });
  }

  void _handleConnectionState(ConnectionState connectionState) {
    _discardPreviousSessionConfirmations();
    if (connectionState == ConnectionState.connected ||
        _xmppBase.demoOfflineMode) {
      return;
    }
    _clearInProgressOperations();
  }

  void _handleEvent(XmppOperationEvent event) {
    _discardPreviousSessionConfirmations();
    if (event.stage.isStart &&
        _xmppBase.connectionState != ConnectionState.connected &&
        !_xmppBase.demoOfflineMode &&
        !event.kind.canStartWhileDisconnected) {
      _logger.fine(
        'Ignoring XMPP activity start while disconnected: ${event.kind}.',
      );
      return;
    }

    final key = _XmppOperationKey(
      kind: event.kind,
      accountJid: event.accountJid,
    );
    final now = _now();

    if (event.stage.isStart) {
      final operationId = _startOperation(
        event.kind,
        accountJid: event.accountJid,
      );
      final batch = _activeOperations[key];
      if (batch == null) {
        final created = _XmppOperationBatch(
          operationId: operationId,
          startedAt: now,
        )..start(event.trackingTarget);
        _activeOperations[key] = created;
        _scheduleStaleOperationDeadline();
        _updateTargetProgress(operationId, created.targetProgress);
        return;
      }
      _cancelCompletion(operationId);
      if (!batch.hasPending) {
        batch.startedAt = now;
        _refreshOperationStartTime(operationId, startedAt: now);
      }
      batch
        ..operationId = operationId
        ..start(event.trackingTarget);
      _updateTargetProgress(operationId, batch.targetProgress);
      return;
    }

    final batch = _activeOperations[key];
    if (batch == null) {
      _logger.fine(
        'Received XMPP activity end without recorded start: ${event.kind}.',
      );
      return;
    }

    if (!batch.finish(event.trackingTarget, isSuccess: event.isSuccess)) {
      _logger.fine(
        'Received XMPP activity end without active count: ${event.kind}.',
      );
      return;
    }

    _updateTargetProgress(batch.operationId, batch.targetProgress);

    if (batch.hasPending) {
      return;
    }

    _scheduleCompletion(key: key, batch: batch);
  }

  String _startOperation(
    XmppOperationKind kind, {
    required String? accountJid,
  }) {
    final operations = List<XmppOperation>.of(_operations);
    final index = operations.lastIndexWhere(
      (item) =>
          item.kind == kind &&
          item.accountJid == accountJid &&
          item.status == XmppOperationStatus.inProgress,
    );
    if (index != -1) {
      final existing = operations[index];
      _cancelCompletion(existing.id);
      operations[index] = existing.copyWith(
        triggerRevision: existing.triggerRevision + 1,
      );
      _setOperations(operations);
      return existing.id;
    }

    final String operationId = generateRandomString(length: 10);
    final String id = '${kind.name}-$operationId';
    final XmppOperation operation = XmppOperation(
      id: id,
      kind: kind,
      accountJid: accountJid,
      startedAt: _now(),
      triggerRevision: 1,
    );
    final updated = operations..add(operation);
    _setOperations(updated);
    return id;
  }

  void _completeOperation(String id) {
    _updateOperation(id, status: XmppOperationStatus.success);
  }

  void _failOperation(String id) {
    _updateOperation(id, status: XmppOperationStatus.failure);
  }

  void _updateTargetProgress(
    String id,
    ({int succeeded, int total})? targetProgress,
  ) {
    if (targetProgress == null) {
      return;
    }
    final operations = List<XmppOperation>.of(_operations);
    final index = operations.indexWhere((item) => item.id == id);
    if (index == -1 || operations[index].targetProgress == targetProgress) {
      return;
    }
    operations[index] = operations[index].copyWith(
      targetProgress: targetProgress,
    );
    _setOperations(operations);
  }

  void _scheduleCompletion({
    required _XmppOperationKey key,
    required _XmppOperationBatch batch,
  }) {
    final id = batch.operationId;
    _cancelCompletion(id);
    final elapsed = _now().difference(batch.startedAt);
    final remaining = _minimumInProgressDuration - elapsed;
    final delay = remaining > _idleCompletionDelay
        ? remaining
        : _idleCompletionDelay;
    final token = batch.bumpCompletionToken();
    _completionTimers[id] = Timer(delay, () {
      _completionTimers.remove(id);
      final current = _activeOperations[key];
      if (current == null ||
          current.operationId != id ||
          current.hasPending ||
          current.completionToken != token) {
        return;
      }
      _applyCompletion(key: key, id: id, isSuccess: current.isSuccess);
    });
  }

  void _applyCompletion({
    required _XmppOperationKey key,
    required String id,
    required bool isSuccess,
  }) {
    if (isSuccess) {
      _completeOperation(id);
    } else {
      _failOperation(id);
    }
    _activeOperations.remove(key);
  }

  void _updateOperation(String id, {XmppOperationStatus? status}) {
    final operations = List<XmppOperation>.of(_operations);
    final index = operations.indexWhere((item) => item.id == id);
    if (index == -1) return;
    _cancelCompletion(id);
    final updated = operations[index].copyWith(status: status);
    operations[index] = updated;
    _scheduleTeardown(updated);
    _setOperations(operations);
  }

  void _scheduleTeardown(XmppOperation operation) {
    if (operation.status == XmppOperationStatus.inProgress) {
      _cancelRetention(operation.id);
      return;
    }
    if (operation.kind == XmppOperationKind.draftSave) {
      return;
    }
    final retention = operation.status == XmppOperationStatus.success
        ? _completedRetention
        : _failedRetention;
    _cancelRetention(operation.id);
    _retentionTimers[operation.id] = Timer(retention, () {
      final operations = List<XmppOperation>.of(_operations)
        ..removeWhere((item) => item.id == operation.id);
      _setOperations(operations);
      _retentionTimers.remove(operation.id);
    });
  }

  void dismissSaveConfirmation(String id) {
    _setOperations(
      _operations
          .where(
            (operation) =>
                operation.id != id ||
                operation.kind != XmppOperationKind.draftSave ||
                operation.status == XmppOperationStatus.inProgress,
          )
          .toList(growable: false),
    );
  }

  void _discardPreviousSessionConfirmations() {
    if (_lifecycleEpoch == _xmppBase.lifecycleEpoch) return;
    _lifecycleEpoch = _xmppBase.lifecycleEpoch;
    _clearInProgressOperations();
    _setOperations(
      _operations
          .where((operation) => operation.kind != XmppOperationKind.draftSave)
          .toList(growable: false),
    );
  }

  void _cancelRetention(String id) {
    final timer = _retentionTimers.remove(id);
    timer?.cancel();
  }

  void _cancelCompletion(String id) {
    final timer = _completionTimers.remove(id);
    timer?.cancel();
  }

  void _clearInProgressOperations() {
    if (_activeOperations.isEmpty &&
        !_operations.any(
          (operation) => operation.status == XmppOperationStatus.inProgress,
        )) {
      return;
    }
    _activeOperations.clear();
    for (final timer in _completionTimers.values.toList(growable: false)) {
      timer.cancel();
    }
    _completionTimers.clear();
    final operations = _operations
        .where(
          (operation) => operation.status != XmppOperationStatus.inProgress,
        )
        .toList(growable: false);
    _setOperations(operations);
  }

  void _refreshOperationStartTime(String id, {required DateTime startedAt}) {
    final operations = List<XmppOperation>.of(_operations);
    final index = operations.indexWhere((item) => item.id == id);
    if (index == -1) {
      return;
    }
    final operation = operations[index];
    if (operation.startedAt == startedAt) {
      return;
    }
    operations[index] = operation.copyWith(startedAt: startedAt);
    _setOperations(operations);
  }

  DateTime _startedAtForOperation(XmppOperation operation) {
    final key = _XmppOperationKey(
      kind: operation.kind,
      accountJid: operation.accountJid,
    );
    final activeBatch = _activeOperations[key];
    if (activeBatch == null || activeBatch.operationId != operation.id) {
      return operation.startedAt;
    }
    return activeBatch.startedAt;
  }

  Duration _maxDurationForOperationKind(XmppOperationKind kind) {
    return switch (kind) {
      XmppOperationKind.mamGlobalSync => _longMamSyncTimeout,
      XmppOperationKind.mamMucSync => _mamMucSyncTimeout,
      _ => _defaultOperationTimeout,
    };
  }

  void _reconcileStaleOperations() {
    final operations = _operations;
    if (operations.isEmpty) {
      return;
    }
    final now = _now();
    final List<String> staleIds = <String>[];
    final Map<String, XmppOperation> staleById = <String, XmppOperation>{};
    for (final operation in operations) {
      if (operation.status != XmppOperationStatus.inProgress) {
        continue;
      }
      final timeout = _maxDurationForOperationKind(operation.kind);
      final elapsed = now.difference(_startedAtForOperation(operation));
      if (elapsed < timeout) {
        continue;
      }
      staleIds.add(operation.id);
      staleById[operation.id] = operation;
    }
    if (staleIds.isEmpty) {
      _scheduleStaleOperationDeadline();
      return;
    }

    for (final id in staleIds) {
      _cancelCompletion(id);
      _cancelRetention(id);
      _removeFromActiveOperationsIfCurrent(staleById[id]);
    }

    final updatedOperations = List<XmppOperation>.of(operations);
    var hasUpdates = false;
    for (var index = 0; index < updatedOperations.length; index += 1) {
      final operation = updatedOperations[index];
      if (!staleById.containsKey(operation.id)) {
        continue;
      }
      final failed = operation.copyWith(status: XmppOperationStatus.failure);
      updatedOperations[index] = failed;
      _scheduleTeardown(failed);
      hasUpdates = true;
    }
    if (hasUpdates) {
      _logger.warning(
        'Marking stale XMPP operations as failed: ${staleIds.join(', ')}.',
      );
      _setOperations(updatedOperations);
    }
  }

  void _scheduleStaleOperationDeadline() {
    _staleOperationTimer?.cancel();
    _staleOperationTimer = null;
    DateTime? deadline;
    for (final operation in _operations) {
      if (operation.status != XmppOperationStatus.inProgress) {
        continue;
      }
      final expiresAt = _startedAtForOperation(
        operation,
      ).add(_maxDurationForOperationKind(operation.kind));
      if (deadline == null || expiresAt.isBefore(deadline)) {
        deadline = expiresAt;
      }
    }
    if (deadline != null) {
      _staleOperationTimer = Timer(
        deadline.difference(_now()),
        _reconcileStaleOperations,
      );
    }
  }

  void _removeFromActiveOperationsIfCurrent(XmppOperation? operation) {
    if (operation == null) {
      return;
    }
    final key = _XmppOperationKey(
      kind: operation.kind,
      accountJid: operation.accountJid,
    );
    final current = _activeOperations[key];
    if (current == null || current.operationId != operation.id) {
      return;
    }
    _activeOperations.remove(key);
  }

  @override
  Future<void> close() async {
    _staleOperationTimer?.cancel();
    _emitTimer?.cancel();
    _emitTimer = null;
    for (final timer in _completionTimers.values.toList(growable: false)) {
      timer.cancel();
    }
    _completionTimers.clear();
    for (final timer in _retentionTimers.values.toList(growable: false)) {
      timer.cancel();
    }
    _retentionTimers.clear();
    await _subscription.cancel();
    await _connectivitySubscription.cancel();
    return super.close();
  }
}

class _XmppOperationKey {
  const _XmppOperationKey({required this.kind, this.accountJid});

  final XmppOperationKind kind;
  final String? accountJid;

  @override
  bool operator ==(Object other) {
    return other is _XmppOperationKey &&
        other.kind == kind &&
        other.accountJid == accountJid;
  }

  @override
  int get hashCode => Object.hash(kind, accountJid);
}

class _XmppOperationBatch {
  _XmppOperationBatch({required this.operationId, required this.startedAt})
    : pendingCount = 0,
      hadFailure = false,
      hadSuccess = false,
      completionToken = 0;

  String operationId;
  int pendingCount;
  bool hadFailure;
  bool hadSuccess;
  DateTime startedAt;
  int completionToken;
  final Map<({String? jid, int? deviceId}), _XmppOperationTargetBatch>
  targetBatches = <({String? jid, int? deviceId}), _XmppOperationTargetBatch>{};

  bool get hasPending =>
      pendingCount > 0 ||
      targetBatches.values.any((target) => target.pendingCount > 0);

  bool get isSuccess =>
      (hadSuccess || !hadFailure) &&
      targetBatches.values.every(
        (target) => target.hadSuccess && !target.hadFailure,
      );

  ({int succeeded, int total})? get targetProgress => targetBatches.isEmpty
      ? null
      : (
          succeeded: targetBatches.values
              .where(
                (target) =>
                    target.pendingCount == 0 &&
                    target.hadSuccess &&
                    !target.hadFailure,
              )
              .length,
          total: targetBatches.length,
        );

  void start(({String? jid, int? deviceId})? trackingTarget) {
    if (trackingTarget == null) {
      if (pendingCount == 0) {
        hadFailure = false;
        hadSuccess = false;
      }
      pendingCount += 1;
      return;
    }

    final target = targetBatches.putIfAbsent(
      trackingTarget,
      _XmppOperationTargetBatch.new,
    );
    if (target.pendingCount == 0) {
      target
        ..hadFailure = false
        ..hadSuccess = false;
    }
    target.pendingCount += 1;
  }

  bool finish(
    ({String? jid, int? deviceId})? trackingTarget, {
    required bool isSuccess,
  }) {
    if (trackingTarget == null) {
      if (pendingCount <= 0) {
        return false;
      }
      pendingCount -= 1;
      hadSuccess = hadSuccess || isSuccess;
      hadFailure = hadFailure || !isSuccess;
      return true;
    }

    final target = targetBatches[trackingTarget];
    if (target == null || target.pendingCount <= 0) {
      return false;
    }
    target.pendingCount -= 1;
    target.hadSuccess = target.hadSuccess || isSuccess;
    target.hadFailure = target.hadFailure || !isSuccess;
    return true;
  }

  int bumpCompletionToken() {
    completionToken += 1;
    return completionToken;
  }
}

class _XmppOperationTargetBatch {
  int pendingCount = 0;
  bool hadFailure = false;
  bool hadSuccess = false;
}
