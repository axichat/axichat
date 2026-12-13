// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const String _recurrenceLabelSpacer = ' ';
const String _recurrenceValueSeparator = ', ';
const String _recurrenceValuePadChar = '0';
const String _recurrenceEveryKey = 'every';
const String _recurrenceNumberSplitPattern = r'[,\s]+';

const int _recurrenceMonthMin = 1;
const int _recurrenceMonthMax = 12;
const int _recurrenceMonthDayMax = 31;
const int _recurrenceYearDayMax = 366;
const int _recurrenceWeekNumberMax = 53;
const int _recurrenceSetPositionMax = 366;
const int _recurrenceOrdinalMax = 53;
const int _recurrenceOrdinalEveryValue = 0;
const int _recurrenceHourMax = 23;
const int _recurrenceMinuteMax = 59;
const int _recurrenceSecondMax = 59;
const double _recurrenceCompactRadius = 10;
const double _recurrenceIconTinySize = 14;
const double _recurrenceIconSmallSize = 16;
const double _recurrenceLabelLetterSpacing = 0.4;

const List<CalendarWeekday> _orderedWeekdays = <CalendarWeekday>[
  CalendarWeekday.monday,
  CalendarWeekday.tuesday,
  CalendarWeekday.wednesday,
  CalendarWeekday.thursday,
  CalendarWeekday.friday,
  CalendarWeekday.saturday,
  CalendarWeekday.sunday,
];

class _MonthOption {
  const _MonthOption({required this.value});

  final int value;
}

const List<_MonthOption> _monthOptions = <_MonthOption>[
  _MonthOption(value: 1),
  _MonthOption(value: 2),
  _MonthOption(value: 3),
  _MonthOption(value: 4),
  _MonthOption(value: 5),
  _MonthOption(value: 6),
  _MonthOption(value: 7),
  _MonthOption(value: 8),
  _MonthOption(value: 9),
  _MonthOption(value: 10),
  _MonthOption(value: 11),
  _MonthOption(value: 12),
];

class _OrdinalOption {
  const _OrdinalOption({required this.position});

  final int? position;
}

const List<_OrdinalOption> _ordinalOptions = <_OrdinalOption>[
  _OrdinalOption(position: null),
  _OrdinalOption(position: 1),
  _OrdinalOption(position: 2),
  _OrdinalOption(position: 3),
  _OrdinalOption(position: 4),
  _OrdinalOption(position: 5),
  _OrdinalOption(position: -1),
  _OrdinalOption(position: -2),
  _OrdinalOption(position: -3),
  _OrdinalOption(position: -4),
  _OrdinalOption(position: -5),
];

extension CalendarWeekdayLabelX on CalendarWeekday {
  DateTime get sampleDate => switch (this) {
    CalendarWeekday.monday => DateTime(2024),
    CalendarWeekday.tuesday => DateTime(2024, 1, 2),
    CalendarWeekday.wednesday => DateTime(2024, 1, 3),
    CalendarWeekday.thursday => DateTime(2024, 1, 4),
    CalendarWeekday.friday => DateTime(2024, 1, 5),
    CalendarWeekday.saturday => DateTime(2024, 1, 6),
    CalendarWeekday.sunday => DateTime(2024, 1, 7),
  };
}

String _monthLabel(AppLocalizations l10n, int month) {
  return DateFormat.MMM(l10n.localeName).format(DateTime(2024, month));
}

String _weekdayNarrowLabel(AppLocalizations l10n, int weekday) {
  final date = _orderedWeekdays[weekday - DateTime.monday].sampleDate;
  return DateFormat('EEEEE', l10n.localeName).format(date);
}

String _weekdayShortLabel(AppLocalizations l10n, CalendarWeekday weekday) {
  return DateFormat.E(l10n.localeName).format(weekday.sampleDate);
}

String _weekdayLongLabel(AppLocalizations l10n, CalendarWeekday weekday) {
  return DateFormat.EEEE(l10n.localeName).format(weekday.sampleDate);
}

String _ordinalLabelForPosition(AppLocalizations l10n, int? position) =>
    switch (position) {
      null => l10n.calendarRecurrenceOrdinalEvery,
      1 => l10n.calendarRecurrenceOrdinalFirst,
      2 => l10n.calendarRecurrenceOrdinalSecond,
      3 => l10n.calendarRecurrenceOrdinalThird,
      4 => l10n.calendarRecurrenceOrdinalFourth,
      5 => l10n.calendarRecurrenceOrdinalFifth,
      -1 => l10n.calendarRecurrenceOrdinalLast,
      -2 => l10n.calendarRecurrenceOrdinalSecondLast,
      -3 => l10n.calendarRecurrenceOrdinalThirdLast,
      -4 => l10n.calendarRecurrenceOrdinalFourthLast,
      -5 => l10n.calendarRecurrenceOrdinalFifthLast,
      _ => position.toString(),
    };

extension RecurrenceFrequencyX on RecurrenceFrequency {
  bool get isNone => this == RecurrenceFrequency.none;

  bool get isWeekly => this == RecurrenceFrequency.weekly;

  bool get isMonthly => this == RecurrenceFrequency.monthly;

  bool get isYearly => this == RecurrenceFrequency.yearly;

  bool get isMonthlyOrYearly => isMonthly || isYearly;
}

enum RecurrenceLimitMode { never, until, count }

extension RecurrenceLimitModeX on RecurrenceLimitMode {
  bool get isUntil => this == RecurrenceLimitMode.until;

  bool get isCount => this == RecurrenceLimitMode.count;
}

class RecurrenceFormValue {
  const RecurrenceFormValue({
    this.frequency = RecurrenceFrequency.none,
    this.interval = 1,
    Set<int>? weekdays,
    this.until,
    this.untilIsDate = false,
    this.count,
    this.limitMode = RecurrenceLimitMode.never,
    List<RecurrenceWeekday>? byDays,
    List<int>? byMonthDays,
    List<int>? byYearDays,
    List<int>? byWeekNumbers,
    List<int>? byMonths,
    List<int>? bySetPositions,
    List<CalendarDateTime>? rDates,
    List<CalendarDateTime>? exDates,
    List<int>? byHours,
    List<int>? byMinutes,
    List<int>? bySeconds,
    this.weekStart,
    List<CalendarRawProperty>? rawProperties,
  }) : weekdays = weekdays ?? const <int>{},
       byDays = byDays ?? const <RecurrenceWeekday>[],
       byMonthDays = byMonthDays ?? const <int>[],
       byYearDays = byYearDays ?? const <int>[],
       byWeekNumbers = byWeekNumbers ?? const <int>[],
       byMonths = byMonths ?? const <int>[],
       bySetPositions = bySetPositions ?? const <int>[],
       rDates = rDates ?? const <CalendarDateTime>[],
       exDates = exDates ?? const <CalendarDateTime>[],
       byHours = byHours ?? const <int>[],
       byMinutes = byMinutes ?? const <int>[],
       bySeconds = bySeconds ?? const <int>[],
       rawProperties = rawProperties ?? const <CalendarRawProperty>[],
       _sourceRule = null;

  RecurrenceFormValue._fromSource(RecurrenceFormValue value, this._sourceRule)
    : frequency = value.frequency,
      interval = value.interval,
      weekdays = value.weekdays,
      until = value.until,
      untilIsDate = value.untilIsDate,
      count = value.count,
      limitMode = value.limitMode,
      byDays = value.byDays,
      byMonthDays = value.byMonthDays,
      byYearDays = value.byYearDays,
      byWeekNumbers = value.byWeekNumbers,
      byMonths = value.byMonths,
      bySetPositions = value.bySetPositions,
      rDates = value.rDates,
      exDates = value.exDates,
      byHours = value.byHours,
      byMinutes = value.byMinutes,
      bySeconds = value.bySeconds,
      weekStart = value.weekStart,
      rawProperties = value.rawProperties;

  factory RecurrenceFormValue.fromRule(RecurrenceRule? rule) {
    if (rule == null) {
      return const RecurrenceFormValue();
    }

    final List<RecurrenceWeekday> ruleByDays = List<RecurrenceWeekday>.from(
      rule.byDays ?? const <RecurrenceWeekday>[],
    );
    final Set<int> derivedWeekdays = _weekdaySetFromRule(rule, ruleByDays);
    final List<RecurrenceWeekday> advancedByDays = _advancedByDaysForFrequency(
      rule.frequency,
      ruleByDays,
    );

    final RecurrenceFormValue value = RecurrenceFormValue(
      frequency: rule.frequency,
      interval: rule.interval,
      weekdays: derivedWeekdays,
      until: rule.count != null ? null : rule.until,
      untilIsDate: rule.untilIsDate,
      count: rule.count,
      limitMode: rule.count != null
          ? RecurrenceLimitMode.count
          : rule.until == null
          ? RecurrenceLimitMode.never
          : RecurrenceLimitMode.until,
      byDays: advancedByDays,
      byMonthDays: List<int>.from(rule.byMonthDays ?? const <int>[]),
      byYearDays: List<int>.from(rule.byYearDays ?? const <int>[]),
      byWeekNumbers: List<int>.from(rule.byWeekNumbers ?? const <int>[]),
      byMonths: List<int>.from(rule.byMonths ?? const <int>[]),
      bySetPositions: List<int>.from(rule.bySetPositions ?? const <int>[]),
      rDates: List<CalendarDateTime>.from(rule.rDates),
      exDates: List<CalendarDateTime>.from(rule.exDates),
      byHours: List<int>.from(rule.byHours ?? const <int>[]),
      byMinutes: List<int>.from(rule.byMinutes ?? const <int>[]),
      bySeconds: List<int>.from(rule.bySeconds ?? const <int>[]),
      weekStart: rule.weekStart,
      rawProperties: List<CalendarRawProperty>.from(rule.rawProperties),
    );
    return RecurrenceFormValue._fromSource(value, rule);
  }

  final RecurrenceFrequency frequency;
  final int interval;
  final Set<int> weekdays;
  final DateTime? until;
  final bool untilIsDate;
  final int? count;
  final RecurrenceLimitMode limitMode;
  final List<RecurrenceWeekday> byDays;
  final List<int> byMonthDays;
  final List<int> byYearDays;
  final List<int> byWeekNumbers;
  final List<int> byMonths;
  final List<int> bySetPositions;
  final List<CalendarDateTime> rDates;
  final List<CalendarDateTime> exDates;
  final List<int> byHours;
  final List<int> byMinutes;
  final List<int> bySeconds;
  final CalendarWeekday? weekStart;
  final List<CalendarRawProperty> rawProperties;
  final RecurrenceRule? _sourceRule;

  bool get isActive => !frequency.isNone;

