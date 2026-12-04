// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/storage/database.dart' show RecipientFolderRule;
import 'package:axichat/src/storage/models.dart' show SystemMessageCollection;
import 'package:axichat/src/xmpp/pubsub/message_collections_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

final class RecipientFolderRulesSnapshot {
  RecipientFolderRulesSnapshot({
    required this.principalJid,
    required Iterable<RecipientFolderRule> rules,
    required Iterable<MessageCollectionRecordSyncPayload> collections,
  }) : rules = List.unmodifiable(
         rules.toList()..sort((a, b) => a.ruleId.compareTo(b.ruleId)),
       ),
       collections = List.unmodifiable(
         collections.toList()
           ..sort((a, b) => a.collectionId.compareTo(b.collectionId)),
       );

  static const String itemId = 'current';
  static final _ruleIdShape = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  static bool isValidRuleId(String value) => _ruleIdShape.hasMatch(value);
  final String principalJid;
  final List<RecipientFolderRule> rules;
  final List<MessageCollectionRecordSyncPayload> collections;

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
        node.attributes['xmlns'] != RecipientFolderRulesPubSubManager.node ||
        (version != '1' && version != '2' && version != '3') ||
        (itemId != null && itemId != RecipientFolderRulesSnapshot.itemId) ||
        !isWithinUtf8ByteLimit(node.toXml(), maxBytes: maxMessageHtmlBytes)) {
      return reject('invalid-envelope');
    }
    final principal = normalizedBareAddressValue(
      node.attributes['principal']?.toString(),
    );
    if (principal == null) return reject('invalid-principal');
    final rules = <String, RecipientFolderRule>{};
    final collections = <String, MessageCollectionRecordSyncPayload>{};
    for (final child in node.children) {
      if (child.tag == 'recipient-rule' ||
          (version != '1' && child.tag == 'from-rule')) {
        final rule = _readRule(child, allowCombined: version == '3');
        if (rule == null || rules.containsKey(rule.ruleId)) {
          return reject('invalid-or-duplicate-rule');
        }
        rules[rule.ruleId] = rule;
      } else if (child.tag == 'collection') {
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
    final requiredCollections = rules.values
        .map((rule) => rule.collectionId)
        .where((id) => !SystemMessageCollection.isSystemId(id))
        .toSet();
    if (requiredCollections.length != collections.length ||
        !requiredCollections.every(collections.containsKey)) {
      return reject('inconsistent-rule-collections');
    }
    return RecipientFolderRulesSnapshot(
      principalJid: principal,
      rules: rules.values,
      collections: collections.values,
    );
  }

  static RecipientFolderRule? _readRule(
    mox.XMLNode node, {
    required bool allowCombined,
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
    final address = validatedEmailAddress(
      node.attributes['address']?.toString(),
    )?.toLowerCase();
    final rawRecipient = node.attributes['recipient_address']?.toString();
    final recipient = validatedEmailAddress(rawRecipient)?.toLowerCase();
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
        address == null ||
        !address.isValidEmailAddress ||
        (rawRecipient != null &&
            (!allowCombined || node.tag != 'from-rule' || recipient == null)) ||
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
      address: address,
      collectionId: collection,
      updatedAtUs: updated,
      matchFrom: node.tag == 'from-rule',
      recipientAddress: recipient,
      enabled: enabled == '1',
      deleted: deleted == '1',
    );
  }

  mox.XMLNode toXml() => mox.XMLNode.xmlns(
    tag: 'recipient-rules',
    xmlns: RecipientFolderRulesPubSubManager.node,
    attributes: {
      'version': rules.any((rule) => rule.recipientAddress != null)
          ? '3'
          : rules.any((rule) => rule.matchFrom)
          ? '2'
          : '1',
      'principal': principalJid,
    },
    children: [
      for (final rule in rules)
        mox.XMLNode.xmlns(
          tag: rule.matchFrom ? 'from-rule' : 'recipient-rule',
          xmlns: RecipientFolderRulesPubSubManager.node,
          attributes: {
            'rule_id': rule.ruleId,
            'update_id': rule.updateId,
            'account': rule.accountJid,
            'address': rule.address,
            'recipient_address': ?rule.recipientAddress,
            'collection_id': rule.collectionId,
            'updated_at_us': rule.updatedAtUs.toString(),
            'enabled': rule.enabled ? '1' : '0',
            'deleted': rule.deleted ? '1' : '0',
          },
        ),
      for (final collection in collections) collection.toXml(),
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
  static const String node = 'urn:axi:recipient-folder-rules';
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
  Duration get ensureNodeBackoff => const Duration(minutes: 5);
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
