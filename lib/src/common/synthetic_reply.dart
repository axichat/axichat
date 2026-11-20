// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:html/dom.dart' as dom;
import 'package:intl/intl.dart';

const syntheticReplySubjectPrefix = 'Re:';
const emailQuoteStyle =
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

String quotedEmailPlainText(String text) => LineSplitter.split(
  text,
).map((line) => line.isEmpty ? '>' : '> $line').join('\n');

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
  final quotedBlock = quotedEmailPlainText(
    attribution == null
        ? normalizedQuotedText
        : '$attribution\n\n$normalizedQuotedText',
  );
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
  final quote = emailQuoteHtml(
    quotedHtml: emailQuotedTextHtml(quotedText, quoteStyle: emailQuoteStyle),
    attribution: quotedAttribution,
  );
  return authoredHtml.isEmpty
      ? quote
      : '<div dir="auto">$authoredHtml</div><br />$quote';
}

String emailQuoteHtml({required String quotedHtml, String? attribution}) {
  final label = _trimmedText(attribution);
  final attributionHtml = label == null
      ? ''
      : '<div class="gmail_attr">'
            '${HtmlContentCodec.fromPlainText(label)}<br /></div>';
  return '<div class="gmail_quote gmail_quote_container">'
      '$attributionHtml'
      '<blockquote type="cite" class="gmail_quote" '
      'style="$emailQuoteStyle">$quotedHtml</blockquote></div>';
}

