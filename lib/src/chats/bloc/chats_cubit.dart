// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/chats/utils/chat_history_exporter.dart';
import 'package:axichat/src/chats/utils/message_exporter.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/app_locale_resolution.dart';
import 'package:axichat/src/share/system_share_target_service.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'chats_cubit.freezed.dart';

part 'chats_state.dart';

enum ChatOpenResult { opened, cancelled, unavailable }

enum ChatListRefreshResult { refreshed, failed, cancelled }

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

class _ChatSearch {
  _ChatSearch(this.strings, this.query);

  final AppLocalizations strings;
  final String query;
  final _matches = Expando<bool>();

  bool matches(Chat chat) {
    final message = chat.latestMessage;
    return chat
            .displayNameWithSelfTitle(strings.chatSelfTitle)
            .toLowerCase()
            .contains(query) ||
        (!chat.isSelfChat && chat.title.toLowerCase().contains(query)) ||
        chat.peerJid?.toLowerCase().contains(query) == true ||
        chat.chatId.toLowerCase().contains(query) ||
        chat.alert?.toLowerCase().contains(query) == true ||
        (message != null &&
            (_matches[message] ??= message.contains(query, strings)));
  }
}

class _ChatViewResults {
  const _ChatViewResults({
    required this.visibleItems,
    required this.pendingSearchPreviews,
    required this.archivedItems,
    required this.selectedChats,
  });

  final List<Chat> visibleItems;
  final bool pendingSearchPreviews;
  final List<Chat> archivedItems;
  final List<Chat> selectedChats;
}

enum ChatsCreateRoomFailure {
  alreadyExists,
  unknown;

  String resolve(AppLocalizations l10n) => switch (this) {
    ChatsCreateRoomFailure.alreadyExists => l10n.chatsCreateGroupAlreadyExists,
    ChatsCreateRoomFailure.unknown => l10n.chatsCreateGroupFailure,
  };
}

bool chatMatchesContactFolderRule({
  required Chat chat,
  required Map<String, String> contactFolderRules,
  required String collectionId,
}) {
  return chat.contactFolderAddressKeys.any(
    (key) => contactFolderRules[key] == collectionId,
  );
}

class RequestPreviewsCubit extends Cubit<Map<String, ChatMessagePreview>> {
  RequestPreviewsCubit(ChatsService service) : super(const {}) {
    _subscription = service
        .requestPreviewsStream(
          _changes.stream.map((_) => _rows.values.toSet()).distinct(setEquals),
        )
        .listen(emit);
  }

  final _rows = <Object, String>{};
  late final StreamController<void> _changes = StreamController<void>.broadcast(
    onListen: () => _changes.add(null),
  );
  late final StreamSubscription<Map<String, ChatMessagePreview>> _subscription;

  VoidCallback watchPreview(String chatId) {
    final token = Object();
    _rows[token] = chatId;
    _changes.add(null);
    return () {
      _rows.remove(token);
      _changes.add(null);
    };
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await _changes.close();
    return super.close();
  }
}

class ChatsCubit extends Cubit<ChatsState> {
  ChatsCubit({
    LinkedXmppAccountService? linkedXmpp,
    required XmppService xmppService,
    EmailService? emailService,
    Future<bool>? Function(String currentChatId, String nextChatId)?
    prepareChatSwitch,
  }) : _linkedXmpp = linkedXmpp,
       _prepareChatSwitch = prepareChatSwitch,
       _chatsService = xmppService,
       _xmppService = xmppService,
       _emailService = emailService,
       super(_seedInitialState(xmppService, xmppService.cachedChatList)) {
    _providerSpamMoveSubscription = emailService?.providerSpamMoveStream.listen(
      (update) => emit(state.copyWith(providerSpamMoveUpdate: update)),
    );
    _chatsSubscription = _listenToChats(limit: _chatListLimit);
    _messageRequestsSubscription = _listenToRequests();
    _unreadCountsSubscription = _chatsService.chatUnreadCountsStream().listen(
      (counts) => emit(
        state.copyWith(
          unreadCounts: counts,
          messageRequestCount: counts.requestIds.length,
        ),
      ),
    );
    _spamEntriesSubscription = _listenToSpam();
    _accountJidsSubscription = _chatsService.chatAccountJidsStream().listen(
      (accounts) => emit(state.copyWith(accountJids: accounts)),
    );
    _recipientAddressSuggestionsSubscription = _chatsService
        .recipientAddressSuggestionsStream()
        .listen(_updateRecipientAddressSuggestions);
    _demoResetSubscription = _xmppService.demoResetStream.listen(
      (_) => _handleDemoReset(),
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
      search: null,
      unreadOnly: false,
      searchFilter: SearchFilterId.all,
      searchSortOrder: SearchSortOrder.newestFirst,
      selectedJids: const <String>{},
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
      pendingSearchPreviews: derived.pendingSearchPreviews,
      archivedItems: derived.archivedItems,
      selectedChats: derived.selectedChats,
    );
  }

  final ChatsService _chatsService;
  final XmppService _xmppService;
  EmailService? _emailService;
  StreamSubscription<ProviderSpamMoveUpdate>? _providerSpamMoveSubscription;

