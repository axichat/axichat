// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'chats_cubit.dart';

@Freezed(toJson: false, fromJson: false)
abstract class ChatsState with _$ChatsState {
  const factory ChatsState({
    @Default(ChatNavigationSession()) ChatNavigationSession navigation,
    required bool openCalendar,
    required List<Chat>? items,
    required RequestStatus creationStatus,
    ChatsCreateRoomFailure? creationFailure,
    @Default(<String>{}) Set<String> selectedJids,
    String? accountFilterJid,
    @Default(<String>[]) List<String> accountJids,
    @Default('') String searchQuery,
    @Default(false) bool searchActive,
    @Default(false) bool unreadOnly,
    SearchFilterId? searchFilter,
    @Default(SearchSortOrder.newestFirst) SearchSortOrder searchSortOrder,
    @Default('') String spamSearchQuery,
    @Default(false) bool spamSearchActive,
    @Default(SearchSortOrder.newestFirst) SearchSortOrder spamSearchSortOrder,
    @Default(<String>{}) Set<String> rosterContacts,
    @Default(<String, String>{}) Map<String, String> contactFolderRules,
    @Default(<Chat>[]) List<Chat> visibleItems,
    @Default(<Chat>[]) List<Chat> archivedItems,
    @Default(<Chat>[]) List<Chat> selectedChats,
    @Default(<SpamListEntry>[]) List<SpamListEntry> spamEntries,

    @Default(<Chat>[]) List<Chat> messageRequests,
    @Default(<Chat>[]) List<Chat> allMessageRequests,
    @Default(0) int messageRequestCount,
    @Default(ChatUnreadCounts(chats: 0, requests: 0))
    ChatUnreadCounts unreadCounts,
    @Default(0) int spamUnreadCount,
    @Default('') String requestSearchQuery,
    @Default(SearchSortOrder.newestFirst)
    SearchSortOrder requestSearchSortOrder,
    SearchFilterId? requestSearchFilter,
    @Default(<String>{}) Set<String> contactActionChatIds,
    @Default(<String>[]) List<String> recipientAddressSuggestions,
    @Default(0) int demoResetRevision,
    ProviderSpamMoveUpdate? providerSpamMoveUpdate,
  }) = _ChatsState;

  const ChatsState._();

  int get chatsUnreadCount => unreadCounts.chats;

  int get requestsUnreadCount => unreadCounts.requests;

  int get totalChatsUnreadCount => chatsUnreadCount + requestsUnreadCount;

  int get scopedChatsUnreadCount => unreadCounts
      .forScope(
        accountJid: accountFilterJid,
        transport: switch (searchFilter) {
          SearchFilterId.email => MessageTransport.email,
          SearchFilterId.xmpp => MessageTransport.xmpp,
          _ => null,
        },
      )
      .chats;

  int get scopedNewUnreadCount => unreadCounts
      .forScope(
        accountJid: accountFilterJid,
        transport: switch (requestSearchFilter) {
          SearchFilterId.email => MessageTransport.email,
          SearchFilterId.xmpp => MessageTransport.xmpp,
          _ => null,
        },
      )
      .requests;

  int get scopedRequestCount => scopedMessageRequests.length;

  int get scopedRequestsUnreadCount =>
      scopedMessageRequests.fold(0, (count, chat) => count + chat.unreadCount);

  Iterable<Chat> get scopedMessageRequests => allMessageRequests.where(
    (chat) =>
        (accountFilterJid == null || chat.accountJid == accountFilterJid) &&
        (requestSearchFilter != SearchFilterId.email ||
            chat.transport.isEmail) &&
        (requestSearchFilter != SearchFilterId.xmpp || chat.transport.isXmpp),
  );

  int get matchingRequestsUnreadCount =>
      messageRequests.fold(0, (count, chat) => count + chat.unreadCount);

  bool get isSpamFiltered => spamSearchQuery.isNotEmpty;

  List<Chat> get messageRequestsPreview =>
      List<Chat>.unmodifiable(messageRequests.take(3));

