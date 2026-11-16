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
    this.wrapWhenNeeded = true,
    this.wrapWhenBothLong = false,
    this.mainAxisSize = MainAxisSize.max,
    this.spacing,
  });

  final Widget leading;
  final Widget trailing;
  final bool allowLeadingWrap;
  final bool wrapWhenNeeded;
  final bool wrapWhenBothLong;
  final MainAxisSize mainAxisSize;
  final double? spacing;

  @override
  Widget build(BuildContext context) => _AdaptiveRowLayout(
    spacing: spacing ?? context.spacing.s,
    allowLeadingWrap: allowLeadingWrap,
    wrapWhenNeeded: wrapWhenNeeded,
    wrapWhenBothLong: wrapWhenBothLong,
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
    required this.wrapWhenNeeded,
    required this.wrapWhenBothLong,
    required this.mainAxisSize,
    required this.textDirection,
    required Widget leading,
    required Widget trailing,
  }) : super(children: [leading, trailing]);

  final double spacing;
  final bool allowLeadingWrap;
  final bool wrapWhenNeeded;
  final bool wrapWhenBothLong;
  final MainAxisSize mainAxisSize;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAdaptiveRow(
    spacing: spacing,
    textDirection: textDirection,
    allowLeadingWrap: allowLeadingWrap,
    wrapWhenNeeded: wrapWhenNeeded,
    wrapWhenBothLong: wrapWhenBothLong,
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
      ..wrapWhenNeeded = wrapWhenNeeded
      ..wrapWhenBothLong = wrapWhenBothLong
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
    required bool wrapWhenNeeded,
    required bool wrapWhenBothLong,
    required MainAxisSize mainAxisSize,
    required TextDirection textDirection,
  }) : _mainAxisSize = mainAxisSize,
       _allowLeadingWrap = allowLeadingWrap,
       _wrapWhenNeeded = wrapWhenNeeded,
       _wrapWhenBothLong = wrapWhenBothLong,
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

  bool _wrapWhenNeeded;
  set wrapWhenNeeded(bool value) {
    if (_wrapWhenNeeded == value) return;
    _wrapWhenNeeded = value;
    markNeedsLayout();
  }

  bool _wrapWhenBothLong;
  set wrapWhenBothLong(bool value) {
    if (_wrapWhenBothLong == value) return;
    _wrapWhenBothLong = value;
    markNeedsLayout();
  }

  bool _shouldWrap(BoxConstraints constraints, Size leading, Size trailing) {
    if (!_wrapWhenNeeded ||
        leading.width + _spacing + trailing.width <= constraints.maxWidth) {
      return false;
    }
    if (!_wrapWhenBothLong) return true;
    final availableWidth = math.max(0.0, constraints.maxWidth - _spacing);
    return leading.width > availableWidth / 2 &&
        trailing.width > availableWidth / 2;
  }

  BoxConstraints _leadingConstraints(
    BoxConstraints constraints,
    double trailingWidth,
  ) {
    final remaining = constraints.maxWidth - _spacing - trailingWidth;
    return BoxConstraints(
      maxWidth:
          _wrapWhenNeeded &&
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
        _shouldWrap(constraints, leading, trailing)
            ? leading.height + _spacing + trailing.height
            : math.max(leading.height, trailing.height),
      ),
    );
  }

  ({BoxConstraints leading, BoxConstraints trailing}) _singleLineConstraints(
    BoxConstraints constraints,
    Size leading,
    Size trailing,
  ) {
    final availableWidth = math.max(0.0, constraints.maxWidth - _spacing);
    final trailingWidth = math.min(
      trailing.width,
      availableWidth - math.min(leading.width, availableWidth / 2),
    );
    return (
      leading: BoxConstraints(
        maxWidth: math.min(leading.width, availableWidth - trailingWidth),
      ),
      trailing: BoxConstraints(maxWidth: trailingWidth),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    var trailingSize = lastChild!.getDryLayout(childConstraints);
    var leadingSize = firstChild!.getDryLayout(
      _leadingConstraints(constraints, trailingSize.width),
    );
    if (constraints.hasBoundedWidth &&
        (!_wrapWhenNeeded ||
            _wrapWhenBothLong &&
                !_shouldWrap(constraints, leadingSize, trailingSize))) {
      final rowConstraints = _singleLineConstraints(
        constraints,
        leadingSize,
        trailingSize,
      );
      leadingSize = firstChild!.getDryLayout(rowConstraints.leading);
      trailingSize = lastChild!.getDryLayout(rowConstraints.trailing);
    }
    return _rowSize(constraints, leadingSize, trailingSize);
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
    if (constraints.hasBoundedWidth &&
        (!_wrapWhenNeeded ||
            _wrapWhenBothLong &&
                !_shouldWrap(constraints, leading.size, trailing.size))) {
      final rowConstraints = _singleLineConstraints(
        constraints,
        leading.size,
        trailing.size,
      );
      leading.layout(rowConstraints.leading, parentUsesSize: true);
      trailing.layout(rowConstraints.trailing, parentUsesSize: true);
    }
    size = _rowSize(constraints, leading.size, trailing.size);
    final wraps = _shouldWrap(constraints, leading.size, trailing.size);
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
