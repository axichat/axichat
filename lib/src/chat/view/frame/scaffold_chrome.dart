// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

const int _pinnedBadgeHiddenCount = 0;

CalendarAvailabilityShareCoordinator? _readAvailabilityShareCoordinator(
  BuildContext context, {
  required bool calendarAvailable,
}) => calendarAvailable
    ? context.read<CalendarAvailabilityShareCoordinator>()
    : null;

class _ActionCountBadgeIcon extends StatelessWidget {
  const _ActionCountBadgeIcon({
    required this.iconData,
    required this.count,
    required this.iconColor,
  });

  final IconData iconData;
  final int count;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final double iconSize = context.iconTheme.size ?? sizing.iconButtonIconSize;
    final icon = Icon(iconData, size: iconSize, color: iconColor);
    if (count <= _pinnedBadgeHiddenCount) {
      return icon;
    }
    return SizedBox(
      width: iconSize,
      height: iconSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          icon,
          PositionedDirectional(
            top: -spacing.xs,
            end: -spacing.xs,
            child: AxiCountBadge(
              count: count,
              diameter: sizing.chatActionBadgeMinHeight,
            ),
          ),
        ],
      ),
    );
  }
}

class _PinnedBadgeIcon extends StatelessWidget {
  const _PinnedBadgeIcon({
    required this.iconData,
    required this.count,
    required this.iconColor,
  });

  final IconData iconData;
  final int count;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return _ActionCountBadgeIcon(
      iconData: iconData,
      count: count,
      iconColor: iconColor,
    );
  }
}

class _ChatCalendarScope extends StatelessWidget {
  const _ChatCalendarScope({
    required this.chat,
    required this.calendarAvailable,
    required this.storage,
    required this.xmppService,
    required this.reminderController,
    required this.availabilityCoordinator,
    required this.child,
  });

  final chat_models.Chat? chat;
  final bool calendarAvailable;
  final Storage? storage;
  final XmppService xmppService;
  final CalendarReminderController reminderController;
  final CalendarAvailabilityShareCoordinator? availabilityCoordinator;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final currentChat = chat;
    final currentStorage = storage;
    if (!calendarAvailable || currentChat == null || currentStorage == null) {
      return child;
    }
    return BlocProvider<ChatCalendarBloc>(
      key: ValueKey('chat-calendar-${currentChat.chatId}'),
      create: (context) => ChatCalendarBloc(
        chatId: currentChat.chatId,
        storage: currentStorage,
        xmppService: xmppService,
        reminderController: reminderController,
        availabilityCoordinator: availabilityCoordinator,
      )..add(const CalendarEvent.started()),
      child: child,
    );
  }
}

class _ChatCalendarPanel extends StatelessWidget {
  const _ChatCalendarPanel({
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
    final locate = context.read;
    if (!calendarAvailable || currentChat == null) {
      return const SizedBox.shrink();
    }
    return BlocProvider<CalendarBloc>.value(
      value: locate<ChatCalendarBloc>(),
      child: ChatCalendarWidget(
        chat: currentChat,
        surfacePopEnabled: surfacePopEnabled,
        active: active,
        showHeader: true,
        onCanHandleBackChanged: onCanHandleBackChanged,
      ),
    );
  }
}

class _ChatContentSurface extends StatelessWidget {
  const _ChatContentSurface({
    required this.chatEntity,
    required this.calendarAvailable,
    required this.storage,
    required this.storageManager,
    required this.child,
  });

  final chat_models.Chat? chatEntity;
  final bool calendarAvailable;
  final Storage? storage;
  final CalendarStorageManager storageManager;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final content = _ChatCalendarScope(
      chat: chatEntity,
      calendarAvailable: calendarAvailable,
      storage: storage,
      xmppService: locate<XmppService>(),
      reminderController: locate<CalendarReminderController>(),
      availabilityCoordinator: _readAvailabilityShareCoordinator(
        context,
        calendarAvailable: storageManager.isAuthStorageReady,
      ),
      child: child,
    );
    return Container(
      decoration: BoxDecoration(color: context.colorScheme.background),
      child: content,
    );
  }
}

