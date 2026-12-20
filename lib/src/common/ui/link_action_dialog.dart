// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_dialog.dart';
import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/fade_scale_dialog.dart';
import 'package:material_ui/material_ui.dart';

enum LinkAction { open, copy }

Future<LinkAction?> showLinkActionDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String openLabel,
  required String copyLabel,
  required String cancelLabel,
}) {
  return showFadeScaleDialog<LinkAction>(
    context: context,
    builder: (dialogContext) {
      final pop = Navigator.of(dialogContext).pop;
      return AxiDialog(
        mobileActionDirection: VerticalDirection.up,
        constraints: BoxConstraints(
          maxWidth: dialogContext.sizing.dialogMaxWidth,
        ),
        title: Text(title, style: context.modalHeaderTextStyle),
        actions: [
          AxiButton.secondary(
            onPressed: () => pop(null),
            child: Text(cancelLabel),
          ),
          AxiButton.outline(
            onPressed: () => pop(LinkAction.copy),
            child: Text(copyLabel),
          ),
          AxiButton.primary(
            onPressed: () => pop(LinkAction.open),
            child: Text(openLabel),
          ),
        ],
        child: SelectableText(
          message,
          style: context.textTheme.small,
          textAlign: .start,
        ),
      );
    },
  );
}
