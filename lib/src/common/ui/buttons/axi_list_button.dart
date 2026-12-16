// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/buttons/button_icon_slot.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiListButton extends StatefulWidget {
  const AxiListButton({
    super.key,
    required this.child,
    this.variant = AxiButtonVariant.ghost,
    this.destructiveGhost = false,
    this.leading,
    this.trailing,
    this.collapsed = false,
    this.collapsedIconData,
    this.collapsedIcon,
    this.collapsedTooltip,
    this.collapsedSemanticLabel,
    this.collapsedForegroundColor,
    this.collapsedBackgroundColor,
    this.collapsedButtonSize,
    this.collapsedTapTargetSize,
    this.collapsedCornerRadius,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.dimWhenDisabled = true,
    this.autofocus = false,
    this.skipTraversal = false,
    this.selected,
    this.radioSelected,
    this.padding,
    this.semanticLabel,
    this.focusNode,
    this.textStyle,
    this.foregroundColor,
    this.backgroundColor,
  }) : assert(
         !collapsed || collapsedIconData != null || collapsedIcon != null,
         'Collapsed list buttons require an icon.',
       ),
       assert(!collapsed || radioSelected == null);

  const AxiListButton.destructive({
    super.key,
    required this.child,
    this.destructiveGhost = false,
    this.leading,
    this.trailing,
    this.collapsed = false,
    this.collapsedIconData,
    this.collapsedIcon,
    this.collapsedTooltip,
    this.collapsedSemanticLabel,
    this.collapsedForegroundColor,
    this.collapsedBackgroundColor,
    this.collapsedButtonSize,
    this.collapsedTapTargetSize,
    this.collapsedCornerRadius,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.dimWhenDisabled = true,
    this.autofocus = false,
    this.skipTraversal = false,
    this.selected,
    this.semanticLabel,
    this.focusNode,
    this.textStyle,
    this.foregroundColor,
    this.backgroundColor,
  }) : variant = AxiButtonVariant.destructive,
       radioSelected = null,
       padding = null,
       assert(
         !collapsed || collapsedIconData != null || collapsedIcon != null,
         'Collapsed list buttons require an icon.',
       );

  const AxiListButton.destructiveGhost({
    super.key,
    required this.child,
    this.leading,
    this.trailing,
    this.collapsed = false,
    this.collapsedIconData,
    this.collapsedIcon,
    this.collapsedTooltip,
    this.collapsedSemanticLabel,
    this.collapsedForegroundColor,
    this.collapsedBackgroundColor,
    this.collapsedButtonSize,
    this.collapsedTapTargetSize,
    this.collapsedCornerRadius,
    this.onPressed,
    this.onLongPress,
    this.disabledReason,
    this.loading = false,
    this.busy = false,
    this.dimWhenDisabled = true,
    this.autofocus = false,
    this.skipTraversal = false,
    this.selected,
    this.semanticLabel,
    this.focusNode,
    this.textStyle,
    this.foregroundColor,
    this.backgroundColor,
  }) : variant = AxiButtonVariant.ghost,
       destructiveGhost = true,
       radioSelected = null,
       padding = null,
       assert(
         !collapsed || collapsedIconData != null || collapsedIcon != null,
         'Collapsed list buttons require an icon.',
       );

  final Widget child;
  final AxiButtonVariant variant;
  final bool destructiveGhost;
  final Widget? leading;
  final Widget? trailing;
  final bool collapsed;
  final IconData? collapsedIconData;
  final Widget? collapsedIcon;
  final String? collapsedTooltip;
  final String? collapsedSemanticLabel;
  final Color? collapsedForegroundColor;
  final Color? collapsedBackgroundColor;
  final double? collapsedButtonSize;
  final double? collapsedTapTargetSize;
  final double? collapsedCornerRadius;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String? disabledReason;
  final bool loading;

  final bool busy;
  final bool dimWhenDisabled;
  final bool autofocus;
  final bool skipTraversal;
  final bool? selected;
  final bool? radioSelected;
  final EdgeInsetsGeometry? padding;
  final String? semanticLabel;
  final FocusNode? focusNode;
  final TextStyle? textStyle;
  final Color? foregroundColor;
  final Color? backgroundColor;

  @override
  State<AxiListButton> createState() => _AxiListButtonState();
}

class _AxiListButtonState extends State<AxiListButton> {
  final AxiTapBounceController _bounceController = AxiTapBounceController();
  final ValueNotifier<Set<WidgetState>> _states =
      ValueNotifier<Set<WidgetState>>(<WidgetState>{});
  FocusNode? _internalFocusNode;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;

