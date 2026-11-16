// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/email/view/email_message_reader.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef _SpamSearchInputs = ({bool active, TabSearchState tabState});

class SpamList extends StatelessWidget {
  const SpamList({super.key, required this.searchSlot});

  final HomeSearchSlot searchSlot;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<HomeBloc, HomeState, _SpamSearchInputs>(
      selector: (state) =>
          (active: state.active, tabState: state.stateForSlot(searchSlot)),
      builder: (context, searchInputs) => _SpamSearchSync(
        searchInputs: searchInputs,
        child: BlocBuilder<ChatsCubit, ChatsState>(
          buildWhen: (previous, current) =>
              previous.items != current.items ||
              previous.spamEntries != current.spamEntries ||
              previous.manageableSpamChatIds != current.manageableSpamChatIds ||
              previous.spamUpdatingJids != current.spamUpdatingJids,
          builder: (context, state) {
            if (state.items == null) {
              return Center(
                child: AxiProgressIndicator(
                  color: context.colorScheme.foreground,
                ),
              );
            }
            return _SpamListBody(
              items: state.spamEntries,
              manageableChatIds: state.manageableSpamChatIds,
              updatingJids: state.spamUpdatingJids,
            );
          },
        ),
      ),
    );
  }
}

class _SpamSearchSync extends StatefulWidget {
  const _SpamSearchSync({required this.searchInputs, required this.child});

  final _SpamSearchInputs searchInputs;
  final Widget child;

  @override
  State<_SpamSearchSync> createState() => _SpamSearchSyncState();
}

class _SpamSearchSyncState extends State<_SpamSearchSync> {
  _SpamSearchInputs? _lastInputs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncIfNeeded(widget.searchInputs);
  }

  @override
  void didUpdateWidget(covariant _SpamSearchSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchInputs != widget.searchInputs) {
      _syncIfNeeded(widget.searchInputs);
    }
  }

  void _syncIfNeeded(_SpamSearchInputs inputs) {
    if (_lastInputs == inputs) {
      return;
    }
    _lastInputs = inputs;
    context.read<ChatsCubit>().updateSpamSearchSnapshot(
      active: inputs.active,
      query: inputs.tabState.query,
      filterId: inputs.tabState.filterId,
      sortOrder: inputs.tabState.sort,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SpamListBody extends StatelessWidget {
  const _SpamListBody({
    required this.items,
    required this.manageableChatIds,
    required this.updatingJids,
  });
  final List<SpamListEntry> items;
  final Set<String> manageableChatIds;
  final Set<String> updatingJids;

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatsCubit, ChatsState>(
    builder: (context, state) {
      return AxiCollectionListView(
        itemKeys: [
          for (final entry in items)
            entry.isProviderEntry
                ? ('email', entry.chat.chatId, entry.message!.stanzaID)
                : ('chat', entry.chat.chatId),
        ],
        emptyLabel: state.isSpamFiltered
            ? context.l10n.searchNoMatches
            : context.l10n.spamEmpty,
        empty: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                state.isSpamFiltered
                    ? context.l10n.searchNoMatches
                    : context.l10n.spamEmpty,
                style: context.textTheme.muted,
              ),
              if (state.isSpamFiltered)
                AxiButton.ghost(
                  onPressed: () {
                    context.read<HomeBloc>().add(
                      const HomeSearchQueryChanged('', tab: HomeTab.spam),
                    );
                    context.read<HomeBloc>().add(
                      const HomeSearchFilterChanged(null, tab: HomeTab.spam),
                    );
                  },
                  child: Text(context.l10n.searchClear),
                ),
            ],
          ),
        ),
        padding: EdgeInsets.symmetric(vertical: context.spacing.s),
        itemBuilder: (_, index, focusNode) => _SpamEntryRow(
          entry: items[index],
          focusNode: focusNode,
          canRestore: manageableChatIds.contains(items[index].chat.chatId),
          restoring: updatingJids.contains(items[index].chat.chatId),
          onOpen: () async {
            final entry = items[index];
            if (entry.isProviderEntry) {
              final message = entry.message;
              if (message == null) {
                throw StateError('Provider spam has no exact email identity.');
              }
              await showEmailMessageReader(
                context,
                chatId: message.chatId,
                stanzaId: message.stanzaID,
              );
            } else {
              await context.read<ChatsCubit>().openChat(jid: entry.chat.chatId);
            }
          },
        ),
      );
    },
  );
}

class _SpamEntryRow extends StatefulWidget {
  const _SpamEntryRow({
    required this.entry,
    required this.focusNode,
    required this.canRestore,
    required this.restoring,
    required this.onOpen,
  });
  final SpamListEntry entry;
  final FocusNode focusNode;
  final bool canRestore;
  final bool restoring;
  final Future<void> Function() onOpen;

