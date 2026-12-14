// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'calendar_ics_codec.dart';

const String _foldStartProperty = 'X-AXICHAT-FOLD-START';

extension CalendarIcsSchedulingCodec on CalendarIcsCodec {
  ({Map<String, CalendarTask> tasks, CalendarCollection? collection})
  prepareTaskImport(
    Map<String, CalendarTask> tasks,
    CalendarCollection? source,
    CalendarCollection? destination,
  ) {
    final existing = {
      for (final zone
          in destination?.timeZones ?? const <CalendarTimeZoneDefinition>[])
        zone.tzid: zone,
    };
    final supplied = {
      for (final zone
          in source?.timeZones ?? const <CalendarTimeZoneDefinition>[])
        zone.tzid: zone,
    };
    if (existing.isEmpty && supplied.isEmpty) {
      return (tasks: tasks, collection: source);
    }

    final aliases = <String, String>{};
    for (final id in {...supplied.keys, ..._taskZoneIds(tasks.values)}) {
      final current = existing[id];
      var incoming = supplied[id];
      if (current == incoming) continue;
      if (current == null && timeZoneLocation(id) == null) continue;
      if (incoming == null) {
        incoming = _generatedTimeZoneDefinition(id, firstYear: 1);
        if (incoming == null) {
          throw const FormatException('Unresolved task time zone');
        }
      }
      final digest = sha256.convert(
        utf8.encode(jsonEncode(incoming.component.toJson())),
      );
      final alias = 'TZID-$digest';
      final renamed = incoming.copyWith(
        tzid: alias,
        component: incoming.component.copyWith(
          properties: [
            for (final property in incoming.component.properties)
              if (property.name == _icsPropertyTzid)
                property.copyWith(value: alias, encodedValue: null)
              else
                property,
          ],
        ),
      );
      for (final zones in [existing, supplied]) {
        if (zones.containsKey(alias) && zones[alias] != renamed) {
          throw const FormatException('Conflicting time zone identifier');
        }
      }
      aliases[id] = alias;
      supplied.remove(id);
      supplied[alias] = renamed;
    }
    if (aliases.isEmpty) return (tasks: tasks, collection: source);
    final remap = _TaskTimeZones(aliases);
    final collection = source == null
        ? destination!.copyWith(timeZones: supplied.values.toList())
        : source.copyWith(
            timeZone: remap.id(source.timeZone),
            timeZones: supplied.values.toList(),
          );
    return (
      tasks: tasks.map((id, task) => MapEntry(id, remap.task(task))),
      collection: collection,
    );
  }

  CalendarCollection? taskTimeZones(
    Iterable<CalendarTask> tasks,
    CalendarCollection? source,
  ) {
    if (source == null || source.timeZones.isEmpty) return null;
    final ids = _taskZoneIds(tasks);
    final zones = source.timeZones
        .where((zone) => ids.contains(zone.tzid))
        .toList();
    return zones.isEmpty
        ? null
        : CalendarCollection(
            id: source.id,
            name: '',
            version: '2.0',
            timeZones: zones,
          );
  }

  CalendarDateTime? schedulingTaskStart(
    CalendarTask task,
    CalendarCollection? collection,
  ) => _currentSchedulingDate(
    task.scheduledTime,
    _rawProperty(task.icsMeta, _icsPropertyDtStart),
    collection?.timeZone,
  );

  CalendarDateTime? schedulingRecurrenceSource(
    CalendarTask task,
    CalendarCollection? collection,
  ) {
    final stored = task.scheduledTime;
    final raw = _rawProperty(task.icsMeta, _icsPropertyDtStart);
    if (!task.hasRecurrenceData ||
        task.hasDerivedInstance ||
        stored == null ||
        raw == null) {
      return null;
    }
    final reference = raw.importedDate;
    if (reference == null
        ? stored.isUtc || _parseDateTime(raw)?.value != stored
        : reference != stored) {
      return null;
    }
    final source = _parseDateTime(raw, useSourceWallTime: true);
    if (source?.tzid == null ||
        resolveSchedulingDateTime(source!, collection) == null) {
      return null;
    }
    return source;
  }

  bool Function(DateTime)? recurrenceWallTimeValidator(
    CalendarTask task,
    CalendarCollection? collection,
  ) {
    final source = schedulingTaskStart(task, collection);
    final zone = source?.tzid?.trim();
    if (source == null ||
        source.isAllDay ||
        source.isFloating ||
        zone == null ||
        zone.isEmpty) {
      return null;
    }
    final definition = _schedulingTimeZoneDefinition(zone, collection);
    if (definition != null) {
      int? year;
      List<_TimeZoneTransition>? transitions;
      return (wallTime) {
        if (year != wallTime.year) {
          year = wallTime.year;
          transitions = _timeZoneTransitionsThrough(definition, wallTime);
        }
        return transitions?.any((transition) => transition.skips(wallTime)) !=
            true;
      };
    }
    final location = timeZoneLocation(zone);
    if (location == null) return null;
    return (wallTime) {
      final zoned = tz.TZDateTime(
        location,
        wallTime.year,
        wallTime.month,
        wallTime.day,
        wallTime.hour,
        wallTime.minute,
        wallTime.second,
        wallTime.millisecond,
        wallTime.microsecond,
      );
      return zoned.microsecondsSinceEpoch +
              zoned.timeZoneOffset.inMicroseconds ==
          wallTime.microsecondsSinceEpoch;
    };
  }

  CalendarDateTime? schedulingTaskEnd(
    CalendarTask task,
    CalendarCollection? collection,
  ) => _currentSchedulingDate(
    task.effectiveEndDate,
    _rawProperty(task.icsMeta, _icsPropertyDtEnd),
    collection?.timeZone,
  );

  CalendarTask resolveRetainedTaskDates(
    CalendarTask task,
    CalendarCollection? collection,
  ) {
    if (task.hasDerivedInstance || task.icsMeta == null) return task;

    DateTime? resolve(String name, DateTime? stored) {
      final raw = _rawProperty(task.icsMeta, name);
      if (stored == null || stored.isUtc || raw?.importedDate != stored) {
        return stored;
      }
      final source = _parseDateTime(raw!, useSourceWallTime: true);
      if (source == null || source.tzid == null || source.isAllDay) {
        return stored;
      }
      return resolveSchedulingDateTime(source, collection) ?? stored;
    }

    final start = resolve(_icsPropertyDtStart, task.scheduledTime);
    var end = resolve(_icsPropertyDtEnd, task.endDate);
    final durationProperty = _taskDurationProperty(task.icsMeta);
    if (start != null &&
        start != task.scheduledTime &&
        durationProperty != null &&
        task.duration != null &&
        CalendarRawProperty.parseDuration(durationProperty.value) ==
            task.duration &&
        (task.endDate == null ||
            task.endDate == task.scheduledTime?.add(task.duration!))) {
      final source = schedulingTaskStart(task, collection);
      if (source != null) {
        end =
            resolveSchedulingTaskEnd(
              task: task,
              start: source,
              resolvedStart: start,
              collection: collection,
            ) ??
            start.add(task.duration!);
      }
    }
    if (task.duration == Duration.zero &&
        task.endDate == task.scheduledTime &&
        _rawProperty(task.icsMeta, _icsPropertyDtEnd) == null) {
      end = start;
    }
    final due = resolve(_icsPropertyDue, task.deadline);
    if (start == task.scheduledTime &&
        end == task.endDate &&
        due == task.deadline) {
      return task;
    }
    return task.copyWith(
      scheduledTime: start,
      endDate: end,
      deadline: due,
      duration: start != null && end != null && end.isAfter(start)
          ? end.difference(start)
          : task.duration,
    );
  }

  TaskOccurrenceOverride resolveRetainedOccurrenceDates(
    TaskOccurrenceOverride override,
    CalendarCollection? collection,
  ) {
    DateTime? resolve(CalendarRawProperty? raw, DateTime? stored) {
      if (stored == null ||
          raw == null ||
          _parseDateTime(raw)?.value != stored) {
        return null;
      }
      final source = _parseDateTime(raw, useSourceWallTime: true);
      return source == null
          ? null
          : resolveSchedulingDateTime(source, collection);
    }

    final resolvedStart = resolve(
      _firstProperty(override.rawProperties, _icsPropertyDtStart),
      override.scheduledTime,
    );
    final endProperty = _firstProperty(
      override.rawProperties,
      _icsPropertyDtEnd,
    );
    final resolvedEnd = resolve(endProperty, override.endDate);
    final start = resolvedStart ?? override.scheduledTime;
    if (endProperty != null && start != null && override.endDate != null) {
      final duration =
          resolvedStart != null &&
              resolvedEnd != null &&
              resolvedStart.isUtc == resolvedEnd.isUtc
          ? resolvedEnd.difference(resolvedStart)
          : override.duration;
      if (duration == null) return override;
      return override.copyWith(
        scheduledTime: start,
        endDate: start.add(duration),
        duration: duration,
      );
    }
    var end = resolvedEnd ?? override.endDate;
    if (start != null &&
        start != override.scheduledTime &&
        end ==
            override.scheduledTime?.add(override.duration ?? Duration.zero)) {
      end = start.add(override.duration ?? Duration.zero);
    }
    return override.copyWith(scheduledTime: start, endDate: end);
  }

  CalendarTask updateTaskSchedulingDates({
    required CalendarTask previous,
    required CalendarTask updated,
    required CalendarCollection? collection,
    bool preserveStoredDates = false,
  }) {
    final meta = updated.icsMeta;
    if (meta == null) {
      return !updated.hasRecurrenceData &&
              updated.scheduledTime != previous.scheduledTime
          ? updated.copyWith(
              scheduledTime: updated.scheduledTime?.toUtc(),
              endDate: updated.endDate?.toUtc(),
            )
          : updated;
    }
    final original = resolveRetainedTaskDates(previous, collection);
    bool sameBoundary(DateTime? stored, DateTime? resolved, DateTime? next) =>
        (preserveStoredDates && next == stored) ||
        (resolved == null
            ? next == null
            : next != null && resolved.isAtSameMomentAs(next));

    final scheduleChanged =
        !sameBoundary(
          previous.scheduledTime,
          original.scheduledTime,
          updated.scheduledTime,
        ) ||
        !sameBoundary(
          previous.effectiveEndDate,
          original.effectiveEndDate,
          updated.effectiveEndDate,
        ) ||
        (updated.duration != previous.duration &&
            updated.duration != original.duration);

    final startProperty = _rawProperty(meta, _icsPropertyDtStart);
    final task =
        scheduleChanged &&
            startProperty?.parameters.firstValue(_icsParamTzid) != null
        ? updated.copyWith(
            scheduledTime:
                (preserveStoredDates &&
                            updated.scheduledTime == previous.scheduledTime
                        ? original.scheduledTime
                        : updated.scheduledTime)
                    ?.toUtc(),
            endDate:
                (preserveStoredDates && updated.endDate == previous.endDate
                        ? original.endDate
                        : updated.endDate)
                    ?.toUtc(),
          )
        : updated;

    CalendarRawProperty update(
      CalendarRawProperty raw,
      DateTime? before,
      DateTime? after,
      DateTime? stored,
    ) {
      if (after == null || (preserveStoredDates && after == stored)) return raw;
      if (before?.isAtSameMomentAs(after) == true) {
        return raw.importedDate == null
            ? raw
            : raw.copyWith(importedDate: after);
      }
      final source = _parseDateTime(raw, useSourceWallTime: true);
      if (source == null) return raw;
      final wall = schedulingWallTimeForSource(
        instant: after,
        source: source,
        collection: collection,
      );
      if (wall == null && !source.isFloating && !source.isAllDay) return raw;
      final value = wall?.wallTime ?? after;
      return raw.copyWith(
        value: source.isAllDay
            ? _formatDate(value)
            : _formatDateTime(
                value,
                isUtc:
                    source.tzid == null &&
                    source.value.isUtc &&
                    !source.isFloating,
              ),
        importedDate: after,
      );
    }

    return task.copyWith(
      icsMeta: meta.copyWith(
        rawProperties: [
          for (final raw in meta.rawProperties)
            if (!scheduleChanged ||
                (raw.name != _icsPropertyDuration &&
                    raw.name != _axiScheduleDurationProperty &&
                    raw.name != _axiScheduleEndProperty))
              switch (raw.name) {
                _icsPropertyDtStart => update(
                  raw,
                  original.scheduledTime,
                  task.scheduledTime,
                  previous.scheduledTime,
                ),
                _icsPropertyDtEnd => update(
                  raw,
                  original.endDate,
                  task.endDate,
                  previous.endDate,
                ),
                _icsPropertyDue when task.deadline != previous.deadline =>
                  update(
                    raw,
                    original.deadline,
                    task.deadline,
                    previous.deadline,
                  ),
                _ => raw,
              },
        ],
      ),
    );
  }

