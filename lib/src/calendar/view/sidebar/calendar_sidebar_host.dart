// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/sidebar/task_sidebar.dart';

class CalendarSidebarHost<B extends BaseCalendarBloc> extends StatelessWidget {
  const CalendarSidebarHost({
    super.key,
    required this.sidebarKey,
    required this.onDragSessionStarted,
    required this.onDragSessionEnded,
    required this.onDragGlobalPositionChanged,
    required this.onDragPayloadConsumed,
    required this.onNonGridDragRegionHoverChanged,
    required this.taskClipboardController,
    required this.meetingSchedulingEnabled,
    required this.onFocusTask,
  });

  final GlobalKey<TaskSidebarState<B>> sidebarKey;
  final VoidCallback onDragSessionStarted;
  final VoidCallback onDragSessionEnded;
  final ValueChanged<Offset> onDragGlobalPositionChanged;
  final ValueChanged<CalendarDragPayload> onDragPayloadConsumed;
  final ValueChanged<bool> onNonGridDragRegionHoverChanged;
  final CalendarTaskClipboardController taskClipboardController;
  final bool meetingSchedulingEnabled;
  final ValueChanged<CalendarTask> onFocusTask;

  @override
  Widget build(BuildContext context) {
    return TaskSidebar<B>(
      key: sidebarKey,
      onDragSessionStarted: onDragSessionStarted,
      onDragSessionEnded: onDragSessionEnded,
      onDragGlobalPositionChanged: onDragGlobalPositionChanged,
      onDragPayloadConsumed: onDragPayloadConsumed,
      onNonGridDragRegionHoverChanged: onNonGridDragRegionHoverChanged,
      taskClipboardController: taskClipboardController,
      meetingSchedulingEnabled: meetingSchedulingEnabled,
      onFocusTask: onFocusTask,
    );
  }
}
