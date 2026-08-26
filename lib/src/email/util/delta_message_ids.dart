// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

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

bool isDeviceLocalDeltaStanzaId(String stanzaId) {
  return stanzaId.startsWith('dc-msg-') ||
      stanzaId.startsWith('dc-local-msg-') ||
      stanzaId.startsWith('dc-pending-');
}

int? deltaMsgIdFromDeviceLocalStanzaId(String stanzaId) {
  final normalized = stanzaId.trim().toLowerCase();
  if (normalized.startsWith('dc-msg-')) {
    return _parsePositiveInt(normalized.substring('dc-msg-'.length));
  }
  if (!normalized.startsWith('dc-local-msg-')) {
    return null;
  }
  final parts = normalized.substring('dc-local-msg-'.length).split('-');
  if (parts.length != 3) {
    return null;
  }
  if (int.tryParse(parts[0]) == null || int.tryParse(parts[1]) == null) {
    return null;
  }
  return _parsePositiveInt(parts[2]);
}

int? _parsePositiveInt(String value) {
  final parsed = int.tryParse(value);
  if (parsed == null || parsed <= 0) {
    return null;
  }
  return parsed;
}
