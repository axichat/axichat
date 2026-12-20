// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/reminders/reminder_service.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/localization/app_localizations.dart';

part 'calendar_state.freezed.dart';

@immutable
class CalendarSelectionSaveResult {
  const CalendarSelectionSaveResult({
    this.taskFailure,
    this.failedReminderIds = const {},
    this.removedTasks = const {},
  });

  final CalendarFailure? taskFailure;
  final Set<String> failedReminderIds;
  final Map<String, String> removedTasks;
}

@immutable
class CalendarSyncWarning {
  const CalendarSyncWarning({required this.type});

  final CalendarSyncWarningType type;
}

enum CalendarSyncWarningType {
  snapshotUnavailable,
  archiveIncomplete,
  reminderNotificationsDisabled,
}

enum CalendarTaskCreationError {
  titleEmpty,
  titleTooLong,
  descriptionTooLong,
  addFailed;

  CalendarFailure get failure => switch (this) {
    CalendarTaskCreationError.titleEmpty => CalendarFailure.titleEmpty,
    CalendarTaskCreationError.titleTooLong => CalendarFailure.titleTooLong,
    CalendarTaskCreationError.descriptionTooLong =>
      CalendarFailure.descriptionTooLong,
    CalendarTaskCreationError.addFailed => CalendarFailure.addFailed,
  };

  String resolve(AppLocalizations l10n) => failure.resolve(l10n);
}

enum CalendarAlertBadgeBucket {
  scheduled,
  unscheduled;

  bool includes(CalendarTask task) => switch (this) {
    CalendarAlertBadgeBucket.scheduled => task.scheduledTime != null,
    CalendarAlertBadgeBucket.unscheduled => task.scheduledTime == null,
  };
}

@immutable
class CalendarAlertBadgeCounts {
  const CalendarAlertBadgeCounts({
    required this.scheduled,
    required this.unscheduled,
  });

  static const CalendarAlertBadgeCounts empty = CalendarAlertBadgeCounts(
    scheduled: 0,
    unscheduled: 0,
  );

  final int scheduled;
  final int unscheduled;

  int get total => scheduled + unscheduled;
}

@immutable
class CalendarScheduleEntry {
  const CalendarScheduleEntry({
    required this.kind,
    required this.id,
    required this.date,
    required this.start,
    required this.allDay,
  });

  final CalendarScheduleEntryKind kind;
  final String id;
  final DateTime date;
  final DateTime start;
  final bool allDay;
}

enum CalendarScheduleEntryKind { dayEvent, task, meeting }

@freezed
abstract class CalendarState with _$CalendarState {
  const factory CalendarState({
    required CalendarModel model,
    @Default(false) bool isSyncing,
    @Default(false) bool isLoading,
    DateTime? lastSyncTime,
    CalendarFailure? syncError,
    @Default(CalendarSnapshotPublishStatus.idle)
    CalendarSnapshotPublishStatus snapshotPublishStatus,
    CalendarSyncWarning? syncWarning,
    CalendarFailure? error,
    @Default(CalendarView.week) CalendarView viewMode,
    required DateTime selectedDate,
    @Default(DisplayTimeZone.device()) DisplayTimeZone displayTimeZone,
    int? selectedDayIndex,
    List<CalendarTask>? dueReminders,
    CalendarTask? nextTask,
    @Default(false) bool isSelectionMode,
    @Default(<String>{}) Set<String> selectedTaskIds,
    @Default(<String>{}) Set<String> acknowledgedCalendarAlertKeys,
    @Default(false) bool canUndo,
    @Default(false) bool canRedo,
    CalendarModelOperation? taskOperation,
    @Default(<String>{}) Set<String> undoableTaskOperationIds,
    String? focusedCriticalPathId,
    @Default(false) bool isTaskCreationSubmitting,
    CalendarTaskCreationError? taskCreationError,
    @Default(0) int taskCreationErrorRevision,
    String? lastCreatedTaskId,
    CalendarFailure? importError,
    @Default(<String>[]) List<String> lastImportedTaskIds,
    String? lastImportedModelChecksum,
    @Default(false) bool isCriticalPathMutating,
    CalendarFailure? criticalPathMutationError,
    String? lastCreatedCriticalPathId,
    String? lastCriticalPathTaskAddedPathId,
    String? lastCriticalPathTaskAddedTaskId,
    List<MeetingDetails>? meetingSnapshot,
    @Default(<MeetingOccurrence>[]) List<MeetingOccurrence> meetingOccurrences,
    String? reminderAccountAddress,
    @Default(<ReminderTarget, ReminderRule>{})
    Map<ReminderTarget, ReminderRule> reminderRules,
    @Default(<String, int>{}) Map<String, int> pendingReminderSaves,
    @Default(
      <
        String,
        ({ReminderPreferences preferences, List<CalendarAlarm>? alarms})
      >{},
    )
    Map<
      String,
      ({ReminderPreferences preferences, List<CalendarAlarm>? alarms})
    >
    failedReminderEdits,
    ReminderAlertIssue? reminderAlertIssue,
  }) = _CalendarState;

