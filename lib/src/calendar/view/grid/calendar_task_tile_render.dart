// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

// ignore_for_file: unnecessary_getters_setters

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';

typedef TaskTileContextMenuCallback =
    void Function(Offset localPosition, Offset normalizedPosition);

extension PointerDeviceKindX on PointerDeviceKind {
  bool get usesResizeLongPress => switch (this) {
    PointerDeviceKind.touch => true,
    PointerDeviceKind.stylus => true,
    PointerDeviceKind.invertedStylus => true,
    PointerDeviceKind.mouse => false,
    PointerDeviceKind.trackpad => false,
    PointerDeviceKind.unknown => true,
  };
}

class CalendarTaskTileRenderRegion extends SingleChildRenderObjectWidget {
  const CalendarTaskTileRenderRegion({
    super.key,
    required this.task,
    required this.interactionController,
    required this.minutesPerStep,
    this.viewportScrollOffsetProvider,
    required this.stepHeight,
    required this.enableInteractions,
    required this.enableMutations,
    required this.isSelectionMode,
    required this.isSelected,
    required this.isPopoverOpen,
    required this.onResizePreview,
    required this.onResizeEnd,
    required this.onResizePointerMove,
    required this.onTap,
    required this.onToggleSelection,
    required this.onContextMenuPosition,
    this.handleExtent = 8.0,
    this.touchHoldDelay = kLongPressTimeout,
    required super.child,
  });

  final CalendarTask task;
  final TaskInteractionController interactionController;
  final int minutesPerStep;
  final double Function()? viewportScrollOffsetProvider;
  final double stepHeight;
  final bool enableInteractions;
  final bool enableMutations;
  final bool isSelectionMode;
  final bool isSelected;
  final bool isPopoverOpen;
  final ValueChanged<CalendarTask>? onResizePreview;
  final ValueChanged<CalendarTask>? onResizeEnd;
  final ValueChanged<Offset>? onResizePointerMove;
  final void Function(CalendarTask task, Rect globalBounds)? onTap;
  final VoidCallback? onToggleSelection;
  final TaskTileContextMenuCallback? onContextMenuPosition;
  final double handleExtent;
  final Duration touchHoldDelay;

  @override
  RenderCalendarTaskTile createRenderObject(BuildContext context) {
    return RenderCalendarTaskTile(
      task: task,
      interactionController: interactionController,
      minutesPerStep: minutesPerStep,
      viewportScrollOffsetProvider: viewportScrollOffsetProvider,
      stepHeight: stepHeight,
      enableInteractions: enableInteractions,
      enableMutations: enableMutations,
      isSelectionMode: isSelectionMode,
      isSelected: isSelected,
      isPopoverOpen: isPopoverOpen,
      onResizePreview: onResizePreview,
      onResizeEnd: onResizeEnd,
      onResizePointerMove: onResizePointerMove,
      onTap: onTap,
      onToggleSelection: onToggleSelection,
      onContextMenuPosition: onContextMenuPosition,
      handleExtent: handleExtent,
      touchHoldDelay: touchHoldDelay,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderCalendarTaskTile renderObject,
  ) {
    renderObject
      ..task = task
      ..interactionController = interactionController
      ..minutesPerStep = minutesPerStep
      ..viewportScrollOffsetProvider = viewportScrollOffsetProvider
      ..stepHeight = stepHeight
      ..enableInteractions = enableInteractions
      ..enableMutations = enableMutations
      ..isSelectionMode = isSelectionMode
      ..isSelected = isSelected
      ..isPopoverOpen = isPopoverOpen
      ..onResizePreview = onResizePreview
      ..onResizeEnd = onResizeEnd
      ..onResizePointerMove = onResizePointerMove
      ..onTap = onTap
      ..onToggleSelection = onToggleSelection
      ..onContextMenuPosition = onContextMenuPosition
      ..handleExtent = handleExtent
      ..touchHoldDelay = touchHoldDelay;
  }
}

class RenderCalendarTaskTile extends RenderMouseRegion {
  RenderCalendarTaskTile({
    required CalendarTask task,
    required TaskInteractionController interactionController,
    required int minutesPerStep,
    double Function()? viewportScrollOffsetProvider,
    required double stepHeight,
    required bool enableInteractions,
    required bool enableMutations,
    required bool isSelectionMode,
    required bool isSelected,
    required bool isPopoverOpen,
    ValueChanged<CalendarTask>? onResizePreview,
    ValueChanged<CalendarTask>? onResizeEnd,
    ValueChanged<Offset>? onResizePointerMove,
    void Function(CalendarTask task, Rect globalBounds)? onTap,
    VoidCallback? onToggleSelection,
    TaskTileContextMenuCallback? onContextMenuPosition,
    double handleExtent = 8.0,
    Duration touchHoldDelay = kLongPressTimeout,
    super.child,
  }) : _task = task,
       _interactionController = interactionController,
       _minutesPerStep = minutesPerStep,
       _viewportScrollOffsetProvider = viewportScrollOffsetProvider,
       _stepHeight = stepHeight,
       _enableInteractions = enableInteractions,
       _enableMutations = enableMutations,
       _isSelectionMode = isSelectionMode,
       _isSelected = isSelected,
       _isPopoverOpen = isPopoverOpen,
       _onResizePreview = onResizePreview,
       _onResizeEnd = onResizeEnd,
       _onResizePointerMove = onResizePointerMove,
       _onTap = onTap,
       _onToggleSelection = onToggleSelection,
       _onContextMenuPosition = onContextMenuPosition,
       _handleExtent = handleExtent,
       _touchHoldDelay = touchHoldDelay {
    onEnter = _handlePointerEnter;
    onExit = _handlePointerExit;
    cursor = enableInteractions
        ? SystemMouseCursors.click
        : SystemMouseCursors.forbidden;
  }

