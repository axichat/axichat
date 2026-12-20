// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

({
  Widget actionBar,
  Widget? reactionManager,
  VoidCallback? onBubbleTap,
  List<AxiMenuAction> contextMenuActions,
})
_resolveTimelineMessageChromeActions({
  required BuildContext context,
  required ChatTimelineMessageItem timelineMessageItem,
  required Message messageModel,
  required chat_models.Chat? chatEntity,
  required RoomState? roomState,
  required RequestStatus shareRequestStatus,
  required bool copyEnabled,
  required bool resendLoading,
  required bool providerSpamUpdating,
  required bool providerSpamFailed,
  required bool sendingAvailable,
  required bool readOnly,
  required bool self,
  required bool alignRight,
  required bool multiSelectActive,
  required bool canTogglePins,
  required bool pinPending,
  required bool canReact,
  required bool requiresMucReference,
  required bool loadingMucReference,
  required bool isSingleSelection,
  required bool isInviteMessage,
  required bool isInviteRevocationMessage,
  required bool inviteRevoked,
  required bool isPinned,
  required bool isPinActionActive,
  required bool canTogglePin,
  required bool isImportant,
  required String detailId,
  required List<ReactionPreview> reactions,
  required void Function(Message message, {bool replyAll}) onReplyRequested,
  required Future<void> Function(Message message) onForwardRequested,
  required Future<void> Function({
    required String fallbackText,
    required Message model,
    bool subjectOnly,
  })
  onCopyRequested,
  required Future<void> Function({
    required String fallbackText,
    required Message model,
  })
  onShareRequested,
  required Future<void> Function({
    required String fallbackText,
    required Message model,
  })
  onAddToCalendarRequested,
  required void Function(String detailId) onDetailsRequested,
  required Future<void> Function(Message message) onDeleteRequested,
  required bool deletionPending,
  required void Function(Message message) onStartMultiSelectRequested,
  required void Function(Message message, {required chat_models.Chat? chat})
  onResendRequested,
  required Future<void> Function(Message message) onEditRequested,
  required Future<void> Function(
    Message message, {
    required chat_models.Chat? chat,
  })
  onAddToFolderRequested,
  required void Function(
    Message message, {
    required bool pin,
    required chat_models.Chat? chat,
    required RoomState? roomState,
  })
  onPinToggleRequested,
  required Future<void> Function(Message message) onRevokeInviteRequested,
  required void Function(Message message) onBubbleTapRequested,
  required void Function(Message message, String emoji)
  onToggleQuickReactionRequested,
  required Future<void> Function(Message message) onReactionSelectionRequested,
  bool replyResolving = false,
  bool replyEnabled = true,
}) {
  final l10n = context.l10n;
  final callbacks = _resolveTimelineMessageActionCallbacks(
    timelineMessageItem: timelineMessageItem,
    messageModel: messageModel,
    chatEntity: chatEntity,
    roomState: roomState,
    readOnly: readOnly,
    resendLoading: resendLoading,
    sendingAvailable: sendingAvailable,
    self: self,
    multiSelectActive: multiSelectActive,
    canTogglePins: canTogglePins,
    pinPending: pinPending,
    canReact: canReact,
    requiresMucReference: requiresMucReference,
    loadingMucReference: loadingMucReference,
    isSingleSelection: isSingleSelection,
    isInviteMessage: isInviteMessage,
    isInviteRevocationMessage: isInviteRevocationMessage,
    inviteRevoked: inviteRevoked,
    isPinned: isPinned,
    isPinActionActive: isPinActionActive,
    canTogglePin: canTogglePin,
    detailId: detailId,
    replyResolving: replyResolving,
    onReplyRequested: onReplyRequested,
    onForwardRequested: onForwardRequested,
    onCopyRequested: onCopyRequested,
    onShareRequested: onShareRequested,
    onAddToCalendarRequested: onAddToCalendarRequested,
    onDetailsRequested: onDetailsRequested,
    onResendRequested: onResendRequested,
    onEditRequested: onEditRequested,
    onAddToFolderRequested: onAddToFolderRequested,
    onPinToggleRequested: onPinToggleRequested,
    onRevokeInviteRequested: onRevokeInviteRequested,
    onBubbleTapRequested: onBubbleTapRequested,
    onToggleQuickReactionRequested: onToggleQuickReactionRequested,
    onReactionSelectionRequested: onReactionSelectionRequested,
  );
  final canDelete =
      chatEntity != null && (!readOnly || chatEntity.isDetachedArchive);
  final reactionManager = callbacks.canShowReactionManager
      ? ChatReactionManager(
          reactions: reactions,
          disabled: callbacks.reactionManagerDisabled,
          disabledLoading: loadingMucReference,
          onToggle: callbacks.onToggleReaction,
          onAddCustom: callbacks.onAddReaction,
          disabledMessage: loadingMucReference
              ? l10n.chatMucReferencePending
              : l10n.chatMucReferenceUnavailable,
        )
      : null;
  final contextMenuActions = multiSelectActive
      ? const <AxiMenuAction>[]
      : messageActions(
          context,
          message: messageModel,
          detailId: detailId,
          self: self,
          readOnly: readOnly,
          canDelete: canDelete,
          watchMailboxDeletion:
              chatEntity != null &&
                  messageModel.requiresMailboxDeletion(chatEntity)
              ? () =>
                    context.read<ChatBloc>().watchMailboxDeletion(messageModel)
              : null,
          deletionPending: deletionPending,
          providerSpamUpdating: providerSpamUpdating,
          providerSpamFailed: providerSpamFailed,
          onSpamRequested: ({required bool spam}) =>
              context.read<ChatBloc>().add(
                ChatProviderSpamRequested(
                  chatId: messageModel.chatId,
                  stanzaId: messageModel.stanzaID,
                  spam: spam,
                ),
              ),
          onDelete: () => unawaited(onDeleteRequested(messageModel)),
          onReply: callbacks.onReply,
          onReplyAll:
              messageModel.isEmailBacked &&
                  (callbacks.onReply != null || callbacks.replyLoading)
              ? () => onReplyRequested(messageModel, replyAll: true)
              : null,
          replyLoading: callbacks.replyLoading,
          replyEnabled: replyEnabled,
          onForward: callbacks.onForward,
          onResend: callbacks.onResend,
          resendLoading: callbacks.resendLoading,
          resendUsesSendAgainLabel: callbacks.resendUsesSendAgainLabel,
          onEdit: callbacks.onEdit,
          onAddToFolder: callbacks.onAddToFolder,
          onPinToggle: callbacks.onPinToggle,
          pinLoading: callbacks.pinLoading,
          pinDisabled: callbacks.pinDisabled,
          isPinActionActive: isPinActionActive,
          onRevokeInvite: callbacks.onRevokeInvite,
          onCopy: callbacks.onCopy,
          onCopySubject: callbacks.onCopySubject,
          copyEnabled: copyEnabled,
          onShare: callbacks.onShare,
          shareLoading: shareRequestStatus.isLoading,
          onAddToCalendar: callbacks.onAddToCalendar,
          onDetails: callbacks.onDetails,
        );
  return (
    actionBar: AxiMenu.inline(
      actions: contextMenuActions,
      inlineAlignment:
          alignRight == (Directionality.of(context) == TextDirection.ltr)
          ? WrapAlignment.end
          : WrapAlignment.start,
    ),
    reactionManager: reactionManager,
    onBubbleTap: callbacks.onBubbleTap,
    contextMenuActions: contextMenuActions,
  );
}

