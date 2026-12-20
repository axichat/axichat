// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'accessibility_chat_bloc.dart';

class AccessibilityChatState extends Equatable {
  static const Object _unset = Object();

  const AccessibilityChatState({
    required this.conversationId,
    required this.messages,
    required this.attachments,
    required this.statusMessage,
    this.chat,
  });

  const AccessibilityChatState.initial({required this.conversationId})
    : chat = null,
      messages = const [],
      attachments = const <String, List<FileMetadataData>>{},
      statusMessage = null;

  final String conversationId;
  final Chat? chat;
  final List<Message> messages;
  final Map<String, List<FileMetadataData>> attachments;
  final AccessibilityChatStatus? statusMessage;

  AccessibilityChatState copyWith({
    Object? chat = _unset,
    List<Message>? messages,
    Map<String, List<FileMetadataData>>? attachments,
    Object? statusMessage = _unset,
  }) => AccessibilityChatState(
    conversationId: conversationId,
    chat: identical(chat, _unset) ? this.chat : chat as Chat?,
    messages: messages ?? this.messages,
    attachments: attachments ?? this.attachments,
    statusMessage: statusMessage == _unset
        ? this.statusMessage
        : statusMessage as AccessibilityChatStatus?,
  );

  @override
  List<Object?> get props => [
    conversationId,
    chat,
    messages,
    attachments,
    statusMessage,
  ];
}
