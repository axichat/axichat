// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';

class AxiAppBar extends StatelessWidget {
  const AxiAppBar({
    super.key,
    this.trailing,
    this.showTitle = true,
    this.leading,
  });

  final Widget? trailing;
  final bool showTitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final Widget content = showTitle
        ? OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: spacing.s,
            overflowSpacing: spacing.s,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    Flexible(child: leading!),
                    SizedBox(width: spacing.s),
                  ],
                  Flexible(
                    child: AxiSelectionArea(
                      child: Text(
                        appDisplayName,
                        style: context.pageTitleTextStyle,
                      ),
                    ),
                  ),
                ],
              ),
              ?trailing,
            ],
          )
        : leading != null && trailing != null
        ? Row(
            children: [
              Expanded(child: leading!),
              SizedBox(width: spacing.s),
              trailing!,
            ],
          )
        : Stack(
            alignment: Alignment.center,
            children: [
              if (leading != null)
                Align(alignment: Alignment.centerLeft, child: leading!),
              if (trailing != null)
                Align(alignment: Alignment.centerRight, child: trailing!),
            ],
          );
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: context.sizing.appBarHeight,
        maxHeight: showTitle || (leading != null && trailing != null)
            ? double.infinity
            : context.sizing.appBarHeight,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: spacing.m),
          child: showTitle || (leading != null && trailing != null)
              ? Align(heightFactor: 1, child: content)
              : content,
        ),
      ),
    );
  }
}
