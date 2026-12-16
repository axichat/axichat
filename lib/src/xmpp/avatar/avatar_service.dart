// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

String _base64EncodeAvatarPublishPayload(Uint8List bytes) =>
    base64Encode(bytes);

const String _selfAvatarStateKeyName = 'self_avatar_state_v2';
const String _storedAvatarPathField = 'path';
const String _storedAvatarHashField = 'hash';
final _selfAvatarStateKey = XmppStateStore.registerKey(_selfAvatarStateKeyName);

const String _avatarRosterRefreshOperationName =
    'AvatarService.refreshRosterAvatarsOnNegotiations';
const String _avatarConversationRefreshOperationName =
    'AvatarService.refreshConversationAvatarsOnNegotiations';
final XmppOperationEvent _selfAvatarPublishStartEvent = XmppOperationEvent(
  kind: XmppOperationKind.selfAvatarPublish,
  stage: XmppOperationStage.start,
);
final XmppOperationEvent _selfAvatarPublishSuccessEvent = XmppOperationEvent(
  kind: XmppOperationKind.selfAvatarPublish,
  stage: XmppOperationStage.end,
);
final XmppOperationEvent _selfAvatarPublishFailureEvent = XmppOperationEvent(
  kind: XmppOperationKind.selfAvatarPublish,
  stage: XmppOperationStage.end,
  isSuccess: false,
);

final class RoomVCardAvatarUpdatedEvent extends mox.XmppEvent {
  RoomVCardAvatarUpdatedEvent(this.jid, this.hash);

  final mox.JID jid;
  final String hash;
}

class RoomAwareUserAvatarManager extends mox.UserAvatarManager {
  RoomAwareUserAvatarManager({this.shouldSkipJid});

  static const String _metadataTag = 'metadata';
  static const String _infoTag = 'info';
  static const int _maxMetadataItems = 1;
  static const bool _skipAvatarJidDefault = false;

  final bool Function(mox.JID jid)? shouldSkipJid;

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is PubSubItemsRefreshedEvent) {
      fireAndForget(() => _handleRefreshEvent(event));
      return;
    }

    if (event is! mox.PubSubNotificationEvent) {
      return super.onXmppEvent(event);
    }

    fireAndForget(() async {
      if (event.item.node != mox.userAvatarMetadataXmlns) return;

      final fromRaw = event.from.trim();
      if (fromRaw.isEmpty) return;

      late final mox.JID from;
      try {
        from = mox.JID.fromString(fromRaw);
      } on Exception {
        return;
      }
      if (!event.item.hasValidOwnerPublisher(from)) return;
      if (_shouldSkipAvatarJid(from)) {
        logger.fine('Avatar notification skipped; jid marked skippable.');
        return;
      }

      if (event.item.payload case final payload?) {
        logger.fine('Avatar notification received with inline payload.');
        await _emitFromPayload(from: from, payload: payload);
        return;
      }

      final itemId = event.item.id.trim();
      logger.fine('Avatar notification received without payload; refreshing.');
      await _refreshMetadata(
        from: from,
        itemId: itemId.isNotEmpty ? itemId : null,
      );
    });
    return;
  }

  Future<void> _handleRefreshEvent(PubSubItemsRefreshedEvent event) async {
    if (event.node != mox.userAvatarMetadataXmlns) return;
    if (_shouldSkipAvatarJid(event.from)) {
      logger.fine('Avatar refresh event skipped; jid marked skippable.');
      return;
    }
    logger.fine('Avatar refresh event received; refreshing metadata.');
    await _refreshMetadata(from: event.from);
  }

  Future<void> _refreshMetadata({required mox.JID from, String? itemId}) async {
    if (_shouldSkipAvatarJid(from)) return;
    final pubsub = getAttributes().getManagerById<mox.PubSubManager>(
      mox.pubsubManager,
    );
    if (pubsub == null) {
      logger.fine('PubSubManager unavailable; cannot refresh avatar metadata.');
      return;
    }

    final result = await _readMetadataItems(
      pubsub,
      from.toBare(),
      itemId: itemId,
      isOwnAvatar: from.toBare() == getAttributes().getFullJID().toBare(),
      emit: getAttributes().sendEvent,
    );
    if (result.isType<mox.PubSubError>()) return;
    final items = result.get<List<mox.PubSubItem>>();
    if (items.isEmpty || !items.first.hasValidOwnerPublisher(from)) return;
    final payload = items.first.payload;
    if (payload != null) await _emitFromPayload(from: from, payload: payload);
  }

  static Future<moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>>
  _readMetadataItems(
    mox.PubSubManager pubsub,
    mox.JID jid, {
    String? itemId,
    required bool isOwnAvatar,
    required void Function(XmppOperationEvent) emit,
  }) =>
      XmppPubSubOperation(
        mox.userAvatarMetadataXmlns,
        XmppOperationKind.pubSubAvatarMetadata,
      ).run(
        visible: isOwnAvatar,
        emit: emit,
        succeeded: (result) =>
            !result.isType<mox.PubSubError>() ||
            result.get<mox.PubSubError>() is mox.ItemNotFoundError ||
            result.get<mox.PubSubError>() is mox.NoItemReturnedError,
        action: () async {
          const node = mox.userAvatarMetadataXmlns;
          if (itemId != null) {
            final item =
                await (pubsub is PubSubManager
                        ? pubsub.getItem(
                            jid,
                            node,
                            itemId,
                            emitOperationEvents: false,
                          )
                        : pubsub.getItem(jid, node, itemId))
                    .timeout(AvatarService._avatarRefreshTimeout);
            if (!item.isType<mox.PubSubError>() &&
                item.get<mox.PubSubItem>().payload != null) {
              return moxlib.Result([item.get<mox.PubSubItem>()]);
            }
          }
          Future<moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>> fetch(
            int? limit,
          ) =>
              (pubsub is PubSubManager
                      ? pubsub.getItems(
                          jid,
                          node,
                          maxItems: limit,
                          emitOperationEvents: false,
                        )
                      : pubsub.getItems(jid, node, maxItems: limit))
                  .timeout(AvatarService._avatarRefreshTimeout);
          final result = await fetch(_maxMetadataItems);
          if (result.isType<mox.PubSubError>()) {
            final error = result.get<mox.PubSubError>();
            if (error is mox.EjabberdMaxItemsError ||
                error is mox.MalformedResponseError ||
                error is mox.UnknownPubSubError) {
              return fetch(null);
            }
          }
          return result;
        },
      );

  bool _shouldSkipAvatarJid(mox.JID jid) =>
      shouldSkipJid?.call(jid) ?? _skipAvatarJidDefault;

  Future<void> _emitFromPayload({
    required mox.JID from,
    required mox.XMLNode payload,
  }) async {
    final metadata = parseMetadata(payload);
    if (metadata == null) return;
    getAttributes().sendEvent(mox.UserAvatarUpdatedEvent(from, metadata));
  }

  static List<mox.UserAvatarMetadata>? parseMetadata(mox.XMLNode payload) {
    if (payload.tag != _metadataTag ||
        payload.attributes['xmlns'] != mox.userAvatarMetadataXmlns) {
      return null;
    }
    if (payload.children.isEmpty) {
      return payload.innerText().trim().isEmpty ? [] : null;
    }
    final metadata = <mox.UserAvatarMetadata>[];
    for (final info in payload.findTags(_infoTag)) {
      final attrs = info.attributes;
      if ((attrs['xmlns'] != null &&
              attrs['xmlns'] != mox.userAvatarMetadataXmlns) ||
          attrs['id'] is! String ||
          (attrs['id'] as String).isEmpty ||
          attrs['type'] is! String ||
          int.tryParse(attrs['bytes']?.toString() ?? '') == null) {
        continue;
      }
      try {
        metadata.add(mox.UserAvatarMetadata.fromXML(info));
      } on FormatException {
        continue;
      }
    }
    return metadata.isEmpty ? null : metadata;
  }

  @override
  Future<moxlib.Result<mox.AvatarError, bool>> unsubscribe(mox.JID jid) async {
    final pubsub = getAttributes().getManagerById<mox.PubSubManager>(
      mox.pubsubManager,
    );
    if (pubsub == null) {
      return moxlib.Result(mox.UnknownAvatarError());
    }

    final result = await pubsub.unsubscribe(jid, mox.userAvatarMetadataXmlns);
    if (result.isType<mox.PubSubError>()) {
      logger.warning('Failed to unsubscribe from user avatar metadata.');
      return moxlib.Result(mox.UnknownAvatarError());
    }

    return const moxlib.Result(true);
  }
}

class RoomAwareVCardManager extends mox.VCardManager {
  RoomAwareVCardManager({this.isRoomJid});

  final bool Function(mox.JID jid)? isRoomJid;

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: 'presence',
      tagName: 'x',
      tagXmlns: mox.vCardTempUpdate,
      callback: _onPresenceSafe,
    ),
  ];

  Future<mox.StanzaHandlerData> _onPresenceSafe(
    mox.Stanza presence,
    mox.StanzaHandlerData state,
  ) async {
    final x = presence.firstTag('x', xmlns: mox.vCardTempUpdate);
    final from = presence.from;
    if (x == null || from == null) {
      return state;
    }

    final jid = mox.JID.fromString(from);
    final roomAvatarJid = isRoomJid?.call(jid) ?? false;
    if (roomAvatarJid && jid.resource.isNotEmpty) {
      return state;
    }

    final photo = x.firstTag('photo');
    if (photo == null ||
        (photo.attributes['xmlns'] != null &&
            photo.attributes['xmlns'] != x.attributes['xmlns'])) {
      return state;
    }
    final hash = photo.innerText();
    getAttributes().sendEvent(
      roomAvatarJid
          ? RoomVCardAvatarUpdatedEvent(jid, hash)
          : mox.VCardAvatarUpdatedEvent(jid, hash),
    );
    return state;
  }
}

class AvatarUploadPayload {
  const AvatarUploadPayload({
    required this.bytes,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.hash,
    this.jid,
  });

  final Uint8List bytes;
  final String mimeType;
  final int width;
  final int height;
  final String hash;
  final String? jid;
}

class AvatarUploadResult {
  const AvatarUploadResult({required this.path, required this.hash});

  final String path;
  final String hash;
}

final class _PendingSelfAvatarPublish {
  const _PendingSelfAvatarPublish({
    required this.path,
    required this.hash,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.public,
    this.jid,
    this.retryRequired = false,
  });

  final String path;
  final String hash;
  final String mimeType;
  final int width;
  final int height;
  final bool public;
  final String? jid;
  final bool retryRequired;

  static _PendingSelfAvatarPublish? fromJson(Map<String, dynamic> json) {
    final path = json[_pathKey] as String?;
    final hash = json[_hashKey] as String?;
    final mimeType = json[_mimeKey] as String?;
    final width = json[_widthKey] as int?;
    final height = json[_heightKey] as int?;
    final visibility = json[_publicKey];
    if (visibility is! bool ||
        path == null ||
        hash == null ||
        mimeType == null ||
        width == null ||
        height == null) {
      return null;
    }
    return _PendingSelfAvatarPublish(
      path: path,
      hash: hash,
      mimeType: mimeType,
      width: width,
      height: height,
      public: visibility,
      retryRequired: json[_retryKey] == true,
      jid: json[_jidKey] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    _pathKey: path,
    _hashKey: hash,
    _mimeKey: mimeType,
    _widthKey: width,
    _heightKey: height,
    _publicKey: public,
    if (retryRequired) _retryKey: true,
    _jidKey: jid,
  };

  static const _pathKey = 'path';
  static const _hashKey = 'hash';
  static const _mimeKey = 'mime';
  static const _widthKey = 'width';
  static const _heightKey = 'height';
  static const _publicKey = 'public';
  static const _jidKey = 'jid';
  static const _retryKey = 'retryRequired';
}

final class _SelfAvatarRefreshRequest {
  const _SelfAvatarRefreshRequest({
    this.force = false,
    this.preferPubSub = false,
    this.notifyCached = false,
    this.publishPending = false,
    this.explicitSaveHash,
    this.metadata,
    this.vcardHash,
    this.clearReason,
  });

  final bool force;
  final bool preferPubSub;
  final bool notifyCached;
  final bool publishPending;
  final String? explicitSaveHash;
  final List<mox.UserAvatarMetadata>? metadata;
  final String? vcardHash;
  final String? clearReason;

  bool get includesBootstrapWork =>
      preferPubSub && notifyCached && publishPending;

  bool get isBootstrapOnly =>
      includesBootstrapWork &&
      explicitSaveHash == null &&
      !force &&
      metadata == null &&
      vcardHash == null &&
      clearReason == null;

  _SelfAvatarRefreshRequest merge(_SelfAvatarRefreshRequest other) {
    return _SelfAvatarRefreshRequest(
      force: force || other.force,
      preferPubSub: preferPubSub || other.preferPubSub,
      notifyCached: notifyCached || other.notifyCached,
      publishPending: publishPending || other.publishPending,
      explicitSaveHash: other.explicitSaveHash ?? explicitSaveHash,
      metadata: other.metadata ?? metadata,
      vcardHash: other.metadata != null ? null : other.vcardHash ?? vcardHash,
      clearReason: other.clearReason ?? clearReason,
    );
  }
}

sealed class _AvatarMetadataLoadResult {
  const _AvatarMetadataLoadResult();
}

final class _AvatarMetadataLoaded extends _AvatarMetadataLoadResult {
  const _AvatarMetadataLoaded(this.metadata);

