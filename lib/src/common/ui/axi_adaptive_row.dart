// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class AxiAdaptiveRow extends StatelessWidget {
  const AxiAdaptiveRow({
    super.key,
    required this.leading,
    required this.trailing,
  });

  final Widget leading;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => _AdaptiveRowLayout(
    spacing: context.spacing.s,
    textDirection: Directionality.of(context),
    leading: leading,
    trailing: trailing,
  );
}

class _AdaptiveRowLayout extends MultiChildRenderObjectWidget {
  _AdaptiveRowLayout({
    required this.spacing,
    required this.textDirection,
    required Widget leading,
    required Widget trailing,
  }) : super(children: [leading, trailing]);

  final double spacing;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAdaptiveRow(spacing: spacing, textDirection: textDirection);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAdaptiveRow renderObject,
  ) {
    renderObject
      ..spacing = spacing
      ..textDirection = textDirection;
  }
}

class _AdaptiveRowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderAdaptiveRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _AdaptiveRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _AdaptiveRowParentData> {
  _RenderAdaptiveRow({
    required double spacing,
    required TextDirection textDirection,
  }) : _spacing = spacing,
       _textDirection = textDirection;

  double _spacing;
  set spacing(double value) {
    if (_spacing == value) return;
    _spacing = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AdaptiveRowParentData) {
      child.parentData = _AdaptiveRowParentData();
    }
  }

  Size _rowSize(BoxConstraints constraints, Size leading, Size trailing) {
    final width = leading.width + _spacing + trailing.width;
    return constraints.constrain(
      Size(
        constraints.hasBoundedWidth ? constraints.maxWidth : width,
        width > constraints.maxWidth
            ? leading.height + _spacing + trailing.height
            : math.max(leading.height, trailing.height),
      ),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    return _rowSize(
      constraints,
      firstChild!.getDryLayout(childConstraints),
      lastChild!.getDryLayout(childConstraints),
    );
  }

  @override
  void performLayout() {
    final leading = firstChild!;
    final trailing = lastChild!;
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    leading.layout(childConstraints, parentUsesSize: true);
    trailing.layout(childConstraints, parentUsesSize: true);
    size = _rowSize(constraints, leading.size, trailing.size);
    final wraps =
        leading.size.width + _spacing + trailing.size.width > size.width;
    (leading.parentData! as _AdaptiveRowParentData).offset = Offset(
      _textDirection == TextDirection.ltr ? 0 : size.width - leading.size.width,
      wraps ? 0 : (size.height - leading.size.height) / 2,
    );
    (trailing.parentData! as _AdaptiveRowParentData).offset = Offset(
      _textDirection == TextDirection.ltr
          ? size.width - trailing.size.width
          : 0,
      wraps
          ? leading.size.height + _spacing
          : (size.height - trailing.size.height) / 2,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