  CalendarDateTime? _currentSchedulingDate(
    DateTime? value,
    CalendarRawProperty? raw,
    String? defaultTimeZone,
  ) {
    if (value == null) return null;
    if (raw != null && raw.importedDate == value) {
      return _parseDateTime(raw, useSourceWallTime: true);
    }
    final semantics = raw == null ? null : _parseDateTime(raw);
    if (semantics != null) {
      return semantics.copyWith(
        value: semantics.value.isUtc ? value.toUtc() : value,
      );
    }
    return CalendarDateTime(
      value: value,
      tzid: value.isUtc ? null : defaultTimeZone,
      isFloating:
          !value.isUtc && (defaultTimeZone == null || defaultTimeZone.isEmpty),
    );
  }

  DateTime? resolveRecurrenceStart(
    CalendarTask task,
    CalendarDateTime source,
    CalendarCollection? collection,
  ) {
    final stored = task.scheduledTime;
    if (stored != null &&
        stored.isUtc &&
        _rawProperty(task.icsMeta, _icsPropertyDtStart)?.importedDate ==
            stored) {
      return stored;
    }
    return resolveSchedulingDateTime(source, collection);
  }

  DateTime? resolveRecurrenceEndDate(
    DateTime date,
    CalendarDateTime source,
    CalendarCollection? collection,
  ) => resolveSchedulingDateTime(
    source.copyWith(
      value: DateTime.utc(
        date.year,
        date.month,
        date.day,
        23,
        59,
        59,
        999,
        999,
      ),
    ),
    collection,
  );

  ({CalendarDateTime excluded, CalendarDateTime replacement})?
  schedulingFoldSubstitution(
    CalendarTask task,
    CalendarCollection? collection,
  ) {
    final recurrence = task.recurrence;
    final marker = task.icsMeta?.rawProperties
        .where((property) => property.name == _foldStartProperty)
        .singleOrNull;
    final source = schedulingTaskStart(task, collection);
    if (recurrence == null || marker == null || source?.tzid == null) {
      return null;
    }
    final replacement = _parseDateTime(marker);
    final nominal = resolveSchedulingDateTime(source!, collection);
    if (replacement == null ||
        replacement.tzid != null ||
        replacement.isAllDay ||
        !replacement.value.isUtc ||
        nominal == null ||
        !replacement.value.isAfter(nominal)) {
      return null;
    }
    final excluded = CalendarDateTime(value: nominal.toUtc());
    final wall = schedulingWallTimeForSource(
      instant: replacement.value,
      source: source,
      collection: collection,
    );
    if (wall?.wallTime != source.value.copyWith(isUtc: true) ||
        !recurrence.exDates.contains(excluded) ||
        !recurrence.rDates.contains(replacement)) {
      return null;
    }
    return (excluded: excluded, replacement: replacement);
  }

  CalendarIcsMeta withSchedulingFoldStart(
    CalendarIcsMeta meta,
    DateTime? replacement,
  ) => meta.copyWith(
    rawProperties: [
      for (final property in meta.rawProperties)
        if (property.name != _foldStartProperty) property,
      if (replacement != null)
        CalendarRawProperty(
          name: _foldStartProperty,
          value: _formatDateTime(replacement.toUtc(), isUtc: true),
        ),
    ],
  );

  CalendarTask withNewTaskSchedule(
    CalendarTask task, {
    String? recurrenceTimeZone,
    CalendarCollection? collection,
  }) {
    final start = task.scheduledTime?.toUtc();
    final end = task.effectiveEndDate?.toUtc();
    final normalized = task.copyWith(
      scheduledTime: start,
      endDate: end,
      deadline: task.deadline?.toUtc(),
    );
    if (recurrenceTimeZone == null ||
        start == null ||
        !task.hasRecurrenceData) {
      return normalized;
    }
    final seriesEnd = end ?? start;
    final source = CalendarDateTime(value: start, tzid: recurrenceTimeZone);
    CalendarDateTime wallTime(DateTime instant) => source.copyWith(
      value: schedulingWallTimeForSource(
        instant: instant,
        source: source,
        collection: collection,
      )!.wallTime,
    );
    final meta = withSchedulingDates(
      meta: task.icsMeta ?? const CalendarIcsMeta(),
      start: wallTime(start),
      end: wallTime(seriesEnd),
    );
    return normalized.copyWith(
      endDate: seriesEnd,
      icsMeta: meta.copyWith(
        rawProperties: [
          for (final raw in meta.rawProperties)
            switch (raw.name) {
              _icsPropertyDtStart => raw.copyWith(importedDate: start),
              _icsPropertyDtEnd => raw.copyWith(importedDate: seriesEnd),
              _ => raw,
            },
        ],
      ),
    );
  }

  CalendarIcsMeta withSchedulingDates({
    required CalendarIcsMeta meta,
    required CalendarDateTime start,
    required CalendarDateTime? end,
    Duration? elapsedDuration,
  }) {
    CalendarRawProperty property(String name, CalendarDateTime date) {
      final raw = _rawProperty(meta, name);
      if (raw != null && _parseDateTime(raw) == date) return raw;
      return CalendarRawProperty(
        name: name,
        value: date.isAllDay
            ? _formatDate(date.value)
            : _formatDateTime(
                date.value,
                isUtc:
                    !date.isFloating && date.tzid == null && date.value.isUtc,
              ),
        parameters: [
          ...?raw?.parameters.where(
            (parameter) =>
                parameter.name != 'TZID' && parameter.name != 'VALUE',
          ),
          if (date.isAllDay)
            const CalendarPropertyParameter(name: 'VALUE', values: ['DATE'])
          else if (date.tzid != null && date.tzid!.isNotEmpty)
            CalendarPropertyParameter(name: 'TZID', values: [date.tzid!]),
        ],
      );
    }

    final replacements = <String, CalendarRawProperty>{
      _icsPropertyDtStart: property(_icsPropertyDtStart, start),
      if (end != null) _icsPropertyDtEnd: property(_icsPropertyDtEnd, end),
      if (elapsedDuration != null)
        _icsPropertyDuration: CalendarRawProperty(
          name: _icsPropertyDuration,
          value: _formatDuration(elapsedDuration, elapsed: true),
        ),
    };
    return meta.copyWith(
      rawProperties: [
        for (final raw in meta.rawProperties)
          if ((raw.name != _icsPropertyDtEnd || end != null) &&
              (raw.name != _icsPropertyDuration || end == null))
            replacements.remove(raw.name) ?? raw,
        ...replacements.values,
      ],
    );
  }

