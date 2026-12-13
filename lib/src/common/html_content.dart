// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:axichat/src/common/url_safety.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/dom_parsing.dart' as dom_parsing;
import 'package:html/parser.dart' as html_parser;
// ignore: implementation_imports
import 'package:html/src/treebuilder.dart' as html_tree;
import 'package:xml/xml.dart' as xml;

class HtmlContentCodec {
  static const String _htmlNamespaceUri = 'http://www.w3.org/1999/xhtml';
  static const Set<String> _flutterTableWrapperTags = <String>{
    'table',
    'tbody',
    'tfoot',
    'thead',
    'col',
    'colgroup',
  };
  static const Set<String> _flutterTableCellTags = <String>{'td', 'th'};
  static const Set<String> _flutterTablePreviewInlineTags = <String>{
    'a',
    'b',
    'code',
    'em',
    'i',
    'span',
    'strong',
    'sub',
    'sup',
    'u',
  };
  static const Set<String> _flutterTablePreviewBlockTags = <String>{
    'blockquote',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'ol',
    'p',
    'pre',
    'ul',
  };
  static const String _tableCellInlineDisplayStyle =
      'display:inline-block; vertical-align:top; margin-right:8px;';
  static const String _tableCellHeaderStyle =
      'display:inline-block; vertical-align:top; margin-right:8px; font-weight:bold;';
  static const String _tableRowStyle =
      'display:block; padding:0; margin:0 0 4px 0;';
  static const String _standardWebViewViewportContent =
      'width=device-width, initial-scale=1.0, viewport-fit=cover';
  static const String _standardWebViewStyleElementId =
      'axichat-email-webview-style';
  static const String _standardWebViewBaseStyle = '''
html, body {
  margin: 0 !important;
  padding: 0 !important;
  width: 100% !important;
  min-width: 0 !important;
  max-width: 100% !important;
  -webkit-text-size-adjust: 100% !important;
  text-size-adjust: 100% !important;
}
body {
  overflow-wrap: break-word !important;
  word-break: normal !important;
}
*, *::before, *::after {
  box-sizing: border-box !important;
}
img {
  max-width: 100% !important;
  height: auto !important;
}
table {
  max-width: 100% !important;
  border-collapse: collapse !important;
}
td, th {
  max-width: 100% !important;
}
div, p, a, li {
  max-width: 100% !important;
  overflow-wrap: break-word !important;
  word-break: normal !important;
}
pre, code {
  white-space: pre-wrap !important;
  overflow-wrap: break-word !important;
  word-break: normal !important;
}
*[width], *[style*="width"], *[style*="min-width"], *[style*="max-width"] {
  max-width: 100% !important;
}
''';
  static const Set<String> _webViewStylePropertiesToStrip = <String>{};
  static const Set<String> _recoverableZeroBoxStyleProperties = <String>{
    'height',
    'max-height',
    'width',
    'max-width',
  };
  static const Set<String> _webViewBlockedStyleProperties = <String>{
    'animation',
    'animation-delay',
    'animation-direction',
    'animation-duration',
    'animation-fill-mode',
    'animation-iteration-count',
    'animation-name',
    'animation-play-state',
    'animation-timing-function',
    'backdrop-filter',
    'behavior',
    'bottom',
    'clip',
    'clip-path',
    'content',
    'filter',
    'inset',
    'left',
    'mask',
    'mask-image',
    'pointer-events',
    'right',
    'transform',
    'transform-origin',
    'transition',
    'transition-delay',
    'transition-duration',
    'transition-property',
    'transition-timing-function',
    'top',
    'z-index',
    '-moz-binding',
  };
  static const Map<String, Set<String>> _webViewBlockedStyleKeywords =
      <String, Set<String>>{
        'position': <String>{'absolute', 'fixed', 'sticky'},
      };
  static const Set<String> _blockTags = <String>{
    'address',
    'article',
    'aside',
    'blockquote',
    'div',
    'dl',
    'fieldset',
    'figcaption',
    'figure',
    'footer',
    'form',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'header',
    'hr',
    'li',
    'main',
    'nav',
    'ol',
    'p',
    'pre',
    'section',
    'table',
    'tbody',
    'tfoot',
    'thead',
    'tr',
    'ul',
  };
  static const Set<String> _lineBreakTags = <String>{'br', 'hr'};
  static const Set<String> _sanitizedAllowedTags = <String>{
    'a',
    'b',
    'blockquote',
    'br',
    'code',
    'div',
    'em',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'hr',
    'i',
    'img',
    'li',
    'ol',
    'p',
    'pre',
    'span',
    'strong',
    'table',
    'tbody',
    'td',
    'th',
    'thead',
    'tfoot',
    'tr',
    'u',
    'ul',
  };
  static const Set<String> _sanitizedVoidTags = <String>{'br', 'hr', 'img'};
  static const Set<String> _plainTextHtmlTags = <String>{
    'a',
    'b',
    'body',
    'br',
    'div',
    'em',
    'font',
    'html',
    'i',
    'p',
    'small',
    'span',
    'strong',
    'sub',
    'sup',
    'u',
  };
  static const Set<String> _plainTextHtmlIgnoredTags = <String>{
    'head',
    'link',
    'meta',
    'style',
    'title',
  };
  static const Set<String> _plainTextHtmlGlobalAttributes = <String>{
    'class',
    'dir',
    'id',
    'lang',
    'title',
  };
  static const Set<String> _plainTextHtmlLinkAttributes = <String>{
    'href',
    'rel',
    'target',
    'title',
  };
  static const Set<String> _plainTextHtmlFontAttributes = <String>{
    'color',
    'face',
    'size',
  };
  static const Set<String> _plainTextHtmlStyleProperties = <String>{
    'background-color',
    'color',
    'direction',
    'display',
    'font-family',
    'font-size',
    'font-style',
    'font-weight',
    'line-height',
    'margin',
    'margin-bottom',
    'margin-left',
    'margin-right',
    'margin-top',
    'padding',
    'padding-bottom',
    'padding-left',
    'padding-right',
    'padding-top',
    'text-align',
    'text-decoration',
    'unicode-bidi',
    'white-space',
  };
  static const String _directionAttribute = 'dir';
  static const Set<String> _plainTextDirectionValues = <String>{
    'auto',
    'ltr',
    'rtl',
  };
  static const Set<String> _sanitizedLinkSchemes = <String>{
    'http',
    'https',
    'mailto',
    'xmpp',
  };
  static const Set<String> _remoteImageSchemes = <String>{'http', 'https'};
  static final _remoteSrcsetCandidatePattern = RegExp(
    r'(?:^|[,\s])((?:https?:)?//[^\s,]+)',
    caseSensitive: false,
  );
  static const Set<String> _sanitizedHostOptionalSchemes = <String>{
    'mailto',
    'xmpp',
  };
  static const Set<String> _sanitizedImageSchemes = <String>{
    'http',
    'https',
    'data',
  };
  static const Set<String> _webViewRemovedTags = <String>{
    'audio',
    'base',
    'button',
    'embed',
    'form',
    'frame',
    'frameset',
    'iframe',
    'input',
    'link',
    'meta',
    'object',
    'option',
    'select',
    'source',
    'svg',
    'textarea',
    'track',
    'video',
  };
  static const Set<String> _emailRecoveryContainerTags = <String>{
    'button',
    'form',
    'option',
    'select',
    'textarea',
  };
  static const Set<String> _emailRecoveryStaticReplacementTags = <String>{
    'button',
    'input',
    'option',
    'select',
    'textarea',
  };
  static const Set<String> _emailRecoveryExcludedTextTags = <String>{
    'audio',
    'base',
    'canvas',
    'embed',
    'frame',
    'frameset',
    'iframe',
    'input',
    'link',
    'meta',
    'object',
    'script',
    'source',
    'style',
    'svg',
    'track',
    'video',
  };
  static const Set<String> _webViewRemovedAttributes = <String>{
    'action',
    'formaction',
    'poster',
    'ping',
    'srcdoc',
    'srcset',
  };
  static const String _hrefAttribute = 'href';
  static const String _srcAttribute = 'src';
  static const String _titleAttribute = 'title';
  static const String _altAttribute = 'alt';
  static const String _widthAttribute = 'width';
  static const String _heightAttribute = 'height';
  static const String _colspanAttribute = 'colspan';
  static const String _rowspanAttribute = 'rowspan';
  static const int _maxHtmlInputLength = 8000000;
  static const int _maxHtmlNodeCount = 5000;
  static const int _maxHtmlDepth = 40;
  static const Duration _maxHtmlParseDuration = Duration(milliseconds: 100);
  static final RegExp _cssImportPattern = RegExp(
    r'@import\b[^;]*;?',
    caseSensitive: false,
  );
  static final RegExp _cssCommentPattern = RegExp(r'/\*[\s\S]*?\*/');
  static final RegExp _emailRecoveryVerificationContextPattern = RegExp(
    r'\b(?:code|otp|one[-\s]?time|verification|verify|security|login|sign[-\s]?in|confirm(?:ation)?)\b',
    caseSensitive: false,
  );
  static final RegExp _emailRecoveryStandaloneCodePattern = RegExp(
    r'^[A-Z0-9](?:[A-Z0-9 -]{2,12}[A-Z0-9])$',
    caseSensitive: false,
  );
  static final RegExp _emailRecoveryCodeTokenPattern = RegExp(
    r'\b[A-Z0-9]{4,10}\b',
    caseSensitive: false,
  );
  static final RegExp _emailRecoveryReferencePattern = RegExp(
    r'\b(?:booking|confirmation|invoice|order|receipt|reference|ticket)\b.{0,40}\b(?:id|no|number|#)?\s*[A-Z0-9][A-Z0-9-]{3,}\b',
    caseSensitive: false,
  );
  static final RegExp _emailRecoveryActionLabelPattern = RegExp(
    r'\b(?:activate|approve|authenticate|authorize|complete|confirm|continue|log[-\s]?in|open|reset|sign[-\s]?in|unlock|verify|view(?:\s+more)?)\b',
    caseSensitive: false,
  );
  static final RegExp _emailRecoveryPreheaderLabelPattern = RegExp(
    r'\b(?:manage preferences|unsubscribe|view(?: this)? (?:email|message|in browser|online)|view in browser)\b',
    caseSensitive: false,
  );
  static final RegExp _emailRecoveryUrlLikeLabelPattern = RegExp(
    r'^(?:https?|data|cid):',
    caseSensitive: false,
  );
  static final RegExp _emailRecoverySpacerLabelPattern = RegExp(
    r'\b(?:beacon|pixel|spacer|tracking)\b',
    caseSensitive: false,
  );
  static const int _maxEmailRecoveryCodeOrReferenceLabelLength = 160;
  static final RegExp _cssExpressionPattern = RegExp(
    r'expression\s*\([^)]*\)',
    caseSensitive: false,
  );
  static final RegExp _cssBehaviorPattern = RegExp(
    r'(?:-moz-binding|behavior)\s*:[^;]+;?',
    caseSensitive: false,
  );
  static final RegExp _blockedWebViewContentPattern = RegExp(
    r'<\s*(?:script|audio|base|button|embed|form|frame|frameset|iframe|input|link|meta|object|option|select|source|svg|textarea|track|video)\b|'
    r'\bon[a-z0-9_-]+\s*=|'
    r'\bxlink:href\s*=|'
    r'\b(?:action|formaction|poster|ping|srcdoc|srcset)\s*=|'
    r'javascript\s*:|vbscript\s*:|expression\s*\(|@import\b|url\s*\(|-moz-binding|behavior\s*:',
    caseSensitive: false,
  );
  static final RegExp _blockedMalformedWebViewMarkupPattern = RegExp(
    r"""\bhref\s*=\s*(?:"[^"]*(?:javascript\s*:|vbscript\s*:)[^"]*"|'[^']*(?:javascript\s*:|vbscript\s*:)[^']*'|[^\s>]*(?:javascript\s*:|vbscript\s*:)[^\s>]*)|\bstyle\s*=\s*(?:"[^"]*(?:javascript\s*:|vbscript\s*:|expression\s*\(|@import\b|url\s*\(|-moz-binding|behavior\s*:)[^"]*"|'[^']*(?:javascript\s*:|vbscript\s*:|expression\s*\(|@import\b|url\s*\(|-moz-binding|behavior\s*:)[^']*'|[^\s>]*(?:javascript\s*:|vbscript\s*:|expression\s*\(|@import\b|url\s*\(|-moz-binding|behavior\s*:)[^\s>]*)|<style\b[^>]*>[\s\S]*(?:javascript\s*:|vbscript\s*:|expression\s*\(|@import\b|url\s*\(|-moz-binding|behavior\s*:)""",
    caseSensitive: false,
  );
  static const Map<String, Set<String>> _sanitizedAllowedAttributes =
      <String, Set<String>>{
        'a': <String>{_hrefAttribute, _titleAttribute},
        'img': <String>{
          _srcAttribute,
          _altAttribute,
          _titleAttribute,
          _widthAttribute,
          _heightAttribute,
        },
        'td': <String>{_colspanAttribute, _rowspanAttribute},
        'th': <String>{_colspanAttribute, _rowspanAttribute},
      };
  static const String _lineBreak = '\n';
  static const String _doubleLineBreak = '\n\n';
  static final RegExp _spaceCollapse = RegExp(r'[ \t]+');
  static final RegExp _multiLineBreaks = RegExp(r'\n{3,}');
  static final String blockedRemoteEmailImagePlaceholderDataUri =
      _buildBlockedRemoteEmailImagePlaceholderDataUri();

  static String? normalizeHtml(String? html) {
    final trimmed = html?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static bool isPlainTextHtml(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) return true;
    try {
      final document = _prepareEmailHtmlDocument(
        trimmed,
        allowRemoteImages: false,
        includeWebViewChrome: false,
      );
      final nodes = document.body?.nodes.isNotEmpty == true
          ? document.body!.nodes
          : document.nodes;
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      return _isPlainTextNodes(nodes, budget, 0);
    } on Exception {
      return false;
    }
  }

