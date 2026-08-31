// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:uuid/uuid.dart';

String deviceLocalDeltaMessageKey({
  required int accountId,
  required int chatId,
  required int messageId,
}) {
  if (accountId <= 0 || chatId <= 0 || messageId <= 0) {
    throw ArgumentError(
      'A complete positive Delta message locator is required.',
    );
  }
  return 'dc-local-msg-$accountId-$chatId-$messageId';
}

String deviceLocalDeltaFileMetadataId({
  required int accountId,
  required int messageId,
}) {
  if (accountId <= 0 || messageId <= 0) {
    throw ArgumentError(
      'A complete positive Delta attachment locator is required.',
    );
  }
  return 'dc-file-$accountId-$messageId';
}

String deviceLocalPendingDeltaMessageKey({
  required int accountId,
  required int chatId,
}) {
  if (accountId <= 0 || chatId <= 0) {
    throw ArgumentError(
      'A positive Delta account and chat locator is required.',
    );
  }
  return 'dc-pending-$accountId-$chatId-${const Uuid().v4()}';
}

String deviceLocalDeltaLinkMediaMetadataId({
  required int accountId,
  required int messageId,
}) {
  if (accountId <= 0 || messageId <= 0) {
    throw ArgumentError(
      'A complete positive Delta link-media locator is required.',
    );
  }
  return 'link-media-email-msg-$accountId-$messageId';
}

bool isDeviceLocalDeltaMessageKey(String localMessageKey) {
  return localMessageKey.startsWith('dc-msg-') ||
      localMessageKey.startsWith('dc-local-msg-') ||
      localMessageKey.startsWith('dc-pending-');
}

int? deltaMsgIdFromDeviceLocalStanzaId(String localMessageKey) {
  final normalized = localMessageKey.trim().toLowerCase();
  const legacyPrefix = 'dc-msg-';
  if (normalized.startsWith(legacyPrefix)) {
    return _positiveIntOrNull(normalized.substring(legacyPrefix.length));
  }
  const scopedPrefix = 'dc-local-msg-';
  if (!normalized.startsWith(scopedPrefix)) {
    return null;
  }
  final parts = normalized.substring(scopedPrefix.length).split('-');
  if (parts.length != 3 ||
      _positiveIntOrNull(parts[0]) == null ||
      _positiveIntOrNull(parts[1]) == null) {
    return null;
  }
  return _positiveIntOrNull(parts[2]);
}

int? _positiveIntOrNull(String value) {
  final parsed = int.tryParse(value);
  if (parsed == null || parsed <= 0) {
    return null;
  }
  return parsed;
}
