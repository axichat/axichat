// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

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
  final quotedBlock = normalizedQuotedText
      .split('\n')
      .map((line) => line.isEmpty ? '>' : '> $line')
      .join('\n');
  if (normalizedBody.isEmpty) {
    return quotedBlock;
  }
  return '$normalizedBody\n\n$quotedBlock';
}

String? syntheticReplyHtmlBody({
  required String body,
  required String? htmlBody,
  required String quotedText,
}) {
  final normalizedHtml = HtmlContentCodec.normalizeHtml(htmlBody);
  if (normalizedHtml == null) {
    return body.trim().isEmpty
        ? null
        : HtmlContentCodec.normalizeHtml(HtmlContentCodec.fromPlainText(body));
  }
  if (quotedText.trim().isEmpty) return normalizedHtml;
  return '$normalizedHtml<br /><br /><blockquote>'
      '${HtmlContentCodec.fromPlainText(quotedText)}</blockquote>';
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
