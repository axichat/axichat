// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons_200.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

class AxiRailDestination {
  const AxiRailDestination({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final int badgeCount;
}

class AxiRailIcon extends StatelessWidget {
  const AxiRailIcon(this.icon, {super.key, required this.collapsed});

  final IconData icon;
  final bool collapsed;

  static double sizeOf(BuildContext context) =>
      EnvScope.maybeOf(context)?.isDesktopPlatform == true
      ? context.sizing.menuItemIconSize
      : context.sizing.iconButtonIconSize;

  @override
  Widget build(BuildContext context) => Icon(
    context.actionIcon(icon),
    size: sizeOf(context),
    color: !collapsed && EnvScope.maybeOf(context)?.isDesktopPlatform == true
        ? context.colorScheme.mutedForeground
        : null,
  );
}

class AxiNavigationRail extends StatelessWidget {
  const AxiNavigationRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.showTitle = true,
    this.collapsed = false,
    this.onToggleCollapse,
    this.toggleExpandedTooltip,
    this.toggleCollapsedTooltip,
    this.backgroundColor,
    this.footerBuilder,
    this.maxExpandedWidth = double.infinity,
    this.showSelection = true,
  }) : assert(destinations.length > 0, 'Destinations cannot be empty');

  final List<AxiRailDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool showTitle;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;
  final String? toggleExpandedTooltip;
  final String? toggleCollapsedTooltip;
  final Color? backgroundColor;
  final Widget Function(BuildContext, bool collapsed)? footerBuilder;
  final double maxExpandedWidth;
  final bool showSelection;

  static double itemInset(BuildContext context) =>
      context.spacing.s +
      (EnvScope.maybeOf(context)?.isDesktopPlatform == true
          ? context.spacing.xs
          : 0);

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final buttonInset = itemInset(context);
    final railInset = spacing.s * 2 - buttonInset;
    final countWidth = AxiCountBadgeMetrics.resolve(
      context,
      count: 100,
    ).size.width.ceilToDouble();
    final compactWidth = math.max(
      sizing.navigationRailCollapsedWidth,
      AxiRailIcon.sizeOf(context) +
          math.max(countWidth, sizing.buttonHeightSm + spacing.xs) +
          spacing.s * 5 +
          context.borderSide.width,
    );
    final labels = TextPainter(
      text: TextSpan(
        text: destinations.map((item) => item.label).join('\n'),
        style: context.textTheme.small,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final expandedWidth = math.max(
      sizing.navigationRailExpandedWidth,
      compactWidth + spacing.xs + labels.minIntrinsicWidth.ceilToDouble(),
    );
    labels.dispose();
    final labelsFit = expandedWidth <= maxExpandedWidth;
    final compact = collapsed || !labelsFit;
    final footer = footerBuilder?.call(context, compact);
    assert(
      selectedIndex >= 0 && selectedIndex < destinations.length,
      'selectedIndex must be within destinations bounds',
    );
    final Color surfaceColor = backgroundColor ?? colors.background;
    final title = compact
        ? const SizedBox.shrink()
        : Text(
            appDisplayName,
            style: context.textTheme.large,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
    final toggleLabel = collapsed
        ? toggleCollapsedTooltip ?? context.l10n.homeRailShowMenu
        : toggleExpandedTooltip ?? context.l10n.homeRailHideMenu;
    final toggle = AxiListButton(
      semanticLabel: toggleLabel,
      padding: EdgeInsets.symmetric(horizontal: buttonInset),
      leading: AxiRailIcon(
        EnvScope.maybeOf(context)?.isDesktopPlatform != true
            ? LucideIcons.menu
            : collapsed
            ? LucideIcons200.panelLeftOpen
            : LucideIcons200.panelLeftClose,
        collapsed: compact,
      ),
      onPressed: onToggleCollapse,
      child: title,
    );
    return Container(
      width: compact ? compactWidth : expandedWidth,
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border(right: context.borderSide),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTitle && labelsFit)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: context.borderSide),
              ),
              child: SizedBox(
                height: sizing.appBarHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: railInset,
                    vertical: spacing.xs,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: onToggleCollapse == null
                        ? title
                        : AxiTooltip(
                            preferTrailing: true,
                            builder: (_) => Text(toggleLabel),
                            child: toggle,
                          ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              padding: EdgeInsets.symmetric(vertical: spacing.xs),
              child: Column(
                spacing: spacing.xs,
                children: List.generate(destinations.length, (index) {
                  final destination = destinations[index];
                  final selected = showSelection && index == selectedIndex;
                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: railInset),
                    child: _AxiNavigationRailItem(
                      destination: destination,
                      selected: selected,
                      countWidth: countWidth,
                      collapsed: compact,
                      onTap: () => onDestinationSelected(index),
                    ),
                  );
                }),
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: railInset,
                vertical: spacing.s,
              ),
              child: footer,
            ),
        ],
      ),
    );
  }
}

class _AxiNavigationRailItem extends StatelessWidget {
  const _AxiNavigationRailItem({
    required this.destination,
    required this.selected,
    required this.collapsed,
    required this.countWidth,
    required this.onTap,
  });

  final AxiRailDestination destination;
  final bool selected;
  final bool collapsed;
  final double countWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final button = AxiListButton(
      selected: selected,
      semanticLabel: destination.badgeCount > 0
          ? '${destination.label}, ${destination.badgeCount}'
          : destination.label,
      padding: EdgeInsets.symmetric(
        horizontal: AxiNavigationRail.itemInset(context),
        vertical: spacing.s,
      ),
      onPressed: onTap,
      textStyle: context.textTheme.small,
      child: Row(
        children: [
          AxiRailIcon(destination.icon, collapsed: collapsed),
          SizedBox(width: spacing.s),
          Expanded(
            child: collapsed
                ? const SizedBox.shrink()
                : Text(destination.label),
          ),
          if (!collapsed) SizedBox(width: spacing.xs),
          SizedBox(
            width: countWidth,
            child: destination.badgeCount == 0
                ? null
                : Center(child: AxiCountBadge(count: destination.badgeCount)),
          ),
        ],
      ),
    );
    if (!collapsed) return button;
    return AxiTooltip(
      preferTrailing: true,
      builder: (_) => Text(destination.label),
      child: button,
    );
  }
}
