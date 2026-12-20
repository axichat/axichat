// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_snack_bar.dart';
import 'package:material_ui/material_ui.dart';

class AxiModalFeedback extends StatefulWidget {
  const AxiModalFeedback({super.key, required this.child});

  final Widget child;

  @override
  State<AxiModalFeedback> createState() => _AxiModalFeedbackState();
}

class _AxiModalFeedbackState extends State<AxiModalFeedback> {
  final _feedback = AxiSnackBarController();

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AxiSnackBarScope(
    controller: _feedback,
    child: Stack(
      children: [
        widget.child,
        Positioned.fill(
          bottom:
              MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.paddingOf(context).bottom,
          child: const AxiSnackBarViewport(),
        ),
      ],
    ),
  );
}
