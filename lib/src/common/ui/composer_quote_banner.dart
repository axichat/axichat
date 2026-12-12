// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ComposerQuoteBanner extends StatelessWidget {
  const ComposerQuoteBanner({
    super.key,
    required this.previewText,
    required this.onClear,
    this.senderLabel,
    this.isSelf = false,
    this.enabled = true,
    this.onReturnToSource,
  }) : _editSource = false;

  const ComposerQuoteBanner.editSource({
    super.key,
    required this.previewText,
    required this.onClear,
    required this.onReturnToSource,
  }) : _editSource = true,
       enabled = true,
       senderLabel = null,
       isSelf = false;

  final bool _editSource;
  final Future<bool> Function()? onReturnToSource;

  final String previewText;
  final String? senderLabel;
  final bool isSelf;
  final bool enabled;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    final baseStyle = textTheme.p;
    final senderStyle = baseStyle.copyWith(
      color: colors.mutedForeground,
      fontWeight: FontWeight.w600,
    );
    final normalizedSenderLabel = senderLabel?.trim();
    final hasSenderLabel =
        normalizedSenderLabel != null && normalizedSenderLabel.isNotEmpty;
    final preview = _editSource
        ? Row(
            children: [
              Icon(
                LucideIcons.pencil,
                size: context.sizing.menuItemIconSize,
                color: colors.mutedForeground,
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  previewText,
                  style: textTheme.supporting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          )
        : context.designMode.isRefined
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: context.l10n.chatReplyingToComposer,
                      style: textTheme.supporting,
                    ),
                    if (hasSenderLabel)
                      TextSpan(
                        text: ' $normalizedSenderLabel',
                        style: textTheme.fieldLabel,
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: spacing.xs),
              Text(
                previewText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.supporting,
              ),
            ],
          )
        : hasSenderLabel
        ? ReplyingToPreviewText(
            senderLabel: normalizedSenderLabel,
            quoteText: previewText,
            alignRight: isSelf,
            textAlign: isSelf ? TextAlign.end : TextAlign.start,
            replyPrefix: context.l10n.chatReplyingToComposer,
            baseStyleOverride: baseStyle,
            prefixStyleOverride: textTheme.sectionLabelLg,
            senderStyleOverride: senderStyle,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.chatReplyingToComposer,
                style: textTheme.sectionLabelLg,
              ),
              SizedBox(height: spacing.xxs),
              Text(
                previewText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: baseStyle.copyWith(color: colors.mutedForeground),
              ),
            ],
          );
    final dismissLabel = _editSource
        ? context.l10n.commonHide
        : context.l10n.chatCancelReply;
    return _ComposerQuoteBannerSurface(
      child: Row(
        children: [
          Expanded(
            child: AxiSelectionArea(
              child: onReturnToSource == null
                  ? preview
                  : _ComposerSourceLink(
                      onReturn: onReturnToSource!,
                      child: preview,
                    ),
            ),
          ),
          SizedBox(width: spacing.s),
          AxiIconButton.ghost(
            iconData: LucideIcons.x,
            tooltip: dismissLabel,
            semanticLabel: dismissLabel,
            onPressed: enabled ? onClear : null,
            color: colors.mutedForeground,
            backgroundColor: Colors.transparent,
            iconSize: context.sizing.inputSuffixIconSize,
            buttonSize: context.sizing.compactControlSize,
            tapTargetSize: context.sizing.compactControlTapTarget,
          ),
        ],
      ),
    );
  }
}

class _ComposerSourceLink extends StatefulWidget {
  const _ComposerSourceLink({required this.onReturn, required this.child});

  final Future<bool> Function() onReturn;
  final Widget child;

  @override
  State<_ComposerSourceLink> createState() => _ComposerSourceLinkState();
}

class _ComposerSourceLinkState extends State<_ComposerSourceLink> {
  bool _returning = false;

  Future<void> _open() async {
    if (_returning) return;
    setState(() => _returning = true);
    try {
      await widget.onReturn();
    } finally {
      if (mounted) setState(() => _returning = false);
    }
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l10n.chatHistoryReturnToMessage,
    excludeFromSemantics: true,
    child: Semantics(
      hint: context.l10n.chatHistoryReturnToMessage,
      child: AxiListButton(
        padding: EdgeInsets.zero,
        onPressed: _returning ? null : _open,
        busy: _returning,
        child: widget.child,
      ),
    ),
  );
}

