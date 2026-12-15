// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:axichat/src/app.dart';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/grid/calendar_layout.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/grid/calendar_task_geometry.dart';
import 'package:axichat/src/calendar/view/grid/calendar_task_surface.dart';
import 'package:axichat/src/calendar/view/availability/calendar_free_busy_style.dart';

class CalendarSurfaceController {
  RenderCalendarSurface? _renderObject;
  final List<VoidCallback> _geometryListeners = <VoidCallback>[];
  bool _geometryDirty = false;

  void _attach(RenderCalendarSurface renderObject) {
    _renderObject = renderObject;
  }

  void _detach(RenderCalendarSurface renderObject) {
    if (_renderObject == renderObject) {
      _renderObject = null;
    }
  }

  void addGeometryListener(VoidCallback listener) {
    _geometryListeners.add(listener);
  }

  void removeGeometryListener(VoidCallback listener) {
    _geometryListeners.remove(listener);
  }

  void _markGeometryDirty() {
    _geometryDirty = true;
  }

  void _dispatchGeometryChanged() {
    if (!_geometryDirty) {
      return;
    }
    _geometryDirty = false;
    _notifyGeometryChanged();
  }

  void _notifyGeometryChanged() {
    if (_geometryListeners.isEmpty) {
      return;
    }
    final callbacks = List<VoidCallback>.from(_geometryListeners);
    for (final callback in callbacks) {
      callback();
    }
  }

  CalendarTaskGeometry? geometryForTask(String taskId) =>
      _renderObject?.geometryForTask(taskId);

  Rect? localRectForTask(String taskId) =>
      _renderObject?.localRectForTask(taskId);

  Rect? globalRectForTask(String taskId) =>
      _renderObject?.globalRectForTask(taskId);

  DateTime? slotForOffset(Offset localOffset) =>
      _renderObject?.slotForOffset(localOffset);

  void repaintClock() => _activeSurface?.markNeedsPaint();

  void updateDragPreview(DragPreview? preview) {
    final RenderCalendarSurface? surface = _activeSurface;
    if (surface == null) {
      return;
    }
    surface.dragPreview = preview;
  }

  CalendarLayoutMetrics? get resolvedMetrics => _renderObject?.metrics;

  bool containsCalendarItemAt(Offset localPosition) =>
      _renderObject?.containsCalendarItemAt(localPosition) ?? false;

  Rect? columnBoundsForDate(DateTime date) =>
      _renderObject?.columnBoundsForDate(date);

  double? columnWidthForOffset(Offset localOffset) =>
      _renderObject?.columnWidthForOffset(localOffset);

  RenderCalendarSurface? get _activeSurface {
    final RenderCalendarSurface? surface = _renderObject;
    if (surface == null || !surface.attached) {
      return null;
    }
    return surface;
  }

  bool dispatchDragPayloadUpdate(
    CalendarDragPayload payload,
    Offset globalPosition,
  ) {
    final RenderCalendarSurface? surface = _activeSurface;
    if (surface == null) {
      return false;
    }
    surface.handleDragPayloadUpdate(payload, globalPosition);
    return true;
  }

  bool dispatchDragPayloadDrop(
    CalendarDragPayload payload,
    Offset globalPosition,
  ) {
    final RenderCalendarSurface? surface = _activeSurface;
    if (surface == null) {
      return false;
    }
    surface.handleDragPayloadDrop(payload, globalPosition);
    return true;
  }

  bool dispatchDragPayloadExit(CalendarDragPayload payload) {
    final RenderCalendarSurface? surface = _activeSurface;
    if (surface == null) {
      return false;
    }
    surface.handleDragPayloadExit(payload);
    return true;
  }

  bool dispatchActiveDragUpdate(
    Offset globalPosition, {
    bool markDragMoved = true,
  }) {
    final RenderCalendarSurface? surface = _activeSurface;
    if (surface == null) {
      return false;
    }
    return surface.dispatchActiveDragUpdate(
      globalPosition,
      markDragMoved: markDragMoved,
    );
  }
}

@immutable
class CalendarDayColumn {
  const CalendarDayColumn({required this.date});

  final DateTime date;

  DateTime get normalizedDate => DateTime(date.year, date.month, date.day);
}

typedef CalendarSurfacePaintCallback = void Function();

@immutable
class CalendarSurfaceDragUpdateDetails {
  const CalendarSurfaceDragUpdateDetails({
    required this.slotStart,
    required this.localPosition,
    required this.globalPosition,
    required this.columnWidth,
    required this.previewStart,
    required this.previewDuration,
    this.hoverTaskId,
    this.narrowedWidth,
    this.overlapsScheduled = false,
    this.shouldNarrowWidth = false,
    this.forceCenterPointer = false,
  });

  final DateTime slotStart;
  final Offset localPosition;
  final Offset globalPosition;
  final double? columnWidth;
  final DateTime previewStart;
  final Duration previewDuration;
  final String? hoverTaskId;
  final double? narrowedWidth;
  final bool overlapsScheduled;
  final bool shouldNarrowWidth;
  final bool forceCenterPointer;
}

@immutable
class CalendarSurfaceDragEndDetails {
  const CalendarSurfaceDragEndDetails({
    required this.slotStart,
    required this.globalPosition,
  });

  final DateTime slotStart;
  final Offset globalPosition;
}

class CalendarRenderSurface extends MultiChildRenderObjectWidget {
  const CalendarRenderSurface({
    super.key,
    required super.children,
    required this.columns,
    required this.startHour,
    required this.endHour,
    required this.zoomIndex,
    required this.zoomLevels,
    required this.allowDayViewZoom,
    required this.weekStartDate,
    required this.weekEndDate,
    required this.layoutTheme,
    required this.controller,
    required this.verticalScrollController,
    required this.minutesPerStep,
    required this.timeLabelInset,
    this.displayTimeZone = const DisplayTimeZone.device(),
    this.collection,
    required this.interactionController,
    required this.availabilityWindows,
    required this.availabilityOverlays,
    this.hoveredSlot,
    this.dragPreview,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragExit,
    this.onDragAutoScroll,
    this.onDragAutoScrollStop,
    this.isTaskDragInProgress,
    this.onGeometryChanged,
  });

  final List<CalendarDayColumn> columns;
  final int startHour;
  final int endHour;
  final int zoomIndex;
  final List<CalendarZoomLevel> zoomLevels;
  final bool allowDayViewZoom;
  final DateTime weekStartDate;
  final DateTime weekEndDate;
  final CalendarLayoutTheme layoutTheme;
  final CalendarSurfaceController controller;
  final ScrollController verticalScrollController;
  final int minutesPerStep;
  final double timeLabelInset;
  final DisplayTimeZone displayTimeZone;
  final CalendarCollection? collection;
  final TaskInteractionController interactionController;
  final List<CalendarAvailabilityWindow> availabilityWindows;
  final List<CalendarAvailabilityOverlay> availabilityOverlays;
  final DateTime? hoveredSlot;
  final DragPreview? dragPreview;
  final ValueChanged<CalendarSurfaceDragUpdateDetails>? onDragUpdate;
  final ValueChanged<CalendarSurfaceDragEndDetails>? onDragEnd;
  final VoidCallback? onDragExit;
  final ValueChanged<Offset>? onDragAutoScroll;
  final VoidCallback? onDragAutoScrollStop;
  final ValueGetter<bool>? isTaskDragInProgress;
  final VoidCallback? onGeometryChanged;

