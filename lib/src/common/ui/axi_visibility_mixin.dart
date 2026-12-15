// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/startup/android_messaging_runtime.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class AxiRouteVisibility extends InheritedWidget {
  const AxiRouteVisibility({
    super.key,
    required this.current,
    required super.child,
  });

  final bool current;

  static bool isInteractiveOf(BuildContext context) =>
      TickerMode.valuesOf(context).enabled && isCurrentOf(context);

  static bool isCurrentOf(BuildContext context) =>
      context
              .dependOnInheritedWidgetOfExactType<AxiRouteVisibility>()
              ?.current !=
          false &&
      ModalRoute.isCurrentOf(context) != false;

  @override
  bool updateShouldNotify(AxiRouteVisibility oldWidget) =>
      current != oldWidget.current;
}

class AxiShellVisibility extends StatefulWidget {
  const AxiShellVisibility({super.key, required this.child});

  final Widget child;

  @override
  State<AxiShellVisibility> createState() => _AxiShellVisibilityState();
}

class _AxiShellVisibilityState extends State<AxiShellVisibility> {
  FocusNode? _returnFocus;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = FocusScope.of(context);
    if (ModalRoute.isCurrentOf(context) == false) {
      FocusNode? control = scope.focusedChild;
      while (control is FocusScopeNode && control.focusedChild != null) {
        control = control.focusedChild;
      }
      if (control != null) _returnFocus = control;
      return;
    }
    final control = _returnFocus;
    _returnFocus = null;
    if (control != null &&
        control.context?.mounted == true &&
        control.parent != null &&
        control.ancestors.contains(scope)) {
      scope.autofocus(control);
    }
  }

  @override
  Widget build(BuildContext context) => AxiRouteVisibility(
    current: AxiRouteVisibility.isCurrentOf(context),
    child: ExcludeFocus(
      excluding:
          ModalRoute.isCurrentOf(context) == false &&
          !FocusScope.of(context).hasFocus,
      child: widget.child,
    ),
  );
}

mixin AxiVisibilityState<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _visibilityLifecycle;
  ValueListenable<TickerModeData>? _visibilityTickerMode;
  bool _axiVisible = false;

  bool get isAxiVisible => _axiVisible;

  void onAxiVisibilityChanged(bool visible);

  @override
  void initState() {
    super.initState();
    _visibilityLifecycle = AppLifecycleListener(
      onStateChange: (_) => _updateAxiVisibility(),
    );
    AndroidMessagingRuntime.instance.activityAttached.addListener(
      _updateAxiVisibility,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerMode = TickerMode.getValuesNotifier(context);
    if (!identical(tickerMode, _visibilityTickerMode)) {
      _visibilityTickerMode?.removeListener(_updateAxiVisibility);
      _visibilityTickerMode = tickerMode..addListener(_updateAxiVisibility);
    }
    _updateAxiVisibility();
  }

  void _updateAxiVisibility() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final visible =
        AndroidMessagingRuntime.instance.activityAttached.value &&
        _visibilityTickerMode?.value.enabled == true &&
        (lifecycle == null ||
            lifecycle == AppLifecycleState.resumed ||
            lifecycle == AppLifecycleState.inactive);
    if (visible == _axiVisible) {
      return;
    }
    _axiVisible = visible;
    onAxiVisibilityChanged(visible);
  }

  @override
  void dispose() {
    AndroidMessagingRuntime.instance.activityAttached.removeListener(
      _updateAxiVisibility,
    );
    _visibilityLifecycle.dispose();
    _visibilityTickerMode?.removeListener(_updateAxiVisibility);
    super.dispose();
  }
}
