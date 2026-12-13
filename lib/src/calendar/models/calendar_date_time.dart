// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

part 'calendar_date_time.freezed.dart';
part 'calendar_date_time.g.dart';

const int _calendarDateTimeTypeId = 41;
const int _calendarDateTimeValueField = 0;
const int _calendarDateTimeTzidField = 1;
const int _calendarDateTimeIsAllDayField = 2;
const int _calendarDateTimeIsFloatingField = 3;
const bool _calendarDateTimeDefaultAllDay = false;
const bool _calendarDateTimeDefaultFloating = false;

const int _calendarWeekdayTypeId = 42;
const int _calendarWeekdayMondayField = 0;
const int _calendarWeekdayTuesdayField = 1;
const int _calendarWeekdayWednesdayField = 2;
const int _calendarWeekdayThursdayField = 3;
const int _calendarWeekdayFridayField = 4;
const int _calendarWeekdaySaturdayField = 5;
const int _calendarWeekdaySundayField = 6;

const String _calendarWeekdayMondayIcs = 'MO';
const String _calendarWeekdayTuesdayIcs = 'TU';
const String _calendarWeekdayWednesdayIcs = 'WE';
const String _calendarWeekdayThursdayIcs = 'TH';
const String _calendarWeekdayFridayIcs = 'FR';
const String _calendarWeekdaySaturdayIcs = 'SA';
const String _calendarWeekdaySundayIcs = 'SU';

const CalendarWeekday _calendarWeekdayFallback = CalendarWeekday.monday;

const int _recurrenceWeekdayTypeId = 43;
const int _recurrenceWeekdayDayField = 0;
const int _recurrenceWeekdayPositionField = 1;

const int _recurrenceRangeTypeId = 44;
const int _recurrenceRangeThisAndFutureField = 0;
const int _recurrenceRangeThisAndPriorField = 1;

const String _recurrenceRangeThisAndFutureIcs = 'THISANDFUTURE';
const String _recurrenceRangeThisAndPriorIcs = 'THISANDPRIOR';

const RecurrenceRange _recurrenceRangeFallback = RecurrenceRange.thisAndFuture;

@freezed
@HiveType(typeId: _calendarDateTimeTypeId)
abstract class CalendarDateTime with _$CalendarDateTime {
  const factory CalendarDateTime({
    @HiveField(_calendarDateTimeValueField) required DateTime value,
    @HiveField(_calendarDateTimeTzidField) String? tzid,
    @HiveField(_calendarDateTimeIsAllDayField)
    @Default(_calendarDateTimeDefaultAllDay)
    bool isAllDay,
    @HiveField(_calendarDateTimeIsFloatingField)
    @Default(_calendarDateTimeDefaultFloating)
    bool isFloating,
  }) = _CalendarDateTime;

  factory CalendarDateTime.fromJson(Map<String, dynamic> json) =>
      _$CalendarDateTimeFromJson(json);
}

timezone.Location? calendarTimeZoneLocation(
  String id, {
  bool initializeTimeZoneDatabase = true,
}) {
  if (id == 'UTC' || id == timezone.UTC.name) return timezone.UTC;
  if (timezone.timeZoneDatabase.locations.isEmpty) {
    if (!initializeTimeZoneDatabase) return null;
    timezone_data.initializeTimeZones();
  }
  return timezone.timeZoneDatabase.locations[id];
}

