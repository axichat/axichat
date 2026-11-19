// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

enum _HomeDemoPhase { idle, triggered }

enum _EmailHistoryImportBannerAction { import, dismiss }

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
              return _NexusScaffold(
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
    controller.animateTo(index);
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
    final header = _NexusHeader(
      tabs: tabs,
      searchState: searchState,
      navPlacement: navPlacement,
      demoPhase: demoPhase,
      onTriggerDemoInteractivePhase: onTriggerDemoInteractivePhase,
    );
    final tabViews = _NexusTabViews(
      tabs: tabs,
      tabViewPhysics: navPlacement == NavPlacement.bottom
          ? const NeverScrollableScrollPhysics()
          : defaultTargetPlatform.isMobile
          ? null
          : const NeverScrollableScrollPhysics(),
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
    final HomeTab? activeTab;
    if (tabs.isEmpty) {
      activeTab = null;
    } else {
      final safeSelectedIndex = selectedIndex.clamp(0, tabs.length - 1).toInt();
      activeTab = tabs[safeSelectedIndex].id;
    }
    final tabContent = _NexusPullToRefresh(
      navPlacement: navPlacement,
      activeTab: activeTab,
      child: tabViews,
    );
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
        const _EmailHistoryImportBannerHost(),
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
                Expanded(child: tabContent),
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _selectDrafts();
  }

  @override
  void didUpdateWidget(DraftsDestination oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _selectDrafts();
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
          child: _NexusPullToRefresh(
            navPlacement: widget.navPlacement,
            activeTab: HomeTab.drafts,
            child: Scaffold(
              body: widget.tab.body,
              floatingActionButton: widget.tab.fab,
            ),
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
    this.showAccountFilter = true,
    this.demoPhase = _HomeDemoPhase.idle,
    this.onTriggerDemoInteractivePhase,
  });

  final List<HomeTabEntry> tabs;
  final HomeState searchState;
  final NavPlacement navPlacement;
  final bool showAccountFilter;
  final _HomeDemoPhase demoPhase;
  final VoidCallback? onTriggerDemoInteractivePhase;

  @override
  Widget build(BuildContext context) {
    final foldersSection = _HomeShellScope.maybeOf(context)?.foldersSection;
    if (foldersSection == null) {
      return _NexusHeaderBody(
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
    return ValueListenableBuilder<FolderHomeSection?>(
      valueListenable: foldersSection,
      builder: (context, _, _) {
        return _NexusHeaderBody(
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
      },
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
    required this.headerActions,
    required this.showAccountFilter,
  });

  final List<AppBarActionItem> headerActions;
  final bool showAccountFilter;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return AxiAppBar(
      showTitle: false,
      leading: const _TransportStatusChips(),
      trailing: Row(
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
            forceCollapsed: false,
          ),
        ],
      ),
    );
  }
}

class _EmailHistoryImportBannerHost extends StatelessWidget {
  const _EmailHistoryImportBannerHost();

  @override
  Widget build(BuildContext context) {
    final status = context
        .select<ConnectivityCubit, EmailHistoryImportPromptStatus>(
          (cubit) => cubit.state.emailState.historyImportPromptStatus,
        );
    return AnimatedSize(
      duration: baseAnimationDuration,
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: status.isVisible
          ? _EmailHistoryImportBanner(status: status)
          : const SizedBox.shrink(),
    );
  }
}

class _EmailHistoryImportBanner extends StatefulWidget {
  const _EmailHistoryImportBanner({required this.status});

  final EmailHistoryImportPromptStatus status;

  @override
  State<_EmailHistoryImportBanner> createState() =>
      _EmailHistoryImportBannerState();
}

class _EmailHistoryImportBannerState extends State<_EmailHistoryImportBanner> {
  _EmailHistoryImportBannerAction? _pendingAction;

