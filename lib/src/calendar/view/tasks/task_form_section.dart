// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/view/tasks/location_autocomplete.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/priority_checkbox_tile.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_field_character_hint.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

enum TaskSectionLabelSize { small, medium, large }

class TaskFormSection extends StatelessWidget {
  const TaskFormSection({
    super.key,
    required this.label,
    required this.child,
    this.trailing,
  });

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Divider(
        color: context.borderSide.color,
        thickness: context.borderSide.width,
        height: context.borderSide.width,
      ),
      Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        ),
        child: Row(
          children: [
            Expanded(
              child: AxiSelectionArea(
                child: Text(
                  context.designMode.isRefined ? label : label.toUpperCase(),
                  style: context.designMode.isRefined
                      ? context.textTheme.sectionTitle
                      : context.textTheme.sectionLabelM,
                ),
              ),
            ),
            if (trailing != null) ...[
              SizedBox(width: context.spacing.s),
              trailing!,
            ],
          ],
        ),
      ),
      Padding(
        padding: EdgeInsets.only(
          left: context.spacing.m,
          right: context.spacing.m,
          bottom: context.spacing.m,
        ),
        child: child,
      ),
    ],
  );
}

class CalendarTaskPasteSheet extends StatefulWidget {
  const CalendarTaskPasteSheet({
    super.key,
    required this.taskTitle,
    required this.initialValue,
  });

  final String taskTitle;
  final DateTime initialValue;

  @override
  State<CalendarTaskPasteSheet> createState() => _CalendarTaskPasteSheetState();
}

class _CalendarTaskPasteSheetState extends State<CalendarTaskPasteSheet> {
  final FocusNode _scheduleFocus = FocusNode(debugLabel: 'Paste task schedule');
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialValue;
    _scheduleFocus.requestFocus();
  }

  @override
  void dispose() {
    _scheduleFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AxiSheetScaffold.scroll(
    header: AxiSheetHeader(
      title: Text(context.l10n.calendarPasteTask),
      onClose: () => Navigator.of(context).maybePop(),
    ),
    footer: AxiSheetActions(
      children: [
        Expanded(
          child: AxiModalDismissRegion(
            child: TaskSecondaryButton(
              label: context.l10n.commonCancel,
              onPressed: () => closeSheetWithKeyboardDismiss(
                context,
                () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ),
        Expanded(
          child: TaskPrimaryButton(
            label: context.l10n.calendarPasteTask,
            onPressed: () => Navigator.of(context).pop(_selected),
          ),
        ),
      ],
    ),
    children: [
      Text(widget.taskTitle, style: context.textTheme.small),
      TaskSectionHeader(title: context.l10n.calendarScheduleLabel),
      CalendarDateTimeField(
        focusNode: _scheduleFocus,
        value: _selected,
        placeholder: context.l10n.calendarScheduleLabel,
        showStatusColors: false,
        allowClear: false,
        onChanged: (value) {
          if (value != null) setState(() => _selected = value);
        },
      ),
    ],
  );
}

class TaskSectionHeader extends StatelessWidget {
  const TaskSectionHeader({
    super.key,
    required this.title,
    this.padding = EdgeInsets.zero,
    this.size = TaskSectionLabelSize.medium,
    this.trailing,
    this.leading,
    this.uppercase = true,
  });

  final String title;
  final EdgeInsetsGeometry padding;
  final TaskSectionLabelSize size;
  final Widget? trailing;
  final Widget? leading;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = context.designMode.isRefined
        ? (size == TaskSectionLabelSize.small
              ? context.textTheme.fieldLabel
              : context.textTheme.sectionTitle)
        : switch (size) {
            TaskSectionLabelSize.small => context.textTheme.labelSm.strong,
            TaskSectionLabelSize.large => context.textTheme.sectionLabelLg,
            TaskSectionLabelSize.medium => context.textTheme.sectionLabelM,
          };
    final String displayTitle = uppercase && !context.designMode.isRefined
        ? title.toUpperCase()
        : title;

    return Padding(
      padding: padding,
      child: OverflowBar(
        alignment: MainAxisAlignment.start,
        spacing: context.spacing.s,
        overflowSpacing: context.spacing.s,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                leading!,
                SizedBox(width: context.spacing.xxs),
              ],
              Flexible(
                child: AxiSelectionArea(
                  child: Text(displayTitle, style: style),
                ),
              ),
            ],
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class TaskSectionExpander extends StatelessWidget {
  const TaskSectionExpander({
    super.key,
    required this.title,
    required this.isExpanded,
    required this.onToggle,
    required this.child,
    this.badge,
    this.headerSize = TaskSectionLabelSize.medium,
    this.uppercase = true,
    this.enabled = true,
    this.collapsedHint,
    this.maintainState = false,
  });

  final String title;
  final bool isExpanded;
  final VoidCallback onToggle;
  final Widget child;
  final Widget? badge;
  final TaskSectionLabelSize headerSize;
  final bool uppercase;
  final bool enabled;
  final Widget? collapsedHint;
  final bool maintainState;

  @override
  Widget build(BuildContext context) {
    final Widget trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (badge != null) ...[badge!, SizedBox(width: context.spacing.xxs)],
      ],
    );
    final Widget leading = Icon(
      isExpanded ? Icons.expand_less : Icons.expand_more,
      size: context.spacing.m,
      color: calendarSubtitleColor,
    );
    final Widget header = context.designMode.isRefined
        ? AxiDisclosureButton(
            label: title,
            expanded: isExpanded,
            onPressed: enabled ? onToggle : null,
            trailing: badge,
          )
        : AxiPlainHeaderButton(
            onPressed: enabled ? onToggle : null,
            padding: EdgeInsets.symmetric(vertical: context.spacing.xxs),
            child: SizedBox(
              width: double.infinity,
              child: TaskSectionHeader(
                title: title,
                size: headerSize,
                uppercase: uppercase,
                leading: leading,
                trailing: trailing,
              ),
            ),
          );
    final Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (maintainState || isExpanded)
          Visibility(
            visible: isExpanded,
            maintainState: maintainState,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: context.spacing.s),
                IgnorePointer(ignoring: !enabled, child: child),
              ],
            ),
          ),
        if (!isExpanded && collapsedHint != null) ...[
          SizedBox(height: context.spacing.s),
          collapsedHint!,
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        AxiAnimatedSize(
          duration: baseAnimationDuration,
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: body,
        ),
      ],
    );
  }
}

