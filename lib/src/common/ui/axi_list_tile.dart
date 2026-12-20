// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiListSummary extends StatelessWidget {
  const AxiListSummary({
    super.key,
    required this.title,
    this.subtitle,
    this.metadata,
    this.stackedSpacing,
    this.actions,
    this.titleWidth,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? metadata;
  final double? stackedSpacing;
  final Widget? actions;
  final double? titleWidth;

  @override
  Widget build(BuildContext context) {
    final details = <Widget>[?subtitle, ?metadata];
    if (details.isEmpty && actions == null) return title;
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final stacked = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: stackedSpacing ?? 0,
      children: [title, ...details],
    );
    if (desktop && actions == null) return stacked;
    final sizing = context.sizing;
    final scaler = MediaQuery.textScalerOf(context);
    final spacing = context.spacing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnWidth = scaler.scale(
          titleWidth ?? sizing.desktopPrimaryPaneMinWidth,
        );
        final previewWidth = scaler.scale(sizing.desktopSecondaryPaneMinWidth);
        final actionWidth = scaler.scale(sizing.desktopPrimaryPaneMinWidth);
        final separateActions =
            constraints.hasBoundedWidth &&
            actions != null &&
            constraints.maxWidth >= columnWidth + spacing.m + actionWidth;
        final contentWidth = separateActions
            ? constraints.maxWidth - spacing.m - actionWidth
            : constraints.maxWidth;
        final content =
            !desktop &&
                constraints.hasBoundedWidth &&
                contentWidth >= columnWidth + spacing.m + previewWidth
            ? Row(
                spacing: spacing.m,
                children: [
                  SizedBox(width: columnWidth, child: title),
                  if (details.isNotEmpty)
                    Expanded(
                      child: details.length == 1
                          ? details.single
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: details,
                            ),
                    ),
                ],
              )
            : stacked;
        if (actions == null) return content;
        if (!separateActions) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [content, actions!],
          );
        }
        return Row(
          spacing: spacing.m,
          children: [
            Expanded(child: content),
            ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: desktop ? 0 : actionWidth,
                maxWidth: actionWidth,
              ),
              child: actions,
            ),
          ],
        );
      },
    );
  }
}

class AxiListTile extends StatefulWidget {
  const AxiListTile({
    super.key,
    this.leading,
    this.leadingConstraints,
    this.titleAlignment = ListTileTitleAlignment.center,
    this.title,
    this.titleWidget,
    this.subtitle,
    this.subtitleSpan,
    this.subtitleWidget,
    this.subtitlePlaceholder,
    this.actions,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.menuItems,
    this.surfaceColor,
    this.surfaceShape,
    this.paintSurface = true,
    this.showFocusIndicator = true,
    this.contentPadding,
    this.tapBounce = true,
    this.minTileHeight,
    this.minVerticalPadding,
    this.horizontalTitleGap,
    this.focusNode,
    this.autofocus = false,
    this.skipTraversal = false,
    this.busy = false,
    this.onFocusChange,
    this.onHoverChange,
    this.onPressedChange,
  }) : assert(
         title == null || titleWidget == null,
         'Provide either title or titleWidget, not both.',
       ),
       assert(
         subtitle == null || subtitleSpan == null,
         'Provide either subtitle or subtitleSpan, not both.',
       ),
       assert(
         subtitleWidget == null || (subtitle == null && subtitleSpan == null),
         'Provide either subtitleWidget or subtitle text, not both.',
       );

  final Widget? leading;
  final BoxConstraints? leadingConstraints;
  final ListTileTitleAlignment titleAlignment;
  final String? title;
  final Widget? titleWidget;
  final String? subtitle;
  final InlineSpan? subtitleSpan;
  final Widget? subtitleWidget;
  final String? subtitlePlaceholder;
  final List<Widget>? actions;
  final bool selected;
  final void Function()? onTap;
  final void Function()? onLongPress;
  final List<Widget>? menuItems;
  final Color? surfaceColor;
  final ShapeBorder? surfaceShape;
  final bool paintSurface;

