// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/common/unicode_safety.dart';

export 'package:axichat/src/common/unicode_safety.dart'
    show clampUtf8Value, isWithinUtf8ByteLimit, utf8ByteLength;

const int maxMessageTextBytes = 128 * 1024;
const int maxMessageHtmlBytes = 256 * 1024;
const int maxXmppStanzaBytes = 1024 * 1024;
const int maxXmppStanzaDepth = 64;
const int maxReactionEmojisPerMessage = 32;
const int maxReactionEmojiBytes = 32;
const int maxAttachmentAutoDownloadBytes = 50 * 1024 * 1024;
String? clampMessageText(String? value) =>
    clampUtf8Value(value, maxBytes: maxMessageTextBytes);

String? clampMessageHtml(String? value) =>
    clampUtf8Value(value, maxBytes: maxMessageHtmlBytes);

bool isMessageTextWithinLimit(String? value) =>
    isWithinUtf8ByteLimit(value, maxBytes: maxMessageTextBytes);

String? boundedQuotedEmailPlainText(String quote, {String? caption}) {
  if (quote.length + (caption?.length ?? 0) > maxMessageTextBytes ||
      !isMessageTextWithinLimit(quote)) {
    return null;
  }
  final quoted = quotedEmailPlainText(quote);
  final body = caption == null || caption.isEmpty
      ? quoted
      : '$quoted\n\n$caption';
  return isMessageTextWithinLimit(body) ? body : null;
}

bool isMessageHtmlWithinLimit(String? value) =>
    isWithinUtf8ByteLimit(value, maxBytes: maxMessageHtmlBytes);

bool isXmppMessageContentWithinLimits({
  required String text,
  String? subject,
  String? htmlBody,
  String? quotedBody,
}) {
  final normalizedHtml = HtmlContentCodec.normalizeHtml(htmlBody);
  if (!isMessageTextWithinLimit(text) ||
      !isMessageTextWithinLimit(subject) ||
      !isMessageTextWithinLimit(quotedBody) ||
      !isMessageHtmlWithinLimit(normalizedHtml)) {
    return false;
  }
  final outgoingText = text.isNotEmpty
      ? text
      : normalizedHtml == null
      ? ''
      : HtmlContentCodec.toCompletePlainText(normalizedHtml);
  if (outgoingText == null) return false;
  final content = ChatSubjectCodec.composeXmppBody(
    body: outgoingText,
    subject: subject,
  );
  return isMessageTextWithinLimit(
    quotedBody == null ? content : '${xmppReplyFallback(quotedBody)}$content',
  );
}

extension ReactionEmojiLimits on Iterable<String> {
  List<String> clampReactionEmojis() {
    final unique = <String>{};
    for (final emoji in this) {
      final trimmed = emoji.trim();
      if (trimmed.isEmpty) continue;
      if (!isWithinUtf8ByteLimit(trimmed, maxBytes: maxReactionEmojiBytes)) {
        continue;
      }
      unique.add(trimmed);
      if (unique.length >= maxReactionEmojisPerMessage) {
        break;
      }
    }
    return List<String>.unmodifiable(unique);
  }
}
