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
  late void Function(bool) _setRequestPreviewsVisible;
  final GlobalKey<_HomeSearchPanelState> _searchPanelKey =
      GlobalKey<_HomeSearchPanelState>();
  _HomeDemoPhase _demoPhase = _HomeDemoPhase.idle;

  void toggleSearchFromKeyboard() =>
      _searchPanelKey.currentState?.toggleFromKeyboard();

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
      _setRequestPreviewsVisible = context
          .read<ChatsCubit>()
          .setRequestPreviewsVisible;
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
    _setRequestPreviewsVisible(targetTab == HomeTab.unknownSenders);
    final homeBloc = locate<HomeBloc>();
    if (homeBloc.state.activeTab != targetTab) {
      homeBloc.add(HomeActiveTabChanged(targetTab));
    }
    _HomeShellScope.maybeOf(context)?.setHomeTabIndex(index);
  }

  @override
  void didUpdateWidget(covariant Nexus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && oldWidget.active) {
      _setRequestPreviewsVisible(false);
    } else if (widget.active && !oldWidget.active) {
      final controller = _tabController;
      if (controller != null) _notifyTabIndex(controller.index);
    }
  }

  @override
  void deactivate() {
    if (widget.active) _setRequestPreviewsVisible(false);
    _tabController?.removeListener(_handleTabChanged);
    _tabController = null;
    super.deactivate();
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
        selectionActive: selectedChats.isNotEmpty,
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
                Expanded(child: tabViews),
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

  Future<void> _refresh() async {
    final result = await context.read<DraftCubit>().refreshDraftsFromServer();
    if (!mounted) return;
    final message = switch (result) {
      DraftRefreshResult.refreshed => null,
      DraftRefreshResult.incomplete => context.l10n.draftRefreshIncomplete,
      DraftRefreshResult.unavailable => context.l10n.draftHistoryUnavailable,
      DraftRefreshResult.offline => context.l10n.connectivityStatusNotConnected,
      DraftRefreshResult.failed => context.l10n.chatsRefreshFailed,
    };
    if (message == null) return;
    final toaster = ShadToaster.maybeOf(context);
    if (toaster != null) {
      toaster.show(FeedbackToast.error(message: message));
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      AxiSnackBar(
        content: Text(message),
        duration: context.motion.longSnackBarDuration,
      ),
    );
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
          child: widget.navPlacement == NavPlacement.rail
              ? widget.tab.body
              : EnvScope.of(context).isDesktopPlatform
              ? _HomeListPane(tab: widget.tab, actions: widget.tab.fab)
              : Scaffold(
                  body: _NexusPullToRefresh(
                    onRefresh: _refresh,
                    child: widget.tab.body,
                  ),
                  floatingActionButton: widget.tab.fab,
                ),
        ),
      ],
    ),
  );
}

class _NexusHeader extends StatelessWidget {
  const _NexusHeader({
    required this.tabs,
    required this.searchState,
    required this.navPlacement,
    required this.destination,
    this.selectionActive = false,
    this.showAccountFilter = true,
    this.demoPhase = _HomeDemoPhase.idle,
    this.onTriggerDemoInteractivePhase,
  });

  final List<HomeTabEntry> tabs;
  final HomeState searchState;
  final NavPlacement navPlacement;
  final HomeTabEntry? destination;
  final bool selectionActive;
  final bool showAccountFilter;
  final _HomeDemoPhase demoPhase;
  final VoidCallback? onTriggerDemoInteractivePhase;

  @override
  Widget build(BuildContext context) {
    return _NexusHeaderBody(
      destination: destination,
      selectionActive: selectionActive,
      showAccountFilter: showAccountFilter,
      headerActions: _createNexusHeaderActions(
        context,
        tabs: tabs,
        searchState: searchState,
        navPlacement: navPlacement,
        demoPhase: demoPhase,
        onTriggerDemoInteractivePhase: onTriggerDemoInteractivePhase,
      ),
    );
  }
}

