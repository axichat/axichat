// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/accessibility/bloc/accessibility_action_bloc.dart';
import 'package:axichat/src/accessibility/view/accessibility_action_menu.dart';
import 'package:axichat/src/accessibility/view/shortcut_hint.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/calendar/sync/calendar_availability_share_coordinator.dart';
import 'package:axichat/src/calendar/view/shell/calendar_drag_cancel_bucket.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_off_grid_drag_controller.dart';
import 'package:axichat/src/chat/bloc/chat_bloc.dart' show ChatSessionMode;
import 'package:axichat/src/chat/view/composer_handoff.dart';
import 'package:axichat/src/calendar/view/shell/calendar_widget.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_feedback_observer.dart';
import 'package:axichat/src/calendar/view/shell/calendar_sync_warning_feedback.dart';
import 'package:axichat/src/chat/view/chat.dart';
import 'package:axichat/src/chat/view/chat_session_providers.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/chats/view/chat_selection_bar.dart';
import 'package:axichat/src/chats/view/chats_add_button.dart';
import 'package:axichat/src/chats/view/chats_filter_button.dart';
import 'package:axichat/src/chats/view/chats_list.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/startup/android_messaging_runtime.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/connectivity/view/connectivity_indicator.dart';
import 'package:axichat/src/contacts/bloc/contacts_cubit.dart';
import 'package:axichat/src/contacts/view/contacts_list.dart';
import 'package:axichat/src/demo/demo_calendar.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/draft/view/draft_button.dart';
import 'package:axichat/src/draft/view/compose_window.dart';
import 'package:axichat/src/draft/view/drafts_list.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/view/email_forwarding_guide.dart';
import 'package:axichat/src/folders/bloc/folders_cubit.dart';
import 'package:axichat/src/folders/view/folder_messages_list.dart';
import 'package:axichat/src/email/view/email_recipient_search.dart';
import 'package:axichat/src/folders/view/folder_picker_sheet.dart';
import 'package:axichat/src/folders/view/recipient_folder_rules.dart';
import 'package:axichat/src/home/bloc/home_bloc.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/routes.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/service_advisory/view/service_advisory_notice.dart';
import 'package:axichat/src/share/bloc/share_intent_cubit.dart';
import 'package:axichat/src/share/share_handoff.dart';
import 'package:axichat/src/email/view/email_message_reader.dart';
import 'package:axichat/src/spam/view/spam_list.dart';
import 'package:axichat/src/storage/database.dart' as db;
import 'package:axichat/src/storage/models.dart' as m;
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:custom_refresh_indicator/custom_refresh_indicator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

part 'nexus.dart';
part 'bottom_bar.dart';
part 'navigation_rail.dart';
part 'search_panel.dart';

List<HomeSearchFilter> _draftsSearchFilters(AppLocalizations l10n) => [
  HomeSearchFilter(id: SearchFilterId.all, label: l10n.draftsFilterAll),
  HomeSearchFilter(
    id: SearchFilterId.attachments,
    label: l10n.draftsFilterAttachments,
  ),
];

HomeSearchSlot? _resolveHomeSearchSlot({
  required HomeTab? activeTab,
  required FolderHomeSection? foldersSection,
}) {
  final topLevelSlot = HomeSearchSlot.forTab(activeTab);
  if (topLevelSlot != null) {
    return topLevelSlot;
  }
  if (activeTab != HomeTab.folders) {
    return null;
  }
  if (foldersSection == null) {
    return null;
  }
  if (foldersSection.isImportant) {
    return HomeSearchSlot.foldersImportant;
  }
  return HomeSearchSlot.foldersCollection;
}

enum HomeDestination {
  home,
  drafts,
  grid,
  sidebar,
  settings;

  bool get isCalendar => this == grid || this == sidebar;

  int? get calendarTab => switch (this) {
    grid => 0,
    sidebar => 1,
    _ => null,
  };

  static HomeDestination forCalendarTab(int tab) => switch (tab) {
    0 => grid,
    1 => sidebar,
    _ => throw ArgumentError.value(tab, 'tab'),
  };
}

@immutable
class HomeResolvedBadgeCounts {
  const HomeResolvedBadgeCounts({
    this.chats = 0,
    this.unknownSenders = 0,
    this.contacts = 0,
    this.drafts = 0,
    this.important = 0,
    this.spam = 0,
    this.totalUnread,
  });

  final int chats;
  final int unknownSenders;
  final int contacts;
  final int drafts;
  final int important;
  final int spam;
  final int? totalUnread;

  int get folders => important;

  int get home => totalUnread ?? chats + unknownSenders;

  Map<HomeTab, int> get tabs => Map<HomeTab, int>.unmodifiable(<HomeTab, int>{
    HomeTab.chats: chats,
    HomeTab.unknownSenders: unknownSenders,
    HomeTab.contacts: contacts,
    HomeTab.spam: spam,
    HomeTab.drafts: drafts,
    HomeTab.folders: folders,
  });

  @override
  bool operator ==(Object other) {
    return other is HomeResolvedBadgeCounts &&
        chats == other.chats &&
        unknownSenders == other.unknownSenders &&
        contacts == other.contacts &&
        drafts == other.drafts &&
        important == other.important &&
        spam == other.spam &&
        totalUnread == other.totalUnread;
  }

  @override
  int get hashCode => Object.hash(
    chats,
    unknownSenders,
    contacts,
    drafts,
    important,
    spam,
    totalUnread,
  );
}

HomeResolvedBadgeCounts _homeResolvedBadgeCounts({
  required int chatsUnreadCount,
}) {
  return HomeResolvedBadgeCounts(chats: chatsUnreadCount);
}

({int home, int contacts, int important, int spam, Map<HomeTab, int> tabs})
_resolveHomeBadgeCounts({required int chatsUnreadCount}) {
  final counts = _homeResolvedBadgeCounts(chatsUnreadCount: chatsUnreadCount);
  return (
    home: counts.home,
    contacts: counts.contacts,
    important: counts.important,
    spam: counts.spam,
    tabs: counts.tabs,
  );
}

@visibleForTesting
({
  int contacts,
  int important,
  int spam,
  int folders,
  int home,
  Map<HomeTab, int> tabs,
})
resolveHomeBadgeCountsForTesting({required int chatsUnreadCount}) {
  final counts = _resolveHomeBadgeCounts(chatsUnreadCount: chatsUnreadCount);
  return (
    contacts: counts.contacts,
    important: counts.important,
    spam: counts.spam,
    folders: counts.tabs[HomeTab.folders] ?? 0,
    home: counts.home,
    tabs: counts.tabs,
  );
}

({Map<String, int> collections, int spam}) _resolveFolderUnreadBadgeCounts({
  required List<m.Chat> chats,
  required List<db.MessageCollectionEntry> collections,
  required List<db.MessageCollectionMembershipEntry> memberships,
  required Map<String, String> contactFolderRules,
  Map<String, Set<String>> recipientRuleChats = const {},
}) {
  final activeCollectionIds = collections
      .where((collection) => collection.active)
      .map((collection) => collection.id)
      .toSet();
  final explicitCollectionIdsByChat = <String, Set<String>>{};
  for (final membership in memberships) {
    if (!membership.active ||
        !activeCollectionIds.contains(membership.collectionId)) {
      continue;
    }
    final chatId = membership.chatId.trim();
    if (chatId.isEmpty) {
      continue;
    }
    (explicitCollectionIdsByChat[chatId] ??= <String>{}).add(
      membership.collectionId,
    );
  }
  final collectionCounts = <String, int>{
    for (final collectionId in activeCollectionIds) collectionId: 0,
  };
  var spamCount = 0;
  for (final chat in chats) {
    final unreadCount = math.max(0, chat.unreadCount);
    if (unreadCount == 0 || chat.hidden) {
      continue;
    }
    if (chat.spam) {
      spamCount += unreadCount;
      continue;
    }
    if (chat.archived) {
      continue;
    }
    final collectionIds = <String>{
      ...?explicitCollectionIdsByChat[chat.chatId],
      for (final entry in recipientRuleChats.entries)
        if (activeCollectionIds.contains(entry.key) &&
            entry.value.contains(chat.chatId))
          entry.key,
    };
    for (final collectionId in activeCollectionIds) {
      if (chatMatchesContactFolderRule(
        chat: chat,
        contactFolderRules: contactFolderRules,
        collectionId: collectionId,
      )) {
        collectionIds.add(collectionId);
      }
    }
    for (final collectionId in collectionIds) {
      collectionCounts[collectionId] =
          (collectionCounts[collectionId] ?? 0) + unreadCount;
    }
  }
  return (
    collections: Map<String, int>.unmodifiable(collectionCounts),
    spam: spamCount,
  );
}

@visibleForTesting
({Map<String, int> collections, int spam})
resolveFolderUnreadBadgeCountsForTesting({
  required List<m.Chat> chats,
  required List<db.MessageCollectionEntry> collections,
  required List<db.MessageCollectionMembershipEntry> memberships,
  required Map<String, String> contactFolderRules,
}) {
  return _resolveFolderUnreadBadgeCounts(
    chats: chats,
    collections: collections,
    memberships: memberships,
    contactFolderRules: contactFolderRules,
  );
}

typedef _HomeSearchPresentation = ({
  bool available,
  List<HomeSearchFilter> filters,
  String? label,
  String? placeholder,
  bool showEmailHistorySearchHint,
  _HomeSearchSortLabels sortLabels,
});

enum _HomeSearchSortLabels {
  chronological,
  alphabetical;

  String label(SearchSortOrder order, AppLocalizations l10n) => switch (this) {
    _HomeSearchSortLabels.chronological => order.label(l10n),
    _HomeSearchSortLabels.alphabetical =>
      order.isNewestFirst
          ? l10n.attachmentGallerySortNameAscLabel
          : l10n.attachmentGallerySortNameDescLabel,
  };
}

HomeTabEntry? _homeTabEntryFor(List<HomeTabEntry> tabs, HomeTab? tab) {
  if (tabs.isEmpty) {
    return null;
  }
  if (tab == null) {
    return tabs.first;
  }
  for (final entry in tabs) {
    if (entry.id == tab) {
      return entry;
    }
  }
  return tabs.first;
}

_HomeSearchPresentation _resolveHomeSearchPresentation(
  BuildContext context, {
  required List<HomeTabEntry> tabs,
  required HomeTab? activeTab,
}) {
  return _resolveHomeSearchPresentationForState(
    l10n: context.l10n,
    tabs: tabs,
    activeTab: activeTab,
    foldersSection: _HomeShellScope.maybeOf(context)?.foldersSection.value,
  );
}

_HomeSearchPresentation _resolveHomeSearchPresentationForState({
  required AppLocalizations l10n,
  required List<HomeTabEntry> tabs,
  required HomeTab? activeTab,
  required FolderHomeSection? foldersSection,
}) {
  final entry = _homeTabEntryFor(tabs, activeTab);
  if (activeTab != HomeTab.folders) {
    final sortLabels = activeTab == HomeTab.contacts
        ? _HomeSearchSortLabels.alphabetical
        : _HomeSearchSortLabels.chronological;
    final showEmailHistorySearchHint =
        entry?.id == HomeTab.chats || entry?.id == HomeTab.spam;
    return (
      available: entry != null,
      filters: entry?.searchFilters ?? const <HomeSearchFilter>[],
      label: entry?.label,
      placeholder: showEmailHistorySearchHint
          ? l10n.homeSearchOnDeviceMessagesPlaceholder
          : null,
      showEmailHistorySearchHint: showEmailHistorySearchHint,
      sortLabels: sortLabels,
    );
  }
  if (foldersSection == null) {
    return (
      available: false,
      filters: const <HomeSearchFilter>[],
      label: entry?.label ?? l10n.homeTabFolders,
      placeholder: null,
      showEmailHistorySearchHint: false,
      sortLabels: _HomeSearchSortLabels.chronological,
    );
  }
  return (
    available: true,
    filters: const <HomeSearchFilter>[],
    label: foldersSection.label(l10n),
    placeholder: l10n.homeSearchOnDeviceMessagesPlaceholder,
    showEmailHistorySearchHint: true,
    sortLabels: _HomeSearchSortLabels.chronological,
  );
}

