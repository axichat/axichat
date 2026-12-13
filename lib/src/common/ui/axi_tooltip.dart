// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:material_ui/material_ui.dart';

class AxiTooltip extends StatelessWidget {
  const AxiTooltip({
    super.key,
    required this.builder,
    required this.child,
    this.triggerMode,
    this.preferTrailing = false,
  });

  final WidgetBuilder builder;
  final Widget child;
  final TooltipTriggerMode? triggerMode;
  final bool preferTrailing;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets padding = EdgeInsets.symmetric(
      horizontal: context.spacing.s,
      vertical: context.spacing.xs,
    );
    final double verticalOffset =
        (context.sizing.iconButtonTapTarget / 2) + context.spacing.xxs;
    final content = builder(context);
    final colors = context.colorScheme;
    final radius = context.radius;
    final textStyle = content is Text && content.style != null
        ? content.style!
        : context.textTheme.muted;
    final plainText = _plainText(content);
    final bool hasPlainText = plainText != null;
    final spacing = context.spacing;
    final direction = Directionality.of(context);
    return Tooltip(
      positionDelegate: preferTrailing
          ? (position) {
              final tip = position.tooltipSize;
              final overlay = position.overlaySize;
              final offset = position.targetSize.width / 2 + spacing.m;
              final left = direction == TextDirection.ltr
                  ? position.target.dx + offset
                  : position.target.dx - offset - tip.width;
              return Offset(
                left.clamp(0.0, math.max(0.0, overlay.width - tip.width)),
                (position.target.dy - tip.height / 2).clamp(
                  0.0,
                  math.max(0.0, overlay.height - tip.height),
                ),
              );
            }
          : null,
      triggerMode: triggerMode,
      richMessage: hasPlainText ? null : _richSpan(content, textStyle),
      message: hasPlainText ? plainText : null,
      preferBelow: true,
      verticalOffset: verticalOffset,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.popover,
        borderRadius: radius,
        border: Border.fromBorderSide(context.borderSide),
      ),
      textStyle: textStyle,
      child: child,
    );
  }

  InlineSpan _richSpan(Widget content, TextStyle fallbackStyle) {
    if (content is Text) {
      if (content.textSpan != null) {
        return content.textSpan!;
      }
      return TextSpan(
        text: content.data ?? '',
        style: content.style ?? fallbackStyle,
      );
    }
    if (content is RichText) {
      return content.text;
    }
    return WidgetSpan(child: content);
  }

  String? _plainText(Widget content) {
    if (content is Text) {
      return content.data ?? content.textSpan?.toPlainText();
    }
    if (content is RichText) {
      return content.text.toPlainText();
    }
    return null;
  }
}