  CalendarModel withSchedulingTimeZoneDefinition(CalendarModel model) {
    final collection = model.collection;
    final timeZone = collection?.timeZone?.trim();
    if (collection == null || timeZone == null || timeZone.isEmpty) {
      return model;
    }
    if (collection.timeZones.any((definition) => definition.tzid == timeZone)) {
      return model;
    }
    final firstDate =
        model.tasks.values.firstOrNull?.scheduledTime ??
        model.dayEvents.values.firstOrNull?.normalizedStart;
    final definition = _generatedTimeZoneDefinition(
      timeZone,
      firstYear: firstDate?.year ?? DateTime.now().year,
    );
    if (definition == null) {
      return model;
    }
    final definitions = <CalendarTimeZoneDefinition>[
      for (final existing in collection.timeZones)
        if (existing.tzid != timeZone) existing,
      definition,
    ];
    final updated = model.copyWith(
      collection: collection.copyWith(timeZones: definitions),
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  bool schedulingTimeZoneIsResolvable(CalendarModel? model) {
    if (model == null) {
      return true;
    }
    try {
      toLocalSchedulingModel(model);
      return true;
    } on FormatException {
      return false;
    }
  }

  DateTime? resolveSchedulingDateTime(
    CalendarDateTime value,
    CalendarCollection? collection,
  ) => _resolveSchedulingDateTime(
    value,
    collection,
    initializeTimeZoneDatabase: true,
  );

  ({CalendarDateTime end, DateTime? selectedEndInstant})?
  schedulingTaskEndSelection(
    CalendarTask task,
    CalendarCollection? collection,
  ) {
    final end = schedulingTaskEnd(task, collection);
    final start = schedulingTaskStart(task, collection);
    if (start == null ||
        start.isFloating ||
        _taskDurationProperty(task.icsMeta) == null) {
      return end == null ? null : (end: end, selectedEndInstant: null);
    }
    final resolvedStart =
        schedulingFoldSubstitution(task, collection)?.replacement.value ??
        resolveSchedulingDateTime(start, collection);
    if (resolvedStart == null) return null;
    final instant = resolveSchedulingTaskEnd(
      task: task,
      start: start,
      resolvedStart: resolvedStart,
      collection: collection,
      end: end,
    );
    return instant == null
        ? null
        : schedulingEndForInstant(
            start: start,
            instant: instant,
            collection: collection,
          );
  }

  ({CalendarDateTime end, DateTime? selectedEndInstant})? shiftedSchedulingEnd({
    required CalendarDateTime start,
    required DateTime previousStart,
    required DateTime previousEnd,
    required CalendarCollection? collection,
    DateTime? selectedStartInstant,
  }) {
    if (start.isAllDay) {
      final days = previousEnd.calendarDaysSince(previousStart);
      return (
        end: start.copyWith(value: start.value.addCalendarDays(days)),
        selectedEndInstant: null,
      );
    }
    final instant =
        selectedStartInstant ??
        (start.isFloating
            ? start.value.copyWith(isUtc: true)
            : resolveSchedulingDateTime(start, collection));
    if (instant == null) return null;
    final finish = shiftEndTimeWithStart(
      previousStart: previousStart,
      previousEnd: previousEnd,
      nextStart: instant,
      floating: start.isFloating,
      minimumDuration: Duration.zero,
    )!;
    return schedulingEndForInstant(
      start: start,
      instant: finish,
      collection: collection,
    );
  }

  ({CalendarDateTime end, DateTime? selectedEndInstant})?
  schedulingEndForInstant({
    required CalendarDateTime start,
    required DateTime instant,
    required CalendarCollection? collection,
  }) {
    if (start.isFloating) {
      return (
        end: start.copyWith(value: instant.copyWith(isUtc: true)),
        selectedEndInstant: null,
      );
    }
    final finish = schedulingWallTimeForSource(
      instant: instant,
      source: start,
      collection: collection,
    );
    if (finish == null) return null;
    final end = start.copyWith(value: finish.wallTime);
    final nominal = resolveSchedulingDateTime(end, collection);
    if (nominal == null) return null;
    return (
      end: end,
      selectedEndInstant: nominal.isAtSameMomentAs(instant)
          ? null
          : instant.toUtc(),
    );
  }

  ({DateTime nominalStart, DateTime start, DateTime end})?
  resolveSchedulingRange({
    required CalendarDateTime start,
    required CalendarDateTime end,
    required CalendarCollection? collection,
    DateTime? selectedStartInstant,
    DateTime? selectedEndInstant,
  }) {
    DateTime? resolveBoundary(CalendarDateTime date) {
      final zone = date.tzid;
      return zone == null || date.isFloating || date.isAllDay
          ? resolveSchedulingDateTime(date, collection)
          : resolveSchedulingSlot(date.value, zone, collection);
    }

    final nominalStart = resolveBoundary(start);
    var resolvedEnd = resolveBoundary(end);
    if (nominalStart == null || resolvedEnd == null) return null;
    final resolvedStart = selectedStartInstant?.toUtc() ?? nominalStart;
    if (!resolvedStart.isAtSameMomentAs(nominalStart)) {
      final chosenWall = schedulingWallTimeForSource(
        instant: resolvedStart,
        source: start,
        collection: collection,
      );
      if (chosenWall == null ||
          chosenWall.wallTime != start.value.copyWith(isUtc: true)) {
        return null;
      }
      if (selectedEndInstant == null &&
          !resolvedEnd.isAfter(resolvedStart) &&
          start.tzid != null &&
          end.tzid == start.tzid) {
        final endWall = end.value.copyWith(isUtc: true);
        final candidate = endWall.subtract(chosenWall.offset);
        if (schedulingWallTimeForSource(
              instant: candidate,
              source: end,
              collection: collection,
            )?.wallTime ==
            endWall) {
          resolvedEnd = candidate;
        }
      }
    }
    if (selectedEndInstant != null) {
      final chosenEnd = schedulingWallTimeForSource(
        instant: selectedEndInstant,
        source: end,
        collection: collection,
      );
      if (chosenEnd?.wallTime != end.value.copyWith(isUtc: true)) return null;
      resolvedEnd = selectedEndInstant.toUtc();
    }
    if (start.isAllDay
        ? resolvedEnd.isBefore(resolvedStart)
        : !resolvedEnd.isAfter(resolvedStart)) {
      return null;
    }
    return (nominalStart: nominalStart, start: resolvedStart, end: resolvedEnd);
  }

  CalendarTask? withSchedulingRange(
    CalendarTask task, {
    required CalendarDateTime start,
    required CalendarDateTime end,
    required CalendarCollection? collection,
    DateTime? selectedStartInstant,
    DateTime? selectedEndInstant,
    bool retainScheduleDuration = false,
  }) {
    final range = resolveSchedulingRange(
      start: start,
      end: end,
      collection: collection,
      selectedStartInstant: selectedStartInstant,
      selectedEndInstant: selectedEndInstant,
    );
    if (range == null) return null;
    final duration = range.end.difference(range.start);
    var wireStart = start;
    CalendarDateTime? wireEnd = end;
    Duration? elapsedDuration;
    DateTime? foldStart;
    final draftMeta = task.icsMeta ?? const CalendarIcsMeta();
    if (selectedEndInstant != null) {
      elapsedDuration = duration;
      wireEnd = null;
    } else if (retainScheduleDuration &&
        _rawProperty(draftMeta, _icsPropertyDuration) != null) {
      wireEnd = null;
    }
    var recurrence = task.recurrence;
    if (!range.start.isAtSameMomentAs(range.nominalStart)) {
      final selectedStart = CalendarDateTime(value: range.start);
      if (recurrence == null || recurrence.isNone) {
        wireStart = selectedStart;
        wireEnd = CalendarDateTime(value: range.end.toUtc());
        elapsedDuration = null;
      } else {
        recurrence = recurrence.copyWith(
          exDates: [
            ...recurrence.exDates,
            CalendarDateTime(value: range.nominalStart.toUtc()),
          ],
          rDates: [...recurrence.rDates, selectedStart],
        );
        foldStart = range.start;
        elapsedDuration = duration;
        wireEnd = null;
      }
    }
    return task
        .copyWith(
          scheduledTime: wireStart.value,
          endDate: wireEnd?.value,
          duration: duration,
          recurrence: recurrence,
          icsMeta: withSchedulingDates(
            meta: withSchedulingFoldStart(draftMeta, foldStart),
            start: wireStart,
            end: wireEnd,
            elapsedDuration: elapsedDuration,
          ),
        )
        .withImportedDateReferences(
          readImportedDate: (property) => switch (property.name) {
            _icsPropertyDtStart =>
              wireStart.tzid == 'UTC' ? null : wireStart.value,
            _icsPropertyDtEnd => wireEnd?.tzid == 'UTC' ? null : wireEnd?.value,
            _ => null,
          },
        );
  }

  bool supportsSchedulingTimeZone(String id, CalendarCollection? collection) =>
      _schedulingTimeZoneDefinition(id, collection) != null ||
      DisplayTimeZone.named(id) != null;

  DateTime? resolveSchedulingSlot(
    DateTime wallTime,
    String id,
    CalendarCollection? collection,
  ) {
    final civil = wallTime.copyWith(isUtc: true);
    final source = CalendarDateTime(value: civil, tzid: id);
    final instant = resolveSchedulingDateTime(source, collection);
    if (instant == null) return null;
    final represented = schedulingWallTimeForSource(
      instant: instant,
      source: source,
      collection: collection,
    );
    return represented?.wallTime == civil ? instant : null;
  }

  CalendarTimeZoneDefinition? _schedulingTimeZoneDefinition(
    String id,
    CalendarCollection? collection,
  ) => collection?.timeZones
      .where((definition) => definition.tzid == id)
      .firstOrNull;

  CalendarDateTime? schedulingOccurrenceStart({
    required CalendarDateTime source,
    required DateTime resolvedStart,
    required CalendarRawProperty? startProperty,
    required CalendarCollection? collection,
  }) {
    final basis = startProperty == null
        ? source
        : _parseDateTime(startProperty, useSourceWallTime: true) ?? source;
    final wall = basis.isFloating
        ? resolvedStart.toLocal()
        : schedulingWallTimeForSource(
            instant: resolvedStart,
            source: basis,
            collection: collection,
          )?.wallTime;
    return wall == null ? null : basis.copyWith(value: wall);
  }

  DateTime? _resolveSchedulingDurationEnd(
    String value, {
    required Duration duration,
    required CalendarDateTime start,
    required DateTime resolvedStart,
    required CalendarCollection? collection,
  }) {
    final calendarDays = CalendarRawProperty.parseDuration(
      value.split('T').first,
    )!.inDays;
    final calendarEnd = calendarDays == 0
        ? resolvedStart
        : resolveSchedulingDateTime(
            start.copyWith(value: start.value.addCalendarDays(calendarDays)),
            collection,
          );
    return calendarEnd?.add(duration - Duration(days: calendarDays));
  }

  DateTime? resolveSchedulingTaskEnd({
    required CalendarTask task,
    required CalendarDateTime start,
    required DateTime resolvedStart,
    required CalendarCollection? collection,
    CalendarDateTime? end,
    TaskOccurrenceOverride? occurrenceOverride,
    List<CalendarRawProperty>? occurrenceSpanProperties,
    bool isOccurrence = false,
  }) {
    final overrideProperties =
        occurrenceSpanProperties ?? occurrenceOverride?.rawProperties;
    final overrideEnd = overrideProperties == null
        ? null
        : _firstProperty(overrideProperties, _icsPropertyDtEnd);
    final overrideDuration = overrideProperties == null
        ? null
        : _firstProperty(overrideProperties, _icsPropertyDuration);
    final durationProperty =
        overrideDuration ??
        (overrideEnd == null &&
                occurrenceOverride?.endDate == null &&
                occurrenceOverride?.duration == null
            ? _taskDurationProperty(task.icsMeta)
            : null);
    if (durationProperty != null) {
      final duration = CalendarRawProperty.parseDuration(
        durationProperty.value,
      );
      if (duration != null) {
        return _resolveSchedulingDurationEnd(
          durationProperty.value,
          duration: duration,
          start: start,
          resolvedStart: resolvedStart,
          collection: collection,
        );
      }
    }
    if (overrideEnd != null) {
      final resolvedEnd = resolveSchedulingDateTime(
        _parseDateTime(overrideEnd)!,
        collection,
      );
      if (occurrenceOverride?.endDate != null) return resolvedEnd;
      final originalStart = _firstProperty(
        overrideProperties!,
        _icsPropertyDtStart,
      );
      final resolvedOriginalStart = originalStart == null
          ? null
          : resolveSchedulingDateTime(
              _parseDateTime(originalStart)!,
              collection,
            );
      return resolvedOriginalStart == null || resolvedEnd == null
          ? null
          : resolvedStart.add(resolvedEnd.difference(resolvedOriginalStart));
    }
    if (occurrenceOverride?.endDate case final DateTime overrideEndDate) {
      return resolveSchedulingDateTime(
        start.copyWith(value: overrideEndDate),
        collection,
      );
    }
    if (occurrenceOverride?.duration case final Duration duration) {
      return resolvedStart.add(duration);
    }
    if (isOccurrence) {
      final baseStart = _taskSchedulingStart(task, collection?.timeZone);
      final baseEnd = _taskSchedulingEnd(task, collection?.timeZone);
      if (baseStart != null && baseEnd != null) {
        final resolvedBaseStart = resolveRecurrenceStart(
          task,
          baseStart,
          collection,
        );
        final storedEnd = task.endDate;
        final resolvedBaseEnd =
            storedEnd != null &&
                storedEnd.isUtc &&
                _rawProperty(task.icsMeta, _icsPropertyDtEnd)?.importedDate ==
                    storedEnd
            ? storedEnd
            : resolveSchedulingDateTime(baseEnd, collection);
        return resolvedBaseStart == null || resolvedBaseEnd == null
            ? null
            : resolvedStart.add(resolvedBaseEnd.difference(resolvedBaseStart));
      }
      if (task.duration case final Duration duration) {
        return resolvedStart.add(duration);
      }
    }
    return end == null ? null : resolveSchedulingDateTime(end, collection);
  }

  ({DateTime wallTime, Duration offset})? schedulingWallTimeForSource({
    required DateTime instant,
    required CalendarDateTime source,
    required CalendarCollection? collection,
  }) {
    if (source.isAllDay || source.isFloating) return null;
    final utc = instant.toUtc();
    final timeZone = source.tzid?.trim();
    if (timeZone == null || timeZone.isEmpty) {
      return source.value.isUtc ? (wallTime: utc, offset: Duration.zero) : null;
    }
    final definition = _schedulingTimeZoneDefinition(timeZone, collection);
    if (definition != null) {
      final offset = _timeZoneOffsetForInstant(definition, utc);
      return offset == null
          ? null
          : (wallTime: utc.add(offset), offset: offset);
    }
    final location = timeZoneLocation(timeZone);
    if (location == null) return null;
    final zoned = tz.TZDateTime.from(utc, location);
    final wallTime = DateTime.utc(
      zoned.year,
      zoned.month,
      zoned.day,
      zoned.hour,
      zoned.minute,
      zoned.second,
      zoned.millisecond,
      zoned.microsecond,
    );
    return (wallTime: wallTime, offset: zoned.timeZoneOffset);
  }

  DateTime? _resolveSchedulingDateTime(
    CalendarDateTime value,
    CalendarCollection? collection, {
    required bool initializeTimeZoneDatabase,
  }) {
    final String? timeZone = value.tzid?.trim();
    final definition = timeZone == null
        ? null
        : _schedulingTimeZoneDefinition(timeZone, collection);
    final Duration? definitionOffset = definition == null
        ? null
        : _timeZoneOffsetForWallTime(definition, value.value);
    return value.resolvedInstant(
      definedOffset: definitionOffset,
      initializeTimeZoneDatabase: initializeTimeZoneDatabase,
    );
  }

  String? schedulingRecurrenceIdentity(
    CalendarDateTime? value,
    CalendarCollection? collection,
  ) {
    if (value == null) {
      return null;
    }
    if (value.isAllDay) {
      return 'date:${_formatDate(value.value)}';
    }
    if (value.isFloating) {
      return 'floating:${_formatDateTime(value.value, isUtc: false)}';
    }
    final instant = resolveSchedulingDateTime(value, collection);
    return instant == null
        ? null
        : 'instant:${instant.toUtc().microsecondsSinceEpoch}';
  }

  CalendarModel toLocalSchedulingModel(CalendarModel model) {
    final collection = model.collection;
    final tasks = <String, CalendarTask>{};
    for (final entry in model.tasks.entries) {
      final task = entry.value;
      final startValue = _taskSchedulingStart(task, collection?.timeZone);
      final resolvedStart = startValue == null
          ? task.scheduledTime
          : resolveSchedulingDateTime(startValue, collection)?.toLocal();
      if (startValue != null && resolvedStart == null) {
        throw const FormatException('Unsupported scheduling time zone');
      }
      final endValue = _taskSchedulingEnd(task, collection?.timeZone);
      final resolvedEnd = startValue == null || resolvedStart == null
          ? endValue == null
                ? task.endDate
                : resolveSchedulingDateTime(endValue, collection)?.toLocal()
          : resolveSchedulingTaskEnd(
              task: task,
              start: startValue,
              resolvedStart: resolvedStart,
              collection: collection,
              end: endValue,
            )?.toLocal();
      if (endValue != null && resolvedEnd == null) {
        throw const FormatException('Unsupported scheduling time zone');
      }
      final deadlineProperty = _rawProperty(task.icsMeta, _icsPropertyDue);
      final deadlineValue = deadlineProperty == null
          ? _currentSchedulingDate(task.deadline, null, collection?.timeZone)
          : _parseDateTime(deadlineProperty);
      final resolvedDeadline = deadlineValue == null
          ? null
          : resolveSchedulingDateTime(deadlineValue, collection)?.toLocal();
      if (deadlineValue != null && resolvedDeadline == null) {
        throw const FormatException('Unsupported deadline time zone');
      }
      final overrides = <String, TaskOccurrenceOverride>{};
      for (final overrideEntry in task.resolvedOccurrenceOverrides.entries) {
        final override = overrideEntry.value;
        final recurrenceId =
            override.recurrenceId ??
            _recurrenceIdFromOverrideKey(overrideEntry.key, task);
        final resolvedRecurrence = recurrenceId == null
            ? null
            : resolveSchedulingDateTime(recurrenceId, collection)?.toLocal();
        final resolvedOverrideStart = override.scheduledTime == null
            ? null
            : _resolveWallDateTime(
                override.scheduledTime!,
                recurrenceId?.tzid ?? collection?.timeZone,
                collection,
              )?.toLocal();
        final resolvedOverrideEnd = override.endDate == null
            ? null
            : _resolveWallDateTime(
                override.endDate!,
                recurrenceId?.tzid ?? collection?.timeZone,
                collection,
              )?.toLocal();
        final key =
            resolvedRecurrence?.microsecondsSinceEpoch.toString() ??
            overrideEntry.key;
        overrides[key] = override.copyWith(
          recurrenceId: recurrenceId == null || resolvedRecurrence == null
              ? recurrenceId
              : recurrenceId.copyWith(value: resolvedRecurrence),
          scheduledTime: resolvedOverrideStart,
          endDate: resolvedOverrideEnd,
        );
      }
      tasks[entry.key] = task.copyWith(
        scheduledTime: resolvedStart,
        endDate: resolvedEnd,
        deadline: resolvedDeadline,
        duration: resolvedStart != null && resolvedEnd != null
            ? resolvedEnd.difference(resolvedStart)
            : task.duration,
        recurrence: _localSchedulingRecurrence(task.recurrence, collection),
        occurrenceOverrides: overrides,
      );
    }
    final projected = model.copyWith(tasks: tasks);
    return projected.copyWith(checksum: projected.calculateChecksum());
  }

  bool hasSameSchedulingContent(
    CalendarSchedulingMessage? first,
    CalendarSchedulingMessage? second, {
    bool includeAttendees = true,
  }) {
    if (first?.model == null || second?.model == null) {
      return false;
    }
    return _comparableSchedulingContent(
          first!,
          includeAttendees: includeAttendees,
        ) ==
        _comparableSchedulingContent(
          second!,
          includeAttendees: includeAttendees,
        );
  }

  String _comparableSchedulingContent(
    CalendarSchedulingMessage scheduling, {
    required bool includeAttendees,
  }) {
    final sourceModel = scheduling.model!;
    final CalendarModel localModel = toLocalSchedulingModel(sourceModel);
    final task = localModel.tasks.values.firstOrNull;
    final dayEvent = localModel.dayEvents.values.firstOrNull;
    final collection = localModel.collection;
    final canonicalTask = task?.copyWith(
      recurrence: _canonicalSchedulingRecurrence(task.recurrence),
      occurrenceOverrides: _canonicalSchedulingOverrides(
        this,
        task.occurrenceOverrides,
        collection,
      ),
    );
    final canonicalDayEvent = dayEvent?.copyWith(
      recurrence: _canonicalSchedulingRecurrence(dayEvent.recurrence),
    );
    final canonicalTimeZones = collection?.timeZones.toList(growable: false)
      ?..sort((first, second) => first.tzid.compareTo(second.tzid));
    final canonicalModel = localModel.copyWith(
      tasks: canonicalTask == null
          ? const <String, CalendarTask>{}
          : <String, CalendarTask>{canonicalTask.id: canonicalTask},
      dayEvents: canonicalDayEvent == null
          ? const <String, DayEvent>{}
          : <String, DayEvent>{canonicalDayEvent.id: canonicalDayEvent},
      collection: collection?.copyWith(timeZones: canonicalTimeZones!),
    );
    final attendeeAddresses = includeAttendees
        ? scheduling.attendees
              .map((attendee) => normalizedAddressKeyOrEmpty(attendee.address))
              .toSet()
              .toList(growable: false)
        : <String>['attendee@example.com'];
    attendeeAddresses.sort();
    final encoded = encodeScheduling(
      method: CalendarMethod.request,
      uid: 'material@example.com',
      sequence: 0,
      dtStamp: DateTime.utc(2000),
      organizer: const CalendarOrganizer(address: 'organizer@example.com'),
      attendees: attendeeAddresses
          .map((address) => CalendarAttendee(address: address))
          .toList(growable: false),
      model: canonicalModel,
      recurrenceId: scheduling.recurrenceId,
      recurrenceRange: scheduling.recurrenceRange,
    );
    return encoded;
  }

  CalendarSchedulingMessage decodeScheduling(
    String data, {
    String? incomingReplySender,
  }) {
    final CalendarRawComponent root = _IcsParser().parse(data);
    final CalendarRawComponent? calendar = _findComponent(
      root,
      _icsComponentVcalendar,
    );
    if (calendar == null) {
      throw const FormatException('Missing VCALENDAR component');
    }
    final CalendarMethod? method = CalendarMethod.fromIcsValue(
      _firstPropertyValue(
        calendar.properties,
        _icsPropertyMethod,
      )?.toUpperCase(),
    );
    if (method == null ||
        (!method.isRequest && !method.isReply && !method.isCancel)) {
      throw const FormatException('Unsupported scheduling METHOD');
    }
    final List<CalendarRawComponent> events = calendar.components
        .where((component) => component.name == _icsComponentVevent)
        .toList(growable: false);
    if (events.isEmpty) {
      throw const FormatException('Scheduling message has no VEVENT');
    }
    final List<String?> eventUids = events
        .map(
          (component) => _firstPropertyValue(
            component.properties,
            _icsPropertyUid,
          )?.trim(),
        )
        .toList(growable: false);
    if (eventUids.any((uid) => uid == null || uid.isEmpty) ||
        eventUids.whereType<String>().toSet().length != 1) {
      throw const FormatException(
        'Scheduling VEVENT components must share one UID',
      );
    }
    final CalendarRawComponent primary = _findBaseComponent(events);
    final CalendarIcsMeta meta = _parseMeta(primary);
    final CalendarOrganizer? organizer = meta.organizer;
    final String? organizerAddress = normalizedAddressKey(organizer?.address);
    if (organizer == null ||
        organizerAddress == null ||
        !isValidAddress(organizerAddress) ||
        (organizer.sentBy != null && !isValidAddress(organizer.sentBy))) {
      throw const FormatException('Scheduling message has no ORGANIZER');
    }
    if (meta.dtStamp == null) {
      throw const FormatException('Scheduling message has no DTSTAMP');
    }
    if ((meta.sequence ?? 0) < 0) {
      throw const FormatException('Scheduling SEQUENCE must not be negative');
    }
    if (meta.attendees.isEmpty && !method.isCancel) {
      throw const FormatException('Scheduling message has no ATTENDEE');
    }
    if (method.isRequest &&
        _firstProperty(primary.properties, _icsPropertyDtStart) == null) {
      throw const FormatException('A REQUEST must contain DTSTART');
    }
    final List<String?> attendeeAddressList = meta.attendees
        .map((attendee) => normalizedAddressKey(attendee.address))
        .toList(growable: false);
    if (attendeeAddressList.any(
          (address) => address == null || !isValidAddress(address),
        ) ||
        meta.attendees.any(
          (attendee) =>
              (attendee.sentBy != null && !isValidAddress(attendee.sentBy)) ||
              (attendee.status != null && !attendee.status!.isEventStatus),
        ) ||
        attendeeAddressList.whereType<String>().toSet().length !=
            attendeeAddressList.length) {
      throw const FormatException('Scheduling message has invalid ATTENDEE');
    }
    final Set<String> attendeeAddresses = attendeeAddressList
        .whereType<String>()
        .toSet();
    for (final CalendarRawComponent event in events) {
      final CalendarIcsMeta eventMeta = _parseMeta(event);
      final CalendarOrganizer? eventOrganizer = eventMeta.organizer;
      if (eventOrganizer == null ||
          !sameBareAddress(eventOrganizer.address, organizer.address) ||
          (eventOrganizer.sentBy != null &&
              !isValidAddress(eventOrganizer.sentBy))) {
        throw const FormatException(
          'Scheduling VEVENT components must share one ORGANIZER',
        );
      }
      if (eventMeta.dtStamp == null ||
          (eventMeta.sequence ?? 0) != (meta.sequence ?? 0) ||
          !eventMeta.dtStamp!.isAtSameMomentAs(meta.dtStamp!)) {
        throw const FormatException(
          'Scheduling VEVENT components must share one revision',
        );
      }
      if (eventMeta.status != null && !eventMeta.status!.isEventStatus) {
        throw const FormatException(
          'Scheduling VEVENT component has an invalid STATUS',
        );
      }
      if (method.isCancel && eventMeta.status != meta.status) {
        throw const FormatException(
          'CANCEL VEVENT components must share one cancellation scope',
        );
      }
      if (!method.isCancel && eventMeta.attendees.isEmpty) {
        throw const FormatException(
          'Scheduling VEVENT components have invalid attendees',
        );
      }
      final List<String?> eventAttendeeAddressList = eventMeta.attendees
          .map((attendee) => normalizedAddressKey(attendee.address))
          .toList(growable: false);
      final Set<String> eventAttendeeAddresses = eventAttendeeAddressList
          .whereType<String>()
          .toSet();
      if (eventAttendeeAddressList.any(
            (address) => address == null || !isValidAddress(address),
          ) ||
          eventMeta.attendees.any(
            (attendee) =>
                (attendee.sentBy != null && !isValidAddress(attendee.sentBy)) ||
                (attendee.status != null && !attendee.status!.isEventStatus),
          ) ||
          eventAttendeeAddresses.length != eventAttendeeAddressList.length ||
          (!method.isCancel &&
              (eventAttendeeAddresses.length != attendeeAddresses.length ||
                  !eventAttendeeAddresses.containsAll(attendeeAddresses)))) {
        throw const FormatException(
          'Scheduling VEVENT components must share attendees',
        );
      }
    }
    var attendees = meta.attendees;
    if (method.isReply && attendees.length > 1) {
      final sender = incomingReplySender;
      if (sender == null) {
        throw const FormatException('A REPLY must contain one ATTENDEE');
      }
      if (events.length != 1 ||
          attendees.any((attendee) => attendee.status?.isDelegated == true) ||
          primary.properties
              .where(
                (property) =>
                    property.name == _icsPropertyAttendee ||
                    property.name == _icsPropertyOrganizer,
              )
              .expand((property) => property.parameters)
              .any(
                (parameter) => const {
                  _icsParamSentBy,
                  _icsParamDelegatedFrom,
                  _icsParamDelegatedTo,
                }.contains(parameter.name),
              )) {
        throw const FormatException(
          'A REPLY with multiple attendees must have one event without delegation',
        );
      }
      final reply = attendees
          .where((attendee) => sameBareAddress(attendee.address, sender))
          .singleOrNull;
      if (reply == null) {
        throw const FormatException(
          'A REPLY must identify exactly one attendee for its sender',
        );
      }
      attendees = [reply];
    }
    final CalendarRawProperty? recurrenceProperty = _firstProperty(
      primary.properties,
      _icsPropertyRecurrenceId,
    );
    final CalendarDateTime? recurrenceId = recurrenceProperty == null
        ? null
        : _parseDateTime(recurrenceProperty, useSourceWallTime: true);
    final String? rangeValue = recurrenceProperty?.parameters.firstValue(
      _icsParamRange,
    );
    final CalendarCancellationScope? cancellationScope = method.isCancel
        ? switch (meta.status) {
            CalendarIcsStatus.cancelled =>
              CalendarCancellationScope.entireEvent,
            null => CalendarCancellationScope.attendeeRemoval,
            _ => throw const FormatException('A CANCEL has an invalid STATUS'),
          }
        : null;
    var requestModel = method.isRequest
        ? decode(data, preserveImportedDates: true)
        : null;
    if (requestModel != null &&
        requestModel.tasks.isEmpty &&
        requestModel.dayEvents.isEmpty &&
        recurrenceId != null) {
      final collection = requestModel.collection?.copyWith(
        rawComponents: requestModel.collection!.rawComponents
            .where((component) => component.name != _icsComponentVevent)
            .toList(growable: false),
      );
      if (_isAllDayComponent(primary)) {
        final parsed = _parseDayEventComponent(primary);
        requestModel = requestModel.copyWith(
          dayEvents: <String, DayEvent>{parsed.event.id: parsed.event},
          collection: collection,
        );
      } else {
        final parsed = _parseTaskComponent(primary, isEvent: true);
        requestModel = requestModel.copyWith(
          tasks: <String, CalendarTask>{parsed.task.id: parsed.task},
          collection: collection,
        );
      }
      requestModel = requestModel.copyWith(
        checksum: requestModel.calculateChecksum(),
      );
    }
    return CalendarSchedulingMessage(
      method: method,
      uid: eventUids.first!,
      sequence: meta.sequence ?? 0,
      dtStamp: meta.dtStamp!,
      organizer: organizer,
      attendees: List<CalendarAttendee>.unmodifiable(attendees),
      cancellationScope: cancellationScope,
      model: requestModel,
      recurrenceId: recurrenceId,
      recurrenceRange: rangeValue == null
          ? null
          : RecurrenceRange.fromIcsValue(rangeValue),
      rawIcs: data,
    );
  }

  String encodeScheduling({
    required CalendarMethod method,
    required String uid,
    required int sequence,
    required DateTime dtStamp,
    required CalendarOrganizer organizer,
    required List<CalendarAttendee> attendees,
    CalendarCancellationScope? cancellationScope,
    CalendarModel? model,
    CalendarDateTime? recurrenceId,
    RecurrenceRange? recurrenceRange,
  }) {
    if (!method.isRequest && !method.isReply && !method.isCancel) {
      throw ArgumentError.value(method, 'method', 'Unsupported iTIP method');
    }
    if (method.isCancel != (cancellationScope != null)) {
      throw ArgumentError.value(
        cancellationScope,
        'cancellationScope',
        method.isCancel
            ? 'A CANCEL requires a cancellation scope'
            : 'Only a CANCEL can have a cancellation scope',
      );
    }
    if (uid.trim().isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'UID must not be empty');
    }
    if (sequence < 0) {
      throw ArgumentError.value(
        sequence,
        'sequence',
        'SEQUENCE must not be negative',
      );
    }
    final String? organizerAddress = normalizedAddressKey(organizer.address);
    if (organizerAddress == null || !isValidAddress(organizerAddress)) {
      throw ArgumentError.value(
        organizer.address,
        'organizer',
        'Organizer address must not be empty',
      );
    }
    if (organizer.sentBy != null && !isValidAddress(organizer.sentBy)) {
      throw ArgumentError.value(
        organizer.sentBy,
        'organizer',
        'Organizer SENT-BY must be a valid address',
      );
    }
    if (attendees.isEmpty || (method.isReply && attendees.length != 1)) {
      throw ArgumentError.value(
        attendees,
        'attendees',
        method.isReply
            ? 'A REPLY requires exactly one attendee'
            : 'At least one attendee is required',
      );
    }
    final List<String?> attendeeAddresses = attendees
        .map((attendee) => normalizedAddressKey(attendee.address))
        .toList(growable: false);
    if (attendeeAddresses.any(
          (address) => address == null || !isValidAddress(address),
        ) ||
        attendees.any(
          (attendee) =>
              (attendee.sentBy != null && !isValidAddress(attendee.sentBy)) ||
              (attendee.status != null && !attendee.status!.isEventStatus),
        ) ||
        attendeeAddresses.whereType<String>().toSet().length !=
            attendeeAddresses.length) {
      throw ArgumentError.value(
        attendees,
        'attendees',
        'Attendees must be unique valid addresses',
      );
    }
    CalendarTask? task;
    for (final CalendarTask entry
        in model?.tasks.values ?? const <CalendarTask>[]) {
      task = entry;
      break;
    }
    DayEvent? dayEvent;
    for (final DayEvent entry
        in model?.dayEvents.values ?? const <DayEvent>[]) {
      dayEvent = entry;
      break;
    }
    if ((model?.tasks.length ?? 0) > 1 || (model?.dayEvents.length ?? 0) > 1) {
      throw ArgumentError.value(
        model,
        'model',
        'A scheduling envelope can contain one event series',
      );
    }
    if (method.isRequest && task == null && dayEvent == null) {
      throw ArgumentError.value(
        model,
        'model',
        'A REQUEST requires one VEVENT',
      );
    }
    if (task != null && dayEvent != null) {
      throw ArgumentError.value(
        model,
        'model',
        'A scheduling envelope can contain one event series',
      );
    }
    if (method.isRequest && task?.scheduledTime == null && dayEvent == null) {
      throw ArgumentError.value(
        model,
        'model',
        'A meeting request requires a scheduled start',
      );
    }
    final _IcsWriter writer = _IcsWriter(StringBuffer())
      ..beginComponent(_icsComponentVcalendar)
      ..writeProperty(_icsPropertyProdId, _icsDefaultProdId, escapeText: false)
      ..writeProperty(
        _icsPropertyVersion,
        _icsDefaultVersion,
        escapeText: false,
      )
      ..writeProperty(
        _icsPropertyCalScale,
        _icsValueGregorian,
        escapeText: false,
      )
      ..writeProperty(_icsPropertyMethod, method.icsValue, escapeText: false);
    for (final CalendarTimeZoneDefinition zone
        in model?.collection?.timeZones ??
            const <CalendarTimeZoneDefinition>[]) {
      writer.writeRawComponent(zone.component);
    }
    final String? modelTimeZone = model?.collection?.timeZone?.trim();
    final String? requestedTimeZone =
        modelTimeZone == null || modelTimeZone.isEmpty ? null : modelTimeZone;
    final bool includesTimeZoneDefinition =
        requestedTimeZone != null &&
        (model?.collection?.timeZones ?? const <CalendarTimeZoneDefinition>[])
            .any((definition) => definition.tzid == requestedTimeZone);
    final bool preservesRecurringWallTime =
        task?.hasRecurrenceData == true ||
        (dayEvent?.recurrence ?? RecurrenceRule.none).isNone == false;
    tz.Location? utcLocation;
    if (requestedTimeZone != null &&
        !includesTimeZoneDefinition &&
        !preservesRecurringWallTime) {
      utcLocation = timeZoneLocation(requestedTimeZone);
    }
    _writeSchedulingEvent(
      writer,
      method: method,
      uid: uid.trim(),
      sequence: sequence,
      dtStamp: dtStamp,
      organizer: organizer,
      attendees: attendees,
      cancellationScope: cancellationScope,
      task: task,
      dayEvent: dayEvent,
      recurrenceId: recurrenceId,
      recurrenceRange: recurrenceRange,
      timeZone: includesTimeZoneDefinition || preservesRecurringWallTime
          ? requestedTimeZone
          : null,
      utcLocation: utcLocation,
    );
    writer.endComponent(_icsComponentVcalendar);
    return writer.toString();
  }
}

RecurrenceRule? _canonicalSchedulingRecurrence(RecurrenceRule? recurrence) {
  if (recurrence == null) {
    return null;
  }
  List<int>? sortedIntegers(List<int>? values) {
    if (values == null) {
      return null;
    }
    return values.toList(growable: false)..sort();
  }

  final byDays = recurrence.byDays?.toList(growable: false)
    ?..sort((first, second) {
      final weekdayComparison = first.weekday.isoValue.compareTo(
        second.weekday.isoValue,
      );
      if (weekdayComparison != 0) {
        return weekdayComparison;
      }
      return (first.position ?? 0).compareTo(second.position ?? 0);
    });
  final rDates = recurrence.rDates.toList(growable: false)
    ..sort(_compareSchedulingDateTimes);
  final exDates = recurrence.exDates.toList(growable: false)
    ..sort(_compareSchedulingDateTimes);
  return recurrence.copyWith(
    byWeekdays: sortedIntegers(recurrence.byWeekdays),
    bySeconds: sortedIntegers(recurrence.bySeconds),
    byMinutes: sortedIntegers(recurrence.byMinutes),
    byHours: sortedIntegers(recurrence.byHours),
    byDays: byDays,
    byMonthDays: sortedIntegers(recurrence.byMonthDays),
    byYearDays: sortedIntegers(recurrence.byYearDays),
    byWeekNumbers: sortedIntegers(recurrence.byWeekNumbers),
    byMonths: sortedIntegers(recurrence.byMonths),
    bySetPositions: sortedIntegers(recurrence.bySetPositions),
    rDates: rDates,
    exDates: exDates,
  );
}

Map<String, TaskOccurrenceOverride> _canonicalSchedulingOverrides(
  CalendarIcsCodec codec,
  Map<String, TaskOccurrenceOverride> overrides,
  CalendarCollection? collection,
) {
  final entries = overrides.entries.toList(growable: false)
    ..sort((first, second) {
      final firstIdentity = codec.schedulingRecurrenceIdentity(
        first.value.recurrenceId,
        collection,
      );
      final secondIdentity = codec.schedulingRecurrenceIdentity(
        second.value.recurrenceId,
        collection,
      );
      return (firstIdentity ?? first.key).compareTo(
        secondIdentity ?? second.key,
      );
    });
  return Map<String, TaskOccurrenceOverride>.fromEntries(entries);
}

int _compareSchedulingDateTimes(
  CalendarDateTime first,
  CalendarDateTime second,
) {
  String key(CalendarDateTime value) => <Object?>[
    value.isAllDay,
    value.isFloating,
    value.tzid,
    value.value.isUtc,
    value.value.toIso8601String(),
  ].join('|');

  return key(first).compareTo(key(second));
}

CalendarDateTime? _taskSchedulingStart(
  CalendarTask task, [
  String? defaultTimeZone,
]) {
  final raw = _rawProperty(task.icsMeta, _icsPropertyDtStart);
  if (raw != null) {
    return _parseDateTime(raw, useSourceWallTime: true);
  }
  final start = task.scheduledTime;
  if (start == null) {
    return null;
  }
  return CalendarDateTime(
    value: start,
    tzid: start.isUtc ? null : defaultTimeZone,
    isFloating:
        !start.isUtc &&
        (defaultTimeZone == null || defaultTimeZone.trim().isEmpty),
  );
}

CalendarDateTime? _taskSchedulingEnd(
  CalendarTask task, [
  String? defaultTimeZone,
]) {
  final raw = _rawProperty(task.icsMeta, _icsPropertyDtEnd);
  if (raw != null) {
    return _parseDateTime(raw, useSourceWallTime: true);
  }
  final end = task.endDate;
  if (end == null) {
    return null;
  }
  return CalendarDateTime(
    value: end,
    tzid: end.isUtc ? null : defaultTimeZone,
    isFloating:
        !end.isUtc &&
        (defaultTimeZone == null || defaultTimeZone.trim().isEmpty),
  );
}

DateTime? _resolveWallDateTime(
  DateTime value,
  String? timeZone,
  CalendarCollection? collection,
) {
  if (timeZone == null || timeZone.trim().isEmpty) {
    return value.isUtc ? value : value.toUtc();
  }
  return const CalendarIcsCodec().resolveSchedulingDateTime(
    CalendarDateTime(value: value, tzid: timeZone),
    collection,
  );
}

RecurrenceRule? _localSchedulingRecurrence(
  RecurrenceRule? recurrence,
  CalendarCollection? collection,
) {
  if (recurrence == null) {
    return null;
  }
  DateTime? until = recurrence.until;
  if (until != null && !recurrence.untilIsDate) {
    if (until.isUtc) {
      until = until.toLocal();
    } else {
      until = _resolveWallDateTime(
        until,
        collection?.timeZone,
        collection,
      )?.toLocal();
      if (until == null) {
        throw const FormatException('Unsupported recurrence time zone');
      }
    }
  }
  CalendarDateTime localDateTime(CalendarDateTime value) {
    if (value.isAllDay || value.isFloating) {
      return value;
    }
    final resolved = const CalendarIcsCodec().resolveSchedulingDateTime(
      value,
      collection,
    );
    if (resolved == null) {
      throw const FormatException('Unsupported recurrence time zone');
    }
    return value.copyWith(value: resolved.toLocal());
  }

  return recurrence.copyWith(
    until: until,
    rDates: recurrence.rDates.map(localDateTime).toList(growable: false),
    exDates: recurrence.exDates.map(localDateTime).toList(growable: false),
  );
}

CalendarRawProperty? _taskDurationProperty(CalendarIcsMeta? meta) {
  if (_rawProperty(meta, _icsPropertyDtEnd) != null ||
      _rawProperty(meta, _axiScheduleEndProperty) != null) {
    return null;
  }
  return _rawProperty(meta, _axiScheduleDurationProperty) ??
      _rawProperty(meta, _icsPropertyDuration);
}

Duration? _timeZoneOffsetForWallTime(
  CalendarTimeZoneDefinition definition,
  DateTime wallTime,
) {
  final civil = wallTime.copyWith(isUtc: true);
  final transitions = _timeZoneTransitionsThrough(definition, civil);
  if (transitions == null) return null;
  _TimeZoneTransition? latest;
  for (final transition in transitions) {
    if (transition.start.isAfter(civil)) continue;
    if (latest == null || transition.start.isAfter(latest.start)) {
      latest = transition;
    }
  }
  if (latest == null) return _initialTimeZoneOffset(transitions);
  return latest.skips(civil) ? latest.offsetFrom : latest.offset;
}

Duration? _timeZoneOffsetForInstant(
  CalendarTimeZoneDefinition definition,
  DateTime instant,
) {
  final transitions = _timeZoneTransitionsThrough(definition, instant);
  if (transitions == null) return null;
  _TimeZoneTransition? latest;
  for (final transition in transitions) {
    if (transition.instant.isAfter(instant)) continue;
    if (latest == null || transition.instant.isAfter(latest.instant)) {
      latest = transition;
    } else if (transition.instant == latest.instant &&
        transition.offset != latest.offset) {
      return null;
    }
  }
  return latest?.offset ?? _initialTimeZoneOffset(transitions);
}

Duration? _initialTimeZoneOffset(List<_TimeZoneTransition> transitions) {
  _TimeZoneTransition? earliest;
  for (final transition in transitions) {
    if (earliest == null || transition.instant.isBefore(earliest.instant)) {
      earliest = transition;
    }
  }
  return earliest?.offsetFrom;
}

List<_TimeZoneTransition>? _timeZoneTransitionsThrough(
  CalendarTimeZoneDefinition definition,
  DateTime through,
) {
  final cached = _timeZoneTransitions[definition];
  if (cached != null && cached.year >= through.year) return cached.transitions;
  final transitions = _expandTimeZoneTransitions(definition, through.year);
  _timeZoneTransitions[definition] = (
    year: through.year,
    transitions: transitions,
  );
  return transitions;
}

final _timeZoneTransitions =
    Expando<({int year, List<_TimeZoneTransition>? transitions})>();

List<_TimeZoneTransition>? _expandTimeZoneTransitions(
  CalendarTimeZoneDefinition definition,
  int year,
) {
  final transitions = <_TimeZoneTransition>[];
  for (final observance in definition.component.components.where(
    (component) => component.name == 'STANDARD' || component.name == 'DAYLIGHT',
  )) {
    final Duration? offset = _parseTimeZoneOffset(
      _firstPropertyValue(observance.properties, 'TZOFFSETTO'),
    );
    final Duration? offsetFrom = _parseTimeZoneOffset(
      _firstPropertyValue(observance.properties, 'TZOFFSETFROM'),
    );
    final CalendarRawProperty? startProperty = _firstProperty(
      observance.properties,
      _icsPropertyDtStart,
    );
    final DateTime? start = startProperty == null
        ? null
        : _parseDateTimeValue(startProperty.value, isUtc: true);
    if (offset == null || offsetFrom == null || start == null) {
      return null;
    }
    final List<DateTime> candidates = <DateTime>[start];
    final RecurrenceRule? recurrence = _parseRecurrence([
      for (final property in observance.properties)
        if (property.name == _icsPropertyRdate ||
            property.name == _icsPropertyExdate)
          property.copyWith(
            value: property.value
                .split(_icsValueComma)
                .map(
                  (value) =>
                      value.endsWith(_icsValueZ) ? value : '$value$_icsValueZ',
                )
                .join(_icsValueComma),
          )
        else
          property,
    ]);
    if (recurrence?.rawProperties.isNotEmpty == true) {
      return null;
    }
    final rDateProperties = _propertiesByName(
      observance.properties,
      _icsPropertyRdate,
    );
    final rDateValueCount = rDateProperties.fold<int>(
      0,
      (count, property) => count + property.value.split(_icsValueComma).length,
    );
    if ((recurrence?.rDates.length ?? 0) != rDateValueCount) {
      return null;
    }
    candidates.addAll(
      recurrence?.rDates.map((date) => date.value) ?? const <DateTime>[],
    );
    if (recurrence != null && !recurrence.isNone) {
      final recurrenceTask = CalendarTask.create(
        title: definition.tzid,
        scheduledTime: start,
        recurrence: recurrence.copyWith(
          until: recurrence.until?.add(offsetFrom),
        ),
      );
      candidates.addAll(
        recurrenceTask
            .occurrencesIntersecting(start, DateTime.utc(year + 2))
            .map((occurrence) => occurrence.scheduledTime)
            .whereType<DateTime>(),
      );
    }
    for (final candidate in candidates) {
      transitions.add(
        _TimeZoneTransition(
          start: candidate,
          offset: offset,
          offsetFrom: offsetFrom,
        ),
      );
    }
  }
  return transitions;
}

Duration? _parseTimeZoneOffset(String? value) {
  if (value == null || value.length < 5) {
    return null;
  }
  final sign = value.startsWith('-')
      ? -1
      : value.startsWith('+')
      ? 1
      : null;
  if (sign == null) {
    return null;
  }
  final digits = value.substring(1).replaceAll(':', '');
  if (digits.length != 4 && digits.length != 6) {
    return null;
  }
  final hours = int.tryParse(digits.substring(0, 2));
  final minutes = int.tryParse(digits.substring(2, 4));
  final seconds = digits.length == 6 ? int.tryParse(digits.substring(4, 6)) : 0;
  if (hours == null || minutes == null || seconds == null) {
    return null;
  }
  return Duration(seconds: sign * (hours * 3600 + minutes * 60 + seconds));
}

CalendarTimeZoneDefinition? _generatedTimeZoneDefinition(
  String timeZone, {
  required int firstYear,
}) {
  final location = timeZoneLocation(timeZone);
  if (location == null) return null;
  final windowStart = DateTime.utc((firstYear - 1).clamp(1, 9999));
  final windowEnd = DateTime.utc(9999, 12, 31, 23, 59, 59);
  final transitionComponents = <CalendarRawComponent>[];
  final baselineZone = location.timeZone(windowStart.millisecondsSinceEpoch);
  transitionComponents.add(
    _timeZoneObservance(
      zone: baselineZone,
      previousZone: baselineZone,
      localStart: windowStart,
    ),
  );
  for (var index = 0; index < location.transitionAt.length; index++) {
    final transition = location.transitionAt[index];
    if (transition < windowStart.millisecondsSinceEpoch) {
      continue;
    }
    if (transition > windowEnd.millisecondsSinceEpoch) {
      break;
    }
    final zone = location.zones[location.transitionZone[index]];
    final previousZone = location.timeZone(transition - 1);
    final local = DateTime.fromMillisecondsSinceEpoch(
      transition + previousZone.offset.inMilliseconds,
      isUtc: true,
    );
    transitionComponents.add(
      _timeZoneObservance(
        zone: zone,
        previousZone: previousZone,
        localStart: local,
      ),
    );
  }
  return CalendarTimeZoneDefinition(
    tzid: timeZone,
    component: CalendarRawComponent(
      name: _icsComponentVtimezone,
      properties: <CalendarRawProperty>[
        CalendarRawProperty(name: _icsPropertyTzid, value: timeZone),
      ],
      components: transitionComponents,
    ),
  );
}

CalendarRawComponent _timeZoneObservance({
  required tz.TimeZone zone,
  required tz.TimeZone previousZone,
  required DateTime localStart,
}) {
  return CalendarRawComponent(
    name: zone.isDst ? 'DAYLIGHT' : 'STANDARD',
    properties: <CalendarRawProperty>[
      CalendarRawProperty(
        name: _icsPropertyDtStart,
        value: _formatDateTime(localStart, isUtc: false),
      ),
      CalendarRawProperty(
        name: 'TZOFFSETFROM',
        value: _formatTimeZoneOffset(previousZone.offset.inMilliseconds),
      ),
      CalendarRawProperty(
        name: 'TZOFFSETTO',
        value: _formatTimeZoneOffset(zone.offset.inMilliseconds),
      ),
      CalendarRawProperty(name: 'TZNAME', value: zone.abbreviation),
    ],
  );
}

String _formatTimeZoneOffset(int offsetMilliseconds) {
  final sign = offsetMilliseconds.isNegative ? '-' : '+';
  final totalMinutes = offsetMilliseconds.abs() ~/ 60000;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes.remainder(60);
  return '$sign${_pad(hours, 2)}${_pad(minutes, 2)}';
}

final class _TimeZoneTransition {
  const _TimeZoneTransition({
    required this.start,
    required this.offset,
    required this.offsetFrom,
  });