  factory CalendarState.initial({
    DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
  }) {
    final today = displayTimeZone.display(demoNow());
    return CalendarState(
      displayTimeZone: displayTimeZone,
      model: CalendarModel.empty(),
      selectedDate: DateTime(today.year, today.month, today.day),
    );
  }
}

extension CalendarStateExtensions on CalendarState {
  List<MeetingDetails> get meetings => meetingSnapshot ?? const [];

  ({
    ReminderPreferences preferences,
    List<CalendarAlarm> alarms,
    bool saving,
    ({ReminderPreferences preferences, List<CalendarAlarm>? alarms})? failed,
  })?
  reminderPresentationFor(ReminderKind kind, String itemId) {
    final task = model.tasks[itemId];
    final event = model.dayEvents[itemId];
    final ReminderPreferences preferences;
    final List<CalendarAlarm> alarms;
    switch (kind) {
      case ReminderKind.task:
        if (task == null) return null;
        final effective = taskWithReminders(task);
        preferences = effective.effectiveReminders;
        alarms = effective.icsMeta?.alarms ?? const [];
      case ReminderKind.dayEvent:
        if (event == null) return null;
        final effective = dayEventWithReminders(event);
        preferences = effective.effectiveReminders;
        alarms = effective.icsMeta?.alarms ?? const [];
      case ReminderKind.meeting:
        throw StateError('Meeting reminders belong to the meeting feature.');
    }
    final actionKey = '${kind.name}:$itemId';
    return (
      preferences: preferences,
      alarms: ReminderPreferences.splitAlarms(alarms).advancedAlarms,
      saving: pendingReminderSaves.containsKey(actionKey),
      failed: failedReminderEdits[actionKey],
    );
  }

  ReminderRule? reminderRuleFor(ReminderKind kind, String itemId) {
    final account = reminderAccountAddress;
    if (account == null) return null;
    return reminderRules[ReminderTarget(
      kind: kind,
      accountAddress: account,
      itemId: itemId,
    )];
  }

  CalendarTask taskWithReminders(CalendarTask task) {
    final rule = reminderRuleFor(ReminderKind.task, task.baseId);
    if (rule == null) return task;
    if (rule.preferences == null && rule.alarms == null) return task;
    final value = (rule.preferences ?? task.effectiveReminders)
        .normalizedWithAlarms(
          rule.alarms ??
              ReminderPreferences.splitAlarms(
                task.icsMeta?.alarms ?? const [],
              ).advancedAlarms,
        );
    return task.copyWith(
      reminders: value.reminders,
      icsMeta: (task.icsMeta ?? const CalendarIcsMeta()).copyWith(
        alarms: value.reminders.mergeWithAdvancedAlarms(value.advancedAlarms),
      ),
    );
  }

  DayEvent dayEventWithReminders(DayEvent event) {
    final rule = reminderRuleFor(ReminderKind.dayEvent, event.id);
    if (rule == null) return event;
    if (rule.preferences == null && rule.alarms == null) return event;
    final value = (rule.preferences ?? event.effectiveReminders)
        .normalizedWithAlarms(
          rule.alarms ??
              ReminderPreferences.splitAlarms(
                event.icsMeta?.alarms ?? const [],
              ).advancedAlarms,
        );
    return event.copyWith(
      reminders: value.reminders,
      icsMeta: (event.icsMeta ?? const CalendarIcsMeta()).copyWith(
        alarms: value.reminders.mergeWithAdvancedAlarms(value.advancedAlarms),
      ),
    );
  }

