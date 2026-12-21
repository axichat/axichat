// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/common/ui/email_html_structure_extension.dart';

class _EmailHtmlAnchor {
  const _EmailHtmlAnchor({
    required this.key,
    required this.uri,
    required this.onTap,
    required this.onShowActions,
  });

  final Key key;
  final Uri uri;
  final VoidCallback onTap;
  final VoidCallback onShowActions;
}

class _EmailLinkRecognizer extends TapGestureRecognizer {
  _EmailLinkRecognizer(this.context);

  final BuildContext context;
  final _hold = LongPressGestureRecognizer();

  void update(_EmailHtmlAnchor anchor) {
    onTap = anchor.onTap;
    onSecondaryTap = anchor.onShowActions;
    _hold.onLongPress = anchor.onShowActions;
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    AxiContextMenuRegion.claimSecondaryTap(context, event);
    super.addAllowedPointer(event);
    _hold.addPointer(event);
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }
}

class _EmailHtmlAnchorSpan extends TextSpan {
  const _EmailHtmlAnchorSpan({
    required this.anchor,
    required super.children,
    required super.style,
  });

  final _EmailHtmlAnchor anchor;

  static bool containsOnlyText(InlineSpan span) =>
      span is TextSpan && (span.children?.every(containsOnlyText) ?? true);

  static bool containsAnchor(InlineSpan span) =>
      span is _EmailHtmlAnchorSpan ||
      span is TextSpan && (span.children?.any(containsAnchor) ?? false);
}

class _EmailHtmlParagraphBox extends StatelessWidget {
  const _EmailHtmlParagraphBox({required this.box});

  final CssBoxWidget box;

  @override
  Widget build(BuildContext context) {
    final child = box.child;
    if (child is! Text ||
        child.textSpan == null ||
        !_EmailHtmlAnchorSpan.containsAnchor(child.textSpan!)) {
      return box;
    }
    return CssBoxWidget(
      key: box.key,
      style: box.style,
      textDirection: box.textDirection,
      childIsReplaced: box.childIsReplaced,
      shrinkWrap: box.shrinkWrap,
      top: box.top,
      child: _EmailLinkParagraph(text: child),
    );
  }
}

class _EmailLinkEntry {
  const _EmailLinkEntry({
    required this.anchor,
    required this.range,
    required this.identifier,
    required this.recognizer,
  });

  final _EmailHtmlAnchor anchor;
  final TextRange range;
  final String identifier;
  final _EmailLinkRecognizer recognizer;
}

class _EmailLinkParagraph extends StatefulWidget {
  const _EmailLinkParagraph({required this.text});

  final Text text;

  @override
  State<_EmailLinkParagraph> createState() => _EmailLinkParagraphState();
}

class _EmailLinkParagraphState extends State<_EmailLinkParagraph> {
  List<_EmailLinkEntry> _links = const [];
  late Listenable _scrollPositions;
  late InlineSpan _text;
  Key? _focusedAnchor;

  @override
  void initState() {
    super.initState();
    _prepareText();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scrollPositions = Listenable.merge([
      Scrollable.maybeOf(context, axis: .horizontal)?.position,
      Scrollable.maybeOf(context, axis: .vertical)?.position,
    ]);
  }

