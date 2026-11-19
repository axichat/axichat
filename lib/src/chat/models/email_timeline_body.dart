// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:collection';

import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/email/util/synthetic_forward_html.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:html/dom.dart' as dom;

final class EmailTimelineBody {
  const EmailTimelineBody._({
    required this.source,
    required this.sourceHtml,
    required this.originalText,
    required this.expandedText,
    required this.text,
    required this.preparedHtml,
    required this.collapsedHtml,
    required this.expandedHtml,
    required this.expandedPreparedHtml,
    required this.hasCollapsedHistory,
    required this.quotedPreparedHtml,
    required this.quotedTextHtml,
    required String? sourceFullHtml,
    required List<Message> historySources,
    required Map<int, String> historyHtml,
  }) : _sourceFullHtml = sourceFullHtml,
       _historySources = historySources,
       _historyHtml = historyHtml;

  final Message source;
  final String? sourceHtml;
  final String originalText;
  final String expandedText;
  final String text;
  final String? preparedHtml;

  final String? collapsedHtml;
  final String? expandedHtml;
  final String? expandedPreparedHtml;
  final bool hasCollapsedHistory;

  final String? quotedPreparedHtml;
  final String? quotedTextHtml;
  final String? _sourceFullHtml;
  final List<Message> _historySources;
  final Map<int, String> _historyHtml;

  bool hasCollapsedHistoryFor({required bool useHtml}) =>
      useHtml ? collapsedHtml != null : text != expandedText;

  static const int _maxSourceLength = 256 * 1024;
  static const int _maxParagraphNodes = 5000;
  static final RegExp _whitespace = RegExp(r'\s+');
  static final RegExp _paragraphGap = RegExp(r'\n[ \t]*\n(?:[ \t]*\n)*');
  static final RegExp _words = RegExp(r'\S+');
  static final RegExp _quotePrefix = RegExp(
    r'^[ \t]*(?:>[ \t]*)+',
    multiLine: true,
  );
  static final RegExp _markedQuote = RegExp(
    r'^([ \t]*)>[^\n]*',
    multiLine: true,
  );

  bool matches(Message message, String? html) =>
      _sameSource(source, message) && sourceHtml == html;

  bool hasCurrentHistory(
    Map<String, Message> messages,
    Map<int, String> fullHtml,
  ) {
    for (final parent in _historySources) {
      final current = messages[parent.stanzaID];
      if (current == null || !_sameSource(parent, current)) return false;
      final id = parent.deltaMsgId;
      if (id != null && _historyHtml[id] != fullHtml[id]) return false;
    }
    return true;
  }

  static bool sameSources(List<Message> previous, List<Message> current) {
    if (identical(previous, current)) return true;
    if (previous.length != current.length) return false;
    for (var index = 0; index < previous.length; index++) {
      if (!_sameSource(previous[index], current[index])) return false;
    }
    return true;
  }

  static bool _sameSource(Message previous, Message current) =>
      identical(previous, current) ||
      previous.stanzaID == current.stanzaID &&
          previous.chatId == current.chatId &&
          previous.senderJid == current.senderJid &&
          previous.deltaAccountId == current.deltaAccountId &&
          previous.deltaChatId == current.deltaChatId &&
          previous.deltaMsgId == current.deltaMsgId &&
          previous.originID == current.originID &&
          previous.mucStanzaId == current.mucStanzaId &&
          previous.serverStanzaId == current.serverStanzaId &&
          previous.timestamp == current.timestamp &&
          previous.storedReplyId == current.storedReplyId &&
          previous.body == current.body &&
          previous.htmlBody == current.htmlBody &&
          previous.subject == current.subject &&
          previous.edited == current.edited &&
          previous.retracted == current.retracted &&
          previous.error == current.error &&
          previous.rfc822BodyStatus == current.rfc822BodyStatus &&
          previous.isForwarded == current.isForwarded;

  static Map<String, EmailTimelineBody> deriveAll(
    ({List<Message> messages, Map<int, String> fullHtml}) input, {
    Map<String, EmailTimelineBody> previous = const {},
  }) {
    final byId = {
      for (final message in input.messages) message.stanzaID: message,
    };
    final byReference = <String, Message>{};
    final ambiguousReferences = <String>{};
    for (final message in input.messages) {
      for (final reference in message.referenceIds) {
        final existing = byReference[reference];
        if (existing != null && existing.stanzaID != message.stanzaID) {
          ambiguousReferences.add(reference);
        } else {
          byReference[reference] = message;
        }
      }
    }
    final resolvedHtml = <String, String?>{};
    String? htmlFor(Message message) =>
        resolvedHtml.putIfAbsent(message.stanzaID, () {
          final cached = previous[message.stanzaID];
          if (cached != null &&
              _sameSource(cached.source, message) &&
              cached._sourceFullHtml == input.fullHtml[message.deltaMsgId]) {
            return cached.sourceHtml;
          }
          return resolvedEmailHtmlBodyForMessage(
            message: message,
            emailFullHtmlByDeltaId: input.fullHtml,
          );
        });
    final historicalText = <String, Set<String>>{};
    Set<String> quoteTextFor(Message message) =>
        historicalText.putIfAbsent(message.stanzaID, () {
          final candidates = <String>{};
          void add(String body) {
            final text = body.replaceAll(_quotePrefix, '');
            candidates.add(_comparison(text));
            for (final paragraph in _paragraphs(text)) {
              candidates.add(
                _comparison(text.substring(paragraph.start, paragraph.end)),
              );
            }
          }

          final html = htmlFor(message);
          final body = message.body;
          if (body != null && body.length <= _maxSourceLength) {
            add(_plainBodyText(message, html: html));
          }
          if (html != null && html.length <= _maxSourceLength) {
            final document = HtmlContentCodec.parseDocument(html);
            final htmlText = _EmailHtmlText.read(document.body);
            if (htmlText != null) {
              add(_cleanText(htmlText.text, message, html: html));
            }
          }
          candidates.remove('');
          return candidates;
        });
    final result = <String, EmailTimelineBody>{};
    for (final message in input.messages) {
      if (!message.isEmailBacked ||
          message.retracted ||
          message.edited ||
          message.error.isNotNone) {
        continue;
      }
      final html = htmlFor(message);
      if ((html?.length ?? 0) > _maxSourceLength ||
          (message.body?.length ?? 0) > _maxSourceLength) {
        continue;
      }
      final history = <Message>[];
      final visited = <String>{message.stanzaID};
      var reply = message;
      while (true) {
        final reference = reply.storedReplyId;
        if (reference == null || ambiguousReferences.contains(reference)) break;
        final parent = byReference[reference];
        if (parent == null ||
            !_canMatchHistory(reply, parent) ||
            !visited.add(parent.stanzaID)) {
          break;
        }
        history.add(parent);
        reply = parent;
      }
      for (final earlier in input.messages) {
        if (_canMatchHistory(message, earlier) &&
            visited.add(earlier.stanzaID)) {
          history.add(earlier);
        }
      }
      final cached = previous[message.stanzaID];
      if (cached != null &&
          cached.matches(message, html) &&
          sameSources(cached._historySources, history) &&
          cached.hasCurrentHistory(byId, input.fullHtml)) {
        result[message.stanzaID] = cached;
        continue;
      }
      result[message.stanzaID] = _derive(
        message,
        html,
        history,
        input.fullHtml,
        quoteTextFor,
      );
    }
    return Map<String, EmailTimelineBody>.unmodifiable(result);
  }