  static bool isValidIntervalInput(String text, int currentInterval) =>
      _parsePositiveRecurrenceInteger(text) != null ||
      text == currentInterval.toString();

  bool isValidCountInput(String text) =>
      _parsePositiveRecurrenceInteger(text) != null ||
      count == _sourceRule?.count && text == _sourceRule?.count?.toString();

  RecurrenceLimitMode get resolvedLimitMode {
    if (limitMode.isUntil) {
      return RecurrenceLimitMode.until;
    }
    if (limitMode.isCount) {
      return RecurrenceLimitMode.count;
    }
    if (until != null) {
      return RecurrenceLimitMode.until;
    }
    if (count != null) {
      return RecurrenceLimitMode.count;
    }
    return RecurrenceLimitMode.never;
  }

  bool get hasAdvancedData =>
      byDays.isNotEmpty ||
      byMonthDays.isNotEmpty ||
      byYearDays.isNotEmpty ||
      byWeekNumbers.isNotEmpty ||
      byMonths.isNotEmpty ||
      bySetPositions.isNotEmpty ||
      rDates.isNotEmpty ||
      exDates.isNotEmpty ||
      byHours.isNotEmpty ||
      byMinutes.isNotEmpty ||
      bySeconds.isNotEmpty ||
      weekStart != null ||
      rawProperties.isNotEmpty;

  RecurrenceFormValue normalizeLimitFields() {
    if (!isActive) {
      return this;
    }
    switch (resolvedLimitMode) {
      case RecurrenceLimitMode.never:
        if (until == null && count == null) {
          return this;
        }
        return copyWith(clearUntil: true, clearCount: true);
      case RecurrenceLimitMode.until:
        if (count == null) {
          return this;
        }
        return copyWith(clearCount: true);
      case RecurrenceLimitMode.count:
        if (until == null) {
          return this;
        }
        return copyWith(clearUntil: true);
    }
  }

  RecurrenceFormValue copyWith({
    RecurrenceFrequency? frequency,
    int? interval,
    Set<int>? weekdays,
    DateTime? until,
    bool clearUntil = false,
    bool? untilIsDate,
    int? count,
    bool clearCount = false,
    RecurrenceLimitMode? limitMode,
    List<RecurrenceWeekday>? byDays,
    List<int>? byMonthDays,
    List<int>? byYearDays,
    List<int>? byWeekNumbers,
    List<int>? byMonths,
    List<int>? bySetPositions,
    List<CalendarDateTime>? rDates,
    List<CalendarDateTime>? exDates,
    List<int>? byHours,
    List<int>? byMinutes,
    List<int>? bySeconds,
    CalendarWeekday? weekStart,
    bool clearWeekStart = false,
    List<CalendarRawProperty>? rawProperties,
  }) {
    final next = RecurrenceFormValue(
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      weekdays: weekdays ?? this.weekdays,
      until: clearUntil ? null : until ?? this.until,
      untilIsDate: untilIsDate ?? this.untilIsDate,
      count: clearCount ? null : count ?? this.count,
      limitMode: limitMode ?? this.limitMode,
      byDays: byDays ?? this.byDays,
      byMonthDays: byMonthDays ?? this.byMonthDays,
      byYearDays: byYearDays ?? this.byYearDays,
      byWeekNumbers: byWeekNumbers ?? this.byWeekNumbers,
      byMonths: byMonths ?? this.byMonths,
      bySetPositions: bySetPositions ?? this.bySetPositions,
      rDates: rDates ?? this.rDates,
      exDates: exDates ?? this.exDates,
      byHours: byHours ?? this.byHours,
      byMinutes: byMinutes ?? this.byMinutes,
      bySeconds: bySeconds ?? this.bySeconds,
      weekStart: clearWeekStart ? null : weekStart ?? this.weekStart,
      rawProperties: rawProperties ?? this.rawProperties,
    );
    return _sourceRule == null
        ? next
        : RecurrenceFormValue._fromSource(next, _sourceRule);
  }

  RecurrenceRule? toRule({
    required DateTime start,
    String? recurrenceTimeZone,
  }) {
    final RecurrenceFormValue normalized = normalizeLimitFields();
    final RecurrenceRule? sourceRule = normalized._sourceRule;
    final sourceValue = sourceRule == null
        ? null
        : RecurrenceFormValue.fromRule(sourceRule);

    List<CalendarDateTime> authoredDates(
      List<CalendarDateTime> dates,
      List<CalendarDateTime>? retained,
    ) {
      if (recurrenceTimeZone == null) return dates;
      return [
        for (final date in dates)
          if (date.isAllDay || retained?.contains(date) == true)
            date
          else
            CalendarDateTime(
              value: date.value.copyWith(isUtc: true),
              tzid: recurrenceTimeZone == 'UTC' ? null : recurrenceTimeZone,
            ),
      ];
    }

    final RecurrenceLimitMode limitMode = normalized.resolvedLimitMode;
    final DateTime? effectiveUntil = limitMode.isUntil
        ? normalized.until
        : null;
    final int? effectiveCount = limitMode.isCount ? normalized.count : null;
    final List<RecurrenceWeekday> normalizedByDays = _normalizeByDays(
      normalized.byDays,
    );
    final List<int> normalizedByMonths = _normalizeNumericList(
      normalized.byMonths,
      min: _recurrenceMonthMin,
      max: _recurrenceMonthMax,
      allowNegative: false,
    );
    final List<int> normalizedByMonthDays = _normalizeNumericList(
      normalized.byMonthDays,
      min: _recurrenceMonthMin,
      max: _recurrenceMonthDayMax,
      allowNegative: true,
    );
    final List<int> normalizedByYearDays = _normalizeNumericList(
      normalized.byYearDays,
      min: _recurrenceMonthMin,
      max: _recurrenceYearDayMax,
      allowNegative: true,
    );
    final List<int> normalizedByWeekNumbers = _normalizeNumericList(
      normalized.byWeekNumbers,
      min: _recurrenceMonthMin,
      max: _recurrenceWeekNumberMax,
      allowNegative: true,
    );
    final List<int> normalizedBySetPositions = _normalizeNumericList(
      normalized.bySetPositions,
      min: _recurrenceMonthMin,
      max: _recurrenceSetPositionMax,
      allowNegative: true,
    );
    final List<CalendarDateTime> normalizedRDates = _normalizeDateTimes(
      normalized.rDates,
    );
    final List<CalendarDateTime> normalizedExDates = _normalizeDateTimes(
      normalized.exDates,
    );
    final List<int> normalizedByHours = _normalizeNumericList(
      normalized.byHours,
      min: 0,
      max: _recurrenceHourMax,
      allowNegative: false,
      allowZero: true,
    );
    final List<int> normalizedByMinutes = _normalizeNumericList(
      normalized.byMinutes,
      min: 0,
      max: _recurrenceMinuteMax,
      allowNegative: false,
      allowZero: true,
    );
    final List<int> normalizedBySeconds = _normalizeNumericList(
      normalized.bySeconds,
      min: 0,
      max: _recurrenceSecondMax,
      allowNegative: false,
      allowZero: true,
    );

    List<RecurrenceWeekday>? resolvedByDays;
    List<int>? resolvedByWeekdays;
    if (normalized.frequency.isWeekly) {
      final List<RecurrenceWeekday> mergedByDays = _mergeWeekdaysIntoByDays(
        normalizedByDays,
        normalized.weekdays,
      );
      if (mergedByDays.isNotEmpty) {
        resolvedByDays = mergedByDays;
      } else {
        final List<int> normalizedWeekdays = _normalizeWeekdayList(
          normalized.weekdays,
        );
        resolvedByWeekdays = normalizedWeekdays.isEmpty
            ? _normalizeWeekdayList(<int>[start.weekday])
            : normalizedWeekdays;
      }
    } else if (normalizedByDays.isNotEmpty) {
      resolvedByDays = normalizedByDays;
    }

    RecurrenceRule buildRule({
      required RecurrenceFrequency frequency,
      List<int>? byWeekdays,
      List<RecurrenceWeekday>? byDays,
    }) {
      final bool preserveWeekdays =
          sourceValue != null &&
          normalized.frequency == sourceValue.frequency &&
          setEquals(normalized.weekdays, sourceValue.weekdays) &&
          listEquals(normalized.byDays, sourceValue.byDays);
      final bool preserveLimit =
          sourceValue != null &&
          normalized.resolvedLimitMode == sourceValue.resolvedLimitMode &&
          normalized.until == sourceValue.until &&
          normalized.untilIsDate == sourceValue.untilIsDate &&
          normalized.count == sourceValue.count;
      return RecurrenceRule(
        frequency: frequency,
        interval: normalized.interval,
        byWeekdays: preserveWeekdays ? sourceRule!.byWeekdays : byWeekdays,
        until: preserveLimit ? sourceRule!.until : effectiveUntil,
        untilIsDate: preserveLimit
            ? sourceRule!.untilIsDate
            : effectiveUntil != null && normalized.untilIsDate,
        count: preserveLimit ? sourceRule!.count : effectiveCount,
        bySeconds:
            sourceValue != null &&
                listEquals(normalized.bySeconds, sourceValue.bySeconds)
            ? sourceRule!.bySeconds
            : normalizedBySeconds.isEmpty
            ? null
            : normalizedBySeconds,
        byMinutes:
            sourceValue != null &&
                listEquals(normalized.byMinutes, sourceValue.byMinutes)
            ? sourceRule!.byMinutes
            : normalizedByMinutes.isEmpty
            ? null
            : normalizedByMinutes,
        byHours:
            sourceValue != null &&
                listEquals(normalized.byHours, sourceValue.byHours)
            ? sourceRule!.byHours
            : normalizedByHours.isEmpty
            ? null
            : normalizedByHours,
        byDays: preserveWeekdays ? sourceRule!.byDays : byDays,
        byMonthDays:
            sourceValue != null &&
                listEquals(normalized.byMonthDays, sourceValue.byMonthDays)
            ? sourceRule!.byMonthDays
            : normalizedByMonthDays.isEmpty
            ? null
            : normalizedByMonthDays,
        byYearDays:
            sourceValue != null &&
                listEquals(normalized.byYearDays, sourceValue.byYearDays)
            ? sourceRule!.byYearDays
            : normalizedByYearDays.isEmpty
            ? null
            : normalizedByYearDays,
        byWeekNumbers:
            sourceValue != null &&
                listEquals(normalized.byWeekNumbers, sourceValue.byWeekNumbers)
            ? sourceRule!.byWeekNumbers
            : normalizedByWeekNumbers.isEmpty
            ? null
            : normalizedByWeekNumbers,
        byMonths:
            sourceValue != null &&
                listEquals(normalized.byMonths, sourceValue.byMonths)
            ? sourceRule!.byMonths
            : normalizedByMonths.isEmpty
            ? null
            : normalizedByMonths,
        bySetPositions:
            sourceValue != null &&
                listEquals(
                  normalized.bySetPositions,
                  sourceValue.bySetPositions,
                )
            ? sourceRule!.bySetPositions
            : normalizedBySetPositions.isEmpty
            ? null
            : normalizedBySetPositions,
        rDates:
            sourceValue != null &&
                listEquals(normalized.rDates, sourceValue.rDates)
            ? sourceRule!.rDates
            : authoredDates(normalizedRDates, sourceRule?.rDates),
        exDates:
            sourceValue != null &&
                listEquals(normalized.exDates, sourceValue.exDates)
            ? sourceRule!.exDates
            : authoredDates(normalizedExDates, sourceRule?.exDates),
        weekStart: normalized.weekStart,
        rawProperties: normalized.rawProperties,
      );
    }

    switch (normalized.frequency) {
      case RecurrenceFrequency.none:
        return normalized.hasAdvancedData ||
                sourceRule?.frequency.isNone == true
            ? buildRule(frequency: RecurrenceFrequency.none)
            : null;
      case RecurrenceFrequency.daily:
        return buildRule(frequency: RecurrenceFrequency.daily);
      case RecurrenceFrequency.weekdays:
        return buildRule(
          frequency: RecurrenceFrequency.weekdays,
          byWeekdays: _normalizeWeekdayList(const <int>[
            DateTime.monday,
            DateTime.tuesday,
            DateTime.wednesday,
            DateTime.thursday,
            DateTime.friday,
          ]),
        );
      case RecurrenceFrequency.weekly:
        return buildRule(
          frequency: RecurrenceFrequency.weekly,
          byWeekdays: resolvedByWeekdays,
          byDays: resolvedByDays,
        );
      case RecurrenceFrequency.monthly:
        return buildRule(
          frequency: RecurrenceFrequency.monthly,
          byDays: resolvedByDays,
        );
      case RecurrenceFrequency.yearly:
        return buildRule(
          frequency: RecurrenceFrequency.yearly,
          byDays: resolvedByDays,
        );
    }
  }
}

