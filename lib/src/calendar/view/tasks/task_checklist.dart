// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_completion_checkbox.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_tile_surface.dart';

class TaskChecklist extends StatefulWidget {
  const TaskChecklist({
    super.key,
    required this.controller,
    this.label,
    this.headerSize = TaskSectionLabelSize.medium,
    this.showDivider = true,
    this.showHeader = true,
    this.inputVariant = AxiInputVariant.ghost,
    this.enabled = true,
  });

  final TaskChecklistController controller;
  final String? label;
  final TaskSectionLabelSize headerSize;
  final bool showDivider;
  final bool showHeader;
  final AxiInputVariant inputVariant;
  final bool enabled;

  @override
  State<TaskChecklist> createState() => _TaskChecklistState();
}

class _TaskChecklistState extends State<TaskChecklist> {
  final TextEditingController _newItemController = TextEditingController();
  final FocusNode _newItemFocusNode = FocusNode(
    debugLabel: 'taskChecklistAddItem',
  );
  final Map<String, TextEditingController> _itemControllers = {};
  bool _syncingPendingEntry = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncControllers);
    _newItemController.addListener(_handlePendingEntryChanged);
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant TaskChecklist oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncControllers);
      widget.controller.addListener(_syncControllers);
      _syncControllers();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncControllers);
    _newItemController.removeListener(_handlePendingEntryChanged);
    _newItemController.dispose();
    _newItemFocusNode.dispose();
    for (final controller in _itemControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncControllers() {
    final Set<String> activeIds = widget.controller.items
        .map((item) => item.id)
        .toSet();
    final List<String> staleIds = _itemControllers.keys
        .where((id) => !activeIds.contains(id))
        .toList(growable: false);
    for (final id in staleIds) {
      _itemControllers.remove(id)?.dispose();
    }
    for (final item in widget.controller.items) {
      final existing = _itemControllers[item.id];
      if (existing == null) {
        _itemControllers[item.id] = TextEditingController(text: item.label);
      } else if (existing.text != item.label) {
        existing.value = TextEditingValue(
          text: item.label,
          selection: TextSelection.collapsed(offset: item.label.length),
        );
      }
    }
    final pendingEntry = widget.controller.pendingEntry;
    if (_newItemController.text != pendingEntry) {
      _syncingPendingEntry = true;
      _newItemController.value = TextEditingValue(
        text: pendingEntry,
        selection: TextSelection.collapsed(offset: pendingEntry.length),
      );
      _syncingPendingEntry = false;
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _handlePendingEntryChanged() {
    if (_syncingPendingEntry || !widget.enabled) {
      return;
    }
    widget.controller.setPendingEntry(_newItemController.text);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final items = widget.controller.items;
        final int total = items.length;
        final int completed = widget.controller.completedCount;
        final double progress = widget.controller.progress;

        final colors = context.colorScheme;
        final textTheme = context.textTheme;

        final Widget content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showDivider) const TaskSectionDivider(),
            if (widget.showHeader)
              TaskSectionHeader(
                title: widget.label ?? context.l10n.calendarChecklistTitle,
                size: widget.headerSize,
                trailing: total > 0
                    ? Text('$completed / $total', style: textTheme.muted)
                    : null,
              ),
            if (items.isNotEmpty) ...[
              SizedBox(height: context.spacing.xxs),
              TaskChecklistProgressBar(
                progress: progress,
                activeColor: colors.primary,
                backgroundColor: colors.border.withValues(alpha: 0.55),
              ),
            ],
            AnimatedSize(
              duration: baseAnimationDuration,
              curve: Curves.easeInOut,
              child: AnimatedSwitcher(
                duration: baseAnimationDuration,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => SizeTransition(
                  sizeFactor: animation,
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: items.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: EdgeInsets.only(
                          top: context.spacing.s,
                          bottom: context.spacing.xxs,
                        ),
                        child: ReorderableListView.builder(
                          key: const ValueKey('task-checklist-items'),
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          onReorderItem: (from, to) {
                            if (widget.enabled) {
                              widget.controller.reorder(from, to);
                            }
                          },
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return _ChecklistItemRow(
                              key: ValueKey(item.id),
                              item: item,
                              controller: _itemControllers[item.id]!,
                              index: index,
                              enabled: widget.enabled,
                              onChanged: (value) {
                                if (widget.enabled) {
                                  widget.controller.toggleItem(item.id, value);
                                }
                              },
                              onLabelChanged: (value) {
                                if (widget.enabled) {
                                  widget.controller.updateLabel(item.id, value);
                                }
                              },
                              onRemove: () {
                                if (widget.enabled) {
                                  widget.controller.removeItem(item.id);
                                }
                              },
                              inputVariant: widget.inputVariant,
                              orderActions: !widget.enabled
                                  ? const []
                                  : taskListReorderActions(
                                      context: context,
                                      listKey: widget.controller,
                                      taskIds: [
                                        for (final item in items) item.id,
                                      ],
                                      taskId: item.id,
                                      onReorder: (from, to) {
                                        if (widget.enabled) {
                                          widget.controller.reorder(from, to);
                                        }
                                      },
                                    ),
                            );
                          },
                        ),
                      ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: context.spacing.xxs),
              child: _ChecklistAddField(
                enabled: widget.enabled,
                controller: _newItemController,
                placeholder: context.designMode.isRefined
                    ? context.l10n.calendarChecklistAddHint
                    : context.l10n.calendarAddChecklistItem,
                focusNode: _newItemFocusNode,
                inputVariant: context.designMode.isRefined
                    ? AxiInputVariant.outlined
                    : widget.inputVariant,
                onSubmitted: () {
                  if (!widget.enabled) return;
                  widget.controller.commitPendingEntry();
                  _newItemFocusNode.requestFocus();
                },
              ),
            ),
          ],
        );
        return content;
      },
    );
  }
}