  static bool _canMatchHistory(Message message, Message parent) =>
      parent.isEmailBacked &&
      !parent.retracted &&
      !parent.edited &&
      parent.error.isNone &&
      message.chatId.isNotEmpty &&
      parent.chatId == message.chatId &&
      message.deltaAccountId != null &&
      message.deltaAccountId! > 0 &&
      parent.deltaAccountId == message.deltaAccountId &&
      parent.timestamp != null &&
      message.timestamp != null &&
      parent.timestamp!.isBefore(message.timestamp!);

  static EmailTimelineBody _derive(
    Message message,
    String? sourceHtml,
    List<Message> history,
    Map<int, String> fullHtml,
    Set<String> Function(Message) quoteTextFor,
  ) {
    final html = sourceHtml == null
        ? null
        : _withHtmlQuoteAttributions(sourceHtml);
    final prepared = html == null
        ? null
        : HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
            html,
            allowRemoteImages: false,
          );
    var original = _plainBodyText(message, html: html);
    final paragraphSource = original;
    final hasPlainTextFormatting =
        html != null && _hasPlainTextFormatting(html);
    final htmlDisplayText = prepared == null
        ? null
        : _cleanText(
            HtmlContentCodec.toEmailDisplayText(
              prepared,
              includeLinkTargets: false,
            ),
            message,
            html: html,
          );
    if (prepared != null && hasPlainTextFormatting) {
      final spaced = htmlDisplayText!;
      if (original.isEmpty) {
        original = spaced;
      } else if (_comparison(original) == _comparison(spaced)) {
        original = _restoreParagraphGaps(original, spaced);
      }
    }
    if (original.isEmpty && prepared != null) {
      original = _cleanText(
        HtmlContentCodec.toPlainText(prepared),
        message,
        html: html,
      );
    }
    final historyByFirstWord = <String, Set<String>>{};
    for (final parent in history) {
      for (final candidate in quoteTextFor(parent)) {
        final firstWord = candidate.split(' ').first;
        historyByFirstWord.putIfAbsent(firstWord, () => {}).add(candidate);
      }
    }
    var expandedHtml = html != sourceHtml ? html : null;
    var expandedPreparedHtml = expandedHtml == null ? null : prepared;
    if (hasPlainTextFormatting) {
      expandedHtml =
          _withLiteralParagraphGaps(
            html,
            plainText: paragraphSource,
            fullDocument: true,
          ) ??
          expandedHtml;
      expandedPreparedHtml =
          _withLiteralParagraphGaps(prepared, plainText: paragraphSource) ??
          expandedPreparedHtml;
    }
    var collapsedHtml = html == null
        ? null
        : _foldHtml(html, historyByFirstWord);
    String? foldedHtml;
    String? htmlFoldedText;
    if (collapsedHtml != null) {
      foldedHtml = HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
        collapsedHtml,
        allowRemoteImages: false,
      );
      htmlFoldedText = _cleanText(
        HtmlContentCodec.toEmailDisplayText(
          foldedHtml,
          includeLinkTargets: false,
        ),
        message,
        html: html,
      );
      if (expandedHtml != null) {
        collapsedHtml =
            _foldHtml(expandedHtml, historyByFirstWord) ?? collapsedHtml;
      }
      if (expandedPreparedHtml != null) {
        foldedHtml =
            _foldHtml(
              expandedPreparedHtml,
              historyByFirstWord,
              fullDocument: false,
            ) ??
            foldedHtml;
      }
    }
    final htmlRanges =
        prepared != null &&
            _comparison(original) == _comparison(htmlDisplayText ?? '')
        ? _htmlQuoteRangesInPlainText(original, prepared, historyByFirstWord)
        : null;
    final plainRanges =
        htmlRanges?.folded ?? _foldingRanges(original, historyByFirstWord);
    final foldedText = _replaceRanges(original, plainRanges);
    if (html != null && collapsedHtml == null && foldedText != original) {
      collapsedHtml = _foldPlainTextQuotesInHtml(
        expandedHtml ?? html,
        original,
        plainRanges,
      );
      if (collapsedHtml != null) {
        foldedHtml = expandedPreparedHtml == null
            ? null
            : _foldPlainTextQuotesInHtml(
                expandedPreparedHtml,
                original,
                plainRanges,
                fullDocument: false,
              );
        foldedHtml ??= HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
          collapsedHtml,
          allowRemoteImages: false,
        );
      }
    }
    if (html != null && (collapsedHtml != null || plainRanges.isNotEmpty)) {
      final reorderedHtml = _moveLeadingHtmlQuoteToEnd(
        expandedHtml ?? html,
        historyByFirstWord,
        original,
        plainRanges,
      );
      if (reorderedHtml != null) {
        expandedHtml = reorderedHtml;
        expandedPreparedHtml = HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
          reorderedHtml,
          allowRemoteImages: false,
        );
        collapsedHtml = _foldHtml(reorderedHtml, historyByFirstWord);
        if (collapsedHtml == null) {
          final reorderedText = _timelineText(
            original,
            plainRanges,
            expanded: true,
          );
          collapsedHtml = _foldPlainTextQuotesInHtml(
            reorderedHtml,
            reorderedText,
            _foldingRanges(reorderedText, historyByFirstWord),
          );
        }
        if (collapsedHtml != null) {
          foldedHtml = HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
            collapsedHtml,
            allowRemoteImages: false,
          );
        }
      }
    }
    final quotedPreparedHtml = foldedHtml != null || foldedText != original
        ? _quotedDisplayHtml(
            prepared: expandedPreparedHtml ?? prepared,
            text: _timelineText(original, plainRanges, expanded: true),
            history: historyByFirstWord,
          )
        : null;
    return EmailTimelineBody._(
      source: message,
      sourceHtml: sourceHtml,
      sourceFullHtml: fullHtml[message.deltaMsgId],
      collapsedHtml: collapsedHtml,
      expandedHtml: expandedHtml,
      expandedPreparedHtml: expandedPreparedHtml,
      originalText: original,
      expandedText: _timelineText(original, plainRanges, expanded: true),
      text:
          foldedText != original ||
              htmlFoldedText == null ||
              _comparable(htmlFoldedText) == _comparable(original) ||
              _comparable(original) != _comparable(htmlDisplayText ?? '')
          ? _timelineText(original, plainRanges, expanded: false)
          : htmlFoldedText,
      preparedHtml: foldedHtml ?? expandedPreparedHtml,
      hasCollapsedHistory: foldedHtml != null || foldedText != original,
      quotedPreparedHtml: quotedPreparedHtml,
      quotedTextHtml: _plainQuoteHtml(
        original,
        plainRanges,
        htmlRanges?.levels ?? const [],
      ),
      historySources: List<Message>.unmodifiable(history),
      historyHtml: Map<int, String>.unmodifiable({
        for (final parent in history)
          if (parent.deltaMsgId != null &&
              fullHtml.containsKey(parent.deltaMsgId))
            parent.deltaMsgId!: fullHtml[parent.deltaMsgId]!,
      }),
    );
  }

  static String? _quotedDisplayHtml({
    required String? prepared,
    required String text,
    required Map<String, Set<String>> history,
  }) {
    var document = HtmlContentCodec.parseDocument(
      prepared ?? emailQuotedTextHtml(text),
    );
    var body = document.body;
    if (_EmailHtmlText.read(body) == null || body == null) return null;
    var converted = false;
    for (final quote
        in document.querySelectorAll('blockquote, li, td, th').reversed) {
      if (_EmailHtmlText.read(quote)?.nestMarkedQuotes(quote) == true) {
        converted = true;
      }
    }
    if (_EmailHtmlText.read(body)?.nestMarkedQuotes(body) == true) {
      converted = true;
    }
    if (converted || prepared == null) {
      document = HtmlContentCodec.parseDocument(
        _withHtmlQuoteAttributions(document.outerHtml),
      );
      body = document.body;
    }
    final htmlText = _EmailHtmlText.read(body);
    if (body == null || htmlText == null) return null;
    final quotes = [
      for (final entry in htmlText.quotes.entries)
        if (entry.key is dom.Element &&
            (entry.key as dom.Element).innerHtml.trim().isNotEmpty)
          entry.value,
    ]..sort((a, b) => a.start.compareTo(b.start));
    final ranges = _foldingRanges(
      htmlText.text,
      history,
      markedRanges: quotes,
      literalRanges: htmlText.literalRanges,
    );
    final unmarked = <({int start, int end})>[];
    for (final range in ranges) {
      var start = range.start;
      for (final quote in quotes) {
        if (quote.end <= start || quote.start >= range.end) continue;
        if (quote.start > start) {
          unmarked.add((start: start, end: quote.start));
        }
        if (quote.end > start) start = quote.end;
      }
      if (start < range.end) unmarked.add((start: start, end: range.end));
    }
    unmarked.removeWhere(
      (range) => htmlText.text.substring(range.start, range.end).trim().isEmpty,
    );
    if (quotes.isEmpty && unmarked.isEmpty) return null;
    if (unmarked.isNotEmpty) htmlText.wrapQuotes(body, unmarked);
    return document.outerHtml;
  }

  static String? _plainQuoteHtml(
    String text,
    List<({int start, int end})> ranges,
    List<List<({int start, int end})>> levels,
  ) {
    if (ranges.isEmpty) return null;
    final root = dom.Element.tag('div');
    final stack = [root];
    var cursor = 0;
    var nodes = 0;
    void appendText(String part) {
      if (part.isEmpty) return;
      stack.last.append(dom.Element.tag('axi-email-text')..text = part);
      nodes++;
    }

    final indices = List.filled(levels.length, 0);
    final siblingStarts = SplayTreeMap<int, int>();
    for (var level = 0; level < levels.length; level++) {
      for (final interval in levels[level].skip(1)) {
        final start = _literalLineStart(text, interval.start);
        siblingStarts.putIfAbsent(start, () => level + 1);
      }
    }
    final leading =
        ranges.length == 1 &&
        text.substring(0, ranges.first.start).trim().isEmpty &&
        text.substring(ranges.first.end).trim().isNotEmpty;
    if (leading) {
      appendText(
        text
            .substring(ranges.first.end)
            .replaceFirst(RegExp(r'^(?:[ \t]*\n)+'), ''),
      );
    }
    bool appendQuoteLines(int start, int end) {
      final lines = text.substring(start, end).split('\n');
      var offset = start;
      var pending = <String>[];
      for (final line in lines) {
        final marker = _quotePrefix.firstMatch(line);
        if (marker == null && line.trim().isEmpty && stack.length > 1) {
          pending.add(line);
          offset += line.length + 1;
          continue;
        }
        final rawPrefix = marker?.group(0);
        var depth = rawPrefix == null ? 1 : '>'.allMatches(rawPrefix).length;
        for (var i = 0; i < levels.length; i++) {
          final intervals = levels[i];
          while (indices[i] < intervals.length &&
              intervals[indices[i]].end <= offset) {
            indices[i]++;
          }
          if (indices[i] < intervals.length &&
              intervals[indices[i]].start < offset + line.length &&
              depth < i + 1) {
            depth = i + 1;
          }
        }
        if (depth > 32 || nodes > _maxParagraphNodes) return false;
        if (stack.length != depth + 1) {
          appendText(pending.join('\n'));
          pending = [];
          while (stack.length > depth + 1) {
            stack.removeLast();
          }
          while (stack.length < depth + 1) {
            final quote = dom.Element.tag('blockquote');
            stack.last.append(quote);
            stack.add(quote);
            nodes++;
          }
        }
        final lastMarker = rawPrefix?.lastIndexOf('>') ?? -1;
        var start = lastMarker + 1;
        if (lastMarker >= 0 &&
            start < line.length &&
            (line[start] == ' ' || line[start] == '\t')) {
          start++;
        }
        pending.add(line.substring(start));
        offset += line.length + 1;
      }
      appendText(pending.join('\n'));
      return true;
    }

    for (final range in ranges) {
      if (!leading) {
        appendText(
          text
              .substring(cursor, range.start)
              .replaceFirst(RegExp(r'\n(?:[ \t]*\n)?$'), ''),
        );
      }
      cursor = range.end;
      var start = range.start;
      var boundary = siblingStarts.firstKeyAfter(start);
      while (boundary != null && boundary < range.end) {
        if (!appendQuoteLines(start, boundary)) return null;
        final keep = siblingStarts[boundary]!;
        if (stack.length > keep) stack.length = keep;
        start = boundary;
        boundary = siblingStarts.firstKeyAfter(start);
      }
      if (!appendQuoteLines(start, range.end)) return null;
      stack.length = 1;
    }
    if (!leading) appendText(text.substring(cursor));
    return root.outerHtml;
  }

  static String _plainBodyText(Message message, {String? html}) {
    var text = _cleanText(message.body ?? '', message, html: html);
    if (HtmlContentCodec.containsRecognizedHtml(text)) {
      text = HtmlContentCodec.toEmailBodyDisplayText(text);
    }
    if (message.hasRfc822BodyContent &&
        HtmlContentCodec.looksLikeCssBodyText(text)) {
      return '';
    }
    return text;
  }

  static ({
    List<List<({int start, int end})>> levels,
    List<({int start, int end})> folded,
  })?
  _htmlQuoteRangesInPlainText(
    String original,
    String prepared,
    Map<String, Set<String>> history,
  ) {
    final document = HtmlContentCodec.parseDocument(prepared);
    final htmlText = _EmailHtmlText.read(document.body);
    if (htmlText == null) return null;
    final plainWords = _comparisonWords(original);
    final htmlWords = _comparisonWords(htmlText.text);
    if (htmlWords.length < plainWords.length) return null;
    final marked = _mapQuoteRanges(
      htmlWords,
      plainWords,
      _foldingRanges(
        htmlText.text,
        const {},
        markedRanges: htmlText.blockQuotes,
        literalRanges: htmlText.literalRanges,
      ),
    );
    if (marked == null) return null;
    final folded = _mapQuoteRanges(
      htmlWords,
      plainWords,
      _foldingRanges(
        htmlText.text,
        history,
        markedRanges: htmlText.blockQuotes,
        literalRanges: htmlText.literalRanges,
      ),
    );
    if (folded == null) return null;
    final literals =
        _mapQuoteRanges(htmlWords, plainWords, htmlText.literalRanges) ??
        const [];
    final levels = <int, List<({int start, int end})>>{};
    for (final entry in htmlText.quotes.entries) {
      var depth = 1;
      for (
        var parent = entry.key.parent;
        parent != null;
        parent = parent.parent
      ) {
        if (parent.localName == 'blockquote') depth++;
      }
      (levels[depth] ??= []).add(entry.value);
    }
    return (
      levels: [
        for (var depth = 1; depth <= levels.length; depth++)
          _includeQuoteAttributions(
            original,
            _mapQuoteRanges(
                  htmlWords,
                  plainWords,
                  levels[depth]!..sort((a, b) => a.start.compareTo(b.start)),
                ) ??
                [],
          ),
      ],
      folded: _foldingRanges(
        original,
        history,
        markedRanges: marked,
        additionalRanges: folded,
        literalRanges: [
          for (final r in literals)
            (start: _literalLineStart(original, r.start), end: r.end),
        ],
      ),
    );
  }

  static int _literalLineStart(String text, int start) {
    final line = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    return RegExp(r'^[ \t>]*$').hasMatch(text.substring(line, start))
        ? line
        : start;
  }

  static String? _foldPlainTextQuotesInHtml(
    String html,
    String original,
    List<({int start, int end})> plainRanges, {
    bool fullDocument = true,
  }) {
    final document = HtmlContentCodec.parseDocument(html);
    final htmlText = _EmailHtmlText.read(document.body);
    if (htmlText == null) return null;
    final plainWords = _comparisonWords(original);
    final htmlWords = _comparisonWords(htmlText.text);
    if (htmlWords.length < plainWords.length) return null;
    final ranges = _mapQuoteRanges(plainWords, htmlWords, plainRanges);
    if (ranges == null || ranges.isEmpty) return null;
    htmlText.fold(_mergeRanges(htmlText.text, ranges));
    return fullDocument ? document.outerHtml : document.body?.innerHtml;
  }

  static List<({int start, int end})>? _mapQuoteRanges(
    List<RegExpMatch> sourceWords,
    List<RegExpMatch> targetWords,
    List<({int start, int end})> sourceRanges,
  ) {
    if (sourceWords.isEmpty || targetWords.isEmpty) return null;
    final difference = sourceWords.length - targetWords.length;
    final sourceOffset = difference > 0 ? difference : 0;
    final targetOffset = difference < 0 ? -difference : 0;
    for (var index = sourceOffset; index < sourceWords.length; index++) {
      if (sourceWords[index].group(0) !=
          targetWords[index - sourceOffset + targetOffset].group(0)) {
        return null;
      }
    }
    final ranges = <({int start, int end})>[];
    var wordIndex = sourceOffset;
    for (final range in sourceRanges) {
      while (wordIndex < sourceWords.length &&
          sourceWords[wordIndex].end <= range.start) {
        wordIndex++;
      }
      final first = wordIndex;
      while (wordIndex < sourceWords.length &&
          sourceWords[wordIndex].start < range.end) {
        wordIndex++;
      }
      if (first < wordIndex) {
        ranges.add((
          start: targetWords[first - sourceOffset + targetOffset].start,
          end: targetWords[wordIndex - sourceOffset + targetOffset - 1].end,
        ));
      }
    }
    return ranges;
  }

  static String _withHtmlQuoteAttributions(String html) {
    final document = HtmlContentCodec.parseDocument(html);
    var changed = false;
    final parents = {
      for (final quote in document.querySelectorAll('blockquote'))
        ?quote.parentNode,
    };
    for (final parent in parents) {
      dom.Element? attribution;
      dom.Element? separator;
      for (final node in parent.nodes.toList()) {
        if (node is dom.Text && node.text.trim().isEmpty ||
            node is dom.Comment) {
          continue;
        }
        if (node is dom.Element && node.localName == 'br') {
          separator = node;
          continue;
        }
        if (node is dom.Element &&
            node.localName == 'blockquote' &&
            node.innerHtml.trim().isNotEmpty &&
            attribution != null) {
          if (attribution.classes.any(
            const {'gmail_attr', 'moz-cite-prefix'}.contains,
          )) {
            final first = node.nodes
                .where(
                  (child) =>
                      child is! dom.Comment &&
                      (child is! dom.Text || child.text.trim().isNotEmpty),
                )
                .firstOrNull;
            if (first is! dom.Element || first.localName != 'br') {
              node.nodes.insert(0, separator ?? dom.Element.tag('br'));
            }
            node.nodes.insert(0, attribution);
            changed = true;
          } else {
            node.nodes.insert(0, separator ?? dom.Element.tag('br'));
            node.nodes.insert(0, attribution);
            changed = true;
          }
        }
        separator = null;
        attribution =
            node is dom.Element &&
                node.localName != 'blockquote' &&
                (node.classes.any(
                      const {'gmail_attr', 'moz-cite-prefix'}.contains,
                    ) ||
                    isEmailQuoteAttribution(node.text.trim()))
            ? node
            : null;
      }
    }
    return changed ? document.outerHtml : html;
  }

  static String? _foldHtml(
    String html,
    Map<String, Set<String>> history, {
    bool fullDocument = true,
  }) {
    final document = HtmlContentCodec.parseDocument(html);
    final quotePlaceholders = <dom.Node>[];
    var foldedQuote = false;
    for (final quote in document.querySelectorAll('blockquote')) {
      var parent = quote.parentNode;
      while (parent != null &&
          !(parent is dom.Element && parent.localName == 'blockquote')) {
        parent = parent.parentNode;
      }
      if (parent != null) continue;
      if (quote.innerHtml.trim().isEmpty) continue;
      final placeholder = dom.Element.tag('div')..text = '…';
      quotePlaceholders.add(placeholder.nodes.single);
      quote.replaceWith(placeholder);
      foldedQuote = true;
    }
    final htmlText = _EmailHtmlText.read(document.body);
    if (htmlText != null) {
      final placeholderRanges = [
        for (final placeholder in quotePlaceholders)
          ?htmlText.offsets[placeholder],
      ];
      final ranges = _foldingRanges(
        htmlText.text,
        history,
        markedRanges: placeholderRanges,
        literalRanges: htmlText.literalRanges,
      );
      if (ranges.isNotEmpty) {
        htmlText.fold(ranges);
        foldedQuote = true;
      }
    }
    if (!foldedQuote) return null;
    return fullDocument ? document.outerHtml : document.body?.innerHtml;
  }

  static String _cleanText(String body, Message message, {String? html}) {
    final normalized = _normalizeLineEndings(body);
    final forwarded =
        message.isForwarded ||
            syntheticForwardDisplaySenderLabel(
                  subjectLabel: message.subject,
                  emailMarkerPresent: hasSyntheticForwardHtmlMarker(html: html),
                ) !=
                null ||
            hasForwardedBodyHeader(normalized)
        ? splitForwardedBodyContent(normalized, decodeQuotedPrintable: false)
        : (subject: null, body: normalized);
    return forwarded.body.trim();
  }

  static String _normalizeLineEndings(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  static String _comparable(String text) =>
      text.replaceAll(_whitespace, ' ').trim();

  static bool _hasPlainTextFormatting(String html) {
    if (HtmlContentCodec.isPlainTextHtml(html)) return true;
    final document = HtmlContentCodec.parseDocument(html);
    final preformatted = document.querySelectorAll('pre, blockquote');
    if (preformatted.isEmpty) return false;
    for (final pre in preformatted) {
      pre.replaceWith(
        dom.Element.tag('div')
          ..attributes.addAll(pre.attributes)
          ..nodes.addAll(pre.nodes.toList()),
      );
    }
    return HtmlContentCodec.isPlainTextHtml(document.outerHtml);
  }

  static String? _withLiteralParagraphGaps(
    String? prepared, {
    required String plainText,
    bool fullDocument = false,
  }) {
    if (prepared == null) {
      return null;
    }
    final document = HtmlContentCodec.parseDocument(prepared);
    final body = document.body;
    if (body == null) return null;
    final htmlText = _EmailHtmlText.read(body);
    final htmlWords = htmlText == null
        ? const <RegExpMatch>[]
        : _words.allMatches(htmlText.text).toList();
    final plainGaps = <int>{};
    if (htmlText != null &&
        _comparable(htmlText.text) == _comparable(plainText)) {
      final words = _words.allMatches(plainText).toList();
      for (var i = 1; i < words.length; i++) {
        if (_paragraphGap.hasMatch(
          plainText.substring(words[i - 1].end, words[i].start),
        )) {
          plainGaps.add(i);
        }
      }
    }
    final pending = body.nodes.toList();
    var changed = false;
    var visitedNodes = 0;
    var addedNodes = 0;
    while (pending.isNotEmpty) {
      if (++visitedNodes > _maxParagraphNodes) return null;
      final node = pending.removeLast();
      if (node is! dom.Text) {
        if (node is dom.Element &&
            const {
              'pre',
              'code',
              'style',
              'script',
              'textarea',
              'template',
            }.contains(node.localName)) {
          continue;
        }
        pending.addAll(node.nodes);
        continue;
      }
      final text = node.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      if (!_paragraphGap.hasMatch(text)) continue;
      if (text.trim().isEmpty) {
        final offset = htmlText?.offsets[node];
        if (offset == null) continue;
        final nextWord = htmlWords.indexWhere(
          (word) => word.start >= offset.end,
        );
        if (nextWord <= 0 || !plainGaps.contains(nextWord)) {
          continue;
        }
        if (_paragraphGap.hasMatch(
              htmlText!.text.substring(
                htmlWords[nextWord - 1].end,
                offset.start,
              ),
            ) ||
            _paragraphGap.hasMatch(
              htmlText.text.substring(offset.end, htmlWords[nextWord].start),
            )) {
          continue;
        }
      }
      final span = dom.Element.tag('span');
      addedNodes++;
      var cursor = 0;
      for (final gap in _paragraphGap.allMatches(text)) {
        span.nodes.add(dom.Text(text.substring(cursor, gap.start)));
        if (++addedNodes > _maxParagraphNodes) return null;
        for (final character in text.substring(gap.start, gap.end).split('')) {
          if (character == '\n') {
            if (++addedNodes > _maxParagraphNodes) return null;
            span.nodes.add(dom.Element.tag('br'));
          }
        }
        cursor = gap.end;
      }
      span.nodes.add(dom.Text(text.substring(cursor)));
      node.replaceWith(span);
      changed = true;
    }
    return changed
        ? (fullDocument ? document.outerHtml : body.innerHtml)
        : null;
  }

  static String _restoreParagraphGaps(String original, String spaced) {
    final originalWords = _comparisonWords(original);
    final spacedWords = _comparisonWords(spaced);
    if (originalWords.length != spacedWords.length) return original;
    final result = StringBuffer();
    var cursor = 0;
    for (var index = 1; index < originalWords.length; index++) {
      final start = originalWords[index - 1].end;
      final end = originalWords[index].start;
      final existing = original.substring(start, end);
      final proposed = spaced.substring(
        spacedWords[index - 1].end,
        spacedWords[index].start,
      );
      result
        ..write(original.substring(cursor, start))
        ..write(
          !existing.contains('\n\n') &&
                  proposed.contains('\n\n') &&
                  !_quotePrefix.hasMatch(existing)
              ? '\n\n'
              : existing,
        );
      cursor = end;
    }
    return (result..write(original.substring(cursor))).toString();
  }

  static String _comparison(String text) =>
      _comparable(text.replaceAll(_quotePrefix, ''));

  static List<RegExpMatch> _comparisonWords(String text) => _words
      .allMatches(
        text.replaceAllMapped(
          _quotePrefix,
          (match) => ' ' * match.group(0)!.length,
        ),
      )
      .toList();

  static List<({int start, int end})> _paragraphs(String text) {
    final result = <({int start, int end})>[];
    var start = 0;
    void add(int end) {
      final section = text.substring(start, end);
      final words = _words.allMatches(section);
      if (words.isNotEmpty) {
        result.add((
          start: start + words.first.start,
          end: start + words.last.end,
        ));
      }
    }

    for (final gap in _paragraphGap.allMatches(text)) {
      add(gap.start);
      start = gap.end;
    }
    add(text.length);
    return result;
  }

  static List<({int start, int end})> _foldingRanges(
    String text,
    Map<String, Set<String>> history, {
    List<({int start, int end})> markedRanges = const [],
    List<({int start, int end})> additionalRanges = const [],
    List<({int start, int end})> literalRanges = const [],
  }) {
    final marked = [
      ...markedRanges,
      for (final match in _markedQuote.allMatches(text))
        if (!literalRanges.any((range) {
          final marker = match.start + match.group(1)!.length;
          return marker >= range.start && marker < range.end;
        }))
          (start: match.start, end: match.end),
    ];
    if (history.isEmpty && additionalRanges.isEmpty) {
      return _mergeRanges(text, _includeQuoteAttributions(text, marked));
    }
    final candidates = <({int start, int end})>[];
    final paragraphs = _paragraphs(text);
    final normalized = StringBuffer();
    final starts = <({int normalized, int source, String firstWord})>[];
    final ends = <int, int>{};
    for (final paragraph in paragraphs) {
      final comparison = _comparison(
        text.substring(paragraph.start, paragraph.end),
      );
      if (comparison.isEmpty) continue;
      if (normalized.isNotEmpty) normalized.write(' ');
      starts.add((
        normalized: normalized.length,
        source: paragraph.start,
        firstWord: comparison.split(' ').first,
      ));
      normalized.write(comparison);
      ends[normalized.length] = paragraph.end;
    }
    final comparable = normalized.toString();
    for (final start in starts) {
      for (final candidate in history[start.firstWord] ?? const <String>{}) {
        final end = ends[start.normalized + candidate.length];
        if (end != null && comparable.startsWith(candidate, start.normalized)) {
          candidates.add((start: start.source, end: end));
        }
      }
    }
    candidates.sort((a, b) => (b.end - b.start).compareTo(a.end - a.start));
    final matches = SplayTreeMap<int, int>();
    for (final candidate in candidates) {
      final previous = matches.lastKeyBefore(candidate.end);
      if (previous == null || matches[previous]! <= candidate.start) {
        matches[candidate.start] = candidate.end;
      }
    }
    final ranges = _mergeRanges(
      text,
      _includeQuoteAttributions(text, [
        ...marked,
        ...additionalRanges,
        for (final match in matches.entries)
          (start: match.key, end: match.value),
      ]),
    );
    if (_replaceRanges(text, ranges, replacement: '').trim().isEmpty) {
      return _mergeRanges(text, _includeQuoteAttributions(text, marked));
    }
    return ranges;
  }

  static List<({int start, int end})> _includeQuoteAttributions(
    String text,
    List<({int start, int end})> ranges,
  ) {
    if (ranges.isEmpty) return ranges;
    final attributions = <({int start, int headerEnd, int whitespaceEnd})>[];
    for (final match in RegExp(r'[^\n]+').allMatches(text)) {
      final line = match.group(0)!;
      if (!isEmailQuoteAttribution(line.trim())) continue;
      var whitespaceEnd = match.end;
      while (whitespaceEnd < text.length &&
          const {0x20, 0x09, 0x0a}.contains(text.codeUnitAt(whitespaceEnd))) {
        whitespaceEnd++;
      }
      attributions.add((
        start: match.start + line.length - line.trimLeft().length,
        headerEnd: match.start + line.trimRight().length,
        whitespaceEnd: whitespaceEnd,
      ));
    }
    if (attributions.isEmpty) return ranges;
    ranges.sort((a, b) => a.start.compareTo(b.start));
    final result = <({int start, int end})>[];
    var attributionIndex = 0;
    for (final range in ranges) {
      while (attributionIndex < attributions.length &&
          attributions[attributionIndex].whitespaceEnd < range.start) {
        attributionIndex++;
      }
      if (attributionIndex == attributions.length ||
          range.start < attributions[attributionIndex].headerEnd) {
        result.add(range);
        continue;
      }
      result.add((start: attributions[attributionIndex].start, end: range.end));
    }
    return result;
  }

  static String _timelineText(
    String text,
    List<({int start, int end})> ranges, {
    required bool expanded,
  }) {
    if (ranges.length != 1 ||
        text.substring(0, ranges.first.start).trim().isNotEmpty ||
        text.substring(ranges.first.end).trim().isEmpty) {
      return expanded ? text : _replaceRanges(text, ranges);
    }
    final leading = ranges.first;
    final reply = text
        .substring(leading.end)
        .replaceFirst(RegExp(r'^(?:[ \t]*\n)+'), '');
    return '$reply\n\n${expanded ? text.substring(0, leading.end).trim() : '…'}';
  }

  static String? _moveLeadingHtmlQuoteToEnd(
    String html,
    Map<String, Set<String>> history,
    String plainText,
    List<({int start, int end})> plainRanges,
  ) {
    final document = HtmlContentCodec.parseDocument(html);
    final body = document.body;
    final htmlText = _EmailHtmlText.read(body);
    if (body == null || htmlText == null) return null;
    final ranges = _foldingRanges(
      htmlText.text,
      history,
      markedRanges: htmlText.blockQuotes,
      literalRanges: htmlText.literalRanges,
      additionalRanges:
          _mapQuoteRanges(
            _comparisonWords(plainText),
            _comparisonWords(htmlText.text),
            plainRanges,
          ) ??
          const [],
    );
    if (ranges.length != 1 ||
        htmlText.text.substring(0, ranges.first.start).trim().isNotEmpty ||
        htmlText.text.substring(ranges.first.end).trim().isEmpty) {
      return null;
    }
    final range = ranges.single;
    dom.Node? extract(dom.Node node) {
      if (htmlText.quotes[node] case final quote?
          when range.start <= quote.start && range.end >= quote.end) {
        return node..remove();
      }
      final offset = htmlText.offsets[node];
      if (offset != null) {
        final start = range.start > offset.start ? range.start : offset.start;
        final end = range.end < offset.end ? range.end : offset.end;
        if (start >= end) return null;
        if (node is dom.Text) {
          final from = start - offset.start;
          final to = end - offset.start;
          final moved = dom.Text(node.text.substring(from, to));
          node.text = node.text.substring(0, from) + node.text.substring(to);
          if (node.text.isEmpty) node.remove();
          return moved;
        }
        return node..remove();
      }
      if (node is! dom.Element) return null;
      final moved = node.clone(false);
      for (final child in node.nodes.toList()) {
        if (extract(child) case final quoted?) moved.nodes.add(quoted);
      }
      if (moved.nodes.isEmpty) return null;
      if (node.nodes.isEmpty) node.remove();
      return moved;
    }

    final quoted = dom.Element.tag('div');
    for (final child in body.nodes.toList()) {
      if (extract(child) case final moved?) quoted.nodes.add(moved);
    }
    if (quoted.nodes.isEmpty) return null;
    body.nodes.add(quoted);
    return document.outerHtml;
  }

  static List<({int start, int end})> _mergeRanges(
    String text,
    List<({int start, int end})> ranges,
  ) {
    ranges.sort((a, b) => a.start.compareTo(b.start));
    final result = <({int start, int end})>[];
    for (final range in ranges) {
      if (result.isEmpty) {
        result.add(range);
        continue;
      }
      final last = result.last;
      if (range.start <= last.end ||
          text.substring(last.end, range.start).trim().isEmpty) {
        result[result.length - 1] = (
          start: last.start,
          end: range.end > last.end ? range.end : last.end,
        );
      } else {
        result.add(range);
      }
    }
    return result;
  }

  static String _replaceRanges(
    String text,
    List<({int start, int end})> ranges, {
    String replacement = '…',
  }) {
    final result = StringBuffer();
    var cursor = 0;
    for (final range in ranges) {
      result
        ..write(text.substring(cursor, range.start))
        ..write(replacement);
      cursor = range.end;
    }
    return (result..write(text.substring(cursor))).toString();
  }
}

