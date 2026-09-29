// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_journal.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_sync_message.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/sync/calendar_snapshot_codec.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';
import 'package:axichat/src/common/safe_logging.dart';

const String _snapshotChecksumMismatchLog =
    'Snapshot checksum mismatch - ignoring snapshot';
const String _snapshotVersionUnsupportedLogPrefix =
    'Snapshot version unsupported - ignoring snapshot (version: ';
const String _snapshotVersionUnsupportedLogSuffix = ')';
const String _calendarSyncEntityTask = 'task';
const String _calendarSyncEntityDayEvent = 'day_event';
const String _calendarSyncEntityCriticalPath = 'critical_path';
const String _calendarSyncEntityJournal = 'journal';
const String _calendarSyncOperationAdd = 'add';
const String _calendarSyncOperationUpdate = 'update';
const String _calendarSyncOperationDelete = 'delete';
const Duration _calendarSyncFutureTimestampTolerance = Duration(minutes: 2);

enum CalendarSnapshotSyncOrigin {
  userInteraction,
  background;

  bool get emitsOperationEvents => this == background;

  CalendarSnapshotSyncOrigin merge(CalendarSnapshotSyncOrigin other) {
    if (this == userInteraction || other == userInteraction) {
      return userInteraction;
    }
    return background;
  }
}

class CalendarSyncManager {
  CalendarSyncManager({
    required CalendarModel Function() readModel,
    required Future<void> Function(CalendarModel) applyModel,
    Future<CalendarSnapshotPublishStatus> Function(
      CalendarModel model,
      CalendarSnapshotSyncOrigin origin,
    )?
    publishCalendarSnapshot,
    Future<bool> Function(CalendarSnapshotSyncOrigin origin)?
    refreshCalendarSnapshot,
    CalendarSyncState Function()? readSyncState,
    Future<void> Function(CalendarSyncState)? writeSyncState,
    Future<void> Function(CalendarSnapshotPublishStatus status)?
    onSnapshotPublishStatusChanged,
  }) : _readModel = readModel,
       _applyModel = applyModel,
       _publishCalendarSnapshot = publishCalendarSnapshot,
       _refreshCalendarSnapshot = refreshCalendarSnapshot,
       _readSyncState = readSyncState ?? CalendarSyncState.read,
       _writeSyncState = writeSyncState ?? ((s) => s.write()),
       _onSnapshotPublishStatusChanged = onSnapshotPublishStatusChanged;

  final CalendarModel Function() _readModel;
  final Future<void> Function(CalendarModel) _applyModel;
  final Future<CalendarSnapshotPublishStatus> Function(
    CalendarModel model,
    CalendarSnapshotSyncOrigin origin,
  )?
  _publishCalendarSnapshot;
  final Future<bool> Function(CalendarSnapshotSyncOrigin origin)?
  _refreshCalendarSnapshot;
  final CalendarSyncState Function() _readSyncState;
  final Future<void> Function(CalendarSyncState) _writeSyncState;
  final Future<void> Function(CalendarSnapshotPublishStatus status)?
  _onSnapshotPublishStatusChanged;
  final Completer<void> _detached = Completer<void>();

  void detach() {
    if (!_detached.isCompleted) _detached.complete();
  }

  CalendarSnapshotPublishStatus get snapshotPublishStatus =>
      _readSyncState().snapshotPublishStatus;

  Future<bool> onCalendarMessage(CalendarSyncInbound inbound) async {
    final message = inbound.message;
    try {
      final bool applied;
      switch (message.type) {
        case CalendarSyncType.request:
          applied = await _handleRequestMessage(message, inbound: inbound);
          break;
        case CalendarSyncType.full:
          applied = await _handleFullMessage(message, inbound: inbound);
          break;
        case CalendarSyncType.update:
          applied = await _handleUpdateMessage(message, inbound: inbound);
          break;
        case CalendarSyncType.snapshot:
          applied = await _handleSnapshotMessage(message, inbound: inbound);
          break;
        default:
          SafeLogging.debugLog(
            'Unknown calendar sync message type: ${message.type}',
          );
          throw CalendarSyncException(
            'Unknown sync message type: ${message.type}',
          );
      }
      return applied;
    } catch (e) {
      SafeLogging.debugLog(
        'Error handling calendar message: $e',
        name: 'CalendarSyncManager',
      );
      if (e is CalendarException) {
        rethrow;
      }
      throw CalendarSyncException(
        'Failed to process sync message',
        e.toString(),
      );
    }
  }

