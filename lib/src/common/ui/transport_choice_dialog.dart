// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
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
  Map<ComposerRecipientKey, DraftRecipientData> savedRecipients = const {},
  String? suggestedAccount,
  bool confirmSourceAccount = false,
}) async {
  final prepared = <ComposerRecipient>[
    for (final recipient in recipients)
      if (conversation != null ||
          savedRecipients[recipient.recipientKey]?.kind ==
              DraftRecipientKind.xmpp ||
          savedRecipients[recipient.recipientKey]?.kind ==
              DraftRecipientKind.email)
        recipient
      else
        recipient.withTarget(recipient.target.asComposeAddress),
  ];
  for (var index = 0; index < prepared.length; index++) {
    final recipient = prepared[index];
    if (!recipient.included || !recipient.needsTransportSelection) continue;
    final address = recipient.target.composeAddress;
    if (address == null) throw XmppMessageException();
    final transport = await resolveAddressTransportChoice(
      context,
      address: address,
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
    if (chat == null) continue;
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
      (requiredAccounts.length == 1 ||
          sameNormalizedAddressValue(available.single.address, principal)) &&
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

Future<Contact?> composeTargetForProtocol(
  BuildContext context,
  Contact candidate,
  MessageTransport method,
) async {
  final target = candidate.withTransport(method);
  if (!method.isXmpp || target.chat != null) return target;
  final address = target.composeAddress;
  if (address == null) return null;
  try {
    final room = await context.read<ChatsCubit>().composeRoomForAddress(
      address,
    );
    if (!context.mounted) return null;
    return room == null
        ? target
        : Contact.chat(
            chat: room,
            transport: method,
            shareSignatureEnabled: target.shareSignatureEnabled,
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

Future<Contact?> selectRecipientAddress(
  BuildContext context,
  Contact target, {
  bool offerAlternative = false,
}) async {
  if (target.chatType == ChatType.chat && target.composeAddress == null) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return null;
  }
  final candidate = target.asComposeAddress;
  if (!candidate.needsTransportSelection) {
    final endpoint = context.read<SettingsCubit>().state.endpointConfig;
    final method = candidate.configuredTransport!;
    if (method.isEmail ? endpoint.smtpEnabled : endpoint.xmppEnabled) {
      return composeTargetForProtocol(context, candidate, method);
    }
    final address = candidate.composeAddress;
    if (offerAlternative && address != null && candidate.chat == null) {
      final options = RecipientTransportOptions(address, endpoint, {});
      if (options.available.isNotEmpty) {
        final choice = await showTransportChoiceDialog(
          context,
          address: address,
          available: options.available,
        );
        if (!context.mounted || choice == null) return null;
        final current = context.read<SettingsCubit>().state.endpointConfig;
        if (choice.isEmail ? current.smtpEnabled : current.xmppEnabled) {
          return composeTargetForProtocol(context, candidate, choice);
        }
      }
    }
    if (context.mounted) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: context.l10n.conversationAccountUnavailable,
        ),
      );
    }
    return null;
  }
  final address = candidate.composeAddress;
  if (address == null) return null;
  final transport = await resolveAddressTransportChoice(
    context,
    address: address,
  );
  if (!context.mounted || transport == null) return null;
  return composeTargetForProtocol(context, candidate, transport);
}

Future<Contact?> selectConversationRecipient(
  BuildContext context, {
  required Contact target,
  String? accountAddress,
  bool chooseAccount = false,
  ConversationAccountPicker? accountPicker,
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.promptWithHint,
}) async {
  var candidate = target;
  try {
    if (candidate.needsTransportSelection ||
        (chooseAccount &&
            hintBehavior == AddressTransportHintBehavior.promptWithHint &&
            candidate.bareRemoteAddress?.isAxiJid == true)) {
      final address = candidate.bareRemoteAddress;
      if (address == null) return null;
      final transport = await resolveAddressTransportChoice(
        context,
        address: address,
        hintBehavior: hintBehavior,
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
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.autoAcceptHint,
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
    hintBehavior: hintBehavior,
  );
  if (!context.mounted || recipient == null) return;
  final chat = recipient.chat;
  if (chat == null) return;
  await context.read<ChatsCubit>().openChat(
    jid: chat.chatId,
    composerTransport: recipient.configuredTransport,
  );
}

Future<MessageTransport?> resolveAddressTransportChoice(
  BuildContext context, {
  required String address,
  String? title,
  String? message,
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.autoAcceptHint,
  bool Function()? isCurrent,
}) async {
  final Set<MessageTransport> known;
  try {
    known = await context.read<ChatsCubit>().knownRecipientTransports(address);
  } on XmppException {
    if (context.mounted && (isCurrent?.call() ?? true)) {
      ShadToaster.maybeOf(context)?.show(
        FeedbackToast.error(
          message: context.l10n.conversationAccountUnavailable,
        ),
      );
    }
    return null;
  }
  if (!context.mounted || isCurrent?.call() == false) return null;
  final options = RecipientTransportOptions(
    address,
    context.read<SettingsCubit>().state.endpointConfig,
    known,
  );
  if (options.available.isEmpty) {
    ShadToaster.maybeOf(
      context,
    )?.show(FeedbackToast.error(message: context.l10n.jidInputInvalid));
    return null;
  }
  if (options.automatic case final method?
      when options.available.length == 1 ||
          hintBehavior == AddressTransportHintBehavior.autoAcceptHint) {
    return method;
  }
  final domain = addressDomainPart(address);
  final method = await showTransportChoiceDialog(
    context,
    address: address,
    available: options.available,
    title: title,
    message: message,
    defaultTransport: options.suggested,
    domainHint: options.known.isEmpty && domain != null
        ? context.read<ChatsCubit>().recipientDomainHint(domain)
        : null,
  );
  if (!context.mounted || isCurrent?.call() == false || method == null) {
    return null;
  }
  final endpoint = context.read<SettingsCubit>().state.endpointConfig;
  if (method.isEmail ? endpoint.smtpEnabled : endpoint.xmppEnabled) {
    return method;
  }
  ShadToaster.maybeOf(context)?.show(
    FeedbackToast.error(message: context.l10n.conversationAccountUnavailable),
  );
  return null;
}

Future<MessageTransport?> showTransportChoiceDialog(
  BuildContext context, {
  required String address,
  Set<MessageTransport> available = const {
    MessageTransport.email,
    MessageTransport.xmpp,
  },
  MessageTransport? defaultTransport,
  Future<MessageTransport?>? domainHint,
  String? title,
  String? message,
}) => showFadeScaleDialog<MessageTransport>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    return FutureBuilder<MessageTransport?>(
      future: domainHint,
      initialData: defaultTransport,
      builder: (context, snapshot) => AxiDialog(
        title: Text(
          title ?? l10n.chatTransportChoiceTitle,
          style: context.modalHeaderTextStyle,
        ),
        actions: [
          AxiButton.outline(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          for (final method in MessageTransport.values)
            if (available.contains(method))
              AxiButton(
                variant: snapshot.data == method
                    ? AxiButtonVariant.primary
                    : AxiButtonVariant.secondary,
                onPressed: () {
                  if (ModalRoute.isCurrentOf(context) == true) {
                    Navigator.of(context).pop(method);
                  }
                },
                child: Text(method.protocolLabel(l10n)),
              ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message ?? l10n.chatTransportChoiceMessage(address),
              style: context.textTheme.small,
            ),
            if (domainHint != null || defaultTransport != null)
              Semantics(
                liveRegion: true,
                child: IndexedStack(
                  index: available.contains(snapshot.data)
                      ? snapshot.data?.index
                      : null,
                  children: [
                    for (final method in MessageTransport.values)
                      Text(
                        '${method.protocolLabel(l10n)} · ${l10n.calendarLocationSuggestedSuggestion}',
                        style: context.textTheme.metadata,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  },
);

class RecipientTransportChoiceButton extends StatelessWidget {
  const RecipientTransportChoiceButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AxiIconButton.ghost(
    iconData: LucideIcons.chevronDown,
    semanticLabel: context.l10n.chatTransportChoiceTitle,
    tooltip: context.l10n.chatTransportChoiceTitle,
    buttonSize: context.sizing.inputSuffixButtonSize,
    tapTargetSize: context.sizing.iconButtonSize,
    iconSize: context.sizing.inputSuffixIconSize,
    onPressed: onPressed,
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