  static const int _chatListPageSize = 50;
  var _search = _ChatSearch(lookupAppLocalizations(appDefaultLocale), '');
  int _chatListLimit = _chatListPageSize;
  int _archiveLimit = _chatListPageSize;
  int _requestLimit = _chatListPageSize;
  late StreamSubscription<List<Chat>> _chatsSubscription;
  Future<void>? _chatListResubscribeTask;
  late StreamSubscription<List<Chat>> _messageRequestsSubscription;
  late final StreamSubscription<ChatUnreadCounts> _unreadCountsSubscription;
  List<Chat> _messageRequests = const <Chat>[];
  late StreamSubscription<SpamPage> _spamEntriesSubscription;
  int _spamLimit = _chatListPageSize;
  List<SpamListEntry> _spamEntries = const <SpamListEntry>[];
  late final StreamSubscription<List<String>> _accountJidsSubscription;
  late final StreamSubscription<List<String>>
  _recipientAddressSuggestionsSubscription;
  late final StreamSubscription<void> _demoResetSubscription;
  late final StreamSubscription<Map<String, String>>
  _contactFolderRulesSubscription;
  final List<Timer> _exportCleanupTimers = [];

  Future<void> updateEmailService(EmailService? emailService) async {
    if (identical(_emailService, emailService)) return;
    final previous = _providerSpamMoveSubscription;
    _emailService = emailService;
    _providerSpamMoveSubscription = emailService?.providerSpamMoveStream.listen(
      (update) => emit(state.copyWith(providerSpamMoveUpdate: update)),
    );
    emit(state.copyWith(providerSpamMoveUpdate: null));
    await previous?.cancel();
  }

  @override
  Future<void> close() async {
    _contactRefreshes.clear();
    for (final timer in _exportCleanupTimers) {
      timer.cancel();
    }
    _exportCleanupTimers.clear();
    await _providerSpamMoveSubscription?.cancel();
    await _chatListResubscribeTask;
    await _chatsSubscription.cancel();
    await _messageRequestsSubscription.cancel();
    await _unreadCountsSubscription.cancel();
    await _spamEntriesSubscription.cancel();
    await _accountJidsSubscription.cancel();
    await _recipientAddressSuggestionsSubscription.cancel();
    await _demoResetSubscription.cancel();
    await _contactFolderRulesSubscription.cancel();
    return super.close();
  }

  bool _searchingAllChats = false;

  StreamSubscription<List<Chat>> _listenToChats({required int limit}) {
    final allChats = _searchingAllChats;
    final stream = allChats
        ? _chatsService.allChatsStream()
        : _chatsService.homeChatsStream(
            recentLimit: limit,
            archiveLimit: _archiveLimit,
          );
    return stream.listen(
      (items) {
        if (allChats == _searchingAllChats) _updateChats(items);
      },
      onDone: () {
        if (allChats && _searchingAllChats) {
          emit(
            state.copyWith(
              hasChatDirectory: true,
              pendingSearchPreviews: false,
            ),
          );
        }
      },
    );
  }

