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
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/storage/storage_builders.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_registry.dart';
import 'package:axichat/src/calendar/storage/calendar_state_storage_codec.dart';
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
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:stream_transform/stream_transform.dart';
import 'package:uuid/uuid.dart';

CalendarSyncManager buildPersonalCalendarSyncManager(CalendarBloc owner) {
  final syncStore = PersonalCalendarSyncStateStore(
    storage: owner._calendarStorage,
  );
  return CalendarSyncManager(
    readModel: owner._readPersistedModel,
    applyModel: owner._applySyncedPersonalCalendarModel,
    publishCalendarSnapshot: owner.publishPersonalCalendarSnapshot,
    refreshCalendarSnapshot: owner.syncPersonalCalendarSnapshot,
    onSnapshotPublishStatusChanged: owner._handleSnapshotPublishStatus,
    readSyncState: () {
      owner._requirePublicationOwner();
      return syncStore.read();
    },
    writeSyncState: (state) {
      owner._requirePublicationOwner();
      return syncStore.write(state);
    },
  );
}

class CalendarBloc extends BaseCalendarBloc {
  CalendarBloc({
    CalendarSyncManager Function(CalendarBloc owner)? syncManagerBuilder,
    required Storage storage,
    super.storageId,
    super.reminderController,
    CalendarAvailabilityShareCoordinator? availabilityCoordinator,
    required XmppService xmppService,
    Stream<List<MeetingDetails>>? meetingStream,
  }) : _availabilityCoordinator = availabilityCoordinator,
       _xmppService = xmppService,
       _calendarStorage = storage,
       _calendarAccountJid = xmppService.myJid,
       _meetingStream = meetingStream,
       super(
         storage: storage,
         storagePrefix: authStoragePrefix,
         reminderService: xmppService,
         reminderAccountAddress: xmppService.myJid,
       ) {
    if (syncManagerBuilder != null) {
      final registry = HydratedBloc.storage;
      if (registry is! CalendarStorageRegistry ||
          !identical(registry.storageForPrefix(storagePrefix), storage)) {
        throw StateError('Calendar publication requires its registered store.');
      }
      _storageRegistry = registry;
      _restoredModelChecksum = state.model.checksum;
    }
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
    on<CalendarSnapshotPublishStatusChanged>(_onSnapshotPublishStatusChanged);
    on<_CalendarModelPublicationRequested>(_onModelPublicationRequested);
    on<_CalendarRemoteModelMergeRequested>(_onRemoteModelMergeRequested);
    on<_CalendarMeetingsSubscriptionRequested>(
      _onMeetingsSubscriptionRequested,
      transformer: restartable(),
    );
    if (syncManager != null) {
      _modelPublicationSubscription = _storageRegistry!
          .completedWritesFor(storage: storage, key: storageToken)
          .listen(_handlePersistedCalendar);
      add(
        CalendarEvent.snapshotPublishStatusChanged(
          status: syncManager.snapshotPublishStatus,
        ),
      );
    }
    if (_meetingStream != null) {
      add(const _CalendarMeetingsSubscriptionRequested());
    }
  }

  CalendarSyncManager? _syncManager;
  CalendarAvailabilityShareCoordinator? _availabilityCoordinator;
  final XmppService _xmppService;
  final Storage _calendarStorage;
  final String? _calendarAccountJid;
  CalendarStorageRegistry? _storageRegistry;
  CalendarModel? _persistedModel;
  String? _restoredModelChecksum;
  final Completer<void> _observationEnded = Completer<void>();
  final Stream<List<MeetingDetails>>? _meetingStream;
  StreamSubscription<CalendarSyncDispatch>? _calendarSyncSubscription;
  StreamSubscription<PersonalCalendarSnapshotSyncSignal>?
  _personalCalendarSnapshotSubscription;
  StreamSubscription<CalendarSyncWarning>? _calendarSyncWarningSubscription;
  StreamSubscription<({Object? value, Object? origin})>?
  _modelPublicationSubscription;
  Future<void> _pendingCalendarDispatch = Future<void>.value();
  Future<void> _pendingPersonalCalendarSnapshotDispatch = Future<void>.value();
  Future<void> Function()? _calendarSyncFlushCallback;

