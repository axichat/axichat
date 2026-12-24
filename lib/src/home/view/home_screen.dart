// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/accessibility/view/desktop_shortcuts.dart';
import 'package:lucide_icons_flutter/lucide_icons_200.dart';

import 'package:axichat/src/accessibility/bloc/accessibility_action_bloc.dart';
import 'package:axichat/src/accessibility/view/accessibility_action_menu.dart';
import 'package:axichat/src/accessibility/view/shortcut_hint.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/calendar/view/shell/calendar_alert_badge_builder.dart';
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
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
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
import 'package:axichat/src/share/bloc/share_intent_cubit.dart';
import 'package:axichat/src/share/share_handoff.dart';
import 'package:axichat/src/email/view/email_message_reader.dart';
import 'package:axichat/src/spam/view/spam_list.dart';
import 'package:axichat/src/storage/database.dart' as db;
import 'package:axichat/src/storage/models.dart' as m;
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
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

HomeSearchSlot? _resolveHomeSearchSlot(
  BuildContext context,
  HomeTab? activeTab,
) {
  final foldersSection = _HomeShellScope.maybeOf(context)?.foldersSection.value;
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
  final counts = HomeResolvedBadgeCounts(chats: chatsUnreadCount);
  return (
    contacts: counts.contacts,
    important: counts.important,
    spam: counts.spam,
    folders: counts.folders,
    home: counts.home,
    tabs: counts.tabs,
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
    final scope = _HomeShellScope.maybeOf(context);
    bool isFolderCurrent() =>
        mounted &&
        route?.isCurrent == true &&
        (scope == null ||
            (scope.foldersSection.value == widget.folder &&
                scope.selectedBottomIndex.value ==
                    HomeDestination.home.index)) &&
        TickerMode.getValuesNotifier(context).value.enabled;
    if (!isFolderCurrent()) return;
    if (!_openingItems.add(item.itemKey)) return;
    setState(() {});
    try {
      final opened = await context.read<ChatsCubit>().openFolderMessage(
        item,
        isFolderCurrent: isFolderCurrent,
      );
      if (!mounted) return;
      if (opened == ChatOpenResult.opened &&
          isFolderCurrent() &&
          context.read<ChatsCubit>().state.openJid == item.chatId) {
        scope?.selectFolderMessage(item);
      }
      if (opened == ChatOpenResult.unavailable && isFolderCurrent()) {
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
        padTop: !EnvScope.of(context).usesMobileControls,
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
  final String collectionId;
  final String? title;

  m.SystemMessageCollection? get systemCollection =>
      m.SystemMessageCollection.fromId(collectionId);

  bool get isImportant =>
      systemCollection == m.SystemMessageCollection.important;
  bool get isCustom => kind == FolderHomeSectionKind.custom;

  String label(AppLocalizations l10n) => switch (kind) {
    FolderHomeSectionKind.system =>
      systemCollection?.label(l10n) ?? l10n.homeTabFolders,
    FolderHomeSectionKind.custom => title ?? l10n.homeTabFolders,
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

class _FoldersTab extends StatelessWidget {
  const _FoldersTab();

  @override
  Widget build(BuildContext context) {
    if (EnvScope.of(context).navPlacement == NavPlacement.rail) {
      return const _FoldersOverviewPage();
    }
    return const _FolderNavigation();
  }
}

class _FolderNavigation extends StatelessWidget {
  const _FolderNavigation();

  @override
  Widget build(BuildContext context) {
    final shell = _HomeShellScope.maybeOf(context)!;
    final storage = PageStorage.of(context);
    final split = EnvScope.of(context).navPlacement == NavPlacement.rail;
    return FocusScope(
      key: shell.folderPaneKey,
      child: ValueListenableBuilder(
        valueListenable: shell.foldersSection,
        builder: (_, selection, _) => Navigator(
          pages: [
            MaterialPage<void>(
              child: split
                  ? const SizedBox.shrink()
                  : PageStorage(
                      bucket: storage,
                      child: const _FoldersOverviewPage(),
                    ),
            ),
            if (selection case final folder?)
              MaterialPage<void>(
                key: ValueKey(folder),
                arguments: folder,
                child: PageStorage(
                  bucket: storage,
                  child: _FolderContent(
                    key: PageStorageKey((folder.kind, folder.collectionId)),
                    folder: folder,
                  ),
                ),
              ),
          ],
          onDidRemovePage: (page) {
            if (page.arguments is FolderHomeSection &&
                identical(shell.foldersSection.value, page.arguments)) {
              shell.setFoldersSection(null);
            }
          },
        ),
      ),
    );
  }
}

class _FolderContent extends StatelessWidget {
  const _FolderContent({super.key, required this.folder});
  final FolderHomeSection folder;

  @override
  Widget build(BuildContext context) {
    final detail = _FoldersDetailPage(
      folder: folder,
      badgeCount: context.select(
        (FoldersCubit cubit) =>
            cubit.state.unreadByFolder[folder.collectionId] ?? 0,
      ),
    );
    if (folder.isImportant) return detail;
    return BlocProvider(
      create: (context) => FoldersCubit(
        xmppService: context.read<XmppService>(),
        emailService:
            context.read<SettingsCubit>().state.endpointConfig.smtpEnabled
            ? context.read<EmailService>()
            : null,
        collectionId: folder.collectionId,
      ),
      child: detail,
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
    final mobile = EnvScope.of(context).usesMobileControls;
    if (collections == null) {
      return Center(
        child: AxiProgressIndicator(color: context.colorScheme.foreground),
      );
    }
    final folders = folderState.activeCollections
        .map((collection) {
          final systemCollection = collection.systemCollection;
          return systemCollection == null
              ? FolderHomeSection.custom(collection)
              : FolderHomeSection.system(systemCollection);
        })
        .toList(growable: false);
    return ColoredBox(
      color: context.colorScheme.background,
      child: FolderPullToRefresh(
        overview: true,
        child: ListView(
          key: const PageStorageKey('folders-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: mobile
              ? EdgeInsets.symmetric(vertical: spacing.s)
              : EdgeInsets.symmetric(horizontal: AxiListInset.of(context)),
          children: [
            for (final (index, folder) in folders.indexed) ...[
              if (!mobile &&
                  index > 0 &&
                  folder.kind != folders[index - 1].kind)
                Padding(
                  padding: .symmetric(vertical: spacing.s),
                  child: const AxiModalEdgeDivider(),
                ),
              Padding(
                padding: mobile
                    ? EdgeInsets.zero
                    : EdgeInsets.symmetric(horizontal: spacing.xs),
                child: _FoldersListItem(
                  folder: folder,
                  badgeCount:
                      folderState.unreadByFolder[folder.collectionId] ?? 0,
                ),
              ),
              if (mobile) SizedBox(height: spacing.xs),
            ],
          ],
        ),
      ),
    );
  }
}

class _FoldersActions extends StatelessWidget {
  const _FoldersActions();

  @override
  Widget build(BuildContext context) {
    final foldersSection = _HomeShellScope.maybeOf(context)?.foldersSection;
    if (foldersSection == null) {
      return const SizedBox.shrink();
    }
    return BlocSelector<FoldersCubit, FoldersState, bool>(
      selector: (state) => state.collections != null,
      builder: (_, foldersLoaded) => ValueListenableBuilder(
        valueListenable: foldersSection,

        builder: (context, section, _) {
          if (!foldersLoaded ||
              (section != null &&
                  EnvScope.of(context).navPlacement != NavPlacement.rail)) {
            return const SizedBox.shrink();
          }
          final spacing = context.spacing;
          return Padding(
            padding: .fromLTRB(
              spacing.m,
              spacing.s,
              spacing.m,
              spacing.m + spacing.xs,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              heightFactor: 1,
              child: const _FolderButtons(),
            ),
          );
        },
      ),
    );
  }
}

class _FolderButtons extends StatelessWidget {
  const _FolderButtons({this.showRules = true});

  final bool showRules;

  static AxiMenuAction rulesAction(BuildContext context) => AxiMenuAction(
    key: 'folder-rules',
    label: context.l10n.emailRecipientRules,
    icon: LucideIcons.listFilter,
    onPressed: () => unawaited(showRecipientFolderRules(context)),
  );

  @override
  Widget build(BuildContext context) {
    final create = AxiFab(
      text: context.l10n.folderCreateTitle,
      iconData: LucideIcons.folderPlus,
      onPressed: () => unawaited(showFolderCreateDialog(context)),
    );
    if (!showRules) return create;
    final rules = rulesAction(context);
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AxiButton.groupSpacing(context),
      runSpacing: context.spacing.s,
      children: [
        AxiFab(
          text: rules.label,
          iconData: LucideIcons.listFilter,
          variant: AxiButtonVariant.secondary,
          onPressed: rules.onPressed,
        ),
        create,
      ],
    );
  }
}

class _FoldersListItem extends StatelessWidget {
  const _FoldersListItem({required this.folder, required this.badgeCount});

  final int badgeCount;

  final FolderHomeSection folder;

  @override
  Widget build(BuildContext context) {
    final shell = _HomeShellScope.maybeOf(context)!;
    return ValueListenableBuilder(
      valueListenable: shell.foldersSection,
      builder: (_, current, _) => _FolderListRow(
        selected: current == folder,
        folder: folder,
        badgeCount: badgeCount,
        onPressed: () => shell.setFoldersSection(folder),
      ),
    );
  }
}

class _FoldersDetailPage extends StatefulWidget {
  const _FoldersDetailPage({required this.folder, required this.badgeCount});

  final int badgeCount;

  final FolderHomeSection folder;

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
    final l10n = context.l10n;
    final folder = widget.folder;
    final env = EnvScope.of(context);
    final refreshing = context.select(
      (FoldersCubit cubit) => cubit.state.refreshingItems,
    );
    final content = _HomeFolderMessagesTab(
      folder: folder,
      searchSlot: folder.isImportant
          ? HomeSearchSlot.foldersImportant
          : HomeSearchSlot.foldersCollection,
      collapseLongEmails: _collapseLongEmails,
    );
    final title = Row(
      mainAxisAlignment: env.usesMobileControls ? .center : .start,
      spacing: spacing.s,
      children: [
        Flexible(
          child: Text(
            folder.label(l10n),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: env.usesMobileControls
                ? context.textTheme.sectionTitle
                : context.textTheme.chatTitle,
          ),
        ),
        if (widget.badgeCount > 0)
          AxiCountBadge(
            key: ValueKey<String>('home-folders-badge-${folder.collectionId}'),
            count: widget.badgeCount,
          ),
      ],
    );
    final ltr = Directionality.of(context) == TextDirection.ltr;
    void back() => Navigator.of(context).maybePop();
    final header = Row(
      children: [
        if (env.usesMobileControls) ...[
          AxiIconButton.ghost(
            iconData: ltr ? LucideIcons.arrowLeft : LucideIcons.arrowRight,
            semanticLabel: l10n.commonBack,
            tooltip: l10n.commonBack,
            onPressed: back,
          ),
          Expanded(child: Semantics(header: true, child: title)),
        ] else ...[
          Expanded(
            child: AxiListButton(
              key: ValueKey<String>('home-folders-row-${folder.collectionId}'),
              semanticLabel: l10n.commonLabeledValue(
                l10n.commonBack,
                folder.label(l10n),
              ),
              leading: Icon(
                ltr ? LucideIcons.chevronLeft : LucideIcons.chevronRight,
                size: context.sizing.menuItemIconSize,
              ),
              onPressed: back,
              child: title,
            ),
          ),
          SizedBox(width: spacing.s),
        ],
        if (env.isDesktopPlatform)
          AxiIconButton.ghost(
            iconData: LucideIcons.refreshCw,
            semanticLabel: l10n.commonRefresh,
            tooltip: l10n.commonRefresh,
            loading: refreshing,
            onPressed: refreshing ? null : () => context.refreshFolder(),
          ),
        _FolderLongEmailCollapseButton(
          collapsed: _collapseLongEmails,
          onPressed: _toggleCollapseLongEmails,
        ),
      ],
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): back},
      child: ColoredBox(
        color: context.colorScheme.background,
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            if (env.isDesktopPlatform)
              LayoutBuilder(
                builder: (context, constraints) {
                  final inset = _homeListInset(context, constraints.maxWidth);
                  return AxiAppBar(
                    showTitle: false,
                    expandHeight: true,
                    startInset: inset + spacing.s,
                    endInset: inset + spacing.m,
                    leading: header,
                  );
                },
              )
            else ...[
              Padding(
                padding: env.usesMobileControls
                    ? .symmetric(horizontal: spacing.xs)
                    : .symmetric(horizontal: spacing.s, vertical: spacing.xs),
                child: header,
              ),
              const AxiModalEdgeDivider(),
            ],
            Expanded(child: _HomeListViewport(child: content)),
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
      iconSize: EnvScope.of(context).usesMobileControls
          ? sizing.iconButtonIconSize
          : sizing.menuItemIconSize,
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
    this.selected = false,
  });

  final FolderHomeSection folder;
  final int badgeCount;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final label = folder.label(l10n);
    final ltr = Directionality.of(context) == TextDirection.ltr;
    final mobile = EnvScope.of(context).usesMobileControls;
    final badge = badgeCount > 0
        ? AxiCountBadge(
            key: ValueKey<String>('home-folders-badge-${folder.collectionId}'),
            count: badgeCount,
          )
        : null;
    final button = AxiListButton(
      key: ValueKey<String>('home-folders-row-${folder.collectionId}'),
      selected: mobile ? null : selected,
      onPressed: onPressed,
      leading: Icon(folder.iconData),
      trailing: Row(
        mainAxisSize: .min,
        children: [
          if (mobile) ...[?badge, SizedBox(width: spacing.xs)],
          Icon(
            ltr ? LucideIcons.chevronRight : LucideIcons.chevronLeft,
            size: sizing.menuItemIconSize,
          ),
        ],
      ),
      child: Row(
        spacing: spacing.s,
        children: [
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          if (!mobile) ?badge,
        ],
      ),
    );
    if (!mobile) return button;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: sizing.listButtonHeight + spacing.s,
      ),
      child: button,
    );
  }
}

class _HomeShellScope extends InheritedWidget {
  const _HomeShellScope({
    required this.badgeCounts,
    required this.calendarBottomDragSession,
    required this.bottomNavIndex,
    required this.folderPaneKey,
    required this.selectFolderMessage,
    required this.detailChat,
    required this.selectDetailChat,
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
  final GlobalKey folderPaneKey;
  final ValueChanged<m.FolderMessageItem> selectFolderMessage;
  final ({HomeTab? tab, String chatId})? detailChat;
  final void Function(HomeTab? tab, String? chatId) selectDetailChat;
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
        folderPaneKey != oldWidget.folderPaneKey ||
        selectFolderMessage != oldWidget.selectFolderMessage ||
        detailChat != oldWidget.detailChat ||
        selectDetailChat != oldWidget.selectDetailChat ||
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
            collectionId: m.SystemMessageCollection.important.id,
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
      create: (_) => MeetingSchedulingService(
        databaseBuilder: () => locate<XmppService>().database,
        emailService: locate<EmailService>(),
        reminderService: locate<XmppService>(),
        attendanceService: locate<XmppService>(),
        localStorage: storage,
      ),
      dispose: (service) => service.close(),
      child: Builder(
        builder: (_) => BlocProvider<MeetingBloc>(
          lazy: false,
          create: (context) => MeetingBloc(
            schedulingService: context.read<MeetingSchedulingService>(),
            schedulingEnabled: meetingSchedulingEnabled,
            displayTimeZone: locate<SettingsCubit>().state.displayTimeZone,
          )..add(const MeetingStarted()),
          child: Builder(
            builder: (_) {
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
                        locate<SettingsCubit>().state.displayTimeZone;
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
                        current.endpointConfig.smtpEnabled ||
                    previous.calendarTimeZoneId != current.calendarTimeZoneId,
                listener: (context, state) => context.read<MeetingBloc>().add(
                  MeetingConfigurationChanged(
                    schedulingEnabled: state.endpointConfig.smtpEnabled,
                    displayTimeZone: state.displayTimeZone,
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
    final activeIndex = navigationShell.currentIndex;
    final homeIsActive = activeIndex == _HomeShellState._homeBranchIndex;
    return PopScope<void>(
      canPop: homeIsActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !homeIsActive) {
          navigationShell.goBranch(_HomeShellState._homeBranchIndex);
        }
      },
      child: AxiDirectionalIndexedStack(
        index: activeIndex,
        duration: navPlacement == NavPlacement.bottom
            ? baseAnimationDuration
            : Duration.zero,
        animationEnabled: navPlacement == NavPlacement.bottom,
        children: [
          for (var index = 0; index < children.length; index++)
            NotificationListener<NavigationNotification>(
              onNotification: (_) => index != activeIndex,
              child: NavigatorPopHandler<void>(
                enabled: index == activeIndex,
                child: children[index],
              ),
            ),
        ],
      ),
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
              padding: .only(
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
        crossAxisAlignment: .stretch,
        children: [
          const ConnectivityIndicator(reserveTopInsetWhenHidden: true),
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

  static Future<void> pushMeetingDetails(
    BuildContext context,
    PageRoute<void> route,
  ) async {
    final shell = context.findAncestorStateOfType<_HomeShellState>();
    if (shell?._meetingDetails?.isActive == true) return;
    shell?._meetingDetails = route;
    try {
      await Navigator.of(context).push<void>(route);
    } finally {
      if (shell?._meetingDetails == route) shell?._meetingDetails = null;
    }
  }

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
  PageRoute<void>? _meetingDetails;
  final _folderPaneKey = GlobalKey();
  final ValueNotifier<FolderHomeSection?> _foldersSection =
      ValueNotifier<FolderHomeSection?>(null);
  FolderHomeSection _lastFolder = FolderHomeSection.system(
    m.SystemMessageCollection.important,
  );
  NavPlacement? _previousPlacement;
  final ValueNotifier<int> _homeTabIndex = ValueNotifier<int>(0);
  final ValueNotifier<int> _selectedBottomIndex = ValueNotifier<int>(0);
  List<int> _mobileMinimizedDraftIds = const <int>[];
  bool _railCollapsed = false;
  final _rememberedChats = <HomeTab, String>{};
  ({HomeTab? tab, String chatId})? _detailChat;
  m.FolderMessageItem? _folderMessage;

  void _selectFolderMessage(m.FolderMessageItem item) {
    if (item.collectionId != _foldersSection.value?.collectionId) return;
    _folderMessage = item;
    _selectDetailChat(HomeTab.folders, item.chatId);
  }

  void _selectDetailChat(HomeTab? tab, String? chatId) {
    if (tab == HomeTab.folders && chatId == null) _folderMessage = null;
    final detail = tab == null || tab == HomeTab.chats || chatId == null
        ? null
        : (tab: tab, chatId: chatId);
    if (detail == _detailChat) return;
    setState(() => _detailChat = detail);
  }

  Future<void> _selectMessagingTab(List<HomeTabEntry> tabs, int index) async {
    final previousIndex = _homeTabIndex.value;
    final previous = tabs[previousIndex].id;
    final target = tabs[index].id;
    if (target == HomeTab.folders && _foldersSection.value == null) {
      _foldersSection.value = _lastFolder;
    }
    if (previous != target) {
      final state = context.read<ChatsCubit>().state;
      final currentId = state.openJid;
      if (previous == HomeTab.chats || previous == HomeTab.unknownSenders) {
        if (currentId != null &&
            (previous == HomeTab.chats
                ? _detailChat?.chatId != currentId
                : _detailChat == (tab: previous, chatId: currentId))) {
          _rememberedChats[previous] = currentId;
        } else {
          _rememberedChats.remove(previous);
        }
      }
      final chatId = _rememberedChats[target];
      final message = _folderMessage;
      if (target == HomeTab.folders &&
          message != null &&
          (currentId != message.chatId ||
              _detailChat?.tab != HomeTab.folders)) {
        final origin = _selectedBottomIndex.value;
        bool stillSelected() =>
            mounted &&
            _homeTabIndex.value == previousIndex &&
            origin == _selectedBottomIndex.value &&
            identical(message, _folderMessage) &&
            _foldersSection.value?.collectionId == message.collectionId;
        final result = await context.read<ChatsCubit>().openFolderMessage(
          message,
          isFolderCurrent: stillSelected,
        );
        if (!mounted ||
            !stillSelected() ||
            result == ChatOpenResult.cancelled) {
          return;
        }
        final latest = context.read<ChatsCubit>().state;
        if (result == ChatOpenResult.opened
            ? latest.openJid != message.chatId
            : latest.navigation != state.navigation) {
          return;
        }
        if (result == ChatOpenResult.opened) {
          _selectFolderMessage(message);
        } else {
          _folderMessage = null;
        }
      } else if (chatId != null &&
          state.canResumeConversation(
            chatId,
            request: target == HomeTab.unknownSenders,
          )) {
        if (currentId != chatId) {
          await context.read<ChatsCubit>().openChat(jid: chatId);
          if (!mounted ||
              previousIndex != _homeTabIndex.value ||
              context.read<ChatsCubit>().state.openJid != chatId) {
            return;
          }
        }
        _selectDetailChat(target, chatId);
      }
      _setHomeTabIndexValue(index);
    }
    _onBottomNavSelected(HomeDestination.home.index);
  }

  @override
  void initState() {
    super.initState();
    _bottomNavIndex.addListener(_handleBottomNavIndexSelection);
    _syncSelectedBottomIndex();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final placement = EnvScope.of(context).navPlacement;
    if (_previousPlacement == NavPlacement.bottom &&
        placement == NavPlacement.rail &&
        _folderPaneKey.currentContext != null &&
        _foldersSection.value == null) {
      _foldersSection.value = _lastFolder;
    }
    _previousPlacement = placement;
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

  void _closeMeetingDetails() {
    final route = _meetingDetails;
    if (route == null || !route.isCurrent) return;
    route.navigator?.removeRoute(route);
  }

  void _showChatsForIntent() {
    _closeMeetingDetails();
    _selectDetailChat(null, null);
    _homeTabIndex.value = 0;
    _bottomNavIndex.value = 0;
    _syncSelectedBottomIndex(0);
  }

  void _setFoldersSectionValue(FolderHomeSection? section) {
    if (_foldersSection.value == section) {
      return;
    }
    _folderMessage = null;
    if (_detailChat case (tab: HomeTab.folders, chatId: final chatId)) {
      setState(() => _detailChat = (tab: null, chatId: chatId));
    }
    if (section != null) _lastFolder = section;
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

  void _openRailCalendar() {
    final unscheduled = _bottomNavIndex.value == HomeDestination.sidebar.index;
    context.read<CalendarBloc>().add(
      CalendarEvent.alertBadgesAcknowledged(
        bucket: unscheduled
            ? CalendarAlertBadgeBucket.unscheduled
            : CalendarAlertBadgeBucket.scheduled,
        now: DateTime.now(),
      ),
    );
    _onBottomNavSelected(
      unscheduled ? HomeDestination.sidebar.index : HomeDestination.grid.index,
    );
  }

  void _onBottomNavSelected(int index) {
    assert(index >= 0 && index < HomeDestination.values.length);
    if (index < 0 || index >= HomeDestination.values.length) {
      return;
    }
    _closeMeetingDetails();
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
        label: navPlacement == NavPlacement.rail
            ? l10n.messageRequestsTitle
            : l10n.homeTabNew,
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
        body: DraftsList(
          key: const PageStorageKey('Drafts'),
          physics: EnvScope.of(context).isDesktopPlatform
              ? null
              : const AlwaysScrollableScrollPhysics(),
        ),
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
    final messagingTabs = tabs.where((tab) => tab.isMessagingTab).toList();
    final railTabs = [
      ...messagingTabs,
      tabs.singleWhere((tab) => tab.id == HomeTab.drafts),
    ];
    final initialTabFilters = <HomeTab, SearchFilterId?>{
      for (final entry in tabs)
        if (entry.searchFilters.isNotEmpty)
          entry.id: entry.searchFilters.first.id,
    };
    return MobileComposeDraftHostScope(
      onDraftOpened: _dismissMobileDraft,
      onDraftMinimized: _recordMobileDraft,
      child: _HomeBlocScope(
        tabs: tabs,
        initialFilters: initialTabFilters,
        child: HomeBadgeCoordinator(
          builder: (_, badgeCounts) {
            final layout = ListenableBuilder(
              listenable: Listenable.merge([_bottomNavIndex, _homeTabIndex]),
              child: _HomeShellTopFrame(
                draftIds: _mobileMinimizedDraftIds,
                showMinimizedDrafts:
                    widget.navigationShell.currentIndex == _homeBranchIndex,
                onDismissDraft: _dismissMobileDraft,
                child: widget.navigationShell,
              ),
              builder: (context, frame) {
                final selectedBottomIndex = _selectedBottomNavIndex(
                  _bottomNavIndex.value,
                );
                final activeTab = context.select<HomeBloc, HomeTab?>(
                  (bloc) => bloc.state.activeTab,
                );
                final hideBottomBarForChat =
                    isChatOpen &&
                    (_detailChat?.chatId == chatsState.openJid
                        ? _detailChat?.tab != null &&
                              _detailChat?.tab == activeTab
                        : activeTab == HomeTab.chats) &&
                    selectedBottomIndex == 0 &&
                    !isChatCalendarRoute;
                final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
                final meetingsActive =
                    widget.navigationShell.currentIndex == _meetingsBranchIndex;
                final hasBottomNavigation =
                    navPlacement == NavPlacement.bottom && !meetingsActive;
                final profileActive =
                    !meetingsActive &&
                    selectedBottomIndex == HomeDestination.settings.index;
                final calendarActive =
                    !meetingsActive &&
                    HomeDestination.values[selectedBottomIndex].isCalendar;
                final selectedIndex =
                    selectedBottomIndex == HomeDestination.drafts.index
                    ? messagingTabs.length
                    : _homeTabIndex.value;
                return _HomeRailLayout.resolve(
                  context: context,
                  rail: navPlacement == NavPlacement.rail
                      ? _HomeNavigationRail(
                          meetingsActive: meetingsActive,
                          profileActive: profileActive,
                          calendarActive: calendarActive,
                          selectedIndex: selectedIndex,
                          onMeetingsSelected: () {
                            _closeMeetingDetails();
                            widget.navigationShell.goBranch(
                              _meetingsBranchIndex,
                            );
                          },
                          tabs: railTabs,
                          onDestinationSelected: (index) {
                            if (railTabs[index].id == HomeTab.drafts) {
                              _onBottomNavSelected(
                                HomeDestination.drafts.index,
                              );
                              return;
                            }
                            _selectMessagingTab(messagingTabs, index);
                          },
                          onCalendarSelected: _openRailCalendar,
                          calendarAvailable: calendarAvailable,
                          collapsed: _railCollapsed,
                          badgeCounts: badgeCounts.tabs,
                          onBottomNavSelected: _onBottomNavSelected,
                          onCollapsedChanged: (value) {
                            setState(() {
                              _railCollapsed = value;
                            });
                          },
                        )
                      : null,
                  child: CustomMultiChildLayout(
                    delegate: _HomeShellLayoutDelegate(
                      keyboardInset: keyboardInset,
                    ),
                    children: [
                      LayoutId(
                        id: _HomeShellSlot.content,
                        child: MediaQuery.removePadding(
                          context: context,
                          removeBottom:
                              hasBottomNavigation &&
                              (!hideBottomBarForChat || keyboardInset > 0),
                          child: frame!,
                        ),
                      ),
                      if (hasBottomNavigation && !hideBottomBarForChat)
                        LayoutId(
                          id: _HomeShellSlot.bottomBar,
                          child: _HomeShellBottomBar(
                            calendarBottomDragSession:
                                _calendarBottomDragSession,
                            homeBadgeCount: badgeCounts.home,
                            selectedBottomIndex: selectedBottomIndex,
                            onBottomNavSelected: _onBottomNavSelected,
                            calendarAvailable: calendarAvailable,
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
            return _HomeShellScope(
              badgeCounts: badgeCounts,
              calendarBottomDragSession: _calendarBottomDragSession,
              bottomNavIndex: _bottomNavIndex,
              folderPaneKey: _folderPaneKey,
              selectFolderMessage: _selectFolderMessage,
              detailChat: _detailChat,
              selectDetailChat: _selectDetailChat,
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
                child: ProviderSpamMoveFeedback(child: layout),
              ),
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

String? _resolveWelcomeChatId(List<m.Chat> items, String? principalJid) {
  for (final chat in items) {
    if (chat.isSignupWelcomeChat(principalJid)) {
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
  required String? principalJid,
  required String? openChatId,
  required NavPlacement navPlacement,
  required List<m.Chat> items,
  HomeTab? destination = HomeTab.chats,
  String? selectedChatId,
}) {
  if (destination != HomeTab.chats &&
      (navPlacement == NavPlacement.rail || openChatId != selectedChatId)) {
    if ((destination == HomeTab.folders ||
            destination == HomeTab.unknownSenders) &&
        openChatId != null &&
        openChatId.isNotEmpty &&
        openChatId == selectedChatId) {
      return HomeSecondaryPane.openChat(openChatId);
    }
    return const HomeSecondaryPane.none();
  }
  final trimmedOpenChatId = openChatId?.trim();
  if (trimmedOpenChatId != null && trimmedOpenChatId.isNotEmpty) {
    return HomeSecondaryPane.openChat(trimmedOpenChatId);
  }
  if (navPlacement == NavPlacement.bottom) {
    return const HomeSecondaryPane.none();
  }
  final welcomeChatId = _resolveWelcomeChatId(items, principalJid);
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
  final StreamController<void> _shareIntentRequests = StreamController<void>();
  late final StreamSubscription<void> _shareIntentRequestSubscription;
  ShareIntentState? _presentedShareFailure;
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
  }

  @override
  void dispose() {
    AndroidMessagingRuntime.instance.activityAttached.removeListener(
      _handleShareActivityChanged,
    );
    unawaited(_shareIntentRequestSubscription.cancel());
    unawaited(_shareIntentRequests.close());
    _shortcutFocusNode.dispose();
    _calendarCanHandleBack.dispose();
    super.dispose();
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
      final body = payload.text ?? _emptyShareBody;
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
          );
          if (!mounted ||
              !_canHandleShareIntent ||
              !locate<ShareIntentCubit>().isCurrent(payload)) {
            return;
          }
          await locate<ChatsCubit>().openChat(
            jid: chat.chatId,
            route: ChatRouteIndex.main,
          );
          if (!mounted ||
              !_canHandleShareIntent ||
              !locate<ShareIntentCubit>().isCurrent(payload)) {
            return;
          }
          if (locate<ChatsCubit>().state.openJid != chat.chatId) {
            await locate<ShareIntentCubit>().consumeIfCurrent(payload);
            return;
          }
          _HomeShellScope.maybeOf(context)?.showChatsForIntent();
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
      );
      if (!mounted ||
          !_canHandleShareIntent ||
          !locate<ShareIntentCubit>().isCurrent(payload)) {
        return;
      }
      final accepted = await locate<DraftCubit>().handOffSharedAttachments(
        preparedAttachments,
        accept: (ids) {
          if (!mounted ||
              !_canHandleShareIntent ||
              !locate<ShareIntentCubit>().isCurrent(payload)) {
            return false;
          }
          if (body.isEmpty && ids.isEmpty) return true;
          return openComposeDraft(
            context,
            body: body,
            jids: _emptyShareJids,
            attachmentMetadataIds: ids,
          );
        },
      );
      if (accepted && mounted) {
        await locate<ShareIntentCubit>().consumeIfCurrent(payload);
      }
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
          listener: (_, _) => _queueShareIntentHandling(),
        ),
        BlocListener<ShareIntentCubit, ShareIntentState>(
          listener: (_, _) => _queueShareIntentHandling(),
        ),
      ],
      child: _HomeContent(
        chatBackController: context.watch<ChatBackController>(),
        storageManager: storageManager,
        shortcutFocusNode: _shortcutFocusNode,
        bottomNavIndex: bottomNavIndex,
        homeBranchActive: homeShellScope?.homeBranchActive ?? false,
        calendarCanHandleBack: _calendarCanHandleBack,
        calendarBottomDragSession: calendarBottomDragSession,
        tabs: tabs,
      ),
    );
  }
}

class _HomeExitPopGuard extends StatefulWidget {
  final bool visibleChat;
  final GlobalKey<NavigatorState> detailNavigator;

  const _HomeExitPopGuard({
    required this.visibleChat,
    required this.detailNavigator,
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
      builder: (_, _) {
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
            final destination = HomeDestination.values[selectedBottomIndex];
            final nestedCalendarHandlesBack = destination.isCalendar
                ? widget.calendarCanHandleBack.value
                : destination == HomeDestination.home &&
                      widget.visibleChat &&
                      selection.chatId != null &&
                      selection.route.isCalendar &&
                      widget.chatCalendarBackChatId.value == selection.chatId;
            final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
            final canPop =
                !keyboardVisible &&
                (nestedCalendarHandlesBack ||
                    (destination == HomeDestination.home &&
                        selection.chatId == null &&
                        activeIndex == 0));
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
                if (destination != HomeDestination.home) {
                  shell.setBottomNavIndex(HomeDestination.home.index);
                  return;
                }
                if (widget.visibleChat && selection.chatId != null) {
                  unawaited(widget.onChatBack());
                  return;
                }
                final details = widget.detailNavigator.currentState;
                if (details != null && details.canPop()) {
                  unawaited(details.maybePop());
                  return;
                }
                if (context.read<HomeBloc>().state.activeTab ==
                        HomeTab.folders &&
                    shell.foldersSection.value != null) {
                  shell.setFoldersSection(null);
                  return;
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
    if (EnvScope.of(context).navPlacement == NavPlacement.rail ||
        context.reducePlatformMotion) {
      controller.index = index;
    } else {
      controller.animateTo(index);
    }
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

class HomeDetailScope extends InheritedWidget {
  const HomeDetailScope._({
    required _HomeContentState owner,
    required this.destination,
    required this.selectedKey,
    required this.detailOnly,
    required this.reserveListActions,
    required super.child,
  }) : _owner = owner;

  final _HomeContentState _owner;
  final Object? selectedKey;
  final HomeTab? destination;
  final bool detailOnly;
  final bool reserveListActions;

  static HomeDetailScope? forTab(BuildContext context, HomeTab tab) {
    final scope = context.getInheritedWidgetOfExactType<HomeDetailScope>();
    return scope?.destination == tab ? scope : null;
  }

  static bool isSelected(BuildContext context, HomeTab tab, Object itemKey) {
    final scope = context.dependOnInheritedWidgetOfExactType<HomeDetailScope>();
    return scope != null &&
        scope.destination == tab &&
        scope.selectedKey == itemKey;
  }

  Future<T?> show<T>(Widget child, {required Object itemKey}) =>
      _owner._showDetail<T>(child, itemKey: itemKey);

  void selectChat(String chatId) =>
      _owner._selectDetailChat(destination, chatId);

  @override
  bool updateShouldNotify(HomeDetailScope oldWidget) =>
      detailOnly != oldWidget.detailOnly ||
      reserveListActions != oldWidget.reserveListActions ||
      destination != oldWidget.destination ||
      selectedKey != oldWidget.selectedKey ||
      _owner != oldWidget._owner;
}

class HomeDetailHeader extends StatelessWidget {
  const HomeDetailHeader({super.key, required this.label, this.busy = false});

  final String label;

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final onlyDetail = context
        .dependOnInheritedWidgetOfExactType<HomeDetailScope>()!
        .detailOnly;
    final tooltip = onlyDetail
        ? context.l10n.commonBack
        : MaterialLocalizations.of(context).closeButtonTooltip;
    final dismiss = AxiIconButton.ghost(
      iconData: onlyDetail ? LucideIcons.arrowLeft : LucideIcons.x,
      tooltip: tooltip,
      semanticLabel: tooltip,
      onPressed: busy ? null : () => Navigator.of(context).maybePop(),
    );
    final title = AxiSelectionArea(
      child: Text(label, style: context.pageTitleTextStyle),
    );
    return AxiAppBar(
      showTitle: false,
      leading: onlyDetail
          ? Row(
              spacing: context.spacing.s,
              children: [
                dismiss,
                Flexible(child: title),
              ],
            )
          : title,
      trailing: onlyDetail ? null : dismiss,
    );
  }
}

class _HomeContent extends StatefulWidget {
  const _HomeContent({
    required this.chatBackController,
    required this.storageManager,
    required this.shortcutFocusNode,
    required this.bottomNavIndex,
    required this.homeBranchActive,
    required this.calendarCanHandleBack,
    required this.calendarBottomDragSession,
    required this.tabs,
  });

  final ChatBackController chatBackController;
  final CalendarStorageManager storageManager;
  final FocusNode shortcutFocusNode;
  final ValueListenable<int>? bottomNavIndex;
  final bool homeBranchActive;
  final ValueNotifier<bool> calendarCanHandleBack;
  final ValueNotifier<CalendarBottomDragSession?>? calendarBottomDragSession;
  final List<HomeTabEntry> tabs;

  @override
  State<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<_HomeContent> {
  var _detailNavigator = GlobalKey<NavigatorState>();
  Route<dynamic>? _detail;

  void _selectDetailChat(HomeTab? tab, String? chatId) {
    if (mounted) {
      _HomeShellScope.maybeOf(context)?.selectDetailChat(tab, chatId);
    }
  }

  Future<T?> _showDetail<T>(Widget content, {required Object itemKey}) async {
    final navigator = _detailNavigator.currentState;
    if (navigator == null) return null;
    final route = PageRouteBuilder<T>(
      settings: RouteSettings(arguments: itemKey),
      transitionDuration: Duration.zero,
      reverseTransitionDuration: baseAnimationDuration,
      pageBuilder: (_, _, _) => content,
    );
    final previous = _detail;
    setState(() => _detail = route);
    if (previous != null && previous.isActive) navigator.removeRoute(previous);
    try {
      return await navigator.push<T>(route);
    } finally {
      if (mounted && identical(_detail, route)) {
        setState(() {
          _detail = null;
          _detailNavigator = GlobalKey<NavigatorState>();
        });
      }
    }
  }

  Future<bool> _dismissDetail() async {
    final navigator = _detailNavigator.currentState;
    if (navigator == null || !navigator.canPop()) return false;
    return navigator.maybePop();
  }

  void _clearDetail() {
    final route = _detail;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
    if (route != null) setState(() => _detail = null);
  }

  final _scrollStorage = PageStorageBucket();
  final _chatPaneKey = GlobalKey(debugLabel: 'home_chat_pane');
  final _draftSearchKey = GlobalKey<_HomeSearchPanelState>();
  final GlobalKey<_NexusState> _nexusKey = GlobalKey<_NexusState>(
    debugLabel: 'home_nexus',
  );
  ChatBackController get _chatBackController => widget.chatBackController;

  CalendarStorageManager get storageManager => widget.storageManager;
  FocusNode get shortcutFocusNode => widget.shortcutFocusNode;
  ValueListenable<int>? get bottomNavIndex => widget.bottomNavIndex;
  bool get homeBranchActive => widget.homeBranchActive;
  ValueNotifier<bool> get calendarCanHandleBack => widget.calendarCanHandleBack;
  ValueNotifier<CalendarBottomDragSession?>? get calendarBottomDragSession =>
      widget.calendarBottomDragSession;
  List<HomeTabEntry> get tabs => widget.tabs;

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
    final hasCalendarBloc = storageManager.isAuthStorageReady;
    final openJid = context.select<ChatsCubit, String?>(
      (cubit) => cubit.state.openJid,
    );
    final chatItems = context.select<ChatsCubit, List<m.Chat>>(
      (cubit) => cubit.state.items ?? const <m.Chat>[],
    );
    final destination = context.select<HomeBloc, HomeTab?>(
      (bloc) => bloc.state.activeTab,
    );
    final split = navPlacement == NavPlacement.rail;
    final primaryMinWidth = split
        ? _minimumListWidth(
            context,
            tabs.where((tab) => tab.id == destination).firstOrNull,
            statusInHeader:
                _HomeRailLayout.maybeOf(context)?.showsStatus != true,
          )
        : null;
    final shell = _HomeShellScope.maybeOf(context);
    final detailChat = shell?.detailChat;
    if (tabs.isEmpty) {
      return Scaffold(body: Center(child: Text(l10n.homeNoModules)));
    }
    return ValueListenableBuilder<FolderHomeSection?>(
      valueListenable:
          shell?.foldersSection ?? const AlwaysStoppedAnimation(null),
      builder: (context, selection, _) {
        final folder = destination == HomeTab.folders ? selection : null;
        final hasDetail = _detail != null || (split && folder != null);
        final pane = resolveHomeSecondaryPane(
          principalJid: context.select<ProfileCubit, String>(
            (bloc) => bloc.state.jid,
          ),
          destination: destination,
          selectedChatId:
              detailChat?.tab == destination &&
                  (destination != HomeTab.folders || folder != null)
              ? detailChat?.chatId
              : null,
          openChatId:
              destination == HomeTab.chats && detailChat?.chatId == openJid
              ? null
              : openJid,
          navPlacement: hasDetail ? NavPlacement.rail : navPlacement,
          items: chatItems,
        );
        final badgeCounts =
            _HomeShellScope.maybeOf(context)?.badgeCounts ??
            const HomeResolvedBadgeCounts();

        final Widget mainContent = ChatReadingEntryScope(
          child: KeyboardPopScope(
            child: BlocSelector<ChatsCubit, ChatsState, ChatRouteIndex>(
              selector: (state) => state.openChatRoute,
              builder: (_, chatRoute) => ListenableBuilder(
                listenable: Listenable.merge([
                  bottomNavIndex,
                  router?.routerDelegate,
                ]),
                builder: (_, _) {
                  final bottomDestination =
                      HomeDestination.values[_normalizeBottomNavIndex(
                        bottomNavIndex?.value ?? 0,
                      )];
                  return _HomeDestinationContent(
                    destination: bottomDestination,
                    navPlacement: navPlacement,
                    homeBranchActive: homeBranchActive,
                    hasCalendarBloc: hasCalendarBloc,
                    calendarCanHandleBack: calendarCanHandleBack,
                    calendarBottomDragSession: calendarBottomDragSession,
                    draftSearchKey: _draftSearchKey,
                    draftsTab: tabs.singleWhere(
                      (tab) => tab.id == HomeTab.drafts,
                    ),
                    chat: _HomeChatLayout(
                      owner: this,
                      activeTab: destination,
                      navPlacement: navPlacement,
                      primaryMinWidth: primaryMinWidth,
                      pane: pane,
                      folder: folder,
                      detail: _detail,
                      hasDetail: hasDetail,
                      openChatId: openJid,
                      chatRoute: chatRoute,
                      backController: _chatBackController,
                      tabs: tabs,
                      badgeCounts: badgeCounts,
                      homeActive:
                          homeBranchActive &&
                          bottomDestination == HomeDestination.home &&
                          (router == null ||
                              router
                                      .routerDelegate
                                      .currentConfiguration
                                      .lastOrNull
                                      ?.route
                                      .path ==
                                  HomeRoute.path),
                    ),
                  );
                },
              ),
            ),
          ),
        );

        final calendarAwareContent = hasCalendarBloc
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
              child: AccountWelcomeGate(child: calendarAwareContent),
            ),
          ),
        );
        return BlocListener<ChatsCubit, ChatsState>(
          listenWhen: (previous, current) =>
              previous.openJid != current.openJid ||
              (previous.openChatRoute.isCalendar &&
                  !current.openChatRoute.isCalendar),
          listener: (_, state) {
            _chatBackController.clearCalendarBackOwner();
            if (state.openJid == null ||
                (!split && _detail == null && destination != HomeTab.folders)) {
              _selectDetailChat(
                context.read<HomeBloc>().state.activeTab,
                state.openJid,
              );
            }
          },
          child: BlocListener<HomeBloc, HomeState>(
            listenWhen: (previous, current) =>
                previous.activeTab != current.activeTab,
            listener: (_, _) => _clearDetail(),
            child: _HomeExitPopGuard(
              visibleChat: pane.syncWithOpenChatRoute,
              detailNavigator: _detailNavigator,
              onChatBack: _requestChatBack,
              calendarCanHandleBack: calendarCanHandleBack,
              chatCalendarBackChatId: _chatBackController.calendarBackChatId,
              child: _HomeActionLayer(
                hasCalendarBloc: hasCalendarBloc,
                shortcutFocusNode: shortcutFocusNode,
                onToggleSearch: () {
                  if (bottomNavIndex?.value == HomeDestination.drafts.index) {
                    _draftSearchKey.currentState?.toggleSearchWithFocus();
                  } else {
                    _nexusKey.currentState?.toggleSearchWithFocus();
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

class _HomeDestinationContent extends StatelessWidget {
  const _HomeDestinationContent({
    required this.destination,
    required this.navPlacement,
    required this.homeBranchActive,
    required this.hasCalendarBloc,
    required this.calendarCanHandleBack,
    required this.calendarBottomDragSession,
    required this.draftSearchKey,
    required this.draftsTab,
    required this.chat,
  });

  final HomeDestination destination;
  final NavPlacement navPlacement;
  final bool homeBranchActive;
  final bool hasCalendarBloc;
  final ValueNotifier<bool> calendarCanHandleBack;
  final ValueNotifier<CalendarBottomDragSession?>? calendarBottomDragSession;
  final Key draftSearchKey;
  final HomeTabEntry draftsTab;
  final Widget chat;

  @override
  Widget build(BuildContext context) {
    final openCalendar = hasCalendarBloc && destination.isCalendar;
    final animate = navPlacement == NavPlacement.bottom && homeBranchActive;
    return SafeArea(
      top: false,
      bottom: navPlacement != NavPlacement.bottom,
      child: AxiDirectionalIndexedStack(
        index: destination == HomeDestination.drafts
            ? 1
            : openCalendar
            ? 2
            : 0,
        duration: navPlacement == NavPlacement.bottom
            ? baseAnimationDuration
            : Duration.zero,
        animationEnabled: animate,
        children: [
          chat,
          DraftsDestination(
            searchKey: draftSearchKey,
            tab: draftsTab,
            active: homeBranchActive && destination == HomeDestination.drafts,
            navPlacement: navPlacement,
          ),
          if (hasCalendarBloc)
            _HomeCalendarLayout(
              calendarTabIndex: destination.calendarTab,
              animateMobileTabChanges: animate,
              surfacePopEnabled: openCalendar,
              homeBranchActive: homeBranchActive,
              calendarCanHandleBack: calendarCanHandleBack,
              calendarBottomDragSession: calendarBottomDragSession,
            )
          else
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _HomeChatLayout extends StatelessWidget {
  const _HomeChatLayout({
    required this.owner,
    required this.activeTab,
    required this.navPlacement,
    required this.primaryMinWidth,
    required this.pane,
    required this.folder,
    required this.detail,
    required this.hasDetail,
    required this.openChatId,
    required this.chatRoute,
    required this.backController,
    required this.tabs,
    required this.badgeCounts,
    required this.homeActive,
  });

  final _HomeContentState owner;
  final HomeTab? activeTab;
  final NavPlacement navPlacement;
  final double? primaryMinWidth;
  final HomeSecondaryPane pane;
  final FolderHomeSection? folder;
  final Route<dynamic>? detail;
  final bool hasDetail;
  final String? openChatId;
  final ChatRouteIndex chatRoute;
  final ChatBackController backController;
  final List<HomeTabEntry> tabs;
  final HomeResolvedBadgeCounts badgeCounts;
  final bool homeActive;

  @override
  Widget build(BuildContext context) {
    final primaryMinWidth = this.primaryMinWidth;
    final split = navPlacement == NavPlacement.rail;
    final showChatCalendar = pane.syncWithOpenChatRoute && chatRoute.isCalendar;
    return LayoutBuilder(
      builder: (context, constraints) {
        return HomeDetailScope._(
          owner: owner,
          reserveListActions:
              primaryMinWidth != null && constraints.maxWidth < primaryMinWidth,
          detailOnly:
              primaryMinWidth == null ||
              constraints.maxWidth <
                  primaryMinWidth + context.sizing.desktopSecondaryPaneMinWidth,
          selectedKey: pane.hasChatPane
              ? pane.chatId
              : detail?.settings.arguments,
          destination: (split || hasDetail) && homeActive ? activeTab : null,
          child: _HomeSplitAdaptiveLayout(
            primaryMinWidth: primaryMinWidth,
            showSecondary: pane.hasChatPane || hasDetail,
            retainDetailOnClose: hasDetail && !pane.hasChatPane,
            showPrimary: !showChatCalendar,
            onCompactSecondaryDismiss: detail != null && !pane.hasChatPane
                ? owner._dismissDetail
                : chatRoute.isDismissibleSubroute
                ? null
                : owner._requestChatBack,
            secondaryPaneIdentity: pane.hasChatPane
                ? pane.scopeKey
                : folder ?? detail,
            primaryChild: Nexus(
              key: owner._nexusKey,
              badgeCounts: badgeCounts.tabs,
              tabs: tabs.where((tab) => tab.isMessagingTab).toList(),
              active: homeActive,
              navPlacement: navPlacement,
              showNavigationRail: false,
            ),
            secondaryChild: Stack(
              fit: StackFit.expand,
              children: [
                Offstage(
                  offstage: (split || hasDetail) && !pane.hasChatPane,
                  child: TickerMode(
                    enabled: homeActive && pane.hasChatPane,
                    child: ExcludeFocus(
                      excluding: !homeActive || !pane.hasChatPane,
                      child: _HomeSecondaryChatPane(
                        key: owner._chatPaneKey,
                        openChatId: openChatId,
                        pane: pane,
                        homeActive: homeActive,
                        showChatCalendar: showChatCalendar,
                        backController: backController,
                      ),
                    ),
                  ),
                ),
                if (split && folder != null)
                  AxiPaneSlot(
                    visible: !pane.hasChatPane,
                    active: homeActive && !pane.hasChatPane,
                    child: const _FolderNavigation(),
                  )
                else if (split || detail != null)
                  AxiPaneSlot(
                    visible: detail != null && !pane.hasChatPane,
                    active: homeActive && detail != null && !pane.hasChatPane,
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape):
                            owner._dismissDetail,
                      },
                      child: Navigator(
                        key: owner._detailNavigator,
                        onGenerateRoute: (_) => MaterialPageRoute<void>(
                          requestFocus: false,
                          builder: (_) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HomeCalendarLayout extends StatelessWidget {
  const _HomeCalendarLayout({
    required this.calendarTabIndex,
    required this.animateMobileTabChanges,
    required this.surfacePopEnabled,
    required this.homeBranchActive,
    required this.calendarCanHandleBack,
    required this.calendarBottomDragSession,
  });

  final int? calendarTabIndex;
  final bool animateMobileTabChanges;
  final bool surfacePopEnabled;
  final bool homeBranchActive;
  final ValueNotifier<bool> calendarCanHandleBack;
  final ValueNotifier<CalendarBottomDragSession?>? calendarBottomDragSession;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: .stretch,
    children: [
      Expanded(
        child: NotificationListener<NavigationNotification>(
          onNotification: (notification) {
            if (calendarCanHandleBack.value != notification.canHandlePop) {
              calendarCanHandleBack.value = notification.canHandlePop;
            }
            return false;
          },
          child: BlocSelector<MeetingBloc, MeetingState, bool>(
            selector: (state) => state.canCreateMeeting,
            builder: (context, canCreateMeeting) => CalendarWidget(
              active: homeBranchActive && surfacePopEnabled,
              mobileTabIndex: calendarTabIndex,
              animateMobileTabChanges: animateMobileTabChanges,
              mobileTabChangeDuration: baseAnimationDuration,
              surfacePopEnabled: surfacePopEnabled,
              meetingSchedulingEnabled: canCreateMeeting,
              onMobileTabIndexChanged: (tabIndex) {
                final safeTab = tabIndex.clamp(0, 1).toInt();
                _HomeShellScope.maybeOf(context)?.setBottomNavIndex(
                  HomeDestination.forCalendarTab(safeTab).index,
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

class _HomeSplitAdaptiveLayout extends StatefulWidget {
  const _HomeSplitAdaptiveLayout({
    required this.primaryMinWidth,
    required this.showSecondary,
    required this.primaryChild,
    required this.secondaryChild,
    required this.showPrimary,
    required this.onCompactSecondaryDismiss,
    required this.secondaryPaneIdentity,
    required this.retainDetailOnClose,
  });

  final Widget primaryChild;
  final Widget secondaryChild;
  final bool showPrimary;
  final bool showSecondary;
  final double? primaryMinWidth;
  final FutureOr<bool> Function()? onCompactSecondaryDismiss;
  final Object? secondaryPaneIdentity;
  final bool retainDetailOnClose;

  @override
  State<_HomeSplitAdaptiveLayout> createState() =>
      _HomeSplitAdaptiveLayoutState();
}

class _HomeSplitAdaptiveLayoutState extends State<_HomeSplitAdaptiveLayout> {
  double? _primaryPaneFraction;

  void _resizePrimaryPane(double fraction) {
    setState(() => _primaryPaneFraction = fraction);
  }

  Future<void> _persistPrimaryPaneFraction() async {
    final fraction = _primaryPaneFraction;
    if (fraction == null) return;
    await context.read<SettingsCubit>().updateDesktopPrimaryPaneFraction(
      fraction,
    );
  }

  @override
  Widget build(BuildContext context) {
    final savedFraction = context.select<SettingsCubit, double>(
      (cubit) => cubit.state.desktopPrimaryPaneFraction,
    );
    return AxiAdaptiveLayout(
      key: ValueKey(EnvScope.of(context).navPlacement),
      invertPriority: true,
      showPrimary: widget.showPrimary,
      showSecondary: widget.showSecondary,
      retainCompactSecondaryOnClose: widget.retainDetailOnClose,
      centerSecondary: false,
      centerPrimary: false,
      primaryMinWidth: widget.primaryMinWidth,
      primaryFraction: _primaryPaneFraction ?? savedFraction,
      onPrimaryFractionChanged: _resizePrimaryPane,
      onPrimaryFractionChangeEnd: _persistPrimaryPaneFraction,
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
    required this.openChatId,
    required this.pane,
    required this.homeActive,
    required this.showChatCalendar,
    required this.backController,
  });

  final String? openChatId;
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
    } else if (!widget.homeActive && widget.openChatId == null) {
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
              backController: null,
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
  final ChatBackController? backController;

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
          backController: backController,
        ),
      ),
    );
  }
}

class AuthenticatedActionLayer extends StatelessWidget {
  const AuthenticatedActionLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ComposeWindowCubit()),
        if (DesktopCommand.actionsMenuEnabled)
          BlocProvider(
            create: (_) => AccessibilityActionBloc(
              chatsService: locate<XmppService>(),
              messageService: locate<XmppService>(),
              rosterService: locate<XmppService>() as RosterService,
            ),
          ),
      ],
      child: ComposeSourceScope(
        child: Builder(
          builder: (context) {
            return Shortcuts(
              shortcuts: DesktopShortcuts.bindings(context, const {
                if (DesktopCommand.actionsMenuEnabled)
                  DesktopCommand.actions: OpenFindActionIntent(),
                DesktopCommand.compose: ComposeIntent(),
              }),
              child: Actions(
                actions: {
                  ComposeIntent: CallbackAction<ComposeIntent>(
                    onInvoke: (_) {
                      openComposeDraft(context);
                      return null;
                    },
                  ),
                  if (DesktopCommand.actionsMenuEnabled)
                    OpenFindActionIntent: CallbackAction<OpenFindActionIntent>(
                      onInvoke: (_) {
                        context.read<AccessibilityActionBloc>().add(
                          const AccessibilityMenuOpened(),
                        );
                        return null;
                      },
                    ),
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    Material(
                      type: MaterialType.transparency,
                      child: ComposeWindowOverlay(
                        key: ComposeWindowOverlay.hostKey,
                      ),
                    ),
                    if (DesktopCommand.actionsMenuEnabled)
                      const AccessibilityActionMenu(),
                  ],
                ),
              ),
            );
          },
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
    return Shortcuts(
      shortcuts: DesktopShortcuts.bindings(context, {
        DesktopCommand.search: const ToggleSearchIntent(),
        if (EnvScope.of(context).supportsDesktopShortcuts && hasCalendarBloc)
          DesktopCommand.calendar: const ToggleCalendarIntent(),
      }),
      child: Actions(
        actions: {
          if (EnvScope.of(context).commandSurface == CommandSurface.sheet)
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
              final currentIndex = (scope?.bottomNavIndex.value ?? 0)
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
        },
        child: Focus(
          focusNode: shortcutFocusNode,
          autofocus: true,
          child: child,
        ),
      ),
    );
  }
}
