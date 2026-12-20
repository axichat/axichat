// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

String? _historyItemKeyForMessage(
  List<ChatTimelineItem> items,
  String? messageId,
) {
  if (messageId == null) return null;
  for (final item in items) {
    if (item is ChatTimelineMessageItem &&
        (item.id == messageId || item.messageModel.stanzaID == messageId)) {
      return item.id;
    }
  }
  return null;
}

String? _initialHistoryItemKey({
  required List<ChatTimelineItem> items,
  required String? requestedMessageId,
  required String? unreadBoundaryMessageId,
}) {
  if (requestedMessageId != null &&
      requestedMessageId != ChatBloc.unreadDividerScrollTargetMessageId) {
    return _historyItemKeyForMessage(items, requestedMessageId);
  }
  final unread = _historyItemKeyForMessage(items, unreadBoundaryMessageId);
  if (unread != null) return unread;
  for (final item in items) {
    if (_isKeyboardHistoryItem(item)) return item.id;
  }
  return null;
}

class _ChatHistoryNavigation extends StatefulWidget {
  const _ChatHistoryNavigation({
    required this.items,
    required this.state,
    required this.onLoadEarlier,
    required this.child,
  });

  final List<ChatTimelineItem> items;
  final ChatState state;
  final Future<void> Function()? onLoadEarlier;
  final Widget child;

  @override
  State<_ChatHistoryNavigation> createState() => _ChatHistoryNavigationState();
}

class _ChatHistoryNavigationState extends State<_ChatHistoryNavigation> {
  final AxiPopoverController _menuController = AxiPopoverController();

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = _ChatHistoryScope.maybeOf(context);
    if (history == null) return widget.child;
    final l10n = context.l10n;
    final unread = _historyItemKeyForMessage(
      widget.items,
      widget.state.unreadBoundaryMessageId,
    );
    final latest = _initialHistoryItemKey(
      items: widget.items,
      requestedMessageId: null,
      unreadBoundaryMessageId: null,
    );
    final actions = <AxiMenuAction>[
      AxiMenuAction(
        key: 'history-first-unread',
        label: l10n.chatHistoryFirstUnread,
        onPressed: unread == null
            ? null
            : () => unawaited(history.controller.focusItem(unread)),
      ),
      AxiMenuAction(
        key: 'history-latest',
        label: l10n.chatHistoryLatest,
        onPressed: latest == null
            ? null
            : () => unawaited(history.controller.focusItem(latest)),
      ),
      AxiMenuAction(
        key: 'history-load-older',
        label: l10n.chatHistoryLoadOlder,
        loading: widget.state.loadEarlierStatus.isLoading,
        onPressed: widget.state.canLoadEarlier ? widget.onLoadEarlier : null,
      ),
      if (history.onWriteRequested != null)
        AxiMenuAction(
          key: 'history-write',
          label: l10n.chatHistoryWrite,
          onPressed: history.onWriteRequested,
        ),
    ];
    return Semantics(
      explicitChildNodes: true,
      customSemanticsActions: {
        for (final action in actions)
          if (action.enabled && !action.loading && action.onPressed != null)
            CustomSemanticsAction(label: action.label): action.onPressed!,
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.contextMenu):
              _menuController.show,
          const SingleActivator(LogicalKeyboardKey.f10, shift: true):
              _menuController.show,
        },
        child: AxiContextMenu(
          key: const ValueKey('chat-history-navigation'),
          controller: _menuController,
          items: [AxiMenu(actions: actions)],
          child: widget.child,
        ),
      ),
    );
  }
}

class _ChatConversationPane extends StatelessWidget {
  const _ChatConversationPane({
    required this.pinnedPanel,
    required this.timelineViewport,
    required this.bottomPane,
    this.searchPanel,
  });

  final Widget pinnedPanel;
  final Widget? searchPanel;
  final Widget timelineViewport;
  final Widget bottomPane;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        pinnedPanel,
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                if (searchPanel case final panel?)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math
                          .max(
                            context.sizing.listTileTwoLineMinHeight,
                            constraints.maxHeight -
                                context.sizing.listTileTwoLineMinHeight,
                          )
                          .clamp(0.0, constraints.maxHeight),
                    ),
                    child: SingleChildScrollView(primary: false, child: panel),
                  ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [timelineViewport, const AxiSnackBarViewport()],
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomPane,
      ],
    );
  }
}

class _ChatMainTimelineList extends StatelessWidget {
  const _ChatMainTimelineList({
    required this.typingIndicator,
    required this.items,
    required this.itemIndexById,
    required this.searchFiltering,
    required this.messageListOptions,
    required this.onRenderedMessagesChanged,
    required this.renderedMessagesHydrationKey,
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
    required this.shareRequestStatus,
    required this.copyEnabled,
    required this.bubbleRegionRegistry,
    required this.bubbleTopAnchorRegistry,
    required this.selectionTapRegionGroup,
    required this.unreadDividerKey,
    required this.onTimelineItemMounted,
    required this.onTimelineItemUnmounted,
    required this.onUserScrollIntent,
    required this.messageKeys,
    required this.bubbleWidthByMessageId,
    required this.takeMessageArrival,
    required this.isPinnedMessage,
    required this.isPinActionActiveMessage,
    required this.canTogglePinMessage,
    required this.isImportantMessage,
    required this.onTapOutsideRequested,
    required this.resolveViewData,
    required this.resolveInteractionData,
    required this.composeBubbleContent,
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
    required this.onBubbleSizeChanged,
    required this.onBubbleLayoutAnimationEnd,
    this.replyResolving = false,
    this.replyEnabled = true,
  });

