// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_animate/flutter_animate.dart';

class AxiPopoverFadeEffect extends Effect<double> {
  const AxiPopoverFadeEffect({super.duration}) : super(begin: 0, end: 1);

  @override
  Widget build(
    BuildContext context,
    Widget child,
    AnimationController controller,
    EffectEntry entry,
  ) {
    return AxiPopoverFade(
      animation: buildAnimation(controller, entry),
      child: child,
    );
  }
}

class AxiPopoverFade extends StatelessWidget {
  const AxiPopoverFade({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  static final _fadeIn = CurveTween(curve: const Interval(0, 0.3));

  @override
  Widget build(BuildContext context) {
    return DualTransitionBuilder(
      animation: animation,
      forwardBuilder: (context, animation, child) =>
          FadeTransition(opacity: animation.drive(_fadeIn), child: child),
      reverseBuilder: (context, animation, child) =>
          FadeTransition(opacity: ReverseAnimation(animation), child: child),
      child: child,
    );
  }
}
