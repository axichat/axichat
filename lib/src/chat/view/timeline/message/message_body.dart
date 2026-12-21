// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of '../../chat.dart';

typedef _MessageBubbleExtraAdder =
    void Function(
      Widget child, {
      required ShapeBorder shape,
      double? spacing,
      Key? key,
    });

class _MessageSubjectBanner extends StatelessWidget {
  const _MessageSubjectBanner({required this.subject, required this.textColor});

  final String subject;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final style = context.textTheme.small.copyWith(
      color: textColor,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    final width = TextPainter.computeWidth(
      text: TextSpan(text: subject, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
    );
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      spacing: context.spacing.xs,
      children: [
        Text(subject, style: style),
        DecoratedBox(
          decoration: BoxDecoration(color: context.colorScheme.border),
          child: SizedBox(width: width, height: context.borderSide.width),
        ),
      ],
    );
  }
}

class _CollapsedEmailPreview extends StatelessWidget {
  const _CollapsedEmailPreview({
    required this.text,
    required this.textStyle,
    required this.linkColor,
    required this.onLinkTap,
    this.quotedTextHtml,
    this.onViewFullEmail,
    this.footer,
  });

  final String text;
  final TextStyle textStyle;
  final Color? linkColor;
  final void Function(String url, {bool forceDialog}) onLinkTap;
  final String? quotedTextHtml;
  final VoidCallback? onViewFullEmail;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return ChatMessageFooterColumn(
      spacing: context.spacing.xs,
      footer: quotedTextHtml == null ? footer : null,
      children: [
        Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textStyle,
        ),
        if (onViewFullEmail != null)
          AxiButton.ghost(
            size: AxiButtonSize.sm,
            foregroundColor: linkColor,
            onPressed: onViewFullEmail,
            child: Text(context.l10n.chatEmailWebViewTipTitle),
          ),
        if (quotedTextHtml case final html?) ...[
          _MessageHtmlBody(
            html: html,
            exceededBudget: false,
            textStyle: textStyle,
            textColor: textStyle.color ?? context.colorScheme.foreground,
            linkColor: linkColor ?? context.colorScheme.primary,
            shouldLoadImages: false,
            collapseQuotes: true,
            showQuoteControlsOnly: true,
            onLinkTap: onLinkTap,
          ),
          ?footer,
        ],
      ],
    );
  }
}

class _MessageTextBody extends StatelessWidget {
  _MessageTextBody({
    required this.contentKey,
    required String text,
    required this.quotedTextHtml,
    required this.baseStyle,
    required this.linkStyle,
    required this.details,
    required this.detailOpticalOffsetFactors,
    required this.onLinkTap,
  }) : text = quotedTextHtml == null && text.trim().isNotEmpty ? text : null;

  final Object contentKey;
  final String? text;
  final String? quotedTextHtml;
  final TextStyle baseStyle;
  final TextStyle linkStyle;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;
  final void Function(String url, {bool forceDialog}) onLinkTap;

  bool get hasContent =>
      quotedTextHtml != null || text != null || details.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (text case final body?) {
      return _ParsedMessageBody(
        contentKey: contentKey,
        text: body,
        baseStyle: baseStyle,
        linkStyle: linkStyle,
        details: details,
        detailOpticalOffsetFactors: detailOpticalOffsetFactors,
        onLinkTap: onLinkTap,
      );
    }
    final footer = details.isEmpty
        ? null
        : ChatInlineDetails(
            details: details,
            detailOpticalOffsetFactors: detailOpticalOffsetFactors,
          );
    if (quotedTextHtml case final html?) {
      return _MessageHtmlBody(
        key: ValueKey<Object>(contentKey),
        footer: footer,
        html: html,
        exceededBudget: false,
        textStyle: baseStyle,
        textColor: baseStyle.color ?? context.colorScheme.foreground,
        linkColor: linkStyle.color ?? context.colorScheme.primary,
        shouldLoadImages: false,
        collapseQuotes: true,
        onLinkTap: onLinkTap,
      );
    }
    return Padding(
      padding: .only(top: context.spacing.xs),
      child: footer,
    );
  }
}

