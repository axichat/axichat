// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'accessibility_chat_bloc.dart';

sealed class AccessibilityChatEvent extends Equatable {
  const AccessibilityChatEvent();

  @override
  List<Object?> get props => const [];
}

class AccessibilityChatContactsUpdated extends AccessibilityChatEvent {
  const AccessibilityChatContactsUpdated({
    required this.contacts,
    required this.myJid,
  });

  final List<AccessibilityContact> contacts;
  final String? myJid;

  @override
  List<Object?> get props => [contacts, myJid];
}

class AccessibilityChatUnreadUpdated extends AccessibilityChatEvent {
  const AccessibilityChatUnreadUpdated(this.unreadCount);

  final int unreadCount;

  @override
  List<Object?> get props => [unreadCount];
}

class AccessibilityChatMessagesUpdated extends AccessibilityChatEvent {
  const AccessibilityChatMessagesUpdated({
    required this.conversationId,
    required this.messages,
  });

  final String conversationId;
  final List<Message> messages;

  @override
  List<Object?> get props => [conversationId, messages];
}