  CalendarModel get calendarWithReminderPreferences => model.copyWith(
    tasks: {
      for (final task in model.tasks.values) task.id: taskWithReminders(task),
    },
    dayEvents: {
      for (final event in model.dayEvents.values)
        event.id: dayEventWithReminders(event),
    },
  );

  CalendarAlertBadgeCounts alertBadgeCounts(DateTime now) =>
      calendarWithReminderPreferences.alertBadgeCounts(
        now,
        acknowledgedKeys: acknowledgedCalendarAlertKeys,
      );

  Set<String> dueCalendarAlertKeys({
    required CalendarAlertBadgeBucket bucket,
    required DateTime now,
  }) => calendarWithReminderPreferences.dueCalendarAlertKeys(
    now: now,
    bucket: bucket,
    acknowledgedKeys: acknowledgedCalendarAlertKeys,
  );

  Set<String> retainedCalendarAlertAcknowledgmentKeys(
    DateTime now, {
    Set<String>? keys,
  }) => calendarWithReminderPreferences.retainedCalendarAlertAcknowledgmentKeys(
    now,
    keys ?? acknowledgedCalendarAlertKeys,
  );

  CalendarTask? taskForId(String itemId) {
    final instance = model.resolveTaskInstance(itemId);
    return instance == null ? null : taskWithReminders(instance);
  }

  bool get selectionIncludesPathTask =>
      model.storedTaskIds(selectedTaskIds).any(model.isInActiveCriticalPath);

  bool retainsReminderSelection(CalendarState previous, Set<String> failedIds) {
    if (failedIds.isNotEmpty && !failedIds.any(model.tasks.containsKey)) {
      return false;
    }
    final expected = <String>{};
    for (final id in previous.selectedTaskIds) {
      final original = previous.model.resolveTaskTarget(id);
      if (original == null) return false;
      final owner = original.stored.id;
      final current = model.resolveTaskTarget(id);
      if (current != null) {
        if (current.stored.id != owner) return false;
        expected.add(id);
      } else if (model.tasks.containsKey(owner)) {
        if (id == owner || model.tasks[owner]?.id != owner) return false;
        expected.add(owner);
      }
    }
    return expected.isNotEmpty && setEquals(expected, selectedTaskIds);
  }

  List<CalendarTask> get selectedTasks {
    final tasks = selectedTaskIds
        .map(taskForId)
        .whereType<CalendarTask>()
        .toList();
    tasks.sort((a, b) {
      final aTime = a.scheduledTime;
      final bTime = b.scheduledTime;
      if (aTime == null && bTime == null) return a.title.compareTo(b.title);
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      final comparison = aTime.compareTo(bTime);
      return comparison != 0 ? comparison : a.title.compareTo(b.title);
    });
    return tasks;
  }

  ({
    ReminderPreferences preferences,
    Set<ReminderAnchor> mixedAnchors,
    bool mixed,
  })
  get selectedReminderPresentation =>
      reminderSelectionForTaskIds(selectedTasks.map((task) => task.id));

  ({
    ReminderPreferences preferences,
    Set<ReminderAnchor> mixedAnchors,
    bool mixed,
  })
  reminderSelectionForTaskIds(Iterable<String> taskIds) {
    final tasks = taskIds.map(taskForId).whereType<CalendarTask>().toList();
    final first =
        tasks.firstOrNull?.effectiveReminders ?? ReminderPreferences.defaults();
    final mixedAnchors = <ReminderAnchor>{};
    for (final anchor in ReminderAnchor.values) {
      late final baseline = first.alignedTo(anchor);
      if (tasks
          .skip(1)
          .any(
            (task) => task.effectiveReminders.alignedTo(anchor) != baseline,
          )) {
        mixedAnchors.add(anchor);
      }
    }
    return (
      preferences: first,
      mixedAnchors: mixedAnchors,
      mixed: mixedAnchors.isNotEmpty,
    );
  }

