// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/app_theme.dart';
import 'package:axichat/src/common/ui/axi_action_icons.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_haptics.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/common/ui/squircle_border.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum AxiIconButtonVariant {
  primary,
  secondary,
  outline,
  frosted,
  ghost,
  destructive;

  static AxiIconButtonVariant toolbar(BuildContext context) =>
      EnvScope.maybeOf(context)?.isDesktopPlatform == true ? ghost : outline;
}

class AxiIconButton extends StatefulWidget {
  const AxiIconButton({
    super.key,
    required this.iconData,
    required this.semanticLabel,
    this.icon,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.pressedColor,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.borderColor,
    this.iconSize,
    this.buttonSize,
    this.tapTargetSize,
    this.cornerRadius,
    this.borderWidth,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.selected,
  }) : variant = AxiIconButtonVariant.primary,
       resolvedBorderWidth = borderWidth;

  const AxiIconButton.raw({
    super.key,
    required this.variant,
    required this.iconData,
    required this.semanticLabel,
    this.icon,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.pressedColor,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.borderColor,
    this.iconSize,
    this.buttonSize,
    this.tapTargetSize,
    this.cornerRadius,
    this.borderWidth,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.selected,
  }) : resolvedBorderWidth = borderWidth;

  const AxiIconButton.ghost({
    super.key,
    required this.iconData,
    required this.semanticLabel,
    this.icon,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.pressedColor,
    this.iconSize,
    this.buttonSize,
    this.tapTargetSize,
    this.cornerRadius,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.borderColor,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.selected,
  }) : variant = AxiIconButtonVariant.ghost,
       borderWidth = null,
       resolvedBorderWidth = 0;

  const AxiIconButton.outline({
    super.key,
    required this.iconData,
    required this.semanticLabel,
    this.icon,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.pressedColor,
    this.iconSize,
    this.buttonSize,
    this.tapTargetSize,
    this.cornerRadius,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.selected,
  }) : variant = AxiIconButtonVariant.outline,
       backgroundColor = null,
       borderColor = null,
       borderWidth = null,
       resolvedBorderWidth = null;

  const AxiIconButton.secondary({
    super.key,
    required this.iconData,
    required this.semanticLabel,
    this.icon,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.pressedColor,
    this.iconSize,
    this.buttonSize,
    this.tapTargetSize,
    this.cornerRadius,
    this.borderWidth,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.borderColor,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.selected,
  }) : variant = AxiIconButtonVariant.secondary,
       resolvedBorderWidth = borderWidth;

  const AxiIconButton.destructive({
    super.key,
    required this.iconData,
    required this.semanticLabel,
    this.icon,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.pressedColor,
    this.iconSize,
    this.buttonSize,
    this.tapTargetSize,
    this.cornerRadius,
    this.borderWidth,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.borderColor,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.selected,
  }) : variant = AxiIconButtonVariant.destructive,
       resolvedBorderWidth = borderWidth;

  final AxiIconButtonVariant variant;
  final IconData iconData;
  final Widget? icon;
  final void Function()? onPressed;
  final VoidCallback? onLongPress;
  final String? disabledReason;
  final String? tooltip;
  final String semanticLabel;
  final Color? color;
  final Color? hoverColor;
  final Color? pressedColor;
  final Color? backgroundColor;
  final Color? hoverBackgroundColor;
  final Color? pressedBackgroundColor;
  final Color? borderColor;
  final double? iconSize;
  final double? buttonSize;
  final double? tapTargetSize;
  final double? cornerRadius;
  final double? borderWidth;
  final bool loading;

  final bool busy;
  final bool autofocus;
  final bool skipTraversal;
  final FocusNode? focusNode;
  final bool? selected;
  final double? resolvedBorderWidth;

  static double desktopCutoutRadius(
    BuildContext context, {
    required double gap,
  }) {
    final radius = _defaultCornerRadius(
      context,
      desktop: true,
      buttonSize: context.sizing.compactControlSize,
    );
    return (radius + gap) / MediaQuery.textScalerOf(context).scale(1);
  }

