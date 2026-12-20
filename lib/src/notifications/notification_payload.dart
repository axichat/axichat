// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:crypto/crypto.dart';

final class NotificationPayloadCodec {
  const NotificationPayloadCodec._(this.token);

  final String token;

  static String _digest(String value) =>
      base64Url.encode(sha256.convert(utf8.encode(value)).bytes);

  static String? accountToken(String? principalJid) {
    final account = validatedAccountAddress(principalJid)?.toLowerCase();
    return account == null ? null : _digest(account);
  }

  static NotificationPayloadCodec? forAccount(String? principalJid) {
    final token = accountToken(principalJid);
    return token == null ? null : NotificationPayloadCodec._(token);
  }

  String get messageGroup => 'axichat-messages:$token';
  String get emailInboxPayload => 'axichat-email-v2:$token:inbox';
  String get _chatPrefix => 'axichat-chat-v2:$token:';
  String get _peerPrefix => 'axichat-peer-v2:$token:';

  String? encodeChatId(String chatId) {
    if (chatId.isEmpty || chatId.trim() != chatId) return null;
    return '$_chatPrefix${_digest(chatId)}';
  }

  String? principalPeerPayload(String? peerJid) {
    final peer = validatedBareAddress(peerJid)?.toLowerCase();
    return peer == null ? null : '$_peerPrefix${_digest(peer)}';
  }

  bool isChatPayload(String payload) =>
      payload.length == _chatPrefix.length + token.length &&
      (payload.startsWith(_chatPrefix) || payload.startsWith(_peerPrefix));

  bool owns(String? payload) =>
      payload != null &&
      (payload == emailInboxPayload || isChatPayload(payload));
}
