// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/accessibility/bloc/accessibility_action_bloc.dart';
import 'package:axichat/src/accessibility/bloc/accessibility_chat_bloc.dart';
import 'package:axichat/src/accessibility/view/shortcut_hint.dart';
import 'package:axichat/src/accessibility/accessibility_flow.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/chat/view/composer/attachment_preview.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart'
    show AxiDisabledActionFeedback;
import 'package:axichat/src/common/ui/ui.dart' as axi_ui;
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_conflict_dialog.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:equatable/equatable.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as widgets;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'accessibility_menu_state.dart';

extension AccessibilityChatStatusL10n on AccessibilityChatStatus {
  String label(AppLocalizations l10n) => switch (this) {
    AccessibilityChatStatusIncomingMessage(
      :final sender,
      :final isSelf,
      :final timestamp,
    ) =>
      l10n.accessibilityIncomingMessageStatus(
        _accessibilitySenderLabel(l10n, isSelf, sender),
        _formatAccessibilityTimestamp(l10n, timestamp),
      ),
  };
}

String _accessibilitySenderLabel(
  AppLocalizations l10n,
  bool? isSelf,
  Contact? sender,
) => switch (isSelf) {
  true => l10n.chatSenderYou,
  false => sender?.localizedDisplayName(l10n) ?? l10n.unknownSenderTitle,
  null => l10n.unknownSenderTitle,
};

String _formatAccessibilityTimestamp(
  AppLocalizations l10n,
  DateTime? timestamp,
) {
  final safe = timestamp ?? DateTime.now();
  return DateFormat.yMMMd(l10n.localeName).add_jm().format(safe);
}

String _stepLabelFor(BuildContext context, _AccessibilityStepEntry entry) {
  final l10n = context.l10n;
  switch (entry.kind) {
    case AccessibilityStepKind.root:
      return l10n.accessibilityActionsLabel;
    case AccessibilityStepKind.contactPicker:
      return l10n.accessibilityChooseContact;
    case AccessibilityStepKind.composer:
      return l10n.chatComposerMessageHint;
    case AccessibilityStepKind.unread:
      return l10n.accessibilityUnreadConversations;
    case AccessibilityStepKind.invites:
      return l10n.accessibilityPendingInvites;
    case AccessibilityStepKind.newContact:
      return l10n.accessibilityStartNewAddress;
    case AccessibilityStepKind.chatMessages:
      final name = entry.recipients.isNotEmpty
          ? entry.recipients.first.target.localizedDisplayName(l10n)
          : '';
      return name.isNotEmpty
          ? l10n.accessibilityMessagesWithContact(name)
          : l10n.accessibilityMessagesTitle;
    case AccessibilityStepKind.conversation:
      final conversationName = entry.recipients.isNotEmpty
          ? entry.recipients.first.target.localizedDisplayName(l10n)
          : '';
      return conversationName.isNotEmpty
          ? l10n.accessibilityConversationWith(conversationName)
          : l10n.accessibilityConversationLabel;
  }
}

bool _isChatStep(_AccessibilityStepEntry entry) {
  return entry.kind == AccessibilityStepKind.chatMessages ||
      entry.kind == AccessibilityStepKind.conversation ||
      entry.kind == AccessibilityStepKind.composer;
}

String? _activeConversationIdFor(_AccessibilityStepEntry entry) {
  if (entry.kind != AccessibilityStepKind.chatMessages &&
      entry.kind != AccessibilityStepKind.conversation) {
    return null;
  }
  return entry.conversationId;
}

int _unreadCountFor(
  List<AccessibilityContact> contacts,
  String conversationId,
) {
  for (final contact in contacts) {
    if (contact.recipientKey == conversationId) {
      return contact.unreadCount;
    }
  }
  return 0;
}

String? _contactSubtitleFor(
  BuildContext context,
  AccessibilityContact contact,
) {
  final chat = contact.target.chat;
  if (chat != null) {
    return '${chat.peerJid} · ${context.l10n.conversationSendingAccount}: ${chat.accountJid}';
  }
  final subtitle = contact.subtitle;
  if (subtitle != null && subtitle.isNotEmpty) {
    return subtitle;
  }
  if (contact.source == AccessibilityContactSource.manual) {
    return context.l10n.chatsFilterNonContacts;
  }
  return subtitle;
}

String? _actionStatusLabel(
  BuildContext context,
  AccessibilityActionStatus? status,
) => status?.label(context.l10n);

String? _actionErrorLabel(
  BuildContext context,
  AccessibilityActionError? error,
) => error?.label(context.l10n);

String? _chatStatusLabel(
  BuildContext context,
  AccessibilityChatStatus? status,
) => status?.label(context.l10n);

List<AccessibilityMenuSection> _sectionsFor(
  BuildContext context,
  _AccessibilityMenuState state, {
  AccessibilityChatState? chatState,
}) {
  final entry = state.stack.last;
  switch (entry.kind) {
    case AccessibilityStepKind.root:
      return _rootSectionsFor(context, state);
    case AccessibilityStepKind.contactPicker:
      final purpose = entry.purpose ?? AccessibilityFlowPurpose.openChat;
      return _contactSectionsFor(context, state, purpose);
    case AccessibilityStepKind.unread:
      return _unreadSectionsFor(context, state);
    case AccessibilityStepKind.invites:
      return _inviteSectionsFor(context, state);
    case AccessibilityStepKind.composer:
      return _conversationSectionsFor(
        context,
        state,
        entry,
        chatState: chatState,
      );
    case AccessibilityStepKind.newContact:
      return _newContactSectionsFor(context, state);
    case AccessibilityStepKind.chatMessages:
      return _conversationSectionsFor(
        context,
        state,
        entry,
        chatState: chatState,
      );
    case AccessibilityStepKind.conversation:
      return _conversationSectionsFor(
        context,
        state,
        entry,
        chatState: chatState,
      );
  }
}

List<AccessibilityMenuSection> _rootSectionsFor(
  BuildContext context,
  _AccessibilityMenuState state,
) {
  final l10n = context.l10n;
  final sections = <AccessibilityMenuSection>[];
  final totalUnread = state.contacts.fold<int>(
    0,
    (count, contact) =>
        contact.unreadCount > 0 ? count + contact.unreadCount : count,
  );

  final summaryDismissId = 'unread-summary-$totalUnread';
  sections.add(
    AccessibilityMenuSection(
      id: 'actions',
      title: l10n.accessibilityActionsTitle,
      items: [
        AccessibilityMenuItem(
          id: 'action-start-chat',
          label: l10n.accessibilityStartNewChat,
          description: l10n.accessibilityStartNewChatDescription,
          kind: AccessibilityMenuItemKind.navigate,
          action: const AccessibilityNavigateAction(
            step: AccessibilityStepKind.contactPicker,
            purpose: AccessibilityFlowPurpose.sendMessage,
          ),
          icon: Icons.add_comment_outlined,
        ),
        AccessibilityMenuItem(
          id: 'action-unread',
          label: l10n.accessibilityReadNewMessages,
          description: l10n.accessibilityUnreadSummaryDescription,
          kind: AccessibilityMenuItemKind.navigate,
          action: const AccessibilityNavigateAction(
            step: AccessibilityStepKind.unread,
            purpose: AccessibilityFlowPurpose.reviewUnread,
          ),
          icon: Icons.mark_chat_unread_outlined,
          badge: totalUnread > 0 ? totalUnread.toString() : null,
          highlight:
              totalUnread > 0 &&
              !state.dismissedHighlights.contains(summaryDismissId),
          dismissId: totalUnread > 0 ? summaryDismissId : null,
        ),
      ],
    ),
  );

  if (state.invites.isNotEmpty) {
    sections.addAll(_inviteSectionsFor(context, state));
  }

  final chatItems = state.contacts
      .where((contact) => contact.source == AccessibilityContactSource.chat)
      .map(
        (contact) => AccessibilityMenuItem(
          id: 'chat-${contact.recipientKey}',
          label: contact.target.localizedDisplayName(l10n),
          description: _contactSubtitleFor(context, contact),
          kind: AccessibilityMenuItemKind.command,
          action: AccessibilityCommandAction(
            command: AccessibilityCommand.openChat,
            contact: contact,
          ),
          icon: contact.isGroup
              ? Icons.groups_2_outlined
              : Icons.chat_bubble_outline,
          badge: contact.unreadCount > 0
              ? contact.unreadCount.toString()
              : null,
        ),
      )
      .toList();

  sections.add(
    AccessibilityMenuSection(
      id: 'chats',
      title: l10n.homeTabChats,
      items: chatItems.isEmpty
          ? [
              AccessibilityMenuItem(
                id: 'chats-empty',
                label: l10n.chatsEmptyList,
                description: '',
                kind: AccessibilityMenuItemKind.readOnly,
                action: const AccessibilityNoopAction(),
              ),
            ]
          : chatItems,
    ),
  );

  if (state.drafts.isNotEmpty) {
    sections.add(
      AccessibilityMenuSection(
        id: 'drafts',
        title: l10n.homeTabDrafts,
        items: _draftMenuItemsFor(context, state, state.drafts),
      ),
    );
  }

  return sections;
}

List<AccessibilityMenuItem> _draftMenuItemsFor(
  BuildContext context,
  _AccessibilityMenuState state,
  List<Draft> drafts,
) {
  final l10n = context.l10n;
  return drafts.take(10).map((draft) {
    final recipientsLabel = draft.recipients.values
        .map((recipient) => state.contacts.draftRecipientLabel(recipient, l10n))
        .join(', ');
    final label = recipientsLabel.isEmpty
        ? l10n.accessibilityDraftLabel(draft.id)
        : l10n.accessibilityDraftLabelWithRecipients(recipientsLabel);
    return AccessibilityMenuItem(
      id: 'draft-${draft.id}',
      label: label,
      description: _draftDescriptionFor(l10n, draft, recipientsLabel),
      kind: AccessibilityMenuItemKind.command,
      action: AccessibilityCommandAction(
        command: AccessibilityCommand.resumeDraft,
        draft: draft,
      ),
      icon: Icons.note_outlined,
    );
  }).toList();
}

String _draftDescriptionFor(
  AppLocalizations l10n,
  Draft draft,
  String recipientsLabel,
) {
  final body = (draft.body ?? '').trim();
  final preview = body.isEmpty
      ? l10n.accessibilityMessageNoContent
      : (body.length > 80 ? '${body.substring(0, 80)}…' : body);
  if (recipientsLabel.isEmpty) return preview;
  return l10n.accessibilityDraftPreview(recipientsLabel, preview);
}

List<AccessibilityMenuSection> _contactSectionsFor(
  BuildContext context,
  _AccessibilityMenuState state,
  AccessibilityFlowPurpose purpose,
) {
  final l10n = context.l10n;
  final description = purpose == AccessibilityFlowPurpose.sendMessage
      ? l10n.chatComposerMessageHint
      : l10n.chatSearchMessages;
  final contacts = purpose == AccessibilityFlowPurpose.sendMessage
      ? state.data.sendableContacts
      : state.contacts;
  final items = contacts
      .map(
        (contact) => AccessibilityMenuItem(
          id: 'contact-${contact.recipientKey}',
          label:
              purpose == AccessibilityFlowPurpose.sendMessage &&
                  contact.target.chat?.isSelfChat == true
              ? contact.target.providedDisplayName ?? contact.address
              : contact.target.localizedDisplayName(l10n),
          description: _contactSubtitleFor(context, contact),
          kind: purpose == AccessibilityFlowPurpose.sendMessage
              ? AccessibilityMenuItemKind.selectContact
              : AccessibilityMenuItemKind.command,
          action: purpose == AccessibilityFlowPurpose.sendMessage
              ? AccessibilitySelectContactAction(contact: contact)
              : AccessibilityCommandAction(
                  command: AccessibilityCommand.openChat,
                  contact: contact,
                ),
          icon: contact.isGroup ? Icons.groups_outlined : Icons.person_outline,
          badge: contact.unreadCount > 0
              ? contact.unreadCount.toString()
              : null,
        ),
      )
      .toList();
  if (purpose == AccessibilityFlowPurpose.sendMessage) {
    items.add(
      AccessibilityMenuItem(
        id: 'new-contact',
        label: l10n.accessibilityStartChat,
        description: l10n.accessibilityStartChatHint,
        kind: AccessibilityMenuItemKind.navigate,
        action: const AccessibilityNavigateAction(
          step: AccessibilityStepKind.newContact,
          purpose: AccessibilityFlowPurpose.sendMessage,
        ),
        icon: Icons.create,
      ),
    );
  }
  return [
    AccessibilityMenuSection(id: 'contacts', title: description, items: items),
  ];
}

List<AccessibilityMenuSection> _unreadSectionsFor(
  BuildContext context,
  _AccessibilityMenuState state,
) {
  final l10n = context.l10n;
  final items = state.contacts.where((contact) => contact.unreadCount > 0).map((
    contact,
  ) {
    final dismissId = 'unread-${contact.recipientKey}-${contact.unreadCount}';
    return AccessibilityMenuItem(
      id: 'unread-${contact.recipientKey}',
      label: contact.target.localizedDisplayName(l10n),
      description: _unreadDescriptionFor(context, contact),
      kind: AccessibilityMenuItemKind.command,
      action: AccessibilityCommandAction(
        command: AccessibilityCommand.openChat,
        contact: contact,
      ),
      icon: Icons.mark_chat_unread_outlined,
      badge: contact.unreadCount.toString(),
      highlight: !state.dismissedHighlights.contains(dismissId),
      dismissId: dismissId,
    );
  }).toList();
  if (items.isEmpty) {
    items.add(
      AccessibilityMenuItem(
        id: 'unread-none',
        label: l10n.accessibilityUnreadEmpty,
        description: '',
        kind: AccessibilityMenuItemKind.command,
        action: const AccessibilityCommandAction(
          command: AccessibilityCommand.closeMenu,
        ),
        icon: Icons.mark_chat_unread_outlined,
        disabled: true,
      ),
    );
  }
  return [
    AccessibilityMenuSection(
      id: 'unread',
      title: l10n.accessibilityReadNewMessages,
      items: items,
    ),
  ];
}

List<AccessibilityMenuSection> _inviteSectionsFor(
  BuildContext context,
  _AccessibilityMenuState state,
) {
  final l10n = context.l10n;
  final items = <AccessibilityMenuItem>[];
  for (final invite in state.invites) {
    final dismissId = 'invite-${invite.accountJid}/${invite.jid}';
    items.addAll([
      AccessibilityMenuItem(
        id: 'invite-accept-${invite.accountJid}/${invite.jid}',
        label: l10n.accessibilityAcceptInvite,
        description: l10n.commonLabeledValue(invite.jid, invite.accountJid),
        kind: AccessibilityMenuItemKind.inviteDecision,
        action: AccessibilityInviteDecisionAction(invite: invite, accept: true),
        icon: Icons.person_add_alt,
        highlight: !state.dismissedHighlights.contains(dismissId),
        dismissId: dismissId,
      ),
      AccessibilityMenuItem(
        id: 'invite-reject-${invite.accountJid}/${invite.jid}',
        label: l10n.accessibilityInviteDismissed,
        description: l10n.commonLabeledValue(invite.jid, invite.accountJid),
        kind: AccessibilityMenuItemKind.inviteDecision,
        action: AccessibilityInviteDecisionAction(
          invite: invite,
          accept: false,
        ),
        icon: Icons.person_off_outlined,
        destructive: true,
        highlight: !state.dismissedHighlights.contains(dismissId),
        dismissId: dismissId,
      ),
    ]);
  }
  if (items.isEmpty) {
    items.add(
      AccessibilityMenuItem(
        id: 'invites-none',
        label: l10n.accessibilityInvitesEmpty,
        description: '',
        kind: AccessibilityMenuItemKind.command,
        action: const AccessibilityCommandAction(
          command: AccessibilityCommand.closeMenu,
        ),
        icon: Icons.person_add_disabled_outlined,
        disabled: true,
      ),
    );
  }
  return [
    AccessibilityMenuSection(
      id: 'invites',
      title: l10n.accessibilityInvitesTitle,
      items: items,
    ),
  ];
}

List<AccessibilityMenuSection> _conversationSectionsFor(
  BuildContext context,
  _AccessibilityMenuState state,
  _AccessibilityStepEntry entry, {
  AccessibilityChatState? chatState,
}) {
  final sections = <AccessibilityMenuSection>[
    _messageSectionFor(context, state, entry, chatState: chatState),
  ];
  final principalJid = normalizedBareAddressValue(state.myJid);
  if ((entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation) &&
      entry.recipients.length == 1 &&
      principalJid != null &&
      entry.recipients.single.isLinkedChat(principalJid)) {
    sections.add(
      AccessibilityMenuSection(
        id: 'linked-history-actions',
        title: null,
        items: [
          AccessibilityMenuItem(
            id: 'linked-history-continue',
            label: context.l10n.chatLinkedContinueAs(principalJid),
            description: context.l10n.linkedXmppAccountsReplyNotice,
            kind: AccessibilityMenuItemKind.command,
            action: AccessibilityCommandAction(
              command: AccessibilityCommand.continueLinkedChat,
              contact: entry.recipients.single,
            ),
            icon: Icons.arrow_forward,
          ),
        ],
      ),
    );
  }
  return sections;
}

