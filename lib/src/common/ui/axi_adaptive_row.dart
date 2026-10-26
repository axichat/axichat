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
    this.allowLeadingWrap = false,
    this.mainAxisSize = MainAxisSize.max,
  });

  final Widget leading;
  final Widget trailing;
  final bool allowLeadingWrap;
  final MainAxisSize mainAxisSize;

  @override
  Widget build(BuildContext context) => _AdaptiveRowLayout(
    spacing: context.spacing.s,
    allowLeadingWrap: allowLeadingWrap,
    mainAxisSize: mainAxisSize,
    textDirection: Directionality.of(context),
    leading: leading,
    trailing: trailing,
  );
}

class _AdaptiveRowLayout extends MultiChildRenderObjectWidget {
  _AdaptiveRowLayout({
    required this.spacing,
    required this.allowLeadingWrap,
    required this.mainAxisSize,
    required this.textDirection,
    required Widget leading,
    required Widget trailing,
  }) : super(children: [leading, trailing]);

  final double spacing;
  final bool allowLeadingWrap;
  final MainAxisSize mainAxisSize;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAdaptiveRow(
    spacing: spacing,
    textDirection: textDirection,
    allowLeadingWrap: allowLeadingWrap,
    mainAxisSize: mainAxisSize,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAdaptiveRow renderObject,
  ) {
    renderObject
      ..mainAxisSize = mainAxisSize
      ..allowLeadingWrap = allowLeadingWrap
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
    required bool allowLeadingWrap,
    required MainAxisSize mainAxisSize,
    required TextDirection textDirection,
  }) : _mainAxisSize = mainAxisSize,
       _allowLeadingWrap = allowLeadingWrap,
       _spacing = spacing,
       _textDirection = textDirection;

  MainAxisSize _mainAxisSize;
  set mainAxisSize(MainAxisSize value) {
    if (_mainAxisSize == value) return;
    _mainAxisSize = value;
    markNeedsLayout();
  }

  bool _allowLeadingWrap;
  set allowLeadingWrap(bool value) {
    if (_allowLeadingWrap == value) return;
    _allowLeadingWrap = value;
    markNeedsLayout();
  }

  BoxConstraints _leadingConstraints(
    BoxConstraints constraints,
    double trailingWidth,
  ) {
    final remaining = constraints.maxWidth - _spacing - trailingWidth;
    return BoxConstraints(
      maxWidth:
          _allowLeadingWrap &&
              constraints.hasBoundedWidth &&
              remaining > 0 &&
              firstChild!.getMinIntrinsicWidth(double.infinity) <= remaining
          ? remaining
          : constraints.maxWidth,
    );
  }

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
        constraints.hasBoundedWidth && _mainAxisSize == MainAxisSize.max
            ? constraints.maxWidth
            : width,
        width > constraints.maxWidth
            ? leading.height + _spacing + trailing.height
            : math.max(leading.height, trailing.height),
      ),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    final trailingSize = lastChild!.getDryLayout(childConstraints);
    return _rowSize(
      constraints,
      firstChild!.getDryLayout(
        _leadingConstraints(constraints, trailingSize.width),
      ),
      trailingSize,
    );
  }

  @override
  void performLayout() {
    final leading = firstChild!;
    final trailing = lastChild!;
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    trailing.layout(childConstraints, parentUsesSize: true);
    leading.layout(
      _leadingConstraints(constraints, trailing.size.width),
      parentUsesSize: true,
    );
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