  @override
  RenderCalendarSurface createRenderObject(BuildContext context) {
    return RenderCalendarSurface(
      columns: columns,
      startHour: startHour,
      endHour: endHour,
      zoomIndex: zoomIndex,
      zoomLevels: zoomLevels,
      allowDayViewZoom: allowDayViewZoom,
      weekStartDate: weekStartDate,
      weekEndDate: weekEndDate,
      layoutTheme: layoutTheme,
      controller: controller,
      verticalScrollController: verticalScrollController,
      minutesPerStep: minutesPerStep,
      timeLabelInset: timeLabelInset,
      displayTimeZone: displayTimeZone,
      collection: collection,
      interactionController: interactionController,
      availabilityWindows: availabilityWindows,
      availabilityOverlays: availabilityOverlays,
      hoveredSlot: hoveredSlot,
      devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0,
      textScaler: MediaQuery.textScalerOf(context),
      hourLabels: CalendarTimeLabelLayout.hoursOf(context),
      hourLabelStyle: CalendarTimeLabelLayout.hourStyleOf(context),
      minuteLabelStyle: context.textTheme.labelSm,
      dragPreview: dragPreview,
      onDragUpdate: onDragUpdate,
      onDragEnd: onDragEnd,
      onDragExit: onDragExit,
      onDragAutoScroll: onDragAutoScroll,
      onDragAutoScrollStop: onDragAutoScrollStop,
      isTaskDragInProgress: isTaskDragInProgress,
      onGeometryChanged: onGeometryChanged,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderCalendarSurface renderObject,
  ) {
    renderObject
      ..columns = columns
      ..startHour = startHour
      ..endHour = endHour
      ..zoomIndex = zoomIndex
      ..zoomLevels = zoomLevels
      ..allowDayViewZoom = allowDayViewZoom
      ..weekStartDate = weekStartDate
      ..weekEndDate = weekEndDate
      ..layoutTheme = layoutTheme
      ..controller = controller
      ..verticalScrollController = verticalScrollController
      ..minutesPerStep = minutesPerStep
      ..timeLabelInset = timeLabelInset
      ..displayTimeZone = displayTimeZone
      ..collection = collection
      ..interactionController = interactionController
      ..availabilityWindows = availabilityWindows
      ..availabilityOverlays = availabilityOverlays
      ..hoveredSlot = hoveredSlot
      ..devicePixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0
      ..textScaler = MediaQuery.textScalerOf(context)
      ..hourLabels = CalendarTimeLabelLayout.hoursOf(context)
      ..hourLabelStyle = CalendarTimeLabelLayout.hourStyleOf(context)
      ..minuteLabelStyle = context.textTheme.labelSm
      ..dragPreview = dragPreview
      ..onDragUpdate = onDragUpdate
      ..onDragEnd = onDragEnd
      ..onDragExit = onDragExit
      ..onDragAutoScroll = onDragAutoScroll
      ..onDragAutoScrollStop = onDragAutoScrollStop
      ..isTaskDragInProgress = isTaskDragInProgress
      ..onGeometryChanged = onGeometryChanged;
  }
}

class CalendarSurfaceTaskEntry
    extends ParentDataWidget<CalendarSurfaceParentData> {
  const CalendarSurfaceTaskEntry({
    super.key,
    required this.task,
    required this.bindings,
    required super.child,
  });

  final CalendarTask task;
  final CalendarTaskEntryBindings bindings;

  @override
  void applyParentData(RenderObject renderObject) {
    final parentData = renderObject.parentData as CalendarSurfaceParentData;
    bool needsLayout = false;
    final previous = parentData.task;
    if (previous != task ||
        (!identical(previous, task) &&
            (previous?.scheduledTime?.copyWith(isUtc: true) !=
                    task.scheduledTime?.copyWith(isUtc: true) ||
                previous?.effectiveEndDate?.copyWith(isUtc: true) !=
                    task.effectiveEndDate?.copyWith(isUtc: true)))) {
      parentData.task = task;
      needsLayout = true;
    }
    if (parentData.meeting != null || parentData.meetingDate != null) {
      parentData
        ..meeting = null
        ..meetingDate = null;
      needsLayout = true;
    }
    if (!identical(parentData.bindings, bindings)) {
      parentData.bindings = bindings;
    }

    if (needsLayout) {
      final parent = renderObject.parent;
      if (parent is RenderObject) {
        parent.markNeedsLayout();
      }
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => CalendarRenderSurface;
}

class CalendarSurfaceMeetingEntry
    extends ParentDataWidget<CalendarSurfaceParentData> {
  const CalendarSurfaceMeetingEntry({
    super.key,
    required this.meeting,
    required this.date,
    required super.child,
  });

  final MeetingOccurrence meeting;
  final DateTime date;

  @override
  void applyParentData(RenderObject renderObject) {
    final CalendarSurfaceParentData parentData =
        renderObject.parentData! as CalendarSurfaceParentData;
    if (parentData.meeting == meeting &&
        parentData.meetingDate == date &&
        parentData.task == null &&
        parentData.bindings == null) {
      return;
    }
    parentData
      ..meeting = meeting
      ..meetingDate = date
      ..task = null
      ..bindings = null;
    final RenderObject? parent = renderObject.parent;
    parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => CalendarRenderSurface;
}

class CalendarSurfaceParentData extends ContainerBoxParentData<RenderBox> {
  CalendarTask? task;
  MeetingOccurrence? meeting;
  DateTime? meetingDate;
  CalendarTaskEntryBindings? bindings;
  CalendarTaskGeometry geometry = CalendarTaskGeometry.empty;
}

class _DayColumnGeometry {
  const _DayColumnGeometry({required this.date, required this.bounds});

  final DateTime date;
  final Rect bounds;

  bool contains(DateTime target) =>
      date.year == target.year &&
      date.month == target.month &&
      date.day == target.day;
}

class _TaskHit {
  const _TaskHit({required this.task, required this.geometry});

  final CalendarTask task;
  final CalendarTaskGeometry geometry;
}

class _DragLayoutOverride {
  const _DragLayoutOverride({required this.rect, required this.columnDate});

  final Rect rect;
  final DateTime columnDate;
}

class _PreviewMetrics {
  const _PreviewMetrics({required this.start, required this.duration});

  final DateTime start;
  final Duration duration;
}

bool _rectContainsInclusive(Rect rect, Offset point) {
  return point.dx >= rect.left &&
      point.dx < rect.right &&
      point.dy >= rect.top &&
      point.dy <= rect.bottom;
}

class RenderCalendarSurface extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, CalendarSurfaceParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, CalendarSurfaceParentData> {
  RenderCalendarSurface({
    required List<CalendarDayColumn> columns,
    required int startHour,
    required int endHour,
    required int zoomIndex,
    required List<CalendarZoomLevel> zoomLevels,
    required bool allowDayViewZoom,
    required DateTime weekStartDate,
    required DateTime weekEndDate,
    required CalendarLayoutTheme layoutTheme,
    required CalendarSurfaceController controller,
    required ScrollController verticalScrollController,
    required int minutesPerStep,
    required double timeLabelInset,
    DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
    required TaskInteractionController interactionController,
    CalendarCollection? collection,
    required List<CalendarAvailabilityWindow> availabilityWindows,
    required List<CalendarAvailabilityOverlay> availabilityOverlays,
    DateTime? hoveredSlot,
    required double devicePixelRatio,
    required TextScaler textScaler,
    required List<String> hourLabels,
    required TextStyle hourLabelStyle,
    required TextStyle minuteLabelStyle,
    DragPreview? dragPreview,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragExit,
    this.onDragAutoScroll,
    this.onDragAutoScrollStop,
    this.isTaskDragInProgress,
    this.onGeometryChanged,
  }) : _columns = columns,
       _startHour = startHour,
       _endHour = endHour,
       _zoomIndex = zoomIndex,
       _zoomLevels = zoomLevels,
       _allowDayViewZoom = allowDayViewZoom,
       _weekStartDate = weekStartDate,
       _weekEndDate = weekEndDate,
       _layoutTheme = layoutTheme,
       _controller = controller,
       _verticalScrollController = verticalScrollController,
       _minutesPerStep = minutesPerStep,
       _timeLabelInset = timeLabelInset,
       _displayTimeZone = displayTimeZone,
       _collection = collection,
       _interactionController = interactionController,
       _availabilityWindows = availabilityWindows,
       _availabilityOverlays = availabilityOverlays,
       _hoveredSlot = hoveredSlot,
       _devicePixelRatio = devicePixelRatio,
       _textScaler = textScaler,
       _hourLabels = hourLabels,
       _hourLabelStyle = hourLabelStyle,
       _minuteLabelStyle = minuteLabelStyle,
       _dragPreview = dragPreview;

  DisplayTimeZone _displayTimeZone;
  CalendarCollection? _collection;

  set collection(CalendarCollection? value) {
    if (_collection == value) return;
    _collection = value;
    markNeedsPaint();
  }

  set displayTimeZone(DisplayTimeZone value) {
    if (_displayTimeZone == value) return;
    _displayTimeZone = value;
    markNeedsLayout();
  }

  TextScaler get textScaler => _textScaler;
  TextScaler _textScaler;
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    markNeedsPaint();
  }

  List<String> _hourLabels;
  set hourLabels(List<String> labels) {
    if (listEquals(_hourLabels, labels)) return;
    _hourLabels = labels;
    markNeedsPaint();
  }

  TextStyle get hourLabelStyle => _hourLabelStyle;
  TextStyle _hourLabelStyle;
  set hourLabelStyle(TextStyle value) {
    if (value == _hourLabelStyle) return;
    _hourLabelStyle = value;
    markNeedsPaint();
  }

  TextStyle get minuteLabelStyle => _minuteLabelStyle;
  TextStyle _minuteLabelStyle;
  set minuteLabelStyle(TextStyle value) {
    if (value == _minuteLabelStyle) return;
    _minuteLabelStyle = value;
    markNeedsPaint();
  }

  bool _geometryDispatchPending = false;

  List<CalendarDayColumn> get columns => _columns;
  List<CalendarDayColumn> _columns;
  set columns(List<CalendarDayColumn> value) {
    if (_columns == value) return;
    _columns = value;
    markNeedsLayout();
  }

  int get startHour => _startHour;
  int _startHour;
  set startHour(int value) {
    if (_startHour == value) return;
    _startHour = value;
    markNeedsLayout();
  }

  int get endHour => _endHour;
  int _endHour;
  set endHour(int value) {
    if (_endHour == value) return;
    _endHour = value;
    markNeedsLayout();
  }

  int get zoomIndex => _zoomIndex;
  int _zoomIndex;
  set zoomIndex(int value) {
    if (_zoomIndex == value) return;
    _zoomIndex = value;
    markNeedsLayout();
  }

  List<CalendarZoomLevel> get zoomLevels => _zoomLevels;
  List<CalendarZoomLevel> _zoomLevels;
  set zoomLevels(List<CalendarZoomLevel> value) {
    if (listEquals(_zoomLevels, value)) return;
    _zoomLevels = value;
    markNeedsLayout();
  }

  bool get allowDayViewZoom => _allowDayViewZoom;
  bool _allowDayViewZoom;
  set allowDayViewZoom(bool value) {
    if (_allowDayViewZoom == value) return;
    _allowDayViewZoom = value;
    markNeedsLayout();
  }

  DateTime get weekStartDate => _weekStartDate;
  DateTime _weekStartDate;
  set weekStartDate(DateTime value) {
    if (_weekStartDate == value) return;
    _weekStartDate = value;
    markNeedsLayout();
  }

  DateTime get weekEndDate => _weekEndDate;
  DateTime _weekEndDate;
  set weekEndDate(DateTime value) {
    if (_weekEndDate == value) return;
    _weekEndDate = value;
    markNeedsLayout();
  }

  CalendarLayoutTheme get layoutTheme => _layoutTheme;
  CalendarLayoutTheme _layoutTheme;
  set layoutTheme(CalendarLayoutTheme value) {
    if (_layoutTheme == value) return;
    _layoutTheme = value;
    markNeedsLayout();
  }

  CalendarSurfaceController? get controller => _controller;
  CalendarSurfaceController? _controller;
  set controller(CalendarSurfaceController? value) {
    if (identical(_controller, value)) {
      return;
    }
    _controller?._detach(this);
    _controller = value;
    _controller?._attach(this);
  }

  ScrollController? get verticalScrollController => _verticalScrollController;
  ScrollController? _verticalScrollController;
  set verticalScrollController(ScrollController? value) {
    if (identical(_verticalScrollController, value)) {
      return;
    }
    _verticalScrollController = value;
  }

  int get minutesPerStep => _minutesPerStep;
  int _minutesPerStep;
  set minutesPerStep(int value) {
    if (_minutesPerStep == value) {
      return;
    }
    _minutesPerStep = value;
  }

  double get timeLabelInset => _timeLabelInset;
  double _timeLabelInset;
  set timeLabelInset(double value) {
    if (_timeLabelInset == value) {
      return;
    }
    _timeLabelInset = value;
    markNeedsPaint();
  }

  TaskInteractionController? get interactionController =>
      _interactionController;
  TaskInteractionController? _interactionController;
  set interactionController(TaskInteractionController? value) {
    if (identical(_interactionController, value)) {
      return;
    }
    _interactionController = value;
    markNeedsPaint();
  }

  List<CalendarAvailabilityWindow> get availabilityWindows =>
      _availabilityWindows;
  List<CalendarAvailabilityWindow> _availabilityWindows;
  set availabilityWindows(List<CalendarAvailabilityWindow> value) {
    if (identical(_availabilityWindows, value)) {
      return;
    }
    _availabilityWindows = value;
    markNeedsPaint();
  }

  List<CalendarAvailabilityOverlay> get availabilityOverlays =>
      _availabilityOverlays;
  List<CalendarAvailabilityOverlay> _availabilityOverlays;
  set availabilityOverlays(List<CalendarAvailabilityOverlay> value) {
    if (identical(_availabilityOverlays, value)) {
      return;
    }
    _availabilityOverlays = value;
    markNeedsPaint();
  }

  DateTime? get hoveredSlot => _hoveredSlot;
  DateTime? _hoveredSlot;
  set hoveredSlot(DateTime? value) {
    if (_slotsMatch(_hoveredSlot, value)) {
      return;
    }
    _hoveredSlot = value;
    markNeedsPaint();
  }

  DragPreview? get dragPreview => _dragPreview;
  DragPreview? _dragPreview;
  set dragPreview(DragPreview? value) {
    if (_dragPreview == value) {
      return;
    }
    _dragPreview = value;
    markNeedsLayout();
  }

  ValueChanged<CalendarSurfaceDragUpdateDetails>? onDragUpdate;
  ValueChanged<CalendarSurfaceDragEndDetails>? onDragEnd;
  VoidCallback? onDragExit;
  ValueChanged<Offset>? onDragAutoScroll;
  VoidCallback? onDragAutoScrollStop;
  ValueGetter<bool>? isTaskDragInProgress;
  VoidCallback? onGeometryChanged;

  double get devicePixelRatio => _devicePixelRatio;
  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) return;
    _devicePixelRatio = value;
    markNeedsPaint();
  }

  CalendarLayoutMetrics? get metrics => _metrics;
  CalendarLayoutMetrics? _metrics;

  final Map<String, CalendarTaskGeometry> _taskGeometries =
      <String, CalendarTaskGeometry>{};
  final List<_DayColumnGeometry> _dayGeometries = <_DayColumnGeometry>[];
  static const double _availabilityOverlayAlpha = 0.32;
  static const double _availabilityWindowAlpha = 0.2;
  static const double _availabilityOverlayInset = 1.0;
  static const double _availabilityOverlayMinHeight = 1.0;
  static const double _availabilityOverlayMinWidth = 0.0;
  static const Duration _availabilityOverlayEndEpsilon = Duration(
    microseconds: 1,
  );
  int? _activePointerId;
  String? _currentHoverTaskId;

  bool get _isDragInProgress => isTaskDragInProgress?.call() ?? false;

  void _updateHoverTask(String? taskId) {
    if (_currentHoverTaskId == taskId) {
      return;
    }
    _currentHoverTaskId = taskId;
    _interactionController?.setDropHoverTaskId(taskId);
  }

  _TaskHit? _taskHitTest(Offset localPosition) {
    RenderBox? child = firstChild;
    while (child != null) {
      final parentData = child.parentData as CalendarSurfaceParentData;
      final CalendarTask? task = parentData.task;
      final CalendarTaskGeometry geometry = parentData.geometry;
      if (task != null &&
          geometry.rect.width > 0 &&
          geometry.rect.height > 0 &&
          geometry.rect.contains(localPosition)) {
        return _TaskHit(task: task, geometry: geometry);
      }
      child = childAfter(child);
    }
    return null;
  }

  _DragLayoutOverride? _resolveActiveDragLayoutOverride(
    CalendarLayoutMetrics metrics, {
    bool requireMovement = false,
  }) {
    final TaskInteractionController? controller = _interactionController;
    final DragPreview? preview = _dragPreview;
    if (controller == null || preview == null) {
      return null;
    }
    if (requireMovement && !controller.dragHasMoved) {
      return null;
    }

    final _DayColumnGeometry? columnGeometry = _geometryForDate(preview.start);
    if (columnGeometry == null) {
      return null;
    }

    final double top = _verticalOffsetForTime(preview.start, metrics);
    final double height = math.max(
      metrics.heightForDuration(preview.duration),
      metrics.slotHeight,
    );
    final double columnTop = columnGeometry.bounds.top;
    final double columnBottom = columnGeometry.bounds.bottom;
    final double clampedTop = top.clamp(
      columnTop,
      math.max(columnTop, columnBottom - height),
    );
    final double clampedBottom = math
        .min(clampedTop + height, columnBottom)
        .clamp(clampedTop, double.infinity);
    if (clampedBottom <= clampedTop) {
      return null;
    }

    double width =
        controller.activeDragWidth ??
        controller.draggingTaskWidth ??
        columnGeometry.bounds.width;
    if (!width.isFinite || width <= 0) {
      width = columnGeometry.bounds.width;
    }
    width = width.clamp(0.0, columnGeometry.bounds.width);
    if (width <= 0) {
      return null;
    }

    final double normalized = controller.dragPointerNormalized.clamp(0.0, 1.0);
    final double anchorDx = (controller.dragAnchorDx ?? (width * normalized))
        .clamp(0.0, width);
    final double columnCenter =
        columnGeometry.bounds.left + (columnGeometry.bounds.width / 2);
    double left = columnCenter - anchorDx;
    final double minLeft = columnGeometry.bounds.left;
    final double maxLeft = columnGeometry.bounds.right - width;
    if (left < minLeft || left > maxLeft) {
      left = left.clamp(minLeft, maxLeft);
    }

    final Rect rect = Rect.fromLTWH(
      left,
      clampedTop,
      width,
      clampedBottom - clampedTop,
    );
    final DateTime normalizedColumnDate = DateTime(
      columnGeometry.date.year,
      columnGeometry.date.month,
      columnGeometry.date.day,
    );
    return _DragLayoutOverride(rect: rect, columnDate: normalizedColumnDate);
  }

  _PreviewMetrics? _computePreviewMetricsForPointer({
    required Offset localPosition,
    required Offset globalPosition,
    required CalendarLayoutMetrics metrics,
    required TaskInteractionController controller,
    required CalendarTask draggingTask,
    required _DayColumnGeometry columnGeometry,
  }) {
    final double slotHeight = metrics.slotHeight;
    if (slotHeight <= 0) {
      return null;
    }

    final Duration baseDuration = _resolvePreviewDuration(
      controller,
      draggingTask,
    );
    final int minutesPerSlot = metrics.minutesPerSlot;
    final double previewSlotSpan =
        baseDuration.inMinutes / math.max(1, minutesPerSlot);
    if (!previewSlotSpan.isFinite || previewSlotSpan <= 0) {
      return null;
    }

    final double previewHeight = previewSlotSpan * slotHeight;
    double pointerOffset =
        controller.dragPointerOffsetFromTop ??
        _pointerOffsetForDrag(controller);
    if (!pointerOffset.isFinite || pointerOffset < 0) {
      pointerOffset = 0;
    }
    final DateTime columnDate = DateTime(
      columnGeometry.date.year,
      columnGeometry.date.month,
      columnGeometry.date.day,
    );

    final double columnTop = columnGeometry.bounds.top;
    final double columnBottom = columnGeometry.bounds.bottom;
    final double columnHeight = columnBottom - columnTop;
    if (!columnHeight.isFinite || columnHeight <= 0) {
      return null;
    }

    final double pointerClampHeight = columnHeight.isFinite && columnHeight > 0
        ? columnHeight
        : double.infinity;
    pointerOffset = pointerOffset.clamp(0.0, pointerClampHeight);

    final double pointerCurrentGlobalY =
        controller.dragPointerGlobalY ?? globalPosition.dy;
    final double pointerCurrentGlobalX =
        controller.dragPointerGlobalX ?? globalPosition.dx;
    final double? pointerStartGlobalY = controller.dragPointerStartGlobalY;
    final double? dragStartGlobalTop = controller.dragStartGlobalTop;
    final double pointerLocalDy = localPosition.dy;
    double pointerTopLocal;
    if (pointerStartGlobalY != null && dragStartGlobalTop != null) {
      final double initialPointerOffset =
          pointerStartGlobalY - dragStartGlobalTop;
      final double pointerTopGlobal =
          pointerCurrentGlobalY - initialPointerOffset;
      final Offset? pointerTopLocalOffset = _globalToLocalIfAttached(
        Offset(pointerCurrentGlobalX, pointerTopGlobal),
      );
      if (pointerTopLocalOffset == null) {
        return null;
      }
      pointerTopLocal = _clampLocalOffset(pointerTopLocalOffset).dy;
    } else {
      pointerTopLocal = pointerLocalDy - pointerOffset;
    }
    final double maxTop = previewHeight.isFinite && previewHeight > 0
        ? math.max(columnTop, columnBottom - previewHeight)
        : columnBottom;
    pointerTopLocal = pointerTopLocal.clamp(columnTop, maxTop);

    final double minutesPerPixel = slotHeight == 0
        ? 0.0
        : minutesPerSlot / slotHeight;
    final double pointerTopMinutes = minutesPerPixel == 0
        ? 0.0
        : (pointerTopLocal - columnTop) * minutesPerPixel;
    final double pointerLocalMinutes = minutesPerPixel == 0
        ? 0.0
        : (pointerLocalDy - columnTop) * minutesPerPixel;

    final int rawStepMinutes = minutesPerStep;
    final int stepMinutes = rawStepMinutes > 0
        ? rawStepMinutes
        : (minutesPerSlot > 0 ? minutesPerSlot : 15);
    final double dayMinutes = (endHour - startHour) * 60.0;
    final double previewMinutes = baseDuration.inMinutes.toDouble();
    final double maxStartMinutes = math.max(0.0, dayMinutes - previewMinutes);
    final int maxStepIndex = stepMinutes > 0
        ? math.max(0, (maxStartMinutes / stepMinutes).floor())
        : 0;

    int stepIndex = stepMinutes > 0
        ? ((pointerTopMinutes / stepMinutes).round()).clamp(0, maxStepIndex)
        : 0;
    double topMinutes = stepIndex * stepMinutes.toDouble();
    double bottomMinutes = topMinutes + previewMinutes;
    const double epsilon = 1e-6;

    while (pointerLocalMinutes + epsilon < topMinutes && stepIndex > 0) {
      stepIndex -= 1;
      topMinutes = stepIndex * stepMinutes.toDouble();
      bottomMinutes = topMinutes + previewMinutes;
    }
    while (pointerLocalMinutes - epsilon > bottomMinutes &&
        stepIndex < maxStepIndex) {
      stepIndex += 1;
      topMinutes = stepIndex * stepMinutes.toDouble();
      bottomMinutes = topMinutes + previewMinutes;
    }

    double finalStartMinutes = topMinutes;
    if (finalStartMinutes > maxStartMinutes && stepMinutes > 0) {
      final int boundedIndex = math.min(
        maxStepIndex,
        (maxStartMinutes / stepMinutes).floor(),
      );
      finalStartMinutes = boundedIndex * stepMinutes.toDouble();
      stepIndex = boundedIndex;
    }
    finalStartMinutes = finalStartMinutes.clamp(0.0, maxStartMinutes);

    final double finalTopLocal =
        columnTop + metrics.verticalOffsetForMinutes(finalStartMinutes);
    final double clampedTopLocal = finalTopLocal.clamp(
      columnTop,
      math.max(columnTop, columnBottom - previewHeight),
    );

    final DateTime dayStart = DateTime.utc(
      columnGeometry.date.year,
      columnGeometry.date.month,
      columnGeometry.date.day,
      startHour,
    );
    int effectiveMinutes;
    if (stepMinutes > 0) {
      effectiveMinutes = stepIndex * stepMinutes;
    } else {
      final double fallbackMinutes = minutesPerPixel == 0
          ? 0.0
          : (clampedTopLocal - columnTop) * minutesPerPixel;
      effectiveMinutes = fallbackMinutes.round();
    }
    final DateTime candidateStart = dayStart.add(
      Duration(minutes: effectiveMinutes),
    );
    final clock = _clampPreviewStart(
      candidateStart,
      columnDate,
      baseDuration,
      snapToStep: false,
    );
    final zone = draggingTask.hasFloatingSchedule
        ? const DisplayTimeZone.device()
        : _displayTimeZone;
    final effectiveStart = zone.resolveSlot(clock);
    if (effectiveStart == null) return null;

    return _PreviewMetrics(start: effectiveStart, duration: baseDuration);
  }

  Offset _pointerGlobalForDragTarget({
    required CalendarDragPayload payload,
    required Offset dragTargetOffset,
    required TaskInteractionController controller,
  }) {
    if (payload.originSlot != null) {
      return _pointerGlobalForScheduledDrag(
        payload: payload,
        dragTargetOffset: dragTargetOffset,
        controller: controller,
      );
    }
    return _pointerGlobalForUnscheduledDrag(
      payload: payload,
      dragTargetOffset: dragTargetOffset,
      controller: controller,
    );
  }

  Offset _pointerGlobalForScheduledDrag({
    required CalendarDragPayload payload,
    required Offset dragTargetOffset,
    required TaskInteractionController controller,
  }) {
    final double width =
        controller.draggingTaskWidth ??
        controller.activeDragWidth ??
        controller.dragInitialWidth ??
        payload.sourceBounds?.width ??
        0.0;
    final double height =
        controller.draggingTaskHeight ?? payload.sourceBounds?.height ?? 0.0;

    double anchorDx;
    if (controller.dragAnchorDx != null) {
      anchorDx = controller.dragAnchorDx!;
      if (width > 0) {
        anchorDx = math.min(math.max(anchorDx, 0.0), width);
      }
    } else if (payload.pointerNormalizedX != null && width > 0) {
      anchorDx = math.min(
        math.max(width * payload.pointerNormalizedX!, 0.0),
        width,
      );
    } else if (width > 0) {
      final double normalized =
          (controller.dragPointerNormalized.clamp(0.0, 1.0) as num).toDouble();
      anchorDx = width * normalized;
    } else {
      anchorDx = 0.0;
    }

    double anchorDy;
    if (controller.dragPointerOffsetFromTop != null) {
      anchorDy = controller.dragPointerOffsetFromTop!;
    } else if (payload.pointerOffsetY != null) {
      anchorDy = payload.pointerOffsetY!;
    } else if (height > 0) {
      anchorDy = height / 2;
    } else {
      anchorDy = 0.0;
    }
    if (!anchorDy.isFinite) {
      anchorDy = 0.0;
    }
    if (height > 0) {
      anchorDy = math.min(math.max(anchorDy, 0.0), height);
    } else if (anchorDy < 0) {
      anchorDy = 0.0;
    }

    return dragTargetOffset + Offset(anchorDx, anchorDy);
  }

  Offset _pointerGlobalForUnscheduledDrag({
    required CalendarDragPayload payload,
    required Offset dragTargetOffset,
    required TaskInteractionController controller,
  }) {
    final double overlayWidth =
        payload.sourceBounds?.width ??
        controller.draggingTaskWidth ??
        controller.activeDragWidth ??
        controller.dragInitialWidth ??
        0.0;
    final double overlayHeight =
        payload.sourceBounds?.height ?? controller.draggingTaskHeight ?? 0.0;

    double anchorDx;
    if (payload.pointerNormalizedX != null && overlayWidth > 0) {
      anchorDx =
          ((overlayWidth * payload.pointerNormalizedX!).clamp(0.0, overlayWidth)
                  as num)
              .toDouble();
    } else if (controller.dragAnchorDx != null) {
      final double fallbackWidth = overlayWidth > 0
          ? overlayWidth
          : (controller.draggingTaskWidth ??
                controller.activeDragWidth ??
                controller.dragInitialWidth ??
                0.0);
      final double candidate = controller.dragAnchorDx!;
      anchorDx = fallbackWidth > 0
          ? (candidate.clamp(0.0, fallbackWidth) as num).toDouble()
          : candidate;
    } else if (overlayWidth > 0) {
      final double normalized =
          (controller.dragPointerNormalized.clamp(0.0, 1.0) as num).toDouble();
      anchorDx = overlayWidth * normalized;
    } else {
      anchorDx = 0.0;
    }

    double anchorDy;
    if (payload.pointerOffsetY != null) {
      anchorDy = payload.pointerOffsetY!;
    } else if (controller.dragPointerOffsetFromTop != null) {
      anchorDy = controller.dragPointerOffsetFromTop!;
    } else if (overlayHeight > 0) {
      anchorDy = overlayHeight / 2;
    } else {
      anchorDy = 0.0;
    }
    if (!anchorDy.isFinite) {
      anchorDy = 0.0;
    }
    final double heightClamp = overlayHeight > 0
        ? overlayHeight
        : (controller.draggingTaskHeight ?? double.infinity);
    if (heightClamp.isFinite && heightClamp > 0) {
      anchorDy = (anchorDy.clamp(0.0, heightClamp) as num).toDouble();
    } else if (anchorDy < 0) {
      anchorDy = 0.0;
    }

    return dragTargetOffset + Offset(anchorDx, anchorDy);
  }

  Offset _pointerGlobalForPayloadOnly(
    CalendarDragPayload payload,
    Offset dragTargetOffset,
  ) {
    final double width = payload.sourceBounds?.width ?? 0.0;
    final double height = payload.sourceBounds?.height ?? 0.0;
    double anchorDx;
    if (payload.pointerNormalizedX != null && width > 0) {
      anchorDx = math.min(
        math.max(width * payload.pointerNormalizedX!, 0.0),
        width,
      );
    } else if (width > 0) {
      anchorDx = width / 2;
    } else {
      anchorDx = 0.0;
    }
    double anchorDy = payload.pointerOffsetY ?? (height > 0 ? height / 2 : 0.0);
    if (!anchorDy.isFinite) {
      anchorDy = 0.0;
    }
    if (height > 0) {
      anchorDy = math.min(math.max(anchorDy, 0.0), height);
    } else if (anchorDy < 0) {
      anchorDy = 0.0;
    }
    return Offset(
      dragTargetOffset.dx + anchorDx,
      dragTargetOffset.dy + anchorDy,
    );
  }

  void _handlePointerDragUpdate(Offset localPosition, Offset globalPosition) {
    final TaskInteractionController? controller = _interactionController;
    if (controller == null) {
      onDragAutoScroll?.call(globalPosition);
      return;
    }
    onDragAutoScroll?.call(globalPosition);
    controller.updateDragPointerGlobalPosition(globalPosition);
    final CalendarTask? draggingTask = controller.draggingTaskSnapshot;
    if (draggingTask == null) {
      return;
    }
    _dispatchDragUpdate(
      localPosition: localPosition,
      globalPosition: globalPosition,
      controller: controller,
      draggingTask: draggingTask,
    );
  }

  bool dispatchActiveDragUpdate(
    Offset globalPosition, {
    bool markDragMoved = true,
  }) {
    final TaskInteractionController? controller = _interactionController;
    final CalendarTask? draggingTask = controller?.draggingTaskSnapshot;
    if (controller == null || draggingTask == null) {
      _updateHoverTask(null);
      return false;
    }
    onDragAutoScroll?.call(globalPosition);
    controller.updateDragPointerGlobalPosition(globalPosition);
    final Offset? localPosition = _globalToLocalIfAttached(globalPosition);
    if (localPosition == null) {
      _updateHoverTask(null);
      return false;
    }
    return _dispatchDragUpdate(
      localPosition: _contentClampedDragLocalOffset(localPosition),
      globalPosition: globalPosition,
      controller: controller,
      draggingTask: draggingTask,
      markDragMoved: markDragMoved,
    );
  }

  bool _dispatchDragUpdate({
    required Offset localPosition,
    required Offset globalPosition,
    required TaskInteractionController controller,
    required CalendarTask draggingTask,
    bool markDragMoved = true,
  }) {
    final Offset clampedLocal = _contentClampedDragLocalOffset(localPosition);

    final CalendarLayoutMetrics? metrics = _metrics;
    if (metrics == null) {
      _updateHoverTask(null);
      onDragExit?.call();
      return false;
    }

    _DayColumnGeometry? columnGeometry = _geometryForOffset(clampedLocal);
    columnGeometry ??= _geometryForHorizontal(clampedLocal.dx);
    if (columnGeometry == null) {
      _updateHoverTask(null);
      onDragExit?.call();
      return false;
    }

    final _PreviewMetrics? previewMetrics = _computePreviewMetricsForPointer(
      localPosition: clampedLocal,
      globalPosition: globalPosition,
      metrics: metrics,
      controller: controller,
      draggingTask: draggingTask,
      columnGeometry: columnGeometry,
    );
    if (previewMetrics == null) {
      _updateHoverTask(null);
      onDragExit?.call();
      return false;
    }

    DateTime previewStart = previewMetrics.start;
    final Duration previewDuration = previewMetrics.duration;

    final _TaskHit? hit = _taskHitTest(clampedLocal);
    final String? hoverTaskId =
        hit != null && controller.draggingTaskId != hit.task.id
        ? hit.task.id
        : null;
    _updateHoverTask(hoverTaskId);

    if (markDragMoved && !controller.dragHasMoved) {
      controller.markDragMoved();
    }

    final bool overlapsScheduled = _previewOverlapsScheduled(
      previewStart,
      previewDuration,
    );

    final double? columnWidth = columnWidthForOffset(clampedLocal);

    onDragUpdate?.call(
      CalendarSurfaceDragUpdateDetails(
        slotStart: previewStart,
        localPosition: clampedLocal,
        globalPosition: globalPosition,
        columnWidth: columnWidth,
        previewStart: previewStart,
        previewDuration: previewDuration,
        hoverTaskId: hoverTaskId,
        narrowedWidth: null,
        overlapsScheduled: overlapsScheduled,
        shouldNarrowWidth: false,
        forceCenterPointer: false,
      ),
    );
    return true;
  }

  DateTime? _dropStartForGlobalPosition({
    required Offset globalPosition,
    required TaskInteractionController controller,
    required CalendarTask draggingTask,
  }) {
    final CalendarLayoutMetrics? metrics = _metrics;
    if (metrics == null) {
      return null;
    }

    final Offset? localPosition = _globalToLocalIfAttached(globalPosition);
    if (localPosition == null) {
      return null;
    }
    final Offset clampedLocal = _clampLocalOffset(localPosition);
    _DayColumnGeometry? columnGeometry;
    if (!_isInTimeColumn(clampedLocal)) {
      columnGeometry = _geometryForOffset(clampedLocal);
      columnGeometry ??= _geometryForHorizontal(clampedLocal.dx);
    }
    if (columnGeometry == null) {
      return null;
    }

    final _PreviewMetrics? previewMetrics = _computePreviewMetricsForPointer(
      localPosition: clampedLocal,
      globalPosition: globalPosition,
      metrics: metrics,
      controller: controller,
      draggingTask: draggingTask,
      columnGeometry: columnGeometry,
    );
    return previewMetrics?.start;
  }

  void _handlePointerCancel() {
    onDragExit?.call();
    onDragAutoScrollStop?.call();
    _resetPointerState();
    _updateHoverTask(null);
  }

  void _resetPointerState() {
    _activePointerId = null;
    _updateHoverTask(null);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller?._attach(this);
  }

  @override
  void detach() {
    _controller?._detach(this);
    super.detach();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! CalendarSurfaceParentData) {
      child.parentData = CalendarSurfaceParentData();
    }
  }

