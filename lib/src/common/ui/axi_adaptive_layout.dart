// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_page_route.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'axi_ios_edge_swipe_dismiss.dart';

class AxiAdaptiveLayout extends StatelessWidget {
  static const _defaultPrimaryFraction = 0.4;

  const AxiAdaptiveLayout({
    super.key,
    required this.primaryChild,
    required this.secondaryChild,
    this.invertPriority = false,
    this.showPrimary = true,
    this.showSecondary = true,
    this.centerPrimary = true,
    this.centerSecondary = true,
    this.secondaryAlignment,
    this.primaryFraction,
    this.primaryMinWidth,
    this.onPrimaryFractionChanged,
    this.onPrimaryFractionChangeEnd,
    this.onCompactSecondaryDismiss,
    this.secondaryPaneIdentity,
    this.retainCompactSecondaryOnClose = true,
    this.allowSplitView = true,
    EdgeInsets? primaryPadding,
    EdgeInsets? secondaryPadding,
  }) : primaryPadding = primaryPadding ?? EdgeInsets.zero,
       secondaryPadding = secondaryPadding ?? EdgeInsets.zero;

  final Widget primaryChild;
  final Widget secondaryChild;
  final bool invertPriority;
  final bool showPrimary;
  final bool showSecondary;
  final EdgeInsets primaryPadding;
  final EdgeInsets secondaryPadding;
  final bool centerPrimary;
  final bool centerSecondary;
  final Alignment? secondaryAlignment;
  final double? primaryFraction;
  final double? primaryMinWidth;
  final ValueChanged<double>? onPrimaryFractionChanged;
  final VoidCallback? onPrimaryFractionChangeEnd;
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
        final minPrimaryWidth = math.max(
          context.sizing.desktopPrimaryPaneMinWidth,
          primaryMinWidth ?? 0,
        );
        final minimumSplitWidth =
            minPrimaryWidth + context.sizing.desktopSecondaryPaneMinWidth;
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
        final availableWidth = constraints.maxWidth;
        final maxPrimaryWidth = math.min(
          math.max(context.sizing.desktopPrimaryPaneMaxWidth, minPrimaryWidth),
          availableWidth - context.sizing.desktopSecondaryPaneMinWidth,
        );
        final fraction = primaryFraction ?? _defaultPrimaryFraction;
        final primaryWidth = (availableWidth * fraction)
            .clamp(minPrimaryWidth, maxPrimaryWidth)
            .toDouble();
        final split = showPrimary && showSecondary;
        final resizable =
            split &&
            onPrimaryFractionChanged != null &&
            maxPrimaryWidth > minPrimaryWidth;
        return Stack(
          fit: StackFit.expand,
          children: [
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: showSecondary ? primaryWidth : availableWidth,
              child: AxiPaneSlot(
                visible: showPrimary,
                active: showPrimary,
                child: ClipRect(
                  child: AxiAdaptivePane(
                    alignment: centerPrimary
                        ? Alignment.center
                        : Alignment.topLeft,
                    padding: primaryPadding,
                    child: primaryChild,
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              end: 0,
              top: 0,
              bottom: 0,
              width: showPrimary
                  ? availableWidth - primaryWidth
                  : availableWidth,
              child: AxiPaneSlot(
                visible: showSecondary,
                active: showSecondary,
                child: ClipRect(
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: split && !resizable
                          ? BorderDirectional(start: context.borderSide)
                          : null,
                    ),
                    child: AxiAdaptivePane(
                      alignment:
                          secondaryAlignment ??
                          (centerSecondary
                              ? Alignment.center
                              : Alignment.topLeft),
                      padding: secondaryPadding,
                      child: secondaryChild,
                    ),
                  ),
                ),
              ),
            ),
            if (resizable)
              PositionedDirectional(
                start: primaryWidth,
                top: 0,
                bottom: 0,
                width: context.sizing.desktopPaneResizeHandleWidth,
                child: AxiAdaptivePaneResizer(
                  key: const ValueKey<String>('axi-adaptive-pane-resizer'),
                  dividerColor: context.borderSide.color,
                  dividerAlignment: AlignmentDirectional.centerStart,
                  currentWidth: primaryWidth,
                  availableWidth: availableWidth,
                  minimumWidth: minPrimaryWidth,
                  maximumWidth: maxPrimaryWidth,
                  onWidthChanged: (width) =>
                      onPrimaryFractionChanged!(width / availableWidth),
                  onChangeEnd: onPrimaryFractionChangeEnd,
                ),
              ),
          ],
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
    required this.dividerAlignment,
    required this.dividerColor,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final double currentWidth;
  final double availableWidth;
  final double minimumWidth;
  final double maximumWidth;
  final ValueChanged<double> onWidthChanged;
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
  var _showFocusGrip = true;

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

  void _focusFromPointer() {
    setState(() => _showFocusGrip = false);
    _focusNode.requestFocus();
  }

  void _startDrag(DragStartDetails details) {
    _focusFromPointer();
    setState(() => _dragWidth = widget.currentWidth);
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
    setState(() => _dragWidth = null);
    widget.onChangeEnd?.call();
  }

  double _clampWidth(double width) =>
      width.clamp(widget.minimumWidth, widget.maximumWidth).toDouble();

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_showFocusGrip) setState(() => _showFocusGrip = true);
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
        onFocusChange: (focused) {
          if (!focused) _showFocusGrip = true;
        },
        onKeyEvent: _handleKeyEvent,
        builder: (context, focused, _) {
          return ShadGestureDetector(
            cursor: SystemMouseCursors.resizeLeftRight,
            behavior: HitTestBehavior.opaque,
            hoverStrategies: ShadTheme.of(context).hoverStrategies,
            onHoverChange: _setHovered,
            onTap: _focusFromPointer,
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: {
                HorizontalDragGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      HorizontalDragGestureRecognizer
                    >(
                      HorizontalDragGestureRecognizer.new,
                      (drag) => drag
                        ..gestureSettings = MediaQuery.gestureSettingsOf(
                          context,
                        )
                        ..onlyAcceptDragOnThreshold = true
                        ..dragStartBehavior = DragStartBehavior.down
                        ..onStart = _startDrag
                        ..onUpdate = _updateDrag
                        ..onCancel = _endDrag
                        ..onEnd = (_) => _endDrag(),
                    ),
              },
              child: Stack(
                alignment: widget.dividerAlignment,
                children: [
                  SizedBox(
                    width: context.borderSide.width,
                    height: double.infinity,
                    child: ColoredBox(color: widget.dividerColor),
                  ),
                  if (_hovered ||
                      _dragWidth != null ||
                      (focused && _showFocusGrip && context.showKeyboardFocus))
                    AxiTapBounce(
                      child: SizedBox(
                        key: const ValueKey('axi-pane-resize-grip'),
                        width: context.sizing.sheetDragHandleHeight,
                        height: context.sizing.sheetDragHandleWidth,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: context.colorScheme.primary,
                            shape: RoundedSuperellipseBorder(
                              borderRadius: context.radius,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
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
              child: TooltipVisibility(
                visible: interactive && TooltipVisibility.of(context),
                child: AxiRouteVisibility(
                  current:
                      interactive && AxiRouteVisibility.isCurrentOf(context),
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
