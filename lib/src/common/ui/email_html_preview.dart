// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chat/view/timeline/message/email_html_web_view.dart';
import 'package:axichat/src/chat/view/timeline/message/email_image_extension.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart' as html_widget;
import 'package:shadcn_ui/shadcn_ui.dart';

Future<bool> confirmOriginalEmailContent(BuildContext context) async {
  final l10n = context.l10n;
  return await confirm(
        context,
        title: l10n.chatEmailOriginalContentConfirmTitle,
        message: l10n.chatEmailOriginalContentConfirmMessage,
        confirmLabel: l10n.chatEmailViewOriginalButton,
        destructiveConfirm: false,
      ) ==
      true;
}

class AxiEmailHtmlPreview extends StatefulWidget {
  const AxiEmailHtmlPreview({
    super.key,
    required this.html,
    required this.shouldLoadSafeRemoteImages,
    required this.originalContentUnblocked,
    required this.baseFontSize,
    required this.onLinkTap,
    this.viewOriginal = false,
    this.offerOriginal = false,
    this.emptyFallback,
    this.showFrame = true,
    this.originalPlainText,
    this.onRemoteImagesApproved,
    this.onAlwaysLoadImages,
    this.onOriginalContentUnblocked,
  });

  final String html;
  final bool shouldLoadSafeRemoteImages;
  final bool originalContentUnblocked;
  final double baseFontSize;
  final ValueChanged<String> onLinkTap;
  final bool viewOriginal;
  final bool offerOriginal;
  final Widget? emptyFallback;
  final bool showFrame;
  final String? originalPlainText;
  final VoidCallback? onRemoteImagesApproved;
  final Future<bool> Function()? onAlwaysLoadImages;
  final Future<void> Function()? onOriginalContentUnblocked;

  @override
  State<AxiEmailHtmlPreview> createState() => _AxiEmailHtmlPreviewState();
}

class _AxiEmailHtmlPreviewState extends State<AxiEmailHtmlPreview> {
  _EmailHtmlDerivationPhase _derivationPhase =
      _EmailHtmlDerivationPhase.loading;
  late String _normalizedHtmlBody;
  late bool _hasRenderableRemoteImages;
  bool _hasOriginalRemoteImages = false;
  bool _hasBodyContent = false;
  bool _hasSafeBodyContent = false;
  late bool _hasBlockedHtmlContent;
  late bool _hasCidHtmlImages;
  late String _preparedHtmlBodyForFallback;
  int _derivationRequestId = 0;

  @override
  void initState() {
    super.initState();
    _deriveFromHtml();
  }

