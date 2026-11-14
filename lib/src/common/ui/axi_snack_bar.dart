// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:flutter/material.dart';

class AxiSnackBar extends SnackBar {
  AxiSnackBar({
    super.key,
    required Widget content,
    required super.duration,
    bool persist = false,
    Stopwatch Function() createStopwatch = Stopwatch.new,
    super.backgroundColor,
    super.behavior,
    super.shape,
    super.margin,
    super.padding,
    super.dismissDirection,
    super.elevation,
    super.width,
  }) : super(
         persist: true,
         content: _AxiSnackBarExpiry(
           key: UniqueKey(),
           duration: duration,
           persist: persist,
           createStopwatch: createStopwatch,
           child: content,
         ),
       );
}

class _AxiSnackBarExpiry extends StatefulWidget {
  const _AxiSnackBarExpiry({
    super.key,
    required this.duration,
    required this.persist,
    required this.createStopwatch,
    required this.child,
  });

  final Duration duration;
  final bool persist;
  final Stopwatch Function() createStopwatch;
  final Widget child;

  @override
  State<_AxiSnackBarExpiry> createState() => _AxiSnackBarExpiryState();
}

class _AxiSnackBarExpiryState extends State<_AxiSnackBarExpiry> {
  late final Stopwatch _elapsed = widget.createStopwatch();
  final FocusNode _focusNode = FocusNode();
  late Duration _remaining;
  Timer? _timer;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _remaining = widget.duration;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncExpiry();
  }

  void _syncExpiry() {
    _timer?.cancel();
    _timer = null;
    _elapsed.stop();
    final remaining = _remaining - _elapsed.elapsed;
    _remaining = remaining.isNegative ? Duration.zero : remaining;
    _elapsed.reset();
    if (widget.persist ||
        _hovered ||
        _focusNode.hasFocus ||
        MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    _elapsed.start();
    _timer = Timer(_remaining, () {
      _elapsed.stop();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _elapsed.stop();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) {
      _hovered = true;
      _syncExpiry();
    },
    onExit: (_) {
      _hovered = false;
      _syncExpiry();
    },
    child: Focus(
      focusNode: _focusNode,
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (_) => _syncExpiry(),
      child: widget.child,
    ),
  );
}
