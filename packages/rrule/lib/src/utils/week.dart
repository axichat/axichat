// Modified by Axichat Developers in 2026 to support arbitrary RFC 5545 week starts and correct week numbers.

import 'package:meta/meta.dart';
import 'package:time/time.dart';

import '../utils.dart';

extension DateTimeWeekInfoRrule on DateTime {
  WeekInfo get weekInfo => WeekInfo.forDate(this);

  int get dayOfYear {
    const common = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
    const leapOffsets = [0, 31, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335];
    final offsets = isLeapYear ? leapOffsets : common;
    return offsets[month - 1] + day;
  }

  int get daysInYear => isLeapYear ? 366 : 365;
}

@immutable
class WeekInfo implements Comparable<WeekInfo> {
  const WeekInfo(this.weekBasedYear, this.weekOfYear)
      : assert(weekOfYear >= 1 && weekOfYear <= 53);

  factory WeekInfo.forDate(
    DateTime date, {
    int weekStart = DateTime.monday,
  }) {
    assert(date.isValidRruleDate);
    assert(weekStart.isValidRruleDayOfWeek);

    final year = date.year;
    final firstWeekStart = WeekInfo.firstWeekStart(
      year,
      weekStart: weekStart,
    );
    if (date.isBefore(firstWeekStart)) {
      final previousYear = year - 1;
      final previousStart = WeekInfo.firstWeekStart(
        previousYear,
        weekStart: weekStart,
      );
      return WeekInfo(
        previousYear,
        date.difference(previousStart).inDays ~/ DateTime.daysPerWeek + 1,
      );
    }

    final nextYearStart = WeekInfo.firstWeekStart(
      year + 1,
      weekStart: weekStart,
    );
    if (!date.isBefore(nextYearStart)) {
      return WeekInfo(
        year + 1,
        date.difference(nextYearStart).inDays ~/ DateTime.daysPerWeek + 1,
      );
    }

    return WeekInfo(
      year,
      date.difference(firstWeekStart).inDays ~/ DateTime.daysPerWeek + 1,
    );
  }

  final int weekBasedYear;
  final int weekOfYear;

  static int weeksInYear(
    int year, {
    int weekStart = DateTime.monday,
  }) {
    final firstWeekStart = WeekInfo.firstWeekStart(
      year,
      weekStart: weekStart,
    );
    final nextYearStart = WeekInfo.firstWeekStart(
      year + 1,
      weekStart: weekStart,
    );
    return nextYearStart.difference(firstWeekStart).inDays ~/
        DateTime.daysPerWeek;
  }

  static DateTime firstWeekStart(
    int year, {
    int weekStart = DateTime.monday,
  }) {
    assert(weekStart.isValidRruleDayOfWeek);

    final januaryFourth = InternalDateTimeRrule.date(year, 1, 4);
    final daysSinceWeekStart =
        (januaryFourth.weekday - weekStart) % DateTime.daysPerWeek;
    return januaryFourth.subtract(daysSinceWeekStart.days);
  }

  @override
  int compareTo(WeekInfo other) {
    final result = weekBasedYear.compareTo(other.weekBasedYear);
    if (result != 0) return result;
    return weekOfYear.compareTo(other.weekOfYear);
  }

  @override
  int get hashCode => Object.hash(weekBasedYear, weekOfYear);

  @override
  bool operator ==(Object other) {
    return other is WeekInfo &&
        other.weekBasedYear == weekBasedYear &&
        other.weekOfYear == weekOfYear;
  }

  @override
  String toString() =>
      'WeekInfo(weekBasedYear = $weekBasedYear, weekOfYear = $weekOfYear)';
}