  double get _timeColumnWidth => layoutTheme.timeColumnWidth;

  @override
  void performLayout() {
    final bool isDayView = columns.length <= 1;
    final double availableHeight =
        constraints.hasBoundedHeight && constraints.maxHeight.isFinite
        ? constraints.maxHeight
        : double.infinity;
    final CalendarLayoutMetrics resolvedMetrics = resolveCalendarLayoutMetrics(
      theme: layoutTheme,
      zoomLevels: zoomLevels,
      zoomIndex: zoomIndex,
      isDayView: isDayView,
      availableHeight: availableHeight,
      allowDayViewZoom: allowDayViewZoom,
    );
    final double contentHeight =
        resolvedMetrics.slotHeight *
        layoutTheme.visibleHourRows *
        resolvedMetrics.slotsPerHour;
    final double widthFallback =
        _timeColumnWidth +
        math.max(1, columns.length) * layoutTheme.eventMinWidth;
    final double resolvedWidth =
        constraints.hasBoundedWidth && constraints.maxWidth.isFinite
        ? math.max(constraints.maxWidth, widthFallback)
        : widthFallback;

    size = constraints.constrain(Size(resolvedWidth, contentHeight));

    _metrics = resolvedMetrics;
    _dayGeometries
      ..clear()
      ..addAll(_resolveDayGeometries());

    final Map<String, OverlapInfo> overlapMap = _computeOverlapMap();
    final Map<String, CalendarTaskGeometry> nextGeometries =
        <String, CalendarTaskGeometry>{};

    RenderBox? child = firstChild;
    while (child != null) {
      final parentData = child.parentData as CalendarSurfaceParentData;
      final CalendarTask? task = parentData.task;
      final MeetingOccurrence? meeting = parentData.meeting;
      final DateTime? meetingDate = parentData.meetingDate;

      CalendarTaskGeometry geometry = CalendarTaskGeometry.empty;
      if (task != null && task.scheduledTime != null) {
        final DateTime scheduled = task.scheduledTime!;
        final _DayColumnGeometry? columnGeometry = _geometryForDate(scheduled);
        if (columnGeometry != null) {
          final OverlapInfo overlap =
              overlapMap['task:${task.id}'] ??
              const OverlapInfo(columnIndex: 0, totalColumns: 1);

          final CalendarTaskLayout? layout = resolveCalendarTaskLayout(
            theme: layoutTheme,
            task: task,
            dayDate: columnGeometry.date,
            weekStartDate: weekStartDate,
            weekEndDate: weekEndDate,
            isDayView: isDayView,
            startHour: startHour,
            endHour: endHour,
            dayWidth: columnGeometry.bounds.width,
            metrics: resolvedMetrics,
            overlap: overlap,
          );

          if (layout != null && layout.width > 0 && layout.height > 0) {
            final Rect rect = Rect.fromLTWH(
              columnGeometry.bounds.left + layout.left,
              layout.top,
              math.min(layout.width, columnGeometry.bounds.width),
              layout.height,
            );
            final double narrowedWidth = calendarComputeNarrowedWidth(
              theme: layoutTheme,
              slotWidth: columnGeometry.bounds.width,
              baselineWidth: rect.width,
            );
            final double splitWidthFactor = rect.width == 0
                ? 1.0
                : (narrowedWidth / rect.width).clamp(0.0, 1.0);
            geometry = CalendarTaskGeometry(
              rect: rect,
              narrowedWidth: narrowedWidth,
              splitWidthFactor: splitWidthFactor,
              columnDate: columnGeometry.date,
            );

            child.layout(BoxConstraints.tight(rect.size), parentUsesSize: true);
            parentData.offset = rect.topLeft;
            parentData.geometry = geometry;
            nextGeometries[task.id] = geometry;
          }
        }
      } else if (meeting != null && meetingDate != null && !meeting.isAllDay) {
        final _DayColumnGeometry? columnGeometry = _geometryForDate(
          meetingDate,
        );
        if (columnGeometry != null) {
          final DateTime visibleStart = DateTime.utc(
            meetingDate.year,
            meetingDate.month,
            meetingDate.day,
            startHour,
          );
          final DateTime visibleEnd = DateTime.utc(
            meetingDate.year,
            meetingDate.month,
            meetingDate.day,
            endHour,
          );
          final DateTime clippedStart = _maxDateTime(
            meeting.start.copyWith(isUtc: true),
            visibleStart,
          );
          final DateTime clippedEnd = _minDateTime(
            meeting.end.copyWith(isUtc: true),
            visibleEnd,
          );
          if (clippedEnd.isAfter(clippedStart)) {
            final OverlapInfo overlap =
                overlapMap['meeting:${meeting.id}:${meetingDate.microsecondsSinceEpoch}'] ??
                const OverlapInfo(columnIndex: 0, totalColumns: 1);
            final double top = resolvedMetrics.verticalOffsetForMinutes(
              clippedStart.difference(visibleStart).inMinutes.toDouble(),
            );
            final double height = math.max(
              layoutTheme.eventMinHeight,
              resolvedMetrics.heightForDuration(
                clippedEnd.difference(clippedStart),
              ),
            );
            final Rect rect = Rect.fromLTWH(
              columnGeometry.bounds.left +
                  calendarEventLeftOffset(
                    theme: layoutTheme,
                    dayWidth: columnGeometry.bounds.width,
                    overlap: overlap,
                  ),
              top,
              math.min(
                calendarEventWidth(
                  theme: layoutTheme,
                  dayWidth: columnGeometry.bounds.width,
                  overlap: overlap,
                  isDayView: isDayView,
                  spanDays: 1,
                ),
                columnGeometry.bounds.width,
              ),
              height,
            );
            child.layout(BoxConstraints.tight(rect.size), parentUsesSize: true);
            parentData
              ..offset = rect.topLeft
              ..geometry = CalendarTaskGeometry(
                rect: rect,
                narrowedWidth: rect.width,
                splitWidthFactor: 1,
                columnDate: columnGeometry.date,
              );
            geometry = parentData.geometry;
          }
        }
      }

      if (geometry == CalendarTaskGeometry.empty) {
        child.layout(
          const BoxConstraints.tightFor(width: 0, height: 0),
          parentUsesSize: true,
        );
        parentData
          ..offset = Offset.zero
          ..geometry = CalendarTaskGeometry.empty;
      }

      child = childAfter(child);
    }

    _taskGeometries
      ..clear()
      ..addAll(nextGeometries);
    _geometryDispatchPending = true;
    _controller?._markGeometryDirty();
    markNeedsPaint();
    invokeLayoutCallback((_) {
      _flushGeometryCallbacks();
    });
  }

