// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiSnackBar extends SnackBar {
  AxiSnackBar({
    super.key,
    required Widget content,
    required super.duration,
    bool persist = false,
    bool showDismiss = true,
    Stopwatch Function() createStopwatch = Stopwatch.new,
    super.backgroundColor = Colors.transparent,
    super.behavior,
    super.shape,
    super.margin,
    super.padding = EdgeInsets.zero,
    super.dismissDirection,
    super.elevation = 0,
    super.width,
  }) : super(
         persist: true,
         content: _AxiSnackBarExpiry(
           key: UniqueKey(),
           duration: duration,
           persist: persist,
           createStopwatch: createStopwatch,
           child: showDismiss ? _AxiSnackBarSurface(child: content) : content,
         ),
       );

  static void showMessage(BuildContext context, String message) {
    final duration = context.motion.shortSnackBarDuration;
    final controller = context
        .getInheritedWidgetOfExactType<AxiSnackBarScope>()
        ?.controller;
    if (controller != null) {
      controller.show(message, duration: duration);
      return;
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(AxiSnackBar(content: Text(message), duration: duration));
  }
}

class AxiSnackBarController extends ChangeNotifier {
  _AxiSnackBarNotice? _notice;

  void show(String message, {required Duration duration}) {
    _notice = _AxiSnackBarNotice(message, duration);
    notifyListeners();
  }

  void _dismiss(_AxiSnackBarNotice notice) {
    if (!identical(_notice, notice)) return;
    _notice = null;
    notifyListeners();
  }
}

class _AxiSnackBarNotice {
  _AxiSnackBarNotice(this.message, this.duration);

  final String message;
  final Duration duration;
}

class AxiSnackBarScope extends InheritedWidget {
  const AxiSnackBarScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final AxiSnackBarController? controller;

  @override
  bool updateShouldNotify(AxiSnackBarScope oldWidget) =>
      controller != oldWidget.controller;
}

class AxiSnackBarViewport extends StatelessWidget {
  const AxiSnackBarViewport({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context
        .dependOnInheritedWidgetOfExactType<AxiSnackBarScope>()
        ?.controller;
    if (controller == null) return const SizedBox.shrink();
    return ClipRect(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: context.sizing.toastMaxWidth),
          child: ListenableBuilder(
            listenable: controller,
            builder: (_, _) {
              final notice = controller._notice;
              if (notice == null) return const SizedBox.shrink();
              void dismiss() => controller._dismiss(notice);
              return _AxiSnackBarExpiry(
                key: ObjectKey(notice),
                duration: notice.duration,
                persist: false,
                createStopwatch: Stopwatch.new,
                onExpire: dismiss,
                child: Semantics(
                  liveRegion: true,
                  child: _AxiSnackBarSurface(
                    onDismiss: dismiss,
                    child: Text(notice.message),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AxiSnackBarSurface extends StatelessWidget {
  const _AxiSnackBarSurface({required this.child, this.onDismiss});

  final Widget child;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final dismissLabel = context.l10n.commonDismiss;
    return Padding(
      padding: .fromLTRB(spacing.s, 0, spacing.s, spacing.s),
      child: AxiModalSurface(
        padding: EdgeInsetsDirectional.only(start: spacing.m, end: spacing.xs),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: .symmetric(vertical: spacing.s),
                child: DefaultTextStyle(
                  style: context.textTheme.toastBody,
                  child: child,
                ),
              ),
            ),
            SizedBox(width: spacing.s),
            AxiIconButton.ghost(
              iconData: LucideIcons.x,
              semanticLabel: dismissLabel,
              tooltip: dismissLabel,
              onPressed:
                  onDismiss ??
                  () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
            ),
          ],
        ),
      ),
    );
  }
}

class _AxiSnackBarExpiry extends StatefulWidget {
  const _AxiSnackBarExpiry({
    super.key,
    required this.duration,
    required this.persist,
    required this.createStopwatch,
    required this.child,
    this.onExpire,
  });

  final Duration duration;
  final bool persist;
  final Stopwatch Function() createStopwatch;
  final Widget child;
  final VoidCallback? onExpire;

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
    if (widget.persist || _hovered || _focusNode.hasFocus) {
      return;
    }
    _elapsed.start();
    _timer = Timer(_remaining, () {
      _elapsed.stop();
      if (widget.onExpire case final dismiss?) {
        dismiss();
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
      }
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
