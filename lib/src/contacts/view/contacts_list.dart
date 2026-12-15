// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/blocklist/view/blocklist_button.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chats/view/contact_rename_dialog.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/contacts/bloc/contacts_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/email/bloc/email_contact_key_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/view/email_contact_import_dialog.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/home/view/home_screen.dart'
    show HomeScreen, HomeDetailScope;
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/roster/view/roster_invites_list.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

class ContactsList extends StatefulWidget {
  const ContactsList({super.key});

  @override
  State<ContactsList> createState() => _ContactsListState();
}

Future<void> showContactDetailsSheet({
  required BuildContext context,
  required ContactDirectoryEntry contact,
}) async {
  final locate = context.read;
  final emailEnabled = locate<SettingsCubit>().state.endpointConfig.smtpEnabled;
  final emailService = !contact.isXmppOnly && emailEnabled
      ? _maybeLocateEmailService(locate)
      : null;
  final pane = HomeDetailScope.forTab(context, HomeTab.contacts);
  final inPane = pane != null && EnvScope.of(context).isDesktopPlatform;
  final details = MultiBlocProvider(
    providers: [
      BlocProvider.value(value: locate<SettingsCubit>()),
      BlocProvider.value(value: locate<ContactsCubit>()),
      BlocProvider.value(value: locate<ProfileCubit>()),
      BlocProvider.value(value: locate<BlocklistCubit>()),
      if (contact.hasEmailContact && emailEnabled)
        BlocProvider.value(value: locate<ChatsCubit>()),
      BlocProvider.value(value: locate<FoldersCubit>()),
      if (emailService != null)
        BlocProvider(
          create: (_) => EmailContactKeyCubit(emailService: emailService)
            ..load(address: contact.address, displayName: contact.displayName),
        ),
    ],
    child: contact.linkedAccountJid != null
        ? _LinkedRosterContactDetails(contact: contact, inPane: inPane)
        : _ContactDetailsSheet(
            inPane: inPane,
            contact: contact,
            emailContactKeysAvailable: emailService != null,
          ),
  );
  final release = contact.linkedAccountJid == null
      ? locate<ContactsCubit>().includeContactDetails(contact)
      : null;
  final _ContactDetailsSheetAction? action;
  try {
    action = pane != null
        ? await pane.show<_ContactDetailsSheetAction>(
            details,
            itemKey: (contact.linkedAccountJid, contact.address),
          )
        : await showAdaptiveBottomSheet<_ContactDetailsSheetAction>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            surfacePadding: EdgeInsets.zero,
            showDragHandle: true,
            builder: (_) => details,
          );
  } finally {
    release?.call();
  }
  if (!context.mounted) {
    return;
  }
  await action?.run(context, contact);
}

enum _ContactDetailsSheetAction {
  openChat,
  compose;

  Future<void> activate(
    BuildContext context,
    ContactDirectoryEntry contact,
  ) async {
    if (HomeDetailScope.forTab(context, HomeTab.contacts) == null) {
      await Navigator.of(context).maybePop(this);
      return;
    }
    await run(context, contact);
  }

  Future<void> run(BuildContext context, ContactDirectoryEntry contact) =>
      switch (this) {
        openChat => _openDirectoryContact(context, contact),
        compose => _composeForContact(context, contact),
      };
}

Future<void> _openDirectoryContact(
  BuildContext context,
  ContactDirectoryEntry contact,
) async {
  void revealChat() {
    if (HomeDetailScope.forTab(context, HomeTab.contacts) != null) {
      HomeScreen.revealChatsForIntent(context);
    }
  }

  if (contact.linkedAccountJid == null) {
    await openContactConversation(
      context,
      target: contact.conversationTarget,
      onChatSelected: revealChat,
    );
    return;
  }
  try {
    final chatId = await context
        .read<ContactsCubit>()
        .openLinkedRosterConversation(contact);
    if (!context.mounted) return;
    await context.read<ChatsCubit>().openChat(jid: chatId);
    if (context.mounted && context.read<ChatsCubit>().state.openJid == chatId) {
      revealChat();
    }
  } on XmppException {
    if (context.mounted) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: context.l10n.conversationAccountUnavailable,
        ),
      );
    }
  }
}

class _LinkedRosterContactDetails extends StatelessWidget {
  const _LinkedRosterContactDetails({
    required this.contact,
    required this.inPane,
  });

  final bool inPane;

  final ContactDirectoryEntry contact;

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ContactsCubit, ContactsState>(
    builder: (context, state) {
      final accountJid = contact.linkedAccountJid;
      final entry = state.items
          ?.where(
            (item) =>
                item.linkedAccountJid == accountJid &&
                item.address == contact.address,
          )
          .firstOrNull;
      if (entry == null || accountJid == null) return const SizedBox.shrink();
      final l10n = context.l10n;
      final offlineReason = context.rosterContactOfflineReason(accountJid);
      final busy = state.isContactAddressLoading(
        entry.address,
        accountJid: accountJid,
      );
      final details = Padding(
        padding: EdgeInsets.all(context.spacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: context.spacing.s,
          children: [
            Text(entry.displayName, style: context.textTheme.sectionTitle),
            if (entry.displayName != entry.address)
              Text(entry.address, style: context.textTheme.supporting),
            Text(
              l10n.chatsAccountLabel(accountJid),
              style: context.textTheme.supporting,
            ),
            AxiListButton(
              leading: const Icon(LucideIcons.messagesSquare),
              onPressed: busy
                  ? null
                  : () => _ContactDetailsSheetAction.openChat.activate(
                      context,
                      entry,
                    ),
              child: Text(l10n.contactsOpenChat),
            ),
            AxiListButton(
              leading: const Icon(LucideIcons.pencil),
              disabledReason: offlineReason,
              loading: state.isContactActionLoading(
                action: ContactActionType.rename,
                address: entry.address,
                accountJid: accountJid,
              ),
              onPressed: busy || offlineReason != null
                  ? null
                  : () => showContactRenameDialog(
                      context: context,
                      initialValue: entry.displayName,
                      offlineReason: (context) =>
                          context.rosterContactOfflineReason(accountJid),
                      onSave: (title) => context
                          .read<ContactsCubit>()
                          .renameContact(contact: entry, displayName: title),
                    ),
              child: Text(l10n.commonRename),
            ),
            AxiButton.destructive(
              disabledReason: offlineReason,
              loading: state.isContactActionLoading(
                action: ContactActionType.removeContact,
                address: entry.address,
                accountJid: accountJid,
              ),
              onPressed: busy || offlineReason != null
                  ? null
                  : () async {
                      final confirmed = await confirm(
                        context,
                        text: l10n.contactsRemoveContactConfirm(entry.address),
                        confirmLabel: l10n.contactsRemoveContactLabel,
                      );
                      if (confirmed != true || !context.mounted) return;
                      await context.read<ContactsCubit>().removeContact(entry);
                      if (context.mounted &&
                          context.read<ContactsCubit>().state.actionState
                              is ContactActionSuccess) {
                        Navigator.of(context).pop();
                      }
                    },
              child: Text(l10n.contactsRemoveContactLabel),
            ),
          ],
        ),
      );
      if (!inPane) return details;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ContactPaneHeader(busy: busy),
          Expanded(child: SingleChildScrollView(child: details)),
        ],
      );
    },
  );
}

Future<void> _composeForContact(
  BuildContext context,
  ContactDirectoryEntry contact,
) => openComposeDraftForAddress(
  context,
  address: contact.address,
  transport: contact.conversationTarget.configuredTransport,
);

EmailService? _maybeLocateEmailService(T Function<T>() locate) {
  try {
    return locate<EmailService>();
  } on ProviderNotFoundException {
    return null;
  }
}

class _ContactsListState extends State<ContactsList> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncCriteria(context.read<HomeBloc>().state);
  }

  void _syncCriteria(HomeState searchState) {
    final tabState = searchState.stateFor(HomeTab.contacts);
    final query = searchState.active ? tabState.query : '';
    final accountJid = context.read<ChatsCubit>().state.accountFilterJid;
    context.read<ContactsCubit>().updateCriteria(
      query: query,
      filterId: tabState.filterId,
      accountJid: accountJid,
    );
    context.read<RosterCubit>().updateInviteAccount(accountJid);
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<HomeBloc, HomeState>(
          listener: (context, searchState) => _syncCriteria(searchState),
        ),
        BlocListener<ChatsCubit, ChatsState>(
          listenWhen: (previous, current) =>
              previous.accountFilterJid != current.accountFilterJid,
          listener: (context, _) =>
              _syncCriteria(context.read<HomeBloc>().state),
        ),
        BlocListener<ContactsCubit, ContactsState>(
          listenWhen: (previous, current) =>
              previous.actionState != current.actionState,
          listener: (context, state) {
            final actionState = state.actionState;
            if (actionState is! ContactActionFailure ||
                actionState.action != ContactActionType.removeContact) {
              return;
            }
            ShadToaster.maybeOf(context)?.show(
              FeedbackToast.error(
                message: _contactFailureMessage(context, actionState.reason),
              ),
            );
          },
        ),
      ],
      child: BlocBuilder<ContactsCubit, ContactsState>(
        buildWhen: (previous, current) =>
            previous.visibleItems != current.visibleItems ||
            previous.directoryStatus != current.directoryStatus,
        builder: (context, state) {
          final items = state.visibleItems ?? state.items;
          if (items == null && !state.directoryStatus.isFailure) {
            return Center(
              child: AxiProgressIndicator(
                color: context.colorScheme.foreground,
              ),
            );
          }
          return _ContactsListBody(
            items: items ?? const [],
            failed: state.directoryStatus.isFailure,
          );
        },
      ),
    );
  }
}

class ContactsActionGroup extends StatelessWidget {
  const ContactsActionGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Wrap(
      spacing: spacing.s,
      runSpacing: spacing.s,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const ContactsSortControl(),

        const ContactsImportButton(),
        const ContactsAddButton(),
      ],
    );
  }
}

class ContactsSortControl extends StatefulWidget {
  const ContactsSortControl({super.key});

