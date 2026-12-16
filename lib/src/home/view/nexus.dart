// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

enum _HomeDemoPhase { idle, triggered }

class Nexus extends StatefulWidget {
  const Nexus({
    super.key,
    required this.badgeCounts,
    required this.tabs,
    required this.navPlacement,
    this.showNavigationRail = true,
    this.navRailCollapsed = false,
    this.onToggleNavRail,
    this.active = true,
  });

  final Map<HomeTab, int> badgeCounts;
  final List<HomeTabEntry> tabs;
  final NavPlacement navPlacement;
  final bool showNavigationRail;
  final bool navRailCollapsed;
  final VoidCallback? onToggleNavRail;
  final bool active;

  @override
  State<Nexus> createState() => _NexusState();
}

class _NexusState extends State<Nexus> {
  TabController? _tabController;
  final GlobalKey<_HomeSearchPanelState> _searchPanelKey =
      GlobalKey<_HomeSearchPanelState>();
  _HomeDemoPhase _demoPhase = _HomeDemoPhase.idle;

  void toggleSearchWithFocus() =>
      _searchPanelKey.currentState?.toggleSearchWithFocus();

  void _triggerDemoInteractivePhase() {
    if (_demoPhase != _HomeDemoPhase.idle) return;
    setState(() => _demoPhase = _HomeDemoPhase.triggered);
    final locate = context.read;
    locate<ChatsCubit>().startDemoInteractivePhase();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.of(context);
    if (controller != _tabController) {
      _tabController?.removeListener(_handleTabChanged);
      _tabController = controller;
      _tabController?.addListener(_handleTabChanged);
      _notifyTabIndex(controller.index);
    }
  }

  void _handleTabChanged() {
    final controller = _tabController;
    if (controller == null) return;
    _notifyTabIndex(controller.index);
  }

  void _notifyTabIndex(int index) {
    if (!widget.active) return;
    if (index < 0 || index >= widget.tabs.length) return;
    final locate = context.read;
    final targetTab = widget.tabs[index].id;
    final homeBloc = locate<HomeBloc>();
    if (homeBloc.state.activeTab != targetTab) {
      homeBloc.add(HomeActiveTabChanged(targetTab));
    }
    _HomeShellScope.maybeOf(context)?.setHomeTabIndex(index);
  }

