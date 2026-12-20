// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_action_icons.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/axi_radii.dart';
import 'package:axichat/src/common/ui/axi_sizing.dart';
import 'package:axichat/src/common/ui/axi_spacing.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/button_spinner_slot.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_haptics.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/buttons/button_icon_slot.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum AxiButtonVariant {
  primary,
  secondary,
  outline,
  ghost,
  link,
  destructive,
  destructiveGhost;

  ShadButtonTheme themeFor(ShadThemeData theme) {
    return switch (this) {
      AxiButtonVariant.primary => theme.primaryButtonTheme,
      AxiButtonVariant.secondary => theme.secondaryButtonTheme,
      AxiButtonVariant.outline => theme.outlineButtonTheme,
      AxiButtonVariant.ghost ||
      AxiButtonVariant.destructiveGhost => theme.ghostButtonTheme,
      AxiButtonVariant.link => theme.linkButtonTheme,
      AxiButtonVariant.destructive => theme.destructiveButtonTheme,
    };
  }

  Color fallbackBackground(ShadColorScheme colors) {
    return switch (this) {
      AxiButtonVariant.primary => colors.primary,
      AxiButtonVariant.secondary => colors.secondary,
      AxiButtonVariant.outline => colors.card,
      AxiButtonVariant.ghost ||
      AxiButtonVariant.destructiveGhost => Colors.transparent,
      AxiButtonVariant.link => Colors.transparent,
      AxiButtonVariant.destructive => colors.destructive,
    };
  }

  Color fallbackForeground(ShadColorScheme colors) {
    return switch (this) {
      AxiButtonVariant.primary => colors.primaryForeground,
      AxiButtonVariant.secondary => colors.secondaryForeground,
      AxiButtonVariant.outline => colors.foreground,
      AxiButtonVariant.ghost => colors.foreground,
      AxiButtonVariant.link => colors.primary,
      AxiButtonVariant.destructive => colors.destructiveForeground,
      AxiButtonVariant.destructiveGhost => colors.destructive,
    };
  }

  Color backgroundColor({
    required ShadButtonTheme theme,
    required ShadColorScheme colors,
    required bool hovered,
    required bool pressed,
  }) {
    if (pressed) {
      return theme.pressedBackgroundColor ??
          theme.hoverBackgroundColor ??
          theme.backgroundColor ??
          fallbackBackground(colors);
    }
    if (hovered) {
      return theme.hoverBackgroundColor ??
          theme.backgroundColor ??
          fallbackBackground(colors);
    }
    return theme.backgroundColor ?? fallbackBackground(colors);
  }

  Color foregroundColor({
    required ShadButtonTheme theme,
    required ShadColorScheme colors,
    required bool hovered,
    required bool pressed,
  }) {
    if (this == AxiButtonVariant.destructiveGhost) return colors.destructive;
    if (pressed) {
      return theme.pressedForegroundColor ??
          theme.hoverForegroundColor ??
          theme.foregroundColor ??
          fallbackForeground(colors);
    }
    if (hovered) {
      return theme.hoverForegroundColor ??
          theme.foregroundColor ??
          fallbackForeground(colors);
    }
    return theme.foregroundColor ?? fallbackForeground(colors);
  }

  Color borderColor(ShadColorScheme colors) {
    if (this != AxiButtonVariant.outline) {
      return Colors.transparent;
    }
    return colors.border;
  }

  TextDecoration? textDecoration() {
    if (this == AxiButtonVariant.link) {
      return TextDecoration.underline;
    }
    return null;
  }
}

enum AxiButtonSize {
  inline,
  sm,
  toolbar,
  regular,
  lg;

  EdgeInsets padding(AxiSpacing spacing) {
    return switch (this) {
      AxiButtonSize.inline => EdgeInsets.zero,
      AxiButtonSize.sm => EdgeInsets.symmetric(
        horizontal: spacing.s,
        vertical: spacing.xs,
      ),
      AxiButtonSize.toolbar => EdgeInsets.symmetric(
        horizontal: spacing.m,
        vertical: spacing.xs,
      ),
      AxiButtonSize.regular => EdgeInsets.symmetric(
        horizontal: spacing.m,
        vertical: spacing.s,
      ),
      AxiButtonSize.lg => EdgeInsets.symmetric(
        horizontal: spacing.l,
        vertical: spacing.m,
      ),
    };
  }

