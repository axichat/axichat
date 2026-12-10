// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/history_import_sheet.dart';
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
      .clamp(
        context.sizing.popupMenuItemHeight,
        context.sizing.popupMenuMaxHeight,
      )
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
  const ChatsAccountFilterButton({
    super.key,
    required this.locate,
    this.draftAccountJids = const [],
  });

  final T Function<T>() locate;
  final List<String> draftAccountJids;

  @override
  State<ChatsAccountFilterButton> createState() =>
      _ChatsAccountFilterButtonState();
}

class _ChatsAccountFilterButtonState extends State<ChatsAccountFilterButton> {
  final AxiPopoverController _controller = AxiPopoverController();

  void _selectAccount(String? accountJid) {
    unawaited(
      widget.draftAccountJids.isEmpty
          ? widget.locate<ChatsCubit>().selectAccount(accountJid)
          : widget.locate<ChatsCubit>().selectAccount(
              accountJid,
              draftAccountJids: widget.draftAccountJids,
            ),
    );
    _controller.hide();
  }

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
      final accountJids = {...state.accountJids, ...widget.draftAccountJids};
      final tooltip = state.accountFilterJid == null
          ? l10n.chatsFilterAccounts
          : l10n.commonLabeledValue(
              l10n.chatsFilterAccounts,
              state.accountFilterJid!,
            );
      return AxiPopover(
        controller: _controller,
        closeOnTapOutside: true,
        scrollableMenu: true,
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
                  accountJids: accountJids,
                  onSelected: _selectAccount,
                  onHistory: () {
                    _controller.hide();
                    showHistoryImport(context);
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
                      onPressed: () => _selectAccount(null),
                    ),
                    AxiMenuAction(
                      key: "import-history",
                      label: l10n.historyImportTitle,
                      icon: LucideIcons.history,
                      onPressed: () {
                        _controller.hide();
                        showHistoryImport(context);
                      },
                    ),
                    for (final accountJid in accountJids)
                      AxiMenuAction(
                        key: accountJid,
                        label: accountJid,
                        trailing: state.accountFilterJid == accountJid
                            ? const Icon(LucideIcons.check)
                            : null,
                        onPressed: () => _selectAccount(accountJid),
                      ),
                  ],
                ),
        ),
        child: context.designMode.isRefined && state.accountFilterJid != null
            ? AxiButton.outline(
                semanticLabel: tooltip,
                tooltip: tooltip,
                size: AxiButtonSize.toolbar,
                padding: EdgeInsets.symmetric(horizontal: context.spacing.xs),
                onPressed: _controller.toggle,
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: context.spacing.xxs,
                  children: [
                    Icon(
                      LucideIcons.atSign,
                      size: context.sizing.iconButtonIconSize,
                    ),
                    AccountAxiAvatar(
                      accountJid: state.accountFilterJid!,
                      size: context.sizing.recipientSummaryAvatarSize,
                    ),
                  ],
                ),
              )
            : AxiIconButton.outline(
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

class _ChatsAccountFilterMenu extends StatelessWidget {
  const _ChatsAccountFilterMenu({
    required this.locate,
    required this.state,
    required this.accountJids,
    required this.onSelected,
    required this.onManage,
    required this.onHistory,
  });

  final T Function<T>() locate;
  final ChatsState state;
  final Set<String> accountJids;
  final ValueChanged<String?> onSelected;
  final ValueChanged<String> onManage;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) => BlocBuilder<ProfileCubit, ProfileState>(
    builder: (context, profile) {
      final settings = context.watch<SettingsCubit>().state;
      if (!settings.endpointConfig.xmppEnabled || profile.jid.isEmpty) {
        return _ChatsAccountFilterActions(
          state: state,
          accountJids: accountJids,
          onSelected: onSelected,
          onManage: onManage,
          onHistory: onHistory,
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
            accountJids: accountJids,
            linkedAccounts: linkedAccounts,
            onSelected: onSelected,
            onManage: onManage,
            onHistory: onHistory,
          ),
        ),
      );
    },
  );
}

class _ChatsAccountFilterActions extends StatelessWidget {
  const _ChatsAccountFilterActions({
    required this.state,
    required this.accountJids,
    required this.onSelected,
    required this.onManage,
    required this.onHistory,
    this.linkedAccounts,
  });

