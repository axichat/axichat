// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

extension AxiFocusOwnership on FocusNode {
  FocusNode? get focusedControlInTree {
    var scope = nearestScope;
    while (scope != null && !scope.hasFocus) {
      scope = scope.enclosingScope;
    }
    var node = scope?.focusedChild;
    while (node is FocusScopeNode && node.focusedChild != null) {
      node = node.focusedChild;
    }
    return node;
  }
}

class AxiCollectionFocusController extends ChangeNotifier {
  _AxiCollectionFocusState? _owner;
  final Map<Object, ({FocusNode node, FocusNode subtree})> _items = {};
  List<Object> _itemKeys = const <Object>[];
  Map<Object, int> _itemIndexes = const {};
  Object? _currentItemKey;
  ({Object token, Object itemKey, FocusNode? origin})? _pendingReveal;
  Object? _restoreWhenRegistered;

  Object? get currentItemKey => _currentItemKey;

  bool get isAttached => _owner != null;

  void _notifyAttached() => notifyListeners();

  Future<bool> focusCurrent({bool reveal = true}) async {
    final owner = _owner;
    if (owner == null) return false;
    if (!reveal) return owner._requestEntryFocusWithoutReveal();
    final key = _entryItemKey;
    if (key != null && _items[key]?.node.context != null) return focusItem(key);
    owner._entryNode.requestFocus();
    return true;
  }

  List<Object> get itemKeys => _itemKeys;

  int? itemIndex(Object itemKey) => _itemIndexes[itemKey];

  List<int> get registeredItemIndexes =>
      [for (final key in _items.keys) ?_itemIndexes[key]]..sort();

  Object? _focusableFrom(int start, {required bool forward}) {
    final step = forward ? 1 : -1;
    for (
      var index = start;
      index >= 0 && index < _itemKeys.length;
      index += step
    ) {
      final key = _itemKeys[index];
      if (_items[key]?.node.canRequestFocus != false) return key;
    }
    return null;
  }

  Object? _nearestFocusable(int start, {required bool forward}) {
    final index = start.clamp(0, _itemKeys.length - 1);
    final preferred = _focusableFrom(index, forward: forward);
    if (preferred != null) return preferred;
    return _focusableFrom(forward ? index - 1 : index + 1, forward: !forward);
  }

  Object? get _entryItemKey {
    final current = _currentItemKey;
    if (current == null || _items[current]?.node.canRequestFocus != false) {
      return current;
    }
    final index = _itemIndexes[current];
    if (index == null) return null;
    return _nearestFocusable(index, forward: true);
  }

  Object? _visibleEntryItem({required bool forward}) {
    bool isVisible(Object key) {
      final node = _items[key]?.node;
      final context = node?.context;
      if (node == null ||
          !node.canRequestFocus ||
          context == null ||
          !context.mounted) {
        return false;
      }
      final render = context.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) {
        return false;
      }
      final viewport = RenderAbstractViewport.maybeOf(render);
      if (viewport == null) return true;
      final bounds = MatrixUtils.transformRect(
        render.getTransformTo(viewport),
        render.paintBounds,
      );
      return bounds.isFinite &&
          !bounds.isEmpty &&
          viewport.paintBounds.overlaps(bounds);
    }