  static String fromPlainText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final escaped = _escapeHtml(trimmed);
    return escaped.replaceAll(_lineBreak, '<br />$_lineBreak');
  }

  static String sanitizeHtml(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) return '';
    try {
      final fragment = _parseHtmlFragment(_truncateHtmlInput(trimmed));
      final buffer = StringBuffer();
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      for (final node in fragment.nodes) {
        _appendSanitizedHtml(buffer, node, budget, 0);
      }
      return buffer.toString().trim();
    } on Exception {
      return '';
    }
  }

  static String simplifyHtmlForWebView(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) return '';
    try {
      final fragment = _parseHtmlFragment(_truncateHtmlInput(trimmed));
      final buffer = StringBuffer();
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      for (final node in fragment.nodes) {
        _appendSimplifiedWebViewHtml(buffer, node, budget, 0);
      }
      final simplified = buffer.toString().trim();
      if (simplified.isNotEmpty) {
        return simplified;
      }
    } on Exception {
      // Fall back to the standard sanitizer below.
    }
    return sanitizeHtml(trimmed);
  }

  static bool webViewSimplificationLosesContent(String html) {
    final originalText = toPlainText(html).trim();
    if (originalText.isEmpty) {
      return false;
    }
    final simplifiedText = toPlainText(simplifyHtmlForWebView(html)).trim();
    if (simplifiedText.isEmpty) {
      return true;
    }
    final originalLength = originalText.length;
    final simplifiedLength = simplifiedText.length;
    if (simplifiedLength * 2 < originalLength) {
      return true;
    }
    final originalLines = '\n'.allMatches(originalText).length + 1;
    final simplifiedLines = '\n'.allMatches(simplifiedText).length + 1;
    return originalLines >= 3 && simplifiedLines == 1;
  }

  static String? canonicalizeHtml(String? html) {
    final trimmed = html?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final sanitized = sanitizeHtml(trimmed);
    if (sanitized.isEmpty) return null;
    final collapsed = sanitized.replaceAll(_spaceCollapse, ' ');
    final normalized = collapsed
        .replaceAll(_multiLineBreaks, _doubleLineBreak)
        .trim();
    return normalized.isEmpty ? null : normalized;
  }

  static String toPlainText(String html, {bool includeLinkTargets = true}) =>
      _plainTextFromHtml(html, includeLinkTargets: includeLinkTargets).text;

  static String? toCompletePlainText(
    String html, {
    bool includeLinkTargets = true,
  }) {
    if (html.length > _maxHtmlInputLength) return null;
    final result = _plainTextFromHtml(
      html,
      includeLinkTargets: includeLinkTargets,
    );
    return result.exceededBudget ? null : result.text;
  }

  static ({String text, bool exceededBudget}) _plainTextFromHtml(
    String html, {
    bool includeLinkTargets = true,
  }) {
    try {
      final fragment = _parseHtmlFragment(_truncateHtmlInput(html));
      final buffer = StringBuffer();
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      _appendPlainText(
        buffer,
        fragment.nodes,
        budget,
        0,
        includeLinkTargets: includeLinkTargets,
      );
      return (
        text: _normalizePlainText(buffer.toString()),
        exceededBudget: html.length > _maxHtmlInputLength || budget.exceeded,
      );
    } on Exception {
      return (text: '', exceededBudget: true);
    }
  }

  static bool isBlockTagForText(String? tag) => _blockTags.contains(tag);

  static bool containsRecognizedHtml(String text) {
    final openingTags = <String>{};
    final tags = RegExp(
      r'<(/?)([a-z][a-z0-9:-]*)(?=[\s/>])[^>]*>',
      caseSensitive: false,
    ).allMatches(text);
    for (final match in tags) {
      final tag = match.group(2)!.toLowerCase();
      if (_blockTags.contains(tag) ||
          _sanitizedAllowedTags.contains(tag) ||
          _plainTextHtmlTags.contains(tag) ||
          _plainTextHtmlIgnoredTags.contains(tag) ||
          _webViewRemovedTags.contains(tag)) {
        return true;
      }
      if (match.group(1)!.isEmpty) {
        openingTags.add(tag);
      } else if (openingTags.contains(tag)) {
        return true;
      }
    }
    return false;
  }

  static String toEmailBodyDisplayText(
    String html, {
    bool preserveParagraphs = true,
  }) => _normalizeEmailDisplayLines(
    _emailTextFromNodes(
      emailBodyDisplayDom(html)?.nodes ?? const [],
      preserveParagraphs: preserveParagraphs,
    ),
  ).trim();

  static dom.Element? emailBodyDisplayDom(String html) =>
      _emailBodyDisplayDom(html, retainImages: false);

  static bool hasEmailBodyContent(String? html) {
    final source = normalizeHtml(html);
    if (source == null) return false;
    final cached = cachedEmailDerivations(source);
    if (cached != null &&
        (cached.visibleBodyText.isNotEmpty ||
            cached.containsOriginalRemoteImages ||
            cached.containsCidImages ||
            cached.exceededBudget)) {
      return true;
    }
    final preview = emailPreviewDom(source);
    return preview.hasMedia || preview.body?.text.trim().isNotEmpty == true;
  }

  static ({dom.Element? body, bool hasMedia}) emailPreviewDom(String html) {
    final body = _emailBodyDisplayDom(html, retainImages: true);
    if (body == null) return (body: null, hasMedia: false);
    final hasMedia = body.querySelector('img,hr') != null;
    for (final image in body.querySelectorAll('img')) {
      image.replaceWith(_imageAlternative(image) ?? dom.Text(' '));
    }
    return (body: body, hasMedia: hasMedia);
  }

  static dom.Element? _emailBodyDisplayDom(
    String html, {
    required bool retainImages,
  }) {
    final document = parseDocument(_truncateHtmlInput(html));
    _limitEmailBodyNodes(
      document.nodes,
      _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      ),
      0,
    );
    for (final element in document.querySelectorAll(
      _emailRecoveryContainerTags.join(','),
    )) {
      if (_isHiddenEmailElement(element) ||
          _hasRecoverableEmailHidingStyle(element.attributes['style'])) {
        continue;
      }
      element.replaceWith(
        dom.Element.tag(_blockTags.contains(element.localName) ? 'div' : 'span')
          ..attributes.addAll(element.attributes)
          ..nodes.addAll(element.nodes.toList()),
      );
    }
    _prepareStaticEmailContentNodes(
      document.nodes,
      _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      ),
      0,
      restoreSubstantialHiddenEmailBody: _inspectVisibleEmailText(
        document.nodes,
      ).envelopeOnly,
    );
    for (final element in document.querySelectorAll('*')) {
      if (_isBlockedWebViewElement(element) ||
          _plainTextHtmlIgnoredTags.contains(element.localName) ||
          _isHiddenEmailElement(element) ||
          _hasRecoverableEmailHidingStyle(element.attributes['style'])) {
        element.replaceWith(dom.Text(' '));
      } else if (element.localName == 'img') {
        if (retainImages && !_isTrackerOrSpacerEmailImage(element)) {
          final src = element.attributes[_srcAttribute] ?? '';
          final uri = Uri.tryParse(src.trim());
          if ((uri != null && uri.isScheme('cid') && uri.path.isNotEmpty) ||
              _sanitizeUriValue(src, _sanitizedImageSchemes) != null) {
            continue;
          }
        }
        element.replaceWith(_imageAlternative(element) ?? dom.Text(' '));
      } else if (_flutterTableCellTags.contains(element.localName)) {
        element.replaceWith(
          dom.Element.tag('div')..nodes.addAll(element.nodes.toList()),
        );
      }
    }
    return document.body;
  }

  static void _limitEmailBodyNodes(
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    for (var index = 0; index < nodes.length; index++) {
      if (!budget.allow(depth)) {
        nodes.removeRange(index, nodes.length);
        return;
      }
      _limitEmailBodyNodes(nodes[index].nodes, budget, depth + 1);
    }
  }

  static String toEmailDisplayText(
    String preparedHtml, {
    bool includeLinkTargets = true,
  }) {
    final fragment = _parseHtmlFragment(_truncateHtmlInput(preparedHtml));
    return _normalizeEmailDisplayLines(
      _emailTextFromNodes(
        fragment.nodes,
        includeLinkTargets: includeLinkTargets,
      ),
    ).trim();
  }

  static void visitEmailDisplayText(
    dom.Element body, {
    required void Function(String) onText,
    required void Function(bool opening) onQuote,
  }) {
    final boundaries = <({bool opening, int offset})>[];
    final raw = _emailTextFromNodes(
      body.nodes,
      onQuoteBoundary: (opening, offset) =>
          boundaries.add((opening: opening, offset: offset)),
    );
    var cursor = 0;
    for (final boundary in boundaries) {
      if (boundary.offset > cursor) {
        onText(
          _normalizeEmailDisplayLines(raw.substring(cursor, boundary.offset)),
        );
      }
      onQuote(boundary.opening);
      cursor = boundary.offset;
    }
    if (cursor < raw.length) {
      onText(_normalizeEmailDisplayLines(raw.substring(cursor)));
    }
  }

  static String _emailTextFromNodes(
    List<dom.Node> nodes, {
    bool includeLinkTargets = true,
    bool preserveParagraphs = true,
    void Function(bool, int)? onQuoteBoundary,
  }) {
    final buffer = StringBuffer();
    _appendPlainText(
      buffer,
      nodes,
      _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      ),
      0,
      includeLinkTargets: includeLinkTargets,
      preserveParagraphs: preserveParagraphs,
      onQuoteBoundary: onQuoteBoundary,
    );
    return buffer.toString();
  }

  static String _normalizeEmailDisplayLines(String value) => value
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map((line) => line.trim())
      .join('\n');

  static const int _maxEmailDerivationEntries = 256;
  static const int _maxEmailDerivationCacheBytes = 4 * 1024 * 1024;
  static final LinkedHashMap<
    String,
    ({EmailHtmlDerivation derivation, int retainedBytes})
  >
  _emailDerivationsByDigest =
      LinkedHashMap<
        String,
        ({EmailHtmlDerivation derivation, int retainedBytes})
      >();
  static int _emailDerivationCacheBytes = 0;
  static final Map<String, Completer<void>> _emailDerivationPrecacheKeys = {};

  static EmailHtmlDerivation emailDerivations(String normalizedHtml) {
    final key = emailDerivationCacheKey(normalizedHtml);
    final cached = _cachedEmailDerivationForKey(key);
    if (cached != null) {
      return cached;
    }
    final prepared = _prepareEmailHtmlForFlutterHtmlWithBudget(
      normalizedHtml,
      allowRemoteImages: false,
    );
    final preparedFlutterHtml = prepared.html;
    final visibleBodyText = toPlainText(
      preparedFlutterHtml,
      includeLinkTargets: false,
    ).trim();
    final linkExpandedBodyText = toPlainText(
      preparedFlutterHtml,
      includeLinkTargets: true,
    ).trim();
    final hasRemoteImages = containsRenderableRemoteImages(normalizedHtml);
    final hasBlockedContent = containsBlockedWebViewContent(normalizedHtml);
    final derivation = (
      preparedFlutterHtml: preparedFlutterHtml,
      exceededBudget:
          prepared.exceededBudget || prepared.inspectionExceededBudget,
      visibleBodyText: visibleBodyText,
      isPlainTextHtml: isPlainTextHtml(normalizedHtml),
      hasHiddenLinkTargets: linkExpandedBodyText != visibleBodyText,
      containsRemoteImages: hasRemoteImages,
      containsOriginalRemoteImages:
          hasRemoteImages ||
          (hasBlockedContent && _containsOriginalRemoteImages(normalizedHtml)),
      containsBlockedWebViewContent: hasBlockedContent,
      containsCidImages: containsCidImages(normalizedHtml),
    );
    _putEmailDerivation(key, derivation);
    return derivation;
  }

  static EmailHtmlDerivation? cachedEmailDerivations(String normalizedHtml) {
    return _cachedEmailDerivationForKey(
      emailDerivationCacheKey(normalizedHtml),
    );
  }

  static Future<bool> precacheEmailDerivations(
    Iterable<String> normalizedHtmlBodies,
  ) async {
    final pending = <String>[];
    final pendingKeys = <String>[];
    final existing = <Future<void>>[];
    for (final normalizedHtml in normalizedHtmlBodies) {
      final key = emailDerivationCacheKey(normalizedHtml);
      if (_emailDerivationsByDigest.containsKey(key)) continue;
      final inProgress = _emailDerivationPrecacheKeys[key];
      if (inProgress != null) {
        existing.add(inProgress.future);
        continue;
      }
      _emailDerivationPrecacheKeys[key] = Completer<void>();
      pending.add(normalizedHtml);
      pendingKeys.add(key);
    }
    if (pending.isEmpty) {
      await Future.wait(existing);
      return false;
    }
    try {
      final derivations = await compute(
        _deriveEmailHtmlDerivationsForCache,
        List<String>.unmodifiable(pending),
      );
      for (final item in derivations) {
        final normalizedHtml = item['normalizedHtml'];
        final preparedFlutterHtml = item['preparedFlutterHtml'];
        final visibleBodyText = item['visibleBodyText'];
        final isPlainTextHtml = item['isPlainTextHtml'];
        final hasHiddenLinkTargets = item['hasHiddenLinkTargets'];
        final containsRemoteImages = item['containsRemoteImages'];
        final containsOriginalRemoteImages =
            item['containsOriginalRemoteImages'];
        final containsBlockedWebViewContent =
            item['containsBlockedWebViewContent'];
        final containsCidImages = item['containsCidImages'];
        final exceededBudget = item['exceededBudget'];
        if (normalizedHtml is! String ||
            preparedFlutterHtml is! String ||
            visibleBodyText is! String ||
            isPlainTextHtml is! bool ||
            hasHiddenLinkTargets is! bool ||
            containsRemoteImages is! bool ||
            containsOriginalRemoteImages is! bool ||
            containsBlockedWebViewContent is! bool ||
            containsCidImages is! bool ||
            exceededBudget is! bool) {
          continue;
        }
        _putEmailDerivation(emailDerivationCacheKey(normalizedHtml), (
          preparedFlutterHtml: preparedFlutterHtml,
          exceededBudget: exceededBudget,
          visibleBodyText: visibleBodyText,
          isPlainTextHtml: isPlainTextHtml,
          hasHiddenLinkTargets: hasHiddenLinkTargets,
          containsRemoteImages: containsRemoteImages,
          containsOriginalRemoteImages: containsOriginalRemoteImages,
          containsBlockedWebViewContent: containsBlockedWebViewContent,
          containsCidImages: containsCidImages,
        ));
      }
    } finally {
      for (final key in pendingKeys) {
        _emailDerivationPrecacheKeys.remove(key)?.complete();
      }
    }
    await Future.wait(existing);
    return true;
  }

  static EmailHtmlDerivation? _cachedEmailDerivationForKey(String key) {
    final cached = _emailDerivationsByDigest.remove(key);
    if (cached == null) {
      return null;
    }
    _emailDerivationsByDigest[key] = cached;
    return cached.derivation;
  }

  static void _putEmailDerivation(String key, EmailHtmlDerivation derivation) {
    final retainedBytes = _emailDerivationRetainedBytes(key, derivation);
    final replaced = _emailDerivationsByDigest.remove(key);
    if (replaced != null) {
      _emailDerivationCacheBytes -= replaced.retainedBytes;
    }
    _emailDerivationsByDigest[key] = (
      derivation: derivation,
      retainedBytes: retainedBytes,
    );
    _emailDerivationCacheBytes += retainedBytes;
    while (_emailDerivationsByDigest.length > _maxEmailDerivationEntries ||
        _emailDerivationCacheBytes > _maxEmailDerivationCacheBytes) {
      final removed = _emailDerivationsByDigest.remove(
        _emailDerivationsByDigest.keys.first,
      );
      if (removed == null) {
        break;
      }
      _emailDerivationCacheBytes -= removed.retainedBytes;
    }
  }

  static String emailDerivationCacheKey(String normalizedHtml) {
    final digest = sha256.convert(utf8.encode(normalizedHtml));
    return '${normalizedHtml.length}:$digest';
  }

  static int _emailDerivationRetainedBytes(
    String key,
    EmailHtmlDerivation derivation,
  ) =>
      key.length +
      utf8.encode(derivation.preparedFlutterHtml).length +
      utf8.encode(derivation.visibleBodyText).length +
      (derivation.isPlainTextHtml ? 1 : 0) +
      (derivation.hasHiddenLinkTargets ? 1 : 0) +
      (derivation.containsRemoteImages ? 1 : 0) +
      (derivation.containsOriginalRemoteImages ? 1 : 0) +
      (derivation.containsBlockedWebViewContent ? 1 : 0) +
      (derivation.containsCidImages ? 1 : 0);

  @visibleForTesting
  static void resetEmailDerivationCacheForTesting() {
    _emailDerivationsByDigest.clear();
    _emailDerivationCacheBytes = 0;
  }

  @visibleForTesting
  static int emailDerivationCacheEntryCountForTesting() =>
      _emailDerivationsByDigest.length;

  static bool looksLikeCssBodyText(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty ||
        !normalized.contains('{') ||
        !normalized.contains('}') ||
        !normalized.contains(':')) {
      return false;
    }
    return RegExp(
      r'(?:^|[{};\s])(?:@media|@font-face|background|border|color|display|font|height|line-height|margin|padding|text-|width)\b',
    ).hasMatch(normalized);
  }

  static bool shouldRenderRichEmailHtml({
    required String? normalizedHtmlBody,
    required String? normalizedHtmlText,
    required String renderedText,
    EmailHtmlDerivation? derivation,
  }) {
    if (normalizedHtmlBody == null) {
      return false;
    }
    if (derivation?.hasHiddenLinkTargets == true) {
      return true;
    }
    if (derivation?.isPlainTextHtml ??
        HtmlContentCodec.isPlainTextHtml(normalizedHtmlBody)) {
      return false;
    }
    final comparableRenderedText = _normalizePlainText(renderedText);
    if (comparableRenderedText.isEmpty) {
      return true;
    }
    final comparableHtmlText = _normalizePlainText(normalizedHtmlText ?? '');
    if (comparableHtmlText.isEmpty) {
      return true;
    }
    return comparableRenderedText != comparableHtmlText;
  }

  static List<String> imageSources(String html) =>
      _imageSources(html, includeResponsiveSources: false);

  static bool _containsOriginalRemoteImages(String html) => _imageSources(
    html,
    includeResponsiveSources: true,
  ).any((source) => source.startsWith('//') || _isRemoteImageSource(source));

  static List<String> _imageSources(
    String html, {
    required bool includeResponsiveSources,
  }) {
    try {
      final fragment = _parseHtmlFragment(_truncateHtmlInput(html));
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      final sources = <String>[];
      final seenSources = <String>{};
      _collectImageSources(
        fragment.nodes,
        sources,
        seenSources,
        budget,
        0,
        includeResponsiveSources: includeResponsiveSources,
      );
      return sources;
    } on Exception {
      return const <String>[];
    }
  }

  static bool containsRemoteImages(String html) {
    for (final source in imageSources(html)) {
      if (_isRemoteImageSource(source)) return true;
    }
    return false;
  }

  static bool containsRenderableRemoteImages(String html) {
    if (!containsRemoteImages(html)) {
      return false;
    }
    try {
      final document = _prepareEmailHtmlDocument(
        html,
        allowRemoteImages: true,
        includeWebViewChrome: false,
      );
      final sources = <String>[];
      _collectImageSources(
        document.nodes,
        sources,
        <String>{},
        _HtmlNodeBudget(
          maxNodes: _maxHtmlNodeCount,
          maxDepth: _maxHtmlDepth,
          maxDuration: _maxHtmlParseDuration,
        ),
        0,
      );
      for (final source in sources) {
        if (_isRemoteImageSource(source)) return true;
      }
    } on Exception {
      return false;
    }
    return false;
  }

  static bool containsCidImages(String html) {
    for (final source in imageSources(html)) {
      final uri = Uri.tryParse(source);
      final scheme = uri?.scheme.trim().toLowerCase();
      if (scheme == 'cid') return true;
    }
    return false;
  }

  static bool _isRemoteImageSource(String source) {
    final uri = Uri.tryParse(source);
    final scheme = uri?.scheme.trim().toLowerCase();
    return _remoteImageSchemes.contains(scheme);
  }

  static bool containsBlockedWebViewContent(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    try {
      final fragment = _parseHtmlFragment(_truncateHtmlInput(trimmed));
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      return _containsBlockedWebViewNodes(fragment.nodes, budget, 0) ||
          _blockedMalformedWebViewMarkupPattern.hasMatch(trimmed);
    } on Exception {
      return _blockedWebViewContentPattern.hasMatch(trimmed);
    }
  }

  static String prepareEmailHtmlForFlutterHtml(
    String html, {
    required bool allowRemoteImages,
    void Function(dom.Element body)? prepareDisplayBody,
  }) {
    try {
      return _prepareEmailHtmlForFlutterHtmlWithBudget(
        html,
        allowRemoteImages: allowRemoteImages,
        prepareDisplayBody: prepareDisplayBody,
      ).html;
    } on Exception {
      return sanitizeHtml(html);
    }
  }

  static ({String html, bool exceededBudget, bool inspectionExceededBudget})?
  prepareEmailHtmlForFlutterHtmlResult(
    String html, {
    required bool allowRemoteImages,
  }) {
    if (html.length > _maxHtmlInputLength) return null;
    try {
      return _prepareEmailHtmlForFlutterHtmlWithBudget(
        html,
        allowRemoteImages: allowRemoteImages,
      );
    } on Exception {
      return null;
    }
  }

  static ({String html, bool exceededBudget, bool inspectionExceededBudget})
  _prepareEmailHtmlForFlutterHtmlWithBudget(
    String html, {
    required bool allowRemoteImages,
    void Function(dom.Element body)? prepareDisplayBody,
  }) {
    final prepared = _prepareFlutterHtmlDocument(
      html,
      allowRemoteImages: allowRemoteImages,
      prepareDisplayBody: prepareDisplayBody,
    );
    for (final style in prepared.document.querySelectorAll('style')) {
      style.remove();
    }
    final body = prepared.document.body;
    return (
      html: body == null
          ? serializeHtml(prepared.document).trim()
          : serializeHtml(body, childrenOnly: true).trim(),
      exceededBudget: prepared.exceededBudget,
      inspectionExceededBudget: prepared.inspectionExceededBudget,
    );
  }

  static String prepareEmailHtmlForWebView(
    String html, {
    required bool allowRemoteImages,
  }) {
    try {
      final document = _prepareEmailHtmlDocument(
        html,
        allowRemoteImages: allowRemoteImages,
        includeWebViewChrome: true,
      );
      return serializeHtml(document);
    } on Exception {
      final simplified = simplifyHtmlForWebView(html);
      try {
        final fallbackDocument = _prepareEmailHtmlDocument(
          simplified,
          allowRemoteImages: allowRemoteImages,
          includeWebViewChrome: true,
        );
        return serializeHtml(fallbackDocument);
      } on Exception {
        return simplified;
      }
    }
  }

  static dom.Document _prepareEmailHtmlDocument(
    String html, {
    required bool allowRemoteImages,
    required bool includeWebViewChrome,
  }) {
    final document = parseDocument(_truncateHtmlInput(html));
    final restoreSubstantialHiddenEmailBody = _inspectVisibleEmailText(
      document.nodes,
    ).envelopeOnly;
    _prepareStaticEmailContentNodes(
      document.nodes,
      _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      ),
      0,
      restoreSubstantialHiddenEmailBody: restoreSubstantialHiddenEmailBody,
    );
    if (includeWebViewChrome) {
      final head =
          document.head ??
          (() {
            final createdHead = dom.Element.tag('head');
            final htmlElement = document.documentElement;
            final body = document.body;
            if (htmlElement != null) {
              final bodyIndex = body == null
                  ? -1
                  : htmlElement.nodes.indexOf(body);
              if (bodyIndex >= 0) {
                htmlElement.nodes.insert(bodyIndex, createdHead);
              } else {
                htmlElement.append(createdHead);
              }
            }
            return createdHead;
          })();
      for (final viewport in head.querySelectorAll('meta[name="viewport"]')) {
        viewport.remove();
      }
      head.append(
        dom.Element.tag('meta')
          ..attributes['name'] = 'viewport'
          ..attributes['content'] = _standardWebViewViewportContent,
      );
      final styleElement = document.createElement('style')
        ..id = _standardWebViewStyleElementId
        ..text = _standardWebViewBaseStyle;
      head.append(styleElement);
    }
    _normalizeWebViewNodes(
      document.nodes,
      allowRemoteImages: allowRemoteImages,
    );
    _trimLeadingWebViewWhitespace(document.body);
    return document;
  }

  static ({
    dom.Document document,
    bool exceededBudget,
    bool inspectionExceededBudget,
  })
  _prepareFlutterHtmlDocument(
    String html, {
    required bool allowRemoteImages,
    void Function(dom.Element body)? prepareDisplayBody,
  }) {
    final document = parseDocument(_truncateHtmlInput(html));
    final structuralBudget = _HtmlNodeBudget(
      maxNodes: _maxHtmlNodeCount,
      maxDepth: _maxHtmlDepth,
      maxDuration: _maxHtmlParseDuration,
    );
    _boundHtmlNodes(document.nodes, structuralBudget, 0);
    final visibleText = _inspectVisibleEmailText(document.nodes);
    final contentBudget = _HtmlNodeBudget(
      maxNodes: _maxHtmlNodeCount,
      maxDepth: _maxHtmlDepth,
      maxDuration: _maxHtmlParseDuration,
    );
    _prepareStaticEmailContentNodes(
      document.nodes,
      contentBudget,
      0,
      restoreSubstantialHiddenEmailBody: visibleText.envelopeOnly,
    );
    final body = document.body;
    if (prepareDisplayBody != null && body != null) prepareDisplayBody(body);
    _normalizeFlutterHtmlNodes(
      document.nodes,
      allowRemoteImages: allowRemoteImages,
    );
    _removeFlutterPreviewVisualNodes(document.nodes);
    _flattenFlutterTableLayout(document.nodes);
    _trimEmptyFlutterHtmlNodes(document.nodes);
    _normalizeFlutterPreviewBreaks(document.nodes);
    _trimEmptyFlutterHtmlNodes(document.nodes);
    return (
      document: document,
      exceededBudget:
          html.length > _maxHtmlInputLength ||
          structuralBudget.exceeded ||
          contentBudget.exceeded,
      inspectionExceededBudget: visibleText.exceededBudget,
    );
  }

  static void _boundHtmlNodes(
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    var index = 0;
    while (index < nodes.length) {
      if (!budget.allow(depth)) {
        nodes.removeRange(index, nodes.length);
        return;
      }
      final layout = _nestedFlutterLayoutTable(nodes[index]);
      if (layout != null) {
        for (var removed = 1; removed < layout.removedNodes; removed++) {
          if (!budget.allow(depth)) {
            nodes.removeRange(index, nodes.length);
            return;
          }
        }
        nodes[index] = layout.table;
        continue;
      }
      _boundHtmlNodes(nodes[index].nodes, budget, depth + 1);
      index += 1;
    }
  }

  static ({dom.Element table, int removedNodes})? _nestedFlutterLayoutTable(
    dom.Node node,
  ) {
    if (node is! dom.Element ||
        node.localName != 'table' ||
        !const {
          'presentation',
          'none',
        }.contains(node.attributes['role']?.trim().toLowerCase())) {
      return null;
    }
    var wrapper = node;
    var removedNodes = 0;
    for (final tags in const [
      {'tbody', 'thead', 'tfoot', 'tr'},
      {'tr', 'td'},
      {'td', 'table'},
      {'table'},
    ]) {
      if (_isHiddenEmailElement(wrapper) ||
          _hasRecoverableEmailHidingStyle(wrapper.attributes['style']) ||
          wrapper.attributes.keys.any((attribute) {
            final name = attribute.toString().toLowerCase();
            return name.startsWith('aria-') ||
                (name != 'role' &&
                    _shouldKeepFlutterHtmlAttribute(wrapper.localName!, name));
          }) ||
          wrapper.nodes.length > _maxHtmlNodeCount) {
        return null;
      }
      dom.Element? child;
      for (final candidate in wrapper.nodes) {
        if (candidate is dom.Comment ||
            (candidate is dom.Text && candidate.text.trim().isEmpty)) {
          continue;
        }
        if (candidate is! dom.Element || child != null) return null;
        child = candidate;
      }
      if (child == null || !tags.contains(child.localName)) return null;
      removedNodes += wrapper.nodes.length;
      if (child.localName == 'table') {
        if (wrapper.localName != 'td') return null;
        return (table: child, removedNodes: removedNodes);
      }
      wrapper = child;
    }
    return null;
  }

  static void _prepareStaticEmailContentNodes(
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth, {
    required bool restoreSubstantialHiddenEmailBody,
  }) {
    var index = 0;
    while (index < nodes.length) {
      if (!budget.allow(depth)) {
        return;
      }
      final node = nodes[index];
      if (node is! dom.Element) {
        index++;
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'a' &&
          node.attributes.containsKey(_hrefAttribute) &&
          _sanitizeUriValue(
                node.attributes[_hrefAttribute] ?? '',
                _sanitizedLinkSchemes,
              ) ==
              null &&
          (_isHiddenEmailElement(node) ||
              _hasRecoverableEmailHidingStyle(node.attributes['style']))) {
        node.remove();
        continue;
      }
      if (tag == 'form') {
        final replacement = _formEmailRecoveryReplacement(node);
        if (replacement == null) {
          index++;
          continue;
        }
        nodes[index] = replacement;
        _prepareStaticEmailContentNodes(
          replacement.nodes,
          budget,
          depth + 1,
          restoreSubstantialHiddenEmailBody: restoreSubstantialHiddenEmailBody,
        );
        index++;
        continue;
      }
      if (_emailRecoveryStaticReplacementTags.contains(tag)) {
        final replacement = _staticEmailRecoveryReplacement(node);
        if (replacement == null) {
          index++;
          continue;
        }
        nodes[index] = replacement;
        index++;
        continue;
      }
      if (_shouldRestoreEmailElementVisibility(node)) {
        _removeUnsafeEmailRecoveryDescendants(node);
        _restoreEmailElementVisibility(node);
        if (tag == 'a') {
          _ensureVisibleEmailRecoveryLinkLabel(node);
        }
      } else if (_isHiddenEmailElement(node) ||
          _hasRecoverableEmailHidingStyle(node.attributes['style'])) {
        final replacementNodes = _hiddenEmailRecoveryReplacementNodes(node);
        if (replacementNodes.isNotEmpty) {
          nodes.removeAt(index);
          for (
            var offset = replacementNodes.length - 1;
            offset >= 0;
            offset--
          ) {
            nodes.insert(index, replacementNodes[offset]);
          }
          index += replacementNodes.length;
          continue;
        }
        if (restoreSubstantialHiddenEmailBody &&
            _hasSubstantialHiddenEmailBodyText(node)) {
          _restoreSubstantialHiddenEmailBody(node);
          index++;
          continue;
        } else {
          node.remove();
          continue;
        }
      }
      if (node.nodes.isNotEmpty) {
        _prepareStaticEmailContentNodes(
          node.nodes,
          budget,
          depth + 1,
          restoreSubstantialHiddenEmailBody: restoreSubstantialHiddenEmailBody,
        );
      }
      index++;
    }
  }

  static void _restoreSubstantialHiddenEmailBody(dom.Element element) {
    _removeUnsafeEmailRecoveryDescendants(element);
    _restoreEmailElementVisibility(element);
    for (final descendant in element.querySelectorAll('*')) {
      _restoreEmailElementVisibility(descendant);
    }
  }

  static ({bool envelopeOnly, bool exceededBudget}) _inspectVisibleEmailText(
    List<dom.Node> nodes,
  ) {
    final buffer = StringBuffer();
    final budget = _HtmlNodeBudget(
      maxNodes: _maxHtmlNodeCount,
      maxDepth: _maxHtmlDepth,
      maxDuration: _maxHtmlParseDuration,
    );
    _appendVisibleEmailText(buffer, nodes, budget, 0);
    return (
      envelopeOnly: _looksLikeForwardedEnvelopeOnlyText(
        _normalizePlainText(buffer.toString()),
      ),
      exceededBudget: budget.exceeded,
    );
  }

  static void _appendVisibleEmailText(
    StringBuffer buffer,
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    for (final node in nodes) {
      if (!budget.allow(depth)) {
        return;
      }
      if (node is dom.Text) {
        buffer
          ..write(node.text)
          ..write(' ');
        continue;
      }
      if (node is! dom.Element) {
        if (node.nodes.isNotEmpty) {
          _appendVisibleEmailText(buffer, node.nodes, budget, depth + 1);
        }
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (_emailRecoveryExcludedTextTags.contains(tag) ||
          _isHiddenEmailElement(node) ||
          _hasRecoverableEmailHidingStyle(node.attributes['style'])) {
        continue;
      }
      if (_lineBreakTags.contains(tag)) {
        _appendLineBreak(buffer);
        continue;
      }
      final isBlock = _blockTags.contains(tag);
      if (isBlock) {
        _appendLineBreak(buffer);
      }
      _appendVisibleEmailText(buffer, node.nodes, budget, depth + 1);
      if (isBlock) {
        _appendLineBreak(buffer);
      }
    }
  }

  static bool _hasSubstantialHiddenEmailBodyText(dom.Element element) {
    final text = _safeEmailRecoveryText(element);
    if (_looksLikeForwardedEnvelopeOnlyText(text)) {
      return false;
    }
    if (text.length < 160) {
      return false;
    }
    final words = RegExp(r'\S+').allMatches(text).length;
    if (words < 18) {
      return false;
    }
    return true;
  }

  static bool _looksLikeForwardedEnvelopeOnlyText(String text) {
    final normalized = _normalizePlainText(text);
    if (normalized.isEmpty) {
      return false;
    }
    final lines = normalized
        .split(_lineBreak)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.length < 3 || lines.length > 8) {
      return false;
    }
    var hasKnownForwardedHeader = false;
    for (final line in lines) {
      final header = _forwardedEnvelopeHeaderForLine(line);
      if (header == null) {
        return false;
      }
      if (const <String>{'date', 'from', 'to', 'subject'}.contains(header)) {
        hasKnownForwardedHeader = true;
      }
    }
    return hasKnownForwardedHeader;
  }

  static String? _forwardedEnvelopeHeaderForLine(String line) {
    final separatorIndex = line.indexOf(':');
    if (separatorIndex <= 0 || separatorIndex > 32) {
      return null;
    }
    final header = line
        .substring(0, separatorIndex)
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (const <String>{
      'date',
      'sent',
      'from',
      'to',
      'cc',
      'bcc',
      'reply-to',
      'subject',
    }.contains(header)) {
      return header;
    }
    return null;
  }

  static dom.Element? _formEmailRecoveryReplacement(dom.Element element) {
    if (!_hasUsefulFormEmailRecoveryContent(element)) {
      return null;
    }
    final replacement = dom.Element.tag(
      _emailRecoveryReplacementTagFor(element),
    );
    _restoreEmailElementVisibility(element);
    replacement.nodes.addAll(element.nodes.toList());
    return replacement;
  }

  static bool _hasUsefulFormEmailRecoveryContent(dom.Element element) {
    if (_isUsefulEmailRecoveryLabel(_safeEmailRecoveryText(element))) {
      return true;
    }
    for (final descendant in element.querySelectorAll(
      'button, input, option, select, textarea',
    )) {
      final tag = (descendant.localName ?? '').toLowerCase();
      final label = tag == 'input'
          ? _emailRecoveryInputLabel(descendant)
          : _emailRecoveryLabelForElement(descendant);
      if (_isUsefulEmailRecoveryLabel(label ?? '')) {
        return true;
      }
    }
    return false;
  }

  static dom.Element? _staticEmailRecoveryReplacement(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    final label = tag == 'input'
        ? _emailRecoveryInputLabel(element)
        : _emailRecoveryLabelForElement(element);
    final normalizedLabel = _normalizePlainText(label ?? '');
    if (!_isUsefulEmailRecoveryLabel(normalizedLabel)) {
      return null;
    }
    return dom.Element.tag(_emailRecoveryReplacementTagFor(element))
      ..text = normalizedLabel;
  }

  static String _emailRecoveryReplacementTagFor(dom.Element element) {
    final parentTag = (element.parent?.localName ?? '').toLowerCase();
    if (parentTag == 'tr') {
      return 'td';
    }
    if (const <String>{
      'a',
      'b',
      'code',
      'em',
      'i',
      'label',
      'p',
      'small',
      'span',
      'strong',
      'sub',
      'sup',
      'u',
    }.contains(parentTag)) {
      return 'span';
    }
    return 'div';
  }

  static bool _shouldRestoreEmailElementVisibility(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    if (tag == 'img' && _isTrackerOrSpacerEmailImage(element)) {
      return false;
    }
    if (tag == 'a' && element.attributes.containsKey(_hrefAttribute)) {
      if (!_isHiddenEmailElement(element) &&
          !_hasRecoverableEmailHidingStyle(element.attributes['style'])) {
        return false;
      }
      return _sanitizeUriValue(
                element.attributes[_hrefAttribute] ?? '',
                _sanitizedLinkSchemes,
              ) !=
              null &&
          _isUsefulEmailRecoveryLabel(_emailRecoveryLabelForElement(element));
    }
    return _isRecoverableEmailContentRoot(element);
  }

  static void _restoreEmailElementVisibility(dom.Element element) {
    element.attributes.remove('hidden');
    final ariaHidden = element.attributes['aria-hidden']?.trim().toLowerCase();
    if (ariaHidden == 'true') {
      element.attributes.remove('aria-hidden');
    }
    final style = element.attributes['style'];
    if (style == null || style.trim().isEmpty) {
      return;
    }
    final restoredStyle = _stripRecoverableEmailHidingStyle(style);
    if (restoredStyle == null) {
      element.attributes.remove('style');
    } else {
      element.attributes['style'] = restoredStyle;
    }
  }

  static String? _stripRecoverableEmailHidingStyle(String style) {
    final rawDeclarations = style.trim();
    if (rawDeclarations.isEmpty) {
      return null;
    }
    final stripOverflowHidden = _containsZeroBoxHidingDeclaration(
      rawDeclarations,
    );
    final declarations = <String>[];
    for (final declaration in rawDeclarations.split(';')) {
      final parts = _parseCssDeclaration(declaration);
      if (parts == null) {
        continue;
      }
      if (_isRecoverableHidingStyleDeclaration(
        parts.property,
        parts.value,
        stripOverflowHidden: stripOverflowHidden,
      )) {
        continue;
      }
      declarations.add('${parts.property}: ${parts.value}');
    }
    if (declarations.isEmpty) {
      return null;
    }
    return declarations.join('; ');
  }

  static void _removeUnsafeEmailRecoveryDescendants(dom.Element element) {
    for (final descendant in element.querySelectorAll('a').toList()) {
      final href = descendant.attributes[_hrefAttribute];
      if (href == null) {
        continue;
      }
      final safeHref = _sanitizeUriValue(href, _sanitizedLinkSchemes);
      if (safeHref == null) {
        descendant.remove();
      } else {
        descendant.attributes[_hrefAttribute] = safeHref;
      }
    }
    for (final descendant in element.querySelectorAll('img').toList()) {
      if (_isTrackerOrSpacerEmailImage(descendant)) {
        descendant.remove();
      }
    }
  }

  static void _ensureVisibleEmailRecoveryLinkLabel(dom.Element element) {
    if (_safeEmailRecoveryText(element).isNotEmpty) {
      return;
    }
    final label = _emailRecoveryLabelForElement(element);
    final normalizedLabel = _normalizePlainText(label);
    if (normalizedLabel.isEmpty) {
      return;
    }
    element.nodes.clear();
    element.append(dom.Text(normalizedLabel));
  }

  static String? _emailRecoveryInputLabel(dom.Element element) {
    for (final attribute in const <String>[
      'aria-label',
      _titleAttribute,
      'value',
      'placeholder',
    ]) {
      final value = element.attributes[attribute]?.trim();
      if (value == null || value.isEmpty) {
        continue;
      }
      if (attribute == 'value' && !_isUsefulEmailRecoveryInputValue(value)) {
        continue;
      }
      return value;
    }
    return null;
  }

  static bool _isUsefulEmailRecoveryInputValue(String value) {
    final normalized = _normalizePlainText(value);
    if (normalized.isEmpty) {
      return false;
    }
    return _isLikelyEmailVerificationCode(normalized) ||
        _emailRecoveryReferencePattern.hasMatch(normalized);
  }

  static void _flattenFlutterTableLayout(
    List<dom.Node> nodes, {
    bool flattenTable = false,
  }) {
    var index = 0;
    while (index < nodes.length) {
      final node = nodes[index];
      if (node is dom.Element) {
        final tag = (node.localName ?? '').toLowerCase();
        final flattenChildren = tag == 'table'
            ? const {
                'presentation',
                'none',
              }.contains(node.attributes['role']?.trim().toLowerCase())
            : flattenTable;
        if (tag == 'table' && !flattenChildren) {
          _flattenFlutterTableLayout(node.nodes);
          index++;
          continue;
        }
        if (flattenTable && tag == 'tr') {
          final rowNode = _formatFlutterTableRow(node);
          nodes[index] = rowNode;
          _flattenFlutterTableLayout(rowNode.nodes);
          index++;
          continue;
        }
        if (flattenTable && _flutterTableCellTags.contains(tag)) {
          final cellNode = _formatFlutterTableCell(node);
          if (cellNode == null) {
            nodes.removeAt(index);
            continue;
          }
          nodes[index] = cellNode;
          _flattenFlutterTableLayout(cellNode.nodes);
          index++;
          continue;
        }
        if (flattenChildren && _flutterTableWrapperTags.contains(tag)) {
          final replacementNodes = node.nodes.toList();
          _flattenFlutterTableLayout(replacementNodes, flattenTable: true);
          nodes.removeAt(index);
          for (
            var offset = replacementNodes.length - 1;
            offset >= 0;
            offset--
          ) {
            nodes.insert(index, replacementNodes[offset]);
          }
          continue;
        }
        if (node.nodes.isNotEmpty) {
          _flattenFlutterTableLayout(node.nodes, flattenTable: flattenChildren);
        }
      }
      index++;
    }
  }

  static void _normalizeWebViewNodes(
    List<dom.Node> nodes, {
    required bool allowRemoteImages,
  }) {
    var index = 0;
    final parents = <(List<dom.Node>, int)>[];
    while (index < nodes.length || parents.isNotEmpty) {
      if (index >= nodes.length) {
        (nodes, index) = parents.removeLast();
        continue;
      }
      final node = nodes[index];
      if (node is dom.Element) {
        if (_isBlockedWebViewElement(node)) {
          node.remove();
          continue;
        }
        final tag = (node.localName ?? '').toLowerCase();
        if (tag == 'style') {
          if (node.id != _standardWebViewStyleElementId ||
              node.text != _standardWebViewBaseStyle) {
            final sanitizedStyleText = _sanitizeWebViewStyleElementText(
              node.text,
            );
            if (sanitizedStyleText == null) {
              node.remove();
              continue;
            }
            node.text = sanitizedStyleText;
          }
        }
        var removeNode = false;
        final attributeNames = node.attributes.keys
            .map((key) => key.toString())
            .toList();
        for (final attributeName in attributeNames) {
          final normalizedName = attributeName.trim().toLowerCase();
          final rawValue = node.attributes[attributeName] ?? '';
          if (normalizedName.isEmpty) {
            node.attributes.remove(attributeName);
            continue;
          }
          if (normalizedName.startsWith('on') ||
              _webViewRemovedAttributes.contains(normalizedName)) {
            node.attributes.remove(attributeName);
            continue;
          }
          if (normalizedName == _hrefAttribute) {
            final safeValue = _sanitizeUriValue(
              rawValue,
              _sanitizedLinkSchemes,
            );
            if (safeValue == null) {
              node.attributes.remove(attributeName);
            } else {
              node.attributes[attributeName] = safeValue;
            }
            continue;
          }
          if (normalizedName == _srcAttribute) {
            if (tag != 'img') {
              node.attributes.remove(attributeName);
              continue;
            }
            final safeValue = _sanitizeWebViewImageSource(
              rawValue,
              allowRemoteImages: allowRemoteImages,
            );
            if (safeValue == null) {
              if (!allowRemoteImages &&
                  _isBlockedRemoteImageSource(rawValue) &&
                  !_isTrackerOrSpacerEmailImage(node)) {
                node.attributes[attributeName] =
                    blockedRemoteEmailImagePlaceholderDataUri;
                continue;
              }
              removeNode = true;
              break;
            }
            node.attributes[attributeName] = safeValue;
            continue;
          }
        }
        if (removeNode) {
          node.remove();
          continue;
        }
        final style = node.attributes['style']?.trim();
        if (style != null && style.isNotEmpty) {
          final sanitizedStyle = _sanitizeWebViewInlineStyle(style);
          if (sanitizedStyle == null) {
            node.attributes.remove('style');
          } else {
            node.attributes['style'] = sanitizedStyle;
          }
        }
      }
      if (node.nodes.isNotEmpty) {
        parents.add((nodes, index + 1));
        nodes = node.nodes;
        index = 0;
        continue;
      }
      index++;
    }
  }

  static bool _isRecoverableEmailContentRoot(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    final isRecoverablyHidden =
        _isHiddenEmailElement(element) ||
        _hasRecoverableEmailHidingStyle(element.attributes['style']);
    if (!isRecoverablyHidden) {
      return false;
    }
    if (tag == 'input') {
      return _isUsefulEmailRecoveryLabel(
        _emailRecoveryInputLabel(element) ?? '',
      );
    }
    if (tag == 'a' &&
        _sanitizeUriValue(
              element.attributes[_hrefAttribute] ?? '',
              _sanitizedLinkSchemes,
            ) !=
            null) {
      return _isUsefulEmailRecoveryLabel(
        _emailRecoveryLabelForElement(element),
      );
    }
    return _hasUsefulEmailRecoveryContent(element);
  }

  static bool _hasUsefulEmailRecoveryContent(dom.Element element) {
    return _isEmailRecoveryCodeOrReferenceLabel(
      _emailRecoveryLabelForElement(element),
    );
  }

  static bool _isUsefulEmailRecoveryLabel(String label) {
    final normalized = _normalizePlainText(label);
    if (normalized.isEmpty) {
      return false;
    }
    if (_emailRecoveryPreheaderLabelPattern.hasMatch(normalized)) {
      return false;
    }
    return _isEmailRecoveryCodeOrReferenceLabel(normalized) ||
        _emailRecoveryActionLabelPattern.hasMatch(normalized);
  }

  static bool _isEmailRecoveryCodeOrReferenceLabel(String label) {
    final normalized = _normalizePlainText(label);
    if (normalized.isEmpty) {
      return false;
    }
    if (normalized.length > _maxEmailRecoveryCodeOrReferenceLabelLength) {
      return false;
    }
    return _isLikelyEmailVerificationCode(normalized) ||
        _emailRecoveryReferencePattern.hasMatch(normalized);
  }

  static List<dom.Node> _hiddenEmailRecoveryReplacementNodes(
    dom.Element element,
  ) {
    if (!_canExtractHiddenEmailRecoveryDescendants(element)) {
      return const <dom.Node>[];
    }
    final replacements = <dom.Node>[];
    for (final child in element.nodes) {
      _collectHiddenEmailRecoveryReplacementNodes(child, replacements);
    }
    return replacements;
  }

  static bool _canExtractHiddenEmailRecoveryDescendants(dom.Element element) {
    final nonControlText = _hiddenEmailRecoveryNonControlText(element);
    return nonControlText.isEmpty ||
        _isUsefulEmailRecoveryLabel(nonControlText);
  }

  static void _collectHiddenEmailRecoveryReplacementNodes(
    dom.Node node,
    List<dom.Node> replacements,
  ) {
    if (node is! dom.Element) {
      return;
    }
    final replacement = _hiddenEmailRecoveryReplacementNode(node);
    if (replacement != null) {
      replacements.add(replacement);
      return;
    }
    for (final child in node.nodes) {
      _collectHiddenEmailRecoveryReplacementNodes(child, replacements);
    }
  }

  static dom.Node? _hiddenEmailRecoveryReplacementNode(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    if (tag == 'a' && element.attributes.containsKey(_hrefAttribute)) {
      final safeHref = _sanitizeUriValue(
        element.attributes[_hrefAttribute] ?? '',
        _sanitizedLinkSchemes,
      );
      final label = _normalizePlainText(_emailRecoveryLabelForElement(element));
      if (safeHref == null || !_isUsefulEmailRecoveryLabel(label)) {
        return null;
      }
      return dom.Element.tag('a')
        ..attributes[_hrefAttribute] = safeHref
        ..text = label;
    }
    if (_emailRecoveryStaticReplacementTags.contains(tag)) {
      return _staticEmailRecoveryReplacement(element);
    }
    final label = _normalizePlainText(_emailRecoveryLabelForElement(element));
    if (!_isEmailRecoveryCodeOrReferenceLabel(label)) {
      return null;
    }
    return dom.Element.tag(_emailRecoveryReplacementTagFor(element))
      ..text = label;
  }

  static String _emailRecoveryLabelForElement(dom.Element element) {
    for (final attribute in const <String>['aria-label', _titleAttribute]) {
      final label = element.attributes[attribute]?.trim();
      if (label != null && label.isNotEmpty) {
        return label;
      }
    }
    final imageLabel = _linkedEmailRecoveryImageLabel(element);
    if (imageLabel != null) {
      return imageLabel;
    }
    return _safeEmailRecoveryText(element);
  }

  static String? _linkedEmailRecoveryImageLabel(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    if (tag != 'a' && !_emailRecoveryContainerTags.contains(tag)) {
      return null;
    }
    for (final image in element.querySelectorAll('img')) {
      if (_isTrackerOrSpacerEmailImage(image)) {
        continue;
      }
      for (final attribute in const <String>[_altAttribute, _titleAttribute]) {
        final label = image.attributes[attribute]?.trim();
        if (label != null && _isUsefulEmailRecoveryImageLabel(label)) {
          return label;
        }
      }
    }
    return null;
  }

  static bool _isUsefulEmailRecoveryImageLabel(String label) {
    final normalized = _normalizePlainText(label);
    if (normalized.isEmpty) {
      return false;
    }
    if (_emailRecoveryUrlLikeLabelPattern.hasMatch(normalized)) {
      return false;
    }
    return !_emailRecoverySpacerLabelPattern.hasMatch(normalized);
  }

  static bool _isTrackerOrSpacerEmailImage(dom.Element image) {
    final width = image.attributes[_widthAttribute]?.trim();
    final height = image.attributes[_heightAttribute]?.trim();
    if (width != null && height != null) {
      final parsedWidth = double.tryParse(width);
      final parsedHeight = double.tryParse(height);
      if (parsedWidth != null &&
          parsedHeight != null &&
          parsedWidth <= 1 &&
          parsedHeight <= 1) {
        return true;
      }
    }
    final source = image.attributes[_srcAttribute]?.trim();
    return source != null && _emailRecoverySpacerLabelPattern.hasMatch(source);
  }

  static String _safeEmailRecoveryText(dom.Node node) {
    final buffer = StringBuffer();
    _appendSafeEmailRecoveryText(buffer, node);
    return _normalizePlainText(buffer.toString());
  }

  static void _appendSafeEmailRecoveryText(StringBuffer buffer, dom.Node node) {
    if (node is dom.Text) {
      buffer
        ..write(node.text)
        ..write(' ');
      return;
    }
    if (node is! dom.Element) {
      return;
    }
    final tag = (node.localName ?? '').toLowerCase();
    if (_emailRecoveryExcludedTextTags.contains(tag)) {
      return;
    }
    if (tag == 'a' &&
        node.attributes.containsKey(_hrefAttribute) &&
        _sanitizeUriValue(
              node.attributes[_hrefAttribute] ?? '',
              _sanitizedLinkSchemes,
            ) ==
            null) {
      return;
    }
    if (_blockTags.contains(tag) && buffer.isNotEmpty) {
      buffer.write(_lineBreak);
    }
    for (final child in node.nodes) {
      _appendSafeEmailRecoveryText(buffer, child);
    }
    if (_blockTags.contains(tag)) {
      buffer.write(_lineBreak);
    }
  }

  static String _hiddenEmailRecoveryNonControlText(dom.Node node) {
    final buffer = StringBuffer();
    _appendHiddenEmailRecoveryNonControlText(buffer, node);
    return _normalizePlainText(buffer.toString());
  }

  static void _appendHiddenEmailRecoveryNonControlText(
    StringBuffer buffer,
    dom.Node node,
  ) {
    if (node is dom.Text) {
      buffer
        ..write(node.text)
        ..write(' ');
      return;
    }
    if (node is! dom.Element) {
      return;
    }
    final tag = (node.localName ?? '').toLowerCase();
    if (_emailRecoveryExcludedTextTags.contains(tag) ||
        tag == 'a' ||
        _emailRecoveryStaticReplacementTags.contains(tag)) {
      return;
    }
    if (_blockTags.contains(tag) && buffer.isNotEmpty) {
      buffer.write(_lineBreak);
    }
    for (final child in node.nodes) {
      _appendHiddenEmailRecoveryNonControlText(buffer, child);
    }
    if (_blockTags.contains(tag)) {
      buffer.write(_lineBreak);
    }
  }

  static bool _isLikelyEmailVerificationCode(String text) {
    final normalized = _normalizePlainText(text).replaceAll(' ', '');
    if (_emailRecoveryStandaloneCodePattern.hasMatch(normalized) &&
        RegExp(r'\d').hasMatch(normalized)) {
      return true;
    }
    if (!_emailRecoveryVerificationContextPattern.hasMatch(text)) {
      return false;
    }
    return _emailRecoveryCodeTokenPattern.hasMatch(text);
  }

  static dom.Element _formatFlutterTableRow(dom.Element row) {
    final scheduleRow = _formatFlutterScheduleTableRow(row);
    if (scheduleRow != null) {
      return scheduleRow;
    }
    final formattedRow = dom.Element.tag('div')
      ..attributes['style'] = _tableRowStyle;
    final children = row.nodes.toList();
    final meaningfulCells = <dom.Element>[];
    var hadCells = false;
    var hasNonCellContent = false;
    for (final child in children) {
      final isCell =
          child is dom.Element &&
          _flutterTableCellTags.contains((child.localName ?? '').toLowerCase());
      if (!isCell) {
        if (child is dom.Comment) {
          continue;
        }
        if (child is dom.Text &&
            child.text.replaceAll('\u00A0', ' ').trim().isEmpty) {
          continue;
        }
        hasNonCellContent = true;
        continue;
      }
      meaningfulCells.add(child);
    }
    final forceSemanticSingleCell =
        !hasNonCellContent &&
        meaningfulCells.length == 1 &&
        _shouldKeepFlutterTableRowSemantic(meaningfulCells.single);
    for (final child in children) {
      final isCell =
          child is dom.Element &&
          _flutterTableCellTags.contains((child.localName ?? '').toLowerCase());
      if (!isCell) {
        if (child is dom.Comment) {
          continue;
        }
        if (child is dom.Text &&
            child.text.replaceAll('\u00A0', ' ').trim().isEmpty) {
          continue;
        }
        formattedRow.nodes.add(child);
        continue;
      }
      final formattedCell = _formatFlutterTableCell(
        child,
        forceSemantic: forceSemanticSingleCell,
      );
      if (formattedCell == null) {
        continue;
      }
      if (hadCells) {
        formattedRow.nodes.add(dom.Text(' \u00A0 '));
      }
      formattedRow.nodes.add(formattedCell);
      hadCells = true;
    }
    if (!hadCells) {
      formattedRow.nodes.addAll(
        _compactFlutterTablePreviewNodes(row.innerHtml),
      );
    }
    return formattedRow;
  }

  static dom.Element? _formatFlutterTableCell(
    dom.Element cell, {
    bool forceSemantic = false,
  }) {
    if (forceSemantic || !_shouldCompactFlutterTableCell(cell)) {
      final normalizedNodes = _normalizeFlutterContentCellNodes(cell.nodes);
      if (!_compactFlutterTablePreviewHasContent(normalizedNodes)) {
        return null;
      }
      return dom.Element.tag('div')..nodes.addAll(normalizedNodes);
    }
    final compactNodes = _compactFlutterTablePreviewNodes(cell.innerHtml);
    if (!_compactFlutterTablePreviewHasContent(compactNodes)) {
      return null;
    }
    final isHeader = (cell.localName ?? '').toLowerCase() == 'th';
    return dom.Element.tag('span')
      ..attributes['style'] = isHeader
          ? _tableCellHeaderStyle
          : _tableCellInlineDisplayStyle
      ..nodes.addAll(compactNodes);
  }

  static bool _shouldCompactFlutterTableCell(dom.Element cell) {
    const maxCompactPreviewTextLength = 160;
    if (cell
        .querySelectorAll('table')
        .any(
          (table) => !const {
            'presentation',
            'none',
          }.contains(table.attributes['role']?.trim().toLowerCase()),
        )) {
      return false;
    }
    final tag = (cell.localName ?? '').toLowerCase();
    if (tag == 'th') {
      return true;
    }
    final style = cell.attributes['style']?.trim().toLowerCase() ?? '';
    final isZeroPointLayoutCell =
        style.contains('font-size:0pt') ||
        style.contains('font-size: 0pt') ||
        style.contains('line-height:0pt') ||
        style.contains('line-height: 0pt');
    if (!isZeroPointLayoutCell) {
      return false;
    }
    final previewText = _normalizePlainText(toPlainText(cell.innerHtml));
    if (previewText.isEmpty) {
      return true;
    }
    final hasNestedTables = _containsNestedFlutterTableStructure(cell.nodes);
    final hasSemanticBlocks = _containsFlutterSemanticBlockContent(cell.nodes);
    if (hasNestedTables || _isFlutterZeroPointLayoutCell(cell)) {
      return previewText.length <= maxCompactPreviewTextLength ||
          !hasSemanticBlocks;
    }
    if (tag == 'th') {
      return !hasSemanticBlocks ||
          previewText.length <= maxCompactPreviewTextLength;
    }
    return false;
  }

  static dom.Element? _formatFlutterScheduleTableRow(dom.Element row) {
    final cells = <dom.Element>[];
    for (final child in row.nodes) {
      final isCell =
          child is dom.Element &&
          _flutterTableCellTags.contains((child.localName ?? '').toLowerCase());
      if (isCell) {
        cells.add(child);
        continue;
      }
      if (child is dom.Comment) {
        continue;
      }
      if (child is dom.Text &&
          child.text.replaceAll('\u00A0', ' ').trim().isEmpty) {
        continue;
      }
      return null;
    }

    final textCells = <({dom.Element cell, String text})>[];
    for (final cell in cells) {
      if (_containsFlutterScheduleExcludedContent(cell.nodes)) {
        return null;
      }
      final text = _normalizePlainText(toPlainText(cell.innerHtml));
      if (text.isEmpty) {
        continue;
      }
      textCells.add((cell: cell, text: text));
    }
    if (textCells.length != 2 ||
        !_isFlutterScheduleTimeText(textCells.first.text) ||
        !_isFlutterScheduleLabelText(textCells.last.text)) {
      return null;
    }

    final timeNodes = _compactFlutterTablePreviewNodes(
      textCells.first.cell.innerHtml,
    );
    final labelNodes = _compactFlutterTablePreviewNodes(
      textCells.last.cell.innerHtml,
    );
    if (!_compactFlutterTablePreviewHasContent(timeNodes) ||
        !_compactFlutterTablePreviewHasContent(labelNodes)) {
      return null;
    }

    final formattedRow = dom.Element.tag('div')
      ..attributes['style'] = _tableRowStyle;
    formattedRow.nodes
      ..add(
        dom.Element.tag('span')
          ..attributes['style'] = _tableCellInlineDisplayStyle
          ..nodes.addAll(timeNodes),
      )
      ..add(dom.Text('\u00A0\u00A0\u00A0'))
      ..add(
        dom.Element.tag('span')
          ..attributes['style'] = _tableCellInlineDisplayStyle
          ..nodes.addAll(labelNodes),
      );
    return formattedRow;
  }

  static bool _isFlutterScheduleTimeText(String text) {
    if (text.contains(_lineBreak)) {
      return false;
    }
    final normalized = text.replaceAll('\u00A0', ' ').trim();
    return RegExp(
      r'^\d{1,2}(?::\d{2})?\s*(?:a\.?\s*m\.?|p\.?\s*m\.?|am|pm)$',
      caseSensitive: false,
    ).hasMatch(normalized);
  }

  static bool _isFlutterScheduleLabelText(String text) {
    const maxScheduleLabelLength = 96;
    final normalized = text.replaceAll('\u00A0', ' ').trim();
    return normalized.isNotEmpty &&
        normalized.length <= maxScheduleLabelLength &&
        !normalized.contains(_lineBreak) &&
        !_isFlutterScheduleTimeText(normalized);
  }

  static bool _containsFlutterScheduleExcludedContent(List<dom.Node> nodes) {
    for (final node in nodes) {
      if (node is! dom.Element) {
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'blockquote' ||
          tag == 'ul' ||
          tag == 'ol' ||
          tag == 'li' ||
          tag == 'pre' ||
          tag == 'code' ||
          tag == 'hr' ||
          tag == 'br' ||
          tag == 'h1' ||
          tag == 'h2' ||
          tag == 'h3' ||
          tag == 'h4' ||
          tag == 'h5' ||
          tag == 'h6') {
        return true;
      }
      if (_containsFlutterScheduleExcludedContent(node.nodes)) {
        return true;
      }
    }
    return false;
  }

  static List<dom.Node> _normalizeFlutterContentCellNodes(
    List<dom.Node> nodes,
  ) {
    final normalized = <dom.Node>[];
    for (final node in List<dom.Node>.from(nodes)) {
      if (node is dom.Text) {
        normalized.addAll(_normalizeFlutterContentTextNode(node.text));
        continue;
      }
      if (node is! dom.Element) {
        normalized.addAll(_normalizeFlutterContentCellNodes(node.nodes));
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'img') {
        continue;
      }
      if (tag == 'table' &&
          !const {
            'presentation',
            'none',
          }.contains(node.attributes['role']?.trim().toLowerCase())) {
        normalized.add(node.clone(true));
        continue;
      }
      if (tag == 'table' ||
          tag == 'tbody' ||
          tag == 'thead' ||
          tag == 'tfoot' ||
          tag == 'colgroup' ||
          tag == 'col') {
        normalized.addAll(_normalizeFlutterContentCellNodes(node.nodes));
        continue;
      }
      if (tag == 'tr') {
        final formattedRow = _formatFlutterTableRow(node);
        if (_compactFlutterTablePreviewHasContent(formattedRow.nodes)) {
          normalized.add(formattedRow);
        }
        continue;
      }
      if (_flutterTableCellTags.contains(tag)) {
        final formattedCell = _formatFlutterTableCell(node);
        if (formattedCell != null) {
          normalized.add(formattedCell);
        }
        continue;
      }
      final element = dom.Element.tag(_promoteFlutterPreviewTag(node));
      for (final entry in node.attributes.entries) {
        element.attributes[entry.key.toString()] = entry.value;
      }
      element.nodes.addAll(_normalizeFlutterContentCellNodes(node.nodes));
      if (node.nodes.isEmpty ||
          _compactFlutterTablePreviewHasContent(element.nodes) ||
          element.localName == 'br' ||
          element.localName == 'hr' ||
          element.localName == 'img') {
        normalized.add(element);
      }
    }
    return normalized;
  }

  static List<dom.Node> _normalizeFlutterContentTextNode(String text) {
    final normalizedLineEndings = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u00A0', ' ');
    final paragraphs = normalizedLineEndings
        .split(RegExp(r'\n\s*\n+'))
        .map((segment) {
          final collapsed = segment.replaceAll(RegExp(r'[ \t\n\f\v]+'), ' ');
          final trimmed = collapsed.trim();
          if (trimmed.isEmpty) {
            return null;
          }
          final hasLeadingWhitespace = collapsed.startsWith(' ');
          final hasTrailingWhitespace = collapsed.endsWith(' ');
          return '${hasLeadingWhitespace ? ' ' : ''}'
              '$trimmed'
              '${hasTrailingWhitespace ? ' ' : ''}';
        })
        .whereType<String>()
        .toList();
    if (paragraphs.isEmpty) {
      return const <dom.Node>[];
    }
    final normalized = <dom.Node>[];
    for (var index = 0; index < paragraphs.length; index++) {
      if (index > 0) {
        normalized.add(dom.Element.tag('br'));
        normalized.add(dom.Element.tag('br'));
      }
      _appendCollapsedFlutterPreviewText(normalized, paragraphs[index]);
    }
    return normalized;
  }

  static List<dom.Node> _compactFlutterTablePreviewNodes(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) {
      return const <dom.Node>[];
    }
    final fragment = _parseHtmlFragment(_truncateHtmlInput(trimmed));
    return _compactFlutterTablePreviewNodeList(fragment.nodes);
  }

  static List<dom.Node> _compactFlutterTablePreviewNodeList(
    List<dom.Node> nodes,
  ) {
    final compacted = <dom.Node>[];
    for (final node in nodes) {
      if (node is dom.Text) {
        _appendCollapsedFlutterPreviewText(compacted, node.text);
        continue;
      }
      if (node is! dom.Element) {
        compacted.addAll(_compactFlutterTablePreviewNodeList(node.nodes));
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'img') {
        continue;
      }
      if (tag == 'br') {
        if (_compactFlutterTablePreviewEndsWithBreak(compacted)) {
          continue;
        }
        compacted.add(dom.Element.tag('br'));
        continue;
      }
      if (tag == 'hr') {
        if (!_compactFlutterTablePreviewEndsWithBreak(compacted)) {
          compacted.add(dom.Element.tag('br'));
        }
        continue;
      }
      final compactChildren = _compactFlutterTablePreviewNodeList(node.nodes);
      if (_flutterTablePreviewBlockTags.contains(tag)) {
        if (!_compactFlutterTablePreviewHasContent(compactChildren)) {
          continue;
        }
        if (_compactFlutterTablePreviewHasContent(compacted) &&
            !_compactFlutterTablePreviewEndsWithBreak(compacted)) {
          compacted.add(dom.Text(' '));
        }
        if (tag == 'li') {
          compacted.add(dom.Text('\u2022 '));
        }
        compacted.addAll(compactChildren);
        continue;
      }
      if (!_flutterTablePreviewInlineTags.contains(tag)) {
        compacted.addAll(compactChildren);
        continue;
      }
      final inlineChildren = _compactFlutterTablePreviewInlineNodes(
        compactChildren,
      );
      final element = dom.Element.tag(tag);
      for (final entry in node.attributes.entries) {
        final key = entry.key.toString();
        if (key.trim().toLowerCase() == 'style') {
          continue;
        }
        element.attributes[key] = entry.value;
      }
      element.nodes.addAll(inlineChildren);
      if (tag != 'br' &&
          tag != 'hr' &&
          !_compactFlutterTablePreviewHasContent(element.nodes)) {
        continue;
      }
      compacted.add(element);
    }
    while (_compactFlutterTablePreviewEndsWithBreak(compacted)) {
      compacted.removeLast();
    }
    return compacted;
  }

  static bool _compactFlutterTablePreviewHasContent(List<dom.Node> nodes) {
    for (final node in nodes) {
      if (node is dom.Text &&
          node.text.replaceAll('\u00A0', ' ').trim().isNotEmpty) {
        return true;
      }
      if (node is dom.Element &&
          _compactFlutterTablePreviewHasContent(node.nodes)) {
        return true;
      }
    }
    return false;
  }

  static List<dom.Node> _compactFlutterTablePreviewInlineNodes(
    List<dom.Node> nodes,
  ) {
    final compacted = <dom.Node>[];
    for (final node in nodes) {
      if (node is dom.Text) {
        _appendCollapsedFlutterPreviewText(compacted, node.text);
        continue;
      }
      if (node is! dom.Element) {
        compacted.addAll(_compactFlutterTablePreviewInlineNodes(node.nodes));
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'br' || tag == 'hr') {
        if (compacted.isEmpty) {
          continue;
        }
        final lastNode = compacted.last;
        if (lastNode is dom.Text && lastNode.text.endsWith(' ')) {
          continue;
        }
        compacted.add(dom.Text(' '));
        continue;
      }
      final element = dom.Element.tag(tag);
      for (final entry in node.attributes.entries) {
        final key = entry.key.toString();
        if (key.trim().toLowerCase() == 'style') {
          continue;
        }
        element.attributes[key] = entry.value;
      }
      element.nodes.addAll(_compactFlutterTablePreviewInlineNodes(node.nodes));
      if (!_compactFlutterTablePreviewHasContent(element.nodes)) {
        continue;
      }
      compacted.add(element);
    }
    while (compacted.isNotEmpty) {
      final lastNode = compacted.last;
      if (lastNode is! dom.Text || lastNode.text.trim().isNotEmpty) {
        break;
      }
      compacted.removeLast();
    }
    return compacted;
  }

  static bool _shouldKeepFlutterTableRowSemantic(dom.Element cell) {
    if (_containsNestedFlutterTableStructure(cell.nodes)) {
      return false;
    }
    if (_isFlutterZeroPointLayoutCell(cell)) {
      return false;
    }
    return true;
  }

  static bool _isFlutterZeroPointLayoutCell(dom.Element cell) {
    final style = cell.attributes['style']?.trim().toLowerCase() ?? '';
    return style.contains('font-size:0pt') ||
        style.contains('font-size: 0pt') ||
        style.contains('line-height:0pt') ||
        style.contains('line-height: 0pt');
  }

  static bool _containsNestedFlutterTableStructure(List<dom.Node> nodes) {
    for (final node in nodes) {
      if (node is! dom.Element) {
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'table' ||
          tag == 'tbody' ||
          tag == 'thead' ||
          tag == 'tfoot' ||
          tag == 'tr' ||
          _flutterTableCellTags.contains(tag)) {
        return true;
      }
      if (_containsNestedFlutterTableStructure(node.nodes)) {
        return true;
      }
    }
    return false;
  }

  static bool _containsFlutterSemanticBlockContent(List<dom.Node> nodes) {
    for (final node in nodes) {
      if (node is! dom.Element) {
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'p' ||
          tag == 'blockquote' ||
          tag == 'ul' ||
          tag == 'ol' ||
          tag == 'li' ||
          tag == 'pre' ||
          tag == 'code' ||
          tag == 'hr' ||
          tag == 'br' ||
          tag == 'h1' ||
          tag == 'h2' ||
          tag == 'h3' ||
          tag == 'h4' ||
          tag == 'h5' ||
          tag == 'h6') {
        return true;
      }
      if (_containsFlutterSemanticBlockContent(node.nodes)) {
        return true;
      }
    }
    return false;
  }

  static String _promoteFlutterPreviewTag(dom.Element node) {
    final tag = (node.localName ?? 'span').toLowerCase();
    if (tag == 'b') {
      return 'strong';
    }
    if (tag == 'i') {
      return 'em';
    }
    if (tag != 'span' && tag != 'font') {
      return tag;
    }
    final style = node.attributes['style']?.trim().toLowerCase() ?? '';
    if (style.contains('font-weight:bold') ||
        style.contains('font-weight: bold') ||
        RegExp(r'font-weight:\s*[6-9]00').hasMatch(style)) {
      return 'strong';
    }
    if (style.contains('font-style:italic') ||
        style.contains('font-style: italic')) {
      return 'em';
    }
    if (style.contains('text-decoration:underline') ||
        style.contains('text-decoration: underline')) {
      return 'u';
    }
    return tag;
  }

  static void _appendCollapsedFlutterPreviewText(
    List<dom.Node> nodes,
    String text,
  ) {
    final normalizedText = _collapseFlutterPreviewWhitespace(text);
    if (normalizedText == null) {
      return;
    }
    if (nodes.isNotEmpty && nodes.last is dom.Text) {
      (nodes.last as dom.Text).text += normalizedText;
      return;
    }
    nodes.add(dom.Text(normalizedText));
  }

  static String? _collapseFlutterPreviewWhitespace(String text) {
    final normalizedText = text.replaceAll('\u00A0', ' ');
    final collapsed = normalizedText.replaceAll(RegExp(r'\s+'), ' ');
    final trimmed = collapsed.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final hasLeadingWhitespace = RegExp(r'^\s').hasMatch(normalizedText);
    final hasTrailingWhitespace = RegExp(r'\s$').hasMatch(normalizedText);
    return '${hasLeadingWhitespace ? ' ' : ''}'
        '$trimmed'
        '${hasTrailingWhitespace ? ' ' : ''}';
  }

  static bool _compactFlutterTablePreviewEndsWithBreak(List<dom.Node> nodes) {
    if (nodes.isEmpty) {
      return false;
    }
    final last = nodes.last;
    if (last is! dom.Element) {
      return false;
    }
    final tag = (last.localName ?? '').toLowerCase();
    return tag == 'br' || tag == 'hr';
  }

  static dom.Element? _imageAlternative(dom.Element image) {
    final label = image.attributes[_altAttribute]?.trim();
    if (label == null || label.isEmpty) return null;
    return dom.Element.tag('span')
      ..attributes['data-axi-image-alt'] = label
      ..text = label;
  }

  static void _removeFlutterPreviewVisualNodes(List<dom.Node> nodes) {
    _promoteFlutterPreviewSeparatorWrappers(nodes);
    var index = 0;
    while (index < nodes.length) {
      final node = nodes[index];
      if (node is! dom.Element) {
        index++;
        continue;
      }
      final tag = (node.localName ?? '').toLowerCase();
      if (tag == 'img') {
        final alternative = _imageAlternative(node);
        if (alternative != null) {
          nodes[index] = alternative;
          index++;
          continue;
        }
        if (_removeFlutterPreviewNode(nodes, index, useBreakSeparator: false)) {
          index++;
        }
        continue;
      }
      if (tag == 'hr') {
        if (_removeFlutterPreviewNode(nodes, index, useBreakSeparator: true)) {
          index++;
        }
        continue;
      }
      if (node.nodes.isNotEmpty) {
        _removeFlutterPreviewVisualNodes(node.nodes);
      }
      index++;
    }
  }

  static bool _removeFlutterPreviewNode(
    List<dom.Node> nodes,
    int index, {
    required bool useBreakSeparator,
  }) {
    if (_hasMeaningfulFlutterPreviewSibling(nodes, index, -1) &&
        _hasMeaningfulFlutterPreviewSibling(nodes, index, 1)) {
      if (useBreakSeparator) {
        nodes[index] = dom.Element.tag('br');
      } else {
        _trimFlutterPreviewAdjacentTextBoundary(nodes, index, -1);
        _trimFlutterPreviewAdjacentTextBoundary(nodes, index, 1);
        nodes[index] = dom.Text(' ');
      }
      return true;
    }
    nodes[index].remove();
    return false;
  }

  static void _trimFlutterPreviewAdjacentTextBoundary(
    List<dom.Node> nodes,
    int index,
    int step,
  ) {
    final siblingIndex = index + step;
    if (siblingIndex < 0 || siblingIndex >= nodes.length) {
      return;
    }
    final sibling = nodes[siblingIndex];
    if (sibling is! dom.Text) {
      return;
    }
    final text = sibling.text;
    final trimmed = step < 0
        ? text.replaceFirst(RegExp(r'[\s\u00A0]+$'), '')
        : text.replaceFirst(RegExp(r'^[\s\u00A0]+'), '');
    if (trimmed == text) {
      return;
    }
    nodes[siblingIndex] = dom.Text(trimmed);
  }

  static bool _hasMeaningfulFlutterPreviewSibling(
    List<dom.Node> nodes,
    int index,
    int step,
  ) {
    var siblingIndex = index + step;
    while (siblingIndex >= 0 && siblingIndex < nodes.length) {
      final sibling = nodes[siblingIndex];
      if (_isFlutterPreviewIgnorableNode(sibling) ||
          _isFlutterPreviewBreakNode(sibling)) {
        siblingIndex += step;
        continue;
      }
      if (_isMeaningfulFlutterPreviewNode(sibling)) {
        return true;
      }
      siblingIndex += step;
    }
    return false;
  }

  static bool _isMeaningfulFlutterPreviewNode(dom.Node node) {
    if (node is dom.Text) {
      return node.text.replaceAll('\u00A0', ' ').trim().isNotEmpty;
    }
    if (node is! dom.Element) {
      return false;
    }
    final tag = (node.localName ?? '').toLowerCase();
    if (tag == 'img' || tag == 'hr' || tag == 'br') {
      return false;
    }
    return _compactFlutterTablePreviewHasContent(node.nodes);
  }

  static void _normalizeFlutterPreviewBreaks(List<dom.Node> nodes) {
    _promoteFlutterPreviewSeparatorWrappers(nodes);
    for (final node in nodes.toList()) {
      if (node.nodes.isNotEmpty) {
        _normalizeFlutterPreviewBreaks(node.nodes);
      }
    }
    _trimFlutterPreviewBoundaryBreaks(nodes);
    var consecutiveBreaks = 0;
    for (final node in nodes.toList()) {
      if (_isFlutterPreviewBreakNode(node)) {
        consecutiveBreaks += 1;
        if (consecutiveBreaks > 2) {
          node.remove();
        }
        continue;
      }
      if (_isFlutterPreviewIgnorableNode(node)) {
        continue;
      }
      consecutiveBreaks = 0;
    }
    _trimFlutterPreviewBoundaryBreaks(nodes);
  }

  static void _promoteFlutterPreviewSeparatorWrappers(List<dom.Node> nodes) {
    for (var index = 0; index < nodes.length; index += 1) {
      final node = nodes[index];
      if (node is! dom.Element ||
          !_isFlutterPreviewSeparatorWrapper(node) ||
          !_hasMeaningfulFlutterPreviewSibling(nodes, index, -1) ||
          !_hasMeaningfulFlutterPreviewSibling(nodes, index, 1)) {
        continue;
      }
      nodes[index] = dom.Element.tag('br');
    }
  }

  static bool _isFlutterPreviewSeparatorWrapper(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    if (tag == 'html' ||
        tag == 'body' ||
        tag == 'br' ||
        element.nodes.isEmpty) {
      return false;
    }
    return element.nodes.every(_isFlutterPreviewSeparatorContentNode) &&
        element.nodes.any(_hasFlutterPreviewBreakContent);
  }

  static bool _isFlutterPreviewSeparatorContentNode(dom.Node node) {
    if (_isFlutterPreviewIgnorableNode(node) ||
        _isFlutterPreviewSeparatorBreakNode(node)) {
      return true;
    }
    if (node is! dom.Element) {
      return false;
    }
    return node.nodes.isEmpty ||
        node.nodes.every(_isFlutterPreviewSeparatorContentNode);
  }

  static bool _hasFlutterPreviewBreakContent(dom.Node node) {
    if (_isFlutterPreviewSeparatorBreakNode(node)) {
      return true;
    }
    if (node is! dom.Element) {
      return false;
    }
    return node.nodes.any(_hasFlutterPreviewBreakContent);
  }

  static bool _isFlutterPreviewSeparatorBreakNode(dom.Node node) {
    if (node is! dom.Element) {
      return false;
    }
    final tag = (node.localName ?? '').toLowerCase();
    return tag == 'br' || tag == 'hr';
  }

  static void _trimFlutterPreviewBoundaryBreaks(List<dom.Node> nodes) {
    while (nodes.isNotEmpty &&
        (_isFlutterPreviewBreakNode(nodes.first) ||
            _isFlutterPreviewIgnorableNode(nodes.first))) {
      nodes.first.remove();
    }
    while (nodes.isNotEmpty &&
        (_isFlutterPreviewBreakNode(nodes.last) ||
            _isFlutterPreviewIgnorableNode(nodes.last))) {
      nodes.last.remove();
    }
  }

  static bool _isFlutterPreviewBreakNode(dom.Node node) {
    if (node is! dom.Element) {
      return false;
    }
    return (node.localName ?? '').toLowerCase() == 'br';
  }

  static bool _isFlutterPreviewIgnorableNode(dom.Node node) {
    if (node is dom.Comment) {
      return true;
    }
    return node is dom.Text &&
        node.text.replaceAll('\u00A0', ' ').trim().isEmpty;
  }

  static void _normalizeFlutterHtmlNodes(
    List<dom.Node> nodes, {
    required bool allowRemoteImages,
  }) {
    var index = 0;
    while (index < nodes.length) {
      final node = nodes[index];
      if (node is dom.Element) {
        if (_isBlockedWebViewElement(node)) {
          if (_removeFlutterPreviewNode(
            nodes,
            index,
            useBreakSeparator: false,
          )) {
            index++;
          }
          continue;
        }
        final tag = (node.localName ?? '').toLowerCase();
        if (tag == 'style') {
          final sanitizedStyleText = _sanitizeWebViewStyleElementText(
            node.text,
          );
          if (sanitizedStyleText == null) {
            if (_removeFlutterPreviewNode(
              nodes,
              index,
              useBreakSeparator: false,
            )) {
              index++;
            }
            continue;
          }
          node.text = sanitizedStyleText;
          index++;
          continue;
        }
        var removeNode = false;
        final attributeNames = node.attributes.keys
            .map((key) => key.toString())
            .toList();
        for (final attributeName in attributeNames) {
          final normalizedName = attributeName.trim().toLowerCase();
          if (normalizedName.isEmpty) {
            node.attributes.remove(attributeName);
            continue;
          }
          if (normalizedName.startsWith('on') ||
              _webViewRemovedAttributes.contains(normalizedName)) {
            node.attributes.remove(attributeName);
            continue;
          }
          final rawValue = node.attributes[attributeName] ?? '';
          if (normalizedName == _hrefAttribute) {
            final safeValue = _sanitizeUriValue(
              rawValue,
              _sanitizedLinkSchemes,
            );
            if (safeValue == null) {
              node.attributes.remove(attributeName);
            } else {
              node.attributes[attributeName] = safeValue;
            }
            continue;
          }
          if (normalizedName == _srcAttribute) {
            if (tag != 'img') {
              node.attributes.remove(attributeName);
              continue;
            }
            final safeValue = _sanitizeWebViewImageSource(
              rawValue,
              allowRemoteImages: allowRemoteImages,
            );
            if (safeValue == null) {
              if (!allowRemoteImages &&
                  _isBlockedRemoteImageSource(rawValue) &&
                  !_isTrackerOrSpacerEmailImage(node)) {
                node.attributes[attributeName] =
                    blockedRemoteEmailImagePlaceholderDataUri;
                continue;
              }
              removeNode = true;
              break;
            }
            node.attributes[attributeName] = safeValue;
            continue;
          }
          if (!_shouldKeepFlutterHtmlAttribute(tag, normalizedName)) {
            node.attributes.remove(attributeName);
          }
        }
        if (removeNode) {
          if (tag == 'img' &&
              node.attributes[_altAttribute]?.trim().isNotEmpty == true) {
            node.attributes.remove(_srcAttribute);
            index++;
            continue;
          }
          if (_removeFlutterPreviewNode(
            nodes,
            index,
            useBreakSeparator: false,
          )) {
            index++;
          }
          continue;
        }
      }
      if (node.nodes.isNotEmpty) {
        _normalizeFlutterHtmlNodes(
          node.nodes,
          allowRemoteImages: allowRemoteImages,
        );
      }
      index++;
    }
  }

  static bool _shouldKeepFlutterHtmlAttribute(
    String tag,
    String attributeName,
  ) {
    if (const {'id', 'lang', 'dir'}.contains(attributeName)) return true;
    if (tag == 'table' && attributeName == 'role') return true;
    if ((tag == 'th' || tag == 'td') &&
        const {
          'scope',
          'headers',
          'colspan',
          'rowspan',
        }.contains(attributeName)) {
      return true;
    }
    if ((tag == 'ol' && const {'start', 'reversed'}.contains(attributeName)) ||
        (tag == 'li' && attributeName == 'value')) {
      return true;
    }
    if (attributeName == _titleAttribute) {
      return true;
    }
    if (tag == 'a' && const <String>{'rel', 'target'}.contains(attributeName)) {
      return true;
    }
    if (tag == 'img' &&
        const <String>{
          _altAttribute,
          _heightAttribute,
          _titleAttribute,
          _widthAttribute,
        }.contains(attributeName)) {
      return true;
    }
    return false;
  }

  static bool _containsBlockedWebViewNodes(
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    for (final node in nodes) {
      if (!budget.allow(depth)) {
        return false;
      }
      if (node is dom.Element) {
        if (_isBlockedWebViewElement(node)) {
          return true;
        }
        final tag = (node.localName ?? '').toLowerCase();
        if (tag == 'style' && _containsBlockedWebViewStyleElement(node.text)) {
          return true;
        }
        for (final entry in node.attributes.entries) {
          final attributeName = entry.key.toString().trim().toLowerCase();
          if (attributeName.isEmpty) {
            continue;
          }
          if (attributeName.startsWith('on') ||
              _webViewRemovedAttributes.contains(attributeName)) {
            return true;
          }
          final rawValue = entry.value;
          if (attributeName == _hrefAttribute &&
              _sanitizeUriValue(rawValue, _sanitizedLinkSchemes) == null) {
            return true;
          }
          if (attributeName == _srcAttribute) {
            if (tag != 'img') {
              return true;
            }
            if (_imgSourceNeedsBlockedNotice(rawValue)) {
              return true;
            }
          }
          if (attributeName == 'style' &&
              _containsBlockedWebViewInlineStyle(rawValue)) {
            return true;
          }
        }
      }
      if (node.nodes.isNotEmpty &&
          _containsBlockedWebViewNodes(node.nodes, budget, depth + 1)) {
        return true;
      }
    }
    return false;
  }

  static bool _isBlockedWebViewElement(dom.Element element) {
    final namespace = element.namespaceUri?.trim();
    if (namespace != null &&
        namespace.isNotEmpty &&
        namespace != _htmlNamespaceUri) {
      return true;
    }
    final tag = (element.localName ?? '').toLowerCase();
    return tag == 'script' || _webViewRemovedTags.contains(tag);
  }

  static bool _imgSourceNeedsBlockedNotice(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    final scheme = uri?.scheme.trim().toLowerCase();
    if (_remoteImageSchemes.contains(scheme) ||
        scheme == 'data' ||
        scheme == 'cid') {
      return false;
    }
    return _sanitizeUriValue(trimmed, _sanitizedImageSchemes) == null;
  }

  static bool _containsBlockedWebViewInlineStyle(String style) {
    return _sanitizeWebViewStyleDeclarations(style).blocked;
  }

  static bool _containsBlockedWebViewStyleElement(String cssText) {
    return _sanitizeWebViewStyleSheet(cssText).blocked;
  }

  static String? _sanitizeWebViewImageSource(
    String value, {
    required bool allowRemoteImages,
  }) {
    final safeValue = _sanitizeUriValue(value, _sanitizedImageSchemes);
    if (safeValue == null) {
      return null;
    }
    final uri = Uri.tryParse(safeValue);
    final scheme = uri?.scheme.trim().toLowerCase();
    if (!allowRemoteImages && _remoteImageSchemes.contains(scheme)) {
      return null;
    }
    return safeValue;
  }

  static bool _isBlockedRemoteImageSource(String value) {
    final safeValue = _sanitizeUriValue(value, _sanitizedImageSchemes);
    if (safeValue == null) {
      return false;
    }
    final uri = Uri.tryParse(safeValue);
    final scheme = uri?.scheme.trim().toLowerCase();
    return _remoteImageSchemes.contains(scheme);
  }

  static String _buildBlockedRemoteEmailImagePlaceholderDataUri() {
    final svg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="320" height="180" viewBox="0 0 320 180">
  <rect width="320" height="180" rx="12" fill="#f2f4f7"/>
  <rect x="1" y="1" width="318" height="178" rx="11" fill="none" stroke="#d0d5dd" stroke-width="2"/>
  <path d="M105 116l31-34 24 26 15-16 40 44H91z" fill="#d0d5dd"/>
  <circle cx="210" cy="62" r="15" fill="#d0d5dd"/>
</svg>
''';
    return 'data:image/svg+xml;charset=UTF-8,${Uri.encodeComponent(svg)}';
  }

  static void _trimEmptyFlutterHtmlNodes(List<dom.Node> nodes) {
    for (final node in nodes.toList()) {
      if (node.nodes.isNotEmpty) {
        _trimEmptyFlutterHtmlNodes(node.nodes);
      }
      if (node is! dom.Element) {
        continue;
      }
      if (_isEmptyFlutterHtmlElement(node)) {
        node.remove();
      }
    }
  }

  static bool _isEmptyFlutterHtmlElement(dom.Element element) {
    final tag = (element.localName ?? '').toLowerCase();
    if (const {
      'table',
      'thead',
      'tbody',
      'tfoot',
      'tr',
      'th',
      'td',
    }.contains(tag)) {
      return false;
    }
    if (tag == 'img' || tag == 'br' || tag == 'hr') {
      return false;
    }
    if (const <String>{
      'html',
      'body',
      'table',
      'thead',
      'tbody',
      'tfoot',
      'tr',
      'td',
      'th',
      'ul',
      'ol',
      'li',
      'blockquote',
    }.contains(tag)) {
      return false;
    }
    if (element.text.replaceAll('\u00A0', ' ').trim().isNotEmpty) {
      return false;
    }
    for (final child in element.nodes) {
      if (child is dom.Comment) {
        continue;
      }
      if (child is dom.Text &&
          child.text.replaceAll('\u00A0', ' ').trim().isEmpty) {
        continue;
      }
      if (child is dom.Element && _isEmptyFlutterHtmlElement(child)) {
        continue;
      }
      return false;
    }
    return true;
  }

  static String? _sanitizeWebViewInlineStyle(String style) {
    final sanitized = _sanitizeWebViewStyleDeclarations(style).sanitized;
    if (sanitized.isEmpty) {
      return null;
    }
    return sanitized.join('; ');
  }

  static ({List<String> sanitized, bool blocked})
  _sanitizeWebViewStyleDeclarations(String rawDeclarations) {
    final sanitized = <String>[];
    var blocked = false;
    for (final declaration in rawDeclarations.split(';')) {
      final result = _sanitizeWebViewStyleDeclaration(declaration);
      if (result.sanitized case final String value) {
        sanitized.add(value);
      }
      if (result.blocked) {
        blocked = true;
      }
    }
    return (sanitized: sanitized, blocked: blocked);
  }

  static ({String? sanitized, bool blocked}) _sanitizeWebViewStyleDeclaration(
    String declaration,
  ) {
    final trimmed = declaration.trim();
    if (trimmed.isEmpty) {
      return (sanitized: null, blocked: false);
    }
    final separatorIndex = trimmed.indexOf(':');
    if (separatorIndex <= 0) {
      return (sanitized: null, blocked: _containsUnsafeCssValue(trimmed));
    }
    final property = trimmed.substring(0, separatorIndex).trim().toLowerCase();
    final value = trimmed.substring(separatorIndex + 1).trim();
    if (value.isEmpty) {
      return (sanitized: null, blocked: false);
    }
    if (property == 'content') {
      return (sanitized: null, blocked: true);
    }
    if (_webViewStylePropertiesToStrip.contains(property)) {
      return (sanitized: null, blocked: false);
    }
    if (_isBlockedWebViewStyleProperty(property)) {
      return (sanitized: null, blocked: true);
    }
    if (_hasBlockedWebViewStyleKeyword(property, value)) {
      return (sanitized: null, blocked: true);
    }
    if (_containsUnsafeCssValue(value)) {
      return (sanitized: null, blocked: true);
    }
    return (sanitized: '$property: $value', blocked: false);
  }

  static String? _sanitizeWebViewStyleElementText(String cssText) {
    return _sanitizeWebViewStyleSheet(cssText).sanitized;
  }

  static ({String? sanitized, bool blocked}) _sanitizeWebViewStyleSheet(
    String cssText,
  ) {
    final trimmed = cssText.trim();
    if (trimmed.isEmpty) {
      return (sanitized: null, blocked: false);
    }
    var blocked =
        _cssImportPattern.hasMatch(trimmed) ||
        _cssExpressionPattern.hasMatch(trimmed) ||
        _cssBehaviorPattern.hasMatch(trimmed);
    final normalized = trimmed
        .replaceAll(_cssCommentPattern, ' ')
        .replaceAll(_cssImportPattern, '')
        .replaceAll(_cssExpressionPattern, '')
        .replaceAll(_cssBehaviorPattern, '')
        .trim();
    if (normalized.isEmpty) {
      return (sanitized: null, blocked: blocked);
    }
    final sanitizedRules = _sanitizeWebViewCssRules(normalized);
    if (sanitizedRules.blocked) {
      blocked = true;
    }
    if (sanitizedRules.sanitized.isNotEmpty) {
      return (sanitized: sanitizedRules.sanitized.join('\n'), blocked: blocked);
    }
    final declarations = _sanitizeWebViewStyleDeclarations(normalized);
    if (declarations.blocked) {
      blocked = true;
    }
    if (declarations.sanitized.isEmpty) {
      return (sanitized: null, blocked: blocked);
    }
    return (sanitized: declarations.sanitized.join('; '), blocked: blocked);
  }

  static ({List<String> sanitized, bool blocked}) _sanitizeWebViewCssRules(
    String cssText,
  ) {
    final sanitized = <String>[];
    var blocked = false;
    var index = 0;
    while (index < cssText.length) {
      final openBrace = cssText.indexOf('{', index);
      if (openBrace == -1) {
        break;
      }
      final selector = cssText.substring(index, openBrace).trim();
      if (selector.isEmpty) {
        index = openBrace + 1;
        continue;
      }
      var cursor = openBrace + 1;
      var depth = 1;
      while (cursor < cssText.length && depth > 0) {
        final char = cssText[cursor];
        if (char == '{') {
          depth += 1;
        } else if (char == '}') {
          depth -= 1;
        }
        cursor += 1;
      }
      if (depth != 0) {
        blocked = true;
        break;
      }
      final body = cssText.substring(openBrace + 1, cursor - 1).trim();
      if (selector.startsWith('@media')) {
        final nested = _sanitizeWebViewCssRules(body);
        if (nested.blocked) {
          blocked = true;
        }
        if (nested.sanitized.isNotEmpty) {
          sanitized.add('$selector { ${nested.sanitized.join('\n')} }');
        }
        index = cursor;
        continue;
      }
      if (selector.startsWith('@')) {
        blocked = true;
        index = cursor;
        continue;
      }
      final declarations = _sanitizeWebViewStyleDeclarations(body);
      if (declarations.blocked) {
        blocked = true;
      }
      if (declarations.sanitized.isNotEmpty) {
        sanitized.add('$selector { ${declarations.sanitized.join('; ')}; }');
      }
      index = cursor;
    }
    return (sanitized: sanitized, blocked: blocked);
  }

  static bool _hasRecoverableEmailHidingStyle(String? style) {
    final rawDeclarations = style?.trim();
    if (rawDeclarations == null || rawDeclarations.isEmpty) {
      return false;
    }
    var hasOverflowHidden = false;
    var hasZeroBox = false;
    for (final declaration in rawDeclarations.split(';')) {
      final parts = _parseCssDeclaration(declaration);
      if (parts == null) {
        continue;
      }
      final property = parts.property;
      final value = parts.value;
      if (property == 'display' && _normalizeCssKeywordValue(value) == 'none') {
        return true;
      }
      if (property == 'visibility' &&
          const <String>{
            'collapse',
            'hidden',
          }.contains(_normalizeCssKeywordValue(value))) {
        return true;
      }
      if (property == 'mso-hide' && _normalizeCssKeywordValue(value) == 'all') {
        return true;
      }
      if (property == 'opacity' && _isZeroCssLength(value)) {
        return true;
      }
      if (_recoverableZeroBoxStyleProperties.contains(property) &&
          _isZeroCssLength(value)) {
        hasZeroBox = true;
      }
      if (const <String>{'font-size', 'line-height'}.contains(property) &&
          _isZeroCssLength(value)) {
        return true;
      }
      if (property == 'overflow' &&
          _normalizeCssKeywordValue(value) == 'hidden') {
        hasOverflowHidden = true;
      }
      if (property == 'text-indent' && _isLargeNegativeCssLength(value)) {
        return true;
      }
      if (const <String>{
            'left',
            'right',
            'top',
            'bottom',
            'margin-left',
            'margin-right',
            'margin-top',
            'margin-bottom',
          }.contains(property) &&
          _containsLargeNegativeCssLength(value)) {
        return true;
      }
      if (property == 'transform' && _isHidingTransform(value)) {
        return true;
      }
      if (property == 'clip' &&
          _normalizeCssDeclarationValue(value).contains('rect(0')) {
        return true;
      }
    }
    return hasOverflowHidden && hasZeroBox;
  }

  static bool _containsZeroBoxHidingDeclaration(String rawDeclarations) {
    for (final declaration in rawDeclarations.split(';')) {
      final parts = _parseCssDeclaration(declaration);
      if (parts == null) {
        continue;
      }
      if (_recoverableZeroBoxStyleProperties.contains(parts.property) &&
          _isZeroCssLength(parts.value)) {
        return true;
      }
    }
    return false;
  }

  static ({String property, String value})? _parseCssDeclaration(
    String declaration,
  ) {
    final trimmed = declaration.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final separatorIndex = trimmed.indexOf(':');
    if (separatorIndex <= 0) {
      return null;
    }
    final property = trimmed.substring(0, separatorIndex).trim().toLowerCase();
    final value = trimmed.substring(separatorIndex + 1).trim();
    if (property.isEmpty || value.isEmpty) {
      return null;
    }
    return (property: property, value: value);
  }

  static bool _isRecoverableHidingStyleDeclaration(
    String property,
    String value, {
    required bool stripOverflowHidden,
  }) {
    final normalized = _normalizeCssDeclarationValue(value);
    if (normalized.isEmpty) {
      return false;
    }
    return switch (property) {
      'display' => _normalizeCssKeywordValue(value) == 'none',
      'visibility' => const <String>{
        'collapse',
        'hidden',
      }.contains(_normalizeCssKeywordValue(value)),
      'mso-hide' => _normalizeCssKeywordValue(value) == 'all',
      'opacity' => _isZeroCssLength(value),
      'font-size' || 'line-height' => _isZeroCssLength(value),
      'height' ||
      'max-height' ||
      'width' ||
      'max-width' => _isZeroCssLength(value),
      'overflow' =>
        stripOverflowHidden && _normalizeCssKeywordValue(value) == 'hidden',
      'text-indent' => _isLargeNegativeCssLength(value),
      'left' ||
      'right' ||
      'top' ||
      'bottom' ||
      'margin-left' ||
      'margin-right' ||
      'margin-top' ||
      'margin-bottom' => _containsLargeNegativeCssLength(value),
      'transform' => _isHidingTransform(value),
      _ => false,
    };
  }

  static bool _isBlockedWebViewStyleProperty(String property) =>
      _webViewBlockedStyleProperties.contains(property);

  static bool _hasBlockedWebViewStyleKeyword(String property, String value) {
    final normalizedValue = _normalizeCssKeywordValue(value);
    return _webViewBlockedStyleKeywords[property]?.contains(normalizedValue) ??
        false;
  }

  static String _normalizeCssKeywordValue(String value) {
    final normalized = _normalizeCssDeclarationValue(value);
    if (normalized.isEmpty) {
      return '';
    }
    return normalized.split(RegExp(r'\s+')).first;
  }

  static String _normalizeCssDeclarationValue(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s*!important\s*$', caseSensitive: false), '')
        .trim();
  }

  static bool _isZeroCssLength(String value) {
    final normalized = _normalizeCssDeclarationValue(value);
    if (normalized == '0') {
      return true;
    }
    final match = RegExp(
      r'^(-?\d+(?:\.\d+)?)(?:px|pt|pc|em|rem|ex|ch|vw|vh|vmin|vmax|%)?$',
    ).firstMatch(normalized);
    final number = match == null ? null : double.tryParse(match.group(1)!);
    return number == 0;
  }

  static bool _isLargeNegativeCssLength(String value) {
    final normalized = _normalizeCssDeclarationValue(value);
    final match = RegExp(
      r'^(-\d+(?:\.\d+)?)(?:px|pt|pc|em|rem|ex|ch|vw|vh|vmin|vmax|%)?$',
    ).firstMatch(normalized);
    final number = match == null ? null : double.tryParse(match.group(1)!);
    return number != null && number <= -100;
  }

  static bool _containsLargeNegativeCssLength(String value) {
    final normalized = _normalizeCssDeclarationValue(value);
    final matches = RegExp(
      r'(-\d+(?:\.\d+)?)(?:px|pt|pc|em|rem|ex|ch|vw|vh|vmin|vmax|%)?',
    ).allMatches(normalized);
    for (final match in matches) {
      final number = double.tryParse(match.group(1)!);
      if (number != null && number <= -100) {
        return true;
      }
    }
    return false;
  }

  static bool _isHidingTransform(String value) {
    final normalized = _normalizeCssDeclarationValue(value);
    if (RegExp(r'scale(?:x|y)?\(\s*0(?:\.0+)?\s*\)').hasMatch(normalized)) {
      return true;
    }
    if (!normalized.contains('translate')) {
      return false;
    }
    return _containsLargeNegativeCssLength(normalized);
  }

  static bool _containsUnsafeCssValue(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) {
      return true;
    }
    return normalized.contains('url(') ||
        normalized.contains('expression(') ||
        normalized.contains('@import') ||
        normalized.contains('javascript:') ||
        normalized.contains('vbscript:') ||
        normalized.contains('-moz-binding') ||
        normalized.contains('behavior:') ||
        containsUnsafeUriText(normalized) ||
        containsSuspiciousUriText(normalized);
  }

  static bool _isHiddenEmailElement(dom.Element element) {
    if (element.attributes.containsKey('hidden')) {
      return true;
    }
    final tag = (element.localName ?? '').toLowerCase();
    final inputType = element.attributes['type']?.trim().toLowerCase();
    if (tag == 'input' && inputType == 'hidden') {
      return true;
    }
    final ariaHidden = element.attributes['aria-hidden']?.trim().toLowerCase();
    if (ariaHidden == 'true') {
      return true;
    }
    final style = element.attributes['style']?.trim().toLowerCase();
    if (style == null || style.isEmpty) {
      return false;
    }
    return style.contains('display:none') ||
        style.contains('display: none') ||
        style.contains('visibility:hidden') ||
        style.contains('visibility: hidden') ||
        style.contains('mso-hide:all') ||
        style.contains('mso-hide: all');
  }

  static void _trimLeadingWebViewWhitespace(dom.Element? body) {
    if (body == null) {
      return;
    }
    _trimLeadingWebViewNodes(body.nodes);
  }

  static void _trimLeadingWebViewNodes(List<dom.Node> nodes) {
    var index = 0;
    final parents = <(List<dom.Node>, int, dom.Element)>[];
    while (true) {
      if (index >= nodes.length) {
        if (parents.isEmpty) break;
        final (siblings, position, element) = parents.removeLast();
        if (const {
          'img',
          'video',
          'audio',
          'iframe',
        }.contains(element.localName?.toLowerCase())) {
          nodes.clear();
          nodes = siblings;
          index = position;
          break;
        }
        nodes = siblings;
        index = position + 1;
        continue;
      }
      final node = nodes[index];
      if (node is dom.Comment ||
          node is dom.Text &&
              node.text.replaceAll('\u00A0', ' ').trim().isEmpty ||
          node is dom.Element && node.localName?.toLowerCase() == 'br') {
        index++;
        continue;
      }
      if (node is! dom.Element) break;
      parents.add((nodes, index, node));
      nodes = node.nodes;
      index = 0;
    }
    nodes.removeRange(0, index);
    for (final (siblings, position, _) in parents.reversed) {
      siblings.removeRange(0, position);
    }
  }

  static String? toXhtml(String html) {
    if (html.length > _maxHtmlInputLength) return null;
    try {
      final fragment = _parseHtmlFragment(_truncateHtmlInput(html));
      final builder = xml.XmlBuilder();
      final budget = _HtmlNodeBudget(
        maxNodes: _maxHtmlNodeCount,
        maxDepth: _maxHtmlDepth,
        maxDuration: _maxHtmlParseDuration,
      );
      for (final node in fragment.nodes) {
        _appendXml(builder, node, budget, 0);
      }
      if (budget.exceeded) return null;
      final encoded = builder.buildFragment().toXmlString();
      final normalized = encoded.trim();
      return normalized.isEmpty ? null : normalized;
    } on Exception {
      return null;
    }
  }

  static void _appendPlainText(
    StringBuffer buffer,
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth, {
    required bool includeLinkTargets,
    bool preserveParagraphs = false,
    void Function(bool opening, int offset)? onQuoteBoundary,
  }) {
    for (final node in nodes) {
      if (!budget.allow(depth)) {
        return;
      }
      if (node is dom.Text) {
        buffer.write(node.text);
        continue;
      }
      if (node is dom.Element) {
        final tag = (node.localName ?? '').toLowerCase();
        if (_lineBreakTags.contains(tag)) {
          _appendLineBreak(buffer);
          continue;
        }
        if (tag == 'a') {
          _appendPlainTextAnchor(
            buffer,
            node,
            budget,
            depth + 1,
            includeLinkTargets: includeLinkTargets,
            preserveParagraphs: preserveParagraphs,
            onQuoteBoundary: onQuoteBoundary,
          );
          continue;
        }
        final isBlock = isBlockTagForText(tag);
        if (isBlock) {
          _appendLineBreak(buffer);
          if (preserveParagraphs &&
              tag == 'p' &&
              buffer.isNotEmpty &&
              !buffer.toString().endsWith('\n\n')) {
            buffer.write('\n');
          }
        }
        if (tag == 'blockquote') onQuoteBoundary?.call(true, buffer.length);
        _appendPlainText(
          buffer,
          node.nodes,
          budget,
          depth + 1,
          includeLinkTargets: includeLinkTargets,
          preserveParagraphs: preserveParagraphs,
          onQuoteBoundary: onQuoteBoundary,
        );
        if (tag == 'blockquote') onQuoteBoundary?.call(false, buffer.length);
        if (isBlock) {
          _appendLineBreak(buffer);
          if (preserveParagraphs &&
              tag == 'p' &&
              buffer.isNotEmpty &&
              !buffer.toString().endsWith('\n\n')) {
            buffer.write('\n');
          }
        }
        continue;
      }
      if (node.nodes.isNotEmpty) {
        _appendPlainText(
          buffer,
          node.nodes,
          budget,
          depth + 1,
          includeLinkTargets: includeLinkTargets,
          preserveParagraphs: preserveParagraphs,
          onQuoteBoundary: onQuoteBoundary,
        );
      }
    }
  }

  static void _appendPlainTextAnchor(
    StringBuffer buffer,
    dom.Element node,
    _HtmlNodeBudget budget,
    int depth, {
    required bool includeLinkTargets,
    bool preserveParagraphs = false,
    void Function(bool opening, int offset)? onQuoteBoundary,
  }) {
    final labelOffset = buffer.length;
    final labelBuffer = StringBuffer();
    _appendPlainText(
      labelBuffer,
      node.nodes,
      budget,
      depth,
      includeLinkTargets: includeLinkTargets,
      preserveParagraphs: preserveParagraphs,
      onQuoteBoundary: onQuoteBoundary == null
          ? null
          : (opening, offset) => onQuoteBoundary(opening, labelOffset + offset),
    );
    final label = labelBuffer.toString();
    buffer.write(label);
    if (!includeLinkTargets) {
      return;
    }
    final target = plainTextAnchorTarget(node, label: label);
    if (target == null) return;
    _appendPlainTextInlineSeparator(buffer);
    buffer.write(target);
  }

  static String? plainTextAnchorTarget(
    dom.Element node, {
    required String label,
  }) {
    final href = node.attributes[_hrefAttribute];
    if (href == null) {
      return null;
    }
    final safeHref = _sanitizeUriValue(href, _sanitizedLinkSchemes);
    if (safeHref == null ||
        _plainTextAnchorLabelContainsHref(label, safeHref)) {
      return null;
    }
    return safeHref;
  }

  static bool _plainTextAnchorLabelContainsHref(String label, String href) {
    final normalizedLabel = _normalizePlainText(label).toLowerCase();
    if (normalizedLabel.isEmpty) {
      return false;
    }
    return normalizedLabel.contains(href.toLowerCase());
  }

  static void _appendPlainTextInlineSeparator(StringBuffer buffer) {
    if (buffer.isEmpty) {
      return;
    }
    final text = buffer.toString();
    final last = text.codeUnitAt(text.length - 1);
    if (last == 0x09 || last == 0x0a || last == 0x0d || last == 0x20) {
      return;
    }
    buffer.write(' ');
  }

  static void _collectImageSources(
    List<dom.Node> nodes,
    List<String> sources,
    Set<String> seenSources,
    _HtmlNodeBudget budget,
    int depth, {
    bool includeResponsiveSources = false,
  }) {
    for (final node in nodes) {
      if (!budget.allow(depth)) {
        return;
      }
      if (node is dom.Element) {
        final tag = (node.localName ?? '').toLowerCase();
        if (tag == 'img') {
          final source = node.attributes[_srcAttribute]?.trim();
          if (source != null && source.isNotEmpty && seenSources.add(source)) {
            sources.add(source);
          }
        }
        if (includeResponsiveSources &&
            (tag == 'img' ||
                (tag == 'source' && node.parent?.localName == 'picture'))) {
          if (node.attributes['srcset'] case final srcset?) {
            for (final match in _remoteSrcsetCandidatePattern.allMatches(
              srcset,
            )) {
              final source = match.group(1)!;
              if (seenSources.add(source)) sources.add(source);
            }
          }
        }
      }
      if (node.nodes.isNotEmpty) {
        _collectImageSources(
          node.nodes,
          sources,
          seenSources,
          budget,
          depth + 1,
          includeResponsiveSources: includeResponsiveSources,
        );
      }
    }
  }

  static bool _isPlainTextNodes(
    List<dom.Node> nodes,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    for (final node in nodes) {
      if (!budget.allow(depth)) {
        return false;
      }
      if (node is dom.Text) {
        continue;
      }
      if (node is dom.Comment) {
        continue;
      }
      if (node is dom.Element) {
        final tag = (node.localName ?? '').toLowerCase();
        if (_plainTextHtmlIgnoredTags.contains(tag)) {
          continue;
        }
        if (!_plainTextHtmlTags.contains(tag)) {
          return false;
        }
        if (!_isAllowedPlainTextElementAttributes(node)) {
          return false;
        }
        if (!_isPlainTextNodes(node.nodes, budget, depth + 1)) {
          return false;
        }
        continue;
      }
      if (node.nodes.isNotEmpty &&
          !_isPlainTextNodes(node.nodes, budget, depth + 1)) {
        return false;
      }
    }
    return true;
  }

  static bool _isAllowedPlainTextElementAttributes(dom.Element node) {
    if (node.attributes.isEmpty) {
      return true;
    }
    final tag = (node.localName ?? '').toLowerCase();
    for (final entry in node.attributes.entries) {
      final attributeName = entry.key.toString().trim().toLowerCase();
      if (attributeName == 'style') {
        if (!_hasOnlyAllowedPlainTextStyles(entry.value)) {
          return false;
        }
        continue;
      }
      if (_plainTextHtmlGlobalAttributes.contains(attributeName)) {
        if (attributeName != _directionAttribute) {
          continue;
        }
        final directionValue = entry.value.toString().trim().toLowerCase();
        if (_plainTextDirectionValues.contains(directionValue)) {
          continue;
        }
        return false;
      }
      if (tag == 'a' && _plainTextHtmlLinkAttributes.contains(attributeName)) {
        continue;
      }
      if (tag == 'font' &&
          _plainTextHtmlFontAttributes.contains(attributeName)) {
        continue;
      }
      if (attributeName.startsWith('aria-') ||
          attributeName.startsWith('data-')) {
        continue;
      }
      return false;
    }
    return true;
  }

  static bool _hasOnlyAllowedPlainTextStyles(String rawStyle) {
    final style = rawStyle.trim();
    if (style.isEmpty) {
      return true;
    }
    final declarations = style
        .split(';')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty);
    for (final declaration in declarations) {
      final separatorIndex = declaration.indexOf(':');
      if (separatorIndex <= 0) {
        return false;
      }
      final property = declaration
          .substring(0, separatorIndex)
          .trim()
          .toLowerCase();
      if (!_plainTextHtmlStyleProperties.contains(property)) {
        return false;
      }
    }
    return true;
  }

  static void _appendXml(
    xml.XmlBuilder builder,
    dom.Node node,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    if (!budget.allow(depth)) {
      return;
    }
    if (node is dom.Text) {
      builder.text(node.text);
      return;
    }
    if (node is dom.Element) {
      final tag = (node.localName ?? '').toLowerCase();
      final attributes = <String, String>{};
      for (final entry in node.attributes.entries) {
        attributes[entry.key.toString()] = entry.value;
      }
      builder.element(
        tag,
        attributes: attributes,
        nest: () {
          for (final child in node.nodes) {
            _appendXml(builder, child, budget, depth + 1);
          }
        },
      );
      return;
    }
    for (final child in node.nodes) {
      _appendXml(builder, child, budget, depth + 1);
    }
  }

  static void _appendSanitizedHtml(
    StringBuffer buffer,
    dom.Node node,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    if (!budget.allow(depth)) {
      return;
    }
    if (node is dom.Text) {
      buffer.write(_escapeHtml(node.text));
      return;
    }
    if (node is dom.Element) {
      final tag = (node.localName ?? '').toLowerCase();
      if (!_sanitizedAllowedTags.contains(tag)) {
        for (final child in node.nodes) {
          _appendSanitizedHtml(buffer, child, budget, depth + 1);
        }
        return;
      }
      final attributes = _sanitizeAttributes(tag, node.attributes);
      buffer
        ..write('<')
        ..write(tag);
      final entries = attributes.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      for (final entry in entries) {
        buffer
          ..write(' ')
          ..write(entry.key)
          ..write('="')
          ..write(_escapeHtml(entry.value))
          ..write('"');
      }
      if (_sanitizedVoidTags.contains(tag)) {
        buffer.write(' />');
        return;
      }
      buffer.write('>');
      for (final child in node.nodes) {
        _appendSanitizedHtml(buffer, child, budget, depth + 1);
      }
      buffer
        ..write('</')
        ..write(tag)
        ..write('>');
      return;
    }
    if (node.nodes.isNotEmpty) {
      for (final child in node.nodes) {
        _appendSanitizedHtml(buffer, child, budget, depth + 1);
      }
    }
  }

  static void _appendSimplifiedWebViewHtml(
    StringBuffer buffer,
    dom.Node node,
    _HtmlNodeBudget budget,
    int depth,
  ) {
    if (!budget.allow(depth)) {
      return;
    }
    if (node is dom.Text) {
      buffer.write(_escapeHtml(node.text));
      return;
    }
    if (node is! dom.Element) {
      for (final child in node.nodes) {
        _appendSimplifiedWebViewHtml(buffer, child, budget, depth + 1);
      }
      return;
    }
    final tag = (node.localName ?? '').toLowerCase();
    if (tag == 'table' ||
        tag == 'tbody' ||
        tag == 'thead' ||
        tag == 'tfoot' ||
        tag == 'html' ||
        tag == 'body') {
      for (final child in node.nodes) {
        _appendSimplifiedWebViewHtml(buffer, child, budget, depth + 1);
      }
      return;
    }
    if (tag == 'tr' || tag == 'td' || tag == 'th') {
      buffer.write('<div>');
      for (final child in node.nodes) {
        _appendSimplifiedWebViewHtml(buffer, child, budget, depth + 1);
      }
      buffer.write('</div>');
      return;
    }
    if (!_sanitizedAllowedTags.contains(tag)) {
      for (final child in node.nodes) {
        _appendSimplifiedWebViewHtml(buffer, child, budget, depth + 1);
      }
      return;
    }
    final attributes = _sanitizeAttributes(tag, node.attributes);
    buffer
      ..write('<')
      ..write(tag);
    final entries = attributes.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final entry in entries) {
      buffer
        ..write(' ')
        ..write(entry.key)
        ..write('="')
        ..write(_escapeHtml(entry.value))
        ..write('"');
    }
    if (_sanitizedVoidTags.contains(tag)) {
      buffer.write(' />');
      return;
    }
    buffer.write('>');
    for (final child in node.nodes) {
      _appendSimplifiedWebViewHtml(buffer, child, budget, depth + 1);
    }
    buffer
      ..write('</')
      ..write(tag)
      ..write('>');
  }

  static Map<String, String> _sanitizeAttributes(
    String tag,
    Map<Object?, String> attributes,
  ) {
    final allowed = _sanitizedAllowedAttributes[tag] ?? const <String>{};
    if (allowed.isEmpty) return const <String, String>{};
    final sanitized = <String, String>{};
    for (final entry in attributes.entries) {
      final name = entry.key.toString().toLowerCase();
      if (!allowed.contains(name)) continue;
      final rawValue = entry.value;
      if (name == _hrefAttribute) {
        final safeValue = _sanitizeUriValue(rawValue, _sanitizedLinkSchemes);
        if (safeValue != null) {
          sanitized[name] = safeValue;
        }
        continue;
      }
      if (name == _srcAttribute) {
        final safeValue = _sanitizeUriValue(rawValue, _sanitizedImageSchemes);
        if (safeValue != null) {
          sanitized[name] = safeValue;
        }
        continue;
      }
      sanitized[name] = rawValue;
    }
    return sanitized;
  }

  static String? _sanitizeUriValue(String value, Set<String> allowedSchemes) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (containsUnsafeUriText(trimmed) || containsSuspiciousUriText(trimmed)) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (!allowedSchemes.contains(scheme)) return null;
    if (scheme == 'data') {
      UriData? data;
      try {
        data = uri.data;
      } on FormatException {
        return null;
      }
      final mimeType = data?.mimeType.trim().toLowerCase() ?? '';
      if (!mimeType.startsWith('image/')) {
        return null;
      }
      return trimmed;
    }
    if (uri.userInfo.trim().isNotEmpty) return null;
    if (uri.host.trim().isEmpty &&
        !_sanitizedHostOptionalSchemes.contains(scheme)) {
      return null;
    }
    return trimmed;
  }

  static void _appendLineBreak(StringBuffer buffer) {
    if (buffer.isEmpty) return;
    if (buffer.toString().endsWith(_lineBreak)) {
      return;
    }
    buffer.write(_lineBreak);
  }

  static String _normalizePlainText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final collapsed = trimmed.replaceAll(_spaceCollapse, ' ');
    final withoutExtras = collapsed.replaceAll(
      _multiLineBreaks,
      _doubleLineBreak,
    );
    final lines = withoutExtras.split(_lineBreak);
    final cleaned = <String>[];
    for (final line in lines) {
      final normalizedLine = line.trim();
      if (normalizedLine.isEmpty) continue;
      cleaned.add(normalizedLine);
    }
    return cleaned.join(_lineBreak);
  }

  static String _escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static dom.Document parseDocument(String html) =>
      html_parser.HtmlParser(html, tree: _IndexedHtmlTreeBuilder()).parse();

  static dom.DocumentFragment _parseHtmlFragment(String html) =>
      html_parser.HtmlParser(
        html,
        tree: _IndexedHtmlTreeBuilder(),
      ).parseFragment();

  static String toHtmlFragment(String html) =>
      serializeHtml(_parseHtmlFragment(html), childrenOnly: true);

  static String serializeHtml(dom.Node node, {bool childrenOnly = false}) {
    final buffer = StringBuffer();
    final parents = <(Iterator<dom.Node>, String)>[];
    var children = childrenOnly
        ? node.nodes.iterator
        : <dom.Node>[node].iterator;
    while (true) {
      if (!children.moveNext()) {
        if (parents.isEmpty) break;
        final (siblings, closingTag) = parents.removeLast();
        buffer.write(closingTag);
        children = siblings;
        continue;
      }
      final current = children.current;
      if (current is dom.Element) {
        final shell = current.clone(false).outerHtml;
        if (current.nodes.isEmpty) {
          buffer.write(shell);
          continue;
        }
        final closingTag = dom_parsing.isVoidElement(current.localName)
            ? ''
            : '</${current.localName}>';
        buffer.write(shell.substring(0, shell.length - closingTag.length));
        final first = current.nodes.first;
        if (const {'pre', 'textarea', 'listing'}.contains(current.localName) &&
            first is dom.Text &&
            first.data.startsWith('\n')) {
          buffer.write('\n');
        }
        parents.add((children, closingTag));
        children = current.nodes.iterator;
      } else if (current is dom.Text) {
        dom_parsing.writeTextNodeAsHtml(buffer, current);
      } else if (current is dom.Comment) {
        buffer.write('<!--${current.data}-->');
      } else if (current is dom.DocumentType) {
        buffer.write(current);
      } else {
        parents.add((children, ''));
        children = current.nodes.iterator;
      }
    }
    return buffer.toString();
  }

  static String _truncateHtmlInput(String html) {
    if (html.length <= _maxHtmlInputLength) {
      return html;
    }
    return html.substring(0, _maxHtmlInputLength);
  }
}

class _IndexedHtmlTreeBuilder extends html_tree.TreeBuilder {
  _IndexedHtmlTreeBuilder() : super(true);

  late final _indexedOpenElements = _HtmlOpenElements();

  @override
  List<dom.Element> get openElements => _indexedOpenElements;

  @override
  bool elementInScope(dynamic target, {String? variant}) {
    if (target is String &&
        !_indexedOpenElements.containsName(target) &&
        openElements.isNotEmpty &&
        openElements.first.localName == 'html' &&
        openElements.first.namespaceUri == HtmlContentCodec._htmlNamespaceUri &&
        const {null, 'button', 'list', 'table', 'select'}.contains(variant)) {
      return false;
    }
    return super.elementInScope(target, variant: variant);
  }
}

class _HtmlOpenElements extends ListBase<dom.Element> {
  final _elements = <dom.Element>[];
  final _names = <String?, int>{};

  bool containsName(String name) => _names.containsKey(name);

  void _added(dom.Element element) =>
      _names.update(element.localName, (count) => count + 1, ifAbsent: () => 1);

  void _removed(dom.Element element) {
    final count = _names[element.localName]!;
    if (count == 1) {
      _names.remove(element.localName);
    } else {
      _names[element.localName] = count - 1;
    }
  }

  @override
  int get length => _elements.length;

  @override
  set length(int value) {
    RangeError.checkValueInInterval(value, 0, _elements.length);
    for (var index = value; index < _elements.length; index++) {
      _removed(_elements[index]);
    }
    _elements.length = value;
  }

  @override
  dom.Element operator [](int index) => _elements[index];

  @override
  void operator []=(int index, dom.Element value) {
    final previous = _elements[index];
    _elements[index] = value;
    _removed(previous);
    _added(value);
  }

  @override
  void add(dom.Element value) {
    _elements.add(value);
    _added(value);
  }

  @override
  void insert(int index, dom.Element value) {
    _elements.insert(index, value);
    _added(value);
  }
}

class _HtmlNodeBudget {
  _HtmlNodeBudget({
    required this.maxNodes,
    required this.maxDepth,
    required this.maxDuration,
  });

  final int maxNodes;
  final int maxDepth;
  final Duration maxDuration;
  var _visited = 0;
  bool exceeded = false;
  final Stopwatch _timer = Stopwatch()..start();

  bool allow(int depth) {
    if (depth > maxDepth ||
        _timer.elapsed > maxDuration ||
        _visited >= maxNodes) {
      exceeded = true;
      return false;
    }
    _visited += 1;
    return true;
  }
}

List<Map<String, Object>> _deriveEmailHtmlDerivationsForCache(
  List<String> normalizedHtmlBodies,
) {
  final derivations = <Map<String, Object>>[];
  for (final normalizedHtml in normalizedHtmlBodies) {
    final derivation = HtmlContentCodec.emailDerivations(normalizedHtml);
    derivations.add(<String, Object>{
      'normalizedHtml': normalizedHtml,
      'preparedFlutterHtml': derivation.preparedFlutterHtml,
      'exceededBudget': derivation.exceededBudget,
      'visibleBodyText': derivation.visibleBodyText,
      'isPlainTextHtml': derivation.isPlainTextHtml,
      'hasHiddenLinkTargets': derivation.hasHiddenLinkTargets,
      'containsRemoteImages': derivation.containsRemoteImages,
      'containsOriginalRemoteImages': derivation.containsOriginalRemoteImages,
      'containsBlockedWebViewContent': derivation.containsBlockedWebViewContent,
      'containsCidImages': derivation.containsCidImages,
    });
  }
  return derivations;
}

typedef EmailHtmlDerivation = ({
  String preparedFlutterHtml,
  bool exceededBudget,
  String visibleBodyText,
  bool isPlainTextHtml,
  bool hasHiddenLinkTargets,
  bool containsRemoteImages,
  bool containsOriginalRemoteImages,
  bool containsBlockedWebViewContent,
  bool containsCidImages,
});