  Future<bool> _handleSnapshotMessage(
    CalendarSyncMessage message, {
    required CalendarSyncInbound inbound,
  }) async {
    try {
      final int? snapshotVersion = message.snapshotVersion;
      if (snapshotVersion != null &&
          snapshotVersion > CalendarSnapshotCodec.currentVersion) {
        SafeLogging.debugLog(
          '$_snapshotVersionUnsupportedLogPrefix'
          '$snapshotVersion'
          '$_snapshotVersionUnsupportedLogSuffix',
          name: 'CalendarSyncManager',
        );
        await _recordHandledMessage(inbound: inbound);
        return false;
      }
      final decodedSnapshot = inbound.snapshotResult;
      final inlineData = message.data;
      if (decodedSnapshot == null && inlineData == null) {
        await _recordHandledMessage(inbound: inbound);
        return false;
      }
      final snapshotChecksum =
          message.snapshotChecksum ??
          message.checksum ??
          decodedSnapshot?.checksum;

      SafeLogging.debugLog(
        'Applying snapshot (checksum: ${message.snapshotChecksum})',
        name: 'CalendarSyncManager',
      );

      final storedChecksum = decodedSnapshot != null
          ? decodedSnapshot.checksum
          : await _parseUpdateData<String>(
              inbound: inbound,
              description: 'snapshot checksum',
              parse: () => calendarChecksumFromStoredJson(inlineData!),
            );
      if (storedChecksum == null) return false;
      if ((message.snapshotChecksum != null &&
              message.snapshotChecksum != storedChecksum) ||
          (message.checksum != null && message.checksum != storedChecksum) ||
          (decodedSnapshot != null &&
              snapshotVersion != null &&
              snapshotVersion != decodedSnapshot.version)) {
        SafeLogging.debugLog(
          _snapshotChecksumMismatchLog,
          name: 'CalendarSyncManager',
        );
        await _recordHandledMessage(inbound: inbound);
        return false;
      }

      final remoteModel =
          decodedSnapshot?.model ??
          await _parseCalendarModel(
            inlineData!,
            inbound: inbound,
            description: 'snapshot',
          );
      if (remoteModel == null) return false;
      final localModel = _readModel();
      if (snapshotChecksum != null &&
          localModel.checksum == remoteModel.calculateChecksum()) {
        final CalendarSyncState state = _stateWithAdvancedCursor(
          _stateAfterSnapshotApplied(
            _readSyncState(),
            inbound: inbound,
            snapshotChecksum: snapshotChecksum,
          ),
          inbound,
        );
        await _writeSyncState(state);
        return true;
      }

      final mergedModel = normalizeCalendarModelForSync(
        localModel.mergeWith(remoteModel),
      );
      await _applyModel(mergedModel);

      final CalendarSyncState state = _stateWithAdvancedCursor(
        _stateAfterSnapshotApplied(
          _readSyncState(),
          inbound: inbound,
          snapshotChecksum: snapshotChecksum,
        ),
        inbound,
      );
      await _writeSyncState(state);
      return true;
    } catch (e) {
      SafeLogging.debugLog('Error handling snapshot message: $e');
    }
    return false;
  }

  CalendarSyncState _stateAfterSnapshotApplied(
    CalendarSyncState state, {
    required CalendarSyncInbound inbound,
    required String? snapshotChecksum,
  }) {
    final resetState = state.resetCounter();
    final trimmedChecksum = snapshotChecksum?.trim();
    if (trimmedChecksum == null || trimmedChecksum.isEmpty) {
      return resetState.copyWith(lastSnapshotChecksum: null);
    }
    if (!inbound.isFromMam) {
      return resetState.copyWith(lastSnapshotChecksum: trimmedChecksum);
    }
    return resetState.markSnapshotVerified(
      checksum: trimmedChecksum,
      stanzaId: inbound.stanzaId,
      verifiedAt: inbound.receivedAt,
    );
  }

  Future<bool> _handleRequestMessage(
    CalendarSyncMessage _, {
    required CalendarSyncInbound inbound,
  }) async {
    await _recordHandledMessage(inbound: inbound);
    return true;
  }