extension CalendarDateTimeResolution on CalendarDateTime {
  DateTime? resolvedInstant({
    Duration? definedOffset,
    bool initializeTimeZoneDatabase = true,
  }) {
    if (isAllDay || isFloating) {
      return value;
    }
    final String? normalizedTimeZone = tzid?.trim();
    if (normalizedTimeZone == null || normalizedTimeZone.isEmpty) {
      return value.isUtc ? value : value.toUtc();
    }
    if (definedOffset != null) {
      return DateTime.utc(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
        value.millisecond,
        value.microsecond,
      ).subtract(definedOffset);
    }
    final location = calendarTimeZoneLocation(
      normalizedTimeZone,
      initializeTimeZoneDatabase: initializeTimeZoneDatabase,
    );
    if (location == null) return null;
    final timezone.TZDateTime resolved = timezone.TZDateTime(
      location,
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
      value.second,
      value.millisecond,
      value.microsecond,
    ).toUtc();
    final period = location.lookupTimeZone(resolved.millisecondsSinceEpoch);
    final previous = location.lookupTimeZone(period.start - 1);
    if (previous.timeZone.offset > period.timeZone.offset) {
      final earlier = DateTime.utc(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
        value.millisecond,
        value.microsecond,
      ).subtract(previous.timeZone.offset);
      final milliseconds = earlier.millisecondsSinceEpoch;
      if (milliseconds >= previous.start && milliseconds < period.start) {
        return earlier;
      }
    }
    return DateTime.fromMicrosecondsSinceEpoch(
      resolved.microsecondsSinceEpoch,
      isUtc: true,
    );
  }
}

extension CalendarCivilDateOperations on DateTime {
  DateTime gridClockAt(int hour, int minute) {
    return DateTime.utc(year, month, day, hour, minute);
  }

  DateTime endForGridLabel(Duration duration) {
    if (!isUtc) {
      final displayed = copyWith(isUtc: true);
      if (displayed != add(Duration.zero).copyWith(isUtc: true)) {
        return displayed.add(duration);
      }
    }
    return add(duration);
  }

  DateTime addCalendarDays(int days) {
    final DateTime civilResult = DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
      microsecond,
    ).add(Duration(days: days));
    return isUtc
        ? civilResult
        : DateTime(
            civilResult.year,
            civilResult.month,
            civilResult.day,
            civilResult.hour,
            civilResult.minute,
            civilResult.second,
            civilResult.millisecond,
            civilResult.microsecond,
          );
  }

  int calendarDaysSince(DateTime earlier) {
    final DateTime civilDate = DateTime.utc(year, month, day);
    final DateTime earlierCivilDate = DateTime.utc(
      earlier.year,
      earlier.month,
      earlier.day,
    );
    return civilDate.difference(earlierCivilDate).inDays;
  }
}

final class CalendarDisplayTimeZone {
  const CalendarDisplayTimeZone.device() : _location = null;

  const CalendarDisplayTimeZone._(this._location);

  static CalendarDisplayTimeZone? named(String id) {
    final location = calendarTimeZoneLocation(id);
    return location == null ? null : CalendarDisplayTimeZone._(location);
  }

  final timezone.Location? _location;

  bool get followsDevice => _location == null;
  String? get id => _location?.name;