AccessibilityMenuSection _messageSectionFor(
  BuildContext context,
  _AccessibilityMenuState state,
  _AccessibilityStepEntry entry, {
  AccessibilityChatState? chatState,
}) {
  final l10n = context.l10n;
  final conversationId = _activeConversationIdFor(entry);
  if (chatState != null && chatState.conversationId != conversationId) {
    throw StateError('Accessibility chat state has a different identity.');
  }
  if (conversationId == null) {
    return AccessibilityMenuSection(
      id: 'chat-messages',
      title: l10n.accessibilityMessagesTitle,
      items: [
        AccessibilityMenuItem(
          id: 'msg-none',
          label: l10n.accessibilityNoConversationSelected,
          description: '',
          kind: AccessibilityMenuItemKind.readOnly,
          action: const AccessibilityNoopAction(),
        ),
      ],
    );
  }
  final contact = _contactFor(state, context, conversationId);
  final items = <AccessibilityMenuItem>[];
  var lastSender = '';
  final attachmentIndex = chatState?.attachments ?? const {};
  final messages = chatState?.messages ?? const <Message>[];
  final chat = contact.target.chat;
  for (final message in messages) {
    final messageId = _messageId(message);
    final sender = state.contacts.senderFor(message, chat);
    final senderLabel = _accessibilitySenderLabel(
      l10n,
      sender.isSelf,
      sender.contact,
    );
    final timestampLabel = _formatTimestamp(context, message.timestamp);
    final attachments = attachmentIndex[messageId] ?? const [];
    final attachment = attachments.isNotEmpty ? attachments.first : null;
    final body = (message.body ?? '').trim();
    final attachmentNote = _attachmentLabelFor(
      context,
      message,
      metadata: attachments,
    );
    final fullBody = body.isNotEmpty
        ? body
        : (attachmentNote ?? l10n.accessibilityMessageNoContent);
    final showSender = senderLabel != lastSender;
    final label = showSender
        ? l10n.accessibilityMessageLabel(senderLabel, timestampLabel, fullBody)
        : fullBody;
    items.add(
      AccessibilityMenuItem(
        id: 'msg-$messageId',
        label: label,
        description: showSender ? null : senderLabel,
        kind: AccessibilityMenuItemKind.readOnly,
        action: const AccessibilityNoopAction(),
        message: message,
        attachment: attachment,
        attachmentLabel: attachmentNote,
        senderLabel: senderLabel,
        timestampLabel: timestampLabel,
        showMetadata: showSender,
      ),
    );
    lastSender = senderLabel;
  }
  if (items.isEmpty) {
    items.add(
      AccessibilityMenuItem(
        id: 'msg-empty',
        label: l10n.accessibilityMessagesEmpty,
        description: '',
        kind: AccessibilityMenuItemKind.readOnly,
        action: const AccessibilityNoopAction(),
      ),
    );
  }
  final name = contact.target.localizedDisplayName(l10n);
  final title = name.isEmpty
      ? l10n.accessibilityMessagesTitle
      : l10n.accessibilityMessagesWithContact(name);
  return AccessibilityMenuSection(
    id: 'chat-messages',
    title: title,
    items: items,
  );
}

List<AccessibilityMenuSection> _newContactSectionsFor(
  BuildContext context,
  _AccessibilityMenuState state,
) {
  final l10n = context.l10n;
  return [
    AccessibilityMenuSection(
      id: 'new-contact',
      title: l10n.keyboardShortcutAddRecipient,
      items: [
        AccessibilityMenuItem(
          id: 'new-contact-confirm',
          label: l10n.keyboardShortcutAddRecipient,
          kind: AccessibilityMenuItemKind.command,
          action: const AccessibilityCommandAction(
            command: AccessibilityCommand.confirmNewContact,
          ),
          icon: Icons.check,
          disabled: !RecipientTransportOptions.isRecipientAddress(
            state.newContactInput.trim(),
          ),
        ),
      ],
    ),
  ];
}

String _unreadDescriptionFor(
  BuildContext context,
  AccessibilityContact contact,
) => context.l10n.chatsUnreadLabel(contact.unreadCount);

AccessibilityContact _contactFor(
  _AccessibilityMenuState state,
  BuildContext context,
  String? recipientId,
) {
  if (recipientId == null) {
    throw StateError(context.l10n.accessibilityUnknownContact);
  }
  for (final contact in <AccessibilityContact>{
    ...state.contacts,
    ...state.currentEntry.recipients,
  }) {
    if (contact.recipientKey == recipientId) {
      return contact;
    }
  }
  throw StateError('Accessibility conversation identity is unavailable.');
}

String _formatTimestamp(BuildContext context, DateTime? timestamp) {
  final l10n = context.l10n;
  final safe = timestamp ?? DateTime.now();
  return DateFormat.yMMMd(l10n.localeName).add_jm().format(safe);
}

String? _attachmentLabelFor(
  BuildContext context,
  Message message, {
  List<FileMetadataData>? metadata,
}) {
  final l10n = context.l10n;
  final resolvedMetadata = metadata == null || metadata.isEmpty
      ? null
      : metadata.first;
  final filename = resolvedMetadata?.filename.trim();
  if (filename != null && filename.isNotEmpty) {
    return l10n.accessibilityAttachmentWithName(filename);
  }
  if (metadata?.isNotEmpty == true || message.fileMetadataID != null) {
    return l10n.accessibilityAttachmentGeneric;
  }
  if (message.isFileUploadNotification) {
    return l10n.accessibilityUploadAvailable;
  }
  if (message.pseudoMessageType != null) {
    return message.pseudoMessageType!.name;
  }
  return null;
}

String _messageId(Message message) => message.stanzaID;

class AccessibilityActionMenu extends StatefulWidget {
  const AccessibilityActionMenu({super.key});

  @override
  State<AccessibilityActionMenu> createState() =>
      _AccessibilityActionMenuState();
}

class _AccessibilityActionMenuState extends State<AccessibilityActionMenu> {
  bool Function(KeyEvent event)? _globalShortcutHandler;

  @override
  void initState() {
    super.initState();
    _globalShortcutHandler = _handleGlobalShortcut;
    HardwareKeyboard.instance.addHandler(_globalShortcutHandler!);
  }

  @override
  void dispose() {
    final handler = _globalShortcutHandler;
    if (handler != null) {
      HardwareKeyboard.instance.removeHandler(handler);
    }
    super.dispose();
  }

