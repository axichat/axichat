// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiMore extends StatefulWidget {
  const AxiMore({
    super.key,
    required this.actions,
    this.tooltip = '',
    this.enabled = true,
    this.ghost = false,
    this.selected = false,
    this.anchor,
    this.preserveTextInputFocus = false,
  });

  final List<AxiMenuAction> actions;
  final String tooltip;
  final bool enabled;
  final bool ghost;
  final bool selected;
  final ShadAnchorBase? anchor;
  final bool preserveTextInputFocus;

  @override
  State<AxiMore> createState() => _AxiMoreState();
}

class _AxiMoreState extends State<AxiMore> {
  late final AxiPopoverController popoverController;

  @override
  void initState() {
    super.initState();
    popoverController = AxiPopoverController();
  }

  @override
  void didUpdateWidget(covariant AxiMore oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (popoverController.isOpen && !_enabled) {
      popoverController.dismiss(AxiPopoverDismissReason.actionsUnavailable);
    }
  }

  @override
  void dispose() {
    popoverController.dispose();
    super.dispose();
  }

  bool get _enabled => widget.enabled && widget.actions.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final tooltip = widget.tooltip.isEmpty
        ? context.l10n.commonMoreOptions
        : widget.tooltip;
    final actions = widget.actions
        .map(
          (action) => AxiMenuAction(
            key: action.key,
            loading: action.loading,
            selected: action.selected,
            toggled: action.toggled,
            label: action.label,
            sectionLabel: action.sectionLabel,
            description: action.description,
            disabledReason: action.disabledReason,
            watchEnabled: action.watchEnabled,
            primary: action.primary,
            descriptionChild: action.descriptionChild,
            child: action.child,
            icon: action.icon,
            leading: action.leading,
            trailing: action.trailing,
            destructive: action.destructive,
            dimWhenDisabled: action.dimWhenDisabled,
            dismissOnPressed: action.dismissOnPressed,
            enabled: _enabled && action.enabled,
            onPressed: !_enabled || action.onPressed == null
                ? null
                : () {
                    if (action.dismissOnPressed) {
                      popoverController.hide();
                    }
                    action.onPressed?.call();
                  },
          ),
        )
        .toList(growable: false);
    final void Function()? popoverAction = _enabled
        ? popoverController.toggle
        : null;
    return ListenableBuilder(
      listenable: popoverController,
      builder: (context, _) => AxiPopover(
        controller: popoverController,
        anchor:
            widget.anchor ??
            (context.designMode.isRefined
                ? ShadAnchorAuto(
                    targetAnchor: AlignmentDirectional.bottomEnd,
                    followerAnchor: AlignmentDirectional.bottomStart,
                    offset: Offset(0, context.spacing.xs),
                  )
                : null),
        preserveTextInputFocus: widget.preserveTextInputFocus,
        closeOnTapOutside: true,
        padding: EdgeInsets.zero,
        decoration: ShadDecoration.none,
        shadows: const <BoxShadow>[],
        popover: (context) {
          return AxiMenu(actions: actions);
        },
        child: widget.ghost
            ? AxiIconButton.ghost(
                iconData: LucideIcons.ellipsisVertical,
                semanticLabel: tooltip,
                tooltip: tooltip,
                onPressed: popoverAction,
                selected: widget.selected || popoverController.isOpen,
              )
            : AxiIconButton.outline(
                iconData: LucideIcons.ellipsisVertical,
                semanticLabel: tooltip,
                tooltip: tooltip,
                onPressed: popoverAction,
                selected: widget.selected || popoverController.isOpen,
              ),
      ),
    );
  }
}
