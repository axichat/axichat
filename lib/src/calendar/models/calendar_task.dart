// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';
import 'package:uuid/uuid.dart';

import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/calendar/models/calendar_checklist_item.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_item.dart';
import 'package:axichat/src/calendar/models/calendar_meeting.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';

export 'calendar_checklist_item.dart';

part 'calendar_task.freezed.dart';
part 'calendar_task.g.dart';

const int _taskOccurrenceOverrideRecurrenceIdField = 10;
const int _taskOccurrenceOverrideRangeField = 11;
const int _taskOccurrenceOverrideRawPropertiesField = 12;
const int _taskOccurrenceOverrideRawComponentsField = 13;

const int _recurrenceRuleBySecondsField = 5;
const int _recurrenceRuleByMinutesField = 6;
const int _recurrenceRuleByHoursField = 7;
const int _recurrenceRuleByDaysField = 8;
const int _recurrenceRuleByMonthDaysField = 9;
const int _recurrenceRuleByYearDaysField = 10;
const int _recurrenceRuleByWeekNumbersField = 11;
const int _recurrenceRuleByMonthsField = 12;
const int _recurrenceRuleBySetPositionsField = 13;
const int _recurrenceRuleWeekStartField = 14;
const int _recurrenceRuleRDatesField = 15;
const int _recurrenceRuleExDatesField = 16;
const int _recurrenceRuleRawPropertiesField = 17;
const int _recurrenceRuleUntilIsDateField = 18;
const bool _recurrenceRuleUntilIsDateDefault = false;

const int _calendarTaskIcsMetaField = 17;
const int _calendarTaskReadField = 18;

const List<CalendarDateTime> _emptyCalendarDateTimes = <CalendarDateTime>[];
const List<CalendarRawProperty> _emptyCalendarRawProperties =
    <CalendarRawProperty>[];
const List<CalendarRawComponent> _emptyCalendarRawComponents =
    <CalendarRawComponent>[];
const Map<String, TaskOccurrenceOverride> _emptyTaskOccurrenceOverrides =
    <String, TaskOccurrenceOverride>{};
const Uuid _calendarTaskCopyIdGenerator = Uuid();

@freezed
@HiveType(typeId: 36)
abstract class TaskOccurrenceOverride with _$TaskOccurrenceOverride {
  const factory TaskOccurrenceOverride({
    @HiveField(0) DateTime? scheduledTime,
    @HiveField(1) Duration? duration,
    @HiveField(2) DateTime? endDate,
    @HiveField(3) bool? isCancelled,
    @HiveField(4) TaskPriority? priority,
    @HiveField(5) bool? isCompleted,
    @HiveField(6) String? title,
    @HiveField(7) String? description,
    @HiveField(8) String? location,
    @HiveField(9) List<TaskChecklistItem>? checklist,
    @HiveField(_taskOccurrenceOverrideRecurrenceIdField)
    CalendarDateTime? recurrenceId,
    @HiveField(_taskOccurrenceOverrideRangeField) RecurrenceRange? range,
    @HiveField(_taskOccurrenceOverrideRawPropertiesField)
    @Default(_emptyCalendarRawProperties)
    List<CalendarRawProperty> rawProperties,
    @HiveField(_taskOccurrenceOverrideRawComponentsField)
    @Default(_emptyCalendarRawComponents)
    List<CalendarRawComponent> rawComponents,
  }) = _TaskOccurrenceOverride;

  factory TaskOccurrenceOverride.fromJson(Map<String, dynamic> json) =>
      _$TaskOccurrenceOverrideFromJson(json);
}

extension TaskOccurrenceOverrideValues on TaskOccurrenceOverride {
  bool get isEmpty {
    final bool isCancelled = this.isCancelled ?? false;
    return !isCancelled &&
        scheduledTime == null &&
        duration == null &&
        endDate == null &&
        priority == null &&
        isCompleted == null &&
        title == null &&
        description == null &&
        location == null &&
        recurrenceId == null &&
        range == null &&
        (checklist == null || checklist!.isEmpty) &&
        rawProperties.isEmpty &&
        rawComponents.isEmpty;
  }
}