@visibleForTesting
({
  bool available,
  List<SearchFilterId> filterIds,
  String? label,
  String? placeholder,
  bool showEmailHistorySearchHint,
  bool alphabeticalSort,
})
resolveHomeSearchPresentationForState({
  required AppLocalizations l10n,
  required List<HomeTabEntry> tabs,
  required HomeTab? activeTab,
  required FolderHomeSection? foldersSection,
}) {
  final presentation = _resolveHomeSearchPresentationForState(
    l10n: l10n,
    tabs: tabs,
    activeTab: activeTab,
    foldersSection: foldersSection,
  );
  return (
    available: presentation.available,
    filterIds: presentation.filters
        .map((filter) => filter.id)
        .toList(growable: false),
    label: presentation.label,
    placeholder: presentation.placeholder,
    showEmailHistorySearchHint: presentation.showEmailHistorySearchHint,
    alphabeticalSort:
        presentation.sortLabels == _HomeSearchSortLabels.alphabetical,
  );
}

class HomeTabEntry {
  const HomeTabEntry({
    required this.id,
    required this.label,
    required this.body,
    this.fab,
    this.searchFilters = const <HomeSearchFilter>[],
  });

  final HomeTab id;
  final String label;
  final Widget body;
  final Widget? fab;
  final List<HomeSearchFilter> searchFilters;

  bool get isMessagingTab => id != HomeTab.drafts;
}

class _HomeFolderMessagesTab extends StatefulWidget {
  const _HomeFolderMessagesTab({
    required this.folder,
    required this.searchSlot,
    required this.collapseLongEmails,
  });

  final FolderHomeSection folder;
  final HomeSearchSlot searchSlot;
  final bool collapseLongEmails;

  @override
  State<_HomeFolderMessagesTab> createState() => _HomeFolderMessagesTabState();
}

class _HomeFolderMessagesTabState extends State<_HomeFolderMessagesTab> {
  final _openingItems = <(String, String, String, String)>{};
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSearchState(context, context.read<HomeBloc>().state);
  }

  void _syncSearchState(BuildContext context, HomeState searchState) {
    final tabState = searchState.stateForSlot(widget.searchSlot);
    final query = searchState.active ? tabState.query : '';
    context.read<FoldersCubit>().updateCriteria(
      query: query,
      sortOrder: tabState.sort,
    );
  }

  Future<void> _openItem(m.FolderMessageItem item) async {
    final route = ModalRoute.of(context);
    bool isFolderCurrent() => mounted && route?.isCurrent == true;
    if (!isFolderCurrent()) return;
    if (!_openingItems.add(item.itemKey)) return;
    setState(() {});
    try {
      final opened = await context.read<ChatsCubit>().openFolderMessage(
        item,
        isFolderCurrent: isFolderCurrent,
      );
      if (!opened && isFolderCurrent()) {
        ShadToaster.maybeOf(context)?.show(
          FeedbackToast.info(
            message: context.l10n.chatHistoryTargetUnavailable,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingItems.remove(item.itemKey));
    }
  }

  Future<bool> _removeItem(m.FolderMessageItem item) async {
    return await context.read<FoldersCubit>().removeItem(item);
  }

  @override
  Widget build(BuildContext context) {
    final accountJid = context.select(
      (ChatsCubit cubit) => cubit.state.accountFilterJid,
    );
    return BlocConsumer<HomeBloc, HomeState>(
      listener: _syncSearchState,
      builder: (context, searchState) => FolderMessagesList(
        showRecipientFilter: searchState.active,
        showRecipientFilterControl: false,
        recipientFilter: searchState
            .stateForSlot(widget.searchSlot)
            .recipientForAccount(accountJid),
        senderFilter: searchState
            .stateForSlot(widget.searchSlot)
            .senderForAccount(accountJid),
        emptyLabel: widget.folder.isImportant
            ? context.l10n.importantMessagesEmpty
            : context.l10n.folderMessagesEmpty,
        showChatLabel: true,
        showImportantMarker: widget.folder.isImportant,
        collapseLongEmails: widget.collapseLongEmails,
        openingItems: _openingItems,
        onPressed: (item) {
          unawaited(_openItem(item));
        },
        onRemovePressed: widget.folder.isCustom ? _removeItem : null,
      ),
    );
  }
}

enum FolderHomeSectionKind { system, custom }

@immutable
class FolderHomeSection {
  const FolderHomeSection._({
    required this.kind,
    required this.collectionId,
    required this.title,
  });

  factory FolderHomeSection.system(m.SystemMessageCollection collection) {
    return FolderHomeSection._(
      kind: FolderHomeSectionKind.system,
      collectionId: collection.id,
      title: null,
    );
  }

  factory FolderHomeSection.custom(db.MessageCollectionEntry collection) {
    return FolderHomeSection._(
      kind: FolderHomeSectionKind.custom,
      collectionId: collection.id,
      title: collection.displayTitle,
    );
  }

  final FolderHomeSectionKind kind;
  final String? collectionId;
  final String? title;

  m.SystemMessageCollection? get systemCollection => collectionId == null
      ? null
      : m.SystemMessageCollection.fromId(collectionId!);

  bool get isImportant =>
      systemCollection == m.SystemMessageCollection.important;
  bool get isCustom => kind == FolderHomeSectionKind.custom;

  String get key => switch (kind) {
    FolderHomeSectionKind.system => collectionId ?? 'system',
    FolderHomeSectionKind.custom => collectionId ?? 'custom',
  };

  String label(AppLocalizations l10n) => switch (kind) {
    FolderHomeSectionKind.system =>
      systemCollection?.label(l10n) ?? collectionId ?? l10n.homeTabFolders,
    FolderHomeSectionKind.custom =>
      title ?? collectionId ?? l10n.homeTabFolders,
  };

  IconData get iconData => switch (kind) {
    FolderHomeSectionKind.system => switch (systemCollection) {
      m.SystemMessageCollection.important => LucideIcons.star,
      m.SystemMessageCollection.receipts => LucideIcons.receiptText,
      m.SystemMessageCollection.marketing => LucideIcons.megaphone,
      m.SystemMessageCollection.newsletters => LucideIcons.newspaper,
      null => LucideIcons.folder,
    },
    FolderHomeSectionKind.custom => LucideIcons.folder,
  };

  @override
  bool operator ==(Object other) {
    return other is FolderHomeSection &&
        kind == other.kind &&
        collectionId == other.collectionId;
  }

  @override
  int get hashCode => Object.hash(kind, collectionId);
}

void _setFoldersSection(BuildContext context, FolderHomeSection? section) {
  final scope = _HomeShellScope.maybeOf(context);
  final currentSection = scope?.foldersSection.value;
  if (scope == null || currentSection == section) {
    return;
  }
  scope.setFoldersSection(section);
}

class _FoldersTab extends StatefulWidget {
  const _FoldersTab();

  @override
  State<_FoldersTab> createState() => _FoldersTabState();
}

class _FoldersTabState extends State<_FoldersTab> {
  ValueListenable<int>? _selectedBottomIndexNotifier;

  void _popToRoot() {
    _setFoldersSection(context, null);
    final navigator = _HomeShellScope.maybeOf(
      context,
    )?.folderNavigatorKey.currentState;
    if (navigator == null || !navigator.canPop()) {
      return;
    }
    navigator.popUntil((route) => route.isFirst);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextSelectedBottomIndex = _HomeShellScope.maybeOf(
      context,
    )?.selectedBottomIndex;
    if (_selectedBottomIndexNotifier != nextSelectedBottomIndex) {
      _selectedBottomIndexNotifier?.removeListener(
        _handleShellSelectionChanged,
      );
      _selectedBottomIndexNotifier = nextSelectedBottomIndex;
      _selectedBottomIndexNotifier?.addListener(_handleShellSelectionChanged);
    }
  }

  @override
  void dispose() {
    _selectedBottomIndexNotifier?.removeListener(_handleShellSelectionChanged);
    super.dispose();
  }

  void _handleShellSelectionChanged() {
    if (!mounted) {
      return;
    }
    if ((_selectedBottomIndexNotifier?.value ?? 0) != 0) {
      _popToRoot();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scrollStorage = PageStorage.maybeOf(context);
    return BlocListener<HomeBloc, HomeState>(
      listenWhen: (previous, current) =>
          previous.activeTab != current.activeTab,
      listener: (_, state) {
        if (state.activeTab != HomeTab.folders) {
          _popToRoot();
        }
      },
      child: Navigator(
        key: _HomeShellScope.maybeOf(context)?.folderNavigatorKey,
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => scrollStorage == null
              ? const _FoldersOverviewPage()
              : PageStorage(
                  bucket: scrollStorage,
                  child: const _FoldersOverviewPage(),
                ),
        ),
      ),
    );
  }
}

class _FoldersOverviewPage extends StatelessWidget {
  const _FoldersOverviewPage();

  @override
  Widget build(BuildContext context) {
    if (_HomeShellScope.maybeOf(context) == null) {
      return const SizedBox.shrink();
    }
    final folderState = context.watch<FoldersCubit>().state;
    final collections = folderState.collections;
    final spacing = context.spacing;
    if (collections == null) {
      return Center(
        child: AxiProgressIndicator(color: context.colorScheme.foreground),
      );
    }
    final folderUnreadCounts = _resolveFolderUnreadBadgeCounts(
      chats: folderState.unreadChats ?? const <m.Chat>[],
      collections: collections,
      memberships:
          folderState.memberships ??
          const <db.MessageCollectionMembershipEntry>[],
      contactFolderRules: folderState.contactFolderRules,
      recipientRuleChats: folderState.recipientRuleChats,
    );
    final messageCollectionRows = collections
        .where((collection) => collection.active)
        .map((collection) {
          final systemCollection = collection.systemCollection;
          final section = systemCollection == null
              ? FolderHomeSection.custom(collection)
              : FolderHomeSection.system(systemCollection);
          return _FoldersListItem(
            folder: section,
            badgeCount: folderUnreadCounts.collections[collection.id] ?? 0,
          );
        })
        .toList(growable: false);
    return ColoredBox(
      color: context.colorScheme.background,
      child: ListView(
        key: const PageStorageKey('folders-scroll'),
        padding: EdgeInsets.symmetric(vertical: spacing.s),
        children: [
          for (final row in messageCollectionRows) ...[
            row,
            SizedBox(height: spacing.xs),
          ],
        ],
      ),
    );
  }
}

class _FoldersActions extends StatelessWidget {
  const _FoldersActions({required this.showChatActions});

  final bool showChatActions;

  @override
  Widget build(BuildContext context) {
    final foldersSection = _HomeShellScope.maybeOf(context)?.foldersSection;
    if (foldersSection == null) {
      return const SizedBox.shrink();
    }
    return BlocSelector<FoldersCubit, FoldersState, bool>(
      selector: (state) => state.collections != null,
      builder: (context, foldersLoaded) => ValueListenableBuilder(
        valueListenable: foldersSection,
        child: showChatActions ? const HomeChatActions() : null,
        builder: (context, section, chatActions) {
          final showFolderActions = section == null && foldersLoaded;
          if (!showFolderActions && chatActions == null) {
            return const SizedBox.shrink();
          }
          final l10n = context.l10n;
          final spacing = context.spacing;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              spacing.m,
              spacing.s,
              spacing.m,
              spacing.m + spacing.xs,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              heightFactor: 1,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: spacing.s,
                runSpacing: spacing.s,
                children: [
                  if (showFolderActions) ...[
                    AxiFab(
                      text: l10n.emailRecipientRules,
                      iconData: LucideIcons.listFilter,
                      variant: AxiButtonVariant.secondary,
                      onPressed: () =>
                          unawaited(showRecipientFolderRules(context)),
                    ),
                    AxiFab(
                      text: l10n.folderCreateTitle,
                      iconData: LucideIcons.folderPlus,
                      onPressed: () =>
                          unawaited(showFolderCreateDialog(context)),
                    ),
                  ],
                  ?chatActions,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FoldersListItem extends StatelessWidget {
  const _FoldersListItem({required this.folder, required this.badgeCount});

  final FolderHomeSection folder;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final shadTheme = ShadTheme.of(context);
    final collectionId = folder.collectionId;
    final scrollStorage = PageStorage.of(context);
    return _FolderListRow(
      folder: folder,
      badgeCount: badgeCount,
      onPressed: () async {
        if (collectionId == null) return;
        _setFoldersSection(context, folder);
        try {
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (routeContext) => ShadTheme(
                data: shadTheme,
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider.value(value: locate<HomeBloc>()),
                    BlocProvider.value(value: locate<ChatsCubit>()),
                    if (folder.isImportant)
                      BlocProvider.value(value: locate<FoldersCubit>())
                    else
                      BlocProvider(
                        create: (context) => FoldersCubit(
                          xmppService: locate<XmppService>(),
                          emailService:
                              locate<SettingsCubit>()
                                  .state
                                  .endpointConfig
                                  .smtpEnabled
                              ? locate<EmailService>()
                              : null,
                          collectionId: collectionId,
                        ),
                      ),
                  ],
                  child: PageStorage(
                    bucket: scrollStorage,
                    child: _FoldersDetailPage(
                      key: PageStorageKey((folder.kind, collectionId)),
                      folder: folder,
                      initialBadgeCount: badgeCount,
                      onClose: () => Navigator.of(routeContext).pop(),
                    ),
                  ),
                ),
              ),
            ),
          );
        } finally {
          if (context.mounted) _setFoldersSection(context, null);
        }
      },
    );
  }
}

class _FoldersDetailPage extends StatefulWidget {
  const _FoldersDetailPage({
    super.key,
    required this.folder,
    required this.initialBadgeCount,
    required this.onClose,
  });

  final FolderHomeSection folder;
  final int initialBadgeCount;
  final VoidCallback onClose;

  @override
  State<_FoldersDetailPage> createState() => _FoldersDetailPageState();
}

class _FoldersDetailPageState extends State<_FoldersDetailPage> {
  var _collapseLongEmails = true;

  void _toggleCollapseLongEmails() {
    setState(() {
      _collapseLongEmails = !_collapseLongEmails;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_HomeShellScope.maybeOf(context) == null) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    final folder = widget.folder;
    final content = _HomeFolderMessagesTab(
      folder: folder,
      searchSlot: folder.isImportant
          ? HomeSearchSlot.foldersImportant
          : HomeSearchSlot.foldersCollection,
      collapseLongEmails: _collapseLongEmails,
    );
    final folderState = context.watch<FoldersCubit>().state;
    final folderUnreadCounts = _resolveFolderUnreadBadgeCounts(
      chats: folderState.unreadChats ?? const <m.Chat>[],
      collections:
          folderState.collections ?? const <db.MessageCollectionEntry>[],
      memberships:
          folderState.memberships ??
          const <db.MessageCollectionMembershipEntry>[],
      contactFolderRules: folderState.contactFolderRules,
      recipientRuleChats: folderState.recipientRuleChats,
    );
    final collectionId = folder.collectionId;
    final badgeCount =
        folderState.collections == null || folderState.memberships == null
        ? widget.initialBadgeCount
        : collectionId == null
        ? 0
        : folderUnreadCounts.collections[collectionId] ?? 0;
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          return;
        }
        _setFoldersSection(context, null);
      },
      child: ColoredBox(
        color: context.colorScheme.background,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(spacing.s),
              child: Row(
                children: [
                  Expanded(
                    child: _FolderListRow(
                      folder: folder,
                      badgeCount: badgeCount,
                      isBack: true,
                      onPressed: () {
                        _setFoldersSection(context, null);
                        widget.onClose();
                      },
                    ),
                  ),
                  SizedBox(width: spacing.s),
                  _FolderLongEmailCollapseButton(
                    collapsed: _collapseLongEmails,
                    onPressed: _toggleCollapseLongEmails,
                  ),
                ],
              ),
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}

class _FolderLongEmailCollapseButton extends StatelessWidget {
  const _FolderLongEmailCollapseButton({
    required this.collapsed,
    required this.onPressed,
  });

  final bool collapsed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    final label = collapsed
        ? context.l10n.chatExpandLongEmails
        : context.l10n.chatCollapseLongEmails;
    return AxiIconButton.ghost(
      key: const ValueKey<String>('home-folders-long-email-collapse'),
      iconData: collapsed ? LucideIcons.maximize2 : LucideIcons.minimize2,
      tooltip: label,
      semanticLabel: label,
      iconSize: sizing.menuItemIconSize,
      buttonSize: sizing.iconButtonSize,
      tapTargetSize: sizing.iconButtonTapTarget,
      selected: collapsed,
      onPressed: onPressed,
    );
  }
}

class _FolderListRow extends StatelessWidget {
  const _FolderListRow({
    required this.folder,
    required this.badgeCount,
    required this.onPressed,
    this.isBack = false,
  });

  final FolderHomeSection folder;
  final int badgeCount;
  final VoidCallback onPressed;
  final bool isBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final label = folder.label(l10n);
    final ltr = Directionality.of(context) == TextDirection.ltr;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: sizing.listButtonHeight + spacing.s,
      ),
      child: AxiListButton(
        key: ValueKey<String>('home-folders-row-${folder.key}'),
        onPressed: onPressed,
        semanticLabel: isBack
            ? l10n.commonLabeledValue(l10n.commonBack, label)
            : null,
        leading: isBack
            ? Icon(
                ltr ? LucideIcons.chevronLeft : LucideIcons.chevronRight,
                size: sizing.menuItemIconSize,
              )
            : Icon(folder.iconData),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeCount > 0)
              AxiCountBadge(
                key: ValueKey<String>('home-folders-badge-${folder.key}'),
                count: badgeCount,
                diameter: sizing.iconButtonIconSize,
              ),
            if (!isBack) ...[
              SizedBox(width: spacing.xs),
              Icon(
                ltr ? LucideIcons.chevronRight : LucideIcons.chevronLeft,
                size: sizing.menuItemIconSize,
              ),
            ],
          ],
        ),
        child: Text(label, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class _HomeShellScope extends InheritedWidget {
  const _HomeShellScope({
    required this.badgeCounts,
    required this.calendarBottomDragSession,
    required this.bottomNavIndex,
    required this.folderNavigatorKey,
    required this.foldersSection,
    required this.homeBranchActive,
    required this.homeTabIndex,
    required this.selectedBottomIndex,
    required this.setBottomNavIndex,
    required this.showChatsForIntent,
    required this.setFoldersSection,
    required this.setHomeTabIndex,
    required this.tabs,
    required super.child,
  });

  final HomeResolvedBadgeCounts badgeCounts;
  final ValueNotifier<CalendarBottomDragSession?> calendarBottomDragSession;
  final ValueListenable<int> bottomNavIndex;
  final GlobalKey<NavigatorState> folderNavigatorKey;
  final ValueListenable<FolderHomeSection?> foldersSection;
  final bool homeBranchActive;
  final ValueListenable<int> homeTabIndex;
  final ValueListenable<int> selectedBottomIndex;
  final ValueChanged<int> setBottomNavIndex;
  final VoidCallback showChatsForIntent;
  final ValueChanged<FolderHomeSection?> setFoldersSection;
  final ValueChanged<int> setHomeTabIndex;
  final List<HomeTabEntry> tabs;

  static _HomeShellScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_HomeShellScope>();
  }

  @override
  bool updateShouldNotify(_HomeShellScope oldWidget) {
    return badgeCounts != oldWidget.badgeCounts ||
        calendarBottomDragSession != oldWidget.calendarBottomDragSession ||
        bottomNavIndex != oldWidget.bottomNavIndex ||
        folderNavigatorKey != oldWidget.folderNavigatorKey ||
        foldersSection != oldWidget.foldersSection ||
        homeBranchActive != oldWidget.homeBranchActive ||
        homeTabIndex != oldWidget.homeTabIndex ||
        selectedBottomIndex != oldWidget.selectedBottomIndex ||
        setBottomNavIndex != oldWidget.setBottomNavIndex ||
        showChatsForIntent != oldWidget.showChatsForIntent ||
        setFoldersSection != oldWidget.setFoldersSection ||
        setHomeTabIndex != oldWidget.setHomeTabIndex ||
        tabs != oldWidget.tabs;
  }
}

