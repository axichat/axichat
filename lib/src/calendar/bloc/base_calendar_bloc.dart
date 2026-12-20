// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:json_annotation/json_annotation.dart'
    show CheckedFromJsonException;
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:uuid/uuid.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart' show XmppAbortedException;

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
import 'package:axichat/src/calendar/storage/calendar_hydrated_storage.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_registry.dart';
import 'package:axichat/src/calendar/storage/chat_calendar_storage.dart';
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

final class _DraftPathRequested implements CalendarEvent {
  const _DraftPathRequested(this.name, this.result);
  final String name;
  final Completer<String?> result;
}

final class _CalendarTaskEditRequested implements CalendarEvent {
  const _CalendarTaskEditRequested(this.edit, this.result);

  final CalendarEvent edit;
  final Completer<CalendarFailure?> result;
}

final class _SelectionSaveRequested implements CalendarEvent {
  const _SelectionSaveRequested(
    this.owners,
    this.edit,
    this.reminders,
    this.result,
  );

  final Map<String, CalendarTask> owners;
  final CalendarSelectionEdited? edit;
  final CalendarSelectionRemindersChanged? reminders;
  final Completer<CalendarSelectionSaveResult> result;
}

final class _CalendarQueueBarrier implements CalendarEvent {
  final reached = Completer<void>();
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

abstract class BaseCalendarBloc extends Bloc<CalendarEvent, CalendarState> {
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
    DisplayTimeZone initialDisplayTimeZone = const DisplayTimeZone.device(),
  }) : _reminderController = reminderController,
       _reminderService = reminderService,
       _transferService = transferService,
       _reminderAccountAddress = reminderAccountAddress,
       _now = now ?? DateTime.now,
       _storagePrefix = storagePrefix,
       _storageId = storageId,
       _storage = storage,
       super(
         _restoreCalendar(
           storage,
           storagePrefix,
           storageId,
           initialDisplayTimeZone,
           now,
         ),
       ) {
    _restoreFailed = state.error == CalendarFailure.storage;
    _reminderSource = storageId.isEmpty
        ? reminderController?.registerSource(
            sourceId: _reminderSourceId,
            accountJid: reminderAccountAddress,
            kind: reminderSourceKind,
          )
        : null;
    on<CalendarStarted>(_onStarted);
    on<CalendarDataChanged>(_onDataChanged);
    on<_CalendarQueueBarrier>((event, emit) => event.reached.complete());
    on<CalendarReminderPermissionsRequested>(_onReminderPermissionsRequested);
    on<CalendarItemRemindersChanged>(_onItemRemindersChanged);
    on<_CalendarReminderRulesSubscriptionRequested>(
      _onReminderRulesSubscriptionRequested,
      transformer: restartable(),
    );
    if (reminderService != null) {
      add(const _CalendarReminderRulesSubscriptionRequested());
    }
    on<_CalendarReminderSourcesSubscriptionRequested>(
      _onReminderSourcesSubscriptionRequested,
      transformer: restartable(),
    );
    onCalendarMutation<CalendarTaskAdded>(_onTaskAdded);
    on<CalendarTaskUpdated>(_onTaskUpdated);
    onCalendarMutation<CalendarTaskEdit>((event, emit) async {
      final failure = await _saveEditorChanges(event, emit);
      if (failure != null) emit(state.copyWith(error: failure));
    });
    onCalendarMutation<_CalendarTaskEditRequested>(_onTaskEditRequested);
    onCalendarMutation<CalendarTaskInteractionAcknowledged>(
      _onTaskInteractionAcknowledged,
    );
    onCalendarMutation<CalendarAlertBadgesAcknowledged>(
      _onAlertBadgesAcknowledged,
    );
    onCalendarMutation<CalendarTaskDeleted>(_onTaskDeleted);
    onCalendarMutation<CalendarTaskCompleted>(_onTaskCompleted);
    onCalendarMutation<CalendarTaskDropped>(_onTaskDropped);
    onCalendarMutation<CalendarTaskResized>(_onTaskResized);
    onCalendarMutation<CalendarTaskOccurrenceUpdated>((event, emit) async {
      await _onTaskOccurrenceUpdated(event, emit);
    });
    onCalendarMutation<CalendarTaskPriorityChanged>(_onTaskPriorityChanged);
    onCalendarMutation<CalendarTaskSplit>(_onTaskSplit);
    onCalendarMutation<CalendarTaskRepeated>(_onTaskRepeated);
    on<CalendarDayEventAdded>(_onDayEventAdded);
    on<CalendarDayEventUpdated>(_onDayEventUpdated);
    on<CalendarDayEventDeleted>(_onDayEventDeleted);
    on<CalendarAvailabilityUpdated>(_onAvailabilityUpdated);
    on<CalendarAvailabilityOverlayUpdated>(_onAvailabilityOverlayUpdated);
    on<CalendarAvailabilityOverlayRemoved>(_onAvailabilityOverlayRemoved);
    onCalendarMutation<CalendarQuickTaskAdded>(_onQuickTaskAdded);
    on<CalendarViewChanged>(_onViewChanged);
    on<CalendarDayViewSelected>(_onDayViewSelected);
    on<CalendarDateSelected>(_onDateSelected);
    on<CalendarErrorCleared>(_onErrorCleared);
    on<CalendarSelectionModeEntered>(_onSelectionModeEntered);
    on<CalendarSelectionAllRequested>(_onSelectionAllRequested);
    on<CalendarSelectionToggled>(_onSelectionToggled);
    on<CalendarSelectionCleared>(_onSelectionCleared);
    _onSelectionEdit<CalendarSelectionPriorityChanged>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        priority: event.priority,
      ),
    );
    _onSelectionEdit<CalendarSelectionCompletedToggled>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        completed: event.completed,
      ),
    );
    on<CalendarSelectionDeleted>(_onSelectionDeleted);
    _onSelectionEdit<CalendarSelectionRecurrenceChanged>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        recurrence: event,
      ),
    );
    _onSelectionEdit<CalendarSelectionTitleChanged>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        title: event.title,
      ),
    );
    _onSelectionEdit<CalendarSelectionDescriptionChanged>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        description: event.description ?? '',
      ),
    );
    _onSelectionEdit<CalendarSelectionLocationChanged>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        location: event.location ?? '',
      ),
    );
    _onSelectionEdit<CalendarSelectionChecklistChanged>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        checklist: event.checklist,
      ),
    );
    _onSelectionEdit<CalendarSelectionTimeShifted>(
      (event) => CalendarSelectionEdited(
        taskIds: state.selectedTaskIds,
        startDelta: event.startDelta ?? Duration.zero,
        endDelta: event.endDelta ?? Duration.zero,
      ),
    );
    on<_SelectionSaveRequested>(_onSelectionSaveRequested);
    on<CalendarSelectionRemindersChanged>(_onSelectionRemindersChanged);
    on<CalendarSelectionIdsAdded>(_onSelectionIdsAdded);
    on<CalendarSelectionIdsRemoved>(_onSelectionIdsRemoved);
    onCalendarMutation<CalendarUndoRequested>(_onUndoRequested);
    onCalendarMutation<CalendarRedoRequested>(_onRedoRequested);
    onCalendarMutation<CalendarOperationUndoRequested>(
      _onOperationUndoRequested,
    );
    onCalendarMutation<CalendarTasksImported>(_onTasksImported);
    onCalendarMutation<CalendarModelImported>(_onModelImported);
    on<CalendarSyncWarningRaised>(_onSyncWarningRaised);
    on<CalendarSyncWarningCleared>(_onSyncWarningCleared);
    on<CalendarSyncTimestampRecorded>(_onSyncTimestampRecorded);
    onCalendarMutation<CalendarCriticalPathCreated>((event, emit) async {
      await _createCriticalPath(event, emit);
    });
    onCalendarMutation<_DraftPathRequested>((event, emit) async {
      final id = await _createCriticalPath(
        CalendarCriticalPathCreated(name: event.name),
        emit,
      );
      if (!event.result.isCompleted) event.result.complete(id);
    });
    onCalendarMutation<CalendarCriticalPathRenamed>(_onCriticalPathRenamed);
    onCalendarMutation<CalendarCriticalPathDeleted>(_onCriticalPathDeleted);
    onCalendarMutation<CalendarCriticalPathTaskAdded>(_onCriticalPathTaskAdded);
    onCalendarMutation<CalendarCriticalPathTaskRemoved>(
      _onCriticalPathTaskRemoved,
    );
    on<CalendarCriticalPathFocused>(_onCriticalPathFocused);
    on<CalendarCriticalPathUnfocused>(_onCriticalPathUnfocused);
    onCalendarMutation<CalendarCriticalPathReordered>(_onCriticalPathReordered);
    add(const _CalendarReminderSourcesSubscriptionRequested());
  }

  final CalendarReminderController? _reminderController;
  late final CalendarReminderSource? _reminderSource;
  final _chatCalendarModels = <String, CalendarModel>{};
  final ReminderService? _reminderService;
  final CalendarTransferService _transferService;

  Future<T> _request<T>(
    CalendarEvent Function(Completer<T>) event,
    T cancelled,
  ) async {
    if (_closing != null || isClosed) return cancelled;
    final result = Completer<T>();
    final observation = stream.listen(
      (_) {},
      onDone: () {
        if (!result.isCompleted) result.complete(cancelled);
      },
    );
    try {
      add(event(result));
      return await result.future;
    } finally {
      await observation.cancel();
    }
  }

  Future<String?> createDraftPath(String name) =>
      _request<String?>((result) => _DraftPathRequested(name, result), null);

  Future<CalendarTaskCreationResult> createTask(
    CalendarTask draft, {
    required List<String> queuedCriticalPathIds,
  }) => _request<CalendarTaskCreationResult>(
    (result) => CalendarEvent.taskAdded(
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
    const CalendarTaskCreationRejected(CalendarTaskCreationError.addFailed),
  );

  Future<CalendarFailure?> saveTaskEdit(CalendarEvent edit) async {
    if (edit is CalendarSelectionEdited) {
      return (await saveSelection(edit: edit)).taskFailure;
    }
    if (edit is! CalendarTaskEdit && edit is! CalendarTaskOccurrenceUpdated) {
      throw ArgumentError.value(edit, 'edit', 'Expected a task edit.');
    }
    return _request<CalendarFailure?>(
      (result) => _CalendarTaskEditRequested(edit, result),
      CalendarFailure.updateFailed,
    );
  }

  Future<CalendarSelectionSaveResult> saveSelection({
    CalendarSelectionEdited? edit,
    CalendarSelectionRemindersChanged? reminders,
  }) async {
    const invalid = CalendarSelectionSaveResult(
      taskFailure: CalendarFailure.taskNotFound,
    );
    final ids = state.selectedTaskIds;
    if (ids.isEmpty ||
        (edit == null && reminders == null) ||
        (edit != null && !setEquals(edit.taskIds, ids))) {
      return invalid;
    }
    final owners = <String, CalendarTask>{};
    for (final id in ids) {
      final target = state.model.resolveTaskTarget(id);
      if (target == null) return invalid;
      owners[id] = target.stored;
    }
    if (reminders != null &&
        (reminders.taskIds.isEmpty ||
            !owners.values
                .map((task) => task.id)
                .toSet()
                .containsAll(reminders.taskIds))) {
      return invalid;
    }
    return _request<CalendarSelectionSaveResult>(
      (result) => _SelectionSaveRequested(owners, edit, reminders, result),
      const CalendarSelectionSaveResult(
        taskFailure: CalendarFailure.updateFailed,
      ),
    );
  }

  Future<void> _onSelectionSaveRequested(
    _SelectionSaveRequested request,
    Emitter<CalendarState> emit,
  ) async {
    final edit = request.edit;
    final reminders = request.reminders;
    try {
      if (edit != null) {
        final failure = await _calendarWrites.run(
          () => _onSelectionEdited(
            edit,
            emit,
            editorSave: true,
            owners: request.owners,
          ),
        );
        if (failure != null) {
          request.result.complete(
            CalendarSelectionSaveResult(taskFailure: failure),
          );
          return;
        }
      }
      final failed = reminders == null
          ? const <String>{}
          : await _saveSelectionReminders(reminders, emit);
      request.result.complete(
        CalendarSelectionSaveResult(
          failedReminderIds: {
            for (final id in failed)
              if (state.model.tasks.containsKey(id)) id,
          },
          removedTasks: {
            for (final task in request.owners.values)
              if ((edit != null || reminders!.taskIds.contains(task.id)) &&
                  !state.model.tasks.containsKey(task.id))
                task.id: task.title,
          },
        ),
      );
    } finally {
      if (!request.result.isCompleted) {
        request.result.complete(
          const CalendarSelectionSaveResult(
            taskFailure: CalendarFailure.updateFailed,
          ),
        );
      }
    }
  }

  Future<void> _onTaskEditRequested(
    _CalendarTaskEditRequested event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final failure = switch (event.edit) {
        CalendarTaskEdit edit => await _saveEditorChanges(edit, emit),
        CalendarTaskOccurrenceUpdated edit => await _onTaskOccurrenceUpdated(
          edit,
          emit,
          editorSave: true,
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

  Future<CalendarFailure?> _saveEditorChanges(
    CalendarTaskEdit edit,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final model = state.model;
      final occurrenceId = edit.occurrenceId;
      final target = model.resolveTaskTarget(switch (occurrenceId) {
        null => edit.taskId,
        final id => id,
      });
      if (target == null ||
          target.stored.id != edit.taskId ||
          (occurrenceId != null &&
              target.instance.occurrenceSeriesId != edit.taskId)) {
        throw CalendarTaskNotFoundException(edit.taskId);
      }
      final stored = target.stored;
      final ending =
          edit.recurrence != null && edit.recurrence?.nonEmpty == null;
      final occurrence = occurrenceId != null && !ending;
      final checklist = edit.checklist == null
          ? null
          : _normalizedChecklist(edit.checklist!);
      var updated = ending ? stored.withoutRecurrence() : stored;
      var meta = stored.icsMeta;
      if (edit.categories != null || edit.url != null || edit.geo != null) {
        final base = meta ?? const CalendarIcsMeta();
        meta = base.copyWith(
          categories: edit.categories ?? base.categories,
          url: edit.url == null ? base.url : edit.url!.value,
          geo: edit.geo == null ? base.geo : edit.geo!.value,
        );
      }
      updated = updated.copyWith(
        title: edit.title?.trim() ?? stored.title,
        description: edit.description == null
            ? stored.description
            : _normalizeOptionalText(edit.description),
        location: edit.location == null
            ? stored.location
            : _normalizeOptionalText(edit.location),
        priority: edit.priority == null
            ? stored.priority
            : _normalizePriority(edit.priority),
        deadline: edit.deadline == null
            ? stored.deadline
            : edit.deadline!.value,
        recurrence: edit.recurrence == null
            ? stored.recurrence
            : edit.recurrence?.nonEmpty,
        isCompleted: occurrence
            ? stored.isCompleted
            : edit.completed ?? stored.isCompleted,
        checklist: checklist ?? stored.checklist,
        icsMeta: meta,
      );

      final scheduleChanged = edit.start != null || edit.end != null;
      if (scheduleChanged || occurrence) {
        final instance = model.resolveTaskSchedule(target.instance);
        final start = edit.start == null
            ? instance.scheduledTime
            : edit.start!.value;
        final end = edit.end == null
            ? instance.effectiveEndDate
            : edit.end!.value;
        if (scheduleChanged &&
            start != null &&
            end != null &&
            !end.isAfter(start)) {
          throw const CalendarValidationException(
            'schedule',
            'Invalid interval',
          );
        }
        final duration = start == null || end == null
            ? null
            : end.difference(start);
        if (occurrence) {
          final key = target.instance.occurrenceKey;
          if (key == null) throw CalendarTaskNotFoundException(edit.taskId);
          updated = updated.withOccurrenceEdit(
            key,
            scheduledTime: scheduleChanged ? start : null,
            endDate: scheduleChanged ? end : null,
            duration: scheduleChanged ? duration : null,
            range: edit.range,
            isCompleted: edit.completed,
            checklist: checklist,
          );
        } else {
          final anchor = ending && occurrenceId != null && edit.start == null
              ? model.resolveTaskSchedule(stored).scheduledTime
              : start;
          updated = updated.copyWith(
            scheduledTime: edit.start == null ? stored.scheduledTime : start,
            startHour: start == null ? null : stored.startHour,
            duration: duration,
            endDate: anchor == null || duration == null
                ? null
                : anchor.add(duration),
          );
        }
      }
      const codec = CalendarIcsCodec();
      if (edit.recurrenceTimeZone != null &&
          !stored.hasRecurrenceData &&
          updated.hasRecurrenceData) {
        final resolved = model.resolveTaskSchedule(stored);
        updated = codec
            .withNewTaskSchedule(
              updated.copyWith(
                scheduledTime: edit.start == null
                    ? resolved.scheduledTime
                    : edit.start!.value,
                endDate: scheduleChanged
                    ? updated.endDate
                    : resolved.effectiveEndDate,
              ),
              recurrenceTimeZone: edit.recurrenceTimeZone,
              collection: model.collection,
            )
            .copyWith(deadline: updated.deadline);
      }
      if ((!occurrence && scheduleChanged) || edit.deadline != null) {
        updated = codec.updateTaskSchedulingDates(
          previous: stored,
          updated: updated,
          collection: model.collection,
          preserveStoredDates: true,
        );
      }
      await _persistTaskEdits({stored.id: updated}, emit, editorSave: true);
      return null;
    } on CalendarException catch (error) {
      return CalendarFailure.from(error);
    } on FileSystemException catch (error) {
      logError('Failed to save task', error);
      return CalendarFailure.storage;
    }
  }

  CalendarModel _prepareTaskUpdate(CalendarTask task) {
    final model = state.model;
    if (!model.tasks.containsKey(task.id)) return model;
    return model.prepareTaskChanges({task.id: task});
  }

  Future<void> _persistTaskEdits(
    Map<String, CalendarTask> edits,
    Emitter<CalendarState> emit, {
    required bool editorSave,
    Set<String>? selectedTaskIds,
  }) async {
    if (edits.isEmpty) return;
    final now = _now();
    final updates = <String, CalendarTask>{};
    for (final entry in edits.entries) {
      final previous = state.model.tasks[entry.key];
      if (previous == null ||
          previous.id != entry.key ||
          entry.value.id != entry.key) {
        throw CalendarTaskNotFoundException(entry.key);
      }
      _validateTaskEdit(previous, entry.value);
      updates[entry.key] = entry.value.copyWith(modifiedAt: now);
    }
    final model = state.model.prepareTaskChanges(updates);
    final selection = selectedTaskIds?.map((id) {
      final target = state.model.resolveTaskTarget(id);
      if (target != null &&
          target.stored.id != id &&
          target.stored.recurrence != updates[target.stored.id]?.recurrence &&
          model.resolveTaskTarget(id) == null) {
        return target.stored.id;
      }
      return id;
    }).toSet();
    await emitModel(
      model,
      emit,
      isLoading: false,
      clearError: editorSave,
      selectedTaskIds: selection,
    );
    for (final task in updates.values) {
      await onTaskUpdated(task);
    }
  }

  final AsyncQueue _calendarWrites = AsyncQueue();

  @protected
  void onCalendarMutation<E extends CalendarEvent>(
    EventHandler<E, CalendarState> handler,
  ) {
    on<E>((event, emit) async {
      try {
        await _calendarWrites.run(() async {
          if (emit.isDone) return;
          await handler(event, emit);
        });
      } on CalendarStorageException catch (error) {
        await _handleError(error, 'Failed to save calendar', emit);
      }
    });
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
      sourceCollection: state.model.collection,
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
  final AsyncQueue _reminderWrites = AsyncQueue();
  static const int _undoHistoryLimit = 50;
  final ListQueue<_CalendarHistoryEntry> _undoStack =
      ListQueue<_CalendarHistoryEntry>();
  final List<_CalendarHistoryEntry> _redoStack = [];
  String get id => _storageId;
  String get storagePrefix => _storagePrefix;
  String get storageToken => '$_storagePrefix$_storageId';
  String get _reminderSourceId => '$_storagePrefix:$_storageId';

  final Storage _storageOwner = HydratedBloc.storage;
  late final bool _restoreFailed;

  static bool _isRegistered(Storage owner, String prefix, Storage storage) =>
      owner is CalendarStorageRegistry
      ? identical(owner.storageForPrefix(prefix), storage)
      : identical(owner, storage);

  @protected
  bool get ownsCalendarStorage =>
      !isClosed &&
      !_restoreFailed &&
      _isRegistered(_storageOwner, storagePrefix, _storage);

  void _requireStorage() {
    if (!ownsCalendarStorage) {
      throw const CalendarStorageException('Calendar storage is unavailable.');
    }
  }

  static CalendarState _restoreCalendar(
    Storage storage,
    String prefix,
    String id,
    DisplayTimeZone zone,
    DateTime Function()? clock,
  ) {
    final initial = CalendarState.initial(displayTimeZone: zone);
    CalendarState unavailable() =>
        initial.copyWith(error: CalendarFailure.storage);
    if (!_isRegistered(HydratedBloc.storage, prefix, storage)) {
      return unavailable();
    }
    final CalendarState? restored;
    try {
      final raw = storage.read('$prefix$id');
      if (raw == null) return initial;
      restored = raw is Map ? CalendarStateStorageCodec.decode(raw) : null;
    } on CalendarStorageException {
      return unavailable();
    } on CheckedFromJsonException {
      return unavailable();
    } on FormatException {
      return unavailable();
    } on FileSystemException {
      return unavailable();
    }
    if (restored == null) return unavailable();
    final now = (clock ?? DateTime.now)();
    return restored.copyWith(
      displayTimeZone: zone,
      dueReminders: _getDueReminders(
        restored.calendarWithReminderPreferences,
        now,
      ),
      nextTask: _getNextTask(restored.model, now),
      acknowledgedCalendarAlertKeys: restored
          .retainedCalendarAlertAcknowledgmentKeys(now),
    );
  }

  Map<String, dynamic>? toJson(CalendarState state) =>
      CalendarStateStorageCodec.encode(state);

  Future<void> _writeCalendar(CalendarState next) async {
    _requireStorage();
    final snapshot = toJson(next);
    if (snapshot == null) {
      throw const CalendarStorageException('Unable to encode calendar.');
    }
    try {
      await _storage.write(storageToken, snapshot);
    } on FileSystemException {
      throw const CalendarStorageException('Calendar write failed.');
    }
    _requireStorage();
  }

  @protected
  void onCalendarCommitted(CalendarModel model) {}

  void acknowledgeTaskInteraction(String taskId) {
    add(CalendarEvent.taskInteractionAcknowledged(taskId: taskId));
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
    final target = state.model.resolveTaskTarget(normalized.id);
    if (target == null) return;
    final storedTask = target.stored;
    if (normalized.id == storedTask.id) {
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

    add(
      CalendarEvent.taskOccurrenceUpdated(
        taskId: storedTask.id,
        occurrenceId: normalized.id,
        scheduledTime: scheduled,
        duration: normalized.duration,
        endDate: normalized.effectiveEndDate,
      ),
    );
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

  Future<void> _reverseHistoryEntry(
    _CalendarHistoryEntry entry,
    _CalendarHistoryAction action,
    Emitter<CalendarState> emit,
  ) async {
    final operation = entry.operation;
    final restored = operation.revert(state.model, now: _now());
    if (restored == null) return;
    final reversal = CalendarModelOperation(
      id: const Uuid().v4(),
      before: state.model,
      after: restored,
    );
    final inverse = _historyEntry(reversal);
    final restoreSelection =
        action == _CalendarHistoryAction.undo ||
        action == _CalendarHistoryAction.redo;
    await emitModel(
      restored,
      emit,
      recordHistory: false,
      operation: reversal,
      onCommitted: (_) {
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
      },
      isSelectionMode: restoreSelection ? entry.isSelectionMode : null,
      selectedTaskIds: restoreSelection ? entry.selectedTaskIds : null,
      focusedCriticalPathId: restoreSelection
          ? entry.focusedCriticalPathId
          : null,
      focusedCriticalPathSpecified: restoreSelection,
    );
  }

  Future<_CalendarHistoryEntry?> _commitReversible(
    CalendarModel Function(CalendarModel) update,
    Emitter<CalendarState> emit,
  ) => _calendarWrites.run(() async {
    final operation = await emitModel(
      update(state.model),
      emit,
      isLoading: false,
    );
    if (operation == null) return null;
    return _historyEntryFor(operation.id);
  });

  Future<void> _rollbackOperation(
    _CalendarHistoryEntry? entry,
    Emitter<CalendarState> emit,
  ) async {
    if (entry == null) return;
    await _calendarWrites.run(() async {
      if (!entry.wasReversed) {
        await _reverseHistoryEntry(
          entry,
          _CalendarHistoryAction.rollback,
          emit,
        );
      }
    });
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
    await emitModel(state.model, emit, selectedDate: state.selectedDate);
  }

  Future<void> _onDataChanged(
    CalendarDataChanged event,
    Emitter<CalendarState> emit,
  ) async {
    await emitModel(state.model, emit, selectedDate: state.selectedDate);
    await _synchronizeReminders();
  }

  Future<void> _onReminderPermissionsRequested(
    CalendarReminderPermissionsRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (await _reminderController?.requestReminderPermissions() == true) {
      await _reminderController?.reconcile();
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
            _now(),
          ),
        );
      },
    );
  }

  Future<void> _onItemRemindersChanged(
    CalendarItemRemindersChanged event,
    Emitter<CalendarState> emit,
  ) => _saveReminderEdits({event.actionKey}, () => [event], emit);

  Future<Set<String>> _saveReminderEdits(
    Set<String> actionKeys,
    List<CalendarItemRemindersChanged> Function() prepareEdits,
    Emitter<CalendarState> emit,
  ) async {
    if (actionKeys.isEmpty) return const {};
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
      return await _reminderWrites.run(() async {
        emit(
          state.copyWith(
            failedReminderEdits: {...state.failedReminderEdits}
              ..removeWhere((key, _) => actionKeys.contains(key)),
          ),
        );
        final failed = <String>{};
        for (final edit in prepareEdits()) {
          await _saveItemReminder(edit, emit);
          if (state.failedReminderEdits.containsKey(edit.actionKey)) {
            failed.add(edit.itemId);
          }
        }
        return failed;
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
        if (task == null || task.id != event.itemId) {
          throw CalendarTaskNotFoundException(event.itemId);
        }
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
      _requireStorage();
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
        await _calendarWrites.run(() async {
          if (emit.isDone) return;
          _validateReminderEdit(event);
          switch (event.kind) {
            case ReminderKind.task:
              final task = state.model.tasks[event.itemId];
              if (task == null || task.id != event.itemId) {
                throw CalendarTaskNotFoundException(event.itemId);
              }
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
              await emitModel(_prepareTaskUpdate(updated), emit);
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
              await emitModel(state.model.updateDayEvent(updated), emit);
              await onDayEventUpdated(updated);
            case ReminderKind.meeting:
              throw StateError(
                'Meeting reminders are not private calendar items.',
              );
          }
        });
      }
    } on XmppAbortedException {
      _emitReminderFailure(event, emit);
    } on CalendarStorageException {
      _emitReminderFailure(event, emit);
    } on CalendarTaskNotFoundException {
      _emitReminderFailure(event, emit);
    } on FormatException {
      _emitReminderFailure(event, emit);
    } on FileSystemException {
      _emitReminderFailure(event, emit);
    }
  }

  Future<void> _synchronizeReminders() async {
    final source = _reminderSource;
    if (source == null ||
        !ownsCalendarStorage ||
        (_reminderService != null && state.reminderAccountAddress == null)) {
      return;
    }
    await _reminderController?.syncSource(
      source: source,
      calendar: state.calendarWithReminderPreferences,
      chatCalendars: {
        for (final entry in _chatCalendarModels.entries)
          entry.key: state
              .copyWith(model: entry.value)
              .calendarWithReminderPreferences,
      },
      meetings: state.meetingSnapshot,
    );
  }

  Future<void> _onReminderSourcesSubscriptionRequested(
    _CalendarReminderSourcesSubscriptionRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final source = _reminderSource;
    if (source == null) return;
    final storage = _storage;
    Future<void>? chatUpdates;
    if (source.kind == CalendarReminderSourceKind.authenticated &&
        storage is CalendarHydratedStorage &&
        ownsCalendarStorage) {
      final prefix = '$_storagePrefix$chatCalendarStorageIdPrefix';
      void readCalendar(String key) {
        if (!ownsCalendarStorage) return;
        final id = key.substring(_storagePrefix.length);
        final saved = _restoreCalendar(
          storage,
          _storagePrefix,
          id,
          state.displayTimeZone,
          _now,
        );
        if (saved.error != CalendarFailure.storage) {
          _chatCalendarModels[id] = saved.model;
        }
      }

      for (final key in storage.keysWithPrefix(prefix)) {
        readCalendar(key);
      }
      chatUpdates = emit.onEach(
        storage.watchKeysWithPrefix(prefix).asyncMap((key) {
          readCalendar(key);
          return _synchronizeReminders();
        }),
        onData: (_) {},
      );
    }
    final issues = emit.onEach<ReminderAlertIssue?>(
      source.issues,
      onData: (issue) {
        if (issue != state.reminderAlertIssue) {
          emit(state.copyWith(reminderAlertIssue: issue));
        }
      },
    );
    final updates = emit.onEach(
      stream
          .map(
            (state) => (
              model: state.model,
              account: state.reminderAccountAddress,
              rules: state.reminderRules,
              meetings: state.meetingSnapshot,
            ),
          )
          .distinct()
          .asyncMap((_) => _synchronizeReminders()),
      onData: (_) {},
    );
    await _synchronizeReminders();
    await Future.wait([updates, issues, ?chatUpdates]);
  }

  Future<void> _onTaskAdded(
    CalendarTaskAdded event,
    Emitter<CalendarState> emit,
  ) async {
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
      final RecurrenceRule? recurrence = event.recurrence?.nonEmpty;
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

      final draft = CalendarTask.create(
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

      final task =
          draft.hasRecurrenceData ||
              draft.hasFloatingSchedule ||
              draft.hasFloatingDeadline
          ? draft
          : const CalendarIcsCodec().withNewTaskSchedule(draft);

      await _commitNewTask(
        task,
        emit,
        paths: event.queuedCriticalPathIds,
        reminders: event.reminders == null ? null : parsedReminders,
        result: event.result,
      );
    } on CalendarException catch (error) {
      _emitTaskCreationError(error, 'Failed to add task', emit);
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

  void _validateTaskEdit(CalendarTask existingTask, CalendarTask edited) {
    final textError = _taskTextValidationError(
      title: edited.title == existingTask.title ? null : edited.title,
      description: edited.description == existingTask.description
          ? null
          : edited.description,
    );
    if (textError != null) {
      throw CalendarValidationException(
        'task',
        textError.name,
        failure: textError.failure,
      );
    }
    for (final entry in edited.occurrenceOverrides.entries) {
      final previous = existingTask.occurrenceOverrides[entry.key];
      final overrideError = _taskTextValidationError(
        title: entry.value.title == previous?.title ? null : entry.value.title,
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
    if (edited.icsMeta?.geo != existingTask.icsMeta?.geo &&
        edited.icsMeta?.geo?.hasValidCoordinates == false) {
      throw const CalendarValidationException(
        'coordinates',
        'Invalid coordinates',
      );
    }
    if (edited.recurrence != existingTask.recurrence &&
        edited.recurrence?.hasValidNumericValues(
              previous: existingTask.recurrence,
            ) ==
            false) {
      throw const CalendarValidationException(
        'recurrence',
        'Invalid numeric value',
      );
    }
  }

  Future<void> _onTaskUpdated(
    CalendarTaskUpdated event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final existingTask = state.model.tasks[event.task.id];
      if (existingTask == null || existingTask.id != event.task.id) {
        throw CalendarTaskNotFoundException(event.task.id);
      }
      emit(state.copyWith(isLoading: true, error: null));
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
      final RecurrenceRule? recurrence =
          event.task.recurrence == existingTask.recurrence
          ? existingTask.recurrence
          : event.task.recurrence?.nonEmpty;
      final TaskPriority? priority = _normalizePriority(event.task.priority);
      final DateTime? computedEndDate =
          event.task.endDate ??
          (scheduledTime != null && duration != null
              ? scheduledTime.add(duration)
              : null);

      final updatedTask = event.task.copyWith(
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
      await _calendarWrites.run(() async {
        if (emit.isDone) return;
        if (state.model.tasks[event.task.id] != existingTask) {
          throw const CalendarValidationException(
            'task',
            'The task changed before replacement.',
            failure: CalendarFailure.updateFailed,
          );
        }
        await _persistTaskEdits(
          {
            existingTask.id: const CalendarIcsCodec().updateTaskSchedulingDates(
              previous: existingTask,
              updated: updatedTask,
              collection: state.model.collection,
              preserveStoredDates: true,
            ),
          },
          emit,
          editorSave: false,
        );
      });
    } on CalendarException catch (error) {
      final failure = CalendarFailure.from(error);
      logError('Failed to update task', error);
      if (!emit.isDone) {
        emit(state.copyWith(isLoading: false, error: failure));
      }
    } on FileSystemException catch (error) {
      logError('Failed to update task', error);
      if (!emit.isDone) {
        emit(state.copyWith(isLoading: false, error: CalendarFailure.storage));
      }
    }
  }

  Future<void> _onTaskInteractionAcknowledged(
    CalendarTaskInteractionAcknowledged event,
    Emitter<CalendarState> emit,
  ) async {
    final task = state.model.resolveTaskTarget(event.taskId)?.stored;
    if (task == null || task.isRead) {
      return;
    }
    await emitModel(
      state.model.copyWith(
        tasks: {...state.model.tasks, task.id: task.copyWith(isRead: true)},
      ),
      emit,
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
    await _writeCalendar(
      state.copyWith(acknowledgedCalendarAlertKeys: nextKeys),
    );
    emit(state.copyWith(acknowledgedCalendarAlertKeys: nextKeys));
  }

  Future<void> _onTaskDeleted(
    CalendarTaskDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    try {
      final DateTime now = _now();
      final target = state.model.resolveTaskTarget(event.taskId);
      if (target == null) throw CalendarTaskNotFoundException(event.taskId);
      final taskToDelete = target.stored;
      final targetTaskId = taskToDelete.id;
      if (target.instance.id != targetTaskId) {
        final occurrenceKey = target.instance.occurrenceKey!;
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
        final updatedModel = _prepareTaskUpdate(updatedTask);
        await emitModel(updatedModel, emit, isLoading: false);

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

      await emitModel(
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
      final target = state.model.resolveTaskTarget(event.taskId);
      if (target == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }
      final existingTask = target.stored;
      if (existingTask.id != event.taskId) {
        await _onTaskOccurrenceUpdated(
          CalendarTaskOccurrenceUpdated(
            taskId: existingTask.id,
            occurrenceId: event.taskId,
            isCompleted: event.completed,
          ),
          emit,
        );
        return;
      }

      emit(state.copyWith(isLoading: true, error: null));

      final DateTime now = _now();
      final updatedTask = existingTask.copyWith(
        isCompleted: event.completed,
        modifiedAt: now,
      );
      final updatedModel = _prepareTaskUpdate(updatedTask);
      await emitModel(updatedModel, emit, isLoading: false);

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
        final scheduledTask = _withUpdatedSchedulingDates(
          task,
          task.copyWith(
            scheduledTime: newStart,
            duration: ensuredDuration,
            endDate: newEndDate,
            modifiedAt: now,
          ),
        );

        final CalendarModel updatedModel = _prepareTaskUpdate(scheduledTask);
        await emitModel(updatedModel, emit);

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
      final updatedModel = _prepareTaskUpdate(updatedTask);
      await emitModel(updatedModel, emit);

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
      final updatedModel = _prepareTaskUpdate(updatedTask);
      await emitModel(updatedModel, emit);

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

  CalendarTask _resolveTaskTimes(CalendarTask task) =>
      state.model.resolveTaskSchedule(task);

  Future<CalendarFailure?> _onTaskOccurrenceUpdated(
    CalendarTaskOccurrenceUpdated event,
    Emitter<CalendarState> emit, {
    bool editorSave = false,
  }) async {
    try {
      final task = state.model.tasks[event.taskId];
      if (task == null || task.id != event.taskId) {
        throw CalendarTaskNotFoundException(event.taskId);
      }
      final occurrenceKey = occurrenceKeyFrom(
        event.occurrenceId,
        seriesId: task.id,
      );
      if (occurrenceKey == null ||
          state.model.tasks.containsKey(event.occurrenceId)) {
        throw const CalendarValidationException(
          'occurrenceId',
          'Invalid occurrence identifier',
        );
      }

      final existing = task.occurrenceOverrides[occurrenceKey];
      if (existing == null &&
          state.model.resolveTaskTarget(event.occurrenceId)?.stored.id !=
              task.id) {
        throw CalendarTaskNotFoundException(event.occurrenceId);
      }
      final updated = task.withOccurrenceEdit(
        occurrenceKey,
        scheduledTime: event.scheduledTime,
        duration: event.duration,
        endDate: event.endDate,
        isCancelled: event.isCancelled,
        isCompleted: event.isCompleted,
        checklist: event.checklist,
        range: event.range,
      );
      await _persistTaskEdits({task.id: updated}, emit, editorSave: editorSave);
      return null;
    } on CalendarException catch (error) {
      final failure = CalendarFailure.from(error);
      logError('Failed to update occurrence', error);
      if (!editorSave && !emit.isDone) emit(state.copyWith(error: failure));
      return failure;
    } on FileSystemException catch (error) {
      logError('Failed to update occurrence', error);
      if (!editorSave && !emit.isDone) {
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
      final task = state.model.resolveTaskTarget(event.taskId)?.stored;
      if (task == null) {
        throw CalendarTaskNotFoundException(event.taskId);
      }

      final updatedTask = task.copyWith(
        priority: event.priority == TaskPriority.none ? null : event.priority,
        modifiedAt: _now(),
      );
      final updatedModel = _prepareTaskUpdate(updatedTask);
      await emitModel(updatedModel, emit);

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
      final targetId = event.target.id;
      final target = state.model.resolveTaskTarget(targetId);
      if (target == null) throw CalendarTaskNotFoundException(targetId);
      final effectiveTarget = _resolveTaskTimes(target.instance);
      final baseTask = target.stored;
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

      final now = _now();
      final leftDuration = splitTime.difference(start);
      final CalendarTask left;
      if (targetId == baseTask.id) {
        left = _withUpdatedSchedulingDates(
          baseTask,
          baseTask.copyWith(
            scheduledTime: start,
            duration: leftDuration,
            endDate: splitTime,
            modifiedAt: now,
          ),
        );
      } else {
        final key = target.instance.occurrenceKey!;
        final previous =
            baseTask.occurrenceOverrides[key] ?? const TaskOccurrenceOverride();
        left = baseTask.copyWith(
          occurrenceOverrides: {
            ...baseTask.occurrenceOverrides,
            key: previous.copyWith(
              scheduledTime: start,
              duration: leftDuration,
              endDate: splitTime,
            ),
          },
          modifiedAt: now,
        );
      }

      final source = target.instance;
      final right = _withUpdatedSchedulingDates(
        source,
        source.copyWith(
          id: '${baseTask.id}::${const Uuid().v4()}',
          occurrenceSeriesId: null,
          scheduledTime: splitTime,
          duration: end.difference(splitTime),
          endDate: end,
          deadline: effectiveTarget.deadline,
          recurrence: null,
          occurrenceOverrides: const {},
          icsMeta: source.icsMeta?.copyWith(uid: const Uuid().v4()),
          createdAt: now,
          modifiedAt: now,
        ),
      );
      final model = state.model.prepareTaskChanges({
        left.id: left,
        right.id: right,
      });
      await emitModel(model, emit, selectedTaskIds: state.selectedTaskIds);
      await onTaskUpdated(left);
      await onTaskAdded(right);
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
      final source = state.model.resolveTaskSchedule(template);

      final now = _now();
      final String newId = const Uuid().v4();
      final DateTime newStart = event.scheduledTime;

      Duration appliedDuration =
          source.effectiveDuration ??
          baseTask?.effectiveDuration ??
          _taskDuration(source);

      if (appliedDuration.inMinutes <= 0) {
        appliedDuration = const Duration(hours: 1);
      }
      final DateTime newEndDate = newStart.add(appliedDuration);

      final CalendarTask newTask = _withUpdatedSchedulingDates(
        template,
        source.copyWith(
          id: newId,
          occurrenceSeriesId: null,
          scheduledTime: newStart,
          duration: appliedDuration,
          endDate: newEndDate,
          occurrenceOverrides: const {},
          createdAt: now,
          modifiedAt: now,
        ),
      );

      final updatedModel = state.model.prepareTaskChanges({
        newTask.id: newTask,
      });
      final selectedIds = state.selectedTaskIds.contains(template.id)
          ? <String>{...state.selectedTaskIds, newTask.id}
          : state.selectedTaskIds;

      await emitModel(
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

      historyEntry = await _commitReversible(
        (model) => model.addDayEvent(dayEvent),
        emit,
      );
      await onDayEventAdded(dayEvent);
      if (_reminderService != null && event.reminders != null) {
        super.add(
          CalendarItemRemindersChanged(
            kind: ReminderKind.dayEvent,
            itemId: dayEvent.id,
            preferences: dayEvent.effectiveReminders,
          ),
        );
      }
    } catch (error) {
      await _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to add day event', emit);
    }
  }

  Future<void> _onDayEventUpdated(
    CalendarDayEventUpdated event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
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
      late final DayEvent normalized;
      historyEntry = await _commitReversible((model) {
        final existing = model.dayEvents[event.event.id];
        if (existing == null) {
          throw CalendarDayEventNotFoundException(event.event.id);
        }
        normalized = event.event.normalizedCopy(
          modifiedAt: now,
          reminders: existing.reminders,
          icsMeta: (event.event.icsMeta ?? existing.icsMeta)?.copyWith(
            alarms: existing.icsMeta?.alarms ?? const [],
          ),
        );
        return model.updateDayEvent(normalized);
      }, emit);
      await onDayEventUpdated(normalized);
    } catch (error) {
      await _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to update day event', emit);
    }
  }

  Future<void> _onDayEventDeleted(
    CalendarDayEventDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    _CalendarHistoryEntry? historyEntry;
    try {
      late final DayEvent deleted;
      historyEntry = await _commitReversible((model) {
        final existing = model.dayEvents[event.eventId];
        if (existing == null) {
          throw CalendarDayEventNotFoundException(event.eventId);
        }
        deleted = existing.copyWith(modifiedAt: _now());
        return model.deleteDayEvent(event.eventId);
      }, emit);
      await onDayEventDeleted(deleted);
    } catch (error) {
      await _rollbackOperation(historyEntry, emit);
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
      late final CalendarModel updatedModel;
      historyEntry = await _commitReversible(
        (model) => updatedModel = model.upsertAvailability(availability),
        emit,
      );
      await onAvailabilityChanged(updatedModel);
    } catch (error) {
      await _rollbackOperation(historyEntry, emit);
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
      late final CalendarModel updatedModel;
      historyEntry = await _commitReversible(
        (model) => updatedModel = model.upsertAvailabilityOverlay(
          overlayId: overlayId,
          overlay: event.overlay,
        ),
        emit,
      );
      await onAvailabilityChanged(updatedModel);
    } catch (error) {
      await _rollbackOperation(historyEntry, emit);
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
      late final CalendarModel updatedModel;
      historyEntry = await _commitReversible(
        (model) => updatedModel = model.removeAvailabilityOverlay(overlayId),
        emit,
      );
      await onAvailabilityChanged(updatedModel);
    } catch (error) {
      await _rollbackOperation(historyEntry, emit);
      await _handleError(error, 'Failed to remove overlay', emit);
    }
  }

  Future<void> _onQuickTaskAdded(
    CalendarQuickTaskAdded event,
    Emitter<CalendarState> emit,
  ) async {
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

      await _commitNewTask(
        task,
        emit,
        paths: event.queuedCriticalPathIds,
        reminders: event.reminders == null ? null : resolvedReminders,
      );
    } on CalendarException catch (error) {
      _emitTaskCreationError(error, 'Failed to add quick task', emit);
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

  void _onSelectionEdit<E extends CalendarEvent>(
    CalendarSelectionEdited Function(E) prepare,
  ) {
    on<E>((event, emit) async {
      final edit = prepare(event);
      await _calendarWrites.run(() => _onSelectionEdited(edit, emit));
    });
  }

  Future<CalendarFailure?> _onSelectionEdited(
    CalendarSelectionEdited edit,
    Emitter<CalendarState> emit, {
    bool editorSave = false,
    Map<String, CalendarTask>? owners,
  }) async {
    try {
      if (edit.taskIds.isEmpty ||
          (owners == null && !setEquals(edit.taskIds, state.selectedTaskIds))) {
        throw const CalendarValidationException(
          'selection',
          'Selection changed',
        );
      }
      final model = state.model;
      final groups = <String, List<CalendarTask>>{};
      for (final id in edit.taskIds) {
        final owner = owners?[id];
        if (owner != null && !model.tasks.containsKey(owner.id)) continue;
        final target = model.resolveTaskTarget(id);
        if (target == null ||
            (owners != null && owner?.id != target.stored.id)) {
          throw CalendarTaskNotFoundException(id);
        }
        groups.putIfAbsent(target.stored.id, () => []).add(target.instance);
      }

      final updates = <String, CalendarTask>{};
      final selection = <String>{};
      for (final group in groups.entries) {
        final task = model.tasks[group.key]!;
        final recurrence = edit.recurrence;
        final rules = recurrence?.rulesByTaskId;
        final changeRule =
            recurrence != null && (rules == null || rules.containsKey(task.id));
        final rule = changeRule
            ? (rules == null ? recurrence.recurrence : rules[task.id])?.nonEmpty
            : task.recurrence;
        final ending = changeRule && rule == null;
        var updated = ending ? task.withoutRecurrence() : task;
        if (ending || edit.taskIds.contains(task.id)) {
          updated = _editStoredTask(updated, edit);
        }
        if (ending) {
          selection.add(task.id);
        } else {
          Map<String, TaskOccurrenceOverride>? overrides;
          for (final instance in group.value) {
            selection.add(instance.id);
            if (instance.id == task.id) continue;
            final key = instance.occurrenceKey;
            if (key == null) throw CalendarTaskNotFoundException(instance.id);
            final previous =
                task.occurrenceOverrides[key] ?? const TaskOccurrenceOverride();
            final next = _editSelectedOccurrence(
              updated,
              instance,
              previous,
              edit,
            );
            if (next == previous) continue;
            overrides ??= Map.of(task.occurrenceOverrides);
            if (next.isEmpty) {
              overrides.remove(key);
            } else {
              overrides[key] = next;
            }
          }
          if (overrides != null) {
            updated = updated.copyWith(occurrenceOverrides: overrides);
          }
        }
        if (changeRule && rule != null && rule != task.recurrence) {
          updated = updated.copyWith(recurrence: rule);
          const codec = CalendarIcsCodec();
          if (!task.hasRecurrenceData &&
              !task.hasFloatingSchedule &&
              updated.scheduledTime != null &&
              recurrence.timeZone != null &&
              codec.schedulingTaskStart(task, model.collection)?.tzid == null) {
            updated = codec
                .withNewTaskSchedule(
                  updated,
                  recurrenceTimeZone: recurrence.timeZone,
                  collection: model.collection,
                )
                .copyWith(deadline: task.deadline);
          }
        }
        if (updated != task) updates[task.id] = updated;
      }
      await _persistTaskEdits(
        updates,
        emit,
        editorSave: editorSave,
        selectedTaskIds: setEquals(edit.taskIds, state.selectedTaskIds)
            ? selection
            : null,
      );
      return null;
    } on CalendarException catch (error) {
      final failure = CalendarFailure.from(error);
      if (!editorSave) emit(state.copyWith(error: failure));
      return failure;
    } on FileSystemException catch (error) {
      logError('Failed to save task selection', error);
      if (!editorSave) emit(state.copyWith(error: CalendarFailure.storage));
      return CalendarFailure.storage;
    }
  }

  CalendarTask _editStoredTask(
    CalendarTask task,
    CalendarSelectionEdited edit,
  ) {
    var updated = task.copyWith(
      title: edit.title?.trim() ?? task.title,
      description: edit.description == null
          ? task.description
          : _normalizeOptionalText(edit.description),
      location: edit.location == null
          ? task.location
          : _normalizeOptionalText(edit.location),
      checklist: edit.checklist == null
          ? task.checklist
          : _normalizedChecklist(edit.checklist!),
      priority: edit.priority == null
          ? task.priority
          : _normalizePriority(edit.priority),
      isCompleted: edit.completed ?? task.isCompleted,
    );
    if (edit.startDelta != Duration.zero || edit.endDelta != Duration.zero) {
      final shifted = _shiftTaskTiming(
        _resolveTaskTimes(updated),
        edit.startDelta,
        edit.endDelta,
      );
      if (shifted != null) updated = _withUpdatedSchedulingDates(task, shifted);
    }
    return updated;
  }

  TaskOccurrenceOverride _editSelectedOccurrence(
    CalendarTask task,
    CalendarTask instance,
    TaskOccurrenceOverride previous,
    CalendarSelectionEdited edit,
  ) {
    var next = previous;
    if (edit.title case final title?) {
      next = next.copyWith(
        title: title.trim() == task.title ? null : title.trim(),
      );
    }
    if (edit.description case final description?) {
      next = next.copyWith(
        description: description.trim() == (task.description ?? '')
            ? null
            : description.trim(),
      );
    }
    if (edit.location case final location?) {
      next = next.copyWith(
        location: location.trim() == (task.location ?? '')
            ? null
            : location.trim(),
      );
    }
    if (edit.checklist case final checklist?) {
      next = next.copyWith(
        checklist: _checklistsEqual(checklist, task.checklist)
            ? null
            : _normalizedChecklist(checklist),
      );
    }
    if (edit.priority case final priority?) {
      next = next.copyWith(
        priority: priority == task.effectivePriority
            ? null
            : _normalizePriority(priority),
      );
    }
    if (edit.completed case final completed?) {
      next = next.copyWith(
        isCompleted: completed == task.isCompleted ? null : completed,
      );
    }
    if (edit.startDelta != Duration.zero || edit.endDelta != Duration.zero) {
      final shifted = _shiftTaskTiming(
        instance,
        edit.startDelta,
        edit.endDelta,
      );
      if (shifted != null) {
        next = next.copyWith(
          scheduledTime: shifted.scheduledTime,
          duration: shifted.duration,
          endDate: shifted.effectiveEndDate,
        );
      }
    }
    return next;
  }

  Future<void> _onSelectionRemindersChanged(
    CalendarSelectionRemindersChanged event,
    Emitter<CalendarState> emit,
  ) async {
    if (event.taskIds.any((id) => state.model.tasks[id]?.id != id)) {
      for (final edit in _selectionReminderEdits(event)) {
        _emitReminderFailure(edit, emit);
      }
      return;
    }
    await _saveSelectionReminders(event, emit);
  }

  Future<Set<String>> _saveSelectionReminders(
    CalendarSelectionRemindersChanged event,
    Emitter<CalendarState> emit,
  ) => _saveReminderEdits(
    {for (final id in event.taskIds) 'task:$id'},
    () => _selectionReminderEdits(event),
    emit,
  );

  List<CalendarItemRemindersChanged> _selectionReminderEdits(
    CalendarSelectionRemindersChanged event,
  ) => [
    for (final id in event.taskIds)
      CalendarItemRemindersChanged(
        kind: ReminderKind.task,
        itemId: id,
        preferences:
            (state.taskForId(id)?.effectiveReminders ??
                    ReminderPreferences.defaults())
                .withOffsets(event.offsets),
      ),
  ];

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
      final updatedModel = state.model.importTasks(
        additions,
        event.sourceCollection,
      );
      await emitModel(
        updatedModel,
        emit,
        isLoading: false,
        isSelectionMode: false,
        selectedTaskIds: const <String>{},
        importError: null,
        lastImportedTaskIds: additions.keys.toList(growable: false),
        lastImportedModelChecksum: null,
      );
      for (final id in additions.keys) {
        await onTaskAdded(updatedModel.tasks[id]!);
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
      final merged = state.model.importCalendar(importModel);
      await emitModel(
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

  Future<String?> _createCriticalPath(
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
      final model = state.model;
      final ids = <String>{
        if (event.taskId case final id?) model.criticalPathTaskId(id),
        for (final id in event.additionalTaskIds) model.criticalPathTaskId(id),
      };
      final createdPath = CalendarCriticalPath.create(
        name: trimmedName,
      ).copyWith(createdAt: now, modifiedAt: now, taskIds: ids.toList());
      final updatedModel = model.addCriticalPath(createdPath);
      await emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCreatedCriticalPathId: createdPath.id,
      );
      await onCriticalPathAdded(createdPath);
      return createdPath.id;
    } on CalendarException catch (error) {
      _emitCriticalPathMutationError(
        error,
        'Failed to create critical path',
        emit,
      );
      return null;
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
      await emitModel(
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
      await emitModel(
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
      final CalendarCriticalPath? path =
          state.model.criticalPaths[event.pathId];
      if (path == null || path.isArchived) {
        throw const CalendarValidationException(
          'criticalPath',
          'Critical path not found',
        );
      }

      final taskId = state.model.criticalPathTaskId(event.taskId);
      final CalendarModel updatedModel = state.model.addTaskToCriticalPath(
        pathId: path.id,
        taskId: taskId,
        index: event.index,
      );
      final updatedPath = updatedModel.criticalPaths[path.id]!;
      await emitModel(
        updatedModel,
        emit,
        focusedCriticalPathId: state.focusedCriticalPathId,
        focusedCriticalPathSpecified: true,
        isCriticalPathMutating: false,
        criticalPathMutationError: null,
        lastCriticalPathTaskAddedPathId: path.id,
        lastCriticalPathTaskAddedTaskId: taskId,
      );
      if (updatedPath != path) {
        await onCriticalPathUpdated(updatedPath);
      }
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
        taskId: event.taskId,
      );
      await emitModel(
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
      await emitModel(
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

  Future<void> _onSelectionDeleted(
    CalendarSelectionDeleted event,
    Emitter<CalendarState> emit,
  ) async {
    final ids = Set<String>.unmodifiable(state.selectedTaskIds);
    if (ids.isEmpty) return;
    final submitted = state.model;
    try {
      await _calendarWrites.run(
        () => _deleteSelectedTasks(ids, submitted, emit),
      );
    } on CalendarException catch (error) {
      await _handleError(error, 'Failed to delete selection', emit);
    }
  }

  Future<void> _deleteSelectedTasks(
    Set<String> ids,
    CalendarModel submitted,
    Emitter<CalendarState> emit,
  ) async {
    final baseIds = <String>{};
    final occurrencesByBase = <String, Set<String>>{};

    for (final id in ids) {
      final target = state.model.resolveTaskTarget(id);
      if (target == null ||
          submitted.resolveTaskTarget(id)?.stored.id != target.stored.id) {
        throw CalendarTaskNotFoundException(id);
      }
      if (target.stored.id == id) {
        baseIds.add(id);
      } else {
        occurrencesByBase
            .putIfAbsent(target.stored.id, () => <String>{})
            .add(target.instance.occurrenceKey!);
      }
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
      for (final occurrenceKey in entry.value) {
        final TaskOccurrenceOverride? existing = overrides[occurrenceKey];
        final TaskOccurrenceOverride baseOverride =
            existing ?? const TaskOccurrenceOverride();
        overrides[occurrenceKey] = baseOverride.copyWith(isCancelled: true);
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

    await emitModel(
      model,
      emit,
      selectedTaskIds: state.selectedTaskIds.difference(ids),
    );

    for (final task in updatedBases.values) {
      await onTaskUpdated(task);
    }

    for (final task in baseTasksToDelete) {
      await onTaskDeleted(task);
    }
  }

  Future<void> _onUndoRequested(
    CalendarUndoRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (!_canUndo(state.model)) return;
    await _reverseHistoryEntry(
      _undoStack.last,
      _CalendarHistoryAction.undo,
      emit,
    );
  }

  Future<void> _onOperationUndoRequested(
    CalendarOperationUndoRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final entry = _historyEntryFor(event.operationId);
    if (entry == null || entry.wasReversed) return;
    await _reverseHistoryEntry(
      entry,
      _CalendarHistoryAction.targetedUndo,
      emit,
    );
  }

  Future<void> _onRedoRequested(
    CalendarRedoRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (!_canRedo(state.model)) return;
    await _reverseHistoryEntry(
      _redoStack.last,
      _CalendarHistoryAction.redo,
      emit,
    );
  }

  Future<void> _saveView(Emitter<CalendarState> emit) async {
    try {
      final view = state;
      await _calendarWrites.run(() async {
        if (emit.isDone ||
            view.selectedDate != state.selectedDate ||
            view.viewMode != state.viewMode ||
            view.selectedDayIndex != state.selectedDayIndex) {
          return;
        }
        await _writeCalendar(state);
      });
    } on CalendarStorageException catch (error) {
      await _handleError(error, 'Failed to save calendar view', emit);
    }
  }

  Future<void> _onViewChanged(
    CalendarViewChanged event,
    Emitter<CalendarState> emit,
  ) async {
    emit(_stateWithDerived(state.copyWith(viewMode: event.view)));
    await _saveView(emit);
  }

  Future<void> _onDayViewSelected(
    CalendarDayViewSelected event,
    Emitter<CalendarState> emit,
  ) async {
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
    await _saveView(emit);
  }

  Future<void> _onDateSelected(
    CalendarDateSelected event,
    Emitter<CalendarState> emit,
  ) async {
    emit(_stateWithDerived(state.copyWith(selectedDate: event.date)));
    await _saveView(emit);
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
      _now(),
    );
    final nextTask = _getNextTask(state.model, _now());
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
      state.copyWith(
        meetingSnapshot: List<MeetingDetails>.unmodifiable(meetings),
      ),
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
  Future<CalendarModelOperation?> emitModel(
    CalendarModel model,
    Emitter<CalendarState> emit, {
    bool recordHistory = true,
    void Function(CalendarModel)? onCommitted,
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
  }) async {
    final before = state;
    final changed = before.model != model;
    if (lastSyncTime == null && changed) {
      model = model.withLocalModificationTimes(
        previous: state.model,
        now: _now(),
      );
      if (lastImportedModelChecksum != null) {
        lastImportedModelChecksum = model.checksum;
      }
    }
    if (changed) {
      final proposed = before.copyWith(
        model: model,
        selectedDate: selectedDate ?? before.selectedDate,
      );
      await _writeCalendar(
        proposed.copyWith(
          acknowledgedCalendarAlertKeys: proposed
              .retainedCalendarAlertAcknowledgmentKeys(_now()),
        ),
      );
      if (emit.isDone) {
        throw const CalendarStorageException('Calendar detached.');
      }
      onCommitted?.call(model);
    }

    final sameSelection = setEquals(
      before.selectedTaskIds,
      state.selectedTaskIds,
    );
    final targetFocus =
        focusedCriticalPathSpecified &&
            before.focusedCriticalPathId == state.focusedCriticalPathId
        ? focusedCriticalPathId
        : state.focusedCriticalPathId;
    final normalizedFocus = _normalizeFocusedPath(targetFocus, model);
    final filteredSelection = _filterSelectionForFocus(
      focusedPathId: normalizedFocus,
      model: model,
      selection: sameSelection && selectedTaskIds != null
          ? selectedTaskIds
          : state.selectedTaskIds,
    );
    final resolvedSelectionMode =
        (sameSelection && isSelectionMode != null
            ? isSelectionMode
            : state.isSelectionMode) &&
        filteredSelection.isNotEmpty;
    final reminderModel = state
        .copyWith(model: model)
        .calendarWithReminderPreferences;
    final acknowledgedCalendarAlertKeys = reminderModel
        .retainedCalendarAlertAcknowledgmentKeys(
          _now(),
          state.acknowledgedCalendarAlertKeys,
        );

    if (recordHistory && lastSyncTime == null && changed) {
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
      dueReminders: _getDueReminders(reminderModel, _now()),
      nextTask: _getNextTask(model, _now()),
      selectedDate: before.selectedDate == state.selectedDate
          ? selectedDate ?? state.selectedDate
          : state.selectedDate,
      error: clearError && before.error == state.error
          ? null
          : error ?? state.error,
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
    if (changed &&
        lastSyncTime == null &&
        before.model.checksum != model.checksum) {
      onCalendarCommitted(model);
    }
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

  Future<void> _commitNewTask(
    CalendarTask task,
    Emitter<CalendarState> emit, {
    required List<String> paths,
    required ReminderPreferences? reminders,
    Completer<CalendarTaskCreationResult>? result,
  }) async {
    var model = state.model.addTask(task);
    var updatedPaths = const <CalendarCriticalPath>[];
    CalendarFailure? warning;
    if (paths.isNotEmpty) {
      model.criticalPathTaskId(task.id);
      try {
        (model, updatedPaths) = _applyQueuedCriticalPathAdds(
          model: model,
          task: task,
          pathIds: paths,
        );
      } on CalendarValidationException catch (error) {
        warning = CalendarFailure.from(
          error,
          fallback: CalendarFailure.addFailed,
        );
      }
    }
    await emitModel(
      model,
      emit,
      isLoading: false,
      isTaskCreationSubmitting: false,
      lastCreatedTaskId: task.id,
      isCriticalPathMutating: false,
      error: warning,
      criticalPathMutationError: warning,
      lastCriticalPathTaskAddedPathId: updatedPaths.lastOrNull?.id,
      lastCriticalPathTaskAddedTaskId: updatedPaths.isEmpty ? null : task.id,
    );
    if (result != null && !result.isCompleted) {
      result.complete(
        CalendarTaskCreationAccepted(
          task.id,
          criticalPathWarning: warning != null,
        ),
      );
    }
    if (_reminderService != null && reminders != null) {
      super.add(
        CalendarItemRemindersChanged(
          kind: ReminderKind.task,
          itemId: task.id,
          preferences: reminders,
        ),
      );
    }
    try {
      await onTaskAdded(task);
      for (final path in updatedPaths) {
        await onCriticalPathUpdated(path);
      }
    } on CalendarException catch (error) {
      final failure = CalendarFailure.from(
        error,
        fallback: CalendarFailure.addFailed,
      );
      emit(state.copyWith(error: failure, criticalPathMutationError: failure));
    }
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

  (CalendarModel, List<CalendarCriticalPath>) _applyQueuedCriticalPathAdds({
    required CalendarModel model,
    required CalendarTask task,
    required List<String> pathIds,
  }) {
    CalendarModel updatedModel = model;
    final updatedPaths = <CalendarCriticalPath>[];
    for (final String pathId in pathIds) {
      final CalendarCriticalPath? path = updatedModel.criticalPaths[pathId];
      if (path == null || path.isArchived) {
        throw const CalendarValidationException(
          'criticalPath',
          'Critical path not found',
        );
      }
      if (path.taskIds.contains(task.id)) {
        continue;
      }
      final CalendarModel nextModel = updatedModel.addTaskToCriticalPath(
        pathId: path.id,
        taskId: task.id,
      );
      updatedPaths.add(nextModel.criticalPaths[path.id]!);
      updatedModel = nextModel;
    }
    return (updatedModel, updatedPaths);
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

    return selection.where((id) {
      final target = model.resolveTaskTarget(id);
      if (target == null) return false;
      return focus == null ||
          focus.isArchived ||
          focus.taskIds.contains(target.stored.id);
    }).toSet();
  }

  static List<CalendarTask> _getDueReminders(
    CalendarModel model,
    DateTime now,
  ) {
    return model.tasks.values.map(model.resolveTaskSchedule).where((task) {
      if (task.isCompleted || task.deadline == null) {
        return false;
      }
      return task.deadline!.isBefore(now);
    }).toList()..sort((a, b) => a.deadline!.compareTo(b.deadline!));
  }

  static CalendarTask? _getNextTask(CalendarModel model, DateTime now) {
    CalendarTask? next;
    for (final task in model.tasks.values) {
      if (task.isCompleted) continue;
      final occurrence = task.nextOccurrenceStartingAtOrAfter(
        now,
        collection: model.collection,
        includeCompleted: false,
      );
      final start = occurrence?.scheduledTime;
      if (start == null) continue;
      if (next == null || start.isBefore(next.scheduledTime!)) {
        next = occurrence;
      }
    }
    return next;
  }

  Future<void>? _closing;

  @override
  void add(CalendarEvent event) {
    if (_closing != null) return;
    super.add(event);
  }

  @protected
  Future<void> stopCalendarObservation() async {}

  Future<void> _flushDispatch() {
    final barrier = _CalendarQueueBarrier();
    super.add(barrier);
    return barrier.reached.future;
  }

  @override
  Future<void> close() => _closing ??= () async {
    await stopCalendarObservation();
    await _flushDispatch();
    await _calendarWrites.pending;
    await _flushDispatch();
    await _reminderWrites.pending;
    await super.close();
    final source = _reminderSource;
    if (source != null) await _reminderController?.releaseSource(source);
  }();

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
