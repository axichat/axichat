// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

class AxiAnimatedSize extends StatefulWidget {
  const AxiAnimatedSize({
    super.key,
    required this.duration,
    this.reverseDuration,
    this.layoutKey,
    this.curve = Curves.linear,
    this.alignment = Alignment.center,
    this.clipBehavior = Clip.hardEdge,
    this.child,
    this.onEnd,
  });

  final Duration duration;
  final Duration? reverseDuration;
  final Key? layoutKey;
  final Curve curve;
  final AlignmentGeometry alignment;
  final Clip clipBehavior;
  final Widget? child;
  final VoidCallback? onEnd;

  @override
  State<AxiAnimatedSize> createState() => _AxiAnimatedSizeState();
}

class _AxiAnimatedSizeState extends State<AxiAnimatedSize> {
  final GlobalKey _childKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(
      key: _childKey,
      child: widget.child ?? const SizedBox.shrink(),
    );
    final isInstant =
        widget.duration == Duration.zero &&
        (widget.reverseDuration == null ||
            widget.reverseDuration == Duration.zero);
    if (isInstant) {
      return child;
    }
    return AnimatedSize(
      key: widget.layoutKey,
      duration: widget.duration,
      reverseDuration: widget.reverseDuration,
      curve: widget.curve,
      alignment: widget.alignment,
      clipBehavior: widget.clipBehavior,
      onEnd: widget.onEnd,
      child: child,
    );
  }
}
