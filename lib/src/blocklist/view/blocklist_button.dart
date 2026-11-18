// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class BlocklistAddButton extends StatelessWidget {
  const BlocklistAddButton({super.key});

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    return AxiFab(
      tooltip: context.l10n.blocklistAddTooltip,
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
                onClose: () => Navigator.of(sheetContext).maybePop(),
              ),
            );
          },
        );
      },
    );
  }
}

final class _MailboxBlockRecipient extends Contact {
  _MailboxBlockRecipient(String sender, this.mailbox)
    : super.address(
        address: sender,
        transport: MessageTransport.email,
        displayName: '$sender · $mailbox',
      );
  final String mailbox;
}

class _BlocklistAddSheet extends StatelessWidget {
  const _BlocklistAddSheet({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<BlocklistCubit, BlocklistState>(
      listener: (context, state) {
        if (state is BlocklistSuccess && state.operation?.isBlock == true) {
          onClose();
        }
      },
      builder: (context, state) {
        return RecipientPickerSheet(
          title: Text(l10n.blocklistBlockUser),
          headerLabel: l10n.homeTabContacts,
          primaryLabel: l10n.blocklistBlock,
          primaryIconData: LucideIcons.userX,
          loading: state is BlocklistLoading && state.operation.isBlock,
          errorText:
              state is BlocklistFailure && state.operation?.isBlock == true
              ? state.notice.resolve(l10n)
              : null,
          onClose: onClose,
          chatCandidates: state.candidateChats,
          useAccountChatTargets: true,
          databaseSuggestionAddresses: const <String>[],
          resolveRecipient: _resolveBlocklistTargetTransport,
          recipientKeyBuilder: _blocklistRecipientKey,
          canSubmit: (recipients) {
            final selection = _selectedBlocklistTargets(recipients);
            final selectedCount =
                selection.xmppChatIds.length + selection.targets.length;
            return state is! BlocklistLoading &&
                selectedCount > 0 &&
                selectedCount == recipients.length;
          },
          onSubmit: (context, recipients) {
            final selection = _selectedBlocklistTargets(recipients);
            if (selection.xmppChatIds.length + selection.targets.length !=
                recipients.length) {
              return;
            }
            context.read<BlocklistCubit>().blockSelections(
              xmppChatIds: selection.xmppChatIds,
              targets: selection.targets,
            );
          },
        );
      },
    );
  }
}

({List<String> xmppChatIds, List<BlocklistTarget> targets})
_selectedBlocklistTargets(List<ComposerRecipient> recipients) {
  final xmppChatIds = <String>[];
  final targets = <BlocklistTarget>[];
  for (final recipient in recipients) {
    final target = recipient.target;
    switch (target.configuredTransport) {
      case MessageTransport.email:
        final address = target.preferredEmailAddress;
        if (address == null || target is! _MailboxBlockRecipient) break;
        targets.add(
          BlocklistTarget(
            address: address,
            transport: MessageTransport.email,
            mailbox: target.mailbox,
          ),
        );
      case MessageTransport.xmpp:
        final chatId = target.chatId;
        if (target.hasBackingChat) {
          if (chatId != null) xmppChatIds.add(chatId);
          break;
        }
        final address = target.normalizedOrResolvedAddress;
        if (address == null) break;
        targets.add(
          BlocklistTarget(address: address, transport: MessageTransport.xmpp),
        );
      case null:
        break;
    }
  }
  return (xmppChatIds: xmppChatIds, targets: targets);
}

ComposerRecipientKey _blocklistRecipientKey(Contact target) {
  final transport = target.configuredTransport;
  if (target is _MailboxBlockRecipient) {
    return ComposerRecipientKey('email:${target.mailbox}:${target.address}');
  }
  final chatId = target.chatId;
  if (transport == MessageTransport.xmpp && chatId != null) {
    return ComposerRecipientKey('xmpp-chat:$chatId');
  }
  final address = switch (transport) {
    MessageTransport.email => normalizedAddressValue(target.resolvedAddress),
    MessageTransport.xmpp => normalizedAddressKey(target.resolvedAddress),
    null =>
      normalizedAddressKey(target.resolvedAddress) ??
          normalizedAddressValue(target.resolvedAddress),
  };
  return ComposerRecipientKey(
    '${transport?.wireValue ?? 'pending'}:${address ?? target.key}',
  );
}

Future<Contact?> _resolveBlocklistTargetTransport(
  BuildContext context,
  Contact target,
  String? selfJid,
) async {
  if (target.hasBackingChat) {
    if (target.chatId == null) return null;
    if (target.configuredTransport != MessageTransport.email) return target;
    final mailbox = target.chat!.accountJid;
    final sender = target.preferredEmailAddress;
    if (mailbox == null || sender == null) return null;
    return _MailboxBlockRecipient(sender, mailbox);
  }
  final address = target.resolvedAddress;
  if (address == null || address.isEmpty) return null;
  final transport =
      target.configuredTransport ??
      await _resolveBlocklistAddressTransport(context, address);
  if (!context.mounted ||
      transport == null ||
      (transport.isXmpp && validatedAccountAddress(selfJid) == null)) {
    return null;
  }
  if (transport.isEmail) {
    final mailbox = await chooseBlockMailbox(context);
    return mailbox == null ? null : _MailboxBlockRecipient(address, mailbox);
  }
  return Contact.address(
    address: address,
    transport: transport,
    shareSignatureEnabled: target.shareSignatureEnabled,
  );
}

Future<MessageTransport?> _resolveBlocklistAddressTransport(
  BuildContext context,
  String address,
) async {
  final endpointConfig = context.read<SettingsCubit>().state.endpointConfig;
  return resolveAddressTransportChoice(
    context,
    address: address,
    endpointConfig: endpointConfig,
    hintBehavior: AddressTransportHintBehavior.promptWithHint,
    choiceTitle: context.l10n.blocklistChooseTarget,
    choiceMessage: address,
  );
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
