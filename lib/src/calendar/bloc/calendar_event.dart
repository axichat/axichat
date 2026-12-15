// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';

part 'calendar_event.freezed.dart';

sealed class CalendarTaskCreationResult {
  const CalendarTaskCreationResult();
}

final class CalendarTaskCreationAccepted extends CalendarTaskCreationResult {
  const CalendarTaskCreationAccepted(
    this.taskId, {
    this.criticalPathWarning = false,
  });

  final String taskId;
  final bool criticalPathWarning;
}

final class CalendarTaskCreationRejected extends CalendarTaskCreationResult {
  const CalendarTaskCreationRejected(this.error);

  final CalendarTaskCreationError error;
}

final class CalendarTaskEdit implements CalendarEvent {
  const CalendarTaskEdit({
    required this.taskId,
    this.occurrenceId,
    this.title,
    this.description,
    this.location,
    this.priority,
    this.completed,
    this.checklist,
    this.start,
    this.end,
    this.deadline,
    this.recurrence,
    this.recurrenceTimeZone,
    this.range,
    this.categories,
    this.url,
    this.geo,
  });

  final String taskId;
  final String? occurrenceId;
  final String? title;
  final String? description;
  final String? location;
  final TaskPriority? priority;
  final bool? completed;
  final List<TaskChecklistItem>? checklist;
  final ({DateTime? value})? start;
  final ({DateTime? value})? end;
  final ({DateTime? value})? deadline;
  final RecurrenceRule? recurrence;
  final String? recurrenceTimeZone;
  final RecurrenceRange? range;
  final List<String>? categories;
  final ({String? value})? url;
  final ({CalendarGeo? value})? geo;
}

final class CalendarSelectionEdited implements CalendarEvent {
  const CalendarSelectionEdited({
    required this.taskIds,
    this.title,
    this.description,
    this.location,
    this.checklist,
    this.priority,
    this.completed,
    this.startDelta = Duration.zero,
    this.endDelta = Duration.zero,
    this.recurrence,
  });

  final Set<String> taskIds;
  final String? title;
  final String? description;
  final String? location;
  final List<TaskChecklistItem>? checklist;
  final TaskPriority? priority;
  final bool? completed;
  final Duration startDelta;
  final Duration endDelta;
  final CalendarSelectionRecurrenceChanged? recurrence;
}

@freezed
abstract class CalendarEvent with _$CalendarEvent {
  static CalendarEvent completionFor(CalendarTask task, bool completed) =>
      switch (task.occurrenceSeriesId) {
        final series? => CalendarEvent.taskOccurrenceUpdated(
          taskId: series,
          occurrenceId: task.id,
          isCompleted: completed,
        ),
        null => CalendarEvent.taskCompleted(
          taskId: task.id,
          completed: completed,
        ),
      };

  const factory CalendarEvent.started() = CalendarStarted;

  const factory CalendarEvent.dataChanged() = CalendarDataChanged;

  const factory CalendarEvent.reminderPermissionsRequested() =
      CalendarReminderPermissionsRequested;

  const factory CalendarEvent.taskAdded({
    required String title,
    DateTime? scheduledTime,
    String? description,
    Duration? duration,
    DateTime? deadline,
    String? location,
    DateTime? endDate,
    @Default(TaskPriority.none) TaskPriority priority,
    RecurrenceRule? recurrence,
    @Default([]) List<TaskChecklistItem> checklist,
    @Default(<String>[]) List<String> queuedCriticalPathIds,
    ReminderPreferences? reminders,
    CalendarIcsMeta? icsMeta,
    Completer<CalendarTaskCreationResult>? result,
  }) = CalendarTaskAdded;

  const factory CalendarEvent.taskUpdated({required CalendarTask task}) =
      CalendarTaskUpdated;

  const factory CalendarEvent.taskInteractionAcknowledged({
    required String taskId,
  }) = CalendarTaskInteractionAcknowledged;

  const factory CalendarEvent.alertBadgesAcknowledged({
    required CalendarAlertBadgeBucket bucket,
    required DateTime now,
  }) = CalendarAlertBadgesAcknowledged;

  const factory CalendarEvent.taskDeleted({required String taskId}) =
      CalendarTaskDeleted;

  const factory CalendarEvent.taskCompleted({
    required String taskId,
    required bool completed,
  }) = CalendarTaskCompleted;