  DateTime forStorage(DateTime instant, {bool floating = false}) {
    if (floating) {
      return const CalendarDisplayTimeZone.device().wallTime(instant);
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
    return instant is timezone.TZDateTime
        ? DateTime.fromMicrosecondsSinceEpoch(instant.microsecondsSinceEpoch)
        : instant.toLocal();
  }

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

  String offsetLabel(DateTime date) {
    final offset = wallTime(
      DateTime.utc(date.year, date.month, date.day, 12),
    ).timeZoneOffset;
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
      other is CalendarDisplayTimeZone && other._location == _location;

  @override
  int get hashCode => _location.hashCode;
}

@HiveType(typeId: _calendarWeekdayTypeId)
enum CalendarWeekday {
  @HiveField(_calendarWeekdayMondayField)
  monday,
  @HiveField(_calendarWeekdayTuesdayField)
  tuesday,
  @HiveField(_calendarWeekdayWednesdayField)
  wednesday,
  @HiveField(_calendarWeekdayThursdayField)
  thursday,
  @HiveField(_calendarWeekdayFridayField)
  friday,
  @HiveField(_calendarWeekdaySaturdayField)
  saturday,
  @HiveField(_calendarWeekdaySundayField)
  sunday;

  bool get isMonday => this == CalendarWeekday.monday;
  bool get isTuesday => this == CalendarWeekday.tuesday;
  bool get isWednesday => this == CalendarWeekday.wednesday;
  bool get isThursday => this == CalendarWeekday.thursday;
  bool get isFriday => this == CalendarWeekday.friday;
  bool get isSaturday => this == CalendarWeekday.saturday;
  bool get isSunday => this == CalendarWeekday.sunday;

  int get isoValue => switch (this) {
    CalendarWeekday.monday => DateTime.monday,
    CalendarWeekday.tuesday => DateTime.tuesday,
    CalendarWeekday.wednesday => DateTime.wednesday,
    CalendarWeekday.thursday => DateTime.thursday,
    CalendarWeekday.friday => DateTime.friday,
    CalendarWeekday.saturday => DateTime.saturday,
    CalendarWeekday.sunday => DateTime.sunday,
  };

  String get icsValue => switch (this) {
    CalendarWeekday.monday => _calendarWeekdayMondayIcs,
    CalendarWeekday.tuesday => _calendarWeekdayTuesdayIcs,
    CalendarWeekday.wednesday => _calendarWeekdayWednesdayIcs,
    CalendarWeekday.thursday => _calendarWeekdayThursdayIcs,
    CalendarWeekday.friday => _calendarWeekdayFridayIcs,
    CalendarWeekday.saturday => _calendarWeekdaySaturdayIcs,
    CalendarWeekday.sunday => _calendarWeekdaySundayIcs,
  };

  static CalendarWeekday fromIsoValue(int value) => switch (value) {
    DateTime.monday => CalendarWeekday.monday,
    DateTime.tuesday => CalendarWeekday.tuesday,
    DateTime.wednesday => CalendarWeekday.wednesday,
    DateTime.thursday => CalendarWeekday.thursday,
    DateTime.friday => CalendarWeekday.friday,
    DateTime.saturday => CalendarWeekday.saturday,
    DateTime.sunday => CalendarWeekday.sunday,
    _ => _calendarWeekdayFallback,
  };

  static CalendarWeekday? fromIcsValue(String? value) => switch (value) {
    _calendarWeekdayMondayIcs => CalendarWeekday.monday,
    _calendarWeekdayTuesdayIcs => CalendarWeekday.tuesday,
    _calendarWeekdayWednesdayIcs => CalendarWeekday.wednesday,
    _calendarWeekdayThursdayIcs => CalendarWeekday.thursday,
    _calendarWeekdayFridayIcs => CalendarWeekday.friday,
    _calendarWeekdaySaturdayIcs => CalendarWeekday.saturday,
    _calendarWeekdaySundayIcs => CalendarWeekday.sunday,
    _ => null,
  };
}

@freezed
@HiveType(typeId: _recurrenceWeekdayTypeId)
abstract class RecurrenceWeekday with _$RecurrenceWeekday {
  const factory RecurrenceWeekday({
    @HiveField(_recurrenceWeekdayDayField) required CalendarWeekday weekday,
    @HiveField(_recurrenceWeekdayPositionField) int? position,
  }) = _RecurrenceWeekday;

  factory RecurrenceWeekday.fromJson(Map<String, dynamic> json) =>
      _$RecurrenceWeekdayFromJson(json);
}

@HiveType(typeId: _recurrenceRangeTypeId)
enum RecurrenceRange {
  @HiveField(_recurrenceRangeThisAndFutureField)
  thisAndFuture,
  @HiveField(_recurrenceRangeThisAndPriorField)
  thisAndPrior;

  bool get isThisAndFuture => this == RecurrenceRange.thisAndFuture;
  bool get isThisAndPrior => this == RecurrenceRange.thisAndPrior;

  String get icsValue => switch (this) {
    RecurrenceRange.thisAndFuture => _recurrenceRangeThisAndFutureIcs,
    RecurrenceRange.thisAndPrior => _recurrenceRangeThisAndPriorIcs,
  };

  static RecurrenceRange fromIcsValue(String? value) => switch (value) {
    _recurrenceRangeThisAndFutureIcs => RecurrenceRange.thisAndFuture,
    _recurrenceRangeThisAndPriorIcs => RecurrenceRange.thisAndPrior,
    _ => _recurrenceRangeFallback,
  };
}