class _ChatScaffoldLayout extends StatelessWidget {
  const _ChatScaffoldLayout({
    required this.owner,
    required this.state,
    required this.chatEntity,
    required this.jid,
    required this.readOnly,
    required this.isWelcomeChat,
    required this.isSelfChat,
    required this.isGroupChat,
    required this.isEmailBacked,
    required this.isEmailComposer,
    required this.chatCalendarAvailable,
    required this.personalCalendarAvailable,
    required this.showCloseButton,
    required this.canShowSettings,
    required this.isSettingsRoute,
    required this.showingChatCalendar,
    required this.calendarSurfaceActive,
    required this.pinnedCount,
    required this.navigationActions,
    required this.navigationActionCount,
    required this.chatActionCount,
    required this.selfIdentity,
    required this.user,
    required this.selfAvatarPath,
    required this.selfXmppJid,
    required this.currentUserId,
    required this.myOccupantJid,
    required this.selfNick,
    required this.normalizedXmppSelfJid,
    required this.normalizedEmailSelfJid,
    required this.resolvedEmailSelfJid,
    required this.resolvedDirectChatDisplayName,
    required this.availabilityActorId,
    required this.accountJidForPins,
    required this.attachmentsBlockedForChat,
    required this.searchFiltering,
    required this.searchResults,
    required this.shareContexts,
    required this.shareReplies,
    required this.showAttachmentWarning,
    required this.availableChats,
    required this.recipients,
    required this.pendingAttachments,
    required this.settingsState,
    required this.settingsSnapshot,
    required this.composerSendOnEnter,
    required this.draftRevisionCurrent,
    required this.attachmentsEnabled,
    required this.canTogglePins,
    required this.roomBootstrapInProgress,
    required this.roomJoinFailed,
    required this.roomJoinFailureState,
    required this.latestStatuses,
    required this.isChatBlocked,
    required this.chatBlocklistEntry,
    required this.blockAddress,
    required this.profileJid,
    required this.avatarPathForBareJid,
    required this.avatarPathForTypingParticipant,
    required this.onToggleCollapseLongEmails,
    required this.onClearQuote,
    required this.storageManager,
  });

