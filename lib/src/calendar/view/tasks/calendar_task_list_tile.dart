// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_exclude.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_completion_checkbox.dart';
import 'package:axichat/src/calendar/view/tasks/task_deadline_badge.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_title_validation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CalendarTaskListTile extends StatelessWidget {
  const CalendarTaskListTile({
    super.key,
    required this.task,
    this.scheduleLabel,
    this.metadata,
    this.trailing,
    this.onToggleCompletion,
    this.onTitleSubmitted,
    this.fillWidth = true,
    this.compact = false,
  });

  final CalendarTask task;
  final String? scheduleLabel;
  final Widget? metadata;
  final Widget? trailing;
  final ValueChanged<bool>? onToggleCompletion;
  final ValueChanged<String>? onTitleSubmitted;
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
                    _CalendarTaskTitle(
                      task: task,
                      onSubmitted: onTitleSubmitted,
                      compact: compact,
                    ),
                    if (scheduleLabel != null) ...[
                      SizedBox(
                        height: compact
                            ? spacing.xxs
                            : context.borderSide.width,
                      ),
                      Text(
                        scheduleLabel!,
                        style: context.textTheme.labelSm.copyWith(
                          color: task.isCompleted
                              ? calendarPrimaryColor
                              : calendarSubtitleColor,
                          letterSpacing: 0.1,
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
              task.description!.length > 50
                  ? '${task.description!.substring(0, 50)}...'
                  : task.description!,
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
            Row(
              mainAxisSize: fillWidth ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Text('📍', style: context.textTheme.label),
                Flexible(
                  fit: fillWidth ? FlexFit.tight : FlexFit.loose,
                  child: Text(
                    task.location!,
                    style: context.textTheme.label.copyWith(
                      color: calendarSubtitleColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CalendarTaskTitle extends StatelessWidget {
  const _CalendarTaskTitle({
    required this.task,
    required this.onSubmitted,
    required this.compact,
  });

  final CalendarTask task;
  final ValueChanged<String>? onSubmitted;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (onSubmitted case final callback?) {
      return _EditableCalendarTaskTitle(
        task: task,
        onSubmitted: callback,
        compact: compact,
      );
    }
    return Text(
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
    );
  }
}

class _EditableCalendarTaskTitle extends StatefulWidget {
  const _EditableCalendarTaskTitle({
    required this.task,
    required this.onSubmitted,
    required this.compact,
  });

  final CalendarTask task;
  final ValueChanged<String> onSubmitted;
  final bool compact;

  @override
  State<_EditableCalendarTaskTitle> createState() =>
      _EditableCalendarTaskTitleState();
}

class _EditableCalendarTaskTitleState
    extends State<_EditableCalendarTaskTitle> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.task.title,
  );
  late final FocusNode _focusNode = FocusNode(
    debugLabel: 'calendar-task-inline-title-${widget.task.id}',
  )..addListener(_handleFocusChanged);
  late String _focusBaseline = widget.task.title;

  @override
  void didUpdateWidget(covariant _EditableCalendarTaskTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && _controller.text != widget.task.title) {
      _replaceText(widget.task.title);
      _focusBaseline = widget.task.title;
    }
  }

  void _handleFocusChanged() {
    if (_focusNode.hasFocus) {
      _focusBaseline = _controller.text;
      return;
    }
    _commit();
  }

  void _commit() {
    final String title = _controller.text.trim();
    if (title.isEmpty ||
        title == _focusBaseline.trim() ||
        title == widget.task.title) {
      _replaceText(widget.task.title);
      _focusBaseline = widget.task.title;
      return;
    }
    _replaceText(title);
    _focusBaseline = title;
    widget.onSubmitted(title);
  }

  void _cancel() {
    _replaceText(widget.task.title);
    _focusBaseline = widget.task.title;
    _focusNode.unfocus();
  }

  void _replaceText(String value) {
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CalendarDragExclude(
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
        child: TaskTextField(
          key: ValueKey<String>('calendar-task-title-input-${widget.task.id}'),
          controller: _controller,
          focusNode: _focusNode,
          maxLines: 1,
          textInputAction: TextInputAction.done,
          inputFormatters: [TaskTitleValidation.inputFormatter],
          contentPadding: EdgeInsets.zero,
          variant: AxiInputVariant.plain,
          textStyle:
              (widget.compact
                      ? context.textTheme.small.strong
                      : context.textTheme.label.strong)
                  .copyWith(
                    color: widget.task.isCompleted
                        ? calendarPrimaryColor
                        : calendarTitleColor,
                    decoration: widget.task.isCompleted
                        ? TextDecoration.lineThrough
                        : null,
                  ),
          onSubmitted: (_) => _focusNode.unfocus(),
        ),
      ),
    );
  }
}