({Widget attachmentsAligned, Widget extrasAligned, Widget? senderLabel})
_resolveTimelineMessageRowDecorations({
  required BuildContext context,
  required ChatTimelineItem currentItem,
  required ChatTimelineItem? previous,
  required String messageId,
  required ChatUser messageUser,
  required bool self,
  required bool alignRight,
  required bool isSelected,
  required bool isSingleSelection,
  required bool canReact,
  required bool showRecipientCutout,
  required double availableWidth,
  required double selectionExtrasPreferredMaxWidth,
  required double messageRowMaxWidth,
  required double bubbleMaxWidthForLayout,
  required double? measuredBubbleWidth,
  required double bubbleBottomCutoutPadding,
  required Object bubbleContentKey,
  required List<Widget> bubbleExtraChildren,
  required bool hasBubbleText,
  required BoxConstraints bubbleExtraConstraints,
  required List<BoxShadow> bubbleShadows,
  required bool hasAvatarSlot,
  required double avatarContentInset,
  required Widget actionBar,
  required Widget? reactionManager,
  required _BubbleRegionRegistry bubbleTopAnchorRegistry,
  required VoidCallback? onBubbleTap,
}) {
  final spacing = context.spacing;
  final recipientHeadroom = showRecipientCutout ? spacing.m : 0.0;
  final attachmentTopPadding =
      (isSingleSelection ? spacing.s : spacing.m) + recipientHeadroom;
  final attachmentBottomPadding =
      spacing.xl + ((canReact && isSingleSelection) ? spacing.m : 0);
  final attachmentPadding = EdgeInsets.only(
    top: attachmentTopPadding,
    bottom: attachmentBottomPadding,
    left: spacing.m,
    right: spacing.m,
  );
  final attachmentsAligned = _ChatTimelineMessageSelectionExtras(
    messageId: messageId,
    alignRight: alignRight,
    isSingleSelection: isSingleSelection,
    actionBar: actionBar,
    reactionManager: reactionManager,
    bubbleTopAnchorRegistry: bubbleTopAnchorRegistry,
    availableWidth: availableWidth,
    selectionExtrasPreferredMaxWidth: selectionExtrasPreferredMaxWidth,
    bubbleMaxWidthForLayout: bubbleMaxWidthForLayout,
    messageRowMaxWidth: messageRowMaxWidth,
    measuredBubbleWidth: measuredBubbleWidth,
    attachmentPadding: attachmentPadding,
    bubbleBottomCutoutPadding: bubbleBottomCutoutPadding,
  );
  final extrasAligned = bubbleExtraChildren.isEmpty
      ? const SizedBox.shrink()
      : _ChatHistoryFocusScope(
          highlighted:
              !hasBubbleText && _ChatHistoryFocusScope.highlightedOf(context),
          child: _ChatTimelineMessageExtrasView(
            alignRight: alignRight,
            isSelected: isSelected,
            bubbleBottomCutoutPadding: bubbleBottomCutoutPadding,
            bubbleContentKey: bubbleContentKey,
            bubbleExtraChildren: bubbleExtraChildren,
            bubbleExtraConstraints: bubbleExtraConstraints,
            extraShadows: bubbleShadows,
            onTap: onBubbleTap,
          ),
        );
  final senderLabel = _senderLabelForTimelineMessage(
    context: context,
    shouldShow: !chatTimelineItemsShouldChain(currentItem, previous),
    isSelfBubble: self,
    alignRight: alignRight,
    hasAvatarSlot: hasAvatarSlot,
    avatarContentInset: avatarContentInset,
    user: messageUser,
    selfLabel: context.l10n.chatSenderYou,
    secondaryLabel:
        currentItem is ChatTimelineMessageItem &&
            currentItem.messageModel.isMailingListEmail
        ? context.l10n.emailMailingListLabel
        : null,
  );
  return (
    attachmentsAligned: attachmentsAligned,
    extrasAligned: extrasAligned,
    senderLabel: senderLabel,
  );
}

