// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_utils.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_metadata_draft_controller.dart';

class TaskDraftController extends ChangeNotifier {
  static const List<String> _emptyCategories = <String>[];
  static const List<CalendarAlarm> _emptyAdvancedAlarms = <CalendarAlarm>[];

  TaskDraftController({
    DateTime? initialStart,
    DateTime? initialEnd,
    DateTime? initialDeadline,
    this.timeZone,
    RecurrenceFormValue initialRecurrence = const RecurrenceFormValue(),
    bool initialImportant = false,
    bool initialUrgent = false,
    ReminderPreferences? initialReminders,
    CalendarIcsStatus? initialStatus,
    CalendarTransparency? initialTransparency,
    List<String> initialCategories = _emptyCategories,
    String? initialUrl,
    CalendarGeo? initialGeo,
    List<CalendarAlarm> initialAdvancedAlarms = _emptyAdvancedAlarms,
  }) : _startTime = initialStart,
       _endTime = initialEnd,
       _deadline = initialDeadline,
       _recurrence = initialRecurrence,
       recurrenceIntervalController = TextEditingController(
         text: initialRecurrence.interval.toString(),
       ),
       recurrenceCountController = TextEditingController(
         text: initialRecurrence.count?.toString() ?? '',
       ),
       _isImportant = initialImportant,
       _isUrgent = initialUrgent,
       _reminders = (initialReminders ?? ReminderPreferences.defaults())
           .normalized(),
       _status = initialStatus,
       _transparency = initialTransparency,
       metadata = CalendarMetadataDraftController(
         categories: initialCategories,
         url: initialUrl,
         geo: initialGeo,
       ),
       _advancedAlarms = List<CalendarAlarm>.from(initialAdvancedAlarms) {
    metadata.addListener(notifyListeners);
  }

  bool _isImportant;
  bool _isUrgent;
  DateTime? _startTime;
  DateTime? _endTime;
  DateTime? _deadline;
  RecurrenceFormValue _recurrence;
  final TextEditingController recurrenceIntervalController;
  final TextEditingController recurrenceCountController;
  ReminderPreferences _reminders;
  CalendarIcsStatus? _status;
  CalendarTransparency? _transparency;
  final CalendarMetadataDraftController metadata;
  DisplayTimeZone? timeZone;
  List<CalendarAlarm> _advancedAlarms;

  bool get isImportant => _isImportant;
  bool get isUrgent => _isUrgent;
  DateTime? get startTime => _startTime;
  DateTime? get endTime => _endTime;
  DateTime? get deadline => _deadline;
  RecurrenceFormValue get recurrence => _recurrence;
  bool get recurrenceInputsValid =>
      !_recurrence.isActive ||
      (RecurrenceFormValue.isValidIntervalInput(
            recurrenceIntervalController.text,
            _recurrence.interval,
          ) &&
          (!_recurrence.resolvedLimitMode.isCount ||
              _recurrence.isValidCountInput(recurrenceCountController.text)));
  ReminderPreferences get reminders => _reminders;
  bool get canHaveReminders =>
      _reminders.isEnabled ||
      _advancedAlarms.isNotEmpty ||
      ReminderPreferences.supportsAnchors(
        scheduledTime: _startTime,
        deadline: _deadline,
      );
  bool get showBothReminderAnchors => ReminderPreferences.showsBothAnchors(
    scheduledTime: _startTime,
    deadline: _deadline,
  );
  ReminderAnchor get reminderAnchor => ReminderPreferences.anchorFor(
    scheduledTime: _startTime,
    deadline: _deadline,
  );
  CalendarIcsStatus? get status => _status;
  CalendarTransparency? get transparency => _transparency;
  List<String> get categories => metadata.categories;
  String? get url => metadata.url;
  CalendarGeo? get geo => metadata.geo;
  List<CalendarAlarm> get advancedAlarms =>
      List<CalendarAlarm>.unmodifiable(_advancedAlarms);

  void setImportant(bool value) {
    if (_isImportant == value) return;
    _isImportant = value;
    notifyListeners();
  }

  void setUrgent(bool value) {
    if (_isUrgent == value) return;
    _isUrgent = value;
    notifyListeners();
  }

  void updateStart(DateTime? value) {
    if (value?.copyWith(isUtc: true) == _startTime?.copyWith(isUtc: true)) {
      return;
    }
    final zone = timeZone;
    if (value != null && zone != null && zone.resolveSlot(value) == null) {
      return;
    }

    final DateTime? previousStart = _startTime;
    final DateTime? previousEnd = _endTime;
    _startTime = value;
    _endTime = shiftEndTimeWithStart(
      previousStart: previousStart,
      previousEnd: previousEnd,
      nextStart: value,
      timeZone: timeZone,
    );

    if (value != null &&
        _recurrence.frequency == RecurrenceFrequency.weekly &&
        (_recurrence.weekdays.isEmpty || _recurrence.weekdays.length == 1)) {
      _recurrence = _recurrence.copyWith(weekdays: {value.weekday});
    }

    if (value != null && _recurrence.isActive) {
      _recurrence = _recurrence.normalizeLimitFields();
    }

    notifyListeners();
  }

