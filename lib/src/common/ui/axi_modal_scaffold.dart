// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

enum AxiModalFooterKeyboardPolicy { alwaysVisible, hideWhenKeyboardOpen }

class AxiModalSection {
  const AxiModalSection({required this.child})
    : edgeToEdge = false,
      topActions = false,
      compact = false;

  const AxiModalSection.compact({required this.child})
    : edgeToEdge = false,
      topActions = false,
      compact = true;

  const AxiModalSection.edge({required this.child})
    : edgeToEdge = true,
      topActions = false,
      compact = false;

  const AxiModalSection.topActions({required this.child})
    : edgeToEdge = false,
      topActions = true,
      compact = false;

  final Widget child;
  final bool edgeToEdge;
  final bool topActions;
  final bool compact;
}

class AxiModalHeader extends StatelessWidget {
  const AxiModalHeader({
    required this.title,
    required this.onClose,
    this.showCloseButton = true,
    this.includeBottomDivider = true,
    this.subtitle,
    this.leading,
    this.actions = const <Widget>[],
    super.key,
  });

  final Widget title;
  final bool showCloseButton;
  final bool includeBottomDivider;
  final Widget? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final Widget titleBlock = AxiSelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DefaultTextStyle.merge(
            style: context.modalHeaderTextStyle,
            child: title,
          ),
          if (subtitle != null) ...[
            SizedBox(height: context.spacing.xs),
            DefaultTextStyle.merge(
              style: context.textTheme.muted.copyWith(
                color: context.colorScheme.mutedForeground,
              ),
              child: subtitle!,
            ),
          ],
        ],
      ),
    );

    final Widget content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s + context.spacing.xs,
        vertical: context.spacing.xs,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            SizedBox(width: context.spacing.s),
          ],
          Expanded(child: titleBlock),
          if (actions.isNotEmpty) ...[
            ..._withGaps(
              gap: context.spacing.s,
              children: actions,
              buildGap: (gap) => SizedBox(width: gap),
            ),
            if (showCloseButton) SizedBox(width: context.spacing.s),
          ],
          if (showCloseButton)
            ModalCloseButton(
              onPressed: onClose == null
                  ? null
                  : () => closeSheetWithKeyboardDismiss(context, onClose!),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              backgroundColor: Colors.transparent,
              borderColor: Colors.transparent,
              color: context.colorScheme.mutedForeground,
            ),
        ],
      ),
    );
    if (!includeBottomDivider) {
      return content;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [content, const AxiModalEdgeDivider()],
    );
  }
}

class AxiDialogHeader extends AxiModalHeader {
  const AxiDialogHeader({
    required super.title,
    required super.onClose,
    super.showCloseButton,
    super.includeBottomDivider,
    super.subtitle,
    super.leading,
    super.actions,
    super.key,
  });
}

class AxiModalScaffold extends StatelessWidget {
  const AxiModalScaffold({
    required this.header,
    required this.body,
    this.footer,
    this.footerKeyboardPolicy = AxiModalFooterKeyboardPolicy.alwaysVisible,
    this.keyboardInset = 0,
    super.key,
  }) : _scrollChildren = null,
       _sections = null,
       scrollPhysics = null,
       sectionDividerBuilder = null;

  const AxiModalScaffold.scroll({
    required this.header,
    required List<Widget> children,
    this.footer,
    this.footerKeyboardPolicy = AxiModalFooterKeyboardPolicy.alwaysVisible,
    this.keyboardInset = 0,
    this.scrollPhysics,
    this.sectionDividerBuilder,
    super.key,
  }) : body = null,
       _scrollChildren = children,
       _sections = null;

  const AxiModalScaffold.sections({
    required this.header,
    required List<AxiModalSection> sections,
    this.footer,
    this.footerKeyboardPolicy = AxiModalFooterKeyboardPolicy.alwaysVisible,
    this.keyboardInset = 0,
    this.scrollPhysics,
    this.sectionDividerBuilder,
    super.key,
  }) : body = null,
       _scrollChildren = null,
       _sections = sections;

  final Widget header;
  final Widget? body;
  final List<Widget>? _scrollChildren;
  final List<AxiModalSection>? _sections;
  final ScrollPhysics? scrollPhysics;
  final Widget? footer;
  final AxiModalFooterKeyboardPolicy footerKeyboardPolicy;
  final double keyboardInset;
  final WidgetBuilder? sectionDividerBuilder;

  @override
  Widget build(BuildContext context) {
    final Widget? fixedBody = body;
    final List<Widget>? scrollChildren = _scrollChildren;
    final List<AxiModalSection>? sections = _sections;
    final Widget? fixedFooter = footer;
    final bool footerHiddenByKeyboard =
        footerKeyboardPolicy ==
            AxiModalFooterKeyboardPolicy.hideWhenKeyboardOpen &&
        keyboardInset > 0;
    if (fixedBody != null) {
      final Widget insetBody = Padding(
        padding: fixedFooter == null || footerHiddenByKeyboard
            ? EdgeInsets.only(bottom: keyboardInset)
            : EdgeInsets.zero,
        child: fixedBody,
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Flexible(fit: FlexFit.loose, child: insetBody),
          if (fixedFooter != null)
            Visibility(
              visible: !footerHiddenByKeyboard,
              maintainState: true,
              child: Padding(
                padding: EdgeInsets.only(bottom: keyboardInset),
                child: fixedFooter,
              ),
            ),
        ],
      );
    }