  bool canResumeConversation(String chatId, {required bool request}) {
    if (request) {
      return unreadCounts.requestIds.contains(chatId) ||
          allMessageRequests.any((chat) => chat.chatId == chatId);
    }
    return items?.any(
          (chat) =>
              chat.chatId == chatId &&
              !chat.archived &&
              !chat.hidden &&
              !chat.spam &&
              !chat.isMessageRequest,
        ) ==
        true;
  }

  String? get openJid => navigation.openJid;

  List<String> get openStack => navigation.stack;

  List<String> get forwardStack => navigation.forwardStack;

  bool get openChatCalendar => navigation.chatCalendarOpen;

  ChatRouteIndex get openChatRoute => navigation.route;

  String? get pendingOpenMessageChatJid => navigation.pendingOpenMessageChatJid;

  String? get pendingOpenMessageReferenceId =>
      navigation.pendingOpenMessageReferenceId;

  int get pendingOpenMessageRequestId => navigation.pendingOpenMessageRequestId;

  List<Chat> get recipientChats => (items ?? const <Chat>[])
      .where(
        (chat) =>
            chat.type != ChatType.note &&
            !chat.archived &&
            !chat.isDetachedArchive,
      )
      .toList(growable: false);

  List<Chat> get emailRecipientChats => recipientChats
      .where((chat) => chat.defaultTransport.isEmail)
      .toList(growable: false);
}

@immutable
final class PendingOpenMessageSelection {
  const PendingOpenMessageSelection({
    required this.chatId,
    required this.referenceId,
    this.exactStanzaId = false,
    this.showChatsTab = false,
  });

  final String chatId;
  final String referenceId;
  final bool exactStanzaId;
  final bool showChatsTab;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PendingOpenMessageSelection &&
            other.chatId == chatId &&
            other.referenceId == referenceId &&
            other.exactStanzaId == exactStanzaId &&
            other.showChatsTab == showChatsTab;
  }

  @override
  int get hashCode =>
      Object.hash(chatId, referenceId, exactStanzaId, showChatsTab);
}

@immutable
final class ChatNavigationSession {
  const ChatNavigationSession({
    List<String> stack = const <String>[],
    List<String> forwardStack = const <String>[],
    this.route = ChatRouteIndex.main,
    this.chatCalendarOpen = false,
    this.pendingOpenMessage,
    this.pendingOpenMessageRequestId = 0,
    this.composerTransport,
  }) : _stack = stack,
       _forwardStack = forwardStack;

  final List<String> _stack;
  final List<String> _forwardStack;
  final ChatRouteIndex route;
  final bool chatCalendarOpen;
  final PendingOpenMessageSelection? pendingOpenMessage;
  final int pendingOpenMessageRequestId;
  final MessageTransport? composerTransport;

  List<String> get stack => List<String>.unmodifiable(_stack);

  List<String> get forwardStack => List<String>.unmodifiable(_forwardStack);

  String? get openJid => _stack.isEmpty ? null : _stack.last;

  String? get pendingOpenMessageChatJid => pendingOpenMessage?.chatId;

  String? get pendingOpenMessageReferenceId => pendingOpenMessage?.referenceId;

  ChatNavigationSession copyWith({
    List<String>? stack,
    List<String>? forwardStack,
    ChatRouteIndex? route,
    bool? chatCalendarOpen,
    Object? pendingOpenMessage = _chatNavigationSessionUnset,
    int? pendingOpenMessageRequestId,
    Object? composerTransport = _chatNavigationSessionUnset,
  }) {
    return ChatNavigationSession(
      stack: stack ?? _stack,
      forwardStack: forwardStack ?? _forwardStack,
      route: route ?? this.route,
      chatCalendarOpen: chatCalendarOpen ?? this.chatCalendarOpen,
      pendingOpenMessage: pendingOpenMessage == _chatNavigationSessionUnset
          ? this.pendingOpenMessage
          : pendingOpenMessage as PendingOpenMessageSelection?,
      pendingOpenMessageRequestId:
          pendingOpenMessageRequestId ?? this.pendingOpenMessageRequestId,
      composerTransport: composerTransport == _chatNavigationSessionUnset
          ? this.composerTransport
          : composerTransport as MessageTransport?,
    );
  }

  ChatNavigationSession replace({
    required List<String> stack,
    required List<String> forwardStack,
    required ChatRouteIndex route,
    required bool chatCalendarOpen,
  }) {
    return copyWith(
      stack: stack,
      forwardStack: forwardStack,
      route: route,
      chatCalendarOpen: chatCalendarOpen,
    );
  }

