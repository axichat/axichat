// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../chat.dart';

final _selectionSpacerTimestamp = DateTime.fromMillisecondsSinceEpoch(
  0,
  isUtc: true,
);
const _composerOverlaySpacerMessageId = '__composer_overlay_spacer__';
const _emptyStateMessageId = '__empty_state__';
const _unreadDividerMessageId = ChatBloc.unreadDividerScrollTargetMessageId;

class _ChatTopPanelVisibility extends StatelessWidget {
  const _ChatTopPanelVisibility({required this.visible, this.child});

  final bool visible;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final currentChild = visible && child != null
        ? child!
        : const SizedBox.shrink(key: ValueKey<String>('chat-top-panel-hidden'));
    return AxiAnimatedSize(
      duration: baseAnimationDuration,
      reverseDuration: baseAnimationDuration,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: baseAnimationDuration,
        reverseDuration: baseAnimationDuration,
        switchInCurve: Curves.easeInOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            alignment: Alignment.topCenter,
            children: [
              for (final previous in previousChildren)
                ExcludeFocus(
                  child: ExcludeSemantics(
                    child: IgnorePointer(child: previous),
                  ),
                ),
              if (currentChild case final Widget current) current,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          return _ChatTopPanelTransition(animation: animation, child: child);
        },
        child: currentChild,
      ),
    );
  }
}

class _ChatTopPanelTransition extends StatelessWidget {
  const _ChatTopPanelTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SlideTransition(
        position: Tween<Offset>(
          begin: context.motion.statusBannerSlideOffset,
          end: Offset.zero,
        ).animate(animation),
        child: SizeTransition(
          sizeFactor: animation,
          alignment: AlignmentDirectional.topStart,
          child: child,
        ),
      ),
    );
  }
}

class _ChatBottomSafeAreaSpacer extends StatelessWidget {
  const _ChatBottomSafeAreaSpacer();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      left: false,
      right: false,
      child: const SizedBox.shrink(),
    );
  }
}

class _PendingRoomBookmarkBanner extends StatelessWidget {
  const _PendingRoomBookmarkBanner();

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatBloc, ChatState>(
    builder: (context, state) {
      final chat = state.chat;
      if (chat == null || !chat.pendingRoomBookmark) {
        return const SizedBox.shrink();
      }
      final l10n = context.l10n;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
        child: AxiSettingsRow(
          title: state.roomBookmarkRetryStatus == RequestStatus.failure
              ? l10n.xmppOperationPubSubBookmarksFailure
              : l10n.mucRoomBookmarkPending,
          control: AxiButton.outline(
            loading: state.roomBookmarkRetryStatus.isLoading,
            disabledReason: context.chatSettingOfflineReason(chat),
            onPressed:
                state.roomBookmarkRetryStatus.isLoading ||
                    context.chatSettingOfflineReason(chat) != null
                ? null
                : () => context.read<ChatBloc>().add(
                    ChatRoomBookmarkRetried(chat.chatId),
                  ),
            child: Text(l10n.commonRetry),
          ),
        ),
      );
    },
  );
}

class _UnknownSenderBanner extends StatefulWidget {
  const _UnknownSenderBanner({
    required this.readOnly,
    required this.isSelfChat,
    required this.availableWidth,
  });
  final bool readOnly;
  final bool isSelfChat;
  final double availableWidth;

  @override
  State<_UnknownSenderBanner> createState() => _UnknownSenderBannerState();
}

class _UnknownSenderBannerState extends State<_UnknownSenderBanner> {
  final AxiPopoverController _actions = AxiPopoverController();

