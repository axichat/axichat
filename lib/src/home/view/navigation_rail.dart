// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

class _HomeShellNavigationRail extends StatelessWidget {
  const _HomeShellNavigationRail({
    required this.tabs,
    required this.selectedIndex,
    required this.bottomNavIndex,
    required this.onHomeTabSelected,
    required this.collapsed,
    required this.calendarAvailable,
    required this.meetingsActive,
    required this.onMeetingsSelected,
    required this.calendarActive,
    required this.profileActive,
    required this.onBottomNavSelected,
    required this.onCollapsedChanged,
    required this.badgeCounts,
  });

  final List<HomeTabEntry> tabs;
  final int selectedIndex;
  final ValueListenable<int> bottomNavIndex;
  final ValueChanged<int> onHomeTabSelected;
  final bool collapsed;
  final bool calendarAvailable;
  final bool meetingsActive;
  final VoidCallback onMeetingsSelected;
  final bool calendarActive;
  final bool profileActive;
  final ValueChanged<int> onBottomNavSelected;
  final ValueChanged<bool> onCollapsedChanged;
  final Map<HomeTab, int> badgeCounts;

  void _openCalendar(BuildContext context) {
    assert(
      bottomNavIndex.value >= 0 &&
          bottomNavIndex.value < HomeDestination.settings.index,
      'Invalid home destination',
    );
    final currentIndex = bottomNavIndex.value;
    final targetIndex = currentIndex == HomeDestination.sidebar.index
        ? HomeDestination.sidebar.index
        : HomeDestination.grid.index;
    if (calendarAvailable) {
      final bucket = targetIndex == HomeDestination.sidebar.index
          ? CalendarAlertBadgeBucket.unscheduled
          : CalendarAlertBadgeBucket.scheduled;
      context.read<CalendarBloc>().add(
        CalendarEvent.alertBadgesAcknowledged(
          bucket: bucket,
          now: DateTime.now(),
        ),
      );
    }
    onBottomNavSelected(targetIndex);
  }

  void _selectHomeTab(int index) {
    if (tabs[index].id == HomeTab.drafts) {
      onBottomNavSelected(HomeDestination.drafts.index);
      return;
    }
    onHomeTabSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    return _HomeNavigationRail(
      tabs: tabs,
      selectedIndex: selectedIndex,
      collapsed: collapsed,
      onDestinationSelected: _selectHomeTab,
      calendarAvailable: calendarAvailable,
      meetingsActive: meetingsActive,
      onMeetingsSelected: onMeetingsSelected,
      calendarActive: calendarActive,
      profileActive: profileActive,
      onBottomNavSelected: onBottomNavSelected,
      onCalendarSelected: () => _openCalendar(context),
      onCollapsedChanged: onCollapsedChanged,
      badgeCounts: badgeCounts,
    );
  }
}

double _minimumListWidth(BuildContext context, HomeTab? tab) {
  final sizing = context.sizing;
  if (tab != HomeTab.chats && tab != HomeTab.contacts) {
    return sizing.desktopPrimaryPaneMinWidth;
  }
  final l10n = context.l10n;
  final spacing = context.spacing;
  final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
  final iconSize = desktop
      ? sizing.iconButtonIconSize
      : IconTheme.of(context).size ?? sizing.menuItemIconSize;
  final List<String> labels;
  final double iconsWidth;
  if (tab == HomeTab.contacts) {
    final order = context.select<ContactsCubit, ContactsSortOrder>(
      (cubit) => cubit.state.criteria.sort,
    );
    labels = [
      ContactsSortControl.label(l10n, order),
      l10n.emailContactsImportAction,
      l10n.rosterAddTitle,
    ];
    iconsWidth = sizing.menuItemIconSize + iconSize * 2;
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
  final rowWidth =
      labelsWidth +
      iconsWidth +
      labels.length *
          (size.padding(spacing).horizontal +
              edgeInset +
              (desktop ? spacing.xs : size.gap(spacing))) +
      AxiButton.groupSpacing(context) * 2;
  return math.max(
    sizing.desktopPrimaryPaneMinWidth,
    rowWidth + kFloatingActionButtonMargin * 2,
  );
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
    final button = AxiListButton(
      semanticLabel: l10n.accessibilityActionsLabel,
      padding: EdgeInsets.symmetric(
        horizontal: AxiNavigationRail.itemInset(context),
        vertical: context.spacing.s,
      ),
      leading: AxiRailIcon(LucideIcons.lifeBuoy, collapsed: collapsed),
      onPressed: () => locate<AccessibilityActionBloc>().add(
        const AccessibilityMenuOpened(),
      ),
      child: collapsed ? const SizedBox.shrink() : Text(l10n.commonActions),
    );
    if (!collapsed) return button;
    final shortcut = findActionShortcut(EnvScope.of(context).platform);
    return AxiTooltip(
      preferTrailing: true,
      builder: (_) => Text(
        l10n.accessibilityActionsShortcutTooltip(
          shortcutLabel(context, shortcut),
        ),
      ),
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
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AccessibilityFindActionRailItem(collapsed: collapsed),
        SizedBox(height: context.spacing.s),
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
        final button = AxiListButton(
          selected: selected,
          semanticLabel: label,
          padding: EdgeInsetsDirectional.fromSTEB(
            inset - spacing.xs,
            spacing.s,
            inset,
            spacing.s,
          ),
          leading: SelfAxiAvatar(size: sizing.buttonHeightSm),
          trailing: AxiRailIcon(LucideIcons.settings, collapsed: collapsed),
          onPressed: onBottomNavSelected == null
              ? null
              : () => onBottomNavSelected!(HomeDestination.settings.index),
          child: collapsed
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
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
    this.onBottomNavSelected,
    required this.onCalendarSelected,
    required this.badgeCounts,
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
    final listWidth = _minimumListWidth(
      context,
      calendarActive || meetingsActive || profileActive
          ? null
          : tabs[selectedIndex].id,
    );
    return AxiNowTicker(
      interval: calendarClockTickInterval,
      builder: (context, nowListenable) {
        return CalendarAlertBadgeBuilder(
          clock: nowListenable,
          calendar: calendarAvailable
              ? context.watch<CalendarBloc>().state
              : null,
          builder: (context, now, alertBadgeCounts) {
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
            final sizing = context.sizing;
            return SafeArea(
              left: false,
              right: false,
              child: AxiNavigationRail(
                destinations: destinations,
                selectedIndex: effectiveSelectedIndex,
                showSelection: !profileActive,
                collapsed: collapsed,
                onToggleCollapse: onCollapsedChanged == null
                    ? null
                    : () => onCollapsedChanged!(!collapsed),
                toggleExpandedTooltip: l10n.homeRailHideMenu,
                toggleCollapsedTooltip: l10n.homeRailShowMenu,
                backgroundColor: context.colorScheme.card,
                maxExpandedWidth:
                    MediaQuery.sizeOf(context).width -
                    listWidth -
                    sizing.desktopSecondaryPaneMinWidth,
                footerBuilder: (_, compact) => _HomeNavigationRailFooter(
                  collapsed: compact,
                  profileActive: profileActive,
                  onBottomNavSelected: onBottomNavSelected,
                ),
                onDestinationSelected: (index) {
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