  const factory CalendarEvent.syncRequested() = CalendarSyncRequested;

  const factory CalendarEvent.syncPushed() = CalendarSyncPushed;

  const factory CalendarEvent.syncTimestampRecorded() =
      CalendarSyncTimestampRecorded;

  const factory CalendarEvent.snapshotPublishStatusChanged({
    required CalendarSnapshotPublishStatus status,
  }) = CalendarSnapshotPublishStatusChanged;

  const factory CalendarEvent.remoteModelApplied({
    required CalendarModel model,
  }) = CalendarRemoteModelApplied;

  const factory CalendarEvent.remoteTaskApplied({
    required CalendarTask task,
    required String operation,
  }) = CalendarRemoteTaskApplied;

  const factory CalendarEvent.tasksImported({
    required List<CalendarTask> tasks,
    CalendarCollection? sourceCollection,
  }) = CalendarTasksImported;

  const factory CalendarEvent.modelImported({required CalendarModel model}) =
      CalendarModelImported;

  const factory CalendarEvent.syncWarningRaised({
    required CalendarSyncWarning warning,
  }) = CalendarSyncWarningRaised;

  const factory CalendarEvent.syncWarningCleared() = CalendarSyncWarningCleared;

  const factory CalendarEvent.viewChanged({required CalendarView view}) =
      CalendarViewChanged;

  const factory CalendarEvent.dateSelected({required DateTime date}) =
      CalendarDateSelected;

  const factory CalendarEvent.errorCleared() = CalendarErrorCleared;

  const factory CalendarEvent.dayViewSelected({required DateTime date}) =
      CalendarDayViewSelected;

  const factory CalendarEvent.taskDragStarted({required String taskId}) =
      CalendarTaskDragStarted;

  const factory CalendarEvent.taskDropped({
    required String taskId,
    required DateTime time,
    int? dayIndex,
  }) = CalendarTaskDropped;

  const factory CalendarEvent.taskResized({
    required String taskId,
    DateTime? scheduledTime,
    Duration? duration,
    DateTime? endDate,
  }) = CalendarTaskResized;

  const factory CalendarEvent.taskOccurrenceUpdated({
    required String taskId,
    required String occurrenceId,
    DateTime? scheduledTime,
    Duration? duration,
    DateTime? endDate,
    bool? isCancelled,
    bool? isCompleted,
    List<TaskChecklistItem>? checklist,
    RecurrenceRange? range,
  }) = CalendarTaskOccurrenceUpdated;

  const factory CalendarEvent.taskPriorityChanged({
    required String taskId,
    required TaskPriority priority,
  }) = CalendarTaskPriorityChanged;

  const factory CalendarEvent.taskSplit({
    required CalendarTask target,
    required DateTime splitTime,
  }) = CalendarTaskSplit;

  const factory CalendarEvent.taskRepeated({
    required CalendarTask template,
    required DateTime scheduledTime,
  }) = CalendarTaskRepeated;

  const factory CalendarEvent.dayEventAdded({
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    String? description,
    ReminderPreferences? reminders,
    CalendarIcsMeta? icsMeta,
  }) = CalendarDayEventAdded;

  const factory CalendarEvent.dayEventUpdated({required DayEvent event}) =
      CalendarDayEventUpdated;

  const factory CalendarEvent.dayEventDeleted({required String eventId}) =
      CalendarDayEventDeleted;

  const factory CalendarEvent.availabilityUpdated({
    required CalendarAvailability availability,
  }) = CalendarAvailabilityUpdated;

  const factory CalendarEvent.availabilityOverlayUpdated({
    required String overlayId,
    required CalendarAvailabilityOverlay overlay,
  }) = CalendarAvailabilityOverlayUpdated;

  const factory CalendarEvent.availabilityOverlayRemoved({
    required String overlayId,
  }) = CalendarAvailabilityOverlayRemoved;

  const factory CalendarEvent.quickTaskAdded({
    required String text,
    String? description,
    DateTime? deadline,
    @Default(TaskPriority.none) TaskPriority priority,
    @Default([]) List<TaskChecklistItem> checklist,
    @Default(<String>[]) List<String> queuedCriticalPathIds,
    ReminderPreferences? reminders,
  }) = CalendarQuickTaskAdded;

