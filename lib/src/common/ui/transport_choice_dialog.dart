// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum AddressTransportHintBehavior { autoAcceptHint, promptWithHint }

class PrincipalAccountActionNotice extends StatelessWidget {
  const PrincipalAccountActionNotice({super.key, this.messageForAccount});

  final String Function(String account)? messageForAccount;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<ProfileCubit, ProfileState, String>(
        selector: (state) => state.jid,
        builder: (context, jid) {
          final account = normalizedBareAddressValue(jid);
          return AxiSelectionArea(
            child: Text(
              account == null
                  ? context.l10n.conversationAccountUnavailable
                  : messageForAccount != null
                  ? messageForAccount!(account)
                  : context.l10n.conversationPrincipalOnly(account),
              style: context.textTheme.muted,
            ),
          );
        },
      );
}

Future<({List<ComposerRecipient> recipients, ComposerSendSource source})?>
prepareMessageSend(
  BuildContext context, {
  required List<ComposerRecipient> recipients,
  ExistingSendConversation? conversation,
  String? suggestedAccount,
  bool confirmSourceAccount = false,
}) async {
  final prepared = <ComposerRecipient>[
    for (final recipient in recipients)
      conversation == null
          ? recipient.withTarget(recipient.target.asComposeAddress)
          : recipient,
  ];
  for (var index = 0; index < prepared.length; index++) {
    final recipient = prepared[index];
    if (!recipient.included || !recipient.needsTransportSelection) continue;
    final address = recipient.target.composeAddress;
    if (address == null) throw XmppMessageException();
    final transport = await resolveAddressTransportChoice(
      context,
      address: address,
      endpointConfig: context.read<SettingsCubit>().state.endpointConfig,
    );
    if (!context.mounted || transport == null) return null;
    prepared[index] = recipient.withTarget(
      recipient.target.withTransport(transport),
    );
  }
  final included = prepared.includedRecipients;
  if (!included.canSend) throw XmppMessageException();
  final endpoint = context.read<SettingsCubit>().state.endpointConfig;
  if ((!endpoint.smtpEnabled && included.hasEmailRecipients) ||
      (!endpoint.xmppEnabled && included.hasXmppRecipients)) {
    throw XmppMessageException();
  }
  final snapshot = List<ComposerRecipient>.unmodifiable(prepared);
  if (conversation != null) {
    return (recipients: snapshot, source: conversation);
  }
  final requiredAccounts = <String>{};
  for (final recipient in included) {
    final chat = recipient.target.chat;
    if (chat == null ||
        (chat.type != ChatType.groupChat && !chat.isAxichatWelcomeThread)) {
      continue;
    }
    final owner = normalizedBareAddressValue(chat.accountJid);
    if (owner == null) throw XmppMessageException();
    requiredAccounts.add(owner);
  }
  final accounts = await context.read<ChatsCubit>().conversationAccountChoices(
    xmppRecipientAddresses: [
      for (final recipient in included)
        if (recipient.target.configuredTransport?.isXmpp == true)
          recipient.target.composeAddress!,
    ],
    transports: included.includedTransports,
  );
  if (!context.mounted) return null;
  final scoped = switch (requiredAccounts.length) {
    0 => accounts,
    1 =>
      accounts
          .where(
            (choice) => sameNormalizedAddressValue(
              choice.address,
              requiredAccounts.single,
            ),
          )
          .toList(growable: false),
    _ => const <ConversationAccountChoice>[],
  };
  final available = scoped
      .where((choice) => choice.isAvailable)
      .toList(growable: false);
  final principal = context.read<ChatsCubit>().selfJid;
  if (available.length == 1 &&
      sameNormalizedAddressValue(available.single.address, principal) &&
      (!confirmSourceAccount ||
          sameNormalizedAddressValue(
            available.single.address,
            suggestedAccount,
          ))) {
    return (
      recipients: snapshot,
      source: ChosenSendAccount(available.single.address),
    );
  }
  final account = await showConversationAccountDialog(
    context,
    confirmSend: true,
    sourceAccount: confirmSourceAccount ? suggestedAccount : null,
    selectedAccount: suggestedAccount,
    accounts: scoped,
  );
  if (!context.mounted || account == null) return null;
  return (recipients: snapshot, source: ChosenSendAccount(account));
}

