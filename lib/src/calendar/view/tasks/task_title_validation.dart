// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/services.dart';

import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/localization/app_localizations.dart';

class TaskTitleValidation {
  const TaskTitleValidation._();

  static String? validate(String raw, AppLocalizations l10n) {
    if (raw.trim().isEmpty) {
      return l10n.calendarTaskTitleRequired;
    }
    if (isTooLong(raw)) {
      return l10n.calendarTaskTitleTooLong(calendarTaskTitleMaxLength);
    }
    return null;
  }

  static bool isTooLong(String raw) {
    return isCalendarTaskTitleTooLong(raw);
  }

  static String? validateDescription(String? raw, AppLocalizations l10n) =>
      isCalendarTaskDescriptionTooLong(raw)
      ? l10n.calendarErrorDescriptionTooLong
      : null;

  static int characterCount(String raw) {
    return calendarTaskTitleCharacterCount(raw);
  }

  static TextInputFormatter get inputFormatter =>
      LengthLimitingTextInputFormatter(calendarTaskTitleMaxLength);
}
