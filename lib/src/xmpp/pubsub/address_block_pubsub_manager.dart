// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

const String addressBlockPubSubNode = 'urn:axi:address-blocklist';
const String mailboxBlockPubSubNode = 'urn:axi:mailbox-blocklist';
const String addressBlockNotifyFeature = '$addressBlockPubSubNode+notify';
const String mailboxBlockNotifyFeature = '$mailboxBlockPubSubNode+notify';

const int addressBlockSyncMaxItems = 500;

const String _blockTag = 'block';
const String _blockAddressAttr = 'address';
const String _blockUpdatedAtAttr = 'updated_at';
const String _blockSourceIdAttr = 'source_id';
const String _defaultMaxItems = '$addressBlockSyncMaxItems';
const String _blockSourceIdFallback = syncLegacySourceId;
const Duration _ensureNodeBackoff = Duration(minutes: 5);
const String _addressBlockBootstrapOperationName =
    'AddressBlockPubSubManager.bootstrapOnNegotiations';
const String _addressBlockRefreshOperationName =
    'AddressBlockPubSubManager.refreshFromServer';

final class AddressBlockSyncPayload {
  const AddressBlockSyncPayload({
    required this.address,
    required this.updatedAt,
    required this.sourceId,
  });

  final String address;
  final DateTime updatedAt;
  final String sourceId;

  String get itemId => address;

  AddressBlockSyncPayload copyWith({
    String? address,
    DateTime? updatedAt,
    String? sourceId,
  }) {
    return AddressBlockSyncPayload(
      address: address ?? this.address,
      updatedAt: updatedAt ?? this.updatedAt,
      sourceId: sourceId ?? this.sourceId,
    );
  }

  static AddressBlockSyncPayload? fromXml(mox.XMLNode node, {String? itemId}) {
    if (node.tag != _blockTag && node.tag != 'mailbox-block') {
      return null;
    }
    final namespace = node.tag == _blockTag
        ? addressBlockPubSubNode
        : mailboxBlockPubSubNode;
    if (node.attributes['xmlns'] != namespace) {
      return null;
    }

    final rawAddress = node.attributes[_blockAddressAttr]?.toString();
    final resolvedAddress = rawAddress == null || rawAddress.isEmpty
        ? itemId?.trim()
        : rawAddress;
    if (resolvedAddress == null || resolvedAddress.isEmpty) {
      return null;
    }
    if (node.tag == _blockTag &&
        (!isWithinUtf8ByteLimit(
              resolvedAddress,
              maxBytes: syncAddressMaxBytes,
            ) ||
            (validatedEmailAddress(resolvedAddress) == null &&
                validatedBareAddress(resolvedAddress) != resolvedAddress))) {
      return null;
    }
    final rule = node.tag == 'mailbox-block'
        ? EmailBlockRule.forMailbox(
            node.attributes['mailbox']?.toString(),
            resolvedAddress,
          )
        : EmailBlockRule.fromId(resolvedAddress);
    if (rule == null ||
        (node.tag == _blockTag && rule.mailbox != null) ||
        (itemId != null && rule.id != itemId.trim().toLowerCase())) {
      return null;
    }

    final rawUpdatedAt = node.attributes[_blockUpdatedAtAttr]
        ?.toString()
        .trim();
    if (rawUpdatedAt == null || rawUpdatedAt.isEmpty) {
      return null;
    }
    final parsedUpdatedAt = DateTime.tryParse(rawUpdatedAt);
    if (parsedUpdatedAt == null) {
      return null;
    }

    final rawSourceId = node.attributes[_blockSourceIdAttr]?.toString().trim();
    final resolvedSourceId = _normalizeSourceId(rawSourceId);

    return AddressBlockSyncPayload(
      address: rule.id,
      updatedAt: parsedUpdatedAt.toUtc(),
      sourceId: resolvedSourceId,
    );
  }

  mox.XMLNode toXml() {
    final rule = EmailBlockRule.fromId(address);
    if (rule == null) throw const FormatException('Invalid email block rule.');
    return mox.XMLNode.xmlns(
      tag: rule.mailbox == null ? _blockTag : 'mailbox-block',
      xmlns: rule.mailbox == null
          ? addressBlockPubSubNode
          : mailboxBlockPubSubNode,
      attributes: {
        _blockAddressAttr: rule.sender,
        'mailbox': ?rule.mailbox,
        _blockUpdatedAtAttr: updatedAt.toUtc().toIso8601String(),
        _blockSourceIdAttr: sourceId,
      },
    );
  }