  @override
  void didUpdateWidget(covariant AxiEmailHtmlPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      _deriveFromHtml();
    }
  }

  void _deriveFromHtml() {
    _derivationRequestId += 1;
    final requestId = _derivationRequestId;
    _normalizedHtmlBody = widget.html.trim();
    _hasOriginalRemoteImages = false;
    if (_normalizedHtmlBody.isEmpty) {
      _derivationPhase = _EmailHtmlDerivationPhase.ready;
      _hasRenderableRemoteImages = false;
      _hasBlockedHtmlContent = false;
      _hasCidHtmlImages = false;
      _preparedHtmlBodyForFallback = '';
      return;
    }
    final cachedDerivation = HtmlContentCodec.cachedEmailDerivations(
      _normalizedHtmlBody,
    );
    if (cachedDerivation != null) {
      _applyDerivation(cachedDerivation);
      return;
    }
    _hasBodyContent = false;
    _hasSafeBodyContent = false;
    _hasRenderableRemoteImages =
        HtmlContentCodec.containsRenderableRemoteImages(_normalizedHtmlBody);
    _hasBlockedHtmlContent = HtmlContentCodec.containsBlockedWebViewContent(
      _normalizedHtmlBody,
    );
    _hasCidHtmlImages = HtmlContentCodec.containsCidImages(_normalizedHtmlBody);
    _preparedHtmlBodyForFallback = '';
    _derivationPhase = _EmailHtmlDerivationPhase.loading;
    unawaited(_deriveFromHtmlAsync(requestId, _normalizedHtmlBody));
  }

  void _applyDerivation(EmailHtmlDerivation derivation) {
    _hasBodyContent = derivation.hasBodyContent;
    _hasSafeBodyContent = derivation.hasSafeBodyContent;
    _derivationPhase = derivation.exceededBudget
        ? _EmailHtmlDerivationPhase.limited
        : _EmailHtmlDerivationPhase.ready;
    _hasRenderableRemoteImages = derivation.containsRemoteImages;
    _hasOriginalRemoteImages = derivation.containsOriginalRemoteImages;
    _hasBlockedHtmlContent = derivation.containsBlockedWebViewContent;
    _hasCidHtmlImages = derivation.containsCidImages;
    _preparedHtmlBodyForFallback = derivation.preparedFlutterHtml;
  }

  Future<void> _deriveFromHtmlAsync(
    int requestId,
    String normalizedHtmlBody,
  ) async {
    try {
      await HtmlContentCodec.precacheEmailDerivations([normalizedHtmlBody]);
    } on FormatException {
      if (mounted && requestId == _derivationRequestId) {
        setState(() => _derivationPhase = _EmailHtmlDerivationPhase.invalid);
      }
      return;
    }
    if (!mounted ||
        requestId != _derivationRequestId ||
        normalizedHtmlBody != _normalizedHtmlBody) {
      return;
    }
    final cachedDerivation = HtmlContentCodec.cachedEmailDerivations(
      normalizedHtmlBody,
    );
    if (cachedDerivation == null) {
      setState(() => _derivationPhase = _EmailHtmlDerivationPhase.failed);
      return;
    }
    setState(() => _applyDerivation(cachedDerivation));
  }

  void _retryDerivation() => setState(_deriveFromHtml);

  @override
  Widget build(BuildContext context) {
    final normalizedHtmlBody = _normalizedHtmlBody;
    if (normalizedHtmlBody.isEmpty ||
        (!_hasBodyContent &&
            _derivationPhase == _EmailHtmlDerivationPhase.ready &&
            widget.emptyFallback != null)) {
      return widget.emptyFallback ?? const SizedBox.shrink();
    }
    final shouldLoadSafeRemoteImages = widget.shouldLoadSafeRemoteImages;
    final onLinkTap = widget.onLinkTap;
    final onRemoteImagesApproved = widget.onRemoteImagesApproved;
    final onOriginalContentUnblocked = widget.onOriginalContentUnblocked;
    final hasBlockedHtmlContent = _hasBlockedHtmlContent;
    final hasCidHtmlImages = _hasCidHtmlImages;
    final emailHtmlContentMode =
        widget.viewOriginal ||
            hasBlockedHtmlContent && widget.originalContentUnblocked
        ? EmailHtmlContentMode.originalPassive
        : EmailHtmlContentMode.safe;
    final isOriginalEmailContent =
        emailHtmlContentMode == EmailHtmlContentMode.originalPassive;
    final hasRemoteImages = isOriginalEmailContent
        ? _hasOriginalRemoteImages
        : _hasRenderableRemoteImages;
    final onAlwaysLoadImages = hasRemoteImages
        ? widget.onAlwaysLoadImages
        : null;
    final hasBlockedRemoteHtmlImages =
        !shouldLoadSafeRemoteImages && hasRemoteImages;
    final allowRemoteImagesInWebView = emailHtmlContentMode.allowsRemoteImages(
      shouldLoadSafeRemoteImages: shouldLoadSafeRemoteImages,
    );
    final preparedHtmlBodyForFallback = _preparedHtmlBodyForFallback;
    final emailHtmlLoadingFallback = _EmailHtmlFallback(
      html: preparedHtmlBodyForFallback,
      phase: _derivationPhase,
      onRetry: _retryDerivation,
      shouldLoadImages: false,
      baseFontSize: widget.baseFontSize,
      onLinkTap: onLinkTap,
    );
    final spacing = context.spacing;
    final originalContentAction =
        (hasBlockedHtmlContent ||
                widget.offerOriginal &&
                    _derivationPhase != _EmailHtmlDerivationPhase.loading) &&
            !widget.viewOriginal
        ? isOriginalEmailContent
              ? EmailOriginalContentAction.active
              : onOriginalContentUnblocked != null
              ? EmailOriginalContentAction.available
              : EmailOriginalContentAction.hidden
        : EmailOriginalContentAction.hidden;
    final showEmailActionRow =
        originalContentAction.isVisible ||
        (hasBlockedRemoteHtmlImages && onRemoteImagesApproved != null) ||
        onAlwaysLoadImages != null;
    final preview = EmailHtmlWebView.embedded(
      html: normalizedHtmlBody,
      allowRemoteImages: allowRemoteImagesInWebView,
      contentMode: emailHtmlContentMode,
      backgroundColor: context.colorScheme.card,
      textColor: context.colorScheme.foreground,
      linkColor: context.colorScheme.foreground,
      baseFontSize: widget.baseFontSize,
      loadingFallback:
          isOriginalEmailContent ||
              _derivationPhase == _EmailHtmlDerivationPhase.invalid
          ? switch (widget.originalPlainText) {
              final text? when text.trim().isNotEmpty => SelectableText(
                text,
                style: context.textTheme.p,
              ),
              _ => null,
            }
          : emailHtmlLoadingFallback,
      simplifyLayout: !widget.viewOriginal,
      minHeight: context.sizing.attachmentPreviewExtent,
      onLinkTap: onLinkTap,
    );
    return Column(
      spacing: spacing.m,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showEmailActionRow)
          EmailActionButtonRow(
            onAlwaysLoadImages: onAlwaysLoadImages,
            onLoadImages: hasBlockedRemoteHtmlImages
                ? onRemoteImagesApproved
                : null,
            originalContentAction: originalContentAction,
            onViewOriginal: onOriginalContentUnblocked,
          ),
        if (hasCidHtmlImages) const _EmailHtmlCidNotice(),
        if (!isOriginalEmailContent &&
            !_hasSafeBodyContent &&
            _derivationPhase == _EmailHtmlDerivationPhase.ready &&
            widget.emptyFallback != null)
          widget.emptyFallback!
        else if (!widget.showFrame)
          preview
        else
          DecoratedBox(
            decoration: ShapeDecoration(
              color: context.colorScheme.card,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(context.radii.squircle),
                side: context.borderSide,
              ),
            ),
            child: Padding(padding: EdgeInsets.all(spacing.s), child: preview),
          ),
      ],
    );
  }
}

