// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

class AxiTabBar extends StatelessWidget {
  const AxiTabBar({
    super.key,
    required this.tabs,
    this.badges = const <int>[],
    this.badgeOffset,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.backgroundColor,
    this.minTabWidth = 90,
    this.isScrollableOverride,
    this.tabAlignmentOverride,
    this.indicatorColor,
    this.labelColor,
    this.unselectedLabelColor,
    this.indicatorWeight,
    this.indicatorSize = TabBarIndicatorSize.label,
    this.indicatorPadding = EdgeInsets.zero,
  });

  final List<Widget> tabs;
  final List<int> badges;
  final Offset? badgeOffset;
  final TabController? controller;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final double minTabWidth;
  final bool? isScrollableOverride;
  final TabAlignment? tabAlignmentOverride;
  final Color? indicatorColor;
  final Color? labelColor;
  final Color? unselectedLabelColor;
  final double? indicatorWeight;
  final TabBarIndicatorSize indicatorSize;
  final EdgeInsetsGeometry indicatorPadding;

  @override
  Widget build(BuildContext context) {
    assert(tabs.isNotEmpty, 'Tabs cannot be empty');
    final scheme = context.colorScheme;
    final WidgetStateProperty<Color?> overlayColor =
        WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return scheme.primary.withValues(alpha: 0.14);
          }
          if (states.contains(WidgetState.focused) ||
              states.contains(WidgetState.hovered)) {
            return scheme.primary.withValues(alpha: 0.08);
          }
          return Colors.transparent;
        });

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final bool useScrollable =
            isScrollableOverride ??
            (width.isFinite && width < tabs.length * minTabWidth);
        final TabAlignment alignment =
            tabAlignmentOverride ??
            (useScrollable ? TabAlignment.center : TabAlignment.fill);

        final resolvedBadges = List<int>.filled(tabs.length, 0);
        for (var i = 0; i < badges.length && i < resolvedBadges.length; i++) {
          resolvedBadges[i] = badges[i];
        }

        List<Widget> buildBadgeTabs() {
          return List<Widget>.generate(tabs.length, (index) {
            final count = resolvedBadges[index];
            if (count <= 0) return tabs[index];
            final offset = badgeOffset ?? Offset(0, -context.spacing.m);
            return AxiBadge(count: count, offset: offset, child: tabs[index]);
          });
        }

        return Material(
          color: backgroundColor ?? scheme.background,
          child: Padding(
            padding: padding,
            child: TabBar(
              controller: controller,
              tabs: buildBadgeTabs(),
              isScrollable: useScrollable,
              tabAlignment: alignment,
              dividerHeight: 0,
              indicator:
                  indicatorColor == Colors.transparent &&
                      (indicatorWeight ?? 0) == 0
                  ? const BoxDecoration()
                  : null,
              indicatorColor: indicatorColor,
              indicatorWeight: indicatorWeight ?? 2,
              indicatorSize: indicatorSize,
              indicatorPadding: indicatorPadding,
              labelColor: labelColor ?? scheme.foreground,
              unselectedLabelColor:
                  unselectedLabelColor ?? scheme.mutedForeground,
              overlayColor:
                  TabBarTheme.of(context).overlayColor ?? overlayColor,
            ),
          ),
        );
      },
    );
  }
}

class AxiContentTabBar extends StatelessWidget {
  const AxiContentTabBar({
    super.key,
    required this.labels,
    this.controller,
    this.surfaceKey,
    this.badgeKeys = const <Key>[],
    required this.badgeCounts,
    required this.selectedIndex,
    this.contentSized = false,
  });

