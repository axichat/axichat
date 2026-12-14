// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/storage/models/message_models.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_events.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:moxlib/moxlib.dart' as moxlib;

const String messageCollectionsPubSubNode = 'urn:axi:message-collections';
const String folderCatalogNode = 'urn:axi:folders:1';
const String messageCollectionsNotifyFeature = '$folderCatalogNode+notify';

const String _entryTag = 'entry';
const String _collectionTag = 'collection';
const String _collectionIdAttr = 'collection_id';
const String _chatJidAttr = 'chat_jid';
const String _emailAccountAttr = 'email_account';
const String _messageReferenceIdAttr = 'message_reference_id';
const String _messageStanzaIdAttr = 'message_stanza_id';
const String _messageOriginIdAttr = 'message_origin_id';
const String _messageMucStanzaIdAttr = 'message_muc_stanza_id';
const String _updatedAtAttr = 'updated_at';
const String _activeAttr = 'active';
const String _sourceIdAttr = 'source_id';
const String _defaultMaxItems = '1000';
const Duration _ensureNodeBackoff = Duration(minutes: 5);
const String _messageCollectionsBootstrapOperationName =
    'MessageCollectionsPubSubManager.bootstrapOnNegotiations';
const String _messageCollectionsRefreshOperationName =
    'MessageCollectionsPubSubManager.refreshFromServer';
const int _collectionIdMaxBytes = 128;

sealed class MessageCollectionSyncItem {
  const MessageCollectionSyncItem();

  String get itemId;
  String get collectionId;
  DateTime get updatedAt;
  bool get active;
}

final class MessageCollectionSyncPayload extends MessageCollectionSyncItem {
  const MessageCollectionSyncPayload({
    required this.collectionId,
    required this.chatId,
    required this.messageReferenceId,
    required this.updatedAt,
    required this.active,
    required this.sourceId,
    this.emailAccountJid,
    this.messageStanzaId,
    this.messageOriginId,
    this.messageMucStanzaId,
  });

  @override
  final String collectionId;
  final String chatId;

  final String? emailAccountJid;
  final String messageReferenceId;
  final String? messageStanzaId;
  final String? messageOriginId;
  final String? messageMucStanzaId;
  @override
  final DateTime updatedAt;
  @override
  final bool active;
  final String sourceId;

  @override
  String get itemId => itemIdFor(
    collectionId: collectionId,
    chatId: chatId,
    emailAccountJid: emailAccountJid,
    messageReferenceId: messageReferenceId,
  );

  Set<String> get aliases => <String>{
    messageReferenceId,
    ?messageStanzaId,
    ?messageOriginId,
    ?messageMucStanzaId,
  };

  static String itemIdFor({
    required String collectionId,
    required String chatId,
    required String messageReferenceId,
    String? emailAccountJid,
  }) {
    final identity = emailAccountJid == null
        ? '$collectionId\n$chatId\n$messageReferenceId'
        : 'email\n$collectionId\n$emailAccountJid\n$chatId\n$messageReferenceId';
    final digest = crypto.sha256.convert(utf8.encode(identity));
    return digest.toString();
  }

