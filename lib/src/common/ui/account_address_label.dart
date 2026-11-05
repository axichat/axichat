// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';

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
    child: Text(
      context.l10n.chatsAccountLabel(address),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: context.textTheme.metadata,
    ),
  );
}
