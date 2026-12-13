// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:axichat/src/common/ui/axi_modal_feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

final class AxiSurfaceController extends ChangeNotifier {
  final List<Object> _surfaceOrder = <Object>[];
  final Map<Object, VoidCallback> _dismissCallbacks = <Object, VoidCallback>{};
  final ValueNotifier<bool> _canPopNotifier = ValueNotifier<bool>(true);
  FocusScopeNode? _focusScopeNode;

  bool get hasOpenSurface => _surfaceOrder.isNotEmpty;
  ValueListenable<bool> get canPopNotifier => _canPopNotifier;

  void attachFocusScope(FocusScopeNode focusScopeNode) {
    if (identical(_focusScopeNode, focusScopeNode)) {
      return;
    }
    _focusScopeNode = focusScopeNode;
  }

  void detachFocusScope(FocusScopeNode focusScopeNode) {
    if (!identical(_focusScopeNode, focusScopeNode)) {
      return;
    }
    _focusScopeNode = null;
  }

  void registerSurface({
    required Object owner,
    required VoidCallback onDismiss,
    bool notify = true,
  }) {
    final bool alreadyRegistered = _dismissCallbacks.containsKey(owner);
    _dismissCallbacks[owner] = onDismiss;
    if (alreadyRegistered) {
      return;
    }
    _surfaceOrder.add(owner);
    _canPopNotifier.value = false;
    if (notify) {
      notifyListeners();
    }
  }

  void unregisterSurface(Object owner, {bool notify = true}) {
    final bool removedCallback = _dismissCallbacks.remove(owner) != null;
    final bool removedOrder = _surfaceOrder.remove(owner);
    if (removedCallback || removedOrder) {
      _canPopNotifier.value = !hasOpenSurface;
      if (notify) notifyListeners();
    }
  }

  bool hasFocusedTextInput() {
    if (!FocusManager.instance.isTextInputFocused) {
      return false;
    }
    final FocusNode? focusNode = FocusManager.instance.primaryFocus;
    if (focusNode == null) {
      return false;
    }
    FocusNode? current = focusNode;
    while (current != null) {
      if (identical(current, _focusScopeNode)) {
        return true;
      }
      current = current.parent;
    }
    return false;
  }