class _ParsedMessageBody extends StatefulWidget {
  const _ParsedMessageBody({
    required this.text,
    required this.baseStyle,
    required this.linkStyle,
    required this.details,
    required this.onLinkTap,
    this.detailOpticalOffsetFactors = const <int, double>{},
    this.contentKey,
  });

  final String text;
  final TextStyle baseStyle;
  final TextStyle linkStyle;
  final List<InlineSpan> details;
  final Map<int, double> detailOpticalOffsetFactors;
  final ValueChanged<String> onLinkTap;
  final Object? contentKey;

  @override
  State<_ParsedMessageBody> createState() => _ParsedMessageBodyState();
}

class _ParsedMessageBodyState extends State<_ParsedMessageBody> {
  late ParsedMessageText _parsed;

  @override
  void initState() {
    super.initState();
    _refreshParsedText();
  }

  @override
  void didUpdateWidget(covariant _ParsedMessageBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.baseStyle != widget.baseStyle ||
        oldWidget.linkStyle != widget.linkStyle) {
      _refreshParsedText();
    }
  }

  void _refreshParsedText() {
    _parsed = parseMessageText(
      text: widget.text,
      baseStyle: widget.baseStyle,
      linkStyle: widget.linkStyle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textKey = widget.contentKey == null
        ? null
        : ValueKey(widget.contentKey);
    return BlocSelector<ChatSearchCubit, ChatSearchState, String>(
      selector: (state) => state.active ? state.query.trim() : '',
      builder: (context, query) => DynamicInlineText(
        key: textKey,
        text: _parsed.highlightedBody(query, context.textTheme.searchMatch),
        details: widget.details,
        detailOpticalOffsetFactors: widget.detailOpticalOffsetFactors,
        links: _parsed.links,
        onLinkTap: widget.onLinkTap,
        onLinkLongPress: (url) =>
            openAxiLink(context, link: url, forceDialog: true),
      ),
    );
  }
}

class _MessageHtmlBody extends StatefulWidget {
  const _MessageHtmlBody({
    super.key,
    required this.html,
    required this.exceededBudget,
    required this.textStyle,
    required this.textColor,
    required this.linkColor,
    required this.shouldLoadImages,
    required this.onLinkTap,
    this.collapseQuotes = false,
    this.showQuoteControlsOnly = false,
    this.footer,
  });

  final String html;
  final bool exceededBudget;
  final TextStyle textStyle;
  final Color textColor;
  final Color linkColor;
  final bool shouldLoadImages;
  final void Function(String url, {bool forceDialog}) onLinkTap;
  final bool collapseQuotes;
  final bool showQuoteControlsOnly;
  final Widget? footer;

  @override
  State<_MessageHtmlBody> createState() => _MessageHtmlBodyState();
}

class _MessageHtmlBodyState extends State<_MessageHtmlBody> {
  static const int _maxDocumentCacheEntries = 128;
  static const int _maxDocumentCacheBytes = 16 * 1024 * 1024;
  static final LinkedHashMap<
    String,
    ({html_dom.Document document, int retainedBytes})
  >
  _documentCacheByDigest =
      LinkedHashMap<
        String,
        ({html_dom.Document document, int retainedBytes})
      >();
  static int _documentCacheBytes = 0;

  late _EmailHtmlContent _content;

  @override
  void initState() {
    super.initState();
    _content = _EmailHtmlContent(widget, _displayDocument());
  }

  @override
  void didUpdateWidget(covariant _MessageHtmlBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final documentChanged =
        oldWidget.html != widget.html ||
        oldWidget.collapseQuotes != widget.collapseQuotes ||
        oldWidget.showQuoteControlsOnly != widget.showQuoteControlsOnly;
    if (documentChanged ||
        oldWidget.textStyle != widget.textStyle ||
        oldWidget.textColor != widget.textColor ||
        oldWidget.linkColor != widget.linkColor ||
        oldWidget.shouldLoadImages != widget.shouldLoadImages ||
        oldWidget.onLinkTap != widget.onLinkTap) {
      _content = _EmailHtmlContent(
        widget,
        documentChanged ? _displayDocument() : _content.document,
      );
    }
  }