  Future<void> _handleImport(BuildContext context) async {
    setState(() => _pendingAction = _EmailHistoryImportBannerAction.import);
    try {
      await context.read<ConnectivityCubit>().importExistingEmailHistory(
        force: widget.status.isFailed,
      );
    } on EmailProvisioningException {
      if (context.mounted) {
        _showEmailHistoryImportFailed(context);
      }
    } on EmailServiceException {
      if (context.mounted) {
        _showEmailHistoryImportFailed(context);
      }
    } on EmailDeltaWorkerRuntimeException {
      if (context.mounted) {
        _showEmailHistoryImportFailed(context);
      }
    } on DeltaSafeException {
      if (context.mounted) {
        _showEmailHistoryImportFailed(context);
      }
    } finally {
      if (mounted) {
        setState(() => _pendingAction = null);
      }
    }
  }

  Future<void> _handleDismiss(BuildContext context) async {
    setState(() => _pendingAction = _EmailHistoryImportBannerAction.dismiss);
    try {
      await context
          .read<ConnectivityCubit>()
          .dismissExistingEmailHistoryImportPrompt();
    } finally {
      if (mounted) {
        setState(() => _pendingAction = null);
      }
    }
  }

  void _showEmailHistoryImportFailed(BuildContext context) {
    ShadToaster.maybeOf(context)?.show(
      FeedbackToast.error(
        message: context.l10n.emailHistoryImportFailedMessage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final colorScheme = context.colorScheme;
    final importBusy =
        widget.status.isImporting ||
        _pendingAction == _EmailHistoryImportBannerAction.import;
    final actionsDisabled =
        importBusy || _pendingAction == _EmailHistoryImportBannerAction.dismiss;
    final completedLocation =
        '${l10n.settingsButtonLabel} > ${l10n.settingsSectionData}';
    final title = switch (widget.status) {
      EmailHistoryImportPromptStatus.completed =>
        l10n.emailHistoryImportCompletedTitle,
      EmailHistoryImportPromptStatus.failed =>
        l10n.emailHistoryImportFailedTitle,
      _ => l10n.emailHistoryImportTitle,
    };
    final body = switch (widget.status) {
      EmailHistoryImportPromptStatus.completed =>
        l10n.emailHistoryImportCompletedBody(completedLocation),
      EmailHistoryImportPromptStatus.failed =>
        l10n.emailHistoryImportFailedBody,
      _ => l10n.emailHistoryImportBannerBody,
    };
    final importLabel = widget.status.isFailed
        ? l10n.emailHistoryImportBannerRetry
        : l10n.emailHistoryImportBannerAction;
    final iconColor = widget.status.isFailed
        ? colorScheme.destructive
        : colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.card,
        border: Border(bottom: context.borderSide),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sizing.chatTileMinHeight),
        child: Padding(
          padding: EdgeInsets.all(spacing.m),
          child: Builder(
            builder: (context) {
              final actions = Wrap(
                spacing: spacing.s,
                runSpacing: spacing.xs,
                children: [
                  if (widget.status.isCompleted)
                    AxiButton.primary(
                      onPressed: actionsDisabled
                          ? null
                          : () async => await _handleDismiss(context),
                      child: Text(l10n.commonDone),
                    )
                  else ...[
                    AxiButton.primary(
                      loading: importBusy,
                      leading: importBusy
                          ? null
                          : Icon(
                              LucideIcons.download,
                              size: sizing.iconButtonIconSize,
                            ),
                      onPressed: actionsDisabled
                          ? null
                          : () async => await _handleImport(context),
                      child: Text(importLabel),
                    ),
                    AxiButton.ghost(
                      onPressed: actionsDisabled
                          ? null
                          : () async => await _handleDismiss(context),
                      child: Text(l10n.emailHistoryImportBannerDismiss),
                    ),
                  ],
                ],
              );
              final message = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: spacing.xs),
                    child: Icon(
                      LucideIcons.inbox,
                      size: sizing.iconButtonIconSize,
                      color: iconColor,
                    ),
                  ),
                  SizedBox(width: spacing.s),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: context.textTheme.p.strong),
                        SizedBox(height: spacing.xs),
                        widget.status.isCompleted
                            ? _EmailHistoryImportCompletedBody(
                                body: body,
                                location: completedLocation,
                              )
                            : Text(body, style: context.textTheme.small),
                        SizedBox(height: spacing.m),
                        Align(alignment: Alignment.centerLeft, child: actions),
                      ],
                    ),
                  ),
                ],
              );
              return message;
            },
          ),
        ),
      ),
    );
  }
}

