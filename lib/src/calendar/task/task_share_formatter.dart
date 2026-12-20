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
    final reference = now ?? DateTime.now();
    final trimmedTitle = task.title.trim();
    final title = trimmedTitle.isEmpty
        ? l10n.taskShareTitleFallback
        : trimmedTitle;
    final qualifiers = <String>[];
    final priority = _priorityWord(task.effectivePriority, l10n);
    if (task.isCompleted) {
      qualifiers.add(l10n.taskShareQualifierDone);
    }
    if (priority != null) {
      qualifiers.add(priority);
    }

    final qualifierLabel = qualifiers.join(l10n.commonListSeparator);
    final buffer = StringBuffer(
      qualifiers.isEmpty
          ? l10n.taskShareTitleLabel(title)
          : l10n.taskShareTitleWithQualifiers(title, qualifierLabel),
    );
    if (task.location?.trim().isNotEmpty == true) {
      buffer.write(l10n.taskShareLocationClause(_clean(task.location!)));
    }
    final schedule = _scheduleClause(l10n, task, reference);
    if (schedule != null && schedule.isNotEmpty) {
      buffer.write(schedule);
    }
    final recurrence = describeRecurrence(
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
    final start = task.scheduledTime;
    final end = task.displayEnd;
    final span = task.effectiveDuration;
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
    String label;
    switch (recurrence.frequency) {
      case RecurrenceFrequency.daily:
        label = recurrence.interval == 2
            ? l10n.taskShareRecurrenceEveryOtherDay
            : l10n.taskShareRecurrenceEveryDays(recurrence.interval);
      case RecurrenceFrequency.weekdays:
        label = l10n.taskShareRecurrenceEveryWeekdays(recurrence.interval);
      case RecurrenceFrequency.weekly:
        final weekdayLabels = _weekdayLabels(l10n, recurrence.byWeekdays);
        final dayPortion = weekdayLabels.isEmpty
            ? ''
            : l10n.taskShareRecurrenceOnDays(_joinWithAnd(l10n, weekdayLabels));
        label =
            '${l10n.taskShareRecurrenceEveryWeeks(recurrence.interval)}$dayPortion';
      case RecurrenceFrequency.monthly:
        label = l10n.taskShareRecurrenceEveryMonths(recurrence.interval);
      case RecurrenceFrequency.yearly:
        label = recurrence.interval == 2
            ? l10n.taskShareRecurrenceEveryOtherYear
            : l10n.taskShareRecurrenceEveryYears(recurrence.interval);
      case RecurrenceFrequency.none:
        return null;
    }
    if (recurrence.until case final until?) {
      label += l10n.taskShareRecurrenceUntil(_formatDate(until, reference));
    }
    if (recurrence.count case final count?) {
      label += l10n.taskShareRecurrenceCount(count);
    }
    return label;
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

  static List<String> _weekdayLabels(
    AppLocalizations l10n,
    List<int>? weekdays,
  ) {
    if (weekdays == null || weekdays.isEmpty) return const [];
    late final formatter = DateFormat.EEEE(l10n.localeName);
    return [
      for (final weekday in weekdays)
        if (weekday >= DateTime.monday && weekday <= DateTime.sunday)
          formatter.format(DateTime.utc(2024, DateTime.january, weekday)),
    ];
  }

  static String _joinWithAnd(AppLocalizations l10n, List<String> items) {
    if (items.length <= 1) {
      return items.join();
    }
    final head = items.take(items.length - 1).join(l10n.commonListSeparator);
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