  final ChatsState state;
  final Set<String> accountJids;
  final ValueChanged<String?> onSelected;
  final ValueChanged<String> onManage;
  final VoidCallback onHistory;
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
                  maxWidth:
                      (MediaQuery.sizeOf(context).width - context.spacing.m * 2)
                          .clamp(
                            context.sizing.menuMinWidth,
                            context.sizing.accountMenuMaxWidth,
                          ),
                  maxHeight: _chatsFilterMenuMaxHeight(context),
                  actions: [
                    AxiMenuAction(
                      key: 'all-accounts',
                      sectionLabel: l10n.chatsFilterAccounts,
                      label: l10n.chatsAllAccounts,
                      leading: const _AccountFilterLeadingIcon(
                        icon: LucideIcons.layers,
                      ),
                      selected: state.accountFilterJid == null,
                      trailing: _AccountFilterSelectionMark(
                        selected: state.accountFilterJid == null,
                      ),
                      onPressed: () => onSelected(null),
                    ),
                    for (final accountJid in accountJids)
                      AxiMenuAction(
                        key: accountJid,
                        label: accountJid,
                        descriptionChild: _AccountConnectionStatus(
                          accountJid: accountJid,
                          connectivity: connectivity,
                          linkedAccounts: linkedAccounts,
                          emailAccount: emailAccounts.accountFor(accountJid),
                        ),
                        leading: AccountAxiAvatar(
                          accountJid: accountJid,
                          size: context.sizing.compactControlSize,
                        ),
                        child: _AccountMenuAddress(address: accountJid),
                        selected: state.accountFilterJid == accountJid,
                        trailing: _AccountFilterSelectionMark(
                          selected: state.accountFilterJid == accountJid,
                        ),
                        onPressed: () => onSelected(accountJid),
                      ),
                    AxiMenuAction(
                      key: "import-history",
                      sectionLabel: l10n.commonActions,
                      label: l10n.historyImportTitle,
                      leading: const _AccountFilterLeadingIcon(
                        icon: LucideIcons.history,
                      ),
                      onPressed: onHistory,
                    ),
                    if (linkedAccounts != null)
                      AxiMenuAction(
                        key: 'manage-xmpp-accounts',
                        label: l10n.linkedXmppAccountsTitle,
                        leading: const _AccountFilterLeadingIcon(
                          icon: LucideIcons.messagesSquare,
                        ),
                        trailing: const Icon(LucideIcons.chevronRight),
                        onPressed: () =>
                            onManage(ProfileRoute.linkedXmppAccountsLocation),
                      ),
                    if (settings.endpointConfig.smtpEnabled)
                      AxiMenuAction(
                        key: 'manage-email-accounts',
                        label: l10n.profileLinkedEmailAccounts,
                        leading: const _AccountFilterLeadingIcon(
                          icon: LucideIcons.mail,
                        ),
                        trailing: const Icon(LucideIcons.chevronRight),
                        onPressed: () => onManage(
                          ProfileRoute.externalEmailAccountsLocation,
                        ),
                      ),
                  ],
                );
              },
            ),
      );
}

class _AccountFilterLeadingIcon extends StatelessWidget {
  const _AccountFilterLeadingIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: context.sizing.compactControlSize,
    child: Center(child: Icon(icon)),
  );
}

class _AccountFilterSelectionMark extends StatelessWidget {
  const _AccountFilterSelectionMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: context.sizing.popupMenuItemIconSize,
    child: selected ? const Icon(LucideIcons.check) : null,
  );
}

class _AccountMenuAddress extends StatelessWidget {
  const _AccountMenuAddress({required this.address});

  final String address;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: address,
      excludeSemantics: true,
      child: Text(
        address,
        textDirection: TextDirection.ltr,
        style: context.textTheme.menuLabel,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _AccountConnectionStatus extends StatelessWidget {
  const _AccountConnectionStatus({
    required this.accountJid,
    required this.connectivity,
    required this.linkedAccounts,
    required this.emailAccount,
  });

  final String accountJid;
  final ConnectivityState connectivity;
  final LinkedXmppAccountsState? linkedAccounts;
  final ExternalEmailAccountSummary? emailAccount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final linkedStatus = linkedAccounts?.statuses[accountJid];
    final principalStatus = connectivity.demoOffline
        ? l10n.sessionCapabilityStatusConnected
        : switch (connectivity) {
            ConnectivityConnected() => l10n.sessionCapabilityStatusConnected,
            ConnectivityConnecting() => l10n.sessionCapabilityStatusConnecting,
            ConnectivityNotConnected() => l10n.sessionCapabilityStatusOffline,
            ConnectivityError() => l10n.sessionCapabilityStatusError,
          };
    return Wrap(
      spacing: context.spacing.s,
      runSpacing: context.spacing.xxs,
      children: [
        if (linkedAccounts?.principalJid == accountJid)
          AxiStatusChip(
            label: principalStatus,
            prefix: l10n.sessionCapabilityChat,
            style: context.textTheme.metadata,
            tone: connectivity is ConnectivityError && !connectivity.demoOffline
                ? AxiStatusChipTone.error
                : AxiStatusChipTone.neutral,
            maxLines: null,
          )
        else if (linkedStatus != null)
          AxiStatusChip(
            label: linkedStatus.label(l10n),
            prefix: l10n.sessionCapabilityChat,
            style: context.textTheme.metadata,
            tone: switch (linkedStatus.tone) {
              AxiStatusChipTone.warning => AxiStatusChipTone.warning,
              AxiStatusChipTone.error => AxiStatusChipTone.error,
              _ => AxiStatusChipTone.neutral,
            },
            maxLines: null,
          ),
        if (emailAccount case final account?)
          AxiStatusChip(
            label: account.status.label(l10n),
            prefix: l10n.sessionCapabilityEmail,
            style: context.textTheme.metadata,
            tone: switch (account.status) {
              ExternalEmailAccountStatus.authenticationRequired =>
                AxiStatusChipTone.warning,
              ExternalEmailAccountStatus.error => AxiStatusChipTone.error,
              _ => AxiStatusChipTone.neutral,
            },
            maxLines: null,
          ),
      ],
    );
  }
}
