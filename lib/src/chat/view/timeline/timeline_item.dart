// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

final class _ChatTimelineSpecialItemView extends StatelessWidget {
  const _ChatTimelineSpecialItemView({
    required this.item,
    required this.quotedMessage,
    required this.quotedSenderLabel,
    required this.quotedIsSelf,
    required this.notices,
    required this.banner,
    required this.unreadDividerKey,
    required this.peerDisplayName,
  });

  final ChatTimelineSpecialItem item;
  final Message? quotedMessage;
  final String? quotedSenderLabel;
  final bool quotedIsSelf;
  final Widget? notices;
  final Widget? banner;
  final GlobalKey unreadDividerKey;
  final String? peerDisplayName;

  @override
  Widget build(BuildContext context) => switch (item) {
    ChatTimelineComposerOverlaySpacerItem() => _ComposerOverlayHeadroomSpacer(
      child: _ComposerBottomOverlay(
        quotedMessage: quotedMessage,
        quotedSenderLabel: quotedSenderLabel,
        quotedIsSelf: quotedIsSelf,
        onClearQuote: () {},
        notices: notices,
        banner: banner,
      ),
    ),
    ChatTimelineUnreadDividerItem(:final label) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(key: unreadDividerKey, child: const SizedBox.shrink()),
        _UnreadDivider(label: label),
      ],
    ),
    ChatTimelineSystemStatusItem(:final label) => Padding(
      padding: EdgeInsets.symmetric(
        vertical: context.spacing.s,
        horizontal: context.spacing.m,
      ),
      child: Center(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: context.textTheme.muted.copyWith(fontStyle: FontStyle.italic),
        ),
      ),
    ),
    ChatTimelineEmptyStateItem(:final label) => Padding(
      padding: EdgeInsets.symmetric(
        vertical: context.spacing.l,
        horizontal: context.spacing.m,
      ),
      child: Center(child: Text(label, style: context.textTheme.muted)),
    ),
    ChatTimelineRelatedHistoryItem(:final sources) => _RelatedChatHistoryShelf(
      sources: sources,
      peerDisplayName: peerDisplayName,
    ),
  };
}

class _RelatedChatHistoryShelf extends StatelessWidget {
  const _RelatedChatHistoryShelf({
    required this.sources,
    required this.peerDisplayName,
  });

