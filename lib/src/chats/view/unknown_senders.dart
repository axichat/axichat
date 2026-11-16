// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/chats/view/chats_list.dart';

class _UnknownSendersEntry extends StatelessWidget {
  const _UnknownSendersEntry();

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatsCubit, ChatsState>(
    builder: (context, state) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.xs,
      ),
      child: AxiListButton(
        leading: Icon(LucideIcons.inbox, size: context.sizing.menuItemIconSize),
        trailing: Icon(
          LucideIcons.chevronRight,
          size: context.sizing.menuItemIconSize,
        ),
        onPressed: () async {
          final locate = context.read;
          locate<ChatsCubit>().updateRequestSearchSnapshot(
            query: '',
            sortOrder: SearchSortOrder.newestFirst,
          );
          final chatId = await showAdaptiveBottomSheet<String>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            surfacePadding: EdgeInsets.zero,
            builder: (_) => MultiBlocProvider(
              providers: [
                BlocProvider.value(value: locate<ChatsCubit>()),
                BlocProvider.value(value: locate<BlocklistCubit>()),
                BlocProvider.value(value: locate<SettingsCubit>()),
                BlocProvider.value(value: locate<ProfileCubit>()),
              ],
              child: const _UnknownSendersSheet(),
            ),
          );
          if (chatId != null && context.mounted) {
            await locate<ChatsCubit>().openChat(jid: chatId);
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.messageRequestsTitle,
              style: context.textTheme.small.strong,
            ),
            Text(
              context.l10n.messageRequestsSummary(
                state.scopedRequestCount,
                state.scopedRequestsUnreadCount,
              ),
              style: context.textTheme.muted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _UnknownSendersSheet extends StatefulWidget {
  const _UnknownSendersSheet();

  @override
  State<_UnknownSendersSheet> createState() => _UnknownSendersSheetState();
}

class _UnknownSendersSheetState extends State<_UnknownSendersSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height:
        MediaQuery.sizeOf(context).height *
        context.sizing.dialogMaxHeightFraction,
    width: context.sizing.dialogMaxWidth,
    child: AxiSheetScaffold(
      header: AxiSheetHeader(
        title: Text(context.l10n.messageRequestsTitle),
        onClose: () => Navigator.of(context).pop(),
        subtitle: BlocBuilder<ChatsCubit, ChatsState>(
          builder: (context, state) => Text(
            context.l10n.messageRequestsSummary(
              state.messageRequests.length,
              state.matchingRequestsUnreadCount,
            ),
            style: context.textTheme.muted,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.all(context.spacing.m),
            child: Row(
              children: [
                Expanded(
                  child: AxiInput(
                    controller: _search,
                    placeholder: Text(context.l10n.commonSearch),
                    trailing: BlocSelector<ChatsCubit, ChatsState, bool>(
                      selector: (state) => state.requestSearchQuery.isNotEmpty,
                      builder: (context, searching) => searching
                          ? AxiIconButton.ghost(
                              iconData: LucideIcons.x,
                              semanticLabel: context.l10n.searchClear,
                              tooltip: context.l10n.searchClear,
                              onPressed: () {
                                _search.clear();
                                context
                                    .read<ChatsCubit>()
                                    .updateRequestSearchSnapshot(
                                      query: '',
                                      sortOrder: context
                                          .read<ChatsCubit>()
                                          .state
                                          .requestSearchSortOrder,
                                    );
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                    onChanged: (query) =>
                        context.read<ChatsCubit>().updateRequestSearchSnapshot(
                          query: query,
                          sortOrder: context
                              .read<ChatsCubit>()
                              .state
                              .requestSearchSortOrder,
                        ),
                  ),
                ),
                BlocBuilder<ChatsCubit, ChatsState>(
                  builder: (context, state) => AxiIconButton.ghost(
                    iconData: state.requestSearchSortOrder.isNewestFirst
                        ? LucideIcons.arrowDownWideNarrow
                        : LucideIcons.arrowUpWideNarrow,
                    semanticLabel: context.l10n.commonSort,
                    tooltip: context.l10n.commonSort,
                    onPressed: () =>
                        context.read<ChatsCubit>().updateRequestSearchSnapshot(
                          query: state.requestSearchQuery,
                          sortOrder: state.requestSearchSortOrder.isNewestFirst
                              ? SearchSortOrder.oldestFirst
                              : SearchSortOrder.newestFirst,
                        ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: BlocBuilder<ChatsCubit, ChatsState>(
              builder: (context, state) => AxiCollectionListView(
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
                  onOpen: () async => Navigator.of(
                    context,
                  ).pop(state.messageRequests[index].chatId),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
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
          if (mounted &&
              context.read<BlocklistCubit>().state is BlocklistFailure) {
            ShadToaster.maybeOf(context)?.show(
              FeedbackToast.error(
                message: context.l10n.blocklistBlockFailed(widget.chat.title),
              ),
            );
          }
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
  Widget build(BuildContext context) => BlocBuilder<ChatsCubit, ChatsState>(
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
          titleAlignment: ListTileTitleAlignment.top,
          leading: HydratedAxiAvatar(
            avatar: widget.chat.avatarPresentation(),
            size: context.sizing.iconButtonSize,
          ),
          onTap: _pending == null ? () => _act(_RequestRowAction.open) : null,
          titleWidget: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.chat.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: widget.chat.unreadCount > 0
                          ? context.textTheme.small.strong
                          : context.textTheme.small,
                    ),
                  ),
                  SizedBox(width: context.spacing.s),
                  Text(
                    _chatListTimestampLabel(
                      context,
                      widget.chat.lastChangeTimestamp.toLocal(),
                      DateTime.now(),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.metadata,
                  ),
                  if (widget.chat.unreadCount > 0)
                    Padding(
                      padding: EdgeInsets.only(left: context.spacing.xs),
                      child: AxiCountBadge(count: widget.chat.unreadCount),
                    ),
                ],
              ),
              if (widget.chat.peerJid case final String peer
                  when peer != widget.chat.title)
                Text(
                  peer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.metadata,
                ),
              if (widget.chat.lastMessagePreview case final preview?)
                Text(
                  ChatSubjectCodec.previewEmailText(
                        subject: preview.subject,
                        body: preview.body,
                      ) ??
                      '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.muted,
                )
              else if (widget.chat.lastMessage case final String preview)
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.muted,
                ),
              if (widget.chat.accountJid case final String account)
                AccountAddressLabel(address: account),
              SizedBox(height: context.spacing.xs),
              Row(
                children: [
                  Flexible(
                    child: AxiButton.outline(
                      loading: _pending == _RequestRowAction.accept,
                      onPressed: _pending == null
                          ? () => _act(_RequestRowAction.accept)
                          : null,
                      child: Text(
                        context.l10n.messageRequestMoveToChats,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  SizedBox(width: context.spacing.xs),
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
                              _pending == null &&
                              state.contactActionChatIds.contains(
                                widget.chat.chatId,
                              ),
                          disabledReason:
                              state.contactActionChatIds.contains(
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
                          label: context.l10n.blocklistBlock,
                          icon: LucideIcons.ban,
                          destructive: true,
                          enabled:
                              _pending == null &&
                              state.blockActionChatIds.contains(
                                widget.chat.chatId,
                              ),
                          disabledReason:
                              state.blockActionChatIds.contains(
                                widget.chat.chatId,
                              )
                              ? null
                              : context.l10n.senderActionUnavailable,
                          description:
                              state.blockActionChatIds.contains(
                                widget.chat.chatId,
                              )
                              ? null
                              : context.l10n.senderActionUnavailable,
                          onPressed: () => _act(_RequestRowAction.block),
                        ),
                      ],
                    ),
                    child: AxiIconButton.outline(
                      buttonSize: context.sizing.buttonHeightRegular,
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
