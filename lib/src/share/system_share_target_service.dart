// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_file_reference.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

@immutable
final class SystemShareTarget {
  const SystemShareTarget({
    required this.jid,
    required this.label,
    required this.avatarPath,
    required this.rank,
  });

  final String jid;
  final String label;
  final String? avatarPath;
  final int rank;

  Map<String, Object?> toChannelValue({Uint8List? avatarBytes}) {
    return <String, Object?>{
      'jid': jid,
      'label': label,
      'avatarPath': avatarPath == null
          ? null
          : AppOwnedFileReference.decode(avatarPath!).legacyPath,
      'avatarBytes': avatarBytes,
      'rank': rank,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is SystemShareTarget &&
        jid == other.jid &&
        label == other.label &&
        avatarPath == other.avatarPath &&
        rank == other.rank;
  }

  @override
  int get hashCode => Object.hash(jid, label, avatarPath, rank);
}

class SystemShareTargetService {
  SystemShareTargetService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'im.axi.axichat/share_targets';
  static const int _fallbackMaxShareTargetCount = 4;
  static final Logger _logger = Logger('SystemShareTargetService');

  final MethodChannel _channel;
  final Queue<_SystemShareTargetSyncRequest> _pendingRequests =
      Queue<_SystemShareTargetSyncRequest>();
  Future<void>? _syncOperation;
  List<Map<String, Object?>>? _lastPublishedTargets;

  Future<int> getMaxShareTargetCount() async {
    if (!_isAndroid) {
      return 0;
    }
    try {
      final count = await _channel.invokeMethod<int>('getMaxShareTargetCount');
      if (count == null || count <= 0) {
        return _fallbackMaxShareTargetCount;
      }
      return count;
    } on MissingPluginException {
      return 0;
    } on PlatformException catch (error, stackTrace) {
      _logger.fine(
        'Failed to read Android share target limit.',
        error,
        stackTrace,
      );
      return _fallbackMaxShareTargetCount;
    }
  }

  Future<void> publishTargets({
    required List<Chat> chats,
    required bool smtpEnabled,
    String? selfTitle,
    Future<Uint8List?> Function(String path)? loadAvatarBytes,
    bool force = false,
  }) async {
    if (_isAndroid &&
        !chats.any((chat) => isEligibleChat(chat, smtpEnabled: smtpEnabled))) {
      await _queueClear(force: force);
      return;
    }
    final shouldForce =
        force ||
        _pendingRequests.whereType<_PublishSystemShareTargets>().any(
          (request) => request.force,
        );
    _pendingRequests.removeWhere(
      (request) => request is _PublishSystemShareTargets,
    );
    _pendingRequests.add(
      _PublishSystemShareTargets(
        chats: List<Chat>.unmodifiable(chats),
        selfTitle: selfTitle ?? ChatLabelExtension.defaultSelfTitle,
        smtpEnabled: smtpEnabled,
        loadAvatarBytes: loadAvatarBytes,
        force: shouldForce,
      ),
    );
    await _ensureSyncOperation();
  }

  Future<void> clearShareTargets() => _queueClear(force: false);

  Future<void> _queueClear({required bool force}) async {
    final result = _submitClear(force: force);
    _pendingRequests
      ..clear()
      ..add(_ClearSystemShareTargets(result));
    await _ensureSyncOperation();
  }

  Future<void> _ensureSyncOperation() {
    final operation = _syncOperation;
    if (operation != null) {
      return operation;
    }
    final nextOperation = _drainSyncRequests();
    _syncOperation = nextOperation.whenComplete(() {
      _syncOperation = null;
      if (_pendingRequests.isNotEmpty) {
        unawaited(_ensureSyncOperation());
      }
    });
    return _syncOperation!;
  }

  Future<void> _drainSyncRequests() async {
    while (_pendingRequests.isNotEmpty) {
      final request = _pendingRequests.removeFirst();
      switch (request) {
        case _PublishSystemShareTargets():
          await _applyPublishRequest(request);
        case _ClearSystemShareTargets(:final result):
          if (await result) {
            _lastPublishedTargets = const [];
          } else {
            _lastPublishedTargets = null;
            _dropRequestsUntilNextClear();
            if (_pendingRequests.isEmpty) {
              return;
            }
          }
      }
    }
  }

  void _dropRequestsUntilNextClear() {
    while (_pendingRequests.isNotEmpty &&
        _pendingRequests.first is! _ClearSystemShareTargets) {
      _pendingRequests.removeFirst();
    }
  }