  static String _normalizeSourceId(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return _blockSourceIdFallback;
    }
    final clamped = clampUtf8Value(trimmed, maxBytes: syncSourceIdMaxBytes);
    if (clamped == null || clamped.trim().isEmpty) {
      return _blockSourceIdFallback;
    }
    return clamped;
  }
}

sealed class AddressBlockSyncUpdate {
  const AddressBlockSyncUpdate();
}

final class AddressBlockSyncUpdated extends AddressBlockSyncUpdate {
  const AddressBlockSyncUpdated(this.payload);

  final AddressBlockSyncPayload payload;
}

final class AddressBlockSyncRetracted extends AddressBlockSyncUpdate {
  const AddressBlockSyncRetracted(this.address);

  final String address;
}

final class AddressBlockSyncUpdatedEvent extends mox.XmppEvent {
  AddressBlockSyncUpdatedEvent(this.payload);

  final AddressBlockSyncPayload payload;
}

final class AddressBlockSyncRetractedEvent extends mox.XmppEvent {
  AddressBlockSyncRetractedEvent(this.address);

  final String address;
}

final class AddressBlockPubSubManager extends AddressBlockNodeManager {
  AddressBlockPubSubManager({String? maxItems})
    : super(managerId, addressBlockPubSubNode, maxItems: maxItems);

  static const String managerId = 'axi.address_block';
}

final class MailboxBlockPubSubManager extends AddressBlockNodeManager {
  MailboxBlockPubSubManager({String? maxItems})
    : super(managerId, mailboxBlockPubSubNode, maxItems: maxItems);

  static const String managerId = 'axi.mailbox_block';
}

sealed class AddressBlockNodeManager
    extends PepItemPubSubNodeManager<AddressBlockSyncPayload>
    implements PubSubHubDelegate {
  AddressBlockNodeManager(super.managerId, this.nodeId, {String? maxItems})
    : _maxItems = maxItems ?? _defaultMaxItems;

  bool owns(String id) {
    final rule = EmailBlockRule.fromId(id);
    return rule != null &&
        (rule.mailbox == null) == (nodeId == addressBlockPubSubNode);
  }

  final String _maxItems;

  @override
  final SyncRateLimiter rateLimiter = SyncRateLimiter(
    addressBlockSyncRateLimit,
  );

  final StreamController<AddressBlockSyncUpdate> _updatesController =
      StreamController<AddressBlockSyncUpdate>.broadcast();
  Stream<AddressBlockSyncUpdate> get updates => _updatesController.stream;

  @override
  final String nodeId;

  @override
  String get maxItemsValue => _maxItems;

  @override
  String get defaultMaxItemsValue => _defaultMaxItems;

  @override
  Duration get ensureNodeBackoff => _ensureNodeBackoff;

  @override
  String get bootstrapOperationName => _addressBlockBootstrapOperationName;

  @override
  String get refreshOperationName => _addressBlockRefreshOperationName;

  @override
  XmppOperationKind get operationKind => XmppOperationKind.pubSubAddressBlock;

  @override
  Future<void> close() async {
    if (_updatesController.isClosed) {
      return;
    }
    await _updatesController.close();
  }

  Future<bool> publishBlock(AddressBlockSyncPayload payload) =>
      owns(payload.address) ? publishItem(payload) : Future.value(false);

  Future<bool> retractBlock(String address) => owns(address)
      ? syncOperation.run(
          visible: XmppBootstrapActivity.current?.group?.kind == operationKind,
          emit: getAttributes().sendEvent,
          action: () => retractItem(address),
          succeeded: (ok) => ok,
        )
      : Future.value(false);

  @override
  AddressBlockSyncPayload? parsePayload(
    mox.XMLNode payload, {
    String? itemId,
  }) => payload.attributes['xmlns'] == nodeId
      ? AddressBlockSyncPayload.fromXml(payload, itemId: itemId)
      : null;

  @override
  String itemIdOf(AddressBlockSyncPayload payload) => payload.itemId;

  @override
  mox.XMLNode payloadToXml(AddressBlockSyncPayload payload) => payload.toXml();

  @override
  void emitUpdatePayload(AddressBlockSyncPayload payload) {
    if (!_updatesController.isClosed) {
      _updatesController.add(AddressBlockSyncUpdated(payload));
    }
    getAttributes().sendEvent(AddressBlockSyncUpdatedEvent(payload));
  }

  @override
  void emitRetractionId(String address) {
    if (!owns(address)) return;
    if (!_updatesController.isClosed) {
      _updatesController.add(AddressBlockSyncRetracted(address));
    }
    getAttributes().sendEvent(AddressBlockSyncRetractedEvent(address));
  }
}