  final DateTime start;
  final Duration offset;
  final Duration offsetFrom;

  DateTime get instant => start.subtract(offsetFrom);

  bool skips(DateTime wallTime) =>
      offset > offsetFrom &&
      !wallTime.isBefore(start) &&
      wallTime.isBefore(start.add(offset - offsetFrom));
}

void _writeSchedulingEvent(
  _IcsWriter writer, {
  required CalendarMethod method,
  required String uid,
  required int sequence,
  required DateTime dtStamp,
  required CalendarOrganizer organizer,
  required List<CalendarAttendee> attendees,
  required CalendarCancellationScope? cancellationScope,
  required CalendarTask? task,
  required DayEvent? dayEvent,
  required CalendarDateTime? recurrenceId,
  required RecurrenceRange? recurrenceRange,
  required String? timeZone,
  required tz.Location? utcLocation,
}) {
  final CalendarTask? effectiveTask = task == null || recurrenceId == null
      ? task
      : _schedulingTaskForOccurrence(task, recurrenceId);
  writer.beginComponent(_icsComponentVevent);
  writer.writeProperty(_icsPropertyUid, uid, escapeText: false);
  writer.writeProperty(
    _icsPropertyDtStamp,
    _formatDateTime(dtStamp.toUtc(), isUtc: true),
    escapeText: false,
  );
  writer.writeProperty(
    _icsPropertySequence,
    sequence.toString(),
    escapeText: false,
  );
  if (recurrenceId != null) {
    final CalendarDateTime schedulingRecurrenceId =
        _withDefaultSchedulingTimeZone(recurrenceId, timeZone, utcLocation);
    _writeDateTimeProperty(
      writer,
      _icsPropertyRecurrenceId,
      schedulingRecurrenceId.value,
      rawProperty: null,
      isAllDay: schedulingRecurrenceId.isAllDay,
      tzidOverride: schedulingRecurrenceId.tzid,
      isFloatingOverride: schedulingRecurrenceId.isFloating,
      rangeOverride: recurrenceRange,
    );
  }
  if (cancellationScope == CalendarCancellationScope.entireEvent) {
    writer.writeProperty(
      _icsPropertyStatus,
      CalendarIcsStatus.cancelled.icsValue,
      escapeText: false,
    );
  }
  if (effectiveTask != null) {
    _writeSchedulingTaskFields(
      writer,
      effectiveTask,
      includeRecurrence: method.isRequest && recurrenceId == null,
      timeZone: timeZone,
      utcLocation: utcLocation,
    );
  } else if (dayEvent != null) {
    _writeSchedulingDayEventFields(writer, dayEvent);
  }
  _writeParticipants(
    writer,
    CalendarIcsMeta(organizer: organizer, attendees: attendees),
  );
  writer.endComponent(_icsComponentVevent);
  if (method.isRequest && task != null && recurrenceId == null) {
    _writeSchedulingOverrides(
      writer,
      task: task,
      uid: uid,
      sequence: sequence,
      dtStamp: dtStamp,
      organizer: organizer,
      attendees: attendees,
      timeZone: timeZone,
      utcLocation: utcLocation,
    );
  }
}

CalendarTask _schedulingTaskForOccurrence(
  CalendarTask task,
  CalendarDateTime recurrenceId,
) {
  TaskOccurrenceOverride? occurrenceOverride;
  for (final MapEntry<String, TaskOccurrenceOverride> entry
      in task.resolvedOccurrenceOverrides.entries) {
    final CalendarDateTime? candidate =
        entry.value.recurrenceId ??
        _recurrenceIdFromOverrideKey(entry.key, task);
    if (candidate == recurrenceId) {
      occurrenceOverride = entry.value;
      break;
    }
  }
  if (occurrenceOverride == null) {
    return task.copyWith(
      recurrence: null,
      occurrenceOverrides: const <String, TaskOccurrenceOverride>{},
    );
  }
  CalendarIcsMeta? meta = occurrenceOverride.isCancelled == true
      ? (task.icsMeta ?? const CalendarIcsMeta()).copyWith(
          status: CalendarIcsStatus.cancelled,
        )
      : task.icsMeta;
  final conferenceProperties = occurrenceOverride.rawProperties
      .where((property) => property.name.toUpperCase() == 'CONFERENCE')
      .toList();
  if (conferenceProperties.isNotEmpty) {
    meta = (meta ?? const CalendarIcsMeta()).copyWith(
      rawProperties: [
        for (final property in meta?.rawProperties ?? <CalendarRawProperty>[])
          if (property.name.toUpperCase() != 'CONFERENCE') property,
        ...conferenceProperties,
      ],
    );
  }
  return task.copyWith(
    title: occurrenceOverride.title ?? task.title,
    description: occurrenceOverride.description ?? task.description,
    scheduledTime: occurrenceOverride.scheduledTime ?? task.scheduledTime,
    duration: occurrenceOverride.duration ?? task.duration,
    endDate: occurrenceOverride.endDate ?? task.endDate,
    location: occurrenceOverride.location ?? task.location,
    recurrence: null,
    occurrenceOverrides: const <String, TaskOccurrenceOverride>{},
    icsMeta: meta,
  );
}

void _writeSchedulingTaskFields(
  _IcsWriter writer,
  CalendarTask task, {
  required bool includeRecurrence,
  required String? timeZone,
  required tz.Location? utcLocation,
}) {
  writer.writeProperty(_icsPropertySummary, task.title);
  if (task.description?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyDescription, task.description!);
  }
  if (task.location?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyLocation, task.location!);
  }
  final CalendarIcsMeta? meta = task.icsMeta;
  for (final conference
      in meta?.attendeeConferences ?? <CalendarConference>[]) {
    writer.writeRawProperty(conference.property);
  }
  if (meta?.url?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyUrl, meta!.url!, escapeText: false);
  }
  if (meta?.privacyClass != null) {
    writer.writeProperty(
      _icsPropertyClass,
      meta!.privacyClass!.icsValue,
      escapeText: false,
    );
  }
  if (meta?.transparency != null) {
    writer.writeProperty(
      _icsPropertyTransp,
      meta!.transparency!.icsValue,
      escapeText: false,
    );
  }
  if (meta?.status?.isEventStatus == true) {
    writer.writeProperty(
      _icsPropertyStatus,
      meta!.status!.icsValue,
      escapeText: false,
    );
  }
  final DateTime? start = task.scheduledTime;
  if (start != null) {
    final DateTime schedulingStart = _wireSchedulingDateTime(
      start,
      utcLocation,
    );
    _writeDateTimeProperty(
      writer,
      _icsPropertyDtStart,
      schedulingStart,
      rawProperty: _rawProperty(meta, _icsPropertyDtStart),
      isAllDay: false,
      tzidOverride: schedulingStart.isUtc ? null : timeZone,
      isFloatingOverride: schedulingStart.isUtc ? false : null,
    );
    if (task.endDate != null) {
      final DateTime schedulingEnd = _wireSchedulingDateTime(
        task.endDate!,
        utcLocation,
      );
      _writeDateTimeProperty(
        writer,
        _icsPropertyDtEnd,
        schedulingEnd,
        rawProperty: _rawProperty(meta, _icsPropertyDtEnd),
        isAllDay: false,
        tzidOverride: schedulingEnd.isUtc ? null : timeZone,
        isFloatingOverride: schedulingEnd.isUtc ? false : null,
      );
    } else if (task.duration != null) {
      final raw = _rawProperty(meta, _icsPropertyDuration);
      if (raw != null) {
        writer.writeRawProperty(raw);
      } else {
        writer.writeProperty(
          _icsPropertyDuration,
          _formatDuration(task.duration!),
          escapeText: false,
        );
      }
    }
  }
  if (!includeRecurrence) {
    return;
  }
  if (_rawProperty(meta, _foldStartProperty) case final marker?) {
    writer.writeRawProperty(marker);
  }
  final RecurrenceRule recurrence = task.effectiveRecurrence;
  if (!recurrence.isNone) {
    writer.writeProperty(
      _icsPropertyRrule,
      _formatRrule(recurrence),
      escapeText: false,
    );
  }
  _writeDateList(
    writer,
    _icsPropertyRdate,
    _withDefaultSchedulingTimeZones(recurrence.rDates, timeZone, utcLocation),
  );
  _writeDateList(
    writer,
    _icsPropertyExdate,
    _withDefaultSchedulingTimeZones(
      _mergeExDates(recurrence.exDates, task),
      timeZone,
      utcLocation,
    ),
  );
}

