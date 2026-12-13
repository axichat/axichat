// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/home/view/home_screen.dart';

class _NexusTabBar extends StatelessWidget {
  const _NexusTabBar({
    required this.tabs,
    required this.badgeCounts,
    required this.selectedIndex,
  });

  final List<HomeTabEntry> tabs;
  final Map<HomeTab, int> badgeCounts;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) => AxiContentTabBar(
    surfaceKey: const ValueKey<String>('home-nexus-tabs-surface'),
    alignment: TabAlignment.center,
    labels: [for (final tab in tabs) tab.label],
    badgeCounts: [for (final tab in tabs) badgeCounts[tab.id] ?? 0],
    badgeKeys: [
      for (final tab in tabs) ValueKey<String>('home-tab-badge-${tab.id.name}'),
    ],
    selectedIndex: selectedIndex,
  );
}

class _HomeShellBottomBar extends StatefulWidget {
  const _HomeShellBottomBar({
    required this.calendarBottomDragSession,
    required this.homeBadgeCount,
    required this.selectedBottomIndex,
    required this.onBottomNavSelected,
    required this.calendarAvailable,
  });

  final ValueNotifier<CalendarBottomDragSession?> calendarBottomDragSession;
  final int homeBadgeCount;
  final int selectedBottomIndex;
  final ValueChanged<int> onBottomNavSelected;
  final bool calendarAvailable;

  @override
  State<_HomeShellBottomBar> createState() => _HomeShellBottomBarState();
}

class _HomeShellBottomBarState extends State<_HomeShellBottomBar> {
  final GlobalKey _bottomNavBarKey = GlobalKey(
    debugLabel: 'home-bottom-nav-bar',
  );
  final GlobalKey _scheduleTargetKey = GlobalKey(
    debugLabel: 'bottom-schedule-target',
  );
  final GlobalKey _tasksTargetKey = GlobalKey(
    debugLabel: 'bottom-tasks-target',
  );
  final GlobalKey _cancelBucketKey = GlobalKey(
    debugLabel: 'home-bottom-nav-cancel-bucket',
  );
  Timer? _calendarDragSwitchTimer;
  int? _hoveredCalendarTargetTab;
  bool _cancelBucketHovering = false;
  final Object _bottomBarDragHoverToken = Object();
  CalendarTaskOffGridDragController? _offGridDragController;

  @override
  void initState() {
    super.initState();
    widget.calendarBottomDragSession.addListener(_handleCalendarDragSignal);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final CalendarTaskOffGridDragController offGridDragController = context
        .read<CalendarTaskOffGridDragController>();
    if (_offGridDragController != offGridDragController) {
      _offGridDragController?.setRegionActive(
        region: CalendarTaskOffGridDragRegion.compactBottomBar,
        token: _bottomBarDragHoverToken,
        isActive: false,
      );
      _offGridDragController = offGridDragController;
      if (_cancelBucketHovering) {
        _offGridDragController?.setRegionActive(
          region: CalendarTaskOffGridDragRegion.compactBottomBar,
          token: _bottomBarDragHoverToken,
          isActive: true,
        );
      }
    }
    _handleCalendarDragSignal();
  }

