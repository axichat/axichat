// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/chats/utils/chat_history_exporter.dart';
import 'package:axichat/src/chats/utils/message_exporter.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/share/system_share_target_service.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/database.dart' show ChatFolderRule;
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'chats_cubit.freezed.dart';

part 'chats_state.dart';

enum ChatRouteIndex {
  main,
  search,
  details,
  settings,
  important,
  gallery,
  calendar;

  bool get isMain => this == ChatRouteIndex.main;

  bool get isSearch => this == ChatRouteIndex.search;

  bool get isDetails => this == ChatRouteIndex.details;

  bool get isSettings => this == ChatRouteIndex.settings;

  bool get isImportant => this == ChatRouteIndex.important;

  bool get isGallery => this == ChatRouteIndex.gallery;

  bool get isCalendar => this == ChatRouteIndex.calendar;

  bool get isDismissibleSubroute =>
      isDetails || isSettings || isImportant || isGallery;

  bool get allowsChatInteraction => isMain || isSearch;
}

ChatRouteIndex resolveStoredChatRoute({
  required ChatRouteIndex route,
  required bool hasChat,
  required bool hasFocusedMessage,
}) {
  if (route.isDetails && !hasFocusedMessage) {
    return ChatRouteIndex.main;
  }
  if (route.isCalendar && !hasChat) {
    return ChatRouteIndex.calendar;
  }
  if ((route.isImportant || route.isGallery) && !hasChat) {
    return ChatRouteIndex.main;
  }
  return route;
}

class _ChatViewResults {
  const _ChatViewResults({
    required this.visibleItems,
    required this.archivedItems,
    required this.selectedChats,
  });

  final List<Chat> visibleItems;
  final List<Chat> archivedItems;
  final List<Chat> selectedChats;
}

int _compareVisibleChats(
  Chat a,
  Chat b, {
  required SearchSortOrder searchSortOrder,
}) {
  return compareChatsByLastChangeTimestamp(
    a,
    b,
    newestFirst: searchSortOrder.isNewestFirst,
  );
}

enum ChatsCreateRoomFailure {
  alreadyExists,
  unknown;

  String resolve(AppLocalizations l10n) => switch (this) {
    ChatsCreateRoomFailure.alreadyExists => l10n.chatsCreateGroupAlreadyExists,
    ChatsCreateRoomFailure.unknown => l10n.chatsCreateGroupFailure,
  };
}

bool chatMatchesFolderRule({
  required Chat chat,
  required Map<String, String> contactFolderRules,
  required String collectionId,
  List<ChatFolderRule> chatFolderRules = const [],
}) {
  if (chatFolderRules.any(
    (rule) =>
        rule.active &&
        rule.chatId == chat.chatId &&
        rule.collectionId == collectionId,
  )) {
    return true;
  }
  if (chat.type == ChatType.groupChat) {
    return false;
  }
  for (final address in <String?>[
    chat.chatId,
    chat.emailAddress,
    chat.peerJid,
    chat.emailFromAddress,
  ]) {
    final key = contactDirectoryAddressKey(address);
    if (key.isNotEmpty && contactFolderRules[key] == collectionId) {
      return true;
    }
  }
  return false;
}

class ChatsCubit extends Cubit<ChatsState> {
  ChatsCubit({required XmppService xmppService, EmailService? emailService})
    : _chatsService = xmppService,
      _xmppService = xmppService,
      _emailService = emailService,
      super(_seedInitialState(xmppService, xmppService.cachedChatList)) {
    _chatsSubscription = _listenToChats(limit: _chatListLimit);
    _accountJidsSubscription = _chatsService.chatAccountJidsStream().listen(
      (accounts) => emit(state.copyWith(accountJids: accounts)),
    );
    _recipientAddressSuggestionsSubscription = _chatsService
        .recipientAddressSuggestionsStream()
        .listen(_updateRecipientAddressSuggestions);
    _demoResetSubscription = _xmppService.demoResetStream.listen(
      (_) => _handleDemoReset(),
    );
    _chatFolderRulesSubscription = _xmppService.chatFolderRulesStream().listen(
      _updateChatFolderRules,
    );
    _contactFolderRulesSubscription = _xmppService
        .contactFolderRulesStream()
        .listen(_updateContactFolderRules);
  }