  ({
    bool saving,
    List<
      ({
        String itemId,
        String title,
        ReminderPreferences preferences,
        List<CalendarAlarm>? alarms,
      })
    >
    failures,
  })
  reminderEditsForTaskIds(Iterable<String> taskIds) {
    final ids = taskIds.toSet();
    return (
      saving: ids.any((id) => pendingReminderSaves.containsKey('task:$id')),
      failures: [
        for (final id in ids)
          if (failedReminderEdits['task:$id'] case final failed?)
            (
              itemId: id,
              title: model.tasks[id]?.title ?? id,
              preferences: failed.preferences,
              alarms: failed.alarms,
            ),
      ],
    );
  }

  List<CalendarTask> get unscheduledTasks => model.tasks.values
      .where((task) => task.isUnscheduled)
      .map(taskWithReminders)
      .toList();

  List<CalendarTask> get reminderTasks => model.tasks.values
      .where((task) => task.isReminder)
      .map(taskWithReminders)
      .toList();

  List<CalendarTask> get scheduledTasks => model.tasks.values
      .where((task) => task.isScheduled)
      .map(taskWithReminders)
      .toList();

  List<CalendarCriticalPath> get criticalPaths => model.activeCriticalPaths;

  CalendarModel get modelForExport {
    final exported = calendarWithReminderPreferences;
    return exported.copyWith(checksum: exported.calculateChecksum());
  }

  MeetingOccurrence? meetingOccurrenceForId(String occurrenceId) =>
      meetingOccurrences
          .where((occurrence) => occurrence.id == occurrenceId)
          .firstOrNull;

  CalendarCriticalPath? get focusedCriticalPath {
    final targetId = focusedCriticalPathId;
    if (targetId == null) {
      return null;
    }
    final path = model.criticalPaths[targetId];
    if (path == null || path.isArchived) {
      return null;
    }
    return path;
  }

  bool isTaskInFocusedPath(CalendarTask task) {
    final focus = focusedCriticalPath;
    if (focus == null) {
      return true;
    }
    return focus.taskIds.contains(task.baseId);
  }

  Iterable<CalendarTask> tasksInFocusedPath(Iterable<CalendarTask> tasks) {
    final focus = focusedCriticalPath;
    if (focus == null) return tasks;
    final taskIds = focus.taskIds.toSet();
    return tasks.where((task) => taskIds.contains(task.baseId));
  }

  DateTime get weekStart {
    final date = selectedDate;
    final weekday = date.weekday;
    final daysFromMonday = weekday - DateTime.monday;
    return DateTime(
      date.year,
      date.month,
      date.day,
    ).addCalendarDays(-daysFromMonday);
  }

  DateTime get weekEnd {
    final start = weekStart;
    return DateTime(start.year, start.month, start.day + 6, 23, 59, 59);
  }

  List<CalendarTask> get tasksForSelectedWeek =>
      tasksInRange(weekStart, weekEnd);

  List<CalendarTask> get tasksForSelectedDay {
    if (selectedDayIndex == null) return [];
    return tasksForDate(weekStart.addCalendarDays(selectedDayIndex!));
  }

  List<CalendarTask> tasksForDate(DateTime date) {
    final dayStart = DateTime.utc(date.year, date.month, date.day);
    final dayEnd = dayStart
        .add(const Duration(days: 1))
        .subtract(const Duration(microseconds: 1));
    return tasksInRange(dayStart, dayEnd);
  }

  DateTime get displayNow => displayTimeZone.display(demoNow());

  CalendarTask displayTask(CalendarTask task, {DisplayTimeZone? zone}) => model
      .resolveTaskSchedule(task)
      .inDisplayTimeZone(zone ?? displayTimeZone);