  final _ChatState owner;
  final ChatState state;
  final chat_models.Chat? chatEntity;
  final String? jid;
  final bool readOnly;
  final bool isWelcomeChat;
  final bool isSelfChat;
  final bool isGroupChat;
  final bool isEmailBacked;
  final bool isEmailComposer;
  final bool chatCalendarAvailable;
  final bool personalCalendarAvailable;
  final bool showCloseButton;
  final bool canShowSettings;
  final bool isSettingsRoute;
  final bool showingChatCalendar;
  final bool calendarSurfaceActive;
  final int pinnedCount;
  final List<AppBarActionItem> navigationActions;
  final int navigationActionCount;
  final int chatActionCount;
  final SelfAvatar selfIdentity;
  final ChatUser user;
  final String? selfAvatarPath;
  final String? selfXmppJid;
  final String? currentUserId;
  final String? myOccupantJid;
  final String? selfNick;
  final String? normalizedXmppSelfJid;
  final String? normalizedEmailSelfJid;
  final String? resolvedEmailSelfJid;
  final String? resolvedDirectChatDisplayName;
  final String? availabilityActorId;
  final String? accountJidForPins;
  final bool attachmentsBlockedForChat;
  final bool searchFiltering;
  final List<Message>? searchResults;
  final Map<String, ShareContext> shareContexts;
  final Map<String, List<chat_models.Chat>> shareReplies;
  final bool showAttachmentWarning;
  final List<chat_models.Chat> availableChats;
  final List<ComposerRecipient> recipients;
  final List<PendingAttachment> pendingAttachments;
  final SettingsState settingsState;
  final ChatSettingsSnapshot settingsSnapshot;
  final bool composerSendOnEnter;
  final bool draftRevisionCurrent;
  final bool attachmentsEnabled;
  final bool canTogglePins;
  final bool roomBootstrapInProgress;
  final bool roomJoinFailed;
  final RoomState? roomJoinFailureState;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final bool isChatBlocked;
  final BlocklistEntry? chatBlocklistEntry;
  final String? blockAddress;
  final String? profileJid;
  final String? Function(String bareJid) avatarPathForBareJid;
  final String? Function(String participant) avatarPathForTypingParticipant;
  final VoidCallback onToggleCollapseLongEmails;
  final VoidCallback onClearQuote;
  final CalendarStorageManager storageManager;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = context.spacing;
        final leadingInset = spacing.m;
        final leadingSpacing = spacing.xs;
        final actionSpacing = spacing.xs;
        final appBarActionsPadding = spacing.s;
        final appBarTitleSpacing = spacing.m;
        final collapsedLeadingWidth = 0.0;
        final avatarTitleSpacing = spacing.m;
        final titleMinWidth = context.sizing.iconButtonTapTarget * 3;
        final canToggleEncryption =
            !readOnly && state.encryptionControlAvailability.canConfigure;
        final principalAccountJid = normalizedBareAddressValue(profileJid);
        final isLinkedChat =
            chatEntity != null &&
            principalAccountJid != null &&
            chatEntity!.isLinkedChat(principalAccountJid);
        final rosterLookupJid = isLinkedChat ? null : chatEntity?.peerJid;
        final rosterItems = rosterLookupJid == null
            ? const <RosterItem>[]
            : context.select<RosterCubit, List<RosterItem>>(
                (cubit) => cubit.state.items ?? const <RosterItem>[],
              );
        final item = rosterLookupJid == null
            ? null
            : rosterItems
                  .where((entry) => sameBareAddress(entry.jid, rosterLookupJid))
                  .singleOrNull;
        final canRenameContact =
            !readOnly &&
            chatEntity != null &&
            chatEntity!.type == ChatType.chat &&
            !chatEntity!.isAxichatWelcomeThread &&
            !chatEntity!.isAxiImServerAnnouncementThread;
        final statusLabel = item?.status?.trim() ?? '';
        final addressLabel = switch ((isWelcomeChat, chatEntity?.peerJid)) {
          (true, _) || (_, null) => _emptyText,
          (false, final peerJid?) => peerJid.trim(),
        };
        final linkedAccountLabel = !isLinkedChat
            ? _emptyText
            : chatEntity!.defaultTransport.isEmail
            ? context.l10n.chatExternalMailboxReceivedAt(
                chatEntity!.accountJid!,
              )
            : context.l10n.chatSendingFromLabel(chatEntity!.accountJid!);
        const addressStatusSeparator = ' · ';
        final secondaryLabel = switch ((
          addressLabel.isNotEmpty &&
              (!context.designMode.isRefined ||
                  addressLabel != chatEntity?.displayName.trim()),
          statusLabel.isNotEmpty,
        )) {
          (true, true) => '$addressLabel$addressStatusSeparator$statusLabel',
          (true, false) => addressLabel,
          (false, true) => statusLabel,
          (false, false) => _emptyText,
        };
        final avatarTooltip = isGroupChat ? context.l10n.chatRoomMembers : null;
        final titleStyle = context.pageTitleTextStyle;
        final subtitleStyle = context.designMode.isRefined
            ? context.textTheme.metadata
            : context.textTheme.muted;
        final textScaler =
            MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;

