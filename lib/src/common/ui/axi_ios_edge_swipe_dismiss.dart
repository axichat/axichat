// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'axi_adaptive_layout.dart';

bool axiShouldEnableIosEdgeSwipe(TargetPlatform platform) =>
    !kIsWeb && platform == TargetPlatform.iOS;

class AxiIosEdgeSwipeDismiss extends StatelessWidget {
  const AxiIosEdgeSwipeDismiss({
    super.key,
    required this.child,
    required this.onDismissRequested,
    this.enabled = true,
  });

  final Widget child;
  final FutureOr<bool> Function() onDismissRequested;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!axiShouldEnableIosEdgeSwipe(defaultTargetPlatform)) return child;
    return _CompactPaneTransition(
      primaryChild: null,
      secondaryChild: child,
      showPrimary: true,
      showSecondary: true,
      invertPriority: true,
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      onCompactSecondaryDismiss: enabled ? onDismissRequested : null,
      secondaryPaneIdentity: child.key,
      retainSecondaryOnClose: false,
    );
  }
}

class _CompactPaneTransition extends StatefulWidget {
  const _CompactPaneTransition({
    required this.primaryChild,
    required this.secondaryChild,
    required this.showPrimary,
    required this.showSecondary,
    required this.invertPriority,
    required this.duration,
    required this.onCompactSecondaryDismiss,
    required this.secondaryPaneIdentity,
    required this.retainSecondaryOnClose,
  });

  final Widget? primaryChild;
  final Widget secondaryChild;
  final bool showPrimary;
  final bool showSecondary;
  final bool invertPriority;
  final Duration duration;
  final FutureOr<bool> Function()? onCompactSecondaryDismiss;
  final Object? secondaryPaneIdentity;
  final bool retainSecondaryOnClose;

  @override
  State<_CompactPaneTransition> createState() => _CompactPaneTransitionState();
}