class TaskSectionDivider extends StatelessWidget {
  const TaskSectionDivider({super.key, this.verticalPadding, this.color});

  final double? verticalPadding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final double resolvedPadding = verticalPadding ?? context.spacing.m;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: resolvedPadding),
      child: Container(
        height: context.borderSide.width,
        decoration: BoxDecoration(
          color: (color ?? calendarBorderColor).withValues(alpha: 0.45),
          borderRadius: context.radius,
        ),
      ),
    );
  }
}

class TaskPriorityToggles extends StatelessWidget {
  const TaskPriorityToggles({
    super.key,
    required this.isImportant,
    required this.isUrgent,
    this.onImportantChanged,
    this.onUrgentChanged,
    this.isImportantIndeterminate = false,
    this.isUrgentIndeterminate = false,
    this.spacing,
  });

  final bool isImportant;
  final bool isUrgent;
  final bool isImportantIndeterminate;
  final bool isUrgentIndeterminate;
  final ValueChanged<bool>? onImportantChanged;
  final ValueChanged<bool>? onUrgentChanged;
  final double? spacing;

  @override
  Widget build(BuildContext context) {
    final double resolvedSpacing = spacing ?? context.spacing.m;

    return Row(
      children: [
        Expanded(
          child: PriorityCheckboxTile(
            label: context.l10n.calendarImportant,
            value: isImportant,
            color: calendarSuccessColor,
            isIndeterminate: isImportantIndeterminate,
            onChanged: onImportantChanged,
          ),
        ),
        SizedBox(width: resolvedSpacing),
        Expanded(
          child: PriorityCheckboxTile(
            label: context.l10n.calendarUrgent,
            value: isUrgent,
            color: calendarWarningColor,
            isIndeterminate: isUrgentIndeterminate,
            onChanged: onUrgentChanged,
          ),
        ),
      ],
    );
  }
}

