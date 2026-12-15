// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/view/chats_list.dart' show ChatReviewTile;
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/email/view/email_message_reader.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/home/view/home_screen.dart' show HomeDetailScope;
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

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
              previous.spamEntries != current.spamEntries,
          builder: (context, state) {
            if (state.items == null) {
              return Center(
                child: AxiProgressIndicator(
                  color: context.colorScheme.foreground,
                ),
              );
            }
            return _SpamListBody(items: state.spamEntries);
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
      sortOrder: inputs.tabState.sort,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SpamListBody extends StatelessWidget {
  const _SpamListBody({required this.items});
  final List<SpamListEntry> items;

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatsCubit, ChatsState>(
    builder: (context, state) {
      return AxiCollectionListView(
        physics: const AlwaysScrollableScrollPhysics(),
        onLoadMore: () => context.read<ChatsCubit>().loadMoreSpam(),
        scrollStorageKey: const PageStorageKey('spam-scroll'),
        itemKeys: [
          for (final entry in items)
            (entry.chat.chatId, entry.providerSpamMessage.stanzaID),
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
        padding: EnvScope.maybeOf(context)?.isDesktopPlatform == true
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(vertical: context.spacing.s),
        itemBuilder: (_, index, focusNode) => _SpamEntryRow(
          entry: items[index],
          focusNode: focusNode,
          onOpen: () async {
            final entry = items[index];

            final message = entry.providerSpamMessage;
            await showEmailMessageReader(
              context,
              pane: HomeDetailScope.forTab(context, HomeTab.spam),
              chatId: message.chatId,
              stanzaId: message.stanzaID,
            );
          },
        ),
      );
    },
  );
}

class _SpamEntryRow extends StatelessWidget {
  const _SpamEntryRow({
    required this.entry,
    required this.focusNode,
    required this.onOpen,
  });
  final SpamListEntry entry;
  final FocusNode focusNode;
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    final chat = entry.chat;
    final message = entry.providerSpamMessage;
    final subject = message.displaySubject?.trim();
    final preview = entry.previewText.trim();
    return ChatReviewTile(
      selected: HomeDetailScope.isSelected(context, HomeTab.spam, (
        chat.chatId,
        message.stanzaID,
      )),
      focusNode: focusNode,
      onOpen: onOpen,
      title: message.senderJid,
      icon: LucideIcons.mailWarning,
      sourceLabel: context.l10n.spamSourceProviderShort,
      account: chat.accountJid,
      unreadCount: entry.unreadCount,
      timestamp:
          context.displayTimeZone.display(entry.timestamp).year ==
              context.displayTimeZone.display(DateTime.now()).year
          ? MaterialLocalizations.of(context).formatShortMonthDay(
              context.displayTimeZone.display(entry.timestamp),
            )
          : MaterialLocalizations.of(
              context,
            ).formatShortDate(context.displayTimeZone.display(entry.timestamp)),
      preview: (
        subject: subject != null && subject.isNotEmpty
            ? subject
            : context.l10n.draftNoSubject,
        body: preview == subject ? '' : preview,
      ),
    );
  }
}