  Future<void> _setSearchScope({required bool useAllChats}) async {
    useAllChats = useAllChats || state.accountFilterJid != null;
    if (_searchingAllChats == useAllChats) {
      return;
    }
    _searchingAllChats = useAllChats;
    final task = _replaceChatsSubscription();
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

  final LinkedXmppAccountService? _linkedXmpp;
  final _contactRefreshes =
      <
        (String, int, String?, SearchFilterId?),
        ({int? stream, Future<ChatListRefreshResult> result})
      >{};

  Future<ChatListRefreshResult> refreshList({
    SearchFilterId? filter,
    bool contacts = false,
    bool spam = false,
  }) async {
    final principal = _xmppService.myJid;
    final accountJid = spam ? null : state.accountFilterJid;
    ChatListRefreshResult failure() {
      if (contacts && state.accountFilterJid == accountJid) {
        final revision = (state.contactRefreshFailure?.revision ?? 0) + 1;
        final event = (revision: revision, filter: filter);
        emit(state.copyWith(contactRefreshFailure: event));
      }
      return ChatListRefreshResult.failed;
    }

    if (principal == null) return failure();
    final includeXmpp = !spam && filter != SearchFilterId.email;
    final includePrincipal =
        includeXmpp && (accountJid == null || accountJid == principal);

    Future<bool> refresh() => _refreshSources(
      principal: principal,
      accountJid: accountJid,
      contacts: contacts,
      includePrincipal: includePrincipal,
      linked: includeXmpp && accountJid != principal ? _linkedXmpp : null,
      email: filter != SearchFilterId.xmpp ? _emailService : null,
    );
    if (!contacts) {
      return await refresh()
          ? ChatListRefreshResult.refreshed
          : ChatListRefreshResult.failed;
    }
    final epoch = _xmppService.lifecycleEpoch;
    final key = (principal, epoch, accountJid, filter);
    final stream = includePrincipal && _xmppService.protocolActionsReady
        ? _xmppService.negotiatedStreamEpoch
        : null;
    final pending = _contactRefreshes[key];
    if (pending != null && pending.stream == stream) return pending.result;

    late final Future<ChatListRefreshResult> task;
    bool current() =>
        _contactRefreshes[key]?.result == task &&
        _xmppService.lifecycleEpoch == epoch &&
        _xmppService.myJid == principal;

    Future<ChatListRefreshResult> run() async {
      final ok = stream != null
          ? await _xmppService.withContactRefresh(
              () async =>
                  await refresh() &&
                  current() &&
                  stream == _xmppService.negotiatedStreamEpoch,
            )
          : await refresh();
      if (!current()) return ChatListRefreshResult.cancelled;
      return ok ? ChatListRefreshResult.refreshed : failure();
    }

    task = run();
    _contactRefreshes[key] = (stream: stream, result: task);
    try {
      return await task;
    } finally {
      if (_contactRefreshes[key]?.result == task) _contactRefreshes.remove(key);
    }
  }

  Future<bool> _refreshSources({
    required String principal,
    required String? accountJid,
    required bool contacts,
    required bool includePrincipal,
    required LinkedXmppAccountService? linked,
    required EmailService? email,
  }) async {
    try {
      final results = await Future.wait<bool?>([
        if (includePrincipal)
          if (!_xmppService.protocolActionsReady)
            Future.value(false)
          else if (contacts) ...[
            _xmppService.requestRoster(),
            _xmppService.syncContactsSnapshot(),
          ] else
            _xmppService.syncGlobalMamCatchUpForRefresh().then(
              (outcome) =>
                  outcome == MamGlobalSyncOutcome.completed ||
                  outcome == MamGlobalSyncOutcome.skippedResumed,
            ),
        if (linked != null)
          linked.refreshList(accountJid: accountJid, rosterOnly: contacts),
        if (email != null)
          _refreshEmailList(email, accountJid, contacts: contacts),
      ]).timeout(const Duration(seconds: 20));
      return results.contains(true) &&
          !results.contains(false) &&
          _xmppService.myJid == principal;
    } on XmppException {
      return false;
    } on EmailProvisioningException {
      return false;
    } on EmailServiceException {
      return false;
    } on LinkedXmppAccountException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  Future<bool?> _refreshEmailList(
    EmailService email,
    String? accountJid, {
    required bool contacts,
  }) async {
    if (!email.hasActiveSession) return null;
    if (accountJid != null &&
        !await email.isAccountAddressAvailable(accountJid)) {
      return null;
    }
    if (contacts) {
      if (accountJid != null &&
          !sameNormalizedAddressValue(
            accountJid,
            email.activeAccount?.address,
          )) {
        return false;
      }
      return email.syncContactsForHomeRefresh();
    }
    if (accountJid != null) return email.refreshAccountMessages(accountJid);
    return email.refreshHistoryForHomeRefresh();
  }

  Future<List<Chat>> allChats() => _chatsService.allChats();

  Future<void> loadMoreChats({bool archived = false}) async {
    if (_searchingAllChats || (!archived && state.unreadOnly)) return;
    if (archived
        ? state.archivedItems.length < _archiveLimit
        : (state.items?.where((chat) => !chat.archived).length ?? 0) <
              _chatListLimit) {
      return;
    }
    final pending = _chatListResubscribeTask;
    if (pending != null) {
      await pending;
      return;
    }
    if (archived) {
      _archiveLimit += _chatListPageSize;
    } else {
      _chatListLimit += _chatListPageSize;
    }
    final task = _replaceChatsSubscription();
    _chatListResubscribeTask = task;
    try {
      await task;
    } finally {
      if (identical(_chatListResubscribeTask, task)) {
        _chatListResubscribeTask = null;
      }
    }
  }

  Future<void> _replaceChatsSubscription() async {
    final pending = _chatListResubscribeTask;
    await pending;
    final previous = _chatsSubscription;
    await previous.cancel();
    _chatsSubscription = _listenToChats(limit: _chatListLimit);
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
      search: _search,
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
        pendingSearchPreviews: derived.pendingSearchPreviews,
        archivedItems: derived.archivedItems,
      ),
    );
    updateRequestSearchSnapshot(
      query: state.requestSearchQuery,
      filterId: state.requestSearchFilter,
      sortOrder: state.requestSearchSortOrder,
      refresh: true,
    );
    await _setSearchScope(
      useAllChats:
          state.searchActive ||
          state.spamSearchActive ||
          _chatFilterRequiresAllChats(state.searchFilter),
    );
  }

