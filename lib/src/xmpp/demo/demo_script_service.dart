// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

enum _DemoInteractivePhase {
  idle,
  overlaysRunning,
  waitingForFirstReply,
  waitingForSecondReply,
  waitingForThirdReply,
  waitingForFinalReply,
  completed,
}

mixin DemoScriptService on XmppBase, MessageService {
  final List<Timer> _demoTimers = <Timer>[];
  final Map<XmppOperationKind, Queue<Timer>> _demoOperationTimers =
      <XmppOperationKind, Queue<Timer>>{};
  final StreamController<void> _demoResetController =
      StreamController<void>.broadcast();
  bool _demoOverlayGateOpen = false;
  _DemoInteractivePhase _demoInteractivePhase = _DemoInteractivePhase.idle;

  Stream<void> get demoResetStream => _demoResetController.stream;

  void startDemoInteractivePhase() {
    if (!kEnableDemoChats || !demoOfflineMode) return;
    if (_demoInteractivePhase != _DemoInteractivePhase.idle) return;
    _demoInteractivePhase = _DemoInteractivePhase.overlaysRunning;
    const startDelay = Duration(seconds: 3);
    const overlayWindow = Duration(seconds: 3);
    _scheduleDemoTimer(startDelay, () {
      _demoOverlayGateOpen = true;
      _runDemoOperationSequence();
    });
    _scheduleDemoTimer(startDelay + overlayWindow, () async {
      _demoOverlayGateOpen = false;
      await _sendDemoContact1DocumentsMessage();
      _demoInteractivePhase = _DemoInteractivePhase.waitingForFirstReply;
    });
  }

  void _resetDemoScript() {
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    for (final queues in _demoOperationTimers.values.toList(growable: false)) {
      for (final timer in queues.toList(growable: false)) {
        timer.cancel();
      }
    }
    _demoOperationTimers.clear();
    _demoOverlayGateOpen = false;
    _demoInteractivePhase = _DemoInteractivePhase.idle;
  }

  bool _shouldAllowOperationEvent(XmppOperationEvent event) {
    if (!kEnableDemoChats || !demoOfflineMode) return true;
    if (event.stage.isEnd) {
      return true;
    }
    return _demoOverlayGateOpen;
  }

  Future<void> resetDemoInteractivePhase() async {
    if (!kEnableDemoChats) return;
    _resetDemoScript();
    if (this case final XmppService service) {
      await service._dbOp<XmppDatabase>(
        (db) async => db.deleteAll(),
        awaitDatabase: true,
      );
      service
        .._demoSeedAttempted = false
        ..clearCachedChatList();
      await service._seedDemoChatsIfNeeded();
    }
    if (_demoResetController.isClosed) return;
    _demoResetController.add(null);
  }

  Future<void> _closeDemoScript() async {
    _resetDemoScript();
    if (_demoResetController.isClosed) return;
    await _demoResetController.close();
  }

  void _handleDemoXmppOperationEvent(XmppOperationEvent event) {
    if (!kEnableDemoChats || !demoOfflineMode) return;
    if (event.stage.isStart) {
      _scheduleDemoOperationCompletion(event.kind);
      return;
    }
    _cancelDemoOperationCompletion(event.kind);
  }

  void _scheduleDemoAck(String stanzaId, {required String chatId}) {
    if (!kEnableDemoChats || !demoOfflineMode) return;
    const delay = Duration(milliseconds: 500);
    _scheduleDemoTimer(delay, () async {
      await _dbOp<XmppDatabase>(
        (db) async => db.markMessageAcked(stanzaId, chatId: chatId),
        awaitDatabase: true,
      );
    });
  }

  void _handleDemoOutboundTextMessage({
    required Message message,
    required PseudoMessageType? pseudoMessageType,
  }) {
    if (!kEnableDemoChats || !demoOfflineMode) return;
    if (pseudoMessageType != null) return;
    _handleDemoOutboundTextMessageValues(
      chatId: message.chatId,
      body: message.body ?? '',
    );
  }

  void handleDemoOutboundTextMessage({
    required String chatId,
    required String body,
  }) {
    if (!kEnableDemoChats || !demoOfflineMode) return;
    _handleDemoOutboundTextMessageValues(chatId: chatId, body: body);
  }

  void _handleDemoOutboundTextMessageValues({
    required String chatId,
    required String body,
  }) {
    if (chatId != DemoChats.contact1Jid) return;
    if (body.trim().isEmpty) return;
    if (_demoInteractivePhase == _DemoInteractivePhase.idle) {
      _demoInteractivePhase = _DemoInteractivePhase.waitingForFirstReply;
    }
    const responseDelay = Duration(milliseconds: 1500);
    switch (_demoInteractivePhase) {
      case _DemoInteractivePhase.waitingForFirstReply:
        _demoInteractivePhase = _DemoInteractivePhase.waitingForSecondReply;
        _scheduleDemoTimer(responseDelay, () async {
          await _sendDemoContact1Message(
            body: 'Do you want to hang out on Saturday at 1pm?',
          );
        });
      case _DemoInteractivePhase.waitingForSecondReply:
        _demoInteractivePhase = _DemoInteractivePhase.waitingForThirdReply;
        _scheduleDemoTimer(responseDelay, () async {
          await _sendDemoContact1Message(body: 'How about Sunday?');
        });
      case _DemoInteractivePhase.waitingForThirdReply:
        _demoInteractivePhase = _DemoInteractivePhase.waitingForFinalReply;
        _scheduleDemoTimer(
          responseDelay + const Duration(seconds: 3),
          () async {
            await _sendDemoContact1Message(
              body: 'Sounds good. Copied it to my calendar',
            );
          },
        );
      case _DemoInteractivePhase.waitingForFinalReply:
        _demoInteractivePhase = _DemoInteractivePhase.completed;
        return;
      case _DemoInteractivePhase.idle:
      case _DemoInteractivePhase.overlaysRunning:
      case _DemoInteractivePhase.completed:
        return;
    }
  }

  void handleDemoOutboundAttachmentMessage({required String chatId}) {
    if (!kEnableDemoChats || !demoOfflineMode) return;
    if (chatId != DemoChats.contact1Jid) return;
    if (_demoInteractivePhase != _DemoInteractivePhase.overlaysRunning &&
        _demoInteractivePhase != _DemoInteractivePhase.completed) {
      _handleDemoOutboundTextMessageValues(chatId: chatId, body: 'attachment');
      return;
    }
    const responseDelay = Duration(milliseconds: 1500);
    _scheduleDemoTimer(responseDelay, () async {
      await _sendDemoContact1Message(body: 'Copied');
    });
  }

  void _runDemoOperationSequence() {
    final operations = <XmppOperationKind>[
      XmppOperationKind.pubSubConversations,
      XmppOperationKind.pubSubBookmarks,
      XmppOperationKind.pubSubDrafts,
      XmppOperationKind.pubSubAvatarMetadata,
      XmppOperationKind.mamFetch,
    ];
    const staggerDelay = Duration(milliseconds: 100);
    for (var i = 0; i < operations.length; i += 1) {
      final delay = Duration(milliseconds: staggerDelay.inMilliseconds * i);
      _scheduleDemoTimer(delay, () {
        emitXmppOperation(
          XmppOperationEvent(
            kind: operations[i],
            stage: XmppOperationStage.start,
          ),
        );
      });
    }
  }

  void _scheduleDemoOperationCompletion(XmppOperationKind kind) {
    const completionDelay = Duration(seconds: 3);
    final pending = _demoOperationTimers.putIfAbsent(
      kind,
      () => Queue<Timer>(),
    );
    late final Timer timer;
    timer = Timer(completionDelay, () {
      pending.remove(timer);
      if (pending.isEmpty) {
        _demoOperationTimers.remove(kind);
      }
      emitXmppOperation(
        XmppOperationEvent(
          kind: kind,
          stage: XmppOperationStage.end,
          isSuccess: true,
        ),
      );
    });
    pending.add(timer);
  }

  void _cancelDemoOperationCompletion(XmppOperationKind kind) {
    final pending = _demoOperationTimers[kind];
    if (pending == null || pending.isEmpty) return;
    final timer = pending.removeFirst();
    timer.cancel();
    if (pending.isEmpty) {
      _demoOperationTimers.remove(kind);
    }
  }

  Future<void> _sendDemoContact1DocumentsMessage() async {
    final attachments = <DemoAttachmentAsset>[
      DemoChats.gmailDocAttachment,
      DemoChats.gmailDocAttachment2,
    ];
    await _ensureDemoAttachments(attachments);
    await _sendDemoContact1Message(
      body: 'Here are the templates I told you about',
      attachments: attachments,
    );
  }

  Future<void> _sendDemoContact1Message({
    required String body,
    List<DemoAttachmentAsset> attachments = const <DemoAttachmentAsset>[],
  }) async {
    final timestamp = await _resolveDemoTimestampForChat(
      DemoChats.contact1Jid,
      demoNow(),
    );
    final fileMetadataId = attachments.isEmpty ? null : attachments.first.id;
    final stanzaId = _connection.generateId();
    final message = Message(
      stanzaID: stanzaId,
      senderJid: DemoChats.contact1Jid,
      chatId: DemoChats.contact1Jid,
      body: body,
      timestamp: timestamp,
      acked: true,
      received: true,
      displayed: false,
      fileMetadataID: fileMetadataId,
    );
    await _dbOp<XmppDatabase>((db) async {
      await db.saveMessage(message);
      final chat = await db.getChat(message.chatId);
      if (chat != null &&
          message.timestamp != null &&
          chat.lastChangeTimestamp.isBefore(message.timestamp!)) {
        await db.updateChat(
          chatId: chat.chatId,
          changes: ChatsCompanion(
            lastChangeTimestamp: Value(message.timestamp!),
            lastMessage: Value(body),
          ),
        );
      }
      if (attachments.length <= 1) return;
      final persisted = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      final messageId = persisted?.stanzaID;
      if (messageId == null || messageId.isEmpty) return;
      for (var index = 1; index < attachments.length; index += 1) {
        await db.addMessageAttachment(
          messageId: messageId,
          fileMetadataId: attachments[index].id,
          sortOrder: index,
          chatId: message.chatId,
        );
      }
    }, awaitDatabase: true);
  }

  Future<void> _ensureDemoAttachments(
    List<DemoAttachmentAsset> attachments,
  ) async {
    final owner = this;
    await _dbOp<XmppDatabase>((db) async {
      for (final attachment in attachments) {
        final existing = await db.getFileMetadata(attachment.id);
        if (existing != null) continue;
        if (owner is! XmppService) return;
        final metadata = await owner._seedDemoAttachment(attachment);
        if (metadata != null) {
          await db.saveFileMetadata(metadata);
        }
      }
    }, awaitDatabase: true);
  }

  void _scheduleDemoTimer(Duration delay, FutureOr<void> Function() action) {
    late final Timer timer;
    timer = Timer(delay, () async {
      _demoTimers.remove(timer);
      await action();
    });
    _demoTimers.add(timer);
  }
}
