// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:ui';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_popover.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiContextMenu extends StatelessWidget {
  const AxiContextMenu({
    super.key,
    required this.child,
    required this.items,
    required this.controller,
    this.anchor,
    this.constraints,
    this.padding,
    this.groupId,
    this.shadows,
    this.decoration,
    this.filter,
    this.onDismissedOutside,
    this.popoverReverseDuration,
  });

  final Widget child;
  final List<Widget> items;
  final AxiPopoverController controller;
  final ShadGlobalAnchor? anchor;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? padding;
  final Object? groupId;
  final List<BoxShadow>? shadows;
  final ShadDecoration? decoration;
  final ImageFilter? filter;
  final VoidCallback? onDismissedOutside;
  final Duration? popoverReverseDuration;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return child;
    return AxiPopover(
      controller: controller,
      anchor: anchor ?? const ShadAnchorAuto(),
      scrollableMenu: true,
      closeOnTapOutside: true,
      onTapOutside: onDismissedOutside,
      padding: padding ?? EdgeInsets.zero,
      shadows: shadows ?? const <BoxShadow>[],
      decoration: decoration ?? ShadDecoration.none,
      filter: filter,
      areaGroupId: groupId,
      useSameGroupIdForChild: false,
      reverseDuration: popoverReverseDuration,
      popover: (context) {
        final focusPolicy = AxiMenuDismissScope.maybeOf(context);
        Widget popover;
        if (items.length == 1 && items.single is AxiMenu) {
          popover = items.single;
        } else if (items.every((item) => item is AxiMenuItem)) {
          popover = AxiMenu(
            actions: <AxiMenuAction>[
              for (final item in items.whereType<AxiMenuItem>()) item.action,
            ],
          );
        } else {
          popover = _AxiContextMenuItems(items: items);
        }
        if (constraints != null) {
          popover = ConstrainedBox(constraints: constraints!, child: popover);
        }
        return AxiMenuDismissScope(
          dismiss: controller.hide,
          onTraverseOutside: controller.traverseOutside,
          autofocus: focusPolicy?.autofocus ?? false,
          revealWithinMenu: true,
          requestFocus: focusPolicy?.requestFocus ?? true,
          child: ShadMouseArea(groupId: groupId, child: popover),
        );
      },
      child: ShadMouseArea(groupId: groupId, child: child),
    );
  }
}

class _AxiContextMenuItems extends StatefulWidget {
  const _AxiContextMenuItems({required this.items});

  final List<Widget> items;

  @override
  State<_AxiContextMenuItems> createState() => _AxiContextMenuItemsState();
}

class _AxiContextMenuItemsState extends State<_AxiContextMenuItems> {
  final FocusNode _scopeNode = FocusNode(
    debugLabel: 'AxiContextMenuScope',
    skipTraversal: true,
  );
  final Map<Object, ({AxiMenuAction action, FocusNode node})> _items = {};

  @override
  void initState() {
    super.initState();
    _scopeNode.addListener(_focusChanged);
  }

  List<FocusNode> _orderedNodes(Iterable<FocusNode> nodes) =>
      ReadingOrderTraversalPolicy()
          .sortDescendants(
            nodes.where((node) {
              final renderObject = node.context?.findRenderObject();
              return node.canRequestFocus &&
                  renderObject is RenderBox &&
                  renderObject.attached &&
                  renderObject.hasSize;
            }),
            _scopeNode,
          )
          .toList();

  List<FocusNode> _orderedItemNodes() => _orderedNodes(
    _items.values
        .where((item) => item.action.canRequestFocus)
        .map((item) => item.node),
  );

  FocusNode? _replacementFor(FocusNode node) {
    final nodes = _orderedItemNodes();
    final index = nodes.indexOf(node);
    if (index < 0) return null;
    if (nodes.length == 1) return _scopeNode;
    return index + 1 < nodes.length ? nodes[index + 1] : nodes[index - 1];
  }

  void _registerItem(AxiMenuAction action, FocusNode node) {
    final existing = _items[action.key];
    if (existing != null && existing.node != node) {
      throw ArgumentError.value(
        action.key,
        'key',
        'Menu action is already mounted.',
      );
    }
    if (existing != null &&
        existing.node.hasFocus &&
        existing.action.canRequestFocus &&
        !action.canRequestFocus) {
      (_replacementFor(node) ?? _scopeNode).requestFocus();
    }
    _items[action.key] = (action: action, node: node);
  }

