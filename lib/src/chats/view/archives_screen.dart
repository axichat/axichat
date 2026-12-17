// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chats/view/chat_selection_bar.dart';
import 'package:axichat/src/chats/view/chats_list.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/routes.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ArchivesScreen extends StatefulWidget {
  const ArchivesScreen({super.key, required this.locate});

  final T Function<T>() locate;

  @override
  State<ArchivesScreen> createState() => _ArchivesScreenState();
}

class _ArchivesScreenState extends State<ArchivesScreen> {
  Future<ChatListRefreshResult>? _refreshTask;

  Future<void> _refresh() async {
    if (_refreshTask != null) return;
    final task = widget.locate<ChatsCubit>().refreshList();
    setState(() {
      _refreshTask = task;
    });
    try {
      if (await task == ChatListRefreshResult.failed && mounted) {
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.error(message: context.l10n.chatsRefreshFailed));
      }
    } finally {
      if (mounted) setState(() => _refreshTask = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locate = widget.locate;
    final desktop = EnvScope.of(context).isDesktopPlatform;
    return BlocBuilder<ChatsCubit, ChatsState>(
      bloc: locate<ChatsCubit>(),
      builder: (context, chatsState) {
        return BlocBuilder<ProfileCubit, ProfileState>(
          bloc: locate<ProfileCubit>(),
          builder: (context, profileState) {
            final l10n = context.l10n;
            final spacing = context.spacing;
            final sizing = context.sizing;
            final profileJid = profileState.jid;
            final resolvedProfileJid = profileJid.trim();
            final String? selfJid = resolvedProfileJid.isNotEmpty
                ? resolvedProfileJid
                : null;
            final selfIdentity = SelfAvatar(
              jid: selfJid,
              avatar: Avatar.tryParse(
                path: profileState.avatarPath,
                hash: null,
              ),
              hydrating: profileState.avatarHydrating,
            );
            final selectedChats = chatsState.selectedChats;
            final selectionActive = selectedChats.isNotEmpty;
            final archivedItems = chatsState.archivedItems;
            return Scaffold(
              appBar: AppBar(
                centerTitle: desktop ? false : null,
                title: AxiSelectionArea(child: Text(l10n.chatsArchiveTitle)),
                leadingWidth: sizing.iconButtonTapTarget + spacing.m,
                leading: Padding(
                  padding: EdgeInsets.only(left: spacing.s),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox.square(
                      dimension: sizing.iconButtonTapTarget,
                      child: AxiIconButton.ghost(
                        iconData: LucideIcons.arrowLeft,
                        semanticLabel: l10n.commonBack,
                        tooltip: l10n.commonBack,
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                ),
                actions: [
                  if (desktop)
                    AxiIconButton.ghost(
                      iconData: LucideIcons.refreshCw,
                      semanticLabel: l10n.commonRefresh,
                      tooltip: l10n.commonRefresh,
                      loading: _refreshTask != null,
                      onPressed: _refreshTask == null ? _refresh : null,
                    ),
                ],
                shape: Border(bottom: context.borderSide),
              ),
              body: chatsState.items == null
                  ? Center(
                      child: AxiProgressIndicator(
                        color: context.colorScheme.foreground,
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => AxiListInset(
                        horizontal: desktop
                            ? ((constraints.maxWidth -
                                          sizing.desktopListMaxWidth) /
                                      2)
                                  .clamp(0.0, double.infinity)
                            : 0,
                        child: AxiPullToRefresh(
                          enabled: !desktop,
                          onRefresh: _refresh,
                          child: AxiCollectionListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            onLoadMore: () => locate<ChatsCubit>()
                                .loadMoreChats(archived: true),
                            emptyLabel: l10n.chatsArchiveEmpty,
                            empty: ExcludeSemantics(
                              child: Center(
                                child: Text(
                                  l10n.chatsArchiveEmpty,
                                  style: context.textTheme.muted,
                                ),
                              ),
                            ),
                            itemKeys: [
                              for (final chat in archivedItems) chat.chatId,
                            ],
                            itemBuilder: (context, index, focusNode) =>
                                ListItemPadding(
                                  padding: desktop
                                      ? EdgeInsets.symmetric(
                                          horizontal: spacing.s,
                                          vertical: MediaQuery.textScalerOf(
                                            context,
                                          ).scale(spacing.s),
                                        )
                                      : null,
                                  child: ChatListTile(
                                    item: archivedItems[index],
                                    focusNode: focusNode,
                                    selectionActive: selectionActive,
                                    isSelected: chatsState.selectedJids
                                        .contains(archivedItems[index].chatId),
                                    isOpen:
                                        chatsState.openJid ==
                                        archivedItems[index].chatId,
                                    selfIdentity: selfIdentity,
                                    archivedContext: true,
                                    onArchivedTap: (chat) => ArchivedChatRoute(
                                      jid: chat.chatId,
                                    ).push(context),
                                  ),
                                ),
                          ),
                        ),
                      ),
                    ),
              bottomNavigationBar: selectionActive
                  ? ChatSelectionActionBar(selectedChats: selectedChats)
                  : null,
            );
          },
        );
      },
    );
  }
}