  final List<RelatedChatHistoryPreview> sources;
  final String? peerDisplayName;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.all(spacing.m),
      child: AxiModalSurface(
        padding: EdgeInsets.all(spacing.s),
        borderColor: _ChatHistoryFocusScope.highlightedOf(context)
            ? context.colorScheme.ring
            : context.borderSide.color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing.s,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.history,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.mutedForeground,
                ),
                SizedBox(width: spacing.s),
                Expanded(
                  child: AxiSelectionArea(
                    child: Text(
                      context.l10n.chatLinkedRelatedHistory,
                      style: context.textTheme.fieldLabel,
                    ),
                  ),
                ),
              ],
            ),
            for (var index = 0; index < sources.length; index++) ...[
              if (index > 0) const AxiListDivider(),
              _RelatedChatHistorySource(
                source: sources[index],
                peerDisplayName: peerDisplayName,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RelatedChatHistorySource extends StatelessWidget {
  const _RelatedChatHistorySource({
    required this.source,
    required this.peerDisplayName,
  });

  final RelatedChatHistoryPreview source;
  final String? peerDisplayName;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.xs,
      children: [
        Row(
          children: [
            AccountAxiAvatar(
              accountJid: source.accountJid,
              size: context.sizing.iconButtonIconSize,
            ),
            SizedBox(width: spacing.s),
            Expanded(
              child: AxiSelectionArea(
                child: Text(
                  source.accountJid,
                  style: context.textTheme.supporting,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        for (var index = 0; index < source.messages.length; index++) ...[
          if (index == 0 ||
              !DateUtils.isSameDay(
                source.messages[index - 1].timestamp.toLocal(),
                source.messages[index].timestamp.toLocal(),
              ))
            Padding(
              padding: EdgeInsets.only(
                top: spacing.xs,
                left: spacing.m,
                right: spacing.m,
              ),
              child: AxiSelectionArea(
                child: Text(
                  intl.DateFormat.yMMMd(
                    context.l10n.localeName,
                  ).format(source.messages[index].timestamp.toLocal()),
                  style: context.textTheme.metadata,
                ),
              ),
            ),
          _RelatedChatHistoryMessage(
            chatId: source.chatId,
            message: source.messages[index],
            peerDisplayName: peerDisplayName,
          ),
        ],
        AxiButton.ghost(
          onPressed: () => unawaited(
            context.read<ChatsCubit>().openChat(jid: source.chatId),
          ),
          child: Text(context.l10n.chatLinkedViewHistory),
        ),
      ],
    );
  }
}

class _RelatedChatHistoryMessage extends StatelessWidget {
  const _RelatedChatHistoryMessage({
    required this.chatId,
    required this.message,
    required this.peerDisplayName,
  });

  final String chatId;
  final RelatedChatHistoryMessagePreview message;
  final String? peerDisplayName;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final split = ChatSubjectCodec.splitDisplayBody(
      body: message.body,
      subject: message.subject,
    );
    final subject = split.subject?.trim() ?? '';
    final body = ChatSubjectCodec.previewBodyText(
      subject.isEmpty
          ? split.body
          : ChatSubjectCodec.stripRepeatedSubject(
              body: split.body,
              subject: subject,
            ),
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
    final attachments = message.attachments
        .map((attachment) {
          if (attachment.filename.trim().isNotEmpty) {
            return attachment.filename.trim();
          }
          return switch (attachment.mediaKind) {
            FileMetadataMediaKind.image => context.l10n.chatHistoryImage,
            FileMetadataMediaKind.video => context.l10n.chatHistoryVideo,
            FileMetadataMediaKind.file => context.l10n.chatHistoryFile,
          };
        })
        .join(' · ');
    final sender = message.isOutgoing
        ? context.l10n.chatSenderYou
        : peerDisplayName?.trim().isNotEmpty == true
        ? peerDisplayName!.trim()
        : message.senderJid;
    final timestamp = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(message.timestamp.toLocal()),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return AxiListButton(
      trailing: Icon(
        LucideIcons.chevronRight,
        size: context.sizing.menuItemIconSize,
      ),
      onPressed: () => unawaited(
        context.read<ChatsCubit>().openImportantMessage(
          jid: chatId,
          messageReferenceId: message.stanzaId,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.xxs,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: sender, style: context.textTheme.fieldLabel),
                WidgetSpan(child: SizedBox(width: spacing.s)),
                TextSpan(text: timestamp, style: context.textTheme.metadata),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text.rich(
            TextSpan(
              children: [
                if (subject.isNotEmpty)
                  TextSpan(
                    text: subject,
                    style: context.textTheme.chatPreviewSubject,
                  ),
                if (subject.isNotEmpty && body.isNotEmpty)
                  const TextSpan(text: ' - '),
                if (body.isNotEmpty) TextSpan(text: body),
                if (attachments.isNotEmpty) ...[
                  if (subject.isNotEmpty || body.isNotEmpty)
                    const TextSpan(text: ' · '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: spacing.xs),
                      child: Icon(
                        LucideIcons.paperclip,
                        size: context.sizing.menuItemIconSize,
                        color: context.colorScheme.mutedForeground,
                      ),
                    ),
                  ),
                  TextSpan(text: attachments),
                ] else if (subject.isEmpty && body.isEmpty)
                  TextSpan(
                    text: message.hasAttachment
                        ? context.l10n.chatAttachmentTooltip
                        : message.error.label(context.l10n),
                  ),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.supporting,
          ),
        ],
      ),
    );
  }
}

class _ChatTimelineItemView extends StatelessWidget {
  const _ChatTimelineItemView({
    required this.currentItem,
    required this.previous,
    required this.next,
    required this.visualOrder,
    required this.state,
    required this.chatEntity,
    required this.currentUserId,
    required this.selfNick,
    required this.selfXmppJid,
    required this.myOccupantJid,
    required this.resolvedDirectChatDisplayName,
    required this.readOnly,
    required this.isGroupChat,
    required this.isEmailChat,
    required this.isWelcomeChat,
    required this.attachmentsBlockedForChat,
    required this.multiSelectActive,
    required this.selectedMessageId,
    required this.canTogglePins,
    required this.availabilityActorId,
    required this.availabilityShareOwnersById,
    required this.availabilityCoordinator,
    required this.normalizedXmppSelfJid,
    required this.normalizedEmailSelfJid,
    required this.personalCalendarAvailable,
    required this.chatCalendarAvailable,
    required this.messageFontSize,
    required this.availableWidth,
    required this.inboundMessageRowMaxWidth,
    required this.outboundMessageRowMaxWidth,
    required this.inboundClampedBubbleWidth,
    required this.outboundClampedBubbleWidth,
    required this.messageRowMaxWidth,
    required this.selectionExtrasPreferredMaxWidth,
    required this.overlayQuotedMessage,
    required this.overlayQuotedSenderLabel,
    required this.overlayQuotedIsSelf,
    required this.overlayNotices,
    required this.composerOverlayBanner,
    required this.shareRequestStatus,
    required this.bubbleRegionRegistry,
    required this.bubbleTopAnchorRegistry,
    required this.selectionTapRegionGroup,
    required this.unreadDividerKey,
    required this.messageKeys,
    required this.bubbleWidthByMessageId,
    required this.shouldAnimateMessage,
    required this.isPinnedMessage,
    required this.isPinActionActiveMessage,
    required this.canTogglePinMessage,
    required this.isImportantMessage,
    required this.onTapOutsideRequested,
    required this.resolveViewData,
    required this.resolveInteractionData,
    required this.composeBubbleContent,
    this.replyResolving = false,
    required this.onReplyRequested,
    required this.onForwardRequested,
    required this.onCopyRequested,
    required this.onShareRequested,
    required this.onAddToCalendarRequested,
    required this.onDetailsRequested,
    required this.onDeleteRequested,
    required this.deletionPending,
    required this.onStartMultiSelectRequested,
    required this.onResendRequested,
    required this.onEditRequested,
    required this.onAddToFolderRequested,
    required this.onPinToggleRequested,
    required this.onRevokeInviteRequested,
    required this.onBubbleTapRequested,
    required this.onToggleMultiSelectRequested,
    required this.onToggleQuickReactionRequested,
    required this.onReactionSelectionRequested,
    required this.onRecipientTap,
    required this.onBubbleSizeChanged,
    required this.onBubbleLayoutAnimationEnd,
  });

  final ChatTimelineItem currentItem;
  final ChatTimelineItem? previous;
  final ChatTimelineItem? next;
  final int visualOrder;
  final ChatState state;
  final chat_models.Chat? chatEntity;
  final String? currentUserId;
  final String? selfNick;
  final String? selfXmppJid;
  final String? myOccupantJid;
  final String? resolvedDirectChatDisplayName;
  final bool readOnly;
  final bool isGroupChat;
  final bool isEmailChat;
  final bool isWelcomeChat;
  final bool attachmentsBlockedForChat;
  final bool multiSelectActive;
  final String? selectedMessageId;
  final bool canTogglePins;
  final String? availabilityActorId;
  final Map<String, String> availabilityShareOwnersById;
  final CalendarAvailabilityShareCoordinator? availabilityCoordinator;
  final String? normalizedXmppSelfJid;
  final String? normalizedEmailSelfJid;
  final bool personalCalendarAvailable;
  final bool chatCalendarAvailable;
  final double messageFontSize;
  final double availableWidth;
  final double inboundMessageRowMaxWidth;
  final double outboundMessageRowMaxWidth;
  final double inboundClampedBubbleWidth;
  final double outboundClampedBubbleWidth;
  final double messageRowMaxWidth;
  final double selectionExtrasPreferredMaxWidth;
  final Message? overlayQuotedMessage;
  final String? overlayQuotedSenderLabel;
  final bool overlayQuotedIsSelf;
  final Widget? overlayNotices;
  final Widget? composerOverlayBanner;
  final RequestStatus shareRequestStatus;
  final _BubbleRegionRegistry bubbleRegionRegistry;
  final _BubbleRegionRegistry bubbleTopAnchorRegistry;
  final Object selectionTapRegionGroup;
  final GlobalKey unreadDividerKey;
  final Map<String, GlobalKey> messageKeys;
  final Map<String, double> bubbleWidthByMessageId;
  final bool Function(Message message) shouldAnimateMessage;
  final bool Function(Message message) isPinnedMessage;
  final bool Function(Message message) isPinActionActiveMessage;
  final bool Function(Message message) canTogglePinMessage;
  final bool Function(Message message) isImportantMessage;
  final TapRegionCallback onTapOutsideRequested;
  final ({
    String detailId,
    TextStyle extraStyle,
    bool self,
    double bubbleMaxWidth,
    bool isError,
    Color bubbleColor,
    Color borderColor,
    Color textColor,
    TextStyle baseTextStyle,
    TextStyle linkStyle,
    bool isEmailMessage,
    String messageText,
    TextStyle surfaceDetailStyle,
    List<InlineSpan> messageDetails,
    Map<int, double> detailOpticalOffsetFactors,
    List<InlineSpan> surfaceDetails,
  })
  Function({
    required BuildContext context,
    required ChatTimelineMessageItem timelineMessageItem,
    required bool isPinned,
    required bool isImportant,
    required double inboundMessageRowMaxWidth,
    required double outboundMessageRowMaxWidth,
    required double messageFontSize,
  })
  resolveViewData;
  final ({
    List<ReactionPreview> reactions,
    List<chat_models.Chat> replyParticipants,
    List<chat_models.Chat> recipientCutoutParticipants,
    List<String> attachmentIds,
    bool showReplyStrip,
    bool canReact,
    bool requiresMucReference,
    bool loadingMucReference,
    bool isSingleSelection,
    bool isMultiSelection,
    bool isSelected,
    bool showCompactReactions,
    bool isInviteMessage,
    bool isInviteRevocationMessage,
    bool inviteRevoked,
    bool showRecipientCutout,
  })
  Function({
    required ChatState state,
    required ChatTimelineMessageItem timelineMessageItem,
    required Message messageModel,
    required bool isEmailMessage,
    required bool isEmailChat,
    required bool isGroupChat,
    required String? selfXmppJid,
    required String? myOccupantJid,
  })
  resolveInteractionData;
  final ({
    Object bubbleContentKey,
    List<Widget> bubbleTextChildren,
    List<Widget> bubbleExtraChildren,
  })
  Function({
    required BuildContext context,
    required ChatState state,
    required Object detailId,
    required ChatTimelineMessageItem timelineMessageItem,
    required Message messageModel,
    required String messageText,
    required bool self,
    required bool isError,
    required bool isInviteMessage,
    required bool isInviteRevocationMessage,
    required bool inviteRevoked,
    required bool isEmailMessage,
    required bool isEmailChat,
    required bool isSingleSelection,
    required bool isWelcomeChat,
    required bool attachmentsBlockedForChat,
    required bool showCompactReactions,
    required bool showReplyStrip,
    required bool showRecipientCutout,
    required String? availabilityActorId,
    required Map<String, String> availabilityShareOwnersById,
    required CalendarAvailabilityShareCoordinator? availabilityCoordinator,
    required String? normalizedXmppSelfJid,
    required String? normalizedEmailSelfJid,
    required bool personalCalendarAvailable,
    required bool chatCalendarAvailable,
    required String? selfXmppJid,
    required Color bubbleColor,
    required Color textColor,
    required TextStyle baseTextStyle,
    required TextStyle linkStyle,
    required TextStyle surfaceDetailStyle,
    required TextStyle extraStyle,
    required List<InlineSpan> messageDetails,
    required List<InlineSpan> surfaceDetails,
    required Map<int, double> detailOpticalOffsetFactors,
    required List<String> attachmentIds,
    required bool chainsFromPreviousMessage,
    required bool chainsIntoNextMessage,
  })
  composeBubbleContent;
  final bool replyResolving;
  final void Function(Message message, {bool replyAll}) onReplyRequested;
  final Future<void> Function(Message message) onForwardRequested;
  final Future<void> Function({
    required String fallbackText,
    required Message model,
  })
  onCopyRequested;
  final Future<void> Function({
    required String fallbackText,
    required Message model,
  })
  onShareRequested;
  final Future<void> Function({
    required String fallbackText,
    required Message model,
  })
  onAddToCalendarRequested;
  final void Function(String detailId) onDetailsRequested;
  final Future<void> Function(Message message) onDeleteRequested;
  final bool deletionPending;
  final void Function(Message message) onStartMultiSelectRequested;
  final void Function(Message message, {required chat_models.Chat? chat})
  onResendRequested;
  final Future<void> Function(Message message) onEditRequested;
  final Future<void> Function(
    Message message, {
    required chat_models.Chat? chat,
  })
  onAddToFolderRequested;
  final void Function(
    Message message, {
    required bool pin,
    required chat_models.Chat? chat,
    required RoomState? roomState,
  })
  onPinToggleRequested;
  final Future<void> Function(Message message) onRevokeInviteRequested;
  final void Function(Message message) onBubbleTapRequested;
  final void Function(Message message) onToggleMultiSelectRequested;
  final void Function(Message message, String emoji)
  onToggleQuickReactionRequested;
  final Future<void> Function(Message message) onReactionSelectionRequested;
  final void Function(chat_models.Chat chat) onRecipientTap;
  final void Function(String messageId, Size size) onBubbleSizeChanged;
  final ValueChanged<String> onBubbleLayoutAnimationEnd;

  bool _shouldShowEmailWebViewTip({
    required ChatTimelineMessageItem timelineMessageItem,
  }) {
    if (!timelineMessageItem.isEmailMessage ||
        timelineMessageItem.error.isNotNone ||
        readOnly ||
        multiSelectActive ||
        selectedMessageId != null) {
      return false;
    }
    final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(
      timelineMessageItem.resolvedHtmlBody,
    );
    return shouldShowEmailWebViewTipForTesting(
      isEmailMessage: timelineMessageItem.isEmailMessage,
      readOnly: readOnly,
      multiSelectActive: multiSelectActive,
      isSingleSelection: selectedMessageId != null,
      normalizedHtmlBody: normalizedHtmlBody,
      renderedText: timelineMessageItem.renderedText,
      emailDerivation: emailHtmlDerivationForBody(
        normalizedHtmlBody,
        deriveIfMissing: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (currentItem case final ChatTimelineSpecialItem item) {
      return _ChatTimelineSpecialItemView(
        item: item,
        quotedMessage: overlayQuotedMessage,
        quotedSenderLabel: overlayQuotedSenderLabel,
        quotedIsSelf: overlayQuotedIsSelf,
        notices: overlayNotices,
        banner: composerOverlayBanner,
        unreadDividerKey: unreadDividerKey,
        peerDisplayName: resolvedDirectChatDisplayName,
      );
    }
    if (currentItem case final ChatTimelineMessageItem timelineMessageItem) {
      return _ChatTimelineMessageInteractionView(
        currentItem: currentItem,
        previous: previous,
        next: next,
        timelineMessageItem: timelineMessageItem,
        state: state,
        chatEntity: chatEntity,
        roomState: state.roomState,
        currentUserId: currentUserId,
        selfNick: selfNick,
        selfXmppJid: selfXmppJid,
        myOccupantJid: myOccupantJid,
        resolvedDirectChatDisplayName: resolvedDirectChatDisplayName,
        readOnly: readOnly,
        isGroupChat: isGroupChat,
        isEmailChat: isEmailChat,
        isWelcomeChat: isWelcomeChat,
        attachmentsBlockedForChat: attachmentsBlockedForChat,
        multiSelectActive: multiSelectActive,
        selectedMessageId: selectedMessageId,
        canTogglePins: canTogglePins,
        availabilityActorId: availabilityActorId,
        availabilityShareOwnersById: availabilityShareOwnersById,
        availabilityCoordinator: availabilityCoordinator,
        normalizedXmppSelfJid: normalizedXmppSelfJid,
        normalizedEmailSelfJid: normalizedEmailSelfJid,
        personalCalendarAvailable: personalCalendarAvailable,
        chatCalendarAvailable: chatCalendarAvailable,
        messageFontSize: messageFontSize,
        availableWidth: availableWidth,
        inboundMessageRowMaxWidth: inboundMessageRowMaxWidth,
        outboundMessageRowMaxWidth: outboundMessageRowMaxWidth,
        inboundClampedBubbleWidth: inboundClampedBubbleWidth,
        outboundClampedBubbleWidth: outboundClampedBubbleWidth,
        messageRowMaxWidth: messageRowMaxWidth,
        selectionExtrasPreferredMaxWidth: selectionExtrasPreferredMaxWidth,
        shareRequestStatus: shareRequestStatus,
        bubbleRegionRegistry: bubbleRegionRegistry,
        bubbleTopAnchorRegistry: bubbleTopAnchorRegistry,
        selectionTapRegionGroup: selectionTapRegionGroup,
        emailWebViewTipOrder: visualOrder,
        showEmailWebViewTip: _shouldShowEmailWebViewTip(
          timelineMessageItem: timelineMessageItem,
        ),
        messageKeys: messageKeys,
        bubbleWidthByMessageId: bubbleWidthByMessageId,
        shouldAnimateMessage: shouldAnimateMessage,
        isPinnedMessage: isPinnedMessage,
        isPinActionActiveMessage: isPinActionActiveMessage,
        canTogglePinMessage: canTogglePinMessage,
        isImportantMessage: isImportantMessage,
        onTapOutsideRequested: onTapOutsideRequested,
        resolveViewData: resolveViewData,
        resolveInteractionData: resolveInteractionData,
        composeBubbleContent: composeBubbleContent,
        replyResolving: replyResolving,
        onReplyRequested: onReplyRequested,
        onForwardRequested: onForwardRequested,
        onCopyRequested: onCopyRequested,
        onShareRequested: onShareRequested,
        onAddToCalendarRequested: onAddToCalendarRequested,
        onDetailsRequested: onDetailsRequested,
        onDeleteRequested: onDeleteRequested,
        deletionPending: deletionPending,
        onStartMultiSelectRequested: onStartMultiSelectRequested,
        onResendRequested: onResendRequested,
        onEditRequested: onEditRequested,
        onAddToFolderRequested: onAddToFolderRequested,
        onPinToggleRequested: onPinToggleRequested,
        onRevokeInviteRequested: onRevokeInviteRequested,
        onBubbleTapRequested: onBubbleTapRequested,
        onToggleMultiSelectRequested: onToggleMultiSelectRequested,
        onToggleQuickReactionRequested: onToggleQuickReactionRequested,
        onReactionSelectionRequested: onReactionSelectionRequested,
        onRecipientTap: onRecipientTap,
        onBubbleSizeChanged: onBubbleSizeChanged,
        onBubbleLayoutAnimationEnd: onBubbleLayoutAnimationEnd,
      );
    }
    return const SizedBox.shrink();
  }
}