  void updateEnd(DateTime? value) {
    if (value?.copyWith(isUtc: true) == _endTime?.copyWith(isUtc: true)) {
      return;
    }
    final DateTime? clamped = clampEndTime(
      start: _startTime,
      end: value,
      timeZone: timeZone,
    );
    if (clamped == _endTime) {
      return;
    }
    _endTime = clamped;
    notifyListeners();
  }

  void clearSchedule() {
    final bool scheduleChanged = _startTime != null || _endTime != null;
    _startTime = null;
    _endTime = null;
    if (scheduleChanged) {
      notifyListeners();
    }
  }

  void setDeadline(DateTime? value) {
    if (_deadline == value) {
      return;
    }
    _deadline = value;
    notifyListeners();
  }

  void setRecurrence(RecurrenceFormValue value) {
    final RecurrenceFormValue normalized = value.normalizeLimitFields();
    if (_recurrence == normalized) return;
    if (_recurrence.frequency != normalized.frequency ||
        (_recurrence.interval != normalized.interval &&
            int.tryParse(recurrenceIntervalController.text) !=
                normalized.interval)) {
      recurrenceIntervalController.text = normalized.interval.toString();
    }
    if (!normalized.isActive ||
        (_recurrence.count != normalized.count &&
            ((normalized.count != null &&
                    int.tryParse(recurrenceCountController.text) !=
                        normalized.count) ||
                int.tryParse(recurrenceCountController.text) ==
                    _recurrence.count))) {
      recurrenceCountController.text = normalized.count?.toString() ?? '';
    }
    _recurrence = normalized;
    notifyListeners();
  }

  void setReminders(ReminderPreferences value, {List<CalendarAlarm>? alarms}) {
    final ReminderPreferences normalized = value.normalized();
    if (_reminders == normalized &&
        (alarms == null || listEquals(_advancedAlarms, alarms))) {
      return;
    }
    _reminders = normalized;
    if (alarms != null) _advancedAlarms = List.of(alarms);
    notifyListeners();
  }

  void setStatus(CalendarIcsStatus? value) {
    if (_status == value) {
      return;
    }
    _status = value;
    notifyListeners();
  }

  void setTransparency(CalendarTransparency? value) {
    if (_transparency == value) {
      return;
    }
    _transparency = value;
    notifyListeners();
  }

  TaskPriority get selectedPriority {
    if (_isImportant && _isUrgent) {
      return TaskPriority.critical;
    }
    if (_isImportant) {
      return TaskPriority.important;
    }
    if (_isUrgent) {
      return TaskPriority.urgent;
    }
    return TaskPriority.none;
  }

  Duration? get effectiveDuration {
    if (_startTime == null || _endTime == null) {
      return null;
    }
    return _endTime!.difference(_startTime!);
  }

  ({DateTime? start, DateTime? end, DateTime? deadline, Duration? duration})?
  resolveSchedule(DisplayTimeZone zone, {DateTime? seed}) {
    final start = zone.resolveSlot(_startTime, preferredInstant: seed);
    final end = zone.resolveSlot(
      _endTime,
      preferredInstant: seed?.add(calendarDefaultTaskDuration),
    );
    final deadline = zone.resolveSlot(_deadline);
    if ((_startTime != null && start == null) ||
        (_endTime != null && end == null) ||
        (_deadline != null && deadline == null) ||
        (start != null && end != null && !end.isAfter(start))) {
      return null;
    }
    return (
      start: start,
      end: end,
      deadline: deadline,
      duration: start == null
          ? null
          : end?.difference(start) ?? calendarDefaultTaskDuration,
    );
  }

  RecurrenceRule? buildRecurrence({
    DateTime? start,
    String? recurrenceTimeZone,
  }) {
    final DateTime? reference = start ?? _startTime;
    if (reference == null) {
      return null;
    }
    final RecurrenceFormValue normalized = _recurrence.normalizeLimitFields();
    return normalized.toRule(
      start: reference,
      recurrenceTimeZone: recurrenceTimeZone,
    );
  }

  bool reset() {
    final bool didChange =
        _isImportant ||
        _isUrgent ||
        _startTime != null ||
        _endTime != null ||
        _deadline != null ||
        _recurrence.isActive ||
        _reminders != ReminderPreferences.defaults() ||
        _status != null ||
        _transparency != null ||
        metadata.hasValues ||
        _advancedAlarms.isNotEmpty;

    _isImportant = false;
    _isUrgent = false;
    _startTime = null;
    _endTime = null;
    _deadline = null;
    _recurrence = const RecurrenceFormValue();
    recurrenceIntervalController.text = _recurrence.interval.toString();
    recurrenceCountController.clear();
    _reminders = ReminderPreferences.defaults();
    _status = null;
    _transparency = null;
    metadata.reset();
    _advancedAlarms = _emptyAdvancedAlarms;

    if (didChange) {
      notifyListeners();
    }
    return didChange;
  }

  @override
  void dispose() {
    recurrenceIntervalController.dispose();
    recurrenceCountController.dispose();
    metadata
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }
}