  double _handleExtent;
  static const double _tapSlop = 3.0;
  static const double _touchHandleHorizontalFraction = 0.45;
  static const double _touchHandleHorizontalMax = 56.0;
  static const double _touchHandleHorizontalMin = 28.0;

  CalendarTask _task;
  TaskInteractionController _interactionController;
  int _minutesPerStep;
  double Function()? _viewportScrollOffsetProvider;
  double _stepHeight;
  bool _enableInteractions;
  bool _enableMutations;
  bool _isSelectionMode;
  bool _isSelected;
  bool _isPopoverOpen;
  ValueChanged<CalendarTask>? _onResizePreview;
  ValueChanged<CalendarTask>? _onResizeEnd;
  ValueChanged<Offset>? _onResizePointerMove;
  void Function(CalendarTask task, Rect globalBounds)? _onTap;
  VoidCallback? _onToggleSelection;
  TaskTileContextMenuCallback? _onContextMenuPosition;
  Duration _touchHoldDelay;
  double get handleExtent => _handleExtent;
  set handleExtent(double value) {
    if (_handleExtent == value) {
      return;
    }
    _handleExtent = value.clamp(4.0, double.infinity);
  }

  Duration get touchHoldDelay => _touchHoldDelay;
  set touchHoldDelay(Duration value) {
    if (_touchHoldDelay == value) {
      return;
    }
    _touchHoldDelay = value;
  }

  int? _activePointer;
  Offset? _downLocalPosition;
  bool _resizeActive = false;
  bool _pendingTap = false;
  bool _lastPointerSecondary = false;
  String? _activeHandle;
  LongPressGestureRecognizer? _resizeLongPressRecognizer;
  String? _pendingResizeHandle;
  bool _useLongPressMoveUpdates = false;
  Offset? _lastLongPressLocalPosition;
  Offset? _lastResizeGlobalPosition;
  double _resizeAnchorPointerGlobalY = 0;
  double _resizeAnchorScrollOffset = 0;
  double _resizeAnchorStartHour = 0;
  double _resizeAnchorDurationHours = 1;
  double _currentStartHour = 0;
  double _currentDurationHours = 1;
  DateTime? _tempScheduled;
  Duration? _tempDuration;

  bool get _hasMouseInput =>
      RendererBinding.instance.mouseTracker.mouseIsConnected;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    RendererBinding.instance.mouseTracker.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    RendererBinding.instance.mouseTracker.removeListener(markNeedsPaint);
    super.detach();
  }