  CalendarState inDisplayTimeZone(DisplayTimeZone zone) {
    if (zone.followsDevice) return copyWith(displayTimeZone: zone);
    final first = switch (viewMode) {
      CalendarView.day => DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
      ),
      CalendarView.week => weekStart,
      CalendarView.month => DateTime(selectedDate.year, selectedDate.month, 1),
    };
    final last = switch (viewMode) {
      CalendarView.day => first.addCalendarDays(1),
      CalendarView.week => first.addCalendarDays(DateTime.daysPerWeek),
      CalendarView.month => DateTime(first.year, first.month + 1),
    };
    final padding = viewMode == CalendarView.month ? DateTime.daysPerWeek : 2;
    final occurrences = meetings.isEmpty
        ? meetingOccurrences
        : meetings.occurrencesIntersecting(
            first.addCalendarDays(-padding),
            last.addCalendarDays(padding),
          );
    return copyWith(
      displayTimeZone: zone,
      meetingOccurrences: [
        for (final occurrence in occurrences)
          occurrence.inDisplayTimeZone(zone),
      ],
    );
  }

  List<CalendarTask> tasksInRange(DateTime rangeStart, DateTime rangeEnd) {
    const device = DisplayTimeZone.device();
    final localStart = device.wallTime(rangeStart);
    final localEnd = device.wallTime(rangeEnd);
    final zonedStart = displayTimeZone.wallTime(rangeStart);
    final zonedEnd = displayTimeZone.wallTime(rangeEnd);
    final results = model.tasks.values
        .map(taskWithReminders)
        .expand(
          (task) => task.occurrencesIntersecting(
            task.hasFloatingSchedule ? localStart : zonedStart,
            task.hasFloatingSchedule ? localEnd : zonedEnd,
            collection: model.collection,
          ),
        )
        .map((task) => task.inDisplayTimeZone(displayTimeZone))
        .toList(growable: false);

    results.sort((a, b) {
      final aTime = a.scheduledTime;
      final bTime = b.scheduledTime;
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      return displayTimeZone.followsDevice
          ? aTime.compareTo(bTime)
          : aTime.copyWith(isUtc: true).compareTo(bTime.copyWith(isUtc: true));
    });

    return results;
  }

  List<CalendarScheduleEntry> scheduleForDates({
    required List<DateTime> dates,
    required bool weekView,
    required bool hideCompleted,
    Map<String, CalendarTask> taskPreviews = const {},
  }) => gridScheduleForDates(
    dates: dates,
    weekView: weekView,
    hideCompleted: hideCompleted,
    taskPreviews: taskPreviews,
  ).entries;

  ({
    List<CalendarScheduleEntry> entries,
    Map<DateTime, List<MeetingOccurrence>> timedMeetings,
  })
  gridScheduleForDates({
    required List<DateTime> dates,
    required bool weekView,
    required bool hideCompleted,
    Map<String, CalendarTask> taskPreviews = const {},
  }) {
    if (dates.isEmpty) return (entries: const [], timedMeetings: const {});
    final timedMeetings = <DateTime, List<MeetingOccurrence>>{};
    final normalized = dates
        .map((date) => DateTime(date.year, date.month, date.day))
        .toList(growable: false);
    final tasks = weekView
        ? tasksInRange(
            normalized.first,
            DateTime(
              normalized.last.year,
              normalized.last.month,
              normalized.last.day + 1,
            ).subtract(const Duration(microseconds: 1)),
          )
        : tasksForDate(normalized.single);
    final entries = <CalendarScheduleEntry>[];
    for (final date in normalized) {
      final dayStart = displayTimeZone.wallTime(date);
      for (final source in tasks) {
        if (source.scheduledTime == null ||
            (hideCompleted && source.isCompleted) ||
            !isTaskInFocusedPath(source)) {
          continue;
        }
        final task = taskPreviews[source.id] ?? source;
        final start = task.scheduledTime;
        if (start == null) continue;
        if (weekView && DateTime(start.year, start.month, start.day) != date) {
          continue;
        }
        entries.add(
          CalendarScheduleEntry(
            kind: CalendarScheduleEntryKind.task,
            id: task.id,
            date: date,
            start: start.isBefore(dayStart) && !task.hasFloatingSchedule
                ? dayStart
                : start,
            allDay: false,
          ),
        );
      }
      if (!weekView) {
        for (final event in dayEventsForDate(date)) {
          entries.add(
            CalendarScheduleEntry(
              kind: CalendarScheduleEntryKind.dayEvent,
              id: event.id,
              date: date,
              start: date,
              allDay: true,
            ),
          );
        }
      }
      final meetings = <MeetingOccurrence>[];
      for (final meeting in meetingOccurrences) {
        if (!meeting.occursOn(date, displayTimeZone: displayTimeZone) ||
            (weekView && meeting.isAllDay)) {
          continue;
        }
        if (!meeting.isAllDay) meetings.add(meeting);
        entries.add(
          CalendarScheduleEntry(
            kind: CalendarScheduleEntryKind.meeting,
            id: meeting.id,
            date: date,
            start: meeting.start.isBefore(dayStart) && !meeting.isFloating
                ? dayStart
                : meeting.start,
            allDay: meeting.isAllDay,
          ),
        );
      }
      if (meetings.isNotEmpty) {
        timedMeetings[date] = List.unmodifiable(meetings);
      }
    }
    entries.sort((a, b) {
      final date = a.date.compareTo(b.date);
      if (date != 0) return date;
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      final start = displayTimeZone.followsDevice
          ? a.start.compareTo(b.start)
          : a.start
                .copyWith(isUtc: true)
                .compareTo(b.start.copyWith(isUtc: true));
      if (start != 0) return start;
      final kind = a.kind.index.compareTo(b.kind.index);
      return kind != 0 ? kind : a.id.compareTo(b.id);
    });
    return (
      entries: List<CalendarScheduleEntry>.unmodifiable(entries),
      timedMeetings: Map<DateTime, List<MeetingOccurrence>>.unmodifiable(
        timedMeetings,
      ),
    );
  }

  List<DayEvent> dayEventsForDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    return dayEventsInRange(normalized, normalized);
  }

  List<DayEvent> dayEventsInRange(DateTime rangeStart, DateTime rangeEnd) {
    final normalizedStart = DateTime(
      rangeStart.year,
      rangeStart.month,
      rangeStart.day,
    );
    final normalizedEnd = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);

    final events = model.dayEvents.values
        .map(dayEventWithReminders)
        .expand(
          (DayEvent event) =>
              event.occurrencesIntersecting(normalizedStart, normalizedEnd),
        )
        .toList();
    events.sort((a, b) => a.normalizedStart.compareTo(b.normalizedStart));
    return events;
  }

  int dayEventCountForDate(DateTime date) => dayEventsForDate(date).length;

  List<
    ({DateTime date, List<DayEvent> events, List<MeetingOccurrence> meetings})
  >
  get monthEventDays {
    final first = DateTime(selectedDate.year, selectedDate.month);
    final nextMonth = DateTime(selectedDate.year, selectedDate.month + 1);
    final events = dayEventsInRange(first, nextMonth);
    final days =
        <
          ({
            DateTime date,
            List<DayEvent> events,
            List<MeetingOccurrence> meetings,
          })
        >[];
    for (
      var date = first;
      date.isBefore(nextMonth);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final dayEvents = events
          .where(
            (event) =>
                !date.isBefore(event.normalizedStart) &&
                !date.isAfter(event.normalizedEnd),
          )
          .toList(growable: false);
      final meetings =
          meetingOccurrences
              .where(
                (meeting) =>
                    meeting.occursOn(date, displayTimeZone: displayTimeZone),
              )
              .toList()
            ..sort((a, b) {
              if (a.isAllDay != b.isAllDay) return a.isAllDay ? -1 : 1;
              final start = a.start.compareTo(b.start);
              return start == 0 ? a.id.compareTo(b.id) : start;
            });
      if (dayEvents.isNotEmpty || meetings.isNotEmpty) {
        days.add((date: date, events: dayEvents, meetings: meetings));
      }
    }
    return List.unmodifiable(days);
  }

  CalendarTask? currentTaskAt(DateTime moment) {
    CalendarTask? active;
    for (final storedTask in model.tasks.values) {
      if (storedTask.isCompleted) continue;
      final task = storedTask.hasRecurrenceData
          ? storedTask.nextOccurrenceAtOrAfter(
              moment,
              collection: model.collection,
            )
          : model.resolveTaskSchedule(storedTask);
      if (task == null || task.isCompleted) continue;
      final start = task.scheduledTime;
      if (start == null) continue;
      final fallbackDuration =
          task.effectiveDuration ?? calendarDefaultTaskDuration;
      final end = task.effectiveEndDate ?? start.add(fallbackDuration);
      final startsBeforeOrNow = !start.isAfter(moment);
      final endsAfterNow = end.isAfter(moment);
      if (startsBeforeOrNow && endsAfterNow) {
        if (active == null || (active.scheduledTime ?? moment).isAfter(start)) {
          active = task;
        }
      }
    }
    return active;
  }

  DateTime? nextCurrentTaskBoundaryAfter(DateTime moment) {
    DateTime? nextBoundary;
    for (final storedTask in model.tasks.values) {
      if (storedTask.isCompleted) continue;
      final task = storedTask.hasRecurrenceData
          ? storedTask.nextOccurrenceAtOrAfter(
              moment,
              collection: model.collection,
            )
          : model.resolveTaskSchedule(storedTask);
      if (task == null || task.isCompleted) continue;
      final start = task.scheduledTime;
      if (start == null) continue;
      final end =
          task.effectiveEndDate ??
          start.add(task.effectiveDuration ?? calendarDefaultTaskDuration);
      for (final boundary in <DateTime>[start, end]) {
        if (!boundary.isAfter(moment) ||
            (nextBoundary != null && !boundary.isBefore(nextBoundary))) {
          continue;
        }
        nextBoundary = boundary;
      }
    }
    return nextBoundary;
  }

  List<CalendarCriticalPath> criticalPathsForTask(CalendarTask task) {
    final baseId = task.baseId;
    return criticalPaths
        .where((path) => path.taskIds.contains(baseId))
        .toList();
  }
}

