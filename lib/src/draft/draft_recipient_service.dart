// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';

extension DraftRecipientResolution on MessageService {
  Future<List<ComposerRecipient>> resolveSendRecipients({
    required List<ComposerRecipient> recipients,
    required EmailService? emailService,
    String? accountJid,
    String? sourceChatId,
  }) async {
    final included = recipients.includedRecipients;
    if (!included.canSend) throw XmppMessageException();
    String? account = accountJid == null
        ? null
        : validatedBareAddress(accountJid)?.toLowerCase();
    if (accountJid != null && account == null) throw XmppMessageException();
    if (sourceChatId != null) {
      if (accountJid != null) throw XmppMessageException();
      final source = await loadChat(sourceChatId);
      if (source == null || source.isDetachedArchive) {
        throw XmppMessageException();
      }
      account = normalizedBareAddressValue(source.accountJid);
      if (account == null) throw XmppMessageException();
    }
    final boundChats = <ComposerRecipientKey, Chat>{};
    for (final recipient in included) {
      final source = recipient.target.chat;
      if (source == null ||
          (!recipient.pinned && source.type == ChatType.chat)) {
        continue;
      }
      final stored = await loadChat(source.chatId);
      if (stored == null ||
          stored.isDetachedArchive ||
          stored.accountJid != source.accountJid ||
          stored.peerJid != source.peerJid) {
        throw XmppMessageException();
      }
      final owner = validatedBareAddress(stored.accountJid)?.toLowerCase();
      if (owner == null || (account != null && account != owner)) {
        throw XmppMessageException();
      }
      account = owner;
      boundChats[recipient.recipientKey] = stored;
    }
    if (account == null) throw XmppMessageException();
    final resolved = <ComposerRecipient>[];
    for (final recipient in included) {
      final peer = recipient.target.composeAddress?.toLowerCase();
      final transport = recipient.target.configuredTransport;
      if (peer == null || transport == null) throw XmppMessageException();
      final bound = boundChats[recipient.recipientKey];
      final Chat conversation;
      if (bound != null) {
        if (transport.isEmail) {
          if (emailService == null ||
              !(await emailService.availableEmailConversationAccounts())
                  .contains(account)) {
            throw XmppMessageException();
          }
        } else if (!(await availableXmppConversationAccounts()).contains(
              account,
            ) ||
            (bound.type == ChatType.groupChat &&
                account != normalizedBareAddressValue(myJid))) {
          throw XmppMessageException();
        }
        conversation = bound;
      } else {
        conversation = switch (transport) {
          MessageTransport.xmpp => await ensureXmppChatForPeer(
            accountJid: account,
            peerJid: peer,
          ),
          MessageTransport.email =>
            emailService == null
                ? throw XmppMessageException()
                : await emailService.ensureChatForAccountAddress(
                    accountAddress: account,
                    address: peer,
                    displayName: recipient.target.displayName,
                  ),
        };
      }
      final stored = await loadChat(conversation.chatId);
      if (stored == null ||
          stored.isDetachedArchive ||
          normalizedBareAddressValue(stored.accountJid) != account ||
          normalizedBareAddressValue(stored.peerJid) != peer) {
        throw XmppMessageException();
      }
      resolved.add(
        recipient.withTarget(
          Contact.chat(
            chat: stored,
            transport: transport,
            shareSignatureEnabled:
                stored.shareSignatureEnabled ??
                recipient.target.shareSignatureEnabled,
          ),
        ),
      );
    }
    return List.unmodifiable(resolved);
  }
}
