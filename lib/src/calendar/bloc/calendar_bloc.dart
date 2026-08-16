// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/calendar/storage/storage_builders.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_share_coordinator.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_share_store.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_manager.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_dispatch.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:uuid/uuid.dart';

CalendarSyncManager buildPersonalCalendarSyncManager(CalendarBloc owner) {
  return CalendarSyncManager(
    readModel: () => owner.currentModel,
    applyModel: owner._applySyncedPersonalCalendarModel,
    publishCalendarSnapshot: owner.publishPersonalCalendarSnapshot,
    refreshCalendarSnapshot: owner.syncPersonalCalendarSnapshot,
    onSnapshotPublishStatusChanged: owner._handleSnapshotPublishStatus,
  );
}

class CalendarBloc extends BaseCalendarBloc {
  CalendarBloc({
    CalendarSyncManager Function(CalendarBloc owner)? syncManagerBuilder,
    required super.storage,
    super.storageId,
    super.reminderController,
    CalendarAvailabilityShareCoordinator? availabilityCoordinator,
    required XmppService xmppService,
    required super.meetingSchedulingEnabled,
    MeetingSchedulingService? meetingSchedulingService,
  }) : _availabilityCoordinator = availabilityCoordinator,
       _xmppService = xmppService,
       _meetingSchedulingService = meetingSchedulingService,
       super(storagePrefix: authStoragePrefix) {
    _syncManager = syncManagerBuilder?.call(this);
    final syncManager = _syncManager;
    if (syncManager != null) {
      _calendarSyncFlushCallback = syncManager.flushPending;
      _xmppService.registerCalendarSyncFlushCallback(
        _calendarSyncFlushCallback!,
      );
      _attachCalendarSyncSubscriptions();
    }
    _configureHomeCoordinators();
    on<CalendarSyncRequested>(_onCalendarSyncRequested);
    on<CalendarSyncPushed>(_onCalendarSyncPushed);
    on<CalendarRemoteModelApplied>(_onRemoteModelApplied);
    on<CalendarRemoteTaskApplied>(_onRemoteTaskApplied);
    on<CalendarMeetingMutationsUpdated>(
      _onMeetingMutationsUpdated,
      transformer: sequential(),
    );
    _meetingMutationSubscription = _meetingSchedulingService
        ?.watchPendingCalendarMutations()
        .listen((meetings) => add(CalendarMeetingMutationsUpdated(meetings)));
    _scheduledMeetingsSubscription = _meetingSchedulingService
        ?.watchScheduledMeetings()
        .listen((meetings) => add(CalendarScheduledMeetingsUpdated(meetings)));
  }

  CalendarSyncManager? _syncManager;
  CalendarAvailabilityShareCoordinator? _availabilityCoordinator;
  final XmppService _xmppService;
  final MeetingSchedulingService? _meetingSchedulingService;
  StreamSubscription<CalendarSyncDispatch>? _calendarSyncSubscription;
  StreamSubscription<PersonalCalendarSnapshotSyncSignal>?
  _personalCalendarSnapshotSubscription;
  StreamSubscription<CalendarSyncWarning>? _calendarSyncWarningSubscription;
  StreamSubscription<List<MeetingDetails>>? _meetingMutationSubscription;
  StreamSubscription<Map<String, List<MeetingDetails>>>?
  _scheduledMeetingsSubscription;
  Future<void> _pendingCalendarDispatch = Future<void>.value();
  Future<void> _pendingPersonalCalendarSnapshotDispatch = Future<void>.value();
  Future<void> Function()? _calendarSyncFlushCallback;

  CalendarAvailabilityShareCoordinator? get availabilityCoordinator =>
      _availabilityCoordinator;

  String? get accountJid => _xmppService.myJid;

  void _configureHomeCoordinators() {
    if (_availabilityCoordinator != null) {
      return;
    }
    final availabilityCoordinator = CalendarAvailabilityShareCoordinator(
      store: CalendarAvailabilityShareStore(),
    );
    attachAvailabilityCoordinator(availabilityCoordinator);
  }

  void attachAvailabilityCoordinator(
    CalendarAvailabilityShareCoordinator coordinator,
  ) {
    if (_availabilityCoordinator == coordinator) return;
    _availabilityCoordinator = coordinator;
  }

  Future<CalendarSnapshotPublishStatus> publishPersonalCalendarSnapshot(
    CalendarModel model,
    CalendarSnapshotSyncOrigin origin,
  ) {
    return _xmppService.publishPersonalCalendarSnapshot(
      readModel: () =>
          currentModel.checksum == model.checksum ? model : currentModel,
      applyModel: _applySyncedPersonalCalendarModel,
      origin: origin,
      onSnapshotPublishStatusChanged: _handleSnapshotPublishStatus,
    );
  }

  Future<bool> syncPersonalCalendarSnapshot(
    CalendarSnapshotSyncOrigin origin,
  ) async {
    final status = await _syncPersonalCalendarSnapshotStatus(origin: origin);
    return status == CalendarSnapshotPublishStatus.idle;
  }