  static double _defaultCornerRadius(
    BuildContext context, {
    required bool desktop,
    required double buttonSize,
  }) => desktop && buttonSize <= context.sizing.buttonHeightSm
      ? context.radii.buttonSm
      : context.radii.button;

  @override
  State<AxiIconButton> createState() => _AxiIconButtonState();
}

class _AxiIconButtonState extends State<AxiIconButton> {
  final _gestures = AxiButtonGestureController();

  @override
  void dispose() {
    _gestures.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _gestures,
      builder: (context, states, _) {
        final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
        final quiet = desktop && widget.variant == AxiIconButtonVariant.ghost;
        final fallbackForeground = widget.selected == true
            ? context.colorScheme.primary
            : switch (widget.variant) {
                AxiIconButtonVariant.destructive =>
                  context.colorScheme.destructive,
                _ => context.colorScheme.foreground,
              };
        final baseForeground = widget.color ?? fallbackForeground;
        final baseBorder =
            widget.borderColor ??
            (widget.variant == AxiIconButtonVariant.ghost
                ? Colors.transparent
                : context.borderSide.color);
        final variantBackground = switch (widget.variant) {
          AxiIconButtonVariant.frosted => context.colorScheme.card.withValues(
            alpha: AppTheme.frostedControlOpacity,
          ),
          AxiIconButtonVariant.outline => Colors.transparent,
          AxiIconButtonVariant.ghost => Colors.transparent,
          _ => context.colorScheme.card,
        };
        final baseBackground = widget.backgroundColor ?? variantBackground;
        final hoverTint = context.colorScheme.primary.withValues(
          alpha: context.motion.tapHoverAlpha,
        );
        final enabled =
            (widget.onPressed != null || widget.onLongPress != null) &&
            !widget.loading &&
            !widget.busy;
        final VoidCallback? onTap = enabled
            ? withSelectionHaptic(widget.onPressed)
            : null;
        final onLongPress = enabled
            ? _gestures.longPressAction(widget.onLongPress)
            : null;
        final hovered = enabled && states.contains(WidgetState.hovered);
        final focused =
            states.contains(WidgetState.focused) && context.showKeyboardFocus;
        final pressed = enabled && states.contains(WidgetState.pressed);
        final emphasized = hovered || focused;
        final iconSize = widget.iconSize ?? context.sizing.iconButtonIconSize;
        final resolvedButtonSize =
            widget.buttonSize ?? context.sizing.iconButtonSize;
        final tapTargetSize = math.max(
          resolvedButtonSize,
          widget.tapTargetSize ?? context.sizing.iconButtonTapTarget,
        );
        final BorderSide restingBorder;
        final frosted = widget.variant == AxiIconButtonVariant.frosted;
        if (widget.variant == AxiIconButtonVariant.outline || frosted) {
          restingBorder = context.borderSide.copyWith(
            color: baseBorder,
            width: widget.resolvedBorderWidth,
          );
        } else if (widget.borderColor != null || widget.borderWidth != null) {
          restingBorder = BorderSide(
            color: baseBorder,
            width: widget.resolvedBorderWidth ?? 0,
          );
        } else {
          restingBorder = BorderSide.none;
        }
        final buttonSize = desktop
            ? math.min(resolvedButtonSize, context.sizing.compactControlSize)
            : resolvedButtonSize;
        final Color resolvedForeground;
        if (pressed) {
          resolvedForeground =
              widget.pressedColor ?? widget.hoverColor ?? baseForeground;
        } else if (emphasized) {
          resolvedForeground = widget.hoverColor ?? baseForeground;
        } else if (quiet && widget.selected != true) {
          resolvedForeground =
              widget.color ?? context.colorScheme.mutedForeground;
        } else {
          resolvedForeground = baseForeground;
        }
        final iconWidget = widget.loading
            ? AxiProgressIndicator(
                color: resolvedForeground,
                iconSize: switch (widget.icon) {
                  Icon(:final size) => size ?? iconSize,
                  _ => iconSize,
                },
              )
            : (widget.icon == null
                  ? Icon(
                      context.actionIcon(widget.iconData),
                      size: iconSize,
                      color: resolvedForeground,
                    )
                  : IconTheme.merge(
                      data: IconThemeData(
                        size: iconSize,
                        color: quiet ? resolvedForeground : null,
                      ),
                      child: context.actionIconSlot(widget.icon!),
                    ));
        var background = baseBackground;
        if (emphasized || (quiet && widget.selected == true)) {
          background =
              widget.hoverBackgroundColor ??
              Color.alphaBlend(hoverTint, baseBackground);
        }
        if (pressed) {
          background =
              widget.pressedBackgroundColor ??
              Color.alphaBlend(
                context.colorScheme.primary.withValues(
                  alpha: context.motion.tapSplashAlpha,
                ),
                background,
              );
        }

        final paintShape = SquircleBorder(
          borderRadius: BorderRadius.circular(
            widget.cornerRadius ??
                AxiIconButton._defaultCornerRadius(
                  context,
                  desktop: desktop,
                  buttonSize: buttonSize,
                ),
          ),
          side: focused
              ? context.borderSide.copyWith(
                  color: AppTheme.focusIndicatorColor(
                    preferred: resolvedForeground,
                    fill: background,
                    surfaces: context.colorScheme,
                  ),
                )
              : restingBorder,
        );
        Widget face = SizedBox.square(
          dimension: buttonSize,
          child: Center(child: iconWidget),
        );
        if (frosted) {
          final sigma = context.spacing.s;
          face = BackdropFilter(
            filterConfig: ImageFilterConfig.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              bounded: true,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppTheme.frostedControlGradient(
                  background,
                  context.colorScheme,
                ),
              ),
              child: face,
            ),
          );
        }
        Widget tappable = SizedBox(
          width: tapTargetSize,
          height: tapTargetSize,
          child: ShadGestureDetector(
            supportedDevices: enabled ? null : const {},
            excludeFromSemantics: true,
            cursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.forbidden,
            behavior: HitTestBehavior.opaque,
            hoverStrategies: ShadTheme.of(context).hoverStrategies,
            onHoverChange: _gestures.hoverChanged,
            onTap: onTap,
            onLongPress: onLongPress,
            onTapDown: enabled ? _gestures.tapDown : null,
            onTapUp: enabled ? _gestures.tapUp : null,
            onTapCancel: enabled ? _gestures.tapCancel : null,
            onLongPressStart: enabled
                ? (_) => _gestures.setLongPress(true)
                : null,
            onLongPressEnd: enabled
                ? (_) => _gestures.setLongPress(false)
                : null,
            child: Center(
              child: Material(
                color: frosted ? Colors.transparent : background,
                shape: paintShape,
                clipBehavior: Clip.antiAlias,
                child: face,
              ),
            ),
          ),
        );

