// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/chats/utils/export_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:intl/intl.dart' as intl;
import 'package:uuid/uuid.dart';

import 'package:axichat/src/storage/models.dart';

class ChatExportResult {
  const ChatExportResult._({
    this.file,
    this.chatCount = 0,
    this.messageCount = 0,
  });

  const ChatExportResult.empty() : this._();

  final File? file;
  final int chatCount;
  final int messageCount;

  bool get hasContent => file != null && messageCount > 0;
}

class ChatHistoryExporter {
  const ChatHistoryExporter._();

  static Future<ChatExportResult> exportChats({
    required List<Chat> chats,
    required Future<List<Message>> Function(String jid) loadHistory,
    String? fileLabel,
    intl.DateFormat? dateFormat,
    String? Function({
      required Chat chat,
      required Message message,
      required intl.DateFormat format,
    })?
    lineFormatter,
    Future<int> Function(String jid)? countHistory,
    Future<List<Message>> Function({
      required String jid,
      required int offset,
      required int limit,
    })?
    loadHistoryPage,
    bool Function(Message message)? messageFilter,
    void Function(ExportStage)? onStage,
  }) async {
    if (chats.isEmpty) return const ChatExportResult.empty();
    final format = dateFormat ?? intl.DateFormat('y-MM-dd HH:mm');
    final initialLabel =
        fileLabel ??
        _defaultFileLabel(chats, chats.length == 1 ? chats.first : null);
    final file = await _createExportFile(initialLabel);
    var exportedChats = 0;
    var exportedMessages = 0;
    var encoded = false;
    try {
      final sink = await file.open(mode: FileMode.writeOnly);
      try {
        for (final chat in chats) {
          final appended = await _writeChatHistory(
            sink: sink,
            chat: chat,
            format: format,
            loadHistory: loadHistory,
            countHistory: countHistory,
            loadHistoryPage: loadHistoryPage,
            lineFormatter: lineFormatter,
            messageFilter: messageFilter,
            onStage: onStage,
          );
          if (appended == 0) {
            continue;
          }
          exportedChats++;
          exportedMessages += appended;
          await sink.writeString('\n');
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      encoded = true;
    } finally {
      if (!encoded) await cleanupExportFile(file);
    }
    if (exportedMessages == 0) {
      await cleanupExportFile(file);
      return const ChatExportResult.empty();
    }
    final finalLabel =
        fileLabel ??
        _defaultFileLabel(chats, exportedChats == 1 ? chats.first : null);
    final resolvedFile = finalLabel == initialLabel
        ? file
        : await _renameExportFile(file, finalLabel);
    return ChatExportResult._(
      file: resolvedFile,
      chatCount: exportedChats,
      messageCount: exportedMessages,
    );
  }

  static Future<void> cleanupExportFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      return;
    }
  }

  static String sanitizeLabel(String input) {
    final trimmed = input.trim().toLowerCase();
    final sanitized = trimmed.replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    return sanitized.isEmpty ? 'thread' : sanitized;
  }

  static Future<File> _createExportFile(String label) async {
    final tempDir = await appOwnedTemporaryDirectory(
      chatHistoryExportTempDirectoryName,
    );
    if (!await tempDir.exists()) {
      await tempDir.create(recursive: true);
    }
    return File('${tempDir.path}/${_filename(label, const Uuid().v4())}');
  }

  static String suggestedFilename(List<Chat> chats) => _filename(
    _defaultFileLabel(chats, chats.length == 1 ? chats.single : null),
    DateTime.now().millisecondsSinceEpoch.toString(),
  );

  static String _filename(String label, String token) {
    final safeLabel = sanitizeLabel(label);
    final suffix = '-$token.txt';
    final labelLimit = 255 - suffix.length;
    return '${safeLabel.substring(0, safeLabel.length.clamp(0, labelLimit))}$suffix';
  }

  static Future<File> _renameExportFile(File file, String label) async {
    try {
      final destination = await _createExportFile(label);
      return await file.rename(destination.path);
    } on FileSystemException {
      return file;
    }
  }

  static Future<int> _writeChatHistory({
    required RandomAccessFile sink,
    required Chat chat,
    required intl.DateFormat format,
    required Future<List<Message>> Function(String jid) loadHistory,
    Future<int> Function(String jid)? countHistory,
    Future<List<Message>> Function({
      required String jid,
      required int offset,
      required int limit,
    })?
    loadHistoryPage,
    String? Function({
      required Chat chat,
      required Message message,
      required intl.DateFormat format,
    })?
    lineFormatter,
    bool Function(Message message)? messageFilter,
    void Function(ExportStage)? onStage,
  }) async {
    final pages = loadHistoryPage != null && countHistory != null
        ? exportHistoryPages(
            jid: chat.chatId,
            countHistory: countHistory,
            loadHistoryPage: loadHistoryPage,
          )
        : Stream<List<Message>>.fromFuture(loadHistory(chat.chatId));
    var appended = 0;
    var wroteHeader = false;
    onStage?.call(ExportStage.reading);
    await for (final page in pages) {
      onStage?.call(ExportStage.encoding);
      for (final message in page) {
        if (messageFilter != null && !messageFilter(message)) {
          continue;
        }
        final line = lineFormatter?.call(
          chat: chat,
          message: message,
          format: format,
        );
        final content = line ?? _defaultMessageLine(message, format: format);
        if (content == null || content.isEmpty) continue;
        if (!wroteHeader) {
          await _writeChatHeader(sink, chat);
          wroteHeader = true;
        }
        await sink.writeString('$content\n');
        appended++;
      }
      onStage?.call(ExportStage.reading);
    }
    return appended;
  }

  static Future<void> _writeChatHeader(RandomAccessFile sink, Chat chat) async {
    await sink.writeString('=== ${chat.title} (${chat.chatId}) ===\n\n');
  }

  static String? _defaultMessageLine(
    Message message, {
    required intl.DateFormat format,
  }) {
    final content = message.body?.trim();
    if (content == null || content.isEmpty) return null;
    final timestampValue =
        message.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0);
    final timestamp = format.format(timestampValue);
    final author = message.senderJid;
    return '[$timestamp] $author: $content';
  }

  static String _defaultFileLabel(List<Chat> chats, Chat? singleChat) {
    if (singleChat != null) {
      return 'chat-${sanitizeLabel(singleChat.title)}';
    }
    if (chats.length == 1) {
      return 'chat-${sanitizeLabel(chats.single.title)}';
    }
    return 'chats';
  }
}
