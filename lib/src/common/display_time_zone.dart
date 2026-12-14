// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

void ensureTimeZonesInitialized() {
  if (timezone.timeZoneDatabase.locations.isEmpty) {
    timezone_data.initializeTimeZones();
  }
}

String displayTimeZoneId(String id) => id == 'UTC' ? timezone.UTC.name : id;

timezone.Location? timeZoneLocation(
  String id, {
  bool initializeTimeZoneDatabase = true,
}) {
  if (displayTimeZoneId(id) == timezone.UTC.name) return timezone.UTC;
  if (initializeTimeZoneDatabase) ensureTimeZonesInitialized();
  return timezone.timeZoneDatabase.locations[id];
}

final class DisplayTimeZone {
  const DisplayTimeZone.device() : _location = null;

  const DisplayTimeZone._(this._location);

  static DisplayTimeZone? named(String id) {
    final location = timeZoneLocation(id);
    return location == null ? null : DisplayTimeZone._(location);
  }

  final timezone.Location? _location;

  bool get followsDevice => _location == null;
  String? get id => _location?.name;

  DateTime forStorage(DateTime instant, {bool floating = false}) {
    if (floating) {
      return const DisplayTimeZone.device().wallTime(instant);
    }
    if (followsDevice) return instant;
    return DateTime.fromMicrosecondsSinceEpoch(
      instant.microsecondsSinceEpoch,
      isUtc: true,
    );
  }

  DateTime display(DateTime instant) {
    final location = _location;
    if (location != null) return timezone.TZDateTime.from(instant, location);
    return DateTime.fromMicrosecondsSinceEpoch(instant.microsecondsSinceEpoch);
  }

  DateTime inputClock(DateTime instant) {
    final value = display(instant);
    return followsDevice ? value : value.copyWith(isUtc: true);
  }

  DateTime? displayOptional(DateTime? instant) =>
      instant == null ? null : display(instant);

  DateTime dayStart(DateTime date, {int daysLater = 0}) =>
      wallTime(DateTime.utc(date.year, date.month, date.day + daysLater));

  DateTime wallTime(DateTime date, {int? hour, int? minute}) {
    final location = _location;
    return location == null
        ? DateTime(
            date.year,
            date.month,
            date.day,
            hour ?? date.hour,
            minute ?? date.minute,
            date.second,
            date.millisecond,
            date.microsecond,
          )
        : timezone.TZDateTime(
            location,
            date.year,
            date.month,
            date.day,
            hour ?? date.hour,
            minute ?? date.minute,
            date.second,
            date.millisecond,
            date.microsecond,
          );
  }

  DateTime? resolveSlot(DateTime? clock, {DateTime? preferredInstant}) {
    if (clock == null) return null;
    if (preferredInstant != null) {
      final preferred = display(preferredInstant);
      if (preferred.copyWith(isUtc: true) == clock.copyWith(isUtc: true)) {
        return preferred;
      }
    }
    if (clock is timezone.TZDateTime
        ? clock.location == _location
        : followsDevice && !clock.isUtc) {
      return clock;
    }
    final resolved = wallTime(clock);
    return resolved.copyWith(isUtc: true) == clock.copyWith(isUtc: true)
        ? resolved
        : null;
  }

  DateTime? resolveSlotInRange(
    DateTime? clock, {
    required DateTime preferredInstant,
    required DateTime earliest,
    required DateTime latest,
  }) {
    if (clock == null) return null;
    final civil = clock.copyWith(isUtc: true);
    for (final offset in {
      display(preferredInstant).timeZoneOffset,
      display(earliest).timeZoneOffset,
      display(latest).timeZoneOffset,
    }) {
      final candidate = display(civil.subtract(offset));
      if (!candidate.isBefore(earliest) &&
          !candidate.isAfter(latest) &&
          candidate.copyWith(isUtc: true) == civil) {
        return candidate;
      }
    }
    final resolved = resolveSlot(clock, preferredInstant: preferredInstant);
    if (resolved == null) return null;
    if (resolved.isBefore(earliest)) return earliest;
    if (resolved.isAfter(latest)) return latest;
    return resolved;
  }

  String offsetLabel(DateTime date) {
    final offset = wallTime(
      DateTime.utc(date.year, date.month, date.day, 12),
    ).timeZoneOffset;
    return formatOffset(offset);
  }

  static String formatOffset(Duration offset) {
    if (offset == Duration.zero) return 'UTC';
    final minutes = offset.inMinutes.abs();
    final hours = minutes ~/ Duration.minutesPerHour;
    final remainder = minutes % Duration.minutesPerHour;
    final suffix = remainder == 0
        ? ''
        : ':${remainder.toString().padLeft(2, '0')}';
    return 'UTC${offset.isNegative ? '−' : '+'}$hours$suffix';
  }

  @override
  bool operator ==(Object other) =>
      other is DisplayTimeZone && other._location == _location;

  @override
  int get hashCode => _location.hashCode;
}
