// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:rrule/rrule.dart' as rrule;
import 'package:timezone/timezone.dart' as tz;

import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';

const _occurrenceSeparator = '::';
const _instantKeyPrefix = 'instant:';

String _ruleOccurrenceKey(DateTime start, CalendarDateTime? source) =>
    source == null
    ? _occurrenceKeyFromDateTime(start)
    : '$_instantKeyPrefix${start.microsecondsSinceEpoch}';

DateTime? importedOccurrenceInstant(String key) {
  if (!key.startsWith(_instantKeyPrefix)) return null;
  final micros = int.tryParse(key.substring(_instantKeyPrefix.length));
  return micros == null
      ? null
      : DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true);
}

const int _baseOccurrenceCount = 1;
const int _daysPerWeek = 7;
const int _monthsPerYear = 12;
const Duration _zeroDuration = Duration.zero;

enum RecurrenceEndUnit { days, weeks, months, years }

extension RecurrenceEndUnitX on RecurrenceEndUnit {
  String get label {
    switch (this) {
      case RecurrenceEndUnit.days:
        return 'days';
      case RecurrenceEndUnit.weeks:
        return 'weeks';
      case RecurrenceEndUnit.months:
        return 'months';
      case RecurrenceEndUnit.years:
        return 'years';
    }
  }
}

extension CalendarTaskInstanceX on CalendarTask {
  CalendarDateTime? _importedRuleStart(CalendarCollection? collection) =>
      const CalendarIcsCodec().schedulingRecurrenceSource(this, collection);

  Iterable<DateTime> _ruleStarts({
    required CalendarDateTime? source,
    required CalendarCollection? collection,
    required DateTime? rangeStart,
    required DateTime rangeEnd,
  }) sync* {
    const codec = CalendarIcsCodec();
    const margin = Duration(days: 1);
    final candidates = _recurrenceCandidates(
      baseStart: source?.value ?? scheduledTime!,
      rule: effectiveRecurrence,
      rangeStart: source != null
          ? rangeStart?.toUtc().subtract(margin)
          : rangeStart,
      rangeEnd: source != null ? rangeEnd.toUtc().add(margin) : rangeEnd,
      preserveCivilDate: _recurrenceEndUsesCalendarDays,
      wallTimeExists: codec.recurrenceWallTimeValidator(this, collection),
    );
    final count = effectiveRecurrence.count;
    var generated = _baseOccurrenceCount;
    final first = source == null
        ? null
        : codec.resolveRecurrenceStart(this, source, collection)!;
    for (final wall in candidates) {
      final instant = source == null
          ? wall
          : codec.resolveSchedulingDateTime(
              source.copyWith(value: wall),
              collection,
            )!;
      if (instant.isAfter(rangeEnd)) break;
      if (first != null && !instant.isAfter(first)) continue;
      if (count != null && generated >= count) break;
      generated++;
      yield instant;
    }
  }

  bool get _recurrenceStartsAllDay {
    CalendarRawProperty? rawStart;
    for (final CalendarRawProperty property
        in icsMeta?.rawProperties ?? const <CalendarRawProperty>[]) {
      if (property.name.toUpperCase() == 'DTSTART') {
        rawStart = property;
        break;
      }
    }
    bool isDateValue = rawStart?.value.length == 8;
    for (final CalendarPropertyParameter parameter
        in rawStart?.parameters ?? const <CalendarPropertyParameter>[]) {
      if (parameter.values.isEmpty) {
        continue;
      }
      if (parameter.name.toUpperCase() == 'VALUE' &&
          parameter.values.first.toUpperCase() == 'DATE') {
        isDateValue = true;
      }
    }
    return isDateValue;
  }

  bool get _recurrenceEndUsesCalendarDays {
    final DateTime? start = scheduledTime;
    final DateTime? end = endDate;
    if (start == null || end == null) {
      return false;
    }
    if (_recurrenceStartsAllDay) {
      return true;
    }
    return duration == null &&
        start.hour == 0 &&
        start.minute == 0 &&
        start.second == 0 &&
        start.millisecond == 0 &&
        start.microsecond == 0 &&
        end.hour == 0 &&
        end.minute == 0 &&
        end.second == 0 &&
        end.millisecond == 0 &&
        end.microsecond == 0;
  }

  bool intersectsInterval(DateTime rangeStart, DateTime rangeEnd) {
    final DateTime? start = scheduledTime;
    if (start == null || rangeEnd.isBefore(rangeStart)) {
      return false;
    }
    final DateTime end = effectiveEndDate ?? start;
    if (rangeEnd.isAtSameMomentAs(rangeStart)) {
      return !start.isAfter(rangeStart) && !end.isBefore(rangeStart);
    }
    if (end.isAtSameMomentAs(start)) {
      return !start.isBefore(rangeStart) && start.isBefore(rangeEnd);
    }
    return end.isAfter(rangeStart) && start.isBefore(rangeEnd);
  }

  bool get isOccurrence => hasRecurrenceData && hasDerivedInstance;

  bool get hasDerivedInstance => occurrenceSeriesId != null;

  bool get isSeries => hasRecurrenceData;

  String get baseId => switch (occurrenceSeriesId) {
    final series? => series,
    null => id,
  };

  String? get occurrenceKey => isOccurrence ? occurrenceKeyFrom(id) : null;

  String? get baseOccurrenceKey => baseOccurrenceKeyIn(null);

  String? baseOccurrenceKeyIn(CalendarCollection? collection) {
    final scheduled = scheduledTime;
    if (scheduled == null) {
      return null;
    }

    final String? existingKey = occurrenceKey;
    if (existingKey != null && existingKey.isNotEmpty) {
      return existingKey;
    }

    final source = _importedRuleStart(collection);
    if (source != null) {
      final instant = const CalendarIcsCodec().resolveRecurrenceStart(
        this,
        source,
        collection,
      )!;
      return _ruleOccurrenceKey(instant, source);
    }
    return scheduled.microsecondsSinceEpoch.toString();
  }

  CalendarTask? baseOccurrenceInstance() =>
      _baseOccurrenceInstance(_overridesForSchedule(null));

  DateTime? _exceptionStart(
    CalendarDateTime date,
    CalendarDateTime? source,
    CalendarCollection? collection,
  ) {
    if (source != null ||
        (date.tzid != null &&
            scheduledTime?.isUtc == true &&
            !hasFloatingSchedule)) {
      return const CalendarIcsCodec().resolveSchedulingDateTime(
        date,
        collection,
      );
    }
    return date.value;
  }

  Set<String> _exceptionKeys(
    CalendarCollection? collection,
    List<CalendarDateTime> dates,
  ) {
    final source = _importedRuleStart(collection);
    return {
      for (final date in dates)
        if (_exceptionStart(date, source, collection) case final DateTime start)
          _ruleOccurrenceKey(start, source),
    };
  }

  _OccurrenceOverrideProjection _overridesForSchedule(
    CalendarCollection? collection,
  ) {
    if (occurrenceOverrides.isEmpty) return _occurrenceOverrideProjection;
    final source = _importedRuleStart(collection);
    if (source == null) return _occurrenceOverrideProjection;
    const codec = CalendarIcsCodec();
    final overrides = <String, TaskOccurrenceOverride>{};
    final legacyKeys = <String, String>{};
    final originalStarts = <String, DateTime>{};
    final oldBasis = _occurrenceOverrideProjection;
    final localStarts = <String, DateTime>{
      if (scheduledTime?.isUtc == false)
        for (final entry in occurrenceOverrides.entries)
          if (entry.value.recurrenceId == null &&
              !entry.key.startsWith(_instantKeyPrefix))
            if ((oldBasis.originalStartsByOverrideKey[entry.key] ??
                    _dateTimeFromOccurrenceKey(entry.key))
                case final DateTime start)
              entry.key: start,
    };
    final oldOccurrenceKeys = _currentOccurrenceKeys(localStarts.values);
    for (final entry in occurrenceOverrides.entries) {
      final key = entry.key;
      final override = entry.value;
      final recurrenceId = override.recurrenceId;
      final localStart = localStarts[key];
      final DateTime? originalStart;
      if (recurrenceId != null) {
        originalStart = codec.resolveSchedulingDateTime(
          recurrenceId,
          collection,
        );
      } else if (localStart != null &&
          oldOccurrenceKeys.contains(_occurrenceKeyFromDateTime(localStart))) {
        originalStart = codec.resolveSchedulingDateTime(
          source.copyWith(value: _civilDateTime(localStart)),
          collection,
        );
      } else {
        originalStart = _dateTimeFromOccurrenceKey(key)?.toUtc();
      }
      if (originalStart == null) {
        overrides[key] = override;
        continue;
      }
      final instantKey = _ruleOccurrenceKey(originalStart, source);
      if (key != instantKey && occurrenceOverrides.containsKey(instantKey)) {
        continue;
      }
      originalStarts[key] = originalStart;
      if (key != instantKey) legacyKeys[instantKey] = key;
      overrides[key] = codec
          .resolveRetainedOccurrenceDates(override, collection)
          .copyWith(recurrenceId: CalendarDateTime(value: originalStart));
    }
    return _OccurrenceOverrideProjection(
      overrides: overrides,
      legacyKeysByCurrentKey: legacyKeys,
      originalStartsByOverrideKey: originalStarts,
    );
  }

  CalendarTask? _baseOccurrenceInstance(
    _OccurrenceOverrideProjection projection, {
    CalendarCollection? collection,
  }) {
    if (!hasRecurrenceData) {
      return scheduledTime == null
          ? null
          : const CalendarIcsCodec().resolveRetainedTaskDates(this, collection);
    }
    final source = _importedRuleStart(collection);
    final scheduled = source == null
        ? scheduledTime
        : const CalendarIcsCodec().resolveRecurrenceStart(
            this,
            source,
            collection,
          );
    if (scheduled == null) return null;

    final key = _ruleOccurrenceKey(scheduled, source);

    final Set<String> exDateKeys = _exceptionKeys(
      collection,
      effectiveRecurrence.exDates,
    );
    final _OverrideResolution resolution = _resolveOccurrenceOverride(
      originalStart: scheduled,
      occurrenceKey: key,
      overrides: projection.overrides,
      exDateKeys: exDateKeys,
      legacyOccurrenceKey: projection.legacyKeysByCurrentKey[key],
    );
    if (resolution.isExcluded) {
      return null;
    }

    return createOccurrenceInstance(
      originalStart: scheduled,
      occurrenceKey: resolution.matchedOccurrenceKey ?? key,
      override: resolution.override,
      spanProperties: resolution.spanProperties,
      startProperty: resolution.startProperty,
      collection: collection,
    );
  }

