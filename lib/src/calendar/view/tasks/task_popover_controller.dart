// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'dart:ui' show clampDouble;

import 'package:flutter/widgets.dart';

import 'package:axichat/src/calendar/view/tasks/edit_task_dropdown.dart';
import 'package:axichat/src/common/ui/ui.dart';

class TaskPopoverLayout {
  const TaskPopoverLayout({required this.topLeft, required this.maxHeight});

  final Offset topLeft;
  final double maxHeight;
}

TaskPopoverLayout calculateTaskPopoverLayout({
  required Rect bounds,
  required Size screenSize,
  required EdgeInsets safePadding,
  required double screenMargin,
  required double popoverGap,
  double bottomInset = 0,
  double dropdownWidth = calendarTaskPopoverWidth,
  double dropdownMaxHeight = calendarGridPopoverMaxHeight,
}) {
  final double usableLeft = safePadding.left + screenMargin;
  final double usableRight =
      screenSize.width - safePadding.right - screenMargin;
  final double usableTop = safePadding.top + screenMargin;
  final double usableBottom =
      screenSize.height - safePadding.bottom - bottomInset - screenMargin;
  final double usableHeight = math.max(0, usableBottom - usableTop);

  final double leftSpace = bounds.left - usableLeft;
  final double rightSpace = usableRight - bounds.right;

  final bool placeOnRight;
  if (rightSpace >= dropdownWidth && leftSpace < dropdownWidth) {
    placeOnRight = true;
  } else if (leftSpace >= dropdownWidth && rightSpace < dropdownWidth) {
    placeOnRight = false;
  } else {
    placeOnRight = rightSpace >= leftSpace;
  }

  final height = math.min(dropdownMaxHeight, usableHeight);
  final top = clampDouble(
    bounds.center.dy - height / 2,
    usableTop,
    math.max(usableTop, usableBottom - height),
  );

  double left = placeOnRight
      ? bounds.right + popoverGap
      : bounds.left - dropdownWidth - popoverGap;
  left = left.clamp(
    usableLeft,
    math.max(usableLeft, usableRight - dropdownWidth),
  );

  return TaskPopoverLayout(topLeft: Offset(left, top), maxHeight: height);
}

class TaskPopoverLayoutDelegate extends SingleChildLayoutDelegate {
  const TaskPopoverLayoutDelegate({
    required this.anchor,
    required this.gap,
    required this.margin,
  });

  final Rect anchor;
  final double gap;
  final double margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(EdgeInsets.all(margin));

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      calculateTaskPopoverLayout(
        bounds: anchor,
        screenSize: size,
        safePadding: EdgeInsets.zero,
        screenMargin: margin,
        popoverGap: gap,
        dropdownWidth: childSize.width,
        dropdownMaxHeight: childSize.height,
      ).topLeft;

  @override
  bool shouldRelayout(TaskPopoverLayoutDelegate oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.gap != gap ||
      oldDelegate.margin != margin;
}

class TaskPopoverController extends ValueNotifier<Rect> {
  TaskPopoverController({
    required this.taskId,
    required this.opener,
    required Rect anchor,
  }) : super(anchor);

  final String taskId;
  final FocusNode opener;
  final close = EditTaskCloseController();
  final portal = OverlayPortalController()..show();
}