        final compactSizeThreshold = context.sizing.iconButtonSize;
        final pressDuration = Duration(
          milliseconds:
              (baseAnimationDuration.inMilliseconds *
                      context.motion.iconButtonPressDurationFactor)
                  .round(),
        );
        final releaseDuration = Duration(
          milliseconds:
              (baseAnimationDuration.inMilliseconds *
                      context.motion.iconButtonReleaseDurationFactor)
                  .round(),
        );
        tappable = AxiTapBounce(
          enabled: enabled,
          controller: _gestures.bounce,
          scale: buttonSize < compactSizeThreshold
              ? context.motion.iconButtonCompactBounceScale
              : context.motion.iconButtonBounceScale,
          hoverScale: context.motion.iconButtonHoverScale,
          pressDuration: pressDuration,
          releaseDuration: releaseDuration,
          child: tappable,
        );

        if (widget.tooltip != null) {
          tappable = AxiTooltip(
            builder: (context) =>
                Text(widget.tooltip!, style: context.textTheme.muted),
            child: tappable,
          );
        }

        return AxiButtonInteraction(
          enabled: enabled,
          disabledReason: widget.disabledReason,
          busy: widget.busy || widget.loading,
          loading: widget.loading,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          skipTraversal: widget.skipTraversal,
          onFocusChange: _gestures.focusChanged,
          selected: widget.selected,
          semanticLabel: widget.semanticLabel,
          onPressed: onTap,
          onLongPress: onLongPress,
          child: tappable,
        );
      },
    );
  }
}