  @override
  void dispose() {
    _actions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    if (widget.readOnly || widget.isSelfChat) return const SizedBox.shrink();
    return BlocConsumer<ChatBloc, ChatState>(
      listenWhen: (previous, current) =>
          previous.requestAcceptanceStatus != current.requestAcceptanceStatus &&
          current.requestAcceptanceStatus == RequestStatus.failure,
      listener: (context, state) => ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(message: context.l10n.messageRequestUpdateFailed),
      ),
      builder: (context, state) {
        final chat = state.chat;
        if (chat == null ||
            chat.savedContact ||
            (chat.ownedSender && !chat.isMessageRequest) ||
            (!chat.isMessageRequest && !state.canAddContact) ||
            state.contactBannerVisible != true) {
          return const SizedBox.shrink();
        }
        final spacing = context.spacing;
        final sizing = context.sizing;
        final l10n = context.l10n;
        final textScaler = MediaQuery.textScalerOf(context);
        final textDirection = Directionality.of(context);
        final buttonLabelStyle = context.designMode.isRefined
            ? context.textTheme.buttonLabel
            : context.textTheme.small;
        const buttonSize = AxiButtonSize.regular;
        final buttonPadding = buttonSize.padding(spacing).horizontal;
        final iconGap = buttonSize.gap(spacing);
        final textIndent = EdgeInsetsDirectional.only(
          start: sizing.menuItemIconSize + iconGap,
        );
        final actionLeadingWidth =
            math.max(sizing.menuItemIconSize, sizing.progressIndicatorSize) +
            iconGap;
        final addContactPadding = EdgeInsetsDirectional.only(
          end: spacing.m,
          top: spacing.s,
          bottom: spacing.s,
        );
        double labelWidth(String label, TextStyle style) =>
            TextPainter.computeWidth(
              text: TextSpan(text: label, style: style),
              textDirection: textDirection,
              textScaler: textScaler,
            );
        final primaryActionWidth = switch ((
          chat.isMessageRequest,
          state.requestAcceptanceStatus.isSuccess,
        )) {
          (true, _) =>
            labelWidth(l10n.messageRequestMoveToChats, buttonLabelStyle) +
                buttonPadding +
                actionLeadingWidth,
          (false, true) => labelWidth(
            l10n.senderInChats,
            context.textTheme.small,
          ),
          (false, false) =>
            labelWidth(l10n.rosterAddTitle, buttonLabelStyle) +
                addContactPadding.horizontal +
                actionLeadingWidth,
        };
        final dismissBelowHeading =
            primaryActionWidth +
                labelWidth(l10n.commonDismiss, buttonLabelStyle) +
                buttonPadding +
                math.max(
                  sizing.buttonHeightRegular,
                  sizing.iconButtonTapTarget,
                ) +
                spacing.s * 2 >
            widget.availableWidth - spacing.m * 2;
        final dismiss = AxiButton.ghost(
          onPressed: () => context.read<ChatBloc>().add(
            ChatContactBannerDismissed(chatId: chat.chatId),
          ),
          child: Text(l10n.commonDismiss),
        );
        final contactOfflineReason = context.rosterContactOfflineReason(
          chat.defaultTransport.isXmpp ? chat.accountJid : null,
        );
        return BlocBuilder<BlocklistCubit, BlocklistState>(
          builder: (context, blocking) => DecoratedBox(
            decoration: BoxDecoration(
              color: context.colorScheme.card,
              border: Border(bottom: context.borderSide),
            ),
            child: Padding(
              padding: EdgeInsets.all(spacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.circleQuestionMark,
                        size: sizing.menuItemIconSize,
                        color: context.colorScheme.warningIconOnCard,
                      ),
                      SizedBox(width: iconGap),
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            chat.isMessageRequest
                                ? context.l10n.unknownSenderTitle
                                : context.l10n.accessibilityUnknownContact,
                            style: context.textTheme.sectionTitle,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (chat.accountJid case final accountJid?
                      when !chat.isMessageRequest &&
                          chat.defaultTransport.isXmpp) ...[
                    SizedBox(height: spacing.xs),
                    Padding(
                      padding: textIndent,
                      child: Text(
                        l10n.contactsRosterAccount(accountJid),
                        style: context.textTheme.supporting,
                      ),
                    ),
                  ],
                  SizedBox(height: spacing.s),
                  if (dismissBelowHeading) ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: dismiss,
                    ),
                    SizedBox(height: spacing.s),
                  ],
                  if (blocking.entryForConversation(chat) != null) ...[
                    Padding(
                      padding: textIndent,
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          context.l10n.blocklistBlockedStatus,
                          style: context.textTheme.muted,
                        ),
                      ),
                    ),
                    SizedBox(height: context.spacing.s),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: context.spacing.s,
                          runSpacing: context.spacing.s,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (chat.isMessageRequest)
                              AxiButton.primary(
                                tooltip: context.l10n.messageRequestMoveToChats,
                                leading: Icon(
                                  LucideIcons.inbox,
                                  size: context.sizing.menuItemIconSize,
                                ),
                                loading:
                                    state.requestAcceptanceStatus.isLoading,
                                disabledReason: context
                                    .chatSettingOfflineReason(chat),
                                onPressed:
                                    state.senderActionPending ||
                                        context.chatSettingOfflineReason(
                                              chat,
                                            ) !=
                                            null
                                    ? null
                                    : () => context.read<ChatBloc>().add(
                                        ChatRequestAccepted(
                                          chatId: chat.chatId,
                                        ),
                                      ),
                                child: Text(
                                  context.l10n.messageRequestMoveToChats,
                                ),
                              )
                            else if (state.requestAcceptanceStatus.isSuccess)
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  context.l10n.senderInChats,
                                  style: context.textTheme.small,
                                ),
                              )
                            else
                              AxiButton.ghost(
                                tooltip: context.l10n.rosterAddTitle,
                                padding: addContactPadding,
                                leading: Icon(
                                  LucideIcons.userPlus,
                                  size: sizing.menuItemIconSize,
                                ),
                                disabledReason: contactOfflineReason,
                                loading: state.contactAddStatus.isLoading,
                                onPressed:
                                    !state.senderActionPending &&
                                        contactOfflineReason == null &&
                                        state.canAddContact
                                    ? () => context.read<ChatBloc>().add(
                                        ChatContactChanged(
                                          chatId: chat.chatId,
                                          contact: true,
                                          failureMessage: context
                                              .l10n
                                              .senderContactUpdateFailed,
                                        ),
                                      )
                                    : null,
                                child: Text(
                                  context.l10n.rosterAddTitle,
                                  textAlign: TextAlign.start,
                                ),
                              ),
                            if (!dismissBelowHeading) dismiss,
                          ],
                        ),
                      ),
                      SizedBox(width: spacing.s),
                      AxiPopover(
                        controller: _actions,
                        padding: EdgeInsets.zero,
                        decoration: ShadDecoration.none,
                        shadows: const [],
                        popover: (_) => MultiBlocProvider(
                          providers: [
                            BlocProvider.value(value: locate<ChatBloc>()),
                            BlocProvider.value(value: locate<ChatsCubit>()),
                            BlocProvider.value(value: locate<BlocklistCubit>()),
                          ],
                          child: _ChatSenderActions(onSelected: _actions.hide),
                        ),
                        child: AxiIconButton.ghost(
                          buttonSize: context.sizing.buttonHeightRegular,
                          iconData: LucideIcons.ellipsisVertical,
                          tooltip: context.l10n.commonMoreOptions,
                          semanticLabel: context.l10n.commonMoreOptions,
                          loading:
                              state.senderActionPending ||
                              blocking.isUpdatingConversation(chat),
                          onPressed:
                              state.senderActionPending ||
                                  blocking.isUpdatingConversation(chat)
                              ? null
                              : _actions.toggle,
                        ),
                      ),
                    ],
                  ),
                  if (chat.isMessageRequest) ...[
                    SizedBox(height: spacing.s),
                    Text(
                      l10n.unknownSenderReplyNotice,
                      style: context.textTheme.supporting,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChatBodyLayout extends StatelessWidget {
  const _ChatBodyLayout({
    required this.composerHeight,
    required this.header,
    required this.child,
  });

  final double composerHeight;
  final Widget Function(double availableWidth) header;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Column(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(
              0,
              constraints.maxHeight -
                  composerHeight -
                  context.sizing.listTileTwoLineMinHeight,
            ),
          ),
          child: SingleChildScrollView(
            primary: false,
            child: header(constraints.maxWidth),
          ),
        ),
        Expanded(child: child),
      ],
    ),
  );
}

class _ChatScaffoldBody extends StatelessWidget {
  const _ChatScaffoldBody({
    required this.owner,
    required this.state,
    required this.chatEntity,
    required this.readOnly,
    required this.isSelfChat,
    required this.isWelcomeChat,
    required this.isGroupChat,
    required this.isEmailComposer,
    required this.chatCalendarAvailable,
    required this.calendarSurfaceActive,
    required this.personalCalendarAvailable,
    required this.currentUserId,
    required this.selfXmppJid,
    required this.selfIdentity,
    required this.selfAvatarPath,
    required this.myOccupantJid,
    required this.selfNick,
    required this.user,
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
    required this.showAttachmentWarning,
    required this.availableChats,
    required this.recipients,
    required this.pendingAttachments,
    required this.settingsState,
    required this.composerSendOnEnter,
    required this.attachmentsEnabled,
    required this.canTogglePins,
    required this.roomBootstrapInProgress,
    required this.roomJoinFailed,
    required this.roomJoinFailureState,
    required this.latestStatuses,
    required this.canRenameContact,
    required this.isChatBlocked,
    required this.chatBlocklistEntry,
    required this.blockAddress,
    required this.isEmailBacked,
    required this.profileJid,
    required this.avatarPathForBareJid,
    required this.avatarPathForTypingParticipant,
    required this.onClearQuote,
  });

