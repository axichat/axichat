// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/chats/view/chats_list.dart';

class _MessageRequestsHeader extends StatelessWidget {
  const _MessageRequestsHeader({required this.state});

  final ChatsState state;

  @override
  Widget build(BuildContext context) {
    final env = EnvScope.maybeOf(context);
    final spacing = context.spacing;
    final summary = Text(
      context.l10n.messageRequestsSummary(
        state.requestSearchQuery.isEmpty &&
                state.accountFilterJid == null &&
                state.requestSearchFilter != SearchFilterId.email &&
                state.requestSearchFilter != SearchFilterId.xmpp
            ? state.messageRequestCount
            : state.messageRequests.length,
        state.requestSearchQuery.isEmpty
            ? state.scopedNewUnreadCount
            : state.matchingRequestsUnreadCount,
      ),
      style: env?.usesMobileControls == true
          ? context.textTheme.supporting
          : context.textTheme.metadata,
    );
    if (env?.navPlacement == NavPlacement.rail) {
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AxiListInset.of(context) + spacing.m,
          vertical: spacing.s,
        ),
        child: summary,
      );
    }
    final title = Text(
      context.l10n.messageRequestsTitle,
      style: context.textTheme.pageTitle,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.all(spacing.m),
          child: env?.isDesktopPlatform == true
              ? AxiAdaptiveRow(leading: title, trailing: summary)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.xs,
                  children: [title, summary],
                ),
        ),
        const AxiModalEdgeDivider(),
      ],
    );
  }
}

