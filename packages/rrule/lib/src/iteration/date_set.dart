// Modified by Axichat Developers in 2026 to support arbitrary RFC 5545 week starts.

import 'package:meta/meta.dart';
import 'package:time/time.dart';

import '../frequency.dart';
import '../recurrence_rule.dart';
import '../utils.dart';

@immutable
class DateSet {
  DateSet._({
    required this.isIncluded,
    required this.start,
    required this.end,
    required this.firstDate,
    required this.periodYear,
  })  : assert(start >= 0),
        assert(start <= end),
        assert(firstDate.isValidRruleDate);

  factory DateSet.period({
    required DateTime firstDate,
    required int length,
    required int periodYear,
  }) {
    assert(firstDate.isValidRruleDate);
    assert(length > 0);

    return DateSet._(
      isIncluded: List<bool>.filled(length, true),
      start: 0,
      end: length,
      firstDate: firstDate,
      periodYear: periodYear,
    );
  }

  factory DateSet.weekYear({
    required DateTime base,
    required int weekStart,
  }) {
    assert(base.isValidRruleDate);
    assert(weekStart.isValidRruleDayOfWeek);

    final firstDate = WeekInfo.firstWeekStart(base.year, weekStart: weekStart);
    final nextYearFirstDate = WeekInfo.firstWeekStart(
      base.year + 1,
      weekStart: weekStart,
    );
    final length = nextYearFirstDate.difference(firstDate).inDays;
    return DateSet._(
      isIncluded: List<bool>.filled(length, true),
      start: 0,
      end: length,
      firstDate: firstDate,
      periodYear: base.year,
    );
  }

  final List<bool> isIncluded;

  final int start;

  final int end;

  final DateTime firstDate;

  final int periodYear;

  DateTime? operator [](int index) {
    if (!isIncluded[index]) return null;

    return firstDate.add(index.days);
  }

  Iterable<DateTime> get includedDates =>
      start.until(end).map((i) => this[i]).nonNulls;
}

DateSet makeDateSet(RecurrenceRule rrule, DateTime base) {
  assert(base.isValidRruleDate);

  if (rrule.frequency == Frequency.yearly) {
    return _buildYearlyDateSet(base, rrule);
  } else if (rrule.frequency == Frequency.monthly) {
    return _buildMonthlyDateSet(base);
  } else if (rrule.frequency == Frequency.weekly) {
    return _buildWeeklyDateSet(base, rrule.actualWeekStart);
  } else {
    assert(rrule.frequency >= Frequency.daily);
    return _buildDailyDateSet(base);
  }
}

DateSet _buildYearlyDateSet(DateTime base, RecurrenceRule rrule) {
  assert(base.isValidRruleDate);

  if (rrule.hasByWeeks) {
    return DateSet.weekYear(base: base, weekStart: rrule.actualWeekStart);
  }
  return DateSet.period(
    firstDate: DateTimeRrule(base).copyWith(month: 1, day: 1),
    length: base.daysInYear,
    periodYear: base.year,
  );
}

DateSet _buildMonthlyDateSet(DateTime base) {
  assert(base.isValidRruleDate);

  return DateSet.period(
    firstDate: base.firstDayOfMonth,
    length: base.daysInMonth,
    periodYear: base.year,
  );
}

DateSet _buildWeeklyDateSet(DateTime base, int weekStart) {
  assert(base.isValidRruleDate);

  final daysSinceWeekStart = (base.weekday - weekStart) % DateTime.daysPerWeek;
  final firstDate = base.subtract(daysSinceWeekStart.days);
  return DateSet.period(
    firstDate: firstDate,
    length: DateTime.daysPerWeek,
    periodYear: firstDate.year,
  );
}

DateSet _buildDailyDateSet(DateTime base) {
  assert(base.isValidRruleDate);

  return DateSet.period(firstDate: base, length: 1, periodYear: base.year);
}