  bool _handleGlobalShortcut(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final hasMeta =
        pressed.contains(LogicalKeyboardKey.metaLeft) ||
        pressed.contains(LogicalKeyboardKey.metaRight) ||
        pressed.contains(LogicalKeyboardKey.meta);
    final hasControl =
        pressed.contains(LogicalKeyboardKey.controlLeft) ||
        pressed.contains(LogicalKeyboardKey.controlRight) ||
        pressed.contains(LogicalKeyboardKey.control);
    if (!hasMeta && !hasControl) return false;
    final locate = context.read;
    locate<AccessibilityActionBloc>().add(const AccessibilityMenuOpened());
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AccessibilityActionBloc, AccessibilityActionState>(
      builder: (context, state) {
        const duration = baseAnimationDuration;
        return IgnorePointer(
          ignoring: !state.visible,
          child: AnimatedOpacity(
            opacity: state.visible ? 1 : 0,
            duration: duration,
            curve: Curves.easeInOutCubic,
            child: state.visible
                ? BlockSemantics(
                    blocking: true,
                    child: _AccessibilityMenuScaffold(data: state),
                  )
                : const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

class _AccessibilityMenuScope extends InheritedWidget {
  const _AccessibilityMenuScope({
    required this.owner,
    required this.state,
    required super.child,
  });

  final _AccessibilityMenuScaffoldState owner;
  final _AccessibilityMenuState state;

  static _AccessibilityMenuScaffoldState of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_AccessibilityMenuScope>()!
      .owner;

  @override
  bool updateShouldNotify(_AccessibilityMenuScope oldWidget) =>
      state != oldWidget.state;
}

class _AccessibilityMenuScaffold extends StatefulWidget {
  const _AccessibilityMenuScaffold({required this.data});

  final AccessibilityActionState data;

  @override
  State<_AccessibilityMenuScaffold> createState() =>
      _AccessibilityMenuScaffoldState();
}

class _AccessibilityMenuScaffoldState extends State<_AccessibilityMenuScaffold>
    with WidgetsBindingObserver {
  final FocusScopeNode _focusScopeNode = FocusScopeNode(
    debugLabel: 'accessibility_menu_scope',
  );
  final GlobalKey<_AccessibilitySectionListState> _sectionsListKey =
      GlobalKey();
  final GlobalKey<_AccessibilitySectionListState> _actionsListKey = GlobalKey();
  final GlobalKey<_MessageCarouselState> _messageCarouselKey = GlobalKey();
  final GlobalKey _legendGroupKey = GlobalKey(debugLabel: 'legend_group');
  final GlobalKey _composerGroupKey = GlobalKey(debugLabel: 'composer_group');
  final GlobalKey _newContactGroupKey = GlobalKey(
    debugLabel: 'new_contact_group',
  );
  final GlobalKey _actionsGroupKey = GlobalKey(debugLabel: 'actions_group');
  final FocusNode _shortcutLegendFocusNode = FocusNode(
    debugLabel: 'accessibility_shortcut_legend',
  );
  final FocusNode _messageFocusNode = FocusNode(
    debugLabel: 'accessibility_message_view',
  );
  final FocusNode _composerFocusNode = FocusNode(
    debugLabel: 'accessibility_composer_field',
  );
  final FocusNode _newContactFocusNode = FocusNode(
    debugLabel: 'accessibility_new_contact_field',
  );
  final FocusNode _actionsFocusNode = FocusNode(
    debugLabel: 'accessibility_actions_group',
  );
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _composerController = TextEditingController();
  FocusNode? _restoreFocusNode;
  Object? _lastFocusedGroup;
  bool _wasVisible = false;
  bool _isEditingText = false;
  String? _lastAnnouncedStep;
  bool Function(KeyEvent event)? _menuShortcutHandler;

  @override
  void initState() {
    super.initState();
    _menuState = _AccessibilityMenuState.initial(widget.data);
    _isEditingText = _isTextInputFocused();
    FocusManager.instance.addListener(_handleFocusChange);
    _menuShortcutHandler = _handleMenuShortcut;
    HardwareKeyboard.instance.addHandler(_menuShortcutHandler!);
    _wasVisible = state.visible;
    if (_wasVisible) {
      _restoreFocusNode = FocusManager.instance.primaryFocus;
      _scheduleInitialFocus();
    }
    WidgetsBinding.instance.addObserver(this);
  }

  late _AccessibilityMenuState _menuState;
  _AccessibilityMenuState get state => _menuState;

  @override
  void didUpdateWidget(covariant _AccessibilityMenuScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = state;
    _menuState = previous.myJid == widget.data.myJid
        ? state.copyWith(data: widget.data)
        : _AccessibilityMenuState.initial(
            widget.data,
          ).copyWith(composerRevision: previous.composerRevision + 1);
    if (previous.myJid != widget.data.myJid) _composerController.clear();
    _handleStateChange(previous);
  }

  void _emit(_AccessibilityMenuState next) {
    if (!mounted || next == state) return;
    final previous = state;
    if (_composerController.text != next.composerText) {
      _composerController.value = TextEditingValue(
        text: next.composerText,
        selection: TextSelection.collapsed(offset: next.composerText.length),
      );
    }
    setState(() => _menuState = next);
    _handleStateChange(previous);
  }

  void _setComposerActivity(bool busy) {
    _emit(
      state.copyWith(
        busy: busy,
        statusMessage: busy ? null : state.statusMessage,
        errorMessage: busy ? null : state.errorMessage,
      ),
    );
  }

  void _setComposerFeedback({
    AccessibilityActionStatus? status,
    AccessibilityActionError? error,
  }) {
    _emit(state.copyWith(statusMessage: status, errorMessage: error));
  }

  void _handleStateChange(_AccessibilityMenuState previous) {
    if (state.visible && !_wasVisible) {
      _restoreFocusNode = FocusManager.instance.primaryFocus;
      _lastFocusedGroup = null;
      _scheduleInitialFocus();
      _announceStepChange();
    } else if (!state.visible && _wasVisible) {
      _focusScopeNode.unfocus();
      final previous = _restoreFocusNode;
      _restoreFocusNode = null;
      _lastFocusedGroup = null;
      if (previous != null &&
          previous.context != null &&
          previous.canRequestFocus) {
        previous.requestFocus();
      }
      _lastAnnouncedStep = null;
    }
    if (state.currentEntry != previous.currentEntry && state.visible) {
      _scheduleInitialFocus();
    }
    final addedMessageSection =
        !_hasMessageSection(previous) && _hasMessageSection(state);
    if (state.visible && addedMessageSection) {
      _scheduleInitialFocus();
    }
    _announceStepChange();
    _wasVisible = state.visible;
  }

  void _closeMenu() {
    if (_blockUnsafeExit(targetIndex: -1)) {
      return;
    }
    final nextState = state.copyWith(
      stack: const [_AccessibilityStepEntry(kind: AccessibilityStepKind.root)],
      composerText: '',
      newContactInput: '',
      statusMessage: null,
      errorMessage: null,
      discardWarningActive: false,
    );
    _emit(nextState);
    context.read<AccessibilityActionBloc>().add(
      const AccessibilityMenuClosed(),
    );
  }

  void _back() {
    if (_blockUnsafeExit(targetIndex: state.stack.length - 2)) {
      return;
    }
    if (state.stack.length <= 1) {
      _closeMenu();
      return;
    }
    final nextStack = List<_AccessibilityStepEntry>.of(state.stack)
      ..removeLast();
    final nextState = state.copyWith(
      stack: nextStack,
      statusMessage: null,
      errorMessage: null,
      composerText: _composerEntryIndex(nextStack) == -1
          ? ''
          : state.composerText,
      newContactInput: '',
      discardWarningActive: false,
    );
    _emit(nextState);
  }

  void _jumpTo(int index) {
    if (index < 0 || index >= state.stack.length - 1) return;
    if (_blockUnsafeExit(targetIndex: index)) {
      return;
    }
    final nextStack = state.stack.take(index + 1).toList();
    _emit(
      state.copyWith(
        stack: nextStack,
        composerText: _composerEntryIndex(nextStack) == -1
            ? ''
            : state.composerText,
        newContactInput: nextStack.last.kind == AccessibilityStepKind.newContact
            ? state.newContactInput
            : '',
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _handleAction(AccessibilityMenuAction action) async {
    if (state.busy) return;
    if (action is AccessibilityNoopAction) {
      return;
    }
    if (action is AccessibilityNavigateAction) {
      _handleNavigateAction(action);
      return;
    }
    if (action is AccessibilityCommandAction) {
      await _handleCommandAction(action);
      return;
    }
    if (action is AccessibilitySelectContactAction) {
      final address = action.contact.target.composeAddress;
      if (state.currentEntry.purpose == AccessibilityFlowPurpose.sendMessage &&
          action.contact.target.chatType == ChatType.chat &&
          action.contact.target.chat?.isAxichatWelcomeThread != true &&
          address != null) {
        await _chooseAddress(address, contact: action.contact);
      } else {
        await _handleContactSelection(action.contact);
      }
      return;
    }
    if (action is AccessibilityInviteDecisionAction) {
      await _handleInviteDecision(action);
      return;
    }
    if (action is AccessibilityDismissHighlightAction) {
      context.read<AccessibilityActionBloc>().dismissHighlight(
        action.highlightId,
      );
    }
  }

  void _changeComposer(String value) {
    if (value == state.composerText) return;
    _emit(
      state.copyWith(
        composerText: value,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  void _removeRecipient(String recipientKey) {
    if (state.stack.length <= 1) return;
    final nextStack = List<_AccessibilityStepEntry>.of(state.stack);
    final index = nextStack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
    if (index == -1) return;
    final entry = nextStack[index];
    final filtered = entry.recipients
        .where((recipient) => recipient.recipientKey != recipientKey)
        .toList();
    nextStack[index] = entry.copyWith(
      recipients: filtered,
      authoritativeDraftRecipients: Map.of(entry.authoritativeDraftRecipients)
        ..remove(ComposerRecipientKey(recipientKey)),
    );
    _emit(
      state.copyWith(
        stack: nextStack,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  void _finishComposer({
    AccessibilityActionStatus? status,
    AccessibilityActionError? error,
  }) {
    if (state.stack.length <= 1) return;
    final nextStack = List<_AccessibilityStepEntry>.of(state.stack);
    final index = nextStack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
    if (index == -1) return;
    final entry = nextStack[index];
    final recipients = entry.kind == AccessibilityStepKind.composer
        ? const <AccessibilityContact>[]
        : entry.recipients;
    nextStack[index] = entry.copyWith(
      recipients: recipients,
      draftId: null,
      draftCausalToken: null,
      authoritativeDraftRecipients:
          const <ComposerRecipientKey, DraftRecipientData>{},
      mayHaveBeenSent: false,
      savedComposerText: '',
      savedRecipientKeys: recipients
          .map((recipient) => recipient.recipientKey)
          .toList(growable: false),
    );
    _emit(
      state.copyWith(
        stack: nextStack,
        composerText: '',
        busy: false,
        statusMessage: status,
        errorMessage: error,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _chooseAddress(
    String address, {
    AccessibilityContact? contact,
    bool review = false,
  }) async {
    if (state.busy) return;
    final entry = state.currentEntry;
    final revision = state.composerRevision;
    bool isCurrent() =>
        mounted &&
        state.visible &&
        entry == state.currentEntry &&
        revision == state.composerRevision &&
        (contact != null || state.newContactInput.trim() == address);
    _setComposerActivity(true);
    final MessageTransport? method;
    try {
      method = await resolveAddressTransportChoice(
        context,
        address: address,
        hintBehavior: review
            ? AddressTransportHintBehavior.promptWithHint
            : AddressTransportHintBehavior.autoAcceptHint,
        isCurrent: isCurrent,
      );
    } finally {
      if (mounted && revision == state.composerRevision) {
        _setComposerActivity(false);
      }
    }
    if (method == null || !isCurrent()) return;
    if (contact == null) {
      await _confirmNewContact(method);
    } else {
      await _handleContactSelection(
        contact.copyWith(
          recipient: contact.recipient.withTarget(
            contact.target.asComposeAddress.withTransport(method),
          ),
        ),
      );
    }
  }

  void _changeNewContact(String value) {
    _emit(
      state.copyWith(
        newContactInput: value,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _confirmNewContact(MessageTransport transport) async {
    final trimmed = state.newContactInput.trim();
    if (!transport.acceptsRecipientAddress(trimmed)) {
      _emit(
        state.copyWith(errorMessage: AccessibilityActionError.jidInputInvalid),
      );
      return;
    }
    final contact = AccessibilityContact(
      recipient: ComposerRecipient(
        target: Contact.address(address: trimmed, transport: transport),
      ),
      subtitle: null,
      source: AccessibilityContactSource.manual,
      unreadCount: 0,
    );
    await _handleContactSelection(contact);
  }

  void _adoptDraft(
    DraftSendCheckpoint checkpoint, {
    AccessibilityActionStatus? status,
    AccessibilityActionError? error,
  }) {
    final draft = checkpoint.draft;
    final nextStack = List<_AccessibilityStepEntry>.of(state.stack);
    final index = nextStack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
    if (index == -1) return;
    final entry = nextStack[index];
    final recipientKeys = entry.recipients
        .map((recipient) => recipient.recipientKey)
        .toList(growable: false);
    nextStack[index] = entry.copyWith(
      draftId: draft.id,
      draftCausalToken: draft.causalToken,
      mayHaveBeenSent: draft.mayHaveBeenSent,
      savedComposerText: draft.body ?? '',
      savedRecipientKeys: checkpoint.recipientsSaved ? recipientKeys : const [],
    );
    _emit(
      state.copyWith(
        stack: nextStack,
        busy: false,
        statusMessage: status,
        errorMessage: error,
      ),
    );
  }

  int _composerEntryIndex(List<_AccessibilityStepEntry> stack) {
    return stack.lastIndexWhere(
      (entry) =>
          entry.kind == AccessibilityStepKind.composer ||
          entry.kind == AccessibilityStepKind.chatMessages ||
          entry.kind == AccessibilityStepKind.conversation,
    );
  }

  bool _hasUnsavedInput(
    _AccessibilityMenuState state, {
    required int targetIndex,
  }) {
    final composerIndex = _composerEntryIndex(state.stack);
    if (composerIndex != -1 && targetIndex < composerIndex) {
      return state.stack[composerIndex].hasComposerChanges(state.composerText);
    }
    if (state.currentEntry.kind == AccessibilityStepKind.newContact &&
        targetIndex < state.stack.length - 1) {
      return state.newContactInput.trim().isNotEmpty;
    }
    return false;
  }

  bool _blockUnsafeExit({required int targetIndex}) {
    if (state.busy) return true;
    if (!_hasUnsavedInput(state, targetIndex: targetIndex) ||
        state.discardWarningActive) {
      return false;
    }
    _emit(
      state.copyWith(
        discardWarningActive: true,
        statusMessage: AccessibilityActionStatus.discardWarning,
        errorMessage: null,
      ),
    );
    return true;
  }

  void _handleNavigateAction(AccessibilityNavigateAction action) {
    final nextEntry = _AccessibilityStepEntry(
      kind: action.step,
      purpose: action.purpose,
    );
    final nextStack = List<_AccessibilityStepEntry>.of(state.stack)
      ..add(nextEntry);
    _emit(
      state.copyWith(
        stack: nextStack,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  Future<void> _handleCommandAction(AccessibilityCommandAction action) async {
    if (state.discardWarningActive) {
      _emit(state.copyWith(discardWarningActive: false));
    }
    switch (action.command) {
      case AccessibilityCommand.openChat:
        final contact = action.contact;
        if (contact == null) return;
        await _openChatMessages(contact);
        break;
      case AccessibilityCommand.continueLinkedChat:
        final contact = action.contact;
        final principalJid = normalizedBareAddressValue(state.myJid);
        if (contact == null ||
            principalJid == null ||
            !contact.isLinkedChat(principalJid)) {
          return;
        }
        await _continueLinkedChatAsPrincipal(contact);
        break;
      case AccessibilityCommand.addRecipient:
        _enterRecipientPicker();
        break;
      case AccessibilityCommand.backToContacts:
        _back();
        break;
      case AccessibilityCommand.closeMenu:
        _closeMenu();
        break;
      case AccessibilityCommand.confirmNewContact:
        final transport = action.transport;
        if (transport == null) return;
        await _confirmNewContact(transport);
        break;
      case AccessibilityCommand.resumeDraft:
        break;
    }
  }

  void _openDraft(ResolvedDraft resolvedDraft) {
    final draft = resolvedDraft.draft;
    final snapshot = resolvedDraft.recipients.toComposerRecipientSnapshot();
    final recipients = <AccessibilityContact>[];
    final remaining = {
      for (final recipient in snapshot.recipients)
        recipient.recipientKey: recipient,
    };
    for (final resolved in resolvedDraft.recipients) {
      final composerRecipient = remaining.remove(resolved.composerRecipientKey);
      if (composerRecipient == null) continue;
      recipients.add(
        AccessibilityContact(
          recipient: composerRecipient,
          subtitle: resolved.recipient.displayAddress,
          source: resolved.chat == null
              ? AccessibilityContactSource.manual
              : AccessibilityContactSource.chat,
          unreadCount: resolved.chat?.unreadCount ?? 0,
        ),
      );
    }
    final nextStack = List<_AccessibilityStepEntry>.of(state.stack)
      ..add(
        _AccessibilityStepEntry(
          kind: AccessibilityStepKind.composer,
          purpose: AccessibilityFlowPurpose.sendMessage,
          recipients: recipients,
          draftId: draft.id,
          draftCausalToken: draft.causalToken,
          authoritativeDraftRecipients: snapshot.draftRecipients,
          mayHaveBeenSent: draft.mayHaveBeenSent,
          savedComposerText: draft.body ?? '',
          savedRecipientKeys: recipients
              .map((recipient) => recipient.recipientKey)
              .toList(growable: false),
        ),
      );
    final nextState = state.copyWith(
      stack: nextStack,
      composerText: draft.body ?? '',
      newContactInput: '',
      statusMessage: AccessibilityActionStatus.draftLoaded,
      errorMessage: null,
      discardWarningActive: false,
    );
    _emit(nextState);
  }

  void _enterRecipientPicker() {
    if (_composerEntryIndex(state.stack) == -1) return;
    _emit(
      state.copyWith(
        stack: [
          ...state.stack,
          const _AccessibilityStepEntry(
            kind: AccessibilityStepKind.contactPicker,
            purpose: AccessibilityFlowPurpose.sendMessage,
          ),
        ],
        statusMessage: null,
        errorMessage: null,
      ),
    );
  }

  Future<void> _handleContactSelection(AccessibilityContact contact) async {
    final current = state.currentEntry;
    if (current.kind == AccessibilityStepKind.contactPicker &&
        current.purpose == AccessibilityFlowPurpose.openChat) {
      await _openChatMessages(contact);
      return;
    }
    if (current.kind != AccessibilityStepKind.contactPicker &&
        current.kind != AccessibilityStepKind.newContact) {
      return;
    }
    if (current.purpose != AccessibilityFlowPurpose.sendMessage) return;
    final method = contact.target.configuredTransport;
    if (method == null) return;
    final revision = state.composerRevision;
    final target = await composeTargetForProtocol(
      context,
      contact.target.asComposeAddress,
      method,
    );
    if (!mounted ||
        state.currentEntry != current ||
        state.composerRevision != revision ||
        target == null) {
      return;
    }
    contact = contact.copyWith(recipient: contact.recipient.withTarget(target));
    final composerIndex = _composerEntryIndex(state.stack);
    final List<_AccessibilityStepEntry> nextStack;
    if (composerIndex >= 0) {
      if (state.stack[composerIndex].recipients
              .map((item) => item.recipient)
              .conflictingTransportRecipient(contact.target) !=
          null) {
        _setComposerFeedback(
          error: AccessibilityActionError.recipientProtocolConflict,
        );
        return;
      }
      nextStack = state.stack.take(composerIndex + 1).toList();
      nextStack[composerIndex] = nextStack[composerIndex].copyWith(
        recipients: _mergeRecipients(
          nextStack[composerIndex].recipients,
          contact,
        ),
      );
    } else {
      nextStack = List<_AccessibilityStepEntry>.of(state.stack);
      if (current.kind == AccessibilityStepKind.newContact) {
        nextStack.removeLast();
      }
      nextStack.add(
        _AccessibilityStepEntry(
          kind: AccessibilityStepKind.composer,
          purpose: AccessibilityFlowPurpose.sendMessage,
          recipients: _mergeRecipients(const [], contact),
          savedComposerText: state.composerText,
        ),
      );
    }
    _emit(
      state.copyWith(
        stack: nextStack,
        newContactInput: '',
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      ),
    );
  }

  List<AccessibilityContact> _mergeRecipients(
    List<AccessibilityContact> recipients,
    AccessibilityContact next,
  ) {
    final address = next.target.asComposeAddress;
    final index = recipients.indexWhere(
      (entry) => entry.recipient.matchesComposeAddress(address),
    );
    if (index >= 0) {
      final existing = recipients[index];
      return List<AccessibilityContact>.from(recipients)
        ..[index] = existing.copyWith(
          recipient: existing.recipient.withIncluded(true),
        );
    }
    return [
      ...recipients,
      next.copyWith(recipient: ComposerRecipient(target: address)),
    ];
  }

  Future<void> _continueLinkedChatAsPrincipal(
    AccessibilityContact contact,
  ) async {
    final revision = state.composerRevision;
    _emit(state.copyWith(busy: true));
    try {
      final principalContact = await context
          .read<AccessibilityActionBloc>()
          .continueAsPrincipal(contact);
      if (!mounted || state.composerRevision != revision) return;
      await _openChatMessages(principalContact);
    } on XmppException {
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.draftRecipientsUnavailable,
        ),
      );
    } on FormatException {
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.draftRecipientsUnavailable,
        ),
      );
    } finally {
      if (mounted && state.composerRevision == revision) {
        _emit(state.copyWith(busy: false));
      }
    }
  }

  Future<void> _handleInviteDecision(
    AccessibilityInviteDecisionAction action,
  ) async {
    if (state.busy) return;
    final revision = state.composerRevision;
    _emit(state.copyWith(busy: true, statusMessage: null, errorMessage: null));
    try {
      await context.read<AccessibilityActionBloc>().decideInvite(
        action.invite,
        accept: action.accept,
      );
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          busy: false,
          statusMessage: action.accept
              ? AccessibilityActionStatus.inviteAccepted
              : AccessibilityActionStatus.inviteDismissed,
        ),
      );
    } on XmppException {
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          busy: false,
          errorMessage: AccessibilityActionError.inviteUpdateFailed,
        ),
      );
    } on FormatException {
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.inviteUpdateFailed,
        ),
      );
    } finally {
      if (mounted && state.composerRevision == revision) {
        _emit(state.copyWith(busy: false));
      }
    }
  }

  Future<void> _openChatMessages(AccessibilityContact contact) async {
    final revision = state.composerRevision;
    final chatId = contact.chatId;
    if (chatId == null) {
      _emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.draftRecipientsUnavailable,
        ),
      );
      return;
    }
    _emit(state.copyWith(busy: true));
    try {
      await context.read<AccessibilityActionBloc>().openConversation(chatId);
      if (!mounted || state.composerRevision != revision) return;
      final nextStack = List<_AccessibilityStepEntry>.of(state.stack);
      final newEntry = _AccessibilityStepEntry(
        kind: AccessibilityStepKind.conversation,
        purpose: AccessibilityFlowPurpose.openChat,
        conversationId: chatId,
        recipients: [
          contact.copyWith(recipient: contact.recipient.copyWith(pinned: true)),
        ],
        savedComposerText: state.composerText,
        savedRecipientKeys: <String>[contact.recipientKey],
      );
      if (nextStack.isNotEmpty &&
          (nextStack.last.kind == AccessibilityStepKind.chatMessages ||
              nextStack.last.kind == AccessibilityStepKind.conversation ||
              nextStack.last.kind == AccessibilityStepKind.composer)) {
        nextStack[nextStack.length - 1] = nextStack.last.copyWith(
          conversationId: chatId,
          recipients: [
            contact.copyWith(
              recipient: contact.recipient.copyWith(pinned: true),
            ),
          ],
          savedComposerText: state.composerText,
          savedRecipientKeys: <String>[contact.recipientKey],
        );
      } else {
        nextStack.add(newEntry);
      }
      final nextState = state.copyWith(
        stack: nextStack,
        busy: false,
        statusMessage: null,
        errorMessage: null,
        discardWarningActive: false,
      );
      _emit(nextState);
    } on XmppException {
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.draftRecipientsUnavailable,
        ),
      );
    } on FormatException {
      if (!mounted || state.composerRevision != revision) return;
      _emit(
        state.copyWith(
          errorMessage: AccessibilityActionError.draftRecipientsUnavailable,
        ),
      );
    } finally {
      if (mounted && state.composerRevision == revision) {
        _emit(state.copyWith(busy: false));
      }
    }
  }

  @override
  void dispose() {
    final handler = _menuShortcutHandler;
    if (handler != null) {
      HardwareKeyboard.instance.removeHandler(handler);
    }
    FocusManager.instance.removeListener(_handleFocusChange);
    WidgetsBinding.instance.removeObserver(this);
    _shortcutLegendFocusNode.dispose();
    _messageFocusNode.dispose();
    _composerFocusNode.dispose();
    _newContactFocusNode.dispose();
    _actionsFocusNode.dispose();
    _focusScopeNode.dispose();
    _scrollController.dispose();
    _composerController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed && this.state.visible) {
      _scheduleInitialFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    const escapeActivator = SingleActivator(LogicalKeyboardKey.escape);
    const nextGroupActivator = SingleActivator(
      LogicalKeyboardKey.arrowDown,
      shift: true,
    );
    const previousGroupActivator = SingleActivator(
      LogicalKeyboardKey.arrowUp,
      shift: true,
    );
    final nextGroupKeySet = LogicalKeySet(
      LogicalKeyboardKey.shift,
      LogicalKeyboardKey.arrowDown,
    );
    final previousGroupKeySet = LogicalKeySet(
      LogicalKeyboardKey.shift,
      LogicalKeyboardKey.arrowUp,
    );
    const nextItemActivator = SingleActivator(LogicalKeyboardKey.arrowDown);
    const previousItemActivator = SingleActivator(LogicalKeyboardKey.arrowUp);
    const firstItemActivator = SingleActivator(LogicalKeyboardKey.home);
    const lastItemActivator = SingleActivator(LogicalKeyboardKey.end);
    const activateItemActivator = SingleActivator(LogicalKeyboardKey.enter);
    final shortcuts = <ShortcutActivator, Intent>{
      escapeActivator: const _AccessibilityDismissIntent(),
      nextGroupActivator: const _NextGroupIntent(),
      previousGroupActivator: const _PreviousGroupIntent(),
      nextGroupKeySet: const _NextGroupIntent(),
      previousGroupKeySet: const _PreviousGroupIntent(),
      if (!_isEditingText) ...{
        nextItemActivator: const _NextItemIntent(),
        previousItemActivator: const _PreviousItemIntent(),
        firstItemActivator: const _FirstItemIntent(),
        lastItemActivator: const _LastItemIntent(),
      },
    };
    final scrimColor = context.colorScheme.foreground.withValues(
      alpha: context.motion.tapFocusAlpha + context.motion.tapHoverAlpha,
    );
    return _AccessibilityMenuScope(
      owner: this,
      state: state,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _closeMenu(),
              child: ColoredBox(color: scrimColor),
            ),
          ),
          SafeArea(
            child: Center(
              child: Shortcuts(
                shortcuts: shortcuts,
                child: Actions(
                  actions: {
                    _AccessibilityDismissIntent:
                        CallbackAction<_AccessibilityDismissIntent>(
                          onInvoke: (_) {
                            if (state.stack.length > 1) {
                              _back();
                            } else {
                              _closeMenu();
                            }
                            return null;
                          },
                        ),
                    _NextItemIntent: CallbackAction<_NextItemIntent>(
                      onInvoke: (_) => _handleDirectionalMove(forward: true),
                    ),
                    _PreviousItemIntent: CallbackAction<_PreviousItemIntent>(
                      onInvoke: (_) => _handleDirectionalMove(forward: false),
                    ),
                    _NextGroupIntent: CallbackAction<_NextGroupIntent>(
                      onInvoke: (_) => _focusNextGroup(),
                    ),
                    _PreviousGroupIntent: CallbackAction<_PreviousGroupIntent>(
                      onInvoke: (_) => _focusPreviousGroup(),
                    ),
                    _FirstItemIntent: CallbackAction<_FirstItemIntent>(
                      onInvoke: (_) {
                        if (_currentGroup() == _messageCarouselKey) {
                          _messageCarousel?.firstMessage();
                          return null;
                        }
                        _withList((list) => list.focusFirstItem());
                        return null;
                      },
                    ),
                    _LastItemIntent: CallbackAction<_LastItemIntent>(
                      onInvoke: (_) {
                        if (_currentGroup() == _messageCarouselKey) {
                          _messageCarousel?.lastMessage();
                          return null;
                        }
                        _withList((list) => list.focusLastItem());
                        return null;
                      },
                    ),
                    _ActivateItemIntent: CallbackAction<_ActivateItemIntent>(
                      onInvoke: (_) {
                        if (_currentGroup() == _messageCarouselKey) {
                          return null;
                        }
                        _withList((list) => list.activateFocused());
                        return null;
                      },
                    ),
                  },
                  child: FocusScope(
                    node: _focusScopeNode,
                    autofocus: true,
                    child: LayoutBuilder(
                      builder: (context, safeConstraints) {
                        final spacing = context.spacing;
                        final modalMinHeightValue =
                            context.sizing.menuItemHeight * 7;
                        final modalMaxWidthValue =
                            context.sizing.dialogMaxWidth;
                        final modalVerticalMargin =
                            context.sizing.menuItemHeight * 2;
                        final availableHeight = safeConstraints.maxHeight;
                        final modalMinHeight =
                            availableHeight < modalMinHeightValue
                            ? availableHeight
                            : modalMinHeightValue;
                        final rawTargetHeight =
                            availableHeight - modalVerticalMargin;
                        final modalHeight = rawTargetHeight
                            .clamp(modalMinHeight, availableHeight)
                            .toDouble();
                        return ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: modalMaxWidthValue,
                          ),
                          child: SizedBox(
                            height: modalHeight,
                            child: AxiModalSurface(
                              padding: EdgeInsets.zero,
                              child: Material(
                                type: MaterialType.transparency,
                                child: Builder(
                                  builder: (context) {
                                    return Semantics(
                                      scopesRoute: true,
                                      namesRoute: true,
                                      label:
                                          context.l10n.accessibilityDialogLabel,
                                      hint:
                                          context.l10n.accessibilityDialogHint,
                                      explicitChildNodes: true,
                                      child: Column(
                                        children: [
                                          if (context.designMode.isRefined)
                                            Padding(
                                              padding: EdgeInsets.all(
                                                spacing.m,
                                              ),
                                              child:
                                                  _AccessibilityMenuNavigation(
                                                    state: state,
                                                  ),
                                            ),
                                          Expanded(
                                            child: LayoutBuilder(
                                              builder: (context, bodyConstraints) => Scrollbar(
                                                controller: _scrollController,
                                                child: SingleChildScrollView(
                                                  controller: _scrollController,
                                                  physics:
                                                      const ClampingScrollPhysics(),
                                                  padding: EdgeInsets.all(
                                                    spacing.m,
                                                  ),
                                                  clipBehavior: Clip.hardEdge,
                                                  child: ConstrainedBox(
                                                    constraints: BoxConstraints(
                                                      minHeight: bodyConstraints
                                                          .maxHeight,
                                                    ),
                                                    child: FocusTraversalGroup(
                                                      policy:
                                                          OrderedTraversalPolicy(),
                                                      child: _AccessibilityChatScope(
                                                        state: state,
                                                        builder: (context, chatState) => _AccessibilityActionContent(
                                                          state: state,
                                                          chatState: chatState,
                                                          sectionsListKey:
                                                              _sectionsListKey,
                                                          actionsListKey:
                                                              _actionsListKey,
                                                          enableActivationShortcut:
                                                              !_isEditingText,
                                                          legendFocusNode:
                                                              _shortcutLegendFocusNode,
                                                          messageFocusNode:
                                                              _messageFocusNode,
                                                          composerFocusNode:
                                                              _composerFocusNode,
                                                          newContactFocusNode:
                                                              _newContactFocusNode,
                                                          legendGroupKey:
                                                              _legendGroupKey,
                                                          messageCarouselKey:
                                                              _messageCarouselKey,
                                                          composerGroupKey:
                                                              _composerGroupKey,
                                                          actionsGroupKey:
                                                              _actionsGroupKey,
                                                          actionsFocusNode:
                                                              _actionsFocusNode,
                                                          newContactGroupKey:
                                                              _newContactGroupKey,
                                                          viewportHeight:
                                                              bodyConstraints
                                                                  .maxHeight,
                                                          activateItemActivator:
                                                              activateItemActivator,
                                                          nextGroupActivator:
                                                              nextGroupActivator,
                                                          previousGroupActivator:
                                                              previousGroupActivator,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _withList(void Function(_AccessibilitySectionListState list) action) {
    final group = _currentGroup();
    final list = _listForGroup(group);
    if (list == null || list.isEditingText) return;
    action(list);
  }

  _MessageCarouselState? get _messageCarousel =>
      _messageCarouselKey.currentState;

  _AccessibilitySectionListState? _listForGroup(Object? group) {
    if (group == _actionsListKey) {
      return _actionsListKey.currentState;
    }
    if (group == _sectionsListKey) {
      return _sectionsListKey.currentState;
    }
    return null;
  }

  void _handleDirectionalMove({required bool forward}) {
    final current = _currentGroup();
    if (current == _messageCarouselKey) {
      final carousel = _messageCarousel;
      if (carousel != null) {
        forward ? carousel.nextMessage() : carousel.previousMessage();
      }
      return;
    }
    if (current == _composerGroupKey) {
      _moveWithinGroup(_composerGroupKey, forward: forward);
      return;
    }
    if (current == _newContactGroupKey) {
      _moveWithinGroup(_newContactGroupKey, forward: forward);
      return;
    }
    if (current == _actionsGroupKey) {
      _moveWithinGroup(_actionsGroupKey, forward: forward);
      return;
    }
    if (current == _legendGroupKey) {
      _moveWithinGroup(_legendGroupKey, forward: forward);
      return;
    }
    _withList(
      (list) => forward ? list.focusNextItem() : list.focusPreviousItem(),
    );
  }

  void _moveWithinGroup(GlobalKey key, {required bool forward}) {
    final context = key.currentContext;
    if (context == null) return;
    final focusScope = FocusScope.of(context);
    if (forward) {
      focusScope.nextFocus();
    } else {
      focusScope.previousFocus();
    }
  }

  List<Object> _groupOrder() => _groupOrderForState(state);

  List<Object> _groupOrderForState(_AccessibilityMenuState state) {
    final sections = _sectionsFor(context, state);
    final messageSections = sections
        .where((section) => section.id == 'chat-messages')
        .toList();
    final hasMessages = messageSections.isNotEmpty;
    final isConversation =
        state.currentEntry.kind == AccessibilityStepKind.composer ||
        state.currentEntry.kind == AccessibilityStepKind.chatMessages ||
        state.currentEntry.kind == AccessibilityStepKind.conversation;
    final hasComposer = isConversation;
    final hasNewContact =
        state.currentEntry.kind == AccessibilityStepKind.newContact;
    final actionSections = hasNewContact
        ? <AccessibilityMenuSection>[]
        : sections.where((section) => section.id != 'chat-messages').toList();
    final hasSections = actionSections.isNotEmpty;
    final order = <Object>[];
    order.add(_legendGroupKey);
    if (hasMessages) {
      order.add(_messageCarouselKey);
    }
    if (hasComposer) {
      order.add(_composerGroupKey);
    }
    if (isConversation) {
      order.add(_actionsGroupKey);
    }
    if (isConversation && hasSections) {
      order.add(_actionsListKey);
    }
    if (hasNewContact) {
      order.add(_newContactGroupKey);
    }
    if (!isConversation && hasSections) {
      order.add(_sectionsListKey);
    }
    return order;
  }

  void _focusNextGroup() {
    final order = _groupOrder();
    if (order.isEmpty) return;
    final current = _currentGroup();
    final currentIndex = current == null
        ? -1
        : order.indexOf(current).clamp(0, order.length);
    final nextIndex = (currentIndex + 1).clamp(0, order.length - 1).toInt();
    _focusGroup(order[nextIndex]);
  }

  void _focusPreviousGroup() {
    final order = _groupOrder();
    if (order.isEmpty) return;
    final current = _currentGroup();
    final currentIndex = current == null
        ? order.length
        : order.indexOf(current);
    final previousIndex = (currentIndex - 1).clamp(0, order.length - 1).toInt();
    _focusGroup(order[previousIndex]);
  }

  void _focusGroup(Object group) {
    _lastFocusedGroup = group;
    _focusScopeNode.requestFocus();
    if (group == _legendGroupKey) {
      _shortcutLegendFocusNode.requestFocus();
    } else if (group == _messageCarouselKey) {
      _messageCarouselKey.currentState?.focusInitial();
    } else if (group == _composerGroupKey) {
      _composerFocusNode.requestFocus();
    } else if (group == _actionsGroupKey) {
      _actionsFocusNode.requestFocus();
    } else if (group == _actionsListKey) {
      _actionsListKey.currentState?.focusInitial(fallbackIndex: 0);
    } else if (group == _newContactGroupKey) {
      _newContactFocusNode.requestFocus();
    } else if (group == _sectionsListKey) {
      _sectionsListKey.currentState?.focusInitial();
    } else {
      return;
    }
    _scrollGroupIntoView(group);
  }

  void _scrollGroupIntoView(Object group) {
    final context = _groupContext(group);
    if (context == null) return;
    _ensureVisible(context);
  }

  BuildContext? _groupContext(Object group) {
    if (group is GlobalKey) {
      return group.currentContext;
    }
    return null;
  }

  Object? _currentGroup() {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    if (focusContext == null) return null;
    return _AccessibilityGroupMarker.maybeOf(focusContext);
  }

  bool _hasMessageSection(_AccessibilityMenuState state) => _sectionsFor(
    context,
    state,
  ).any((section) => section.id == 'chat-messages');

  void _scheduleInitialFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusScopeNode.requestFocus();
      final groups = _groupOrder();
      Object? target =
          _lastFocusedGroup != null && groups.contains(_lastFocusedGroup)
          ? _lastFocusedGroup
          : null;
      target ??= groups.firstWhere(
        (group) => group != _legendGroupKey,
        orElse: () => _legendGroupKey,
      );
      if (target == _legendGroupKey && groups.isNotEmpty) {
        target = groups.first;
      }
      _focusGroup(target);
    });
  }

  void _handleFocusChange() {
    final editing = _isTextInputFocused();
    if (!mounted) return;
    if (editing != _isEditingText) {
      setState(() {
        _isEditingText = editing;
      });
    }
    final primary = FocusManager.instance.primaryFocus;
    final primaryContext = primary?.context;
    if (state.visible && primaryContext != null) {
      _ensureVisible(primaryContext);
    }
    if (state.visible &&
        (primary == null || primary.context == null) &&
        _groupOrder().isNotEmpty) {
      _scheduleInitialFocus();
    }
  }

  bool _handleMenuShortcut(KeyEvent event) {
    if (!state.visible ||
        event is! KeyDownEvent ||
        ModalRoute.isCurrentOf(context) == false) {
      return false;
    }
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final hasShift =
        pressed.contains(LogicalKeyboardKey.shiftLeft) ||
        pressed.contains(LogicalKeyboardKey.shiftRight) ||
        pressed.contains(LogicalKeyboardKey.shift);
    if (hasShift && event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _focusNextGroup();
      return true;
    }
    if (hasShift && event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _focusPreviousGroup();
      return true;
    }
    return false;
  }

  void _announceStepChange() {
    if (!mounted || !state.visible) return;
    final label = _stepLabel(state.currentEntry);
    if (label == null || label == _lastAnnouncedStep) return;
    _lastAnnouncedStep = label;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !state.visible) return;
      final view = View.of(context);
      SemanticsService.sendAnnouncement(
        view,
        label,
        Directionality.of(context),
      );
    });
  }

  void _ensureVisible(BuildContext context) {
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !state.visible) return;
      Scrollable.ensureVisible(
        context,
        duration: baseAnimationDuration,
        curve: Curves.easeInOutCubic,
        alignment: 0.1,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      );
    });
  }

  String? _stepLabel(_AccessibilityStepEntry entry) =>
      _stepLabelFor(context, entry);
}

bool _isTextInputFocused() {
  final focus = FocusManager.instance.primaryFocus;
  final focusContext = focus?.context;
  if (focusContext == null) return false;
  if (!focusContext.mounted) return false;
  final focusedWidget = focusContext.widget;
  return focusedWidget is widgets.EditableText ||
      focusedWidget is axi_ui.EditableText;
}

class _AccessibilityGroupMarker extends InheritedWidget {
  const _AccessibilityGroupMarker({required this.group, required super.child});

  final Object group;

  static Object? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_AccessibilityGroupMarker>()
      ?.group;

  @override
  bool updateShouldNotify(covariant _AccessibilityGroupMarker oldWidget) =>
      oldWidget.group != group;
}

class _AccessibilityChatScope extends StatelessWidget {
  const _AccessibilityChatScope({required this.state, required this.builder});

  final _AccessibilityMenuState state;
  final Widget Function(BuildContext, AccessibilityChatState? chatState)
  builder;

  @override
  Widget build(BuildContext context) {
    final entry = state.currentEntry;
    final conversationId = _activeConversationIdFor(entry);
    if (conversationId == null) {
      return builder(context, null);
    }
    final unreadCount = _unreadCountFor(state.contacts, conversationId);
    return BlocProvider(
      key: ValueKey(conversationId),
      create: (context) => AccessibilityChatBloc(
        conversationId: conversationId,
        messageService: context.read<XmppService>(),
        chatsService: context.read<XmppService>(),
        emailService: context.read<EmailService?>(),
        contacts: state.contacts,
        initialUnreadCount: unreadCount,
      ),
      child: _AccessibilityChatSync(
        state: state,
        unreadCount: unreadCount,
        builder: builder,
      ),
    );
  }
}

class _AccessibilityChatSync extends StatefulWidget {
  const _AccessibilityChatSync({
    required this.state,
    required this.unreadCount,
    required this.builder,
  });

  final _AccessibilityMenuState state;
  final int unreadCount;
  final Widget Function(BuildContext, AccessibilityChatState? chatState)
  builder;

  @override
  State<_AccessibilityChatSync> createState() => _AccessibilityChatSyncState();
}

class _AccessibilityChatSyncState extends State<_AccessibilityChatSync> {
  List<AccessibilityContact>? _contacts;
  int? _unreadCount;

  @override
  void initState() {
    super.initState();
    _contacts = widget.state.contacts;
    _unreadCount = widget.unreadCount;
  }

  @override
  void didUpdateWidget(covariant _AccessibilityChatSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(_contacts, widget.state.contacts)) {
      _contacts = widget.state.contacts;
      context.read<AccessibilityChatBloc>().add(
        AccessibilityChatContactsUpdated(contacts: widget.state.contacts),
      );
    }
    if (_unreadCount != widget.unreadCount) {
      _unreadCount = widget.unreadCount;
      context.read<AccessibilityChatBloc>().add(
        AccessibilityChatUnreadUpdated(widget.unreadCount),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AccessibilityChatBloc, AccessibilityChatState>(
      builder: (context, chatState) => widget.builder(context, chatState),
    );
  }
}

class _AccessibilityActionContent extends StatelessWidget {
  const _AccessibilityActionContent({
    required this.state,
    required this.chatState,
    required this.sectionsListKey,
    required this.actionsListKey,
    required this.enableActivationShortcut,
    required this.legendFocusNode,
    required this.messageFocusNode,
    required this.composerFocusNode,
    required this.newContactFocusNode,
    required this.legendGroupKey,
    required this.messageCarouselKey,
    required this.composerGroupKey,
    required this.actionsGroupKey,
    required this.actionsFocusNode,
    required this.newContactGroupKey,
    required this.viewportHeight,
    required this.activateItemActivator,
    required this.nextGroupActivator,
    required this.previousGroupActivator,
  });

  final _AccessibilityMenuState state;
  final AccessibilityChatState? chatState;
  final GlobalKey<_AccessibilitySectionListState> sectionsListKey;
  final GlobalKey<_AccessibilitySectionListState> actionsListKey;
  final bool enableActivationShortcut;
  final FocusNode legendFocusNode;
  final FocusNode messageFocusNode;
  final FocusNode composerFocusNode;
  final FocusNode newContactFocusNode;
  final FocusNode actionsFocusNode;
  final GlobalKey legendGroupKey;
  final GlobalKey<_MessageCarouselState> messageCarouselKey;
  final GlobalKey composerGroupKey;
  final GlobalKey actionsGroupKey;
  final GlobalKey newContactGroupKey;
  final double viewportHeight;
  final ShortcutActivator activateItemActivator;
  final ShortcutActivator nextGroupActivator;
  final ShortcutActivator previousGroupActivator;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final breadcrumbLabels = _breadcrumbLabels(state, context);
    final headerTitle = breadcrumbLabels.isNotEmpty
        ? breadcrumbLabels.last
        : _stepLabelFor(context, state.currentEntry);
    final currentRecipients = state.currentEntry.recipients;
    final isConversation = _isChatStep(state.currentEntry);
    final hasChatState = chatState != null;
    final hasComposer = isConversation;
    final hasNewContact =
        state.currentEntry.kind == AccessibilityStepKind.newContact;
    final sections = _sectionsFor(context, state, chatState: chatState);
    final messageSections = sections
        .where((section) => section.id == 'chat-messages')
        .toList();
    final messageSection = messageSections.isNotEmpty
        ? messageSections.first
        : null;
    int activeUnreadCount(
      String? activeConversationId,
      List<AccessibilityContact> recipients,
    ) {
      if (activeConversationId == null) return 0;
      for (final recipient in recipients) {
        if (recipient.recipientKey == activeConversationId) {
          return recipient.unreadCount;
        }
      }
      return 0;
    }

    int messageInitialIndex(
      List<AccessibilityMenuItem> items,
      int unreadCount,
    ) {
      if (items.isEmpty) return 0;
      if (unreadCount <= 0) return 0;
      var remainingUnread = unreadCount;
      for (var index = items.length - 1; index >= 0; index--) {
        final message = items[index].message;
        if (message == null || message.pseudoMessageType != null) {
          continue;
        }
        remainingUnread -= 1;
        if (remainingUnread <= 0) {
          return index;
        }
      }
      return 0;
    }

    final actionSections = hasNewContact
        ? <AccessibilityMenuSection>[]
        : sections.where((section) => section.id != 'chat-messages').toList();
    final hasMessages = messageSections.isNotEmpty;
    final hasSections = actionSections.isNotEmpty;
    final conversationListHeight = _conversationListHeight(
      viewportHeight,
      context.sizing,
    );
    final rootListHeight = _rootListHeight(viewportHeight, context.sizing);
    const statusOrder = NumericFocusOrder(1);
    const legendOrder = NumericFocusOrder(2);
    const messagesOrder = NumericFocusOrder(3);
    const composerOrder = NumericFocusOrder(4);
    const newContactOrder = NumericFocusOrder(3);
    const actionsOrder = NumericFocusOrder(5);
    const actionsListOrder = NumericFocusOrder(6);
    const sectionsOrder = NumericFocusOrder(4);
    final actionStatus = state.statusMessage;
    final actionError = state.errorMessage;
    final chatStatus = isConversation && hasChatState
        ? chatState?.statusMessage
        : null;
    final bannerStatus = actionStatus?.isSuccess == true
        ? _actionStatusLabel(context, actionStatus)
        : _chatStatusLabel(context, chatStatus) ??
              _actionStatusLabel(context, actionStatus);
    final statusForeground =
        actionStatus == AccessibilityActionStatus.discardWarning
        ? context.colorScheme.destructive
        : actionStatus?.isSuccess == true
        ? context.colorScheme.green
        : context.colorScheme.foreground;
    final bannerError =
        _actionErrorLabel(context, actionError) ??
        (state.currentEntry.mayHaveBeenSent
            ? context.l10n.draftPartialSendNotice
            : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!context.designMode.isRefined) ...[
          _AccessibilityMenuNavigation(state: state),
          SizedBox(height: spacing.s),
        ],
        FocusTraversalOrder(
          order: legendOrder,
          child: _AccessibilityGroupMarker(
            group: legendGroupKey,
            child: _KeyboardShortcutLegend(
              firstEntryFocusNode: legendFocusNode,
              groupKey: legendGroupKey,
            ),
          ),
        ),
        SizedBox(height: spacing.s),
        if (bannerStatus != null)
          FocusTraversalOrder(
            order: statusOrder,
            child: _AccessibilityBanner(
              message: bannerStatus,
              color: context.colorScheme.card,
              foreground: statusForeground,
              icon: Icons.check_circle,
            ),
          ),
        if (bannerError != null)
          FocusTraversalOrder(
            order: statusOrder,
            child: _AccessibilityBanner(
              message: bannerError,
              color: context.colorScheme.destructive.withValues(
                alpha: context.motion.tapHoverAlpha,
              ),
              foreground: context.colorScheme.destructive,
              icon: Icons.error_outline,
            ),
          ),
        if (bannerStatus != null || bannerError != null)
          SizedBox(height: spacing.s),
        if (messageSection != null)
          FocusTraversalOrder(
            order: messagesOrder,
            child: _AccessibilityGroupMarker(
              group: messageCarouselKey,
              child: _MessageCarousel(
                key: messageCarouselKey,
                section: messageSection,
                chat: chatState?.chat,
                focusNode: messageFocusNode,
                initialIndex: messageInitialIndex(
                  messageSection.items,
                  activeUnreadCount(
                    _activeConversationIdFor(state.currentEntry),
                    currentRecipients,
                  ),
                ),
              ),
            ),
          ),
        if (hasMessages) SizedBox(height: spacing.s),
        if (hasComposer)
          _AccessibilityComposerSurface(
            state: state,
            enabled: !state.busy,
            composerOrder: composerOrder,
            actionsOrder: actionsOrder,
            composerFocusNode: composerFocusNode,
            actionsFocusNode: actionsFocusNode,
            composerGroupKey: composerGroupKey,
            actionsGroupKey: actionsGroupKey,
            nextGroupActivator: nextGroupActivator,
            previousGroupActivator: previousGroupActivator,
          ),
        if (hasNewContact)
          FocusTraversalOrder(
            order: newContactOrder,
            child: _AccessibilityGroupMarker(
              group: newContactGroupKey,
              child: _NewContactSection(
                state: state,
                focusNode: newContactFocusNode,
                groupKey: newContactGroupKey,
                nextGroupActivator: nextGroupActivator,
                previousGroupActivator: previousGroupActivator,
              ),
            ),
          ),
        if (isConversation && hasSections) SizedBox(height: spacing.s),
        if (isConversation && hasSections)
          SizedBox(
            height: conversationListHeight,
            child: FocusTraversalOrder(
              order: actionsListOrder,
              child: _AccessibilityGroupMarker(
                group: actionsListKey,
                child: Shortcuts(
                  shortcuts: enableActivationShortcut
                      ? {activateItemActivator: const _ActivateItemIntent()}
                      : const {},
                  child: _AccessibilitySectionList(
                    key: actionsListKey,
                    sections: actionSections,
                    headerLabel: headerTitle,
                    autofocus: false,
                    initialIndex: 0,
                  ),
                ),
              ),
            ),
          ),
        if (!isConversation && hasSections)
          SizedBox(
            height: rootListHeight,
            child: FocusTraversalOrder(
              order: sectionsOrder,
              child: _AccessibilityGroupMarker(
                group: sectionsListKey,
                child: Shortcuts(
                  shortcuts: enableActivationShortcut
                      ? {activateItemActivator: const _ActivateItemIntent()}
                      : const {},
                  child: _AccessibilitySectionList(
                    key: sectionsListKey,
                    sections: actionSections,
                    headerLabel: headerTitle,
                    autofocus: !hasComposer && !hasNewContact && !hasMessages,
                  ),
                ),
              ),
            ),
          )
        else if (!isConversation && !hasSections && !hasNewContact)
          SizedBox(
            height: rootListHeight,
            child: FocusTraversalOrder(
              order: sectionsOrder,
              child: Center(
                child: Text(context.l10n.accessibilityNoActionsAvailable),
              ),
            ),
          ),
      ],
    );
  }

  double _conversationListHeight(double viewportHeight, AxiSizing sizing) {
    final heightShare = sizing.dialogMaxHeightFraction / 3;
    final minHeight = sizing.menuItemHeight * 5;
    final maxHeight = sizing.menuItemHeight * 8;
    final heightFromViewport = viewportHeight * heightShare;
    final boundedHeight = heightFromViewport.clamp(minHeight, maxHeight);
    return boundedHeight.toDouble();
  }

  double _rootListHeight(double viewportHeight, AxiSizing sizing) {
    final heightShare = sizing.dialogMaxHeightFraction / 2;
    final minHeight = sizing.menuItemHeight * 6;
    final maxHeight = sizing.menuItemHeight * 12;
    final heightFromViewport = viewportHeight * heightShare;
    final boundedHeight = heightFromViewport.clamp(minHeight, maxHeight);
    return boundedHeight.toDouble();
  }
}

List<String> _breadcrumbLabels(
  _AccessibilityMenuState state,
  BuildContext context,
) => state.stack.map((entry) => _stepLabelFor(context, entry)).toList();

class _AccessibilityMenuNavigation extends StatelessWidget {
  const _AccessibilityMenuNavigation({required this.state});

  final _AccessibilityMenuState state;

  @override
  Widget build(BuildContext context) {
    final breadcrumbs = _breadcrumbLabels(state, context);
    return FocusTraversalOrder(
      order: const NumericFocusOrder(0),
      child: _AccessibilityMenuHeader(
        breadcrumb: breadcrumbs.isNotEmpty
            ? breadcrumbs.last
            : _stepLabelFor(context, state.currentEntry),
        breadcrumbs: breadcrumbs,
        onCrumbSelected: (index) =>
            _AccessibilityMenuScope.of(context)._jumpTo(index),
        onBack: state.stack.length > 1
            ? () => _AccessibilityMenuScope.of(context)._back()
            : null,
        onClose: () => _AccessibilityMenuScope.of(context)._closeMenu(),
      ),
    );
  }
}

class _AccessibilityMenuHeader extends StatelessWidget {
  const _AccessibilityMenuHeader({
    required this.breadcrumb,
    required this.breadcrumbs,
    required this.onClose,
    this.onBack,
    this.onCrumbSelected,
  });

  final String breadcrumb;
  final List<String> breadcrumbs;
  final VoidCallback onClose;
  final VoidCallback? onBack;
  final ValueChanged<int>? onCrumbSelected;

  @override
  Widget build(BuildContext context) {
    final findShortcut = findActionShortcut(EnvScope.of(context).platform);
    final escapeShortcutValue = escapeShortcut();
    final spacing = context.spacing;
    if (context.designMode.isRefined) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (onBack != null) ...[
                AxiIconButton.ghost(
                  onPressed: onBack,
                  iconData: Icons.arrow_back,
                  semanticLabel: context.l10n.commonBack,
                  tooltip: context.l10n.commonBack,
                ),
                SizedBox(width: spacing.s),
              ],
              Expanded(
                child: Semantics(
                  headingLevel: 1,
                  child: Text(breadcrumb, style: context.textTheme.pageTitle),
                ),
              ),
              SizedBox(width: spacing.s),
              AxiIconButton.ghost(
                onPressed: onClose,
                iconData: Icons.close,
                semanticLabel: context.l10n.commonClose,
                tooltip: context.l10n.commonClose,
              ),
            ],
          ),
          if (breadcrumbs.length > 1) ...[
            SizedBox(height: spacing.s),
            _BreadcrumbChain(labels: breadcrumbs, onSelected: onCrumbSelected),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (onBack != null)
              AxiIconButton.ghost(
                onPressed: onBack,
                iconData: Icons.arrow_back,
                semanticLabel: context.l10n.commonBack,
                tooltip: context.l10n.commonBack,
              ),
            const Spacer(),
            AxiIconButton.ghost(
              onPressed: onClose,
              iconData: Icons.close,
              semanticLabel: context.l10n.commonClose,
              tooltip: context.l10n.commonClose,
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              headingLevel: 1,
              child: Text(breadcrumb, style: context.textTheme.h3),
            ),
            SizedBox(height: spacing.xs),
            if (breadcrumbs.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: spacing.xs),
                child: _BreadcrumbChain(
                  labels: breadcrumbs,
                  onSelected: onCrumbSelected,
                ),
              ),
            Wrap(
              spacing: spacing.s,
              runSpacing: spacing.xs,
              children: [
                ShortcutHint(shortcut: findShortcut, dense: true),
                ShortcutHint(shortcut: escapeShortcutValue, dense: true),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _BreadcrumbChain extends StatelessWidget {
  const _BreadcrumbChain({required this.labels, required this.onSelected});

  final List<String> labels;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final connectorStyle = context.textTheme.muted;
    final spacing = context.spacing;
    return Wrap(
      spacing: spacing.xs,
      runSpacing: spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          _BreadcrumbChip(
            label: labels[i],
            index: i,
            total: labels.length,
            onSelected: onSelected,
          ),
          if (i < labels.length - 1) Text('>', style: connectorStyle),
        ],
      ],
    );
  }
}

class _BreadcrumbChip extends StatelessWidget {
  const _BreadcrumbChip({
    required this.label,
    required this.index,
    required this.total,
    required this.onSelected,
  });

  final String label;
  final int index;
  final int total;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Focus(
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          final borderColor = hasFocus
              ? context.colorScheme.primary
              : context.colorScheme.border;
          final borderWidth = hasFocus
              ? context.sizing.progressIndicatorStrokeWidth * 2
              : context.sizing.progressIndicatorStrokeWidth;
          return Semantics(
            button: true,
            focusable: true,
            label: context.l10n.accessibilityBreadcrumbLabel(
              index + 1,
              total,
              label,
            ),
            child: AnimatedContainer(
              duration: baseAnimationDuration,
              decoration: BoxDecoration(
                color: context.colorScheme.card,
                borderRadius: context.radius,
                border: Border.all(color: borderColor, width: borderWidth),
              ),
              child: Material(
                type: MaterialType.transparency,
                borderRadius: context.radius,
                child: InkWell(
                  borderRadius: context.radius,
                  onTap: onSelected == null ? null : () => onSelected!(index),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.s,
                      vertical: spacing.xs,
                    ),
                    child: Text(label, style: context.textTheme.small),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AccessibilityBanner extends StatelessWidget {
  const _AccessibilityBanner({
    required this.message,
    required this.color,
    required this.foreground,
    required this.icon,
  });

  final String message;
  final Color color;
  final Color foreground;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: context.radius),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.s,
            vertical: spacing.s,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: foreground,
                size: context.sizing.menuItemIconSize,
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  message,
                  style: context.textTheme.small.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeyboardShortcutLegend extends StatelessWidget {
  const _KeyboardShortcutLegend({
    required this.firstEntryFocusNode,
    required this.groupKey,
  });

  final FocusNode firstEntryFocusNode;
  final GlobalKey groupKey;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final platformShortcut = findActionShortcut(EnvScope.of(context).platform);
    final escapeShortcutValue = escapeShortcut();
    const nextFocusShortcut = SingleActivator(LogicalKeyboardKey.tab);
    const previousFocusShortcut = SingleActivator(
      LogicalKeyboardKey.tab,
      shift: true,
    );
    const activateShortcut = SingleActivator(LogicalKeyboardKey.enter);
    const nextItemShortcut = SingleActivator(LogicalKeyboardKey.arrowDown);
    const previousItemShortcut = SingleActivator(LogicalKeyboardKey.arrowUp);
    const nextGroupShortcut = SingleActivator(
      LogicalKeyboardKey.arrowDown,
      shift: true,
    );
    const previousGroupShortcut = SingleActivator(
      LogicalKeyboardKey.arrowUp,
      shift: true,
    );
    const firstItemShortcut = SingleActivator(LogicalKeyboardKey.home);
    const lastItemShortcut = SingleActivator(LogicalKeyboardKey.end);
    final entries = [
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutOpenMenu,
        shortcut: platformShortcut,
        focusNode: firstEntryFocusNode,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutBack,
        shortcut: escapeShortcutValue,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutNextFocus,
        shortcut: nextFocusShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutPreviousFocus,
        shortcut: previousFocusShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutActivateItem,
        shortcut: activateShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutNextItem,
        shortcut: nextItemShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutPreviousItem,
        shortcut: previousItemShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutNextGroup,
        shortcut: nextGroupShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutPreviousGroup,
        shortcut: previousGroupShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutFirstItem,
        shortcut: firstItemShortcut,
      ),
      _ShortcutLegendEntry(
        label: l10n.accessibilityShortcutLastItem,
        shortcut: lastItemShortcut,
      ),
    ];
    return Column(
      key: groupKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FocusScope(
          child: Builder(
            builder: (context) {
              final hasFocus = FocusScope.of(context).hasFocus;
              final spacing = context.spacing;
              final borderColor = hasFocus
                  ? context.colorScheme.primary
                  : context.colorScheme.border;
              final borderWidth = hasFocus
                  ? context.sizing.progressIndicatorStrokeWidth * 2
                  : context.sizing.progressIndicatorStrokeWidth;
              return SizedBox(
                width: double.infinity,
                child: AnimatedContainer(
                  duration: baseAnimationDuration,
                  padding: EdgeInsets.all(spacing.xs),
                  decoration: BoxDecoration(
                    borderRadius: context.radius,
                    border: Border.all(color: borderColor, width: borderWidth),
                    color: context.colorScheme.card,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        headingLevel: 2,
                        child: Text(
                          l10n.accessibilityKeyboardShortcutsTitle,
                          style: context.textTheme.small,
                        ),
                      ),
                      SizedBox(height: spacing.xxs),
                      Wrap(
                        spacing: spacing.xxs,
                        runSpacing: spacing.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: entries,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ShortcutLegendEntry extends StatelessWidget {
  const _ShortcutLegendEntry({
    required this.label,
    required this.shortcut,
    this.focusNode,
  });

  final String label;
  final MenuSerializableShortcut shortcut;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textStyle = context.textTheme.muted;
    final description = '$label, ${shortcutLabel(context, shortcut)}';
    return Focus(
      focusNode: focusNode,
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          final borderColor = hasFocus
              ? context.colorScheme.primary
              : context.colorScheme.border;
          final borderWidth = hasFocus
              ? context.sizing.progressIndicatorStrokeWidth * 2
              : context.sizing.progressIndicatorStrokeWidth;
          return Semantics(
            label: context.l10n.accessibilityKeyboardShortcutAnnouncement(
              description,
            ),
            focusable: true,
            readOnly: true,
            child: AnimatedContainer(
              duration: baseAnimationDuration,
              decoration: BoxDecoration(
                borderRadius: context.radius,
                border: Border.all(color: borderColor, width: borderWidth),
                color: context.colorScheme.muted.withValues(
                  alpha: context.motion.tapHoverAlpha / 2,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.xs,
                  vertical: spacing.xxs,
                ),
                child: Wrap(
                  spacing: spacing.xs,
                  runSpacing: spacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(label, style: textStyle),
                    ShortcutHint(shortcut: shortcut, dense: true),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AccessibilityComposerSurface extends StatefulWidget {
  const _AccessibilityComposerSurface({
    required this.state,
    required this.enabled,
    required this.composerOrder,
    required this.actionsOrder,
    required this.composerFocusNode,
    required this.actionsFocusNode,
    required this.composerGroupKey,
    required this.actionsGroupKey,
    required this.nextGroupActivator,
    required this.previousGroupActivator,
  });

  final _AccessibilityMenuState state;
  final bool enabled;
  final FocusOrder composerOrder;
  final FocusOrder actionsOrder;
  final FocusNode composerFocusNode;
  final FocusNode actionsFocusNode;
  final GlobalKey composerGroupKey;
  final GlobalKey actionsGroupKey;
  final ShortcutActivator nextGroupActivator;
  final ShortcutActivator previousGroupActivator;

  @override
  State<_AccessibilityComposerSurface> createState() =>
      _AccessibilityComposerSurfaceState();
}

class _AccessibilityComposerSurfaceState
    extends State<_AccessibilityComposerSurface> {
  late final String _sendOwnerId =
      'accessibility-composer-${identityHashCode(this)}';
  bool _saving = false;
  Future<void>? _sendPreparation;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return BlocBuilder<DraftCubit, DraftState>(
      builder: (context, draftState) {
        final contacts = widget.state.currentEntry.recipients;
        final recipients = contacts
            .map((contact) => contact.recipient)
            .toList(growable: false);
        final partition = recipients.sendPartition;
        final sending =
            _sendPreparation != null || draftState.isSendingOwner(_sendOwnerId);
        final operationActive = _saving || sending;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.state.currentEntry.kind ==
                AccessibilityStepKind.composer) ...[
              AxiButton.outline(
                onPressed: widget.enabled && !operationActive
                    ? () => _AccessibilityMenuScope.of(context)._handleAction(
                        AccessibilityCommandAction(
                          command: AccessibilityCommand.addRecipient,
                        ),
                      )
                    : null,
                child: Text(context.l10n.chatMessageAddRecipients),
              ),
              SizedBox(height: spacing.s),
            ],
            if (recipients.any((recipient) => !recipient.available))
              AxiErrorText(context.l10n.chatComposerDraftRecipientsUnavailable),
            FocusTraversalOrder(
              order: widget.composerOrder,
              child: _AccessibilityGroupMarker(
                group: widget.composerGroupKey,
                child: _ComposerSection(
                  state: widget.state,
                  enabled: widget.enabled && !operationActive,
                  focusNode: widget.composerFocusNode,
                  groupKey: widget.composerGroupKey,
                  nextGroupActivator: widget.nextGroupActivator,
                  previousGroupActivator: widget.previousGroupActivator,
                ),
              ),
            ),
            FocusTraversalOrder(
              order: widget.actionsOrder,
              child: _AccessibilityGroupMarker(
                group: widget.actionsGroupKey,
                child: _ActionButtonsGroup(
                  focusNode: widget.actionsFocusNode,
                  groupKey: widget.actionsGroupKey,
                  sendLoading: sending,
                  canSaveDraft: recipients.canSaveDraft,
                  saveEnabled:
                      recipients.canSaveDraft &&
                      widget.enabled &&
                      !operationActive &&
                      (recipients.isNotEmpty ||
                          widget.state.composerText.trim().isNotEmpty),
                  discardEnabled:
                      widget.enabled &&
                      !operationActive &&
                      (widget.state.currentEntry.draftId != null ||
                          recipients.isNotEmpty ||
                          widget.state.composerText.trim().isNotEmpty),
                  sendEnabled:
                      widget.enabled &&
                      !operationActive &&
                      recipients.isNotEmpty &&
                      recipients.every(
                        (recipient) =>
                            recipient.available &&
                            recipient.target.composeAddress != null,
                      ) &&
                      widget.state.composerText.trim().isNotEmpty &&
                      (context
                              .watch<SettingsCubit>()
                              .state
                              .endpointConfig
                              .smtpEnabled ||
                          partition.email.isEmpty),
                  activateShortcut: const SingleActivator(
                    LogicalKeyboardKey.enter,
                  ),
                  onDiscard: _discard,
                  onSave: _save,
                  onSend: _send,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<Draft> _persistRecipients({
    required List<ComposerRecipient> recipients,
    required String body,
    required int? draftId,
    required DraftCausalToken? causalToken,
  }) {
    return context.read<DraftCubit>().saveDraft(
      id: draftId,
      baseCausalToken: causalToken,
      recipients: recipients.draftRecipientSelections(
        authoritativeRecipients:
            widget.state.currentEntry.authoritativeDraftRecipients,
      ),
      body: body,
    );
  }

  Future<void> _save() async {
    if (_saving ||
        !widget.state.currentEntry.recipients
            .map((contact) => contact.recipient)
            .canSaveDraft ||
        context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return;
    }
    final owner = _AccessibilityMenuScope.of(context);
    final revision = owner.state.composerRevision;
    owner._setComposerActivity(true);
    final entry = widget.state.currentEntry;
    final causalToken = entry.draftCausalToken;
    final recipients = entry.recipients
        .map((contact) => contact.recipient)
        .toList(growable: false);
    setState(() => _saving = true);
    try {
      final draft = await _persistRecipients(
        recipients: recipients,
        body: widget.state.composerText,
        draftId: entry.draftId,
        causalToken: causalToken,
      );
      if (!mounted || owner.state.composerRevision != revision) return;
      owner._adoptDraft(
        DraftSendCheckpoint.savedContents(draft),
        status: AccessibilityActionStatus.draftSaved,
      );
    } on FormatException {
      if (mounted && owner.state.composerRevision == revision) {
        owner._setComposerFeedback(
          error: AccessibilityActionError.draftRecipientsUnavailable,
        );
      }
    } on DraftMutationException {
      if (mounted && owner.state.composerRevision == revision) {
        owner._setComposerFeedback(
          error: AccessibilityActionError.draftConflict,
        );
      }
    } on XmppException {
      if (mounted && owner.state.composerRevision == revision) {
        owner._setComposerFeedback(
          error: AccessibilityActionError.draftSaveFailed,
        );
      }
    } finally {
      if (owner.mounted && owner.state.composerRevision == revision) {
        owner._setComposerActivity(false);
      }
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send() {
    final pending = _sendPreparation;
    if (pending != null) return pending;
    final operation = _prepareAndSend();
    setState(() {
      _sendPreparation = operation;
    });
    return operation;
  }

  Future<void> _prepareAndSend() async {
    final activityOwner = _AccessibilityMenuScope.of(context);
    final revision = activityOwner.state.composerRevision;
    activityOwner._setComposerActivity(true);
    try {
      await _performSend();
    } on XmppException {
      if (mounted && activityOwner.state.composerRevision == revision) {
        activityOwner._setComposerFeedback(
          error: AccessibilityActionError.draftRecipientsUnavailable,
        );
      }
    } on EmailProvisioningException {
      if (mounted && activityOwner.state.composerRevision == revision) {
        activityOwner._setComposerFeedback(
          error: AccessibilityActionError.draftRecipientsUnavailable,
        );
      }
    } on EmailServiceException {
      if (mounted && activityOwner.state.composerRevision == revision) {
        activityOwner._setComposerFeedback(
          error: AccessibilityActionError.draftRecipientsUnavailable,
        );
      }
    } finally {
      if (activityOwner.mounted &&
          activityOwner.state.composerRevision == revision) {
        activityOwner._setComposerActivity(false);
      }
      if (mounted) setState(() => _sendPreparation = null);
    }
  }

  Future<void> _performSend() async {
    final owner = _AccessibilityMenuScope.of(context);
    final composerRevision = widget.state.composerRevision;
    final entry = widget.state.currentEntry;
    final causalToken = entry.draftCausalToken;
    final settings = context.read<SettingsCubit>().state;
    final body = widget.state.composerText;
    final authoritativeRecipients =
        Map<ComposerRecipientKey, DraftRecipientData>.unmodifiable(
          entry.authoritativeDraftRecipients,
        );
    var recipients = List<ComposerRecipient>.unmodifiable(
      entry.recipients.map((contact) => contact.recipient),
    );
    final ComposerSendSource source;
    if (entry.kind == AccessibilityStepKind.composer) {
      final prepared = await prepareMessageSend(
        context,
        recipients: recipients,
      );
      if (!mounted || prepared == null) return;
      recipients = List<ComposerRecipient>.unmodifiable(prepared.recipients);
      source = prepared.source;
    } else {
      final chatId = _activeConversationIdFor(entry);
      if (chatId == null) {
        owner._setComposerFeedback(
          error: AccessibilityActionError.draftRecipientsUnavailable,
        );
        return;
      }
      source = ExistingSendConversation(chatId);
    }
    final partition = recipients.includedRecipients.sendPartition;
    if (!recipients.includedRecipients.canSend) {
      owner._setComposerFeedback(
        error: AccessibilityActionError.draftRecipientsUnavailable,
      );
      return;
    }
    if (!settings.endpointConfig.smtpEnabled && partition.email.isNotEmpty) {
      owner._setComposerFeedback(
        error: AccessibilityActionError.draftEmailUnavailable,
      );
      return;
    }
    if (partition.email.isNotEmpty && settings.emailSendConfirmationEnabled) {
      final decision = await confirmEmailSend(
        context,
        recipients: recipients.visibleRecipientAddresses,
        body: body,
        attachmentNames: const <String>[],
      );
      if (!mounted || decision == null || !decision.confirmed) return;
      if (decision.dontShowAgain) {
        await context.read<SettingsCubit>().setEmailSendConfirmation(false);
        if (!mounted) return;
      }
    }
    if (owner.state.composerRevision != composerRevision) {
      return;
    }
    final outcome = await context.read<DraftCubit>().sendComposerDraft(
      id: entry.draftId,
      causalToken: causalToken,
      recipientSelections: recipients.draftRecipientSelectionsByKey(
        authoritativeRecipients: authoritativeRecipients,
      ),
      recipients: recipients,
      source: source,
      body: body,
      ownerId: _sendOwnerId,
    );
    if (!mounted || owner.state.composerRevision != composerRevision) return;
    if (outcome.succeeded) {
      owner._finishComposer(
        status: AccessibilityActionStatus.draftSent,
        error: outcome.remainingDraft != null
            ? AccessibilityActionError.draftSentClearFailed
            : outcome.localPersistenceFailed
            ? AccessibilityActionError.draftLocalRecordFailed
            : null,
      );
      return;
    }
    final error = outcome.incomplete
        ? AccessibilityActionError.draftPartialSend
        : _failureFor(outcome.failureType);
    final checkpoint = outcome.draftCheckpoint;
    if (checkpoint != null) {
      owner._adoptDraft(checkpoint, error: error);
    } else {
      owner._setComposerFeedback(error: error);
    }
  }

  Future<void> _discard() async {
    if (_saving || context.read<DraftCubit>().isSendOwnerActive(_sendOwnerId)) {
      return;
    }
    final owner = _AccessibilityMenuScope.of(context);
    final revision = owner.state.composerRevision;
    owner._setComposerActivity(true);
    final entry = widget.state.currentEntry;
    setState(() => _saving = true);
    try {
      final draftId = entry.draftId;
      if (draftId != null) {
        await context.read<DraftCubit>().deleteDraft(id: draftId);
      }
      if (!mounted || owner.state.composerRevision != revision) return;
      owner._finishComposer();
      owner._back();
    } on XmppException {
      if (mounted && owner.state.composerRevision == revision) {
        owner._setComposerFeedback(
          error: AccessibilityActionError.draftDiscardFailed,
        );
      }
    } finally {
      if (owner.mounted && owner.state.composerRevision == revision) {
        owner._setComposerActivity(false);
      }
      if (mounted) setState(() => _saving = false);
    }
  }

  AccessibilityActionError _failureFor(DraftSendFailureType? failure) =>
      switch (failure) {
        DraftSendFailureType.noRecipients =>
          AccessibilityActionError.draftNoRecipients,
        DraftSendFailureType.noContent =>
          AccessibilityActionError.draftNoContent,
        DraftSendFailureType.xmppContentTooLong =>
          AccessibilityActionError.messageXmppContentTooLong,
        DraftSendFailureType.emailSubjectTooLong =>
          AccessibilityActionError.messageEmailSubjectTooLong,
        DraftSendFailureType.draftConflict =>
          AccessibilityActionError.draftSendConflict,
        DraftSendFailureType.sendInProgress =>
          AccessibilityActionError.draftSendInProgress,
        DraftSendFailureType.externalSendingUnavailable =>
          AccessibilityActionError.externalSendingUnavailable,
        DraftSendFailureType.forwardDownloadRequired ||
        DraftSendFailureType.sendFailed ||
        null => AccessibilityActionError.draftSendFailed,
      };
}

class _ComposerSection extends StatelessWidget {
  const _ComposerSection({
    required this.state,
    required this.enabled,
    required this.focusNode,
    required this.groupKey,
    required this.nextGroupActivator,
    required this.previousGroupActivator,
  });

  final _AccessibilityMenuState state;
  final bool enabled;
  final FocusNode focusNode;
  final GlobalKey groupKey;
  final ShortcutActivator nextGroupActivator;
  final ShortcutActivator previousGroupActivator;

  @override
  Widget build(BuildContext context) {
    final recipients = state.currentEntry.recipients;
    final methods = recipients
        .map((entry) => entry.recipient)
        .includedTransports;
    final spacing = context.spacing;
    return FocusTraversalGroup(
      key: groupKey,
      policy: OrderedTraversalPolicy(),
      child: Padding(
        padding: EdgeInsets.only(bottom: spacing.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusTraversalOrder(
              order: const NumericFocusOrder(0),
              child: _AccessibilityTextField(
                label: context.l10n.chatComposerMessageHint,
                text: state.composerText,
                controller: _AccessibilityMenuScope.of(
                  context,
                )._composerController,
                onChanged: (value) =>
                    _AccessibilityMenuScope.of(context)._changeComposer(value),
                hintText: context.l10n.accessibilityComposerPlaceholder,
                minLines: 3,
                maxLines: 5,
                enabled: enabled,
                focusNode: focusNode,
                autofocus: false,
                nextGroupActivator: nextGroupActivator,
                previousGroupActivator: previousGroupActivator,
              ),
            ),
            SizedBox(height: spacing.s),
            Text(
              methods.recipientsHeading(context.l10n),
              style: context.textTheme.secondaryControl,
            ),
            FocusTraversalOrder(
              order: const NumericFocusOrder(1),
              child: Material(
                type: MaterialType.transparency,
                child: Wrap(
                  spacing: spacing.s,
                  runSpacing: spacing.s,
                  children: recipients
                      .map(
                        (recipient) => AxiListButton(
                          semanticLabel: context.l10n
                              .accessibilityRecipientLabel(
                                {
                                  recipient.target.localizedDisplayName(
                                    context.l10n,
                                  ),
                                  ?recipient.target.composeAddress,
                                  ?recipient.target.configuredTransport
                                      ?.protocolLabel(context.l10n),
                                }.join(', '),
                              ),
                          leading:
                              methods.length > 1 &&
                                  recipient.target.configuredTransport != null
                              ? Icon(
                                  recipient.target.configuredTransport!.isEmail
                                      ? LucideIcons.mail
                                      : LucideIcons.messageCircle,
                                )
                              : null,
                          trailing: const Icon(Icons.close),
                          onPressed: enabled
                              ? () => _AccessibilityMenuScope.of(
                                  context,
                                )._removeRecipient(recipient.recipientKey)
                              : null,
                          child: Text(
                            recipient.target.localizedDisplayName(context.l10n),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButtonsGroup extends StatelessWidget {
  const _ActionButtonsGroup({
    required this.focusNode,
    required this.groupKey,
    required this.sendLoading,
    required this.discardEnabled,
    required this.saveEnabled,
    required this.canSaveDraft,
    required this.sendEnabled,
    required this.activateShortcut,
    required this.onDiscard,
    required this.onSave,
    required this.onSend,
  });

  final FocusNode focusNode;
  final GlobalKey groupKey;
  final bool sendLoading;
  final bool discardEnabled;
  final bool saveEnabled;
  final bool canSaveDraft;
  final bool sendEnabled;
  final MenuSerializableShortcut activateShortcut;
  final VoidCallback onDiscard;
  final VoidCallback onSave;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return FocusTraversalGroup(
      key: groupKey,
      policy: OrderedTraversalPolicy(),
      child: Focus(
        focusNode: focusNode,
        child: Builder(
          builder: (context) {
            final hasFocus = Focus.of(context).hasFocus;
            final borderColor = hasFocus
                ? context.colorScheme.primary
                : context.colorScheme.border;
            final isNarrow =
                MediaQuery.sizeOf(context).width <
                context.sizing.dialogMaxWidth;
            final saveButton = AxiButton.outline(
              onPressed: saveEnabled ? onSave : null,
              child: Text(context.l10n.draftSave),
            );
            final discardButton = AxiButton.destructive(
              onPressed: discardEnabled ? onDiscard : null,
              child: Text(context.l10n.draftDiscard),
            );
            final sendButton = AxiButton.primary(
              onPressed: sendEnabled ? onSend : null,
              loading: sendLoading,
              child: Wrap(
                spacing: spacing.s,
                runSpacing: spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(context.l10n.commonSend),
                  ShortcutHint(shortcut: activateShortcut, dense: true),
                ],
              ),
            );
            final buttons = isNarrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      discardButton,
                      SizedBox(height: spacing.s),
                      if (canSaveDraft) ...[
                        saveButton,
                        SizedBox(height: spacing.s),
                      ],
                      sendButton,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: discardButton),
                      SizedBox(width: spacing.s),
                      if (canSaveDraft) ...[
                        Expanded(child: saveButton),
                        SizedBox(width: spacing.s),
                      ],
                      Expanded(child: sendButton),
                    ],
                  );
            return Semantics(
              container: true,
              label: context.l10n.accessibilityMessageActionsLabel,
              hint: context.l10n.accessibilityMessageActionsHint,
              child: AnimatedContainer(
                duration: baseAnimationDuration,
                padding: EdgeInsets.all(spacing.s),
                decoration: BoxDecoration(
                  color: context.colorScheme.card,
                  borderRadius: context.radius,
                  border: Border.fromBorderSide(
                    context.borderSide.copyWith(color: borderColor),
                  ),
                ),
                child: buttons,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NewContactSection extends StatelessWidget {
  const _NewContactSection({
    required this.state,
    required this.focusNode,
    required this.groupKey,
    required this.nextGroupActivator,
    required this.previousGroupActivator,
  });

  final _AccessibilityMenuState state;
  final FocusNode focusNode;
  final GlobalKey groupKey;
  final ShortcutActivator nextGroupActivator;
  final ShortcutActivator previousGroupActivator;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final address = state.newContactInput.trim();
    final options = RecipientTransportOptions(
      address,
      context.watch<SettingsCubit>().state.endpointConfig,
      {},
    );
    final owner = _AccessibilityMenuScope.of(context);
    final canSubmit = options.available.isNotEmpty && !state.busy;
    return FocusTraversalGroup(
      key: groupKey,
      policy: WidgetOrderTraversalPolicy(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: spacing.s),
            child: _AccessibilityTextField(
              label: context.l10n.accessibilityNewContactLabel,
              text: state.newContactInput,
              trailing: options.available.length > 1
                  ? RecipientTransportChoiceButton(
                      onPressed: state.busy
                          ? null
                          : () => owner._chooseAddress(address, review: true),
                    )
                  : null,
              onSubmitted: canSubmit
                  ? (_) => _confirmNewContact(context)
                  : null,
              onChanged: (value) =>
                  _AccessibilityMenuScope.of(context)._changeNewContact(value),
              hintText: context.l10n.accessibilityNewContactHint,
              enabled: !state.busy,
              focusNode: focusNode,
              autofocus: true,
              nextGroupActivator: nextGroupActivator,
              previousGroupActivator: previousGroupActivator,
            ),
          ),
          Focus(
            child: Builder(
              builder: (context) {
                final hasFocus = Focus.of(context).hasFocus;
                final borderColor = hasFocus
                    ? context.colorScheme.primary
                    : context.colorScheme.border;
                final borderWidth = hasFocus
                    ? context.sizing.progressIndicatorStrokeWidth * 2
                    : context.sizing.progressIndicatorStrokeWidth;
                return Semantics(
                  container: true,
                  button: true,
                  enabled: canSubmit,
                  label: context.l10n.keyboardShortcutAddRecipient,
                  child: AnimatedContainer(
                    duration: baseAnimationDuration,
                    padding: EdgeInsets.all(spacing.s),
                    decoration: BoxDecoration(
                      color: context.colorScheme.card,
                      borderRadius: context.radius,
                      border: Border.all(
                        color: borderColor,
                        width: borderWidth,
                      ),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: AxiButton.primary(
                        onPressed: canSubmit
                            ? () => _confirmNewContact(context)
                            : null,
                        child: Text(context.l10n.keyboardShortcutAddRecipient),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmNewContact(BuildContext context) async {
  final owner = _AccessibilityMenuScope.of(context);
  final address = owner.state.newContactInput.trim();
  if (address.isEmpty || owner.state.busy) return;
  await owner._chooseAddress(address);
}

Future<void> _handleMenuAction(
  BuildContext context,
  AccessibilityMenuAction action,
) async {
  if (action case AccessibilityInviteDecisionAction(
    accept: true,
  ) when !context.canEditSynced) {
    context.showDisabledActionFeedback(reason: context.contactOfflineReason);
    return;
  }
  if (action case AccessibilityCommandAction(
    command: AccessibilityCommand.openChat,
    contact: final contact?,
  ) when contact.target.chat == null) {
    final owner = _AccessibilityMenuScope.of(context);
    final revision = owner.state.composerRevision;
    if (owner.state.busy) return;
    final resolved = await selectConversationRecipient(
      context,
      target: contact.target,
    );
    if (!context.mounted ||
        resolved == null ||
        owner.state.composerRevision != revision) {
      return;
    }
    await owner._handleAction(
      AccessibilityCommandAction(
        command: AccessibilityCommand.openChat,
        contact: contact.copyWith(
          recipient: contact.recipient.withTarget(resolved),
        ),
      ),
    );
    return;
  }
  if (action is AccessibilityCommandAction &&
      action.command == AccessibilityCommand.confirmNewContact) {
    await _confirmNewContact(context);
    return;
  }
  if (action case AccessibilityCommandAction(
    command: AccessibilityCommand.resumeDraft,
    draft: final Draft draft,
  )) {
    await _resumeDraft(context, draft);
    return;
  }
  await _AccessibilityMenuScope.of(context)._handleAction(action);
}

Future<void> _resumeDraft(BuildContext context, Draft draft) async {
  final owner = _AccessibilityMenuScope.of(context);
  final revision = owner.state.composerRevision;
  final principal = owner.state.myJid;
  bool isCurrent() =>
      owner.mounted &&
      owner.state.composerRevision == revision &&
      owner.state.myJid == principal;
  if (context.read<ComposeWindowCubit>().showOpenDraft(draft.id) != null) {
    _AccessibilityMenuScope.of(context)._closeMenu();
    return;
  }
  try {
    final result = await prepareResolvedDraftForEditing(
      context,
      draft.id,
      expectedDraftSyncId: draft.draftSyncId,
      isCurrent: isCurrent,
    );
    if (!context.mounted || !isCurrent()) {
      return;
    }
    if (result == DraftNotOpened.cancelled) return;
    if (result is! DraftReadyForEditing) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.chatDraftUnavailable));
      return;
    }
    final composeDraft = result.draft;
    if (composeDraft.draft.hasConflict) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.draftConflictChanged));
      return;
    }
    if (composeDraft.draft.subject?.trim().isNotEmpty != true &&
        composeDraft.draft.quoteTarget == null &&
        composeDraft.draft.attachmentMetadata.values.isEmpty &&
        !composeDraft.draft.hasForwardedBlocks &&
        !composeDraft.recipients.any(
          (resolvedRecipient) =>
              resolvedRecipient.recipient.role.trim().toLowerCase() != 'to',
        )) {
      _AccessibilityMenuScope.of(context)._openDraft(composeDraft);
      return;
    }
    _AccessibilityMenuScope.of(context)._closeMenu();
    openComposeDraft(
      context,
      seed: ComposeDraftSeed.fromResolvedDraft(
        composeDraft,
        causalToken: composeDraft.draft.causalToken,
      ),
    );
  } on XmppException {
    if (context.mounted) {
      ShadToaster.maybeOf(
        context,
      )?.show(FeedbackToast.error(message: context.l10n.chatDraftUnavailable));
    }
  }
}

class _AccessibilityTextField extends StatefulWidget {
  const _AccessibilityTextField({
    required this.label,
    required this.text,
    required this.onChanged,
    required this.hintText,
    required this.nextGroupActivator,
    required this.previousGroupActivator,
    this.controller,
    this.trailing,
    this.onSubmitted,
    this.minLines = 1,
    this.maxLines = 1,
    this.enabled = true,
    this.focusNode,
    this.autofocus = false,
  });

  final String label;
  final String text;
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final ValueChanged<String> onChanged;
  final String hintText;
  final ShortcutActivator nextGroupActivator;
  final ShortcutActivator previousGroupActivator;
  final int minLines;
  final int maxLines;
  final bool enabled;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<_AccessibilityTextField> createState() =>
      _AccessibilityTextFieldState();
}

class _AccessibilityTextFieldState extends State<_AccessibilityTextField> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController(text: widget.text);
  late FocusNode _focusNode =
      widget.focusNode ??
      FocusNode(debugLabel: 'accessibility-text-${widget.label}');
  late bool _ownsFocusNode = widget.focusNode == null;
  bool _didAutofocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    _maybeRequestAutofocus();
  }

  @override
  void didUpdateWidget(covariant _AccessibilityTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autofocus != widget.autofocus) {
      _maybeRequestAutofocus();
    }
    if (oldWidget.focusNode != widget.focusNode && widget.focusNode != null) {
      _focusNode.removeListener(_onFocusChanged);
      if (_ownsFocusNode) {
        _focusNode.dispose();
      }
      _focusNode = widget.focusNode!;
      _ownsFocusNode = false;
      _focusNode.addListener(_onFocusChanged);
      _didAutofocus = false;
    }
    if (oldWidget.text != widget.text && _controller.text != widget.text) {
      _controller.text = widget.text;
      _controller.selection = TextSelection.collapsed(
        offset: widget.text.length,
      );
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    _focusNode.removeListener(_onFocusChanged);
    if (_ownsFocusNode) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _onFocusChanged() => setState(() {});

  void _maybeRequestAutofocus() {
    if (!widget.autofocus || _focusNode.hasFocus || _didAutofocus) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_focusNode.canRequestFocus) {
        _focusNode.requestFocus();
        _didAutofocus = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final hasFocus = _focusNode.hasFocus;
    final navigationShortcuts = <ShortcutActivator, Intent>{
      widget.nextGroupActivator: const _NextGroupIntent(),
      widget.previousGroupActivator: const _PreviousGroupIntent(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: context.textTheme.small),
        SizedBox(height: spacing.xs),
        Semantics(
          hint: context.l10n.accessibilityTextFieldHint,
          child: AnimatedContainer(
            duration: baseAnimationDuration,
            decoration: BoxDecoration(
              borderRadius: context.radius,
              border: Border.all(
                color: hasFocus
                    ? context.colorScheme.primary
                    : context.colorScheme.border,
                width: hasFocus
                    ? context.sizing.progressIndicatorStrokeWidth * 2
                    : context.sizing.progressIndicatorStrokeWidth,
              ),
            ),
            padding: EdgeInsets.all(spacing.xxs),
            child: Shortcuts(
              shortcuts: navigationShortcuts,
              child: AxiTextInput(
                semanticsLabel: widget.label,
                controller: _controller,
                focusNode: _focusNode,
                enabled: widget.enabled,
                minLines: widget.minLines,
                maxLines: widget.maxLines,
                placeholder: Text(widget.hintText),
                trailing: widget.trailing,
                onSubmitted: widget.onSubmitted,
                onChanged: widget.onChanged,
                variant: AxiInputVariant.plain,
                decoration: const ShadDecoration(
                  border: ShadBorder.none,
                  focusedBorder: ShadBorder.none,
                  errorBorder: ShadBorder.none,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageCarousel extends StatefulWidget {
  const _MessageCarousel({
    super.key,
    required this.section,
    required this.chat,
    required this.focusNode,
    required this.initialIndex,
  });

  final AccessibilityMenuSection section;
  final Chat? chat;
  final FocusNode focusNode;
  final int initialIndex;

  @override
  State<_MessageCarousel> createState() => _MessageCarouselState();
}

class _MessageCarouselState extends State<_MessageCarousel> {
  late int _currentIndex = _clampIndex(widget.initialIndex);
  bool _appliedInitial = false;
  final _shownImages = <(String, String)>{};

  List<AccessibilityMenuItem> get _items => widget.section.items;

  @override
  void didUpdateWidget(covariant _MessageCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final itemCountChanged = _items.length != oldWidget.section.items.length;
    final initialChanged = widget.initialIndex != oldWidget.initialIndex;
    final targetIndex = _clampIndex(widget.initialIndex);
    final clampedCurrent = _clampIndex(_currentIndex);
    if (itemCountChanged || initialChanged) {
      if (_currentIndex != targetIndex) {
        setState(() {
          _currentIndex = targetIndex;
        });
      } else if (clampedCurrent != _currentIndex) {
        setState(() {
          _currentIndex = clampedCurrent;
        });
      }
      _appliedInitial = false;
      return;
    }
    if (clampedCurrent != _currentIndex) {
      setState(() {
        _currentIndex = clampedCurrent;
      });
    }
  }

  void focusInitial() {
    if (!_appliedInitial) {
      _setIndex(_clampIndex(widget.initialIndex));
      _appliedInitial = true;
      return;
    }
    _requestFocus();
  }

  void focusCurrent() => _requestFocus();
  void nextMessage() => _setIndex(_currentIndex + 1);
  void previousMessage() => _setIndex(_currentIndex - 1);
  void firstMessage() => _setIndex(0);
  void lastMessage() => _setIndex(_items.isEmpty ? 0 : _items.length - 1);

  int _clampIndex(int value) {
    if (_items.isEmpty) return 0;
    return value.clamp(0, _items.length - 1);
  }

  void _setIndex(int value) {
    final clamped = _clampIndex(value);
    if (clamped != _currentIndex) {
      setState(() {
        _currentIndex = clamped;
      });
    }
    _requestFocus();
  }

  void _requestFocus() {
    if (widget.focusNode.canRequestFocus) {
      widget.focusNode.requestFocus();
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final logicalKey = event.logicalKey;
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final hasShift =
        pressed.contains(LogicalKeyboardKey.shiftLeft) ||
        pressed.contains(LogicalKeyboardKey.shiftRight) ||
        pressed.contains(LogicalKeyboardKey.shift);
    if (hasShift &&
        (logicalKey == LogicalKeyboardKey.arrowDown ||
            logicalKey == LogicalKeyboardKey.arrowUp)) {
      return KeyEventResult.ignored;
    }
    if (logicalKey == LogicalKeyboardKey.arrowDown) {
      nextMessage();
      return KeyEventResult.handled;
    }
    if (logicalKey == LogicalKeyboardKey.arrowUp) {
      previousMessage();
      return KeyEventResult.handled;
    }
    if (logicalKey == LogicalKeyboardKey.home) {
      firstMessage();
      return KeyEventResult.handled;
    }
    if (logicalKey == LogicalKeyboardKey.end) {
      lastMessage();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final spacing = context.spacing;
    final locate = context.read;
    final hasFocus = widget.focusNode.hasFocus;
    final hasItems = items.isNotEmpty;
    final clampedIndex = _currentIndex.clamp(
      0,
      hasItems ? items.length - 1 : 0,
    );
    final currentItem = hasItems ? items[clampedIndex] : null;
    final currentMessage = currentItem?.message;
    final attachment = currentItem?.attachment;
    final chat = widget.chat;
    final settings = context.watch<SettingsCubit>().state;
    final resolution = currentMessage == null
        ? null
        : resolveAttachmentDownloadResolution(
            message: currentMessage,
            metadataId: attachment?.id,
            chat: chat,
          );
    final imageKey = (currentMessage?.chatId, currentMessage?.stanzaID);
    final restriction = currentMessage == null
        ? null
        : attachmentDownloadRestriction(
            chat,
            currentMessage,
            blocked: context.select<BlocklistCubit?, bool?>(
              (bloc) => resolution == AttachmentDownloadResolution.attachment
                  ? chat != null &&
                        bloc?.state.entryForConversation(chat) != null
                  : bloc?.state.blocksEmailContent(chat, currentMessage),
            ),
            l10n: context.l10n,
          );
    final needsPermission =
        resolution?.needsEmailImagePermission(attachment) == true &&
        currentMessage?.isFromAccessibilityChatOwner(chat) != true &&
        chat?.allowsEmailRemoteImages(
              globalEnabled: settings.autoLoadEmailImages,
            ) !=
            true &&
        !_shownImages.contains(imageKey);
    final download = AttachmentDownloadDelegate(() async {
      if (currentMessage == null ||
          attachment == null ||
          chat?.chatId != currentMessage.chatId ||
          restriction != null) {
        return false;
      }
      if (resolution?.usesFullEmailDownload == true) {
        return locate<AccessibilityChatBloc>().downloadEmailMessage(
          currentMessage,
        );
      }
      return locate<AccessibilityChatBloc>().downloadInboundAttachment(
        metadataId: attachment.id,
        messageId: currentMessage.stanzaID,
        chatId: currentMessage.chatId,
      );
    });
    final showMetadata = currentItem?.showMetadata ?? false;
    final senderLabel = currentItem?.senderLabel ?? '';
    final timestampLabel = currentItem?.timestampLabel ?? '';
    final attachmentLabel = currentItem?.attachmentLabel;
    final rawBody = (currentMessage?.body ?? '').trim();
    final positionLabel = hasItems
        ? context.l10n.accessibilityMessagePosition(
            clampedIndex + 1,
            items.length,
          )
        : context.l10n.accessibilityNoMessages;
    final metadataValue = showMetadata && senderLabel.isNotEmpty
        ? (timestampLabel.isNotEmpty
              ? context.l10n.accessibilityMessageMetadata(
                  senderLabel,
                  timestampLabel,
                )
              : context.l10n.accessibilityMessageFrom(senderLabel))
        : null;
    final borderColor = hasFocus
        ? context.colorScheme.primary
        : context.colorScheme.border;
    final borderWidth = hasFocus
        ? context.sizing.progressIndicatorStrokeWidth * 2
        : context.sizing.progressIndicatorStrokeWidth;
    final borderRadius = context.radius;
    final shadows = hasFocus
        ? [
            BoxShadow(
              color: context.colorScheme.primary.withValues(
                alpha: context.motion.tapSplashAlpha,
              ),
              blurRadius: context.sizing.modalShadowBlur / 2,
              offset: Offset(0, context.sizing.modalShadowOffsetY / 4),
            ),
          ]
        : const <BoxShadow>[];
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _handleKey,
      child: Semantics(
        container: true,
        focusable: true,
        label: positionLabel,
        value: metadataValue,
        hint: context.l10n.accessibilityMessageNavigationHint,
        child: ClipRRect(
          borderRadius: borderRadius,
          child: AnimatedContainer(
            duration: baseAnimationDuration,
            padding: EdgeInsets.all(spacing.s),
            decoration: BoxDecoration(
              color: hasFocus
                  ? context.colorScheme.primary.withValues(
                      alpha:
                          context.motion.tapHoverAlpha -
                          (context.motion.tapHoverAlpha / 4),
                    )
                  : context.colorScheme.card,
              borderRadius: borderRadius,
              border: Border.all(color: borderColor, width: borderWidth),
              boxShadow: shadows,
            ),
            child: AnimatedSize(
              duration: baseAnimationDuration,
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(positionLabel, style: context.textTheme.muted),
                  SizedBox(height: spacing.s),
                  if (showMetadata && senderLabel.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(bottom: spacing.xs),
                      child: Text(
                        metadataValue ??
                            context.l10n.accessibilityMessageFrom(senderLabel),
                        style: context.textTheme.muted,
                      ),
                    ),
                  if (rawBody.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(bottom: spacing.xs),
                      child: Text(rawBody, style: context.textTheme.p),
                    ),
                  if (attachment != null && currentMessage != null)
                    Semantics(
                      label:
                          attachmentLabel ??
                          context.l10n.accessibilityAttachmentGeneric,
                      child: ChatAttachmentPreview(
                        key: ValueKey((
                          currentMessage.chatId,
                          currentMessage.stanzaID,
                          attachment.id,
                        )),
                        metadata: attachment,
                        allowed: restriction == null && !needsPermission,
                        restrictionReason: restriction,
                        imagePermission: restriction == null && needsPermission
                            ? AttachmentImagePermission(
                                onShowOnce: () => setState(
                                  () => _shownImages.add((
                                    currentMessage.chatId,
                                    currentMessage.stanzaID,
                                  )),
                                ),
                                onAlwaysShow:
                                    attachment
                                            .canRememberRemoteImagePermission &&
                                        chat?.canRememberEmailImagesFor(
                                              currentMessage,
                                            ) ==
                                            true
                                    ? () => locate<AccessibilityChatBloc>()
                                          .allowSenderImages(currentMessage)
                                    : null,
                              )
                            : null,
                        downloadDelegate: download,
                        metadataReloadDelegate:
                            AttachmentMetadataReloadDelegate(
                              () => locate<AccessibilityChatBloc>()
                                  .reloadFileMetadata(attachment.id),
                            ),
                      ),
                    )
                  else if (attachmentLabel != null && rawBody.isEmpty)
                    Text(attachmentLabel, style: context.textTheme.p),
                  if (rawBody.isEmpty &&
                      attachment == null &&
                      (attachmentLabel == null || attachmentLabel.isEmpty))
                    Text(
                      context.l10n.accessibilityMessageNoContent,
                      style: context.textTheme.muted,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccessibilitySectionList extends StatefulWidget {
  const _AccessibilitySectionList({
    super.key,
    required this.sections,
    required this.headerLabel,
    this.autofocus = true,
    this.initialIndex,
  });

  final List<AccessibilityMenuSection> sections;
  final String headerLabel;
  final bool autofocus;
  final int? initialIndex;

  @override
  State<_AccessibilitySectionList> createState() =>
      _AccessibilitySectionListState();
}

class _AccessibilitySectionListState extends State<_AccessibilitySectionList> {
  final ScrollController _scrollController = ScrollController();
  List<FocusNode> _itemNodes = <FocusNode>[];
  int? _lastFocusedIndex;
  bool _hasFocusedItem = false;

  bool get isEditingText {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null) return false;
    final focusContext = focus.context;
    if (focusContext == null || !focusContext.mounted) return false;
    return focusContext.widget is widgets.EditableText ||
        focusContext.widget is axi_ui.EditableText;
  }

  @override
  void initState() {
    super.initState();
    _refreshStructure();
  }

  @override
  void didUpdateWidget(covariant _AccessibilitySectionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refreshStructure();
  }

  @override
  void dispose() {
    _disposeNodes();
    _scrollController.dispose();
    super.dispose();
  }

  void focusFirstItem() => _focusIndex(0);
  void focusLastItem() => _focusIndex(_itemNodes.length - 1);
  void focusInitial({int? fallbackIndex}) {
    final current = _currentIndex();
    if (current != null) {
      _focusIndex(current);
      return;
    }
    _focusIndex(fallbackIndex ?? widget.initialIndex ?? 0);
  }

  void focusNextItem() {
    final current = _currentIndex();
    _focusIndex(current == null ? 0 : current + 1);
  }

  void focusPreviousItem() {
    final current = _currentIndex();
    _focusIndex(current == null ? 0 : current - 1);
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    var nodeIndex = 0;
    final spacing = context.spacing;
    for (
      var sectionIndex = 0;
      sectionIndex < widget.sections.length;
      sectionIndex++
    ) {
      final section = widget.sections[sectionIndex];
      final sectionLabel =
          section.title ?? context.l10n.accessibilityActionsTitle;
      final isDuplicateTitle =
          section.title != null && section.title == widget.headerLabel;
      children.add(
        Semantics(
          container: true,
          label: context.l10n.accessibilitySectionSummary(
            sectionLabel,
            section.items.length,
          ),
          child: section.title != null && !isDuplicateTitle
              ? Padding(
                  padding: EdgeInsets.only(bottom: spacing.s),
                  child: Semantics(
                    headingLevel: 2,
                    child: Text(
                      section.title!,
                      style: context.textTheme.sectionLabelM,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      );
      for (final item in section.items) {
        final focusNode = nodeIndex < _itemNodes.length
            ? _itemNodes[nodeIndex]
            : null;
        children.add(
          Padding(
            padding: EdgeInsets.only(bottom: spacing.s),
            child: SyncedEditControl(
              reason:
                  item.action is AccessibilityInviteDecisionAction &&
                      (item.action as AccessibilityInviteDecisionAction).accept
                  ? context.contactOfflineReason
                  : null,
              child: _AccessibilityActionTile(
                item: item,
                index: nodeIndex,
                totalCount: _itemNodes.length,
                sectionLabel: sectionLabel,
                focusNode: focusNode,
                autofocus: widget.autofocus && nodeIndex == 0,
                onFocused: () => _lastFocusedIndex = nodeIndex,
                onFocusChanged: (hasFocus) =>
                    _handleFocusChanged(nodeIndex, hasFocus),
                onTap: () => _handleMenuAction(context, item.action),
                onDismiss: item.dismissId == null
                    ? null
                    : () => _AccessibilityMenuScope.of(context)._handleAction(
                        AccessibilityDismissHighlightAction(
                          highlightId: item.dismissId!,
                        ),
                      ),
              ),
            ),
          ),
        );
        nodeIndex++;
      }
      final hasMoreSections = sectionIndex < widget.sections.length - 1;
      if (hasMoreSections) {
        children.add(SizedBox(height: spacing.s));
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final borderColor = _hasFocusedItem
            ? context.colorScheme.primary
            : context.colorScheme.border;
        final borderWidth = _hasFocusedItem
            ? context.sizing.progressIndicatorStrokeWidth * 2
            : context.sizing.progressIndicatorStrokeWidth;
        return Semantics(
          container: true,
          label: context.l10n.accessibilityActionListLabel(_itemNodes.length),
          hint: context.l10n.accessibilityActionListHint,
          explicitChildNodes: true,
          child: AnimatedContainer(
            duration: baseAnimationDuration,
            padding: EdgeInsets.all(spacing.xs),
            decoration: BoxDecoration(
              borderRadius: context.radius,
              border: Border.all(color: borderColor, width: borderWidth),
            ),
            child: ListView.builder(
              controller: _scrollController,
              physics: const ClampingScrollPhysics(),
              semanticChildCount: children.length,
              itemCount: children.length,
              itemBuilder: (context, index) => children[index],
            ),
          ),
        );
      },
    );
  }

  void _refreshStructure() {
    final itemCount = widget.sections.fold<int>(
      0,
      (total, section) => total + section.items.length,
    );
    if (itemCount != _itemNodes.length) {
      _disposeNodes();
      _itemNodes = List.generate(
        itemCount,
        (index) => FocusNode(debugLabel: 'accessibility-item-$index'),
      );
    }
    if (_lastFocusedIndex != null &&
        (_lastFocusedIndex! < 0 || _lastFocusedIndex! >= _itemNodes.length)) {
      _lastFocusedIndex = null;
    }
    _hasFocusedItem = _itemNodes.any((node) => node.hasFocus);
    if (widget.autofocus &&
        _itemNodes.isNotEmpty &&
        _lastFocusedIndex == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final target = (widget.initialIndex ?? 0).clamp(
            0,
            _itemNodes.length - 1,
          );
          _focusIndex(target);
        }
      });
    }
  }

  void activateFocused() {
    final current = _currentIndex();
    if (current == null || current < 0 || current >= _itemNodes.length) return;
    final item = _itemForIndex(current);
    if (item == null ||
        item.disabled ||
        item.kind == AccessibilityMenuItemKind.readOnly) {
      return;
    }
    if (!mounted) return;
    _handleMenuAction(context, item.action);
  }

  int? _currentIndex() {
    if (_itemNodes.isEmpty) return null;
    if (_lastFocusedIndex != null &&
        _lastFocusedIndex! >= 0 &&
        _lastFocusedIndex! < _itemNodes.length &&
        _itemNodes[_lastFocusedIndex!].hasFocus) {
      return _lastFocusedIndex;
    }
    final index = _itemNodes.indexWhere((node) => node.hasFocus);
    return index == -1 ? null : index;
  }

  AccessibilityMenuItem? _itemForIndex(int index) {
    var cursor = 0;
    for (final section in widget.sections) {
      for (final item in section.items) {
        if (cursor == index) {
          return item;
        }
        cursor++;
      }
    }
    return null;
  }

  void _focusIndex(int index) {
    if (_itemNodes.isEmpty) return;
    final previousIndex = _lastFocusedIndex;
    final clamped = index.clamp(0, _itemNodes.length - 1);
    final focusNode = _itemNodes[clamped];
    _lastFocusedIndex = clamped;
    if (!focusNode.hasFocus) {
      focusNode.requestFocus();
    }
    _scrollToIndex(clamped, previousIndex);
  }

  void _handleFocusChanged(int index, bool hasFocus) {
    if (!mounted) return;
    if (hasFocus) {
      final previousIndex = _lastFocusedIndex;
      _lastFocusedIndex = index;
      _scrollToIndex(index, previousIndex);
      if (!_hasFocusedItem) {
        setState(() {
          _hasFocusedItem = true;
        });
      }
      return;
    }
    final anyFocused = _itemNodes.any((node) => node.hasFocus);
    if (_hasFocusedItem != anyFocused) {
      setState(() {
        _hasFocusedItem = anyFocused;
      });
    }
  }

  void _scrollToIndex(int index, int? previousIndex) {
    if (index < 0 || index >= _itemNodes.length) return;
    final focusContext = _itemNodes[index].context;
    if (focusContext == null) return;
    final movingUp = previousIndex != null && index < previousIndex;
    final alignmentPolicy = movingUp
        ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
        : ScrollPositionAlignmentPolicy.keepVisibleAtEnd;
    Scrollable.ensureVisible(
      focusContext,
      duration: baseAnimationDuration,
      curve: Curves.easeInOutCubic,
      alignment: movingUp ? 0.05 : 0.95,
      alignmentPolicy: alignmentPolicy,
    );
  }

  void _disposeNodes() {
    for (final node in _itemNodes) {
      node.dispose();
    }
    _itemNodes = <FocusNode>[];
  }
}

class _AccessibilityActionTile extends StatelessWidget {
  const _AccessibilityActionTile({
    required this.item,
    required this.index,
    required this.totalCount,
    required this.sectionLabel,
    required this.onTap,
    this.onDismiss,
    this.focusNode,
    this.autofocus = false,
    this.onFocused,
    this.onFocusChanged,
  });

  final AccessibilityMenuItem item;
  final int index;
  final int totalCount;
  final String sectionLabel;
  final VoidCallback onTap;
  final VoidCallback? onDismiss;
  final FocusNode? focusNode;
  final bool autofocus;
  final VoidCallback? onFocused;
  final ValueChanged<bool>? onFocusChanged;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final isReadOnly = item.kind == AccessibilityMenuItemKind.readOnly;
    final tileColor = item.highlight
        ? context.colorScheme.primary.withValues(
            alpha: context.motion.tapHoverAlpha,
          )
        : context.colorScheme.card;
    final foreground = item.destructive
        ? context.colorScheme.destructive
        : context.colorScheme.foreground;
    final positionLabel = context.l10n.accessibilityActionItemPosition(
      index + 1,
      totalCount,
      sectionLabel,
    );
    final semanticsLabel = [
      item.label,
      if (item.description != null && item.description!.isNotEmpty)
        item.description!,
    ].join(', ');
    return Focus(
      focusNode: focusNode,
      autofocus: autofocus,
      canRequestFocus: true,
      onFocusChange: (hasFocus) {
        if (hasFocus) {
          onFocused?.call();
        }
        onFocusChanged?.call(hasFocus);
      },
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          final borderColor = hasFocus
              ? context.colorScheme.primary
              : context.colorScheme.border;
          final borderWidth = hasFocus
              ? context.sizing.progressIndicatorStrokeWidth * 2
              : context.sizing.progressIndicatorStrokeWidth;
          final isEnabled = isReadOnly ? true : !item.disabled;
          return Semantics(
            button: !isReadOnly,
            focusable: true,
            label: semanticsLabel,
            enabled: isEnabled,
            value: positionLabel,
            onTap: isReadOnly || item.disabled ? null : onTap,
            hint: isReadOnly
                ? context.l10n.accessibilityActionReadOnlyHint
                : item.disabled
                ? null
                : context.l10n.accessibilityActionActivateHint,
            child: AnimatedContainer(
              duration: baseAnimationDuration,
              decoration: BoxDecoration(
                color: tileColor,
                borderRadius: context.radius,
                border: Border.all(color: borderColor, width: borderWidth),
                boxShadow: [
                  if (hasFocus)
                    BoxShadow(
                      color: context.colorScheme.primary.withValues(
                        alpha:
                            context.motion.tapSplashAlpha +
                            (context.motion.tapHoverAlpha / 4),
                      ),
                      blurRadius: context.sizing.modalShadowBlur / 4,
                      offset: Offset(0, context.sizing.modalShadowOffsetY / 8),
                    ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                borderRadius: context.radius,
                child: InkWell(
                  onTap: isReadOnly || item.disabled ? null : onTap,
                  borderRadius: context.radius,
                  focusColor: context.colorScheme.primary.withValues(
                    alpha:
                        context.motion.tapHoverAlpha +
                        (context.motion.tapHoverAlpha / 4),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.m,
                      vertical: spacing.s,
                    ),
                    child: Row(
                      children: [
                        if (item.icon != null)
                          Padding(
                            padding: EdgeInsets.only(right: spacing.s),
                            child: Icon(item.icon, color: foreground),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.label, style: context.textTheme.p),
                              if (item.description != null)
                                Text(
                                  item.description!,
                                  style: context.textTheme.muted,
                                ),
                            ],
                          ),
                        ),
                        if (item.badge != null)
                          Container(
                            decoration: BoxDecoration(
                              color: context.colorScheme.secondary.withValues(
                                alpha:
                                    context.motion.tapSplashAlpha +
                                    (context.motion.tapHoverAlpha / 4),
                              ),
                              borderRadius: context.radius,
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: spacing.s,
                              vertical: spacing.xs,
                            ),
                            child: Text(
                              item.badge!,
                              style: context.textTheme.small,
                            ),
                          ),
                        if (onDismiss != null) ...[
                          SizedBox(width: spacing.s),
                          AxiIconButton.ghost(
                            iconData: Icons.notifications_off_outlined,
                            tooltip: context.l10n.commonDismiss,
                            semanticLabel:
                                context.l10n.accessibilityDismissHighlight,
                            onPressed: onDismiss,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AccessibilityDismissIntent extends Intent {
  const _AccessibilityDismissIntent();
}

class _NextItemIntent extends Intent {
  const _NextItemIntent();
}

class _PreviousItemIntent extends Intent {
  const _PreviousItemIntent();
}

class _NextGroupIntent extends Intent {
  const _NextGroupIntent();
}

class _PreviousGroupIntent extends Intent {
  const _PreviousGroupIntent();
}

class _FirstItemIntent extends Intent {
  const _FirstItemIntent();
}

class _LastItemIntent extends Intent {
  const _LastItemIntent();
}

class _ActivateItemIntent extends Intent {
  const _ActivateItemIntent();
}
