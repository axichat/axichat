// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/scheduling/meeting_attendance_service.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

final class MeetingAttendanceUpdatedEvent extends mox.XmppEvent {
  MeetingAttendanceUpdatedEvent({required this.accountJid, required this.rule});
  final String accountJid;
  final MeetingAttendanceChoice rule;
}

final class MeetingAttendancePubSubManager
    extends PepItemPubSubNodeManager<MeetingAttendanceChoice>
    implements PubSubHubDelegate {
  MeetingAttendancePubSubManager() : super(managerId);

  static const String managerId = 'axi.meeting_attendance';
  static const String node = 'urn:axi:meeting_attendance';
  static const String notifyFeature = '$node+notify';
  static const int maxPayloadBytes = 64 * 1024;

  @override
  String get nodeId => node;
  @override
  String get maxItemsValue => '1000';
  @override
  String get defaultMaxItemsValue => '1000';
  @override
  Duration get ensureNodeBackoff => const Duration(minutes: 5);
  @override
  String get bootstrapOperationName =>
      'MeetingAttendancePubSubManager.bootstrap';
  @override
  String get refreshOperationName => 'MeetingAttendancePubSubManager.refresh';
  @override
  XmppOperationKind? get operationKind => null;
  @override
  final SyncRateLimiter rateLimiter = SyncRateLimiter(settingsSyncRateLimit);
  @override
  bool get publishAutoCreate => true;
  @override
  bool get treatMissingNodeAsEmptySnapshot => true;

  @override
  MeetingAttendanceChoice? parsePayload(mox.XMLNode payload, {String? itemId}) {
    if (payload.tag != 'attendance' || payload.attributes['xmlns'] != node) {
      return null;
    }
    final data = payload.innerText();
    if (!isWithinUtf8ByteLimit(data, maxBytes: maxPayloadBytes)) return null;
    try {
      final json = jsonDecode(data);
      if (json is! Map<String, dynamic>) return null;
      final rule = MeetingAttendanceChoice.fromJson(json);
      return rule.key == itemId ? rule : null;
    } on FormatException {
      return null;
    }
  }

  @override
  String itemIdOf(MeetingAttendanceChoice payload) => payload.key;

  @override
  mox.XMLNode payloadToXml(MeetingAttendanceChoice payload) {
    final data = jsonEncode(payload.toJson());
    if (!isWithinUtf8ByteLimit(data, maxBytes: maxPayloadBytes)) {
      throw const FormatException('Attendance exceeds the payload limit.');
    }
    return mox.XMLNode.xmlns(tag: 'attendance', xmlns: node, text: data);
  }

  @override
  void emitUpdatePayload(MeetingAttendanceChoice payload) =>
      getAttributes().sendEvent(
        MeetingAttendanceUpdatedEvent(
          accountJid: getAttributes()
              .getConnectionSettings()
              .jid
              .toBare()
              .toString(),
          rule: payload,
        ),
      );

  @override
  void emitRetractionId(String itemId) {}
}