extension CalendarAlertBadgeModelExtensions on CalendarModel {
  CalendarAlertBadgeCounts alertBadgeCounts(
    DateTime now, {
    Set<String> acknowledgedKeys = const <String>{},
    Set<String> excludedTaskIds = const <String>{},
  }) {
    var scheduled = 0;
    var unscheduled = 0;

    for (final CalendarTask task in tasks.values) {
      if (excludedTaskIds.contains(task.baseId)) {
        continue;
      }
      final dueAlert = _firstDueAlertForTask(task, now, acknowledgedKeys);
      if (dueAlert == null) {
        continue;
      }
      if (dueAlert.bucket == CalendarAlertBadgeBucket.unscheduled) {
        unscheduled += 1;
      } else {
        scheduled += 1;
      }
    }

    if (scheduled == 0 && unscheduled == 0) {
      return CalendarAlertBadgeCounts.empty;
    }
    return CalendarAlertBadgeCounts(
      scheduled: scheduled,
      unscheduled: unscheduled,
    );
  }

  Set<String> dueCalendarAlertKeys({
    required DateTime now,
    required CalendarAlertBadgeBucket bucket,
    Set<String> acknowledgedKeys = const <String>{},
    Set<String> excludedTaskIds = const <String>{},
  }) {
    final keys = <String>{};
    for (final CalendarTask task in tasks.values) {
      if (excludedTaskIds.contains(task.baseId)) {
        continue;
      }
      for (final _CalendarAlertInstance alert in _dueAlertsForTask(task, now)) {
        if (alert.bucket != bucket || acknowledgedKeys.contains(alert.key)) {
          continue;
        }
        keys.add(alert.key);
      }
    }
    return keys;
  }