  @override
  void didUpdateWidget(covariant _HomeShellBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.calendarBottomDragSession !=
        widget.calendarBottomDragSession) {
      oldWidget.calendarBottomDragSession.removeListener(
        _handleCalendarDragSignal,
      );
      widget.calendarBottomDragSession.addListener(_handleCalendarDragSignal);
    }
    _handleCalendarDragSignal();
  }

  @override
  void dispose() {
    widget.calendarBottomDragSession.removeListener(_handleCalendarDragSignal);
    _cancelCalendarDragSwitchTimer();
    _setBottomDragHovering(false);
    super.dispose();
  }

  void _setBottomDragHovering(bool isHovering) {
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.compactBottomBar,
      token: _bottomBarDragHoverToken,
      isActive: isHovering,
    );
  }

  int _clampBottomNavIndex(int index) =>
      index.clamp(0, HomeDestination.values.length - 1).toInt();

  int _calendarTargetToBottomNavIndex(int calendarTabIndex) =>
      HomeDestination.forCalendarTab(calendarTabIndex).index;

  CalendarAlertBadgeBucket? _calendarAlertBucketForBottomNavIndex(int index) =>
      switch (HomeDestination.values[_clampBottomNavIndex(index)]) {
        HomeDestination.grid => CalendarAlertBadgeBucket.scheduled,
        HomeDestination.sidebar => CalendarAlertBadgeBucket.unscheduled,
        _ => null,
      };

  void _acknowledgeCalendarAlertsForBottomNavIndex(int index, DateTime now) {
    if (!widget.calendarAvailable) {
      return;
    }
    final CalendarAlertBadgeBucket? bucket =
        _calendarAlertBucketForBottomNavIndex(index);
    if (bucket == null) {
      return;
    }
    context.read<CalendarBloc>().add(
      CalendarEvent.alertBadgesAcknowledged(bucket: bucket, now: now),
    );
  }

  void _setBottomNavIndex(int index, {DateTime? now}) {
    assert(index >= 0 && index < HomeDestination.values.length);
    if (index < 0 || index >= HomeDestination.values.length) {
      return;
    }
    _acknowledgeCalendarAlertsForBottomNavIndex(index, now ?? DateTime.now());
    widget.onBottomNavSelected(index);
    if (index != 0) {
      return;
    }
    _HomeShellScope.maybeOf(context)?.setHomeTabIndex(0);
  }

  int? _normalizeCalendarTabIndex(int? value) {
    if (value == null) {
      return null;
    }
    if (value == 0 || value == 1) {
      return value;
    }
    return null;
  }

  Rect? _calendarTabRectForIndex(int index) {
    final key = switch (index) {
      0 => _scheduleTargetKey,
      1 => _tasksTargetKey,
      _ => throw ArgumentError.value(index, 'index'),
    };
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Rect? _bottomNavBarRect() {
    final BuildContext? navContext = _bottomNavBarKey.currentContext;
    final RenderBox? box = navContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return null;
    }
    final Size size = box.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return null;
    }
    final Offset origin = box.localToGlobal(Offset.zero);
    return origin & size;
  }

  Rect? _cancelBucketRect() {
    final BuildContext? bucketContext = _cancelBucketKey.currentContext;
    final RenderBox? box = bucketContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return null;
    }
    final Size size = box.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return null;
    }
    final Offset origin = box.localToGlobal(Offset.zero);
    return origin & size;
  }

  void _cancelCalendarDragSwitchTimer() {
    _calendarDragSwitchTimer?.cancel();
    _calendarDragSwitchTimer = null;
  }

  void _setHoveredCalendarTargetTab(int? targetTab) {
    if (_hoveredCalendarTargetTab == targetTab) {
      return;
    }
    _cancelCalendarDragSwitchTimer();
    if (!mounted) {
      _hoveredCalendarTargetTab = targetTab;
      return;
    }
    setState(() {
      _hoveredCalendarTargetTab = targetTab;
    });
  }

  void _setCalendarDragCleared() {
    if (_hoveredCalendarTargetTab == null) {
      return;
    }
    _cancelCalendarDragSwitchTimer();
    if (!mounted) {
      _hoveredCalendarTargetTab = null;
      return;
    }
    setState(() {
      _hoveredCalendarTargetTab = null;
    });
  }

  void _scheduleCalendarDragSwitch(int targetTab) {
    if (_hoveredCalendarTargetTab != targetTab) {
      return;
    }
    if (_calendarDragSwitchTimer?.isActive == true) {
      return;
    }
    final locate = context.read;
    _calendarDragSwitchTimer = Timer(calendarDragTabSwitchDelay, () {
      if (!mounted) {
        return;
      }
      if (_hoveredCalendarTargetTab != targetTab) {
        return;
      }
      if (widget.calendarBottomDragSession.value == null) {
        return;
      }
      final selectedIndex = _clampBottomNavIndex(widget.selectedBottomIndex);
      final openCalendar = HomeDestination.values[selectedIndex].isCalendar;
      final chatsState = locate<ChatsCubit>().state;
      final chatCalendarActive =
          chatsState.openJid != null && chatsState.openChatRoute.isCalendar;
      if (!widget.calendarAvailable || (!openCalendar && !chatCalendarActive)) {
        return;
      }
      _setBottomNavIndex(_calendarTargetToBottomNavIndex(targetTab));
      setState(() {
        _hoveredCalendarTargetTab = null;
      });
      _cancelCalendarDragSwitchTimer();
    });
  }

  void _handleCalendarDragSignal() {
    if (!mounted) {
      return;
    }
    final CalendarBottomDragSession? dragSession =
        widget.calendarBottomDragSession.value;
    if (dragSession == null) {
      _cancelBucketHovering = false;
      _setBottomDragHovering(false);
      _setCalendarDragCleared();
      return;
    }
    final int selectedIndex = _clampBottomNavIndex(widget.selectedBottomIndex);
    final int? sourceTab =
        _normalizeCalendarTabIndex(dragSession.sourceTab) ??
        HomeDestination.values[selectedIndex].calendarTab;
    if (sourceTab == null) {
      _cancelBucketHovering = false;
      _setBottomDragHovering(false);
      _setCalendarDragCleared();
      return;
    }
    final bool openCalendar = HomeDestination.values[selectedIndex].isCalendar;
    final locate = context.read;
    final chatsState = locate<ChatsCubit>().state;
    final chatCalendarActive =
        chatsState.openJid != null && chatsState.openChatRoute.isCalendar;
    if (!widget.calendarAvailable || (!openCalendar && !chatCalendarActive)) {
      _cancelBucketHovering = false;
      _setBottomDragHovering(false);
      _setHoveredCalendarTargetTab(null);
      return;
    }
    final Offset? pointer = dragSession.pointer;
    if (pointer == null) {
      _cancelBucketHovering = false;
      _setBottomDragHovering(false);
      _setHoveredCalendarTargetTab(null);
      return;
    }
    final Rect? cancelBucketRect = _cancelBucketRect();
    final bool cancelBucketHovering =
        cancelBucketRect != null && cancelBucketRect.contains(pointer);
    if (_cancelBucketHovering != cancelBucketHovering) {
      setState(() {
        _cancelBucketHovering = cancelBucketHovering;
      });
    }
    final Rect? bottomNavBarRect = _bottomNavBarRect();
    final bool bottomNavHovering =
        bottomNavBarRect != null && bottomNavBarRect.contains(pointer);
    final int targetTab = sourceTab == 0 ? 1 : 0;
    final Rect? targetRect = _calendarTabRectForIndex(targetTab);
    if (targetRect == null) {
      _setBottomDragHovering(cancelBucketHovering || bottomNavHovering);
      _setHoveredCalendarTargetTab(null);
      return;
    }
    final Rect hitRect = targetRect.inflate(context.spacing.s);
    _setBottomDragHovering(cancelBucketHovering || bottomNavHovering);
    if (!hitRect.contains(pointer)) {
      _setHoveredCalendarTargetTab(null);
      return;
    }
    _setHoveredCalendarTargetTab(targetTab);
    _scheduleCalendarDragSwitch(targetTab);
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final colors = context.colorScheme;
    final chatsState = context.watch<ChatsCubit>().state;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomViewPadding = MediaQuery.viewPaddingOf(context).bottom;
    return AxiNowTicker(
      interval: calendarClockTickInterval,
      builder: (context, nowListenable) {
        return CalendarAlertBadgeBuilder(
          clock: nowListenable,
          calendar: widget.calendarAvailable
              ? context.watch<CalendarBloc>().state
              : null,
          builder: (context, now, alertBadgeCounts) {
            final badges = {
              for (final (destination, count) in [
                (HomeDestination.home, widget.homeBadgeCount),
                (HomeDestination.grid, alertBadgeCounts.scheduled),
                (HomeDestination.sidebar, alertBadgeCounts.unscheduled),
              ])
                if (count > 0)
                  destination: AxiCountBadgeMetrics.resolve(
                    context,
                    count: count,
                  ),
            };
            return DecoratedBox(
              decoration: BoxDecoration(
                color: colors.card,
                border: Border(top: context.borderSide),
              ),
              child: SafeArea(
                top: false,
                maintainBottomViewPadding: true,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(top: spacing.s),
                  child: ValueListenableBuilder<CalendarBottomDragSession?>(
                    valueListenable: widget.calendarBottomDragSession,
                    builder: (context, dragSession, _) {
                      final int safeSelectedIndex = _clampBottomNavIndex(
                        widget.selectedBottomIndex,
                      );
                      final bool openCalendar =
                          HomeDestination.values[safeSelectedIndex].isCalendar;
                      final bool chatCalendarActive =
                          chatsState.openJid != null &&
                          chatsState.openChatRoute.isCalendar;
                      final int safeCalendarTab =
                          HomeDestination
                              .values[safeSelectedIndex]
                              .calendarTab ??
                          0;
                      final bool calendarDisabled = !widget.calendarAvailable;
                      final Color disabledColor = colors.mutedForeground
                          .withValues(alpha: 0.45);
                      final homeColor = safeSelectedIndex == 0
                          ? colors.foreground
                          : colors.mutedForeground;
                      final scheduleColor = calendarDisabled
                          ? disabledColor
                          : safeSelectedIndex == HomeDestination.grid.index
                          ? colors.foreground
                          : colors.mutedForeground;
                      final tasksColor = calendarDisabled
                          ? disabledColor
                          : safeSelectedIndex == HomeDestination.sidebar.index
                          ? colors.foreground
                          : colors.mutedForeground;
                      final int? dragSourceTab = dragSession == null
                          ? null
                          : _normalizeCalendarTabIndex(dragSession.sourceTab) ??
                                safeCalendarTab;
                      final bool dragHintActive =
                          widget.calendarAvailable &&
                          (openCalendar || chatCalendarActive) &&
                          dragSourceTab != null;
                      final bool scheduleSwitchHintActive =
                          dragHintActive && dragSourceTab == 1;
                      final bool tasksSwitchHintActive =
                          dragHintActive && dragSourceTab == 0;
                      final avatar = SelfAxiAvatar(
                        size: sizing.iconButtonIconSize,
                      );
                      final navBar = GNav(
                        key: _bottomNavBarKey,
                        selectedIndex: safeSelectedIndex,
                        duration: baseAnimationDuration,
                        haptic: true,
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        tabMargin: EdgeInsets.symmetric(
                          horizontal: spacing.xxs,
                        ),
                        tabBorderRadius: context.radii.squircle,
                        curve: Curves.easeInOutCubic,
                        gap: spacing.s,
                        iconSize: sizing.iconButtonIconSize,
                        color: colors.mutedForeground,
                        activeColor: colors.foreground,
                        textStyle: context.textTheme.small.strong,
                        tabBackgroundColor: colors.secondary.withValues(
                          alpha: context.motion.tapHoverAlpha,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: spacing.s,
                          vertical: spacing.s,
                        ),
                        onTabChange: (index) {
                          assert(
                            index >= 0 && index < HomeDestination.values.length,
                          );
                          if (index == safeSelectedIndex &&
                              _HomeShellScope.maybeOf(
                                    context,
                                  )?.homeBranchActive ==
                                  true) {
                            return;
                          }
                          if (!widget.calendarAvailable &&
                              HomeDestination.values[index].isCalendar) {
                            return;
                          }
                          _setBottomNavIndex(index, now: now);
                        },
                        tabs: [
                          GButton(
                            icon: LucideIcons300.house,
                            text: context.l10n.homeBottomNavHome,
                            leading: _HomeBottomNavBadgeIcon(
                              iconData: LucideIcons300.house,
                              badge: badges[HomeDestination.home],
                              color: homeColor,
                              iconSize: sizing.iconButtonIconSize,
                              badgeKey: const ValueKey<String>(
                                'home-bottom-nav-badge-home',
                              ),
                            ),
                            iconColor: colors.mutedForeground,
                            iconActiveColor: colors.foreground,
                          ),
                          GButton(
                            icon: LucideIcons300.fileText,
                            text: context.l10n.homeTabDrafts,
                            iconColor: colors.mutedForeground,
                            iconActiveColor: colors.foreground,
                          ),
                          GButton(
                            key: _scheduleTargetKey,
                            icon: LucideIcons300.calendarClock,
                            text: context.l10n.homeRailCalendar,
                            leading: AxiAttentionShake(
                              enabled: scheduleSwitchHintActive,
                              child: _HomeBottomNavBadgeIcon(
                                iconData: LucideIcons300.calendarClock,
                                badge: badges[HomeDestination.grid],
                                color: scheduleColor,
                                iconSize: sizing.iconButtonIconSize,
                              ),
                            ),
                            iconColor: calendarDisabled
                                ? disabledColor
                                : colors.mutedForeground,
                            iconActiveColor: calendarDisabled
                                ? disabledColor
                                : colors.foreground,
                          ),
                          GButton(
                            key: _tasksTargetKey,
                            icon: LucideIcons300.squareCheck,
                            text: context.l10n.calendarFragmentTaskLabel,
                            leading: AxiAttentionShake(
                              enabled: tasksSwitchHintActive,
                              child: _HomeBottomNavBadgeIcon(
                                iconData: LucideIcons300.squareCheck,
                                badge: badges[HomeDestination.sidebar],
                                color: tasksColor,
                                iconSize: sizing.iconButtonIconSize,
                              ),
                            ),
                            iconColor: calendarDisabled
                                ? disabledColor
                                : colors.mutedForeground,
                            iconActiveColor: calendarDisabled
                                ? disabledColor
                                : colors.foreground,
                          ),
                          GButton(
                            icon: LucideIcons300.user,
                            text: context.l10n.settingsButtonLabel,
                            leading: avatar,
                            iconColor: colors.mutedForeground,
                            iconActiveColor: colors.foreground,
                          ),
                        ],
                      );
                      final bool showCancelBucket = dragSession != null;
                      final Widget cancelBucket = CalendarDragCancelBucket(
                        key: _cancelBucketKey,
                        visible: showCancelBucket,
                        bottomInset: 0,
                        hovering: _cancelBucketHovering,
                        onWillAcceptWithDetails: (details) {
                          _setBottomDragHovering(true);
                          if (!_cancelBucketHovering) {
                            setState(() {
                              _cancelBucketHovering = true;
                            });
                          }
                          return true;
                        },
                        onMove: (_) {
                          _setBottomDragHovering(true);
                          if (!_cancelBucketHovering) {
                            setState(() {
                              _cancelBucketHovering = true;
                            });
                          }
                        },
                        onLeave: (_) {
                          if (_cancelBucketHovering) {
                            setState(() {
                              _cancelBucketHovering = false;
                            });
                          }
                          _handleCalendarDragSignal();
                        },
                        onAcceptWithDetails: (details) {
                          final CalendarTask restored =
                              restoreCalendarTaskFromDragPayload(details.data);
                          context.read<CalendarBloc>().add(
                            CalendarEvent.taskUpdated(task: restored),
                          );
                          widget.calendarBottomDragSession.value = null;
                          _setBottomDragHovering(false);
                          setState(() {
                            _cancelBucketHovering = false;
                          });
                        },
                      );
                      return LayoutBuilder(
                        builder: (context, barConstraints) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: spacing.xs,
                                  end: spacing.xs,
                                  bottom: showCancelBucket ? 0 : spacing.s,
                                ),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final tabs = navBar.tabs;
                                    var labelWidth = 0.0;
                                    for (final tab in tabs) {
                                      final label = TextPainter(
                                        text: TextSpan(
                                          text: tab.text,
                                          style: navBar.textStyle,
                                        ),
                                        textDirection: Directionality.of(
                                          context,
                                        ),
                                        textScaler: MediaQuery.textScalerOf(
                                          context,
                                        ),
                                      )..layout();
                                      if (label.width > labelWidth) {
                                        labelWidth = label.width;
                                      }
                                      label.dispose();
                                    }
                                    final requiredWidth =
                                        labelWidth +
                                        navBar.gap +
                                        badges.values.fold<double>(
                                          0,
                                          (width, badge) =>
                                              width +
                                              spacing.xs +
                                              badge.size.width,
                                        ) +
                                        tabs.length *
                                            (sizing.iconButtonIconSize +
                                                navBar.padding.horizontal +
                                                navBar.tabMargin.horizontal);
                                    final tabsWidget =
                                        requiredWidth <= constraints.maxWidth
                                        ? navBar
                                        : Row(
                                            key: _bottomNavBarKey,
                                            children: [
                                              for (final (index, tab)
                                                  in tabs.indexed)
                                                Expanded(
                                                  key: tab.key,
                                                  child: AxiButton.ghost(
                                                    widthBehavior:
                                                        AxiButtonWidth.expand,
                                                    padding: EdgeInsets.zero,
                                                    minTapTargetHeight: sizing
                                                        .iconButtonTapTarget,
                                                    semanticLabel: tab.text,
                                                    tooltip: tab.text,
                                                    selected:
                                                        index ==
                                                        safeSelectedIndex,
                                                    onPressed:
                                                        calendarDisabled &&
                                                            HomeDestination
                                                                .values[index]
                                                                .isCalendar
                                                        ? null
                                                        : () => navBar
                                                              .onTabChange
                                                              ?.call(index),
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child:
                                                          tab.leading ??
                                                          Icon(
                                                            tab.icon,
                                                            size:
                                                                navBar.iconSize,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          );
                                    final spaceBelowTabs =
                                        bottomViewPadding +
                                        (barConstraints.maxHeight -
                                            constraints.maxHeight);
                                    final tabsCovered =
                                        keyboardInset > spaceBelowTabs;
                                    return ExcludeFocus(
                                      excluding: tabsCovered,
                                      child: ExcludeSemantics(
                                        excluding: tabsCovered,
                                        child: tabsWidget,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            cancelBucket,
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _HomeBottomNavBadgeIcon extends StatelessWidget {
  const _HomeBottomNavBadgeIcon({
    required this.iconData,
    required this.badge,
    required this.color,
    required this.iconSize,
    this.badgeKey,
  });

  final IconData iconData;
  final AxiCountBadgeMetrics? badge;
  final Color color;
  final double iconSize;
  final Key? badgeKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: context.spacing.xs,
      children: [
        Icon(iconData, color: color, size: iconSize),
        if (badge case final metrics?)
          AxiCountBadge(key: badgeKey, count: metrics.count, metrics: metrics),
      ],
    );
  }
}
