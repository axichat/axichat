// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/widgets.dart';

import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/grid/calendar_render_surface.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';

class CalendarSurfaceDragTarget extends StatelessWidget {
  const CalendarSurfaceDragTarget({
    super.key,
    required this.controller,
    required this.child,
  });

  final CalendarSurfaceController controller;
  final Widget child;

  bool _update(DragTargetDetails<CalendarDragPayload> details) =>
      controller.dispatchDragPayloadUpdate(details.data, details.offset);

  @override
  Widget build(BuildContext context) {
    final active = AxiRouteVisibility.isInteractiveOf(context);
    return DragTarget<CalendarDragPayload>(
      onWillAcceptWithDetails: (details) => active && _update(details),
      onMove: active ? _update : null,
      onAcceptWithDetails: (details) {
        if (active) {
          controller.dispatchDragPayloadDrop(details.data, details.offset);
        }
      },
      onLeave: (payload) {
        if (payload != null) controller.dispatchDragPayloadExit(payload);
      },
      builder: (context, _, _) => child,
    );
  }
}