Set<int> _weekdaySetFromRule(
  RecurrenceRule rule,
  List<RecurrenceWeekday> byDays,
) {
  final List<int>? byWeekdays = rule.byWeekdays;
  if (byWeekdays != null && byWeekdays.isNotEmpty) {
    return Set<int>.from(byWeekdays);
  }
  final Set<int> derived = <int>{};
  for (final RecurrenceWeekday entry in byDays) {
    if (entry.position != null) {
      continue;
    }
    derived.add(entry.weekday.isoValue);
  }
  return derived;
}

List<RecurrenceWeekday> _advancedByDaysForFrequency(
  RecurrenceFrequency frequency,
  List<RecurrenceWeekday> byDays,
) {
  if (byDays.isEmpty) {
    return const <RecurrenceWeekday>[];
  }
  if (frequency.isWeekly) {
    final List<RecurrenceWeekday> advanced = byDays
        .where((entry) => entry.position != null)
        .toList(growable: false);
    return advanced;
  }
  return List<RecurrenceWeekday>.from(byDays);
}

List<RecurrenceWeekday> _mergeWeekdaysIntoByDays(
  List<RecurrenceWeekday> byDays,
  Set<int> weekdays,
) {
  if (byDays.isEmpty) {
    return const <RecurrenceWeekday>[];
  }
  final List<RecurrenceWeekday> merged = <RecurrenceWeekday>[...byDays];
  final Set<String> seen = <String>{};
  for (final RecurrenceWeekday entry in merged) {
    final int? position = _normalizeOrdinal(entry.position);
    final String key =
        '${entry.weekday.icsValue}:${position ?? _recurrenceEveryKey}';
    seen.add(key);
  }
  for (final int weekday in weekdays) {
    final CalendarWeekday normalized = CalendarWeekday.fromIsoValue(weekday);
    final String key = '${normalized.icsValue}:$_recurrenceEveryKey';
    if (!seen.add(key)) {
      continue;
    }
    merged.add(RecurrenceWeekday(weekday: normalized));
  }
  return _normalizeByDays(merged);
}

int? _normalizeOrdinal(int? value) {
  if (value == null || value == 0) {
    return null;
  }
  if (value.abs() > _recurrenceOrdinalMax) {
    return null;
  }
  return value;
}

List<RecurrenceWeekday> _normalizeByDays(List<RecurrenceWeekday> values) {
  if (values.isEmpty) {
    return const <RecurrenceWeekday>[];
  }
  final Map<String, RecurrenceWeekday> unique = <String, RecurrenceWeekday>{};
  for (final RecurrenceWeekday entry in values) {
    final int? position = _normalizeOrdinal(entry.position);
    final String key =
        '${entry.weekday.icsValue}:${position ?? _recurrenceEveryKey}';
    unique[key] = RecurrenceWeekday(weekday: entry.weekday, position: position);
  }
  final List<RecurrenceWeekday> normalized = unique.values.toList();
  normalized.sort((a, b) {
    final int positionA = a.position ?? 0;
    final int positionB = b.position ?? 0;
    if (positionA != positionB) {
      return positionA.compareTo(positionB);
    }
    return a.weekday.isoValue.compareTo(b.weekday.isoValue);
  });
  return normalized;
}

List<int> _normalizeNumericList(
  List<int> values, {
  required int min,
  required int max,
  required bool allowNegative,
  bool allowZero = false,
}) {
  if (values.isEmpty) {
    return const <int>[];
  }
  final Set<int> unique = <int>{};
  for (final int value in values) {
    if (value == 0 && !allowZero) {
      continue;
    }
    if (!allowNegative && value < 0) {
      continue;
    }
    final int absValue = value.abs();
    if (absValue < min || absValue > max) {
      continue;
    }
    unique.add(value);
  }
  final List<int> normalized = unique.toList()..sort();
  return normalized;
}

List<int> _normalizeWeekdayList(Iterable<int> values) {
  final Set<int> unique = <int>{};
  for (final int value in values) {
    if (value < DateTime.monday || value > DateTime.sunday) {
      continue;
    }
    unique.add(value);
  }
  final List<int> normalized = unique.toList()..sort();
  return normalized;
}

List<CalendarDateTime> _normalizeDateTimes(List<CalendarDateTime> values) {
  if (values.isEmpty) {
    return const <CalendarDateTime>[];
  }
  final Map<int, CalendarDateTime> unique = <int, CalendarDateTime>{};
  for (final CalendarDateTime entry in values) {
    unique[entry.value.microsecondsSinceEpoch] = entry;
  }
  final List<CalendarDateTime> normalized = unique.values.toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  return normalized;
}

class RecurrenceEditor extends StatefulWidget {
  const RecurrenceEditor({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.fallbackWeekday,
    this.referenceStart,
    this.chipSpacing = 6,
    this.chipRunSpacing = 6,
    this.weekdaySpacing = 10,
    this.advancedSectionSpacing = 12,
    this.endSpacing = 14,
    this.fieldGap = 12,
    this.showAdvancedToggle = true,
    this.forceAdvanced = false,
    this.chipPadding,
    this.weekdayChipPadding,
    this.intervalSelectWidth = calendarCompactDayColumnWidth,
    this.intervalController,
    this.countController,
    this.autovalidateMode = AutovalidateMode.onUserInteraction,
  });

  final RecurrenceFormValue value;
  final ValueChanged<RecurrenceFormValue> onChanged;
  final bool enabled;
  final int? fallbackWeekday;
  final DateTime? referenceStart;
  final double chipSpacing;
  final double chipRunSpacing;
  final double weekdaySpacing;
  final double advancedSectionSpacing;
  final double endSpacing;
  final double fieldGap;
  final bool showAdvancedToggle;
  final bool forceAdvanced;
  final EdgeInsets? chipPadding;
  final EdgeInsets? weekdayChipPadding;
  final double intervalSelectWidth;
  final TextEditingController? intervalController;
  final TextEditingController? countController;
  final AutovalidateMode autovalidateMode;

  @override
  State<RecurrenceEditor> createState() => _RecurrenceEditorState();
}

class _RecurrenceEditorState extends State<RecurrenceEditor> {
  final FocusNode _countFocusNode = FocusNode();
  late TextEditingController _countController;

  RecurrenceFormValue get value => widget.value;

  @override
  void initState() {
    super.initState();
    _countController =
        widget.countController ??
        TextEditingController(text: value.count?.toString() ?? '');
  }

  @override
  void didUpdateWidget(covariant RecurrenceEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.countController != widget.countController) {
      if (oldWidget.countController == null) {
        _countController.dispose();
      }
      _countController =
          widget.countController ??
          TextEditingController(text: value.count?.toString() ?? '');
    }
    if (!_countFocusNode.hasFocus &&
        oldWidget.value.count != widget.value.count &&
        _countController.text != (widget.value.count?.toString() ?? '')) {
      _countController.text = widget.value.count?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    if (widget.countController == null) {
      _countController.dispose();
    }
    _countFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = widget.enabled;
    final selectedFrequency = value.frequency;
    final clock = CalendarDateInputClock.of(context);
    final DateTime? referenceStart = widget.referenceStart;
    final bool showAdvancedToggle = widget.showAdvancedToggle;
    final bool forceAdvanced = widget.forceAdvanced;
    final bool hasAdvancedData = value.hasAdvancedData;
    final EdgeInsets resolvedChipPadding =
        widget.chipPadding ??
        EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        );
    final EdgeInsets resolvedWeekdayChipPadding =
        widget.weekdayChipPadding ??
        EdgeInsets.symmetric(
          horizontal: context.spacing.s,
          vertical: context.spacing.xs,
        );
    final children = <Widget>[
      Wrap(
        spacing: widget.chipSpacing,
        runSpacing: widget.chipRunSpacing,
        children: RecurrenceFrequency.values
            .map(
              (freq) => _RecurrenceFrequencyChip(
                isSelected: selectedFrequency == freq,
                enabled: enabled,
                padding: resolvedChipPadding,
                label: _frequencyLabel(l10n, freq),
                onPressed: enabled
                    ? () =>
                          widget.onChanged(_normalizedForFrequency(freq, clock))
                    : null,
              ),
            )
            .toList(),
      ),
    ];

    if (selectedFrequency.isWeekly) {
      children
        ..add(SizedBox(height: widget.weekdaySpacing))
        ..add(
          _RecurrenceWeekdaySelector(
            enabled: enabled,
            padding: resolvedWeekdayChipPadding,
            selectedWeekdays: value.weekdays,
            onWeekdayToggled: _toggleWeekday,
          ),
        );
    }

