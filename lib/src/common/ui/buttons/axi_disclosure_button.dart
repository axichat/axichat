// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_action_icons.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiDisclosureButton extends StatelessWidget {
  const AxiDisclosureButton({
    super.key,
    required this.label,
    required this.expanded,
    required this.onPressed,
    this.trailing,
  });

  final String label;
  final bool expanded;
  final VoidCallback? onPressed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Transform.translate(
      offset: Offset(
        Directionality.of(context) == TextDirection.ltr
            ? -context.spacing.s
            : context.spacing.s,
        0,
      ),
      child: Semantics(
        expanded: expanded,
        child: AxiButton.ghost(
          size: AxiButtonSize.sm,
          onPressed: onPressed,
          constrainChild: true,
          padding: .all(context.spacing.s),
          leading: AnimatedRotation(
            turns: expanded ? 0.5 : 0,
            duration: context.reduceOrnamentalMotion
                ? Duration.zero
                : baseAnimationDuration,
            child: Icon(
              context.actionIcon(LucideIcons.chevronDown),
              size: context.sizing.menuItemIconSize,
              color: context.textTheme.secondaryControl.color,
            ),
          ),
          trailing: trailing,
          child: Text(label, style: context.textTheme.secondaryControl),
        ),
      ),
    ),
  );
}
