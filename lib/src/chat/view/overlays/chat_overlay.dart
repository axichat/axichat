// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

const String _chatCalendarPanelKeyPrefix = 'chat-calendar-';
const String _chatPanelKeyFallback = '';
const Curve _chatOverlayFadeCurve = Curves.easeOutCubic;
const Offset _chatCalendarSlideOffset = Offset(0.0, 0.04);
const double _chatCalendarTransitionVisibleValue = 1.0;
const double _chatCalendarTransitionHiddenValue = 0.0;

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
      padding: EdgeInsets.zero,
      borderColor: Colors.transparent,
      shadows: const <BoxShadow>[],
      child: BlocBuilder<ChatBloc, ChatState>(
        builder: (context, state) {
          final l10n = context.l10n;
          if (state.chat?.chatId != chatId) {
            return AxiDialogScaffold.sections(
              header: AxiDialogHeader(
                title: Text(l10n.chatRoomMembers),
                onClose: onClose,
              ),
              sections: [
                AxiModalSection(
                  child: AxiErrorText(l10n.messageErrorServiceUnavailable),
                ),
              ],
            );
          }
          final roomState = state.roomState;
          if (roomState == null ||
              (!roomState.isReadyForMessaging &&
                  !roomState.hasJoinError &&
                  !roomState.hasTerminalExit)) {
            final colors = context.colorScheme;
            final textTheme = context.textTheme;
            final spacing = context.spacing;
            return AxiDialogScaffold.sections(
              header: AxiDialogHeader(
                title: Text(l10n.chatRoomMembers),
                onClose: onClose,
              ),
              sections: [
                AxiModalSection(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AxiProgressIndicator(
                        color: colors.foreground,
                        semanticsLabel: l10n.chatMembersLoading,
                      ),
                      SizedBox(height: spacing.s),
                      Text(
                        l10n.chatMembersLoadingEllipsis,
                        style: textTheme.muted.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
  final Future<bool> Function(chat_models.Chat chat) onAddRecipient;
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
    this.leadingCloseButton = false,
  });

  final String title;
  final VoidCallback onCloseRoute;
  final Widget child;
  final bool leadingCloseButton;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChatIndexedHeader(
          title: title,
          onClose: onCloseRoute,
          leadingCloseButton: leadingCloseButton,
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _ChatIndexedHeader extends StatelessWidget {
  const _ChatIndexedHeader({
    required this.title,
    required this.onClose,
    this.leadingCloseButton = false,
  });

  final String title;
  final VoidCallback onClose;
  final bool leadingCloseButton;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    if (leadingCloseButton) {
      return AxiAppBar(
        showTitle: false,
        leading: Row(
          children: [
            AxiIconButton.ghost(
              iconData: LucideIcons.x,
              semanticLabel: context.l10n.commonClose,
              tooltip: context.l10n.commonClose,
              onPressed: onClose,
            ),
            SizedBox(width: spacing.s),
            Expanded(
              child: AxiSelectionArea(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.pageTitleTextStyle,
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (context.designMode.isRefined) {
      return AxiAppBar(
        showTitle: false,
        startInset: _ChatHeaderLayout.of(context).titleInset,
        leading: AxiSelectionArea(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.pageTitleTextStyle,
          ),
        ),
        trailing: AxiIconButton.ghost(
          iconData: LucideIcons.x,
          semanticLabel: context.l10n.commonClose,
          tooltip: context.l10n.commonClose,
          onPressed: onClose,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: SizedBox(
        height: context.sizing.appBarHeight,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: spacing.m),
          child: Row(
            children: [
              AxiIconButton.ghost(
                iconData: LucideIcons.x,
                semanticLabel: context.l10n.commonClose,
                tooltip: context.l10n.commonClose,
                onPressed: onClose,
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: AxiSelectionArea(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.pageTitleTextStyle,
                  ),
                ),
              ),
            ],
          ),
        ),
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
    required this.onSpamToggle,
    required this.onRenameContact,
    required this.isChatBlocked,
    required this.blocklistEntry,
    required this.blockAddress,
  });

  final VoidCallback onCloseRoute;
  final ChatState state;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final ValueChanged<bool> onSpamToggle;
  final VoidCallback? onRenameContact;
  final bool isChatBlocked;
  final BlocklistEntry? blocklistEntry;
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
          leadingCloseButton: true,
          child: _ChatSettingsButtons(
            state: state,
            onViewFilterChanged: onViewFilterChanged,
            onNotificationBehaviorChanged: onNotificationBehaviorChanged,
            onSpamToggle: onSpamToggle,
            onRenameContact: onRenameContact,
            isChatBlocked: isChatBlocked,
            blocklistEntry: blocklistEntry,
            blockAddress: blockAddress,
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
          chatOverride: currentChat,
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
    required this.surfacePopEnabled,
    required this.active,
    required this.onCanHandleBackChanged,
  });

  final chat_models.Chat? chat;
  final bool calendarAvailable;
  final bool surfacePopEnabled;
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
          calendarAvailable: calendarAvailable,
          surfacePopEnabled: surfacePopEnabled,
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
    required this.curve,
    required this.useDesktopFade,
    required this.child,
  });

  final bool visible;
  final Duration duration;
  final Curve curve;
  final bool useDesktopFade;
  final Widget child;

  @override
  State<_ChatCalendarOverlayVisibility> createState() =>
      _ChatCalendarOverlayVisibilityState();
}

class _ChatCalendarOverlayVisibilityState
    extends State<_ChatCalendarOverlayVisibility>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller0 = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.visible
        ? _chatCalendarTransitionVisibleValue
        : _chatCalendarTransitionHiddenValue,
  );

  late CurvedAnimation curve0 = CurvedAnimation(
    parent: controller0,
    curve: widget.curve,
    reverseCurve: widget.curve,
  );

  late Animation<double> opacity = curve0;
  late Animation<Offset> slide = Tween<Offset>(
    begin: _chatCalendarSlideOffset,
    end: Offset.zero,
  ).animate(curve0);

  @override
  void didUpdateWidget(_ChatCalendarOverlayVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      controller0.duration = widget.duration;
      syncVisibility();
    }
    if (oldWidget.curve != widget.curve) {
      curve0 = CurvedAnimation(
        parent: controller0,
        curve: widget.curve,
        reverseCurve: widget.curve,
      );
      opacity = curve0;
      slide = Tween<Offset>(
        begin: _chatCalendarSlideOffset,
        end: Offset.zero,
      ).animate(curve0);
    }
    if (oldWidget.visible != widget.visible) {
      syncVisibility();
    }
  }

  void syncVisibility() {
    final double target = widget.visible
        ? _chatCalendarTransitionVisibleValue
        : _chatCalendarTransitionHiddenValue;
    if (widget.duration == Duration.zero) {
      controller0
        ..stop()
        ..value = target;
      return;
    }
    controller0.animateTo(
      target,
      duration: widget.duration,
      curve: Curves.linear,
    );
  }

  @override
  void dispose() {
    controller0.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool visible = widget.visible;
    final Widget transitionChild = widget.useDesktopFade
        ? FadeTransition(opacity: opacity, child: widget.child)
        : SlideTransition(
            position: slide,
            child: FadeScaleTransition(animation: opacity, child: widget.child),
          );
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(excluding: !visible, child: transitionChild),
    );
  }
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
    required this.canRenameContact,
    required this.isChatBlocked,
    required this.chatBlocklistEntry,
    required this.blockAddress,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.onAddRecipientFromChat,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onSpamToggle,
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
  final bool canRenameContact;
  final bool isChatBlocked;
  final BlocklistEntry? chatBlocklistEntry;
  final String? blockAddress;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final Future<bool> Function(chat_models.Chat chat) onAddRecipientFromChat;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final Future<void> Function({required bool sendToSpam}) onSpamToggle;
  final Future<void> Function()? onRenameContact;
  final ValueChanged<String> onImportantMessageSelected;
  final bool chatCalendarSurfaceActive;
  final ValueChanged<bool> onChatCalendarCanHandleBackChanged;

  @override
  Widget build(BuildContext context) {
    final isDesktopPlatform =
        EnvScope.maybeOf(context)?.isDesktopPlatform ?? false;
    final platform = defaultTargetPlatform;
    final isLeavingToMain = currentRoute.isMain && !previousRoute.isMain;
    final isOverlaySwap = !currentRoute.isMain && !previousRoute.isMain;
    final isCalendarEnter = currentRoute.isCalendar;
    final chatRouteKey = ValueKey<ChatRouteIndex>(currentRoute);
    final overlayDuration = axiMobilePageMotionEnabled(platform: platform)
        ? baseAnimationDuration
        : Duration.zero;
    return Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: currentRoute.allowsChatInteraction,
          child: chatMainBody,
        ),
        AxiIosEdgeSwipeDismiss(
          enabled: currentRoute.isDismissibleSubroute,
          onDismissRequested: () {
            onCloseRoute();
            return true;
          },
          child: _ChatRouteOverlaySwitcher(
            currentRoute: currentRoute,
            onCloseRoute: onCloseRoute,
            chatEntity: chatEntity,
            state: state,
            focusedTimelineMessageItem: focusedTimelineMessageItem,
            canRenameContact: canRenameContact,
            isChatBlocked: isChatBlocked,
            chatBlocklistEntry: chatBlocklistEntry,
            blockAddress: blockAddress,
            loadedEmailImageMessageIds: loadedEmailImageMessageIds,
            onEmailImagesApproved: onEmailImagesApproved,
            originalEmailContentKeys: originalEmailContentKeys,
            onOriginalEmailContentRequested: onOriginalEmailContentRequested,
            onAddRecipientFromChat: onAddRecipientFromChat,
            onViewFilterChanged: onViewFilterChanged,
            onNotificationBehaviorChanged: onNotificationBehaviorChanged,
            onSpamToggle: onSpamToggle,
            onRenameContact: onRenameContact,
            onImportantMessageSelected: onImportantMessageSelected,
            chatRouteKey: chatRouteKey,
            isLeavingToMain: isLeavingToMain,
            isOverlaySwap: isOverlaySwap,
            isCalendarEnter: isCalendarEnter,
            isDesktopPlatform: isDesktopPlatform,
            platform: platform,
            overlayDuration: overlayDuration,
          ),
        ),
        _ChatCalendarOverlayVisibility(
          visible: currentRoute.isCalendar,
          duration: overlayDuration,
          curve: _chatOverlayFadeCurve,
          useDesktopFade: isDesktopPlatform,
          child: _ChatCalendarOverlay(
            key: ValueKey(
              '$_chatCalendarPanelKeyPrefix${chatEntity?.chatId ?? _chatPanelKeyFallback}',
            ),
            chat: chatEntity,
            calendarAvailable: calendarAvailable,
            surfacePopEnabled: currentRoute.isCalendar,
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
    required this.canRenameContact,
    required this.isChatBlocked,
    required this.chatBlocklistEntry,
    required this.blockAddress,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.onAddRecipientFromChat,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onSpamToggle,
    required this.onRenameContact,
    required this.onImportantMessageSelected,
  });

  final ChatRouteIndex currentRoute;
  final VoidCallback onCloseRoute;
  final chat_models.Chat? chatEntity;
  final ChatState state;
  final ChatTimelineMessageItem? focusedTimelineMessageItem;
  final bool canRenameContact;
  final bool isChatBlocked;
  final BlocklistEntry? chatBlocklistEntry;
  final String? blockAddress;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final Future<bool> Function(chat_models.Chat chat) onAddRecipientFromChat;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final Future<void> Function({required bool sendToSpam}) onSpamToggle;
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
        onSpamToggle: (sendToSpam) => onSpamToggle(sendToSpam: sendToSpam),
        onRenameContact: canRenameContact ? onRenameContact : null,
        isChatBlocked: isChatBlocked,
        blocklistEntry: chatBlocklistEntry,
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

class _ChatRouteOverlaySwitcher extends StatelessWidget {
  const _ChatRouteOverlaySwitcher({
    required this.currentRoute,
    required this.onCloseRoute,
    required this.chatEntity,
    required this.state,
    required this.focusedTimelineMessageItem,
    required this.canRenameContact,
    required this.isChatBlocked,
    required this.chatBlocklistEntry,
    required this.blockAddress,
    required this.loadedEmailImageMessageIds,
    required this.onEmailImagesApproved,
    required this.originalEmailContentKeys,
    required this.onOriginalEmailContentRequested,
    required this.onAddRecipientFromChat,
    required this.onViewFilterChanged,
    required this.onNotificationBehaviorChanged,
    required this.onSpamToggle,
    required this.onRenameContact,
    required this.onImportantMessageSelected,
    required this.chatRouteKey,
    required this.isLeavingToMain,
    required this.isOverlaySwap,
    required this.isCalendarEnter,
    required this.isDesktopPlatform,
    required this.platform,
    required this.overlayDuration,
  });

  final ChatRouteIndex currentRoute;
  final VoidCallback onCloseRoute;
  final chat_models.Chat? chatEntity;
  final ChatState state;
  final ChatTimelineMessageItem? focusedTimelineMessageItem;
  final bool canRenameContact;
  final bool isChatBlocked;
  final BlocklistEntry? chatBlocklistEntry;
  final String? blockAddress;
  final Set<String> loadedEmailImageMessageIds;
  final ValueChanged<String> onEmailImagesApproved;
  final Set<String> originalEmailContentKeys;
  final Future<void> Function(BuildContext context, String contentKey)
  onOriginalEmailContentRequested;
  final Future<bool> Function(chat_models.Chat chat) onAddRecipientFromChat;
  final ValueChanged<MessageTimelineFilter> onViewFilterChanged;
  final ValueChanged<ChatNotificationBehavior?> onNotificationBehaviorChanged;
  final Future<void> Function({required bool sendToSpam}) onSpamToggle;
  final Future<void> Function()? onRenameContact;
  final ValueChanged<String> onImportantMessageSelected;
  final ValueKey<ChatRouteIndex> chatRouteKey;
  final bool isLeavingToMain;
  final bool isOverlaySwap;
  final bool isCalendarEnter;
  final bool isDesktopPlatform;
  final TargetPlatform platform;
  final Duration overlayDuration;

  @override
  Widget build(BuildContext context) {
    return PageTransitionSwitcher(
      reverse: isLeavingToMain,
      duration: overlayDuration,
      layoutBuilder: (entries) =>
          Stack(fit: StackFit.expand, children: entries),
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        final childRouteKey = child.key! as ValueKey<ChatRouteIndex>;
        return _ChatRouteOverlayTransition(
          primaryAnimation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          isLeavingToMain: isLeavingToMain,
          isOverlaySwap: isOverlaySwap,
          isCalendarEnter: isCalendarEnter,
          isDesktopPlatform: isDesktopPlatform,
          currentRoute: currentRoute,
          childRoute: childRouteKey.value,
          platform: platform,
          child: child,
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
          canRenameContact: canRenameContact,
          isChatBlocked: isChatBlocked,
          chatBlocklistEntry: chatBlocklistEntry,
          blockAddress: blockAddress,
          loadedEmailImageMessageIds: loadedEmailImageMessageIds,
          onEmailImagesApproved: onEmailImagesApproved,
          originalEmailContentKeys: originalEmailContentKeys,
          onOriginalEmailContentRequested: onOriginalEmailContentRequested,
          onAddRecipientFromChat: onAddRecipientFromChat,
          onViewFilterChanged: onViewFilterChanged,
          onNotificationBehaviorChanged: onNotificationBehaviorChanged,
          onSpamToggle: onSpamToggle,
          onRenameContact: onRenameContact,
          onImportantMessageSelected: onImportantMessageSelected,
        ),
      ),
    );
  }
}

class _ChatRouteOverlayTransition extends StatelessWidget {
  const _ChatRouteOverlayTransition({
    required this.child,
    required this.primaryAnimation,
    required this.secondaryAnimation,
    required this.isLeavingToMain,
    required this.isOverlaySwap,
    required this.isCalendarEnter,
    required this.isDesktopPlatform,
    required this.currentRoute,
    required this.childRoute,
    required this.platform,
  });

  final Widget child;
  final Animation<double> primaryAnimation;
  final Animation<double> secondaryAnimation;
  final bool isLeavingToMain;
  final bool isOverlaySwap;
  final bool isCalendarEnter;
  final bool isDesktopPlatform;
  final ChatRouteIndex currentRoute;
  final ChatRouteIndex childRoute;
  final TargetPlatform platform;

  @override
  Widget build(BuildContext context) {
    final isExiting = childRoute != currentRoute;
    final enterAnimation = CurvedAnimation(
      parent: primaryAnimation,
      curve: _chatOverlayFadeCurve,
      reverseCurve: Curves.easeInCubic,
    );
    final exitAnimation = CurvedAnimation(
      parent: isLeavingToMain ? primaryAnimation : secondaryAnimation,
      curve: _chatOverlayFadeCurve,
      reverseCurve: Curves.easeInCubic,
    );
    if (_usesPlatformPageTransition()) {
      final transitioned = AxiPageTransition.horizontal(
        platform: platform,
        animation: primaryAnimation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
      return IgnorePointer(
        ignoring: isExiting,
        child: ExcludeSemantics(excluding: isExiting, child: transitioned),
      );
    }
    if (isExiting) {
      final exiting = isOverlaySwap
          ? child
          : FadeTransition(opacity: exitAnimation, child: child);
      return IgnorePointer(
        ignoring: true,
        child: ExcludeSemantics(excluding: true, child: exiting),
      );
    }
    final entering = isCalendarEnter
        ? (isDesktopPlatform
              ? FadeTransition(opacity: enterAnimation, child: child)
              : SlideTransition(
                  position: Tween<Offset>(
                    begin: _chatCalendarSlideOffset,
                    end: Offset.zero,
                  ).animate(enterAnimation),
                  child: FadeScaleTransition(
                    animation: enterAnimation,
                    child: child,
                  ),
                ))
        : FadeTransition(opacity: enterAnimation, child: child);
    return IgnorePointer(
      ignoring: false,
      child: ExcludeSemantics(excluding: false, child: entering),
    );
  }

  bool _usesPlatformPageTransition() {
    if (isCalendarEnter) {
      return false;
    }
    return childRoute.isDismissibleSubroute;
  }
}