  html_dom.Document _displayDocument() {
    final document = _documentForHtml(widget.html);
    final body = document.body;
    if (widget.collapseQuotes && body != null) {
      _groupVisibleQuotes(body, hideUnquotedText: widget.showQuoteControlsOnly);
    }
    return document;
  }

  static void _groupVisibleQuotes(
    html_dom.Element root, {
    required bool hideUnquotedText,
  }) {
    final runs = <List<html_dom.Element>>[];
    var run = <html_dom.Element>[];

    void visit(html_dom.Node node) {
      if (node is html_dom.Text) {
        if (node.text.trim().isNotEmpty) run = [];
        return;
      }
      if (node is! html_dom.Element || node.localName == 'br') return;
      if (hideUnquotedText && node.localName == 'axi-email-text') {
        if (node.text.trim().isNotEmpty) run = [];
        node.remove();
      } else if (node.localName == 'blockquote') {
        if (run.isEmpty) runs.add(run);
        run.add(node);
      } else if (const {
        'div',
        'p',
        'span',
        'axi-email-text',
      }.contains(node.localName)) {
        for (final child in node.nodes.toList()) {
          visit(child);
        }
      } else {
        run = [];
        _groupVisibleQuotes(node, hideUnquotedText: hideUnquotedText);
      }
    }

    for (final child in root.nodes.toList()) {
      visit(child);
    }
    html_dom.Element? previousParent;
    var groupIndex = 0;
    for (final quotes in runs) {
      final group = quotes.length == 1 ? quotes.single : _mergeQuoteRun(quotes);
      final parent = group.parent!;
      if (parent != previousParent) groupIndex = 0;
      previousParent = parent;
      html_dom.Node? previous;
      while (parent.nodes[groupIndex] != group) {
        final child = parent.nodes[groupIndex++];
        if (child is! html_dom.Comment &&
            (child is! html_dom.Text || child.text.trim().isNotEmpty)) {
          previous = child;
        }
      }
      if (previous != null &&
          (previous is! html_dom.Element ||
              (previous.localName != 'br' &&
                  previous.localName != 'axi-email-text' &&
                  !HtmlContentCodec.isBlockTagForText(previous.localName)))) {
        parent.nodes.insert(groupIndex, html_dom.Element.tag('br'));
        groupIndex++;
      }
      _groupVisibleQuotes(group, hideUnquotedText: false);
      deferEmailQuote(group);
    }
  }

  static html_dom.Element _mergeQuoteRun(List<html_dom.Element> quotes) {
    final ancestors = <html_dom.Element>{};
    for (var node = quotes.first.parent; node != null; node = node.parent) {
      ancestors.add(node);
    }
    var parent = quotes.last.parent!;
    while (!ancestors.contains(parent)) {
      parent = parent.parent!;
    }

    html_dom.Element boundary(html_dom.Element node, {required bool start}) {
      while (node.parent != parent) {
        final wrapper = node.parent!;
        final index = wrapper.nodes.indexOf(node);
        final outside = start
            ? wrapper.nodes.sublist(0, index)
            : wrapper.nodes.sublist(index + 1);
        if (outside.isNotEmpty) {
          final container = wrapper.parent!;
          final sibling = wrapper.clone(false)..nodes.addAll(outside);
          final position = container.nodes.indexOf(wrapper);
          container.nodes.insert(start ? position : position + 1, sibling);
          (start ? wrapper : sibling).attributes.remove('id');
        }
        node = wrapper;
      }
      return node;
    }

    final first = boundary(quotes.first, start: true);
    final last = boundary(quotes.last, start: false);
    final nodes = parent.nodes.sublist(
      parent.nodes.indexOf(first),
      parent.nodes.indexOf(last) + 1,
    );
    final group = html_dom.Element.tag('blockquote');
    parent.insertBefore(group, first);
    group.nodes.addAll(nodes);
    for (final quote in quotes) {
      quote.replaceWith(
        html_dom.Element.tag('div')
          ..attributes.addAll(quote.attributes)
          ..nodes.addAll(quote.nodes.toList()),
      );
    }
    return group;
  }

