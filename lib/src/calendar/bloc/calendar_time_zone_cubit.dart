// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:async/async.dart';
import 'package:axichat/src/common/display_time_zone.dart';
import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

part 'calendar_time_zone_state.dart';

class CalendarTimeZoneCubit extends Cubit<CalendarTimeZoneState> {
  CalendarTimeZoneCubit({required DateTime wallTime})
    : _choices = _choicesFor(wallTime),
      super(const CalendarTimeZoneState()) {
    search('');
  }

  final List<CalendarTimeZoneChoice> _choices;
  List<_TimeZoneCity> _cities = const [];
  CancelableOperation<List<_TimeZoneCity>>? _cityLoad;
  late final Future<void> _citiesLoaded = _loadCities();
  static final Future<List<_TimeZoneCity>> _cityIndex = _loadCityIndex();

  static Future<List<_TimeZoneCity>> _loadCityIndex() async {
    final data = await rootBundle.loadString('assets/time_zone_cities.json');
    return compute(_decodeCities, data);
  }

  static List<_TimeZoneCity> _decodeCities(String data) =>
      (jsonDecode(data) as List<dynamic>)
          .map((row) {
            final values = row as List<dynamic>;
            return _TimeZoneCity(
              name: values[0] as String,
              country: values[1] as String,
              zoneId: values[2] as String,
              aliases: (values[3] as List<dynamic>).cast<String>(),
            );
          })
          .toList(growable: false);

  Future<void> loadCities() => _citiesLoaded;

  Future<void> _loadCities() async {
    final operation = CancelableOperation.fromFuture(_cityIndex);
    _cityLoad = operation;
    search(state.query);
    final cities = await operation.valueOrCancellation();
    if (cities == null) return;
    _cities = cities;
    _cityLoad = null;
    search(state.query);
  }

  @override
  Future<void> close() async {
    await _cityLoad?.cancel();
    await super.close();
  }

  void search(String query) {
    final terms = query
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('−', '-')
        .split(RegExp(r'\s+'));
    final results = <({String id, String city}), CalendarTimeZoneChoice>{};
    for (final choice in _choices) {
      final searchable = '${choice.id.replaceAll('_', ' ')} ${choice.utcOffset}'
          .toLowerCase()
          .replaceAll('−', '-');
      if (terms.every(searchable.contains)) {
        results[(id: choice.id, city: choice.city)] = choice;
      }
    }
    final normalizedQuery = terms.join(' ');
    if (normalizedQuery.isNotEmpty) {
      final zonesById = {for (final choice in _choices) choice.id: choice};
      final exactMatches = <CalendarTimeZoneChoice>[];
      final prefixMatches = <CalendarTimeZoneChoice>[];
      final cityMatches = <CalendarTimeZoneChoice>[];
      for (final city in _cities) {
        if (!terms.every(city.searchable.contains)) continue;
        final zone = zonesById[city.zoneId];
        if (zone == null) continue;
        final choice = CalendarTimeZoneChoice(
          id: zone.id,
          offset: zone.offset,
          cityName: city.name,
          country: city.country,
        );
        results.remove((id: choice.id, city: choice.city));
        if (city.names.contains(normalizedQuery)) {
          exactMatches.add(choice);
        } else if (city.name.toLowerCase().startsWith(normalizedQuery)) {
          prefixMatches.add(choice);
        } else {
          cityMatches.add(choice);
        }
      }
      for (final choice in results.values) {
        cityMatches.add(choice);
      }
      emit(
        CalendarTimeZoneState(
          query: query,
          loadingCities: _cityLoad != null,
          choices: List.unmodifiable([
            ...exactMatches,
            ...prefixMatches,
            ...cityMatches,
          ]),
        ),
      );
      return;
    }
    emit(
      CalendarTimeZoneState(
        query: query,
        loadingCities: _cityLoad != null,
        choices: List.unmodifiable(results.values),
      ),
    );
  }

  static List<CalendarTimeZoneChoice> _choicesFor(DateTime wallTime) {
    ensureTimeZonesInitialized();
    return tz.timeZoneDatabase.locations.values
        .where((location) => displayTimeZoneId(location.name) == location.name)
        .map((location) {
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
        })
        .toList()
      ..sort((a, b) => a.city.compareTo(b.city));
  }
}

class CalendarTimeZoneChoice {
  const CalendarTimeZoneChoice({
    required this.id,
    required this.offset,
    this.cityName,
    this.country,
  });

  final String id;
  final Duration offset;
  final String? cityName;
  final String? country;

  String get city =>
      cityName ?? id.substring(id.lastIndexOf('/') + 1).replaceAll('_', ' ');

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

class _TimeZoneCity {
  _TimeZoneCity({
    required this.name,
    required this.country,
    required this.zoneId,
    required List<String> aliases,
  }) : names = [
         name,
         ...aliases,
       ].map((name) => name.toLowerCase().replaceAll('_', ' ')).toSet() {
    searchable = '${names.join(' ')} ${country.toLowerCase()}';
  }

  final String name;
  final String country;
  final String zoneId;
  final Set<String> names;
  late final String searchable;
}
