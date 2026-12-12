// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_checkbox.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarCompletionCheckbox extends StatelessWidget {
  const CalendarCompletionCheckbox({
    super.key,
    required this.value,
    this.isIndeterminate = false,
    this.onChanged,
    this.size = 18,
    this.busy = false,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  });

  final bool value;
  final bool isIndeterminate;
  final ValueChanged<bool>? onChanged;
  final double size;
  final bool busy;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CalendarCheckbox(
      value: value,
      busy: busy,
      focusNode: focusNode,
      autofocus: autofocus,
      semanticLabel: semanticLabel ?? context.l10n.calendarCompletedLabel,
      isIndeterminate: isIndeterminate,
      onChanged: onChanged,
      activeColor: calendarPrimaryColor,
      borderColor: calendarPrimaryColor,
      visualSize: size,
      tapTargetSize: context.materialTheme.platform.isMobile
          ? context.sizing.iconButtonTapTarget
          : null,
    );
  }
}