  @override
  void didUpdateWidget(covariant Nexus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      final controller = _tabController;
      if (controller != null) _notifyTabIndex(controller.index);
    }
  }

  @override
  void dispose() {
    _tabController?.removeListener(_handleTabChanged);
    super.dispose();
  }

  void _handleDemoResetRevisionChanged() {
    if (!kEnableDemoChats || _demoPhase == _HomeDemoPhase.idle) return;
    setState(() => _demoPhase = _HomeDemoPhase.idle);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChatsCubit, ChatsState>(
      listenWhen: (previous, current) =>
          previous.demoResetRevision != current.demoResetRevision,
      listener: (_, _) => _handleDemoResetRevisionChanged(),
      child: BlocBuilder<HomeBloc, HomeState>(
        builder: (context, searchState) {
          return BlocBuilder<ChatsCubit, ChatsState>(
            builder: (context, chatsState) {
              return AxiRouteVisibility(
                current:
                    widget.active && AxiRouteVisibility.isCurrentOf(context),
                child: _NexusScaffold(
                  searchPanelKey: _searchPanelKey,
                  active: widget.active,
                  badgeCounts: widget.badgeCounts,
                  tabs: widget.tabs,
                  navPlacement: widget.navPlacement,
                  showNavigationRail: widget.showNavigationRail,
                  navRailCollapsed: widget.navRailCollapsed,
                  onToggleNavRail: widget.onToggleNavRail,
                  selectedIndex: _tabController?.index ?? 0,
                  onDestinationSelected: _handleRailSelection,
                  searchState: searchState,
                  chatsState: chatsState,
                  demoPhase: _demoPhase,
                  onTriggerDemoInteractivePhase: _triggerDemoInteractivePhase,
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _handleRailSelection(int index) {
    final controller = _tabController;
    if (controller == null || index == controller.index) return;
    if (index < 0 || index >= widget.tabs.length) return;
    controller.index = index;
  }
}

class _NexusScaffold extends StatelessWidget {
  const _NexusScaffold({
    required this.searchPanelKey,
    required this.active,
    required this.badgeCounts,
    required this.tabs,
    required this.navPlacement,
    required this.showNavigationRail,
    required this.navRailCollapsed,
    required this.onToggleNavRail,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.searchState,
    required this.chatsState,
    required this.demoPhase,
    required this.onTriggerDemoInteractivePhase,
  });

  final GlobalKey<_HomeSearchPanelState> searchPanelKey;
  final bool active;
  final Map<HomeTab, int> badgeCounts;
  final List<HomeTabEntry> tabs;
  final NavPlacement navPlacement;
  final bool showNavigationRail;
  final bool navRailCollapsed;
  final VoidCallback? onToggleNavRail;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final HomeState searchState;
  final ChatsState chatsState;
  final _HomeDemoPhase demoPhase;
  final VoidCallback onTriggerDemoInteractivePhase;

  @override
  Widget build(BuildContext context) {
    final showToast = ShadToaster.maybeOf(context)?.show;
    final chatItems = chatsState.items ?? const <m.Chat>[];
    final selectedChats = chatsState.selectedJids.isEmpty
        ? const <m.Chat>[]
        : chatItems
              .where((chat) => chatsState.selectedJids.contains(chat.chatId))
              .toList();
    final controller = DefaultTabController.of(context);
    final header = ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        _HomeShellScope.maybeOf(context)?.foldersSection,
      ]),
      builder: (context, _) => _NexusHeader(
        tabs: tabs,
        destination: navPlacement == NavPlacement.rail
            ? tabs[controller.index]
            : null,
        searchState: searchState,
        navPlacement: navPlacement,
        demoPhase: demoPhase,
        onTriggerDemoInteractivePhase: onTriggerDemoInteractivePhase,
      ),
    );
    final tabViews = _NexusTabViews(
      tabs: tabs,
      navPlacement: navPlacement,
      selectedChats: selectedChats,
      showToast: showToast,
    );
    final topTabs = _NexusTopTabs(
      navPlacement: navPlacement,
      tabs: tabs,
      selectedChats: selectedChats,
      badgeCounts: badgeCounts,
    );
    final bottomArea = _NexusBottomArea(selectedChats: selectedChats);
    final column = Column(
      children: [
        FocusRegion(
          role: FocusRegionRole.navigation,
          label: context.l10n.focusRegionNavigation,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, topTabs],
          ),
        ),
        Expanded(
          child: FocusRegion(
            role: FocusRegionRole.collection,
            label: context.l10n.focusRegionList,
            child: Column(
              children: [
                _HomeSearchPanel(
                  key: searchPanelKey,
                  tabs: tabs,
                  active: active,
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: controller,
                    builder: (context, child) => _HomeListArea(
                      tab: tabs[controller.index].id,
                      child: child!,
                    ),
                    child: tabViews,
                  ),
                ),
                bottomArea,
              ],
            ),
          ),
        ),
      ],
    );

    if (navPlacement == NavPlacement.rail && showNavigationRail) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HomeNavigationRail(
            tabs: tabs,
            selectedIndex: selectedIndex,
            collapsed: navRailCollapsed,
            onDestinationSelected: onDestinationSelected,
            calendarAvailable: false,
            calendarActive: false,
            meetingsActive: false,
            onMeetingsSelected: () {},
            profileActive: false,
            onCalendarSelected: () {},
            badgeCounts: badgeCounts,
            onCollapsedChanged: onToggleNavRail == null
                ? null
                : (_) => onToggleNavRail!(),
          ),
          Expanded(child: column),
        ],
      );
    }

    return column;
  }
}

class DraftsDestination extends StatefulWidget {
  const DraftsDestination({
    super.key,
    this.searchKey,
    required this.tab,
    required this.active,
    required this.navPlacement,
  });
  final Key? searchKey;
  final HomeTabEntry tab;
  final bool active;
  final NavPlacement navPlacement;
  @override
  State<DraftsDestination> createState() => _DraftsDestinationState();
}

class _DraftsDestinationState extends State<DraftsDestination> {
  @override
  void initState() {
    super.initState();
    if (widget.active) {
      unawaited(context.read<DraftCubit>().refreshSavedDrafts());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _selectDrafts();
  }

  @override
  void didUpdateWidget(DraftsDestination oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _selectDrafts();
      unawaited(context.read<DraftCubit>().refreshSavedDrafts());
    }
  }