  void _unregisterItem(Object key, FocusNode node) {
    if (_items[key]?.node != node) return;
    if (!mounted || !node.hasFocus || _scopeNode.context == null) {
      _items.remove(key);
      return;
    }
    final replacement = _replacementFor(node);
    _items.remove(key);
    replacement?.requestFocus();
  }

  void _focusChanged() {
    if (!_scopeNode.hasPrimaryFocus) return;
    final nodes = _orderedNodes(_scopeNode.traversalDescendants);
    if (nodes.isNotEmpty) nodes.first.requestFocus();
  }

  @override
  void dispose() {
    _scopeNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final nodes = _orderedItemNodes();
    final index = nodes.indexWhere((item) => item.hasPrimaryFocus);
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      final onTraverseOutside = AxiMenuDismissScope.maybeOf(
        context,
      )?.onTraverseOutside;
      if (onTraverseOutside == null) return KeyEventResult.ignored;
      final forward = !HardwareKeyboard.instance.isShiftPressed;
      final descendants = _orderedNodes(_scopeNode.traversalDescendants);
      if (index >= 0 ||
          descendants.isEmpty ||
          (forward ? descendants.last : descendants.first).hasPrimaryFocus) {
        onTraverseOutside(forward);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (index < 0 || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final int target;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      target = index < nodes.length - 1 ? index + 1 : index;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      target = index > 0 ? index - 1 : index;
    } else if (event.logicalKey == LogicalKeyboardKey.home) {
      target = 0;
    } else if (event.logicalKey == LogicalKeyboardKey.end) {
      target = nodes.length - 1;
    } else {
      return KeyEventResult.ignored;
    }
    nodes[target].requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: context.sizing.menuMinWidth,
        maxWidth: context.sizing.menuMaxWidth,
      ),
      child: IntrinsicWidth(
        child: AxiModalSurface(
          padding: .all(context.spacing.xs),
          backgroundColor: context.colorScheme.popover,
          borderColor: context.colorScheme.border,
          child: AxiMenuItemFocusScope(
            register: _registerItem,
            unregister: _unregisterItem,
            child: Focus(
              focusNode: _scopeNode,
              autofocus: true,
              onKeyEvent: _handleKeyEvent,
              child: FocusTraversalGroup(
                policy: ReadingOrderTraversalPolicy(),
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .start,
                  children: [
                    for (final item in widget.items)
                      if (item is AxiMenuItem)
                        AxiMenuItem(
                          key: ValueKey(item.action.key),
                          action: item.action,
                          focusNode: item.focusNode,
                          autofocus: item.autofocus,
                        )
                      else
                        item,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AxiContextMenuRegion extends StatefulWidget {
  const AxiContextMenuRegion({
    super.key,
    required this.child,
    required this.items,
    this.secondaryTapEnabled = true,
    this.groupId,
    this.controller,
    this.longPressEnabled,
    this.onMenuVisibilityChanged,
  });

  final Widget child;

  final bool secondaryTapEnabled;
  final List<Widget> items;
  final Object? groupId;
  final AxiPopoverController? controller;
  final bool? longPressEnabled;
  final ValueChanged<bool>? onMenuVisibilityChanged;

  static VoidCallback? claimSecondaryTap(
    BuildContext context,
    PointerDownEvent event,
  ) {
    if (event.buttons & kSecondaryButton == 0) return null;
    final region = context
        .findAncestorStateOfType<_AxiContextMenuRegionState>();
    if (region == null || !region.widget.secondaryTapEnabled) return null;
    region._claimedPointer = event.pointer;
    return () {
      if (region._claimedPointer == event.pointer) {
        region._showAtOffset(event.position);
      }
    };
  }

  @override
  State<AxiContextMenuRegion> createState() => _AxiContextMenuRegionState();
}

class AxiActionContextMenuRegion extends StatelessWidget {
  const AxiActionContextMenuRegion({
    super.key,
    required this.child,
    required this.actions,
    this.secondaryTapEnabled = true,
    this.groupId,
    this.controller,
    this.longPressEnabled,
    this.onMenuVisibilityChanged,
  });

  final Widget child;
  final bool secondaryTapEnabled;
  final List<AxiMenuAction> actions;
  final Object? groupId;
  final AxiPopoverController? controller;
  final bool? longPressEnabled;
  final ValueChanged<bool>? onMenuVisibilityChanged;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return child;
    return AxiContextMenuRegion(
      secondaryTapEnabled: secondaryTapEnabled,
      controller: controller,
      groupId: groupId,
      longPressEnabled: longPressEnabled,
      onMenuVisibilityChanged: onMenuVisibilityChanged,
      items: [AxiMenu(actions: actions)],
      child: child,
    );
  }
}

class _AxiContextMenuRegionState extends State<AxiContextMenuRegion> {
  static final Object _defaultMenuGroupId = Object();
  static final Map<Object, _AxiContextMenuRegionState> _openMenuByGroup =
      <Object, _AxiContextMenuRegionState>{};

  AxiPopoverController? _controller;
  AxiPopoverController? _attachedController;
  AxiPopoverController get controller =>
      widget.controller ?? (_controller ??= AxiPopoverController());

  ShadGlobalAnchor? _anchor;
  int? _pendingOpeningPointer;
  int? _pendingSecondaryPointer;
  int? _claimedPointer;
  final bool _isContextMenuAlreadyDisabled =
      kIsWeb && !BrowserContextMenu.enabled;
  var _controllerOpen = false;
  Object get _menuGroupId => widget.groupId ?? _defaultMenuGroupId;

  @override
  void initState() {
    super.initState();
    _attachControllerListener();
  }

  @override
  void didUpdateWidget(covariant AxiContextMenuRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId) {
      _unregisterMenuGroup(oldWidget.groupId ?? _defaultMenuGroupId);
      if (_controllerOpen) {
        _closeOpenMenuForCurrentGroup();
        _openMenuByGroup[_menuGroupId] = this;
      }
    }
    if (oldWidget.controller != widget.controller) {
      _attachControllerListener(force: true);
    } else {
      _attachControllerListener();
    }
  }

  @override
  void dispose() {
    _attachedController?.hideForDetachedOwner();
    _unregisterMenuGroup(_menuGroupId);
    _attachedController?.removeListener(_handleControllerChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _showAtOffset(Offset offset) {
    if (!mounted || !widget.secondaryTapEnabled || widget.items.isEmpty) return;
    _closeOpenMenuForCurrentGroup();
    setState(() {
      _anchor = ShadGlobalAnchor(offset);
    });
    final openingPointer = _pendingOpeningPointer;
    if (openingPointer == null) {
      controller.show();
    } else {
      controller.showForPointer(openingPointer);
    }
  }

  void _showAnchoredToChild() {
    if (!mounted || widget.items.isEmpty) return;
    _closeOpenMenuForCurrentGroup();
    setState(() {
      _anchor = null;
    });
    controller.show();
  }

  Future<void> _handlePointerDown(
    PointerDownEvent event, {
    required bool isWindows,
  }) async {
    if (_claimedPointer == event.pointer) return;
    _claimedPointer = null;
    _pendingOpeningPointer = event.pointer;
    if (!widget.secondaryTapEnabled || event.buttons & kSecondaryButton == 0) {
      return;
    }
    _pendingSecondaryPointer = event.pointer;
    if (kIsWeb && !_isContextMenuAlreadyDisabled) {
      await BrowserContextMenu.disableContextMenu();
    }
    if (!mounted || _pendingSecondaryPointer != event.pointer) {
      if (kIsWeb && !_isContextMenuAlreadyDisabled) {
        await BrowserContextMenu.enableContextMenu();
      }
      return;
    }
    if (!isWindows) {
      _showAtOffset(event.position);
    }
  }

  Future<void> _handlePointerUp(
    PointerUpEvent event, {
    required bool isWindows,
  }) async {
    final openedWithSecondaryButton = _pendingSecondaryPointer == event.pointer;
    if (_pendingOpeningPointer == event.pointer) {
      _pendingOpeningPointer = null;
    }
    if (!openedWithSecondaryButton) {
      return;
    }
    _pendingSecondaryPointer = null;
    if (mounted && isWindows) {
      _showAtOffset(event.position);
      await Future<void>.delayed(Duration.zero);
    }
    if (kIsWeb && !_isContextMenuAlreadyDisabled) {
      await BrowserContextMenu.enableContextMenu();
    }
  }

  Future<void> _handlePointerCancel(PointerCancelEvent event) async {
    if (_claimedPointer == event.pointer) _claimedPointer = null;
    if (_pendingOpeningPointer == event.pointer) {
      _pendingOpeningPointer = null;
    }
    if (_pendingSecondaryPointer != event.pointer) {
      return;
    }
    _pendingSecondaryPointer = null;
    if (kIsWeb && !_isContextMenuAlreadyDisabled) {
      await BrowserContextMenu.enableContextMenu();
    }
  }

  void _attachControllerListener({bool force = false}) {
    final current = controller;
    if (!force && identical(current, _attachedController)) return;
    _attachedController?.removeListener(_handleControllerChanged);
    _attachedController = current;
    _attachedController?.addListener(_handleControllerChanged);
    _reconcileControllerState();
  }

  void _reconcileControllerState() {
    if (_attachedController!.isOpen && !_controllerOpen) {
      _closeOpenMenuForCurrentGroup();
    }
    _updateOpenState(_attachedController!.isOpen);
  }

  void _handleControllerChanged() {
    if (controller.isOpen && !_controllerOpen) {
      _closeOpenMenuForCurrentGroup();
    }
    _updateOpenState(controller.isOpen);
  }

  void _updateOpenState(bool open) {
    if (_controllerOpen == open) return;
    _controllerOpen = open;
    if (open) {
      ContextMenuController.removeAny();
      _openMenuByGroup[_menuGroupId] = this;
    } else {
      _unregisterMenuGroup(_menuGroupId);
    }
    widget.onMenuVisibilityChanged?.call(open);
  }

  void _closeOpenMenuForCurrentGroup() {
    final existing = _openMenuByGroup[_menuGroupId];
    if (existing == null) {
      return;
    }
    if (!existing.mounted) {
      _openMenuByGroup.remove(_menuGroupId);
      return;
    }
    if (!identical(existing, this)) {
      existing.controller.hide();
    }
  }

  void _unregisterMenuGroup(Object groupId) {
    if (identical(_openMenuByGroup[groupId], this)) {
      _openMenuByGroup.remove(groupId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return widget.child;
    }

    final platform = defaultTargetPlatform;
    final effectiveLongPressEnabled =
        widget.longPressEnabled ??
        (platform == TargetPlatform.android || platform == TargetPlatform.iOS);

    final isWindows = platform == TargetPlatform.windows;

    final menu = AxiContextMenu(
      key: ObjectKey(controller),
      anchor: _anchor,
      controller: controller,
      items: widget.items,
      groupId: widget.groupId,
      popoverReverseDuration: Duration.zero,
      child: Listener(
        onPointerDown: (event) async {
          await _handlePointerDown(event, isWindows: isWindows);
        },
        onPointerUp: (event) async {
          await _handlePointerUp(event, isWindows: isWindows);
        },
        onPointerCancel: (event) async {
          await _handlePointerCancel(event);
        },
        child: ShadGestureDetector(
          excludeFromSemantics: true,
          onLongPress: effectiveLongPressEnabled ? _showAnchoredToChild : null,
          child: widget.child,
        ),
      ),
    );
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.contextMenu):
            _ShowAxiContextMenuIntent(),
        SingleActivator(LogicalKeyboardKey.f10, shift: true):
            _ShowAxiContextMenuIntent(),
      },
      child: Actions(
        actions: {
          _ShowAxiContextMenuIntent: CallbackAction<_ShowAxiContextMenuIntent>(
            onInvoke: (_) {
              _showAnchoredToChild();
              return null;
            },
          ),
        },
        child: Semantics(
          onLongPress: effectiveLongPressEnabled ? _showAnchoredToChild : null,
          customSemanticsActions: {
            CustomSemanticsAction(label: context.l10n.commonMoreOptions):
                _showAnchoredToChild,
          },
          child: menu,
        ),
      ),
    );
  }
}

class _ShowAxiContextMenuIntent extends Intent {
  const _ShowAxiContextMenuIntent();
}
