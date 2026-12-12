// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/message_links.dart';
import 'package:material_ui/material_ui.dart';

class ParsedMessageText {
  const ParsedMessageText({required this.body, required this.links});

  final TextSpan body;
  final List<DynamicTextLink> links;

  TextSpan highlightedBody(String query, TextStyle highlightStyle) {
    if (query.isEmpty) return body;
    final matches = RegExp(
      RegExp.escape(query),
      caseSensitive: false,
      unicode: true,
    ).allMatches(body.toPlainText()).toList(growable: false);
    if (matches.isEmpty) return body;
    var offset = 0;
    var matchIndex = 0;
    TextSpan highlight(TextSpan span) {
      final text = span.text ?? '';
      final start = offset;
      final end = start + text.length;
      final children = <InlineSpan>[];
      var cursor = start;
      for (; matchIndex < matches.length; matchIndex++) {
        final match = matches[matchIndex];
        if (match.end <= start) continue;
        if (match.start >= end) break;
        final matchStart = match.start.clamp(start, end);
        final matchEnd = match.end.clamp(start, end);
        if (matchStart > cursor) {
          children.add(
            TextSpan(text: text.substring(cursor - start, matchStart - start)),
          );
        }
        children.add(
          TextSpan(
            text: text.substring(matchStart - start, matchEnd - start),
            style: highlightStyle,
          ),
        );
        cursor = matchEnd;
        if (match.end > end) break;
      }
      if (cursor < end) {
        children.add(TextSpan(text: text.substring(cursor - start)));
      }
      offset = end;
      for (final child in span.children ?? const <InlineSpan>[]) {
        children.add(child is TextSpan ? highlight(child) : child);
      }
      return TextSpan(style: span.style, children: children);
    }

    return highlight(body);
  }
}

ParsedMessageText parseMessageText({
  required String text,
  required TextStyle baseStyle,
  required TextStyle linkStyle,
}) {
  if (text.isEmpty) {
    return ParsedMessageText(
      body: TextSpan(text: text, style: baseStyle),
      links: const [],
    );
  }

  final spans = <InlineSpan>[];
  final links = <DynamicTextLink>[];
  var index = 0;

  for (final match in messageLinkPattern.allMatches(text)) {
    if (match.start > index) {
      spans.add(
        TextSpan(text: text.substring(index, match.start), style: baseStyle),
      );
    }

    final matchText = match.group(0)!;
    var linkText = matchText;
    var linkStart = match.start;
    var linkEnd = match.end;
    linkText = trimTrailingLinkPunctuation(linkText);
    linkEnd -= matchText.length - linkText.length;

    if (linkText.isEmpty) {
      spans.add(TextSpan(text: matchText, style: baseStyle));
      index = match.end;
      continue;
    }

    final normalized = normalizeMessageLink(linkText);
    spans.add(TextSpan(text: linkText, style: linkStyle));
    links.add(
      DynamicTextLink(
        range: TextRange(start: linkStart, end: linkEnd),
        url: normalized,
      ),
    );

    if (linkEnd < match.end) {
      spans.add(
        TextSpan(text: matchText.substring(linkText.length), style: baseStyle),
      );
    }

    index = match.end;
  }

  if (index < text.length) {
    spans.add(TextSpan(text: text.substring(index), style: baseStyle));
  }

  return ParsedMessageText(
    body: TextSpan(style: baseStyle, children: spans),
    links: links,
  );
}
