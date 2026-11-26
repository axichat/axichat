// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/pubsub/pep_item_pubsub_node_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

const String chatSettingsPubSubNode = 'urn:axi:chat-settings';
const String chatSettingsNotifyFeature = 'urn:axi:chat-settings+notify';
const int chatSettingsSyncMaxPayloadBytes = 32 * 1024;
const int chatSettingsSyncSourceIdMaxBytes = 128;

const String _chatSettingsTag = 'chat-settings';
const String _chatSettingsDataTag = 'data';
const String _addressAttr = 'address';
const String _accountAttr = 'account';
const String _updatedAtAttr = 'updated_at';
const String _sourceIdAttr = 'source_id';
const String _defaultMaxItems = '1000';
const Duration _ensureNodeBackoff = Duration(minutes: 5);
const String _bootstrapOperationName =
    'ChatSettingsPubSubManager.bootstrapOnNegotiations';
const String _refreshOperationName =
    'ChatSettingsPubSubManager.refreshFromServer';

final class ChatSettingsSyncPayload {
  const ChatSettingsSyncPayload({
    required this.accountJid,
    required this.addressKey,
    required this.settings,
    required this.updatedAt,
    required this.sourceId,
  });

  final String? accountJid;
  final String addressKey;
  final Map<String, dynamic> settings;
  final DateTime updatedAt;
  final String? sourceId;

  String get itemId => switch (accountJid) {
    final accountJid? => itemIdForAccount(
      accountJid: accountJid,
      addressKey: addressKey,
    ),
    null => itemIdFor(addressKey: addressKey),
  };

  String? get encodedSettings => encodeSettingsData(
    accountJid == null
        ? legacySettingsData(settings)
        : completeSettingsData(settings),
  );

  static String itemIdFor({required String addressKey}) {
    return ChatSettingsSyncIdentity(
      accountJid: null,
      addressKey: addressKey,
    ).itemId;
  }

  static String itemIdForAccount({
    required String accountJid,
    required String addressKey,
  }) {
    return ChatSettingsSyncIdentity(
      accountJid: accountJid,
      addressKey: addressKey,
    ).itemId;
  }

  static String? encodeSettingsData(Object? raw) {
    final normalized = normalizeSettingsData(raw);
    if (normalized == null) {
      return null;
    }
    final encoded = jsonEncode(normalized);
    if (!isWithinUtf8ByteLimit(
      encoded,
      maxBytes: chatSettingsSyncMaxPayloadBytes,
    )) {
      return null;
    }
    return encoded;
  }

  static Map<String, dynamic>? decodeSettingsData(String? raw) {
    final normalized = raw?.trim();
    if (normalized == null || normalized.isEmpty) {
      return const <String, dynamic>{};
    }
    if (!isWithinUtf8ByteLimit(
      normalized,
      maxBytes: chatSettingsSyncMaxPayloadBytes,
    )) {
      SafeLogging.traceRefresh('chat settings data exceeds byte limit');
      return null;
    }
    try {
      final decoded = jsonDecode(normalized);
      if (decoded is! Map) {
        SafeLogging.traceRefresh('chat settings data is not a JSON object');
        return null;
      }
      return normalizeSettingsData(decoded);
    } on FormatException {
      SafeLogging.traceRefresh('chat settings data is invalid JSON');
      return null;
    }
  }