  CalendarTask? occurrenceForId(
    String occurrenceId, {
    CalendarCollection? collection,
  }) {
    final key = occurrenceKeyFrom(occurrenceId, seriesId: id);
    if (key == null) {
      return null;
    }
    if (!hasRecurrenceData) {
      return null;
    }

    final _OccurrenceOverrideProjection projection = _overridesForSchedule(
      collection,
    );
    final originalStart = _originalStartForKey(
      key,
      projectedOriginalStarts: projection.originalStartsByOverrideKey,
    );
    if (originalStart == null) {
      return null;
    }
    final currentKey = _ruleOccurrenceKey(
      originalStart,
      _importedRuleStart(collection),
    );

    final Set<String> exDateKeys = _exceptionKeys(
      collection,
      effectiveRecurrence.exDates,
    );
    final _OverrideResolution resolution = _resolveOccurrenceOverride(
      originalStart: originalStart,
      occurrenceKey: currentKey,
      overrides: projection.overrides,
      exDateKeys: exDateKeys,
      legacyOccurrenceKey: projection.legacyKeysByCurrentKey[currentKey],
    );
    if (resolution.isExcluded) {
      return null;
    }

    return createOccurrenceInstance(
      originalStart: originalStart,
      occurrenceKey: resolution.matchedOccurrenceKey ?? currentKey,
      override: resolution.override,
      spanProperties: resolution.spanProperties,
      startProperty: resolution.startProperty,
      collection: collection,
    );
  }

  bool includesRecurrenceDate(
    CalendarDateTime date,
    CalendarCollection? collection,
  ) {
    final source = _importedRuleStart(collection);
    final start = _exceptionStart(date, source, collection);
    if (start == null) return false;
    final key = _ruleOccurrenceKey(start, source);
    if (key == baseOccurrenceKeyIn(collection) ||
        _exceptionKeys(collection, effectiveRecurrence.rDates).contains(key) ||
        _exceptionKeys(collection, effectiveRecurrence.exDates).contains(key)) {
      return true;
    }
    final until = _recurrenceUntilLimit(
      effectiveRecurrence,
      source: source,
      collection: collection,
    );
    if (until != null && start.isAfter(until)) return false;
    return _ruleStarts(
      source: source,
      collection: collection,
      rangeStart: start.subtract(const Duration(microseconds: 1)),
      rangeEnd: start.add(const Duration(microseconds: 1)),
    ).any((candidate) => candidate.isAtSameMomentAs(start));
  }

  DateTime? originalStartForOccurrenceKey(String key) =>
      _originalStartForKey(key);

  ({
    TaskOccurrenceOverride value,
    CalendarRawProperty? startProperty,
    List<CalendarRawProperty> spanProperties,
  })?
  resolvedSchedulingOverrideForOccurrenceKey(
    String key, {
    CalendarCollection? collection,
  }) {
    final projection = _overridesForSchedule(collection);
    final originalStart = _originalStartForKey(
      key,
      projectedOriginalStarts: projection.originalStartsByOverrideKey,
    );
    if (originalStart == null) return null;
    final currentKey = _ruleOccurrenceKey(
      originalStart,
      _importedRuleStart(collection),
    );
    final resolution = _resolveOccurrenceOverride(
      originalStart: originalStart,
      occurrenceKey: currentKey,
      overrides: projection.overrides,
      exDateKeys: _exceptionKeys(collection, effectiveRecurrence.exDates),
      legacyOccurrenceKey: projection.legacyKeysByCurrentKey[currentKey],
    );
    final value = resolution.override;
    if (value == null) return null;
    return (
      value: value,
      startProperty: resolution.startProperty,
      spanProperties: resolution.spanProperties,
    );
  }

  Map<String, TaskOccurrenceOverride> get resolvedOccurrenceOverrides {
    final _OccurrenceOverrideProjection projection =
        _occurrenceOverrideProjection;
    if (projection.originalStartsByOverrideKey.isEmpty) {
      return projection.overrides;
    }
    final Map<String, TaskOccurrenceOverride> overrides =
        Map<String, TaskOccurrenceOverride>.from(projection.overrides);
    for (final String key in projection.originalStartsByOverrideKey.keys) {
      if (overrides.containsKey(key)) {
        overrides[key] = occurrenceOverrides[key]!;
      }
    }
    return overrides;
  }

  CalendarTask createOccurrenceInstance({
    required DateTime originalStart,
    required String occurrenceKey,
    TaskOccurrenceOverride? override,
    List<CalendarRawProperty>? spanProperties,
    CalendarRawProperty? startProperty,
    CalendarCollection? collection,
  }) {
    return _copyForOccurrence(
      originalStart: originalStart,
      occurrenceKey: occurrenceKey,
      override: override,
      spanProperties: spanProperties,
      startProperty: startProperty,
      priorityOverride: override?.priority,
      completedOverride: override?.isCompleted,
      titleOverride: override?.title,
      descriptionOverride: override?.description,
      locationOverride: override?.location,
      checklistOverride: override?.checklist,
      collection: collection,
    );
  }

  DateTime _recurrenceGenerationLowerBound(
    DateTime requestedStart, {
    required bool includeOngoing,
    required Map<String, TaskOccurrenceOverride> overrides,
    required CalendarCollection? collection,
  }) {
    var lowerBound = requestedStart;
    for (final entry in overrides.entries) {
      final override = entry.value;
      if (override.range == null || override.isCancelled == true) continue;
      final original = _rangeOriginalStart(key: entry.key, override: override);
      if (original == null) continue;
      final shift =
          override.scheduledTime?.difference(original) ?? Duration.zero;
      var span = includeOngoing
          ? _rangeDurationForOverride(override, original) ?? Duration.zero
          : Duration.zero;
      if (includeOngoing &&
          _calendarDayOverrideDuration(override, override.rawProperties) !=
              null) {
        span += const Duration(days: 2);
      }
      final candidate = requestedStart.subtract(shift).subtract(span);
      if (candidate.isBefore(lowerBound)) lowerBound = candidate;
      final shifted = requestedStart.subtract(shift);
      if (shifted.isBefore(lowerBound)) lowerBound = shifted;
    }
    if (!includeOngoing) return lowerBound;

    final task = const CalendarIcsCodec().resolveRetainedTaskDates(
      this,
      collection,
    );
    final start = task.scheduledTime;
    final end = task.effectiveEndDate;
    if (start == null || end == null) return lowerBound;
    if (_recurrenceEndUsesCalendarDays) {
      final span = end.calendarDaysSince(start);
      return span > 0 ? lowerBound.addCalendarDays(-span) : lowerBound;
    }
    final span = end.difference(start);
    return span > Duration.zero ? lowerBound.subtract(span) : lowerBound;
  }

  List<CalendarTask> _additionalOccurrencesThrough(
    DateTime rangeEnd, {
    DateTime? rangeStart,
    CalendarCollection? collection,
    _OccurrenceOverrideProjection? overrideProjection,
  }) {
    final recurrence = effectiveRecurrence;
    final scheduled = scheduledTime;

    if (scheduled == null || !hasRecurrenceData) {
      return const [];
    }

    final bool hasRule = !recurrence.isNone;
    final _OccurrenceOverrideProjection projection =
        overrideProjection ?? _overridesForSchedule(collection);
    final Map<String, TaskOccurrenceOverride> overrides = projection.overrides;
    final Duration rangeShift = _rangeBackwardShift(overrides);
    final DateTime adjustedRangeEnd = _extendRangeEnd(rangeEnd, rangeShift);
    final source = _importedRuleStart(collection);
    final DateTime? ruleUntil = _recurrenceUntilLimit(
      recurrence,
      source: source,
      collection: collection,
    );
    final DateTime? inclusiveEnd = hasRule
        ? _minDateTime(adjustedRangeEnd, ruleUntil)
        : null;

    if (source == null &&
        hasRule &&
        inclusiveEnd != null &&
        inclusiveEnd.isBefore(scheduled)) {
      return const [];
    }

    final List<CalendarTask> results = <CalendarTask>[];
    final Set<String> exDateKeys = _exceptionKeys(
      collection,
      recurrence.exDates,
    );
    final Set<String> emittedKeys = <String>{};

    if (hasRule) {
      final DateTime rangeLimit = inclusiveEnd ?? rangeEnd;
      final generated = _ruleStarts(
        source: source,
        collection: collection,
        rangeStart: rangeStart,
        rangeEnd: rangeLimit,
      );

      for (final DateTime next in generated) {
        final String occurrenceKey = _ruleOccurrenceKey(next, source);
        if (emittedKeys.contains(occurrenceKey)) {
          continue;
        }
        final _OverrideResolution resolution = _resolveOccurrenceOverride(
          originalStart: next,
          occurrenceKey: occurrenceKey,
          overrides: overrides,
          exDateKeys: exDateKeys,
          legacyOccurrenceKey: projection.legacyKeysByCurrentKey[occurrenceKey],
        );
        final TaskOccurrenceOverride? override = resolution.override;

        if (resolution.isExcluded) {
          if (next.isAfter(rangeEnd)) {
            break;
          }
          continue;
        }

        final DateTime actualStart = override?.scheduledTime ?? next;

        if (actualStart.isAfter(rangeEnd)) {
          if (next.isAfter(rangeEnd)) {
            break;
          }
          continue;
        }

        results.add(
          createOccurrenceInstance(
            originalStart: next,
            occurrenceKey: resolution.matchedOccurrenceKey ?? occurrenceKey,
            override: override,
            spanProperties: resolution.spanProperties,
            startProperty: resolution.startProperty,
            collection: collection,
          ),
        );
        emittedKeys.add(occurrenceKey);
      }
    }

    if (recurrence.rDates.isNotEmpty) {
      for (final CalendarDateTime date in recurrence.rDates) {
        final originalStart = _exceptionStart(date, source, collection);
        if (originalStart == null) continue;
        final occurrenceKey = _ruleOccurrenceKey(originalStart, source);
        if (!emittedKeys.add(occurrenceKey)) {
          continue;
        }
        final _OverrideResolution resolution = _resolveOccurrenceOverride(
          originalStart: originalStart,
          occurrenceKey: occurrenceKey,
          overrides: overrides,
          exDateKeys: exDateKeys,
          legacyOccurrenceKey: projection.legacyKeysByCurrentKey[occurrenceKey],
        );
        final TaskOccurrenceOverride? override = resolution.override;
        if (resolution.isExcluded) {
          continue;
        }
        final DateTime actualStart = override?.scheduledTime ?? originalStart;
        if (actualStart.isAfter(rangeEnd)) {
          continue;
        }
        results.add(
          createOccurrenceInstance(
            originalStart: originalStart,
            occurrenceKey: resolution.matchedOccurrenceKey ?? occurrenceKey,
            override: override,
            spanProperties: resolution.spanProperties,
            startProperty: resolution.startProperty,
            collection: collection,
          ),
        );
      }
    }

    return results;
  }