  Iterable<_DayColumnGeometry> _resolveDayGeometries() {
    if (columns.isEmpty || size.width <= _timeColumnWidth) {
      return const Iterable<_DayColumnGeometry>.empty();
    }

    final int dayCount = columns.length;
    final double availableWidth = size.width - _timeColumnWidth;
    final double columnWidth = dayCount == 0 ? 0 : availableWidth / dayCount;
    final List<_DayColumnGeometry> resolved = <_DayColumnGeometry>[];

    for (int i = 0; i < columns.length; i++) {
      final CalendarDayColumn column = columns[i];
      final double left = _timeColumnWidth + (i * columnWidth);
      resolved.add(
        _DayColumnGeometry(
          date: column.normalizedDate,
          bounds: Rect.fromLTWH(left, 0, columnWidth, size.height),
        ),
      );
    }
    return resolved;
  }

  _DayColumnGeometry? _geometryForDate(DateTime date) {
    final DateTime normalized = DateTime(date.year, date.month, date.day);
    for (final geometry in _dayGeometries) {
      if (geometry.date == normalized) {
        return geometry;
      }
    }
    return null;
  }

  _DayColumnGeometry? _geometryForOffset(Offset localOffset) {
    for (final _DayColumnGeometry geometry in _dayGeometries) {
      if (_rectContainsInclusive(geometry.bounds, localOffset)) {
        return geometry;
      }
    }
    return null;
  }

