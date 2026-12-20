// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/synthetic_reply.dart';

const int maxMessageTextBytes = 128 * 1024;
const int maxMessageHtmlBytes = 256 * 1024;
const int maxXmppStanzaBytes = 1024 * 1024;
const int maxXmppStanzaDepth = 64;
const int maxReactionEmojisPerMessage = 32;
const int maxReactionEmojiBytes = 32;
const int maxAttachmentAutoDownloadBytes = 50 * 1024 * 1024;
const int _utf8OneByteMax = 0x7f;
const int _utf8TwoByteMax = 0x7ff;
const int _utf8ThreeByteMax = 0xffff;
const int _utf8OneByteLength = 1;
const int _utf8TwoByteLength = 2;
const int _utf8ThreeByteLength = 3;
const int _utf8FourByteLength = 4;

String? clampMessageText(String? value) =>
    clampUtf8Value(value, maxBytes: maxMessageTextBytes);

String? clampMessageHtml(String? value) =>
    clampUtf8Value(value, maxBytes: maxMessageHtmlBytes);

String? clampUtf8Value(String? value, {required int maxBytes}) {
  if (value == null || value.isEmpty) return value;
  final end = _utf8PrefixEnd(value, maxBytes);
  return end == value.length ? value : value.substring(0, end);
}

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

bool isWithinUtf8ByteLimit(String? value, {required int maxBytes}) {
  if (value == null || value.isEmpty) return true;
  return value.length <= maxBytes &&
      _utf8PrefixEnd(value, maxBytes) == value.length;
}

int utf8ByteLength(String value) {
  var count = 0;
  for (final rune in value.runes) {
    count += _utf8ByteLength(rune);
  }
  return count;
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

int _utf8PrefixEnd(String value, int maxBytes) {
  var bytes = 0;
  final runes = value.runes.iterator;
  while (runes.moveNext()) {
    bytes += _utf8ByteLength(runes.current);
    if (bytes > maxBytes) return runes.rawIndex;
  }
  return value.length;
}

int _utf8ByteLength(int rune) {
  if (rune <= _utf8OneByteMax) return _utf8OneByteLength;
  if (rune <= _utf8TwoByteMax) return _utf8TwoByteLength;
  if (rune <= _utf8ThreeByteMax) return _utf8ThreeByteLength;
  return _utf8FourByteLength;
}
