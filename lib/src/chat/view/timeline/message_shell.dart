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
  required bool resendLoading,
  required bool providerSpamUpdating,
  required bool sendingAvailable,
  required bool readOnly,
  required bool self,
  required bool multiSelectActive,
  required bool canTogglePins,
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
  bool replyResolving = false,
  required void Function(Message message, {bool replyAll}) onReplyRequested,
  required Future<void> Function(Message message) onForwardRequested,
  required Future<void> Function({
    required String fallbackText,
    required Message model,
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
  final canDelete = !readOnly || chatEntity?.isDetachedArchive == true;
  final deleteFromMailbox =
      messageModel.isEmailBacked &&
      messageModel.deltaMsgId != null &&
      chatEntity?.isDetachedArchive != true;
  final actionBar = _MessageActionBar(
    onReply: callbacks.onReply,
    onForward: callbacks.onForward,
    onCopy: callbacks.onCopy,
    onShare: callbacks.onShare,
    shareStatus: shareRequestStatus,
    onAddToCalendar: callbacks.onAddToCalendar,
    onDetails: callbacks.onDetails,
    deleteLabel: deleteFromMailbox
        ? l10n.chatDeleteEmail
        : l10n.chatDeleteForMe,
    onDelete: !canDelete || deletionPending
        ? null
        : () => unawaited(onDeleteRequested(messageModel)),
    deletionPending: deletionPending,
    replyLoading: callbacks.replyLoading,
    onResend: callbacks.onResend,
    resendUsesSendAgainLabel: callbacks.resendUsesSendAgainLabel,
    resendLoading: callbacks.resendLoading,
    onEdit: callbacks.onEdit,
    isImportant: isImportant,
    onAddToFolder: callbacks.onAddToFolder,
    pinDisabled: callbacks.pinDisabled,
    pinLoading: callbacks.pinLoading,
    onPinToggle: callbacks.onPinToggle,
    isPinActionActive: isPinActionActive,
    onRevokeInvite: callbacks.onRevokeInvite,
  );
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
      : <AxiMenuAction>[
          if (!readOnly && !self && messageModel.isEmailBacked)
            AxiMenuAction(
              key: (detailId, 'provider-spam'),
              label:
                  messageModel.providerSpamMoveTarget != null &&
                      !messageModel.providerSpamMoveFailed
                  ? l10n.providerSpamMoveQueued
                  : messageModel.providerSpam
                  ? l10n.providerSpamNotSpam
                  : l10n.providerSpamMoveToSpam,
              icon: LucideIcons.shieldAlert,
              loading: providerSpamUpdating,
              enabled:
                  !providerSpamUpdating &&
                  messageModel.providerSpamCanMove &&
                  (messageModel.providerSpamMoveTarget == null ||
                      messageModel.providerSpamMoveFailed),
              onPressed:
                  providerSpamUpdating ||
                      !messageModel.providerSpamCanMove ||
                      (messageModel.providerSpamMoveTarget != null &&
                          !messageModel.providerSpamMoveFailed)
                  ? null
                  : () => context.read<ChatBloc>().add(
                      ChatProviderSpamRequested(
                        chatId: messageModel.chatId,
                        stanzaId: messageModel.stanzaID,
                        spam: !messageModel.providerSpam,
                      ),
                    ),
            ),
          if (canDelete)
            AxiMenuAction(
              key: (detailId, 'delete-for-me'),
              label: deleteFromMailbox
                  ? l10n.chatDeleteEmail
                  : l10n.chatDeleteForMe,
              icon: LucideIcons.trash2,
              destructive: true,
              enabled: !deletionPending,
              onPressed: deletionPending
                  ? null
                  : () => unawaited(onDeleteRequested(messageModel)),
            ),
          if (callbacks.onResend != null)
            AxiMenuAction(
              key: (detailId, 'resend'),
              loading: callbacks.resendLoading,
              label: callbacks.resendUsesSendAgainLabel
                  ? l10n.chatActionSendAgain
                  : l10n.chatActionResend,
              icon: LucideIcons.repeat,
              enabled: !callbacks.resendLoading,
              leading: callbacks.resendLoading
                  ? const AxiProgressIndicator()
                  : null,
              onPressed: callbacks.resendLoading ? null : callbacks.onResend,
            ),
          if (callbacks.onReply != null || callbacks.replyLoading)
            AxiMenuAction(
              key: (detailId, 'reply'),
              loading: callbacks.replyLoading,
              label: l10n.chatActionReply,
              icon: LucideIcons.reply,
              enabled: !callbacks.replyLoading && callbacks.onReply != null,
              leading: callbacks.replyLoading
                  ? const AxiProgressIndicator()
                  : null,
              onPressed: callbacks.replyLoading ? null : callbacks.onReply,
            ),
          if (messageModel.isEmailBacked && callbacks.onReply != null)
            AxiMenuAction(
              key: (detailId, 'reply-all'),
              label: l10n.chatActionReplyAll,
              icon: LucideIcons.replyAll,
              enabled: !callbacks.replyLoading,
              onPressed: callbacks.replyLoading
                  ? null
                  : () => onReplyRequested(messageModel, replyAll: true),
            ),
          if (callbacks.onForward != null)
            AxiMenuAction(
              key: (detailId, 'forward'),
              label: l10n.chatActionForward,
              icon: LucideIcons.forward,
              onPressed: callbacks.onForward,
            ),
          if (callbacks.onEdit != null)
            AxiMenuAction(
              key: (detailId, 'edit'),
              label: l10n.chatActionEdit,
              icon: LucideIcons.pencilLine,
              onPressed: callbacks.onEdit,
            ),
          if (callbacks.onRevokeInvite != null)
            AxiMenuAction(
              key: (detailId, 'revoke-invite'),
              label: l10n.chatActionRevoke,
              icon: LucideIcons.ban,
              destructive: true,
              onPressed: callbacks.onRevokeInvite,
            ),
          if (callbacks.onAddToFolder != null)
            AxiMenuAction(
              key: (detailId, 'add-to-folder'),
              label: l10n.chatAddMessageToFolder,
              icon: LucideIcons.folderPlus,
              onPressed: callbacks.onAddToFolder,
            ),
          if (callbacks.onPinToggle != null ||
              callbacks.pinLoading ||
              callbacks.pinDisabled)
            AxiMenuAction(
              key: (detailId, 'toggle-pin'),
              loading: callbacks.pinLoading,
              label: isPinActionActive
                  ? l10n.chatUnpinMessage
                  : l10n.chatPinMessage,
              icon: isPinActionActive ? LucideIcons.pinOff : LucideIcons.pin,
              enabled:
                  !callbacks.pinLoading &&
                  !callbacks.pinDisabled &&
                  callbacks.onPinToggle != null,
              leading: callbacks.pinLoading
                  ? const AxiProgressIndicator()
                  : null,
              onPressed: callbacks.pinLoading || callbacks.pinDisabled
                  ? null
                  : callbacks.onPinToggle,
            ),
          AxiMenuAction(
            key: (detailId, 'copy'),
            label: l10n.chatActionCopy,
            icon: LucideIcons.copy,
            onPressed: callbacks.onCopy,
          ),
          AxiMenuAction(
            key: (detailId, 'share'),
            loading: shareRequestStatus.isLoading,
            label: l10n.chatActionShare,
            icon: LucideIcons.share2,
            enabled: !shareRequestStatus.isLoading,
            leading: shareRequestStatus.isLoading
                ? const AxiProgressIndicator()
                : null,
            onPressed: shareRequestStatus.isLoading ? null : callbacks.onShare,
          ),
          AxiMenuAction(
            key: (detailId, 'add-to-calendar'),
            label: l10n.chatActionAddToCalendar,
            icon: LucideIcons.calendarPlus,
            onPressed: callbacks.onAddToCalendar,
          ),
          AxiMenuAction(
            key: (detailId, 'details'),
            label: l10n.chatActionDetails,
            icon: LucideIcons.info,
            onPressed: callbacks.onDetails,
          ),
        ];
  return (
    actionBar: actionBar,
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
      : _ChatTimelineMessageExtrasView(
          alignRight: alignRight,
          isSelected: isSelected,
          bubbleBottomCutoutPadding: bubbleBottomCutoutPadding,
          bubbleContentKey: bubbleContentKey,
          bubbleExtraChildren: bubbleExtraChildren,
          bubbleExtraConstraints: bubbleExtraConstraints,
          extraShadows: bubbleShadows,
          onTap: onBubbleTap,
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
    required this.animate,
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
    required this.onRecipientTap,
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
  final bool animate;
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
    List<chat_models.Chat> replyParticipants,
    List<chat_models.Chat> recipientCutoutParticipants,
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
  final void Function(chat_models.Chat chat) onRecipientTap;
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
      onRecipientTap: onRecipientTap,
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
      animate: animate,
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
    required this.animate,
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
  final bool animate;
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
      animate: animate,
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
