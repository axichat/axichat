// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/storage/models.dart'
    show RecipientFolderRule, RecipientRuleConditions, SystemMessageCollection;
import 'package:axichat/src/xmpp/pubsub/message_collections_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_nodes.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

final class RecipientFolderRulesSnapshot {
  RecipientFolderRulesSnapshot({
    required String principalJid,
    required Iterable<RecipientFolderRule> rules,
  }) : this._(principalJid, rules, const []);

  RecipientFolderRulesSnapshot._(
    this.principalJid,
    Iterable<RecipientFolderRule> rules,
    Iterable<MessageCollectionRecordSyncPayload> legacyDefinitions,
  ) : rules = List.unmodifiable(
        rules.toList()..sort((a, b) => a.ruleId.compareTo(b.ruleId)),
      ),
      legacyDefinitions = List.unmodifiable(legacyDefinitions);

  static const String itemId = 'current';
  static final _ruleIdShape = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  static bool isValidRuleId(String value) => _ruleIdShape.hasMatch(value);
  final String principalJid;
  final List<RecipientFolderRule> rules;
  final List<MessageCollectionRecordSyncPayload> legacyDefinitions;

  static RecipientFolderRulesSnapshot? fromXml(
    mox.XMLNode node, {
    String? itemId,
  }) {
    RecipientFolderRulesSnapshot? reject(String reason) {
      SafeLogging.traceRefresh(
        'pubsub node=${RecipientFolderRulesPubSubManager.node} '
        'step=validate-rule-snapshot outcome=$reason',
      );
      return null;
    }

    final version = node.attributes['version'];
    if (node.tag != 'recipient-rules' ||
        version is! String ||
        node.attributes['xmlns'] != RecipientFolderRulesPubSubManager.node ||
        (version != '1' &&
            version != '2' &&
            version != '3' &&
            version != '4' &&
            version != '5') ||
        (itemId != null && itemId != RecipientFolderRulesSnapshot.itemId) ||
        !isWithinUtf8ByteLimit(node.toXml(), maxBytes: maxMessageHtmlBytes)) {
      return reject('invalid-envelope');
    }
    final principal = normalizedBareAddressValue(
      node.attributes['principal']?.toString(),
    );
    if (principal == null) return reject('invalid-principal');
    final includesCollections = version != '4' && version != '5';
    final rules = <String, RecipientFolderRule>{};
    final collections = <String, MessageCollectionRecordSyncPayload>{};
    for (final child in node.children) {
      if (version == '5'
          ? child.tag == 'rule'
          : child.tag == 'recipient-rule' ||
                (version != '1' && child.tag == 'from-rule')) {
        final rule = _readRule(child, version: version);
        if (rule == null || rules.containsKey(rule.ruleId)) {
          return reject('invalid-or-duplicate-rule');
        }
        rules[rule.ruleId] = rule;
      } else if (includesCollections && child.tag == 'collection') {
        final collection = MessageCollectionRecordSyncPayload.fromXml(child);
        if (collection == null ||
            collections.containsKey(collection.collectionId)) {
          return reject('invalid-or-duplicate-collection');
        }
        collections[collection.collectionId] = collection;
      } else {
        return reject('unexpected-child');
      }
    }
    if (includesCollections) {
      final requiredCollections = rules.values
          .map((rule) => rule.collectionId)
          .where((id) => !SystemMessageCollection.isSystemId(id))
          .toSet();
      if (requiredCollections.length != collections.length ||
          !requiredCollections.every(collections.containsKey)) {
        return reject('inconsistent-rule-collections');
      }
    }
    return RecipientFolderRulesSnapshot._(
      principal,
      rules.values,
      collections.values,
    );
  }

  static RecipientFolderRule? _readRule(
    mox.XMLNode node, {
    required String version,
  }) {
    final namespace = node.attributes['xmlns'];
    if (namespace != null &&
        namespace != RecipientFolderRulesPubSubManager.node) {
      return null;
    }
    final ruleId = node.attributes['rule_id']?.toString();
    final updateId = node.attributes['update_id']?.toString();
    final account = validatedEmailAddress(
      node.attributes['account']?.toString(),
    )?.toLowerCase();
    final senders = <String>[];
    final recipients = <String>[];
    if (version == '5') {
      if (node.attributes.containsKey('address') ||
          node.attributes.containsKey('recipient_address')) {
        return null;
      }
      for (final field in node.children) {
        final xmlns = field.attributes['xmlns'];
        if (xmlns != null && xmlns != RecipientFolderRulesPubSubManager.node) {
          return null;
        }
        final address = field.attributes['address']?.toString();
        if (address == null || field.children.isNotEmpty) return null;
        switch (field.tag) {
          case 'from':
            senders.add(address);
          case 'recipient':
            recipients.add(address);
          default:
            return null;
        }
      }
    } else {
      final address = node.attributes['address']?.toString();
      if (address == null || node.children.isNotEmpty) return null;
      (node.tag == 'from-rule' ? senders : recipients).add(address);
      final recipient = node.attributes['recipient_address']?.toString();
      if (recipient != null) {
        if (node.tag != 'from-rule' || (version != '3' && version != '4')) {
          return null;
        }
        recipients.add(recipient);
      }
    }
    final conditions = RecipientRuleConditions.parse(
      senders: senders,
      recipients: recipients,
    );
    final collection = node.attributes['collection_id']?.toString();
    final updated = int.tryParse(
      node.attributes['updated_at_us']?.toString() ?? '',
    );
    final enabled = node.attributes['enabled'];
    final deleted = node.attributes['deleted'];
    if (ruleId == null ||
        !isValidRuleId(ruleId) ||
        updateId == null ||
        !isValidRuleId(updateId) ||
        account == null ||
        !account.isValidEmailAddress ||
        conditions == null ||
        collection == null ||
        collection.trim().isEmpty ||
        updated == null ||
        updated < 0 ||
        updated > 8640000000000000000 ||
        (enabled != '1' && enabled != '0') ||
        (deleted != '1' && deleted != '0')) {
      return null;
    }
    return RecipientFolderRule(
      ruleId: ruleId,
      updateId: updateId,
      accountJid: account,
      conditions: conditions,
      collectionId: collection,
      updatedAtUs: updated,
      enabled: enabled == '1',
      deleted: deleted == '1',
    );
  }

