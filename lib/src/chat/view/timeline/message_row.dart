// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

class _MessageSenderLabel extends StatelessWidget {
  const _MessageSenderLabel({
    required this.user,
    required this.isSelf,
    required this.alignRight,
    required this.selfLabel,
    required this.leftInset,
  });

  final ChatUser user;
  final bool isSelf;
  final bool alignRight;
  final String selfLabel;
  final double leftInset;

  @override
  Widget build(BuildContext context) {
    final String trimmedSelfLabel = selfLabel.trim();
    final UnicodeSanitizedText displayName = sanitizeUnicodeControls(
      user.getFullName().trim(),
    );
    final UnicodeSanitizedText address = sanitizeUnicodeControls(
      user.id.trim(),
    );
    final String safeDisplayName = displayName.value.trim();
    final String safeAddress = address.value.trim();
    if (isSelf) {
      if (trimmedSelfLabel.isEmpty) {
        return const SizedBox.shrink();
      }
      return _SenderLabelBlock(
        primaryLabel: trimmedSelfLabel,
        secondaryLabel: null,
        alignRight: alignRight,
        leftInset: leftInset,
      );
    }
    if (safeDisplayName.isEmpty && safeAddress.isEmpty) {
      return const SizedBox.shrink();
    }
    final String primaryLabel = safeDisplayName.isNotEmpty
        ? safeDisplayName
        : safeAddress;
    return _SenderLabelBlock(
      primaryLabel: primaryLabel,
      secondaryLabel: null,
      alignRight: alignRight,
      leftInset: leftInset,
    );
  }
}

class _SenderLabelBlock extends StatelessWidget {
  const _SenderLabelBlock({
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.alignRight,
    required this.leftInset,
  });

  final String primaryLabel;
  final String? secondaryLabel;
  final bool alignRight;
  final double leftInset;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final textAlign = alignRight ? TextAlign.right : TextAlign.left;
    final crossAxis = alignRight
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final secondaryLabel = this.secondaryLabel?.trim();
    final trimmedPrimaryLabel = primaryLabel.trim();
    if (trimmedPrimaryLabel.isEmpty &&
        (secondaryLabel == null || secondaryLabel.isEmpty)) {
      return const SizedBox.shrink();
    }
    final primaryStyle = context.designMode.isRefined
        ? context.textTheme.fieldLabel
        : context.textTheme.small.copyWith(
            color: colors.mutedForeground,
            fontWeight: FontWeight.w600,
          );
    final secondaryStyle = context.textTheme.muted.copyWith(
      color: colors.mutedForeground,
    );
    final labelChildren = <Widget>[
      if (trimmedPrimaryLabel.isNotEmpty)
        Text(trimmedPrimaryLabel, style: primaryStyle, textAlign: textAlign),
      if (secondaryLabel != null && secondaryLabel.isNotEmpty)
        Text(secondaryLabel, style: secondaryStyle, textAlign: textAlign),
    ];
    return Padding(
      padding: EdgeInsets.only(top: 0, bottom: spacing.xs, left: leftInset),
      child: Column(
        spacing: spacing.xxs,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: crossAxis,
        textDirection:
            context.watch<SettingsCubit>().state.messageAlignment ==
                MessageAlignment.left
            ? TextDirection.ltr
            : null,
        children: labelChildren,
      ),
    );
  }
}

class _ChatTimelineMessageRowView extends StatelessWidget {
  const _ChatTimelineMessageRowView({
    required this.hasBubbleText,
    required this.messageId,
    required this.rowKey,
    required this.readOnly,
    required this.alignRight,
    required this.isSingleSelection,
    required this.messageRowMaxWidth,
    required this.bubblePreviewWidth,
    required this.replyPreviewMaxWidth,
    required this.outerPadding,
    required this.bubble,
    required this.senderLabel,
    required this.forwardedPreview,
    required this.quotedPreview,
    required this.attachmentsAligned,
    required this.extrasAligned,
    required this.showExtras,
    required this.bubbleRegionRegistry,
    required this.bubbleTopAnchorRegistry,
    required this.selectionTapRegionGroup,
    required this.animate,
    required this.onBubbleTap,
    required this.contextMenuActions,
    required this.onBubbleSizeChanged,
    required this.onBubbleLayoutAnimationEnd,
    this.onTapOutside,
  });

