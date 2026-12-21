// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

const String _chatCalendarPanelKeyPrefix = 'chat-calendar-';
const String _chatPanelKeyFallback = '';

class _RoomMembersDrawerContent extends StatelessWidget {
  const _RoomMembersDrawerContent({
    required this.chatId,
    required this.onInvite,
    required this.onAction,
    required this.onOpenDirectChat,
    required this.onChangeNickname,
    required this.onLeaveRoom,
    required this.onDestroyRoom,
    required this.onClose,
  });

  final String chatId;
  final Future<ChatMessageKey?> Function(String jid) onInvite;
  final Future<ChatMessageKey?> Function(
    String occupantId,
    MucModerationAction action,
    String actionLabel,
  )
  onAction;
  final Future<bool> Function(String jid) onOpenDirectChat;
  final Future<ChatMessageKey?> Function(String nickname) onChangeNickname;
  final Future<void> Function() onLeaveRoom;
  final Future<void> Function() onDestroyRoom;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      borderColor: Colors.transparent,
      shadows: const <BoxShadow>[],
      child: BlocBuilder<ChatBloc, ChatState>(
        builder: (context, state) {
          final l10n = context.l10n;
          final roomState = state.roomState;
          final canRefresh =
              state.chat?.chatId == chatId &&
              state.sessionMode.allowsRemoteActivity;
          if (!canRefresh ||
              roomState == null ||
              (!roomState.isReadyForMessaging &&
                  !roomState.hasJoinError &&
                  !roomState.hasTerminalExit)) {
            final loading = canRefresh && state.roomMembersStatus.isLoading;
            return AxiPinnedScrollView(
              fillViewport: true,
              header: AxiDialogHeader(
                title: Text(l10n.chatRoomMembers),
                onClose: onClose,
              ),
              body: Center(
                child: Padding(
                  padding: .all(context.spacing.m),
                  child: Column(
                    mainAxisSize: .min,
                    spacing: context.spacing.s,
                    children: [
                      Text(
                        loading
                            ? l10n.chatMembersLoadingEllipsis
                            : l10n.messageErrorServiceUnavailable,
                        textAlign: .center,
                        style: context.textTheme.muted,
                      ),
                      if (canRefresh)
                        AxiButton.primary(
                          loading: loading,
                          onPressed: loading
                              ? null
                              : () => context.read<ChatBloc>().add(
                                  const ChatRoomMembersOpened(),
                                ),
                          child: Text(l10n.commonRetry),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }
          return RoomMembersContent(
            roomState: roomState,
            memberSections: state.roomMemberSections,
            avatarUpdateInFlight: state.roomAvatarUpdateStatus.isLoading,
            canInvite:
                roomState.myAffiliation.isOwner ||
                roomState.myAffiliation.isAdmin ||
                roomState.myRole.isModerator,
            onInvite: onInvite,
            onAction: onAction,
            onOpenDirectChat: onOpenDirectChat,
            roomAvatarPath: state.chat?.avatarPath,
            roomTitle: state.chat?.title,
            onChangeNickname: onChangeNickname,
            onLeaveRoom: onLeaveRoom,
            onDestroyRoom: onDestroyRoom,
            currentNickname: roomState.selfNick,
            onClose: onClose,
          );
        },
      ),
    );
  }
}

class _ChatDetailsOverlay extends StatelessWidget {
  const _ChatDetailsOverlay({
    required this.onCloseRoute,
    required this.onAddRecipient,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.focusedTimelineMessageItem,
  });

  final VoidCallback onCloseRoute;
  final Future<bool> Function(chat_models.Chat chat)? onAddRecipient;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final ChatTimelineMessageItem? focusedTimelineMessageItem;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colorScheme.background,
      child: SafeArea(
        top: false,
        child: _ChatSubrouteShell(
          title: context.l10n.chatActionDetails,
          onCloseRoute: onCloseRoute,
          child: ChatMessageDetails(
            onAddRecipient: onAddRecipient,
            loadedEmailImageMessageIds: loadedEmailImageMessageIds,
            onEmailImagesApproved: onEmailImagesApproved,
            originalEmailContentKeys: originalEmailContentKeys,
            onOriginalEmailContentRequested: onOriginalEmailContentRequested,
            focusedTimelineMessageItem: focusedTimelineMessageItem,
          ),
        ),
      ),
    );
  }
}

class _ChatSubrouteShell extends StatelessWidget {
  const _ChatSubrouteShell({
    required this.title,
    required this.onCloseRoute,
    required this.child,
  });

  final String title;
  final VoidCallback onCloseRoute;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        _ChatIndexedHeader(title: title, onClose: onCloseRoute),
        Expanded(child: child),
      ],
    );
  }
}