  _DayColumnGeometry? _geometryForHorizontal(double dx) {
    for (final _DayColumnGeometry geometry in _dayGeometries) {
      if (dx >= geometry.bounds.left && dx <= geometry.bounds.right) {
        return geometry;
      }
    }
    return null;
  }

  Map<String, OverlapInfo> _computeOverlapMap() {
    final Map<DateTime, List<({String id, DateTime start, DateTime end})>>
    grouped = <DateTime, List<({String id, DateTime start, DateTime end})>>{};
    RenderBox? child = firstChild;
    while (child != null) {
      final parentData = child.parentData as CalendarSurfaceParentData;
      final CalendarTask? task = parentData.task;
      if (task != null && task.scheduledTime != null) {
        final DateTime start = task.scheduledTime!;
        final DateTime normalized = DateTime(
          start.year,
          start.month,
          start.day,
        );
        grouped.putIfAbsent(normalized, () => []).add((
          id: 'task:${task.id}',
          start: start,
          end:
              task.effectiveEndDate ??
              start.add(task.duration ?? const Duration(hours: 1)),
        ));
      }
      final MeetingOccurrence? meeting = parentData.meeting;
      final DateTime? meetingDate = parentData.meetingDate;
      if (meeting != null && meetingDate != null && !meeting.isAllDay) {
        final DateTime normalized = DateTime(
          meetingDate.year,
          meetingDate.month,
          meetingDate.day,
        );
        final DateTime dayEnd = normalized.add(const Duration(days: 1));
        grouped.putIfAbsent(normalized, () => []).add((
          id: 'meeting:${meeting.id}:${normalized.microsecondsSinceEpoch}',
          start: meeting.start.isBefore(normalized)
              ? normalized
              : meeting.start,
          end: meeting.end.isAfter(dayEnd) ? dayEnd : meeting.end,
        ));
      }
      child = childAfter(child);
    }

    final Map<String, OverlapInfo> overlaps = <String, OverlapInfo>{};
    grouped.forEach((_, entries) {
      overlaps.addAll(calculateTimedOverlapColumns(entries));
    });
    return overlaps;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _paintBackground(context.canvas, offset);
    defaultPaint(context, offset);
    if (_metrics != null) {
      _paintCurrentTimeIndicator(context.canvas, offset, _metrics!);
    }
  }

  void _flushGeometryCallbacks() {
    if (!_geometryDispatchPending) {
      return;
    }
    _geometryDispatchPending = false;
    _controller?._dispatchGeometryChanged();
    onGeometryChanged?.call();
  }

  @override
  bool hitTestSelf(Offset position) => true;

  void _paintBackground(Canvas canvas, Offset offset) {
    final Rect bounds = offset & size;
    final Paint basePaint = Paint()..color = calendarBackgroundColor;
    canvas.drawRect(bounds, basePaint);

    final Rect timeColumnRect = Rect.fromLTWH(
      bounds.left,
      bounds.top,
      _timeColumnWidth,
      bounds.height,
    );
    final Paint timeColumnPaint = Paint()
      ..color = calendarSidebarBackgroundColor;
    canvas.drawRect(timeColumnRect, timeColumnPaint);

    if (_dayGeometries.isEmpty || _metrics == null) {
      return;
    }

    final CalendarLayoutMetrics resolvedMetrics = _metrics!;
    _paintDayColumns(canvas, offset, resolvedMetrics);
    _paintAvailabilityWindows(canvas, offset, resolvedMetrics);
    _paintAvailabilityOverlays(canvas, offset, resolvedMetrics);
    _paintGridLines(canvas, offset, resolvedMetrics);
    _paintVerticalDividers(canvas, offset);
    _paintTimeColumnLabels(canvas, offset, resolvedMetrics);
    _paintDragPreview(canvas, offset, resolvedMetrics);
    _paintHoverHighlight(canvas, offset, resolvedMetrics);
  }

