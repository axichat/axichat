// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stream_transform/stream_transform.dart';

class BlocklistAddButton extends StatelessWidget {
  const BlocklistAddButton({super.key});

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    return AxiFab(
      tooltip: context.l10n.blocklistBlock,
      iconData: LucideIcons.userX,
      text: context.l10n.blocklistBlock,
      onPressed: () {
        showAdaptiveBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          preferDialogOnMobile: true,
          useRootNavigator: false,
          surfacePadding: EdgeInsets.zero,
          builder: (sheetContext) {
            return MultiBlocProvider(
              providers: [
                BlocProvider.value(value: locate<BlocklistCubit>()),
                BlocProvider.value(value: locate<RosterCubit>()),
                BlocProvider.value(value: locate<ChatsCubit>()),
                BlocProvider.value(value: locate<ProfileCubit>()),
                BlocProvider.value(value: locate<SettingsCubit>()),
              ],
              child: _BlocklistAddSheet(
                onClose: () {
                  if (ModalRoute.of(sheetContext)?.isCurrent == true) {
                    Navigator.of(sheetContext).pop();
                  }
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _BlockAccount {
  const _BlockAccount(this.transport, this.choice);

  final MessageTransport transport;
  final ConversationAccountChoice choice;

  String label(BuildContext context) =>
      [choice.address, transport.menuLabel(context.l10n)].join(' · ');

  BlocklistTarget target(String address) => BlocklistTarget(
    address: address,
    transport: transport,
    xmppAccountJid: transport.isXmpp ? choice.address : null,
    mailbox: transport.isEmail ? choice.address : null,
  );
}

class _BlocklistAddSheet extends StatefulWidget {
  const _BlocklistAddSheet({required this.onClose});
  final VoidCallback onClose;

  @override
  State<_BlocklistAddSheet> createState() => _BlocklistAddSheetState();
}

class _BlocklistAddSheetState extends State<_BlocklistAddSheet> {
  late final int _epoch;
  late Stream<List<List<_BlockAccount>>> _choices;

  @override
  void initState() {
    super.initState();
    _epoch = context.read<BlocklistCubit>().sessionEpoch;
    _choices = _watchChoices();
  }

  Stream<List<List<_BlockAccount>>> _watchChoices() => context
      .read<BlocklistCubit>()
      .blockAccountChanges
      .startWith(null)
      .asyncMap((_) => _loadChoices());

  List<_BlockAccount>? _selected;
  List<ComposerRecipient> _recipients = const [];
  Map<BlocklistTarget, BlocklistNotice> _remaining = const {};

  Future<List<List<_BlockAccount>>> _loadChoices() async {
    if (!mounted) return [];
    final locate = context.read;
    final endpoint = locate<SettingsCubit>().state.endpointConfig;
    final all = <_BlockAccount>[];
    for (final transport in MessageTransport.values) {
      if (transport.isEmail ? !endpoint.smtpEnabled : !endpoint.xmppEnabled) {
        continue;
      }
      final accounts = await locate<ChatsCubit>().conversationAccountChoices(
        transports: {transport},
        forSending: false,
      );
      if (!mounted || locate<BlocklistCubit>().sessionEpoch != _epoch) {
        return [];
      }
      all.addAll(accounts.map((account) => _BlockAccount(transport, account)));
    }
    return [
      for (final account in all) [account],
      if (all.length > 1) all,
    ];
  }

  Future<void> _submit(List<BlocklistTarget> targets) async {
    final locate = context.read;
    final remaining = await locate<BlocklistCubit>().blockTargets(
      targets: _remaining.isEmpty ? targets : _remaining.keys,
      expectedSessionEpoch: _epoch,
      previousResults: _remaining,
    );
    if (!mounted ||
        remaining == null ||
        locate<BlocklistCubit>().sessionEpoch != _epoch) {
      return;
    }
    if (remaining.isEmpty) {
      widget.onClose();
    } else {
      setState(() => _remaining = remaining);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StreamBuilder<List<List<_BlockAccount>>>(
      stream: _choices,
      builder: (context, snapshot) => BlocBuilder<BlocklistCubit, BlocklistState>(
        builder: (context, state) {
          final choices =
              snapshot.hasError ||
                  context.read<BlocklistCubit>().sessionEpoch != _epoch
              ? const <List<_BlockAccount>>[]
              : snapshot.data ?? const <List<_BlockAccount>>[];
          final previous = _selected;
          final selected = previous == null
              ? choices.singleOrNull
              : choices
                    .where(
                      (choice) => previous.length > 1
                          ? choice.length > 1 || choices.length == 1
                          : choice.length == 1 &&
                                choice.single.transport ==
                                    previous.single.transport &&
                                choice.single.choice.address ==
                                    previous.single.choice.address,
                    )
                    .firstOrNull;
          final details = <String>{};
          final targets = <BlocklistTarget>[];
          var canApply = true;
          for (final recipient in _recipients) {
            final address = recipient.target.address!;
            var applicable = false;
            for (final scope in selected ?? const <_BlockAccount>[]) {
              final target = scope.target(address);
              if (!target.acceptsAddress) {
                details.add(
                  target.isOwnXmppAddress
                      ? '${scope.label(context)} · ${l10n.blocklistOwnXmppAddress}'
                      : l10n.blocklistAddressUnsupported(
                          address,
                          scope.transport.protocolLabel(l10n),
                        ),
                );
                continue;
              }
              applicable = true;
              final rule = target.coveringEntry(state.items ?? const []);
              if (rule == null) {
                if (scope.choice.isAvailable) {
                  targets.add(target);
                } else {
                  canApply = false;
                }
              } else {
                details.add(
                  [
                    address,
                    scope.label(context),
                    rule.chatManagementReason(l10n) ??
                        l10n.blocklistBlockedStatus,
                  ].join(' · '),
                );
              }
            }
            if (!applicable) canApply = false;
          }
          final busy = state is BlocklistLoading;
          final selector = Padding(
            padding: EdgeInsets.all(context.spacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.blocklistBlockOn, style: context.textTheme.small),
                SizedBox(height: context.spacing.xs),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const AxiProgressIndicator()
                else if (choices.isEmpty) ...[
                  AxiErrorText(l10n.conversationAccountUnavailable),
                  AxiButton.ghost(
                    onPressed: () => setState(() {
                      _choices = _watchChoices();
                    }),
                    child: Text(l10n.commonRetry),
                  ),
                ] else if (choices.length == 1 && selected != null)
                  Text(choices.single.single.label(context))
                else
                  AxiDropdown<List<_BlockAccount>?>(
                    value: selected,
                    enabled: !busy && _remaining.isEmpty,
                    semanticLabel: l10n.blocklistBlockOn,
                    options: [
                      for (final choice in choices)
                        AxiDropdownOption(
                          value: choice,
                          enabled:
                              choice.length > 1 ||
                              choice.single.choice.isAvailable,
                          label: choice.length == 1
                              ? [
                                  choice.single.label(context),
                                  ?choice.single.choice.unavailableReason
                                      ?.resolve(l10n),
                                ].join(' · ')
                              : l10n.blocklistAllMyAccounts,
                        ),
                    ],
                    selectedBuilder: (context, value) => Text(
                      value == null
                          ? l10n.blocklistChooseTarget
                          : value.length == 1
                          ? value.single.label(context)
                          : l10n.blocklistAllMyAccounts,
                    ),
                    onChanged: (choice) => setState(() => _selected = choice),
                  ),
                if (_remaining.isEmpty)
                  for (final scope in selected ?? const <_BlockAccount>[])
                    if (scope.choice.unavailableReason case final reason?)
                      Text(
                        [
                          scope.label(context),
                          reason.resolve(l10n),
                        ].join(' · '),
                        style: context.textTheme.muted,
                      ),
                if (_remaining.isEmpty)
                  for (final reason in details)
                    Text(reason, style: context.textTheme.muted),
              ],
            ),
          );
          return PopScope(
            canPop: !busy,
            child: RecipientPickerSheet(
              dismissLabel: _remaining.isEmpty
                  ? l10n.commonCancel
                  : l10n.commonClose,
              title: Text(l10n.blocklistBlock),
              headerLabel: l10n.blocklistAddresses,
              primaryLabel: _remaining.isEmpty
                  ? l10n.blocklistBlock
                  : l10n.commonRetry,
              primaryIconData: LucideIcons.userX,
              allowOwnAddress: true,
              loading: busy,
              recipients: _recipients,
              onRecipientsChanged: (recipients) =>
                  setState(() => _recipients = recipients),
              editingEnabled: _remaining.isEmpty,
              onClose: widget.onClose,
              scopeSelector: selector,
              chatCandidates: state.candidateChats,
              suggestionScope: RecipientSuggestionScope.blocklist,
              databaseSuggestionAddresses: const [],
              errorText: _remaining.isEmpty
                  ? null
                  : [
                      for (final entry in _remaining.entries)
                        [
                          entry.key.address,
                          entry.key.transport.isEmail
                              ? entry.key.mailbox!
                              : entry.key.xmppAccountJid!,
                          entry.key.transport.menuLabel(l10n),
                          entry.value.emailProjectionPending
                              ? l10n.emailBlockProjectionPending
                              : entry.value.resolve(l10n),
                        ].join(' · '),
                    ].join('\n'),
              canSubmit: (_) =>
                  _remaining.isNotEmpty || (canApply && targets.isNotEmpty),
              onSubmit: (_, _) => _submit(targets),
            ),
          );
        },
      ),
    );
  }
}

class BlocklistUnblockAllFab extends StatelessWidget {
  const BlocklistUnblockAllFab({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BlocklistCubit, BlocklistState>(
      builder: (context, state) {
        return AxiFab(
          text: context.l10n.blocklistUnblockAll,
          iconData: LucideIcons.shieldOff,
          variant: AxiButtonVariant.destructive,
          loading: state is BlocklistLoading && state.operation.isUnblockAll,
          tooltip: state.hasUnavailableBlock
              ? context.l10n.senderActionUnavailable
              : context.l10n.blocklistUnblockAll,
          onPressed: state is BlocklistLoading || state.hasUnavailableBlock
              ? null
              : () async {
                  if (await confirm(
                        context,
                        title: context.l10n.blocklistUnblockAll,
                        confirmLabel: context.l10n.blocklistUnblockAll,
                      ) !=
                      true) {
                    return;
                  }
                  if (context.mounted) {
                    context.read<BlocklistCubit>().unblockAll();
                  }
                },
        );
      },
    );
  }
}
