// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';

class CalendarMobileTabShell extends StatelessWidget {
  const CalendarMobileTabShell({
    super.key,
    required this.tabBar,
    required this.cancelBucket,
    this.backgroundColor,
    this.borderColor,
    this.showTopBorder = true,
  });

  final Widget tabBar;
  final Widget cancelBucket;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool showTopBorder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final effectiveBackground = backgroundColor ?? colors.background;
    final effectiveBorder = borderColor ?? colors.border;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: effectiveBackground,
        border: showTopBorder
            ? Border(
                top: BorderSide(
                  color: effectiveBorder,
                  width: context.borderSide.width,
                ),
              )
            : null,
      ),
      child: Column(mainAxisSize: .min, children: [tabBar, cancelBucket]),
    );
  }
}