  List<CalendarTask> occurrencesIntersecting(
    DateTime rangeStart,
    DateTime rangeEnd, {
    CalendarCollection? collection,
  }) {
    final instances = <String, CalendarTask>{};
    final _OccurrenceOverrideProjection projection = _overridesForSchedule(
      collection,
    );

    void addIfVisible(CalendarTask instance) {
      if (instance.intersectsInterval(rangeStart, rangeEnd)) {
        instances[instance.id] = instance;
      }
    }

    final base = _baseOccurrenceInstance(projection, collection: collection);
    if (base != null) {
      addIfVisible(base);
    }
    for (final occurrence in _additionalOccurrencesThrough(
      rangeEnd,
      rangeStart: _recurrenceGenerationLowerBound(
        rangeStart,
        includeOngoing: true,
        overrides: projection.overrides,
        collection: collection,
      ),
      overrideProjection: projection,
      collection: collection,
    )) {
      addIfVisible(occurrence);
    }
    for (final occurrence in _explicitOverrideOccurrences(
      projection,
      collection,
    )) {
      addIfVisible(occurrence);
    }

    final result = instances.values.toList(growable: false);
    result.sort((first, second) {
      final firstStart = first.scheduledTime;
      final secondStart = second.scheduledTime;
      if (firstStart == null) {
        return secondStart == null ? 0 : 1;
      }
      if (secondStart == null) {
        return -1;
      }
      return firstStart.compareTo(secondStart);
    });
    return result;
  }

  Iterable<CalendarTask> _explicitOverrideOccurrences(
    _OccurrenceOverrideProjection projection,
    CalendarCollection? collection,
  ) sync* {
    final source = _importedRuleStart(collection);
    final exDateKeys = _exceptionKeys(collection, effectiveRecurrence.exDates);
    final hasRangeOverrides = projection.overrides.values.any(
      (override) => override.range != null,
    );
    for (final entry in projection.overrides.entries) {
      if (entry.value.isCancelled == true) continue;
      final originalStart = _originalStartForKey(
        entry.key,
        projectedOriginalStarts: projection.originalStartsByOverrideKey,
      );
      if (originalStart == null) continue;
      final key = _ruleOccurrenceKey(originalStart, source);
      if (source != null && exDateKeys.contains(key)) {
        continue;
      }
      final resolution = hasRangeOverrides && entry.value.range == null
          ? _resolveOccurrenceOverride(
              originalStart: originalStart,
              occurrenceKey: key,
              overrides: projection.overrides,
              exDateKeys: exDateKeys,
              legacyOccurrenceKey: projection.legacyKeysByCurrentKey[key],
            )
          : null;
      if (resolution?.isExcluded == true) continue;
      yield createOccurrenceInstance(
        originalStart: originalStart,
        occurrenceKey: entry.key,
        override: resolution?.override ?? entry.value,
        spanProperties: resolution?.spanProperties,
        startProperty: resolution == null
            ? _overrideStartProperty(entry.value)
            : resolution.startProperty,
        collection: collection,
      );
    }
  }

  CalendarTask? nextOccurrenceAtOrAfter(
    DateTime instant, {
    CalendarCollection? collection,
  }) => _nextConcreteOccurrence(
    instant,
    includeOngoing: true,
    collection: collection,
  );

  CalendarTask? nextOccurrenceStartingAtOrAfter(
    DateTime instant, {
    CalendarCollection? collection,
    bool includeCompleted = true,
  }) => _nextConcreteOccurrence(
    instant,
    includeOngoing: false,
    includeCompleted: includeCompleted,
    collection: collection,
  );

  DateTime? _terminalFutureCancellationStart(CalendarCollection? collection) {
    final _OccurrenceOverrideProjection projection = _overridesForSchedule(
      collection,
    );
    DateTime? latestStart;
    TaskOccurrenceOverride? latestOverride;
    for (final MapEntry<String, TaskOccurrenceOverride> entry
        in projection.overrides.entries) {
      if (entry.value.range?.isThisAndFuture != true) {
        continue;
      }
      final DateTime? originalStart = _rangeOriginalStart(
        key: entry.key,
        override: entry.value,
      );
      if (originalStart != null &&
          (latestStart == null || originalStart.isAfter(latestStart))) {
        latestStart = originalStart;
        latestOverride = entry.value;
      }
    }
    return latestOverride?.isCancelled == true ? latestStart : null;
  }

  CalendarTask? _nextConcreteOccurrence(
    DateTime instant, {
    required bool includeOngoing,
    bool includeCompleted = true,
    CalendarCollection? collection,
  }) {
    if (scheduledTime == null) {
      return null;
    }
    CalendarTask? result;

    void consider(CalendarTask occurrence) {
      if (!includeCompleted && occurrence.isCompleted) return;
      final DateTime? start = occurrence.scheduledTime;
      if (start == null) {
        return;
      }
      if (includeOngoing) {
        final DateTime end = occurrence.effectiveEndDate ?? start;
        if (end.isAtSameMomentAs(start)) {
          if (start.isBefore(instant)) {
            return;
          }
        } else if (!end.isAfter(instant)) {
          return;
        }
      } else if (start.isBefore(instant)) {
        return;
      }
      final DateTime? resultStart = result?.scheduledTime;
      if (resultStart != null && !start.isBefore(resultStart)) {
        return;
      }
      result = occurrence;
    }

    if (!hasRecurrenceData) {
      consider(
        const CalendarIcsCodec().resolveRetainedTaskDates(this, collection),
      );
      return result;
    }
    final _OccurrenceOverrideProjection projection = _overridesForSchedule(
      collection,
    );
    final CalendarTask? base = _baseOccurrenceInstance(
      projection,
      collection: collection,
    );
    if (base != null) {
      consider(base);
    }

    final RecurrenceRule recurrence = effectiveRecurrence;
    final Map<String, TaskOccurrenceOverride> overrides = projection.overrides;
    final Set<String> exDateKeys = _exceptionKeys(
      collection,
      recurrence.exDates,
    );
    final Set<String> explicitKeys = <String>{};
    final source = _importedRuleStart(collection);
    for (final CalendarDateTime rDate in recurrence.rDates) {
      final originalStart = _exceptionStart(rDate, source, collection);
      if (originalStart == null) continue;
      final key = _ruleOccurrenceKey(originalStart, source);
      if (!explicitKeys.add(key)) {
        continue;
      }
      final _OverrideResolution resolution = _resolveOccurrenceOverride(
        originalStart: originalStart,
        occurrenceKey: key,
        overrides: overrides,
        exDateKeys: exDateKeys,
        legacyOccurrenceKey: projection.legacyKeysByCurrentKey[key],
      );
      if (!resolution.isExcluded) {
        consider(
          createOccurrenceInstance(
            originalStart: originalStart,
            occurrenceKey: resolution.matchedOccurrenceKey ?? key,
            override: resolution.override,
            spanProperties: resolution.spanProperties,
            startProperty: resolution.startProperty,
            collection: collection,
          ),
        );
      }
    }
    for (final occurrence in _explicitOverrideOccurrences(
      projection,
      collection,
    )) {
      consider(occurrence);
    }

    if (recurrence.isNone) {
      return result;
    }
    final DateTime naturalRangeEnd =
        _recurrenceUntilLimit(
          recurrence,
          source: source,
          collection: collection,
        ) ??
        _maximumIcalendarDate(scheduledTime!);
    final DateTime? cancellationStart = _terminalFutureCancellationStart(
      collection,
    );
    var rangeEnd =
        cancellationStart != null && cancellationStart.isBefore(naturalRangeEnd)
        ? cancellationStart
        : naturalRangeEnd;
    final Duration maximumEarlierShift = _rangeBackwardShift(overrides);
    final knownStart = result?.scheduledTime;
    if (knownStart != null) {
      final latestCandidate = knownStart.add(maximumEarlierShift);
      if (latestCandidate.isBefore(rangeEnd)) rangeEnd = latestCandidate;
    }
    for (final DateTime originalStart in _ruleStarts(
      source: source,
      collection: collection,
      rangeStart: _recurrenceGenerationLowerBound(
        instant,
        includeOngoing: includeOngoing,
        overrides: overrides,
        collection: collection,
      ),
      rangeEnd: rangeEnd,
    )) {
      final String key = _ruleOccurrenceKey(originalStart, source);
      if (explicitKeys.add(key)) {
        final _OverrideResolution resolution = _resolveOccurrenceOverride(
          originalStart: originalStart,
          occurrenceKey: key,
          overrides: overrides,
          exDateKeys: exDateKeys,
          legacyOccurrenceKey: projection.legacyKeysByCurrentKey[key],
        );
        if (!resolution.isExcluded) {
          consider(
            createOccurrenceInstance(
              originalStart: originalStart,
              occurrenceKey: resolution.matchedOccurrenceKey ?? key,
              override: resolution.override,
              spanProperties: resolution.spanProperties,
              startProperty: resolution.startProperty,
              collection: collection,
            ),
          );
        }
      }
      final DateTime? resultStart = result?.scheduledTime;
      if (resultStart != null &&
          originalStart.isAfter(resultStart.add(maximumEarlierShift))) {
        break;
      }
    }
    return result;
  }