class _ChatIndexedHeader extends StatelessWidget {
  const _ChatIndexedHeader({required this.title, required this.onClose});

  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final identityInset = _ChatHeaderLayout.of(context).identityInset;
    final startPadding = context.spacing.m;
    final leadingWidth = identityInset - startPadding;
    final close = AxiIconButton.ghost(
      iconData: LucideIcons.x,
      semanticLabel: context.l10n.commonClose,
      tooltip: context.l10n.commonClose,
      onPressed: onClose,
    );
    final heading = Semantics(
      container: true,
      header: true,
      child: AxiSelectionArea(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.pageTitleTextStyle,
        ),
      ),
    );
    if (leadingWidth < context.sizing.iconButtonTapTarget) {
      return AxiAppBar(
        showTitle: false,
        startInset: identityInset,
        leading: heading,
        trailing: close,
      );
    }
    return AxiAppBar(
      showTitle: false,
      expandHeight: true,
      startInset: startPadding,
      leading: Row(
        children: [
          SizedBox(
            width: leadingWidth,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: close,
            ),
          ),
          Expanded(child: heading),
        ],
      ),
    );
  }
}

class _ChatSettingsOverlay extends StatelessWidget {
  const _ChatSettingsOverlay({
    required this.onCloseRoute,
    required this.state,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onRenameContact,
    required this.blockAddress,
  });

  final VoidCallback onCloseRoute;
  final ChatState state;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final VoidCallback? onRenameContact;
  final String? blockAddress;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colorScheme.background,
      child: SafeArea(
        top: false,
        child: _ChatSubrouteShell(
          title: context.l10n.chatSettings,
          onCloseRoute: onCloseRoute,
          child: _ChatSettingsButtons(
            state: state,
            onViewFilterChanged: onViewFilterChanged,
            onNotificationBehaviorChanged: onNotificationBehaviorChanged,
            onRenameContact: onRenameContact,
          ),
        ),
      ),
    );
  }
}

class _ChatGalleryOverlay extends StatelessWidget {
  const _ChatGalleryOverlay({required this.chat, required this.onCloseRoute});

  final chat_models.Chat? chat;
  final VoidCallback onCloseRoute;

