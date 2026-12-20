// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';

import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/view/month/calendar_month_view.dart';
import 'package:axichat/src/calendar/view/month/day_event_editor.dart';

class CalendarMonthHost<B extends BaseCalendarBloc> extends StatelessWidget {
  const CalendarMonthHost({
    super.key,
    required this.state,
    required this.compactGrid,
    required this.useMobileLayout,
    required this.onEvent,
  });

  final CalendarState state;
  final bool compactGrid;
  final bool useMobileLayout;
  final ValueChanged<CalendarEvent> onEvent;

  @override
  Widget build(BuildContext context) {
    final viewport = _MonthViewport.forAnchor(state.selectedDate);
    final visibleEvents = state.dayEventsInRange(viewport.start, viewport.end);
    return CalendarMonthView(
      state: state,
      visibleEvents: visibleEvents,
      compactGrid: compactGrid,
      useMobileLayout: useMobileLayout,
      onDateSelected: (DateTime date) =>
          onEvent(CalendarEvent.dateSelected(date: date)),
      onOpenDay: (DateTime date) =>
          onEvent(CalendarEvent.dayViewSelected(date: date)),
      onCreateEvent: (DateTime date) =>
          _openComposer(context, initialDate: date),
      onEditEvent: (DayEvent event) => _openComposer(
        context,
        initialDate: event.normalizedStart,
        existing: event,
      ),
    );
  }

  Future<void> _openComposer(
    BuildContext context, {
    required DateTime initialDate,
    DayEvent? existing,
  }) async {
    onEvent(CalendarEvent.dateSelected(date: initialDate));
    final editSeries =
        existing?.recurrence != null && !existing!.recurrence!.isNone;
    final persistedEvent = existing == null
        ? null
        : state.model.resolveDayEventEditorTarget(
            existing,
            editSeries: editSeries,
          );
    if (existing != null && persistedEvent == null) return;
    final result = await showDayEventEditor<B>(
      context: context,
      initialDate: initialDate,
      existing: persistedEvent,
      editSeries: editSeries,
      calendarState: state,
    );
    if (result == null) {
      return;
    }
    if (result.deleted && persistedEvent != null) {
      onEvent(CalendarEvent.dayEventDeleted(eventId: persistedEvent.id));
      return;
    }
    final draft = result.draft;
    if (draft == null) {
      return;
    }

    if (persistedEvent == null) {
      onEvent(
        CalendarEvent.dayEventAdded(
          title: draft.title,
          startDate: draft.startDate,
          endDate: draft.endDate,
          description: draft.description,
          reminders: draft.reminders,
          icsMeta: draft.icsMeta,
        ),
      );
      return;
    }

    final updated = persistedEvent.normalizedCopy(
      title: draft.title,
      startDate: draft.startDate,
      endDate: draft.endDate,
      description: draft.description,
      reminders: draft.reminders,
      icsMeta: draft.icsMeta,
      modifiedAt: DateTime.now(),
    );
    onEvent(CalendarEvent.dayEventUpdated(event: updated));
  }
}

class _MonthViewport {
  const _MonthViewport({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  factory _MonthViewport.forAnchor(DateTime anchor) {
    final monthStart = DateTime(anchor.year, anchor.month, 1);
    final leading = DateUtils.addDaysToDate(
      monthStart,
      DateTime.monday - monthStart.weekday,
    );
    final monthEnd = DateTime(anchor.year, anchor.month + 1, 0);
    final trailing = DateUtils.addDaysToDate(
      monthEnd,
      DateTime.sunday - monthEnd.weekday,
    );
    return _MonthViewport(start: leading, end: trailing);
  }
}