  static MessageCollectionSyncPayload? fromXml(
    mox.XMLNode node, {
    String? itemId,
  }) {
    if (node.tag != _entryTag) return null;
    if (node.attributes['xmlns']?.toString() != messageCollectionsPubSubNode) {
      return null;
    }
    final collectionId = _normalizeCollectionId(
      node.attributes[_collectionIdAttr]?.toString(),
    );
    final rawEmailAccount = node.attributes[_emailAccountAttr]?.toString();
    final emailAccountJid = normalizeMailbox(rawEmailAccount);
    if (rawEmailAccount != null && emailAccountJid == null) return null;
    final rawMessageReferenceId = node.attributes[_messageReferenceIdAttr]
        ?.toString();
    final rawMessageStanzaId = node.attributes[_messageStanzaIdAttr]
        ?.toString();
    final rawMessageOriginId = node.attributes[_messageOriginIdAttr]
        ?.toString();
    final rawMessageMucStanzaId = node.attributes[_messageMucStanzaIdAttr]
        ?.toString();
    final messageStanzaId = normalizeXmppReference(rawMessageStanzaId);
    final messageMucStanzaId = normalizeXmppReference(rawMessageMucStanzaId);
    final messageOriginId = _parseOriginReference(
      rawMessageOriginId,
      hasXmppAlias: messageStanzaId != null || messageMucStanzaId != null,
    );
    final messageReferenceId = _parseCanonicalReference(
      value: rawMessageReferenceId,
      messageStanzaId: messageStanzaId,
      messageOriginId: messageOriginId,
      messageMucStanzaId: messageMucStanzaId,
    );
    final rawUpdatedAt = node.attributes[_updatedAtAttr]?.toString().trim();
    final parsedUpdatedAt = rawUpdatedAt == null || rawUpdatedAt.isEmpty
        ? null
        : DateTime.tryParse(rawUpdatedAt)?.toUtc();
    if (collectionId == null ||
        messageReferenceId == null ||
        parsedUpdatedAt == null) {
      return null;
    }
    final isEmail =
        messageStanzaId == null &&
        messageMucStanzaId == null &&
        messageOriginId == messageReferenceId &&
        normalizeEmailReference(messageReferenceId) == messageReferenceId;
    if (emailAccountJid != null && !isEmail) return null;
    final peer = node.attributes[_chatJidAttr]?.toString();
    final chatId = isEmail
        ? normalizeMailbox(peer)
        : peer?.validatedBareJid(maxBytes: syncAddressMaxBytes);
    if (chatId == null) return null;
    final active = _parseBoolAttr(node.attributes[_activeAttr]) ?? true;
    final sourceId = _normalizeSourceId(
      node.attributes[_sourceIdAttr]?.toString(),
    );
    final payload = MessageCollectionSyncPayload(
      collectionId: collectionId,
      chatId: chatId,
      emailAccountJid: emailAccountJid,
      messageReferenceId: messageReferenceId,
      messageStanzaId: messageStanzaId,
      messageOriginId: messageOriginId,
      messageMucStanzaId: messageMucStanzaId,
      updatedAt: parsedUpdatedAt,
      active: active,
      sourceId: sourceId,
    );
    if (itemId != null && payload.itemId != itemId) {
      return null;
    }
    return payload;
  }

  static String? _parseCanonicalReference({
    required String? value,
    required String? messageStanzaId,
    required String? messageOriginId,
    required String? messageMucStanzaId,
  }) {
    final normalized = value?.trim();
    if (normalized == null ||
        normalized.isEmpty ||
        _isLegacyReferenceValue(normalized)) {
      return null;
    }
    if (messageMucStanzaId == normalized) {
      return messageMucStanzaId;
    }
    if (messageStanzaId == normalized) {
      return messageStanzaId;
    }
    if (messageOriginId == normalized) {
      return messageOriginId;
    }
    if (messageStanzaId == null && messageMucStanzaId == null) {
      final emailReference = normalizeEmailReference(normalized);
      if (emailReference != null) {
        return emailReference;
      }
    }
    return normalizeXmppReference(normalized);
  }

  static String? _parseOriginReference(
    String? value, {
    required bool hasXmppAlias,
  }) {
    final normalized = value?.trim();
    if (normalized == null ||
        normalized.isEmpty ||
        _isLegacyReferenceValue(normalized)) {
      return null;
    }
    if (!hasXmppAlias) {
      final emailReference = normalizeEmailReference(normalized);
      if (emailReference != null) {
        return emailReference;
      }
    }
    return normalizeXmppReference(normalized);
  }

  static String? normalizeXmppReference(String? value) {
    final normalized = normalizeWireMessageReferenceValue(value);
    if (normalized == null || _isLegacyReferenceValue(normalized)) {
      return null;
    }
    return normalized;
  }