  @override
  void didUpdateWidget(_EmailLinkParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.text.textSpan, oldWidget.text.textSpan)) {
      _prepareText();
    }
  }

  void _prepareText() {
    final previousRecognizers = {
      for (final link in _links)
        (link.anchor.key, link.anchor.uri): link.recognizer,
    };
    final links = <_EmailLinkEntry>[];
    var offset = 0;
    InlineSpan visit(InlineSpan span, [_EmailLinkEntry? link]) {
      if (span is! TextSpan) {
        offset += span.toPlainText(includeSemanticsLabels: false).length;
        return span;
      }
      if (span is _EmailHtmlAnchorSpan) {
        final label = span.toPlainText(includeSemanticsLabels: false);
        link = _EmailLinkEntry(
          anchor: span.anchor,
          range: TextRange(start: offset, end: offset + label.length),
          identifier: 'email-link-${links.length}',
          recognizer:
              (previousRecognizers.remove((span.anchor.key, span.anchor.uri)) ??
                    _EmailLinkRecognizer(context))
                ..update(span.anchor),
        );
        links.add(link);
      }
      offset += span.text?.length ?? 0;
      return TextSpan(
        text: span.text,
        children: span.children?.map((child) => visit(child, link)).toList(),
        style: span.style,
        recognizer: link == null ? span.recognizer : link.recognizer,
        mouseCursor: link == null ? span.mouseCursor : SystemMouseCursors.click,
        onEnter: span.onEnter,
        onExit: span.onExit,
        semanticsLabel: span.semanticsLabel,
        semanticsIdentifier: link == null
            ? span.semanticsIdentifier
            : link.identifier,
        locale: span.locale,
        spellOut: span.spellOut,
      );
    }

    _text = visit(widget.text.textSpan!);
    _links = links;
    for (final recognizer in previousRecognizers.values) {
      recognizer.dispose();
    }
    if (!_links.any((link) => link.anchor.key == _focusedAnchor)) {
      _focusedAnchor = null;
    }
  }

  @override
  void dispose() {
    for (final link in _links) {
      link.recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final defaults = DefaultTextStyle.of(context);
    final lineHeight = MediaQuery.maybeLineHeightScaleFactorOverrideOf(context);
    final letterSpacing = MediaQuery.maybeLetterSpacingOverrideOf(context);
    final wordSpacing = MediaQuery.maybeWordSpacingOverrideOf(context);
    final style =
        (MediaQuery.boldTextOf(context)
                ? defaults.style
                      .merge(widget.text.style)
                      .copyWith(fontWeight: context.textTheme.table.fontWeight)
                : defaults.style.merge(widget.text.style))
            .copyWith(
              height: lineHeight,
              letterSpacing: letterSpacing,
              wordSpacing: wordSpacing,
            );
    final focusedIdentifier = _links
        .where((link) => link.anchor.key == _focusedAnchor)
        .firstOrNull
        ?.identifier;
    InlineSpan decorate(InlineSpan span, TextStyle inheritedStyle) {
      if (span is! TextSpan) return span;
      final spanStyle = span.style?.copyWith(
        height: lineHeight,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
      );
      final effectiveStyle = inheritedStyle.merge(spanStyle);
      return TextSpan(
        text: span.text,
        children: span.children
            ?.map((child) => decorate(child, effectiveStyle))
            .toList(),
        style:
            span.semanticsIdentifier == focusedIdentifier &&
                focusedIdentifier != null
            ? effectiveStyle.copyWith(
                color: colors.accentForeground,
                backgroundColor: colors.accent,
              )
            : spanStyle,
        recognizer: span.recognizer,
        mouseCursor: span.mouseCursor,
        onEnter: span.onEnter,
        onExit: span.onExit,
        semanticsLabel: span.semanticsLabel,
        semanticsIdentifier: span.semanticsIdentifier,
        locale: span.locale,
        spellOut: span.spellOut,
      );
    }

    return _EmailLinkLayout(
      links: _links,
      scrollPositions: _scrollPositions,
      children: [
        _EmailLinkRichText(
          text: TextSpan(style: style, children: [decorate(_text, style)]),
          links: _links,
          focusedAnchor: _focusedAnchor,
          textAlign:
              widget.text.textAlign ?? defaults.textAlign ?? TextAlign.start,
          textDirection:
              widget.text.textDirection ?? Directionality.of(context),
          softWrap: widget.text.softWrap ?? defaults.softWrap,
          overflow: widget.text.overflow ?? style.overflow ?? defaults.overflow,
          textScaler:
              widget.text.textScaler ?? MediaQuery.textScalerOf(context),
          maxLines: widget.text.maxLines ?? defaults.maxLines,
          strutStyle: widget.text.strutStyle?.merge(
            StrutStyle(height: lineHeight),
          ),
          textWidthBasis: widget.text.textWidthBasis ?? defaults.textWidthBasis,
          textHeightBehavior:
              widget.text.textHeightBehavior ??
              defaults.textHeightBehavior ??
              DefaultTextHeightBehavior.maybeOf(context),
          locale: widget.text.locale,
          selectionRegistrar: SelectionContainer.maybeOf(context),
          selectionColor:
              widget.text.selectionColor ??
              DefaultSelectionStyle.of(context).selectionColor ??
              DefaultSelectionStyle.defaultColor,
        ),
        for (final link in _links)
          FocusableActionDetector(
            key: link.anchor.key,
            includeFocusSemantics: false,
            shortcuts: _EmailHtmlLink.shortcuts,
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  link.anchor.onTap();
                  return null;
                },
              ),
            },
            onFocusChange: (focused) {
              if (focused || _focusedAnchor == link.anchor.key) {
                setState(() {
                  _focusedAnchor = focused ? link.anchor.key : null;
                });
              }
            },
            child: const IgnorePointer(child: SizedBox.expand()),
          ),
      ],
    );
  }
}