  final mox.UserAvatarMetadata metadata;
}

final class _AvatarMetadataDisabled extends _AvatarMetadataLoadResult {
  const _AvatarMetadataDisabled();
}

final class _AvatarMetadataMissing extends _AvatarMetadataLoadResult {
  const _AvatarMetadataMissing();
}

final class _AvatarMetadataLoadFailed extends _AvatarMetadataLoadResult {
  const _AvatarMetadataLoadFailed();
}

enum _AvatarCachePathKind { activeScope, legacyRoot, otherScope, outsideRoot }

mixin AvatarService on XmppBase, BaseStreamService {
  final _avatarLog = Logger('AvatarService');
  StreamController<bool> _selfAvatarHydratingController =
      StreamController<bool>.broadcast(sync: true);
  Avatar? _cachedSelfAvatar;
  bool _hasSelfAvatarNegotiatedStream = false;
  bool _selfAvatarHydrating = false;
  SecretKey? _avatarEncryptionKey;
  List<int>? _avatarEncryptionSalt;
  String? _avatarCacheAccountScope;
  String? _avatarCacheKeyScope;
  final Map<String, Object> _avatarRefreshInProgress = <String, Object>{};
  final Set<String> _configuredAvatarNodes = {};
  final Set<String> _pubSubAvatarJids = {};
  Future<void>? _selfAvatarRefreshFuture;
  Future<void> _selfAvatarStateOperation = Future<void>.value();
  Object _selfAvatarRefreshOwner = Object();
  int _selfAvatarEditRevision = 0;
  _SelfAvatarRefreshRequest? _activeSelfAvatarRefreshRequest;
  _SelfAvatarRefreshRequest? _pendingSelfAvatarRefreshRequest;
  Directory? _avatarDirectory;
  final AesGcm _avatarCipher = AesGcm.with256bits();
  static const int _maxAvatarBytes = 512 * 1024;
  static const int _maxAvatarBase64Length = ((_maxAvatarBytes + 2) ~/ 3) * 4;
  static const int _avatarBytesCacheLimit = 64;
  static const int _safeAvatarBytesCacheLimit = _avatarBytesCacheLimit;
  static const int _conversationAvatarChatStart = 0;
  static const int _conversationAvatarChatEnd = 0;
  static const int _avatarCacheScopeSegmentLength = 32;
  static const Duration _avatarRefreshTimeout = Duration(seconds: 12);
  static const Duration _avatarPublishTimeout = Duration(seconds: 30);
  static const String _avatarConfigKeySeparator = '|';
  static const int _avatarPublishVerificationAttempts = 2;
  static const Duration _avatarPublishVerificationDelay = Duration(
    milliseconds: 350,
  );
  static const Duration _avatarPublishVerificationTimeout = Duration(
    seconds: 5,
  );
  static const bool _avatarSkipDefault = true;
  static const String _avatarClearReasonMetadataEmpty = 'metadata_empty';
  static const String _avatarClearReasonVcardEmpty = 'vcard_empty';
  static const String _avatarClearReasonPubSubRetract = 'pubsub_retract';
  static const String _avatarClearReasonPubSubNodeDeleted =
      'pubsub_node_deleted';
  static const String _avatarClearReasonPubSubNodePurged = 'pubsub_node_purged';
  static const String _avatarScopedCacheDirectory = 'v2';
  static const List<int> _pngMagicBytes = <int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ];
  static const List<int> _jpegMagicBytes = <int>[0xFF, 0xD8, 0xFF];
  final LinkedHashMap<String, Uint8List> _avatarBytesCache = LinkedHashMap();
  final LinkedHashMap<String, Uint8List> _safeAvatarBytesCache =
      LinkedHashMap();
  final Map<String, Future<Uint8List?>> _avatarLoadsInFlight = {};
  final Map<String, Future<void>> _avatarFileOperations = {};
  @override
  final selfAvatarPathKey = XmppStateStore.registerKey('self_avatar_path');
  @override
  final selfAvatarHashKey = XmppStateStore.registerKey('self_avatar_hash');
  @override
  final selfAvatarPendingPublishKey = XmppStateStore.registerKey(
    'self_avatar_pending_publish_v1',
  );
  final avatarEncryptionSaltKey = XmppStateStore.registerKey(
    'avatar_encryption_salt',
  );

  @override
  SecretKey? get avatarEncryptionKey => _avatarEncryptionKey;

  @override
  Avatar? get cachedSelfAvatar => _cachedSelfAvatar;

  @override
  Stream<Avatar?> get selfAvatarStream => createSingleStateStoreStream<Avatar?>(
    watchFunction: (store) async =>
        (store.watch<Object?>(key: _selfAvatarStateKey) ??
                const Stream<Object?>.empty())
            .startWith(null)
            .map((_) {
              final avatar = _readStoredSelfAvatar(store);
              _setCachedSelfAvatar(avatar);
              return _cachedSelfAvatar;
            })
            .distinct(_storedAvatarsMatch),
  );

  @override
  bool get selfAvatarHydrating => _selfAvatarHydrating;

  @override
  Stream<bool> get selfAvatarHydratingStream =>
      _selfAvatarHydratingController.stream;

  void _emitSelfAvatarHydrating() {
    if (_selfAvatarHydratingController.isClosed) return;
    _selfAvatarHydratingController.add(selfAvatarHydrating);
  }

  void _clearSelfAvatarNegotiationState() {
    _hasSelfAvatarNegotiatedStream = false;
    _selfAvatarRefreshOwner = Object();
    _selfAvatarRefreshFuture = null;
    _activeSelfAvatarRefreshRequest = null;
    _pendingSelfAvatarRefreshRequest = null;
    _setSelfAvatarHydrating(false);
  }

  Object? _startAvatarRefresh(String bareJid) {
    final normalizedJid = bareJid.trim();
    if (normalizedJid.isEmpty) {
      return null;
    }
    if (_avatarRefreshInProgress.containsKey(normalizedJid)) {
      return null;
    }
    final refreshToken = Object();
    _avatarRefreshInProgress[normalizedJid] = refreshToken;
    return refreshToken;
  }

  bool _ownsAvatarRefresh(String bareJid, Object refreshToken) =>
      identical(_avatarRefreshInProgress[bareJid], refreshToken);

  void _finishAvatarRefresh(String bareJid, Object refreshToken) {
    if (_ownsAvatarRefresh(bareJid, refreshToken)) {
      _avatarRefreshInProgress.remove(bareJid);
    }
  }

  void _setCachedSelfAvatar(Avatar? avatar) {
    _cachedSelfAvatar = avatar;
  }

  bool _ownsSelfAvatarRefresh(Object owner) =>
      identical(_selfAvatarRefreshOwner, owner);

  void _setSelfAvatarHydrating(bool hydrating) {
    if (_selfAvatarHydrating == hydrating) {
      return;
    }
    _selfAvatarHydrating = hydrating;
    _emitSelfAvatarHydrating();
  }

  bool _avatarStorageValueIsInActiveScope(String value) {
    final reference = AppOwnedFileReference.decode(value);
    if (!reference.isPortable) return reference.legacyPath != null;
    final segments = reference.segments;
    return reference.area == AppOwnedStorageArea.avatars &&
        reference.databasePrefix == activeDatabasePrefix &&
        segments != null &&
        segments.length == 2 &&
        segments.first == _avatarCacheKeyScope;
  }

  Future<AppOwnedFileScope?> _avatarFileScope() async {
    final prefix = activeDatabasePrefix;
    if (prefix == null || prefix.isEmpty || prefix != prefix.trim()) {
      return null;
    }
    try {
      return AppOwnedFileScope(
        databasePrefix: prefix,
        root: await getApplicationSupportDirectory(),
      );
    } on MissingPlatformDirectoryException {
      return null;
    } on FileSystemException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> _resolveAvatarFilePath(String value) async {
    if (!_avatarStorageValueIsInActiveScope(value)) return null;
    final reference = AppOwnedFileReference.decode(value);
    final scope = await _avatarFileScope();
    if (scope == null) return null;
    if (!reference.isPortable &&
        await _avatarCachePathKind(value) == _AvatarCachePathKind.legacyRoot) {
      if (!p.split(value).contains('..') &&
          await FileSystemEntity.type(p.dirname(value), followLinks: false) ==
              FileSystemEntityType.directory &&
          await FileSystemEntity.type(value, followLinks: false) ==
              FileSystemEntityType.file) {
        return value;
      }
      return null;
    }
    final stored = reference.isPortable
        ? value
        : await _storedAvatarValue(value);
    return (await scope.resolve(AppOwnedFileReference.decode(stored))).path;
  }

  Future<String> _storedAvatarValue(String value) async {
    final operationEpoch = lifecycleEpoch;
    final principalJid = _myJid?.toBare().toString();
    final prefix = activeDatabasePrefix;
    if (principalJid == null || prefix == null) throw XmppAbortedException();
    final scope = await _avatarFileScope();
    if (scope == null) return value;
    if (operationEpoch != lifecycleEpoch || scope.databasePrefix != prefix) {
      throw XmppAbortedException();
    }
    final reference = await scope.migrateReleasedReference(
      value,
      principalJid: principalJid,
    );
    if (operationEpoch != lifecycleEpoch || activeDatabasePrefix != prefix) {
      throw XmppAbortedException();
    }
    return _avatarStorageValueIsInActiveScope(reference.storageValue)
        ? reference.storageValue
        : value;
  }

  Future<void> _migrateStoredAvatarReferences() async {
    if (!isStateStoreReady) return;
    final operationEpoch = lifecycleEpoch;
    await _runSelfAvatarStateOperation(() async {
      await _dbOp<XmppStateStore>((store) async {
        final updates = <RegisteredStateKey, Object?>{};
        final avatar = _readStoredSelfAvatar(store);
        if (avatar != null) {
          final path = await _storedAvatarValue(avatar.path);
          if (path != avatar.path) {
            updates.addAll({
              selfAvatarPathKey: path,
              selfAvatarHashKey: avatar.hash,
              _selfAvatarStateKey: <String, String?>{
                _storedAvatarPathField: path,
                _storedAvatarHashField: avatar.hash,
              },
            });
          }
        }
        final rawPending = store.read(key: selfAvatarPendingPublishKey);
        if (rawPending is String) {
          try {
            final pending = jsonDecode(rawPending);
            if (pending is Map<String, dynamic> && pending['path'] is String) {
              final oldPath = pending['path'] as String;
              final path = await _storedAvatarValue(oldPath);
              if (path != oldPath) {
                updates[selfAvatarPendingPublishKey] = jsonEncode({
                  ...pending,
                  'path': path,
                });
              }
            }
          } on FormatException {
            _avatarLog.fine(
              'Stored pending avatar record could not be decoded.',
            );
          }
        }
        if (operationEpoch != lifecycleEpoch) throw XmppAbortedException();
        if (updates.isNotEmpty) await store.writeAll(data: updates);
      }, awaitDatabase: true);
    });
  }

  Future<bool> _avatarPathsMatch(String left, String right) async {
    if (left == right) return true;
    final scope = await _avatarFileScope();
    if (scope == null) return false;
    if (scope.pathsMatch(left, right)) return true;
    final leftPath = await _resolveAvatarFilePath(left);
    final rightPath = await _resolveAvatarFilePath(right);
    return leftPath != null &&
        rightPath != null &&
        p.equals(leftPath, rightPath);
  }

  Uint8List? cachedAvatarBytes(String path) {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty ||
        !_avatarStorageValueIsInActiveScope(normalizedPath)) {
      return null;
    }
    final bytes = _avatarBytesCache.remove(normalizedPath);
    if (bytes == null) return null;
    _avatarBytesCache[normalizedPath] = bytes;
    return bytes;
  }

