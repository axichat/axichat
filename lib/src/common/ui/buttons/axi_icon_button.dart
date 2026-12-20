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
import 'package:axichat/src/common/ui/squircle_border.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum AxiIconButtonVariant {
  primary,
  secondary,
  outline,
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
       resolvedIconSize = iconSize,
       resolvedButtonSize = buttonSize,
       resolvedTapTargetSize = tapTargetSize,
       resolvedCornerRadius = cornerRadius,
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
  }) : resolvedIconSize = iconSize,
       resolvedButtonSize = buttonSize,
       resolvedTapTargetSize = tapTargetSize,
       resolvedCornerRadius = cornerRadius,
       resolvedBorderWidth = borderWidth;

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
       resolvedIconSize = iconSize,
       resolvedButtonSize = buttonSize,
       resolvedTapTargetSize = tapTargetSize,
       resolvedCornerRadius = cornerRadius,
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
       resolvedIconSize = iconSize,
       resolvedButtonSize = buttonSize,
       resolvedTapTargetSize = tapTargetSize,
       resolvedCornerRadius = cornerRadius,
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
       resolvedIconSize = iconSize,
       resolvedButtonSize = buttonSize,
       resolvedTapTargetSize = tapTargetSize,
       resolvedCornerRadius = cornerRadius,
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
       resolvedIconSize = iconSize,
       resolvedButtonSize = buttonSize,
       resolvedTapTargetSize = tapTargetSize,
       resolvedCornerRadius = cornerRadius,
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
  final double? resolvedIconSize;
  final double? resolvedButtonSize;
  final double? resolvedTapTargetSize;
  final double? resolvedCornerRadius;
  final double? resolvedBorderWidth;

  @override
  State<AxiIconButton> createState() => _AxiIconButtonState();
}

class _AxiIconButtonState extends State<AxiIconButton> {
  late final AxiTapBounceController _bounceController =
      AxiTapBounceController();
  final ValueNotifier<Set<WidgetState>> _states =
      ValueNotifier<Set<WidgetState>>(<WidgetState>{});

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_handleHighlightModeChange);
  }

  void _handleHighlightModeChange(FocusHighlightMode mode) {
    if (_states.value.contains(WidgetState.focused)) {
      setState(() {});
    }
  }

  void _updateState(WidgetState state, bool enabled) {
    final next = Set<WidgetState>.from(_states.value);
    if (enabled) {
      next.add(state);
    } else {
      next.remove(state);
    }
    _states.value = next;
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(
      _handleHighlightModeChange,
    );
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _states,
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
        final VoidCallback? handleLongPress = enabled
            ? withSelectionHaptic(widget.onLongPress)
            : null;
        final VoidCallback? onLongPress = handleLongPress == null
            ? null
            : () {
                _updateState(WidgetState.pressed, false);
                _bounceController.setPressed(false);
                handleLongPress();
              };
        final hovered = enabled && states.contains(WidgetState.hovered);
        final focused =
            states.contains(WidgetState.focused) &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional;
        final pressed = enabled && states.contains(WidgetState.pressed);
        final emphasized = hovered || focused;
        final resolvedIconSize =
            widget.resolvedIconSize ?? context.sizing.iconButtonIconSize;
        final resolvedButtonSize =
            widget.resolvedButtonSize ?? context.sizing.iconButtonSize;
        final resolvedTapTargetSize = math.max(
          resolvedButtonSize,
          widget.resolvedTapTargetSize ?? context.sizing.iconButtonTapTarget,
        );
        final BorderSide restingBorder;
        if (widget.variant == AxiIconButtonVariant.outline) {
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
        final iconSize = resolvedIconSize;
        final buttonSize = desktop
            ? math.min(resolvedButtonSize, context.sizing.compactControlSize)
            : resolvedButtonSize;
        final tapTargetSize = resolvedTapTargetSize;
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
            widget.resolvedCornerRadius ??
                (desktop && buttonSize <= context.sizing.buttonHeightSm
                    ? context.radii.buttonSm
                    : context.radii.button),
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
            onHoverChange: (value) => _updateState(WidgetState.hovered, value),
            onTap: onTap,
            onLongPress: onLongPress,
            onTapDown: enabled
                ? (details) {
                    _updateState(WidgetState.pressed, true);
                    _bounceController.handleTapDown(details);
                  }
                : null,
            onTapUp: enabled
                ? (details) {
                    _updateState(WidgetState.pressed, false);
                    _bounceController.handleTapUp(details);
                  }
                : null,
            onTapCancel: enabled
                ? () {
                    _updateState(WidgetState.pressed, false);
                    _bounceController.handleTapCancel();
                  }
                : null,
            onLongPressStart: enabled
                ? (_) {
                    _updateState(WidgetState.pressed, true);
                    _bounceController.setPressed(true);
                  }
                : null,
            onLongPressEnd: enabled
                ? (_) {
                    _updateState(WidgetState.pressed, false);
                    _bounceController.setPressed(false);
                  }
                : null,
            child: Center(
              child: Material(
                color: background,
                shape: paintShape,
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: buttonSize,
                  height: buttonSize,
                  child: Center(child: iconWidget),
                ),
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
          controller: _bounceController,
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
          onFocusChange: (value) => _updateState(WidgetState.focused, value),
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
