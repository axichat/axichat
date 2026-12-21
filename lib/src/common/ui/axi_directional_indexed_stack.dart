// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:material_ui/material_ui.dart';

class AxiDirectionalIndexedStack extends StatefulWidget {
  const AxiDirectionalIndexedStack({
    super.key,
    required this.index,
    required this.children,
    required this.duration,
    this.curve = Curves.easeInOutCubic,
    this.alignment = Alignment.center,
    this.animationEnabled = true,
  });

  final int index;
  final List<Widget> children;
  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;
  final bool animationEnabled;

  @override
  State<AxiDirectionalIndexedStack> createState() =>
      _AxiDirectionalIndexedStackState();
}

class _AxiDirectionalIndexedStackState extends State<AxiDirectionalIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Map<int, Animation<Offset>> _positions = const {};
  late int _activeIndex = _resolveIndex(widget.index);

  Duration get _duration =>
      widget.animationEnabled && !context.reducePlatformMotion
      ? widget.duration
      : Duration.zero;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(_finishTransition);
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_duration == Duration.zero) _finishTransition();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AxiDirectionalIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIndex = _resolveIndex(widget.index);
    final duration = _duration;
    if (duration == Duration.zero ||
        _activeIndex >= widget.children.length ||
        oldWidget.children.isEmpty ||
        !oldWidget.animationEnabled) {
      _activeIndex = nextIndex;
      _finishTransition();
      return;
    }
    if (nextIndex == _activeIndex) return;

    final starts = <int, double>{
      if (_positions.isEmpty) _activeIndex: 0,
      for (final entry in _positions.entries)
        if (entry.value.value.dx.abs() < 1) entry.key: entry.value.value.dx,
    };
    final target =
        starts[nextIndex] ??
        (nextIndex > _activeIndex
            ? starts.values.reduce(math.max) + 1
            : starts.values.reduce(math.min) - 1);
    starts[nextIndex] = target;
    final progress = _controller.drive(CurveTween(curve: widget.curve));
    _positions = {
      for (final entry in starts.entries)
        entry.key: Tween<Offset>(
          begin: Offset(entry.value, 0),
          end: Offset(entry.value - target, 0),
        ).animate(progress),
    };
    _activeIndex = nextIndex;
    _controller.duration = duration;
    _controller.forward(from: 0);
  }

  void _finishTransition() {
    _controller.stop();
    _positions = const {};
  }

  int _resolveIndex(int index) {
    if (widget.children.isEmpty) {
      return 0;
    }
    return index.clamp(0, widget.children.length - 1).toInt();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.children.isEmpty) {
      return const SizedBox.shrink();
    }

    return Stack(
      fit: StackFit.expand,
      alignment: widget.alignment,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _AxiDirectionalIndexedStackChild(
            active: i == _activeIndex,
            position: _positions[i],
            child: widget.children[i],
          ),
      ],
    );
  }
}

class _AxiDirectionalIndexedStackChild extends StatelessWidget {
  const _AxiDirectionalIndexedStackChild({
    required this.active,
    required this.position,
    required this.child,
  });

  final bool active;
  final Animation<Offset>? position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final visible = active || position != null;
    return Offstage(
      offstage: !visible,
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeFocus(
          excluding: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: SlideTransition(
              position: position ?? const AlwaysStoppedAnimation(Offset.zero),
              textDirection: Directionality.of(context),
              child: TickerMode(
                enabled: visible,
                child: TooltipVisibility(
                  visible: active && TooltipVisibility.of(context),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