  static String? normalizeEmailReference(String? value) {
    final genuine = genuineEmailMessageId(value);
    final normalized = normalizeWireMessageReferenceValue(genuine);
    if (normalized == null ||
        !normalized.contains('@') ||
        _isLegacyReferenceValue(normalized)) {
      return null;
    }
    return normalized;
  }

  static bool _isLegacyReferenceValue(String? value) =>
      isLegacyWireMessageReferenceValue(value);

  mox.XMLNode toXml() {
    final stanzaId = normalizeXmppReference(messageStanzaId);
    final mucStanzaId = normalizeXmppReference(messageMucStanzaId);
    final originId = _parseOriginReference(
      messageOriginId,
      hasXmppAlias: stanzaId != null || mucStanzaId != null,
    );
    return mox.XMLNode.xmlns(
      tag: _entryTag,
      xmlns: messageCollectionsPubSubNode,
      attributes: {
        _collectionIdAttr: collectionId,
        _chatJidAttr: chatId,
        _emailAccountAttr: ?emailAccountJid,
        _messageReferenceIdAttr: messageReferenceId,
        _updatedAtAttr: updatedAt.toUtc().toIso8601String(),
        _activeAttr: active ? '1' : '0',
        _sourceIdAttr: sourceId,
        _messageStanzaIdAttr: ?stanzaId,
        _messageOriginIdAttr: ?originId,
        _messageMucStanzaIdAttr: ?mucStanzaId,
      },
    );
  }

  static String? _normalizeCollectionId(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    if (!isWithinUtf8ByteLimit(normalized, maxBytes: _collectionIdMaxBytes)) {
      return null;
    }
    return normalized;
  }

  static String? normalizeMailbox(String? value) {
    if (value == null ||
        !isWithinUtf8ByteLimit(value, maxBytes: syncAddressMaxBytes)) {
      return null;
    }
    return validatedEmailAddress(value)?.toLowerCase();
  }

  static bool? _parseBoolAttr(Object? value) {
    final normalized = value?.toString().trim().toLowerCase();
    return switch (normalized) {
      '1' || 'true' => true,
      '0' || 'false' => false,
      _ => null,
    };
  }

  static String _normalizeSourceId(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) {
      return syncLegacySourceId;
    }
    final clamped = clampUtf8Value(normalized, maxBytes: syncSourceIdMaxBytes);
    if (clamped == null || clamped.trim().isEmpty) {
      return syncLegacySourceId;
    }
    return clamped;
  }
}

final class MessageCollectionRecordSyncPayload
    extends MessageCollectionSyncItem {
  const MessageCollectionRecordSyncPayload({
    required this.collectionId,
    required this.updatedAt,
    required this.active,
  });

  @override
  final String collectionId;
  @override
  final DateTime updatedAt;
  @override
  final bool active;

  @override
  String get itemId => itemIdFor(collectionId: collectionId);

  static const _itemIdPrefix = 'collection:';

  static bool isDefinitionId(String id) => id.startsWith(_itemIdPrefix);

  static String itemIdFor({required String collectionId}) {
    final digest = crypto.sha256.convert(utf8.encode(collectionId));
    return '$_itemIdPrefix$digest';
  }

  static MessageCollectionRecordSyncPayload? fromXml(
    mox.XMLNode node, {
    String? itemId,
  }) {
    if (node.tag != _collectionTag) return null;
    if (node.attributes['xmlns']?.toString() != messageCollectionsPubSubNode) {
      return null;
    }
    final collectionId = MessageCollectionSyncPayload._normalizeCollectionId(
      node.attributes[_collectionIdAttr]?.toString(),
    );
    final rawUpdatedAt = node.attributes[_updatedAtAttr]?.toString().trim();
    final parsedUpdatedAt = rawUpdatedAt == null || rawUpdatedAt.isEmpty
        ? null
        : DateTime.tryParse(rawUpdatedAt)?.toUtc();
    if (collectionId == null || parsedUpdatedAt == null) {
      return null;
    }
    final payload = MessageCollectionRecordSyncPayload(
      collectionId: collectionId,
      updatedAt: parsedUpdatedAt,
      active:
          MessageCollectionSyncPayload._parseBoolAttr(
            node.attributes[_activeAttr],
          ) ??
          true,
    );
    if (itemId != null && payload.itemId != itemId) {
      return null;
    }
    return payload;
  }

  mox.XMLNode toXml() {
    return mox.XMLNode.xmlns(
      tag: _collectionTag,
      xmlns: messageCollectionsPubSubNode,
      attributes: {
        _collectionIdAttr: collectionId,
        _updatedAtAttr: updatedAt.toUtc().toIso8601String(),
        _activeAttr: active ? '1' : '0',
      },
    );
  }
}

