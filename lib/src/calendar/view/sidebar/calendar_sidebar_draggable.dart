// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, HitTestEntry, RenderMetaData, RendererBinding;
import 'package:flutter/widgets.dart';

import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_exclude.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_drag_onboarding.dart';

class CalendarSidebarDraggable extends StatefulWidget {
  const CalendarSidebarDraggable({
    super.key,
    required this.task,
    required this.child,
    required this.feedback,
    required this.childWhenDragging,
    this.onDragSessionStarted,
    this.onDragSessionEnded,
    this.onDragGlobalPositionChanged,
    this.requiresLongPress = false,
  });

  final CalendarTask task;
  final Widget child;
  final Widget feedback;
  final Widget childWhenDragging;
  final VoidCallback? onDragSessionStarted;
  final VoidCallback? onDragSessionEnded;
  final ValueChanged<Offset>? onDragGlobalPositionChanged;
  final bool requiresLongPress;

  @override
  State<CalendarSidebarDraggable> createState() =>
      _CalendarSidebarDraggableState();
}

class _CalendarSidebarDraggableState extends State<CalendarSidebarDraggable>
    with AutomaticKeepAliveClientMixin<CalendarSidebarDraggable> {
  bool _dragSessionActive = false;
  bool _suppressDrag = false;
  int? _activePointerId;
  int? _routedPointerId;
  Offset? _trackedPointer;
  VoidCallback? _onSessionEnded;
  ValueChanged<Offset>? _onPositionChanged;

  @override
  bool get wantKeepAlive => _dragSessionActive;

  bool _isDragExcluded(Offset localPosition) {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) {
      return false;
    }
    final BoxHitTestResult result = BoxHitTestResult();
    box.hitTest(result, position: localPosition);
    for (final HitTestEntry entry in result.path) {
      final Object target = entry.target;
      if (target is RenderMetaData &&
          target.metaData == CalendarDragExclude.marker) {
        return true;
      }
    }
    return false;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_dragSessionActive) {
      return;
    }

    final bool shouldSuppress = _isDragExcluded(event.localPosition);
    if (shouldSuppress != _suppressDrag) {
      if (!mounted) {
        return;
      }
      setState(() => _suppressDrag = shouldSuppress);
    }
    if (shouldSuppress) {
      return;
    }

    _activePointerId = event.pointer;
    _trackedPointer = event.position;
  }

  void _handlePointerUpOrCancel(PointerEvent event) {
    if (_dragSessionActive) {
      return;
    }
    if (_activePointerId == event.pointer) {
      _activePointerId = null;
      _trackedPointer = null;
    }
    if (_suppressDrag) {
      if (mounted) {
        setState(() => _suppressDrag = false);
      } else {
        _suppressDrag = false;
      }
    }
  }

  void _handleDragStarted() {
    if (_dragSessionActive) {
      return;
    }
    _dragSessionActive = true;
    _onSessionEnded = widget.onDragSessionEnded;
    _onPositionChanged = widget.onDragGlobalPositionChanged;
    updateKeepAlive();
    _startPointerTracking();
    widget.onDragSessionStarted?.call();
    notifyCalendarTaskDragTipTaskPickedUp(context);
    final Offset? pointer = _trackedPointer;
    if (pointer != null) {
      _onPositionChanged?.call(pointer);
    }
  }

  void _handleDragUpdated(DragUpdateDetails details) {
    if (_activePointerId == null) {
      _trackedPointer = details.globalPosition;
      _onPositionChanged?.call(details.globalPosition);
    }
  }

  void _handleDragFinished() {
    if (!_dragSessionActive) return;
    _dragSessionActive = false;
    if (mounted) updateKeepAlive();
    final onSessionEnded = _onSessionEnded;
    _onSessionEnded = null;
    _onPositionChanged = null;
    _stopPointerTracking();
    _trackedPointer = null;
    onSessionEnded?.call();
  }

  void _startPointerTracking() {
    final int? pointerId = _activePointerId;
    if (pointerId == null) {
      return;
    }
    RendererBinding.instance.pointerRouter.addRoute(
      pointerId,
      _handlePointerRoute,
    );
    _routedPointerId = pointerId;
  }

  void _handlePointerRoute(PointerEvent event) {
    if (event.pointer != _activePointerId) {
      return;
    }
    if (event is PointerMoveEvent) {
      _trackedPointer = event.position;
      _onPositionChanged?.call(event.position);
      return;
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _stopPointerTracking();
    }
  }

  void _stopPointerTracking() {
    final int? pointerId = _routedPointerId;
    if (pointerId != null) {
      RendererBinding.instance.pointerRouter.removeRoute(
        pointerId,
        _handlePointerRoute,
      );
      _routedPointerId = null;
    }
    _activePointerId = null;
  }

  @override
  void dispose() {
    if (!_dragSessionActive) _stopPointerTracking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final Widget listener = Listener(
      onPointerDown: _handlePointerDown,
      onPointerUp: _handlePointerUpOrCancel,
      onPointerCancel: _handlePointerUpOrCancel,
      child: widget.child,
    );

    final payload = CalendarDragPayload(
      task: widget.task,
      snapshot: widget.task,
      source: CalendarDragPayloadSource.sidebar,
    );
    final feedback = FractionalTranslation(
      translation: const Offset(-0.5, -0.5),
      child: widget.feedback,
    );

    if (widget.requiresLongPress) {
      return LongPressDraggable<CalendarDragPayload>(
        data: payload,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        maxSimultaneousDrags: _suppressDrag ? 0 : 1,
        feedback: feedback,
        childWhenDragging: widget.childWhenDragging,
        rootOverlay: true,
        onDragStarted: _handleDragStarted,
        onDragUpdate: _handleDragUpdated,
        onDragCompleted: _handleDragFinished,
        onDraggableCanceled: (_, _) => _handleDragFinished(),
        child: listener,
      );
    }

    return Draggable<CalendarDragPayload>(
      data: payload,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      maxSimultaneousDrags: _suppressDrag ? 0 : 1,
      feedback: feedback,
      childWhenDragging: widget.childWhenDragging,
      rootOverlay: true,
      onDragStarted: _handleDragStarted,
      onDragUpdate: _handleDragUpdated,
      onDragCompleted: _handleDragFinished,
      onDraggableCanceled: (_, _) => _handleDragFinished(),
      child: listener,
    );
  }
}
