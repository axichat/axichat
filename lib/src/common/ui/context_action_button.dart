// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:material_ui/material_ui.dart';

class ContextActionButton extends StatelessWidget {
  const ContextActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.disabledReason,
    this.focusNode,
    this.loading = false,
    this.destructive = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onPressed;
  final String? disabledReason;
  final FocusNode? focusNode;
  final bool loading;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final destructiveColor = destructive
        ? context.colorScheme.destructive
        : null;
    final textStyle = destructive
        ? context.textTheme.small.copyWith(color: destructiveColor)
        : null;
    return AxiButton.outline(
      focusNode: focusNode,
      onPressed: onPressed,
      disabledReason: disabledReason,
      semanticLabel: label,
      loading: loading,
      constrainChild: true,
      leading: destructive && !loading
          ? IconTheme.merge(
              data: IconThemeData(color: destructiveColor),
              child: icon,
            )
          : icon,
      child: DefaultTextStyle.merge(
        style: textStyle,
        child: Text(label, softWrap: true, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
