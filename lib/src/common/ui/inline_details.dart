// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/dynamic_inline_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

const TextSpan _emptyDetailsText = TextSpan(text: '');

class ChatInlineAction extends StatelessWidget {
  const ChatInlineAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.foregroundColor,
    this.size = AxiButtonSize.regular,
    this.leading,
    this.loading = false,
  });

  final String label;
  final VoidCallback onPressed;
  final Color? foregroundColor;
  final AxiButtonSize size;
  final Widget? leading;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: loading
          ? const {}
          : {
              const SingleActivator(LogicalKeyboardKey.enter): onPressed,
              const SingleActivator(LogicalKeyboardKey.space): onPressed,
            },
      child: AxiButton.link(
        size: size,
        leading: leading,
        loading: loading,
        padding: EdgeInsetsDirectional.only(
          top: context.spacing.s,
          end: context.spacing.m,
          bottom: context.spacing.s,
        ),
        foregroundColor: foregroundColor,
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

class ChatInlineDetails extends StatelessWidget {
  const ChatInlineDetails({
    super.key,
    required this.details,
    this.detailActions = const <int, DynamicInlineDetailAction>{},
    this.detailOpticalOffsetFactors = const <int, double>{},
  });

  final List<InlineSpan> details;
  final Map<int, DynamicInlineDetailAction> detailActions;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  Widget build(BuildContext context) {
    if (details.isEmpty) {
      return const SizedBox.shrink();
    }
    return DynamicInlineText(
      text: _emptyDetailsText,
      details: details,
      detailActions: detailActions,
      detailOpticalOffsetFactors: detailOpticalOffsetFactors,
    );
  }
}

class ChatMessageFooterColumn extends StatelessWidget {
  const ChatMessageFooterColumn({
    super.key,
    required this.children,
    required this.spacing,
    this.footer,
  });

  final List<Widget> children;
  final double spacing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      spacing: spacing,
      children: footer == null || children.isEmpty
          ? children
          : [
              ...children.take(children.length - 1),
              Wrap(
                spacing: context.spacing.s,
                runSpacing: context.spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [children.last, footer!],
              ),
            ],
    );
  }
}
