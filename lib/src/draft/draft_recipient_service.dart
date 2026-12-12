// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';

extension DraftRecipientResolution on MessageService {
  Future<Chat> prepareXmppRecipientChat(Chat chat) async {
    if (chat.defaultTransport.isXmpp) return chat;
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid == null ||
        peerJid == null ||
        !chat.supportsXmpp ||
        !sameBareAddress(accountJid, myJid)) {
      throw XmppMessageException();
    }
    return ensureXmppChatForPeer(
      accountJid: accountJid,
      peerJid: peerJid,
      existingChatId: chat.chatId,
    );
  }

  Future<List<ComposerRecipient>> resolveSendRecipients({
    required List<ComposerRecipient> recipients,
    required EmailService? emailService,
    required ComposerSendSource source,
  }) async {
    final included = recipients.includedRecipients;
    if (!included.canSend) throw XmppMessageException();
    final String? account;
    switch (source) {
      case ChosenSendAccount(:final accountJid):
        account = normalizedAddressValue(accountJid);
      case ExistingSendConversation(:final chatId):
        final chat = await loadChat(chatId);
        if (chat == null || chat.isDetachedArchive) {
          throw XmppMessageException();
        }
        if (chat.isXmppRoom &&
            (included.singleOrNull?.target.chat?.chatId != chatId ||
                included.single.target.configuredTransport !=
                    MessageTransport.xmpp)) {
          throw XmppMessageException();
        }
        account = normalizedAddressValue(chat.accountJid);
    }
    if (account == null) throw XmppMessageException();
    if (included.hasEmailRecipients &&
        (emailService == null ||
            !(await emailService.availableEmailConversationAccounts()).contains(
              account,
            ))) {
      throw XmppMessageException();
    }
    if (included.hasXmppRecipients &&
        !(await availableXmppConversationAccounts()).contains(account)) {
      throw XmppMessageException();
    }
    final boundChats = <ComposerRecipientKey, Chat>{};
    for (final recipient in included) {
      final selected = recipient.target.chat;
      if (selected == null) continue;
      final stored = await loadChat(selected.chatId);
      if (stored == null ||
          stored.isDetachedArchive ||
          !sameNormalizedAddressValue(stored.accountJid, selected.accountJid) ||
          !sameNormalizedAddressValue(stored.peerJid, selected.peerJid) ||
          !sameNormalizedAddressValue(stored.accountJid, account) ||
          !sameNormalizedAddressValue(
            stored.peerJid,
            recipient.target.composeAddress,
          )) {
        throw XmppMessageException();
      }
      boundChats[recipient.recipientKey] = stored;
    }
    final resolved = <ComposerRecipient>[];
    final destinations = <(MessageTransport, String)>{};
    for (final recipient in included) {
      final peer = recipient.target.composeAddress?.toLowerCase();
      final transport = recipient.target.configuredTransport;
      if (peer == null || transport == null) throw XmppMessageException();
      final bound = boundChats[recipient.recipientKey];
      if (isAxichatWelcomeThreadJid(peer) &&
          (!transport.isXmpp || !sameBareAddress(account, myJid))) {
        throw XmppMessageException();
      }
      final Chat conversation;
      if (bound != null) {
        if (bound.isXmppRoom &&
            (source is! ExistingSendConversation ||
                source.chatId != bound.chatId ||
                included.length != 1 ||
                !transport.isXmpp ||
                account != normalizedBareAddressValue(myJid))) {
          throw XmppMessageException();
        }
        conversation = bound;
      } else {
        if (transport.isXmpp &&
            await isKnownXmppRoom(accountJid: account, peerJid: peer)) {
          throw XmppMessageException();
        }
        conversation = switch (transport) {
          MessageTransport.xmpp => await ensureXmppChatForPeer(
            accountJid: account,
            peerJid: peer,
            provisional: true,
          ),
          MessageTransport.email =>
            emailService == null
                ? throw XmppMessageException()
                : await emailService.ensureChatForAccountAddress(
                    accountAddress: account,
                    address: peer,
                    displayName: recipient.target.providedDisplayName,
                    provisional: true,
                  ),
        };
      }
      final stored = await loadChat(conversation.chatId);
      if (stored == null ||
          stored.isDetachedArchive ||
          (stored.isXmppRoom && bound?.isXmppRoom != true) ||
          normalizedAddressValue(stored.accountJid) != account ||
          normalizedAddressValue(stored.peerJid) != peer) {
        throw XmppMessageException();
      }
      final target = Contact.chat(chat: stored, transport: transport);
      if (!sameNormalizedAddressValue(target.composeAddress, peer) ||
          !destinations.add((transport, stored.chatId))) {
        throw XmppMessageException();
      }
      resolved.add(recipient.withTarget(target));
    }
    return List.unmodifiable(resolved);
  }
}