@HiveType(typeId: 35)
enum RecurrenceFrequency {
  @HiveField(0)
  none,
  @HiveField(1)
  daily,
  @HiveField(2)
  weekdays,
  @HiveField(3)
  weekly,
  @HiveField(4)
  monthly,
  @HiveField(5)
  yearly,
}

@freezed
@HiveType(typeId: 34)
abstract class RecurrenceRule with _$RecurrenceRule {
  const factory RecurrenceRule({
    @HiveField(0) required RecurrenceFrequency frequency,
    @HiveField(1) @Default(1) int interval,
    @HiveField(2) List<int>? byWeekdays,
    @HiveField(3) DateTime? until,
    @HiveField(
      _recurrenceRuleUntilIsDateField,
      defaultValue: _recurrenceRuleUntilIsDateDefault,
    )
    @Default(_recurrenceRuleUntilIsDateDefault)
    bool untilIsDate,
    @HiveField(4) int? count,
    @HiveField(_recurrenceRuleBySecondsField) List<int>? bySeconds,
    @HiveField(_recurrenceRuleByMinutesField) List<int>? byMinutes,
    @HiveField(_recurrenceRuleByHoursField) List<int>? byHours,
    @HiveField(_recurrenceRuleByDaysField) List<RecurrenceWeekday>? byDays,
    @HiveField(_recurrenceRuleByMonthDaysField) List<int>? byMonthDays,
    @HiveField(_recurrenceRuleByYearDaysField) List<int>? byYearDays,
    @HiveField(_recurrenceRuleByWeekNumbersField) List<int>? byWeekNumbers,
    @HiveField(_recurrenceRuleByMonthsField) List<int>? byMonths,
    @HiveField(_recurrenceRuleBySetPositionsField) List<int>? bySetPositions,
    @HiveField(_recurrenceRuleWeekStartField) CalendarWeekday? weekStart,
    @HiveField(
      _recurrenceRuleRDatesField,
      defaultValue: _emptyCalendarDateTimes,
    )
    @Default(_emptyCalendarDateTimes)
    List<CalendarDateTime> rDates,
    @HiveField(
      _recurrenceRuleExDatesField,
      defaultValue: _emptyCalendarDateTimes,
    )
    @Default(_emptyCalendarDateTimes)
    List<CalendarDateTime> exDates,
    @HiveField(
      _recurrenceRuleRawPropertiesField,
      defaultValue: _emptyCalendarRawProperties,
    )
    @Default(_emptyCalendarRawProperties)
    List<CalendarRawProperty> rawProperties,
  }) = _RecurrenceRule;

  const RecurrenceRule._();

  factory RecurrenceRule.fromJson(Map<String, dynamic> json) =>
      _$RecurrenceRuleFromJson(json);

  static const RecurrenceRule none = RecurrenceRule(
    frequency: RecurrenceFrequency.none,
    interval: 1,
    until: null,
    count: null,
    bySeconds: null,
    byMinutes: null,
    byHours: null,
    byDays: null,
    byMonthDays: null,
    byYearDays: null,
    byWeekNumbers: null,
    byMonths: null,
    bySetPositions: null,
    weekStart: null,
    rDates: _emptyCalendarDateTimes,
    exDates: _emptyCalendarDateTimes,
    rawProperties: _emptyCalendarRawProperties,
  );

  bool get isNone => frequency == RecurrenceFrequency.none;

  bool get hasRecurrenceData =>
      !isNone ||
      rDates.isNotEmpty ||
      exDates.isNotEmpty ||
      rawProperties.isNotEmpty;

  RecurrenceRule? get nonEmpty => hasRecurrenceData ? this : null;

