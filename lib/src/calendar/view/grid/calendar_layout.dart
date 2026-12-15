// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:collection';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'package:axichat/src/calendar/models/calendar_task.dart';

class CalendarLayoutTheme {
  const CalendarLayoutTheme({
    this.timeColumnWidth = 44.0,
    this.ruleWidth = calendarBorderStroke,
    this.indicatorRadius = axiSpaceXs,
    this.minimumSlotHeight = 0,
    this.mobileTimeLabels = false,
    this.minimumDayColumnWidth = 0,
    this.popoverGap = 12.0,
    this.edgeScrollFastBandHeight = 60.0,
    this.edgeScrollSlowBandHeight = 44.0,
    this.edgeScrollFastOffsetPerFrame = 9.0,
    this.edgeScrollSlowOffsetPerFrame = 4.5,
    this.eventHorizontalInset = axiSpaceS,
    this.eventColumnGap = 0.0,
    this.eventMinHeight = calendarEventMinHeight,
    this.eventMinWidth = calendarEventMinWidth,
    this.narrowedWidthFactor = 0.5,
    this.narrowedWidthThresholdFactor = 0.55,
    this.dayViewHourHeight = calendarDayViewDefaultHourHeight,
    this.dayViewSubdivisions = calendarDayViewDefaultSubdivisions,
    this.visibleHourRows = calendarVisibleHourRows,
    this.sidebarMinWidth = calendarSidebarMinWidth,
    this.sidebarMinWidthFraction = calendarSidebarWidthMinFraction,
    this.sidebarDefaultWidthFraction = calendarSidebarWidthDefaultFraction,
    this.sidebarMaxWidthFraction = calendarSidebarWidthMaxFraction,
    this.sidebarScrollbarThickness = calendarSidebarScrollbarThickness,
    this.sidebarScrollbarRadius = calendarSidebarScrollbarRadius,
    this.dragWidthDebounceDelay = calendarDragWidthDebounceDelay,
    this.edgeAutoPageDebounceDelay = calendarAutoPageDebounceDelay,
    this.splitPreviewAnimationDuration =
        calendarTaskSplitPreviewAnimationDuration,
    this.scrollAnimationDuration = calendarScrollAnimationDuration,
    this.slotHoverAnimationDuration = calendarSlotHoverAnimationDuration,
  });

  final double timeColumnWidth;
  final double ruleWidth;
  final double indicatorRadius;
  final double minimumSlotHeight;
  final bool mobileTimeLabels;
  final double minimumDayColumnWidth;
  final double popoverGap;
  final double edgeScrollFastBandHeight;
  final double edgeScrollSlowBandHeight;
  final double edgeScrollFastOffsetPerFrame;
  final double edgeScrollSlowOffsetPerFrame;
  final double eventHorizontalInset;
  final double eventColumnGap;
  final double eventMinHeight;
  final double eventMinWidth;
  final double narrowedWidthFactor;
  final double narrowedWidthThresholdFactor;
  final double dayViewHourHeight;
  final int dayViewSubdivisions;
  final int visibleHourRows;
  final double sidebarMinWidth;
  final double sidebarMinWidthFraction;
  final double sidebarDefaultWidthFraction;
  final double sidebarMaxWidthFraction;
  final double sidebarScrollbarThickness;
  final double sidebarScrollbarRadius;
  final Duration dragWidthDebounceDelay;
  final Duration edgeAutoPageDebounceDelay;
  final Duration splitPreviewAnimationDuration;
  final Duration scrollAnimationDuration;
  final Duration slotHoverAnimationDuration;

  static const CalendarLayoutTheme material = CalendarLayoutTheme();