  Set<String> retainedCalendarAlertAcknowledgmentKeys(
    DateTime now,
    Set<String> acknowledgedKeys, {
    Set<String> excludedTaskIds = const <String>{},
  }) {
    if (acknowledgedKeys.isEmpty) {
      return const <String>{};
    }
    final activeKeys = <String>{};
    for (final CalendarTask task in tasks.values) {
      if (excludedTaskIds.contains(task.baseId)) {
        continue;
      }
      for (final _CalendarAlertInstance alert in _dueAlertsForTask(task, now)) {
        activeKeys.add(alert.key);
      }
    }
    final retained = <String>{};
    for (final String key in acknowledgedKeys) {
      if (activeKeys.contains(key)) {
        retained.add(key);
      }
    }
    return retained;
  }

  _CalendarAlertInstance? _firstDueAlertForTask(
    CalendarTask task,
    DateTime now,
    Set<String> acknowledgedKeys,
  ) {
    _CalendarAlertInstance? first;
    for (final alert in _dueAlertsForTask(task, now)) {
      if (acknowledgedKeys.isNotEmpty && acknowledgedKeys.contains(alert.key)) {
        continue;
      }
      if (first == null || _compareCalendarAlerts(alert, first) < 0) {
        first = alert;
      }
    }
    return first;
  }

