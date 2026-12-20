// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';

import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_journal.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';

part 'calendar_model.freezed.dart';
part 'calendar_model.g.dart';

class CalendarModelOperation {
  CalendarModelOperation({
    required this.id,
    required this.before,
    required this.after,
  }) : addedTasks = List.unmodifiable(
         after.tasks.values.where((task) => !before.tasks.containsKey(task.id)),
       ),
       removedTasks = List.unmodifiable(
         before.tasks.values.where((task) => !after.tasks.containsKey(task.id)),
       );

  final String id;
  final CalendarModel before;
  final CalendarModel after;
  final List<CalendarTask> addedTasks;
  final List<CalendarTask> removedTasks;

  bool get isEmpty =>
      before.copyWith(
        lastModified: after.lastModified,
        checksum: after.checksum,
      ) ==
      after;

  CalendarModelOperation rebaseAfterReversal(
    CalendarModelOperation reversed,
    CalendarModel current,
  ) => CalendarModelOperation(
    id: id,
    before: before,
    after: after.copyWith(
      tasks: _rebaseMap(
        before.tasks,
        after.tasks,
        reversed.before.tasks,
        reversed.after.tasks,
        current.tasks,
      ),
      dayEvents: _rebaseMap(
        before.dayEvents,
        after.dayEvents,
        reversed.before.dayEvents,
        reversed.after.dayEvents,
        current.dayEvents,
      ),
      journals: _rebaseMap(
        before.journals,
        after.journals,
        reversed.before.journals,
        reversed.after.journals,
        current.journals,
      ),
      criticalPaths: _rebaseMap(
        before.criticalPaths,
        after.criticalPaths,
        reversed.before.criticalPaths,
        reversed.after.criticalPaths,
        current.criticalPaths,
      ),
      deletedTaskIds: _rebaseMap(
        before.deletedTaskIds,
        after.deletedTaskIds,
        reversed.before.deletedTaskIds,
        reversed.after.deletedTaskIds,
        current.deletedTaskIds,
      ),
      deletedDayEventIds: _rebaseMap(
        before.deletedDayEventIds,
        after.deletedDayEventIds,
        reversed.before.deletedDayEventIds,
        reversed.after.deletedDayEventIds,
        current.deletedDayEventIds,
      ),
      deletedJournalIds: _rebaseMap(
        before.deletedJournalIds,
        after.deletedJournalIds,
        reversed.before.deletedJournalIds,
        reversed.after.deletedJournalIds,
        current.deletedJournalIds,
      ),
      deletedCriticalPathIds: _rebaseMap(
        before.deletedCriticalPathIds,
        after.deletedCriticalPathIds,
        reversed.before.deletedCriticalPathIds,
        reversed.after.deletedCriticalPathIds,
        current.deletedCriticalPathIds,
      ),
      availability: _rebaseMap(
        before.availability,
        after.availability,
        reversed.before.availability,
        reversed.after.availability,
        current.availability,
      ),
      availabilityOverlays: _rebaseMap(
        before.availabilityOverlays,
        after.availabilityOverlays,
        reversed.before.availabilityOverlays,
        reversed.after.availabilityOverlays,
        current.availabilityOverlays,
      ),
    ),
  );

  bool canRevert(CalendarModel current) {
    if (!_matchesChanges(current.tasks, before.tasks, after.tasks) ||
        !_matchesChanges(
          current.dayEvents,
          before.dayEvents,
          after.dayEvents,
        ) ||
        !_matchesChanges(current.journals, before.journals, after.journals) ||
        !_matchesChanges(
          current.criticalPaths,
          before.criticalPaths,
          after.criticalPaths,
        ) ||
        !_matchesChanges(
          current.deletedTaskIds,
          before.deletedTaskIds,
          after.deletedTaskIds,
        ) ||
        !_matchesChanges(
          current.deletedDayEventIds,
          before.deletedDayEventIds,
          after.deletedDayEventIds,
        ) ||
        !_matchesChanges(
          current.deletedJournalIds,
          before.deletedJournalIds,
          after.deletedJournalIds,
        ) ||
        !_matchesChanges(
          current.deletedCriticalPathIds,
          before.deletedCriticalPathIds,
          after.deletedCriticalPathIds,
        ) ||
        !_matchesChanges(
          current.availability,
          before.availability,
          after.availability,
        ) ||
        !_matchesChanges(
          current.availabilityOverlays,
          before.availabilityOverlays,
          after.availabilityOverlays,
        ) ||
        (before.collection != after.collection &&
            current.collection != after.collection)) {
      return false;
    }
    final removedIds = addedTasks.map((task) => task.id).toSet();
    for (final path in current.criticalPaths.values) {
      final restored =
          before.criticalPaths[path.id] != after.criticalPaths[path.id]
          ? before.criticalPaths[path.id]
          : path;
      if (restored != null && restored.taskIds.any(removedIds.contains)) {
        return false;
      }
    }
    return true;
  }

  CalendarModel? revert(CalendarModel current, {required DateTime now}) {
    if (!canRevert(current)) return null;
    final restored = current.copyWith(
      tasks: _restoreMap(current.tasks, before.tasks, after.tasks),
      dayEvents: _restoreMap(
        current.dayEvents,
        before.dayEvents,
        after.dayEvents,
      ),
      journals: _restoreMap(current.journals, before.journals, after.journals),
      criticalPaths: _restoreMap(
        current.criticalPaths,
        before.criticalPaths,
        after.criticalPaths,
      ),
      deletedTaskIds: _restoreDeletions(
        current.deletedTaskIds,
        before.deletedTaskIds,
        after.deletedTaskIds,
        before.tasks,
        after.tasks,
        now,
      ),
      deletedDayEventIds: _restoreDeletions(
        current.deletedDayEventIds,
        before.deletedDayEventIds,
        after.deletedDayEventIds,
        before.dayEvents,
        after.dayEvents,
        now,
      ),
      deletedJournalIds: _restoreDeletions(
        current.deletedJournalIds,
        before.deletedJournalIds,
        after.deletedJournalIds,
        before.journals,
        after.journals,
        now,
      ),
      deletedCriticalPathIds: _restoreDeletions(
        current.deletedCriticalPathIds,
        before.deletedCriticalPathIds,
        after.deletedCriticalPathIds,
        before.criticalPaths,
        after.criticalPaths,
        now,
      ),
      availability: _restoreMap(
        current.availability,
        before.availability,
        after.availability,
      ),
      availabilityOverlays: _restoreMap(
        current.availabilityOverlays,
        before.availabilityOverlays,
        after.availabilityOverlays,
      ),
      collection: before.collection == after.collection
          ? current.collection
          : before.collection,
      lastModified: now,
    );
    return restored.withLocalModificationTimes(previous: current, now: now);
  }

  static Map<String, T> _rebaseMap<T>(
    Map<String, T> before,
    Map<String, T> after,
    Map<String, T> reversedBefore,
    Map<String, T> reversedAfter,
    Map<String, T> current,
  ) {
    final rebased = Map<String, T>.from(after);
    for (final id in _changedCalendarKeys(before, after)) {
      if (_sameCalendarValue(reversedBefore[id], reversedAfter[id]) ||
          !_sameCalendarValue(after[id], reversedBefore[id])) {
        continue;
      }
      if (current.containsKey(id)) {
        rebased[id] = current[id] as T;
      } else {
        rebased.remove(id);
      }
    }
    return rebased;
  }

  static bool _matchesChanges<T>(
    Map<String, T> current,
    Map<String, T> before,
    Map<String, T> after,
  ) => _changedCalendarKeys(
    before,
    after,
  ).every((id) => _sameCalendarValue(current[id], after[id]));

