// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class CalendarCheckbox extends StatefulWidget {
  const CalendarCheckbox({
    super.key,
    required this.value,
    required this.activeColor,
    required this.borderColor,
    this.isIndeterminate = false,
    this.onChanged,
    this.visualSize = 18,
    this.tapTargetSize,
    this.busy = false,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  });

  final bool value;
  final bool isIndeterminate;
  final ValueChanged<bool>? onChanged;
  final Color activeColor;
  final Color borderColor;
  final double visualSize;
  final double? tapTargetSize;
  final bool busy;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  @override
  State<CalendarCheckbox> createState() => _CalendarCheckboxState();
}

class _CalendarCheckboxState extends State<CalendarCheckbox> {
  bool _focused = false;

  void _toggle() {
    if (widget.busy) return;
    widget.onChanged?.call(widget.isIndeterminate ? false : !widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final bool? checkboxValue = widget.isIndeterminate ? null : widget.value;
    final bool isEnabled = widget.onChanged != null && !widget.busy;
    final double resolvedTapTargetSize =
        widget.tapTargetSize ?? calendarCheckboxTapTarget;
    const double baseSize = 20;
    final double clampedVisualSize = widget.visualSize.clamp(16, 22);
    final double visualScale = (clampedVisualSize / baseSize) - 1;
    final Color checkColor = colors.primaryForeground;
    final fillColor = WidgetStateProperty.resolveWith<Color?>(
      (states) => states.contains(WidgetState.selected)
          ? widget.activeColor
          : Colors.transparent,
    );

    return Semantics(
      mixed: widget.isIndeterminate ? true : null,
      child: AxiButtonInteraction(
        enabled: isEnabled,
        busy: widget.busy,
        checked: widget.isIndeterminate ? false : widget.value,
        semanticLabel: widget.semanticLabel,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onPressed: isEnabled ? _toggle : null,
        child: ShadGestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          cursor: isEnabled ? SystemMouseCursors.click : MouseCursor.defer,
          hoverStrategies: ShadTheme.of(context).hoverStrategies,
          onTap: isEnabled ? _toggle : null,
          child: AxiTapBounce(
            enabled: isEnabled,
            child: Material(
              type: MaterialType.transparency,
              shape: RoundedSuperellipseBorder(
                borderRadius: context.radius,
                side: _focused
                    ? context.borderSide.copyWith(color: colors.ring)
                    : BorderSide.none,
              ),
              child: SizedBox(
                width: resolvedTapTargetSize,
                height: resolvedTapTargetSize,
                child: ExcludeFocus(
                  child: ExcludeSemantics(
                    child: IgnorePointer(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Checkbox(
                            value: checkboxValue,
                            tristate: widget.isIndeterminate,
                            onChanged: isEnabled ? (_) => _toggle() : null,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity(
                              horizontal: visualScale,
                              vertical: visualScale,
                            ),
                            activeColor: widget.activeColor,
                            fillColor: fillColor,
                            checkColor: checkColor,
                            side: context.borderSide.copyWith(
                              color: widget.borderColor,
                            ),
                            shape: RoundedSuperellipseBorder(
                              borderRadius: context.radius,
                            ),
                          ),
                          if (widget.busy) const AxiProgressIndicator(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