class _ChatTimelineMessageShellView extends StatelessWidget {
  const _ChatTimelineMessageShellView({
    required this.currentItem,
    required this.alignRight,
    required this.previous,
    required this.next,
    required this.timelineMessageItem,
    required this.messageModel,
    required this.messageUser,
    required this.readOnly,
    required this.isGroupChat,
    required this.multiSelectActive,
    required this.bubbleRegionRegistry,
    required this.bubbleTopAnchorRegistry,
    required this.selectionTapRegionGroup,
    required this.rowKey,
    required this.measuredBubbleWidth,
    required this.takeMessageArrival,
    required this.availableWidth,
    required this.inboundClampedBubbleWidth,
    required this.outboundClampedBubbleWidth,
    required this.messageRowMaxWidth,
    required this.selectionExtrasPreferredMaxWidth,
    required this.viewData,
    required this.interactionData,
    required this.bubbleContentData,
    required this.quotedPreview,
    required this.forwardedPreview,
    required this.actionBar,
    required this.contextMenuActions,
    required this.reactionManager,
    required this.bubbleWrapper,
    required this.onToggleMultiSelectRequested,
    required this.onToggleQuickReactionRequested,
    required this.onBubbleTap,
    required this.onTapOutside,
    required this.onBubbleSizeChanged,
    required this.onBubbleLayoutAnimationEnd,
  });

