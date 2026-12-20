// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_badge.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_more.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:material_ui/material_ui.dart';

class AppBarActionItem {
  const AppBarActionItem({
    required this.key,
    required this.label,
    required this.iconData,
    this.icon,
    this.count,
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
  final int? count;
  final VoidCallback? onPressed;
  final bool enabled;
  final bool ghost;
  final bool loading;
  final bool destructive;
  final bool selected;
  final String? tooltip;

  AxiMenuAction toMenuAction() {
    final isEnabled = enabled && onPressed != null;
    return AxiMenuAction(
      key: key,
      loading: loading,
      label: label,
      icon: iconData,
      leading: count == null ? icon : null,
      trailing: count != null && count! > 0
          ? AxiCountBadge(count: count!)
          : null,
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
    this.overflowActions = const [],
    this.spacing,
    this.overflowBreakpoint = appBarActionOverflowBreakpoint,
    this.forceCollapsed,
    this.availableWidth,
  });

  final List<AppBarActionItem> actions;
  final List<AxiMenuAction> overflowActions;
  final double? spacing;
  final double overflowBreakpoint;
  final bool? forceCollapsed;
  final double? availableWidth;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty && overflowActions.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final resolvedAvailableWidth =
            availableWidth ??
            (constraints.hasBoundedWidth ? constraints.maxWidth : screenWidth);
        final slotCount = actions.length + (overflowActions.isEmpty ? 0 : 1);
        final spacingCount = slotCount > 1 ? slotCount - 1 : 0;
        final resolvedSpacing = spacing ?? context.spacing.xs;
        final spacingWidth = resolvedSpacing * spacingCount;
        final estimatedActionsWidth =
            spacingWidth + slotCount * context.sizing.iconButtonTapTarget;
        final autoCollapse =
            (overflowBreakpoint > 0 && screenWidth < overflowBreakpoint) ||
            resolvedAvailableWidth < estimatedActionsWidth;
        final shouldCollapse = forceCollapsed ?? autoCollapse;
        if (shouldCollapse) {
          final menuActions = [
            for (final action in actions) action.toMenuAction(),
            ...overflowActions,
          ];
          final hasEnabledAction =
              actions.any(
                (action) => action.enabled && action.onPressed != null,
              ) ||
              overflowActions.any((action) => action.canRequestFocus);
          return AxiMore(actions: menuActions, enabled: hasEnabledAction);
        }
        return Row(
          mainAxisSize: .min,
          children: [
            for (var index = 0; index < actions.length; index++) ...[
              KeyedSubtree(
                key: ValueKey(actions[index].key),
                child: AxiIconButton.raw(
                  variant: AxiIconButtonVariant.toolbar(context),
                  iconData: actions[index].iconData,
                  icon: actions[index].icon,
                  semanticLabel: actions[index].tooltip ?? actions[index].label,
                  tooltip: actions[index].tooltip ?? actions[index].label,
                  selected: actions[index].selected,
                  loading: actions[index].loading,
                  onPressed: actions[index].enabled
                      ? actions[index].onPressed
                      : null,
                ),
              ),
              if (index < actions.length - 1 || overflowActions.isNotEmpty)
                SizedBox(width: resolvedSpacing),
            ],
            if (overflowActions.isNotEmpty) AxiMore(actions: overflowActions),
          ],
        );
      },
    );
  }
}
