// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/html_content.dart';

const syntheticReplySubjectPrefix = 'Re:';
const _syntheticReplyQuoteStyle =
    'margin:0 0 0 1em;border-left:thin solid currentColor;padding-left:1em';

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
  String? quotedAttribution,
}) {
  final normalizedBody = body.trim();
  final normalizedQuotedText = quotedText.trim();
  if (normalizedQuotedText.isEmpty) {
    return normalizedBody;
  }
  final attribution = _trimmedText(quotedAttribution);
  final quotedBlock = LineSplitter.split(
    attribution == null
        ? normalizedQuotedText
        : '$attribution\n\n$normalizedQuotedText',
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
  String? quotedAttribution,
}) {
  final authoredHtml =
      HtmlContentCodec.normalizeHtml(htmlBody) ??
      HtmlContentCodec.fromPlainText(authoredBody);
  if (quotedText.trim().isEmpty) {
    return HtmlContentCodec.normalizeHtml(authoredHtml);
  }
  final attribution = _trimmedText(quotedAttribution);
  final attributionHtml = attribution == null
      ? ''
      : '<div class="gmail_attr">'
            '${HtmlContentCodec.fromPlainText(attribution)}<br /></div>';
  final quote =
      '<div class="gmail_quote gmail_quote_container">'
      '$attributionHtml'
      '<blockquote type="cite" class="gmail_quote" '
      'style="$_syntheticReplyQuoteStyle">'
      '${_quotedPlainTextHtml(quotedText)}</blockquote></div>';
  return authoredHtml.isEmpty
      ? quote
      : '<div dir="auto">$authoredHtml</div><br />$quote';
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
      buffer.write(
        '<blockquote type="cite" style="$_syntheticReplyQuoteStyle">',
      );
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
  String? quotedAttribution,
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
    body: composeSyntheticReplyBody(
      body: body,
      quotedText: resolvedQuotedText,
      quotedAttribution: quotedAttribution,
    ),
  );
}

String? _trimmedText(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