Future<Contact?> selectRecipientAddress(
  BuildContext context,
  Contact target,
) async {
  if (target.chatType == ChatType.chat && target.composeAddress == null) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return null;
  }
  final candidate = target.asComposeAddress;
  if (!candidate.needsTransportSelection) return candidate;
  final address = candidate.composeAddress;
  if (address == null) return null;
  final transport = await resolveAddressTransportChoice(
    context,
    address: address,
    endpointConfig: context.read<SettingsCubit>().state.endpointConfig,
  );
  if (!context.mounted || transport == null) return null;
  return candidate.withTransport(transport);
}

Future<Contact?> selectConversationRecipient(
  BuildContext context, {
  required Contact target,
  String? accountAddress,
  bool chooseAccount = false,
  ConversationAccountPicker? accountPicker,
}) async {
  var candidate = target;
  try {
    if (candidate.needsTransportSelection ||
        (chooseAccount && candidate.bareRemoteAddress?.isAxiJid == true)) {
      final address = candidate.bareRemoteAddress;
      if (address == null) return null;
      final transport = await resolveAddressTransportChoice(
        context,
        address: address,
        endpointConfig: context.read<SettingsCubit>().state.endpointConfig,
        hintBehavior: AddressTransportHintBehavior.promptWithHint,
      );
      if (!context.mounted || transport == null) return null;
      final chat = candidate.chat;
      candidate = chat == null
          ? candidate.withTransport(transport)
          : Contact.chat(
              chat: chat,
              shareSignatureEnabled: candidate.shareSignatureEnabled,
              transport: transport,
            );
    }
    final endpoint = context.read<SettingsCubit>().state.endpointConfig;
    final transport = candidate.configuredTransport;
    if (transport == null ||
        (transport.isEmail && !endpoint.smtpEnabled) ||
        (transport.isXmpp && !endpoint.xmppEnabled)) {
      throw XmppMessageException();
    }
    String? account = accountAddress;
    if (account == null) {
      final chat = candidate.chat;
      if (chat != null && !chooseAccount) {
        account = transport.addressKey(chat.accountJid);
        if (account == null) throw XmppMessageException();
      } else {
        final accounts = await context
            .read<ChatsCubit>()
            .conversationAccountChoices(
              transports: {transport},
              forSending: false,
            );
        if (!context.mounted) return null;
        account = accountPicker == null
            ? await showConversationAccountDialog(
                context,
                accounts: accounts,
                selectedAccount: chat?.accountJid,
                transport: candidate.configuredTransport,
              )
            : await accountPicker.pick(
                accounts: accounts,
                selectedAccount: chat?.accountJid,
                transport: candidate.configuredTransport,
              );
      }
    }
    if (!context.mounted || account == null) return null;
    return await context.read<ChatsCubit>().resolveConversationRecipient(
      target: candidate,
      accountAddress: account,
      provisional: true,
    );
  } on XmppException {
    if (!context.mounted) return null;
  } on EmailProvisioningException {
    if (!context.mounted) return null;
  } on EmailServiceException {
    if (!context.mounted) return null;
  } on FormatException {
    if (!context.mounted) return null;
  }
  ShadToaster.maybeOf(context)?.show(
    FeedbackToast.error(message: context.l10n.conversationAccountUnavailable),
  );
  return null;
}