  static Map<String, dynamic>? normalizeSettingsData(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final settings = <String, dynamic>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      if (ChatConversationSetting.values.any((field) => field.syncKey == key)) {
        if (entry.value is bool) settings[key] = entry.value;
        continue;
      }
      final settingId = settingIdForKey(key);
      if (settingId == null) {
        continue;
      }
      if (entry.value == null) {
        settings[key] = null;
        continue;
      }
      final value = _normalizeSettingValue(settingId, entry.value);
      if (value != null) {
        settings[key] = value;
      }
    }
    return Map<String, dynamic>.unmodifiable(settings);
  }

  static ChatSettingsSyncPayload? fromXml(mox.XMLNode node, {String? itemId}) {
    ChatSettingsSyncPayload? reject(String reason) {
      SafeLogging.traceRefresh('chat settings rejected reason=$reason');
      return null;
    }

    if (node.tag != _chatSettingsTag) {
      return reject('tag');
    }
    if (node.attributes['xmlns']?.toString() != chatSettingsPubSubNode) {
      return reject('namespace');
    }
    final addressKey = normalizedAddressValue(
      node.attributes[_addressAttr]?.toString(),
    );
    final accountAttributePresent = node.attributes.containsKey(_accountAttr);
    final accountJid = normalizedAddressValue(
      node.attributes[_accountAttr]?.toString(),
    );
    final rawUpdatedAt = node.attributes[_updatedAtAttr]?.toString().trim();
    if (addressKey == null) return reject('address');
    if (accountAttributePresent && accountJid == null) return reject('account');
    final updatedAt = rawUpdatedAt == null
        ? null
        : DateTime.tryParse(rawUpdatedAt)?.toUtc();
    if (updatedAt == null) {
      return reject('timestamp');
    }
    final settings = decodeSettingsData(
      node.firstTag(_chatSettingsDataTag)?.innerText(),
    );
    if (settings == null) {
      return reject('settings data');
    }
    if (accountJid == null &&
        ChatConversationSetting.values.any(
          (field) => settings[field.syncKey] is bool,
        )) {
      return reject('account required');
    }
    final payload = ChatSettingsSyncPayload(
      accountJid: accountJid,
      addressKey: addressKey,
      settings: accountJid == null ? legacySettingsData(settings) : settings,
      updatedAt: updatedAt,
      sourceId: _normalizeSourceId(node.attributes[_sourceIdAttr]?.toString()),
    );
    final resolvedItemId = itemId?.trim();
    if (resolvedItemId != null &&
        resolvedItemId.isNotEmpty &&
        resolvedItemId != payload.itemId) {
      return reject('item ID');
    }
    return payload;
  }

  mox.XMLNode toXml() {
    if (accountJid == null &&
        ChatConversationSetting.values.any(
          (field) => settings[field.syncKey] is bool,
        )) {
      throw StateError('Conversation settings require an account JID.');
    }
    final encodedSettings = this.encodedSettings;
    if (encodedSettings == null) {
      throw StateError('Chat settings sync payload is not serializable.');
    }
    return mox.XMLNode.xmlns(
      tag: _chatSettingsTag,
      xmlns: chatSettingsPubSubNode,
      attributes: {
        _addressAttr: addressKey,
        _accountAttr: ?accountJid,
        _updatedAtAttr: updatedAt.toUtc().toIso8601String(),
        _sourceIdAttr: ?_normalizeSourceId(sourceId),
      },
      children: [mox.XMLNode(tag: _chatSettingsDataTag, text: encodedSettings)],
    );
  }

  static Map<String, dynamic> legacySettingsData(
    Map<String, dynamic> settings,
  ) => Map<String, dynamic>.unmodifiable({
    for (final settingId in ChatSettingId.syncedSettings)
      if (settingId != ChatSettingId.requestPlacement)
        settingId.syncKey: settings[settingId.syncKey],
  });

  static Map<String, dynamic> completeSettingsData(
    Map<String, dynamic> settings,
  ) {
    return Map<String, dynamic>.unmodifiable({
      for (final settingId in ChatSettingId.syncedSettings)
        if (settingId != ChatSettingId.requestPlacement ||
            settings.containsKey(settingId.syncKey))
          settingId.syncKey: settings.containsKey(settingId.syncKey)
              ? settings[settingId.syncKey]
              : null,
      for (final field in ChatConversationSetting.values)
        if (settings[field.syncKey] is bool)
          field.syncKey: settings[field.syncKey],
    });
  }

  static ChatSettingId? settingIdForKey(String key) {
    for (final settingId in ChatSettingId.syncedSettings) {
      if (settingId.syncKey == key) {
        return settingId;
      }
    }
    return null;
  }

  static Object? _normalizeSettingValue(
    ChatSettingId settingId,
    Object? value,
  ) {
    return switch (settingId) {
      ChatSettingId.requestPlacement => switch (value) {
        'requests' => ChatRequestPlacement.requests.name,
        'chats' => ChatRequestPlacement.chats.name,
        _ => null,
      },
      ChatSettingId.attachmentAutoDownload => switch (value?.toString()) {
        'allowed' => AttachmentAutoDownload.allowed.name,
        'blocked' => AttachmentAutoDownload.blocked.name,
        _ => null,
      },
      ChatSettingId.notificationPreview => switch (value?.toString()) {
        'show' => NotificationPreviewSetting.show.name,
        'hide' => NotificationPreviewSetting.hide.name,
        _ => null,
      },
      ChatSettingId.notificationBehavior => switch (value?.toString()) {
        'muted' => ChatNotificationBehavior.muted.name,
        'alwaysNotify' => ChatNotificationBehavior.alwaysNotify.name,
        _ => null,
      },
      _ => value is bool ? value : null,
    };
  }

  static String? _normalizeSourceId(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final clamped = clampUtf8Value(
      trimmed,
      maxBytes: chatSettingsSyncSourceIdMaxBytes,
    );
    if (clamped == null || clamped.trim().isEmpty) {
      return null;
    }
    return clamped;
  }
}

