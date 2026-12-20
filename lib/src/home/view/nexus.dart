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
        builder: (_, searchState) {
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
      builder: (_, _) => _NexusHeader(
        tabs: tabs,
        actionTab: selectedChats.isEmpty ? tabs[controller.index] : null,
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
            crossAxisAlignment: .stretch,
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
                Expanded(child: _HomeListViewport(child: tabViews)),
                bottomArea,
              ],
            ),
          ),
        ),
      ],
    );

    if (navPlacement == NavPlacement.rail && showNavigationRail) {
      return _HomeRailLayout.resolve(
        context: context,
        rail: _HomeNavigationRail(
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
        child: column,
      );
    }

    return column;
  }
}

class DraftsDestination extends StatefulWidget {
  const DraftsDestination({
    super.key,
    required this.tab,
    required this.active,
    required this.navPlacement,
    this.searchKey,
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
          actionTab: widget.tab,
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
          child: _HomeListViewport(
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

double _homeListInset(BuildContext context, double width) =>
    EnvScope.of(context).isDesktopPlatform
    ? context.sizing.desktopColumnInset(width)
    : 0;

class _HomeListViewport extends StatelessWidget {
  const _HomeListViewport({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => AxiListInset(
      horizontal: _homeListInset(context, constraints.maxWidth),
      child: child,
    ),
  );
}

class _HomeListArea extends StatelessWidget {
  const _HomeListArea({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Padding(
      padding: .symmetric(
        horizontal: _homeListInset(context, constraints.maxWidth),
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
    required this.actionTab,
    this.showAccountFilter = true,
    this.demoPhase = _HomeDemoPhase.idle,
    this.onTriggerDemoInteractivePhase,
  });

  final List<HomeTabEntry> tabs;
  final HomeState searchState;
  final NavPlacement navPlacement;
  final HomeTabEntry? destination;
  final HomeTabEntry? actionTab;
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
      actionTab: EnvScope.of(context).isDesktopPlatform
          ? widget.actionTab
          : null,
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
    if (DesktopCommand.actionsMenuEnabled && navPlacement != NavPlacement.rail)
      AppBarActionItem(
        key: 'accessibility-actions',
        label: l10n.accessibilityActionsLabel,
        iconData: LucideIcons.lifeBuoy,
        tooltip: actionsTooltip(context),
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
    required this.actionTab,
    required this.headerActions,
    required this.showAccountFilter,
  });

  final HomeTabEntry? destination;
  final HomeTabEntry? actionTab;
  final List<AppBarActionItem> headerActions;
  final bool showAccountFilter;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final statusInRail = _HomeRailLayout.maybeOf(context)?.showsStatus == true;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tab = destination;
        final titleWidth = tab == null ? 0.0 : _titleWidth(context, tab);
        final statusWidth = statusInRail
            ? 0.0
            : ConnectionStatusIndicators.maxIconsWidth(context);
        final filterWidth = showAccountFilter
            ? _accountFilterWidth(context)
            : 0.0;
        final inset = spacing.m + _homeListInset(context, constraints.maxWidth);
        final toolbarSpace =
            constraints.maxWidth -
            inset * 2 -
            spacing.s -
            statusWidth -
            filterWidth;
        final buttonSpace =
            toolbarSpace -
            titleWidth -
            (tab == null || statusInRail ? 0 : spacing.s);
        final action = actionTab;
        final hasListActions =
            action != null &&
            (action.fab != null || action.id == HomeTab.folders);
        final groupFits =
            !hasListActions ||
            action.id == HomeTab.drafts ||
            buttonSpace >=
                _listActionWidth(context, action.id) +
                    spacing.s +
                    (sizing.iconButtonTapTarget + spacing.xs) *
                        headerActions.length;
        final controls = Row(
          mainAxisSize: .min,
          children: [
            if (showAccountFilter)
              Padding(
                padding: EdgeInsetsDirectional.only(end: spacing.xs),
                child: ChatsAccountFilterButton(locate: context.read),
              ),
            if (hasListActions)
              _DesktopListActions(
                key: ValueKey(action.id),
                tab: action,
                groupFits: groupFits,
                actions: headerActions,
                availableWidth: buttonSpace.clamp(0.0, constraints.maxWidth),
              )
            else
              AppBarActions(
                actions: headerActions,
                spacing: spacing.xs,
                overflowBreakpoint: 0,
                availableWidth: buttonSpace.clamp(0.0, constraints.maxWidth),
              ),
          ],
        );
        final Widget header;
        if (tab == null) {
          header = AxiAppBar(
            showTitle: false,
            leading: _TransportStatusChips(
              showLabels:
                  actionTab == null ||
                  constraints.maxWidth >= sizing.desktopPrimaryPaneMaxWidth,
            ),
            trailing: controls,
          );
        } else {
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
          header = AxiAppBar(
            showTitle: false,
            startInset: inset,
            endInset: inset,
            leading: statusInRail
                ? title
                : buttonSpace < sizing.iconButtonTapTarget
                ? Column(
                    mainAxisSize: .min,
                    crossAxisAlignment: .start,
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
        }
        if (!EnvScope.of(context).isDesktopPlatform) return header;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            if (!groupFits && action.id == HomeTab.chats)
              _ActiveChatFilters(inset: inset),
          ],
        );
      },
    );
  }
}

class _ActiveChatFilters extends StatelessWidget {
  const _ActiveChatFilters({required this.inset});

  final double inset;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filterId = context.select<HomeBloc, SearchFilterId?>(
      (bloc) => bloc.state.stateFor(HomeTab.chats).filterId,
    );
    final unreadOnly = context.select<ChatsCubit, bool>(
      (cubit) => cubit.state.unreadOnly,
    );
    final filter = ChatsFilterButton.selectedFilter(
      chatsSearchFilters(l10n),
      filterId,
    );
    if (filter.id == SearchFilterId.all && !unreadOnly) {
      return const SizedBox.shrink();
    }
    final labels = [
      if (filter.id != SearchFilterId.all) filter.label,
      if (unreadOnly) l10n.chatsUnreadOnly,
    ];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Row(
        spacing: context.spacing.s,
        children: [
          Expanded(
            child: Text(
              l10n.filterTooltip(labels.join(l10n.commonListSeparator)),
              style: context.textTheme.small,
            ),
          ),
          AxiButton.ghost(
            size: AxiButtonSize.toolbar,
            onPressed: () {
              if (unreadOnly) context.read<ChatsCubit>().setUnreadOnly(false);
              if (filter.id != SearchFilterId.all) {
                context.read<HomeBloc>().add(
                  const HomeSearchFilterChanged(
                    SearchFilterId.all,
                    tab: HomeTab.chats,
                  ),
                );
              }
            },
            child: Text(l10n.commonClear),
          ),
        ],
      ),
    );
  }
}

class _DesktopListActions extends StatelessWidget {
  const _DesktopListActions({
    super.key,
    required this.tab,
    required this.actions,
    required this.availableWidth,
    required this.groupFits,
  });

