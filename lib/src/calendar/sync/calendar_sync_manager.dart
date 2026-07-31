// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_journal.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_sync_message.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/storage/models/chat_models.dart';
import 'package:axichat/src/calendar/sync/calendar_snapshot_codec.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';
import 'package:axichat/src/common/safe_logging.dart';

const String _snapshotFallbackName =
    'calendar_snapshot${CalendarSnapshotCodec.fileExtension}';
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

enum _CalendarOutboundUpdateResult {
  sentUpdate,
  coveredBySnapshot,
  waitingForSnapshot;

  bool get shouldIncrementSnapshotCounter => this == sentUpdate;
}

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
  static const int _snapshotThreshold = 100;

  CalendarSyncManager({
    required CalendarModel Function() readModel,
    required Future<void> Function(CalendarModel) applyModel,
    required Future<void> Function(CalendarSyncOutbound) sendCalendarMessage,
    Future<CalendarSnapshotPublishStatus> Function(
      CalendarModel model,
      CalendarSnapshotSyncOrigin origin,
    )?
    publishCalendarSnapshot,
    Future<bool> Function(CalendarSnapshotSyncOrigin origin)?
    refreshCalendarSnapshot,
    Future<void> Function(ChatPrimaryView primaryView)? applyRoomPrimaryView,
    Future<CalendarSnapshotUploadResult> Function(File file)? sendSnapshotFile,
    CalendarSyncState Function()? readSyncState,
    Future<void> Function(CalendarSyncState)? writeSyncState,
    Future<void> Function(CalendarSnapshotPublishStatus status)?
    onSnapshotPublishStatusChanged,
  }) : _readModel = readModel,
       _applyModel = applyModel,
       _sendCalendarMessage = sendCalendarMessage,
       _publishCalendarSnapshot = publishCalendarSnapshot,
       _refreshCalendarSnapshot = refreshCalendarSnapshot,
       _applyRoomPrimaryView = applyRoomPrimaryView,
       _sendSnapshotFile = sendSnapshotFile,
       _readSyncState = readSyncState ?? CalendarSyncState.read,
       _writeSyncState = writeSyncState ?? ((s) => s.write()),
       _onSnapshotPublishStatusChanged = onSnapshotPublishStatusChanged;

  final CalendarModel Function() _readModel;
  final Future<void> Function(CalendarModel) _applyModel;
  final Future<void> Function(CalendarSyncOutbound) _sendCalendarMessage;
  final Future<CalendarSnapshotPublishStatus> Function(
    CalendarModel model,
    CalendarSnapshotSyncOrigin origin,
  )?
  _publishCalendarSnapshot;
  final Future<bool> Function(CalendarSnapshotSyncOrigin origin)?
  _refreshCalendarSnapshot;
  final Future<void> Function(ChatPrimaryView primaryView)?
  _applyRoomPrimaryView;
  final Future<CalendarSnapshotUploadResult> Function(File file)?
  _sendSnapshotFile;
  final CalendarSyncState Function() _readSyncState;
  final Future<void> Function(CalendarSyncState) _writeSyncState;
  final Future<void> Function(CalendarSnapshotPublishStatus status)?
  _onSnapshotPublishStatusChanged;
  final ListQueue<
    ({CalendarSyncOutbound outbound, Future<void> Function()? onSent})
  >
  _pendingEnvelopes =
      ListQueue<
        ({CalendarSyncOutbound outbound, Future<void> Function()? onSent})
      >();
  Future<void>? _pendingFlush;

  /// Handles an incoming calendar sync message.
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
      await _publishCurrentSnapshotAfterLegacyInbound(
        applied: applied,
        inbound: inbound,
      );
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

  /// Handles a snapshot message by merging the attached model.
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
      final remoteModel =
          decodedSnapshot?.model ??
          await _parseCalendarModel(
            inlineData!,
            inbound: inbound,
            description: 'snapshot',
          );
      if (remoteModel == null) {
        return false;
      }
      final localModel = _readModel();
      final snapshotChecksum =
          message.snapshotChecksum ??
          message.checksum ??
          decodedSnapshot?.checksum;

      SafeLogging.debugLog(
        'Applying snapshot (checksum: ${message.snapshotChecksum})',
        name: 'CalendarSyncManager',
      );

      if (snapshotChecksum != null &&
          snapshotChecksum != remoteModel.calculateChecksum()) {
        SafeLogging.debugLog(
          _snapshotChecksumMismatchLog,
          name: 'CalendarSyncManager',
        );
        await _recordHandledMessage(inbound: inbound);
        return false;
      }

      if (snapshotChecksum != null && localModel.checksum == snapshotChecksum) {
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
    try {
      if (_publishCalendarSnapshot != null) {
        if (inbound.isFromMam) {
          await _recordHandledMessage(inbound: inbound);
          return true;
        }
        if (await _publishCurrentSnapshot(
          CalendarSnapshotSyncOrigin.background,
        )) {
          await _recordHandledMessage(inbound: inbound);
          return true;
        }
      }
      await _flushPendingEnvelopes();
      final sent = await _maybeSendSnapshot();
      await _recordHandledMessage(inbound: inbound);
      return sent;
    } catch (e) {
      SafeLogging.debugLog(
        'Error handling request message: $e',
        name: 'CalendarSyncManager',
      );
      throw CalendarSyncException('Failed to send calendar data', e.toString());
    }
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

      // Use checksum for conflict detection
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
        case CalendarSyncMessage.roomPrimaryViewEntity:
          applied = await _mergeRoomPrimaryView(message, operation);
          break;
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

  Future<bool> _mergeRoomPrimaryView(
    CalendarSyncMessage message,
    String operation,
  ) async {
    if (operation == _calendarSyncOperationDelete) {
      return false;
    }
    final ChatPrimaryView? primaryView = message.roomPrimaryView;
    final applyRoomPrimaryView = _applyRoomPrimaryView;
    if (primaryView == null || applyRoomPrimaryView == null) {
      return false;
    }
    await applyRoomPrimaryView(primaryView);
    return true;
  }

  /// Records that an archive envelope was deterministically handled.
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

  /// Increments the update counter and sends a snapshot if threshold reached.
  Future<void> _incrementCounterAndMaybeSnapshot({
    required bool allowSnapshot,
  }) async {
    if (!allowSnapshot) return;
    final state = _readSyncState().incrementCounter();
    await _writeSyncState(state);

    if (state.updatesSinceSnapshot >= _snapshotThreshold) {
      await _maybeSendSnapshot(allowPendingRetry: false);
    }
  }

  /// Sends a snapshot if the calendar has content and snapshot sending is available.
  Future<bool> _maybeSendSnapshot({bool allowPendingRetry = true}) async {
    final CalendarModel model = normalizeCalendarModelForSync(_readModel());
    if (!model.hasCalendarData) {
      return false;
    }
    final currentStatus = _readSyncState().snapshotPublishStatus;
    if (!allowPendingRetry &&
        currentStatus != CalendarSnapshotPublishStatus.idle) {
      return false;
    }
    final inlineSnapshot = await _buildInlineSnapshotOutbound(model);
    final sendSnapshot = _sendSnapshotFile;
    if (sendSnapshot == null) {
      if (_canSendInlineEnvelope(inlineSnapshot.outbound)) {
        return _sendInlineSnapshotOutbound(inlineSnapshot);
      }
      await _markSnapshotPublishStatus(CalendarSnapshotPublishStatus.pending);
      return false;
    }

    File? file;
    try {
      final tempDir = await getTemporaryDirectory();
      file = await CalendarSnapshotCodec.encodeToFile(
        model,
        directory: tempDir,
      );
      final result = await sendSnapshot(file);
      if (result.version != CalendarSnapshotCodec.currentVersion ||
          result.checksum != inlineSnapshot.checksum) {
        throw const FormatException(
          'Calendar snapshot upload validation failed.',
        );
      }
      final syncMessage = CalendarSyncMessage.snapshot(
        snapshotChecksum: result.checksum,
        snapshotVersion: result.version,
        snapshotUrl: result.url,
      );
      final messageJson = jsonEncode({'calendar_sync': syncMessage.toJson()});
      try {
        await _sendEnvelope(
          CalendarSyncOutbound(
            envelope: messageJson,
            attachment: CalendarSyncAttachment(
              url: result.url,
              fileName: _snapshotAttachmentName(file),
              mimeType: CalendarSnapshotCodec.mimeType,
            ),
          ),
          onSent: () => _markSnapshotSent(result.checksum),
        );
      } on Exception catch (error) {
        SafeLogging.debugLog(
          'Queued calendar snapshot after send error: $error',
          name: 'CalendarSyncManager',
        );
        await _markSnapshotPublishStatus(CalendarSnapshotPublishStatus.pending);
        return false;
      }
      SafeLogging.debugLog(
        'Sent calendar snapshot (checksum: ${result.checksum})',
        name: 'CalendarSyncManager',
      );
      return true;
    } on CalendarSnapshotTooLargeException catch (e) {
      if (_canSendInlineEnvelope(inlineSnapshot.outbound)) {
        return _sendInlineSnapshotOutbound(inlineSnapshot);
      }
      SafeLogging.debugLog(
        'Error sending snapshot: $e',
        name: 'CalendarSyncManager',
      );
      await _markSnapshotPublishStatus(CalendarSnapshotPublishStatus.blocked);
    } on Exception catch (e) {
      SafeLogging.debugLog(
        'Error sending snapshot: $e',
        name: 'CalendarSyncManager',
      );
      if (_canSendInlineEnvelope(inlineSnapshot.outbound)) {
        return _sendInlineSnapshotOutbound(inlineSnapshot);
      }
      await _markSnapshotPublishStatus(CalendarSnapshotPublishStatus.pending);
    } finally {
      if (file != null && await file.exists()) {
        await file.delete();
      }
    }
    return false;
  }

  Future<({CalendarSyncOutbound outbound, String checksum})>
  _buildInlineSnapshotOutbound(CalendarModel model) async {
    final checksum = await CalendarSnapshotCodec.computeChecksumAsync(model);
    final syncMessage = CalendarSyncMessage(
      type: CalendarSyncType.snapshot,
      timestamp: _syncNowUtc(),
      data: model.copyWith(checksum: checksum).toJson(),
      checksum: checksum,
      isSnapshot: true,
      snapshotChecksum: checksum,
      snapshotVersion: CalendarSnapshotCodec.currentVersion,
    );

    final messageJson = jsonEncode({'calendar_sync': syncMessage.toJson()});
    return (
      outbound: CalendarSyncOutbound(envelope: messageJson),
      checksum: checksum,
    );
  }

  Future<bool> _sendInlineSnapshotOutbound(
    ({CalendarSyncOutbound outbound, String checksum}) snapshot,
  ) async {
    try {
      await _sendEnvelope(
        snapshot.outbound,
        onSent: () => _markSnapshotSent(snapshot.checksum),
      );
      SafeLogging.debugLog(
        'Sent inline calendar snapshot (checksum: ${snapshot.checksum})',
        name: 'CalendarSyncManager',
      );
      return true;
    } on Exception catch (error) {
      SafeLogging.debugLog(
        'Queued inline calendar snapshot after send error: $error',
        name: 'CalendarSyncManager',
      );
      await _markSnapshotPublishStatus(CalendarSnapshotPublishStatus.pending);
    }
    return false;
  }

  Future<void> _markSnapshotSent(String checksum) async {
    final state = _readSyncState().resetCounter().markSnapshotPublished(
      checksum,
    );
    await _writeSyncState(state);
    await _notifySnapshotPublishStatus(CalendarSnapshotPublishStatus.idle);
  }

  Future<void> _markSnapshotPublishStatus(
    CalendarSnapshotPublishStatus status,
  ) async {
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
    final notify = _onSnapshotPublishStatusChanged;
    if (notify == null) {
      return;
    }
    await notify(status);
  }

  /// Send task update to other devices
  Future<void> sendTaskUpdate(CalendarTask task, String operation) async {
    if (_publishCalendarSnapshot != null &&
        await _publishCurrentSnapshot(
          CalendarSnapshotSyncOrigin.userInteraction,
        )) {
      return;
    }
    final CalendarTask normalizedTask = _normalizeTaskForSync(task);
    final result = await _queueUpdate(
      payloadId: normalizedTask.id,
      operation: operation,
      timestamp: _resolveRemoteModifiedAt(normalizedTask.modifiedAt),
      data: normalizedTask.toJson(),
      entity: _calendarSyncEntityTask,
    );
    if (result.shouldIncrementSnapshotCounter) {
      await _incrementCounterAndMaybeSnapshot(allowSnapshot: true);
    }
  }

  Future<void> sendDayEventUpdate(DayEvent event, String operation) async {
    if (_publishCalendarSnapshot != null &&
        await _publishCurrentSnapshot(
          CalendarSnapshotSyncOrigin.userInteraction,
        )) {
      return;
    }
    final DayEvent normalizedEvent = _normalizeDayEventForSync(event);
    final result = await _queueUpdate(
      payloadId: normalizedEvent.id,
      operation: operation,
      timestamp: _resolveRemoteModifiedAt(normalizedEvent.modifiedAt),
      data: normalizedEvent.toJson(),
      entity: _calendarSyncEntityDayEvent,
    );
    if (result.shouldIncrementSnapshotCounter) {
      await _incrementCounterAndMaybeSnapshot(allowSnapshot: true);
    }
  }

  Future<void> sendJournalUpdate(
    CalendarJournal journal,
    String operation,
  ) async {
    if (_publishCalendarSnapshot != null &&
        await _publishCurrentSnapshot(
          CalendarSnapshotSyncOrigin.userInteraction,
        )) {
      return;
    }
    final CalendarJournal normalizedJournal = _normalizeJournalForSync(journal);
    final result = await _queueUpdate(
      payloadId: normalizedJournal.id,
      operation: operation,
      timestamp: _resolveRemoteModifiedAt(normalizedJournal.modifiedAt),
      data: normalizedJournal.toJson(),
      entity: _calendarSyncEntityJournal,
    );
    if (result.shouldIncrementSnapshotCounter) {
      await _incrementCounterAndMaybeSnapshot(allowSnapshot: true);
    }
  }

  /// Send critical path update to other devices
  Future<void> sendCriticalPathUpdate(
    CalendarCriticalPath path,
    String operation,
  ) async {
    if (_publishCalendarSnapshot != null &&
        await _publishCurrentSnapshot(
          CalendarSnapshotSyncOrigin.userInteraction,
        )) {
      return;
    }
    final CalendarCriticalPath normalizedPath = _normalizePathForSync(path);
    final result = await _queueUpdate(
      payloadId: normalizedPath.id,
      operation: operation,
      timestamp: _resolveRemoteModifiedAt(normalizedPath.modifiedAt),
      data: normalizedPath.toJson(),
      entity: _calendarSyncEntityCriticalPath,
    );
    if (result.shouldIncrementSnapshotCounter) {
      await _incrementCounterAndMaybeSnapshot(allowSnapshot: true);
    }
  }

  /// Request a calendar snapshot from other devices.
  Future<void> requestFullSync() async {
    final refreshCalendarSnapshot = _refreshCalendarSnapshot;
    if (refreshCalendarSnapshot != null &&
        await refreshCalendarSnapshot(
          CalendarSnapshotSyncOrigin.userInteraction,
        )) {
      return;
    }
    await _flushPendingEnvelopes();
    final syncMessage = CalendarSyncMessage.request();

    final messageJson = jsonEncode({'calendar_sync': syncMessage.toJson()});
    await _sendEnvelope(CalendarSyncOutbound(envelope: messageJson));
  }

  /// Push a calendar snapshot to other devices.
  Future<void> pushFullSync() async {
    if (_publishCalendarSnapshot != null &&
        await _publishCurrentSnapshot(
          CalendarSnapshotSyncOrigin.userInteraction,
        )) {
      return;
    }
    await _flushPendingEnvelopes();
    await _maybeSendSnapshot();
  }

  Future<void> flushPending() async {
    final refreshCalendarSnapshot = _refreshCalendarSnapshot;
    if (refreshCalendarSnapshot != null &&
        await refreshCalendarSnapshot(CalendarSnapshotSyncOrigin.background)) {
      return;
    }
    await _flushPendingEnvelopes();
    if (_readSyncState().snapshotPublishStatus ==
        CalendarSnapshotPublishStatus.pending) {
      await _maybeSendSnapshot();
    }
  }

  Future<bool> _publishCurrentSnapshot(
    CalendarSnapshotSyncOrigin origin,
  ) async {
    final publishCalendarSnapshot = _publishCalendarSnapshot;
    if (publishCalendarSnapshot == null) {
      return false;
    }
    final model = normalizeCalendarModelForSync(_readModel());
    final status = await publishCalendarSnapshot(model, origin);
    await _markSnapshotPublishStatus(status);
    return status == CalendarSnapshotPublishStatus.idle;
  }

  Future<void> _publishCurrentSnapshotAfterLegacyInbound({
    required bool applied,
    required CalendarSyncInbound inbound,
  }) async {
    if (!applied ||
        inbound.isFromMam ||
        inbound.message.type == CalendarSyncType.request ||
        _publishCalendarSnapshot == null) {
      return;
    }
    await _publishCurrentSnapshot(CalendarSnapshotSyncOrigin.background);
  }

  Future<_CalendarOutboundUpdateResult> _queueUpdate({
    required String payloadId,
    required String operation,
    required DateTime timestamp,
    required Map<String, dynamic> data,
    required String entity,
  }) async {
    final CalendarSyncMessage syncMessage = CalendarSyncMessage(
      type: CalendarSyncType.update,
      timestamp: _normalizeSyncInstant(timestamp),
      taskId: payloadId,
      operation: operation,
      data: data,
      entity: entity.trim().isEmpty ? _calendarSyncEntityTask : entity,
    );

    final String messageJson = jsonEncode({
      'calendar_sync': syncMessage.toJson(),
    });
    final outbound = CalendarSyncOutbound(envelope: messageJson);
    if (!_canSendInlineEnvelope(outbound)) {
      final sent = await _maybeSendSnapshot();
      return sent
          ? _CalendarOutboundUpdateResult.coveredBySnapshot
          : _CalendarOutboundUpdateResult.waitingForSnapshot;
    }
    await _sendEnvelope(outbound);
    return _CalendarOutboundUpdateResult.sentUpdate;
  }

  bool _canSendInlineEnvelope(CalendarSyncOutbound outbound) {
    return utf8.encode(outbound.envelope).length <=
            CalendarSyncMessage.maxEnvelopeLength &&
        CalendarSyncMessage.tryParseEnvelope(outbound.envelope) != null;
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

  String _snapshotAttachmentName(File file) {
    final candidate = p.basename(file.path).trim();
    return candidate.isNotEmpty ? candidate : _snapshotFallbackName;
  }

  void _queueEnvelope(
    CalendarSyncOutbound outbound, {
    Future<void> Function()? onSent,
  }) {
    if (_isSnapshotOutbound(outbound)) {
      final retained = _pendingEnvelopes
          .where((envelope) => !_isSnapshotOutbound(envelope.outbound))
          .toList(growable: false);
      _pendingEnvelopes
        ..clear()
        ..addAll(retained);
    }
    _pendingEnvelopes.add((outbound: outbound, onSent: onSent));
  }

  bool _isSnapshotOutbound(CalendarSyncOutbound outbound) {
    return CalendarSyncMessage.tryParseEnvelope(outbound.envelope)?.type ==
        CalendarSyncType.snapshot;
  }

  Future<void> _sendEnvelope(
    CalendarSyncOutbound outbound, {
    Future<void> Function()? onSent,
  }) async {
    try {
      await _sendCalendarMessage(outbound);
    } on Exception {
      _queueEnvelope(outbound, onSent: onSent);
      rethrow;
    }
    await onSent?.call();
  }

  Future<void> _flushPendingEnvelopes() async {
    if (_pendingEnvelopes.isEmpty && _pendingFlush == null) {
      return;
    }
    if (_pendingFlush != null) {
      await _pendingFlush;
      if (_pendingEnvelopes.isEmpty) {
        return;
      }
    }

    _pendingFlush = _drainPendingEnvelopes();
    await _pendingFlush;
  }

  Future<void> _drainPendingEnvelopes() async {
    try {
      while (_pendingEnvelopes.isNotEmpty) {
        final envelope = _pendingEnvelopes.first;
        await _sendCalendarMessage(envelope.outbound);
        await envelope.onSent?.call();
        _pendingEnvelopes.removeFirst();
      }
    } finally {
      _pendingFlush = null;
    }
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
