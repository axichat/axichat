// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';

part 'calendar_ics_raw.freezed.dart';
part 'calendar_ics_raw.g.dart';

const int _calendarPropertyParameterTypeId = 45;
const int _calendarPropertyParameterNameField = 0;
const int _calendarPropertyParameterValuesField = 1;

const int _calendarRawPropertyTypeId = 46;
const int _calendarRawPropertyNameField = 0;
const int _calendarRawPropertyValueField = 1;
const int _calendarRawPropertyParametersField = 2;
const int _calendarRawPropertyEncodedValueField = 3;
const int _calendarRawPropertyImportedDateField = 4;

const int _calendarRawComponentTypeId = 47;
const int _calendarRawComponentNameField = 0;
const int _calendarRawComponentPropertiesField = 1;
const int _calendarRawComponentComponentsField = 2;

const int _calendarTimeZoneDefinitionTypeId = 48;
const int _calendarTimeZoneDefinitionTzidField = 0;
const int _calendarTimeZoneDefinitionComponentField = 1;

const List<String> _emptyStringList = <String>[];
const List<CalendarPropertyParameter> _emptyCalendarPropertyParameters =
    <CalendarPropertyParameter>[];
const List<CalendarRawProperty> _emptyCalendarRawProperties =
    <CalendarRawProperty>[];
const List<CalendarRawComponent> _emptyCalendarRawComponents =
    <CalendarRawComponent>[];

@freezed
@HiveType(typeId: _calendarPropertyParameterTypeId)
abstract class CalendarPropertyParameter with _$CalendarPropertyParameter {
  const factory CalendarPropertyParameter({
    @HiveField(_calendarPropertyParameterNameField) required String name,
    @HiveField(_calendarPropertyParameterValuesField)
    @Default(_emptyStringList)
    List<String> values,
  }) = _CalendarPropertyParameter;

  factory CalendarPropertyParameter.fromJson(Map<String, dynamic> json) =>
      _$CalendarPropertyParameterFromJson(json);
}

@freezed
@HiveType(typeId: _calendarRawPropertyTypeId)
abstract class CalendarRawProperty with _$CalendarRawProperty {
  const factory CalendarRawProperty({
    @HiveField(_calendarRawPropertyNameField) required String name,
    @HiveField(_calendarRawPropertyValueField) required String value,
    @HiveField(_calendarRawPropertyParametersField)
    @Default(_emptyCalendarPropertyParameters)
    List<CalendarPropertyParameter> parameters,
    @HiveField(_calendarRawPropertyEncodedValueField) String? encodedValue,
    @HiveField(_calendarRawPropertyImportedDateField)
    @JsonKey(includeIfNull: false)
    DateTime? importedDate,
  }) = _CalendarRawProperty;

  factory CalendarRawProperty.fromJson(Map<String, dynamic> json) =>
      _$CalendarRawPropertyFromJson(json);

  static final RegExp _durationPattern = RegExp(
    r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  );

  static Duration durationFromMicroseconds(BigInt microseconds) {
    final value = microseconds.toInt();
    if (BigInt.from(value) != microseconds) {
      throw const FormatException('Duration cannot be represented.');
    }
    return Duration(microseconds: value);
  }

  static Duration? parseDuration(String value, {bool validateInput = false}) {
    final match = _durationPattern.firstMatch(value);
    if (match == null) {
      if (validateInput) throw const FormatException('Invalid duration.');
      return null;
    }
    final amounts = <int>[];
    for (var group = 2; group <= 6; group++) {
      final raw = match.group(group);
      final parsed = raw == null ? null : int.tryParse(raw);
      if (validateInput && raw != null && parsed == null) {
        throw const FormatException('Duration cannot be represented.');
      }
      amounts.add(parsed ?? 0);
    }
    if (!validateInput) {
      final duration = Duration(
        days: amounts[1] + amounts[0] * 7,
        hours: amounts[2],
        minutes: amounts[3],
        seconds: amounts[4],
      );
      return match.group(1) == '-'
          ? Duration(microseconds: duration.inMicroseconds * -1)
          : duration;
    }
    if (List.generate(
      5,
      (index) => match.group(index + 2),
    ).every((v) => v == null)) {
      throw const FormatException('Invalid duration.');
    }
    final units = <int>[
      Duration.microsecondsPerDay * 7,
      Duration.microsecondsPerDay,
      Duration.microsecondsPerHour,
      Duration.microsecondsPerMinute,
      Duration.microsecondsPerSecond,
    ];
    var microseconds = BigInt.zero;
    for (var index = 0; index < amounts.length; index++) {
      microseconds += BigInt.from(amounts[index]) * BigInt.from(units[index]);
    }
    final duration = durationFromMicroseconds(microseconds);
    return match.group(1) == '-'
        ? Duration(microseconds: -duration.inMicroseconds)
        : duration;
  }
}

@freezed
@HiveType(typeId: _calendarRawComponentTypeId)
abstract class CalendarRawComponent with _$CalendarRawComponent {
  const factory CalendarRawComponent({
    @HiveField(_calendarRawComponentNameField) required String name,
    @HiveField(_calendarRawComponentPropertiesField)
    @Default(_emptyCalendarRawProperties)
    List<CalendarRawProperty> properties,
    @HiveField(_calendarRawComponentComponentsField)
    @Default(_emptyCalendarRawComponents)
    List<CalendarRawComponent> components,
  }) = _CalendarRawComponent;

  factory CalendarRawComponent.fromJson(Map<String, dynamic> json) =>
      _$CalendarRawComponentFromJson(json);
}

@freezed
@HiveType(typeId: _calendarTimeZoneDefinitionTypeId)
abstract class CalendarTimeZoneDefinition with _$CalendarTimeZoneDefinition {
  const factory CalendarTimeZoneDefinition({
    @HiveField(_calendarTimeZoneDefinitionTzidField) required String tzid,
    @HiveField(_calendarTimeZoneDefinitionComponentField)
    required CalendarRawComponent component,
  }) = _CalendarTimeZoneDefinition;

  factory CalendarTimeZoneDefinition.fromJson(Map<String, dynamic> json) =>
      _$CalendarTimeZoneDefinitionFromJson(json);
}