  final bool hasBubbleText;
  final String messageId;
  final Key? rowKey;
  final bool readOnly;
  final bool alignRight;
  final bool isSingleSelection;
  final double messageRowMaxWidth;
  final double bubblePreviewWidth;
  final double replyPreviewMaxWidth;
  final EdgeInsetsGeometry outerPadding;
  final Widget bubble;
  final Widget? senderLabel;
  final Widget? forwardedPreview;
  final Widget? quotedPreview;
  final Widget attachmentsAligned;
  final Widget extrasAligned;
  final bool showExtras;
  final _BubbleRegionRegistry bubbleRegionRegistry;
  final _BubbleRegionRegistry bubbleTopAnchorRegistry;
  final Object selectionTapRegionGroup;
  final bool animate;
  final VoidCallback? onBubbleTap;
  final List<AxiMenuAction> contextMenuActions;
  final ValueChanged<Size> onBubbleSizeChanged;
  final VoidCallback onBubbleLayoutAnimationEnd;
  final TapRegionCallback? onTapOutside;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final layoutDirection =
        context.watch<SettingsCubit>().state.messageAlignment ==
            MessageAlignment.left
        ? TextDirection.ltr
        : null;
    final messageColumnAlignment = alignRight
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final interactiveBubble = MouseRegion(
      cursor: readOnly ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onBubbleTap,
        child: bubble,
      ),
    );
    final selectableBubble = _MessageTextSelectionArea(
      contextMenuActions: contextMenuActions,
      child: interactiveBubble,
    );
    final bubbleStack = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [selectableBubble],
    );
    final measuredBubbleStack = isSingleSelection
        ? _SizeReportingWidget(
            onSizeChange: onBubbleSizeChanged,
            child: bubbleStack,
          )
        : bubbleStack;
    final bubbleWithSlack = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: bubblePreviewWidth),
      child: measuredBubbleStack,
    );
    final bubbleStackWithReply = _ReplyPreviewBubbleColumn(
      forwardedPreview: forwardedPreview,
      quotedPreview: quotedPreview,
      senderLabel: senderLabel,
      bubble: hasBubbleText
          ? _MessageBubbleRegion(
              messageId: messageId,
              registry: bubbleRegionRegistry,
              child: bubbleWithSlack,
            )
          : bubbleWithSlack,
      previewMaxWidth: replyPreviewMaxWidth,
      spacing: spacing.s,
      previewSpacing: spacing.xxs,
      alignRight: alignRight,
    );
    final animatedBubbleStackWithReply = AxiAnimatedSize(
      duration: _bubbleFocusDuration,
      reverseDuration: _bubbleFocusDuration,
      curve: _bubbleFocusCurve,
      alignment: alignRight ? Alignment.topRight : Alignment.topLeft,
      clipBehavior: Clip.none,
      onEnd: onBubbleLayoutAnimationEnd,
      child: bubbleStackWithReply,
    );
    final stableMessageContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: messageColumnAlignment,
      textDirection: layoutDirection,
      children: [
        _MessageBubbleTopAnchor(
          messageId: messageId,
          registry: bubbleTopAnchorRegistry,
        ),
        animatedBubbleStackWithReply,
        if (showExtras) extrasAligned,
      ],
    );
    final messageBody = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: messageColumnAlignment,
      textDirection: layoutDirection,
      children: [stableMessageContent, attachmentsAligned],
    );
    final messageArrival = _MessageArrivalAnimator(
      key: ValueKey<String>('arrival-$messageId'),
      animate: animate,
      alignRight: alignRight,
      child: hasBubbleText
          ? messageBody
          : _MessageBubbleRegion(
              messageId: messageId,
              registry: bubbleRegionRegistry,
              child: messageBody,
            ),
    );
    final selectionRegion = TapRegion(
      groupId: selectionTapRegionGroup,
      onTapOutside: onTapOutside,
      child: messageArrival,
    );
    final alignedMessage = SizedBox(
      width: messageRowMaxWidth,
      child: Align(
        alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
        child: selectionRegion,
      ),
    );
    return KeyedSubtree(
      key: rowKey,
      child: Padding(padding: outerPadding, child: alignedMessage),
    );
  }
}

