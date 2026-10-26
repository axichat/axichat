// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ChatsFilterButton extends StatefulWidget {
  const ChatsFilterButton({
    super.key,
    required this.locate,
    this.compact = false,
  });

  final T Function<T>() locate;
  final bool compact;

  @override
  State<ChatsFilterButton> createState() => _ChatsFilterButtonState();
}

class _ChatsFilterButtonState extends State<ChatsFilterButton> {
  late final AxiPopoverController popoverController;

  @override
  void initState() {
    super.initState();
    popoverController = AxiPopoverController();
  }

  @override
  void dispose() {
    popoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocSelector<ChatsCubit, ChatsState, bool>(
      bloc: widget.locate<ChatsCubit>(),
      selector: (state) => state.unreadOnly,
      builder: (context, unreadOnly) => BlocBuilder<HomeBloc, HomeState>(
        bloc: widget.locate<HomeBloc>(),
        builder: (context, searchState) {
          final l10n = context.l10n;
          final sizing = context.sizing;
          final filters = chatsSearchFilters(l10n);
          final selectedFilterId =
              searchState.stateFor(HomeTab.chats).filterId ?? filters.first.id;
          final selectedFilter = filters.firstWhere(
            (filter) => filter.id == selectedFilterId,
            orElse: () => filters.first,
          );
          final tooltip = l10n.filterTooltip(selectedFilter.label);
          final iconSize = sizing.menuItemIconSize;
          Widget trigger;
          if (widget.compact) {
            trigger = AxiIconButton.outline(
              iconData: LucideIcons.funnel,
              iconSize: iconSize,
              semanticLabel: tooltip,
              tooltip: tooltip,
              selected: unreadOnly,
              onPressed: popoverController.toggle,
            );
          } else {
            trigger = AxiButton.secondary(
              onPressed: popoverController.toggle,
              tooltip: tooltip,
              selected: unreadOnly,
              leading: Icon(LucideIcons.funnel, size: iconSize),
              child: Text(selectedFilter.label),
            );
          }
          return AxiPopover(
            controller: popoverController,
            closeOnTapOutside: true,
            padding: EdgeInsets.zero,
            decoration: ShadDecoration.none,
            shadows: const <BoxShadow>[],
            popover: (context) {
              final menuMaxHeight = _chatsFilterMenuMaxHeight(context);
              return AxiMenu(
                maxHeight: menuMaxHeight,
                actions: [
                  AxiMenuAction(
                    key: 'chats-unread-filter',
                    label: l10n.chatsUnreadOnly,
                    leading: const Icon(LucideIcons.mail),
                    trailing: unreadOnly ? const Icon(LucideIcons.check) : null,
                    selected: unreadOnly,
                    onPressed: () {
                      widget.locate<ChatsCubit>().setUnreadOnly(!unreadOnly);
                      popoverController.hide();
                    },
                  ),
                  for (final option in filters)
                    AxiMenuAction(
                      key: option.id,
                      leading: Icon(_chatsFilterIconData(option.id)),
                      trailing: option.id == selectedFilter.id
                          ? const Icon(LucideIcons.check)
                          : null,
                      label: option.label,
                      onPressed: () {
                        widget.locate<HomeBloc>().add(
                          HomeSearchFilterChanged(
                            option.id,
                            tab: HomeTab.chats,
                          ),
                        );
                        popoverController.hide();
                      },
                    ),
                ],
              );
            },
            child: trigger,
          );
        },
      ),
    );
  }
}

double _chatsFilterMenuMaxHeight(BuildContext context) {
  final mediaQuery = MediaQuery.of(context);
  final availableHeight =
      mediaQuery.size.height -
      mediaQuery.viewPadding.vertical -
      context.spacing.xl;
  return availableHeight
      .clamp(context.sizing.menuItemHeight, context.sizing.menuMaxHeight)
      .toDouble();
}

IconData _chatsFilterIconData(SearchFilterId id) {
  return switch (id) {
    SearchFilterId.all => LucideIcons.inbox,
    SearchFilterId.contacts => LucideIcons.userRoundCheck,
    SearchFilterId.nonContacts => LucideIcons.userRoundX,
    SearchFilterId.xmpp => LucideIcons.messagesSquare,
    SearchFilterId.email => LucideIcons.mail,
    SearchFilterId.hidden => LucideIcons.eyeOff,
    SearchFilterId.contactFolderImportant => LucideIcons.star,
    SearchFilterId.contactFolderReceipts => LucideIcons.receiptText,
    SearchFilterId.contactFolderMarketing => LucideIcons.megaphone,
    SearchFilterId.contactFolderNewsletters => LucideIcons.newspaper,
    SearchFilterId.attachments => LucideIcons.paperclip,
    SearchFilterId.favorites => LucideIcons.star,
  };
}

class ChatsAccountFilterButton extends StatefulWidget {
  const ChatsAccountFilterButton({super.key, required this.locate});

  final T Function<T>() locate;

  @override
  State<ChatsAccountFilterButton> createState() =>
      _ChatsAccountFilterButtonState();
}

class _ChatsAccountFilterButtonState extends State<ChatsAccountFilterButton> {
  final AxiPopoverController _controller = AxiPopoverController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatsCubit, ChatsState>(
    bloc: widget.locate<ChatsCubit>(),
    builder: (context, state) {
      final l10n = context.l10n;
      final tooltip = state.accountFilterJid == null
          ? l10n.chatsFilterAccounts
          : l10n.chatsAccountLabel(state.accountFilterJid!);
      return AxiPopover(
        controller: _controller,
        closeOnTapOutside: true,
        padding: EdgeInsets.zero,
        decoration: ShadDecoration.none,
        shadows: const <BoxShadow>[],
        popover: (context) => AxiMenu(
          maxHeight: _chatsFilterMenuMaxHeight(context),
          actions: [
            AxiMenuAction(
              key: 'all-accounts',
              label: l10n.chatsAllAccounts,
              trailing: state.accountFilterJid == null
                  ? const Icon(LucideIcons.check)
                  : null,
              onPressed: () {
                widget.locate<ChatsCubit>().selectAccount(null);
                _controller.hide();
              },
            ),
            for (final accountJid in state.accountJids)
              AxiMenuAction(
                key: accountJid,
                label: accountJid,
                trailing: state.accountFilterJid == accountJid
                    ? const Icon(LucideIcons.check)
                    : null,
                onPressed: () {
                  widget.locate<ChatsCubit>().selectAccount(accountJid);
                  _controller.hide();
                },
              ),
          ],
        ),
        child: AxiIconButton.outline(
          iconData: LucideIcons.atSign,
          semanticLabel: tooltip,
          tooltip: tooltip,
          selected: state.accountFilterJid != null,
          onPressed: _controller.toggle,
        ),
      );
    },
  );
}