  final bool showFocusIndicator;
  final EdgeInsetsGeometry? contentPadding;
  final bool tapBounce;
  final double? minTileHeight;
  final double? minVerticalPadding;
  final double? horizontalTitleGap;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool skipTraversal;
  final bool busy;
  final ValueChanged<bool>? onFocusChange;
  final ValueChanged<bool>? onHoverChange;
  final ValueChanged<bool>? onPressedChange;

  @override
  State<AxiListTile> createState() => _AxiListTileState();
}

class _AxiListTileState extends State<AxiListTile> {
  final GlobalKey _interactionKey = GlobalKey();
  bool _focused = false;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_highlightModeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlightModeChanged);
    super.dispose();
  }

  void _highlightModeChanged(FocusHighlightMode mode) {
    if (_focused) setState(() {});
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
    widget.onPressedChange?.call(value);
  }

  void _setFocused(bool value) {
    setState(() => _focused = value);
    widget.onFocusChange?.call(value);
  }

  bool get _interactive =>
      widget.onTap != null || widget.onLongPress != null || widget.busy;

  bool get _enabled =>
      !widget.busy && (widget.onTap != null || widget.onLongPress != null);

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final env = EnvScope.maybeOf(context);
    final isDesktop = env?.isDesktopPlatform ?? false;
    final brightness = context.brightness;
    final selectionOverlay = colors.primary.withValues(
      alpha: brightness == Brightness.dark
          ? context.motion.tapHoverAlpha
          : context.motion.tapSplashAlpha,
    );
    Color backgroundColor = widget.surfaceColor ?? colors.card;
    backgroundColor = widget.selected
        ? Color.alphaBlend(selectionOverlay, backgroundColor)
        : backgroundColor;
    final shape =
        widget.surfaceShape ??
        ShadRoundedSuperellipseBorder(
          radius: BorderRadius.circular(context.radii.squircle),
          side: ShadBorderSide(
            color: context.borderSide.color,
            width: context.borderSide.width,
          ),
        ).toBorder(
          textDirection: Directionality.of(context),
          defaultRadius: BorderRadius.circular(context.radii.squircle),
        );
    final resolvedMinTileHeight =
        widget.minTileHeight ??
        (widget.subtitle == null &&
                widget.subtitleSpan == null &&
                widget.subtitleWidget == null &&
                widget.subtitlePlaceholder == null
            ? sizing.listTileOneLineMinHeight
            : sizing.listTileTwoLineMinHeight);

    Widget child = ListTile(
      titleAlignment: widget.titleAlignment,
      horizontalTitleGap: widget.horizontalTitleGap ?? context.spacing.m,
      contentPadding:
          widget.contentPadding ??
          EdgeInsets.symmetric(horizontal: spacing.m, vertical: spacing.s),
      minTileHeight: resolvedMinTileHeight,
      minVerticalPadding: widget.minVerticalPadding,
      selected: widget.selected,
      selectedTileColor: Colors.transparent,
      hoverColor: selectionOverlay,
      tileColor: Colors.transparent,
      iconColor: colors.foreground,
      enabled: !_interactive || _enabled,
      mouseCursor: _interactive
          ? (_enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden)
          : MouseCursor.defer,
      leading: widget.leading == null
          ? null
          : ConstrainedBox(
              constraints:
                  widget.leadingConstraints ??
                  BoxConstraints(
                    maxWidth: sizing.iconButtonSize,
                    maxHeight: sizing.iconButtonSize,
                  ),
              child: context.actionIconSlot(widget.leading!),
            ),
      title:
          widget.titleWidget ??
          (widget.title == null
              ? null
              : AxiSelectionArea(
                  child: Text(
                    widget.title!,
                    style: context.textTheme.fieldLabel,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                )),
      subtitle:
          widget.subtitleWidget ??
          (widget.subtitle == null && widget.subtitleSpan == null
              ? widget.subtitlePlaceholder == null
                    ? null
                    : Text(
                        widget.subtitlePlaceholder!,
                        style: context.textTheme.muted.copyWith(
                          fontStyle: FontStyle.italic,
                          color: colors.mutedForeground,
                        ),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      )
              : AxiSelectionArea(
                  child: Text.rich(
                    widget.subtitleSpan ?? TextSpan(text: widget.subtitle),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.supporting,
                  ),
                )),
      trailing: widget.actions == null || widget.actions!.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: widget.actions!,
            ),
    );
    if (isDesktop) {
      child = Theme(
        data: context.materialTheme.copyWith(
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          hoverColor: selectionOverlay,
        ),
        child: child,
      );
    }
    child = Material(type: MaterialType.transparency, child: child);

    if (widget.paintSurface || (isDesktop && _interactive)) {
      final fill = widget.paintSurface ? backgroundColor : Colors.transparent;
      child = AnimatedContainer(
        duration: baseAnimationDuration,
        decoration: ShapeDecoration(
          color: _enabled && (_pressed || _hovered)
              ? Color.alphaBlend(
                  colors.primary.withValues(
                    alpha: _pressed
                        ? context.motion.tapSplashAlpha
                        : context.motion.tapHoverAlpha,
                  ),
                  fill,
                )
              : fill,
          shape: widget.paintSurface
              ? shape
              : RoundedSuperellipseBorder(borderRadius: context.radius),
        ),
        child: child,
      );
    }

    if (widget.showFocusIndicator) {
      final tile = child;
      child = Builder(
        builder: (context) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: RoundedSuperellipseBorder(
              borderRadius: context.radius,
              side:
                  _focused &&
                      Focus.maybeOf(context)?.hasPrimaryFocus == true &&
                      FocusManager.instance.highlightMode ==
                          FocusHighlightMode.traditional
                  ? context.borderSide.copyWith(color: colors.ring)
                  : BorderSide.none,
            ),
          ),
          child: tile,
        ),
      );
    }

    if (_interactive) {
      child = Listener(
        onPointerCancel: (_) => _setPressed(false),
        child: ShadGestureDetector(
          supportedDevices: _enabled ? null : const {},
          cursor: _enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          hoverStrategies: ShadTheme.of(context).hoverStrategies,
          onHoverChange: (value) {
            setState(() => _hovered = value);
            widget.onHoverChange?.call(value);
          },
          onTapDown: _enabled ? (_) => _setPressed(true) : null,
          onTapUp: _enabled ? (_) => _setPressed(false) : null,
          onTapCancel: _enabled ? () => _setPressed(false) : null,
          onLongPressStart: _enabled && widget.onLongPress != null
              ? (_) => _setPressed(true)
              : null,
          onLongPressEnd: _enabled && widget.onLongPress != null
              ? (_) => _setPressed(false)
              : null,
          onTap: _enabled ? widget.onTap : null,
          onLongPress: _enabled ? widget.onLongPress : null,
          child: child,
        ),
      );
    }

    if (widget.tapBounce) {
      final enableBounce =
          widget.onTap != null || (widget.menuItems?.isNotEmpty ?? false);
      child = child.withTapBounce(enabled: enableBounce);
    }

    if (_interactive) {
      child = AxiButtonInteraction(
        key: _interactionKey,
        enabled: _enabled,
        busy: widget.busy,
        onPressed: widget.onTap,
        onLongPress: widget.onLongPress,
        secondaryShortcuts: false,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        skipTraversal: widget.skipTraversal,
        selected: widget.selected,
        onFocusChange: _setFocused,
        child: child,
      );
    } else if (widget.focusNode case final focusNode?) {
      child = Focus(
        focusNode: focusNode,
        autofocus: widget.autofocus,
        skipTraversal: widget.skipTraversal,
        onFocusChange: _setFocused,
        child: child,
      );
    }
    if (widget.menuItems != null) {
      child = AxiContextMenuRegion(items: widget.menuItems!, child: child);
    }
    if (_interactive ||
        widget.focusNode != null ||
        widget.menuItems?.isNotEmpty == true) {
      child = SelectionContainer.disabled(child: child);
    }
    return child;
  }
}