class _MessageTextSelectionArea extends StatefulWidget {
  const _MessageTextSelectionArea({
    required this.child,
    required this.contextMenuActions,
  });

  final Widget child;
  final List<AxiMenuAction> contextMenuActions;

  @override
  State<_MessageTextSelectionArea> createState() =>
      _MessageTextSelectionAreaState();
}

class _MessageTextSelectionAreaState extends State<_MessageTextSelectionArea> {
  final AxiPopoverController _menuController = AxiPopoverController();
  SelectedContent? _selectedContent;

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  void _handleSelectionChanged(SelectedContent? selectedContent) {
    setState(() => _selectedContent = selectedContent);
  }

  @override
  Widget build(BuildContext context) {
    return AxiActionContextMenuRegion(
      controller: _menuController,
      actions: widget.contextMenuActions,
      secondaryTapEnabled:
          _selectedContent == null || _selectedContent!.plainText.isEmpty,
      longPressEnabled: false,
      child: AxiSelectionArea(
        onSelectionChanged: _handleSelectionChanged,
        contextMenuBuilder: (context, selectableRegionState) =>
            _menuController.isOpen
            ? const SizedBox.shrink()
            : AdaptiveTextSelectionToolbar.selectableRegion(
                selectableRegionState: selectableRegionState,
              ),
        child: widget.child,
      ),
    );
  }
}

class _ChatTimelineBubbleView extends StatelessWidget {
  const _ChatTimelineBubbleView({
    required this.alignRight,
    required this.isSelected,
    required this.showBubbleSurface,
    required this.bubbleSurfaceColor,
    required this.bubbleSurfaceBorder,
    required this.bubbleBorderRadius,
    required this.bubbleShadows,
    required this.cornerClearance,
    required this.body,
    required this.textConstraints,
    this.reactionOverlay,
    this.reactionStyle,
    this.recipientOverlay,
    this.recipientStyle,
    this.recipientAnchor = ChatBubbleCutoutAnchor.bottom,
    this.avatarOverlay,
    this.avatarStyle,
    this.avatarAnchor = ChatBubbleCutoutAnchor.left,
    this.selectionOverlay,
    this.selectionStyle,
  });

  final bool alignRight;
  final bool isSelected;
  final bool showBubbleSurface;
  final Color bubbleSurfaceColor;
  final Color bubbleSurfaceBorder;
  final BorderRadius bubbleBorderRadius;
  final List<BoxShadow> bubbleShadows;
  final double cornerClearance;
  final Widget body;
  final BoxConstraints textConstraints;
  final Widget? reactionOverlay;
  final CutoutStyle? reactionStyle;
  final Widget? recipientOverlay;
  final CutoutStyle? recipientStyle;
  final ChatBubbleCutoutAnchor recipientAnchor;
  final Widget? avatarOverlay;
  final CutoutStyle? avatarStyle;
  final ChatBubbleCutoutAnchor avatarAnchor;
  final Widget? selectionOverlay;
  final CutoutStyle? selectionStyle;

  @override
  Widget build(BuildContext context) {
    final bubbleHighlightColor = context.colorScheme.primary;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: isSelected ? 1.0 : 0.0),
      duration: _bubbleFocusDuration,
      curve: _bubbleFocusCurve,
      child: body,
      builder: (context, shadowValue, child) {
        return ConstrainedBox(
          constraints: textConstraints,
          child: ChatBubbleSurface(
            alignRight: alignRight,
            backgroundColor: bubbleSurfaceColor,
            borderColor:
                showBubbleSurface &&
                    _ChatHistoryFocusScope.highlightedOf(context)
                ? bubbleSurfaceColor == context.colorScheme.primary
                      ? context.colorScheme.primaryForeground
                      : context.colorScheme.ring
                : bubbleSurfaceBorder,
            borderRadius: bubbleBorderRadius,
            shadowOpacity: showBubbleSurface ? shadowValue : 0.0,
            shadows: bubbleShadows.isNotEmpty
                ? bubbleShadows
                : _selectedBubbleShadows(bubbleHighlightColor),
            bubbleWidthFraction: 1.0,
            cornerClearance: cornerClearance,
            body: child!,
            reactionOverlay: reactionOverlay,
            reactionStyle: reactionStyle,
            recipientOverlay: recipientOverlay,
            recipientStyle: recipientStyle,
            recipientAnchor: recipientAnchor,
            avatarOverlay: avatarOverlay,
            avatarStyle: avatarStyle,
            avatarAnchor: avatarAnchor,
            selectionOverlay: selectionOverlay,
            selectionStyle: selectionStyle,
            selectionFollowsAlignmentEdge: false,
          ),
        );
      },
    );
  }
}

