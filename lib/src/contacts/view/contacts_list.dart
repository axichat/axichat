// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/blocklist/view/blocklist_button.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chats/view/contact_rename_dialog.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/contacts/bloc/contacts_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/email/bloc/email_contact_key_cubit.dart';
import 'package:axichat/src/email/bloc/email_contact_import_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/view/email_contact_import_tile.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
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
        ? _LinkedRosterContactDetails(contact: contact)
        : _ContactDetailsSheet(
            contact: contact,
            emailContactKeysAvailable: emailService != null,
          ),
  );
  final action = await showAdaptiveBottomSheet<_ContactDetailsSheetAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    surfacePadding: EdgeInsets.zero,
    showDragHandle: true,
    builder: (_) => details,
  );
  if (!context.mounted) {
    return;
  }
  switch (action) {
    case _ContactDetailsSheetAction.openChat:
      await _openDirectoryContact(context, contact);
    case _ContactDetailsSheetAction.compose:
      await _composeForContact(context, contact);
    case null:
      return;
  }
}

enum _ContactDetailsSheetAction { openChat, compose }

Future<void> _openDirectoryContact(
  BuildContext context,
  ContactDirectoryEntry contact,
) async {
  if (contact.linkedAccountJid == null) {
    await openContactConversation(context, target: contact.conversationTarget);
    return;
  }
  try {
    final chatId = await context
        .read<ContactsCubit>()
        .openLinkedRosterConversation(contact);
    if (context.mounted) await context.read<ChatsCubit>().openChat(jid: chatId);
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
  const _LinkedRosterContactDetails({required this.contact});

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
      return Padding(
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
              l10n.contactsRosterAccount(accountJid),
              style: context.textTheme.supporting,
            ),
            AxiListButton(
              leading: const Icon(LucideIcons.messagesSquare),
              onPressed: () => Navigator.of(
                context,
              ).pop(_ContactDetailsSheetAction.openChat),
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
            previous.visibleItems != current.visibleItems,
        builder: (context, state) {
          final items = state.visibleItems ?? state.items;
          if (items == null) {
            return Center(
              child: AxiProgressIndicator(
                color: context.colorScheme.foreground,
              ),
            );
          }
          return _ContactsListBody(items: items);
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
        if (!context.designMode.isRefined) const ContactsRequestsButton(),
        const ContactsImportButton(),
        const ContactsAddButton(),
      ],
    );
  }
}

class ContactsSortControl extends StatefulWidget {
  const ContactsSortControl({super.key});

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
  Widget build(
    BuildContext context,
  ) => BlocSelector<ContactsCubit, ContactsState, ContactsSortOrder>(
    selector: (state) => state.criteria.sort,
    builder: (context, sort) {
      final l10n = context.l10n;
      String label(ContactsSortOrder value) => switch (value) {
        ContactsSortOrder.alphabetical => l10n.contactsSortAlphabetical,
        ContactsSortOrder.recentlyAdded => l10n.contactsSortRecentlyAdded,
        ContactsSortOrder.recentlyMessaged => l10n.contactsSortRecentlyMessaged,
      };
      final tooltip = l10n.commonLabeledValue(l10n.commonSort, label(sort));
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
                label: label(value),
                selected: value == sort,
                trailing: value == sort ? const Icon(LucideIcons.check) : null,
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
          child: Text(label(sort)),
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
          await showAdaptiveBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            surfacePadding: EdgeInsets.zero,
            preferDialogOnMobile: !context.designMode.isRefined && count == 0,
            semanticsLabel: l10n.contactsRequestsTitle,
            builder: (context) => MultiBlocProvider(
              providers: [
                BlocProvider.value(value: locate<RosterCubit>()),
                BlocProvider.value(value: locate<ProfileCubit>()),
                BlocProvider.value(value: locate<BlocklistCubit>()),
                BlocProvider.value(value: locate<SettingsCubit>()),
              ],
              child: const RosterInvitesList(),
            ),
          );
        }

        if (context.designMode.isRefined) {
          return AxiListButton(
            key: const ValueKey('contact-requests'),
            leading: Icon(
              LucideIcons.userRoundPlus,
              size: context.sizing.menuItemIconSize,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (count != null && count > 0) ...[
                  AxiCountBadge(count: count),
                  SizedBox(width: context.spacing.s),
                ],
                Icon(
                  LucideIcons.chevronRight,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.mutedForeground,
                ),
              ],
            ),
            onPressed: onPressed,
            child: Text(l10n.contactsRequestsTitle),
          );
        }
        return AxiIconButton.outline(
          key: const ValueKey('contact-requests'),
          semanticLabel: count == null
              ? l10n.contactsRequestsTitle
              : l10n.contactsRequestsAction(count),
          tooltip: count == null
              ? l10n.contactsRequestsTitle
              : l10n.contactsRequestsAction(count),
          iconData: LucideIcons.userRoundCheck,
          onPressed: onPressed,
        );
      },
    );
  }
}

