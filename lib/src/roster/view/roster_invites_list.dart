// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/blocklist/view/block_menu_item.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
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
          buildWhen: (previous, current) => previous.invites != current.invites,
          builder: (context, state) {
            final invites = state.invites;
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

class _RosterInvitesBody extends StatelessWidget {
  const _RosterInvitesBody({required this.invites});

  final List<Invite> invites;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiCollectionFocus(
      itemKeys: <Object>[
        for (final invite in invites)
          for (final action in _RequestControl.values) (invite.jid, action),
      ],
      child: invites.isEmpty
          ? Semantics(
              liveRegion: true,
              child: Text(
                l10n.rosterInvitesEmpty,
                style: context.textTheme.muted,
              ),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final invite in invites)
                    Padding(
                      key: ValueKey(invite.jid),
                      padding: EdgeInsets.only(bottom: context.spacing.s),
                      child: _RosterInviteRow(invite: invite),
                    ),
                ],
              ),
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
        final disabled = state.isRosterJidLoading(invite.jid);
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
                        Text(invite.title, style: context.textTheme.small),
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
                    itemKey: (invite.jid, _RequestControl.accept),
                    builder: (context, focusNode) => AxiButton.secondary(
                      key: ValueKey((invite.jid, 'accept')),
                      size: AxiButtonSize.toolbar,
                      focusNode: focusNode,
                      skipTraversal: true,
                      semanticLabel: l10n.rosterAcceptRequestLabel(invite.jid),
                      loading: state.isRosterActionLoading(
                        RosterActionLoading(
                          action: RosterActionType.add,
                          jid: invite.jid,
                        ),
                      ),
                      disabledReason: context.contactOfflineReason,
                      onPressed: disabled || !context.canEditSynced
                          ? null
                          : () => context.read<RosterCubit>().addContact(
                              jid: invite.jid,
                              title: invite.title,
                            ),
                      child: Text(l10n.rosterAcceptRequest),
                    ),
                  ),
                  AxiCollectionItem(
                    itemKey: (invite.jid, _RequestControl.reject),
                    builder: (context, focusNode) => AxiButton.outline(
                      key: ValueKey((invite.jid, 'reject')),
                      size: AxiButtonSize.toolbar,
                      focusNode: focusNode,
                      skipTraversal: true,
                      semanticLabel: l10n.rosterRejectRequestLabel(invite.jid),
                      loading: state.isRosterActionLoading(
                        RosterActionLoading(
                          action: RosterActionType.reject,
                          jid: invite.jid,
                        ),
                      ),
                      onPressed: disabled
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
                                await context.read<RosterCubit>().rejectContact(
                                  jid: invite.jid,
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
                        key: ValueKey((invite.jid, 'block')),
                        value: locate<BlocklistCubit>(),
                        child: BlockMenuItem(
                          jid: invite.jid,
                          transport: MessageTransport.xmpp,
                        ),
                      ),
                      BlocProvider.value(
                        key: ValueKey((invite.jid, 'report-spam')),
                        value: locate<BlocklistCubit>(),
                        child: ReportSpamMenuItem(
                          jid: invite.jid,
                          transport: MessageTransport.xmpp,
                        ),
                      ),
                    ],
                    child: AxiCollectionItem(
                      itemKey: (invite.jid, _RequestControl.menu),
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
                  actionState.jid == invite.jid) ...[
                SizedBox(height: context.spacing.s),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    actionState.reason == RosterFailureReason.invalidJid
                        ? l10n.jidInputInvalid
                        : l10n.authGenericError,
                    style: context.textTheme.muted,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
