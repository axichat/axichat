// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math';

import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';

const _occurrenceSeparator = '::';
const int _baseOccurrenceCount = 1;
const int _daysPerWeek = 7;
const int _monthsPerYear = 12;
const int _daysInLeapYear = 366;
const int _daysInCommonYear = 365;
const int _minInterval = 1;
const int _firstMonthIndex = 1;
const int _firstDayOfMonth = 1;
const int _firstDayOfYear = 1;
const int _minDaysInFirstWeek = 4;
const int _zeroValue = 0;
const int _setPositionBase = 1;
const int _negativeIndexOffset = 1;
const Duration _weekDuration = Duration(days: _daysPerWeek);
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

extension RecurrenceRuleYearlyExpansionX on RecurrenceRule {
  bool get usesYearlyExpansion {
    if (frequency != RecurrenceFrequency.yearly) {
      return false;
    }
    return _hasRuleValues(byMonths) ||
        _hasRuleValues(byMonthDays) ||
        _hasRuleValues(byDays) ||
        _hasRuleValues(byYearDays) ||
        _hasRuleValues(byWeekNumbers) ||
        _hasRuleValues(bySetPositions);
  }
}

extension RecurrenceRuleMonthlyExpansionX on RecurrenceRule {
  bool get usesMonthlyExpansion {
    if (frequency != RecurrenceFrequency.monthly) {
      return false;
    }
    return _hasRuleValues(byMonths) ||
        _hasRuleValues(byMonthDays) ||
        _hasRuleValues(byDays) ||
        _hasRuleValues(bySetPositions);
  }
}

extension CalendarTaskInstanceX on CalendarTask {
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

  /// True if this task represents a generated occurrence rather than the
  /// persisted base record.
  bool get isOccurrence =>
      id.contains(_occurrenceSeparator) && hasRecurrenceData;

  /// True for any task whose identifier encodes a derived instance (recurrence
  /// occurrence or split segment).
  bool get hasDerivedInstance => id.contains(_occurrenceSeparator);

  /// True when the task participates in a recurring series.
  bool get isSeries => hasRecurrenceData;

  /// The persistent task identifier associated with this instance.
  String get baseId {
    if (!hasDerivedInstance) {
      return id;
    }
    final separatorIndex = id.indexOf(_occurrenceSeparator);
    if (separatorIndex == -1) {
      return id;
    }
    return id.substring(0, separatorIndex);
  }

  /// Identifier suffix for this occurrence, if applicable.
  String? get occurrenceKey => isOccurrence ? occurrenceKeyFrom(id) : null;

  /// Unique key for the base (template) occurrence when this task repeats.
  String? get baseOccurrenceKey {
    final scheduled = scheduledTime;
    if (scheduled == null) {
      return null;
    }

    final String? existingKey = occurrenceKey;
    if (existingKey != null && existingKey.isNotEmpty) {
      return existingKey;
    }

    return scheduled.microsecondsSinceEpoch.toString();
  }

  /// Returns the base occurrence (the first scheduled instance) for recurring
  /// tasks, applying any overrides. Returns `null` if the base occurrence has
  /// been cancelled or the task is unscheduled.
  CalendarTask? baseOccurrenceInstance() {
    final scheduled = scheduledTime;
    if (scheduled == null) return null;
    if (!hasRecurrenceData) return this;

    final key = baseOccurrenceKey;
    if (key == null) return null;

    final Set<String> exDateKeys = _calendarDateTimeKeys(
      effectiveRecurrence.exDates,
    );
    final _OverrideResolution resolution = _resolveOccurrenceOverride(
      originalStart: scheduled,
      occurrenceKey: key,
      overrides: occurrenceOverrides,
      exDateKeys: exDateKeys,
    );
    if (resolution.isExcluded) {
      return null;
    }

    return createOccurrenceInstance(
      originalStart: scheduled,
      occurrenceKey: key,
      override: resolution.override,
    );
  }

  /// Resolves a specific occurrence instance, applying overrides when present.
  CalendarTask? occurrenceForId(String occurrenceId) {
    final key = occurrenceKeyFrom(occurrenceId);
    if (key == null) {
      return null;
    }
    if (!hasRecurrenceData) {
      return null;
    }

    final originalStart = _originalStartForKey(key);
    if (originalStart == null) {
      return null;
    }

    final Set<String> exDateKeys = _calendarDateTimeKeys(
      effectiveRecurrence.exDates,
    );
    final _OverrideResolution resolution = _resolveOccurrenceOverride(
      originalStart: originalStart,
      occurrenceKey: key,
      overrides: occurrenceOverrides,
      exDateKeys: exDateKeys,
    );
    if (resolution.isExcluded) {
      return null;
    }

    return createOccurrenceInstance(
      originalStart: originalStart,
      occurrenceKey: key,
      override: resolution.override,
    );
  }

  /// Resolves the original scheduled start for a given occurrence key.
  DateTime? originalStartForOccurrenceKey(String key) =>
      _originalStartForKey(key);

  /// Creates a concrete occurrence instance for UI/state consumption.
  CalendarTask createOccurrenceInstance({
    required DateTime originalStart,
    required String occurrenceKey,
    TaskOccurrenceOverride? override,
  }) {
    return _copyForOccurrence(
      originalStart: originalStart,
      occurrenceKey: occurrenceKey,
      scheduledOverride: override?.scheduledTime,
      durationOverride: override?.duration,
      endDateOverride: override?.endDate,
      priorityOverride: override?.priority,
      completedOverride: override?.isCompleted,
      titleOverride: override?.title,
      descriptionOverride: override?.description,
      locationOverride: override?.location,
      checklistOverride: override?.checklist,
    );
  }