  List<ScheduledReminder>? repeatingAlertsAfter(
    DateTime now, {
    required CalendarCollection? collection,
    required Set<ReminderRepeat> supported,
  }) {
    final rule = effectiveRecurrence;
    final frequency = switch (rule.frequency) {
      RecurrenceFrequency.daily => ReminderRepeat.daily,
      RecurrenceFrequency.weekly => ReminderRepeat.weekly,
      _ => null,
    };
    if (frequency == null ||
        !supported.contains(frequency) ||
        meeting != null ||
        !reminderActive ||
        occurrenceOverrides.isNotEmpty ||
        rule !=
            RecurrenceRule(
              frequency: rule.frequency,
              byWeekdays: rule.byWeekdays,
              byDays: rule.byDays,
              weekStart: rule.weekStart,
              untilIsDate: rule.untilIsDate,
            )) {
      return null;
    }
    final preferences = activeReminderPreferences;
    if (!preferences.isEnabled || preferences.deadlineOffsets.isNotEmpty) {
      return null;
    }
    const codec = CalendarIcsCodec();
    final source = codec.schedulingTaskStart(this, collection);
    if (source == null || source.isFloating || source.isAllDay) return null;
    final zone = source.tzid;
    if (zone == null) {
      if (!source.value.isUtc || scheduledTime?.isUtc != true) return null;
    } else if (_importedRuleStart(collection) == null ||
        collection?.timeZones.any((definition) => definition.tzid == zone) ==
            true) {
      return null;
    }
    final location = zone == null ? tz.UTC : timeZoneLocation(zone);
    if (location == null) return null;
    final weekly = frequency == ReminderRepeat.weekly;
    if (rule.byWeekdays case final days? when days.isNotEmpty) {
      if (!weekly || days.length != 1 || days.single != source.value.weekday) {
        return null;
      }
    }
    if (rule.byDays case final days? when days.isNotEmpty) {
      if (!weekly ||
          days.length != 1 ||
          days.single.position != null ||
          days.single.weekday.isoValue != source.value.weekday) {
        return null;
      }
    }
    final period = Duration(days: weekly ? _daysPerWeek : 1);
    if (!_stableReminderClock(
      location,
      source.value,
      period,
      preferences.maxOffset,
      now,
    )) {
      return null;
    }
    final alerts = <ScheduledReminder>[];
    for (final offset in preferences.startOffsets) {
      final next = nextOccurrenceStartingAtOrAfter(
        now.add(offset).add(const Duration(microseconds: 1)),
        collection: collection,
      );
      final start = next?.scheduledTime;
      if (start == null) return null;
      final time = tz.TZDateTime.from(start.subtract(offset), location);
      final previous = tz.TZDateTime(
        location,
        time.year,
        time.month,
        time.day - period.inDays,
        time.hour,
        time.minute,
        time.second,
      );
      if (time.millisecond != 0 ||
          time.microsecond != 0 ||
          !previous.isBefore(now) ||
          !time.isAfter(now)) {
        return null;
      }
      alerts.add(
        ScheduledReminder(
          kind: reminderKind,
          ownerId: id,
          ownerTitle: reminderTitle,
          body: reminderBody,
          time: time,
          anchor: ReminderAnchor.start,
          anchorTime: start,
          offset: offset,
          message: reminderKind.messageFor(ReminderAnchor.start, offset),
          repeat: (frequency: frequency, zone: location.name),
        ),
      );
    }
    return alerts;
  }

  static bool _stableReminderClock(
    tz.Location location,
    DateTime start,
    Duration period,
    Duration lead,
    DateTime now,
  ) {
    final clock = _civilDateTime(start).millisecondsSinceEpoch;
    for (final transition in location.transitionAt) {
      if (transition < now.millisecondsSinceEpoch) continue;
      final before = location.timeZone(transition - 1).offset;
      final after = location.timeZone(transition).offset;
      if (before == after) continue;
      final earliest =
          transition + (before < after ? before : after).inMilliseconds;
      final latest =
          transition + (before > after ? before : after).inMilliseconds;
      final nextStart = earliest + (clock - earliest) % period.inMilliseconds;
      if (nextStart - lead.inMilliseconds < latest) return false;
    }
    return true;
  }

  Iterable<CalendarTask> reminderInstancesAfter(
    DateTime now, {
    CalendarCollection? collection,
  }) sync* {
    if (!hasRecurrenceData || scheduledTime == null) {
      final task = const CalendarIcsCodec().resolveRetainedTaskDates(
        this,
        collection,
      );
      if (task.hasScheduledReminderAfter(now)) {
        yield task;
      }
      return;
    }
    final ReminderPreferences preferences = activeReminderPreferences;
    if (preferences.maxRecurringInstances == 0) {
      return;
    }
    if (!reminderActive) {
      if (isCompleted && occurrenceOverrides.isNotEmpty) {
        for (final occurrence in _explicitOverrideOccurrences(
          _overridesForSchedule(collection),
          collection,
        )) {
          if (occurrence.hasScheduledReminderAfter(now)) yield occurrence;
        }
      }
      return;
    }
    DateTime cursor = now.subtract(
      preferences.lookback(scheduledTime: scheduledTime, deadline: deadline),
    );
    var emitted = 0;
    while (emitted < preferences.maxRecurringInstances) {
      final CalendarTask? occurrence = nextOccurrenceStartingAtOrAfter(
        cursor,
        collection: collection,
      );
      final DateTime? occurrenceStart = occurrence?.scheduledTime;
      if (occurrence == null || occurrenceStart == null) {
        return;
      }
      if (occurrence.hasScheduledReminderAfter(now)) {
        if (occurrence.isOccurrence &&
            occurrence.baseId == id &&
            occurrence.occurrenceKey == baseOccurrenceKeyIn(collection)) {
          yield occurrence.copyWith(id: id, occurrenceSeriesId: null);
        } else {
          yield occurrence;
        }
        emitted += 1;
      }
      cursor = occurrenceStart.add(const Duration(microseconds: 1));
    }
  }

  DateTime? get finiteRecurrenceEnd => finiteRecurrenceEndIn(null);

  DateTime? finiteRecurrenceEndIn(
    CalendarCollection? collection, {
    DateTime? Function(CalendarTask occurrence)? projectEnd,
  }) {
    final DateTime? start = scheduledTime;
    if (start == null) {
      return null;
    }
    final RecurrenceRule recurrence = effectiveRecurrence;
    final DateTime? cancellationStart = _terminalFutureCancellationStart(
      collection,
    );
    if (!recurrence.isNone &&
        recurrence.until == null &&
        recurrence.count == null &&
        cancellationStart == null) {
      return null;
    }
    if (recurrence.frequency == RecurrenceFrequency.none &&
        recurrence.rawProperties.isNotEmpty) {
      return null;
    }

    final source = _importedRuleStart(collection);
    var rangeEnd =
        _recurrenceUntilLimit(
          recurrence,
          source: source,
          collection: collection,
        ) ??
        (source == null
            ? start
            : const CalendarIcsCodec().resolveRecurrenceStart(
                this,
                source,
                collection,
              )!);
    if (!recurrence.isNone && recurrence.count != null) {
      rangeEnd = _maximumIcalendarDate(start);
    }
    for (final CalendarDateTime rDate in recurrence.rDates) {
      final explicitStart = _exceptionStart(rDate, source, collection);
      if (explicitStart != null && explicitStart.isAfter(rangeEnd)) {
        rangeEnd = explicitStart;
      }
    }
    if (cancellationStart != null && cancellationStart.isBefore(rangeEnd)) {
      rangeEnd = cancellationStart;
    }

    final projection = _overridesForSchedule(collection);
    final base = _baseOccurrenceInstance(projection, collection: collection);
    final occurrences = <String, CalendarTask>{
      if (base case final CalendarTask occurrence) occurrence.id: occurrence,
      for (final occurrence in _additionalOccurrencesThrough(
        rangeEnd,
        collection: collection,
        overrideProjection: projection,
      ))
        occurrence.id: occurrence,
      for (final occurrence in _explicitOverrideOccurrences(
        projection,
        collection,
      ))
        occurrence.id: occurrence,
    };
    DateTime? terminalEnd;
    for (final occurrence in occurrences.values) {
      final candidate = projectEnd == null
          ? occurrence.effectiveEndDate ?? occurrence.scheduledTime
          : projectEnd(occurrence);
      if (candidate != null &&
          (terminalEnd == null || candidate.isAfter(terminalEnd))) {
        terminalEnd = candidate;
      }
    }
    return terminalEnd ?? (projectEnd == null ? start : projectEnd(this));
  }

  bool get _hasLegacyElapsedOccurrenceKeys {
    final DateTime? start = scheduledTime;
    if (start == null || start.isUtc) {
      return false;
    }
    return switch (effectiveRecurrence.frequency) {
      RecurrenceFrequency.daily ||
      RecurrenceFrequency.weekdays ||
      RecurrenceFrequency.weekly => true,
      _ => false,
    };
  }

  _OccurrenceOverrideProjection get _occurrenceOverrideProjection {
    if (!_hasLegacyElapsedOccurrenceKeys || occurrenceOverrides.isEmpty) {
      return _OccurrenceOverrideProjection(overrides: occurrenceOverrides);
    }

    final Map<String, DateTime> proposedStartsByLegacyKey =
        <String, DateTime>{};
    final Map<String, DateTime> membershipCandidates = <String, DateTime>{};
    for (final MapEntry<String, TaskOccurrenceOverride> entry
        in occurrenceOverrides.entries) {
      if (entry.value.recurrenceId != null ||
          entry.key.startsWith(_instantKeyPrefix)) {
        continue;
      }
      final DateTime? storedStart = _dateTimeFromOccurrenceKey(entry.key);
      if (storedStart == null) {
        continue;
      }
      final DateTime proposedStart = _civilStartForLegacyElapsedKey(
        storedStart,
      );
      if (storedStart.isAtSameMomentAs(proposedStart)) {
        continue;
      }
      proposedStartsByLegacyKey[entry.key] = proposedStart;
      membershipCandidates[entry.key] = storedStart;
      membershipCandidates[_occurrenceKeyFromDateTime(proposedStart)] =
          proposedStart;
    }
    if (proposedStartsByLegacyKey.isEmpty) {
      return _OccurrenceOverrideProjection(overrides: occurrenceOverrides);
    }

    final Set<String> currentOccurrenceKeys = _currentOccurrenceKeys(
      membershipCandidates.values,
    );
    Map<String, TaskOccurrenceOverride>? projectedOverrides;
    final Map<String, String> legacyKeysByCurrentKey = <String, String>{};
    final Map<String, DateTime> originalStartsByOverrideKey =
        <String, DateTime>{};
    for (final MapEntry<String, DateTime> entry
        in proposedStartsByLegacyKey.entries) {
      final String legacyKey = entry.key;
      final String currentKey = _occurrenceKeyFromDateTime(entry.value);
      if (currentOccurrenceKeys.contains(legacyKey) ||
          !currentOccurrenceKeys.contains(currentKey)) {
        continue;
      }

      originalStartsByOverrideKey[legacyKey] = entry.value;
      projectedOverrides ??= Map<String, TaskOccurrenceOverride>.from(
        occurrenceOverrides,
      );
      if (occurrenceOverrides.containsKey(currentKey)) {
        projectedOverrides.remove(legacyKey);
        continue;
      }
      projectedOverrides[legacyKey] = occurrenceOverrides[legacyKey]!.copyWith(
        recurrenceId: CalendarDateTime(value: entry.value),
      );
      legacyKeysByCurrentKey[currentKey] = legacyKey;
    }
    return _OccurrenceOverrideProjection(
      overrides: projectedOverrides ?? occurrenceOverrides,
      legacyKeysByCurrentKey: legacyKeysByCurrentKey,
      originalStartsByOverrideKey: originalStartsByOverrideKey,
    );
  }