  @override
  Widget build(BuildContext context) {
    final currentChat = chat;
    if (currentChat == null) {
      return const SizedBox.shrink();
    }
    return BlocProvider(
      create: (context) {
        final settings = context.read<SettingsCubit>().state;
        final emailService = settings.endpointConfig.smtpEnabled
            ? context.read<EmailService>()
            : null;
        return AttachmentGalleryBloc(
          xmppService: context.read<XmppService>(),
          emailService: emailService,
          chatId: currentChat.chatId,
          showChatLabel: false,
          autoLoadEmailImages: settings.autoLoadEmailImages,
        );
      },
      child: ColoredBox(
        color: context.colorScheme.background,
        child: SafeArea(
          top: false,
          child: _ChatSubrouteShell(
            title: context.l10n.chatAttachmentTooltip,
            onCloseRoute: onCloseRoute,
            child: AttachmentGalleryView(
              chatOverride: currentChat,
              showChatLabel: false,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatImportantOverlay extends StatelessWidget {
  const _ChatImportantOverlay({
    required this.onMessageSelected,
    required this.onCloseRoute,
  });

  final ValueChanged<String> onMessageSelected;
  final VoidCallback onCloseRoute;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colorScheme.background,
      child: SafeArea(
        top: false,
        child: _ChatSubrouteShell(
          title: context.l10n.chatImportantMessagesTooltip,
          onCloseRoute: onCloseRoute,
          child: ImportantMessagesList(
            onPressed: (item) => onMessageSelected(item.messageReferenceId),
          ),
        ),
      ),
    );
  }
}

class _ChatCalendarOverlay extends StatelessWidget {
  const _ChatCalendarOverlay({
    super.key,
    required this.chat,
    required this.calendarAvailable,
    required this.active,
    required this.onCanHandleBackChanged,
  });

  final chat_models.Chat? chat;
  final bool calendarAvailable;
  final bool active;
  final ValueChanged<bool> onCanHandleBackChanged;

  @override
  Widget build(BuildContext context) {
    final currentChat = chat;
    if (!calendarAvailable || currentChat == null) {
      return const SizedBox.shrink();
    }
    return ColoredBox(
      color: context.colorScheme.background,
      child: SafeArea(
        top: false,
        child: _ChatCalendarPanel(
          chat: currentChat,
          active: active,
          onCanHandleBackChanged: onCanHandleBackChanged,
        ),
      ),
    );
  }
}

class _ChatCalendarOverlayVisibility extends StatefulWidget {
  const _ChatCalendarOverlayVisibility({
    required this.visible,
    required this.duration,
    required this.child,
  });

  final bool visible;
  final Duration duration;
  final Widget child;

  @override
  State<_ChatCalendarOverlayVisibility> createState() =>
      _ChatCalendarOverlayVisibilityState();
}

class _ChatCalendarOverlayVisibilityState
    extends State<_ChatCalendarOverlayVisibility>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.visible ? 1 : 0,
  );

  @override
  void didUpdateWidget(_ChatCalendarOverlayVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible == widget.visible &&
        oldWidget.duration == widget.duration) {
      return;
    }
    _controller.duration = widget.duration;
    if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: AxiPageTransition.vertical(
      platform: defaultTargetPlatform,
      animation: _controller,
      secondaryAnimation: const AlwaysStoppedAnimation(0.0),
      child: widget.child,
    ),
    builder: (_, child) => AxiPaneSlot(
      visible: !_controller.isDismissed,
      active: widget.visible,
      child: child!,
    ),
  );
}

class _ChatRouteOverlayStack extends StatelessWidget {
  const _ChatRouteOverlayStack({
    required this.chatMainBody,
    required this.onCloseRoute,
    required this.currentRoute,
    required this.previousRoute,
    required this.chatEntity,
    required this.calendarAvailable,
    required this.state,
    required this.focusedTimelineMessageItem,
    required this.blockAddress,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.onAddRecipientFromChat,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onRenameContact,
    required this.onImportantMessageSelected,
    required this.chatCalendarSurfaceActive,
    required this.onChatCalendarCanHandleBackChanged,
  });

  final Widget chatMainBody;
  final VoidCallback onCloseRoute;
  final ChatRouteIndex currentRoute;
  final ChatRouteIndex previousRoute;
  final chat_models.Chat? chatEntity;
  final bool calendarAvailable;
  final ChatState state;
  final ChatTimelineMessageItem? focusedTimelineMessageItem;
  final String? blockAddress;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final Future<bool> Function(chat_models.Chat chat)? onAddRecipientFromChat;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final Future<void> Function()? onRenameContact;
  final ValueChanged<String> onImportantMessageSelected;
  final bool chatCalendarSurfaceActive;
  final ValueChanged<bool> onChatCalendarCanHandleBackChanged;

  @override
  Widget build(BuildContext context) {
    final platform = defaultTargetPlatform;
    final chatRouteKey = ValueKey<ChatRouteIndex>(currentRoute);
    final overlayDuration =
        axiMobilePageMotionEnabled(platform: platform) &&
            !context.reduceOrnamentalMotion
        ? baseAnimationDuration
        : Duration.zero;
    return Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: currentRoute.allowsChatInteraction,
          child: ExcludeFocus(
            excluding: !currentRoute.allowsChatInteraction,
            child: ExcludeSemantics(
              excluding: !currentRoute.allowsChatInteraction,
              child: chatMainBody,
            ),
          ),
        ),
        AxiIosEdgeSwipeDismiss(
          enabled: currentRoute.isDismissibleSubroute,
          onDismissRequested: () {
            onCloseRoute();
            return true;
          },
          child: PageTransitionSwitcher(
            reverse:
                previousRoute.isDismissibleSubroute &&
                !currentRoute.isDismissibleSubroute,
            duration: overlayDuration,
            layoutBuilder: (entries) =>
                Stack(fit: StackFit.expand, children: entries),
            transitionBuilder: (child, animation, secondaryAnimation) {
              final route = (child.key! as ValueKey<ChatRouteIndex>).value;
              return AxiPaneSlot(
                visible: true,
                active: route == currentRoute,
                child: route.isDismissibleSubroute
                    ? AxiPageTransition.horizontal(
                        platform: platform,
                        animation: animation,
                        secondaryAnimation: secondaryAnimation,
                        child: child,
                      )
                    : child,
              );
            },
            child: KeyedSubtree(
              key: chatRouteKey,
              child: _ChatRouteOverlayChild(
                currentRoute: currentRoute,
                onCloseRoute: onCloseRoute,
                chatEntity: chatEntity,
                state: state,
                focusedTimelineMessageItem: focusedTimelineMessageItem,
                blockAddress: blockAddress,
                loadedEmailImageMessageIds: loadedEmailImageMessageIds,
                onEmailImagesApproved: onEmailImagesApproved,
                originalEmailContentKeys: originalEmailContentKeys,
                onOriginalEmailContentRequested:
                    onOriginalEmailContentRequested,
                onAddRecipientFromChat: onAddRecipientFromChat,
                onViewFilterChanged: onViewFilterChanged,
                onNotificationBehaviorChanged: onNotificationBehaviorChanged,
                onRenameContact: onRenameContact,
                onImportantMessageSelected: onImportantMessageSelected,
              ),
            ),
          ),
        ),
        _ChatCalendarOverlayVisibility(
          visible: currentRoute.isCalendar,
          duration: overlayDuration,
          child: _ChatCalendarOverlay(
            key: ValueKey(
              '$_chatCalendarPanelKeyPrefix${chatEntity?.chatId ?? _chatPanelKeyFallback}',
            ),
            chat: chatEntity,
            calendarAvailable: calendarAvailable,
            active: chatCalendarSurfaceActive && currentRoute.isCalendar,
            onCanHandleBackChanged: onChatCalendarCanHandleBackChanged,
          ),
        ),
      ],
    );
  }
}

