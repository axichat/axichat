// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_exclude.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_completion_checkbox.dart';
import 'package:axichat/src/calendar/view/tasks/task_deadline_badge.dart';
import 'package:axichat/src/calendar/view/tasks/task_tile_surface.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

class CalendarTaskListTile extends StatelessWidget {
  const CalendarTaskListTile({
    super.key,
    required this.task,
    this.scheduleLabel,
    this.metadata,
    this.trailing,
    this.onToggleCompletion,
    this.fillWidth = true,
    this.compact = false,
  });

  final CalendarTask task;
  final String? scheduleLabel;
  final Widget? metadata;
  final Widget? trailing;
  final ValueChanged<bool>? onToggleCompletion;
  final bool fillWidth;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final verticalGap = spacing.xs;
    return Padding(
      padding: compact
          ? EdgeInsets.symmetric(horizontal: spacing.s, vertical: spacing.xs)
          : EdgeInsets.fromLTRB(spacing.m, spacing.s, spacing.s, spacing.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: fillWidth ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Flexible(
                fit: fillWidth ? FlexFit.tight : FlexFit.loose,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style:
                          (compact
                                  ? context.textTheme.small.strong
                                  : context.textTheme.label.strong)
                              .copyWith(
                                color: task.isCompleted
                                    ? calendarPrimaryColor
                                    : calendarTitleColor,
                                decoration: task.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                    ),
                    if (scheduleLabel != null) ...[
                      SizedBox(height: spacing.xs),
                      Text(
                        scheduleLabel!,
                        style: context.textTheme.labelSm.copyWith(
                          color: task.isCompleted
                              ? calendarPrimaryColor
                              : calendarSubtitleColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: spacing.xs),
              if (trailing != null) ...[
                CalendarDragExclude(child: trailing!),
                SizedBox(width: spacing.xs),
              ],
              CalendarDragExclude(
                child: CalendarCompletionCheckbox(
                  value: task.isCompleted,
                  onChanged: onToggleCompletion,
                ),
              ),
            ],
          ),
          if (metadata != null) ...[SizedBox(height: verticalGap), metadata!],
          if (task.description?.isNotEmpty == true) ...[
            SizedBox(height: verticalGap),
            Text(
              task.description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.label.copyWith(
                color: calendarSubtitleColor,
              ),
            ),
          ],
          if (task.hasChecklist) ...[
            SizedBox(height: verticalGap),
            TaskChecklistProgressBar(
              progress: task.checklistProgress,
              activeColor: colors.primary,
              backgroundColor: colors.muted.withValues(alpha: 0.2),
            ),
          ],
          if (task.deadline != null) ...[
            SizedBox(height: compact ? spacing.xs : spacing.m),
            TaskDeadlineBadge(deadline: task.deadline!),
          ],
          if (task.location?.isNotEmpty == true) ...[
            SizedBox(height: verticalGap),
            CalendarTaskLocation(location: task.location!),
          ],
        ],
      ),
    );
  }
}

class CalendarTaskLocation extends StatelessWidget {
  const CalendarTaskLocation({super.key, required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
              child: Icon(
                Icons.location_on_outlined,
                size: context.sizing.inputSuffixIconSize,
                color: calendarSubtitleColor,
              ),
            ),
          ),
          TextSpan(text: location),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.textTheme.label.copyWith(color: calendarSubtitleColor),
    );
  }
}

class CalendarTaskListTileSurface extends StatelessWidget {
  const CalendarTaskListTileSurface({
    super.key,
    required this.task,
    required this.decoration,
    required this.leadingStripeColor,
    required this.compact,
    this.metadata,
    this.trailing,
    this.onToggleCompletion,
    this.onTap,
  });

  final CalendarTask task;
  final BoxDecoration decoration;
  final Color leadingStripeColor;
  final bool compact;
  final Widget? metadata;
  final Widget? trailing;
  final ValueChanged<bool>? onToggleCompletion;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget tile = CalendarTaskListTile(
      task: task,
      metadata: metadata,
      trailing: trailing,
      onToggleCompletion: onToggleCompletion,
      compact: compact,
    );
    return TaskTileSurface(
      margin: EdgeInsets.only(
        bottom: compact ? context.spacing.xs : context.spacing.s,
      ),
      decoration: decoration,
      leadingStripeColor: leadingStripeColor,
      leadingStripeWidth: context.sizing.calendarMonthActivitySize,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.only(left: context.spacing.xs),
        child: tile,
      ),
    );
  }
}