    if (!selectedFrequency.isNone) {
      children
        ..add(SizedBox(height: widget.advancedSectionSpacing))
        ..add(
          _RecurrenceIntervalRow(
            controller: widget.intervalController,
            autovalidateMode: widget.autovalidateMode,
            enabled: enabled,
            currentInterval: value.interval,
            intervalWidth: widget.intervalSelectWidth,
            fieldGap: widget.fieldGap,
            unitLabel: _intervalUnitLabel(l10n, value.frequency),
            onIntervalChanged: (newValue) =>
                widget.onChanged(value.copyWith(interval: newValue)),
          ),
        )
        ..add(SizedBox(height: widget.endSpacing))
        ..add(
          _RecurrenceEndControls(
            autovalidateMode: widget.autovalidateMode,
            enabled: enabled,
            value: value,
            referenceStart: referenceStart,
            countController: _countController,
            countFocusNode: _countFocusNode,
            onModeChanged: (mode) {
              if (!enabled) {
                return;
              }
              switch (mode) {
                case _RecurrenceEndMode.never:
                  widget.onChanged(
                    value.copyWith(
                      clearCount: true,
                      clearUntil: true,
                      limitMode: RecurrenceLimitMode.never,
                    ),
                  );
                  break;
                case _RecurrenceEndMode.until:
                  final DateTime initial =
                      value.until ??
                      _deriveUntilForCount(
                        start: referenceStart,
                        value: value,
                        mode: _RecurrenceEndMode.count,
                      ) ??
                      referenceStart ??
                      clock.display(DateTime.now());
                  widget.onChanged(
                    value.copyWith(
                      until: DateTime(initial.year, initial.month, initial.day),
                      untilIsDate: true,
                      clearCount: true,
                      limitMode: RecurrenceLimitMode.until,
                    ),
                  );
                  break;
                case _RecurrenceEndMode.count:
                  final int count =
                      value.count ??
                      _deriveCountForUntil(
                        start: referenceStart,
                        value: value,
                        mode: _RecurrenceEndMode.until,
                      ) ??
                      1;
                  widget.onChanged(
                    value.copyWith(
                      count: count,
                      clearUntil: true,
                      limitMode: RecurrenceLimitMode.count,
                    ),
                  );
                  break;
              }
            },
            onUntilChanged: (selected) {
              widget.onChanged(
                value.copyWith(
                  until: selected == null
                      ? null
                      : DateTime(selected.year, selected.month, selected.day),
                  untilIsDate: selected != null,
                  clearCount: true,
                  limitMode: selected == null
                      ? RecurrenceLimitMode.never
                      : RecurrenceLimitMode.until,
                ),
              );
            },
            onCountChanged: (text) {
              final parsed = _parsePositiveRecurrenceInteger(text);
              if (parsed == null || parsed <= 0) {
                widget.onChanged(
                  value.copyWith(
                    clearCount: true,
                    clearUntil: true,
                    limitMode: RecurrenceLimitMode.count,
                  ),
                );
                return;
              }
              widget.onChanged(
                value.copyWith(
                  count: parsed,
                  clearUntil: true,
                  limitMode: RecurrenceLimitMode.count,
                ),
              );
            },
          ),
        );
    }