final class MessageCollectionSyncUpdatedEvent extends mox.XmppEvent {
  MessageCollectionSyncUpdatedEvent(this.payload);
  final MessageCollectionSyncItem payload;
}

abstract class _FolderNode<T extends MessageCollectionSyncItem>
    extends PepItemPubSubNodeManager<T> {
  _FolderNode(this.nodeId, this.maxItemsValue) : super(nodeId);
  @override
  final String nodeId;
  @override
  final String maxItemsValue;
  @override
  String get defaultMaxItemsValue => _defaultMaxItems;
  @override
  Duration get ensureNodeBackoff => _ensureNodeBackoff;
  @override
  String get bootstrapOperationName =>
      _messageCollectionsBootstrapOperationName;
  @override
  String get refreshOperationName => _messageCollectionsRefreshOperationName;
  @override
  XmppOperationKind? get operationKind => null;
  @override
  final rateLimiter = SyncRateLimiter(messageCollectionSyncRateLimit);
  @override
  List<mox.AccessModel> get candidateAccessModels => const [
    mox.AccessModel.whitelist,
  ];
  @override
  bool get allowReadableNodeFallback => false;
  @override
  bool get rebuildNodeOnPurge => false;
  @override
  bool get emitRetractionsOnClear => false;
  @override
  bool get emitRetractionsFromCompleteSnapshot => false;
  @override
  bool get treatMissingNodeAsEmptySnapshot => true;
  @override
  int get historyPageSize => 20;
  @override
  String itemIdOf(T payload) => payload.itemId;
  @override
  void emitUpdatePayload(T payload) =>
      getAttributes().sendEvent(MessageCollectionSyncUpdatedEvent(payload));
  @override
  void handleNotificationCacheOverflow(T payload) => emitUpdatePayload(payload);
  @override
  void emitRetractionId(String itemId) {}
  @override
  T mergeIncomingNotification(T incoming, {T? cached}) =>
      mergeRefreshedItem(incoming, cached: cached);
  @override
  T mergeRefreshedItem(T incoming, {T? cached}) =>
      cached != null &&
          (cached.updatedAt.isAfter(incoming.updatedAt) ||
              (cached.updatedAt == incoming.updatedAt && !cached.active))
      ? cached
      : incoming;

  Future<T?> publishIfNewer(T candidate, bool Function() current) async {
    if (!current()) return null;
    await ensureNode();
    if (!current()) return null;
    final remote = await readItem(candidate.itemId, emitOperationEvents: false);
    if (!remote.success || !current()) return null;
    final stored = remote.item;
    if (stored != null) {
      final winner = mergeRefreshedItem(candidate, cached: stored);
      if (identical(winner, stored) ||
          payloadToXml(candidate).toXml() == payloadToXml(stored).toXml()) {
        return stored;
      }
    }
    return await publishConfirmedItem(candidate) ? candidate : null;
  }

  @override
  mox.XMLNode payloadToXml(T payload);

  @override
  Future<void> handleItemRetractions(Iterable<String> itemIds) async {
    for (final id in itemIds) {
      final read = await readItem(id, emitOperationEvents: false);
      if (read.item case final item? when read.success) {
        final merged = mergeRefreshedItem(item, cached: cache[id]);
        cache[id] = merged;
        emitUpdatePayload(merged);
      }
    }
  }
}