  Future<bool> _handleFullMessage(
    CalendarSyncMessage message, {
    required CalendarSyncInbound inbound,
  }) async {
    if (message.data == null) {
      await _recordHandledMessage(inbound: inbound);
      return false;
    }

    try {
      final remoteModel = await _parseCalendarModel(
        message.data!,
        inbound: inbound,
        description: 'full calendar',
      );
      if (remoteModel == null) {
        return false;
      }
      final localModel = _readModel();

      final localChecksum = _calculateChecksum(localModel.toJson());
      final remoteChecksum =
          message.checksum ?? _calculateChecksum(message.data!);

      if (localChecksum == remoteChecksum) {
        SafeLogging.debugLog('Calendars already in sync - no changes needed');
        await _recordHandledMessage(inbound: inbound);
        return true;
      }

      SafeLogging.debugLog(
        'Calendar conflict detected - merging models (local: $localChecksum, remote: $remoteChecksum)',
      );
      final mergedModel = normalizeCalendarModelForSync(
        localModel.mergeWith(remoteModel),
      );
      await _applyModel(mergedModel);
      await _recordHandledMessage(inbound: inbound);
      return true;
    } catch (e) {
      SafeLogging.debugLog('Error handling full calendar message: $e');
    }
    return false;
  }

  Future<bool> _handleUpdateMessage(
    CalendarSyncMessage message, {
    required CalendarSyncInbound inbound,
  }) async {
    if (message.data == null || message.taskId == null) {
      await _recordHandledMessage(inbound: inbound);
      return false;
    }

    try {
      bool applied = false;
      final String operation =
          message.operation ?? _calendarSyncOperationUpdate;
      if (!_isKnownUpdateOperation(operation)) {
        SafeLogging.debugLog('Unknown calendar operation: $operation');
        await _recordHandledMessage(inbound: inbound);
        return false;
      }
      switch (message.entity) {
        case _calendarSyncEntityDayEvent:
          final DayEvent? event = await _parseUpdateData<DayEvent>(
            inbound: inbound,
            description: _calendarSyncEntityDayEvent,
            parse: () => DayEvent.fromJson(message.data!),
          );
          if (event == null) {
            return false;
          }
          applied = await _mergeDayEvent(event, operation);
          break;
        case _calendarSyncEntityCriticalPath:
          final CalendarCriticalPath? path =
              await _parseUpdateData<CalendarCriticalPath>(
                inbound: inbound,
                description: _calendarSyncEntityCriticalPath,
                parse: () => CalendarCriticalPath.fromJson(message.data!),
              );
          if (path == null) {
            return false;
          }
          applied = await _mergeCriticalPath(path, operation);
          break;
        case _calendarSyncEntityJournal:
          final CalendarJournal? journal =
              await _parseUpdateData<CalendarJournal>(
                inbound: inbound,
                description: _calendarSyncEntityJournal,
                parse: () => CalendarJournal.fromJson(message.data!),
              );
          if (journal == null) {
            return false;
          }
          applied = await _mergeJournal(journal, operation);
          break;
        default:
          final CalendarTask? task = await _parseUpdateData<CalendarTask>(
            inbound: inbound,
            description: _calendarSyncEntityTask,
            parse: () => CalendarTask.fromJson(message.data!),
          );
          if (task == null) {
            return false;
          }
          applied = await _mergeTask(task, operation);
          break;
      }

      await _recordHandledMessage(inbound: inbound);
      return applied;
    } catch (e) {
      SafeLogging.debugLog('Error handling calendar update: $e');
    }
    return false;
  }

  bool _isKnownUpdateOperation(String operation) {
    return operation == _calendarSyncOperationAdd ||
        operation == _calendarSyncOperationUpdate ||
        operation == _calendarSyncOperationDelete;
  }

  Future<CalendarModel?> _parseCalendarModel(
    Map<String, dynamic> data, {
    required CalendarSyncInbound inbound,
    required String description,
  }) async {
    try {
      return CalendarModel.fromJson(data);
    } on Exception catch (error) {
      SafeLogging.debugLog(
        'Invalid calendar $description payload: $error',
        name: 'CalendarSyncManager',
      );
      await _recordHandledMessage(inbound: inbound);
      return null;
    }
  }