class ContactsImportButton extends StatelessWidget {
  const ContactsImportButton({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          EmailContactImportCubit(emailService: context.read<EmailService>()),
      child: const _ContactsImportButtonContent(),
    );
  }
}

class _ContactsImportButtonContent extends StatelessWidget {
  const _ContactsImportButtonContent();

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final l10n = context.l10n;
    return BlocSelector<SettingsCubit, SettingsState, bool>(
      selector: (state) => state.endpointConfig.smtpEnabled,
      builder: (context, emailEnabled) {
        if (!emailEnabled) {
          return AxiFab(
            variant: context.designMode.isRefined
                ? AxiButtonVariant.secondary
                : AxiButtonVariant.primary,
            tooltip: l10n.emailContactsImportAccountRequired,
            iconData: LucideIcons.userRoundPlus,
            text: l10n.emailContactsImportAction,
          );
        }
        return BlocSelector<
          EmailContactImportCubit,
          EmailContactImportState,
          bool
        >(
          selector: (state) => state is EmailContactImportInProgress,
          builder: (context, loading) {
            return AxiFab(
              variant: context.designMode.isRefined
                  ? AxiButtonVariant.secondary
                  : AxiButtonVariant.primary,
              disabledReason: context.contactOfflineReason,
              tooltip: l10n.emailContactsImportTitle,
              iconData: LucideIcons.userRoundPlus,
              text: l10n.emailContactsImportAction,
              onPressed: loading
                  ? null
                  : () {
                      locate<EmailContactImportCubit>().reset();
                      showFadeScaleDialog(
                        context: context,
                        builder: (dialogContext) => BlocProvider.value(
                          value: locate<EmailContactImportCubit>(),
                          child: const EmailContactImportDialog(),
                        ),
                      );
                    },
            );
          },
        );
      },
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
      label: l10n.contactsNewLabel,
      dialogBuilder: (dialogContext) {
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
  const _ContactsListBody({required this.items});

  final List<ContactDirectoryEntry> items;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return BlocSelector<ContactsCubit, ContactsState, bool>(
      selector: (state) => state.isFiltered,
      builder: (context, filtered) => ColoredBox(
        color: context.colorScheme.background,
        child: AxiCollectionListView(
          scrollStorageKey: const PageStorageKey('contacts-scroll'),
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (context.designMode.isRefined)
                Padding(
                  padding: EdgeInsets.only(
                    left: spacing.m,
                    right: spacing.m,
                    top: spacing.m,
                  ),
                  child: const ContactsRequestsButton(),
                ),
            ],
          ),
          emptyLabel: filtered
              ? context.l10n.searchNoMatches
              : context.l10n.rosterEmpty,
          empty: Align(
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
            top: spacing.m,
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
    final offlineReason = context.rosterContactOfflineReason(
      contact.linkedAccountJid,
    );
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
    return ListItemPadding(
      padding: EdgeInsets.fromLTRB(
        spacing.m,
        spacing.xs,
        spacing.m,
        spacing.xs,
      ),
      child: AxiListTile(
        key: ValueKey((contact.linkedAccountJid, address)),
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
          vertical: spacing.xxs,
        ),
        minTileHeight: context.sizing.listButtonHeight + spacing.xs,
        horizontalTitleGap: spacing.s,
        leading: HydratedAxiAvatar(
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (contact.rosterAccountJid case final account?)
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: context.spacing.s,
            overflowSpacing: context.spacing.xxs,
            children: [
              _ContactTileName(name: contact.displayName),
              Text(
                context.l10n.contactsRosterAccount(account),
                textAlign: TextAlign.end,
                style: context.textTheme.metadata,
              ),
            ],
          )
        else
          _ContactTileName(name: contact.displayName),
        if (secondaryValues.isNotEmpty)
          Text(
            secondaryValues.join(context.l10n.commonListSeparator),
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.muted.copyWith(
              color: context.colorScheme.mutedForeground,
            ),
          ),
      ],
    );
  }
}

class _ContactTileName extends StatelessWidget {
  const _ContactTileName({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: context.textTheme.small.strong.copyWith(
      color: context.colorScheme.foreground,
    ),
  );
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
  List<ConversationAccountChoice>? _rosters;
  String? _initialRosterAccount;
  String? _rosterAccount;
  Future<void>? _submission;
  ContactFailureReason? _failure;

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
        _initialRosterAccount = initial?.address;
        _rosterAccount = _initialRosterAccount;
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
      _rosterAccount = _initialRosterAccount;
      _failure = null;
    });
  }