  DateTime _civilStartForLegacyElapsedKey(DateTime storedStart) {
    final DateTime? seriesStart = scheduledTime;
    if (!_hasLegacyElapsedOccurrenceKeys || seriesStart == null) {
      return storedStart;
    }
    final Duration elapsedTime = storedStart.difference(seriesStart);
    if (elapsedTime.inMicroseconds % Duration.microsecondsPerDay != 0) {
      return storedStart;
    }
    return _civilDateTimeInBasis(
          _civilDateTime(seriesStart).add(elapsedTime),
          seriesStart,
          preserveCivilDate: _recurrenceEndUsesCalendarDays,
        ) ??
        storedStart;
  }

  Set<String> _currentOccurrenceKeys(Iterable<DateTime> candidates) {
    final DateTime? seriesStart = scheduledTime;
    if (seriesStart == null) {
      return const <String>{};
    }
    final Map<String, DateTime> candidatesByKey = <String, DateTime>{
      for (final DateTime candidate in candidates)
        _occurrenceKeyFromDateTime(candidate): candidate,
    };
    final Set<String> matches = <String>{};
    final String seriesStartKey = _occurrenceKeyFromDateTime(seriesStart);
    if (candidatesByKey.containsKey(seriesStartKey)) {
      matches.add(seriesStartKey);
    }
    final RecurrenceRule recurrence = effectiveRecurrence;
    for (final CalendarDateTime rDate in recurrence.rDates) {
      final String key = _occurrenceKeyFromDateTime(rDate.value);
      if (candidatesByKey.containsKey(key)) {
        matches.add(key);
      }
    }
    if (recurrence.isNone || matches.length == candidatesByKey.length) {
      return matches;
    }

    DateTime? firstCandidate;
    DateTime? lastCandidate;
    final DateTime? until = _recurrenceUntilLimit(recurrence);
    for (final MapEntry<String, DateTime> entry in candidatesByKey.entries) {
      if (matches.contains(entry.key) ||
          entry.value.isBefore(seriesStart) ||
          (until != null && entry.value.isAfter(until))) {
        continue;
      }
      if (firstCandidate == null || entry.value.isBefore(firstCandidate)) {
        firstCandidate = entry.value;
      }
      if (lastCandidate == null || entry.value.isAfter(lastCandidate)) {
        lastCandidate = entry.value;
      }
    }
    if (firstCandidate == null || lastCandidate == null) {
      return matches;
    }

    var generatedCount = _baseOccurrenceCount;
    for (final DateTime generated in _recurrenceCandidates(
      baseStart: seriesStart,
      rule: recurrence,
      rangeStart: recurrence.count == null
          ? firstCandidate.subtract(const Duration(microseconds: 1))
          : null,
      rangeEnd: lastCandidate,
      preserveCivilDate: _recurrenceEndUsesCalendarDays,
      wallTimeExists: const CalendarIcsCodec().recurrenceWallTimeValidator(
        this,
        null,
      ),
    )) {
      generatedCount += 1;
      if (recurrence.count case final int count when generatedCount > count) {
        break;
      }
      final String key = _occurrenceKeyFromDateTime(generated);
      if (candidatesByKey.containsKey(key)) {
        matches.add(key);
        if (matches.length == candidatesByKey.length) {
          break;
        }
      }
    }
    return matches;
  }

  DateTime? _originalStartForKey(
    String key, {
    Map<String, DateTime>? projectedOriginalStarts,
  }) {
    final DateTime? projectedStart = projectedOriginalStarts?[key];
    if (projectedStart != null) {
      return projectedStart;
    }
    final DateTime? recurrenceId =
        occurrenceOverrides[key]?.recurrenceId?.value;
    if (recurrenceId != null) {
      return recurrenceId;
    }
    if (projectedOriginalStarts == null) {
      final DateTime? legacyStart =
          _occurrenceOverrideProjection.originalStartsByOverrideKey[key];
      if (legacyStart != null) return legacyStart;
    }
    final DateTime? resolved = _dateTimeFromOccurrenceKey(key);
    if (resolved != null) {
      if (scheduledTime?.isUtc == true) {
        return resolved.toUtc();
      }
      return resolved;
    }
    if (baseOccurrenceKey != null && key == baseOccurrenceKey) {
      return scheduledTime;
    }
    return null;
  }

  CalendarTask _copyForOccurrence({
    required DateTime originalStart,
    required String occurrenceKey,
    TaskOccurrenceOverride? override,
    List<CalendarRawProperty>? spanProperties,
    CalendarRawProperty? startProperty,
    TaskPriority? priorityOverride,
    bool? completedOverride,
    String? titleOverride,
    String? descriptionOverride,
    String? locationOverride,
    List<TaskChecklistItem>? checklistOverride,
    CalendarCollection? collection,
  }) {
    final actualStart = override?.scheduledTime ?? originalStart;
    final durationOverride = override?.duration;
    final endDateOverride = override?.endDate;
    final adjustedDuration = durationOverride ?? duration;
    final TaskPriority? resolvedPriority = priorityOverride ?? priority;
    final bool resolvedCompletion = completedOverride ?? isCompleted;
    const codec = CalendarIcsCodec();
    final base = codec.resolveRetainedTaskDates(this, collection);
    final source = _importedRuleStart(collection);
    final DateTime? baseScheduledTime = base.scheduledTime;
    final DateTime? baseEndDate = base.endDate;

    final overrideSpan = spanProperties ?? override?.rawProperties;
    final calendarDuration = override == null || overrideSpan == null
        ? null
        : _calendarDayOverrideDuration(override, overrideSpan);
    final occurrenceStart =
        source == null ||
            (calendarDuration == null &&
                (endDateOverride != null || durationOverride != null))
        ? null
        : codec.schedulingOccurrenceStart(
            source: source,
            resolvedStart: actualStart,
            startProperty: startProperty,
            collection: collection,
          );
    final calendarEnd = occurrenceStart == null || calendarDuration == null
        ? null
        : codec.resolveSchedulingTaskEnd(
            task: this,
            start: occurrenceStart,
            resolvedStart: actualStart,
            collection: collection,
            occurrenceOverride: override,
            occurrenceSpanProperties: [calendarDuration],
            isOccurrence: true,
          );
    DateTime? shiftedEndDate;
    if (calendarEnd != null) {
      shiftedEndDate = calendarEnd;
    } else if (endDateOverride != null) {
      shiftedEndDate = endDateOverride;
    } else if (durationOverride != null) {
      shiftedEndDate = actualStart.add(durationOverride);
    } else if (occurrenceStart != null) {
      shiftedEndDate = codec.resolveSchedulingTaskEnd(
        task: this,
        start: occurrenceStart,
        resolvedStart: actualStart,
        collection: collection,
        isOccurrence: true,
      );
    } else if (baseScheduledTime != null && baseEndDate != null) {
      if (_recurrenceEndUsesCalendarDays) {
        shiftedEndDate = actualStart.addCalendarDays(
          baseEndDate.calendarDaysSince(baseScheduledTime),
        );
      } else {
        shiftedEndDate = actualStart.add(
          baseEndDate.difference(baseScheduledTime),
        );
      }
    } else if (adjustedDuration != null) {
      shiftedEndDate = actualStart.add(adjustedDuration);
    } else if (baseEndDate != null) {
      shiftedEndDate = baseEndDate;
    }

    final DateTime? baseDeadline = base.deadline;
    DateTime? shiftedDeadline = baseDeadline;
    if (baseDeadline != null &&
        baseScheduledTime != null &&
        source != null &&
        hasFloatingDeadline) {
      final wall = codec.schedulingWallTimeForSource(
        instant: actualStart,
        source: source,
        collection: collection,
      );
      if (wall != null) {
        final civil = _civilDateTime(
          baseDeadline,
        ).add(wall.wallTime.difference(source.value));
        shiftedDeadline =
            _civilDateTimeInBasis(
              civil,
              baseDeadline,
              preserveCivilDate: false,
            ) ??
            civil;
      }
    } else if (baseDeadline != null && baseScheduledTime != null) {
      shiftedDeadline = actualStart.add(
        baseDeadline.difference(baseScheduledTime),
      );
    }

    return copyWith(
      id: '$id$_occurrenceSeparator$occurrenceKey',
      occurrenceSeriesId: id,
      scheduledTime: actualStart,
      duration: shiftedEndDate?.difference(actualStart) ?? adjustedDuration,
      deadline: shiftedDeadline,
      priority: resolvedPriority,
      isCompleted: resolvedCompletion,
      endDate: shiftedEndDate,
      title: titleOverride ?? title,
      description: descriptionOverride ?? description,
      location: locationOverride ?? location,
      checklist: checklistOverride ?? checklist,
    );
  }
}

extension DayEventRecurrenceX on DayEvent {
  int get _recurrenceDayCount =>
      normalizedEnd.calendarDaysSince(normalizedStart) + 1;

  CalendarTask get _recurrenceProjection => CalendarTask.create(
    title: title,
    scheduledTime: normalizedStart,
    endDate: normalizedEnd.addCalendarDays(1),
    recurrence: recurrence,
    icsMeta: icsMeta,
  ).copyWith(id: id, createdAt: createdAt, modifiedAt: modifiedAt);

  DayEvent _dayEventFromOccurrence(CalendarTask occurrence) {
    final DateTime occurrenceStart = occurrence.scheduledTime!;
    final DateTime exclusiveEnd =
        occurrence.effectiveEndDate ??
        occurrenceStart.addCalendarDays(_recurrenceDayCount);
    return copyWith(
      id: occurrence.id,
      startDate: occurrenceStart,
      endDate: exclusiveEnd.addCalendarDays(-1),
    );
  }

  DayEvent? nextOccurrenceAtOrAfter(DateTime instant) {
    if (recurrence == null || recurrence!.isNone) {
      return normalizedEnd.addCalendarDays(1).isAfter(instant) ? this : null;
    }
    final CalendarTask? occurrence = _recurrenceProjection
        .nextOccurrenceAtOrAfter(instant);
    if (occurrence?.scheduledTime == null) {
      return null;
    }
    return _dayEventFromOccurrence(occurrence!);
  }

  DayEvent? nextOccurrenceStartingAtOrAfter(DateTime instant) {
    if (recurrence == null || recurrence!.isNone) {
      return normalizedStart.isBefore(instant) ? null : this;
    }
    final CalendarTask? occurrence = _recurrenceProjection
        .nextOccurrenceStartingAtOrAfter(instant);
    if (occurrence?.scheduledTime == null) {
      return null;
    }
    return _dayEventFromOccurrence(occurrence!);
  }

