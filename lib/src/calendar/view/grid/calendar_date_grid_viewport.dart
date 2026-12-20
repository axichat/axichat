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
          configuration: _DateGridLayout(
            availableWidth: constraints.maxWidth,
            dateStyle: dateStyle,
            textScaler: MediaQuery.textScalerOf(context),
            textDirection: Directionality.of(context),
            horizontalDatePadding: horizontalDatePadding,
            verticalDatePadding: verticalDatePadding,
            columnGap: columnGap,
            preferredColumnWidth: preferredColumnWidth,
          ),
          child: child,
        ),
      ),
    ),
  );
}

class _DateGridLayout {
  const _DateGridLayout({
    required this.availableWidth,
    required this.dateStyle,
    required this.textScaler,
    required this.textDirection,
    required this.horizontalDatePadding,
    required this.verticalDatePadding,
    required this.columnGap,
    required this.preferredColumnWidth,
  });

  final double availableWidth;
  final TextStyle dateStyle;
  final TextScaler textScaler;
  final TextDirection textDirection;
  final double horizontalDatePadding;
  final double verticalDatePadding;
  final double columnGap;
  final double? preferredColumnWidth;
}

class _DateGridWidth extends SingleChildRenderObjectWidget {
  const _DateGridWidth({required this.configuration, required super.child});

  final _DateGridLayout configuration;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDateGridWidth(configuration);

  @override
  void updateRenderObject(BuildContext context, _RenderDateGridWidth object) =>
      object.configuration = configuration;
}

class _RenderDateGridWidth extends RenderProxyBox
    with RelayoutWhenSystemFontsChangeMixin {
  _RenderDateGridWidth(this._configuration);

  _DateGridLayout _configuration;
  Size? _labelSize;

  set configuration(_DateGridLayout value) {
    final previous = _configuration;
    if (previous.dateStyle != value.dateStyle ||
        previous.textDirection != value.textDirection ||
        previous.textScaler != value.textScaler) {
      _labelSize = null;
    } else if (previous.availableWidth == value.availableWidth &&
        previous.horizontalDatePadding == value.horizontalDatePadding &&
        previous.verticalDatePadding == value.verticalDatePadding &&
        previous.columnGap == value.columnGap &&
        previous.preferredColumnWidth == value.preferredColumnWidth) {
      return;
    }
    _configuration = value;
    markNeedsLayout();
  }

  @override
  void systemFontsDidChange() {
    _labelSize = null;
    super.systemFontsDidChange();
  }

  Size _measureLabels() {
    final configuration = _configuration;
    final painter = TextPainter(
      textDirection: configuration.textDirection,
      textScaler: configuration.textScaler,
    );
    try {
      double labelWidth = 0;
      double labelHeight = 0;
      for (var day = 1; day <= 31; day++) {
        painter
          ..text = TextSpan(text: '$day', style: configuration.dateStyle)
          ..layout();
        labelWidth = math.max(labelWidth, painter.width);
        labelHeight = math.max(labelHeight, painter.height);
      }
      return Size(labelWidth, labelHeight);
    } finally {
      painter.dispose();
    }
  }

  double _gridWidth() {
    final configuration = _configuration;
    final label = _labelSize ??= _measureLabels();
    final columnWidth = math.max(
      label.width + configuration.horizontalDatePadding,
      label.height + configuration.verticalDatePadding,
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
