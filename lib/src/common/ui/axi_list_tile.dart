// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiListTile extends StatelessWidget {
  const AxiListTile({
    super.key,
    this.leading,
    this.leadingConstraints,
    this.title,
    this.titleWidget,
    this.subtitle,
    this.subtitlePlaceholder,
    this.actions,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.menuItems,
    this.surfaceColor,
    this.surfaceShape,
    this.paintSurface = true,
    this.contentPadding,
    this.tapBounce = true,
    this.minTileHeight,
    this.horizontalTitleGap,
  }) : assert(
         title == null || titleWidget == null,
         'Provide either title or titleWidget, not both.',
       );

  final Widget? leading;
  final BoxConstraints? leadingConstraints;
  final String? title;
  final Widget? titleWidget;
  final String? subtitle;
  final String? subtitlePlaceholder;
  final List<Widget>? actions;
  final bool selected;
  final void Function()? onTap;
  final void Function()? onLongPress;
  final List<Widget>? menuItems;
  final Color? surfaceColor;
  final ShapeBorder? surfaceShape;
  final bool paintSurface;
  final EdgeInsetsGeometry? contentPadding;
  final bool tapBounce;
  final double? minTileHeight;
  final double? horizontalTitleGap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final env = EnvScope.maybeOf(context);
    final isDesktop = env?.isDesktopPlatform ?? false;
    final brightness = context.brightness;
    final selectionOverlay = colors.primary.withValues(
      alpha: brightness == Brightness.dark ? 0.12 : 0.06,
    );
    Color backgroundColor = surfaceColor ?? colors.card;
    backgroundColor = selected
        ? Color.alphaBlend(selectionOverlay, backgroundColor)
        : backgroundColor;
    final shape =
        surfaceShape ??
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
        minTileHeight ??
        (subtitle == null && subtitlePlaceholder == null
            ? sizing.listTileOneLineMinHeight
            : sizing.listTileTwoLineMinHeight);

    Widget child = ListTile(
      titleAlignment: ListTileTitleAlignment.center,
      horizontalTitleGap: horizontalTitleGap ?? context.spacing.m,
      contentPadding:
          contentPadding ??
          EdgeInsets.symmetric(horizontal: spacing.m, vertical: spacing.s),
      minTileHeight: resolvedMinTileHeight,
      selected: selected,
      selectedTileColor: Colors.transparent,
      hoverColor: selectionOverlay,
      tileColor: Colors.transparent,
      iconColor: colors.foreground,
      onTap: onTap,
      onLongPress: onLongPress,
      leading: leading == null
          ? null
          : ConstrainedBox(
              constraints:
                  leadingConstraints ??
                  BoxConstraints(
                    maxWidth: sizing.iconButtonSize,
                    maxHeight: sizing.iconButtonSize,
                  ),
              child: leading,
            ),
      title:
          titleWidget ??
          (title == null
              ? null
              : Text(
                  title!,
                  style: context.textTheme.small.copyWith(
                    color: colors.foreground,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                )),
      subtitle: subtitle == null
          ? subtitlePlaceholder == null
                ? null
                : Text(
                    subtitlePlaceholder!,
                    style: context.textTheme.muted.copyWith(
                      fontStyle: FontStyle.italic,
                      color: colors.mutedForeground,
                    ),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  )
          : Text(
              subtitle!,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.muted.copyWith(
                color: colors.mutedForeground,
              ),
            ),
      trailing: actions == null || actions!.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: actions!,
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

    if (paintSurface) {
      child = AnimatedContainer(
        duration: baseAnimationDuration,
        decoration: ShapeDecoration(color: backgroundColor, shape: shape),
        child: child,
      );
    }

    if (menuItems != null) {
      child = AxiContextMenuRegion(items: menuItems!, child: child);
    }

    if (tapBounce) {
      final enableBounce = onTap != null || (menuItems?.isNotEmpty ?? false);
      child = child.withTapBounce(enabled: enableBounce);
    }

    return child;
  }
}