  Future<CalendarSnapshotPublishStatus> _syncPersonalCalendarSnapshotStatus({
    required CalendarSnapshotSyncOrigin origin,
    bool publishIfChanged = true,
  }) {
    return _xmppService.syncPersonalCalendarSnapshot(
      readModel: () => currentModel,
      applyModel: _applySyncedPersonalCalendarModel,
      origin: origin,
      publishIfChanged: publishIfChanged,
      onSnapshotPublishStatusChanged: _handleSnapshotPublishStatus,
    );
  }

  Future<CalendarSnapshotPublishStatus> _bootstrapPersonalCalendarSnapshot() {
    return _xmppService.bootstrapPersonalCalendarSnapshot(
      readModel: () => currentModel,
      applyModel: _applySyncedPersonalCalendarModel,
      onSnapshotPublishStatusChanged: _handleSnapshotPublishStatus,
    );
  }

  Future<void> _applySyncedPersonalCalendarModel(CalendarModel model) async {
    final CalendarModel protectedModel = preserveMeetingCalendarItems(model);
    if (currentModel.checksum == protectedModel.checksum) {
      return;
    }
    add(CalendarEvent.remoteModelApplied(model: protectedModel));
    await stream
        .firstWhere((state) => state.model.checksum == protectedModel.checksum)
        .timeout(const Duration(seconds: 5));
  }

  Future<void> _handleSnapshotPublishStatus(
    CalendarSnapshotPublishStatus status,
  ) async {
    switch (status) {
      case CalendarSnapshotPublishStatus.idle:
        return;
      case CalendarSnapshotPublishStatus.pending:
        add(
          const CalendarEvent.syncWarningRaised(
            warning: CalendarSyncWarning(
              type: CalendarSyncWarningType.snapshotPublishPending,
            ),
          ),
        );
        return;
      case CalendarSnapshotPublishStatus.blocked:
        add(
          const CalendarEvent.syncWarningRaised(
            warning: CalendarSyncWarning(
              type: CalendarSyncWarningType.snapshotPublishBlocked,
            ),
          ),
        );
        return;
    }
  }

  void _attachCalendarSyncSubscriptions() {
    _ensureCalendarSyncSubscriptions();
  }

  void _ensureCalendarSyncSubscriptions() {
    final syncManager = _syncManager;
    if (syncManager == null) {
      return;
    }
    if (_calendarSyncSubscription != null &&
        _personalCalendarSnapshotSubscription != null &&
        _calendarSyncWarningSubscription != null) {
      return;
    }
    _calendarSyncSubscription ??= _xmppService.calendarSyncDispatchStream
        .listen((dispatch) {
          _pendingCalendarDispatch = _pendingCalendarDispatch.then((_) async {
            try {
              final applied = await syncManager.onCalendarMessage(
                dispatch.inbound,
              );
              dispatch.complete(applied);
            } catch (error, stackTrace) {
              dispatch.completeError(error, stackTrace);
            }
          });
        });
    _personalCalendarSnapshotSubscription ??= _xmppService
        .personalCalendarSnapshotStream
        .listen((signal) {
          _pendingPersonalCalendarSnapshotDispatch =
              _pendingPersonalCalendarSnapshotDispatch.then((_) async {
                try {
                  final status = await _handlePersonalCalendarSnapshotSignal(
                    signal,
                  );
                  signal.complete(status);
                } catch (error, stackTrace) {
                  signal.completeError(error, stackTrace);
                  SafeLogging.debugLog(
                    'Failed to sync personal calendar snapshot: $error',
                    name: 'CalendarBloc',
                  );
                }
              });
        });
    _calendarSyncWarningSubscription ??= _xmppService.calendarSyncWarningStream
        .listen((warning) {
          add(CalendarEvent.syncWarningRaised(warning: warning));
        });
    final pendingWarning = _xmppService.takePendingCalendarSyncWarning();
    if (pendingWarning != null) {
      add(CalendarEvent.syncWarningRaised(warning: pendingWarning));
    }
  }

  Future<CalendarSnapshotPublishStatus> _handlePersonalCalendarSnapshotSignal(
    PersonalCalendarSnapshotSyncSignal signal,
  ) {
    return switch (signal.kind) {
      PersonalCalendarSnapshotSyncSignalKind.bootstrap =>
        _bootstrapPersonalCalendarSnapshot(),
      PersonalCalendarSnapshotSyncSignalKind.refresh =>
        _syncPersonalCalendarSnapshotStatus(
          origin: CalendarSnapshotSyncOrigin.background,
        ),
      PersonalCalendarSnapshotSyncSignalKind.publish =>
        publishPersonalCalendarSnapshot(
          currentModel,
          CalendarSnapshotSyncOrigin.background,
        ),
    };
  }

