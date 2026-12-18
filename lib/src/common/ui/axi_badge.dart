// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/status_colors.dart';
import 'package:axichat/src/common/ui/squircle_border.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

enum AxiStatusChipTone { info, success, warning, error, neutral }

class AxiStatusChip extends StatelessWidget {
  const AxiStatusChip({
    super.key,
    required this.label,
    this.tone = AxiStatusChipTone.neutral,
    this.maxLines = 1,
    this.style,
    this.prefix,
  });

  final String label;
  final AxiStatusChipTone tone;
  final int? maxLines;
  final TextStyle? style;
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final Color foreground = switch (tone) {
      AxiStatusChipTone.info => colors.info,
      AxiStatusChipTone.success => colors.green,
      AxiStatusChipTone.warning => colors.warning,
      AxiStatusChipTone.error => colors.destructive,
      AxiStatusChipTone.neutral => colors.mutedForeground,
    };
    return Text.rich(
      TextSpan(
        children: [
          if (prefix != null)
            TextSpan(
              text: '$prefix: ',
              style: (style ?? context.textTheme.small).copyWith(
                color: colors.mutedForeground,
              ),
            ),
          TextSpan(text: label),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
      style: (style ?? context.textTheme.small).copyWith(color: foreground),
    );
  }
}

class AxiAccountStatusLabel extends StatelessWidget {
  const AxiAccountStatusLabel({
    super.key,
    required this.address,
    required this.status,
  });

  final String address;
  final Widget status;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.spacing.xs,
      children: [
        Text(address, style: context.textTheme.accountLabel),
        status,
      ],
    );
  }
}

class AxiAccountConnectionDetails extends StatelessWidget {
  const AxiAccountConnectionDetails({
    super.key,
    required this.status,
    required this.guidance,
  });

  final Widget status;
  final String? guidance;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: context.spacing.xs,
        children: [
          status,
          if (guidance case final message?)
            Text(message, style: context.textTheme.supporting),
        ],
      ),
    );
  }
}

@immutable
class AxiCountBadgeMetrics {
  const AxiCountBadgeMetrics({
    required this.count,
    required this.displayText,
    required this.size,
  });

  final int count;
  final String displayText;
  final Size size;

  static AxiCountBadgeMetrics resolve(
    BuildContext context, {
    required int count,
    double? minimumDiameter,
  }) {
    final spacing = context.spacing;
    final displayText = count > 99
        ? context.l10n.commonBadgeOverflowLabel
        : count.toString();
    final textPainter = TextPainter(
      text: TextSpan(text: displayText, style: context.textTheme.countBadge),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final textSize = textPainter.size;
    textPainter.dispose();
    final resolvedMinimumDiameter =
        minimumDiameter ?? (context.sizing.countBadgeMinHeight);
    return AxiCountBadgeMetrics(
      count: count,
      displayText: displayText,
      size: Size(
        math.max(resolvedMinimumDiameter, textSize.width + (spacing.xs * 2)),
        math.max(resolvedMinimumDiameter, textSize.height),
      ),
    );
  }
}

class AxiCountBadge extends StatelessWidget {
  const AxiCountBadge({
    super.key,
    required this.count,
    this.backgroundColor,
    this.borderColor,
    this.textColor,
    this.diameter,
    this.cornerRadius,
    this.metrics,
  }) : assert(metrics == null || diameter == null);

  final int count;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? textColor;
  final double? diameter;
  final double? cornerRadius;
  final AxiCountBadgeMetrics? metrics;

  @override
  Widget build(BuildContext context) {
    assert(metrics == null || metrics!.count == count);
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final resolvedMetrics =
        metrics ??
        AxiCountBadgeMetrics.resolve(
          context,
          count: count,
          minimumDiameter: diameter,
        );
    return Semantics(
      container: true,
      label: count.toString(),
      excludeSemantics: true,
      child: SizedBox(
        width: resolvedMetrics.size.width,
        height: resolvedMetrics.size.height,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: backgroundColor ?? colors.destructive,
            shape: SquircleBorder(
              cornerRadius: cornerRadius ?? context.radii.container,
              side: BorderSide(
                color: borderColor ?? colors.background,
                width: context.borderSide.width,
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: spacing.xs, vertical: 0),
            child: Center(
              child: Text(
                resolvedMetrics.displayText,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: context.textTheme.countBadge.copyWith(
                  color: textColor ?? colors.destructiveForeground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AxiBadge extends StatelessWidget {
  const AxiBadge({
    super.key,
    required this.count,
    this.offset,
    required this.child,
  });

  final int count;
  final Offset? offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child;
    final spacing = context.spacing;
    final resolvedOffset = offset ?? Offset(spacing.s, -spacing.s);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: resolvedOffset.dy,
          right: resolvedOffset.dx,
          child: AxiCountBadge(count: count),
        ),
      ],
    );
  }
}

class AxiBottomNavBadgeIcon extends StatelessWidget {
  const AxiBottomNavBadgeIcon({
    required this.iconData,
    required this.badgeCount,
    super.key,
    this.color,
    required this.iconSize,
    this.badgeKey,
  });

  final IconData iconData;
  final int badgeCount;
  final Color? color;
  final double iconSize;
  final Key? badgeKey;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(iconData, color: color, size: iconSize),
        if (badgeCount > 0)
          PositionedDirectional(
            top: -spacing.s,
            end: -spacing.s,
            child: AxiCountBadge(
              key: badgeKey,
              count: badgeCount,
              diameter: context.sizing.iconButtonIconSize,
            ),
          ),
      ],
    );
  }
}
