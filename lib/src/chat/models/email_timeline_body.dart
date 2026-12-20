// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/email/util/synthetic_forward_html.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:html/dom.dart' as dom;

enum EmailHtmlAvailability {
  absent,
  unchecked,
  available;

  static EmailHtmlAvailability inspect(String? html) {
    final derivation = emailHtmlDerivationForBody(html);
    if (derivation == null) return absent;
    if (derivation.hasBodyContent) return available;
    return derivation.exceededBudget ? unchecked : absent;
  }
}

final class EmailTimelineBody {
  const EmailTimelineBody._({
    required this.source,
    required this.sourceHtml,
    required this.originalHtmlDerivation,
    required this.originalHtmlAvailability,
    required this.rfcBody,
    required bool rfcBodyTimedOut,
    required this.originalText,
    required this.expandedText,
    required this.text,
    required this.preparedHtml,
    required this.selectedDisplayHtml,
    required this.hasForwardEnvelope,
    required this.quotedPreparedHtml,
    required this.quotedTextHtml,
    required String? sourceFullHtml,
  }) : _sourceFullHtml = sourceFullHtml,
       _rfcBodyTimedOut = rfcBodyTimedOut;

  final Message source;
  final String? sourceHtml;
  final EmailHtmlDerivation? originalHtmlDerivation;
  final EmailHtmlAvailability originalHtmlAvailability;
  final ({String text, bool complete}) rfcBody;
  final bool _rfcBodyTimedOut;
  final String originalText;
  final String expandedText;
  final String text;
  final String? preparedHtml;
  final String? selectedDisplayHtml;
  final bool hasForwardEnvelope;

  final String? quotedPreparedHtml;
  final String? quotedTextHtml;
  final String? _sourceFullHtml;

  bool get needsPlainQuoteToggle =>
      quotedTextHtml == null && text != expandedText;

  static const int _maxSourceLength = 256 * 1024;

  static bool canTranslate(String? body, String? html) =>
      (body?.length ?? 0) <= _maxSourceLength &&
      (html?.length ?? 0) <= _maxSourceLength;

  static String largeHtmlFallback(
    String? body,
    String? html, {
    bool deriveIfMissing = true,
  }) {
    if (canTranslate(body, html)) return '';
    return emailHtmlVisibleBodyText(html, deriveIfMissing: deriveIfMissing);
  }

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

  static String? resolvedHtmlFor({
    required Message message,
    required Map<int, String> fullHtmlByDeltaId,
    required Map<String, EmailTimelineBody> bodies,
    bool deriveIfMissing = false,
  }) {
    final projected = bodies[message.stanzaID];
    if (projected != null &&
        projected.matchesSource(
          message,
          fullHtmlByDeltaId[message.deltaMsgId],
        )) {
      return projected.sourceHtml;
    }
    return resolvedEmailHtmlBodyForMessage(
      message: message,
      emailFullHtmlByDeltaId: fullHtmlByDeltaId,
      deriveHtmlIfMissing: deriveIfMissing,
    );
  }

  static String rfcBodyTextFor({
    required Message message,
    required String? resolvedHtmlBody,
    required Map<String, EmailTimelineBody> bodies,
    bool deriveIfMissing = false,
  }) {
    final projected = bodies[message.stanzaID];
    if (projected != null && projected.matches(message, resolvedHtmlBody)) {
      return projected.rfcBody.text;
    }
    return deriveRfcEmailBodyText(
      message: message,
      resolvedHtmlBody: resolvedHtmlBody,
      deriveHtmlIfMissing: deriveIfMissing,
      compareGeneratedHtml: deriveIfMissing,
    ).text;
  }

  bool matchesSource(Message message, String? fullHtml) =>
      _sameSource(source, message) && _sourceFullHtml == fullHtml;