  CalendarTask get task => _task;
  set task(CalendarTask value) {
    if (_task == value) {
      return;
    }
    _task = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  TaskInteractionController get interactionController => _interactionController;
  set interactionController(TaskInteractionController value) {
    if (_interactionController == value) {
      return;
    }
    _interactionController = value;
  }

  int get minutesPerStep => _minutesPerStep;
  set minutesPerStep(int value) {
    if (_minutesPerStep == value) return;
    _minutesPerStep = value;
  }

  double Function()? get viewportScrollOffsetProvider =>
      _viewportScrollOffsetProvider;
  set viewportScrollOffsetProvider(double Function()? value) {
    if (_viewportScrollOffsetProvider == value) {
      return;
    }
    _viewportScrollOffsetProvider = value;
  }

  double get stepHeight => _stepHeight;
  set stepHeight(double value) {
    if (_stepHeight == value) return;
    _stepHeight = value;
  }

  bool get enableInteractions => _enableInteractions;
  set enableInteractions(bool value) {
    if (_enableInteractions == value) return;
    _enableInteractions = value;
    cursor = value ? SystemMouseCursors.click : SystemMouseCursors.forbidden;
    markNeedsSemanticsUpdate();
  }

  bool get enableMutations => _enableMutations;
  set enableMutations(bool value) {
    if (_enableMutations == value) return;
    _enableMutations = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  bool get isSelectionMode => _isSelectionMode;
  set isSelectionMode(bool value) {
    if (_isSelectionMode == value) return;
    _isSelectionMode = value;
    markNeedsSemanticsUpdate();
  }

  bool get isSelected => _isSelected;
  set isSelected(bool value) {
    if (_isSelected == value) return;
    _isSelected = value;
    markNeedsSemanticsUpdate();
  }

  bool get isPopoverOpen => _isPopoverOpen;
  set isPopoverOpen(bool value) {
    if (_isPopoverOpen == value) return;
    _isPopoverOpen = value;
  }

  ValueChanged<CalendarTask>? get onResizePreview => _onResizePreview;
  set onResizePreview(ValueChanged<CalendarTask>? value) {
    _onResizePreview = value;
  }

  ValueChanged<CalendarTask>? get onResizeEnd => _onResizeEnd;
  set onResizeEnd(ValueChanged<CalendarTask>? value) {
    _onResizeEnd = value;
  }

  ValueChanged<Offset>? get onResizePointerMove => _onResizePointerMove;
  set onResizePointerMove(ValueChanged<Offset>? value) {
    _onResizePointerMove = value;
  }

  void Function(CalendarTask task, Rect globalBounds)? get onTap => _onTap;
  set onTap(void Function(CalendarTask task, Rect globalBounds)? value) {
    _onTap = value;
  }

  VoidCallback? get onToggleSelection => _onToggleSelection;
  set onToggleSelection(VoidCallback? value) {
    _onToggleSelection = value;
  }

  TaskTileContextMenuCallback? get onContextMenuPosition =>
      _onContextMenuPosition;
  set onContextMenuPosition(TaskTileContextMenuCallback? value) {
    _onContextMenuPosition = value;
  }

  bool get _isDraggingSelf => interactionController.isDraggingTask(task);

  bool get _canResize =>
      enableInteractions &&
      enableMutations &&
      task.scheduledTime != null &&
      size.height > 0;

  bool get _usesTouchHandles => _handleExtent > 10;

  bool get _showHandles {
    final double available = (size.height - 4).clamp(0.0, double.infinity);
    return enableInteractions &&
        enableMutations &&
        !task.isCompleted &&
        available >= 14 &&
        !_isDraggingSelf;
  }

  Duration get _wallDuration {
    final start = task.scheduledTime;
    final end = task.effectiveEndDate;
    return start != null && end != null
        ? end.copyWith(isUtc: true).difference(start.copyWith(isUtc: true))
        : task.duration ?? const Duration(hours: 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (!_showHandles ||
        (_hasMouseInput &&
            !_usesTouchHandles &&
            !_resizeActive &&
            interactionController.hoveredTaskId.value != task.id)) {
      return;
    }
    final Canvas canvas = context.canvas;
    final Rect bounds = offset & size;
    final double lineWidth = math.min(size.width * 0.3, 40);
    const double lineHeight = 3;
    final double dx = bounds.left + (bounds.width - lineWidth) / 2;
    final Paint paint = Paint()
      ..color = task.priorityColor.withValues(alpha: 0.5);
    if (_resizeActive && _activeHandle == 'top') {
      paint.color = task.priorityColor.withValues(alpha: 0.85);
    }
    final Rect topRect = Rect.fromLTWH(
      dx,
      bounds.top + 2,
      lineWidth,
      lineHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(topRect, const Radius.circular(1.5)),
      paint,
    );
    paint.color = task.priorityColor.withValues(
      alpha: _resizeActive && _activeHandle == 'bottom' ? 0.85 : 0.5,
    );
    final Rect bottomRect = Rect.fromLTWH(
      dx,
      bounds.bottom - lineHeight - 2,
      lineWidth,
      lineHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bottomRect, const Radius.circular(1.5)),
      paint,
    );
  }

  @override
  void handleEvent(PointerEvent event, covariant HitTestEntry entry) {
    if (!attached || owner == null) {
      return;
    }
    super.handleEvent(event, entry);
    if (!enableInteractions || _isDraggingSelf) {
      return;
    }
    if (event is PointerHoverEvent) {
      _updateCursor(event.localPosition);
      return;
    }
    if (event is PointerDownEvent) {
      _handlePointerDown(event);
      return;
    }
    if (_activePointer != event.pointer) {
      return;
    }
    if (event is PointerMoveEvent) {
      _handlePointerMove(event);
      return;
    }
    if (event is PointerUpEvent) {
      _handlePointerUp(event);
      return;
    }
    if (event is PointerCancelEvent) {
      _handlePointerCancel();
    }
  }

  void _handlePointerEnter(PointerEnterEvent event) {
    if (isPopoverOpen || !enableInteractions) {
      return;
    }
    interactionController.setHoveringTask(task.id, isRead: task.isRead);
  }

  void _handlePointerExit(PointerExitEvent event) {
    interactionController.clearHoveringTask(task.id);
    cursor = enableInteractions
        ? SystemMouseCursors.click
        : SystemMouseCursors.forbidden;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null && _activePointer != event.pointer) {
      return;
    }
    _activePointer = event.pointer;
    _downLocalPosition = event.localPosition;
    _pendingTap = true;
    _resizeActive = false;
    _activeHandle = null;
    _cancelResizeLongPressRecognizer();
    _lastPointerSecondary = (event.buttons & kSecondaryButton) != 0;
    onContextMenuPosition?.call(
      event.localPosition,
      _normalizedFromLocal(event.localPosition),
    );
    final bool primaryButton = _isPrimaryButton(event);
    if (primaryButton) {
      final String? handle = _canResize
          ? _hitHandle(event.localPosition)
          : null;
      final CalendarTaskPointerTarget pointerTarget = switch (handle) {
        'top' => CalendarTaskPointerTarget.resizeTop,
        'bottom' => CalendarTaskPointerTarget.resizeBottom,
        _ => CalendarTaskPointerTarget.body,
      };
      interactionController.beginTaskPointerClassification(
        taskId: task.id,
        pointerId: event.pointer,
        target: pointerTarget,
      );
      interactionController.acknowledgeTaskInteraction(
        task.id,
        isRead: task.isRead,
      );
      if (_canResize && handle != null && !_resizeActive) {
        if (_shouldDelayResizeForPointer(event)) {
          _startResizeLongPressRecognizer(handle, event);
        } else {
          _beginResize(handle, event.position);
        }
        return;
      }
    } else if (_hitHandle(event.localPosition) != null && _canResize) {
      _updateCursor(event.localPosition);
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final double slop = _pointerMoveSlop(event.kind);
    if (_resizeLongPressRecognizer != null &&
        _pendingResizeHandle != null &&
        _downLocalPosition != null &&
        (event.localPosition - _downLocalPosition!).distance > slop) {
      _cancelResizeLongPressRecognizer();
    }
    if (_resizeActive) {
      if (!_useLongPressMoveUpdates) {
        _updateResize(event);
      }
      return;
    }
    if (_downLocalPosition != null &&
        (event.localPosition - _downLocalPosition!).distance > slop) {
      _pendingTap = false;
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    _cancelResizeLongPressRecognizer();
    if (_resizeActive) {
      _endResize();
      _resetPointerState();
      return;
    }
    final CalendarInteractionSession? session =
        interactionController.activeInteractionSession;
    if (session != null && session.isDrag && session.taskId == task.id) {
      _resetPointerState();
      return;
    }
    if (_pendingTap && !_lastPointerSecondary) {
      _triggerTap();
    }
    _resetPointerState();
  }

  void _handlePointerCancel() {
    _cancelResizeLongPressRecognizer();
    if (_resizeActive) {
      interactionController.endResizeInteraction(task.id);
    }
    _resetPointerState();
  }

  void _triggerTap() {
    if (isSelectionMode) {
      onToggleSelection?.call();
      return;
    }
    final Rect bounds = _globalBounds();
    if (bounds == Rect.zero) {
      return;
    }
    onTap?.call(task, bounds);
  }

  bool _shouldDelayResizeForPointer(PointerDownEvent event) {
    final PointerDeviceKind kind = event.kind;
    if (kind == PointerDeviceKind.unknown) {
      return !_hasMouseInput;
    }
    return kind.usesResizeLongPress;
  }

  bool _isPrimaryButton(PointerDownEvent event) {
    final bool primaryPressed = (event.buttons & kPrimaryButton) != 0;
    if (primaryPressed) {
      return true;
    }
    if (event.buttons != 0) {
      return false;
    }
    final PointerDeviceKind kind = event.kind;
    if (kind == PointerDeviceKind.mouse || kind == PointerDeviceKind.trackpad) {
      return false;
    }
    if (kind == PointerDeviceKind.unknown && _hasMouseInput) {
      return false;
    }
    return true;
  }

  void _startResizeLongPressRecognizer(String handle, PointerDownEvent event) {
    _pendingResizeHandle = handle;
    final LongPressGestureRecognizer recognizer =
        LongPressGestureRecognizer(duration: _touchHoldDelay)
          ..onLongPressStart = (details) {
            final String? pendingHandle = _pendingResizeHandle;
            if (pendingHandle == null || _resizeActive) {
              return;
            }
            _useLongPressMoveUpdates = true;
            _lastLongPressLocalPosition = details.localPosition;
            _beginResize(pendingHandle, details.globalPosition);
          }
          ..onLongPressMoveUpdate = _handleLongPressMoveUpdate
          ..onLongPressEnd = (_) {
            _cancelResizeLongPressRecognizer();
          }
          ..onLongPressUp = () {
            _cancelResizeLongPressRecognizer();
          };
    _resizeLongPressRecognizer = recognizer;
    recognizer.addPointer(event);
  }

  void _cancelResizeLongPressRecognizer() {
    _pendingResizeHandle = null;
    _resizeLongPressRecognizer?.dispose();
    _resizeLongPressRecognizer = null;
    _useLongPressMoveUpdates = false;
    _lastLongPressLocalPosition = null;
  }

  @override
  void dispose() {
    _cancelResizeLongPressRecognizer();
    super.dispose();
  }

  Rect _globalBounds() {
    if (!attached || !hasSize) {
      return Rect.zero;
    }
    final PipelineOwner? pipelineOwner = owner;
    if (pipelineOwner == null) {
      return Rect.zero;
    }
    try {
      final Offset origin = localToGlobal(Offset.zero);
      return origin & size;
    } catch (_) {
      return Rect.zero;
    }
  }

  void _resetPointerState() {
    final int? activePointer = _activePointer;
    if (activePointer != null) {
      interactionController.clearTaskPointerClassification(
        taskId: task.id,
        pointerId: activePointer,
      );
    }
    _activePointer = null;
    _downLocalPosition = null;
    _resizeActive = false;
    _pendingTap = false;
    _activeHandle = null;
    _useLongPressMoveUpdates = false;
    _lastLongPressLocalPosition = null;
    _lastResizeGlobalPosition = null;
    _resizeAnchorPointerGlobalY = 0;
    _resizeAnchorScrollOffset = 0;
    _resizeAnchorStartHour = 0;
    _resizeAnchorDurationHours = 1;
    cursor = enableInteractions
        ? SystemMouseCursors.click
        : SystemMouseCursors.forbidden;
  }

  void _beginResize(String handle, Offset globalPosition) {
    _pendingResizeHandle = null;
    _resizeActive = true;
    _activeHandle = handle;
    final int? activePointer = _activePointer;
    if (activePointer != null) {
      interactionController.clearTaskPointerClassification(
        taskId: task.id,
        pointerId: activePointer,
      );
    }
    interactionController.beginResizeInteraction(
      taskId: task.id,
      handle: handle,
      globalPosition: globalPosition,
    );
    interactionController.registerResizeAutoScrollHandler(
      _handleResizeAutoScrollDelta,
    );
    final DateTime? start = task.scheduledTime;
    _currentStartHour = (start?.hour ?? 0) + ((start?.minute ?? 0) / 60.0);
    _currentDurationHours = _wallDuration.inMinutes / 60.0;
    _tempScheduled = null;
    _tempDuration = null;
    _lastResizeGlobalPosition = globalPosition;
    _resetResizeAnchor(pointerGlobalY: globalPosition.dy);
    HapticFeedback.selectionClick();
  }

  void _updateResize(PointerMoveEvent event) {
    onResizePointerMove?.call(event.position);
    _lastResizeGlobalPosition = event.position;
    interactionController.updateResizePointerGlobalPosition(event.position);
    _recomputeResizeFromCurrentPointer();
  }

  void _handleLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (!_resizeActive || !_useLongPressMoveUpdates) {
      return;
    }
    final Offset? last = _lastLongPressLocalPosition;
    _lastLongPressLocalPosition = details.localPosition;
    if (last == null) {
      return;
    }
    onResizePointerMove?.call(details.globalPosition);
    _lastResizeGlobalPosition = details.globalPosition;
    interactionController.updateResizePointerGlobalPosition(
      details.globalPosition,
    );
    _recomputeResizeFromCurrentPointer();
  }

  double _pointerMoveSlop(PointerDeviceKind kind) {
    if (kind == PointerDeviceKind.touch ||
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus) {
      return kTouchSlop;
    }
    if (kind == PointerDeviceKind.unknown && !_hasMouseInput) {
      return kTouchSlop;
    }
    return _tapSlop;
  }

  double _currentViewportScrollOffset() {
    return _viewportScrollOffsetProvider?.call() ?? 0.0;
  }

  void _resetResizeAnchor({required double pointerGlobalY}) {
    _resizeAnchorPointerGlobalY = pointerGlobalY;
    _resizeAnchorScrollOffset = _currentViewportScrollOffset();
    _resizeAnchorStartHour = _currentStartHour;
    _resizeAnchorDurationHours = _currentDurationHours;
  }

  double _minimumResizeDurationHours() {
    final double stepMinutes = (minutesPerStep <= 0 ? 15 : minutesPerStep)
        .clamp(1, 120)
        .toDouble();
    return stepMinutes / 60.0;
  }

  double? _topHandleBoundaryGlobalY() {
    final Rect bounds = _globalBounds();
    if (bounds == Rect.zero) {
      return null;
    }
    final double boundaryOffset = math.min(handleExtent, bounds.height);
    return bounds.top + boundaryOffset;
  }

  double? _bottomHandleBoundaryGlobalY() {
    final Rect bounds = _globalBounds();
    if (bounds == Rect.zero) {
      return null;
    }
    final double boundaryOffset = math.min(handleExtent, bounds.height);
    return bounds.bottom - boundaryOffset;
  }

  bool _pointerIsOutsideValidResizeRegion(double pointerGlobalY) {
    if (_activeHandle == 'bottom') {
      final double? topBoundary = _topHandleBoundaryGlobalY();
      return topBoundary != null && pointerGlobalY < topBoundary;
    }
    if (_activeHandle == 'top') {
      final double? bottomBoundary = _bottomHandleBoundaryGlobalY();
      return bottomBoundary != null && pointerGlobalY > bottomBoundary;
    }
    return false;
  }

  void _recomputeResizeFromCurrentPointer() {
    if (!_resizeActive || _activeHandle == null) {
      return;
    }
    final Offset? globalPosition = _lastResizeGlobalPosition;
    if (globalPosition == null) {
      return;
    }
    final double pointerGlobalY = globalPosition.dy;
    final double deltaPixels =
        (pointerGlobalY - _resizeAnchorPointerGlobalY) +
        (_currentViewportScrollOffset() - _resizeAnchorScrollOffset);
    final double resolvedStepHeight = stepHeight == 0 ? 1 : stepHeight;
    final double steps = deltaPixels / resolvedStepHeight;
    final int deltaSteps = steps > 0 ? steps.floor() : steps.ceil();
    final double stepMinutes = (minutesPerStep <= 0 ? 15 : minutesPerStep)
        .clamp(1, 120)
        .toDouble();
    final double minDurationHours = _minimumResizeDurationHours();
    final bool outsideValidRegion = _pointerIsOutsideValidResizeRegion(
      pointerGlobalY,
    );

    if (outsideValidRegion) {
      if (_activeHandle == 'top') {
        final DateTime scheduled = task.scheduledTime!;
        final double currentEndHour =
            (_resizeAnchorStartHour + _resizeAnchorDurationHours).clamp(
              0.0,
              24.0,
            );
        _currentStartHour = currentEndHour - minDurationHours;
        _currentDurationHours = minDurationHours;
        final int startMinutes = (_currentStartHour * 60).round();
        _tempScheduled = scheduled.gridClockAt(
          startMinutes ~/ 60,
          startMinutes % 60,
        );
      } else if (_activeHandle == 'bottom') {
        _currentStartHour = _resizeAnchorStartHour;
        _currentDurationHours = minDurationHours;
        _tempScheduled = task.scheduledTime;
      }
      _tempDuration = Duration(minutes: (_currentDurationHours * 60).round());
      _resetResizeAnchor(pointerGlobalY: pointerGlobalY);
      final CalendarTask? preview = _resizePreview();
      if (preview != null) {
        onResizePreview?.call(preview);
      }
      return;
    }

    final double hoursDelta = (deltaSteps * stepMinutes) / 60.0;

    if (_activeHandle == 'top') {
      final DateTime scheduled = task.scheduledTime!;
      final double currentEndHour =
          (_resizeAnchorStartHour + _resizeAnchorDurationHours).clamp(
            0.0,
            24.0,
          );
      final double newStartHour = (_resizeAnchorStartHour + hoursDelta).clamp(
        0.0,
        currentEndHour - minDurationHours,
      );
      final double newDuration = (currentEndHour - newStartHour).clamp(
        minDurationHours,
        24.0,
      );
      _currentStartHour = newStartHour;
      _currentDurationHours = newDuration;
      final int startMinutes = (_currentStartHour * 60).round();
      final DateTime updatedStart = scheduled.gridClockAt(
        startMinutes ~/ 60,
        startMinutes % 60,
      );
      _tempScheduled = updatedStart;
      _tempDuration = Duration(minutes: (_currentDurationHours * 60).round());
    } else if (_activeHandle == 'bottom') {
      final double maxDuration = 24.0 - _resizeAnchorStartHour;
      final double nextDuration = (_resizeAnchorDurationHours + hoursDelta)
          .clamp(minDurationHours, maxDuration);
      _currentStartHour = _resizeAnchorStartHour;
      _currentDurationHours = nextDuration;
      _tempScheduled = task.scheduledTime;
      _tempDuration = Duration(minutes: (_currentDurationHours * 60).round());
    }

    final CalendarTask? preview = _resizePreview();
    if (preview != null) {
      onResizePreview?.call(preview);
    }
  }

  void _handleResizeAutoScrollDelta(double _) {
    _recomputeResizeFromCurrentPointer();
  }

  void _endResize() {
    final CalendarTask? preview = _resizePreview();
    interactionController.endResizeInteraction(task.id);
    _resizeActive = false;
    _activeHandle = null;
    final CalendarTask result = preview ?? task;
    onResizeEnd?.call(result);
    _tempScheduled = null;
    _tempDuration = null;
  }

  CalendarTask? _resizePreview() {
    final DateTime? schedule = _tempScheduled ?? task.scheduledTime;
    final Duration? duration = _tempDuration ?? task.duration;
    if (schedule?.copyWith(isUtc: true) ==
            task.scheduledTime?.copyWith(isUtc: true) &&
        (_tempDuration == null || duration == _wallDuration)) {
      return null;
    }
    return task.copyWith(
      scheduledTime: schedule,
      duration: duration,
      endDate: schedule != null && duration != null
          ? schedule.copyWith(isUtc: true).add(duration)
          : task.endDate,
    );
  }

  String? _hitHandle(Offset localPosition) {
    if (!_showHandles) {
      return null;
    }
    final double width = size.width;
    if (_usesTouchHandles && width.isFinite && width > 0) {
      final double handleWidth = math.max(
        _touchHandleHorizontalMin,
        math.min(
          width * _touchHandleHorizontalFraction,
          _touchHandleHorizontalMax,
        ),
      );
      final double left = (width - handleWidth) / 2;
      final double right = left + handleWidth;
      if (localPosition.dx < left || localPosition.dx > right) {
        return null;
      }
    }
    if (localPosition.dy <= _handleExtent) {
      return 'top';
    }
    if (localPosition.dy >= size.height - _handleExtent) {
      return 'bottom';
    }
    return null;
  }

  Offset _normalizedFromLocal(Offset localPosition) {
    final double width = size.width <= 0 ? 1 : size.width;
    final double height = size.height <= 0 ? 1 : size.height;
    return Offset(
      (localPosition.dx / width).clamp(0.0, 1.0),
      (localPosition.dy / height).clamp(0.0, 1.0),
    );
  }

  void _updateCursor(Offset localPosition) {
    final String? handle = _hitHandle(localPosition);
    if (handle != null && _showHandles) {
      if (cursor != SystemMouseCursors.resizeUpDown) {
        cursor = SystemMouseCursors.resizeUpDown;
      }
    } else if (cursor != SystemMouseCursors.click) {
      cursor = SystemMouseCursors.click;
    }
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isEnabled = enableInteractions
      ..label = task.title
      ..textDirection = TextDirection.ltr;
    if (!enableInteractions) {
      return;
    }
    config.onTap = _handleSemanticTap;
    if (enableMutations) {
      config.onIncrease = _handleSemanticExtend;
      config.onDecrease = _handleSemanticShrink;
      config.onLongPress = _handleSemanticSelect;
      config.isSelected = isSelected;
    }
    config.customSemanticsActions =
        const <CustomSemanticsAction, VoidCallback>{};
  }

  void _handleSemanticTap() {
    interactionController.acknowledgeTaskInteraction(
      task.id,
      isRead: task.isRead,
    );
    if (isSelectionMode) {
      onToggleSelection?.call();
      return;
    }
    onTap?.call(task, _globalBounds());
  }

  void _handleSemanticExtend() {
    if (!_canResize) {
      return;
    }
    _activeHandle = 'bottom';
    _tempDuration = Duration(
      minutes: (_wallDuration.inMinutes + minutesPerStep.clamp(1, 60)).clamp(
        15,
        1440,
      ),
    );
    final CalendarTask? preview = _resizePreview();
    if (preview != null) {
      onResizeEnd?.call(preview);
    }
  }

  void _handleSemanticShrink() {
    if (!_canResize) {
      return;
    }
    _activeHandle = 'bottom';
    final int baseMinutes = _wallDuration.inMinutes;
    final int nextMinutes = math.max(
      minutesPerStep.clamp(1, 60),
      baseMinutes - minutesPerStep,
    );
    _tempDuration = Duration(minutes: nextMinutes);
    final CalendarTask? preview = _resizePreview();
    if (preview != null) {
      onResizeEnd?.call(preview);
    }
  }

  void _handleSemanticSelect() {
    interactionController.acknowledgeTaskInteraction(
      task.id,
      isRead: task.isRead,
    );
    onToggleSelection?.call();
  }
}