List<AppBarActionItem> _createNexusHeaderActions(
  BuildContext context, {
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
  final homeRefreshLoading = searchState.refreshStatus.isLoading;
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
    if (EnvScope.of(context).isDesktopPlatform)
      AppBarActionItem(
        key: 'refresh',
        label: l10n.homeSyncTooltip,
        iconData: LucideIcons.refreshCw,
        loading: homeRefreshLoading,
        enabled: !homeRefreshLoading,
        onPressed: homeRefreshLoading
            ? null
            : () => locate<HomeBloc>().add(const HomeRefreshRequested()),
      ),
    AppBarActionItem(
      key: 'search',
      enabled: searchPresentation.available || searchState.active,
      label: searchState.active ? l10n.chatSearchClose : l10n.commonSearch,
      iconData: LucideIcons.search,
      onPressed: () => locate<HomeBloc>().add(const HomeSearchToggled()),
    ),
  ];
}

class _NexusHeaderBody extends StatelessWidget {
  const _NexusHeaderBody({
    required this.destination,
    required this.selectionActive,
    required this.headerActions,
    required this.showAccountFilter,
  });

  final HomeTabEntry? destination;
  final bool selectionActive;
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
        final stacked =
            tab != null &&
            constraints.maxWidth <
                scaler.scale(
                  tab.id == HomeTab.contacts
                      ? sizing.desktopListMaxWidth
                      : sizing.desktopPrimaryPaneMinWidth +
                            sizing.desktopSecondaryPaneMinWidth,
                );
        final statusWidth = sizing.statusDotPulseExtent * 2 + spacing.m;
        final filterWidth = showAccountFilter
            ? sizing.iconButtonTapTarget + spacing.xs
            : 0.0;
        final toolbarSpace =
            constraints.maxWidth -
            spacing.m * 2 -
            spacing.s -
            statusWidth -
            filterWidth;
        final buttonSpace =
            toolbarSpace - (tab == null ? 0 : titleWidth + spacing.s);
        final ownRow = buttonSpace < sizing.iconButtonTapTarget;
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
              availableWidth: ownRow ? toolbarSpace : buttonSpace,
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
        final actions = switch (tab.id) {
          HomeTab.folders => const _FoldersActions(),
          HomeTab.unknownSenders => null,
          _ => selectionActive ? null : tab.fab,
        };
        final title = Semantics(
          header: true,
          child: Text(tab.label, style: context.pageTitleTextStyle),
        );
        return AxiAppBar(
          showTitle: false,
          expandHeight: true,
          leading: Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: spacing.xs,
              children: [
                AxiAdaptiveRow(
                  spacing: spacing.xs,
                  allowLeadingWrap: tab.id == HomeTab.unknownSenders,
                  leading: Wrap(
                    spacing: spacing.m,
                    runSpacing: spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      title,
                      if (tab.id == HomeTab.unknownSenders)
                        const MessageRequestsSummary(),
                      if (!stacked) ?actions,
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: ownRow ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: spacing.s,
                    children: [
                      Flexible(
                        child: _TransportStatusChips(
                          showLabels: stacked
                              ? buttonSpace >=
                                    scaler.scale(
                                      sizing.desktopPrimaryPaneMinWidth,
                                    )
                              : constraints.maxWidth >=
                                    scaler.scale(sizing.desktopListMaxWidth),
                        ),
                      ),
                      controls,
                    ],
                  ),
                ),
                if (stacked) ?actions,
              ],
            ),
          ),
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
            showTransportLabels:
                showLabels &&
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
  const _HomeListPane({required this.tab, required this.actions});
  final HomeTabEntry tab;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (actions case final commands?)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.m,
              vertical: spacing.xs,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: commands,
            ),
          ),
        Expanded(child: tab.body),
      ],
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
                return KeyedSubtree(key: ValueKey(tab.id), child: tab.body);
              },
            )
          : TabBarView(
              physics:
                  navPlacement == NavPlacement.bottom ||
                      !defaultTargetPlatform.isMobile
                  ? const NeverScrollableScrollPhysics()
                  : null,
              children: tabs.map((tab) {
                final floatingActionButton = selectedChats.isNotEmpty
                    ? null
                    : tab.fab;
                if (tab.fab != null && EnvScope.of(context).isDesktopPlatform) {
                  return _HomeListPane(
                    tab: tab,
                    actions: tab.id == HomeTab.folders
                        ? const _FoldersActions()
                        : floatingActionButton,
                  );
                }
                return Scaffold(
                  resizeToAvoidBottomInset: false,
                  extendBodyBehindAppBar: true,
                  body:
                      navPlacement == NavPlacement.bottom &&
                          tab.id == HomeTab.chats
                      ? _NexusHomeRefresh(child: tab.body)
                      : tab.body,
                  bottomNavigationBar: tab.id == HomeTab.folders
                      ? const _FoldersActions()
                      : null,
                  floatingActionButtonAnimator: context.reduceOrnamentalMotion
                      ? FloatingActionButtonAnimator.noAnimation
                      : const AxiFabAnimator(),
                  floatingActionButton: floatingActionButton == null
                      ? null
                      : Padding(
                          padding: EdgeInsets.only(bottom: context.spacing.xs),
                          child: floatingActionButton,
                        ),
                );
              }).toList(),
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

class _NexusHomeRefresh extends StatefulWidget {
  const _NexusHomeRefresh({required this.child});

  final Widget child;

  @override
  State<_NexusHomeRefresh> createState() => _NexusHomeRefreshState();
}

class _NexusHomeRefreshState extends State<_NexusHomeRefresh> {
  Completer<void>? _refreshCompleter;

  @override
  void dispose() {
    _refreshCompleter?.complete();
    _refreshCompleter = null;
    super.dispose();
  }

  Future<void> _handleRefresh() {
    final existingCompleter = _refreshCompleter;
    if (existingCompleter != null) {
      return existingCompleter.future;
    }
    final completer = Completer<void>();
    _refreshCompleter = completer;
    context.read<HomeBloc>().add(const HomeRefreshRequested());
    return completer.future;
  }

  void _handleRefreshStatusChanged(HomeState state) {
    final completer = _refreshCompleter;
    if (completer == null || state.refreshStatus.isLoading) {
      return;
    }
    _refreshCompleter = null;
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  @override
  Widget build(BuildContext context) => BlocListener<HomeBloc, HomeState>(
    listenWhen: (previous, current) =>
        previous.refreshStatus != current.refreshStatus,
    listener: (context, state) => _handleRefreshStatusChanged(state),
    child: _NexusPullToRefresh(onRefresh: _handleRefresh, child: widget.child),
  );
}

class _NexusPullToRefresh extends StatelessWidget {
  const _NexusPullToRefresh({required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final refreshSpinnerExtent = sizing.buttonHeightLg + spacing.s;
    final refreshSpinnerDiameter =
        sizing.progressIndicatorSize - sizing.progressIndicatorStrokeWidth;
    final refreshOffsetToArmed = spacing.xxl;
    final refreshRevealThreshold = context.motion.tapHoverAlpha;
    final refreshIndicatorPadding = spacing.m;
    return CustomRefreshIndicator(
      onRefresh: onRefresh,
      offsetToArmed: refreshOffsetToArmed,
      triggerMode: IndicatorTriggerMode.anywhere,
      notificationPredicate: (notification) =>
          notification.metrics.axis == Axis.vertical,
      leadingScrollIndicatorVisible: true,
      builder: (context, child, controller) {
        final clamped = controller.value.clamp(0.0, 1.0).toDouble();
        final isLeadingPull = controller.hasEdge && controller.edge!.isLeading;
        final isActive =
            controller.isLoading || (isLeadingPull && !controller.state.isIdle);
        final isRevealed = isActive && (controller.isLoading || clamped > 0.0);
        final revealFactor = isRevealed
            ? (controller.isLoading ? 1.0 : clamped)
            : 0.0;

        final revealedExtent = refreshSpinnerExtent * revealFactor;
        final isArmed = controller.state.isArmed;
        final showIndicator =
            isLeadingPull &&
            (controller.isLoading || clamped > refreshRevealThreshold);
        final indicatorContent = !showIndicator
            ? const SizedBox.shrink()
            : controller.isLoading
            ? AxiProgressIndicator(
                color: context.colorScheme.primary,
                diameter: refreshSpinnerDiameter,
              )
            : AnimatedRotation(
                turns: isArmed ? 0.5 : 0.0,
                duration: baseAnimationDuration,
                curve: Curves.easeOutCubic,
                child: Icon(
                  LucideIcons.arrowDown,
                  size: sizing.iconButtonIconSize,
                  color: context.colorScheme.primary,
                ),
              );

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: revealFactor,
                    child: SizedBox(
                      height: refreshSpinnerExtent,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.colorScheme.card,
                          border: Border(bottom: context.borderSide),
                        ),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: refreshIndicatorPadding,
                            ),
                            child: SizedBox.square(
                              dimension: sizing.iconButtonIconSize,
                              child: Center(child: indicatorContent),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(top: revealedExtent, child: child),
          ],
        );
      },
      child: child,
    );
  }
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
