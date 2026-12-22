// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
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

class _KeyboardHighlights extends InheritedNotifier<ValueNotifier<bool>> {
  const _KeyboardHighlights({required super.notifier, required super.child});
}

extension KeyboardHighlights on BuildContext {
  void restoreKeyboardHighlight() {
    if (defaultTargetPlatform.isMobile) return;
    getInheritedWidgetOfExactType<_KeyboardHighlights>()?.notifier?.value =
        true;
  }

  bool get showKeyboardFocus =>
      dependOnInheritedWidgetOfExactType<_KeyboardHighlights>()
          ?.notifier
          ?.value ??
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
}

class KeyboardDismissScope extends StatefulWidget {
  const KeyboardDismissScope({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardDismissScope> createState() => _KeyboardDismissScopeState();
}

class _KeyboardDismissScopeState extends State<KeyboardDismissScope> {
  final GlobalKey _scopeKey = GlobalKey();

  FocusNode? _tapFocus;
  final _keyboard = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform.isMobile) {
      _keyboard.value =
          FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
      FocusManager.instance.addHighlightModeListener(_highlightChanged);
    } else {
      FocusManager.instance.addEarlyKeyEventHandler(_handleKey);
    }
  }

  @override
  void dispose() {
    FocusManager.instance
      ..removeHighlightModeListener(_highlightChanged)
      ..removeEarlyKeyEventHandler(_handleKey);
    _keyboard.dispose();
    super.dispose();
  }

  void _highlightChanged(FocusHighlightMode mode) =>
      _keyboard.value = mode == FocusHighlightMode.traditional;

  KeyEventResult _handleKey(KeyEvent event) {
    if (_keyboard.value ||
        event.synthesized ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    if (_isNavigation(event.logicalKey)) _keyboard.value = true;
    return KeyEventResult.ignored;
  }

  bool _isNavigation(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.f6 ||
        key == LogicalKeyboardKey.contextMenu ||
        key == LogicalKeyboardKey.f10) {
      return true;
    }
    if (FocusManager.instance.isTextInputFocused) return false;
    if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
      return true;
    }
    return WidgetsApp.defaultShortcuts.entries.any(
      (binding) =>
          binding.value is! DismissIntent &&
          binding.key.triggers?.contains(key) == true,
    );
  }

  void _usePointer(PointerEvent event) {
    if (!defaultTargetPlatform.isMobile) _keyboard.value = false;
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    excludeFromSemantics: true,
    behavior: HitTestBehavior.translucent,
    onTapCancel: () => _tapFocus = null,
    onTap: () {
      if (_tapFocus?.hasPrimaryFocus == true) _tapFocus?.unfocus();
      _tapFocus = null;
    },
    child: Listener(
      key: _scopeKey,
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerSignal: _usePointer,
      onPointerPanZoomStart: _usePointer,
      child: _KeyboardHighlights(notifier: _keyboard, child: widget.child),
    ),
  );

  void _handlePointerDown(PointerDownEvent event) {
    _usePointer(event);
    _tapFocus = null;
    final focus = FocusManager.instance.primaryFocus;
    if (event.buttons != kPrimaryButton ||
        focus == null ||
        focus is FocusScopeNode ||
        (defaultTargetPlatform.isMobile && !focus.isTextInputFocused)) {
      return;
    }
    final scope = _scopeKey.currentContext?.findRenderObject();
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (identical(target, scope)) {
        _tapFocus = focus;
        return;
      }
      if (target is RenderEditable ||
          (target is RenderTapRegion && target.enabled) ||
          (target is RenderSemanticsGestureHandler &&
              (target.onTap != null || target.onLongPress != null))) {
        return;
      }
    }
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