  Iterable<_CalendarAlertInstance> _dueAlertsForTask(
    CalendarTask task,
    DateTime now,
  ) sync* {
    if (!task.hasRecurrenceData) {
      yield* _dueAlertsForSingleTask(
        const CalendarIcsCodec().resolveRetainedTaskDates(task, collection),
        now,
      );
      return;
    }

    final reminders = task.effectiveReminders;
    if (task.deadline == null && !reminders.isEnabled) return;
    final rangeStart = now.subtract(const Duration(days: 366));
    final rangeEnd = now
        .add(reminders.maxOffset)
        .add(const Duration(microseconds: 1));
    for (final CalendarTask candidate in task.occurrencesIntersecting(
      rangeStart,
      rangeEnd,
      collection: collection,
    )) {
      yield* _dueAlertsForSingleTask(candidate, now);
    }
  }

  Iterable<_CalendarAlertInstance> _dueAlertsForSingleTask(
    CalendarTask task,
    DateTime now,
  ) sync* {
    if (task.isCompleted) {
      return;
    }
    final deadline = task.deadline;
    if (deadline != null && !deadline.isAfter(now)) {
      yield _CalendarAlertInstance(
        task: task,
        kind: 'deadline',
        anchorTime: deadline,
        offset: null,
        fireTime: deadline,
      );
    }

    final reminders = task.activeReminderPreferences;
    if (!reminders.isEnabled) {
      return;
    }
    final scheduled = task.scheduledTime;
    if (scheduled != null) {
      for (final Duration offset in reminders.startOffsets) {
        final fireTime = scheduled.subtract(offset);
        if (fireTime.isAfter(now)) {
          continue;
        }
        yield _CalendarAlertInstance(
          task: task,
          kind: 'start-reminder',
          anchorTime: scheduled,
          offset: offset,
          fireTime: fireTime,
        );
      }
    }
    if (deadline != null) {
      for (final Duration offset in reminders.deadlineOffsets) {
        final fireTime = deadline.subtract(offset);
        if (fireTime.isAfter(now)) {
          continue;
        }
        yield _CalendarAlertInstance(
          task: task,
          kind: 'deadline-reminder',
          anchorTime: deadline,
          offset: offset,
          fireTime: fireTime,
        );
      }
    }
  }

  int _compareCalendarAlerts(
    _CalendarAlertInstance left,
    _CalendarAlertInstance right,
  ) {
    final fireTimeComparison = left.fireTime.compareTo(right.fireTime);
    if (fireTimeComparison != 0) {
      return fireTimeComparison;
    }
    return left.key.compareTo(right.key);
  }
}

@immutable
class _CalendarAlertInstance {
  const _CalendarAlertInstance({
    required this.task,
    required this.kind,
    required this.anchorTime,
    required this.offset,
    required this.fireTime,
  });

  final CalendarTask task;
  final String kind;
  final DateTime anchorTime;
  final Duration? offset;
  final DateTime fireTime;

  CalendarAlertBadgeBucket get bucket => task.scheduledTime == null
      ? CalendarAlertBadgeBucket.unscheduled
      : CalendarAlertBadgeBucket.scheduled;

  String get key {
    final alertOffset = offset;
    final offsetKey = alertOffset == null
        ? 'none'
        : '${alertOffset.inMicroseconds}';
    return [
      task.id,
      kind,
      anchorTime.toUtc().toIso8601String(),
      offsetKey,
      fireTime.toUtc().toIso8601String(),
    ].join('|');
  }
}