class _EmailHistoryImportCompletedBody extends StatelessWidget {
  const _EmailHistoryImportCompletedBody({
    required this.body,
    required this.location,
  });

  final String body;
  final String location;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return AxiHighlightedSubstringText(
      text: body,
      substring: location,
      style: textTheme.small,
      highlightStyle: textTheme.small.strong,
    );
  }
}

class _TransportStatusChips extends StatelessWidget {
  const _TransportStatusChips();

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
        return ConnectionStatusIndicators(
          xmppState: connectionState,
          emailState: sessionEmailState,
          emailEnabled: emailEnabled,
          networkUnavailable: connectivityState.isNetworkUnavailable,
        );
      },
    );
  }
}

class _NexusTabViews extends StatelessWidget {
  const _NexusTabViews({
    required this.tabs,
    required this.tabViewPhysics,
    required this.selectedChats,
    required this.showToast,
  });

  final List<HomeTabEntry> tabs;
  final ScrollPhysics? tabViewPhysics;
  final List<m.Chat> selectedChats;
  final void Function(ShadToast)? showToast;

  @override
  Widget build(BuildContext context) {
    final toast = showToast;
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
      child: TabBarView(
        physics: tabViewPhysics,
        children: tabs.map((tab) {
          final floatingActionButton = selectedChats.isNotEmpty
              ? null
              : tab.fab;
          return Scaffold(
            resizeToAvoidBottomInset: false,
            extendBodyBehindAppBar: true,
            body: tab.body,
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

class _NexusPullToRefresh extends StatefulWidget {
  const _NexusPullToRefresh({
    required this.navPlacement,
    required this.activeTab,
    required this.child,
  });

  final NavPlacement navPlacement;
  final HomeTab? activeTab;
  final Widget child;

  @override
  State<_NexusPullToRefresh> createState() => _NexusPullToRefreshState();
}

class _NexusPullToRefreshState extends State<_NexusPullToRefresh> {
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
  Widget build(BuildContext context) {
    if (widget.navPlacement != NavPlacement.bottom ||
        widget.activeTab != HomeTab.chats) {
      return widget.child;
    }
    final spacing = context.spacing;
    final sizing = context.sizing;
    final refreshSpinnerExtent = sizing.buttonHeightLg + spacing.s;
    final refreshSpinnerDimension = sizing.progressIndicatorSize + spacing.xs;
    final refreshOffsetToArmed = spacing.xxl;
    final refreshRevealThreshold = context.motion.tapHoverAlpha;
    final refreshIndicatorPadding = spacing.m;
    return BlocListener<HomeBloc, HomeState>(
      listenWhen: (previous, current) =>
          previous.refreshStatus != current.refreshStatus,
      listener: (context, state) => _handleRefreshStatusChanged(state),
      child: CustomRefreshIndicator(
        onRefresh: _handleRefresh,
        offsetToArmed: refreshOffsetToArmed,
        triggerMode: IndicatorTriggerMode.anywhere,
        notificationPredicate: (notification) =>
            notification.metrics.axis == Axis.vertical,
        leadingScrollIndicatorVisible: true,
        builder: (context, child, controller) {
          final clamped = controller.value.clamp(0.0, 1.0).toDouble();
          final isLeadingPull =
              controller.hasEdge && controller.edge!.isLeading;
          final isActive =
              controller.isLoading ||
              (isLeadingPull && !controller.state.isIdle);
          final isRevealed =
              isActive && (controller.isLoading || clamped > 0.0);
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
              ? AxiProgressIndicator(color: context.colorScheme.primary)
              : AnimatedRotation(
                  turns: isArmed ? 0.5 : 0.0,
                  duration: baseAnimationDuration,
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    LucideIcons.arrowDown,
                    size: refreshSpinnerDimension,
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
                              child: indicatorContent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, revealedExtent),
                child: child,
              ),
            ],
          );
        },
        child: widget.child,
      ),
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
