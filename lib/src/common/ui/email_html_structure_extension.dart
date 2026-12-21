// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_context_menu_region.dart';
import 'package:axichat/src/common/ui/axi_link.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';

part 'package:axichat/src/common/ui/email_html_link_paragraph.dart';

class EmailHtmlStructureExtension extends HtmlExtension {
  const EmailHtmlStructureExtension();

  static const _tableTags = {
    'table',
    'caption',
    'thead',
    'tbody',
    'tfoot',
    'tr',
    'th',
    'td',
  };

  @override
  Set<String> get supportedTags => const {
    ..._tableTags,
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'ol',
    'ul',
    'li',
    'a',
    'span',
  };

  @override
  bool matches(ExtensionContext context) =>
      context.currentStep == CurrentStep.building ||
      supportedTags.contains(context.elementName) &&
          (context.elementName != 'span' ||
              context.attributes.containsKey('data-axi-image-alt'));

  @override
  StyledElement prepare(
    ExtensionContext context,
    List<StyledElement> children,
  ) {
    if (_tableTags.contains(context.elementName)) {
      return super.prepare(context, children)..style = Style(display: .block);
    }
    return context.parser.prepareFromExtension(
      context,
      children,
      extensionsToIgnore: {this},
    );
  }

  @override
  InlineSpan build(ExtensionContext context) {
    if (context.elementName == 'ol' || context.elementName == 'ul') {
      return WidgetSpan(
        child: _EmailHtmlStructure(
          tag: context.elementName,
          scope: null,
          imageAlternative: null,
          child: CssBoxWidget(
            style: context.style!,
            shrinkWrap: context.parser.shrinkWrap,
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              children: [
                for (final span in context.builtChildrenMap!.values)
                  if (span is WidgetSpan) span.child else Text.rich(span),
              ],
            ),
          ),
        ),
      );
    }
    if (_tableTags.contains(context.elementName)) {
      final builtChildren = context.builtChildrenMap!;
      if (const {'tbody', 'thead', 'tfoot'}.contains(context.elementName)) {
        return WidgetSpan(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              for (final span in builtChildren.values)
                if (span is WidgetSpan) span.child,
            ],
          ),
        );
      }
      if (context.elementName == 'table') {
        return WidgetSpan(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              for (final entry in builtChildren.entries)
                if (entry.key.name == 'caption' && entry.value is WidgetSpan)
                  (entry.value as WidgetSpan).child,
              _EmailHtmlStructure(
                tag: 'table',
                scope: null,
                imageAlternative: null,
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [
                    for (final entry in builtChildren.entries)
                      if (entry.key.name != 'caption' &&
                          entry.value is WidgetSpan)
                        (entry.value as WidgetSpan).child,
                  ],
                ),
              ),
            ],
          ),
        );
      }
      return WidgetSpan(
        child: _EmailHtmlStructure(
          tag: context.elementName,
          scope: context.attributes['scope'],
          imageAlternative: null,
          child: context.elementName == 'tr'
              ? Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .stretch,
                  children: [
                    for (final span in builtChildren.values)
                      if (span is WidgetSpan) span.child,
                  ],
                )
              : _EmailHtmlParagraphBox(
                  box: CssBoxWidget.withInlineSpanChildren(
                    children: context.inlineSpanChildren!,
                    style: context.style!,
                  ),
                ),
        ),
      );
    }
    final href = context.attributes['href'];
    final uri = href == null ? null : Uri.tryParse(href);
    if (context.elementName == 'a' && href != null && uri != null) {
      final children = context.inlineSpanChildren!;
      final anchor = _EmailHtmlAnchor(
        key: ObjectKey(context.node),
        uri: uri,
        onShowActions: () =>
            openAxiLink(context.buildContext!, link: href, forceDialog: true),
        onTap: () => context.parser.internalOnAnchorTap?.call(
          href,
          context.attributes,
          context.element,
        ),
      );
      if (children.every(_EmailHtmlAnchorSpan.containsOnlyText)) {
        if (children.every((span) => span.toPlainText().trim().isEmpty)) {
          return TextSpan(
            style: context.style!.generateTextStyle(),
            children: children,
          );
        }
        return _EmailHtmlAnchorSpan(
          anchor: anchor,
          style: context.style!.generateTextStyle(),
          children: children,
        );
      }
      return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: _EmailHtmlLink(
          anchor: anchor,
          child: CssBoxWidget.withInlineSpanChildren(
            children: children,
            style: context.style!,
            shrinkWrap: true,
          ),
        ),
      );
    }
    if (context.elementName == 'details') {
      final children = context.builtChildrenMap!;
      final first = children.entries.firstOrNull;
      final summary = first?.key.name == 'summary' ? first!.value : null;
      return WidgetSpan(
        child: ExpansionTile(
          key: AnchorKey.of(context.parser.key, context.styledElement!),
          expandedAlignment: Alignment.centerLeft,
          title: summary == null
              ? Text(context.buildContext!.l10n.chatActionDetails)
              : _EmailHtmlParagraphBox(
                  box: CssBoxWidget.withInlineSpanChildren(
                    children: [summary],
                    style: context.style!,
                  ),
                ),
          children: [
            _EmailHtmlParagraphBox(
              box: CssBoxWidget.withInlineSpanChildren(
                children: summary == null
                    ? children.values.toList()
                    : children.values.skip(1).toList(),
                style: context.style!,
              ),
            ),
          ],
        ),
      );
    }
    var child = context.parser.buildFromExtension(
      context,
      extensionsToIgnore: {this},
    );
    if (child is WidgetSpan) {
      final content = child.child;
      Widget? paragraph;
      if (content is CssBoxWidget) {
        paragraph = _EmailHtmlParagraphBox(box: content);
      } else if (content is Transform && content.child is CssBoxWidget) {
        paragraph = Transform(
          key: content.key,
          transform: content.transform,
          origin: content.origin,
          alignment: content.alignment,
          transformHitTests: content.transformHitTests,
          filterQuality: content.filterQuality,
          child: _EmailHtmlParagraphBox(box: content.child! as CssBoxWidget),
        );
      }
      if (paragraph != null) {
        child = WidgetSpan(
          alignment: child.alignment,
          baseline: child.baseline,
          style: child.style,
          child: paragraph,
        );
      }
    }
    if (!supportedTags.contains(context.elementName) ||
        context.elementName == 'a' ||
        context.elementName == 'span' &&
            !context.attributes.containsKey('data-axi-image-alt')) {
      return child;
    }
    return WidgetSpan(
      child: _EmailHtmlStructure(
        tag:
            context.elementName == 'li' &&
                !const {'ol', 'ul'}.contains(context.element?.parent?.localName)
            ? 'div'
            : context.elementName,
        scope: context.attributes['scope'],
        imageAlternative: context.attributes['data-axi-image-alt'],
        child: child is WidgetSpan ? child.child : Text.rich(child),
      ),
    );
  }
}

