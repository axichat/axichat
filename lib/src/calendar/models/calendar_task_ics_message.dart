// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';

const String _calendarTaskIcsMessageTaskKey = 'task';

class CalendarTaskIcsMessage {
  const CalendarTaskIcsMessage({required this.task, this.collection});

  final CalendarTask task;
  final CalendarCollection? collection;

  CalendarTask get previewTask =>
      const CalendarIcsCodec().resolveRetainedTaskDates(task, collection);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      _calendarTaskIcsMessageTaskKey: task.toJson(),
      if (collection case final collection?) 'collection': collection.toJson(),
    };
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
      final collectionPayload = raw['collection'];
      CalendarCollection? collection;
      if (collectionPayload is Map<String, dynamic>) {
        try {
          collection = CalendarCollection.fromJson(collectionPayload);
        } on FormatException {
          return null;
        } on TypeError {
          return null;
        }
      }
      return CalendarTaskIcsMessage(task: task, collection: collection);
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
      other is CalendarTaskIcsMessage &&
          other.task == task &&
          other.collection == collection;

  @override
  int get hashCode => Object.hash(task, collection);
}