        Size measureText(String text, TextStyle style) {
          final normalized = text.trim();
          if (normalized.isEmpty) {
            return Size.zero;
          }
          final painter = TextPainter(
            text: TextSpan(text: normalized, style: style),
            textDirection: Directionality.of(context),
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          return painter.size;
        }

        final appBarWidth = constraints.maxWidth;
        final leadingButtonCountExpanded =
            navigationActionCount + (showCloseButton ? 1 : 0);
        final leadingWidthExpanded = leadingButtonCountExpanded == 0
            ? collapsedLeadingWidth
            : leadingInset +
                  (context.sizing.iconButtonTapTarget *
                      leadingButtonCountExpanded) +
                  (leadingSpacing *
                      math.max(0, leadingButtonCountExpanded - 1));
        final chatActionsWidth = chatActionCount == 0
            ? 0
            : (context.sizing.iconButtonTapTarget * chatActionCount) +
                  (actionSpacing * math.max(0, chatActionCount - 1));
        final canShowTitleAvatar = !isEmailBacked && chatEntity != null;
        final titleSize = measureText(
          state.chat?.displayName ?? _emptyText,
          titleStyle,
        );
        final subtitleSize = measureText(
          secondaryLabel.isNotEmpty ? secondaryLabel : linkedAccountLabel,
          subtitleStyle,
        );
        final toolbarHeight = math.max(
          context.sizing.appBarHeight,
          titleSize.height + subtitleSize.height + spacing.s * 2,
        );
        final titleReserveWidth = math.max(
          titleMinWidth,
          math.min(
            appBarWidth / 2,
            (canShowTitleAvatar
                    ? context.sizing.iconButtonSize + avatarTitleSpacing
                    : 0.0) +
                math.max(titleSize.width, subtitleSize.width),
          ),
        );
        final actionsPaddingWidth = appBarActionsPadding * 2;
        final toolbarMiddleSpacingWidth = appBarTitleSpacing * 2;
        final trailingActionsAvailableWidth = math.max(
          0.0,
          appBarWidth -
              leadingWidthExpanded -
              titleReserveWidth -
              actionsPaddingWidth -
              toolbarMiddleSpacingWidth -
              (canToggleEncryption
                  ? context.sizing.iconButtonTapTarget + actionSpacing
                  : 0.0),
        );
        final collapseAppBarActions =
            trailingActionsAvailableWidth < chatActionsWidth;
        final visibleLeadingButtonCount =
            (showCloseButton ? 1 : 0) +
            (collapseAppBarActions ? 0 : navigationActionCount);
        final navigationActionsWidth = navigationActionCount == 0
            ? 0.0
            : (context.sizing.iconButtonTapTarget * navigationActionCount) +
                  (leadingSpacing * math.max(0, navigationActionCount - 1));
        final leadingWidth = visibleLeadingButtonCount == 0
            ? collapsedLeadingWidth
            : leadingInset +
                  (context.sizing.iconButtonTapTarget *
                      visibleLeadingButtonCount) +
                  (leadingSpacing * math.max(0, visibleLeadingButtonCount - 1));

        final trailingControlsWidth =
            actionsPaddingWidth +
            (canToggleEncryption ? context.sizing.iconButtonTapTarget : 0) +
            (jid == null
                ? 0
                : collapseAppBarActions
                ? context.sizing.iconButtonTapTarget
                : chatActionsWidth);
        final availableTitleWidth = math.max(
          0.0,
          appBarWidth -
              MediaQuery.paddingOf(context).horizontal -
              leadingWidth -
              toolbarMiddleSpacingWidth -
              trailingControlsWidth,
        );
        final showTitleAvatar =
            canShowTitleAvatar &&
            (!context.designMode.isRefined ||
                availableTitleWidth >=
                    context.sizing.iconButtonSize +
                        avatarTitleSpacing +
                        titleMinWidth);
        return _ChatHeaderLayout(
          titleInset:
              leadingWidth +
              appBarTitleSpacing +
              (showTitleAvatar
                  ? context.sizing.iconButtonSize + avatarTitleSpacing
                  : 0),
          child: Scaffold(
            backgroundColor: context.colorScheme.background,
            appBar: _ChatScaffoldAppBar(
              toolbarHeight: toolbarHeight,
              owner: owner,
              state: state,
              chatEntity: chatEntity,
              jid: jid,
              selfIdentity: selfIdentity,
              isGroupChat: isGroupChat,
              isEmailBacked: isEmailBacked,
              isChatBlocked: isChatBlocked,
              showingChatCalendar: showingChatCalendar,
              canShowSettings: canShowSettings,
              isSettingsRoute: isSettingsRoute,
              showCloseButton: showCloseButton,
              collapseAppBarActions: collapseAppBarActions,
              showTitleAvatar: showTitleAvatar,
              canRenameContact: canRenameContact,
              pinnedCount: pinnedCount,
              navigationActionCount: navigationActionCount,
              visibleLeadingButtonCount: visibleLeadingButtonCount,
              navigationActions: navigationActions,
              secondaryLabel: secondaryLabel,
              linkedAccountLabel: linkedAccountLabel,
              canToggleEncryption: canToggleEncryption,
              avatarTooltip: avatarTooltip,
              titleStyle: titleStyle,
              subtitleStyle: subtitleStyle,
              appBarTitleSpacing: appBarTitleSpacing,
              appBarActionsPadding: appBarActionsPadding,
              leadingWidth: leadingWidth,
              leadingInset: leadingInset,
              leadingSpacing: leadingSpacing,
              navigationActionsWidth: navigationActionsWidth,
              actionSpacing: actionSpacing,
              trailingActionsAvailableWidth: trailingActionsAvailableWidth,
              avatarTitleSpacing: avatarTitleSpacing,
              onToggleCollapseLongEmails: onToggleCollapseLongEmails,
            ),
            body: _ChatScaffoldBody(
              owner: owner,
              state: state,
              chatEntity: chatEntity,
              readOnly: readOnly,
              isSelfChat: isSelfChat,
              isWelcomeChat: isWelcomeChat,
              isGroupChat: isGroupChat,
              isEmailComposer: isEmailComposer,
              chatCalendarAvailable: chatCalendarAvailable,
              calendarSurfaceActive: calendarSurfaceActive,
              personalCalendarAvailable: personalCalendarAvailable,
              currentUserId: currentUserId,
              selfXmppJid: selfXmppJid,
              selfIdentity: selfIdentity,
              selfAvatarPath: selfAvatarPath,
              myOccupantJid: myOccupantJid,
              selfNick: selfNick,
              user: user,
              normalizedXmppSelfJid: normalizedXmppSelfJid,
              normalizedEmailSelfJid: normalizedEmailSelfJid,
              resolvedEmailSelfJid: resolvedEmailSelfJid,
              resolvedDirectChatDisplayName: resolvedDirectChatDisplayName,
              availabilityActorId: availabilityActorId,
              accountJidForPins: accountJidForPins,
              attachmentsBlockedForChat: attachmentsBlockedForChat,
              searchFiltering: searchFiltering,
              searchResults: searchResults,
              shareContexts: shareContexts,
              shareReplies: shareReplies,
              showAttachmentWarning: showAttachmentWarning,
              availableChats: availableChats,
              recipients: recipients,
              pendingAttachments: pendingAttachments,
              settingsState: settingsState,
              settingsSnapshot: settingsSnapshot,
              composerSendOnEnter: composerSendOnEnter,
              draftRevisionCurrent: draftRevisionCurrent,
              attachmentsEnabled: attachmentsEnabled,
              canTogglePins: canTogglePins,
              roomBootstrapInProgress: roomBootstrapInProgress,
              roomJoinFailed: roomJoinFailed,
              roomJoinFailureState: roomJoinFailureState,
              latestStatuses: latestStatuses,
              canRenameContact: canRenameContact,
              isChatBlocked: isChatBlocked,
              chatBlocklistEntry: chatBlocklistEntry,
              blockAddress: blockAddress,
              isEmailBacked: isEmailBacked,
              profileJid: profileJid,
              avatarPathForBareJid: avatarPathForBareJid,
              avatarPathForTypingParticipant: avatarPathForTypingParticipant,
              onClearQuote: onClearQuote,
            ),
          ),
        );
      },
    );
  }
}

