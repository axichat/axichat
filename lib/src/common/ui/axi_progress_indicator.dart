// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:flutter/material.dart';

class AxiProgressIndicator extends StatelessWidget {
  const AxiProgressIndicator({
    super.key,
    this.color,
    this.semanticsLabel,
    this.controller,
    this.diameter,
  });

  final Color? color;
  final String? semanticsLabel;
  final AnimationController? controller;

  final double? diameter;

  @override
  Widget build(BuildContext context) {
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox.square(
        dimension: diameter ?? context.sizing.progressIndicatorSize,
        child: Padding(
          padding: diameter == null
              ? EdgeInsets.all(context.spacing.xxs)
              : EdgeInsets.zero,
          child: CircularProgressIndicator(
            color: color ?? context.colorScheme.foreground,
            controller: controller,
            semanticsLabel: semanticsLabel,
            strokeWidth: context.sizing.progressIndicatorStrokeWidth,
          ),
        ),
      ),
    );
  }
}
