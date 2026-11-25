// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/reminders/reminder_service.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

final class ReminderRuleUpdatedEvent extends mox.XmppEvent {
  ReminderRuleUpdatedEvent({required this.accountJid, required this.rule});
  final String accountJid;
  final ReminderRule rule;
}

final class RemindersPubSubManager
    extends PepItemPubSubNodeManager<ReminderRule>
    implements PubSubHubDelegate {
  RemindersPubSubManager() : super(managerId);

  static const String managerId = 'axi.reminders';
  static const String node = 'urn:axi:reminders';
  static const String notifyFeature = '$node+notify';
  static const int maxPayloadBytes = 64 * 1024;

  @override
  int get itemsPerRequest => 2;
  @override
  int get maxConcurrentItemRequests => 2;
  @override
  String get nodeId => node;
  @override
  String get maxItemsValue => '1000';
  @override
  String get defaultMaxItemsValue => '1000';
  @override
  Duration get ensureNodeBackoff => const Duration(minutes: 5);
  @override
  String get bootstrapOperationName => 'RemindersPubSubManager.bootstrap';
  @override
  String get refreshOperationName => 'RemindersPubSubManager.refresh';
  @override
  XmppOperationKind? get operationKind => null;
  @override
  final SyncRateLimiter rateLimiter = SyncRateLimiter(settingsSyncRateLimit);
  @override
  bool get publishAutoCreate => true;
  @override
  bool get treatMissingNodeAsEmptySnapshot => true;

  @override
  ReminderRule? parsePayload(mox.XMLNode payload, {String? itemId}) {
    if (payload.tag != 'reminder' || payload.attributes['xmlns'] != node) {
      return null;
    }
    final data = payload.innerText();
    if (!isWithinUtf8ByteLimit(data, maxBytes: maxPayloadBytes)) return null;
    try {
      final json = jsonDecode(data);
      if (json is! Map<String, dynamic>) return null;
      final rule = ReminderRule.fromJson(json);
      return rule.target.key == itemId ? rule : null;
    } on FormatException {
      return null;
    } on CheckedFromJsonException {
      return null;
    }
  }

  @override
  String itemIdOf(ReminderRule payload) => payload.target.key;

  @override
  mox.XMLNode payloadToXml(ReminderRule payload) {
    final data = jsonEncode(payload.toJson());
    if (!isWithinUtf8ByteLimit(data, maxBytes: maxPayloadBytes)) {
      throw const FormatException('Reminder rule exceeds the payload limit.');
    }
    return mox.XMLNode.xmlns(tag: 'reminder', xmlns: node, text: data);
  }

  @override
  void emitUpdatePayload(ReminderRule payload) => getAttributes().sendEvent(
    ReminderRuleUpdatedEvent(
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