  Future<T?> _parseUpdateData<T>({
    required CalendarSyncInbound inbound,
    required String description,
    required T Function() parse,
  }) async {
    try {
      return parse();
    } on Exception catch (error) {
      SafeLogging.debugLog(
        'Invalid calendar update payload for $description: $error',
        name: 'CalendarSyncManager',
      );
      await _recordHandledMessage(inbound: inbound);
      return null;
    }
  }

  Future<void> _recordHandledMessage({
    required CalendarSyncInbound inbound,
  }) async {
    final CalendarSyncState previous = _readSyncState();
    final CalendarSyncState state = _stateWithAdvancedCursor(previous, inbound);
    if (state == previous) {
      return;
    }
    await _writeSyncState(state);
  }

  CalendarSyncState _stateWithAdvancedCursor(
    CalendarSyncState state,
    CalendarSyncInbound inbound,
  ) {
    final DateTime? rawPrevious =
        state.lastHandledTimestamp ?? state.lastAppliedTimestamp;
    final DateTime? previous = rawPrevious == null
        ? null
        : _boundSyncInstant(rawPrevious);
    final CalendarSyncState normalizedState =
        previous == null ||
            (rawPrevious != null &&
                _compareSyncInstants(previous, rawPrevious) == 0)
        ? state
        : state.copyWith(
            lastAppliedTimestamp: previous,
            lastHandledTimestamp: previous,
          );
    final DateTime candidate = _trustedInboundCursorTimestamp(inbound);
    if (previous != null &&
        !_isSyncInstantAfter(candidate, previous) &&
        (!_isSameSyncInstant(candidate, previous) ||
            inbound.stanzaId == null ||
            inbound.stanzaId == state.lastHandledStanzaId)) {
      return normalizedState;
    }
    return normalizedState.copyWith(
      lastAppliedTimestamp: candidate,
      lastAppliedStanzaId: inbound.stanzaId,
      lastHandledTimestamp: candidate,
      lastHandledStanzaId: inbound.stanzaId,
      coverageStatus: CalendarArchiveCoverageStatus.incomplete,
    );
  }

  DateTime _trustedInboundCursorTimestamp(CalendarSyncInbound inbound) {
    final DateTime trustedTimestamp = inbound.receivedAt == null
        ? _syncNowUtc()
        : inbound.receivedAt!.toUtc();
    return _boundSyncInstant(trustedTimestamp);
  }

  Future<void> _markSnapshotPublishStatus(
    CalendarSnapshotPublishStatus status,
  ) async {
    if (_detached.isCompleted) return;
    final current = _readSyncState();
    if (current.snapshotPublishStatus == status) {
      return;
    }
    final state = switch (status) {
      CalendarSnapshotPublishStatus.idle => current.markSnapshotPublishIdle(),
      CalendarSnapshotPublishStatus.pending =>
        current.markSnapshotPublishPending(),
      CalendarSnapshotPublishStatus.blocked =>
        current.markSnapshotPublishBlocked(),
    };
    await _writeSyncState(state);
    await _notifySnapshotPublishStatus(status);
  }

  Future<void> _notifySnapshotPublishStatus(
    CalendarSnapshotPublishStatus status,
  ) async {
    if (_detached.isCompleted) return;
    final notify = _onSnapshotPublishStatusChanged;
    if (notify == null) {
      return;
    }
    await notify(status);
  }

  Future<bool> requestFullSync() async {
    if (_detached.isCompleted) return false;
    final refreshCalendarSnapshot = _refreshCalendarSnapshot;
    if (refreshCalendarSnapshot == null) {
      return false;
    }
    return Future.any([
      refreshCalendarSnapshot(CalendarSnapshotSyncOrigin.userInteraction),
      _detached.future.then((_) => false),
    ]);
  }

  Future<bool> publishCurrentSnapshot() async {
    if (_detached.isCompleted) return false;
    return publishPersistedSnapshot(_readModel());
  }

  Future<bool> publishPersistedSnapshot(CalendarModel model) => Future.any([
    _publishSnapshot(model, CalendarSnapshotSyncOrigin.userInteraction),
    _detached.future.then((_) => false),
  ]);