  Future<void> _applyPublishRequest(_PublishSystemShareTargets request) async {
    if (!_isAndroid) {
      _lastPublishedTargets = null;
      return;
    }
    final maxCount = await getMaxShareTargetCount();
    if (_pendingRequests.isNotEmpty) {
      _carryForceToPendingPublish(request);
      return;
    }
    final targets = deriveTargets(
      chats: request.chats,
      selfTitle: request.selfTitle,
      smtpEnabled: request.smtpEnabled,
      maxCount: maxCount,
    );
    if (targets.isEmpty) {
      if (!request.force && _lastPublishedTargets?.isEmpty == true) {
        return;
      }
      _lastPublishedTargets = null;
      if (await _invokeClearShareTargets()) {
        _lastPublishedTargets = const [];
      }
      return;
    }

    final channelTargets = await channelValuesForTargets(
      targets,
      loadAvatarBytes: request.loadAvatarBytes,
    );
    if (_pendingRequests.isNotEmpty) {
      _carryForceToPendingPublish(request);
      return;
    }
    if (!request.force && _matchesPublishedTargets(channelTargets)) {
      return;
    }
    final snapshot = [
      for (final target in channelTargets)
        <String, Object?>{
          for (final MapEntry(:key, :value) in target.entries)
            key: value is Uint8List ? Uint8List.fromList(value) : value,
        },
    ];
    _lastPublishedTargets = null;
    if (await _invokeSetShareTargets(channelTargets)) {
      _lastPublishedTargets = snapshot;
    }
  }

  bool _matchesPublishedTargets(List<Map<String, Object?>> targets) {
    final published = _lastPublishedTargets;
    if (published == null || published.length != targets.length) {
      return false;
    }
    for (var i = 0; i < targets.length; i++) {
      final previous = published[i];
      for (final MapEntry(:key, :value) in targets[i].entries) {
        final oldValue = previous[key];
        if (value is Uint8List) {
          if (oldValue is! Uint8List || !listEquals(value, oldValue)) {
            return false;
          }
        } else if (value != oldValue) {
          return false;
        }
      }
    }
    return true;
  }

  void _carryForceToPendingPublish(_PublishSystemShareTargets request) {
    if (!request.force) {
      return;
    }
    _PublishSystemShareTargets? pendingPublish;
    for (final pendingRequest in _pendingRequests) {
      if (pendingRequest is _ClearSystemShareTargets) {
        return;
      }
      if (pendingRequest is _PublishSystemShareTargets) {
        pendingPublish = pendingRequest;
      }
    }
    if (pendingPublish == null || pendingPublish.force) {
      return;
    }
    _pendingRequests
      ..remove(pendingPublish)
      ..add(pendingPublish.forced());
  }

  Future<bool> _submitClear({required bool force}) async {
    if (!_isAndroid || (!force && _lastPublishedTargets?.isEmpty == true)) {
      return true;
    }
    _lastPublishedTargets = null;
    return _invokeClearShareTargets();
  }