  double minHeight(AxiSizing sizing) {
    return switch (this) {
      AxiButtonSize.inline => sizing.inlineButtonHeight,
      AxiButtonSize.sm => sizing.buttonHeightSm,
      AxiButtonSize.toolbar => sizing.iconButtonSize,
      AxiButtonSize.regular => sizing.buttonHeightRegular,
      AxiButtonSize.lg => sizing.buttonHeightLg,
    };
  }

  double gap(AxiSpacing spacing) {
    return switch (this) {
      AxiButtonSize.inline => spacing.xs,
      AxiButtonSize.sm => spacing.s,
      AxiButtonSize.toolbar => spacing.s,
      AxiButtonSize.regular => spacing.s,
      AxiButtonSize.lg => spacing.m,
    };
  }

  double cornerRadius(AxiRadii radii) {
    return switch (this) {
      AxiButtonSize.inline || AxiButtonSize.sm => radii.buttonSm,
      AxiButtonSize.toolbar ||
      AxiButtonSize.regular ||
      AxiButtonSize.lg => radii.button,
    };
  }
}

enum AxiButtonWidth {
  fit,
  expand,

  fitWithProgress,
}

class AxiButton extends StatefulWidget {
  static double groupSpacing(BuildContext context) =>
      EnvScope.maybeOf(context)?.isDesktopPlatform == true
      ? 0
      : context.spacing.s;

  const AxiButton({
    super.key,
    required this.variant,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  });