  static CalendarLayoutTheme fromContext(
    BuildContext context, {
    double minimumTimeColumnWidth = 0,
  }) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final labels = context
        .dependOnInheritedWidgetOfExactType<_CalendarTimeLabelScope>();
    return CalendarLayoutTheme(
      timeColumnWidth: math.max(
        minimumTimeColumnWidth,
        labels?.extent.timeAxis.width ?? material.timeColumnWidth,
      ),
      mobileTimeLabels: ResponsiveHelper.usesMobileControls(context),
      minimumSlotHeight:
          labels?.extent.timeAxis.height ?? material.minimumSlotHeight,
      minimumDayColumnWidth:
          labels?.extent.dayColumnWidth ?? material.minimumDayColumnWidth,
      ruleWidth: context.borderSide.width,
      indicatorRadius: sizing.calendarMonthActivitySize,
      eventHorizontalInset: spacing.xs,
      eventColumnGap: 0,
      dayViewHourHeight: sizing.calendarDayViewHourHeight,
      sidebarMinWidth: sizing.calendarSidebarMinWidth,
    );
  }
}

class CalendarTimeLabelLayout extends StatelessWidget {
  const CalendarTimeLabelLayout({super.key, required this.child});

  final Widget child;

  static TextStyle hourStyleOf(BuildContext context) =>
      ResponsiveHelper.usesMobileControls(context)
      ? context.textTheme.label
      : context.textTheme.label.strong;

  static List<String> hoursOf(BuildContext context) {
    final labels = context
        .dependOnInheritedWidgetOfExactType<_CalendarTimeLabelScope>();
    if (labels != null) return labels.hourLabels;
    final locale = context.l10n.localeName;
    final format = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.Hm(locale)
        : DateFormat.j(locale);
    return List.generate(
      Duration.hoursPerDay,
      (hour) => format.format(DateTime(2024, 1, 1, hour)),
      growable: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hours = hoursOf(context);
    return _CalendarTimeLabelBuilder(
      hourLabels: hours,
      hourStyle: hourStyleOf(context),
      minuteStyle: context.textTheme.labelSm,
      dayStyle: context.textTheme.label.strong.copyWith(
        letterSpacing: calendarDayHeaderLetterSpacing,
      ),
      dayTextDirection: Directionality.of(context),
      dayLabels: [
        for (final weekday in [
          for (var index = 1; index <= DateTime.daysPerWeek; index++)
            DateFormat(
              'EEE',
              context.l10n.localeName,
            ).format(DateTime(2024, 1, index)).toUpperCase(),
        ])
          for (var day = 1; day <= 31; day++)
            context.l10n.commonWeekdayDayLabel(weekday, day),
      ],
      textScaler: MediaQuery.textScalerOf(context),
      horizontalPadding: context.spacing.xs * 2,
      verticalPadding: context.spacing.xxs,
      builder: (context, extent) => _CalendarTimeLabelScope(
        extent: extent,
        hourLabels: hours,
        child: child,
      ),
    );
  }
}

class _CalendarTimeLabelScope extends InheritedWidget {
  const _CalendarTimeLabelScope({
    required this.extent,
    required this.hourLabels,
    required super.child,
  });
  final List<String> hourLabels;

  final ({Size timeAxis, double dayColumnWidth}) extent;