  mox.XMLNode toXml() => mox.XMLNode.xmlns(
    tag: 'recipient-rules',
    xmlns: RecipientFolderRulesPubSubManager.node,
    attributes: {'version': '5', 'principal': principalJid},
    children: [
      for (final rule in rules)
        mox.XMLNode.xmlns(
          tag: 'rule',
          xmlns: RecipientFolderRulesPubSubManager.node,
          attributes: {
            'rule_id': rule.ruleId,
            'update_id': rule.updateId,
            'account': rule.accountJid,
            'collection_id': rule.collectionId,
            'updated_at_us': rule.updatedAtUs.toString(),
            'enabled': rule.enabled ? '1' : '0',
            'deleted': rule.deleted ? '1' : '0',
          },
          children: [
            for (final address in rule.conditions.senders)
              mox.XMLNode(tag: 'from', attributes: {'address': address}),
            for (final address in rule.conditions.recipients)
              mox.XMLNode(tag: 'recipient', attributes: {'address': address}),
          ],
        ),
    ],
  );
}

final class RecipientFolderRulesUpdatedEvent extends mox.XmppEvent {
  RecipientFolderRulesUpdatedEvent(this.snapshot);
  final RecipientFolderRulesSnapshot snapshot;
}

final class RecipientFolderRulesPubSubManager
    extends PepItemPubSubNodeManager<RecipientFolderRulesSnapshot>
    implements PubSubHubDelegate {
  RecipientFolderRulesPubSubManager() : super('axi.recipient_folder_rules');
  static const String node = recipientFolderRulesPubSubNode;
  static const String notifyFeature = '$node+notify';
  @override
  final SyncRateLimiter rateLimiter = SyncRateLimiter(
    messageCollectionSyncRateLimit,
  );
  @override
  String get nodeId => node;
  @override
  String get maxItemsValue => '1';
  @override
  String get defaultMaxItemsValue => '1';
  @override
  String get bootstrapOperationName =>
      'RecipientFolderRulesPubSubManager.bootstrapOnNegotiations';
  @override
  String get refreshOperationName =>
      'RecipientFolderRulesPubSubManager.refreshFromServer';
  @override
  XmppOperationKind? get operationKind => XmppOperationKind.pubSubFetch;
  @override
  bool get publishAutoCreate => true;
  @override
  bool get treatMissingNodeAsEmptySnapshot => true;
  @override
  bool get failOnUnparsedItems => true;
  @override
  bool get emitRetractionsFromCompleteSnapshot => false;
  @override
  bool get emitRetractionsOnClear => false;
  @override
  RecipientFolderRulesSnapshot? parsePayload(
    mox.XMLNode payload, {
    String? itemId,
  }) => RecipientFolderRulesSnapshot.fromXml(payload, itemId: itemId);
  @override
  String itemIdOf(RecipientFolderRulesSnapshot payload) =>
      RecipientFolderRulesSnapshot.itemId;
  @override
  mox.XMLNode payloadToXml(RecipientFolderRulesSnapshot payload) =>
      payload.toXml();
  @override
  void emitUpdatePayload(RecipientFolderRulesSnapshot payload) =>
      getAttributes().sendEvent(RecipientFolderRulesUpdatedEvent(payload));
  @override
  void emitRetractionId(String itemId) {}

  Future<bool> publishSnapshot(
    RecipientFolderRulesSnapshot payload, {
    bool emitOperationEvents = true,
  }) async {
    if (!isWithinUtf8ByteLimit(
      payload.toXml().toXml(),
      maxBytes: maxMessageHtmlBytes,
    )) {
      if (!emitOperationEvents) return false;
      final attributes = getAttributes();
      final account = validatedBareAddress(
        attributes.getConnectionSettings().jid.toString(),
      );
      if (account == null) return false;
      final token = Object();
      attributes
        ..sendEvent(
          XmppOperationEvent(
            kind: XmppOperationKind.pubSubFetch,
            stage: XmppOperationStage.start,
            accountJid: account,
            operationToken: token,
          ),
        )
        ..sendEvent(
          XmppOperationEvent(
            kind: XmppOperationKind.pubSubFetch,
            stage: XmppOperationStage.end,
            isSuccess: false,
            accountJid: account,
            operationToken: token,
            error: const FormatException(
              'Recipient rule snapshot exceeds the sync payload limit.',
            ),
          ),
        );
      return false;
    }
    return publishItem(payload, emitOperationEvents: emitOperationEvents);
  }
}
