// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:ui';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiPopoverController extends ShadPopoverController {
  AxiPopoverController({super.isOpen}) {
    if (_instances.isEmpty) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_trackPointer);
    }
    _instances.add(this);
  }

  static final Set<AxiPopoverController> _instances = <AxiPopoverController>{};
  static final Set<int> _activePointers = <int>{};

  final Set<int> _openingPointers = <int>{};

  static void _trackPointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      _activePointers.add(event.pointer);
      return;
    }
    if (event is! PointerUpEvent && event is! PointerCancelEvent) {
      return;
    }
    _activePointers.remove(event.pointer);
    for (final AxiPopoverController controller in _instances.toList()) {
      controller._openingPointers.remove(event.pointer);
    }
  }

  @override
  void show() {
    if (isOpen) {
      return;
    }
    _openingPointers
      ..clear()
      ..addAll(_activePointers);
    super.show();
  }

  void showForPointer(int pointer) {
    _openingPointers
      ..clear()
      ..add(pointer);
    if (isOpen) {
      return;
    }
    super.show();
  }

  bool openedBy(int pointer) => _openingPointers.contains(pointer);

  void hideForDetachedOwner() {
    if (isOpen) {
      super.hide();
    }
  }

  @override
  void toggle() {
    if (isOpen && _openingPointers.isNotEmpty) {
      return;
    }
    super.toggle();
  }

  @override
  void dispose() {
    _instances.remove(this);
    _openingPointers.clear();
    if (_instances.isEmpty) {
      _activePointers.clear();
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackPointer);
    }
    super.dispose();
  }
}

final class _AxiTapRegionGroups extends StatelessWidget {
  const _AxiTapRegionGroups({
    required this.child,
    required this.groupIds,
    this.onTapOutside,
  });

  final Widget child;
  final List<Object> groupIds;
  final TapRegionCallback? onTapOutside;

  @override
  Widget build(BuildContext context) {
    final groups = groupIds.toSet().toList(growable: false);
    Widget result = child;
    for (int index = groups.length - 1; index >= 0; index--) {
      result = TapRegion(
        groupId: groups[index],
        behavior: HitTestBehavior.opaque,
        onTapOutside: index == groups.length - 1 ? onTapOutside : null,
        child: result,
      );
    }
    return result;
  }
}

class AxiPopover extends StatefulWidget {
  const AxiPopover({
    super.key,
    required this.child,
    required this.popover,
    required this.controller,
    this.closeOnTapOutside = true,
    this.onTapOutside,
    this.focusNode,
    this.anchor,
    this.shadows,
    this.padding,
    this.decoration,
    this.filter,
    this.reverseDuration,
    this.groupId,
    this.areaGroupId,
    this.useSameGroupIdForChild = true,
  });

  final WidgetBuilder popover;
  final Widget child;
  final AxiPopoverController controller;
  final bool closeOnTapOutside;
  final VoidCallback? onTapOutside;
  final FocusNode? focusNode;
  final ShadAnchorBase? anchor;
  final List<BoxShadow>? shadows;
  final EdgeInsetsGeometry? padding;
  final ShadDecoration? decoration;
  final ImageFilter? filter;
  final Duration? reverseDuration;
  final Object? groupId;
  final Object? areaGroupId;
  final bool useSameGroupIdForChild;

  @override
  State<AxiPopover> createState() => _AxiPopoverState();
}