  @override
  void emitModel(
    CalendarModel model,
    Emitter<CalendarState> emit, {
    DateTime? selectedDate,
    String? error,
    bool? isLoading,
    DateTime? lastSyncTime,
    bool? isSelectionMode,
    Set<String>? selectedTaskIds,
    String? focusedCriticalPathId,
    bool focusedCriticalPathSpecified = false,
    bool? isTaskCreationSubmitting,
    String? taskCreationError,
    String? lastCreatedTaskId,
    String? importError,
    List<String>? lastImportedTaskIds,
    String? lastImportedModelChecksum,
    bool? isCriticalPathMutating,
    String? criticalPathMutationError,
    String? lastCreatedCriticalPathId,
    String? lastCriticalPathTaskAddedPathId,
    String? lastCriticalPathTaskAddedTaskId,
  }) {
    super.emitModel(
      model,
      emit,
      selectedDate: selectedDate,
      error: error,
      isLoading: isLoading,
      lastSyncTime: lastSyncTime,
      isSelectionMode: isSelectionMode,
      selectedTaskIds: selectedTaskIds,
      focusedCriticalPathId: focusedCriticalPathId,
      focusedCriticalPathSpecified: focusedCriticalPathSpecified,
      isTaskCreationSubmitting: isTaskCreationSubmitting,
      taskCreationError: taskCreationError,
      lastCreatedTaskId: lastCreatedTaskId,
      importError: importError,
      lastImportedTaskIds: lastImportedTaskIds,
      lastImportedModelChecksum: lastImportedModelChecksum,
      isCriticalPathMutating: isCriticalPathMutating,
      criticalPathMutationError: criticalPathMutationError,
      lastCreatedCriticalPathId: lastCreatedCriticalPathId,
      lastCriticalPathTaskAddedPathId: lastCriticalPathTaskAddedPathId,
      lastCriticalPathTaskAddedTaskId: lastCriticalPathTaskAddedTaskId,
    );
  }

