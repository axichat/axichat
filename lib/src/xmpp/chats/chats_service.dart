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
      (db) => db.getAllChats(includePreviews: false),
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

  Chat _resolveMessageRequest(
    Chat chat,
    UnknownSenderPolicy policy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses,
  ) {
    final ownedSender =
        ownedSenderAddresses[chat.defaultTransport]?.contains(chat.peerJid) ==
        true;
    return chat.copyWith(
      ownedSender: ownedSender,
      isMessageRequest:
          chat.type == ChatType.chat &&
          !chat.savedContact &&
          !chat.spam &&
          !chat.isAxiImServerAnnouncementThread &&
          (chat.accountJid == null || chat.accountJid != chat.peerJid) &&
          switch (chat.requestPlacement) {
            ChatRequestPlacement.requests => true,
            ChatRequestPlacement.chats => false,
            null =>
              !ownedSender &&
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
      final identity = chat.chatSettingsSyncIdentity;
      if (identity == null) return;
      final patch = {
        ChatSettingId.requestPlacement.syncKey: ChatRequestPlacement.chats.name,
      };
      await _saveLocalChatFields(identity, patch, operationEpoch);
      if (operationEpoch == lifecycleEpoch &&
          chat.isMessageRequest &&
          canEditSettingsForChat(chat)) {
        fireAndForget(
          () => _saveChatSettings(chat, identity, patch, operationEpoch),
          operationName: 'accept message request after send',
        );
      }
    } on XmppAbortedException {
      return;
    } on XmppUnknownException catch (error, stackTrace) {
      final cause = error.wrapped;
      if (cause is! FileSystemException &&
          cause is! SqliteException &&
          !(cause is DriftRemoteException &&
              cause.remoteCause is SqliteException)) {
        rethrow;
      }
      _chatsLog.warning(
        'Could not save conversation placement after sending.',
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

  Future<Map<String, ChatSettingsSyncState>> _loadChatSettingsStates({
    Chat? only,
  }) => _dbOpReturning<XmppStateStore, Map<String, ChatSettingsSyncState>>((
    store,
  ) {
    final raw = store.read(key: _chatSettingsSyncStatesKey);
    if (only == null || raw is! Map) return _chatSettingsStatesFromStored(raw);
    final identity = only.chatSettingsSyncIdentity;
    if (identity == null) return const {};
    final entry = _storedChatSettingsResolution(identity, raw);
    if (entry == null) return const {};
    return _chatSettingsStatesFromStored({entry.identity.itemId: entry.state});
  });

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
    required int operationEpoch,
    String? chatId,
  }) => _chatSettingsLocalOperations.run(() async {
    _requireChatSettingsSession(operationEpoch);
    await _dbOpReturning<XmppDatabase, void>((db) async {
      final List<Chat> chats;
      if (chatId == null) {
        chats = await db.getAllChats(includePreviews: false);
      } else {
        final chat = await db.getChat(chatId, includeListDetails: false);
        if (chat == null) return;
        chats = [chat];
      }
      _requireChatSettingsSession(operationEpoch);
      final states = await _loadChatSettingsStates(
        only: chatId == null ? null : chats.single,
      );
      _requireChatSettingsSession(operationEpoch);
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

  Future<Chat> _importConversationSettings(
    XmppDatabase db,
    Chat chat,
    ConvItem item, {
    required int operationEpoch,
  }) async {
    final identity = chat.chatSettingsSyncIdentity;
    if (identity == null || identity.accountJid == null) {
      throw XmppAbortedException();
    }
    final states = await _loadChatSettingsStates(only: chat);
    _requireChatSettingsSession(operationEpoch);
    final stored = _storedChatSettingsResolution(identity, states)?.state;
    final conversationSettings = <String, dynamic>{
      ChatConversationSetting.favorited.syncKey: item.pinned,
      ChatConversationSetting.archived.syncKey: item.archived,
      if (item.hidden != null)
        ChatConversationSetting.hidden.syncKey: item.hidden,
    };
    if (chat.type == ChatType.groupChat) {
      chat = await _applyConversationSettingsToChat(
        db,
        chat,
        conversationSettings,
        operationEpoch: operationEpoch,
      );
    }
    final projected = _applyStoredChatSettingsFrom(chat, states);
    final imported = <String, dynamic>{
      if (chat.type == ChatType.chat) ...conversationSettings,
    };
    final patch = <String, dynamic>{
      for (final entry in imported.entries)
        if (stored?.settings.pendingPatch.containsKey(entry.key) != true &&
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
  ) => _resolveMessageRequest(
    _applyChatOverrides(chat, states),
    _unknownSenderPolicy,
    _ownedSenderAddresses,
  );

  Chat _applyChatOverrides(
    Chat chat,
    Map<String, ChatSettingsSyncState> states,
  ) {
    final chatIdentity = chat.chatSettingsSyncIdentity;
    if (chatIdentity == null) return chat;
    final resolution = _storedChatSettingsResolution(chatIdentity, states);
    if (resolution == null) return chat;
    final identity = resolution.identity;
    final stored = resolution.state;
    if (stored.accountJid != identity.accountJid ||
        stored.addressKey != identity.addressKey) {
      throw StateError('Stored chat settings identity changed.');
    }
    var projected = chat;
    for (final settingId in ChatSettingId.values) {
      if (stored.settings.current.containsKey(settingId.syncKey)) {
        projected = settingId.applyOverrideValue(
          projected,
          stored.settings.current[settingId.syncKey],
        );
      }
    }
    return projected.copyWith(
      chatSettingsPendingPatch: {...stored.settings.pendingPatch}
        ..removeWhere((key, _) => ChatSettingId.deviceOnlyKeys.contains(key)),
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

  ({ChatSettingsSyncIdentity identity, T state})? _storedChatSettingsResolution<
    T
  >(ChatSettingsSyncIdentity identity, Map<Object?, T> states) {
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
  ) {
    final addresses = _ownedSenderAddresses;
    return List<Chat>.unmodifiable(
      chats.map(
        (chat) => _resolveMessageRequest(
          _applyChatOverrides(chat, states),
          _unknownSenderPolicy,
          addresses,
        ),
      ),
    );
  }

  Chat Function(Chat) _chatListProjection(
    Map<String, ChatSettingsSyncState> states,
    UnknownSenderPolicy policy,
    Map<MessageTransport, Set<String>> addresses,
  ) {
    final projected = Expando<Chat>();
    return (Chat chat) => projected[chat] ??= _resolveMessageRequest(
      _applyChatOverrides(chat, states),
      policy,
      addresses,
    );
  }

  Stream<List<Chat>> _withStoredChatSettings(Stream<List<Chat>> chats) =>
      chats.combineLatest(
        _chatSettingsStatesStream().combineLatest(
          _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
          (states, policy) =>
              _chatListProjection(states, policy, _ownedSenderAddresses),
        ),
        (items, project) => List<Chat>.unmodifiable(items.map(project)),
      );

  Stream<Chat?> _withStoredChatSetting(Stream<Chat?> chats) => chats
      .combineLatest(
        _chatSettingsStatesStream(),
        (chat, states) =>
            chat == null ? null : _applyChatOverrides(chat, states),
      )
      .combineLatest(
        _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
        (chat, policy) => chat == null
            ? null
            : _resolveMessageRequest(chat, policy, _ownedSenderAddresses),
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
      return items.combineLatest(
        chatStream(trimmedChatId),
        (gallery, chat) => List<AttachmentGalleryItem>.unmodifiable(
          gallery.map(
            (item) => AttachmentGalleryItem(
              message: item.message,
              metadata: item.metadata,
              chat: chat,
            ),
          ),
        ),
      );
    }
    return items.combineLatest(
      _chatSettingsStatesStream().combineLatest(
        _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
        (states, _) => states,
      ),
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
    return _applyStoredChatSettingsFrom(
      chat,
      await _loadChatSettingsStates(only: chat),
    );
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
    try {
      final db = await database;
      await db.transaction(() async {
        final chat = await db.getStoredChat(_signupWelcomeChatJid);
        final message = await db.getMessageByStanzaID(
          welcomeStanzaId,
          chatId: _signupWelcomeChatJid,
        );
        if (chat == null) {
          if (!allowInsert || message != null) return;
          final timestamp = DateTime.timestamp();
          await db.createChat(
            Chat(
              chatId: _signupWelcomeChatJid,
              accountJid: accountJid,
              peerJid: _signupWelcomeChatJid,
              title: title,
              type: ChatType.chat,
              lastChangeTimestamp: timestamp,
              contactDisplayName: title,
              contactJid: _signupWelcomeChatJid,
            ),
          );
          await db.saveMessage(
            Message(
              stanzaID: welcomeStanzaId,
              senderJid: _signupWelcomeChatJid,
              chatId: _signupWelcomeChatJid,
              body: body,
              timestamp: timestamp,
              acked: true,
              received: true,
              displayed: true,
            ),
            selfJid: accountJid,
          );
          return;
        }
        if (chat.accountJid != accountJid ||
            !chat.isAxichatWelcomeThread ||
            !chat.transport.isXmpp ||
            chat.type != ChatType.chat ||
            message == null ||
            message.senderJid != _signupWelcomeChatJid ||
            message.isEmailBacked ||
            message.retracted) {
          return;
        }
        if (message.body != body || message.htmlBody != null) {
          await db.updateMessage(message.copyWith(body: body, htmlBody: null));
        }
        if (chat.title != title ||
            chat.contactDisplayName != title ||
            chat.contactJid != _signupWelcomeChatJid ||
            chat.encryptionProtocol != EncryptionProtocol.none) {
          await db.updateChat(
            chatId: chat.chatId,
            changes: ChatsCompanion(
              title: Value(title),
              contactDisplayName: Value(title),
              contactJid: const Value(_signupWelcomeChatJid),
              encryptionProtocol: const Value(EncryptionProtocol.none),
            ),
          );
        }
      });
    } on Exception catch (error, stackTrace) {
      _chatsLog.warning(
        'Failed to sync signup welcome chat',
        error,
        stackTrace,
      );
    }
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    final operationEpoch = lifecycleEpoch;
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _conversationIndexBootstrapOperationName,
        finishAfterManualRefresh: true,
        priority: 1,
        startAfter: const [
          _chatSettingsBootstrapOperationName,
          _mucBookmarksBootstrapOperationName,
        ],
        lane: 'conversationIndex',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _conversationIndexBootstrapOperationName,
        run: () async {
          if (conversationIndexManager?.coversStream(
                    _bootstrapOperationEpoch,
                  ) !=
                  true ||
              _conversationAnnotationsManager?.coversStream(
                    _bootstrapOperationEpoch,
                  ) !=
                  true) {
            await syncConversationIndexSnapshot();
          }
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _chatSettingsBootstrapOperationName,
        finishAfterManualRefresh: true,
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
          if (_connection.getManager<ChatSettingsPubSubManager>()?.coversStream(
                _bootstrapOperationEpoch,
              ) !=
              true) {
            await syncChatSettingsSnapshot(retryUnresolved: true);
          }
        },
      ),
    );
    manager
      ..registerHandler<InboundChatStateEvent>((event) async {
        _typingSessionFor(
          event.chatId,
          create: true,
        )!.track(participantId: event.participantId, state: event.state);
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
            await _applyChatSettingsSyncUpdate(
              event.payload,
              operationEpoch: operationEpoch,
              managerOverride: manager,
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
    final task = _runConversationMetadataOperation(
      () => _syncConversationIndexSnapshot(syncEpoch),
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
      final revision = manager.nodeSession.subscriptionRevision;
      final snapshot = await manager.fetchAllWithStatus();
      final annotationsManager = _conversationAnnotationsManager;
      ({List<ConvItem> items, bool isSuccess, bool isComplete})?
      annotationsSnapshot;
      int? annotationRevision;
      if (annotationsManager != null) {
        await annotationsManager.ensureNode();
        await annotationsManager.subscribe();
        annotationRevision =
            annotationsManager.nodeSession.subscriptionRevision;
        annotationsSnapshot = await annotationsManager.fetchAllWithStatus();
      }
      if (_bootstrapRunAborted(syncEpoch)) {
        throw XmppAbortedException();
      }
      await _applyConversationIndexSnapshot(
        snapshot,
        annotationsSnapshot: annotationsSnapshot,
      );
      if (snapshot.isComplete) manager.recordCoverage(syncEpoch, revision);
      if (annotationsSnapshot?.isComplete == true &&
          annotationRevision != null) {
        annotationsManager?.recordCoverage(syncEpoch, annotationRevision);
      }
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

  Future<List<ChatSettingsSyncPayload>> syncChatSettingsSnapshot({
    bool retryUnresolved = false,
  }) async {
    final operationEpoch = lifecycleEpoch;
    final pendingSync = _chatSettingsLoginSync;
    if (pendingSync != null &&
        _chatSettingsLoginSyncEpoch == _bootstrapOperationEpoch) {
      return pendingSync;
    }
    final syncEpoch = _bootstrapOperationEpoch;
    final task = _chatSettingsSyncOperations.run(
      () => _syncChatSettingsSnapshot(
        syncEpoch,
        operationEpoch: operationEpoch,
        retryUnresolved: retryUnresolved,
      ),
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

  Future<ChatSettingsSyncState> _reconcileStoredChatSettings({
    required int operationEpoch,
    required ChatSettingsSyncIdentity identity,
    required Map<String, dynamic> server,
    Set<String> confirmed = const {},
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
      confirmed: confirmed,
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
    Set<String> confirmed = const {},
  }) {
    if (existing != null &&
        (existing.accountJid != identity.accountJid ||
            existing.addressKey != identity.addressKey)) {
      throw StateError('Stored chat settings identity changed.');
    }
    final previous = existing?.settings;
    final retained = <String, dynamic>{
      for (final key in ChatSettingId.deviceOnlyKeys)
        if (previous?.current.containsKey(key) == true)
          key: previous!.current[key],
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
      settings: SettingsSyncState(
        current: {
          ...retained,
          for (final entry in server.entries)
            if (!ChatSettingId.deviceOnlyKeys.contains(entry.key))
              entry.key: entry.value,
        },
        pendingPatch: {
          for (final entry
              in previous?.pendingPatch.entries ??
                  const <MapEntry<String, dynamic>>[])
            if (!ChatSettingId.deviceOnlyKeys.contains(entry.key) &&
                !confirmed.contains(entry.key) &&
                (!server.containsKey(entry.key) ||
                    server[entry.key] != entry.value))
              entry.key: entry.value,
        },
      ),
    );
  }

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
    bool retryUnresolved = false,
  }) async {
    try {
      _requireChatSettingsSession(operationEpoch);
      await _applyStoredConversationSettings(operationEpoch: operationEpoch);
      final manager = await _chatSettingsManagerForSync(operationEpoch);
      if (manager == null) {
        return _emptyChatSettingsSnapshot;
      }

      await manager.ensureNode().timeout(PubSubManager.itemRequestTimeout);
      _requireChatSettingsSession(operationEpoch);
      await manager.subscribe().timeout(PubSubManager.itemRequestTimeout);
      _requireChatSettingsSession(operationEpoch);
      final revision = manager.nodeSession.subscriptionRevision;
      final snapshot = await manager.reconcileSnapshot(
        syncEpoch,
        retryUnresolved: retryUnresolved,
      );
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
          await manager
              .retractSettings(payload.itemId)
              .timeout(PubSubManager.itemRequestTimeout);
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
      if (snapshot.isComplete) manager.recordCoverage(syncEpoch, revision);
      return List<ChatSettingsSyncPayload>.unmodifiable(validItems);
    } on TimeoutException {
      return _emptyChatSettingsSnapshot;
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
    await _reconcileStoredChatSettingsSnapshot(
      items,
      manager: manager,
      isComplete: isComplete,
      unresolvedIds: manager.unresolvedSnapshotIds(syncEpoch),
      operationEpoch: operationEpoch,
    );
    _requireChatSettingsSession(operationEpoch);
    if (_bootstrapRunAborted(syncEpoch)) throw XmppAbortedException();
    await _applyStoredConversationSettings(operationEpoch: operationEpoch);
    _requireChatSettingsSession(operationEpoch);
    if (_bootstrapRunAborted(syncEpoch)) throw XmppAbortedException();
    if (isComplete) _chatSettingsSnapshotEpoch = syncEpoch;
    scheduleForegroundNotificationSnapshotPublish();
  }

  Future<void> _reconcileStoredChatSettingsSnapshot(
    List<ChatSettingsSyncPayload> items, {
    required ChatSettingsPubSubManager manager,
    required bool isComplete,
    required Set<String> unresolvedIds,
    required int operationEpoch,
  }) => _chatSettingsLocalOperations.run(() async {
    _requireChatSettingsSession(operationEpoch);
    final principalJid = normalizedBareAddressValue(myJid);
    if (principalJid == null) throw XmppAbortedException();
    return _dbOpReturning<XmppStateStore, void>((store) async {
      final states = _chatSettingsStatesFromStored(
        store.read(key: _chatSettingsSyncStatesKey),
      );
      final payloads = {for (final payload in items) payload.itemId: payload};
      final remoteItemIds = <String>{};
      for (final payload in items) {
        final identity = _chatSettingsIdentityForPayload(payload);
        remoteItemIds.add(identity.itemId);
        final counterpartId = switch (payload.accountJid) {
          null => ChatSettingsSyncPayload.itemIdForAccount(
            accountJid: principalJid,
            addressKey: payload.addressKey,
          ),
          final account when sameBareAddress(account, principalJid) =>
            ChatSettingsSyncPayload.itemIdFor(addressKey: payload.addressKey),
          _ => null,
        };
        if (unresolvedIds.contains(counterpartId)) continue;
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
            unresolvedIds.contains(existing.itemId) ||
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
          final verified = await manager.readItem(existing.itemId);
          _requireChatSettingsSession(operationEpoch);
          if (!verified.success) throw XmppSyncIncompleteException();
          final remote = verified.item;
          if (remote != null) manager.cache[remote.itemId] = remote;
          final identity = ChatSettingsSyncIdentity(
            accountJid: existing.accountJid,
            addressKey: existing.addressKey,
          );
          states[existing.itemId] = _reconciledChatSettingsState(
            existing: existing,
            identity: identity,
            server: remote == null
                ? emptyServer
                : _chatSettingsServerValues(remote, payloads),
          );
        }
      }
      final written = await store.write(
        key: _chatSettingsSyncStatesKey,
        value: _storedChatSettingsStates(states),
      );
      if (!written) throw XmppAbortedException();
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
    int? archiveLimit,
    int recentLimit = _defaultChatPreloadLimit,
  }) => _chatListQueryInputs().switchMap((input) {
    final project = _chatListProjection(
      input.states,
      input.policy,
      input.ownedSenderAddresses,
    );
    return createSingleItemStream<List<Chat>, XmppDatabase>(
      watchFunction: (db) async => db.watchHomeChats(
        archiveLimit: archiveLimit,
        recentLimit: recentLimit,
        unknownSenderPolicy: input.policy,
        ownedSenderAddresses: input.ownedSenderAddresses,
        requestPlacements: input.placements,
      ),
    ).map((items) {
      final projected = List<Chat>.unmodifiable(items.map(project));
      _cacheSortedChatList(chats: projected, limit: recentLimit);
      return projected;
    });
  });

  Stream<List<Chat>> messageRequestsStream({int? limit}) =>
      _chatListQueryInputs().switchMap(
        (input) =>
            createSingleItemStream<List<Chat>, XmppDatabase>(
              watchFunction: (db) async => db.watchMessageRequests(
                limit: limit,
                unknownSenderPolicy: input.policy,
                ownedSenderAddresses: input.ownedSenderAddresses,
                requestPlacements: input.placements,
              ),
            ).map(
              (items) => List<Chat>.unmodifiable(
                items.map(
                  (chat) => _resolveMessageRequest(
                    _applyChatOverrides(chat, input.states),
                    input.policy,
                    input.ownedSenderAddresses,
                  ),
                ),
              ),
            ),
      );

  Stream<Map<String, ChatMessagePreview>> requestPreviewsStream(
    Stream<Set<String>> chatIds,
  ) => createSingleItemStream<Map<String, ChatMessagePreview>, XmppDatabase>(
    watchFunction: (db) async => db.watchRequestPreviews(chatIds),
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

  Stream<List<Chat>> allChatsStream({bool includePreviews = true}) =>
      _withStoredChatSettings(
        createSingleItemStream<List<Chat>, XmppDatabase>(
          watchFunction: (db) async =>
              db.watchAllChats(includePreviews: includePreviews),
        ),
      );

  Stream<EmailMessageView?> emailMessageStream({
    required String chatId,
    required String stanzaId,
  }) =>
      createSingleItemStream<EmailMessageView?, XmppDatabase>(
            watchFunction: (db) async =>
                db.watchEmailMessage(chatId: chatId, stanzaId: stanzaId),
          )
          .combineLatest(
            _chatSettingsStatesStream(),
            (view, states) =>
                view?.withChatSettings(_applyChatOverrides(view.chat, states)),
          )
          .combineLatest(
            _messageRequestPolicyChanges.stream.startWith(_unknownSenderPolicy),
            (view, policy) => view?.withChatSettings(
              _resolveMessageRequest(view.chat, policy, _ownedSenderAddresses),
            ),
          );

  Stream<SpamPage> spamEntriesStream({int? limit, bool newestFirst = true}) =>
      createSingleItemStream<SpamPage, XmppDatabase>(
        watchFunction: (db) async =>
            db.watchSpamPage(limit: limit, newestFirst: newestFirst),
      );

  Stream<List<String>> chatAccountJidsStream() =>
      createSingleItemStream<List<String>, XmppDatabase>(
        watchFunction: (db) async => db.watchChatAccountJids(),
      );

  Future<List<Chat>> allChats() async {
    final chats = await applyStoredChatSettingsToList(
      await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getAllChats(includePreviews: false),
      ),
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

  static List<Chat> sortChats(List<Chat> chats) =>
      chats.toList()..sort(compareChatsByMessageActivity);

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

  Future<bool> allowEmailImagesFromSender(Message message) async {
    final epoch = lifecycleEpoch;
    final chat = await loadChat(message.chatId);
    if (epoch != lifecycleEpoch ||
        chat == null ||
        !chat.canRememberEmailImagesFor(message) ||
        await isEmailContentBlocked(chat, message) ||
        epoch != lifecycleEpoch) {
      return false;
    }
    return _updateLocalChatSetting(
      settingId: ChatSettingId.emailImageAutoload,
      jid: message.chatId,
      value: true,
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

  Future<bool> isEmailContentBlocked(Chat chat, Message message) async {
    final rule = chat.emailContentBlockRule(message);
    if (rule == null) return true;
    return _dbOpReturning<XmppDatabase, bool>(
      (db) async =>
          await db.isEmailAddressBlocked(rule.id) ||
          await db.isEmailAddressBlocked(rule.sender),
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
    final ids = chatIds.toSet();
    final chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
      (db) => db.getAllChats(includePreviews: false),
    );
    _requireChatSettingsSession(operationEpoch);
    final existing = await applyStoredChatSettingsToList(chats);
    var changed = false;
    for (final chat in existing) {
      if (ids.isNotEmpty && !ids.contains(chat.chatId) ||
          settingId.syncValueFrom(chat) == null) {
        continue;
      }
      if (!await _updateLocalChatSetting(
        settingId: settingId,
        jid: chat.chatId,
        value: null,
      )) {
        return (localApplied: changed, published: false);
      }
      changed = true;
    }
    return (localApplied: changed, published: true);
  }

  Future<bool> _updateLocalChatSetting({
    required ChatSettingId settingId,
    required String jid,
    required Object? value,
  }) async {
    final epoch = lifecycleEpoch;
    if (ChatSettingId.syncedSettings.contains(settingId) &&
        !protocolActionsReady) {
      return false;
    }
    try {
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(jid),
      );
      _requireChatSettingsSession(epoch);
      if (chat == null) return false;
      final identity = chat.chatSettingsSyncIdentity;
      if (identity == null) return false;
      if (!ChatSettingId.syncedSettings.contains(settingId)) {
        await _saveLocalChatFields(identity, {settingId.syncKey: value}, epoch);
        scheduleForegroundNotificationSnapshotPublish();
        return true;
      }
      return await _saveChatSettings(chat, identity, {
        settingId.syncKey: value,
      }, epoch);
    } on XmppAbortedException {
      return false;
    } on StanzaQueueOverflowException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  Future<void> _saveLocalChatFields(
    ChatSettingsSyncIdentity identity,
    Map<String, dynamic> patch,
    int epoch,
  ) => _chatSettingsLocalOperations.run(
    () => _dbOpReturning<XmppStateStore, void>((store) async {
      _requireChatSettingsSession(epoch);
      final states = _chatSettingsStatesFromStored(
        store.read(key: _chatSettingsSyncStatesKey),
      );
      final previous = _storedChatSettingsResolution(
        identity,
        states,
      )?.state.settings;
      states[identity.itemId] = ChatSettingsSyncState(
        itemId: identity.itemId,
        accountJid: identity.accountJid,
        addressKey: identity.addressKey,
        settings: SettingsSyncState(
          current: {...?previous?.current, ...patch},
          pendingPatch: {...?previous?.pendingPatch}
            ..removeWhere((key, _) => patch.containsKey(key)),
        ),
      );
      if (!await store.write(
        key: _chatSettingsSyncStatesKey,
        value: _storedChatSettingsStates(states),
      )) {
        throw XmppAbortedException();
      }
    }),
  );

  bool canEditSettingsForChat(Chat chat) {
    if (!protocolActionsReady) return false;
    final owner = chat.defaultTransport.addressKey(chat.accountJid);
    if (owner == null) return false;
    if (chat.defaultTransport.isEmail) return true;
    return sameBareAddress(owner, myJid) ||
        _connectionForAccount(owner) != null;
  }

  Future<bool> _saveChatSettings(
    Chat chat,
    ChatSettingsSyncIdentity identity,
    Map<String, dynamic> patch,
    int epoch,
  ) {
    final streamEpoch = _bootstrapOperationEpoch;
    return _chatSettingsSyncOperations.run(() async {
      bool ready() =>
          canEditSettingsForChat(chat) &&
          lifecycleEpoch == epoch &&
          streamEpoch == _bootstrapOperationEpoch;
      if (!ready()) return false;
      final manager = await _chatSettingsManagerForSync(epoch);
      if (manager == null || !ready()) return false;
      await manager.ensureNode().timeout(PubSubManager.itemRequestTimeout);
      if (!ready()) return false;
      final item = await manager.readItem(identity.itemId);
      if (!item.success || !ready()) return false;
      final principal =
          identity.accountJid != null &&
          sameBareAddress(identity.accountJid, myJid);
      ChatSettingsSyncPayload? legacy;
      if (principal) {
        final prior = await manager.readItem(
          ChatSettingsSyncPayload.itemIdFor(addressKey: identity.addressKey),
        );
        if (!prior.success || !ready()) return false;
        legacy = prior.item;
      }
      final current = item.item;
      final values = {
        if (current != null)
          ..._chatSettingsServerValues(
            current,
            legacy == null ? const {} : {legacy.itemId: legacy},
          )
        else if (legacy != null)
          ...legacy.settings,
        ...patch,
      };
      bool matches(
        ChatSettingsSyncPayload? saved,
        Map<String, dynamic> expected,
      ) =>
          saved != null &&
          SettingsSyncState(
            current: saved.settings,
            pendingPatch: const {},
          ).confirmsPatch(expected);
      final legacyValues = ChatSettingsSyncPayload.legacySettingsData(values);
      final saveCurrent = !matches(current, patch);
      final saveLegacy = principal && !matches(legacy, legacyValues);
      if (saveCurrent || saveLegacy) {
        final source = await _ensureChatSettingsSourceId(epoch);
        if (!ready()) return false;
        final now = DateTime.timestamp().toUtc();
        if (saveCurrent &&
            !await manager.publishSettings(
              ChatSettingsSyncPayload(
                accountJid: identity.accountJid,
                addressKey: identity.addressKey,
                settings: values,
                updatedAt: now,
                sourceId: source,
              ),
            )) {
          return false;
        }
        if (!ready()) return false;
        if (saveLegacy &&
            !await manager.publishSettings(
              ChatSettingsSyncPayload(
                accountJid: null,
                addressKey: identity.addressKey,
                settings: legacyValues,
                updatedAt: now,
                sourceId: source,
              ),
            )) {
          return false;
        }
      }
      if (!ready()) return false;
      for (final pref in ChatConversationSetting.values) {
        if (chat.provisional) break;
        if (patch[pref.syncKey] case final bool value) {
          if (!await _saveConversationMetadata(chat, pref, value, epoch) ||
              !ready()) {
            return false;
          }
        }
      }
      await _chatSettingsLocalOperations.run(() async {
        _requireChatSettingsSession(epoch);
        final saved = await _reconcileStoredChatSettings(
          operationEpoch: epoch,
          identity: identity,
          server: values,
          confirmed: patch.keys.toSet(),
        );
        await _applyConversationSettingsState(saved, operationEpoch: epoch);
      });
      scheduleForegroundNotificationSnapshotPublish();
      return true;
    });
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
    final support = await refreshPubSubSupport().timeout(
      PubSubManager.itemRequestTimeout,
    );
    _requireChatSettingsSession(operationEpoch);
    final decision = decidePubSubSupport(
      supported: support.canUsePepNodes,
      featureLabel: 'chat settings sync',
    );
    if (!decision.isAllowed) return null;
    return _chatSettingsManager;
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

  Future<void> _updateConversationSetting({
    required String chatId,
    required ChatConversationSetting field,
    required bool value,
    bool waitForConfirmation = true,
  }) async {
    final epoch = lifecycleEpoch;
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(chatId),
    );
    _requireChatSettingsSession(epoch);
    if (chat == null) throw XmppAbortedException();
    try {
      if (chat.type == ChatType.chat &&
          !chat.isDetachedArchive &&
          !chat.isAxichatWelcomeThread) {
        final identity = chat.chatSettingsSyncIdentity;
        if (identity == null ||
            !await _saveChatSettings(chat, identity, {
              field.syncKey: value,
            }, epoch)) {
          throw XmppAbortedException();
        }
        return;
      }
      if (chat.type == ChatType.groupChat &&
          !chat.isDetachedArchive &&
          !await _saveConversationMetadata(chat, field, value, epoch)) {
        throw XmppAbortedException();
      }
    } on TimeoutException {
      throw XmppAbortedException();
    } on StanzaQueueOverflowException {
      throw XmppAbortedException();
    }
    _requireChatSettingsSession(epoch);
    await _dbOpReturning<XmppDatabase, Chat>(
      (db) => _applyConversationSettingsToChat(db, chat, {
        field.syncKey: value,
      }, operationEpoch: epoch),
    );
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
  });

  Future<void> applyConversationIndexItems(List<ConvItem> items) async {
    await _runConversationMetadataOperation(
      () => _applyConversationIndexItems(items),
    );
  }

  Future<Set<String>> _applyConversationIndexItems(List<ConvItem> items) {
    final operationEpoch = lifecycleEpoch;
    return _chatSettingsLocalOperations.run(() async {
      _requireChatSettingsSession(operationEpoch);
      final chatIds = <String>{};
      if (items.isEmpty) return chatIds;
      final epoch = _bootstrapOperationEpoch;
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
              await db.getAccountChat(
                    type: item.isGroup ? ChatType.groupChat : ChatType.chat,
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
            if (!item.isDirect) continue;
            final room = await db.getAccountChat(
              type: ChatType.groupChat,
              accountJid: principalJid,
              peerJid: peer,
            );
            if (room != null) continue;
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
            );
            chatIds.add(current.chatId);
            await db.updateChat(
              chatId: created.chatId,
              changes: ChatsCompanion(muted: Value(current.muted)),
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
              target.isSelfChat &&
              target.title != ChatLabelExtension.defaultSelfTitle;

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
            title: shouldNormalizeSelfTitle
                ? ChatLabelExtension.defaultSelfTitle
                : null,
            replaceLastChangeTimestamp: shouldNormalizeSelfTitle,
            markDirectXmppCapable: item.isDirect,
          );
          if (shouldUpdateTimestamp) {
            await db.repairChatSummaryFromMessages(target.chatId);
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
  }

  Future<void> _queueMissingLocalConversationIndexSeeds(
    List<ConvItem> items, {
    required Set<ConvItemKind> kinds,
  }) async {
    final knownItemIds = items.map((item) => item.itemId).toSet();
    final localMissingItemIds = await _dbOpReturning<XmppDatabase, Set<String>>(
      (db) async {
        final chats = await db.getAllChats(includePreviews: false);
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
      final chats = await db.getAllChats(includePreviews: false);
      for (final chat in chats) {
        final identity = _conversationIndexIdentityForLocalChat(
          chat,
          excludeSelf: true,
        );
        if (identity == null || identity.kind != ConvItemKind.direct) continue;
        if (chat.chatSettingsSyncIdentity?.accountJid != null) continue;
        if (knownPeers.contains(identity.peer)) continue;
        if (chat.archived) continue;
        final verified = await conversationIndexManager?.readItem(
          ConvItem.itemIdFor(kind: identity.kind, peer: identity.peer),
        );
        if (verified == null || !verified.success || verified.item != null) {
          continue;
        }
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

  Future<bool> _saveConversationMetadata(
    Chat chat,
    ChatConversationSetting field,
    bool value,
    int epoch,
  ) => _runConversationMetadataOperation(() async {
    _requireChatSettingsSession(epoch);
    if (!canEditSettingsForChat(chat)) return false;
    final item = _conversationIndexItemForLocalChat(chat);
    if (item == null) return false;
    final manager = item.isDirect
        ? await _conversationIndexManagerForSync().timeout(
            PubSubManager.itemRequestTimeout,
          )
        : await _conversationAnnotationsManagerForSync().timeout(
            PubSubManager.itemRequestTimeout,
          );
    if (manager == null || !canEditSettingsForChat(chat)) return false;
    final prior = await manager.readItem(item.itemId);
    _requireChatSettingsSession(epoch);
    if (!prior.success || !canEditSettingsForChat(chat)) return false;
    final current = prior.item ?? item;
    if (prior.item != null &&
        switch (field) {
          ChatConversationSetting.favorited => current.pinned == value,
          ChatConversationSetting.hidden => current.hidden == value,
          ChatConversationSetting.archived => current.archived == value,
        }) {
      return true;
    }
    final updated = switch (field) {
      ChatConversationSetting.favorited => current.copyWith(pinned: value),
      ChatConversationSetting.hidden => current.copyWith(hidden: value),
      ChatConversationSetting.archived => current.copyWith(archived: value),
    };
    return manager.publishConfirmedItem(updated.normalized());
  });

  Future<T> _runConversationMetadataOperation<T>(
    Future<T> Function() operation,
  ) {
    final epoch = lifecycleEpoch;
    return _conversationMetadataOperations.run(() async {
      if (epoch != lifecycleEpoch) throw XmppAbortedException();
      return await operation();
    });
  }

  Future<void> _watchConversationMetadata(XmppDatabase db, int epoch) async {
    final operationEpoch = lifecycleEpoch;
    await _conversationMetadataSubscription?.cancel();
    if (_bootstrapRunAborted(epoch)) return;
    var previous = <String>{};
    _conversationMetadataSubscription = db
        .watchConversationChatIds()
        .asyncMap((chatIds) async {
          try {
            final current = chatIds.toSet();
            final added = current.difference(previous);
            previous = current;
            for (final chatId in added) {
              if (_bootstrapRunAborted(epoch)) return;
              final chat = await _dbOpReturning<XmppDatabase, Chat?>(
                (db) => db.getChat(chatId, includeListDetails: false),
              );
              if (_bootstrapRunAborted(epoch)) return;
              if (chat == null) continue;
              await _applyPendingFolderReferences(chat);
              if (chat.type != ChatType.chat) continue;
              await _runConversationMetadataOperation(() async {
                if (_bootstrapRunAborted(epoch)) return;
                final item = _conversationIndexItemForLocalChat(chat);
                if (item == null) return;
                final cached = item.isDirect
                    ? conversationIndexManager?.cachedForItem(item)
                    : _conversationAnnotationsManager?.cachedForItem(item);
                if (cached != null) {
                  await _applyConversationIndexItems([cached]);
                }
                await _enqueueConversationIndexSeed(chatId);
              });
              await _applyStoredConversationSettings(
                chatId: chatId,
                operationEpoch: operationEpoch,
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
      (db) => db.getChat(jid.trim(), includeListDetails: false),
    );
    if (chat == null) return;
    final item = _conversationIndexItemWithSettings(
      chat,
      await _loadChatSettingsStates(only: chat),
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
      await _loadChatSettingsStates(only: chat),
    );
    if (item == null) return true;
    if (item.isDirect) {
      if (manager.cachedForIdentity(kind: item.kind, peer: item.peer) != null) {
        return true;
      }
      final read = await manager.readItem(item.itemId);
      if (!read.success) return false;
      if (read.item != null) {
        await _applyConversationIndexItems([read.item!]);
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
    final read = await annotationsManager.readItem(item.itemId);
    if (!read.success) return false;
    if (read.item != null) {
      await _applyConversationIndexItems([read.item!]);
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

    final chats = await db.getAllChats(includePreviews: false);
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
      final existing = await db.getChat(itemId, includeListDetails: false);
      final item = existing == null
          ? null
          : _conversationIndexItemForLocalChat(existing);
      if (item?.itemId == itemId) {
        return existing;
      }
    }

    final chats = await db.getAllChats(includePreviews: false);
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
    return switch (identity.kind) {
      ConvItemKind.direct => ConvItem(
        peerBare: mox.JID.fromString(identity.peer).toBare(),
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
      ),
      ConvItemKind.email => ConvItem.email(
        peer: identity.peer,
        accountJid: identity.accountJid,
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
      ),
      ConvItemKind.group => ConvItem.group(
        peerBare: mox.JID.fromString(identity.peer).toBare(),
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
      ),
      ConvItemKind.linked => ConvItem.linked(
        peerBare: mox.JID.fromString(identity.peer).toBare(),
        linkedAccountBare: mox.JID.fromString(identity.accountJid!).toBare(),
        lastTimestamp: chat.lastChangeTimestamp.toUtc(),
        lastId: null,
        pinned: chat.favorited,
        archived: chat.archived,
        hidden: chat.hidden,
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