  void _selectDrafts() {
    if (widget.active &&
        context.read<HomeBloc>().state.activeTab != HomeTab.drafts) {
      context.read<HomeBloc>().add(const HomeActiveTabChanged(HomeTab.drafts));
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<HomeBloc, HomeState>(
    builder: (context, state) => Column(
      children: [
        _NexusHeader(
          tabs: [widget.tab],
          destination: widget.navPlacement == NavPlacement.rail
              ? widget.tab
              : null,
          searchState: state,
          navPlacement: widget.navPlacement,
          showAccountFilter: false,
        ),
        _HomeSearchPanel(
          key: widget.searchKey,
          tabs: [widget.tab],
          active: widget.active,
        ),
        Expanded(
          child: _HomeListArea(
            tab: widget.tab.id,
            child:
                widget.navPlacement == NavPlacement.rail ||
                    EnvScope.of(context).isDesktopPlatform
                ? _HomeListPane(tab: widget.tab)
                : Scaffold(
                    body: AxiPullToRefresh(
                      onRefresh: () =>
                          _refreshHomeList(context, HomeTab.drafts),
                      child: widget.tab.body,
                    ),
                    floatingActionButton: widget.tab.fab,
                  ),
          ),
        ),
      ],
    ),
  );
}

double _homeListInset(BuildContext context, HomeTab? tab, double width) {
  if (!const {
        HomeTab.contacts,
        HomeTab.drafts,
        HomeTab.spam,
        HomeTab.unknownSenders,
      }.contains(tab) ||
      !EnvScope.of(context).isDesktopPlatform) {
    return 0;
  }
  final sizing = context.sizing;
  final limit = sizing.desktopPrimaryPaneMinWidth + sizing.desktopListMaxWidth;
  return math.max(0, (width - limit) / 2);
}

class _HomeListArea extends StatelessWidget {
  const _HomeListArea({required this.tab, required this.child});

  final HomeTab? tab;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: _homeListInset(context, tab, constraints.maxWidth),
      ),
      child: child,
    ),
  );
}

class _NexusHeader extends StatefulWidget {
  const _NexusHeader({
    required this.tabs,
    required this.searchState,
    required this.navPlacement,
    required this.destination,
    this.showAccountFilter = true,
    this.demoPhase = _HomeDemoPhase.idle,
    this.onTriggerDemoInteractivePhase,
  });

  final List<HomeTabEntry> tabs;
  final HomeState searchState;
  final NavPlacement navPlacement;
  final HomeTabEntry? destination;
  final bool showAccountFilter;
  final _HomeDemoPhase demoPhase;
  final VoidCallback? onTriggerDemoInteractivePhase;

  @override
  State<_NexusHeader> createState() => _NexusHeaderState();
}

class _NexusHeaderState extends State<_NexusHeader> {
  final _refreshing = <HomeTab>{};