final class FolderContentsNode
    extends _FolderNode<MessageCollectionSyncPayload> {
  FolderContentsNode(this.collectionId, String maxItems)
    : super(nodeFor(collectionId), maxItems);
  final historyQueue = AsyncQueue();

  @override
  int get itemsPerRequest => historyPageSize;

  bool hasMore(int stream) => !historyComplete(stream) || !coversStream(stream);

  @override
  Duration get ensureNodeBackoff => Duration.zero;

  static String nodeFor(String id) =>
      '$folderCatalogNode/${crypto.sha256.convert(utf8.encode(id))}';
  final String collectionId;
  @override
  MessageCollectionSyncPayload? parsePayload(
    mox.XMLNode payload, {
    String? itemId,
  }) {
    final ref = MessageCollectionSyncPayload.fromXml(payload, itemId: itemId);
    return ref?.collectionId == collectionId ? ref : null;
  }

  @override
  mox.XMLNode payloadToXml(MessageCollectionSyncPayload payload) =>
      payload.toXml();
}

final class MessageCollectionsPubSubManager
    extends _FolderNode<MessageCollectionRecordSyncPayload> {
  MessageCollectionsPubSubManager({String maxItems = _defaultMaxItems})
    : super(folderCatalogNode, maxItems);
  final _contents = <String, FolderContentsNode>{};
  FolderContentsNode contents(String collectionId) {
    final id = FolderContentsNode.nodeFor(collectionId);
    return _contents.putIfAbsent(
      id,
      () =>
          FolderContentsNode(collectionId, maxItemsValue)
            ..register(getAttributes()),
    );
  }

  FolderContentsNode? _eventContents(mox.XmppEvent event) {
    final id = switch (event) {
      mox.PubSubNotificationEvent(:final item) => item.node,
      mox.PubSubItemsRetractedEvent(:final node) => node,
      PubSubItemsRefreshedEvent(:final node) => node,
      PubSubSubscriptionChangedEvent(:final node) => node,
      mox.PubSubNodeDeletedEvent(:final node) => node,
      mox.PubSubNodePurgedEvent(:final node) => node,
      _ => null,
    };
    final known = _contents[id];
    if (known != null ||
        event is! mox.PubSubNotificationEvent ||
        id == null ||
        !id.startsWith('$folderCatalogNode/')) {
      return known;
    }
    final xml = event.item.payload;
    if (xml == null ||
        !event.isFromPepOwner(
          getAttributes().getConnectionSettings().jid.toBare(),
        )) {
      return null;
    }
    final ref = MessageCollectionSyncPayload.fromXml(
      xml,
      itemId: event.item.id,
    );
    if (ref == null || FolderContentsNode.nodeFor(ref.collectionId) != id) {
      return null;
    }
    return contents(ref.collectionId);
  }

  @override
  bool handlesPubSubEvent(mox.XmppEvent event) =>
      super.handlesPubSubEvent(event) ||
      _eventContents(event)?.handlesPubSubEvent(event) == true;

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    final node = _eventContents(event);
    if (node == null) {
      await super.onXmppEvent(event);
    } else if (node.handlesPubSubEvent(event)) {
      await node.onXmppEvent(event);
    }
  }

  @override
  MessageCollectionRecordSyncPayload? parsePayload(
    mox.XMLNode payload, {
    String? itemId,
  }) => MessageCollectionRecordSyncPayload.fromXml(payload, itemId: itemId);
  @override
  mox.XMLNode payloadToXml(MessageCollectionRecordSyncPayload payload) =>
      payload.toXml();

  FolderLegacyImport get legacyImport => FolderLegacyImport(this);
  @override
  bool ignoreUnparsedPayload(mox.XMLNode payload, {String? itemId}) =>
      FolderLegacyImport.isMarker(payload, itemId);
}

