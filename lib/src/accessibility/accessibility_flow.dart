// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';

enum AccessibilityStepKind {
  root,
  contactPicker,
  composer,
  unread,
  invites,
  newContact,
  chatMessages,
  conversation,
}

enum AccessibilityFlowPurpose {
  sendMessage,
  openChat,
  reviewUnread,
  reviewInvites,
}

enum AccessibilityMenuItemKind {
  navigate,
  command,
  selectContact,
  inviteDecision,
  dismissHighlight,
  input,
  readOnly,
}

enum AccessibilityActionStatus {
  discardWarning,
  draftLoaded,
  inviteAccepted,
  inviteDismissed,
  draftSaved,
  draftSent;

  String label(AppLocalizations l10n) => switch (this) {
    discardWarning => l10n.accessibilityDiscardWarning,
    draftLoaded => l10n.accessibilityDraftLoaded,
    inviteAccepted => l10n.accessibilityInviteAccepted,
    inviteDismissed => l10n.accessibilityInviteDismissed,
    draftSaved => l10n.draftSaved,
    draftSent => l10n.draftSent,
  };

  bool get isSuccess => switch (this) {
    inviteAccepted || inviteDismissed || draftSaved || draftSent => true,
    discardWarning || draftLoaded => false,
  };
}

enum AccessibilityActionError {
  jidInputInvalid,
  inviteUpdateFailed,
  draftNoRecipients,
  recipientProtocolConflict,
  draftNoContent,
  messageXmppContentTooLong,
  messageEmailSubjectTooLong,
  draftRecipientsUnavailable,
  draftEmailUnavailable,
  draftSaveFailed,
  draftConflict,
  draftSendConflict,
  draftSendInProgress,
  draftSendFailed,
  externalSendingUnavailable,
  draftDiscardFailed,
  draftSentClearFailed,
  draftLocalRecordFailed,
  draftPartialSend;

  String label(AppLocalizations l10n) => switch (this) {
    jidInputInvalid => l10n.jidInputInvalid,
    inviteUpdateFailed => l10n.accessibilityInviteUpdateFailed,
    draftNoRecipients => l10n.draftNoRecipients,
    recipientProtocolConflict => l10n.recipientProtocolConflict,
    draftNoContent => l10n.draftValidationNoContent,
    messageXmppContentTooLong => l10n.messageXmppContentTooLong,
    messageEmailSubjectTooLong => l10n.messageEmailSubjectTooLong,
    draftRecipientsUnavailable => l10n.chatComposerDraftRecipientsUnavailable,
    draftEmailUnavailable => l10n.chatComposerEmailRecipientUnavailable,
    draftSaveFailed => l10n.chatDraftSaveFailed,
    draftConflict => l10n.draftConflictChanged,
    draftSendConflict => l10n.draftConflictSendBlocked,
    draftSendInProgress => l10n.draftSendInProgress,
    draftSendFailed => l10n.draftSendFailed,
    externalSendingUnavailable => l10n.conversationAccountPlanRestricted,
    draftDiscardFailed => l10n.draftDiscardFailed,
    draftSentClearFailed => l10n.draftSentClearFailed,
    draftLocalRecordFailed => l10n.emailSubmissionLocalRecordFailed,
    draftPartialSend => l10n.draftPartialSendNotice,
  };
}

sealed class AccessibilityChatStatus extends Equatable {
  const AccessibilityChatStatus();

  @override
  List<Object?> get props => const [];
}

class AccessibilityChatStatusIncomingMessage extends AccessibilityChatStatus {
  const AccessibilityChatStatusIncomingMessage({
    required this.sender,
    required this.isSelf,
    required this.timestamp,
  });

  final Contact? sender;
  final bool? isSelf;
  final DateTime? timestamp;

  @override
  List<Object?> get props => [sender, isSelf, timestamp];
}

class AccessibilityMenuSection extends Equatable {
  const AccessibilityMenuSection({
    required this.id,
    required this.title,
    required this.items,
  });

  final String id;
  final String? title;
  final List<AccessibilityMenuItem> items;

  @override
  List<Object?> get props => [id, title, items];
}

class AccessibilityMenuItem extends Equatable {
  const AccessibilityMenuItem({
    required this.id,
    required this.label,
    required this.kind,
    required this.action,
    this.description,
    this.icon,
    this.highlight = false,
    this.destructive = false,
    this.badge,
    this.dismissId,
    this.disabled = false,
    this.message,
    this.attachment,
    this.attachmentLabel,
    this.senderLabel,
    this.timestampLabel,
    this.showMetadata = false,
  });

