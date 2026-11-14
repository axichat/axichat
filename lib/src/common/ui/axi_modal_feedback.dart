// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';

class AxiModalFeedback extends StatefulWidget {
  const AxiModalFeedback({super.key, required this.child});

  final Widget child;

  static bool showMessage(BuildContext context, String message) {
    final scope = context.getInheritedWidgetOfExactType<_ModalFeedbackScope>();
    if (scope == null) return false;
    scope.showMessage(message);
    return true;
  }

  @override
  State<AxiModalFeedback> createState() => _AxiModalFeedbackState();
}

class _AxiModalFeedbackState extends State<AxiModalFeedback> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  void _showMessage(String message) {
    _messenger.currentState!
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AxiSnackBar(
          content: Text(message),
          duration: context.motion.shortSnackBarDuration,
        ),
      );
  }

  @override
  Widget build(BuildContext context) => _ModalFeedbackScope(
    showMessage: _showMessage,
    child: Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ScaffoldMessenger(
              key: _messenger,
              child: const Scaffold(backgroundColor: Colors.transparent),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ModalFeedbackScope extends InheritedWidget {
  const _ModalFeedbackScope({required this.showMessage, required super.child});

  final ValueChanged<String> showMessage;

  @override
  bool updateShouldNotify(_ModalFeedbackScope oldWidget) =>
      showMessage != oldWidget.showMessage;
}