  @override
  bool updateShouldNotify(_CalendarTimeLabelScope oldWidget) =>
      extent != oldWidget.extent ||
      !listEquals(hourLabels, oldWidget.hourLabels);
}

class _CalendarTimeLabelBuilder
    extends AbstractLayoutBuilder<({Size timeAxis, double dayColumnWidth})> {
  const _CalendarTimeLabelBuilder({
    required this.hourLabels,
    required this.hourStyle,
    required this.minuteStyle,
    required this.dayStyle,
    required this.dayLabels,
    required this.dayTextDirection,
    required this.textScaler,
    required this.horizontalPadding,
    required this.verticalPadding,
    required this.builder,
  });

  final List<String> hourLabels;
  final TextStyle hourStyle;
  final TextStyle minuteStyle;
  final TextStyle dayStyle;
  final List<String> dayLabels;
  final TextDirection dayTextDirection;
  final TextScaler textScaler;
  final double horizontalPadding;
  final double verticalPadding;
  @override
  final Widget Function(
    BuildContext context,
    ({Size timeAxis, double dayColumnWidth}) extent,
  )
  builder;

  @override
  _RenderCalendarTimeLabelBuilder createRenderObject(BuildContext context) =>
      _RenderCalendarTimeLabelBuilder(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCalendarTimeLabelBuilder renderObject,
  ) => renderObject.configuration = this;
}

class _RenderCalendarTimeLabelBuilder extends RenderProxyBox
    with
        RenderObjectWithLayoutCallbackMixin,
        RenderAbstractLayoutBuilderMixin<
          ({Size timeAxis, double dayColumnWidth}),
          RenderBox
        > {
  _RenderCalendarTimeLabelBuilder(this._configuration);

  _CalendarTimeLabelBuilder _configuration;
  ({Size timeAxis, double dayColumnWidth})? _extent;

  set configuration(_CalendarTimeLabelBuilder value) {
    if (!listEquals(_configuration.hourLabels, value.hourLabels) ||
        _configuration.hourStyle != value.hourStyle ||
        _configuration.minuteStyle != value.minuteStyle ||
        _configuration.dayStyle != value.dayStyle ||
        _configuration.dayTextDirection != value.dayTextDirection ||
        !listEquals(_configuration.dayLabels, value.dayLabels) ||
        _configuration.textScaler != value.textScaler ||
        _configuration.horizontalPadding != value.horizontalPadding ||
        _configuration.verticalPadding != value.verticalPadding) {
      _extent = null;
    }
    _configuration = value;
    markNeedsLayout();
  }

  @override
  ({Size timeAxis, double dayColumnWidth}) get layoutInfo => _extent!;

  @override
  void performLayout() {
    _extent ??= _measureLabels();
    runLayoutCallback();
    super.performLayout();
  }

  ({Size timeAxis, double dayColumnWidth}) _measureLabels() {
    final configuration = _configuration;
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: configuration.textScaler,
    );
    double width = 0;
    double height = 0;
    for (var minute = 0; minute < Duration.minutesPerHour; minute++) {
      painter
        ..text = TextSpan(
          text: minute.toString().padLeft(2, '0'),
          style: configuration.minuteStyle,
        )
        ..layout();
      width = math.max(width, painter.width);
      height = math.max(height, painter.height);
    }
    for (final label in configuration.hourLabels) {
      painter
        ..text = TextSpan(text: label, style: configuration.hourStyle)
        ..layout();
      width = math.max(width, painter.width);
      height = math.max(height, painter.height);
    }
    final timeAxis = Size(
      math.max(
        CalendarLayoutTheme.material.timeColumnWidth,
        (width + configuration.horizontalPadding).ceilToDouble(),
      ),
      (height + configuration.verticalPadding).ceilToDouble(),
    );
    painter
      ..textDirection = configuration.dayTextDirection
      ..text = TextSpan(
        text: configuration.dayLabels.join('\n'),
        style: configuration.dayStyle,
      )
      ..layout();
    final dayColumnWidth = painter.width;
    painter.dispose();
    return (
      timeAxis: timeAxis,
      dayColumnWidth: (dayColumnWidth + configuration.horizontalPadding)
          .ceilToDouble(),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    assert(
      debugCannotComputeDryLayout(
        reason: 'Time-axis layout requires building its child during layout.',
      ),
    );
    return Size.zero;
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    assert(
      debugCannotComputeDryLayout(
        reason: 'Time-axis baseline requires building its child during layout.',
      ),
    );
    return null;
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    assert(_debugCheckIntrinsicDimensions());
    return 0;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    assert(_debugCheckIntrinsicDimensions());
    return 0;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    assert(_debugCheckIntrinsicDimensions());
    return 0;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    assert(_debugCheckIntrinsicDimensions());
    return 0;
  }

  bool _debugCheckIntrinsicDimensions() {
    assert(() {
      if (!RenderObject.debugCheckingIntrinsics) {
        throw FlutterError(
          'Calendar time-axis layout cannot provide intrinsic dimensions: '
          'that would require building its child speculatively.',
        );
      }
      return true;
    }());
    return true;
  }
}

class CalendarZoomScope extends InheritedNotifier<ValueNotifier<int>> {
  const CalendarZoomScope({
    super.key,
    required ValueNotifier<int> zoom,
    required super.child,
  }) : super(notifier: zoom);