  static Map<String, T> _restoreMap<T>(
    Map<String, T> current,
    Map<String, T> before,
    Map<String, T> after,
  ) {
    final restored = Map<String, T>.from(current);
    for (final id in _changedCalendarKeys(before, after)) {
      if (before.containsKey(id)) {
        final value = before[id] as T;
        restored[id] = switch ((value, current[id])) {
          (CalendarTask task, CalendarTask(isRead: true)) =>
            task.copyWith(isRead: true) as T,
          _ => value,
        };
      } else {
        restored.remove(id);
      }
    }
    return restored;
  }

  static Map<String, DateTime> _restoreDeletions<T>(
    Map<String, DateTime> current,
    Map<String, DateTime> before,
    Map<String, DateTime> after,
    Map<String, T> previousItems,
    Map<String, T> nextItems,
    DateTime now,
  ) {
    final restored = _restoreMap(current, before, after);
    for (final id in _changedCalendarKeys(previousItems, nextItems)) {
      if (previousItems.containsKey(id)) {
        restored.remove(id);
      } else {
        restored[id] = now;
      }
    }
    return restored;
  }
}

Iterable<String> _changedCalendarKeys<T>(
  Map<String, T> before,
  Map<String, T> after,
) => {
  ...before.keys,
  ...after.keys,
}.where((id) => !_sameCalendarValue(before[id], after[id]));

bool _sameCalendarValue(Object? first, Object? second) {
  Object? normalize(Object? value) => switch (value) {
    DateTime value => value.toUtc(),
    CalendarTask value => value.normalizedForSync().copyWith(isRead: false),
    DayEvent value => value.copyWith(
      createdAt: value.createdAt.toUtc(),
      modifiedAt: value.modifiedAt.toUtc(),
      icsMeta: value.icsMeta?.normalizedForSync(),
    ),
    CalendarJournal value => value.copyWith(
      createdAt: value.createdAt.toUtc(),
      modifiedAt: value.modifiedAt.toUtc(),
      icsMeta: value.icsMeta?.normalizedForSync(),
    ),
    CalendarCriticalPath value => value.copyWith(
      createdAt: value.createdAt.toUtc(),
      modifiedAt: value.modifiedAt.toUtc(),
    ),
    CalendarAvailability value => value.copyWith(
      icsMeta: value.icsMeta?.normalizedForSync(),
    ),
    _ => value,
  };
  return first == second || normalize(first) == normalize(second);
}