  void _paintDayColumns(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    final DateTime today = _displayTimeZone.display(demoNow());
    final double slotHeight = metrics.slotHeight;
    final int totalSlots = layoutTheme.visibleHourRows * metrics.slotsPerHour;
    final int inertSlotStart = math.max(
      0,
      (endHour - startHour) * metrics.slotsPerHour,
    );
    final double maxHeight = size.height;

    final Paint paint = Paint();
    for (final _DayColumnGeometry column in _dayGeometries) {
      final bool isToday = _isSameDay(column.date, today);
      for (int slot = 0; slot < totalSlots; slot++) {
        final double top = slot * slotHeight;
        if (top >= maxHeight) {
          break;
        }
        final int totalMinutes =
            (startHour * 60) + (slot * metrics.minutesPerSlot);
        final int hour = (totalMinutes ~/ 60) % 24;
        paint.color = _slotBackgroundColor(
          isInert: slot >= inertSlotStart,
          isToday: isToday,
          hour: hour,
          isEvenSlot: slot.isEven,
        );
        final Rect slotRect = Rect.fromLTWH(
          offset.dx + column.bounds.left,
          offset.dy + top,
          column.bounds.width,
          slotHeight,
        );
        canvas.drawRect(slotRect, paint);
      }
    }
  }

  void _paintAvailabilityWindows(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    if (_availabilityWindows.isEmpty || _dayGeometries.isEmpty) {
      return;
    }
    final Paint paint = Paint()
      ..color = calendarPrimaryColor.withValues(
        alpha: _availabilityWindowAlpha,
      );
    for (final _DayColumnGeometry column in _dayGeometries) {
      for (final CalendarAvailabilityWindow window in _availabilityWindows) {
        _paintAvailabilityInterval(
          canvas,
          offset,
          metrics,
          column,
          window.start,
          window.end,
          paint,
        );
      }
    }
  }

  void _paintAvailabilityOverlays(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    if (_availabilityOverlays.isEmpty || _dayGeometries.isEmpty) {
      return;
    }
    for (final CalendarAvailabilityOverlay overlay in _availabilityOverlays) {
      for (final CalendarFreeBusyInterval interval in overlay.intervals) {
        final Paint paint = Paint()
          ..color = interval.type.baseColor.withValues(
            alpha: _availabilityOverlayAlpha,
          );
        for (final _DayColumnGeometry column in _dayGeometries) {
          _paintAvailabilityInterval(
            canvas,
            offset,
            metrics,
            column,
            interval.start,
            interval.end,
            paint,
          );
        }
      }
    }
  }

  void _paintAvailabilityInterval(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
    _DayColumnGeometry column,
    CalendarDateTime start,
    CalendarDateTime end,
    Paint paint,
  ) {
    DateTime? clock(CalendarDateTime date) {
      if (date.isFloating || date.isAllDay) {
        return date.value.copyWith(isUtc: true);
      }
      final instant = const CalendarIcsCodec().resolveSchedulingDateTime(
        date,
        _collection,
      );
      return instant == null
          ? null
          : _displayTimeZone.display(instant).copyWith(isUtc: true);
    }

    final startClock = clock(start);
    final endClock = clock(end);
    if (startClock == null || endClock == null) return;
    final DateTime dayStart = DateTime.utc(
      column.date.year,
      column.date.month,
      column.date.day,
      startHour,
    );
    final DateTime dayEnd = DateTime.utc(
      column.date.year,
      column.date.month,
      column.date.day,
      endHour,
    );
    final DateTime clippedStart = _maxDateTime(startClock, dayStart);
    final DateTime clippedEnd = _minDateTime(endClock, dayEnd);
    final DateTime resolvedEnd = _normalizeOverlayEnd(clippedStart, clippedEnd);
    if (!resolvedEnd.isAfter(clippedStart)) {
      return;
    }
    final double startMinutes =
        clippedStart.difference(dayStart).inMicroseconds /
        Duration.microsecondsPerMinute;
    final double endMinutes =
        resolvedEnd.difference(dayStart).inMicroseconds /
        Duration.microsecondsPerMinute;
    final double top = metrics.verticalOffsetForMinutes(startMinutes);
    final double height = math.max(
      _availabilityOverlayMinHeight,
      metrics.verticalOffsetForMinutes(endMinutes) - top,
    );
    const double inset = _availabilityOverlayInset;
    final double width = math.max(
      _availabilityOverlayMinWidth,
      column.bounds.width - (inset * 2),
    );
    final Rect rect = Rect.fromLTWH(
      offset.dx + column.bounds.left + inset,
      offset.dy + top,
      width,
      height,
    );
    canvas.drawRect(rect, paint);
  }

  DateTime _normalizeOverlayEnd(DateTime start, DateTime candidate) {
    if (_isExactMidnight(candidate) && candidate.isAfter(start)) {
      return candidate.subtract(_availabilityOverlayEndEpsilon);
    }
    return candidate;
  }

  bool _isExactMidnight(DateTime value) =>
      value.hour == 0 &&
      value.minute == 0 &&
      value.second == 0 &&
      value.millisecond == 0 &&
      value.microsecond == 0;

  DateTime _maxDateTime(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  DateTime _minDateTime(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  void _paintGridLines(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    final double slotHeight = metrics.slotHeight;
    final int totalSlots = layoutTheme.visibleHourRows * metrics.slotsPerHour;
    final double startX = offset.dx + _timeColumnWidth;
    final double endX = offset.dx + size.width;

    final hourLine = Paint()
      ..color = calendarBorderDarkColor
      ..strokeWidth = _physicalStroke(layoutTheme.ruleWidth);
    final subSlot = Paint()
      ..color = calendarBorderLightColor
      ..strokeWidth = _physicalStroke(layoutTheme.ruleWidth / 2);

    for (int slot = 0; slot <= totalSlots; slot++) {
      final paint = slot % metrics.slotsPerHour == 0 ? hourLine : subSlot;
      final dy = _ruleCenter(
        offset.dy + slot * slotHeight,
        paint.strokeWidth,
        end: slot == totalSlots,
      );
      canvas.drawLine(Offset(startX, dy), Offset(endX, dy), paint);
    }
  }

  double _physicalStroke(double width) =>
      math.max(1, (width * _devicePixelRatio).round()) / _devicePixelRatio;

  double _ruleCenter(double position, double width, {bool end = false}) {
    final edge = (position * _devicePixelRatio).round() / _devicePixelRatio;
    return end ? edge - width / 2 : edge + width / 2;
  }

  void _paintVerticalDividers(Canvas canvas, Offset offset) {
    final divider = Paint()
      ..color = calendarBorderDarkColor
      ..strokeWidth = _physicalStroke(layoutTheme.ruleWidth);
    for (final column in _dayGeometries) {
      final x = _ruleCenter(
        offset.dx + column.bounds.left,
        divider.strokeWidth,
      );
      canvas.drawLine(
        Offset(x, offset.dy),
        Offset(x, offset.dy + size.height),
        divider,
      );
    }
    final right = _ruleCenter(
      offset.dx + size.width,
      divider.strokeWidth,
      end: true,
    );
    canvas.drawLine(
      Offset(right, offset.dy),
      Offset(right, offset.dy + size.height),
      divider,
    );
  }

  void _paintTimeColumnLabels(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    final TextPainter painter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
      textScaler: textScaler,
    );
    final double labelRight = offset.dx + _timeColumnWidth - _timeLabelInset;
    final int totalSlots = layoutTheme.visibleHourRows * metrics.slotsPerHour;
    painter.text = TextSpan(text: _hourLabels.first, style: hourLabelStyle);
    painter.layout();
    final hourHeight = painter.height;
    final showMinutes =
        layoutTheme.mobileTimeLabels ||
        metrics.slotHeight >= hourHeight * 2 + _timeLabelInset;
    var paintedBottom = offset.dy;

    for (int slot = 0; slot < totalSlots; slot++) {
      final int minutesFromStart = slot * metrics.minutesPerSlot;
      final int absoluteMinutes = (startHour * 60) + minutesFromStart;
      final int hour = absoluteMinutes ~/ 60;
      final int minute = absoluteMinutes % 60;
      final bool isHourMark = minute == 0;
      if (!isHourMark && !showMinutes) continue;

      final double slotTop = offset.dy + (slot * metrics.slotHeight);
      painter.text = TextSpan(
        text: isHourMark
            ? _hourLabels[hour % Duration.hoursPerDay]
            : minute.toString().padLeft(2, '0'),
        style: isHourMark
            ? hourLabelStyle.copyWith(
                color: layoutTheme.mobileTimeLabels
                    ? calendarTimeLabelColor
                    : calendarTitleColor,
              )
            : minuteLabelStyle.copyWith(color: calendarTimeLabelColor),
      );
      painter.layout();
      final labelDy = math.max(offset.dy, slotTop - painter.height / 2);
      if (!isHourMark) {
        final nextHour =
            slotTop +
            (metrics.slotsPerHour - slot % metrics.slotsPerHour) *
                metrics.slotHeight;
        if (labelDy < paintedBottom ||
            labelDy + painter.height > nextHour - hourHeight / 2) {
          continue;
        }
      }
      paintedBottom = labelDy + painter.height;
      final labelX = labelRight - painter.width;
      painter.paint(
        canvas,
        Offset(
          (labelX * _devicePixelRatio).round() / _devicePixelRatio,
          (labelDy * _devicePixelRatio).round() / _devicePixelRatio,
        ),
      );
    }
    painter.dispose();
  }

  void _paintCurrentTimeIndicator(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    final DateTime now = _displayTimeZone.display(demoNow());
    final _DayColumnGeometry? geometry = _geometryForDate(now);
    if (geometry == null) {
      return;
    }
    final int minutesFromStart =
        (now.hour * 60 + now.minute) - (startHour * 60);
    if (minutesFromStart < 0 || minutesFromStart > (endHour - startHour) * 60) {
      return;
    }

    final double pixelsPerMinute = metrics.slotHeight / metrics.minutesPerSlot;
    final indicator = Paint()
      ..color = calendarPrimaryColor
      ..strokeWidth = _physicalStroke(layoutTheme.ruleWidth * 2);
    final radius = layoutTheme.indicatorRadius;
    final dy = _ruleCenter(
      offset.dy + minutesFromStart * pixelsPerMinute,
      indicator.strokeWidth,
    );
    final origin = Offset(offset.dx + geometry.bounds.left + radius, dy);
    canvas.drawCircle(origin, radius, indicator);
    canvas.drawLine(
      origin,
      Offset(offset.dx + geometry.bounds.right, dy),
      indicator,
    );
  }

  void _paintDragPreview(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    final DragPreview? preview = _dragPreview;
    if (preview == null || preview.duration <= Duration.zero) {
      return;
    }
    final _DragLayoutOverride? override = _resolveActiveDragLayoutOverride(
      metrics,
    );
    if (override == null) {
      return;
    }

    final Rect previewRect = override.rect.shift(offset);
    if (previewRect.width <= 0 || previewRect.height <= 0) {
      return;
    }

    final RRect fillRect = RRect.fromRectAndRadius(
      previewRect.deflate(0.5),
      const Radius.circular(calendarBorderRadius),
    );
    final Paint fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = calendarPrimaryColor.withValues(
        alpha: calendarSlotPreviewOpacity,
      );
    canvas.drawRRect(fillRect, fillPaint);

    final RRect outlineRect = RRect.fromRectAndRadius(
      previewRect.deflate(0.5),
      const Radius.circular(calendarBorderRadius),
    );
    final Paint outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = calendarPrimaryColor.withValues(
        alpha: calendarSlotPreviewOpacity,
      );
    canvas.drawRRect(outlineRect, outlinePaint);

    final double anchorHeight = math.min(
      metrics.slotHeight,
      previewRect.height,
    );
    final Rect anchorBounds = Rect.fromLTWH(
      previewRect.left + 1,
      previewRect.top + 1,
      math.max(0.0, previewRect.width - 2),
      anchorHeight,
    );
    final Paint anchorPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = calendarPrimaryColor.withValues(
        alpha: calendarSlotPreviewAnchorOpacity,
      );
    final RRect anchorRect = RRect.fromRectAndCorners(
      anchorBounds,
      topLeft: const Radius.circular(calendarBorderRadius - 1),
      topRight: const Radius.circular(calendarBorderRadius - 1),
      bottomLeft: const Radius.circular(2),
      bottomRight: const Radius.circular(2),
    );
    canvas.drawRRect(anchorRect, anchorPaint);
  }

  void _paintHoverHighlight(
    Canvas canvas,
    Offset offset,
    CalendarLayoutMetrics metrics,
  ) {
    final DateTime? slot = _hoveredSlot;
    if (slot == null) {
      return;
    }
    if (_interactionController?.draggingTaskId != null ||
        _interactionController?.activeResizeInteraction != null ||
        _isDragInProgress) {
      return;
    }
    final _DayColumnGeometry? geometry = _geometryForDate(slot);
    if (geometry == null) {
      return;
    }
    final double slotHeight = metrics.slotHeight;
    if (slotHeight <= 0) {
      return;
    }
    final double top = _verticalOffsetForTime(slot, metrics);
    final double clampedTop = top.clamp(
      0.0,
      math.max(0.0, size.height - slotHeight),
    );
    final Rect rect = Rect.fromLTWH(
      offset.dx + geometry.bounds.left,
      offset.dy + clampedTop,
      geometry.bounds.width,
      slotHeight,
    );
    final Paint hoverPaint = Paint()
      ..color = calendarSlotHoverColor.withValues(alpha: 0.6);
    final RRect rrect = RRect.fromRectAndRadius(
      rect.deflate(1.0),
      const Radius.circular(4),
    );
    canvas.drawRRect(rrect, hoverPaint);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) {
      return false;
    }
    final bool hitChild = hitTestChildren(result, position: position);
    result.add(BoxHitTestEntry(this, position));
    return hitChild || hitTestSelf(position);
  }

