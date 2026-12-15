// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/sidebar/task_sidebar.dart';

class CalendarSidebarHost<B extends BaseCalendarBloc> extends StatelessWidget {
  const CalendarSidebarHost({
    super.key,
    required this.sidebarKey,
    this.onOpenMeetings,
    required this.onDragSessionStarted,
    required this.onDragSessionEnded,
    required this.onDragGlobalPositionChanged,
    required this.onDragPayloadConsumed,
    required this.onNonGridDragRegionHoverChanged,
    required this.taskClipboardController,
    required this.onFocusTask,
    required this.onEditTask,
  });

  final GlobalKey<TaskSidebarState<B>> sidebarKey;
  final VoidCallback? onOpenMeetings;
  final VoidCallback onDragSessionStarted;
  final VoidCallback onDragSessionEnded;
  final ValueChanged<Offset> onDragGlobalPositionChanged;
  final ValueChanged<CalendarDragPayload> onDragPayloadConsumed;
  final ValueChanged<bool> onNonGridDragRegionHoverChanged;
  final CalendarTaskClipboardController taskClipboardController;
  final ValueChanged<CalendarTask> onFocusTask;
  final VoidCallback onEditTask;

  @override
  Widget build(BuildContext context) {
    return TaskSidebar<B>(
      key: sidebarKey,
      onOpenMeetings: onOpenMeetings,
      onDragSessionStarted: onDragSessionStarted,
      onDragSessionEnded: onDragSessionEnded,
      onDragGlobalPositionChanged: onDragGlobalPositionChanged,
      onDragPayloadConsumed: onDragPayloadConsumed,
      onNonGridDragRegionHoverChanged: onNonGridDragRegionHoverChanged,
      taskClipboardController: taskClipboardController,
      onFocusTask: onFocusTask,
      onEditTask: onEditTask,
    );
  }
}
