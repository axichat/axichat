// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'accessibility_chat_bloc.dart';

sealed class AccessibilityChatEvent extends Equatable {
  const AccessibilityChatEvent();

  @override
  List<Object?> get props => const [];
}

class _AccessibilityChatOpened extends AccessibilityChatEvent {
  const _AccessibilityChatOpened();
}

class AccessibilityChatContactsUpdated extends AccessibilityChatEvent {
  const AccessibilityChatContactsUpdated({required this.contacts});

  final List<AccessibilityContact> contacts;

  @override
  List<Object?> get props => [contacts];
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