  static ValueNotifier<int>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CalendarZoomScope>()?.notifier;
}

class CalendarZoomLevel {
  static const int compactIndex = 0;
  static const int defaultIndex = 1;

  const CalendarZoomLevel({
    required this.hourHeight,
    required this.daySubdivisions,
    required this.label,
  });

  final double hourHeight;
  final int daySubdivisions;
  final String label;

  String localizedLabel(AppLocalizations l10n) => switch (label) {
    _calendarZoomLabelCompact => l10n.calendarZoomLabelCompact,
    _calendarZoomLabelComfort => l10n.calendarZoomLabelComfort,
    _calendarZoomLabelExpanded => l10n.calendarZoomLabelExpanded,
    _ => label,
  };
}

const List<CalendarZoomLevel> kCalendarZoomLevels = <CalendarZoomLevel>[
  CalendarZoomLevel(
    hourHeight: 64,
    daySubdivisions: 4,
    label: _calendarZoomLabelCompact,
  ),
  CalendarZoomLevel(
    hourHeight: 120,
    daySubdivisions: 4,
    label: _calendarZoomLabelComfort,
  ),
  CalendarZoomLevel(
    hourHeight: 184,
    daySubdivisions: 4,
    label: _calendarZoomLabelExpanded,
  ),
];

List<CalendarZoomLevel> calendarZoomLevelsFromContext(BuildContext context) {
  final sizing = context.sizing;
  return <CalendarZoomLevel>[
    CalendarZoomLevel(
      hourHeight: sizing.calendarZoomCompactHourHeight,
      daySubdivisions: 4,
      label: _calendarZoomLabelCompact,
    ),
    CalendarZoomLevel(
      hourHeight: sizing.calendarZoomComfortHourHeight,
      daySubdivisions: 4,
      label: _calendarZoomLabelComfort,
    ),
    CalendarZoomLevel(
      hourHeight: sizing.calendarZoomExpandedHourHeight,
      daySubdivisions: 4,
      label: _calendarZoomLabelExpanded,
    ),
  ];
}

const String _calendarZoomLabelCompact = 'compact';
const String _calendarZoomLabelComfort = 'comfort';
const String _calendarZoomLabelExpanded = 'expanded';

const Duration _overlapFallbackDuration = Duration(hours: 1);

class CalendarLayoutMetrics {
  const CalendarLayoutMetrics({
    required this.hourHeight,
    required this.slotHeight,
    required this.minutesPerSlot,
    required this.slotsPerHour,
  });

  final double hourHeight;
  final double slotHeight;
  final int minutesPerSlot;
  final int slotsPerHour;

  double heightForDuration(Duration duration) {
    final double totalMinutes =
        duration.inMicroseconds / Duration.microsecondsPerMinute;
    final double normalizedMinutes = math.max(
      totalMinutes,
      minutesPerSlot.toDouble(),
    );
    return (normalizedMinutes / minutesPerSlot) * slotHeight;
  }

  double verticalOffsetForMinutes(double minutesFromStart) {
    final double slots = minutesFromStart / minutesPerSlot;
    return slots * slotHeight;
  }
}

class CalendarTaskLayout {
  const CalendarTaskLayout({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.clampedStart,
    required this.clampedEnd,
    required this.spanDays,
  });

