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
    final hasLeading = leading != null;
    final hasTitle = showTitle;
    final spacing = context.spacing;
    final borderSide = context.borderSide;
    final double titleGap = spacing.s;
    final titleStyle = context.textTheme.h4.copyWith(
      color: context.colorScheme.foreground,
      fontSize: context.textTheme.large.fontSize,
    );
    final trailingContent = trailing == null
        ? null
        : Align(alignment: Alignment.centerRight, child: trailing);
    return Container(
      height: context.sizing.appBarHeight,
      padding: EdgeInsets.only(
        top: spacing.s + borderSide.width,
        right: spacing.m,
        bottom: spacing.s,
        left: spacing.m,
      ),
      decoration: BoxDecoration(border: Border(bottom: borderSide)),
      child: hasTitle
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.max,
                        children: [
                          if (hasLeading)
                            Flexible(
                              fit: FlexFit.loose,
                              child: ClipRect(child: leading!),
                            ),
                          if (hasLeading) SizedBox(width: titleGap),
                          Expanded(
                            child: Text(
                              appDisplayName,
                              style: titleStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                ?trailingContent,
              ],
            )
          : Stack(
              alignment: Alignment.center,
              children: [
                if (hasLeading)
                  Align(alignment: Alignment.centerLeft, child: leading!),
                ?trailingContent,
              ],
            ),
    );
  }
}
