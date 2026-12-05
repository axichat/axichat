// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/grid/calendar_grid.dart';
import 'package:axichat/src/calendar/view/grid/calendar_layout.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';

class CalendarGridHost<B extends BaseCalendarBloc> extends StatelessWidget {
  const CalendarGridHost({
    super.key,
    required this.state,
    required this.onEvent,
    required this.onEmptySlotTapped,
    required this.onQuickAddTask,
    required this.onQuickAddMeeting,
    required this.onTaskDragEnd,
    required this.onDragSessionStarted,
    required this.onDragGlobalPositionChanged,
    required this.onDragSessionEnded,
    required this.cancelBucketHoverNotifier,
    required this.nonGridDragRegionHoverNotifier,
    this.composeWindowDragRegionHoverNotifier =
        const AlwaysStoppedAnimation<bool>(false),
    required this.dragCompletionRevision,
    required this.taskClipboardController,
    required this.meetingSchedulingEnabled,
    this.focusRequest,
    this.onFocusRequestHandled,
  });

  final ValueChanged<DateTime> onQuickAddTask;
  final ValueChanged<DateTime>? onQuickAddMeeting;
  final CalendarState state;
  final ValueChanged<CalendarEvent> onEvent;
  final void Function(DateTime date, Offset position) onEmptySlotTapped;
  final void Function(CalendarTask task, DateTime date) onTaskDragEnd;
  final VoidCallback onDragSessionStarted;
  final ValueChanged<Offset> onDragGlobalPositionChanged;
  final VoidCallback onDragSessionEnded;
  final ValueListenable<bool> cancelBucketHoverNotifier;
  final ValueListenable<bool> nonGridDragRegionHoverNotifier;
  final ValueListenable<bool> composeWindowDragRegionHoverNotifier;
  final ValueListenable<int> dragCompletionRevision;
  final CalendarTaskClipboardController taskClipboardController;
  final bool meetingSchedulingEnabled;
  final CalendarTaskFocusRequest? focusRequest;
  final ValueChanged<CalendarTaskFocusRequest>? onFocusRequestHandled;

  @override
  Widget build(BuildContext context) {
    return CalendarTimeLabelLayout(
      timeZoneLabel: state.displayTimeZone.offsetLabel(state.selectedDate),
      child: CalendarGrid<B>(
        state: state,
        onEmptySlotTapped: onEmptySlotTapped,
        onQuickAddTask: onQuickAddTask,
        onQuickAddMeeting: onQuickAddMeeting,
        onTaskDragEnd: onTaskDragEnd,
        onDateSelected: (date) =>
            onEvent(CalendarEvent.dateSelected(date: date)),
        onViewChanged: (view) => onEvent(CalendarEvent.viewChanged(view: view)),
        focusRequest: focusRequest,
        onFocusRequestHandled: onFocusRequestHandled,
        onDragSessionStarted: onDragSessionStarted,
        onDragGlobalPositionChanged: onDragGlobalPositionChanged,
        onDragSessionEnded: onDragSessionEnded,
        cancelBucketHoverNotifier: cancelBucketHoverNotifier,
        nonGridDragRegionHoverNotifier: nonGridDragRegionHoverNotifier,
        composeWindowDragRegionHoverNotifier:
            composeWindowDragRegionHoverNotifier,
        dragCompletionRevision: dragCompletionRevision,
        taskClipboardController: taskClipboardController,
        meetingSchedulingEnabled: meetingSchedulingEnabled,
      ),
    );
  }
}