class _ChatTimelineMessageSelectionExtras extends StatelessWidget {
  const _ChatTimelineMessageSelectionExtras({
    required this.messageId,
    required this.alignRight,
    required this.isSingleSelection,
    required this.actionBar,
    required this.reactionManager,
    required this.bubbleTopAnchorRegistry,
    required this.availableWidth,
    required this.selectionExtrasPreferredMaxWidth,
    required this.bubbleMaxWidthForLayout,
    required this.messageRowMaxWidth,
    required this.measuredBubbleWidth,
    required this.attachmentPadding,
    required this.bubbleBottomCutoutPadding,
  });

  final String messageId;
  final bool alignRight;
  final bool isSingleSelection;
  final Widget actionBar;
  final Widget? reactionManager;
  final _BubbleRegionRegistry bubbleTopAnchorRegistry;
  final double availableWidth;
  final double selectionExtrasPreferredMaxWidth;
  final double bubbleMaxWidthForLayout;
  final double messageRowMaxWidth;
  final double? measuredBubbleWidth;
  final EdgeInsets attachmentPadding;
  final double bubbleBottomCutoutPadding;

  @override
  Widget build(BuildContext context) {
    final clampedMeasuredBubbleWidth = measuredBubbleWidth
        ?.clamp(0.0, bubbleMaxWidthForLayout)
        .toDouble();
    final bubbleIsVisuallyFullWidth =
        isSingleSelection &&
        clampedMeasuredBubbleWidth != null &&
        clampedMeasuredBubbleWidth >=
            bubbleMaxWidthForLayout - context.borderSide.width;
    final legacySelectionExtrasMaxWidth = math.min(
      availableWidth,
      selectionExtrasPreferredMaxWidth,
    );
    final selectionExtrasMaxWidth = math
        .max(
          legacySelectionExtrasMaxWidth,
          bubbleIsVisuallyFullWidth ? bubbleMaxWidthForLayout : 0.0,
        )
        .clamp(0.0, messageRowMaxWidth)
        .toDouble();
    const actionWrapRows = 2;
    final actionWrapSpacing = MediaQuery.of(
      context,
    ).textScaler.scale(context.spacing.s);
    final actionWrapHeight =
        (actionWrapRows * context.sizing.buttonHeightRegular) +
        ((actionWrapRows - 1) * actionWrapSpacing);
    final selectionExtrasChild = Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
      child: SizedBox(
        width: selectionExtrasMaxWidth,
        child: Padding(
          padding: attachmentPadding.copyWith(
            top: attachmentPadding.top + bubbleBottomCutoutPadding,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Align(
                alignment: alignRight
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: actionBar,
              ),
              _MessageActionWrapBottomAnchor(
                messageId: messageId,
                registry: bubbleTopAnchorRegistry,
                actionWrapHeight: actionWrapHeight,
              ),
              if (reactionManager != null) const SizedBox(height: 20),
              ?reactionManager,
            ],
          ),
        ),
      ),
    );
    final selectionExtras = IgnorePointer(
      ignoring: !isSingleSelection,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: isSingleSelection ? 1.0 : 0.0),
        duration: _bubbleFocusDuration,
        curve: _bubbleFocusCurve,
        builder: (context, value, child) {
          return ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: value,
              child: Opacity(opacity: value, child: child),
            ),
          );
        },
        child: selectionExtrasChild,
      ),
    );
    return AxiAnimatedSize(
      duration: _bubbleFocusDuration,
      reverseDuration: _bubbleFocusDuration,
      curve: _bubbleFocusCurve,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: selectionExtras,
    );
  }
}

class _MeetingTimelineFooter extends StatelessWidget {
  const _MeetingTimelineFooter({
    required this.email,
    required this.details,
    required this.detailOpticalOffsetFactors,
  });

