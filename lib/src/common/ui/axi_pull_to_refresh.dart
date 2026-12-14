// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:custom_refresh_indicator/custom_refresh_indicator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

class AxiPullToRefresh extends StatefulWidget {
  const AxiPullToRefresh({
    super.key,
    this.enabled = true,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final bool enabled;

  @override
  State<AxiPullToRefresh> createState() => _AxiPullToRefreshState();
}

class _AxiPullToRefreshState extends State<AxiPullToRefresh> {
  late final _controller = IndicatorController(refreshEnabled: widget.enabled);

  @override
  void didUpdateWidget(AxiPullToRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled == widget.enabled) return;
    if (widget.enabled) {
      _controller.enableRefresh();
    } else {
      _controller.disableRefresh();
      if (_controller.isDragging || _controller.isArmed) _controller.stopDrag();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final refreshSpinnerExtent = sizing.buttonHeightLg + spacing.s;
    final refreshSpinnerDiameter =
        sizing.progressIndicatorSize - sizing.progressIndicatorStrokeWidth;
    final refreshOffsetToArmed = spacing.xxl;
    final refreshRevealThreshold = context.motion.tapHoverAlpha;
    final refreshIndicatorPadding = spacing.m;
    return CustomRefreshIndicator(
      controller: _controller,
      onRefresh: () async {
        if (widget.enabled) await widget.onRefresh();
      },
      offsetToArmed: refreshOffsetToArmed,
      triggerMode: IndicatorTriggerMode.anywhere,
      notificationPredicate: (notification) =>
          notification.metrics.axis == Axis.vertical,
      leadingScrollIndicatorVisible: true,
      builder: (context, child, controller) {
        final clamped = controller.value.clamp(0.0, 1.0).toDouble();
        final isLeadingPull = controller.hasEdge && controller.edge!.isLeading;
        final isActive =
            controller.isLoading || (isLeadingPull && !controller.state.isIdle);
        final isRevealed = isActive && (controller.isLoading || clamped > 0.0);
        final revealFactor = isRevealed
            ? (controller.isLoading ? 1.0 : clamped)
            : 0.0;

        final revealedExtent = refreshSpinnerExtent * revealFactor;
        final isArmed = controller.state.isArmed;
        final showIndicator =
            isLeadingPull &&
            (controller.isLoading || clamped > refreshRevealThreshold);
        final indicatorContent = !showIndicator
            ? const SizedBox.shrink()
            : controller.isLoading
            ? AxiProgressIndicator(
                color: context.colorScheme.primary,
                diameter: refreshSpinnerDiameter,
              )
            : AnimatedRotation(
                turns: isArmed ? 0.5 : 0.0,
                duration: baseAnimationDuration,
                curve: Curves.easeOutCubic,
                child: Icon(
                  LucideIcons.arrowDown,
                  size: sizing.iconButtonIconSize,
                  color: context.colorScheme.primary,
                ),
              );

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: revealFactor,
                    child: SizedBox(
                      height: refreshSpinnerExtent,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.colorScheme.card,
                          border: Border(bottom: context.borderSide),
                        ),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: refreshIndicatorPadding,
                            ),
                            child: SizedBox.square(
                              dimension: sizing.iconButtonIconSize,
                              child: Center(child: indicatorContent),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(top: revealedExtent, child: child),
          ],
        );
      },
      child: widget.child,
    );
  }
}