class TaskCompletionToggle extends StatelessWidget {
  const TaskCompletionToggle({
    super.key,
    required this.value,
    this.onChanged,
    this.isIndeterminate = false,
    this.enabled = true,
    this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool isIndeterminate;
  final bool enabled;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<bool>? effectiveOnChanged = enabled ? onChanged : null;
    return PriorityCheckboxTile(
      label:
          label ??
          (context.designMode.isRefined
              ? context.l10n.calendarCompletedLabel
              : context.l10n.calendarTaskMarkComplete),
      value: value,
      color: calendarPrimaryColor,
      isIndeterminate: isIndeterminate,
      highlightWhenActive: false,
      onChanged: effectiveOnChanged,
    );
  }
}

class TaskTextFormField extends StatefulWidget {
  const TaskTextFormField({
    super.key,
    required this.controller,
    this.focusNode,
    this.labelText,
    this.labelStyle,
    this.hintText,
    this.hintStyle,
    this.minLines = 1,
    this.maxLines = 1,
    this.textInputAction,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.onChanged,
    this.onFieldSubmitted,
    this.onSaved,
    this.validator,
    this.autovalidateMode,
    this.contentPadding,
    this.trailingAction,
    this.variant = AxiInputVariant.ghost,
    this.textStyle,
    this.errorText,
    this.errorStyle,
    this.groupId,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? labelText;
  final TextStyle? labelStyle;
  final String? hintText;
  final TextStyle? hintStyle;
  final int minLines;
  final int? maxLines;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldSetter<String>? onSaved;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;
  final EdgeInsetsGeometry? contentPadding;
  final Widget? trailingAction;
  final AxiInputVariant variant;
  final TextStyle? textStyle;
  final String? errorText;
  final TextStyle? errorStyle;
  final Object? groupId;

  @override
  State<TaskTextFormField> createState() => _TaskTextFormFieldState();
}

class _TaskTextFormFieldState extends State<TaskTextFormField> {
  final GlobalKey<FormFieldState<String>> _fieldKey =
      GlobalKey<FormFieldState<String>>();
  FocusNode? _internalFocusNode;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) _internalFocusNode = FocusNode();
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(covariant TaskTextFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode == null) _internalFocusNode ??= FocusNode();
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.addListener(_handleControllerChanged);
      _handleControllerChanged();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _handleControllerChanged() {
    final field = _fieldKey.currentState;
    if (field != null && field.value != widget.controller.text) {
      field.didChange(widget.controller.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AxiFormField<String>(
      key: _fieldKey,
      focusNode: _focusNode,
      initialValue: widget.controller.text,
      validator: widget.validator,
      onSaved: widget.onSaved,
      autovalidateMode: widget.autovalidateMode,
      enabled: widget.enabled,
      builder: (state) {
        final String? errorText = widget.errorText ?? state.errorText;
        return TaskTextField(
          controller: widget.controller,
          focusNode: _focusNode,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          keyboardType: widget.keyboardType,
          textCapitalization: widget.textCapitalization,
          textInputAction: widget.textInputAction,
          autofocus: widget.autofocus,
          onChanged: (value) {
            state.didChange(value);
            widget.onChanged?.call(value);
          },
          onSubmitted: widget.onFieldSubmitted,
          textStyle: widget.textStyle,
          labelText: widget.labelText,
          labelStyle: widget.labelStyle,
          hintText: widget.hintText,
          hintStyle: widget.hintStyle,
          contentPadding: widget.contentPadding,
          trailingAction: widget.trailingAction,
          variant: widget.variant,
          errorText: errorText,
          errorStyle: widget.errorStyle,
          groupId: widget.groupId,
        );
      },
    );
  }
}

class TaskTitleField extends StatelessWidget {
  const TaskTitleField({
    super.key,
    required this.controller,
    this.focusNode,
    this.hintText = '',
    this.labelText,
    this.textInputAction,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.validator,
    this.autovalidateMode,
    this.onChanged,
    this.onSubmitted,
    this.errorText,
    this.errorStyle,
    this.variant,
    this.contentPadding,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final String? labelText;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final String? errorText;
  final TextStyle? errorStyle;
  final AxiInputVariant? variant;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final String resolvedHint =
        context.designMode.isRefined && labelText != null && hintText.isEmpty
        ? ''
        : hintText.isEmpty
        ? context.l10n.calendarTaskTitleHint
        : hintText;
    return TaskTextFormField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      labelText: labelText,
      hintText: resolvedHint,
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.text,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: textInputAction ?? TextInputAction.done,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      enabled: enabled,
      readOnly: readOnly,
      validator: validator,
      autovalidateMode: autovalidateMode,
      errorText: errorText,
      errorStyle: errorStyle,
      variant:
          variant ??
          (context.designMode.isRefined
              ? AxiInputVariant.outlined
              : AxiInputVariant.ghost),
      contentPadding: contentPadding,
    );
  }
}

class TaskToolbarButton extends StatelessWidget {
  const TaskToolbarButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bool allowPress = enabled && onPressed != null;
    return AxiButton.outline(
      onPressed: allowPress ? onPressed : null,
      leading: icon == null
          ? null
          : Icon(icon, size: context.sizing.menuItemIconSize),
      child: Text(label),
    );
  }
}

class TaskGhostIconButton extends StatelessWidget {
  const TaskGhostIconButton({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String semanticLabel;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = AxiIconButton.ghost(
      iconData: icon,
      iconSize: context.sizing.menuItemIconSize,
      buttonSize: context.sizing.buttonHeightRegular,
      tapTargetSize: context.sizing.iconButtonTapTarget,
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      tooltip: tooltip,
    );
    return button;
  }
}

class TaskScheduleSection extends StatelessWidget {
  const TaskScheduleSection({
    super.key,
    required this.start,
    required this.end,
    required this.onStartChanged,
    required this.onEndChanged,
    this.title = 'Schedule',
    this.spacing,
    this.padding = EdgeInsets.zero,
    this.headerSize = TaskSectionLabelSize.medium,
    this.headerTrailing,
    this.showHeader = true,
    this.startLabel,
    this.endLabel,
    this.startPlaceholder,
    this.endPlaceholder,
    this.showTimeSelectors = true,
    this.minDate,
    this.maxDate,
    this.onClear,
    this.enabled = true,
    this.startFocusNode,
    this.endFocusNode,
    this.allowClear = true,
    this.floating = false,
  });

  final DateTime? start;
  final DateTime? end;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final String title;
  final double? spacing;
  final EdgeInsetsGeometry padding;
  final TaskSectionLabelSize headerSize;
  final Widget? headerTrailing;
  final bool showHeader;
  final String? startLabel;
  final String? endLabel;
  final String? startPlaceholder;
  final String? endPlaceholder;
  final bool showTimeSelectors;
  final DateTime? minDate;
  final DateTime? maxDate;
  final VoidCallback? onClear;
  final bool enabled;
  final FocusNode? startFocusNode;
  final FocusNode? endFocusNode;
  final bool allowClear;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inputZone = CalendarDateInputClock.of(context);
    final double resolvedSpacing = spacing ?? context.spacing.s;
    final bool hasSelection = start != null || end != null;
    final VoidCallback? clearHandler = enabled && allowClear && hasSelection
        ? onClear ??
              () {
                onStartChanged(null);
                onEndChanged(null);
              }
        : null;
    final trailingChildren = <Widget>[];
    if (headerTrailing != null) {
      trailingChildren.add(headerTrailing!);
    }
    if (clearHandler != null) {
      if (trailingChildren.isNotEmpty) {
        trailingChildren.add(SizedBox(width: context.spacing.xs));
      }
      trailingChildren.add(
        AxiButton.ghost(
          onPressed: clearHandler,
          child: Text(context.l10n.commonClear),
        ),
      );
    }
    final Widget? effectiveTrailing = trailingChildren.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: trailingChildren);

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showHeader) ...[
            Row(
              children: [
                Expanded(
                  child: TaskSectionHeader(title: title, size: headerSize),
                ),
                if (effectiveTrailing != null) ...[
                  SizedBox(width: context.spacing.s),
                  effectiveTrailing,
                ],
              ],
            ),
            SizedBox(height: resolvedSpacing),
          ],
          ScheduleRangeFields(
            startValidator: floating || inputZone.followsDevice
                ? null
                : (value) =>
                      value != null && inputZone.resolveSlot(value) == null
                      ? l10n.calendarTimeZoneInvalidSlot
                      : null,
            startFocusNode: startFocusNode,
            endFocusNode: endFocusNode,
            allowClear: allowClear,
            start: start,
            end: end,
            onStartChanged: onStartChanged,
            onEndChanged: onEndChanged,
            startLabel: startLabel,
            endLabel: endLabel,
            startPlaceholder: startPlaceholder,
            endPlaceholder: endPlaceholder,
            showTimeSelectors: showTimeSelectors,
            minDate: minDate,
            maxDate: maxDate,
            enabled: enabled,
          ),
        ],
      ),
    );
  }
}