final class _EmailHtmlText {
  const _EmailHtmlText(
    this.text,
    this.offsets,
    this.quotes,
    this.literalRanges,
  );

  static const int _maxDepth = 40;

  final String text;
  final Map<dom.Node, ({int start, int end})> offsets;
  final Map<dom.Node, ({int start, int end})> quotes;

  final List<({int start, int end})> literalRanges;

  List<({int start, int end})> get blockQuotes => quotes.values.toList();

  static _EmailHtmlText? read(dom.Node? root) {
    if (root == null) return null;
    final text = StringBuffer();
    final offsets = <dom.Node, ({int start, int end})>{};
    final quotes = <dom.Node, ({int start, int end})>{};
    final literals = <({int start, int end})>[];
    var visited = 0;
    bool visit(dom.Node node, int depth) {
      if (++visited > EmailTimelineBody._maxParagraphNodes ||
          depth > _maxDepth) {
        return false;
      }
      if (node is dom.Text) {
        final start = text.length;
        text.write(node.text);
        offsets[node] = (start: start, end: text.length);
        return true;
      }
      if (node is dom.Element) {
        if (const {
          'head',
          'style',
          'script',
          'template',
        }.contains(node.localName)) {
          return true;
        }
        if (node.localName == 'br') {
          final start = text.length;
          text.write('\n');
          offsets[node] = (start: start, end: text.length);
          return true;
        }
      }
      final block =
          node is dom.Element &&
          (HtmlContentCodec.isBlockTagForText(node.localName) ||
              node.localName == 'td' ||
              node.localName == 'th');
      if (block) text.write('\n\n');
      final start = text.length;
      for (final child in node.nodes) {
        if (!visit(child, depth + 1)) return false;
      }
      if (node is dom.Element &&
          (node.localName == 'pre' || node.localName == 'code')) {
        literals.add((start: start, end: text.length));
      }
      if (node is dom.Element && node.localName == 'blockquote') {
        quotes[node] = (start: start, end: text.length);
      }
      if (block) text.write('\n\n');
      return true;
    }

    return visit(root, 0)
        ? _EmailHtmlText(text.toString(), offsets, quotes, literals)
        : null;
  }