  DayEvent? occurrenceForRecurrenceId(DateTime recurrenceId) {
    final RecurrenceRule? rule = recurrence;
    if (rule == null || rule.isNone) {
      return normalizedStart.isAtSameMomentAs(recurrenceId) ? this : null;
    }
    final CalendarTask? occurrence = _recurrenceProjection.occurrenceForId(
      '$id$_occurrenceSeparator${recurrenceId.microsecondsSinceEpoch}',
    );
    if (occurrence?.scheduledTime == null) {
      return null;
    }
    return _dayEventFromOccurrence(occurrence!);
  }

  List<DayEvent> occurrencesIntersecting(
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final RecurrenceRule? rule = recurrence;
    if (rule == null || rule.isNone) {
      return _dayEventIntervalIntersects(
            normalizedStart,
            normalizedEnd.addCalendarDays(1),
            rangeStart,
            rangeEnd,
          )
          ? <DayEvent>[this]
          : const <DayEvent>[];
    }

    final List<CalendarTask> taskOccurrences = _recurrenceProjection
        .occurrencesIntersecting(rangeStart, rangeEnd);

    final Set<String> emittedIds = <String>{};
    final List<DayEvent> occurrences = <DayEvent>[];
    for (final CalendarTask taskOccurrence in taskOccurrences) {
      final DateTime? occurrenceStart = taskOccurrence.scheduledTime;
      if (occurrenceStart == null || !emittedIds.add(taskOccurrence.id)) {
        continue;
      }
      final DateTime occurrenceEnd =
          taskOccurrence.effectiveEndDate ??
          occurrenceStart.addCalendarDays(_recurrenceDayCount);
      if (!_dayEventIntervalIntersects(
        occurrenceStart,
        occurrenceEnd,
        rangeStart,
        rangeEnd,
      )) {
        continue;
      }
      occurrences.add(_dayEventFromOccurrence(taskOccurrence));
    }
    occurrences.sort(
      (DayEvent first, DayEvent second) =>
          first.normalizedStart.compareTo(second.normalizedStart),
    );
    return occurrences;
  }

  Iterable<DayEvent> reminderInstancesAfter(DateTime now) sync* {
    if (!reminderActive) return;
    if (recurrence == null || recurrence!.isNone) {
      if (hasScheduledReminderAfter(now)) {
        yield this;
      }
      return;
    }
    final ReminderPreferences preferences = activeReminderPreferences;
    if (preferences.maxRecurringInstances == 0) {
      return;
    }
    DateTime cursor = now.subtract(preferences.maxOffset);
    var emitted = 0;
    while (emitted < preferences.maxRecurringInstances) {
      final DayEvent? occurrence = nextOccurrenceStartingAtOrAfter(cursor);
      if (occurrence == null) {
        return;
      }
      if (occurrence.hasScheduledReminderAfter(now)) {
        yield occurrence;
        emitted += 1;
      }
      cursor = occurrence.normalizedStart.add(const Duration(microseconds: 1));
    }
  }

  DateTime? get finiteRecurrenceEnd {
    return _recurrenceProjection.finiteRecurrenceEnd?.addCalendarDays(-1);
  }
}

bool _dayEventIntervalIntersects(
  DateTime start,
  DateTime end,
  DateTime rangeStart,
  DateTime rangeEnd,
) {
  if (rangeEnd.isBefore(rangeStart)) {
    return false;
  }
  if (rangeEnd.isAtSameMomentAs(rangeStart)) {
    return !rangeStart.isBefore(start) && rangeStart.isBefore(end);
  }
  return end.isAfter(rangeStart) && start.isBefore(rangeEnd);
}

DateTime _maximumIcalendarDate(DateTime source) {
  if (source.isUtc) {
    return DateTime.utc(9999, DateTime.december, 31, 23, 59, 59, 999, 999);
  }
  return DateTime(9999, DateTime.december, 31, 23, 59, 59, 999, 999);
}

DateTime _extendRangeEnd(DateTime rangeEnd, Duration shift) {
  if (shift == _zeroDuration) {
    return rangeEnd;
  }
  return rangeEnd.add(shift);
}

Duration _rangeBackwardShift(Map<String, TaskOccurrenceOverride> overrides) {
  var maxShift = _zeroDuration;
  for (final MapEntry<String, TaskOccurrenceOverride> entry
      in overrides.entries) {
    final TaskOccurrenceOverride override = entry.value;
    if (override.range == null || override.isCancelled == true) {
      continue;
    }
    final DateTime? overrideStart = override.scheduledTime;
    final DateTime? originalStart = _rangeOriginalStart(
      key: entry.key,
      override: override,
    );
    if (overrideStart == null || originalStart == null) {
      continue;
    }
    final Duration shift = originalStart.difference(overrideStart);
    if (shift.compareTo(_zeroDuration) <= 0) {
      continue;
    }
    if (shift.compareTo(maxShift) > 0) {
      maxShift = shift;
    }
  }
  return maxShift;
}

Iterable<DateTime> _recurrenceCandidates({
  required DateTime baseStart,
  required RecurrenceRule rule,
  DateTime? rangeStart,
  required DateTime rangeEnd,
  required bool preserveCivilDate,
  bool Function(DateTime)? wallTimeExists,
}) sync* {
  if (rule.frequency == RecurrenceFrequency.none) {
    return;
  }
  final DateTime? normalizedRangeStart = rangeStart == null
      ? null
      : _inTimeBasisOf(rangeStart, baseStart);
  final DateTime normalizedRangeEnd = _inTimeBasisOf(rangeEnd, baseStart);
  final DateTime civilStart = _civilDateTime(baseStart);
  if (civilStart.year < 1 || civilStart.year > 9999) {
    return;
  }
  final DateTime requestedCivilRangeEnd = _civilDateTime(normalizedRangeEnd);
  final DateTime maximumCivilDate = DateTime.utc(
    9999,
    DateTime.december,
    31,
    23,
    59,
    59,
    999,
    999,
  );
  final DateTime civilRangeEnd =
      requestedCivilRangeEnd.isAfter(maximumCivilDate)
      ? maximumCivilDate
      : requestedCivilRangeEnd;
  final DateTime? requestedCivilRangeStart = normalizedRangeStart == null
      ? null
      : _civilDateTime(normalizedRangeStart);
  final DateTime? civilRangeStart =
      rule.count == null &&
          requestedCivilRangeStart != null &&
          requestedCivilRangeStart.isAfter(civilStart) &&
          (rule.frequency != RecurrenceFrequency.weekdays || rule.interval <= 1)
      ? requestedCivilRangeStart
      : null;
  if (civilRangeEnd.isBefore(civilStart)) {
    return;
  }
  if (civilRangeStart != null && civilRangeStart.isAfter(civilRangeEnd)) {
    return;
  }
  if (rule.frequency == RecurrenceFrequency.weekdays &&
      rule.interval > civilRangeEnd.difference(civilStart).inDays + 1) {
    return;
  }
  try {
    final rrule.RecurrenceRule engineRule = _engineRecurrenceRule(rule);
    var validWeekdayIndex = 0;
    var currentWeekdayDate = DateTime.utc(
      civilStart.year,
      civilStart.month,
      civilStart.day,
    );
    final int weekdayInterval = rule.interval < 1 ? 1 : rule.interval;
    for (final DateTime civilCandidate in engineRule.getInstances(
      start: civilStart,
      after: civilRangeStart ?? civilStart,
      includeAfter: civilRangeStart != null,
      before: civilRangeEnd,
      includeBefore: true,
    )) {
      if (rule.frequency == RecurrenceFrequency.weekdays) {
        final DateTime candidateDate = DateTime.utc(
          civilCandidate.year,
          civilCandidate.month,
          civilCandidate.day,
        );
        if (candidateDate != currentWeekdayDate) {
          currentWeekdayDate = candidateDate;
          validWeekdayIndex += 1;
        }
        if (validWeekdayIndex % weekdayInterval != 0) {
          continue;
        }
      }
      if (wallTimeExists != null && !wallTimeExists(civilCandidate)) {
        continue;
      }
      final DateTime? candidate = _civilDateTimeInBasis(
        civilCandidate,
        baseStart,
        preserveCivilDate: preserveCivilDate,
      );
      if (candidate != null) {
        yield candidate;
      }
    }
  } on ArgumentError {
    return;
  }
}

