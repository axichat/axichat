// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiAdaptiveLayout extends StatelessWidget {
  static const Curve _paneResizeCurve = Curves.easeInOutCubic;
  static const Curve _compactSlideCurve = Curves.easeIn;

  const AxiAdaptiveLayout({
    super.key,
    required this.primaryChild,
    required this.secondaryChild,
    this.invertPriority = false,
    this.showPrimary = true,
    this.showSecondary = true,
    this.animatePaneChanges = false,
    this.panePadding = EdgeInsets.zero,
    this.centerPrimary = true,
    this.centerSecondary = true,
    this.primaryAlignment,
    this.secondaryAlignment,
    this.primaryFlex = 4,
    this.secondaryFlex = 6,
    this.primaryFraction,
    this.onPrimaryFractionChanged,
    this.onPrimaryFractionChangeEnd,
    this.primaryCollapsed = false,
    this.onPrimaryCollapsedChanged,
    this.primaryCollapseTooltip,
    this.primaryExpandTooltip,
    this.onCompactSecondaryDismiss,
    this.secondaryPaneIdentity,
    this.retainCompactSecondaryOnClose = false,
    this.allowSplitView = true,
    EdgeInsets? primaryPadding,
    EdgeInsets? secondaryPadding,
  }) : primaryPadding = primaryPadding ?? panePadding,
       secondaryPadding = secondaryPadding ?? panePadding;

  final Widget primaryChild;
  final Widget secondaryChild;
  final bool invertPriority;
  final bool showPrimary;
  final bool showSecondary;
  final bool animatePaneChanges;
  final EdgeInsets panePadding;
  final EdgeInsets primaryPadding;
  final EdgeInsets secondaryPadding;
  final bool centerPrimary;
  final bool centerSecondary;
  final Alignment? primaryAlignment;
  final Alignment? secondaryAlignment;
  final int primaryFlex;
  final int secondaryFlex;
  final double? primaryFraction;
  final ValueChanged<double>? onPrimaryFractionChanged;
  final VoidCallback? onPrimaryFractionChangeEnd;
  final bool primaryCollapsed;
  final ValueChanged<bool>? onPrimaryCollapsedChanged;
  final String? primaryCollapseTooltip;
  final String? primaryExpandTooltip;
  final FutureOr<bool> Function()? onCompactSecondaryDismiss;
  final Object? secondaryPaneIdentity;
  final bool retainCompactSecondaryOnClose;
  final bool allowSplitView;

  @override
  Widget build(BuildContext context) {
    if (!showPrimary && !showSecondary) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool showPrimaryCollapseToggle =
            onPrimaryCollapsedChanged != null && showPrimary && showSecondary;
        final minimumSplitWidth =
            context.sizing.desktopPrimaryPaneMinWidth +
            context.sizing.desktopSecondaryPaneMinWidth;
        if (!allowSplitView ||
            MediaQuery.sizeOf(context).width < smallScreen ||
            constraints.maxWidth < minimumSplitWidth) {
          return _CompactPaneTransition(
            primaryChild: primaryChild,
            secondaryChild: secondaryChild,
            showPrimary: showPrimary,
            showSecondary: showSecondary,
            invertPriority: invertPriority,
            duration: context.reducePlatformMotion
                ? Duration.zero
                : baseAnimationDuration,
            onCompactSecondaryDismiss: onCompactSecondaryDismiss,
            secondaryPaneIdentity: secondaryPaneIdentity ?? secondaryChild.key,
            retainSecondaryOnClose: retainCompactSecondaryOnClose,
          );
        }
        final bool showSecondaryDivider = showPrimary && showSecondary;
        final bool collapsePrimary =
            showPrimaryCollapseToggle && primaryCollapsed;
        final BoxDecoration secondaryDividerDecoration = BoxDecoration(
          border: BorderDirectional(start: context.borderSide),
        );
        final primaryAlign =
            primaryAlignment ??
            (centerPrimary ? Alignment.center : Alignment.topLeft);
        final secondaryAlign =
            secondaryAlignment ??
            (centerSecondary ? Alignment.center : Alignment.topLeft);
        if (!animatePaneChanges &&
            !showPrimaryCollapseToggle &&
            primaryFraction == null &&
            onPrimaryFractionChanged == null) {
          return ConstrainedBox(
            constraints: constraints,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showPrimary)
                  Expanded(
                    flex: primaryFlex,
                    child: AxiAdaptivePane(
                      alignment: primaryAlign,
                      padding: primaryPadding,
                      child: primaryChild,
                    ),
                  ),
                if (showSecondary)
                  Expanded(
                    flex: secondaryFlex,
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: showSecondaryDivider
                          ? secondaryDividerDecoration
                          : const BoxDecoration(),
                      child: AxiAdaptivePane(
                        alignment: secondaryAlign,
                        padding: secondaryPadding,
                        child: secondaryChild,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }
        final availableWidth = constraints.maxWidth;
        final maxPrimaryWidth = math.min(
          context.sizing.desktopPrimaryPaneMaxWidth,
          availableWidth - context.sizing.desktopSecondaryPaneMinWidth,
        );
        final totalFlex = primaryFlex + secondaryFlex;
        final fraction =
            primaryFraction ?? (totalFlex > 0 ? primaryFlex / totalFlex : 0.0);
        final expandedWidth = (availableWidth * fraction)
            .clamp(context.sizing.desktopPrimaryPaneMinWidth, maxPrimaryWidth)
            .toDouble();
        final bool showPaneResizer =
            onPrimaryFractionChanged != null &&
            showPrimary &&
            showSecondary &&
            maxPrimaryWidth > context.sizing.desktopPrimaryPaneMinWidth &&
            !collapsePrimary;
        final paneAnimationDuration =
            animatePaneChanges && !context.reducePlatformMotion
            ? baseAnimationDuration
            : Duration.zero;
        return TweenAnimationBuilder<double>(
          duration: paneAnimationDuration,
          curve: _paneResizeCurve,
          tween: Tween<double>(end: collapsePrimary ? 0.0 : 1.0),
          builder: (context, expansion, _) {
            final primaryWidth = !showPrimary
                ? 0.0
                : !showSecondary
                ? availableWidth
                : expandedWidth * expansion;
            return ConstrainedBox(
              constraints: constraints,
              child: Stack(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: primaryWidth,
                        child: _AnimatedPaneViewport(
                          visible: showPrimary && !collapsePrimary,
                          width: primaryWidth,
                          minimumWidth:
                              context.sizing.desktopPrimaryPaneMinWidth,
                          child: AxiAdaptivePane(
                            alignment: primaryAlign,
                            padding: primaryPadding,
                            child: primaryChild,
                          ),
                        ),
                      ),
                      Expanded(
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration:
                              showSecondaryDivider &&
                                  !collapsePrimary &&
                                  !showPaneResizer
                              ? secondaryDividerDecoration
                              : const BoxDecoration(),
                          child: _AnimatedPaneViewport(
                            visible: showSecondary,
                            width: availableWidth - primaryWidth,
                            minimumWidth:
                                context.sizing.desktopSecondaryPaneMinWidth,
                            child: AxiAdaptivePane(
                              alignment: secondaryAlign,
                              padding: secondaryPadding,
                              child: secondaryChild,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (showPaneResizer)
                    PositionedDirectional(
                      start: primaryWidth,
                      top: 0,
                      bottom: 0,
                      width: context.sizing.desktopPaneResizeHandleWidth,
                      child: AxiAdaptivePaneResizer(
                        key: const ValueKey<String>(
                          'axi-adaptive-pane-resizer',
                        ),
                        dividerColor: context.borderSide.color,
                        dividerAlignment: AlignmentDirectional.centerStart,
                        currentWidth: primaryWidth,
                        availableWidth: availableWidth,
                        minimumWidth: context.sizing.desktopPrimaryPaneMinWidth,
                        maximumWidth: maxPrimaryWidth,
                        supportedDevices: const {PointerDeviceKind.mouse},
                        onWidthChanged: (width) =>
                            onPrimaryFractionChanged!(width / availableWidth),
                        onChangeEnd: onPrimaryFractionChangeEnd,
                      ),
                    ),
                  if (showPrimaryCollapseToggle)
                    PositionedDirectional(
                      start: primaryWidth,
                      top: 0,
                      bottom: 0,
                      width: context.sizing.buttonHeightSm,
                      child: _AxiAdaptivePrimaryCollapseHandle(
                        collapsed: collapsePrimary,
                        collapseTooltip: primaryCollapseTooltip,
                        expandTooltip: primaryExpandTooltip,
                        onChanged: onPrimaryCollapsedChanged!,
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class AxiAdaptivePaneResizer extends StatefulWidget {
  const AxiAdaptivePaneResizer({
    super.key,
    required this.currentWidth,
    required this.availableWidth,
    required this.minimumWidth,
    required this.maximumWidth,
    required this.onWidthChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.supportedDevices,
    required this.dividerAlignment,
    required this.dividerColor,
  });

  final double currentWidth;
  final double availableWidth;
  final double minimumWidth;
  final double maximumWidth;
  final ValueChanged<double> onWidthChanged;
  final Set<PointerDeviceKind>? supportedDevices;
  final AlignmentDirectional dividerAlignment;
  final Color dividerColor;
  final VoidCallback? onChangeStart;
  final VoidCallback? onChangeEnd;

  @override
  State<AxiAdaptivePaneResizer> createState() => _AxiAdaptivePaneResizerState();
}

class _AxiAdaptivePaneResizerState extends State<AxiAdaptivePaneResizer> {
  final _focusNode = FocusNode(debugLabel: 'Axi adaptive pane resizer');
  double? _dragWidth;
  var _hovered = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() {
      _hovered = value;
    });
  }

  void _resizeTo(double targetWidth) {
    final width = _clampWidth(targetWidth);
    if (width == widget.currentWidth) return;
    widget.onWidthChanged(width);
    widget.onChangeEnd?.call();
  }

  void _startDrag(DragStartDetails details) {
    _focusNode.requestFocus();
    _dragWidth = _clampWidth(widget.currentWidth);
    widget.onChangeStart?.call();
  }

  double _widthDelta(double dx) =>
      Directionality.of(context) == TextDirection.rtl ? -dx : dx;

  void _updateDrag(DragUpdateDetails details) {
    final width = _clampWidth(
      (_dragWidth ?? widget.currentWidth) + _widthDelta(details.delta.dx),
    );
    _dragWidth = width;
    widget.onWidthChanged(width);
  }

  void _endDrag() {
    if (_dragWidth == null) return;
    _dragWidth = null;
    widget.onChangeEnd?.call();
  }

  double _clampWidth(double width) =>
      width.clamp(widget.minimumWidth, widget.maximumWidth).toDouble();

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _resizeTo(
        widget.currentWidth -
            _widthDelta(context.sizing.desktopPaneKeyboardResizeStep),
      );
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _resizeTo(
        widget.currentWidth +
            _widthDelta(context.sizing.desktopPaneKeyboardResizeStep),
      );
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.home) {
      _resizeTo(widget.minimumWidth);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.end) {
      _resizeTo(widget.maximumWidth);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      label: l10n.homeSplitResizeLeftPane,
      value: l10n.homeSplitLeftPaneWidth(
        (widget.currentWidth / widget.availableWidth * 100).round(),
      ),
      decreasedValue: l10n.homeSplitLeftPaneWidth(
        (_clampWidth(
                  widget.currentWidth -
                      context.sizing.desktopPaneKeyboardResizeStep,
                ) /
                widget.availableWidth *
                100)
            .round(),
      ),
      increasedValue: l10n.homeSplitLeftPaneWidth(
        (_clampWidth(
                  widget.currentWidth +
                      context.sizing.desktopPaneKeyboardResizeStep,
                ) /
                widget.availableWidth *
                100)
            .round(),
      ),
      onDecrease: () => _resizeTo(
        widget.currentWidth - context.sizing.desktopPaneKeyboardResizeStep,
      ),
      onIncrease: () => _resizeTo(
        widget.currentWidth + context.sizing.desktopPaneKeyboardResizeStep,
      ),
      child: ShadFocusable(
        focusNode: _focusNode,
        canRequestFocus: true,
        onKeyEvent: _handleKeyEvent,
        builder: (context, focused, child) {
          return ShadGestureDetector(
            cursor: SystemMouseCursors.resizeLeftRight,
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            supportedDevices: widget.supportedDevices,
            hoverStrategies: ShadTheme.of(context).hoverStrategies,
            onHoverChange: _setHovered,
            onTap: _focusNode.requestFocus,
            onPanStart: _startDrag,
            onPanUpdate: _updateDrag,
            onPanEnd: (_) => _endDrag(),
            onPanCancel: _endDrag,
            child: AxiTapBounce(
              child: Material(
                color: Colors.transparent,
                shape: RoundedSuperellipseBorder(borderRadius: context.radius),
                child: Align(
                  alignment: widget.dividerAlignment,
                  child: SizedBox(
                    width: context.borderSide.width,
                    height: double.infinity,
                    child: ColoredBox(
                      color: _hovered || focused
                          ? context.colorScheme.primary
                          : widget.dividerColor,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AxiAdaptivePrimaryCollapseHandle extends StatefulWidget {
  const _AxiAdaptivePrimaryCollapseHandle({
    required this.collapsed,
    required this.onChanged,
    required this.collapseTooltip,
    required this.expandTooltip,
  });

  final bool collapsed;
  final ValueChanged<bool> onChanged;
  final String? collapseTooltip;
  final String? expandTooltip;

  @override
  State<_AxiAdaptivePrimaryCollapseHandle> createState() =>
      _AxiAdaptivePrimaryCollapseHandleState();
}

class _AxiAdaptivePrimaryCollapseHandleState
    extends State<_AxiAdaptivePrimaryCollapseHandle> {
  final _focusNode = FocusNode(debugLabel: 'Pane collapse button');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _toggle() => widget.onChanged(!widget.collapsed);

  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tooltip = widget.collapsed
        ? widget.expandTooltip ?? context.l10n.homeSplitExpandLeftPane
        : widget.collapseTooltip ?? context.l10n.homeSplitCollapseLeftPane;
    final mouse = RendererBinding.instance.mouseTracker;
    return MouseRegion(
      opaque: false,
      hitTestBehavior: HitTestBehavior.translucent,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Center(
        child: ListenableBuilder(
          listenable: Listenable.merge([mouse, _focusNode]),
          builder: (context, child) {
            final visible =
                widget.collapsed ||
                EnvScope.maybeOf(context)?.isDesktopPlatform != true ||
                !mouse.mouseIsConnected ||
                _hovered ||
                _focusNode.hasFocus;
            return Semantics(
              container: !visible,
              label: visible ? null : tooltip,
              button: visible ? null : true,
              focusable: visible ? null : true,
              onFocus: visible ? null : _focusNode.requestFocus,
              onTap: visible ? null : _toggle,
              child: Visibility(
                visible: visible,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                maintainFocusability: true,
                child: child!,
              ),
            );
          },
          child: AxiIconButton.secondary(
            focusNode: _focusNode,
            iconData:
                widget.collapsed ==
                    (Directionality.of(context) == TextDirection.ltr)
                ? LucideIcons.chevronRight
                : LucideIcons.chevronLeft,
            tooltip: tooltip,
            semanticLabel: tooltip,
            iconSize: context.sizing.menuItemIconSize,
            buttonSize: context.sizing.buttonHeightSm,
            tapTargetSize: context.sizing.buttonHeightSm,
            onPressed: _toggle,
          ),
        ),
      ),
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

  final Widget primaryChild;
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
    } else if (widget.retainSecondaryOnClose &&
        oldTargetValue == 1 &&
        _controller.value > 0) {
      _outgoingSecondary = oldWidget.secondaryChild;
    }
    if (_dismissInProgress) return;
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
    final primaryActive = _targetValue == 0 && !_dismissInProgress;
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
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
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
    final delta = details.primaryDelta ?? details.delta.dx;
    _controller.value = (_controller.value - (delta / width)).clamp(0.0, 1.0);
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    if (!_dragging || _dismissInProgress) {
      return;
    }
    final velocity =
        details.primaryVelocity ?? details.velocity.pixelsPerSecond.dx;
    final draggedProgress = 1 - _controller.value;
    if (draggedProgress >= _dismissProgressThreshold ||
        velocity >= _dismissVelocityThreshold) {
      unawaited(_completeDismiss());
      return;
    }
    setState(() {
      _dragging = false;
    });
    unawaited(_animateTo(1, useMinimumBaseDuration: true));
  }

  void _handleHorizontalDragCancel() {
    if (!_dragging || _dismissInProgress) {
      return;
    }
    setState(() {
      _dragging = false;
    });
    unawaited(_animateTo(1, useMinimumBaseDuration: true));
  }

  Future<void> _completeDismiss() async {
    final secondaryIdentity = widget.secondaryPaneIdentity;
    setState(() {
      _dismissInProgress = true;
      _dragging = false;
    });
    var dismissed = false;
    try {
      final reachedHome = await _animateTo(0, useMinimumBaseDuration: true);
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
          await _animateTo(_targetValue, useMinimumBaseDuration: true);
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

  Future<bool> _animateTo(
    double value, {
    bool useMinimumBaseDuration = false,
  }) async {
    final duration = context.reducePlatformMotion
        ? Duration.zero
        : useMinimumBaseDuration
        ? axiAtLeastBaseAnimationDuration(widget.duration)
        : widget.duration;
    if (duration == Duration.zero) {
      _controller.value = value;
      return true;
    }
    try {
      await _controller
          .animateTo(
            value,
            duration: duration,
            curve: AxiAdaptiveLayout._compactSlideCurve,
          )
          .orCancel;
      return true;
    } on TickerCanceled {
      return false;
    }
  }
}

class AxiPaneActivity extends StatelessWidget {
  const AxiPaneActivity({super.key, required this.onUse, required this.child});

  final VoidCallback? onUse;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    includeSemantics: false,
    canRequestFocus: false,
    onFocusChange: (focused) {
      if (focused &&
          FocusManager.instance.primaryFocus?.skipTraversal == false) {
        onUse?.call();
      }
    },
    child: Listener(
      onPointerDown: (_) => onUse?.call(),
      onPointerSignal: (_) => onUse?.call(),
      child: child,
    ),
  );
}

class AxiPaneSlot extends StatelessWidget {
  const AxiPaneSlot({
    super.key,
    required this.visible,
    required this.active,
    required this.child,
  });

  final bool visible;
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final interactive = active && visible;
    return Offstage(
      offstage: !visible,
      child: IgnorePointer(
        ignoring: !interactive,
        child: ExcludeFocus(
          excluding: !interactive,
          child: ExcludeSemantics(
            excluding: !interactive,
            child: TickerMode(
              enabled: interactive,
              child: AxiRouteVisibility(
                current: interactive && AxiRouteVisibility.isCurrentOf(context),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedPaneViewport extends StatelessWidget {
  const _AnimatedPaneViewport({
    required this.visible,
    required this.width,
    required this.minimumWidth,
    required this.child,
  });

  final bool visible;
  final double width;
  final double minimumWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final contentWidth = math.max(width, minimumWidth);
    return ClipRect(
      child: Offstage(
        offstage: !visible && width == 0,
        child: TickerMode(
          enabled: visible,
          child: ExcludeFocus(
            excluding: !visible,
            child: IgnorePointer(
              ignoring: !visible,
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: contentWidth,
                maxWidth: contentWidth,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AxiAdaptivePane extends StatelessWidget {
  const AxiAdaptivePane({
    super.key,
    required this.alignment,
    required this.padding,
    required this.child,
  });

  final Alignment alignment;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Align(alignment: alignment, child: child),
    );
  }
}