  final bool contentSized;
  final List<String> labels;
  final TabController? controller;
  final Key? surfaceKey;
  final List<Key> badgeKeys;
  final List<int> badgeCounts;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    final sizing = context.sizing;
    final colors = context.colorScheme;
    final motion = context.motion;
    final int safeSelectedIndex = selectedIndex
        .clamp(0, labels.length - 1)
        .toInt();
    return DecoratedBox(
      key: surfaceKey,
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textPainter = TextPainter(
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          );
          var tabWidth = constraints.maxWidth / labels.length;
          var tabHeight = context.designMode.isRefined
              ? sizing.contentTabHeight
              : sizing.iconButtonSize;
          for (var index = 0; index < labels.length; index++) {
            textPainter
              ..text = TextSpan(
                text: labels[index],
                style: context.designMode.isRefined
                    ? context.textTheme.buttonLabel
                    : context.textTheme.small.strong,
              )
              ..layout();
            final count = index < badgeCounts.length ? badgeCounts[index] : 0;
            final badgeSize = count > 0
                ? AxiCountBadgeMetrics.resolve(
                    context,
                    count: count,
                    minimumDiameter: sizing.iconButtonIconSize,
                  ).size
                : Size.zero;
            final badgeFootprint = count > 0
                ? badgeSize.width + spacing.xxs
                : 0;
            if (!contentSized) {
              tabWidth = math.max(
                tabWidth,
                textPainter.width +
                    (context.designMode.isRefined ? spacing.m : spacing.xs) *
                        2 +
                    badgeFootprint * 2,
              );
            }
            tabHeight = math.max(
              tabHeight,
              math.max(textPainter.height, badgeSize.height) + spacing.m,
            );
          }
          textPainter.dispose();
          final scrollable =
              contentSized || tabWidth * labels.length > constraints.maxWidth;
          return TabBarTheme(
            data: TabBarThemeData(
              indicator: context.designMode.isRefined
                  ? const BoxDecoration()
                  : BoxDecoration(
                      color: colors.primary.withValues(
                        alpha: motion.tapSplashAlpha,
                      ),
                      borderRadius: BorderRadius.circular(
                        context.radii.container,
                      ),
                    ),
              labelPadding: EdgeInsets.zero,
              textScaler: MediaQuery.textScalerOf(context),
              splashBorderRadius: context.radius,
              splashFactory: NoSplash.splashFactory,
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.hovered)) {
                  return colors.primary.withValues(
                    alpha: motion.tapSplashAlpha,
                  );
                }
                return Colors.transparent;
              }),
            ),
            child: AxiTabBar(
              controller: controller,
              backgroundColor: colors.card,
              isScrollableOverride: scrollable,
              tabAlignmentOverride: contentSized
                  ? TabAlignment.center
                  : scrollable
                  ? TabAlignment.start
                  : TabAlignment.fill,
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorWeight: context.borderSide.width,
              indicatorPadding: context.designMode.isRefined
                  ? EdgeInsets.symmetric(horizontal: spacing.m)
                  : EdgeInsets.fromLTRB(
                      spacing.xs,
                      spacing.xs,
                      spacing.xs,
                      spacing.xs + context.borderSide.width,
                    ),
              labelColor: colors.foreground,
              unselectedLabelColor: colors.foreground,
              tabs: List<Widget>.generate(labels.length, (index) {
                return Tab(
                  height: tabHeight,
                  child: AxiTapBounce(
                    child: _ContentTabItem(
                      badgeKey: index < badgeKeys.length
                          ? badgeKeys[index]
                          : null,
                      label: labels[index],
                      badgeCount: index < badgeCounts.length
                          ? badgeCounts[index]
                          : 0,
                      selected: index == safeSelectedIndex,
                      width: contentSized ? null : tabWidth,
                    ),
                  ),
                );
              }),
            ),
          );
        },
      ),
    );
  }
}

class _ContentTabItem extends StatelessWidget {
  const _ContentTabItem({
    this.badgeKey,
    required this.label,
    required this.badgeCount,
    required this.selected,
    required this.width,
  });

  final Key? badgeKey;
  final String label;
  final int badgeCount;
  final bool selected;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final badgeMetrics = badgeCount > 0
        ? AxiCountBadgeMetrics.resolve(
            context,
            count: badgeCount,
            minimumDiameter: sizing.iconButtonIconSize,
          )
        : null;
    final width = this.width;
    if (width == null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: spacing.m),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: context.designMode.isRefined
                  ? (selected
                        ? context.textTheme.buttonLabel
                        : context.textTheme.secondaryControl)
                  : context.textTheme.small.strongIf(selected),
            ),
            if (badgeMetrics != null) ...[
              SizedBox(width: spacing.xs),
              AxiCountBadge(
                key: badgeKey,
                count: badgeCount,
                metrics: badgeMetrics,
              ),
            ],
          ],
        ),
      );
    }
    final badgeFootprint = badgeMetrics == null
        ? null
        : badgeMetrics.size.width + spacing.xxs;
    final centeredLabelMaxWidth = badgeFootprint == null
        ? null
        : width - (badgeFootprint * 2) - (spacing.xs * 2);
    final canCenterLabel =
        centeredLabelMaxWidth != null && centeredLabelMaxWidth > 0;
    return SizedBox(
      width: width,
      child: badgeMetrics == null
          ? Center(
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: spacing.xs,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.designMode.isRefined
                      ? (selected
                            ? context.textTheme.buttonLabel
                            : context.textTheme.secondaryControl)
                      : context.textTheme.small.strongIf(selected),
                ),
              ),
            )
          : Center(
              child: Transform.translate(
                offset: Offset(
                  Directionality.of(context) == TextDirection.ltr
                      ? (canCenterLabel ? badgeFootprint! / 2 : 0)
                      : (canCenterLabel ? -badgeFootprint! / 2 : 0),
                  0,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(
                          0,
                          canCenterLabel
                              ? centeredLabelMaxWidth
                              : width - badgeFootprint! - (spacing.xs * 2),
                        ),
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: context.designMode.isRefined
                            ? (selected
                                  ? context.textTheme.buttonLabel
                                  : context.textTheme.secondaryControl)
                            : context.textTheme.small.strongIf(selected),
                      ),
                    ),
                    SizedBox(width: spacing.xxs),
                    AxiCountBadge(
                      key: badgeKey,
                      count: badgeCount,
                      metrics: badgeMetrics,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
