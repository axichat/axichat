// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';

import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/view/month/calendar_month_view.dart';
import 'package:axichat/src/calendar/view/month/day_event_editor.dart';

class CalendarMonthHost<B extends BaseCalendarBloc> extends StatelessWidget {
  const CalendarMonthHost({
    super.key,
    required this.state,
    required this.compactGrid,
    required this.onEvent,
    required this.meetingSchedulingEnabled,
  });

  final CalendarState state;
  final bool compactGrid;
  final ValueChanged<CalendarEvent> onEvent;
  final bool meetingSchedulingEnabled;

  @override
  Widget build(BuildContext context) {
    final _MonthViewport viewport = _MonthViewport.forAnchor(
      state.selectedDate,
    );
    final List<DayEvent> visibleEvents = state.dayEventsInRange(
      viewport.start,
      viewport.end,
    );
    return CalendarMonthView(
      state: state,
      visibleEvents: visibleEvents,
      compactGrid: compactGrid,
      onDateSelected: (DateTime date) =>
          onEvent(CalendarEvent.dateSelected(date: date)),
      onDateActivated: (DateTime date) =>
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
    final bool editSeries =
        existing?.recurrence != null && !existing!.recurrence!.isNone;
    final DayEvent? persistedEvent = existing == null
        ? null
        : state.model.resolveDayEventEditorTarget(
            existing,
            editSeries: editSeries,
          );
    if (existing != null && persistedEvent == null) return;
    final DayEventEditorResult? result = await showDayEventEditor<B>(
      context: context,
      initialDate: initialDate,
      existing: persistedEvent,
      editSeries: editSeries,
      calendarState: state,
      meetingSchedulingEnabled: meetingSchedulingEnabled,
    );
    if (result == null) {
      return;
    }
    if (result.deleted && persistedEvent != null) {
      onEvent(CalendarEvent.dayEventDeleted(eventId: persistedEvent.id));
      return;
    }
    final DayEventDraft? draft = result.draft;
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

    final DayEvent updated = persistedEvent.normalizedCopy(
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
    final DateTime monthStart = DateTime(anchor.year, anchor.month, 1);
    final DateTime leading = DateUtils.addDaysToDate(
      monthStart,
      DateTime.monday - monthStart.weekday,
    );
    final DateTime monthEnd = DateTime(anchor.year, anchor.month + 1, 0);
    final DateTime trailing = DateUtils.addDaysToDate(
      monthEnd,
      DateTime.sunday - monthEnd.weekday,
    );
    return _MonthViewport(start: leading, end: trailing);
  }
}
