// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiMore extends StatefulWidget {
  const AxiMore({
    super.key,
    required this.actions,
    this.tooltip = '',
    this.enabled = true,
    this.ghost = false,
    this.selected = false,
  });

  final List<AxiMenuAction> actions;
  final String tooltip;
  final bool enabled;
  final bool ghost;
  final bool selected;

  @override
  State<AxiMore> createState() => _AxiMoreState();
}

class _AxiMoreState extends State<AxiMore> {
  late final ShadPopoverController popoverController;

  @override
  void initState() {
    super.initState();
    popoverController = ShadPopoverController();
  }

  @override
  void dispose() {
    popoverController.dispose();
    super.dispose();
  }

  Future<void> _showSheetActions(List<AxiMenuAction> actions) async {
    if (!mounted) return;
    final tooltip = widget.tooltip.isEmpty
        ? context.l10n.commonMoreOptions
        : widget.tooltip;
    await showAdaptiveBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      preferDialogOnMobile: true,
      showDragHandle: true,
      surfacePadding: EdgeInsets.zero,
      builder: (sheetContext) {
        return AxiSheetScaffold.scroll(
          header: AxiSheetHeader(
            title: Text(tooltip),
            onClose: () => Navigator.of(sheetContext).maybePop(),
          ),
          children: [
            for (final action in actions)
              action.destructive
                  ? AxiListButton.destructiveGhost(
                      leading:
                          action.leading ??
                          (action.icon == null ? null : Icon(action.icon)),
                      trailing: action.trailing,
                      onPressed: action.enabled
                          ? () {
                              Navigator.of(sheetContext).pop();
                              action.onPressed?.call();
                            }
                          : null,
                      child: action.child ?? Text(action.label),
                    )
                  : AxiListButton(
                      leading:
                          action.leading ??
                          (action.icon == null ? null : Icon(action.icon)),
                      trailing: action.trailing,
                      onPressed: action.enabled
                          ? () {
                              Navigator.of(sheetContext).pop();
                              action.onPressed?.call();
                            }
                          : null,
                      child: action.child ?? Text(action.label),
                    ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tooltip = widget.tooltip.isEmpty
        ? context.l10n.commonMoreOptions
        : widget.tooltip;
    final commandSurface = resolveCommandSurface(context);
    final actions = widget.actions
        .map(
          (action) => AxiMenuAction(
            label: action.label,
            child: action.child,
            icon: action.icon,
            leading: action.leading,
            trailing: action.trailing,
            destructive: action.destructive,
            enabled: action.enabled,
            onPressed: action.onPressed == null
                ? null
                : () {
                    popoverController.hide();
                    action.onPressed?.call();
                  },
          ),
        )
        .toList(growable: false);
    final void Function()? sheetAction = widget.enabled
        ? () => _showSheetActions(actions)
        : null;
    final void Function()? popoverAction = widget.enabled
        ? popoverController.toggle
        : null;
    if (commandSurface == CommandSurface.sheet) {
      return AxiIconButton.outline(
        iconData: LucideIcons.ellipsisVertical,
        tooltip: tooltip,
        onPressed: sheetAction,
        selected: widget.selected,
      );
    }
    return AxiPopover(
      controller: popoverController,
      closeOnTapOutside: true,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      popover: (context) {
        return AxiMenu(actions: actions);
      },
      child: widget.ghost
          ? AxiIconButton.outline(
              iconData: LucideIcons.ellipsisVertical,
              tooltip: tooltip,
              onPressed: popoverAction,
              selected: widget.selected,
            )
          : AxiIconButton.outline(
              iconData: LucideIcons.ellipsisVertical,
              tooltip: tooltip,
              onPressed: popoverAction,
              selected: widget.selected,
            ),
    );
  }
}
