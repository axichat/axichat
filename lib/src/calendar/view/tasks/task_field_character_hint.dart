// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/view/tasks/task_title_validation.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class TaskFieldCharacterHint extends StatelessWidget {
  const TaskFieldCharacterHint({
    super.key,
    required this.controller,
    this.limit = calendarTaskTitleMaxLength,
    this.padding,
    this.showWarningText = true,
  });

  final TextEditingController controller;
  final int limit;
  final EdgeInsetsGeometry? padding;
  final bool showWarningText;

  static const double _warningThreshold = 0.9;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final int length = TaskTitleValidation.characterCount(value.text);
        if (context.designMode.isRefined &&
            length < limit * _warningThreshold) {
          return const SizedBox.shrink();
        }
        final bool overLimit = length > limit;
        final Color counterColor = overLimit
            ? calendarDangerColor
            : calendarSubtitleColor;

        return Padding(
          padding: padding ?? EdgeInsets.only(top: context.spacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showWarningText && overLimit)
                Padding(
                  padding: EdgeInsets.only(bottom: context.spacing.xs),
                  child: _TaskTitleLimitWarningText(
                    message: context.l10n.calendarTaskTitleLimitWarning(limit),
                  ),
                ),
              Text(
                context.l10n.calendarTaskTitleCharacterCount(length, limit),
                style: context.textTheme.label.copyWith(color: counterColor),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TaskTitleLimitWarningText extends StatelessWidget {
  const _TaskTitleLimitWarningText({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: context.textTheme.label.copyWith(color: calendarDangerColor),
    );
  }
}
