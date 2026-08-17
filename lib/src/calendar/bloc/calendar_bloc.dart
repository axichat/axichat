// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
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
  }) : assert(
         !meetingSchedulingEnabled || meetingSchedulingService != null,
         'Meeting scheduling requires MeetingSchedulingService.',
       ),
       _availabilityCoordinator = availabilityCoordinator,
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
    _meetingSubscription = _meetingSchedulingService
        ?.watchMeetingPageDetails()
        .listen((meetings) => add(CalendarMeetingsUpdated(meetings)));
  }

  CalendarSyncManager? _syncManager;
  CalendarAvailabilityShareCoordinator? _availabilityCoordinator;
  final XmppService _xmppService;
  final MeetingSchedulingService? _meetingSchedulingService;
  StreamSubscription<CalendarSyncDispatch>? _calendarSyncSubscription;
  StreamSubscription<PersonalCalendarSnapshotSyncSignal>?
  _personalCalendarSnapshotSubscription;
  StreamSubscription<CalendarSyncWarning>? _calendarSyncWarningSubscription;
  StreamSubscription<List<MeetingDetails>>? _meetingSubscription;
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
    if (currentModel.checksum == model.checksum) {
      return;
    }
    add(CalendarEvent.remoteModelApplied(model: model));
    await stream
        .firstWhere((state) => state.model.checksum == model.checksum)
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
      await _meetingSubscription?.cancel();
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
    final ReminderPermissionRequestMode reminderPermissionRequestMode =
        modelChangeShouldRequestReminderSchedulingPermission(
          before: before,
          after: event.model,
        )
        ? ReminderPermissionRequestMode.synced
        : ReminderPermissionRequestMode.none;
    emitModel(event.model, emit, lastSyncTime: nextSyncTimestamp());
    await syncRemindersForModel(
      event.model,
      emit,
      permissionRequestMode: reminderPermissionRequestMode,
    );
  }

  Future<void> _onRemoteTaskApplied(
    CalendarRemoteTaskApplied event,
    Emitter<CalendarState> emit,
  ) async {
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