rrule.RecurrenceRule _engineRecurrenceRule(RecurrenceRule rule) {
  List<int> validValues(
    List<int>? values, {
    int minimum = 1,
    required int maximum,
    bool allowNegative = false,
  }) {
    if (values == null) {
      return const <int>[];
    }
    final List<int> valid = values
        .where(
          (int value) =>
              value >= minimum && value <= maximum ||
              allowNegative && value <= -1 && value >= -maximum,
        )
        .toSet()
        .toList(growable: false);
    if (values.isNotEmpty && valid.isEmpty) {
      throw ArgumentError.value(values);
    }
    return valid;
  }

  final rrule.Frequency frequency = switch (rule.frequency) {
    RecurrenceFrequency.none ||
    RecurrenceFrequency.daily ||
    RecurrenceFrequency.weekdays => rrule.Frequency.daily,
    RecurrenceFrequency.weekly => rrule.Frequency.weekly,
    RecurrenceFrequency.monthly => rrule.Frequency.monthly,
    RecurrenceFrequency.yearly => rrule.Frequency.yearly,
  };
  final List<int> weekNumbers = validValues(
    rule.byWeekNumbers,
    maximum: 53,
    allowNegative: true,
  );
  if (frequency != rrule.Frequency.yearly && weekNumbers.isNotEmpty) {
    throw ArgumentError.value(rule.byWeekNumbers, 'byWeekNumbers');
  }
  final List<rrule.ByWeekDayEntry> weekdays = <rrule.ByWeekDayEntry>[];
  final Set<(int, int?)> seenWeekdays = <(int, int?)>{};

  void addWeekday(int weekday, int? position) {
    if (weekday < DateTime.monday || weekday > DateTime.sunday) {
      return;
    }
    final bool supportsPosition =
        frequency == rrule.Frequency.monthly ||
        frequency == rrule.Frequency.yearly && weekNumbers.isEmpty;
    if (position != null &&
        (!supportsPosition || position == 0 || position.abs() > 53)) {
      throw ArgumentError.value(position, 'weekday position');
    }
    final int? normalizedPosition = position;
    if (seenWeekdays.add((weekday, normalizedPosition))) {
      weekdays.add(rrule.ByWeekDayEntry(weekday, normalizedPosition));
    }
  }

  final List<RecurrenceWeekday> recurrenceWeekdays =
      rule.byDays ?? const <RecurrenceWeekday>[];
  for (final RecurrenceWeekday weekday in recurrenceWeekdays) {
    addWeekday(weekday.weekday.isoValue, weekday.position);
  }
  if (recurrenceWeekdays.isEmpty) {
    for (final int weekday in rule.byWeekdays ?? const <int>[]) {
      addWeekday(weekday, null);
    }
  }
  if (rule.frequency == RecurrenceFrequency.weekdays && weekdays.isEmpty) {
    for (final int weekday in <int>[
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
    ]) {
      addWeekday(weekday, null);
    }
  }

  final List<int> seconds = validValues(
    rule.bySeconds,
    minimum: 0,
    maximum: 59,
  );
  final List<int> minutes = validValues(
    rule.byMinutes,
    minimum: 0,
    maximum: 59,
  );
  final List<int> hours = validValues(rule.byHours, minimum: 0, maximum: 23);
  final List<int> monthDays = validValues(
    rule.byMonthDays,
    maximum: 31,
    allowNegative: true,
  );
  final List<int> yearDays = validValues(
    rule.byYearDays,
    maximum: 366,
    allowNegative: true,
  );
  if (frequency != rrule.Frequency.yearly && yearDays.isNotEmpty) {
    throw ArgumentError.value(rule.byYearDays, 'byYearDays');
  }
  if (frequency == rrule.Frequency.weekly && monthDays.isNotEmpty) {
    throw ArgumentError.value(rule.byMonthDays, 'byMonthDays');
  }
  final List<int> months = validValues(rule.byMonths, maximum: 12);
  final bool hasPositionSource =
      seconds.isNotEmpty ||
      minutes.isNotEmpty ||
      hours.isNotEmpty ||
      weekdays.isNotEmpty ||
      monthDays.isNotEmpty ||
      yearDays.isNotEmpty ||
      weekNumbers.isNotEmpty ||
      months.isNotEmpty;
  final List<int> setPositions = validValues(
    rule.bySetPositions,
    maximum: 366,
    allowNegative: true,
  );
  if (setPositions.isNotEmpty && !hasPositionSource) {
    throw ArgumentError.value(rule.bySetPositions, 'bySetPositions');
  }
  final int requestedInterval = rule.interval < 1 ? 1 : rule.interval;

  return rrule.RecurrenceRule(
    frequency: frequency,
    interval: rule.frequency == RecurrenceFrequency.weekdays
        ? 1
        : requestedInterval,
    bySeconds: seconds,
    byMinutes: minutes,
    byHours: hours,
    byWeekDays: weekdays,
    byMonthDays: monthDays,
    byYearDays: yearDays,
    byWeeks: weekNumbers,
    byMonths: months,
    bySetPositions: setPositions,
    weekStart: rule.weekStart?.isoValue,
  );
}

DateTime _civilDateTime(DateTime value) => DateTime.utc(
  value.year,
  value.month,
  value.day,
  value.hour,
  value.minute,
  value.second,
  value.millisecond,
  value.microsecond,
);

DateTime? _civilDateTimeInBasis(
  DateTime civilCandidate,
  DateTime basis, {
  required bool preserveCivilDate,
}) {
  if (basis.isUtc) {
    return civilCandidate;
  }
  final DateTime candidate = DateTime(
    civilCandidate.year,
    civilCandidate.month,
    civilCandidate.day,
    civilCandidate.hour,
    civilCandidate.minute,
    civilCandidate.second,
    civilCandidate.millisecond,
    civilCandidate.microsecond,
  );
  if (candidate.year != civilCandidate.year ||
      candidate.month != civilCandidate.month ||
      candidate.day != civilCandidate.day ||
      (!preserveCivilDate &&
          (candidate.hour != civilCandidate.hour ||
              candidate.minute != civilCandidate.minute ||
              candidate.second != civilCandidate.second ||
              candidate.millisecond != civilCandidate.millisecond ||
              candidate.microsecond != civilCandidate.microsecond))) {
    return null;
  }
  return candidate;
}

DateTime? calculateRecurrenceEndDate({
  required DateTime start,
  required RecurrenceFrequency frequency,
  required int interval,
  List<int>? byWeekdays,
  required RecurrenceEndUnit unit,
  required int amount,
}) {
  if (amount <= 0) {
    return null;
  }

  final normalizedStart = start;
  final DateTime? limit = _inclusiveLimitForUnit(normalizedStart, unit, amount);
  if (limit == null) {
    return null;
  }
  final rule = RecurrenceRule(
    frequency: frequency,
    interval: interval,
    byWeekdays: byWeekdays,
  );

  var last = normalizedStart;
  for (final DateTime next in _recurrenceCandidates(
    baseStart: normalizedStart,
    rule: rule,
    rangeEnd: limit,
    preserveCivilDate: false,
  )) {
    last = next;
  }

  return DateTime(last.year, last.month, last.day);
}

({int amount, RecurrenceEndUnit unit})? deriveEndAfterFromCount({
  required int? count,
  required RecurrenceFrequency frequency,
  required int interval,
}) {
  if (count == null || count <= 0) {
    return null;
  }

  final effective = (count - 1) * interval + 1;
  switch (frequency) {
    case RecurrenceFrequency.daily:
    case RecurrenceFrequency.weekdays:
      return (amount: effective, unit: RecurrenceEndUnit.days);
    case RecurrenceFrequency.weekly:
      return (amount: effective, unit: RecurrenceEndUnit.weeks);
    case RecurrenceFrequency.monthly:
      if (effective % 12 == 0) {
        return (amount: effective ~/ 12, unit: RecurrenceEndUnit.years);
      }
      return (amount: effective, unit: RecurrenceEndUnit.months);
    case RecurrenceFrequency.yearly:
      return (amount: effective, unit: RecurrenceEndUnit.years);
    case RecurrenceFrequency.none:
      return null;
  }
}

DateTime? _inclusiveLimitForUnit(
  DateTime start,
  RecurrenceEndUnit unit,
  int amount,
) {
  switch (unit) {
    case RecurrenceEndUnit.days:
      return _tryAddDays(start, amount - 1);
    case RecurrenceEndUnit.weeks:
      return _tryAddWeeks(start, amount - 1, trailingDays: _daysPerWeek - 1);
    case RecurrenceEndUnit.months:
      return _tryAddMonths(start, amount - 1, start.day);
    case RecurrenceEndUnit.years:
      return _tryAddYears(
        start,
        amount - 1,
        start.day,
        trailingMonths: _monthsPerYear - 1,
      );
  }
}

DateTime? _tryAddDays(DateTime start, int days, {DateTime? upperBound}) {
  if (days < 0) {
    return null;
  }
  if (days > (9999 - start.year + 1) * 366) {
    return null;
  }
  try {
    final DateTime result = start.addCalendarDays(days);
    if (result.year > 9999) {
      return null;
    }
    if (upperBound != null && result.isAfter(upperBound)) {
      return null;
    }
    return result;
  } on ArgumentError {
    return null;
  }
}

DateTime? _tryAddWeeks(
  DateTime start,
  int weeks, {
  int trailingDays = 0,
  DateTime? upperBound,
}) {
  if (weeks < 0) {
    return null;
  }
  if (weeks > (9999 - start.year + 1) * 54) {
    return null;
  }
  final int days = weeks * _daysPerWeek + trailingDays;
  if (days < 0) {
    return null;
  }
  return _tryAddDays(start, days, upperBound: upperBound);
}

DateTime? _tryAddMonths(
  DateTime start,
  int months,
  int desiredDay, {
  DateTime? upperBound,
}) {
  if (months < 0) {
    return null;
  }
  if (months > (9999 - start.year + 1) * _monthsPerYear) {
    return null;
  }
  final DateTime? normalizedUpperBound = upperBound == null
      ? null
      : _inTimeBasisOf(upperBound, start);
  try {
    final DateTime result = _addMonths(start, months, desiredDay);
    if (normalizedUpperBound != null && result.isAfter(normalizedUpperBound)) {
      return null;
    }
    return result;
  } on ArgumentError {
    return null;
  }
}

DateTime? _tryAddYears(
  DateTime start,
  int years,
  int desiredDay, {
  int trailingMonths = 0,
  DateTime? upperBound,
}) {
  if (years < 0) {
    return null;
  }
  if (years > 9999 - start.year + 1) {
    return null;
  }
  return _tryAddMonths(
    start,
    years * _monthsPerYear + trailingMonths,
    desiredDay,
    upperBound: upperBound,
  );
}

DateTime _inTimeBasisOf(DateTime value, DateTime reference) {
  return reference.isUtc ? value.toUtc() : value.toLocal();
}

DateTime _addMonths(DateTime start, int months, int desiredDay) {
  final totalMonths = start.month - 1 + months;
  final year = start.year + totalMonths ~/ 12;
  final month = totalMonths % 12 + 1;
  final lastDay = _daysInMonth(year, month);
  final day = desiredDay < lastDay ? desiredDay : lastDay;

  return start.isUtc
      ? DateTime.utc(
          year,
          month,
          day,
          start.hour,
          start.minute,
          start.second,
          start.millisecond,
          start.microsecond,
        )
      : DateTime(
          year,
          month,
          day,
          start.hour,
          start.minute,
          start.second,
          start.millisecond,
          start.microsecond,
        );
}

int _daysInMonth(int year, int month) {
  if (month == DateTime.february) {
    final isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    return isLeap ? 29 : 28;
  }
  const monthLengths = <int>{1, 3, 5, 7, 8, 10, 12};
  if (monthLengths.contains(month)) {
    return 31;
  }
  return 30;
}

DateTime? _minDateTime(DateTime a, DateTime? b) {
  if (b == null) return a;
  return a.isBefore(b) ? a : b;
}

DateTime? _recurrenceUntilLimit(
  RecurrenceRule rule, {
  CalendarDateTime? source,
  CalendarCollection? collection,
}) {
  final DateTime? until = rule.until;
  if (until == null) {
    return null;
  }
  if (rule.untilIsDate) {
    return source == null
        ? _endOfDay(until)
        : const CalendarIcsCodec().resolveRecurrenceEndDate(
            until,
            source,
            collection,
          );
  }
  return until;
}

DateTime _endOfDay(DateTime date) {
  return date.isUtc
      ? DateTime.utc(date.year, date.month, date.day, 23, 59, 59, 999, 999)
      : DateTime(date.year, date.month, date.day, 23, 59, 59, 999, 999);
}

