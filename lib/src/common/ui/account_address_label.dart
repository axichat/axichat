// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/axi_avatar.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AccountAddressLabel extends StatelessWidget {
  const AccountAddressLabel({
    super.key,
    required this.address,
    this.textAlign = TextAlign.start,
    this.triggerMode,
  });

  final String address;
  final TextAlign textAlign;
  final TooltipTriggerMode? triggerMode;

  @override
  Widget build(BuildContext context) => AxiTooltip(
    triggerMode: triggerMode,
    builder: (context) => Text(context.l10n.chatsAccountLabel(address)),
    child: AxiSelectionArea(
      child: Text(
        context.designMode.isRefined
            ? address
            : context.l10n.chatsAccountLabel(address),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: context.textTheme.metadata,
      ),
    ),
  );
}

class ConversationAccountButton extends StatelessWidget {
  const ConversationAccountButton({
    super.key,
    required this.address,
    required this.onPressed,
    this.singleLine = false,
  });

  final String address;
  final VoidCallback? onPressed;
  final bool singleLine;

  @override
  Widget build(BuildContext context) => AxiButton.ghost(
    size: AxiButtonSize.toolbar,
    padding: EdgeInsets.symmetric(
      horizontal: context.spacing.s,
      vertical: context.spacing.xs,
    ),
    onPressed: onPressed,
    semanticLabel: context.l10n.chatComposerFromHint(address),
    tooltip: context.l10n.chatComposerFromHint(address),
    leading: AccountAxiAvatar(
      accountJid: address,
      size: context.sizing.iconButtonIconSize,
    ),
    trailing: Icon(
      LucideIcons.chevronDown,
      size: context.sizing.menuItemIconSize,
    ),
    child: Text(
      address,
      style: context.textTheme.accountLabel,
      maxLines: singleLine ? 1 : null,
      overflow: singleLine ? TextOverflow.ellipsis : TextOverflow.clip,
    ),
  );
}
