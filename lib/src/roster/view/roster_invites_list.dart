// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class RosterInvitesList extends StatelessWidget {
  const RosterInvitesList({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiSheetScaffold(
      header: AxiSheetHeader(
        title: Focus(
          autofocus: true,
          child: Semantics(
            header: true,
            child: Text(l10n.contactsRequestsTitle),
          ),
        ),
        onClose: () => Navigator.of(context).pop(),
      ),
      body: Padding(
        padding: EdgeInsets.all(context.spacing.m),
        child: BlocBuilder<RosterCubit, RosterState>(
          buildWhen: (previous, current) =>
              previous.visibleInvites != current.visibleInvites,
          builder: (context, state) {
            final invites = state.visibleInvites;
            if (invites == null) {
              return Center(
                child: AxiProgressIndicator(
                  semanticsLabel: l10n.accessibilityLoadingLabel,
                  color: context.colorScheme.foreground,
                ),
              );
            }
            return _RosterInvitesBody(invites: invites);
          },
        ),
      ),
    );
  }
}

class _RosterInvitesBody extends StatefulWidget {
  const _RosterInvitesBody({required this.invites});

  final List<Invite> invites;

  @override
  State<_RosterInvitesBody> createState() => _RosterInvitesBodyState();
}

class _RosterInvitesBodyState extends State<_RosterInvitesBody> {
  final _scroll = ScrollController();
  final _focus = AxiCollectionFocusController();

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final invites = widget.invites;
    final indexes = <Key, int>{
      for (var index = 0; index < invites.length; index++)
        ValueKey(invites[index].key): index,
    };
    return AxiCollectionFocus(
      controller: _focus,
      revealItem: (key) => revealAxiCollectionItem(
        context: context,
        itemKey: key,
        collectionController: _focus,
        scrollController: _scroll,
      ),
      itemKeys: <Object>[
        for (final invite in invites)
          for (final action in _RequestControl.values) (invite.key, action),
      ],
      child: invites.isEmpty
          ? Semantics(
              liveRegion: true,
              child: Text(
                l10n.rosterInvitesEmpty,
                style: context.textTheme.muted,
              ),
            )
          : ListView.builder(
              controller: _scroll,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: invites.length,
              findChildIndexCallback: (key) => indexes[key],
              itemBuilder: (context, index) {
                final invite = invites[index];
                return Padding(
                  key: ValueKey(invite.key),
                  padding: EdgeInsets.only(bottom: context.spacing.s),
                  child: _RosterInviteRow(invite: invite),
                );
              },
            ),
    );
  }
}

enum _RequestControl { accept, reject, menu }

class _RosterInviteRow extends StatefulWidget {
  const _RosterInviteRow({required this.invite});

  final Invite invite;

  @override
  State<_RosterInviteRow> createState() => _RosterInviteRowState();
}

