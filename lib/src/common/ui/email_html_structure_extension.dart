// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_html/flutter_html.dart';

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
  Set<String> get supportedTags => {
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
      supportedTags.contains(context.elementName) &&
      (context.elementName != 'span' ||
          context.attributes.containsKey('data-axi-image-alt'));

  @override
  StyledElement prepare(
    ExtensionContext context,
    List<StyledElement> children,
  ) {
    if (_tableTags.contains(context.elementName)) {
      return super.prepare(context, children)
        ..style = Style(display: Display.block);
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
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in builtChildren.entries)
                if (entry.key.name == 'caption' && entry.value is WidgetSpan)
                  (entry.value as WidgetSpan).child,
              _EmailHtmlStructure(
                tag: 'table',
                scope: null,
                imageAlternative: null,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
          child:
              const {
                'tr',
                'tbody',
                'thead',
                'tfoot',
              }.contains(context.elementName)
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final span in builtChildren.values)
                      if (span is WidgetSpan) span.child,
                  ],
                )
              : CssBoxWidget.withInlineSpanChildren(
                  children: context.inlineSpanChildren!,
                  style: context.style!,
                ),
        ),
      );
    }
    final href = context.attributes['href'];
    final uri = href == null ? null : Uri.tryParse(href);
    if (context.elementName == 'a' && href != null && uri != null) {
      return WidgetSpan(
        child: _EmailHtmlLink(
          uri: uri,
          onTap: () => context.parser.internalOnAnchorTap?.call(
            href,
            context.attributes,
            context.element,
          ),
          child: CssBoxWidget.withInlineSpanChildren(
            children: context.inlineSpanChildren!,
            style: context.style!,
          ),
        ),
      );
    }
    final child = context.parser.buildFromExtension(
      context,
      extensionsToIgnore: {this},
    );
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

class _EmailHtmlLink extends StatelessWidget {
  const _EmailHtmlLink({
    required this.uri,
    required this.onTap,
    required this.child,
  });

  final Uri uri;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: AxiButton.link(semanticLink: uri, onPressed: onTap, child: child),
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
