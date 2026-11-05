// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/profile/bloc/linked_xmpp_accounts_cubit.dart';
import 'package:axichat/src/profile/view/linked_xmpp_accounts.dart';
import 'package:axichat/src/routes.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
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
        popover: (popoverContext) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: widget.locate<ProfileCubit>()),
            BlocProvider.value(value: widget.locate<SettingsCubit>()),
            if (context.designMode.isRefined) ...[
              BlocProvider.value(value: widget.locate<AuthenticationCubit>()),
              BlocProvider.value(value: widget.locate<ConnectivityCubit>()),
            ],
          ],
          child: context.designMode.isRefined
              ? _ChatsAccountFilterMenu(
                  locate: widget.locate,
                  state: state,
                  onSelected: (accountJid) {
                    widget.locate<ChatsCubit>().selectAccount(accountJid);
                    _controller.hide();
                  },
                  onManage: (location) {
                    _controller.hide();
                    context.go(location);
                  },
                )
              : AxiMenu(
                  maxHeight: _chatsFilterMenuMaxHeight(popoverContext),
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
        ),
        child: AxiIconButton.outline(
          iconData: LucideIcons.atSign,
          icon: context.designMode.isRefined && state.accountFilterJid != null
              ? AccountAxiAvatar(
                  accountJid: state.accountFilterJid!,
                  size: context.sizing.menuItemHeight,
                )
              : null,
          semanticLabel: tooltip,
          tooltip: tooltip,
          selected: state.accountFilterJid != null,
          onPressed: _controller.toggle,
        ),
      );
    },
  );
}

class _ChatsAccountFilterMenu extends StatelessWidget {
  const _ChatsAccountFilterMenu({
    required this.locate,
    required this.state,
    required this.onSelected,
    required this.onManage,
  });

  final T Function<T>() locate;
  final ChatsState state;
  final ValueChanged<String?> onSelected;
  final ValueChanged<String> onManage;

  @override
  Widget build(BuildContext context) => BlocBuilder<ProfileCubit, ProfileState>(
    builder: (context, profile) {
      final settings = context.watch<SettingsCubit>().state;
      if (!settings.endpointConfig.xmppEnabled || profile.jid.isEmpty) {
        return _ChatsAccountFilterActions(
          state: state,
          onSelected: onSelected,
          onManage: onManage,
        );
      }
      return BlocProvider(
        key: ValueKey(profile.jid),
        create: (_) => LinkedXmppAccountsCubit(
          service: locate<LinkedXmppAccountService>(),
          principalJid: profile.jid,
        ),
        child: BlocBuilder<LinkedXmppAccountsCubit, LinkedXmppAccountsState>(
          builder: (context, linkedAccounts) => _ChatsAccountFilterActions(
            state: state,
            linkedAccounts: linkedAccounts,
            onSelected: onSelected,
            onManage: onManage,
          ),
        ),
      );
    },
  );
}

class _ChatsAccountFilterActions extends StatelessWidget {
  const _ChatsAccountFilterActions({
    required this.state,
    required this.onSelected,
    required this.onManage,
    this.linkedAccounts,
  });