class _EmailLinkRichText extends RichText {
  _EmailLinkRichText({
    required super.text,
    required this.links,
    required this.focusedAnchor,
    required super.textAlign,
    required super.textDirection,
    required super.softWrap,
    required super.overflow,
    required super.textScaler,
    required super.maxLines,
    required super.strutStyle,
    required super.textWidthBasis,
    required super.textHeightBehavior,
    required super.locale,
    required super.selectionRegistrar,
    required super.selectionColor,
  });

  final List<_EmailLinkEntry> links;
  final Key? focusedAnchor;

  @override
  _EmailRenderParagraph createRenderObject(BuildContext context) =>
      _EmailRenderParagraph(
        text,
        links: links,
        focusedAnchor: focusedAnchor,
        textAlign: textAlign,
        textDirection: textDirection!,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        strutStyle: strutStyle,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        locale: locale ?? Localizations.maybeLocaleOf(context),
        registrar: selectionRegistrar,
        selectionColor: selectionColor,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _EmailRenderParagraph renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    renderObject
      ..links = links
      ..focusedAnchor = focusedAnchor
      ..markNeedsSemanticsUpdate();
  }
}

class _EmailRenderParagraph extends RenderParagraph {
  _EmailRenderParagraph(
    super.text, {
    required this.links,
    required this.focusedAnchor,
    required super.textAlign,
    required super.textDirection,
    required super.softWrap,
    required super.overflow,
    required super.textScaler,
    required super.maxLines,
    required super.strutStyle,
    required super.textWidthBasis,
    required super.textHeightBehavior,
    required super.locale,
    required super.registrar,
    required super.selectionColor,
    required super.devicePixelRatio,
  });

  List<_EmailLinkEntry> links;
  Key? focusedAnchor;