  final bool groupFits;
  final HomeTabEntry tab;
  final List<AppBarActionItem> actions;
  final double availableWidth;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final l10n = context.l10n;
    if (tab.id == HomeTab.folders &&
        (!context.select<FoldersCubit, bool>(
              (cubit) => cubit.state.collections != null,
            ) ||
            (_HomeShellScope.maybeOf(context)?.foldersSection.value != null &&
                EnvScope.of(context).navPlacement != NavPlacement.rail))) {
      return AppBarActions(
        actions: actions,
        overflowBreakpoint: 0,
        availableWidth: availableWidth,
      );
    }
    final overflow = <AxiMenuAction>[];
    final Widget create;
    if (groupFits) {
      create = tab.id == HomeTab.folders ? const _FolderButtons() : tab.fab!;
    } else {
      switch (tab.id) {
        case HomeTab.chats:
          final filters = chatsSearchFilters(l10n);
          final filterId = context.select<HomeBloc, SearchFilterId?>(
            (bloc) => bloc.state.stateFor(HomeTab.chats).filterId,
          );
          overflow.addAll([
            AxiMenuAction(
              key: 'new-group',
              label: l10n.chatsCreateGroupChatTooltip,
              icon: LucideIcons.users,
              onPressed: () => ChatsAddButton.showDialog(context),
            ),
            ...ChatsFilterButton.menuActions(
              context,
              locate: context.read,
              unreadOnly: context.select<ChatsCubit, bool>(
                (cubit) => cubit.state.unreadOnly,
              ),
              filters: filters,
              selectedFilter: ChatsFilterButton.selectedFilter(
                filters,
                filterId,
              ),
              sectionLabel: l10n.commonFilter,
            ),
          ]);
          create = const DraftButton();
        case HomeTab.contacts:
          overflow.addAll([
            ContactsImportButton.importAction(
              context,
              emailEnabled: context
                  .watch<SettingsCubit>()
                  .state
                  .endpointConfig
                  .smtpEnabled,
            ),
            ...ContactsSortControl.menuActions(
              context,
              context.select<ContactsCubit, ContactsSortOrder>(
                (cubit) => cubit.state.criteria.sort,
              ),
              sectionLabel: l10n.commonSort,
            ),
          ]);
          create = const ContactsAddButton();
        case HomeTab.folders:
          overflow.add(_FolderButtons.rulesAction(context));
          create = const _FolderButtons(showRules: false);
        default:
          create = tab.fab!;
      }
    }

    final minimum = sizing.iconButtonTapTarget + spacing.s;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: availableWidth),
      child: Row(
        mainAxisSize: .min,
        spacing: spacing.s,
        children: [
          Flexible(
            child: AppBarActions(
              actions: actions,
              overflowActions: overflow,
              overflowBreakpoint: 0,
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(0.0, availableWidth - minimum),
            ),
            child: create,
          ),
        ],
      ),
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
      builder: (_, connectivityState) {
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
    final desktop = EnvScope.of(context).isDesktopPlatform;
    final floatingActionButton = selectionActive || desktop ? null : tab.fab;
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
          !desktop &&
              _hasListRefresh(tab.id) &&
              tab.id != HomeTab.folders &&
              tab.id != HomeTab.drafts
          ? AxiPullToRefresh(
              onRefresh: () => _refreshHomeList(context, tab.id),
              child: tab.body,
            )
          : tab.body,
      bottomNavigationBar: !desktop && tab.id == HomeTab.folders
          ? const _HomeListArea(child: _FoldersActions())
          : reserveActions
          ? Padding(
              padding: .all(context.spacing.m),
              child: floatingActionButton,
            )
          : null,
      floatingActionButtonAnimator: context.reduceOrnamentalMotion
          ? FloatingActionButtonAnimator.noAnimation
          : const AxiFabAnimator(),
      floatingActionButton: floatingActionButton == null || reserveActions
          ? null
          : Padding(
              padding: EdgeInsetsDirectional.only(
                end: AxiListInset.of(context),
                bottom: context.spacing.xs,
              ),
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
              builder: (_, _) {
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
        builder: (_, _) {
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
    return _HomeListArea(
      child: ChatSelectionActionBar(selectedChats: selectedChats),
    );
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