  List<CalendarTask> _additionalOccurrencesThrough(DateTime rangeEnd) {
    final recurrence = effectiveRecurrence;
    final scheduled = scheduledTime;

    if (scheduled == null || !hasRecurrenceData) {
      return const [];
    }

    final bool hasRule = !recurrence.isNone;
    final Map<String, TaskOccurrenceOverride> overrides = occurrenceOverrides;
    final Duration rangeShift = _futureRangeBackwardShift(overrides);
    final DateTime adjustedRangeEnd = _extendRangeEnd(rangeEnd, rangeShift);
    final DateTime? ruleUntil = _recurrenceUntilLimit(recurrence);
    final DateTime? inclusiveEnd = hasRule
        ? _minDateTime(adjustedRangeEnd, ruleUntil)
        : null;

    if (hasRule && inclusiveEnd != null && inclusiveEnd.isBefore(scheduled)) {
      return const [];
    }

    final List<CalendarTask> results = <CalendarTask>[];
    final Set<String> exDateKeys = _calendarDateTimeKeys(recurrence.exDates);
    final Set<String> emittedKeys = <String>{};

    if (hasRule) {
      final DateTime rangeLimit = inclusiveEnd ?? rangeEnd;
      final Iterable<DateTime> generated = _recurrenceCandidates(
        baseStart: scheduled,
        rule: recurrence,
        rangeEnd: rangeLimit,
      );

      var generatedCount = _baseOccurrenceCount;
      for (final DateTime next in generated) {
        generatedCount += 1;

        if (recurrence.count != null && generatedCount > recurrence.count!) {
          break;
        }

        if (next.isAfter(rangeLimit)) {
          break;
        }

        final String occurrenceKey = _occurrenceKeyFromDateTime(next);
        if (emittedKeys.contains(occurrenceKey)) {
          continue;
        }
        final _OverrideResolution resolution = _resolveOccurrenceOverride(
          originalStart: next,
          occurrenceKey: occurrenceKey,
          overrides: overrides,
          exDateKeys: exDateKeys,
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
          _copyForOccurrence(
            originalStart: next,
            occurrenceKey: occurrenceKey,
            scheduledOverride: override?.scheduledTime,
            durationOverride: override?.duration,
            endDateOverride: override?.endDate,
            priorityOverride: override?.priority,
            completedOverride: override?.isCompleted,
            titleOverride: override?.title,
            descriptionOverride: override?.description,
            locationOverride: override?.location,
            checklistOverride: override?.checklist,
          ),
        );
        emittedKeys.add(occurrenceKey);
      }
    }

    if (recurrence.rDates.isNotEmpty) {
      for (final CalendarDateTime date in recurrence.rDates) {
        final DateTime originalStart = date.value;
        final String occurrenceKey = _occurrenceKeyFromDateTime(originalStart);
        if (!emittedKeys.add(occurrenceKey)) {
          continue;
        }
        final _OverrideResolution resolution = _resolveOccurrenceOverride(
          originalStart: originalStart,
          occurrenceKey: occurrenceKey,
          overrides: overrides,
          exDateKeys: exDateKeys,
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
          _copyForOccurrence(
            originalStart: originalStart,
            occurrenceKey: occurrenceKey,
            scheduledOverride: override?.scheduledTime,
            durationOverride: override?.duration,
            endDateOverride: override?.endDate,
            priorityOverride: override?.priority,
            completedOverride: override?.isCompleted,
            titleOverride: override?.title,
            descriptionOverride: override?.description,
            locationOverride: override?.location,
            checklistOverride: override?.checklist,
          ),
        );
      }
    }

    return results;
  }

