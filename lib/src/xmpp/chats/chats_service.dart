// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class InboundChatStateEvent extends mox.XmppEvent {
  InboundChatStateEvent({
    required this.chatId,
    required this.participantId,
    required this.state,
  });

  final String chatId;
  final String participantId;
  final mox.ChatState state;
}

final _chatSettingsSyncSourceKey = XmppStateStore.registerKey(
  'chat_settings_sync_source_id',
);
final _chatSettingsSyncStatesKey = XmppStateStore.registerKey(
  'chat_settings_sync_states_v1',
);
final _messageRequestsInitializedKey = XmppStateStore.registerKey(
  'message_requests_initialized',
);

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
  UnknownSenderPolicy _unknownSenderPolicy = UnknownSenderPolicy.requests;
  StreamController<UnknownSenderPolicy> _messageRequestPolicyChanges =
      StreamController<UnknownSenderPolicy>.broadcast();

  String? _ownedAddressesPrincipal;
  final _linkedSenderAddresses = <MessageTransport, Set<String>>{};

  Map<MessageTransport, Set<String>> get _ownedSenderAddresses {
    final principal = validatedBareAddress(myJid);
    if (principal == null) return const {};
    return {
      for (final transport in MessageTransport.values)
        transport: {
          principal,
          if (principal == _ownedAddressesPrincipal)
            ...?_linkedSenderAddresses[transport],
        },
    };
  }

  void updateLinkedSenderAddresses(
    String principal,
    MessageTransport transport,
    Set<String> addresses,
  ) {
    if (validatedBareAddress(myJid) != principal) return;
    if (_ownedAddressesPrincipal != principal) {
      _linkedSenderAddresses.clear();
      _ownedAddressesPrincipal = principal;
    }
    if (setEquals(_linkedSenderAddresses[transport], addresses)) return;
    _linkedSenderAddresses[transport] = Set.unmodifiable(addresses);
    _messageRequestPolicyChanges.add(_unknownSenderPolicy);
  }

  void updateMessageRequestSettings({
    required UnknownSenderPolicy unknownSenderPolicy,
  }) {
    if (_unknownSenderPolicy != unknownSenderPolicy) {
      _unknownSenderPolicy = unknownSenderPolicy;
      if (!_messageRequestPolicyChanges.isClosed) {
        _messageRequestPolicyChanges.add(unknownSenderPolicy);
      }
    }
    scheduleForegroundNotificationSnapshotPublish();
  }

  Future<void> initializeMessageRequests() async {
    final operationEpoch = lifecycleEpoch;
    _requireChatSettingsSession(operationEpoch);
    final initialized = await _dbOpReturning<XmppStateStore, bool>(
      (store) => store.read(key: _messageRequestsInitializedKey) == true,
    );
    if (initialized) return;
    _requireChatSettingsSession(operationEpoch);
    final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getAllChats(),
    );
    _requireChatSettingsSession(operationEpoch);
    await _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      await _dbOpReturning<XmppStateStore, void>((store) async {
        _requireChatSettingsSession(operationEpoch);
        if (store.read(key: _messageRequestsInitializedKey) == true) return;
        final states = _chatSettingsStatesFromStored(
          store.read(key: _chatSettingsSyncStatesKey),
        );
        for (final chat in chats) {
          if (chat.type != ChatType.chat) continue;
          final identity = chat.chatSettingsSyncIdentity;
          if (identity == null || identity.accountJid == null) continue;
          final previous = _storedChatSettingsResolution(
            identity,
            states,
          )?.state;
          if (previous?.settings.current[ChatSettingId
                  .requestPlacement
                  .syncKey] !=
              null) {
            continue;
          }
          states[identity.itemId] = ChatSettingsSyncState(
            itemId: identity.itemId,
            accountJid: identity.accountJid,
            addressKey: identity.addressKey,
            settings: SettingsSyncState(
              current: {
                ...?previous?.settings.current,
                if (previous == null) ...chat.completeChatSettingsSyncJson,
                ChatSettingId.requestPlacement.syncKey:
                    ChatRequestPlacement.chats.name,
              },
              pendingPatch:
                  previous?.settings.pendingPatch ?? const <String, dynamic>{},
            ),
          );
        }
        if (!await store.write(
          key: _chatSettingsSyncStatesKey,
          value: _storedChatSettingsStates(states),
        )) {
          throw XmppAbortedException();
        }
        if (!await store.write(
          key: _messageRequestsInitializedKey,
          value: true,
        )) {
          throw XmppAbortedException();
        }
      });
    });
  }

  Chat _resolveMessageRequest(Chat chat, UnknownSenderPolicy policy) {
    chat = chat.copyWith(
      ownedSender:
          _ownedSenderAddresses[chat.defaultTransport]?.contains(
            chat.peerJid,
          ) ==
          true,
    );
    if (chat.type == ChatType.archive) {
      return chat.copyWith(
        isMessageRequest:
            chat.emailGroupPlacement == EmailGroupPlacement.request,
      );
    }
    if (chat.type != ChatType.chat ||
        chat.savedContact ||
        chat.spam ||
        chat.isAxiImServerAnnouncementThread ||
        (chat.accountJid != null && chat.accountJid == chat.peerJid)) {
      return chat.copyWith(isMessageRequest: false);
    }
    return chat.copyWith(
      isMessageRequest: switch (chat.requestPlacement) {
        ChatRequestPlacement.requests => true,
        ChatRequestPlacement.chats => false,
        null =>
          !chat.ownedSender &&
              !chat.providerInboxHistory &&
              !chat.knownSender &&
              policy == UnknownSenderPolicy.requests,
      },
    );
  }

  @override
  Future<void> acceptMessageRequest(
    String chatId, {
    required int operationEpoch,
  }) async {
    try {
      _requireChatSettingsSession(operationEpoch);
      final chat = await applyStoredChatSettings(
        await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getChat(chatId)),
      );
      _requireChatSettingsSession(operationEpoch);
      if (chat == null ||
          chat.type != ChatType.chat ||
          (chat.accountJid != null && chat.accountJid == chat.peerJid) ||
          chat.requestPlacement == ChatRequestPlacement.chats) {
        return;
      }
      await setChatRequestPlacement(
        chatId: chatId,
        placement: ChatRequestPlacement.chats,
      );
    } on XmppUnknownException catch (error, stackTrace) {
      if (error.wrapped is! FileSystemException) rethrow;
      _chatsLog.warning(
        'Could not save conversation placement after storing a message.',
        error,
        stackTrace,
      );
    }
    _requireChatSettingsSession(operationEpoch);
  }

  Future<void> acceptMessageRequestAfterEmailSend(
    String chatId,
    int operationEpoch,
  ) async {
    try {
      await acceptMessageRequest(chatId, operationEpoch: operationEpoch);
    } on XmppException catch (error, stackTrace) {
      _chatsLog.warning(
        'Could not save conversation placement after sending email.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> setChatRequestPlacement({
    required String chatId,
    required ChatRequestPlacement placement,
  }) async {
    final operationEpoch = lifecycleEpoch;
    _requireChatSettingsSession(operationEpoch);
    final chat = await applyStoredChatSettings(
      await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getChat(chatId)),
    );
    _requireChatSettingsSession(operationEpoch);
    if (chat != null &&
        chat.type == ChatType.archive &&
        chat.transport.isEmail &&
        chat.peerJid == null &&
        chat.emailGroupPlacement == EmailGroupPlacement.request &&
        placement == ChatRequestPlacement.chats) {
      await _dbOpReturning<XmppDatabase, void>((db) async {
        await db.updateChat(
          chatId: chatId,
          changes: const ChatsCompanion(
            emailGroupPlacement: Value(EmailGroupPlacement.shared),
          ),
        );
        final archive = await db.getChat(chatId);
        if (archive != null) await db.repairLegacyEmailArchive(archive);
      });
      return;
    }
    if (chat == null ||
        chat.type != ChatType.chat ||
        chat.isDetachedArchive ||
        validatedBareAddress(chat.accountJid) == null ||
        validatedBareAddress(chat.peerJid) == null ||
        chat.isAxichatWelcomeThread ||
        chat.isAxiImServerAnnouncementThread ||
        chat.accountJid == chat.peerJid ||
        (placement == ChatRequestPlacement.requests && chat.savedContact)) {
      throw XmppAbortedException();
    }
    if (!await _updateLocalChatSetting(
      settingId: ChatSettingId.requestPlacement,
      jid: chatId,
      value: placement.name,
    )) {
      throw XmppAbortedException();
    }
  }

  RegisteredStateKey _contactBannerKey(String chatId) =>
      XmppStateStore.registerKey(
        'chat_contact_banner.v2.${sha256.convert(utf8.encode(chatId))}',
      );

  Future<bool> chatContactBannerVisible({required String chatId}) async {
    final epoch = lifecycleEpoch;
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(chatId),
    );
    _requireChatSettingsSession(epoch);
    if (chat == null ||
        chat.type != ChatType.chat ||
        chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread ||
        chat.isAxiImServerAnnouncementThread ||
        chat.accountJid == chat.peerJid) {
      return false;
    }
    return _dbOpReturning<XmppStateStore, bool>((store) async {
      _requireChatSettingsSession(epoch);
      final stored = store.read(key: _contactBannerKey(chatId));
      if (stored is bool) return stored;
      final legacy = 'chat_contact_banner_$chatId';
      if (utf8.encode(legacy).length <= 255) {
        final preference = store.read(key: XmppStateStore.registerKey(legacy));
        if (preference is bool) return preference;
      }
      if (chat.savedContact) return false;
      if (!await store.write(key: _contactBannerKey(chatId), value: true)) {
        throw XmppAbortedException();
      }
      return true;
    });
  }

  Future<void> hideChatContactBanner({required String chatId}) async {
    final epoch = lifecycleEpoch;
    await _dbOp<XmppStateStore>((store) async {
      _requireChatSettingsSession(epoch);
      if (!await store.write(key: _contactBannerKey(chatId), value: false)) {
        throw XmppAbortedException();
      }
    }, awaitDatabase: true);
  }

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
  final Map<String, int> _openChatUnreadBoundarySeedByChatId = {};
  final Set<String> _pendingConversationIndexSeeds = <String>{};
  static final _conversationIndexPendingPublishesKey =
      XmppStateStore.registerKey('conversation_index_pending_publishes');
  AsyncQueue _conversationMetadataOperations = AsyncQueue();
  StreamSubscription<void>? _conversationMetadataSubscription;
  Future<List<ConvItem>>? _conversationIndexLoginSync;
  int? _conversationIndexLoginSyncEpoch;
  Future<List<ChatSettingsSyncPayload>>? _chatSettingsLoginSync;
  int? _chatSettingsLoginSyncEpoch;
  int? _chatSettingsSnapshotEpoch;
  String? _chatSettingsSourceId;
  AsyncQueue _chatSettingsLocalOperations = AsyncQueue();
  AsyncQueue _chatSettingsSyncOperations = AsyncQueue();
  List<Chat>? _cachedChatList;
  int? _conversationIndexSnapshotEpoch;
  int? _conversationAnnotationsSnapshotEpoch;

  List<Chat>? get cachedChatList => _cachedChatList;

  void _requireChatSettingsSession(int operationEpoch) {
    if (operationEpoch != lifecycleEpoch || myJid == null) {
      throw XmppAbortedException();
    }
  }

  Map<String, ChatSettingsSyncState> _chatSettingsStatesFromStored(
    Object? raw,
  ) {
    if (raw == null) return <String, ChatSettingsSyncState>{};
    if (raw is! Map) {
      throw const FormatException('Invalid stored chat settings collection.');
    }
    final states = <String, ChatSettingsSyncState>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('Invalid stored chat settings entry.');
      }
      final state = ChatSettingsSyncState.fromJson(<String, dynamic>{
        for (final value in (entry.value as Map).entries)
          if (value.key is String) value.key as String: value.value,
      });
      if (entry.key != state.itemId) {
        throw const FormatException('Stored chat settings key changed.');
      }
      states[state.itemId] = state;
    }
    return states;
  }

  Map<String, Map<String, dynamic>> _storedChatSettingsStates(
    Map<String, ChatSettingsSyncState> states,
  ) => <String, Map<String, dynamic>>{
    for (final state in states.values) state.itemId: state.toJson(),
  };

  Future<Map<String, ChatSettingsSyncState>> _loadChatSettingsStates() async =>
      await _dbOpReturning<XmppStateStore, Map<String, ChatSettingsSyncState>>(
        (store) => _chatSettingsStatesFromStored(
          store.read(key: _chatSettingsSyncStatesKey),
        ),
      );

  Future<Chat> _applyConversationSettingsToChat(
    XmppDatabase db,
    Chat chat,
    Map<String, dynamic> settings, {
    required int operationEpoch,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    var current = chat;
    final archived = settings[ChatConversationSetting.archived.syncKey];
    if (archived is bool && archived != current.archived) {
      final updated = await db.markChatArchived(
        jid: current.chatId,
        archived: archived,
      );
      if (updated == null) throw XmppAbortedException();
      current = updated;
    }
    _requireChatSettingsSession(operationEpoch);
    final favorited = settings[ChatConversationSetting.favorited.syncKey];
    if (favorited is bool && favorited != current.favorited) {
      await db.markChatFavorited(jid: current.chatId, favorited: favorited);
      current = current.copyWith(favorited: favorited);
    }
    _requireChatSettingsSession(operationEpoch);
    final hidden = settings[ChatConversationSetting.hidden.syncKey];
    if (hidden is bool && hidden != current.hidden) {
      await db.markChatHidden(jid: current.chatId, hidden: hidden);
      current = current.copyWith(hidden: hidden);
    }
    return current;
  }

  Future<void> _applyStoredConversationSettings({
    String? chatId,
    required int operationEpoch,
  }) => _chatSettingsLocalOperations.run(() async {
    _requireChatSettingsSession(operationEpoch);
    final states = await _loadChatSettingsStates();
    _requireChatSettingsSession(operationEpoch);
    await _dbOpReturning<XmppDatabase, void>((db) async {
      final List<Chat> chats;
      if (chatId == null) {
        chats = await db.getAllChats();
      } else {
        final chat = await db.getChat(chatId);
        chats = chat == null ? const <Chat>[] : <Chat>[chat];
      }
      for (final chat in chats) {
        if (chat.type != ChatType.chat) continue;
        final identity = chat.chatSettingsSyncIdentity;
        if (identity == null || identity.accountJid == null) continue;
        final state = states[identity.itemId];
        if (state == null) continue;
        await _applyConversationSettingsToChat(
          db,
          chat,
          state.settings.current,
          operationEpoch: operationEpoch,
        );
      }
    });
  });

  Future<void> _initializeConversationSettings(
    String chatId, {
    required int operationEpoch,
  }) => _chatSettingsLocalOperations.run(() async {
    _requireChatSettingsSession(operationEpoch);
    if (_chatSettingsSnapshotEpoch != _bootstrapOperationEpoch) return;
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(chatId),
    );
    _requireChatSettingsSession(operationEpoch);
    if (chat == null || chat.type != ChatType.chat) return;
    final item = _conversationIndexItemForLocalChat(chat);
    if (item == null || !_conversationSettingsSnapshotResolved(item)) return;
    final identity = chat.chatSettingsSyncIdentity;
    if (identity == null || identity.accountJid == null) return;
    final states = await _loadChatSettingsStates();
    _requireChatSettingsSession(operationEpoch);
    final current = states[identity.itemId]?.settings.current;
    final patch = <String, dynamic>{
      for (final field in ChatConversationSetting.values)
        if (current?[field.syncKey] is! bool)
          field.syncKey: field.valueFrom(chat),
    };
    if (patch.isEmpty) return;
    final state = await _applyChatSettingsPatch(
      operationEpoch: operationEpoch,
      identity: identity,
      initialCurrent: chat.completeChatSettingsSyncJson,
      patch: patch,
    );
    await _applyConversationSettingsState(
      state,
      operationEpoch: operationEpoch,
    );
  });

  Future<void> _publishPendingChatSettings(
    int operationEpoch, {
    Set<String>? chatIds,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    if (!protocolActionsReady) return;
    await _chatSettingsSyncOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      if (!protocolActionsReady) return;
      final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => chatIds == null ? db.getAllChats() : db.getChatsByIds(chatIds),
      );
      for (final chat in chats) {
        await _initializeConversationSettings(
          chat.chatId,
          operationEpoch: operationEpoch,
        );
      }
      final states = await _loadChatSettingsStates();
      final itemIds = <String>{
        for (final chat in chats)
          if (chat.chatSettingsSyncIdentity case final identity?)
            identity.itemId,
      };
      await _publishChatSettingsStates(
        chatIds == null
            ? states.values
            : states.values.where((state) => itemIds.contains(state.itemId)),
        operationEpoch: operationEpoch,
        managerReady: false,
      );
    });
  }

  Future<void> _applyConversationSettingsState(
    ChatSettingsSyncState state, {
    required int operationEpoch,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    final accountJid = state.accountJid;
    if (accountJid == null) return;
    await _dbOpReturning<XmppDatabase, void>((db) async {
      final chat = await _findChatForSettingsState(db, state);
      if (chat == null || chat.type != ChatType.chat) return;
      await _applyConversationSettingsToChat(
        db,
        chat,
        state.settings.current,
        operationEpoch: operationEpoch,
      );
    });
  }

  Future<Chat?> _findChatForSettingsState(
    XmppDatabase db,
    ChatSettingsSyncState state,
  ) async {
    final accountJid = state.accountJid;
    if (accountJid == null) return null;
    return db.getDirectChat(accountJid: accountJid, peerJid: state.addressKey);
  }

  bool get _conversationIndexSnapshotResolved =>
      conversationIndexManager == null ||
      _conversationIndexSnapshotEpoch == _bootstrapOperationEpoch;

  bool get _conversationAnnotationsSnapshotResolved =>
      _conversationAnnotationsManager == null ||
      _conversationAnnotationsSnapshotEpoch == _bootstrapOperationEpoch;

  bool _conversationSettingsSnapshotResolved(ConvItem item) => item.isDirect
      ? _conversationIndexSnapshotResolved
      : _conversationAnnotationsSnapshotResolved;

  bool _conversationPreferencesMatch(ConvItem first, ConvItem second) {
    final now = DateTime.timestamp();
    return first.pinned == second.pinned &&
        first.archived == second.archived &&
        first.hidden == second.hidden &&
        (first.mutedUntil?.isAfter(now) ?? false) ==
            (second.mutedUntil?.isAfter(now) ?? false);
  }

  Future<Chat> _importConversationSettings(
    XmppDatabase db,
    Chat chat,
    ConvItem item, {
    required int operationEpoch,
    required bool pendingMetadata,
  }) async {
    final identity = chat.chatSettingsSyncIdentity;
    if (identity == null || identity.accountJid == null) {
      throw XmppAbortedException();
    }
    final states = await _loadChatSettingsStates();
    _requireChatSettingsSession(operationEpoch);
    final stored = _storedChatSettingsResolution(identity, states)?.state;
    final conversationSettings = <String, dynamic>{
      ChatConversationSetting.favorited.syncKey: item.pinned,
      ChatConversationSetting.archived.syncKey: item.archived,
      if (item.hidden != null)
        ChatConversationSetting.hidden.syncKey: item.hidden,
    };
    if (chat.type == ChatType.groupChat && !pendingMetadata) {
      chat = await _applyConversationSettingsToChat(
        db,
        chat,
        conversationSettings,
        operationEpoch: operationEpoch,
      );
    }
    final projected = _applyStoredChatSettingsFrom(chat, states);
    final notificationKey = ChatSettingId.notificationBehavior.syncKey;
    final muted = item.mutedUntil?.isAfter(DateTime.timestamp()) ?? false;
    final imported = <String, dynamic>{
      if (chat.type == ChatType.chat) ...conversationSettings,
      notificationKey: muted
          ? ChatNotificationBehavior.muted.name
          : projected.effectiveNotificationBehavior ==
                ChatNotificationBehavior.muted
          ? null
          : projected.effectiveNotificationBehavior?.name,
    };
    final patch = <String, dynamic>{
      for (final entry in imported.entries)
        if ((!pendingMetadata || stored?.settings.hasPendingPatch == true) &&
            stored?.settings.pendingPatch.containsKey(entry.key) != true &&
            (stored?.settings.current.containsKey(entry.key) != true ||
                stored?.settings.current[entry.key] != entry.value))
          entry.key: entry.value,
    };
    final state = patch.isEmpty
        ? stored
        : await _reconcileStoredChatSettings(
            operationEpoch: operationEpoch,
            identity: identity,
            server: {
              ...projected.completeChatSettingsSyncJson,
              ...?stored?.settings.current,
              ...patch,
            },
          );
    if (state == null) return projected;
    final current = chat.type == ChatType.chat
        ? await _applyConversationSettingsToChat(
            db,
            chat,
            state.settings.current,
            operationEpoch: operationEpoch,
          )
        : chat;
    return _applyStoredChatSettingsFrom(current, {
      ...states,
      state.itemId: state,
    });
  }

  Stream<Map<String, ChatSettingsSyncState>> _chatSettingsStatesStream() =>
      createSingleStateStoreStream<Map<String, ChatSettingsSyncState>>(
        watchFunction: (store) async {
          final initial = _chatSettingsStatesFromStored(
            store.read(key: _chatSettingsSyncStatesKey),
          );
          final updates = store.watch<Object?>(key: _chatSettingsSyncStatesKey);
          return updates == null
              ? Stream.value(initial)
              : updates.map(_chatSettingsStatesFromStored).startWith(initial);
        },
      );

  Chat _applyStoredChatSettingsFrom(
    Chat chat,
    Map<String, ChatSettingsSyncState> states,
  ) {
    final chatIdentity = chat.chatSettingsSyncIdentity;
    if (chatIdentity == null) {
      return _resolveMessageRequest(chat, _unknownSenderPolicy);
    }
    final resolution = _storedChatSettingsResolution(chatIdentity, states);
    if (resolution == null) {
      return _resolveMessageRequest(chat, _unknownSenderPolicy);
    }
    final identity = resolution.identity;
    final stored = resolution.state;
    if (stored.accountJid != identity.accountJid ||
        stored.addressKey != identity.addressKey) {
      throw StateError('Stored chat settings identity changed.');
    }
    var projected = chat;
    for (final settingId in ChatSettingId.syncedSettings) {
      if (stored.settings.current.containsKey(settingId.syncKey)) {
        projected = settingId.applyOverrideValue(
          projected,
          stored.settings.current[settingId.syncKey],
        );
      }
    }
    return _resolveMessageRequest(
      projected.copyWith(
        chatSettingsPendingPatch: stored.settings.pendingPatch,
      ),
      _unknownSenderPolicy,
    );
  }

  ConvItem? _conversationIndexItemWithSettings(
    Chat chat,
    Map<String, ChatSettingsSyncState> states,
  ) {
    final identity = chat.chatSettingsSyncIdentity;
    final settings = identity == null
        ? null
        : _storedChatSettingsResolution(
            identity,
            states,
          )?.state.settings.current;
    final projected = _applyStoredChatSettingsFrom(chat, states);
    if (chat.type != ChatType.chat) {
      return _conversationIndexItemForLocalChat(projected);
    }
    return _conversationIndexItemForLocalChat(
      projected.copyWith(
        favorited:
            settings?[ChatConversationSetting.favorited.syncKey] as bool? ??
            projected.favorited,
        archived:
            settings?[ChatConversationSetting.archived.syncKey] as bool? ??
            projected.archived,
        hidden:
            settings?[ChatConversationSetting.hidden.syncKey] as bool? ??
            projected.hidden,
      ),
    );
  }

  ({ChatSettingsSyncIdentity identity, ChatSettingsSyncState state})?
  _storedChatSettingsResolution(
    ChatSettingsSyncIdentity identity,
    Map<String, ChatSettingsSyncState> states,
  ) {
    final exact = states[identity.itemId];
    if (exact != null) {
      return (identity: identity, state: exact);
    }
    if (identity.accountJid == null ||
        !sameBareAddress(identity.accountJid, myJid)) {
      return null;
    }
    final legacyIdentity = ChatSettingsSyncIdentity(
      accountJid: null,
      addressKey: identity.addressKey,
    );
    final legacy = states[legacyIdentity.itemId];
    if (legacy == null) return null;
    return (identity: legacyIdentity, state: legacy);
  }

  List<Chat> _applyStoredChatSettingsToList(
    List<Chat> chats,
    Map<String, ChatSettingsSyncState> states,
  ) => List<Chat>.unmodifiable(
    chats.map((chat) => _applyStoredChatSettingsFrom(chat, states)),
  );

  Stream<List<Chat>> _withStoredChatSettings(Stream<List<Chat>> chats) => chats
      .combineLatest(
        _chatSettingsStatesStream(),
        _applyStoredChatSettingsToList,
      )
      .combineLatest(
        _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
        (items, policy) => List<Chat>.unmodifiable(
          items.map((chat) => _resolveMessageRequest(chat, policy)),
        ),
      );

  Stream<Chat?> _withStoredChatSetting(Stream<Chat?> chats) => chats
      .combineLatest(
        _chatSettingsStatesStream(),
        (chat, states) =>
            chat == null ? null : _applyStoredChatSettingsFrom(chat, states),
      )
      .combineLatest(
        _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
        (chat, policy) =>
            chat == null ? null : _resolveMessageRequest(chat, policy),
      );

  Stream<List<AttachmentGalleryItem>> attachmentGalleryStream({
    String? chatId,
  }) {
    final trimmedChatId = chatId?.trim();
    final includeChat = trimmedChatId == null || trimmedChatId.isEmpty;
    final items =
        createSingleItemStream<List<AttachmentGalleryItem>, XmppDatabase>(
          watchFunction: (db) async {
            if (db is! XmppDrift) {
              return Stream.value(const <AttachmentGalleryItem>[]);
            }
            return db.watchAttachmentGallery(
              chatId: chatId,
              includeChat: includeChat,
            );
          },
        );
    if (!includeChat) {
      return items;
    }
    return items.combineLatest(
      _chatSettingsStatesStream(),
      (galleryItems, states) => List<AttachmentGalleryItem>.unmodifiable(
        galleryItems.map(
          (item) => item.chat == null
              ? item
              : AttachmentGalleryItem(
                  message: item.message,
                  metadata: item.metadata,
                  chat: _applyStoredChatSettingsFrom(item.chat!, states),
                ),
        ),
      ),
    );
  }

  @override
  Future<Chat?> applyStoredChatSettings(Chat? chat) async {
    if (chat == null) return null;
    return _applyStoredChatSettingsFrom(chat, await _loadChatSettingsStates());
  }

  @override
  Future<List<Chat>> applyStoredChatSettingsToList(List<Chat> chats) async {
    return _applyStoredChatSettingsToList(
      chats,
      await _loadChatSettingsStates(),
    );
  }

  void stageOpenChatUnreadBoundarySeed({
    required String chatId,
    required int unreadCount,
  }) {
    final selectedChatId = chatId.trim();
    if (selectedChatId.isEmpty) {
      return;
    }
    if (unreadCount <= 0) {
      _openChatUnreadBoundarySeedByChatId.remove(selectedChatId);
      return;
    }
    _openChatUnreadBoundarySeedByChatId[selectedChatId] = unreadCount;
  }

  int? peekOpenChatUnreadBoundarySeed(String chatId) {
    final selectedChatId = chatId.trim();
    if (selectedChatId.isEmpty) {
      return null;
    }
    return _openChatUnreadBoundarySeedByChatId[selectedChatId];
  }

  int? consumeOpenChatUnreadBoundarySeed(String chatId) {
    final selectedChatId = chatId.trim();
    if (selectedChatId.isEmpty) {
      return null;
    }
    return _openChatUnreadBoundarySeedByChatId.remove(selectedChatId);
  }

  Future<void> syncSignupWelcomeMessage({
    required bool allowInsert,
    required String title,
    required String body,
  }) async {
    const welcomeStanzaId = 'signup-welcome.axichat';
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null) return;
    final lastMessagePreview = _signupWelcomeLastMessagePreview(body);
    Message? insertedMessage;
    try {
      final db = await database;
      final existingMessage = await db.getMessageByStanzaID(
        welcomeStanzaId,
        chatId: _signupWelcomeChatJid,
      );
      var existingChat = await db.getChat(_signupWelcomeChatJid);
      if (existingMessage == null) {
        if (existingChat == null && !allowInsert) {
          return;
        }
        if (allowInsert) {
          insertedMessage = Message(
            stanzaID: welcomeStanzaId,
            senderJid: _signupWelcomeChatJid,
            chatId: _signupWelcomeChatJid,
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
          existingMessage.chatId != _signupWelcomeChatJid ||
          !existingMessage.displayed) {
        await db.updateMessage(
          existingMessage.copyWith(
            senderJid: _signupWelcomeChatJid,
            chatId: _signupWelcomeChatJid,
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
            chatId: _signupWelcomeChatJid,
            title: title,
            type: ChatType.chat,
            lastChangeTimestamp: chatTimestamp,
            lastMessage: lastMessagePreview,
            contactDisplayName: title,
            contactJid: _signupWelcomeChatJid,
            accountJid: accountJid,
            peerJid: _signupWelcomeChatJid,
          ),
        );
        return;
      }
      final shouldSyncLastMessage =
          existingMessage != null || insertedMessage != null;
      if (existingChat.title != title ||
          existingChat.contactDisplayName != title ||
          existingChat.contactJid != _signupWelcomeChatJid ||
          existingChat.encryptionProtocol != EncryptionProtocol.none ||
          (shouldSyncLastMessage &&
              existingChat.lastMessage != lastMessagePreview)) {
        await db.updateChat(
          chatId: existingChat.chatId,
          changes: ChatsCompanion(
            title: Value(title),
            lastMessage: shouldSyncLastMessage
                ? Value(lastMessagePreview)
                : const Value.absent(),
            contactDisplayName: Value(title),
            contactJid: const Value(_signupWelcomeChatJid),
            encryptionProtocol: const Value(EncryptionProtocol.none),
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
    final operationEpoch = lifecycleEpoch;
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
        priority: 0,
        lane: 'chatSettings',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _chatSettingsBootstrapOperationName,
        run: () async {
          if (operationEpoch != lifecycleEpoch) return;
          await syncChatSettingsSnapshot();
        },
      ),
    );
    manager
      ..registerHandler<InboundChatStateEvent>((event) async {
        _trackTypingParticipant(
          chatId: event.chatId,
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
        try {
          _requireChatSettingsSession(operationEpoch);
          if (_chatSettingsSourceId != null &&
              event.payload.sourceId == _chatSettingsSourceId) {
            return;
          }
          if (event.payload.accountJid == null) {
            await _refreshChatSettingsSnapshotAfterServerEvent(operationEpoch);
            return;
          }
          await _chatSettingsSyncOperations.run(() async {
            _requireChatSettingsSession(operationEpoch);
            final manager = _chatSettingsManager;
            if (manager == null) return;
            final state = await _applyChatSettingsSyncUpdate(
              event.payload,
              operationEpoch: operationEpoch,
              managerOverride: manager,
            );
            if (state == null) return;
            await _publishChatSettingsItems(
              [state.itemId],
              operationEpoch: operationEpoch,
              managerOverride: manager,
              managerReady: true,
            );
          });
        } on XmppAbortedException {
          return;
        }
      })
      ..registerHandler<ChatSettingsSyncRetractedEvent>((_) async {
        try {
          await _refreshChatSettingsSnapshotAfterServerEvent(operationEpoch);
        } on XmppAbortedException {
          return;
        }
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
    final operationEpoch = lifecycleEpoch;
    final task = _syncConversationIndexAndPublishSettings(
      syncEpoch: syncEpoch,
      operationEpoch: operationEpoch,
    );
    _conversationIndexLoginSync = task;
    _conversationIndexLoginSyncEpoch = syncEpoch;
    try {
      return await task;
    } finally {
      if (identical(_conversationIndexLoginSync, task)) {
        _conversationIndexLoginSync = null;
        _conversationIndexLoginSyncEpoch = null;
      }
    }
  }

  Future<List<ConvItem>> _syncConversationIndexAndPublishSettings({
    required int syncEpoch,
    required int operationEpoch,
  }) async {
    final items = await _runConversationMetadataOperation(
      () => _syncConversationIndexSnapshot(syncEpoch),
    );
    await _publishPendingChatSettings(operationEpoch);
    return items;
  }

  Future<List<ConvItem>> _syncConversationIndexSnapshot(int syncEpoch) async {
    try {
      final db = await database;
      if (_bootstrapRunAborted(syncEpoch)) throw XmppAbortedException();
      await _watchConversationMetadata(db, syncEpoch);
      final support = await refreshPubSubSupport();
      final decision = decidePubSubSupport(
        supported: support.canUsePepNodes,
        featureLabel: 'conversation index',
      );
      if (!decision.isAllowed) {
        if (_bootstrapRunAborted(syncEpoch)) {
          throw XmppAbortedException();
        }
        _conversationIndexSnapshotEpoch = _bootstrapOperationEpoch;
        _conversationAnnotationsSnapshotEpoch = _bootstrapOperationEpoch;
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
      await _applyConversationIndexSnapshot(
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

  @override
  Future<bool> _archiveMediaSettingsReady(int epoch) async {
    if (_bootstrapRunAborted(epoch)) return false;
    if (_chatSettingsSnapshotEpoch == epoch) return true;
    final snapshot = _chatSettingsLoginSync;
    if (snapshot == null || _chatSettingsLoginSyncEpoch != epoch) return false;
    try {
      return await _untilMamDisconnect(() async {
        await snapshot.timeout(const Duration(seconds: 20));
        return !_bootstrapRunAborted(epoch) &&
            _chatSettingsSnapshotEpoch == epoch;
      });
    } on XmppDisconnectedException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  Future<List<ChatSettingsSyncPayload>> syncChatSettingsSnapshot() async {
    final operationEpoch = lifecycleEpoch;
    final pendingSync = _chatSettingsLoginSync;
    if (pendingSync != null &&
        _chatSettingsLoginSyncEpoch == _bootstrapOperationEpoch) {
      return pendingSync;
    }
    final syncEpoch = _bootstrapOperationEpoch;
    final task = _chatSettingsSyncOperations.run(
      () =>
          _syncChatSettingsSnapshot(syncEpoch, operationEpoch: operationEpoch),
    );
    _chatSettingsLoginSync = task;
    _chatSettingsLoginSyncEpoch = syncEpoch;
    try {
      return await task;
    } finally {
      if (identical(_chatSettingsLoginSync, task)) {
        _chatSettingsLoginSync = null;
        _chatSettingsLoginSyncEpoch = null;
      }
    }
  }

  Future<void> _refreshChatSettingsSnapshotAfterServerEvent(
    int operationEpoch,
  ) async {
    _requireChatSettingsSession(operationEpoch);
    final syncEpoch = _bootstrapOperationEpoch;
    await _chatSettingsSyncOperations.run(() async {
      await _syncChatSettingsSnapshot(
        syncEpoch,
        operationEpoch: operationEpoch,
      );
    });
  }

  Future<ChatSettingsSyncState> _applyChatSettingsPatch({
    required int operationEpoch,
    required ChatSettingsSyncIdentity identity,
    required Map<String, dynamic> initialCurrent,
    required Map<String, dynamic> patch,
  }) async => await _dbOpReturning<XmppStateStore, ChatSettingsSyncState>((
    store,
  ) async {
    _requireChatSettingsSession(operationEpoch);
    final states = _chatSettingsStatesFromStored(
      store.read(key: _chatSettingsSyncStatesKey),
    );
    final existing = states[identity.itemId];
    if (existing != null &&
        (existing.accountJid != identity.accountJid ||
            existing.addressKey != identity.addressKey)) {
      throw StateError('Stored chat settings identity changed.');
    }
    final settings =
        (_storedChatSettingsResolution(identity, states)?.state.settings ??
                SettingsSyncState(
                  current: Map<String, dynamic>.unmodifiable(initialCurrent),
                  pendingPatch: const <String, dynamic>{},
                ))
            .applyLocalPatch(patch);
    final state = ChatSettingsSyncState(
      itemId: identity.itemId,
      accountJid: identity.accountJid,
      addressKey: identity.addressKey,
      settings: settings,
    );
    states[state.itemId] = state;
    final written = await store.write(
      key: _chatSettingsSyncStatesKey,
      value: _storedChatSettingsStates(states),
    );
    if (!written) throw XmppAbortedException();
    return state;
  });

  Future<ChatSettingsSyncState> _reconcileStoredChatSettings({
    required int operationEpoch,
    required ChatSettingsSyncIdentity identity,
    required Map<String, dynamic> server,
  }) async => await _dbOpReturning<XmppStateStore, ChatSettingsSyncState>((
    store,
  ) async {
    _requireChatSettingsSession(operationEpoch);
    final states = _chatSettingsStatesFromStored(
      store.read(key: _chatSettingsSyncStatesKey),
    );
    final previous = _storedChatSettingsResolution(identity, states)?.state;
    final state = _reconciledChatSettingsState(
      existing: previous == null
          ? null
          : ChatSettingsSyncState(
              itemId: identity.itemId,
              accountJid: identity.accountJid,
              addressKey: identity.addressKey,
              settings: previous.settings,
            ),
      identity: identity,
      server: server,
    );
    states[state.itemId] = state;
    final written = await store.write(
      key: _chatSettingsSyncStatesKey,
      value: _storedChatSettingsStates(states),
    );
    if (!written) throw XmppAbortedException();
    return state;
  });

  ChatSettingsSyncState _reconciledChatSettingsState({
    required ChatSettingsSyncState? existing,
    required ChatSettingsSyncIdentity identity,
    required Map<String, dynamic> server,
  }) {
    if (existing != null &&
        (existing.accountJid != identity.accountJid ||
            existing.addressKey != identity.addressKey)) {
      throw StateError('Stored chat settings identity changed.');
    }
    final previous = existing?.settings;
    final retained = <String, dynamic>{
      if (!server.containsKey(ChatSettingId.requestPlacement.syncKey) &&
          previous?.current.containsKey(
                ChatSettingId.requestPlacement.syncKey,
              ) ==
              true)
        ChatSettingId.requestPlacement.syncKey:
            previous!.current[ChatSettingId.requestPlacement.syncKey],
      for (final field in ChatConversationSetting.values)
        if (previous?.current[field.syncKey] is bool &&
            server[field.syncKey] is! bool)
          field.syncKey: previous!.current[field.syncKey],
    };
    return ChatSettingsSyncState(
      itemId: identity.itemId,
      accountJid: identity.accountJid,
      addressKey: identity.addressKey,
      settings:
          (previous ??
                  const SettingsSyncState(
                    current: <String, dynamic>{},
                    pendingPatch: <String, dynamic>{},
                  ))
              .reconcile({...retained, ...server}),
    );
  }

  Future<void> _acknowledgeStoredChatSettingsBatch(
    Map<String, Map<String, dynamic>> sentCurrentByItemId, {
    required int operationEpoch,
  }) => _chatSettingsLocalOperations.run(() async {
    _requireChatSettingsSession(operationEpoch);
    if (sentCurrentByItemId.isEmpty) return;
    await _dbOpReturning<XmppStateStore, void>((store) async {
      final states = _chatSettingsStatesFromStored(
        store.read(key: _chatSettingsSyncStatesKey),
      );
      for (final entry in sentCurrentByItemId.entries) {
        final existing = states[entry.key];
        if (existing == null) {
          throw StateError('Stored chat settings state is unavailable.');
        }
        states[entry.key] = ChatSettingsSyncState(
          itemId: existing.itemId,
          accountJid: existing.accountJid,
          addressKey: existing.addressKey,
          settings: existing.settings.acknowledge(entry.value),
        );
      }
      final written = await store.write(
        key: _chatSettingsSyncStatesKey,
        value: _storedChatSettingsStates(states),
      );
      if (!written) throw XmppAbortedException();
    });
  });

  Future<void> importLegacyChatSettings(
    List<ChatSettingsSyncState> legacyStates,
  ) {
    final operationEpoch = lifecycleEpoch;
    return _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      if (legacyStates.isEmpty) return;
      await _dbOpReturning<XmppStateStore, void>((store) async {
        if (!store.initialized) {
          throw StateError('Legacy chat settings storage is unavailable.');
        }
        final states = _chatSettingsStatesFromStored(
          store.read(key: _chatSettingsSyncStatesKey),
        );
        var changed = false;
        for (final state in legacyStates) {
          if (states.containsKey(state.itemId)) continue;
          states[state.itemId] = state;
          changed = true;
        }
        if (!changed) return;
        final written = await store.write(
          key: _chatSettingsSyncStatesKey,
          value: _storedChatSettingsStates(states),
        );
        if (!written) {
          throw StateError('Legacy chat settings were not persisted.');
        }
      });
    });
  }

  Future<List<ChatSettingsSyncPayload>> _syncChatSettingsSnapshot(
    int syncEpoch, {
    required int operationEpoch,
  }) async {
    try {
      _requireChatSettingsSession(operationEpoch);
      await _applyStoredConversationSettings(operationEpoch: operationEpoch);
      final manager = await _chatSettingsManagerForSync(operationEpoch);
      if (manager == null) {
        return _emptyChatSettingsSnapshot;
      }

      await manager.ensureNode();
      _requireChatSettingsSession(operationEpoch);
      await manager.subscribe();
      _requireChatSettingsSession(operationEpoch);
      final snapshot = await manager.fetchAllWithStatus();
      _requireChatSettingsSession(operationEpoch);
      if (!snapshot.isSuccess) {
        return _emptyChatSettingsSnapshot;
      }
      if (_bootstrapRunAborted(syncEpoch)) {
        throw XmppAbortedException();
      }
      final validItems = <ChatSettingsSyncPayload>[];
      for (final payload in snapshot.items) {
        _requireChatSettingsSession(operationEpoch);
        if (isInternalArchiveStorageJid(payload.addressKey)) {
          await manager.retractSettings(payload.itemId);
          continue;
        }
        validItems.add(payload);
      }
      await _applyChatSettingsSyncSnapshot(
        validItems,
        manager: manager,
        isComplete: snapshot.isComplete,
        syncEpoch: syncEpoch,
        operationEpoch: operationEpoch,
      );
      return List<ChatSettingsSyncPayload>.unmodifiable(validItems);
    } on XmppAbortedException {
      return _emptyChatSettingsSnapshot;
    }
  }

  Future<void> _applyChatSettingsSyncSnapshot(
    List<ChatSettingsSyncPayload> items, {
    required ChatSettingsPubSubManager manager,
    required bool isComplete,
    required int syncEpoch,
    required int operationEpoch,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    if (_bootstrapRunAborted(syncEpoch)) throw XmppAbortedException();
    if (isComplete) manager.cache.clear();
    manager.cache.addAll({for (final item in items) item.itemId: item});
    final pendingStates = await _reconcileStoredChatSettingsSnapshot(
      items,
      isComplete: isComplete,
      operationEpoch: operationEpoch,
    );
    _requireChatSettingsSession(operationEpoch);
    if (_bootstrapRunAborted(syncEpoch)) throw XmppAbortedException();
    await _applyStoredConversationSettings(operationEpoch: operationEpoch);
    _requireChatSettingsSession(operationEpoch);
    if (_bootstrapRunAborted(syncEpoch)) throw XmppAbortedException();
    if (isComplete) _chatSettingsSnapshotEpoch = syncEpoch;
    scheduleForegroundNotificationSnapshotPublish();
    await _publishChatSettingsStates(
      pendingStates,
      managerOverride: manager,
      managerReady: true,
      operationEpoch: operationEpoch,
    );
  }

  Future<List<ChatSettingsSyncState>> _reconcileStoredChatSettingsSnapshot(
    List<ChatSettingsSyncPayload> items, {
    required bool isComplete,
    required int operationEpoch,
  }) => _chatSettingsLocalOperations.run(() async {
    _requireChatSettingsSession(operationEpoch);
    final principalJid = normalizedBareAddressValue(myJid);
    if (principalJid == null) throw XmppAbortedException();
    return _dbOpReturning<XmppStateStore, List<ChatSettingsSyncState>>((
      store,
    ) async {
      final states = _chatSettingsStatesFromStored(
        store.read(key: _chatSettingsSyncStatesKey),
      );
      final payloads = {for (final payload in items) payload.itemId: payload};
      final remoteItemIds = <String>{};
      for (final payload in items) {
        final identity = _chatSettingsIdentityForPayload(payload);
        remoteItemIds.add(identity.itemId);
        final server = _chatSettingsServerValues(payload, payloads);
        final previous = _storedChatSettingsResolution(identity, states)?.state;
        final reconciled = _reconciledChatSettingsState(
          existing: previous == null
              ? null
              : ChatSettingsSyncState(
                  itemId: identity.itemId,
                  accountJid: identity.accountJid,
                  addressKey: identity.addressKey,
                  settings: previous.settings,
                ),
          identity: identity,
          server: server,
        );
        states[identity.itemId] = reconciled;
      }
      for (final existing in states.values.toList(growable: false)) {
        if (existing.accountJid == null ||
            !sameBareAddress(existing.accountJid, principalJid) ||
            payloads.containsKey(existing.itemId)) {
          continue;
        }
        final legacy =
            payloads[ChatSettingsSyncPayload.itemIdFor(
              addressKey: existing.addressKey,
            )];
        if (legacy == null) continue;
        final identity = ChatSettingsSyncIdentity(
          accountJid: existing.accountJid,
          addressKey: existing.addressKey,
        );
        states[existing.itemId] = _reconciledChatSettingsState(
          existing: existing,
          identity: identity,
          server: ChatSettingsSyncPayload.completeSettingsData(legacy.settings),
        );
        remoteItemIds.add(existing.itemId);
      }
      if (isComplete) {
        final emptyServer = ChatSettingsSyncPayload.completeSettingsData(
          const <String, dynamic>{},
        );
        for (final existing in states.values.toList(growable: false)) {
          if (remoteItemIds.contains(existing.itemId)) continue;
          final identity = ChatSettingsSyncIdentity(
            accountJid: existing.accountJid,
            addressKey: existing.addressKey,
          );
          states[existing.itemId] = _reconciledChatSettingsState(
            existing: existing,
            identity: identity,
            server: emptyServer,
          );
        }
      }
      final written = await store.write(
        key: _chatSettingsSyncStatesKey,
        value: _storedChatSettingsStates(states),
      );
      if (!written) throw XmppAbortedException();
      return List<ChatSettingsSyncState>.unmodifiable(states.values);
    });
  });

  RegisteredStateKey _viewFilterKeyFor(String jid) =>
      _viewFilterKeys.putIfAbsent(
        jid,
        () => XmppStateStore.registerKey('chat_view_filter_$jid'),
      );

  MessageTimelineFilter _viewFilterFrom(Object? raw) {
    if (raw is String) {
      return MessageTimelineFilter.values.firstWhere(
        (filter) => filter.name == raw,
        orElse: () => MessageTimelineFilter.allWithContact,
      );
    }
    return MessageTimelineFilter.allWithContact;
  }

  Future<void> dismissAxichatInvitePrompt({required String chatId}) async {
    if (chatId.trim().isEmpty) {
      throw ArgumentError.value(chatId, 'chatId', 'Chat ID must not be empty.');
    }
    await _dbOpReturning<XmppDatabase, void>((db) async {
      if (!await db.dismissChatInvitePrompt(chatId: chatId)) {
        throw XmppAbortedException();
      }
    });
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

  @override
  Stream<
    ({
      UnknownSenderPolicy policy,
      Map<MessageTransport, Set<String>> ownedSenderAddresses,
      Map<({String accountJid, String peerJid}), ChatRequestPlacement>
      placements,
      Map<String, ChatSettingsSyncState> states,
    })
  >
  _chatListQueryInputs() => _chatSettingsStatesStream().combineLatest(
    _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
    (states, policy) {
      final placements =
          <({String accountJid, String peerJid}), ChatRequestPlacement>{};
      for (final state in states.values) {
        final accountJid = state.accountJid;
        final value =
            state.settings.current[ChatSettingId.requestPlacement.syncKey];
        if (accountJid == null || value == null) continue;
        final placement = switch (value) {
          'requests' => ChatRequestPlacement.requests,
          'chats' => ChatRequestPlacement.chats,
          _ => throw const FormatException(
            'Invalid stored conversation placement.',
          ),
        };
        placements[(accountJid: accountJid, peerJid: state.addressKey)] =
            placement;
      }
      return (
        policy: policy,
        ownedSenderAddresses: _ownedSenderAddresses,
        placements: placements,
        states: states,
      );
    },
  );

  Stream<List<Chat>> homeChatsStream({
    int recentLimit = _defaultChatPreloadLimit,
  }) => _chatListQueryInputs().switchMap(
    (input) =>
        createPaginatedStream<Chat, XmppDatabase>(
          watchFunction: (db) async => db.watchHomeChats(
            recentLimit: recentLimit,
            unknownSenderPolicy: input.policy,
            ownedSenderAddresses: input.ownedSenderAddresses,
            requestPlacements: input.placements,
          ),
          getFunction: (db) => db.getHomeChats(
            recentLimit: recentLimit,
            unknownSenderPolicy: input.policy,
            ownedSenderAddresses: input.ownedSenderAddresses,
            requestPlacements: input.placements,
          ),
        ).map((items) {
          final projected = List<Chat>.unmodifiable(
            items.map(
              (chat) => _resolveMessageRequest(
                _applyStoredChatSettingsFrom(chat, input.states),
                input.policy,
              ),
            ),
          );
          _cacheSortedChatList(chats: projected, limit: recentLimit);
          return projected;
        }),
  );

  Stream<List<Chat>> messageRequestsStream() =>
      _chatListQueryInputs().switchMap(
        (input) =>
            createSingleItemStream<List<Chat>, XmppDatabase>(
              watchFunction: (db) async => db.watchMessageRequests(
                unknownSenderPolicy: input.policy,
                ownedSenderAddresses: input.ownedSenderAddresses,
                requestPlacements: input.placements,
              ),
            ).map(
              (items) => List<Chat>.unmodifiable(
                items.map(
                  (chat) => _resolveMessageRequest(
                    _applyStoredChatSettingsFrom(chat, input.states),
                    input.policy,
                  ),
                ),
              ),
            ),
      );

  Stream<ChatUnreadCounts> chatUnreadCountsStream() =>
      _chatListQueryInputs().switchMap(
        (input) => createSingleItemStream<ChatUnreadCounts, XmppDatabase>(
          watchFunction: (db) async => db.watchChatUnreadCounts(
            unknownSenderPolicy: input.policy,
            ownedSenderAddresses: input.ownedSenderAddresses,
            requestPlacements: input.placements,
          ),
        ),
      );

  Stream<List<Chat>> allChatsStream() => _withStoredChatSettings(
    createPaginatedStream<Chat, XmppDatabase>(
      watchFunction: (db) async => db.watchAllChats(),
      getFunction: (db) => db.getAllChats(),
    ),
  );

  Stream<EmailMessageView?> emailMessageStream({
    required String chatId,
    required String stanzaId,
  }) =>
      createSingleItemStream<EmailMessageView?, XmppDatabase>(
        watchFunction: (db) async =>
            db.watchEmailMessage(chatId: chatId, stanzaId: stanzaId),
      ).asyncMap((view) async {
        if (view == null) return null;
        final chat = await applyStoredChatSettings(view.chat);
        if (chat == null) return null;
        return view.withChatSettings(chat);
      });

  Stream<List<SpamListEntry>> spamEntriesStream() =>
      createSingleItemStream<List<SpamListEntry>, XmppDatabase>(
        watchFunction: (db) async => db.watchSpamEntries(),
      );

  Stream<List<String>> chatAccountJidsStream() =>
      createSingleItemStream<List<String>, XmppDatabase>(
        watchFunction: (db) async => db.watchChatAccountJids(),
      );

  Future<List<Chat>> allChats() async {
    final chats = await applyStoredChatSettingsToList(
      await _dbOpReturning<XmppDatabase, List<Chat>>((db) => db.getAllChats()),
    );
    return sortChats(chats);
  }

  Future<List<Chat>?> preloadChatList({
    int limit = _defaultChatPreloadLimit,
  }) async {
    if (limit <= _chatPreloadDisabledLimit) return null;
    List<Chat> chats;
    try {
      chats = await applyStoredChatSettingsToList(
        await _dbOpReturning<XmppDatabase, List<Chat>>(
          (db) => db.getChats(start: _chatPreloadStart, end: limit),
        ),
      );
    } on XmppAbortedException {
      return null;
    }
    return _cacheSortedChatList(chats: chats, limit: limit);
  }

  Stream<List<Chat>> unreadChatsForFolderBadgesStream() =>
      _withStoredChatSettings(
        createSingleItemStream<List<Chat>, XmppDatabase>(
          watchFunction: (db) async {
            final stream = db.watchUnreadChatsForFolderBadges();
            final initial = await db.getUnreadChatsForFolderBadges();
            return stream.startWith(initial);
          },
        ),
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

  Stream<Chat?> chatStream(String jid) => _withStoredChatSetting(
    createSingleItemStream<Chat?, XmppDatabase>(
      watchFunction: (db) async => db.watchChat(jid),
    ),
  );

  Stream<List<String>> typingParticipantsStream(String jid) {
    return _typingSessionFor(jid, create: true)!.stream;
  }

  @override
  Future<void> _reset() async {
    _ownedAddressesPrincipal = null;
    _linkedSenderAddresses.clear();
    await _conversationMetadataSubscription?.cancel();
    _conversationMetadataSubscription = null;
    _conversationMetadataOperations = AsyncQueue();
    for (final session in _typingParticipantSessions.values.toList(
      growable: false,
    )) {
      session.dispose();
    }
    _typingParticipantSessions.clear();
    _pendingConversationIndexSeeds.clear();
    _conversationIndexSnapshotEpoch = null;
    _conversationAnnotationsSnapshotEpoch = null;
    _conversationIndexLoginSync = null;
    _conversationIndexLoginSyncEpoch = null;
    _chatSettingsLoginSync = null;
    _chatSettingsLoginSyncEpoch = null;
    _chatSettingsSnapshotEpoch = null;
    _chatSettingsSourceId = null;
    _chatSettingsLocalOperations = AsyncQueue();
    _chatSettingsSyncOperations = AsyncQueue();
    await super._reset();
  }

  void clearTypingParticipants(String jid) {
    _typingSessionFor(jid)?.clear();
  }

  void _trackTypingParticipant({
    required String chatId,
    required String participantId,
    required mox.ChatState state,
  }) {
    final myBare = _myJid?.toBare().toString();
    final senderBare = _safeBareJid(participantId);
    if (senderBare != null && senderBare == myBare) {
      return;
    }
    _typingSessionFor(
      chatId,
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
    required String chatId,
    required mox.ChatState state,
  }) async {
    if (_isLocalOnlyChatJid(chatId)) {
      return;
    }
    final chat = await applyStoredChatSettings(
      await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getChat(chatId)),
    );
    if (chat == null || chat.isMessageRequest || chat.spam) return;
    try {
      await _sendChatState(chatId: chatId, state: state);
    } on XmppMessageException {
      return;
    }
  }

  Future<void> sendTyping({
    required String chatId,
    required bool typing,
  }) async {
    await sendChatState(
      state: typing ? mox.ChatState.composing : mox.ChatState.paused,
      chatId: chatId,
    );
  }

  Future<void> _sendChatStateForChat({
    required Chat? chat,
    required mox.ChatState state,
  }) async {
    if (chat == null ||
        chat.archived ||
        chat.isDetachedArchive ||
        chat.defaultTransport.isEmail) {
      return;
    }
    await sendChatState(chatId: chat.chatId, state: state);
  }

  Future<void> openChat(String jid) async {
    final existingBeforeOpen = await _dbOpReturning<XmppDatabase, Chat?>((
      db,
    ) async {
      final chat = await db.getChat(jid);
      if (chat == null ||
          !chat.defaultTransport.isEmail ||
          chat.unreadCount > 0) {
        return chat;
      }
      return chat.copyWith(
        unreadCount: await db.countUnreadMessagesForChat(jid),
      );
    });
    stageOpenChatUnreadBoundarySeed(
      chatId: jid,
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

  Future<Chat> ensurePrincipalChatFor(String chatId) async {
    final normalizedChatId = chatId.trim();
    final principalJid = normalizedBareAddressValue(myJid);
    if (normalizedChatId.isEmpty || principalJid == null) {
      throw XmppMessageException();
    }
    return _dbOpReturning<XmppDatabase, Chat>((db) async {
      final sourceChat = await db.getChat(normalizedChatId);
      final owningAccountJid = normalizedBareAddressValue(
        sourceChat?.accountJid,
      );
      final peerJid = normalizedBareAddressValue(sourceChat?.peerJid);
      if (sourceChat == null ||
          sourceChat.type != ChatType.chat ||
          owningAccountJid == null ||
          peerJid == null ||
          sameBareAddress(owningAccountJid, principalJid)) {
        throw XmppMessageException();
      }
      return db.ensureDirectChat(
        accountJid: principalJid,
        peerJid: peerJid,
        transport: sourceChat.defaultTransport,
        lastChangeTimestamp: DateTime.timestamp(),
        provisional: true,
      );
    });
  }

  Future<Chat> ensurePrincipalXmppChatForPeer(String peerJid) async {
    final principalJid = normalizedBareAddressValue(myJid);
    if (principalJid == null) {
      throw XmppMessageException();
    }
    return ensureXmppChatForPeer(accountJid: principalJid, peerJid: peerJid);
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
    await setChatNotificationBehavior(
      jid: jid,
      behavior: muted ? ChatNotificationBehavior.muted : null,
    );
  }

  Future<bool> setChatNotificationPreviewSetting({
    required String jid,
    required NotificationPreviewSetting? setting,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.notificationPreview,
      jid: jid,
      value: setting?.name,
    );
  }

  Future<bool> setChatNotificationBehavior({
    required String jid,
    required ChatNotificationBehavior? behavior,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.notificationBehavior,
      jid: jid,
      value: behavior?.name,
    );
  }

  Future<bool> toggleChatAttachmentAutoDownload({
    required String jid,
    required AttachmentAutoDownload? value,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.attachmentAutoDownload,
      jid: jid,
      value: value?.name,
    );
  }

  Future<bool> setChatEmailRemoteImages({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailImageAutoload,
      jid: jid,
      value: enabled,
    );
  }

  Future<bool> setChatTypingIndicators({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.typingIndicators,
      jid: jid,
      value: enabled,
    );
  }

  Future<bool> setChatEmailReadReceipts({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailReadReceipts,
      jid: jid,
      value: enabled,
    );
  }

  Future<bool> setChatEmailComposerWatermark({
    required String jid,
    required bool? enabled,
  }) async {
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailComposerWatermark,
      jid: jid,
      value: enabled,
    );
  }

  Future<({bool localApplied, bool published})> resetChatSettingOverrides(
    ChatSettingId settingId, {
    Iterable<String> chatIds = const <String>[],
  }) async {
    final operationEpoch = lifecycleEpoch;
    var localApplied = false;
    try {
      final updates = await _chatSettingsLocalOperations.run(() async {
        _requireChatSettingsSession(operationEpoch);
        final targetChatIds = chatIds
            .map((chatId) => chatId.trim())
            .where((chatId) => chatId.isNotEmpty)
            .toSet();
        final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
          (db) => db.getChats(start: 0, end: 0),
        );
        _requireChatSettingsSession(operationEpoch);
        final existing = await applyStoredChatSettingsToList(chats);
        _requireChatSettingsSession(operationEpoch);
        final targets = existing.where((chat) {
          if (targetChatIds.isNotEmpty &&
              !targetChatIds.contains(chat.chatId)) {
            return false;
          }
          if (settingId == ChatSettingId.notificationBehavior) {
            return chat.effectiveNotificationBehavior != null;
          }
          return settingId.syncValueFrom(chat) != null;
        });
        final updates = <({String chatId, String itemId})>[];
        for (final chat in targets) {
          final identity = chat.chatSettingsSyncIdentity;
          if (identity == null) continue;
          await _applyChatSettingsPatch(
            operationEpoch: operationEpoch,
            identity: identity,
            initialCurrent: chat.completeChatSettingsSyncJson,
            patch: <String, dynamic>{settingId.syncKey: null},
          );
          _requireChatSettingsSession(operationEpoch);
          updates.add((chatId: chat.chatId, itemId: identity.itemId));
          localApplied = true;
        }
        return updates;
      });
      _requireChatSettingsSession(operationEpoch);
      if (localApplied && _isForegroundNotificationChatSetting(settingId)) {
        scheduleForegroundNotificationSnapshotPublish();
      }
      final published = await _publishAndConfirmChatSettings({
        for (final update in updates)
          update.itemId: <String, dynamic>{settingId.syncKey: null},
      }, operationEpoch: operationEpoch);
      return (localApplied: localApplied, published: published);
    } on XmppAbortedException {
      return (localApplied: localApplied, published: false);
    }
  }

  Future<bool> _updateLocalChatSetting({
    required ChatSettingId settingId,
    required String jid,
    required Object? value,
  }) async {
    final operationEpoch = lifecycleEpoch;
    try {
      final update = await _chatSettingsLocalOperations.run(() async {
        _requireChatSettingsSession(operationEpoch);
        final normalizedJid = jid.trim();
        if (normalizedJid.isEmpty) return null;
        final chat = await _dbOpReturning<XmppDatabase, Chat?>(
          (db) => db.getChat(normalizedJid),
        );
        _requireChatSettingsSession(operationEpoch);
        final existing = await applyStoredChatSettings(chat);
        _requireChatSettingsSession(operationEpoch);
        if (existing == null) return null;
        final identity = existing.chatSettingsSyncIdentity;
        if (identity == null) return null;
        final updatedState = await _applyChatSettingsPatch(
          operationEpoch: operationEpoch,
          identity: identity,
          initialCurrent: existing.completeChatSettingsSyncJson,
          patch: <String, dynamic>{settingId.syncKey: value},
        );
        return (chatId: existing.chatId, itemId: updatedState.itemId);
      });
      _requireChatSettingsSession(operationEpoch);
      if (update == null) return false;
      if (settingId == ChatSettingId.requestPlacement) {
        scheduleForegroundNotificationSnapshotPublish();
        unawaited(
          fireAndForget(
            () => _publishPendingChatSettings(
              operationEpoch,
              chatIds: {update.chatId},
            ),
            operationName: 'ChatsService.publishRequestPlacement',
          ),
        );
        return true;
      }
      if (_isForegroundNotificationChatSetting(settingId)) {
        scheduleForegroundNotificationSnapshotPublish();
      }
      return await _publishAndConfirmChatSettings({
        update.itemId: <String, dynamic>{settingId.syncKey: value},
      }, operationEpoch: operationEpoch);
    } on XmppAbortedException {
      return false;
    }
  }

  Future<bool> _publishAndConfirmChatSettings(
    Map<String, Map<String, dynamic>> patches, {
    required int operationEpoch,
  }) {
    if (patches.isEmpty) return Future.value(true);
    final publication = protocolActionsReady
        ? _chatSettingsSyncOperations.run(() async {
            _requireChatSettingsSession(operationEpoch);
            if (!protocolActionsReady) return false;
            final published = await _publishChatSettingsItems(
              patches.keys,
              operationEpoch: operationEpoch,
            );
            _requireChatSettingsSession(operationEpoch);
            if (!published) return false;
            final states = await _loadChatSettingsStates();
            _requireChatSettingsSession(operationEpoch);
            return patches.entries.every(
              (entry) =>
                  states[entry.key]?.settings.confirmsPatch(entry.value) ==
                  true,
            );
          })
        : null;
    return _waitForSettingsConfirmation(
      _chatSettingsStatesStream().map((states) {
        if (operationEpoch != lifecycleEpoch || myJid == null) return false;
        for (final entry in patches.entries) {
          final stored = states[entry.key];
          if (stored == null || !stored.settings.confirmsPatch(entry.value)) {
            return null;
          }
        }
        return true;
      }),
      publication: publication,
    );
  }

  bool _isForegroundNotificationChatSetting(ChatSettingId settingId) {
    return settingId == ChatSettingId.notificationPreview ||
        settingId == ChatSettingId.notificationBehavior;
  }

  Future<String> _ensureChatSettingsSourceId(int operationEpoch) async {
    _requireChatSettingsSession(operationEpoch);
    final existing = _chatSettingsSourceId?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final loaded = await _dbOpReturning<XmppStateStore, String?>((store) {
      final raw = store.read(key: _chatSettingsSyncSourceKey)?.toString();
      final normalized = raw?.trim();
      return normalized?.isEmpty == false ? normalized : null;
    });
    _requireChatSettingsSession(operationEpoch);
    if (loaded != null) {
      _chatSettingsSourceId = loaded;
      return loaded;
    }
    final generated = const Uuid().v4();
    final written = await _dbOpReturning<XmppStateStore, bool>(
      (store) => store.write(key: _chatSettingsSyncSourceKey, value: generated),
    );
    _requireChatSettingsSession(operationEpoch);
    if (!written) throw XmppAbortedException();
    _chatSettingsSourceId = generated;
    return generated;
  }

  Future<ChatSettingsPubSubManager?> _chatSettingsManagerForSync(
    int operationEpoch,
  ) async {
    _requireChatSettingsSession(operationEpoch);
    final support = await refreshPubSubSupport();
    _requireChatSettingsSession(operationEpoch);
    final decision = decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'chat settings sync',
    );
    if (!decision.isAllowed) return null;
    return _chatSettingsManager;
  }

  Future<bool> _publishChatSettingsItems(
    Iterable<String> itemIds, {
    required int operationEpoch,
    ChatSettingsPubSubManager? managerOverride,
    bool managerReady = false,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    final targets = itemIds.toSet();
    if (targets.isEmpty) return true;
    final stored = await _loadChatSettingsStates();
    _requireChatSettingsSession(operationEpoch);
    final states = <ChatSettingsSyncState>[];
    for (final itemId in targets) {
      final state = stored[itemId];
      if (state == null) {
        throw StateError('Stored chat settings state is unavailable.');
      }
      states.add(state);
    }
    if (states.isEmpty) return true;
    if (states.any((state) => state.accountJid != null) &&
        _chatSettingsSnapshotEpoch != _bootstrapOperationEpoch) {
      await _syncChatSettingsSnapshot(
        _bootstrapOperationEpoch,
        operationEpoch: operationEpoch,
      );
      _requireChatSettingsSession(operationEpoch);
      final current = await _loadChatSettingsStates();
      _requireChatSettingsSession(operationEpoch);
      var published = true;
      for (final itemId in targets) {
        final state = current[itemId];
        if (state == null) {
          throw StateError('Stored chat settings state is unavailable.');
        }
        if (state.settings.hasPendingPatch) published = false;
      }
      return published;
    }
    return _publishChatSettingsStates(
      states,
      operationEpoch: operationEpoch,
      managerOverride: managerOverride,
      managerReady: managerReady,
    );
  }

  Future<bool> _publishChatSettingsStates(
    Iterable<ChatSettingsSyncState> states, {
    required int operationEpoch,
    ChatSettingsPubSubManager? managerOverride,
    required bool managerReady,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    final sentCurrentByItemId = <String, Map<String, dynamic>>{};
    var published = true;
    final targets = states.map((state) => state.itemId).toSet();
    final stored = await _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      return await _dbOpReturning<
        XmppStateStore,
        Map<String, ChatSettingsSyncState>
      >((store) async {
        final stored = _chatSettingsStatesFromStored(
          store.read(key: _chatSettingsSyncStatesKey),
        );
        var changed = false;
        for (final state in stored.values.toList(growable: false)) {
          if (state.accountJid == null ||
              !sameBareAddress(state.accountJid, myJid)) {
            continue;
          }
          final legacyId = ChatSettingsSyncPayload.itemIdFor(
            addressKey: state.addressKey,
          );
          final legacy = stored[legacyId];
          if (legacy == null ||
              (!targets.contains(state.itemId) &&
                  !targets.contains(legacyId))) {
            continue;
          }
          targets.remove(legacyId);
          targets.add(state.itemId);
          if (!legacy.settings.hasPendingPatch) continue;
          final settings = state.settings.applyLocalPatch({
            ...legacy.settings.pendingPatch,
            ...state.settings.pendingPatch,
          });
          stored[state.itemId] = ChatSettingsSyncState(
            itemId: state.itemId,
            accountJid: state.accountJid,
            addressKey: state.addressKey,
            settings: settings,
          );
          stored[legacyId] = ChatSettingsSyncState(
            itemId: legacy.itemId,
            accountJid: legacy.accountJid,
            addressKey: legacy.addressKey,
            settings: SettingsSyncState(
              current: ChatSettingsSyncPayload.legacySettingsData(
                settings.current,
              ),
              pendingPatch: {
                for (final field in ChatSettingId.syncedSettings)
                  if (field != ChatSettingId.requestPlacement &&
                      settings.pendingPatch.containsKey(field.syncKey))
                    field.syncKey: settings.pendingPatch[field.syncKey],
              },
            ),
          );
          changed = true;
        }
        if (changed &&
            !await store.write(
              key: _chatSettingsSyncStatesKey,
              value: _storedChatSettingsStates(stored),
            )) {
          throw XmppAbortedException();
        }
        return stored;
      });
    });
    _requireChatSettingsSession(operationEpoch);
    for (final itemId in targets) {
      final state = stored[itemId];
      if (state == null) throw XmppAbortedException();
      final sentCurrent = await _sendChatSettingsState(
        state,
        operationEpoch: operationEpoch,
        managerOverride: managerOverride,
        managerReady: managerReady,
      );
      if (sentCurrent != null) {
        if (state.settings.hasPendingPatch) {
          sentCurrentByItemId[state.itemId] = sentCurrent;
        }
        if (state.accountJid != null &&
            sameBareAddress(state.accountJid, myJid)) {
          final legacyId = ChatSettingsSyncPayload.itemIdFor(
            addressKey: state.addressKey,
          );
          if (stored[legacyId]?.settings.hasPendingPatch == true) {
            sentCurrentByItemId[legacyId] = sentCurrent;
          }
        }
      } else {
        published = false;
      }
    }
    await _acknowledgeStoredChatSettingsBatch(
      sentCurrentByItemId,
      operationEpoch: operationEpoch,
    );
    return published;
  }

  Future<Map<String, dynamic>?> _sendChatSettingsState(
    ChatSettingsSyncState state, {
    required int operationEpoch,
    ChatSettingsPubSubManager? managerOverride,
    required bool managerReady,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    if (!protocolActionsReady) return null;
    if (state.accountJid != null &&
        _chatSettingsSnapshotEpoch != _bootstrapOperationEpoch) {
      return null;
    }
    if (!_hasInitializedConnection || !_connection.hasConnectionSettings) {
      return null;
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => _findChatForSettingsState(db, state),
    );
    _requireChatSettingsSession(operationEpoch);
    final conversation = chat == null
        ? null
        : _conversationIndexItemForLocalChat(chat);
    if (chat == null &&
        (!_conversationIndexSnapshotResolved ||
            !_conversationAnnotationsSnapshotResolved)) {
      return null;
    }
    if (conversation != null &&
        !_conversationSettingsSnapshotResolved(conversation)) {
      return null;
    }
    final manager =
        managerOverride ?? await _chatSettingsManagerForSync(operationEpoch);
    _requireChatSettingsSession(operationEpoch);
    if (manager == null) {
      return null;
    }
    final sentCurrent = state.settings.current;
    final legacyValues = ChatSettingsSyncPayload.legacySettingsData(
      sentCurrent,
    );
    final legacyId = ChatSettingsSyncPayload.itemIdFor(
      addressKey: state.addressKey,
    );
    final canonical = manager.cache[state.itemId];
    final legacy = manager.cache[legacyId];
    final metadataManager = conversation?.isDirect == true
        ? conversationIndexManager
        : _conversationAnnotationsManager;
    final cachedConversation = conversation == null
        ? null
        : metadataManager?.cachedForItem(conversation);
    final projectedConversation = chat == null
        ? null
        : _conversationIndexItemWithSettings(chat, {state.itemId: state});
    if (!state.settings.hasPendingPatch &&
        canonical != null &&
        mapEquals(
          ChatSettingsSyncPayload.completeSettingsData(canonical.settings),
          ChatSettingsSyncPayload.completeSettingsData(sentCurrent),
        ) &&
        (state.accountJid == null ||
            !sameBareAddress(state.accountJid, myJid) ||
            (legacy != null &&
                mapEquals(
                  ChatSettingsSyncPayload.completeSettingsData(legacy.settings),
                  legacyValues,
                ))) &&
        (projectedConversation == null ||
            metadataManager == null ||
            (cachedConversation != null &&
                _conversationPreferencesMatch(
                  cachedConversation,
                  projectedConversation,
                )))) {
      return sentCurrent;
    }
    if (!managerReady) {
      await manager.ensureNode();
    }
    _requireChatSettingsSession(operationEpoch);
    final sourceId = await _ensureChatSettingsSourceId(operationEpoch);
    _requireChatSettingsSession(operationEpoch);
    final payload = ChatSettingsSyncPayload(
      accountJid: state.accountJid,
      addressKey: state.addressKey,
      settings: sentCurrent,
      updatedAt: DateTime.timestamp().toUtc(),
      sourceId: sourceId,
    );
    final published = await manager.publishSettings(payload);
    _requireChatSettingsSession(operationEpoch);
    if (!published) {
      return null;
    }
    if (state.accountJid != null && sameBareAddress(state.accountJid, myJid)) {
      final legacy = ChatSettingsSyncPayload(
        accountJid: null,
        addressKey: state.addressKey,
        settings: legacyValues,
        updatedAt: payload.updatedAt,
        sourceId: payload.sourceId,
      );
      if (!await manager.publishSettings(legacy)) return null;
      _requireChatSettingsSession(operationEpoch);
    }
    if (conversation != null &&
        chat != null &&
        (conversation.isDirect
            ? conversationIndexManager != null
            : _conversationAnnotationsManager != null)) {
      final mirrored = await _runConversationMetadataOperation(
        () => _syncConversationIndexMetaForChat(
          chat,
          operationEpoch: operationEpoch,
        ),
      );
      _requireChatSettingsSession(operationEpoch);
      if (!mirrored) return null;
    }
    return sentCurrent;
  }

  Map<String, dynamic> _chatSettingsServerValues(
    ChatSettingsSyncPayload payload,
    Map<String, ChatSettingsSyncPayload> payloads,
  ) {
    if (payload.accountJid == null ||
        !sameBareAddress(payload.accountJid, myJid)) {
      return ChatSettingsSyncPayload.completeSettingsData(payload.settings);
    }
    final legacy =
        payloads[ChatSettingsSyncPayload.itemIdFor(
          addressKey: payload.addressKey,
        )];
    if (legacy == null || legacy.updatedAt.isBefore(payload.updatedAt)) {
      return ChatSettingsSyncPayload.completeSettingsData(payload.settings);
    }
    return ChatSettingsSyncPayload.completeSettingsData({
      ...legacy.settings,
      if (payload.settings.containsKey(ChatSettingId.requestPlacement.syncKey))
        ChatSettingId.requestPlacement.syncKey:
            payload.settings[ChatSettingId.requestPlacement.syncKey],
      for (final field in ChatConversationSetting.values)
        if (payload.settings[field.syncKey] is bool)
          field.syncKey: payload.settings[field.syncKey],
    });
  }

  Future<ChatSettingsSyncState?> _applyChatSettingsSyncUpdate(
    ChatSettingsSyncPayload payload, {
    required int operationEpoch,
    ChatSettingsPubSubManager? managerOverride,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    if (isInternalArchiveStorageJid(payload.addressKey)) {
      final manager = managerOverride ?? _chatSettingsManager;
      await manager?.retractSettings(payload.itemId);
      return null;
    }
    final manager = managerOverride ?? _chatSettingsManager;
    if (manager == null) return null;
    final serverSettings = _chatSettingsServerValues(payload, manager.cache);
    final state = await _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      final current = await _reconcileStoredChatSettings(
        operationEpoch: operationEpoch,
        identity: _chatSettingsIdentityForPayload(payload),
        server: serverSettings,
      );
      await _applyConversationSettingsState(
        current,
        operationEpoch: operationEpoch,
      );
      return current;
    });
    _requireChatSettingsSession(operationEpoch);
    scheduleForegroundNotificationSnapshotPublish();
    return state;
  }

  ChatSettingsSyncIdentity _chatSettingsIdentityForPayload(
    ChatSettingsSyncPayload payload,
  ) {
    final identity = ChatSettingsSyncIdentity(
      accountJid: payload.accountJid,
      addressKey: payload.addressKey,
    );
    if (identity.itemId != payload.itemId) {
      throw const FormatException('Chat settings item ID does not match.');
    }
    return identity;
  }

  Future<void> toggleChatFavorited({
    required String jid,
    required bool favorited,
  }) => _updateConversationSetting(
    chatId: jid,
    field: ChatConversationSetting.favorited,
    value: favorited,
  );

  Future<void> toggleChatArchived({
    required String jid,
    required bool archived,
  }) => _updateConversationSetting(
    chatId: jid,
    field: ChatConversationSetting.archived,
    value: archived,
  );

  Future<void> toggleChatHidden({
    required String jid,
    required bool hidden,
    bool waitForConfirmation = true,
  }) => _updateConversationSetting(
    chatId: jid,
    field: ChatConversationSetting.hidden,
    value: hidden,
    waitForConfirmation: waitForConfirmation,
  );

  @override
  Future<void> _updateConversationSetting({
    required String chatId,
    required ChatConversationSetting field,
    required bool value,
    bool waitForConfirmation = true,
  }) async {
    final operationEpoch = lifecycleEpoch;
    final chat = await _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(chatId),
      );
      _requireChatSettingsSession(operationEpoch);
      if (chat == null) throw XmppAbortedException();
      final patch = <String, dynamic>{field.syncKey: value};
      if (chat.type != ChatType.chat ||
          chat.isDetachedArchive ||
          chat.isAxichatWelcomeThread) {
        final updated = await _dbOpReturning<XmppDatabase, Chat>(
          (db) => _applyConversationSettingsToChat(
            db,
            chat,
            patch,
            operationEpoch: operationEpoch,
          ),
        );
        if (chat.type == ChatType.groupChat && !chat.isDetachedArchive) {
          final item = _conversationIndexItemForLocalChat(updated);
          if (item == null) throw XmppAbortedException();
          final pending = await _pendingConversationIndexPublishes();
          _requireChatSettingsSession(operationEpoch);
          pending.add(item.itemId);
          await _storePendingConversationIndexPublishes(pending);
        }
        return updated;
      }
      final identity = chat.chatSettingsSyncIdentity;
      if (identity == null || identity.accountJid == null) {
        throw StateError(
          'Conversation settings require the stored account and peer.',
        );
      }
      final state = await _applyChatSettingsPatch(
        operationEpoch: operationEpoch,
        identity: identity,
        initialCurrent: chat.completeChatSettingsSyncJson,
        patch: patch,
      );
      await _applyConversationSettingsState(
        state,
        operationEpoch: operationEpoch,
      );
      return chat;
    });
    if (chat.type == ChatType.note ||
        chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread) {
      return;
    }
    if (chat.type == ChatType.groupChat) {
      final publication = _runConversationMetadataOperation(
        () => _syncConversationIndexMetaForChat(
          chat,
          operationEpoch: operationEpoch,
        ),
      );
      if (waitForConfirmation) {
        await _waitForSettingsConfirmation(publication.asStream());
      } else {
        unawaited(
          fireAndForget(() async {
            await publication;
          }, operationName: 'ChatsService.publishConversationSettings'),
        );
      }
      return;
    }
    final identity = chat.chatSettingsSyncIdentity;
    if (identity == null) throw XmppAbortedException();
    if (!waitForConfirmation) {
      unawaited(
        fireAndForget(
          () => _publishPendingChatSettings(
            operationEpoch,
            chatIds: {chat.chatId},
          ),
          operationName: 'ChatsService.publishConversationSettings',
        ),
      );
      return;
    }
    await _publishAndConfirmChatSettings({
      identity.itemId: <String, dynamic>{field.syncKey: value},
    }, operationEpoch: operationEpoch);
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
    return applyStoredChatSettings(
      await _dbOpReturning<XmppDatabase, Chat?>((db) => db.getOpenChat()),
    );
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
      value: responsive,
    );
  }

  Future<void> setChatEncryption({
    required String jid,
    required EncryptionProtocol protocol,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatEncryption(chatId: jid, protocol: protocol),
    );
  }

  Future<void> setChatAlert({
    required String jid,
    required String alert,
  }) async {
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatAlert(chatId: jid, alert: alert),
    );
  }

  Future<void> clearChatAlert({required String jid}) async {
    await _dbOp<XmppDatabase>(
      (db) => db.updateChatAlert(chatId: jid, alert: null),
    );
  }

  Future<void> deleteChat({
    required String jid,
    required ChatDeletionSelection selection,
  }) async {
    if (jid != selection.chatId) throw XmppMessageException();
    await _deleteMessagesLocally(selection, removeChat: true);
  }

  Future<void> deleteChatMessages({required String jid}) async {
    await _deleteMessagesLocally(await captureChatDeletion(jid));
  }

  Future<void> renameChatContact({
    required String jid,
    required String displayName,
  }) async {
    final trimmed = displayName.trim();
    await _dbOp<XmppDatabase>((db) async {
      final chat = await db.getChat(jid);
      if (chat == null) {
        throw XmppContactDirectoryException();
      }
      await db.updateChatContactDisplayName(
        jid: chat.chatId,
        displayName: trimmed.isEmpty ? null : trimmed,
      );
    });
  }

  Future<void> applyConversationIndexItems(List<ConvItem> items) async {
    final operationEpoch = lifecycleEpoch;
    final chatIds = await _runConversationMetadataOperation(
      () => _applyConversationIndexItems(items),
    );
    if (chatIds.isEmpty) return;
    unawaited(
      fireAndForget(
        () => _publishPendingChatSettings(operationEpoch, chatIds: chatIds),
        operationName: 'ChatsService.publishConversationSettings',
      ),
    );
  }

  Future<Set<String>> _applyConversationIndexItems(List<ConvItem> items) {
    final operationEpoch = lifecycleEpoch;
    return _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      final chatIds = <String>{};
      if (items.isEmpty) return chatIds;
      final epoch = _bootstrapOperationEpoch;
      final pending = await _pendingConversationIndexPublishes();
      if (epoch != _bootstrapOperationEpoch) return chatIds;
      final principalJid = normalizedBareAddressValue(myJid);
      if (principalJid == null) return chatIds;
      await _dbOp<XmppDatabase>((db) async {
        for (final item in items) {
          final peer = _conversationIndexPeerForItem(item);
          if (peer == null || peer.isEmpty) continue;
          if ((item.isDirect || item.isGroup) &&
              _isConversationIndexLocalOnlyChatJid(peer)) {
            continue;
          }
          final isSelfChat = item.isDirect && peer == myJid;
          final deletionAccountJid = switch (item.kind) {
            ConvItemKind.direct || ConvItemKind.group => principalJid,
            ConvItemKind.linked => validatedAccountAddress(item.accountJid),
            ConvItemKind.email => null,
          };
          if (deletionAccountJid != null &&
              await db.isConversationDeleted(
                accountJid: deletionAccountJid,
                peerJid: peer,
              ) &&
              await db.getDirectChat(
                    accountJid: deletionAccountJid,
                    peerJid: peer,
                  ) ==
                  null) {
            continue;
          }

          final messageTimestamp = item.lastTimestamp.toUtc();
          var lastChangeCandidate = messageTimestamp;

          Chat? existing;
          if (item.isLinked) {
            final accountJid = normalizedBareAddressValue(item.accountJid);
            if (accountJid == null ||
                sameBareAddress(accountJid, principalJid)) {
              continue;
            }
            existing = await db.getDirectChat(
              accountJid: accountJid,
              peerJid: peer,
            );
            final linkedAccount = await db.getLinkedXmppAccount(
              principalJid: principalJid,
              accountJid: accountJid,
            );
            if (existing == null && linkedAccount == null) continue;
            existing = await db.ensureXmppChat(
              accountJid: accountJid,
              peerJid: peer,
              lastChangeTimestamp: item.lastTimestamp,
            );
          } else {
            existing = await _findConversationIndexChatForItem(db, item);
            if (item.isDirect &&
                existing != null &&
                existing.type == ChatType.chat) {
              existing = await db.ensureXmppChat(
                accountJid: principalJid,
                peerJid: peer,
                lastChangeTimestamp: item.lastTimestamp,
              );
            }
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
            final created = await db.ensureXmppChat(
              accountJid: principalJid,
              peerJid: peer,
              lastChangeTimestamp: lastChangeCandidate,
            );
            final current = await _importConversationSettings(
              db,
              created,
              item,
              operationEpoch: operationEpoch,
              pendingMetadata: pending.contains(item.itemId),
            );
            chatIds.add(current.chatId);
            await db.updateChat(
              chatId: created.chatId,
              changes: ChatsCompanion(
                title: isSelfChat
                    ? const Value('Saved Messages')
                    : const Value.absent(),
                muted: Value(current.muted),
              ),
            );
            continue;
          }

          if (item.isDirect && existing.type != ChatType.chat) continue;
          if (item.isEmail && existing.type != ChatType.chat) {
            continue;
          }
          if (item.isGroup && existing.type != ChatType.groupChat) continue;
          if (item.isLinked && !existing.isLinkedXmppChat(principalJid)) {
            continue;
          }

          if (isSelfChat) {
            final lastVisibleSelfMessage = await db.getLastMessageForChat(
              existing.chatId,
            );
            final lastVisibleSelfTimestamp = lastVisibleSelfMessage?.timestamp
                ?.toUtc();
            if (lastVisibleSelfTimestamp != null &&
                messageTimestamp.isAfter(lastVisibleSelfTimestamp)) {
              lastChangeCandidate = lastVisibleSelfTimestamp;
            }
          }

          final target = await _importConversationSettings(
            db,
            existing,
            item,
            operationEpoch: operationEpoch,
            pendingMetadata: pending.contains(item.itemId),
          );
          chatIds.add(target.chatId);

          final effectiveLastChange = isSelfChat
              ? lastChangeCandidate
              : (lastChangeCandidate.isAfter(target.lastChangeTimestamp)
                    ? lastChangeCandidate
                    : target.lastChangeTimestamp);
          final desiredContactJid = item.isEmail ? null : peer;

          final shouldUpdateMuted = existing.muted != target.muted;
          final shouldUpdateTimestamp =
              effectiveLastChange != target.lastChangeTimestamp;
          final shouldUpdateContactJid =
              desiredContactJid != null &&
              target.contactJid != desiredContactJid;
          final shouldNormalizeSelfTitle =
              isSelfChat &&
              target.contactDisplayName?.trim().isNotEmpty != true &&
              target.title.trim() != 'Saved Messages';

          if (!shouldUpdateMuted &&
              !shouldUpdateTimestamp &&
              !shouldUpdateContactJid &&
              !shouldNormalizeSelfTitle) {
            continue;
          }

          await db.updateConversationIndexChatMeta(
            jid: target.chatId,
            lastChangeTimestamp: effectiveLastChange,
            muted: target.muted,
            contactJid: desiredContactJid,
            title: shouldNormalizeSelfTitle ? 'Saved Messages' : null,
            replaceLastChangeTimestamp: shouldNormalizeSelfTitle,
            markDirectXmppCapable: item.isDirect,
          );
          if (shouldUpdateTimestamp) {
            await db.repairChatSummaryFromMessages(
              target.chatId,
              clearStaleLastMessage: true,
            );
          }
        }
      }, awaitDatabase: true);
      scheduleForegroundNotificationSnapshotPublish();
      return chatIds;
    });
  }

  Future<void> applyConversationIndexSnapshot(
    ({List<ConvItem> items, bool isSuccess, bool isComplete}) snapshot, {
    ({List<ConvItem> items, bool isSuccess, bool isComplete})?
    annotationsSnapshot,
  }) => _runConversationMetadataOperation(
    () => _applyConversationIndexSnapshot(
      snapshot,
      annotationsSnapshot: annotationsSnapshot,
    ),
  );

  Future<void> _applyConversationIndexSnapshot(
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
      _conversationAnnotationsSnapshotEpoch = _bootstrapOperationEpoch;
    }
    final combinedItems = <ConvItem>[...items, ...annotationItems];
    await _applyConversationIndexItems(combinedItems);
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
      _conversationIndexSnapshotEpoch = _bootstrapOperationEpoch;
      await _flushPendingConversationIndexSeeds();
    }
    await _flushPendingConversationIndexPublishes();
  }

  Future<void> _queueMissingLocalConversationIndexSeeds(
    List<ConvItem> items, {
    required Set<ConvItemKind> kinds,
  }) async {
    final knownItemIds = items.map((item) => item.itemId).toSet();
    final localMissingItemIds = await _dbOpReturning<XmppDatabase, Set<String>>(
      (db) async {
        final chats = await db.getAllChats();
        final itemIds = <String>{};
        for (final chat in chats) {
          final item = _conversationIndexItemForLocalChat(
            chat,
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
    await _dbOp<XmppDatabase>((db) async {
      final chats = await db.getAllChats();
      for (final chat in chats) {
        final identity = _conversationIndexIdentityForLocalChat(
          chat,
          excludeSelf: true,
        );
        if (identity == null || identity.kind != ConvItemKind.direct) continue;
        if (chat.chatSettingsSyncIdentity?.accountJid != null) continue;
        if (knownPeers.contains(identity.peer)) continue;
        if (chat.archived) continue;
        await db.markChatArchived(jid: chat.chatId, archived: true);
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
      if (existing.chatSettingsSyncIdentity?.accountJid != null) return;
      if (existing.archived) return;
      await db.markChatArchived(jid: existing.chatId, archived: true);
    }, awaitDatabase: true);
  }

  Future<bool> _syncConversationIndexMetaForChat(
    Chat chat, {
    required int operationEpoch,
  }) async {
    _requireChatSettingsSession(operationEpoch);
    final epoch = _bootstrapOperationEpoch;
    final item = await _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      if (epoch != _bootstrapOperationEpoch) return null;
      final current = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(chat.chatId),
      );
      if (current == null) return null;
      final states = await _loadChatSettingsStates();
      final item = _conversationIndexItemWithSettings(current, states);
      _requireChatSettingsSession(operationEpoch);
      if (item == null || epoch != _bootstrapOperationEpoch) return null;
      if (_applyStoredChatSettingsFrom(
        current,
        states,
      ).chatSettingsPendingPatch.isNotEmpty) {
        final pending = await _pendingConversationIndexPublishes();
        _requireChatSettingsSession(operationEpoch);
        if (epoch != _bootstrapOperationEpoch) return null;
        pending.add(item.itemId);
        await _storePendingConversationIndexPublishes(pending);
      }
      return item;
    });
    _requireChatSettingsSession(operationEpoch);
    if (item == null ||
        epoch != _bootstrapOperationEpoch ||
        !protocolActionsReady ||
        !_conversationSettingsSnapshotResolved(item)) {
      return false;
    }
    final manager = item.isDirect
        ? await _conversationIndexManagerForSync()
        : await _conversationAnnotationsManagerForSync();
    _requireChatSettingsSession(operationEpoch);
    if (manager == null || epoch != _bootstrapOperationEpoch) return false;
    final cached = manager.cachedForItem(item);
    final lastTimestamp = cached?.lastTimestamp ?? item.lastTimestamp.toUtc();
    final published = await manager.upsert(
      item.copyWith(
        lastTimestamp: lastTimestamp,
        lastId: item.isEmail ? null : cached?.lastId,
      ),
    );
    _requireChatSettingsSession(operationEpoch);
    if (epoch != _bootstrapOperationEpoch) return false;
    if (published && !item.isDirect) {
      await conversationIndexManager?.retract(item.itemId);
    }
    _requireChatSettingsSession(operationEpoch);
    if (published) {
      await _chatSettingsLocalOperations.run(() async {
        _requireChatSettingsSession(operationEpoch);
        if (epoch != _bootstrapOperationEpoch) return;
        final current = await _dbOpReturning<XmppDatabase, Chat?>(
          (db) => db.getChat(chat.chatId),
        );
        if (current == null) return;
        final states = await _loadChatSettingsStates();
        final latest = _conversationIndexItemWithSettings(current, states);
        if (latest == null || !_conversationPreferencesMatch(item, latest)) {
          return;
        }
        final remaining = await _pendingConversationIndexPublishes();
        _requireChatSettingsSession(operationEpoch);
        if (epoch != _bootstrapOperationEpoch) return;
        if (remaining.remove(item.itemId)) {
          await _storePendingConversationIndexPublishes(remaining);
        }
      });
    }
    return published;
  }

  Future<T> _runConversationMetadataOperation<T>(
    Future<T> Function() operation,
  ) {
    final epoch = lifecycleEpoch;
    return _conversationMetadataOperations.run(() async {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      return await operation();
    });
  }

  Future<Set<String>> _pendingConversationIndexPublishes() async =>
      await _dbOpReturning<XmppStateStore, Set<String>>((store) {
        final raw = store.read(key: _conversationIndexPendingPublishesKey);
        if (raw == null) return <String>{};
        return (raw as List).cast<String>().toSet();
      });

  Future<void> _storePendingConversationIndexPublishes(
    Set<String> itemIds,
  ) async => await _dbOpReturning<XmppStateStore, void>((store) async {
    final written = await store.write(
      key: _conversationIndexPendingPublishesKey,
      value: itemIds.toList(growable: false),
    );
    if (!written) throw XmppAbortedException();
  });

  Future<void> _flushPendingConversationIndexPublishes() async {
    final epoch = lifecycleEpoch;
    for (final itemId in await _pendingConversationIndexPublishes()) {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => _findLocalConversationIndexChatByItemId(db, itemId),
      );
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      if (chat != null) {
        await _syncConversationIndexMetaForChat(chat, operationEpoch: epoch);
      }
    }
  }

  Future<void> _watchConversationMetadata(XmppDatabase db, int epoch) async {
    final operationEpoch = lifecycleEpoch;
    await _conversationMetadataSubscription?.cancel();
    if (_bootstrapRunAborted(epoch)) return;
    var previous = <String>{};
    _conversationMetadataSubscription = db
        .watchDirectChatIds()
        .asyncMap((chatIds) async {
          try {
            final current = chatIds.toSet();
            final added = current.difference(previous);
            previous = current;
            for (final chatId in added) {
              if (_bootstrapRunAborted(epoch)) return;
              await _runConversationMetadataOperation(() async {
                if (_bootstrapRunAborted(epoch)) return;
                final chat = await _dbOpReturning<XmppDatabase, Chat?>(
                  (db) => db.getChat(chatId),
                );
                if (chat == null) return;
                final item = _conversationIndexItemForLocalChat(chat);
                if (item == null) return;
                final cached = item.isDirect
                    ? conversationIndexManager?.cachedForItem(item)
                    : _conversationAnnotationsManager?.cachedForItem(item);
                if (cached != null) {
                  await _applyConversationIndexItems([cached]);
                }
                await _applyCachedMessageCollectionsForChat(chat);
                await _enqueueConversationIndexSeed(chatId);
              });
              await _applyStoredConversationSettings(
                chatId: chatId,
                operationEpoch: operationEpoch,
              );
              await _publishPendingChatSettings(
                operationEpoch,
                chatIds: {chatId},
              );
            }
          } on XmppAbortedException {
            return;
          }
        })
        .listen(null);
  }

  @override
  Future<void> _seedConversationIndexForDirectChatCreation(String jid) =>
      _runConversationMetadataOperation(
        () => _enqueueConversationIndexSeed(jid),
      );

  Future<void> _enqueueConversationIndexSeed(String jid) async {
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(jid.trim()),
    );
    if (chat == null) return;
    final item = _conversationIndexItemWithSettings(
      chat,
      await _loadChatSettingsStates(),
    );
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

    final item = _conversationIndexItemWithSettings(
      chat,
      await _loadChatSettingsStates(),
    );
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
    required String accountJid,
  }) async {
    final normalizedAccountJid = normalizedBareAddressValue(accountJid);
    final manager = _conversationAnnotationsManager;
    if (normalizedAccountJid == null || manager == null) return;
    final items = manager.cachedItems
        .where(
          (item) =>
              item.isLinked &&
              sameBareAddress(item.accountJid, normalizedAccountJid),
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
    final principalJid = normalizedBareAddressValue(myJid);
    if (principalJid == null) return null;
    if (item.isLinked) {
      final accountJid = normalizedBareAddressValue(item.accountJid);
      if (accountJid == null) return null;
      return db.getDirectChat(accountJid: accountJid, peerJid: peer);
    }
    if (item.isEmail) {
      final String accountJid;
      if (item.accountJid == null) {
        accountJid = principalJid;
      } else {
        final address = MessageTransport.email.addressKey(item.accountJid);
        if (address == null ||
            sameNormalizedAddressValue(address, principalJid)) {
          return null;
        }
        accountJid = address;
      }
      return db.getDirectChat(accountJid: accountJid, peerJid: peer);
    }
    if (item.isDirect) {
      final existing = await db.getDirectChat(
        accountJid: principalJid,
        peerJid: peer,
      );
      if (existing != null &&
          existing.type == ChatType.chat &&
          !existing.archived &&
          !existing.isDetachedArchive) {
        return existing;
      }
    }

    final chats = await db.getAllChats();
    final candidates = <Chat>[];
    for (final chat in chats) {
      final identity = _conversationIndexIdentityForLocalChat(chat);
      if (identity == null) continue;
      if (identity.kind != item.kind) continue;
      if (identity.peer != peer) continue;
      candidates.add(chat);
    }
    if (candidates.isEmpty) return null;
    candidates.sort(compareChatsByLastChangeTimestamp);
    return candidates.firstWhere(
      (chat) => !chat.archived && !chat.isDetachedArchive,
      orElse: () => candidates.first,
    );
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
    bool excludeSelf = false,
  }) {
    if (chat.provisional) return null;
    final identity = _conversationIndexIdentityForLocalChat(
      chat,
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
        accountJid: identity.accountJid,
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
        linkedAccountBare: mox.JID.fromString(identity.accountJid!).toBare(),
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
        mutedUntil: mutedUntil,
      ),
    };
  }

  ({ConvItemKind kind, String peer, String? accountJid})?
  _conversationIndexIdentityForLocalChat(
    Chat chat, {
    bool excludeSelf = false,
  }) {
    if (chat.type == ChatType.note) return null;
    if (chat.type == ChatType.chat && chat.defaultTransport.isEmail) {
      final peer = _normalizeEmailConversationPeer(chat.peerJid);
      final accountJid = MessageTransport.email.addressKey(chat.accountJid);
      final principalJid = validatedBareAddress(myJid)?.toLowerCase();
      if (peer == null || accountJid == null || principalJid == null) {
        return null;
      }
      return (
        kind: ConvItemKind.email,
        peer: peer,
        accountJid: accountJid == principalJid ? null : accountJid,
      );
    }
    if (chat.type == ChatType.chat) {
      if (!chat.defaultTransport.isXmpp) return null;
      final peerJid = chat.peerJid;
      if (peerJid == null) return null;
      final normalized = _normalizeBareChatJid(peerJid);
      if (normalized == null || normalized.isEmpty) return null;
      if (_isConversationIndexLocalOnlyChatJid(normalized)) return null;
      final accountJid = normalizedBareAddressValue(chat.accountJid);
      final principalJid = normalizedBareAddressValue(myJid);
      if (accountJid == null || principalJid == null) return null;
      if (excludeSelf && normalized == principalJid) return null;
      if (!sameBareAddress(accountJid, principalJid)) {
        return (
          kind: ConvItemKind.linked,
          peer: normalized,
          accountJid: accountJid,
        );
      }
      return (kind: ConvItemKind.direct, peer: normalized, accountJid: null);
    }
    if (chat.type == ChatType.groupChat) {
      final peerJid = chat.peerJid;
      if (peerJid == null) return null;
      final normalized = _normalizeBareChatJid(peerJid);
      if (normalized == null || normalized.isEmpty) return null;
      if (_isConversationIndexLocalOnlyChatJid(normalized)) return null;
      return (kind: ConvItemKind.group, peer: normalized, accountJid: null);
    }
    return null;
  }

  String? _normalizeEmailConversationPeer(String? address) {
    return MessageTransport.email.addressKey(address);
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
      isInternalArchiveStorageJid(jid) ||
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

extension ChatSpamActions on XmppBase {
  bool canManageChatBlock(Chat chat) {
    final accountJid = chat.defaultTransport.isEmail
        ? validatedEmailAddress(chat.accountJid)
        : validatedBareAddress(chat.accountJid);
    final peerJid = chat.defaultTransport.isEmail
        ? validatedEmailAddress(chat.peerJid)
        : validatedBareAddress(chat.peerJid);
    final principalJid = validatedBareAddress(myJid);
    return chat.type == ChatType.chat &&
        !chat.isDetachedArchive &&
        !chat.isAxichatWelcomeThread &&
        !chat.isAxiImServerAnnouncementThread &&
        accountJid != null &&
        peerJid != null &&
        principalJid != null &&
        chat.accountJid == accountJid &&
        chat.peerJid == peerJid &&
        !peerJid.isDeltaPlaceholderJid &&
        (chat.defaultTransport.isEmail ||
            accountJid == principalJid ||
            linkedBlockingManager(accountJid)?.ready == true) &&
        accountJid != peerJid;
  }
}