class TaskRecurrenceSection extends StatelessWidget {
  const TaskRecurrenceSection({
    super.key,
    required this.value,
    required this.onChanged,
    this.title = 'Repeat',
    this.spacing,
    this.padding = EdgeInsets.zero,
    this.headerSize = TaskSectionLabelSize.medium,
    this.headerTrailing,
    this.showHeader = true,
    this.enabled = true,
    this.fallbackWeekday,
    this.referenceStart,
    this.chipSpacing,
    this.chipRunSpacing,
    this.weekdaySpacing,
    this.advancedSectionSpacing,
    this.endSpacing,
    this.fieldGap,
    this.showAdvancedToggle = true,
    this.forceAdvanced = false,
    this.chipPadding,
    this.weekdayChipPadding,
    this.intervalSelectWidth,
    this.intervalController,
    this.countController,
    this.autovalidateMode = AutovalidateMode.onUserInteraction,
  });

  final RecurrenceFormValue value;
  final ValueChanged<RecurrenceFormValue> onChanged;
  final String title;
  final double? spacing;
  final EdgeInsetsGeometry padding;
  final TaskSectionLabelSize headerSize;
  final Widget? headerTrailing;
  final bool showHeader;
  final bool enabled;
  final int? fallbackWeekday;
  final DateTime? referenceStart;
  final double? chipSpacing;
  final double? chipRunSpacing;
  final double? weekdaySpacing;
  final double? advancedSectionSpacing;
  final double? endSpacing;
  final double? fieldGap;
  final bool showAdvancedToggle;
  final bool forceAdvanced;
  final EdgeInsets? chipPadding;
  final EdgeInsets? weekdayChipPadding;
  final double? intervalSelectWidth;
  final TextEditingController? intervalController;
  final TextEditingController? countController;
  final AutovalidateMode autovalidateMode;

  @override
  Widget build(BuildContext context) {
    final double resolvedSpacing = spacing ?? context.spacing.s;
    final EdgeInsets resolvedChipPadding =
        chipPadding ??
        EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        );
    final EdgeInsets resolvedWeekdayChipPadding =
        weekdayChipPadding ??
        EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        );

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showHeader) ...[
            TaskSectionHeader(
              title: title,
              size: headerSize,
              trailing: headerTrailing,
            ),
            SizedBox(height: resolvedSpacing),
          ],
          RecurrenceEditor(
            value: value,
            onChanged: onChanged,
            intervalController: intervalController,
            countController: countController,
            autovalidateMode: autovalidateMode,
            enabled: enabled,
            fallbackWeekday: fallbackWeekday,
            referenceStart: referenceStart,
            chipSpacing: chipSpacing ?? context.spacing.s,
            chipRunSpacing: chipRunSpacing ?? context.spacing.s,
            weekdaySpacing: weekdaySpacing ?? context.spacing.m,
            advancedSectionSpacing: advancedSectionSpacing ?? context.spacing.m,
            endSpacing: endSpacing ?? context.spacing.m,
            fieldGap: fieldGap ?? context.spacing.m,
            showAdvancedToggle: showAdvancedToggle,
            forceAdvanced: forceAdvanced,
            chipPadding: resolvedChipPadding,
            weekdayChipPadding: resolvedWeekdayChipPadding,
            intervalSelectWidth:
                intervalSelectWidth ?? calendarCompactDayColumnWidth,
          ),
        ],
      ),
    );
  }
}

@immutable
class TaskDateTimeToolbarField {
  const TaskDateTimeToolbarField({
    required this.onSelectDate,
    required this.onSelectTime,
    this.selectedDate,
    this.selectedTime,
    this.emptyDateLabel = '',
    this.emptyTimeLabel = '',
    this.dateIcon = Icons.calendar_today,
    this.timeIcon = Icons.schedule,
    this.dateLabelBuilder,
    this.timeLabelBuilder,
    this.enabled = true,
    this.showTimeButton = true,
  });