  bool hasValidNumericValues({RecurrenceRule? previous}) {
    bool inRange(
      List<int>? values,
      List<int>? previousValues,
      int minimum,
      int maximum, {
      bool allowNegative = false,
    }) =>
        previous != null && listEquals(values, previousValues) ||
        values == null ||
        values.every(
          (value) =>
              value >= minimum && value <= maximum ||
              allowNegative && value >= -maximum && value <= -minimum,
        );

    return (interval == previous?.interval || interval > 0) &&
        (count == previous?.count || count == null || count! > 0) &&
        inRange(byWeekdays, previous?.byWeekdays, 1, 7) &&
        inRange(bySeconds, previous?.bySeconds, 0, 60) &&
        inRange(byMinutes, previous?.byMinutes, 0, 59) &&
        inRange(byHours, previous?.byHours, 0, 23) &&
        inRange(
          byMonthDays,
          previous?.byMonthDays,
          1,
          31,
          allowNegative: true,
        ) &&
        inRange(
          byYearDays,
          previous?.byYearDays,
          1,
          366,
          allowNegative: true,
        ) &&
        inRange(
          byWeekNumbers,
          previous?.byWeekNumbers,
          1,
          53,
          allowNegative: true,
        ) &&
        inRange(byMonths, previous?.byMonths, 1, 12) &&
        inRange(
          bySetPositions,
          previous?.bySetPositions,
          1,
          366,
          allowNegative: true,
        ) &&
        (previous != null && listEquals(byDays, previous.byDays) ||
            byDays == null ||
            byDays!.every(
              (value) =>
                  value.position == null ||
                  value.position! >= -53 &&
                      value.position! <= 53 &&
                      value.position != 0,
            ));
  }

  void validateImportedValues() {
    if (!hasValidNumericValues()) {
      throw const FormatException('Invalid recurrence numeric value.');
    }
    CalendarGeo.validateProperties(rawProperties);
    validateProperties(rawProperties);
  }

  static void validateJsonNumbers(Map<String, dynamic> json) {
    void validate(Object? value) {
      if (value != null && value is! int) {
        throw const FormatException('Recurrence JSON values must be integers.');
      }
    }

    validate(json['count']);
    validate(json['interval']);
    for (final field in [
      'by_weekdays',
      'by_seconds',
      'by_minutes',
      'by_hours',
      'by_month_days',
      'by_year_days',
      'by_week_numbers',
      'by_months',
      'by_set_positions',
    ]) {
      if (json[field] case final List<dynamic> values) {
        if (values.any((value) => value is! int)) {
          throw const FormatException(
            'Recurrence JSON values must be integers.',
          );
        }
      }
    }
    if (json['by_days'] case final List<dynamic> days) {
      for (final day in days.whereType<Map<String, dynamic>>()) {
        validate(day['position']);
      }
    }
  }

  static void validateProperties(Iterable<CalendarRawProperty> properties) {
    int integer(String raw, {bool signed = false}) {
      final value = raw.trim();
      if (!RegExp(signed ? r'^[+-]?[0-9]+$' : r'^[0-9]+$').hasMatch(value)) {
        throw const FormatException('Invalid recurrence numeric value.');
      }
      final parsed = int.tryParse(value);
      if (parsed == null) {
        throw const FormatException('Invalid recurrence numeric value.');
      }
      return parsed;
    }

    List<int> integers(String raw, {bool signed = false}) => raw
        .split(',')
        .map((value) => integer(value, signed: signed))
        .toList(growable: false);

    List<RecurrenceWeekday> weekdays(String raw) => raw
        .split(',')
        .map((value) {
          final match = RegExp(
            r'^([+-]?[0-9]+)?([A-Z]{2})$',
          ).firstMatch(value.trim().toUpperCase());
          if (match == null) {
            throw const FormatException('Invalid recurrence weekday.');
          }
          final weekday = CalendarWeekday.fromIcsValue(match.group(2));
          if (weekday == null) {
            throw const FormatException('Invalid recurrence weekday.');
          }
          final position = match.group(1);
          return RecurrenceWeekday(
            weekday: weekday,
            position: position == null ? null : integer(position, signed: true),
          );
        })
        .toList(growable: false);

    for (final property in properties) {
      if (property.name.toUpperCase() != 'RRULE') continue;
      for (final part in property.value.split(';')) {
        final separator = part.indexOf('=');
        final name = (separator < 0 ? part : part.substring(0, separator))
            .trim()
            .toUpperCase();
        final value = separator < 0 ? '' : part.substring(separator + 1);
        final rule = switch (name) {
          'COUNT' => none.copyWith(count: integer(value)),
          'INTERVAL' => none.copyWith(interval: integer(value)),
          'BYSECOND' => none.copyWith(bySeconds: integers(value)),
          'BYMINUTE' => none.copyWith(byMinutes: integers(value)),
          'BYHOUR' => none.copyWith(byHours: integers(value)),
          'BYDAY' => none.copyWith(byDays: weekdays(value)),
          'BYMONTHDAY' => none.copyWith(
            byMonthDays: integers(value, signed: true),
          ),
          'BYYEARDAY' => none.copyWith(
            byYearDays: integers(value, signed: true),
          ),
          'BYWEEKNO' => none.copyWith(
            byWeekNumbers: integers(value, signed: true),
          ),
          'BYMONTH' => none.copyWith(byMonths: integers(value)),
          'BYSETPOS' => none.copyWith(
            bySetPositions: integers(value, signed: true),
          ),
          _ => null,
        };
        if (rule?.hasValidNumericValues() == false) {
          throw const FormatException('Invalid recurrence numeric value.');
        }
      }
    }
  }

