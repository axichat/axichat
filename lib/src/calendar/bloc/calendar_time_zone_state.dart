// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'calendar_time_zone_cubit.dart';

class CalendarTimeZoneState {
  const CalendarTimeZoneState({
    this.choices = const [],
    this.query = '',
    this.loadingCities = false,
  });

  final List<CalendarTimeZoneChoice> choices;
  final String query;
  final bool loadingCities;
}