  final Widget? typingIndicator;
  final List<ChatTimelineItem> items;
  final Map<String, int> itemIndexById;
  final bool searchFiltering;
  final MessageListOptions messageListOptions;
  final ValueChanged<List<Message>> onRenderedMessagesChanged;
  final Object? renderedMessagesHydrationKey;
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
  final RequestStatus shareRequestStatus;
  final bool copyEnabled;
  final _BubbleRegionRegistry bubbleRegionRegistry;
  final _BubbleRegionRegistry bubbleTopAnchorRegistry;
  final Object selectionTapRegionGroup;
  final GlobalKey unreadDividerKey;
  final ValueChanged<String> onTimelineItemMounted;
  final ValueChanged<String> onTimelineItemUnmounted;
  final VoidCallback onUserScrollIntent;
  final Map<String, GlobalKey> messageKeys;
  final Map<String, double> bubbleWidthByMessageId;
  final bool Function(String messageId) takeMessageArrival;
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
    List<chat_models.Chat> recipientCutoutParticipants,
    List<String> attachmentIds,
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
  final bool replyEnabled;
  final void Function(Message message, {bool replyAll}) onReplyRequested;
  final Future<void> Function(Message message) onForwardRequested;
  final Future<void> Function({
    required String fallbackText,
    required Message model,
    bool subjectOnly,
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
  final void Function(String messageId, Size size) onBubbleSizeChanged;
  final ValueChanged<String> onBubbleLayoutAnimationEnd;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.removePadding(
      context: context,
      removeLeft: true,
      removeRight: true,
      child: _ChatHistoryNavigation(
        items: items,
        state: state,
        onLoadEarlier: messageListOptions.onLoadEarlier,
        child: _ChatMessageList(
          typingIndicator: typingIndicator,
          items: items,
          itemIndexById: itemIndexById,
          showSearchResults: searchFiltering,
          initialItemKey: _initialHistoryItemKey(
            items: items,
            requestedMessageId: state.scrollTargetMessageId,
            unreadBoundaryMessageId: state.unreadBoundaryMessageId,
          ),
          scrollToBottomOptions: const ScrollToBottomOptions(),
          onRenderedMessagesChanged: onRenderedMessagesChanged,
          renderedMessagesHydrationKey: renderedMessagesHydrationKey,
          onTimelineItemMounted: onTimelineItemMounted,
          onTimelineItemUnmounted: onTimelineItemUnmounted,
          onUserScrollIntent: onUserScrollIntent,
          isLoadingEarlier: searchFiltering
              ? context.watch<ChatSearchCubit>().state.status.isLoading
              : state.loadEarlierStatus.isLoading,
          failed: searchFiltering
              ? context.watch<ChatSearchCubit>().state.status.isFailure
              : state.loadEarlierStatus.isFailure,
          exhausted:
              !searchFiltering &&
              !state.hasMoreLocalMessages &&
              state.xmppHistoryPaginationState ==
                  ChatHistoryPaginationSourceState.exhausted,
          itemBuilder: (currentItem, previous, next, visualOrder) =>
              _ChatTimelineItemView(
                currentItem: currentItem,
                previous: previous,
                next: next,
                visualOrder: visualOrder,
                state: state,
                chatEntity: chatEntity,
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
                selectionExtrasPreferredMaxWidth:
                    selectionExtrasPreferredMaxWidth,
                shareRequestStatus: shareRequestStatus,
                copyEnabled: copyEnabled,
                bubbleRegionRegistry: bubbleRegionRegistry,
                bubbleTopAnchorRegistry: bubbleTopAnchorRegistry,
                selectionTapRegionGroup: selectionTapRegionGroup,
                unreadDividerKey: unreadDividerKey,
                messageKeys: messageKeys,
                bubbleWidthByMessageId: bubbleWidthByMessageId,
                takeMessageArrival: takeMessageArrival,
                isPinnedMessage: isPinnedMessage,
                isPinActionActiveMessage: isPinActionActiveMessage,
                canTogglePinMessage: canTogglePinMessage,
                isImportantMessage: isImportantMessage,
                onTapOutsideRequested: onTapOutsideRequested,
                resolveViewData: resolveViewData,
                resolveInteractionData: resolveInteractionData,
                composeBubbleContent: composeBubbleContent,
                replyResolving: replyResolving,
                replyEnabled: replyEnabled,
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
                onBubbleSizeChanged: onBubbleSizeChanged,
                onBubbleLayoutAnimationEnd: onBubbleLayoutAnimationEnd,
              ),
          messageListOptions: messageListOptions,
          readOnly: true,
        ),
      ),
    );
  }
}