  Future<void> _refresh(HomeTab tab) async {
    if (!_refreshing.add(tab)) return;
    setState(() {});
    try {
      await _refreshHomeList(context, tab);
    } finally {
      if (mounted) setState(() => _refreshing.remove(tab));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab =
        widget.destination?.id ??
        (widget.tabs.length == 1
            ? widget.tabs.single.id
            : widget.searchState.activeTab);
    return _NexusHeaderBody(
      destination: widget.destination,
      showAccountFilter: widget.showAccountFilter,
      headerActions: _createNexusHeaderActions(
        context,
        refreshing: _refreshing.contains(tab),
        refresh: tab == null || !_hasListRefresh(tab)
            ? null
            : () => _refresh(tab),
        tabs: widget.tabs,
        searchState: widget.searchState,
        navPlacement: widget.navPlacement,
        demoPhase: widget.demoPhase,
        onTriggerDemoInteractivePhase: widget.onTriggerDemoInteractivePhase,
      ),
    );
  }
}

List<AppBarActionItem> _createNexusHeaderActions(
  BuildContext context, {
  required bool refreshing,
  required VoidCallback? refresh,
  required List<HomeTabEntry> tabs,
  required HomeState searchState,
  required NavPlacement navPlacement,
  required _HomeDemoPhase demoPhase,
  required VoidCallback? onTriggerDemoInteractivePhase,
}) {
  final l10n = context.l10n;
  final locate = context.read;
  final shortcut = findActionShortcut(EnvScope.of(context).platform);
  final shortcutText = shortcutLabel(context, shortcut);
  final searchPresentation = _resolveHomeSearchPresentation(
    context,
    tabs: tabs,
    activeTab: searchState.activeTab,
  );
  return <AppBarActionItem>[
    if (onTriggerDemoInteractivePhase != null &&
        kEnableDemoChats &&
        demoPhase == _HomeDemoPhase.idle)
      AppBarActionItem(
        key: 'demo-start',
        label: l10n.commonStart,
        iconData: LucideIcons.play,
        onPressed: onTriggerDemoInteractivePhase,
      ),
    if (navPlacement != NavPlacement.rail)
      AppBarActionItem(
        key: 'accessibility-actions',
        label: l10n.accessibilityActionsLabel,
        iconData: LucideIcons.lifeBuoy,
        tooltip: l10n.accessibilityActionsShortcutTooltip(shortcutText),
        onPressed: () => locate<AccessibilityActionBloc>().add(
          const AccessibilityMenuOpened(),
        ),
      ),
    if ((EnvScope.of(context).isDesktopPlatform ||
            navPlacement == NavPlacement.rail) &&
        refresh != null)
      AppBarActionItem(
        key: 'refresh',
        label: l10n.commonRefresh,
        iconData: LucideIcons.refreshCw,
        loading: refreshing,
        onPressed: refreshing ? null : refresh,
      ),
    AppBarActionItem(
      key: 'search',
      enabled: searchPresentation.available || searchState.active,
      label: searchState.active ? l10n.chatSearchClose : l10n.commonSearch,
      iconData: LucideIcons.search,
      onPressed: EnvScope.of(context).isDesktopPlatform
          ? () => Actions.invoke(context, const ToggleSearchIntent())
          : () => locate<HomeBloc>().add(const HomeSearchToggled()),
    ),
  ];
}

class _NexusHeaderBody extends StatelessWidget {
  const _NexusHeaderBody({
    required this.destination,
    required this.headerActions,
    required this.showAccountFilter,
  });

  final HomeTabEntry? destination;
  final List<AppBarActionItem> headerActions;
  final bool showAccountFilter;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tab = destination;
        final scaler = MediaQuery.textScalerOf(context);
        final titleWidth = tab == null
            ? 0.0
            : TextPainter.computeWidth(
                text: TextSpan(
                  text: tab.label,
                  style: context.pageTitleTextStyle,
                ),
                textDirection: Directionality.of(context),
                textScaler: scaler,
              ).ceilToDouble();
        final statusWidth = sizing.statusDotPulseExtent * 2 + spacing.m;
        final filterWidth = showAccountFilter
            ? sizing.iconButtonTapTarget + spacing.xs
            : 0.0;
        final inset =
            spacing.m + _homeListInset(context, tab?.id, constraints.maxWidth);
        final toolbarSpace =
            constraints.maxWidth -
            inset * 2 -
            spacing.s -
            statusWidth -
            filterWidth;
        final buttonSpace =
            toolbarSpace - (tab == null ? 0 : titleWidth + spacing.s);
        final controls = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showAccountFilter)
              Padding(
                padding: EdgeInsetsDirectional.only(end: spacing.xs),
                child: ChatsAccountFilterButton(locate: context.read),
              ),
            AppBarActions(
              actions: headerActions,
              spacing: spacing.xs,
              overflowBreakpoint: 0,
              availableWidth: buttonSpace.clamp(0.0, constraints.maxWidth),
            ),
          ],
        );
        if (tab == null) {
          return AxiAppBar(
            showTitle: false,
            leading: const _TransportStatusChips(),
            trailing: controls,
          );
        }
        final title = Semantics(
          header: true,
          child: Text(
            tab.label,
            style: context.pageTitleTextStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
        const status = _TransportStatusChips(showLabels: false);
        return AxiAppBar(
          showTitle: false,
          startInset: inset,
          endInset: inset,
          leading: buttonSpace < sizing.iconButtonTapTarget
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, status],
                )
              : Row(
                  spacing: spacing.s,
                  children: [
                    Expanded(child: title),
                    status,
                  ],
                ),
          trailing: controls,
        );
      },
    );
  }
}

