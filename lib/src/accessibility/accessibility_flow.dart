// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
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
  draftDiscardFailed,
  draftSentClearFailed,
  draftPartialSend;

  String label(AppLocalizations l10n) => switch (this) {
    jidInputInvalid => l10n.jidInputInvalid,
    inviteUpdateFailed => l10n.accessibilityInviteUpdateFailed,
    draftNoRecipients => l10n.draftNoRecipients,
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
    draftDiscardFailed => l10n.draftDiscardFailed,
    draftSentClearFailed => l10n.draftSentClearFailed,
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
  static const Object _unset = Object();

  const AccessibilityStepEntry({
    required this.kind,
    this.purpose,
    this.recipients = const <AccessibilityContact>[],
    this.addingRecipient = false,
    this.draftId,
    this.draftCausalToken,
    this.authoritativeDraftRecipients =
        const <ComposerRecipientKey, DraftRecipientData>{},
    this.savedComposerText = '',
    this.savedRecipientKeys = const <String>[],
  });

  final AccessibilityStepKind kind;
  final AccessibilityFlowPurpose? purpose;
  final List<AccessibilityContact> recipients;
  final bool addingRecipient;
  final int? draftId;
  final DraftCausalToken? draftCausalToken;
  final Map<ComposerRecipientKey, DraftRecipientData>
  authoritativeDraftRecipients;
  final String savedComposerText;
  final List<String> savedRecipientKeys;

  bool hasComposerChanges(String composerText) {
    return composerText != savedComposerText ||
        !listEquals(
          recipients
              .map((recipient) => recipient.recipientKey)
              .toList(growable: false),
          savedRecipientKeys,
        );
  }

  AccessibilityStepEntry copyWith({
    AccessibilityStepKind? kind,
    AccessibilityFlowPurpose? purpose,
    List<AccessibilityContact>? recipients,
    bool? addingRecipient,
    Object? draftId = _unset,
    Object? draftCausalToken = _unset,
    Map<ComposerRecipientKey, DraftRecipientData>? authoritativeDraftRecipients,
    String? savedComposerText,
    List<String>? savedRecipientKeys,
  }) => AccessibilityStepEntry(
    kind: kind ?? this.kind,
    purpose: purpose ?? this.purpose,
    recipients: recipients ?? this.recipients,
    addingRecipient: addingRecipient ?? this.addingRecipient,
    draftId: draftId == _unset ? this.draftId : draftId as int?,
    draftCausalToken: draftCausalToken == _unset
        ? this.draftCausalToken
        : draftCausalToken as DraftCausalToken?,
    authoritativeDraftRecipients:
        authoritativeDraftRecipients ?? this.authoritativeDraftRecipients,
    savedComposerText: savedComposerText ?? this.savedComposerText,
    savedRecipientKeys: savedRecipientKeys ?? this.savedRecipientKeys,
  );

  @override
  List<Object?> get props => [
    kind,
    purpose,
    recipients,
    addingRecipient,
    draftId,
    draftCausalToken,
    authoritativeDraftRecipients,
    savedComposerText,
    savedRecipientKeys,
  ];
}

enum AccessibilityContactSource { chat, roster, manual }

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
