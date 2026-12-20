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
import 'package:bloc_concurrency/bloc_concurrency.dart';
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
    required List<AccessibilityContact> contacts,
    required int initialUnreadCount,
    EmailService? emailService,
  }) : _conversationId = conversationId,
       _messageService = messageService,
       _chatsService = chatsService,
       _emailService = emailService,
       _contacts = contacts,
       _log = Logger('AccessibilityChatBloc'),
       super(AccessibilityChatState.initial(conversationId: conversationId)) {
    on<AccessibilityChatContactsUpdated>(_onContactsUpdated);
    on<AccessibilityChatUnreadUpdated>(_onUnreadUpdated);
    on<_AccessibilityChatOpened>((_, emit) async {
      await emit.forEach<Chat?>(
        _chatsService.chatStream(_conversationId),
        onData: _withChatSnapshot,
        onError: (error, stackTrace) {
          if (error is! XmppException) {
            Error.throwWithStackTrace(error, stackTrace);
          }
          _log.safeWarning(
            'Failed to watch accessibility chat',
            error,
            stackTrace,
          );
          return _withChatSnapshot(null);
        },
      );
      if (!_hasChatSnapshot && !emit.isDone) emit(_withChatSnapshot(null));
    });
    on<AccessibilityChatMessagesUpdated>(
      _onMessagesUpdated,
      transformer: restartable(),
    );
    add(const _AccessibilityChatOpened());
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
  bool _hasChatSnapshot = false;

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

  AccessibilityChatState _withChatSnapshot(Chat? chat) {
    final latest =
        !_hasChatSnapshot || state.chat?.accountJid != chat?.accountJid
        ? state.messages.lastOrNull
        : null;
    _hasChatSnapshot = true;
    return state.copyWith(
      chat: chat,
      statusMessage: latest == null
          ? state.statusMessage
          : _senderStatus(latest, chat),
    );
  }

  AccessibilityChatStatusIncomingMessage _senderStatus(
    Message message,
    Chat? chat,
  ) {
    final sender = _contacts.senderFor(message, chat);
    return AccessibilityChatStatusIncomingMessage(
      sender: sender.contact,
      isSelf: sender.isSelf,
      timestamp: message.timestamp,
    );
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
          onError: (Object error, StackTrace stackTrace) {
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
    final previousIds = state.messages.map(_messageId).toSet();
    final ordered = List<Message>.of(event.messages)
      ..sort(
        (a, b) => (a.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(b.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0)),
      );
    var latest = ordered
        .where((message) => !previousIds.contains(_messageId(message)))
        .lastOrNull;
    AccessibilityChatState withAttachments(
      Map<String, List<FileMetadataData>> attachments,
    ) {
      final message = latest;
      latest = null;
      return state.copyWith(
        messages: ordered,
        attachments: attachments,
        statusMessage: message != null && _hasChatSnapshot
            ? _senderStatus(message, state.chat)
            : state.statusMessage,
      );
    }

    try {
      await emit.forEach(_watchAttachments(ordered), onData: withAttachments);
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to watch attachment metadata', error, stackTrace);
      if (!emit.isDone) emit(withAttachments(const {}));
    }
  }

  Stream<Map<String, List<FileMetadataData>>> _watchAttachments(
    List<Message> messages,
  ) async* {
    if (messages.isEmpty) {
      yield const {};
      return;
    }
    final relations = await _messageService.loadMessageAttachmentsForMessages(
      messages.map(_messageId).toList(growable: false),
      chatId: _conversationId,
    );
    final metadataIds = <String>{
      for (final rows in relations.values)
        for (final row in rows) row.fileMetadataId,
      for (final message in messages)
        if (message.fileMetadataID?.trim() case final String id
            when id.isNotEmpty)
          id,
    };
    if (metadataIds.isEmpty) {
      yield const {};
      return;
    }
    yield* _messageService.fileMetadataByIdsStream(metadataIds).map((metadata) {
      final attachments = <String, List<FileMetadataData>>{};
      for (final message in messages) {
        final key = _messageId(message);
        final files = <FileMetadataData>[
          for (final row in relations[key] ?? const <MessageAttachmentData>[])
            ?metadata[row.fileMetadataId],
        ];
        if (files.isEmpty) {
          final file = metadata[message.fileMetadataID?.trim()];
          if (file != null) files.add(file);
        }
        if (files.isNotEmpty) attachments[key] = files;
      }
      return attachments;
    });
  }

  int _messageWindowForUnread(int unreadCount) {
    const basePageSize = 50;
    return unreadCount > basePageSize ? unreadCount : basePageSize;
  }

  String _messageId(Message message) => message.stanzaID;
}
