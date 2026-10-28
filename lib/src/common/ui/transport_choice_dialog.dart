// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';

enum AddressTransportHintBehavior { autoAcceptHint, promptWithHint }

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