  final DateTime? selectedDate;
  final TimeOfDay? selectedTime;
  final VoidCallback onSelectDate;
  final VoidCallback onSelectTime;
  final String emptyDateLabel;
  final String emptyTimeLabel;
  final IconData dateIcon;
  final IconData timeIcon;
  final String Function(BuildContext context, DateTime date)? dateLabelBuilder;
  final String Function(BuildContext context, TimeOfDay time)? timeLabelBuilder;
  final bool enabled;
  final bool showTimeButton;

  String dateLabel(BuildContext context) {
    final DateTime? date = selectedDate;
    if (date == null) {
      return emptyDateLabel.isEmpty
          ? context.l10n.calendarPickDateLabel
          : emptyDateLabel;
    }
    if (dateLabelBuilder != null) {
      return dateLabelBuilder!(context, date);
    }
    final localizations = Localizations.of<MaterialLocalizations>(
      context,
      MaterialLocalizations,
    );
    if (localizations != null) {
      return localizations.formatMediumDate(date);
    }
    final twoDigitMonth = date.month.toString().padLeft(2, '0');
    final twoDigitDay = date.day.toString().padLeft(2, '0');
    return '$twoDigitMonth/$twoDigitDay/${date.year}';
  }

  String timeLabel(BuildContext context) {
    final TimeOfDay? time = selectedTime;
    if (time == null) {
      return emptyTimeLabel.isEmpty
          ? context.l10n.calendarPickTimeLabel
          : emptyTimeLabel;
    }
    if (timeLabelBuilder != null) {
      return timeLabelBuilder!(context, time);
    }
    final localizations = Localizations.of<MaterialLocalizations>(
      context,
      MaterialLocalizations,
    );
    final bool use24Hour =
        MediaQuery.maybeOf(context)?.alwaysUse24HourFormat ?? false;
    if (localizations != null) {
      return localizations.formatTimeOfDay(
        time,
        alwaysUse24HourFormat: use24Hour,
      );
    }
    return time.format(context);
  }
}

class TaskDateTimeToolbar extends StatelessWidget {
  const TaskDateTimeToolbar({
    super.key,
    required this.primaryField,
    this.secondaryField,
    this.onClear,
    this.padding = EdgeInsets.zero,
    this.gap,
    this.clearIcon = Icons.close,
    this.clearTooltip,
  });

  final TaskDateTimeToolbarField primaryField;
  final TaskDateTimeToolbarField? secondaryField;
  final VoidCallback? onClear;
  final EdgeInsetsGeometry padding;
  final double? gap;
  final IconData clearIcon;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    final double resolvedGap = gap ?? context.spacing.s;
    final children = <Widget>[
      Expanded(
        child: _TaskDateTimeToolbarFields(
          primaryField: primaryField,
          secondaryField: secondaryField,
          buttonGap: resolvedGap,
        ),
      ),
      if (onClear != null)
        TaskGhostIconButton(
          semanticLabel: clearTooltip ?? context.l10n.calendarClearSchedule,
          icon: clearIcon,
          tooltip: clearTooltip,
          onPressed: onClear!,
        ),
    ];

    return TaskFormActionsRow(
      padding: padding,
      gap: resolvedGap,
      children: children,
    );
  }
}

class _TaskDateTimeToolbarFields extends StatelessWidget {
  const _TaskDateTimeToolbarFields({
    required this.primaryField,
    required this.buttonGap,
    this.secondaryField,
  });

  final TaskDateTimeToolbarField primaryField;
  final TaskDateTimeToolbarField? secondaryField;
  final double buttonGap;

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      ..._buttonsForField(primaryField),
      if (secondaryField != null) ..._buttonsForField(secondaryField!),
    ];

    return Row(children: _withGap(buttons));
  }

  List<Widget> _buttonsForField(TaskDateTimeToolbarField field) {
    final widgets = <Widget>[
      _TaskDateTimeToolbarButton(
        field: field,
        type: _TaskDateTimeButtonType.date,
      ),
    ];
    if (field.showTimeButton) {
      widgets.add(
        _TaskDateTimeToolbarButton(
          field: field,
          type: _TaskDateTimeButtonType.time,
        ),
      );
    }
    return widgets;
  }

  List<Widget> _withGap(List<Widget> source) {
    if (source.length <= 1 || buttonGap <= 0) {
      return source;
    }
    final spaced = <Widget>[];
    for (var i = 0; i < source.length; i++) {
      if (i != 0) {
        spaced.add(SizedBox(width: buttonGap));
      }
      spaced.add(source[i]);
    }
    return spaced;
  }
}

enum _TaskDateTimeButtonType { date, time }

class _TaskDateTimeToolbarButton extends StatelessWidget {
  const _TaskDateTimeToolbarButton({required this.field, required this.type});

  final TaskDateTimeToolbarField field;
  final _TaskDateTimeButtonType type;