class _EmailHtmlFallback extends StatelessWidget {
  const _EmailHtmlFallback({
    required this.html,
    required this.phase,
    required this.onRetry,
    required this.shouldLoadImages,
    required this.baseFontSize,
    required this.onLinkTap,
  });

  final String html;
  final _EmailHtmlDerivationPhase phase;
  final VoidCallback onRetry;
  final bool shouldLoadImages;
  final double baseFontSize;
  final ValueChanged<String> onLinkTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase != _EmailHtmlDerivationPhase.ready)
          Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (phase == _EmailHtmlDerivationPhase.loading)
                  const AxiProgressIndicator(),
                Text(switch (phase) {
                  _EmailHtmlDerivationPhase.loading =>
                    context.l10n.emailHtmlPreparing,
                  _EmailHtmlDerivationPhase.invalid ||
                  _EmailHtmlDerivationPhase.failed =>
                    context.l10n.emailHtmlPreparationFailed,
                  _EmailHtmlDerivationPhase.limited =>
                    context.l10n.emailHtmlBudgetExceeded,
                  _EmailHtmlDerivationPhase.ready => '',
                }, style: context.textTheme.muted),
                if (phase == _EmailHtmlDerivationPhase.failed)
                  AxiButton.ghost(
                    onPressed: onRetry,
                    child: Text(context.l10n.commonRetry),
                  ),
              ],
            ),
          ),
        if (html.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: double.infinity,
              child: html_widget.Html(
                data: html,
                shrinkWrap: false,
                extensions: createEmailHtmlExtensions(
                  shouldLoadImages: shouldLoadImages,
                ),
                style: createEmailHtmlStyles(
                  fallbackFontSize: baseFontSize,
                  textColor: context.colorScheme.foreground,
                  linkColor: context.colorScheme.foreground,
                ),
                onLinkTap: (url, _, _) {
                  if (url == null) {
                    return;
                  }
                  onLinkTap(url);
                },
              ),
            ),
          ),
      ],
    );
  }
}

enum _EmailHtmlDerivationPhase { loading, ready, limited, failed, invalid }

class _EmailHtmlCidNotice extends StatelessWidget {
  const _EmailHtmlCidNotice();

  @override
  Widget build(BuildContext context) {
    return _EmailHtmlStatusNotice(
      iconData: LucideIcons.imageOff,
      label: context.l10n.chatEmailInlineImagesUnsupportedLabel,
    );
  }
}

class EmailHtmlBudgetNotice extends StatelessWidget {
  const EmailHtmlBudgetNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        context.l10n.emailHtmlBudgetExceeded,
        style: context.textTheme.muted,
      ),
    );
  }
}

class _EmailHtmlStatusNotice extends StatelessWidget {
  const _EmailHtmlStatusNotice({required this.iconData, required this.label});

  final IconData iconData;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: context.spacing.xs,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          iconData,
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.mutedForeground,
        ),
        Text(
          label,
          style: context.textTheme.muted,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
