// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_availability_share_state.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_share_store.dart';

class CalendarAvailabilityShareCoordinator {
  CalendarAvailabilityShareCoordinator({
    required CalendarAvailabilityShareStore store,
  }) : _store = store;

  final CalendarAvailabilityShareStore _store;
  Map<String, CalendarAvailabilityShareRecord>? _cache;

  Map<String, CalendarAvailabilityShareRecord> _ensureCache() {
    return _cache ??= _store.readAll();
  }

  CalendarAvailabilityShareRecord? recordFor(String shareId) {
    if (shareId.trim().isEmpty) {
      return null;
    }
    return _ensureCache()[shareId];
  }

  String? ownerJidForShare(String shareId) {
    return recordFor(shareId)?.overlay.owner;
  }
}

CalendarAvailabilityOverlay deriveAvailabilityOverlay({
  required CalendarModel model,
  required CalendarAvailabilityOverlay base,
}) {
  if (base.rangeStart.isFloating ||
      base.rangeStart.isAllDay ||
      base.rangeEnd.isFloating ||
      base.rangeEnd.isAllDay) {
    return base.copyWith(intervals: const <CalendarFreeBusyInterval>[]);
  }
  final span = _resolveRange(base.rangeStart, base.rangeEnd, model.collection);
  if (span == null || !span.end.isAfter(span.start)) {
    return base.copyWith(intervals: const <CalendarFreeBusyInterval>[]);
  }
  final rangeStart = span.start;
  final rangeEnd = span.end;
  final busyRanges = _mergeRanges([
    ..._taskBusyRanges(model, rangeStart, rangeEnd),
    ..._dayEventBusyRanges(model, span, base.rangeStart.tzid),
  ]);
  final availabilityRanges = _availabilityWindows(model, rangeStart, rangeEnd);
  final typedRanges = _buildTypedRanges(
    rangeStart: rangeStart,
    rangeEnd: rangeEnd,
    busyRanges: busyRanges,
    availabilityRanges: availabilityRanges,
  );
  final CalendarAvailabilityOverlay next = base.copyWith(
    rangeStart: CalendarDateTime(value: rangeStart),
    rangeEnd: CalendarDateTime(value: rangeEnd),
    intervals: [
      for (final entry in typedRanges)
        CalendarFreeBusyInterval(
          start: CalendarDateTime(value: entry.range.start.toUtc()),
          end: CalendarDateTime(value: entry.range.end.toUtc()),
          type: entry.type,
        ),
    ],
  );
  return _applyOverlayRedaction(next);
}

_TimeRange? _resolveRange(
  CalendarDateTime start,
  CalendarDateTime end,
  CalendarCollection? collection,
) {
  const codec = CalendarIcsCodec();
  final first = codec.resolveSchedulingDateTime(start, collection);
  final last = codec.resolveSchedulingDateTime(end, collection);
  if (first == null || last == null) return null;
  return _TimeRange(start: first.toUtc(), end: last.toUtc());
}

CalendarAvailabilityOverlay _applyOverlayRedaction(
  CalendarAvailabilityOverlay overlay,
) {
  if (!overlay.isRedacted) {
    return overlay;
  }
  final List<CalendarFreeBusyInterval> freeIntervals = overlay.intervals
      .where((interval) => interval.type.isFree)
      .toList(growable: false);
  return overlay.copyWith(intervals: freeIntervals);
}

List<_TimeRange> _taskBusyRanges(
  CalendarModel model,
  DateTime rangeStart,
  DateTime rangeEnd,
) {
  final ranges = <_TimeRange>[];
  for (final task in model.tasks.values) {
    for (final occurrence in task.occurrencesIntersecting(
      rangeStart,
      rangeEnd,
      collection: model.collection,
    )) {
      final start = occurrence.scheduledTime;
      if (start == null) continue;
      final clipped = _clipRange(
        _TimeRange(start: start, end: _resolveTaskEnd(occurrence, start)),
        rangeStart,
        rangeEnd,
      );
      if (clipped != null) ranges.add(clipped);
    }
  }
  return ranges;
}

