// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiToaster extends ShadToaster {
  const AxiToaster({
    super.key,
    required super.child,
    this.createStopwatch = Stopwatch.new,
  });

  @visibleForTesting
  final Stopwatch Function() createStopwatch;

  @override
  State<ShadToaster> createState() => _AxiToasterState();
}

class _AxiToasterState extends State<ShadToaster>
    with TickerProviderStateMixin
    implements ShadToasterState {
  final _focusNode = FocusNode(debugLabel: 'Toast');
  late final _elapsed = (widget as AxiToaster).createStopwatch();
  late final _animation = AnimationController(
    vsync: this,
    duration: baseAnimationDuration,
  );
  Timer? _timer;
  Duration _remaining = Duration.zero;
  ShadToast? _toast;
  Object? _presentation;
  bool _shown = false;
  bool _hovered = false;
  bool _accessibleNavigation = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    _updateExpiry();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _elapsed.stop();
    _animation.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void show(ShadToast toast) {
    _timer?.cancel();
    _timer = null;
    _elapsed
      ..stop()
      ..reset();
    setState(() {
      _toast = toast;
      _presentation = Object();
      _shown = true;
      _remaining = toast.duration ?? kDefaultToastDuration;
    });
    _animation.forward(from: 0);
    _updateExpiry();
  }

  @override
  Future<void> hide({bool animate = true}) async {
    if (_toast == null || !_shown) return;
    final presentation = _presentation;
    _timer?.cancel();
    _timer = null;
    _elapsed.stop();
    setState(() => _shown = false);
    if (animate && !context.reduceOrnamentalMotion) {
      try {
        await _animation.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted || _presentation != presentation) return;
    setState(() {
      _toast = null;
      _presentation = null;
      _hovered = false;
    });
  }

  void _updateExpiry() {
    if (!_shown || _accessibleNavigation || _focusNode.hasFocus || _hovered) {
      if (_timer != null) {
        _timer!.cancel();
        _timer = null;
        _elapsed.stop();
        _remaining -= _elapsed.elapsed;
        if (_remaining.isNegative) _remaining = Duration.zero;
        _elapsed.reset();
      }
      return;
    }
    if (_timer != null) return;
    _elapsed
      ..reset()
      ..start();
    _timer = Timer(_remaining, () {
      _timer = null;
      _elapsed.stop();
      _remaining = Duration.zero;
      if (_accessibleNavigation || _focusNode.hasFocus || _hovered) return;
      unawaited(hide());
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final toast = _toast;
    final toastTheme = switch (toast?.variant) {
      ShadToastVariant.primary || null => theme.primaryToastTheme,
      ShadToastVariant.destructive => theme.destructiveToastTheme,
    };
    final alignment =
        toast?.alignment ?? toastTheme.alignment ?? Alignment.bottomRight;
    final safePadding = MediaQuery.paddingOf(context);
    final offset =
        toast?.offset ??
        toastTheme.offset ??
        Offset(
          context.spacing.m,
          context.spacing.m +
              switch (alignment.y) {
                < 0 => safePadding.top,
                > 0 => safePadding.bottom,
                _ => 0,
              },
        );
    final effects = _shown
        ? toast?.animateIn ??
              toastTheme.animateIn ??
              [
                FadeEffect(
                  duration: context.motion.composerBannerTransitionDuration,
                ),
              ]
        : toast?.animateOut ??
              toastTheme.animateOut ??
              [
                FadeEffect(
                  begin: 1,
                  end: 0,
                  duration: context.motion.composerBannerTransitionDuration,
                ),
              ];

    return ShadToasterScope(
      shadMessengerState: this,
      child: Stack(
        children: [
          widget.child,
          Offstage(
            offstage: toast == null,
            child: Align(
              alignment: alignment,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: offset.dx,
                  vertical: offset.dy,
                ),
                child: MouseRegion(
                  onEnter: (_) {
                    _hovered = true;
                    _updateExpiry();
                  },
                  onExit: (_) {
                    _hovered = false;
                    _updateExpiry();
                  },
                  child: Focus(
                    focusNode: _focusNode,
                    canRequestFocus: false,
                    skipTraversal: true,
                    includeSemantics: false,
                    onFocusChange: (_) => _updateExpiry(),
                    child: ExcludeFocus(
                      excluding: !_shown,
                      child: ExcludeSemantics(
                        excluding: !_shown,
                        child: ShadAnimate(
                          controller: _animation,
                          autoPlay: false,
                          effects: context.reduceOrnamentalMotion
                              ? const []
                              : effects,
                          child: KeyedSubtree(
                            key: ValueKey(_presentation),
                            child: toast ?? const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
