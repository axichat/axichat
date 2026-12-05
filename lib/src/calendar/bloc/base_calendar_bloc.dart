// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:uuid/uuid.dart';
import 'package:axichat/src/common/async_queue.dart';

import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/reminders/reminder_service.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_registry.dart';
import 'package:axichat/src/calendar/storage/calendar_state_storage_codec.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';

final class _CalendarReminderRulesSubscriptionRequested
    implements CalendarEvent {
  const _CalendarReminderRulesSubscriptionRequested();
}

final class _CalendarReminderSourcesSubscriptionRequested
    implements CalendarEvent {
  const _CalendarReminderSourcesSubscriptionRequested();
}

final class _CalendarTaskEditRequested implements CalendarEvent {
  const _CalendarTaskEditRequested(this.edit, this.result);

  final CalendarEvent edit;
  final Completer<CalendarFailure?> result;
}

enum _CalendarHistoryAction { undo, redo, targetedUndo, rollback }

class _CalendarHistoryEntry {
  _CalendarHistoryEntry({
    required this.operation,
    required this.isSelectionMode,
    required this.selectedTaskIds,
    required this.focusedCriticalPathId,
  });

  CalendarModelOperation operation;
  bool wasReversed = false;
  final bool isSelectionMode;
  final Set<String> selectedTaskIds;
  final String? focusedCriticalPathId;
}