  static bool sameSources(List<Message> previous, List<Message> current) {
    if (previous == current) return true;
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
          previous.hasSameEmailTextSource(current) &&
          previous.subject == current.subject &&
          previous.edited == current.edited &&
          previous.retracted == current.retracted &&
          previous.error == current.error &&
          previous.rfc822BodyStatus == current.rfc822BodyStatus &&
          previous.isForwarded == current.isForwarded;

  static bool canProjectSource(Message message) =>
      message.isEmailBacked &&
      !message.retracted &&
      !message.edited &&
      message.error.isNone &&
      canTranslate(message.body, null);

  static bool hasCurrentProjections({
    required List<Message> messages,
    required Map<int, String> fullHtml,
    required Map<String, EmailTimelineBody> bodies,
  }) {
    var reusableCount = 0;
    for (final message in messages) {
      if (!canProjectSource(message)) continue;
      final cached = bodies[message.stanzaID];
      if (cached == null ||
          !cached.canReuseFor(message, fullHtml[message.deltaMsgId])) {
        return false;
      }
      reusableCount += 1;
    }
    return reusableCount == bodies.length;
  }

  bool canReuseFor(Message message, String? fullHtml) =>
      !_rfcBodyTimedOut && matchesSource(message, fullHtml);

  static Iterable<Message> _searchHtmlParts(List<Message> messages) sync* {
    final groups = <String>{};
    final multipart = <String>{};
    for (final message in messages) {
      final key = rfcEmailGroupKey(message);
      if (key != null && !groups.add(key)) multipart.add(key);
    }
    if (multipart.isEmpty) return;
    for (final message in messages) {
      if (message.htmlBody != null &&
          multipart.contains(rfcEmailGroupKey(message))) {
        yield message;
      }
    }
  }

  static Future<Map<String, EmailTimelineBody>> prepareSearch(
    List<Message> messages, {
    Map<String, EmailTimelineBody> previous = const {},
  }) => prepare(_searchHtmlParts(messages), const {}, previous: previous);

  static Future<Map<String, EmailTimelineBody>> prepare(
    Iterable<Message> messages,
    Map<int, String> fullHtml, {
    required Map<String, EmailTimelineBody> previous,
    Set<String>? requestedIds,
  }) async {
    final bodies = <String, EmailTimelineBody>{};
    final changed = <Message>[];
    final changedHtml = <int, String>{};
    for (final message in messages) {
      if (!EmailTimelineBody.canProjectSource(message)) continue;
      final id = message.stanzaID;
      final deltaId = message.deltaMsgId;
      final html = fullHtml[deltaId];
      final cached = previous[id];
      if (cached != null && cached.canReuseFor(message, html)) {
        bodies[id] = cached;
      } else if (requestedIds == null || requestedIds.contains(id)) {
        changed.add(message);
        if (deltaId != null && html != null) changedHtml[deltaId] = html;
      }
    }
    if (changed.isNotEmpty) {
      bodies.addAll(
        await compute(EmailTimelineBody.deriveAll, (
          messages: changed,
          fullHtml: changedHtml,
        )),
      );
    }
    return bodies;
  }

  static Map<String, EmailTimelineBody> deriveAll(
    ({List<Message> messages, Map<int, String> fullHtml}) input, {
    Map<String, EmailTimelineBody> previous = const {},
  }) {
    final result = <String, EmailTimelineBody>{};
    for (final message in input.messages) {
      if (!canProjectSource(message)) continue;
      final fullHtml = input.fullHtml[message.deltaMsgId];
      final cached = previous[message.stanzaID];
      if (cached != null && cached.canReuseFor(message, fullHtml)) {
        result[message.stanzaID] = cached;
        continue;
      }
      final comparison = HtmlContentCodec.forStorage(() {
        final html = resolvedEmailHtmlBodyForMessage(
          message: message,
          emailFullHtmlByDeltaId: input.fullHtml,
        );
        return (
          html: html,
          body: canTranslate(message.body, html)
              ? deriveRfcEmailBodyText(message: message, resolvedHtmlBody: html)
              : null,
        );
      });
      final (:html, :body) = comparison.preview;
      if (body == null) continue;
      result[message.stanzaID] = _derive(
        message,
        html,
        fullHtml,
        rfcBody: body,
        rfcBodyTimedOut: comparison.timedOut,
      );
    }
    return Map<String, EmailTimelineBody>.unmodifiable(result);
  }

  static EmailTimelineBody _derive(
    Message message,
    String? sourceHtml,
    String? sourceFullHtml, {
    required ({String text, bool complete}) rfcBody,
    required bool rfcBodyTimedOut,
  }) {
    var hasRichForward = false;
    final prepared = sourceHtml == null
        ? null
        : HtmlContentCodec.prepareEmailHtmlForFlutterHtml(
            sourceHtml,
            allowRemoteImages: false,
            prepareDisplayBody: (body) {
              hasRichForward = _prepareBubbleQuotes(body);
            },
          );
    final sourceText = _translateSource(
      rawBody: message.body ?? '',
      source: message.emailTextSource,
      sections: message.emailTextSections,
      sourceHtml: sourceHtml,
      hydrated: message.hasRfc822BodyContent,
      forwarded: _cleanForwardPrefix(
        message.isForwarded,
        message.subject,
        hasSyntheticForwardHtmlMarker(html: sourceHtml),
      ),
      buildQuoteHtml: true,
    );
    final translated = sourceText.translated;
    var original = sourceText.original;

    String? spacedHtml;
    if (prepared != null && _hasPlainTextFormatting(prepared)) {
      spacedHtml = _withLiteralParagraphGaps(prepared, plainText: original);
      if (translated == null) {
        final spaced = HtmlContentCodec.toEmailDisplayText(
          prepared,
          includeLinkTargets: false,
        );
        if (_comparable(original) == _comparable(spaced)) {
          original = _restoreParagraphGaps(original, spaced);
        }
      }
    }

    final richBody = spacedHtml ?? prepared;
    final display = translated ?? _plainDisplay(original);
    final normalizedOriginalHtml = sourceHtml == sourceFullHtml
        ? HtmlContentCodec.normalizeHtml(sourceFullHtml)
        : null;
    final originalHtmlDerivation =
        normalizedOriginalHtml != null &&
            normalizedOriginalHtml != message.normalizedHtmlBody
        ? HtmlContentCodec.emailDerivations(normalizedOriginalHtml)
        : null;
    return EmailTimelineBody._(
      source: message,
      sourceHtml: sourceHtml,
      originalHtmlDerivation: originalHtmlDerivation,
      originalHtmlAvailability: EmailHtmlAvailability.inspect(message.htmlBody),
      sourceFullHtml: sourceFullHtml,
      rfcBody: rfcBody,
      rfcBodyTimedOut: rfcBodyTimedOut,
      originalText: original,
      expandedText: display.expanded,
      text: display.collapsed,
      hasForwardEnvelope: hasRichForward || display.hasForwardEnvelope,
      preparedHtml: hasRichForward ? richBody : spacedHtml,
      selectedDisplayHtml: spacedHtml != null
          ? _withLiteralParagraphGaps(
              sourceHtml,
              plainText: original,
              preserveDocument: true,
            )
          : null,
      quotedPreparedHtml: richBody != null && richBody.contains('<blockquote')
          ? richBody
          : null,
      quotedTextHtml: display.quoteHtml,
    );
  }

  static bool _cleanForwardPrefix(
    bool marked,
    String? subject,
    bool htmlMarker,
  ) =>
      marked ||
      syntheticForwardDisplaySenderLabel(
            subjectLabel: subject,
            emailMarkerPresent: htmlMarker,
          ) !=
          null;

  static ({String original, _EmailTextDisplay? translated}) _translateSource({
    required String rawBody,
    required EmailTextSource? source,
    required List<dynamic>? sections,
    required String? sourceHtml,
    required bool hydrated,
    required bool forwarded,
    required bool buildQuoteHtml,
  }) {
    String cleanPrefix(String text) => _cleanText(text, forwarded: forwarded);
    final body = cleanPrefix(rawBody);
    var translated = switch (source) {
      EmailTextSource.html when sourceHtml != null => _translateHtml(
        sourceHtml,
        bodyField: false,
        cleanAuthoredPrefix: cleanPrefix,
        buildQuoteHtml: buildQuoteHtml,
      ),
      EmailTextSource.mixed => _translateSections(
        sections,
        body,
        cleanPrefix,
        buildQuoteHtml: buildQuoteHtml,
      ),
      null || EmailTextSource.unknown
          when HtmlContentCodec.containsRecognizedHtml(body) =>
        _translateHtml(body, bodyField: true, buildQuoteHtml: buildQuoteHtml),
      _ => null,
    };
    var original = translated?.original ?? body;
    if (original.isEmpty ||
        hydrated && HtmlContentCodec.looksLikeCssBodyText(original)) {
      translated = sourceHtml == null
          ? null
          : _translateHtml(
              sourceHtml,
              bodyField: false,
              cleanAuthoredPrefix: cleanPrefix,
              buildQuoteHtml: buildQuoteHtml,
            );
      original = translated?.original ?? '';
    }

    return (original: original, translated: translated);
  }

  static _EmailTextDisplay _plainDisplay(
    String text, {
    bool buildQuoteHtml = true,
  }) {
    final displayed = _openPlainForward(text);
    final ranges = _foldingRanges(displayed);
    return _EmailTextDisplay(
      original: text,
      expanded: _timelineText(displayed, ranges, expanded: true),
      collapsed: _timelineText(displayed, ranges, expanded: false),
      quoteHtml: buildQuoteHtml ? _plainQuoteHtml(displayed, ranges) : null,
    );
  }

  static String _openPlainForward(String text) {
    if (!text.contains('>') || !text.toLowerCase().contains('message')) {
      return text;
    }
    String unquote(String value) =>
        value.startsWith('> ') ? value.substring(2) : value.substring(1);
    final lines = text.split('\n');
    var inForward = false;
    var previous = '';
    var changed = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.startsWith('>')) {
        if (!inForward &&
            !previous.startsWith('>') &&
            i + 1 < lines.length &&
            lines[i + 1].startsWith('>') &&
            startsWithUnquotedForwardHeader(
              '${unquote(line)}\n${unquote(lines[i + 1])}',
            ) &&
            !(previous.startsWith('On ') && previous.endsWith(' wrote:')) &&
            !isEmailQuoteAttribution(previous)) {
          inForward = true;
        }
        if (inForward) {
          lines[i] = unquote(line);
          changed = true;
        }
      } else {
        if (inForward) previous = '';
        inForward = false;
      }
      if (line.trim().isNotEmpty) previous = line.trim();
    }
    return changed ? lines.join('\n') : text;
  }

  static _EmailTextDisplay _translateSections(
    List<dynamic>? sections,
    String fallback,
    String Function(String) cleanPrefix, {
    required bool buildQuoteHtml,
  }) {
    final parts = <_EmailTextDisplay>[];
    for (final section in sections ?? const []) {
      final part = switch (section) {
        {'htmlBody': final String html} => _translateHtml(
          html,
          bodyField: false,
          cleanAuthoredPrefix: parts.isEmpty ? cleanPrefix : null,
          buildQuoteHtml: buildQuoteHtml,
        ),
        {'plainText': final String text} => _plainDisplay(
          parts.isEmpty ? cleanPrefix(text) : _normalizeLineEndings(text),
          buildQuoteHtml: buildQuoteHtml,
        ),
        _ => null,
      };
      if (part?.original.isNotEmpty == true) parts.add(part!);
    }
    if (parts.isEmpty) {
      return _EmailTextDisplay.unfolded(fallback);
    }
    final useBlocks =
        parts.any((part) => part.quoteHtml != null) &&
        parts.every(
          (part) => part.quoteHtml != null || part.expanded == part.collapsed,
        );
    return _EmailTextDisplay(
      original: parts.map((part) => part.original).join('\n\n'),
      expanded: parts.map((part) => part.expanded).join('\n\n'),
      collapsed: parts.map((part) => part.collapsed).join('\n\n'),
      hasForwardEnvelope: parts.any((part) => part.hasForwardEnvelope),
      hasMedia: parts.any((part) => part.hasMedia),
      quoteHtml: useBlocks
          ? parts.map((part) => part.asHtml).join('<br /><br />')
          : null,
    );
  }

  static bool acceptsDisplay({
    required bool isForwarded,
    required String body,
    required bool hasHtml,
    required bool hasAttachment,
    required String original,
    required bool hasForwardEnvelope,
  }) {
    if (body.trim().isEmpty && (!hasHtml || hasAttachment)) return false;
    return !isForwarded ||
        matchesForwardText(
          hasForwardEnvelope: hasForwardEnvelope,
          original: original,
          body: body,
        );
  }

  static bool matchesForwardText({
    required bool hasForwardEnvelope,
    required String original,
    required String body,
  }) => hasForwardEnvelope || _comparable(original) == _comparable(body);

  static _EmailTextDisplay _translateHtml(
    String html, {
    required bool bodyField,
    required bool buildQuoteHtml,
    String Function(String)? cleanAuthoredPrefix,
  }) {
    final prepared = HtmlContentCodec.emailPreviewDom(html);
    final body = prepared.body;
    if (body == null) return const _EmailTextDisplay.unfolded('');

    return _translateHtmlBody(
      body,
      bodyField: bodyField,
      cleanAuthoredPrefix: cleanAuthoredPrefix,
      buildQuoteHtml: buildQuoteHtml,
      hasMedia: prepared.hasMedia,
    );
  }

  static _EmailTextDisplay _translateHtmlBody(
    dom.Element body, {
    required bool bodyField,
    required bool buildQuoteHtml,
    required bool hasMedia,
    String Function(String)? cleanAuthoredPrefix,
  }) {
    if (bodyField) {
      var container = body;
      while (true) {
        final visible = container.nodes.where(
          (node) =>
              node is dom.Element ||
              node is dom.Text && node.text.trim().isNotEmpty,
        );
        if (visible.length != 1 || visible.first is! dom.Element) break;
        final child = visible.first as dom.Element;
        if (child.localName == 'blockquote') {
          child.replaceWith(
            dom.Element.tag('div')..nodes.addAll(child.nodes.toList()),
          );
          break;
        }
        if (!const {
          'div',
          'section',
          'article',
          'main',
        }.contains(child.localName)) {
          break;
        }
        container = child;
      }
    }
    final hasForward = _prepareBubbleQuotes(body, preserveTextMarkers: true);
    final display = dom.Element.tag('div');
    final stack = [display];
    final original = StringBuffer();
    final collapsed = StringBuffer();
    final quoted = StringBuffer();
    var hasQuotes = false;
    var depth = 0;
    HtmlContentCodec.visitEmailDisplayText(
      body,
      onText: (text) {
        if (!hasForward &&
            cleanAuthoredPrefix != null &&
            original.isEmpty &&
            depth == 0) {
          final cleaned = cleanAuthoredPrefix(text);
          if (cleaned != text.trim()) {
            text = cleaned + text.substring(text.trimRight().length);
          }
        }
        original.write(text);
        (depth == 0 ? collapsed : quoted).write(text);
        if (buildQuoteHtml) {
          stack.last.append(dom.Element.tag('axi-email-text')..text = text);
        }
      },
      onQuote: (opening) {
        if (opening) {
          if (depth++ == 0) quoted.clear();
          if (!buildQuoteHtml) return;
          final quote = dom.Element.tag('blockquote');
          stack.last.append(quote);
          stack.add(quote);
        } else {
          depth--;
          final quote = buildQuoteHtml ? stack.removeLast() : null;
          if (depth > 0 && quote == null) return;
          final content = depth == 0 ? quoted.toString() : quote!.text;
          if (content.trim().isEmpty) {
            quote?.replaceWith(
              dom.Element.tag('axi-email-text')..text = content,
            );
            if (depth == 0) collapsed.write(content);
          } else if (depth == 0) {
            collapsed
              ..write(
                content.substring(
                  0,
                  content.length - content.trimLeft().length,
                ),
              )
              ..write('…')
              ..write(content.substring(content.trimRight().length));
            hasQuotes = true;
          }
        }
      },
    );
    final text = original.toString().trim();
    return _EmailTextDisplay(
      original: text,
      expanded: text,
      collapsed: collapsed.toString().trim(),
      hasForwardEnvelope: hasForward,
      quoteHtml: buildQuoteHtml && hasQuotes ? display.outerHtml : null,
      hasMedia: hasMedia,
    );
  }

  static String? _plainQuoteHtml(
    String text,
    List<({int start, int end})> ranges,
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
      var pending = <String>[];
      for (final line in lines) {
        final marker = _quotePrefix.firstMatch(line);
        if (marker == null && line.trim().isEmpty && stack.length > 1) {
          pending.add(line);
          continue;
        }
        final rawPrefix = marker?.group(0);
        final depth = rawPrefix == null ? 1 : '>'.allMatches(rawPrefix).length;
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
      if (!appendQuoteLines(range.start, range.end)) return null;
      stack.length = 1;
    }
    if (!leading) appendText(text.substring(cursor));
    return root.outerHtml;
  }

  static bool _prepareBubbleQuotes(
    dom.Element body, {
    bool preserveTextMarkers = false,
  }) {
    var openedForward = false;
    final nestedQuotes = body.querySelectorAll('blockquote blockquote').toSet();
    for (final quote in body.querySelectorAll('blockquote')) {
      if (nestedQuotes.contains(quote)) continue;
      final attribution = quote.previousElementSibling;
      final dom.Element header;
      if (attribution != null && attribution.classes.contains('gmail_attr')) {
        header = attribution;
      } else if (attribution == null &&
          quote.parent?.classes.contains('gmail_quote_container') == true &&
          quote.text.trimLeft().startsWith(forwardedMessageDivider)) {
        header = quote;
      } else {
        continue;
      }
      final label = StringBuffer();
      HtmlContentCodec.visitEmailDisplayText(
        header,
        onText: label.write,
        onQuote: (_) {},
      );
      if (!startsWithUnquotedForwardHeader(
        label.toString().trim().replaceAll(_paragraphGap, '\n'),
      )) {
        continue;
      }
      quote.replaceWith(
        dom.Element.tag('div')..nodes.addAll(quote.nodes.toList()),
      );
      openedForward = true;
    }
    if (body.text.contains('>')) {
      for (final container in [
        ...body.querySelectorAll('blockquote').reversed,
        body,
      ]) {
        _ParagraphText.read(container, forQuoteMarkers: true)?.nestMarkedQuotes(
          container,
          preserveTextMarkers: preserveTextMarkers,
        );
      }
    }
    _attachHtmlQuoteAttributions(body);
    return openedForward;
  }

  static void _attachHtmlQuoteAttributions(dom.Element body) {
    final parents = {
      for (final quote in body.querySelectorAll('blockquote'))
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
          } else {
            node.nodes.insert(0, separator ?? dom.Element.tag('br'));
            node.nodes.insert(0, attribution);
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
  }

  static String _cleanText(String body, {required bool forwarded}) {
    final normalized = _normalizeLineEndings(body);
    final content = forwarded || hasForwardedBodyHeader(normalized)
        ? splitForwardedBodyContent(normalized, decodeQuotedPrintable: false)
        : (subject: null, body: normalized);
    return content.body.trim();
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
    bool preserveDocument = false,
  }) {
    if (prepared == null) {
      return null;
    }
    final document = HtmlContentCodec.parseDocument(prepared);
    final body = document.body;
    if (body == null) return null;
    final htmlText = _ParagraphText.read(body);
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
        final nextWord = _firstWordAtOrAfter(htmlWords, offset.end);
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
    if (!changed) return null;
    return preserveDocument
        ? HtmlContentCodec.serializeHtml(document)
        : body.innerHtml;
  }

  static int _firstWordAtOrAfter(List<RegExpMatch> words, int offset) {
    var low = 0;
    var high = words.length;
    while (low < high) {
      final middle = low + ((high - low) ~/ 2);
      if (words[middle].start < offset) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low == words.length ? -1 : low;
  }

  static String _restoreParagraphGaps(String original, String spaced) {
    final originalWords = _words.allMatches(original).toList();
    final spacedWords = _words.allMatches(spaced).toList();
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

  static List<({int start, int end})> _foldingRanges(String text) {
    final marked = [
      for (final match in _markedQuote.allMatches(text))
        (start: match.start, end: match.end),
    ];
    return _mergeRanges(text, _includeQuoteAttributions(text, marked));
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
    List<({int start, int end})> ranges,
  ) {
    final result = StringBuffer();
    var cursor = 0;
    for (final range in ranges) {
      result
        ..write(text.substring(cursor, range.start))
        ..write('…');
      cursor = range.end;
    }
    return (result..write(text.substring(cursor))).toString();
  }
}

final class EmailHtmlPreview {
  const EmailHtmlPreview._(
    this.original,
    this.text,
    this.hasMedia,
    this.hasForwardEnvelope,
    this.visibleHtmlText,
    this.hasResolvedHtml,
    this.hasHtmlMarker,
  );

  factory EmailHtmlPreview.fromSource({
    required String body,
    required String? html,
    required EmailTextSource? source,
    required List<dynamic>? sections,
    required bool hydrated,
    required bool markedForward,
    required String? subject,
  }) {
    final resolved = resolvedEmailHtmlBody(stored: html, hydrated: hydrated);
    final marker = hasSyntheticForwardHtmlMarker(html: resolved);
    final cleanForward = EmailTimelineBody._cleanForwardPrefix(
      markedForward,
      subject,
      marker,
    );
    final visibleHtmlText = emailHtmlVisibleBodyText(resolved);
    final sourceText = EmailTimelineBody._translateSource(
      rawBody: body,
      source: source,
      sections: sections,
      sourceHtml: resolved,
      hydrated: hydrated,
      forwarded: cleanForward,
      buildQuoteHtml: false,
    );
    final display =
        sourceText.translated ??
        EmailTimelineBody._plainDisplay(
          sourceText.original,
          buildQuoteHtml: false,
        );
    final alternative =
        resolved != null &&
            source != EmailTextSource.html &&
            looksForwardedMessageText(
              body: body,
              subject: subject,
              markedForward: cleanForward,
              htmlText: visibleHtmlText,
            )
        ? EmailTimelineBody._translateHtml(
            resolved,
            bodyField: false,
            buildQuoteHtml: false,
          )
        : null;
    return EmailHtmlPreview._(
      display.original,
      display.collapsed == '…' ? display.original : display.collapsed,
      display.hasMedia || alternative?.hasMedia == true,
      display.hasForwardEnvelope || alternative?.hasForwardEnvelope == true,
      visibleHtmlText,
      resolved != null,
      marker,
    );
  }

  final String original;
  final String text;
  final bool hasMedia;
  final bool hasForwardEnvelope;
  final String visibleHtmlText;
  final bool hasResolvedHtml;
  final bool hasHtmlMarker;
  int get retainedCharacters =>
      original.length + text.length + visibleHtmlText.length;
}

final class _EmailTextDisplay {
  const _EmailTextDisplay({
    required this.original,
    required this.expanded,
    required this.collapsed,
    required this.quoteHtml,
    this.hasForwardEnvelope = false,
    this.hasMedia = false,
  });
  const _EmailTextDisplay.unfolded(String text)
    : original = text,
      expanded = text,
      collapsed = text,
      quoteHtml = null,
      hasForwardEnvelope = false,
      hasMedia = false;

  final String original;
  final String expanded;
  final String collapsed;
  final String? quoteHtml;
  final bool hasForwardEnvelope;
  final bool hasMedia;

  String get asHtml =>
      quoteHtml ??
      (dom.Element.tag('axi-email-text')..text = expanded).outerHtml;
}

final class _ParagraphText {
  const _ParagraphText(this.text, this.offsets);

  static const int _maxDepth = 40;

  final String text;
  final Map<dom.Node, ({int start, int end})> offsets;

  static _ParagraphText? read(dom.Node? root, {bool forQuoteMarkers = false}) {
    if (root == null) return null;
    final text = StringBuffer();
    final offsets = <dom.Node, ({int start, int end})>{};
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
      if (forQuoteMarkers &&
          node != root &&
          node is dom.Element &&
          (const {'pre', 'code', 'blockquote'}.contains(node.localName) ||
              node.nodes.isEmpty)) {
        final block = HtmlContentCodec.isBlockTagForText(node.localName);
        if (block) text.write('\n');
        final start = text.length;
        text.write('\uFFFC');
        offsets[node] = (start: start, end: text.length);
        if (block) text.write('\n');
        return true;
      }
      final block =
          node is dom.Element &&
          (HtmlContentCodec.isBlockTagForText(node.localName) ||
              node.localName == 'td' ||
              node.localName == 'th');
      if (block) text.write('\n\n');
      for (final child in node.nodes) {
        if (!visit(child, depth + 1)) return false;
      }
      if (block) text.write('\n\n');
      return true;
    }

    return visit(root, 0) ? _ParagraphText(text.toString(), offsets) : null;
  }

  void nestMarkedQuotes(dom.Element body, {required bool preserveTextMarkers}) {
    final runs = <({int end, int depth, bool omit})>[];
    var lastEnd = 0;
    var lastDepth = 0;
    for (final prefix in EmailTimelineBody._quotePrefix.allMatches(text)) {
      final marker = prefix.group(0)!;
      final depth = '>'.allMatches(marker).length;
      if (depth > _maxDepth ||
          runs.length >= EmailTimelineBody._maxParagraphNodes) {
        return;
      }
      if (lastEnd < prefix.start) {
        final sharedDepth = lastDepth < depth ? lastDepth : depth;
        runs.add((
          end: prefix.start,
          depth: text.substring(lastEnd, prefix.start).trim().isEmpty
              ? sharedDepth
              : 0,
          omit: false,
        ));
      }
      final lastMarker = marker.lastIndexOf('>') + 1;
      final contentStart =
          prefix.start + lastMarker + (lastMarker < marker.length ? 1 : 0);
      runs.add((end: contentStart, depth: depth, omit: !preserveTextMarkers));
      final newline = text.indexOf('\n', prefix.end);
      lastEnd = newline < 0 ? text.length : newline;
      if (contentStart < lastEnd) {
        runs.add((end: lastEnd, depth: depth, omit: false));
      }
      lastDepth = depth;
    }
    if (runs.isEmpty) return;
    runs.add((end: text.length + 1, depth: 0, omit: false));

    var runIndex = 0;
    Iterable<({int depth, dom.Node node})> split(dom.Node node) sync* {
      final offset = offsets[node];
      if (offset != null) {
        var start = offset.start;
        while (start < offset.end) {
          while (runs[runIndex].end <= start) {
            runIndex++;
          }
          final run = runs[runIndex];
          final end = run.end < offset.end ? run.end : offset.end;
          if (!run.omit) {
            yield (
              depth: run.depth,
              node: node is dom.Text
                  ? dom.Text(
                      node.text.substring(
                        start - offset.start,
                        end - offset.start,
                      ),
                    )
                  : node.clone(true),
            );
          }
          start = end;
        }
        return;
      }
      if (node is! dom.Element || node.nodes.isEmpty) {
        yield (depth: runs[runIndex].depth, node: node.clone(true));
        return;
      }
      dom.Element? container;
      var depth = 0;
      for (final part in node.nodes.expand(split)) {
        if (container == null || part.depth != depth) {
          if (container != null) yield (depth: depth, node: container);
          container = node.clone(false);
          depth = part.depth;
        }
        container.append(part.node);
      }
      if (container != null) yield (depth: depth, node: container);
    }

    final output = dom.Element.tag('div');
    final parents = [output];
    for (final part in body.nodes.expand(split)) {
      while (parents.length > part.depth + 1) {
        parents.removeLast();
      }
      while (parents.length <= part.depth) {
        final quote = dom.Element.tag('blockquote');
        parents.last.append(quote);
        parents.add(quote);
      }
      parents.last.append(part.node);
    }
    body.nodes
      ..clear()
      ..addAll(output.nodes.toList());
  }
}