class _RosterInviteRowState extends State<_RosterInviteRow> {
  final AxiPopoverController _menuController = AxiPopoverController();

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locate = context.read;
    return BlocBuilder<RosterCubit, RosterState>(
      builder: (context, state) {
        final invite = widget.invite;
        final disabled = state.isRosterJidLoading(
          invite.jid,
          accountJid: invite.accountJid,
        );
        final offlineReason = context.rosterContactOfflineReason(
          invite.accountJid,
        );
        final isPrincipal = context.select<ProfileCubit, bool>(
          (cubit) => cubit.state.jid == invite.accountJid,
        );
        final actionState = state.actionState;
        return AxiModalSurface(
          padding: EdgeInsets.all(context.spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ExcludeSemantics(
                    child: AxiAvatar(
                      avatar: AvatarPresentation.avatar(
                        label: invite.jid,
                        colorSeed: invite.jid,
                        loading: false,
                      ),
                    ),
                  ),
                  SizedBox(width: context.spacing.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AccountTileHeading(
                          accountJid: isPrincipal ? null : invite.accountJid,
                          accountTooltipTrigger: TooltipTriggerMode.tap,
                          title: Text(
                            invite.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.small,
                          ),
                        ),
                        Text(invite.jid, style: context.textTheme.muted),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: context.spacing.s),
              Wrap(
                spacing: context.spacing.s,
                runSpacing: context.spacing.s,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AxiCollectionItem(
                    itemKey: (invite.key, _RequestControl.accept),
                    builder: (context, focusNode) => AxiButton.secondary(
                      key: ValueKey((invite.key, 'accept')),
                      size: AxiButtonSize.toolbar,
                      focusNode: focusNode,
                      skipTraversal: true,
                      semanticLabel: l10n.rosterAcceptRequestLabel(invite.jid),
                      loading: state.isRosterActionLoading(
                        RosterActionLoading(
                          action: RosterActionType.accept,
                          jid: invite.jid,
                          accountJid: invite.accountJid,
                        ),
                      ),
                      disabledReason: offlineReason,
                      onPressed: disabled || offlineReason != null
                          ? null
                          : () => context.read<RosterCubit>().decideInvite(
                              invite,
                              accept: true,
                            ),
                      child: Text(l10n.rosterAcceptRequest),
                    ),
                  ),
                  AxiCollectionItem(
                    itemKey: (invite.key, _RequestControl.reject),
                    builder: (context, focusNode) => AxiButton.outline(
                      key: ValueKey((invite.key, 'reject')),
                      size: AxiButtonSize.toolbar,
                      focusNode: focusNode,
                      skipTraversal: true,
                      semanticLabel: l10n.rosterRejectRequestLabel(invite.jid),
                      loading: state.isRosterActionLoading(
                        RosterActionLoading(
                          action: RosterActionType.reject,
                          jid: invite.jid,
                          accountJid: invite.accountJid,
                        ),
                      ),
                      disabledReason: offlineReason,
                      onPressed: disabled || offlineReason != null
                          ? null
                          : () async {
                              if (await confirm(
                                        context,
                                        text: l10n.rosterRejectInviteConfirm(
                                          invite.jid,
                                        ),
                                        confirmLabel: l10n.rosterRejectRequest,
                                      ) ==
                                      true &&
                                  context.mounted) {
                                await context.read<RosterCubit>().decideInvite(
                                  invite,
                                  accept: false,
                                );
                              }
                            },
                      child: Text(l10n.rosterRejectRequest),
                    ),
                  ),
                  AxiContextMenu(
                    controller: _menuController,
                    items: [
                      BlocProvider.value(
                        value: locate<BlocklistCubit>(),
                        child: _RosterInviteBlockAction(invite: invite),
                      ),
                      if (isPrincipal)
                        BlocProvider.value(
                          value: locate<BlocklistCubit>(),
                          child: _RosterInviteBlockAction(
                            invite: invite,
                            reportReason: SpamReportReason.spam,
                          ),
                        ),
                    ],
                    child: AxiCollectionItem(
                      itemKey: (invite.key, _RequestControl.menu),
                      builder: (context, focusNode) => AxiIconButton.ghost(
                        focusNode: focusNode,
                        skipTraversal: true,
                        semanticLabel: l10n.commonMoreOptions,
                        tooltip: l10n.commonMoreOptions,
                        iconData: LucideIcons.ellipsis,
                        onPressed: _menuController.toggle,
                      ),
                    ),
                  ),
                ],
              ),
              if (actionState is RosterActionFailure &&
                  actionState.jid == invite.jid &&
                  actionState.accountJid == invite.accountJid) ...[
                SizedBox(height: context.spacing.s),
                Semantics(
                  liveRegion: true,
                  child: Text(switch (actionState.reason) {
                    RosterFailureReason.invalidJid => l10n.jidInputInvalid,
                    RosterFailureReason.rejectFailed =>
                      l10n.rosterRejectionUnconfirmed,
                    _ => l10n.authGenericError,
                  }, style: context.textTheme.muted),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RosterInviteBlockAction extends StatelessWidget {
  const _RosterInviteBlockAction({required this.invite, this.reportReason});

  final Invite invite;
  final SpamReportReason? reportReason;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<BlocklistCubit, BlocklistState, bool>(
      selector: (state) => state is BlocklistLoading,
      builder: (context, busy) {
        final offlineReason = context.rosterContactOfflineReason(
          invite.accountJid,
        );
        return AxiMenuItem(
          action: AxiMenuAction(
            key: (invite.key, reportReason),
            label: reportReason == null
                ? context.l10n.blocklistBlock
                : context.l10n.chatReportSpam,
            destructive: true,
            disabledReason: offlineReason,
            onPressed: busy || offlineReason != null
                ? null
                : () => context.read<BlocklistCubit>().blockRosterPeer(
                    accountJid: invite.accountJid,
                    peerJid: invite.jid,
                    reportReason: reportReason,
                  ),
            leading: Icon(
              reportReason == null ? LucideIcons.userX : LucideIcons.flag,
              color: context.colorScheme.destructive,
            ),
          ),
        );
      },
    );
  }
}