  bool dismissActiveTextInput() {
    if (!hasFocusedTextInput()) {
      return false;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    return true;
  }

  bool hasVisibleKeyboard() {
    if (!hasFocusedTextInput()) {
      return false;
    }
    final BuildContext? context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    return (MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0) > 0 ||
        View.of(context).viewInsets.bottom > 0;
  }

  bool dismissActiveKeyboard() {
    if (!hasVisibleKeyboard()) {
      return false;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    return true;
  }

  bool dismissTopSurface() {
    if (_surfaceOrder.isEmpty) {
      return false;
    }
    final Object owner = _surfaceOrder.last;
    final VoidCallback? dismiss = _dismissCallbacks[owner];
    if (dismiss == null) {
      _surfaceOrder.removeLast();
      _canPopNotifier.value = !hasOpenSurface;
      notifyListeners();
      return _surfaceOrder.isNotEmpty;
    }
    dismiss();
    return true;
  }

  @override
  void dispose() {
    _canPopNotifier.dispose();
    super.dispose();
  }
}

class AxiModalFocusScope extends StatefulWidget {
  const AxiModalFocusScope({
    super.key,
    required this.child,
    this.initialFocusNode,
    this.requestFocus = true,
    this.semanticsLabel,
  });

  final Widget child;
  final FocusNode? initialFocusNode;
  final bool requestFocus;
  final String? semanticsLabel;

  @override
  State<AxiModalFocusScope> createState() => _AxiModalFocusScopeState();
}

class _AxiModalFocusScopeState extends State<AxiModalFocusScope>
    implements PopEntry<dynamic> {
  ModalRoute<dynamic>? _route;
  @override
  ValueListenable<bool> get canPopNotifier => _surfaceController.canPopNotifier;
  final FocusScopeNode _focusScopeNode = FocusScopeNode(
    debugLabel: 'Axi modal',
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  final AxiSurfaceController _surfaceController = AxiSurfaceController();

  @override
  void initState() {
    super.initState();
    _surfaceController.attachFocusScope(_focusScopeNode);
    if (widget.requestFocus) {
      widget.initialFocusNode?.requestFocus();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      _route?.unregisterPopEntry(this);
      _route = route;
      _route?.registerPopEntry(this);
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, dynamic result) {
    if (!didPop && !canPopNotifier.value) {
      _surfaceController.dismissTopSurface();
    }
  }

  @override
  void onPopInvoked(bool didPop) => onPopInvokedWithResult(didPop, null);

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    _surfaceController
      ..detachFocusScope(_focusScopeNode)
      ..dispose();
    _focusScopeNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AxiSurfaceScope(
      controller: _surfaceController,
      child: FocusScope(
        node: _focusScopeNode,
        autofocus: widget.requestFocus,
        child: Semantics(
          scopesRoute: true,
          namesRoute: widget.semanticsLabel != null,
          label: widget.semanticsLabel,
          explicitChildNodes: true,
          child: AxiModalFeedback(child: widget.child),
        ),
      ),
    );
  }
}

class AxiSurfacePopScope extends StatefulWidget {
  const AxiSurfacePopScope({
    super.key,
    required this.canPop,
    required this.onBlockedPop,
    required this.child,
  });

  final bool canPop;
  final VoidCallback? onBlockedPop;
  final Widget child;

  @override
  State<AxiSurfacePopScope> createState() => _AxiSurfacePopScopeState();
}

class _AxiSurfacePopScopeState extends State<AxiSurfacePopScope> {
  final _local = AxiSurfaceController();

  @override
  void dispose() {
    _local.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parent = AxiSurfaceScope.maybeControllerOf(context);
    final controller = parent ?? _local;
    return ValueListenableBuilder<bool>(
      valueListenable: controller.canPopNotifier,
      builder: (context, menusClosed, child) => PopScope(
        canPop: menusClosed && widget.canPop,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (!menusClosed) {
            if (parent == null) controller.dismissTopSurface();
            return;
          }
          if (!widget.canPop) widget.onBlockedPop?.call();
        },
        child: child!,
      ),
      child: parent == null
          ? AxiSurfaceScope(controller: controller, child: widget.child)
          : widget.child,
    );
  }
}

class AxiSurfaceScope extends InheritedWidget {
  const AxiSurfaceScope({
    super.key,
    required AxiSurfaceController controller,
    required super.child,
  }) : _controller = controller;

  final AxiSurfaceController _controller;

  static AxiSurfaceController? maybeControllerOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AxiSurfaceScope>()
        ?._controller;
  }

  static AxiSurfaceController controllerOf(BuildContext context) {
    final AxiSurfaceController? controller = maybeControllerOf(context);
    assert(controller != null, 'No AxiSurfaceScope found in context');
    return controller!;
  }

  @override
  bool updateShouldNotify(AxiSurfaceScope oldWidget) {
    return !identical(_controller, oldWidget._controller);
  }
}

mixin AxiSurfaceRegistration<T extends StatefulWidget> on State<T> {
  final Object axiSurfaceOwner = Object();
  AxiSurfaceController? _registeredAxiSurfaceController;

  bool get isAxiSurfaceOpen;

  VoidCallback? get onAxiSurfaceDismiss;

  @protected
  AxiSurfaceController? get axiSurfaceController =>
      AxiSurfaceScope.maybeControllerOf(context);

  @protected
  void syncAxiSurfaceRegistration({bool notify = true}) {
    final AxiSurfaceController? surfaceController = axiSurfaceController;
    if (_registeredAxiSurfaceController != null &&
        _registeredAxiSurfaceController != surfaceController) {
      unregisterAxiSurfaceRegistration(notify: false);
    }
    final VoidCallback? dismiss = onAxiSurfaceDismiss;
    if (!isAxiSurfaceOpen || dismiss == null || surfaceController == null) {
      unregisterAxiSurfaceRegistration(notify: notify);
      return;
    }
    surfaceController.registerSurface(
      owner: axiSurfaceOwner,
      onDismiss: dismiss,
      notify: notify,
    );
    _registeredAxiSurfaceController = surfaceController;
  }

  @protected
  void unregisterAxiSurfaceRegistration({required bool notify}) {
    _registeredAxiSurfaceController?.unregisterSurface(
      axiSurfaceOwner,
      notify: notify,
    );
    _registeredAxiSurfaceController = null;
  }

  @override
  void activate() {
    super.activate();
    syncAxiSurfaceRegistration(notify: false);
  }

  @override
  void deactivate() {
    unregisterAxiSurfaceRegistration(notify: false);
    super.deactivate();
  }

  @override
  void dispose() {
    unregisterAxiSurfaceRegistration(notify: false);
    super.dispose();
  }
}
