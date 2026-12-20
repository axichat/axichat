// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ModalCloseButton extends StatelessWidget {
  const ModalCloseButton({
    super.key,
    required this.onPressed,
    this.tooltip,
    this.iconData = LucideIcons.x,
    this.color,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth,
    this.cornerRadius,
  });

  final VoidCallback? onPressed;
  final String? tooltip;
  final IconData iconData;
  final Color? color;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? borderWidth;
  final double? cornerRadius;

  @override
  Widget build(BuildContext context) {
    final label =
        tooltip ?? MaterialLocalizations.of(context).closeButtonTooltip;
    return AxiModalDismissRegion(
      enabled: onPressed != null,
      child: AxiIconButton(
        iconData: iconData,
        semanticLabel: label,
        tooltip: label,
        onPressed: onPressed,
        color: color,
        backgroundColor: backgroundColor,
        borderColor: borderColor,
        borderWidth: borderWidth,
        cornerRadius: cornerRadius,
        iconSize: context.sizing.iconButtonIconSize,
        buttonSize: context.sizing.iconButtonSize,
        tapTargetSize: context.sizing.iconButtonTapTarget,
      ),
    );
  }
}