    final current = _currentItemKey;
    if (current != null && isVisible(current)) return current;
    final indexes = registeredItemIndexes;
    for (final index in forward ? indexes : indexes.reversed) {
      final key = _itemKeys[index];
      if (isVisible(key)) return key;
    }
    return null;
  }

  bool get hasFocus => _owner?._entryNode.hasFocus == true;

  bool get hasPrimaryFocus =>
      _owner?._entryNode.hasPrimaryFocus == true ||
      _items.values.any((item) => item.node.hasPrimaryFocus);

  void traverseOutside(bool forward) => _traverseOutside(forward);

  FocusNode? itemFocusNode(Object itemKey) => _items[itemKey]?.node;

  BuildContext? itemContext(Object itemKey) => _items[itemKey]?.node.context;

  bool get hasPendingReveal => _pendingReveal != null;

  bool isFocusRequestCurrent(Object itemKey) {
    final owner = _owner;
    final request = _pendingReveal;
    return owner != null &&
        request != null &&
        request.itemKey == itemKey &&
        (_focusedControl(owner) == request.origin ||
            owner._entryWithoutReveal && owner._entryNode.hasPrimaryFocus);
  }

  FocusNode? _focusedControl(_AxiCollectionFocusState owner) {
    return owner._entryNode.focusedControlInTree;
  }

  Future<bool> focusItem(Object itemKey, {bool reveal = true}) async {
    final owner = _owner;
    if (owner == null || !_itemIndexes.containsKey(itemKey)) return false;
    if (reveal &&
        owner.widget.revealItem != null &&
        _items[itemKey] == null &&
        owner._entryNode.hasFocus &&
        !owner._entryNode.hasPrimaryFocus) {
      owner._requestEntryFocusWithoutReveal();
    }
    final origin = _focusedControl(owner);
    final request = (token: Object(), itemKey: itemKey, origin: origin);
    _pendingReveal = request;
    _restoreWhenRegistered = null;
    try {
      final revealItem = owner.widget.revealItem;
      if (reveal && revealItem != null && !await revealItem(itemKey)) {
        return false;
      }
      if (_pendingReveal != request ||
          _owner != owner ||
          !_itemIndexes.containsKey(itemKey) ||
          !isFocusRequestCurrent(itemKey)) {
        return false;
      }
      final node = _items[itemKey]?.node;
      if (node == null || node.context == null || !node.canRequestFocus) {
        return false;
      }
      if (reveal && revealItem == null) {
        await Scrollable.ensureVisible(node.context!);
      }
      if (_pendingReveal != request ||
          _owner != owner ||
          !isFocusRequestCurrent(itemKey)) {
        return false;
      }
      _setCurrent(itemKey);
      node.requestFocus();
      return true;
    } finally {
      if (_pendingReveal == request) _pendingReveal = null;
    }
  }

  void cancelPendingReveal() {
    _pendingReveal = null;
    _restoreWhenRegistered = null;
  }

  void _setCurrent(Object? key) {
    if (_currentItemKey == key) return;
    _currentItemKey = key;
    notifyListeners();
  }

  void _configure(List<Object> keys, {Object? initialItemKey}) {
    final indexes = {for (final (index, key) in keys.indexed) key: index};
    if (indexes.length != keys.length) {
      throw ArgumentError.value(keys, 'itemKeys', 'Keys must be unique.');
    }
    if (initialItemKey != null && !indexes.containsKey(initialItemKey)) {
      throw ArgumentError.value(initialItemKey, 'initialItemKey');
    }
    final currentKey = _currentItemKey;
    final oldIndex = _itemIndexes[currentKey];
    _itemIndexes = indexes;
    _itemKeys = List<Object>.unmodifiable(keys);
    final pendingKey = _pendingReveal?.itemKey;
    if (pendingKey != null && !indexes.containsKey(pendingKey)) {
      cancelPendingReveal();
    }
    if (currentKey != null && indexes.containsKey(currentKey)) return;
    cancelPendingReveal();
    final Object? next;
    if (keys.isEmpty) {
      next = null;
    } else if (oldIndex != null) {
      next = _nearestFocusable(oldIndex, forward: true);
    } else if (initialItemKey != null) {
      next = initialItemKey;
    } else {
      next = keys.first;
    }
    _setCurrent(next);
    final owner = _owner;
    if (owner == null ||
        !owner._entryNode.hasFocus ||
        owner._entryWithoutReveal) {
      return;
    }
    final focusedControl = _focusedControl(owner);
    if (focusedControl != owner._entryNode &&
        !_items.values.any(
          (item) =>
              item.subtree == focusedControl ||
              item.subtree.descendants.contains(focusedControl),
        )) {
      return;
    }
    if (next == null) {
      owner._entryNode.requestFocus();
    } else {
      final node = _items[next]?.node;
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
      } else {
        _restoreWhenRegistered = next;
      }
    }
  }

  void _register(Object key, FocusNode node, FocusNode subtree) {
    final existing = _items[key];
    if (existing != null && existing.node != node) {
      throw ArgumentError.value(key, 'itemKey', 'Item is already mounted.');
    }
    _items[key] = (node: node, subtree: subtree);
    if (_restoreWhenRegistered == key) {
      _restoreWhenRegistered = null;
      node.requestFocus();
    }
  }

  void _unregister(Object key, FocusNode node) {
    if (_items[key]?.node == node) _items.remove(key);
  }

  void _itemFocused(Object key) {
    cancelPendingReveal();
    if (_itemIndexes.containsKey(key)) _setCurrent(key);
  }

  void _traverseOutside(bool forward) {
    cancelPendingReveal();
    final owner = _owner;
    if (owner == null) return;
    final onTraverseOutside = owner.widget.onTraverseOutside;
    if (onTraverseOutside != null) {
      onTraverseOutside(forward);
    } else {
      owner._entryNode.descendantsAreTraversable = false;
      try {
        owner._entryNode.requestFocus();
        if (forward) {
          owner._entryNode.nextFocus();
        } else {
          owner._entryNode.previousFocus();
        }
      } finally {
        owner._entryNode.descendantsAreTraversable = true;
      }
    }
  }
}