  const factory CalendarEvent.selectionModeEntered({String? taskId}) =
      CalendarSelectionModeEntered;

  const factory CalendarEvent.selectionAllRequested() =
      CalendarSelectionAllRequested;

  const factory CalendarEvent.selectionToggled({required String taskId}) =
      CalendarSelectionToggled;

  const factory CalendarEvent.selectionCleared() = CalendarSelectionCleared;

  const factory CalendarEvent.selectionPriorityChanged({
    required TaskPriority priority,
  }) = CalendarSelectionPriorityChanged;

  const factory CalendarEvent.selectionCompletedToggled({
    required bool completed,
  }) = CalendarSelectionCompletedToggled;

  const factory CalendarEvent.selectionDeleted() = CalendarSelectionDeleted;

  const factory CalendarEvent.selectionRecurrenceChanged({
    RecurrenceRule? recurrence,
    Map<String, RecurrenceRule>? rulesByTaskId,
    String? timeZone,
  }) = CalendarSelectionRecurrenceChanged;

  const factory CalendarEvent.selectionTitleChanged({required String title}) =
      CalendarSelectionTitleChanged;

  const factory CalendarEvent.selectionDescriptionChanged({
    String? description,
  }) = CalendarSelectionDescriptionChanged;

  const factory CalendarEvent.selectionLocationChanged({String? location}) =
      CalendarSelectionLocationChanged;

  const factory CalendarEvent.selectionChecklistChanged({
    required List<TaskChecklistItem> checklist,
  }) = CalendarSelectionChecklistChanged;

  const factory CalendarEvent.selectionTimeShifted({
    Duration? startDelta,
    Duration? endDelta,
  }) = CalendarSelectionTimeShifted;

  const factory CalendarEvent.selectionRemindersChanged({
    required Set<String> taskIds,
    required Map<ReminderAnchor, List<Duration>> offsets,
  }) = CalendarSelectionRemindersChanged;

  const factory CalendarEvent.selectionIdsAdded({
    required Set<String> taskIds,
  }) = CalendarSelectionIdsAdded;

  const factory CalendarEvent.selectionIdsRemoved({
    required Set<String> taskIds,
  }) = CalendarSelectionIdsRemoved;

  const factory CalendarEvent.undoRequested() = CalendarUndoRequested;

  const factory CalendarEvent.redoRequested() = CalendarRedoRequested;

  const factory CalendarEvent.operationUndoRequested({
    required String operationId,
  }) = CalendarOperationUndoRequested;

  const factory CalendarEvent.criticalPathCreated({
    required String name,
    String? taskId,
    @Default(<String>[]) List<String> additionalTaskIds,
  }) = CalendarCriticalPathCreated;

  const factory CalendarEvent.criticalPathRenamed({
    required String pathId,
    required String name,
  }) = CalendarCriticalPathRenamed;

  const factory CalendarEvent.criticalPathDeleted({required String pathId}) =
      CalendarCriticalPathDeleted;

  const factory CalendarEvent.criticalPathTaskAdded({
    required String pathId,
    required String taskId,
    int? index,
  }) = CalendarCriticalPathTaskAdded;

  const factory CalendarEvent.criticalPathTaskRemoved({
    required String pathId,
    required String taskId,
  }) = CalendarCriticalPathTaskRemoved;

  const factory CalendarEvent.criticalPathFocused({String? pathId}) =
      CalendarCriticalPathFocused;

  const factory CalendarEvent.criticalPathUnfocused({required String pathId}) =
      CalendarCriticalPathUnfocused;

  const factory CalendarEvent.criticalPathReordered({
    required String pathId,
    required List<String> orderedTaskIds,
  }) = CalendarCriticalPathReordered;
}

final class CalendarReminderSourcesChanged implements CalendarEvent {
  const CalendarReminderSourcesChanged();
}

final class CalendarItemRemindersChanged implements CalendarEvent {
  const CalendarItemRemindersChanged({
    required this.kind,
    required this.itemId,
    required this.preferences,
    this.alarms,
  });
  final ReminderKind kind;
  final String itemId;
  final ReminderPreferences preferences;
  final List<CalendarAlarm>? alarms;

  String get actionKey => '${kind.name}:$itemId';
}

enum CalendarView { week, day, month }
