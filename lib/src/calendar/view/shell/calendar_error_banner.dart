// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarErrorBanner extends StatelessWidget {
  const CalendarErrorBanner({
    super.key,
    required this.error,
    required this.onDismiss,
    this.margin,
  });

  final CalendarFailure error;
  final VoidCallback onDismiss;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colorScheme;
    final spacing = context.spacing;
    const double errorBackgroundMix = 0.12;
    const double errorBorderMix = 0.35;
    final Color background =
        Color.lerp(scheme.background, scheme.destructive, errorBackgroundMix) ??
        scheme.background;
    final Color border =
        Color.lerp(scheme.border, scheme.destructive, errorBorderMix) ??
        scheme.border;
    return Container(
      margin: (margin ?? EdgeInsets.all(spacing.m)).add(
        EdgeInsets.all(spacing.m),
      ),
      padding: EdgeInsets.all(spacing.m),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: border),
        borderRadius: context.radius,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.error_outline,
                color: scheme.destructive,
                size: context.sizing.iconButtonIconSize,
              ),
              SizedBox(width: spacing.s),
              Text(
                l10n.calendarErrorTitle,
                style: context.textTheme.small.strong.copyWith(
                  color: scheme.destructive,
                ),
              ),
              const Spacer(),
              AxiIconButton.ghost(
                onPressed: onDismiss,
                iconData: Icons.close,
                semanticLabel: l10n.commonDismiss,
                tooltip: l10n.commonDismiss,
              ),
            ],
          ),
          SizedBox(height: spacing.s),
          Semantics(
            liveRegion: true,
            child: Text(
              error.resolve(l10n),
              style: context.textTheme.small.copyWith(color: scheme.foreground),
            ),
          ),
        ],
      ),
    );
  }
}
