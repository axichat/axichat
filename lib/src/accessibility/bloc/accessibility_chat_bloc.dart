// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/accessibility/accessibility_flow.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'accessibility_chat_event.dart';
part 'accessibility_chat_state.dart';

class AccessibilityChatBloc
    extends Bloc<AccessibilityChatEvent, AccessibilityChatState> {
  AccessibilityChatBloc({
    required String conversationId,
    required MessageService messageService,
    required ChatsService chatsService,
    EmailService? emailService,
    required List<AccessibilityContact> contacts,
    required int initialUnreadCount,
  }) : _conversationId = conversationId,
       _messageService = messageService,
       _chatsService = chatsService,
       _emailService = emailService,
       _contacts = contacts,
       _log = Logger('AccessibilityChatBloc'),
       super(AccessibilityChatState.initial(conversationId: conversationId)) {
    on<AccessibilityChatContactsUpdated>(_onContactsUpdated);
    on<AccessibilityChatUnreadUpdated>(_onUnreadUpdated);
    on<AccessibilityChatMessagesUpdated>(_onMessagesUpdated);
    _startMessageStreamInternal(initialUnreadCount);
  }

  final String _conversationId;
  final MessageService _messageService;
  final ChatsService _chatsService;
  final EmailService? _emailService;
  final Logger _log;

  List<AccessibilityContact> _contacts;
  StreamSubscription<List<Message>>? _messageSubscription;
  int _messageStreamLimit = 0;

  Future<bool> downloadInboundAttachment({
    required String chatId,
    required String metadataId,
    required String messageId,
  }) async {
    try {
      final downloadedPath = await _messageService.downloadInboundAttachment(
        metadataId: metadataId,
        messageKey: (chatId: chatId, stanzaId: messageId),
      );
      return downloadedPath?.trim().isNotEmpty == true;
    } on XmppException catch (error, stackTrace) {
      _log.warning(
        'Failed to download accessibility attachment $metadataId',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<FileMetadataData?> reloadFileMetadata(String metadataId) async {
    try {
      return await _messageService.loadFileMetadata(metadataId);
    } on XmppException catch (error, stackTrace) {
      _log.warning(
        'Failed to reload accessibility attachment metadata $metadataId',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<Chat?> loadChat() async {
    try {
      return await _messageService.loadChat(_conversationId);
    } on XmppException catch (error, stackTrace) {
      _log.warning(
        'Failed to load accessibility chat $_conversationId',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<bool> allowSenderImages(Message message) async {
    if (message.chatId != _conversationId) return false;
    return _chatsService.allowEmailImagesFromSender(message);
  }

  Future<bool> downloadEmailMessage(Message message) async {
    final service = _emailService;
    if (service == null || message.chatId != _conversationId) return false;
    return service.requestEmailContentPreparation(
      message,
      priority: EmailContentPreparationPriority.manual,
    );
  }

  @override
  Future<void> close() async {
    await _messageSubscription?.cancel();
    return super.close();
  }

  void _onContactsUpdated(
    AccessibilityChatContactsUpdated event,
    Emitter<AccessibilityChatState> emit,
  ) {
    _contacts = event.contacts;
  }

  Future<void> _onUnreadUpdated(
    AccessibilityChatUnreadUpdated event,
    Emitter<AccessibilityChatState> emit,
  ) async {
    final desiredLimit = _messageWindowForUnread(event.unreadCount);
    if (desiredLimit > _messageStreamLimit) {
      await _startMessageStream(event.unreadCount);
    }
  }

  Future<void> _startMessageStream(int unreadCount) async {
    await _messageSubscription?.cancel();
    _messageSubscription = null;
    _startMessageStreamInternal(unreadCount);
  }

  void _startMessageStreamInternal(int unreadCount) {
    final messagePageSize = _messageWindowForUnread(unreadCount);
    _messageStreamLimit = messagePageSize;
    _messageSubscription = _messageService
        .messageStreamForChat(_conversationId, end: messagePageSize)
        .listen(
          (messages) => add(
            AccessibilityChatMessagesUpdated(
              conversationId: _conversationId,
              messages: messages,
            ),
          ),
          onError: (error, stackTrace) {
            _log.safeWarning(
              'Message stream error for $_conversationId',
              error,
              stackTrace,
            );
          },
        );
  }

  Future<void> _onMessagesUpdated(
    AccessibilityChatMessagesUpdated event,
    Emitter<AccessibilityChatState> emit,
  ) async {
    if (_conversationId != event.conversationId) return;
    final chat = await loadChat();
    final previousIds = state.messages.map(_messageId).toSet();
    final ordered = List<Message>.of(event.messages)
      ..sort(
        (a, b) => (a.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(b.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0)),
      );
    final attachments = await _loadAttachments(ordered);
    final newMessages = ordered
        .where((message) => !previousIds.contains(_messageId(message)))
        .toList();
    final latest = newMessages.isNotEmpty ? newMessages.last : null;
    AccessibilityChatStatusIncomingMessage? incomingStatus;
    if (latest != null) {
      final sender = _contacts.senderFor(latest, chat);
      incomingStatus = AccessibilityChatStatusIncomingMessage(
        sender: sender.contact,
        isSelf: sender.isSelf,
        timestamp: latest.timestamp,
      );
    }
    emit(
      state.copyWith(
        messages: ordered,
        attachments: attachments,
        statusMessage: incomingStatus ?? state.statusMessage,
      ),
    );
  }

  Future<Map<String, List<FileMetadataData>>> _loadAttachments(
    List<Message> messages,
  ) async {
    if (messages.isEmpty) {
      return const <String, List<FileMetadataData>>{};
    }
    try {
      final messageIds = messages.map(_messageId).toList(growable: false);
      final metadataCache = <String, FileMetadataData?>{};
      Future<FileMetadataData?> resolveMetadata(String metadataId) async {
        if (metadataCache.containsKey(metadataId)) {
          return metadataCache[metadataId];
        }
        final resolved = await _messageService.loadFileMetadata(metadataId);
        metadataCache[metadataId] = resolved;
        return resolved;
      }

      final attachmentsByMessage = <String, List<FileMetadataData>>{};
      if (messageIds.isNotEmpty) {
        final attachments = await _messageService
            .loadMessageAttachmentsForMessages(
              messageIds,
              chatId: _conversationId,
            );
        for (final entry in attachments.entries) {
          final ordered = entry.value.whereType<MessageAttachmentData>().toList(
            growable: false,
          )..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          final resolved = <FileMetadataData>[];
          for (final attachment in ordered) {
            final metadata = await resolveMetadata(attachment.fileMetadataId);
            if (metadata != null) {
              resolved.add(metadata);
            }
          }
          if (resolved.isNotEmpty) {
            attachmentsByMessage[entry.key] = resolved;
          }
        }
      }

      for (final message in messages) {
        final key = _messageId(message);
        if (attachmentsByMessage.containsKey(key)) {
          continue;
        }
        final fallbackId = message.fileMetadataID?.trim();
        if (fallbackId == null || fallbackId.isEmpty) {
          continue;
        }
        final metadata = await resolveMetadata(fallbackId);
        if (metadata != null) {
          attachmentsByMessage[key] = [metadata];
        }
      }
      return attachmentsByMessage;
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to load attachment metadata', error, stackTrace);
      return const <String, List<FileMetadataData>>{};
    }
  }

  int _messageWindowForUnread(int unreadCount) {
    const basePageSize = 50;
    return unreadCount > basePageSize ? unreadCount : basePageSize;
  }

  String _messageId(Message message) => message.stanzaID;
}