class _TransportStatusChips extends StatelessWidget {
  const _TransportStatusChips({this.showLabels = true});

  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    final demoOffline =
        kEnableDemoChats &&
        context.select<ProfileCubit, String>(
              (stateOwner) => stateOwner.state.jid,
            ) ==
            kDemoSelfJid;
    return BlocBuilder<ConnectivityCubit, ConnectivityState>(
      builder: (context, connectivityState) {
        final connectionState = _xmppStateForHome(
          connectivityState,
          demoOffline: demoOffline,
        );
        final sessionEmailState = demoOffline
            ? const EmailSyncState.ready()
            : connectivityState.emailState;
        final emailEnabled = demoOffline
            ? true
            : connectivityState.emailEnabled;
        return LayoutBuilder(
          builder: (context, constraints) => ConnectionStatusIndicators(
            iconsOnly: !showLabels,
            showTransportLabels:
                showLabels &&
                EnvScope.of(context).isDesktopPlatform &&
                constraints.maxWidth >=
                    context.sizing.desktopPrimaryPaneMinWidth,
            xmppState: connectionState,
            emailState: sessionEmailState,
            emailEnabled: emailEnabled,
            networkUnavailable: connectivityState.isNetworkUnavailable,
          ),
        );
      },
    );
  }
}

class _HomeListPane extends StatelessWidget {
  const _HomeListPane({
    super.key,
    required this.tab,
    this.selectionActive = false,
  });

  final HomeTabEntry tab;
  final bool selectionActive;

  @override
  Widget build(BuildContext context) {
    final floatingActionButton = selectionActive ? null : tab.fab;
    final reserveActions =
        floatingActionButton != null &&
        context
                .dependOnInheritedWidgetOfExactType<HomeDetailScope>()
                ?.reserveListActions ==
            true;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      extendBodyBehindAppBar: true,
      body:
          !EnvScope.of(context).isDesktopPlatform &&
              _hasListRefresh(tab.id) &&
              tab.id != HomeTab.folders &&
              tab.id != HomeTab.drafts
          ? AxiPullToRefresh(
              onRefresh: () => _refreshHomeList(context, tab.id),
              child: tab.body,
            )
          : tab.body,
      bottomNavigationBar: tab.id == HomeTab.folders
          ? const _FoldersActions()
          : reserveActions
          ? Padding(
              padding: EdgeInsets.all(context.spacing.m),
              child: floatingActionButton,
            )
          : null,
      floatingActionButtonAnimator: context.reduceOrnamentalMotion
          ? FloatingActionButtonAnimator.noAnimation
          : const AxiFabAnimator(),
      floatingActionButton: floatingActionButton == null || reserveActions
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: context.spacing.xs),
              child: floatingActionButton,
            ),
    );
  }
}

class _NexusTabViews extends StatelessWidget {
  const _NexusTabViews({
    required this.tabs,
    required this.navPlacement,
    required this.selectedChats,
    required this.showToast,
  });

  final List<HomeTabEntry> tabs;
  final NavPlacement navPlacement;
  final List<m.Chat> selectedChats;
  final void Function(ShadToast)? showToast;

  @override
  Widget build(BuildContext context) {
    final toast = showToast;
    final controller = DefaultTabController.of(context);
    return MultiBlocListener(
      listeners: [
        BlocListener<ChatsCubit, ChatsState>(
          listenWhen: (previous, current) =>
              previous.contactRefreshFailure != current.contactRefreshFailure,
          listener: (context, state) {
            final home = context.read<HomeBloc>().state;
            if (home.activeTab == HomeTab.contacts &&
                home.stateFor(HomeTab.contacts).filterId ==
                    state.contactRefreshFailure?.filter &&
                AxiRouteVisibility.isInteractiveOf(context)) {
              FeedbackToast.showError(context, context.l10n.chatsRefreshFailed);
            }
          },
        ),
        BlocListener<RosterCubit, RosterState>(
          listenWhen: (previous, current) =>
              previous.actionState != current.actionState,
          listener: (context, state) {
            if (toast == null ||
                !tabs.any(
                  (tab) => tab.id == context.read<HomeBloc>().state.activeTab,
                )) {
              return;
            }
            final actionState = state.actionState;
            if (actionState is RosterActionFailure) {
              toast(
                FeedbackToast.error(
                  message: _rosterFailureToastMessage(context, actionState),
                ),
              );
            } else if (actionState is RosterActionSuccess) {
              toast(
                FeedbackToast.success(
                  message: _rosterSuccessToastMessage(context, actionState),
                ),
              );
            }
          },
        ),
      ],
      child: navPlacement == NavPlacement.rail
          ? ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final tab = tabs[controller.index];
                return _HomeListPane(
                  key: ValueKey(tab.id),
                  tab: tab,
                  selectionActive: selectedChats.isNotEmpty,
                );
              },
            )
          : TabBarView(
              physics:
                  navPlacement == NavPlacement.bottom ||
                      !defaultTargetPlatform.isMobile
                  ? const NeverScrollableScrollPhysics()
                  : null,
              children: [
                for (final tab in tabs)
                  _HomeListPane(
                    tab: tab,
                    selectionActive: selectedChats.isNotEmpty,
                  ),
              ],
            ),
    );
  }
}