  final String id;
  final String label;
  final AccessibilityMenuItemKind kind;
  final AccessibilityMenuAction action;
  final String? description;
  final IconData? icon;
  final bool highlight;
  final bool destructive;
  final int? badge;
  final String? dismissId;
  final bool disabled;
  final Message? message;
  final FileMetadataData? attachment;
  final String? attachmentLabel;
  final String? senderLabel;
  final String? timestampLabel;
  final bool showMetadata;

  @override
  List<Object?> get props => [
    id,
    label,
    kind,
    description,
    icon,
    highlight,
    destructive,
    badge,
    dismissId,
    disabled,
    message,
    attachment,
    attachmentLabel,
    senderLabel,
    timestampLabel,
    showMetadata,
  ];
}

sealed class AccessibilityMenuAction extends Equatable {
  const AccessibilityMenuAction();
}

class AccessibilityNavigateAction extends AccessibilityMenuAction {
  const AccessibilityNavigateAction({required this.step, this.purpose});

  final AccessibilityStepKind step;
  final AccessibilityFlowPurpose? purpose;

  @override
  List<Object?> get props => [step, purpose];
}

enum AccessibilityCommand {
  openChat,
  continueLinkedChat,
  addRecipient,
  backToContacts,
  closeMenu,
  confirmNewContact,
  resumeDraft,
}

class AccessibilityCommandAction extends AccessibilityMenuAction {
  const AccessibilityCommandAction({
    required this.command,
    this.contact,
    this.draft,
    this.transport,
  });

  final AccessibilityCommand command;
  final AccessibilityContact? contact;
  final Draft? draft;
  final MessageTransport? transport;

  @override
  List<Object?> get props => [command, contact, draft, transport];
}

class AccessibilitySelectContactAction extends AccessibilityMenuAction {
  const AccessibilitySelectContactAction({required this.contact});

  final AccessibilityContact contact;

  @override
  List<Object?> get props => [contact];
}

class AccessibilityInviteDecisionAction extends AccessibilityMenuAction {
  const AccessibilityInviteDecisionAction({
    required this.invite,
    required this.accept,
  });

  final Invite invite;
  final bool accept;

  @override
  List<Object?> get props => [invite, accept];
}

class AccessibilityDismissHighlightAction extends AccessibilityMenuAction {
  const AccessibilityDismissHighlightAction({required this.highlightId});

  final String highlightId;

  @override
  List<Object?> get props => [highlightId];
}

class AccessibilityNoopAction extends AccessibilityMenuAction {
  const AccessibilityNoopAction();

  @override
  List<Object?> get props => const [];
}

enum AccessibilityContactSource { chat, roster, manual }

extension AccessibilityMessageIdentity on Message {
  String? get accessibilitySenderAddress => isEmailBacked
      ? validatedEmailAddress(senderJid)
      : validatedBareAddress(senderJid);

  bool? isFromAccessibilityChatOwner(Chat? chat) {
    if (chat == null ||
        chat.chatId != chatId ||
        accessibilitySenderAddress == null) {
      return null;
    }
    final owner = isEmailBacked
        ? validatedEmailAddress(chat.accountJid)
        : validatedAccountAddress(chat.accountJid);
    return owner == null ? null : isFromAccount(owner);
  }
}

extension AccessibilityContactLabels on Iterable<AccessibilityContact> {
  String draftRecipientLabel(
    DraftRecipientData recipient,
    AppLocalizations l10n,
  ) {
    if (recipient.kind == DraftRecipientKind.legacy) {
      final id = recipient.displayAddress.trim();
      for (final contact in this) {
        if (contact.chatId == id) {
          return contact.target.localizedDisplayName(l10n);
        }
      }
      if (isInternalArchiveStorageJid(id)) {
        return l10n.accessibilityUnknownContact;
      }
      if (validatedEmailAddress(id) != null) return id;
      if (recipient.transport != MessageTransport.email) {
        final peer = MessageTransport.xmpp.addressKey(id);
        if (peer != null &&
            (validatedAccountAddress(peer) != null ||
                isAxiImServerAnnouncementJid(peer))) {
          return peer;
        }
      }
      return l10n.accessibilityUnknownContact;
    }
    final account = switch ((recipient.kind, recipient.transport)) {
      (DraftRecipientKind.xmpp, MessageTransport.xmpp) => recipient.accountJid,
      (DraftRecipientKind.email, MessageTransport.email) =>
        recipient.accountAddress,
      _ => null,
    };
    if (account == null) return recipient.displayAddress;
    for (final contact in this) {
      final chat = contact.target.chat;
      if (chat == null ||
          chat.isDetachedArchive ||
          !sameNormalizedAddressValue(chat.accountJid, account) ||
          !sameNormalizedAddressValue(chat.peerJid, recipient.displayAddress)) {
        continue;
      }
      if (recipient.kind == DraftRecipientKind.xmpp
          ? chat.defaultTransport.isXmpp
          : chat.type == ChatType.chat) {
        return chat.localizedDisplayName(l10n);
      }
    }
    return recipient.displayAddress;
  }