class TaskChecklistProgressBar extends StatefulWidget {
  const TaskChecklistProgressBar({
    super.key,
    required this.progress,
    required this.activeColor,
    required this.backgroundColor,
  });

  final double progress;
  final Color activeColor;
  final Color backgroundColor;

  @override
  State<TaskChecklistProgressBar> createState() =>
      _TaskChecklistProgressBarState();
}

class _TaskChecklistProgressBarState extends State<TaskChecklistProgressBar> {
  late double _previousProgress;
  late double _targetProgress;

  @override
  void initState() {
    super.initState();
    _targetProgress = widget.progress.clamp(0.0, 1.0);
    _previousProgress = _targetProgress;
  }

  @override
  void didUpdateWidget(covariant TaskChecklistProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _previousProgress = _targetProgress;
    _targetProgress = widget.progress.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      duration: baseAnimationDuration,
      tween: Tween<double>(begin: _previousProgress, end: _targetProgress),
      builder: (context, value, _) {
        final borderRadius = context.radius;
        final colors = context.colorScheme;
        const double trackMix = 0.08;
        final Color trackColor = Color.lerp(
          widget.backgroundColor,
          colors.foreground,
          trackMix,
        )!;
        final double barHeight = context.sizing.progressIndicatorBarHeight;
        return ShadProgress(
          value: value,
          minHeight: barHeight,
          backgroundColor: trackColor,
          color: widget.activeColor,
          borderRadius: borderRadius,
          innerBorderRadius: borderRadius,
        );
      },
    );
  }
}

class _ChecklistItemRow extends StatelessWidget {
  const _ChecklistItemRow({
    super.key,
    required this.item,
    required this.controller,
    required this.index,
    required this.onChanged,
    required this.onLabelChanged,
    required this.onRemove,
    required this.inputVariant,
    required this.orderActions,
    required this.enabled,
  });