void _writeSchedulingDayEventFields(_IcsWriter writer, DayEvent event) {
  writer.writeProperty(_icsPropertySummary, event.title);
  if (event.description?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyDescription, event.description!);
  }
  if (event.location?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyLocation, event.location!);
  }
  final CalendarIcsMeta? meta = event.icsMeta;
  for (final conference
      in meta?.attendeeConferences ?? <CalendarConference>[]) {
    writer.writeRawProperty(conference.property);
  }
  if (meta?.url?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyUrl, meta!.url!, escapeText: false);
  }
  _writeDateTimeProperty(
    writer,
    _icsPropertyDtStart,
    event.normalizedStart,
    rawProperty: _rawProperty(meta, _icsPropertyDtStart),
    isAllDay: true,
  );
  final RecurrenceRule recurrence = event.recurrence ?? RecurrenceRule.none;
  if (!recurrence.isNone) {
    writer.writeProperty(
      _icsPropertyRrule,
      _formatRrule(recurrence),
      escapeText: false,
    );
  }
  _writeDateList(writer, _icsPropertyRdate, recurrence.rDates);
  _writeDateList(writer, _icsPropertyExdate, recurrence.exDates);
  _writeDateTimeProperty(
    writer,
    _icsPropertyDtEnd,
    event.normalizedEnd.addCalendarDays(1),
    rawProperty: _rawProperty(meta, _icsPropertyDtEnd),
    isAllDay: true,
  );
}

