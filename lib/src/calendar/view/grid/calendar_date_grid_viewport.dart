// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class CalendarDateGridViewport extends StatelessWidget {
  const CalendarDateGridViewport({
    super.key,
    required this.dateStyle,
    required this.horizontalDatePadding,
    required this.verticalDatePadding,
    required this.columnGap,
    required this.child,
    this.preferredColumnWidth,
    this.controller,
  });

  final TextStyle dateStyle;
  final double horizontalDatePadding;
  final double verticalDatePadding;
  final double columnGap;
  final double? preferredColumnWidth;
  final ScrollController? controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: AlignmentDirectional.topCenter,
      child: SingleChildScrollView(
        controller: controller,
        scrollDirection: Axis.horizontal,
        child: _DateGridWidth(
          availableWidth: constraints.maxWidth,
          dateStyle: dateStyle,
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
          horizontalDatePadding: horizontalDatePadding,
          verticalDatePadding: verticalDatePadding,
          columnGap: columnGap,
          preferredColumnWidth: preferredColumnWidth,
          child: child,
        ),
      ),
    ),
  );
}

class _DateGridWidth extends SingleChildRenderObjectWidget {
  const _DateGridWidth({
    required this.availableWidth,
    required this.dateStyle,
    required this.textScaler,
    required this.textDirection,
    required this.horizontalDatePadding,
    required this.verticalDatePadding,
    required this.columnGap,
    required this.preferredColumnWidth,
    required super.child,
  });

  final double availableWidth;
  final TextStyle dateStyle;
  final TextScaler textScaler;
  final TextDirection textDirection;
  final double horizontalDatePadding;
  final double verticalDatePadding;
  final double columnGap;
  final double? preferredColumnWidth;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDateGridWidth(this);

  @override
  void updateRenderObject(BuildContext context, _RenderDateGridWidth object) =>
      object.configuration = this;
}

class _RenderDateGridWidth extends RenderProxyBox {
  _RenderDateGridWidth(this._configuration);

  _DateGridWidth _configuration;

  set configuration(_DateGridWidth value) {
    _configuration = value;
    markNeedsLayout();
  }

  double _gridWidth() {
    final configuration = _configuration;
    final painter = TextPainter(
      textDirection: configuration.textDirection,
      textScaler: configuration.textScaler,
    );
    double labelWidth = 0;
    double labelHeight = 0;
    for (var day = 1; day <= 31; day++) {
      painter
        ..text = TextSpan(text: '$day', style: configuration.dateStyle)
        ..layout();
      labelWidth = math.max(labelWidth, painter.width);
      labelHeight = math.max(labelHeight, painter.height);
    }
    painter.dispose();
    final columnWidth = math.max(
      labelWidth + configuration.horizontalDatePadding,
      labelHeight + configuration.verticalDatePadding,
    );
    final gaps = configuration.columnGap * (DateTime.daysPerWeek - 1);
    final requiredWidth = columnWidth * DateTime.daysPerWeek + gaps;
    final preferredColumnWidth = configuration.preferredColumnWidth;
    final preferredWidth = preferredColumnWidth == null
        ? configuration.availableWidth
        : math.min(
            configuration.availableWidth,
            preferredColumnWidth * DateTime.daysPerWeek + gaps,
          );
    return math.max(requiredWidth.ceilToDouble(), preferredWidth);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    child!.getDryLayout(constraints.tighten(width: _gridWidth())),
  );

  @override
  void performLayout() {
    child!.layout(
      constraints.tighten(width: _gridWidth()),
      parentUsesSize: true,
    );
    size = constraints.constrain(child!.size);
  }
}