class AxiCollectionFocus extends StatefulWidget {
  static void unfocus(BuildContext context) {
    final controller = context
        .getInheritedWidgetOfExactType<_AxiCollectionScope>()
        ?.controller;
    controller?.cancelPendingReveal();
    controller?._owner?._entryNode.unfocus();
  }

  const AxiCollectionFocus({
    super.key,
    required this.itemKeys,
    required this.child,
    this.controller,
    this.initialItemKey,
    this.axis = Axis.vertical,
    this.autofocus = false,
    this.revealItem,
    this.onUserScrollIntent,
    this.onPageScroll,
    this.onTraverseOutside,
    this.emptyLabel,
  }) : _sliver = false;

  const AxiCollectionFocus.sliver({
    super.key,
    required this.itemKeys,
    required this.child,
    this.controller,
    this.initialItemKey,
    this.axis = Axis.vertical,
    this.autofocus = false,
    this.revealItem,
    this.onUserScrollIntent,
    this.onPageScroll,
    this.onTraverseOutside,
    this.emptyLabel,
  }) : _sliver = true;

  final List<Object> itemKeys;
  final Widget child;
  final AxiCollectionFocusController? controller;
  final Object? initialItemKey;
  final Axis axis;
  final bool autofocus;
  final Future<bool> Function(Object itemKey)? revealItem;
  final VoidCallback? onUserScrollIntent;
  final ValueChanged<AxisDirection>? onPageScroll;
  final ValueChanged<bool>? onTraverseOutside;

  final String? emptyLabel;
  final bool _sliver;

  @override
  State<AxiCollectionFocus> createState() => _AxiCollectionFocusState();
}

class _AxiCollectionFocusState extends State<AxiCollectionFocus> {
  final FocusNode _entryNode = FocusNode(debugLabel: 'Collection entry');
  bool _entryWithoutReveal = false;
  late AxiCollectionFocusController _controller;

  @override
  void initState() {
    super.initState();
    _attachController();
    _entryNode.addListener(_focusChanged);
  }

  void _attachController() {
    _controller = widget.controller ?? AxiCollectionFocusController();
    if (_controller._owner != null) {
      throw StateError('A collection controller can only have one owner.');
    }
    _controller._owner = this;
    _controller._configure(
      widget.itemKeys,
      initialItemKey: widget.initialItemKey,
    );
    _controller._notifyAttached();
  }