void _writeSchedulingOverrides(
  _IcsWriter writer, {
  required CalendarTask task,
  required String uid,
  required int sequence,
  required DateTime dtStamp,
  required CalendarOrganizer organizer,
  required List<CalendarAttendee> attendees,
  required String? timeZone,
  required tz.Location? utcLocation,
}) {
  for (final MapEntry<String, TaskOccurrenceOverride> entry
      in task.resolvedOccurrenceOverrides.entries) {
    final TaskOccurrenceOverride occurrenceOverride = entry.value;
    final CalendarDateTime? recurrenceId =
        occurrenceOverride.recurrenceId ??
        _recurrenceIdFromOverrideKey(entry.key, task);
    if (recurrenceId == null) {
      continue;
    }
    writer.beginComponent(_icsComponentVevent);
    writer.writeProperty(_icsPropertyUid, uid, escapeText: false);
    writer.writeProperty(
      _icsPropertyDtStamp,
      _formatDateTime(dtStamp.toUtc(), isUtc: true),
      escapeText: false,
    );
    writer.writeProperty(
      _icsPropertySequence,
      sequence.toString(),
      escapeText: false,
    );
    final CalendarDateTime schedulingRecurrenceId =
        _withDefaultSchedulingTimeZone(recurrenceId, timeZone, utcLocation);
    _writeDateTimeProperty(
      writer,
      _icsPropertyRecurrenceId,
      schedulingRecurrenceId.value,
      rawProperty: null,
      isAllDay: schedulingRecurrenceId.isAllDay,
      tzidOverride: schedulingRecurrenceId.tzid,
      isFloatingOverride: schedulingRecurrenceId.isFloating,
      rangeOverride: occurrenceOverride.range,
    );
    if (occurrenceOverride.isCancelled == true) {
      writer.writeProperty(
        _icsPropertyStatus,
        CalendarIcsStatus.cancelled.icsValue,
        escapeText: false,
      );
    }
    if (occurrenceOverride.title != null) {
      writer.writeProperty(_icsPropertySummary, occurrenceOverride.title!);
    }
    if (occurrenceOverride.description != null) {
      writer.writeProperty(
        _icsPropertyDescription,
        occurrenceOverride.description!,
      );
    }
    if (occurrenceOverride.location != null) {
      writer.writeProperty(_icsPropertyLocation, occurrenceOverride.location!);
    }
    for (final conference in CalendarIcsMeta(
      rawProperties: occurrenceOverride.rawProperties,
    ).attendeeConferences) {
      writer.writeRawProperty(conference.property);
    }
    if (occurrenceOverride.scheduledTime != null) {
      final DateTime schedulingStart = _wireSchedulingDateTime(
        occurrenceOverride.scheduledTime!,
        utcLocation,
      );
      _writeDateTimeProperty(
        writer,
        _icsPropertyDtStart,
        schedulingStart,
        rawProperty: null,
        isAllDay: false,
        tzidOverride: schedulingStart.isUtc ? null : timeZone,
        isFloatingOverride: schedulingStart.isUtc ? false : null,
      );
    }
    if (occurrenceOverride.endDate != null) {
      final DateTime schedulingEnd = _wireSchedulingDateTime(
        occurrenceOverride.endDate!,
        utcLocation,
      );
      _writeDateTimeProperty(
        writer,
        _icsPropertyDtEnd,
        schedulingEnd,
        rawProperty: null,
        isAllDay: false,
        tzidOverride: schedulingEnd.isUtc ? null : timeZone,
        isFloatingOverride: schedulingEnd.isUtc ? false : null,
      );
    } else if (occurrenceOverride.duration != null) {
      writer.writeProperty(
        _icsPropertyDuration,
        _formatDuration(occurrenceOverride.duration!),
        escapeText: false,
      );
    }
    _writeParticipants(
      writer,
      CalendarIcsMeta(organizer: organizer, attendees: attendees),
    );
    writer.endComponent(_icsComponentVevent);
  }
}