class _EmailHtmlLink extends StatefulWidget {
  const _EmailHtmlLink({required this.anchor, required this.child});

  final _EmailHtmlAnchor anchor;
  final Widget child;

  static const shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
        ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false):
        ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space, includeRepeats: false):
        ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.enter): DoNothingIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): DoNothingIntent(),
    SingleActivator(LogicalKeyboardKey.space): DoNothingIntent(),
  };

  @override
  State<_EmailHtmlLink> createState() => _EmailHtmlLinkState();
}

class _EmailHtmlLinkState extends State<_EmailHtmlLink> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    link: true,
    linkUrl: widget.anchor.uri,
    focusable: true,
    focused: _focused,
    onTap: widget.anchor.onTap,
    onLongPress: widget.anchor.onShowActions,
    child: FocusableActionDetector(
      includeFocusSemantics: false,
      shortcuts: _EmailHtmlLink.shortcuts,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.anchor.onTap();
            return null;
          },
        ),
      },
      onFocusChange: (focused) => setState(() => _focused = focused),
      mouseCursor: SystemMouseCursors.click,
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: widget.anchor.onTap,
        onLongPress: widget.anchor.onShowActions,
        onSecondaryTap: widget.anchor.onShowActions,
        child: Listener(
          onPointerDown: (event) =>
              AxiContextMenuRegion.claimSecondaryTap(context, event),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: _focused
                  ? Border.fromBorderSide(context.borderSide)
                  : null,
            ),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

class _EmailHtmlStructure extends StatelessWidget {
  const _EmailHtmlStructure({
    required this.tag,
    required this.scope,
    required this.imageAlternative,
    required this.child,
  });

  final String tag;
  final String? scope;
  final String? imageAlternative;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final heading = switch (tag) {
      'h1' => 1,
      'h2' => 2,
      'h3' => 3,
      'h4' => 4,
      'h5' => 5,
      'h6' => 6,
      _ => null,
    };
    final role = switch (tag) {
      'table' => SemanticsRole.table,
      'tr' => SemanticsRole.row,
      'th' when scope != 'row' && scope != 'rowgroup' =>
        SemanticsRole.columnHeader,
      'th' || 'td' => SemanticsRole.cell,
      'ol' || 'ul' => SemanticsRole.list,
      'li' => SemanticsRole.listItem,
      _ => null,
    };
    return Semantics(
      container: heading != null || role != null || imageAlternative != null,
      explicitChildNodes:
          role == SemanticsRole.table ||
          role == SemanticsRole.row ||
          role == SemanticsRole.list ||
          role == SemanticsRole.listItem,
      headingLevel: heading,
      role: role,
      image: imageAlternative != null,
      hint: tag == 'th' && (scope == 'row' || scope == 'rowgroup')
          ? context.l10n.emailHtmlRowHeader
          : null,
      child: child,
    );
  }
}