  List<CalendarTask> occurrencesIntersecting(
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final instances = <String, CalendarTask>{};

    void addIfVisible(CalendarTask instance) {
      if (instance.intersectsInterval(rangeStart, rangeEnd)) {
        instances[instance.id] = instance;
      }
    }

    final base = baseOccurrenceInstance();
    if (base != null) {
      addIfVisible(base);
    }
    for (final occurrence in _additionalOccurrencesThrough(rangeEnd)) {
      addIfVisible(occurrence);
    }
    for (final entry in occurrenceOverrides.entries) {
      if (entry.value.isCancelled == true) {
        continue;
      }
      final originalStart = originalStartForOccurrenceKey(entry.key);
      if (originalStart == null) {
        continue;
      }
      addIfVisible(
        createOccurrenceInstance(
          originalStart: originalStart,
          occurrenceKey: entry.key,
          override: entry.value,
        ),
      );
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

  CalendarTask? nextOccurrenceAtOrAfter(DateTime instant) =>
      _nextConcreteOccurrence(instant, includeOngoing: true);

  CalendarTask? nextOccurrenceStartingAtOrAfter(DateTime instant) =>
      _nextConcreteOccurrence(instant, includeOngoing: false);

  DateTime? get _terminalFutureCancellationStart {
    DateTime? latestStart;
    TaskOccurrenceOverride? latestOverride;
    for (final MapEntry<String, TaskOccurrenceOverride> entry
        in occurrenceOverrides.entries) {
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
  }) {
    if (scheduledTime == null) {
      return null;
    }
    CalendarTask? result;

    void consider(CalendarTask occurrence) {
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
      consider(this);
      return result;
    }
    final CalendarTask? base = baseOccurrenceInstance();
    if (base != null) {
      consider(base);
    }

    final RecurrenceRule recurrence = effectiveRecurrence;
    final Set<String> exDateKeys = _calendarDateTimeKeys(recurrence.exDates);
    final Set<String> explicitKeys = <String>{};
    for (final CalendarDateTime rDate in recurrence.rDates) {
      final DateTime originalStart = rDate.value;
      final String key = _occurrenceKeyFromDateTime(originalStart);
      if (!explicitKeys.add(key)) {
        continue;
      }
      final _OverrideResolution resolution = _resolveOccurrenceOverride(
        originalStart: originalStart,
        occurrenceKey: key,
        overrides: occurrenceOverrides,
        exDateKeys: exDateKeys,
      );
      if (!resolution.isExcluded) {
        consider(
          createOccurrenceInstance(
            originalStart: originalStart,
            occurrenceKey: key,
            override: resolution.override,
          ),
        );
      }
    }
    for (final MapEntry<String, TaskOccurrenceOverride> entry
        in occurrenceOverrides.entries) {
      if (entry.value.isCancelled == true) {
        continue;
      }
      final DateTime? originalStart = originalStartForOccurrenceKey(entry.key);
      if (originalStart != null) {
        consider(
          createOccurrenceInstance(
            originalStart: originalStart,
            occurrenceKey: entry.key,
            override: entry.value,
          ),
        );
      }
    }

    if (recurrence.isNone) {
      return result;
    }
    final DateTime naturalRangeEnd =
        _recurrenceUntilLimit(recurrence) ??
        _maximumIcalendarDate(scheduledTime!);
    final DateTime? cancellationStart = _terminalFutureCancellationStart;
    final DateTime rangeEnd =
        cancellationStart != null && cancellationStart.isBefore(naturalRangeEnd)
        ? cancellationStart
        : naturalRangeEnd;
    final Duration maximumEarlierShift = _futureRangeBackwardShift(
      occurrenceOverrides,
    );
    var generatedCount = _baseOccurrenceCount;
    for (final DateTime originalStart in _recurrenceCandidates(
      baseStart: scheduledTime!,
      rule: recurrence,
      rangeEnd: rangeEnd,
    )) {
      generatedCount += 1;
      if (recurrence.count case final int count when generatedCount > count) {
        break;
      }
      final String key = _occurrenceKeyFromDateTime(originalStart);
      if (explicitKeys.add(key)) {
        final _OverrideResolution resolution = _resolveOccurrenceOverride(
          originalStart: originalStart,
          occurrenceKey: key,
          overrides: occurrenceOverrides,
          exDateKeys: exDateKeys,
        );
        if (!resolution.isExcluded) {
          consider(
            createOccurrenceInstance(
              originalStart: originalStart,
              occurrenceKey: key,
              override: resolution.override,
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

  Iterable<CalendarTask> reminderInstancesAfter(DateTime now) sync* {
    if (!hasRecurrenceData || scheduledTime == null) {
      if (hasScheduledReminderAfter(now)) {
        yield this;
      }
      return;
    }
    final ReminderPreferences preferences = effectiveReminders
        .forSelectionAnchors(scheduledTime: scheduledTime, deadline: deadline);
    if (preferences.maxRecurringInstances == 0) {
      return;
    }
    DateTime cursor = now.subtract(
      preferences.lookback(scheduledTime: scheduledTime, deadline: deadline),
    );
    var emitted = 0;
    while (emitted < preferences.maxRecurringInstances) {
      final CalendarTask? occurrence = nextOccurrenceStartingAtOrAfter(cursor);
      final DateTime? occurrenceStart = occurrence?.scheduledTime;
      if (occurrence == null || occurrenceStart == null) {
        return;
      }
      if (occurrence.hasScheduledReminderAfter(now)) {
        yield occurrence;
        emitted += 1;
      }
      cursor = occurrenceStart.add(const Duration(microseconds: 1));
    }
  }

  DateTime? get finiteRecurrenceEnd {
    final DateTime? start = scheduledTime;
    if (start == null) {
      return null;
    }
    final RecurrenceRule recurrence = effectiveRecurrence;
    final DateTime? cancellationStart = _terminalFutureCancellationStart;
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

    var rangeEnd = _recurrenceUntilLimit(recurrence) ?? start;
    if (!recurrence.isNone && recurrence.count != null) {
      rangeEnd = _maximumIcalendarDate(start);
    }
    for (final CalendarDateTime rDate in recurrence.rDates) {
      if (rDate.value.isAfter(rangeEnd)) {
        rangeEnd = rDate.value;
      }
    }
    if (cancellationStart != null && cancellationStart.isBefore(rangeEnd)) {
      rangeEnd = cancellationStart;
    }

    final baseOccurrence = baseOccurrenceInstance();
    final occurrences = <CalendarTask>[
      ?baseOccurrence,
      ..._additionalOccurrencesThrough(rangeEnd),
    ];
    DateTime? terminalEnd;
    for (final occurrence in occurrences) {
      final candidate = occurrence.effectiveEndDate ?? occurrence.scheduledTime;
      if (candidate != null &&
          (terminalEnd == null || candidate.isAfter(terminalEnd))) {
        terminalEnd = candidate;
      }
    }
    return terminalEnd ?? start;
  }

  DateTime? _originalStartForKey(String key) {
    final DateTime? resolved = _dateTimeFromOccurrenceKey(key);
    if (resolved != null) {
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
    DateTime? scheduledOverride,
    Duration? durationOverride,
    DateTime? endDateOverride,
    TaskPriority? priorityOverride,
    bool? completedOverride,
    String? titleOverride,
    String? descriptionOverride,
    String? locationOverride,
    List<TaskChecklistItem>? checklistOverride,
  }) {
    final actualStart = scheduledOverride ?? originalStart;
    final adjustedDuration = durationOverride ?? duration;
    final TaskPriority? resolvedPriority = priorityOverride ?? priority;
    final bool resolvedCompletion = completedOverride ?? isCompleted;

    DateTime? shiftedEndDate;
    if (endDateOverride != null) {
      shiftedEndDate = endDateOverride;
    } else if (scheduledTime != null && endDate != null) {
      final baseStart = DateTime(
        scheduledTime!.year,
        scheduledTime!.month,
        scheduledTime!.day,
      );
      final baseEnd = DateTime(endDate!.year, endDate!.month, endDate!.day);
      final span = baseEnd.difference(baseStart);
      shiftedEndDate = DateTime(
        actualStart.year,
        actualStart.month,
        actualStart.day,
      ).add(span);
    } else if (adjustedDuration != null) {
      shiftedEndDate = actualStart.add(adjustedDuration);
    } else if (endDate != null) {
      shiftedEndDate = endDate;
    }

    final DateTime? baseDeadline = deadline;
    final DateTime? baseScheduledTime = scheduledTime;
    DateTime? shiftedDeadline = baseDeadline;
    if (baseDeadline != null && baseScheduledTime != null) {
      shiftedDeadline = actualStart.add(
        baseDeadline.difference(baseScheduledTime),
      );
    }

    return copyWith(
      id: '$baseId$_occurrenceSeparator$occurrenceKey',
      scheduledTime: actualStart,
      duration: adjustedDuration,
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
  Duration get _recurrenceSpan =>
      normalizedEnd.add(const Duration(days: 1)).difference(normalizedStart);

  CalendarTask get _recurrenceProjection => CalendarTask.create(
    title: title,
    scheduledTime: normalizedStart,
    duration: _recurrenceSpan,
    endDate: normalizedStart.add(_recurrenceSpan),
    recurrence: recurrence,
  ).copyWith(id: id, createdAt: createdAt, modifiedAt: modifiedAt);

  DayEvent _dayEventFromOccurrence(CalendarTask occurrence) {
    final DateTime occurrenceStart = occurrence.scheduledTime!;
    final DateTime exclusiveEnd =
        occurrence.effectiveEndDate ?? occurrenceStart.add(_recurrenceSpan);
    return copyWith(
      id: occurrence.id,
      startDate: occurrenceStart,
      endDate: exclusiveEnd.subtract(const Duration(days: 1)),
    );
  }

  DayEvent? nextOccurrenceAtOrAfter(DateTime instant) {
    if (recurrence == null || recurrence!.isNone) {
      return normalizedEnd.add(const Duration(days: 1)).isAfter(instant)
          ? this
          : null;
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
            normalizedEnd.add(const Duration(days: 1)),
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
          occurrenceStart.add(_recurrenceSpan);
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
    if (recurrence == null || recurrence!.isNone) {
      if (hasScheduledReminderAfter(now)) {
        yield this;
      }
      return;
    }
    final ReminderPreferences preferences = effectiveReminders
        .forSelectionAnchors(scheduledTime: normalizedStart, deadline: null);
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
    return _recurrenceProjection.finiteRecurrenceEnd?.subtract(
      const Duration(days: 1),
    );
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

Duration _futureRangeBackwardShift(
  Map<String, TaskOccurrenceOverride> overrides,
) {
  var maxShift = _zeroDuration;
  for (final MapEntry<String, TaskOccurrenceOverride> entry
      in overrides.entries) {
    final TaskOccurrenceOverride override = entry.value;
    final RecurrenceRange? range = override.range;
    if (range == null || !range.isThisAndFuture) {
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

DateTime? _nextOccurrence(
  DateTime current,
  RecurrenceRule rule,
  DateTime baseStart, {
  DateTime? upperBound,
}) {
  final int interval = max(_minInterval, rule.interval);
  final DateTime? next = switch (rule.frequency) {
    RecurrenceFrequency.none => null,
    RecurrenceFrequency.daily => _tryAddDays(
      current,
      interval,
      upperBound: upperBound,
    ),
    RecurrenceFrequency.weekdays => _addWeekdays(
      current,
      interval,
      upperBound: upperBound,
    ),
    RecurrenceFrequency.weekly => _nextWeeklyOccurrence(
      current,
      rule,
      baseStart,
      upperBound: upperBound,
    ),
    RecurrenceFrequency.monthly => _tryAddMonths(
      current,
      interval,
      baseStart.day,
      upperBound: upperBound,
    ),
    RecurrenceFrequency.yearly => _tryAddYears(
      current,
      interval,
      baseStart.day,
      upperBound: upperBound,
    ),
  };
  if (next == null || !next.isAfter(current)) {
    return null;
  }
  return next;
}

Iterable<DateTime> _recurrenceCandidates({
  required DateTime baseStart,
  required RecurrenceRule rule,
  required DateTime rangeEnd,
}) {
  final normalizedRangeEnd = _inTimeBasisOf(rangeEnd, baseStart);
  if (rule.usesYearlyExpansion) {
    return _yearlyOccurrencesWithin(
      baseStart: baseStart,
      rule: rule,
      rangeEnd: normalizedRangeEnd,
    );
  }
  if (rule.usesMonthlyExpansion) {
    return _monthlyOccurrencesWithin(
      baseStart: baseStart,
      rule: rule,
      rangeEnd: normalizedRangeEnd,
    );
  }
  return _simpleOccurrencesWithin(
    baseStart: baseStart,
    rule: rule,
    rangeEnd: normalizedRangeEnd,
  );
}

Iterable<DateTime> _simpleOccurrencesWithin({
  required DateTime baseStart,
  required RecurrenceRule rule,
  required DateTime rangeEnd,
}) sync* {
  var current = baseStart;
  while (true) {
    final DateTime? next = _nextOccurrence(
      current,
      rule,
      baseStart,
      upperBound: rangeEnd,
    );
    if (next == null) {
      break;
    }
    yield next;
    current = next;
  }
}

Iterable<DateTime> _monthlyOccurrencesWithin({
  required DateTime baseStart,
  required RecurrenceRule rule,
  required DateTime rangeEnd,
}) sync* {
  final int interval = max(_minInterval, rule.interval);
  final List<int>? allowedMonths = _resolveMonthlyMonths(rule.byMonths);
  var current = baseStart;

  while (!current.isAfter(rangeEnd)) {
    final int year = current.year;
    final int month = current.month;
    if (allowedMonths == null || allowedMonths.contains(month)) {
      final List<DateTime> candidates = _monthlyCandidatesForMonth(
        year: year,
        month: month,
        rule: rule,
        baseStart: baseStart,
      );
      for (final DateTime candidate in candidates) {
        final bool isBaseMonth =
            year == baseStart.year && month == baseStart.month;
        if (isBaseMonth && !candidate.isAfter(baseStart)) {
          continue;
        }
        if (candidate.isAfter(rangeEnd)) {
          continue;
        }
        yield candidate;
      }
    }
    final DateTime? next = _tryAddMonths(
      current,
      interval,
      baseStart.day,
      upperBound: rangeEnd,
    );
    if (next == null || !next.isAfter(current)) {
      break;
    }
    current = next;
  }
}

Iterable<DateTime> _yearlyOccurrencesWithin({
  required DateTime baseStart,
  required RecurrenceRule rule,
  required DateTime rangeEnd,
}) sync* {
  final int interval = max(_minInterval, rule.interval);
  final int baseYear = baseStart.year;
  final int lastYear = rangeEnd.year;

  var year = baseYear;
  while (year <= lastYear) {
    final List<DateTime> candidates = _yearlyCandidatesForYear(
      year: year,
      rule: rule,
      baseStart: baseStart,
    );
    for (final DateTime candidate in candidates) {
      if (year == baseYear && !candidate.isAfter(baseStart)) {
        continue;
      }
      if (candidate.isAfter(rangeEnd)) {
        continue;
      }
      yield candidate;
    }
    if (interval > lastYear - year) {
      break;
    }
    year += interval;
  }
}

List<int>? _resolveMonthlyMonths(List<int>? byMonths) {
  if (!_hasRuleValues(byMonths)) {
    return null;
  }
  final Set<int> seen = <int>{};
  for (final int month in byMonths!) {
    if (month < _firstMonthIndex || month > _monthsPerYear) {
      continue;
    }
    seen.add(month);
  }
  if (seen.isEmpty) {
    return null;
  }
  final List<int> resolved = seen.toList()..sort();
  return resolved;
}

List<DateTime> _monthlyCandidatesForMonth({
  required int year,
  required int month,
  required RecurrenceRule rule,
  required DateTime baseStart,
}) {
  final List<DateTime> candidates = <DateTime>[];
  _addMonthCandidates(
    candidates: candidates,
    year: year,
    month: month,
    rule: rule,
    baseStart: baseStart,
  );
  final List<DateTime> sorted = _uniqueSortedDates(candidates);
  if (_hasRuleValues(rule.bySetPositions)) {
    return _applySetPositions(sorted, rule.bySetPositions!);
  }
  return sorted;
}

List<DateTime> _yearlyCandidatesForYear({
  required int year,
  required RecurrenceRule rule,
  required DateTime baseStart,
}) {
  final List<DateTime> candidates = <DateTime>[];
  final List<int> months = _resolveYearlyMonths(
    byMonths: rule.byMonths,
    fallbackMonth: baseStart.month,
  );
  if (_hasRuleValues(rule.byYearDays)) {
    _addYearDayCandidates(
      candidates: candidates,
      year: year,
      rule: rule,
      months: months,
      hasByMonths: _hasRuleValues(rule.byMonths),
      baseStart: baseStart,
    );
  } else {
    for (final int month in months) {
      _addMonthCandidates(
        candidates: candidates,
        year: year,
        month: month,
        rule: rule,
        baseStart: baseStart,
      );
    }
  }

  final List<DateTime> sorted = _uniqueSortedDates(candidates);
  final List<DateTime> weekFiltered = _filterByWeekNumbers(sorted, rule);
  if (_hasRuleValues(rule.bySetPositions)) {
    return _applySetPositions(weekFiltered, rule.bySetPositions!);
  }
  return weekFiltered;
}

void _addYearDayCandidates({
  required List<DateTime> candidates,
  required int year,
  required RecurrenceRule rule,
  required List<int> months,
  required bool hasByMonths,
  required DateTime baseStart,
}) {
  final List<int> byYearDays = rule.byYearDays ?? const <int>[];
  final Set<int>? allowedWeekdays = _weekdaySetFromByDays(
    rule.byDays ?? const <RecurrenceWeekday>[],
  );
  for (final int yearDay in byYearDays) {
    final int? resolved = _resolveYearDay(yearDay, year);
    if (resolved == null) {
      continue;
    }
    final DateTime date = DateTime(
      year,
      DateTime.january,
      _firstDayOfYear,
    ).add(Duration(days: resolved - _firstDayOfYear));
    if (hasByMonths && !months.contains(date.month)) {
      continue;
    }
    if (!_dayMatchesMonthDay(rule.byMonthDays, date)) {
      continue;
    }
    if (allowedWeekdays != null && !allowedWeekdays.contains(date.weekday)) {
      continue;
    }
    candidates.add(_withBaseTime(date, baseStart));
  }
}

void _addMonthCandidates({
  required List<DateTime> candidates,
  required int year,
  required int month,
  required RecurrenceRule rule,
  required DateTime baseStart,
}) {
  final int daysInMonth = _daysInMonth(year, month);
  final bool hasByDays = _hasRuleValues(rule.byDays);
  final bool hasByMonthDays = _hasRuleValues(rule.byMonthDays);
  final List<int> baseDays = _resolveBaseMonthDays(
    daysInMonth: daysInMonth,
    fallbackDay: baseStart.day,
    byMonthDays: rule.byMonthDays,
    expandForByDays: hasByDays,
  );
  final List<int> resolvedDays = hasByDays
      ? _applyByDays(
          year: year,
          month: month,
          daysInMonth: daysInMonth,
          baseDays: baseDays,
          byDays: rule.byDays ?? const <RecurrenceWeekday>[],
          hasMonthDayFilter: hasByMonthDays,
        )
      : baseDays;
  for (final int day in resolvedDays) {
    candidates.add(_withBaseTime(DateTime(year, month, day), baseStart));
  }
}

List<int> _resolveYearlyMonths({
  required List<int>? byMonths,
  required int fallbackMonth,
}) {
  final List<int> source = _hasRuleValues(byMonths)
      ? byMonths!
      : <int>[fallbackMonth];
  final Set<int> seen = <int>{};
  for (final int month in source) {
    if (month < _firstMonthIndex || month > _monthsPerYear) {
      continue;
    }
    seen.add(month);
  }
  if (seen.isEmpty) {
    return <int>[fallbackMonth];
  }
  final List<int> resolved = seen.toList()..sort();
  return resolved;
}

List<int> _resolveBaseMonthDays({
  required int daysInMonth,
  required int fallbackDay,
  required List<int>? byMonthDays,
  required bool expandForByDays,
}) {
  if (_hasRuleValues(byMonthDays)) {
    return _resolveMonthDays(
      byMonthDays: byMonthDays!,
      daysInMonth: daysInMonth,
    );
  }
  if (expandForByDays) {
    return _allDaysInMonth(daysInMonth);
  }
  final int day = min(fallbackDay, daysInMonth);
  return <int>[day];
}

List<int> _resolveMonthDays({
  required List<int> byMonthDays,
  required int daysInMonth,
}) {
  final Set<int> resolved = <int>{};
  for (final int day in byMonthDays) {
    final int? normalized = _resolveMonthDay(day, daysInMonth);
    if (normalized == null) {
      continue;
    }
    resolved.add(normalized);
  }
  final List<int> days = resolved.toList()..sort();
  return days;
}

List<int> _applyByDays({
  required int year,
  required int month,
  required int daysInMonth,
  required List<int> baseDays,
  required List<RecurrenceWeekday> byDays,
  required bool hasMonthDayFilter,
}) {
  final Set<int> resolvedDays = <int>{};
  final Set<int> baseDaySet = baseDays.toSet();
  final Set<int> plainWeekdays = _plainWeekdaySet(byDays);

  if (plainWeekdays.isNotEmpty) {
    for (final int day in baseDays) {
      final int weekday = DateTime(year, month, day).weekday;
      if (plainWeekdays.contains(weekday)) {
        resolvedDays.add(day);
      }
    }
  }

  for (final RecurrenceWeekday entry in byDays) {
    if (entry.position == null) {
      continue;
    }
    final int? resolved = _resolveWeekdayPosition(
      year: year,
      month: month,
      daysInMonth: daysInMonth,
      entry: entry,
    );
    if (resolved == null) {
      continue;
    }
    if (hasMonthDayFilter && !baseDaySet.contains(resolved)) {
      continue;
    }
    resolvedDays.add(resolved);
  }

  if (resolvedDays.isEmpty) {
    return const <int>[];
  }
  final List<int> days = resolvedDays.toList()..sort();
  return days;
}

int? _resolveMonthDay(int day, int daysInMonth) {
  if (day == _zeroValue) {
    return null;
  }
  if (day > _zeroValue) {
    return day > daysInMonth ? null : day;
  }
  final int resolved = daysInMonth + day + _negativeIndexOffset;
  return resolved < _firstDayOfMonth ? null : resolved;
}

int? _resolveYearDay(int day, int year) {
  if (day == _zeroValue) {
    return null;
  }
  final int daysInYear = _daysInYear(year);
  if (day > _zeroValue) {
    return day > daysInYear ? null : day;
  }
  final int resolved = daysInYear + day + _negativeIndexOffset;
  return resolved < _firstDayOfYear ? null : resolved;
}

int _daysInYear(int year) {
  final bool isLeap =
      (year % 4 == _zeroValue && year % 100 != _zeroValue) ||
      year % 400 == _zeroValue;
  return isLeap ? _daysInLeapYear : _daysInCommonYear;
}

int? _resolveWeekdayPosition({
  required int year,
  required int month,
  required int daysInMonth,
  required RecurrenceWeekday entry,
}) {
  final int position = entry.position ?? _zeroValue;
  if (position == _zeroValue) {
    return null;
  }
  final int weekday = entry.weekday.isoValue;
  if (position > _zeroValue) {
    final DateTime firstDate = DateTime(year, month, _firstDayOfMonth);
    final int delta =
        (weekday - firstDate.weekday + _daysPerWeek) % _daysPerWeek;
    final int day =
        _firstDayOfMonth + delta + (position - _setPositionBase) * _daysPerWeek;
    return day > daysInMonth ? null : day;
  }
  final int offset = position.abs() - _setPositionBase;
  final DateTime lastDate = DateTime(year, month, daysInMonth);
  final int delta = (lastDate.weekday - weekday + _daysPerWeek) % _daysPerWeek;
  final int day = daysInMonth - delta - (offset * _daysPerWeek);
  return day < _firstDayOfMonth ? null : day;
}

Set<int> _plainWeekdaySet(List<RecurrenceWeekday> byDays) {
  final Set<int> weekdays = <int>{};
  for (final RecurrenceWeekday entry in byDays) {
    if (entry.position != null) {
      continue;
    }
    weekdays.add(entry.weekday.isoValue);
  }
  return weekdays;
}

Set<int>? _weekdaySetFromByDays(List<RecurrenceWeekday> byDays) {
  if (byDays.isEmpty) {
    return null;
  }
  final Set<int> weekdays = <int>{};
  for (final RecurrenceWeekday entry in byDays) {
    weekdays.add(entry.weekday.isoValue);
  }
  return weekdays;
}

bool _dayMatchesMonthDay(List<int>? byMonthDays, DateTime date) {
  if (!_hasRuleValues(byMonthDays)) {
    return true;
  }
  final int daysInMonth = _daysInMonth(date.year, date.month);
  final Set<int> allowed = _resolveMonthDays(
    byMonthDays: byMonthDays!,
    daysInMonth: daysInMonth,
  ).toSet();
  return allowed.contains(date.day);
}

List<int> _allDaysInMonth(int daysInMonth) {
  return List<int>.generate(daysInMonth, (index) => index + _firstDayOfMonth);
}

DateTime _withBaseTime(DateTime date, DateTime baseStart) {
  return baseStart.isUtc
      ? DateTime.utc(
          date.year,
          date.month,
          date.day,
          baseStart.hour,
          baseStart.minute,
          baseStart.second,
          baseStart.millisecond,
          baseStart.microsecond,
        )
      : DateTime(
          date.year,
          date.month,
          date.day,
          baseStart.hour,
          baseStart.minute,
          baseStart.second,
          baseStart.millisecond,
          baseStart.microsecond,
        );
}

List<DateTime> _uniqueSortedDates(List<DateTime> dates) {
  final Set<int> seen = <int>{};
  final List<DateTime> unique = <DateTime>[];
  for (final DateTime date in dates) {
    final int key = date.microsecondsSinceEpoch;
    if (!seen.add(key)) {
      continue;
    }
    unique.add(date);
  }
  unique.sort();
  return unique;
}

List<DateTime> _applySetPositions(List<DateTime> sorted, List<int> positions) {
  if (sorted.isEmpty || positions.isEmpty) {
    return sorted;
  }
  final Set<int> indexes = <int>{};
  final int length = sorted.length;
  for (final int position in positions) {
    if (position == _zeroValue) {
      continue;
    }
    final int index = position > _zeroValue
        ? position - _setPositionBase
        : length + position;
    if (index < _zeroValue || index >= length) {
      continue;
    }
    indexes.add(index);
  }
  if (indexes.isEmpty) {
    return const <DateTime>[];
  }
  final List<DateTime> selected = indexes.map((index) => sorted[index]).toList()
    ..sort();
  return selected;
}

List<DateTime> _filterByWeekNumbers(List<DateTime> dates, RecurrenceRule rule) {
  if (dates.isEmpty || !_hasRuleValues(rule.byWeekNumbers)) {
    return dates;
  }
  final CalendarWeekday weekStart = rule.weekStart ?? CalendarWeekday.monday;
  final int year = dates.first.year;
  final DateTime week1Start = _week1StartForYear(
    year: year,
    weekStart: weekStart,
  );
  final int totalWeeks = _totalWeeksInYear(
    year: year,
    weekStart: weekStart,
    week1Start: week1Start,
  );
  final Set<int> allowedWeeks = _resolveWeekNumbers(
    values: rule.byWeekNumbers!,
    totalWeeks: totalWeeks,
  );
  if (allowedWeeks.isEmpty) {
    return const <DateTime>[];
  }
  final List<DateTime> filtered = <DateTime>[];
  for (final DateTime date in dates) {
    final int weekNumber = _weekNumberForDate(
      date: date,
      weekStart: weekStart,
      week1Start: week1Start,
    );
    if (allowedWeeks.contains(weekNumber)) {
      filtered.add(date);
    }
  }
  return filtered;
}

Set<int> _resolveWeekNumbers({
  required List<int> values,
  required int totalWeeks,
}) {
  final Set<int> resolved = <int>{};
  for (final int value in values) {
    if (value == _zeroValue) {
      continue;
    }
    if (value > _zeroValue) {
      if (value <= totalWeeks) {
        resolved.add(value);
      }
      continue;
    }
    final int normalized = totalWeeks + value + _setPositionBase;
    if (normalized >= _setPositionBase && normalized <= totalWeeks) {
      resolved.add(normalized);
    }
  }
  return resolved;
}

DateTime _week1StartForYear({
  required int year,
  required CalendarWeekday weekStart,
}) {
  final DateTime yearStart = DateTime(year, DateTime.january, _firstDayOfYear);
  final DateTime weekStartDate = _startOfWeek(
    date: yearStart,
    weekStart: weekStart,
  );
  final int daysBeforeYearStart = yearStart.difference(weekStartDate).inDays;
  const int daysInWeek = _daysPerWeek;
  final int daysInFirstWeek = daysInWeek - daysBeforeYearStart;
  if (daysInFirstWeek >= _minDaysInFirstWeek) {
    return weekStartDate;
  }
  return weekStartDate.add(_weekDuration);
}

DateTime _startOfWeek({
  required DateTime date,
  required CalendarWeekday weekStart,
}) {
  final int startWeekday = weekStart.isoValue;
  final int delta = (date.weekday - startWeekday + _daysPerWeek) % _daysPerWeek;
  return date.subtract(Duration(days: delta));
}

int _weekNumberForDate({
  required DateTime date,
  required CalendarWeekday weekStart,
  required DateTime week1Start,
}) {
  final DateTime weekStartDate = _startOfWeek(date: date, weekStart: weekStart);
  final int diffDays = weekStartDate.difference(week1Start).inDays;
  final int weekIndex = diffDays ~/ _daysPerWeek;
  return weekIndex + _setPositionBase;
}

int _totalWeeksInYear({
  required int year,
  required CalendarWeekday weekStart,
  required DateTime week1Start,
}) {
  final int lastDay = _daysInMonth(year, DateTime.december);
  final DateTime lastDate = DateTime(year, DateTime.december, lastDay);
  final int lastWeek = _weekNumberForDate(
    date: lastDate,
    weekStart: weekStart,
    week1Start: week1Start,
  );
  return max(lastWeek, _setPositionBase);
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

  var current = normalizedStart;
  var last = normalizedStart;

  while (true) {
    final next = _nextOccurrence(
      current,
      rule,
      normalizedStart,
      upperBound: limit,
    );
    if (next == null) {
      break;
    }
    last = next;
    current = next;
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

DateTime? _addWeekdays(DateTime start, int weekdays, {DateTime? upperBound}) {
  if (weekdays <= 0) {
    return start;
  }
  var normalizedStart = start;
  var remaining = weekdays;
  if (start.weekday == DateTime.saturday || start.weekday == DateTime.sunday) {
    final DateTime? monday = _tryAddDays(
      start,
      _daysPerWeek + 1 - start.weekday,
      upperBound: upperBound,
    );
    if (monday == null) {
      return null;
    }
    normalizedStart = monday;
    remaining -= 1;
    if (remaining == 0) {
      return normalizedStart;
    }
  }
  final int fullWeeks = remaining ~/ DateTime.friday;
  final int remainingWeekdays = remaining % DateTime.friday;
  var calendarDays = fullWeeks * _daysPerWeek + remainingWeekdays;
  if (normalizedStart.weekday + remainingWeekdays > DateTime.friday) {
    calendarDays += 2;
  }
  return _tryAddDays(normalizedStart, calendarDays, upperBound: upperBound);
}

DateTime? _tryAddDays(DateTime start, int days, {DateTime? upperBound}) {
  if (days < 0) {
    return null;
  }
  if (upperBound != null && days > upperBound.difference(start).inDays) {
    return null;
  }
  try {
    final DateTime result = start.add(Duration(days: days));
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
  if (upperBound != null) {
    final int availableDays = upperBound.difference(start).inDays;
    if (weeks > (availableDays - trailingDays) ~/ _daysPerWeek) {
      return null;
    }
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
  final normalizedUpperBound = upperBound == null
      ? null
      : _inTimeBasisOf(upperBound, start);
  if (normalizedUpperBound != null) {
    final int availableMonths =
        (normalizedUpperBound.year - start.year) * _monthsPerYear +
        normalizedUpperBound.month -
        start.month;
    if (months > availableMonths) {
      return null;
    }
  }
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
  final day = min(desiredDay, lastDay);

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

DateTime? _nextWeeklyOccurrence(
  DateTime current,
  RecurrenceRule rule,
  DateTime baseStart, {
  DateTime? upperBound,
}) {
  final List<int> rawWeekdays = _resolveWeeklyDays(rule, baseStart);
  final weekdays =
      rawWeekdays
          .map((day) => day == DateTime.sunday ? DateTime.sunday : day)
          .toList()
        ..sort();

  final currentWeekday = current.weekday == DateTime.sunday
      ? DateTime.sunday
      : current.weekday;
  for (final day in weekdays) {
    if (day > currentWeekday) {
      final delta = day - currentWeekday;
      return _tryAddDays(current, delta, upperBound: upperBound);
    }
  }

  final firstDay = weekdays.first;
  final weeksToAdd = max(1, rule.interval);
  return _tryAddWeeks(
    current,
    weeksToAdd,
    trailingDays: firstDay - currentWeekday,
    upperBound: upperBound,
  );
}

List<int> _resolveWeeklyDays(RecurrenceRule rule, DateTime baseStart) {
  final List<int>? byWeekdays = rule.byWeekdays;
  if (byWeekdays != null && byWeekdays.isNotEmpty) {
    return byWeekdays;
  }
  final List<int>? byDays = _weekdaysFromByDays(rule.byDays);
  if (byDays != null && byDays.isNotEmpty) {
    return byDays;
  }
  return <int>[baseStart.weekday];
}

List<int>? _weekdaysFromByDays(List<RecurrenceWeekday>? byDays) {
  if (byDays == null || byDays.isEmpty) {
    return null;
  }
  final List<int> weekdays = <int>[];
  for (final RecurrenceWeekday day in byDays) {
    if (day.position != null) {
      continue;
    }
    weekdays.add(day.weekday.isoValue);
  }
  return weekdays.isEmpty ? null : weekdays;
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

DateTime? _recurrenceUntilLimit(RecurrenceRule rule) {
  final DateTime? until = rule.until;
  if (until == null) {
    return null;
  }
  if (rule.untilIsDate) {
    return _endOfDay(until);
  }
  return until;
}

DateTime _endOfDay(DateTime date) {
  return DateTime(date.year, date.month, date.day, 23, 59, 59, 999, 999);
}

String baseTaskIdFrom(String taskId) {
  final separatorIndex = taskId.indexOf(_occurrenceSeparator);
  if (separatorIndex == -1) {
    return taskId;
  }
  return taskId.substring(0, separatorIndex);
}

String? occurrenceKeyFrom(String taskId) {
  final separatorIndex = taskId.indexOf(_occurrenceSeparator);
  if (separatorIndex == -1) {
    return null;
  }
  return taskId.substring(separatorIndex + _occurrenceSeparator.length);
}

String _occurrenceKeyFromDateTime(DateTime dateTime) =>
    dateTime.microsecondsSinceEpoch.toString();

DateTime? _dateTimeFromOccurrenceKey(String key) {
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

Set<String> _calendarDateTimeKeys(List<CalendarDateTime> dates) {
  final Set<String> keys = <String>{};
  for (final CalendarDateTime date in dates) {
    keys.add(_occurrenceKeyFromDateTime(date.value));
  }
  return keys;
}

bool _hasRuleValues<T>(List<T>? values) => values != null && values.isNotEmpty;

class _OverrideResolution {
  const _OverrideResolution({required this.isExcluded, required this.override});

  final bool isExcluded;
  final TaskOccurrenceOverride? override;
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
}) {
  final TaskOccurrenceOverride? direct = overrides[occurrenceKey];
  if (direct?.isCancelled == true) {
    return _excludedResolution;
  }

  final bool excludedByDate = exDateKeys.contains(occurrenceKey);
  if (direct == null && excludedByDate) {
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

  Duration? resolvedDuration = merged.duration;
  DateTime? resolvedEndDate = merged.endDate;
  if (direct?.duration == null && direct?.endDate == null && range != null) {
    final Duration? rangeDuration = _rangeDurationForOverride(
      range.override,
      range.originalStart,
    );
    if (rangeDuration != null) {
      resolvedDuration = rangeDuration;
      resolvedEndDate = null;
    }
  }

  return _OverrideResolution(
    isExcluded: false,
    override: merged.copyWith(
      scheduledTime: resolvedScheduledTime,
      duration: resolvedDuration,
      endDate: resolvedEndDate,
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
    duration: override.duration ?? base.duration,
    endDate: override.endDate ?? base.endDate,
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
