// Modified by Axichat Developers in 2026 to bound recurrence period advances
// and skip daily/weekly periods before the requested range.

import '../by_week_day_entry.dart';
import '../codecs/string/ical.dart';
import '../frequency.dart';
import '../recurrence_rule.dart';
import '../utils.dart';
import 'date_set.dart';
import 'date_set_filtering.dart';
import 'frequency_interval.dart';
import 'set_positions_list.dart';
import 'time_set.dart';

Iterable<DateTime> getRecurrenceRuleInstances(
  RecurrenceRule rrule, {
  required DateTime start,
  DateTime? after,
  bool includeAfter = false,
  DateTime? before,
  bool includeBefore = false,
}) sync* {
  assert(start.isValidRruleDateTime);
  assert(after.isValidRruleDateTime);
  assert(before.isValidRruleDateTime);
  if (after != null) assert(after >= start);
  if (before != null) assert(before >= start);

  rrule = _prepare(rrule, start);

  var count = rrule.count;

  var currentStart = start;
  if (rrule.actualInterval == 1 &&
      count == null &&
      after != null &&
      rrule.frequency <= Frequency.daily) {
    currentStart = after;
  } else if (count == null &&
      after != null &&
      after > start &&
      after.year <= iCalMaxYear) {
    if (rrule.frequency == Frequency.daily) {
      final days = after.atStartOfDay.difference(start.atStartOfDay).inDays;
      final skippedDays = days ~/ rrule.actualInterval * rrule.actualInterval;
      currentStart = start.add(Duration(days: skippedDays));
    } else if (rrule.frequency == Frequency.weekly) {
      final surplusDays =
          (start.weekday - rrule.actualWeekStart) % DateTime.daysPerWeek;
      final firstWeek = start.subtract(Duration(days: surplusDays));
      final weeks =
          after.atStartOfDay.difference(firstWeek.atStartOfDay).inDays ~/
              DateTime.daysPerWeek;
      final periods = weeks ~/ rrule.actualInterval;
      if (periods > 0) {
        final skippedWeeks = periods * rrule.actualInterval;
        currentStart = firstWeek.add(
          Duration(days: skippedWeeks * DateTime.daysPerWeek),
        );
      }
    }
  }

  var timeSet = makeTimeSet(rrule, start.timeOfDay);
  final int? calendarCyclePeriods = switch (rrule.frequency) {
    Frequency.yearly => 400,
    Frequency.monthly => 4800,
    Frequency.weekly => 20871,
    Frequency.daily => 146097,
    _ => null,
  };
  final int? maximumEmptyPeriods = calendarCyclePeriods == null
      ? null
      : calendarCyclePeriods ~/ calendarCyclePeriods.gcd(rrule.actualInterval);
  var consecutiveEmptyPeriods = 0;
  final lastSupportedDate = DateTime.utc(iCalMaxYear, DateTime.december, 31);

  while (true) {
    final dateSet = makeDateSet(rrule, currentStart.atStartOfDay);
    if (rrule.until != null && dateSet.firstDate > rrule.until!) return;
    if (before != null &&
        (includeBefore
            ? dateSet.firstDate > before
            : dateSet.firstDate >= before)) {
      return;
    }
    final isFiltered = removeFilteredDates(rrule, dateSet);

    Iterable<DateTime> results;
    if (rrule.hasBySetPositions) {
      results = buildSetPositionsList(rrule, dateSet, timeSet);
    } else {
      results = dateSet.includedDates.expand((date) {
        return timeSet.map((time) => date.add(time));
      });
    }

    var periodIsEmpty = true;
    for (final result in results) {
      periodIsEmpty = false;
      if (rrule.until != null && result > rrule.until!) return;
      if (before != null) {
        if (!includeBefore && result >= before) return;
        if (includeBefore && result > before) return;
      }

      if (result < start) continue;

      var isInRange = true;
      if (after != null) {
        if (!includeAfter && result <= after) isInRange = false;
        if (includeAfter && result < after) isInRange = false;
      }

      if (isInRange) yield result;

      if (count != null) {
        count--;
        if (count <= 0) return;
      }
    }
    if (periodIsEmpty) {
      consecutiveEmptyPeriods++;
      if (maximumEmptyPeriods != null &&
          consecutiveEmptyPeriods >= maximumEmptyPeriods) {
        return;
      }
    } else {
      consecutiveEmptyPeriods = 0;
    }

    final int? remainingPeriods = switch (rrule.frequency) {
      Frequency.yearly => iCalMaxYear - currentStart.year,
      Frequency.monthly =>
        (iCalMaxYear - currentStart.year) * DateTime.monthsPerYear +
            DateTime.december -
            currentStart.month,
      Frequency.weekly =>
        lastSupportedDate.difference(dateSet.firstDate).inDays ~/
            DateTime.daysPerWeek,
      Frequency.daily => lastSupportedDate.difference(dateSet.firstDate).inDays,
      _ => null,
    };
    if (remainingPeriods != null && rrule.actualInterval > remainingPeriods) {
      return;
    }

    currentStart = addFrequencyAndInterval(
      rrule,
      currentStart,
      wereDatesFiltered: isFiltered,
    );
    if (currentStart.year > iCalMaxYear) return;

    if (rrule.frequency > Frequency.daily) {
      timeSet = createTimeSet(rrule, currentStart.timeOfDay);
    }
  }
}

RecurrenceRule _prepare(RecurrenceRule rrule, DateTime start) {
  assert(start.isValidRruleDateTime);

  final byDatesEmpty = rrule.byWeekDays.isEmpty &&
      rrule.byMonthDays.isEmpty &&
      rrule.byYearDays.isEmpty &&
      rrule.byWeeks.isEmpty;

  return RecurrenceRule(
    frequency: rrule.frequency,
    until: rrule.until,
    count: rrule.count,
    interval: rrule.interval,
    bySeconds: rrule.bySeconds.isEmpty && rrule.frequency < Frequency.secondly
        ? [start.second]
        : rrule.bySeconds,
    byMinutes: rrule.byMinutes.isEmpty && rrule.frequency < Frequency.minutely
        ? [start.minute]
        : rrule.byMinutes,
    byHours: rrule.byHours.isEmpty && rrule.frequency < Frequency.hourly
        ? [start.hour]
        : rrule.byHours,
    byWeekDays: byDatesEmpty && rrule.frequency == Frequency.weekly
        ? [ByWeekDayEntry(start.weekday)]
        : rrule.byWeekDays,
    byMonthDays: byDatesEmpty &&
            (rrule.frequency == Frequency.monthly ||
                rrule.frequency == Frequency.yearly)
        ? [start.day]
        : rrule.byMonthDays,
    byYearDays: rrule.byYearDays,
    byWeeks: rrule.byWeeks,
    byMonths: byDatesEmpty &&
            rrule.frequency == Frequency.yearly &&
            rrule.byMonths.isEmpty
        ? [start.month]
        : rrule.byMonths,
    bySetPositions: rrule.bySetPositions,
    weekStart: rrule.weekStart,
  );
}