Future<void> openContactConversation(
  BuildContext context, {
  required Contact target,
}) async {
  final existing = target.chat;
  if (existing != null && !existing.canChooseConversationAccount) {
    await context.read<ChatsCubit>().openChat(jid: existing.chatId);
    return;
  }
  final recipient = await selectConversationRecipient(
    context,
    target: target,
    chooseAccount: true,
  );
  if (!context.mounted || recipient == null) return;
  final chat = recipient.chat;
  if (chat == null) return;
  await context.read<ChatsCubit>().openChat(
    jid: chat.chatId,
    composerTransport: recipient.configuredTransport,
  );
}

Future<RecipientTransportOptions?> loadRecipientTransportOptions(
  BuildContext context,
  String address,
  EndpointConfig endpoint, {
  Iterable<String> domainHints = const [],
}) async {
  try {
    final known = await context.read<ChatsCubit>().knownRecipientTransports(
      address,
    );
    return RecipientTransportOptions(
      address,
      endpoint,
      known,
      domainHints: domainHints,
    );
  } on XmppException {
    if (context.mounted) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: context.l10n.conversationAccountUnavailable,
        ),
      );
    }
    return null;
  }
}

Future<MessageTransport?> resolveAddressTransportChoice(
  BuildContext context, {
  required String address,
  required EndpointConfig endpointConfig,
  Iterable<String> xmppDomainHints = const <String>[],
  String? choiceTitle,
  String? choiceMessage,
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.autoAcceptHint,
}) async {
  final options = await loadRecipientTransportOptions(
    context,
    address,
    endpointConfig,
    domainHints: xmppDomainHints,
  );
  if (!context.mounted || options == null) return null;
  if (options.available.isEmpty ||
      options.available.length == 1 && options.automatic == null) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return null;
  }
  if (options.automatic != null &&
      (options.available.length == 1 ||
          hintBehavior == AddressTransportHintBehavior.autoAcceptHint)) {
    return options.automatic;
  }
  return showTransportChoiceDialog(
    context,
    address: address,
    defaultTransport: options.suggested,
    title: choiceTitle,
    message: choiceMessage,
  );
}

Future<MessageTransport?> showTransportChoiceDialog(
  BuildContext context, {
  required String address,
  MessageTransport? defaultTransport,
  String? title,
  String? message,
}) {
  final l10n = context.l10n;
  final dialogTitle = title ?? l10n.chatTransportChoiceTitle;
  final dialogMessage = message ?? l10n.chatTransportChoiceMessage(address);
  final cancelLabel = l10n.chatAttachmentExportCancel;
  final emailLabel = MessageTransport.email.label;
  return showFadeScaleDialog<MessageTransport>(
    context: context,
    builder: (dialogContext) {
      final chatLabel = MessageTransport.xmpp.label;
      final pop = Navigator.of(dialogContext).pop;
      final emailPrimary = defaultTransport == MessageTransport.email;
      final chatPrimary = defaultTransport == MessageTransport.xmpp;
      final emailButton = emailPrimary
          ? AxiButton.primary(
              onPressed: () => pop(MessageTransport.email),
              child: Text(emailLabel),
            )
          : AxiButton.secondary(
              onPressed: () => pop(MessageTransport.email),
              child: Text(emailLabel),
            );
      final chatButton = chatPrimary
          ? AxiButton.primary(
              onPressed: () => pop(MessageTransport.xmpp),
              child: Text(chatLabel),
            )
          : AxiButton.secondary(
              onPressed: () => pop(MessageTransport.xmpp),
              child: Text(chatLabel),
            );
      return AxiDialog(
        constraints: BoxConstraints(
          maxWidth: dialogContext.sizing.dialogMaxWidth,
        ),
        title: Text(dialogTitle, style: dialogContext.modalHeaderTextStyle),
        actions: [
          AxiButton.outline(
            onPressed: () => pop(null),
            child: Text(cancelLabel),
          ),
          chatButton,
          emailButton,
        ],
        child: Text(
          dialogMessage,
          style: dialogContext.textTheme.small,
          textAlign: TextAlign.start,
        ),
      );
    },
  );
}