    return _AxiModalScrollableBody(
      header: header,
      scrollPhysics: scrollPhysics,
      footer: footer,
      footerVisible: !footerHiddenByKeyboard,
      keyboardInset: keyboardInset,
      sections: sections,
      sectionDividerBuilder: sectionDividerBuilder,
      children: scrollChildren ?? const <Widget>[],
    );
  }
}

class AxiDialogScaffold extends StatelessWidget {
  const AxiDialogScaffold({
    required this.header,
    required this.body,
    this.footer,
    super.key,
  }) : _scrollChildren = null,
       _sections = null,
       scrollPhysics = null;

  const AxiDialogScaffold.scroll({
    required this.header,
    required List<Widget> children,
    this.footer,
    this.scrollPhysics,
    super.key,
  }) : body = null,
       _scrollChildren = children,
       _sections = null;

  const AxiDialogScaffold.sections({
    required this.header,
    required List<AxiModalSection> sections,
    this.footer,
    this.scrollPhysics,
    super.key,
  }) : body = null,
       _scrollChildren = null,
       _sections = sections;

  final Widget header;
  final Widget? body;
  final List<Widget>? _scrollChildren;
  final List<AxiModalSection>? _sections;
  final ScrollPhysics? scrollPhysics;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final Widget? fixedBody = body;
    if (fixedBody != null) {
      return AxiModalScaffold(header: header, body: fixedBody, footer: footer);
    }
    final sections = _sections;
    if (sections != null) {
      return AxiModalScaffold.sections(
        header: header,
        footer: footer,
        scrollPhysics: scrollPhysics,
        sections: sections,
      );
    }
    return AxiModalScaffold.scroll(
      header: header,
      footer: footer,
      scrollPhysics: scrollPhysics,
      children: _scrollChildren ?? const <Widget>[],
    );
  }
}

class _AxiModalScrollableBody extends StatelessWidget {
  const _AxiModalScrollableBody({
    required this.header,
    required this.children,
    required this.scrollPhysics,
    required this.footer,
    required this.footerVisible,
    required this.keyboardInset,
    required this.sectionDividerBuilder,
    this.sections,
  });

  final Widget header;
  final List<Widget> children;
  final List<AxiModalSection>? sections;
  final ScrollPhysics? scrollPhysics;
  final Widget? footer;
  final bool footerVisible;
  final double keyboardInset;
  final WidgetBuilder? sectionDividerBuilder;

  @override
  Widget build(BuildContext context) {
    final List<AxiModalSection>? sections = this.sections;
    final AxiModalSection? firstSection = sections == null || sections.isEmpty
        ? null
        : sections.first;
    final AxiModalSection? lastSection = sections == null || sections.isEmpty
        ? null
        : sections.last;
    final EdgeInsets resolvedPadding = EdgeInsets.only(
      left: context.spacing.s + context.spacing.xs,
      top: firstSection?.edgeToEdge == true ? 0 : context.spacing.xs,
      right: context.spacing.s + context.spacing.xs,
      bottom: lastSection?.edgeToEdge == true ? 0 : context.spacing.s,
    );
    final EdgeInsets listPadding = EdgeInsets.only(
      top: resolvedPadding.top,
      bottom: resolvedPadding.bottom,
    );
    final EdgeInsets horizontalPadding = EdgeInsets.only(
      left: resolvedPadding.left,
      right: resolvedPadding.right,
    );
    final bodyItems = <Widget>[];
    if (sections == null) {
      for (final child in children) {
        bodyItems.add(
          AxiModalBodyItem(horizontalPadding: horizontalPadding, child: child),
        );
      }
    } else {
      for (final section in sections) {
        if (bodyItems.isNotEmpty) {
          bodyItems.add(
            sectionDividerBuilder?.call(context) ??
                const AxiModalSectionDivider(),
          );
        }
        bodyItems.add(
          AxiModalBodyItem(
            horizontalPadding: section.edgeToEdge
                ? EdgeInsets.zero
                : horizontalPadding,
            child: Padding(
              padding: _defaultSectionPadding(context, section),
              child: section.child,
            ),
          ),
        );
      }
    }
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: AxiPinnedScrollView(
        header: header,
        physics: scrollPhysics,
        footer: footer == null
            ? null
            : Visibility(
                visible: footerVisible,
                maintainState: true,
                child: footer!,
              ),
        body: Padding(
          padding: listPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: bodyItems,
          ),
        ),
      ),
    );
  }

  EdgeInsetsGeometry _defaultSectionPadding(
    BuildContext context,
    AxiModalSection section,
  ) {
    if (section.topActions) {
      return EdgeInsets.symmetric(vertical: context.spacing.s);
    }
    if (section.compact) {
      return EdgeInsets.symmetric(vertical: context.spacing.xs);
    }
    if (section.edgeToEdge) {
      return EdgeInsets.zero;
    }
    return EdgeInsets.symmetric(vertical: context.spacing.m);
  }
}

