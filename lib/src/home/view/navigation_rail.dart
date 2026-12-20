// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

class _HomeRailLayout extends InheritedWidget {
  const _HomeRailLayout({
    required this.metrics,
    required this.maxWidth,
    required this.showsStatus,
    required this.drawerKey,
    required super.child,
  });

  final AxiRailMetrics? metrics;
  final double maxWidth;
  final bool showsStatus;
  final GlobalKey<_TemporaryRailDrawerState>? drawerKey;

  void closeDrawer() => drawerKey?.currentState?.close();

  factory _HomeRailLayout.resolve({
    required BuildContext context,
    required _HomeNavigationRail? rail,
    required Widget child,
  }) {
    final desktop = EnvScope.of(context).isDesktopPlatform;
    final metrics = rail == null
        ? null
        : AxiRailMetrics.measure(
            context,
            [
              for (final tab in rail.tabs) tab.label,
              if (rail.calendarAvailable) ...[
                context.l10n.homeRailCalendar,
                context.l10n.meetingsTitle,
              ],
            ],
            headerTrailingWidth: desktop
                ? ConnectionStatusIndicators.maxIconsWidth(context)
                : null,
          );
    final maxWidth = rail == null
        ? 0.0
        : MediaQuery.sizeOf(context).width -
              _minimumListWidth(
                context,
                rail.calendarActive || rail.meetingsActive || rail.profileActive
                    ? null
                    : rail.tabs[rail.selectedIndex],
              ) -
              context.sizing.desktopSecondaryPaneMinWidth;
    final body = Row(
      crossAxisAlignment: .stretch,
      children: [
        ?rail,
        Expanded(child: child),
      ],
    );
    final drawerKey =
        desktop && metrics != null && metrics.expandedWidth > maxWidth
        ? GlobalObjectKey<_TemporaryRailDrawerState>(context)
        : null;
    return _HomeRailLayout(
      metrics: metrics,
      maxWidth: maxWidth,
      drawerKey: drawerKey,
      showsStatus:
          desktop && rail != null && !rail.collapsed && drawerKey == null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          body,
          if (drawerKey != null && metrics != null)
            CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    drawerKey.currentState?.close(),
              },
              child: _TemporaryRailDrawer(
                key: drawerKey,
                child: Drawer(
                  width: metrics.expandedWidth,
                  elevation: context.sizing.appBarElevation,
                  backgroundColor: context.colorScheme.card,
                  shape: const RoundedRectangleBorder(),
                  child: rail,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static _HomeRailLayout? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HomeRailLayout>();

  @override
  bool updateShouldNotify(_HomeRailLayout oldWidget) =>
      drawerKey != oldWidget.drawerKey ||
      showsStatus != oldWidget.showsStatus ||
      maxWidth != oldWidget.maxWidth ||
      metrics?.expandedWidth != oldWidget.metrics?.expandedWidth ||
      metrics?.compactWidth != oldWidget.metrics?.compactWidth ||
      metrics?.countSize != oldWidget.metrics?.countSize;
}

class _TemporaryRailDrawer extends StatefulWidget {
  const _TemporaryRailDrawer({required super.key, required this.child});

  final Drawer child;

  @override
  State<_TemporaryRailDrawer> createState() => _TemporaryRailDrawerState();
}

class _TemporaryRailDrawerState extends State<_TemporaryRailDrawer> {
  final _controller = GlobalKey<DrawerControllerState>();
  final _focus = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  bool _instantOpen = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void open() {
    if (context.reduceOrnamentalMotion) {
      FocusScope.of(context).setFirstFocus(_focus);
      setState(() => _instantOpen = true);
    } else {
      _controller.currentState?.open();
    }
  }

  void close() {
    if (_instantOpen) {
      setState(() => _instantOpen = false);
    } else {
      _controller.currentState?.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_instantOpen && context.reduceOrnamentalMotion) {
      return const SizedBox.shrink();
    }
    return DrawerController(
      key: _controller,
      alignment: DrawerAlignment.start,
      enableOpenDragGesture: false,
      scrimColor: context.materialTheme.bottomSheetTheme.modalBarrierColor,
      isDrawerOpen: _instantOpen,
      drawerCallback: (open) {
        if (!open && _instantOpen) close();
      },
      child: AxiSurfacePopScope(
        canPop: false,
        onBlockedPop: close,
        child: _instantOpen
            ? FocusScope(node: _focus, child: widget.child)
            : widget.child,
      ),
    );
  }
}

double _accountFilterWidth(BuildContext context) {
  final sizing = context.sizing;
  final spacing = context.spacing;
  final selected =
      EnvScope.of(context).isDesktopPlatform &&
      context.select<ChatsCubit, bool>(
        (cubit) => cubit.state.accountFilterJid != null,
      );
  return sizing.iconButtonTapTarget +
      spacing.xs +
      (selected ? sizing.recipientSummaryAvatarSize + spacing.xs : 0);
}

double _titleWidth(BuildContext context, HomeTabEntry tab) =>
    TextPainter.computeWidth(
      text: TextSpan(text: tab.label, style: context.pageTitleTextStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    ).ceilToDouble();

double _minimumListWidth(
  BuildContext context,
  HomeTabEntry? tab, {
  bool statusInHeader = false,
}) {
  final sizing = context.sizing;
  if (tab == null) return sizing.desktopPrimaryPaneMinWidth;
  final spacing = context.spacing;
  if (EnvScope.of(context).isDesktopPlatform) {
    final create = tab.fab != null || tab.id == HomeTab.folders;
    final width =
        spacing.m * 2 +
        _titleWidth(context, tab) +
        spacing.s +
        (statusInHeader
            ? ConnectionStatusIndicators.maxIconsWidth(context) + spacing.s
            : 0) +
        (tab.id == HomeTab.drafts ? 0 : _accountFilterWidth(context)) +
        sizing.iconButtonTapTarget +
        (create
            ? spacing.s + _listActionWidth(context, tab.id, primaryOnly: true)
            : 0);
    return math.max(sizing.desktopPrimaryPaneMinWidth, width);
  }
  if (tab.id != HomeTab.chats && tab.id != HomeTab.contacts) {
    return sizing.desktopPrimaryPaneMinWidth;
  }
  return math.max(
    sizing.desktopPrimaryPaneMinWidth,
    _listActionWidth(context, tab.id) + kFloatingActionButtonMargin * 2,
  );
}

double _listActionWidth(
  BuildContext context,
  HomeTab tab, {
  bool primaryOnly = false,
}) {
  final sizing = context.sizing;
  final l10n = context.l10n;
  final spacing = context.spacing;
  final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
  final iconSize = desktop
      ? sizing.iconButtonIconSize
      : IconTheme.of(context).size ?? sizing.menuItemIconSize;
  final List<String> labels;
  final double iconsWidth;
  if (primaryOnly) {
    labels = [
      switch (tab) {
        HomeTab.contacts => l10n.rosterAddTitle,
        HomeTab.folders => l10n.folderCreateTitle,
        _ => l10n.draftCompose,
      },
    ];
    iconsWidth = iconSize;
  } else if (tab == HomeTab.contacts) {
    final order = context.select<ContactsCubit, ContactsSortOrder>(
      (cubit) => cubit.state.criteria.sort,
    );
    labels = [
      ContactsSortControl.label(l10n, order),
      l10n.emailContactsImportAction,
      l10n.rosterAddTitle,
    ];
    iconsWidth = sizing.menuItemIconSize + iconSize * 2;
  } else if (tab == HomeTab.folders) {
    labels = [l10n.emailRecipientRules, l10n.folderCreateTitle];
    iconsWidth = iconSize * 2;
  } else {
    final filterId = context.select<HomeBloc, SearchFilterId?>(
      (bloc) => bloc.state.stateFor(HomeTab.chats).filterId,
    );
    final filter = ChatsFilterButton.selectedFilter(
      chatsSearchFilters(l10n),
      filterId,
    );
    labels = [filter.label, l10n.draftCompose];
    iconsWidth =
        sizing.menuItemIconSize + iconSize + sizing.buttonHeightRegular;
  }
  final size = desktop ? AxiButtonSize.sm : AxiButtonSize.regular;
  final edgeInset = desktop ? spacing.xs * 2 : 0.0;
  final labelsWidth = labels.fold<double>(
    0,
    (width, text) =>
        width +
        TextPainter.computeWidth(
          text: TextSpan(
            text: text,
            style: desktop
                ? context.textTheme.compactButtonLabel
                : context.textTheme.buttonLabel,
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        ).ceilToDouble(),
  );
  return labelsWidth +
      iconsWidth +
      labels.length *
          (size.padding(spacing).horizontal +
              edgeInset +
              (desktop ? spacing.xs : size.gap(spacing))) +
      AxiButton.groupSpacing(context) * (tab == HomeTab.folders ? 1 : 2);
}

class HomeChatActions extends StatelessWidget {
  const HomeChatActions({super.key});

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AxiButton.groupSpacing(context),
      runSpacing: spacing.s,
      children: [
        ChatsFilterButton(locate: context.read),
        const ChatsAddButton(),
        const DraftButton(),
      ],
    );
  }
}

class _AccessibilityFindActionRailItem extends StatelessWidget {
  const _AccessibilityFindActionRailItem({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final l10n = context.l10n;
    final iconOnly = collapsed && EnvScope.of(context).isDesktopPlatform;
    final icon = AxiRailIcon(LucideIcons.lifeBuoy, collapsed: collapsed);
    final button = AxiListButton(
      semanticLabel: l10n.accessibilityActionsLabel,
      padding: .symmetric(
        horizontal: AxiNavigationRail.itemInset(context),
        vertical: context.spacing.s,
      ),
      leading: iconOnly ? null : icon,
      onPressed: () {
        if (DrawerController.maybeOf(context) != null) {
          _HomeRailLayout.maybeOf(context)!.closeDrawer();
        }
        locate<AccessibilityActionBloc>().add(const AccessibilityMenuOpened());
      },
      child: iconOnly
          ? Center(heightFactor: 1, child: icon)
          : collapsed
          ? const SizedBox.shrink()
          : Text(l10n.commonActions),
    );
    if (!collapsed) return button;
    final tooltip = actionsTooltip(context);
    return AxiTooltip(
      preferTrailing: true,
      builder: (_) => Text(tooltip),
      child: button,
    );
  }
}

class _HomeNavigationRailFooter extends StatelessWidget {
  const _HomeNavigationRailFooter({
    required this.collapsed,
    required this.profileActive,
    required this.onBottomNavSelected,
  });

  final bool collapsed;
  final bool profileActive;
  final ValueChanged<int>? onBottomNavSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      children: [
        if (DesktopCommand.actionsMenuEnabled) ...[
          _AccessibilityFindActionRailItem(collapsed: collapsed),
          SizedBox(height: context.spacing.s),
        ],
        _ProfileRailItem(
          collapsed: collapsed,
          selected: profileActive,
          onBottomNavSelected: onBottomNavSelected,
        ),
      ],
    );
  }
}

class _ProfileRailItem extends StatelessWidget {
  const _ProfileRailItem({
    required this.collapsed,
    required this.selected,
    required this.onBottomNavSelected,
  });

  final bool collapsed;
  final bool selected;
  final ValueChanged<int>? onBottomNavSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = l10n.settingsButtonLabel;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final textTheme = context.textTheme;
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final inset = AxiNavigationRail.itemInset(context);
        final avatarOnly = collapsed && EnvScope.of(context).isDesktopPlatform;
        final avatar = SelfAxiAvatar(size: sizing.buttonHeightSm);
        final button = AxiListButton(
          selected: selected,
          semanticLabel: label,
          padding: avatarOnly
              ? EdgeInsets.all(spacing.s)
              : EdgeInsetsDirectional.fromSTEB(
                  inset - spacing.xs,
                  spacing.s,
                  inset,
                  spacing.s,
                ),
          leading: avatarOnly ? null : avatar,
          trailing: avatarOnly
              ? null
              : AxiRailIcon(LucideIcons.settings, collapsed: collapsed),
          onPressed: onBottomNavSelected == null
              ? null
              : () {
                  if (DrawerController.maybeOf(context) != null) {
                    _HomeRailLayout.maybeOf(context)!.closeDrawer();
                  }
                  onBottomNavSelected!(HomeDestination.settings.index);
                },
          child: avatarOnly
              ? Center(heightFactor: 1, child: avatar)
              : collapsed
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: .start,
                  mainAxisSize: .min,
                  children: [
                    Text(
                      state.username,
                      style: textTheme.small.strong,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    Text(
                      state.jid,
                      style: textTheme.muted,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
        );
        if (!collapsed) return button;
        return AxiTooltip(
          preferTrailing: true,
          builder: (_) => Text(label),
          child: button,
        );
      },
    );
  }
}

class _HomeNavigationRail extends StatelessWidget {
  const _HomeNavigationRail({
    required this.tabs,
    required this.selectedIndex,
    required this.collapsed,
    required this.onDestinationSelected,
    required this.calendarAvailable,
    required this.meetingsActive,
    required this.onMeetingsSelected,
    required this.calendarActive,
    required this.profileActive,
    required this.onCalendarSelected,
    required this.badgeCounts,
    this.onBottomNavSelected,
    this.onCollapsedChanged,
  });

  final List<HomeTabEntry> tabs;
  final int selectedIndex;
  final bool collapsed;
  final ValueChanged<int> onDestinationSelected;
  final bool calendarAvailable;
  final bool meetingsActive;
  final VoidCallback onMeetingsSelected;
  final bool calendarActive;
  final bool profileActive;
  final ValueChanged<int>? onBottomNavSelected;
  final VoidCallback onCalendarSelected;
  final Map<HomeTab, int> badgeCounts;
  final ValueChanged<bool>? onCollapsedChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (tabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final desktop = EnvScope.of(context).isDesktopPlatform;
    final layout = _HomeRailLayout.maybeOf(context)!;
    final drawer = layout.drawerKey;
    final inDrawer =
        drawer != null && DrawerController.maybeOf(context) != null;
    return AxiNowTicker(
      interval: calendarClockTickInterval,
      builder: (context, nowListenable) {
        return CalendarAlertBadgeBuilder(
          clock: nowListenable,
          calendar: calendarAvailable
              ? context.watch<CalendarBloc>().state
              : null,
          builder: (context, _, alertBadgeCounts) {
            final calendarDestinationIndex = _calendarDestinationIndex();
            final destinations = <AxiRailDestination>[];
            for (final tab in tabs) {
              destinations.add(
                AxiRailDestination(
                  icon: _tabIcon(tab.id, desktop: desktop),
                  label: tab.label,
                  badgeCount: badgeCounts[tab.id] ?? 0,
                ),
              );
              if (calendarDestinationIndex != null &&
                  destinations.length == calendarDestinationIndex) {
                destinations.add(
                  AxiRailDestination(
                    icon: LucideIcons.calendarClock,
                    label: l10n.homeRailCalendar,
                    badgeCount: alertBadgeCounts.total,
                  ),
                );
                destinations.add(
                  AxiRailDestination(
                    icon: desktop
                        ? LucideIcons200.video
                        : LucideIcons.usersRound,
                    label: l10n.meetingsTitle,
                  ),
                );
              }
            }
            assert(
              selectedIndex >= 0 && selectedIndex < tabs.length,
              'selectedIndex must be within tab bounds',
            );
            final effectiveSelectedIndex =
                meetingsActive && calendarDestinationIndex != null
                ? calendarDestinationIndex + 1
                : calendarActive && calendarDestinationIndex != null
                ? calendarDestinationIndex
                : _destinationIndexForTab(
                    selectedIndex,
                    calendarDestinationIndex,
                  );
            assert(
              effectiveSelectedIndex >= 0 &&
                  effectiveSelectedIndex < destinations.length,
              'effectiveSelectedIndex must be within destination bounds',
            );
            return SafeArea(
              left: false,
              right: false,
              child: AxiNavigationRail(
                destinations: destinations,
                selectedIndex: effectiveSelectedIndex,
                showSelection: !profileActive,
                collapsed: drawer == null ? collapsed : !inDrawer,
                onToggleCollapse: switch (drawer) {
                  null when onCollapsedChanged == null => null,
                  null => () => onCollapsedChanged!(!collapsed),
                  _ when inDrawer => layout.closeDrawer,
                  _ => () => drawer.currentState?.open(),
                },
                toggleExpandedTooltip: l10n.homeRailHideMenu,
                toggleCollapsedTooltip: l10n.homeRailShowMenu,
                backgroundColor: context.colorScheme.card,
                metrics: layout.metrics,
                maxExpandedWidth: drawer == null
                    ? layout.maxWidth
                    : double.infinity,
                headerTrailing: layout.showsStatus
                    ? const _TransportStatusChips(showLabels: false)
                    : null,
                footerBuilder: (_, compact) => _HomeNavigationRailFooter(
                  collapsed: compact,
                  profileActive: profileActive,
                  onBottomNavSelected: onBottomNavSelected,
                ),
                onDestinationSelected: (index) {
                  if (inDrawer) layout.closeDrawer();
                  final calendarIndex = _calendarDestinationIndex();
                  if (calendarIndex != null && index == calendarIndex) {
                    onCalendarSelected();
                    return;
                  }
                  if (calendarIndex != null && index == calendarIndex + 1) {
                    onMeetingsSelected();
                    return;
                  }
                  final tabIndex = _tabIndexForDestination(
                    index,
                    calendarIndex,
                  );
                  if (tabIndex == null) return;
                  onDestinationSelected(tabIndex);
                },
              ),
            );
          },
        );
      },
    );
  }

  int? _calendarDestinationIndex() {
    if (!calendarAvailable) return null;
    return tabs.length;
  }

  int _destinationIndexForTab(int tabIndex, int? calendarDestinationIndex) {
    if (calendarDestinationIndex == null) return tabIndex;
    return tabIndex >= calendarDestinationIndex ? tabIndex + 2 : tabIndex;
  }

  int? _tabIndexForDestination(
    int destinationIndex,
    int? calendarDestinationIndex,
  ) {
    if (calendarDestinationIndex == null) return destinationIndex;
    if (destinationIndex == calendarDestinationIndex ||
        destinationIndex == calendarDestinationIndex + 1) {
      return null;
    }
    if (destinationIndex > calendarDestinationIndex) {
      return destinationIndex - 2;
    }
    return destinationIndex;
  }
}

IconData _tabIcon(HomeTab tab, {required bool desktop}) {
  switch (tab) {
    case HomeTab.chats:
      return desktop
          ? LucideIcons200.messageCircle
          : LucideIcons.messagesSquare;
    case HomeTab.unknownSenders:
      return LucideIcons.inbox;
    case HomeTab.contacts:
      return desktop ? LucideIcons200.contact : LucideIcons.users;
    case HomeTab.invites:
      return LucideIcons.userPlus;
    case HomeTab.blocked:
      return LucideIcons.userX;
    case HomeTab.drafts:
      return LucideIcons.fileText;
    case HomeTab.spam:
      return LucideIcons.shieldAlert;
    case HomeTab.folders:
      return LucideIcons.folder;
  }
}