CalendarDateTime _withDefaultSchedulingTimeZone(
  CalendarDateTime value,
  String? timeZone,
  tz.Location? utcLocation,
) {
  if (!value.isAllDay && !value.value.isUtc && utcLocation != null) {
    return value.copyWith(
      value: _wireSchedulingDateTime(value.value, utcLocation),
      tzid: null,
      isFloating: false,
    );
  }
  if (value.isAllDay ||
      value.value.isUtc ||
      value.tzid?.isNotEmpty == true ||
      timeZone == null) {
    return value;
  }
  return value.copyWith(tzid: timeZone, isFloating: false);
}

List<CalendarDateTime> _withDefaultSchedulingTimeZones(
  List<CalendarDateTime> values,
  String? timeZone,
  tz.Location? utcLocation,
) => values
    .map(
      (value) => _withDefaultSchedulingTimeZone(value, timeZone, utcLocation),
    )
    .toList(growable: false);

DateTime _wireSchedulingDateTime(DateTime value, tz.Location? utcLocation) {
  if (value.isUtc || utcLocation == null) {
    return value;
  }
  return tz.TZDateTime(
    utcLocation,
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
    value.second,
    value.millisecond,
    value.microsecond,
  ).toUtc();
}

class _TaskTimeZones {
  const _TaskTimeZones(this.aliases);
  final Map<String, String> aliases;

