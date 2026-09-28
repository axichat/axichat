// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

class TaskEditSessionTracker {
  TaskEditSessionTracker._();

  static final TaskEditSessionTracker instance = TaskEditSessionTracker._();

  final Map<String, Object> _activeOwners = <String, Object>{};

  bool begin(String taskId, Object owner) {
    final Object? existing = _activeOwners[taskId];
    if (existing != null) {
      return false;
    }
    _activeOwners[taskId] = owner;
    return true;
  }

  void end(String taskId, Object owner) {
    final Object? existing = _activeOwners[taskId];
    if (existing == owner) {
      _activeOwners.remove(taskId);
    }
  }

  void endForOwner(Object owner) {
    final Iterable<String> ownedTaskIds = _activeOwners.entries
        .where((entry) => identical(entry.value, owner))
        .map((entry) => entry.key)
        .toList(growable: false);
    for (final String taskId in ownedTaskIds) {
      _activeOwners.remove(taskId);
    }
  }
}