  void fold(List<({int start, int end})> ranges) {
    var rangeIndex = 0;
    for (final entry in offsets.entries) {
      final node = entry.key;
      final offset = entry.value;
      while (rangeIndex < ranges.length &&
          ranges[rangeIndex].end <= offset.start) {
        rangeIndex++;
      }
      if (rangeIndex == ranges.length) break;
      if (ranges[rangeIndex].start >= offset.end) {
        continue;
      }
      if (node is dom.Text) {
        final result = StringBuffer();
        var cursor = 0;
        for (
          var index = rangeIndex;
          index < ranges.length && ranges[index].start < offset.end;
          index++
        ) {
          final range = ranges[index];
          final start = range.start > offset.start
              ? range.start - offset.start
              : 0;
          final end = range.end < offset.end
              ? range.end - offset.start
              : offset.end - offset.start;
          result.write(node.text.substring(cursor, start));
          if (range.start >= offset.start) {
            result.write('…');
          }
          cursor = end;
        }
        result.write(node.text.substring(cursor));
        if (result.isNotEmpty) {
          node.text = result.toString();
          continue;
        }
      }
      var parent = node.parentNode;
      node.remove();
      while (parent is dom.Element &&
          parent.localName != 'body' &&
          parent.nodes.every(
            (child) => child is dom.Text && child.text.trim().isEmpty,
          )) {
        final next = parent.parentNode;
        parent.remove();
        parent = next;
      }
    }
  }