  static html_dom.Document _documentForHtml(String html) {
    final (:key, :retainedBytes) = _documentCacheKey(html);
    final cached = _cachedDocumentForKey(key);
    if (cached != null) {
      try {
        return cached.clone(true);
      } on Exception {
        _removeCachedDocument(key);
      }
    }
    try {
      final document = HtmlContentCodec.parseDocument(html);
      _putCachedDocument(key, document, retainedBytes);
      return document.clone(true);
    } on Exception {
      return HtmlContentCodec.parseDocument(html);
    }
  }

  static html_dom.Document? _cachedDocumentForKey(String key) {
    final cached = _documentCacheByDigest.remove(key);
    if (cached == null) {
      return null;
    }
    _documentCacheByDigest[key] = cached;
    return cached.document;
  }

  static void _putCachedDocument(
    String key,
    html_dom.Document document,
    int retainedBytes,
  ) {
    final replaced = _documentCacheByDigest.remove(key);
    if (replaced != null) {
      _documentCacheBytes -= replaced.retainedBytes;
    }
    _documentCacheByDigest[key] = (
      document: document,
      retainedBytes: retainedBytes,
    );
    _documentCacheBytes += retainedBytes;
    while (_documentCacheByDigest.length > _maxDocumentCacheEntries ||
        _documentCacheBytes > _maxDocumentCacheBytes) {
      final removed = _documentCacheByDigest.remove(
        _documentCacheByDigest.keys.first,
      );
      if (removed == null) {
        break;
      }
      _documentCacheBytes -= removed.retainedBytes;
    }
  }

  static void _removeCachedDocument(String key) {
    final removed = _documentCacheByDigest.remove(key);
    if (removed != null) {
      _documentCacheBytes -= removed.retainedBytes;
    }
  }

  static ({String key, int retainedBytes}) _documentCacheKey(String html) {
    final bytes = utf8.encode(html);
    final digest = sha256.convert(bytes);
    final key = '${html.length}:$digest';
    return (key: key, retainedBytes: key.length + bytes.length);
  }

  @visibleForTesting
  static void resetDocumentCacheForTesting() {
    _documentCacheByDigest.clear();
    _documentCacheBytes = 0;
  }

  @visibleForTesting
  static int get documentCacheEntryCountForTesting =>
      _documentCacheByDigest.length;

  @visibleForTesting
  static bool documentCacheClonesAreIndependentForTesting(String html) {
    resetDocumentCacheForTesting();
    final first = _documentForHtml(html);
    final second = _documentForHtml(html);
    first.body?.append(html_dom.Element.tag('span')..text = 'mutated');
    return !identical(first, second) &&
        second.body?.text.contains('mutated') != true;
  }

  @override
  Widget build(BuildContext context) {
    final children = [
      if (widget.exceededBudget) const EmailHtmlBudgetNotice(),
      _content,
    ];
    if (widget.collapseQuotes && widget.footer != null) {
      return Column(
        mainAxisSize: .min,
        crossAxisAlignment: .start,
        spacing: context.spacing.xs,
        children: [...children, widget.footer!],
      );
    }
    return ChatMessageFooterColumn(
      spacing: context.spacing.xs,
      footer: widget.footer,
      children: children,
    );
  }
}

class _EmailHtmlContent extends StatelessWidget {
  _EmailHtmlContent(_MessageHtmlBody source, this.document)
    : onLinkTap = source.onLinkTap,
      textStyle = source.textStyle,
      textColor = source.textColor,
      linkColor = source.linkColor,
      shouldLoadImages = source.shouldLoadImages,
      collapseQuotes = source.collapseQuotes;

  final html_dom.Document document;
  final void Function(String url, {bool forceDialog}) onLinkTap;
  final TextStyle textStyle;
  final Color textColor;
  final Color linkColor;
  final bool shouldLoadImages;
  final bool collapseQuotes;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final extensions = createEmailHtmlExtensions(
      shouldLoadImages: shouldLoadImages,
      collapseQuotes: collapseQuotes,
      quoteForegroundColor: linkColor,
    );
    if (collapseQuotes) {
      extensions.insert(
        0,
        _EmailQuoteTextExtension(
          baseStyle: textStyle,
          linkStyle: textStyle.copyWith(color: linkColor),
          onLinkTap: onLinkTap,
        ),
      );
    }
    return html_widget.Html.fromDom(
      document: document,
      shrinkWrap: true,
      extensions: extensions,
      style: createEmailHtmlStyles(
        fallbackFontSize:
            textStyle.fontSize ??
            textTheme.p.fontSize ??
            textTheme.small.fontSize ??
            context.sizing.menuItemIconSize,
        textColor: textColor,
        linkColor: linkColor,
      ),
      onLinkTap: (url, _, _) {
        if (url != null) onLinkTap(url, forceDialog: true);
      },
    );
  }
}