  final double left;
  final double top;
  final double width;
  final double height;
  final DateTime clampedStart;
  final DateTime clampedEnd;
  final int spanDays;
}

CalendarLayoutMetrics resolveCalendarLayoutMetrics({
  required CalendarLayoutTheme theme,
  required List<CalendarZoomLevel> zoomLevels,
  required int zoomIndex,
  required bool isDayView,
  required double availableHeight,
  bool allowDayViewZoom = false,
}) {
  final CalendarZoomLevel zoom = zoomLevels[zoomIndex];
  final bool useDayViewTheme = isDayView && !allowDayViewZoom;
  final int subdivisions = useDayViewTheme
      ? theme.dayViewSubdivisions
      : zoom.daySubdivisions;
  final double desiredHourHeight = math.max(
    useDayViewTheme ? theme.dayViewHourHeight : zoom.hourHeight,
    theme.minimumSlotHeight * subdivisions,
  );
  final double baseSlotHeight = desiredHourHeight / subdivisions;
  final int totalSlots = theme.visibleHourRows * subdivisions;

  if (!availableHeight.isFinite || availableHeight <= 0) {
    return CalendarLayoutMetrics(
      hourHeight: desiredHourHeight,
      slotHeight: baseSlotHeight,
      minutesPerSlot: (60 / subdivisions).round(),
      slotsPerHour: subdivisions,
    );
  }

  final double minRequiredHeight = totalSlots * baseSlotHeight;
  if (availableHeight <= minRequiredHeight) {
    return CalendarLayoutMetrics(
      hourHeight: desiredHourHeight,
      slotHeight: baseSlotHeight,
      minutesPerSlot: (60 / subdivisions).round(),
      slotsPerHour: subdivisions,
    );
  }

  final double slotHeight = availableHeight / totalSlots;
  final double resolvedHourHeight = isDayView
      ? math.max<double>(desiredHourHeight, slotHeight * subdivisions)
      : math.max<double>(desiredHourHeight, slotHeight);

  return CalendarLayoutMetrics(
    hourHeight: resolvedHourHeight,
    slotHeight: math.max<double>(baseSlotHeight, slotHeight),
    minutesPerSlot: (60 / subdivisions).round(),
    slotsPerHour: subdivisions,
  );
}

double calendarEventLeftOffset({
  required CalendarLayoutTheme theme,
  required double dayWidth,
  required OverlapInfo overlap,
}) {
  final totalColumns = math.max(1, overlap.totalColumns);
  final columnWidth = dayWidth / totalColumns;
  final double inset = theme.eventHorizontalInset;

  double offset = columnWidth * overlap.columnIndex;
  if (totalColumns == 1 || overlap.columnIndex == 0) {
    offset += inset;
  }
  return offset;
}

double calendarEventWidth({
  required CalendarLayoutTheme theme,
  required double dayWidth,
  required OverlapInfo overlap,
  required bool isDayView,
  required int spanDays,
}) {
  final totalColumns = math.max(1, overlap.totalColumns);
  final columnWidth = dayWidth / totalColumns;
  final double inset = theme.eventHorizontalInset;
  final int effectiveSpan = math.max(1, spanDays);

  double width = columnWidth * effectiveSpan;

  if (totalColumns == 1) {
    width -= inset * 2;
  } else {
    final bool touchesLeftEdge = overlap.columnIndex == 0;
    final bool touchesRightEdge =
        overlap.columnIndex + effectiveSpan >= totalColumns;
    if (touchesLeftEdge) {
      width -= inset;
    }
    if (touchesRightEdge) {
      width -= inset;
    }
  }

  width = math.max(width, theme.eventMinWidth);

  if (isDayView) {
    return width;
  }

  final double adjustedWidth = width - (theme.eventColumnGap * 2);
  return math.max(adjustedWidth, theme.eventMinWidth);
}

double calendarClampEventHeight({
  required CalendarLayoutTheme theme,
  required double rawHeight,
}) {
  return math.max(theme.eventMinHeight, rawHeight);
}

double calendarComputeNarrowedWidth({
  required CalendarLayoutTheme theme,
  required double slotWidth,
  required double baselineWidth,
}) {
  final double effectiveSlotWidth = math.max(
    slotWidth - (theme.eventColumnGap * 2),
    0.0,
  );
  final double thresholdWidth =
      effectiveSlotWidth * theme.narrowedWidthThresholdFactor;

  if (baselineWidth <= thresholdWidth) {
    return baselineWidth;
  }

  final double narrowed = effectiveSlotWidth * theme.narrowedWidthFactor;
  final double minimumAllowed = math.min(theme.eventMinWidth, baselineWidth);
  return narrowed.clamp(minimumAllowed, baselineWidth);
}

CalendarTaskLayout? resolveCalendarTaskLayout({
  required CalendarLayoutTheme theme,
  required CalendarTask task,
  required DateTime dayDate,
  required DateTime weekStartDate,
  required DateTime weekEndDate,
  required bool isDayView,
  required int startHour,
  required int endHour,
  required double dayWidth,
  required CalendarLayoutMetrics metrics,
  required OverlapInfo overlap,
}) {
  final DateTime? scheduledTime = task.scheduledTime;
  if (scheduledTime == null) {
    return null;
  }

  final DateTime eventStartDate = DateTime(
    scheduledTime.year,
    scheduledTime.month,
    scheduledTime.day,
  );
  DateTime? effectiveEnd = task.effectiveEndDate;
  effectiveEnd ??= task.duration != null
      ? scheduledTime.add(task.duration!)
      : null;
  final DateTime layoutEndReference = effectiveEnd == null
      ? scheduledTime
      : _normalizeEndBoundary(scheduledTime, effectiveEnd);
  final DateTime eventEndDate = DateTime(
    layoutEndReference.year,
    layoutEndReference.month,
    layoutEndReference.day,
  );

  final DateTime clampedWeekStart = eventStartDate.isBefore(weekStartDate)
      ? weekStartDate
      : eventStartDate;
  final DateTime clampedWeekEnd = eventEndDate.isAfter(weekEndDate)
      ? weekEndDate
      : eventEndDate;

  if (dayDate.isAfter(clampedWeekEnd) || dayDate.isBefore(clampedWeekStart)) {
    return null;
  }

  if (!isDayView && !DateUtils.isSameDay(dayDate, clampedWeekStart)) {
    return null;
  }

  final int minuteDelta =
      (scheduledTime.hour * 60 + scheduledTime.minute) - (startHour * 60);
  if (minuteDelta < 0) {
    return null;
  }

  if (scheduledTime.hour > endHour) {
    return null;
  }

  final double minutesFromStart = minuteDelta.toDouble();
  final double topOffset = metrics.verticalOffsetForMinutes(minutesFromStart);
  final Duration duration = task.duration ?? const Duration(hours: 1);
  final double height = calendarClampEventHeight(
    theme: theme,
    rawHeight: metrics.heightForDuration(duration),
  );

  final int spanDays = isDayView
      ? 1
      : ((clampedWeekEnd.difference(clampedWeekStart).inDays + 1).clamp(1, 7));

  final double left = calendarEventLeftOffset(
    theme: theme,
    dayWidth: dayWidth,
    overlap: overlap,
  );

  final double width = calendarEventWidth(
    theme: theme,
    dayWidth: dayWidth,
    overlap: overlap,
    isDayView: isDayView,
    spanDays: spanDays,
  );

  return CalendarTaskLayout(
    left: left,
    top: topOffset,
    width: width,
    height: height,
    clampedStart: clampedWeekStart,
    clampedEnd: clampedWeekEnd,
    spanDays: spanDays,
  );
}

DateTime _normalizeEndBoundary(DateTime start, DateTime candidate) {
  if (_isExactMidnight(candidate) && candidate.isAfter(start)) {
    return candidate.subtract(const Duration(microseconds: 1));
  }
  return candidate;
}

bool _isExactMidnight(DateTime value) =>
    value.hour == 0 &&
    value.minute == 0 &&
    value.second == 0 &&
    value.millisecond == 0 &&
    value.microsecond == 0;

class OverlapInfo {
  const OverlapInfo({required this.columnIndex, required this.totalColumns});

