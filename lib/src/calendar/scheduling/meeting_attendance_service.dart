// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';

final class MeetingAttendanceSaveException implements Exception {
  const MeetingAttendanceSaveException();
}

abstract interface class MeetingAttendanceService {
  Stream<Map<String, MeetingAttendanceChoice>> watchMeetingAttendance();
  Future<void> saveMeetingAttendance(MeetingAttendanceChoice choice);
}

final class MeetingAttendanceChoice {
  MeetingAttendanceChoice({
    required String accountAddress,
    required this.uid,
    required this.sequence,
    required this.status,
    required this.updatedAt,
  }) : accountAddress = _account(accountAddress) {
    if (uid.trim().isEmpty ||
        sequence < 0 ||
        (!status.isAccepted && !status.isTentative && !status.isDeclined)) {
      throw const FormatException('Invalid meeting attendance.');
    }
  }
  final String accountAddress;
  final String uid;
  final int sequence;
  final CalendarParticipantStatus status;
  final DateTime updatedAt;

  static String _account(String value) {
    final account = normalizedBareAddressValue(value);
    if (account == null || !isValidAddress(account)) {
      throw const FormatException('Meeting attendance requires an account.');
    }
    return account;
  }

  String get key =>
      keyFor(accountAddress: accountAddress, uid: uid, sequence: sequence);

  static String keyFor({
    required String accountAddress,
    required String uid,
    required int sequence,
  }) => base64Url.encode(
    utf8.encode(jsonEncode([_account(accountAddress), uid, sequence])),
  );

  Map<String, Object> toJson() => {
    'account': accountAddress,
    'uid': uid,
    'sequence': sequence,
    'status': status.name,
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
  factory MeetingAttendanceChoice.fromJson(Map<String, dynamic> json) {
    final account = json['account'];
    final uid = json['uid'];
    final sequence = json['sequence'];
    final updatedAt = json['updated_at'];
    final status = CalendarParticipantStatus.values
        .where((value) => value.name == json['status'])
        .firstOrNull;
    if (account is! String ||
        uid is! String ||
        sequence is! int ||
        updatedAt is! String ||
        status == null) {
      throw const FormatException('Invalid meeting attendance record.');
    }
    return MeetingAttendanceChoice(
      accountAddress: account,
      uid: uid,
      sequence: sequence,
      status: status,
      updatedAt: DateTime.parse(updatedAt).toUtc(),
    );
  }
  int compareRevision(MeetingAttendanceChoice other) {
    final time = updatedAt.compareTo(other.updatedAt);
    return time != 0
        ? time
        : jsonEncode(toJson()).compareTo(jsonEncode(other.toJson()));
  }
}