  @override
  Widget build(BuildContext context) {
    final bool isTime = type == _TaskDateTimeButtonType.time;
    final String label = isTime
        ? field.timeLabel(context)
        : field.dateLabel(context);
    final IconData icon = isTime ? field.timeIcon : field.dateIcon;
    final VoidCallback onPressed = isTime
        ? field.onSelectTime
        : field.onSelectDate;

    return Expanded(
      child: TaskToolbarButton(
        icon: icon,
        label: label,
        onPressed: field.enabled ? onPressed : null,
        enabled: field.enabled,
      ),
    );
  }
}

class TaskPrimaryButton extends StatelessWidget {
  const TaskPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isBusy = false,
    this.icon,
    this.size = AxiButtonSize.regular,
    this.widthBehavior = AxiButtonWidth.fit,
    this.showEnterKeyIndicator = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isBusy;
  final IconData? icon;
  final AxiButtonSize size;
  final AxiButtonWidth widthBehavior;
  final bool showEnterKeyIndicator;

  @override
  Widget build(BuildContext context) {
    final bool disabled = isBusy || onPressed == null;
    return AxiButton.primary(
      size: size,
      widthBehavior: widthBehavior,
      loading: isBusy,
      onPressed: disabled ? null : onPressed,
      leading: icon == null
          ? null
          : Icon(icon, size: context.sizing.menuItemIconSize),
      trailing: showEnterKeyIndicator && !isBusy
          ? const TaskEnterKeyIndicator()
          : null,
      child: Text(label),
    );
  }
}

class TaskEnterKeyIndicator extends StatelessWidget {
  const TaskEnterKeyIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final borderRadius = BorderRadius.circular(context.radii.squircleSm);
    final double lipHeight = context.borderSide.width * 2;

