// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:collection';

import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/email/util/synthetic_forward_html.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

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
    r'^[ \t]*>[^\n]*(?:\n[ \t]*>[^\n]*)*',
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
            final document = html_parser.parse(html);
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
    String? html,
    List<Message> history,
    Map<int, String> fullHtml,
    Set<String> Function(Message) quoteTextFor,
  ) {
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
    final expandedHtml = hasPlainTextFormatting
        ? _withLiteralParagraphGaps(
            html,
            plainText: paragraphSource,
            fullDocument: true,
          )
        : null;
    final expandedPreparedHtml = hasPlainTextFormatting
        ? _withLiteralParagraphGaps(prepared, plainText: paragraphSource)
        : null;
    final htmlQuotes = <String>[];
    var collapsedHtml = html == null
        ? null
        : _foldHtml(html, historyByFirstWord, quotedText: htmlQuotes);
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
        htmlQuotes.isNotEmpty &&
            _comparison(original) == _comparison(htmlDisplayText ?? '')
        ? _htmlQuoteRangesInPlainText(original, prepared!, historyByFirstWord)
        : null;
    final plainRanges = _foldingRanges(
      original,
      historyByFirstWord,
      markedRanges: htmlRanges?.marked ?? const [],
      additionalRanges: htmlRanges?.folded ?? const [],
    );
    final foldedText = _replaceRanges(original, plainRanges);
    final supplementalQuotes = <String>[];
    if (foldedText == original &&
        htmlQuotes.isNotEmpty &&
        _comparison(original) != _comparison(htmlDisplayText ?? '')) {
      final existingText = ' ${_comparison(original)} ';
      final addedQuotes = <String>{};
      for (final quote in htmlQuotes) {
        final comparison = _comparison(quote);
        if (comparison.isNotEmpty &&
            !existingText.contains(' $comparison ') &&
            addedQuotes.add(comparison)) {
          supplementalQuotes.add(quote);
        }
      }
    }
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
    return EmailTimelineBody._(
      source: message,
      sourceHtml: html,
      sourceFullHtml: fullHtml[message.deltaMsgId],
      collapsedHtml: collapsedHtml,
      expandedHtml: expandedHtml,
      expandedPreparedHtml: expandedPreparedHtml,
      originalText: original,
      expandedText: [
        original,
        ...supplementalQuotes,
      ].where((text) => text.isNotEmpty).join('\n\n'),
      text:
          foldedText != original ||
              htmlFoldedText == null ||
              _comparable(htmlFoldedText) == _comparable(original) ||
              _comparable(original) != _comparable(htmlDisplayText ?? '')
          ? foldedText
          : htmlFoldedText,
      preparedHtml: foldedHtml ?? expandedPreparedHtml,
      hasCollapsedHistory: foldedHtml != null || foldedText != original,
      historySources: List<Message>.unmodifiable(history),
      historyHtml: Map<int, String>.unmodifiable({
        for (final parent in history)
          if (parent.deltaMsgId != null &&
              fullHtml.containsKey(parent.deltaMsgId))
            parent.deltaMsgId!: fullHtml[parent.deltaMsgId]!,
      }),
    );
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
    List<({int start, int end})> marked,
    List<({int start, int end})> folded,
  })?
  _htmlQuoteRangesInPlainText(
    String original,
    String prepared,
    Map<String, Set<String>> history,
  ) {
    final document = html_parser.parse(prepared);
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
      ),
    );
    if (folded == null) return null;
    return (
      marked: _mergeRanges(original, marked),
      folded: _mergeRanges(original, folded),
    );
  }

  static String? _foldPlainTextQuotesInHtml(
    String html,
    String original,
    List<({int start, int end})> plainRanges, {
    bool fullDocument = true,
  }) {
    final document = html_parser.parse(html);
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

  static String? _foldHtml(
    String html,
    Map<String, Set<String>> history, {
    bool fullDocument = true,
    List<String>? quotedText,
  }) {
    final document = html_parser.parse(html);
    final blockQuotes = <dom.Node, String>{};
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
      if (quotedText != null) {
        final text = HtmlContentCodec.toEmailDisplayText(
          HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
            quote.outerHtml,
            allowRemoteImages: false,
          ),
          includeLinkTargets: false,
        ).trim();
        if (text.isNotEmpty) blockQuotes[placeholder.nodes.single] = text;
      }
      quote.replaceWith(placeholder);
      foldedQuote = true;
    }
    final htmlText = _EmailHtmlText.read(document.body);
    if (htmlText != null) {
      final ranges = _foldingRanges(
        htmlText.text,
        history,
        alreadyFoldedRanges: [
          for (final placeholder in quotePlaceholders)
            ?htmlText.offsets[placeholder],
        ],
      );
      if (quotedText != null) {
        final excerpts = <({int start, String text})>[
          for (final entry in blockQuotes.entries)
            if (htmlText.offsets[entry.key] case final offset?)
              (start: offset.start, text: entry.value),
          for (final range in ranges)
            (
              start: range.start,
              text: htmlText.text.substring(range.start, range.end).trim(),
            ),
        ]..sort((a, b) => a.start.compareTo(b.start));
        quotedText.addAll(excerpts.map((excerpt) => excerpt.text));
      }
      if (ranges.isNotEmpty) {
        htmlText.fold(ranges);
        foldedQuote = true;
      }
    } else {
      quotedText?.addAll(blockQuotes.values);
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
    final forwardedSubject = forwarded.subject;
    final displaySubject =
        forwardedSubject != null && forwardedSubject.trim().isNotEmpty
        ? forwardedSubject
        : message.subject;
    if (displaySubject == null || displaySubject.trim().isEmpty) {
      return forwarded.body.trim();
    }
    return ChatSubjectCodec.stripRepeatedSubject(
      body: forwarded.body,
      subject: displaySubject,
    ).trim();
  }

  static String _normalizeLineEndings(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  static String _comparable(String text) =>
      text.replaceAll(_whitespace, ' ').trim();

  static bool _hasPlainTextFormatting(String html) {
    if (HtmlContentCodec.isPlainTextHtml(html)) return true;
    final document = html_parser.parse(html);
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
    final document = html_parser.parse(prepared);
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
    List<({int start, int end})> alreadyFoldedRanges = const [],
  }) {
    final marked = [
      ...markedRanges,
      for (final match in _markedQuote.allMatches(text))
        (start: match.start, end: match.end),
    ];
    if (history.isEmpty && additionalRanges.isEmpty) {
      return _mergeRanges(text, marked);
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
    final ranges = _mergeRanges(text, [
      ...marked,
      ...additionalRanges,
      for (final match in matches.entries) (start: match.key, end: match.value),
    ]);
    if (_replaceRanges(
      text,
      alreadyFoldedRanges.isEmpty
          ? ranges
          : _mergeRanges(text, [...ranges, ...alreadyFoldedRanges]),
      replacement: '',
    ).trim().isEmpty) {
      return _mergeRanges(text, marked);
    }
    return ranges;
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
  const _EmailHtmlText(this.text, this.offsets, this.blockQuotes);

  final String text;
  final Map<dom.Node, ({int start, int end})> offsets;
  final List<({int start, int end})> blockQuotes;

  static _EmailHtmlText? read(dom.Node? root) {
    if (root == null) return null;
    final text = StringBuffer();
    final offsets = <dom.Node, ({int start, int end})>{};
    final blockQuotes = <({int start, int end})>[];
    var visited = 0;
    bool visit(dom.Node node, int depth) {
      if (++visited > EmailTimelineBody._maxParagraphNodes || depth > 40) {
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
      if (node is dom.Element && node.localName == 'blockquote') {
        blockQuotes.add((start: start, end: text.length));
      }
      if (block) text.write('\n\n');
      return true;
    }

    return visit(root, 0)
        ? _EmailHtmlText(text.toString(), offsets, blockQuotes)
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
}
