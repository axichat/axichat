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

  static Future<void> dismiss(BuildContext context, {bool animate = true}) {
    final scope = context.getInheritedWidgetOfExactType<_ToastDismissScope>();
    return scope == null
        ? ShadToaster.of(context).hide(animate: animate)
        : scope.onDismiss(animate: animate);
  }

  static void clear(BuildContext context) {
    final toaster = ShadToaster.maybeOf(context);
    if (toaster is _AxiToasterState) toaster._clear();
  }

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
  final List<_ToastEntry> _entries = [];
  bool _hovered = false;
  bool _accessibleNavigation = false;

  _ToastEntry? get _front => _entries.lastOrNull;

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
    _pauseExpiry();
    setState(() {
      if (_front case final front? when !front.shown) {
        _entries.removeLast();
      }
      _entries.add(_ToastEntry(toast));
    });
    _animation.forward(from: 0);
    _updateExpiry();
  }

  @override
  Future<void> hide({bool animate = true}) async {
    if (_front case final front?) await _dismiss(front, animate: animate);
  }

  Future<void> _dismiss(_ToastEntry entry, {bool animate = true}) async {
    if (!mounted || !_entries.contains(entry) || !entry.shown) return;
    if (!identical(_front, entry)) {
      setState(() => _entries.remove(entry));
      return;
    }
    _pauseExpiry();
    setState(() => entry.shown = false);
    if (animate && !context.reduceOrnamentalMotion) {
      try {
        await _animation.forward(from: 0).orCancel;
      } on TickerCanceled {
        if (!mounted) return;
      }
    }
    if (!mounted || !_entries.contains(entry)) return;
    setState(() {
      _entries.remove(entry);
    });
    if (_front != null) _animation.forward(from: 0);
    _updateExpiry();
  }

  void _clear() {
    _pauseExpiry();
    _animation.stop();
    _focusNode.unfocus();
    setState(() {
      _entries.clear();
      _hovered = false;
    });
  }

  void _pauseExpiry() {
    _timer?.cancel();
    _timer = null;
    _elapsed.stop();
    if (_front case final front? when front.remaining != null) {
      final remaining = front.remaining! - _elapsed.elapsed;
      front.remaining = remaining.isNegative ? Duration.zero : remaining;
    }
    _elapsed.reset();
  }

  void _updateExpiry() {
    final front = _front;
    if (front == null ||
        !front.shown ||
        front.remaining == null ||
        _accessibleNavigation ||
        _focusNode.hasFocus ||
        _hovered) {
      _pauseExpiry();
      return;
    }
    if (_timer != null) return;
    _elapsed
      ..reset()
      ..start();
    _timer = Timer(front.remaining!, () {
      _timer = null;
      _elapsed
        ..stop()
        ..reset();
      front.remaining = Duration.zero;
      if (_accessibleNavigation || _focusNode.hasFocus || _hovered) return;
      unawaited(_dismiss(front));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final front = _front;
    final toast = front?.toast;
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
        Offset(context.spacing.m, switch (alignment.y) {
          < 0 => context.spacing.m + safePadding.top,
          > 0 => safePadding.bottom,
          _ => context.spacing.m,
        });
    final effects = front?.shown == true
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
                      excluding: front?.shown != true,
                      child: ExcludeSemantics(
                        excluding: front?.shown != true,
                        child: IgnorePointer(
                          ignoring: front?.shown != true,
                          child: ShadAnimate(
                            controller: _animation,
                            autoPlay: false,
                            effects: context.reduceOrnamentalMotion
                                ? const []
                                : effects,
                            child: _ToastCardStack(
                              entries: _entries,
                              onDismiss: _dismiss,
                            ),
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

class _ToastEntry {
  _ToastEntry(this.toast)
    : remaining = toast is FeedbackToast && toast.tone == FeedbackTone.error
          ? null
          : toast.duration ?? kDefaultToastDuration;

  final ShadToast toast;
  Duration? remaining;
  bool shown = true;
}

class _ToastDismissScope extends InheritedWidget {
  const _ToastDismissScope({required this.onDismiss, required super.child});

  final Future<void> Function({bool animate}) onDismiss;

  @override
  bool updateShouldNotify(_ToastDismissScope oldWidget) =>
      onDismiss != oldWidget.onDismiss;
}

class _ToastCardStack extends StatelessWidget {
  const _ToastCardStack({required this.entries, required this.onDismiss});

  static const _visibleCards = 3;
  final List<_ToastEntry> entries;
  final Future<void> Function(_ToastEntry entry, {bool animate}) onDismiss;

  @override
  Widget build(BuildContext context) {
    final covered = entries.reversed.skip(1).take(_visibleCards - 1).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: covered.length * context.spacing.xs),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var index = covered.length - 1; index >= 0; index--)
            Positioned.fill(
              top: (index + 1) * context.spacing.xs,
              bottom: -(index + 1) * context.spacing.xs,
              left: (index + 1) * context.spacing.xs,
              right: (index + 1) * context.spacing.xs,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: FeedbackToastSurface(
                    toast: covered[index].toast,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          for (final entry in entries)
            Offstage(
              key: ObjectKey(entry),
              offstage: !identical(entry, entries.last),
              child: TickerMode(
                enabled: identical(entry, entries.last),
                child: ExcludeFocus(
                  excluding: !identical(entry, entries.last),
                  child: _ToastDismissScope(
                    onDismiss: ({bool animate = true}) =>
                        onDismiss(entry, animate: animate),
                    child: entry.toast,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