class _CompactPaneTransitionState extends State<_CompactPaneTransition>
    with SingleTickerProviderStateMixin {
  static const double _dismissProgressThreshold = 0.40;
  static const double _dismissVelocityThreshold = 500;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: _targetValue,
  );
  bool _dragging = false;
  bool _dismissInProgress = false;
  Widget? _outgoingSecondary;

  double get _targetValue => _targetValueFor(
    showPrimary: widget.showPrimary,
    showSecondary: widget.showSecondary,
    invertPriority: widget.invertPriority,
  );

  bool get _gestureEnabled =>
      !_dismissInProgress &&
      widget.onCompactSecondaryDismiss != null &&
      widget.showPrimary &&
      widget.showSecondary &&
      widget.invertPriority &&
      axiShouldEnableIosEdgeSwipe(defaultTargetPlatform);

  @override
  void didUpdateWidget(covariant _CompactPaneTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldTargetValue = _targetValueFor(
      showPrimary: oldWidget.showPrimary,
      showSecondary: oldWidget.showSecondary,
      invertPriority: oldWidget.invertPriority,
    );
    if (_targetValue == 1 || widget.duration == Duration.zero) {
      _outgoingSecondary = null;
    } else if (oldWidget.retainSecondaryOnClose &&
        oldTargetValue == 1 &&
        _controller.value > 0) {
      _outgoingSecondary = oldWidget.secondaryChild;
    }
    if (_dismissInProgress) return;
    if (widget.primaryChild == null &&
        widget.onCompactSecondaryDismiss == null &&
        _controller.isDismissed) {
      return;
    }
    if (widget.duration == Duration.zero) {
      _dragging = false;
      _controller.value = _targetValue;
      return;
    }
    if (oldTargetValue != _targetValue) {
      _dragging = false;
      unawaited(_animateToTarget());
    } else if (!_dragging &&
        !_controller.isAnimating &&
        _controller.value != _targetValue) {
      _controller.value = _targetValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secondaryActive = _targetValue == 1 && !_dismissInProgress;
    final primaryActive =
        _targetValue == 0 && !_dismissInProgress && _outgoingSecondary == null;
    final primary = Center(child: widget.primaryChild);
    final secondary = ColoredBox(
      color: context.colorScheme.background,
      child: Center(child: _outgoingSecondary ?? widget.secondaryChild),
    );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = _controller.value;
        final background = AxiPaneSlot(
          visible: widget.showPrimary && progress < 1,
          active: primaryActive,
          child: primary,
        );
        final foreground = AxiPaneSlot(
          visible: progress > 0 || _dismissInProgress,
          active: secondaryActive,
          child: secondary,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (widget.primaryChild == null)
              AxiSwipeBackTransition(
                value: progress,
                foreground: IgnorePointer(
                  ignoring: _dismissInProgress,
                  child: widget.secondaryChild,
                ),
                cupertinoStyle: true,
              )
            else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    background,
                    AxiPageTransition.horizontal(
                      platform: defaultTargetPlatform,
                      animation: _controller,
                      secondaryAnimation: const AlwaysStoppedAnimation<double>(
                        0,
                      ),
                      child: foreground,
                    ),
                  ],
                ),
              )
            else
              AxiSwipeBackTransition(
                value: progress,
                background: background,
                foreground: foreground,
                cupertinoStyle: axiShouldEnableIosEdgeSwipe(
                  defaultTargetPlatform,
                ),
              ),
            if (_gestureEnabled)
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: context.sizing.compactPaneEdgeSwipeWidth,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: _handleHorizontalDragStart,
                  onHorizontalDragUpdate: _handleHorizontalDragUpdate,
                  onHorizontalDragEnd: _handleHorizontalDragEnd,
                  onHorizontalDragCancel: _handleHorizontalDragCancel,
                ),
              ),
          ],
        );
      },
    );
  }

  static double _targetValueFor({
    required bool showPrimary,
    required bool showSecondary,
    required bool invertPriority,
  }) {
    if (showPrimary && showSecondary) {
      return invertPriority ? 1 : 0;
    }
    return showSecondary ? 1 : 0;
  }

  void _handleHorizontalDragStart(DragStartDetails details) {
    if (!_gestureEnabled) {
      return;
    }
    _controller.stop();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _dragging = true;
    });
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_dragging || _dismissInProgress) {
      return;
    }
    final width = context.size?.width ?? 0;
    if (width <= 0) {
      return;
    }
    final delta =
        details.delta.dx *
        (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    _controller.value = (_controller.value - (delta / width)).clamp(0.0, 1.0);
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    if (!_dragging || _dismissInProgress) {
      return;
    }
    final velocity =
        details.velocity.pixelsPerSecond.dx *
        (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    final draggedProgress = 1 - _controller.value;
    if (draggedProgress >= _dismissProgressThreshold ||
        velocity >= _dismissVelocityThreshold) {
      unawaited(_completeDismiss());
      return;
    }
    _handleHorizontalDragCancel();
  }

  void _handleHorizontalDragCancel() {
    if (!_dragging || _dismissInProgress) {
      return;
    }
    setState(() {
      _dragging = false;
    });
    unawaited(_animateTo(1));
  }

  Future<void> _completeDismiss() async {
    final secondaryIdentity = widget.secondaryPaneIdentity;
    setState(() {
      _dismissInProgress = true;
      _dragging = false;
    });
    var dismissed = false;
    try {
      final reachedHome = await _animateTo(0);
      if (mounted &&
          reachedHome &&
          _targetValue == 1 &&
          secondaryIdentity == widget.secondaryPaneIdentity) {
        dismissed = await widget.onCompactSecondaryDismiss?.call() ?? false;
      }
    } finally {
      if (mounted) {
        setState(() {
          _dismissInProgress = false;
          _outgoingSecondary = null;
        });
        if (!dismissed || secondaryIdentity != widget.secondaryPaneIdentity) {
          await _animateTo(_targetValue);
        }
      }
    }
  }

  Future<void> _animateToTarget() async {
    final reachedTarget = await _animateTo(_targetValue);
    if (mounted &&
        reachedTarget &&
        _targetValue == 0 &&
        _outgoingSecondary != null) {
      setState(() => _outgoingSecondary = null);
    }
  }

  Future<bool> _animateTo(double value) async {
    if (_controller.value == value) {
      _controller.stop();
      return true;
    }
    final duration = widget.duration;
    if (duration == Duration.zero) {
      _controller.value = value;
      return true;
    }
    try {
      final curve = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? Curves.linear
          : Curves.easeInOutCubic;
      final motion = value == 0
          ? _controller.animateBack(value, duration: duration, curve: curve)
          : _controller.animateTo(value, duration: duration, curve: curve);
      await motion.orCancel;
      return true;
    } on TickerCanceled {
      return false;
    }
  }
}

class AxiSwipeBackTransition extends StatelessWidget {
  static const double _backgroundParallaxFraction = 1 / 3;

  const AxiSwipeBackTransition({
    super.key,
    required this.value,
    required this.foreground,
    required this.cupertinoStyle,
    this.background,
  });

  final double value;
  final Widget foreground;
  final bool cupertinoStyle;
  final Widget? background;

  @override
  Widget build(BuildContext context) {
    final barrierColor = context.dialogBarrierColor;
    final scrimAlpha = cupertinoStyle
        ? (barrierColor.a *
                  context.motion.compactPaneSwipeScrimOpacityFactor *
                  value)
              .clamp(0.0, 1.0)
        : 0.0;
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              constraints.maxWidth *
              (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
          final background = this.background;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (background != null)
                Transform.translate(
                  key: const ValueKey('swipe-background'),
                  offset: Offset(
                    cupertinoStyle && !context.reducePlatformMotion
                        ? -width * value * _backgroundParallaxFraction
                        : 0,
                    0,
                  ),
                  child: background,
                ),
              if (scrimAlpha > 0 && background != null)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: barrierColor.withValues(alpha: scrimAlpha),
                    ),
                  ),
                ),
              Transform.translate(
                key: const ValueKey('swipe-foreground'),
                offset: Offset(width * (1 - value), 0),
                child: foreground,
              ),
            ],
          );
        },
      ),
    );
  }
}
