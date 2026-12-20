// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/feedback_toast.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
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

  static void setExpanded(BuildContext context, bool expanded) {
    context
        .getInheritedWidgetOfExactType<_ToastDismissScope>()
        ?.onExpandedChanged(expanded);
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
  final _heldPointers = <int>{};
  bool _accessibleNavigation = false;
  _ToastEntry? _selected;

  _ToastEntry? get _front {
    if (_selected case final selected? when _entries.contains(selected)) {
      return selected;
    }
    return _entries.lastOrNull;
  }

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
        _entries.remove(front);
      }
      final entry = _ToastEntry(
        toast,
        duration: toast is FeedbackToast
            ? toast.readingDuration(context)
            : toast.duration ?? kDefaultToastDuration,
      );
      _entries.add(entry);
      _selected = entry;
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
      _updateExpiry();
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
      _selected = null;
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
      _selected = null;
      _hovered = false;
      _heldPointers.clear();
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
        (front.expanded) ||
        _accessibleNavigation ||
        _heldPointers.isNotEmpty ||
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
      if (_accessibleNavigation ||
          _heldPointers.isNotEmpty ||
          _focusNode.hasFocus ||
          _hovered) {
        return;
      }
      unawaited(_dismiss(front));
    });
  }

  void _select(_ToastEntry entry) {
    _pauseExpiry();
    setState(() => _selected = entry);
    _updateExpiry();
  }

  void _setExpanded(_ToastEntry entry, bool expanded) {
    entry.expanded = expanded;
    _updateExpiry();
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
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final offset = toast?.offset ?? toastTheme.offset;
    final horizontal = offset?.dx ?? context.spacing.m;
    final top =
        offset?.dy ??
        switch (alignment.y) {
          < 0 when defaultTargetPlatform.isMobile =>
            safePadding.top + context.spacing.m,
          < 0 =>
            safePadding.top + context.sizing.appBarHeight + context.spacing.s,
          _ => safePadding.top,
        };
    final bottom =
        offset?.dy ??
        (alignment.y > 0
            ? safePadding.bottom +
                  context.sizing.appBarHeight +
                  context.spacing.m
            : safePadding.bottom);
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
                SlideEffect(
                  begin: Offset.zero,
                  end: alignment.y <= 0
                      ? -context.motion.pageVerticalSlideOffset
                      : context.motion.pageVerticalSlideOffset,
                  duration: context.motion.composerBannerTransitionDuration,
                  curve: Curves.easeInCubic,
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
                padding: .fromLTRB(
                  horizontal,
                  top,
                  horizontal,
                  bottom + bottomInset,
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
                  child: Listener(
                    onPointerDown: (e) {
                      _heldPointers.add(e.pointer);
                      _updateExpiry();
                    },
                    onPointerUp: (e) {
                      _heldPointers.remove(e.pointer);
                      _updateExpiry();
                    },
                    onPointerCancel: (e) {
                      _heldPointers.remove(e.pointer);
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
                                selected: front,
                                onDismiss: _dismiss,
                                onSelect: _select,
                                onExpandedChanged: _setExpanded,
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
          ),
        ],
      ),
    );
  }
}

class _ToastEntry {
  _ToastEntry(this.toast, {required Duration duration})
    : remaining = toast is FeedbackToast && toast.tone == FeedbackTone.error
          ? null
          : duration;

  final ShadToast toast;
  Duration? remaining;
  bool shown = true;
  bool expanded = false;
}

class _ToastDismissScope extends InheritedWidget {
  const _ToastDismissScope({
    required this.onDismiss,
    required this.onExpandedChanged,
    required super.child,
  });

  final Future<void> Function({bool animate}) onDismiss;
  final ValueChanged<bool> onExpandedChanged;

  @override
  bool updateShouldNotify(_ToastDismissScope oldWidget) =>
      onDismiss != oldWidget.onDismiss;
}

class _ToastCardStack extends StatelessWidget {
  const _ToastCardStack({
    required this.entries,
    required this.selected,
    required this.onDismiss,
    required this.onSelect,
    required this.onExpandedChanged,
  });

  static const _visibleCards = 3;
  final List<_ToastEntry> entries;
  final _ToastEntry? selected;
  final Future<void> Function(_ToastEntry entry, {bool animate}) onDismiss;
  final ValueChanged<_ToastEntry> onSelect;
  final void Function(_ToastEntry entry, bool expanded) onExpandedChanged;

  @override
  Widget build(BuildContext context) {
    final covered = entries.reversed
        .where((entry) => !identical(entry, selected))
        .take(_visibleCards - 1)
        .toList();
    final selectedIndex = selected == null ? -1 : entries.indexOf(selected!);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: context.sizing.toastMaxWidth),
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [
          Flexible(
            child: Padding(
              padding: .only(bottom: covered.length * context.spacing.xs),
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
                      offstage: !identical(entry, selected),
                      child: TickerMode(
                        enabled: identical(entry, selected),
                        child: ExcludeFocus(
                          excluding: !identical(entry, selected),
                          child: _ToastDismissScope(
                            onDismiss: ({bool animate = true}) =>
                                onDismiss(entry, animate: animate),
                            onExpandedChanged: (expanded) =>
                                onExpandedChanged(entry, expanded),
                            child: entry.toast,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (entries.length > 1) ...[
            SizedBox(height: context.spacing.s),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AxiModalSurface(
                cornerRadius: context.radii.container,
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    AxiIconButton.ghost(
                      iconData: LucideIcons.chevronLeft,
                      semanticLabel: context.l10n.commonPrevious,
                      onPressed: selectedIndex > 0
                          ? () => onSelect(entries[selectedIndex - 1])
                          : null,
                    ),
                    Text(
                      context.l10n.toastStackPosition(
                        selectedIndex + 1,
                        entries.length,
                      ),
                      style: context.textTheme.supporting,
                    ),
                    AxiIconButton.ghost(
                      iconData: LucideIcons.chevronRight,
                      semanticLabel: context.l10n.commonNext,
                      onPressed: selectedIndex < entries.length - 1
                          ? () => onSelect(entries[selectedIndex + 1])
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