class UnknownSendersPage extends StatelessWidget {
  const UnknownSendersPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<HomeBloc, HomeState>(
    builder: (context, state) => _UnknownSendersSearchSync(
      search: state.stateFor(HomeTab.unknownSenders),
      searching: state.active,
      selected: state.activeTab == HomeTab.unknownSenders,
      child: BlocBuilder<ChatsCubit, ChatsState>(
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MessageRequestsHeader(state: state),
            Expanded(
              child: AxiCollectionListView(
                physics: const AlwaysScrollableScrollPhysics(),
                onLoadMore: () => context.read<ChatsCubit>().loadMoreRequests(),
                scrollStorageKey: const PageStorageKey('new-chats-scroll'),
                itemKeys: [
                  for (final chat in state.messageRequests) chat.chatId,
                ],
                emptyLabel: state.requestSearchQuery.isEmpty
                    ? context.l10n.messageRequestsEmpty
                    : context.l10n.searchNoMatches,
                empty: Center(
                  child: Text(
                    state.requestSearchQuery.isEmpty
                        ? context.l10n.messageRequestsEmpty
                        : context.l10n.searchNoMatches,
                    style: context.textTheme.muted,
                  ),
                ),
                itemBuilder: (context, index, focusNode) => _MessageRequestRow(
                  chat: state.messageRequests[index],
                  focusNode: focusNode,
                  onOpen: () async {
                    final chatId = state.messageRequests[index].chatId;
                    await context.read<ChatsCubit>().openChat(jid: chatId);
                    if (!context.mounted ||
                        context.read<ChatsCubit>().state.openJid != chatId) {
                      return;
                    }
                    HomeDetailScope.forTab(
                      context,
                      HomeTab.unknownSenders,
                    )?.selectChat(chatId);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _UnknownSendersSearchSync extends StatefulWidget {
  const _UnknownSendersSearchSync({
    required this.search,
    required this.searching,
    required this.selected,
    required this.child,
  });
  final TabSearchState search;
  final bool searching;
  final bool selected;
  final Widget child;

  @override
  State<_UnknownSendersSearchSync> createState() =>
      _UnknownSendersSearchSyncState();
}

class _UnknownSendersSearchSyncState extends State<_UnknownSendersSearchSync> {
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _UnknownSendersSearchSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.search != widget.search ||
        oldWidget.searching != widget.searching) {
      _sync();
    }
  }

  void _sync() => context.read<ChatsCubit>().updateRequestSearchSnapshot(
    query: widget.searching ? widget.search.query : '',
    filterId: widget.search.filterId,
    sortOrder: widget.search.sort,
  );

  @override
  Widget build(BuildContext context) => AxiRouteVisibility(
    current: widget.selected && AxiRouteVisibility.isCurrentOf(context),
    child: widget.child,
  );
}

enum _RequestRowAction { open, accept, contact, block }

class _MessageRequestRow extends StatefulWidget {
  const _MessageRequestRow({
    required this.chat,
    required this.focusNode,
    required this.onOpen,
  });
  final Chat chat;
  final FocusNode focusNode;
  final Future<void> Function() onOpen;

  @override
  State<_MessageRequestRow> createState() => _MessageRequestRowState();
}

class _MessageRequestRowState extends State<_MessageRequestRow> {
  final AxiPopoverController _menu = AxiPopoverController();
  _RequestRowAction? _pending;
  VoidCallback? _releasePreview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled &&
        AxiRouteVisibility.isCurrentOf(context)) {
      _releasePreview ??= context.read<RequestPreviewsCubit>().watchPreview(
        widget.chat.chatId,
      );
    } else {
      _releasePreview?.call();
      _releasePreview = null;
    }
  }

  @override
  void deactivate() {
    _releasePreview?.call();
    _releasePreview = null;
    super.deactivate();
  }

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  Future<void> _act(_RequestRowAction action) async {
    if (_pending != null) return;
    _menu.hide();
    setState(() => _pending = action);
    try {
      switch (action) {
        case _RequestRowAction.open:
          await widget.onOpen();
        case _RequestRowAction.accept:
          await context.read<ChatsCubit>().setRequestPlacement(
            chatId: widget.chat.chatId,
            placement: ChatRequestPlacement.chats,
          );
        case _RequestRowAction.contact:
          await context.read<ChatsCubit>().addChatContact(
            chatId: widget.chat.chatId,
          );
        case _RequestRowAction.block:
          await context.read<BlocklistCubit>().setConversationBlocked(
            chatId: widget.chat.chatId,
            blocked: true,
          );
      }
    } on XmppException {
      if (mounted) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.error(message: context.l10n.messageRequestUpdateFailed),
        );
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocking = context.watch<BlocklistCubit>().state;
    final title = widget.chat.localizedDisplayName(context.l10n);
    final desktop = EnvScope.of(context).isDesktopPlatform;
    final contactOfflineReason = context.chatContactOfflineReason(widget.chat);
    final preview = context.select<RequestPreviewsCubit, ChatMessagePreview?>(
      (cubit) => cubit.state[widget.chat.chatId],
    );
    final entry = blocking.entryForConversation(widget.chat);
    final restriction = entry != null
        ? entry.chatManagementReason(context.l10n) ??
              context.l10n.blocklistBlockedStatus
        : blocking.canManageBlockForChat(widget.chat.chatId)
        ? null
        : context.l10n.senderActionUnavailable;
    return BlocBuilder<ChatsCubit, ChatsState>(
      builder: (context, state) => ChatReviewTile(
        selected: HomeDetailScope.isSelected(
          context,
          HomeTab.unknownSenders,
          widget.chat.chatId,
        ),
        focusNode: widget.focusNode,
        onOpen: _pending == null ? () => _act(_RequestRowAction.open) : null,
        title: title,
        icon: widget.chat.defaultTransport.isEmail
            ? LucideIcons.mail
            : LucideIcons.messageCircle,
        address: widget.chat.peerJid,
        unreadCount: widget.chat.unreadCount,
        account: widget.chat.accountJid,
        timestamp: widget.chat.latestMessage == null
            ? null
            : context.compactTimestamp(widget.chat.latestMessage!.timestamp),
        preview: preview?.subtitle(context.l10n),
        previewPending:
            widget.chat.latestMessage != null &&
            (preview == null || preview.needsTemporaryPreview),
        actions: Row(
          mainAxisSize: desktop ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Flexible(
              fit: desktop ? FlexFit.loose : FlexFit.tight,
              child: Align(
                widthFactor: desktop ? 1 : null,
                alignment: desktop
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: AxiButton.ghost(
                  size: AxiButtonSize.regular,
                  padding: EdgeInsets.symmetric(vertical: context.spacing.xs),
                  leading: Icon(
                    LucideIcons.inbox,
                    size: context.sizing.menuItemIconSize,
                  ),
                  loading: _pending == _RequestRowAction.accept,
                  disabledReason: context.chatSettingOfflineReason(widget.chat),
                  onPressed:
                      _pending == null &&
                          context.chatSettingOfflineReason(widget.chat) == null
                      ? () => _act(_RequestRowAction.accept)
                      : null,
                  child: Text(context.l10n.chatMoveToInbox),
                ),
              ),
            ),
            SizedBox(width: context.spacing.s),
            AxiPopover(
              controller: _menu,
              scrollableMenu: true,
              padding: EdgeInsets.zero,
              decoration: ShadDecoration.none,
              shadows: const [],
              popover: (_) => AxiMenu(
                actions: [
                  AxiMenuAction(
                    key: (widget.chat.chatId, 'add-contact'),
                    label: context.l10n.rosterAddTitle,
                    icon: LucideIcons.userPlus,
                    enabled:
                        contactOfflineReason == null &&
                        _pending == null &&
                        state.contactActionChatIds.contains(widget.chat.chatId),
                    disabledReason:
                        contactOfflineReason ??
                        (state.contactActionChatIds.contains(widget.chat.chatId)
                            ? null
                            : context.l10n.senderActionUnavailable),
                    description:
                        state.contactActionChatIds.contains(widget.chat.chatId)
                        ? null
                        : context.l10n.senderActionUnavailable,
                    onPressed: () => _act(_RequestRowAction.contact),
                  ),
                  AxiMenuAction(
                    key: (widget.chat.chatId, 'block'),
                    label: entry == null
                        ? context.l10n.blocklistBlock
                        : context.l10n.blocklistBlockedStatus,
                    icon: LucideIcons.ban,
                    destructive: true,
                    enabled:
                        _pending == null &&
                        blocking is! BlocklistLoading &&
                        restriction == null,
                    disabledReason: restriction,
                    description:
                        restriction ??
                        (widget.chat.defaultTransport.isEmail &&
                                widget.chat.accountJid != null
                            ? context.l10n.emailBlockMailboxDescription(
                                widget.chat.accountJid!,
                              )
                            : null),
                    onPressed: () => _act(_RequestRowAction.block),
                  ),
                ],
              ),
              child: AxiIconButton.ghost(
                iconData: LucideIcons.ellipsisVertical,
                loading:
                    _pending == _RequestRowAction.contact ||
                    _pending == _RequestRowAction.block,
                tooltip: context.l10n.commonMoreOptions,
                semanticLabel: context.l10n.commonMoreOptions,
                onPressed: _pending == null ? _menu.toggle : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