  @override
  void assembleSemanticsNode(
    SemanticsNode node,
    SemanticsConfiguration config,
    Iterable<SemanticsNode> children,
  ) {
    super.assembleSemanticsNode(node, config, children);
    final anchors = {for (final link in links) link.identifier: link};
    final combined = <SemanticsNode>[];
    final firstByAnchor =
        <String, ({SemanticsNode node, SemanticsConfiguration config})>{};
    final paintClip = node.parentPaintClipRect;
    node.visitChildren((child) {
      final data = child.getSemanticsData();
      final link = anchors[data.identifier];
      if (link == null) {
        combined.add(child);
        return true;
      }
      final hidden =
          config.isHidden ||
          paintClip != null &&
              !child.rect.isEmpty &&
              paintClip.intersect(child.rect).isEmpty;
      final first = firstByAnchor[data.identifier];
      if (first != null) {
        first.node.rect = first.node.rect.expandToInclude(child.rect);
        first.config
          ..attributedLabel =
              first.config.attributedLabel + data.attributedLabel
          ..isHidden = first.config.isHidden && hidden;
        return true;
      }
      firstByAnchor[data.identifier] = (
        node: child,
        config: SemanticsConfiguration()
          ..identifier = data.identifier
          ..attributedLabel = data.attributedLabel
          ..isHidden = hidden
          ..textDirection = data.textDirection
          ..sortKey = child.sortKey
          ..isLink = true
          ..linkUrl = link.anchor.uri
          ..isFocused = link.anchor.key == focusedAnchor
          ..onTap = link.anchor.onTap
          ..onLongPress = link.anchor.onShowActions,
      );
      combined.add(child);
      return true;
    });
    for (final first in firstByAnchor.values) {
      first.node.updateWith(config: first.config);
    }
    node.updateWith(config: config, childrenInInversePaintOrder: combined);
  }
}

class _EmailLinkLayout extends MultiChildRenderObjectWidget {
  const _EmailLinkLayout({
    required this.links,
    required this.scrollPositions,
    required super.children,
  });

  final List<_EmailLinkEntry> links;
  final Listenable scrollPositions;

  @override
  _EmailLinkRenderLayout createRenderObject(BuildContext context) =>
      _EmailLinkRenderLayout(links, scrollPositions);

  @override
  void updateRenderObject(
    BuildContext context,
    _EmailLinkRenderLayout renderObject,
  ) {
    renderObject.scrollPositions = scrollPositions;
    if (!identical(renderObject.links, links)) {
      renderObject
        ..links = links
        ..markNeedsLayout();
    }
  }
}

class _EmailLinkParentData extends ContainerBoxParentData<RenderBox> {}

class _EmailLinkRenderLayout extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _EmailLinkRenderLayout(this.links, this._scrollPositions);

  List<_EmailLinkEntry> links;
  Listenable _scrollPositions;

  set scrollPositions(Listenable value) {
    if (identical(value, _scrollPositions)) return;
    if (attached) {
      _scrollPositions.removeListener(markNeedsSemanticsUpdate);
    }
    _scrollPositions = value;
    if (attached) {
      _scrollPositions.addListener(markNeedsSemanticsUpdate);
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scrollPositions.addListener(markNeedsSemanticsUpdate);
  }

  @override
  void detach() {
    _scrollPositions.removeListener(markNeedsSemanticsUpdate);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! ContainerBoxParentData<RenderBox>) {
      child.parentData = _EmailLinkParentData();
    }
  }

  @override
  void performLayout() {
    final paragraph = firstChild! as _EmailRenderParagraph;
    paragraph.layout(constraints, parentUsesSize: true);
    size = paragraph.size;
    var child = childAfter(paragraph);
    for (final link in links) {
      final boxes = paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: link.range.start,
              extentOffset: link.range.end,
            ),
          )
          .map((box) => box.toRect())
          .where((box) => !box.isEmpty)
          .toList();
      final bounds = boxes.isEmpty
          ? Rect.zero
          : boxes.reduce((a, b) => a.expandToInclude(b));
      child!.layout(BoxConstraints.tight(bounds.size), parentUsesSize: true);
      (child.parentData! as ContainerBoxParentData<RenderBox>).offset =
          bounds.topLeft;
      child = childAfter(child);
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      firstChild!.getDryLayout(constraints);

  @override
  double computeMinIntrinsicWidth(double height) =>
      firstChild!.getMinIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      firstChild!.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      firstChild!.getMaxIntrinsicHeight(width);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      firstChild!.getDistanceToActualBaseline(baseline);

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => firstChild!.getDryBaseline(constraints, baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      firstChild!.hitTest(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      visitor(firstChild!);
}
