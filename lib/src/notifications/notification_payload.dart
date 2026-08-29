// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';

const String _notificationPayloadPrefix = 'axichat-chat-v1:';
const String _emailInboxPayload = 'axichat-email-v1:inbox';

class NotificationPayloadCodec {
  const NotificationPayloadCodec();

  static const int _payloadMaxLength = 256;

  String get emailInboxPayload => _emailInboxPayload;

  String? encodeChatId(String chatId) {
    final normalized = chatId.trim();
    if (normalized.isEmpty) {
      return null;
    }
    return '$_notificationPayloadPrefix${_hashChatId(normalized)}';
  }

  bool isEncodedPayload(String payload) {
    final normalized = payload.trim();
    if (normalized.isEmpty || normalized.length > _payloadMaxLength) {
      return false;
    }
    return normalized.startsWith(_notificationPayloadPrefix);
  }

  bool isPayloadLengthValid(String payload) {
    final normalized = payload.trim();
    return normalized.isNotEmpty && normalized.length <= _payloadMaxLength;
  }

  bool isEmailInboxPayload(String payload) =>
      payload.trim() == _emailInboxPayload;

  String? resolveChatId({
    required String payload,
    required Iterable<String> chatIds,
  }) {
    final normalized = payload.trim();
    if (normalized.isEmpty) {
      return null;
    }
    if (normalized.length > _payloadMaxLength) {
      return null;
    }
    if (!normalized.startsWith(_notificationPayloadPrefix)) {
      return _matchChatId(normalized, chatIds);
    }
    final token = normalized.substring(_notificationPayloadPrefix.length);
    if (token.isEmpty) {
      return null;
    }
    for (final chatId in chatIds) {
      final candidate = chatId.trim();
      if (candidate.isEmpty) {
        continue;
      }
      if (_hashChatId(candidate) == token) {
        return candidate;
      }
    }
    return null;
  }

  String? _matchChatId(String payload, Iterable<String> chatIds) {
    final normalized = payload.trim();
    if (normalized.isEmpty) {
      return null;
    }
    final normalizedLower = normalized.toLowerCase();
    for (final chatId in chatIds) {
      final candidate = chatId.trim();
      if (candidate.isEmpty) {
        continue;
      }
      if (candidate == normalized) {
        return candidate;
      }
      if (candidate.toLowerCase() == normalizedLower) {
        return candidate;
      }
    }
    return null;
  }

  String _hashChatId(String chatId) {
    final digest = sha256.convert(utf8.encode(chatId));
    return base64Url.encode(digest.bytes);
  }
}
