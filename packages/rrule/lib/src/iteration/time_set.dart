// Modified by Axichat Developers in 2026 to emit recurrence sets chronologically.

import '../frequency.dart';
import '../recurrence_rule.dart';
import '../utils.dart';

Iterable<Duration> makeTimeSet(RecurrenceRule rrule, Duration start) {
  assert(start.isValidRruleTimeOfDay);

  if (rrule.frequency <= Frequency.daily) {
    return _buildDayTimeSet(rrule, start);
  }

  if ((rrule.frequency >= Frequency.hourly &&
          !rrule.byHours.isEmptyOrContains(start.hourOfDay)) ||
      (rrule.frequency >= Frequency.minutely &&
          !rrule.byMinutes.isEmptyOrContains(start.minuteOfHour)) ||
      (rrule.frequency >= Frequency.secondly &&
          !rrule.bySeconds.isEmptyOrContains(start.secondOfMinute))) {
    return [];
  }

  return createTimeSet(rrule, start);
}

Iterable<Duration> createTimeSet(RecurrenceRule rrule, Duration start) {
  assert(start.isValidRruleTimeOfDay);

  if (rrule.frequency == Frequency.hourly) {
    return _buildHourTimeSet(rrule, start);
  } else if (rrule.frequency == Frequency.minutely) {
    return _buildMinuteTimeSet(rrule, start);
  } else if (rrule.frequency == Frequency.secondly) {
    return _buildSecondTimeSet(start);
  }
  throw ArgumentError('Invalid frequency: ${rrule.frequency}.');
}

Iterable<Duration> _buildDayTimeSet(RecurrenceRule rrule, Duration base) sync* {
  assert(base.isValidRruleTimeOfDay);

  final hours = rrule.byHours.toSet().toList()..sort();
  for (final hour in hours) {
    yield* _buildHourTimeSet(rrule, base.copyWith(hourOfDay: hour));
  }
}

Iterable<Duration> _buildHourTimeSet(
  RecurrenceRule rrule,
  Duration base,
) sync* {
  assert(base.isValidRruleTimeOfDay);

  final minutes = rrule.byMinutes.toSet().toList()..sort();
  for (final minute in minutes) {
    yield* _buildMinuteTimeSet(rrule, base.copyWith(minuteOfHour: minute));
  }
}

Iterable<Duration> _buildMinuteTimeSet(
  RecurrenceRule rrule,
  Duration base,
) sync* {
  assert(base.isValidRruleTimeOfDay);

  final seconds = rrule.bySeconds.toSet().toList()..sort();
  for (final second in seconds) {
    yield* _buildSecondTimeSet(base.copyWith(secondOfMinute: second));
  }
}

Iterable<Duration> _buildSecondTimeSet(Duration base) {
  assert(base.isValidRruleTimeOfDay);

  return [base];
}
