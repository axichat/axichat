// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;
import 'dart:ui';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_popover.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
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
    this.onHoverArea,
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
  final ShadAnchorBase? anchor;
  final BoxConstraints? constraints;
  final ValueChanged<bool>? onHoverArea;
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
      anchor: anchor,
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
        Widget popover;
        if (items.length == 1 && items.single is AxiMenu) {
          popover = items.single;
        } else {
          popover = _AxiContextMenuItems(items: items);
        }
        if (constraints != null) {
          popover = ConstrainedBox(constraints: constraints!, child: popover);
        }
        return AxiMenuDismissScope(
          dismiss: controller.hide,
          child: ShadMouseArea(
            groupId: groupId,
            onEnter: (_) => onHoverArea?.call(true),
            onExit: (_) => onHoverArea?.call(false),
            child: popover,
          ),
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
  late final FocusNode _scopeNode;
  late List<FocusNode> _itemFocusNodes;

  @override
  void initState() {
    super.initState();
    _scopeNode = FocusNode(debugLabel: 'AxiContextMenuScope');
    _itemFocusNodes = _createItemFocusNodes();
  }

  @override
  void didUpdateWidget(covariant _AxiContextMenuItems oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      for (final FocusNode node in _itemFocusNodes) {
        node.dispose();
      }
      _itemFocusNodes = _createItemFocusNodes();
    }
  }

  @override
  void dispose() {
    _scopeNode.dispose();
    for (final FocusNode node in _itemFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  List<FocusNode> _createItemFocusNodes() => List<FocusNode>.generate(
    widget.items.length,
    (index) => FocusNode(debugLabel: 'AxiContextMenuItem:$index'),
  );

  int? get _firstFocusableDirectItemIndex {
    for (int index = 0; index < widget.items.length; index += 1) {
      if (widget.items[index] case final AxiMenuItem item
          when item.action.enabled && item.action.onPressed != null) {
        return index;
      }
    }
    return null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!node.hasPrimaryFocus || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final List<FocusNode> descendants = <FocusNode>[
      for (int index = 0; index < widget.items.length; index += 1)
        if (widget.items[index] case final AxiMenuItem item
            when item.action.enabled && item.action.onPressed != null)
          _itemFocusNodes[index],
      ...node.traversalDescendants.where(
        (descendant) =>
            descendant.canRequestFocus &&
            !descendant.skipTraversal &&
            !_itemFocusNodes.contains(descendant),
      ),
    ];
    if (descendants.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      descendants.first.requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      descendants.last.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      padding: EdgeInsets.all(context.spacing.xs),
      backgroundColor: context.colorScheme.popover,
      borderColor: context.colorScheme.border,
      child: Focus(
        focusNode: _scopeNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Shortcuts(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.arrowDown):
                DirectionalFocusIntent(TraversalDirection.down),
            SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
              TraversalDirection.up,
            ),
          },
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int index = 0; index < widget.items.length; index += 1)
                  if (widget.items[index] case final AxiMenuItem item)
                    AxiMenuItem(
                      key: item.key,
                      action: item.action,
                      focusNode: _itemFocusNodes[index],
                      autofocus: index == _firstFocusableDirectItemIndex,
                    )
                  else
                    widget.items[index],
              ],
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
    this.groupId,
    this.controller,
    this.longPressEnabled,
    this.onMenuVisibilityChanged,
  });

  final Widget child;
  final List<Widget> items;
  final Object? groupId;
  final AxiPopoverController? controller;
  final bool? longPressEnabled;
  final ValueChanged<bool>? onMenuVisibilityChanged;

  @override
  State<AxiContextMenuRegion> createState() => _AxiContextMenuRegionState();
}

class AxiActionContextMenuRegion extends StatelessWidget {
  const AxiActionContextMenuRegion({
    super.key,
    required this.child,
    required this.actions,
    this.groupId,
    this.controller,
    this.longPressEnabled,
    this.onMenuVisibilityChanged,
  });