  Future<void> flushPending() async {
    if (_detached.isCompleted) return;
    final refreshCalendarSnapshot = _refreshCalendarSnapshot;
    if (refreshCalendarSnapshot != null) {
      await Future.any([
        refreshCalendarSnapshot(CalendarSnapshotSyncOrigin.background),
        _detached.future.then((_) => false),
      ]);
    }
  }

  Future<bool> _publishSnapshot(
    CalendarModel model,
    CalendarSnapshotSyncOrigin origin,
  ) async {
    if (_detached.isCompleted) return false;
    final publishCalendarSnapshot = _publishCalendarSnapshot;
    if (publishCalendarSnapshot == null) {
      return false;
    }
    await _markSnapshotPublishStatus(CalendarSnapshotPublishStatus.pending);
    if (_detached.isCompleted) return false;
    final status = await Future.any<CalendarSnapshotPublishStatus?>([
      publishCalendarSnapshot(normalizeCalendarModelForSync(model), origin),
      _detached.future.then((_) => null),
    ]);
    if (status == null || _detached.isCompleted) return false;
    await _markSnapshotPublishStatus(status);
    return status == CalendarSnapshotPublishStatus.idle;
  }

  String _calculateChecksum(Map<String, dynamic> data) {
    final jsonString = json.encode(data);
    final bytes = utf8.encode(jsonString);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  Future<bool> _mergeTask(CalendarTask remoteTask, String operation) async {
    final CalendarTask normalizedRemoteTask = _normalizeTaskForSync(remoteTask);
    final DateTime remoteModifiedAt = _resolveRemoteModifiedAt(
      normalizedRemoteTask.modifiedAt,
    );
    final CalendarTask resolvedRemoteTask =
        _compareSyncInstants(
              normalizedRemoteTask.modifiedAt,
              remoteModifiedAt,
            ) ==
            0
        ? normalizedRemoteTask
        : normalizedRemoteTask.copyWith(modifiedAt: remoteModifiedAt);

    final CalendarModel currentModel = _readModel();
    ({CalendarModel model, bool applied}) mergeResult;
    switch (operation) {
      case _calendarSyncOperationAdd:
      case _calendarSyncOperationUpdate:
        mergeResult = currentModel.mergeRemoteTask(
          resolvedRemoteTask,
          deleted: false,
        );
        break;
      case _calendarSyncOperationDelete:
        mergeResult = currentModel.mergeRemoteTask(
          resolvedRemoteTask,
          deleted: true,
        );
        break;
      default:
        SafeLogging.debugLog('Unknown task operation: $operation');
        return false;
    }

    if (!mergeResult.applied) {
      return false;
    }
    await _applyModel(mergeResult.model);
    return true;
  }

  Future<bool> _mergeDayEvent(DayEvent remoteEvent, String operation) async {
    final DayEvent normalizedRemoteEvent = _normalizeDayEventForSync(
      remoteEvent,
    );
    final DateTime remoteModifiedAt = _resolveRemoteModifiedAt(
      normalizedRemoteEvent.modifiedAt,
    );
    final DayEvent resolvedRemoteEvent =
        _compareSyncInstants(
              normalizedRemoteEvent.modifiedAt,
              remoteModifiedAt,
            ) ==
            0
        ? normalizedRemoteEvent
        : normalizedRemoteEvent.copyWith(modifiedAt: remoteModifiedAt);

    final CalendarModel currentModel = _readModel();
    ({CalendarModel model, bool applied}) mergeResult;
    switch (operation) {
      case _calendarSyncOperationAdd:
      case _calendarSyncOperationUpdate:
        mergeResult = currentModel.mergeRemoteDayEvent(
          resolvedRemoteEvent,
          deleted: false,
        );
        break;
      case _calendarSyncOperationDelete:
        mergeResult = currentModel.mergeRemoteDayEvent(
          resolvedRemoteEvent,
          deleted: true,
        );
        break;
      default:
        SafeLogging.debugLog('Unknown day event operation: $operation');
        return false;
    }

    if (!mergeResult.applied) {
      return false;
    }
    await _applyModel(mergeResult.model);
    return true;
  }

  Future<bool> _mergeCriticalPath(
    CalendarCriticalPath remotePath,
    String operation,
  ) async {
    final CalendarCriticalPath normalizedRemotePath = _normalizePathForSync(
      remotePath,
    );
    final DateTime remoteModifiedAt = _resolveRemoteModifiedAt(
      normalizedRemotePath.modifiedAt,
    );
    final CalendarCriticalPath resolvedRemotePath =
        _compareSyncInstants(
              normalizedRemotePath.modifiedAt,
              remoteModifiedAt,
            ) ==
            0
        ? normalizedRemotePath
        : normalizedRemotePath.copyWith(modifiedAt: remoteModifiedAt);

    final CalendarModel currentModel = _readModel();
    ({CalendarModel model, bool applied}) mergeResult;
    switch (operation) {
      case _calendarSyncOperationAdd:
      case _calendarSyncOperationUpdate:
        mergeResult = currentModel.mergeRemoteCriticalPath(
          resolvedRemotePath,
          deleted: false,
        );
        break;
      case _calendarSyncOperationDelete:
        mergeResult = currentModel.mergeRemoteCriticalPath(
          resolvedRemotePath,
          deleted: true,
        );
        break;
      default:
        SafeLogging.debugLog('Unknown critical path operation: $operation');
        return false;
    }

    if (!mergeResult.applied) {
      return false;
    }
    await _applyModel(mergeResult.model);
    return true;
  }

  Future<bool> _mergeJournal(
    CalendarJournal remoteJournal,
    String operation,
  ) async {
    final CalendarJournal normalizedRemoteJournal = _normalizeJournalForSync(
      remoteJournal,
    );
    final DateTime remoteModifiedAt = _resolveRemoteModifiedAt(
      normalizedRemoteJournal.modifiedAt,
    );
    final CalendarJournal resolvedRemoteJournal =
        _compareSyncInstants(
              normalizedRemoteJournal.modifiedAt,
              remoteModifiedAt,
            ) ==
            0
        ? normalizedRemoteJournal
        : normalizedRemoteJournal.copyWith(modifiedAt: remoteModifiedAt);

    final CalendarModel currentModel = _readModel();
    ({CalendarModel model, bool applied}) mergeResult;
    switch (operation) {
      case _calendarSyncOperationAdd:
      case _calendarSyncOperationUpdate:
        mergeResult = currentModel.mergeRemoteJournal(
          resolvedRemoteJournal,
          deleted: false,
        );
        break;
      case _calendarSyncOperationDelete:
        mergeResult = currentModel.mergeRemoteJournal(
          resolvedRemoteJournal,
          deleted: true,
        );
        break;
      default:
        SafeLogging.debugLog('Unknown journal operation: $operation');
        return false;
    }

    if (!mergeResult.applied) {
      return false;
    }
    await _applyModel(mergeResult.model);
    return true;
  }
}

DateTime _syncNowUtc() => DateTime.now().toUtc();

DateTime _normalizeSyncInstant(DateTime value) => value.toUtc();

int _compareSyncInstants(DateTime first, DateTime second) {
  final int firstMicros = _normalizeSyncInstant(first).microsecondsSinceEpoch;
  final int secondMicros = _normalizeSyncInstant(second).microsecondsSinceEpoch;
  if (firstMicros > secondMicros) {
    return 1;
  }
  if (firstMicros < secondMicros) {
    return -1;
  }
  return 0;
}

bool _isSyncInstantAfter(DateTime candidate, DateTime reference) =>
    _compareSyncInstants(candidate, reference) > 0;

bool _isSameSyncInstant(DateTime candidate, DateTime reference) =>
    _compareSyncInstants(candidate, reference) == 0;

DateTime _boundSyncInstant(DateTime value) {
  final DateTime normalized = _normalizeSyncInstant(value);
  final DateTime now = _syncNowUtc();
  final DateTime maxFuture = now.add(_calendarSyncFutureTimestampTolerance);
  if (_isSyncInstantAfter(normalized, maxFuture)) {
    return now;
  }
  return normalized;
}

DateTime _resolveRemoteModifiedAt(DateTime entityModifiedAt) =>
    _normalizeSyncInstant(entityModifiedAt);

CalendarIcsMeta? _normalizeIcsMetaForSync(CalendarIcsMeta? meta) {
  if (meta == null) {
    return null;
  }
  return meta.copyWith(
    dtStamp: meta.dtStamp == null ? null : _normalizeSyncInstant(meta.dtStamp!),
    created: meta.created == null ? null : _normalizeSyncInstant(meta.created!),
    lastModified: meta.lastModified == null
        ? null
        : _normalizeSyncInstant(meta.lastModified!),
  );
}

CalendarTask _normalizeTaskForSync(CalendarTask task) {
  return task.copyWith(
    createdAt: _normalizeSyncInstant(task.createdAt),
    modifiedAt: _normalizeSyncInstant(task.modifiedAt),
    icsMeta: _normalizeIcsMetaForSync(task.icsMeta),
  );
}

DayEvent _normalizeDayEventForSync(DayEvent event) {
  return event.copyWith(
    createdAt: _normalizeSyncInstant(event.createdAt),
    modifiedAt: _normalizeSyncInstant(event.modifiedAt),
    icsMeta: _normalizeIcsMetaForSync(event.icsMeta),
  );
}

CalendarJournal _normalizeJournalForSync(CalendarJournal journal) {
  return journal.copyWith(
    createdAt: _normalizeSyncInstant(journal.createdAt),
    modifiedAt: _normalizeSyncInstant(journal.modifiedAt),
    icsMeta: _normalizeIcsMetaForSync(journal.icsMeta),
  );
}

CalendarCriticalPath _normalizePathForSync(CalendarCriticalPath path) {
  return path.copyWith(
    createdAt: _normalizeSyncInstant(path.createdAt),
    modifiedAt: _normalizeSyncInstant(path.modifiedAt),
  );
}

CalendarAvailability _normalizeAvailabilityForSync(CalendarAvailability value) {
  return value.copyWith(icsMeta: _normalizeIcsMetaForSync(value.icsMeta));
}

Map<String, DateTime> _normalizeTimestampMap(Map<String, DateTime> source) {
  final Map<String, DateTime> normalized = <String, DateTime>{};
  for (final MapEntry<String, DateTime> entry in source.entries) {
    normalized[entry.key] = _normalizeSyncInstant(entry.value);
  }
  return normalized;
}

CalendarModel normalizeCalendarModelForSync(CalendarModel model) {
  final Map<String, CalendarTask> normalizedTasks = <String, CalendarTask>{};
  for (final MapEntry<String, CalendarTask> entry in model.tasks.entries) {
    normalizedTasks[entry.key] = _normalizeTaskForSync(entry.value);
  }
  final Map<String, DayEvent> normalizedDayEvents = <String, DayEvent>{};
  for (final MapEntry<String, DayEvent> entry in model.dayEvents.entries) {
    normalizedDayEvents[entry.key] = _normalizeDayEventForSync(entry.value);
  }
  final Map<String, CalendarJournal> normalizedJournals =
      <String, CalendarJournal>{};
  for (final MapEntry<String, CalendarJournal> entry
      in model.journals.entries) {
    normalizedJournals[entry.key] = _normalizeJournalForSync(entry.value);
  }
  final Map<String, CalendarCriticalPath> normalizedPaths =
      <String, CalendarCriticalPath>{};
  for (final MapEntry<String, CalendarCriticalPath> entry
      in model.criticalPaths.entries) {
    normalizedPaths[entry.key] = _normalizePathForSync(entry.value);
  }
  final Map<String, CalendarAvailability> normalizedAvailability =
      <String, CalendarAvailability>{};
  for (final MapEntry<String, CalendarAvailability> entry
      in model.availability.entries) {
    normalizedAvailability[entry.key] = _normalizeAvailabilityForSync(
      entry.value,
    );
  }

  final CalendarModel normalized = model.copyWith(
    tasks: normalizedTasks,
    dayEvents: normalizedDayEvents,
    journals: normalizedJournals,
    criticalPaths: normalizedPaths,
    availability: normalizedAvailability,
    deletedTaskIds: _normalizeTimestampMap(model.deletedTaskIds),
    deletedDayEventIds: _normalizeTimestampMap(model.deletedDayEventIds),
    deletedJournalIds: _normalizeTimestampMap(model.deletedJournalIds),
    deletedCriticalPathIds: _normalizeTimestampMap(
      model.deletedCriticalPathIds,
    ),
    lastModified: _normalizeSyncInstant(model.lastModified),
  );
  return normalized.copyWith(checksum: normalized.calculateChecksum());
}