class AxiModalBodyItem extends StatelessWidget {
  const AxiModalBodyItem({
    super.key,
    required this.child,
    required this.horizontalPadding,
  });

  final Widget child;
  final EdgeInsets horizontalPadding;

  @override
  Widget build(BuildContext context) {
    if (child is AxiModalSectionDivider || horizontalPadding.horizontal == 0) {
      return child;
    }
    return Padding(padding: horizontalPadding, child: child);
  }
}

class AxiModalSectionDivider extends StatelessWidget {
  const AxiModalSectionDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const AxiModalEdgeDivider();
  }
}

class AxiModalActions extends StatelessWidget {
  const AxiModalActions({
    required this.children,
    this.primaryAction,
    this.gap,
    this.includeTopDivider = true,
    super.key,
  });

  final List<Widget> children;
  final Widget? primaryAction;
  final double? gap;
  final bool includeTopDivider;

  @override
  Widget build(BuildContext context) {
    final actionLayout = _AxiModalActionsLayout(
      gap: gap ?? context.spacing.s,
      children: children,
    );
    final Widget content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s + context.spacing.xs,
        vertical: context.spacing.s,
      ),
      child: switch (primaryAction) {
        null => actionLayout,
        final action => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: context.spacing.s,
          children: [action, if (children.isNotEmpty) actionLayout],
        ),
      },
    );
    if (!includeTopDivider) {
      return content;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [const AxiModalEdgeDivider(), content],
    );
  }
}

class AxiDialogActions extends AxiModalActions {
  const AxiDialogActions({
    required super.children,
    super.primaryAction,
    super.gap,
    super.includeTopDivider,
    super.key,
  });
}

class AxiModalEdgeDivider extends StatelessWidget {
  const AxiModalEdgeDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: context.borderSide.width,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.borderSide.color),
      ),
    );
  }
}

class _AxiModalActionsLayout extends StatelessWidget {
  const _AxiModalActionsLayout({required this.children, required this.gap});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final separator = children.indexWhere((child) => child is Spacer);
    if (separator > 0 &&
        separator < children.length - 1 &&
        separator == children.lastIndexWhere((child) => child is Spacer)) {
      return AxiSeparatedActions(
        leading: children.sublist(0, separator),
        trailing: children.sublist(separator + 1),
        gap: gap,
      );
    }
    final bool usesFlex = children.any(
      (widget) => widget is Expanded || widget is Flexible || widget is Spacer,
    );
    if (usesFlex) {
      return Row(
        mainAxisSize: MainAxisSize.max,
        children: _withGaps(
          gap: gap,
          children: children,
          buildGap: (gap) => SizedBox(width: gap),
        ),
      );
    }
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: gap,
      runSpacing: context.spacing.s,
      children: children,
    );
  }
}

class AxiSeparatedActions extends StatelessWidget {
  const AxiSeparatedActions({
    super.key,
    required this.leading,
    required this.trailing,
    this.gap,
  });

  final List<Widget> leading;
  final List<Widget> trailing;
  final double? gap;

  @override
  Widget build(BuildContext context) => context.designMode.isRefined
      ? OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          spacing: context.spacing.m,
          overflowSpacing: context.spacing.s,
          children: [
            if (leading.isNotEmpty)
              _AxiActionGroup(gap: gap, children: leading),
            if (trailing.isNotEmpty)
              _AxiActionGroup(gap: gap, children: trailing),
          ],
        )
      : Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              flex: leading.length,
              child: _AxiActionGroup(gap: gap, children: leading),
            ),
            SizedBox(width: context.spacing.m),
            Flexible(
              flex: trailing.length,
              child: _AxiActionGroup(gap: gap, children: trailing),
            ),
          ],
        );
}

class _AxiActionGroup extends StatelessWidget {
  const _AxiActionGroup({required this.children, this.gap});

  final List<Widget> children;
  final double? gap;

  @override
  Widget build(BuildContext context) => context.designMode.isRefined
      ? Wrap(
          alignment: WrapAlignment.end,
          spacing: gap ?? context.spacing.s,
          runSpacing: context.spacing.s,
          children: children,
        )
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0) SizedBox(width: gap ?? context.spacing.s),
              children[index] is Flexible
                  ? children[index]
                  : Flexible(child: children[index]),
            ],
          ],
        );
}

List<Widget> _withGaps({
  required List<Widget> children,
  required double gap,
  required Widget Function(double gap) buildGap,
}) {
  if (children.length <= 1) {
    return children;
  }
  final spaced = <Widget>[];
  for (final Widget child in children) {
    if (spaced.isNotEmpty) {
      spaced.add(buildGap(gap));
    }
    spaced.add(child);
  }
  return spaced;
}