  static String label(AppLocalizations l10n, ContactsSortOrder sort) =>
      switch (sort) {
        ContactsSortOrder.alphabetical => l10n.contactsSortAlphabetical,
        ContactsSortOrder.recentlyAdded => l10n.contactsSortRecentlyAdded,
        ContactsSortOrder.recentlyMessaged => l10n.contactsSortRecentlyMessaged,
      };

  @override
  State<ContactsSortControl> createState() => _ContactsSortControlState();
}

class _ContactsSortControlState extends State<ContactsSortControl> {
  final _controller = AxiPopoverController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocSelector<ContactsCubit, ContactsState, ContactsSortOrder>(
        selector: (state) => state.criteria.sort,
        builder: (context, sort) {
          final l10n = context.l10n;
          final label = ContactsSortControl.label(l10n, sort);
          final tooltip = l10n.commonLabeledValue(l10n.commonSort, label);
          return AxiPopover(
            controller: _controller,
            closeOnTapOutside: true,
            padding: EdgeInsets.zero,
            decoration: ShadDecoration.none,
            shadows: const [],
            popover: (_) => AxiMenu(
              actions: [
                for (final value in ContactsSortOrder.values)
                  AxiMenuAction(
                    key: value,
                    label: ContactsSortControl.label(l10n, value),
                    selected: value == sort,
                    trailing: value == sort
                        ? const Icon(LucideIcons.check)
                        : null,
                    onPressed: () {
                      context.read<ContactsCubit>().setSort(value);
                      _controller.hide();
                    },
                  ),
              ],
            ),
            child: AxiButton.secondary(
              tooltip: tooltip,
              semanticLabel: tooltip,
              onPressed: _controller.toggle,
              leading: Icon(
                LucideIcons.arrowDownWideNarrow,
                size: context.sizing.menuItemIconSize,
              ),
              child: Text(label),
            ),
          );
        },
      );
}

class ContactsRequestsButton extends StatelessWidget {
  const ContactsRequestsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locate = context.read;
    return BlocSelector<RosterCubit, RosterState, int?>(
      selector: (state) => state.visibleInvites?.length,
      builder: (context, count) {
        Future<void> onPressed() async {
          final sheet = MultiBlocProvider(
            providers: [
              BlocProvider.value(value: locate<RosterCubit>()),
              BlocProvider.value(value: locate<ProfileCubit>()),
              BlocProvider.value(value: locate<BlocklistCubit>()),
              BlocProvider.value(value: locate<SettingsCubit>()),
            ],
            child: const RosterInvitesList(),
          );
          await showAdaptiveBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            surfacePadding: EdgeInsets.zero,

            semanticsLabel: l10n.contactsRequestsTitle,
            builder: (_) => sheet,
          );
        }

        return AxiListButton(
          key: const ValueKey('contact-requests'),
          leading: Icon(
            LucideIcons.userRoundPlus,
            size: context.sizing.menuItemIconSize,
          ),
          trailing: Icon(
            Directionality.of(context) == TextDirection.ltr
                ? LucideIcons.chevronRight
                : LucideIcons.chevronLeft,
            size: context.sizing.menuItemIconSize,
            color: context.colorScheme.mutedForeground,
          ),
          onPressed: onPressed,
          child: Row(
            spacing: context.spacing.s,
            children: [
              Flexible(child: Text(l10n.contactsRequestsTitle)),
              if (count != null && count > 0) AxiCountBadge(count: count),
            ],
          ),
        );
      },
    );
  }
}

class ContactsImportButton extends StatelessWidget {
  const ContactsImportButton({super.key});
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocSelector<SettingsCubit, SettingsState, bool>(
      selector: (state) => state.endpointConfig.smtpEnabled,
      builder: (context, emailEnabled) => AxiFab(
        variant: AxiButtonVariant.secondary,
        disabledReason: emailEnabled ? context.contactOfflineReason : null,
        tooltip: emailEnabled
            ? l10n.emailContactsImportTitle
            : l10n.emailContactsImportAccountRequired,
        iconData: LucideIcons.userRoundPlus,
        text: l10n.emailContactsImportAction,
        onPressed: emailEnabled
            ? () => EmailContactImportDialog.show(context)
            : null,
      ),
    );
  }
}

class ContactsAddButton extends StatelessWidget {
  const ContactsAddButton({super.key});

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final l10n = context.l10n;
    return AxiDialogFab(
      tooltip: l10n.rosterAddTooltip,
      iconData: LucideIcons.userPlus,
      label: EnvScope.maybeOf(context)?.navPlacement == NavPlacement.rail
          ? l10n.rosterAddTitle
          : l10n.contactsNewLabel,
      dialogBuilder: () {
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: locate<ContactsCubit>()),
            BlocProvider.value(value: locate<ChatsCubit>()),
            BlocProvider.value(value: locate<SettingsCubit>()),
            BlocProvider.value(value: locate<ProfileCubit>()),
          ],
          child: _ContactsAddDialog(
            homeAccountJid: locate<ChatsCubit>().state.accountFilterJid,
          ),
        );
      },
    );
  }
}

class _ContactsListBody extends StatelessWidget {
  const _ContactsListBody({required this.items, required this.failed});

  final bool failed;

  final List<ContactDirectoryEntry> items;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    return BlocSelector<ContactsCubit, ContactsState, bool>(
      selector: (state) => state.isFiltered,
      builder: (context, filtered) => ColoredBox(
        color: context.colorScheme.background,
        child: AxiCollectionListView(
          physics: const AlwaysScrollableScrollPhysics(),
          onLoadMore: !failed && context.watch<ContactsCubit>().state.hasMore
              ? () => context.read<ContactsCubit>().loadMore()
              : null,
          scrollStorageKey: const PageStorageKey('contacts-scroll'),
          header: Padding(
            padding: desktop
                ? EdgeInsets.symmetric(horizontal: spacing.xs)
                : EdgeInsets.only(
                    left: spacing.m,
                    right: spacing.m,
                    top: spacing.m,
                  ),
            child: failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ContactsRequestsButton(),
                      Semantics(
                        liveRegion: true,
                        child: AxiErrorText(context.l10n.contactsLoadFailed),
                      ),
                    ],
                  )
                : const ContactsRequestsButton(),
          ),
          emptyLabel: failed
              ? null
              : filtered
              ? context.l10n.searchNoMatches
              : context.l10n.rosterEmpty,
          empty: failed
              ? null
              : Align(
                  alignment: filtered ? Alignment.topCenter : Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Text(
                          filtered
                              ? context.l10n.searchNoMatches
                              : context.l10n.rosterEmpty,
                          style: context.textTheme.muted,
                        ),
                      ),
                      if (filtered)
                        AxiButton.ghost(
                          onPressed: () => context.read<HomeBloc>().add(
                            const HomeShowAllContactsRequested(),
                          ),
                          child: Text(context.l10n.contactsShowAll),
                        ),
                    ],
                  ),
                ),
          padding: EdgeInsets.only(
            top: desktop ? 0 : spacing.m,
            bottom: context.sizing.buttonHeightRegular + spacing.m * 2,
          ),
          itemKeys: [
            for (final contact in items)
              (contact.linkedAccountJid, contact.address),
          ],
          itemBuilder: (context, index, focusNode) =>
              _ContactListTile(contact: items[index], focusNode: focusNode),
        ),
      ),
    );
  }
}

class _ContactListTile extends StatefulWidget {
  const _ContactListTile({required this.contact, required this.focusNode});

  final ContactDirectoryEntry contact;
  final FocusNode focusNode;

  @override
  State<_ContactListTile> createState() => _ContactListTileState();
}

class _ContactListTileState extends State<_ContactListTile> {
  ContactDirectoryEntry get contact => widget.contact;
  FocusNode get focusNode => widget.focusNode;
  Future<void>? _conversationAction;

