// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';

const String deltaDomain = 'delta.chat';
const String deltaUserDomain = 'user.delta.chat';
const String deltaSelfLocalPart = 'dc-self';
const String deltaAnonLocalPart = 'dc-anon';

const String deltaSelfJid = '$deltaSelfLocalPart@$deltaDomain';
const String deltaSelfUserJid = '$deltaSelfLocalPart@$deltaUserDomain';
const String deltaAnonJid = '$deltaAnonLocalPart@$deltaDomain';
const String deltaAnonUserJid = '$deltaAnonLocalPart@$deltaUserDomain';

const List<String> deltaPlaceholderJids = <String>[
  deltaSelfJid,
  deltaSelfUserJid,
  deltaAnonJid,
  deltaAnonUserJid,
];

extension DeltaJidExtensions on String {
  String get normalizedDeltaJid => normalizedAddressValueOrEmpty(this);

  bool get isDeltaPlaceholderJid =>
      deltaPlaceholderJids.contains(normalizedDeltaJid);
}

extension DeltaJidIdentityExtensions on String {
  String resolveDeltaPlaceholderForAccount({required String accountJid}) {
    final normalized = normalizeAddress(this);
    if (normalized == null) {
      throw const FormatException('The Delta identity is empty.');
    }
    if (!normalized.isDeltaPlaceholderJid) {
      return normalized;
    }
    final normalizedAccountJid = validatedEmailAddress(
      accountJid,
    )?.toLowerCase();
    if (normalizedAccountJid == null ||
        normalizedAccountJid.isDeltaPlaceholderJid) {
      throw const FormatException(
        'A Delta self placeholder requires a valid owning account JID.',
      );
    }
    return normalizedAccountJid;
  }
}
