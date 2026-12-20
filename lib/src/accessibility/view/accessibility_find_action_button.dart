// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/accessibility/view/desktop_shortcuts.dart';
import 'package:axichat/src/accessibility/bloc/accessibility_action_bloc.dart';
import 'package:axichat/src/accessibility/view/shortcut_hint.dart';
import 'package:axichat/src/app.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:axichat/src/common/ui/ui.dart';

class AccessibilityFindActionButton extends StatelessWidget {
  const AccessibilityFindActionButton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final shortcut = DesktopShortcuts.hint(context, DesktopCommand.actions);
    final tooltip = actionsTooltip(context);
    if (compact) {
      return AxiTooltip(
        builder: (_) => Text(tooltip),
        child: AxiIconButton.ghost(
          iconData: LucideIcons.lifeBuoy,
          semanticLabel: tooltip,
          tooltip: tooltip,
          onPressed: () => context.read<AccessibilityActionBloc>().add(
            const AccessibilityMenuOpened(),
          ),
        ),
      );
    }
    return AxiButton.outline(
      onPressed: () => context.read<AccessibilityActionBloc>().add(
        const AccessibilityMenuOpened(),
      ),
      leading: Icon(
        LucideIcons.lifeBuoy,
        size: context.sizing.iconButtonIconSize,
      ),
      child: shortcut == null
          ? Text(tooltip)
          : ShortcutHint(shortcut: shortcut),
    );
  }
}
