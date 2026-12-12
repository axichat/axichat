// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const FontWeight _railTitleFontWeight = FontWeight.w500;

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

class _RailBadge extends StatelessWidget {
  const _RailBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    return AxiCountBadge(count: count, borderColor: colors.background);
  }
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
    this.footer,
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
  final Widget? footer;
  final bool showSelection;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final brightness = context.brightness;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final selectionOverlay = colors.primary.withValues(
      alpha: brightness == Brightness.dark ? 0.12 : 0.08,
    );
    final double railWidth = collapsed
        ? sizing.navigationRailCollapsedWidth
        : sizing.navigationRailExpandedWidth;
    assert(
      selectedIndex >= 0 && selectedIndex < destinations.length,
      'selectedIndex must be within destinations bounds',
    );
    final Color surfaceColor = backgroundColor ?? colors.background;
    final titleStyle = context.textTheme.h2.copyWith(
      fontWeight: _railTitleFontWeight,
      color: colors.foreground,
    );
    final Widget? toggleButton = onToggleCollapse == null
        ? null
        : AxiIconButton.ghost(
            iconData: LucideIcons.menu,
            semanticLabel: collapsed
                ? toggleCollapsedTooltip ?? context.l10n.homeRailShowMenu
                : toggleExpandedTooltip ?? context.l10n.homeRailHideMenu,
            tooltip: collapsed ? toggleCollapsedTooltip : toggleExpandedTooltip,
            onPressed: onToggleCollapse,
            selected: false,
          );
    return AnimatedContainer(
      duration: baseAnimationDuration,
      curve: Curves.easeInOutCubic,
      width: railWidth,
      padding: EdgeInsets.only(bottom: spacing.m),
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border(
          right: BorderSide(color: colors.border, width: context.borders.width),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTitle) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: colors.border,
                    width: context.borders.width,
                  ),
                ),
              ),
              child: SizedBox(
                height: sizing.appBarHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: spacing.m),
                  child: collapsed
                      ? Center(child: toggleButton ?? const SizedBox.shrink())
                      : Row(
                          children: [
                            ?toggleButton,
                            if (toggleButton != null)
                              SizedBox(width: spacing.s),
                            if (showTitle)
                              Expanded(
                                child: Text(
                                  appDisplayName,
                                  style: titleStyle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )
                            else
                              const Spacer(),
                          ],
                        ),
                ),
              ),
            ),
            SizedBox(height: spacing.m),
          ],
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                children: List.generate(destinations.length, (index) {
                  final destination = destinations[index];
                  final selected = showSelection && index == selectedIndex;
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.m,
                      vertical: spacing.xs,
                    ),
                    child: _AxiNavigationRailItem(
                      destination: destination,
                      selected: selected,
                      selectionOverlay: selectionOverlay,
                      collapsed: collapsed,
                      onTap: () => onDestinationSelected(index),
                      surfaceColor: surfaceColor,
                    ),
                  );
                }),
              ),
            ),
          ),
          if (footer != null) ...[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.m,
                vertical: spacing.m,
              ),
              child: footer!,
            ),
          ],
        ],
      ),
    );
  }
}

class _AxiNavigationRailItem extends StatelessWidget {
  const _AxiNavigationRailItem({
    required this.destination,
    required this.selected,
    required this.selectionOverlay,
    required this.collapsed,
    required this.onTap,
    required this.surfaceColor,
  });

  final AxiRailDestination destination;
  final bool selected;
  final Color selectionOverlay;
  final bool collapsed;
  final VoidCallback onTap;
  final Color surfaceColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final bool isCollapsed = collapsed;
    final Color iconColor = selected ? colors.primary : colors.foreground;
    final Widget? badge = destination.badgeCount > 0
        ? _RailBadge(count: destination.badgeCount)
        : null;
    final Widget collapsedIcon = Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Icon(
          destination.icon,
          color: iconColor,
          size: sizing.iconButtonIconSize,
        ),
        if (badge != null)
          Positioned(top: -spacing.s, right: -spacing.s, child: badge),
      ],
    );
    final Color? backgroundColor = selected
        ? (isCollapsed
              ? selectionOverlay
              : Color.alphaBlend(selectionOverlay, surfaceColor))
        : null;
    return AxiListButton(
      selected: selected,
      collapsed: isCollapsed,
      collapsedIconData: destination.icon,
      collapsedIcon: collapsedIcon,
      collapsedTooltip: destination.label,
      collapsedForegroundColor: selected ? iconColor : null,
      collapsedBackgroundColor: isCollapsed ? backgroundColor : null,
      variant: AxiButtonVariant.ghost,
      leading: Icon(destination.icon, size: sizing.iconButtonIconSize),
      trailing: badge,
      backgroundColor: backgroundColor,
      textStyle: context.textTheme.small,
      onPressed: onTap,
      semanticLabel: destination.label,
      child: Text(
        destination.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