  @override
  void didUpdateWidget(covariant AxiCollectionFocus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _controller
        ..cancelPendingReveal()
        .._owner = null;
      if (oldWidget.controller == null) _controller.dispose();
      _attachController();
    } else {
      _controller._configure(
        widget.itemKeys,
        initialItemKey: _controller.currentItemKey == null
            ? widget.initialItemKey
            : null,
      );
    }
  }

  bool _requestEntryFocusWithoutReveal() {
    if (!_entryNode.canRequestFocus) return false;
    _controller.cancelPendingReveal();
    _entryWithoutReveal = true;
    _entryNode.requestFocus();
    return true;
  }

  void _focusChanged() {
    if (!_entryNode.hasPrimaryFocus) _entryWithoutReveal = false;
    if (!_entryNode.hasFocus) {
      _controller.cancelPendingReveal();
    } else if (_entryNode.hasPrimaryFocus && !_entryWithoutReveal) {
      final key = _controller._entryItemKey;
      if (key != null) {
        unawaited(_controller.focusItem(key));
      }
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_controller.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      _controller._traverseOutside(!HardwareKeyboard.instance.isShiftPressed);
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.pageUp ||
        event.logicalKey == LogicalKeyboardKey.pageDown) {
      widget.onUserScrollIntent?.call();
      widget.onPageScroll?.call(
        event.logicalKey == LogicalKeyboardKey.pageUp
            ? AxisDirection.up
            : AxisDirection.down,
      );
      return KeyEventResult.ignored;
    }
    final keys = _controller._itemKeys;
    if (keys.isEmpty) return KeyEventResult.ignored;
    final forwardKey = widget.axis == Axis.vertical
        ? LogicalKeyboardKey.arrowDown
        : Directionality.of(context) == TextDirection.ltr
        ? LogicalKeyboardKey.arrowRight
        : LogicalKeyboardKey.arrowLeft;
    final backwardKey = widget.axis == Axis.vertical
        ? LogicalKeyboardKey.arrowUp
        : Directionality.of(context) == TextDirection.ltr
        ? LogicalKeyboardKey.arrowLeft
        : LogicalKeyboardKey.arrowRight;
    if (_entryWithoutReveal &&
        !_controller.hasPendingReveal &&
        (event.logicalKey == forwardKey || event.logicalKey == backwardKey)) {
      final key = _controller._visibleEntryItem(
        forward: event.logicalKey == forwardKey,
      );
      if (key != null) {
        unawaited(_controller.focusItem(key, reveal: false));
      } else {
        final direction = switch (event.logicalKey) {
          LogicalKeyboardKey.arrowUp => AxisDirection.up,
          LogicalKeyboardKey.arrowDown => AxisDirection.down,
          LogicalKeyboardKey.arrowLeft => AxisDirection.left,
          _ => AxisDirection.right,
        };
        widget.onUserScrollIntent?.call();
        Actions.maybeInvoke(context, ScrollIntent(direction: direction));
      }
      return KeyEventResult.handled;
    }
    final Object? target;
    if (event.logicalKey == LogicalKeyboardKey.home) {
      target = _controller._focusableFrom(0, forward: true);
    } else if (event.logicalKey == LogicalKeyboardKey.end) {
      target = _controller._focusableFrom(keys.length - 1, forward: false);
    } else if (event.logicalKey == forwardKey ||
        event.logicalKey == backwardKey) {
      final currentKey = switch (_controller._pendingReveal) {
        null => _controller.currentItemKey,
        final request => request.itemKey,
      };
      final index = _controller._itemIndexes[currentKey] ?? -1;
      final forward = event.logicalKey == forwardKey;
      target = _controller._nearestFocusable(
        forward ? index + 1 : index - 1,
        forward: forward,
      );
    } else {
      return KeyEventResult.ignored;
    }
    if (target == null) return KeyEventResult.ignored;
    widget.onUserScrollIntent?.call();
    unawaited(_controller.focusItem(target));
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _controller
      ..cancelPendingReveal()
      .._owner = null;
    if (widget.controller == null) _controller.dispose();
    _entryNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AxiCollectionScope(
    controller: _controller,
    child: Focus(
      focusNode: _entryNode,
      skipTraversal: false,
      autofocus: widget.autofocus,
      includeSemantics: false,
      onKeyEvent: _handleKeyEvent,
      child: widget._sliver
          ? AnimatedBuilder(
              animation: _entryNode,
              builder: (_, child) => SliverSemantics(
                label: widget.itemKeys.isEmpty ? widget.emptyLabel : null,
                focusable: widget.itemKeys.isEmpty ? true : null,
                focused: widget.itemKeys.isEmpty
                    ? _entryNode.hasPrimaryFocus
                    : null,
                onFocus: widget.itemKeys.isEmpty
                    ? _entryNode.requestFocus
                    : null,
                sliver: child!,
              ),
              child: widget.child,
            )
          : AnimatedBuilder(
              animation: _entryNode,
              builder: (_, child) => Semantics(
                label: widget.itemKeys.isEmpty ? widget.emptyLabel : null,
                focusable: widget.itemKeys.isEmpty ? true : null,
                focused: widget.itemKeys.isEmpty
                    ? _entryNode.hasPrimaryFocus
                    : null,
                onFocus: widget.itemKeys.isEmpty
                    ? _entryNode.requestFocus
                    : null,
                child: child,
              ),
              child: widget.child,
            ),
    ),
  );
}