class _NexusTopTabs extends StatelessWidget {
  const _NexusTopTabs({
    required this.navPlacement,
    required this.tabs,
    required this.selectedChats,
    required this.badgeCounts,
  });

  final NavPlacement navPlacement;
  final List<HomeTabEntry> tabs;
  final List<m.Chat> selectedChats;
  final Map<HomeTab, int> badgeCounts;

  @override
  Widget build(BuildContext context) {
    if (tabs.length == 1) return const SizedBox.shrink();
    if (navPlacement == NavPlacement.bottom && selectedChats.isEmpty) {
      final controller = DefaultTabController.maybeOf(context);
      if (controller == null) {
        return const SizedBox.shrink();
      }
      return AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return _NexusTabBar(
            tabs: tabs,
            badgeCounts: badgeCounts,
            selectedIndex: controller.index,
          );
        },
      );
    }
    return const SizedBox.shrink();
  }
}

class _NexusBottomArea extends StatelessWidget {
  const _NexusBottomArea({required this.selectedChats});

  final List<m.Chat> selectedChats;

  @override
  Widget build(BuildContext context) {
    if (selectedChats.isEmpty) {
      return const SizedBox.shrink();
    }
    return ChatSelectionActionBar(selectedChats: selectedChats);
  }
}

bool _hasListRefresh(HomeTab tab) =>
    tab != HomeTab.invites && tab != HomeTab.blocked;

Future<void> _refreshHomeList(BuildContext context, HomeTab tab) async {
  String? message;
  if (tab == HomeTab.drafts) {
    final result = await context.read<DraftCubit>().refreshDraftsFromServer();
    if (!context.mounted) return;
    message = switch (result) {
      DraftRefreshResult.refreshed => null,
      DraftRefreshResult.incomplete => context.l10n.draftRefreshIncomplete,
      DraftRefreshResult.unavailable => context.l10n.draftHistoryUnavailable,
      DraftRefreshResult.offline => context.l10n.connectivityStatusNotConnected,
      DraftRefreshResult.failed => context.l10n.chatsRefreshFailed,
    };
  } else if (tab == HomeTab.folders) {
    return context.refreshFolder(overview: true);
  } else {
    if (tab == HomeTab.contacts) {
      context.read<ContactsCubit>().refreshFailedDirectory();
    }
    final result = await context.read<ChatsCubit>().refreshList(
      filter: context.read<HomeBloc>().state.stateFor(tab).filterId,
      contacts: tab == HomeTab.contacts,
      spam: tab == HomeTab.spam,
    );
    if (!context.mounted || result != ChatListRefreshResult.failed) return;
    if (tab != HomeTab.contacts) message = context.l10n.chatsRefreshFailed;
  }
  if (message != null) FeedbackToast.showError(context, message);
}

ConnectionState _xmppStateForHome(
  ConnectivityState state, {
  required bool demoOffline,
}) {
  if (demoOffline) return ConnectionState.connected;
  return switch (state) {
    ConnectivityConnected() => ConnectionState.connected,
    ConnectivityConnecting() => ConnectionState.connecting,
    ConnectivityError() => ConnectionState.error,
    ConnectivityNotConnected() => ConnectionState.notConnected,
  };
}

String _rosterFailureToastMessage(
  BuildContext context,
  RosterActionFailure failure,
) {
  final l10n = context.l10n;
  return switch (failure.reason) {
    RosterFailureReason.invalidJid => l10n.jidInputInvalid,
    RosterFailureReason.addFailed ||
    RosterFailureReason.removeFailed ||
    RosterFailureReason.rejectFailed => l10n.authGenericError,
  };
}

String _rosterSuccessToastMessage(
  BuildContext context,
  RosterActionSuccess success,
) {
  final l10n = context.l10n;
  return l10n.commonDone;
}
