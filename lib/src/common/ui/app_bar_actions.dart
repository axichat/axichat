// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

class AppBarActionItem {
  const AppBarActionItem({
    required this.key,
    required this.label,
    required this.iconData,
    this.icon,
    this.count,
    this.estimatedWidth,
    this.onPressed,
    this.enabled = true,
    this.ghost = false,
    this.loading = false,
    this.menuOnly = false,
    this.destructive = false,
    this.selected = false,
    this.tooltip,
  });

  final Object key;
  final String label;
  final IconData iconData;
  final Widget? icon;
  final int? count;
  final double? estimatedWidth;
  final VoidCallback? onPressed;
  final bool enabled;
  final bool ghost;
  final bool loading;
  final bool menuOnly;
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
    this.moreTooltip,
    this.forceCollapsed,
    this.availableWidth,
  });

  final List<AppBarActionItem> actions;
  final List<AxiMenuAction> overflowActions;
  final double? spacing;
  final double overflowBreakpoint;
  final String? moreTooltip;
  final bool? forceCollapsed;
  final double? availableWidth;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty && overflowActions.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = MediaQuery.sizeOf(context).width;
        final double resolvedAvailableWidth =
            availableWidth ??
            (constraints.hasBoundedWidth ? constraints.maxWidth : screenWidth);
        final int slotCount =
            actions.length + (overflowActions.isEmpty ? 0 : 1);
        final int spacingCount = slotCount > 1 ? slotCount - 1 : 0;
        final double resolvedSpacing = spacing ?? context.spacing.xs;
        final double spacingWidth = resolvedSpacing * spacingCount;
        final double estimatedActionsWidth = actions.fold<double>(
          spacingWidth +
              (overflowActions.isEmpty
                  ? 0
                  : context.sizing.iconButtonTapTarget),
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
          final menuActions = [
            for (final action in actions) action.toMenuAction(),
            ...overflowActions,
          ];
          final hasEnabledAction =
              actions.any(
                (action) => action.enabled && action.onPressed != null,
              ) ||
              overflowActions.any((action) => action.canRequestFocus);
          if (moreTooltip == null) {
            return AxiMore(actions: menuActions, enabled: hasEnabledAction);
          }
          return AxiMore(
            actions: menuActions,
            tooltip: moreTooltip!,
            enabled: hasEnabledAction,
          );
        }

        final visible = actions.where((item) => !item.menuOnly).toList();
        final overflow = [
          for (final item in actions)
            if (item.menuOnly) item.toMenuAction(),
          ...overflowActions,
        ];
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < visible.length; index++) ...[
              KeyedSubtree(
                key: ValueKey(visible[index].key),
                child: AxiIconButton.raw(
                  variant: AxiIconButtonVariant.toolbar(context),
                  iconData: visible[index].iconData,
                  icon: visible[index].icon,
                  semanticLabel: visible[index].tooltip ?? visible[index].label,
                  tooltip: visible[index].tooltip ?? visible[index].label,
                  selected: visible[index].selected,
                  loading: visible[index].loading,
                  onPressed: visible[index].enabled
                      ? visible[index].onPressed
                      : null,
                ),
              ),
              if (index < visible.length - 1 || overflow.isNotEmpty)
                SizedBox(width: resolvedSpacing),
            ],
            if (overflow.isNotEmpty) AxiMore(actions: overflow),
          ],
        );
      },
    );
  }
}
