// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';
import 'package:uuid/uuid.dart';

import 'package:axichat/src/calendar/models/calendar_task.dart';

part 'calendar_critical_path.freezed.dart';
part 'calendar_critical_path.g.dart';

@freezed
@HiveType(typeId: 37)
abstract class CalendarCriticalPath with _$CalendarCriticalPath {
  const factory CalendarCriticalPath({
    @HiveField(0) required String id,
    @HiveField(1) required String name,
    @HiveField(2) @Default(<String>[]) List<String> taskIds,
    @HiveField(3) @Default(false) bool isArchived,
    @HiveField(4) required DateTime createdAt,
    @HiveField(5) required DateTime modifiedAt,
  }) = _CalendarCriticalPath;

  factory CalendarCriticalPath.fromJson(Map<String, dynamic> json) =>
      _$CalendarCriticalPathFromJson(json);

  factory CalendarCriticalPath.create({required String name}) {
    final now = DateTime.now();
    return CalendarCriticalPath(
      id: const Uuid().v4(),
      name: name,
      taskIds: const <String>[],
      isArchived: false,
      createdAt: now,
      modifiedAt: now,
    );
  }
}

extension CalendarCriticalPathX on CalendarCriticalPath {
  List<CalendarTask> orderedAvailableTasks(
    Iterable<CalendarTask> availableTasks,
  ) {
    final tasksById = <String, CalendarTask>{
      for (final task in availableTasks) task.id: task,
    };
    final addedTaskIds = <String>{};
    return taskIds
        .where(addedTaskIds.add)
        .map((taskId) => tasksById[taskId])
        .whereType<CalendarTask>()
        .toList(growable: false);
  }

  CalendarCriticalPath addTask(String taskId, {int? index}) {
    final sanitizedId = taskId.trim();
    if (sanitizedId.isEmpty) {
      return this;
    }
    if (taskIds.contains(sanitizedId)) {
      return this;
    }
    final existing = List<String>.from(taskIds);
    final insertionIndex = index != null
        ? index.clamp(0, existing.length)
        : existing.length;
    existing.insert(insertionIndex, sanitizedId);
    return copyWith(
      taskIds: existing,
      modifiedAt: DateTime.now(),
      isArchived: false,
    );
  }

  CalendarCriticalPath removeTask(String taskId) {
    final sanitizedId = taskId.trim();
    final filtered = taskIds.where((id) => id != sanitizedId).toList();
    if (filtered.length == taskIds.length) {
      return this;
    }
    return copyWith(taskIds: filtered, modifiedAt: DateTime.now());
  }

  CalendarCriticalPath rename(String nextName) {
    final trimmed = nextName.trim();
    if (trimmed.isEmpty || trimmed == name) {
      return this;
    }
    return copyWith(name: trimmed, modifiedAt: DateTime.now());
  }

  CalendarCriticalPath archive() =>
      copyWith(isArchived: true, modifiedAt: DateTime.now());
}
