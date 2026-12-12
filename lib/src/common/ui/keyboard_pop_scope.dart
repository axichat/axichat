// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

class KeyboardPopScope extends StatefulWidget {
  const KeyboardPopScope({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardPopScope> createState() => _KeyboardPopScopeState();
}

class _KeyboardPopScopeState extends State<KeyboardPopScope>
    implements PopEntry<dynamic> {
  ModalRoute<dynamic>? _route;
  AxiSurfaceController? _surfaceController;
  bool _explicitClose = false;

  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      _route?.unregisterPopEntry(this);
      _route = route;
      _route?.registerPopEntry(this);
    }
    final controller = AxiSurfaceScope.maybeControllerOf(context);
    if (_surfaceController != controller) {
      _surfaceController?.removeListener(_syncPopPermission);
      _surfaceController = controller;
      _surfaceController?.addListener(_syncPopPermission);
    }
    _syncPopPermission();
  }

  void _syncPopPermission() {
    canPopNotifier.value =
        _explicitClose ||
        (_surfaceController != null && _route is! PopupRoute<dynamic>) ||
        MediaQuery.viewInsetsOf(context).bottom == 0 ||
        _surfaceController?.hasOpenSurface == true;
  }

  Future<void> _close(FutureOr<void> Function() onClose) async {
    _explicitClose = true;
    _syncPopPermission();
    try {
      await onClose();
    } finally {
      _explicitClose = false;
      if (mounted) _syncPopPermission();
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, dynamic result) {
    if (!didPop && !canPopNotifier.value) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  void onPopInvoked(bool didPop) => onPopInvokedWithResult(didPop, null);

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    _surfaceController?.removeListener(_syncPopPermission);
    canPopNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _KeyboardCloseScope(close: _close, child: widget.child);
}

class _KeyboardCloseScope extends InheritedWidget {
  const _KeyboardCloseScope({required this.close, required super.child});

  final Future<void> Function(FutureOr<void> Function()) close;

  @override
  bool updateShouldNotify(_KeyboardCloseScope oldWidget) =>
      close != oldWidget.close;
}

class KeyboardDismissScope extends StatefulWidget {
  const KeyboardDismissScope({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardDismissScope> createState() => _KeyboardDismissScopeState();
}

class _KeyboardDismissScopeState extends State<KeyboardDismissScope> {
  final GlobalKey _scopeKey = GlobalKey();
  int? _tapCandidatePointer;
  Offset? _tapCandidateStart;

  @override
  Widget build(BuildContext context) {
    return Listener(
      key: _scopeKey,
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerCancel,
      child: widget.child,
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    _clearTapCandidate();
    if (!FocusManager.instance.isTextInputFocused) {
      return;
    }
    if (!_isPrimaryPointerContact(event)) {
      return;
    }
    if (_hitInteractiveTarget(event)) {
      return;
    }
    _tapCandidatePointer = event.pointer;
    _tapCandidateStart = event.position;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_tapCandidatePointer != event.pointer) {
      return;
    }
    if (_pointerMovedBeyondTapSlop(event.position)) {
      _clearTapCandidate();
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_tapCandidatePointer != event.pointer) {
      return;
    }
    if (!_pointerMovedBeyondTapSlop(event.position) &&
        FocusManager.instance.isTextInputFocused) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    _clearTapCandidate();
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (_tapCandidatePointer == event.pointer) {
      _clearTapCandidate();
    }
  }

  bool _pointerMovedBeyondTapSlop(Offset position) {
    final start = _tapCandidateStart;
    if (start == null) {
      return true;
    }
    return (position - start).distance >
        (MediaQuery.maybeOf(context)?.gestureSettings.touchSlop ?? kTouchSlop);
  }

  void _clearTapCandidate() {
    _tapCandidatePointer = null;
    _tapCandidateStart = null;
  }

  bool _isPrimaryPointerContact(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      return true;
    }
    if (event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.invertedStylus) {
      return event.buttons == kPrimaryButton;
    }
    return false;
  }

  bool _hitInteractiveTarget(PointerDownEvent event) {
    final RenderObject? scope = _scopeKey.currentContext?.findRenderObject();
    if (scope == null) {
      return true;
    }
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (identical(target, scope)) {
        return false;
      }
      if (_isInteractiveHitTarget(target)) {
        return true;
      }
    }
    return true;
  }

  bool _isInteractiveHitTarget(HitTestTarget target) {
    if (target is RenderEditable) {
      return true;
    }
    if (target is RenderTapRegion && target.enabled) {
      return true;
    }
    if (target is RenderSemanticsGestureHandler &&
        _handlesSemanticGesture(target)) {
      return true;
    }
    return false;
  }

  bool _handlesSemanticGesture(RenderSemanticsGestureHandler handler) {
    return handler.onTap != null || handler.onLongPress != null;
  }
}

class AxiModalDismissRegion extends StatelessWidget {
  const AxiModalDismissRegion({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  static bool containsPointer(PointerDownEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    return result.path.any((entry) {
      final target = entry.target;
      return target is RenderMetaData &&
          target.metaData is AxiModalDismissRegion &&
          (target.metaData as AxiModalDismissRegion).enabled;
    });
  }

  @override
  Widget build(BuildContext context) => MetaData(metaData: this, child: child);
}

Future<void> closeSheetWithKeyboardDismiss(
  BuildContext context,
  FutureOr<void> Function() onClose,
) async {
  FocusManager.instance.primaryFocus?.unfocus();
  if (!context.mounted) return;
  final scope = context.getInheritedWidgetOfExactType<_KeyboardCloseScope>();
  if (scope == null) {
    await onClose();
  } else {
    await scope.close(onClose);
  }
}