class _ChatHeaderLayout extends InheritedWidget {
  const _ChatHeaderLayout({required this.titleInset, required super.child});

  final double titleInset;

  static _ChatHeaderLayout of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ChatHeaderLayout>()!;

  @override
  bool updateShouldNotify(_ChatHeaderLayout oldWidget) =>
      titleInset != oldWidget.titleInset;
}

class _ChatScaffoldAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _ChatScaffoldAppBar({
    required this.toolbarHeight,
    required this.owner,
    required this.state,
    required this.chatEntity,
    required this.jid,
    required this.selfIdentity,
    required this.isGroupChat,
    required this.isEmailBacked,
    required this.isChatBlocked,
    required this.showingChatCalendar,
    required this.canShowSettings,
    required this.isSettingsRoute,
    required this.showCloseButton,
    required this.collapseAppBarActions,
    required this.showTitleAvatar,
    required this.canRenameContact,
    required this.pinnedCount,
    required this.navigationActionCount,
    required this.visibleLeadingButtonCount,
    required this.navigationActions,
    required this.secondaryLabel,
    required this.linkedAccountLabel,
    required this.canToggleEncryption,
    required this.avatarTooltip,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.appBarTitleSpacing,
    required this.appBarActionsPadding,
    required this.leadingWidth,
    required this.leadingInset,
    required this.leadingSpacing,
    required this.navigationActionsWidth,
    required this.actionSpacing,
    required this.trailingActionsAvailableWidth,
    required this.avatarTitleSpacing,
    required this.onToggleCollapseLongEmails,
  });

  final double toolbarHeight;
  final _ChatState owner;
  final ChatState state;
  final chat_models.Chat? chatEntity;
  final String? jid;
  final SelfAvatar selfIdentity;
  final bool isGroupChat;
  final bool isEmailBacked;
  final bool isChatBlocked;
  final bool showingChatCalendar;
  final bool canShowSettings;
  final bool isSettingsRoute;
  final bool showCloseButton;
  final bool collapseAppBarActions;
  final bool showTitleAvatar;
  final bool canRenameContact;
  final int pinnedCount;
  final int navigationActionCount;
  final int visibleLeadingButtonCount;
  final List<AppBarActionItem> navigationActions;
  final String secondaryLabel;
  final String linkedAccountLabel;
  final bool canToggleEncryption;
  final String? avatarTooltip;
  final TextStyle titleStyle;
  final TextStyle subtitleStyle;
  final double appBarTitleSpacing;
  final double appBarActionsPadding;
  final double leadingWidth;
  final double leadingInset;
  final double leadingSpacing;
  final double navigationActionsWidth;
  final double actionSpacing;
  final double trailingActionsAvailableWidth;
  final double avatarTitleSpacing;
  final VoidCallback onToggleCollapseLongEmails;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight);

  @override
  Widget build(BuildContext context) {
    const IconData pinnedIcon = LucideIcons.pin;
    final Widget? recipientAddress = secondaryLabel.isEmpty
        ? null
        : AxiTooltip(
            builder: (context) => Text(secondaryLabel),
            child: AxiSelectionArea(
              child: Text(
                secondaryLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: subtitleStyle,
              ),
            ),
          );
    final Widget? sendingAccount = linkedAccountLabel.isEmpty
        ? null
        : AxiTooltip(
            builder: (context) => Text(linkedAccountLabel),
            child: AxiSelectionArea(
              child: Text(
                chatEntity!.accountJid!,
                semanticsLabel: linkedAccountLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: subtitleStyle,
              ),
            ),
          );
    return AppBar(
      toolbarHeight: toolbarHeight,
      scrolledUnderElevation: 0,
      forceMaterialTransparency: true,
      automaticallyImplyLeading: false,
      centerTitle: false,
      titleSpacing: appBarTitleSpacing,
      shape: Border(bottom: context.borderSide),
      actionsPadding: EdgeInsets.symmetric(horizontal: appBarActionsPadding),
      leadingWidth: leadingWidth,
      leading: visibleLeadingButtonCount == 0
          ? null
          : Padding(
              padding: EdgeInsets.only(left: leadingInset),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showCloseButton)
                      AxiIconButton.ghost(
                        iconData: LucideIcons.arrowLeft,
                        semanticLabel: context.l10n.commonBack,
                        tooltip: context.l10n.commonBack,
                        onPressed: () {
                          unawaited(
                            owner._handleCloseAllChatsRequested(
                              openChatCalendar: showingChatCalendar,
                              chatState: state,
                            ),
                          );
                        },
                      ),
                    if (showCloseButton &&
                        !collapseAppBarActions &&
                        navigationActionCount > 0)
                      SizedBox(width: leadingSpacing),
                    if (!collapseAppBarActions && navigationActionCount > 0)
                      AppBarActions(
                        actions: navigationActions,
                        spacing: leadingSpacing,
                        overflowBreakpoint: 0,
                        availableWidth: navigationActionsWidth,
                      ),
                  ],
                ),
              ),
            ),
      title: jid == null
          ? const SizedBox.shrink()
          : MediaQuery(
              data: MediaQuery.of(context),
              child: Builder(
                builder: (context) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showTitleAvatar)
                        Builder(
                          builder: (context) {
                            final avatarData = chatEntity!.avatarPresentation(
                              selfAvatar: selfIdentity,
                            );
                            Widget avatar = avatarData.isAppIcon
                                ? AxichatAppIconAvatar(
                                    size: context.sizing.iconButtonSize,
                                  )
                                : AvatarTransportBadgeOverlay(
                                    size: context.sizing.iconButtonSize,
                                    transport: chatEntity!.defaultTransport,
                                    child: HydratedAxiAvatar(
                                      avatar: avatarData,
                                      size: context.sizing.iconButtonSize,
                                    ),
                                  );
                            if (avatarTooltip != null) {
                              avatar = AxiTooltip(
                                builder: (context) => Text(avatarTooltip!),
                                child: avatar,
                              );
                            }
                            if (isGroupChat) {
                              avatar = MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: owner._showMembers,
                                  child: avatar,
                                ),
                              );
                            }
                            return avatar;
                          },
                        ),
                      if (showTitleAvatar) SizedBox(width: avatarTitleSpacing),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AxiTooltip(
                              builder: (context) =>
                                  Text(state.chat?.displayName ?? ''),
                              child: _ChatTitleLine(
                                title: state.chat?.displayName ?? '',
                                style: titleStyle,
                                canRenameContact: canRenameContact,
                                verified:
                                    chatEntity
                                        ?.isAxiImServerAnnouncementThread ??
                                    false,
                                blocked: isChatBlocked,
                                onRename: owner._promptContactRename,
                              ),
                            ),
                            if (context.designMode.isRefined)
                              ?recipientAddress
                            else if (recipientAddress != null &&
                                sendingAccount != null)
                              AxiAdaptiveRow(
                                mainAxisSize: MainAxisSize.min,
                                wrapWhenNeeded: false,
                                leading: recipientAddress,
                                trailing: sendingAccount,
                              )
                            else if (recipientAddress != null)
                              recipientAddress
                            else
                              ?sendingAccount,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
      actions: [
        if (canToggleEncryption && chatEntity != null)
          AxiIconButton.outline(
            iconData: chatEntity!.encryptionProtocol.isOmemo
                ? LucideIcons.lock
                : LucideIcons.lockOpen,
            semanticLabel: chatEntity!.encryptionProtocol.isOmemo
                ? context.l10n.chatEncryptionDisableAction
                : context.l10n.chatEncryptionEnableAction,
            tooltip: chatEntity!.encryptionProtocol.isOmemo
                ? context.l10n.chatEncryptionDisableAction
                : context.l10n.chatEncryptionEnableAction,
            loading: state.chatEncryptionStatus.isLoading,
            onPressed: state.chatEncryptionStatus.isLoading
                ? null
                : () => context.read<ChatBloc>().add(
                    ChatEncryptionChanged(
                      protocol: chatEntity!.encryptionProtocol.isOmemo
                          ? EncryptionProtocol.none
                          : EncryptionProtocol.omemo,
                    ),
                  ),
          ),
        if (jid != null)
          BlocSelector<ChatSearchCubit, ChatSearchState, bool>(
            selector: (state) => state.active,
            builder: (context, searchActive) {
              final l10n = context.l10n;
              final colors = context.colorScheme;
              final importantCount = context.select<FoldersCubit, int>(
                (cubit) => cubit.state.items?.length ?? 0,
              );
              final importantIconColor = owner._chatRoute.isImportant
                  ? colors.primary
                  : colors.foreground;
              final pinnedIconColor = owner._pinnedPanelVisible
                  ? colors.primary
                  : colors.foreground;
              final chatActions = <AppBarActionItem>[
                if (state.canInviteToAxichat &&
                    !owner.widget.readOnly &&
                    !isChatBlocked &&
                    (!chatEntity!.defaultTransport.isEmail ||
                        state.emailChatSendingAvailable))
                  AppBarActionItem(
                    key: 'invite-to-axichat',
                    label: l10n.chatAxichatInviteAction,
                    iconData: LucideIcons.userPlus,
                    enabled:
                        owner._canPrepareAxichatInvitation &&
                        !state.composerSendStatus.isLoading &&
                        !state.axichatInvitePromptStatus.isLoading,
                    onPressed: owner._prepareAxichatInvitation,
                  ),
                if (isEmailBacked)
                  AppBarActionItem(
                    key: 'collapse-long-emails',
                    label: l10n.chatCollapseLongEmails,
                    iconData: LucideIcons.minimize2,
                    selected: owner._collapseLongEmailMessages,
                    onPressed: onToggleCollapseLongEmails,
                  ),
                if (isGroupChat)
                  AppBarActionItem(
                    key: 'members',
                    label: l10n.chatRoomMembers,
                    iconData: LucideIcons.users,
                    onPressed: owner._showMembers,
                  ),
                AppBarActionItem(
                  key: 'search',
                  label: searchActive
                      ? l10n.chatSearchClose
                      : l10n.chatSearchMessages,
                  iconData: LucideIcons.search,
                  selected: owner._chatRoute.isSearch,
                  onPressed: () =>
                      context.read<ChatSearchCubit>().toggleActive(),
                ),
                AppBarActionItem(
                  key: 'attachments',
                  label: l10n.chatAttachmentTooltip,
                  iconData: LucideIcons.image,
                  selected: owner._chatRoute.isGallery,
                  onPressed: owner._openChatAttachments,
                ),
                AppBarActionItem(
                  key: 'important',
                  label: owner._chatRoute.isImportant
                      ? l10n.commonClose
                      : l10n.chatImportantMessagesTooltip,
                  iconData: Icons.star_outline_rounded,
                  count: importantCount,
                  icon: _ActionCountBadgeIcon(
                    iconData: Icons.star_outline_rounded,
                    count: importantCount,
                    iconColor: importantIconColor,
                  ),
                  selected: owner._chatRoute.isImportant,
                  onPressed: owner._toggleImportantMessagesRoute,
                ),
                AppBarActionItem(
                  key: 'pinned',
                  label: owner._pinnedPanelVisible
                      ? l10n.commonClose
                      : l10n.chatPinnedMessagesTooltip,
                  iconData: pinnedIcon,
                  count: pinnedCount,
                  icon: _PinnedBadgeIcon(
                    iconData: pinnedIcon,
                    count: pinnedCount,
                    iconColor: pinnedIconColor,
                  ),
                  selected: owner._pinnedPanelVisible,
                  onPressed: owner._togglePinnedMessages,
                ),
                if (canShowSettings)
                  AppBarActionItem(
                    key: 'settings',
                    label: isSettingsRoute
                        ? l10n.chatCloseSettings
                        : l10n.chatSettings,
                    iconData: LucideIcons.settings,
                    selected: isSettingsRoute,
                    onPressed: owner._toggleSettingsPanel,
                  ),
              ];
              final combinedActions = collapseAppBarActions
                  ? <AppBarActionItem>[...navigationActions, ...chatActions]
                  : chatActions;
              return AppBarActions(
                actions: combinedActions,
                spacing: actionSpacing,
                overflowBreakpoint: 0,
                availableWidth: trailingActionsAvailableWidth,
                forceCollapsed: collapseAppBarActions ? true : null,
              );
            },
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }
}