  void updateSearchSnapshot({
    AppLocalizations? strings,
    required bool active,
    required String query,
    required SearchFilterId? filterId,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = active ? query.trim() : '';
    final nextStrings = strings ?? _search.strings;
    if (_search.strings.localeName == nextStrings.localeName &&
        state.searchActive == active &&
        state.searchQuery == normalizedQuery &&
        state.searchFilter == filterId &&
        state.searchSortOrder == sortOrder) {
      return;
    }
    if (_search.strings.localeName != nextStrings.localeName ||
        state.searchQuery != normalizedQuery) {
      _search = _ChatSearch(nextStrings, normalizedQuery.toLowerCase());
    }
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      search: _search,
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
        pendingSearchPreviews: derived.pendingSearchPreviews,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
    unawaited(
      _setSearchScope(
        useAllChats: active || _chatFilterRequiresAllChats(filterId),
      ),
    );
  }

  void setUnreadOnly(bool unreadOnly) {
    if (state.unreadOnly == unreadOnly) return;
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      search: _search,
      unreadOnly: unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        unreadOnly: unreadOnly,
        visibleItems: derived.visibleItems,
        pendingSearchPreviews: derived.pendingSearchPreviews,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  void updateSpamSearchSnapshot({
    required bool active,
    required String query,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = active ? query.trim() : '';
    if (state.spamSearchActive == active &&
        state.spamSearchQuery == normalizedQuery &&
        state.spamSearchSortOrder == sortOrder) {
      return;
    }
    final previousQuery = state.spamSearchQuery;
    final previousSort = state.spamSearchSortOrder;
    emit(
      state.copyWith(
        spamEntries: _deriveSpamEntries(
          _spamEntries,
          query: normalizedQuery,
          sortOrder: sortOrder,
        ),
        spamSearchActive: active,
        spamSearchQuery: normalizedQuery,
        spamSearchSortOrder: sortOrder,
      ),
    );
    if (previousQuery.isEmpty == normalizedQuery.isEmpty &&
        (normalizedQuery.isNotEmpty || previousSort == sortOrder)) {
      return;
    }
    _spamLimit = _chatListPageSize;
    _replaceSpam();
  }

  StreamSubscription<SpamPage> _listenToSpam() => _chatsService
      .spamEntriesStream(
        limit: state.isSpamFiltered ? null : _spamLimit,
        newestFirst: state.spamSearchSortOrder.isNewestFirst,
      )
      .listen(_updateSpamEntries);

  void _replaceSpam() {
    unawaited(_spamEntriesSubscription.cancel());
    _spamEntriesSubscription = _listenToSpam();
  }

  void loadMoreSpam() {
    if (state.isSpamFiltered || _spamEntries.length < _spamLimit) return;
    _spamLimit += _chatListPageSize;
    _replaceSpam();
  }

  void _updateSpamEntries(SpamPage page) {
    final entries = _spamEntries = page.entries;
    emit(
      state.copyWith(
        spamEntries: _deriveSpamEntries(
          entries,
          query: state.spamSearchQuery,
          sortOrder: state.spamSearchSortOrder,
        ),

        spamUnreadCount: page.unreadCount,
      ),
    );
  }

  List<SpamListEntry> _deriveSpamEntries(
    List<SpamListEntry> entries, {
    required String query,
    required SearchSortOrder sortOrder,
  }) {
    final normalized = query.trim().toLowerCase();
    return entries
        .where(
          (entry) =>
              !entry.chat.hidden &&
              (normalized.isEmpty ||
                  entry.chat.title.toLowerCase().contains(normalized) ||
                  entry.chat.peerJid?.toLowerCase().contains(normalized) ==
                      true ||
                  entry.messages.any(
                    (message) =>
                        message.subject?.toLowerCase().contains(normalized) ==
                            true ||
                        message.plainText.toLowerCase().contains(normalized),
                  )),
        )
        .toList(growable: false)
      ..sort(
        (a, b) => sortOrder.isNewestFirst
            ? b.timestamp.compareTo(a.timestamp)
            : a.timestamp.compareTo(b.timestamp),
      );
  }

  Future<void> setProviderMessageSpam({
    required String chatId,
    required String stanzaId,
    required bool spam,
  }) async {
    final service = _emailService;
    if (service == null) throw const EmailServiceStoppingException();
    await service.setProviderMessageSpam(
      chatId: chatId,
      stanzaId: stanzaId,
      spam: spam,
    );
  }

  Future<bool> prepareProviderSpamMessage({
    required String chatId,
    required String stanzaId,
  }) async {
    final service = _emailService;
    if (service == null) throw const EmailServiceStoppingException();
    return service.prepareProviderSpamMessage(
      chatId: chatId,
      stanzaId: stanzaId,
    );
  }

  Future<void> markProviderSpamRead({
    required String chatId,
    required String stanzaId,
  }) async {
    final service = _emailService;
    if (service == null) throw const EmailServiceStoppingException();
    await service.markProviderSpamRead(chatId: chatId, stanzaId: stanzaId);
  }

  bool get _filteringRequests =>
      state.accountFilterJid != null ||
      state.requestSearchQuery.isNotEmpty ||
      state.requestSearchFilter == SearchFilterId.xmpp ||
      state.requestSearchFilter == SearchFilterId.email ||
      !state.requestSearchSortOrder.isNewestFirst;

  StreamSubscription<List<Chat>> _listenToRequests() => _chatsService
      .messageRequestsStream(limit: _filteringRequests ? null : _requestLimit)
      .listen(_updateMessageRequests);

  void _replaceRequests() {
    unawaited(_messageRequestsSubscription.cancel());
    _messageRequestsSubscription = _listenToRequests();
  }

  void loadMoreRequests() {
    if (_filteringRequests || _messageRequests.length < _requestLimit) return;
    _requestLimit += _chatListPageSize;
    _replaceRequests();
  }

  void _updateMessageRequests(List<Chat> chats) {
    _messageRequests = chats;
    emit(
      state.copyWith(
        messageRequestCount: _filteringRequests
            ? chats.length
            : state.unreadCounts.requestIds.length,
        allMessageRequests: List.unmodifiable(chats),
        contactActionChatIds: {
          for (final chat in chats)
            if (_xmppService.canManageChatContact(chat)) chat.chatId,
        },

        messageRequests: _deriveRequestItems(
          chats,
          query: state.requestSearchQuery,
          filterId: state.requestSearchFilter,
          sortOrder: state.requestSearchSortOrder,
        ),
      ),
    );
  }

  List<Chat> _deriveRequestItems(
    List<Chat> chats, {
    required String query,
    required SearchFilterId? filterId,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    return chats
        .where(
          (chat) =>
              chat.isMessageRequest &&
              !chat.savedContact &&
              !chat.spam &&
              !chat.hidden &&
              !chat.archived &&
              chat.hasNonSpamMessages &&
              (state.accountFilterJid == null ||
                  chat.accountJid == state.accountFilterJid) &&
              (filterId != SearchFilterId.email || chat.transport.isEmail) &&
              (filterId != SearchFilterId.xmpp || chat.transport.isXmpp) &&
              (normalizedQuery.isEmpty ||
                  chat.title.toLowerCase().contains(normalizedQuery) ||
                  chat.peerJid?.toLowerCase().contains(normalizedQuery) ==
                      true),
        )
        .toList(growable: false)
      ..sort(
        (a, b) => compareChatsByMessageActivity(
          a,
          b,
          newestFirst: sortOrder.isNewestFirst,
        ),
      );
  }

  void updateRequestSearchSnapshot({
    required String query,
    SearchFilterId? filterId,
    required SearchSortOrder sortOrder,
    bool refresh = false,
  }) {
    if (!refresh &&
        state.requestSearchQuery == query &&
        state.requestSearchFilter == filterId &&
        state.requestSearchSortOrder == sortOrder) {
      return;
    }
    final wasFiltering = _filteringRequests;
    emit(
      state.copyWith(
        requestSearchQuery: query,
        requestSearchSortOrder: sortOrder,
        requestSearchFilter: filterId,
        messageRequests: _deriveRequestItems(
          _messageRequests,
          query: query,
          filterId: filterId,
          sortOrder: sortOrder,
        ),
      ),
    );
    if (refresh || wasFiltering != _filteringRequests) {
      _requestLimit = _chatListPageSize;
      _replaceRequests();
    }
  }

  Future<void> addChatContact({required String chatId}) =>
      _xmppService.setChatContact(chatId: chatId, contact: true);

  Future<void> setRequestPlacement({
    required String chatId,
    required ChatRequestPlacement placement,
  }) => _chatsService.setChatRequestPlacement(
    chatId: chatId,
    placement: placement,
  );

  void updateRosterContacts(Set<String> contacts) {
    if (setEquals(state.rosterContacts, contacts)) {
      return;
    }
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: state.items ?? const <Chat>[],
      rosterContacts: contacts,
      contactFolderRules: state.contactFolderRules,
      search: _search,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        rosterContacts: contacts,
        visibleItems: derived.visibleItems,
        pendingSearchPreviews: derived.pendingSearchPreviews,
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
      search: _search,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: state.selectedJids,
    );
    emit(
      state.copyWith(
        contactFolderRules: rules,
        visibleItems: derived.visibleItems,
        pendingSearchPreviews: derived.pendingSearchPreviews,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
      ),
    );
  }

  static _ChatViewResults _deriveChatViews({
    required List<Chat> items,
    required Set<String> rosterContacts,
    required Map<String, String> contactFolderRules,
    required _ChatSearch? search,
    required bool unreadOnly,
    required SearchFilterId? searchFilter,
    required SearchSortOrder searchSortOrder,
    required Set<String> selectedJids,
    String? accountFilterJid,
  }) {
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
              chatMatchesContactFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                collectionId: SystemMessageCollection.important.id,
              ),
        SearchFilterId.contactFolderReceipts =>
          !chat.hidden &&
              chatMatchesContactFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                collectionId: SystemMessageCollection.receipts.id,
              ),
        SearchFilterId.contactFolderMarketing =>
          !chat.hidden &&
              chatMatchesContactFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                collectionId: SystemMessageCollection.marketing.id,
              ),
        SearchFilterId.contactFolderNewsletters =>
          !chat.hidden &&
              chatMatchesContactFolderRule(
                chat: chat,
                contactFolderRules: contactFolderRules,
                collectionId: SystemMessageCollection.newsletters.id,
              ),
        SearchFilterId.hidden => chat.hidden,
        SearchFilterId.all => !chat.hidden,
        SearchFilterId.favorites => !chat.hidden && chat.favorited,
        SearchFilterId.attachments => !chat.hidden,
      };
    }

    var pendingSearchPreviews = false;
    bool matchesQuery(Chat chat) {
      if (search == null || search.query.isEmpty) return true;
      if (chat.latestMessage?.pendingSource != null) {
        pendingSearchPreviews = true;
      }
      return search.matches(chat);
    }

    final visibleItems =
        items
            .where(
              (chat) =>
                  searchFilter == SearchFilterId.hidden ||
                  (!chat.archived &&
                      !chat.spam &&
                      !chat.isMessageRequest &&
                      chat.hasNonSpamMessages),
            )
            .where(matchesFilter)
            .where((chat) => !unreadOnly || chat.unreadCount > 0)
            .where(matchesQuery)
            .toList(growable: false)
          ..sort(
            (a, b) => compareChatsByMessageActivity(
              a,
              b,
              newestFirst: searchSortOrder.isNewestFirst,
            ),
          );

    final archivedItems = items
        .where((chat) => chat.archived && !chat.hidden)
        .where(
          (chat) =>
              accountFilterJid == null || chat.accountJid == accountFilterJid,
        )
        .toList(growable: false);
    return _ChatViewResults(
      visibleItems: visibleItems,
      pendingSearchPreviews: pendingSearchPreviews,
      archivedItems: archivedItems,
      selectedChats: _selectedChats(items, selectedJids),
    );
  }

  static List<Chat> _selectedChats(
    List<Chat> items,
    Set<String> selectedJids,
  ) => selectedJids.isEmpty
      ? const <Chat>[]
      : items
            .where((chat) => selectedJids.contains(chat.chatId))
            .toList(growable: false);

  void _updateChats(List<Chat> items) {
    final retainedSelection = state.selectedJids.isEmpty
        ? const <String>{}
        : state.selectedJids.intersection(
            items.map((chat) => chat.chatId).toSet(),
          );
    final navigation = state.navigation;
    final nextChatRoute = navigation.openJid == null
        ? ChatRouteIndex.main
        : navigation.chatCalendarOpen
        ? ChatRouteIndex.calendar
        : navigation.route.isCalendar
        ? ChatRouteIndex.main
        : navigation.route;
    final derived = _deriveChatViews(
      accountFilterJid: state.accountFilterJid,
      items: items,
      rosterContacts: state.rosterContacts,
      contactFolderRules: state.contactFolderRules,
      search: _search,
      unreadOnly: state.unreadOnly,
      searchFilter: state.searchFilter,
      searchSortOrder: state.searchSortOrder,
      selectedJids: retainedSelection,
    );
    emit(
      state.copyWith(
        navigation: navigation.setRoute(nextChatRoute),
        items: items,
        hasChatDirectory: _searchingAllChats,
        selectedJids: retainedSelection,
        visibleItems: derived.visibleItems,
        pendingSearchPreviews: derived.pendingSearchPreviews,
        archivedItems: derived.archivedItems,
        selectedChats: derived.selectedChats,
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

  final Future<bool>? Function(String currentChatId, String nextChatId)?
  _prepareChatSwitch;

  Future<bool>? _beforeSwitch(String nextChatId) {
    final currentChatId = state.openJid;
    if (currentChatId == null || currentChatId == nextChatId) return null;
    return _prepareChatSwitch?.call(currentChatId, nextChatId);
  }

  Future<void> openChat({
    required String jid,
    ChatRouteIndex? route,
    MessageTransport? composerTransport,
  }) async {
    final navigation = state.navigation;
    final permission = _beforeSwitch(jid);
    if (permission != null &&
        (!await permission || state.navigation != navigation)) {
      return;
    }
    _stageOpenChatUnreadBoundarySeed(jid);
    final openRoute = route ?? ChatRouteIndex.main;
    emit(
      state.copyWith(
        navigation: state.navigation.open(
          jid: jid,
          route: openRoute,
          composerTransport: composerTransport,
        ),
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

  Future<List<ConversationAccountChoice>> conversationAccountChoices({
    required Set<MessageTransport> transports,
    bool forSending = true,
    bool includeIncompatible = false,
    Iterable<String> xmppRecipientAddresses = const [],
  }) async {
    String? roomOwner;
    for (final peer in xmppRecipientAddresses) {
      final room = await _xmppService.principalRoomForPeer(peer);
      if (room != null) {
        roomOwner = room.accountJid;
        break;
      }
    }
    final xmppAccounts = {
      if (includeIncompatible || transports.contains(MessageTransport.xmpp))
        for (final account
            in await _chatsService.xmppConversationAccountChoices())
          account.address: account,
    };
    final emailService = _emailService;
    final emailAccounts = <String, ConversationAccountChoice>{
      if (emailService != null &&
          (includeIncompatible || transports.contains(MessageTransport.email)))
        for (final account
            in await emailService.emailConversationAccountChoices())
          account.address: account,
    };
    final choices = <ConversationAccountChoice>[];
    for (final address in {...xmppAccounts.keys, ...emailAccounts.keys}) {
      if (roomOwner != null && address != roomOwner) continue;
      choices.add(
        ConversationAccountChoice.forRecipients(
          address: address,
          requiredTransports: transports,
          forSending: forSending,
          xmpp: xmppAccounts[address],
          email: emailAccounts[address],
        ),
      );
    }
    return List<ConversationAccountChoice>.unmodifiable(choices);
  }

  Future<bool> isComposeRoomAddress(String address) {
    final account = selfJid;
    if (account == null) throw XmppAbortedException();
    return _xmppService.isKnownXmppRoom(accountJid: account, peerJid: address);
  }

  Future<MessageTransport?> recipientDomainHint(String domain) =>
      lookupRecipientDomainTransport(domain);

  Future<Set<MessageTransport>> knownRecipientTransports(String address) async {
    final key = contactDirectoryAddressKey(address);
    if (key.isEmpty) return {};
    if (await _xmppService.principalRoomForPeer(address) != null) {
      return {MessageTransport.xmpp};
    }
    final contacts = await _xmppService.loadContactDirectorySnapshot();
    return {
      for (final contact in contacts)
        if (contactDirectoryAddressKey(contact.address) == key) ...{
          if (contact.hasXmppRoster) MessageTransport.xmpp,
          if (contact.hasEmailContact) MessageTransport.email,
        },
    };
  }

  Future<Contact> resolveConversationRecipient({
    required Contact target,
    required String accountAddress,
    bool provisional = false,
  }) async {
    final transport = target.configuredTransport;
    final account = transport?.addressKey(accountAddress);
    if (account == null || transport == null) throw XmppMessageException();
    final sourceChat = target.chat;
    final String? peer;
    final String? contactName;
    if (sourceChat != null) {
      final stored = await _xmppService.loadChat(sourceChat.chatId);
      if (stored == null ||
          stored.accountJid != sourceChat.accountJid ||
          stored.peerJid != sourceChat.peerJid ||
          (transport.isEmail
              ? !stored.supportsEmail &&
                    !stored.supportsEmailOutboundOverrideForDomain(
                      addressDomainPart(_emailService?.selfSenderJid),
                    )
              : !stored.supportsXmpp) ||
          stored.isDetachedArchive) {
        throw XmppMessageException();
      }
      final owner = transport.addressKey(stored.accountJid);
      contactName = stored.contactDisplayName;
      peer = transport.addressKey(stored.peerJid);
      if (owner == null || peer == null) throw XmppMessageException();
      if (owner == account) {
        final accounts = await conversationAccountChoices(
          transports: {transport},
          forSending: !provisional,
        );
        if (!accounts.any(
              (choice) => choice.address == account && choice.isAvailable,
            ) ||
            (stored.type == ChatType.groupChat &&
                owner != normalizedBareAddressValue(selfJid))) {
          throw XmppMessageException();
        }
        if (transport.isEmail
            ? stored.supportsEmail
            : stored.defaultTransport.isXmpp) {
          return Contact.chat(chat: stored, transport: transport);
        }
      }
      if (stored.type != ChatType.chat) throw XmppMessageException();
    } else {
      contactName = target.providedDisplayName;
      peer = transport.addressKey(target.address);
      if (peer == null) throw XmppMessageException();
    }
    final Chat conversation;
    switch (transport) {
      case MessageTransport.xmpp:
        conversation = await _chatsService.ensureXmppChatForPeer(
          accountJid: account,
          peerJid: peer,
          provisional: provisional,
        );
      case MessageTransport.email:
        final emailService = _emailService;
        if (emailService == null) throw XmppMessageException();
        conversation = await emailService.ensureChatForAccountAddress(
          accountAddress: account,
          address: peer,
          displayName: contactName,
          provisional: provisional,
        );
    }
    if (transport.addressKey(conversation.accountJid) != account ||
        transport.addressKey(conversation.peerJid) != peer ||
        (transport.isEmail
            ? !conversation.supportsEmail
            : !conversation.defaultTransport.isXmpp)) {
      throw XmppMessageException();
    }
    final selected = await _xmppService.loadChat(conversation.chatId);
    if (selected == null ||
        selected.accountJid != conversation.accountJid ||
        selected.peerJid != conversation.peerJid) {
      throw XmppMessageException();
    }
    return Contact.chat(chat: selected, transport: transport);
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

  Future<ResolvedDraftRecipient> resolveDraftRecipientForChat({
    required String chatId,
    required MessageTransport transport,
  }) => _xmppService.resolveDraftRecipientForChat(
    chatId: chatId,
    transport: transport,
  );

  Future<Chat?> resolveSystemShareTarget({
    required String conversationId,
    required bool smtpEnabled,
  }) async {
    final chat = await _xmppService.loadChat(conversationId);
    if (chat == null ||
        chat.chatId != conversationId ||
        !SystemShareTargetService.isEligibleChat(
          chat,
          smtpEnabled: smtpEnabled,
        )) {
      return null;
    }
    return chat;
  }

  Future<void> openImportantMessage({
    required String jid,
    required String messageReferenceId,
  }) async {
    final normalizedMessageReferenceId = messageReferenceId.trim();
    await openChat(jid: jid, route: ChatRouteIndex.main);
    if (state.openJid != jid || normalizedMessageReferenceId.isEmpty) return;
    emit(
      state.copyWith(
        navigation: state.navigation.queuePendingOpenMessage(
          jid: jid,
          referenceId: normalizedMessageReferenceId,
        ),
      ),
    );
  }

  Future<ChatOpenResult> openFolderMessage(
    FolderMessageItem item, {
    required bool Function() isFolderCurrent,
  }) async {
    if (item.chatId.trim().isEmpty || !isFolderCurrent()) {
      return ChatOpenResult.unavailable;
    }
    final navigation = state.navigation;
    final Message? target;
    try {
      final chat = await _xmppService.loadChat(item.chatId);
      if (chat == null || chat.chatId != item.chatId || !isFolderCurrent()) {
        return ChatOpenResult.unavailable;
      }
      if (item.chat case final displayedChat?
          when displayedChat.chatId != chat.chatId ||
              displayedChat.accountJid != chat.accountJid) {
        return ChatOpenResult.unavailable;
      }
      if (item.message case final displayed?) {
        if (displayed.chatId != chat.chatId || displayed.stanzaID.isEmpty) {
          return ChatOpenResult.unavailable;
        }
        final stored = await _xmppService.loadMessageByStanzaId(
          displayed.stanzaID,
          chatId: chat.chatId,
        );
        if (stored == null ||
            stored.stanzaID != displayed.stanzaID ||
            stored.deltaAccountId != displayed.deltaAccountId ||
            stored.deltaMsgId != displayed.deltaMsgId) {
          return ChatOpenResult.unavailable;
        }
        target = stored;
      } else {
        final reference = item.messageReferenceId.trim();
        if (reference.isEmpty || !chat.defaultTransport.isXmpp) {
          return ChatOpenResult.unavailable;
        }
        final sessionId = _xmppService.createChatArchiveSession();
        try {
          target = await _xmppService
              .ensureMessageAvailableFromMamForChatSession(
                sessionId: sessionId,
                chat: chat,
                messageId: reference,
                isCurrent: () =>
                    state.navigation == navigation && isFolderCurrent(),
              );
        } finally {
          _xmppService.disposeChatArchiveSession(sessionId);
        }
      }
    } on XmppException {
      return ChatOpenResult.unavailable;
    } on TimeoutException {
      return ChatOpenResult.unavailable;
    }
    if (target == null ||
        target.timestamp == null ||
        target.retracted ||
        target.stanzaID.trim().isEmpty ||
        target.chatId != item.chatId ||
        state.navigation != navigation ||
        !isFolderCurrent()) {
      return ChatOpenResult.unavailable;
    }
    final permission = _beforeSwitch(item.chatId);
    if (permission != null &&
        (!await permission ||
            state.navigation != navigation ||
            !isFolderCurrent())) {
      return ChatOpenResult.cancelled;
    }
    _stageOpenChatUnreadBoundarySeed(item.chatId);
    emit(
      state.copyWith(
        navigation: navigation
            .open(jid: item.chatId, route: ChatRouteIndex.main)
            .queuePendingOpenMessage(
              jid: item.chatId,
              referenceId: target.stanzaID,
              exactStanzaId: true,
            ),
      ),
    );
    await _chatsService.openChat(item.chatId);
    return ChatOpenResult.opened;
  }

  Future<ChatOpenResult> openStoredEmailMessage({
    required String chatId,
    required String stanzaId,
    required int deltaAccountId,
  }) async {
    if (chatId.trim().isEmpty ||
        stanzaId.trim().isEmpty ||
        deltaAccountId <= 0) {
      return ChatOpenResult.unavailable;
    }
    final previousNavigation = state.navigation;
    try {
      final message = await _xmppService.loadMessageByStanzaId(
        stanzaId,
        chatId: chatId,
      );
      if (message == null ||
          message.chatId != chatId ||
          message.stanzaID != stanzaId ||
          message.deltaAccountId != deltaAccountId ||
          message.timestamp == null ||
          message.retracted ||
          await _xmppService.loadChat(chatId) == null) {
        return ChatOpenResult.unavailable;
      }
      if (state.navigation != previousNavigation) {
        return ChatOpenResult.unavailable;
      }
      final permission = _beforeSwitch(chatId);
      if (permission != null &&
          (!await permission || state.navigation != previousNavigation)) {
        return ChatOpenResult.cancelled;
      }
      _stageOpenChatUnreadBoundarySeed(chatId);
      await _chatsService.openChat(chatId);
    } on XmppException {
      return ChatOpenResult.unavailable;
    }
    if (state.navigation != previousNavigation) {
      return ChatOpenResult.unavailable;
    }
    emit(
      state.copyWith(
        navigation: state.navigation
            .open(jid: chatId, route: ChatRouteIndex.main)
            .queuePendingOpenMessage(
              jid: chatId,
              referenceId: stanzaId,
              exactStanzaId: true,
              showChatsTab: true,
            ),
      ),
    );
    return ChatOpenResult.opened;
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

  Future<bool> backFromChat() async {
    final departing = state.openJid;
    if (departing == null) return false;
    await closeAllChats();
    return state.openJid != departing;
  }

  Future<void> closeChatAfterRoomExit() async {
    final navigation = state.navigation;
    final chatId = navigation.openJid;
    if (chatId == null) return;
    final departing = await _xmppService.loadChat(chatId);
    if (state.navigation != navigation) return;
    emit(
      state.copyWith(
        navigation: navigation.close(
          allowForward: departing != null && !departing.provisional,
        ),
      ),
    );
    await _chatsService.closeChat();
  }

  Future<void> restoreChat() async {
    final chatId = state.navigation.forwardChatId;
    if (chatId != null) await openChat(jid: chatId);
  }

  Future<void> closeAllChats() async {
    final navigation = state.navigation;
    if (navigation.openJid == null && navigation.forwardChatId == null) return;
    emit(state.copyWith(navigation: navigation.close()));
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
    await _chatsService.toggleChatArchived(jid: jid, archived: archived);
    if (archived && state.openJid == jid) {
      await closeAllChats();
    }
  }

  Future<void> toggleHidden({
    required String jid,
    required bool hidden,
    bool waitForConfirmation = true,
  }) async {
    await _chatsService.toggleChatHidden(
      jid: jid,
      hidden: hidden,
      waitForConfirmation: waitForConfirmation,
    );
    if (hidden && state.openJid == jid) {
      await closeAllChats();
    }
  }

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

  Future<ChatDeletionSelection> captureChatDeletion(String chatId) =>
      _xmppService.captureChatDeletion(chatId);

  Future<List<ChatDeletionSelection>> captureSelectedChatDeletions() =>
      Future.wait(state.selectedJids.map(captureChatDeletion));

  Future<void> deleteChat({
    required String jid,
    required ChatDeletionSelection selection,
    bool deleteMessages = false,
  }) async {
    if (selection.chatId != jid) throw XmppMessageException();
    final chat = await _xmppService.loadChat(jid);
    if (chat == null) return;
    if (!deleteMessages) {
      await toggleHidden(jid: jid, hidden: true, waitForConfirmation: false);
      return;
    }
    final emailMessages = <Message>[];
    if (!chat.isDetachedArchive) {
      for (final id in selection.messageIds) {
        final message = await _xmppService.loadMessageByStanzaId(
          id,
          chatId: jid,
        );
        if (message != null && message.isEmailBacked) {
          emailMessages.add(message);
        }
      }
    }
    if (emailMessages.isNotEmpty) {
      final emailService = _emailService;
      if (emailService == null ||
          !await emailService.deleteMessages(emailMessages)) {
        throw XmppMessageException();
      }
    }
    await _chatsService.deleteChat(jid: jid, selection: selection);
    if (state.openJid == jid && await _xmppService.loadChat(jid) == null) {
      await closeAllChats();
    }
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
    emit(
      state.copyWith(
        selectedJids: selectedJids,
        selectedChats: _selectedChats(
          state.items ?? const <Chat>[],
          selectedJids,
        ),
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

  Future<void> bulkDeleteSelectedChats({
    required List<ChatDeletionSelection> selections,
    bool deleteMessages = false,
  }) async {
    for (final selection in selections) {
      await deleteChat(
        jid: selection.chatId,
        selection: selection,
        deleteMessages: deleteMessages,
      );
    }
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