  final ChatTimelineItem currentItem;
  final bool alignRight;
  final ChatTimelineItem? previous;
  final ChatTimelineItem? next;
  final ChatTimelineMessageItem timelineMessageItem;
  final Message messageModel;
  final ChatUser messageUser;
  final bool readOnly;
  final bool isGroupChat;
  final bool multiSelectActive;
  final _BubbleRegionRegistry bubbleRegionRegistry;
  final _BubbleRegionRegistry bubbleTopAnchorRegistry;
  final Object selectionTapRegionGroup;
  final Key? rowKey;
  final double? measuredBubbleWidth;
  final bool Function(String messageId) takeMessageArrival;
  final double availableWidth;
  final double inboundClampedBubbleWidth;
  final double outboundClampedBubbleWidth;
  final double messageRowMaxWidth;
  final double selectionExtrasPreferredMaxWidth;
  final ({
    String detailId,
    bool self,
    double bubbleMaxWidth,
    Color bubbleColor,
    Color borderColor,
    bool isEmailMessage,
    bool isPinned,
    bool isPinActionActive,
    bool canTogglePin,
    bool isImportant,
  })
  viewData;
  final ({
    List<ReactionPreview> reactions,
    List<chat_models.Chat> recipientCutoutParticipants,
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
  interactionData;
  final ({
    Object bubbleContentKey,
    List<Widget> bubbleTextChildren,
    List<Widget> bubbleExtraChildren,
  })
  bubbleContentData;
  final Widget? quotedPreview;
  final Widget? forwardedPreview;
  final Widget actionBar;
  final List<AxiMenuAction> contextMenuActions;
  final Widget? reactionManager;
  final Widget Function(Widget child)? bubbleWrapper;
  final void Function(Message message) onToggleMultiSelectRequested;
  final void Function(Message message, String emoji)
  onToggleQuickReactionRequested;
  final VoidCallback? onBubbleTap;
  final TapRegionCallback? onTapOutside;
  final void Function(String messageId, Size size) onBubbleSizeChanged;
  final ValueChanged<String> onBubbleLayoutAnimationEnd;

  @override
  Widget build(BuildContext context) {
    final self = viewData.self;
    final shellData = _resolveTimelineMessageShellData(
      context: context,
      alignRight: alignRight,
      currentItem: currentItem,
      previous: previous,
      next: next,
      timelineMessageItem: timelineMessageItem,
      messageModel: messageModel,
      viewData: viewData,
      interactionData: interactionData,
      isGroupChat: isGroupChat,
      multiSelectActive: multiSelectActive,
      inboundClampedBubbleWidth: inboundClampedBubbleWidth,
      outboundClampedBubbleWidth: outboundClampedBubbleWidth,
      messageRowMaxWidth: messageRowMaxWidth,
      bubbleContentData: bubbleContentData,
      onToggleMultiSelectRequested: onToggleMultiSelectRequested,
      onToggleQuickReactionRequested: onToggleQuickReactionRequested,
    );
    return _ChatTimelineMessageDecorationsView(
      currentItem: currentItem,
      previous: previous,
      timelineMessageItem: timelineMessageItem,
      messageModel: messageModel,
      messageUser: messageUser,
      readOnly: readOnly,
      self: self,
      alignRight: alignRight,
      isSelected: interactionData.isSelected,
      isSingleSelection: interactionData.isSingleSelection,
      isEmailMessage: viewData.isEmailMessage,
      canReact: interactionData.canReact,
      showRecipientCutout: interactionData.showRecipientCutout,
      messageRowMaxWidth: messageRowMaxWidth,
      availableWidth: availableWidth,
      selectionExtrasPreferredMaxWidth: selectionExtrasPreferredMaxWidth,
      measuredBubbleWidth: measuredBubbleWidth,
      bubbleContentData: bubbleContentData,
      shellData: shellData,
      quotedPreview: quotedPreview,
      forwardedPreview: forwardedPreview,
      actionBar: actionBar,
      contextMenuActions: contextMenuActions,
      reactionManager: reactionManager,
      bubbleWrapper: bubbleWrapper,
      bubbleRegionRegistry: bubbleRegionRegistry,
      bubbleTopAnchorRegistry: bubbleTopAnchorRegistry,
      selectionTapRegionGroup: selectionTapRegionGroup,
      rowKey: rowKey,
      takeMessageArrival: takeMessageArrival,
      onBubbleTap: onBubbleTap,
      onTapOutside: onTapOutside,
      onBubbleSizeChanged: onBubbleSizeChanged,
      onBubbleLayoutAnimationEnd: onBubbleLayoutAnimationEnd,
    );
  }
}

class _ChatTimelineMessageDecorationsView extends StatelessWidget {
  const _ChatTimelineMessageDecorationsView({
    required this.currentItem,
    required this.previous,
    required this.timelineMessageItem,
    required this.messageModel,
    required this.messageUser,
    required this.readOnly,
    required this.self,
    required this.alignRight,
    required this.isSelected,
    required this.isSingleSelection,
    required this.isEmailMessage,
    required this.canReact,
    required this.showRecipientCutout,
    required this.messageRowMaxWidth,
    required this.availableWidth,
    required this.selectionExtrasPreferredMaxWidth,
    required this.measuredBubbleWidth,
    required this.bubbleContentData,
    required this.shellData,
    required this.quotedPreview,
    required this.forwardedPreview,
    required this.actionBar,
    required this.contextMenuActions,
    required this.reactionManager,
    required this.bubbleWrapper,
    required this.bubbleRegionRegistry,
    required this.bubbleTopAnchorRegistry,
    required this.selectionTapRegionGroup,
    required this.rowKey,
    required this.takeMessageArrival,
    required this.onBubbleTap,
    required this.onTapOutside,
    required this.onBubbleSizeChanged,
    required this.onBubbleLayoutAnimationEnd,
  });

  final ChatTimelineItem currentItem;
  final ChatTimelineItem? previous;
  final ChatTimelineMessageItem timelineMessageItem;
  final Message messageModel;
  final ChatUser messageUser;
  final bool readOnly;
  final bool self;
  final bool alignRight;
  final bool isSelected;
  final bool isSingleSelection;
  final bool isEmailMessage;
  final bool canReact;
  final bool showRecipientCutout;
  final double messageRowMaxWidth;
  final double availableWidth;
  final double selectionExtrasPreferredMaxWidth;
  final double? measuredBubbleWidth;
  final ({
    Object bubbleContentKey,
    List<Widget> bubbleTextChildren,
    List<Widget> bubbleExtraChildren,
  })
  bubbleContentData;
  final ({
    Widget bubble,
    EdgeInsets outerPadding,
    double bubbleMaxWidthForLayout,
    double replyPreviewMaxWidth,
    double bubbleBottomCutoutPadding,
    BoxConstraints bubbleExtraConstraints,
    List<BoxShadow> bubbleShadows,
    bool hasAvatarSlot,
    double avatarContentInset,
  })
  shellData;
  final Widget? quotedPreview;
  final Widget? forwardedPreview;
  final Widget actionBar;
  final List<AxiMenuAction> contextMenuActions;
  final Widget? reactionManager;
  final Widget Function(Widget child)? bubbleWrapper;
  final _BubbleRegionRegistry bubbleRegionRegistry;
  final _BubbleRegionRegistry bubbleTopAnchorRegistry;
  final Object selectionTapRegionGroup;
  final Key? rowKey;
  final bool Function(String messageId) takeMessageArrival;
  final VoidCallback? onBubbleTap;
  final TapRegionCallback? onTapOutside;
  final void Function(String messageId, Size size) onBubbleSizeChanged;
  final ValueChanged<String> onBubbleLayoutAnimationEnd;

  @override
  Widget build(BuildContext context) {
    final (
      attachmentsAligned: attachments,
      extrasAligned: extrasAligned,
      senderLabel: senderLabel,
    ) = _resolveTimelineMessageRowDecorations(
      context: context,
      currentItem: currentItem,
      previous: previous,
      messageId: messageModel.stanzaID,
      messageUser: messageUser,
      self: self,
      alignRight: alignRight,
      isSelected: isSelected,
      isSingleSelection: isSingleSelection,
      canReact: canReact,
      showRecipientCutout: showRecipientCutout,
      availableWidth: availableWidth,
      selectionExtrasPreferredMaxWidth: selectionExtrasPreferredMaxWidth,
      messageRowMaxWidth: messageRowMaxWidth,
      bubbleMaxWidthForLayout: shellData.bubbleMaxWidthForLayout,
      measuredBubbleWidth: measuredBubbleWidth,
      bubbleBottomCutoutPadding: shellData.bubbleBottomCutoutPadding,
      bubbleContentKey: bubbleContentData.bubbleContentKey,
      bubbleExtraChildren: bubbleContentData.bubbleExtraChildren,
      hasBubbleText: bubbleContentData.bubbleTextChildren.isNotEmpty,
      bubbleExtraConstraints: shellData.bubbleExtraConstraints,
      bubbleShadows: shellData.bubbleShadows,
      hasAvatarSlot: shellData.hasAvatarSlot,
      avatarContentInset: shellData.avatarContentInset,
      actionBar: actionBar,
      reactionManager: reactionManager,
      bubbleTopAnchorRegistry: bubbleTopAnchorRegistry,
      onBubbleTap: onBubbleTap,
    );
    return _ChatTimelineMessageRowView(
      hasEmailBody: messageModel.isEmailBacked,
      hasBubbleText: bubbleContentData.bubbleTextChildren.isNotEmpty,
      messageId: messageModel.stanzaID,
      rowKey: rowKey,
      readOnly: readOnly,
      alignRight: alignRight,
      isSingleSelection: isSingleSelection,
      messageRowMaxWidth: messageRowMaxWidth,
      bubblePreviewWidth: shellData.bubbleMaxWidthForLayout,
      replyPreviewMaxWidth: shellData.replyPreviewMaxWidth,
      outerPadding: shellData.outerPadding,
      bubble: bubbleWrapper?.call(shellData.bubble) ?? shellData.bubble,
      senderLabel: senderLabel,
      forwardedPreview: forwardedPreview,
      quotedPreview: quotedPreview,
      attachmentsAligned: attachments,
      extrasAligned: extrasAligned,
      showExtras: bubbleContentData.bubbleExtraChildren.isNotEmpty,
      bubbleRegionRegistry: bubbleRegionRegistry,
      bubbleTopAnchorRegistry: bubbleTopAnchorRegistry,
      selectionTapRegionGroup: selectionTapRegionGroup,
      takeMessageArrival: takeMessageArrival,
      onBubbleTap: onBubbleTap,
      contextMenuActions: contextMenuActions,
      onTapOutside: onTapOutside,
      onBubbleSizeChanged: (size) =>
          onBubbleSizeChanged(messageModel.stanzaID, size),
      onBubbleLayoutAnimationEnd: () =>
          onBubbleLayoutAnimationEnd(messageModel.stanzaID),
    );
  }
}
