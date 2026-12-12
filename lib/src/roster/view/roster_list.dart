// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/blocklist/view/block_menu_item.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class RosterList extends StatelessWidget {
  const RosterList({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<HomeBloc, HomeState>(
      listener: (context, searchState) {
        final tabState = searchState.stateFor(HomeTab.contacts);
        final query = searchState.active ? tabState.query : '';
        context.read<RosterCubit>().updateContactsCriteria(
          query: query,
          sort: tabState.sort,
        );
      },
      child: BlocBuilder<RosterCubit, RosterState>(
        buildWhen: (previous, current) =>
            previous.visibleItems != current.visibleItems,
        builder: (context, state) {
          final cachedItems =
              context.read<RosterCubit>()[RosterCubit.itemsCacheKey]
                  as List<RosterItem>?;
          final cachedVisibleItems =
              context.read<RosterCubit>()[RosterCubit.visibleItemsCacheKey]
                  as List<RosterItem>?;
          final items =
              state.visibleItems ??
              cachedVisibleItems ??
              state.items ??
              cachedItems;

          if (items == null) {
            return Center(
              child: AxiProgressIndicator(
                color: context.colorScheme.foreground,
              ),
            );
          }

          return BlocBuilder<ChatsCubit, ChatsState>(
            builder: (context, chatsState) =>
                _RosterListBody(items: items, chatsState: chatsState),
          );
        },
      ),
    );
  }
}

class _RosterListBody extends StatelessWidget {
  const _RosterListBody({required this.items, this.chatsState});

  final List<RosterItem> items;
  final ChatsState? chatsState;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (items.isEmpty) {
      return Center(
        child: Text(l10n.rosterEmpty, style: context.textTheme.muted),
      );
    }

    final openJid = chatsState?.openJid;

    return ColoredBox(
      color: context.colorScheme.background,
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return BlocSelector<RosterCubit, RosterState, bool>(
            selector: (state) {
              return state.isRosterActionLoading(
                RosterActionLoading(
                  action: RosterActionType.remove,
                  jid: item.jid,
                ),
              );
            },
            builder: (context, isLoading) {
              final open = openJid == item.jid;
              return ListItemPadding(
                child: AxiListTile(
                  key: Key(item.jid),
                  onTap: () => openContactConversation(
                    context,
                    target: Contact.address(
                      address: item.jid,
                      transport: MessageTransport.xmpp,
                    ),
                  ),
                  menuItems: [
                    AxiMenuItem(
                      action: AxiMenuAction(
                        key: (item.jid, 'compose'),
                        label: l10n.rosterCompose,
                        leading: const Icon(LucideIcons.pencilLine),
                        onPressed: () => openComposeDraftForAddress(
                          context,
                          address: item.jid,
                          transport: MessageTransport.xmpp,
                        ),
                      ),
                    ),
                    BlockMenuItem(
                      jid: item.jid,
                      transport: MessageTransport.xmpp,
                    ),
                    ReportSpamMenuItem(
                      jid: item.jid,
                      transport: MessageTransport.xmpp,
                    ),
                    AxiDeleteMenuItem(
                      onPressed: () async {
                        if (!isLoading &&
                            await confirm(
                                  context,
                                  text: l10n.rosterRemoveConfirm(item.jid),
                                  confirmLabel: l10n.contactsRemoveContactLabel,
                                ) ==
                                true &&
                            context.mounted) {
                          context.read<RosterCubit>().removeContact(
                            jid: item.jid,
                          );
                        }
                      },
                    ),
                  ],
                  selected: open,
                  leading: HydratedAxiAvatar(
                    avatar: AvatarPresentation.avatar(
                      label: item.jid,
                      colorSeed: item.jid,
                      avatar: Avatar.tryParse(
                        path: item.avatarPath,
                        hash: null,
                      ),
                      loading: false,
                    ),
                    subscription: item.subscription,
                    presence: null,
                    status: item.status,
                  ),
                  title: item.displayTitle,
                  subtitle: item.jid,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