final class _AxiPopoverState extends State<AxiPopover>
    with AxiSurfaceRegistration<AxiPopover> {
  final Object _surfaceGroupId = Object();
  final FocusScopeNode _popoverFocusScopeNode = FocusScopeNode(
    debugLabel: 'Axi popover',
  );
  final Map<int, _AxiOutsideTouchTapGestureRecognizer>
  _outsideTouchRecognizers = <int, _AxiOutsideTouchTapGestureRecognizer>{};

  @override
  bool get isAxiSurfaceOpen => widget.controller.isOpen;

  @override
  VoidCallback get onAxiSurfaceDismiss => widget.controller.hide;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncAxiSurfaceRegistration(notify: false);
  }

  @override
  void didUpdateWidget(covariant AxiPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      oldWidget.controller.hideForDetachedOwner();
      widget.controller.addListener(_handleControllerChanged);
    }
    syncAxiSurfaceRegistration();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    widget.controller.hideForDetachedOwner();
    _popoverFocusScopeNode.dispose();
    for (final recognizer in _outsideTouchRecognizers.values) {
      recognizer.dispose();
    }
    _outsideTouchRecognizers.clear();
    super.dispose();
  }

  void _handleControllerChanged() {
    if (!mounted) {
      return;
    }
    syncAxiSurfaceRegistration();
    setState(() {});
  }

  Object get _groupId => widget.groupId ?? _surfaceGroupId;

  void _handleTapOutside(PointerDownEvent event) {
    if (!widget.controller.isOpen ||
        widget.controller.openedBy(event.pointer)) {
      return;
    }
    if (event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.trackpad) {
      _dismissFromOutside();
      return;
    }
    if (_outsideTouchRecognizers.containsKey(event.pointer)) {
      return;
    }
    late final _AxiOutsideTouchTapGestureRecognizer recognizer;
    recognizer = _AxiOutsideTouchTapGestureRecognizer(
      onTap: _dismissFromOutside,
      onFinished: () {
        _outsideTouchRecognizers.remove(event.pointer)?.dispose();
      },
    );
    _outsideTouchRecognizers[event.pointer] = recognizer;
    recognizer.addPointer(event);
  }

  void _dismissFromOutside() {
    if (!widget.controller.isOpen) {
      return;
    }
    widget.controller.hide();
    widget.onTapOutside?.call();
  }

  KeyEventResult _handlePopoverKeyEvent(FocusNode node, KeyEvent event) {
    if (!widget.controller.isOpen || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final TraversalDirection? direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      _ => null,
    };
    if (direction == null) {
      return KeyEventResult.ignored;
    }
    final primaryFocus = FocusManager.instance.primaryFocus;
    final candidates = _popoverFocusScopeNode.traversalDescendants
        .where(
          (candidate) =>
              !identical(candidate, primaryFocus) &&
              candidate.canRequestFocus &&
              !candidate.skipTraversal,
        )
        .toList(growable: false);
    if (candidates.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (direction == TraversalDirection.down) {
      candidates.first.requestFocus();
    } else {
      candidates.last.requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final effects = fadeScaleEffectsFor(context);
    final List<Object> ancestorGroupIds =
        _AxiTransientSurfaceScope.maybeOf(context)?.groupIds ??
        const <Object>[];
    final List<Object> surfaceGroupIds = <Object>[
      ...ancestorGroupIds,
      _groupId,
    ];
    final bool shouldWrapSurface =
        widget.padding == null &&
        widget.decoration == null &&
        widget.shadows == null;
    Widget resolvedPopoverBuilder(BuildContext popoverContext) {
      Widget built = FocusScope(
        node: _popoverFocusScopeNode,
        child: _AxiTransientSurfaceScope(
          groupIds: surfaceGroupIds,
          child: Builder(builder: widget.popover),
        ),
      );
      if (!shouldWrapSurface) {
        return _AxiTapRegionGroups(
          groupIds: surfaceGroupIds,
          onTapOutside: widget.closeOnTapOutside ? _handleTapOutside : null,
          child: built,
        );
      }
      built = AxiModalSurface(
        backgroundColor: context.colorScheme.popover,
        borderColor: context.colorScheme.border,
        padding: EdgeInsets.all(context.spacing.m),
        child: built,
      );
      return _AxiTapRegionGroups(
        groupIds: surfaceGroupIds,
        onTapOutside: widget.closeOnTapOutside ? _handleTapOutside : null,
        child: built,
      );
    }

    final List<Object> childGroupIds = widget.useSameGroupIdForChild
        ? surfaceGroupIds
        : ancestorGroupIds;
    Widget popoverWidget = ShadPopover(
      popover: resolvedPopoverBuilder,
      controller: widget.controller,
      closeOnTapOutside: false,
      focusNode: widget.focusNode,
      anchor: widget.anchor,
      effects: effects,
      shadows: shouldWrapSurface ? const <BoxShadow>[] : widget.shadows,
      padding: shouldWrapSurface ? EdgeInsets.zero : widget.padding,
      decoration: shouldWrapSurface
          ? const ShadDecoration()
          : widget.decoration,
      filter: widget.filter,
      reverseDuration: widget.reverseDuration,
      groupId: _groupId,
      areaGroupId: widget.areaGroupId,
      useSameGroupIdForChild: false,
      child: _AxiTapRegionGroups(groupIds: childGroupIds, child: widget.child),
    );
    if (widget.controller.isOpen) {
      popoverWidget = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _handlePopoverKeyEvent,
        child: popoverWidget,
      );
    }
    if (AxiSurfaceScope.maybeControllerOf(context) != null) {
      return popoverWidget;
    }
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final canPop = !widget.controller.isOpen;
        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || canPop) {
              return;
            }
            widget.controller.hide();
          },
          child: popoverWidget,
        );
      },
    );
  }
}

final class _AxiTransientSurfaceScope extends InheritedWidget {
  const _AxiTransientSurfaceScope({
    required this.groupIds,
    required super.child,
  });

  final List<Object> groupIds;

  static _AxiTransientSurfaceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AxiTransientSurfaceScope>();

  @override
  bool updateShouldNotify(_AxiTransientSurfaceScope oldWidget) =>
      !identical(groupIds, oldWidget.groupIds);
}

final class _AxiOutsideTouchTapGestureRecognizer
    extends OneSequenceGestureRecognizer {
  _AxiOutsideTouchTapGestureRecognizer({
    required this.onTap,
    required this.onFinished,
  });

  final VoidCallback onTap;
  final VoidCallback onFinished;

  Offset? _initialPosition;
  PointerDeviceKind _pointerKind = PointerDeviceKind.unknown;
  bool _accepted = false;
  bool _tapPending = false;
  bool _finished = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _initialPosition = event.position;
    _pointerKind = event.kind;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    final Offset? initialPosition = _initialPosition;
    if (event is PointerMoveEvent && initialPosition != null) {
      final double hitSlop = computeHitSlop(_pointerKind, gestureSettings);
      if ((event.position - initialPosition).distanceSquared >
          hitSlop * hitSlop) {
        stopTrackingPointer(event.pointer);
        resolvePointer(event.pointer, GestureDisposition.rejected);
        return;
      }
    }
    if (event is PointerUpEvent) {
      _tapPending = true;
      stopTrackingPointer(event.pointer);
      resolvePointer(event.pointer, GestureDisposition.accepted);
      if (_accepted) {
        _completeTap();
      }
      return;
    }
    if (event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
      resolvePointer(event.pointer, GestureDisposition.rejected);
    }
  }

  @override
  void acceptGesture(int pointer) {
    _accepted = true;
    if (_tapPending) {
      _completeTap();
    }
  }

  @override
  void rejectGesture(int pointer) {
    _finish();
  }

  void _completeTap() {
    if (_finished) {
      return;
    }
    invokeCallback<void>('onTap', onTap);
    _finish();
  }

  void _finish() {
    if (_finished) {
      return;
    }
    _finished = true;
    onFinished();
  }

  @override
  void dispose() {
    _finished = true;
    super.dispose();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'outside touch tap';
}