  Future<void> _runConversationAction(Future<void> Function() action) async {
    final pending = _conversationAction;
    if (pending != null) return pending;
    final operation = action();
    setState(() {
      _conversationAction = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) {
        setState(() => _conversationAction = null);
      } else {
        _conversationAction = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final address = contact.address;
    final addressKey = contactDirectoryAddressKey(address);
    final contactsState = context.watch<ContactsCubit>().state;
    final isRemoving = contactsState.isContactActionLoading(
      action: ContactActionType.removeContact,
      address: addressKey,
      accountJid: contact.linkedAccountJid,
    );
    final offlineReason = contact.linkedAccountJid == null
        ? context.contactOfflineReason
        : context.rosterContactOfflineReason(contact.linkedAccountJid);
    final cachedBlocklistItems = context
        .select<BlocklistCubit, List<BlocklistEntry>?>(
          (cubit) =>
              cubit[BlocklistCubit.blocklistItemsCacheKey]
                  as List<BlocklistEntry>?,
        );
    final blocklistState = context.watch<BlocklistCubit>().state;
    final blocklistItems =
        blocklistState.items ??
        cachedBlocklistItems ??
        const <BlocklistEntry>[];
    final contactBlocked = _contactBlockEntries(
      contact: contact,
      entries: blocklistItems,
      principalJid: context.watch<BlocklistCubit>().principalJid,
    ).isNotEmpty;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    return ListItemPadding(
      padding: desktop
          ? EdgeInsets.symmetric(horizontal: spacing.xs)
          : EdgeInsets.symmetric(horizontal: spacing.m, vertical: spacing.xs),
      child: AxiListTile(
        surfaceShape: desktop
            ? RoundedSuperellipseBorder(borderRadius: context.radius)
            : null,
        surfaceColor: desktop ? context.colorScheme.background : null,
        key: ValueKey((contact.linkedAccountJid, address)),
        selected: HomeDetailScope.isSelected(context, HomeTab.contacts, (
          contact.linkedAccountJid,
          contact.address,
        )),
        focusNode: focusNode,
        skipTraversal: true,
        onTap: _conversationAction != null
            ? null
            : () => _runConversationAction(
                () =>
                    showContactDetailsSheet(context: context, contact: contact),
              ),
        menuItems: [
          if (normalizedAddressValue(contact.address) != null)
            AxiMenuItem(
              action: AxiMenuAction(
                key: (address, 'open-chat'),
                label: context.l10n.commonOpen,
                leading: const Icon(LucideIcons.messagesSquare),
                enabled: _conversationAction == null,
                onPressed: _conversationAction != null
                    ? null
                    : () => _runConversationAction(
                        () => _openDirectoryContact(context, contact),
                      ),
              ),
            ),
          if (contact.linkedAccountJid == null &&
              normalizedAddressValue(contact.address) != null)
            AxiMenuItem(
              action: AxiMenuAction(
                key: (address, 'compose'),
                label: context.l10n.draftCompose,
                leading: const Icon(LucideIcons.pencil),
                enabled: _conversationAction == null,
                onPressed: _conversationAction != null
                    ? null
                    : () => _runConversationAction(
                        () => _composeForContact(context, contact),
                      ),
              ),
            ),
          if (contact.hasPrivateContact ||
              contact.hasXmppRoster ||
              contact.hasEmailContact)
            AxiDeleteMenuItem(
              disabledReason: offlineReason,
              onPressed: isRemoving || offlineReason != null
                  ? null
                  : () async {
                      final confirmed = await confirm(
                        context,
                        text: context.l10n.contactsRemoveContactConfirm(
                          address,
                        ),
                        confirmLabel: context.l10n.contactsRemoveContactLabel,
                      );
                      if (confirmed != true || !context.mounted) {
                        return;
                      }
                      await context.read<ContactsCubit>().removeContact(
                        contact,
                      );
                    },
            ),
        ],
        contentPadding: EdgeInsets.symmetric(
          horizontal: spacing.s,
          vertical: desktop ? 0 : spacing.xxs,
        ),
        minTileHeight: desktop
            ? context.sizing.chatTileMinHeight
            : context.sizing.listButtonHeight + spacing.xs,
        horizontalTitleGap: desktop ? spacing.m : spacing.s,
        leading: HydratedAxiAvatar(
          size: context.sizing.iconButtonSize,
          avatar: AvatarPresentation.avatar(
            label: address,
            colorSeed: address,
            avatar: Avatar.tryParse(path: contact.avatarPath, hash: null),
            loading: false,
          ),
          subscription: contact.subscription ?? Subscription.none,
          presence: null,
          status: null,
        ),
        titleWidget: _ContactListTileContent(contact: contact),
        actions: _contactTileIndicators(contact, blocked: contactBlocked),
      ),
    );
  }
}

class _ContactListTileContent extends StatelessWidget {
  const _ContactListTileContent({required this.contact});

  final ContactDirectoryEntry contact;

  @override
  Widget build(BuildContext context) {
    final secondaryValues = _contactSecondaryValues(contact, context.l10n);
    return AxiListSummary(
      title: AccountTileHeading(
        accountJid: contact.linkedAccountJid,
        title: Text(
          contact.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.small.strong.copyWith(
            color: context.colorScheme.foreground,
          ),
        ),
      ),
      subtitle: secondaryValues.isEmpty
          ? null
          : Text(
              secondaryValues.join(context.l10n.commonListSeparator),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.muted.copyWith(
                color: context.colorScheme.mutedForeground,
              ),
            ),
    );
  }
}

class _ContactsAddDialog extends StatefulWidget {
  const _ContactsAddDialog({required this.homeAccountJid});

  final String? homeAccountJid;

  @override
  State<_ContactsAddDialog> createState() => _ContactsAddDialogState();
}

class _ContactsAddDialogState extends State<_ContactsAddDialog> {
  final _recipientsKey = GlobalKey<RecipientChipsBarState>();
  final _addressController = TextEditingController();
  ComposerRecipient? _recipient;
  RecipientDeliveryMode? _selectedDeliveryMode;
  String _displayName = '';
  String? _savedRosterName;
  final _rosterAttempt = RosterContactAddAttempt();
  List<ConversationAccountChoice>? _rosters;
  String? _rosterAccount;
  Future<void>? _submission;
  ContactFailureReason? _failure;

  bool get _confirmingSavedName =>
      _failure == ContactFailureReason.rosterNameMismatch;

  @override
  void initState() {
    super.initState();
    _addressController.addListener(_addressChanged);
    _loadRosters();
  }

  @override
  void dispose() {
    _addressController
      ..removeListener(_addressChanged)
      ..dispose();
    super.dispose();
  }

  void _addressChanged() => setState(() => _failure = null);

  Future<void> _loadRosters() async {
    try {
      final rosters =
          context.read<SettingsCubit>().state.endpointConfig.xmppEnabled
          ? await context.read<ContactsCubit>().xmppRosterChoices()
          : const <ConversationAccountChoice>[];
      if (!mounted) return;
      final homeAccount = widget.homeAccountJid;
      final principal = normalizedBareAddressValue(
        context.read<ProfileCubit>().state.jid,
      );
      final filter = context.read<ContactsCubit>().state.criteria.filterId;
      final homeRoster = rosters
          .where((r) => r.address == homeAccount)
          .singleOrNull;
      final initial = switch (homeRoster) {
        final roster? => roster,
        null when rosters.length == 1 => rosters.single,
        null =>
          rosters
              .where(
                (r) => context.rosterContactOfflineReason(r.address) == null,
              )
              .singleOrNull,
      };
      setState(() {
        _rosters = rosters;
        _rosterAccount = initial?.address;
        _selectedDeliveryMode = switch (homeAccount) {
          final account? when account != principal =>
            homeRoster == null
                ? RecipientDeliveryMode.email
                : RecipientDeliveryMode.xmpp,
          _ when filter == SearchFilterId.xmpp => RecipientDeliveryMode.xmpp,
          _ => RecipientDeliveryMode.email,
        };
      });
    } on XmppException {
      if (!mounted) return;
      setState(() {
        _rosters = const [];
        _failure = ContactFailureReason.rosterUnavailable;
      });
    }
  }

  Future<bool> _selectAddress(
    String address,
    MessageTransport transport,
  ) async {
    final rosters = _rosters;
    if (rosters == null ||
        _recipient != null ||
        !transport.acceptsContactAddress(address)) {
      return false;
    }
    final principal = normalizedBareAddressValue(
      context.read<ProfileCubit>().state.jid,
    );
    if (principal == null) return false;

    final input = _addressController.text;
    final rosterAccount = _rosterAccount;
    if (transport.isXmpp &&
        (rosterAccount == null ||
            !await _checkRosterAddress(rosterAccount, address))) {
      return false;
    }
    if (!mounted ||
        _addressController.text != input ||
        ModalRoute.of(context)?.isCurrent != true ||
        normalizedBareAddressValue(context.read<ProfileCubit>().state.jid) !=
            principal) {
      return false;
    }
    setState(() {
      _recipient = ComposerRecipient(
        target: Contact.address(
          address: address,
          displayName: address,
          transport: transport,
        ),
      );
      _failure = null;
    });
    return true;
  }

  Future<bool> _checkRosterAddress(String account, String address) async {
    final selectedRoster = _rosterAccount;
    final input = _addressController.text;
    bool isCurrent() =>
        mounted &&
        selectedRoster == _rosterAccount &&
        input == _addressController.text;
    try {
      final room = await context.read<ContactsCubit>().isRosterRoom(
        account,
        address,
      );
      if (!isCurrent()) return false;
      if (!room) return true;
      setState(() => _failure = ContactFailureReason.room);
    } on XmppException {
      if (isCurrent()) {
        setState(() => _failure = ContactFailureReason.rosterUnavailable);
      }
    }
    return false;
  }

  Future<void> _changeRoster(String? account) async {
    if (account == null) return;
    final address = _recipient?.target.composeAddress;
    if (_submission != null || account == _rosterAccount) return;
    if (address != null) {
      final check = _checkRosterAddress(account, address);
      setState(() {
        _submission = check;
      });
      try {
        if (!await check || !mounted) return;
      } finally {
        if (mounted) setState(() => _submission = null);
      }
    }
    setState(() {
      _rosterAccount = account;
      _failure = null;
    });
  }

  void _removeRecipient(String key) {
    if (_recipient?.key != key) return;
    setState(() {
      _recipient = null;
      _failure = null;
    });
  }

  void _changeDeliveryMode(RecipientDeliveryMode mode) {
    final address = _recipient?.target.composeAddress;
    setState(() {
      _selectedDeliveryMode = mode;
      _recipient = null;
      _failure = null;
    });
    if (address != null) {
      _addressController.value = TextEditingValue(
        text: address,
        selection: TextSelection.collapsed(offset: address.length),
      );
    }
  }

  String? _saveDisabledReason(MessageTransport? transport) =>
      switch (transport) {
        MessageTransport.xmpp when _rosterAccount == null =>
          _rosters?.any(
                    (r) =>
                        context.rosterContactOfflineReason(r.address) == null,
                  ) ==
                  true
              ? context.l10n.contactsChooseRoster
              : context.l10n.syncedContactOffline,
        MessageTransport.xmpp => context.rosterContactOfflineReason(
          _rosterAccount,
        ),
        MessageTransport.email => context.contactOfflineReason,
        null => null,
      };

  Future<void> _submit(MessageTransport? transport) async {
    if (_submission != null || _rosters == null || transport == null) return;
    if (context.explainDisabledEdit(_saveDisabledReason(transport))) return;
    if (_recipient == null) {
      final selected = await _recipientsKey.currentState?.submitAddress();
      if (!mounted || selected != true) return;
    }
    final target = _recipient?.target;
    final address = target?.composeAddress;
    if (_submission != null ||
        address == null ||
        target?.configuredTransport != transport) {
      return;
    }
    final rosterAccount = transport.isXmpp ? _rosterAccount : null;
    if (transport.isXmpp && rosterAccount == null) return;
    if (ModalRoute.of(context)?.isCurrent != true ||
        context.explainDisabledEdit(_saveDisabledReason(transport))) {
      return;
    }

    final operation = _saveContact(address, transport, rosterAccount);
    setState(() {
      _failure = null;
      _submission = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) setState(() => _submission = null);
    }
  }

  Future<void> _saveContact(
    String address,
    MessageTransport transport,
    String? rosterAccount,
  ) async {
    final result = await context.read<ContactsCubit>().addContact(
      address: address,
      displayName: _confirmingSavedName ? _savedRosterName : _displayName,
      transport: transport,
      accountJid: rosterAccount,
      attempt: _rosterAttempt,
    );
    if (!mounted) return;
    switch (result) {
      case ContactActionSuccess():
        if (ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      case ContactActionFailure(:final reason, :final savedRosterName):
        setState(() {
          _failure = reason;
          _savedRosterName = savedRosterName;
        });
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final rosters = _rosters;
    final recipient = _recipient;
    final endpoint = context.watch<SettingsCubit>().state.endpointConfig;
    final modes = {
      if (endpoint.smtpEnabled) RecipientDeliveryMode.email,
      if (endpoint.xmppEnabled) RecipientDeliveryMode.xmpp,
    };
    final preferredMode = _selectedDeliveryMode ?? RecipientDeliveryMode.email;
    final mode = modes.contains(preferredMode)
        ? preferredMode
        : modes.firstOrNull;
    final transport = mode?.transport;
    final rosterAccount = _rosterAccount;
    final busy = _submission != null;
    final input = _addressController.text.trim();
    final inputValid = transport?.acceptsContactAddress(input) == true;
    final inputError = input.isNotEmpty && !inputValid
        ? l10n.jidInputInvalid
        : null;
    final disabledReason = _saveDisabledReason(transport);
    final error = switch ((_failure, rosterAccount)) {
      (ContactFailureReason.alreadyInRoster, final String account) =>
        l10n.contactsAlreadyInRoster(account),
      (final reason?, _) => _contactFailureMessage(
        context,
        reason,
        savedRosterName: _savedRosterName,
      ),
      _ => null,
    };
    return BlocSelector<
      ContactsCubit,
      ContactsState,
      List<ContactDirectoryEntry>?
    >(
      selector: (state) => state.items,
      builder: (context, items) => AxiInputDialog(
        primaryButtonWidth: AxiButtonWidth.expand,
        disabledReason: disabledReason ?? inputError,
        title: Text(l10n.rosterAddTitle),
        callbackText: _confirmingSavedName
            ? l10n.commonContinue
            : l10n.rosterAddTitle,
        loading: busy,
        callback:
            busy ||
                rosters == null ||
                transport == null ||
                disabledReason != null ||
                (recipient == null && !inputValid)
            ? null
            : () => _submit(transport),
        leadingSection: AxiModalSection.edge(
          child: RecipientChipsBar(
            key: _recipientsKey,
            suggestionScope: RecipientSuggestionScope.contacts,
            headerLabel: l10n.contactsAddressLabel,
            inputHint: l10n.accessibilityNewContactLabel,
            inputController: _addressController,
            inputError: inputError,
            maxRecipients: 1,
            deliveryMode: mode,
            deliveryModes: modes,
            onDeliveryModeChanged: _changeDeliveryMode,
            recipients: [?recipient],
            availableChats: const [],
            databaseSuggestionAddresses: [
              for (final contact in items ?? const <ContactDirectoryEntry>[])
                if (contact.supportsContactTransport(transport))
                  contact.address,
            ],
            latestStatuses: const {},
            selfIdentity: const SelfAvatar(),
            editingEnabled: !busy && rosters != null,
            showSuggestionsWhenEmpty: false,
            horizontalPadding: spacing.s,
            includeBorders: false,
            onAddressWithTransportAdded: _selectAddress,
            onRecipientRemoved: _removeRecipient,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing.s,
          children: [
            Text(
              l10n.contactsDisplayNameLabel,
              style: context.textTheme.fieldLabel,
            ),
            AxiTextFormField(
              semanticsLabel: l10n.contactsDisplayNameLabel,
              enabled: !busy,
              textInputAction: TextInputAction.done,
              onChanged: (value) {
                _displayName = value;
                if (_confirmingSavedName) {
                  setState(() => _failure = null);
                }
              },
              onSubmitted: (_) => _submit(transport),
            ),
            if (transport == MessageTransport.xmpp && rosters != null) ...[
              Text(
                l10n.contactsSaveDestination,
                style: context.textTheme.fieldLabel,
              ),
              AxiDropdown<String?>(
                value: rosterAccount,
                selectedBuilder: rosterAccount == null
                    ? (_, _) => Text(l10n.contactsChooseRoster)
                    : null,
                semanticLabel: l10n.contactsSaveDestination,
                widthBehavior: AxiButtonWidth.expand,
                enabled: !busy,
                options: [
                  for (final roster in rosters)
                    AxiDropdownOption(
                      value: roster.address,
                      label: roster.address,
                      enabled:
                          context.rosterContactOfflineReason(roster.address) ==
                          null,
                    ),
                ],
                onChanged: _changeRoster,
              ),
            ],
            if (error != null)
              Semantics(liveRegion: true, child: AxiErrorText(error)),
          ],
        ),
      ),
    );
  }
}

class _ContactPaneHeader extends StatelessWidget {
  const _ContactPaneHeader({required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final onlyDetail = HomeDetailScope.isDetailOnly(context);
    final tooltip = onlyDetail
        ? context.l10n.commonBack
        : MaterialLocalizations.of(context).closeButtonTooltip;
    final dismiss = AxiIconButton.ghost(
      iconData: onlyDetail ? LucideIcons.arrowLeft : LucideIcons.x,
      tooltip: tooltip,
      semanticLabel: tooltip,
      onPressed: busy ? null : () => Navigator.of(context).maybePop(),
    );
    final title = AxiSelectionArea(
      child: Text(
        context.l10n.contactsDetailsSectionTitle,
        style: context.pageTitleTextStyle,
      ),
    );
    return AxiAppBar(
      showTitle: false,
      leading: onlyDetail
          ? Row(
              spacing: context.spacing.s,
              children: [
                dismiss,
                Flexible(child: title),
              ],
            )
          : title,
      trailing: onlyDetail ? null : dismiss,
    );
  }
}

class _ContactDetailsSheet extends StatefulWidget {
  const _ContactDetailsSheet({
    required this.inPane,
    required this.contact,
    required this.emailContactKeysAvailable,
  });

  final ContactDirectoryEntry contact;
  final bool inPane;
  final bool emailContactKeysAvailable;

  @override
  State<_ContactDetailsSheet> createState() => _ContactDetailsSheetState();
}

class _ContactDetailsSheetState extends State<_ContactDetailsSheet> {
  EmailContactKeyIdle _idle = const EmailContactKeyIdle();
  EmailContactKeyFailureReason? _failure;

  @override
  Widget build(BuildContext context) {
    final contact = widget.contact;
    final keyState = widget.emailContactKeysAvailable
        ? context.watch<EmailContactKeyCubit>().state
        : null;
    final busy =
        keyState?.isBusy == true ||
        keyState is EmailContactKeyConfirmationRequired;
    return MultiBlocListener(
      listeners: [
        if (widget.emailContactKeysAvailable)
          BlocListener<EmailContactKeyCubit, EmailContactKeyState>(
            listener: _handleKeyState,
          ),
        BlocListener<ContactsCubit, ContactsState>(
          listenWhen: (previous, current) =>
              previous.actionState != current.actionState,
          listener: (context, state) {
            final actionState = state.actionState;
            if (!busy &&
                actionState is ContactActionSuccess &&
                actionState.action == ContactActionType.removeContact &&
                contactDirectoryAddressKey(actionState.address) ==
                    contactDirectoryAddressKey(contact.address) &&
                ModalRoute.of(context)?.isCurrent == true) {
              Navigator.of(context).pop();
              return;
            }
            final actionAddress = switch (actionState) {
              ContactActionSuccess(:final address) => address,
              ContactActionFailure(:final address) => address,
              _ => null,
            };
            if (contactDirectoryAddressKey(actionAddress) !=
                contactDirectoryAddressKey(contact.address)) {
              return;
            }
            if (actionState is ContactActionSuccess &&
                (actionState.action == ContactActionType.rename ||
                    actionState.action == ContactActionType.resetRename)) {
              ShadToaster.maybeOf(context)?.show(
                FeedbackToast.success(
                  message: context.l10n.chatContactRenameSuccess,
                ),
              );
              return;
            }
            if (actionState is ContactActionFailure &&
                (actionState.action == ContactActionType.rename ||
                    actionState.action == ContactActionType.resetRename)) {
              ShadToaster.maybeOf(context)?.show(
                FeedbackToast.error(
                  message: context.l10n.chatContactRenameFailure,
                ),
              );
            }
          },
        ),
      ],
      child: PopScope(
        canPop: !busy,
        child: BlocBuilder<ContactsCubit, ContactsState>(
          buildWhen: (previous, current) =>
              previous.items != current.items ||
              previous.directoryStatus != current.directoryStatus ||
              previous.actionState != current.actionState ||
              previous.loadingActions != current.loadingActions,
          builder: (context, state) {
            final spacing = context.spacing;
            final header = widget.inPane
                ? _ContactPaneHeader(busy: busy)
                : AxiSheetHeader(
                    title: Text(context.l10n.contactsDetailsSectionTitle),
                    onClose: busy
                        ? null
                        : () => Navigator.of(context).maybePop(),
                  );
            final currentContact = state.contactForDetails(contact);
            if (currentContact == null ||
                currentContact.hasUnloadedDetails ||
                state.directoryStatus.isFailure) {
              return AxiSheetScaffold.sections(
                header: header,
                sections: [
                  AxiSheetSection(
                    child: state.directoryStatus.isLoading
                        ? const Center(child: AxiProgressIndicator())
                        : AxiErrorText(
                            currentContact == null &&
                                    state.directoryStatus.isSuccess
                                ? context.l10n.contactsNoLongerAvailable
                                : context.l10n.contactsDetailsLoadFailed,
                          ),
                  ),
                ],
              );
            }
            final cachedBlocklistItems =
                context.watch<BlocklistCubit>()[BlocklistCubit
                        .blocklistItemsCacheKey]
                    as List<BlocklistEntry>?;
            final blocklistState = context.watch<BlocklistCubit>().state;
            final blocklistItems =
                blocklistState.items ??
                cachedBlocklistItems ??
                const <BlocklistEntry>[];
            final contactBlocked = _contactBlockEntries(
              contact: currentContact,
              entries: blocklistItems,
              principalJid: context.watch<BlocklistCubit>().principalJid,
            ).isNotEmpty;
            final emailEnabled = context.select<SettingsCubit, bool>(
              (cubit) => cubit.state.endpointConfig.smtpEnabled,
            );
            final detailRows = _contactDetailRows(
              context.l10n,
              currentContact,
              emailEnabled: emailEnabled,
            );
            final emailContactKeyManagementEnabled =
                _emailContactKeyManagementEnabled(
                  contact: currentContact,
                  emailEnabled: emailEnabled,
                  emailContactKeysAvailable: widget.emailContactKeysAvailable,
                );
            final emailContactKeyState = emailContactKeyManagementEnabled
                ? keyState
                : null;
            return AxiSheetScaffold.sections(
              header: header,
              sections: [
                AxiSheetSection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ContactSummaryCard(
                        contact: currentContact,
                        blocked: contactBlocked,
                      ),
                      SizedBox(height: spacing.m),
                      _ContactDetailsActions(
                        contact: currentContact,
                        emailEnabled: emailEnabled,
                        group: _ContactDetailsActionGroup.messaging,
                      ),
                      if (detailRows.isNotEmpty) ...[
                        SizedBox(height: spacing.m),
                        _ContactDetailsInfoCard(
                          contact: currentContact,
                          rows: detailRows,
                          disabled: state.isContactAddressLoading(
                            contactDirectoryAddressKey(currentContact.address),
                          ),
                        ),
                      ],
                      if (state.actionState
                          case ContactActionFailure(
                            action: != ContactActionType.addContact,
                            :final address,
                            :final reason,
                          )
                          when contactDirectoryAddressKey(address) ==
                              contactDirectoryAddressKey(
                                currentContact.address,
                              )) ...[
                        SizedBox(height: spacing.s),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _contactFailureMessage(context, reason),
                            style: context.textTheme.small,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                AxiSheetSection(
                  child: _ContactDetailsActions(
                    contact: currentContact,
                    emailEnabled: emailEnabled,
                    group: _ContactDetailsActionGroup.primary,
                  ),
                ),
                if (_contactDestructiveActionsEnabled(currentContact)) ...[
                  AxiSheetSection(
                    child: _ContactDetailsActions(
                      contact: currentContact,
                      emailEnabled: emailEnabled,
                      group: _ContactDetailsActionGroup.destructive,
                    ),
                  ),
                ],
                if (emailContactKeyState != null &&
                    (emailContactKeyState is! EmailContactKeyIdle ||
                        emailContactKeyState.account != null)) ...[
                  AxiSheetSection(
                    child: AxiModalSurface(
                      key: ValueKey(
                        'contact-email-encryption-${currentContact.address}',
                      ),
                      borderColor: context.borderSide.color,
                      padding: EdgeInsets.all(spacing.m),
                      child: _ContactEmailEncryptionContent(
                        contact: currentContact,
                        state: emailContactKeyState,
                        idle: emailContactKeyState is EmailContactKeyIdle
                            ? emailContactKeyState
                            : _idle,
                        failure: _failure,
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _handleKeyState(
    BuildContext context,
    EmailContactKeyState state,
  ) async {
    switch (state) {
      case EmailContactKeyIdle():
        _idle = state;
      case EmailContactKeyInspecting() ||
          EmailContactKeyImporting() ||
          EmailContactKeyRemoving():
        break;
      case EmailContactKeyConfirmationRequired():
        await _confirmKeyIdentity(context, state);
      case EmailContactKeySuccess(:final kind):
        _failure = null;
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.success(
            message: switch (kind) {
              EmailContactKeySuccessKind.imported =>
                context.l10n.contactEmailEncryptionImportSuccess,
              EmailContactKeySuccessKind.removed =>
                context.l10n.contactEmailEncryptionRemoveSuccess,
            },
          ),
        );
      case EmailContactKeyFailure(:final reason):
        _failure = reason;
    }
  }

  Future<void> _confirmKeyIdentity(
    BuildContext context,
    EmailContactKeyConfirmationRequired state,
  ) async {
    final identities = state.metadata.userIds.isEmpty
        ? context.l10n.emailEncryptionKeyIdentityNoIdentities
        : state.metadata.userIds.join(', ');
    final confirmed = await confirm(
      context,
      title: context.l10n.contactEmailEncryptionIdentityWarningTitle,
      message: context.l10n.contactEmailEncryptionIdentityWarningBody(
        widget.contact.address,
        state.metadata.fingerprint,
        identities,
      ),
      confirmLabel: context.l10n.emailEncryptionBetaImportAction,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: false,
    );
    if (!context.mounted) {
      return;
    }
    if (confirmed == true) {
      await context.read<EmailContactKeyCubit>().confirmImport();
      return;
    }
    await context.read<EmailContactKeyCubit>().cancelImport();
  }

  static String failureMessage(
    BuildContext context,
    EmailContactKeyFailureReason reason,
  ) => switch (reason) {
    EmailContactKeyFailureReason.noActiveAccount =>
      context.l10n.contactEmailEncryptionNoActiveAccount,
    EmailContactKeyFailureReason.unsupportedFormat =>
      context.l10n.contactEmailEncryptionUnsupportedFormat,
    EmailContactKeyFailureReason.importFailed =>
      context.l10n.contactEmailEncryptionImportFailed,
    EmailContactKeyFailureReason.removeFailed =>
      context.l10n.contactEmailEncryptionRemoveFailed,
  };
}

class _ContactSummaryCard extends StatelessWidget {
  const _ContactSummaryCard({required this.contact, required this.blocked});

  final ContactDirectoryEntry contact;
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final address = contact.address;
    final l10n = context.l10n;
    final sourceItems = _contactSourceItems(l10n, contact);
    return AxiModalSurface(
      key: ValueKey('contact-summary-$address'),
      borderColor: context.borderSide.color,
      padding: EdgeInsets.all(spacing.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HydratedAxiAvatar(
            avatar: AvatarPresentation.avatar(
              label: address,
              colorSeed: address,
              avatar: Avatar.tryParse(path: contact.avatarPath, hash: null),
              loading: false,
            ),
            subscription: contact.subscription ?? Subscription.none,
            presence: null,
            status: null,
            size: context.sizing.attachmentPreviewExtent,
          ),
          SizedBox(width: spacing.m),
          Expanded(
            child: _ContactIdentityContent(
              contact: contact,
              sourceItems: sourceItems,
              blocked: blocked,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactIdentityContent extends StatelessWidget {
  const _ContactIdentityContent({
    required this.contact,
    required this.sourceItems,
    required this.blocked,
  });

  final ContactDirectoryEntry contact;
  final List<({IconData icon, String label})> sourceItems;
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(contact.displayName, style: context.modalHeaderTextStyle),
        if (contact.displayName != contact.address) ...[
          SizedBox(height: spacing.xs),
          Text(contact.address, style: context.textTheme.muted),
        ],
        if (blocked || contact.favorited || sourceItems.isNotEmpty) ...[
          SizedBox(height: spacing.m),
          if (blocked) ...[
            _ContactStatusRow(
              icon: LucideIcons.userX,
              label: l10n.blocklistBlockedStatus,
              destructive: true,
            ),
            if (contact.favorited || sourceItems.isNotEmpty)
              SizedBox(height: spacing.s),
          ],
          if (contact.favorited) ...[
            _ContactStatusRow(
              icon: LucideIcons.star,
              label: l10n.commonFavorite,
            ),
            if (sourceItems.isNotEmpty) SizedBox(height: spacing.s),
          ],
          for (var index = 0; index < sourceItems.length; index += 1) ...[
            if (index > 0) SizedBox(height: spacing.s),
            _ContactStatusRow(
              icon: sourceItems[index].icon,
              label: sourceItems[index].label,
            ),
          ],
        ],
      ],
    );
  }
}

class _ContactDetailsInfoCard extends StatelessWidget {
  const _ContactDetailsInfoCard({
    required this.contact,
    required this.rows,
    required this.disabled,
  });

  final ContactDirectoryEntry contact;
  final bool disabled;
  final List<
    ({
      IconData icon,
      String label,
      String value,
      ContactDetailFieldKind? kind,
      ContactDetailFieldEntry? field,
    })
  >
  rows;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      key: ValueKey('contact-details-${contact.address}'),
      borderColor: context.borderSide.color,
      padding: EdgeInsets.all(context.spacing.m),
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index += 1) ...[
            if (index > 0) SizedBox(height: context.spacing.m),
            _ContactDetailRow(
              contact: contact,
              icon: rows[index].icon,
              label: rows[index].label,
              value: rows[index].value,
              kind: rows[index].kind,
              field: rows[index].field,
              disabled: disabled,
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactEmailEncryptionContent extends StatefulWidget {
  const _ContactEmailEncryptionContent({
    required this.contact,
    required this.state,
    required this.idle,
    required this.failure,
  });

  final ContactDirectoryEntry contact;
  final EmailContactKeyState state;
  final EmailContactKeyIdle idle;
  final EmailContactKeyFailureReason? failure;

  @override
  State<_ContactEmailEncryptionContent> createState() =>
      _ContactEmailEncryptionContentState();
}

class _ContactEmailEncryptionContentState
    extends State<_ContactEmailEncryptionContent> {
  Future<void>? _operation;
  File? _selectedFile;
  bool _pickerFailed = false;

  Future<void> _pickPublicKey() async {
    if (_operation != null) return;
    final operation = _selectPublicKey();
    setState(() {
      _operation = operation;
      _pickerFailed = false;
    });
    try {
      await operation;
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  Future<void> _selectPublicKey() async {
    final PlatformFile? result;
    try {
      result = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['asc', 'pgp', 'gpg'],
      );
    } on PlatformException {
      if (!mounted) {
        return;
      }
      setState(() => _pickerFailed = true);
      return;
    }
    if (!mounted || result == null) {
      return;
    }
    final path = result.path;
    if (path == null || path.trim().isEmpty) {
      setState(() => _pickerFailed = true);
      return;
    }
    final file = File(path);
    setState(() => _selectedFile = file);
    await context.read<EmailContactKeyCubit>().inspectPublicKey(file);
  }

  Future<void> _retryPublicKey() async {
    final file = _selectedFile;
    if (file == null || _operation != null) return;
    final operation = context.read<EmailContactKeyCubit>().inspectPublicKey(
      file,
    );
    setState(() {
      _operation = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  Future<void> _removePublicKey(BuildContext context) async {
    final confirmed = await confirm(
      context,
      text: context.l10n.contactEmailEncryptionRemoveConfirm(
        widget.contact.address,
      ),
      confirmLabel: context.l10n.commonRemove,
    );
    if (!context.mounted || confirmed != true) {
      return;
    }
    await context.read<EmailContactKeyCubit>().remove();
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final idle = widget.idle;
    final accountAddress = idle.account?.normalizedAddress;
    final betaEnabled =
        accountAddress != null &&
        context
                .watch<SettingsCubit>()
                .state
                .emailEncryptionBetaEnabledByAddress[accountAddress] ==
            true;
    final trustedKey = idle.trustedKey;
    final busy = widget.state.isBusy || _operation != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              LucideIcons.keyRound,
              size: context.sizing.menuItemIconSize,
              color: context.colorScheme.mutedForeground,
            ),
            SizedBox(width: spacing.s),
            Expanded(
              child: Text(
                context.l10n.contactEmailEncryptionTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.small.strong,
              ),
            ),
            if (trustedKey != null)
              AxiStatusChip(
                label: betaEnabled
                    ? context.l10n.contactEmailEncryptionActive
                    : context.l10n.contactEmailEncryptionInactiveBetaOff,
                tone: betaEnabled
                    ? AxiStatusChipTone.info
                    : AxiStatusChipTone.neutral,
              ),
          ],
        ),
        SizedBox(height: spacing.s),
        if (trustedKey == null)
          Text(
            idle.account == null
                ? context.l10n.contactEmailEncryptionNoActiveAccount
                : context.l10n.contactEmailEncryptionNoKey,
            style: context.textTheme.muted,
          )
        else
          _ContactEmailEncryptionKeyDetails(keyData: trustedKey),
        SizedBox(height: spacing.m),
        Wrap(
          spacing: spacing.s,
          runSpacing: spacing.s,
          children: [
            AxiButton.outline(
              busy: busy,
              onPressed: idle.account == null || busy ? null : _pickPublicKey,
              child: Text(
                trustedKey == null
                    ? context.l10n.contactEmailEncryptionAddPublicKey
                    : context.l10n.contactEmailEncryptionReplacePublicKey,
              ),
            ),
            if (trustedKey != null)
              AxiButton.destructive(
                busy: busy,
                onPressed: busy ? null : () => _removePublicKey(context),
                child: Text(context.l10n.contactEmailEncryptionRemovePublicKey),
              ),
          ],
        ),
        if (_pickerFailed || widget.failure != null) ...[
          SizedBox(height: spacing.s),
          if (_selectedFile case final file?)
            Text(p.basename(file.path), style: context.textTheme.small),
          Semantics(
            liveRegion: true,
            child: Text(
              _pickerFailed
                  ? context.l10n.contactEmailEncryptionImportFailed
                  : _ContactDetailsSheetState.failureMessage(
                      context,
                      widget.failure!,
                    ),
              style: context.textTheme.small,
            ),
          ),
          if (!_pickerFailed &&
              _selectedFile != null &&
              widget.failure == EmailContactKeyFailureReason.importFailed)
            AxiButton.outline(
              busy: busy,
              onPressed: busy ? null : _retryPublicKey,
              child: Text(context.l10n.commonRetry),
            ),
        ],
      ],
    );
  }
}

class _ContactEmailEncryptionKeyDetails extends StatelessWidget {
  const _ContactEmailEncryptionKeyDetails({required this.keyData});

  final EmailTrustedContactKey keyData;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.contactEmailEncryptionFingerprint(keyData.fingerprint),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.muted,
        ),
      ],
    );
  }
}

class _ContactDetailRow extends StatelessWidget {
  const _ContactDetailRow({
    required this.contact,
    required this.icon,
    required this.label,
    required this.value,
    required this.disabled,
    this.kind,
    this.field,
  });

  final ContactDirectoryEntry contact;
  final IconData icon;
  final String label;
  final String value;
  final bool disabled;
  final ContactDetailFieldKind? kind;
  final ContactDetailFieldEntry? field;

  Future<void> _editField(BuildContext context) async {
    final currentKind = field?.kind ?? kind;
    if (currentKind == null) {
      return;
    }
    await _showContactDetailFieldDialog(
      context: context,
      kind: currentKind,
      initialValue: field?.value,
      onSave: (value) async {
        if (!context.mounted) return false;
        return context.read<ContactsCubit>().saveContactDetailField(
          contact: contact,
          field: field,
          kind: currentKind,
          value: value,
        );
      },
    );
  }

  Future<void> _removeField(BuildContext context) async {
    final currentField = field;
    if (currentField == null) {
      return;
    }
    await context.read<ContactsCubit>().removeContactDetailField(
      contact: contact,
      field: currentField,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentField = field;
    final editable = currentField != null || kind != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: context.spacing.xxs),
          child: Icon(
            icon,
            size: context.sizing.menuItemIconSize,
            color: context.colorScheme.mutedForeground,
          ),
        ),
        SizedBox(width: context.spacing.s),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.muted,
              ),
              SizedBox(height: context.spacing.xxs),
              Text(
                value,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.small,
              ),
            ],
          ),
        ),
        if (editable) ...[
          SizedBox(width: context.spacing.xs),
          AxiIconButton.ghost(
            iconData: currentField == null
                ? LucideIcons.plus
                : LucideIcons.pencil,
            semanticLabel: currentField == null
                ? '${context.l10n.commonAdd}: $label'
                : '${context.l10n.chatActionEdit}: $label',
            tooltip: currentField == null
                ? context.l10n.commonAdd
                : context.l10n.chatActionEdit,
            disabledReason: context.contactOfflineReason,
            onPressed: disabled || !context.canEditSynced
                ? null
                : () => _editField(context),
          ),
          if (currentField != null)
            AxiIconButton.ghost(
              iconData: LucideIcons.trash,
              semanticLabel: '${context.l10n.commonRemove}: $label',
              tooltip: context.l10n.commonRemove,
              disabledReason: context.contactOfflineReason,
              onPressed: disabled || !context.canEditSynced
                  ? null
                  : () => _removeField(context),
            ),
        ],
      ],
    );
  }
}

class _ContactFavoriteIndicator extends StatelessWidget {
  const _ContactFavoriteIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
      child: Semantics(
        label: context.l10n.commonFavorite,
        child: Icon(
          LucideIcons.star,
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.primary,
        ),
      ),
    );
  }
}

class _ContactBlockedIndicator extends StatelessWidget {
  const _ContactBlockedIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
      child: AxiTooltip(
        builder: (context) => Text(context.l10n.blocklistBlockedStatus),
        child: Icon(
          LucideIcons.userX,
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.destructive,
        ),
      ),
    );
  }
}

class _ContactFolderRuleIndicator extends StatelessWidget {
  const _ContactFolderRuleIndicator({required this.collection});

  final SystemMessageCollection collection;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(end: context.spacing.xs),
      child: Semantics(
        label: collection.label(context.l10n),
        child: Icon(
          _contactFolderRuleIcon(collection),
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.mutedForeground,
        ),
      ),
    );
  }
}

class _ContactStatusRow extends StatelessWidget {
  const _ContactStatusRow({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: context.sizing.menuItemIconSize,
          color: destructive
              ? context.colorScheme.destructive
              : context.colorScheme.mutedForeground,
        ),
        SizedBox(width: context.spacing.s),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.muted,
          ),
        ),
      ],
    );
  }
}