sealed class ChatSettingsSyncUpdate {
  const ChatSettingsSyncUpdate();
}

final class ChatSettingsSyncUpdated extends ChatSettingsSyncUpdate {
  const ChatSettingsSyncUpdated(this.payload);

  final ChatSettingsSyncPayload payload;
}

final class ChatSettingsSyncRetracted extends ChatSettingsSyncUpdate {
  const ChatSettingsSyncRetracted(this.itemId);

  final String itemId;
}

final class ChatSettingsSyncUpdatedEvent extends mox.XmppEvent {
  ChatSettingsSyncUpdatedEvent(this.payload);

  final ChatSettingsSyncPayload payload;
}

final class ChatSettingsSyncRetractedEvent extends mox.XmppEvent {
  ChatSettingsSyncRetractedEvent(this.itemId);

  final String itemId;
}

final class ChatSettingsPubSubManager
    extends PepItemPubSubNodeManager<ChatSettingsSyncPayload>
    implements PubSubHubDelegate {
  ChatSettingsPubSubManager({String? maxItems})
    : _maxItems = maxItems ?? _defaultMaxItems,
      super(managerId);

  static const String managerId = 'axi.chat.settings';

  final String _maxItems;
  ({int stream, int revision, Set<String> ids, int attempts})?
  _unresolvedSnapshot;
  static const _maxTargetedAttempts = 8;
  static const _targetedReadBatchSize = 4;

  Set<String> unresolvedSnapshotIds(int stream) {
    final snapshot = _unresolvedSnapshot;
    if (snapshot == null ||
        snapshot.stream != stream ||
        snapshot.revision != nodeSession.subscriptionRevision) {
      return const {};
    }
    return snapshot.ids;
  }

  @override
  final SyncRateLimiter rateLimiter = SyncRateLimiter(settingsSyncRateLimit);

  final StreamController<ChatSettingsSyncUpdate> _updatesController =
      StreamController<ChatSettingsSyncUpdate>.broadcast();

  Stream<ChatSettingsSyncUpdate> get updates => _updatesController.stream;

  @override
  String get nodeId => chatSettingsPubSubNode;

  @override
  String get maxItemsValue => _maxItems;

  @override
  String get defaultMaxItemsValue => _defaultMaxItems;

  @override
  Duration get ensureNodeBackoff => _ensureNodeBackoff;

  @override
  String get bootstrapOperationName => _bootstrapOperationName;

  @override
  String get refreshOperationName => _refreshOperationName;

  @override
  XmppOperationKind? get operationKind => null;

  @override
  bool get publishAutoCreate => true;

  @override
  bool get treatMissingNodeAsEmptySnapshot => true;

  @override
  Future<void> close() async {
    if (_updatesController.isClosed) {
      return;
    }
    await _updatesController.close();
  }

  Future<bool> publishSettings(ChatSettingsSyncPayload payload) =>
      publishConfirmedItem(payload);

  Future<bool> retractSettings(String itemId) => retractItem(itemId);

  Future<List<({bool success, ChatSettingsSyncPayload? item})>> _recheckItems(
    List<String> ids,
  ) => Future.wait(ids.map((id) => readItem(id, emitOperationEvents: false)));

  Future<
    ({List<ChatSettingsSyncPayload> items, bool isSuccess, bool isComplete})
  >
  reconcileSnapshot(int stream, {required bool retryUnresolved}) =>
      syncOperation.run(
        visible: true,
        emit: getAttributes().sendEvent,
        action: () async {
          final revision = nodeSession.subscriptionRevision;
          final unresolved = _unresolvedSnapshot;
          if (unresolved != null) {
            SafeLogging.traceRefresh(
              'chat settings unresolved=${unresolved.ids.length} '
              'targeted=$retryUnresolved '
              'sameStream=${unresolved.stream == stream} '
              'sameSubscription=${unresolved.revision == revision} '
              'subscribed=${nodeSession.subscriptionReady}',
            );
          }
          if (retryUnresolved &&
              unresolved != null &&
              unresolved.stream == stream &&
              unresolved.revision == revision &&
              nodeSession.subscriptionReady &&
              unresolved.attempts < _maxTargetedAttempts) {
            final ids = unresolved.ids.take(_targetedReadBatchSize).toList();
            final reads = await _recheckItems(ids);
            if (reads.every((read) => !read.success)) {
              _unresolvedSnapshot = (
                stream: stream,
                revision: revision,
                attempts: unresolved.attempts + 1,
                ids: {...unresolved.ids.skip(ids.length), ...ids},
              );
              return (
                items: <ChatSettingsSyncPayload>[],
                isSuccess: true,
                isComplete: false,
              );
            }
          }
          _unresolvedSnapshot = null;
          return readItemSnapshot(
            emitOperationEvents: false,
            parseItem: parsePayload,
            recoverRejected: (ids) async {
              final pending = ids.toList(growable: false);
              final recovered = <String, ChatSettingsSyncPayload>{};
              for (
                var offset = 0;
                offset < pending.length;
                offset += _targetedReadBatchSize
              ) {
                final activity = XmppBootstrapActivity.current;
                if (activity?.isCurrent?.call() == false ||
                    nodeSession.subscriptionRevision != revision) {
                  return <String, ChatSettingsSyncPayload>{};
                }
                final results = await _recheckItems(
                  pending.skip(offset).take(_targetedReadBatchSize).toList(),
                );
                for (final read in results) {
                  if (read.item case final item?) recovered[item.itemId] = item;
                }
                activity?.recordProgress();
              }
              return nodeSession.subscriptionRevision == revision
                  ? recovered
                  : <String, ChatSettingsSyncPayload>{};
            },
            onVerifiedInventory: (ids) {
              if (ids.isNotEmpty) {
                _unresolvedSnapshot = (
                  stream: stream,
                  revision: revision,
                  ids: ids,
                  attempts: 0,
                );
              }
            },
          );
        },
        succeeded: (snapshot) => snapshot.isSuccess,
      );

  @override
  ChatSettingsSyncPayload? parsePayload(
    mox.XMLNode payload, {
    String? itemId,
  }) => ChatSettingsSyncPayload.fromXml(payload, itemId: itemId);

  @override
  String itemIdOf(ChatSettingsSyncPayload payload) => payload.itemId;

  @override
  mox.XMLNode payloadToXml(ChatSettingsSyncPayload payload) => payload.toXml();

  @override
  void emitUpdatePayload(ChatSettingsSyncPayload payload) {
    if (!_updatesController.isClosed) {
      _updatesController.add(ChatSettingsSyncUpdated(payload));
    }
    getAttributes().sendEvent(ChatSettingsSyncUpdatedEvent(payload));
  }

  @override
  void emitRetractionId(String itemId) {
    if (!_updatesController.isClosed) {
      _updatesController.add(ChatSettingsSyncRetracted(itemId));
    }
    getAttributes().sendEvent(ChatSettingsSyncRetractedEvent(itemId));
  }
}
