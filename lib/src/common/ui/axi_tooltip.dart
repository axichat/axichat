// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:material_ui/material_ui.dart';

class AxiTooltip extends StatelessWidget {
  const AxiTooltip({
    super.key,
    required this.builder,
    required this.child,
    this.triggerMode,
  });

  final WidgetBuilder builder;
  final Widget child;
  final TooltipTriggerMode? triggerMode;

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
    return Tooltip(
      triggerMode: triggerMode,
      richMessage: hasPlainText ? null : _richSpan(content, textStyle),
      message: hasPlainText ? plainText : null,
      preferBelow: true,
      verticalOffset: verticalOffset,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.popover,
        borderRadius: radius,
        border: Border.all(color: colors.border),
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
