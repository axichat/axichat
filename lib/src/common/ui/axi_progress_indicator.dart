// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:material_ui/material_ui.dart';

class AxiProgressIndicator extends StatelessWidget {
  const AxiProgressIndicator({
    super.key,
    this.color,
    this.semanticsLabel,
    this.controller,
    this.diameter,
    this.iconSize,
  }) : assert(diameter == null || iconSize == null);

  final Color? color;
  final String? semanticsLabel;
  final AnimationController? controller;

  final double? diameter;

  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final targetDiameter = switch (iconSize) {
      final size? => size - sizing.progressIndicatorStrokeWidth,
      null => diameter ?? sizing.progressIndicatorMinDiameter,
    };
    final paintedDiameter = targetDiameter.clamp(
      sizing.progressIndicatorMinDiameter,
      sizing.progressIndicatorMaxDiameter,
    );
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox.square(
        dimension:
            iconSize ??
            (diameter == null ? sizing.progressIndicatorSize : paintedDiameter),
        child: OverflowBox(
          minWidth: paintedDiameter,
          maxWidth: paintedDiameter,
          minHeight: paintedDiameter,
          maxHeight: paintedDiameter,
          child: ClipRect(
            child: CircularProgressIndicator(
              color: color ?? context.colorScheme.foreground,
              controller: controller,
              semanticsLabel: semanticsLabel,
              strokeWidth: sizing.progressIndicatorStrokeWidth,
              strokeAlign: CircularProgressIndicator.strokeAlignInside,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
  }
}
