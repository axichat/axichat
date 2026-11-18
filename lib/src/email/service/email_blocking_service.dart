// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';

final class DeltaChatBlockCallback {
  const DeltaChatBlockCallback(this._callback);

  final Future<bool> Function(String address) _callback;

  Future<bool> call(String address) => _callback(address);
}

class EmailBlockingService {
  EmailBlockingService({
    required Future<XmppDatabase> Function() databaseBuilder,
    DeltaChatBlockCallback? onBlock,
    DeltaChatBlockCallback? onUnblock,
  }) : _databaseBuilder = databaseBuilder,
       _onBlock = onBlock,
       _onUnblock = onUnblock;

  final Future<XmppDatabase> Function() _databaseBuilder;
  final DeltaChatBlockCallback? _onBlock;
  final DeltaChatBlockCallback? _onUnblock;

  Future<XmppDatabase> get _db async => _databaseBuilder();

  Stream<List<EmailBlocklistEntry>> blocklistStream() async* {
    final db = await _db;
    yield* db.watchEmailBlocklist();
  }

  Future<void> block(String address, {required String mailbox}) async {
    final rule = EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) {
      throw const FormatException('Invalid email block identity.');
    }
    final normalized = rule.id;
    final db = await _db;
    await db.addEmailBlock(normalized);
    await _onBlock?.call(normalized);
  }

  Future<void> unblock(String address, {required String mailbox}) async {
    final rule = EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) {
      throw const FormatException('Invalid email block identity.');
    }
    final normalized = rule.id;
    final db = await _db;
    await db.removeEmailBlock(normalized);
    await _onUnblock?.call(normalized);
  }

  Future<bool> isBlocked(String address, {required String mailbox}) async {
    final rule = EmailBlockRule.forMailbox(mailbox, address);
    if (rule == null) {
      throw const FormatException('Invalid email block identity.');
    }
    final normalized = rule.id;
    final db = await _db;
    return await db.isEmailAddressBlocked(normalized) ||
        await db.isEmailAddressBlocked(rule.sender);
  }

  Future<bool> isChatBlocked(String chatId) async {
    final db = await _db;
    return db.isEmailChatBlocked(chatId);
  }
}