String emailQuotedTextHtml(String quotedText, {String? quoteStyle}) {
  final buffer = StringBuffer();
  var depth = 0;
  var nodes = 0;
  for (final line in LineSplitter.split(quotedText.trim())) {
    var offset = 0;
    var lineDepth = 0;
    while (offset < line.length &&
        (line.codeUnitAt(offset) == 0x20 || line.codeUnitAt(offset) == 0x09)) {
      offset++;
    }
    while (offset < line.length && line.codeUnitAt(offset) == 0x3e) {
      lineDepth++;
      offset++;
      var nextMarker = offset;
      while (nextMarker < line.length &&
          (line.codeUnitAt(nextMarker) == 0x20 ||
              line.codeUnitAt(nextMarker) == 0x09)) {
        nextMarker++;
      }
      if (nextMarker < line.length && line.codeUnitAt(nextMarker) == 0x3e) {
        offset = nextMarker;
      } else if (nextMarker > offset) {
        offset++;
      }
    }
    nodes += 2 + (lineDepth > depth ? lineDepth - depth : 0);
    if (lineDepth > 32 || nodes > 5000) {
      return '<pre>${const HtmlEscape(HtmlEscapeMode.element).convert(quotedText)}</pre>';
    }
    while (depth > lineDepth) {
      buffer.write('</blockquote>');
      depth--;
    }
    while (depth < lineDepth) {
      buffer.write(
        quoteStyle == null
            ? '<blockquote type="cite">'
            : '<blockquote type="cite" style="$quoteStyle">',
      );
      depth++;
    }
    final text = lineDepth == 0 ? line : line.substring(offset);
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

String emailReplyBody({required String body, String? htmlBody}) {
  final html = HtmlContentCodec.normalizeHtml(htmlBody);
  if (html == null) return _emailReplyPlainBody(body);
  final document = HtmlContentCodec.parseDocument(html);
  final root = document.body;
  if (root == null) return _emailReplyPlainBody(body);
  final quotes = <dom.Element>[];
  final literal = <dom.Element>[];
  var nodesLeft = 5000;
  bool collect(dom.Node node, int depth) {
    if (--nodesLeft < 0 || depth > 40) return false;
    if (node is dom.Element) {
      if (node.localName == 'blockquote') quotes.add(node);
      if (node.localName == 'code' || node.localName == 'pre') {
        literal.add(node);
      }
    }
    for (final child in node.nodes) {
      if (!collect(child, depth + 1)) return false;
    }
    return true;
  }

  if (!collect(root, 0)) return _emailReplyPlainBody(body);
  final history = <dom.Element>{...quotes};
  for (final quote in quotes) {
    var previous = quote.previousElementSibling;
    while (previous?.localName == 'br') {
      previous = previous!.previousElementSibling;
    }
    if (previous != null &&
        (previous.classes.any(
              const {'gmail_attr', 'moz-cite-prefix'}.contains,
            ) ||
            isEmailQuoteAttribution(previous.text.trim()))) {
      history.add(previous);
    }
  }

  if (body.isEmpty || body == HtmlContentCodec.toCompletePlainText(html)) {
    for (final node in history) {
      node.remove();
    }
    var protectedMarker = '\uE000';
    final originalText = root.text;
    while (originalText.contains(protectedMarker)) {
      protectedMarker += protectedMarker;
    }
    void protect(dom.Node node) {
      if (node is dom.Text) {
        node.text = node.text.replaceAll('>', protectedMarker);
      } else {
        for (final child in node.nodes) {
          protect(child);
        }
      }
    }

    for (final node in literal) {
      protect(node);
    }
    final visible = HtmlContentCodec.toEmailBodyDisplayText(
      HtmlContentCodec.serializeHtml(root, childrenOnly: true),
      preserveParagraphs: body.isEmpty,
    );
    return _emailReplyPlainBody(visible).replaceAll(protectedMarker, '>');
  }
  if (quotes.isEmpty && literal.isEmpty) {
    return _emailReplyPlainBody(body);
  }

  final rendered = StringBuffer();
  final regions = <({int start, int end, bool quoted, bool code})>[];
  var remaining = 5000;
  bool visit(
    dom.Node node,
    int depth, {
    required bool quoted,
    required bool code,
  }) {
    if (--remaining < 0 || depth > 40) return false;
    if (node is dom.Text) {
      final start = rendered.length;
      rendered.write(node.text);
      if (node.text.isNotEmpty) {
        final previous = regions.lastOrNull;
        if (previous != null &&
            previous.end == start &&
            previous.quoted == quoted &&
            previous.code == code) {
          regions[regions.length - 1] = (
            start: previous.start,
            end: rendered.length,
            quoted: quoted,
            code: code,
          );
        } else {
          regions.add((
            start: start,
            end: rendered.length,
            quoted: quoted,
            code: code,
          ));
        }
      }
    } else if (node is dom.Element) {
      if (const {'script', 'style', 'template'}.contains(node.localName)) {
        return true;
      }
      final block =
          HtmlContentCodec.isBlockTagForText(node.localName) ||
          node.localName == 'br';
      if (block) rendered.writeln();
      for (final child in node.nodes) {
        if (!visit(
          child,
          depth + 1,
          quoted: quoted || history.contains(node),
          code: code || node.localName == 'pre' || node.localName == 'code',
        )) {
          return false;
        }
      }
      if (node.localName == 'a') {
        final target = HtmlContentCodec.plainTextAnchorTarget(
          node,
          label: node.text,
        );
        if (target != null && body.contains(target)) {
          if (!visit(
            dom.Text(' $target'),
            depth + 1,
            quoted: quoted,
            code: code,
          )) {
            return false;
          }
        }
      }
      if (block) rendered.writeln();
    }
    return true;
  }

  if (!visit(root, 0, quoted: false, code: false)) {
    return _emailReplyPlainBody(body);
  }
  final plain = body;
  final prefix = RegExp(r'^[ \t]*(?:>[ \t]*)+', multiLine: true);
  List<RegExpMatch> words(String source) => RegExp(r'\S+')
      .allMatches(
        source.replaceAllMapped(prefix, (m) => ' ' * (m.end - m.start)),
      )
      .toList();
  final plainWords = words(plain);
  final htmlWords = words(rendered.toString());
  if (plainWords.length != htmlWords.length) return _emailReplyPlainBody(plain);

  final removal = <({int start, int end})>[];
  final codeLines = <int>{};
  var region = 0;
  var line = 0;
  var position = 0;
  for (var i = 0; i < htmlWords.length; i++) {
    final word = plainWords[i];
    final htmlWord = htmlWords[i];
    if (word.group(0) != htmlWord.group(0)) return _emailReplyPlainBody(plain);
    while (regions[region].end <= htmlWord.start) {
      region++;
    }
    final source = regions[region];
    for (; position < word.start; position++) {
      if (plain.codeUnitAt(position) == 10) line++;
    }
    if (source.quoted && htmlWord.end <= source.end) {
      removal.add((start: word.start, end: word.end));
    } else if (source.code) {
      codeLines.add(line);
    }
  }
  var offset = 0;
  var removed = 0;
  final kept = <String>[];
  final lines = plain.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final text = lines[i];
    final end = offset + text.length;
    final buffer = StringBuffer();
    var cursor = offset;
    while (removed < removal.length && removal[removed].start < end) {
      final range = removal[removed++];
      buffer.write(plain.substring(cursor, range.start));
      cursor = range.end;
    }
    buffer.write(plain.substring(cursor, end));
    final remainder = buffer.toString();
    if (cursor == offset ||
        remainder.replaceFirst(prefix, '').trim().isNotEmpty) {
      if (codeLines.contains(i) || !prefix.hasMatch(remainder)) {
        kept.add(remainder);
      }
    }
    offset = end + 1;
  }
  return kept.join('\n').trim();
}

String _emailReplyPlainBody(String body) {
  final lines = const LineSplitter().convert(body);
  final quotePrefix = RegExp(r'^[ \t]*>');
  final quoted = [for (final line in lines) quotePrefix.hasMatch(line)];
  for (var index = 0; index < lines.length; index++) {
    if (!isEmailQuoteAttribution(lines[index].trim())) continue;
    var next = index + 1;
    while (next < lines.length && lines[next].trim().isEmpty) {
      next++;
    }
    if (next < lines.length && quoted[next]) quoted[index] = true;
  }
  return [
    for (var index = 0; index < lines.length; index++)
      if (!quoted[index]) lines[index],
  ].join('\n').trim();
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

bool isEmailQuoteAttribution(String line) {
  if (!line.startsWith('On ')) {
    final senderStart = line.lastIndexOf(' by ');
    if (senderStart <= 0 || !line.endsWith(':')) return false;
    final sender = validatedEmailAddress(
      line.substring(senderStart + ' by '.length, line.length - 1),
    );
    return sender != null &&
        const ['MMM d, yyyy, h:mm a', "MMM d, yyyy 'at' h:mm a"].any(
          (format) =>
              DateFormat(
                format,
                'en_US',
              ).tryParseStrict(line.substring(0, senderStart), true) !=
              null,
        );
  }
  if (!line.endsWith(' wrote:') ||
      line.length <= 'On '.length + ' wrote:'.length) {
    return false;
  }
  final header = line.substring('On '.length, line.length - ' wrote:'.length);
  final dateEnd = header.indexOf(' at ');
  if (dateEnd <= 0) return false;
  final timeAndSender = header.substring(dateEnd + ' at '.length).split(' ');
  if (timeAndSender.length < 2) return false;
  var time = timeAndSender.first;
  var timeFormat = 'H:mm';
  var senderStart = 1;
  if (const {'AM', 'PM'}.contains(timeAndSender[1])) {
    time = '$time ${timeAndSender[1]}';
    timeFormat = 'h:mm a';
    senderStart = 2;
  }
  if (timeAndSender.skip(senderStart).join(' ').trim().isEmpty ||
      DateFormat(timeFormat, 'en_US').tryParseStrict(time, true) == null) {
    return false;
  }
  final date = header.substring(0, dateEnd);
  return const [
    'EEE, MMM d, yyyy',
    'EEE, d MMM yyyy',
    'MMM d, yyyy',
    'd MMM yyyy',
  ].any(
    (format) => DateFormat(format, 'en_US').tryParseStrict(date, true) != null,
  );
}