  final ChatTimelineMeetingEmail email;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AxiListButton(
          onPressed: () async {
            final body = context.read<ChatBloc>().readOriginalMeetingEmail(
              email.source,
              email.messages,
            );
            await showAdaptiveBottomSheet<void>(
              context: context,
              useRootNavigator: true,
              isScrollControlled: true,
              builder: (_) => _MeetingOriginalEmailSheet(body: body),
            );
          },
          trailing: Icon(
            Icons.chevron_right,
            size: context.sizing.menuItemIconSize,
          ),
          child: Text(context.l10n.meetingViewOriginalEmail),
        ),
        if (details.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ChatInlineDetails(
              details: details,
              detailOpticalOffsetFactors: detailOpticalOffsetFactors,
            ),
          ),
      ],
    );
  }
}

class _MeetingOriginalEmailSheet extends StatelessWidget {
  const _MeetingOriginalEmailSheet({required this.body});

  final Future<DeltaMessageRfc822Body?> body;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight:
          MediaQuery.sizeOf(context).height *
          context.sizing.dialogMaxHeightFraction,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AxiModalHeader(
          title: Text(context.l10n.meetingOriginalEmailTitle),
          onClose: () => Navigator.of(context).pop(),
        ),
        SizedBox(height: context.spacing.m),
        Expanded(
          child: FutureBuilder<DeltaMessageRfc822Body?>(
            future: body,
            builder: (context, snapshot) {
              if (snapshot.connectionState !=
                  flutter_widgets.ConnectionState.done) {
                return const Center(child: AxiProgressIndicator());
              }
              final body = snapshot.data;
              if (body == null) {
                return Center(
                  child: Text(
                    snapshot.hasError
                        ? context.l10n.emailHtmlPreparationFailed
                        : context.l10n.emailReaderContentUnavailable,
                    textAlign: TextAlign.center,
                    style: context.textTheme.supporting,
                  ),
                );
              }
              final text = body.plainText;
              final plainBody = text == null || text.isEmpty
                  ? null
                  : SelectableText(text, style: context.textTheme.p);
              final html = body.htmlBody;
              return SingleChildScrollView(
                child: html?.trim().isNotEmpty == true
                    ? EmailHtmlWebView.embedded(
                        html: html!,
                        allowRemoteImages: false,
                        contentMode: EmailHtmlContentMode.originalPassive,
                        backgroundColor: context.colorScheme.card,
                        textColor: context.colorScheme.foreground,
                        linkColor: context.colorScheme.foreground,
                        baseFontSize: context.textTheme.p.fontSize!,
                        minHeight: context.sizing.attachmentPreviewExtent,
                        onLinkTap: (url) => openAxiLink(context, link: url),
                        loadingFallback: plainBody,
                      )
                    : plainBody ??
                          Text(
                            context.l10n.emailSendConfirmEmptyBody,
                            style: context.textTheme.supporting,
                          ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _ChatTimelineMessageExtrasView extends StatelessWidget {
  const _ChatTimelineMessageExtrasView({
    required this.alignRight,
    required this.isSelected,
    required this.bubbleBottomCutoutPadding,
    required this.bubbleContentKey,
    required this.bubbleExtraChildren,
    required this.bubbleExtraConstraints,
    required this.extraShadows,
    this.onTap,
  });

  final bool alignRight;
  final bool isSelected;
  final double bubbleBottomCutoutPadding;
  final Object bubbleContentKey;
  final List<Widget> bubbleExtraChildren;
  final BoxConstraints bubbleExtraConstraints;
  final List<BoxShadow> extraShadows;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: isSelected ? 1.0 : 0.0),
      duration: _bubbleFocusDuration,
      curve: _bubbleFocusCurve,
      builder: (context, shadowValue, child) {
        final extras = bubbleBottomCutoutPadding > 0
            ? <Widget>[
                _MessageExtraGap(
                  key: ValueKey<String>('$bubbleContentKey-extra-cutout-gap'),
                  height: bubbleBottomCutoutPadding,
                ),
                ...bubbleExtraChildren,
              ]
            : bubbleExtraChildren;
        return ConstrainedBox(
          constraints: bubbleExtraConstraints,
          child: _MessageExtrasColumn(
            shadowValue: shadowValue,
            shadows: extraShadows,
            crossAxisAlignment: alignRight
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            onItemTap: onTap,
            children: extras,
          ),
        );
      },
    );
  }
}

String? _deliveryFailureExplanation(
  Message message, {
  required chat_models.Chat? chat,
  required bool isEmail,
  required EndpointConfig endpoint,
  required AppLocalizations l10n,
}) {
  final error = message.error;
  final reason = switch (error) {
    MessageError.emailSendFailure ||
    MessageError.emailAttachmentTooLarge ||
    MessageError.emailRecipientRejected ||
    MessageError.emailAuthenticationFailed ||
    MessageError.emailBounced ||
    MessageError.emailThrottled => isEmail ? error.label(l10n) : null,
    MessageError.serviceUnavailable => error.tooltip(l10n),
    MessageError.serverNotFound ||
    MessageError.serverTimeout ||
    MessageError.unknown ||
    MessageError.notDelivered => error.label(l10n),
    _ => null,
  };
  if (reason == null ||
      chat == null ||
      chat.chatId != message.chatId ||
      chat.type != ChatType.chat) {
    return reason;
  }
  final peer = chat.peerJid;
  final guidance = switch ((isEmail, error)) {
    (true, MessageError.emailRecipientRejected)
        when endpoint.xmppEnabled && validatedAccountAddress(peer) != null =>
      chat.supportsXmpp ? l10n.chatDeliveryKnownXmpp : l10n.chatDeliveryTryXmpp,
    (false, MessageError.serverNotFound)
        when endpoint.smtpEnabled && validatedEmailAddress(peer) != null =>
      chat.supportsEmail
          ? l10n.chatDeliveryKnownEmail
          : l10n.chatDeliveryTryEmail,
    _ => null,
  };
  return guidance == null ? reason : '$reason\n\n$guidance';
}

class _ChatMessageExplanation extends StatefulWidget {
  const _ChatMessageExplanation({
    super.key,
    required this.explanation,
    required this.foregroundColor,
  });

  final String explanation;
  final Color foregroundColor;

  @override
  State<_ChatMessageExplanation> createState() =>
      _ChatMessageExplanationState();
}

class _ChatMessageExplanationState extends State<_ChatMessageExplanation> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChatInlineAction(
          label: _expanded
              ? context.l10n.chatEncryptionShowLess
              : context.l10n.chatEncryptionLearnMore,
          foregroundColor: widget.foregroundColor,
          onPressed: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded)
          Text(
            widget.explanation,
            style: context.textTheme.small.copyWith(
              color: widget.foregroundColor,
            ),
          ),
      ],
    );
  }
}

