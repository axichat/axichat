// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/sync/calendar_snapshot_codec.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'calendar_sync_message.freezed.dart';
part 'calendar_sync_message.g.dart';

const int _calendarSyncEnvelopeMaxLength = 256 * 1024;
const int _calendarSyncTypeMaxLength = 64;
const int _calendarSyncEntityMaxLength = 64;
const int _calendarSyncChecksumMaxLength = 256;
const int _calendarSyncSnapshotChecksumMaxLength = 256;
const int _calendarSyncTaskIdMaxLength = 128;
const int _calendarSyncOperationMaxLength = 64;
const int _calendarSyncSnapshotUrlMaxLength = 2048;
const int _calendarSyncDataMaxLength = 200000;

/// Valid message types for calendar sync.
abstract final class CalendarSyncType {
  static const String request = 'calendar_request';
  static const String full = 'calendar_full';
  static const String update = 'calendar_update';
  static const String snapshot = 'calendar_snapshot';

  static const List<String> all = [request, full, update, snapshot];
}

class CalendarSyncInbound {
  const CalendarSyncInbound({
    required this.message,
    this.stanzaId,
    this.receivedAt,
    this.isFromMam = false,
    this.snapshotResult,
  });

  final CalendarSyncMessage message;
  final String? stanzaId;
  final DateTime? receivedAt;
  final bool isFromMam;
  final CalendarSnapshotResult? snapshotResult;

  DateTime get appliedTimestamp => (receivedAt ?? message.timestamp).toUtc();
}

@freezed
abstract class CalendarSyncMessage with _$CalendarSyncMessage {
  static const int maxEnvelopeLength = _calendarSyncEnvelopeMaxLength;
  const factory CalendarSyncMessage({
    /// Message type: request, full, update, or snapshot.
    required String type,
    Map<String, dynamic>? data,
    String? checksum,
    required DateTime timestamp,
    String? taskId,
    String? operation,
    @Default('task') String entity,

    /// True if this message references an attachment-based snapshot.
    @Default(false) bool isSnapshot,

    /// Checksum of the snapshot file (for integrity verification).
    String? snapshotChecksum,

    /// Snapshot format version for compatibility checks.
    int? snapshotVersion,

    /// URL of the snapshot attachment (for file-based snapshots).
    String? snapshotUrl,
  }) = _CalendarSyncMessage;

  factory CalendarSyncMessage.fromJson(Map<String, dynamic> json) =>
      _$CalendarSyncMessageFromJson(json);

  const CalendarSyncMessage._();

  static CalendarSyncMessage? tryParseEnvelope(String raw) {
    try {
      if (raw.length > _calendarSyncEnvelopeMaxLength) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded.length != 1 ||
          !decoded.containsKey('calendar_sync')) {
        return null;
      }
      final payload = decoded['calendar_sync'];
      if (payload is! Map<String, dynamic>) {
        return null;
      }
      final CalendarSyncMessage parsed = CalendarSyncMessage.fromJson(payload);
      final CalendarSyncMessage message = parsed.copyWith(
        timestamp: parsed.timestamp.toUtc(),
      );
      if (!_isCalendarSyncMessageValid(message)) {
        return null;
      }
      return message;
    } catch (_) {
      return null;
    }
  }

  static bool isCalendarSyncEnvelope(String raw) =>
      tryParseEnvelope(raw) != null;
}

bool _isCalendarSyncMessageValid(CalendarSyncMessage message) {
  if (message.type.length > _calendarSyncTypeMaxLength) return false;
  if (!CalendarSyncType.all.contains(message.type)) return false;
  if (message.entity.length > _calendarSyncEntityMaxLength) return false;
  if (_exceedsMaxLength(message.checksum, _calendarSyncChecksumMaxLength)) {
    return false;
  }
  if (_exceedsMaxLength(message.taskId, _calendarSyncTaskIdMaxLength)) {
    return false;
  }
  if (_exceedsMaxLength(message.operation, _calendarSyncOperationMaxLength)) {
    return false;
  }
  if (_exceedsMaxLength(
    message.snapshotChecksum,
    _calendarSyncSnapshotChecksumMaxLength,
  )) {
    return false;
  }
  if (_exceedsMaxLength(
    message.snapshotUrl,
    _calendarSyncSnapshotUrlMaxLength,
  )) {
    return false;
  }
  final data = message.data;
  if (data != null) {
    try {
      final encoded = jsonEncode(data);
      if (encoded.length > _calendarSyncDataMaxLength) {
        return false;
      }
    } catch (_) {
      return false;
    }
  }
  return true;
}

bool _exceedsMaxLength(String? value, int maxLength) =>
    value != null && value.length > maxLength;