  static void validateComponent(CalendarRawComponent component) {
    if (const <String>{
      'VTODO',
      'VEVENT',
      'VJOURNAL',
      'VAVAILABILITY',
      'AVAILABLE',
      'STANDARD',
      'DAYLIGHT',
    }.contains(component.name.toUpperCase())) {
      validateProperties(component.properties);
    }
    for (final child in component.components) {
      validateComponent(child);
    }
  }

  static void validateMetadata(CalendarIcsMeta? meta) {
    if (meta == null) return;
    validateProperties(meta.rawProperties);
    for (final component in meta.rawComponents) {
      validateComponent(component);
    }
  }

  bool hasSameEditableValues(RecurrenceRule? other) {
    if (other == null) {
      return false;
    }
    return copyWith(
          untilIsDate: false,
          weekStart: null,
          rawProperties: _emptyCalendarRawProperties,
        ) ==
        other.copyWith(
          untilIsDate: false,
          weekStart: null,
          rawProperties: _emptyCalendarRawProperties,
        );
  }
}

@HiveType(typeId: 31)
enum TaskPriority {
  @HiveField(0)
  none,
  @HiveField(1)
  important,
  @HiveField(2)
  urgent,
  @HiveField(3)
  critical,
}

@freezed
@HiveType(typeId: 30)
abstract class CalendarTask
    with _$CalendarTask, Reminder
    implements CalendarItemBase {
  const factory CalendarTask({
    @HiveField(0) required String id,
    @HiveField(1) required String title,
    @HiveField(2) String? description,
    @HiveField(3) DateTime? scheduledTime,
    @HiveField(4) Duration? duration,
    @HiveField(5) @Default(false) bool isCompleted,
    @HiveField(6) required DateTime createdAt,
    @HiveField(7) required DateTime modifiedAt,
    @HiveField(8) String? location,
    @HiveField(9) DateTime? deadline,
    @HiveField(10) TaskPriority? priority,
    // Legacy field: kept for Hive backward compatibility. Use computedStartHour
    // getter instead. This field is excluded from JSON serialization.
    // ignore: invalid_annotation_target
    @JsonKey(includeToJson: false) @HiveField(11) double? startHour,
    @HiveField(12) DateTime? endDate,
    @HiveField(13) RecurrenceRule? recurrence,
    @HiveField(14)
    @Default({})
    Map<String, TaskOccurrenceOverride> occurrenceOverrides,
    @HiveField(15) ReminderPreferences? reminders,
    @HiveField(16, defaultValue: <TaskChecklistItem>[])
    @Default([])
    List<TaskChecklistItem> checklist,
    @HiveField(_calendarTaskIcsMetaField) CalendarIcsMeta? icsMeta,
    @HiveField(_calendarTaskReadField, defaultValue: false)
    @Default(false)
    bool isRead,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    CalendarMeeting? meeting,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    String? occurrenceSeriesId,
  }) = _CalendarTask;

  factory CalendarTask.fromJson(Map<String, dynamic> json) =>
      _$CalendarTaskFromJson(json);

  const CalendarTask._();

  @override
  CalendarItemType get itemType => CalendarItemType.task;

  @override
  String get reminderId => id;

  @override
  ReminderKind get reminderKind =>
      meeting == null ? ReminderKind.task : ReminderKind.meeting;

  @override
  String get reminderTitle => title;

  @override
  String? get reminderBody => description;

  @override
  ReminderPreferences get reminderPreferences => effectiveReminders;

  @override
  DateTime? get reminderStart => scheduledTime;

  @override
  DateTime? get reminderDeadline => deadline;

  @override
  bool get reminderActive =>
      meeting?.lifecycle.appearsOnCalendar ??
      (!isCompleted && icsMeta?.status?.isCancelled != true);

  void validateImportedValues() {
    icsMeta?.validateCoordinates();
    icsMeta?.validateAlarms();
    recurrence?.validateImportedValues();
    RecurrenceRule.validateMetadata(icsMeta);
    for (final override in occurrenceOverrides.values) {
      CalendarGeo.validateProperties(override.rawProperties);
      RecurrenceRule.validateProperties(override.rawProperties);
      for (final component in override.rawComponents) {
        CalendarGeo.validateComponent(component);
        RecurrenceRule.validateComponent(component);
        CalendarAlarm.validateComponent(component);
      }
    }
  }

  factory CalendarTask.create({
    required String title,
    String? description,
    DateTime? scheduledTime,
    Duration? duration,
    String? location,
    DateTime? deadline,
    DateTime? endDate,
    TaskPriority priority = TaskPriority.none,
    RecurrenceRule? recurrence,
    ReminderPreferences? reminders,
    List<TaskChecklistItem> checklist = const [],
    CalendarIcsMeta? icsMeta,
  }) {
    final now = DateTime.now();
    return CalendarTask(
      id: const Uuid().v4(),
      title: title,
      description: description,
      scheduledTime: scheduledTime,
      duration: duration,
      location: location,
      deadline: deadline,
      endDate: endDate,
      priority: priority == TaskPriority.none ? null : priority,
      startHour: null,
      recurrence: recurrence?.nonEmpty,
      occurrenceOverrides: const {},
      checklist: checklist,
      reminders: reminders?.normalized() ?? ReminderPreferences.defaults(),
      icsMeta: icsMeta,
      createdAt: now,
      modifiedAt: now,
    );
  }
}