  final int columnIndex;
  final int totalColumns;
}

class _OverlapCandidate {
  const _OverlapCandidate({
    required this.taskId,
    required this.start,
    required this.end,
  });

  final String taskId;
  final DateTime start;
  final DateTime end;
}

DateTime _stripSubMinute(DateTime value) {
  return DateTime.utc(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
  );
}

DateTime _resolveOverlapEnd(CalendarTask task, DateTime start) {
  final DateTime? effectiveEnd = task.effectiveEndDate;
  if (effectiveEnd != null && effectiveEnd.isAfter(start)) {
    return effectiveEnd;
  }
  final Duration resolvedDuration = task.duration ?? _overlapFallbackDuration;
  if (resolvedDuration <= Duration.zero) {
    return start;
  }
  return start.add(resolvedDuration);
}

Map<String, OverlapInfo> calculateOverlapColumns(List<CalendarTask> tasks) {
  return calculateTimedOverlapColumns(
    tasks.where((task) => task.scheduledTime != null).map((task) {
      final DateTime scheduled = task.scheduledTime!;
      return (
        id: task.id,
        start: scheduled,
        end: _resolveOverlapEnd(task, scheduled),
      );
    }),
  );
}

Map<String, OverlapInfo> calculateTimedOverlapColumns(
  Iterable<({String id, DateTime start, DateTime end})> entries,
) {
  final List<_OverlapCandidate> sortedTasks = entries.map((entry) {
    final DateTime normalizedStart = _stripSubMinute(entry.start);
    final DateTime normalizedEnd = _stripSubMinute(entry.end);
    return _OverlapCandidate(
      taskId: entry.id,
      start: normalizedStart,
      end: normalizedEnd.isAfter(normalizedStart)
          ? normalizedEnd
          : normalizedStart,
    );
  }).toList()..sort((a, b) => a.start.compareTo(b.start));

  final active = SplayTreeSet<({DateTime end, int columnIndex})>((a, b) {
    final int endOrder = a.end.compareTo(b.end);
    return endOrder != 0 ? endOrder : a.columnIndex.compareTo(b.columnIndex);
  });
  final freeColumns = SplayTreeSet<int>();
  final placements = <String, ({int columnIndex, int index, DateTime end})>{};
  final int count = sortedTasks.length;
  final List<int> peakCounts = List<int>.filled(count * 2, 0);
  var nextColumn = 0;

  for (var index = 0; index < count; index++) {
    final _OverlapCandidate task = sortedTasks[index];
    while (active.isNotEmpty && !active.first.end.isAfter(task.start)) {
      final expired = active.first;
      active.remove(expired);
      freeColumns.add(expired.columnIndex);
    }
    final int columnIndex;
    if (freeColumns.isEmpty) {
      columnIndex = nextColumn++;
    } else {
      columnIndex = freeColumns.first;
      freeColumns.remove(columnIndex);
    }
    active.add((end: task.end, columnIndex: columnIndex));
    peakCounts[count + index] = active.length;

    final previous = placements[task.taskId];
    placements[task.taskId] = (
      columnIndex: columnIndex,
      index: index,
      end: previous != null && previous.end.isAfter(task.end)
          ? previous.end
          : task.end,
    );
  }

  for (var index = count - 1; index > 0; index--) {
    peakCounts[index] = math.max(
      peakCounts[index * 2],
      peakCounts[index * 2 + 1],
    );
  }
  return placements.map((id, placement) {
    var low = placement.index;
    var high = count;
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      if (sortedTasks[middle].start.isBefore(placement.end)) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    var left = count + placement.index;
    int right = count + math.max(placement.index + 1, low);
    var totalColumns = 0;
    while (left < right) {
      if (left.isOdd) {
        totalColumns = math.max(totalColumns, peakCounts[left++]);
      }
      if (right.isOdd) {
        totalColumns = math.max(totalColumns, peakCounts[--right]);
      }
      left ~/= 2;
      right ~/= 2;
    }
    return MapEntry(
      id,
      OverlapInfo(
        columnIndex: placement.columnIndex,
        totalColumns: totalColumns,
      ),
    );
  });
}