    return Padding(
      padding: EdgeInsets.only(left: context.spacing.xs),
      child: ExcludeSemantics(
        child: SizedBox(
          width: context.sizing.inputSuffixButtonSize,
          height: context.sizing.iconButtonIconSize,
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: borderRadius,
                  ),
                ),
              ),
              Positioned.fill(
                bottom: lipHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.card,
                    border: Border.all(
                      color: colors.border,
                      width: context.borderSide.width,
                    ),
                    borderRadius: borderRadius,
                  ),
                ),
              ),
              Positioned.fill(
                bottom: lipHeight,
                child: Center(
                  child: Icon(
                    Icons.keyboard_return_rounded,
                    size: context.sizing.menuItemIconSize,
                    color: colors.foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TaskSecondaryButton extends StatelessWidget {
  const TaskSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isBusy = false,
    this.icon,
    this.size = AxiButtonSize.regular,
    this.widthBehavior = AxiButtonWidth.fit,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isBusy;
  final IconData? icon;
  final AxiButtonSize size;
  final AxiButtonWidth widthBehavior;

  @override
  Widget build(BuildContext context) {
    final bool disabled = isBusy || onPressed == null;
    return AxiButton.outline(
      size: size,
      widthBehavior: widthBehavior,
      constrainChild: true,
      loading: isBusy,
      onPressed: disabled ? null : onPressed,
      leading: icon == null
          ? null
          : Icon(icon, size: context.sizing.menuItemIconSize),
      child: Text(label),
    );
  }
}

class TaskDestructiveButton extends StatelessWidget {
  const TaskDestructiveButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isBusy = false,
    this.icon,
    this.size = AxiButtonSize.regular,
    this.widthBehavior = AxiButtonWidth.fit,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isBusy;
  final IconData? icon;
  final AxiButtonSize size;
  final AxiButtonWidth widthBehavior;

  @override
  Widget build(BuildContext context) {
    final bool disabled = isBusy || onPressed == null;
    return AxiButton(
      variant: context.designMode.isRefined
          ? AxiButtonVariant.destructiveGhost
          : AxiButtonVariant.destructive,
      size: size,
      widthBehavior: widthBehavior,
      loading: isBusy,
      onPressed: disabled ? null : onPressed,
      leading: icon == null
          ? null
          : Icon(icon, size: context.sizing.menuItemIconSize),
      child: Text(label),
    );
  }
}

class TaskDescriptionField extends StatelessWidget {
  const TaskDescriptionField({
    super.key,
    required this.controller,
    this.focusNode,
    this.labelText,
    this.hintText,
    this.minLines = 3,
    this.maxLines,
    this.textCapitalization = TextCapitalization.sentences,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.onChanged,
    this.validator,
    this.contentPadding,
    this.variant = AxiInputVariant.ghost,
    this.groupId,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? labelText;
  final String? hintText;
  final int minLines;
  final int? maxLines;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final EdgeInsetsGeometry? contentPadding;
  final AxiInputVariant variant;
  final Object? groupId;

  @override
  Widget build(BuildContext context) {
    final String resolvedHint =
        context.designMode.isRefined && labelText != null
        ? (hintText == labelText ? '' : hintText ?? '')
        : hintText ??
              (context.designMode.isRefined
                  ? context.l10n.calendarDescriptionLabel
                  : context.l10n.calendarTaskDescriptionHint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TaskTextFormField(
          controller: controller,
          focusNode: focusNode,
          labelText: labelText,
          hintText: resolvedHint,
          minLines: minLines,
          maxLines: maxLines ?? minLines,
          textCapitalization: textCapitalization,
          autofocus: autofocus,
          onChanged: onChanged,
          validator: validator,
          enabled: enabled,
          readOnly: readOnly,
          contentPadding: contentPadding,
          variant: variant,
          groupId: groupId,
        ),
        if (context.designMode.isRefined)
          TaskFieldCharacterHint(
            controller: controller,
            limit: calendarTaskDescriptionMaxLength,
            showWarningText: false,
          ),
      ],
    );
  }
}

class TaskLocationField extends StatefulWidget {
  const TaskLocationField({
    super.key,
    required this.controller,
    this.focusNode,
    this.labelText,
    this.hintText = '',
    this.textCapitalization = TextCapitalization.words,
    this.autofocus = false,
    this.onChanged,
    this.contentPadding,
    this.variant = AxiInputVariant.ghost,
    this.autocomplete,
    this.autocompleteLimit = 6,
    this.enabled = true,
    this.readOnly = false,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? labelText;
  final String hintText;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final EdgeInsetsGeometry? contentPadding;
  final AxiInputVariant variant;
  final LocationAutocompleteHelper? autocomplete;
  final int autocompleteLimit;
  final bool enabled;
  final bool readOnly;

  @override
  State<TaskLocationField> createState() => _TaskLocationFieldState();
}

class _TaskLocationFieldState extends State<TaskLocationField> {
  FocusNode? _focusNode;

  FocusNode get _effectiveFocusNode => widget.focusNode ?? _focusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _focusNode = FocusNode();
    }
  }

  @override
  void dispose() {
    _focusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String resolvedHint =
        context.designMode.isRefined &&
            widget.labelText != null &&
            (widget.hintText.isEmpty || widget.hintText == widget.labelText)
        ? ''
        : widget.hintText.isEmpty
        ? (context.designMode.isRefined
              ? context.l10n.calendarLocationLabel
              : context.l10n.calendarTaskLocationHint)
        : widget.hintText;
    final helper = widget.autocomplete;
    if (helper == null || !widget.enabled) {
      return _TaskLocationTextInput(
        controller: widget.controller,
        focusNode: _effectiveFocusNode,
        labelText: widget.labelText,
        hintText: resolvedHint,
        textCapitalization: widget.textCapitalization,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        enabled: widget.enabled,
        readOnly: widget.readOnly,
        contentPadding: widget.contentPadding,
        variant: widget.variant,
      );
    }

    return RawAutocomplete<LocationSuggestion>(
      focusNode: _effectiveFocusNode,
      textEditingController: widget.controller,
      displayStringForOption: (option) => option.label,
      optionsBuilder: (textEditingValue) {
        if (widget.readOnly) return const Iterable<LocationSuggestion>.empty();
        final query = textEditingValue.text.trimLeft();
        if (query.length < 2) {
          return const Iterable<LocationSuggestion>.empty();
        }
        return helper.search(query, limit: widget.autocompleteLimit);
      },
      fieldViewBuilder: (context, textController, focusNode, onFieldSubmitted) {
        return _TaskLocationTextInput(
          controller: textController,
          focusNode: focusNode,
          labelText: widget.labelText,
          hintText: resolvedHint,
          textCapitalization: widget.textCapitalization,
          autofocus: widget.autofocus,
          onChanged: widget.onChanged,
          onSubmitted: (_) {
            if (widget.enabled && !widget.readOnly) onFieldSubmitted();
          },
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          contentPadding: widget.contentPadding,
          variant: widget.variant,
        );
      },
      optionsViewBuilder: (context, onSelected, options) =>
          widget.readOnly || !widget.enabled
          ? const SizedBox.shrink()
          : _TaskLocationOptions(
              options: options.toList(growable: false),
              onSelected: (suggestion) {
                if (!widget.readOnly) onSelected(suggestion);
              },
            ),
      onSelected: (selection) {
        if (widget.enabled &&
            !widget.readOnly &&
            _effectiveFocusNode.canRequestFocus) {
          _effectiveFocusNode.requestFocus();
        }
        widget.onChanged?.call(selection.label);
      },
    );
  }
}

class _TaskLocationOptions extends StatefulWidget {
  const _TaskLocationOptions({required this.options, required this.onSelected});

  final List<LocationSuggestion> options;
  final ValueChanged<LocationSuggestion> onSelected;

  @override
  State<_TaskLocationOptions> createState() => _TaskLocationOptionsState();
}

class _TaskLocationOptionsState extends State<_TaskLocationOptions> {
  final ScrollController _scrollController = ScrollController();
  final List<GlobalKey> _optionKeys = [];
  ValueNotifier<int>? _highlight;
  int? _previousHighlight;

  @override
  void initState() {
    super.initState();
    _synchronizeKeys();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final highlight = context
        .dependOnInheritedWidgetOfExactType<AutocompleteHighlightedOption>()
        ?.notifier;
    if (highlight == _highlight) return;
    _highlight?.removeListener(_highlightChanged);
    _highlight = highlight;
    _previousHighlight = highlight?.value;
    highlight?.addListener(_highlightChanged);
  }

  @override
  void didUpdateWidget(covariant _TaskLocationOptions oldWidget) {
    super.didUpdateWidget(oldWidget);
    _synchronizeKeys();
  }

  void _synchronizeKeys() {
    while (_optionKeys.length < widget.options.length) {
      _optionKeys.add(GlobalKey());
    }
    if (_optionKeys.length > widget.options.length) {
      _optionKeys.removeRange(widget.options.length, _optionKeys.length);
    }
  }

  void _highlightChanged() {
    final index = _highlight?.value;
    final previous = _previousHighlight;
    _previousHighlight = index;
    if (index == null || index < 0 || index >= _optionKeys.length) return;
    final optionContext = _optionKeys[index].currentContext;
    if (optionContext == null) return;
    unawaited(
      Scrollable.ensureVisible(
        optionContext,
        alignmentPolicy: previous != null && index < previous
            ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  @override
  void dispose() {
    _highlight?.removeListener(_highlightChanged);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Align(
      alignment: Alignment.topLeft,
      child: AxiModalSurface(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: context.sizing.menuMaxHeight,
            minWidth: context.sizing.calendarSidebarMinWidth,
            maxWidth: context.sizing.dialogMaxWidth,
          ),
          child: SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int index = 0; index < widget.options.length; index++)
                  AxiListButton(
                    key: _optionKeys[index],
                    skipTraversal: true,
                    selected: _highlight?.value == index,
                    onPressed: () => widget.onSelected(widget.options[index]),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.options[index].label,
                          style: context.textTheme.small,
                        ),
                        Text(
                          widget.options[index].isHistory
                              ? l10n.calendarLocationHistorySuggestion
                              : l10n.calendarLocationSuggestedSuggestion,
                          style: context.textTheme.muted,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskLocationTextInput extends StatelessWidget {
  const _TaskLocationTextInput({
    required this.controller,
    required this.focusNode,
    required this.labelText,
    required this.hintText,
    required this.textCapitalization,
    required this.autofocus,
    required this.onChanged,
    required this.enabled,
    required this.readOnly,
    required this.contentPadding,
    required this.variant,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String? labelText;
  final String hintText;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool readOnly;
  final EdgeInsetsGeometry? contentPadding;
  final AxiInputVariant variant;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TaskTextField(
        controller: controller,
        focusNode: focusNode,
        labelText: labelText,
        hintText: hintText,
        minLines: 1,
        maxLines: 1,
        textCapitalization: textCapitalization,
        autofocus: autofocus,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        enabled: enabled,
        readOnly: readOnly,
        contentPadding: contentPadding,
        variant: variant,
        suffix:
            context.designMode.isRefined &&
                enabled &&
                !readOnly &&
                value.text.isNotEmpty
            ? AxiIconButton.ghost(
                iconData: Icons.close,
                semanticLabel: context.l10n.commonClear,
                tooltip: context.l10n.commonClear,
                buttonSize: context.sizing.inputSuffixButtonSize,
                iconSize: context.sizing.inputSuffixIconSize,
                onPressed: () {
                  controller.clear();
                  onChanged?.call('');
                  focusNode.requestFocus();
                },
              )
            : null,
      ),
    );
  }
}

class TaskFormActionsRow extends StatelessWidget {
  const TaskFormActionsRow({
    super.key,
    required this.children,
    this.padding,
    this.includeTopBorder = false,
    this.borderColor,
    this.backgroundColor = Colors.transparent,
    this.gap,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final bool includeTopBorder;
  final Color? borderColor;
  final Color backgroundColor;
  final double? gap;

  @override
  Widget build(BuildContext context) {
    final EdgeInsetsGeometry resolvedPadding =
        padding ?? EdgeInsets.all(context.spacing.m);
    final Color resolvedBorderColor = borderColor ?? calendarBorderColor;
    final decoration = includeTopBorder
        ? BoxDecoration(
            color: backgroundColor,
            border: Border(
              top: BorderSide(
                color: resolvedBorderColor,
                width: context.borderSide.width,
              ),
            ),
          )
        : BoxDecoration(color: backgroundColor);

    return Container(
      padding: resolvedPadding,
      decoration: decoration,
      child: _TaskFormActionsLayout(gap: gap, children: children),
    );
  }
}

class _TaskFormActionsLayout extends StatelessWidget {
  const _TaskFormActionsLayout({required this.children, required this.gap});

  final List<Widget> children;
  final double? gap;

  @override
  Widget build(BuildContext context) {
    final separator = children.indexWhere((child) => child is Spacer);
    if (separator > 0 &&
        separator < children.length - 1 &&
        separator == children.lastIndexWhere((child) => child is Spacer)) {
      return AxiSeparatedActions(
        leading: children.sublist(0, separator),
        trailing: children.sublist(separator + 1),
        gap: gap,
      );
    }
    final bool usesFlex = children.any(
      (widget) => widget is Expanded || widget is Flexible || widget is Spacer,
    );
    final double spacing = gap ?? 0;
    if (usesFlex) {
      return Row(
        mainAxisSize: MainAxisSize.max,
        children: gap == null ? children : _withGap(children, spacing),
      );
    }
    return Wrap(
      spacing: spacing,
      runSpacing: spacing > 0 ? spacing / 2 : 0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }

  List<Widget> _withGap(List<Widget> source, double gap) {
    if (source.length <= 1) return source;
    final entries = <Widget>[];
    for (var i = 0; i < source.length; i++) {
      if (i != 0) {
        entries.add(SizedBox(width: gap));
      }
      entries.add(source[i]);
    }
    return entries;
  }
}
