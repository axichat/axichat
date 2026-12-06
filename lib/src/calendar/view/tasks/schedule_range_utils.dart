// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';

extension CalendarDurationClamp on Duration {
  Duration atLeast(Duration minimum) => compareTo(minimum) < 0 ? minimum : this;
}

Duration resolveScheduleDuration({
  required DateTime? start,
  required DateTime? end,
  Duration fallback = calendarDefaultTaskDuration,
  Duration minimum = calendarMinimumTaskDuration,
}) {
  if (start != null && end != null) {
    final Duration span = end.difference(start);
    if (span.compareTo(Duration.zero) <= 0) {
      return fallback.atLeast(minimum);
    }
    return span.atLeast(minimum);
  }
  return fallback.atLeast(minimum);
}

DateTime? shiftEndTimeWithStart({
  required DateTime? previousStart,
  required DateTime? previousEnd,
  required DateTime? nextStart,
  CalendarDisplayTimeZone? timeZone,
  Duration fallbackDuration = calendarDefaultTaskDuration,
  Duration minimumDuration = calendarMinimumTaskDuration,
}) {
  if (nextStart == null) return null;
  if (previousStart == null && previousEnd != null) {
    return clampEndTime(
      start: nextStart,
      end: previousEnd,
      timeZone: timeZone,
      minimumDuration: minimumDuration,
    );
  }
  final start = timeZone == null ? nextStart : timeZone.resolveSlot(nextStart);
  if (start == null) return previousEnd;
  final Duration span = resolveScheduleDuration(
    start: timeZone == null
        ? previousStart
        : timeZone.resolveSlot(previousStart),
    end: timeZone == null ? previousEnd : timeZone.resolveSlot(previousEnd),
    fallback: fallbackDuration,
    minimum: minimumDuration,
  );
  return timeZone == null
      ? start.add(span)
      : timeZone.display(start.toUtc().add(span));
}

DateTime? clampEndTime({
  required DateTime? start,
  required DateTime? end,
  CalendarDisplayTimeZone? timeZone,
  Duration minimumDuration = calendarMinimumTaskDuration,
}) {
  final DateTime? resolvedEnd = end;
  if (resolvedEnd == null) {
    return null;
  }
  final DateTime? resolvedStart = start;
  if (resolvedStart == null) {
    return resolvedEnd;
  }
  if (timeZone != null) {
    final startInstant = timeZone.resolveSlot(resolvedStart);
    final endInstant = timeZone.resolveSlot(resolvedEnd);
    if (startInstant == null || endInstant == null) return resolvedEnd;
    return endInstant.isAfter(startInstant)
        ? resolvedEnd
        : timeZone.display(startInstant.toUtc().add(minimumDuration));
  }
  if (resolvedEnd.isAfter(resolvedStart)) {
    return resolvedEnd;
  }
  return resolvedStart.add(minimumDuration);
}
