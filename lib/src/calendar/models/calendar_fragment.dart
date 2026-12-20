// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'calendar_fragment.freezed.dart';
part 'calendar_fragment.g.dart';

const String _calendarFragmentUnionKey = 'type';
const List<TaskChecklistItem> _emptyTaskChecklistItems = <TaskChecklistItem>[];
const List<CalendarTask> _emptyCriticalPathTasks = <CalendarTask>[];

@Freezed(
  unionKey: _calendarFragmentUnionKey,
  unionValueCase: FreezedUnionCase.snake,
)
abstract class CalendarFragment with _$CalendarFragment {
  const factory CalendarFragment.task({required CalendarTask task}) =
      CalendarTaskFragment;

  const factory CalendarFragment.checklist({
    required String taskId,
    @Default(_emptyTaskChecklistItems) List<TaskChecklistItem> checklist,
  }) = CalendarChecklistFragment;

  const factory CalendarFragment.reminder({
    required String taskId,
    required ReminderPreferences reminders,
  }) = CalendarReminderFragment;

  const factory CalendarFragment.dayEvent({required DayEvent event}) =
      CalendarDayEventFragment;

  const factory CalendarFragment.criticalPath({
    required CalendarCriticalPath path,
    @Default(_emptyCriticalPathTasks) List<CalendarTask> tasks,
  }) = CalendarCriticalPathFragment;

  const factory CalendarFragment.freeBusy({
    required CalendarFreeBusyInterval interval,
  }) = CalendarFreeBusyFragment;

  const factory CalendarFragment.availability({
    required CalendarAvailabilityWindow window,
  }) = CalendarAvailabilityFragment;

  factory CalendarFragment.fromJson(Map<String, dynamic> json) =>
      _$CalendarFragmentFromJson(json);
}