    if (!selectedFrequency.isNone && (showAdvancedToggle || forceAdvanced)) {
      children
        ..add(SizedBox(height: widget.advancedSectionSpacing))
        ..add(
          _RecurrenceAdvancedToggle(
            hasAdvancedData: hasAdvancedData,
            onPressed: enabled ? () => _openAdvancedRules(context) : null,
          ),
        );
      if (hasAdvancedData) {
        children
          ..add(SizedBox(height: context.spacing.xxs))
          ..add(const _RecurrenceAdvancedSummary());
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Future<void> _openAdvancedRules(BuildContext context) async {
    var sheetValue = value;
    final BuildContext modalContext = context.calendarModalContext;
    await showAdaptiveBottomSheet<void>(
      context: modalContext,
      isScrollControlled: true,
      useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
      preferDialogOnMobile: true,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return AxiSheetScaffold.sections(
              header: AxiSheetHeader(
                title: Text(context.l10n.calendarRecurrenceAdvancedRulesLabel),
                onClose: () => Navigator.of(sheetContext).maybePop(),
              ),
              sections: [
                AxiSheetSection(
                  child: _RecurrenceAdvancedFields(
                    enabled: widget.enabled,
                    referenceStart: widget.referenceStart,
                    value: sheetValue,
                    onChanged: (next) {
                      setSheetState(() => sheetValue = next);
                      widget.onChanged(next);
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  RecurrenceFormValue _normalizedForFrequency(
    RecurrenceFrequency frequency,
    DisplayTimeZone clock,
  ) {
    var result = value.copyWith(frequency: frequency, interval: 1);

    if (frequency.isNone) {
      result = result.copyWith(
        clearCount: true,
        clearUntil: true,
        limitMode: RecurrenceLimitMode.never,
        weekdays: const <int>{},
        byDays: const <RecurrenceWeekday>[],
        byMonthDays: const <int>[],
        byYearDays: const <int>[],
        byWeekNumbers: const <int>[],
        byMonths: const <int>[],
        bySetPositions: const <int>[],
        rDates: const <CalendarDateTime>[],
        exDates: const <CalendarDateTime>[],
        byHours: const <int>[],
        byMinutes: const <int>[],
        bySeconds: const <int>[],
        clearWeekStart: true,
        rawProperties: const <CalendarRawProperty>[],
      );
    }

    if (frequency.isWeekly) {
      if (result.weekdays.isEmpty) {
        final fallback =
            widget.fallbackWeekday ?? clock.display(DateTime.now()).weekday;
        result = result.copyWith(weekdays: {fallback});
      }
    } else {
      result = result.copyWith(weekdays: const <int>{});
    }

    return result;
  }

  void _toggleWeekday(int weekday) {
    final current = value.weekdays;
    final updated = current.contains(weekday)
        ? (current.length == 1
              ? current
              : (Set<int>.from(current)..remove(weekday)))
        : (Set<int>.from(current)..add(weekday));

    widget.onChanged(value.copyWith(weekdays: updated));
  }

  String _frequencyLabel(AppLocalizations l10n, RecurrenceFrequency frequency) {
    switch (frequency) {
      case RecurrenceFrequency.none:
        return l10n.calendarRecurrenceFrequencyNever;
      case RecurrenceFrequency.daily:
        return l10n.calendarRecurrenceFrequencyDaily;
      case RecurrenceFrequency.weekdays:
        return l10n.calendarRecurrenceFrequencyWeekdays;
      case RecurrenceFrequency.weekly:
        return l10n.calendarRecurrenceFrequencyWeekly;
      case RecurrenceFrequency.monthly:
        return l10n.calendarRecurrenceFrequencyMonthly;
      case RecurrenceFrequency.yearly:
        return l10n.calendarRecurrenceFrequencyYearly;
    }
  }

  String _intervalUnitLabel(
    AppLocalizations l10n,
    RecurrenceFrequency frequency,
  ) {
    switch (frequency) {
      case RecurrenceFrequency.monthly:
        return l10n.calendarRecurrenceIntervalMonths;
      case RecurrenceFrequency.yearly:
        return l10n.calendarRecurrenceIntervalYears;
      case RecurrenceFrequency.weekly:
      case RecurrenceFrequency.weekdays:
        return l10n.calendarRecurrenceIntervalWeeks;
      case RecurrenceFrequency.daily:
        return l10n.calendarRecurrenceIntervalDays;
      case RecurrenceFrequency.none:
        return l10n.calendarRecurrenceIntervalTimes;
    }
  }
}

class _RecurrenceFrequencyChip extends StatelessWidget {
  const _RecurrenceFrequencyChip({
    required this.isSelected,
    required this.enabled,
    required this.padding,
    required this.label,
    this.onPressed,
  });

  final bool isSelected;
  final bool enabled;
  final EdgeInsets padding;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets basePadding = AxiButtonSize.regular.padding(
      context.spacing,
    );
    final EdgeInsets extraPadding = EdgeInsets.only(
      left: math.max(0, padding.left - basePadding.left),
      right: math.max(0, padding.right - basePadding.right),
      top: math.max(0, padding.top - basePadding.top),
      bottom: math.max(0, padding.bottom - basePadding.bottom),
    );
    return AxiButton(
      variant: isSelected ? AxiButtonVariant.primary : AxiButtonVariant.outline,
      selected: isSelected,
      onPressed: enabled ? onPressed : null,
      child: Padding(padding: extraPadding, child: Text(label)),
    );
  }
}

class _RecurrenceWeekdaySelector extends StatelessWidget {
  const _RecurrenceWeekdaySelector({
    required this.selectedWeekdays,
    required this.padding,
    required this.enabled,
    required this.onWeekdayToggled,
  });

  final Set<int> selectedWeekdays;
  final EdgeInsets padding;
  final bool enabled;
  final ValueChanged<int> onWeekdayToggled;

  static const _values = [
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
    DateTime.saturday,
    DateTime.sunday,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final EdgeInsets basePadding = AxiButtonSize.regular.padding(
      context.spacing,
    );
    final EdgeInsets extraPadding = EdgeInsets.only(
      left: math.max(0, padding.left - basePadding.left),
      right: math.max(0, padding.right - basePadding.right),
      top: math.max(0, padding.top - basePadding.top),
      bottom: math.max(0, padding.bottom - basePadding.bottom),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List.generate(_values.length, (index) {
        final weekday = _values[index];
        final isSelected = selectedWeekdays.contains(weekday);
        return AxiButton(
          variant: isSelected
              ? AxiButtonVariant.primary
              : AxiButtonVariant.outline,
          selected: isSelected,
          onPressed: enabled ? () => onWeekdayToggled(weekday) : null,
          child: Padding(
            padding: extraPadding,
            child: Text(_weekdayNarrowLabel(l10n, weekday)),
          ),
        );
      }),
    );
  }
}

class _RecurrenceIntervalRow extends StatefulWidget {
  const _RecurrenceIntervalRow({
    required this.enabled,
    required this.currentInterval,
    required this.intervalWidth,
    required this.fieldGap,
    required this.unitLabel,
    required this.onIntervalChanged,
    this.controller,
    required this.autovalidateMode,
  });

  final bool enabled;
  final int currentInterval;
  final double intervalWidth;
  final double fieldGap;
  final String unitLabel;
  final ValueChanged<int> onIntervalChanged;
  final TextEditingController? controller;
  final AutovalidateMode autovalidateMode;

  @override
  State<_RecurrenceIntervalRow> createState() => _RecurrenceIntervalRowState();
}

class _RecurrenceIntervalRowState extends State<_RecurrenceIntervalRow> {
  late TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        TextEditingController(text: widget.currentInterval.toString());
  }

  @override
  void didUpdateWidget(covariant _RecurrenceIntervalRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller == null) {
        _controller.dispose();
      }
      _controller =
          widget.controller ??
          TextEditingController(text: widget.currentInterval.toString());
    }
    if (!_focusNode.hasFocus &&
        oldWidget.currentInterval != widget.currentInterval) {
      _restoreCurrentInterval();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _restoreCurrentInterval() {
    final String currentText = widget.currentInterval.toString();
    if (_controller.text == currentText) {
      return;
    }
    _controller.value = TextEditingValue(
      text: currentText,
      selection: TextSelection.collapsed(offset: currentText.length),
    );
  }

  void _handleChanged(String value) {
    final int? interval = _parsePositiveRecurrenceInteger(value);
    if (interval == null) {
      return;
    }
    widget.onIntervalChanged(interval);
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: widget.fieldGap,
      runSpacing: context.spacing.s,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          context.l10n.calendarRecurrenceRepeatEveryLabel,
          style: context.designMode.isRefined
              ? context.textTheme.fieldLabelSecondary
              : context.textTheme.label.copyWith(color: calendarSubtitleColor),
        ),
        SizedBox(
          width: widget.intervalWidth,
          child: AxiFormField<String>(
            focusNode: _focusNode,
            initialValue: _controller.text,
            validator: (_) =>
                RecurrenceFormValue.isValidIntervalInput(
                  _controller.text,
                  widget.currentInterval,
                )
                ? null
                : context.l10n.calendarErrorInputInvalid,
            autovalidateMode: widget.autovalidateMode,
            builder: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AxiTextInput(
                  key: const ValueKey('calendar-recurrence-interval-input'),
                  semanticsLabel:
                      context.l10n.calendarRecurrenceRepeatEveryLabel,
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: widget.enabled,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  variant: context.designMode.isRefined
                      ? AxiInputVariant.outlined
                      : AxiInputVariant.ghost,
                  padding: context.designMode.isRefined
                      ? null
                      : EdgeInsets.symmetric(
                          horizontal: context.spacing.xs,
                          vertical: context.spacing.s,
                        ),
                  onChanged: (value) {
                    state.didChange(value);
                    _handleChanged(value);
                  },
                  onSubmitted: (_) => state.validate(),
                ),
                if (state.errorText case final error?) AxiErrorText(error),
              ],
            ),
          ),
        ),
        Text(
          widget.unitLabel,
          style: context.designMode.isRefined
              ? context.textTheme.supporting
              : context.textTheme.label.copyWith(color: calendarSubtitleColor),
        ),
      ],
    );
  }
}

enum _RecurrenceEndMode { never, until, count }

extension _RecurrenceEndModeX on _RecurrenceEndMode {
  bool get isUntil => this == _RecurrenceEndMode.until;

  bool get isCount => this == _RecurrenceEndMode.count;

  String label(AppLocalizations l10n) => switch (this) {
    _RecurrenceEndMode.never => l10n.calendarRecurrenceEndModeNever,
    _RecurrenceEndMode.until => l10n.calendarRecurrenceEndModeUntil,
    _RecurrenceEndMode.count => l10n.calendarRecurrenceEndModeCount,
  };
}

class _RecurrenceEndControls extends StatelessWidget {
  const _RecurrenceEndControls({
    required this.enabled,
    required this.value,
    required this.referenceStart,
    required this.countController,
    required this.countFocusNode,
    required this.onModeChanged,
    required this.onUntilChanged,
    required this.onCountChanged,
    required this.autovalidateMode,
  });

  final bool enabled;
  final RecurrenceFormValue value;
  final DateTime? referenceStart;
  final TextEditingController countController;
  final FocusNode countFocusNode;
  final ValueChanged<_RecurrenceEndMode> onModeChanged;
  final ValueChanged<DateTime?> onUntilChanged;
  final ValueChanged<String> onCountChanged;
  final AutovalidateMode autovalidateMode;

  @override
  Widget build(BuildContext context) {
    final _RecurrenceEndMode mode = _endModeForValue(value);
    final l10n = context.l10n;
    final TextStyle labelStyle = context.designMode.isRefined
        ? context.textTheme.fieldLabelSecondary
        : context.textTheme.labelSm.strong.copyWith(
            color: calendarSubtitleColor,
            letterSpacing: _recurrenceLabelLetterSpacing,
          );
    final TextStyle helperStyle = context.designMode.isRefined
        ? context.textTheme.supporting
        : context.textTheme.labelSm.strong.copyWith(
            color: calendarSubtitleColor,
          );
    final DateTime? derivedUntil = _deriveUntilForCount(
      start: referenceStart,
      value: value,
      mode: mode,
    );
    final int? derivedCount = _deriveCountForUntil(
      start: referenceStart,
      value: value,
      mode: mode,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.designMode.isRefined
              ? l10n.calendarRecurrenceEndHeaderLabel
              : l10n.calendarRecurrenceEndHeaderLabel.toUpperCase(),
          style: labelStyle,
        ),
        SizedBox(height: context.spacing.s),
        Wrap(
          spacing: context.spacing.s,
          runSpacing: context.spacing.s,
          children: _RecurrenceEndMode.values
              .map(
                (option) => _RecurrenceEndModeChip(
                  isSelected: option == mode,
                  enabled: enabled,
                  label: option.label(l10n),
                  onPressed: enabled ? () => onModeChanged(option) : null,
                ),
              )
              .toList(),
        ),
        if (mode.isUntil) ...[
          SizedBox(height: context.spacing.s),
          CalendarDateTimeField(
            value: value.until,
            placeholder: l10n.calendarRecurrenceEndModeUntil,
            showStatusColors: false,
            showTimeSelectors: false,
            onChanged: enabled ? onUntilChanged : (_) {},
          ),
          if (derivedCount != null) ...[
            SizedBox(height: context.spacing.xxs),
            Text(
              l10n.calendarRecurrenceApproxOccurrences(derivedCount),
              style: helperStyle,
            ),
          ],
        ] else if (mode.isCount) ...[
          SizedBox(height: context.spacing.s),
          AxiFormField<String>(
            focusNode: countFocusNode,
            initialValue: countController.text,
            validator: (_) => value.isValidCountInput(countController.text)
                ? null
                : l10n.calendarErrorInputInvalid,
            autovalidateMode: autovalidateMode,
            builder: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AxiTextInput(
                  key: const ValueKey('calendar-recurrence-count-input'),
                  semanticsLabel: l10n.calendarRepeatTimes,
                  controller: countController,
                  focusNode: countFocusNode,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  variant: context.designMode.isRefined
                      ? AxiInputVariant.outlined
                      : AxiInputVariant.ghost,
                  placeholder: Text(l10n.calendarRepeatTimes),
                  placeholderStyle: context.designMode.isRefined
                      ? context.textTheme.fieldInput.copyWith(
                          color: context.colorScheme.mutedForeground,
                        )
                      : context.textTheme.label.copyWith(
                          color: calendarSubtitleColor.withValues(alpha: 0.55),
                        ),
                  padding: context.designMode.isRefined
                      ? null
                      : EdgeInsets.symmetric(
                          horizontal: context.spacing.xs,
                          vertical: context.spacing.s,
                        ),
                  style: context.designMode.isRefined
                      ? context.textTheme.fieldInput
                      : context.textTheme.label,
                  onChanged: (value) {
                    state.didChange(value);
                    onCountChanged(value);
                  },
                ),
                if (state.errorText case final error?) AxiErrorText(error),
              ],
            ),
          ),
          if (derivedUntil != null) ...[
            SizedBox(height: context.spacing.xxs),
            Text(
              l10n.calendarRecurrenceEndsOn(
                _formatDerivedDate(l10n, derivedUntil, referenceStart),
              ),
              style: helperStyle,
            ),
          ],
        ],
      ],
    );
  }
}

class _RecurrenceEndModeChip extends StatelessWidget {
  const _RecurrenceEndModeChip({
    required this.isSelected,
    required this.enabled,
    required this.label,
    this.onPressed,
  });

  final bool isSelected;
  final bool enabled;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets padding = EdgeInsets.symmetric(
      horizontal: context.spacing.m,
      vertical: context.spacing.s,
    );
    final EdgeInsets basePadding = AxiButtonSize.regular.padding(
      context.spacing,
    );
    final EdgeInsets extraPadding = EdgeInsets.only(
      left: math.max(0, padding.left - basePadding.left),
      right: math.max(0, padding.right - basePadding.right),
      top: math.max(0, padding.top - basePadding.top),
      bottom: math.max(0, padding.bottom - basePadding.bottom),
    );
    return AxiButton(
      variant: isSelected ? AxiButtonVariant.primary : AxiButtonVariant.outline,
      selected: isSelected,
      onPressed: enabled ? onPressed : null,
      child: Padding(padding: extraPadding, child: Text(label)),
    );
  }
}

_RecurrenceEndMode _endModeForValue(RecurrenceFormValue value) {
  return switch (value.resolvedLimitMode) {
    RecurrenceLimitMode.never => _RecurrenceEndMode.never,
    RecurrenceLimitMode.until => _RecurrenceEndMode.until,
    RecurrenceLimitMode.count => _RecurrenceEndMode.count,
  };
}

DateTime? _deriveUntilForCount({
  required DateTime? start,
  required RecurrenceFormValue value,
  required _RecurrenceEndMode mode,
}) {
  if (start == null || !mode.isCount || value.count == null) {
    return null;
  }
  return _RecurrenceLimitSolver(start, value).untilForCount(value.count!);
}

int? _deriveCountForUntil({
  required DateTime? start,
  required RecurrenceFormValue value,
  required _RecurrenceEndMode mode,
}) {
  if (start == null || !mode.isUntil || value.until == null) {
    return null;
  }
  return _RecurrenceLimitSolver(
    start,
    value,
  ).countThrough(_inclusiveDateLimit(value.until!));
}

String _formatDerivedDate(
  AppLocalizations l10n,
  DateTime value,
  DateTime? referenceStart,
) {
  final bool showTime = referenceStart != null && !_isMidnight(referenceStart);
  return showTime
      ? TimeFormatter.formatFriendlyDateTime(l10n, value)
      : TimeFormatter.formatFriendlyDate(value);
}

bool _isMidnight(DateTime date) {
  return date.hour == 0 &&
      date.minute == 0 &&
      date.second == 0 &&
      date.millisecond == 0 &&
      date.microsecond == 0;
}

DateTime _inclusiveDateLimit(DateTime date) {
  if (!_isMidnight(date)) {
    return date;
  }
  return DateTime(date.year, date.month, date.day, 23, 59, 59, 999, 999);
}

