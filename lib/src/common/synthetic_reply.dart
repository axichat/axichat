// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/html_content.dart';

const syntheticReplySubjectPrefix = 'Re:';

String xmppReplyFallback(String quotedBody) =>
    quotedBody.split('\n').map((line) => '> $line\n').join();

String syntheticReplySubject({
  required String? subject,
  required String? quotedSubject,
  required String? quotedSenderLabel,
}) {
  final normalizedSubject = _trimmedText(subject);
  if (normalizedSubject != null) {
    return normalizedSubject;
  }
  final normalizedQuotedSubject = _trimmedText(quotedSubject);
  if (normalizedQuotedSubject != null) {
    if (normalizedQuotedSubject.toLowerCase().startsWith('re:')) {
      return normalizedQuotedSubject;
    }
    return '$syntheticReplySubjectPrefix $normalizedQuotedSubject';
  }
  final normalizedQuotedSenderLabel = _trimmedText(quotedSenderLabel);
  if (normalizedQuotedSenderLabel != null) {
    return '$syntheticReplySubjectPrefix $normalizedQuotedSenderLabel';
  }
  return syntheticReplySubjectPrefix;
}

String syntheticReplyQuotedText({
  required String? quotedSubject,
  required String quotedBody,
}) {
  final normalizedQuotedSubject = _trimmedText(quotedSubject);
  final normalizedQuotedBody = quotedBody.trim();
  if (normalizedQuotedSubject != null && normalizedQuotedBody.isNotEmpty) {
    return '$normalizedQuotedSubject\n\n$normalizedQuotedBody';
  }
  if (normalizedQuotedSubject != null) {
    return normalizedQuotedSubject;
  }
  return normalizedQuotedBody;
}

String composeSyntheticReplyBody({
  required String body,
  required String quotedText,
}) {
  final normalizedBody = body.trim();
  final normalizedQuotedText = quotedText.trim();
  if (normalizedQuotedText.isEmpty) {
    return normalizedBody;
  }
  final quotedBlock = LineSplitter.split(
    normalizedQuotedText,
  ).map((line) => line.isEmpty ? '>' : '> $line').join('\n');
  if (normalizedBody.isEmpty) {
    return quotedBlock;
  }
  return '$normalizedBody\n\n$quotedBlock';
}

String? syntheticReplyHtmlBody({
  required String authoredBody,
  required String? htmlBody,
  required String quotedText,
}) {
  final authoredHtml =
      HtmlContentCodec.normalizeHtml(htmlBody) ??
      HtmlContentCodec.fromPlainText(authoredBody);
  if (quotedText.trim().isEmpty) {
    return HtmlContentCodec.normalizeHtml(authoredHtml);
  }
  final quote =
      '<blockquote type="cite">'
      '${_quotedPlainTextHtml(quotedText)}</blockquote>';
  return authoredHtml.isEmpty ? quote : '$authoredHtml<br /><br />$quote';
}

String _quotedPlainTextHtml(String quotedText) {
  final buffer = StringBuffer();
  var depth = 0;
  for (final line in LineSplitter.split(quotedText.trim())) {
    var offset = 0;
    var lineDepth = 0;
    while (offset < line.length && line.codeUnitAt(offset) == 0x3e) {
      lineDepth++;
      offset++;
      if (offset < line.length &&
          (line.codeUnitAt(offset) == 0x20 ||
              line.codeUnitAt(offset) == 0x09)) {
        offset++;
      }
    }
    while (depth > lineDepth) {
      buffer.write('</blockquote>');
      depth--;
    }
    while (depth < lineDepth) {
      buffer.write('<blockquote type="cite">');
      depth++;
    }
    final text = line.substring(offset);
    buffer
      ..write('<div>')
      ..write(
        text.isEmpty
            ? '<br />'
            : const HtmlEscape(HtmlEscapeMode.element).convert(text),
      )
      ..write('</div>');
  }
  while (depth > 0) {
    buffer.write('</blockquote>');
    depth--;
  }
  return buffer.toString();
}

({String subject, String body}) syntheticReplyEnvelope({
  required String body,
  required String? subject,
  required String? quotedSubject,
  required String quotedBody,
  required String? quotedSenderLabel,
}) {
  final resolvedSubject = syntheticReplySubject(
    subject: subject,
    quotedSubject: quotedSubject,
    quotedSenderLabel: quotedSenderLabel,
  );
  final resolvedQuotedText = syntheticReplyQuotedText(
    quotedSubject: quotedSubject,
    quotedBody: quotedBody,
  );
  return (
    subject: resolvedSubject,
    body: composeSyntheticReplyBody(body: body, quotedText: resolvedQuotedText),
  );
}

String? _trimmedText(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
