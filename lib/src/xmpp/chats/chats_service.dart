// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

class ChatTransportPreference {
  const ChatTransportPreference({
    required this.transport,
    required this.defaultTransport,
    required this.isExplicit,
  });

  final MessageTransport transport;
  final MessageTransport defaultTransport;
  final bool isExplicit;
}

final class InboundChatStateEvent extends mox.XmppEvent {
  InboundChatStateEvent({
    required this.chatJid,
    required this.participantId,
    required this.state,
  });

  final String chatJid;
  final String participantId;
  final mox.ChatState state;
}

final _chatSettingsSyncSourceKey = XmppStateStore.registerKey(
  'chat_settings_sync_source_id',
);

enum _ChatSettingsSyncDecision { applyRemote, publishLocal, skip }

final class _TypingParticipantsSession {
  _TypingParticipantsSession({
    required Duration linger,
    required int maxCount,
    required void Function() onIdle,
  }) : _linger = linger,
       _maxCount = maxCount,
       _onIdle = onIdle;

  final Duration _linger;
  final int _maxCount;
  final void Function() _onIdle;
  final Set<String> _participants = <String>{};
  final Map<String, Timer> _expiry = <String, Timer>{};
  StreamController<List<String>>? _controller;

  Stream<List<String>> get stream =>
      (_controller ??= StreamController<List<String>>.broadcast(
        onListen: emit,
        onCancel: _onIdle,
      )).stream;

  bool get hasListener => _controller?.hasListener ?? false;

  void track({required String participantId, required mox.ChatState state}) {
    switch (state) {
      case mox.ChatState.composing:
        _participants.add(participantId);
        _expiry.remove(participantId)?.cancel();
        _expiry[participantId] = Timer(
          _linger,
          () => _expireParticipant(participantId),
        );
      default:
        final removed = _participants.remove(participantId);
        _expiry.remove(participantId)?.cancel();
        if (!removed) return;
    }
    emit();
  }

  void clear() {
    _participants.clear();
    for (final timer in _expiry.values.toList(growable: false)) {
      timer.cancel();
    }
    _expiry.clear();
    emit();
  }

  void emit() {
    final controller = _controller;
    if (controller == null || controller.isClosed) return;
    final ordered = _participants.take(_maxCount + 1).toList(growable: false);
    controller.add(List<String>.unmodifiable(ordered));
  }

  void dispose() {
    for (final timer in _expiry.values.toList(growable: false)) {
      timer.cancel();
    }
    _expiry.clear();
    _participants.clear();
    _controller?.close();
    _controller = null;
  }

  void _expireParticipant(String participantId) {
    final removed = _participants.remove(participantId);
    _expiry.remove(participantId)?.cancel();
    if (!removed) return;
    emit();
  }
}