extension CalendarTaskExtensions on CalendarTask {
  CalendarTask withImportedDateReferences({
    DateTime? Function(CalendarRawProperty)? readImportedDate,
  }) {
    final meta = icsMeta;
    if (meta == null) return this;
    List<CalendarRawProperty>? updated;
    for (final entry in meta.rawProperties.indexed) {
      final (index, property) = entry;
      final sourceDate = readImportedDate == null
          ? property.importedDate
          : readImportedDate(property);
      if (sourceDate == null) continue;
      final field = switch (property.name) {
        'DTSTART' => scheduledTime,
        'DTEND' => endDate,
        'DUE' => deadline,
        _ => null,
      };
      final retained = field == sourceDate ? sourceDate : null;
      if (retained == property.importedDate) continue;
      updated ??= [...meta.rawProperties];
      updated[index] = property.copyWith(importedDate: retained);
    }
    return updated == null
        ? this
        : copyWith(icsMeta: meta.copyWith(rawProperties: updated));
  }

  CalendarTask normalizedForSync() => copyWith(
    createdAt: createdAt.toUtc(),
    modifiedAt: modifiedAt.toUtc(),
    icsMeta: icsMeta?.normalizedForSync(),
  );

  bool _isCivilDateProperty(String name) {
    final property = icsMeta?.rawProperties
        .where((property) => property.name == name)
        .firstOrNull;
    return property != null &&
        !property.value.endsWith('Z') &&
        !property.parameters.any((parameter) => parameter.name == 'TZID');
  }

  bool get hasFloatingSchedule =>
      meeting?.isFloating == true || _isCivilDateProperty('DTSTART');

  bool get hasFloatingDeadline => _isCivilDateProperty('DUE');

