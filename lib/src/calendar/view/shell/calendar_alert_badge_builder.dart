// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class CalendarAlertBadgeBuilder extends StatelessWidget {
  const CalendarAlertBadgeBuilder({
    super.key,
    required this.clock,
    required this.calendar,
    required this.builder,
  });

  final ValueListenable<DateTime> clock;
  final CalendarState? calendar;
  final Widget Function(BuildContext, DateTime, CalendarAlertBadgeCounts)
  builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime>(
    valueListenable: clock,
    builder: (context, now, _) =>
        _CalendarAlertBadges(calendar: calendar, now: now, builder: builder),
  );
}

class _CalendarAlertBadges extends StatefulWidget {
  const _CalendarAlertBadges({
    required this.calendar,
    required this.now,
    required this.builder,
  });

  final CalendarState? calendar;
  final DateTime now;
  final Widget Function(BuildContext, DateTime, CalendarAlertBadgeCounts)
  builder;

  CalendarAlertBadgeCounts get counts =>
      calendar?.alertBadgeCounts(now) ?? CalendarAlertBadgeCounts.empty;

  @override
  State<_CalendarAlertBadges> createState() => _CalendarAlertBadgesState();
}

class _CalendarAlertBadgesState extends State<_CalendarAlertBadges> {
  late CalendarAlertBadgeCounts _counts;

  @override
  void initState() {
    super.initState();
    _counts = widget.counts;
  }

  @override
  void didUpdateWidget(_CalendarAlertBadges oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.calendar;
    final current = widget.calendar;
    if (oldWidget.now != widget.now ||
        !identical(previous?.model, current?.model) ||
        previous?.reminderAccountAddress != current?.reminderAccountAddress ||
        previous?.reminderRules != current?.reminderRules ||
        previous?.acknowledgedCalendarAlertKeys !=
            current?.acknowledgedCalendarAlertKeys ||
        previous?.displayTimeZone != current?.displayTimeZone) {
      _counts = widget.counts;
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.now, _counts);
}
