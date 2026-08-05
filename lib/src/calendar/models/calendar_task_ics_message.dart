// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/models/calendar_task.dart';

const String _calendarTaskIcsMessageTaskKey = 'task';

class CalendarTaskIcsMessage {
  const CalendarTaskIcsMessage({required this.task});

  final CalendarTask task;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{_calendarTaskIcsMessageTaskKey: task.toJson()};
  }

  static CalendarTaskIcsMessage? tryParse(Map<String, dynamic>? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final taskPayload = raw[_calendarTaskIcsMessageTaskKey];
    if (taskPayload is Map<String, dynamic>) {
      final CalendarTask? task = _parseTaskMap(taskPayload);
      if (task == null) {
        return null;
      }
      return CalendarTaskIcsMessage(task: task);
    }
    final CalendarTask? legacyTask = _parseTaskMap(raw);
    if (legacyTask == null) {
      return null;
    }
    return CalendarTaskIcsMessage(task: legacyTask);
  }

  static CalendarTask? _parseTaskMap(Map<String, dynamic> raw) {
    try {
      return CalendarTask.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarTaskIcsMessage && other.task == task;

  @override
  int get hashCode => task.hashCode;
}