  CalendarTask inDisplayTimeZone(DisplayTimeZone zone) {
    final start = scheduledTime;
    final end = endDate;
    final due = deadline;
    return copyWith(
      scheduledTime: start == null || hasFloatingSchedule
          ? start
          : zone.display(start),
      endDate: end == null || hasFloatingSchedule ? end : zone.display(end),
      deadline: due == null || hasFloatingDeadline ? due : zone.display(due),
    );
  }

  double? get computedStartHour => scheduledTime != null
      ? scheduledTime!.hour + (scheduledTime!.minute / 60.0)
      : null;

  DateTime? get effectiveEndDate {
    if (endDate != null) return endDate;
    if (scheduledTime != null && duration != null) {
      return scheduledTime!.add(duration!);
    }
    return null;
  }

  Duration? get effectiveDuration {
    if (duration != null) {
      return duration;
    }
    final DateTime? start = scheduledTime;
    final DateTime? end = endDate;
    if (start == null || end == null) {
      return null;
    }
    final Duration span = end.difference(start);
    if (span.inMinutes <= 0) {
      return null;
    }
    return span;
  }

  bool get hasExplicitDuration => duration != null;

  DateTime? get displayEnd {
    final DateTime? effective = effectiveEndDate;
    if (effective != null) {
      return effective;
    }
    final DateTime? start = scheduledTime;
    final Duration? span = effectiveDuration;
    if (start != null && span != null) {
      return start.add(span);
    }
    return start;
  }

  CalendarTask withScheduled({
    required DateTime scheduledTime,
    Duration? duration,
    DateTime? endDate,
  }) {
    final Duration? resolvedDuration =
        duration ??
        (endDate != null
            ? endDate.difference(scheduledTime)
            : effectiveDuration);
    final Duration normalizedDuration;
    if (resolvedDuration == null || resolvedDuration.inMinutes <= 0) {
      normalizedDuration = const Duration(hours: 1);
    } else {
      normalizedDuration = resolvedDuration;
    }
    final DateTime resolvedEnd =
        endDate ?? scheduledTime.add(normalizedDuration);

    return copyWith(
      scheduledTime: scheduledTime,
      duration: normalizedDuration,
      endDate: resolvedEnd,
    );
  }

  CalendarTask normalizedForInteraction(DateTime targetStart) {
    return withScheduled(
      scheduledTime: targetStart,
      duration: effectiveDuration,
      endDate: endDate,
    );
  }

  TaskPriority get effectivePriority => priority ?? TaskPriority.none;

  RecurrenceRule get effectiveRecurrence => recurrence ?? RecurrenceRule.none;

  CalendarTask withOccurrenceEdit(
    String key, {
    DateTime? scheduledTime,
    Duration? duration,
    DateTime? endDate,
    bool? isCancelled,
    bool? isCompleted,
    List<TaskChecklistItem>? checklist,
    RecurrenceRange? range,
  }) {
    final previous = occurrenceOverrides[key] ?? const TaskOccurrenceOverride();
    final next = previous.copyWith(
      scheduledTime: scheduledTime ?? previous.scheduledTime,
      duration: duration ?? previous.duration,
      endDate: endDate ?? previous.endDate,
      isCancelled: isCancelled ?? previous.isCancelled,
      isCompleted: isCompleted == null
          ? previous.isCompleted
          : (isCompleted == this.isCompleted ? null : isCompleted),
      checklist: checklist ?? previous.checklist,
      range: scheduledTime != null || duration != null || endDate != null
          ? range
          : previous.range,
    );
    if (next == previous) return this;
    final overrides = Map<String, TaskOccurrenceOverride>.of(
      occurrenceOverrides,
    );
    if (next.isEmpty) {
      overrides.remove(key);
    } else {
      overrides[key] = next;
    }
    return copyWith(occurrenceOverrides: overrides);
  }

  CalendarTask withoutRecurrence() => copyWith(
    recurrence: null,
    occurrenceOverrides: _emptyTaskOccurrenceOverrides,
  );

  bool get hasRecurrenceData =>
      effectiveRecurrence.hasRecurrenceData || occurrenceOverrides.isNotEmpty;

