// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:bloc/bloc.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

part 'calendar_time_zone_state.dart';

class CalendarTimeZoneCubit extends Cubit<CalendarTimeZoneState> {
  CalendarTimeZoneCubit({required DateTime wallTime})
    : _choices = _choicesFor(wallTime),
      super(const CalendarTimeZoneState()) {
    search('');
  }

  final List<CalendarTimeZoneChoice> _choices;

  void search(String query) {
    final terms = query
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('−', '-')
        .split(RegExp(r'\s+'));
    emit(
      CalendarTimeZoneState(
        choices: List.unmodifiable(
          _choices.where((choice) {
            final searchable =
                '${choice.id.replaceAll('_', ' ')} ${choice.utcOffset}'
                    .toLowerCase()
                    .replaceAll('−', '-');
            return terms.every(searchable.contains);
          }),
        ),
      ),
    );
  }

  static List<CalendarTimeZoneChoice> _choicesFor(DateTime wallTime) {
    if (tz.timeZoneDatabase.locations.isEmpty) {
      tz_data.initializeTimeZones();
    }
    return tz.timeZoneDatabase.locations.values.map((location) {
      final date = tz.TZDateTime(
        location,
        wallTime.year,
        wallTime.month,
        wallTime.day,
        wallTime.hour,
        wallTime.minute,
      );
      return CalendarTimeZoneChoice(
        id: location.name,
        offset: date.timeZoneOffset,
      );
    }).toList()..sort((a, b) => a.city.compareTo(b.city));
  }
}

class CalendarTimeZoneChoice {
  const CalendarTimeZoneChoice({required this.id, required this.offset});

  final String id;
  final Duration offset;

  String get city => id.substring(id.lastIndexOf('/') + 1).replaceAll('_', ' ');

  String get utcOffset {
    final minutes = offset.inMinutes.abs();
    final hours = (minutes ~/ Duration.minutesPerHour).toString().padLeft(
      2,
      '0',
    );
    final remainder = (minutes % Duration.minutesPerHour).toString().padLeft(
      2,
      '0',
    );
    return 'UTC${offset.isNegative ? '−' : '+'}$hours:$remainder';
  }
}
