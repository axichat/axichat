// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_action_icons.dart';
import 'package:axichat/src/common/ui/axi_animated_size.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:material_ui/material_ui.dart';

class ButtonIconSlot extends StatelessWidget {
  const ButtonIconSlot({
    required super.key,
    required this.alignment,
    required this.padding,
    required this.child,
  });

  final AlignmentDirectional alignment;
  final EdgeInsetsDirectional padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return AxiAnimatedSize(
      alignment: alignment,
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration,
      curve: Curves.easeInOut,
      child: child == null
          ? const SizedBox.shrink()
          : Padding(padding: padding, child: context.actionIconSlot(child!)),
    );
  }
}