  ChatNavigationSession open({
    required String jid,
    required ChatRouteIndex route,
    MessageTransport? composerTransport,
  }) {
    return copyWith(
      stack: <String>[jid],
      forwardStack: const <String>[],
      route: route,
      chatCalendarOpen: route.isCalendar,
      pendingOpenMessage: null,
      composerTransport: composerTransport,
    );
  }

  ChatNavigationSession queuePendingOpenMessage({
    required String jid,
    required String referenceId,
    bool exactStanzaId = false,
    bool showChatsTab = false,
  }) {
    return copyWith(
      pendingOpenMessage: PendingOpenMessageSelection(
        chatId: jid,
        referenceId: referenceId,
        exactStanzaId: exactStanzaId,
        showChatsTab: showChatsTab,
      ),
      pendingOpenMessageRequestId: pendingOpenMessageRequestId + 1,
    );
  }

  ChatNavigationSession clearPendingOpenMessage({required int requestId}) {
    if (requestId != pendingOpenMessageRequestId) {
      return this;
    }
    return copyWith(pendingOpenMessage: null);
  }

  ChatNavigationSession push({
    required String jid,
    required ChatRouteIndex route,
  }) {
    final nextStack =
        _stack.where((entry) => entry != jid).toList(growable: true)..add(jid);
    return copyWith(
      stack: nextStack,
      forwardStack: const <String>[],
      route: route,
      chatCalendarOpen: route.isCalendar,
      pendingOpenMessage: null,
      composerTransport: null,
    );
  }

  ChatNavigationSession pop({
    required ChatRouteIndex route,
    bool retainInHistory = true,
  }) {
    if (_stack.isEmpty) {
      return this;
    }
    final nextStack = List<String>.of(_stack)..removeLast();
    final nextForward = List<String>.of(_forwardStack);
    if (retainInHistory) nextForward.add(_stack.last);
    return copyWith(
      stack: nextStack,
      forwardStack: nextForward,
      route: route,
      chatCalendarOpen: route.isCalendar,
      pendingOpenMessage: null,
      composerTransport: null,
    );
  }

  ChatNavigationSession restore({
    required String jid,
    required ChatRouteIndex route,
  }) {
    final nextForward = List<String>.of(_forwardStack)..removeLast();
    final nextStack =
        _stack.where((entry) => entry != jid).toList(growable: true)..add(jid);
    return copyWith(
      stack: nextStack,
      forwardStack: nextForward,
      route: route,
      chatCalendarOpen: route.isCalendar,
      pendingOpenMessage: null,
      composerTransport: null,
    );
  }

  ChatNavigationSession closeAll() {
    return copyWith(
      stack: const <String>[],
      forwardStack: const <String>[],
      route: ChatRouteIndex.main,
      chatCalendarOpen: false,
      pendingOpenMessage: null,
      composerTransport: null,
    );
  }

  ChatNavigationSession closeChatCalendarPanel() {
    return copyWith(chatCalendarOpen: false);
  }

  ChatNavigationSession setRoute(ChatRouteIndex route) {
    return copyWith(route: route, chatCalendarOpen: route.isCalendar);
  }

  ChatNavigationSession setChatCalendarOpen(bool open) {
    return copyWith(
      chatCalendarOpen: open,
      route: open
          ? ChatRouteIndex.calendar
          : route.isCalendar
          ? ChatRouteIndex.main
          : route,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChatNavigationSession &&
            listEquals(other._stack, _stack) &&
            listEquals(other._forwardStack, _forwardStack) &&
            other.route == route &&
            other.chatCalendarOpen == chatCalendarOpen &&
            other.composerTransport == composerTransport &&
            other.pendingOpenMessage == pendingOpenMessage &&
            other.pendingOpenMessageRequestId == pendingOpenMessageRequestId;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(_stack),
    Object.hashAll(_forwardStack),
    route,
    chatCalendarOpen,
    composerTransport,
    pendingOpenMessage,
    pendingOpenMessageRequestId,
  );
}

const Object _chatNavigationSessionUnset = Object();