class ReplyingToPreviewText extends StatelessWidget {
  const ReplyingToPreviewText({
    super.key,
    this.senderLabel,
    required this.quoteText,
    required this.alignRight,
    this.textAlign,
    this.replyPrefix,
    this.baseStyleOverride,
    this.prefixStyleOverride,
    this.senderStyleOverride,
    this.expandable = false,
  });

  final String? senderLabel;
  final String quoteText;
  final bool alignRight;
  final TextAlign? textAlign;
  final String? replyPrefix;
  final TextStyle? baseStyleOverride;
  final TextStyle? prefixStyleOverride;
  final TextStyle? senderStyleOverride;
  final bool expandable;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final baseStyle = baseStyleOverride ?? context.textTheme.small;
    final mutedStyle = baseStyle.copyWith(color: colors.mutedForeground);
    final prefixStyle = prefixStyleOverride ?? context.textTheme.sectionLabelM;
    final senderStyle =
        senderStyleOverride ?? mutedStyle.copyWith(fontWeight: FontWeight.w600);
    final alignment =
        textAlign ?? (alignRight ? TextAlign.end : TextAlign.start);
    final heading = TextSpan(
      children: [
        TextSpan(
          text: replyPrefix ?? context.l10n.chatReplyingTo,
          style: prefixStyle,
        ),
        if (senderLabel?.trim() case final sender? when sender.isNotEmpty)
          TextSpan(text: ' $sender', style: senderStyle),
      ],
    );
    final preview = TextSpan(
      children: [
        heading,
        TextSpan(
          text: ' "${quoteText.replaceAll(RegExp(r'\s+'), ' ').trim()}"',
          style: baseStyle,
        ),
      ],
    );
    final compact = Text.rich(
      preview,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textAlign: alignment,
    );
    if (!expandable) return compact;
    return _ExpandableReplyPreview(
      heading: heading,
      preview: preview,
      compact: compact,
      quoteText: quoteText,
      quoteStyle: baseStyle,
      textAlign: alignment,
      alignRight: alignRight,
    );
  }
}

class _ExpandableReplyPreview extends StatefulWidget {
  const _ExpandableReplyPreview({
    required this.heading,
    required this.preview,
    required this.compact,
    required this.quoteText,
    required this.quoteStyle,
    required this.textAlign,
    required this.alignRight,
  });

  final TextSpan heading;
  final TextSpan preview;
  final Widget compact;
  final String quoteText;
  final TextStyle quoteStyle;
  final TextAlign textAlign;
  final bool alignRight;

  @override
  State<_ExpandableReplyPreview> createState() =>
      _ExpandableReplyPreviewState();
}

class _ExpandableReplyPreviewState extends State<_ExpandableReplyPreview> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            style: DefaultTextStyle.of(context).style,
            children: [widget.preview],
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        if (!overflows && !widget.quoteText.contains('\n') && !_expanded) {
          return widget.compact;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: widget.alignRight
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            _expanded
                ? Text.rich(widget.heading, textAlign: widget.textAlign)
                : widget.compact,
            ChatInlineAction(
              label: _expanded
                  ? context.l10n.chatEmailCollapseQuoted
                  : context.l10n.chatEmailExpandQuoted,
              size: AxiButtonSize.sm,
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
            if (_expanded)
              Text(
                widget.quoteText,
                style: widget.quoteStyle,
                textAlign: widget.textAlign,
              ),
          ],
        );
      },
    );
  }
}

class _ComposerQuoteBannerSurface extends StatelessWidget {
  const _ComposerQuoteBannerSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    return SizedBox(
      width: double.infinity,
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        bottom: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.card,
            border: Border(top: context.borderSide),
          ),
          child: Padding(
            padding: context.designMode.isRefined
                ? EdgeInsets.symmetric(
                    horizontal: spacing.m,
                    vertical: spacing.s,
                  )
                : EdgeInsets.all(spacing.m),
            child: child,
          ),
        ),
      ),
    );
  }
}