String _ordinalLabelForValue(AppLocalizations l10n, int value) {
  for (final _OrdinalOption option in _ordinalOptions) {
    final int optionValue = option.position ?? _recurrenceOrdinalEveryValue;
    if (optionValue == value) {
      return _ordinalLabelForPosition(l10n, option.position);
    }
  }
  return value.toString();
}

String _formatByDayEntry(AppLocalizations l10n, RecurrenceWeekday entry) {
  final int? position = entry.position;
  final int resolvedValue = position ?? _recurrenceOrdinalEveryValue;
  return '${_ordinalLabelForValue(l10n, resolvedValue)}'
      '$_recurrenceLabelSpacer'
      '${_weekdayShortLabel(l10n, entry.weekday)}';
}

String _formatRecurrenceDateLabel(
  AppLocalizations l10n,
  CalendarDateTime entry,
) {
  final DateTime value = entry.value;
  final bool showTime = !entry.isAllDay && !_isMidnight(value);
  return showTime
      ? TimeFormatter.formatFriendlyDateTime(l10n, value)
      : TimeFormatter.formatFriendlyDate(value);
}

String _formatTimeUnits(List<int> values, {required int pad}) {
  final List<int> sorted = List<int>.from(values)..sort();
  return sorted
      .map((value) => value.toString().padLeft(pad, _recurrenceValuePadChar))
      .join(_recurrenceValueSeparator);
}

DateTime _mergeDateAndTime({
  required DateTime date,
  required DateTime? referenceStart,
}) {
  final DateTime reference = referenceStart ?? date;
  if (reference.isUtc) {
    return DateTime.utc(
      date.year,
      date.month,
      date.day,
      reference.hour,
      reference.minute,
      reference.second,
      reference.millisecond,
      reference.microsecond,
    );
  }
  return DateTime(
    date.year,
    date.month,
    date.day,
    reference.hour,
    reference.minute,
    reference.second,
    reference.millisecond,
    reference.microsecond,
  );
}

CalendarDateTime _calendarDateTimeForDate({
  required DateTime date,
  required DateTime? referenceStart,
  required CalendarDateTime? template,
}) {
  final DateTime merged = _mergeDateAndTime(
    date: date,
    referenceStart: referenceStart,
  );
  final CalendarDateTime resolvedTemplate =
      template ??
      CalendarDateTime(
        value: merged,
        isAllDay: false,
        isFloating: !merged.isUtc,
      );
  final bool isFloating =
      resolvedTemplate.isFloating ||
      (!merged.isUtc && resolvedTemplate.tzid == null);
  return CalendarDateTime(
    value: merged,
    tzid: resolvedTemplate.tzid,
    isAllDay: resolvedTemplate.isAllDay,
    isFloating: isFloating,
  );
}

class _RecurrenceAdvancedToggle extends StatelessWidget {
  const _RecurrenceAdvancedToggle({
    required this.hasAdvancedData,
    this.onPressed,
  });

  final bool hasAdvancedData;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final TextStyle labelStyle = context.designMode.isRefined
        ? context.textTheme.secondaryControl
        : context.textTheme.sectionLabelM.copyWith(
            color: calendarSubtitleColor,
            letterSpacing: _recurrenceLabelLetterSpacing,
          );
    final Color iconColor = calendarSubtitleColor;
    return AxiPlainHeaderButton(
      onPressed: onPressed,
      padding: EdgeInsets.symmetric(vertical: context.spacing.s),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: context.spacing.xxs,
              runSpacing: context.spacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  context.designMode.isRefined
                      ? context.l10n.calendarRecurrenceAdvancedRulesLabel
                      : context.l10n.calendarRecurrenceAdvancedRulesLabel
                            .toUpperCase(),
                  style: labelStyle,
                ),
                if (hasAdvancedData)
                  _RecurrenceAdvancedActiveBadge(enabled: onPressed != null),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            size: context.sizing.menuItemIconSize,
            color: iconColor,
          ),
        ],
      ),
    );
  }
}

class _RecurrenceAdvancedActiveBadge extends StatelessWidget {
  const _RecurrenceAdvancedActiveBadge({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ShadColorScheme colors = context.colorScheme;
    final Color background = colors.muted.withValues(
      alpha: enabled ? 0.18 : 0.12,
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.xxs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(_recurrenceCompactRadius),
      ),
      child: Text(
        context.l10n.calendarRecurrenceAdvancedActiveLabel,
        style: context.textTheme.labelSm.strong.copyWith(
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}

class _RecurrenceAdvancedSummary extends StatelessWidget {
  const _RecurrenceAdvancedSummary();

  @override
  Widget build(BuildContext context) {
    return Text(
      context.l10n.calendarRecurrenceAdvancedAppliedLabel,
      style: context.textTheme.label.copyWith(
        color: context.colorScheme.mutedForeground,
      ),
    );
  }
}

class _RecurrenceAdvancedSection extends StatelessWidget {
  const _RecurrenceAdvancedSection({
    required this.label,
    required this.child,
    this.helper,
  });

  final String label;
  final String? helper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final TextStyle labelStyle = context.designMode.isRefined
        ? context.textTheme.fieldLabelSecondary
        : context.textTheme.labelSm.strong.copyWith(
            color: context.colorScheme.mutedForeground,
            letterSpacing: _recurrenceLabelLetterSpacing,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.designMode.isRefined ? label : label.toUpperCase(),
          style: labelStyle,
        ),
        if (helper != null) ...[
          SizedBox(height: context.spacing.xxs),
          Text(
            helper!,
            style: context.designMode.isRefined
                ? context.textTheme.supporting
                : context.textTheme.labelSm.copyWith(
                    color: context.colorScheme.mutedForeground,
                  ),
          ),
        ],
        SizedBox(
          height: context.designMode.isRefined
              ? context.spacing.s
              : context.spacing.xxs,
        ),
        child,
      ],
    );
  }
}

class _RecurrenceAdvancedFields extends StatelessWidget {
  const _RecurrenceAdvancedFields({
    required this.enabled,
    required this.referenceStart,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final DateTime? referenceStart;
  final RecurrenceFormValue value;
  final ValueChanged<RecurrenceFormValue> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final List<Widget> children = <Widget>[];
    final bool showByDays =
        value.frequency.isMonthlyOrYearly || value.byDays.isNotEmpty;
    final bool showByMonths =
        value.frequency.isYearly || value.byMonths.isNotEmpty;
    final bool showByMonthDays =
        value.frequency.isMonthlyOrYearly || value.byMonthDays.isNotEmpty;
    final bool showByYearDays =
        value.frequency.isYearly || value.byYearDays.isNotEmpty;
    final bool showByWeekNumbers =
        value.frequency.isYearly || value.byWeekNumbers.isNotEmpty;
    final bool showBySetPositions =
        value.frequency.isMonthlyOrYearly || value.bySetPositions.isNotEmpty;
    final bool showTimeSummary =
        value.byHours.isNotEmpty ||
        value.byMinutes.isNotEmpty ||
        value.bySeconds.isNotEmpty;

    if (showByDays) {
      children
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceWeekdayRulesLabel,
            helper: l10n.calendarRecurrenceWeekdayRulesHelper,
            child: _RecurrenceOrdinalWeekdayEditor(
              enabled: enabled,
              value: value.byDays,
              onChanged: (next) => onChanged(value.copyWith(byDays: next)),
            ),
          ),
        )
        ..add(SizedBox(height: context.spacing.m));
    }

    if (showByMonths) {
      children
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceMonthsLabel,
            child: _RecurrenceMonthSelector(
              enabled: enabled,
              selectedMonths: value.byMonths,
              onChanged: (next) => onChanged(value.copyWith(byMonths: next)),
            ),
          ),
        )
        ..add(SizedBox(height: context.spacing.m));
    }

    if (showByMonthDays) {
      children
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceMonthDaysLabel,
            child: _RecurrenceNumberListField(
              enabled: enabled,
              hintText: l10n.calendarRecurrenceMonthDaysHint,
              values: value.byMonthDays,
              min: _recurrenceMonthMin,
              max: _recurrenceMonthDayMax,
              allowNegative: true,
              onChanged: (next) => onChanged(value.copyWith(byMonthDays: next)),
            ),
          ),
        )
        ..add(SizedBox(height: context.spacing.m));
    }

    if (showByYearDays) {
      children
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceYearDaysLabel,
            child: _RecurrenceNumberListField(
              enabled: enabled,
              hintText: l10n.calendarRecurrenceYearDaysHint,
              values: value.byYearDays,
              min: _recurrenceMonthMin,
              max: _recurrenceYearDayMax,
              allowNegative: true,
              onChanged: (next) => onChanged(value.copyWith(byYearDays: next)),
            ),
          ),
        )
        ..add(SizedBox(height: context.spacing.m));
    }

    if (showByWeekNumbers) {
      children
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceWeekNumbersLabel,
            child: _RecurrenceNumberListField(
              enabled: enabled,
              hintText: l10n.calendarRecurrenceWeekNumbersHint,
              values: value.byWeekNumbers,
              min: _recurrenceMonthMin,
              max: _recurrenceWeekNumberMax,
              allowNegative: true,
              onChanged: (next) =>
                  onChanged(value.copyWith(byWeekNumbers: next)),
            ),
          ),
        )
        ..add(SizedBox(height: context.spacing.m));
    }

    if (showBySetPositions) {
      children
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceSetPositionsLabel,
            child: _RecurrenceNumberListField(
              enabled: enabled,
              hintText: l10n.calendarRecurrenceSetPositionsHint,
              values: value.bySetPositions,
              min: _recurrenceMonthMin,
              max: _recurrenceSetPositionMax,
              allowNegative: true,
              onChanged: (next) =>
                  onChanged(value.copyWith(bySetPositions: next)),
            ),
          ),
        )
        ..add(SizedBox(height: context.spacing.m));
    }

    children
      ..add(
        _RecurrenceAdvancedSection(
          label: l10n.calendarRecurrenceAdditionalDatesLabel,
          child: _RecurrenceDateListEditor(
            enabled: enabled,
            hintText: l10n.calendarRecurrenceAdditionalDatesHint,
            values: value.rDates,
            referenceStart: referenceStart,
            onChanged: (next) => onChanged(value.copyWith(rDates: next)),
          ),
        ),
      )
      ..add(SizedBox(height: context.spacing.m))
      ..add(
        _RecurrenceAdvancedSection(
          label: l10n.calendarRecurrenceExcludedDatesLabel,
          child: _RecurrenceDateListEditor(
            enabled: enabled,
            hintText: l10n.calendarRecurrenceExcludedDatesHint,
            values: value.exDates,
            referenceStart: referenceStart,
            onChanged: (next) => onChanged(value.copyWith(exDates: next)),
          ),
        ),
      );

    if (showTimeSummary) {
      children
        ..add(SizedBox(height: context.spacing.m))
        ..add(
          _RecurrenceAdvancedSection(
            label: l10n.calendarRecurrenceTimeFiltersLabel,
            child: _RecurrenceTimeSummary(
              byHours: value.byHours,
              byMinutes: value.byMinutes,
              bySeconds: value.bySeconds,
            ),
          ),
        );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _RecurrenceMonthSelector extends StatelessWidget {
  const _RecurrenceMonthSelector({
    required this.enabled,
    required this.selectedMonths,
    required this.onChanged,
  });

  final bool enabled;
  final List<int> selectedMonths;
  final ValueChanged<List<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final Set<int> selected = selectedMonths.toSet();
    return Wrap(
      spacing: context.spacing.s,
      runSpacing: context.spacing.xxs,
      children: _monthOptions
          .map(
            (option) => _RecurrenceEndModeChip(
              isSelected: selected.contains(option.value),
              enabled: enabled,
              label: _monthLabel(l10n, option.value),
              onPressed: enabled
                  ? () {
                      final Set<int> next = Set<int>.from(selected);
                      if (!next.add(option.value)) {
                        next.remove(option.value);
                      }
                      onChanged(
                        _normalizeNumericList(
                          next.toList(),
                          min: _recurrenceMonthMin,
                          max: _recurrenceMonthMax,
                          allowNegative: false,
                        ),
                      );
                    }
                  : null,
            ),
          )
          .toList(),
    );
  }
}