  @override
  void handleEvent(PointerEvent event, covariant BoxHitTestEntry entry) {
    super.handleEvent(event, entry);
    if (_isInTimeColumn(entry.localPosition)) {
      if (event is PointerDownEvent) {
        _activePointerId = null;
      }
      return;
    }
    if (event is PointerDownEvent) {
      if (!_isPrimaryPointer(event)) {
        _activePointerId = null;
        return;
      }
      _activePointerId ??= event.pointer;
      return;
    }

    if (event.pointer != _activePointerId) {
      if (event is PointerUpEvent || event is PointerCancelEvent) {
        onDragAutoScrollStop?.call();
      }
      return;
    }

    if (event is PointerMoveEvent) {
      if (_isDragInProgress) {
        _handlePointerDragUpdate(entry.localPosition, event.position);
      }
      return;
    }

    if (event is PointerUpEvent) {
      onDragAutoScrollStop?.call();
      _resetPointerState();
      return;
    }

    if (event is PointerCancelEvent) {
      _handlePointerCancel();
    }
  }

  bool _isPrimaryPointer(PointerDownEvent event) {
    if (event.kind == ui.PointerDeviceKind.mouse) {
      return event.buttons == kPrimaryButton;
    }
    return true;
  }

  CalendarTaskGeometry? geometryForTask(String taskId) =>
      _taskGeometries[taskId];

  Rect? localRectForTask(String taskId) => _taskGeometries[taskId]?.rect;

  Rect? globalRectForTask(String taskId) {
    final Rect? rect = localRectForTask(taskId);
    if (rect == null || !attached) {
      return null;
    }
    final Matrix4 transform = getTransformTo(null);
    final Float64List storage = Float64List.fromList(transform.storage);
    final double perspective = storage[15];
    if (perspective == 0 && storage[14] == 0) {
      return MatrixUtils.transformRect(transform, rect);
    }
    final Matrix4 copy = Matrix4.fromList(storage);
    copy
      ..setEntry(2, 0, 0.0)
      ..setEntry(2, 1, 0.0)
      ..setEntry(2, 3, 0.0)
      ..setEntry(3, 0, 0.0)
      ..setEntry(3, 1, 0.0)
      ..setEntry(3, 2, 0.0)
      ..setEntry(3, 3, 1.0);
    return MatrixUtils.transformRect(copy, rect);
  }

  bool containsCalendarItemAt(Offset localPosition) {
    RenderBox? child = firstChild;
    while (child != null) {
      final CalendarSurfaceParentData parentData =
          child.parentData! as CalendarSurfaceParentData;
      if (parentData.geometry.rect.contains(localPosition)) {
        return true;
      }
      child = childAfter(child);
    }
    return false;
  }

  bool _previewOverlapsScheduled(DateTime previewStart, Duration duration) {
    final DateTime previewEnd = previewStart.add(duration);
    final String? draggingId = _interactionController?.draggingTaskId;
    RenderBox? child = firstChild;
    while (child != null) {
      final parentData = child.parentData as CalendarSurfaceParentData;
      final CalendarTask? task = parentData.task;
      if (task != null && task.scheduledTime != null && task.id != draggingId) {
        final DateTime taskStart = task.scheduledTime!;
        final DateTime taskEnd =
            task.effectiveEndDate ??
            taskStart.add(task.duration ?? const Duration(hours: 1));
        if (previewStart.isBefore(taskEnd) && previewEnd.isAfter(taskStart)) {
          return true;
        }
      }
      final MeetingOccurrence? meeting = parentData.meeting;
      if (meeting != null &&
          !meeting.isAllDay &&
          previewStart.isBefore(meeting.end) &&
          previewEnd.isAfter(meeting.start)) {
        return true;
      }
      child = childAfter(child);
    }
    return false;
  }

  Rect? columnBoundsForDate(DateTime date) => _geometryForDate(date)?.bounds;

  double? columnWidthForOffset(Offset localOffset) =>
      _geometryForOffset(localOffset)?.bounds.width;

  bool _isInTimeColumn(Offset localPosition) =>
      localPosition.dx <= _timeColumnWidth;

  Offset? _globalToLocalIfAttached(Offset globalPosition) {
    if (!attached || !hasSize) {
      return null;
    }
    return globalToLocal(globalPosition);
  }

  Offset _contentClampedDragLocalOffset(Offset localPosition) {
    final Offset clamped = _clampLocalOffset(localPosition);
    final double effectiveWidth = size.width.isFinite && size.width > 0
        ? size.width
        : clamped.dx;
    if (effectiveWidth <= _timeColumnWidth) {
      return clamped;
    }
    final double minimumContentDx = (_timeColumnWidth + 1).clamp(
      0.0,
      effectiveWidth,
    );
    if (clamped.dx < minimumContentDx) {
      return Offset(minimumContentDx, clamped.dy);
    }
    return clamped;
  }

  Offset _clampLocalOffset(Offset localPosition) {
    final double effectiveWidth = size.width.isFinite && size.width > 0
        ? size.width
        : (_dayGeometries.isNotEmpty
              ? _dayGeometries.last.bounds.right
              : localPosition.dx);
    final double effectiveHeight = size.height.isFinite && size.height > 0
        ? size.height
        : (_dayGeometries.isNotEmpty
              ? _dayGeometries.last.bounds.bottom
              : localPosition.dy);
    final double dx = localPosition.dx.clamp(0.0, effectiveWidth);
    final double dy = localPosition.dy.clamp(0.0, effectiveHeight);
    return Offset(dx, dy);
  }

  DateTime? slotForOffset(Offset localOffset) {
    if (_metrics == null || _dayGeometries.isEmpty) {
      return null;
    }
    final CalendarLayoutMetrics resolvedMetrics = _metrics!;
    final double slotHeight = resolvedMetrics.slotHeight;
    if (slotHeight <= 0) {
      return null;
    }
    final double rawSlotsFromStart = localOffset.dy / slotHeight;
    final int slotIndex = rawSlotsFromStart.floor();
    final int minutesFromStart = slotIndex * resolvedMetrics.minutesPerSlot;
    final int maxMinutes = (endHour - startHour) * 60;
    final int clampedMinutes = minutesFromStart.clamp(0, maxMinutes);
    final int totalMinutes = startHour * 60 + clampedMinutes;
    final int hour = totalMinutes ~/ 60;
    final int minute = totalMinutes % 60;

    _DayColumnGeometry? geometry;
    for (final _DayColumnGeometry candidate in _dayGeometries) {
      if (_rectContainsInclusive(candidate.bounds, localOffset)) {
        geometry = candidate;
        break;
      }
    }
    geometry ??= _dayGeometries.isEmpty ? null : _dayGeometries.first;
    if (geometry == null) {
      return null;
    }

    return _displayTimeZone.resolveSlot(
      DateTime.utc(
        geometry.date.year,
        geometry.date.month,
        geometry.date.day,
        hour,
        minute,
      ),
    );
  }

  DragPreview? previewForGlobalPosition(Offset globalPosition) {
    final TaskInteractionController? controller = _interactionController;
    final CalendarTask? draggingTask = controller?.draggingTaskSnapshot;
    final CalendarLayoutMetrics? metrics = _metrics;
    if (controller == null || draggingTask == null || metrics == null) {
      return null;
    }

    final Offset? rawLocalPosition = _globalToLocalIfAttached(globalPosition);
    if (rawLocalPosition == null) {
      return null;
    }
    final Offset localPosition = _contentClampedDragLocalOffset(
      rawLocalPosition,
    );

    final _DayColumnGeometry? columnGeometry = _geometryForOffset(
      localPosition,
    );
    if (columnGeometry == null) {
      return null;
    }

    final _PreviewMetrics? previewMetrics = _computePreviewMetricsForPointer(
      localPosition: localPosition,
      globalPosition: globalPosition,
      metrics: metrics,
      controller: controller,
      draggingTask: draggingTask,
      columnGeometry: columnGeometry,
    );
    if (previewMetrics == null) {
      return null;
    }

    return DragPreview(
      start: previewMetrics.start,
      duration: previewMetrics.duration,
    );
  }