  Uint8List? cachedSafeAvatarBytes(String path) {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty ||
        !_avatarStorageValueIsInActiveScope(normalizedPath)) {
      return null;
    }
    final bytes = _safeAvatarBytesCache.remove(normalizedPath);
    if (bytes == null) return null;
    _safeAvatarBytesCache[normalizedPath] = bytes;
    return bytes;
  }

  void cacheSafeAvatarBytes(String path, Uint8List bytes) {
    _cacheSafeAvatarBytes(path, bytes);
  }

  Future<Uint8List?> resolveSafeAvatarBytes({
    String? avatarPath,
    Uint8List? avatarBytes,
  }) async {
    final providedBytes = avatarBytes != null && avatarBytes.isNotEmpty
        ? avatarBytes
        : null;
    final normalizedPath = avatarPath?.trim();
    if (providedBytes != null) {
      final safeBytes = await sanitizeAvatarBytes(providedBytes);
      if (safeBytes == null || safeBytes.isEmpty) {
        return null;
      }
      if (normalizedPath != null && normalizedPath.isNotEmpty) {
        _cacheSafeAvatarBytes(normalizedPath, safeBytes);
      }
      return safeBytes;
    }
    if (normalizedPath == null || normalizedPath.isEmpty) {
      return null;
    }
    final safeCached = cachedSafeAvatarBytes(normalizedPath);
    if (safeCached != null && safeCached.isNotEmpty) {
      return safeCached;
    }
    final cached = cachedAvatarBytes(normalizedPath);
    if (cached != null && cached.isNotEmpty) {
      final safeBytes = await sanitizeAvatarBytes(cached);
      if (safeBytes == null || safeBytes.isEmpty) {
        return null;
      }
      _cacheSafeAvatarBytes(normalizedPath, safeBytes);
      return safeBytes;
    }
    final bytes = await loadAvatarBytes(normalizedPath);
    final safeBytes = await sanitizeAvatarBytes(bytes);
    if (safeBytes == null || safeBytes.isEmpty) {
      return null;
    }
    _cacheSafeAvatarBytes(normalizedPath, safeBytes);
    return safeBytes;
  }

  void _cacheAvatarBytes(String path, Uint8List bytes) {
    if (bytes.isEmpty) return;
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty ||
        !_avatarStorageValueIsInActiveScope(normalizedPath)) {
      return;
    }
    _avatarBytesCache.remove(normalizedPath);
    _avatarBytesCache[normalizedPath] = bytes;
    while (_avatarBytesCache.length > _avatarBytesCacheLimit) {
      _avatarBytesCache.remove(_avatarBytesCache.keys.first);
    }
  }

  void _cacheSafeAvatarBytes(String path, Uint8List bytes) {
    if (bytes.isEmpty) return;
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty ||
        !_avatarStorageValueIsInActiveScope(normalizedPath)) {
      return;
    }
    _safeAvatarBytesCache.remove(normalizedPath);
    _safeAvatarBytesCache[normalizedPath] = bytes;
    while (_safeAvatarBytesCache.length > _safeAvatarBytesCacheLimit) {
      _safeAvatarBytesCache.remove(_safeAvatarBytesCache.keys.first);
    }
  }

  void _evictCachedAvatarBytes(String path) {
    _avatarBytesCache.remove(path.trim());
    _evictCachedSafeAvatarBytes(path);
  }

  void _evictCachedSafeAvatarBytes(String path) {
    _safeAvatarBytesCache.remove(path.trim());
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    manager
      ..registerHandler<mox.UserAvatarUpdatedEvent>((event) async {
        final bareJid = event.jid.toBare().toString();
        final myBareJid = _myJid?.toBare().toString();
        final isSelf = myBareJid != null && myBareJid == bareJid;
        _avatarLog.fine(
          'User avatar update received. isSelf=$isSelf '
          'metadataCount=${event.metadata.length}.',
        );
        if (event.metadata.isEmpty) {
          _unmarkPubSubAvatarPreferred(bareJid);
          _avatarLog.fine(
            'User avatar metadata empty; clearing avatar. isSelf=$isSelf.',
          );
          if (isSelf) {
            unawaited(
              _requestSelfAvatarRefresh(
                _SelfAvatarRefreshRequest(
                  preferPubSub: true,
                  metadata: event.metadata,
                  clearReason: _avatarClearReasonMetadataEmpty,
                ),
              ),
            );
            return;
          }
          await _clearAvatarForJid(
            bareJid,
            reason: _avatarClearReasonMetadataEmpty,
          );
          return;
        }

        _markPubSubAvatarPreferred(bareJid);
        if (isSelf) {
          unawaited(
            _requestSelfAvatarRefresh(
              _SelfAvatarRefreshRequest(
                preferPubSub: true,
                metadata: event.metadata,
              ),
            ),
          );
        }
      })
      ..registerHandler<mox.VCardAvatarUpdatedEvent>((event) async {
        final bareJid = event.jid.toBare().toString();
        final myBareJid = _myJid?.toBare().toString();
        final isSelf = myBareJid != null && myBareJid == bareJid;
        _avatarLog.fine(
          'VCard avatar update received. isSelf=$isSelf '
          'hasHash=${event.hash.isNotEmpty}.',
        );
        if (event.hash.isEmpty) {
          if (isSelf) {
            _avatarLog.fine('VCard avatar hash empty; ignoring for self.');
            return;
          }
          if (_isPubSubAvatarPreferred(bareJid)) {
            _avatarLog.fine(
              'VCard avatar hash empty; keeping PubSub avatar. '
              'isSelf=$isSelf.',
            );
            return;
          }
          _avatarLog.fine(
            'VCard avatar hash empty; clearing avatar. isSelf=$isSelf.',
          );
          await _clearAvatarForJid(
            bareJid,
            reason: _avatarClearReasonVcardEmpty,
          );
          return;
        }
        if (isSelf) {
          unawaited(
            _requestSelfAvatarRefresh(
              _SelfAvatarRefreshRequest(vcardHash: event.hash),
            ),
          );
        }
      })
      ..registerHandler<mox.PubSubItemsRetractedEvent>((event) async {
        final node = event.node;
        if (node != mox.userAvatarMetadataXmlns &&
            node != mox.userAvatarDataXmlns) {
          return;
        }

        final bareJid = _avatarSafeBareJid(event.from);
        if (bareJid == null) return;

        final existingHash = await _storedAvatarHash(bareJid);
        if (existingHash == null || existingHash.trim().isEmpty) return;
        if (!event.itemIds.contains(existingHash)) return;

        _avatarLog.fine(
          'Avatar pubsub retraction matched stored hash; clearing avatar.',
        );
        _unmarkPubSubAvatarPreferred(bareJid);
        final myBareJid = _myJid?.toBare().toString();
        if (myBareJid != null && myBareJid == bareJid) {
          unawaited(
            _requestSelfAvatarRefresh(
              const _SelfAvatarRefreshRequest(
                preferPubSub: true,
                metadata: <mox.UserAvatarMetadata>[],
                clearReason: _avatarClearReasonPubSubRetract,
              ),
            ),
          );
          return;
        }
        await _clearAvatarForJid(
          bareJid,
          reason: _avatarClearReasonPubSubRetract,
        );
      })
      ..registerHandler<mox.PubSubNodeDeletedEvent>((event) async {
        final node = event.node;
        if (node != mox.userAvatarMetadataXmlns &&
            node != mox.userAvatarDataXmlns) {
          return;
        }

        final bareJid = _avatarSafeBareJid(event.from);
        if (bareJid == null) return;

        _avatarLog.fine('Avatar pubsub node deleted; clearing avatar.');
        _unmarkPubSubAvatarPreferred(bareJid);
        final myBareJid = _myJid?.toBare().toString();
        if (myBareJid != null && myBareJid == bareJid) {
          unawaited(
            _requestSelfAvatarRefresh(
              const _SelfAvatarRefreshRequest(
                preferPubSub: true,
                metadata: <mox.UserAvatarMetadata>[],
                clearReason: _avatarClearReasonPubSubNodeDeleted,
              ),
            ),
          );
          return;
        }
        await _clearAvatarForJid(
          bareJid,
          reason: _avatarClearReasonPubSubNodeDeleted,
        );
      })
      ..registerHandler<mox.PubSubNodePurgedEvent>((event) async {
        final node = event.node;
        if (node != mox.userAvatarMetadataXmlns &&
            node != mox.userAvatarDataXmlns) {
          return;
        }

        final bareJid = _avatarSafeBareJid(event.from);
        if (bareJid == null) return;

        _avatarLog.fine('Avatar pubsub node purged; clearing avatar.');
        _unmarkPubSubAvatarPreferred(bareJid);
        final myBareJid = _myJid?.toBare().toString();
        if (myBareJid != null && myBareJid == bareJid) {
          unawaited(
            _requestSelfAvatarRefresh(
              const _SelfAvatarRefreshRequest(
                preferPubSub: true,
                metadata: <mox.UserAvatarMetadata>[],
                clearReason: _avatarClearReasonPubSubNodePurged,
              ),
            ),
          );
          return;
        }
        await _clearAvatarForJid(
          bareJid,
          reason: _avatarClearReasonPubSubNodePurged,
        );
      });
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: 'AvatarService.refreshSelfAvatarOnNegotiations',
        priority: 0,
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
        },
        operationName: 'AvatarService.refreshSelfAvatarOnNegotiations',
        run: () async {
          _hasSelfAvatarNegotiatedStream = true;
          await _bootstrapSelfAvatarIfReady();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: 'AvatarService.refreshSelfAvatarOnManualRefresh',
        finishAfterManualRefresh: true,
        priority: 1,
        triggers: const {XmppBootstrapTrigger.manualRefresh},
        operationName: 'AvatarService.refreshSelfAvatarOnManualRefresh',
        run: () => refreshSelfAvatarIfNeeded(force: true),
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _avatarRosterRefreshOperationName,
        finishAfterManualRefresh: true,
        priority: 1,
        lane: 'roster',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _avatarRosterRefreshOperationName,
        run: () async {
          await _refreshRosterAvatarsFromCache();
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _avatarConversationRefreshOperationName,
        finishAfterManualRefresh: true,
        priority: 1,
        lane: 'conversationIndex',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _avatarConversationRefreshOperationName,
        run: () async {
          await _refreshConversationIndexAvatars();
        },
      ),
    );
  }

  Future<void> cacheSelfAvatarDraft(
    AvatarUploadPayload payload, {
    bool waitForPublish = true,
  }) async {
    try {
      await _storeSelfAvatarDraft(payload, public: true);
      if (waitForPublish) {
        final running = _selfAvatarRefreshFuture;
        if (running != null) {
          await running;
        }
        await _bootstrapSelfAvatarIfReady();
      } else {
        fireAndForget(() async {
          final running = _selfAvatarRefreshFuture;
          if (running != null) {
            await running;
          }
          await _bootstrapSelfAvatarIfReady();
        }, operationName: 'AvatarService.bootstrapSelfAvatarDraft');
      }
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine(
        'Failed to cache pending self avatar for immediate display.',
        error,
        stackTrace,
      );
    }
  }

  Future<AvatarUploadResult> _storeSelfAvatarDraft(
    AvatarUploadPayload payload, {
    required bool public,
  }) async {
    final myBareJid = _myJid?.toBare().toString();
    if (myBareJid == null || myBareJid.isEmpty) {
      throw XmppAvatarException();
    }
    final targetJid = _avatarSafeBareJid(payload.jid ?? myJid);
    if (targetJid == null || targetJid != myBareJid) {
      throw XmppAvatarException();
    }
    if (!isStateStoreReady || avatarEncryptionKey == null) {
      throw XmppAvatarException(XmppDisconnectedException());
    }

    _selfAvatarEditRevision++;
    final path = await _writeAvatarFile(bytes: payload.bytes);
    return _runSelfAvatarStateOperation(() async {
      await _persistOwnAvatar(path, payload.hash);
      await _persistPendingSelfAvatarPublish(
        accountJid: myBareJid,
        path: path,
        payload: payload,
        public: public,
      );
      _setCachedSelfAvatar(Avatar(path: path, hash: payload.hash));
      return AvatarUploadResult(path: path, hash: payload.hash);
    });
  }

  Future<AvatarUploadResult> saveSelfAvatar(
    AvatarUploadPayload payload, {
    bool public = true,
  }) async {
    final myBareJid = _myJid?.toBare().toString();
    if (myBareJid == null || myBareJid.isEmpty) {
      throw XmppAvatarException();
    }
    final targetJid = _avatarSafeBareJid(payload.jid ?? myJid);
    if (targetJid == null || targetJid != myBareJid) {
      throw XmppAvatarException();
    }
    final result = await _storeSelfAvatarDraft(payload, public: public);
    if (_hasSelfAvatarNegotiatedStream) {
      fireAndForget(
        () => _requestSelfAvatarRefresh(
          _SelfAvatarRefreshRequest(
            preferPubSub: true,
            publishPending: true,
            explicitSaveHash: payload.hash,
          ),
        ),
        operationName: 'AvatarService.publishSavedSelfAvatar',
      );
    }
    return result;
  }

  @override
  Future<Avatar?> getOwnAvatar() async {
    if (_cachedSelfAvatar != null) {
      return _cachedSelfAvatar;
    }
    if (!isStateStoreReady) return _cachedSelfAvatar;
    try {
      final stored = await _dbOpReturning<XmppStateStore, Avatar?>(
        (ss) => _readStoredSelfAvatar(ss),
      );
      _setCachedSelfAvatar(stored);
      return _cachedSelfAvatar;
    } on XmppAbortedException {
      return _cachedSelfAvatar;
    }
  }

  Future<void> _initializeAvatarEncryption(String passphrase) async {
    try {
      final salt = await _loadOrCreateAvatarSalt();
      _avatarEncryptionKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
          .deriveKey(
            secretKey: SecretKey(utf8.encode(passphrase)),
            nonce: salt,
            info: utf8.encode('axichat-avatar-v1'),
          );
      final cacheScopeKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 16)
          .deriveKey(
            secretKey: SecretKey(utf8.encode(passphrase)),
            nonce: salt,
            info: utf8.encode('axichat-avatar-cache-scope-v1'),
          );
      _avatarCacheAccountScope = _resolveAvatarCacheAccountScope();
      _avatarCacheKeyScope = _avatarCacheScopeSegment(
        await cacheScopeKey.extractBytes(),
      );
    } catch (error, stackTrace) {
      _avatarLog.severe(
        'Failed to initialize avatar encryption key.',
        error,
        stackTrace,
      );
      _avatarEncryptionKey = null;
      _avatarCacheAccountScope = null;
      _avatarCacheKeyScope = null;
    }
    if (avatarEncryptionKey != null) {
      try {
        await _migrateStoredAvatarReferences();
      } on XmppAbortedException {
        return;
      } on FileSystemException catch (error, stackTrace) {
        _avatarLog.fine(
          'Avatar references could not be migrated.',
          error,
          stackTrace,
        );
      }
    }
  }

  bool _avatarReferenceRequiresSalt(String? value) {
    if (value == null) return false;
    final reference = AppOwnedFileReference.decode(value);
    if (reference.isPortable) {
      return p.extension(reference.segments!.last).toLowerCase() == '.enc';
    }
    final path = reference.legacyPath;
    return path == null || p.extension(path).toLowerCase() == '.enc';
  }

  Future<List<int>> _loadOrCreateAvatarSalt() async {
    if (_avatarEncryptionSalt case final cached?) return cached;
    final stored = await _dbOpReturning<XmppStateStore, String?>(
      (store) => store.read(key: avatarEncryptionSaltKey) as String?,
    );
    if (stored != null) {
      final decoded = base64Decode(stored);
      if (decoded.length != 32) {
        throw const FormatException(
          'Stored avatar salt has an invalid length.',
        );
      }
      _avatarEncryptionSalt = decoded;
      return decoded;
    }
    final scope = await _avatarFileScope();
    if (scope == null) {
      throw XmppAvatarException('Avatar storage scope unavailable');
    }
    final hasStoredAvatar = await _dbOpReturning<XmppStateStore, bool>((store) {
      final stored = store.read(key: _selfAvatarStateKey);
      if (stored != null) {
        if (stored is! Map) return true;
        final path = stored[_storedAvatarPathField];
        if (path is! String || _avatarReferenceRequiresSalt(path)) return true;
      }
      final path = store.read(key: selfAvatarPathKey);
      if (path != null &&
          (path is! String || _avatarReferenceRequiresSalt(path))) {
        return true;
      }
      final pending = store.read(key: selfAvatarPendingPublishKey);
      if (pending == null) return false;
      if (pending is! String) return true;
      try {
        final decoded = jsonDecode(pending);
        return decoded is! Map<String, dynamic> ||
            decoded['path'] is! String ||
            _avatarReferenceRequiresSalt(decoded['path'] as String);
      } on FormatException {
        return true;
      }
    });
    final hasStoredDatabaseAvatar = await _dbOpReturning<XmppDatabase, bool>((
      db,
    ) async {
      final roster = await db.getRoster();
      if (roster.any(
        (item) =>
            _avatarReferenceRequiresSalt(item.avatarPath) ||
            _avatarReferenceRequiresSalt(item.contactAvatarPath),
      )) {
        return true;
      }
      final chats = await db.getAllChats(includePreviews: false);
      return chats.any(
        (chat) =>
            _avatarReferenceRequiresSalt(chat.avatarPath) ||
            _avatarReferenceRequiresSalt(chat.contactAvatarPath),
      );
    });
    final accountDirectory = p.join(
      scope.root.path,
      'avatars',
      _avatarScopedCacheDirectory,
      AppOwnedFileScope.avatarAccountScope(scope.databasePrefix),
    );
    if (hasStoredAvatar ||
        hasStoredDatabaseAvatar ||
        await FileSystemEntity.type(accountDirectory, followLinks: false) !=
            FileSystemEntityType.notFound) {
      throw const FormatException(
        'Existing avatar storage has no encryption salt.',
      );
    }
    final fresh = secureBytes(32);
    await _dbOp<XmppStateStore>(
      (store) =>
          store.write(key: avatarEncryptionSaltKey, value: base64Encode(fresh)),
      awaitDatabase: true,
    );
    _avatarEncryptionSalt = fresh;
    return fresh;
  }

  @override
  Future<void> _reset() async {
    _avatarRefreshInProgress.clear();
    _configuredAvatarNodes.clear();
    _avatarBytesCache.clear();
    _safeAvatarBytesCache.clear();
    _avatarLoadsInFlight.clear();
    _avatarFileOperations.clear();
    _avatarDirectory = null;
    _selfAvatarRefreshFuture = null;
    _selfAvatarStateOperation = Future<void>.value();
    _selfAvatarRefreshOwner = Object();
    _activeSelfAvatarRefreshRequest = null;
    _avatarEncryptionKey = null;
    _avatarEncryptionSalt = null;
    _avatarCacheAccountScope = null;
    _avatarCacheKeyScope = null;
    _cachedSelfAvatar = null;
    _clearSelfAvatarNegotiationState();
    await super._reset();
  }

  Future<void> _bootstrapSelfAvatarIfReady() async {
    if (!_hasSelfAvatarNegotiatedStream) return;
    if (avatarEncryptionKey == null) return;
    await _requestSelfAvatarRefresh(
      const _SelfAvatarRefreshRequest(
        preferPubSub: true,
        notifyCached: true,
        publishPending: true,
      ),
    );
  }

  Future<void> _requestSelfAvatarRefresh(
    _SelfAvatarRefreshRequest request,
  ) async {
    var nextRequest = request;
    while (true) {
      final running = _selfAvatarRefreshFuture;
      if (running != null) {
        final pending = _pendingSelfAvatarRefreshRequest;
        final bootstrapAlreadyQueued =
            (_activeSelfAvatarRefreshRequest?.includesBootstrapWork ?? false) ||
            (pending?.includesBootstrapWork ?? false);
        if (nextRequest.isBootstrapOnly && bootstrapAlreadyQueued) {
          await running;
          if (await _readPendingSelfAvatarPublish() == null) {
            return;
          }
          continue;
        }
        _pendingSelfAvatarRefreshRequest = pending == null
            ? nextRequest
            : pending.merge(nextRequest);
        await running;
        return;
      }

      final owner = _selfAvatarRefreshOwner;
      _activeSelfAvatarRefreshRequest = nextRequest;
      final next = _runSelfAvatarRefreshRequest(owner, nextRequest);
      _selfAvatarRefreshFuture = next;
      try {
        await next;
      } finally {
        if (identical(_selfAvatarRefreshFuture, next)) {
          _selfAvatarRefreshFuture = null;
          _activeSelfAvatarRefreshRequest = null;
        }
      }
      if (!_ownsSelfAvatarRefresh(owner)) {
        return;
      }
      final pending = _pendingSelfAvatarRefreshRequest;
      if (pending == null) {
        return;
      }
      _pendingSelfAvatarRefreshRequest = null;
      nextRequest = pending;
    }
  }

  Future<void> _runSelfAvatarRefreshRequest(
    Object owner,
    _SelfAvatarRefreshRequest request,
  ) async {
    if (!_ownsSelfAvatarRefresh(owner)) return;
    if (request.notifyCached) {
      await _notifyCachedSelfAvatarIfAvailable();
    }
    if (!_ownsSelfAvatarRefresh(owner)) return;
    if (request.metadata == null &&
        request.publishPending &&
        await _publishPendingSelfAvatarIfAvailable(
          explicitSaveHash: request.explicitSaveHash,
        )) {
      return;
    }
    if (!_ownsSelfAvatarRefresh(owner)) return;
    if (request.preferPubSub ||
        request.metadata != null ||
        request.force ||
        request.vcardHash == null) {
      await _refreshSelfAvatarFromPubSub(
        owner: owner,
        force: request.force,
        metadata: request.metadata,
        clearReason: request.clearReason,
      );
      return;
    }
    final hash = request.vcardHash?.trim();
    if (hash == null || hash.isEmpty) return;
    await _refreshSelfAvatarFromVCard(hash: hash, owner: owner);
  }

  Future<void> _refreshSelfAvatarFromPubSub({
    required Object owner,
    bool force = false,
    List<mox.UserAvatarMetadata>? metadata,
    String? clearReason,
  }) async {
    if (!_ownsSelfAvatarRefresh(owner)) return;
    final bareJid = _myJid?.toBare().toString();
    if (bareJid == null || bareJid.isEmpty) return;
    if (await _shouldSkipAvatarForBareJid(bareJid)) {
      _avatarLog.fine('Self avatar refresh skipped; jid marked skippable.');
      return;
    }
    if (metadata != null && metadata.isEmpty) {
      if (!_ownsSelfAvatarRefresh(owner)) return;
      await _clearAvatarForJid(
        bareJid,
        reason: clearReason ?? _avatarClearReasonMetadataEmpty,
      );
      return;
    }
    _setSelfAvatarHydrating(true);
    try {
      final manager = _connection.getManager<mox.UserAvatarManager>();
      if (manager == null) {
        _avatarLog.fine(
          'UserAvatarManager unavailable; skipping self refresh.',
        );
        return;
      }
      final editRevision = _selfAvatarEditRevision;
      final existingHash = await _storedAvatarHash(bareJid);
      mox.UserAvatarMetadata? selectedMetadata;
      if (metadata != null) {
        selectedMetadata = _selectMetadata(metadata);
      } else {
        switch (await _loadMetadata(bareJid)) {
          case final _AvatarMetadataLoaded loaded:
            selectedMetadata = loaded.metadata;
          case _AvatarMetadataMissing():
            if (!_ownsSelfAvatarRefresh(owner)) return;
            await _publishPendingSelfAvatarIfAvailable(
              verifyRemoteMetadata: false,
            );
            return;
          case _AvatarMetadataDisabled():
            if (_ownsSelfAvatarRefresh(owner) &&
                editRevision == _selfAvatarEditRevision) {
              await _clearAvatarForJid(bareJid);
            }
            return;
          case _AvatarMetadataLoadFailed():
            return;
        }
      }
      if (selectedMetadata == null) {
        _avatarLog.fine('No usable self avatar metadata selected; skipping.');
        return;
      }

      _markPubSubAvatarPreferred(bareJid);
      if (!force &&
          existingHash != null &&
          existingHash == selectedMetadata.id) {
        final existingPath = await _storedAvatarPath(bareJid);
        if (await _hasCachedAvatarFile(existingPath)) {
          return;
        }
      }

      final avatarDataResult = await _withAvatarRefreshTimeout(
        manager.getUserAvatarData(
          mox.JID.fromString(bareJid),
          selectedMetadata.id,
        ),
        operationName: 'Avatar data fetch',
      );
      if (avatarDataResult.isType<mox.AvatarError>()) {
        _avatarLog.fine('Self avatar data fetch failed; aborting refresh.');
        return;
      }
      final avatarData = avatarDataResult.get<mox.UserAvatarData>();
      Uint8List bytes;
      try {
        final normalized = avatarData.base64.replaceAll(RegExp(r'\s+'), '');
        bytes = base64Decode(normalized);
      } on FormatException {
        _avatarLog.fine('Self avatar data base64 decode failed.');
        return;
      }
      if (bytes.isEmpty) {
        _avatarLog.fine('Self avatar data payload empty after decode.');
        return;
      }
      if (bytes.length > _maxAvatarBytes) {
        _avatarLog.fine('Self avatar data payload exceeds max bytes.');
        return;
      }
      if (!_ownsSelfAvatarRefresh(owner)) {
        return;
      }
      final path = await _writeAvatarFile(bytes: bytes);
      if (!_ownsSelfAvatarRefresh(owner)) {
        return;
      }
      await _storeAvatar(jid: bareJid, path: path, hash: avatarData.hash);
    } on Exception catch (error, stackTrace) {
      _avatarLog.warning('Failed to refresh self avatar.', error, stackTrace);
    } finally {
      if (_ownsSelfAvatarRefresh(owner)) {
        _setSelfAvatarHydrating(false);
      }
    }
  }

  Future<void> _refreshSelfAvatarFromVCard({
    required String hash,
    required Object owner,
  }) async {
    final bareJid = _myJid?.toBare().toString();
    if (bareJid == null || bareJid.isEmpty) return;
    if (hash.isEmpty) {
      return;
    }
    if (await _shouldSkipAvatarForBareJid(bareJid)) {
      _avatarLog.fine(
        'Self vCard avatar refresh skipped; jid marked skippable.',
      );
      return;
    }
    _setSelfAvatarHydrating(true);
    try {
      final manager = _connection.getManager<mox.VCardManager>();
      if (manager == null) {
        _avatarLog.fine('VCardManager unavailable; skipping self refresh.');
        return;
      }
      final existingHash = await _storedAvatarHash(bareJid);
      if (existingHash == hash) {
        final existingPath = await _storedAvatarPath(bareJid);
        if (await _hasCachedAvatarFile(existingPath)) {
          return;
        }
      }

      final vcardResult = await _withAvatarRefreshTimeout(
        manager.requestVCard(mox.JID.fromString(bareJid)),
        operationName: 'Avatar vCard fetch',
      );
      if (vcardResult.isType<mox.VCardError>()) {
        _avatarLog.fine('Self vCard request failed; aborting refresh.');
        return;
      }
      final vcard = vcardResult.get<mox.VCard>();
      final rawEncoded = vcard.photo?.binval?.trim();
      if (rawEncoded == null || rawEncoded.isEmpty) {
        _avatarLog.fine('Self vCard photo missing; aborting refresh.');
        return;
      }
      if (rawEncoded.length > _maxAvatarBase64Length * 2) {
        _avatarLog.fine(
          'Self vCard photo payload too large; aborting refresh.',
        );
        return;
      }
      final encoded = rawEncoded.replaceAll(RegExp(r'\s+'), '');
      if (encoded.isEmpty) {
        _avatarLog.fine('Self vCard photo payload empty after normalization.');
        return;
      }
      if (encoded.length > _maxAvatarBase64Length) {
        _avatarLog.fine('Self vCard photo payload exceeds max length.');
        return;
      }

      final bytes = base64Decode(encoded);
      if (bytes.isEmpty) {
        _avatarLog.fine('Self vCard avatar bytes empty after decode.');
        return;
      }
      if (bytes.length > _maxAvatarBytes) {
        _avatarLog.fine('Self vCard avatar bytes exceed max size.');
        return;
      }
      if (!_ownsSelfAvatarRefresh(owner)) {
        return;
      }
      final path = await _writeAvatarFile(bytes: bytes);
      if (!_ownsSelfAvatarRefresh(owner)) {
        return;
      }
      await _storeAvatar(jid: bareJid, path: path, hash: hash);
    } on Exception catch (error, stackTrace) {
      _avatarLog.warning(
        'Failed to refresh self vCard avatar.',
        error,
        stackTrace,
      );
    } finally {
      if (_ownsSelfAvatarRefresh(owner)) {
        _setSelfAvatarHydrating(false);
      }
    }
  }

  Future<void> scheduleAvatarRefresh(
    Iterable<String> jids, {
    bool force = false,
  }) async {
    final refreshes = <String>[];
    final seenJids = <String>{};
    for (final jid in jids) {
      final bareJid = _avatarSafeBareJid(jid);
      if (bareJid == null) continue;
      if (!seenJids.add(bareJid)) continue;
      refreshes.add(bareJid);
    }
    if (refreshes.isEmpty) return;
    const maxConcurrent = 6;
    for (var index = 0; index < refreshes.length; index += maxConcurrent) {
      final end = index + maxConcurrent;
      final batch = refreshes.sublist(
        index,
        end > refreshes.length ? refreshes.length : end,
      );
      await Future.wait(
        batch.map((jid) => _refreshAvatarForJid(jid, force: force)),
      );
    }
  }

  Future<void> _refreshConversationAvatars(Iterable<String> jids) async {
    if (jids.isEmpty) return;
    await scheduleAvatarRefresh(jids);
  }

  Future<bool> refreshAvatarsForConversationIndex() async {
    final refreshed = await _refreshConversationIndexAvatars();
    await refreshSelfAvatarIfNeeded();
    return refreshed;
  }

  Future<bool> _refreshConversationIndexAvatars() async {
    List<Chat> chats;
    try {
      chats = await _dbOpReturning<XmppDatabase, List<Chat>>(
        (db) => db.getChats(
          start: _conversationAvatarChatStart,
          end: _conversationAvatarChatEnd,
        ),
      );
    } on XmppAbortedException {
      return false;
    }
    final directJids = <String>{};
    final principal = _myJid?.toBare().toString();
    if (principal == null) return false;
    for (final chat in chats) {
      if (chat.archived || chat.isDetachedArchive) continue;
      if (!chat.transport.isXmpp) continue;
      if (chat.accountJid != principal) continue;
      if (chat.type != ChatType.chat) continue;
      final jid = chat.peerJid?.trim();
      if (jid == null || jid.isEmpty) continue;
      directJids.add(jid);
    }
    if (directJids.isNotEmpty) {
      await _refreshConversationAvatars(directJids);
    }
    return true;
  }

  Future<void> storeAvatarBytesForJid({
    required String jid,
    required Uint8List bytes,
    String? hash,
  }) async {
    final bareJid = _avatarSafeBareJid(jid);
    if (bareJid == null) return;
    if (bytes.isEmpty) return;
    if (bytes.length > _maxAvatarBytes) return;
    if (!_isSupportedAvatarBytes(bytes)) return;
    final resolvedHash = _resolveAvatarHash(bytes, hash);
    try {
      final existingHash = await _storedAvatarHash(bareJid);
      if (existingHash != null && existingHash == resolvedHash) {
        final existingPath = await _storedAvatarPath(bareJid);
        if (await _hasCachedAvatarFile(existingPath)) {
          return;
        }
      }
      final path = await _writeAvatarFile(bytes: bytes);
      await _storeAvatar(jid: bareJid, path: path, hash: resolvedHash);
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine('Failed to store avatar bytes.', error, stackTrace);
    }
  }

  String _resolveAvatarHash(Uint8List bytes, String? hash) {
    final trimmed = hash?.trim();
    if (trimmed?.isNotEmpty == true) return trimmed!;
    return sha1.convert(bytes).toString();
  }

  bool _isSameDomainAvatarJid(String bareJid) {
    final normalized = bareJid.trim();
    if (normalized.isEmpty) return false;
    final myBareJid = _myJid?.toBare().toString();
    if (myBareJid == null || myBareJid.isEmpty) return false;
    if (sameBareAddress(normalized, myBareJid)) return true;
    final targetJid = parseJid(normalized);
    final selfJid = parseJid(myBareJid);
    if (targetJid == null || selfJid == null) return false;
    return targetJid.domain == selfJid.domain;
  }

  Future<bool> _shouldSkipAvatarForBareJid(String bareJid) async {
    final normalized = bareJid.trim();
    if (normalized.isEmpty) return _avatarSkipDefault;
    if (!_isSameDomainAvatarJid(normalized)) return true;
    try {
      final chat = await _dbOpReturning<XmppDatabase, Chat?>(
        (db) => db.getChat(normalized),
      );
      return chat?.type == ChatType.groupChat;
    } on XmppAbortedException {
      return _avatarSkipDefault;
    }
  }

  Future<void> prefetchAvatarForJid(String jid) => _refreshAvatarForJid(jid);

  Future<void> refreshSelfAvatarIfNeeded({bool force = false}) async {
    final bareJid = _myJid?.toBare().toString();
    if (bareJid == null || bareJid.isEmpty) return;
    await _refreshAvatarForJid(bareJid, force: force);
  }

  Future<void> _notifyCachedSelfAvatarIfAvailable() async {
    if (!isStateStoreReady) return;
    final myBareJid = _myJid?.toBare().toString();
    if (myBareJid == null || myBareJid.isEmpty) return;
    if (avatarEncryptionKey == null) return;

    try {
      final stored = await _dbOpReturning<XmppStateStore, Avatar?>((ss) async {
        final path = ss.read(key: selfAvatarPathKey) as String?;
        final hash = ss.read(key: selfAvatarHashKey) as String?;
        final resolvedPath = path?.trim();
        if (resolvedPath == null || resolvedPath.isEmpty) return null;
        return Avatar(path: resolvedPath, hash: hash?.trim());
      });
      if (stored == null) return;
      final path = stored.path;
      if (!await _hasCachedAvatarFile(path)) return;

      _markPubSubAvatarPreferred(myBareJid);
      _setCachedSelfAvatar(Avatar(path: path, hash: stored.hash));
    } on XmppAbortedException {
      return;
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine(
        'Failed to load cached self avatar reference.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _refreshAvatarFromVCardRequest(
    String bareJid, {
    Object? owner,
    bool force = false,
  }) async {
    final normalizedJid = bareJid.trim();
    if (normalizedJid.isEmpty) return;
    if (await _shouldSkipAvatarForBareJid(normalizedJid)) {
      _avatarLog.fine('VCard request skipped; jid marked skippable.');
      return;
    }
    final myBareJid = _myJid?.toBare().toString();
    final isSelf = myBareJid != null && myBareJid == normalizedJid;
    if (isSelf) {
      await _requestSelfAvatarRefresh(
        _SelfAvatarRefreshRequest(preferPubSub: true, force: force),
      );
      return;
    }
    Object? refreshToken;
    try {
      _avatarLog.fine('Refreshing vCard avatar. isSelf=$isSelf force=$force.');
      final manager = _connection.getManager<mox.VCardManager>();
      if (manager == null) {
        _avatarLog.fine('VCardManager unavailable; skipping refresh.');
        return;
      }
      final startedRefresh = owner ?? _startAvatarRefresh(normalizedJid);
      if (startedRefresh == null) {
        _avatarLog.fine('VCard request already in progress; skipping.');
        return;
      }
      refreshToken = startedRefresh;
      if (isSelf) {
        _emitSelfAvatarHydrating();
      }

      final vcardResult = await _withAvatarRefreshTimeout(
        manager.requestVCard(mox.JID.fromString(normalizedJid)),
        operationName: 'Avatar vCard fetch',
      );
      if (vcardResult.isType<mox.VCardError>()) {
        _avatarLog.fine('VCard request failed; aborting refresh.');
        return;
      }
      final vcard = vcardResult.get<mox.VCard>();
      final rawEncoded = vcard.photo?.binval?.trim();
      if (rawEncoded == null || rawEncoded.isEmpty) {
        _avatarLog.fine('VCard photo missing; aborting refresh.');
        return;
      }
      if (rawEncoded.length > _maxAvatarBase64Length * 2) {
        _avatarLog.fine('VCard photo payload too large; aborting refresh.');
        return;
      }
      final encoded = rawEncoded.replaceAll(RegExp(r'\s+'), '');
      if (encoded.isEmpty) {
        _avatarLog.fine('VCard photo payload empty after normalization.');
        return;
      }
      if (encoded.length > _maxAvatarBase64Length) {
        _avatarLog.fine('VCard photo payload exceeds max length.');
        return;
      }

      Uint8List bytes;
      try {
        bytes = base64Decode(encoded);
      } on FormatException {
        _avatarLog.fine('VCard photo base64 decode failed.');
        return;
      }
      if (bytes.isEmpty) {
        _avatarLog.fine('VCard avatar bytes empty after decode.');
        return;
      }
      if (bytes.length > _maxAvatarBytes) {
        _avatarLog.fine('VCard avatar bytes exceed max size.');
        return;
      }
      if (!_isSupportedAvatarBytes(bytes)) {
        _avatarLog.fine('VCard avatar bytes not supported.');
        return;
      }

      final hash = sha1.convert(bytes).toString();
      if (!force) {
        final existingHash = await _storedAvatarHash(normalizedJid);
        if (existingHash != null && existingHash == hash) {
          final existingPath = await _storedAvatarPath(normalizedJid);
          if (await _hasCachedAvatarFile(existingPath)) {
            return;
          }
        }
      }

      if (!_ownsAvatarRefresh(normalizedJid, refreshToken)) {
        _avatarLog.fine('Dropping stale vCard avatar refresh before write.');
        return;
      }
      final path = await _writeAvatarFile(bytes: bytes);
      if (!_ownsAvatarRefresh(normalizedJid, refreshToken)) {
        _avatarLog.fine('Dropping stale vCard avatar refresh result.');
        return;
      }
      await _storeAvatar(jid: normalizedJid, path: path, hash: hash);
      _avatarLog.fine('VCard avatar stored successfully.');
    } catch (error, stackTrace) {
      _avatarLog.warning('Failed to refresh vCard avatar.', error, stackTrace);
    } finally {
      if (owner == null && refreshToken != null) {
        _finishAvatarRefresh(normalizedJid, refreshToken);
        if (isSelf) {
          _emitSelfAvatarHydrating();
        }
      }
    }
  }

  bool _isSupportedAvatarBytes(Uint8List bytes) =>
      _matchesSignature(bytes, _pngMagicBytes) ||
      _matchesSignature(bytes, _jpegMagicBytes);

  bool _matchesSignature(Uint8List bytes, List<int> signature) {
    if (bytes.length < signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return false;
    }
    return true;
  }

  Future<void> _refreshRosterAvatarsFromCache() async {
    List<String> rosterJids;
    try {
      rosterJids = await _dbOpReturning<XmppDatabase, List<String>>(
        (db) async =>
            (await db.getRosterContacts()).map((item) => item.jid).toList(),
      );
    } on XmppAbortedException {
      return;
    }
    _avatarLog.fine('Refreshing roster avatars from cache.');
    if (rosterJids.isEmpty) return;
    await scheduleAvatarRefresh(rosterJids);
  }

  Future<void> _refreshAvatarForJid(
    String jid, {
    bool force = false,
    List<mox.UserAvatarMetadata>? metadata,
  }) async {
    final bareJid = _avatarSafeBareJid(jid);
    if (bareJid == null) return;
    if (await _shouldSkipAvatarForBareJid(bareJid)) {
      _avatarLog.fine('Avatar refresh skipped; jid marked skippable.');
      return;
    }
    final myBareJid = _myJid?.toBare().toString();
    final isSelf = myBareJid != null && myBareJid == bareJid;
    if (isSelf) {
      await _requestSelfAvatarRefresh(
        _SelfAvatarRefreshRequest(
          preferPubSub: true,
          force: force,
          metadata: metadata,
          clearReason: _avatarClearReasonMetadataEmpty,
        ),
      );
      return;
    }
    Object? refreshToken;
    try {
      final manager = _connection.getManager<mox.UserAvatarManager>();
      _avatarLog.fine(
        'Refreshing avatar. isSelf=$isSelf force=$force '
        'metadataProvided=${metadata != null}.',
      );
      if (manager == null) {
        await _refreshAvatarFromVCardRequest(bareJid);
        return;
      }
      final startedRefresh = _startAvatarRefresh(bareJid);
      if (startedRefresh == null) {
        _avatarLog.fine('Avatar refresh already in progress; skipping.');
        return;
      }
      refreshToken = startedRefresh;
      final existingHash = await _storedAvatarHash(bareJid);
      if (metadata != null && metadata.isEmpty) {
        _avatarLog.fine('Metadata empty during refresh; clearing avatar.');
        await _clearAvatarForJid(
          bareJid,
          reason: _avatarClearReasonMetadataEmpty,
        );
        return;
      }

      mox.UserAvatarMetadata? selectedMetadata;
      if (metadata != null) {
        selectedMetadata = _selectMetadata(metadata);
      } else {
        switch (await _loadMetadata(bareJid)) {
          case final _AvatarMetadataLoaded loaded:
            selectedMetadata = loaded.metadata;
          case _AvatarMetadataDisabled():
            if (_ownsAvatarRefresh(bareJid, refreshToken)) {
              await _clearAvatarForJid(bareJid);
            }
            return;
          case _AvatarMetadataMissing():
            _unmarkPubSubAvatarPreferred(bareJid);
            _avatarLog.fine(
              'Avatar metadata missing; requesting vCard fallback.',
            );
            await _refreshAvatarFromVCardRequest(
              bareJid,
              force: true,
              owner: refreshToken,
            );
            return;
          case _AvatarMetadataLoadFailed():
            _avatarLog.fine(
              'Avatar metadata load failed; requesting vCard fallback.',
            );
            if (!isSelf) {
              await _refreshAvatarFromVCardRequest(
                bareJid,
                force: true,
                owner: refreshToken,
              );
            }
            return;
        }
      }
      if (selectedMetadata == null) {
        _avatarLog.fine('No usable avatar metadata selected; skipping.');
        return;
      }
      _markPubSubAvatarPreferred(bareJid);
      if (!force &&
          existingHash != null &&
          existingHash == selectedMetadata.id) {
        final existingPath = await _storedAvatarPath(bareJid);
        if (await _hasCachedAvatarFile(existingPath)) {
          return;
        }
      }

      final avatarDataResult = await _withAvatarRefreshTimeout(
        manager.getUserAvatarData(
          mox.JID.fromString(bareJid),
          selectedMetadata.id,
        ),
        operationName: 'Avatar data fetch',
      );
      if (avatarDataResult.isType<mox.AvatarError>()) {
        _avatarLog.fine('Avatar data fetch failed; aborting refresh.');
        return;
      }
      final avatarData = avatarDataResult.get<mox.UserAvatarData>();
      Uint8List bytes;
      try {
        final normalized = avatarData.base64.replaceAll(RegExp(r'\s+'), '');
        bytes = base64Decode(normalized);
      } on FormatException {
        _avatarLog.fine('Avatar data base64 decode failed.');
        return;
      }
      if (bytes.isEmpty) {
        _avatarLog.fine('Avatar data payload empty after decode.');
        return;
      }
      if (bytes.length > _maxAvatarBytes) {
        _avatarLog.fine('Avatar data payload exceeds max bytes.');
        return;
      }

      if (!_ownsAvatarRefresh(bareJid, refreshToken)) {
        _avatarLog.fine('Dropping stale avatar refresh before write.');
        return;
      }
      final path = await _writeAvatarFile(bytes: bytes);
      if (!_ownsAvatarRefresh(bareJid, refreshToken)) {
        _avatarLog.fine('Dropping stale avatar refresh result.');
        return;
      }
      await _storeAvatar(jid: bareJid, path: path, hash: avatarData.hash);
      _avatarLog.fine('Avatar refresh stored successfully.');
    } catch (error, stackTrace) {
      _avatarLog.warning('Failed to refresh avatar.', error, stackTrace);
    } finally {
      if (refreshToken != null) {
        _finishAvatarRefresh(bareJid, refreshToken);
      }
    }
  }

  Future<_AvatarMetadataLoadResult> _loadMetadata(String jid) async {
    final pubsub = _connection.getManager<mox.PubSubManager>();
    if (pubsub == null) {
      _avatarLog.fine('PubSubManager unavailable; cannot load metadata.');
      return const _AvatarMetadataLoadFailed();
    }
    final result = await RoomAwareUserAvatarManager._readMetadataItems(
      pubsub,
      mox.JID.fromString(jid),
      isOwnAvatar: jid == _myJid?.toBare().toString(),
      emit: emitXmppOperation,
    );

    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      if (error is mox.ItemNotFoundError || error is mox.NoItemReturnedError) {
        _avatarLog.fine('Metadata fetch returned no items.');
        return const _AvatarMetadataMissing();
      }
      _avatarLog.fine('Metadata fetch failed after retry.');
      return const _AvatarMetadataLoadFailed();
    }

    final items = result.get<List<mox.PubSubItem>>();
    if (items.isEmpty) {
      _avatarLog.fine('Metadata fetch returned empty payload list.');
      return const _AvatarMetadataMissing();
    }

    final item = items.first;
    if (!item.hasValidOwnerPublisher(mox.JID.fromString(jid))) {
      return const _AvatarMetadataLoadFailed();
    }
    final payload = item.payload;
    if (payload == null) {
      _avatarLog.fine('Metadata payload missing.');
      return const _AvatarMetadataLoadFailed();
    }

    final metadata = RoomAwareUserAvatarManager.parseMetadata(payload);
    if (metadata == null) return const _AvatarMetadataLoadFailed();
    if (metadata.isEmpty) return const _AvatarMetadataDisabled();

    final selected = _selectMetadata(metadata);
    if (selected == null) {
      _avatarLog.fine('Metadata selection failed; no valid entries.');
      return const _AvatarMetadataLoadFailed();
    }

    return _AvatarMetadataLoaded(selected);
  }

  mox.UserAvatarMetadata? _selectMetadata(
    List<mox.UserAvatarMetadata> metadata,
  ) {
    if (metadata.isEmpty) return null;
    mox.UserAvatarMetadata? selected;
    var selectedArea = 0;
    var selectedLength = 0;
    for (final item in metadata) {
      if (item.length <= 0 || item.length > _maxAvatarBytes) continue;
      final area = (item.width ?? 0) * (item.height ?? 0);
      if (selected == null ||
          area > selectedArea ||
          (area == selectedArea && item.length > selectedLength)) {
        selected = item;
        selectedArea = area;
        selectedLength = item.length;
      }
    }
    return selected;
  }

  Future<String?> _storedAvatarHash(String jid) async {
    try {
      final hash = await _dbOpReturning<XmppDatabase, String?>((db) async {
        final roster = await db.getRosterItem(jid);
        if (roster?.avatarHash != null) return roster!.avatarHash;
        final chat = await db.getChat(jid);
        return chat?.avatarHash ?? chat?.contactAvatarHash;
      });
      if (hash != null) return hash;
      final myBareJid = _myJid?.toBare().toString();
      if (myBareJid != null && myBareJid == jid && isStateStoreReady) {
        final storedHash = await _dbOpReturning<XmppStateStore, String?>(
          (ss) => ss.read(key: selfAvatarHashKey) as String?,
        );
        if (storedHash != null && storedHash.trim().isNotEmpty) {
          return storedHash;
        }
      }
      if (myBareJid != null && myBareJid == jid) {
        final cachedHash = _cachedSelfAvatar?.hash?.trim();
        if (cachedHash?.isNotEmpty == true) {
          return cachedHash;
        }
      }
      return null;
    } on XmppAbortedException {
      return null;
    }
  }

  Future<String?> _storedAvatarPath(String jid) async {
    try {
      final path = await _dbOpReturning<XmppDatabase, String?>((db) async {
        final roster = await db.getRosterItem(jid);
        if (roster?.avatarPath != null) return roster!.avatarPath;
        final chat = await db.getChat(jid);
        return chat?.avatarPath ?? chat?.contactAvatarPath;
      });
      if (path != null) return path;
      final myBareJid = _myJid?.toBare().toString();
      if (myBareJid != null && myBareJid == jid && isStateStoreReady) {
        final storedPath = await _dbOpReturning<XmppStateStore, String?>(
          (ss) => ss.read(key: selfAvatarPathKey) as String?,
        );
        if (storedPath != null && storedPath.trim().isNotEmpty) {
          return storedPath;
        }
      }
      if (myBareJid != null && myBareJid == jid) {
        final cachedPath = _cachedSelfAvatar?.path.trim();
        if (cachedPath?.isNotEmpty == true) {
          return cachedPath;
        }
      }
      return null;
    } on XmppAbortedException {
      return null;
    }
  }

  Future<T> _withAvatarRefreshTimeout<T>(
    Future<T> future, {
    required String operationName,
  }) async {
    try {
      return await future.timeout(_avatarRefreshTimeout);
    } on TimeoutException catch (error, stackTrace) {
      _avatarLog.fine('$operationName timed out.', error, stackTrace);
      rethrow;
    }
  }

  Future<void> _clearAvatarForJid(
    String jid, {
    String? reason,
    _PendingSelfAvatarPublish? expectedPending,
  }) async {
    final bareJid = _avatarSafeBareJid(jid);
    if (bareJid == null) return;
    _avatarRefreshInProgress.remove(bareJid);
    final myBareJid = _myJid?.toBare().toString();
    final isSelf = myBareJid != null && myBareJid == bareJid;
    _avatarLog.fine('Clearing avatar. isSelf=$isSelf reason=$reason.');

    if (isSelf && isStateStoreReady) {
      final revision = _selfAvatarEditRevision;
      final cleared = await _runSelfAvatarStateOperation(() async {
        if (expectedPending != null) {
          final current = await _readPendingSelfAvatarPublish();
          if (current == null ||
              !_pendingSelfAvatarMatches(
                current: current,
                expected: expectedPending,
                selfJid: bareJid,
              )) {
            return false;
          }
        }
        if (revision != _selfAvatarEditRevision ||
            !_isSelfAvatarTarget(bareJid)) {
          return false;
        }
        await _clearPendingSelfAvatarPublish();
        await _persistStoredSelfAvatar(null);
        _setCachedSelfAvatar(null);
        return true;
      });
      if (!cleared || revision != _selfAvatarEditRevision) return;
    }
    await _dbOp<XmppDatabase>((db) async {
      final rosterItem = await db.getRosterItem(bareJid);
      final chat = await db.getChat(bareJid);
      if (rosterItem != null) {
        await db.updateRosterAvatar(
          jid: bareJid,
          avatarPath: null,
          avatarHash: null,
        );
      }
      if (chat != null) {
        await db.updateChatAvatar(
          jid: bareJid,
          avatarPath: null,
          avatarHash: null,
        );
      }
    }, awaitDatabase: true);

  }

  Future<void> _deleteAvatarCacheFile(String path) async {
    final storedValue = path.trim();
    if (storedValue.isEmpty) return;
    _evictCachedAvatarBytes(storedValue);
    final normalizedPath = await _resolveAvatarFilePath(storedValue);
    if (normalizedPath == null) return;
    final scope = await _avatarFileScope();
    final aliases = scope == null
        ? {normalizedPath}
        : scope.storageAliases(normalizedPath);
    for (final alias in aliases) {
      _evictCachedAvatarBytes(alias);
    }
    if (await _avatarCachePathKind(normalizedPath) !=
        _AvatarCachePathKind.activeScope) {
      return;
    }
    final file = File(normalizedPath);
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine('Failed to delete stale avatar file.', error, stackTrace);
    }
  }

  Future<void> _storeAvatar({
    required String jid,
    required String path,
    required String hash,
  }) async {
    final myBareJid = _myJid?.toBare().toString();
    await _dbOp<XmppDatabase>((db) async {
      final rosterItem = await db.getRosterItem(jid);
      final chat = await db.getChat(jid);
      if (rosterItem != null) {
        await db.updateRosterAvatar(
          jid: jid,
          avatarPath: path,
          avatarHash: hash,
        );
      }
      if (chat != null) {
        await db.updateChatAvatar(jid: jid, avatarPath: path, avatarHash: hash);
      }
    }, awaitDatabase: true);
    if (myBareJid != null && myBareJid == jid) {
      await _persistOwnAvatar(path, hash);
      _setCachedSelfAvatar(Avatar(path: path, hash: hash));
    }
  }

  Future<void> _persistOwnAvatar(String path, String hash) async {
    if (!isStateStoreReady) return;
    final myBareJid = _myJid?.toBare().toString();
    if (myBareJid != null && myBareJid.isNotEmpty) {
      _markPubSubAvatarPreferred(myBareJid);
    }
    try {
      await _persistStoredSelfAvatar(Avatar(path: path, hash: hash));
    } on XmppAbortedException {
      return;
    }
  }

  Future<AvatarUploadResult> publishAvatar(
    AvatarUploadPayload payload, {
    bool public = true,
  }) async {
    final targetJid = _avatarSafeBareJid(payload.jid ?? myJid);
    if (targetJid == null) {
      throw XmppAvatarException();
    }
    final isSelfTarget = _isSelfAvatarTarget(targetJid);
    final shouldEmitOperation = isSelfTarget;
    if (shouldEmitOperation) {
      emitXmppOperation(_selfAvatarPublishStartEvent);
    }
    var success = false;
    try {
      if (isSelfTarget) {
        if (!_hasSelfAvatarNegotiatedStream) {
          throw XmppAvatarException(XmppDisconnectedException());
        }
      } else if (connectionState != ConnectionState.connected) {
        throw XmppAvatarException(XmppDisconnectedException());
      }
      _avatarLog.fine('Publishing avatar. public=$public.');
      await _publishAvatarRemoteWithFallback(
        payload: payload,
        targetJid: targetJid,
        public: public,
      );
      _markPubSubAvatarPreferred(targetJid);
      final result = await _storePublishedAvatarLocally(
        payload: payload,
        targetJid: targetJid,
      );
      _avatarLog.fine('Avatar publish completed.');
      success = true;
      return result;
    } on XmppAvatarException catch (error, stackTrace) {
      final cause = error.wrapped;
      if (cause is XmppDisconnectedException) {
        _avatarLog.fine('Avatar publish skipped; connection unavailable.');
        rethrow;
      }
      final isAvatarError = cause is mox.AvatarError;
      final log = isAvatarError ? _avatarLog.warning : _avatarLog.severe;
      log('Failed to publish avatar', error, isAvatarError ? null : stackTrace);
      rethrow;
    } catch (error, stackTrace) {
      _avatarLog.severe('Failed to publish avatar', error, stackTrace);
      throw XmppAvatarException(error);
    } finally {
      if (shouldEmitOperation) {
        emitXmppOperation(
          success
              ? _selfAvatarPublishSuccessEvent
              : _selfAvatarPublishFailureEvent,
        );
      }
    }
  }

  Future<void> _publishAvatarRemoteWithFallback({
    required AvatarUploadPayload payload,
    required String targetJid,
    required bool public,
  }) async {
    try {
      await _publishAvatarRemoteOnce(
        payload: payload,
        targetJid: targetJid,
        public: public,
      );
    } on XmppAvatarException catch (error) {
      final cause = error.wrapped;
      if (!public || (cause is! mox.AvatarError && cause is! mox.PubSubError)) {
        rethrow;
      }
      await _publishAvatarRemoteOnce(
        payload: payload,
        targetJid: targetJid,
        public: false,
      );
    }
  }

  Future<AvatarUploadResult> _storePublishedAvatarLocally({
    required AvatarUploadPayload payload,
    required String targetJid,
  }) async {
    final path = await _writeAvatarFile(bytes: payload.bytes);
    final result = AvatarUploadResult(path: path, hash: payload.hash);
    if (_isSelfAvatarTarget(targetJid)) {
      return _runSelfAvatarStateOperation(() async {
        await _storeAvatar(jid: targetJid, path: path, hash: payload.hash);
        final vCardManager = _connection.getManager<mox.VCardManager>();
        vCardManager?.setLastHash(targetJid, payload.hash);
        _avatarLog.fine('Avatar publish stored locally.');
        return result;
      });
    }
    await _storeAvatar(jid: targetJid, path: path, hash: payload.hash);
    final vCardManager = _connection.getManager<mox.VCardManager>();
    vCardManager?.setLastHash(targetJid, payload.hash);
    _avatarLog.fine('Avatar publish stored locally.');
    return result;
  }

  Future<void> _publishAvatarRemoteOnce({
    required AvatarUploadPayload payload,
    required String targetJid,
    required bool public,
  }) async {
    const openAccessModel = 'open';
    const presenceAccessModel = 'presence';
    const avatarDataTag = 'data';
    const avatarMetadataTag = 'metadata';
    const avatarMetadataInfoTag = 'info';
    const publishModelPublishers = 'publishers';
    const maxPublishedAvatarItems = '1';
    const publishNotRetrievableMessage =
        'Avatar publish succeeded but is not retrievable';
    const notifyEnabled = true;
    const notifyDisabled = false;
    const deliverNotificationsEnabled = true;
    const deliverNotificationsDisabled = false;
    const deliverPayloadsEnabled = true;
    const deliverPayloadsDisabled = false;
    const persistItemsEnabled = true;
    const presenceBasedDeliveryEnabled = true;
    const presenceBasedDeliveryDisabled = false;
    final presenceBasedDelivery = public
        ? presenceBasedDeliveryDisabled
        : presenceBasedDeliveryEnabled;
    final pubsub = _connection.getManager<PubSubManager>();
    if (pubsub == null) {
      _avatarLog.warning('PubSub unavailable; cannot publish avatar.');
      throw XmppAvatarException('PubSub is unavailable');
    }
    _avatarLog.fine('Preparing avatar publish payloads. public=$public.');
    final host = mox.JID.fromString(targetJid);
    final accessModel = public ? openAccessModel : presenceAccessModel;
    final dataPublishOptions = mox.PubSubPublishOptions(
      accessModel: accessModel,
      maxItems: maxPublishedAvatarItems,
      persistItems: persistItemsEnabled,
      publishModel: publishModelPublishers,
      sendLastPublishedItem: null,
    );
    final metadataPublishOptions = mox.PubSubPublishOptions(
      accessModel: accessModel,
      maxItems: maxPublishedAvatarItems,
      persistItems: persistItemsEnabled,
      publishModel: publishModelPublishers,
      sendLastPublishedItem: null,
    );
    final createNodeAccessModel = public
        ? mox.AccessModel.open
        : mox.AccessModel.presence;
    final dataNodeConfig = AxiPubSubNodeConfig(
      accessModel: createNodeAccessModel,
      publishModel: publishModelPublishers,
      deliverNotifications: deliverNotificationsDisabled,
      deliverPayloads: deliverPayloadsDisabled,
      maxItems: maxPublishedAvatarItems,
      notifyRetract: notifyDisabled,
      notifyDelete: notifyDisabled,
      notifyConfig: notifyDisabled,
      notifySub: notifyDisabled,
      presenceBasedDelivery: presenceBasedDelivery,
      persistItems: persistItemsEnabled,
      sendLastPublishedItem: null,
    );
    final metadataNodeConfig = AxiPubSubNodeConfig(
      accessModel: createNodeAccessModel,
      publishModel: publishModelPublishers,
      deliverNotifications: deliverNotificationsEnabled,
      deliverPayloads: deliverPayloadsEnabled,
      maxItems: maxPublishedAvatarItems,
      notifyRetract: notifyEnabled,
      notifyDelete: notifyEnabled,
      notifyConfig: notifyEnabled,
      notifySub: notifyEnabled,
      presenceBasedDelivery: presenceBasedDelivery,
      persistItems: persistItemsEnabled,
      sendLastPublishedItem: null,
    );

    final encodedData = await compute(
      _base64EncodeAvatarPublishPayload,
      payload.bytes,
    );
    final dataPayload = (mox.XmlBuilder.withNamespace(
      'data',
      mox.userAvatarDataXmlns,
    )..text(encodedData)).build();
    final metadataPayload =
        (mox.XmlBuilder.withNamespace('metadata', mox.userAvatarMetadataXmlns)
              ..child(
                (mox.XmlBuilder('info')
                      ..attr('bytes', payload.bytes.length.toString())
                      ..attr('height', payload.height.toString())
                      ..attr('width', payload.width.toString())
                      ..attr('type', (payload.mimeType))
                      ..attr('id', (payload.hash)))
                    .build(),
              ))
            .build();

    Future<void> ensureNodeConfigured({
      required String node,
      required AxiPubSubNodeConfig config,
    }) async {
      final cacheKey = _avatarConfigKey(
        node: node,
        accessModel: config.accessModel,
      );
      if (_configuredAvatarNodes.contains(cacheKey)) {
        _avatarLog.fine('Avatar node config cached; skipping configure.');
        return;
      }

      final configured = await pubsub
          .configureNode(host, node, config)
          .timeout(_avatarPublishTimeout);
      if (!configured.isType<mox.PubSubError>()) {
        _avatarLog.fine('Avatar node configured successfully.');
        _configuredAvatarNodes.add(cacheKey);
        return;
      }
      var configuredError = configured.get<mox.PubSubError>();
      _avatarLog.fine(
        'Avatar node configure failed with ${configuredError.runtimeType}.',
      );
      final shouldCreateNode = configuredError.indicatesMissingNode;
      if (!shouldCreateNode) {
        return;
      }

      try {
        await pubsub
            .createNodeWithConfig(
              host,
              config.withoutSendLastPublishedItem().toNodeConfig(),
              nodeId: node,
            )
            .timeout(_avatarPublishTimeout);
        final confirmed = await pubsub
            .configureNode(host, node, config)
            .timeout(_avatarPublishTimeout);
        if (!confirmed.isType<mox.PubSubError>()) {
          _avatarLog.fine('Avatar node created and configured successfully.');
          _configuredAvatarNodes.add(cacheKey);
          return;
        }
      } on Exception {
        // ignore and retry below
      }

      try {
        await pubsub
            .createNode(host, nodeId: node)
            .timeout(_avatarPublishTimeout);
        final confirmed = await pubsub
            .configureNode(host, node, config)
            .timeout(_avatarPublishTimeout);
        if (!confirmed.isType<mox.PubSubError>()) {
          _avatarLog.fine('Avatar node configured after create.');
          _configuredAvatarNodes.add(cacheKey);
          return;
        }
      } on Exception {
        return;
      }
    }

    Future<void> publishData() async {
      _avatarLog.fine('Publishing avatar data payload.');
      await ensureNodeConfigured(
        node: mox.userAvatarDataXmlns,
        config: dataNodeConfig,
      );
      final result = await pubsub
          .publish(
            host,
            mox.userAvatarDataXmlns,
            dataPayload,
            id: payload.hash,
            options: dataPublishOptions,
            autoCreate: true,
            createNodeConfig: dataNodeConfig
                .withoutSendLastPublishedItem()
                .toNodeConfig(),
          )
          .timeout(_avatarPublishTimeout);
      if (result.isType<mox.PubSubError>()) {
        _avatarLog.fine(
          'Avatar data publish failed with '
          '${result.get<mox.PubSubError>().runtimeType}.',
        );
        throw XmppAvatarException(result.get<mox.PubSubError>());
      }
      _avatarLog.fine('Avatar data publish succeeded.');
    }

    Future<void> publishMetadata() async {
      _avatarLog.fine('Publishing avatar metadata payload.');
      await ensureNodeConfigured(
        node: mox.userAvatarMetadataXmlns,
        config: metadataNodeConfig,
      );
      final result = await pubsub
          .publish(
            host,
            mox.userAvatarMetadataXmlns,
            metadataPayload,
            id: payload.hash,
            options: metadataPublishOptions,
            autoCreate: true,
            createNodeConfig: metadataNodeConfig
                .withoutSendLastPublishedItem()
                .toNodeConfig(),
          )
          .timeout(_avatarPublishTimeout);
      if (result.isType<mox.PubSubError>()) {
        _avatarLog.fine(
          'Avatar metadata publish failed with '
          '${result.get<mox.PubSubError>().runtimeType}.',
        );
        throw XmppAvatarException(result.get<mox.PubSubError>());
      }
      _avatarLog.fine('Avatar metadata publish succeeded.');
    }

    bool isRetriableVerificationError(mox.PubSubError error) =>
        error is mox.ItemNotFoundError ||
        error is mox.NoItemReturnedError ||
        error is mox.MalformedResponseError ||
        error is mox.UnknownPubSubError;

    Future<bool> waitForStoredItem({
      required String node,
      required String expectedTag,
    }) async {
      for (
        var attempt = 0;
        attempt < _avatarPublishVerificationAttempts;
        attempt++
      ) {
        _avatarLog.fine(
          'Verifying avatar publish. node=$node attempt=${attempt + 1}.',
        );
        final result = await pubsub
            .getItem(host, node, payload.hash)
            .timeout(_avatarPublishVerificationTimeout);
        if (result.isType<mox.PubSubError>()) {
          final error = result.get<mox.PubSubError>();
          final shouldRetry =
              isRetriableVerificationError(error) &&
              attempt + 1 < _avatarPublishVerificationAttempts;
          _avatarLog.fine(
            'Avatar verify failed with ${error.runtimeType}; '
            'retry=$shouldRetry.',
          );
          if (!shouldRetry) {
            return false;
          }
          await Future<void>.delayed(_avatarPublishVerificationDelay);
          continue;
        }

        final item = result.get<mox.PubSubItem>();
        final storedPayload = item.payload;
        final isValid =
            storedPayload != null &&
            storedPayload.tag == expectedTag &&
            storedPayload.attributes['xmlns'] == node &&
            (storedPayload.innerText().trim().isNotEmpty ||
                storedPayload.findTags(avatarMetadataInfoTag).isNotEmpty);
        if (isValid) {
          _avatarLog.fine('Avatar verify succeeded.');
          return true;
        }
        if (attempt + 1 >= _avatarPublishVerificationAttempts) {
          _avatarLog.fine('Avatar verify failed: payload invalid.');
          return false;
        }
        await Future<void>.delayed(_avatarPublishVerificationDelay);
      }
      return false;
    }

    Future<void> publishOrVerifyOnTimeout({
      required Future<void> Function() publish,
      required String node,
      required String expectedTag,
    }) async {
      try {
        await publish();
      } on TimeoutException {
        final stored = await waitForStoredItem(
          node: node,
          expectedTag: expectedTag,
        );
        if (!stored) rethrow;
      }
    }

    await publishOrVerifyOnTimeout(
      publish: publishData,
      node: mox.userAvatarDataXmlns,
      expectedTag: avatarDataTag,
    );
    await publishOrVerifyOnTimeout(
      publish: publishMetadata,
      node: mox.userAvatarMetadataXmlns,
      expectedTag: avatarMetadataTag,
    );

    final metadataStored = await waitForStoredItem(
      node: mox.userAvatarMetadataXmlns,
      expectedTag: avatarMetadataTag,
    );
    final dataStored = await waitForStoredItem(
      node: mox.userAvatarDataXmlns,
      expectedTag: avatarDataTag,
    );
    if (!metadataStored || !dataStored) {
      await ensureNodeConfigured(
        node: mox.userAvatarDataXmlns,
        config: dataNodeConfig,
      );
      await ensureNodeConfigured(
        node: mox.userAvatarMetadataXmlns,
        config: metadataNodeConfig,
      );
      await publishData();
      await publishMetadata();
      final repairedMetadataStored = await waitForStoredItem(
        node: mox.userAvatarMetadataXmlns,
        expectedTag: avatarMetadataTag,
      );
      final repairedDataStored = await waitForStoredItem(
        node: mox.userAvatarDataXmlns,
        expectedTag: avatarDataTag,
      );
      if (!repairedMetadataStored || !repairedDataStored) {
        throw XmppAvatarException(publishNotRetrievableMessage);
      }
    }

    _avatarLog.fine('Avatar publish verified remotely.');
  }

  String _avatarConfigKey({
    required String node,
    required mox.AccessModel accessModel,
  }) => '$node$_avatarConfigKeySeparator${accessModel.value}';

  Future<Uint8List?> loadAvatarBytes(String path) async {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty) return null;

    final replay = _avatarLoadsInFlight[normalizedPath];
    if (replay != null) {
      return replay;
    }

    final nextReplay = _loadAvatarBytesInternal(normalizedPath);
    _avatarLoadsInFlight[normalizedPath] = nextReplay;
    try {
      return await nextReplay;
    } finally {
      if (identical(_avatarLoadsInFlight[normalizedPath], nextReplay)) {
        _avatarLoadsInFlight.remove(normalizedPath);
      }
    }
  }

  Future<Uint8List?> _loadAvatarBytesInternal(String storedValue) async {
    final normalizedPath = await _resolveAvatarFilePath(storedValue);
    if (normalizedPath == null) return null;
    final reference = AppOwnedFileReference.decode(storedValue);
    if (reference.isPortable &&
        await _avatarCachePathKind(normalizedPath) !=
            _AvatarCachePathKind.activeScope) {
      return null;
    }

    final bytes = await _runAvatarFileOperation(normalizedPath, () async {
      final pathKind = await _avatarCachePathKind(normalizedPath);
      if (pathKind == _AvatarCachePathKind.outsideRoot) {
        _avatarLog.warning('Rejected avatar path outside cache directory.');
        return null;
      }
      if (pathKind == _AvatarCachePathKind.otherScope) {
        _avatarLog.fine('Avatar belongs to an unavailable cache scope.');
        return null;
      }

      final cached = cachedAvatarBytes(normalizedPath);
      if (cached != null && cached.isNotEmpty) {
        return cached;
      }

      final file = File(normalizedPath);
      if (!await file.exists()) {
        _avatarLog.fine(
          'Cached avatar file is unavailable; retaining its reference.',
        );
        return null;
      }
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) {
          _avatarLog.warning(
            'Cached avatar file is empty; retaining its reference.',
          );
          _evictCachedAvatarBytes(normalizedPath);
          return null;
        }
        final isEncrypted = p.extension(normalizedPath).toLowerCase() == '.enc';
        if (!isEncrypted) {
          if (pathKind == _AvatarCachePathKind.legacyRoot) {
            await _migrateLegacyAvatarPath(
              oldPath: normalizedPath,
              bytes: bytes,
            );
            return bytes;
          }
          _cacheAvatarBytes(normalizedPath, bytes);
          return bytes;
        }
        if (avatarEncryptionKey == null) {
          _avatarLog.warning(
            'Avatar key unavailable; cannot decrypt cached avatar.',
          );
          return null;
        }
        final decrypted = await _decryptAvatarBytes(bytes);
        if (decrypted.isEmpty) {
          _avatarLog.warning(
            'Cached avatar decrypted to an empty payload; retaining its reference.',
          );
          _evictCachedAvatarBytes(normalizedPath);
          return null;
        }
        if (pathKind == _AvatarCachePathKind.legacyRoot) {
          await _migrateLegacyAvatarPath(
            oldPath: normalizedPath,
            bytes: decrypted,
          );
          return decrypted;
        }
        _cacheAvatarBytes(normalizedPath, decrypted);
        return decrypted;
      } on FileSystemException catch (error, stackTrace) {
        _avatarLog.warning('Cached avatar is unavailable.', error, stackTrace);
        return null;
      } on SecretBoxAuthenticationError catch (error, stackTrace) {
        _avatarLog.warning(
          'Cached avatar cannot be decrypted.',
          error,
          stackTrace,
        );
        _evictCachedAvatarBytes(normalizedPath);
        return null;
      } on XmppAvatarException catch (error, stackTrace) {
        _avatarLog.warning(
          'Cached avatar cannot be loaded.',
          error,
          stackTrace,
        );
        return null;
      } on XmppAbortedException {
        return null;
      }
    });
    if (bytes != null) _cacheAvatarBytes(storedValue, bytes);
    return bytes;
  }

  Future<T> _runAvatarFileOperation<T>(
    String path,
    Future<T> Function() operation,
  ) async {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty) {
      return operation();
    }

    final previous = _avatarFileOperations[normalizedPath];
    final completer = Completer<void>();
    final next = completer.future;
    _avatarFileOperations[normalizedPath] = next;
    if (previous != null) {
      await previous;
    }

    try {
      return await operation();
    } finally {
      completer.complete();
      if (identical(_avatarFileOperations[normalizedPath], next)) {
        _avatarFileOperations.remove(normalizedPath);
      }
    }
  }

  Future<T> _runSelfAvatarStateOperation<T>(
    Future<T> Function() operation,
  ) async {
    final previous = _selfAvatarStateOperation;
    final completer = Completer<void>();
    final next = completer.future;
    _selfAvatarStateOperation = next;
    await previous;

    try {
      return await operation();
    } finally {
      completer.complete();
      if (identical(_selfAvatarStateOperation, next)) {
        _selfAvatarStateOperation = Future<void>.value();
      }
    }
  }

  bool _isSelfAvatarTarget(String targetJid) =>
      _avatarSafeBareJid(targetJid) == _myJid?.toBare().toString();

  Future<void> _persistPendingSelfAvatarPublish({
    required String accountJid,
    required String path,
    required AvatarUploadPayload payload,
    required bool public,
  }) async {
    if (!isStateStoreReady || avatarEncryptionKey == null) return;
    final pending = _PendingSelfAvatarPublish(
      path: await _storedAvatarValue(path),
      hash: payload.hash,
      mimeType: payload.mimeType,
      width: payload.width,
      height: payload.height,
      public: public,
      jid: accountJid,
    );
    try {
      await _dbOp<XmppStateStore>(
        (ss) => ss.write(
          key: selfAvatarPendingPublishKey,
          value: jsonEncode(pending.toJson()),
        ),
        awaitDatabase: true,
      );
    } on XmppAbortedException {
      return;
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine(
        'Failed to persist pending self avatar publish.',
        error,
        stackTrace,
      );
    }
  }

  Avatar? _readStoredSelfAvatar(XmppStateStore store) {
    final rawStored = store.read(key: _selfAvatarStateKey);
    final encoded = rawStored is Map
        ? Map<Object?, Object?>.from(rawStored)
        : null;
    if (encoded != null) {
      final path = encoded[_storedAvatarPathField] as String?;
      final hash = encoded[_storedAvatarHashField] as String?;
      return Avatar.tryParse(path: path, hash: hash);
    }
    final path = store.read(key: selfAvatarPathKey) as String?;
    final hash = store.read(key: selfAvatarHashKey) as String?;
    return Avatar.tryParse(path: path, hash: hash);
  }

  Future<void> _persistStoredSelfAvatar(Avatar? avatar) async {
    final path = avatar == null ? null : await _storedAvatarValue(avatar.path);
    await _dbOp<XmppStateStore>((store) async {
      await store.writeAll(
        data: <RegisteredStateKey, Object?>{
          selfAvatarPathKey: path,
          selfAvatarHashKey: avatar?.hash,
          _selfAvatarStateKey: avatar == null
              ? null
              : <String, String?>{
                  _storedAvatarPathField: path,
                  _storedAvatarHashField: avatar.hash,
                },
        },
      );
    }, awaitDatabase: true);
  }

  bool _storedAvatarsMatch(Avatar? left, Avatar? right) =>
      left?.path == right?.path && left?.hash == right?.hash;

  Future<_PendingSelfAvatarPublish?> _readPendingSelfAvatarPublish() async {
    if (!isStateStoreReady) return null;
    try {
      final raw = await _dbOpReturning<XmppStateStore, String?>(
        (ss) async => ss.read(key: selfAvatarPendingPublishKey) as String?,
      );
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return _PendingSelfAvatarPublish.fromJson(decoded);
    } on XmppAbortedException {
      return null;
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine(
        'Failed to read pending self avatar publish.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<void> _clearPendingSelfAvatarPublish() async {
    if (!isStateStoreReady) return;
    try {
      await _dbOp<XmppStateStore>(
        (ss) => ss.write(key: selfAvatarPendingPublishKey, value: null),
        awaitDatabase: true,
      );
    } on XmppAbortedException {
      return;
    } on Exception catch (error, stackTrace) {
      _avatarLog.fine(
        'Failed to clear pending self avatar publish.',
        error,
        stackTrace,
      );
    }
  }

  bool _pendingSelfAvatarMatches({
    required _PendingSelfAvatarPublish current,
    required _PendingSelfAvatarPublish expected,
    required String selfJid,
  }) {
    return current.path.trim() == expected.path.trim() &&
        _pendingSelfAvatarUploadMatches(
          current: current,
          expected: expected,
          selfJid: selfJid,
        );
  }

  bool _pendingSelfAvatarUploadMatches({
    required _PendingSelfAvatarPublish current,
    required _PendingSelfAvatarPublish expected,
    required String selfJid,
  }) {
    final currentJid = _avatarSafeBareJid(current.jid);
    final expectedJid = _avatarSafeBareJid(expected.jid);
    return current.hash.trim() == expected.hash.trim() &&
        current.mimeType.trim() == expected.mimeType.trim() &&
        current.width == expected.width &&
        current.height == expected.height &&
        current.public == expected.public &&
        currentJid == selfJid &&
        expectedJid == selfJid;
  }

  Future<bool> _clearPendingSelfAvatarIfCurrent(
    _PendingSelfAvatarPublish expected,
  ) async {
    if (!isStateStoreReady) return false;
    final selfJid = _myJid?.toBare().toString();
    if (selfJid == null || selfJid.isEmpty) return false;
    return _runSelfAvatarStateOperation(() async {
      final current = await _readPendingSelfAvatarPublish();
      if (current == null ||
          !_pendingSelfAvatarMatches(
            current: current,
            expected: expected,
            selfJid: selfJid,
          )) {
        return false;
      }
      await _clearPendingSelfAvatarPublish();
      return true;
    });
  }

  Future<bool> _storePendingSelfAvatarFromRemoteIfCurrent({
    required _PendingSelfAvatarPublish expected,
    required String targetJid,
    required Uint8List bytes,
  }) async {
    final path = await _writeAvatarFile(bytes: bytes);
    final stored = await _runSelfAvatarStateOperation(() async {
      final current = await _readPendingSelfAvatarPublish();
      if (current == null ||
          !_pendingSelfAvatarMatches(
            current: current,
            expected: expected,
            selfJid: targetJid,
          )) {
        return false;
      }
      await _storeAvatar(jid: targetJid, path: path, hash: expected.hash);
      await _clearPendingSelfAvatarPublish();
      return true;
    });
    if (stored && !await _avatarPathsMatch(expected.path.trim(), path.trim())) {
      await _deleteAvatarCacheFile(expected.path);
    }
    return stored;
  }

  Future<void> _requireExplicitAvatarRetry(
    _PendingSelfAvatarPublish expected,
    String account,
    int revision,
  ) => _runSelfAvatarStateOperation(() async {
    final current = await _readPendingSelfAvatarPublish();
    if (revision != _selfAvatarEditRevision ||
        current == null ||
        current.retryRequired ||
        !_pendingSelfAvatarMatches(
          current: current,
          expected: expected,
          selfJid: account,
        )) {
      return;
    }
    final json = current.toJson()..[_PendingSelfAvatarPublish._retryKey] = true;
    await _dbOp<XmppStateStore>(
      (store) => store.write(
        key: selfAvatarPendingPublishKey,
        value: jsonEncode(json),
      ),
      awaitDatabase: true,
    );
  });

  Future<bool> _publishPendingSelfAvatarIfAvailable({
    bool verifyRemoteMetadata = true,
    String? explicitSaveHash,
  }) async {
    final editRevision = _selfAvatarEditRevision;
    final pending = await _readPendingSelfAvatarPublish();
    if (pending == null) return false;
    final myBareJid = _myJid?.toBare().toString();
    if (myBareJid == null || myBareJid.isEmpty) return false;
    final targetJid = _avatarSafeBareJid(pending.jid);
    if (targetJid == null || targetJid != myBareJid) {
      return false;
    }
    if (verifyRemoteMetadata) {
      try {
        switch (await _loadMetadata(targetJid)) {
          case _AvatarMetadataLoadFailed():
            await _requireExplicitAvatarRetry(pending, targetJid, editRevision);
            return true;
          case _AvatarMetadataDisabled():
            if (explicitSaveHash != pending.hash) {
              await _clearAvatarForJid(targetJid, expectedPending: pending);
              return true;
            }
          case _AvatarMetadataMissing():
            break;
          case _AvatarMetadataLoaded(:final metadata):
            if (metadata.id == pending.hash) {
              final remoteBytes = await _loadPublishedAvatarDataForHash(
                targetJid,
                pending.hash,
              );
              if (remoteBytes != null) {
                await _storePendingSelfAvatarFromRemoteIfCurrent(
                  expected: pending,
                  targetJid: targetJid,
                  bytes: remoteBytes,
                );
                return true;
              }
            }
        }
      } on TimeoutException {
        await _requireExplicitAvatarRetry(pending, targetJid, editRevision);
        return true;
      } on XmppAvatarException {
        await _requireExplicitAvatarRetry(pending, targetJid, editRevision);
        return true;
      }
    }
    if (pending.retryRequired || editRevision != _selfAvatarEditRevision) {
      return true;
    }
    final bytes = await loadAvatarBytes(pending.path);
    if (bytes == null || bytes.isEmpty) {
      return false;
    }
    final currentPending = await _readPendingSelfAvatarPublish();
    if (currentPending == null) return false;
    if (_pendingSelfAvatarRefreshRequest?.metadata?.isEmpty == true) {
      return true;
    }
    if (!_pendingSelfAvatarUploadMatches(
      current: currentPending,
      expected: pending,
      selfJid: targetJid,
    )) {
      return true;
    }
    final payload = AvatarUploadPayload(
      bytes: bytes,
      mimeType: currentPending.mimeType,
      width: currentPending.width,
      height: currentPending.height,
      hash: currentPending.hash,
      jid: currentPending.jid,
    );
    var publishSucceeded = false;
    emitXmppOperation(_selfAvatarPublishStartEvent);
    try {
      await _publishAvatarRemoteWithFallback(
        payload: payload,
        targetJid: targetJid,
        public: currentPending.public,
      );
      publishSucceeded = true;
    } on Exception catch (error, stackTrace) {
      await _requireExplicitAvatarRetry(pending, targetJid, editRevision);
      _avatarLog.fine('Pending self avatar publish failed.', error, stackTrace);
    } finally {
      emitXmppOperation(
        publishSucceeded
            ? _selfAvatarPublishSuccessEvent
            : _selfAvatarPublishFailureEvent,
      );
    }
    if (publishSucceeded) {
      if (await _clearPendingSelfAvatarIfCurrent(currentPending)) {
        _markPubSubAvatarPreferred(targetJid);
        final vCardManager = _connection.getManager<mox.VCardManager>();
        vCardManager?.setLastHash(targetJid, currentPending.hash);
      }
    }
    return true;
  }

  Future<Uint8List?> _loadPublishedAvatarDataForHash(
    String jid,
    String hash,
  ) async {
    final normalizedHash = hash.trim();
    if (normalizedHash.isEmpty) return null;
    final pubsub = _connection.getManager<mox.PubSubManager>();
    if (pubsub == null) throw XmppAvatarException();
    const avatarDataTag = 'data';
    try {
      final result = await _withAvatarRefreshTimeout(
        pubsub.getItem(
          mox.JID.fromString(jid),
          mox.userAvatarDataXmlns,
          normalizedHash,
        ),
        operationName: 'Avatar data verification',
      );
      if (result.isType<mox.PubSubError>()) {
        final error = result.get<mox.PubSubError>();
        if (error is mox.ItemNotFoundError ||
            error is mox.NoItemReturnedError) {
          return null;
        }
        throw XmppAvatarException(error);
      }
      final payload = result.get<mox.PubSubItem>().payload;
      if (payload == null ||
          payload.tag != avatarDataTag ||
          payload.attributes['xmlns'] != mox.userAvatarDataXmlns) {
        throw XmppAvatarException();
      }
      final encoded = payload.innerText().replaceAll(RegExp(r'\s+'), '');
      if (encoded.isEmpty || encoded.length > _maxAvatarBase64Length) {
        throw XmppAvatarException();
      }
      final bytes = base64Decode(encoded);
      if (bytes.isEmpty || bytes.length > _maxAvatarBytes) {
        throw XmppAvatarException();
      }
      if (!_isSupportedAvatarBytes(bytes)) throw XmppAvatarException();
      if (sha1.convert(bytes).toString() != normalizedHash) {
        throw XmppAvatarException();
      }
      return bytes;
    } on FormatException {
      throw XmppAvatarException();
    }
  }

  Future<Uint8List> _encryptAvatarBytes(List<int> bytes) async {
    final key = avatarEncryptionKey;
    if (key == null) {
      throw XmppAvatarException('Avatar encryption key unavailable');
    }
    final nonce = secureBytes(12);
    final secretBox = await _avatarCipher.encrypt(
      bytes,
      secretKey: key,
      nonce: nonce,
    );
    final macBytes = secretBox.mac.bytes;
    final combinedLength =
        nonce.length + secretBox.cipherText.length + macBytes.length;
    final combined = Uint8List(combinedLength)
      ..setRange(0, nonce.length, nonce)
      ..setRange(
        nonce.length,
        nonce.length + secretBox.cipherText.length,
        secretBox.cipherText,
      )
      ..setRange(combinedLength - macBytes.length, combinedLength, macBytes);
    return combined;
  }

  Future<Uint8List> _decryptAvatarBytes(Uint8List encrypted) async {
    final key = avatarEncryptionKey;
    if (key == null) {
      throw XmppAvatarException('Avatar decryption key unavailable');
    }
    const nonceLength = 12;
    const macLength = 16;
    if (encrypted.length <= nonceLength + macLength) {
      throw XmppAvatarException('Encrypted avatar payload too small');
    }
    final nonce = encrypted.sublist(0, nonceLength);
    final macBytes = encrypted.sublist(encrypted.length - macLength);
    final cipherText = encrypted.sublist(
      nonceLength,
      encrypted.length - macLength,
    );
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final decrypted = await _avatarCipher.decrypt(box, secretKey: key);
    return Uint8List.fromList(decrypted);
  }

  Future<String> _writeAvatarFile({required List<int> bytes}) async {
    final directory = await _activeAvatarCacheDirectory();
    final contentHash = sha256.convert(bytes).toString();
    final filename = '$contentHash.enc';
    final file = File(p.join(directory.path, filename));
    final scope = await _avatarFileScope();
    final reference = scope?.referenceForPath(file.path);
    if (reference == null || (await scope!.resolve(reference)).path == null) {
      throw XmppAvatarException('Avatar storage scope unavailable');
    }

    return _runAvatarFileOperation(file.path, () async {
      final encrypted = await _encryptAvatarBytes(bytes);
      final tempFile = File(
        '${file.path}.${DateTime.timestamp().microsecondsSinceEpoch}.tmp',
      );
      try {
        await tempFile.writeAsBytes(encrypted, flush: true);
        if (await file.exists()) {
          await file.delete();
        }
        await tempFile.rename(file.path);
      } on Exception {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } on Exception {
          // Ignore cleanup failures before surfacing the original error.
        }
        rethrow;
      }

      final rawBytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
      _cacheAvatarBytes(file.path, rawBytes);
      _cacheAvatarBytes(reference.storageValue, rawBytes);
      return reference.storageValue;
    });
  }

  Future<void> _migrateLegacyAvatarPath({
    required String oldPath,
    required Uint8List bytes,
  }) async {
    final newPath = await _writeAvatarFile(bytes: bytes);
    if (newPath.trim() == oldPath.trim()) return;
    try {
      await _dbOp<XmppDatabase>(
        (db) => db.replaceAvatarReferencesForPath(
          oldPath: oldPath,
          newPath: newPath,
        ),
        awaitDatabase: true,
      );
    } on XmppAbortedException {
      return;
    }
    await _replaceSelfAvatarReferenceIfPathMatches(
      oldPath: oldPath,
      newPath: newPath,
    );
    await _replacePendingSelfAvatarPathIfMatches(
      oldPath: oldPath,
      newPath: newPath,
    );
    _evictCachedAvatarBytes(oldPath);
  }

  Future<void> _replaceSelfAvatarReferenceIfPathMatches({
    required String oldPath,
    required String newPath,
  }) async {
    if (!isStateStoreReady) return;

    await _runSelfAvatarStateOperation(() async {
      Avatar? stored;
      try {
        stored = await _dbOpReturning<XmppStateStore, Avatar?>(
          (ss) => _readStoredSelfAvatar(ss),
        );
      } on XmppAbortedException {
        return;
      }
      final current = stored;
      if (current == null ||
          !await _avatarPathsMatch(current.path.trim(), oldPath.trim())) {
        return;
      }

      final updated = Avatar(path: newPath, hash: current.hash);
      try {
        await _persistStoredSelfAvatar(updated);
      } on XmppAbortedException {
        return;
      }

      if (_cachedSelfAvatar != null &&
          await _avatarPathsMatch(
            _cachedSelfAvatar!.path.trim(),
            oldPath.trim(),
          )) {
        _setCachedSelfAvatar(updated);
      }
    });
  }

  Future<void> _replacePendingSelfAvatarPathIfMatches({
    required String oldPath,
    required String newPath,
  }) async {
    if (!isStateStoreReady) return;
    await _runSelfAvatarStateOperation(() async {
      final pending = await _readPendingSelfAvatarPublish();
      if (pending == null ||
          !await _avatarPathsMatch(pending.path.trim(), oldPath.trim())) {
        return;
      }
      await _dbOp<XmppStateStore>(
        (ss) async => ss.write(
          key: selfAvatarPendingPublishKey,
          value: jsonEncode(
            _PendingSelfAvatarPublish(
              path: await _storedAvatarValue(newPath),
              hash: pending.hash,
              mimeType: pending.mimeType,
              width: pending.width,
              height: pending.height,
              public: pending.public,
              retryRequired: pending.retryRequired,
              jid: pending.jid,
            ).toJson(),
          ),
        ),
        awaitDatabase: true,
      );
    });
  }

  Future<Directory> _activeAvatarCacheDirectory() async {
    final root = await _avatarCacheDirectory();
    final accountScope = _avatarCacheAccountScope;
    final keyScope = _avatarCacheKeyScope;
    if (accountScope == null || keyScope == null) {
      throw XmppAvatarException('Avatar cache scope unavailable');
    }
    final directory = Directory(
      p.join(root.path, _avatarScopedCacheDirectory, accountScope, keyScope),
    );
    final scope = await _avatarFileScope();
    final reference = scope?.referenceForPath(
      p.join(directory.path, 'avatar.enc'),
    );
    if (reference == null || (await scope!.resolve(reference)).path == null) {
      throw XmppAvatarException('Avatar storage scope unavailable');
    }
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<Directory> _avatarCacheDirectory() async {
    final cached = _avatarDirectory;
    if (cached != null && await cached.exists()) {
      return cached;
    }
    final supportDir = await getApplicationSupportDirectory();
    final directory = Directory(p.join(supportDir.path, 'avatars'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    _avatarDirectory = directory;
    return directory;
  }

  Future<_AvatarCachePathKind> _avatarCachePathKind(String path) async {
    final normalizedPath = p.normalize(path.trim());
    if (normalizedPath.isEmpty || !p.isAbsolute(normalizedPath)) {
      return _AvatarCachePathKind.outsideRoot;
    }
    final root = await _avatarCacheDirectory();
    if (!_isSafeAvatarCachePath(
      cacheDirectory: root,
      filePath: normalizedPath,
    )) {
      return _AvatarCachePathKind.outsideRoot;
    }

    final activeAccountScope = _avatarCacheAccountScope;
    final activeKeyScope = _avatarCacheKeyScope;
    final relative = p.relative(normalizedPath, from: p.normalize(root.path));
    final segments = p.split(relative);
    if (segments.length == 1) {
      return _AvatarCachePathKind.legacyRoot;
    }
    if (segments.length == 4 &&
        segments[0] == _avatarScopedCacheDirectory &&
        segments[1] == activeAccountScope &&
        segments[2] == activeKeyScope &&
        segments[3].trim().isNotEmpty) {
      return _AvatarCachePathKind.activeScope;
    }
    return _AvatarCachePathKind.otherScope;
  }

  String? _resolveAvatarCacheAccountScope() {
    final prefix = activeDatabasePrefix?.trim();
    if (prefix != null && prefix.isNotEmpty) {
      return AppOwnedFileScope.avatarAccountScope(prefix);
    }
    return null;
  }

  String _avatarCacheScopeSegment(List<int> bytes) => sha256
      .convert(bytes)
      .toString()
      .substring(0, _avatarCacheScopeSegmentLength);

  bool _isSafeAvatarCachePath({
    required Directory cacheDirectory,
    required String filePath,
  }) {
    final normalizedFile = p.normalize(filePath.trim());
    if (normalizedFile.isEmpty) return false;
    if (!p.isAbsolute(normalizedFile)) return false;
    final normalizedRoot = p.normalize(cacheDirectory.path);
    return p.isWithin(normalizedRoot, normalizedFile);
  }

  void _markPubSubAvatarPreferred(String bareJid) {
    final normalized = bareJid.trim();
    if (normalized.isEmpty) return;
    _pubSubAvatarJids.add(normalized);
  }

  void _unmarkPubSubAvatarPreferred(String bareJid) {
    final normalized = bareJid.trim();
    if (normalized.isEmpty) return;
    _pubSubAvatarJids.remove(normalized);
  }

  bool _isPubSubAvatarPreferred(String bareJid) {
    final normalized = bareJid.trim();
    if (normalized.isEmpty) return false;
    return _pubSubAvatarJids.contains(normalized);
  }

  String? _avatarSafeBareJid(String? jid) {
    if (jid == null || jid.isEmpty) return null;
    try {
      return mox.JID.fromString(jid).toBare().toString();
    } on Exception {
      return null;
    }
  }

  Future<bool> _hasCachedAvatarFile(String? path) async {
    final normalized = path?.trim();
    if (normalized == null || normalized.isEmpty) return false;
    final filePath = await _resolveAvatarFilePath(normalized);
    if (filePath == null) return false;
    final cacheDirectory = await _avatarCacheDirectory();
    if (!_isSafeAvatarCachePath(
      cacheDirectory: cacheDirectory,
      filePath: filePath,
    )) {
      return false;
    }
    if (!await File(filePath).exists()) return false;
    final bytes = await loadAvatarBytes(normalized);
    if (bytes == null || bytes.isEmpty) return false;
    return switch (await inspectImageBytes(bytes, avatarDecodeLimits)) {
      ImageDecodeResult.valid || ImageDecodeResult.exceedsLimits => true,
      ImageDecodeResult.invalid => false,
    };
  }
}
