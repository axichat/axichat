// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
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
  final bool allowSplitView;

  @override
  Widget build(BuildContext context) {
    if (!showPrimary && !showSecondary) {
      return const SizedBox.shrink();
    }
    final splitActive =
        allowSplitView && MediaQuery.sizeOf(context).width >= smallScreen;
    if (!splitActive) {
      return _CompactPaneTransition(
        primaryChild: primaryChild,
        secondaryChild: secondaryChild,
        showPrimary: showPrimary,
        showSecondary: showSecondary,
        invertPriority: invertPriority,
        duration: context.reduceOrnamentalMotion
            ? Duration.zero
            : baseAnimationDuration,
        onCompactSecondaryDismiss: onCompactSecondaryDismiss,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool showSecondaryDivider = showPrimary && showSecondary;
        final bool showPrimaryCollapseToggle =
            onPrimaryCollapsedChanged != null && showPrimary && showSecondary;
        final bool collapsePrimary =
            showPrimaryCollapseToggle && primaryCollapsed;
        final BoxDecoration secondaryDividerDecoration = BoxDecoration(
          border: Border(left: context.borderSide),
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
        final int resolvedPrimaryFlex = showPrimary && !collapsePrimary
            ? primaryFlex
            : 0;
        final int resolvedSecondaryFlex = showSecondary ? secondaryFlex : 0;
        final int totalFlex = resolvedPrimaryFlex + resolvedSecondaryFlex;
        final double availableWidth = constraints.maxWidth;
        double widthForFlex(int flexValue) {
          if (totalFlex == 0) return 0.0;
          return availableWidth * (flexValue / totalFlex);
        }

        final preferredPrimaryWidth = showPrimary && !collapsePrimary
            ? primaryFraction == null
                  ? widthForFlex(resolvedPrimaryFlex)
                  : availableWidth * primaryFraction!.clamp(0.0, 1.0).toDouble()
            : 0.0;
        final minimumSplitWidth =
            context.sizing.desktopPrimaryPaneMinWidth +
            context.sizing.desktopSecondaryPaneMinWidth;
        final double primaryWidth = !showPrimary
            ? 0.0
            : !showSecondary
            ? availableWidth
            : collapsePrimary
            ? 0.0
            : availableWidth >= minimumSplitWidth
            ? preferredPrimaryWidth
                  .clamp(
                    context.sizing.desktopPrimaryPaneMinWidth,
                    math.min(
                      context.sizing.desktopPrimaryPaneMaxWidth,
                      availableWidth -
                          context.sizing.desktopSecondaryPaneMinWidth,
                    ),
                  )
                  .toDouble()
            : preferredPrimaryWidth;
        final double secondaryWidth = showSecondary
            ? (availableWidth - primaryWidth).clamp(0.0, availableWidth)
            : 0.0;
        final bool showPaneResizer =
            onPrimaryFractionChanged != null &&
            showPrimary &&
            showSecondary &&
            availableWidth >= minimumSplitWidth &&
            !collapsePrimary;
        final paneAnimationDuration = animatePaneChanges
            ? baseAnimationDuration
            : Duration.zero;
        final double collapseHandleStart = collapsePrimary
            ? primaryWidth
            : (primaryWidth -
                      context.sizing.iconButtonTapTarget -
                      (showPaneResizer
                          ? context.sizing.desktopPaneResizeHandleWidth / 2
                          : 0))
                  .clamp(0.0, availableWidth);
        return ConstrainedBox(
          constraints: constraints,
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedContainer(
                    duration: paneAnimationDuration,
                    curve: _paneResizeCurve,
                    width: primaryWidth,
                    child: ClipRect(
                      child: AxiAdaptivePane(
                        alignment: primaryAlign,
                        padding: primaryPadding,
                        child: primaryChild,
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: paneAnimationDuration,
                    curve: _paneResizeCurve,
                    width: secondaryWidth,
                    child: DecoratedBox(
                      decoration: showSecondaryDivider
                          ? secondaryDividerDecoration
                          : const BoxDecoration(),
                      child: ClipRect(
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
                Positioned(
                  left:
                      primaryWidth -
                      context.sizing.desktopPaneResizeHandleWidth / 2,
                  top: 0,
                  bottom: 0,
                  width: context.sizing.desktopPaneResizeHandleWidth,
                  child: _AxiAdaptivePaneResizer(
                    key: const ValueKey<String>('axi-adaptive-pane-resizer'),
                    currentWidth: primaryWidth,
                    availableWidth: availableWidth,
                    minimumWidth: context.sizing.desktopPrimaryPaneMinWidth,
                    maximumWidth: math.min(
                      context.sizing.desktopPrimaryPaneMaxWidth,
                      availableWidth -
                          context.sizing.desktopSecondaryPaneMinWidth,
                    ),
                    keyboardResizeStep:
                        context.sizing.desktopPaneKeyboardResizeStep,
                    onFractionChanged: onPrimaryFractionChanged!,
                    onChangeEnd: onPrimaryFractionChangeEnd,
                  ),
                ),
              if (showPrimaryCollapseToggle)
                AnimatedPositioned(
                  duration: paneAnimationDuration,
                  curve: _paneResizeCurve,
                  left: collapseHandleStart,
                  top: 0,
                  bottom: 0,
                  width: context.sizing.iconButtonTapTarget,
                  child: Center(
                    child: _AxiAdaptivePrimaryCollapseHandle(
                      collapsed: collapsePrimary,
                      collapseTooltip: primaryCollapseTooltip,
                      expandTooltip: primaryExpandTooltip,
                      onChanged: onPrimaryCollapsedChanged!,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AxiAdaptivePaneResizer extends StatefulWidget {
  const _AxiAdaptivePaneResizer({
    super.key,
    required this.currentWidth,
    required this.availableWidth,
    required this.minimumWidth,
    required this.maximumWidth,
    required this.keyboardResizeStep,
    required this.onFractionChanged,
    required this.onChangeEnd,
  });

  final double currentWidth;
  final double availableWidth;
  final double minimumWidth;
  final double maximumWidth;
  final double keyboardResizeStep;
  final ValueChanged<double> onFractionChanged;
  final VoidCallback? onChangeEnd;

  @override
  State<_AxiAdaptivePaneResizer> createState() =>
      _AxiAdaptivePaneResizerState();
}

class _AxiAdaptivePaneResizerState extends State<_AxiAdaptivePaneResizer> {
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
    widget.onFractionChanged(width / widget.availableWidth);
    widget.onChangeEnd?.call();
  }

  void _startDrag(DragStartDetails details) {
    _focusNode.requestFocus();
    _dragWidth = _clampWidth(widget.currentWidth);
  }

  void _updateDrag(DragUpdateDetails details) {
    final width = _clampWidth(
      (_dragWidth ?? widget.currentWidth) + details.delta.dx,
    );
    _dragWidth = width;
    widget.onFractionChanged(width / widget.availableWidth);
  }

  void _endDrag() {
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
      _resizeTo(widget.currentWidth - widget.keyboardResizeStep);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _resizeTo(widget.currentWidth + widget.keyboardResizeStep);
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
        (_clampWidth(widget.currentWidth - widget.keyboardResizeStep) /
                widget.availableWidth *
                100)
            .round(),
      ),
      increasedValue: l10n.homeSplitLeftPaneWidth(
        (_clampWidth(widget.currentWidth + widget.keyboardResizeStep) /
                widget.availableWidth *
                100)
            .round(),
      ),
      onDecrease: () =>
          _resizeTo(widget.currentWidth - widget.keyboardResizeStep),
      onIncrease: () =>
          _resizeTo(widget.currentWidth + widget.keyboardResizeStep),
      child: ShadFocusable(
        focusNode: _focusNode,
        canRequestFocus: true,
        onKeyEvent: _handleKeyEvent,
        builder: (context, focused, child) {
          return ShadGestureDetector(
            cursor: SystemMouseCursors.resizeLeftRight,
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            supportedDevices: const <PointerDeviceKind>{
              PointerDeviceKind.mouse,
            },
            hoverStrategies: ShadTheme.of(context).hoverStrategies,
            onHoverChange: _setHovered,
            onPanStart: _startDrag,
            onPanUpdate: _updateDrag,
            onPanEnd: (_) => _endDrag(),
            onPanCancel: _endDrag,
            child: AxiTapBounce(
              child: Material(
                color: Colors.transparent,
                shape: RoundedSuperellipseBorder(borderRadius: context.radius),
                child: Align(
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: context.borderSide.width,
                    child: ColoredBox(
                      color: _hovered || focused
                          ? context.colorScheme.primary
                          : Colors.transparent,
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

class _AxiAdaptivePrimaryCollapseHandle extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tooltip = collapsed
        ? expandTooltip ?? context.l10n.homeSplitExpandLeftPane
        : collapseTooltip ?? context.l10n.homeSplitCollapseLeftPane;
    return AxiIconButton.outline(
      iconData: collapsed ? Icons.chevron_right : Icons.chevron_left,
      tooltip: tooltip,
      semanticLabel: tooltip,
      iconSize: context.sizing.iconButtonIconSize,
      buttonSize: context.sizing.iconButtonSize,
      tapTargetSize: context.sizing.iconButtonTapTarget,
      preserveDesktopSurface: true,
      onPressed: () => onChanged(!collapsed),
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
  });

  final Widget primaryChild;
  final Widget secondaryChild;
  final bool showPrimary;
  final bool showSecondary;
  final bool invertPriority;
  final Duration duration;
  final FutureOr<bool> Function()? onCompactSecondaryDismiss;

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

  double get _targetValue => _targetValueFor(
    showPrimary: widget.showPrimary,
    showSecondary: widget.showSecondary,
    invertPriority: widget.invertPriority,
  );

  bool get _gestureEnabled =>
      widget.onCompactSecondaryDismiss != null &&
      widget.showPrimary &&
      widget.showSecondary &&
      widget.invertPriority &&
      axiShouldEnableIosEdgeSwipe(defaultTargetPlatform);

  @override
  void didUpdateWidget(covariant _CompactPaneTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dismissInProgress) {
      return;
    }
    final oldTargetValue = _targetValueFor(
      showPrimary: oldWidget.showPrimary,
      showSecondary: oldWidget.showSecondary,
      invertPriority: oldWidget.invertPriority,
    );
    if (oldTargetValue != _targetValue) {
      unawaited(_animateTo(_targetValue));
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final moving =
            _dragging ||
            _dismissInProgress ||
            _controller.isAnimating ||
            (_controller.value > 0 && _controller.value < 1);
        final foreground = DecoratedBox(
          decoration: BoxDecoration(
            border:
                _controller.value > 0 &&
                    _controller.value < 1 &&
                    !context.reduceOrnamentalMotion
                ? Border(left: context.borderSide)
                : null,
          ),
          child: Center(child: widget.secondaryChild),
        );
        final Widget content;
        if (!moving || context.reduceOrnamentalMotion) {
          content = Center(child: _activeChild);
        } else if (defaultTargetPlatform == TargetPlatform.android) {
          content = ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeFocus(
                  child: ExcludeSemantics(
                    child: IgnorePointer(child: widget.primaryChild),
                  ),
                ),
                AxiPageTransition.horizontal(
                  platform: defaultTargetPlatform,
                  animation: _controller,
                  secondaryAnimation: const AlwaysStoppedAnimation<double>(0),
                  child: foreground,
                ),
              ],
            ),
          );
        } else {
          content = AxiSwipeBackTransition(
            value: _controller.value,
            background: widget.primaryChild,
            foreground: foreground,
            cupertinoStyle: axiShouldEnableIosEdgeSwipe(defaultTargetPlatform),
            centerChildren: true,
          );
        }
        if (!_gestureEnabled) {
          return content;
        }
        return Stack(
          children: [
            Positioned.fill(child: content),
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

  Widget get _activeChild {
    if (widget.showPrimary && widget.showSecondary) {
      return widget.invertPriority
          ? widget.secondaryChild
          : widget.primaryChild;
    }
    return widget.showPrimary ? widget.primaryChild : widget.secondaryChild;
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
      _dismissInProgress = false;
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
    setState(() {
      _dismissInProgress = true;
      _dragging = false;
    });
    await _animateTo(0, useMinimumBaseDuration: true);
    if (!mounted) {
      return;
    }
    final dismissed = await widget.onCompactSecondaryDismiss?.call() ?? false;
    if (!mounted) {
      return;
    }
    if (!dismissed) {
      setState(() {
        _dismissInProgress = false;
      });
      await _animateTo(1, useMinimumBaseDuration: true);
      return;
    }
    setState(() {
      _dismissInProgress = false;
    });
  }

  Future<void> _animateTo(
    double value, {
    bool useMinimumBaseDuration = false,
  }) async {
    if (_controller.value == value) {
      return;
    }
    final duration = context.reduceOrnamentalMotion
        ? Duration.zero
        : useMinimumBaseDuration
        ? axiAtLeastBaseAnimationDuration(widget.duration)
        : widget.duration;
    if (duration == Duration.zero) {
      _controller.value = value;
      return;
    }
    await _controller.animateTo(
      value,
      duration: duration,
      curve: AxiAdaptiveLayout._compactSlideCurve,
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