  @override
  State<_SpamEntryRow> createState() => _SpamEntryRowState();
}

class _SpamEntryRowState extends State<_SpamEntryRow> {
  final AxiPopoverController _menu = AxiPopoverController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    _menu.hide();
    final result = await context.read<ChatsCubit>().moveSpamToInbox(
      chatId: widget.entry.chat.chatId,
    );
    if (mounted && result == false) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.chatSpamUpdateFailed));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final chat = entry.chat;
    final message = entry.message;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.xxs,
      ),
      child: AxiListTile(
        focusNode: widget.focusNode,
        paintSurface: false,
        titleAlignment: ListTileTitleAlignment.top,
        leading: AxiTooltip(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chat.accountJid case final String account)
                AccountAddressLabel(address: account),
              Text(
                entry.isProviderEntry
                    ? context.l10n.spamSourceProvider
                    : context.l10n.spamSourceAxichat,
              ),
            ],
          ),
          child: HydratedAxiAvatar(
            avatar: chat.avatarPresentation(),
            size: context.sizing.iconButtonSize,
          ),
        ),
        onTap: widget.onOpen,
        titleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.isProviderEntry ? message!.senderJid : chat.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: entry.unreadCount > 0
                        ? context.textTheme.small.strong
                        : context.textTheme.small,
                  ),
                ),
                SizedBox(width: context.spacing.s),
                Text(
                  entry.timestamp.toLocal().year == DateTime.now().year
                      ? MaterialLocalizations.of(
                          context,
                        ).formatShortMonthDay(entry.timestamp.toLocal())
                      : MaterialLocalizations.of(
                          context,
                        ).formatShortDate(entry.timestamp.toLocal()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.metadata,
                ),
                if (entry.unreadCount > 0)
                  Padding(
                    padding: EdgeInsets.only(left: context.spacing.xs),
                    child: AxiCountBadge(count: entry.unreadCount),
                  ),
              ],
            ),
            if (entry.isProviderEntry)
              Text(
                message!.subject?.isNotEmpty == true
                    ? message.subject!
                    : context.l10n.draftNoSubject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.small,
              ),
            Text(
              entry.isProviderEntry
                  ? entry.previewText
                  : chat.lastMessage ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.muted,
            ),
            if (chat.accountJid case final String account)
              AccountAddressLabel(address: account),
            Wrap(
              spacing: context.spacing.s,
              children: [
                if (entry.isProviderSpam)
                  AxiStatusChip(
                    label: context.l10n.spamSourceProvider,
                    tone: AxiStatusChipTone.warning,
                    style: context.textTheme.metadata,
                  ),
                if (chat.spam)
                  AxiStatusChip(
                    label: context.l10n.spamSourceAxichat,
                    tone: AxiStatusChipTone.warning,
                    style: context.textTheme.metadata,
                  ),
              ],
            ),
          ],
        ),
        actions: entry.isProviderEntry
            ? null
            : [
                AxiPopover(
                  controller: _menu,
                  padding: EdgeInsets.zero,
                  decoration: ShadDecoration.none,
                  shadows: const [],
                  popover: (_) => AxiMenu(
                    actions: [
                      AxiMenuAction(
                        key: (chat.chatId, 'restore'),
                        label: context.l10n.spamNotSpamAxichat,
                        icon: LucideIcons.inbox,
                        description: context.l10n.spamRestoreAxichatDescription,
                        enabled: widget.canRestore && !widget.restoring,
                        loading: widget.restoring,
                        disabledReason: widget.canRestore
                            ? null
                            : context.l10n.senderActionUnavailable,
                        onPressed: _restore,
                      ),
                      for (final parts in entry.providerSpamGroups)
                        AxiMenuAction(
                          key: (chat.chatId, parts.first.stanzaID),
                          label: context.l10n.providerSpamNotSpam,
                          description:
                              parts.first.displaySubject ??
                              context.l10n.draftNoSubject,
                          icon: LucideIcons.mail,
                          onPressed: () {
                            _menu.hide();
                            showEmailMessageReader(
                              context,
                              chatId: chat.chatId,
                              stanzaId: parts.first.stanzaID,
                            );
                          },
                        ),
                    ],
                  ),
                  child: AxiIconButton.ghost(
                    iconData: LucideIcons.ellipsisVertical,
                    semanticLabel: context.l10n.commonMoreOptions,
                    tooltip: context.l10n.commonMoreOptions,
                    onPressed: _menu.toggle,
                  ),
                ),
              ],
      ),
    );
  }
}
