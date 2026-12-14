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

class HomeChatActions extends StatelessWidget {
  const HomeChatActions({super.key});

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.s,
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
      padding: EdgeInsets.all(context.spacing.s),
      leading: Icon(
        LucideIcons200.lifeBuoy,
        size: context.sizing.menuItemIconSize,
        color: collapsed ? null : context.colorScheme.mutedForeground,
      ),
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
        final button = AxiListButton(
          selected: selected,
          semanticLabel: label,
          padding: EdgeInsetsDirectional.fromSTEB(
            spacing.xs,
            spacing.s,
            spacing.s,
            spacing.s,
          ),
          leading: SelfAxiAvatar(size: sizing.buttonHeightSm),
          trailing: Icon(
            LucideIcons200.settings,
            size: sizing.menuItemIconSize,
            color: collapsed ? null : context.colorScheme.mutedForeground,
          ),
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
                  icon: _tabIcon(tab.id),
                  label: tab.label,
                  badgeCount: badgeCounts[tab.id] ?? 0,
                ),
              );
              if (calendarDestinationIndex != null &&
                  destinations.length == calendarDestinationIndex) {
                destinations.add(
                  AxiRailDestination(
                    icon: LucideIcons200.calendarClock,
                    label: l10n.homeRailCalendar,
                    badgeCount: alertBadgeCounts.total,
                  ),
                );
                destinations.add(
                  AxiRailDestination(
                    icon: LucideIcons200.video,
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
                    sizing.desktopPrimaryPaneMinWidth -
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

IconData _tabIcon(HomeTab tab) {
  switch (tab) {
    case HomeTab.chats:
      return LucideIcons200.messageCircle;
    case HomeTab.unknownSenders:
      return LucideIcons200.inbox;
    case HomeTab.contacts:
      return LucideIcons200.contact;
    case HomeTab.invites:
      return LucideIcons200.userPlus;
    case HomeTab.blocked:
      return LucideIcons200.userX;
    case HomeTab.drafts:
      return LucideIcons200.fileText;
    case HomeTab.spam:
      return LucideIcons200.shieldAlert;
    case HomeTab.folders:
      return LucideIcons200.folder;
  }
}
