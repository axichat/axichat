// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/generate_random.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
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
  final Map<String, Future<void>> _publicationRetries = {};
  List<XmppOperation> _operations = const <XmppOperation>[];
  final _refreshCompletions = <String, StreamSubscription<void>>{};
  final _failureNoticeIds = Expando<String>();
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
      emit(
        state.copyWith(
          operations: _operations,
          retryingAccounts: Set<String>.unmodifiable(_publicationRetries.keys),
        ),
      );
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
      pubSubOperation: event.operationToken is XmppPubSubOperation
          ? event.operationToken as XmppPubSubOperation
          : null,
    );
    final now = _now();

    final principalJid = normalizedBareAddressValue(_xmppBase.myJid);
    if (event.accountJid != null && principalJid == null) {
      _logger.fine('Ignoring account activity without a principal identity.');
      return;
    }
    final accountLabel =
        event.accountJid != null &&
            !sameBareAddress(event.accountJid, principalJid)
        ? event.accountJid
        : null;
    if (event.stage.isStart) {
      final operationToken = event.operationToken;
      if (operationToken != null &&
          _activeOperations[key]?.hasOperationToken(operationToken) == true) {
        if (event.manualRefresh) {
          final id = _activeOperations[key]!.operationId;
          _setOperations([
            for (final op in _operations)
              if (op.id == id && !op.manualRefresh)
                op.copyWith(manualRefresh: true)
              else
                op,
          ]);
        }
        return;
      }
      final operationId = _startOperation(
        event.kind,
        manualRefresh: event.manualRefresh,
        accountJid: event.accountJid,
        accountLabel: accountLabel,
        pubSubOperation: key.pubSubOperation,
        retryable: event.retryable,
        existingId: _activeOperations[key]?.operationId,
      );
      final batch = _activeOperations[key];
      if (batch == null) {
        final created = _XmppOperationBatch(
          operationId: operationId,
          startedAt: now,
        )..start(event.trackingTarget, operationToken: operationToken);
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
        ..start(event.trackingTarget, operationToken: operationToken);
      _updateTargetProgress(operationId, batch.targetProgress);
      return;
    }

    final batch = _activeOperations[key];
    if (batch == null) {
      if (event.stage == XmppOperationStage.failed) {
        final failure = event.error;
        final previousId = failure is XmppPubSubOperation
            ? _failureNoticeIds[failure]
            : null;
        if (previousId != null &&
            _operations.any((op) => op.id == previousId)) {
          _failOperation(previousId, failure: failure);
          return;
        }
        final id = _startOperation(
          event.kind,
          manualRefresh: event.manualRefresh,
          accountJid: event.accountJid,
          accountLabel: accountLabel,
          pubSubOperation: key.pubSubOperation,
          retryable: false,
          existingId: null,
          restoredFailureId: previousId,
        );
        _failOperation(id, failure: event.error);
        return;
      }
      _logger.fine(
        'Received XMPP activity end without recorded start: ${event.kind}.',
      );
      return;
    }

    if (!batch.finish(event)) {
      _logger.fine(
        'Received XMPP activity end without active count: ${event.kind}.',
      );
      return;
    }

    if (!batch.hasPending && !batch.hasCompleted) {
      _activeOperations.remove(key);
      _cancelCompletion(batch.operationId);
      _cancelRetention(batch.operationId);
      _setOperations(
        _operations
            .where((operation) => operation.id != batch.operationId)
            .toList(growable: false),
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
    required bool manualRefresh,
    required String? accountJid,
    required String? accountLabel,
    XmppPubSubOperation? pubSubOperation,
    required bool retryable,
    required String? existingId,
    String? restoredFailureId,
  }) {
    final operations = List<XmppOperation>.of(_operations);
    if (retryable) {
      operations.removeWhere((operation) {
        if (!operation.retryable ||
            operation.kind != kind ||
            operation.accountJid != accountJid ||
            operation.status == XmppOperationStatus.inProgress) {
          return false;
        }
        _cancelRetention(operation.id);
        return true;
      });
    }
    final index = operations.lastIndexWhere(
      (item) =>
          item.id == existingId &&
          item.status == XmppOperationStatus.inProgress,
    );
    if (index != -1) {
      final existing = operations[index];
      _cancelCompletion(existing.id);
      operations[index] = existing.copyWith(
        triggerRevision: existing.triggerRevision + 1,
        retryable: existing.retryable || retryable,
      );
      _setOperations(operations);
      return existing.id;
    }

    final id = switch (restoredFailureId) {
      final String original => original,
      null => '${kind.name}-${generateRandomString(length: 10)}',
    };
    final XmppOperation operation = XmppOperation(
      id: id,
      kind: kind,
      manualRefresh: manualRefresh,
      accountJid: accountJid,
      accountLabel: accountLabel,
      pubSubOperation: pubSubOperation,
      retryable: retryable,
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

  void _failOperation(String id, {Object? failure}) {
    if (failure is XmppPubSubOperation) _failureNoticeIds[failure] = id;
    unawaited(_refreshCompletions.remove(id)?.cancel());
    final settled = failure is XmppPubSubOperation
        ? failure.retainFailureUntil
        : null;
    _updateOperation(
      id,
      status: XmppOperationStatus.failure,
      failure: failure,
      retainFailure: settled != null,
    );
    if (settled != null) {
      _refreshCompletions[id] = settled.asStream().listen((_) {
        _refreshCompletions.remove(id);
        _updateOperation(id, retainFailure: false);
      });
    }
  }

  void _updateTargetProgress(
    String id,
    ({int succeeded, int total})? targetProgress,
  ) {
    final operations = List<XmppOperation>.of(_operations);
    final index = operations.indexWhere((item) => item.id == id);
    if (index == -1 || operations[index].targetProgress == targetProgress) {
      return;
    }
    final operation = operations[index];
    operations[index] = XmppOperation(
      id: operation.id,
      kind: operation.kind,
      accountJid: operation.accountJid,
      accountLabel: operation.accountLabel,
      startedAt: operation.startedAt,
      status: operation.status,
      triggerRevision: operation.triggerRevision,
      retryable: operation.retryable,
      manualRefresh: operation.manualRefresh,
      failure: operation.failure,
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
      _failOperation(id, failure: _activeOperations[key]?.failure);
    }
    _activeOperations.remove(key);
  }

  void _updateOperation(
    String id, {
    XmppOperationStatus? status,
    bool? retainFailure,
    Object? failure,
  }) {
    final operations = List<XmppOperation>.of(_operations);
    final index = operations.indexWhere((item) => item.id == id);
    if (index == -1) return;
    _cancelCompletion(id);
    final updated = operations[index].copyWith(
      status: status,
      retainFailure: retainFailure,
      failure: failure,
    );
    operations[index] = updated;
    _scheduleTeardown(updated);
    _setOperations(operations);
  }

  void _scheduleTeardown(XmppOperation operation) {
    if (operation.status == XmppOperationStatus.inProgress) {
      _cancelRetention(operation.id);
      return;
    }
    if (operation.retainFailure ||
        operation.kind == XmppOperationKind.draftSave ||
        (operation.retryable &&
            operation.status == XmppOperationStatus.failure)) {
      _cancelRetention(operation.id);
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

  Future<void> retryOperation(String id) async {
    final operation = _operations.where((entry) => entry.id == id).firstOrNull;
    if (operation == null ||
        !operation.retryable ||
        operation.status != XmppOperationStatus.failure) {
      return;
    }
    final accountJid = operation.accountJid;
    if (accountJid == null) return;
    final pending = _publicationRetries[accountJid];
    if (pending != null) return pending;
    final task = _retryPublication(accountJid, id);
    _publicationRetries[accountJid] = task;
    _setOperations(_operations);
    try {
      await task;
    } finally {
      if (identical(_publicationRetries[accountJid], task)) {
        _publicationRetries.remove(accountJid);
      }
      _setOperations(_operations);
    }
  }

  Future<void> _retryPublication(String accountJid, String operationId) async {
    try {
      await _xmppBase.retryEncryptionPublication(accountJid);
      _setOperations(
        _operations
            .where((operation) => operation.id != operationId)
            .toList(growable: false),
      );
    } on LegacyOmemoException catch (error) {
      if (error.failure != LegacyOmemoFailure.cancelled) {
        _failOperation(operationId, failure: error);
      }
    }
  }

  void dismissOperation(String id) {
    _setOperations(
      _operations
          .where(
            (operation) =>
                operation.id != id ||
                !operation.retryable ||
                operation.status != XmppOperationStatus.failure ||
                _publicationRetries.containsKey(operation.accountJid),
          )
          .toList(growable: false),
    );
  }

  void _discardPreviousSessionConfirmations() {
    if (_lifecycleEpoch == _xmppBase.lifecycleEpoch) return;
    _lifecycleEpoch = _xmppBase.lifecycleEpoch;
    for (final sub in _refreshCompletions.values) {
      unawaited(sub.cancel());
    }
    _refreshCompletions.clear();
    _clearInProgressOperations();
    _setOperations(
      _operations
          .where(
            (operation) =>
                !operation.retainFailure &&
                operation.kind != XmppOperationKind.draftSave &&
                !operation.retryable,
          )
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
      if (operation.status != XmppOperationStatus.inProgress ||
          operation.retryable) {
        continue;
      }
      final timeout = _maxDurationForOperationKind(operation.kind);
      final elapsed = now.difference(operation.startedAt);
      if (elapsed < timeout) {
        continue;
      }
      final active = _activeOperations.entries
          .where((entry) => entry.value.operationId == operation.id)
          .firstOrNull;
      final revision = active?.key.pubSubOperation?.progressRevision;
      if (active != null &&
          revision != null &&
          active.value.progressRevision != revision) {
        active.value.progressRevision = revision;
        _refreshOperationStartTime(operation.id, startedAt: now);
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

    final updatedOperations = List<XmppOperation>.of(_operations);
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
      if (operation.status != XmppOperationStatus.inProgress ||
          operation.retryable) {
        continue;
      }
      final expiresAt = operation.startedAt.add(
        _maxDurationForOperationKind(operation.kind),
      );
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
    _activeOperations.removeWhere(
      (_, batch) => batch.operationId == operation.id,
    );
  }

  @override
  Future<void> close() async {
    try {
      await Future.wait([
        _subscription.cancel(),
        _connectivitySubscription.cancel(),
      ]);
      await Future.wait(_publicationRetries.values);
    } finally {
      _staleOperationTimer?.cancel();
      _emitTimer?.cancel();
      _emitTimer = null;
      for (final timer in _completionTimers.values.toList(growable: false)) {
        timer.cancel();
      }
      _completionTimers.clear();
      await Future.wait(_refreshCompletions.values.map((sub) => sub.cancel()));
      _refreshCompletions.clear();
      for (final timer in _retentionTimers.values.toList(growable: false)) {
        timer.cancel();
      }
      _retentionTimers.clear();
      await super.close();
    }
  }
}

class _XmppOperationKey {
  const _XmppOperationKey({
    required this.kind,
    this.accountJid,
    this.pubSubOperation,
  });
  final XmppPubSubOperation? pubSubOperation;

  final XmppOperationKind kind;
  final String? accountJid;

  @override
  bool operator ==(Object other) {
    return other is _XmppOperationKey &&
        other.kind == kind &&
        other.accountJid == accountJid &&
        other.pubSubOperation == pubSubOperation;
  }

  @override
  int get hashCode => Object.hash(kind, accountJid, pubSubOperation);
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
  Object? failure;
  DateTime startedAt;
  int progressRevision = 0;
  int completionToken;
  final Map<({String? jid, int? deviceId}), _XmppOperationTargetBatch>
  targetBatches = <({String? jid, int? deviceId}), _XmppOperationTargetBatch>{};
  final Map<Object, ({String? jid, int? deviceId})?> _pendingOperationTokens =
      {};

  bool hasOperationToken(Object token) =>
      _pendingOperationTokens.containsKey(token);

  bool get hasCompleted =>
      hadSuccess ||
      hadFailure ||
      targetBatches.values.any(
        (target) => target.hadSuccess || target.hadFailure,
      );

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

  void start(
    ({String? jid, int? deviceId})? trackingTarget, {
    Object? operationToken,
  }) {
    if (operationToken != null) {
      _pendingOperationTokens[operationToken] = trackingTarget;
    }
    if (trackingTarget == null) {
      if (pendingCount == 0) {
        hadFailure = false;
        hadSuccess = false;
        failure = null;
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

  bool finish(XmppOperationEvent event) {
    final trackingTarget = event.trackingTarget;
    final operationToken = event.operationToken;
    if (operationToken != null) {
      if (!_pendingOperationTokens.containsKey(operationToken) ||
          _pendingOperationTokens[operationToken] != trackingTarget) {
        return false;
      }
      _pendingOperationTokens.remove(operationToken);
    } else {
      final correlatedPendingCount = _pendingOperationTokens.values
          .where((target) => target == trackingTarget)
          .length;
      final activeCount = trackingTarget == null
          ? pendingCount
          : targetBatches[trackingTarget]?.pendingCount;
      if (activeCount == null || activeCount <= correlatedPendingCount) {
        return false;
      }
    }
    if (!event.stage.isCancel && !event.isSuccess) failure = event.error;
    if (trackingTarget == null) {
      if (pendingCount <= 0) {
        return false;
      }
      pendingCount -= 1;
      if (!event.stage.isCancel) {
        hadSuccess = hadSuccess || event.isSuccess;
        hadFailure = hadFailure || !event.isSuccess;
      }
      return true;
    }

    final target = targetBatches[trackingTarget];
    if (target == null || target.pendingCount <= 0) {
      return false;
    }
    target.pendingCount -= 1;
    if (event.stage.isCancel) {
      if (target.pendingCount == 0 &&
          !target.hadSuccess &&
          !target.hadFailure) {
        targetBatches.remove(trackingTarget);
      }
    } else {
      target.hadSuccess = target.hadSuccess || event.isSuccess;
      target.hadFailure = target.hadFailure || !event.isSuccess;
    }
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