class _EmailQuoteTextExtension extends html_widget.HtmlExtension {
  const _EmailQuoteTextExtension({
    required this.baseStyle,
    required this.linkStyle,
    required this.onLinkTap,
  });

  final TextStyle baseStyle;
  final TextStyle linkStyle;
  final ValueChanged<String> onLinkTap;

  @override
  Set<String> get supportedTags => const {'axi-email-text'};

  @override
  InlineSpan build(html_widget.ExtensionContext context) {
    return WidgetSpan(
      child: _ParsedMessageBody(
        text: context.element!.text,
        baseStyle: baseStyle,
        linkStyle: linkStyle,
        details: const [],
        onLinkTap: onLinkTap,
      ),
    );
  }
}

@visibleForTesting
void resetMessageHtmlDocumentCacheForTesting() {
  _MessageHtmlBodyState.resetDocumentCacheForTesting();
}

@visibleForTesting
int messageHtmlDocumentCacheEntryCountForTesting() {
  return _MessageHtmlBodyState.documentCacheEntryCountForTesting;
}

@visibleForTesting
bool messageHtmlDocumentCacheClonesAreIndependentForTesting(String html) {
  return _MessageHtmlBodyState.documentCacheClonesAreIndependentForTesting(
    html,
  );
}

class _MessageHtmlWebViewBody extends StatelessWidget {
  const _MessageHtmlWebViewBody({
    super.key,
    required this.html,
    required this.loadingHtml,
    required this.exceededBudget,
    required this.rawHtml,
    required this.diagnosticContentKey,
    required this.textStyle,
    required this.backgroundColor,
    required this.textColor,
    required this.linkColor,
    required this.baseFontSize,
    required this.shouldLoadImages,
    required this.contentMode,
    required this.initialContentHeight,
    required this.onLinkTap,
    required this.onContentHeightChanged,
    this.paintContent = true,
  });

  final String html;
  final String loadingHtml;
  final bool exceededBudget;
  final String? rawHtml;
  final Object diagnosticContentKey;
  final TextStyle textStyle;
  final Color backgroundColor;
  final Color textColor;
  final Color linkColor;
  final double baseFontSize;
  final bool shouldLoadImages;
  final EmailHtmlContentMode contentMode;
  final double? initialContentHeight;
  final void Function(String url, {bool forceDialog}) onLinkTap;
  final ValueChanged<double> onContentHeightChanged;
  final bool paintContent;

  @override
  Widget build(BuildContext context) {
    final sizing = context.sizing;
    return SizedBox(
      width: double.infinity,
      child: EmailHtmlWebView.embedded(
        html: html,
        allowRemoteImages: shouldLoadImages,
        diagnosticContentKey: diagnosticContentKey,
        diagnosticRawHtml: rawHtml,
        diagnosticFlutterHtml: loadingHtml,
        paintContent: paintContent,
        minHeight: sizing.attachmentPreviewExtent,
        backgroundColor: backgroundColor,
        textColor: textColor,
        linkColor: linkColor,
        baseFontSize: baseFontSize,
        contentMode: contentMode,
        initialContentHeight: initialContentHeight,
        onContentHeightChanged: onContentHeightChanged,
        loadingFallback: _MessageHtmlBody(
          html: loadingHtml,
          exceededBudget: exceededBudget,
          textStyle: textStyle,
          textColor: textColor,
          linkColor: linkColor,
          shouldLoadImages: false,
          onLinkTap: onLinkTap,
        ),
        simplifyLayout: true,
        onLinkTap: (url) => onLinkTap(url, forceDialog: true),
      ),
    );
  }
}