class HomeRouteHost extends StatelessWidget {
  const HomeRouteHost({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final storageManager = context.watch<CalendarStorageManager>();
    final storage = storageManager.authStorage;
    final meetingSchedulingEnabled = context
        .watch<SettingsCubit>()
        .state
        .endpointConfig
        .smtpEnabled;
    final locate = context.read;
    final shell = MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) => FoldersCubit(
            xmppService: context.read<XmppService>(),
            emailService: meetingSchedulingEnabled
                ? context.read<EmailService>()
                : null,
          ),
        ),
        BlocProvider(
          create: (context) {
            final locate = context.read;
            final settings = locate<SettingsCubit>().state.endpointConfig;
            return ContactsCubit(
              xmppService: locate<XmppService>(),
              emailService: settings.smtpEnabled
                  ? locate<EmailService>()
                  : null,
            );
          },
        ),
        BlocProvider(
          create: (context) =>
              FeedbackEmailCubit(emailService: context.read<EmailService>()),
        ),
      ],
      child: BlocListener<FeedbackEmailCubit, FeedbackEmailState>(
        listenWhen: (previous, current) =>
            previous.successRevision != current.successRevision,
        listener: (context, state) async {
          final success = state.lastSuccess;
          if (success == null) {
            return;
          }
          final accountJid = success.principalAddress;
          try {
            await context.read<SettingsCubit>().dismissFeedbackPrompt(
              accountJid: accountJid,
            );
          } finally {
            if (context.mounted) {
              ShadToaster.maybeOf(context)?.show(
                FeedbackToast.success(
                  message: context.l10n.profileFeedbackThankYou,
                ),
              );
            }
          }
        },
        child: HomeShell(navigationShell: navigationShell),
      ),
    );
    return RepositoryProvider<MeetingSchedulingService>(
      key: ValueKey(storage),
      create: (context) => MeetingSchedulingService(
        databaseBuilder: () => locate<XmppService>().database,
        emailService: locate<EmailService>(),
        reminderService: locate<XmppService>(),
        attendanceService: locate<XmppService>(),
        localStorage: storage,
      ),
      dispose: (service) => service.close(),
      child: Builder(
        builder: (context) => BlocProvider<MeetingBloc>(
          lazy: false,
          create: (context) => MeetingBloc(
            schedulingService: context.read<MeetingSchedulingService>(),
            schedulingEnabled: meetingSchedulingEnabled,
          )..add(const MeetingStarted()),
          child: Builder(
            builder: (context) {
              final Widget content;
              if (storage == null) {
                content = shell;
              } else {
                content = BlocProvider<CalendarBloc>(
                  key: ValueKey(storage),
                  create: (context) {
                    final reminderController =
                        locate<CalendarReminderController>();
                    final initialDisplayTimeZone =
                        locate<SettingsCubit>().state.calendarDisplayTimeZone;
                    if (kEnableDemoChats) {
                      return CalendarBloc(
                          initialDisplayTimeZone: initialDisplayTimeZone,
                          xmppService: locate<XmppService>(),
                          reminderController: reminderController,
                          syncManagerBuilder: buildPersonalCalendarSyncManager,
                          storage: storage,
                          meetingStream: context
                              .read<MeetingSchedulingService>()
                              .meetingDetailsStream,
                        )
                        ..add(const CalendarEvent.started())
                        ..add(
                          CalendarEvent.remoteModelApplied(
                            model: DemoCalendar.franklin(anchor: demoNow()),
                          ),
                        );
                    }
                    return CalendarBloc(
                      initialDisplayTimeZone: initialDisplayTimeZone,
                      xmppService: locate<XmppService>(),
                      reminderController: reminderController,
                      syncManagerBuilder: buildPersonalCalendarSyncManager,
                      storage: storage,
                      meetingStream: context
                          .read<MeetingSchedulingService>()
                          .meetingDetailsStream,
                    )..add(const CalendarEvent.started());
                  },
                  child: CalendarReminderPermissionFeedback<CalendarBloc>(
                    child: shell,
                  ),
                );
              }
              return BlocListener<SettingsCubit, SettingsState>(
                listenWhen: (previous, current) =>
                    previous.endpointConfig.smtpEnabled !=
                    current.endpointConfig.smtpEnabled,
                listener: (context, state) => context.read<MeetingBloc>().add(
                  MeetingConfigurationChanged(
                    schedulingEnabled: state.endpointConfig.smtpEnabled,
                  ),
                ),
                child: content,
              );
            },
          ),
        ),
      ),
    );
  }
}

