// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/accessibility/view/desktop_shortcuts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/grid/calendar_date_grid_viewport.dart';
import 'package:axichat/src/calendar/view/meeting/meetings_page.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/shell/calendar_navigation.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class CalendarMonthView extends StatefulWidget {
  const CalendarMonthView({
    super.key,
    required this.state,
    this.visibleEvents,
    required this.compactGrid,
    required this.useMobileLayout,
    required this.onDateSelected,
    required this.onOpenDay,
    required this.onCreateEvent,
    required this.onEditEvent,
  });

  final CalendarState state;
  final List<DayEvent>? visibleEvents;
  final bool compactGrid;
  final bool useMobileLayout;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<DateTime> onOpenDay;
  final ValueChanged<DateTime> onCreateEvent;
  final ValueChanged<DayEvent> onEditEvent;

  @override
  State<CalendarMonthView> createState() => _CalendarMonthViewState();
}

class _CalendarMonthViewState extends State<CalendarMonthView> {
  final Map<DateTime, FocusNode> _dateFocusNodes = <DateTime, FocusNode>{};
  final _dayButton = FocusNode(debugLabel: 'Back to day');
  final ScrollController _monthScroll = ScrollController(
    keepScrollOffset: false,
  );
  final ScrollController _weekdayScroll = ScrollController(
    keepScrollOffset: false,
  );
  final ScrollController _weekScroll = ScrollController(
    keepScrollOffset: false,
  );
  late DateTime _focusedDate;

  @override
  void initState() {
    super.initState();
    _weekdayScroll.addListener(_syncWeekScroll);
    _weekScroll.addListener(_syncWeekdayScroll);
    _focusedDate = DateUtils.dateOnly(widget.state.selectedDate);
    _synchronizeDateFocusNodes();
  }