DateTime _resolveTaskEnd(CalendarTask task, DateTime start) {
  final DateTime? effectiveEnd = task.effectiveEndDate;
  if (effectiveEnd == null || !effectiveEnd.isAfter(start)) {
    return start.add(calendarDefaultTaskDuration);
  }
  return effectiveEnd;
}

List<_TimeRange> _dayEventBusyRanges(
  CalendarModel model,
  _TimeRange share,
  String? timeZone,
) {
  CalendarDateTime midnight(DateTime day, {int daysLater = 0}) {
    final value = timeZone == null
        ? DateTime(day.year, day.month, day.day + daysLater)
        : DateTime.utc(day.year, day.month, day.day + daysLater);
    return CalendarDateTime(value: value, tzid: timeZone);
  }

  final ranges = <_TimeRange>[];
  for (final DayEvent event in model.dayEvents.values) {
    final span = _resolveRange(
      midnight(event.normalizedStart),
      midnight(event.normalizedEnd, daysLater: 1),
      model.collection,
    );
    if (span == null) continue;
    final clipped = _clipRange(span, share.start, share.end);
    if (clipped != null) {
      ranges.add(clipped);
    }
  }
  return ranges;
}

List<_TimeRange> _availabilityWindows(
  CalendarModel model,
  DateTime rangeStart,
  DateTime rangeEnd,
) {
  final ranges = <_TimeRange>[];
  for (final availability in model.availability.values) {
    final availabilityRange = _resolveRange(
      availability.start,
      availability.end,
      model.collection,
    );
    if (availabilityRange == null) continue;
    if (availability.windows.isEmpty) {
      final clipped = _clipRange(availabilityRange, rangeStart, rangeEnd);
      if (clipped != null) ranges.add(clipped);
    }
    for (final window in availability.windows) {
      final windowRange = _resolveRange(
        window.start,
        window.end,
        model.collection,
      );
      if (windowRange == null) continue;
      final constrained = _intersectRange(windowRange, availabilityRange);
      if (constrained == null) {
        continue;
      }
      final clipped = _clipRange(constrained, rangeStart, rangeEnd);
      if (clipped != null) {
        ranges.add(clipped);
      }
    }
  }
  return _mergeRanges(ranges);
}

List<_TypedRange> _buildTypedRanges({
  required DateTime rangeStart,
  required DateTime rangeEnd,
  required List<_TimeRange> busyRanges,
  required List<_TimeRange> availabilityRanges,
}) {
  final hasAvailability = availabilityRanges.isNotEmpty;
  final base = <_TypedRange>[];
  if (hasAvailability) {
    final unavailable = _invertRanges(rangeStart, rangeEnd, availabilityRanges);
    base
      ..addAll(
        unavailable.map(
          (range) => _TypedRange(
            range: range,
            type: CalendarFreeBusyType.busyUnavailable,
          ),
        ),
      )
      ..addAll(
        availabilityRanges.map(
          (range) => _TypedRange(range: range, type: CalendarFreeBusyType.free),
        ),
      );
  } else {
    base.add(
      _TypedRange(
        range: _TimeRange(start: rangeStart, end: rangeEnd),
        type: CalendarFreeBusyType.free,
      ),
    );
  }
  var typedRanges = _mergeTypedRanges(base);
  for (final busy in busyRanges) {
    typedRanges = _applyBusyRange(typedRanges, busy);
  }
  return typedRanges;
}

List<_TypedRange> _applyBusyRange(List<_TypedRange> current, _TimeRange busy) {
  final next = <_TypedRange>[];
  for (final segment in current) {
    if (!segment.range.overlaps(busy)) {
      next.add(segment);
      continue;
    }
    if (!segment.type.isFree) {
      next.add(segment);
      continue;
    }
    final DateTime overlapStart = _maxDateTime(segment.range.start, busy.start);
    final DateTime overlapEnd = _minDateTime(segment.range.end, busy.end);
    if (segment.range.start.isBefore(overlapStart)) {
      next.add(
        segment.copyWith(
          range: _TimeRange(start: segment.range.start, end: overlapStart),
        ),
      );
    }
    if (overlapEnd.isAfter(overlapStart)) {
      next.add(
        _TypedRange(
          range: _TimeRange(start: overlapStart, end: overlapEnd),
          type: CalendarFreeBusyType.busy,
        ),
      );
    }
    if (segment.range.end.isAfter(overlapEnd)) {
      next.add(
        segment.copyWith(
          range: _TimeRange(start: overlapEnd, end: segment.range.end),
        ),
      );
    }
  }
  return _mergeTypedRanges(next);
}