abstract class BaseCalendarBloc
    extends HydratedBloc<CalendarEvent, CalendarState> {
  BaseCalendarBloc({
    required Storage storage,
    required String storagePrefix,
    String storageId = '',
    CalendarReminderController? reminderController,
    CalendarReminderSourceKind reminderSourceKind =
        CalendarReminderSourceKind.authenticated,
    ReminderService? reminderService,
    CalendarTransferService transferService = const CalendarTransferService(),
    String? reminderAccountAddress,
    DateTime Function()? now,
    CalendarDisplayTimeZone initialDisplayTimeZone =
        const CalendarDisplayTimeZone.device(),
  }) : _reminderController = reminderController,
       _reminderService = reminderService,
       _transferService = transferService,
       _reminderAccountAddress = reminderAccountAddress,
       _now = now ?? DateTime.now,
       _storagePrefix = storagePrefix,
       _storageId = storageId,
       _storage = storage,
       super(CalendarState.initial(displayTimeZone: initialDisplayTimeZone)) {
    _assertStorageRegistered();
    _reminderSource = reminderController?.registerSource(
      sourceId: _reminderSourceId,
      kind: reminderSourceKind,
    );
    on<CalendarStarted>(_onStarted);
    on<CalendarDataChanged>(_onDataChanged);
    on<CalendarReminderPermissionsRequested>(_onReminderPermissionsRequested);
    on<CalendarItemRemindersChanged>(_onItemRemindersChanged);
    on<_CalendarReminderRulesSubscriptionRequested>(
      _onReminderRulesSubscriptionRequested,
      transformer: restartable(),
    );
    if (reminderService != null) {
      add(const _CalendarReminderRulesSubscriptionRequested());
    }
    on<CalendarReminderSourcesChanged>(
      _onReminderSourcesChanged,
      transformer: sequential(),
    );
    on<_CalendarReminderSourcesSubscriptionRequested>(
      _onReminderSourcesSubscriptionRequested,
      transformer: restartable(),
    );
    on<CalendarTaskAdded>(_onTaskAdded);
    on<CalendarTaskUpdated>((event, emit) async {
      await _onTaskUpdated(event, emit);
    });
    on<_CalendarTaskEditRequested>(
      _onTaskEditRequested,
      transformer: sequential(),
    );
    on<CalendarTaskInteractionAcknowledged>(_onTaskInteractionAcknowledged);
    on<CalendarAlertBadgesAcknowledged>(_onAlertBadgesAcknowledged);
    on<CalendarTaskDeleted>(_onTaskDeleted);
    on<CalendarTaskCompleted>(_onTaskCompleted);
    on<CalendarTaskDropped>(_onTaskDropped);
    on<CalendarTaskResized>(_onTaskResized);
    on<CalendarTaskOccurrenceUpdated>((event, emit) async {
      await _onTaskOccurrenceUpdated(event, emit);
    });
    on<CalendarTaskPriorityChanged>(_onTaskPriorityChanged);
    on<CalendarTaskSplit>(_onTaskSplit);
    on<CalendarTaskRepeated>(_onTaskRepeated);
    on<CalendarDayEventAdded>(_onDayEventAdded);
    on<CalendarDayEventUpdated>(_onDayEventUpdated);
    on<CalendarDayEventDeleted>(_onDayEventDeleted);
    on<CalendarAvailabilityUpdated>(_onAvailabilityUpdated);
    on<CalendarAvailabilityOverlayUpdated>(_onAvailabilityOverlayUpdated);
    on<CalendarAvailabilityOverlayRemoved>(_onAvailabilityOverlayRemoved);
    on<CalendarQuickTaskAdded>(_onQuickTaskAdded);
    on<CalendarViewChanged>(_onViewChanged);
    on<CalendarDayViewSelected>(_onDayViewSelected);
    on<CalendarDateSelected>(_onDateSelected);
    on<CalendarErrorCleared>(_onErrorCleared);
    on<CalendarSelectionModeEntered>(_onSelectionModeEntered);
    on<CalendarSelectionAllRequested>(_onSelectionAllRequested);
    on<CalendarSelectionToggled>(_onSelectionToggled);
    on<CalendarSelectionCleared>(_onSelectionCleared);
    on<CalendarSelectionPriorityChanged>(_onSelectionPriorityChanged);
    on<CalendarSelectionCompletedToggled>(_onSelectionCompletedToggled);
    on<CalendarSelectionDeleted>(_onSelectionDeleted);
    on<CalendarSelectionRecurrenceChanged>(_onSelectionRecurrenceChanged);
    on<CalendarSelectionTitleChanged>(_onSelectionTitleChanged);
    on<CalendarSelectionDescriptionChanged>(_onSelectionDescriptionChanged);
    on<CalendarSelectionLocationChanged>(_onSelectionLocationChanged);
    on<CalendarSelectionChecklistChanged>(_onSelectionChecklistChanged);
    on<CalendarSelectionTimeShifted>(_onSelectionTimeShifted);
    on<CalendarSelectionRemindersChanged>(_onSelectionRemindersChanged);
    on<CalendarSelectionIdsAdded>(_onSelectionIdsAdded);
    on<CalendarSelectionIdsRemoved>(_onSelectionIdsRemoved);
    on<CalendarUndoRequested>(_onUndoRequested);
    on<CalendarRedoRequested>(_onRedoRequested);
    on<CalendarOperationUndoRequested>(_onOperationUndoRequested);
    on<CalendarTasksImported>(_onTasksImported);
    on<CalendarModelImported>(_onModelImported);
    on<CalendarSyncWarningRaised>(_onSyncWarningRaised);
    on<CalendarSyncWarningCleared>(_onSyncWarningCleared);
    on<CalendarSyncTimestampRecorded>(_onSyncTimestampRecorded);
    on<CalendarCriticalPathCreated>(_onCriticalPathCreated);
    on<CalendarCriticalPathRenamed>(_onCriticalPathRenamed);
    on<CalendarCriticalPathDeleted>(_onCriticalPathDeleted);
    on<CalendarCriticalPathTaskAdded>(_onCriticalPathTaskAdded);
    on<CalendarCriticalPathTaskRemoved>(_onCriticalPathTaskRemoved);
    on<CalendarCriticalPathFocused>(_onCriticalPathFocused);
    on<CalendarCriticalPathUnfocused>(_onCriticalPathUnfocused);
    on<CalendarCriticalPathReordered>(_onCriticalPathReordered);
    add(const _CalendarReminderSourcesSubscriptionRequested());
  }

  final CalendarReminderController? _reminderController;
  late final CalendarReminderSource? _reminderSource;
  final ReminderService? _reminderService;
  final CalendarTransferService _transferService;

  Future<CalendarTaskCreationResult> createTask(
    CalendarTask draft, {
    required List<String> queuedCriticalPathIds,
  }) async {
    if (isClosed) {
      return const CalendarTaskCreationRejected(
        CalendarTaskCreationError.addFailed,
      );
    }
    final result = Completer<CalendarTaskCreationResult>();
    final observation = stream.listen(
      (_) {},
      onDone: () {
        if (!result.isCompleted) {
          result.complete(
            const CalendarTaskCreationRejected(
              CalendarTaskCreationError.addFailed,
            ),
          );
        }
      },
    );
    add(
      CalendarEvent.taskAdded(
        title: draft.title,
        scheduledTime: draft.scheduledTime,
        description: draft.description,
        duration: draft.duration,
        deadline: draft.deadline,
        location: draft.location,
        endDate: draft.endDate,
        priority: draft.priority ?? TaskPriority.none,
        recurrence: draft.recurrence,
        checklist: List.unmodifiable(draft.checklist),
        queuedCriticalPathIds: List.unmodifiable(queuedCriticalPathIds),
        reminders: draft.reminders,
        icsMeta: draft.icsMeta,
        result: result,
      ),
    );
    try {
      return await result.future;
    } finally {
      await observation.cancel();
    }
  }

  Future<CalendarFailure?> saveTaskEdit(CalendarEvent edit) async {
    if (edit is! CalendarTaskUpdated &&
        edit is! CalendarTaskOccurrenceUpdated) {
      throw ArgumentError.value(edit, 'edit', 'Expected a task edit.');
    }
    final result = Completer<CalendarFailure?>();
    final observation = stream.listen(
      (_) {},
      onDone: () {
        if (!result.isCompleted) result.complete(CalendarFailure.updateFailed);
      },
    );
    try {
      add(_CalendarTaskEditRequested(edit, result));
      return await result.future;
    } finally {
      await observation.cancel();
    }
  }

  Future<void> _onTaskEditRequested(
    _CalendarTaskEditRequested event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final failure = switch (event.edit) {
        CalendarTaskUpdated edit => await _onTaskUpdated(
          edit,
          emit,
          confirmStorage: true,
        ),
        CalendarTaskOccurrenceUpdated edit => await _onTaskOccurrenceUpdated(
          edit,
          emit,
          confirmStorage: true,
        ),
        _ => throw StateError('Unsupported task edit.'),
      };
      if (!event.result.isCompleted) event.result.complete(failure);
    } finally {
      if (!event.result.isCompleted) {
        event.result.complete(CalendarFailure.updateFailed);
      }
    }
  }

  Future<void> _persistTaskEdit(
    CalendarTask task,
    Emitter<CalendarState> emit, {
    required bool confirmStorage,
  }) async {
    final model = state.model.updateTask(task);
    if (!confirmStorage) {
      emitModel(model, emit, isLoading: false);
      await onTaskUpdated(task);
      return;
    }
    final registry = HydratedBloc.storage;
    if (registry is! CalendarStorageRegistry) {
      throw const CalendarStorageException('Calendar storage is unavailable.');
    }
    _CalendarHistoryEntry? history;
    try {
      await registry.confirmWrite(
        storage: _storage,
        key: storageToken,
        update: () => history = _emitModelForRollback(
          model,
          emit,
          isLoading: null,
          clearError: true,
        ),
      );
    } on CalendarStorageException {
      if (!emit.isDone) _rollbackOperation(history, emit);
      rethrow;
    } on FileSystemException {
      if (!emit.isDone) _rollbackOperation(history, emit);
      rethrow;
    }
    await onTaskUpdated(task);
  }

  Future<File> exportSavedTasksIcs({
    required Iterable<String> taskIds,
    String? fileNamePrefix,
  }) {
    final tasks = taskIds
        .map((id) {
          final task = state.taskForId(id);
          if (task == null) throw CalendarTaskNotFoundException(id);
          return task;
        })
        .toList(growable: false);
    return _transferService.exportTasksIcs(
      tasks: tasks,
      fileNamePrefix: fileNamePrefix,
    );
  }

  DayEvent dayEventForAction(DayEvent draft, {required bool isNew}) {
    if (isNew) return draft;
    final saved = state.model.dayEvents[draft.id];
    if (saved == null) throw CalendarTaskNotFoundException(draft.id);
    final effective = state.dayEventWithReminders(saved);
    return draft.copyWith(
      reminders: effective.reminders,
      icsMeta: (draft.icsMeta ?? const CalendarIcsMeta()).copyWith(
        alarms:
            effective.icsMeta?.alarms ??
            effective.effectiveReminders.toAlarms(),
      ),
    );
  }

  Future<File> exportDayEventIcs({
    required DayEvent event,
    required bool isNew,
  }) => _transferService.exportDayEventIcs(
    event: dayEventForAction(event, isNew: isNew),
  );
  final String? _reminderAccountAddress;
  final DateTime Function() _now;
  final String _storagePrefix;
  final String _storageId;
  final Storage _storage;
  Timer? _reminderRefreshTimer;
  final AsyncQueue _reminderWrites = AsyncQueue();
  static const int _undoHistoryLimit = 50;
  final ListQueue<_CalendarHistoryEntry> _undoStack =
      ListQueue<_CalendarHistoryEntry>();
  final List<_CalendarHistoryEntry> _redoStack = [];
  @override
  String get id => _storageId;

  @override
  String get storagePrefix => _storagePrefix;

  String get _reminderSourceId => '$_storagePrefix:$_storageId';

  @override
  CalendarState? fromJson(Map<String, dynamic> json) {
    try {
      final restored = CalendarStateStorageCodec.decode(json);
      if (restored == null) {
        return null;
      }
      return _stateWithDerived(restored);
    } catch (error) {
      logError('Failed to restore calendar state', error);
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(CalendarState state) {
    try {
      return CalendarStateStorageCodec.encode(state);
    } catch (error) {
      logError('Failed to persist calendar state', error);
      return null;
    }
  }

  void _assertStorageRegistered() {
    final hydratedStorage = HydratedBloc.storage;
    if (hydratedStorage is CalendarStorageRegistry) {
      final registered = hydratedStorage.storageForPrefix(storagePrefix);
      assert(
        registered != null,
        '$runtimeType requires storage for prefix "$storagePrefix" to be registered.',
      );
      assert(
        identical(registered, _storage),
        '$runtimeType received an unregistered storage instance for prefix "$storagePrefix".',
      );
    }
  }

  void acknowledgeTaskInteraction(String taskId) {
    final String normalized = baseTaskIdFrom(taskId).trim();
    if (normalized.isEmpty) {
      return;
    }
    add(CalendarEvent.taskInteractionAcknowledged(taskId: normalized));
  }

  void commitTaskInteraction(CalendarTask snapshot) {
    final DateTime? scheduled = snapshot.scheduledTime;
    if (scheduled == null) {
      logError(
        'commitTaskInteraction requires a scheduledTime',
        ArgumentError.notNull('scheduledTime'),
      );
      return;
    }

    final CalendarTask normalized = snapshot.withScheduled(
      scheduledTime: scheduled,
    );
    final storedTask = state.model.tasks[normalized.id];
    if (storedTask != null) {
      final directTask = _resolveTaskTimes(storedTask);
      if (directTask.scheduledTime == null) {
        add(CalendarEvent.taskDropped(taskId: directTask.id, time: scheduled));
        return;
      }

      final Duration? previousDuration = directTask.effectiveDuration;
      final Duration? nextDuration = normalized.effectiveDuration;
      final bool startChanged =
          !(directTask.scheduledTime?.isAtSameMomentAs(scheduled) ?? false);
      final bool durationChanged =
          previousDuration != null &&
          nextDuration != null &&
          previousDuration.inMinutes != nextDuration.inMinutes;
      final previousEnd = directTask.effectiveEndDate;
      final nextEnd = normalized.effectiveEndDate;
      final bool endChanged = switch ((previousEnd, nextEnd)) {
        (null, null) => false,
        (final previous?, final next?) => !previous.isAtSameMomentAs(next),
        _ => true,
      };

      if (durationChanged || endChanged) {
        add(
          CalendarEvent.taskResized(
            taskId: directTask.id,
            scheduledTime: scheduled,
            duration: normalized.duration,
            endDate: normalized.effectiveEndDate,
          ),
        );
      } else if (startChanged) {
        add(CalendarEvent.taskDropped(taskId: directTask.id, time: scheduled));
      }
      return;
    }

    final String baseId = normalized.baseId;
    final CalendarTask? storedBase = state.model.tasks[baseId];
    final CalendarTask? baseTask = storedBase == null
        ? null
        : _resolveTaskTimes(storedBase);

    if (normalized.isOccurrence && baseTask != null) {
      add(
        CalendarEvent.taskOccurrenceUpdated(
          taskId: baseId,
          occurrenceId: normalized.id,
          scheduledTime: scheduled,
          duration: normalized.duration,
          endDate: normalized.effectiveEndDate,
        ),
      );
      return;
    }

    if (baseTask != null) {
      final Duration? previousDuration = baseTask.effectiveDuration;
      final Duration? nextDuration = normalized.effectiveDuration;
      final bool startChanged =
          !(baseTask.scheduledTime?.isAtSameMomentAs(scheduled) ?? false);
      final bool durationChanged =
          previousDuration != null &&
          nextDuration != null &&
          previousDuration.inMinutes != nextDuration.inMinutes;
      final bool endChanged =
          baseTask.effectiveEndDate != normalized.effectiveEndDate;

      if (durationChanged || endChanged || startChanged) {
        add(
          CalendarEvent.taskResized(
            taskId: baseId,
            scheduledTime: scheduled,
            duration: normalized.duration,
            endDate: normalized.effectiveEndDate,
          ),
        );
      }
      return;
    }

    add(CalendarEvent.taskDropped(taskId: normalized.id, time: scheduled));
  }

  _CalendarHistoryEntry _historyEntry(CalendarModelOperation operation) =>
      _CalendarHistoryEntry(
        operation: operation,
        isSelectionMode: state.isSelectionMode,
        selectedTaskIds: Set.unmodifiable(state.selectedTaskIds),
        focusedCriticalPathId: state.focusedCriticalPathId,
      );

  bool _canUndo(CalendarModel model) =>
      _undoStack.isNotEmpty && _undoStack.last.operation.canRevert(model);

  bool _canRedo(CalendarModel model) =>
      _redoStack.isNotEmpty && _redoStack.last.operation.canRevert(model);

  _CalendarHistoryEntry? _historyEntryFor(String operationId) {
    for (final entry in [..._undoStack, ..._redoStack]) {
      if (entry.operation.id == operationId) return entry;
    }
    return null;
  }

  void _reverseHistoryEntry(
    _CalendarHistoryEntry entry,
    _CalendarHistoryAction action,
    Emitter<CalendarState> emit,
  ) {
    final operation = entry.operation;
    final restored = operation.revert(state.model, now: _now());
    if (restored == null) return;
    final reversal = CalendarModelOperation(
      id: const Uuid().v4(),
      before: state.model,
      after: restored,
    );
    final inverse = _historyEntry(reversal);
    entry.wasReversed = true;
    for (final pending in [..._undoStack, ..._redoStack]) {
      pending.operation = pending.operation.rebaseAfterReversal(
        operation,
        restored,
      );
    }
    switch (action) {
      case _CalendarHistoryAction.undo:
        _undoStack.remove(entry);
        _redoStack.add(inverse);
      case _CalendarHistoryAction.redo:
        _redoStack.remove(entry);
        _undoStack.add(inverse);
      case _CalendarHistoryAction.targetedUndo:
        _redoStack.clear();
        _undoStack.add(inverse);
      case _CalendarHistoryAction.rollback:
        _undoStack.remove(entry);
        _redoStack.remove(entry);
    }
    if (_undoStack.length > _undoHistoryLimit) _undoStack.removeFirst();
    final restoreSelection =
        action == _CalendarHistoryAction.undo ||
        action == _CalendarHistoryAction.redo;
    emitModel(
      restored,
      emit,
      recordHistory: false,
      operation: reversal,
      isSelectionMode: restoreSelection ? entry.isSelectionMode : null,
      selectedTaskIds: restoreSelection ? entry.selectedTaskIds : null,
      focusedCriticalPathId: restoreSelection
          ? entry.focusedCriticalPathId
          : null,
      focusedCriticalPathSpecified: restoreSelection,
    );
  }

  _CalendarHistoryEntry? _emitModelForRollback(
    CalendarModel model,
    Emitter<CalendarState> emit, {
    bool? isLoading = false,
    bool clearError = false,
  }) {
    final operation = emitModel(
      model,
      emit,
      isLoading: isLoading,
      clearError: clearError,
    );
    if (operation == null) return null;
    return _historyEntryFor(operation.id)!;
  }

  void _rollbackOperation(
    _CalendarHistoryEntry? entry,
    Emitter<CalendarState> emit,
  ) {
    if (entry == null || entry.wasReversed) return;
    _reverseHistoryEntry(entry, _CalendarHistoryAction.rollback, emit);
  }

  void _emitSelectionState({
    required Emitter<CalendarState> emit,
    required bool isSelectionMode,
    required Set<String> selectedTaskIds,
  }) {
    final Set<String> sanitizedSelection = _filterSelectionForFocus(
      focusedPathId: state.focusedCriticalPathId,
      model: state.model,
      selection: selectedTaskIds,
    );
    final bool nextMode = isSelectionMode && sanitizedSelection.isNotEmpty;
    emit(
      state.copyWith(
        isSelectionMode: nextMode,
        selectedTaskIds: nextMode ? sanitizedSelection : const <String>{},
        canUndo: _canUndo(state.model),
        canRedo: _canRedo(state.model),
      ),
    );
  }

  Future<void> _onStarted(
    CalendarStarted event,
    Emitter<CalendarState> emit,
  ) async {
    emitModel(state.model, emit, selectedDate: state.selectedDate);
  }

  Future<void> _onDataChanged(
    CalendarDataChanged event,
    Emitter<CalendarState> emit,
  ) async {
    emitModel(state.model, emit, selectedDate: state.selectedDate);
    await _synchronizeReminders(emit);
  }

  Future<void> _onReminderPermissionsRequested(
    CalendarReminderPermissionsRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (await _reminderController?.requestReminderPermissions() == true) {
      await _synchronizeReminders(emit);
    }
  }

  Future<void> _onReminderRulesSubscriptionRequested(
    _CalendarReminderRulesSubscriptionRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final service = _reminderService;
    if (service == null) return;
    if (_reminderAccountAddress == null) {
      throw StateError(
        'A synchronized calendar requires its reminder account.',
      );
    }
    await emit.forEach(
      service.watchReminderRules(),
      onData: (rules) {
        final updated = state.copyWith(
          reminderAccountAddress: _reminderAccountAddress,
          reminderRules: rules,
        );
        return updated.copyWith(
          dueReminders: _getDueReminders(
            updated.calendarWithReminderPreferences,
          ),
        );
      },
    );
  }

  Future<void> _onItemRemindersChanged(
    CalendarItemRemindersChanged event,
    Emitter<CalendarState> emit,
  ) => _saveReminderEdits({event.actionKey}, () => [event], emit);

  Future<void> _saveReminderEdits(
    Set<String> actionKeys,
    List<CalendarItemRemindersChanged> Function() prepareEdits,
    Emitter<CalendarState> emit,
  ) async {
    if (actionKeys.isEmpty) return;
    emit(
      state.copyWith(
        pendingReminderSaves: {
          ...state.pendingReminderSaves,
          for (final key in actionKeys)
            key: (state.pendingReminderSaves[key] ?? 0) + 1,
        },
      ),
    );
    try {
      await _reminderWrites.run(() async {
        emit(
          state.copyWith(
            failedReminderEdits: {...state.failedReminderEdits}
              ..removeWhere((key, _) => actionKeys.contains(key)),
          ),
        );
        final edits = prepareEdits();
        try {
          for (final edit in edits) {
            _validateReminderEdit(edit);
          }
        } on CalendarTaskNotFoundException {
          for (final edit in edits) {
            _emitReminderFailure(edit, emit);
          }
          return;
        } on FormatException {
          for (final edit in edits) {
            _emitReminderFailure(edit, emit);
          }
          return;
        }
        for (final edit in edits) {
          await _saveItemReminder(edit, emit);
        }
      });
    } finally {
      emit(
        state.copyWith(
          pendingReminderSaves: {
            for (final entry in state.pendingReminderSaves.entries)
              if (!actionKeys.contains(entry.key))
                entry.key: entry.value
              else if (entry.value > 1)
                entry.key: entry.value - 1,
          },
        ),
      );
    }
  }

  void _emitReminderFailure(
    CalendarItemRemindersChanged event,
    Emitter<CalendarState> emit,
  ) {
    emit(
      state.copyWith(
        failedReminderEdits: {
          ...state.failedReminderEdits,
          event.actionKey: (
            preferences: event.preferences,
            alarms: event.alarms,
          ),
        },
      ),
    );
  }

  void _validateReminderEdit(CalendarItemRemindersChanged event) {
    final List<CalendarAlarm> previous;
    switch (event.kind) {
      case ReminderKind.task:
        final task = state.model.tasks[event.itemId];
        if (task == null) throw CalendarTaskNotFoundException(event.itemId);
        previous = state.taskWithReminders(task).icsMeta?.alarms ?? const [];
      case ReminderKind.dayEvent:
        final dayEvent = state.model.dayEvents[event.itemId];
        if (dayEvent == null) throw CalendarTaskNotFoundException(event.itemId);
        previous =
            state.dayEventWithReminders(dayEvent).icsMeta?.alarms ?? const [];
      case ReminderKind.meeting:
        throw StateError('Meeting reminders are not private calendar items.');
    }
    if (event.alarms case final alarms?) {
      if (!CalendarAlarm.hasValidAlarms(alarms, previous: previous)) {
        throw const FormatException('Invalid alarm numeric value.');
      }
    }
  }

  Future<void> _saveItemReminder(
    CalendarItemRemindersChanged event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      _validateReminderEdit(event);
      final service = _reminderService;
      final value = event.preferences.normalizedWithAlarms(
        event.alarms ?? const [],
      );
      if (service != null) {
        final account = _reminderAccountAddress;
        if (account == null) throw StateError('Missing reminder account.');
        await service.setReminderRule(
          target: ReminderTarget(
            kind: event.kind,
            accountAddress: account,
            itemId: event.itemId,
          ),
          preferences: value.reminders,
          alarms: event.alarms == null ? null : value.advancedAlarms,
        );
      } else {
        switch (event.kind) {
          case ReminderKind.task:
            final task = state.model.tasks[event.itemId];
            if (task == null) throw CalendarTaskNotFoundException(event.itemId);
            final updated = task.copyWith(
              reminders: value.reminders,
              icsMeta: (task.icsMeta ?? const CalendarIcsMeta()).copyWith(
                alarms: value.reminders.mergeWithAdvancedAlarms(
                  event.alarms == null
                      ? ReminderPreferences.splitAlarms(
                          task.icsMeta?.alarms ?? const [],
                        ).advancedAlarms
                      : value.advancedAlarms,
                ),
              ),
            );
            emitModel(state.model.updateTask(updated), emit);
            await onTaskUpdated(updated);
          case ReminderKind.dayEvent:
            final dayEvent = state.model.dayEvents[event.itemId];
            if (dayEvent == null) {
              throw CalendarTaskNotFoundException(event.itemId);
            }
            final updated = dayEvent.copyWith(
              reminders: value.reminders,
              icsMeta: (dayEvent.icsMeta ?? const CalendarIcsMeta()).copyWith(
                alarms: value.reminders.mergeWithAdvancedAlarms(
                  event.alarms == null
                      ? ReminderPreferences.splitAlarms(
                          dayEvent.icsMeta?.alarms ?? const [],
                        ).advancedAlarms
                      : value.advancedAlarms,
                ),
              ),
            );
            emitModel(state.model.updateDayEvent(updated), emit);
            await onDayEventUpdated(updated);
          case ReminderKind.meeting:
            throw StateError(
              'Meeting reminders are not private calendar items.',
            );
        }
      }
    } on CalendarTaskNotFoundException {
      _emitReminderFailure(event, emit);
    } on FormatException {
      _emitReminderFailure(event, emit);
    } on FileSystemException {
      _emitReminderFailure(event, emit);
    }
  }

  Future<void> _onReminderSourcesChanged(
    CalendarReminderSourcesChanged event,
    Emitter<CalendarState> emit,
  ) => _synchronizeReminders(emit);

  Future<void> _synchronizeReminders(Emitter<CalendarState> emit) async {
    try {
      final DateTime now = _now();
      final source = _reminderSource;
      if (source == null) return;
      final ({bool permissionNeeded, DateTime? refreshAt})? result =
          await _reminderController?.syncSource(
            source: source,
            reminders: <Reminder>[
              ...state.calendarWithReminderPreferences.remindersAfter(now),
              ...state.meetings.remindersAfter(now),
            ],
          );
      if (emit.isDone) return;
      _reminderRefreshTimer?.cancel();
      final DateTime? refreshAt = result?.refreshAt;
      if (refreshAt != null) {
        _reminderRefreshTimer = Timer(refreshAt.difference(_now()), () {
          add(const CalendarReminderSourcesChanged());
        });
      } else {
        _reminderRefreshTimer = null;
      }
      final bool permissionNeeded = result?.permissionNeeded ?? false;
      if (state.reminderPermissionNeeded != permissionNeeded) {
        emit(state.copyWith(reminderPermissionNeeded: permissionNeeded));
      }
    } on PlatformException catch (error) {
      logError('Failed to schedule calendar reminders', error);
    }
  }

  Future<void> _onReminderSourcesSubscriptionRequested(
    _CalendarReminderSourcesSubscriptionRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final updates = emit.onEach(
      stream
          .map(
            (state) => (
              model: state.model,
              rules: state.reminderRules,
              meetings: state.meetings,
            ),
          )
          .distinct()
          .asyncMap((_) => _synchronizeReminders(emit)),
      onData: (_) {},
    );
    await _synchronizeReminders(emit);
    await updates;
  }

  Future<void> _onTaskAdded(
    CalendarTaskAdded event,
    Emitter<CalendarState> emit,
  ) async {
    CalendarTask? createdTask;
    CalendarModel updatedModel = state.model;
    String? lastAddedPathId;
    String? lastAddedTaskId;
    bool taskAddAttempted = false;
    try {
      final CalendarTaskCreationError? validationError =
          _taskTextValidationError(
            title: event.title,
            description: event.description,
          );
      if (validationError != null) {
        _emitTaskCreationValidationError(validationError, emit);
        event.result?.complete(CalendarTaskCreationRejected(validationError));
        return;
      }
      if (!CalendarAlarm.hasValidAlarms(event.icsMeta?.alarms ?? const [])) {
        throw const CalendarValidationException(
          'alarms',
          'Invalid numeric value',
        );
      }
      if (event.icsMeta?.geo?.hasValidCoordinates == false) {
        throw const CalendarValidationException(
          'coordinates',
          'Invalid coordinates',
        );
      }
      if (event.recurrence?.hasValidNumericValues() == false) {
        throw const CalendarValidationException(
          'recurrence',
          'Invalid numeric value',
        );
      }

      emit(
        state.copyWith(
          isLoading: true,
          error: null,
          isTaskCreationSubmitting: true,
          taskCreationError: null,
          lastCreatedTaskId: null,
          isCriticalPathMutating: event.queuedCriticalPathIds.isNotEmpty,
          criticalPathMutationError: null,
          lastCreatedCriticalPathId: null,
          lastCriticalPathTaskAddedPathId: null,
          lastCriticalPathTaskAddedTaskId: null,
        ),
      );

      final now = _now();
      final String? description = _normalizeOptionalText(event.description);
      final DateTime? scheduledTime = event.scheduledTime;
      final Duration? duration = event.duration;
      final DateTime? deadline = event.deadline;
      final String? location = _normalizeOptionalText(event.location);
      final RecurrenceRule? recurrence = _normalizeRecurrence(event.recurrence);
      final ReminderPreferences parsedReminders = _normalizeReminders(
        event.reminders,
      );
      final DateTime? computedEndDate =
          event.endDate ??
          (scheduledTime != null && duration != null
              ? scheduledTime.add(duration)
              : null);

      final List<TaskChecklistItem> checklist = _normalizedChecklist(
        event.checklist,
      );

      final task = CalendarTask.create(
        title: event.title,
        description: description,
        scheduledTime: scheduledTime,
        duration: duration,
        location: location,
        deadline: deadline,
        endDate: computedEndDate,
        priority: event.priority,
        recurrence: recurrence,
        checklist: checklist,
        reminders: parsedReminders,
        icsMeta: event.icsMeta,
      ).copyWith(modifiedAt: now);

      createdTask = task;
      updatedModel = state.model.addTask(task);
      var updatedPaths = const <CalendarCriticalPath>[];
      if (event.queuedCriticalPathIds.isNotEmpty) {
        final result = _applyQueuedCriticalPathAdds(
          model: updatedModel,
          task: task,
          pathIds: event.queuedCriticalPathIds,
        );
        updatedModel = result.$1;
        lastAddedPathId = result.$2;
        lastAddedTaskId = result.$3;
        updatedPaths = result.$4;
      }
      emitModel(
        updatedModel,
        emit,
        isLoading: false,
        isTaskCreationSubmitting: false,
        taskCreationError: null,
        lastCreatedTaskId: task.id,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCriticalPathTaskAddedPathId: lastAddedPathId,
        lastCriticalPathTaskAddedTaskId: lastAddedTaskId,
      );
      event.result?.complete(CalendarTaskCreationAccepted(task.id));
      taskAddAttempted = true;
      await onTaskAdded(task);
      if (_reminderService != null && event.reminders != null) {
        await _onItemRemindersChanged(
          CalendarItemRemindersChanged(
            kind: ReminderKind.task,
            itemId: task.id,
            preferences: parsedReminders,
          ),
          emit,
        );
      }
      await _syncCriticalPathUpdates(updatedPaths);
    } on CalendarException catch (error) {
      if (createdTask == null) {
        _emitTaskCreationError(error, 'Failed to add task', emit);
        event.result?.complete(
          const CalendarTaskCreationRejected(
            CalendarTaskCreationError.addFailed,
          ),
        );
        return;
      }
      _emitTaskCreationFollowUpError(
        error,
        updatedModel,
        taskAccepted: taskAddAttempted,
        createdTaskId: createdTask.id,
        lastAddedPathId: lastAddedPathId,
        lastAddedTaskId: lastAddedTaskId,
        emit: emit,
      );
      final result = event.result;
      if (result != null && !result.isCompleted) {
        result.complete(
          CalendarTaskCreationAccepted(
            createdTask.id,
            criticalPathWarning: true,
          ),
        );
      }
      if (!taskAddAttempted) {
        await onTaskAdded(createdTask);
      }
    } finally {
      final result = event.result;
      if (result != null && !result.isCompleted) {
        result.complete(
          const CalendarTaskCreationRejected(
            CalendarTaskCreationError.addFailed,
          ),
        );
      }
    }
  }

  Future<CalendarFailure?> _onTaskUpdated(
    CalendarTaskUpdated event,
    Emitter<CalendarState> emit, {
    bool confirmStorage = false,
  }) async {
    try {
      final existingTask = state.model.tasks[event.task.id];
      if (existingTask == null) {
        throw CalendarTaskNotFoundException(event.task.id);
      }
      final textError = _taskTextValidationError(
        title: event.task.title == existingTask.title ? null : event.task.title,
        description: event.task.description == existingTask.description
            ? null
            : event.task.description,
      );
      if (textError != null) {
        throw CalendarValidationException(
          'task',
          textError.name,
          failure: textError.failure,
        );
      }
      for (final entry in event.task.occurrenceOverrides.entries) {
        final previous = existingTask.occurrenceOverrides[entry.key];
        final overrideError = _taskTextValidationError(
          title: entry.value.title == previous?.title
              ? null
              : entry.value.title,
          description: entry.value.description == previous?.description
              ? null
              : entry.value.description,
        );
        if (overrideError != null) {
          throw CalendarValidationException(
            'occurrence',
            overrideError.name,
            failure: overrideError.failure,
          );
        }
      }
      if (event.task.icsMeta?.geo != existingTask.icsMeta?.geo &&
          event.task.icsMeta?.geo?.hasValidCoordinates == false) {
        throw const CalendarValidationException(
          'coordinates',
          'Invalid coordinates',
        );
      }
      if (event.task.recurrence != existingTask.recurrence &&
          event.task.recurrence?.hasValidNumericValues(
                previous: existingTask.recurrence,
              ) ==
              false) {
        throw const CalendarValidationException(
          'recurrence',
          'Invalid numeric value',
        );
      }

      if (!confirmStorage) {
        emit(state.copyWith(isLoading: true, error: null));
      }
      final List<TaskChecklistItem> checklist = _normalizedChecklist(
        event.task.checklist,
      );

      final String? description = _normalizeOptionalText(
        event.task.description,
      );
      final DateTime? scheduledTime = event.task.scheduledTime;
      final Duration? duration = event.task.duration;
      final DateTime? deadline = event.task.deadline;
      final String? location = _normalizeOptionalText(event.task.location);
      final RecurrenceRule? recurrence = _normalizeRecurrence(
        event.task.recurrence,
      );
      final TaskPriority? priority = _normalizePriority(event.task.priority);
      final DateTime? computedEndDate =
          event.task.endDate ??
          (scheduledTime != null && duration != null
              ? scheduledTime.add(duration)
              : null);

      final DateTime now = _now();
      final updatedTask = event.task.copyWith(
        modifiedAt: now,
        checklist: checklist,
        description: description,
        scheduledTime: scheduledTime,
        duration: duration,
        deadline: deadline,
        endDate: computedEndDate,
        location: location,
        recurrence: recurrence,
        priority: priority,
        reminders: existingTask.reminders,
        icsMeta: (event.task.icsMeta ?? existingTask.icsMeta)?.copyWith(
          alarms: existingTask.icsMeta?.alarms ?? const [],
        ),
      );
      await _persistTaskEdit(
        const CalendarIcsCodec().updateTaskSchedulingDates(
          previous: existingTask,
          updated: updatedTask,
          collection: state.model.collection,
          preserveStoredDates: true,
        ),
        emit,
        confirmStorage: confirmStorage,
      );
      return null;
    } on CalendarException catch (error) {
      final failure = CalendarFailure.from(error);
      logError('Failed to update task', error);
      if (!confirmStorage && !emit.isDone) {
        emit(state.copyWith(isLoading: false, error: failure));
      }
      return failure;
    } on FileSystemException catch (error) {
      logError('Failed to update task', error);
      if (!confirmStorage && !emit.isDone) {
        emit(state.copyWith(isLoading: false, error: CalendarFailure.storage));
      }
      return CalendarFailure.storage;
    }
  }

  Future<void> _onTaskInteractionAcknowledged(
    CalendarTaskInteractionAcknowledged event,
    Emitter<CalendarState> emit,
  ) async {
    final String baseTaskId = baseTaskIdFrom(event.taskId).trim();
    if (baseTaskId.isEmpty) {
      return;
    }
    final CalendarTask? task = state.model.tasks[baseTaskId];
    if (task == null || task.isRead) {
      return;
    }
    final CalendarTask readTask = task.copyWith(
      isRead: true,
      modifiedAt: _now(),
    );
    final CalendarModel updatedModel = state.model
        .updateTask(readTask)
        .withLocalModificationTimes(previous: state.model, now: _now());
    for (final entry in [..._undoStack, ..._redoStack]) {
      entry.operation = entry.operation.acknowledgeTask(
        task,
        updatedModel.tasks[baseTaskId]!,
      );
    }
    emitModel(
      updatedModel,
      emit,
      selectedDate: state.selectedDate,
      recordHistory: false,
    );
  }

  Future<void> _onAlertBadgesAcknowledged(
    CalendarAlertBadgesAcknowledged event,
    Emitter<CalendarState> emit,
  ) async {
    final Set<String> dueKeys = state.dueCalendarAlertKeys(
      bucket: event.bucket,
      now: event.now,
    );
    final Set<String> nextKeys = state.retainedCalendarAlertAcknowledgmentKeys(
      event.now,
      keys: {...state.acknowledgedCalendarAlertKeys, ...dueKeys},
    );
    if (nextKeys.length == state.acknowledgedCalendarAlertKeys.length &&
        state.acknowledgedCalendarAlertKeys.containsAll(nextKeys)) {
      return;
    }
    emit(state.copyWith(acknowledgedCalendarAlertKeys: nextKeys));
  }

  Future<void> _onTaskDeleted(
    CalendarTaskDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final DateTime now = _now();
      final CalendarTask? directTaskEntry = state.model.tasks[event.taskId];
      if (directTaskEntry != null && event.taskId.contains('::')) {
        final CalendarTask task = directTaskEntry.copyWith(modifiedAt: now);
        emit(state.copyWith(isLoading: true, error: null));

        final updatedModel = state.model.deleteTask(event.taskId);
        final remainingSelection = state.selectedTaskIds
            .where((id) => id != event.taskId)
            .toSet();
        final bool nextSelectionMode =
            state.isSelectionMode && remainingSelection.isNotEmpty;

        emitModel(
          updatedModel,
          emit,
          isLoading: false,
          isSelectionMode: nextSelectionMode,
          selectedTaskIds: remainingSelection,
        );

        await onTaskDeleted(task);
        return;
      }

      final occurrenceKey = occurrenceKeyFrom(event.taskId);
      final targetTaskId = occurrenceKey == null
          ? event.taskId
          : baseTaskIdFrom(event.taskId);
      final taskToDelete = state.model.tasks[targetTaskId];
      if (taskToDelete == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }

      if (occurrenceKey != null && taskToDelete.hasRecurrenceData) {
        emit(state.copyWith(isLoading: true, error: null));

        final overrides = Map<String, TaskOccurrenceOverride>.from(
          taskToDelete.occurrenceOverrides,
        );
        final TaskOccurrenceOverride? existing = overrides[occurrenceKey];
        final TaskOccurrenceOverride baseOverride =
            existing ?? const TaskOccurrenceOverride();
        overrides[occurrenceKey] = baseOverride.copyWith(isCancelled: true);

        final updatedTask = taskToDelete.copyWith(
          occurrenceOverrides: overrides,
          modifiedAt: now,
        );
        final updatedModel = state.model.updateTask(updatedTask);
        emitModel(updatedModel, emit, isLoading: false);

        await onTaskUpdated(updatedTask);
        return;
      }

      emit(state.copyWith(isLoading: true, error: null));

      final CalendarTask deletedTask = taskToDelete.copyWith(modifiedAt: now);
      final CalendarModel updatedModel = state.model.deleteTask(targetTaskId);
      final remainingSelection = state.selectedTaskIds
          .where((id) => id != targetTaskId)
          .toSet();
      final bool nextSelectionMode =
          state.isSelectionMode && remainingSelection.isNotEmpty;

      emitModel(
        updatedModel,
        emit,
        isLoading: false,
        isSelectionMode: nextSelectionMode,
        selectedTaskIds: remainingSelection,
      );

      await onTaskDeleted(deletedTask);
    } catch (error) {
      await _handleError(
        error,
        'Failed to delete task',
        emit,
        fallback: CalendarFailure.deleteFailed,
      );
    }
  }

  Future<void> _onTaskCompleted(
    CalendarTaskCompleted event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final existingTask = state.model.tasks[event.taskId];
      if (existingTask == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }

      emit(state.copyWith(isLoading: true, error: null));

      final DateTime now = _now();
      final updatedTask = existingTask.copyWith(
        isCompleted: event.completed,
        modifiedAt: now,
      );
      final updatedModel = state.model.updateTask(updatedTask);
      emitModel(updatedModel, emit, isLoading: false);

      await onTaskCompleted(updatedTask);
    } catch (error) {
      await _handleError(
        error,
        'Failed to update task completion',
        emit,
        fallback: CalendarFailure.updateFailed,
      );
    }
  }

  Future<void> _onTaskDropped(
    CalendarTaskDropped event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final task = state.model.tasks[event.taskId];
      if (task == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }

      final resolvedTask = _resolveTaskTimes(task);
      final DateTime? scheduled = resolvedTask.scheduledTime;
      if (scheduled == null) {
        final DateTime newStart = event.time;
        final Duration preservedDuration =
            task.duration ??
            (task.endDate != null && task.scheduledTime != null
                ? task.endDate!.difference(task.scheduledTime!)
                : _taskDuration(task));
        final Duration ensuredDuration = preservedDuration.inMinutes > 0
            ? preservedDuration
            : const Duration(hours: 1);
        final DateTime newEndDate = newStart.add(ensuredDuration);

        final DateTime now = _now();
        final CalendarTask scheduledTask = task.copyWith(
          scheduledTime: newStart,
          duration: ensuredDuration,
          endDate: newEndDate,
          modifiedAt: now,
        );

        final CalendarModel updatedModel = state.model.updateTask(
          scheduledTask,
        );
        emitModel(updatedModel, emit);

        await onTaskUpdated(scheduledTask);
        return;
      }

      final Duration startDelta = event.time.difference(scheduled);
      final CalendarTask? shifted = _shiftTaskTiming(
        resolvedTask,
        startDelta,
        Duration.zero,
      );
      if (shifted == null || identical(shifted, resolvedTask)) {
        return;
      }

      final DateTime now = _now();
      final updatedTask = _withUpdatedSchedulingDates(
        task,
        shifted.copyWith(modifiedAt: now),
      );
      final updatedModel = state.model.updateTask(updatedTask);
      emitModel(updatedModel, emit);

      await onTaskUpdated(updatedTask);
    } catch (error) {
      logError('Failed to drop task', error);
      emit(state.copyWith(error: CalendarFailure.from(error)));
    }
  }

  Future<void> _onTaskResized(
    CalendarTaskResized event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final storedTask = state.model.tasks[event.taskId];
      if (storedTask == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }
      final task = _resolveTaskTimes(storedTask);
      final DateTime? scheduled = task.scheduledTime;
      if (scheduled == null) {
        throw const CalendarValidationException(
          'scheduledTime',
          'Task requires a scheduled time before resizing',
        );
      }

      final DateTime newStart = event.scheduledTime ?? scheduled;
      final resizedEnd = event.endDate;
      Duration newDuration = resizedEnd == null
          ? event.duration ?? _taskDuration(task)
          : resizedEnd.difference(newStart);
      if (newDuration.inMinutes < 15) {
        newDuration = const Duration(minutes: 15);
      }
      final newEndDate = newStart.add(newDuration);

      final DateTime now = _now();
      final updatedTask = _withUpdatedSchedulingDates(
        storedTask,
        task.copyWith(
          scheduledTime: newStart,
          duration: newDuration,
          endDate: newEndDate,
          modifiedAt: now,
        ),
      );
      final updatedModel = state.model.updateTask(updatedTask);
      emitModel(updatedModel, emit);

      await onTaskUpdated(updatedTask);
    } catch (error) {
      logError('Failed to resize task', error);
      emit(state.copyWith(error: CalendarFailure.from(error)));
    }
  }

  CalendarTask _withUpdatedSchedulingDates(
    CalendarTask previous,
    CalendarTask updated,
  ) => const CalendarIcsCodec().updateTaskSchedulingDates(
    previous: previous,
    updated: updated,
    collection: state.model.collection,
  );

  CalendarTask _resolveTaskTimes(CalendarTask task) => const CalendarIcsCodec()
      .resolveRetainedTaskDates(task, state.model.collection);

  Future<CalendarFailure?> _onTaskOccurrenceUpdated(
    CalendarTaskOccurrenceUpdated event,
    Emitter<CalendarState> emit, {
    bool confirmStorage = false,
  }) async {
    try {
      final task = state.model.tasks[event.taskId];
      if (task == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }

      final occurrenceKey = occurrenceKeyFrom(event.occurrenceId);
      if (occurrenceKey == null || occurrenceKey.isEmpty) {
        throw const CalendarValidationException(
          'occurrenceId',
          'Invalid occurrence identifier',
        );
      }

      final overrides = Map<String, TaskOccurrenceOverride>.from(
        task.occurrenceOverrides,
      );
      final existing = overrides[occurrenceKey];

      final TaskOccurrenceOverride baseOverride =
          existing ?? const TaskOccurrenceOverride();
      final bool? completedOverride = event.isCompleted == null
          ? baseOverride.isCompleted
          : (event.isCompleted == task.isCompleted ? null : event.isCompleted);
      final TaskOccurrenceOverride updatedOverride = baseOverride.copyWith(
        scheduledTime: event.scheduledTime ?? baseOverride.scheduledTime,
        duration: event.duration ?? baseOverride.duration,
        endDate: event.endDate ?? baseOverride.endDate,
        isCancelled: event.isCancelled ?? baseOverride.isCancelled,
        isCompleted: completedOverride,
        checklist: event.checklist ?? baseOverride.checklist,
        range:
            event.scheduledTime != null ||
                event.duration != null ||
                event.endDate != null
            ? event.range
            : baseOverride.range,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }

      final DateTime now = _now();
      final updatedTask = task.copyWith(
        occurrenceOverrides: overrides,
        modifiedAt: now,
      );
      await _persistTaskEdit(updatedTask, emit, confirmStorage: confirmStorage);
      return null;
    } on CalendarException catch (error) {
      final failure = CalendarFailure.from(error);
      logError('Failed to update occurrence', error);
      if (!confirmStorage && !emit.isDone) emit(state.copyWith(error: failure));
      return failure;
    } on FileSystemException catch (error) {
      logError('Failed to update occurrence', error);
      if (!confirmStorage && !emit.isDone) {
        emit(state.copyWith(error: CalendarFailure.storage));
      }
      return CalendarFailure.storage;
    }
  }

  Future<void> _onTaskPriorityChanged(
    CalendarTaskPriorityChanged event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final task = state.model.tasks[event.taskId];
      if (task == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }

      final updatedTask = task.copyWith(
        priority: event.priority == TaskPriority.none ? null : event.priority,
        modifiedAt: _now(),
      );
      final updatedModel = state.model.updateTask(updatedTask);
      emitModel(updatedModel, emit);

      await onTaskUpdated(updatedTask);
    } catch (error) {
      logError('Failed to change priority', error);
      emit(state.copyWith(error: CalendarFailure.from(error)));
    }
  }

  Future<void> _onTaskSplit(
    CalendarTaskSplit event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final CalendarTask requestedTarget = event.target;
      final CalendarTask? baseTask = state.model.tasks[requestedTarget.baseId];
      if (baseTask == null) {
        throw CalendarTaskNotFoundException(requestedTarget.baseId);
      }

      final CalendarTask effectiveTarget = _resolveTaskTimes(
        _resolveSplitTarget(requestedTarget, baseTask),
      );

      final DateTime? start = effectiveTarget.scheduledTime;
      if (start == null) {
        return;
      }

      final Duration totalDuration = _taskDuration(effectiveTarget);
      if (totalDuration.inMinutes <= 0) {
        return;
      }

      final DateTime end = start.add(totalDuration);
      final DateTime splitTime = start.isUtc
          ? event.splitTime.toUtc()
          : event.splitTime;
      if (!splitTime.isAfter(start) || !splitTime.isBefore(end)) {
        return;
      }

      final Duration leftDuration = splitTime.difference(start);
      final Duration rightDuration = end.difference(splitTime);
      if (leftDuration.inMicroseconds <= 0 ||
          rightDuration.inMicroseconds <= 0) {
        return;
      }

      final now = _now();

      CalendarModel model = state.model;
      final updates = <String, CalendarTask>{};
      CalendarTask? createdTask;

      final bool targetIsOccurrence = effectiveTarget.id != baseTask.id;
      final String targetId = requestedTarget.id;
      final DateTime leftEnd = splitTime;
      final DateTime rightEnd = end;
      CalendarTask createRightTask(CalendarTask source) =>
          _withUpdatedSchedulingDates(
            source,
            source.copyWith(
              id: '${source.baseId}::${const Uuid().v4()}',
              scheduledTime: splitTime,
              duration: rightDuration,
              endDate: rightEnd,
              deadline: _resolveTaskTimes(source).deadline,
              recurrence: null,
              occurrenceOverrides: const {},
              icsMeta: source.icsMeta?.copyWith(uid: const Uuid().v4()),
              createdAt: now,
              modifiedAt: now,
            ),
          );

      if (baseTask.hasRecurrenceData && targetId.contains('::')) {
        final String? occurrenceKey = occurrenceKeyFrom(targetId);
        if (occurrenceKey != null && occurrenceKey.isNotEmpty) {
          final overrides = Map<String, TaskOccurrenceOverride>.from(
            baseTask.occurrenceOverrides,
          );
          final TaskOccurrenceOverride? existing = overrides[occurrenceKey];
          final TaskOccurrenceOverride baseOverride =
              existing ?? const TaskOccurrenceOverride();
          final TaskOccurrenceOverride updatedOverride = baseOverride.copyWith(
            scheduledTime: start,
            duration: leftDuration,
            endDate: leftEnd,
          );

          if (updatedOverride.isEmpty) {
            overrides.remove(occurrenceKey);
          } else {
            overrides[occurrenceKey] = updatedOverride;
          }

          final CalendarTask updatedBase = baseTask.copyWith(
            occurrenceOverrides: overrides,
            modifiedAt: now,
          );
          updates[baseTask.id] = updatedBase;

          createdTask = createRightTask(effectiveTarget);

          model = model.replaceTasks(updates);
          model = model.addTask(createdTask);

          emitModel(model, emit, selectedTaskIds: state.selectedTaskIds);

          await onTaskUpdated(updatedBase);
          await onTaskAdded(createdTask);
          return;
        }
      }

      if (targetIsOccurrence && !baseTask.hasRecurrenceData) {
        final CalendarTask updatedOccurrence = _withUpdatedSchedulingDates(
          effectiveTarget,
          effectiveTarget.copyWith(
            duration: leftDuration,
            endDate: leftEnd,
            modifiedAt: now,
          ),
        );
        updates[updatedOccurrence.id] = updatedOccurrence;

        createdTask = createRightTask(effectiveTarget);

        model = model.replaceTasks(updates);
        model = model.addTask(createdTask);

        emitModel(model, emit, selectedTaskIds: state.selectedTaskIds);

        await onTaskUpdated(updatedOccurrence);
        await onTaskAdded(createdTask);
        return;
      }

      final CalendarTask updatedBaseTask = _withUpdatedSchedulingDates(
        baseTask,
        baseTask.copyWith(
          scheduledTime: start,
          duration: leftDuration,
          endDate: leftEnd,
          modifiedAt: now,
        ),
      );
      updates[baseTask.id] = updatedBaseTask;

      createdTask = createRightTask(baseTask);

      model = model.replaceTasks(updates);
      model = model.addTask(createdTask);

      emitModel(model, emit, selectedTaskIds: state.selectedTaskIds);

      await onTaskUpdated(updatedBaseTask);
      await onTaskAdded(createdTask);
    } catch (error) {
      logError('Failed to split task', error);
      emit(state.copyWith(error: CalendarFailure.from(error)));
    }
  }

  Future<void> _onTaskRepeated(
    CalendarTaskRepeated event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final CalendarTask template = event.template;
      final String baseId = template.baseId;
      final CalendarTask? baseTask = state.model.tasks[baseId];
      final CalendarTask source = template;

      final now = _now();
      final String newId = const Uuid().v4();
      final DateTime newStart = event.scheduledTime;

      Duration appliedDuration =
          template.duration ?? baseTask?.duration ?? _taskDuration(source);

      if (template.scheduledTime != null && template.effectiveEndDate != null) {
        final Duration derived = template.effectiveEndDate!.difference(
          template.scheduledTime!,
        );
        if (derived.inMinutes > 0) {
          appliedDuration = derived;
        }
      } else if (baseTask?.scheduledTime != null &&
          baseTask?.effectiveEndDate != null) {
        final Duration derived = baseTask!.effectiveEndDate!.difference(
          baseTask.scheduledTime!,
        );
        if (derived.inMinutes > 0) {
          appliedDuration = derived;
        }
      }

      if (appliedDuration.inMinutes <= 0) {
        appliedDuration = const Duration(hours: 1);
      }
      final DateTime newEndDate = newStart.add(appliedDuration);

      final CalendarTask newTask = _withUpdatedSchedulingDates(
        source,
        source.copyWith(
          id: newId,
          scheduledTime: newStart,
          duration: appliedDuration,
          endDate: newEndDate,
          occurrenceOverrides: const {},
          createdAt: now,
          modifiedAt: now,
        ),
      );

      final updatedModel = state.model.addTask(newTask);
      final selectedIds = state.selectedTaskIds.contains(template.id)
          ? <String>{...state.selectedTaskIds, newTask.id}
          : state.selectedTaskIds;

      emitModel(
        updatedModel,
        emit,
        isSelectionMode: state.isSelectionMode,
        selectedTaskIds: selectedIds,
      );

      await onTaskAdded(newTask);
    } catch (error) {
      logError('Failed to repeat task', error);
      emit(state.copyWith(error: CalendarFailure.from(error)));
    }
  }

  Future<void> _onDayEventAdded(
    CalendarDayEventAdded event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      if (!CalendarAlarm.hasValidAlarms(event.icsMeta?.alarms ?? const [])) {
        throw const CalendarValidationException(
          'alarms',
          'Invalid numeric value',
        );
      }
      if (event.title.trim().isEmpty) {
        throw const CalendarValidationException(
          'title',
          'Title cannot be empty',
        );
      }

      emit(state.copyWith(isLoading: true, error: null));

      if (event.endDate != null && event.endDate!.isBefore(event.startDate)) {
        throw const CalendarValidationException(
          'date',
          'End date cannot be before the start date',
        );
      }

      final DayEvent dayEvent = DayEvent.create(
        title: event.title,
        startDate: event.startDate,
        endDate: event.endDate,
        description: event.description,
        reminders: event.reminders,
        icsMeta: event.icsMeta,
      );

      final CalendarModel updatedModel = state.model.addDayEvent(dayEvent);
      historyEntry = _emitModelForRollback(updatedModel, emit);
      await onDayEventAdded(dayEvent);
      if (_reminderService != null && event.reminders != null) {
        await _onItemRemindersChanged(
          CalendarItemRemindersChanged(
            kind: ReminderKind.dayEvent,
            itemId: dayEvent.id,
            preferences: dayEvent.effectiveReminders,
          ),
          emit,
        );
      }
    } catch (error) {
      _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to add day event', emit);
    }
  }

  Future<void> _onDayEventUpdated(
    CalendarDayEventUpdated event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      final DayEvent? existing = state.model.dayEvents[event.event.id];
      if (existing == null) {
        throw CalendarDayEventNotFoundException(event.event.id);
      }
      if (event.event.title.trim().isEmpty) {
        throw const CalendarValidationException(
          'title',
          'Title cannot be empty',
        );
      }

      emit(state.copyWith(isLoading: true, error: null));

      if (event.event.normalizedEnd.isBefore(event.event.normalizedStart)) {
        throw const CalendarValidationException(
          'date',
          'End date cannot be before the start date',
        );
      }

      final DateTime now = _now();
      final DayEvent normalized = event.event.normalizedCopy(
        modifiedAt: now,
        reminders: existing.reminders,
        icsMeta: (event.event.icsMeta ?? existing.icsMeta)?.copyWith(
          alarms: existing.icsMeta?.alarms ?? const [],
        ),
      );
      final CalendarModel updatedModel = state.model.updateDayEvent(normalized);
      historyEntry = _emitModelForRollback(updatedModel, emit);
      await onDayEventUpdated(normalized);
    } catch (error) {
      _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to update day event', emit);
    }
  }

  Future<void> _onDayEventDeleted(
    CalendarDayEventDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      final DayEvent? existing = state.model.dayEvents[event.eventId];
      if (existing == null) {
        throw CalendarDayEventNotFoundException(event.eventId);
      }
      emit(state.copyWith(isLoading: true, error: null));

      final DayEvent deleted = existing.copyWith(modifiedAt: _now());
      final CalendarModel updatedModel = state.model.deleteDayEvent(
        event.eventId,
      );
      historyEntry = _emitModelForRollback(updatedModel, emit);
      await onDayEventDeleted(deleted);
    } catch (error) {
      _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to delete day event', emit);
    }
  }

  Future<void> _onAvailabilityUpdated(
    CalendarAvailabilityUpdated event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      final CalendarAvailability availability = event.availability;
      if (!availability.end.value.isAfter(availability.start.value)) {
        throw const CalendarValidationException(
          'availability',
          'End date must be after the start date',
        );
      }
      emit(state.copyWith(isLoading: true, error: null));
      final CalendarModel updatedModel = state.model.upsertAvailability(
        availability,
      );
      historyEntry = _emitModelForRollback(updatedModel, emit);
      await onAvailabilityChanged(updatedModel);
    } catch (error) {
      _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to update availability', emit);
    }
  }

  Future<void> _onAvailabilityOverlayUpdated(
    CalendarAvailabilityOverlayUpdated event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      final String overlayId = event.overlayId.trim();
      if (overlayId.isEmpty) {
        throw const CalendarValidationException(
          'availabilityOverlay',
          'Overlay id cannot be empty',
        );
      }
      emit(state.copyWith(isLoading: true, error: null));
      final CalendarModel updatedModel = state.model.upsertAvailabilityOverlay(
        overlayId: overlayId,
        overlay: event.overlay,
      );
      historyEntry = _emitModelForRollback(updatedModel, emit);
      await onAvailabilityChanged(updatedModel);
    } catch (error) {
      _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to update overlay', emit);
    }
  }

  Future<void> _onAvailabilityOverlayRemoved(
    CalendarAvailabilityOverlayRemoved event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      final String overlayId = event.overlayId.trim();
      if (overlayId.isEmpty) {
        throw const CalendarValidationException(
          'availabilityOverlay',
          'Overlay id cannot be empty',
        );
      }
      if (!state.model.availabilityOverlays.containsKey(overlayId)) {
        return;
      }
      emit(state.copyWith(isLoading: true, error: null));
      final CalendarModel updatedModel = state.model.removeAvailabilityOverlay(
        overlayId,
      );
      historyEntry = _emitModelForRollback(updatedModel, emit);
      await onAvailabilityChanged(updatedModel);
    } catch (error) {
      _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to remove overlay', emit);
    }
  }

  Future<void> _onQuickTaskAdded(
    CalendarQuickTaskAdded event,
    Emitter<CalendarState> emit,
  ) async {
    CalendarTask? createdTask;
    CalendarModel updatedModel = state.model;
    String? lastAddedPathId;
    String? lastAddedTaskId;
    bool taskAddAttempted = false;
    try {
      final CalendarTaskCreationError? validationError =
          _taskTextValidationError(
            title: event.text,
            description: event.description,
          );
      if (validationError != null) {
        _emitTaskCreationValidationError(validationError, emit);
        return;
      }

      emit(
        state.copyWith(
          isLoading: true,
          error: null,
          isTaskCreationSubmitting: true,
          taskCreationError: null,
          lastCreatedTaskId: null,
          isCriticalPathMutating: event.queuedCriticalPathIds.isNotEmpty,
          criticalPathMutationError: null,
          lastCreatedCriticalPathId: null,
          lastCriticalPathTaskAddedPathId: null,
          lastCriticalPathTaskAddedTaskId: null,
        ),
      );

      final now = _now();
      final ReminderPreferences resolvedReminders = _normalizeReminders(
        event.reminders,
      );
      final task = CalendarTask.create(
        title: event.text.trim(),
        description: _normalizeOptionalText(event.description),
        deadline: event.deadline,
        priority: event.priority,
        checklist: _normalizedChecklist(event.checklist),
        reminders: resolvedReminders,
      ).copyWith(modifiedAt: now);

      createdTask = task;
      updatedModel = state.model.addTask(task);
      var updatedPaths = const <CalendarCriticalPath>[];
      if (event.queuedCriticalPathIds.isNotEmpty) {
        final result = _applyQueuedCriticalPathAdds(
          model: updatedModel,
          task: task,
          pathIds: event.queuedCriticalPathIds,
        );
        updatedModel = result.$1;
        lastAddedPathId = result.$2;
        lastAddedTaskId = result.$3;
        updatedPaths = result.$4;
      }
      emitModel(
        updatedModel,
        emit,
        isLoading: false,
        isTaskCreationSubmitting: false,
        taskCreationError: null,
        lastCreatedTaskId: task.id,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCriticalPathTaskAddedPathId: lastAddedPathId,
        lastCriticalPathTaskAddedTaskId: lastAddedTaskId,
      );
      taskAddAttempted = true;
      await onTaskAdded(task);
      if (_reminderService != null && event.reminders != null) {
        await _onItemRemindersChanged(
          CalendarItemRemindersChanged(
            kind: ReminderKind.task,
            itemId: task.id,
            preferences: resolvedReminders,
          ),
          emit,
        );
      }
      await _syncCriticalPathUpdates(updatedPaths);
    } catch (error) {
      if (createdTask == null) {
        _emitTaskCreationError(error, 'Failed to add quick task', emit);
        return;
      }
      _emitTaskCreationFollowUpError(
        error,
        updatedModel,
        taskAccepted: taskAddAttempted,
        createdTaskId: createdTask.id,
        lastAddedPathId: lastAddedPathId,
        lastAddedTaskId: lastAddedTaskId,
        emit: emit,
      );
      if (!taskAddAttempted) {
        await onTaskAdded(createdTask);
      }
    }
  }

  void _onSelectionModeEntered(
    CalendarSelectionModeEntered event,
    Emitter<CalendarState> emit,
  ) {
    final updatedSelection = <String>{...state.selectedTaskIds};
    if (event.taskId != null) {
      updatedSelection.addAll(_selectionGroupFor(event.taskId!));
    }
    if (updatedSelection.isEmpty) {
      return;
    }
    _emitSelectionState(
      emit: emit,
      isSelectionMode: true,
      selectedTaskIds: updatedSelection,
    );
  }

  void _onSelectionAllRequested(
    CalendarSelectionAllRequested event,
    Emitter<CalendarState> emit,
  ) {
    final selectableTaskIds = state.model.tasks.keys.toSet();
    if (selectableTaskIds.isEmpty) {
      return;
    }
    _emitSelectionState(
      emit: emit,
      isSelectionMode: true,
      selectedTaskIds: selectableTaskIds,
    );
  }

  void _onSelectionToggled(
    CalendarSelectionToggled event,
    Emitter<CalendarState> emit,
  ) {
    final toggledId = event.taskId;
    final currentSelection = <String>{...state.selectedTaskIds};
    final group = _selectionGroupFor(toggledId);
    if (group.isEmpty) {
      return;
    }
    final bool groupSelected =
        group.isNotEmpty && group.every((id) => currentSelection.contains(id));
    if (groupSelected) {
      currentSelection.removeAll(group);
    } else {
      currentSelection.addAll(group);
    }

    if (!state.isSelectionMode && !groupSelected) {
      currentSelection
        ..clear()
        ..addAll(group);
      _emitSelectionState(
        emit: emit,
        isSelectionMode: true,
        selectedTaskIds: currentSelection,
      );
      return;
    }

    final nextMode = currentSelection.isNotEmpty;
    _emitSelectionState(
      emit: emit,
      isSelectionMode: nextMode,
      selectedTaskIds: nextMode ? currentSelection : <String>{},
    );
  }

  void _onSelectionCleared(
    CalendarSelectionCleared event,
    Emitter<CalendarState> emit,
  ) {
    _emitSelectionState(
      emit: emit,
      isSelectionMode: false,
      selectedTaskIds: const <String>{},
    );
  }

  void _onSelectionIdsAdded(
    CalendarSelectionIdsAdded event,
    Emitter<CalendarState> emit,
  ) {
    if (event.taskIds.isEmpty) {
      return;
    }
    final updated = <String>{...state.selectedTaskIds, ...event.taskIds};
    _emitSelectionState(
      emit: emit,
      isSelectionMode: true,
      selectedTaskIds: updated,
    );
  }

  void _onSelectionIdsRemoved(
    CalendarSelectionIdsRemoved event,
    Emitter<CalendarState> emit,
  ) {
    if (event.taskIds.isEmpty) {
      return;
    }
    final updated = <String>{...state.selectedTaskIds}
      ..removeAll(event.taskIds);
    final bool nextMode = updated.isNotEmpty;
    _emitSelectionState(
      emit: emit,
      isSelectionMode: nextMode,
      selectedTaskIds: updated,
    );
  }

  Future<void> _onSelectionTitleChanged(
    CalendarSelectionTitleChanged event,
    Emitter<CalendarState> emit,
  ) async {
    final title = event.title.trim();
    if (title.isEmpty || state.selectedTaskIds.isEmpty) {
      return;
    }
    if (isCalendarTaskTitleTooLong(title)) {
      emit(state.copyWith(error: CalendarFailure.titleTooLong));
      return;
    }

    final now = _now();
    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};

    for (final id in state.selectedTaskIds) {
      final CalendarTask? direct = state.model.tasks[id];
      if (direct != null) {
        if (direct.title != title) {
          updates[id] = direct.copyWith(title: title, modifiedAt: now);
        }
        continue;
      }

      final String baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }

      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (occurrenceKey == null || occurrenceKey.isEmpty) {
        continue;
      }

      final CalendarTask baseReference = updates[baseId] ?? baseTask;
      final overrides = baseOverrideUpdates.putIfAbsent(
        baseId,
        () => Map<String, TaskOccurrenceOverride>.from(
          baseReference.occurrenceOverrides,
        ),
      );

      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ??
          baseReference.occurrenceOverrides[occurrenceKey] ??
          const TaskOccurrenceOverride();
      final String? overrideTitle = title == baseTask.title ? null : title;
      final TaskOccurrenceOverride updatedOverride = existing.copyWith(
        title: overrideTitle,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseTask =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }
      mergedUpdates[baseId] = baseTask.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(updatedModel, emit, selectedTaskIds: state.selectedTaskIds);

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onSelectionDescriptionChanged(
    CalendarSelectionDescriptionChanged event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }
    if (isCalendarTaskDescriptionTooLong(event.description)) {
      emit(state.copyWith(error: CalendarFailure.descriptionTooLong));
      return;
    }
    final String? normalized = event.description?.trim();
    final String? description = normalized == null || normalized.isEmpty
        ? null
        : normalized;

    final now = _now();
    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};

    for (final id in state.selectedTaskIds) {
      final CalendarTask? direct = state.model.tasks[id];
      if (direct != null) {
        if (direct.description != description) {
          updates[id] = direct.copyWith(
            description: description,
            modifiedAt: now,
          );
        }
        continue;
      }

      final String baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }

      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (occurrenceKey == null || occurrenceKey.isEmpty) {
        continue;
      }

      final CalendarTask baseReference = updates[baseId] ?? baseTask;
      final overrides = baseOverrideUpdates.putIfAbsent(
        baseId,
        () => Map<String, TaskOccurrenceOverride>.from(
          baseReference.occurrenceOverrides,
        ),
      );

      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ??
          baseReference.occurrenceOverrides[occurrenceKey] ??
          const TaskOccurrenceOverride();
      final String baseDescription = baseTask.description ?? '';
      final String newDescription = description ?? '';
      final String? overrideDescription = newDescription == baseDescription
          ? null
          : newDescription;
      final TaskOccurrenceOverride updatedOverride = existing.copyWith(
        description: overrideDescription,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseTask =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }
      mergedUpdates[baseId] = baseTask.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(updatedModel, emit, selectedTaskIds: state.selectedTaskIds);

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onSelectionLocationChanged(
    CalendarSelectionLocationChanged event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }
    final String? normalized = event.location?.trim();
    final String? location = normalized == null || normalized.isEmpty
        ? null
        : normalized;

    final now = _now();
    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};

    for (final id in state.selectedTaskIds) {
      final CalendarTask? direct = state.model.tasks[id];
      if (direct != null) {
        if (direct.location != location) {
          updates[id] = direct.copyWith(location: location, modifiedAt: now);
        }
        continue;
      }

      final String baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }

      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (occurrenceKey == null || occurrenceKey.isEmpty) {
        continue;
      }

      final CalendarTask baseReference = updates[baseId] ?? baseTask;
      final overrides = baseOverrideUpdates.putIfAbsent(
        baseId,
        () => Map<String, TaskOccurrenceOverride>.from(
          baseReference.occurrenceOverrides,
        ),
      );

      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ??
          baseReference.occurrenceOverrides[occurrenceKey] ??
          const TaskOccurrenceOverride();
      final String baseLocation = baseTask.location ?? '';
      final String newLocation = location ?? '';
      final String? overrideLocation = newLocation == baseLocation
          ? null
          : newLocation;
      final TaskOccurrenceOverride updatedOverride = existing.copyWith(
        location: overrideLocation,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseTask =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }
      mergedUpdates[baseId] = baseTask.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(updatedModel, emit, selectedTaskIds: state.selectedTaskIds);

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onSelectionChecklistChanged(
    CalendarSelectionChecklistChanged event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }
    final List<TaskChecklistItem> checklist = _normalizedChecklist(
      event.checklist,
    );
    final now = _now();
    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};

    for (final id in state.selectedTaskIds) {
      final CalendarTask? direct = state.model.tasks[id];
      if (direct != null) {
        if (!_checklistsEqual(direct.checklist, checklist)) {
          updates[id] = direct.copyWith(checklist: checklist, modifiedAt: now);
        }
        continue;
      }

      final String baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }

      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (occurrenceKey == null || occurrenceKey.isEmpty) {
        continue;
      }

      final CalendarTask baseReference = updates[baseId] ?? baseTask;
      final Map<String, TaskOccurrenceOverride> overrides = baseOverrideUpdates
          .putIfAbsent(
            baseId,
            () => Map<String, TaskOccurrenceOverride>.from(
              baseReference.occurrenceOverrides,
            ),
          );

      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ??
          baseReference.occurrenceOverrides[occurrenceKey] ??
          const TaskOccurrenceOverride();
      final bool matchesBase = _checklistsEqual(checklist, baseTask.checklist);
      final TaskOccurrenceOverride updatedOverride = existing.copyWith(
        checklist: matchesBase ? null : checklist,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseTask =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }
      mergedUpdates[baseId] = baseTask.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(updatedModel, emit, selectedTaskIds: state.selectedTaskIds);

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onSelectionTimeShifted(
    CalendarSelectionTimeShifted event,
    Emitter<CalendarState> emit,
  ) async {
    final Duration startDelta = event.startDelta ?? Duration.zero;
    final Duration endDelta = event.endDelta ?? Duration.zero;
    if (state.selectedTaskIds.isEmpty ||
        (startDelta == Duration.zero && endDelta == Duration.zero)) {
      return;
    }

    final now = _now();
    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};

    for (final id in state.selectedTaskIds) {
      final CalendarTask? direct = state.model.tasks[id];
      if (direct != null) {
        final CalendarTask? shifted = _shiftTaskTiming(
          _resolveTaskTimes(direct),
          startDelta,
          endDelta,
        );
        if (shifted != null && shifted != direct) {
          updates[id] = _withUpdatedSchedulingDates(
            direct,
            shifted.copyWith(modifiedAt: now),
          );
        }
        continue;
      }

      final String baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }

      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (occurrenceKey == null || occurrenceKey.isEmpty) {
        continue;
      }

      final CalendarTask? occurrence = baseTask.occurrenceForId(id);
      if (occurrence?.scheduledTime == null) {
        continue;
      }
      final CalendarTask? shiftedOccurrence = _shiftTaskTiming(
        occurrence!,
        startDelta,
        endDelta,
      );
      if (shiftedOccurrence == null) {
        continue;
      }

      final overrides = baseOverrideUpdates.putIfAbsent(
        baseId,
        () => Map<String, TaskOccurrenceOverride>.from(
          baseTask.occurrenceOverrides,
        ),
      );
      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ?? const TaskOccurrenceOverride();
      overrides[occurrenceKey] = existing.copyWith(
        scheduledTime: shiftedOccurrence.scheduledTime,
        duration: shiftedOccurrence.duration,
        endDate: shiftedOccurrence.effectiveEndDate,
      );
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseTask =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }
      mergedUpdates[baseId] = baseTask.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(updatedModel, emit, selectedTaskIds: state.selectedTaskIds);

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onSelectionRemindersChanged(
    CalendarSelectionRemindersChanged event,
    Emitter<CalendarState> emit,
  ) {
    final taskIds = event.taskIds.map(baseTaskIdFrom).toSet();
    return _saveReminderEdits(
      {for (final id in taskIds) 'task:$id'},
      () => [
        for (final id in taskIds)
          CalendarItemRemindersChanged(
            kind: ReminderKind.task,
            itemId: id,
            preferences:
                (state.taskForId(id)?.effectiveReminders ??
                        ReminderPreferences.defaults())
                    .withOffsets(event.offsets),
          ),
      ],
      emit,
    );
  }

  Set<String> _selectionGroupFor(String id) => <String>{id};

  List<TaskChecklistItem> _normalizedChecklist(List<TaskChecklistItem> source) {
    final List<TaskChecklistItem> normalized = <TaskChecklistItem>[];
    for (final TaskChecklistItem item in source) {
      final String label = item.label.trim();
      if (label.isEmpty) {
        continue;
      }
      normalized.add(item.copyWith(label: label));
    }
    return List<TaskChecklistItem>.unmodifiable(normalized);
  }

  String? _normalizeOptionalText(String? value) {
    final String? trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  RecurrenceRule? _normalizeRecurrence(RecurrenceRule? value) =>
      value == null || value.isNone ? null : value;

  TaskPriority? _normalizePriority(TaskPriority? value) {
    if (value == null || value == TaskPriority.none) {
      return null;
    }
    return value;
  }

  ReminderPreferences _normalizeReminders(ReminderPreferences? value) =>
      value?.normalized() ?? ReminderPreferences.defaults();

  bool _checklistsEqual(List<TaskChecklistItem> a, List<TaskChecklistItem> b) {
    if (identical(a, b)) {
      return true;
    }
    final List<TaskChecklistItem> normalizedA = _normalizedChecklist(a);
    final List<TaskChecklistItem> normalizedB = _normalizedChecklist(b);
    if (normalizedA.length != normalizedB.length) {
      return false;
    }
    for (var i = 0; i < normalizedA.length; i++) {
      final TaskChecklistItem left = normalizedA[i];
      final TaskChecklistItem right = normalizedB[i];
      if (left.label != right.label || left.isCompleted != right.isCompleted) {
        return false;
      }
    }
    return true;
  }

  Duration _taskDuration(CalendarTask task) {
    final DateTime? start = task.scheduledTime;
    if (start == null) {
      return const Duration(hours: 1);
    }
    final Duration? explicit = task.duration;
    if (explicit != null && explicit.inMinutes > 0) {
      return explicit;
    }
    final DateTime? end = task.effectiveEndDate;
    if (end != null && end.isAfter(start)) {
      return end.difference(start);
    }
    return const Duration(hours: 1);
  }

  CalendarTask _resolveSplitTarget(
    CalendarTask request,
    CalendarTask baseTask,
  ) {
    final CalendarTask? direct = state.model.tasks[request.id];
    if (direct != null) {
      return direct;
    }
    if (request.id == baseTask.id) {
      return baseTask;
    }
    return baseTask.occurrenceForId(request.id) ?? request;
  }

  CalendarTask? _shiftTaskTiming(
    CalendarTask task,
    Duration startDelta,
    Duration endDelta,
  ) {
    if (startDelta == Duration.zero && endDelta == Duration.zero) {
      return task;
    }
    final DateTime? start = task.scheduledTime;
    if (start == null) {
      return null;
    }

    final Duration originalDuration = _taskDuration(task);
    Duration newDuration = originalDuration + endDelta;
    if (newDuration.inMinutes < 15) {
      newDuration = const Duration(minutes: 15);
    }

    final DateTime newStart = start.add(startDelta);
    final DateTime newEnd = newStart.add(newDuration);

    DateTime? newEndDate = newEnd;
    if (task.endDate == null && task.duration == null) {
      newEndDate = null;
    }

    return task.copyWith(
      scheduledTime: newStart,
      duration: newDuration,
      endDate: newEndDate,
    );
  }

  Future<void> _onSelectionPriorityChanged(
    CalendarSelectionPriorityChanged event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }

    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};
    final now = _now();
    final TaskPriority? targetPriority = event.priority == TaskPriority.none
        ? null
        : event.priority;

    for (final id in state.selectedTaskIds) {
      final task = state.model.tasks[id];
      if (task != null) {
        updates[id] = task.copyWith(priority: targetPriority, modifiedAt: now);
        continue;
      }

      final baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (baseTask == null || occurrenceKey == null) {
        continue;
      }

      final TaskPriority? basePriority = baseTask.priority;
      final TaskPriority? overridePriority = targetPriority == basePriority
          ? null
          : targetPriority;
      final overrides = baseOverrideUpdates.putIfAbsent(
        baseId,
        () => Map<String, TaskOccurrenceOverride>.from(
          baseTask.occurrenceOverrides,
        ),
      );
      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ?? const TaskOccurrenceOverride();
      final TaskOccurrenceOverride updatedOverride = existing.copyWith(
        priority: overridePriority,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseSource =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseSource == null) {
        continue;
      }
      final CalendarTask updatedBase = baseSource.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
      mergedUpdates[baseId] = updatedBase;
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(
      updatedModel,
      emit,
      isSelectionMode: state.isSelectionMode,
      selectedTaskIds: state.selectedTaskIds,
    );

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onTasksImported(
    CalendarTasksImported event,
    Emitter<CalendarState> emit,
  ) async {
    final List<CalendarTask> incoming = event.tasks;
    if (incoming.isEmpty) {
      return;
    }
    try {
      for (final task in incoming) {
        task.validateImportedValues();
      }
      emit(
        state.copyWith(
          isLoading: true,
          error: null,
          importError: null,
          lastImportedTaskIds: const <String>[],
          lastImportedModelChecksum: null,
        ),
      );
      final now = _now();
      final existingIds = state.model.tasks.keys.toSet();
      final additions = <String, CalendarTask>{};
      for (final original in incoming) {
        CalendarTask next = original;
        if (next.id.isEmpty || existingIds.contains(next.id)) {
          next = next.copyWith(id: const Uuid().v4());
        }
        additions[next.id] = _taskWithNormalizedReminders(
          next,
        ).copyWith(modifiedAt: now);
        existingIds.add(next.id);
      }
      final updatedModel = state.model.replaceTasks(additions);
      emitModel(
        updatedModel,
        emit,
        isLoading: false,
        isSelectionMode: false,
        selectedTaskIds: const <String>{},
        importError: null,
        lastImportedTaskIds: additions.keys.toList(growable: false),
        lastImportedModelChecksum: null,
      );
      for (final task in additions.values) {
        await onTaskAdded(task);
      }
    } catch (error) {
      _emitImportError(error, 'Failed to import tasks', emit);
    }
  }

  Future<void> _onModelImported(
    CalendarModelImported event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      event.model.validateImportedValues();
      emit(
        state.copyWith(
          isLoading: true,
          error: null,
          importError: null,
          lastImportedTaskIds: const <String>[],
          lastImportedModelChecksum: null,
        ),
      );
      final CalendarModel importModel = _modelWithNormalizedTaskReminders(
        event.model,
      );
      final merged = state.model.mergeWith(importModel);
      emitModel(
        merged,
        emit,
        isLoading: false,
        isSelectionMode: false,
        selectedTaskIds: const <String>{},
        importError: null,
        lastImportedTaskIds: const <String>[],
        lastImportedModelChecksum: merged.checksum,
      );
      await onModelImported(merged);
    } catch (error) {
      _emitImportError(error, 'Failed to import calendar', emit);
    }
  }

  Future<void> _onCriticalPathCreated(
    CalendarCriticalPathCreated event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final String trimmedName = event.name.trim();
      if (trimmedName.isEmpty) {
        throw const CalendarValidationException(
          'criticalPath',
          'Path name cannot be empty',
        );
      }
      emit(
        state.copyWith(
          isCriticalPathMutating: true,
          criticalPathMutationError: null,
          error: null,
          lastCreatedCriticalPathId: null,
          lastCriticalPathTaskAddedPathId: null,
          lastCriticalPathTaskAddedTaskId: null,
        ),
      );
      final DateTime now = _now();
      final CalendarCriticalPath path = CalendarCriticalPath.create(
        name: trimmedName,
      ).copyWith(createdAt: now, modifiedAt: now);
      CalendarModel updatedModel = state.model.addCriticalPath(path);
      final String? initialTaskId = event.taskId;
      if (initialTaskId != null) {
        final CalendarTask? task = updatedModel.resolveTaskInstance(
          initialTaskId,
        );
        if (task != null) {
          updatedModel = updatedModel.addTaskToCriticalPath(
            pathId: path.id,
            taskId: task.baseId,
          );
        }
      }
      final createdPath = updatedModel.criticalPaths[path.id]!;
      emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCreatedCriticalPathId: path.id,
      );
      await onCriticalPathAdded(createdPath);
    } catch (error) {
      _emitCriticalPathMutationError(
        error,
        'Failed to create critical path',
        emit,
      );
    }
  }

  Future<void> _onCriticalPathRenamed(
    CalendarCriticalPathRenamed event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final CalendarCriticalPath? existing =
          state.model.criticalPaths[event.pathId];
      if (existing == null) {
        throw const CalendarValidationException(
          'criticalPath',
          'Critical path not found',
        );
      }
      final String trimmedName = event.name.trim();
      if (trimmedName.isEmpty) {
        throw const CalendarValidationException(
          'criticalPath',
          'Path name cannot be empty',
        );
      }
      final CalendarCriticalPath renamed = existing.rename(trimmedName);
      final CalendarModel updatedModel = state.model.updateCriticalPath(
        renamed,
      );
      emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
      );
      await onCriticalPathUpdated(renamed);
    } catch (error) {
      await _handleError(error, 'Failed to rename critical path', emit);
    }
  }

  Future<void> _onCriticalPathDeleted(
    CalendarCriticalPathDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final existingPath = state.model.criticalPaths[event.pathId];
      if (existingPath == null) {
        return;
      }
      final CalendarModel updatedModel = state.model.removeCriticalPath(
        event.pathId,
      );
      final bool shouldClearFocus = state.focusedCriticalPathId == event.pathId;
      emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: shouldClearFocus
            ? null
            : state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
      );
      final CalendarCriticalPath? archivedPath =
          updatedModel.criticalPaths[event.pathId];
      await onCriticalPathDeleted(archivedPath ?? existingPath);
    } catch (error) {
      await _handleError(error, 'Failed to delete critical path', emit);
    }
  }

  Future<void> _onCriticalPathTaskAdded(
    CalendarCriticalPathTaskAdded event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final CalendarCriticalPath? path =
          state.model.criticalPaths[event.pathId];
      if (path == null || path.isArchived) {
        throw const CalendarValidationException(
          'criticalPath',
          'Critical path not found',
        );
      }

      final CalendarTask? task = state.model.resolveTaskInstance(event.taskId);
      if (task == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }
      if (path.taskIds.contains(task.baseId)) {
        return;
      }

      emit(
        state.copyWith(
          isCriticalPathMutating: true,
          criticalPathMutationError: null,
          error: null,
          lastCreatedCriticalPathId: null,
          lastCriticalPathTaskAddedPathId: null,
          lastCriticalPathTaskAddedTaskId: null,
        ),
      );
      final CalendarModel updatedModel = state.model.addTaskToCriticalPath(
        pathId: path.id,
        taskId: task.baseId,
        index: event.index,
      );
      final updatedPath = updatedModel.criticalPaths[path.id]!;
      emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCriticalPathTaskAddedPathId: path.id,
        lastCriticalPathTaskAddedTaskId: task.baseId,
      );
      await onCriticalPathUpdated(updatedPath);
    } catch (error) {
      _emitCriticalPathMutationError(
        error,
        'Failed to add task to critical path',
        emit,
        fallback: CalendarFailure.addFailed,
      );
    }
  }

  Future<void> _onCriticalPathTaskRemoved(
    CalendarCriticalPathTaskRemoved event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      if (!state.model.criticalPaths.containsKey(event.pathId)) {
        return;
      }
      final CalendarModel updatedModel = state.model.removeTaskFromCriticalPath(
        pathId: event.pathId,
        taskId: baseTaskIdFrom(event.taskId),
      );
      emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
      );
      final updatedPath = updatedModel.criticalPaths[event.pathId]!;
      await onCriticalPathUpdated(updatedPath);
    } catch (error) {
      await _handleError(
        error,
        'Failed to remove task from critical path',
        emit,
      );
    }
  }

  Future<void> _onCriticalPathReordered(
    CalendarCriticalPathReordered event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final CalendarCriticalPath? path =
          state.model.criticalPaths[event.pathId];
      if (path == null || path.isArchived) {
        throw const CalendarValidationException(
          'criticalPath',
          'Critical path not found',
        );
      }

      final CalendarModel updatedModel = state.model.reorderCriticalPath(
        pathId: event.pathId,
        orderedTaskIds: event.orderedTaskIds,
      );
      emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
      );
      final reorderedPath = updatedModel.criticalPaths[event.pathId]!;
      await onCriticalPathUpdated(reorderedPath);
    } catch (error) {
      await _handleError(error, 'Failed to reorder critical path', emit);
    }
  }

  void _onCriticalPathFocused(
    CalendarCriticalPathFocused event,
    Emitter<CalendarState> emit,
  ) {
    _emitFocusedCriticalPath(event.pathId, emit);
  }

  void _onCriticalPathUnfocused(
    CalendarCriticalPathUnfocused event,
    Emitter<CalendarState> emit,
  ) {
    if (state.focusedCriticalPathId != event.pathId) {
      return;
    }
    _emitFocusedCriticalPath(null, emit);
  }

  void _emitFocusedCriticalPath(String? pathId, Emitter<CalendarState> emit) {
    final String? normalized = _normalizeFocusedPath(pathId, state.model);
    final Set<String> filteredSelection = _filterSelectionForFocus(
      focusedPathId: normalized,
      model: state.model,
      selection: state.selectedTaskIds,
    );
    final bool nextSelectionMode =
        state.isSelectionMode && filteredSelection.isNotEmpty;
    emit(
      state.copyWith(
        focusedCriticalPathId: normalized,
        isSelectionMode: nextSelectionMode,
        selectedTaskIds: nextSelectionMode
            ? filteredSelection
            : const <String>{},
        canUndo: _canUndo(state.model),
        canRedo: _canRedo(state.model),
      ),
    );
  }

  Future<void> _onSelectionCompletedToggled(
    CalendarSelectionCompletedToggled event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }

    final updates = <String, CalendarTask>{};
    final baseOverrideUpdates = <String, Map<String, TaskOccurrenceOverride>>{};
    final now = _now();

    for (final id in state.selectedTaskIds) {
      final task = state.model.tasks[id];
      if (task != null) {
        updates[id] = task.copyWith(
          isCompleted: event.completed,
          modifiedAt: now,
        );
        continue;
      }

      final baseId = baseTaskIdFrom(id);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      final String? occurrenceKey = occurrenceKeyFrom(id);
      if (baseTask == null || occurrenceKey == null) {
        continue;
      }

      final bool baseCompleted = baseTask.isCompleted;
      final bool? overrideCompleted = event.completed == baseCompleted
          ? null
          : event.completed;
      final overrides = baseOverrideUpdates.putIfAbsent(
        baseId,
        () => Map<String, TaskOccurrenceOverride>.from(
          baseTask.occurrenceOverrides,
        ),
      );
      final TaskOccurrenceOverride existing =
          overrides[occurrenceKey] ?? const TaskOccurrenceOverride();
      final TaskOccurrenceOverride updatedOverride = existing.copyWith(
        isCompleted: overrideCompleted,
      );

      if (updatedOverride.isEmpty) {
        overrides.remove(occurrenceKey);
      } else {
        overrides[occurrenceKey] = updatedOverride;
      }
    }

    if (updates.isEmpty && baseOverrideUpdates.isEmpty) {
      return;
    }

    final mergedUpdates = <String, CalendarTask>{...updates};
    for (final entry in baseOverrideUpdates.entries) {
      final String baseId = entry.key;
      final CalendarTask? baseSource =
          mergedUpdates[baseId] ?? state.model.tasks[baseId];
      if (baseSource == null) {
        continue;
      }
      final CalendarTask updatedBase = baseSource.copyWith(
        occurrenceOverrides: entry.value,
        modifiedAt: now,
      );
      mergedUpdates[baseId] = updatedBase;
    }

    final updatedModel = state.model.replaceTasks(mergedUpdates);
    emitModel(
      updatedModel,
      emit,
      isSelectionMode: state.isSelectionMode,
      selectedTaskIds: state.selectedTaskIds,
    );

    for (final task in mergedUpdates.values) {
      await onTaskUpdated(task);
    }
  }

  Future<void> _onSelectionDeleted(
    CalendarSelectionDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }

    final baseIds = <String>{};
    final occurrencesByBase = <String, Set<String>>{};

    for (final id in state.selectedTaskIds) {
      if (state.model.tasks.containsKey(id)) {
        baseIds.add(id);
        continue;
      }
      final String baseId = baseTaskIdFrom(id);
      if (baseId == id) {
        continue;
      }
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null || !baseTask.hasRecurrenceData) {
        continue;
      }
      occurrencesByBase.putIfAbsent(baseId, () => <String>{}).add(id);
    }

    final baseTasksToDelete = baseIds
        .map((id) => state.model.tasks[id])
        .whereType<CalendarTask>()
        .toList();

    final updatedBases = <String, CalendarTask>{};
    for (final entry in occurrencesByBase.entries) {
      final CalendarTask? baseTask = state.model.tasks[entry.key];
      if (baseTask == null) {
        continue;
      }
      final overrides = Map<String, TaskOccurrenceOverride>.from(
        baseTask.occurrenceOverrides,
      );
      var modified = false;
      for (final occurrenceId in entry.value) {
        final occurrenceKey = occurrenceKeyFrom(occurrenceId);
        if (occurrenceKey == null) {
          continue;
        }
        final TaskOccurrenceOverride? existing = overrides[occurrenceKey];
        final TaskOccurrenceOverride baseOverride =
            existing ?? const TaskOccurrenceOverride();
        overrides[occurrenceKey] = baseOverride.copyWith(isCancelled: true);
        modified = true;
      }
      if (!modified) {
        continue;
      }
      updatedBases[entry.key] = baseTask.copyWith(
        occurrenceOverrides: overrides,
        modifiedAt: _now(),
      );
    }

    CalendarModel model = state.model;

    if (updatedBases.isNotEmpty) {
      model = model.replaceTasks(updatedBases);
    }

    if (baseIds.isNotEmpty) {
      model = model.removeTasks(baseIds);
    }

    emitModel(
      model,
      emit,
      isSelectionMode: false,
      selectedTaskIds: const <String>{},
    );

    for (final task in updatedBases.values) {
      await onTaskUpdated(task);
    }

    for (final task in baseTasksToDelete) {
      await onTaskDeleted(task);
    }
  }

  Future<void> _onSelectionRecurrenceChanged(
    CalendarSelectionRecurrenceChanged event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.selectedTaskIds.isEmpty) {
      return;
    }

    final updates = <String, CalendarTask>{};
    final now = _now();
    final RecurrenceRule? normalizedRecurrence =
        (event.recurrence == null || event.recurrence!.isNone)
        ? null
        : event.recurrence;
    final Set<String> processedBaseIds = <String>{};

    bool recurrenceMatches(CalendarTask task) {
      final RecurrenceRule? current =
          (task.recurrence == null || task.recurrence!.isNone)
          ? null
          : task.recurrence;
      if (current == null && normalizedRecurrence == null) {
        return true;
      }
      if (current != null && normalizedRecurrence != null) {
        return current == normalizedRecurrence;
      }
      return false;
    }

    void queueUpdate(String taskId, CalendarTask task) {
      if (recurrenceMatches(task)) {
        return;
      }
      updates[taskId] = task.copyWith(
        recurrence: normalizedRecurrence,
        occurrenceOverrides: const {},
        modifiedAt: now,
      );
    }

    for (final id in state.selectedTaskIds) {
      final CalendarTask? direct = state.model.tasks[id];
      if (direct != null) {
        processedBaseIds.add(direct.id);
        queueUpdate(direct.id, direct);
        continue;
      }

      final String baseId = baseTaskIdFrom(id);
      if (baseId.isEmpty || processedBaseIds.contains(baseId)) {
        continue;
      }

      processedBaseIds.add(baseId);
      final CalendarTask? baseTask = state.model.tasks[baseId];
      if (baseTask == null) {
        continue;
      }

      queueUpdate(baseId, baseTask);
    }

    if (updates.isEmpty) {
      return;
    }

    if (updates.entries.any(
      (entry) =>
          entry.value.recurrence?.hasValidNumericValues(
            previous: state.model.tasks[entry.key]!.recurrence,
          ) ==
          false,
    )) {
      emit(state.copyWith(error: CalendarFailure.inputInvalid));
      return;
    }

    final updatedModel = state.model.replaceTasks(updates);
    emitModel(
      updatedModel,
      emit,
      isSelectionMode: state.isSelectionMode,
      selectedTaskIds: state.selectedTaskIds,
    );

    for (final task in updates.values) {
      await onTaskUpdated(task);
    }
  }

  void _onUndoRequested(
    CalendarUndoRequested event,
    Emitter<CalendarState> emit,
  ) {
    if (!_canUndo(state.model)) return;
    _reverseHistoryEntry(_undoStack.last, _CalendarHistoryAction.undo, emit);
  }

  void _onOperationUndoRequested(
    CalendarOperationUndoRequested event,
    Emitter<CalendarState> emit,
  ) {
    final entry = _historyEntryFor(event.operationId);
    if (entry == null || entry.wasReversed) return;
    _reverseHistoryEntry(entry, _CalendarHistoryAction.targetedUndo, emit);
  }

  void _onRedoRequested(
    CalendarRedoRequested event,
    Emitter<CalendarState> emit,
  ) {
    if (!_canRedo(state.model)) return;
    _reverseHistoryEntry(_redoStack.last, _CalendarHistoryAction.redo, emit);
  }

  void _onViewChanged(CalendarViewChanged event, Emitter<CalendarState> emit) {
    emit(_stateWithDerived(state.copyWith(viewMode: event.view)));
  }

  void _onDayViewSelected(
    CalendarDayViewSelected event,
    Emitter<CalendarState> emit,
  ) {
    final DateTime dayDate = DateTime(
      event.date.year,
      event.date.month,
      event.date.day,
    );
    emit(
      _stateWithDerived(
        state.copyWith(
          viewMode: CalendarView.day,
          selectedDate: dayDate,
          selectedDayIndex: dayDate.weekday - DateTime.monday,
        ),
      ),
    );
  }

  void _onDateSelected(
    CalendarDateSelected event,
    Emitter<CalendarState> emit,
  ) {
    emit(_stateWithDerived(state.copyWith(selectedDate: event.date)));
  }

  void _onErrorCleared(
    CalendarErrorCleared event,
    Emitter<CalendarState> emit,
  ) {
    emit(state.copyWith(error: null, syncError: null));
  }

  void _onSyncWarningRaised(
    CalendarSyncWarningRaised event,
    Emitter<CalendarState> emit,
  ) {
    emit(state.copyWith(syncWarning: event.warning));
  }

  void _onSyncWarningCleared(
    CalendarSyncWarningCleared event,
    Emitter<CalendarState> emit,
  ) {
    emit(state.copyWith(syncWarning: null));
  }

  void _onSyncTimestampRecorded(
    CalendarSyncTimestampRecorded event,
    Emitter<CalendarState> emit,
  ) {
    emit(state.copyWith(lastSyncTime: nextSyncTimestamp(), syncError: null));
  }

  Future<void> _handleError(
    Object error,
    String defaultMessage,
    Emitter<CalendarState> emit, {
    CalendarFailure fallback = CalendarFailure.unknown,
  }) async {
    final errorMessage = error is CalendarException
        ? error.message
        : '$defaultMessage: $error';
    logError(errorMessage, error);
    emit(
      state.copyWith(
        isLoading: false,
        error: CalendarFailure.from(error, fallback: fallback),
      ),
    );
  }

  CalendarState _stateWithDerived(CalendarState state) {
    final dueReminders = _getDueReminders(
      state.calendarWithReminderPreferences,
    );
    final nextTask = _getNextTask(state.model);
    return state.copyWith(
      dueReminders: dueReminders,
      nextTask: nextTask,
      acknowledgedCalendarAlertKeys: state
          .retainedCalendarAlertAcknowledgmentKeys(_now()),
      meetingOccurrences: _meetingOccurrencesForState(state),
    );
  }

  @protected
  CalendarState stateWithMeetings(List<MeetingDetails> meetings) {
    return _stateWithDerived(
      state.copyWith(meetings: List<MeetingDetails>.unmodifiable(meetings)),
    );
  }

  List<MeetingOccurrence> _meetingOccurrencesForState(CalendarState state) {
    final DateTime rangeStart;
    final DateTime rangeEnd;
    switch (state.viewMode) {
      case CalendarView.day:
        rangeStart = DateTime(
          state.selectedDate.year,
          state.selectedDate.month,
          state.selectedDate.day,
        );
        rangeEnd = rangeStart.add(const Duration(days: 1));
      case CalendarView.week:
        rangeStart = state.weekStart;
        rangeEnd = rangeStart.add(const Duration(days: 7));
      case CalendarView.month:
        final DateTime monthStart = DateTime(
          state.selectedDate.year,
          state.selectedDate.month,
        );
        rangeStart = monthStart.subtract(
          Duration(days: monthStart.weekday - DateTime.monday),
        );
        final DateTime monthEnd = DateTime(
          state.selectedDate.year,
          state.selectedDate.month + 1,
        ).subtract(const Duration(days: 1));
        rangeEnd = monthEnd.add(
          Duration(days: DateTime.sunday - monthEnd.weekday + 1),
        );
    }
    return state.meetings.occurrencesIntersecting(rangeStart, rangeEnd);
  }

  CalendarTask _taskWithNormalizedReminders(CalendarTask task) {
    final ReminderPreferences normalized = task.effectiveReminders;
    if (task.reminders == null &&
        normalized == ReminderPreferences.defaults()) {
      return task;
    }
    if (task.reminders == normalized) {
      return task;
    }
    return task.copyWith(reminders: normalized);
  }

  CalendarModel _modelWithNormalizedTaskReminders(CalendarModel model) {
    var changed = false;
    final Map<String, CalendarTask> normalizedTasks = <String, CalendarTask>{};
    for (final MapEntry<String, CalendarTask> entry in model.tasks.entries) {
      final CalendarTask normalized = _taskWithNormalizedReminders(entry.value);
      normalizedTasks[entry.key] = normalized;
      if (normalized != entry.value) {
        changed = true;
      }
    }
    if (!changed) {
      return model;
    }
    final CalendarModel normalizedModel = model.copyWith(
      tasks: normalizedTasks,
      checksum: '',
    );
    return normalizedModel.copyWith(
      checksum: normalizedModel.calculateChecksum(),
    );
  }

  @protected
  DateTime nextSyncTimestamp() {
    final DateTime now = _now();
    final DateTime? previous = state.lastSyncTime;
    if (previous == null || now.isAfter(previous)) {
      return now;
    }
    return previous.add(const Duration(microseconds: 1));
  }

  @protected
  CalendarModelOperation? emitModel(
    CalendarModel model,
    Emitter<CalendarState> emit, {
    bool recordHistory = true,
    CalendarModelOperation? operation,
    DateTime? selectedDate,
    CalendarFailure? error,
    bool clearError = false,
    bool? isLoading,
    DateTime? lastSyncTime,
    bool? isSelectionMode,
    Set<String>? selectedTaskIds,
    String? focusedCriticalPathId,
    bool focusedCriticalPathSpecified = false,
    bool? isTaskCreationSubmitting,
    CalendarTaskCreationError? taskCreationError,
    String? lastCreatedTaskId,
    CalendarFailure? importError,
    List<String>? lastImportedTaskIds,
    String? lastImportedModelChecksum,
    bool? isCriticalPathMutating,
    CalendarFailure? criticalPathMutationError,
    String? lastCreatedCriticalPathId,
    String? lastCriticalPathTaskAddedPathId,
    String? lastCriticalPathTaskAddedTaskId,
  }) {
    if (lastSyncTime == null && state.model != model) {
      model = model.withLocalModificationTimes(
        previous: state.model,
        now: _now(),
      );
      if (lastImportedModelChecksum != null) {
        lastImportedModelChecksum = model.checksum;
      }
    }
    final String? targetFocus = focusedCriticalPathSpecified
        ? focusedCriticalPathId
        : (focusedCriticalPathId ?? state.focusedCriticalPathId);
    final String? normalizedFocus = _normalizeFocusedPath(targetFocus, model);

    final Set<String> nextSelectionIds =
        selectedTaskIds ?? state.selectedTaskIds;
    final Set<String> filteredSelection = _filterSelectionForFocus(
      focusedPathId: normalizedFocus,
      model: model,
      selection: nextSelectionIds,
    );
    final bool resolvedSelectionMode =
        (isSelectionMode ?? state.isSelectionMode) &&
        filteredSelection.isNotEmpty;
    final reminderModel = state
        .copyWith(model: model)
        .calendarWithReminderPreferences;
    final Set<String> acknowledgedCalendarAlertKeys = reminderModel
        .retainedCalendarAlertAcknowledgmentKeys(
          _now(),
          state.acknowledgedCalendarAlertKeys,
        );

    if (recordHistory && lastSyncTime == null && state.model != model) {
      final committed = CalendarModelOperation(
        id: const Uuid().v4(),
        before: state.model,
        after: model,
      );
      if (!committed.isEmpty) {
        _undoStack.add(_historyEntry(committed));
        _redoStack.clear();
        if (_undoStack.length > _undoHistoryLimit) _undoStack.removeFirst();
        operation = committed;
      }
    }

    final nextState = state.copyWith(
      model: model,
      dueReminders: _getDueReminders(reminderModel),
      nextTask: _getNextTask(model),
      selectedDate: selectedDate ?? state.selectedDate,
      error: clearError ? null : error ?? state.error,
      isLoading: isLoading ?? state.isLoading,
      lastSyncTime: lastSyncTime ?? state.lastSyncTime,
      isSelectionMode: resolvedSelectionMode,
      selectedTaskIds: resolvedSelectionMode
          ? filteredSelection
          : const <String>{},
      acknowledgedCalendarAlertKeys: acknowledgedCalendarAlertKeys,
      canUndo: _canUndo(model),
      canRedo: _canRedo(model),
      taskOperation:
          operation != null &&
              (operation.addedTasks.isNotEmpty ||
                  operation.removedTasks.isNotEmpty)
          ? operation
          : null,
      undoableTaskOperationIds: {
        for (final entry in [..._undoStack, ..._redoStack])
          if (!entry.wasReversed &&
              (entry.operation.addedTasks.isNotEmpty ||
                  entry.operation.removedTasks.isNotEmpty) &&
              entry.operation.canRevert(model))
            entry.operation.id,
      },
      focusedCriticalPathId: normalizedFocus,
      isTaskCreationSubmitting:
          isTaskCreationSubmitting ?? state.isTaskCreationSubmitting,
      taskCreationError: taskCreationError ?? state.taskCreationError,
      lastCreatedTaskId: lastCreatedTaskId ?? state.lastCreatedTaskId,
      importError: importError ?? state.importError,
      lastImportedTaskIds: lastImportedTaskIds ?? state.lastImportedTaskIds,
      lastImportedModelChecksum:
          lastImportedModelChecksum ?? state.lastImportedModelChecksum,
      isCriticalPathMutating:
          isCriticalPathMutating ?? state.isCriticalPathMutating,
      criticalPathMutationError:
          criticalPathMutationError ?? state.criticalPathMutationError,
      lastCreatedCriticalPathId:
          lastCreatedCriticalPathId ?? state.lastCreatedCriticalPathId,
      lastCriticalPathTaskAddedPathId:
          lastCriticalPathTaskAddedPathId ??
          state.lastCriticalPathTaskAddedPathId,
      lastCriticalPathTaskAddedTaskId:
          lastCriticalPathTaskAddedTaskId ??
          state.lastCriticalPathTaskAddedTaskId,
    );
    emit(nextState);
    return operation;
  }

  void _emitTaskCreationError(
    Object error,
    String defaultMessage,
    Emitter<CalendarState> emit,
  ) {
    final String errorMessage = error is CalendarException
        ? error.message
        : '$defaultMessage: $error';
    logError(errorMessage, error);
    final failure = CalendarFailure.from(
      error,
      fallback: CalendarFailure.addFailed,
    );
    emit(
      state.copyWith(
        isLoading: false,
        error: failure,
        isTaskCreationSubmitting: false,
        taskCreationError: CalendarTaskCreationError.addFailed,
        taskCreationErrorRevision: state.taskCreationErrorRevision + 1,
        lastCreatedTaskId: null,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCriticalPathTaskAddedPathId: null,
        lastCriticalPathTaskAddedTaskId: null,
      ),
    );
  }

  void _emitTaskCreationValidationError(
    CalendarTaskCreationError error,
    Emitter<CalendarState> emit,
  ) {
    emit(
      state.copyWith(
        isLoading: false,
        error: null,
        isTaskCreationSubmitting: false,
        taskCreationError: error,
        taskCreationErrorRevision: state.taskCreationErrorRevision + 1,
        lastCreatedTaskId: null,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCriticalPathTaskAddedPathId: null,
        lastCriticalPathTaskAddedTaskId: null,
      ),
    );
  }

  CalendarTaskCreationError? _taskTextValidationError({
    required String? title,
    required String? description,
  }) {
    if (title != null && title.trim().isEmpty) {
      return CalendarTaskCreationError.titleEmpty;
    }
    if (title != null && isCalendarTaskTitleTooLong(title)) {
      return CalendarTaskCreationError.titleTooLong;
    }
    if (isCalendarTaskDescriptionTooLong(description)) {
      return CalendarTaskCreationError.descriptionTooLong;
    }
    return null;
  }

  void _emitTaskCreationFollowUpError(
    Object error,
    CalendarModel model, {
    required bool taskAccepted,
    required String createdTaskId,
    required String? lastAddedPathId,
    required String? lastAddedTaskId,
    required Emitter<CalendarState> emit,
  }) {
    final String errorMessage = error is CalendarException
        ? error.message
        : 'Failed to add task to critical path: $error';
    logError(errorMessage, error);
    final failure = CalendarFailure.from(
      error,
      fallback: CalendarFailure.addFailed,
    );
    if (taskAccepted) {
      emit(state.copyWith(error: failure, criticalPathMutationError: failure));
      return;
    }
    emitModel(
      model,
      emit,
      error: failure,
      isLoading: false,
      isTaskCreationSubmitting: false,
      taskCreationError: null,
      lastCreatedTaskId: createdTaskId,
      isCriticalPathMutating: false,
      criticalPathMutationError: failure,
      lastCriticalPathTaskAddedPathId: lastAddedPathId,
      lastCriticalPathTaskAddedTaskId: lastAddedTaskId,
    );
  }

  void _emitImportError(
    Object error,
    String defaultMessage,
    Emitter<CalendarState> emit,
  ) {
    final String errorMessage = error is CalendarException
        ? error.message
        : '$defaultMessage: $error';
    logError(errorMessage, error);
    final failure = CalendarFailure.from(
      error,
      fallback: CalendarFailure.unknown,
    );
    emit(
      state.copyWith(
        isLoading: false,
        error: failure,
        importError: failure,
        lastImportedTaskIds: const <String>[],
        lastImportedModelChecksum: null,
      ),
    );
  }

  void _emitCriticalPathMutationError(
    Object error,
    String defaultMessage,
    Emitter<CalendarState> emit, {
    CalendarFailure fallback = CalendarFailure.unknown,
  }) {
    final String errorMessage = error is CalendarException
        ? error.message
        : '$defaultMessage: $error';
    logError(errorMessage, error);
    final failure = CalendarFailure.from(error, fallback: fallback);
    emit(
      state.copyWith(
        error: failure,
        isCriticalPathMutating: false,
        criticalPathMutationError: failure,
        lastCreatedCriticalPathId: null,
        lastCriticalPathTaskAddedPathId: null,
        lastCriticalPathTaskAddedTaskId: null,
      ),
    );
  }

  String? _normalizeFocusedPath(String? candidate, CalendarModel model) {
    if (candidate == null) {
      return null;
    }
    final CalendarCriticalPath? path = model.criticalPaths[candidate];
    if (path == null || path.isArchived) {
      return null;
    }
    return candidate;
  }

  (CalendarModel, String?, String?, List<CalendarCriticalPath>)
  _applyQueuedCriticalPathAdds({
    required CalendarModel model,
    required CalendarTask task,
    required List<String> pathIds,
  }) {
    CalendarModel updatedModel = model;
    String? lastAddedPathId;
    String? lastAddedTaskId;
    final updatedPaths = <CalendarCriticalPath>[];
    for (final String pathId in pathIds) {
      final CalendarCriticalPath? path = updatedModel.criticalPaths[pathId];
      if (path == null || path.isArchived) {
        throw const CalendarValidationException(
          'criticalPath',
          'Critical path not found',
        );
      }
      if (path.taskIds.contains(task.baseId)) {
        continue;
      }
      final CalendarModel nextModel = updatedModel.addTaskToCriticalPath(
        pathId: path.id,
        taskId: task.baseId,
      );
      updatedPaths.add(nextModel.criticalPaths[path.id]!);
      updatedModel = nextModel;
      lastAddedPathId = path.id;
      lastAddedTaskId = task.baseId;
    }
    return (updatedModel, lastAddedPathId, lastAddedTaskId, updatedPaths);
  }

  Future<void> _syncCriticalPathUpdates(
    Iterable<CalendarCriticalPath> paths,
  ) async {
    for (final path in paths) {
      await onCriticalPathUpdated(path);
    }
  }

  Set<String> _filterSelectionForFocus({
    required String? focusedPathId,
    required CalendarModel model,
    required Set<String> selection,
  }) {
    if (selection.isEmpty) {
      return selection;
    }

    final CalendarCriticalPath? focus = focusedPathId == null
        ? null
        : model.criticalPaths[focusedPathId];

    final Set<String> normalizedSelection = selection.where((id) {
      final String baseId = baseTaskIdFrom(id);
      return model.tasks.containsKey(id) || model.tasks.containsKey(baseId);
    }).toSet();

    if (focus == null || focus.isArchived) {
      return normalizedSelection;
    }

    if (focus.taskIds.isEmpty) {
      return <String>{};
    }

    final Set<String> allowedBaseIds = focus.taskIds
        .map(baseTaskIdFrom)
        .toSet();
    return normalizedSelection
        .where((id) => allowedBaseIds.contains(baseTaskIdFrom(id)))
        .toSet();
  }

  List<CalendarTask> _getDueReminders(CalendarModel model) {
    final now = _now();

    return model.tasks.values
        .map(
          (task) => const CalendarIcsCodec().resolveRetainedTaskDates(
            task,
            model.collection,
          ),
        )
        .where((task) {
          if (task.isCompleted || task.deadline == null) {
            return false;
          }
          return task.deadline!.isBefore(now);
        })
        .toList()
      ..sort((a, b) => a.deadline!.compareTo(b.deadline!));
  }

  CalendarTask? _getNextTask(CalendarModel model) {
    final now = _now();
    final upcomingTasks =
        model.tasks.values
            .map(
              (task) => const CalendarIcsCodec().resolveRetainedTaskDates(
                task,
                model.collection,
              ),
            )
            .where(
              (task) =>
                  !task.isCompleted &&
                  task.scheduledTime != null &&
                  task.scheduledTime!.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.scheduledTime!.compareTo(b.scheduledTime!));
    return upcomingTasks.isEmpty ? null : upcomingTasks.first;
  }

  @override
  Future<void> close() async {
    _reminderRefreshTimer?.cancel();
    await super.close();
    await _reminderWrites.pending;
    _reminderRefreshTimer?.cancel();
    final source = _reminderSource;
    if (source != null) await _reminderController?.releaseSource(source);
  }

  @protected
  Future<void> onCriticalPathsChanged(CalendarModel model) async {}

  @protected
  Future<void> onAvailabilityChanged(CalendarModel model) async {}

  @protected
  Future<void> onCriticalPathAdded(CalendarCriticalPath path) async {}

  @protected
  Future<void> onCriticalPathUpdated(CalendarCriticalPath path) async {}

  @protected
  Future<void> onCriticalPathDeleted(CalendarCriticalPath path) async {}

  @protected
  Future<void> onModelImported(CalendarModel model) async {}

  Future<void> onTaskAdded(CalendarTask task) async {}
  Future<void> onTaskUpdated(CalendarTask task) async {}
  Future<void> onTaskDeleted(CalendarTask task) async {}
  Future<void> onTaskCompleted(CalendarTask task) async {}
  Future<void> onDayEventAdded(DayEvent event) async {}
  Future<void> onDayEventUpdated(DayEvent event) async {}
  Future<void> onDayEventDeleted(DayEvent event) async {}
  void logError(String message, Object error);
}