  @override
  Future<void> onTaskAdded(CalendarTask task) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync task addition: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onTaskUpdated(CalendarTask task) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync task update: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onTaskDeleted(CalendarTask task) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync task deletion: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onTaskCompleted(CalendarTask task) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync task completion: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onDayEventAdded(DayEvent event) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync day event addition: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onDayEventUpdated(DayEvent event) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync day event update: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onDayEventDeleted(DayEvent event) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync day event deletion: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onCriticalPathsChanged(CalendarModel model) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync critical path change: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onAvailabilityChanged(CalendarModel model) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync availability change: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onCriticalPathAdded(CalendarCriticalPath path) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync critical path addition: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onCriticalPathUpdated(CalendarCriticalPath path) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync critical path update: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onCriticalPathDeleted(CalendarCriticalPath path) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      await syncManager.publishCurrentSnapshot();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync critical path deletion: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  Future<void> onModelImported(CalendarModel model) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      if (await syncManager.publishCurrentSnapshot()) {
        _recordSyncTimestamp();
      }
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to sync imported calendar: $error',
        name: 'CalendarBloc',
      );
    }
  }

  @override
  void logError(String message, Object error) {
    SafeLogging.debugLog(message, name: 'CalendarBloc');
  }

  @override
  Future<void> close() async {
    final syncManager = _syncManager;
    final calendarSyncFlushCallback = _calendarSyncFlushCallback;
    if (calendarSyncFlushCallback != null) {
      _xmppService.unregisterCalendarSyncFlushCallback(
        calendarSyncFlushCallback,
      );
    }
    try {
      await syncManager?.flushPending();
    } catch (error) {
      SafeLogging.debugLog(
        'Failed to flush pending calendar sync before close: $error',
        name: 'CalendarBloc',
      );
    } finally {
      await _calendarSyncSubscription?.cancel();
      await _personalCalendarSnapshotSubscription?.cancel();
      await _calendarSyncWarningSubscription?.cancel();
      await _meetingMutationSubscription?.cancel();
      await _scheduledMeetingsSubscription?.cancel();
      await _pendingCalendarDispatch;
      await _pendingPersonalCalendarSnapshotDispatch;
    }
    return super.close();
  }

  void _recordSyncTimestamp() {
    add(const CalendarEvent.syncTimestampRecorded());
  }

  Future<void> _onCalendarSyncRequested(
    CalendarSyncRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final syncManager = _syncManager;
    if (syncManager == null) {
      return;
    }
    try {
      emit(state.copyWith(isSyncing: true, syncError: null));
      if (await syncManager.requestFullSync()) {
        emit(
          state.copyWith(isSyncing: false, lastSyncTime: nextSyncTimestamp()),
        );
      } else {
        emit(state.copyWith(isSyncing: false));
      }
    } catch (error) {
      SafeLogging.debugLog(
        'Error requesting sync: $error',
        name: 'CalendarBloc',
      );
      emit(
        state.copyWith(
          isSyncing: false,
          syncError: 'Sync request failed: $error',
        ),
      );
    }
  }

  Future<void> _onCalendarSyncPushed(
    CalendarSyncPushed event,
    Emitter<CalendarState> emit,
  ) async {
    final syncManager = _syncManager;
    if (syncManager == null) {
      return;
    }
    try {
      emit(state.copyWith(isSyncing: true, syncError: null));
      if (await syncManager.publishCurrentSnapshot()) {
        emit(
          state.copyWith(isSyncing: false, lastSyncTime: nextSyncTimestamp()),
        );
      } else {
        emit(state.copyWith(isSyncing: false));
      }
    } catch (error) {
      SafeLogging.debugLog('Error pushing sync: $error', name: 'CalendarBloc');
      emit(
        state.copyWith(isSyncing: false, syncError: 'Sync push failed: $error'),
      );
    }
  }

  Future<void> _onRemoteModelApplied(
    CalendarRemoteModelApplied event,
    Emitter<CalendarState> emit,
  ) async {
    final CalendarModel before = state.model;
    final CalendarModel protectedModel = preserveMeetingCalendarItems(
      event.model,
    );
    final ReminderPermissionRequestMode reminderPermissionRequestMode =
        modelChangeShouldRequestReminderSchedulingPermission(
          before: before,
          after: protectedModel,
        )
        ? ReminderPermissionRequestMode.synced
        : ReminderPermissionRequestMode.none;
    emitModel(protectedModel, emit, lastSyncTime: nextSyncTimestamp());
    await syncRemindersForModel(
      protectedModel,
      emit,
      permissionRequestMode: reminderPermissionRequestMode,
    );
  }

  Future<void> _onMeetingMutationsUpdated(
    CalendarMeetingMutationsUpdated event,
    Emitter<CalendarState> emit,
  ) async {
    final schedulingService = _meetingSchedulingService;
    if (schedulingService == null || event.meetings.isEmpty) {
      return;
    }
    for (final invitation in event.meetings) {
      final meeting = invitation.meeting;
      final scheduling = invitation.scheduling;
      if (scheduling?.model == null) {
        throw StateError(
          'A pending meeting calendar mutation has no stored request model.',
        );
      }
      final CalendarModel before = state.model;
      final CalendarModel updatedModel = switch (meeting.calendarAction) {
        MeetingCalendarAction.upsert => _upsertMeetingCalendarModel(
          before,
          meeting: meeting,
          scheduling: scheduling!,
        ),
        MeetingCalendarAction.markCancelled =>
          _markMeetingCancelledCalendarModel(
            before,
            meeting: meeting,
            scheduling: scheduling!,
          ),
        MeetingCalendarAction.remove => _removeMeetingCalendarModel(
          before,
          meeting: meeting,
          scheduling: scheduling!,
        ),
        MeetingCalendarAction.none => before,
      };
      if (updatedModel.checksum != before.checksum) {
        final ReminderPermissionRequestMode reminderPermissionRequestMode =
            modelChangeShouldRequestReminderSchedulingPermission(
              before: before,
              after: updatedModel,
            )
            ? ReminderPermissionRequestMode.synced
            : ReminderPermissionRequestMode.none;
        emitModel(updatedModel, emit, lastSyncTime: nextSyncTimestamp());
        await syncRemindersForModel(
          updatedModel,
          emit,
          permissionRequestMode: reminderPermissionRequestMode,
        );
        await onModelImported(updatedModel);
      }
      await schedulingService.acknowledgeCalendarMutation(meeting);
    }
  }

  CalendarModel _upsertMeetingCalendarModel(
    CalendarModel current, {
    required MeetingRecord meeting,
    required CalendarSchedulingMessage scheduling,
  }) {
    final incoming = scheduling.model!;
    final model = _mergeMeetingTimeZones(current, incoming);
    final task = incoming.tasks.values.firstOrNull;
    if (task != null) {
      final recurrenceId = scheduling.recurrenceId;
      if (recurrenceId == null) {
        final itemId = meeting.scheduledItemId ?? task.id;
        final calendarModel = _withoutMeetingDayEventProjection(model, itemId);
        final identifiedTask = task.id == itemId
            ? task
            : task.copyWith(id: itemId);
        final incomingTask = _meetingProjectionTask(identifiedTask);
        final existingTask = calendarModel.tasks[itemId];
        final scheduledTask = existingTask == null
            ? incomingTask
            : _mergeMeetingTask(existingTask, incomingTask);
        return calendarModel.replaceTasks(<String, CalendarTask>{
          itemId: scheduledTask,
        });
      }
      final itemId = meeting.scheduledItemId ?? task.id;
      final occurrenceKey = recurrenceId.value.microsecondsSinceEpoch
          .toString();
      final baseTask = model.tasks[itemId];
      if (baseTask != null && baseTask.hasRecurrenceData) {
        final overrides = Map<String, TaskOccurrenceOverride>.from(
          baseTask.occurrenceOverrides,
        );
        overrides[occurrenceKey] = _meetingProjectionOccurrenceOverride(
          TaskOccurrenceOverride(
            scheduledTime: task.scheduledTime,
            duration: task.duration,
            endDate: task.endDate,
            title: task.title,
            description: task.description,
            location: task.location,
            recurrenceId: recurrenceId,
            range: scheduling.recurrenceRange,
          ),
        );
        final updated = baseTask.copyWith(
          occurrenceOverrides: overrides,
          modifiedAt: task.modifiedAt,
        );
        return model.replaceTasks(<String, CalendarTask>{updated.id: updated});
      }
      final occurrence = _meetingProjectionTask(
        task.copyWith(
          id: '$itemId::$occurrenceKey',
          recurrence: null,
          occurrenceOverrides: const <String, TaskOccurrenceOverride>{},
        ),
      );
      final existingOccurrence = model.tasks[occurrence.id];
      return model.replaceTasks(<String, CalendarTask>{
        occurrence.id: existingOccurrence == null
            ? occurrence
            : _mergeMeetingTask(existingOccurrence, occurrence),
      });
    }
    final dayEvent = incoming.dayEvents.values.firstOrNull;
    if (dayEvent == null) {
      throw StateError('A meeting request has no schedulable VEVENT.');
    }
    final recurrenceId = scheduling.recurrenceId;
    if (recurrenceId == null) {
      final itemId = meeting.scheduledItemId ?? dayEvent.id;
      final calendarModel = _withoutMeetingTaskProjection(model, itemId);
      final incomingDayEvent = dayEvent.id == itemId
          ? dayEvent
          : dayEvent.copyWith(id: itemId);
      final existingDayEvent = calendarModel.dayEvents[itemId];
      final scheduledDayEvent = existingDayEvent == null
          ? incomingDayEvent
          : _mergeMeetingDayEvent(existingDayEvent, incomingDayEvent);
      return calendarModel.replaceDayEvents(<String, DayEvent>{
        itemId: scheduledDayEvent,
      });
    }
    final itemId = meeting.scheduledItemId ?? dayEvent.id;
    final occurrenceKey = recurrenceId.value.microsecondsSinceEpoch.toString();
    final String occurrenceId = '$itemId::$occurrenceKey';
    final existingOccurrence = model.dayEvents[occurrenceId];
    final modelWithoutGeneratedOccurrence = _excludeDayEventOccurrence(
      model,
      itemId: itemId,
      recurrenceId: recurrenceId,
      modifiedAt: dayEvent.modifiedAt,
    );
    final occurrence = dayEvent.copyWith(id: occurrenceId, recurrence: null);
    return modelWithoutGeneratedOccurrence.replaceDayEvents(<String, DayEvent>{
      occurrence.id: existingOccurrence == null
          ? occurrence
          : _mergeMeetingDayEvent(existingOccurrence, occurrence),
    });
  }

  CalendarModel _withoutMeetingDayEventProjection(
    CalendarModel model,
    String itemId,
  ) => model.dayEvents.containsKey(itemId)
      ? model.deleteDayEvent(itemId)
      : model;

  CalendarModel _withoutMeetingTaskProjection(
    CalendarModel model,
    String itemId,
  ) {
    if (!model.tasks.containsKey(itemId)) {
      return model;
    }
    final criticalPaths = model.criticalPaths;
    final withoutTask = model.deleteTask(itemId);
    final withDormantCriticalPathLinks = withoutTask.copyWith(
      criticalPaths: criticalPaths,
    );
    return withDormantCriticalPathLinks.copyWith(
      checksum: withDormantCriticalPathLinks.calculateChecksum(),
    );
  }

  CalendarModel _mergeMeetingTimeZones(
    CalendarModel current,
    CalendarModel incoming,
  ) {
    final incomingCollection = incoming.collection;
    if (incomingCollection == null || incomingCollection.timeZones.isEmpty) {
      return current;
    }
    final currentCollection = current.collection;
    if (currentCollection == null) {
      return current.copyWith(
        collection: CalendarCollection(
          id: incomingCollection.id,
          name: incomingCollection.name,
          timeZone: incomingCollection.timeZone,
          timeZones: incomingCollection.timeZones,
        ),
      );
    }
    final timeZonesById = <String, CalendarTimeZoneDefinition>{
      for (final timeZone in incomingCollection.timeZones)
        timeZone.tzid: timeZone,
      for (final timeZone in currentCollection.timeZones)
        timeZone.tzid: timeZone,
    };
    return current.copyWith(
      collection: currentCollection.copyWith(
        timeZones: timeZonesById.values.toList(growable: false),
      ),
    );
  }

  CalendarModel _markMeetingCancelledCalendarModel(
    CalendarModel current, {
    required MeetingRecord meeting,
    required CalendarSchedulingMessage scheduling,
  }) {
    final itemId = meeting.scheduledItemId;
    if (itemId == null || itemId.isEmpty) {
      throw StateError('A scheduled meeting has no calendar item id.');
    }
    final recurrenceId = scheduling.recurrenceId;
    if (recurrenceId == null) {
      final task = current.tasks[itemId];
      if (task != null) {
        final updated = task.copyWith(
          icsMeta: _cancelledMeetingMeta(task.icsMeta, meeting),
          modifiedAt: meeting.updatedAt,
        );
        return current.replaceTasks(<String, CalendarTask>{itemId: updated});
      }
      final dayEvent = current.dayEvents[itemId];
      if (dayEvent != null) {
        final updated = dayEvent.copyWith(
          icsMeta: _cancelledMeetingMeta(dayEvent.icsMeta, meeting),
          modifiedAt: meeting.updatedAt,
        );
        return current.replaceDayEvents(<String, DayEvent>{itemId: updated});
      }
      return current;
    }
    final occurrenceKey = recurrenceId.value.microsecondsSinceEpoch.toString();
    final baseTask = current.tasks[itemId];
    if (baseTask != null && baseTask.hasRecurrenceData) {
      final overrides = Map<String, TaskOccurrenceOverride>.from(
        baseTask.occurrenceOverrides,
      );
      final existing = overrides[occurrenceKey];
      overrides[occurrenceKey] = (existing ?? const TaskOccurrenceOverride())
          .copyWith(
            isCancelled: true,
            recurrenceId: recurrenceId,
            range: scheduling.recurrenceRange,
          );
      final updated = baseTask.copyWith(
        occurrenceOverrides: overrides,
        modifiedAt: meeting.updatedAt,
      );
      return current.replaceTasks(<String, CalendarTask>{updated.id: updated});
    }
    final derivedId = '$itemId::$occurrenceKey';
    final derivedTask = current.tasks[derivedId];
    if (derivedTask != null) {
      final updated = derivedTask.copyWith(
        icsMeta: _cancelledMeetingMeta(derivedTask.icsMeta, meeting),
        modifiedAt: meeting.updatedAt,
      );
      return current.replaceTasks(<String, CalendarTask>{derivedId: updated});
    }
    final derivedEvent = current.dayEvents[derivedId];
    final baseDayEvent = current.dayEvents[itemId];
    if (baseDayEvent?.recurrence != null) {
      return _excludeDayEventOccurrence(
        current,
        itemId: itemId,
        recurrenceId: recurrenceId,
        modifiedAt: meeting.updatedAt,
      );
    }
    if (derivedEvent != null) {
      final updated = derivedEvent.copyWith(
        icsMeta: _cancelledMeetingMeta(derivedEvent.icsMeta, meeting),
        modifiedAt: meeting.updatedAt,
      );
      return current.replaceDayEvents(<String, DayEvent>{derivedId: updated});
    }
    return current;
  }

  CalendarModel _removeMeetingCalendarModel(
    CalendarModel current, {
    required MeetingRecord meeting,
    required CalendarSchedulingMessage scheduling,
  }) {
    final itemId = meeting.scheduledItemId;
    if (itemId == null || itemId.isEmpty) {
      throw StateError('A scheduled meeting has no calendar item id.');
    }
    final recurrenceId = scheduling.recurrenceId;
    if (recurrenceId == null) {
      if (current.tasks.containsKey(itemId)) {
        return current.deleteTask(itemId);
      }
      if (current.dayEvents.containsKey(itemId)) {
        return current.deleteDayEvent(itemId);
      }
      return current;
    }
    final occurrenceKey = recurrenceId.value.microsecondsSinceEpoch.toString();
    final baseTask = current.tasks[itemId];
    if (baseTask != null && baseTask.hasRecurrenceData) {
      final overrides = Map<String, TaskOccurrenceOverride>.from(
        baseTask.occurrenceOverrides,
      );
      final existing = overrides[occurrenceKey];
      overrides[occurrenceKey] = (existing ?? const TaskOccurrenceOverride())
          .copyWith(isCancelled: true, recurrenceId: recurrenceId);
      return current.replaceTasks(<String, CalendarTask>{
        itemId: baseTask.copyWith(
          occurrenceOverrides: overrides,
          modifiedAt: meeting.updatedAt,
        ),
      });
    }
    final derivedId = '$itemId::$occurrenceKey';
    if (current.tasks.containsKey(derivedId)) {
      return current.deleteTask(derivedId);
    }
    if (current.dayEvents.containsKey(itemId) ||
        current.dayEvents.containsKey(derivedId)) {
      return _excludeDayEventOccurrence(
        current,
        itemId: itemId,
        recurrenceId: recurrenceId,
        modifiedAt: meeting.updatedAt,
      );
    }
    return current;
  }

  CalendarModel _excludeDayEventOccurrence(
    CalendarModel current, {
    required String itemId,
    required CalendarDateTime recurrenceId,
    required DateTime modifiedAt,
  }) {
    CalendarModel updated = current;
    final DayEvent? baseEvent = current.dayEvents[itemId];
    final RecurrenceRule? recurrence = baseEvent?.recurrence;
    if (baseEvent != null && recurrence != null) {
      final int recurrenceMicros = recurrenceId.value.microsecondsSinceEpoch;
      final List<CalendarDateTime> exDates = <CalendarDateTime>[
        ...recurrence.exDates.where(
          (date) => date.value.microsecondsSinceEpoch != recurrenceMicros,
        ),
        recurrenceId,
      ];
      updated = updated.replaceDayEvents(<String, DayEvent>{
        itemId: baseEvent.copyWith(
          recurrence: recurrence.copyWith(exDates: exDates),
          modifiedAt: modifiedAt,
        ),
      });
    }
    final String derivedId =
        '$itemId::${recurrenceId.value.microsecondsSinceEpoch}';
    return updated.dayEvents.containsKey(derivedId)
        ? updated.deleteDayEvent(derivedId)
        : updated;
  }

  CalendarTask _mergeMeetingTask(CalendarTask existing, CalendarTask incoming) {
    final overrides = <String, TaskOccurrenceOverride>{};
    for (final key in <String>{
      ...existing.occurrenceOverrides.keys,
      ...incoming.occurrenceOverrides.keys,
    }) {
      final next = incoming.occurrenceOverrides[key];
      if (next != null) {
        overrides[key] = _meetingProjectionOccurrenceOverride(next);
      }
    }
    return existing.copyWith(
      title: incoming.title,
      description: incoming.description,
      scheduledTime: incoming.scheduledTime,
      duration: incoming.duration,
      endDate: incoming.endDate,
      location: incoming.location,
      recurrence: incoming.recurrence,
      reminders: incoming.reminders,
      deadline: null,
      priority: null,
      isCompleted: false,
      checklist: const <TaskChecklistItem>[],
      occurrenceOverrides: overrides,
      icsMeta: _mergeMeetingMeta(existing.icsMeta, incoming.icsMeta),
      modifiedAt: incoming.modifiedAt,
    );
  }

  CalendarTask _meetingProjectionTask(CalendarTask task) {
    return task.copyWith(
      deadline: null,
      priority: null,
      isCompleted: false,
      checklist: const <TaskChecklistItem>[],
      occurrenceOverrides: <String, TaskOccurrenceOverride>{
        for (final entry in task.occurrenceOverrides.entries)
          entry.key: _meetingProjectionOccurrenceOverride(entry.value),
      },
      icsMeta: _mergeMeetingMeta(null, task.icsMeta),
    );
  }

  DayEvent _mergeMeetingDayEvent(DayEvent existing, DayEvent incoming) {
    return existing.copyWith(
      title: incoming.title,
      description: incoming.description,
      location: incoming.location,
      recurrence: incoming.recurrence,
      startDate: incoming.startDate,
      endDate: incoming.endDate,
      reminders: incoming.reminders,
      icsMeta: _mergeMeetingMeta(existing.icsMeta, incoming.icsMeta),
      modifiedAt: incoming.modifiedAt,
    );
  }

  TaskOccurrenceOverride _meetingProjectionOccurrenceOverride(
    TaskOccurrenceOverride incoming,
  ) {
    return TaskOccurrenceOverride(
      scheduledTime: incoming.scheduledTime,
      duration: incoming.duration,
      endDate: incoming.endDate,
      isCancelled: incoming.isCancelled,
      title: incoming.title,
      description: incoming.description,
      location: incoming.location,
      recurrenceId: incoming.recurrenceId,
      range: incoming.range,
      rawProperties: incoming.rawProperties,
      rawComponents: incoming.rawComponents,
    );
  }

  CalendarIcsMeta? _mergeMeetingMeta(
    CalendarIcsMeta? existing,
    CalendarIcsMeta? incoming,
  ) {
    if (incoming == null) {
      return existing;
    }
    return CalendarIcsMeta(
      uid: incoming.uid ?? existing?.uid,
      dtStamp: incoming.dtStamp ?? existing?.dtStamp,
      created: existing?.created ?? incoming.created,
      lastModified: incoming.lastModified ?? existing?.lastModified,
      sequence: incoming.sequence ?? existing?.sequence,
      status: incoming.status ?? existing?.status,
      privacyClass: incoming.privacyClass ?? existing?.privacyClass,
      transparency: incoming.transparency ?? existing?.transparency,
      componentType: incoming.componentType ?? existing?.componentType,
      url: incoming.url ?? existing?.url,
      organizer: incoming.organizer ?? existing?.organizer,
      attendees: incoming.attendees.isEmpty
          ? existing?.attendees ?? const <CalendarAttendee>[]
          : incoming.attendees,
      alarms: existing?.alarms ?? incoming.alarms,
    );
  }

  CalendarIcsMeta _cancelledMeetingMeta(
    CalendarIcsMeta? existing,
    MeetingRecord meeting,
  ) {
    return (existing ?? const CalendarIcsMeta()).copyWith(
      status: CalendarIcsStatus.cancelled,
      sequence: meeting.sequence,
      dtStamp: meeting.dtStamp,
      lastModified: meeting.updatedAt,
    );
  }

  Future<void> _onRemoteTaskApplied(
    CalendarRemoteTaskApplied event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.isMeetingCalendarItem(event.task.id)) {
      return;
    }
    switch (event.operation) {
      case 'add':
        final CalendarModel before = state.model;
        final CalendarModel updatedModel = before.replaceTasks(
          <String, CalendarTask>{event.task.id: event.task},
        );
        final ReminderPermissionRequestMode reminderPermissionRequestMode =
            modelChangeShouldRequestReminderSchedulingPermission(
              before: before,
              after: updatedModel,
            )
            ? ReminderPermissionRequestMode.synced
            : ReminderPermissionRequestMode.none;
        emitModel(updatedModel, emit, lastSyncTime: nextSyncTimestamp());
        await syncRemindersForModel(
          updatedModel,
          emit,
          permissionRequestMode: reminderPermissionRequestMode,
        );
      case 'update':
        final CalendarModel before = state.model;
        final CalendarModel updatedModel = before.updateTask(event.task);
        final ReminderPermissionRequestMode reminderPermissionRequestMode =
            modelChangeShouldRequestReminderSchedulingPermission(
              before: before,
              after: updatedModel,
            )
            ? ReminderPermissionRequestMode.synced
            : ReminderPermissionRequestMode.none;
        emitModel(updatedModel, emit, lastSyncTime: nextSyncTimestamp());
        await syncRemindersForModel(
          updatedModel,
          emit,
          permissionRequestMode: reminderPermissionRequestMode,
        );
      case 'delete':
        final CalendarModel updatedModel = state.model.deleteTask(
          event.task.id,
        );
        emitModel(updatedModel, emit, lastSyncTime: nextSyncTimestamp());
        await syncRemindersForModel(updatedModel, emit);
      default:
        SafeLogging.debugLog(
          'Unknown remote operation: ${event.operation}',
          name: 'CalendarBloc',
        );
        return;
    }
  }

  Future<Attachment?> exportTaskIcsAttachment(CalendarTask task) async {
    return _exportCalendarTasksIcsAttachment(<CalendarTask>[task]);
  }

  Future<Attachment?> exportCriticalPathIcsAttachment({
    required CalendarCriticalPath path,
    required Iterable<CalendarTask> tasks,
  }) async {
    return _exportCalendarTasksIcsAttachment(tasks, criticalPath: path);
  }

  Future<Attachment?> _exportCalendarTasksIcsAttachment(
    Iterable<CalendarTask> tasks, {
    CalendarCriticalPath? criticalPath,
  }) async {
    try {
      final transferService = CalendarTransferService(
        tempDirectoryProvider: () async {
          final Directory stagingDirectory = await appOwnedTemporaryDirectory(
            composerAttachmentStagingDirectoryName,
            childDirectoryName: const Uuid().v4(),
          );
          await stagingDirectory.create(recursive: true);
          return stagingDirectory;
        },
      );
      final File file = criticalPath == null
          ? await transferService.exportTasksIcs(
              tasks: tasks,
              fileNamePrefix: 'calendar_tasks',
            )
          : await transferService.exportCriticalPathIcs(
              path: criticalPath,
              tasks: tasks,
            );
      final int sizeBytes = await file.length();
      const String calendarIcsMimeType = 'text/calendar';
      return Attachment(
        path: file.path,
        fileName: file.uri.pathSegments.last,
        sizeBytes: sizeBytes,
        mimeType: calendarIcsMimeType,
      );
    } on FileSystemException {
      return null;
    }
  }

  Future<Attachment?> exportAvailabilityIcsAttachment({
    required CalendarModel model,
    required String ownerJid,
    required CalendarDateTime rangeStart,
    required CalendarDateTime rangeEnd,
    CalendarAvailabilityOverlay? overrideOverlay,
  }) async {
    final trimmedOwner = ownerJid.trim();
    if (trimmedOwner.isEmpty) {
      return null;
    }
    final base = CalendarAvailabilityOverlay(
      owner: trimmedOwner,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
    final overlay = overrideOverlay == null
        ? deriveAvailabilityOverlay(model: model, base: base)
        : overrideOverlay.copyWith(
            owner: trimmedOwner,
            rangeStart: rangeStart,
            rangeEnd: rangeEnd,
          );
    try {
      final Directory stagingDirectory = await appOwnedTemporaryDirectory(
        composerAttachmentStagingDirectoryName,
        childDirectoryName: const Uuid().v4(),
      );
      await stagingDirectory.create(recursive: true);
      final transferService = CalendarTransferService(
        tempDirectoryProvider: () async => stagingDirectory,
      );
      final File file = await transferService.exportAvailabilityIcs(
        overlay: overlay,
        timeZones:
            model.collection?.timeZones ?? const <CalendarTimeZoneDefinition>[],
      );
      return Attachment(
        path: file.path,
        fileName: file.uri.pathSegments.last,
        sizeBytes: await file.length(),
        mimeType: 'text/calendar',
      );
    } on FileSystemException {
      return null;
    }
  }

  Future<void> releaseIcsAttachment(Attachment attachment) async {
    await deleteComposerStagedAttachmentPath(attachment.path);
  }

  CalendarModel get currentModel => state.model;
}
