// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/common/ui/axi_fab.dart';
import 'package:axichat/src/common/ui/fade_scale_dialog.dart';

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
  final Widget Function() dialogBuilder;
  final bool barrierDismissible;

  @override
  Widget build(BuildContext context) {
    return AxiFab(
      tooltip: tooltip,
      disabledReason: disabledReason,
      iconData: iconData,
      text: label,
      onPressed: () {
        final dialog = dialogBuilder();
        showFadeScaleDialog<void>(
          context: context,
          builder: (_) => dialog,
          barrierDismissible: barrierDismissible,
        );
      },
    );
  }
}