class _ChatTitleLine extends StatelessWidget {
  const _ChatTitleLine({
    required this.title,
    required this.style,
    required this.canRenameContact,
    required this.verified,
    required this.blocked,
    required this.onRename,
  });

  final String title;
  final TextStyle style;
  final bool canRenameContact;
  final bool verified;
  final bool blocked;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final titleContent = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          fit: FlexFit.loose,
          child: AxiSelectionArea(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
        if (verified) ...[
          SizedBox(width: context.spacing.xs),
          AxiTooltip(
            builder: (context) =>
                Text(context.l10n.chatVerifiedServerAnnouncementTooltip),
            child: Icon(
              LucideIcons.shieldCheck,
              size: context.sizing.menuItemIconSize,
              color: context.colorScheme.primary,
            ),
          ),
        ],
        if (blocked) ...[
          SizedBox(width: context.spacing.xs),
          AxiTooltip(
            builder: (context) => Text(context.l10n.blocklistBlockedStatus),
            child: Icon(
              LucideIcons.userX,
              size: context.sizing.menuItemIconSize,
              color: context.colorScheme.destructive,
            ),
          ),
        ],
      ],
    );
    if (!canRenameContact) {
      return titleContent;
    }
    return AxiPlainHeaderButton(
      onPressed: onRename,
      semanticLabel: context.l10n.chatContactRenameTooltip,
      child: titleContent,
    );
  }
}