class HomeShellBranchTransitionContainer extends StatelessWidget {
  const HomeShellBranchTransitionContainer({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final navPlacement = EnvScope.of(context).navPlacement;
    return AxiDirectionalIndexedStack(
      index: navigationShell.currentIndex,
      duration: navPlacement == NavPlacement.bottom
          ? baseAnimationDuration
          : Duration.zero,
      animationEnabled: navPlacement == NavPlacement.bottom,
      children: children,
    );
  }
}

class _HomeShellTopFrame extends StatelessWidget {
  const _HomeShellTopFrame({
    required this.draftIds,
    required this.showMinimizedDrafts,
    required this.onDismissDraft,
    required this.child,
  });

  final List<int> draftIds;
  final bool showMinimizedDrafts;
  final ValueChanged<int> onDismissDraft;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final minimizedDraftsVisible =
        EnvScope.of(context).commandSurface == CommandSurface.sheet &&
        showMinimizedDrafts;
    final routedChild = Stack(
      fit: StackFit.expand,
      children: [
        MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: child,
        ),
        Positioned.fill(
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                top: context.sizing.appBarHeight,
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: const MessageOperationOverlayAnchor.page(
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ],
    );
    return ColoredBox(
      color: context.colorScheme.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConnectivityIndicator(reserveTopInsetWhenHidden: true),
          const ServiceAdvisoryNotice.app(),
          Expanded(
            child: minimizedDraftsVisible
                ? MobileMinimizedComposeFrame(
                    draftIds: draftIds,
                    onRestore: (seed) => openComposeDraft(context, seed: seed),
                    onDismiss: onDismissDraft,
                    child: routedChild,
                  )
                : routedChild,
          ),
        ],
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const int _homeBranchIndex = 0;
  static const int _profileBranchIndex = 1;
  static const int _meetingsBranchIndex = 2;
  static final int _profileBottomNavIndex = HomeDestination.settings.index;
  final ValueNotifier<CalendarBottomDragSession?> _calendarBottomDragSession =
      ValueNotifier<CalendarBottomDragSession?>(null);
  final ValueNotifier<int> _bottomNavIndex = ValueNotifier<int>(0);
  final _folderNavigatorKey = GlobalKey<NavigatorState>();
  final ValueNotifier<FolderHomeSection?> _foldersSection =
      ValueNotifier<FolderHomeSection?>(null);
  final ValueNotifier<int> _homeTabIndex = ValueNotifier<int>(0);
  final ValueNotifier<int> _selectedBottomIndex = ValueNotifier<int>(0);
  List<int> _mobileMinimizedDraftIds = const <int>[];
  bool _railCollapsed = true;

  @override
  void initState() {
    super.initState();
    _bottomNavIndex.addListener(_handleBottomNavIndexSelection);
    _syncSelectedBottomIndex();
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSelectedBottomIndex();
  }

  @override
  void dispose() {
    _bottomNavIndex.removeListener(_handleBottomNavIndexSelection);
    _calendarBottomDragSession.dispose();
    _bottomNavIndex.dispose();
    _foldersSection.dispose();
    _homeTabIndex.dispose();
    _selectedBottomIndex.dispose();
    super.dispose();
  }

  void _closeChatsForPrimaryHomeSelection() {
    if (EnvScope.of(context).navPlacement != NavPlacement.bottom) {
      return;
    }
    context.read<ChatsCubit>().closeAllChats();
  }

  void _handleBottomNavIndexSelection() {
    if (!mounted) {
      return;
    }
    _syncSelectedBottomIndex();
    final index = _bottomNavIndex.value;
    assert(index >= 0 && index < HomeDestination.settings.index);
    if (index < 0 || index >= HomeDestination.settings.index) {
      _bottomNavIndex.value = index
          .clamp(0, HomeDestination.sidebar.index)
          .toInt();
      return;
    }
  }

  int _selectedBottomNavIndex(int homeIndex) {
    if (widget.navigationShell.currentIndex == _profileBranchIndex) {
      return _profileBottomNavIndex;
    }
    return homeIndex.clamp(0, HomeDestination.sidebar.index).toInt();
  }

  void _syncSelectedBottomIndex([int? nextIndex]) {
    final selectedIndex =
        nextIndex ?? _selectedBottomNavIndex(_bottomNavIndex.value);
    if (_selectedBottomIndex.value == selectedIndex) {
      return;
    }
    _selectedBottomIndex.value = selectedIndex;
  }

  void _setBottomNavIndexValue(int index) {
    final safeIndex = index.clamp(0, HomeDestination.sidebar.index).toInt();
    if (_bottomNavIndex.value == safeIndex) {
      return;
    }
    _bottomNavIndex.value = safeIndex;
    if (safeIndex == 0 &&
        widget.navigationShell.currentIndex == _homeBranchIndex) {
      _closeChatsForPrimaryHomeSelection();
    }
  }

  void _showChatsForIntent() {
    _bottomNavIndex.value = 0;
    _syncSelectedBottomIndex(0);
  }

  void _setFoldersSectionValue(FolderHomeSection? section) {
    if (_foldersSection.value == section) {
      return;
    }
    _foldersSection.value = section;
  }

  void _setHomeTabIndexValue(int index) {
    final safeIndex = math.max(0, index);
    if (_homeTabIndex.value == safeIndex) {
      return;
    }
    _homeTabIndex.value = safeIndex;
  }

  void _dismissMobileDraft(int draftId) {
    if (!_mobileMinimizedDraftIds.contains(draftId)) {
      return;
    }
    setState(() {
      _mobileMinimizedDraftIds = List<int>.unmodifiable(
        _mobileMinimizedDraftIds.where((current) => current != draftId),
      );
    });
  }

  void _recordMobileDraft(int draftId) {
    if (!mounted) {
      return;
    }
    setState(() {
      _mobileMinimizedDraftIds = List<int>.unmodifiable(<int>[
        for (final current in _mobileMinimizedDraftIds)
          if (current != draftId) current,
        draftId,
      ]);
    });
  }

  void _onBottomNavSelected(int index) {
    assert(index >= 0 && index < HomeDestination.values.length);
    if (index < 0 || index >= HomeDestination.values.length) {
      return;
    }
    if (index == _profileBottomNavIndex) {
      if (widget.navigationShell.currentIndex == _profileBranchIndex) {
        return;
      }
      _syncSelectedBottomIndex(_profileBottomNavIndex);
      widget.navigationShell.goBranch(_profileBranchIndex);
      return;
    }
    final safeIndex = index.clamp(0, HomeDestination.sidebar.index).toInt();
    if (_bottomNavIndex.value != safeIndex) {
      _bottomNavIndex.value = safeIndex;
    }
    _syncSelectedBottomIndex(safeIndex);
    if (widget.navigationShell.currentIndex != _homeBranchIndex) {
      widget.navigationShell.goBranch(_homeBranchIndex);
      if (safeIndex == 0) {
        _closeChatsForPrimaryHomeSelection();
      }
      return;
    }
    if (safeIndex == 0) {
      _closeChatsForPrimaryHomeSelection();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final navPlacement = EnvScope.of(context).navPlacement;
    final storageManager = context.watch<CalendarStorageManager>();
    final calendarAvailable = storageManager.isAuthStorageReady;
    final chatsState = context.watch<ChatsCubit>().state;
    final isChatOpen = chatsState.openJid != null;
    final isChatCalendarRoute = chatsState.openChatRoute.isCalendar;
    final tabs = <HomeTabEntry>[
      HomeTabEntry(
        id: HomeTab.chats,
        label: l10n.homeTabChats,
        body: const ChatsList(key: PageStorageKey('Chats')),
        fab: const HomeChatActions(),
        searchFilters: chatsSearchFilters(l10n),
      ),
      HomeTabEntry(
        id: HomeTab.unknownSenders,
        label: l10n.homeTabNew,
        body: const UnknownSendersPage(),
        searchFilters: [
          HomeSearchFilter(id: SearchFilterId.all, label: l10n.commonAll),
          HomeSearchFilter(
            id: SearchFilterId.email,
            label: l10n.chatsFilterEmailOnly,
          ),
          HomeSearchFilter(
            id: SearchFilterId.xmpp,
            label: l10n.chatsFilterXmppOnly,
          ),
        ],
      ),
      HomeTabEntry(
        id: HomeTab.contacts,
        label: l10n.homeTabContacts,
        body: const ContactsList(key: PageStorageKey('Contacts')),
        fab: const ContactsActionGroup(),
        searchFilters: contactsSearchFilters(l10n),
      ),
      HomeTabEntry(
        id: HomeTab.drafts,
        label: l10n.homeTabDrafts,
        body: const DraftsList(key: PageStorageKey('Drafts')),
        fab: const DraftButton(),
        searchFilters: _draftsSearchFilters(l10n),
      ),
      HomeTabEntry(
        id: HomeTab.folders,
        label: l10n.homeTabFolders,
        body: const _FoldersTab(),
      ),
      HomeTabEntry(
        id: HomeTab.spam,
        label: l10n.homeTabSpam,
        body: const SpamList(searchSlot: HomeSearchSlot.spam),
      ),
    ];
    final initialTabFilters = <HomeTab, SearchFilterId?>{
      for (final entry in tabs)
        if (entry.searchFilters.isNotEmpty)
          entry.id: entry.searchFilters.first.id,
    };
    Widget buildShellChild(
      Widget Function(BuildContext, HomeResolvedBadgeCounts) builder,
    ) {
      return _HomeBlocScope(
        tabs: tabs,
        initialFilters: initialTabFilters,
        child: Builder(
          builder: (context) {
            final locate = context.read;
            return BlocProvider(
              create: (context) {
                return AccessibilityActionBloc(
                  chatsService: locate<XmppService>(),
                  messageService: locate<XmppService>(),
                  rosterService: locate<XmppService>() as RosterService,
                );
              },
              child: HomeBadgeCoordinator(
                builder: (context, badgeCounts) => _HomeShellScope(
                  badgeCounts: badgeCounts,
                  calendarBottomDragSession: _calendarBottomDragSession,
                  bottomNavIndex: _bottomNavIndex,
                  folderNavigatorKey: _folderNavigatorKey,
                  foldersSection: _foldersSection,
                  homeBranchActive:
                      widget.navigationShell.currentIndex == _homeBranchIndex,
                  homeTabIndex: _homeTabIndex,
                  selectedBottomIndex: _selectedBottomIndex,
                  setBottomNavIndex: _setBottomNavIndexValue,
                  showChatsForIntent: _showChatsForIntent,
                  setFoldersSection: _setFoldersSectionValue,
                  setHomeTabIndex: _setHomeTabIndexValue,
                  tabs: tabs,
                  child: BlocListener<ChatsCubit, ChatsState>(
                    listenWhen: (previous, current) =>
                        current.navigation.pendingOpenMessage?.showChatsTab ==
                            true &&
                        previous.pendingOpenMessageRequestId !=
                            current.pendingOpenMessageRequestId,
                    listener: (_, _) => _showChatsForIntent(),
                    child: ProviderSpamMoveFeedback(
                      child: builder(context, badgeCounts),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    if (navPlacement != NavPlacement.bottom) {
      final child = buildShellChild(
        (context, badgeCounts) => ValueListenableBuilder<int>(
          valueListenable: _bottomNavIndex,
          builder: (context, homeBottomIndex, _) {
            final selectedBottomIndex = _selectedBottomNavIndex(
              homeBottomIndex,
            );
            return _HomeShellRailLayout(
              meetingsActive:
                  widget.navigationShell.currentIndex == _meetingsBranchIndex,
              onMeetingsSelected: () =>
                  widget.navigationShell.goBranch(_meetingsBranchIndex),
              tabs: [
                ...tabs.where((tab) => tab.isMessagingTab),
                tabs.singleWhere((tab) => tab.id == HomeTab.drafts),
              ],
              homeTabIndex: _homeTabIndex,
              bottomNavIndex: _bottomNavIndex,
              onHomeTabSelected: _setHomeTabIndexValue,
              selectedBottomIndex: selectedBottomIndex,
              calendarAvailable: calendarAvailable,
              collapsed: _railCollapsed,
              badgeCounts: badgeCounts.tabs,
              onBottomNavSelected: _onBottomNavSelected,
              onCollapsedChanged: (value) {
                setState(() {
                  _railCollapsed = value;
                });
              },
              child: _HomeShellTopFrame(
                draftIds: _mobileMinimizedDraftIds,
                showMinimizedDrafts:
                    widget.navigationShell.currentIndex == _homeBranchIndex,
                onDismissDraft: _dismissMobileDraft,
                child: widget.navigationShell,
              ),
            );
          },
        ),
      );
      if (EnvScope.of(context).commandSurface != CommandSurface.sheet) {
        return child;
      }
      return MobileComposeDraftHostScope(
        onDraftOpened: _dismissMobileDraft,
        onDraftMinimized: _recordMobileDraft,
        child: child,
      );
    }

    return MobileComposeDraftHostScope(
      onDraftOpened: _dismissMobileDraft,
      onDraftMinimized: _recordMobileDraft,
      child: buildShellChild(
        (context, badgeCounts) => ValueListenableBuilder<int>(
          valueListenable: _bottomNavIndex,
          builder: (context, homeBottomIndex, _) {
            final safeSelectedBottomIndex = _selectedBottomNavIndex(
              homeBottomIndex,
            );
            final hideBottomBarForChat =
                isChatOpen &&
                safeSelectedBottomIndex == 0 &&
                !isChatCalendarRoute;
            final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
            return CustomMultiChildLayout(
              delegate: _HomeShellLayoutDelegate(keyboardInset: keyboardInset),
              children: [
                LayoutId(
                  id: _HomeShellSlot.content,
                  child: MediaQuery.removePadding(
                    context: context,
                    removeBottom: !hideBottomBarForChat || keyboardInset > 0,
                    child: _HomeShellTopFrame(
                      draftIds: _mobileMinimizedDraftIds,
                      showMinimizedDrafts:
                          widget.navigationShell.currentIndex ==
                          _homeBranchIndex,
                      onDismissDraft: _dismissMobileDraft,
                      child: widget.navigationShell,
                    ),
                  ),
                ),
                if (!hideBottomBarForChat)
                  LayoutId(
                    id: _HomeShellSlot.bottomBar,
                    child: _HomeShellBottomBar(
                      calendarBottomDragSession: _calendarBottomDragSession,
                      homeBadgeCount: badgeCounts.home,
                      selectedBottomIndex: safeSelectedBottomIndex,
                      onBottomNavSelected: _onBottomNavSelected,
                      calendarAvailable: calendarAvailable,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

enum _HomeShellSlot { content, bottomBar }

class _HomeShellLayoutDelegate extends MultiChildLayoutDelegate {
  _HomeShellLayoutDelegate({required this.keyboardInset});

  final double keyboardInset;

  @override
  void performLayout(Size size) {
    double bottomBarHeight = 0;
    if (hasChild(_HomeShellSlot.bottomBar)) {
      final bottomBarSize = layoutChild(
        _HomeShellSlot.bottomBar,
        BoxConstraints(
          minWidth: size.width,
          maxWidth: size.width,
          maxHeight: size.height,
        ),
      );
      bottomBarHeight = bottomBarSize.height;
      positionChild(
        _HomeShellSlot.bottomBar,
        Offset(0, size.height - bottomBarHeight),
      );
    }
    final bottomBarOverhang = math.max(0.0, bottomBarHeight - keyboardInset);
    layoutChild(
      _HomeShellSlot.content,
      BoxConstraints.tight(Size(size.width, size.height - bottomBarOverhang)),
    );
    positionChild(_HomeShellSlot.content, Offset.zero);
  }

  @override
  bool shouldRelayout(_HomeShellLayoutDelegate oldDelegate) =>
      oldDelegate.keyboardInset != keyboardInset;
}

String? _resolveWelcomeChatId(List<m.Chat> items) {
  for (final chat in items) {
    if (chat.isAxichatWelcomeThread) {
      return chat.chatId;
    }
  }
  return null;
}

enum HomeSecondaryPaneKind { none, openChat, welcomeFallback }

@immutable
final class HomeSecondaryPane {
  const HomeSecondaryPane.none()
    : kind = HomeSecondaryPaneKind.none,
      chatId = null;

  const HomeSecondaryPane.openChat(this.chatId)
    : kind = HomeSecondaryPaneKind.openChat;

  const HomeSecondaryPane.welcomeFallback(this.chatId)
    : kind = HomeSecondaryPaneKind.welcomeFallback;

  final HomeSecondaryPaneKind kind;
  final String? chatId;

  bool get hasChatPane => chatId != null;

  bool get syncWithOpenChatRoute => kind == HomeSecondaryPaneKind.openChat;

  String get scopeKey => switch (kind) {
    HomeSecondaryPaneKind.none => 'none',
    HomeSecondaryPaneKind.openChat => 'open:$chatId',
    HomeSecondaryPaneKind.welcomeFallback => 'welcome:$chatId',
  };
}

@visibleForTesting
HomeSecondaryPane resolveHomeSecondaryPane({
  required String? openChatId,
  required NavPlacement navPlacement,
  required List<m.Chat> items,
}) {
  final trimmedOpenChatId = openChatId?.trim();
  if (trimmedOpenChatId != null && trimmedOpenChatId.isNotEmpty) {
    return HomeSecondaryPane.openChat(trimmedOpenChatId);
  }
  if (navPlacement == NavPlacement.bottom) {
    return const HomeSecondaryPane.none();
  }
  final welcomeChatId = _resolveWelcomeChatId(items)?.trim();
  if (welcomeChatId == null || welcomeChatId.isEmpty) {
    return const HomeSecondaryPane.none();
  }
  return HomeSecondaryPane.welcomeFallback(welcomeChatId);
}

class HomeScreen extends StatefulWidget {
  static bool revealChatsForIntent(BuildContext context) {
    final scope = _HomeShellScope.maybeOf(context);
    if (scope == null || !scope.homeBranchActive) return false;
    scope.showChatsForIntent();
    return true;
  }

  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _emptyShareBody = '';
  static const List<String> _emptyShareJids = [''];

  final FocusNode _shortcutFocusNode = FocusNode(debugLabel: 'home_shortcuts');
  bool _railCollapsed = true;
  final StreamController<void> _shareIntentRequests = StreamController<void>();
  late final StreamSubscription<void> _shareIntentRequestSubscription;
  ShareIntentState? _presentedShareFailure;
  LocalHistoryEntry? _openCalendarHistoryEntry;
  ValueListenable<int>? _bottomNavIndexNotifier;
  final ValueNotifier<bool> _calendarCanHandleBack = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _shareIntentRequestSubscription = _shareIntentRequests.stream
        .asyncMap((_) => _handleShareIntent())
        .listen((_) {});
    AndroidMessagingRuntime.instance.activityAttached.addListener(
      _handleShareActivityChanged,
    );
    _calendarCanHandleBack.addListener(_updateOpenCalendarHistoryEntry);
  }

  @override
  void dispose() {
    AndroidMessagingRuntime.instance.activityAttached.removeListener(
      _handleShareActivityChanged,
    );
    unawaited(_shareIntentRequestSubscription.cancel());
    unawaited(_shareIntentRequests.close());
    _shortcutFocusNode.dispose();
    _clearOpenCalendarHistoryEntry();
    _bottomNavIndexNotifier?.removeListener(_handleBottomNavIndexChanged);
    _bottomNavIndexNotifier = null;
    _calendarCanHandleBack.removeListener(_updateOpenCalendarHistoryEntry);
    _calendarCanHandleBack.dispose();
    super.dispose();
  }

  void _handleOpenCalendarHistoryRemoved() {
    if (_openCalendarHistoryEntry == null) {
      return;
    }
    _openCalendarHistoryEntry = null;
    if (!mounted) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final notifier = _bottomNavIndexNotifier;
    if (notifier == null) {
      return;
    }
    final index = notifier.value
        .clamp(0, HomeDestination.values.length - 1)
        .toInt();
    if (HomeDestination.values[index].isCalendar) {
      _HomeShellScope.maybeOf(context)?.setBottomNavIndex(0);
    }
  }

  void _clearOpenCalendarHistoryEntry() {
    final entry = _openCalendarHistoryEntry;
    _openCalendarHistoryEntry = null;
    entry?.remove();
  }

  void _updateOpenCalendarHistoryEntry() {
    final route = ModalRoute.of(context);
    if (route == null ||
        !_isPrimaryCalendarActive ||
        _calendarCanHandleBack.value) {
      _clearOpenCalendarHistoryEntry();
      return;
    }
    if (_openCalendarHistoryEntry != null) {
      return;
    }
    final entry = LocalHistoryEntry(
      onRemove: _handleOpenCalendarHistoryRemoved,
    );
    _openCalendarHistoryEntry = entry;
    route.addLocalHistoryEntry(entry);
  }

  bool get _isPrimaryCalendarActive {
    final notifier = _bottomNavIndexNotifier;
    if (notifier == null) {
      return false;
    }
    final int index = notifier.value
        .clamp(0, HomeDestination.values.length - 1)
        .toInt();
    return HomeDestination.values[index].isCalendar;
  }

  void _handleBottomNavIndexChanged() {
    if (!mounted) {
      return;
    }
    if (!_isPrimaryCalendarActive && _calendarCanHandleBack.value) {
      _calendarCanHandleBack.value = false;
    }
    _updateOpenCalendarHistoryEntry();
  }

  void _queueShareIntentHandling() {
    if (_shareIntentRequests.isClosed) {
      return;
    }
    _shareIntentRequests.add(null);
  }

  void _handleShareActivityChanged() {
    if (AndroidMessagingRuntime.instance.activityAttached.value) {
      _queueShareIntentHandling();
    }
  }

  bool get _canHandleShareIntent =>
      mounted &&
      AndroidMessagingRuntime.instance.activityAttached.value &&
      _HomeShellScope.maybeOf(context)?.homeBranchActive != false &&
      context.read<AuthenticationCubit>().state.allowsForegroundAccess;

  Future<void> _handleShareIntent() async {
    if (!_canHandleShareIntent) {
      return;
    }
    final locate = context.read;
    if (!locate<AuthenticationCubit>().state.allowsForegroundAccess) {
      return;
    }
    final intent = locate<ShareIntentCubit>().state;
    if (intent.failure != null) {
      _showShareIntentFailure(intent);
      return;
    }
    final payload = intent.payload;
    if (payload == null) {
      return;
    }
    try {
      final String body = payload.text ?? _emptyShareBody;
      final conversationId = payload.conversationIdentifier;
      if (conversationId != null) {
        final chat = await locate<ChatsCubit>().resolveSystemShareTarget(
          conversationId: conversationId,
          smtpEnabled: locate<SettingsCubit>().state.endpointConfig.smtpEnabled,
        );
        if (!mounted ||
            !_canHandleShareIntent ||
            !locate<ShareIntentCubit>().isCurrent(payload)) {
          return;
        }
        if (chat == null) {
          throw ShareIntentFailure.conversationUnavailable;
        } else {
          final attachments = await prepareSharedAttachments(
            attachments: payload.attachments,
            optimize: false,
          );
          if (!mounted ||
              !_canHandleShareIntent ||
              !locate<ShareIntentCubit>().isCurrent(payload)) {
            return;
          }
          _HomeShellScope.maybeOf(context)?.showChatsForIntent();
          await locate<ChatsCubit>().openChat(
            jid: chat.chatId,
            route: ChatRouteIndex.main,
          );
          if (!mounted ||
              !_canHandleShareIntent ||
              !locate<ShareIntentCubit>().isCurrent(payload)) {
            return;
          }
          if (body.isNotEmpty || attachments.isNotEmpty) {
            locate<ComposerHandoffQueue>().enqueue(
              chatId: chat.chatId,
              body: body,
              attachments: attachments,
            );
          }
          await locate<ShareIntentCubit>().consumeIfCurrent(payload);
          return;
        }
      }
      final preparedAttachments = await prepareSharedAttachments(
        attachments: payload.attachments,
        optimize: true,
      );
      if (!mounted ||
          !_canHandleShareIntent ||
          !locate<ShareIntentCubit>().isCurrent(payload)) {
        return;
      }
      final attachmentMetadataIds = await locate<DraftCubit>()
          .persistDraftAttachmentMetadata(preparedAttachments);
      if (!mounted ||
          !_canHandleShareIntent ||
          !locate<ShareIntentCubit>().isCurrent(payload)) {
        return;
      }
      if (body.isEmpty && attachmentMetadataIds.isEmpty) {
        await locate<ShareIntentCubit>().consumeIfCurrent(payload);
        return;
      }
      openComposeDraft(
        context,
        body: body,
        jids: _emptyShareJids,
        attachmentMetadataIds: attachmentMetadataIds,
      );
      await locate<ShareIntentCubit>().consumeIfCurrent(payload);
    } on ShareIntentFailure catch (failure) {
      if (mounted) {
        locate<ShareIntentCubit>().rejectIfCurrent(payload, failure);
      }
    } on ComposerAttachmentStagingException {
      if (mounted) {
        locate<ShareIntentCubit>().rejectIfCurrent(
          payload,
          ShareIntentFailure.attachmentUnavailable,
        );
      }
    } on XmppException {
      if (mounted) {
        locate<ShareIntentCubit>().rejectIfCurrent(
          payload,
          ShareIntentFailure.preparationFailed,
        );
      }
    }
  }

  void _showShareIntentFailure(ShareIntentState intent) {
    final failure = intent.failure;
    final toaster = ShadToaster.maybeOf(context);
    if (failure == null ||
        toaster == null ||
        identical(_presentedShareFailure, intent)) {
      return;
    }
    _presentedShareFailure = intent;
    toaster.show(
      FeedbackToast.error(
        message: failure.resolve(context.l10n),
        onDismiss: () async {
          await toaster.hide();
          if (!mounted) {
            return;
          }
          if (identical(_presentedShareFailure, intent)) {
            _presentedShareFailure = null;
          }
          await context.read<ShareIntentCubit>().acknowledgeIfCurrent(intent);
        },
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextBottomNav = _HomeShellScope.maybeOf(context)?.bottomNavIndex;
    if (_bottomNavIndexNotifier != nextBottomNav) {
      _bottomNavIndexNotifier?.removeListener(_handleBottomNavIndexChanged);
      _bottomNavIndexNotifier = nextBottomNav;
      _bottomNavIndexNotifier?.addListener(_handleBottomNavIndexChanged);
    }
    _updateOpenCalendarHistoryEntry();
    _queueShareIntentHandling();
  }

  @override
  Widget build(BuildContext context) {
    final storageManager = context.watch<CalendarStorageManager>();
    final homeShellScope = _HomeShellScope.maybeOf(context);
    final bottomNavIndex = homeShellScope?.bottomNavIndex;
    final calendarBottomDragSession = homeShellScope?.calendarBottomDragSession;
    final tabs = homeShellScope?.tabs ?? const <HomeTabEntry>[];
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthenticationCubit, AuthenticationState>(
          listenWhen: (previous, current) =>
              !previous.allowsForegroundAccess &&
              current.allowsForegroundAccess,
          listener: (context, _) => _queueShareIntentHandling(),
        ),
        BlocListener<ShareIntentCubit, ShareIntentState>(
          listener: (context, _) => _queueShareIntentHandling(),
        ),
      ],
      child: _HomeContent(
        storageManager: storageManager,
        shortcutFocusNode: _shortcutFocusNode,
        bottomNavIndex: bottomNavIndex,
        homeBranchActive: homeShellScope?.homeBranchActive ?? false,
        calendarCanHandleBack: _calendarCanHandleBack,
        calendarBottomDragSession: calendarBottomDragSession,
        tabs: tabs,
        railCollapsed: _railCollapsed,
        onToggleNavRail: () {
          setState(() {
            _railCollapsed = !_railCollapsed;
          });
        },
        onRailCollapsedChanged: (value) {
          setState(() {
            _railCollapsed = value;
          });
        },
      ),
    );
  }
}

class _HomeExitPopGuard extends StatefulWidget {
  const _HomeExitPopGuard({
    required this.onChatBack,
    required this.calendarCanHandleBack,
    required this.chatCalendarBackChatId,
    required this.child,
  });

  final Future<bool> Function() onChatBack;
  final ValueListenable<bool> calendarCanHandleBack;
  final ValueListenable<String?> chatCalendarBackChatId;
  final Widget child;

  @override
  State<_HomeExitPopGuard> createState() => _HomeExitPopGuardState();
}

class _HomeExitPopGuardState extends State<_HomeExitPopGuard>
    implements PopEntry<dynamic> {
  final AxiSurfaceController _surfaceController = AxiSurfaceController();
  ModalRoute<dynamic>? _route;

  @override
  ValueListenable<bool> get canPopNotifier => _surfaceController.canPopNotifier;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      _route?.unregisterPopEntry(this);
      _route = route;
      _route?.registerPopEntry(this);
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, dynamic result) {}

  @override
  void onPopInvoked(bool didPop) => onPopInvokedWithResult(didPop, null);

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    _surfaceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = _HomeShellScope.maybeOf(context);
    if (shell == null) {
      return widget.child;
    }
    final homeNotifier = shell.homeTabIndex;
    final bottomNotifier = shell.bottomNavIndex;
    return ListenableBuilder(
      listenable: Listenable.merge([
        homeNotifier,
        bottomNotifier,
        widget.calendarCanHandleBack,
        widget.chatCalendarBackChatId,
      ]),
      builder: (context, _) {
        final activeIndex = homeNotifier.value;
        return BlocSelector<
          ChatsCubit,
          ChatsState,
          ({String? chatId, ChatRouteIndex route})
        >(
          selector: (state) =>
              (chatId: state.openJid, route: state.openChatRoute),
          builder: (context, selection) {
            final selectedBottomIndex = bottomNotifier.value;
            final bool isPrimaryCalendar =
                HomeDestination.values[selectedBottomIndex].isCalendar;
            final nestedCalendarHandlesBack = isPrimaryCalendar
                ? widget.calendarCanHandleBack.value
                : selectedBottomIndex == HomeDestination.home.index &&
                      selection.chatId != null &&
                      selection.route.isCalendar &&
                      widget.chatCalendarBackChatId.value == selection.chatId;
            final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
            final canPop =
                !keyboardVisible &&
                selectedBottomIndex != HomeDestination.drafts.index &&
                (isPrimaryCalendar ||
                    nestedCalendarHandlesBack ||
                    (selection.chatId == null && activeIndex == 0));
            return PopScope(
              canPop: canPop,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop || nestedCalendarHandlesBack) return;
                if (_surfaceController.dismissTopSurface()) return;
                if (canPop) return;
                if (keyboardVisible) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  return;
                }
                if (selectedBottomIndex == HomeDestination.drafts.index) {
                  shell.setBottomNavIndex(HomeDestination.home.index);
                  return;
                }
                if (selection.chatId != null) {
                  unawaited(widget.onChatBack());
                  return;
                }
                if (context.read<HomeBloc>().state.activeTab ==
                    HomeTab.folders) {
                  final navigator = shell.folderNavigatorKey.currentState;
                  if (navigator != null && navigator.canPop()) {
                    unawaited(navigator.maybePop());
                    return;
                  }
                }
                if (homeNotifier.value != 0) shell.setHomeTabIndex(0);
              },
              child: AxiSurfaceScope(
                controller: _surfaceController,
                child: widget.child,
              ),
            );
          },
        );
      },
    );
  }
}

class _HomeCoordinatorBridge extends StatelessWidget {
  const _HomeCoordinatorBridge({required this.storage, required this.child});

  final Storage? storage;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (storage == null) {
      return child;
    }
    final availabilityCoordinator = context
        .select<CalendarBloc, CalendarAvailabilityShareCoordinator?>(
          (stateOwner) => stateOwner.availabilityCoordinator,
        );
    return MultiRepositoryProvider(
      providers: [
        if (availabilityCoordinator != null)
          RepositoryProvider<CalendarAvailabilityShareCoordinator>.value(
            value: availabilityCoordinator,
          ),
      ],
      child: child,
    );
  }
}

class _HomeTabIndexSync extends StatefulWidget {
  const _HomeTabIndexSync({required this.child});

  final Widget child;

  @override
  State<_HomeTabIndexSync> createState() => _HomeTabIndexSyncState();
}

class _HomeTabIndexSyncState extends State<_HomeTabIndexSync> {
  ValueListenable<int>? _homeTabIndex;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = _HomeShellScope.maybeOf(context)?.homeTabIndex;
    if (notifier != _homeTabIndex) {
      _homeTabIndex?.removeListener(_handleHomeTabIndexChange);
      _homeTabIndex = notifier;
      _homeTabIndex?.addListener(_handleHomeTabIndexChange);
    }
    _handleHomeTabIndexChange();
  }

  @override
  void dispose() {
    _homeTabIndex?.removeListener(_handleHomeTabIndexChange);
    super.dispose();
  }

  void _handleHomeTabIndexChange() {
    final notifier = _homeTabIndex;
    if (notifier == null) {
      return;
    }
    final controller = DefaultTabController.maybeOf(context);
    if (controller == null || controller.length == 0) {
      return;
    }
    final index = notifier.value.clamp(0, controller.length - 1);
    if (controller.index == index) {
      return;
    }
    controller.animateTo(index);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class HomeBadgeCoordinator extends StatelessWidget {
  const HomeBadgeCoordinator({super.key, required this.builder});

  final Widget Function(BuildContext, HomeResolvedBadgeCounts) builder;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<
        ChatsCubit,
        ChatsState,
        ({int chats, int requests, int spam, int total})
      >(
        selector: (state) => (
          chats: state.scopedChatsUnreadCount,
          requests: state.scopedNewUnreadCount,
          spam: state.spamUnreadCount,
          total: state.totalChatsUnreadCount,
        ),
        builder: (context, counts) => builder(
          context,
          HomeResolvedBadgeCounts(
            chats: counts.chats,
            unknownSenders: counts.requests,
            spam: counts.spam,
            totalUnread: counts.total,
          ),
        ),
      );
}

class _HomeContent extends StatefulWidget {
  const _HomeContent({
    required this.storageManager,
    required this.shortcutFocusNode,
    required this.bottomNavIndex,
    required this.homeBranchActive,
    required this.calendarCanHandleBack,
    required this.calendarBottomDragSession,
    required this.tabs,
    required this.railCollapsed,
    required this.onToggleNavRail,
    required this.onRailCollapsedChanged,
  });

  final CalendarStorageManager storageManager;
  final FocusNode shortcutFocusNode;
  final ValueListenable<int>? bottomNavIndex;
  final bool homeBranchActive;
  final ValueNotifier<bool> calendarCanHandleBack;
  final ValueNotifier<CalendarBottomDragSession?>? calendarBottomDragSession;
  final List<HomeTabEntry> tabs;
  final bool railCollapsed;
  final VoidCallback onToggleNavRail;
  final ValueChanged<bool> onRailCollapsedChanged;

  @override
  State<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<_HomeContent> {
  final _scrollStorage = PageStorageBucket();
  final _chatPaneKey = GlobalKey(debugLabel: 'home_chat_pane');
  final _draftSearchKey = GlobalKey<_HomeSearchPanelState>();
  final GlobalKey<_NexusState> _nexusKey = GlobalKey<_NexusState>(
    debugLabel: 'home_nexus',
  );
  final ChatBackController _chatBackController = ChatBackController();

  @override
  void dispose() {
    _chatBackController.dispose();
    super.dispose();
  }

  CalendarStorageManager get storageManager => widget.storageManager;
  FocusNode get shortcutFocusNode => widget.shortcutFocusNode;
  ValueListenable<int>? get bottomNavIndex => widget.bottomNavIndex;
  bool get homeBranchActive => widget.homeBranchActive;
  ValueNotifier<bool> get calendarCanHandleBack => widget.calendarCanHandleBack;
  ValueNotifier<CalendarBottomDragSession?>? get calendarBottomDragSession =>
      widget.calendarBottomDragSession;
  List<HomeTabEntry> get tabs => widget.tabs;
  bool get railCollapsed => widget.railCollapsed;
  VoidCallback get onToggleNavRail => widget.onToggleNavRail;

  int _normalizeBottomNavIndex(int index) =>
      index.clamp(0, HomeDestination.values.length - 1).toInt();

  Future<bool> _requestChatBack() async {
    final locate = context.read;
    final navigation = locate<ChatsCubit>().state.navigation;
    final chatId = navigation.openJid;
    if (chatId == null) return false;
    if (!navigation.route.isMain) {
      locate<ChatsCubit>().setOpenChatRoute(route: ChatRouteIndex.main);
      return false;
    }
    return _chatBackController.requestBack(chatId) ??
        requestChatNavigation(context, locate<ChatsCubit>().backFromChat);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final router = GoRouter.maybeOf(context);
    final env = EnvScope.of(context);
    final navPlacement = env.navPlacement;
    final Storage? calendarStorage = storageManager.authStorage;
    final bool hasCalendarBloc = storageManager.isAuthStorageReady;
    final String? openJid = context.select<ChatsCubit, String?>(
      (cubit) => cubit.state.openJid,
    );
    final chatItems = context.select<ChatsCubit, List<m.Chat>>(
      (cubit) => cubit.state.items ?? const <m.Chat>[],
    );
    final pane = resolveHomeSecondaryPane(
      openChatId: openJid,
      navPlacement: navPlacement,
      items: chatItems,
    );
    if (tabs.isEmpty) {
      return Scaffold(body: Center(child: Text(l10n.homeNoModules)));
    }
    return Builder(
      builder: (context) {
        final badgeCounts =
            _HomeShellScope.maybeOf(context)?.badgeCounts ??
            const HomeResolvedBadgeCounts();

        final Widget mainContent = ChatReadingEntryScope(
          child: KeyboardPopScope(
            child: BlocSelector<ChatsCubit, ChatsState, ChatRouteIndex>(
              selector: (state) => state.openChatRoute,
              builder: (context, chatRoute) {
                Widget chatLayout({
                  required bool showChatCalendar,
                  required bool homeActive,
                }) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _HomeSplitAdaptiveLayout(
                          invertPriority: pane.hasChatPane,
                          showPrimary: !showChatCalendar,
                          primaryCollapseAvailable:
                              navPlacement != NavPlacement.bottom &&
                              !showChatCalendar &&
                              pane.hasChatPane,
                          centerSecondary: false,
                          centerPrimary: false,
                          animatePaneChanges: true,
                          primaryAlignment: Alignment.topLeft,
                          secondaryAlignment: Alignment.topLeft,
                          onCompactSecondaryDismiss:
                              chatRoute.isDismissibleSubroute
                              ? null
                              : _requestChatBack,
                          secondaryPaneIdentity: pane.scopeKey,
                          primaryChild: Nexus(
                            key: _nexusKey,
                            badgeCounts: badgeCounts.tabs,
                            tabs: tabs
                                .where((tab) => tab.isMessagingTab)
                                .toList(),
                            active: homeActive,
                            navPlacement: navPlacement,
                            showNavigationRail:
                                navPlacement != NavPlacement.rail,
                            navRailCollapsed: railCollapsed,
                            onToggleNavRail: onToggleNavRail,
                          ),
                          secondaryChild: _HomeSecondaryChatPane(
                            key: _chatPaneKey,
                            pane: pane,
                            homeActive: homeActive,
                            showChatCalendar: showChatCalendar,
                            backController: _chatBackController,
                          ),
                        ),
                      ),
                    ],
                  );
                }

                Widget calendarLayout({
                  required int? calendarTabIndex,
                  required bool animateMobileTabChanges,
                  required bool surfacePopEnabled,
                }) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: NotificationListener<NavigationNotification>(
                          onNotification: (notification) {
                            if (calendarCanHandleBack.value !=
                                notification.canHandlePop) {
                              calendarCanHandleBack.value =
                                  notification.canHandlePop;
                            }
                            return false;
                          },
                          child: BlocSelector<MeetingBloc, MeetingState, bool>(
                            selector: (state) => state.canCreateMeeting,
                            builder: (context, canCreateMeeting) =>
                                CalendarWidget(
                                  active: homeBranchActive && surfacePopEnabled,
                                  mobileTabIndex: calendarTabIndex,
                                  animateMobileTabChanges:
                                      animateMobileTabChanges,
                                  mobileTabChangeDuration:
                                      baseAnimationDuration,
                                  surfacePopEnabled: surfacePopEnabled,
                                  meetingSchedulingEnabled: canCreateMeeting,
                                  onMobileTabIndexChanged: (tabIndex) {
                                    final safeTab = tabIndex
                                        .clamp(0, 1)
                                        .toInt();
                                    _HomeShellScope.maybeOf(
                                      context,
                                    )?.setBottomNavIndex(
                                      HomeDestination.forCalendarTab(
                                        safeTab,
                                      ).index,
                                    );
                                  },
                                  bottomDragSession: calendarBottomDragSession,
                                ),
                          ),
                        ),
                      ),
                    ],
                  );
                }

                Widget contentForBottomIndex({
                  required int selectedBottomIndex,
                }) {
                  final destination =
                      HomeDestination.values[selectedBottomIndex];
                  final bool openCalendar =
                      hasCalendarBloc && destination.isCalendar;
                  final int? calendarTabIndex = openCalendar
                      ? HomeDestination.values[selectedBottomIndex].calendarTab
                      : null;
                  final bool showChatCalendar =
                      openJid != null && chatRoute.isCalendar;
                  final body = AxiDirectionalIndexedStack(
                    index: destination == HomeDestination.drafts
                        ? 1
                        : openCalendar
                        ? 2
                        : 0,
                    duration: navPlacement == NavPlacement.bottom
                        ? baseAnimationDuration
                        : Duration.zero,
                    animationEnabled:
                        navPlacement == NavPlacement.bottom && homeBranchActive,
                    children: [
                      chatLayout(
                        showChatCalendar: showChatCalendar,
                        homeActive:
                            homeBranchActive &&
                            destination == HomeDestination.home &&
                            (router == null ||
                                router
                                        .routerDelegate
                                        .currentConfiguration
                                        .lastOrNull
                                        ?.route
                                        .path ==
                                    HomeRoute.path),
                      ),
                      DraftsDestination(
                        searchKey: _draftSearchKey,
                        tab: tabs.singleWhere(
                          (tab) => tab.id == HomeTab.drafts,
                        ),
                        active:
                            homeBranchActive &&
                            destination == HomeDestination.drafts,
                        navPlacement: navPlacement,
                      ),
                      if (hasCalendarBloc)
                        calendarLayout(
                          calendarTabIndex: calendarTabIndex,
                          animateMobileTabChanges:
                              navPlacement == NavPlacement.bottom &&
                              homeBranchActive,
                          surfacePopEnabled: openCalendar,
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  );
                  return SafeArea(
                    top: false,
                    bottom: navPlacement != NavPlacement.bottom,
                    child: body,
                  );
                }

                return ListenableBuilder(
                  listenable: Listenable.merge([
                    bottomNavIndex,
                    router?.routerDelegate,
                  ]),
                  builder: (context, _) => contentForBottomIndex(
                    selectedBottomIndex: _normalizeBottomNavIndex(
                      bottomNavIndex?.value ?? 0,
                    ),
                  ),
                );
              },
            ),
          ),
        );

        final Widget calendarAwareContent = hasCalendarBloc
            ? Builder(
                builder: (context) {
                  final locate = context.read;
                  return CalendarTaskFeedbackObserver<CalendarBloc>(
                    onEvent: (event) => locate<CalendarBloc>().add(event),
                    child: mainContent,
                  );
                },
              )
            : mainContent;
        final scaffold = Scaffold(
          resizeToAvoidBottomInset: false,
          body: DefaultTabController(
            length: tabs.where((tab) => tab.isMessagingTab).length,
            animationDuration: baseAnimationDuration,
            child: _HomeTabIndexSync(
              child: _HomeCoordinatorBridge(
                storage: calendarStorage,
                child: AccountWelcomeGate(
                  child: ChatBackControllerScope(
                    controller: _chatBackController,
                    child: calendarAwareContent,
                  ),
                ),
              ),
            ),
          ),
        );
        return BlocListener<ChatsCubit, ChatsState>(
          listenWhen: (previous, current) =>
              previous.openJid != current.openJid ||
              (previous.openChatRoute.isCalendar &&
                  !current.openChatRoute.isCalendar),
          listener: (_, _) => _chatBackController.clearCalendarBackOwner(),
          child: _HomeExitPopGuard(
            onChatBack: _requestChatBack,
            calendarCanHandleBack: calendarCanHandleBack,
            chatCalendarBackChatId: _chatBackController.calendarBackChatId,
            child: ComposeSourceScope(
              child: _HomeActionLayer(
                hasCalendarBloc: hasCalendarBloc,
                shortcutFocusNode: shortcutFocusNode,
                onToggleSearch: () {
                  if (bottomNavIndex?.value == HomeDestination.drafts.index) {
                    _draftSearchKey.currentState?.toggleFromKeyboard();
                  } else {
                    _nexusKey.currentState?.toggleSearchFromKeyboard();
                  }
                },
                child: PageStorage(bucket: _scrollStorage, child: scaffold),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HomeSplitAdaptiveLayout extends StatefulWidget {
  const _HomeSplitAdaptiveLayout({
    required this.primaryChild,
    required this.secondaryChild,
    required this.invertPriority,
    required this.showPrimary,
    required this.primaryCollapseAvailable,
    required this.centerSecondary,
    required this.centerPrimary,
    required this.animatePaneChanges,
    required this.primaryAlignment,
    required this.secondaryAlignment,
    required this.onCompactSecondaryDismiss,
    required this.secondaryPaneIdentity,
  });

  final Widget primaryChild;
  final Widget secondaryChild;
  final bool invertPriority;
  final bool showPrimary;
  final bool primaryCollapseAvailable;
  final bool centerSecondary;
  final bool centerPrimary;
  final bool animatePaneChanges;
  final Alignment primaryAlignment;
  final Alignment secondaryAlignment;
  final FutureOr<bool> Function()? onCompactSecondaryDismiss;
  final String secondaryPaneIdentity;

  @override
  State<_HomeSplitAdaptiveLayout> createState() =>
      _HomeSplitAdaptiveLayoutState();
}

class _HomeSplitAdaptiveLayoutState extends State<_HomeSplitAdaptiveLayout> {
  var _primaryCollapsed = false;
  var _resizingPrimaryPane = false;
  double? _primaryPaneFraction;

  bool get _collapseAvailable =>
      widget.primaryCollapseAvailable && widget.showPrimary;

  @override
  void didUpdateWidget(covariant _HomeSplitAdaptiveLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_collapseAvailable || !_primaryCollapsed) {
      return;
    }
    _primaryCollapsed = false;
  }

  void _setPrimaryCollapsed(bool value) {
    if (!_collapseAvailable || _primaryCollapsed == value) {
      return;
    }
    setState(() {
      _primaryCollapsed = value;
    });
  }

  void _resizePrimaryPane(double fraction) {
    setState(() {
      _resizingPrimaryPane = true;
      _primaryPaneFraction = fraction;
    });
  }

  Future<void> _persistPrimaryPaneFraction() async {
    final fraction = _primaryPaneFraction;
    if (fraction == null) {
      return;
    }
    setState(() {
      _resizingPrimaryPane = false;
    });
    await context.read<SettingsCubit>().updateDesktopPrimaryPaneFraction(
      fraction,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final resizable =
        _collapseAvailable && EnvScope.of(context).isDesktopPlatform;
    final persistedPrimaryPaneFraction = context
        .watch<SettingsCubit>()
        .state
        .desktopPrimaryPaneFraction;
    return AxiAdaptiveLayout(
      invertPriority: widget.invertPriority,
      showPrimary: widget.showPrimary,
      centerSecondary: widget.centerSecondary,
      centerPrimary: widget.centerPrimary,
      animatePaneChanges: widget.animatePaneChanges && !_resizingPrimaryPane,
      primaryAlignment: widget.primaryAlignment,
      secondaryAlignment: widget.secondaryAlignment,
      primaryFraction: resizable
          ? _primaryPaneFraction ?? persistedPrimaryPaneFraction
          : null,
      onPrimaryFractionChanged: resizable ? _resizePrimaryPane : null,
      onPrimaryFractionChangeEnd: resizable
          ? _persistPrimaryPaneFraction
          : null,
      primaryCollapsed: _collapseAvailable && _primaryCollapsed,
      onPrimaryCollapsedChanged: _collapseAvailable
          ? _setPrimaryCollapsed
          : null,
      primaryCollapseTooltip: l10n.homeSplitCollapseLeftPane,
      primaryExpandTooltip: l10n.homeSplitExpandLeftPane,
      onCompactSecondaryDismiss: widget.onCompactSecondaryDismiss,
      secondaryPaneIdentity: widget.secondaryPaneIdentity,
      primaryChild: widget.primaryChild,
      secondaryChild: widget.secondaryChild,
    );
  }
}

class _HomeBlocScope extends StatelessWidget {
  const _HomeBlocScope({
    required this.tabs,
    required this.initialFilters,
    required this.child,
  });

  final List<HomeTabEntry> tabs;
  final Map<HomeTab, SearchFilterId?> initialFilters;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        final locate = context.read;
        final settings = locate<SettingsCubit>().state;
        return HomeBloc(
          refreshLinkedXmpp: locate<LinkedXmppAccountService>().refreshForHome,
          recoverEmailSetup: (jid) => locate<AuthenticationCubit>()
              .recoverEmailSetupForHomeRefresh(jid),
          xmppService: locate<XmppService>(),
          emailService: settings.endpointConfig.smtpEnabled
              ? locate<EmailService>()
              : null,
          tabs: tabs.map((tab) => tab.id).toList(growable: false),
          initialFilters: initialFilters,
        );
      },
      child: MultiBlocListener(
        listeners: [
          BlocListener<SettingsCubit, SettingsState>(
            listenWhen: (previous, current) =>
                previous.endpointConfig != current.endpointConfig,
            listener: (context, settings) {
              final locate = context.read;
              final emailService = settings.endpointConfig.smtpEnabled
                  ? locate<EmailService>()
                  : null;
              locate<HomeBloc>().add(HomeEmailServiceChanged(emailService));
              locate<ContactsCubit>().updateEmailService(emailService);
            },
          ),
          BlocListener<HomeBloc, HomeState>(
            listenWhen: (previous, current) =>
                previous.refreshStatus != current.refreshStatus,
            listener: (context, state) {
              final locate = context.read;
              if (state.refreshStatus.isSuccess) {
                locate<HomeBloc>().add(const HomeRefreshStatusCleared());
                return;
              }
              if (!state.refreshStatus.isFailure) {
                return;
              }
              final failure = state.refreshFailure;
              if (failure == null &&
                  state.failedLinkedAccounts.isEmpty &&
                  state.xmppRefreshStage == null) {
                locate<HomeBloc>().add(const HomeRefreshStatusCleared());
                return;
              }
              ShadToaster.maybeOf(context)?.show(
                FeedbackToast.error(
                  message: {
                    for (final account in state.failedLinkedAccounts)
                      '$account · ${context.l10n.chatsRefreshFailed}',
                    if (failure != null && state.xmppRefreshStage == null)
                      failure.resolve(context.l10n)
                    else if (failure == HomeRefreshFailure.both ||
                        failure == HomeRefreshFailure.email)
                      context.l10n.chatEmailSyncFailed,
                    if (state.xmppRefreshStage case final stage?)
                      stage.failureMessage(context.l10n),
                  }.join('\n'),
                ),
              );
              locate<HomeBloc>().add(const HomeRefreshStatusCleared());
            },
          ),
        ],
        child: child,
      ),
    );
  }
}

class _HomeSecondaryChatPane extends StatefulWidget {
  const _HomeSecondaryChatPane({
    super.key,
    required this.pane,
    required this.homeActive,
    required this.showChatCalendar,
    required this.backController,
  });

  final HomeSecondaryPane pane;
  final bool homeActive;
  final bool showChatCalendar;
  final ChatBackController backController;

  @override
  State<_HomeSecondaryChatPane> createState() => _HomeSecondaryChatPaneState();
}

class _HomeSecondaryChatPaneState extends State<_HomeSecondaryChatPane> {
  ({String chatId, Key key})? _session;

  @override
  void initState() {
    super.initState();
    _updateSessionFromPane();
  }

  @override
  void didUpdateWidget(covariant _HomeSecondaryChatPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateSessionFromPane();
  }

  void _updateSessionFromPane() {
    if (widget.pane.syncWithOpenChatRoute) {
      _retainChat(widget.pane.chatId!);
    } else if (!widget.homeActive) {
      _session = null;
    }
  }

  void _retainChat(String chatId) {
    if (_session?.chatId != chatId) {
      _session = (chatId: chatId, key: UniqueKey());
    }
  }

  @override
  Widget build(BuildContext context) {
    final pane = widget.pane;
    final session = _session;
    final showWelcome =
        widget.homeActive && pane.kind == HomeSecondaryPaneKind.welcomeFallback;
    final showSelected = widget.homeActive && pane.syncWithOpenChatRoute;
    final compact = MediaQuery.sizeOf(context).width < smallScreen;
    return BlocListener<ChatsCubit, ChatsState>(
      listenWhen: (previous, current) =>
          current.openJid != null &&
          previous.openJid != current.openJid &&
          _session?.chatId != current.openJid,
      listener: (_, state) => setState(() => _retainChat(state.openJid!)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (session != null)
            Visibility(
              key: session.key,
              maintainState: true,
              visible:
                  pane.chatId == session.chatId ||
                  (compact && !pane.hasChatPane),
              child: _HomeChatSessionPane(
                chatId: session.chatId,
                selected: showSelected && pane.chatId == session.chatId,
                active: widget.homeActive && pane.chatId == session.chatId,
                showChatCalendar: widget.showChatCalendar,
                backController: widget.backController,
              ),
            ),
          if (showWelcome && pane.chatId != session?.chatId)
            _HomeChatSessionPane(
              key: ValueKey(pane.scopeKey),
              chatId: pane.chatId!,
              selected: false,
              active: true,
              showChatCalendar: false,
              backController: widget.backController,
            ),
        ],
      ),
    );
  }
}

class _HomeChatSessionPane extends StatelessWidget {
  const _HomeChatSessionPane({
    super.key,
    required this.chatId,
    required this.selected,
    required this.active,
    required this.showChatCalendar,
    required this.backController,
  });

  final String chatId;
  final bool selected;
  final bool active;
  final bool showChatCalendar;
  final ChatBackController backController;

  @override
  Widget build(BuildContext context) {
    final chats = context.watch<ChatsCubit>().state;
    final settings = context.watch<SettingsCubit>().state;
    final locate = context.read;
    final chat = (chats.items ?? const <m.Chat>[])
        .followedBy(chats.allMessageRequests)
        .where((item) => item.chatId == chatId)
        .firstOrNull;
    final sessionMode = chat?.isDetachedArchive == true
        ? ChatSessionMode.archive
        : ChatSessionMode.live;
    return ChatSessionProviders(
      key: ValueKey(sessionMode),
      sessionMode: sessionMode,
      chatId: chatId,
      settings: settings,
      emailService:
          settings.endpointConfig.smtpEnabled &&
              sessionMode.allowsRemoteActivity
          ? locate<EmailService>()
          : null,
      locate: locate,
      child: AxiRouteVisibility(
        current: active && AxiRouteVisibility.isCurrentOf(context),
        child: Chat(
          active: active && !showChatCalendar,
          isOpen: chats.openJid == chatId,
          loadingTitle: chat?.localizedDisplayName(context.l10n),
          composerTransport: chats.openJid == chatId
              ? chats.navigation.composerTransport
              : null,
          syncWithOpenChatRoute: selected,
          calendarSurfaceActive: active,
          backController: selected ? backController : null,
        ),
      ),
    );
  }
}

class _HomeActionLayer extends StatelessWidget {
  const _HomeActionLayer({
    required this.hasCalendarBloc,
    required this.shortcutFocusNode,
    required this.onToggleSearch,
    required this.child,
  });

  final bool hasCalendarBloc;
  final FocusNode shortcutFocusNode;
  final VoidCallback onToggleSearch;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final platform = EnvScope.of(context).platform;
    final composeActivator = composeShortcutActivator(platform);
    final searchActivator = searchShortcutActivator(platform);
    final calendarActivator = calendarShortcutActivator(platform);
    final findActivator = findActionShortcut(platform);

    return Shortcuts(
      shortcuts: {
        composeActivator: const ComposeIntent(),
        searchActivator: const ToggleSearchIntent(),
        if (EnvScope.of(context).supportsDesktopShortcuts)
          calendarActivator: const ToggleCalendarIntent(),
        findActivator: const OpenFindActionIntent(),
      },
      child: Actions(
        actions: {
          ComposeIntent: CallbackAction<ComposeIntent>(
            onInvoke: (_) {
              openComposeDraft(
                context,
                attachmentMetadataIds: const <String>[],
              );
              return null;
            },
          ),
          ToggleSearchIntent: CallbackAction<ToggleSearchIntent>(
            onInvoke: (_) {
              onToggleSearch();
              return null;
            },
          ),
          ToggleCalendarIntent: CallbackAction<ToggleCalendarIntent>(
            onInvoke: (_) {
              if (!hasCalendarBloc) return null;
              final scope = _HomeShellScope.maybeOf(context);
              final int currentIndex = (scope?.bottomNavIndex.value ?? 0)
                  .clamp(0, HomeDestination.values.length - 1)
                  .toInt();
              if (HomeDestination.values[currentIndex].isCalendar) {
                scope?.setBottomNavIndex(0);
                return null;
              }
              scope?.setBottomNavIndex(HomeDestination.grid.index);
              return null;
            },
          ),
          OpenFindActionIntent: CallbackAction<OpenFindActionIntent>(
            onInvoke: (_) {
              locate<AccessibilityActionBloc>().add(
                const AccessibilityMenuOpened(),
              );
              return null;
            },
          ),
        },
        child: Focus(
          focusNode: shortcutFocusNode,
          autofocus: true,
          child: Stack(
            children: [
              child,
              const Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: ComposeWindowOverlay(),
                ),
              ),
              const AccessibilityActionMenu(),
            ],
          ),
        ),
      ),
    );
  }
}