  final TaskChecklistItem item;
  final TextEditingController controller;
  final int index;
  final ValueChanged<bool> onChanged;
  final ValueChanged<String> onLabelChanged;
  final VoidCallback onRemove;
  final AxiInputVariant inputVariant;
  final List<AxiMenuAction> orderActions;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final double iconSize = context.sizing.inputSuffixIconSize;
    final double buttonSize = context.sizing.inputSuffixButtonSize;
    final double tapTargetSize = context.sizing.compactControlTapTarget;
    final double cornerRadius = context.radii.container;
    return Padding(
      key: key,
      padding: EdgeInsets.symmetric(vertical: context.spacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AxiActionContextMenuRegion(
            actions: enabled ? orderActions : const [],
            child: CalendarCompletionCheckbox(
              value: item.isCompleted,
              onChanged: enabled ? onChanged : null,
              size: iconSize,
            ),
          ),
          SizedBox(width: context.spacing.xxs),
          Expanded(
            child: _ChecklistTextInput(
              controller: controller,
              onChanged: onLabelChanged,
              placeholder: context.l10n.calendarChecklistItem,
              variant: inputVariant,
              readOnly: !enabled,
            ),
          ),
          SizedBox(width: context.spacing.s),
          if (enabled) ...[
            TaskListReorderHandle(index: index, requiresLongPress: false),
            SizedBox(width: context.spacing.s),
          ],
          AxiIconButton(
            iconData: Icons.close,
            iconSize: iconSize,
            buttonSize: buttonSize,
            tapTargetSize: tapTargetSize,
            backgroundColor: colors.muted.withValues(alpha: 0.08),
            borderColor: Colors.transparent,
            borderWidth: context.borderSide.width * 0,
            color: colors.mutedForeground,
            cornerRadius: cornerRadius,
            semanticLabel: context.l10n.calendarRemoveItem,
            tooltip: context.l10n.calendarRemoveItem,
            onPressed: enabled ? onRemove : null,
          ),
        ],
      ),
    );
  }
}

class _ChecklistAddField extends StatelessWidget {
  const _ChecklistAddField({
    required this.controller,
    required this.placeholder,
    required this.focusNode,
    required this.inputVariant,
    required this.onSubmitted,
    required this.enabled,
  });

  final TextEditingController controller;
  final String placeholder;
  final FocusNode focusNode;
  final AxiInputVariant inputVariant;
  final VoidCallback onSubmitted;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final double iconSize = context.sizing.inputSuffixIconSize;
    final double buttonSize = context.sizing.compactControlSize;
    return Row(
      children: [
        AxiIconButton.ghost(
          iconData: Icons.add,
          iconSize: iconSize,
          buttonSize: buttonSize,
          tapTargetSize: context.sizing.compactControlTapTarget,
          color: colors.primary,
          cornerRadius: context.radii.squircle,
          semanticLabel: context.l10n.calendarAddChecklistItem,
          tooltip: context.l10n.calendarAddChecklistItem,
          onPressed: enabled ? onSubmitted : null,
        ),
        SizedBox(width: context.spacing.s),
        Expanded(
          child: _ChecklistTextInput(
            controller: controller,
            focusNode: focusNode,
            onSubmitted: enabled ? (_) => onSubmitted() : null,
            readOnly: !enabled,
            textInputAction: TextInputAction.done,
            placeholder: placeholder,
            variant: inputVariant,
          ),
        ),
      ],
    );
  }
}

class _ChecklistTextInput extends StatelessWidget {
  const _ChecklistTextInput({
    required this.controller,
    required this.placeholder,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.variant = AxiInputVariant.ghost,
    this.readOnly = false,
  });

  final TextEditingController controller;
  final String placeholder;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final AxiInputVariant variant;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return AxiTextInput(
      semanticsLabel: placeholder,
      controller: controller,
      readOnly: readOnly,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.text,
      textInputAction: textInputAction ?? TextInputAction.done,
      placeholder: Text(placeholder),
      style: context.designMode.isRefined ? context.textTheme.fieldInput : null,
      variant: variant,
      padding: context.designMode.isRefined || variant == AxiInputVariant.ghost
          ? EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            )
          : null,
    );
  }
}