class _ContactRuleButtonLabel extends StatelessWidget {
  const _ContactRuleButtonLabel({required this.contact});

  final ContactDirectoryEntry contact;

  @override
  Widget build(BuildContext context) {
    return Text(
      _contactFolderRuleActionLabel(context.l10n, contact),
      textAlign: TextAlign.start,
    );
  }
}

class _ContactDetailsActions extends StatelessWidget {
  const _ContactDetailsActions({
    required this.contact,
    required this.emailEnabled,
    required this.group,
  });

  final ContactDirectoryEntry contact;
  final bool emailEnabled;
  final _ContactDetailsActionGroup group;

  Future<void> _removeContact(BuildContext context) async {
    final l10n = context.l10n;
    final confirmed = await confirm(
      context,
      text: l10n.contactsRemoveContactConfirm(contact.address),
      confirmLabel: l10n.contactsRemoveContactLabel,
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    await context.read<ContactsCubit>().removeContact(contact);
  }

  Future<void> _renameContact(BuildContext context) async {
    await showContactRenameDialog(
      context: context,
      initialValue: contact.displayName,
      offlineReason: (context) => context.contactOfflineReason,
      onSave: (value) async {
        if (!context.mounted) return false;
        return context.read<ContactsCubit>().renameContact(
          contact: contact,
          displayName: value,
        );
      },
    );
  }

  Future<void> _blockContact(BuildContext context) =>
      showBlocklistAddSheet(context, address: contact.address);

  Future<void> _manageContactBlocks(BuildContext context) async {
    final locate = context.read;
    final epoch = locate<BlocklistCubit>().sessionEpoch;
    final principal = locate<BlocklistCubit>().principalJid;
    final action = await showFadeScaleDialog<Future<void> Function()>(
      context: context,
      builder: (dialogContext) => BlocBuilder<BlocklistCubit, BlocklistState>(
        bloc: locate<BlocklistCubit>(),
        builder: (_, state) {
          final busy =
              state is BlocklistLoading ||
              epoch != locate<BlocklistCubit>().sessionEpoch;
          final entries = _contactBlockEntries(
            contact: contact,
            entries: state.items ?? const [],
            principalJid: principal,
          );
          final domainBlock = entries
              .where((entry) => entry.isXmppDomainBlock)
              .firstOrNull;
          return AxiDialog(
            title: Text(dialogContext.l10n.blocklistManage),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AxiListButton(
                    onPressed: busy
                        ? null
                        : () => Navigator.of(
                            dialogContext,
                          ).pop(() => _blockContact(context)),
                    child: Text(dialogContext.l10n.blocklistBlock),
                  ),
                  for (final group in groupBlocklistEntries(
                    entries,
                    principalJid: principal,
                  ))
                    if (!group.hasXmpp ||
                        domainBlock == null ||
                        group.hasEmail ||
                        identical(domainBlock, group.entries.first))
                      for (final entry in group.entries.take(1))
                        AxiListButton(
                          onPressed:
                              !busy &&
                                  entry.canUnblock &&
                                  !entry.isXmppDomainBlock
                              ? () => Navigator.of(dialogContext).pop(
                                  () => _unblockContact(context, entry, epoch),
                                )
                              : null,
                          disabledReason: entry.isXmppDomainBlock
                              ? entry.chatManagementReason(dialogContext.l10n)
                              : entry.canUnblock
                              ? null
                              : dialogContext
                                    .l10n
                                    .conversationAccountUnavailable,
                          child: Text(
                            [
                              entry.isXmppDomainBlock
                                  ? dialogContext.l10n.blocklistBlockedStatus
                                  : dialogContext.l10n.blocklistUnblock,
                              if (!group.hasEmail || !group.hasXmpp)
                                entry.transport.menuLabel(dialogContext.l10n),
                              entry.accountJid ??
                                  dialogContext.l10n.chatsAllAccounts,
                              if (entry.isXmppDomainBlock ||
                                  (entry.isXmpp &&
                                      addressResourcePart(entry.address) !=
                                          null))
                                entry.address,
                            ].join(' · '),
                          ),
                        ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (context.mounted && epoch == locate<BlocklistCubit>().sessionEpoch) {
      await action?.call();
    }
  }

  Future<void> _unblockContact(
    BuildContext context,
    BlocklistEntry entry,
    int epoch,
  ) async {
    if (entry.isEmail &&
        entry.accountJid == null &&
        await confirm(
              context,
              title: context.l10n.blocklistUnblock,
              message: context.l10n.emailBlockAllAccountsDescription,
              confirmLabel: context.l10n.blocklistUnblock,
            ) !=
            true) {
      return;
    }
    if (context.mounted &&
        epoch == context.read<BlocklistCubit>().sessionEpoch) {
      await context.read<BlocklistCubit>().unblock(entry: entry);
    }
  }

  Future<void> _showFolderRule(BuildContext context) async {
    await showContactFolderRuleSheet(context, contact: contact);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final addressKey = contactDirectoryAddressKey(contact.address);
    final contactsState = context.watch<ContactsCubit>().state;
    final isUpdatingContact = contactsState.isContactAddressLoading(addressKey);
    final blocklistState = context.watch<BlocklistCubit>().state;
    final cachedBlocklistItems =
        context.watch<BlocklistCubit>()[BlocklistCubit.blocklistItemsCacheKey]
            as List<BlocklistEntry>?;
    final blocklistItems =
        blocklistState.items ??
        cachedBlocklistItems ??
        const <BlocklistEntry>[];
    final contactBlockEntries = _contactBlockEntries(
      contact: contact,
      entries: blocklistItems,
      principalJid: context.watch<BlocklistCubit>().principalJid,
    );
    final contactBlocked = contactBlockEntries.isNotEmpty;
    final blockOperationInFlight =
        blocklistState is BlocklistLoading &&
        blocklistState.operation.matches(address: contact.address);
    final isRemoving = contactsState.isContactActionLoading(
      action: ContactActionType.removeContact,
      address: addressKey,
    );
    final disabled = isRemoving || isUpdatingContact || blockOperationInFlight;
    final directUnblock = switch (contactBlockEntries) {
      [final entry] when !contact.hasXmppRoster && entry.isGlobalEmailBlock =>
        entry,
      [final entry]
          when contact.isXmppOnly &&
              entry.isXmpp &&
              !entry.isXmppDomainBlock &&
              addressResourcePart(entry.address) == null =>
        entry,
      _ => null,
    };
    final blockUnavailable =
        directUnblock?.canUnblock == false ||
        (!contactBlocked && !contact.hasXmppRoster && !emailEnabled);
    final blockLabel = directUnblock != null
        ? l10n.blocklistUnblock
        : contactBlocked
        ? l10n.blocklistManage
        : l10n.blocklistBlock;
    final VoidCallback? blockAction;
    if (disabled || blockUnavailable || blocklistState is BlocklistLoading) {
      blockAction = null;
    } else if (directUnblock != null) {
      blockAction = () => _unblockContact(
        context,
        directUnblock,
        context.read<BlocklistCubit>().sessionEpoch,
      );
    } else if (contactBlocked) {
      blockAction = () => _manageContactBlocks(context);
    } else {
      blockAction = () => _blockContact(context);
    }
    final isRenaming =
        contactsState.isContactActionLoading(
          action: ContactActionType.rename,
          address: addressKey,
        ) ||
        contactsState.isContactActionLoading(
          action: ContactActionType.resetRename,
          address: addressKey,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (group) {
        _ContactDetailsActionGroup.messaging => [
          Wrap(
            spacing: spacing.s,
            runSpacing: spacing.s,
            children: [
              AxiButton.primary(
                onPressed:
                    disabled || normalizedAddressValue(contact.address) == null
                    ? null
                    : () => _ContactDetailsSheetAction.openChat.activate(
                        context,
                        contact,
                      ),
                leading: const Icon(LucideIcons.messageCircle),
                child: Text(l10n.contactsOpenChat),
              ),
              AxiButton.outline(
                onPressed:
                    disabled || normalizedAddressValue(contact.address) == null
                    ? null
                    : () => _ContactDetailsSheetAction.compose.activate(
                        context,
                        contact,
                      ),
                leading: const Icon(LucideIcons.squarePen),
                child: Text(l10n.draftCompose),
              ),
            ],
          ),
          if (normalizedAddressValue(contact.address) == null) ...[
            SizedBox(height: spacing.s),
            Text(
              l10n.conversationAccountUnavailable,
              style: context.textTheme.supporting,
            ),
          ],
        ],
        _ContactDetailsActionGroup.primary => [
          AxiListButton(
            loading:
                contactsState.isContactActionLoading(
                  action: ContactActionType.favorite,
                  address: addressKey,
                ) ||
                contactsState.isContactActionLoading(
                  action: ContactActionType.unfavorite,
                  address: addressKey,
                ),
            disabledReason: context.contactOfflineReason,
            onPressed: disabled || !context.canEditSynced
                ? null
                : () => context.read<ContactsCubit>().setFavorited(
                    contact: contact,
                    favorited: !contact.favorited,
                  ),
            leading: Icon(
              contact.favorited ? LucideIcons.starOff : LucideIcons.star,
            ),
            child: Text(
              contact.favorited ? l10n.commonUnfavorite : l10n.commonFavorite,
            ),
          ),
          AxiListButton(
            loading: isRenaming,
            disabledReason: context.contactOfflineReason,
            onPressed: disabled || !context.canEditSynced
                ? null
                : () => _renameContact(context),
            leading: const Icon(LucideIcons.pencil),
            trailing: const Icon(LucideIcons.chevronRight),
            child: Text(l10n.commonRename),
          ),
          AxiListButton(
            disabledReason: context.contactOfflineReason,
            onPressed: disabled || !context.canEditSynced
                ? null
                : () => _showFolderRule(context),
            leading: const Icon(LucideIcons.folder),
            trailing: const Icon(LucideIcons.chevronRight),
            child: _ContactRuleButtonLabel(contact: contact),
          ),
        ],

        _ContactDetailsActionGroup.destructive => [
          if (contact.hasXmppRoster || contact.hasEmailContact)
            AxiListButton(
              variant: contactBlocked
                  ? AxiButtonVariant.ghost
                  : AxiButtonVariant.destructiveGhost,
              loading: blockOperationInFlight,
              disabledReason: blockUnavailable
                  ? l10n.conversationAccountUnavailable
                  : null,
              onPressed: blockAction,
              leading: Icon(
                contactBlocked ? LucideIcons.userCheck : LucideIcons.userX,
              ),
              child: Text(blockLabel),
            ),
          if (contact.hasPrivateContact ||
              contact.hasXmppRoster ||
              contact.hasEmailContact)
            AxiListButton.destructiveGhost(
              loading: isRemoving,
              disabledReason: context.contactOfflineReason,
              onPressed: disabled || !context.canEditSynced
                  ? null
                  : () => _removeContact(context),
              leading: const Icon(LucideIcons.userMinus),
              child: Text(l10n.contactsRemoveContactLabel),
            ),
        ],
      },
    );
  }
}

enum _ContactDetailsActionGroup { messaging, primary, destructive }

bool _contactDestructiveActionsEnabled(ContactDirectoryEntry contact) {
  return contact.hasPrivateContact ||
      contact.hasXmppRoster ||
      contact.hasEmailContact;
}

String _contactFailureMessage(
  BuildContext context,
  ContactFailureReason reason, {
  String? savedRosterName,
}) {
  final l10n = context.l10n;
  return switch (reason) {
    ContactFailureReason.invalidAddress => l10n.blocklistInvalidJid,
    ContactFailureReason.room => l10n.contactsRoomNotAllowed,
    ContactFailureReason.rosterUnavailable =>
      l10n.conversationAccountUnavailable,
    ContactFailureReason.alreadyInRoster => l10n.senderSaved,
    ContactFailureReason.rosterNameMismatch =>
      savedRosterName == null || savedRosterName.isEmpty
          ? l10n.contactsRosterNameMissing
          : l10n.contactsRosterNameMismatch(savedRosterName),
    ContactFailureReason.rosterAddIncomplete =>
      l10n.contactsRosterAddIncomplete,
    ContactFailureReason.unavailable => l10n.contactsEmailUnavailableLabel,
    ContactFailureReason.addFailed ||
    ContactFailureReason.removeFailed ||
    ContactFailureReason.updateFailed => l10n.authGenericError,
  };
}

class _ContactDetailFieldDialog extends StatefulWidget {
  const _ContactDetailFieldDialog({
    required this.kind,
    required this.onSave,
    this.initialValue,
  });

  final ContactDetailFieldKind kind;
  final String? initialValue;
  final Future<bool> Function(String value) onSave;

  @override
  State<_ContactDetailFieldDialog> createState() =>
      _ContactDetailFieldDialogState();
}

class _ContactDetailFieldDialogState extends State<_ContactDetailFieldDialog> {
  late final TextEditingController _controller;
  var _canSubmit = false;
  Future<bool>? _save;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _controller.addListener(_handleChanged);
    _canSubmit = widget.initialValue?.trim().isNotEmpty == true;
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_handleChanged)
      ..dispose();
    super.dispose();
  }

  void _handleChanged() {
    final canSubmit = _controller.text.trim().isNotEmpty;
    if (canSubmit == _canSubmit) {
      return;
    }
    setState(() {
      _canSubmit = canSubmit;
    });
  }

  Future<void> _submit() async {
    if (context.explainDisabledEdit(context.contactOfflineReason) ||
        !_canSubmit ||
        _save != null) {
      return;
    }
    final save = widget.onSave(_controller.text.trim());
    setState(() {
      _save = save;
      _failed = false;
    });
    try {
      final success = await save;
      if (!mounted) return;
      if (success && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      } else if (!success) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _save = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiInputDialog(
      primaryButtonWidth: AxiButtonWidth.expand,
      disabledReason: context.contactOfflineReason,
      title: Text(_contactDetailFieldLabel(l10n, widget.kind)),
      canPop: _save == null,
      loading: _save != null,
      callback: _canSubmit && _save == null ? _submit : null,
      callbackText: l10n.commonSave,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.spacing.s,
        children: [
          AxiTextFormField(
            controller: _controller,
            autofocus: false,
            readOnly: _save != null,
            semanticsLabel: _contactDetailFieldLabel(l10n, widget.kind),
            keyboardType: widget.kind == ContactDetailFieldKind.phone
                ? TextInputType.phone
                : TextInputType.multiline,
            minLines: widget.kind == ContactDetailFieldKind.address ? 2 : null,
            maxLines: widget.kind == ContactDetailFieldKind.address ? 4 : 1,
            textInputAction: widget.kind == ContactDetailFieldKind.address
                ? TextInputAction.newline
                : TextInputAction.done,

            onSubmitted: _save != null
                ? null
                : (_) {
                    if (widget.kind != ContactDetailFieldKind.address) {
                      _submit();
                    }
                  },
          ),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.authGenericError,
                style: context.textTheme.small,
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _showContactDetailFieldDialog({
  required BuildContext context,
  required ContactDetailFieldKind kind,
  required Future<bool> Function(String value) onSave,
  String? initialValue,
}) {
  return showFadeScaleDialog<void>(
    context: context,
    builder: (context) => _ContactDetailFieldDialog(
      kind: kind,
      initialValue: initialValue,
      onSave: onSave,
    ),
  );
}

List<String> _contactSecondaryValues(
  ContactDirectoryEntry contact,
  AppLocalizations l10n,
) {
  return <String>[
    if (contact.displayName != contact.address) contact.address,
    if (contact.isEmailOnly) l10n.contactsEmailContactLabel,
  ];
}

List<Widget>? _contactTileIndicators(
  ContactDirectoryEntry contact, {
  required bool blocked,
}) {
  final systemCollection = contact.folderCollectionId == null
      ? null
      : SystemMessageCollection.fromId(contact.folderCollectionId!);
  final indicators = <Widget>[
    if (blocked) const _ContactBlockedIndicator(),
    if (contact.favorited &&
        systemCollection != SystemMessageCollection.important)
      const _ContactFavoriteIndicator(),
    if (systemCollection != null)
      _ContactFolderRuleIndicator(collection: systemCollection),
  ];
  return indicators.isEmpty ? null : indicators;
}

List<BlocklistEntry> _contactBlockEntries({
  required ContactDirectoryEntry contact,
  required Iterable<BlocklistEntry> entries,
  required String? principalJid,
}) {
  return blocklistEntriesForAddress(
    address: contact.address,
    entries: entries,
    principalJid: principalJid,
    includeXmppDomain: contact.hasXmppRoster,
  );
}

IconData _contactFolderRuleIcon(SystemMessageCollection collection) {
  return switch (collection) {
    SystemMessageCollection.important => LucideIcons.star,
    SystemMessageCollection.receipts => LucideIcons.receiptText,
    SystemMessageCollection.marketing => LucideIcons.megaphone,
    SystemMessageCollection.newsletters => LucideIcons.newspaper,
  };
}

bool _emailComposeEnabled({
  required ContactDirectoryEntry contact,
  required bool emailEnabled,
}) => emailEnabled && normalizedAddressValue(contact.address) != null;

bool _emailContactKeyManagementEnabled({
  required ContactDirectoryEntry contact,
  required bool emailEnabled,
  required bool emailContactKeysAvailable,
}) =>
    emailContactKeysAvailable &&
    !contact.isXmppOnly &&
    _emailComposeEnabled(contact: contact, emailEnabled: emailEnabled);

List<({IconData icon, String label})> _contactSourceItems(
  AppLocalizations l10n,
  ContactDirectoryEntry contact,
) {
  return <({IconData icon, String label})>[
    if (contact.hasXmppRoster)
      (icon: LucideIcons.messagesSquare, label: l10n.contactsChatContactLabel),
    if (contact.hasEmailContact)
      (icon: LucideIcons.mail, label: l10n.contactsEmailContactLabel),
  ];
}

List<
  ({
    IconData icon,
    String label,
    String value,
    ContactDetailFieldKind? kind,
    ContactDetailFieldEntry? field,
  })
>
_contactDetailRows(
  AppLocalizations l10n,
  ContactDirectoryEntry contact, {
  required bool emailEnabled,
}) {
  final folderCollectionId = _trimmedContactDetail(contact.folderCollectionId);
  final folderCollectionLabel = folderCollectionId == null
      ? null
      : SystemMessageCollection.fromId(folderCollectionId)?.label(l10n) ??
            folderCollectionId;
  return <
    ({
      IconData icon,
      String label,
      String value,
      ContactDetailFieldKind? kind,
      ContactDetailFieldEntry? field,
    })
  >[
    if (folderCollectionLabel != null)
      (
        icon: LucideIcons.folder,
        label: l10n.contactsFolderRoutingDetailLabel,
        value: folderCollectionLabel,
        kind: null,
        field: null,
      ),
    if (contact.hasEmailContact && !emailEnabled)
      (
        icon: LucideIcons.mailWarning,
        label: l10n.contactsEmailLabel,
        value: l10n.contactsEmailUnavailableLabel,
        kind: null,
        field: null,
      ),
    for (final field in contact.detailFields)
      if (_contactDetailFieldSupported(field.kind))
        (
          icon: _contactDetailFieldIcon(field.kind),
          label: field.label?.trim().isNotEmpty == true
              ? field.label!
              : _contactDetailFieldLabel(l10n, field.kind),
          value: field.value,
          kind: field.kind,
          field: field,
        ),
    if (!_hasContactDetailField(contact, ContactDetailFieldKind.phone))
      (
        icon: _contactDetailFieldIcon(ContactDetailFieldKind.phone),
        label: _contactDetailFieldLabel(l10n, ContactDetailFieldKind.phone),
        value: l10n.commonAdd,
        kind: ContactDetailFieldKind.phone,
        field: null,
      ),
    if (!_hasContactDetailField(contact, ContactDetailFieldKind.address))
      (
        icon: _contactDetailFieldIcon(ContactDetailFieldKind.address),
        label: _contactDetailFieldLabel(l10n, ContactDetailFieldKind.address),
        value: l10n.commonAdd,
        kind: ContactDetailFieldKind.address,
        field: null,
      ),
  ];
}

bool _hasContactDetailField(
  ContactDirectoryEntry contact,
  ContactDetailFieldKind kind,
) {
  return contact.detailFields.any(
    (field) => field.kind == kind && field.value.trim().isNotEmpty,
  );
}

bool _contactDetailFieldSupported(ContactDetailFieldKind kind) {
  return kind == ContactDetailFieldKind.phone ||
      kind == ContactDetailFieldKind.address;
}

IconData _contactDetailFieldIcon(ContactDetailFieldKind kind) {
  return switch (kind) {
    ContactDetailFieldKind.phone => LucideIcons.phone,
    ContactDetailFieldKind.address => LucideIcons.mapPin,
    _ => LucideIcons.info,
  };
}

String _contactDetailFieldLabel(
  AppLocalizations l10n,
  ContactDetailFieldKind kind,
) {
  return switch (kind) {
    ContactDetailFieldKind.phone => l10n.contactsPhonesLabel,
    ContactDetailFieldKind.address => l10n.contactsPostalAddressesLabel,
    _ => l10n.contactsDetailsSectionTitle,
  };
}

String? _trimmedContactDetail(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

String _contactFolderRuleActionLabel(
  AppLocalizations l10n,
  ContactDirectoryEntry contact,
) {
  if (contact.hasXmppRoster && contact.hasEmailContact) {
    return l10n.contactFolderRuleMessagesAndEmailsAction;
  }
  if (contact.hasEmailContact) {
    return l10n.contactFolderRuleEmailsAction;
  }
  return l10n.contactFolderRuleMessagesAction;
}
