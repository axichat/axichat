// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiSwitch extends StatelessWidget {
  const AxiSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.enabled = true,
    this.label,
    this.sublabel,
    this.focusNode,
    this.checkedTrackColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;
  final Widget? label;
  final Widget? sublabel;
  final FocusNode? focusNode;
  final Color? checkedTrackColor;

  @override
  Widget build(BuildContext context) {
    if (!context.designMode.isRefined) {
      return ShadSwitch(
        value: value,
        onChanged: onChanged,
        enabled: enabled,
        label: label,
        sublabel: sublabel,
        focusNode: focusNode,
        checkedTrackColor: checkedTrackColor,
      );
    }
    final colors = context.colorScheme;
    final control = switch (EnvScope.of(context).platform) {
      TargetPlatform.iOS => CupertinoSwitch(
        value: value,
        onChanged: enabled ? onChanged : null,
        focusNode: focusNode,
        activeTrackColor: checkedTrackColor ?? colors.primary,
        inactiveTrackColor: colors.muted,
        thumbColor: colors.primaryForeground,
        inactiveThumbColor: colors.foreground,
      ),
      _ => Semantics(
        toggled: value,
        enabled: enabled && onChanged != null,
        child: AxiButton.ghost(
          focusNode: focusNode,
          padding: EdgeInsets.zero,
          onPressed: enabled && onChanged != null
              ? () => onChanged!(!value)
              : null,
          child: SizedBox(
            width: context.sizing.switchWidth,
            height: context.sizing.iconButtonTapTarget,
            child: Center(
              child: Container(
                width: context.sizing.switchWidth,
                height: context.sizing.switchHeight,
                padding: EdgeInsets.all(context.spacing.xs),
                decoration: ShapeDecoration(
                  color: enabled
                      ? (value
                            ? checkedTrackColor ?? colors.primary
                            : colors.muted)
                      : colors.muted,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: context.radius,
                    side: context.borderSide,
                  ),
                ),
                child: AnimatedAlign(
                  alignment: value
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  duration: context.reduceOrnamentalMotion
                      ? Duration.zero
                      : baseAnimationDuration,
                  curve: Curves.easeOutCubic,
                  child: Container(
                    width: context.sizing.switchThumbSize,
                    height: context.sizing.switchThumbSize,
                    decoration: ShapeDecoration(
                      color: !enabled
                          ? colors.mutedForeground
                          : value
                          ? colors.primaryForeground
                          : colors.foreground,
                      shape: RoundedSuperellipseBorder(
                        borderRadius: context.radius,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    };
    return MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          control,
          if (label != null || sublabel != null) ...[
            SizedBox(width: context.spacing.s),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (label != null)
                    DefaultTextStyle(
                      style: context.textTheme.body,
                      child: label!,
                    ),
                  if (label != null && sublabel != null)
                    SizedBox(height: context.spacing.xs),
                  if (sublabel != null)
                    DefaultTextStyle(
                      style: context.textTheme.supporting,
                      child: sublabel!,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
