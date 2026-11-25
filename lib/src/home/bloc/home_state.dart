// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'home_bloc.dart';

enum HomeTab {
  chats,
  unknownSenders,
  contacts,
  invites,
  blocked,
  drafts,
  folders,
  spam,
}

enum HomeSearchSlot {
  chats,
  unknownSenders,
  contacts,
  invites,
  blocked,
  drafts,
  foldersImportant,
  foldersCollection,
  spam;

  static HomeSearchSlot? forTab(HomeTab? tab) => switch (tab) {
    HomeTab.chats => HomeSearchSlot.chats,
    HomeTab.unknownSenders => HomeSearchSlot.unknownSenders,
    HomeTab.contacts => HomeSearchSlot.contacts,
    HomeTab.invites => HomeSearchSlot.invites,
    HomeTab.blocked => HomeSearchSlot.blocked,
    HomeTab.drafts => HomeSearchSlot.drafts,
    HomeTab.spam => HomeSearchSlot.spam,
    HomeTab.folders || null => null,
  };
}

enum HomeRefreshFailure {
  email,
  xmpp,
  both;

  String resolve(AppLocalizations l10n) => switch (this) {
    HomeRefreshFailure.email => l10n.chatEmailSyncFailed,
    HomeRefreshFailure.both => [
      l10n.chatEmailSyncFailed,
      l10n.xmppOperationPubSubFetchFailure,
    ].join('\n'),
    HomeRefreshFailure.xmpp => l10n.xmppOperationPubSubFetchFailure,
  };
}

class HomeSearchFilter extends Equatable {
  const HomeSearchFilter({required this.id, required this.label});

  final SearchFilterId id;
  final String label;

  @override
  List<Object?> get props => [id, label];
}

List<HomeSearchFilter> chatsSearchFilters(AppLocalizations l10n) => [
  HomeSearchFilter(id: SearchFilterId.all, label: l10n.chatsFilterAll),
  HomeSearchFilter(id: SearchFilterId.favorites, label: l10n.commonFavorite),
  HomeSearchFilter(
    id: SearchFilterId.contacts,
    label: l10n.chatsFilterContacts,
  ),
  HomeSearchFilter(
    id: SearchFilterId.nonContacts,
    label: l10n.chatsFilterNonContacts,
  ),
  HomeSearchFilter(id: SearchFilterId.xmpp, label: l10n.chatsFilterXmppOnly),
  HomeSearchFilter(id: SearchFilterId.email, label: l10n.chatsFilterEmailOnly),
  HomeSearchFilter(
    id: SearchFilterId.contactFolderImportant,
    label: l10n.homeTabImportant,
  ),
  HomeSearchFilter(
    id: SearchFilterId.contactFolderReceipts,
    label: l10n.folderSystemReceipts,
  ),
  HomeSearchFilter(
    id: SearchFilterId.contactFolderMarketing,
    label: l10n.folderSystemMarketing,
  ),
  HomeSearchFilter(
    id: SearchFilterId.contactFolderNewsletters,
    label: l10n.folderSystemNewsletters,
  ),
  HomeSearchFilter(id: SearchFilterId.hidden, label: l10n.chatsFilterHidden),
];

List<HomeSearchFilter> contactsSearchFilters(AppLocalizations l10n) => [
  HomeSearchFilter(id: SearchFilterId.all, label: l10n.chatsFilterAll),
  HomeSearchFilter(id: SearchFilterId.favorites, label: l10n.commonFavorite),
  HomeSearchFilter(id: SearchFilterId.xmpp, label: l10n.chatsFilterXmppOnly),
  HomeSearchFilter(id: SearchFilterId.email, label: l10n.chatsFilterEmailOnly),
];

class TabSearchState extends Equatable {
  const TabSearchState({
    this.query = '',
    this.sort = SearchSortOrder.newestFirst,
    this.filterId,
    this.recipient,
    this.sender,
  });

  final String query;
  final SearchSortOrder sort;
  final SearchFilterId? filterId;
  final EmailRecipientFilter? recipient;
  final EmailRecipientFilter? sender;

  EmailRecipientFilter? senderForAccount(String? accountJid) =>
      sender?.inMailbox(accountJid);

  EmailRecipientFilter? recipientForAccount(String? accountJid) =>
      recipient?.inMailbox(accountJid);