  Duration _resolvePreviewDuration(
    TaskInteractionController controller,
    CalendarTask task,
  ) {
    final Duration? explicitDuration =
        controller.draggingTaskSnapshot?.effectiveDuration ??
        task.effectiveDuration;
    if (explicitDuration != null && explicitDuration.inMinutes > 0) {
      return explicitDuration;
    }

    final bool scheduledDrag =
        controller.dragOriginSlot != null ||
        controller.dragStartScheduledTime != null ||
        controller.draggingTaskSnapshot?.scheduledTime != null;
    if (scheduledDrag) {
      final CalendarLayoutMetrics? metrics = _metrics;
      final double? height = controller.draggingTaskHeight;
      if (metrics != null &&
          height != null &&
          height.isFinite &&
          height > 0 &&
          metrics.slotHeight > 0) {
        final double slots = height / metrics.slotHeight;
        final int minutes = math.max<int>(
          metrics.minutesPerSlot,
          (slots * metrics.minutesPerSlot).round(),
        );
        if (minutes > 0) {
          return Duration(minutes: minutes);
        }
      }
    }

    return controller.draggingTaskSnapshot?.duration ??
        task.duration ??
        const Duration(hours: 1);
  }

  double _pointerOffsetForDrag(TaskInteractionController controller) {
    final double? stored = controller.dragPointerOffsetFromTop;
    if (stored != null && stored.isFinite && stored >= 0) {
      return stored;
    }
    final double? height = controller.draggingTaskHeight;
    if (height != null && height.isFinite && height > 0) {
      return height / 2;
    }
    final CalendarLayoutMetrics? metrics = _metrics;
    if (metrics != null && metrics.slotHeight > 0) {
      return metrics.slotHeight / 2;
    }
    return 0.0;
  }

  DateTime _clampPreviewStart(
    DateTime candidate,
    DateTime targetDate,
    Duration previewDuration, {
    required bool snapToStep,
  }) {
    final DateTime dayStart = DateTime.utc(
      targetDate.year,
      targetDate.month,
      targetDate.day,
      startHour,
    );
    final DateTime dayEnd = DateTime.utc(
      targetDate.year,
      targetDate.month,
      targetDate.day,
      endHour,
    );

    if (candidate.isBefore(dayStart)) {
      return dayStart;
    }

    DateTime latestStart;
    if (snapToStep) {
      final int stepMinutes = minutesPerStep <= 0 ? 15 : minutesPerStep;
      latestStart = dayEnd.subtract(Duration(minutes: stepMinutes));
    } else {
      latestStart = dayEnd.subtract(previewDuration);
    }
    if (latestStart.isBefore(dayStart)) {
      latestStart = dayStart;
    }
    if (candidate.isAfter(latestStart)) {
      return latestStart;
    }
    return candidate;
  }

  void handleDragPayloadUpdate(
    CalendarDragPayload payload,
    Offset dragTargetOffset,
  ) {
    if (payload.source == CalendarDragPayloadSource.taskSurface) {
      return;
    }
    final Offset pointerGlobal = _pointerGlobalForPayloadOnly(
      payload,
      dragTargetOffset,
    );
    _ensureExternalDragInitialized(payload, dragTargetOffset, pointerGlobal);
    _handleExternalDragUpdate(payload, dragTargetOffset);
  }

  void handleDragPayloadDrop(
    CalendarDragPayload payload,
    Offset dragTargetOffset,
  ) {
    final Offset pointerGlobal = _pointerGlobalForPayloadOnly(
      payload,
      dragTargetOffset,
    );
    _ensureExternalDragInitialized(payload, dragTargetOffset, pointerGlobal);
    _handleExternalDragDrop(payload, dragTargetOffset);
  }

  void handleDragPayloadExit(CalendarDragPayload payload) {
    if (payload.source == CalendarDragPayloadSource.taskSurface) {
      return;
    }
    _handleExternalDragExit(payload.task.id);
  }

  void _handleExternalDragUpdate(
    CalendarDragPayload payload,
    Offset dragTargetOffset,
  ) {
    final TaskInteractionController? controller = _interactionController;
    final Offset pointerGlobal = controller == null
        ? _pointerGlobalForPayloadOnly(payload, dragTargetOffset)
        : _pointerGlobalForDragTarget(
            payload: payload,
            dragTargetOffset: dragTargetOffset,
            controller: controller,
          );
    final bool handled = dispatchActiveDragUpdate(pointerGlobal);
    if (handled && controller != null && !controller.dragHasMoved) {
      controller.markDragMoved();
    }
  }

  void _handleExternalDragExit([String? taskId]) {
    final CalendarInteractionSession? session =
        _interactionController?.activeInteractionSession;
    final bool isMatchingExternalDrag =
        session != null &&
        session.isDrag &&
        session.source == CalendarInteractionSource.external &&
        (taskId == null || session.taskId == taskId);
    if (isMatchingExternalDrag) {
      _interactionController?.clearPreview();
    }
    onDragExit?.call();
    onDragAutoScrollStop?.call();
    _updateHoverTask(null);
  }

  void _handleExternalDragDrop(
    CalendarDragPayload payload,
    Offset dragTargetOffset,
  ) {
    final TaskInteractionController? controller = _interactionController;
    final CalendarTask? draggingTask = controller?.draggingTaskSnapshot;
    final Offset pointerGlobal = controller == null
        ? _pointerGlobalForPayloadOnly(payload, dragTargetOffset)
        : _pointerGlobalForDragTarget(
            payload: payload,
            dragTargetOffset: dragTargetOffset,
            controller: controller,
          );
    DateTime? dropStart;
    if (controller != null) {
      controller.updateDragPointerGlobalPosition(pointerGlobal);
    }
    if (controller != null && draggingTask != null) {
      dropStart = _dropStartForGlobalPosition(
        globalPosition: pointerGlobal,
        controller: controller,
        draggingTask: draggingTask,
      );
    }
    if (dropStart != null) {
      onDragEnd?.call(
        CalendarSurfaceDragEndDetails(
          slotStart: dropStart,
          globalPosition: pointerGlobal,
        ),
      );
    } else {
      onDragExit?.call();
    }
    onDragAutoScrollStop?.call();
    _updateHoverTask(null);
  }

  void _ensureExternalDragInitialized(
    CalendarDragPayload payload,
    Offset dragTargetOffset,
    Offset pointerGlobal,
  ) {
    final TaskInteractionController? controller = _interactionController;
    if (controller == null) {
      return;
    }
    if (controller.draggingTaskId != null &&
        controller.draggingTaskId == payload.task.id) {
      return;
    }
    final CalendarLayoutMetrics? metrics = _metrics;
    Size feedbackSize =
        payload.sourceBounds?.size ??
        Size(
          controller.draggingTaskWidth ?? 0,
          controller.draggingTaskHeight ?? metrics?.slotHeight ?? 0,
        );
    if (payload.originSlot == null) {
      final double slotHeight = metrics?.slotHeight ?? 0;
      final Duration duration =
          payload.snapshot.duration ??
          payload.task.duration ??
          const Duration(hours: 1);
      double resolvedHeight =
          feedbackSize.height.isFinite && feedbackSize.height > 0
          ? feedbackSize.height
          : 0.0;
      if (metrics != null) {
        final double durationHeight = metrics.heightForDuration(duration);
        if (durationHeight.isFinite && durationHeight > 0) {
          resolvedHeight = math.max(resolvedHeight, durationHeight);
        }
      }
      if (slotHeight > 0) {
        resolvedHeight = math.max(resolvedHeight, slotHeight);
      }
      if (resolvedHeight > 0) {
        feedbackSize = Size(feedbackSize.width, resolvedHeight);
      }
    }
    final Offset pointerOffset = _resolvePointerOffset(
      controller: controller,
      payload: payload,
      feedbackSize: feedbackSize,
      globalPosition: pointerGlobal,
    );
    controller.beginExternalDrag(
      task: payload.task,
      snapshot: payload.snapshot,
      pointerOffset: pointerOffset,
      feedbackSize: feedbackSize,
      globalPosition: dragTargetOffset,
    );
  }

  Offset _resolvePointerOffset({
    required TaskInteractionController controller,
    required CalendarDragPayload payload,
    required Size feedbackSize,
    required Offset globalPosition,
  }) {
    final double width = feedbackSize.width;
    double dx;
    if (payload.pointerNormalizedX != null && width.isFinite && width > 0) {
      dx = (width * payload.pointerNormalizedX!).clamp(0.0, width);
    } else if (payload.sourceBounds != null) {
      dx = globalPosition.dx - payload.sourceBounds!.left;
      if (width.isFinite && width > 0) {
        dx = dx.clamp(0.0, width);
      }
    } else {
      dx = controller.dragAnchorDx ?? 0.0;
    }

    final double height = feedbackSize.height;
    double? dy = payload.pointerOffsetY;
    if (dy == null || !dy.isFinite) {
      dy = controller.dragPointerOffsetFromTop;
    }
    final bool dyInvalid = dy == null || !dy.isFinite;
    if (dyInvalid) {
      dy = (height.isFinite && height > 0) ? height / 2 : 0.0;
    }
    if (height.isFinite && height > 0) {
      dy = dy.clamp(0.0, height);
    } else if (dy < 0) {
      dy = 0.0;
    }
    return Offset(dx, dy);
  }

  Color _slotBackgroundColor({
    required bool isInert,
    required bool isToday,
    required int hour,
    required bool isEvenSlot,
  }) {
    if (isInert) {
      final Color inactiveBase =
          Color.lerp(
            calendarSidebarBackgroundColor,
            calendarTitleColor,
            0.18,
          ) ??
          calendarSidebarBackgroundColor;
      final Color inactiveAlt =
          Color.lerp(inactiveBase, calendarTitleColor, 0.08) ?? inactiveBase;
      return isEvenSlot ? inactiveBase : inactiveAlt;
    }
    if (isToday) {
      final double targetAlpha = isEvenSlot
          ? calendarTodaySlotLightOpacity
          : calendarTodaySlotDarkOpacity;
      return calendarPrimaryColor.withValues(alpha: targetAlpha);
    }
    if (hour.isEven) {
      return isEvenSlot ? calendarStripedSlotColor : calendarBackgroundColor;
    }
    return isEvenSlot ? calendarBackgroundColor : calendarStripedSlotColor;
  }

  bool _slotsMatch(DateTime? a, DateTime? b) {
    if (identical(a, b)) {
      return true;
    }
    if (a == null || b == null) {
      return a == null && b == null;
    }
    return a.isAtSameMomentAs(b);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  double _verticalOffsetForTime(
    DateTime timestamp,
    CalendarLayoutMetrics metrics,
  ) {
    final double totalMinutes =
        (timestamp.hour * 60 + timestamp.minute) +
        (timestamp.second / 60.0) +
        (timestamp.millisecond / 60000.0) +
        (timestamp.microsecond / 60000000.0);
    final double minutesFromStart = totalMinutes - (startHour * 60).toDouble();
    final double clamped = minutesFromStart.clamp(0.0, 24.0 * 60.0);
    return metrics.verticalOffsetForMinutes(clamped);
  }
}