  static ChatsState _seedInitialState(
    XmppService xmppService,
    List<Chat>? cached,
  ) {
    final items = cached ?? const <Chat>[];
    final derived = _deriveChatViews(
      items: items,
      rosterContacts: const <String>{},
      contactFolderRules: const <String, String>{},
      searchQuery: '',
      searchActive: false,
      unreadOnly: false,
      searchFilter: SearchFilterId.all,
      searchSortOrder: SearchSortOrder.newestFirst,
      selectedJids: const <String>{},
    );
    final spamVisibleItems = _deriveSpamItems(
      items: items,
      searchQuery: '',
      searchActive: false,
      searchFilter: SearchFilterId.all,
      searchSortOrder: SearchSortOrder.newestFirst,
    );
    return ChatsState(
      navigation: const ChatNavigationSession(),
      openCalendar: false,
      items: items,
      creationStatus: RequestStatus.none,
      searchFilter: SearchFilterId.all,
      rosterContacts: const <String>{},
      contactFolderRules: const <String, String>{},
      visibleItems: derived.visibleItems,
      archivedItems: derived.archivedItems,
      selectedChats: derived.selectedChats,
      spamVisibleItems: spamVisibleItems,
      manageableSpamChatIds: _deriveManageableSpamChatIds(
        items: items,
        xmppService: xmppService,
      ),
    );
  }

  final ChatsService _chatsService;
  final XmppService _xmppService;
  EmailService? _emailService;

  static const int _chatListPageSize = 50;
  int _chatListLimit = _chatListPageSize;
  late StreamSubscription<List<Chat>> _chatsSubscription;
  late final StreamSubscription<List<String>> _accountJidsSubscription;
  Future<void>? _chatListResubscribeTask;
  late final StreamSubscription<List<String>>
  _recipientAddressSuggestionsSubscription;
  late final StreamSubscription<void> _demoResetSubscription;
  late final StreamSubscription<Map<String, String>>
  _contactFolderRulesSubscription;
  final List<Timer> _exportCleanupTimers = [];

  void updateEmailService(EmailService? emailService) {
    _emailService = emailService;
  }

  late final StreamSubscription<List<ChatFolderRule>>
  _chatFolderRulesSubscription;

  @override
  Future<void> close() async {
    await _chatFolderRulesSubscription.cancel();
    for (final timer in _exportCleanupTimers) {
      timer.cancel();
    }
    _exportCleanupTimers.clear();
    await _chatListResubscribeTask;
    await _chatsSubscription.cancel();
    await _accountJidsSubscription.cancel();
    await _recipientAddressSuggestionsSubscription.cancel();
    await _demoResetSubscription.cancel();
    await _contactFolderRulesSubscription.cancel();
    return super.close();
  }

  bool _searchingAllChats = false;

  StreamSubscription<List<Chat>> _listenToChats({required int limit}) {
    final stream = _searchingAllChats
        ? _chatsService.allChatsStream()
        : _chatsService.homeChatsStream(recentLimit: limit);
    return stream.listen((items) => _updateChats(items));
  }

  Future<void> _setSearchScope({required bool useAllChats}) async {
    useAllChats = useAllChats || state.accountFilterJid != null;
    if (_searchingAllChats == useAllChats) {
      return;
    }
    _searchingAllChats = useAllChats;
    final pending = _chatListResubscribeTask;
    if (pending != null) {
      await pending;
    }
    final task = _replaceChatsSubscription(limit: _chatListLimit);
    _chatListResubscribeTask = task;
    try {
      await task;
    } finally {
      if (identical(_chatListResubscribeTask, task)) {
        _chatListResubscribeTask = null;
      }
    }
  }

  static bool _chatFilterRequiresAllChats(SearchFilterId? filterId) {
    return switch (filterId) {
      SearchFilterId.hidden || SearchFilterId.favorites => true,
      _ => false,
    };
  }

  Future<List<Chat>> allChats() => _chatsService.allChats();

  Future<void> loadMoreChats() async {
    if (state.unreadOnly) return;
    final items = state.items;
    if (items == null || items.length < _chatListLimit) {
      return;
    }
    final pending = _chatListResubscribeTask;
    if (pending != null) {
      await pending;
      return;
    }
    final nextLimit = _chatListLimit + _chatListPageSize;
    final task = _replaceChatsSubscription(limit: nextLimit);
    _chatListResubscribeTask = task;
    try {
      await task;
      _chatListLimit = nextLimit;
    } finally {
      if (identical(_chatListResubscribeTask, task)) {
        _chatListResubscribeTask = null;
      }
    }
  }

  Future<void> _replaceChatsSubscription({required int limit}) async {
    final previous = _chatsSubscription;
    await previous.cancel();
    _chatsSubscription = _listenToChats(limit: limit);
  }

  void startDemoInteractivePhase() {
    _xmppService.startDemoInteractivePhase();
  }

  void _handleDemoReset() {
    emit(state.copyWith(demoResetRevision: state.demoResetRevision + 1));
  }

  void _updateRecipientAddressSuggestions(List<String> suggestions) {
    if (listEquals(state.recipientAddressSuggestions, suggestions)) {
      return;
    }
    emit(state.copyWith(recipientAddressSuggestions: suggestions));
  }

  void scheduleExportCleanup(File file) {
    if (file.path.trim().isEmpty) return;
    const cleanupDelay = Duration(hours: 1);
    late final Timer timer;
    timer = Timer(cleanupDelay, () async {
      await ChatHistoryExporter.cleanupExportFile(file);
      _exportCleanupTimers.remove(timer);
    });
    _exportCleanupTimers.add(timer);
  }

