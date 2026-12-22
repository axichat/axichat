// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SelectionIndicator extends StatefulWidget {
  const SelectionIndicator({
    super.key,
    required this.visible,
    required this.selected,
    this.onPressed,
    this.semanticLabel,
  });

  final bool visible;
  final bool selected;
  final VoidCallback? onPressed;

  final String? semanticLabel;

  static double size(BuildContext context) =>
      context.sizing.inputSuffixButtonSize;

  @override
  State<SelectionIndicator> createState() => _SelectionIndicatorState();
}

class _SelectionIndicatorState extends State<SelectionIndicator> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final iconColor = widget.selected
        ? colors.primaryForeground
        : colors.mutedForeground;
    final background = widget.selected ? colors.primary : colors.card;
    final borderColor = widget.selected ? colors.primary : colors.border;

    Widget child = DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(context.radii.squircle),
          side: context.borderSide.copyWith(
            color: _focused && context.showKeyboardFocus
                ? colors.ring
                : borderColor,
          ),
        ),
      ),
      child: Center(
        child: Icon(
          widget.selected ? LucideIcons.check : LucideIcons.square,
          size: context.sizing.menuItemIconSize,
          color: iconColor,
        ),
      ),
    );
    if (widget.onPressed != null) {
      child = AxiButtonInteraction(
        enabled: true,
        busy: false,
        checked: widget.selected,
        semanticLabel: widget.semanticLabel ?? context.l10n.commonSelect,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onPressed: widget.onPressed,
        child: AxiTapBounce(
          child: ShadGestureDetector(
            cursor: SystemMouseCursors.click,
            hoverStrategies: ShadTheme.of(context).hoverStrategies,
            onTap: widget.onPressed,
            child: child,
          ),
        ),
      );
    }
    return IgnorePointer(
      ignoring: !widget.visible,
      child: ExcludeFocus(
        excluding: !widget.visible,
        child: ExcludeSemantics(
          excluding: !widget.visible || widget.onPressed == null,
          child: AnimatedOpacity(
            duration: context.reduceOrnamentalMotion
                ? Duration.zero
                : baseAnimationDuration,
            opacity: widget.visible ? 1 : 0,
            child: AnimatedScale(
              duration: context.reduceOrnamentalMotion
                  ? Duration.zero
                  : baseAnimationDuration,
              scale: widget.visible ? 1 : context.motion.tapBounceScale,
              curve: Curves.easeInOut,
              child: SizedBox(
                width: SelectionIndicator.size(context),
                height: SelectionIndicator.size(context),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