String calendarChecksumFromStoredJson(Map<String, dynamic> json) {
  Map<String, dynamic> sortedEntries(String key) {
    final entries = json[key];
    if (entries == null) return const {};
    if (entries is! Map<String, dynamic>) {
      throw FormatException('Invalid calendar snapshot map: $key');
    }
    return Map.fromEntries(
      entries.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  final lastModified = json['last_modified'];
  if (lastModified is! String) {
    throw const FormatException('Missing calendar snapshot modification time.');
  }
  final content = jsonEncode({
    'tasks': sortedEntries('tasks'),
    'dayEvents': sortedEntries('day_events'),
    'journals': sortedEntries('journals'),
    'lastModified': lastModified,
    'criticalPaths': sortedEntries('critical_paths'),
    'availability': sortedEntries('availability'),
    'availabilityOverlays': sortedEntries('availability_overlays'),
    'collection': json['collection'],
    'deletedTaskIds': sortedEntries('deleted_task_ids'),
    'deletedDayEventIds': sortedEntries('deleted_day_event_ids'),
    'deletedJournalIds': sortedEntries('deleted_journal_ids'),
    'deletedCriticalPathIds': sortedEntries('deleted_critical_path_ids'),
  });
  return sha256.convert(utf8.encode(content)).toString();
}

const int _calendarModelCollectionField = 8;
const int _calendarModelAvailabilityField = 9;
const int _calendarModelAvailabilityOverlayField = 10;
const int _calendarModelJournalsField = 11;
const int _calendarModelDeletedJournalIdsField = 12;
const int _calendarSequenceDefault = 0;

@freezed
@HiveType(typeId: 33)
abstract class CalendarModel with _$CalendarModel {
  const factory CalendarModel({
    @HiveField(0) @Default({}) Map<String, CalendarTask> tasks,
    @HiveField(1) required DateTime lastModified,
    @HiveField(2) @Default({}) Map<String, DayEvent> dayEvents,
    @HiveField(3) required String checksum,
    @HiveField(_calendarModelJournalsField)
    @Default({})
    Map<String, CalendarJournal> journals,
    @HiveField(4) @Default({}) Map<String, CalendarCriticalPath> criticalPaths,
    @HiveField(5) @Default({}) Map<String, DateTime> deletedTaskIds,
    @HiveField(6) @Default({}) Map<String, DateTime> deletedDayEventIds,
    @HiveField(_calendarModelDeletedJournalIdsField)
    @Default({})
    Map<String, DateTime> deletedJournalIds,
    @HiveField(7) @Default({}) Map<String, DateTime> deletedCriticalPathIds,
    @HiveField(_calendarModelCollectionField) CalendarCollection? collection,
    @HiveField(_calendarModelAvailabilityField)
    @Default({})
    Map<String, CalendarAvailability> availability,
    @HiveField(_calendarModelAvailabilityOverlayField)
    @Default({})
    Map<String, CalendarAvailabilityOverlay> availabilityOverlays,
  }) = _CalendarModel;

  factory CalendarModel.fromJson(Map<String, dynamic> json) =>
      _$CalendarModelFromJson(json);

  factory CalendarModel.empty() {
    final now = DateTime.now();
    final model = CalendarModel(
      lastModified: now,
      checksum: '',
      dayEvents: const {},
      criticalPaths: const {},
    );
    return model.copyWith(checksum: model.calculateChecksum());
  }

  const CalendarModel._();

  void validateImportedValues() {
    for (final entry in tasks.entries) {
      if (entry.key != entry.value.id) {
        throw const FormatException('Inconsistent calendar task ID');
      }
      entry.value.validateImportedValues();
    }
    for (final meta in <CalendarIcsMeta?>[
      ...dayEvents.values.map((event) => event.icsMeta),
      ...journals.values.map((journal) => journal.icsMeta),
      ...availability.values.map((value) => value.icsMeta),
    ]) {
      meta?.validateCoordinates();
      meta?.validateAlarms();
      RecurrenceRule.validateMetadata(meta);
    }
    for (final event in dayEvents.values) {
      event.recurrence?.validateImportedValues();
    }
    if (collection case final value?) {
      for (final component in value.rawComponents) {
        CalendarGeo.validateComponent(component);
        RecurrenceRule.validateComponent(component);
        CalendarAlarm.validateComponent(component);
      }
    }
  }

  Iterable<ScheduledReminder> scheduledAlertsAfter(
    DateTime now, {
    required Set<ReminderRepeat> supported,
  }) sync* {
    for (final task in tasks.values) {
      final repeats = task.repeatingAlertsAfter(
        now,
        collection: collection,
        supported: supported,
      );
      if (repeats != null) {
        yield* repeats;
        continue;
      }
      for (final instance in task.reminderInstancesAfter(
        now,
        collection: collection,
      )) {
        yield* instance.scheduledRemindersAfter(now);
      }
    }
    for (final event in dayEvents.values) {
      for (final instance in event.reminderInstancesAfter(now)) {
        yield* instance.scheduledRemindersAfter(now);
      }
    }
  }

  String calculateChecksum() => calendarChecksumFromStoredJson(toJson());

  CalendarModel withLocalModificationTimes({
    required CalendarModel previous,
    required DateTime now,
  }) {
    var latest = lastModified.isAfter(previous.lastModified)
        ? lastModified
        : previous.lastModified;

    DateTime advance(
      DateTime proposed,
      DateTime? modifiedAt,
      DateTime? deletedAt,
    ) {
      var timestamp = proposed;
      for (final prior in [modifiedAt, deletedAt]) {
        if (prior != null && !timestamp.isAfter(prior)) {
          timestamp = now.isAfter(prior)
              ? now
              : prior.add(const Duration(microseconds: 1));
        }
      }
      if (timestamp.isAfter(latest)) latest = timestamp;
      return timestamp;
    }

    (Map<String, T>, Map<String, DateTime>) stamp<T>(
      Map<String, T> before,
      Map<String, T> after,
      Map<String, DateTime> previousDeletions,
      Map<String, DateTime> deletions,
      DateTime Function(T) modifiedAt,
      T Function(T, DateTime) update,
    ) {
      final items = Map<String, T>.from(after);
      final tombstones = Map<String, DateTime>.from(deletions);
      for (final id in _changedCalendarKeys(before, after)) {
        final item = after[id];
        if (item == null) continue;
        final prior = before[id];
        final timestamp = advance(
          modifiedAt(item),
          prior == null ? null : modifiedAt(prior),
          previousDeletions[id],
        );
        if (timestamp != modifiedAt(item)) items[id] = update(item, timestamp);
      }
      for (final id in _changedCalendarKeys(previousDeletions, deletions)) {
        final deleted = deletions[id];
        if (deleted == null) continue;
        final prior = before[id];
        tombstones[id] = advance(
          deleted,
          prior == null ? null : modifiedAt(prior),
          previousDeletions[id],
        );
      }
      return (items, tombstones);
    }

    final stampedTasks = stamp(
      previous.tasks,
      tasks,
      previous.deletedTaskIds,
      deletedTaskIds,
      (task) => task.modifiedAt,
      (task, timestamp) => task.copyWith(modifiedAt: timestamp),
    );
    final stampedEvents = stamp(
      previous.dayEvents,
      dayEvents,
      previous.deletedDayEventIds,
      deletedDayEventIds,
      (event) => event.modifiedAt,
      (event, timestamp) => event.copyWith(modifiedAt: timestamp),
    );
    final stampedJournals = stamp(
      previous.journals,
      journals,
      previous.deletedJournalIds,
      deletedJournalIds,
      (journal) => journal.modifiedAt,
      (journal, timestamp) => journal.copyWith(modifiedAt: timestamp),
    );
    final stampedPaths = stamp(
      previous.criticalPaths,
      criticalPaths,
      previous.deletedCriticalPathIds,
      deletedCriticalPathIds,
      (path) => path.modifiedAt,
      (path, timestamp) => path.copyWith(modifiedAt: timestamp),
    );
    final updated = copyWith(
      tasks: stampedTasks.$1,
      deletedTaskIds: stampedTasks.$2,
      dayEvents: stampedEvents.$1,
      deletedDayEventIds: stampedEvents.$2,
      journals: stampedJournals.$1,
      deletedJournalIds: stampedJournals.$2,
      criticalPaths: stampedPaths.$1,
      deletedCriticalPathIds: stampedPaths.$2,
      lastModified: latest,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel addTask(CalendarTask task) => replaceTasks({task.id: task});

  CalendarModel updateTask(CalendarTask task) {
    if (!tasks.containsKey(task.id)) return this;
    return addTask(task);
  }

  CalendarModel deleteTask(String taskId) =>
      _deleteTaskAt(taskId, DateTime.now());

  CalendarModel _deleteTaskAt(String taskId, DateTime revision) {
    if (!tasks.containsKey(taskId)) return this;
    final updatedTasks = Map<String, CalendarTask>.from(tasks)..remove(taskId);
    final updatedDeletedTaskIds = Map<String, DateTime>.from(deletedTaskIds);
    updatedDeletedTaskIds[taskId] = revision;
    final updated = copyWith(
      tasks: updatedTasks,
      lastModified: lastModified.isAfter(revision) ? lastModified : revision,
      deletedTaskIds: updatedDeletedTaskIds,
      criticalPaths: _removeTaskFromPaths(taskId, now: revision),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel importTasks(
    Map<String, CalendarTask> additions,
    CalendarCollection? source,
  ) {
    const codec = CalendarIcsCodec();
    final imported = codec.prepareTaskImport(
      additions,
      codec.taskTimeZones(additions.values, source),
      collection,
    );
    final definitions = imported.collection;
    if (definitions == null) return replaceTasks(imported.tasks);
    return copyWith(
      collection: _mergeCollections(definitions, collection),
    ).replaceTasks(imported.tasks);
  }

  CalendarModel importCalendar(CalendarModel source) {
    final imported = const CalendarIcsCodec().prepareTaskImport(
      source.tasks,
      source.collection,
      collection,
    );
    return mergeWith(
      source.copyWith(
        tasks: imported.tasks,
        collection: tasks.isEmpty
            ? imported.collection
            : imported.collection?.copyWith(timeZone: collection?.timeZone),
      ),
    );
  }

  bool isInActiveCriticalPath(String storedTaskId) => criticalPaths.values.any(
    (path) => !path.isArchived && path.taskIds.contains(storedTaskId),
  );

  static const _repeatConflict = CalendarValidationException(
    'recurrence',
    'A critical path requires non-repeating tasks',
    failure: CalendarFailure.criticalPathRepeatConflict,
  );

  CalendarModel replaceTasks(Map<String, CalendarTask> replacements) {
    if (replacements.isEmpty) return this;
    final updated = prepareTaskChanges(replacements);
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel prepareTaskChanges(Map<String, CalendarTask> replacements) {
    if (replacements.isEmpty) return this;
    for (final task in replacements.values) {
      final previous = tasks[task.id];
      if (task.hasRecurrenceData &&
          (previous == null ||
              !previous.hasRecurrenceData ||
              previous.recurrence != task.recurrence) &&
          isInActiveCriticalPath(task.id)) {
        throw _repeatConflict;
      }
    }
    return _withTasks(replacements);
  }

  CalendarModel restoreTasks(Map<String, CalendarTask> replacements) {
    if (replacements.isEmpty) return this;
    final updated = _withTasks(replacements);
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel _withTasks(Map<String, CalendarTask> replacements) {
    final updatedTasks = {
      ...tasks,
      for (final entry in replacements.entries)
        entry.key: entry.value.withImportedDateReferences(),
    };
    return copyWith(
      tasks: updatedTasks,
      lastModified: DateTime.now(),
      checksum: '',
    );
  }

  CalendarModel addDayEvent(DayEvent event) {
    final updatedDayEvents = <String, DayEvent>{...dayEvents, event.id: event};
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      dayEvents: updatedDayEvents,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel updateDayEvent(DayEvent event) {
    if (!dayEvents.containsKey(event.id)) {
      return this;
    }
    return addDayEvent(event);
  }

  CalendarModel deleteDayEvent(String eventId) {
    if (!dayEvents.containsKey(eventId)) {
      return this;
    }
    final Map<String, DayEvent> updatedEvents = Map<String, DayEvent>.from(
      dayEvents,
    )..remove(eventId);
    final DateTime now = DateTime.now();
    final updatedDeletedDayEventIds = Map<String, DateTime>.from(
      deletedDayEventIds,
    );
    updatedDeletedDayEventIds[eventId] = now;
    final CalendarModel updated = copyWith(
      dayEvents: updatedEvents,
      lastModified: now,
      deletedDayEventIds: updatedDeletedDayEventIds,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel replaceDayEvents(Map<String, DayEvent> replacements) {
    if (replacements.isEmpty) {
      return this;
    }
    final Map<String, DayEvent> updatedEvents = <String, DayEvent>{
      ...dayEvents,
      ...replacements,
    };
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      dayEvents: updatedEvents,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel upsertAvailability(CalendarAvailability availability) {
    final String id = availability.id.trim();
    if (id.isEmpty) {
      return this;
    }
    final Map<String, CalendarAvailability> updatedAvailability =
        Map<String, CalendarAvailability>.from(this.availability)
          ..[id] = availability;
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      availability: updatedAvailability,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel upsertAvailabilityOverlay({
    required String overlayId,
    required CalendarAvailabilityOverlay overlay,
  }) {
    final String trimmedId = overlayId.trim();
    if (trimmedId.isEmpty) {
      return this;
    }
    final Map<String, CalendarAvailabilityOverlay> updatedOverlays =
        Map<String, CalendarAvailabilityOverlay>.from(availabilityOverlays)
          ..[trimmedId] = overlay;
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      availabilityOverlays: updatedOverlays,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel removeAvailabilityOverlay(String overlayId) {
    final String trimmedId = overlayId.trim();
    if (trimmedId.isEmpty || !availabilityOverlays.containsKey(trimmedId)) {
      return this;
    }
    final Map<String, CalendarAvailabilityOverlay> updatedOverlays =
        Map<String, CalendarAvailabilityOverlay>.from(availabilityOverlays)
          ..remove(trimmedId);
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      availabilityOverlays: updatedOverlays,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel addJournal(CalendarJournal journal) {
    final updatedJournals = <String, CalendarJournal>{
      ...journals,
      journal.id: journal,
    };
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      journals: updatedJournals,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel updateJournal(CalendarJournal journal) {
    if (!journals.containsKey(journal.id)) {
      return this;
    }
    return addJournal(journal);
  }

  CalendarModel deleteJournal(String journalId) {
    if (!journals.containsKey(journalId)) {
      return this;
    }
    final Map<String, CalendarJournal> updatedJournals =
        Map<String, CalendarJournal>.from(journals)..remove(journalId);
    final DateTime now = DateTime.now();
    final updatedDeletedJournalIds = Map<String, DateTime>.from(
      deletedJournalIds,
    );
    updatedDeletedJournalIds[journalId] = now;
    final CalendarModel updated = copyWith(
      journals: updatedJournals,
      lastModified: now,
      deletedJournalIds: updatedDeletedJournalIds,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel replaceJournals(Map<String, CalendarJournal> replacements) {
    if (replacements.isEmpty) {
      return this;
    }
    final Map<String, CalendarJournal> updatedJournals =
        <String, CalendarJournal>{...journals, ...replacements};
    final DateTime now = DateTime.now();
    final CalendarModel updated = copyWith(
      journals: updatedJournals,
      lastModified: now,
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel removeTasks(Iterable<String> taskIds) {
    final updatedTasks = Map<String, CalendarTask>.from(tasks);
    final List<String> removedIds = <String>[];
    for (final id in taskIds) {
      if (updatedTasks.remove(id) != null) {
        removedIds.add(id);
      }
    }
    if (removedIds.isEmpty) {
      return this;
    }
    final now = DateTime.now();
    final updatedDeletedTaskIds = Map<String, DateTime>.from(deletedTaskIds);
    for (final id in removedIds) {
      updatedDeletedTaskIds[id] = now;
    }
    final updated = copyWith(
      tasks: updatedTasks,
      lastModified: now,
      deletedTaskIds: updatedDeletedTaskIds,
      criticalPaths: _removeMissingTasksFromPaths(removedIds, now: now),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel addCriticalPath(CalendarCriticalPath path) {
    final nextPaths = <String, CalendarCriticalPath>{
      ...criticalPaths,
      path.id: path,
    };
    final updated = copyWith(
      criticalPaths: nextPaths,
      lastModified: DateTime.now(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel updateCriticalPath(CalendarCriticalPath path) {
    if (!criticalPaths.containsKey(path.id)) {
      return this;
    }
    return addCriticalPath(path);
  }

  CalendarModel removeCriticalPath(String pathId) {
    final CalendarCriticalPath? path = criticalPaths[pathId];
    if (path == null) {
      return this;
    }
    final CalendarCriticalPath archived = path.archive();
    final nextPaths = Map<String, CalendarCriticalPath>.from(criticalPaths)
      ..[pathId] = archived;
    final updated = copyWith(
      criticalPaths: nextPaths,
      lastModified: DateTime.now(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  String criticalPathTaskId(String taskId) {
    final task = resolveTaskTarget(taskId)?.stored;
    if (task == null) throw CalendarTaskNotFoundException(taskId);
    if (task.hasRecurrenceData) throw _repeatConflict;
    return task.id;
  }

  CalendarModel addTaskToCriticalPath({
    required String pathId,
    required String taskId,
    int? index,
  }) {
    final CalendarCriticalPath? path = criticalPaths[pathId];
    if (path == null || path.isArchived) {
      return this;
    }
    final normalizedTaskId = criticalPathTaskId(taskId);
    if (path.taskIds.contains(normalizedTaskId)) {
      return this;
    }
    final CalendarCriticalPath updatedPath = path.addTask(
      normalizedTaskId,
      index: index,
    );
    final nextPaths = Map<String, CalendarCriticalPath>.from(criticalPaths)
      ..[pathId] = updatedPath;
    final updated = copyWith(
      criticalPaths: nextPaths,
      lastModified: DateTime.now(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel removeTaskFromCriticalPath({
    required String pathId,
    required String taskId,
  }) {
    final CalendarCriticalPath? path = criticalPaths[pathId];
    if (path == null) {
      return this;
    }
    final storedId = resolveTaskTarget(taskId)?.stored.id;
    if (storedId == null || !path.taskIds.contains(storedId)) return this;
    final CalendarCriticalPath updatedPath = path.removeTask(storedId);
    final nextPaths = Map<String, CalendarCriticalPath>.from(criticalPaths)
      ..[pathId] = updatedPath;
    final updated = copyWith(
      criticalPaths: nextPaths,
      lastModified: DateTime.now(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel reorderCriticalPath({
    required String pathId,
    required List<String> orderedTaskIds,
  }) {
    final CalendarCriticalPath? path = criticalPaths[pathId];
    if (path == null || path.isArchived) {
      return this;
    }
    final now = DateTime.now();
    final Set<String> unique = <String>{};
    final List<String> normalized = <String>[];
    for (final String id in orderedTaskIds) {
      if (!path.taskIds.contains(id) || !unique.add(id)) {
        continue;
      }
      normalized.add(id);
    }
    for (final String id in path.taskIds) {
      if (unique.add(id)) {
        normalized.add(id);
      }
    }
    final CalendarCriticalPath updatedPath = path.copyWith(
      taskIds: normalized,
      modifiedAt: now,
    );
    final nextPaths = Map<String, CalendarCriticalPath>.from(criticalPaths)
      ..[pathId] = updatedPath;
    final updated = copyWith(criticalPaths: nextPaths, lastModified: now);
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  Map<String, CalendarCriticalPath> _removeTaskFromPaths(
    String taskId, {
    required DateTime now,
  }) {
    var changed = false;
    final next = <String, CalendarCriticalPath>{};
    for (final MapEntry<String, CalendarCriticalPath> entry
        in criticalPaths.entries) {
      final CalendarCriticalPath path = entry.value;
      final List<String> filtered = path.taskIds
          .where((id) => id != taskId)
          .toList();
      if (filtered.length != path.taskIds.length) {
        changed = true;
        next[entry.key] = path.copyWith(
          taskIds: filtered,
          modifiedAt: path.modifiedAt.isAfter(now) ? path.modifiedAt : now,
        );
      } else {
        next[entry.key] = path;
      }
    }
    return changed ? next : criticalPaths;
  }

  Map<String, CalendarCriticalPath> _removeMissingTasksFromPaths(
    Iterable<String> removedTaskIds, {
    required DateTime now,
  }) {
    final Set<String> baseIds = removedTaskIds.toSet();
    var changed = false;
    final next = <String, CalendarCriticalPath>{};
    for (final MapEntry<String, CalendarCriticalPath> entry
        in criticalPaths.entries) {
      final CalendarCriticalPath path = entry.value;
      final List<String> filtered = path.taskIds
          .where((id) => !baseIds.contains(id))
          .toList(growable: false);
      if (filtered.length != path.taskIds.length) {
        changed = true;
        next[entry.key] = path.copyWith(taskIds: filtered, modifiedAt: now);
      } else {
        next[entry.key] = path;
      }
    }
    return changed ? next : criticalPaths;
  }
}

DateTime _normalizeSyncInstant(DateTime value) => value.toUtc();

int _compareSyncInstants(DateTime first, DateTime second) {
  final int firstMicros = _normalizeSyncInstant(first).microsecondsSinceEpoch;
  final int secondMicros = _normalizeSyncInstant(second).microsecondsSinceEpoch;
  if (firstMicros > secondMicros) {
    return 1;
  }
  if (firstMicros < secondMicros) {
    return -1;
  }
  return 0;
}

bool _isSyncInstantAfter(DateTime candidate, DateTime reference) =>
    _compareSyncInstants(candidate, reference) > 0;

DateTime? _latestTimestamp(DateTime? localTime, DateTime? remoteTime) {
  if (localTime == null) {
    return remoteTime == null ? null : _normalizeSyncInstant(remoteTime);
  }
  if (remoteTime == null) {
    return _normalizeSyncInstant(localTime);
  }
  return _isSyncInstantAfter(remoteTime, localTime)
      ? _normalizeSyncInstant(remoteTime)
      : _normalizeSyncInstant(localTime);
}

CalendarCollection? _mergeCollections(
  CalendarCollection? local,
  CalendarCollection? remote,
) {
  if (remote == null) {
    return local;
  }
  if (local == null) {
    return remote;
  }
  final zones = {
    for (final zone in local.timeZones) zone.tzid: zone,
    for (final zone in remote.timeZones) zone.tzid: zone,
  };
  final ordered = zones.values.toList()
    ..sort((a, b) => a.tzid.compareTo(b.tzid));
  return remote.copyWith(timeZones: ordered);
}

DateTime? _availabilityTimestamp(CalendarAvailability availability) {
  final CalendarIcsMeta? meta = availability.icsMeta;
  return meta?.lastModified ?? meta?.dtStamp ?? meta?.created;
}

Map<String, CalendarAvailability> _mergeAvailability(
  Map<String, CalendarAvailability> local,
  Map<String, CalendarAvailability> remote,
) {
  final merged = <String, CalendarAvailability>{};
  final allIds = <String>{...local.keys, ...remote.keys};
  for (final id in allIds) {
    final localAvailability = local[id];
    final remoteAvailability = remote[id];
    if (localAvailability == null && remoteAvailability != null) {
      merged[id] = remoteAvailability;
      continue;
    }
    if (localAvailability != null && remoteAvailability == null) {
      merged[id] = localAvailability;
      continue;
    }
    if (localAvailability != null && remoteAvailability != null) {
      final localStamp = _availabilityTimestamp(localAvailability);
      final remoteStamp = _availabilityTimestamp(remoteAvailability);
      if (localStamp == null && remoteStamp == null) {
        merged[id] = localAvailability;
        continue;
      }
      if (localStamp == null && remoteStamp != null) {
        merged[id] = remoteAvailability;
        continue;
      }
      if (localStamp != null && remoteStamp == null) {
        merged[id] = localAvailability;
        continue;
      }
      merged[id] = _isSyncInstantAfter(remoteStamp!, localStamp!)
          ? remoteAvailability
          : localAvailability;
    }
  }
  return merged;
}

Map<String, CalendarAvailabilityOverlay> _mergeAvailabilityOverlays(
  Map<String, CalendarAvailabilityOverlay> local,
  Map<String, CalendarAvailabilityOverlay> remote,
) {
  final merged = <String, CalendarAvailabilityOverlay>{};
  final allIds = <String>{...local.keys, ...remote.keys};
  for (final id in allIds) {
    final localOverlay = local[id];
    final remoteOverlay = remote[id];
    if (localOverlay == null && remoteOverlay != null) {
      merged[id] = remoteOverlay;
      continue;
    }
    if (localOverlay != null && remoteOverlay == null) {
      merged[id] = localOverlay;
      continue;
    }
    if (localOverlay != null && remoteOverlay != null) {
      merged[id] = localOverlay;
    }
  }
  return merged;
}

bool _shouldPreferRemote({
  required DateTime localModifiedAt,
  required DateTime remoteModifiedAt,
  required CalendarIcsMeta? localMeta,
  required CalendarIcsMeta? remoteMeta,
  int Function()? compareTiedContent,
}) {
  final int timestampComparison = _compareSyncInstants(
    remoteModifiedAt,
    localModifiedAt,
  );
  if (timestampComparison > 0) {
    return true;
  }
  if (timestampComparison < 0) {
    return false;
  }
  final int localSequence = localMeta?.sequence ?? _calendarSequenceDefault;
  final int remoteSequence = remoteMeta?.sequence ?? _calendarSequenceDefault;
  if (remoteSequence != localSequence) {
    return remoteSequence > localSequence;
  }
  if (compareTiedContent == null) {
    return false;
  }
  return compareTiedContent() > 0;
}

CalendarTask _mergeTaskRevision(CalendarTask local, CalendarTask remote) {
  if (local == remote) return local;
  if (_sameCalendarValue(local, remote)) {
    return remote.isRead && !local.isRead
        ? local.copyWith(isRead: true)
        : local;
  }
  final preferRemote = _shouldPreferRemote(
    localModifiedAt: local.modifiedAt,
    remoteModifiedAt: remote.modifiedAt,
    localMeta: local.icsMeta,
    remoteMeta: remote.icsMeta,
    compareTiedContent: () => _compareTaskContent(remote, local),
  );
  return preferRemote ? remote : local;
}

int _compareTaskContent(CalendarTask remote, CalendarTask local) {
  Object? canonicalize(Object? value) {
    if (value is Map<String, dynamic>) {
      return <String, Object?>{
        for (final key in value.keys.toList()..sort())
          key: canonicalize(value[key]),
      };
    }
    if (value is List) {
      return value.map(canonicalize).toList(growable: false);
    }
    return value;
  }

  String content(CalendarTask task) {
    final fields = task.normalizedForSync().toJson()..remove('is_read');
    return jsonEncode(canonicalize(fields));
  }

  return content(remote).compareTo(content(local));
}

extension CalendarModelRemoteMerge on CalendarModel {
  ({CalendarModel model, bool applied}) mergeRemoteTask(
    CalendarTask remoteTask, {
    required bool deleted,
  }) {
    if (!deleted) {
      final CalendarTask? localTask = tasks[remoteTask.id];
      if (localTask == null) {
        final DateTime? deletedAt = deletedTaskIds[remoteTask.id];
        if (deletedAt != null &&
            !_isSyncInstantAfter(remoteTask.modifiedAt, deletedAt)) {
          return _mergeResult(this);
        }
        final CalendarModel updated = _clearTaskTombstone(
          remoteTask.id,
        ).restoreTasks({remoteTask.id: remoteTask});
        return _mergeResult(updated);
      }
      final selected = _mergeTaskRevision(localTask, remoteTask);
      if (identical(selected, localTask)) return _mergeResult(this);
      if (_sameCalendarValue(localTask, selected)) {
        final acknowledged = copyWith(tasks: {...tasks, selected.id: selected});
        return _mergeResult(
          acknowledged.copyWith(checksum: acknowledged.calculateChecksum()),
        );
      }
      return _mergeResult(restoreTasks({selected.id: selected}));
    }

    final CalendarTask? existing = tasks[remoteTask.id];
    if (existing != null) {
      if (_shouldPreferRemote(
        localModifiedAt: remoteTask.modifiedAt,
        remoteModifiedAt: existing.modifiedAt,
        localMeta: remoteTask.icsMeta,
        remoteMeta: existing.icsMeta,
      )) {
        return _mergeResult(this);
      }
    } else {
      final DateTime? deletedAt = deletedTaskIds[remoteTask.id];
      if (deletedAt != null &&
          !_isSyncInstantAfter(remoteTask.modifiedAt, deletedAt)) {
        return _mergeResult(this);
      }
    }

    return _mergeResult(
      existing == null
          ? _withTaskTombstone(remoteTask.id, remoteTask.modifiedAt)
          : _deleteTaskAt(remoteTask.id, remoteTask.modifiedAt),
    );
  }

  ({CalendarModel model, bool applied}) mergeRemoteDayEvent(
    DayEvent remoteEvent, {
    required bool deleted,
  }) {
    if (!deleted) {
      final DayEvent? localEvent = dayEvents[remoteEvent.id];
      if (localEvent == null) {
        final DateTime? deletedAt = deletedDayEventIds[remoteEvent.id];
        if (deletedAt != null &&
            !_isSyncInstantAfter(remoteEvent.modifiedAt, deletedAt)) {
          return _mergeResult(this);
        }
        final CalendarModel updated = _clearDayEventTombstone(
          remoteEvent.id,
        ).addDayEvent(remoteEvent);
        return _mergeResult(updated);
      }
      if (!_shouldPreferRemote(
        localModifiedAt: localEvent.modifiedAt,
        remoteModifiedAt: remoteEvent.modifiedAt,
        localMeta: localEvent.icsMeta,
        remoteMeta: remoteEvent.icsMeta,
      )) {
        return _mergeResult(this);
      }
      return _mergeResult(updateDayEvent(remoteEvent));
    }

    final DayEvent? existing = dayEvents[remoteEvent.id];
    if (existing != null) {
      if (!_shouldPreferRemote(
        localModifiedAt: existing.modifiedAt,
        remoteModifiedAt: remoteEvent.modifiedAt,
        localMeta: existing.icsMeta,
        remoteMeta: remoteEvent.icsMeta,
      )) {
        return _mergeResult(this);
      }
    } else {
      final DateTime? deletedAt = deletedDayEventIds[remoteEvent.id];
      if (deletedAt != null &&
          !_isSyncInstantAfter(remoteEvent.modifiedAt, deletedAt)) {
        return _mergeResult(this);
      }
    }

    CalendarModel baseModel = existing == null
        ? this
        : deleteDayEvent(remoteEvent.id);
    if (existing != null) {
      baseModel = baseModel._clearDayEventTombstone(remoteEvent.id);
    }
    return _mergeResult(
      baseModel._withDayEventTombstone(remoteEvent.id, remoteEvent.modifiedAt),
    );
  }

  ({CalendarModel model, bool applied}) mergeRemoteJournal(
    CalendarJournal remoteJournal, {
    required bool deleted,
  }) {
    if (!deleted) {
      final CalendarJournal? localJournal = journals[remoteJournal.id];
      if (localJournal == null) {
        final DateTime? deletedAt = deletedJournalIds[remoteJournal.id];
        if (deletedAt != null &&
            !_isSyncInstantAfter(remoteJournal.modifiedAt, deletedAt)) {
          return _mergeResult(this);
        }
        final CalendarModel updated = _clearJournalTombstone(
          remoteJournal.id,
        ).addJournal(remoteJournal);
        return _mergeResult(updated);
      }
      if (!_shouldPreferRemote(
        localModifiedAt: localJournal.modifiedAt,
        remoteModifiedAt: remoteJournal.modifiedAt,
        localMeta: localJournal.icsMeta,
        remoteMeta: remoteJournal.icsMeta,
      )) {
        return _mergeResult(this);
      }
      return _mergeResult(updateJournal(remoteJournal));
    }

    final CalendarJournal? existing = journals[remoteJournal.id];
    if (existing != null) {
      if (!_shouldPreferRemote(
        localModifiedAt: existing.modifiedAt,
        remoteModifiedAt: remoteJournal.modifiedAt,
        localMeta: existing.icsMeta,
        remoteMeta: remoteJournal.icsMeta,
      )) {
        return _mergeResult(this);
      }
    } else {
      final DateTime? deletedAt = deletedJournalIds[remoteJournal.id];
      if (deletedAt != null &&
          !_isSyncInstantAfter(remoteJournal.modifiedAt, deletedAt)) {
        return _mergeResult(this);
      }
    }

    CalendarModel baseModel = existing == null
        ? this
        : deleteJournal(remoteJournal.id);
    if (existing != null) {
      baseModel = baseModel._clearJournalTombstone(remoteJournal.id);
    }
    return _mergeResult(
      baseModel._withJournalTombstone(
        remoteJournal.id,
        remoteJournal.modifiedAt,
      ),
    );
  }

  ({CalendarModel model, bool applied}) mergeRemoteCriticalPath(
    CalendarCriticalPath remotePath, {
    required bool deleted,
  }) {
    if (!deleted) {
      final CalendarCriticalPath? localPath = criticalPaths[remotePath.id];
      if (localPath == null) {
        final DateTime? deletedAt = deletedCriticalPathIds[remotePath.id];
        if (deletedAt != null &&
            !_isSyncInstantAfter(remotePath.modifiedAt, deletedAt)) {
          return _mergeResult(this);
        }
        final CalendarModel updated = _clearCriticalPathTombstone(
          remotePath.id,
        ).addCriticalPath(remotePath);
        return _mergeResult(updated);
      }
      if (!_isSyncInstantAfter(remotePath.modifiedAt, localPath.modifiedAt)) {
        return _mergeResult(this);
      }
      return _mergeResult(updateCriticalPath(remotePath));
    }

    final CalendarCriticalPath? existing = criticalPaths[remotePath.id];
    if (existing != null) {
      if (!_isSyncInstantAfter(remotePath.modifiedAt, existing.modifiedAt)) {
        return _mergeResult(this);
      }
    } else {
      final DateTime? deletedAt = deletedCriticalPathIds[remotePath.id];
      if (deletedAt != null &&
          !_isSyncInstantAfter(remotePath.modifiedAt, deletedAt)) {
        return _mergeResult(this);
      }
    }

    final CalendarModel baseModel = existing == null
        ? this
        : _archiveCriticalPathForRemoteDelete(
            remotePath.id,
            modifiedAt: remotePath.modifiedAt,
          );
    return _mergeResult(
      baseModel._withCriticalPathTombstone(
        remotePath.id,
        remotePath.modifiedAt,
      ),
    );
  }

  ({CalendarModel model, bool applied}) _mergeResult(CalendarModel updated) =>
      (model: updated, applied: !identical(updated, this));

  CalendarModel _clearTaskTombstone(String taskId) {
    if (!deletedTaskIds.containsKey(taskId)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedTaskIds =
        Map<String, DateTime>.from(deletedTaskIds)..remove(taskId);
    return copyWith(deletedTaskIds: updatedDeletedTaskIds);
  }

  CalendarModel _clearDayEventTombstone(String eventId) {
    if (!deletedDayEventIds.containsKey(eventId)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedDayEventIds =
        Map<String, DateTime>.from(deletedDayEventIds)..remove(eventId);
    return copyWith(deletedDayEventIds: updatedDeletedDayEventIds);
  }

  CalendarModel _clearJournalTombstone(String journalId) {
    if (!deletedJournalIds.containsKey(journalId)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedJournalIds =
        Map<String, DateTime>.from(deletedJournalIds)..remove(journalId);
    return copyWith(deletedJournalIds: updatedDeletedJournalIds);
  }

  CalendarModel _clearCriticalPathTombstone(String pathId) {
    if (!deletedCriticalPathIds.containsKey(pathId)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedCriticalPathIds =
        Map<String, DateTime>.from(deletedCriticalPathIds)..remove(pathId);
    return copyWith(deletedCriticalPathIds: updatedDeletedCriticalPathIds);
  }

  CalendarModel _withTaskTombstone(String taskId, DateTime deletedAt) {
    final DateTime normalizedDeletedAt = _normalizeSyncInstant(deletedAt);
    final DateTime? existing = deletedTaskIds[taskId];
    if (existing != null &&
        !_isSyncInstantAfter(normalizedDeletedAt, existing)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedTaskIds =
        Map<String, DateTime>.from(deletedTaskIds)
          ..[taskId] = normalizedDeletedAt;
    final CalendarModel updated = copyWith(
      deletedTaskIds: updatedDeletedTaskIds,
      lastModified: DateTime.now().toUtc(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel _withDayEventTombstone(String eventId, DateTime deletedAt) {
    final DateTime normalizedDeletedAt = _normalizeSyncInstant(deletedAt);
    final DateTime? existing = deletedDayEventIds[eventId];
    if (existing != null &&
        !_isSyncInstantAfter(normalizedDeletedAt, existing)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedDayEventIds =
        Map<String, DateTime>.from(deletedDayEventIds)
          ..[eventId] = normalizedDeletedAt;
    final CalendarModel updated = copyWith(
      deletedDayEventIds: updatedDeletedDayEventIds,
      lastModified: DateTime.now().toUtc(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel _withJournalTombstone(String journalId, DateTime deletedAt) {
    final DateTime normalizedDeletedAt = _normalizeSyncInstant(deletedAt);
    final DateTime? existing = deletedJournalIds[journalId];
    if (existing != null &&
        !_isSyncInstantAfter(normalizedDeletedAt, existing)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedJournalIds =
        Map<String, DateTime>.from(deletedJournalIds)
          ..[journalId] = normalizedDeletedAt;
    final CalendarModel updated = copyWith(
      deletedJournalIds: updatedDeletedJournalIds,
      lastModified: DateTime.now().toUtc(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel _withCriticalPathTombstone(String pathId, DateTime deletedAt) {
    final DateTime normalizedDeletedAt = _normalizeSyncInstant(deletedAt);
    final DateTime? existing = deletedCriticalPathIds[pathId];
    if (existing != null &&
        !_isSyncInstantAfter(normalizedDeletedAt, existing)) {
      return this;
    }
    final Map<String, DateTime> updatedDeletedCriticalPathIds =
        Map<String, DateTime>.from(deletedCriticalPathIds)
          ..[pathId] = normalizedDeletedAt;
    final CalendarModel updated = copyWith(
      deletedCriticalPathIds: updatedDeletedCriticalPathIds,
      lastModified: DateTime.now().toUtc(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  CalendarModel _archiveCriticalPathForRemoteDelete(
    String pathId, {
    required DateTime modifiedAt,
  }) {
    final CalendarCriticalPath? existing = criticalPaths[pathId];
    if (existing == null) {
      return this;
    }
    final Map<String, CalendarCriticalPath> updatedPaths =
        Map<String, CalendarCriticalPath>.from(criticalPaths)
          ..[pathId] = existing.copyWith(
            isArchived: true,
            modifiedAt: modifiedAt,
          );
    final CalendarModel updated = copyWith(
      criticalPaths: updatedPaths,
      lastModified: DateTime.now().toUtc(),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }
}

extension CalendarModelMerge on CalendarModel {
  CalendarModel mergeSnapshots(Iterable<CalendarModel> snapshots) {
    if (snapshots.every((model) => model.checksum == checksum)) {
      return _finishMerge(this);
    }
    final remote = snapshots.reduce(
      (model, next) => model._mergeRevisions(next),
    );
    return mergeWith(remote);
  }

  CalendarModel mergeWith(CalendarModel remote) =>
      _finishMerge(_mergeRevisions(remote));

  CalendarModel _finishMerge(CalendarModel merged) {
    final deleted = merged.deletedTaskIds;
    Map<String, CalendarCriticalPath>? paths;
    if (deleted.isNotEmpty) {
      for (final entry in merged.criticalPaths.entries) {
        final path = entry.value;
        if (!path.taskIds.any(deleted.containsKey)) continue;
        paths ??= Map.of(merged.criticalPaths);
        paths[entry.key] = path.copyWith(
          taskIds: path.taskIds
              .where((id) => !deleted.containsKey(id))
              .toList(),
        );
      }
    }
    if (paths == null && identical(merged, this)) return this;
    final result = paths == null
        ? merged
        : merged.copyWith(criticalPaths: paths);
    return result.copyWith(checksum: result.calculateChecksum());
  }

  CalendarModel _mergeRevisions(CalendarModel remote) {
    final mergedTasks = <String, CalendarTask>{};
    final mergedDeletedTaskIds = <String, DateTime>{};
    final allTaskIds = <String>{
      ...tasks.keys,
      ...remote.tasks.keys,
      ...deletedTaskIds.keys,
      ...remote.deletedTaskIds.keys,
    };

    for (final id in allTaskIds) {
      final CalendarTask? localTask = tasks[id];
      final CalendarTask? remoteTask = remote.tasks[id];
      final DateTime? localDeletedAt = deletedTaskIds[id];
      final DateTime? remoteDeletedAt = remote.deletedTaskIds[id];
      final DateTime? deletedAt = _latestTimestamp(
        localDeletedAt,
        remoteDeletedAt,
      );

      CalendarTask? selectedTask;
      if (localTask == null) {
        selectedTask = remoteTask;
      } else if (remoteTask == null) {
        selectedTask = localTask;
      } else {
        selectedTask = _mergeTaskRevision(localTask, remoteTask);
      }

      if (selectedTask == null) {
        if (deletedAt != null) {
          mergedDeletedTaskIds[id] = _normalizeSyncInstant(deletedAt);
        }
        continue;
      }

      if (deletedAt != null &&
          !_isSyncInstantAfter(selectedTask.modifiedAt, deletedAt)) {
        mergedDeletedTaskIds[id] = _normalizeSyncInstant(deletedAt);
        continue;
      }

      mergedTasks[id] = selectedTask;
    }

    final mergedDayEvents = <String, DayEvent>{};
    final mergedDeletedDayEventIds = <String, DateTime>{};
    final allEventIds = <String>{
      ...dayEvents.keys,
      ...remote.dayEvents.keys,
      ...deletedDayEventIds.keys,
      ...remote.deletedDayEventIds.keys,
    };

    for (final id in allEventIds) {
      final DayEvent? localEvent = dayEvents[id];
      final DayEvent? remoteEvent = remote.dayEvents[id];
      final DateTime? localDeletedAt = deletedDayEventIds[id];
      final DateTime? remoteDeletedAt = remote.deletedDayEventIds[id];
      final DateTime? deletedAt = _latestTimestamp(
        localDeletedAt,
        remoteDeletedAt,
      );

      DayEvent? selectedEvent;
      if (localEvent == null) {
        selectedEvent = remoteEvent;
      } else if (remoteEvent == null) {
        selectedEvent = localEvent;
      } else {
        final bool preferRemote = _shouldPreferRemote(
          localModifiedAt: localEvent.modifiedAt,
          remoteModifiedAt: remoteEvent.modifiedAt,
          localMeta: localEvent.icsMeta,
          remoteMeta: remoteEvent.icsMeta,
        );
        selectedEvent = preferRemote ? remoteEvent : localEvent;
      }

      if (selectedEvent == null) {
        if (deletedAt != null) {
          mergedDeletedDayEventIds[id] = _normalizeSyncInstant(deletedAt);
        }
        continue;
      }

      if (deletedAt != null &&
          !_isSyncInstantAfter(selectedEvent.modifiedAt, deletedAt)) {
        mergedDeletedDayEventIds[id] = _normalizeSyncInstant(deletedAt);
        continue;
      }

      mergedDayEvents[id] = selectedEvent;
    }

    final mergedJournals = <String, CalendarJournal>{};
    final mergedDeletedJournalIds = <String, DateTime>{};
    final allJournalIds = <String>{
      ...journals.keys,
      ...remote.journals.keys,
      ...deletedJournalIds.keys,
      ...remote.deletedJournalIds.keys,
    };

    for (final id in allJournalIds) {
      final CalendarJournal? localJournal = journals[id];
      final CalendarJournal? remoteJournal = remote.journals[id];
      final DateTime? localDeletedAt = deletedJournalIds[id];
      final DateTime? remoteDeletedAt = remote.deletedJournalIds[id];
      final DateTime? deletedAt = _latestTimestamp(
        localDeletedAt,
        remoteDeletedAt,
      );

      CalendarJournal? selectedJournal;
      if (localJournal == null) {
        selectedJournal = remoteJournal;
      } else if (remoteJournal == null) {
        selectedJournal = localJournal;
      } else {
        final bool preferRemote = _shouldPreferRemote(
          localModifiedAt: localJournal.modifiedAt,
          remoteModifiedAt: remoteJournal.modifiedAt,
          localMeta: localJournal.icsMeta,
          remoteMeta: remoteJournal.icsMeta,
        );
        selectedJournal = preferRemote ? remoteJournal : localJournal;
      }

      if (selectedJournal == null) {
        if (deletedAt != null) {
          mergedDeletedJournalIds[id] = _normalizeSyncInstant(deletedAt);
        }
        continue;
      }

      if (deletedAt != null &&
          !_isSyncInstantAfter(selectedJournal.modifiedAt, deletedAt)) {
        mergedDeletedJournalIds[id] = _normalizeSyncInstant(deletedAt);
        continue;
      }

      mergedJournals[id] = selectedJournal;
    }

    final mergedPaths = <String, CalendarCriticalPath>{};
    final mergedDeletedCriticalPathIds = <String, DateTime>{};
    final allPathIds = <String>{
      ...criticalPaths.keys,
      ...remote.criticalPaths.keys,
      ...deletedCriticalPathIds.keys,
      ...remote.deletedCriticalPathIds.keys,
    };

    for (final id in allPathIds) {
      final CalendarCriticalPath? localPath = criticalPaths[id];
      final CalendarCriticalPath? remotePath = remote.criticalPaths[id];
      final DateTime? localDeletedAt = deletedCriticalPathIds[id];
      final DateTime? remoteDeletedAt = remote.deletedCriticalPathIds[id];
      final DateTime? deletedAt = _latestTimestamp(
        localDeletedAt,
        remoteDeletedAt,
      );

      CalendarCriticalPath? selectedPath;
      if (localPath == null) {
        selectedPath = remotePath;
      } else if (remotePath == null) {
        selectedPath = localPath;
      } else {
        selectedPath =
            _isSyncInstantAfter(remotePath.modifiedAt, localPath.modifiedAt)
            ? remotePath
            : localPath;
      }

      if (selectedPath == null) {
        if (deletedAt != null) {
          mergedDeletedCriticalPathIds[id] = _normalizeSyncInstant(deletedAt);
        }
        continue;
      }

      if (deletedAt != null &&
          !_isSyncInstantAfter(selectedPath.modifiedAt, deletedAt)) {
        mergedDeletedCriticalPathIds[id] = _normalizeSyncInstant(deletedAt);
        continue;
      }

      mergedPaths[id] = selectedPath;
    }

    final mergedAvailability = _mergeAvailability(
      availability,
      remote.availability,
    );
    final mergedAvailabilityOverlays = _mergeAvailabilityOverlays(
      availabilityOverlays,
      remote.availabilityOverlays,
    );
    final mergedCollection = _mergeCollections(collection, remote.collection);
    final DateTime mergedLastModified = _latestTimestamp(
      lastModified,
      remote.lastModified,
    )!;
    return CalendarModel(
      tasks: mergedTasks,
      dayEvents: mergedDayEvents,
      journals: mergedJournals,
      criticalPaths: mergedPaths,
      availability: mergedAvailability,
      availabilityOverlays: mergedAvailabilityOverlays,
      collection: mergedCollection,
      deletedTaskIds: mergedDeletedTaskIds,
      deletedDayEventIds: mergedDeletedDayEventIds,
      deletedJournalIds: mergedDeletedJournalIds,
      deletedCriticalPathIds: mergedDeletedCriticalPathIds,
      lastModified: mergedLastModified,
      checksum: '',
    );
  }
}

extension CalendarModelX on CalendarModel {
  CalendarTask resolveTaskSchedule(CalendarTask task) =>
      const CalendarIcsCodec().resolveRetainedTaskDates(task, collection);

  bool get hasCalendarData =>
      tasks.isNotEmpty ||
      dayEvents.isNotEmpty ||
      journals.isNotEmpty ||
      criticalPaths.isNotEmpty ||
      availability.isNotEmpty ||
      availabilityOverlays.isNotEmpty;

  Set<String> storedTaskIds(Iterable<String> ids) => {
    for (final id in ids)
      if (resolveTaskTarget(id) case final target?) target.stored.id,
  };

  CalendarTask? resolveTaskInstance(String taskId) =>
      resolveTaskTarget(taskId)?.instance;

  ({CalendarTask stored, CalendarTask instance})? resolveTaskTarget(
    String taskId,
  ) {
    final direct = tasks[taskId];
    if (direct != null) {
      if (direct.id != taskId) return null;
      return (stored: direct, instance: direct);
    }
    final seriesId = baseTaskIdFrom(taskId);
    final baseTask = tasks[seriesId];
    if (baseTask == null || baseTask.id != seriesId) return null;
    final occurrence = baseTask.occurrenceForId(taskId, collection: collection);
    if (occurrence == null || occurrence.id != taskId) return null;
    final start = occurrence.scheduledTime;
    if (start == null) return null;
    for (final current in baseTask.occurrencesIntersecting(
      start,
      start.add(const Duration(microseconds: 1)),
      collection: collection,
    )) {
      if (current.id == taskId) return (stored: baseTask, instance: current);
    }
    return null;
  }

  DayEvent? resolveDayEventEditorTarget(
    DayEvent displayedEvent, {
    required bool editSeries,
  }) {
    final exactEvent = dayEvents[displayedEvent.id];
    if (exactEvent != null) {
      if (exactEvent.id != displayedEvent.id ||
          editSeries !=
              (exactEvent.recurrence != null &&
                  !exactEvent.recurrence!.isNone)) {
        return null;
      }
      return exactEvent;
    }
    if (!editSeries) return null;
    final seriesId = baseTaskIdFrom(displayedEvent.id);
    final series = dayEvents[seriesId];
    if (series == null ||
        series.id != seriesId ||
        series.recurrence == null ||
        series.recurrence!.isNone) {
      return null;
    }
    final occurrences = series.occurrencesIntersecting(
      displayedEvent.normalizedStart,
      displayedEvent.normalizedEnd,
    );
    if (!occurrences.any((event) => event.id == displayedEvent.id)) {
      return null;
    }
    return series;
  }

  List<CalendarCriticalPath> get activeCriticalPaths {
    final List<CalendarCriticalPath> active = criticalPaths.values
        .where((path) => !path.isArchived)
        .toList(growable: false);
    active.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return active;
  }
}