final class FolderLegacyImport {
  FolderLegacyImport(this.catalog);
  final MessageCollectionsPubSubManager catalog;
  static final _legacyItemId = RegExp(r'^(collection:)?[0-9a-f]{64}$');
  static const definitions = 'imported-definitions';
  static const references = 'imported-references';
  static bool isMarker(mox.XMLNode xml, String? id) =>
      (id == definitions || id == references) &&
      xml.tag == 'imported' &&
      xml.attributes['xmlns'] == folderCatalogNode &&
      xml.attributes['stage'] == id;

  PubSubManager? get _pubsub =>
      catalog.getAttributes().getManagerById<PubSubManager>(mox.pubsubManager);
  mox.JID get _host =>
      catalog.getAttributes().getConnectionSettings().jid.toBare();

  Future<moxlib.Result<mox.PubSubError, mox.PubSubItem>> _readItem(
    String node,
    String id,
  ) async {
    final pubsub = _pubsub;
    if (pubsub == null) return moxlib.Result(mox.UnknownPubSubError());
    return pubsub
        .getItem(_host, node, id, emitOperationEvents: false)
        .timeout(
          PubSubManager.itemRequestTimeout,
          onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
        );
  }

  Future<bool?> complete(String stage) async {
    final result = await _readItem(folderCatalogNode, stage);
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      return error is mox.ItemNotFoundError || error is mox.NoItemReturnedError
          ? false
          : null;
    }
    final item = result.get<mox.PubSubItem>();
    return item.node == folderCatalogNode &&
            item.id == stage &&
            item.hasValidOwnerPublisher(_host) &&
            item.payload != null &&
            isMarker(item.payload!, stage)
        ? true
        : null;
  }

  Future<bool> finish(String stage) async {
    final pubsub = _pubsub;
    if (pubsub == null) return false;
    return pubsub.publishControlItem(
      _host,
      folderCatalogNode,
      stage,
      mox.XMLNode.xmlns(
        tag: 'imported',
        xmlns: folderCatalogNode,
        attributes: {'stage': stage},
      ),
      options: mox.PubSubPublishOptions(
        accessModel: 'whitelist',
        persistItems: true,
        maxItems: catalog.maxItemsValue,
      ),
    );
  }

  final _inventory = <FolderContentsNode, Set<String>>{};
  final _pending =
      <FolderContentsNode, Map<String, MessageCollectionSyncPayload>>{};
  bool get hasPendingRetention => _pending.isNotEmpty;

  static int _newestFirst(
    MessageCollectionSyncPayload a,
    MessageCollectionSyncPayload b,
  ) {
    final date = b.updatedAt.compareTo(a.updatedAt);
    if (date != 0) return date;
    if (a.active != b.active) return a.active ? 1 : -1;
    return 0;
  }

  void retain(MessageCollectionSyncPayload item) {
    final node = catalog.contents(item.collectionId);
    final candidates = _pending.putIfAbsent(node, () => {});
    final id = item.itemId;
    candidates[id] = node.mergeRefreshedItem(item, cached: candidates[id]);
    if (candidates.length > int.parse(node.maxItemsValue)) {
      final oldest = candidates.entries.reduce((a, b) {
        final order = _newestFirst(a.value, b.value);
        if (order != 0) return order > 0 ? a : b;
        return a.key.compareTo(b.key) > 0 ? a : b;
      });
      candidates.remove(oldest.key);
    }
  }

  Future<MessageCollectionSyncPayload?> publishReference(
    MessageCollectionSyncPayload reference,
    bool Function() current,
  ) async {
    final node = catalog.contents(reference.collectionId);
    if (!_pending.containsKey(node)) {
      final limit = int.parse(node.maxItemsValue);
      var ids = _inventory[node];
      if (ids == null ||
          (ids.length == limit - 1 && !ids.contains(reference.itemId))) {
        final existing = await _ids(node.nodeId);
        if (existing == null || !current()) return null;
        ids = _inventory[node] = existing.toSet();
      }
      if (ids.length < limit) {
        final saved = await node.publishIfNewer(reference, current);
        if (saved != null) ids.add(saved.itemId);
        return saved;
      }
      final snapshot = await node.fetchSnapshot();
      if (!snapshot.isComplete || !current()) return null;
      snapshot.items.forEach(retain);
    }
    final winner = node.mergeRefreshedItem(
      reference,
      cached: _pending[node]?[reference.itemId],
    );
    retain(winner);
    return winner;
  }

  Future<bool> confirmRetention(
    bool Function() current, {
    required Future<void> Function(Iterable<MessageCollectionSyncPayload>)
    checkpoint,
  }) async {
    for (final entry in _pending.entries) {
      final node = entry.key;
      final retained = entry.value;
      final inserted = <String>{};
      final remote = <String, MessageCollectionSyncPayload>{};
      while (current()) {
        final refresh = remote.isEmpty;
        if (refresh) {
          final snapshot = await node.fetchSnapshot();
          if (!snapshot.isComplete || !current()) return false;
          for (final item in snapshot.items) {
            remote[item.itemId] = item;
            retain(item);
          }
        }
        final missing = <MessageCollectionSyncPayload>[];
        for (final candidate in retained.entries) {
          final stored = remote[candidate.key];
          if (stored == null || _newestFirst(candidate.value, stored) < 0) {
            missing.add(candidate.value);
          }
        }
        if (missing.isEmpty) break;
        if (refresh) await checkpoint(retained.values);
        missing.sort(_newestFirst);
        for (final item in missing.reversed.take(node.historyPageSize)) {
          if (!current()) return false;
          final id = item.itemId;
          if (!remote.containsKey(id) && !inserted.add(id)) return false;
          final saved = await node.publishIfNewer(item, current);
          if (saved == null || !current()) return false;
          remote[id] = saved;
          if (_newestFirst(saved, item) < 0) {
            retain(saved);
            remote.clear();
            break;
          }
        }
        if (remote.isEmpty) continue;
        final ids = await _ids(node.nodeId);
        if (ids == null || !current()) return false;
        final actual = ids.toSet();
        remote.removeWhere((id, _) => !actual.contains(id));
        if (remote.length != actual.length) remote.clear();
      }
      if (!current()) return false;
      await checkpoint(const []);
    }
    return current();
  }

  Future<List<String>?> ids() async => (await _ids(
    messageCollectionsPubSubNode,
  ))?.where(_legacyItemId.hasMatch).toList();

  Future<List<String>?> _ids(String node) async {
    final pubsub = _pubsub;
    if (pubsub == null) return null;
    final result = await pubsub.getItemIds(_host, node);
    if (result.error is mox.ItemNotFoundError && result.itemIds.isEmpty) {
      return [];
    }
    return result.isComplete && result.error == null ? result.itemIds : null;
  }

  Future<({bool success, MessageCollectionSyncItem? item})> read(
    String id,
  ) async {
    final result = await _readItem(messageCollectionsPubSubNode, id);
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      return (
        success:
            error is mox.ItemNotFoundError || error is mox.NoItemReturnedError,
        item: null,
      );
    }
    final item = result.get<mox.PubSubItem>();
    final xml = item.payload;
    if (xml == null ||
        item.id != id ||
        item.node != messageCollectionsPubSubNode ||
        !item.hasValidOwnerPublisher(_host)) {
      return (success: false, item: null);
    }
    final payload = MessageCollectionRecordSyncPayload.isDefinitionId(id)
        ? MessageCollectionRecordSyncPayload.fromXml(xml, itemId: id)
        : MessageCollectionSyncPayload.fromXml(xml, itemId: id);
    return (success: payload != null, item: payload);
  }
}