  final ChatsState state;
  final ValueChanged<String?> onSelected;
  final ValueChanged<String> onManage;
  final LinkedXmppAccountsState? linkedAccounts;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AuthenticationCubit, AuthenticationState>(
        builder: (context, authentication) =>
            BlocBuilder<ConnectivityCubit, ConnectivityState>(
              builder: (context, connectivity) {
                final l10n = context.l10n;
                final settings = context.watch<SettingsCubit>().state;
                final emailAccounts = authentication is AuthenticationComplete
                    ? authentication.externalEmailAccounts.accounts
                    : ExternalEmailAccountsSnapshot.empty;
                return AxiMenu(
                  minWidth:
                      (MediaQuery.sizeOf(context).width - context.spacing.m * 2)
                          .clamp(
                            context.sizing.menuMinWidth,
                            context.sizing.menuMaxWidth,
                          ),
                  maxHeight: _chatsFilterMenuMaxHeight(context),
                  actions: [
                    if (linkedAccounts != null)
                      AxiMenuAction(
                        key: 'manage-xmpp-accounts',
                        sectionLabel: l10n.settingsButtonLabel,
                        label: l10n.linkedXmppAccountsTitle,
                        icon: LucideIcons.messagesSquare,
                        trailing: const Icon(LucideIcons.chevronRight),
                        onPressed: () =>
                            onManage(ProfileRoute.linkedXmppAccountsLocation),
                      ),
                    if (settings.endpointConfig.smtpEnabled)
                      AxiMenuAction(
                        key: 'manage-email-accounts',
                        sectionLabel: linkedAccounts == null
                            ? l10n.settingsButtonLabel
                            : null,
                        label: l10n.profileLinkedEmailAccounts,
                        icon: LucideIcons.mail,
                        trailing: const Icon(LucideIcons.chevronRight),
                        onPressed: () => onManage(
                          ProfileRoute.externalEmailAccountsLocation,
                        ),
                      ),
                    AxiMenuAction(
                      key: 'all-accounts',
                      sectionLabel: l10n.chatsFilterAccounts,
                      label: l10n.chatsAllAccounts,
                      leading: SizedBox.square(
                        dimension: context.sizing.iconButtonSize,
                        child: Icon(
                          LucideIcons.layers,
                          size: context.sizing.iconButtonIconSize,
                        ),
                      ),
                      child: Text(
                        l10n.chatsAllAccounts,
                        style: context.textTheme.accountLabel,
                      ),
                      selected: state.accountFilterJid == null,
                      trailing: state.accountFilterJid == null
                          ? const Icon(LucideIcons.check)
                          : null,
                      onPressed: () => onSelected(null),
                    ),
                    for (final accountJid in state.accountJids)
                      AxiMenuAction(
                        key: accountJid,
                        label: accountJid,
                        description: _connectionDescription(
                          context,
                          accountJid,
                          connectivity,
                          emailAccounts,
                        ),
                        leading: AccountAxiAvatar(
                          accountJid: accountJid,
                          size: context.sizing.iconButtonSize,
                        ),
                        child: Text(
                          accountJid,
                          style: context.textTheme.accountLabel,
                        ),
                        selected: state.accountFilterJid == accountJid,
                        trailing: state.accountFilterJid == accountJid
                            ? const Icon(LucideIcons.check)
                            : null,
                        onPressed: () => onSelected(accountJid),
                      ),
                  ],
                );
              },
            ),
      );

  String? _connectionDescription(
    BuildContext context,
    String accountJid,
    ConnectivityState connectivity,
    ExternalEmailAccountsSnapshot emailAccounts,
  ) {
    final descriptions = <String>[];
    final linkedStatus = linkedAccounts?.statuses[accountJid];
    if (linkedAccounts?.principalJid == accountJid) {
      final status = connectivity.demoOffline
          ? context.l10n.sessionCapabilityStatusConnected
          : switch (connectivity) {
              ConnectivityConnected() =>
                context.l10n.sessionCapabilityStatusConnected,
              ConnectivityConnecting() =>
                context.l10n.sessionCapabilityStatusConnecting,
              ConnectivityNotConnected() =>
                context.l10n.sessionCapabilityStatusOffline,
              ConnectivityError() => context.l10n.sessionCapabilityStatusError,
            };
      descriptions.add('${context.l10n.authEndpointXmppLabel}: $status');
    } else if (linkedStatus != null) {
      descriptions.add(
        '${context.l10n.authEndpointXmppLabel}: ${linkedStatus.label(context.l10n)}',
      );
    }
    final emailAccount = emailAccounts.accountFor(accountJid);
    if (emailAccount != null) {
      descriptions.add(
        '${context.l10n.sessionCapabilityEmail}: ${emailAccount.status.label(context.l10n)}',
      );
    }
    return descriptions.isEmpty ? null : descriptions.join(' · ');
  }
}
