// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';
import 'package:uuid/uuid.dart';

import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_item.dart';
import 'package:axichat/src/calendar/models/calendar_meeting.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';

part 'day_event.freezed.dart';
part 'day_event.g.dart';

const int _dayEventIcsMetaField = 8;
const int _dayEventLocationField = 9;
const int _dayEventRecurrenceField = 10;

@freezed
@HiveType(typeId: 40)
abstract class DayEvent with _$DayEvent, Reminder implements CalendarItemBase {
  const factory DayEvent({
    @HiveField(0) required String id,
    @HiveField(1) required String title,
    @HiveField(2) required DateTime startDate,
    @HiveField(3) DateTime? endDate,
    @HiveField(4) String? description,
    @HiveField(5) ReminderPreferences? reminders,
    @HiveField(6) required DateTime createdAt,
    @HiveField(7) required DateTime modifiedAt,
    @HiveField(_dayEventIcsMetaField) CalendarIcsMeta? icsMeta,
    @HiveField(_dayEventLocationField) String? location,
    @HiveField(_dayEventRecurrenceField) RecurrenceRule? recurrence,
    // ignore: invalid_annotation_target
    @JsonKey(includeFromJson: false, includeToJson: false)
    CalendarMeeting? meeting,
  }) = _DayEvent;

  const DayEvent._();

  @override
  CalendarItemType get itemType => CalendarItemType.event;

  @override
  String get reminderId => id;

  @override
  ReminderKind get reminderKind =>
      meeting == null ? ReminderKind.dayEvent : ReminderKind.meeting;

  @override
  String get reminderTitle => title;

  @override
  String? get reminderBody => description;

  @override
  ReminderPreferences get reminderPreferences => effectiveReminders;

  @override
  DateTime get reminderStart => normalizedStart;

  @override
  DateTime? get reminderDeadline => null;

  @override
  bool get reminderActive =>
      meeting?.lifecycle.appearsOnCalendar ??
      icsMeta?.status?.isCancelled != true;

  factory DayEvent.fromJson(Map<String, dynamic> json) =>
      _$DayEventFromJson(json);

  factory DayEvent.create({
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    String? description,
    String? location,
    RecurrenceRule? recurrence,
    ReminderPreferences? reminders,
    CalendarIcsMeta? icsMeta,
  }) {
    final DateTime normalizedStart = _midnight(startDate);
    final DateTime normalizedEnd =
        _midnight(endDate ?? startDate).isBefore(normalizedStart)
        ? normalizedStart
        : _midnight(endDate ?? startDate);
    final DateTime now = DateTime.now();
    return DayEvent(
      id: const Uuid().v4(),
      title: title,
      startDate: normalizedStart,
      endDate: normalizedEnd,
      description: description,
      location: location,
      recurrence: recurrence?.isNone == true ? null : recurrence,
      reminders: reminders?.normalized() ?? ReminderPreferences.defaults(),
      icsMeta: icsMeta,
      createdAt: now,
      modifiedAt: now,
    );
  }

  ReminderPreferences get effectiveReminders =>
      (reminders ?? ReminderPreferences.defaults()).normalized();

  DateTime get normalizedStart => _midnight(startDate);

  DateTime get normalizedEnd {
    final DateTime resolvedEnd = endDate ?? startDate;
    if (resolvedEnd.isBefore(normalizedStart)) {
      return normalizedStart;
    }
    return _midnight(resolvedEnd);
  }

  bool occursOn(DateTime date) {
    final DateTime target = _midnight(date);
    return !target.isBefore(normalizedStart) && !target.isAfter(normalizedEnd);
  }

  DayEvent normalizedCopy({
    DateTime? startDate,
    DateTime? endDate,
    String? title,
    String? description,
    String? location,
    RecurrenceRule? recurrence,
    ReminderPreferences? reminders,
    CalendarIcsMeta? icsMeta,
    DateTime? modifiedAt,
  }) {
    final DateTime resolvedStart = _midnight(startDate ?? this.startDate);
    final DateTime resolvedEnd = _midnight(
      endDate ?? this.endDate ?? startDate ?? this.startDate,
    );
    final DateTime normalizedEnd = resolvedEnd.isBefore(resolvedStart)
        ? resolvedStart
        : resolvedEnd;

    final ReminderPreferences effectiveReminders =
        (reminders ?? this.reminders)?.normalized() ??
        ReminderPreferences.defaults();

    return copyWith(
      title: title ?? this.title,
      description: description ?? this.description,
      location: location ?? this.location,
      recurrence: recurrence ?? this.recurrence,
      startDate: resolvedStart,
      endDate: normalizedEnd,
      reminders: effectiveReminders,
      icsMeta: icsMeta ?? this.icsMeta,
      modifiedAt: modifiedAt ?? this.modifiedAt,
    );
  }

  static DateTime _midnight(DateTime date) =>
      DateTime(date.year, date.month, date.day);
}
