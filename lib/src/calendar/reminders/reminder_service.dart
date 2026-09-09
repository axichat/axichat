// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/common/address_tools.dart';

abstract interface class ReminderService {
  Stream<Map<ReminderTarget, ReminderRule>> watchReminderRules();

  Future<void> setReminderRule({
    required ReminderTarget target,
    required ReminderPreferences? preferences,
    List<CalendarAlarm>? alarms,
  });
}

final class ReminderTarget {
  ReminderTarget({
    required this.kind,
    required String accountAddress,
    required this.itemId,
    this.recurrenceId,
  }) : accountAddress = _accountAddress(accountAddress) {
    if (itemId.isEmpty) {
      throw const FormatException('A reminder target requires an item ID.');
    }
  }

  final ReminderKind kind;
  final String accountAddress;
  final String itemId;
  final CalendarDateTime? recurrenceId;

  static String _accountAddress(String value) {
    final address = normalizedBareAddressValue(value);
    if (address == null || !isValidAddress(address)) {
      throw const FormatException('A reminder target requires an account.');
    }
    return address;
  }

  String get key => base64Url.encode(utf8.encode(jsonEncode(toJson())));

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'account': accountAddress,
    'item': itemId,
    if (recurrenceId != null) 'recurrence_id': recurrenceId!.toJson(),
  };

  factory ReminderTarget.fromJson(Map<String, dynamic> json) {
    final kind = ReminderKind.values
        .where((value) => value.name == json['kind'])
        .firstOrNull;
    final account = json['account'];
    final item = json['item'];
    final recurrence = json['recurrence_id'];
    if (kind == null ||
        account is! String ||
        item is! String ||
        (recurrence != null && recurrence is! Map)) {
      throw const FormatException('Invalid reminder target.');
    }
    return ReminderTarget(
      kind: kind,
      accountAddress: account,
      itemId: item,
      recurrenceId: recurrence == null
          ? null
          : CalendarDateTime.fromJson(
              Map<String, dynamic>.from(recurrence as Map),
            ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderTarget &&
      kind == other.kind &&
      accountAddress == other.accountAddress &&
      itemId == other.itemId &&
      recurrenceId == other.recurrenceId;

  @override
  int get hashCode => Object.hash(kind, accountAddress, itemId, recurrenceId);
}

final class ReminderRule {
  const ReminderRule({
    required this.target,
    required this.updatedAt,
    required this.preferences,
    this.alarms,
  });

  final ReminderTarget target;
  final DateTime updatedAt;
  final ReminderPreferences? preferences;
  final List<CalendarAlarm>? alarms;

  Map<String, Object?> toJson() => {
    'target': target.toJson(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'preferences': preferences?.toJson(),
    'alarms': alarms?.map((alarm) => alarm.toJson()).toList(),
  };

  factory ReminderRule.fromJson(Map<String, dynamic> json) {
    final target = json['target'];
    final updatedAt = json['updated_at'];
    final preferences = json['preferences'];
    final alarms = json['alarms'];
    if (target is! Map ||
        updatedAt is! String ||
        (preferences != null && preferences is! Map) ||
        (alarms != null &&
            (alarms is! List || alarms.any((alarm) => alarm is! Map)))) {
      throw const FormatException('Invalid reminder rule.');
    }
    return ReminderRule(
      target: ReminderTarget.fromJson(Map<String, dynamic>.from(target)),
      updatedAt: DateTime.parse(updatedAt).toUtc(),
      preferences: preferences == null
          ? null
          : ReminderPreferences.fromJson(
              Map<String, dynamic>.from(preferences as Map),
            ).normalized(),
      alarms: alarms == null
          ? null
          : List<CalendarAlarm>.unmodifiable(
              (alarms as List).map(
                (alarm) => CalendarAlarm.fromJson(
                  Map<String, dynamic>.from(alarm as Map),
                ),
              ),
            ),
    );
  }

  int compareRevision(ReminderRule other) {
    final time = updatedAt.compareTo(other.updatedAt);
    return time != 0
        ? time
        : jsonEncode(toJson()).compareTo(jsonEncode(other.toJson()));
  }
}
