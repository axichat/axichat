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

bool isDeviceLocalDeltaMessageKey(String localMessageKey) {
  return localMessageKey.startsWith('dc-msg-') ||
      localMessageKey.startsWith('dc-local-msg-') ||
      localMessageKey.startsWith('dc-pending-');
}
