// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/message_content_limits.dart';

final class EmailBlockRule {
  const EmailBlockRule._(this.sender, this.mailbox);

  final String sender;
  final String? mailbox;

  static EmailBlockRule? forMailbox(String? mailbox, String? sender) {
    final owner = validatedMailbox(mailbox);
    final peer = normalizedAddressValue(validatedEmailAddress(sender));
    if (owner == null ||
        peer == null ||
        !peer.isValidEmailAddress ||
        !isWithinUtf8ByteLimit(peer, maxBytes: syncAddressMaxBytes)) {
      return null;
    }
    return EmailBlockRule._(peer, owner);
  }

  static String? validatedMailbox(String? value) {
    final address = normalizedAddressValue(validatedEmailAddress(value));
    if (address == null ||
        !address.isValidEmailAddress ||
        !isWithinUtf8ByteLimit(address, maxBytes: syncAddressMaxBytes)) {
      return null;
    }
    return address;
  }

  static const mailboxPrefix = 'mailbox ';

  static EmailBlockRule? fromId(String id) {
    if (!id.startsWith(mailboxPrefix)) {
      final sender = normalizedAddressValue(id);
      return sender == null ? null : EmailBlockRule._(sender, null);
    }
    final parts = id.substring(mailboxPrefix.length).split(' ');
    if (parts.length != 2) return null;
    final rule = forMailbox(parts.first, parts.last);
    return rule?.id == id ? rule : null;
  }

  String get id {
    final owner = mailbox;
    return owner == null ? sender : '$mailboxPrefix$owner $sender';
  }
}

const String syncLegacySourceId = 'legacy';
const int syncAddressMaxBytes = 512;
const int syncSourceIdMaxBytes = 64;

enum SyncOrigin {
  local,
  remote;

  bool get isLocal => this == SyncOrigin.local;

  bool get isRemote => this == SyncOrigin.remote;
}

class AddressBlockSyncUpdate {
  const AddressBlockSyncUpdate({
    required this.address,
    required this.blocked,
    required this.updatedAt,
    required this.sourceId,
    required this.origin,
  });

  final String address;
  final bool blocked;
  final DateTime updatedAt;
  final String sourceId;
  final SyncOrigin origin;
}

typedef EmailBlocklistSyncUpdate = AddressBlockSyncUpdate;
