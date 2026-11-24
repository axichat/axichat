// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiDeleteMenuItem extends StatelessWidget {
  const AxiDeleteMenuItem({super.key, this.onPressed, this.disabledReason});

  final void Function()? onPressed;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) {
    return AxiMenuItem(
      action: AxiMenuAction(
        key: 'delete',
        label: context.l10n.commonDelete,
        leading: Icon(
          LucideIcons.trash,
          color: context.colorScheme.destructive,
        ),
        destructive: true,
        disabledReason: disabledReason,
        enabled: disabledReason == null,
        onPressed: disabledReason == null ? onPressed : null,
      ),
    );
  }
}