Future<String?> chooseBlockMailbox(BuildContext context) async {
  final accounts = await context.read<ChatsCubit>().conversationAccountChoices(
    transports: {MessageTransport.email},
    forSending: false,
  );
  if (!context.mounted) return null;
  return showConversationAccountDialog(
    context,
    accounts: accounts,
    transport: MessageTransport.email,
    title: context.l10n.meetingAccountRequired,
  );
}

Future<String?> showConversationAccountDialog(
  BuildContext context, {
  required List<ConversationAccountChoice> accounts,
  String? selectedAccount,
  MessageTransport? transport,
  String? title,
  bool confirmSend = false,
  String? sourceAccount,
}) {
  final available = accounts
      .where((account) => account.isAvailable)
      .toList(growable: false);
  if (!confirmSend && available.length == 1) {
    return Future.value(available.single.address);
  }
  String? selected = available
      .where(
        (account) =>
            sameNormalizedAddressValue(account.address, selectedAccount),
      )
      .firstOrNull
      ?.address;
  if (selected == null && available.length == 1) {
    selected = available.single.address;
  }
  final locate = context.read;
  return showFadeScaleDialog<String>(
    context: context,
    builder: (context) => BlocProvider.value(
      value: locate<ProfileCubit>(),
      child: StatefulBuilder(
        builder: (context, setSelection) => AxiDialog(
          constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
          title: Text(
            available.isEmpty
                ? (confirmSend
                      ? context.l10n.noSendingAccountForRecipients
                      : context.l10n.conversationAccountUnavailable)
                : title ?? context.l10n.chatForwardedFromLabel,
            style: context.modalHeaderTextStyle,
          ),
          description:
              confirmSend &&
                  sourceAccount != null &&
                  selected != null &&
                  !sameNormalizedAddressValue(sourceAccount, selected)
              ? Semantics(
                  liveRegion: true,
                  child: Text(
                    context.l10n.confirmChangedSendingAccount(
                      sourceAccount,
                      selected!,
                    ),
                    style: context.textTheme.small,
                  ),
                )
              : null,
          actions: [
            AxiButton.outline(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.commonCancel),
            ),
            if (confirmSend && available.isNotEmpty)
              AxiButton.primary(
                onPressed: selected == null
                    ? null
                    : () => Navigator.of(context).pop(selected),
                child: Text(context.l10n.commonSend),
              ),
          ],
          child: accounts.isEmpty
              ? (confirmSend
                    ? const SizedBox.shrink()
                    : AxiErrorText(context.l10n.conversationAccountUnavailable))
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final account in accounts)
                        AxiListButton(
                          onPressed: account.isAvailable
                              ? () {
                                  if (confirmSend) {
                                    setSelection(
                                      () => selected = account.address,
                                    );
                                  } else {
                                    Navigator.of(context).pop(account.address);
                                  }
                                }
                              : null,
                          selected: confirmSend
                              ? selected == account.address
                              : null,
                          dimWhenDisabled: false,
                          leading: AccountAxiAvatar(
                            accountJid: account.address,
                            size: context.sizing.iconButtonSize,
                          ),
                          trailing: !account.isAvailable
                              ? const Icon(LucideIcons.lock)
                              : (confirmSend ? selected : selectedAccount) ==
                                    account.address
                              ? const Icon(LucideIcons.check)
                              : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            spacing: context.spacing.xs,
                            children: [
                              Text(
                                account.address,
                                style: context.textTheme.menuLabel,
                              ),
                              if (account.unavailableReason case final reason?)
                                Text(
                                  reason.resolve(context.l10n),
                                  style: context.textTheme.metadata,
                                )
                              else if (transport != null)
                                Text(
                                  transport.menuLabel(context.l10n),
                                  style: context.textTheme.metadata,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    ),
  );
}