mixin ChatsService on XmppBase, BaseStreamService, MessageService {
  final _chatsLog = Logger('ChatsService');
  static final _transportKeys = <String, RegisteredStateKey>{};
  static final _viewFilterKeys = <String, RegisteredStateKey>{};
  static const _typingParticipantLinger = Duration(seconds: 6);
  static const _typingParticipantMaxCount = 7;
  static const int _chatPreloadStart = 0;
  static const int _defaultChatPreloadLimit = basePageItemLimit;
  static const int _chatPreloadDisabledLimit = 0;
  static const int _openChatPreloadMessageStart = 0;
  static const int _openChatPreloadMessageLimit = 50;
  static const int _openChatPreloadMessageDisabledLimit = 0;
  static const _recipientAddressSuggestionLimit = 50000;
  static const Duration _mutedForeverDuration = Duration(days: 3650);
  static const String _signupWelcomeChatJid = 'axichat@welcome.axichat.invalid';
  static const String _conversationIndexBootstrapOperationName =
      'ChatsService.bootstrapConversationIndexOnNegotiations';
  static const String _chatSettingsBootstrapOperationName =
      'ChatsService.bootstrapChatSettingsOnNegotiations';
  static const List<ConvItem> _emptyConversationIndexSnapshot = <ConvItem>[];
  static const List<ChatSettingsSyncPayload> _emptyChatSettingsSnapshot =
      <ChatSettingsSyncPayload>[];
  static const List<Chat> _emptyChatList = <Chat>[];
  final Map<String, _TypingParticipantsSession> _typingParticipantSessions = {};
  final Map<String, int> _openChatUnreadBoundarySeedByJid = {};
  final Set<String> _pendingConversationIndexSeeds = <String>{};
  Future<List<ConvItem>>? _conversationIndexLoginSync;
  int? _conversationIndexLoginSyncEpoch;
  Future<List<ChatSettingsSyncPayload>>? _chatSettingsLoginSync;
  int? _chatSettingsLoginSyncEpoch;
  String? _chatSettingsSourceId;
  List<Chat>? _cachedChatList;
  bool? _lastMarkerResponsive;
  bool _conversationIndexSnapshotResolved = false;
  bool _conversationAnnotationsSnapshotResolved = false;

  List<Chat>? get cachedChatList => _cachedChatList;

  void stageOpenChatUnreadBoundarySeed({
    required String jid,
    required int unreadCount,
  }) {
    final normalizedJid = normalizeAddress(jid);
    if (normalizedJid == null || normalizedJid.isEmpty) {
      return;
    }
    if (unreadCount <= 0) {
      _openChatUnreadBoundarySeedByJid.remove(normalizedJid);
      return;
    }
    _openChatUnreadBoundarySeedByJid[normalizedJid] = unreadCount;
  }

  int? peekOpenChatUnreadBoundarySeed(String jid) {
    final normalizedJid = normalizeAddress(jid);
    if (normalizedJid == null || normalizedJid.isEmpty) {
      return null;
    }
    return _openChatUnreadBoundarySeedByJid[normalizedJid];
  }

  int? consumeOpenChatUnreadBoundarySeed(String jid) {
    final normalizedJid = normalizeAddress(jid);
    if (normalizedJid == null || normalizedJid.isEmpty) {
      return null;
    }
    return _openChatUnreadBoundarySeedByJid.remove(normalizedJid);
  }

  Future<void> syncSignupWelcomeMessage({
    required bool allowInsert,
    required String title,
    required String body,
  }) async {
    const welcomeStanzaId = 'signup-welcome.axichat';
    final lastMessagePreview = _signupWelcomeLastMessagePreview(body);
    Message? insertedMessage;
    try {
      final db = await database;
      final existingMessage = await db.getMessageByStanzaID(welcomeStanzaId);
      var existingChat = await db.getChat(_signupWelcomeChatJid);
      if (existingMessage == null) {
        if (existingChat == null && !allowInsert) {
          return;
        }
        if (allowInsert) {
          insertedMessage = Message(
            stanzaID: welcomeStanzaId,
            senderJid: _signupWelcomeChatJid,
            chatJid: _signupWelcomeChatJid,
            body: body,
            timestamp: DateTime.timestamp(),
            acked: true,
            received: true,
            displayed: true,
          );
          await db.saveMessage(insertedMessage);
        }
      } else if (existingMessage.body != body ||
          existingMessage.htmlBody != null ||
          existingMessage.senderJid != _signupWelcomeChatJid ||
          existingMessage.chatJid != _signupWelcomeChatJid ||
          !existingMessage.displayed) {
        await db.updateMessage(
          existingMessage.copyWith(
            senderJid: _signupWelcomeChatJid,
            chatJid: _signupWelcomeChatJid,
            body: body,
            htmlBody: null,
            acked: true,
            received: true,
            displayed: true,
          ),
        );
      }
      existingChat ??= await db.getChat(_signupWelcomeChatJid);
      if (existingChat == null) {
        if (!allowInsert) {
          return;
        }
        final chatTimestamp =
            insertedMessage?.timestamp ??
            existingMessage?.timestamp ??
            DateTime.timestamp();
        await db.createChat(
          Chat(
            jid: _signupWelcomeChatJid,
            title: title,
            type: ChatType.chat,
            lastChangeTimestamp: chatTimestamp,
            lastMessage: lastMessagePreview,
            contactDisplayName: title,
            contactJid: _signupWelcomeChatJid,
          ),
        );
        return;
      }
      final shouldSyncLastMessage =
          existingMessage != null || insertedMessage != null;
      if (existingChat.title != title ||
          existingChat.contactDisplayName != title ||
          existingChat.contactJid != _signupWelcomeChatJid ||
          (shouldSyncLastMessage &&
              existingChat.lastMessage != lastMessagePreview)) {
        await db.updateChat(
          existingChat.copyWith(
            title: title,
            lastMessage: shouldSyncLastMessage
                ? lastMessagePreview
                : existingChat.lastMessage,
            contactDisplayName: title,
            contactJid: _signupWelcomeChatJid,
          ),
        );
      }
    } on Exception catch (error, stackTrace) {
      _chatsLog.warning(
        'Failed to sync signup welcome chat',
        error,
        stackTrace,
      );
    }
  }

  String _signupWelcomeLastMessagePreview(String body) {
    for (final line in body.split('\n')) {
      final preview = line.trim();
      if (preview.isNotEmpty) {
        return preview;
      }
    }
    return body.trim();
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _conversationIndexBootstrapOperationName,
        priority: 1,
        lane: 'conversationIndex',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _conversationIndexBootstrapOperationName,
        run: () async {
          await syncConversationIndexSnapshot();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _chatSettingsBootstrapOperationName,
        priority: 1,
        lane: 'chatSettings',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _chatSettingsBootstrapOperationName,
        run: () async {
          await syncChatSettingsSnapshot();
        },
      ),
    );
    manager
      ..registerHandler<InboundChatStateEvent>((event) async {
        _trackTypingParticipant(
          chatJid: event.chatJid,
          participantId: event.participantId,
          state: event.state,
        );
      })
      ..registerHandler<ConversationIndexItemUpdatedEvent>((event) async {
        await applyConversationIndexItems([event.item]);
      })
      ..registerHandler<ConversationIndexItemRetractedEvent>((event) async {
        await _applyConversationIndexRetraction(event.peerBare);
      })
      ..registerHandler<ChatSettingsSyncUpdatedEvent>((event) async {
        await _applyChatSettingsSyncUpdate(event.payload);
      })
      ..registerHandler<ChatSettingsSyncRetractedEvent>((event) async {
        await _handleChatSettingsSyncRetraction(event.itemId);
      });
  }

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => <mox.XmppManagerBase>[
    ...super.pubSubFeatureManagers,
    ConversationIndexManager(),
    ConversationAnnotationsManager(),
    ChatSettingsPubSubManager(),
  ];

  @override
  List<String> get discoFeatures => <String>[
    ...super.discoFeatures,
    conversationIndexNotifyFeature,
    conversationAnnotationsNotifyFeature,
    chatSettingsNotifyFeature,
  ];

  ChatSettingsPubSubManager? get _chatSettingsManager =>
      _connection.getManager<ChatSettingsPubSubManager>();

  ConversationAnnotationsManager? get _conversationAnnotationsManager =>
      _connection.getManager<ConversationAnnotationsManager>();

  Future<List<ConvItem>> syncConversationIndexSnapshot() async {
    final pendingSync = _conversationIndexLoginSync;
    if (pendingSync != null &&
        _conversationIndexLoginSyncEpoch == _bootstrapOperationEpoch) {
      return pendingSync;
    }
    final syncEpoch = _bootstrapOperationEpoch;
    final task = _syncConversationIndexSnapshot(syncEpoch);
    _conversationIndexLoginSync = task;
    _conversationIndexLoginSyncEpoch = syncEpoch;
    return task.whenComplete(() {
      if (identical(_conversationIndexLoginSync, task)) {
        _conversationIndexLoginSync = null;
        _conversationIndexLoginSyncEpoch = null;
      }
    });
  }

  Future<List<ConvItem>> _syncConversationIndexSnapshot(int syncEpoch) async {
    try {
      await database;
      final support = await refreshPubSubSupport();
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'conversation index',
      );
      if (!decision.isAllowed) {
        if (_bootstrapRunAborted(syncEpoch)) {
          throw XmppAbortedException();
        }
        _conversationIndexSnapshotResolved = true;
        _conversationAnnotationsSnapshotResolved = true;
        _pendingConversationIndexSeeds.clear();
        return _emptyConversationIndexSnapshot;
      }

      final manager = conversationIndexManager;
      if (manager == null) {
        return _emptyConversationIndexSnapshot;
      }

      await manager.ensureNode();
      await manager.subscribe();
      final snapshot = await manager.fetchAllWithStatus();
      final annotationsManager = _conversationAnnotationsManager;
      ({List<ConvItem> items, bool isSuccess, bool isComplete})?
      annotationsSnapshot;
      if (annotationsManager != null) {
        await annotationsManager.ensureNode();
        await annotationsManager.subscribe();
        annotationsSnapshot = await annotationsManager.fetchAllWithStatus();
      }
      if (_bootstrapRunAborted(syncEpoch)) {
        throw XmppAbortedException();
      }
      await applyConversationIndexSnapshot(
        snapshot,
        annotationsSnapshot: annotationsSnapshot,
      );
      return [
        ...snapshot.items,
        if (annotationsSnapshot?.isSuccess == true)
          ...annotationsSnapshot!.items,
      ];
    } on XmppAbortedException {
      return _emptyConversationIndexSnapshot;
    }
  }

  Future<List<ChatSettingsSyncPayload>> syncChatSettingsSnapshot() async {
    final pendingSync = _chatSettingsLoginSync;
    if (pendingSync != null &&
        _chatSettingsLoginSyncEpoch == _bootstrapOperationEpoch) {
      return pendingSync;
    }
    final syncEpoch = _bootstrapOperationEpoch;
    final task = _syncChatSettingsSnapshot(syncEpoch);
    _chatSettingsLoginSync = task;
    _chatSettingsLoginSyncEpoch = syncEpoch;
    return task.whenComplete(() {
      if (identical(_chatSettingsLoginSync, task)) {
        _chatSettingsLoginSync = null;
        _chatSettingsLoginSyncEpoch = null;
      }
    });
  }

  Future<List<ChatSettingsSyncPayload>> _syncChatSettingsSnapshot(
    int syncEpoch,
  ) async {
    try {
      await database;
      final manager = await _chatSettingsManagerForSync();
      if (manager == null) {
        return _emptyChatSettingsSnapshot;
      }

      await manager.ensureNode();
      await manager.subscribe();
      final snapshot = await manager.fetchAllWithStatus();
      if (!snapshot.isSuccess) {
        return _emptyChatSettingsSnapshot;
      }
      if (_bootstrapRunAborted(syncEpoch)) {
        throw XmppAbortedException();
      }
      await _applyChatSettingsSyncSnapshot(snapshot.items, manager: manager);
      return snapshot.items;
    } on XmppAbortedException {
      return _emptyChatSettingsSnapshot;
    }
  }

  Future<void> _applyChatSettingsSyncSnapshot(
    List<ChatSettingsSyncPayload> items, {
    required ChatSettingsPubSubManager manager,
  }) async {
    final remoteByAddressKey = <String, ChatSettingsSyncPayload>{
      for (final item in items) item.addressKey: item,
    };
    for (final payload in items) {
      await _applyChatSettingsSyncUpdate(payload, managerOverride: manager);
    }
    final localChats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getChats(start: 0, end: 0),
    );
    for (final chat in localChats) {
      if (!chat.hasChatSettingsSyncPayload) {
        continue;
      }
      final addressKey = normalizedAddressKey(chat.jid);
      if (addressKey == null || addressKey.isEmpty) {
        continue;
      }
      if (remoteByAddressKey.containsKey(addressKey) &&
          chat.chatSettingsUpdatedAt != null &&
          chat.chatSettingsSourceId?.trim().isNotEmpty == true) {
        continue;
      }
      await _publishChatSettingsForChat(
        chat,
        managerOverride: manager,
        managerReady: true,
      );
    }
  }

  RegisteredStateKey _transportKeyFor(String jid) => _transportKeys.putIfAbsent(
    jid,
    () => XmppStateStore.registerKey('chat_transport_$jid'),
  );

  RegisteredStateKey _viewFilterKeyFor(String jid) =>
      _viewFilterKeys.putIfAbsent(
        jid,
        () => XmppStateStore.registerKey('chat_view_filter_$jid'),
      );

  MessageTransport? _transportFrom(Object? raw) {
    if (raw is String) {
      return MessageTransport.values.firstWhere(
        (transport) => transport.name == raw,
        orElse: () => MessageTransport.xmpp,
      );
    }
    return null;
  }

  MessageTimelineFilter _viewFilterFrom(Object? raw) {
    if (raw is String) {
      return MessageTimelineFilter.values.firstWhere(
        (filter) => filter.name == raw,
        orElse: () => MessageTimelineFilter.allWithContact,
      );
    }
    return MessageTimelineFilter.allWithContact;
  }

  Future<MessageTransport> _defaultTransportForChat(String jid) async {
    try {
      return await _dbOpReturning<XmppDatabase, MessageTransport>((db) async {
        final chat = await db.getChat(jid);
        return chat?.defaultTransport ?? MessageTransport.xmpp;
      });
    } on XmppAbortedException {
      return MessageTransport.xmpp;
    }
  }

  Future<ChatTransportPreference> loadChatTransportPreference(
    String jid,
  ) async {
    final defaultTransport = await _defaultTransportForChat(jid);
    try {
      return await _dbOpReturning<XmppStateStore, ChatTransportPreference>((
        store,
      ) {
        final stored = _transportFrom(store.read(key: _transportKeyFor(jid)));
        if (stored == null) {
          return ChatTransportPreference(
            transport: defaultTransport,
            defaultTransport: defaultTransport,
            isExplicit: false,
          );
        }
        return ChatTransportPreference(
          transport: stored,
          defaultTransport: defaultTransport,
          isExplicit: true,
        );
      });
    } on XmppAbortedException {
      return ChatTransportPreference(
        transport: defaultTransport,
        defaultTransport: defaultTransport,
        isExplicit: false,
      );
    }
  }

  Future<void> saveChatTransportPreference({
    required String jid,
    required MessageTransport transport,
  }) async {
    await _dbOp<XmppStateStore>(
      (store) => store.write(key: _transportKeyFor(jid), value: transport.name),
      awaitDatabase: true,
    );
  }

  Future<void> clearChatTransportPreference({required String jid}) async {
    await _dbOp<XmppStateStore>(
      (store) => store.delete(key: _transportKeyFor(jid)),
      awaitDatabase: true,
    );
  }

  Future<MessageTimelineFilter> loadChatViewFilter(String jid) async {
    try {
      return await _dbOpReturning<XmppStateStore, MessageTimelineFilter>(
        (store) => _viewFilterFrom(store.read(key: _viewFilterKeyFor(jid))),
      );
    } on XmppAbortedException {
      return MessageTimelineFilter.allWithContact;
    }
  }

  Future<void> saveChatViewFilter({
    required String jid,
    required MessageTimelineFilter filter,
  }) async {
    await _dbOp<XmppStateStore>(
      (store) => store.write(key: _viewFilterKeyFor(jid), value: filter.name),
      awaitDatabase: true,
    );
  }

  Stream<MessageTransport?> watchChatTransportPreference(String jid) async* {
    try {
      final store = await _dbOpReturning<XmppStateStore, XmppStateStore>(
        (store) => store,
      );
      final stream = store.watch<String?>(key: _transportKeyFor(jid));
      if (stream != null) {
        yield* stream.map(_transportFrom);
      }
    } on XmppAbortedException {
      return;
    }
  }

  Stream<List<Chat>> homeChatsStream({
    int recentLimit = _defaultChatPreloadLimit,
  }) =>
      createPaginatedStream<Chat, XmppDatabase>(
        watchFunction: (db) async =>
            db.watchHomeChats(recentLimit: recentLimit),
        getFunction: (db) => db.getHomeChats(recentLimit: recentLimit),
      ).map((items) {
        _cacheSortedChatList(chats: items, limit: recentLimit);
        return items;
      });

  Stream<List<Chat>> allChatsStream() =>
      createPaginatedStream<Chat, XmppDatabase>(
        watchFunction: (db) async => db.watchAllChats(),
        getFunction: (db) => db.getAllChats(),
      );

  Future<List<Chat>> allChats() async {
    final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getAllChats(),
    );
    return sortChats(chats);
  }

  Future<List<Chat>?> preloadChatList({
    int limit = _defaultChatPreloadLimit,
  }) async {
    if (limit <= _chatPreloadDisabledLimit) return null;
    List<Chat> chats;
    try {
      chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getChats(start: _chatPreloadStart, end: limit),
      );
    } on XmppAbortedException {
      return null;
    }
    return _cacheSortedChatList(chats: chats, limit: limit);
  }

  Stream<List<Chat>> unreadChatsForFolderBadgesStream() =>
      createSingleItemStream<List<Chat>, XmppDatabase>(
        watchFunction: (db) async {
          final stream = db.watchUnreadChatsForFolderBadges();
          final initial = await db.getUnreadChatsForFolderBadges();
          return stream.startWith(initial);
        },
      );

  void clearCachedChatList() {
    _cachedChatList = null;
  }

  List<Chat> _cacheSortedChatList({
    required List<Chat> chats,
    required int limit,
  }) {
    if (chats.isEmpty) {
      _cachedChatList = _emptyChatList;
      return _emptyChatList;
    }
    final limited = chats.length > limit
        ? chats.take(limit).toList(growable: false)
        : chats;
    final frozen = List<Chat>.unmodifiable(limited);
    _cachedChatList = frozen;
    return frozen;
  }

  Stream<List<String>> recipientAddressSuggestionsStream() =>
      createSingleItemStream<List<String>, XmppDatabase>(
        watchFunction: (db) async => db
            .watchRecipientAddressSuggestions(
              limit: _recipientAddressSuggestionLimit,
            )
            .map(
              (addresses) => addresses
                  .where((address) => !_isLocalOnlyChatJid(address))
                  .toList(growable: false),
            ),
      );

  Stream<Chat?> chatStream(String jid) =>
      createSingleItemStream<Chat?, XmppDatabase>(
        watchFunction: (db) async => db.watchChat(jid),
      );

  Stream<List<String>> typingParticipantsStream(String jid) {
    return _typingSessionFor(jid, create: true)!.stream;
  }

  @override
  Future<void> _reset() async {
    for (final session in _typingParticipantSessions.values.toList(
      growable: false,
    )) {
      session.dispose();
    }
    _typingParticipantSessions.clear();
    _pendingConversationIndexSeeds.clear();
    _conversationIndexSnapshotResolved = false;
    _conversationAnnotationsSnapshotResolved = false;
    _conversationIndexLoginSync = null;
    _conversationIndexLoginSyncEpoch = null;
    _chatSettingsLoginSync = null;
    _chatSettingsLoginSyncEpoch = null;
    _chatSettingsSourceId = null;
    await super._reset();
  }

  void clearTypingParticipants(String jid) {
    _typingSessionFor(jid)?.clear();
  }

  void _trackTypingParticipant({
    required String chatJid,
    required String participantId,
    required mox.ChatState state,
  }) {
    final myBare = _myJid?.toBare().toString();
    final senderBare = _safeBareJid(participantId);
    if (senderBare != null && senderBare == myBare) {
      return;
    }
    _typingSessionFor(
      chatJid,
      create: true,
    )!.track(participantId: participantId, state: state);
  }

  void _disposeTypingParticipantsIfIdle(String jid) {
    final session = _typingSessionFor(jid);
    if (session == null || session.hasListener) return;
    _typingParticipantSessions.remove(jid);
    session.dispose();
  }

  _TypingParticipantsSession? _typingSessionFor(
    String jid, {
    bool create = false,
  }) {
    if (!create) {
      return _typingParticipantSessions[jid];
    }
    return _typingParticipantSessions.putIfAbsent(
      jid,
      () => _TypingParticipantsSession(
        linger: _typingParticipantLinger,
        maxCount: _typingParticipantMaxCount,
        onIdle: () => _disposeTypingParticipantsIfIdle(jid),
      ),
    );
  }

  String? _safeBareJid(String? jid) {
    if (jid == null || jid.isEmpty) return null;
    try {
      return mox.JID.fromString(jid).toBare().toString();
    } on Exception {
      return null;
    }
  }

  static List<Chat> sortChats(List<Chat> chats) => chats.toList()
    ..sort((a, b) {
      return compareChatsByLastChangeTimestamp(a, b);
    });

  Future<void> sendChatState({
    required String jid,
    required mox.ChatState state,
  }) async {
    if (_isLocalOnlyChatJid(jid)) {
      return;
    }
    await _sendChatState(jid: jid, state: state);
  }

  Future<void> sendTyping({required String jid, required bool typing}) async {
    await sendChatState(
      state: typing ? mox.ChatState.composing : mox.ChatState.paused,
      jid: jid,
    );
  }

  Future<void> _sendChatStateForChat({
    required Chat? chat,
    required mox.ChatState state,
  }) async {
    if (chat == null ||
        chat.defaultTransport.isEmail ||
        chat.isLinkedXmppThread) {
      return;
    }
    final targetJid = chat.remoteJid.trim().isNotEmpty
        ? chat.remoteJid
        : chat.jid;
    await sendChatState(jid: targetJid, state: state);
  }

  Future<void> openChat(String jid) async {
    final existingBeforeOpen = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(jid),
    );
    stageOpenChatUnreadBoundarySeed(
      jid: jid,
      unreadCount: existingBeforeOpen?.unreadCount ?? 0,
    );
    final transition =
        await _dbOpReturning<XmppDatabase, ({Chat? closed, Chat? opened})>((
          db,
        ) async {
          final closed = await db.openChat(jid);
          final opened = await db.getChat(jid);
          return (closed: closed, opened: opened);
        });
    await _sendChatStateForChat(
      chat: transition.closed,
      state: mox.ChatState.inactive,
    );
    if (existingBeforeOpen == null) {
      await _seedConversationIndexForDirectChatCreation(jid);
    }
    await _sendChatStateForChat(
      chat: transition.opened,
      state: mox.ChatState.active,
    );
  }

  Future<void> closeChat() async {
    final closed = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.closeChat(),
    );
    await _sendChatStateForChat(chat: closed, state: mox.ChatState.inactive);
  }

  Future<void> toggleChatMuted({
    required String jid,
    required bool muted,
  }) async {
    await _dbOp<XmppDatabase>((db) => db.markChatMuted(jid: jid, muted: muted));
    await _syncConversationIndexMeta(jid: jid);
    scheduleForegroundNotificationSnapshotPublish();
  }

  Future<bool> setChatNotificationPreviewSetting({
    required String jid,
    required NotificationPreviewSetting? setting,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.notificationPreview,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        notificationPreviewSetting: setting,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> setChatNotificationBehavior({
    required String jid,
    required ChatNotificationBehavior? behavior,
  }) async {
    final published = await _updateLocalChatSetting(
      settingId: ChatSettingId.notificationBehavior,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        notificationBehavior: behavior,
        muted: behavior == ChatNotificationBehavior.muted,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
    await _syncConversationIndexMeta(jid: jid);
    return published;
  }

  Future<bool> toggleChatShareSignature({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.shareSignature,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        shareSignatureEnabled: enabled,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> toggleChatAttachmentAutoDownload({
    required String jid,
    required AttachmentAutoDownload? value,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.attachmentAutoDownload,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        attachmentAutoDownload: value,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> setChatEmailRemoteImages({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailImageAutoload,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        emailRemoteImagesEnabled: enabled,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> setChatTypingIndicators({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.typingIndicators,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        typingIndicatorsEnabled: enabled,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> setChatEmailReadReceipts({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailReadReceipts,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        emailReadReceiptsEnabled: enabled,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> setChatEmailSendConfirmation({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailSendConfirmation,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        emailSendConfirmationEnabled: enabled,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> setChatEmailComposerWatermark({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailComposerWatermark,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        emailComposerWatermarkEnabled: enabled,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<bool> retryChatSettingsSync(String jid) async {
    try {
      final normalizedJid = jid.trim();
      if (normalizedJid.isEmpty) return false;
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(normalizedJid),
      );
      if (chat == null || !chat.hasChatSettingsSyncPayload) {
        return true;
      }
      return _publishChatSettingsForChat(chat);
    } on XmppAbortedException {
      return false;
    }
  }

  Future<({bool localApplied, bool published})> resetChatSettingOverrides(
    ChatSettingId settingId, {
    Iterable<String> chatJids = const <String>[],
  }) async {
    var localApplied = false;
    try {
      final targetJids = chatJids
          .map(normalizedAddressKey)
          .whereType<String>()
          .toSet();
      final sourceId = await _ensureChatSettingsSourceId();
      final updatedAt = DateTime.timestamp().toUtc();
      final updatedChats = await _dbOpReturning<XmppDatabase, List<Chat>>((
        db,
      ) async {
        final existing = await db.getChats(start: 0, end: 0);
        final targets = existing
            .where((chat) {
              if (targetJids.isNotEmpty) {
                final chatKey = normalizedAddressKey(chat.jid);
                if (chatKey == null || !targetJids.contains(chatKey)) {
                  return false;
                }
              }
              if (settingId == ChatSettingId.notificationBehavior) {
                return chat.effectiveNotificationBehavior != null;
              }
              return settingId.syncValueFrom(chat) != null;
            })
            .toList(growable: false);
        final updated = <Chat>[];
        for (final chat in targets) {
          final next = settingId.applySyncedValue(
            chat,
            null,
            updatedAt: updatedAt,
            sourceId: sourceId,
          );
          await db.updateChatSettingsSyncState(next);
          updated.add(next);
        }
        return updated;
      });
      localApplied = updatedChats.isNotEmpty;
      if (localApplied && _isForegroundNotificationChatSetting(settingId)) {
        scheduleForegroundNotificationSnapshotPublish();
      }
      var published = true;
      for (final chat in updatedChats) {
        published = await _publishChatSettingsForChat(chat) && published;
        if (settingId == ChatSettingId.notificationBehavior) {
          await _syncConversationIndexMeta(jid: chat.jid);
        }
      }
      return (localApplied: localApplied, published: published);
    } on XmppAbortedException {
      return (localApplied: localApplied, published: false);
    }
  }

  Future<bool> _updateLocalChatSetting({
    required ChatSettingId settingId,
    required String jid,
    required Chat Function(Chat chat, DateTime updatedAt, String sourceId)
    update,
  }) async {
    try {
      final normalizedJid = jid.trim();
      if (normalizedJid.isEmpty) return false;
      final sourceId = await _ensureChatSettingsSourceId();
      final updatedAt = DateTime.timestamp().toUtc();
      final updatedChat = await _dbOpReturning<XmppDatabase, Chat?>((db) async {
        final existing = await db.getChat(normalizedJid);
        if (existing == null) {
          return null;
        }
        final next = update(existing, updatedAt, sourceId);
        await db.updateChatSettingsSyncState(next);
        return next;
      });
      if (updatedChat == null) {
        return false;
      }
      final published = await _publishChatSettingsForChat(updatedChat);
      if (_isForegroundNotificationChatSetting(settingId)) {
        scheduleForegroundNotificationSnapshotPublish();
      }
      return published;
    } on XmppAbortedException {
      return false;
    }
  }

  bool _isForegroundNotificationChatSetting(ChatSettingId settingId) {
    return settingId == ChatSettingId.notificationPreview ||
        settingId == ChatSettingId.notificationBehavior;
  }

  Future<String> _ensureChatSettingsSourceId() async {
    final existing = _chatSettingsSourceId?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    try {
      final loaded = await _dbOpReturning<XmppStateStore, String?>((store) {
        final raw = store.read(key: _chatSettingsSyncSourceKey)?.toString();
        final normalized = raw?.trim();
        return normalized?.isEmpty == false ? normalized : null;
      });
      if (loaded != null) {
        _chatSettingsSourceId = loaded;
        return loaded;
      }
    } on XmppAbortedException {
      final generated = const Uuid().v4();
      _chatSettingsSourceId = generated;
      return generated;
    }
    final generated = const Uuid().v4();
    _chatSettingsSourceId = generated;
    await _dbOp<XmppStateStore>(
      (store) => store.write(key: _chatSettingsSyncSourceKey, value: generated),
      awaitDatabase: true,
    );
    return generated;
  }

  Future<ChatSettingsPubSubManager?> _chatSettingsManagerForSync() async {
    final support = await refreshPubSubSupport();
    final decision = decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'chat settings sync',
    );
    if (!decision.isAllowed) return null;
    return _chatSettingsManager;
  }

  Future<bool> _publishChatSettingsForChat(
    Chat chat, {
    ChatSettingsPubSubManager? managerOverride,
    bool managerReady = false,
  }) async {
    try {
      final readyChat = await _ensureChatSettingsPayloadIdentity(chat);
      final payload = ChatSettingsSyncPayload.fromChat(readyChat);
      if (payload == null) {
        return false;
      }
      if (!_hasInitializedConnection || !_connection.hasConnectionSettings) {
        return false;
      }
      final manager = managerOverride ?? await _chatSettingsManagerForSync();
      if (manager == null) {
        return false;
      }
      if (!managerReady) {
        await manager.ensureNode();
      }
      final published = await manager.publishSettings(payload);
      if (published) {
        await _confirmChatSettingsSync(payload);
      }
      return published;
    } on XmppAbortedException {
      return false;
    }
  }

  Future<Chat> _ensureChatSettingsPayloadIdentity(Chat chat) async {
    final updatedAt = chat.chatSettingsUpdatedAt;
    final sourceId = chat.chatSettingsSourceId?.trim();
    if (updatedAt != null && sourceId != null && sourceId.isNotEmpty) {
      return chat;
    }
    if (!chat.hasChatSettingsSyncOverrides) {
      return chat;
    }
    final next = chat.copyWith(
      chatSettingsUpdatedAt: DateTime.timestamp().toUtc(),
      chatSettingsSourceId: await _ensureChatSettingsSourceId(),
    );
    await _dbOp<XmppDatabase>((db) => db.updateChatSettingsSyncState(next));
    return next;
  }

  Future<Chat?> _chatForChatSettingsAddressKey(
    XmppDatabase db,
    String addressKey,
  ) async {
    final normalizedAddress = normalizedAddressKey(addressKey);
    if (normalizedAddress == null || normalizedAddress.isEmpty) {
      return null;
    }
    final direct = await db.getChat(normalizedAddress);
    if (direct != null) {
      return direct;
    }
    for (final candidate in await db.getChats(start: 0, end: 0)) {
      final candidateAddressKey = normalizedAddressKey(candidate.jid);
      if (candidateAddressKey == normalizedAddress) {
        return candidate;
      }
    }
    return null;
  }

  Future<void> _confirmChatSettingsSync(ChatSettingsSyncPayload payload) async {
    final encoded = payload.encodedSettings;
    if (encoded == null) {
      return;
    }
    await _dbOp<XmppDatabase>((db) async {
      final existing = await _chatForChatSettingsAddressKey(
        db,
        payload.addressKey,
      );
      if (existing == null) {
        return;
      }
      final currentPayload = ChatSettingsSyncPayload.fromChat(existing);
      if (currentPayload?.encodedSettings != encoded ||
          currentPayload?.updatedAt != payload.updatedAt.toUtc() ||
          currentPayload?.sourceId.trim() != payload.sourceId.trim()) {
        return;
      }
      await db.updateChatSettingsSyncState(
        existing.copyWith(
          chatSettingsConfirmedJson: encoded,
          chatSettingsConfirmedUpdatedAt: payload.updatedAt.toUtc(),
          chatSettingsConfirmedSourceId: payload.sourceId,
        ),
      );
    });
  }

  Future<void> _applyChatSettingsSyncUpdate(
    ChatSettingsSyncPayload payload, {
    ChatSettingsPubSubManager? managerOverride,
  }) async {
    final local = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => _chatForChatSettingsAddressKey(db, payload.addressKey),
    );
    if (local == null) {
      return;
    }
    final confirmed = ChatSettingsSyncPayload.decodeSettingsData(
      local.chatSettingsConfirmedJson,
    );
    if (confirmed != null && local.chatSettingsConfirmedJson != null) {
      final completeConfirmed = ChatSettingsSyncPayload.completeSettingsData(
        confirmed,
      );
      final completeLocal = ChatSettingsSyncPayload.settingsDataForChat(local);
      final completeRemote = ChatSettingsSyncPayload.completeSettingsData(
        payload.settings,
        fallback: completeConfirmed,
      );
      final confirmedUpdatedAt = local.chatSettingsConfirmedUpdatedAt?.toUtc();
      final confirmedSourceId = local.chatSettingsConfirmedSourceId?.trim();
      final remoteUpdatedAt = payload.updatedAt.toUtc();
      if (confirmedUpdatedAt != null &&
          confirmedSourceId != null &&
          confirmedSourceId.isNotEmpty &&
          (remoteUpdatedAt.isBefore(confirmedUpdatedAt) ||
              (remoteUpdatedAt == confirmedUpdatedAt &&
                  payload.sourceId.trim().compareTo(confirmedSourceId) < 0))) {
        await _publishChatSettingsForChat(
          local,
          managerOverride: managerOverride,
          managerReady: managerOverride != null,
        );
        return;
      }
      final decision = _resolveChatSettingsSyncDecision(
        local: local,
        remote: payload,
      );
      final merged = completeLocal.mergeSettingsSyncChanges(
        baseline: completeConfirmed,
        remote: completeRemote,
        remoteWinsConflicts: decision == _ChatSettingsSyncDecision.applyRemote,
      );
      if (const DeepCollectionEquality().equals(merged, completeRemote)) {
        await _saveRemoteChatSettingsSync(
          local: local,
          remote: ChatSettingsSyncPayload(
            addressKey: payload.addressKey,
            settings: completeRemote,
            updatedAt: payload.updatedAt,
            sourceId: payload.sourceId,
          ),
        );
        await _syncConversationIndexMeta(jid: local.jid);
        scheduleForegroundNotificationSnapshotPublish();
        return;
      }
      final mergedPayload = ChatSettingsSyncPayload(
        addressKey: payload.addressKey,
        settings: merged,
        updatedAt: DateTime.timestamp().toUtc(),
        sourceId: await _ensureChatSettingsSourceId(),
      );
      final mergedChat = mergedPayload.applyToChat(local);
      await _dbOp<XmppDatabase>(
        (db) => db.updateChatSettingsSyncState(mergedChat),
      );
      if (!const DeepCollectionEquality().equals(merged, completeLocal)) {
        await _syncConversationIndexMeta(jid: local.jid);
        scheduleForegroundNotificationSnapshotPublish();
      }
      await _publishChatSettingsForChat(
        mergedChat,
        managerOverride: managerOverride,
        managerReady: managerOverride != null,
      );
      return;
    }
    switch (_resolveChatSettingsSyncDecision(local: local, remote: payload)) {
      case _ChatSettingsSyncDecision.applyRemote:
        await _saveRemoteChatSettingsSync(local: local, remote: payload);
        await _syncConversationIndexMeta(jid: local.jid);
        scheduleForegroundNotificationSnapshotPublish();
      case _ChatSettingsSyncDecision.publishLocal:
        await _publishChatSettingsForChat(
          local,
          managerOverride: managerOverride,
          managerReady: managerOverride != null,
        );
      case _ChatSettingsSyncDecision.skip:
        await _confirmChatSettingsSync(payload);
    }
  }

  _ChatSettingsSyncDecision _resolveChatSettingsSyncDecision({
    required Chat local,
    required ChatSettingsSyncPayload remote,
  }) {
    final remoteJson = remote.encodedSettings;
    final localJson = ChatSettingsSyncPayload.encodeSettingsData(
      ChatSettingsSyncPayload.settingsDataForChat(local),
    );
    if (remoteJson != null && remoteJson == localJson) {
      return _ChatSettingsSyncDecision.skip;
    }
    final localUpdatedAt = local.chatSettingsUpdatedAt;
    final localSourceId = local.chatSettingsSourceId?.trim();
    if (localUpdatedAt == null ||
        localSourceId == null ||
        localSourceId.isEmpty) {
      return _ChatSettingsSyncDecision.applyRemote;
    }
    final remoteUpdatedAt = remote.updatedAt.toUtc();
    final normalizedLocalUpdatedAt = localUpdatedAt.toUtc();
    if (remoteUpdatedAt.isAfter(normalizedLocalUpdatedAt)) {
      return _ChatSettingsSyncDecision.applyRemote;
    }
    if (remoteUpdatedAt.isBefore(normalizedLocalUpdatedAt)) {
      return _ChatSettingsSyncDecision.publishLocal;
    }
    final remoteSourceId = remote.sourceId.trim();
    if (remoteSourceId == localSourceId) {
      return _ChatSettingsSyncDecision.skip;
    }
    if (remoteSourceId.compareTo(localSourceId) > 0) {
      return _ChatSettingsSyncDecision.applyRemote;
    }
    return _ChatSettingsSyncDecision.publishLocal;
  }

  Future<void> _saveRemoteChatSettingsSync({
    required Chat local,
    required ChatSettingsSyncPayload remote,
  }) async {
    final encoded = remote.encodedSettings;
    if (encoded == null) {
      return;
    }
    final next = remote.applyToChat(local);
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatSettingsSyncState(
        next.copyWith(
          chatSettingsConfirmedJson: encoded,
          chatSettingsConfirmedUpdatedAt: remote.updatedAt.toUtc(),
          chatSettingsConfirmedSourceId: remote.sourceId,
        ),
      ),
    );
  }

  Future<void> _handleChatSettingsSyncRetraction(String itemId) async {
    final normalized = itemId.trim();
    if (normalized.isEmpty) {
      return;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>((db) async {
      for (final candidate in await db.getChats(start: 0, end: 0)) {
        final addressKey = normalizedAddressKey(candidate.jid);
        if (addressKey == null || addressKey.isEmpty) {
          continue;
        }
        if (ChatSettingsSyncPayload.itemIdFor(addressKey: addressKey) ==
            normalized) {
          return candidate;
        }
      }
      return null;
    });
    if (chat == null || !chat.hasChatSettingsSyncPayload) {
      return;
    }
    await _publishChatSettingsForChat(chat);
  }

  Future<void> toggleChatFavorited({
    required String jid,
    required bool favorited,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.markChatFavorited(jid: jid, favorited: favorited),
    );
    await _syncConversationIndexMeta(jid: jid);
  }

  Future<void> toggleChatArchived({
    required String jid,
    required bool archived,
  }) async {
    final previous = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(jid),
    );
    await _dbOp<XmppDatabase>(
      (db) => db.markChatArchived(jid: jid, archived: archived),
    );
    if (previous == null) {
      await _syncConversationIndexMeta(jid: jid);
      return;
    }
    await _syncConversationIndexMetaForChat(
      previous.copyWith(archived: archived),
    );
  }

  Future<void> toggleChatHidden({
    required String jid,
    required bool hidden,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.markChatHidden(jid: jid, hidden: hidden),
    );
    await _syncConversationIndexMeta(jid: jid);
  }

  Future<void> toggleChatSpam({required String jid, required bool spam}) async {
    await _dbOp<XmppDatabase>((db) => db.markChatSpam(jid: jid, spam: spam));
  }

  Future<List<Message>> loadCompleteChatHistory({
    required String jid,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    return _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getAllMessagesForChat(jid, filter: filter),
    );
  }

  Future<Chat?> loadOpenChat() async {
    return _dbOpReturning<XmppDatabase, Chat?>((db) => db.getOpenChat());
  }

  Future<void> preloadChatWindow({
    required String jid,
    int messageLimit = _openChatPreloadMessageLimit,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final normalizedJid = jid.trim();
    if (normalizedJid.isEmpty ||
        messageLimit <= _openChatPreloadMessageDisabledLimit) {
      return;
    }
    await _dbOpReturning<XmppDatabase, List<Message>>(
      (db) => db.getChatMessages(
        normalizedJid,
        start: _openChatPreloadMessageStart,
        end: messageLimit,
        filter: filter,
      ),
    );
    await _dbOpReturning<XmppDatabase, List<Reaction>>(
      (db) => db.getReactionsForChat(normalizedJid),
    );
  }

  Future<bool> toggleChatMarkerResponsive({
    required String jid,
    required bool? responsive,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.readReceipts,
      jid: jid,
      update: (chat, updatedAt, sourceId) => chat.copyWith(
        markerResponsive: responsive,
        chatSettingsUpdatedAt: updatedAt,
        chatSettingsSourceId: sourceId,
      ),
    );
  }

  Future<void> toggleAllChatsMarkerResponsive({
    required bool responsive,
  }) async {
    if (_lastMarkerResponsive == responsive) return;
    _lastMarkerResponsive = responsive;
    await _dbOp<XmppDatabase>(
      (db) => db.markChatsMarkerResponsive(responsive: responsive),
    );
  }

  Future<void> setChatEncryption({
    required String jid,
    required EncryptionProtocol protocol,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatEncryption(chatJid: jid, protocol: protocol),
    );
  }

  Future<void> setChatAlert({
    required String jid,
    required String alert,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatAlert(chatJid: jid, alert: alert),
    );
  }

  Future<void> clearChatAlert({required String jid}) async {
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatAlert(chatJid: jid, alert: null),
    );
  }

  Future<void> deleteChat({required String jid}) async {
    await _dbOp<XmppDatabase>((db) => db.removeChat(jid));
  }

  Future<void> deleteChatMessages({required String jid}) async {
    await _dbOp<XmppDatabase>((db) => db.removeChatMessages(jid));
  }

  Future<void> renameChatContact({
    required String jid,
    required String displayName,
  }) async {
    final trimmed = displayName.trim();
    await _dbOp<XmppDatabase>((db) async {
      final chat = await db.getChat(jid);
      if (chat == null) {
        return;
      }
      await db.updateChatContactDisplayName(
        jid: chat.jid,
        displayName: trimmed.isEmpty ? null : trimmed,
      );
    });
  }

  Future<void> applyConversationIndexItems(List<ConvItem> items) async {
    if (items.isEmpty) return;
    final now = DateTime.timestamp();
    await _dbOp<XmppDatabase>((db) async {
      for (final item in items) {
        final peer = _conversationIndexPeerForItem(item);
        if (peer == null || peer.isEmpty) continue;
        if ((item.isDirect || item.isGroup) &&
            _isConversationIndexLocalOnlyChatJid(peer)) {
          continue;
        }
        final isSelfChat = item.isDirect && peer == myJid;

        final muted = item.mutedUntil?.toLocal().isAfter(now) ?? false;
        final messageTimestamp = item.lastTimestamp.toUtc();
        var lastChangeCandidate = messageTimestamp;

        Chat? existing;
        if (item.isLinked) {
          final principalJid = myJid;
          final linkedAccountJid = item.linkedAccountJid;
          final linkedConversationId = item.linkedConversationId;
          if (principalJid == null ||
              linkedAccountJid == null ||
              linkedConversationId == null ||
              linkedXmppConversationId(
                    principalJid: principalJid,
                    linkedAccountJid: linkedAccountJid,
                    recipientJid: peer,
                  ) !=
                  linkedConversationId) {
            continue;
          }
          existing = await db.getChatByLinkedConversationId(
            linkedConversationId,
          );
          final linkedAccount = await db.getLinkedXmppAccount(
            principalJid: principalJid,
            accountJid: linkedAccountJid,
          );
          if (existing == null && linkedAccount == null) continue;
          existing ??= await db.ensureLinkedXmppChat(
            principalJid: principalJid,
            linkedAccountJid: linkedAccountJid,
            recipientJid: peer,
            lastChangeTimestamp: item.lastTimestamp,
          );
        } else {
          existing = await _findConversationIndexChatForItem(db, item);
        }
        if (existing == null) {
          if (!item.isDirect) {
            continue;
          }
          final lastVisibleSelfMessage = isSelfChat
              ? await db.getLastMessageForChat(peer)
              : null;
          final lastVisibleSelfTimestamp = lastVisibleSelfMessage?.timestamp
              ?.toUtc();
          if (isSelfChat &&
              lastVisibleSelfTimestamp != null &&
              messageTimestamp.isAfter(lastVisibleSelfTimestamp)) {
            lastChangeCandidate = lastVisibleSelfTimestamp;
          }
          await db.createChat(
            Chat(
              jid: peer,
              title: isSelfChat
                  ? 'Saved Messages'
                  : addressDisplayLabel(peer) ?? mox.JID.fromString(peer).local,
              type: ChatType.chat,
              lastChangeTimestamp: lastChangeCandidate,
              transport: MessageTransport.xmpp,
              muted: muted,
              favorited: item.pinned,
              archived: item.archived,
              hidden: item.hidden ?? false,
              contactJid: peer,
            ),
          );
          continue;
        }

        if (item.isDirect && existing.type != ChatType.chat) continue;
        if (item.isEmail &&
            (existing.type != ChatType.chat ||
                !existing.defaultTransport.isEmail)) {
          continue;
        }
        if (item.isGroup && existing.type != ChatType.groupChat) continue;
        if (item.isLinked && !existing.isLinkedXmppThread) continue;

        if (isSelfChat) {
          final lastVisibleSelfMessage = await db.getLastMessageForChat(
            existing.jid,
          );
          final lastVisibleSelfTimestamp = lastVisibleSelfMessage?.timestamp
              ?.toUtc();
          if (lastVisibleSelfTimestamp != null &&
              messageTimestamp.isAfter(lastVisibleSelfTimestamp)) {
            lastChangeCandidate = lastVisibleSelfTimestamp;
          }
        }

        var target = existing;
        if (target.archived != item.archived) {
          await db.markChatArchived(jid: target.jid, archived: item.archived);
          final moved = await _findConversationIndexChatForItem(db, item);
          if (moved == null) {
            continue;
          }
          target = moved;
        }

        final effectiveLastChange = isSelfChat
            ? lastChangeCandidate
            : (lastChangeCandidate.isAfter(target.lastChangeTimestamp)
                  ? lastChangeCandidate
                  : target.lastChangeTimestamp);
        final desiredContactJid = item.isEmail ? null : peer;

        final shouldUpdateMuted = target.muted != muted;
        final shouldUpdatePinned = target.favorited != item.pinned;
        final shouldUpdateArchived = target.archived != item.archived;
        final shouldUpdateHidden =
            item.hidden != null && target.hidden != item.hidden;
        final shouldUpdateTimestamp =
            effectiveLastChange != target.lastChangeTimestamp;
        final shouldUpdateContactJid =
            desiredContactJid != null && target.contactJid != desiredContactJid;
        final shouldNormalizeSelfTitle =
            isSelfChat &&
            target.contactDisplayName?.trim().isNotEmpty != true &&
            target.title.trim() != 'Saved Messages';

        if (!shouldUpdateMuted &&
            !shouldUpdatePinned &&
            !shouldUpdateArchived &&
            !shouldUpdateHidden &&
            !shouldUpdateTimestamp &&
            !shouldUpdateContactJid &&
            !shouldNormalizeSelfTitle) {
          continue;
        }

        if (shouldNormalizeSelfTitle) {
          await db.updateChat(
            target.copyWith(
              title: 'Saved Messages',
              lastMessage: shouldUpdateTimestamp ? null : target.lastMessage,
              lastChangeTimestamp: effectiveLastChange,
              muted: muted,
              favorited: item.pinned,
              archived: item.archived,
              hidden: item.hidden ?? target.hidden,
              contactJid: desiredContactJid ?? target.contactJid,
            ),
          );
          if (shouldUpdateTimestamp) {
            await db.repairChatSummaryFromMessages(
              target.jid,
              clearStaleLastMessage: true,
            );
          }
          continue;
        }

        await db.updateConversationIndexChatMeta(
          jid: target.jid,
          lastChangeTimestamp: effectiveLastChange,
          muted: muted,
          favorited: item.pinned,
          archived: item.archived,
          hidden: item.hidden,
          contactJid: desiredContactJid,
          markDirectXmppCapable: item.isDirect,
        );
        if (shouldUpdateTimestamp) {
          await db.repairChatSummaryFromMessages(
            target.jid,
            clearStaleLastMessage: true,
          );
        }
      }
    }, awaitDatabase: true);
  }

  Future<void> applyConversationIndexSnapshot(
    ({List<ConvItem> items, bool isSuccess, bool isComplete}) snapshot, {
    ({List<ConvItem> items, bool isSuccess, bool isComplete})?
    annotationsSnapshot,
  }) async {
    if (!snapshot.isSuccess) return;
    final items = snapshot.items
        .where((item) => item.isDirect)
        .toList(growable: false);
    final annotationItems = annotationsSnapshot?.isSuccess == true
        ? annotationsSnapshot!.items
              .where((item) => !item.isDirect)
              .toList(growable: false)
        : const <ConvItem>[];
    _connection.getManager<ConversationIndexManager>()?.cacheSnapshot(
      items,
      isComplete: snapshot.isComplete,
    );
    if (annotationsSnapshot?.isSuccess == true) {
      _conversationAnnotationsManager?.cacheSnapshot(
        annotationItems,
        isComplete: annotationsSnapshot!.isComplete,
      );
    }
    final annotationsSnapshotComplete =
        annotationsSnapshot?.isSuccess == true &&
        annotationsSnapshot!.isComplete;
    if (annotationsSnapshotComplete) {
      _conversationAnnotationsSnapshotResolved = true;
    }
    final combinedItems = <ConvItem>[...items, ...annotationItems];
    await applyConversationIndexItems(combinedItems);
    if (snapshot.isComplete) {
      await _queueMissingLocalConversationIndexSeeds(
        items,
        kinds: const {ConvItemKind.direct},
      );
      if (annotationsSnapshotComplete) {
        await _queueMissingLocalConversationIndexSeeds(
          annotationItems,
          kinds: const {
            ConvItemKind.email,
            ConvItemKind.group,
            ConvItemKind.linked,
          },
        );
      }
      await _reconcileConversationIndexRemovals(items);
      _conversationIndexSnapshotResolved = true;
      await _flushPendingConversationIndexSeeds();
    }
  }

  Future<void> _queueMissingLocalConversationIndexSeeds(
    List<ConvItem> items, {
    required Set<ConvItemKind> kinds,
  }) async {
    final knownItemIds = items.map((item) => item.itemId).toSet();
    final selfJid = myJid;
    final localMissingItemIds = await _dbOpReturning<XmppDatabase, Set<String>>(
      (db) async {
        final chats = await db.getAllChats();
        final itemIds = <String>{};
        for (final chat in chats) {
          final item = _conversationIndexItemForLocalChat(
            chat,
            selfJid: selfJid,
            excludeSelf: false,
          );
          if (item == null) continue;
          if (!kinds.contains(item.kind)) continue;
          if (knownItemIds.contains(item.itemId)) continue;
          itemIds.add(item.itemId);
        }
        return itemIds;
      },
    );
    _pendingConversationIndexSeeds.addAll(localMissingItemIds);
  }

  Future<void> _reconcileConversationIndexRemovals(List<ConvItem> items) async {
    if (items.isEmpty) {
      _chatsLog.fine(
        'Skipping conversation index removal reconciliation for an empty snapshot.',
      );
      return;
    }
    final knownPeers = items
        .where((item) => item.isDirect)
        .map(_conversationIndexPeerForItem)
        .whereType<String>()
        .toSet();
    knownPeers.addAll(
      _pendingConversationIndexSeeds
          .where((itemId) => !itemId.contains(':'))
          .map(_normalizeBareChatJid)
          .whereType<String>(),
    );
    final selfJid = myJid;
    await _dbOp<XmppDatabase>((db) async {
      final chats = await db.getAllChats();
      for (final chat in chats) {
        final identity = _conversationIndexIdentityForLocalChat(
          chat,
          selfJid: selfJid,
          excludeSelf: true,
        );
        if (identity == null || identity.kind != ConvItemKind.direct) continue;
        if (knownPeers.contains(identity.peer)) continue;
        if (chat.archived) continue;
        await db.updateConversationIndexArchived(jid: chat.jid, archived: true);
      }
    }, awaitDatabase: true);
  }

  Future<void> _applyConversationIndexRetraction(mox.JID peerBare) async {
    final peer = peerBare.toBare().toString();
    if (peer.isEmpty) return;
    if (_isConversationIndexLocalOnlyChatJid(peer)) return;
    await _dbOp<XmppDatabase>((db) async {
      final existing = await _findConversationIndexChatForItem(
        db,
        ConvItem(
          peerBare: peerBare.toBare(),
          lastTimestamp: DateTime.timestamp().toUtc(),
        ),
      );
      if (existing == null || existing.type != ChatType.chat) return;
      if (existing.archived) return;
      await db.updateConversationIndexArchived(
        jid: existing.jid,
        archived: true,
      );
    }, awaitDatabase: true);
  }

  Future<void> _syncConversationIndexMeta({required String jid}) async {
    final normalizedJid = jid.trim();
    if (normalizedJid.isEmpty) return;

    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(normalizedJid),
    );
    if (chat == null) return;
    await _syncConversationIndexMetaForChat(chat);
  }

  Future<void> _syncConversationIndexMetaForChat(Chat chat) async {
    final item = _conversationIndexItemForLocalChat(chat);
    if (item == null) return;
    final manager = item.isDirect
        ? await _conversationIndexManagerForSync()
        : await _conversationAnnotationsManagerForSync();
    if (manager == null) return;
    final cached = manager.cachedForItem(item);
    final lastTimestamp = cached?.lastTimestamp ?? item.lastTimestamp.toUtc();
    final published = await manager.upsert(
      item.copyWith(lastTimestamp: lastTimestamp, lastId: cached?.lastId),
    );
    if (published && !item.isDirect) {
      await conversationIndexManager?.retract(item.itemId);
    }
  }

  @override
  Future<void> _seedConversationIndexForDirectChatCreation(String jid) async {
    await _enqueueConversationIndexSeed(jid);
  }

  Future<void> _enqueueConversationIndexSeed(String jid) async {
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(jid.trim()),
    );
    if (chat == null) return;
    final item = _conversationIndexItemForLocalChat(chat);
    if (item == null) return;
    final itemId = item.itemId;
    _pendingConversationIndexSeeds.add(itemId);
    if (!_conversationIndexSnapshotResolved) {
      return;
    }
    if (await _publishConversationIndexSeedIfMissing(itemId)) {
      _pendingConversationIndexSeeds.remove(itemId);
    }
  }

  Future<void> _flushPendingConversationIndexSeeds() async {
    if (_pendingConversationIndexSeeds.isEmpty) return;
    final pending = _pendingConversationIndexSeeds.toList(growable: false);
    for (final itemId in pending) {
      if (await _publishConversationIndexSeedIfMissing(itemId)) {
        _pendingConversationIndexSeeds.remove(itemId);
      }
    }
  }

  Future<bool> _publishConversationIndexSeedIfMissing(String itemId) async {
    final normalizedItemId = itemId.trim();
    if (normalizedItemId.isEmpty) return true;
    if (!_conversationIndexSnapshotResolved) return false;

    final decision = await _conversationIndexSyncDecision();
    if (!decision.isAllowed) return true;

    final manager = conversationIndexManager;
    if (manager == null) return false;

    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => _findLocalConversationIndexChatByItemId(db, normalizedItemId),
    );
    if (chat == null) return true;

    final item = _conversationIndexItemForLocalChat(chat);
    if (item == null) return true;
    if (item.isDirect) {
      if (manager.cachedForIdentity(kind: item.kind, peer: item.peer) != null) {
        return true;
      }
      return manager.upsert(item);
    }
    if (!_conversationAnnotationsSnapshotResolved) return false;

    final annotationsManager = _conversationAnnotationsManager;
    if (annotationsManager == null) return false;
    if (annotationsManager.cachedForItem(item) != null) {
      await manager.retract(item.itemId);
      return true;
    }
    final published = await annotationsManager.upsert(item);
    if (published) {
      await manager.retract(item.itemId);
    }
    return published;
  }

  Future<ConversationIndexManager?> _conversationIndexManagerForSync() async {
    final decision = await _conversationIndexSyncDecision();
    if (!decision.isAllowed) return null;
    return conversationIndexManager;
  }

  Future<ConversationAnnotationsManager?>
  _conversationAnnotationsManagerForSync() async {
    final decision = await _conversationIndexSyncDecision();
    if (!decision.isAllowed) return null;
    return _conversationAnnotationsManager;
  }

  Future<void> applyCachedLinkedConversationAnnotations({
    required String linkedAccountJid,
  }) async {
    final normalizedAccountJid = normalizedBareAddressValue(linkedAccountJid);
    final manager = _conversationAnnotationsManager;
    if (normalizedAccountJid == null || manager == null) return;
    final items = manager.cachedItems
        .where(
          (item) =>
              item.isLinked &&
              sameBareAddress(item.linkedAccountJid, normalizedAccountJid),
        )
        .toList(growable: false);
    await applyConversationIndexItems(items);
  }

  Future<CapabilityDecision> _conversationIndexSyncDecision() async {
    final support = await refreshPubSubSupport();
    return decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'conversation index',
    );
  }

  String? _conversationIndexPeerForItem(ConvItem item) {
    if (item.isEmail) {
      return _normalizeEmailConversationPeer(item.peer);
    }
    return _normalizeBareChatJid(item.peer);
  }

  Future<Chat?> _findConversationIndexChatForItem(
    XmppDatabase db,
    ConvItem item,
  ) async {
    final peer = _conversationIndexPeerForItem(item);
    if (peer == null || peer.isEmpty) return null;
    if (item.isLinked) {
      final conversationId = item.linkedConversationId;
      if (conversationId == null) return null;
      return db.getChatByLinkedConversationId(conversationId);
    }
    if (item.isDirect) {
      final existing = await db.getChat(peer);
      if (existing != null && existing.type == ChatType.chat) {
        return existing;
      }
    }

    final chats = await db.getAllChats();
    for (final chat in chats) {
      final identity = _conversationIndexIdentityForLocalChat(chat);
      if (identity == null) continue;
      if (identity.kind != item.kind) continue;
      if (identity.peer != peer) continue;
      return chat;
    }
    return null;
  }

  Future<Chat?> _findLocalConversationIndexChatByItemId(
    XmppDatabase db,
    String itemId,
  ) async {
    if (!itemId.contains(':')) {
      final existing = await db.getChat(itemId);
      final item = existing == null
          ? null
          : _conversationIndexItemForLocalChat(existing);
      if (item?.itemId == itemId) {
        return existing;
      }
    }

    final chats = await db.getAllChats();
    for (final chat in chats) {
      final item = _conversationIndexItemForLocalChat(chat);
      if (item?.itemId == itemId) {
        return chat;
      }
    }
    return null;
  }

  ConvItem? _conversationIndexItemForLocalChat(
    Chat chat, {
    String? selfJid,
    bool excludeSelf = false,
  }) {
    final identity = _conversationIndexIdentityForLocalChat(
      chat,
      selfJid: selfJid,
      excludeSelf: excludeSelf,
    );
    if (identity == null) return null;
    final mutedUntil = chat.muted
        ? DateTime.timestamp().add(_mutedForeverDuration).toUtc()
        : null;
    return switch (identity.kind) {
      ConvItemKind.direct => ConvItem(
        peerBare: mox.JID.fromString(identity.peer).toBare(),
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
        mutedUntil: mutedUntil,
      ),
      ConvItemKind.email => ConvItem.email(
        peer: identity.peer,
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
        mutedUntil: mutedUntil,
      ),
      ConvItemKind.group => ConvItem.group(
        peerBare: mox.JID.fromString(identity.peer).toBare(),
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
        mutedUntil: mutedUntil,
      ),
      ConvItemKind.linked => ConvItem.linked(
        peerBare: mox.JID.fromString(identity.peer).toBare(),
        linkedAccountBare: mox.JID
            .fromString(identity.linkedAccountJid!)
            .toBare(),
        linkedConversationId: identity.linkedConversationId!,
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
        mutedUntil: mutedUntil,
      ),
    };
  }

  ({
    ConvItemKind kind,
    String peer,
    String? linkedAccountJid,
    String? linkedConversationId,
  })?
  _conversationIndexIdentityForLocalChat(
    Chat chat, {
    String? selfJid,
    bool excludeSelf = false,
  }) {
    if (chat.type == ChatType.note) return null;
    if (chat.type == ChatType.chat && chat.defaultTransport.isEmail) {
      final peer = _conversationIndexEmailPeerForLocalChat(chat);
      if (peer == null) return null;
      return (
        kind: ConvItemKind.email,
        peer: peer,
        linkedAccountJid: null,
        linkedConversationId: null,
      );
    }
    if (chat.type == ChatType.chat) {
      if (!chat.defaultTransport.isXmpp) return null;
      final normalized = _normalizeBareChatJid(chat.contactJid ?? chat.jid);
      if (normalized == null || normalized.isEmpty) return null;
      if (excludeSelf && normalized == selfJid) return null;
      if (_isConversationIndexLocalOnlyChatJid(normalized)) return null;
      if (chat.isLinkedXmppThread) {
        return (
          kind: ConvItemKind.linked,
          peer: normalized,
          linkedAccountJid: chat.linkedAccountJid,
          linkedConversationId: chat.linkedConversationId,
        );
      }
      return (
        kind: ConvItemKind.direct,
        peer: normalized,
        linkedAccountJid: null,
        linkedConversationId: null,
      );
    }
    if (chat.type == ChatType.groupChat) {
      final normalized = _normalizeBareChatJid(chat.contactJid ?? chat.jid);
      if (normalized == null || normalized.isEmpty) return null;
      if (_isConversationIndexLocalOnlyChatJid(normalized)) return null;
      return (
        kind: ConvItemKind.group,
        peer: normalized,
        linkedAccountJid: null,
        linkedConversationId: null,
      );
    }
    return null;
  }

  String? _conversationIndexEmailPeerForLocalChat(Chat chat) {
    for (final candidate in [chat.emailAddress, chat.contactJid, chat.jid]) {
      final normalized = _normalizeEmailConversationPeer(candidate);
      if (normalized != null) {
        return normalized;
      }
    }
    return null;
  }

  String? _normalizeEmailConversationPeer(String? address) {
    final normalized = address?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    return normalized.isValidEmailAddress ? normalized : null;
  }

  String? _normalizeBareChatJid(String jid) {
    final trimmed = jid.trim();
    if (trimmed.isEmpty) return null;
    try {
      return mox.JID.fromString(trimmed).toBare().toString();
    } on Exception {
      return null;
    }
  }

  bool _isLocalOnlyChatJid(String jid) =>
      sameNormalizedAddressValue(jid, _signupWelcomeChatJid);

  bool _isConversationIndexLocalOnlyChatJid(String jid) =>
      _isLocalOnlyChatJid(jid);
}

class MUCManager extends mox.MUCManager {
  Future<void> joinRoomWithStrings({
    required String jid,
    required String nickname,
    int? maxHistoryStanzas,
  }) async {
    await super.joinRoom(
      mox.JID.fromString(jid),
      nickname,
      maxHistoryStanzas: maxHistoryStanzas,
    );
  }

  Future<void> sendAdminIq({
    required String roomJid,
    required List<mox.XMLNode> items,
  }) async {
    final result = await getAttributes().sendStanza(
      mox.StanzaDetails(
        mox.Stanza.iq(
          type: 'set',
          to: roomJid,
          children: [
            mox.XMLNode.xmlns(
              tag: 'query',
              xmlns: _mucAdminXmlns,
              children: items,
            ),
          ],
        ),
      ),
    );
    if (result == null || result.attributes['type'] != 'result') {
      throw XmppMessageException();
    }
  }

  Future<void> sendOwnerIq({
    required String roomJid,
    required List<mox.XMLNode> children,
  }) async {
    final result = await getAttributes().sendStanza(
      mox.StanzaDetails(
        mox.Stanza.iq(
          type: 'set',
          to: roomJid,
          children: [
            mox.XMLNode.xmlns(
              tag: 'query',
              xmlns: _mucOwnerXmlns,
              children: children,
            ),
          ],
        ),
      ),
    );
    if (result == null || result.attributes['type'] != 'result') {
      throw XmppMessageException();
    }
  }
}