class _ChatEncryptionRecovery extends StatelessWidget {
  const _ChatEncryptionRecovery({required this.message});
  final Message message;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<ChatBloc, ChatState>(
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: context.spacing.xs,
          children: [
            if (state.canRepairMessageEncryption(message))
              AxiButton.secondary(
                size: AxiButtonSize.sm,
                loading: state.encryptionRepairMessageId == message.stanzaID,
                onPressed: state.encryptionRepairMessageId != null
                    ? null
                    : () => context.read<ChatBloc>().add(
                        ChatEncryptionRepaired(messageId: message.stanzaID),
                      ),
                child: Text(l10n.verificationRepair),
              )
            else if (state.canRetryFailedEncryptionMessage(message))
              Wrap(
                spacing: context.spacing.s,
                runSpacing: context.spacing.xs,
                children: [
                  AxiButton.secondary(
                    size: AxiButtonSize.sm,
                    loading: state.isMessageResendLoading(message.stanzaID),
                    onPressed: state.isMessageResendLoading(message.stanzaID)
                        ? null
                        : () => context.read<ChatBloc>().add(
                            ChatMessageResendRequested(message: message),
                          ),
                    child: Text(l10n.commonRetry),
                  ),
                  if (state.canSwitchFailedMessageToPlaintext(message))
                    AxiButton.secondary(
                      size: AxiButtonSize.sm,
                      loading: state.chatEncryptionStatus.isLoading,
                      onPressed: state.chatEncryptionStatus.isLoading
                          ? null
                          : () => _requestChatEncryption(
                              context,
                              chatId: message.chatId,
                              protocol: EncryptionProtocol.none,
                            ),
                      child: Text(l10n.chatEncryptionDisableAction),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
