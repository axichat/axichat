// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

class _HomeShellRailLayout extends StatelessWidget {
  const _HomeShellRailLayout({
    required this.tabs,
    required this.homeTabIndex,
    required this.bottomNavIndex,
    required this.onHomeTabSelected,
    required this.selectedBottomIndex,
    required this.calendarAvailable,
    required this.meetingsActive,
    required this.onMeetingsSelected,
    required this.collapsed,
    required this.onCollapsedChanged,
    required this.onBottomNavSelected,
    required this.badgeCounts,
    required this.child,
  });

  final List<HomeTabEntry> tabs;
  final ValueListenable<int> homeTabIndex;
  final ValueListenable<int> bottomNavIndex;
  final ValueChanged<int> onHomeTabSelected;
  final int selectedBottomIndex;
  final bool calendarAvailable;
  final bool meetingsActive;
  final VoidCallback onMeetingsSelected;
  final bool collapsed;
  final ValueChanged<bool> onCollapsedChanged;
  final ValueChanged<int> onBottomNavSelected;
  final Map<HomeTab, int> badgeCounts;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: homeTabIndex,
      builder: (context, selectedIndex, _) {
        if (tabs.isEmpty) {
          return child;
        }
        assert(
          selectedBottomIndex >= 0 &&
              selectedBottomIndex < HomeDestination.values.length,
          'Invalid primary destination',
        );
        final bool profileActive =
            !meetingsActive &&
            selectedBottomIndex == HomeDestination.settings.index;
        final bool calendarActive =
            !meetingsActive &&
            HomeDestination.values[selectedBottomIndex].isCalendar;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HomeShellNavigationRail(
              tabs: tabs,
              selectedIndex: selectedBottomIndex == HomeDestination.drafts.index
                  ? tabs.indexWhere((tab) => tab.id == HomeTab.drafts)
                  : selectedIndex,
              homeTabIndex: homeTabIndex,
              bottomNavIndex: bottomNavIndex,
              onHomeTabSelected: onHomeTabSelected,
              collapsed: collapsed,
              calendarAvailable: calendarAvailable,
              meetingsActive: meetingsActive,
              onMeetingsSelected: onMeetingsSelected,
              calendarActive: calendarActive,
              profileActive: profileActive,
              onBottomNavSelected: onBottomNavSelected,
              onCollapsedChanged: onCollapsedChanged,
              badgeCounts: badgeCounts,
            ),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

class _HomeShellNavigationRail extends StatelessWidget {
  const _HomeShellNavigationRail({
    required this.tabs,
    required this.selectedIndex,
    required this.homeTabIndex,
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
  final ValueListenable<int> homeTabIndex;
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

  void _selectHomeTab(BuildContext context, int index) {
    if (tabs[index].id == HomeTab.drafts) {
      onBottomNavSelected(HomeDestination.drafts.index);
      return;
    }
    onBottomNavSelected(0);
    onHomeTabSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    return _HomeNavigationRail(
      tabs: tabs,
      selectedIndex: selectedIndex,
      collapsed: collapsed,
      onDestinationSelected: (index) => _selectHomeTab(context, index),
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

class _TabActionGroup extends StatelessWidget {
  const _TabActionGroup({this.includePrimaryActions = false});

  final bool includePrimaryActions;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final locate = context.read;
    final actions = <Widget>[];
    if (includePrimaryActions) {
      actions.addAll([
        ChatsFilterButton(locate: locate),
        const DraftButton(compact: true),
        const ChatsAddButton(),
      ]);
    }
    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Wrap(spacing: spacing.s, runSpacing: spacing.s, children: actions);
  }
}

class _AccessibilityFindActionRailItem extends StatelessWidget {
  const _AccessibilityFindActionRailItem({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final shortcut = findActionShortcut(EnvScope.of(context).platform);
    final shortcutText = shortcutLabel(context, shortcut);
    final l10n = context.l10n;
    if (collapsed) {
      return AxiIconButton.ghost(
        iconData: LucideIcons.lifeBuoy,
        semanticLabel: l10n.accessibilityActionsShortcutTooltip(shortcutText),
        tooltip: l10n.accessibilityActionsShortcutTooltip(shortcutText),
        onPressed: () => locate<AccessibilityActionBloc>().add(
          const AccessibilityMenuOpened(),
        ),
      );
    }
    final label = l10n.accessibilityActionsLabel;
    return AxiListButton(
      collapsed: collapsed,
      collapsedIconData: LucideIcons.lifeBuoy,
      collapsedTooltip: l10n.accessibilityActionsShortcutTooltip(shortcutText),
      collapsedSemanticLabel: label,
      leading: const Icon(LucideIcons.lifeBuoy),
      child: Text(label, overflow: TextOverflow.ellipsis),
      onPressed: () => locate<AccessibilityActionBloc>().add(
        const AccessibilityMenuOpened(),
      ),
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
    final items = <Widget>[];
    items.add(_AccessibilityFindActionRailItem(collapsed: collapsed));
    if (items.isNotEmpty) {
      items.add(SizedBox(height: context.spacing.m));
    }
    items.add(
      _ProfileRailItem(
        collapsed: collapsed,
        selected: profileActive,
        onBottomNavSelected: onBottomNavSelected,
      ),
    );
    return Column(mainAxisSize: MainAxisSize.min, children: items);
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
    final sizing = context.sizing;
    final textTheme = context.textTheme;
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final avatar = SelfAxiAvatar(size: sizing.iconButtonSize);
        if (collapsed) {
          return AxiIconButton.ghost(
            iconData: LucideIcons.user,
            icon: avatar,
            tooltip: label,
            semanticLabel: label,
            selected: selected,
            onPressed: onBottomNavSelected == null
                ? null
                : () => onBottomNavSelected!(HomeDestination.settings.index),
          );
        }
        return AxiListButton(
          selected: selected,
          collapsed: collapsed,
          collapsedIconData: LucideIcons.user,
          collapsedTooltip: label,
          collapsedSemanticLabel: label,
          semanticLabel: label,
          leading: avatar,
          onPressed: onBottomNavSelected == null
              ? null
              : () => onBottomNavSelected!(HomeDestination.settings.index),
          child: Column(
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
      },
    );
  }
}

class _HomeNavigationRail extends StatefulWidget {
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
  State<_HomeNavigationRail> createState() => _HomeNavigationRailState();
}

class _HomeNavigationRailState extends State<_HomeNavigationRail> {
  int _controllerIndex = 0;

  @override
  void initState() {
    super.initState();
    _controllerIndex = widget.selectedIndex;
  }

  @override
  void didUpdateWidget(covariant _HomeNavigationRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != _controllerIndex) {
      _controllerIndex = widget.selectedIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedIndex = _controllerIndex;
    if (widget.tabs.isEmpty) {
      return const SizedBox.shrink();
    }
    return AxiNowTicker(
      interval: calendarClockTickInterval,
      builder: (context, nowListenable) {
        return ValueListenableBuilder<DateTime>(
          valueListenable: nowListenable,
          builder: (context, now, _) {
            final int calendarBadgeCount = widget.calendarAvailable
                ? context
                      .watch<CalendarBloc>()
                      .state
                      .alertBadgeCounts(now)
                      .total
                : 0;
            final calendarDestinationIndex = _calendarDestinationIndex();
            final destinations = <AxiRailDestination>[];
            for (final tab in widget.tabs) {
              destinations.add(
                AxiRailDestination(
                  icon: _tabIcon(tab.id),
                  label: tab.label,
                  badgeCount: widget.badgeCounts[tab.id] ?? 0,
                ),
              );
              if (calendarDestinationIndex != null &&
                  destinations.length == calendarDestinationIndex) {
                destinations.add(
                  AxiRailDestination(
                    icon: LucideIcons.calendarClock,
                    label: l10n.homeRailCalendar,
                    badgeCount: calendarBadgeCount,
                  ),
                );
                destinations.add(
                  AxiRailDestination(
                    icon: LucideIcons.usersRound,
                    label: l10n.meetingsTitle,
                  ),
                );
              }
            }
            assert(
              selectedIndex >= 0 && selectedIndex < widget.tabs.length,
              'selectedIndex must be within tab bounds',
            );
            final effectiveSelectedIndex =
                widget.meetingsActive && calendarDestinationIndex != null
                ? calendarDestinationIndex + 1
                : widget.calendarActive && calendarDestinationIndex != null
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
                showSelection: !widget.profileActive,
                collapsed: widget.collapsed,
                onToggleCollapse: widget.onCollapsedChanged == null
                    ? null
                    : () => widget.onCollapsedChanged!(!widget.collapsed),
                toggleExpandedTooltip: l10n.homeRailHideMenu,
                toggleCollapsedTooltip: l10n.homeRailShowMenu,
                backgroundColor: context.designMode.isRefined
                    ? context.colorScheme.card
                    : context.colorScheme.background,
                footer: _HomeNavigationRailFooter(
                  collapsed: widget.collapsed,
                  profileActive: widget.profileActive,
                  onBottomNavSelected: widget.onBottomNavSelected,
                ),
                onDestinationSelected: (index) {
                  final calendarIndex = _calendarDestinationIndex();
                  if (calendarIndex != null && index == calendarIndex) {
                    widget.onCalendarSelected();
                    return;
                  }
                  if (calendarIndex != null && index == calendarIndex + 1) {
                    widget.onMeetingsSelected();
                    return;
                  }
                  final tabIndex = _tabIndexForDestination(
                    index,
                    calendarIndex,
                  );
                  if (tabIndex == null) return;
                  setState(() => _controllerIndex = tabIndex);
                  widget.onDestinationSelected(tabIndex);
                },
              ),
            );
          },
        );
      },
    );
  }

  int? _calendarDestinationIndex() {
    if (!widget.calendarAvailable) return null;
    return widget.tabs.length;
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
      return LucideIcons.messagesSquare;
    case HomeTab.unknownSenders:
      return LucideIcons.inbox;
    case HomeTab.contacts:
      return LucideIcons.users;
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
