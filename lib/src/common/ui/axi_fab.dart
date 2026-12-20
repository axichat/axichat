// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:material_ui/material_ui.dart';

class AxiFab extends StatelessWidget {
  const AxiFab({
    super.key,
    required this.text,
    required this.iconData,
    this.onPressed,
    this.disabledReason,
    this.tooltip,
    this.variant = AxiButtonVariant.primary,
    this.loading = false,
  });

  final String text;
  final IconData iconData;
  final void Function()? onPressed;
  final String? tooltip;
  final String? disabledReason;
  final AxiButtonVariant variant;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return AxiButton(
      variant: variant,
      disabledReason: disabledReason,
      onPressed: disabledReason == null ? onPressed : null,
      loading: loading,
      leading: Icon(iconData),
      tooltip: tooltip,
      semanticLabel: tooltip,
      child: Text(text),
    );
  }
}

class AxiFabAnimator extends FloatingActionButtonAnimator {
  const AxiFabAnimator();

  @override
  Offset getOffset({
    required Offset begin,
    required Offset end,
    required double progress,
  }) => Offset.lerp(begin, end, Curves.easeInOutCubic.transform(progress))!;

  @override
  Animation<double> getScaleAnimation({required Animation<double> parent}) =>
      FloatingActionButtonAnimator.scaling.getScaleAnimation(parent: parent);

  @override
  Animation<double> getRotationAnimation({required Animation<double> parent}) =>
      const AlwaysStoppedAnimation<double>(0);

  @override
  double getAnimationRestart(double previousValue) =>
      FloatingActionButtonAnimator.scaling.getAnimationRestart(previousValue);
}
