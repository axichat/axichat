// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'package:axichat/src/localization/app_localizations.dart';

class TimeFormatter {
  static String formatDateTime(DateTime time) {
    return DateFormat.Hm().format(time);
  }

  static String formatLocalTime(BuildContext context, DateTime time) {
    final locale = Localizations.localeOf(context).toString();
    final format = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.Hm(locale)
        : DateFormat.jm(locale);
    return format.format(time);
  }

  static String formatSyncTime(AppLocalizations l10n, DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inMinutes < 1) return l10n.commonTimeJustNow;
    if (diff.inMinutes < 60) {
      return l10n.commonTimeMinutesAgo(diff.inMinutes);
    }
    if (diff.inHours < 24) {
      return l10n.commonTimeHoursAgo(diff.inHours);
    }
    return l10n.commonTimeDaysAgo(diff.inDays);
  }

  static String formatTime(DateTime time) {
    return DateFormat.jm().format(time);
  }

  static String formatShortDate(DateTime date) {
    return DateFormat.MMMd().format(date);
  }

  static String formatDuration(AppLocalizations l10n, Duration duration) {
    if (duration.inMinutes < 60) {
      return l10n.commonDurationMinutes(duration.inMinutes);
    }
    final hours = duration.inHours;
    return l10n.commonDurationHours(hours);
  }

  static String formatDurationShort(AppLocalizations l10n, Duration duration) {
    if (duration.inMinutes < 60) {
      return l10n.commonDurationMinutesShort(duration.inMinutes);
    }
    return l10n.commonDurationHoursShort(duration.inHours);
  }

  static String formatFriendlyDate(DateTime date) {
    return DateFormat.yMMMd().format(date);
  }

  static String formatFriendlyDateTime(
    AppLocalizations l10n,
    DateTime dateTime,
  ) {
    final String dateLabel = DateFormat.yMMMd(l10n.localeName).format(dateTime);
    final String timeLabel = DateFormat.jm(l10n.localeName).format(dateTime);
    return l10n.commonDateTimeLabel(dateLabel, timeLabel);
  }
}