  ({String extension, String label}) exportFormat(List<Chat> chats) =>
      MessageExporter.selectedFormat(chats);

  String exportFilename(List<Chat> chats) =>
      MessageExporter.selectedFilename(chats);

  Future<MessageExportResult> exportChats(
    List<Chat> chats, {
    void Function(ExportStage, int?, int?)? onProgress,
  }) {
    onProgress?.call(ExportStage.reading, null, null);
    return MessageExporter(
      xmppService: _xmppService,
      emailService: _emailService,
      onProgress: onProgress,
      onEmailProgress: (progress) => onProgress?.call(
        progress.stage,
        progress.completedItems,
        progress.totalItems,
      ),
    ).exportSelectedMessages(chats: chats);
  }

  Future<void> selectAccount(String? accountJid) async {
    if (accountJid != null && !state.accountJids.contains(accountJid)) {
      throw ArgumentError.value(accountJid, 'accountJid');
    }
    final derived = _deriveChatViews(
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: const <String>{},
      unreadOnly: state.unreadOnly,
      accountFilterJid: accountJid,
    );
    emit(
      state.copyWith(
        accountFilterJid: accountJid,
        selectedJids: const <String>{},
        selectedChats: derived.selectedChats,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
      ),
    );
    await _setSearchScope(
      useAllChats:
          state.searchActive ||
          state.spamSearchActive ||
          _chatFilterRequiresAllChats(state.searchFilter),
    );
  }