  Future<bool> _invokeSetShareTargets(
    List<Map<String, Object?>> channelTargets,
  ) async {
    try {
      await _channel.invokeMethod<void>('setShareTargets', channelTargets);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error, stackTrace) {
      _logger.warning(
        'Failed to publish Android share targets.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  static Future<List<Map<String, Object?>>> channelValuesForTargets(
    List<SystemShareTarget> targets, {
    Future<Uint8List?> Function(String path)? loadAvatarBytes,
  }) async {
    final values = <Map<String, Object?>>[];
    final avatarLoadsByPath = <String, Future<Uint8List?>>{};
    for (final target in targets) {
      final avatarPath = target.avatarPath;
      final normalizedPath = avatarPath?.trim();
      final avatarBytes =
          normalizedPath == null ||
              normalizedPath.isEmpty ||
              loadAvatarBytes == null
          ? null
          : await avatarLoadsByPath.putIfAbsent(normalizedPath, () async {
              try {
                return await loadAvatarBytes(normalizedPath);
              } on Exception catch (error, stackTrace) {
                _logger.fine(
                  'Failed to hydrate share target avatar.',
                  error,
                  stackTrace,
                );
                return null;
              }
            });
      values.add(target.toChannelValue(avatarBytes: avatarBytes));
    }
    return List<Map<String, Object?>>.unmodifiable(values);
  }

  Future<bool> _invokeClearShareTargets() async {
    try {
      await _channel.invokeMethod<void>('clearShareTargets');
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error, stackTrace) {
      _logger.warning(
        'Failed to clear Android share targets.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  static List<SystemShareTarget> deriveTargets({
    required List<Chat> chats,
    required bool smtpEnabled,
    required int maxCount,
    String? selfTitle,
  }) {
    if (maxCount <= 0) {
      return const <SystemShareTarget>[];
    }
    final ranked =
        chats
            .where((chat) => isEligibleChat(chat, smtpEnabled: smtpEnabled))
            .toList(growable: false)
          ..sort(compareChatsByMessageActivity);
    return ranked
        .take(maxCount)
        .indexed
        .map((entry) {
          final chat = entry.$2;
          return SystemShareTarget(
            jid: chat.chatId,
            label: _targetLabelFor(
              chat,
              selfTitle ?? ChatLabelExtension.defaultSelfTitle,
            ),
            avatarPath: _targetAvatarPathFor(chat),
            rank: entry.$1,
          );
        })
        .toList(growable: false);
  }

  static String? resolveConversationTargetJid({
    required String? conversationIdentifier,
    required List<Chat> chats,
    required bool smtpEnabled,
  }) {
    final chatId = conversationIdentifier?.trim();
    if (chatId == null || chatId.isEmpty) {
      return null;
    }
    for (final chat in chats) {
      if (chat.chatId == chatId &&
          isEligibleChat(chat, smtpEnabled: smtpEnabled)) {
        return chat.chatId;
      }
    }
    return null;
  }

  static bool isEligibleChat(Chat chat, {required bool smtpEnabled}) {
    if (chat.isDetachedArchive ||
        chat.provisional ||
        chat.hidden ||
        chat.archived ||
        chat.spam ||
        chat.isAxichatWelcomeThread ||
        chat.type == ChatType.note) {
      return false;
    }
    if (chat.defaultTransport.isEmail) {
      return smtpEnabled &&
          validatedEmailAddress(chat.accountJid) != null &&
          validatedEmailAddress(chat.peerJid) != null;
    }
    final peer = parseJid(chat.peerJid);
    if (!chat.defaultTransport.isXmpp ||
        validatedAccountAddress(chat.accountJid) == null ||
        peer == null) {
      return false;
    }
    try {
      xmppDomainToAscii(peer.domain);
    } on FormatException {
      return false;
    }
    return true;
  }

  @visibleForTesting
  static String stableFingerprint(List<SystemShareTarget> targets) {
    return stableChannelFingerprint(
      targets.map((target) => target.toChannelValue()).toList(growable: false),
    );
  }

  @visibleForTesting
  static String stableChannelFingerprint(List<Map<String, Object?>> targets) {
    return jsonEncode(targets);
  }

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String _targetLabelFor(Chat chat, String selfTitle) {
    final label = chat.displayNameWithSelfTitle(selfTitle).trim();
    if (label.isNotEmpty) {
      return '$label · ${chat.accountJid}';
    }
    return '${chat.peerJid} · ${chat.accountJid}';
  }

  static String? _targetAvatarPathFor(Chat chat) {
    final contactAvatarPath = chat.contactAvatarPath?.trim();
    if (contactAvatarPath != null && contactAvatarPath.isNotEmpty) {
      return contactAvatarPath;
    }
    final avatarPath = chat.avatarPath?.trim();
    if (avatarPath != null && avatarPath.isNotEmpty) {
      return avatarPath;
    }
    return null;
  }
}

sealed class _SystemShareTargetSyncRequest {
  const _SystemShareTargetSyncRequest();
}

final class _PublishSystemShareTargets extends _SystemShareTargetSyncRequest {
  const _PublishSystemShareTargets({
    required this.chats,
    required this.selfTitle,
    required this.smtpEnabled,
    required this.loadAvatarBytes,
    required this.force,
  });

  final List<Chat> chats;
  final String selfTitle;
  final bool smtpEnabled;
  final Future<Uint8List?> Function(String path)? loadAvatarBytes;
  final bool force;

  _PublishSystemShareTargets forced() => _PublishSystemShareTargets(
    chats: chats,
    selfTitle: selfTitle,
    smtpEnabled: smtpEnabled,
    loadAvatarBytes: loadAvatarBytes,
    force: true,
  );
}

final class _ClearSystemShareTargets extends _SystemShareTargetSyncRequest {
  const _ClearSystemShareTargets(this.result);

  final Future<bool> result;
}