class _AxiCollectionScope extends InheritedWidget {
  const _AxiCollectionScope({required this.controller, required super.child});

  final AxiCollectionFocusController controller;

  @override
  bool updateShouldNotify(_AxiCollectionScope oldWidget) =>
      oldWidget.controller != controller;
}

class AxiCollectionItem extends StatefulWidget {
  const AxiCollectionItem({
    super.key,
    required this.itemKey,
    required this.builder,
    this.traverseChildren = false,
  });

  final Object itemKey;
  final Widget Function(BuildContext context, FocusNode focusNode) builder;
  final bool traverseChildren;

  @override
  State<AxiCollectionItem> createState() => _AxiCollectionItemState();
}

class _AxiCollectionItemState extends State<AxiCollectionItem>
    with AutomaticKeepAliveClientMixin<AxiCollectionItem> {
  final FocusNode _focusNode = FocusNode(skipTraversal: true);
  final FocusNode _childFocusNode = FocusNode(canRequestFocus: false);
  AxiCollectionFocusController? _controller;

  @override
  bool get wantKeepAlive => _childFocusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_focusChanged);
    _childFocusNode.addListener(_focusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context
        .dependOnInheritedWidgetOfExactType<_AxiCollectionScope>();
    if (scope == null) {
      throw StateError('AxiCollectionItem requires AxiCollectionFocus.');
    }
    if (_controller != scope.controller) {
      _controller?._unregister(widget.itemKey, _focusNode);
      _controller = scope.controller;
      _controller!._register(widget.itemKey, _focusNode, _childFocusNode);
    }
  }

  @override
  void didUpdateWidget(covariant AxiCollectionItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemKey != widget.itemKey) {
      _controller!._unregister(oldWidget.itemKey, _focusNode);
      _controller!._register(widget.itemKey, _focusNode, _childFocusNode);
    }
  }

  void _focusChanged() {
    updateKeepAlive();
    if (_childFocusNode.hasFocus) _controller?._itemFocused(widget.itemKey);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.traverseChildren &&
        _focusNode.hasPrimaryFocus &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.tab &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        _childFocusNode.traversalDescendants.isNotEmpty) {
      _focusNode.nextFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void deactivate() {
    _controller?._unregister(widget.itemKey, _focusNode);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _controller?._register(widget.itemKey, _focusNode, _childFocusNode);
  }

  @override
  void dispose() {
    _controller?._unregister(widget.itemKey, _focusNode);
    _focusNode.dispose();
    _childFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return AnimatedBuilder(
      animation: _controller!,
      builder: (_, child) => ExcludeFocusTraversal(
        excluding:
            !widget.traverseChildren ||
            _controller!.currentItemKey != widget.itemKey,
        child: child!,
      ),
      child: Focus(
        focusNode: _childFocusNode,
        includeSemantics: false,
        onKeyEvent: _handleKeyEvent,
        child: widget.builder(context, _focusNode),
      ),
    );
  }
}
