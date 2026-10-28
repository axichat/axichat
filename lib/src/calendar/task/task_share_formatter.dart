// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:intl/intl.dart';

import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/localization/app_localizations.dart';

class TaskShareFormatter {
  const TaskShareFormatter._();

  static String describe(
    AppLocalizations l10n,
    CalendarTask task, {
    DateTime? now,
  }) {
    final DateTime reference = now ?? DateTime.now();
    final String title = task.title.trim().isEmpty
        ? l10n.taskShareTitleFallback
        : task.title.trim();
    final List<String> qualifiers = <String>[];
    final String? priority = _priorityWord(task.effectivePriority, l10n);
    if (task.isCompleted) {
      qualifiers.add(l10n.taskShareQualifierDone);
    }
    if (priority != null) {
      qualifiers.add(priority);
    }

    final String qualifierLabel = qualifiers.join(l10n.commonListSeparator);
    final StringBuffer buffer = StringBuffer(
      qualifiers.isEmpty
          ? l10n.taskShareTitleLabel(title)
          : l10n.taskShareTitleWithQualifiers(title, qualifierLabel),
    );
    if (task.location?.trim().isNotEmpty == true) {
      buffer.write(l10n.taskShareLocationClause(_clean(task.location!)));
    }
    final String? schedule = _scheduleClause(l10n, task, reference);
    if (schedule != null && schedule.isNotEmpty) {
      buffer.write(schedule);
    }
    final String? recurrence = describeRecurrence(
      l10n,
      task.effectiveRecurrence,
      reference,
    );
    if (recurrence != null && recurrence.isNotEmpty) {
      buffer.write(recurrence);
    }
    if (task.deadline != null) {
      buffer.write(
        l10n.taskShareDeadlineClause(
          _formatDateTime(l10n, task.deadline!, reference),
        ),
      );
    }
    buffer.write(l10n.commonSentenceTerminator);
    if (task.description?.trim().isNotEmpty == true) {
      buffer.write(l10n.taskShareNotesClause(_clean(task.description!)));
    }
    return buffer.toString().trim();
  }

  static String? _scheduleClause(
    AppLocalizations l10n,
    CalendarTask task,
    DateTime reference,
  ) {
    final DateTime? start = task.scheduledTime;
    final DateTime? end = task.displayEnd;
    final Duration? span = task.effectiveDuration;
    if (start == null && end == null && !task.hasDeadline) {
      return l10n.taskShareScheduleNoTime;
    }
    if (start != null && end != null && !end.isAtSameMomentAs(start)) {
      if (_isSameDay(start, end)) {
        return l10n.taskShareScheduleSameDay(
          _formatDate(start, reference),
          TimeFormatter.formatTime(start),
          TimeFormatter.formatTime(end),
        );
      }
      return l10n.taskShareScheduleRange(
        _formatDateTime(l10n, start, reference),
        _formatDateTime(l10n, end, reference),
      );
    }
    if (start != null && span != null) {
      return l10n.taskShareScheduleStartDuration(
        _formatDate(start, reference),
        TimeFormatter.formatTime(start),
        TimeFormatter.formatDuration(l10n, span),
      );
    }
    if (start != null) {
      return l10n.taskShareScheduleStart(
        _formatDate(start, reference),
        TimeFormatter.formatTime(start),
      );
    }
    if (end != null) {
      return l10n.taskShareScheduleEnding(
        _formatDateTime(l10n, end, reference),
      );
    }
    return null;
  }

  static String? describeRecurrence(
    AppLocalizations l10n,
    RecurrenceRule recurrence,
    DateTime reference,
  ) {
    if (recurrence.isNone) {
      return null;
    }
    final List<String> parts = <String>[];
    switch (recurrence.frequency) {
      case RecurrenceFrequency.daily:
        parts.add(
          recurrence.interval == 2
              ? l10n.taskShareRecurrenceEveryOtherDay
              : l10n.taskShareRecurrenceEveryDays(recurrence.interval),
        );
      case RecurrenceFrequency.weekdays:
        parts.add(l10n.taskShareRecurrenceEveryWeekdays(recurrence.interval));
      case RecurrenceFrequency.weekly:
        final List<String> weekdayLabels =
            recurrence.byWeekdays
                ?.map((int value) => _weekdayLabel(l10n, value))
                .whereType<String>()
                .toList(growable: false) ??
            const <String>[];
        final String dayPortion = weekdayLabels.isEmpty
            ? ''
            : l10n.taskShareRecurrenceOnDays(_joinWithAnd(l10n, weekdayLabels));
        parts.add(
          '${l10n.taskShareRecurrenceEveryWeeks(recurrence.interval)}$dayPortion',
        );
      case RecurrenceFrequency.monthly:
        parts.add(l10n.taskShareRecurrenceEveryMonths(recurrence.interval));
      case RecurrenceFrequency.yearly:
        parts.add(
          recurrence.interval == 2
              ? l10n.taskShareRecurrenceEveryOtherYear
              : l10n.taskShareRecurrenceEveryYears(recurrence.interval),
        );
      case RecurrenceFrequency.none:
        return null;
    }
    if (recurrence.until != null) {
      parts.add(
        l10n.taskShareRecurrenceUntil(
          _formatDate(recurrence.until!, reference),
        ),
      );
    }
    if (recurrence.count != null) {
      parts.add(l10n.taskShareRecurrenceCount(recurrence.count!));
    }
    return parts.join();
  }

  static String? _priorityWord(TaskPriority priority, AppLocalizations l10n) {
    return switch (priority) {
      TaskPriority.none => null,
      TaskPriority.important => l10n.taskSharePriorityImportant,
      TaskPriority.urgent => l10n.taskSharePriorityUrgent,
      TaskPriority.critical => l10n.taskSharePriorityCritical,
    };
  }

  static String _formatDateTime(
    AppLocalizations l10n,
    DateTime value,
    DateTime reference,
  ) => l10n.commonDateTimeLabel(
    _formatDate(value, reference),
    TimeFormatter.formatTime(value),
  );

  static String _formatDate(DateTime value, DateTime reference) =>
      value.year == reference.year
      ? TimeFormatter.formatShortDate(value)
      : TimeFormatter.formatFriendlyDate(value);

  static String _clean(String input) =>
      input.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String? _weekdayLabel(AppLocalizations l10n, int value) {
    if (value < DateTime.monday || value > DateTime.sunday) {
      return null;
    }
    final DateTime base = DateTime.utc(2024);
    final DateTime target = base.add(Duration(days: value - DateTime.monday));
    return DateFormat.EEEE(l10n.localeName).format(target);
  }

  static String _joinWithAnd(AppLocalizations l10n, List<String> items) {
    if (items.length <= 1) {
      return items.join();
    }
    final String head = items
        .sublist(0, items.length - 1)
        .join(l10n.commonListSeparator);
    return l10n.commonListAnd(head, items.last);
  }

  static bool _isSameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

extension CalendarTaskShareX on CalendarTask {
  String toShareText(AppLocalizations l10n, {DateTime? now}) =>
      TaskShareFormatter.describe(l10n, this, now: now);
}
