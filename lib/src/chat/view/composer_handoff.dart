// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/storage/models.dart';

enum ComposerHandoffAction { compose, reply, replyAll, forward }

final class ComposerHandoff {
  ComposerHandoff({
    required this.chatId,
    required this.body,
    required Iterable<Attachment> attachments,
    this.quotedMessage,
    this.subject,
    this.action = ComposerHandoffAction.compose,
  }) : attachments = List<Attachment>.unmodifiable(attachments);

  final String chatId;
  final String body;
  final String? subject;
  final List<Attachment> attachments;
  final Message? quotedMessage;
  final ComposerHandoffAction action;
}

final class ComposerHandoffQueue {
  final StreamController<ComposerHandoff> _controller =
      StreamController<ComposerHandoff>.broadcast(sync: true);
  final Map<String, List<ComposerHandoff>> _pendingByChatId =
      <String, List<ComposerHandoff>>{};

  Stream<ComposerHandoff> get stream => _controller.stream;

  ComposerHandoff enqueue({
    required String chatId,
    required String body,
    required Iterable<Attachment> attachments,
    Message? quotedMessage,
    String? subject,
    ComposerHandoffAction action = ComposerHandoffAction.compose,
  }) {
    final normalizedChatId = chatId.trim();
    if (normalizedChatId.isEmpty) {
      throw ArgumentError.value(chatId, 'chatId', 'Chat ID must not be empty.');
    }
    final handoff = ComposerHandoff(
      chatId: normalizedChatId,
      body: body,
      subject: subject,
      attachments: attachments,
      quotedMessage: quotedMessage,
      action: action,
    );
    (_pendingByChatId[normalizedChatId] ??= <ComposerHandoff>[]).add(handoff);
    _controller.add(handoff);
    return handoff;
  }

  List<ComposerHandoff> pendingFor(String chatId) {
    final pending = _pendingByChatId[chatId.trim()];
    if (pending == null || pending.isEmpty) {
      return const <ComposerHandoff>[];
    }
    return List<ComposerHandoff>.unmodifiable(pending);
  }

  bool take(ComposerHandoff handoff) {
    final pending = _pendingByChatId[handoff.chatId];
    if (pending == null || pending.isEmpty) {
      return false;
    }
    final index = pending.indexWhere(
      (candidate) => identical(candidate, handoff),
    );
    if (index == -1) {
      return false;
    }
    pending.removeAt(index);
    if (pending.isEmpty) {
      _pendingByChatId.remove(handoff.chatId);
    }
    return true;
  }

  void clear() => _pendingByChatId.clear();

  void dispose() {
    clear();
    unawaited(_controller.close());
  }
}
