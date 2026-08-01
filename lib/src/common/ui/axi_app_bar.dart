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
    final titleStyle = context.pageTitleTextStyle;
    final trailingContent = trailing == null
        ? null
        : Align(alignment: Alignment.centerRight, child: trailing);
    final Widget content = hasTitle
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
          );
    return SizedBox(
      height: context.sizing.appBarHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: borderSide)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: spacing.m),
          child: content,
        ),
      ),
    );
  }
}