class _ChatRouteOverlayChild extends StatelessWidget {
  const _ChatRouteOverlayChild({
    required this.currentRoute,
    required this.onCloseRoute,
    required this.chatEntity,
    required this.state,
    required this.focusedTimelineMessageItem,
    required this.blockAddress,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.onAddRecipientFromChat,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onRenameContact,
    required this.onImportantMessageSelected,
  });

  final ChatRouteIndex currentRoute;
  final VoidCallback onCloseRoute;
  final chat_models.Chat? chatEntity;
  final ChatState state;
  final ChatTimelineMessageItem? focusedTimelineMessageItem;
  final String? blockAddress;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final Future<bool> Function(chat_models.Chat chat)? onAddRecipientFromChat;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final Future<void> Function()? onRenameContact;
  final ValueChanged<String> onImportantMessageSelected;

  @override
  Widget build(BuildContext context) {
    return switch (currentRoute) {
      ChatRouteIndex.main => const SizedBox.expand(),
      ChatRouteIndex.search => const SizedBox.expand(),
      ChatRouteIndex.details => _ChatDetailsOverlay(
        onCloseRoute: onCloseRoute,
        onAddRecipient: onAddRecipientFromChat,
        loadedEmailImageMessageIds: loadedEmailImageMessageIds,
        onEmailImagesApproved: onEmailImagesApproved,
        originalEmailContentKeys: originalEmailContentKeys,
        onOriginalEmailContentRequested: onOriginalEmailContentRequested,
        focusedTimelineMessageItem: focusedTimelineMessageItem,
      ),
      ChatRouteIndex.settings => _ChatSettingsOverlay(
        onCloseRoute: onCloseRoute,
        state: state,
        onViewFilterChanged: onViewFilterChanged,
        onNotificationBehaviorChanged: onNotificationBehaviorChanged,
        onRenameContact: onRenameContact,
        blockAddress: blockAddress,
      ),
      ChatRouteIndex.important => _ChatImportantOverlay(
        onMessageSelected: onImportantMessageSelected,
        onCloseRoute: onCloseRoute,
      ),
      ChatRouteIndex.gallery => _ChatGalleryOverlay(
        chat: chatEntity,
        onCloseRoute: onCloseRoute,
      ),
      ChatRouteIndex.calendar => const SizedBox.expand(),
    };
  }
}