  String get _collapsedSemanticLabel {
    final label =
        widget.collapsedSemanticLabel ??
        widget.semanticLabel ??
        widget.collapsedTooltip;
    if (label != null) return label;
    final child = widget.child;
    if (child is Text) {
      final text =
          child.semanticsLabel ?? child.data ?? child.textSpan?.toPlainText();
      if (text != null && text.isNotEmpty) return text;
    }
    throw FlutterError(
      'A collapsed AxiListButton with custom content requires a semantic label.',
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _internalFocusNode = FocusNode(debugLabel: 'AxiListButton');
    }
  }

  @override
  void didUpdateWidget(covariant AxiListButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode == null) {
      _internalFocusNode ??= FocusNode(debugLabel: 'AxiListButton');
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
    _internalFocusNode?.dispose();
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const Duration animationDuration = baseAnimationDuration;
    final IconData? collapsedIconData = widget.collapsedIconData;
    final bool canCollapse = widget.collapsed && collapsedIconData != null;
    final collapsedButton = canCollapse
        ? AxiIconButton.ghost(
            iconData: collapsedIconData,
            icon: widget.collapsedIcon,
            tooltip: widget.collapsedTooltip ?? widget.semanticLabel,
            semanticLabel: _collapsedSemanticLabel,
            loading: widget.loading,
            busy: widget.busy,
            focusNode: _focusNode,
            autofocus: widget.autofocus,
            skipTraversal: widget.skipTraversal,
            selected: widget.selected,
            onPressed: widget.onPressed,
            disabledReason: widget.disabledReason,
            onLongPress: widget.onLongPress,
            color: widget.collapsedForegroundColor,
            backgroundColor: widget.collapsedBackgroundColor,
            buttonSize: widget.collapsedButtonSize,
            tapTargetSize: widget.collapsedTapTargetSize,
            cornerRadius: widget.collapsedCornerRadius,
          )
        : const SizedBox.shrink();
    final expandedButton = ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _states,
      builder: (context, states, _) {
        final bool enabled =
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
        final bool hovered = enabled && states.contains(WidgetState.hovered);
        final bool pressed = enabled && states.contains(WidgetState.pressed);
        final bool focused = states.contains(WidgetState.focused);
        final bool hoverOrFocus =
            hovered ||
            focused ||
            widget.selected == true ||
            widget.radioSelected == true;
        final ShadButtonTheme buttonTheme = widget.variant.themeFor(
          ShadTheme.of(context),
        );
        final colors = context.colorScheme;
        final Color baseBackground =
            widget.backgroundColor ??
            widget.variant.backgroundColor(
              theme: buttonTheme,
              colors: colors,
              hovered: hoverOrFocus,
              pressed: pressed,
            );
        final Color baseForeground =
            widget.foregroundColor ??
            widget.variant.foregroundColor(
              theme: buttonTheme,
              colors: colors,
              hovered: hoverOrFocus,
              pressed: pressed,
            );
        final desktop =
            EnvScope.maybeOf(context)?.isDesktopPlatform ??
            !context.isMobilePlatform;
        final Color background;
        final Color foreground;
        if (widget.destructiveGhost) {
          final hoverBackground = Color.alphaBlend(
            colors.destructive.withValues(alpha: context.motion.tapHoverAlpha),
            baseBackground,
          );
          final pressedBackground = Color.alphaBlend(
            colors.destructive.withValues(alpha: context.motion.tapSplashAlpha),
            baseBackground,
          );
          background = pressed
              ? pressedBackground
              : (hoverOrFocus ? hoverBackground : baseBackground);
          foreground = widget.foregroundColor ?? colors.destructive;
        } else if (desktop &&
            widget.selected == true &&
            widget.variant == AxiButtonVariant.ghost &&
            widget.backgroundColor == null) {
          background = Color.alphaBlend(
            baseForeground.withValues(alpha: context.motion.tapHoverAlpha),
            baseBackground,
          );
          foreground = baseForeground;
        } else {
          background = baseBackground;
          foreground = baseForeground;
        }
        final BorderSide? borderSide = focused
            ? context.borderSide.copyWith(color: context.colorScheme.ring)
            : widget.variant == AxiButtonVariant.outline
            ? BorderSide(
                color: context.borderSide.color,
                width: context.borderSide.width,
              )
            : null;
        final shape = RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(context.radii.squircle),
          side: borderSide ?? BorderSide.none,
        );
        final TextStyle baseTextStyle =
            widget.textStyle ?? context.textTheme.small;
        final textStyle = baseTextStyle.copyWith(
          color: foreground,
          decoration: widget.variant.textDecoration(),
          decorationColor: foreground,
        );
        final Widget? leading = widget.leading;
        final Widget? leadingContent = switch (leading) {
          null => null,
          _ when widget.loading => AxiProgressIndicator(
            color: foreground,
            iconSize: leading is Icon
                ? leading.size ?? IconTheme.of(context).size
                : null,
          ),
          _ => leading,
        };
        final double gap = context.spacing.s;
        final padding =
            widget.padding ?? AxiButtonSize.regular.padding(context.spacing);
        final inset = desktop
            ? EdgeInsets.all(context.spacing.xs)
            : EdgeInsets.zero;
        Widget content = ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: context.sizing.listButtonHeight - inset.vertical,
          ),
          child: Padding(
            padding: desktop
                ? (padding.resolve(Directionality.of(context)) - inset).clamp(
                    EdgeInsets.zero,
                    EdgeInsetsGeometry.infinity,
                  )
                : padding,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (leading == null)
                  ButtonSpinnerSlot(
                    isVisible: widget.loading,
                    spinner: AxiProgressIndicator(color: foreground),
                    slotSize: context.sizing.progressIndicatorSize,
                    gap: gap,
                    duration: animationDuration,
                  ),
                ButtonIconSlot(
                  key: const ValueKey('axi-list-button-leading-icon-slot'),
                  alignment: AlignmentDirectional.centerStart,
                  padding: EdgeInsetsDirectional.only(end: gap),
                  child: leadingContent,
                ),
                Expanded(child: widget.child),
                ButtonIconSlot(
                  key: const ValueKey('axi-list-button-trailing-icon-slot'),
                  alignment: AlignmentDirectional.centerEnd,
                  padding: EdgeInsetsDirectional.only(start: gap),
                  child: widget.trailing,
                ),
              ],
            ),
          ),
        );

        content = IconTheme.merge(
          data: IconThemeData(color: foreground),
          child: DefaultTextStyle(
            style: textStyle,
            textAlign: TextAlign.start,
            child: content,
          ),
        );

        content = Material(
          color: background,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: content,
        );
        Widget button = ShadGestureDetector(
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
          onTap: enabled
              ? onTap
              : () => context.showDisabledActionFeedback(
                  reason: widget.disabledReason,
                  busy: widget.busy || widget.loading,
                ),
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
          child: desktop ? Padding(padding: inset, child: content) : content,
        );

        if (enabled) {
          button = AxiTapBounce(
            controller: _bounceController,
            scale: context.motion.buttonBounceScale,
            pressDuration: Duration(
              milliseconds:
                  (baseAnimationDuration.inMilliseconds *
                          context.motion.buttonPressDurationFactor)
                      .round(),
            ),
            releaseDuration: Duration(
              milliseconds:
                  (baseAnimationDuration.inMilliseconds *
                          context.motion.buttonReleaseDurationFactor)
                      .round(),
            ),
            child: button,
          );
        }

        button = Opacity(
          opacity: enabled || focused || !widget.dimWhenDisabled
              ? 1
              : ShadTheme.of(context).disabledOpacity,
          child: button,
        );

        return AxiButtonInteraction(
          enabled: enabled,
          disabledReason: widget.disabledReason,
          busy: widget.busy || widget.loading,
          loading: widget.loading,
          focusNode: _focusNode,
          autofocus: widget.autofocus,
          skipTraversal: widget.skipTraversal,
          onFocusChange: (value) => _updateState(WidgetState.focused, value),
          selected: widget.selected,
          checked: widget.radioSelected,
          inMutuallyExclusiveGroup: widget.radioSelected == null ? null : true,
          semanticLabel: widget.semanticLabel,
          onPressed: onTap,
          onLongPress: onLongPress,
          child: button,
        );
      },
    );
    const collapsedKey = ValueKey('axi_list_button_collapsed');
    const expandedKey = ValueKey('axi_list_button_expanded');
    final alignment = EnvScope.maybeOf(context)?.usesMobileControls == true
        ? AlignmentDirectional.topEnd
        : AlignmentDirectional.centerEnd;
    return AnimatedSwitcher(
      duration: animationDuration,
      switchInCurve: Curves.easeInOutCubic,
      switchOutCurve: Curves.easeInOutCubic,
      layoutBuilder: (currentChild, _) =>
          currentChild ?? const SizedBox.shrink(),
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        axis: Axis.horizontal,
        alignment: alignment,
        child: child,
      ),
      child: canCollapse
          ? SizedBox(key: collapsedKey, child: collapsedButton)
          : SizedBox(key: expandedKey, child: expandedButton),
    );
  }
}