  bool nestMarkedQuotes(dom.Element body) {
    final existing = [
      ...literalRanges,
      for (final entry in quotes.entries)
        if (entry.key != body) entry.value,
    ];
    final ranges = <({int start, int end})>[];
    final prefixes = <({int start, int end})>[];
    final starts = <int>[];
    int? previousEnd;
    void closeTo(int depth, int end) {
      while (starts.length > depth) {
        ranges.add((start: starts.removeLast(), end: end));
      }
    }

    for (final prefix in EmailTimelineBody._quotePrefix.allMatches(text)) {
      if (existing.any(
        (range) => prefix.start >= range.start && prefix.end <= range.end,
      )) {
        continue;
      }
      final depth = prefix
          .group(0)!
          .codeUnits
          .where((unit) => unit == 0x3e)
          .length;
      if (depth > _maxDepth) return false;
      if (previousEnd != null &&
          text.substring(previousEnd, prefix.start).trim().isNotEmpty) {
        closeTo(0, previousEnd);
      }
      closeTo(depth, prefix.start);
      while (starts.length < depth) {
        starts.add(prefix.start);
      }
      var contentStart = prefix.start + prefix.group(0)!.lastIndexOf('>') + 1;
      if (contentStart < prefix.end) contentStart++;
      prefixes.add((start: prefix.start, end: contentStart));
      final newline = text.indexOf('\n', prefix.end);
      previousEnd = newline < 0 ? text.length : newline;
    }
    if (previousEnd == null) return false;
    closeTo(0, previousEnd);
    wrapQuotes(body, ranges, removedRanges: prefixes);
    return true;
  }

