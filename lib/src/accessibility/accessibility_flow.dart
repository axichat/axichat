// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/transport.dart';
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
}

enum AccessibilityActionError { jidInputInvalid, inviteUpdateFailed }

sealed class AccessibilityChatStatus extends Equatable {
  const AccessibilityChatStatus();

  @override
  List<Object?> get props => const [];
}

class AccessibilityChatStatusMessageSent extends AccessibilityChatStatus {
  const AccessibilityChatStatusMessageSent();
}

class AccessibilityChatStatusDraftSaved extends AccessibilityChatStatus {
  const AccessibilityChatStatusDraftSaved();
}

class AccessibilityChatStatusIncomingMessage extends AccessibilityChatStatus {
  const AccessibilityChatStatusIncomingMessage({
    required this.senderJid,
    required this.senderDisplayName,
    required this.isSelf,
    required this.timestamp,
  });

  final String senderJid;
  final String senderDisplayName;
  final bool isSelf;
  final DateTime? timestamp;

  @override
  List<Object?> get props => [senderJid, senderDisplayName, isSelf, timestamp];
}

sealed class AccessibilityChatError extends Equatable {
  const AccessibilityChatError();

  @override
  List<Object?> get props => const [];
}

class AccessibilityChatErrorMissingContent extends AccessibilityChatError {
  const AccessibilityChatErrorMissingContent();
}

class AccessibilityChatErrorSendFailures extends AccessibilityChatError {
  const AccessibilityChatErrorSendFailures({
    required this.failureCount,
    required this.failures,
  });

  final int failureCount;
  final List<String> failures;

  @override
  List<Object?> get props => [failureCount, failures];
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
  final String? badge;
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
    this.body,
    this.recipients,
    this.contact,
    this.highlightId,
    this.draft,
    this.transport,
  });

  final AccessibilityCommand command;
  final String? body;
  final List<AccessibilityContact>? recipients;
  final AccessibilityContact? contact;
  final String? highlightId;
  final Draft? draft;
  final MessageTransport? transport;

  @override
  List<Object?> get props => [
    command,
    body,
    recipients,
    contact,
    highlightId,
    draft,
    transport,
  ];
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

class AccessibilityStepEntry extends Equatable {
  const AccessibilityStepEntry({
    required this.kind,
    this.purpose,
    this.recipients = const <AccessibilityContact>[],
    this.addingRecipient = false,
    this.draftId,
  });

  final AccessibilityStepKind kind;
  final AccessibilityFlowPurpose? purpose;
  final List<AccessibilityContact> recipients;
  final bool addingRecipient;
  final int? draftId;

  bool get isReadOnlyLinkedHistory =>
      (kind == AccessibilityStepKind.chatMessages ||
          kind == AccessibilityStepKind.conversation) &&
      recipients.length == 1 &&
      recipients.single.isLinkedXmppThread;

  AccessibilityStepEntry copyWith({
    AccessibilityStepKind? kind,
    AccessibilityFlowPurpose? purpose,
    List<AccessibilityContact>? recipients,
    bool? addingRecipient,
    int? draftId,
  }) => AccessibilityStepEntry(
    kind: kind ?? this.kind,
    purpose: purpose ?? this.purpose,
    recipients: recipients ?? this.recipients,
    addingRecipient: addingRecipient ?? this.addingRecipient,
    draftId: draftId ?? this.draftId,
  );

  @override
  List<Object?> get props => [
    kind,
    purpose,
    recipients,
    addingRecipient,
    draftId,
  ];
}

enum AccessibilityContactSource { chat, roster, manual }

class AccessibilityContact extends Equatable {
  const AccessibilityContact({
    required this.jid,
    required this.displayName,
    required this.subtitle,
    required this.source,
    required this.encryptionProtocol,
    required this.chatType,
    required this.unreadCount,
    required this.transport,
    this.isGroup = false,
    this.isLinkedXmppThread = false,
    this.recipientJid,
  });

  final String jid;
  final String displayName;
  final String? subtitle;
  final AccessibilityContactSource source;
  final EncryptionProtocol encryptionProtocol;
  final ChatType chatType;
  final int unreadCount;
  final MessageTransport transport;
  final bool isGroup;
  final bool isLinkedXmppThread;
  final String? recipientJid;

  String get wireJid => recipientJid ?? jid;

  bool get hasUnread => unreadCount > 0;

  bool get sendsViaXmpp =>
      chatType != ChatType.chat || transport == MessageTransport.xmpp;

  AccessibilityContact copyWith({
    String? displayName,
    String? subtitle,
    AccessibilityContactSource? source,
    EncryptionProtocol? encryptionProtocol,
    ChatType? chatType,
    int? unreadCount,
    bool? isGroup,
    bool? isLinkedXmppThread,
    MessageTransport? transport,
    String? recipientJid,
  }) => AccessibilityContact(
    jid: jid,
    displayName: displayName ?? this.displayName,
    subtitle: subtitle ?? this.subtitle,
    source: source ?? this.source,
    encryptionProtocol: encryptionProtocol ?? this.encryptionProtocol,
    chatType: chatType ?? this.chatType,
    unreadCount: unreadCount ?? this.unreadCount,
    transport: transport ?? this.transport,
    isGroup: isGroup ?? this.isGroup,
    isLinkedXmppThread: isLinkedXmppThread ?? this.isLinkedXmppThread,
    recipientJid: recipientJid ?? this.recipientJid,
  );

  @override
  List<Object?> get props => [
    jid,
    displayName,
    subtitle,
    source,
    encryptionProtocol,
    chatType,
    unreadCount,
    transport,
    isGroup,
    isLinkedXmppThread,
    recipientJid,
  ];
}