  const AxiButton.primary({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.primary;

  const AxiButton.secondary({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.secondary;

  const AxiButton.outline({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.outline;

  const AxiButton.ghost({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.ghost;

  const AxiButton.destructiveGhost({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.destructiveGhost;

  const AxiButton.link({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.link;

  const AxiButton.destructive({
    super.key,
    this.size = AxiButtonSize.regular,
    this.padding,
    this.child,
    this.constrainChild = true,
    this.leading,
    this.trailing,
    this.selected,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.autofocus = false,
    this.skipTraversal = false,
    this.focusNode,
    this.widthBehavior = AxiButtonWidth.fit,
    this.width,
    this.minTapTargetHeight,
    this.tooltip,
    this.semanticLabel,
    this.semanticLink,
    this.foregroundColor,
  }) : variant = AxiButtonVariant.destructive;

  AxiButton.text({
    Key? key,
    required String label,
    AxiButtonVariant variant = AxiButtonVariant.primary,
    AxiButtonSize size = AxiButtonSize.regular,
    EdgeInsetsGeometry? padding,
    Widget? leading,
    Widget? trailing,
    bool? selected,
    VoidCallback? onPressed,
    VoidCallback? onLongPress,
    bool loading = false,
    bool busy = false,
    FocusNode? focusNode,
    bool autofocus = false,
    bool skipTraversal = false,
    AxiButtonWidth widthBehavior = AxiButtonWidth.fit,
    double? width,
    double? minTapTargetHeight,
    String? tooltip,
    Color? foregroundColor,
  }) : this(
         key: key,
         variant: variant,
         size: size,
         padding: padding,
         leading: leading,
         trailing: trailing,
         selected: selected,
         onPressed: onPressed,
         onLongPress: onLongPress,
         loading: loading,
         busy: busy,
         focusNode: focusNode,
         autofocus: autofocus,
         skipTraversal: skipTraversal,
         widthBehavior: widthBehavior,
         width: width,
         minTapTargetHeight: minTapTargetHeight,
         tooltip: tooltip,
         foregroundColor: foregroundColor,
         semanticLabel: label,
         child: Text(label),
       );

  final AxiButtonVariant variant;
  final AxiButtonSize size;
  final EdgeInsetsGeometry? padding;
  final Widget? child;
  final bool constrainChild;
  final Widget? leading;
  final Widget? trailing;
  final bool? selected;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String? disabledReason;
  final bool loading;

  final bool busy;
  final bool autofocus;
  final bool skipTraversal;
  final FocusNode? focusNode;
  final AxiButtonWidth widthBehavior;
  final double? width;
  final double? minTapTargetHeight;
  final String? tooltip;
  final String? semanticLabel;
  final Uri? semanticLink;
  final Color? foregroundColor;

  @override
  State<AxiButton> createState() => _AxiButtonState();
}

class _AxiButtonState extends State<AxiButton> {
  final AxiTapBounceController _bounceController = AxiTapBounceController();
  final ValueNotifier<Set<WidgetState>> _states =
      ValueNotifier<Set<WidgetState>>(<WidgetState>{});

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
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const animationDuration = baseAnimationDuration;
    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _states,
      builder: (context, states, _) {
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
        final pressed = enabled && states.contains(WidgetState.pressed);
        final focused = states.contains(WidgetState.focused);
        final hoverOrFocus = hovered || focused || widget.selected == true;
        final buttonTheme = widget.variant.themeFor(ShadTheme.of(context));
        final background = widget.variant.backgroundColor(
          theme: buttonTheme,
          colors: context.colorScheme,
          hovered: hoverOrFocus,
          pressed: pressed,
        );
        final foreground =
            widget.foregroundColor ??
            widget.variant.foregroundColor(
              theme: buttonTheme,
              colors: context.colorScheme,
              hovered: hoverOrFocus,
              pressed: pressed,
            );
        final borderSide = focused
            ? context.borderSide.copyWith(color: foreground)
            : widget.variant == AxiButtonVariant.outline
            ? BorderSide(
                color: context.borderSide.color,
                width: context.borderSide.width,
              )
            : null;
        final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
        final compact =
            desktop &&
            widget.widthBehavior != AxiButtonWidth.expand &&
            widget.size != AxiButtonSize.inline &&
            widget.size != AxiButtonSize.sm;
        final size = compact ? AxiButtonSize.sm : widget.size;
        final shape = RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(
            widget.size.cornerRadius(context.radii),
          ),
          side: borderSide ?? BorderSide.none,
        );
        final baseTextStyle = widget.size == AxiButtonSize.inline
            ? context.textTheme.small
            : compact
            ? context.textTheme.compactButtonLabel
            : context.textTheme.buttonLabel;
        final textStyle = baseTextStyle.copyWith(
          color: foreground,
          decoration: widget.variant.textDecoration(),
          decorationColor: foreground,
        );
        final defaultIconSize = desktop
            ? context.sizing.iconButtonIconSize
            : null;
        final reserveProgress =
            widget.widthBehavior == AxiButtonWidth.fitWithProgress &&
            widget.leading == null;
        final leading = reserveProgress
            ? SizedBox.square(dimension: context.sizing.progressIndicatorSize)
            : widget.leading;
        final leadingContent = switch (leading) {
          null => null,
          _ when widget.loading => AxiProgressIndicator(
            color: foreground,
            iconSize: leading is Icon
                ? leading.size ?? defaultIconSize ?? IconTheme.of(context).size
                : null,
          ),
          _ => leading,
        };
        final gap = compact ? context.spacing.xs : size.gap(context.spacing);
        final double iconGap = widget.child == null ? 0 : gap;
        final List<Widget> rowChildren = <Widget>[
          if (leading == null && widget.trailing == null)
            ButtonSpinnerSlot(
              isVisible: widget.loading,
              spinner: AxiProgressIndicator(color: foreground),
              slotSize: context.sizing.progressIndicatorSize,
              gap: gap,
              duration: animationDuration,
            ),
          ButtonIconSlot(
            key: const ValueKey('axi-button-leading-icon-slot'),
            alignment: AlignmentDirectional.centerStart,
            padding: EdgeInsetsDirectional.only(end: iconGap),
            child: leadingContent,
          ),
          if (widget.child != null)
            widget.constrainChild && widget.child is! Flexible
                ? Flexible(child: context.actionIconSlot(widget.child!))
                : context.actionIconSlot(widget.child!),
          ButtonIconSlot(
            key: const ValueKey('axi-button-trailing-icon-slot'),
            alignment: AlignmentDirectional.centerEnd,
            padding: EdgeInsetsDirectional.only(start: iconGap),
            child: widget.loading && leading == null && widget.trailing != null
                ? IndexedStack(
                    index: 1,
                    alignment: Alignment.center,
                    children: [
                      widget.trailing!,
                      AxiProgressIndicator(color: foreground),
                    ],
                  )
                : widget.trailing,
          ),
        ];

        final defaultPadding = size.padding(context.spacing);
        final padding =
            widget.padding ??
            (reserveProgress
                ? EdgeInsetsDirectional.only(
                    start: context.spacing.xs,
                    end:
                        context.spacing.xs +
                        context.sizing.progressIndicatorSize +
                        iconGap,
                    top: defaultPadding.top,
                    bottom: defaultPadding.bottom,
                  )
                : defaultPadding);
        Widget content = ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: compact
                ? context.sizing.compactControlSize
                : widget.size.minHeight(context.sizing),
          ),
          child: Padding(
            padding:
                desktop &&
                    widget.variant != AxiButtonVariant.link &&
                    widget.width == null &&
                    widget.widthBehavior == AxiButtonWidth.fit
                ? padding
                      .resolve(Directionality.of(context))
                      .clamp(
                        AxiButtonSize.sm.padding(context.spacing),
                        EdgeInsetsGeometry.infinity,
                      )
                : padding,
            child: Row(
              mainAxisSize:
                  widget.widthBehavior == AxiButtonWidth.expand ||
                      widget.width != null
                  ? MainAxisSize.max
                  : MainAxisSize.min,
              mainAxisAlignment: .center,

              children: rowChildren,
            ),
          ),
        );

        content = IconTheme.merge(
          data: IconThemeData(color: foreground, size: defaultIconSize),
          child: DefaultTextStyle(
            style: textStyle,
            textAlign: .center,
            child: content,
          ),
        );
        content = Material(
          color: background,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: content,
        );
        if (compact || widget.size == AxiButtonSize.toolbar) {
          content = Padding(
            padding: compact
                ? EdgeInsets.all(context.spacing.xs)
                : EdgeInsets.symmetric(vertical: context.spacing.xs),
            child: content,
          );
        }
        if (widget.width != null) {
          content = SizedBox(width: widget.width, child: content);
        }
        if (widget.minTapTargetHeight case final height?) {
          content = ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Center(widthFactor: 1, heightFactor: 1, child: content),
          );
        }
        Widget button = ShadGestureDetector(
          supportedDevices: enabled ? null : const {},
          excludeFromSemantics: true,
          cursor: enabled
              ? (buttonTheme.cursor ?? SystemMouseCursors.click)
              : SystemMouseCursors.forbidden,
          behavior: HitTestBehavior.opaque,
          hoverStrategies:
              buttonTheme.hoverStrategies ??
              ShadTheme.of(context).hoverStrategies,
          longPressDuration: buttonTheme.longPressDuration,
          onHoverChange: enabled
              ? (value) => _updateState(WidgetState.hovered, value)
              : null,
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
          child: content,
        );

        final pressDuration = Duration(
          milliseconds:
              (baseAnimationDuration.inMilliseconds *
                      context.motion.buttonPressDurationFactor)
                  .round(),
        );
        final releaseDuration = Duration(
          milliseconds:
              (baseAnimationDuration.inMilliseconds *
                      context.motion.buttonReleaseDurationFactor)
                  .round(),
        );
        button = AxiTapBounce(
          enabled: enabled,
          controller: _bounceController,
          scale: widget.size == AxiButtonSize.sm
              ? context.motion.buttonCompactBounceScale
              : context.motion.buttonBounceScale,
          pressDuration: pressDuration,
          releaseDuration: releaseDuration,
          child: button,
        );

        button = Opacity(
          opacity: enabled || focused
              ? 1
              : ShadTheme.of(context).disabledOpacity,
          child: button,
        );

        if (widget.tooltip != null) {
          button = AxiTooltip(
            builder: (context) =>
                Text(widget.tooltip!, style: context.textTheme.muted),
            child: button,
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
          semanticLink: widget.semanticLink,
          semanticLabel:
              widget.semanticLabel ??
              (widget.child == null ? widget.tooltip : null),
          onPressed: onTap,
          onLongPress: onLongPress,
          child: button,
        );
      },
    );
  }
}