class _RecurrenceNumberListField extends StatefulWidget {
  const _RecurrenceNumberListField({
    required this.enabled,
    required this.hintText,
    required this.values,
    required this.min,
    required this.max,
    required this.allowNegative,
    required this.onChanged,
  });

  final bool enabled;
  final String hintText;
  final List<int> values;
  final int min;
  final int max;
  final bool allowNegative;
  final ValueChanged<List<int>> onChanged;

  @override
  State<_RecurrenceNumberListField> createState() =>
      _RecurrenceNumberListFieldState();
}

class _RecurrenceNumberListFieldState
    extends State<_RecurrenceNumberListField> {
  static final RegExp _splitter = RegExp(_recurrenceNumberSplitPattern);
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String? _inputError;

  void _submitInput() {
    if (!widget.enabled) {
      return;
    }
    final String raw = _controller.text.trim();
    if (raw.isEmpty) {
      return;
    }
    final List<int>? parsed = _parseNumbers(raw);
    if (parsed == null ||
        parsed.any(
          (value) =>
              (!widget.allowNegative && value < 0) ||
              value.abs() < widget.min ||
              value.abs() > widget.max,
        )) {
      setState(() => _inputError = context.l10n.calendarErrorInputInvalid);
      return;
    }
    setState(() => _inputError = null);
    final List<int> merged = _normalizeNumericList(
      <int>[...widget.values, ...parsed],
      min: widget.min,
      max: widget.max,
      allowNegative: widget.allowNegative,
    );
    if (merged.length == widget.values.length) {
      _controller
        ..clear()
        ..selection = const TextSelection.collapsed(offset: 0);
      _focusNode.requestFocus();
      return;
    }
    widget.onChanged(merged);
    _controller
      ..clear()
      ..selection = const TextSelection.collapsed(offset: 0);
    _focusNode.requestFocus();
  }

  List<int>? _parseNumbers(String input) {
    final Iterable<String> tokens = input.split(_splitter);
    final List<int> values = <int>[];
    for (final String token in tokens) {
      final String trimmed = token.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final int? parsed = int.tryParse(trimmed);
      if (parsed == null || !RegExp(r'^[+-]?[0-9]+$').hasMatch(trimmed)) {
        return null;
      }
      values.add(parsed);
    }
    return values;
  }

  void _removeValue(int value) {
    final List<int> next = List<int>.from(widget.values)..remove(value);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final List<int> values = widget.values;
    final Widget inputRow = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        final bool canSubmit = widget.enabled && value.text.trim().isNotEmpty;
        return Row(
          children: [
            Expanded(
              child: TaskTextField(
                controller: _controller,
                focusNode: _focusNode,
                hintText: widget.hintText,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitInput(),
                enabled: widget.enabled,
                errorText: _inputError,
                onChanged: (_) {
                  if (_inputError != null) setState(() => _inputError = null);
                },
              ),
            ),
            SizedBox(width: context.spacing.s),
            AxiIconButton(
              iconData: Icons.add,
              semanticLabel: context.l10n.commonAdd,
              tooltip: context.l10n.commonAdd,
              onPressed: canSubmit ? _submitInput : null,
              color: canSubmit ? calendarPrimaryColor : calendarSubtitleColor,
              backgroundColor: calendarContainerColor,
              borderColor: calendarBorderColor,
              iconSize: context.spacing.m,
            ),
          ],
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        inputRow,
        if (values.isNotEmpty) ...[
          SizedBox(height: context.spacing.xxs),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.xxs,
            children: values
                .map(
                  (value) => _RecurrenceNumberChip(
                    value: value,
                    onRemove: widget.enabled ? () => _removeValue(value) : null,
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }
}

class _RecurrenceNumberChip extends StatelessWidget {
  const _RecurrenceNumberChip({required this.value, this.onRemove});

  final int value;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final TextStyle labelStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.xs,
      ),
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: context.radius,
        border: Border.all(color: calendarBorderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value.toString(), style: labelStyle),
          if (onRemove != null) ...[
            SizedBox(width: context.spacing.xxs),
            _RecurrenceChipRemoveButton(onPressed: onRemove!),
          ],
        ],
      ),
    );
  }
}

class _RecurrenceChipRemoveButton extends StatelessWidget {
  const _RecurrenceChipRemoveButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiIconButton(
      iconData: Icons.close,
      semanticLabel: context.l10n.commonRemove,
      tooltip: context.l10n.commonRemove,
      onPressed: onPressed,
      color: calendarSubtitleColor,
      backgroundColor: calendarContainerColor,
      borderColor: calendarBorderColor,
      iconSize: _recurrenceIconTinySize,
      buttonSize: 24,
      tapTargetSize: 32,
    );
  }
}

class _RecurrenceDateListEditor extends StatefulWidget {
  const _RecurrenceDateListEditor({
    required this.enabled,
    required this.hintText,
    required this.values,
    required this.referenceStart,
    required this.onChanged,
  });

  final bool enabled;
  final String hintText;
  final List<CalendarDateTime> values;
  final DateTime? referenceStart;
  final ValueChanged<List<CalendarDateTime>> onChanged;

  @override
  State<_RecurrenceDateListEditor> createState() =>
      _RecurrenceDateListEditorState();
}

class _RecurrenceDateListEditorState extends State<_RecurrenceDateListEditor> {
  DateTime? _pendingDate;

  void _handleDateChanged(DateTime? value) {
    setState(() {
      _pendingDate = value;
    });
  }

  void _addDate() {
    if (!widget.enabled) {
      return;
    }
    final DateTime? pending = _pendingDate;
    if (pending == null) {
      return;
    }
    final CalendarDateTime? template = widget.values.isNotEmpty
        ? widget.values.first
        : null;
    final CalendarDateTime entry = _calendarDateTimeForDate(
      date: pending,
      referenceStart: widget.referenceStart,
      template: template,
    );
    final List<CalendarDateTime> next = _normalizeDateTimes(<CalendarDateTime>[
      ...widget.values,
      entry,
    ]);
    widget.onChanged(next);
    setState(() {
      _pendingDate = null;
    });
  }

  void _removeDate(CalendarDateTime entry) {
    final List<CalendarDateTime> next = List<CalendarDateTime>.from(
      widget.values,
    )..removeWhere((value) => value.value == entry.value);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final bool canSubmit = widget.enabled && _pendingDate != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: CalendarDateTimeField(
                value: _pendingDate,
                placeholder: widget.hintText,
                showStatusColors: false,
                showTimeSelectors: false,
                onChanged: widget.enabled ? _handleDateChanged : (_) {},
              ),
            ),
            SizedBox(width: context.spacing.s),
            AxiIconButton(
              iconData: Icons.add,
              semanticLabel: context.l10n.commonAdd,
              tooltip: context.l10n.commonAdd,
              onPressed: canSubmit ? _addDate : null,
              color: canSubmit ? calendarPrimaryColor : calendarSubtitleColor,
              backgroundColor: calendarContainerColor,
              borderColor: calendarBorderColor,
              iconSize: context.spacing.m,
            ),
          ],
        ),
        if (widget.values.isNotEmpty) ...[
          SizedBox(height: context.spacing.xxs),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.xxs,
            children: widget.values
                .map(
                  (entry) => _RecurrenceDateChip(
                    entry: entry,
                    onRemove: widget.enabled ? () => _removeDate(entry) : null,
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }
}

class _RecurrenceDateChip extends StatelessWidget {
  const _RecurrenceDateChip({required this.entry, this.onRemove});

  final CalendarDateTime entry;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final TextStyle labelStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );
    final String label = _formatRecurrenceDateLabel(l10n, entry);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.xs,
      ),
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: context.radius,
        border: Border.all(color: calendarBorderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: labelStyle),
          if (onRemove != null) ...[
            SizedBox(width: context.spacing.xxs),
            _RecurrenceChipRemoveButton(onPressed: onRemove!),
          ],
        ],
      ),
    );
  }
}

class _RecurrenceOrdinalWeekdayEditor extends StatefulWidget {
  const _RecurrenceOrdinalWeekdayEditor({
    required this.enabled,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final List<RecurrenceWeekday> value;
  final ValueChanged<List<RecurrenceWeekday>> onChanged;

  @override
  State<_RecurrenceOrdinalWeekdayEditor> createState() =>
      _RecurrenceOrdinalWeekdayEditorState();
}

class _RecurrenceOrdinalWeekdayEditorState
    extends State<_RecurrenceOrdinalWeekdayEditor> {
  int _selectedOrdinal = _recurrenceOrdinalEveryValue;
  CalendarWeekday _selectedWeekday = CalendarWeekday.monday;

  void _addEntry() {
    if (!widget.enabled) {
      return;
    }
    final int? position = _selectedOrdinal == _recurrenceOrdinalEveryValue
        ? null
        : _selectedOrdinal;
    final RecurrenceWeekday entry = RecurrenceWeekday(
      weekday: _selectedWeekday,
      position: position,
    );
    final List<RecurrenceWeekday> merged = _normalizeByDays(<RecurrenceWeekday>[
      ...widget.value,
      entry,
    ]);
    if (_listsEqual(widget.value, merged)) {
      return;
    }
    widget.onChanged(merged);
  }

  bool _listsEqual(
    List<RecurrenceWeekday> left,
    List<RecurrenceWeekday> right,
  ) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index += 1) {
      if (left[index] != right[index]) {
        return false;
      }
    }
    return true;
  }

