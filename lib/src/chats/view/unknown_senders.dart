// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/chats/view/chats_list.dart';

class UnknownSendersPage extends StatelessWidget {
  const UnknownSendersPage({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<HomeBloc, HomeState>(
    builder: (context, state) => _UnknownSendersSearchSync(
      search: state.stateFor(HomeTab.unknownSenders),
      searching: state.active,
      child: BlocBuilder<ChatsCubit, ChatsState>(
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(context.spacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.messageRequestsTitle,
                    style: context.textTheme.pageTitle,
                  ),
                  SizedBox(height: context.spacing.xs),
                  Text(
                    context.l10n.messageRequestsSummary(
                      state.messageRequests.length,
                      state.matchingRequestsUnreadCount,
                    ),
                    style: context.textTheme.supporting,
                  ),
                ],
              ),
            ),
            const AxiModalEdgeDivider(),
            Expanded(
              child: AxiCollectionListView(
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
                  onOpen: () => context.read<ChatsCubit>().openChat(
                    jid: state.messageRequests[index].chatId,
                  ),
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
    required this.child,
  });
  final TabSearchState search;
  final bool searching;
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
  Widget build(BuildContext context) => widget.child;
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
    final entry = blocking.entryForConversation(widget.chat);
    final restriction = entry != null
        ? entry.chatManagementReason(context.l10n) ??
              context.l10n.blocklistBlockedStatus
        : blocking.canManageBlockForChat(widget.chat.chatId)
        ? null
        : context.l10n.senderActionUnavailable;
    return BlocBuilder<ChatsCubit, ChatsState>(
      builder: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AxiListTile(
            contentPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.xs,
            ),
            focusNode: widget.focusNode,
            paintSurface: false,
            minVerticalPadding: context.spacing.xs,
            titleAlignment: ListTileTitleAlignment.top,
            onTap: _pending == null ? () => _act(_RequestRowAction.open) : null,
            titleWidget: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  overflowAlignment: OverflowBarAlignment.start,
                  spacing: context.spacing.s,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: widget.chat.unreadCount > 0
                          ? context.textTheme.chatTitleUnread
                          : context.textTheme.chatTitle,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.chat.latestMessage?.timestamp
                            case final timestamp?)
                          Flexible(
                            child: Text(
                              _chatListTimestampLabel(
                                context,
                                timestamp.toLocal(),
                                DateTime.now(),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.metadata,
                            ),
                          ),
                        if (widget.chat.unreadCount > 0)
                          Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: context.spacing.xs,
                            ),
                            child: AxiCountBadge(
                              count: widget.chat.unreadCount,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                if (widget.chat.peerJid case final String peer
                    when peer != title)
                  Text(
                    peer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.metadata,
                  ),
                if (widget.chat.subtitlePreview(context.l10n)
                    case final preview?)
                  _ChatSubtitlePreview(preview: preview),
                if (widget.chat.accountJid case final String account)
                  Text(
                    context.l10n.chatReceivedThroughLabel(account),
                    style: context.textTheme.metadata,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                SizedBox(height: context.spacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AxiButton.ghost(
                          size: AxiButtonSize.regular,
                          padding: EdgeInsets.symmetric(
                            vertical: context.spacing.xs,
                          ),
                          leading: Icon(
                            LucideIcons.inbox,
                            size: context.sizing.menuItemIconSize,
                          ),
                          loading: _pending == _RequestRowAction.accept,
                          disabledReason: context.chatSettingOfflineReason(
                            widget.chat,
                          ),
                          onPressed:
                              _pending == null &&
                                  context.chatSettingOfflineReason(
                                        widget.chat,
                                      ) ==
                                      null
                              ? () => _act(_RequestRowAction.accept)
                              : null,
                          child: Text(context.l10n.chatMoveToInbox),
                        ),
                      ),
                    ),
                    SizedBox(width: context.spacing.s),
                    AxiPopover(
                      controller: _menu,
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
                                context.canEditSynced &&
                                _pending == null &&
                                state.contactActionChatIds.contains(
                                  widget.chat.chatId,
                                ),
                            disabledReason: !context.canEditSynced
                                ? context.contactOfflineReason
                                : state.contactActionChatIds.contains(
                                    widget.chat.chatId,
                                  )
                                ? null
                                : context.l10n.senderActionUnavailable,
                            description:
                                state.contactActionChatIds.contains(
                                  widget.chat.chatId,
                                )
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
              ],
            ),
          ),
          const AxiModalEdgeDivider(),
        ],
      ),
    );
  }
}