  void wrapQuotes(
    dom.Element body,
    List<({int start, int end})> ranges, {
    List<({int start, int end})> removedRanges = const [],
  }) {
    final ordered = ranges.toList()
      ..sort((a, b) {
        final start = a.start.compareTo(b.start);
        return start == 0 ? b.end.compareTo(a.end) : start;
      });
    final boundaries = {
      for (final range in ordered) ...[range.start, range.end],
      for (final range in removedRanges) ...[range.start, range.end],
    }.toList()..sort();
    var position = 0;
    var removalIndex = 0;
    int segmentAt(int offset) {
      var low = 0;
      var high = boundaries.length;
      while (low < high) {
        final middle = (low + high) ~/ 2;
        if (boundaries[middle] <= offset) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      return low;
    }

    Map<int, List<dom.Node>> partition(dom.Node node) {
      final offset = offsets[node];
      if (node is dom.Text && offset != null) {
        final result = <int, List<dom.Node>>{};
        var start = offset.start;
        while (start < offset.end) {
          final segment = segmentAt(start);
          final end =
              segment < boundaries.length && boundaries[segment] < offset.end
              ? boundaries[segment]
              : offset.end;
          while (removalIndex < removedRanges.length &&
              removedRanges[removalIndex].end <= start) {
            removalIndex++;
          }
          if (removalIndex == removedRanges.length ||
              start < removedRanges[removalIndex].start ||
              end > removedRanges[removalIndex].end) {
            result[segment] = [
              dom.Text(
                node.text.substring(start - offset.start, end - offset.start),
              ),
            ];
          }
          start = end;
        }
        position = offset.end;
        if (result.isEmpty) {
          result[segmentAt(offset.end)] = [dom.Text('')];
        }
        return result;
      }
      if (offset != null) {
        position = offset.end;
        return {
          segmentAt(offset.start): [node.clone(true)],
        };
      }
      if (node is! dom.Element || node.nodes.isEmpty) {
        return {
          segmentAt(position): [node.clone(true)],
        };
      }
      final children = <int, List<dom.Node>>{};
      for (final child in node.nodes) {
        for (final entry in partition(child).entries) {
          children.putIfAbsent(entry.key, () => []).addAll(entry.value);
        }
      }
      return {
        for (final entry in children.entries)
          entry.key: [node.clone(false)..nodes.addAll(entry.value)],
      };
    }

    final segments = <int, List<dom.Node>>{};
    for (final child in body.nodes) {
      for (final entry in partition(child).entries) {
        segments.putIfAbsent(entry.key, () => []).addAll(entry.value);
      }
    }
    final result = <dom.Node>[];
    final stack = <({int end, dom.Element quote})>[];
    var nextRange = 0;
    for (final entry in segments.entries) {
      final start = entry.key == 0 ? 0 : boundaries[entry.key - 1];
      while (stack.isNotEmpty && stack.last.end <= start) {
        stack.removeLast();
      }
      while (nextRange < ordered.length && ordered[nextRange].start <= start) {
        final range = ordered[nextRange++];
        if (range.end <= start) continue;
        final quote = dom.Element.tag('blockquote');
        (stack.isEmpty ? result : stack.last.quote.nodes).add(quote);
        stack.add((end: range.end, quote: quote));
      }
      (stack.isEmpty ? result : stack.last.quote.nodes).addAll(entry.value);
    }
    body.nodes
      ..clear()
      ..addAll(result);
  }
}