  String? id(String? zone) => aliases.containsKey(zone) ? aliases[zone]! : zone;
  CalendarDateTime date(CalendarDateTime date) =>
      date.copyWith(tzid: id(date.tzid));
  List<CalendarRawProperty> properties(List<CalendarRawProperty> values) => [
    for (final raw in values)
      if (raw.parameters.firstValue(_icsParamTzid) == null)
        raw
      else
        raw.copyWith(
          parameters: [
            for (final param in raw.parameters)
              if (param.name == _icsParamTzid)
                param.copyWith(
                  values: [for (final value in param.values) id(value)!],
                )
              else
                param,
          ],
        ),
  ];

  CalendarTask task(CalendarTask task) {
    final rule = task.recurrence;
    final meta = task.icsMeta;
    return task.copyWith(
      icsMeta: meta?.copyWith(rawProperties: properties(meta.rawProperties)),
      recurrence: rule?.copyWith(
        rDates: rule.rDates.map(date).toList(),
        exDates: rule.exDates.map(date).toList(),
        rawProperties: properties(rule.rawProperties),
      ),
      occurrenceOverrides: task.occurrenceOverrides.map(
        (key, override) => MapEntry(
          key,
          override.copyWith(
            recurrenceId: override.recurrenceId == null
                ? null
                : date(override.recurrenceId!),
            rawProperties: properties(override.rawProperties),
          ),
        ),
      ),
    );
  }
}

Set<String> _taskZoneIds(Iterable<CalendarTask> tasks) => <String>{
  for (final task in tasks) ...{
    for (final raw
        in task.icsMeta?.rawProperties ?? const <CalendarRawProperty>[])
      ?raw.parameters.firstValue(_icsParamTzid),
    if (task.recurrence case final rule?) ...{
      for (final raw in rule.rawProperties)
        ?raw.parameters.firstValue(_icsParamTzid),
      for (final date in rule.rDates) ?date.tzid,
      for (final date in rule.exDates) ?date.tzid,
    },
    for (final override in task.occurrenceOverrides.values) ...{
      ?override.recurrenceId?.tzid,
      for (final raw in override.rawProperties)
        ?raw.parameters.firstValue(_icsParamTzid),
    },
  },
};
