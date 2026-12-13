// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stream_transform/stream_transform.dart';

class BlocklistAddButton extends StatelessWidget {
  const BlocklistAddButton({super.key});

  @override
  Widget build(BuildContext context) {
    return AxiFab(
      tooltip: context.l10n.blocklistBlock,
      iconData: LucideIcons.userX,
      text: context.l10n.blocklistBlock,
      onPressed: () => showBlocklistAddSheet(context),
    );
  }
}

Future<void> showBlocklistAddSheet(BuildContext context, {String? address}) {
  final providers = [
    BlocProvider.value(value: context.read<BlocklistCubit>()),
    if (address == null) BlocProvider.value(value: context.read<RosterCubit>()),
    if (address == null) BlocProvider.value(value: context.read<ChatsCubit>()),
    if (address == null)
      BlocProvider.value(value: context.read<ProfileCubit>()),
    BlocProvider.value(value: context.read<SettingsCubit>()),
  ];
  return showAdaptiveBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    preferDialogOnMobile: true,
    useRootNavigator: false,
    surfacePadding: EdgeInsets.zero,
    builder: (sheetContext) {
      return MultiBlocProvider(
        providers: providers,
        child: _BlocklistAddSheet(
          address: address,
          onClose: () {
            if (ModalRoute.of(sheetContext)?.isCurrent == true) {
              Navigator.of(sheetContext).pop();
            }
          },
        ),
      );
    },
  );
}

class _BlocklistAddSheet extends StatefulWidget {
  const _BlocklistAddSheet({required this.onClose, this.address});
  final String? address;
  final VoidCallback onClose;

  @override
  State<_BlocklistAddSheet> createState() => _BlocklistAddSheetState();
}

class _BlocklistAddSheetState extends State<_BlocklistAddSheet> {
  late final int _epoch;
  late Stream<List<List<BlockAccountChoice>>> _choices;

  @override
  void initState() {
    super.initState();
    _epoch = context.read<BlocklistCubit>().sessionEpoch;
    if (widget.address case final address?) {
      _recipients = [
        ComposerRecipient(target: Contact.address(address: address)),
      ];
    }
    _choices = _watchChoices();
  }

  Stream<List<List<BlockAccountChoice>>> _watchChoices() => context
      .read<BlocklistCubit>()
      .blockAccountChanges
      .startWith(null)
      .asyncMap((_) => _loadChoices());

  List<BlockAccountChoice>? _selected;
  List<ComposerRecipient> _recipients = const [];
  Map<BlocklistTarget, BlocklistNotice> _remaining = const {};

  Future<List<List<BlockAccountChoice>>> _loadChoices() async {
    if (!mounted) return [];
    final all = await context.read<BlocklistCubit>().accountChoices();
    if (!mounted || context.read<BlocklistCubit>().sessionEpoch != _epoch) {
      return [];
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
    return StreamBuilder<List<List<BlockAccountChoice>>>(
      stream: _choices,
      builder: (context, snapshot) => BlocBuilder<BlocklistCubit, BlocklistState>(
        builder: (context, state) {
          final choices =
              snapshot.hasError ||
                  context.read<BlocklistCubit>().sessionEpoch != _epoch
              ? const <List<BlockAccountChoice>>[]
              : snapshot.data ?? const <List<BlockAccountChoice>>[];
          final previous = _selected;
          final selected = previous == null
              ? choices.singleOrNull
              : choices
                    .where(
                      (choice) => previous.length > 1
                          ? choice.length > 1
                          : choice.length == 1 &&
                                choice.single.key == previous.single.key,
                    )
                    .firstOrNull;
          final details = <String>{};
          final targets = <BlocklistTarget>[];
          var canApply = true;
          var hasAvailableTarget = false;
          for (final recipient in _recipients) {
            final address = recipient.target.address!;
            var applicable = false;
            for (final scope in selected ?? const <BlockAccountChoice>[]) {
              for (final target in scope.targets(address)) {
                if (!target.acceptsAddress) {
                  details.add(
                    target.isOwnXmppAddress
                        ? '${scope.label(l10n)} · ${l10n.blocklistOwnXmppAddress}'
                        : l10n.blocklistAddressUnsupported(
                            address,
                            target.transport.protocolLabel(l10n),
                          ),
                  );
                  continue;
                }
                applicable = true;
                final rule = target.coveringEntry(state.items ?? const []);
                if (rule == null) {
                  targets.add(target);
                  if (scope.transports[target.transport]!.isAvailable) {
                    hasAvailableTarget = true;
                  }
                } else {
                  details.add(
                    [
                      address,
                      scope.label(l10n),
                      target.transport.menuLabel(l10n),
                      rule.chatManagementReason(l10n) ??
                          l10n.blocklistBlockedStatus,
                    ].join(' · '),
                  );
                }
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
                  if (snapshot.hasError)
                    AxiButton.ghost(
                      onPressed: () => setState(() {
                        _choices = _watchChoices();
                      }),
                      child: Text(l10n.commonRefresh),
                    ),
                ] else if (choices.length == 1 && selected != null)
                  Text(choices.single.single.label(l10n))
                else
                  AxiDropdown<List<BlockAccountChoice>?>(
                    value: selected,
                    enabled: !busy && _remaining.isEmpty,
                    semanticLabel: l10n.blocklistBlockOn,
                    options: [
                      for (final choice in choices)
                        AxiDropdownOption(
                          value: choice,
                          enabled:
                              choice.length > 1 ||
                              choice.single.transports.values.any(
                                (side) => side.isAvailable,
                              ),
                          label: choice.length == 1
                              ? choice.single.label(l10n)
                              : l10n.blocklistAllMyAccounts,
                        ),
                    ],
                    selectedBuilder: (context, value) => Text(
                      value == null
                          ? l10n.blocklistChooseTarget
                          : value.length == 1
                          ? value.single.label(l10n)
                          : l10n.blocklistAllMyAccounts,
                    ),
                    onChanged: (choice) => setState(() => _selected = choice),
                  ),
                if (_remaining.isEmpty)
                  for (final scope in selected ?? const <BlockAccountChoice>[])
                    for (final side in scope.transports.entries)
                      if (side.value.unavailableReason case final reason?)
                        Text(
                          [
                            scope.label(l10n),
                            side.key.menuLabel(l10n),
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
          final errorText = _remaining.isEmpty
              ? null
              : _remaining.describe(l10n);
          final canSubmit = _remaining.isEmpty
              ? canApply && hasAvailableTarget
              : _remaining.values.any((failure) => failure.canRetry);
          if (widget.address case final address?) {
            return PopScope(
              canPop: !busy,
              child: AxiSheetScaffold.sections(
                header: AxiSheetHeader(
                  title: Text(l10n.blocklistBlock),
                  onClose: busy ? null : widget.onClose,
                ),
                sections: [
                  AxiSheetSection.compact(child: Text(address)),
                  AxiSheetSection.edge(child: selector),
                  if (errorText != null)
                    AxiSheetSection.compact(child: AxiErrorText(errorText)),
                ],
                footer: AxiSheetActions(
                  children: [
                    AxiButton.primary(
                      loading: busy,
                      onPressed: !busy && canSubmit
                          ? () => _submit(targets)
                          : null,
                      child: Text(
                        _remaining.isEmpty
                            ? l10n.blocklistBlock
                            : l10n.commonRetry,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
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
              errorText: errorText,
              canSubmit: (_) => canSubmit,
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