  bool get isCritical => effectivePriority == TaskPriority.critical;
  bool get isImportant => effectivePriority == TaskPriority.important;
  bool get isUrgent => effectivePriority == TaskPriority.urgent;

  bool get isScheduled => scheduledTime != null;
  bool get hasDeadline => deadline != null;
  bool get isReminder => scheduledTime == null && deadline != null;
  bool get isUnscheduled => scheduledTime == null && deadline == null;

  Color get priorityColor {
    if (isCompleted) {
      return calendarPrimaryColor;
    }
    switch (effectivePriority) {
      case TaskPriority.critical:
        return const Color(0xFFDC3545);
      case TaskPriority.important:
        return const Color(0xFF28A745);
      case TaskPriority.urgent:
        return const Color(0xFFFD7E14);
      case TaskPriority.none:
        return const Color(0xFF9CA3AF);
    }
  }

  DateTime? splitTimeForFraction({
    required double fraction,
    required int minutesPerStep,
  }) {
    final DateTime? start = scheduledTime;
    if (start == null) {
      return null;
    }

    DateTime? end = effectiveEndDate;
    if (end == null || !end.isAfter(start)) {
      final Duration fallback = duration ?? const Duration(hours: 1);
      final Duration normalized = fallback.inMinutes <= 0
          ? const Duration(minutes: 15)
          : fallback;
      end = start.add(normalized);
    }

    final int totalMinutes = end.difference(start).inMinutes;
    if (totalMinutes <= 0) {
      return null;
    }

    final double normalized = fraction.clamp(0.0, 1.0);
    final int minimumStep = math.max(0, minutesPerStep);
    if (minimumStep > 0 && totalMinutes < minimumStep * 2) {
      return null;
    }

    int splitMinutes = (totalMinutes * normalized).round();
    if (minimumStep > 0) {
      splitMinutes = (splitMinutes / minimumStep).round() * minimumStep;
      final int maxSplit = totalMinutes - minimumStep;
      if (maxSplit <= 0) {
        return null;
      }
      splitMinutes = math.max(minimumStep, math.min(splitMinutes, maxSplit));
    }

    if (splitMinutes <= 0 || splitMinutes >= totalMinutes) {
      return null;
    }

    return start.add(Duration(minutes: splitMinutes));
  }

  bool get hasChecklist => checklist.isNotEmpty;

  int get completedChecklistCount =>
      checklist.where((item) => item.isCompleted).length;

  double get checklistProgress {
    if (checklist.isEmpty) {
      return 0;
    }
    return completedChecklistCount / checklist.length;
  }

  ReminderPreferences get effectiveReminders =>
      (reminders ?? ReminderPreferences.defaults()).normalized();

  CalendarTask forClipboardInstance() =>
      hasRecurrenceData ? withoutRecurrence() : this;

  CalendarTask forClipboardTemplate() {
    if (occurrenceOverrides.isEmpty) {
      return this;
    }
    return copyWith(occurrenceOverrides: _emptyTaskOccurrenceOverrides);
  }
}

enum CalendarTaskCopyStyle {
  linked,
  shallowClone;

  bool get isLinked => this == CalendarTaskCopyStyle.linked;

  bool get isShallowClone => this == CalendarTaskCopyStyle.shallowClone;
}

extension CalendarTaskCopying on CalendarTask {
  CalendarTask copyForCalendar(CalendarTaskCopyStyle style) {
    if (style.isLinked) {
      return this;
    }
    final DateTime now = DateTime.now();
    final String copyId = _calendarTaskCopyIdGenerator.v4();
    final CalendarIcsMeta? clonedMeta = _cloneIcsMeta(now, icsMeta);
    return copyWith(
      id: copyId,
      createdAt: now,
      modifiedAt: now,
      icsMeta: clonedMeta,
    );
  }
}

CalendarIcsMeta? _cloneIcsMeta(DateTime now, CalendarIcsMeta? meta) {
  if (meta == null) {
    return null;
  }
  final String copyUid = _calendarTaskCopyIdGenerator.v4();
  return meta.copyWith(
    uid: copyUid,
    dtStamp: now,
    created: now,
    lastModified: now,
  );
}