  final _ChatState owner;
  final ChatState state;
  final chat_models.Chat? chatEntity;
  final bool readOnly;
  final bool isSelfChat;
  final bool isWelcomeChat;
  final bool isGroupChat;
  final bool isEmailComposer;
  final bool chatCalendarAvailable;
  final bool calendarSurfaceActive;
  final bool personalCalendarAvailable;
  final String? currentUserId;
  final String? selfXmppJid;
  final SelfAvatar selfIdentity;
  final String? selfAvatarPath;
  final String? myOccupantJid;
  final String? selfNick;
  final ChatUser user;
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
  final bool showAttachmentWarning;
  final List<chat_models.Chat> availableChats;
  final List<ComposerRecipient> recipients;
  final List<PendingAttachment> pendingAttachments;
  final SettingsState settingsState;
  final bool composerSendOnEnter;
  final bool attachmentsEnabled;
  final bool canTogglePins;
  final bool roomBootstrapInProgress;
  final bool roomJoinFailed;
  final RoomState? roomJoinFailureState;
  final Map<ComposerRecipientKey, FanOutRecipientState> latestStatuses;
  final bool canRenameContact;
  final bool isChatBlocked;
  final BlocklistEntry? chatBlocklistEntry;
  final String? blockAddress;
  final bool isEmailBacked;
  final String? profileJid;
  final String? Function(String bareJid) avatarPathForBareJid;
  final String? Function(String participant) avatarPathForTypingParticipant;
  final VoidCallback onClearQuote;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<ConnectivityCubit, ConnectivityState, bool>(
      selector: (state) => state.isNetworkUnavailable,
      builder: (context, networkUnavailable) {
        final principalJid = normalizedBareAddressValue(profileJid);
        final isLinkedChat =
            chatEntity != null &&
            principalJid != null &&
            chatEntity!.isLinkedChat(principalJid);
        final isLinkedEmailChat =
            isLinkedChat && chatEntity!.defaultTransport.isEmail;
        final initialTimelineReadinessPending = owner
            ._initialTimelineReadinessPending(state);
        final effectiveTimelineLoading = _effectiveChatTimelineLoadingState(
          messagesLoaded: state.messagesLoaded,
          initialTimelineReadinessPending: initialTimelineReadinessPending,
          loadingTimedOut: owner._chatTimelineLoadingCapReached,
        );
        final loadingMessages = effectiveTimelineLoading.loadingMessages;
        final attachmentsByMessageId = loadingMessages
            ? const <String, List<String>>{}
            : state.attachmentMetadataIdsByMessageId;
        final groupLeaderByMessageId = loadingMessages
            ? const <String, String>{}
            : state.attachmentGroupLeaderByMessageId;
        if (!loadingMessages) {
          owner._ensureMessageCaches(
            items: state.items,
            quotedMessagesById: state.quotedMessagesById,
            searchResults: searchResults ?? const <Message>[],
            searchFiltering: searchFiltering,
            attachmentsByMessageId: attachmentsByMessageId,
            groupLeaderByMessageId: groupLeaderByMessageId,
            emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
          );
        }
        final messageById = loadingMessages
            ? const <String, Message>{}
            : owner._cachedMessageById;
        const emptyAttachments = <String>[];

        String messageKey(Message message) => message.stanzaID;

        List<String> attachmentsForMessage(Message message) {
          final key = messageKey(message);
          return attachmentsByMessageId[key] ?? emptyAttachments;
        }

        final filteredItems = loadingMessages
            ? const <Message>[]
            : owner._cachedFilteredItems;
        final availabilityCoordinator = loadingMessages
            ? null
            : _readAvailabilityShareCoordinator(
                context,
                calendarAvailable: chatCalendarAvailable,
              );
        final availabilityShareOwnersById = <String, String>{};
        if (!loadingMessages) {
          for (final item in filteredItems) {
            final availabilityMessage = item.calendarAvailabilityMessage;
            if (availabilityMessage == null) {
              continue;
            }
            availabilityMessage.maybeMap(
              share: (value) {
                final ownerJid = value.share.overlay.owner;
                final isValid = item.senderMatchesClaimedJid(ownerJid);
                if (isValid) {
                  availabilityShareOwnersById[value.share.id] = ownerJid;
                }
              },
              orElse: () {},
            );
          }
        }
        final isEmailChat = state.chat?.defaultTransport.isEmail == true;
        final inviteLifecycle = loadingMessages
            ? (
                revokedInviteTokens: const <String>{},
                acceptedInviteTokens: const <String>{},
              )
            : resolveActiveInviteLifecycleTokens(
                messages: owner._cachedItems ?? const <Message>[],
                searchResults: searchResults ?? const <Message>[],
                searchFiltering: searchFiltering,
              );
        final xmppCapabilities = state.xmppCapabilities;
        final supportsMarkers =
            isEmailChat || xmppCapabilities?.supportsMarkers == true;
        final supportsReceipts =
            isEmailChat || xmppCapabilities?.supportsReceipts == true;
        final meetingAttachments = context
            .select<
              MeetingBloc?,
              Map<
                ({int accountId, String messageId, String attachmentId}),
                String
              >
            >(
              (bloc) =>
                  bloc?.state.attachmentMailboxesForChat(state.chat?.chatId) ??
                  const {},
            );
        final timelineItems = loadingMessages
            ? const <ChatTimelineItem>[]
            : buildMainChatTimelineItems(
                emailTimelineBodies: state.emailTimelineBodies,
                messages: filteredItems,
                loadingMessages: loadingMessages,
                unreadBoundaryMessageId: state.unreadBoundaryMessageId,
                emptyStateCreatedAt: _selectionSpacerTimestamp,
                unreadDividerItemId: _unreadDividerMessageId,
                unreadDividerLabel: context.l10n.chatUnreadDividerLabel,
                emptyStateItemId: _emptyStateMessageId,
                emptyStateLabel: _chatEmptyTimelineLabel(
                  searchFiltering: searchFiltering,
                  loadingCapReached: owner._chatTimelineLoadingCapReached,
                  isEmailBacked: isEmailBacked,
                  hasMessages: filteredItems.isNotEmpty,
                  searchLabel: context.l10n.chatEmptySearch,
                  timedOutEmailLabel:
                      context.l10n.chatEmailLoadTimedOutEmptyMessages,
                  emptyLabel: context.l10n.chatEmptyMessages,
                ),
                unavailableEmailContentLabel:
                    context.l10n.messageErrorServiceUnavailable,
                emailEncryptionStatusLabel:
                    context.l10n.chatEmailEncryptionStatusLabel,
                deriveEmailHtmlIfMissing: false,
                isGroupChat: isGroupChat,
                isEmailChat: isEmailChat,
                staleUnackedCutoff: DateTime.timestamp().subtract(
                  XmppStreamManagementManager.ackTimeoutDuration,
                ),
                profileJid: profileJid,
                resolvedEmailSelfJid: resolvedEmailSelfJid,
                currentUserId: currentUserId,
                selfUserId: user.id,
                selfDisplayName: user.firstName ?? '',
                selfAvatarPath: selfAvatarPath,
                myOccupantJid: myOccupantJid,
                selfNick: selfNick,
                roomState: state.roomState,
                roomMemberSections: state.roomMemberSections,
                chat: state.chat,
                messageById: messageById,
                shareContexts: shareContexts,
                emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
                emailFullHtmlUnavailable: state.emailFullHtmlUnavailable,
                emailFullMessageLoading: state.emailFullMessageLoading,
                revokedInviteTokens: inviteLifecycle.revokedInviteTokens,
                acceptedInviteTokens: inviteLifecycle.acceptedInviteTokens,
                inviteRoomFallbackLabel:
                    context.l10n.chatInviteRoomFallbackLabel,
                inviteBodyLabel: context.l10n.chatInviteBodyLabel,
                inviteRevokedBodyLabel: context.l10n.chatInviteRevokedLabel,
                inviteAcceptedBodyLabel: context.l10n.chatInviteAcceptedLabel,
                unknownAuthorLabel: context.l10n.commonUnknownLabel,
                inviteActionLabel: context.l10n.chatInviteActionLabel,
                supportsMarkers: supportsMarkers,
                supportsReceipts: supportsReceipts,
                metadataFor: (id) => state.fileMetadataById[id],
                attachmentsForMessage: attachmentsForMessage,
                meetingMailboxForAttachment: meetingAttachments.isEmpty
                    ? null
                    : (message, attachmentId) =>
                          message.chatId != state.chat?.chatId
                          ? null
                          : meetingAttachments[(
                              accountId: message.deltaAccountId,
                              messageId: message.stanzaID,
                              attachmentId: attachmentId,
                            )],
                reactionPreviewsForMessage: owner._reactionPreviewsForMessage,
                participantsForBanner: owner._participantsForBanner,
                avatarPathForBareJid: avatarPathForBareJid,
                ownerJidForShare: (shareId) =>
                    availabilityShareOwnersById[shareId] ??
                    availabilityCoordinator?.ownerJidForShare(shareId),
                errorLabel: (error) => error.label(context.l10n),
                errorLabelWithBody: (error, body) => context.l10n
                    .chatMessageErrorWithBody(error.label(context.l10n), body),
              );
        final focusedMessage = state.focused;
        final focusedTimelineMessageItem = focusedMessage == null
            ? null
            : timelineItems
                  .whereType<ChatTimelineMessageItem>()
                  .where((item) => item.id == focusedMessage.stanzaID)
                  .firstOrNull;
        final chatMainBody = _ChatBodyLayout(
          composerHeight: owner._bottomSectionHeight,
          header: (availableWidth) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ChatAlert(),
              _UnknownSenderBanner(
                readOnly: readOnly,
                isSelfChat: isSelfChat,
                availableWidth: availableWidth,
              ),
              if (chatEntity?.pendingRoomBookmark == true)
                const _PendingRoomBookmarkBanner(),
            ],
          ),
          child: IgnorePointer(
            ignoring: !owner._chatRoute.allowsChatInteraction,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final spacing = context.spacing;
                final messageListHorizontalPadding = spacing.s;
                final pinnedPanelMinHeight = 0.0;
                final rawContentWidth = math.max(0.0, constraints.maxWidth);
                final availableWidth = math.max(
                  0.0,
                  rawContentWidth - (messageListHorizontalPadding * 2),
                );
                final isCompact = availableWidth < smallScreen;
                final pinnedPanelMaxHeight = math.max(
                  pinnedPanelMinHeight,
                  constraints.maxHeight - owner._bottomSectionHeight,
                );
                final pinnedMessageIds = state.pinnedMessages
                    .map((item) => item.messageStanzaId)
                    .toSet();
                final selfPinnedMessageIds = state.pinnedMessages
                    .where((item) => item.pinnedBySelf)
                    .map((item) => item.messageStanzaId)
                    .toSet();
                final canClearAnyPins =
                    isGroupChat && (state.roomState?.canManagePins ?? false);
                final importantMessageIds = loadingMessages
                    ? const <String>{}
                    : context.select<FoldersCubit, Set<String>>((cubit) {
                        final items = cubit.state.items;
                        if (items == null) {
                          return const <String>{};
                        }
                        return items
                            .map((item) => item.messageReferenceId.trim())
                            .where((value) => value.isNotEmpty)
                            .toSet();
                      });

                bool isPinnedMessage(Message message) {
                  return message.referenceIds.any(pinnedMessageIds.contains);
                }

                bool isPinActionActiveMessage(Message message) {
                  if (canClearAnyPins && isPinnedMessage(message)) {
                    return true;
                  }
                  return message.referenceIds.any(
                    selfPinnedMessageIds.contains,
                  );
                }

                bool canTogglePinMessage(Message message) {
                  final chat = chatEntity;
                  if (chat == null || !canTogglePins) {
                    return false;
                  }
                  return canTogglePinForMessage(
                    chat: chat,
                    message: message,
                    roomState: state.roomState,
                    selfJid: accountJidForPins,
                  );
                }

                bool isImportantMessage(Message message) {
                  return message.referenceIds.any(importantMessageIds.contains);
                }

                final selectedMessages = loadingMessages
                    ? const <Message>[]
                    : owner._collectSelectedMessages(filteredItems);
                if (!loadingMessages &&
                    owner._multiSelectActive &&
                    selectedMessages.isEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!owner.mounted) return;
                    owner._clearMultiSelection();
                  });
                }
                const compactBubbleWidthFraction = 0.8;
                const regularBubbleWidthFraction = 0.8;
                const selectionExtrasPreferredMaxWidth = 500.0;
                final selectionCutoutDepth = spacing.m;
                final selectionOuterInset =
                    selectionCutoutDepth +
                    (SelectionIndicator.size(context) / 2);
                final messageRowAvatarReservation = spacing.l;
                final baseBubbleMaxWidth = math.min(
                  availableWidth *
                      (isCompact
                          ? compactBubbleWidthFraction
                          : regularBubbleWidthFraction),
                  EnvScope.of(context).isDesktopPlatform
                      ? context.sizing.chatMessageMaxWidth
                      : availableWidth,
                );
                final inboundAvatarReservation = isGroupChat
                    ? messageRowAvatarReservation
                    : 0.0;
                final inboundClampedBubbleWidth = baseBubbleMaxWidth.clamp(
                  0.0,
                  availableWidth - inboundAvatarReservation,
                );
                final outboundClampedBubbleWidth = baseBubbleMaxWidth.clamp(
                  0.0,
                  availableWidth,
                );
                final inboundMessageRowMaxWidth = math.min(
                  availableWidth - inboundAvatarReservation,
                  inboundClampedBubbleWidth + selectionOuterInset,
                );
                final outboundMessageRowMaxWidth = math.min(
                  availableWidth,
                  outboundClampedBubbleWidth + selectionOuterInset,
                );
                final messageRowMaxWidth = rawContentWidth;
                const pinnedPreviewMessagePrefix = 'pinned-preview:';
                final composerOverlaySpacer =
                    ChatTimelineComposerOverlaySpacerItem(
                      id: _composerOverlaySpacerMessageId,
                      createdAt: _selectionSpacerTimestamp,
                    );
                final mainTimelineItems = loadingMessages
                    ? const <ChatTimelineItem>[]
                    : <ChatTimelineItem>[
                        if (!searchFiltering) composerOverlaySpacer,
                        ...timelineItems,
                        if (searchFiltering) composerOverlaySpacer,
                        if (chatEntity?.type == ChatType.chat &&
                            !isLinkedChat &&
                            !searchFiltering &&
                            !state.hasMoreLocalMessages &&
                            state.relatedChatHistory.isNotEmpty)
                          ChatTimelineRelatedHistoryItem(
                            id: '__related_chat_history__',
                            createdAt: _selectionSpacerTimestamp,
                            sources: state.relatedChatHistory,
                          ),
                      ];
                owner._syncTimelineItems(mainTimelineItems);
                final locate = context.read;
                late final MessageListOptions dashMessageListOptions;
                dashMessageListOptions = MessageListOptions(
                  scrollController: owner._scrollController,
                  scrollPhysics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  separatorFrequency: SeparatorFrequency.days,
                  dateSeparatorBuilder: (date) {
                    if (date.isAtSameMomentAs(_selectionSpacerTimestamp)) {
                      return const SizedBox.shrink();
                    }
                    if (context.designMode.isRefined) {
                      return DefaultDateSeparator(
                        date: date,
                        messageListOptions: dashMessageListOptions,
                        padding: EdgeInsets.symmetric(
                          vertical: context.spacing.m,
                        ),
                        textStyle: context.textTheme.metadata,
                      );
                    }
                    return DefaultDateSeparator(
                      date: date,
                      messageListOptions: dashMessageListOptions,
                    );
                  },
                  typingBuilder: (_) => const SizedBox.shrink(),
                  onLoadEarlier:
                      loadingMessages ||
                          searchFiltering ||
                          !state.canLoadEarlier
                      ? null
                      : () async {
                          locate<ChatBloc>().add(const ChatLoadEarlier());
                        },
                  loadEarlierBuilder: Padding(
                    padding: EdgeInsets.all(context.spacing.m),
                    child: const Center(child: AxiProgressIndicator()),
                  ),
                );
                final composerHintText = isEmailComposer
                    ? context.l10n.chatComposerEmailHint
                    : chatEntity?.defaultTransport.isXmpp == true &&
                          chatEntity?.type == ChatType.chat
                    ? chatEntity!.encryptionProtocol.isOmemo
                          ? context.l10n.chatComposerEncryptedMessageHint
                          : context.l10n.chatComposerPlaintextMessageHint
                    : context.l10n.chatComposerMessageHint;
                final quotedMessage =
                    owner._quotedDraft ??
                    (_ChatState._debugShowAllComposerBanners &&
                            filteredItems.isNotEmpty
                        ? filteredItems.first
                        : null);
                final quotedIsSelf = quotedMessage == null
                    ? false
                    : owner._isQuotedMessageFromSelf(
                        quotedMessage: quotedMessage,
                        isGroupChat: isGroupChat,
                        roomState: state.roomState,
                        accountJid: chatEntity?.accountJid,
                      );
                final quotedSenderLabel = quotedMessage == null
                    ? null
                    : quotedIsSelf
                    ? context.l10n.chatSenderYou
                    : owner._quotedSenderLabel(
                        quotedMessage: quotedMessage,
                        isGroupChat: isGroupChat,
                        roomState: state.roomState,
                        chatDisplayName: resolvedDirectChatDisplayName,
                        l10n: context.l10n,
                      );
                final composerErrorKey = state.composerError;
                final providerConnectionMessage =
                    isLinkedEmailChat &&
                        state.emailChatSendingAvailable &&
                        !networkUnavailable
                    ? state.externalEmailAccount?.connectionMessage(
                        context.l10n,
                      )
                    : null;
                final composerErrorMessage =
                    owner._inlineComposerError ??
                    composerErrorKey?.label(context.l10n) ??
                    providerConnectionMessage;
                final encryptionErrorMessage =
                    !readOnly && chatEntity?.encryptionProtocol.isOmemo == true
                    ? state.encryptionFailure?.label(context.l10n)
                    : null;
                final VoidCallback? onEncryptionReview =
                    !readOnly &&
                        chatEntity?.encryptionProtocol.isOmemo == true &&
                        state.encryptionDevices?.needsReview == true
                    ? () => showAdvancedEncryption(context, chatEntity!.chatId)
                    : null;
                final VoidCallback? onComposerErrorCleared =
                    owner._inlineComposerError != null
                    ? owner._clearInlineComposerError
                    : composerErrorKey == null ||
                          (!isLinkedEmailChat &&
                              state.emailSyncState.requiresAttention &&
                              composerErrorKey ==
                                  ChatMessageKey.messageErrorServiceUnavailable)
                    ? null
                    : () => locate<ChatBloc>().add(
                        const ChatComposerErrorCleared(),
                      );
                final composerNotices = _ComposerNotices(
                  composerError: composerErrorMessage,
                  onComposerErrorCleared: onComposerErrorCleared,
                  encryptionError: encryptionErrorMessage,
                  onEncryptionReview: onEncryptionReview,
                  showPinnedMessageBanner: state.showPinnedMessageBanner,
                  onPinnedMessageBannerViewed: () {
                    locate<ChatBloc>().add(
                      const ChatPinnedMessageNoticeHidden(),
                    );
                    owner._openPinnedMessages();
                  },
                  onPinnedMessageBannerHidden: () => locate<ChatBloc>().add(
                    const ChatPinnedMessageNoticeHidden(),
                  ),
                  showAttachmentWarning: showAttachmentWarning,
                );
                final showComposerNotices =
                    composerErrorMessage?.isNotEmpty == true ||
                    encryptionErrorMessage != null ||
                    onEncryptionReview != null ||
                    state.showPinnedMessageBanner ||
                    showAttachmentWarning;
                Widget? overlayNotices = showComposerNotices
                    ? composerNotices
                    : (_ChatState._debugShowAllComposerBanners
                          ? const _DebugComposerNotices()
                          : null);
                final relatedChatUnreadCount = state.relatedChatHistory.fold(
                  0,
                  (count, source) => count + source.unreadCount,
                );
                if (chatEntity?.type == ChatType.chat &&
                    !isLinkedChat &&
                    relatedChatUnreadCount > 0) {
                  final currentNotices = overlayNotices;
                  overlayNotices = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _RelatedChatUnreadNotice(
                        count: relatedChatUnreadCount,
                        onPressed: () => unawaited(
                          locate<ChatsCubit>().openChat(
                            jid: state.relatedChatHistory.first.chatId,
                          ),
                        ),
                      ),
                      if (currentNotices != null) ...[
                        SizedBox(height: context.spacing.s),
                        currentNotices,
                      ],
                    ],
                  );
                }
                final replySource = owner._replySource;
                Widget? sourceBanner;
                if (quotedMessage != null && quotedSenderLabel != null) {
                  sourceBanner = ComposerQuoteBanner(
                    key: ValueKey(quotedMessage.stanzaID),
                    senderLabel: quotedSenderLabel,
                    previewText: _composerSourcePreview(
                      quotedMessage,
                      context.l10n,
                    ),
                    isSelf: quotedIsSelf,
                    onClear: onClearQuote,
                    onReturnToSource:
                        !readOnly &&
                            replySource != null &&
                            replySource.chatId == chatEntity?.chatId
                        ? () => owner._returnToComposerSource(
                            replySource.chatId,
                            replySource.itemKey,
                          )
                        : null,
                  );
                }
                if (owner._editSource case final source?
                    when !readOnly &&
                        source.message.chatId == chatEntity?.chatId) {
                  sourceBanner = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ?sourceBanner,
                      ComposerQuoteBanner.editSource(
                        key: ValueKey(('edit', source.itemKey)),
                        previewText: _composerSourcePreview(
                          source.message,
                          context.l10n,
                        ),
                        onReturnToSource: () => owner._returnToComposerSource(
                          source.message.chatId,
                          source.itemKey,
                        ),
                        onClear: owner._dismissEditSource,
                      ),
                    ],
                  );
                }
                final demoTypingAvatars = owner._demoTypingParticipants(state);
                final typingAvatars = demoTypingAvatars.isNotEmpty
                    ? demoTypingAvatars
                    : state.typingParticipants.isNotEmpty
                    ? state.typingParticipants
                    : const <String>[];
                final typingAvatarPaths = <String, String>{};
                for (final participant in typingAvatars) {
                  final path = avatarPathForTypingParticipant(participant);
                  if (path == null || path.isEmpty) {
                    continue;
                  }
                  typingAvatarPaths[participant] = path;
                }
                final typingVisible =
                    state.typing == true || typingAvatars.isNotEmpty;
                Widget? composerOverlayBanner;
                final Widget bottomContent;
                if (owner._multiSelectActive && selectedMessages.isNotEmpty) {
                  final targets = List<Message>.of(
                    selectedMessages,
                    growable: false,
                  );
                  final chat = state.chat;
                  final canReact =
                      chat != null &&
                      targets.every(
                        (message) => message.canSendXmppReaction(
                          chatDefaultTransport: chat.defaultTransport,
                        ),
                      );
                  final canForward =
                      targets.length == 1 &&
                      targets.single.pseudoMessageType == null;
                  composerOverlayBanner = _MessageSelectionToolbar(
                    count: targets.length,
                    onClear: owner._clearMultiSelection,
                    onCopy: () =>
                        owner._copySelectedMessages(List<Message>.of(targets)),
                    onShare: () =>
                        owner._shareSelectedMessages(List<Message>.of(targets)),
                    shareStatus: owner._shareRequestStatus,
                    onForward: canForward
                        ? () => owner._forwardSelectedMessages(
                            List<Message>.of(targets),
                          )
                        : null,
                    onAddToCalendar: () =>
                        owner._addSelectedToCalendar(List<Message>.of(targets)),
                    showReactions: canReact,
                    onReactionSelected: canReact
                        ? (emoji) => owner._toggleQuickReactionForMessages(
                            targets,
                            emoji,
                          )
                        : null,
                    onReactionPicker: canReact
                        ? () => owner._handleMultiReactionSelection(
                            List<Message>.of(targets),
                          )
                        : null,
                  );
                  bottomContent = const SizedBox.shrink();
                } else if (owner._chatRoute.isSearch) {
                  owner._ensureRecipientBarHeightCleared();
                  bottomContent = const _ChatBottomSafeAreaSpacer();
                } else if (chatEntity?.isAxiImServerAnnouncementThread ==
                    true) {
                  owner._ensureRecipientBarHeightCleared();
                  bottomContent = const _ChatBottomSafeAreaSpacer();
                } else if (isLinkedEmailChat &&
                    !state.emailChatSendingAvailable) {
                  owner._ensureRecipientBarHeightCleared();
                  composerOverlayBanner = _LinkedEmailComposerBanner(
                    linkedAccountJid: chatEntity!.accountJid!,
                    account: state.externalEmailAccount,
                    principalAccountJid: principalJid,
                    availability: state.emailSendingAvailability,
                    onManageSendingAccess: () => showHostedAccountAccessDialog(
                      context,
                      accountJid: principalJid,
                      title: context.l10n.manageSendingAccess,
                    ),
                    continuing: owner._principalContinuation != null,
                    onContinueAsPrincipal:
                        owner._principalContinuation == null &&
                            !owner._inlineSendDispatching &&
                            !state.composerSendStatus.isLoading
                        ? () =>
                              owner._continueFromLinkedChat(chatEntity!.chatId)
                        : null,
                    onSettings:
                        owner.widget.onExternalEmailSettingsRequested ??
                        () => owner._openExternalMailboxSettings(
                          chatEntity!.accountJid!,
                        ),
                  );
                  bottomContent = const _ChatBottomSafeAreaSpacer();
                } else if (readOnly) {
                  owner._ensureRecipientBarHeightCleared();
                  composerOverlayBanner = const _ReadOnlyComposerBanner();
                  bottomContent = const _ChatBottomSafeAreaSpacer();
                } else {
                  final Widget composerChild;
                  if (owner._composerExpanded && isEmailComposer) {
                    final sendBlocker = owner._inlineComposerSendBlocker(
                      chatState: state,
                      settings: settingsState,
                    );
                    composerChild = _InlineExpandedDraftComposerSection(
                      key: const ValueKey<String>('expanded-composer'),
                      enabled:
                          !roomBootstrapInProgress &&
                          !roomJoinFailed &&
                          !owner._inlineComposerEditingLocked,
                      controller: owner._inlineComposerController,
                      recipients: recipients,
                      availableChats: availableChats,
                      latestStatuses: latestStatuses,
                      pendingAttachments: pendingAttachments,
                      selfJid: selfXmppJid,
                      sendingFromAddress:
                          chatEntity?.canChooseConversationAccount == true
                          ? chatEntity!.accountJid
                          : null,
                      onSelectAccount: owner._selectConversationAccount,
                      selfIdentity: selfIdentity,
                      tapRegionGroup: owner._composerTapRegionGroup,
                      hasDraftContent: owner._hasInlineComposerDraftContent(
                        state,
                      ),
                      hasTrackedDraft: owner._inlineComposerDraftId != null,
                      sendBlocker: sendBlocker,
                      sendEnabled:
                          !owner._inlineSendDispatching &&
                          owner._principalContinuation == null,
                      sending:
                          owner._inlineSendDispatching ||
                          state.composerSendStatus.isLoading,
                      actionsEnabled: !owner._inlineComposerEditingLocked,
                      addingAttachment: owner._sendingAttachment,
                      onTextChanged: owner._handleComposerTextChanged,
                      onSubjectChanged: owner._handleSubjectChanged,
                      onMinimize: owner._minimizeEmailComposer,
                      onRecipientAdded: owner._handleRecipientAdded,
                      deliveryModes: chatEntity == null
                          ? const {}
                          : owner._deliveryModes(
                              chatEntity!,
                              state,
                              settingsState,
                              selfXmppJid,
                            ),
                      deliveryMode: owner._deliveryMode,
                      onDeliveryModeChanged: owner._changeDeliveryMode,
                      onRecipientMoved: owner._moveRecipient,
                      onRecipientRemoved: owner._handleRecipientRemoved,
                      onAddAttachment:
                          attachmentsEnabled && !owner._sendingAttachment
                          ? () => owner._handleAttachmentPressed(state)
                          : null,
                      onAttachmentsDropped:
                          attachmentsEnabled && !owner._sendingAttachment
                          ? (result) =>
                                owner._handleAttachmentsDropped(state, result)
                          : null,
                      onAttachmentRetry: (pending) {
                        final chat = chatEntity;
                        if (chat == null) {
                          return;
                        }
                        unawaited(
                          owner._retryPendingAttachment(
                            pending,
                            chat: chat,
                            quotedDraft: owner._quotedDraft,
                          ),
                        );
                      },
                      onAttachmentRemove: owner._removePendingAttachment,
                      onPendingAttachmentPressed:
                          owner._handlePendingAttachmentPressed,
                      pendingAttachmentMenuActionsBuilder: (pending) =>
                          owner._pendingAttachmentMenuItems(
                            pending,
                            chat: chatEntity,
                            quotedDraft: owner._quotedDraft,
                          ),
                      onSend: (composerHadInputFocus) =>
                          owner._handleSendMessage(
                            chatState: state,
                            composerHadInputFocus: composerHadInputFocus,
                          ),
                      onSave: owner._handleInlineComposerSavePressed,
                      onDiscard: owner._handleInlineComposerDiscardPressed,
                      onTaskDropped:
                          attachmentsEnabled && !owner._sendingAttachment
                          ? owner._handleTaskDrop
                          : null,
                    );
                  } else {
                    composerChild = _ChatComposerSection(
                      key: owner._inlineComposerKey,
                      isEmailComposer: isEmailComposer,
                      showRecipientBar: chatEntity?.isXmppRoom != true,
                      enabled:
                          !roomBootstrapInProgress &&
                          !roomJoinFailed &&
                          !owner._inlineComposerEditingLocked,
                      hintText: composerHintText,
                      controller: owner._inlineComposerController,
                      recipients: recipients,
                      availableChats: availableChats,
                      latestStatuses: latestStatuses,
                      pendingAttachments: pendingAttachments,
                      composerHasText: owner._composerHasContent,
                      composerMinLines: 1,
                      composerMaxLines: 6,
                      sendEnabled:
                          !owner._inlineSendDispatching &&
                          owner._principalContinuation == null,
                      sending:
                          owner._inlineSendDispatching ||
                          state.composerSendStatus.isLoading,
                      selfJid: selfXmppJid,
                      sendingFromAddress:
                          chatEntity?.canChooseConversationAccount == true
                          ? chatEntity!.accountJid
                          : isLinkedChat
                          ? chatEntity!.accountJid
                          : state.relatedChatHistory.isNotEmpty
                          ? selfXmppJid
                          : null,
                      onSelectAccount:
                          chatEntity?.canChooseConversationAccount == true
                          ? owner._selectConversationAccount
                          : null,
                      selfIdentity: selfIdentity,
                      composerError: null,
                      onComposerErrorCleared: null,
                      showAttachmentWarning: false,
                      tapRegionGroup: owner._composerTapRegionGroup,
                      onTextChanged: owner._handleComposerTextChanged,
                      onSubjectChanged: owner._handleSubjectChanged,
                      onSubjectSubmitted: () =>
                          owner._inlineComposerController.requestTextFocus(),
                      showExpandDraftAction: isEmailComposer,
                      expandDraftEnabled: !pendingAttachments.any(
                        (pending) => pending.isPreparing,
                      ),
                      onExpandDraftPressed: owner._expandEmailComposer,
                      onRecipientAdded: owner._handleRecipientAdded,
                      deliveryModes: chatEntity == null
                          ? const {}
                          : owner._deliveryModes(
                              chatEntity!,
                              state,
                              settingsState,
                              selfXmppJid,
                            ),
                      deliveryMode: owner._deliveryMode,
                      onDeliveryModeChanged: owner._changeDeliveryMode,
                      onRecipientMoved: owner._moveRecipient,
                      onRecipientRemoved: owner._handleRecipientRemoved,
                      onAttachmentsDropped:
                          attachmentsEnabled && !owner._sendingAttachment
                          ? (result) =>
                                owner._handleAttachmentsDropped(state, result)
                          : null,
                      onAttachmentRetry: (pending) {
                        final chat = chatEntity;
                        if (chat == null) {
                          return;
                        }
                        unawaited(
                          owner._retryPendingAttachment(
                            pending,
                            chat: chat,
                            quotedDraft: owner._quotedDraft,
                          ),
                        );
                      },
                      onAttachmentRemove: owner._removePendingAttachment,
                      onPendingAttachmentPressed:
                          owner._handlePendingAttachmentPressed,
                      pendingAttachmentMenuActionsBuilder: (pending) =>
                          owner._pendingAttachmentMenuItems(
                            pending,
                            chat: chatEntity,
                            quotedDraft: owner._quotedDraft,
                          ),
                      buildComposerAccessories:
                          ({
                            required bool canSend,
                            required bool sending,
                            required TextEditingController textController,
                            required FocusNode attachmentButtonFocusNode,
                          }) => owner._composerAccessories(
                            canSend: canSend,
                            sending: sending,
                            attachmentsEnabled: attachmentsEnabled,
                            textController: textController,
                            attachmentButtonFocusNode:
                                attachmentButtonFocusNode,
                            chatState: state,
                          ),
                      onTaskDropped:
                          attachmentsEnabled && !owner._sendingAttachment
                          ? owner._handleTaskDrop
                          : null,
                      sendOnEnter: composerSendOnEnter,
                      onSend: (composerHadInputFocus) =>
                          owner._handleSendMessage(
                            chatState: state,
                            composerHadInputFocus: composerHadInputFocus,
                          ),
                    );
                    if (roomBootstrapInProgress) {
                      composerOverlayBanner =
                          const _RoomBootstrapComposerBanner();
                    } else if (roomJoinFailureState != null) {
                      composerOverlayBanner = _RoomJoinFailureComposerBanner(
                        detail:
                            roomJoinFailureState!.joinErrorText ??
                            roomJoinFailureState!.selfPresenceReason,
                      );
                    }
                    if (isChatBlocked) {
                      composerOverlayBanner ??=
                          const _BlockedContactComposerBanner();
                    }
                  }
                  final currentNotices = overlayNotices;
                  overlayNotices = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ?currentNotices,
                      _ComposerBannerVisibility(
                        visible:
                            state.showAxichatInvitePrompt &&
                            !isChatBlocked &&
                            (!context.designMode.isRefined ||
                                (quotedMessage == null &&
                                    composerErrorMessage == null)),
                        minimumVisibleDuration: Duration.zero,
                        slideOffset: context.motion.composerBannerSlideOffset,
                        child: AxichatInvitePrompt(
                          onPrepare:
                              owner._canPrepareAxichatInvitation &&
                                  !state.composerSendStatus.isLoading &&
                                  !state.axichatInvitePromptStatus.isLoading
                              ? owner._prepareAxichatInvitation
                              : null,
                          onDismiss: state.axichatInvitePromptStatus.isLoading
                              ? null
                              : () => context.read<ChatBloc>().add(
                                  ChatAxichatInvitePromptDismissed(
                                    chatId: chatEntity!.chatId,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  );
                  bottomContent = _ComposerModeTransition(child: composerChild);
                }
                composerOverlayBanner ??=
                    _ChatState._debugShowAllComposerBanners
                    ? const _DebugComposerOverlayBanner()
                    : null;
                if (_ChatState._debugCycleComposerBanners) {
                  sourceBanner = null;
                  overlayNotices = null;
                  composerOverlayBanner = _DebugComposerBannerCycle(
                    interval: context.motion.statusBannerSuccessDuration,
                  );
                }
                return _ChatMainConversationSection(
                  searchFiltering: searchFiltering,
                  searchPanel: owner._chatRoute.isSearch
                      ? const _ChatTopPanelVisibility(
                          visible: true,
                          child: _ChatSearchPanel(),
                        )
                      : null,
                  chatEntity: chatEntity,
                  state: state,
                  pinnedPanelVisible: owner._pinnedPanelVisible,
                  pinnedPanelMaxHeight: pinnedPanelMaxHeight,
                  accountJidForPins: accountJidForPins,
                  canTogglePins: canTogglePins,
                  chatCalendarAvailable: chatCalendarAvailable,
                  personalCalendarAvailable: personalCalendarAvailable,
                  attachmentsBlockedForChat: attachmentsBlockedForChat,
                  pinnedPreviewMessagePrefix: pinnedPreviewMessagePrefix,
                  isGroupChat: isGroupChat,
                  isEmailChat: isEmailChat,
                  currentUserId: currentUserId,
                  selfXmppJid: selfXmppJid,
                  selfUserId: user.id,
                  selfDisplayName: user.firstName ?? _emptyText,
                  selfAvatarPath: selfAvatarPath,
                  myOccupantJid: myOccupantJid,
                  selfNick: selfNick,
                  resolvedEmailSelfJid: resolvedEmailSelfJid,
                  resolvedDirectChatDisplayName: resolvedDirectChatDisplayName,
                  supportsMarkers: supportsMarkers,
                  supportsReceipts: supportsReceipts,
                  messageById: messageById,
                  shareContexts: shareContexts,
                  revokedInviteTokens: inviteLifecycle.revokedInviteTokens,
                  acceptedInviteTokens: inviteLifecycle.acceptedInviteTokens,
                  availabilityCoordinator: availabilityCoordinator,
                  availabilityShareOwnersById: availabilityShareOwnersById,
                  availabilityActorId: availabilityActorId,
                  availableWidth: availableWidth,
                  inboundMessageRowMaxWidth: inboundMessageRowMaxWidth,
                  outboundMessageRowMaxWidth: outboundMessageRowMaxWidth,
                  inboundClampedBubbleWidth: inboundClampedBubbleWidth,
                  outboundClampedBubbleWidth: outboundClampedBubbleWidth,
                  messageRowMaxWidth: messageRowMaxWidth,
                  selectionExtrasPreferredMaxWidth:
                      selectionExtrasPreferredMaxWidth,
                  readOnly: readOnly,
                  active: owner.widget.active,
                  isWelcomeChat: isWelcomeChat,
                  multiSelectActive: owner._multiSelectActive,
                  selectedMessageId: owner._selectedMessageId,
                  normalizedXmppSelfJid: normalizedXmppSelfJid,
                  normalizedEmailSelfJid: normalizedEmailSelfJid,
                  messageFontSize: settingsState.messageTextSize.fontSize,
                  loadingMessages: loadingMessages,
                  hideTimelineUntilInitialReadiness: effectiveTimelineLoading
                      .hideTimelineUntilInitialReadiness,
                  mainTimelineItems: mainTimelineItems,
                  messageListOptions: dashMessageListOptions,
                  onRenderedMessagesChanged: (messages) {
                    owner._handleRenderedMessagesChanged(
                      messages,
                      locate: locate,
                    );
                  },
                  renderedMessagesHydrationKey: (
                    state.emailServiceAvailable,
                    state.emailSelfJid,
                    owner._completedUnreadDividerScrollRequestId,
                  ),
                  typingVisible: typingVisible,
                  typingAvatars: typingAvatars,
                  typingAvatarPaths: typingAvatarPaths,
                  sourceBanner: sourceBanner,
                  overlayNotices: overlayNotices,
                  composerOverlayBanner: composerOverlayBanner,
                  bottomPaneMaxHeight: constraints.maxHeight,
                  onBottomPaneSizeChange: owner._updateBottomSectionHeight,
                  bottomContent: bottomContent,
                  shareRequestStatus: owner._shareRequestStatus,
                  copyEnabled: owner._copyOperation == null,
                  bubbleRegionRegistry: owner._bubbleRegionRegistry,
                  bubbleTopAnchorRegistry: owner._bubbleTopAnchorRegistry,
                  selectionTapRegionGroup: owner._selectionTapRegionGroup,
                  unreadDividerKey: owner._unreadDividerKey,
                  onTimelineItemMounted: owner._handleTimelineItemMounted,
                  onTimelineItemUnmounted: owner._handleTimelineItemUnmounted,
                  onUserScrollIntent: owner._handleTimelineUserScrollIntent,
                  messageKeys: owner._messageKeys,
                  bubbleWidthByMessageId: owner._bubbleWidthByMessageId,
                  shouldAnimateMessage: owner._shouldAnimateMessage,
                  isPinnedMessage: isPinnedMessage,
                  isPinActionActiveMessage: isPinActionActiveMessage,
                  canTogglePinMessage: canTogglePinMessage,
                  isImportantMessage: isImportantMessage,
                  onClosePinnedMessages: owner._closePinnedMessages,
                  metadataFor: (metadataId) =>
                      owner._metadataFor(state: state, metadataId: metadataId),
                  metadataPendingFor: (metadataId) => owner._metadataPending(
                    state: state,
                    metadataId: metadataId,
                  ),
                  loadedEmailImageMessageIds: owner._loadedEmailImageMessageIds,
                  onEmailImagesApproved: owner._handleEmailImagesApproved,
                  attachmentsForMessage: attachmentsForMessage,
                  reactionPreviewsForMessage: owner._reactionPreviewsForMessage,
                  participantsForBanner: owner._participantsForBanner,
                  avatarPathForBareJid: avatarPathForBareJid,
                  onMessageLinkTap: owner._handleLinkTap,
                  messageListKey: owner._messageListKey,
                  onPointerMove: owner._handleOutsideTapMove,
                  onPointerUp: owner._handleOutsideTapUp,
                  onPointerCancel: owner._handleOutsideTapCancel,
                  onTapOutsideRequested: owner._armOutsideTapDismiss,
                  resolveViewData: owner._resolveTimelineMessageViewData,
                  resolveInteractionData:
                      owner._resolveTimelineMessageInteractionData,
                  composeBubbleContent:
                      owner._composeTimelineMessageBubbleContent,
                  replyResolving: owner._openingMessageDraft != null,
                  replyEnabled:
                      chatEntity?.isXmppRoom != true || owner._roomReplyEnabled,
                  onReplyRequested: owner._handleReplyRequested,
                  onForwardRequested: owner._handleForward,
                  onCopyRequested: owner._copyMessage,
                  onShareRequested: owner._shareMessage,
                  onAddToCalendarRequested: owner._handleAddToCalendar,
                  onDetailsRequested: owner._showMessageDetailsById,
                  onDeleteRequested: (message) =>
                      owner._handleDeleteMessageForMe(
                        message,
                        deleteFromMailbox:
                            state.chat != null &&
                            message.requiresMailboxDeletion(state.chat!),
                      ),
                  deletionPending: owner._messageDeletionAction != null,
                  onStartMultiSelectRequested: (message) =>
                      unawaited(owner._startMultiSelect(message)),
                  onResendRequested: owner._handleMessageResendRequested,
                  onEditRequested: owner._handleEditMessage,
                  onAddToFolderRequested: owner._handleAddToFolderRequested,
                  onPinToggleRequested: owner._handlePinToggleRequested,
                  onRevokeInviteRequested:
                      owner._handleInviteRevocationRequested,
                  onBubbleTapRequested: owner._handleTimelineBubbleTap,
                  onToggleMultiSelectRequested: owner._toggleMultiSelectMessage,
                  onToggleQuickReactionRequested: owner._toggleQuickReaction,
                  onReactionSelectionRequested: owner._handleReactionSelection,
                  onBubbleSizeChanged: owner._updateMessageBubbleWidth,
                  onBubbleLayoutAnimationEnd:
                      owner._handleBubbleLayoutAnimationEnd,
                  onOpenCalendarTask: owner._openCalendarTaskAttachment,
                  onCopyCriticalPathToPersonalCalendar:
                      personalCalendarAvailable
                      ? owner._copyCriticalPathToPersonalCalendar
                      : null,
                  profileJid: profileJid,
                );
              },
            ),
          ),
        );
        return _ChatRouteOverlayStack(
          chatMainBody: chatMainBody,
          onCloseRoute: owner._returnToMainRoute,
          currentRoute: owner._chatRoute,
          previousRoute: owner._previousChatRoute,
          chatEntity: chatEntity,
          calendarAvailable: chatCalendarAvailable,
          state: state,
          focusedTimelineMessageItem: focusedTimelineMessageItem,
          canRenameContact: canRenameContact,
          isChatBlocked: isChatBlocked,
          chatBlocklistEntry: chatBlocklistEntry,
          blockAddress: blockAddress,
          loadedEmailImageMessageIds: owner._loadedEmailImageMessageIds,
          onEmailImagesApproved: owner._handleEmailImagesApproved,
          originalEmailContentKeys: owner._originalEmailContentKeys,
          onOriginalEmailContentRequested:
              owner._handleOriginalEmailContentRequested,
          onAddRecipientFromChat: chatEntity?.isXmppRoom == true
              ? null
              : owner._handleRecipientAddedFromChat,
          onViewFilterChanged: owner._setViewFilter,
          onNotificationBehaviorChanged: owner._setNotificationBehavior,
          onRenameContact: canRenameContact ? owner._promptContactRename : null,
          onImportantMessageSelected: owner._handleImportantMessageSelected,
          chatCalendarSurfaceActive: calendarSurfaceActive,
          onChatCalendarCanHandleBackChanged:
              owner._handleChatCalendarCanHandleBackChanged,
        );
      },
    );
  }
}
