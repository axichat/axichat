// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

class AxiSwitch extends StatelessWidget {
  const AxiSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.enabled = true,
    this.label,
    this.focusNode,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;
  final Widget? label;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final env = EnvScope.of(context);
    var control = switch (env.platform) {
      TargetPlatform.iOS => CupertinoSwitch(
        value: value,
        onChanged: enabled ? onChanged : null,
        focusNode: focusNode,
        activeTrackColor: colors.primary,
        inactiveTrackColor: colors.muted,
        thumbColor: colors.primaryForeground,
        inactiveThumbColor: colors.foreground,
      ),
      _ => SizedBox(
        width: context.sizing.switchWidth,
        height: context.sizing.iconButtonTapTarget,
        child: Center(
          child: Container(
            width: context.sizing.switchWidth,
            height: context.sizing.switchHeight,
            padding: .all(context.spacing.xs),
            decoration: ShapeDecoration(
              color: enabled
                  ? (value ? colors.primary : colors.muted)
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
    };
    final labels = <Widget>[
      if (label != null) ...[
        SizedBox(width: context.spacing.s),
        Flexible(
          child: DefaultTextStyle(style: context.textTheme.body, child: label!),
        ),
      ],
    ];
    final includeLabels =
        env.isDesktopPlatform && env.platform != TargetPlatform.iOS;
    if (env.platform != TargetPlatform.iOS) {
      control = Semantics(
        toggled: value,
        enabled: enabled && onChanged != null,
        child: AxiButton.ghost(
          focusNode: focusNode,
          padding: .zero,
          onPressed: enabled && onChanged != null
              ? () => onChanged!(!value)
              : null,
          child: includeLabels
              ? Row(mainAxisSize: .min, children: [control, ...labels])
              : control,
        ),
      );
    }
    return MergeSemantics(
      child: includeLabels
          ? control
          : Row(mainAxisSize: .min, children: [control, ...labels]),
    );
  }
}
