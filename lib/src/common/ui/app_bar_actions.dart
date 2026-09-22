// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';

class AppBarActionItem {
  const AppBarActionItem({
    required this.key,
    required this.label,
    required this.iconData,
    this.icon,
    this.estimatedWidth,
    this.onPressed,
    this.enabled = true,
    this.ghost = false,
    this.loading = false,
    this.destructive = false,
    this.selected = false,
    this.tooltip,
  });

  final Object key;
  final String label;
  final IconData iconData;
  final Widget? icon;
  final double? estimatedWidth;
  final VoidCallback? onPressed;
  final bool enabled;
  final bool ghost;
  final bool loading;
  final bool destructive;
  final bool selected;
  final String? tooltip;

  AxiMenuAction toMenuAction() {
    final bool isEnabled = enabled && onPressed != null;
    return AxiMenuAction(
      key: key,
      loading: loading,
      label: label,
      icon: iconData,
      leading: icon,
      destructive: destructive,
      enabled: isEnabled,
      onPressed: isEnabled ? onPressed : null,
    );
  }
}

class AppBarActions extends StatelessWidget {
  const AppBarActions({
    super.key,
    required this.actions,
    this.spacing,
    this.overflowBreakpoint = appBarActionOverflowBreakpoint,
    this.moreTooltip,
    this.forceCollapsed,
    this.availableWidth,
  });

  final List<AppBarActionItem> actions;
  final double? spacing;
  final double overflowBreakpoint;
  final String? moreTooltip;
  final bool? forceCollapsed;
  final double? availableWidth;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = MediaQuery.sizeOf(context).width;
        final double resolvedAvailableWidth =
            availableWidth ??
            (constraints.hasBoundedWidth ? constraints.maxWidth : screenWidth);
        final int spacingCount = actions.length > 1 ? actions.length - 1 : 0;
        final double resolvedSpacing = spacing ?? context.spacing.s;
        final double spacingWidth = resolvedSpacing * spacingCount;
        final double estimatedActionsWidth = actions.fold<double>(
          spacingWidth,
          (total, action) {
            final double actionWidth =
                action.estimatedWidth ?? context.sizing.iconButtonTapTarget;
            return total + actionWidth;
          },
        );
        final bool autoCollapse =
            (overflowBreakpoint > 0 && screenWidth < overflowBreakpoint) ||
            resolvedAvailableWidth < estimatedActionsWidth;
        final bool shouldCollapse = forceCollapsed ?? autoCollapse;
        if (shouldCollapse) {
          final List<AxiMenuAction> menuActions = actions
              .map((action) => action.toMenuAction())
              .toList(growable: false);
          final bool hasEnabledAction = actions.any(
            (action) => action.enabled && action.onPressed != null,
          );
          if (moreTooltip == null) {
            return AxiMore(
              actions: menuActions,
              enabled: hasEnabledAction,
              ghost: true,
            );
          }
          return AxiMore(
            actions: menuActions,
            tooltip: moreTooltip!,
            enabled: hasEnabledAction,
            ghost: true,
          );
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < actions.length; index++) ...[
              KeyedSubtree(
                key: ValueKey(actions[index].key),
                child: actions[index].ghost
                    ? AxiIconButton.ghost(
                        iconData: actions[index].iconData,
                        icon: actions[index].icon,
                        semanticLabel:
                            actions[index].tooltip ?? actions[index].label,
                        tooltip: actions[index].tooltip ?? actions[index].label,
                        selected: actions[index].selected,
                        loading: actions[index].loading,
                        onPressed: actions[index].enabled
                            ? actions[index].onPressed
                            : null,
                      )
                    : AxiIconButton.outline(
                        iconData: actions[index].iconData,
                        icon: actions[index].icon,
                        semanticLabel:
                            actions[index].tooltip ?? actions[index].label,
                        tooltip: actions[index].tooltip ?? actions[index].label,
                        selected: actions[index].selected,
                        loading: actions[index].loading,
                        onPressed: actions[index].enabled
                            ? actions[index].onPressed
                            : null,
                      ),
              ),
              if (index < actions.length - 1) SizedBox(width: resolvedSpacing),
            ],
          ],
        );
      },
    );
  }
}