({String series, String key})? _occurrenceParts(String id) {
  final index = id.lastIndexOf(_occurrenceSeparator);
  if (index <= 0) return null;
  final key = id.substring(index + _occurrenceSeparator.length);
  final digits = key.startsWith(_instantKeyPrefix)
      ? key.substring(_instantKeyPrefix.length)
      : key;
  final micros = int.tryParse(digits);
  const limit = 100000000 * Duration.microsecondsPerDay;
  if (micros == null ||
      micros.toString() != digits ||
      micros < -limit ||
      micros > limit) {
    return null;
  }
  return (series: id.substring(0, index), key: key);
}

String baseTaskIdFrom(String taskId) {
  final parts = _occurrenceParts(taskId);
  return parts == null ? taskId : parts.series;
}

String? occurrenceKeyFrom(String taskId, {String? seriesId}) {
  final parts = _occurrenceParts(taskId);
  if (seriesId != null && parts?.series != seriesId) return null;
  return parts?.key;
}

String _occurrenceKeyFromDateTime(DateTime dateTime) =>
    dateTime.microsecondsSinceEpoch.toString();

DateTime? _dateTimeFromOccurrenceKey(String key) {
  if (key.startsWith(_instantKeyPrefix)) {
    return importedOccurrenceInstant(key)?.toLocal();
  }
  final int? micros = int.tryParse(key);
  if (micros == null) {
    return null;
  }
  return DateTime.fromMicrosecondsSinceEpoch(micros);
}

DateTime? _rangeOriginalStart({
  required String key,
  required TaskOccurrenceOverride override,
}) {
  return override.recurrenceId?.value ?? _dateTimeFromOccurrenceKey(key);
}

class _OccurrenceOverrideProjection {
  const _OccurrenceOverrideProjection({
    required this.overrides,
    this.legacyKeysByCurrentKey = const <String, String>{},
    this.originalStartsByOverrideKey = const <String, DateTime>{},
  });

  final Map<String, TaskOccurrenceOverride> overrides;
  final Map<String, String> legacyKeysByCurrentKey;
  final Map<String, DateTime> originalStartsByOverrideKey;
}

class _OverrideResolution {
  const _OverrideResolution({
    required this.isExcluded,
    required this.override,
    this.matchedOccurrenceKey,
    this.startProperty,
    this.spanProperties = const [],
  });

  final bool isExcluded;
  final TaskOccurrenceOverride? override;
  final String? matchedOccurrenceKey;
  final CalendarRawProperty? startProperty;
  final List<CalendarRawProperty> spanProperties;
}

class _RangeOverrideSelection {
  const _RangeOverrideSelection({
    required this.originalStart,
    required this.override,
  });

  final DateTime originalStart;
  final TaskOccurrenceOverride override;
}

const TaskOccurrenceOverride _emptyOverride = TaskOccurrenceOverride();
const _OverrideResolution _excludedResolution = _OverrideResolution(
  isExcluded: true,
  override: null,
);
const _OverrideResolution _noOverrideResolution = _OverrideResolution(
  isExcluded: false,
  override: null,
);

_OverrideResolution _resolveOccurrenceOverride({
  required DateTime originalStart,
  required String occurrenceKey,
  required Map<String, TaskOccurrenceOverride> overrides,
  required Set<String> exDateKeys,
  String? legacyOccurrenceKey,
}) {
  final TaskOccurrenceOverride? currentOverride = overrides[occurrenceKey];
  final TaskOccurrenceOverride? legacyOverride = legacyOccurrenceKey == null
      ? null
      : overrides[legacyOccurrenceKey];
  final String? matchedOccurrenceKey = currentOverride != null
      ? occurrenceKey
      : legacyOverride != null &&
            (legacyOverride.recurrenceId == null ||
                legacyOverride.recurrenceId!.value.isAtSameMomentAs(
                  originalStart,
                ))
      ? legacyOccurrenceKey
      : null;
  final TaskOccurrenceOverride? direct = matchedOccurrenceKey == null
      ? null
      : overrides[matchedOccurrenceKey];
  if (direct?.isCancelled == true) {
    return _excludedResolution;
  }

  final bool excludedByDate = exDateKeys.contains(occurrenceKey);
  if ((direct == null || occurrenceKey.startsWith(_instantKeyPrefix)) &&
      excludedByDate) {
    return _excludedResolution;
  }

  final _RangeOverrideSelection? range = _selectRangeOverride(
    overrides,
    originalStart,
  );
  if (direct == null && range?.override.isCancelled == true) {
    return _excludedResolution;
  }

  if (direct == null && range == null) {
    return _noOverrideResolution;
  }

  final TaskOccurrenceOverride base = range == null
      ? _emptyOverride
      : _scheduleRangeOverride(range.override);
  final TaskOccurrenceOverride merged = _mergeOverrides(base, direct);
  final DateTime? shiftedStart = _shiftedStartForRange(
    occurrenceStart: originalStart,
    range: range,
    direct: direct,
  );
  final DateTime? resolvedScheduledTime = shiftedStart ?? merged.scheduledTime;

  final directOwnsSpan = direct?.duration != null || direct?.endDate != null;
  final spanOwner = directOwnsSpan ? direct : range?.override;
  final rangeDuration = !directOwnsSpan && range != null
      ? _rangeDurationForOverride(range.override, range.originalStart)
      : null;
  final startOwner = direct?.scheduledTime != null ? direct : range?.override;
  return _OverrideResolution(
    isExcluded: false,
    matchedOccurrenceKey: matchedOccurrenceKey,
    startProperty: _overrideStartProperty(startOwner),
    spanProperties: spanOwner?.rawProperties ?? const [],
    override: merged.copyWith(
      scheduledTime: resolvedScheduledTime,
      duration: rangeDuration ?? spanOwner?.duration,
      endDate: rangeDuration == null ? spanOwner?.endDate : null,
    ),
  );
}

_RangeOverrideSelection? _selectRangeOverride(
  Map<String, TaskOccurrenceOverride> overrides,
  DateTime occurrenceStart,
) {
  _RangeOverrideSelection? futureCandidate;
  _RangeOverrideSelection? priorCandidate;

  overrides.forEach((key, override) {
    final RecurrenceRange? range = override.range;
    if (range == null) {
      return;
    }
    final DateTime? originalStart = _rangeOriginalStart(
      key: key,
      override: override,
    );
    if (originalStart == null) {
      return;
    }
    if (range.isThisAndFuture) {
      if (!originalStart.isAfter(occurrenceStart)) {
        if (futureCandidate == null ||
            originalStart.isAfter(futureCandidate!.originalStart)) {
          futureCandidate = _RangeOverrideSelection(
            originalStart: originalStart,
            override: override,
          );
        }
      }
      return;
    }
    if (range.isThisAndPrior) {
      if (!originalStart.isBefore(occurrenceStart)) {
        if (priorCandidate == null ||
            originalStart.isBefore(priorCandidate!.originalStart)) {
          priorCandidate = _RangeOverrideSelection(
            originalStart: originalStart,
            override: override,
          );
        }
      }
    }
  });

  if (futureCandidate == null) {
    return priorCandidate;
  }
  if (priorCandidate == null) {
    return futureCandidate;
  }
  final int futureDistance = _distanceMicros(
    occurrenceStart,
    futureCandidate!.originalStart,
  );
  final int priorDistance = _distanceMicros(
    occurrenceStart,
    priorCandidate!.originalStart,
  );
  return futureDistance <= priorDistance ? futureCandidate : priorCandidate;
}

int _distanceMicros(DateTime left, DateTime right) {
  final int delta = left.microsecondsSinceEpoch - right.microsecondsSinceEpoch;
  return delta.abs();
}

DateTime? _shiftedStartForRange({
  required DateTime occurrenceStart,
  required _RangeOverrideSelection? range,
  required TaskOccurrenceOverride? direct,
}) {
  if (direct?.scheduledTime != null) {
    return direct!.scheduledTime;
  }
  if (range == null) {
    return null;
  }
  final DateTime? overrideStart = range.override.scheduledTime;
  if (overrideStart == null) {
    return null;
  }
  final Duration shift = overrideStart.difference(range.originalStart);
  return occurrenceStart.add(shift);
}

CalendarRawProperty? _overrideStartProperty(TaskOccurrenceOverride? override) =>
    override?.scheduledTime == null
    ? null
    : override!.rawProperties
          .where((property) => property.name == 'DTSTART')
          .firstOrNull;

CalendarRawProperty? _calendarDayOverrideDuration(
  TaskOccurrenceOverride override,
  List<CalendarRawProperty> properties,
) {
  final raw = properties
      .where((property) => property.name == 'DURATION')
      .firstOrNull;
  final duration = override.duration;
  if (raw == null ||
      duration == null ||
      CalendarRawProperty.parseDuration(raw.value) != duration) {
    return null;
  }
  final days = CalendarRawProperty.parseDuration(raw.value.split('T').first);
  return days != null && days > Duration.zero ? raw : null;
}

Duration? _rangeDurationForOverride(
  TaskOccurrenceOverride override,
  DateTime originalStart,
) {
  final Duration? duration = override.duration;
  if (duration != null) {
    return duration;
  }
  final DateTime? endDate = override.endDate;
  if (endDate == null) {
    return null;
  }
  final DateTime anchor = override.scheduledTime ?? originalStart;
  final Duration derived = endDate.difference(anchor);
  if (derived.compareTo(Duration.zero) <= 0) {
    return null;
  }
  return derived;
}

TaskOccurrenceOverride _mergeOverrides(
  TaskOccurrenceOverride base,
  TaskOccurrenceOverride? override,
) {
  if (override == null) {
    return base;
  }
  return TaskOccurrenceOverride(
    scheduledTime: override.scheduledTime ?? base.scheduledTime,
    isCancelled: override.isCancelled ?? base.isCancelled,
    priority: override.priority ?? base.priority,
    isCompleted: override.isCompleted ?? base.isCompleted,
    title: override.title ?? base.title,
    description: override.description ?? base.description,
    location: override.location ?? base.location,
    checklist: override.checklist ?? base.checklist,
    recurrenceId: override.recurrenceId ?? base.recurrenceId,
    range: override.range ?? base.range,
    rawProperties: override.rawProperties.isNotEmpty
        ? override.rawProperties
        : base.rawProperties,
    rawComponents: override.rawComponents.isNotEmpty
        ? override.rawComponents
        : base.rawComponents,
  );
}

TaskOccurrenceOverride _scheduleRangeOverride(TaskOccurrenceOverride override) {
  return TaskOccurrenceOverride(
    scheduledTime: override.scheduledTime,
    duration: override.duration,
    endDate: override.endDate,
    isCancelled: override.isCancelled,
    recurrenceId: override.recurrenceId,
    range: override.range,
    rawProperties: override.rawProperties,
    rawComponents: override.rawComponents,
  );
}