  void _removeEntry(RecurrenceWeekday entry) {
    final List<RecurrenceWeekday> next = List<RecurrenceWeekday>.from(
      widget.value,
    )..remove(entry);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final List<RecurrenceWeekday> entries = widget.value;
    final bool canSubmit = widget.enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AxiDropdown<int>(
                enabled: widget.enabled,
                value: _selectedOrdinal,
                widthBehavior: AxiButtonWidth.expand,
                onChanged: (value) {
                  setState(() {
                    _selectedOrdinal = value;
                  });
                },
                options: _ordinalOptions
                    .map(
                      (option) => AxiDropdownOption<int>(
                        value: option.position ?? _recurrenceOrdinalEveryValue,
                        label: _ordinalLabelForPosition(l10n, option.position),
                        child: Text(
                          _ordinalLabelForPosition(l10n, option.position),
                        ),
                      ),
                    )
                    .toList(),
                selectedBuilder: (context, selected) =>
                    Text(_ordinalLabelForValue(l10n, selected)),
                decoration: ShadDecoration(
                  color: calendarContainerColor,
                  border: ShadBorder.all(
                    color: calendarBorderColor,
                    radius: BorderRadius.circular(_recurrenceCompactRadius),
                    width: context.borderSide.width,
                  ),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: context.spacing.m,
                  vertical: context.spacing.s,
                ),
                trailing: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: _recurrenceIconSmallSize,
                  color: calendarSubtitleColor,
                ),
              ),
            ),
            SizedBox(width: context.spacing.s),
            Expanded(
              child: AxiDropdown<CalendarWeekday>(
                enabled: widget.enabled,
                value: _selectedWeekday,
                widthBehavior: AxiButtonWidth.expand,
                onChanged: (value) {
                  setState(() {
                    _selectedWeekday = value;
                  });
                },
                options: _orderedWeekdays
                    .map(
                      (weekday) => AxiDropdownOption<CalendarWeekday>(
                        value: weekday,
                        label: _weekdayLongLabel(l10n, weekday),
                        child: Text(_weekdayLongLabel(l10n, weekday)),
                      ),
                    )
                    .toList(),
                selectedBuilder: (context, selected) =>
                    Text(_weekdayLongLabel(l10n, selected)),
                decoration: ShadDecoration(
                  color: calendarContainerColor,
                  border: ShadBorder.all(
                    color: calendarBorderColor,
                    radius: BorderRadius.circular(_recurrenceCompactRadius),
                    width: context.borderSide.width,
                  ),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: context.spacing.m,
                  vertical: context.spacing.s,
                ),
                trailing: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: _recurrenceIconSmallSize,
                  color: calendarSubtitleColor,
                ),
              ),
            ),
            SizedBox(width: context.spacing.s),
            AxiIconButton(
              iconData: Icons.add,
              semanticLabel: l10n.commonAdd,
              tooltip: l10n.commonAdd,
              onPressed: canSubmit ? _addEntry : null,
              color: canSubmit ? calendarPrimaryColor : calendarSubtitleColor,
              backgroundColor: calendarContainerColor,
              borderColor: calendarBorderColor,
              iconSize: context.spacing.m,
            ),
          ],
        ),
        if (entries.isNotEmpty) ...[
          SizedBox(height: context.spacing.xxs),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.xxs,
            children: entries
                .map(
                  (entry) => _RecurrenceWeekdayChip(
                    entry: entry,
                    onRemove: widget.enabled ? () => _removeEntry(entry) : null,
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }
}

class _RecurrenceWeekdayChip extends StatelessWidget {
  const _RecurrenceWeekdayChip({required this.entry, this.onRemove});

  final RecurrenceWeekday entry;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final TextStyle labelStyle = context.textTheme.small.strong.copyWith(
      color: calendarTitleColor,
    );
    final String label = _formatByDayEntry(context.l10n, entry);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.xs,
      ),
      decoration: BoxDecoration(
        color: calendarContainerColor,
        borderRadius: context.radius,
        border: Border.all(color: calendarBorderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: labelStyle),
          if (onRemove != null) ...[
            SizedBox(width: context.spacing.xxs),
            _RecurrenceChipRemoveButton(onPressed: onRemove!),
          ],
        ],
      ),
    );
  }
}

class _RecurrenceTimeSummary extends StatelessWidget {
  const _RecurrenceTimeSummary({
    required this.byHours,
    required this.byMinutes,
    required this.bySeconds,
  });

  final List<int> byHours;
  final List<int> byMinutes;
  final List<int> bySeconds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final List<_RecurrenceTimeSummaryRow> rows = <_RecurrenceTimeSummaryRow>[];
    if (byHours.isNotEmpty) {
      rows.add(
        _RecurrenceTimeSummaryRow(
          label: l10n.calendarRecurrenceHoursLabel,
          values: _formatTimeUnits(byHours, pad: 2),
        ),
      );
    }
    if (byMinutes.isNotEmpty) {
      rows.add(
        _RecurrenceTimeSummaryRow(
          label: l10n.calendarRecurrenceMinutesLabel,
          values: _formatTimeUnits(byMinutes, pad: 2),
        ),
      );
    }
    if (bySeconds.isNotEmpty) {
      rows.add(
        _RecurrenceTimeSummaryRow(
          label: l10n.calendarRecurrenceSecondsLabel,
          values: _formatTimeUnits(bySeconds, pad: 2),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

class _RecurrenceTimeSummaryRow extends StatelessWidget {
  const _RecurrenceTimeSummaryRow({required this.label, required this.values});

  final String label;
  final String values;

  @override
  Widget build(BuildContext context) {
    final TextStyle labelStyle = context.textTheme.label.strong.copyWith(
      color: calendarSubtitleColor,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.xxs),
      child: Row(
        children: [
          Text(label, style: labelStyle),
          SizedBox(width: context.spacing.xxs),
          Expanded(
            child: Text(
              values,
              style: context.textTheme.label.copyWith(
                color: calendarSubtitleColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecurrenceLimitSolver {
  _RecurrenceLimitSolver(this.anchor, this.value)
    : _effectiveWeekdays = value.frequency == RecurrenceFrequency.weekdays
          ? const {
              DateTime.monday,
              DateTime.tuesday,
              DateTime.wednesday,
              DateTime.thursday,
              DateTime.friday,
            }
          : (value.weekdays.isNotEmpty
                ? Set<int>.from(value.weekdays)
                : {anchor.weekday}),
      _anchorDay = anchor.day,
      _anchorMonth = anchor.month;

  final DateTime anchor;
  final RecurrenceFormValue value;
  final Set<int> _effectiveWeekdays;
  final int _anchorDay;
  final int _anchorMonth;

  static const int _maxIterations = 5000;

  DateTime? untilForCount(int count) {
    if (count <= 1) return anchor;
    var current = anchor;
    for (
      var produced = 1;
      produced < count && produced < _maxIterations;
      produced++
    ) {
      final DateTime? next = _nextOccurrence(current);
      if (next == null) {
        return null;
      }
      current = next;
    }
    return current;
  }

  int? countThrough(DateTime until) {
    if (until.isBefore(anchor)) {
      return 1;
    }
    var current = anchor;
    var occurrences = 1;
    for (var guard = 0; guard < _maxIterations; guard++) {
      final DateTime? next = _nextOccurrence(current);
      if (next == null) {
        break;
      }
      if (next.isAfter(until)) {
        break;
      }
      current = next;
      occurrences++;
      if (!next.isBefore(until)) {
        break;
      }
    }
    return occurrences;
  }

  DateTime? _nextOccurrence(DateTime current) {
    try {
      final DateTime next = switch (value.frequency) {
        RecurrenceFrequency.none => current,
        RecurrenceFrequency.daily => current.add(
          Duration(days: math.max(value.interval, 1)),
        ),
        RecurrenceFrequency.weekdays ||
        RecurrenceFrequency.weekly => _advanceWeekly(current),
        RecurrenceFrequency.monthly => _advanceMonthly(current),
        RecurrenceFrequency.yearly => _advanceYearly(current),
      };
      return next.isAfter(current) ? next : null;
    } on ArgumentError {
      return null;
    }
  }

  DateTime _advanceWeekly(DateTime current) {
    final sorted = _effectiveWeekdays.toList()..sort();
    if (sorted.isEmpty) {
      sorted.add(anchor.weekday);
    }
    for (final day in sorted) {
      if (day > current.weekday) {
        return current.add(Duration(days: day - current.weekday));
      }
    }
    final int firstDay = sorted.first;
    final int intervalWeeks = math.max(value.interval, 1);
    final int daysToNextCycle =
        ((intervalWeeks - 1) * 7) +
        ((DateTime.sunday - current.weekday + 7) % 7) +
        firstDay;
    return current.add(Duration(days: daysToNextCycle));
  }

  DateTime _advanceMonthly(DateTime current) {
    final int intervalMonths = math.max(value.interval, 1);
    final int newMonthIndex = (current.month - 1) + intervalMonths;
    final int year = current.year + (newMonthIndex ~/ 12);
    final int month = (newMonthIndex % 12) + 1;
    final int day = _clampDay(_anchorDay, year, month);
    return DateTime(
      year,
      month,
      day,
      current.hour,
      current.minute,
      current.second,
      current.millisecond,
      current.microsecond,
    );
  }

  DateTime _advanceYearly(DateTime current) {
    final int intervalYears = math.max(value.interval, 1);
    final int year = current.year + intervalYears;
    final int day = _clampDay(_anchorDay, year, _anchorMonth);
    return DateTime(
      year,
      _anchorMonth,
      day,
      current.hour,
      current.minute,
      current.second,
      current.millisecond,
      current.microsecond,
    );
  }

  int _clampDay(int desiredDay, int year, int month) {
    return math.min(desiredDay, _daysInMonth(year, month));
  }

  int _daysInMonth(int year, int month) {
    final DateTime firstNext = month == 12
        ? DateTime(year + 1, 1, 1)
        : DateTime(year, month + 1, 1);
    return firstNext.subtract(const Duration(days: 1)).day;
  }
}

int? _parsePositiveRecurrenceInteger(String value) {
  final text = value.trim();
  if (!RegExp(r'^\+?[0-9]+$').hasMatch(text)) return null;
  final parsed = int.tryParse(text);
  return parsed != null && parsed > 0 ? parsed : null;
}