  CalendarAvailabilityShareCoordinator? get availabilityCoordinator =>
      _availabilityCoordinator;

  CalendarModel _decodePersistedModel(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw StateError('Calendar storage returned an invalid state.');
    }
    final saved = CalendarStateStorageCodec.decode(value);
    if (saved == null) {
      throw StateError('Calendar storage returned an invalid state.');
    }
    return saved.model;
  }

  bool get _ownsPublication =>
      !_observationEnded.isCompleted &&
      _calendarAccountJid != null &&
      _xmppService.myJid == _calendarAccountJid &&
      identical(
        _storageRegistry?.storageForPrefix(storagePrefix),
        _calendarStorage,
      );

  void _requirePublicationOwner() {
    if (!_ownsPublication) {
      throw XmppAbortedException();
    }
  }

  CalendarModel _readPersistedModel() {
    _requirePublicationOwner();
    final model = _persistedModel;
    if (model == null) throw XmppAbortedException();
    return model;
  }

  void _handlePersistedCalendar(({Object? value, Object? origin}) write) {
    if (!_ownsPublication) return;
    final model = _decodePersistedModel(write.value);
    final previousChecksum = _persistedModel?.checksum;
    _persistedModel = model;
    if (write.origin is _CalendarRemoteWrite ||
        previousChecksum == model.checksum ||
        (previousChecksum == null &&
            model.checksum == _restoredModelChecksum)) {
      return;
    }
    add(_CalendarModelPublicationRequested(model));
  }

  Future<CalendarModel> _awaitPersistedModel() async {
    _requirePublicationOwner();
    final model = _persistedModel;
    if (model != null) return model;
    final saved = await _storageRegistry!
        .completedWritesFor(storage: _calendarStorage, key: storageToken)
        .map<CalendarModel?>((write) => _decodePersistedModel(write.value))
        .takeUntil(_observationEnded.future)
        .timeout(const Duration(seconds: 5))
        .firstWhere((_) => true, orElse: () => null);
    _requirePublicationOwner();
    if (saved == null) throw XmppAbortedException();
    return saved;
  }

  Future<CalendarSnapshotPublishStatus> _observeSnapshotOperation(
    Future<CalendarSnapshotPublishStatus> operation,
  ) => Future.any([
    operation,
    _observationEnded.future.then((_) => CalendarSnapshotPublishStatus.pending),
  ]);

  Future<void> _onMeetingsSubscriptionRequested(
    _CalendarMeetingsSubscriptionRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final Stream<List<MeetingDetails>>? meetingStream = _meetingStream;
    if (meetingStream == null) {
      return;
    }
    await emit.forEach<List<MeetingDetails>>(
      meetingStream,
      onData: stateWithMeetings,
    );
  }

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
    _requirePublicationOwner();
    var committedModel = model;
    return _observeSnapshotOperation(
      _xmppService.publishPersonalCalendarSnapshot(
        readModel: () {
          _requirePublicationOwner();
          return committedModel;
        },
        applyModel: (remote) async {
          committedModel = await _mergeAndPersistRemoteModel(remote);
        },
        origin: origin,
        onSnapshotPublishStatusChanged: _handleSnapshotPublishStatus,
      ),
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
  }) async {
    await _awaitPersistedModel();
    return _observeSnapshotOperation(
      _xmppService.syncPersonalCalendarSnapshot(
        readModel: _readPersistedModel,
        applyModel: _applySyncedPersonalCalendarModel,
        origin: origin,
        publishIfChanged: publishIfChanged,
        onSnapshotPublishStatusChanged: _handleSnapshotPublishStatus,
      ),
    );
  }

  Future<CalendarSnapshotPublishStatus>
  _bootstrapPersonalCalendarSnapshot() async {
    await _awaitPersistedModel();
    return _observeSnapshotOperation(
      _xmppService.bootstrapPersonalCalendarSnapshot(
        readModel: _readPersistedModel,
        applyModel: _applySyncedPersonalCalendarModel,
        onSnapshotPublishStatusChanged: _handleSnapshotPublishStatus,
      ),
    );
  }

  Future<void> _applySyncedPersonalCalendarModel(CalendarModel model) async {
    await _mergeAndPersistRemoteModel(model);
  }

  Future<CalendarModel> _mergeAndPersistRemoteModel(CalendarModel model) {
    _requirePublicationOwner();
    final result = Completer<CalendarModel>();
    add(_CalendarRemoteModelMergeRequested(model, result));
    return result.future;
  }

  Future<void> _onRemoteModelMergeRequested(
    _CalendarRemoteModelMergeRequested event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      _requirePublicationOwner();
      final merged = currentModel.mergeWith(event.model);
      final persisted = _persistedModel;
      if (persisted != null &&
          persisted.checksum == merged.checksum &&
          currentModel.checksum == merged.checksum) {
        event.result.complete(persisted);
        return;
      }
      final origin = _CalendarRemoteWrite();
      final changesModel = currentModel.checksum != merged.checksum;
      final saved = _storageRegistry!
          .completedWritesFor(storage: _calendarStorage, key: storageToken)
          .where(
            (write) => changesModel
                ? identical(write.origin, origin)
                : _decodePersistedModel(write.value).checksum ==
                      merged.checksum,
          )
          .map<CalendarModel?>((write) => _decodePersistedModel(write.value))
          .takeUntil(_observationEnded.future)
          .timeout(const Duration(seconds: 5))
          .firstWhere((_) => true, orElse: () => null);
      if (changesModel) _emitRemoteModel(merged, emit, origin: origin);
      final committed = await saved;
      _requirePublicationOwner();
      if (committed == null) throw XmppAbortedException();
      event.result.complete(committed);
    } on XmppAbortedException catch (error, stack) {
      event.result.completeError(error, stack);
    } on TimeoutException catch (error, stack) {
      event.result.completeError(error, stack);
    }
  }

  void _emitRemoteModel(
    CalendarModel model,
    Emitter<CalendarState> emit, {
    _CalendarRemoteWrite? origin,
  }) {
    final registry = _storageRegistry;
    if (registry == null) {
      emitModel(model, emit, lastSyncTime: nextSyncTimestamp());
      return;
    }
    registry.withWriteOrigin(origin ?? _CalendarRemoteWrite(), () {
      emitModel(model, emit, lastSyncTime: nextSyncTimestamp());
    });
  }

  Future<void> _handleSnapshotPublishStatus(
    CalendarSnapshotPublishStatus status,
  ) async {
    if (_observationEnded.isCompleted ||
        _xmppService.myJid != _calendarAccountJid ||
        !identical(
          _storageRegistry?.storageForPrefix(storagePrefix),
          _calendarStorage,
        )) {
      return;
    }
    add(CalendarEvent.snapshotPublishStatusChanged(status: status));
  }

  void _onSnapshotPublishStatusChanged(
    CalendarSnapshotPublishStatusChanged event,
    Emitter<CalendarState> emit,
  ) {
    emit(state.copyWith(snapshotPublishStatus: event.status));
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
  ) async {
    await _awaitPersistedModel();
    if (signal.remoteModel case final remoteModel?) {
      await _mergeAndPersistRemoteModel(remoteModel);
    }
    return switch (signal.kind) {
      PersonalCalendarSnapshotSyncSignalKind.bootstrap =>
        _bootstrapPersonalCalendarSnapshot(),
      PersonalCalendarSnapshotSyncSignalKind.refresh =>
        _syncPersonalCalendarSnapshotStatus(
          origin: CalendarSnapshotSyncOrigin.background,
        ),
      PersonalCalendarSnapshotSyncSignalKind.publish =>
        publishPersonalCalendarSnapshot(
          _readPersistedModel(),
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
    CalendarTaskCreationError? taskCreationError,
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

  Future<void> _onModelPublicationRequested(
    _CalendarModelPublicationRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final syncManager = _syncManager;
    if (syncManager == null) return;
    try {
      _requirePublicationOwner();
      await syncManager.publishPersistedSnapshot(event.model);
    } on XmppAbortedException {
    }
  }

  @override
  void logError(String message, Object error) {
    SafeLogging.debugLog(message, name: 'CalendarBloc');
  }

  @override
  Future<void> close() async {
    if (!_observationEnded.isCompleted) _observationEnded.complete();
    _syncManager?.detach();
    await _modelPublicationSubscription?.cancel();
    final calendarSyncFlushCallback = _calendarSyncFlushCallback;
    if (calendarSyncFlushCallback != null) {
      _xmppService.unregisterCalendarSyncFlushCallback(
        calendarSyncFlushCallback,
      );
    }
    await _calendarSyncSubscription?.cancel();
    await _personalCalendarSnapshotSubscription?.cancel();
    await _calendarSyncWarningSubscription?.cancel();
    await Future.any([_pendingCalendarDispatch, _observationEnded.future]);
    await Future.any([
      _pendingPersonalCalendarSnapshotDispatch,
      _observationEnded.future,
    ]);
    return super.close();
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
      final synced = await syncManager.requestFullSync();
      if (_observationEnded.isCompleted) return;
      if (synced) {
        emit(
          state.copyWith(isSyncing: false, lastSyncTime: nextSyncTimestamp()),
        );
      } else {
        emit(state.copyWith(isSyncing: false));
      }
    } catch (error) {
      if (_observationEnded.isCompleted) return;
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
      final published = await syncManager.publishCurrentSnapshot();
      if (_observationEnded.isCompleted) return;
      if (published) {
        emit(
          state.copyWith(isSyncing: false, lastSyncTime: nextSyncTimestamp()),
        );
      } else {
        emit(state.copyWith(isSyncing: false));
      }
    } catch (error) {
      if (_observationEnded.isCompleted) return;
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
    _emitRemoteModel(currentModel.mergeWith(event.model), emit);
  }

  Future<void> _onRemoteTaskApplied(
    CalendarRemoteTaskApplied event,
    Emitter<CalendarState> emit,
  ) async {
    switch (event.operation) {
      case 'add':
        final CalendarModel updatedModel = state.model.replaceTasks(
          <String, CalendarTask>{event.task.id: event.task},
        );
        _emitRemoteModel(updatedModel, emit);
      case 'update':
        final CalendarModel updatedModel = state.model.updateTask(event.task);
        _emitRemoteModel(updatedModel, emit);
      case 'delete':
        final CalendarModel updatedModel = state.model.deleteTask(
          event.task.id,
        );
        _emitRemoteModel(updatedModel, emit);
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
              tasks: tasks.map(state.taskWithReminders),
              fileNamePrefix: 'calendar_tasks',
            )
          : await transferService.exportCriticalPathIcs(
              path: criticalPath,
              tasks: tasks.map(state.taskWithReminders),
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

final class _CalendarMeetingsSubscriptionRequested implements CalendarEvent {
  const _CalendarMeetingsSubscriptionRequested();
}

final class _CalendarModelPublicationRequested implements CalendarEvent {
  const _CalendarModelPublicationRequested(this.model);

  final CalendarModel model;
}

final class _CalendarRemoteWrite {}

final class _CalendarRemoteModelMergeRequested implements CalendarEvent {
  const _CalendarRemoteModelMergeRequested(this.model, this.result);

  final CalendarModel model;
  final Completer<CalendarModel> result;
}
