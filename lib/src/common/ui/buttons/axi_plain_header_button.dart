// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_haptics.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiPlainHeaderButton extends StatefulWidget {
  const AxiPlainHeaderButton({
    super.key,
    required this.child,
    this.onPressed,
    this.onLongPress,
    this.onFocusChange,
    this.onHoverChange,
    this.padding = EdgeInsets.zero,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.pressedBackgroundColor,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    this.skipTraversal = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocusChange;
  final ValueChanged<bool>? onHoverChange;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? hoverBackgroundColor;
  final Color? pressedBackgroundColor;
  final String? semanticLabel;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool skipTraversal;

  @override
  State<AxiPlainHeaderButton> createState() => _AxiPlainHeaderButtonState();
}

class _AxiPlainHeaderButtonState extends State<AxiPlainHeaderButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  void _setFocused(bool value) {
    if (_focused != value) {
      setState(() => _focused = value);
    }
    widget.onFocusChange?.call(value);
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
    widget.onHoverChange?.call(value);
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null || widget.onLongPress != null;
    final VoidCallback? onTap = enabled
        ? withSelectionHaptic(widget.onPressed)
        : null;
    final VoidCallback? handleLongPress = enabled
        ? withSelectionHaptic(widget.onLongPress)
        : null;
    final VoidCallback? onLongPress = handleLongPress == null
        ? null
        : () {
            _setPressed(false);
            handleLongPress();
          };
    final baseBackground = widget.backgroundColor ?? Colors.transparent;
    final hoverBackground =
        widget.hoverBackgroundColor ??
        Color.alphaBlend(
          context.colorScheme.primary.withValues(
            alpha: context.motion.tapHoverAlpha,
          ),
          baseBackground,
        );
    final pressedBackground =
        widget.pressedBackgroundColor ??
        Color.alphaBlend(
          context.colorScheme.primary.withValues(
            alpha: context.motion.tapSplashAlpha,
          ),
          hoverBackground,
        );
    final resolvedBackground = _pressed
        ? pressedBackground
        : (_hovered ? hoverBackground : baseBackground);
    final desktop = EnvScope.maybeOf(context)?.isDesktopPlatform == true;
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(context.radii.buttonSm),
    );
    final ring = context.borderSide.copyWith(color: context.colorScheme.ring);

    return AxiButtonInteraction(
      enabled: enabled,
      busy: false,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      skipTraversal: widget.skipTraversal,
      semanticLabel: widget.semanticLabel,
      onPressed: onTap,
      onLongPress: onLongPress,
      onFocusChange: _setFocused,
      child: AnimatedContainer(
        duration: baseAnimationDuration,
        curve: Curves.easeInOutCubic,
        decoration: desktop
            ? ShapeDecoration(color: resolvedBackground, shape: shape)
            : BoxDecoration(color: resolvedBackground),
        foregroundDecoration: !_focused || !context.showKeyboardFocus
            ? null
            : desktop
            ? ShapeDecoration(shape: shape.copyWith(side: ring))
            : BoxDecoration(border: Border.fromBorderSide(ring)),
        child: ShadGestureDetector(
          supportedDevices: enabled ? null : const {},
          excludeFromSemantics: true,
          cursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          hoverStrategies: ShadTheme.of(context).hoverStrategies,
          behavior: HitTestBehavior.opaque,
          onHoverChange: enabled ? _setHovered : null,
          onTap: onTap,
          onLongPress: onLongPress,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onLongPressStart: enabled ? (_) => _setPressed(true) : null,
          onLongPressEnd: enabled ? (_) => _setPressed(false) : null,
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
  }
}