  final Widget child;
  final List<AxiMenuAction> actions;
  final Object? groupId;
  final AxiPopoverController? controller;
  final bool? longPressEnabled;
  final ValueChanged<bool>? onMenuVisibilityChanged;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return child;
    return AxiContextMenuRegion(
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

  ShadAnchorBase? _anchor;
  Offset? _pendingLongPress;
  int? _pendingOpeningPointer;
  int? _pendingSecondaryPointer;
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
    if (!mounted || widget.items.isEmpty) return;
    _closeOpenMenuForCurrentGroup();
    setState(() {
      _anchor = _edgeAwareAnchor(offset);
    });
    final int? openingPointer = _pendingOpeningPointer;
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
    _pendingOpeningPointer = event.pointer;
    if (event.buttons & kSecondaryButton == 0) {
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

  ShadAnchorBase _edgeAwareAnchor(Offset globalPosition) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) {
      return ShadAnchorAuto(offset: Offset(0, spacing.xxs));
    }
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final safeLeft = math.max(viewPadding.left, viewInsets.left);
    final safeRight = math.max(viewPadding.right, viewInsets.right);
    final safeTop = math.max(viewPadding.top, viewInsets.top);
    final safeBottom = math.max(viewPadding.bottom, viewInsets.bottom);
    final usableLeft = safeLeft + spacing.m;
    final usableRight = math.max(
      usableLeft,
      size.width - safeRight - spacing.m,
    );
    final usableTop = safeTop + spacing.m;
    final usableBottom = math.max(
      usableTop,
      size.height - safeBottom - spacing.m,
    );

    final clampedPosition = Offset(
      globalPosition.dx.clamp(usableLeft, usableRight).toDouble(),
      globalPosition.dy.clamp(usableTop, usableBottom).toDouble(),
    );

    final RenderObject? renderObject = context.findRenderObject();
    final Rect targetRect = switch (renderObject) {
      RenderBox box when box.hasSize => Rect.fromLTWH(
        box.localToGlobal(Offset.zero).dx,
        box.localToGlobal(Offset.zero).dy,
        box.size.width,
        box.size.height,
      ),
      _ => Rect.fromCenter(center: clampedPosition, width: 0, height: 0),
    };

    final leftSpace = targetRect.left - usableLeft;
    final rightSpace = usableRight - targetRect.right;
    if (math.max(leftSpace, rightSpace) >= sizing.menuMaxWidth) {
      final openToRight = rightSpace >= leftSpace;
      final vertical = _verticalAnchor(
        topSpace: targetRect.top - usableTop,
        bottomSpace: usableBottom - targetRect.bottom,
      );
      final alignmentY = switch (vertical) {
        _MenuVertical.top => -1.0,
        _MenuVertical.center => 0.0,
        _MenuVertical.bottom => 1.0,
      };
      final targetX = openToRight ? 1.0 : -1.0;
      return ShadAnchorAuto(
        offset: Offset(openToRight ? spacing.xs : -spacing.xs, 0),
        followerAnchor: Alignment(targetX, alignmentY),
        targetAnchor: Alignment(targetX, alignmentY),
      );
    }

    return ShadGlobalAnchor(clampedPosition);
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
      anchor: _anchor ?? ShadAnchorAuto(offset: Offset(0, context.spacing.xxs)),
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
          onLongPressStart: effectiveLongPressEnabled
              ? (details) => _pendingLongPress = details.globalPosition
              : null,
          onLongPress: effectiveLongPressEnabled
              ? () {
                  final pending = _pendingLongPress;
                  if (pending != null) {
                    _showAtOffset(pending);
                  }
                }
              : null,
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

  _MenuVertical _verticalAnchor({
    required double topSpace,
    required double bottomSpace,
  }) {
    final edgeThreshold = context.sizing.menuItemHeight * 3;
    final constrainedTop = topSpace < edgeThreshold;
    final constrainedBottom = bottomSpace < edgeThreshold;
    if (constrainedTop && !constrainedBottom) {
      return _MenuVertical.top;
    }
    if (constrainedBottom && !constrainedTop) {
      return _MenuVertical.bottom;
    }
    return _MenuVertical.center;
  }
}

enum _MenuVertical { top, center, bottom }

class _ShowAxiContextMenuIntent extends Intent {
  const _ShowAxiContextMenuIntent();
}
