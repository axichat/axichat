// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

class AxiMessageListItem extends StatelessWidget {
  const AxiMessageListItem({
    super.key,
    required this.builder,
    this.mobilePadding,
  });

  final Widget Function(bool inlineActions) builder;
  final EdgeInsetsGeometry? mobilePadding;

  @override
  Widget build(BuildContext context) {
    if (EnvScope.maybeOf(context)?.isDesktopPlatform != true) {
      return ListItemPadding(padding: mobilePadding, child: builder(false));
    }
    final spacing = context.spacing;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final inlineActions =
            constraints.maxWidth - spacing.s * 2 >=
            scaler.scale(context.sizing.desktopPrimaryPaneMaxWidth);
        return ListItemPadding(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.s,
            vertical: inlineActions ? spacing.xs : scaler.scale(spacing.s),
          ),
          child: builder(inlineActions),
        );
      },
    );
  }
}

class ListItemPadding extends StatelessWidget {
  const ListItemPadding({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          padding ??
          const EdgeInsets.fromLTRB(axiSpaceM, axiSpaceS, axiSpaceM, axiSpaceS),
      child: child,
    );
  }
}
