// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'ui.dart';

class AxiDialogFab extends StatelessWidget {
  const AxiDialogFab({
    super.key,
    required this.tooltip,
    required this.iconData,
    required this.label,
    required this.dialogBuilder,
    this.disabledReason,
    this.barrierDismissible = true,
  });

  final String tooltip;
  final String? disabledReason;
  final IconData iconData;
  final String label;
  final WidgetBuilder dialogBuilder;
  final bool barrierDismissible;

  @override
  Widget build(BuildContext context) {
    return AxiFab(
      tooltip: tooltip,
      disabledReason: disabledReason,
      iconData: iconData,
      text: label,
      onPressed: () => showFadeScaleDialog(
        context: context,
        useRootNavigator: true,
        builder: dialogBuilder,
        barrierDismissible: barrierDismissible,
      ),
    );
  }
}