  ({bool? isSelf, Contact? contact}) senderFor(Message message, Chat? chat) =>
      AccessibilitySenderLookup._single(this, chat).senderFor(message);
}

final class AccessibilitySenderLookup {
  AccessibilitySenderLookup(this._contacts, this._chat)
    : _singleMessage = false;

  AccessibilitySenderLookup._single(this._contacts, this._chat)
    : _singleMessage = true;

  final bool _singleMessage;
  final Iterable<AccessibilityContact> _contacts;
  final Chat? _chat;
  late final Iterator<AccessibilityContact> _remaining = _contacts.iterator;
  late final Map<String, Contact> _senders = {};

  ({bool? isSelf, Contact? contact}) senderFor(Message message) {
    final isSelf = message.isFromAccessibilityChatOwner(_chat);
    return (
      isSelf: isSelf,
      contact: isSelf == false ? _incomingSenderFor(message) : null,
    );
  }

  Contact? _incomingSenderFor(Message message) {
    final sender = message.accessibilitySenderAddress;
    if (sender == null) return null;
    final key = normalizedAddressValue(sender);
    final match = _senders[key];
    if (match?.chat?.chatId == message.chatId) return match;

    while (_remaining.moveNext()) {
      final contact = _remaining.current;
      final address = normalizedAddressValue(contact.address);
      if (address == null || (_singleMessage && address != key)) continue;
      final chat = contact.target.chat;
      if (chat?.chatId == message.chatId) {
        if (_senders[address]?.chat?.chatId != message.chatId) {
          _senders[address] = contact.target;
        }
        if (address == key) return _senders[address];
      } else if (chat == null ||
          (!chat.isSelfChat &&
              sameNormalizedAddressValue(chat.accountJid, _chat?.accountJid))) {
        _senders[address] ??= contact.target;
      }
    }
    return _senders[key] ?? Contact.address(address: sender);
  }
}

class AccessibilityContact extends Equatable {
  const AccessibilityContact({
    required this.recipient,
    required this.subtitle,
    required this.source,
    required this.unreadCount,
  });

  final ComposerRecipient recipient;
  final String? subtitle;
  final AccessibilityContactSource source;
  final int unreadCount;

  Contact get target => recipient.target;

  String get address {
    final chat = target.chat;
    if (chat != null) {
      if (chat.defaultTransport.isXmpp) {
        final peerJid = validatedBareAddress(chat.peerJid);
        if (peerJid == null) {
          throw StateError('XMPP chat ${chat.chatId} has no peer JID.');
        }
        return peerJid;
      }
      return chat.antiAbuseTargetAddress;
    }
    final address = target.normalizedOrResolvedAddress;
    if (address == null || address.isEmpty) {
      throw StateError('Accessibility recipient has no protocol address.');
    }
    return address;
  }

  String? get chatId => target.chatId;

  String get displayName => target.displayName;

  EncryptionProtocol get encryptionProtocol => target.encryptionProtocol;

  ChatType get chatType => target.chatType;

  MessageTransport? get transport => target.configuredTransport;

  bool get isGroup => target.chatType == ChatType.groupChat;

  String get recipientKey => recipient.recipientKey.value;

  bool get hasUnread => unreadCount > 0;

  bool get sendsViaXmpp =>
      chatType != ChatType.chat || transport?.isXmpp == true;

  bool isLinkedChat(String principalJid) {
    final chat = target.chat;
    return chat != null && chat.isLinkedChat(principalJid);
  }

  AccessibilityContact copyWith({
    ComposerRecipient? recipient,
    String? subtitle,
    AccessibilityContactSource? source,
    int? unreadCount,
  }) => AccessibilityContact(
    recipient: recipient ?? this.recipient,
    subtitle: subtitle ?? this.subtitle,
    source: source ?? this.source,
    unreadCount: unreadCount ?? this.unreadCount,
  );

  @override
  List<Object?> get props => [recipient, subtitle, source, unreadCount];
}