  void _requestMonthFocus(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    if (_dayButton.parent != null &&
        _dayButton.context?.mounted == true &&
        _dayButton.context!.findRenderObject()?.attached == true &&
        _monthScroll.hasClients &&
        Scrollable.maybeOf(node.context!, axis: Axis.vertical)?.position ==
            _monthScroll.position) {
      final overlap = node.rect.bottom - _dayButton.rect.top;
      if (overlap > 0) {
        node.requestFocus();
        final position = _monthScroll.position;
        position.jumpTo(
          math.min(
            position.maxScrollExtent,
            position.pixels + overlap + context.spacing.s,
          ),
        );
        return;
      }
    }
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      node,
      alignmentPolicy: alignmentPolicy,
      alignment: alignment,
      duration: duration,
      curve: curve,
    );
  }

  void _syncWeekScroll() => _syncHorizontalScroll(_weekdayScroll, _weekScroll);

  void _syncWeekdayScroll() =>
      _syncHorizontalScroll(_weekScroll, _weekdayScroll);

  void _syncHorizontalScroll(ScrollController source, ScrollController target) {
    if (!target.hasClients || !target.position.hasContentDimensions) {
      return;
    }
    final double offset = source.offset.clamp(
      target.position.minScrollExtent,
      target.position.maxScrollExtent,
    );
    if (offset != target.offset) {
      target.jumpTo(offset);
    }
  }

  @override
  void didUpdateWidget(covariant CalendarMonthView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(
      oldWidget.state.selectedDate,
      widget.state.selectedDate,
    )) {
      final bool ownsFocus = _dateFocusNodes.values.any(
        (node) => node.hasPrimaryFocus,
      );
      _focusedDate = DateUtils.dateOnly(widget.state.selectedDate);
      _synchronizeDateFocusNodes();
      if (ownsFocus) {
        _dateFocusNodes[_focusedDate]!.requestFocus();
      }
    }
  }

  void _synchronizeDateFocusNodes() {
    final Set<DateTime> dates = _MonthGrid.forMonth(
      widget.state.selectedDate,
    ).days.toSet();
    for (final DateTime date in _dateFocusNodes.keys.toList()) {
      if (!dates.contains(date)) {
        _dateFocusNodes.remove(date)!.dispose();
      }
    }
    for (final DateTime date in dates) {
      _dateFocusNodes.putIfAbsent(
        date,
        () => FocusNode(debugLabel: 'Calendar date $date'),
      );
    }
  }

  void _focusDate(DateTime date) {
    final FocusNode? node = _dateFocusNodes[date];
    if (node == null) {
      return;
    }
    if (_focusedDate != date) {
      setState(() => _focusedDate = date);
    }
    node.requestFocus();
  }

  void _moveMonth(DateTime date, int offset) {
    final DateTime month = DateTime(
      widget.state.selectedDate.year,
      widget.state.selectedDate.month + offset,
    );
    final int lastDay = DateUtils.getDaysInMonth(month.year, month.month);
    widget.onDateSelected(
      DateTime(month.year, month.month, date.day.clamp(1, lastDay)),
    );
  }

  KeyEventResult _handleDateKey(DateTime date, KeyEvent event) {
    if (!_dateFocusNodes[date]!.hasPrimaryFocus ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    if (DesktopShortcuts.handle(context, event, {
      DesktopCommand.previous: () => _moveMonth(date, -1),
      DesktopCommand.next: () => _moveMonth(date, 1),
    })) {
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        widget.onDateSelected(date);
      }
      return KeyEventResult.handled;
    }
    final int? dayOffset = switch (key) {
      LogicalKeyboardKey.arrowLeft =>
        Directionality.of(context) == TextDirection.ltr ? -1 : 1,
      LogicalKeyboardKey.arrowRight =>
        Directionality.of(context) == TextDirection.ltr ? 1 : -1,
      LogicalKeyboardKey.arrowUp => -DateTime.daysPerWeek,
      LogicalKeyboardKey.arrowDown => DateTime.daysPerWeek,
      LogicalKeyboardKey.home => DateTime.monday - date.weekday,
      LogicalKeyboardKey.end => DateTime.sunday - date.weekday,
      _ => null,
    };
    if (dayOffset == null) {
      return KeyEventResult.ignored;
    }
    _focusDate(DateTime(date.year, date.month, date.day + dayOffset));
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _dayButton.dispose();
    _monthScroll.dispose();
    _weekdayScroll.dispose();
    _weekScroll.dispose();
    for (final FocusNode node in _dateFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final DateTime monthAnchor = widget.state.selectedDate;
    final _MonthGrid grid = _MonthGrid.forMonth(monthAnchor);
    final Map<DateTime, List<DayEvent>> eventsByDate = _eventsForGrid(
      grid,
      widget.visibleEvents,
    );
    final Map<DateTime, List<MeetingOccurrence>> meetingsByDate =
        _meetingsForGrid(grid);
    final ShadColorScheme colors = context.colorScheme;
    final BorderSide border = BorderSide(
      color: colors.border.withValues(alpha: 0.35),
    );
    final CalendarResponsiveSpec spec = ResponsiveHelper.spec(context);
    final bool chatCalendar =
        widget.compactGrid && spec.sizeClass != CalendarSizeClass.expanded;
    final Border gridBorder = chatCalendar
        ? Border(
            right: BorderSide(color: border.color),
            bottom: BorderSide(color: border.color),
          )
        : Border(
            left: BorderSide(color: border.color),
            right: BorderSide(color: border.color),
            bottom: BorderSide(color: border.color),
          );

    return FocusRegion(
      role: FocusRegionRole.content,
      label: MaterialLocalizations.of(context).formatMonthYear(monthAnchor),
      initialFocusNode: _dateFocusNodes[_focusedDate],
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(
          requestFocusCallback: _requestMonthFocus,
        ),
        child: Container(
          decoration: BoxDecoration(color: colors.card, border: gridBorder),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final dates = MaterialLocalizations.of(context);
                  final addLabel =
                      '${l10n.calendarDayEventsAdd} ${dates.formatMediumDate(_focusedDate)}';
                  void addEvent() => widget.onCreateEvent(_focusedDate);
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.m,
                      vertical: context.spacing.xs,
                    ),
                    child: AxiAdaptiveRow(
                      allowLeadingWrap: true,
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              dates.formatMonthYear(monthAnchor),
                              style: context.textTheme.sectionTitle,
                            ),
                          ),
                          SizedBox(width: context.spacing.s),
                          AxiIconButton.ghost(
                            iconData: Icons.chevron_left,
                            semanticLabel: l10n.calendarPreviousUnit(
                              l10n.calendarViewMonth,
                            ),
                            tooltip: l10n.calendarPreviousUnit(
                              l10n.calendarViewMonth,
                            ),
                            onPressed: () => widget.onDateSelected(
                              shiftedCalendarDate(widget.state, -1),
                            ),
                          ),
                          AxiIconButton.ghost(
                            iconData: Icons.chevron_right,
                            semanticLabel: l10n.calendarNextUnit(
                              l10n.calendarViewMonth,
                            ),
                            tooltip: l10n.calendarNextUnit(
                              l10n.calendarViewMonth,
                            ),
                            onPressed: () => widget.onDateSelected(
                              shiftedCalendarDate(widget.state, 1),
                            ),
                          ),
                        ],
                      ),
                      trailing:
                          constraints.maxWidth >=
                              context.sizing.calendarMonthOverviewBreakpoint
                          ? AxiButton.secondary(
                              leading: Icon(
                                Icons.add,
                                size: context.sizing.menuItemIconSize,
                              ),
                              tooltip: addLabel,
                              semanticLabel: addLabel,
                              onPressed: addEvent,
                              child: Text(l10n.calendarDayEventsAdd),
                            )
                          : AxiIconButton.secondary(
                              iconData: Icons.add,
                              tooltip: addLabel,
                              semanticLabel: addLabel,
                              onPressed: addEvent,
                            ),
                    ),
                  );
                },
              ),
              Divider(
                height: context.borderSide.width,
                color: context.borderSide.color,
                thickness: context.borderSide.width,
                indent: 0,
                endIndent: 0,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final EdgeInsets contentInset = EdgeInsets.symmetric(
                      horizontal: context.spacing.m,
                    );
                    final sizing = context.sizing;
                    final dayLabel = l10n.calendarBackToDayView;
                    final dayStyle = context.textTheme.label.strong;
                    var dayClearance = 0.0;
                    if (widget.useMobileLayout) {
                      final padding = AxiButtonSize.regular.padding(
                        context.spacing,
                      );
                      final label =
                          TextPainter(
                            text: TextSpan(text: dayLabel, style: dayStyle),
                            textDirection: Directionality.of(context),
                            textScaler: MediaQuery.textScalerOf(context),
                          )..layout(
                            maxWidth: math.max(
                              0,
                              constraints.maxWidth -
                                  contentInset.horizontal -
                                  padding.horizontal,
                            ),
                          );
                      dayClearance =
                          context.spacing.m * 2 +
                          math.max(
                            sizing.buttonHeightRegular,
                            label.height + padding.vertical,
                          );
                      label.dispose();
                    }
                    final cellMinHeight =
                        ((constraints.maxHeight -
                                    dayClearance -
                                    sizing.calendarWeekHeaderHeight) /
                                grid.weeks.length)
                            .floorToDouble()
                            .clamp(
                              sizing.iconButtonTapTarget,
                              sizing.calendarMonthCellMinHeight,
                            );
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomScrollView(
                          key: ValueKey(
                            DateTime(monthAnchor.year, monthAnchor.month),
                          ),
                          controller: _monthScroll,
                          slivers: [
                            if (constraints.maxWidth <
                                context.sizing.calendarMonthOverviewBreakpoint)
                              SliverPadding(
                                padding: contentInset,
                                sliver: _CompactMonthGrid(
                                  grid: grid,
                                  state: widget.state,
                                  eventsByDate: eventsByDate,
                                  meetingsByDate: meetingsByDate,
                                  focusNodes: _dateFocusNodes,
                                  focusedDate: _focusedDate,
                                  onDateFocused: _focusDate,
                                  onKeyEvent: _handleDateKey,
                                  onDateSelected: widget.onDateSelected,
                                ),
                              )
                            else
                              SliverPadding(
                                padding: widget.useMobileLayout
                                    ? contentInset
                                    : EdgeInsets.zero,
                                sliver: SliverMainAxisGroup(
                                  slivers: [
                                    PinnedHeaderSliver(
                                      child: _MonthGridViewport(
                                        controller: _weekdayScroll,
                                        child: _WeekdayHeaderRow(
                                          colors: colors,
                                        ),
                                      ),
                                    ),
                                    SliverToBoxAdapter(
                                      child: _MonthGridViewport(
                                        controller: _weekScroll,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (final week in grid.weeks)
                                              _MonthWeekRow(
                                                cellMinHeight: cellMinHeight,
                                                week: week,
                                                month: monthAnchor.month,
                                                selectedDate:
                                                    widget.state.selectedDate,
                                                focusedDate: _focusedDate,
                                                focusNodes: _dateFocusNodes,
                                                onKeyEvent: _handleDateKey,
                                                onDateFocused: _focusDate,
                                                today: widget.state.displayNow,
                                                eventsByDate: eventsByDate,
                                                meetingsByDate: meetingsByDate,
                                                onDateSelected:
                                                    widget.onDateSelected,
                                                onOpenDay: widget.onOpenDay,
                                                onEditEvent: widget.onEditEvent,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            SliverToBoxAdapter(
                              child: Divider(
                                height: context.spacing.l,
                                color: context.borderSide.color,
                                thickness: context.borderSide.width,
                                indent: 0,
                                endIndent: 0,
                              ),
                            ),
                            _MonthAgenda(
                              state: widget.state,
                              onDateSelected: widget.onDateSelected,
                              onEditEvent: widget.onEditEvent,
                            ),
                            if (widget.useMobileLayout)
                              SliverToBoxAdapter(
                                child: SizedBox(height: dayClearance),
                              ),
                          ],
                        ),
                        if (widget.useMobileLayout)
                          Padding(
                            padding: EdgeInsets.all(context.spacing.m),
                            child: Align(
                              alignment: AlignmentDirectional.bottomEnd,
                              child: AxiButton.outline(
                                focusNode: _dayButton,
                                onPressed: () => widget.onOpenDay(monthAnchor),
                                child: Text(dayLabel, style: dayStyle),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<DateTime, List<DayEvent>> _eventsForGrid(
    _MonthGrid grid,
    List<DayEvent>? suppliedEvents,
  ) {
    final Map<DateTime, List<DayEvent>> byDate = <DateTime, List<DayEvent>>{};
    final Iterable<DayEvent> sourceEvents =
        suppliedEvents ?? widget.state.dayEventsInRange(grid.start, grid.end);

    for (final DayEvent event in sourceEvents) {
      final DateTime firstDate = event.normalizedStart;
      final DateTime lastDate = event.normalizedEnd;
      DateTime cursor = firstDate.isBefore(grid.start) ? grid.start : firstDate;
      final DateTime end = lastDate.isAfter(grid.end) ? grid.end : lastDate;
      while (!cursor.isAfter(end)) {
        byDate.putIfAbsent(cursor, () => <DayEvent>[]).add(event);
        cursor = DateUtils.addDaysToDate(cursor, 1);
      }
    }

    for (final MapEntry<DateTime, List<DayEvent>> entry in byDate.entries) {
      entry.value.sort(
        (DayEvent a, DayEvent b) =>
            a.normalizedStart.compareTo(b.normalizedStart),
      );
    }
    return byDate;
  }

  Map<DateTime, List<MeetingOccurrence>> _meetingsForGrid(_MonthGrid grid) {
    final Map<DateTime, List<MeetingOccurrence>> byDate =
        <DateTime, List<MeetingOccurrence>>{};
    for (final MeetingOccurrence meeting in widget.state.meetingOccurrences) {
      final DateTime firstDate = DateTime(
        meeting.start.year,
        meeting.start.month,
        meeting.start.day,
      );
      final DateTime lastDate = DateTime(
        meeting.end.year,
        meeting.end.month,
        meeting.end.day,
      );
      DateTime cursor = firstDate.isBefore(grid.start) ? grid.start : firstDate;
      final DateTime end = lastDate.isAfter(grid.end) ? grid.end : lastDate;
      while (!cursor.isAfter(end)) {
        if (meeting.occursOn(
          cursor,
          displayTimeZone: widget.state.displayTimeZone,
        )) {
          byDate.putIfAbsent(cursor, () => <MeetingOccurrence>[]).add(meeting);
        }
        cursor = DateUtils.addDaysToDate(cursor, 1);
      }
    }
    for (final List<MeetingOccurrence> meetings in byDate.values) {
      meetings.sort(
        (MeetingOccurrence a, MeetingOccurrence b) =>
            a.start.compareTo(b.start),
      );
    }
    return byDate;
  }
}

class _MonthGrid {
  _MonthGrid._(this.start, this.end, this.weeks);

  factory _MonthGrid.forMonth(DateTime anchor) {
    final DateTime firstOfMonth = DateTime(anchor.year, anchor.month, 1);
    final DateTime lastOfMonth = DateTime(anchor.year, anchor.month + 1, 0);
    final DateTime start = DateUtils.addDaysToDate(
      firstOfMonth,
      DateTime.monday - firstOfMonth.weekday,
    );
    final DateTime end = DateUtils.addDaysToDate(
      lastOfMonth,
      DateTime.sunday - lastOfMonth.weekday,
    );

    final List<List<DateTime>> weeks = <List<DateTime>>[];
    DateTime cursor = start;
    while (!cursor.isAfter(end)) {
      final List<DateTime> week = <DateTime>[];
      for (int i = 0; i < 7; i++) {
        week.add(cursor);
        cursor = DateUtils.addDaysToDate(cursor, 1);
      }
      weeks.add(week);
    }

    return _MonthGrid._(start, end, weeks);
  }

  final DateTime start;
  final DateTime end;
  final List<List<DateTime>> weeks;

  Iterable<DateTime> get days sync* {
    for (final List<DateTime> week in weeks) {
      yield* week;
    }
  }
}

class _MonthGridViewport extends StatelessWidget {
  const _MonthGridViewport({required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => CalendarDateGridViewport(
    controller: controller,
    dateStyle: context.textTheme.small.strong,
    horizontalDatePadding: context.spacing.s * 4 + context.borderSide.width,
    verticalDatePadding: context.spacing.xs * 2,
    columnGap: 0,
    child: child,
  );
}

class _CompactMonthGrid extends StatelessWidget {
  const _CompactMonthGrid({
    required this.grid,
    required this.state,
    required this.eventsByDate,
    required this.meetingsByDate,
    required this.focusNodes,
    required this.focusedDate,
    required this.onDateFocused,
    required this.onKeyEvent,
    required this.onDateSelected,
  });

  final _MonthGrid grid;
  final CalendarState state;
  final Map<DateTime, List<DayEvent>> eventsByDate;
  final Map<DateTime, List<MeetingOccurrence>> meetingsByDate;
  final Map<DateTime, FocusNode> focusNodes;
  final DateTime focusedDate;
  final ValueChanged<DateTime> onDateFocused;
  final KeyEventResult Function(DateTime, KeyEvent) onKeyEvent;
  final ValueChanged<DateTime> onDateSelected;

  @override
  Widget build(BuildContext context) {
    return SliverList.list(
      children: [
        _WeekdayHeaderRow(colors: context.colorScheme, showDividers: false),
        for (final week in grid.weeks)
          Row(
            children: [
              for (final date in week)
                Expanded(
                  child: Focus(
                    onKeyEvent: (node, event) => onKeyEvent(date, event),
                    onFocusChange: (focused) {
                      if (focused) onDateFocused(date);
                    },
                    child: AxiButton.ghost(
                      focusNode: focusNodes[date],
                      skipTraversal: !DateUtils.isSameDay(date, focusedDate),
                      widthBehavior: AxiButtonWidth.expand,
                      padding: EdgeInsets.symmetric(
                        vertical: context.spacing.xs,
                      ),
                      selected: DateUtils.isSameDay(date, state.selectedDate),
                      semanticLabel: context.l10n.calendarMonthDateSummary(
                        MaterialLocalizations.of(context).formatFullDate(date),
                        eventsByDate[date]?.length ?? 0,
                        meetingsByDate[date]?.length ?? 0,
                      ),
                      onPressed: () => onDateSelected(date),
                      foregroundColor: date.month == state.selectedDate.month
                          ? context.colorScheme.foreground
                          : context.colorScheme.mutedForeground,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: context.spacing.xxs,
                        children: [
                          Text(
                            date.day.toString(),
                            style: DateUtils.isSameDay(date, state.displayNow)
                                ? context.textTheme.label.strong.copyWith(
                                    color: context.colorScheme.foreground,
                                  )
                                : context.textTheme.label.copyWith(
                                    color:
                                        date.month == state.selectedDate.month
                                        ? context.colorScheme.foreground
                                        : context.colorScheme.mutedForeground,
                                  ),
                          ),
                          SizedBox(
                            width: context.sizing.calendarMonthActivitySize,
                            height: context.sizing.calendarMonthActivitySize,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    eventsByDate[date]?.isNotEmpty == true ||
                                        meetingsByDate[date]?.isNotEmpty == true
                                    ? context.colorScheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _MonthAgenda extends StatelessWidget {
  const _MonthAgenda({
    required this.state,
    required this.onDateSelected,
    required this.onEditEvent,
  });

  final CalendarState state;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<DayEvent> onEditEvent;

  @override
  Widget build(BuildContext context) {
    final days = state.monthEventDays;
    final spacing = context.spacing;
    final gutter = EnvScope.maybeOf(context)?.isDesktopPlatform == true
        ? 0.0
        : spacing.s;
    final rowContentInset = spacing.m - gutter;
    final EdgeInsets rowPadding = EdgeInsets.symmetric(
      horizontal: rowContentInset,
      vertical: spacing.s,
    );
    final agendaRows = SliverList.list(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            rowContentInset,
            0,
            rowContentInset,
            spacing.s,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.spacing.xs,
            children: [
              Semantics(
                header: true,
                child: Text(
                  context.l10n.calendarMonthAgendaTitle,
                  style: context.textTheme.sectionTitle,
                ),
              ),
              Text(
                context.l10n.calendarMonthAgendaDescription,
                style: context.textTheme.muted,
              ),
            ],
          ),
        ),
        if (days.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: rowContentInset,
              vertical: spacing.m,
            ),
            child: Text(
              context.l10n.calendarMonthEmpty,
              style: context.textTheme.muted,
            ),
          ),
        for (final day in days) ...[
          AxiListButton(
            padding: rowPadding,
            onPressed: () => onDateSelected(day.date),
            selected: DateUtils.isSameDay(day.date, state.selectedDate),
            child: Text(
              MaterialLocalizations.of(context).formatFullDate(day.date),
              style: context.textTheme.sectionTitle,
            ),
          ),
          for (final event in day.events)
            AxiListButton(
              padding: rowPadding,
              onPressed: () => onEditEvent(event),
              leading: Icon(
                Icons.event_outlined,
                size: context.sizing.menuItemIconSize,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: context.spacing.xs,
                children: [
                  Text(
                    event.title,
                    style: context.textTheme.label.strong.copyWith(
                      color: context.colorScheme.foreground,
                    ),
                  ),
                  Text(
                    context.l10n.meetingAllDayLabel,
                    style: context.textTheme.metadata,
                  ),
                ],
              ),
            ),
          for (final meeting in day.meetings)
            AxiListButton(
              padding: rowPadding,
              onPressed: () =>
                  showMeetingDetailsPage(context, meeting: meeting.details),
              leading: Icon(
                Icons.groups_outlined,
                size: context.sizing.menuItemIconSize,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: context.spacing.xs,
                children: [
                  Text(
                    meeting.title,
                    style: context.textTheme.label.strong.copyWith(
                      color: context.colorScheme.foreground,
                    ),
                  ),
                  Text(
                    meeting.isAllDay
                        ? context.l10n.meetingAllDayLabel
                        : context.l10n.commonRangeLabel(
                            TimeFormatter.formatLocalTime(
                              context,
                              meeting.start,
                            ),
                            TimeFormatter.formatLocalTime(context, meeting.end),
                          ),
                    style: context.textTheme.metadata,
                  ),
                  AccountAddressLabel(
                    address: meeting.details.localAccountAddress,
                    triggerMode: TooltipTriggerMode.longPress,
                  ),
                ],
              ),
            ),
          SizedBox(height: context.spacing.m),
        ],
      ],
    );
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: gutter),
      sliver: agendaRows,
    );
  }
}

class _WeekdayHeaderRow extends StatelessWidget {
  const _WeekdayHeaderRow({required this.colors, this.showDividers = true});

  final ShadColorScheme colors;
  final bool showDividers;

  @override
  Widget build(BuildContext context) {
    final List<String> labels =
        [
              DateTime.monday,
              DateTime.tuesday,
              DateTime.wednesday,
              DateTime.thursday,
              DateTime.friday,
              DateTime.saturday,
              DateTime.sunday,
            ]
            .map((weekday) {
              final List<String> localized = MaterialLocalizations.of(
                context,
              ).narrowWeekdays;
              return localized[weekday % localized.length];
            })
            .toList(growable: false);
    final TextStyle labelStyle = context.textTheme.sectionLabelM.copyWith(
      color: colors.mutedForeground,
    );
    final Color divider = colors.border.withValues(alpha: 0.35);
    return SizedBox(
      height: context.sizing.calendarWeekHeaderHeight,
      child: Row(
        children: labels
            .asMap()
            .entries
            .map((entry) {
              final bool showRightBorder = entry.key != labels.length - 1;
              return Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.card,
                    border: showDividers
                        ? Border(
                            right: BorderSide(
                              color: showRightBorder
                                  ? divider
                                  : Colors.transparent,
                              width: context.borderSide.width,
                            ),
                            bottom: BorderSide(
                              color: divider,
                              width: context.borderSide.width,
                            ),
                          )
                        : null,
                  ),
                  child: Center(child: Text(entry.value, style: labelStyle)),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}

class _MonthWeekRow extends StatelessWidget {
  const _MonthWeekRow({
    required this.cellMinHeight,
    required this.week,
    required this.month,
    required this.selectedDate,
    required this.focusedDate,
    required this.focusNodes,
    required this.onKeyEvent,
    required this.onDateFocused,
    required this.today,
    required this.eventsByDate,
    required this.meetingsByDate,
    required this.onDateSelected,
    required this.onOpenDay,
    required this.onEditEvent,
  });

  final double cellMinHeight;
  final List<DateTime> week;
  final int month;
  final DateTime selectedDate;
  final DateTime focusedDate;
  final Map<DateTime, FocusNode> focusNodes;
  final KeyEventResult Function(DateTime date, KeyEvent event) onKeyEvent;
  final ValueChanged<DateTime> onDateFocused;
  final DateTime today;
  final Map<DateTime, List<DayEvent>> eventsByDate;
  final Map<DateTime, List<MeetingOccurrence>> meetingsByDate;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<DateTime> onOpenDay;
  final ValueChanged<DayEvent> onEditEvent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: week
          .map(
            (DateTime day) => Expanded(
              child: _MonthDayTile(
                cellMinHeight: cellMinHeight,
                key: ValueKey(day),
                date: day,
                focusNode: focusNodes[day]!,
                skipTraversal: day != focusedDate,
                onKeyEvent: (node, event) => onKeyEvent(day, event),
                onFocused: () => onDateFocused(day),
                inMonth: day.month == month,
                isToday: _isSameDay(day, today),
                isSelected: _isSameDay(day, selectedDate),
                events:
                    eventsByDate[DateTime(day.year, day.month, day.day)] ??
                    const <DayEvent>[],
                meetings:
                    meetingsByDate[DateTime(day.year, day.month, day.day)] ??
                    const <MeetingOccurrence>[],
                onSelected: onDateSelected,
                onOpenDay: onOpenDay,
                onEditEvent: onEditEvent,
              ),
            ),
          )
          .toList(growable: false),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

class _MonthDayTile extends StatelessWidget {
  const _MonthDayTile({
    required this.cellMinHeight,
    super.key,
    required this.date,
    required this.focusNode,
    required this.skipTraversal,
    required this.onKeyEvent,
    required this.onFocused,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.events,
    required this.meetings,
    required this.onSelected,
    required this.onOpenDay,
    required this.onEditEvent,
  });

  final double cellMinHeight;
  final DateTime date;
  final FocusNode focusNode;
  final bool skipTraversal;
  final FocusOnKeyEventCallback onKeyEvent;
  final VoidCallback onFocused;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final List<DayEvent> events;
  final List<MeetingOccurrence> meetings;
  final ValueChanged<DateTime> onSelected;
  final ValueChanged<DateTime> onOpenDay;
  final ValueChanged<DayEvent> onEditEvent;

  static const int _maxVisibleEvents = 5;

  @override
  Widget build(BuildContext context) {
    final ShadColorScheme colors = context.colorScheme;
    final ShadTextTheme textTheme = context.textTheme;
    final Color gridColor = colors.border.withValues(alpha: 0.18);
    final Color background = isSelected
        ? calendarPrimaryColor.withValues(alpha: 0.16)
        : (inMonth ? colors.card : colors.muted.withValues(alpha: 0.1));
    final double contentOpacity = inMonth ? 1 : 0.22;
    final Color dayColor = isToday
        ? calendarPrimaryColor
        : (inMonth
              ? colors.foreground
              : colors.mutedForeground.withValues(alpha: 0.55));
    final bool highlightDay = isToday || isSelected;
    final Color badgeBackground = highlightDay
        ? calendarPrimaryColor.withValues(alpha: isToday ? 0.18 : 0.12)
        : Colors.transparent;
    final spacing = context.spacing;
    final EdgeInsets dayPadding = EdgeInsets.symmetric(
      horizontal: spacing.s,
      vertical: spacing.xs,
    );

    final List<MeetingOccurrence> visibleMeetings = meetings
        .take(_maxVisibleEvents)
        .toList(growable: false);
    final List<DayEvent> visibleEvents = events
        .take(_maxVisibleEvents - visibleMeetings.length)
        .toList(growable: false);
    final int overflow =
        meetings.length +
        events.length -
        visibleMeetings.length -
        visibleEvents.length;

    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final RoundedSuperellipseBorder shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(context.radii.button),
    );
    return AxiTapBounce(
      child: ShadFocusable(
        focusNode: focusNode,
        skipTraversal: skipTraversal,
        descendantsAreTraversable: false,
        canRequestFocus: true,
        includeSemantics: false,
        onKeyEvent: onKeyEvent,
        onFocusChange: (focused) {
          if (!focused || !focusNode.hasPrimaryFocus) {
            return;
          }
          onFocused();
          unawaited(Scrollable.ensureVisible(focusNode.context!));
        },
        builder: (context, focused, _) {
          return Semantics(
            label: context.l10n.calendarMonthDateSummary(
              MaterialLocalizations.of(context).formatFullDate(date),
              events.length,
              meetings.length,
            ),
            button: true,
            selected: isSelected,
            focusable: true,
            focused: focusNode.hasPrimaryFocus,
            explicitChildNodes: true,
            onTap: () => onSelected(date),
            child: Material(
              type: MaterialType.transparency,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: ShadGestureDetector(
                excludeFromSemantics: true,
                cursor: SystemMouseCursors.click,
                onTap: () => onSelected(date),
                child: Container(
                  constraints: BoxConstraints(minHeight: cellMinHeight),
                  decoration: BoxDecoration(
                    color: background,
                    border: Border(
                      right: BorderSide(color: gridColor),
                      bottom: BorderSide(color: gridColor),
                    ),
                  ),
                  foregroundDecoration: !focused
                      ? null
                      : desktop
                      ? ShapeDecoration(
                          shape: shape.copyWith(
                            side: context.borderSide.copyWith(
                              color: colors.ring,
                            ),
                          ),
                        )
                      : BoxDecoration(
                          border: Border.fromBorderSide(
                            context.borderSide.copyWith(color: colors.ring),
                          ),
                        ),
                  padding: EdgeInsets.all(context.spacing.s),
                  child: Opacity(
                    opacity: contentOpacity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: dayPadding,
                              decoration: BoxDecoration(
                                color: badgeBackground,
                                borderRadius: BorderRadius.circular(
                                  desktop
                                      ? context.radii.buttonSm
                                      : context.radii.container,
                                ),
                              ),
                              child: ExcludeSemantics(
                                child: Text(
                                  date.day.toString(),
                                  style: textTheme.small.strong.copyWith(
                                    color: dayColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: spacing.xs),
                        ...visibleMeetings.map(
                          (MeetingOccurrence meeting) => _MeetingBullet(
                            meeting: meeting,
                            onTap: () => showMeetingDetailsPage(
                              context,
                              meeting: meeting.details,
                            ),
                          ),
                        ),
                        ...visibleEvents.map(
                          (DayEvent event) => _DayEventBullet(
                            event: event,
                            onTap: () => onEditEvent(event),
                            dimmed: !inMonth,
                          ),
                        ),
                        if (overflow > 0)
                          Padding(
                            padding: EdgeInsets.only(top: spacing.xs),
                            child: AxiListButton(
                              onPressed: () => onOpenDay(date),
                              semanticLabel:
                                  context.l10n.calendarMonthViewAllEvents,
                              child: Text(
                                context.l10n.calendarMonthOverflowMore(
                                  overflow,
                                ),
                                style: textTheme.labelSm.strong.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DayEventBullet extends StatelessWidget {
  const _DayEventBullet({
    required this.event,
    required this.onTap,
    this.dimmed = false,
  });

  final DayEvent event;
  final VoidCallback onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final ShadColorScheme colors = context.colorScheme;
    final ShadTextTheme textTheme = context.textTheme;
    final spacing = context.spacing;
    final double opacity = dimmed ? 0.6 : 1;
    final String actionLabel =
        event.recurrence != null && !event.recurrence!.isNone
        ? '${event.title} — ${context.l10n.calendarDayEventEditSeries}'
        : event.title;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final label = Row(
      crossAxisAlignment: desktop
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Container(
          width: spacing.s,
          height: spacing.s,
          decoration: BoxDecoration(
            color: colors.primary,
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(width: spacing.s),
        Expanded(
          child: Text(
            actionLabel,
            maxLines: 2,
            textAlign: TextAlign.start,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSm.strong.copyWith(color: colors.foreground),
          ),
        ),
      ],
    );
    return Opacity(
      opacity: opacity,
      child: Padding(
        padding: EdgeInsets.only(bottom: spacing.xxs),
        child: desktop
            ? AxiButton.ghost(
                size: AxiButtonSize.sm,
                widthBehavior: AxiButtonWidth.expand,
                onPressed: onTap,
                semanticLabel: actionLabel,
                child: label,
              )
            : AxiButtonInteraction(
                enabled: true,
                busy: false,
                semanticLabel: actionLabel,
                onPressed: onTap,
                child: AxiTapBounce(
                  child: Material(
                    type: MaterialType.transparency,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(
                        context.radii.squircle,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ShadGestureDetector(
                      excludeFromSemantics: true,
                      cursor: SystemMouseCursors.click,
                      behavior: HitTestBehavior.opaque,
                      onTap: onTap,
                      child: Container(
                        width: double.infinity,
                        constraints: BoxConstraints(
                          minHeight: context.sizing.calendarMonthEventMinHeight,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: spacing.xs,
                          vertical: spacing.xxs,
                        ),
                        alignment: Alignment.centerLeft,
                        child: label,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _MeetingBullet extends StatelessWidget {
  const _MeetingBullet({required this.meeting, required this.onTap});

  final MeetingOccurrence meeting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.xxs),
      child: LayoutBuilder(
        builder: (context, constraints) => AxiButton.ghost(
          onPressed: onTap,
          widthBehavior: AxiButtonWidth.expand,
          size: desktop ? AxiButtonSize.sm : AxiButtonSize.regular,
          padding: desktop
              ? AxiButtonSize.sm.padding(context.spacing)
              : EdgeInsets.symmetric(
                  horizontal: context.spacing.xs,
                  vertical: context.spacing.xxs,
                ),
          semanticLabel: meeting.title,
          tooltip: meeting.title,
          leading: constraints.maxWidth < context.sizing.iconButtonTapTarget
              ? null
              : Icon(
                  Icons.groups_outlined,
                  size: context.sizing.menuItemIconSize,
                ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              meeting.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.labelSm.strong,
            ),
          ),
        ),
      ),
    );
  }
}