  void _changeDeliveryMode(RecipientDeliveryMode mode) {
    final address = _recipient?.target.composeAddress;
    setState(() {
      _selectedDeliveryMode = mode;
      _recipient = null;
      _rosterAccount = _initialRosterAccount;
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
      displayName: _displayName,
      transport: transport,
      accountJid: rosterAccount,
    );
    if (!mounted) return;
    switch (result) {
      case ContactActionSuccess():
        if (ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      case ContactActionFailure(:final reason):
        setState(() => _failure = reason);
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
      (final reason?, _) => _contactFailureMessage(context, reason),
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
        callbackText: l10n.rosterAddTitle,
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
              variant: context.designMode.isRefined
                  ? AxiInputVariant.outlined
                  : AxiInputVariant.ghost,
              semanticsLabel: l10n.contactsDisplayNameLabel,
              enabled: !busy,
              textInputAction: TextInputAction.done,
              onChanged: (value) => _displayName = value,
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
                      label: l10n.contactsRosterAccount(roster.address),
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

class _ContactDetailsSheet extends StatelessWidget {
  const _ContactDetailsSheet({
    required this.contact,
    required this.emailContactKeysAvailable,
  });

  final ContactDirectoryEntry contact;
  final bool emailContactKeysAvailable;

  @override
  Widget build(BuildContext context) {
    return BlocListener<ContactsCubit, ContactsState>(
      listenWhen: (previous, current) =>
          previous.actionState != current.actionState,
      listener: (context, state) {
        final actionState = state.actionState;
        if (actionState is ContactActionSuccess &&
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
            FeedbackToast.error(message: context.l10n.chatContactRenameFailure),
          );
        }
      },
      child: BlocBuilder<ContactsCubit, ContactsState>(
        buildWhen: (previous, current) =>
            previous.items != current.items ||
            previous.actionState != current.actionState ||
            previous.loadingActions != current.loadingActions,
        builder: (context, state) {
          final spacing = context.spacing;
          final currentContact = _currentContactForSheet(state.items, contact);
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
                emailContactKeysAvailable: emailContactKeysAvailable,
              );
          final emailContactKeyState = emailContactKeyManagementEnabled
              ? context.watch<EmailContactKeyCubit>().state
              : null;
          return PopScope(
            canPop: emailContactKeyState?.isBusy != true,
            child: AxiSheetScaffold.sections(
              header: AxiSheetHeader(
                title: Text(context.l10n.contactsDetailsSectionTitle),
                onClose: emailContactKeyState?.isBusy == true
                    ? null
                    : () => Navigator.of(context).maybePop(),
              ),
              sections: [
                AxiSheetSection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ContactSummaryCard(
                        contact: currentContact,
                        blocked: contactBlocked,
                      ),
                      if (context.designMode.isRefined) ...[
                        SizedBox(height: spacing.m),
                        _ContactDetailsActions(
                          contact: currentContact,
                          emailEnabled: emailEnabled,
                          group: _ContactDetailsActionGroup.messaging,
                        ),
                      ],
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
                    child: _ContactEmailEncryptionSection(
                      contact: currentContact,
                      initialIdle: emailContactKeyState is EmailContactKeyIdle
                          ? emailContactKeyState
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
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

class _ContactEmailEncryptionSection extends StatefulWidget {
  const _ContactEmailEncryptionSection({
    required this.contact,
    required this.initialIdle,
  });

  final ContactDirectoryEntry contact;
  final EmailContactKeyIdle? initialIdle;

  @override
  State<_ContactEmailEncryptionSection> createState() =>
      _ContactEmailEncryptionSectionState();
}

class _ContactEmailEncryptionSectionState
    extends State<_ContactEmailEncryptionSection> {
  late EmailContactKeyIdle _idle;
  EmailContactKeyFailureReason? _failure;

  @override
  void initState() {
    super.initState();
    _idle = widget.initialIdle ?? const EmailContactKeyIdle();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<EmailContactKeyCubit, EmailContactKeyState>(
      listener: _handleState,
      builder: (context, state) {
        return AxiModalSurface(
          key: ValueKey('contact-email-encryption-${widget.contact.address}'),
          borderColor: context.borderSide.color,
          padding: EdgeInsets.all(context.spacing.m),
          child: _ContactEmailEncryptionContent(
            contact: widget.contact,
            state: state,
            idle: state is EmailContactKeyIdle ? state : _idle,
            failure: _failure,
          ),
        );
      },
    );
  }

  Future<void> _handleState(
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
                  : _ContactEmailEncryptionSectionState.failureMessage(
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
      textAlign: context.designMode.isRefined
          ? TextAlign.start
          : TextAlign.center,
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

  Future<void> _openChat(BuildContext context) async {
    await Navigator.of(context).maybePop(_ContactDetailsSheetAction.openChat);
  }

  Future<void> _compose(BuildContext context) async {
    await Navigator.of(context).maybePop(_ContactDetailsSheetAction.compose);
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
                    : () => _openChat(context),
                leading: const Icon(LucideIcons.messageCircle),
                child: Text(l10n.contactsOpenChat),
              ),
              AxiButton.outline(
                onPressed:
                    disabled || normalizedAddressValue(contact.address) == null
                    ? null
                    : () => _compose(context),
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
        _ContactDetailsActionGroup.primary when context.designMode.isRefined =>
          [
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
        _ContactDetailsActionGroup.primary => [
          AxiButton.outline(
            widthBehavior: AxiButtonWidth.expand,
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
          SizedBox(height: spacing.s),
          AxiButton.outline(
            widthBehavior: AxiButtonWidth.expand,
            loading: isRenaming,
            disabledReason: context.contactOfflineReason,
            onPressed: disabled || !context.canEditSynced
                ? null
                : () => _renameContact(context),
            leading: const Icon(LucideIcons.pencil),
            child: Text(l10n.commonRename),
          ),
          SizedBox(height: spacing.s),
          AxiButton.outline(
            widthBehavior: AxiButtonWidth.expand,
            disabledReason: context.contactOfflineReason,
            onPressed: disabled || !context.canEditSynced
                ? null
                : () => _showFolderRule(context),
            leading: const Icon(LucideIcons.folder),
            child: _ContactRuleButtonLabel(contact: contact),
          ),
          if (normalizedAddressValue(contact.address) != null) ...[
            SizedBox(height: spacing.s),
            AxiButton.outline(
              widthBehavior: AxiButtonWidth.expand,
              onPressed: disabled ? null : () => _openChat(context),
              child: Text(l10n.commonOpen),
            ),
          ],
          if (normalizedAddressValue(contact.address) != null) ...[
            SizedBox(height: spacing.s),
            AxiButton.outline(
              widthBehavior: AxiButtonWidth.expand,
              onPressed: disabled ? null : () => _compose(context),
              child: Text(l10n.draftCompose),
            ),
          ],
        ],
        _ContactDetailsActionGroup.destructive
            when context.designMode.isRefined =>
          [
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
        _ContactDetailsActionGroup.destructive => [
          if (contact.hasXmppRoster || contact.hasEmailContact)
            AxiButton.destructive(
              widthBehavior: AxiButtonWidth.expand,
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
          if ((contact.hasXmppRoster || contact.hasEmailContact) &&
              (contact.hasPrivateContact ||
                  contact.hasXmppRoster ||
                  contact.hasEmailContact))
            SizedBox(height: spacing.s),
          if (contact.hasPrivateContact ||
              contact.hasXmppRoster ||
              contact.hasEmailContact)
            AxiButton.destructive(
              widthBehavior: AxiButtonWidth.expand,
              loading: isRemoving,
              disabledReason: context.contactOfflineReason,
              onPressed: disabled || !context.canEditSynced
                  ? null
                  : () => _removeContact(context),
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
  ContactFailureReason reason,
) {
  final l10n = context.l10n;
  return switch (reason) {
    ContactFailureReason.invalidAddress => l10n.blocklistInvalidJid,
    ContactFailureReason.room => l10n.contactsRoomNotAllowed,
    ContactFailureReason.rosterUnavailable =>
      l10n.conversationAccountUnavailable,
    ContactFailureReason.alreadyInRoster => l10n.senderSaved,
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
            placeholder: Text(_contactDetailFieldLabel(l10n, widget.kind)),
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

ContactDirectoryEntry _currentContactForSheet(
  List<ContactDirectoryEntry>? items,
  ContactDirectoryEntry fallback,
) {
  final addressKey = contactDirectoryAddressKey(fallback.address);
  for (final item in items ?? const <ContactDirectoryEntry>[]) {
    if (item.linkedAccountJid == fallback.linkedAccountJid &&
        contactDirectoryAddressKey(item.address) == addressKey) {
      return item;
    }
  }
  return fallback;
}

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