  void updateSearchSnapshot({
    required bool active,
    required String query,
    required SearchFilterId? filterId,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = active ? query.trim() : '';
    if (state.searchActive == active &&
        state.searchQuery == normalizedQuery &&
        state.searchFilter == filterId &&
        state.searchSortOrder == sortOrder) {
      return;
    }
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: normalizedQuery,
      searchActive: active,
      unreadOnly: state.unreadOnly,
      searchFilter: filterId,
      searchSortOrder: sortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        searchActive: active,
        searchQuery: normalizedQuery,
        searchFilter: filterId,
        searchSortOrder: sortOrder,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
    unawaited(
      _setSearchScope(
        useAllChats:
            active ||
            state.spamSearchActive ||
            _chatFilterRequiresAllChats(filterId),
      ),
    );
  }

  void setUnreadOnly(bool unreadOnly) {
    if (state.unreadOnly == unreadOnly) return;
    final derived = _deriveChatViews(
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      unreadOnly: unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        unreadOnly: unreadOnly,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  void updateSpamSearchSnapshot({
    required bool active,
    required String query,
    required SearchFilterId? filterId,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = active ? query.trim() : '';
    if (state.spamSearchActive == active &&
        state.spamSearchQuery == normalizedQuery &&
        state.spamSearchFilter == filterId &&
        state.spamSearchSortOrder == sortOrder) {
      return;
    }
    final spamVisibleItems = _deriveSpamItems(
      items: state.items ?? const <Chat>[],
      searchQuery: normalizedQuery,
      searchActive: active,
      searchFilter: filterId,
      searchSortOrder: sortOrder,
    );
    emit(
      state.copyWith(
        spamSearchActive: active,
        spamSearchQuery: normalizedQuery,
        spamSearchFilter: filterId,
        spamSearchSortOrder: sortOrder,
        spamVisibleItems: spamVisibleItems,
      ),
    );
    unawaited(
      _setSearchScope(
        useAllChats:
            active ||
            state.searchActive ||
            _chatFilterRequiresAllChats(state.searchFilter),
      ),
    );
  }

  void updateRosterContacts(Set<String> contacts) {
    if (setEquals(state.rosterContacts, contacts)) {
      return;
    }
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: contacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        rosterContacts: contacts,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  void _updateChatFolderRules(List<ChatFolderRule> rules) {
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const [],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: rules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        chatFolderRules: rules,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  void _updateContactFolderRules(Map<String, String> rules) {
    if (mapEquals(state.contactFolderRules, rules)) {
      return;
    }
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: rules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        contactFolderRules: rules,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  static _ChatViewResults _deriveChatViews({
    required List<Chat> items,
    required Set<String> rosterContacts,
    required Map<String, String> contactFolderRules,
    List<ChatFolderRule> chatFolderRules = const [],
    required String searchQuery,
    required bool searchActive,
    required bool unreadOnly,
    required SearchFilterId? searchFilter,
    required SearchSortOrder searchSortOrder,
    required Set<String> selectedJids,
    String? accountFilterJid,
  }) {
    final normalizedQuery = searchActive
        ? searchQuery.trim().toLowerCase()
        : '';
    bool matchesFilter(Chat chat) {
      if (accountFilterJid != null && chat.accountJid != accountFilterJid) {
        return false;
      }
      return switch (searchFilter ?? SearchFilterId.all) {
        SearchFilterId.contacts =>
          !chat.hidden &&
              (chat.isAxiImServerAnnouncementThread ||
                  rosterContacts.contains(chat.chatId)),
        SearchFilterId.nonContacts =>
          !chat.hidden &&
              !chat.isAxiImServerAnnouncementThread &&
              !rosterContacts.contains(chat.chatId),
        SearchFilterId.xmpp => !chat.hidden && chat.transport.isXmpp,
        SearchFilterId.email => !chat.hidden && chat.transport.isEmail,
        SearchFilterId.contactFolderImportant =>
          !chat.hidden &&
              chatMatchesFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                chatFolderRules: chatFolderRules,
                collectionId: SystemMessageCollection.important.id,
              ),
        SearchFilterId.contactFolderReceipts =>
          !chat.hidden &&
              chatMatchesFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                chatFolderRules: chatFolderRules,
                collectionId: SystemMessageCollection.receipts.id,
              ),
        SearchFilterId.contactFolderMarketing =>
          !chat.hidden &&
              chatMatchesFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                chatFolderRules: chatFolderRules,
                collectionId: SystemMessageCollection.marketing.id,
              ),
        SearchFilterId.contactFolderNewsletters =>
          !chat.hidden &&
              chatMatchesFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                chatFolderRules: chatFolderRules,
                collectionId: SystemMessageCollection.newsletters.id,
              ),
        SearchFilterId.hidden => chat.hidden,
        SearchFilterId.all => !chat.hidden,
        SearchFilterId.favorites => !chat.hidden && chat.favorited,
        SearchFilterId.attachments => !chat.hidden,
      };
    }

    bool matchesQuery(Chat chat) {
      if (normalizedQuery.isEmpty) return true;
      final alias = chat.contactDisplayName?.toLowerCase() ?? '';
      return chat.title.toLowerCase().contains(normalizedQuery) ||
          alias.contains(normalizedQuery) ||
          chat.chatId.toLowerCase().contains(normalizedQuery) ||
          (chat.lastMessage?.toLowerCase().contains(normalizedQuery) ??
              false) ||
          (chat.alert?.toLowerCase().contains(normalizedQuery) ?? false);
    }

    final visibleItems =
        items
            .where((chat) => !chat.archived && !chat.spam)
            .where(matchesFilter)
            .where((chat) => !unreadOnly || chat.unreadCount > 0)
            .where(matchesQuery)
            .toList(growable: false)
          ..sort(
            (a, b) =>
                _compareVisibleChats(a, b, searchSortOrder: searchSortOrder),
          );

    final archivedItems = items
        .where((chat) => chat.archived)
        .where(
          (chat) =>
              accountFilterJid == null || chat.accountJid == accountFilterJid,
        )
        .toList(growable: false);
    final selectedChats = selectedJids.isEmpty
        ? const <Chat>[]
        : items
              .where((chat) => selectedJids.contains(chat.chatId))
              .toList(growable: false);
    return _ChatViewResults(
      visibleItems: visibleItems,
      archivedItems: archivedItems,
      selectedChats: selectedChats,
    );
  }

  static List<Chat> _deriveSpamItems({
    required List<Chat> items,
    required String searchQuery,
    required bool searchActive,
    required SearchFilterId? searchFilter,
    required SearchSortOrder searchSortOrder,
  }) {
    final normalizedQuery = searchActive
        ? searchQuery.trim().toLowerCase()
        : '';
    final effectiveFilter = searchActive
        ? (searchFilter ?? SearchFilterId.all)
        : SearchFilterId.all;
    bool matchesFilter(Chat chat) {
      return switch (effectiveFilter) {
        SearchFilterId.email => chat.transport.isEmail,
        SearchFilterId.xmpp => chat.transport.isXmpp,
        _ => true,
      };
    }

    bool matchesQuery(Chat chat) {
      if (normalizedQuery.isEmpty) return true;
      return chat.title.toLowerCase().contains(normalizedQuery) ||
          chat.chatId.toLowerCase().contains(normalizedQuery);
    }

    final visibleItems =
        items
            .where((chat) => chat.spam)
            .where(matchesFilter)
            .where(matchesQuery)
            .toList(growable: false)
          ..sort((a, b) {
            final aTimestamp = a.spamUpdatedAt ?? a.lastChangeTimestamp;
            final bTimestamp = b.spamUpdatedAt ?? b.lastChangeTimestamp;
            return searchSortOrder.isNewestFirst
                ? bTimestamp.compareTo(aTimestamp)
                : aTimestamp.compareTo(bTimestamp);
          });
    return visibleItems;
  }

  static Set<String> _deriveManageableSpamChatIds({
    required List<Chat> items,
    required XmppService xmppService,
  }) => {
    for (final chat in items)
      if (chat.spam &&
          (chat.defaultTransport.isEmail ||
              (chat.type != ChatType.note &&
                  chat.defaultTransport.isXmpp &&
                  xmppService.isPrincipalXmppChatActionTarget(chat))))
        chat.chatId,
  };

  void _updateChats(List<Chat> items) {
    final availableJids = items.map((chat) => chat.chatId).toSet();
    final retainedSelection = state.selectedJids
        .where((jid) => availableJids.contains(jid))
        .toSet();
    final navigation = state.navigation;
    final seededStack = List<String>.of(navigation.stack, growable: false);
    final retainedForward = List<String>.of(
      navigation.forwardStack,
      growable: false,
    );
    final nextOpenJid = seededStack.isEmpty ? null : seededStack.last;
    final shouldKeepChatCalendar =
        navigation.chatCalendarOpen && nextOpenJid != null;
    final nextChatRoute = nextOpenJid == null
        ? ChatRouteIndex.main
        : shouldKeepChatCalendar
        ? ChatRouteIndex.calendar
        : navigation.route.isCalendar
        ? ChatRouteIndex.main
        : navigation.route;
    final nextNavigation = navigation.replace(
      stack: seededStack,
      forwardStack: retainedForward,
      route: nextChatRoute,
      chatCalendarOpen: nextChatRoute.isCalendar,
    );
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: items,
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: retainedSelection,
    );
    final spamVisibleItems = _deriveSpamItems(
      items: items,
      searchQuery: state.spamSearchQuery,
      searchActive: state.spamSearchActive,
      searchFilter: state.spamSearchFilter,
      searchSortOrder: state.spamSearchSortOrder,
    );
    emit(
      state.copyWith(
        navigation: nextNavigation,
        items: items,
        selectedJids: retainedSelection,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
        spamVisibleItems: spamVisibleItems,
        manageableSpamChatIds: _deriveManageableSpamChatIds(
          items: items,
          xmppService: _xmppService,
        ),
      ),
    );
  }

  Chat? _chatFor(String jid, {List<Chat>? items}) {
    for (final chat in items ?? state.items ?? const <Chat>[]) {
      if (chat.chatId == jid) return chat;
    }
    return null;
  }

  void _stageOpenChatUnreadBoundarySeed(String jid) {
    final unreadCount = _chatFor(jid)?.unreadCount ?? 0;
    _chatsService.stageOpenChatUnreadBoundarySeed(
      chatId: jid,
      unreadCount: unreadCount,
    );
  }

  Future<void> openChat({required String jid, ChatRouteIndex? route}) async {
    _stageOpenChatUnreadBoundarySeed(jid);
    final openRoute = route ?? ChatRouteIndex.main;
    emit(
      state.copyWith(
        navigation: state.navigation.open(jid: jid, route: openRoute),
      ),
    );
    await _chatsService.openChat(jid);
  }

  Future<String> ensurePrincipalChatFor(String chatId) async {
    final principalChat = await _chatsService.ensurePrincipalChatFor(chatId);
    return principalChat.chatId;
  }

  Future<List<String>> conversationAccountAddresses({
    MessageTransport? transport,
  }) async {
    final accounts = <String>{};
    if (transport == null || transport.isXmpp) {
      accounts.addAll(await _chatsService.availableXmppConversationAccounts());
    }
    final emailService = _emailService;
    if (emailService != null && (transport == null || transport.isEmail)) {
      accounts.addAll(await emailService.availableEmailConversationAccounts());
    }
    return List<String>.unmodifiable(accounts);
  }

  Future<Contact> resolveConversationRecipient({
    required Contact target,
    required String accountAddress,
  }) async {
    final account = validatedBareAddress(accountAddress)?.toLowerCase();
    final transport = target.configuredTransport;
    if (account == null || transport == null) throw XmppMessageException();
    final sourceChat = target.chat;
    final String? peer;
    if (sourceChat != null) {
      final stored = await _xmppService.loadChat(sourceChat.chatId);
      if (stored == null ||
          stored.accountJid != sourceChat.accountJid ||
          stored.peerJid != sourceChat.peerJid ||
          (transport.isEmail
              ? !stored.supportsEmail
              : !stored.defaultTransport.isXmpp) ||
          stored.isDetachedArchive) {
        throw XmppMessageException();
      }
      final owner = validatedBareAddress(stored.accountJid)?.toLowerCase();
      peer = validatedBareAddress(stored.peerJid)?.toLowerCase();
      if (owner == null || peer == null) throw XmppMessageException();
      if (owner == account) {
        if (!(await conversationAccountAddresses(
              transport: transport,
            )).contains(account) ||
            (stored.type == ChatType.groupChat &&
                owner != normalizedBareAddressValue(selfJid))) {
          throw XmppMessageException();
        }
        return Contact.chat(
          chat: stored,
          shareSignatureEnabled: target.shareSignatureEnabled,
          transport: transport,
        );
      }
      if (stored.type != ChatType.chat) throw XmppMessageException();
    } else {
      peer = validatedBareAddress(target.address)?.toLowerCase();
      if (peer == null) throw XmppMessageException();
    }
    final Chat conversation;
    switch (transport) {
      case MessageTransport.xmpp:
        conversation = await _chatsService.ensureXmppChatForPeer(
          accountJid: account,
          peerJid: peer,
        );
      case MessageTransport.email:
        final emailService = _emailService;
        if (emailService == null) throw XmppMessageException();
        conversation = await emailService.ensureChatForAccountAddress(
          accountAddress: account,
          address: peer,
          displayName: target.displayName,
        );
    }
    if (validatedBareAddress(conversation.accountJid)?.toLowerCase() !=
            account ||
        validatedBareAddress(conversation.peerJid)?.toLowerCase() != peer ||
        (transport.isEmail
            ? !conversation.supportsEmail
            : !conversation.defaultTransport.isXmpp)) {
      throw XmppMessageException();
    }
    return Contact.chat(
      chat: conversation,
      shareSignatureEnabled: target.shareSignatureEnabled,
      transport: transport,
    );
  }

  Future<List<String>> sendingAccountsForRecipients(
    Iterable<Contact> recipients,
  ) async {
    Set<String>? accounts;
    for (final transport
        in recipients.map((target) => target.configuredTransport).toSet()) {
      if (transport == null) return const [];
      final available = (await conversationAccountAddresses(
        transport: transport,
      )).toSet();
      accounts = accounts == null
          ? available
          : accounts.intersection(available);
    }
    return List<String>.unmodifiable(accounts ?? const <String>{});
  }

  Future<Chat?> resolveSystemShareTarget({
    required String conversationId,
    required bool smtpEnabled,
  }) async {
    final chat = await _xmppService.loadChat(conversationId);
    if (chat == null ||
        !SystemShareTargetService.isEligibleChat(
          chat,
          smtpEnabled: smtpEnabled,
        )) {
      return null;
    }
    final owner = validatedBareAddress(chat.accountJid)?.toLowerCase();
    if (owner == null) return null;
    try {
      final target = await resolveConversationRecipient(
        target: Contact.chat(
          chat: chat,
          shareSignatureEnabled: chat.shareSignatureEnabled == true,
        ),
        accountAddress: owner,
      );
      return target.chat;
    } on XmppException {
      return null;
    } on EmailProvisioningException {
      return null;
    } on EmailServiceException {
      return null;
    }
  }

  Future<void> openImportantMessage({
    required String jid,
    required String messageReferenceId,
  }) async {
    final normalizedMessageReferenceId = messageReferenceId.trim();
    if (normalizedMessageReferenceId.isEmpty) {
      await openChat(jid: jid, route: ChatRouteIndex.main);
      return;
    }
    await openChat(jid: jid, route: ChatRouteIndex.main);
    emit(
      state.copyWith(
        navigation: state.navigation.queuePendingOpenMessage(
          jid: jid,
          referenceId: normalizedMessageReferenceId,
        ),
      ),
    );
  }

  void clearPendingOpenMessageSelection({required int requestId}) {
    if (requestId != state.pendingOpenMessageRequestId) {
      return;
    }
    emit(
      state.copyWith(
        navigation: state.navigation.clearPendingOpenMessage(
          requestId: requestId,
        ),
      ),
    );
  }

  Future<void> toggleChat({required String jid}) async {
    if (jid == state.openJid) {
      await closeAllChats();
      return;
    }
    if (state.openCalendar) {
      emit(
        state.copyWith(
          openCalendar: false,
          navigation: state.navigation.closeChatCalendarPanel(),
        ),
      );
    }
    await openChat(jid: jid);
  }

  Future<void> pushChat({required String jid}) async {
    final chat = _chatFor(jid);
    if (chat == null || !chat.defaultTransport.isEmail) {
      await openChat(jid: jid);
      return;
    }
    _stageOpenChatUnreadBoundarySeed(jid);
    emit(
      state.copyWith(
        navigation: state.navigation.push(jid: jid, route: ChatRouteIndex.main),
      ),
    );
    await _chatsService.openChat(jid);
  }

  Future<void> popChat() async {
    final navigation = state.navigation;
    if (navigation.stack.isEmpty) return;
    final nextStack = List<String>.of(navigation.stack)..removeLast();
    final nextOpen = nextStack.isEmpty ? null : nextStack.last;
    const openRoute = ChatRouteIndex.main;
    emit(state.copyWith(navigation: navigation.pop(route: openRoute)));
    if (nextOpen == null) {
      await _chatsService.closeChat();
    } else {
      _stageOpenChatUnreadBoundarySeed(nextOpen);
      await _chatsService.openChat(nextOpen);
    }
  }

  Future<void> restoreChat() async {
    final navigation = state.navigation;
    if (navigation.forwardStack.isEmpty) return;
    final restored = navigation.forwardStack.last;
    _stageOpenChatUnreadBoundarySeed(restored);
    const openRoute = ChatRouteIndex.main;
    emit(
      state.copyWith(
        navigation: navigation.restore(jid: restored, route: openRoute),
      ),
    );
    await _chatsService.openChat(restored);
  }

  Future<void> closeAllChats() async {
    if (state.openStack.isEmpty && state.forwardStack.isEmpty) return;
    emit(state.copyWith(navigation: state.navigation.closeAll()));
    await _chatsService.closeChat();
  }

  void toggleCalendar() {
    if (state.openCalendar) {
      emit(
        state.copyWith(
          openCalendar: false,
          navigation: state.navigation.closeChatCalendarPanel(),
        ),
      );
    } else {
      emit(
        state.copyWith(
          openCalendar: true,
          navigation: state.navigation.closeChatCalendarPanel(),
        ),
      );
    }
  }

  void setOpenChatRoute({required ChatRouteIndex route}) {
    if (state.openChatRoute == route) {
      return;
    }
    emit(
      state.copyWith(
        navigation: state.navigation.setRoute(route),
        openCalendar: route.isCalendar ? false : state.openCalendar,
      ),
    );
  }

  void setChatCalendarOpen({required bool open}) {
    if (state.openChatCalendar == open) {
      return;
    }
    emit(
      state.copyWith(
        navigation: state.navigation.setChatCalendarOpen(open),
        openCalendar: open ? false : state.openCalendar,
      ),
    );
  }

  Future<void> toggleFavorited({
    required String jid,
    required bool favorited,
  }) async {
    await _chatsService.toggleChatFavorited(jid: jid, favorited: favorited);
  }

  Future<void> toggleAttachmentAutoDownload({
    required String jid,
    required bool enabled,
  }) async {
    await _chatsService.toggleChatAttachmentAutoDownload(
      jid: jid,
      value: enabled
          ? AttachmentAutoDownload.allowed
          : AttachmentAutoDownload.blocked,
    );
  }

  Future<bool> resetChatSettingOverrides(
    ChatSettingId settingId, {
    Iterable<String> chatIds = const <String>[],
  }) async {
    final result = await _chatsService.resetChatSettingOverrides(
      settingId,
      chatIds: chatIds,
    );
    return result.published;
  }

  Future<void> toggleArchived({
    required String jid,
    required bool archived,
  }) async {
    if (archived && state.openJid == jid) {
      await closeAllChats();
    }
    await _chatsService.toggleChatArchived(jid: jid, archived: archived);
  }

  Future<void> toggleHidden({required String jid, required bool hidden}) async {
    if (hidden && state.openJid == jid) {
      await closeAllChats();
    }
    await _chatsService.toggleChatHidden(jid: jid, hidden: hidden);
  }

  Future<bool?> setSpamStatus({
    required String chatId,
    required bool spam,
  }) async {
    final storedChatId = chatId.trim();
    if (storedChatId.isEmpty) {
      throw StateError('Cannot update spam state without a chat identity.');
    }
    if (state.spamUpdatingJids.contains(storedChatId)) {
      return null;
    }
    emit(
      state.copyWith(
        spamUpdatingJids: {...state.spamUpdatingJids, storedChatId},
      ),
    );
    bool success = false;
    try {
      final chat = await _xmppService.loadChat(storedChatId);
      if (chat == null) {
        throw StateError('Cannot update spam state for a missing chat.');
      }
      if (chat.defaultTransport.isEmail) {
        final address = chat.antiAbuseTargetAddress;
        if (address.isEmpty) {
          throw StateError('Email chat $storedChatId has no spam address.');
        }
        await _xmppService.setSpamStatus(jid: address, spam: spam);
        success = true;
      } else {
        success = await _xmppService.setXmppChatSpamStatus(
          chatId: storedChatId,
          spam: spam,
        );
      }
    } on XmppException {
      success = false;
    } finally {
      emit(
        state.copyWith(
          spamUpdatingJids: {...state.spamUpdatingJids}..remove(storedChatId),
        ),
      );
    }
    return success;
  }

  Future<bool?> moveSpamToInbox({required String chatId}) =>
      setSpamStatus(chatId: chatId, spam: false);

  Future<List<Message>> loadChatHistory(String jid) {
    return _chatsService.loadCompleteChatHistory(jid: jid);
  }

  Future<ChatsCreateRoomFailure?> createChatRoom({
    required String title,
    String? nickname,
    AvatarUploadPayload? avatar,
  }) async {
    if (state.creationStatus.isLoading) {
      return ChatsCreateRoomFailure.unknown;
    }
    emit(
      state.copyWith(
        creationStatus: RequestStatus.loading,
        creationFailure: null,
      ),
    );
    final mucService = _chatsService as MucService;
    try {
      final roomJid = await mucService.createRoom(
        name: title,
        nickname: nickname,
        avatar: avatar,
      );
      emit(
        state.copyWith(
          creationStatus: RequestStatus.success,
          creationFailure: null,
        ),
      );
      fireAndForget(
        () => openChat(jid: roomJid),
        operationName: 'ChatsCubit.openCreatedRoom',
      );
      return null;
    } on XmppMucCreateConflictException {
      emit(
        state.copyWith(
          creationStatus: RequestStatus.failure,
          creationFailure: ChatsCreateRoomFailure.alreadyExists,
        ),
      );
      return ChatsCreateRoomFailure.alreadyExists;
    } on Exception {
      emit(
        state.copyWith(
          creationStatus: RequestStatus.failure,
          creationFailure: ChatsCreateRoomFailure.unknown,
        ),
      );
      return ChatsCreateRoomFailure.unknown;
    }
  }

  void clearCreationStatus() {
    if (state.creationStatus.isNone) return;
    emit(
      state.copyWith(creationStatus: RequestStatus.none, creationFailure: null),
    );
  }

  Future<void> deleteChat({required String jid}) async {
    if (state.openJid == jid) {
      await closeAllChats();
    }
    await _chatsService.deleteChat(jid: jid);
  }

  Future<void> deleteChatMessages({required String jid}) async {
    final chat = await _resolveChat(jid);
    final emailService = _emailService;
    if (chat != null && chat.defaultTransport.isEmail && emailService != null) {
      try {
        await _deleteEmailMessagesForChat(
          chat: chat,
          emailService: emailService,
        );
      } on Exception {
        // Best-effort: core delete should not block local cleanup.
      }
    }
    await _chatsService.deleteChatMessages(jid: jid);
  }

  Future<void> _deleteEmailMessagesForChat({
    required Chat chat,
    required EmailService emailService,
  }) async {
    final messages = await _xmppService.loadAllMessagesForChat(chat.chatId);
    if (messages.isEmpty) return;
    await emailService.deleteMessages(messages);
  }

  Future<Chat?> _resolveChat(String jid) async {
    final fromState = _chatFor(jid);
    if (fromState != null) return fromState;
    return _xmppService.loadChat(jid);
  }

  Future<bool> renameContact({
    required String jid,
    required String displayName,
  }) async {
    try {
      await _chatsService.renameChatContact(jid: jid, displayName: displayName);
      return true;
    } on XmppAbortedException {
      return false;
    } on XmppContactDirectoryException {
      return false;
    }
  }

  void ensureChatSelected(String jid) {
    if (state.selectedJids.contains(jid)) return;
    final updated = Set<String>.of(state.selectedJids)..add(jid);
    _emitSelectionUpdate(updated);
  }

  void toggleChatSelection(String jid) {
    final updated = Set<String>.of(state.selectedJids);
    if (!updated.remove(jid)) {
      updated.add(jid);
    }
    _emitSelectionUpdate(updated);
  }

  void clearSelection() {
    if (state.selectedJids.isEmpty) return;
    _emitSelectionUpdate(const <String>{});
  }

  void _emitSelectionUpdate(Set<String> selectedJids) {
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      chatFolderRules: state.chatFolderRules,
      searchQuery: state.searchQuery,
      searchActive: state.searchActive,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: selectedJids,
    );
    emit(
      state.copyWith(
        selectedJids: selectedJids,
        visibleItems: derived.visibleItems,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  Future<void> bulkToggleFavorited({required bool favorited}) async {
    final targets = state.selectedJids.toList();
    if (targets.isEmpty) return;
    await Future.wait(
      targets.map(
        (jid) =>
            _chatsService.toggleChatFavorited(jid: jid, favorited: favorited),
      ),
    );
    clearSelection();
  }

  Future<void> bulkToggleArchived({required bool archived}) async {
    final targets = state.selectedJids.toList();
    if (targets.isEmpty) return;
    if (archived && targets.contains(state.openJid)) {
      await closeAllChats();
    }
    await Future.wait(
      targets.map(
        (jid) => _chatsService.toggleChatArchived(jid: jid, archived: archived),
      ),
    );
    clearSelection();
  }

  Future<void> bulkToggleHidden({required bool hidden}) async {
    final targets = state.selectedJids.toList();
    if (targets.isEmpty) return;
    if (hidden && targets.contains(state.openJid)) {
      await closeAllChats();
    }
    await Future.wait(
      targets.map(
        (jid) => _chatsService.toggleChatHidden(jid: jid, hidden: hidden),
      ),
    );
    clearSelection();
  }

  Future<void> bulkDeleteSelectedChats() async {
    final targets = state.selectedJids.toList();
    if (targets.isEmpty) return;
    if (targets.contains(state.openJid)) {
      await closeAllChats();
    }
    await Future.wait(targets.map((jid) => _chatsService.deleteChat(jid: jid)));
    clearSelection();
  }

  Future<int> countChatHistoryMessages(String jid) async {
    return _xmppService.countChatMessages(jid);
  }

  Future<List<Message>> loadChatHistoryPage({
    required String jid,
    required int offset,
    required int limit,
  }) async {
    return _xmppService.loadChatMessagesPage(jid, start: offset, end: limit);
  }

  String? get selfJid => _xmppService.myJid;
}
