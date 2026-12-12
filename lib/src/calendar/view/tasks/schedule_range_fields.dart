// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';

class ScheduleRangeFields extends StatelessWidget {
  const ScheduleRangeFields({
    super.key,
    required this.start,
    required this.end,
    required this.onStartChanged,
    required this.onEndChanged,
    this.startValidator,
    this.startLabel,
    this.endLabel,
    this.startPlaceholder,
    this.endPlaceholder,
    this.showTimeSelectors = true,
    this.timeSelectionEnabled = true,
    this.minDate,
    this.maxDate,
    this.enabled = true,
    this.startFocusNode,
    this.endFocusNode,
    this.allowClear = true,
  });

  final DateTime? start;
  final DateTime? end;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final FormFieldValidator<DateTime>? startValidator;
  final String? startLabel;
  final String? endLabel;
  final String? startPlaceholder;
  final String? endPlaceholder;
  final bool showTimeSelectors;
  final bool timeSelectionEnabled;
  final DateTime? minDate;
  final DateTime? maxDate;
  final bool enabled;
  final FocusNode? startFocusNode;
  final FocusNode? endFocusNode;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final l10n = context.l10n;
        final String resolvedStartLabel = startLabel ?? l10n.commonStart;
        final String resolvedEndLabel = endLabel ?? l10n.commonEnd;
        final String resolvedStartPlaceholder =
            startPlaceholder ?? l10n.commonSelectStart;
        final String resolvedEndPlaceholder =
            endPlaceholder ?? l10n.commonSelectEnd;
        final bool shouldStack = constraints.maxWidth < 420;
        final spacing = context.spacing;
        final Widget startField = _ScheduleField(
          focusNode: startFocusNode,
          allowClear: allowClear,
          label: resolvedStartLabel,
          placeholder: resolvedStartPlaceholder,
          value: start,
          onChanged: onStartChanged,
          validator: startValidator,
          showTimeSelectors: showTimeSelectors,
          timeSelectionEnabled: timeSelectionEnabled,
          minDate: minDate,
          maxDate: maxDate,
          enabled: enabled,
        );
        final Widget endField = _ScheduleField(
          focusNode: endFocusNode,
          allowClear: allowClear,
          label: resolvedEndLabel,
          placeholder: resolvedEndPlaceholder,
          value: end,
          onChanged: onEndChanged,
          showTimeSelectors: showTimeSelectors,
          timeSelectionEnabled: timeSelectionEnabled,
          minDate: start ?? minDate,
          maxDate: maxDate,
          enabled: enabled,
        );

        if (shouldStack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              startField,
              SizedBox(height: spacing.m),
              endField,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: startField),
            SizedBox(width: spacing.m),
            Expanded(child: endField),
          ],
        );
      },
    );
  }
}

class _ScheduleField extends StatelessWidget {
  const _ScheduleField({
    required this.label,
    required this.placeholder,
    required this.value,
    required this.onChanged,
    this.validator,
    required this.showTimeSelectors,
    required this.timeSelectionEnabled,
    this.minDate,
    this.maxDate,
    required this.enabled,
    required this.focusNode,
    required this.allowClear,
  });

  final String label;
  final String placeholder;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final FormFieldValidator<DateTime>? validator;
  final bool showTimeSelectors;
  final bool timeSelectionEnabled;
  final DateTime? minDate;
  final DateTime? maxDate;
  final bool enabled;
  final FocusNode? focusNode;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.designMode.isRefined ? label : label.toUpperCase(),
          style: context.designMode.isRefined
              ? context.textTheme.fieldLabelSecondary
              : context.textTheme.labelSm.strong,
        ),
        SizedBox(height: spacing.s),
        CalendarDateTimeField(
          focusNode: focusNode,
          allowClear: allowClear,
          value: value,
          placeholder: placeholder,
          showStatusColors: false,
          showTimeSelectors: showTimeSelectors,
          timeSelectionEnabled: timeSelectionEnabled,
          minDate: minDate,
          maxDate: maxDate,
          onChanged: onChanged,
          validator: validator,
          enabled: enabled,
        ),
      ],
    );
  }
}