  TabSearchState copyWith({
    String? query,
    SearchSortOrder? sort,
    Object? filterId = _homeStateUnset,
    Object? recipient = _homeStateUnset,
    Object? sender = _homeStateUnset,
  }) {
    return TabSearchState(
      query: query ?? this.query,
      sort: sort ?? this.sort,
      filterId: filterId == _homeStateUnset
          ? this.filterId
          : filterId as SearchFilterId?,
      sender: sender == _homeStateUnset
          ? this.sender
          : sender as EmailRecipientFilter?,
      recipient: recipient == _homeStateUnset
          ? this.recipient
          : recipient as EmailRecipientFilter?,
    );
  }

  @override
  List<Object?> get props => [query, sort, filterId, recipient, sender];
}

class HomeState extends Equatable {
  const HomeState({
    required this.tabs,
    required this.active,
    required this.activeTab,
    required this.searchStates,
    required this.refreshStatus,
    this.refreshFailure,
    this.xmppRefreshStage,
    this.syncFailures = const [],
    this.failedLinkedAccounts = const [],
    this.lastSyncedAt,
  });

  factory HomeState.initial({
    required List<HomeTab> tabs,
    required Map<HomeTab, SearchFilterId?> initialFilters,
  }) {
    final searchStates = <HomeSearchSlot, TabSearchState>{};
    for (final tab in tabs) {
      final slot = HomeSearchSlot.forTab(tab);
      if (slot != null) {
        searchStates[slot] = TabSearchState(filterId: initialFilters[tab]);
        continue;
      }
      if (tab == HomeTab.folders) {
        searchStates[HomeSearchSlot.foldersImportant] = const TabSearchState();
        searchStates[HomeSearchSlot.foldersCollection] = const TabSearchState();
      }
    }
    return HomeState(
      tabs: List<HomeTab>.unmodifiable(tabs),
      active: false,
      activeTab: tabs.isEmpty ? null : tabs.first,
      searchStates: Map<HomeSearchSlot, TabSearchState>.unmodifiable(
        searchStates,
      ),
      refreshStatus: RequestStatus.none,
    );
  }

  final List<HomeTab> tabs;
  final bool active;
  final HomeTab? activeTab;
  final Map<HomeSearchSlot, TabSearchState> searchStates;
  final RequestStatus refreshStatus;
  final HomeRefreshFailure? refreshFailure;
  final List<XmppPubSubOperation> syncFailures;
  final List<String> failedLinkedAccounts;
  final XmppRefreshStage? xmppRefreshStage;
  final DateTime? lastSyncedAt;

  TabSearchState? get currentTabState =>
      activeTab == null ? null : stateFor(activeTab!);

  TabSearchState stateFor(HomeTab tab) =>
      stateForSlot(HomeSearchSlot.forTab(tab));

  TabSearchState stateForSlot(HomeSearchSlot? slot) => slot == null
      ? const TabSearchState()
      : searchStates[slot] ?? const TabSearchState();

  HomeState copyWith({
    List<HomeTab>? tabs,
    bool? active,
    Object? activeTab = _homeStateUnset,
    Map<HomeSearchSlot, TabSearchState>? searchStates,
    RequestStatus? refreshStatus,
    Object? xmppRefreshStage = _homeStateUnset,
    List<XmppPubSubOperation>? syncFailures,
    List<String>? failedLinkedAccounts,
    Object? refreshFailure = _homeStateUnset,
    Object? lastSyncedAt = _homeStateUnset,
  }) {
    return HomeState(
      tabs: tabs ?? this.tabs,
      active: active ?? this.active,
      activeTab: activeTab == _homeStateUnset
          ? this.activeTab
          : activeTab as HomeTab?,
      searchStates: searchStates ?? this.searchStates,
      refreshStatus: refreshStatus ?? this.refreshStatus,
      xmppRefreshStage: xmppRefreshStage == _homeStateUnset
          ? this.xmppRefreshStage
          : xmppRefreshStage as XmppRefreshStage?,
      syncFailures: syncFailures ?? this.syncFailures,
      failedLinkedAccounts: failedLinkedAccounts ?? this.failedLinkedAccounts,
      refreshFailure: refreshFailure == _homeStateUnset
          ? this.refreshFailure
          : refreshFailure as HomeRefreshFailure?,
      lastSyncedAt: lastSyncedAt == _homeStateUnset
          ? this.lastSyncedAt
          : lastSyncedAt as DateTime?,
    );
  }

  @override
  List<Object?> get props => [
    tabs,
    active,
    activeTab,
    searchStates,
    refreshStatus,
    refreshFailure,
    syncFailures,
    failedLinkedAccounts,
    xmppRefreshStage,
    lastSyncedAt,
  ];
}

const Object _homeStateUnset = Object();
