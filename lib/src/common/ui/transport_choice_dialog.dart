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
  const PrincipalAccountActionNotice({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocSelector<ProfileCubit, ProfileState, String>(
        selector: (state) => state.jid,
        builder: (context, jid) {
          final account = normalizedBareAddressValue(jid);
          return Text(
            account == null
                ? context.l10n.conversationAccountUnavailable
                : context.l10n.conversationPrincipalOnly(account),
            style: context.textTheme.muted,
          );
        },
      );
}

Future<Map<ComposerRecipientKey, ComposerRecipient>?>
selectDraftConversationRecipients(
  BuildContext context, {
  required List<ComposerRecipient> recipients,
}) async {
  final included = recipients.includedRecipients.toList();
  if (included.isEmpty || included.any((recipient) => !recipient.available)) {
    throw XmppMessageException();
  }
  for (var index = 0; index < included.length; index++) {
    final recipient = included[index];
    if (!recipient.needsTransportSelection) continue;
    final address = recipient.target.resolvedAddress;
    if (address == null) throw XmppMessageException();
    final transport = await resolveAddressTransportChoice(
      context,
      address: address,
      endpointConfig: context.read<SettingsCubit>().state.endpointConfig,
    );
    if (!context.mounted || transport == null) return null;
    included[index] = recipient.withTarget(
      recipient.target.withTransport(transport),
    );
  }
  final bound = included.where(
    (recipient) =>
        recipient.pinned || recipient.target.chatType != ChatType.chat,
  );
  final String? account;
  if (bound.isNotEmpty) {
    account = bound.sendingAccountAddress;
    if (account == null) throw XmppMessageException();
  } else {
    final accounts = await context
        .read<ChatsCubit>()
        .sendingAccountsForRecipients(
          included.map((recipient) => recipient.target),
        );
    if (!context.mounted) return null;
    account = await showConversationAccountDialog(context, accounts: accounts);
  }
  if (!context.mounted || account == null) return null;
  final resolved = <ComposerRecipientKey, ComposerRecipient>{};
  final selectedIds = <String>{};
  for (final recipient in included) {
    final target = await context
        .read<ChatsCubit>()
        .resolveConversationRecipient(
          target: recipient.target,
          accountAddress: account,
        );
    if (!context.mounted) return null;
    if (selectedIds.add(target.key)) {
      resolved[recipient.recipientKey] = recipient.withTarget(target);
    }
  }
  for (final recipient in recipients.where(
    (recipient) => !recipient.included,
  )) {
    if (selectedIds.add(recipient.key)) {
      resolved[recipient.recipientKey] = recipient;
    }
  }
  return resolved;
}

Future<Contact?> selectConversationRecipient(
  BuildContext context, {
  required Contact target,
  String? accountAddress,
}) async {
  var candidate = target;
  if (candidate.needsTransportSelection) {
    final address = candidate.resolvedAddress;
    if (address == null) return null;
    final transport = await resolveAddressTransportChoice(
      context,
      address: address,
      endpointConfig: context.read<SettingsCubit>().state.endpointConfig,
    );
    if (!context.mounted || transport == null) return null;
    candidate = candidate.withTransport(transport);
  }
  try {
    String? account = accountAddress;
    if (account == null) {
      final chat = candidate.chat;
      if (chat != null) {
        account = normalizedBareAddressValue(chat.accountJid);
        if (account == null) throw XmppMessageException();
      } else {
        final accounts = await context
            .read<ChatsCubit>()
            .conversationAccountAddresses(
              transport: candidate.configuredTransport,
            );
        if (!context.mounted) return null;
        account = await showConversationAccountDialog(
          context,
          accounts: accounts,
        );
      }
    }
    if (!context.mounted || account == null) return null;
    return await context.read<ChatsCubit>().resolveConversationRecipient(
      target: candidate,
      accountAddress: account,
    );
  } on XmppException {
    if (!context.mounted) return null;
  } on EmailProvisioningException {
    if (!context.mounted) return null;
  } on EmailServiceException {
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
  final recipient = await selectConversationRecipient(context, target: target);
  if (!context.mounted || recipient == null) return;
  final chat = recipient.chat;
  if (chat == null) return;
  await context.read<ChatsCubit>().openChat(jid: chat.chatId);
}

Future<String?> showConversationAccountDialog(
  BuildContext context, {
  required List<String> accounts,
}) => showFadeScaleDialog<String>(
  context: context,
  builder: (context) => AxiDialog(
    constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
    title: Text(
      context.l10n.conversationSendingAccount,
      style: context.modalHeaderTextStyle,
    ),
    actions: [
      AxiButton.outline(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.commonCancel),
      ),
    ],
    child: accounts.isEmpty
        ? AxiErrorText(context.l10n.conversationAccountUnavailable)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final account in accounts)
                AxiListButton(
                  onPressed: () => Navigator.of(context).pop(account),
                  child: Text(account, style: context.textTheme.p),
                ),
            ],
          ),
  ),
);

Future<MessageTransport?> resolveAddressTransportChoice(
  BuildContext context, {
  required String address,
  required EndpointConfig endpointConfig,
  Iterable<String> xmppDomainHints = const <String>[],
  AddressTransportHintBehavior hintBehavior =
      AddressTransportHintBehavior.autoAcceptHint,
}) {
  if (endpointConfig.smtpEnabled && !endpointConfig.xmppEnabled) {
    return Future.value(MessageTransport.email);
  }
  if (!endpointConfig.smtpEnabled && endpointConfig.xmppEnabled) {
    return Future.value(MessageTransport.xmpp);
  }
  if (!endpointConfig.smtpEnabled && !endpointConfig.xmppEnabled) {
    return Future.value();
  }
  final hinted = hintTransportForAddress(
    address,
    xmppDomainHints: {endpointConfig.domain, ...xmppDomainHints},
  );
  if (hinted != null &&
      hintBehavior == AddressTransportHintBehavior.autoAcceptHint) {
    return Future.value(hinted);
  }
  return showTransportChoiceDialog(
    context,
    address: address,
    defaultTransport: hinted,
  );
}

Future<MessageTransport?> showTransportChoiceDialog(
  BuildContext context, {
  required String address,
  MessageTransport? defaultTransport,
}) {
  final l10n = context.l10n;
  final title = l10n.chatTransportChoiceTitle;
  final message = l10n.chatTransportChoiceMessage(address);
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
        title: Text(title, style: dialogContext.modalHeaderTextStyle),
        actions: [
          AxiButton.outline(
            onPressed: () => pop(null),
            child: Text(cancelLabel),
          ),
          chatButton,
          emailButton,
        ],
        child: Text(
          message,
          style: dialogContext.textTheme.small,
          textAlign: TextAlign.start,
        ),
      );
    },
  );
}

Future<String?> showConversationAccountDialog(
  BuildContext context, {
  required List<String> accounts,
}) => showFadeScaleDialog<String>(
  context: context,
  builder: (context) => AxiDialog(
    constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
    title: Text(
      context.l10n.conversationSendingAccount,
      style: context.modalHeaderTextStyle,
    ),
    actions: [
      AxiButton.outline(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.commonCancel),
      ),
    ],
    child: accounts.isEmpty
        ? AxiErrorText(context.l10n.conversationAccountUnavailable)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final account in accounts)
                AxiListButton(
                  onPressed: () => Navigator.of(context).pop(account),
                  child: Text(account, style: context.textTheme.p),
                ),
            ],
          ),
  ),
);