List<_TypedRange> _mergeTypedRanges(List<_TypedRange> ranges) {
  if (ranges.isEmpty) {
    return ranges;
  }
  final sorted = ranges.toList()
    ..sort((a, b) => a.range.start.compareTo(b.range.start));
  final merged = <_TypedRange>[];
  var current = sorted.first;
  for (final range in sorted.skip(1)) {
    if (current.type != range.type ||
        range.range.start.isAfter(current.range.end)) {
      merged.add(current);
      current = range;
      continue;
    }
    final DateTime end = range.range.end.isAfter(current.range.end)
        ? range.range.end
        : current.range.end;
    current = current.copyWith(
      range: _TimeRange(start: current.range.start, end: end),
    );
  }
  merged.add(current);
  return merged;
}

List<_TimeRange> _invertRanges(
  DateTime rangeStart,
  DateTime rangeEnd,
  List<_TimeRange> ranges,
) {
  if (ranges.isEmpty) {
    return <_TimeRange>[_TimeRange(start: rangeStart, end: rangeEnd)];
  }
  final merged = _mergeRanges(ranges);
  final gaps = <_TimeRange>[];
  var cursor = rangeStart;
  for (final range in merged) {
    final DateTime start = _maxDateTime(range.start, rangeStart);
    final DateTime end = _minDateTime(range.end, rangeEnd);
    if (end.isBefore(rangeStart)) {
      continue;
    }
    if (start.isAfter(rangeEnd)) {
      break;
    }
    if (cursor.isBefore(start)) {
      gaps.add(_TimeRange(start: cursor, end: start));
    }
    if (end.isAfter(cursor)) {
      cursor = end;
    }
  }
  if (cursor.isBefore(rangeEnd)) {
    gaps.add(_TimeRange(start: cursor, end: rangeEnd));
  }
  return gaps;
}

List<_TimeRange> _mergeRanges(List<_TimeRange> ranges) {
  if (ranges.isEmpty) {
    return ranges;
  }
  final sorted = ranges.toList()..sort((a, b) => a.start.compareTo(b.start));
  final merged = <_TimeRange>[];
  var current = sorted.first;
  for (final range in sorted.skip(1)) {
    if (range.start.isAfter(current.end)) {
      merged.add(current);
      current = range;
      continue;
    }
    final DateTime end = range.end.isAfter(current.end)
        ? range.end
        : current.end;
    current = _TimeRange(start: current.start, end: end);
  }
  merged.add(current);
  return merged;
}

_TimeRange? _clipRange(
  _TimeRange range,
  DateTime rangeStart,
  DateTime rangeEnd,
) {
  final DateTime start = _maxDateTime(range.start, rangeStart);
  final DateTime end = _minDateTime(range.end, rangeEnd);
  if (!end.isAfter(start)) {
    return null;
  }
  return _TimeRange(start: start, end: end);
}

_TimeRange? _intersectRange(_TimeRange first, _TimeRange second) {
  final DateTime start = _maxDateTime(first.start, second.start);
  final DateTime end = _minDateTime(first.end, second.end);
  if (!end.isAfter(start)) {
    return null;
  }
  return _TimeRange(start: start, end: end);
}

DateTime _maxDateTime(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

DateTime _minDateTime(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

class _TimeRange {
  const _TimeRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool overlaps(_TimeRange other) =>
      start.isBefore(other.end) && end.isAfter(other.start);
}

class _TypedRange {
  const _TypedRange({required this.range, required this.type});

  final _TimeRange range;
  final CalendarFreeBusyType type;

  _TypedRange copyWith({_TimeRange? range, CalendarFreeBusyType? type}) =>
      _TypedRange(range: range ?? this.range, type: type ?? this.type);
}
