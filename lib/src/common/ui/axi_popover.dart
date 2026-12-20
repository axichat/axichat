// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;
import 'dart:ui';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/common/ui/popover_fade.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum AxiPopoverDismissReason {
  action,
  outsideTap,
  navigation,
  focusTraversal,
  detachedOwner,
  disposed,
  actionsUnavailable,
  anchorScrolled,
}

class AxiPopoverController extends ShadPopoverController {
  AxiPopoverController({super.isOpen}) {
    if (isOpen) _openDuration.start();
    if (_instances.isEmpty) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_trackPointer);
    }
    _instances.add(this);
  }

  static final Set<AxiPopoverController> _instances = <AxiPopoverController>{};
  static final Set<int> _activePointers = <int>{};

  final Set<int> _openingPointers = <int>{};
  FocusScopeNode? _focusScopeNode;
  FocusNode? _openerFocusNode;
  bool _openedWithKeyboard = false;
  FlutterView? _ownerView;
  final Stopwatch _openDuration = Stopwatch();
  static final Logger _log = Logger(SafeLogging.menuDiagnosticsLoggerName);

  void _recordOpening() {
    _openDuration
      ..reset()
      ..start();
    _log.fine('Popover opened: $_diagnosticState');
  }

  String get _diagnosticState {
    final focus = FocusManager.instance.primaryFocus;
    final view = _ownerView;
    final imeVisible = view == null ? null : view.viewInsets.bottom > 0;
    final focusCategory = focus == null
        ? 'none'
        : focus.isTextInputFocused
        ? 'textInput'
        : 'other';
    return 'openingPointers=${_openingPointers.length}, keyboardActivation=$_openedWithKeyboard, '
        'imeVisible=$imeVisible, focus=$focusCategory';
  }

  void _recordDismissal(AxiPopoverDismissReason reason) {
    if (!_openDuration.isRunning) return;
    _log.fine(
      'Popover dismissed: reason=${reason.name}, '
      'elapsedMs=${_openDuration.elapsedMilliseconds}, '
      '$_diagnosticState',
    );
    _openDuration.stop();
  }

  void _attachFocusScope(FocusScopeNode focusScopeNode) {
    _focusScopeNode = focusScopeNode;
    if (isOpen) {
      _openerFocusNode = FocusManager.instance.primaryFocus;
    }
  }

  void _detachFocusScope(FocusScopeNode focusScopeNode) {
    if (identical(_focusScopeNode, focusScopeNode)) {
      _focusScopeNode = null;
      _openerFocusNode = null;
      _ownerView = null;
    }
  }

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
    _openedWithKeyboard = HardwareKeyboard.instance.logicalKeysPressed.any(
      (key) =>
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.space ||
          key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.contextMenu ||
          key == LogicalKeyboardKey.f10,
    );
    _openingPointers
      ..clear()
      ..addAll(_activePointers);
    _openerFocusNode = FocusManager.instance.primaryFocus;
    _focusScopeNode?.enclosingScope
      ?..skipTraversal = false
      ..descendantsAreTraversable = true;
    _recordOpening();
    super.show();
  }

  void showForPointer(int pointer) {
    _openedWithKeyboard = false;
    _openingPointers
      ..clear()
      ..add(pointer);
    if (isOpen) {
      return;
    }
    _openerFocusNode = FocusManager.instance.primaryFocus;
    _focusScopeNode?.enclosingScope
      ?..skipTraversal = false
      ..descendantsAreTraversable = true;
    _recordOpening();
    super.show();
  }

  bool openedBy(int pointer) => _openingPointers.contains(pointer);

  @override
  void hide({bool restoreFocus = true}) {
    if (!isOpen) {
      return;
    }
    final opener = _openerFocusNode;
    _recordDismissal(AxiPopoverDismissReason.action);
    _openerFocusNode = null;
    if (restoreFocus &&
        _focusScopeNode?.hasFocus == true &&
        opener?.context?.mounted == true &&
        opener!.canRequestFocus) {
      opener.requestFocus();
    }
    super.hide();
  }

  void dismiss(AxiPopoverDismissReason reason, {bool restoreFocus = true}) {
    if (!isOpen) return;
    _recordDismissal(reason);
    hide(restoreFocus: restoreFocus);
  }

  void traverseOutside(bool forward) {
    final opener = _openerFocusNode;
    final ownsFocus = _focusScopeNode?.hasFocus == true;
    dismiss(AxiPopoverDismissReason.focusTraversal, restoreFocus: false);
    if (isOpen ||
        !ownsFocus ||
        opener?.context?.mounted != true ||
        !opener!.canRequestFocus) {
      return;
    }
    _focusScopeNode?.descendantsAreTraversable = false;
    _focusScopeNode?.enclosingScope
      ?..skipTraversal = true
      ..descendantsAreTraversable = false;
    opener.requestFocus();
    if (forward) {
      opener.nextFocus();
    } else {
      opener.previousFocus();
    }
  }

  void hideForDetachedOwner() {
    _openerFocusNode = null;
    if (isOpen) {
      _recordDismissal(AxiPopoverDismissReason.detachedOwner);
      super.hide();
    }
  }

  @override
  void setOpen(bool open) {
    if (open) {
      show();
    } else {
      hide();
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
    if (isOpen) _recordDismissal(AxiPopoverDismissReason.disposed);
    _instances.remove(this);
    _openingPointers.clear();
    if (_instances.isEmpty) {
      _activePointers.clear();
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackPointer);
    }
    super.dispose();
  }
}

final class AxiPopoverRegion extends StatelessWidget {
  static final Object editorDragGroup = Object();

  const AxiPopoverRegion({
    super.key,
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
    Widget result = _AxiTransientSurfaceScope(groupIds: groups, child: child);
    for (var index = groups.length - 1; index >= 0; index--) {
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
    this.initialFocusNode,
    this.associatedEditor,
    this.semanticsLabel,
    this.anchor,
    this.shadows,
    this.padding,
    this.decoration,
    this.filter,
    this.reverseDuration,
    this.groupId,
    this.areaGroupId,
    this.useSameGroupIdForChild = true,
    this.preserveTextInputFocus = false,
    this.avoidKeyboard = false,
    this.layoutDelegate,
    this.scrollableMenu = false,
    this.closeOnAnchorScroll = true,
  }) : assert(
         !scrollableMenu ||
             (!avoidKeyboard &&
                 (anchor == null ||
                     anchor is ShadGlobalAnchor ||
                     anchor is ShadAnchorAuto)),
       ),
       assert(
         layoutDelegate == null ||
             (anchor == null && !scrollableMenu && !avoidKeyboard),
       );

  final WidgetBuilder popover;
  final Widget child;
  final AxiPopoverController controller;
  final bool closeOnTapOutside;
  final VoidCallback? onTapOutside;
  final FocusNode? focusNode;
  final FocusNode? initialFocusNode;

  final FocusNode? associatedEditor;
  final String? semanticsLabel;
  final ShadAnchorBase? anchor;
  final List<BoxShadow>? shadows;
  final EdgeInsetsGeometry? padding;
  final ShadDecoration? decoration;
  final ImageFilter? filter;
  final Duration? reverseDuration;
  final Object? groupId;

  final Object? areaGroupId;
  final bool useSameGroupIdForChild;
  final bool preserveTextInputFocus;

  final bool avoidKeyboard;

  final SingleChildLayoutDelegate Function(Rect anchor)? layoutDelegate;

  final bool scrollableMenu;

  final bool closeOnAnchorScroll;

  @override
  State<AxiPopover> createState() => _AxiPopoverState();
}

final class _AxiPopoverState extends State<AxiPopover>
    with SingleTickerProviderStateMixin, AxiSurfaceRegistration<AxiPopover> {
  late final AnimationController _inputPopoverAnimation = AnimationController(
    vsync: this,
    value: widget.controller.isOpen ? 1 : 0,
  );
  final _layoutPortal = OverlayPortalController();
  final Object _surfaceGroupId = Object();
  final _triggerFocus = FocusNode(debugLabel: 'Axi popover trigger');
  final FocusScopeNode _popoverFocusScopeNode = FocusScopeNode(
    debugLabel: 'Axi popover',
  );
  final AxiSurfaceController _localSurfaceController = AxiSurfaceController();
  late final _AxiOutsideTouchTapGestureRecognizer _outsideTouchTapRecognizer;
  ScrollPosition? _menuScrollPosition;

  bool get _usesLayoutPortal =>
      widget.avoidKeyboard ||
      widget.scrollableMenu ||
      widget.layoutDelegate != null;

  @override
  bool get isAxiSurfaceOpen => widget.controller.isOpen;

  @override
  VoidCallback get onAxiSurfaceDismiss =>
      () => widget.controller.dismiss(AxiPopoverDismissReason.navigation);

  @override
  AxiSurfaceController get axiSurfaceController =>
      AxiSurfaceScope.maybeControllerOf(context) ?? _localSurfaceController;

  @override
  void initState() {
    super.initState();
    _inputPopoverAnimation.addStatusListener(_syncLayoutPortal);
    _syncLayoutPortal(_inputPopoverAnimation.status);
    _outsideTouchTapRecognizer = _AxiOutsideTouchTapGestureRecognizer(
      debugOwner: this,
    )..onTap = _dismissFromOutside;
    widget.controller
      .._attachFocusScope(_popoverFocusScopeNode)
      ..addListener(_handleControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inputPopoverAnimation
      ..duration = context.reduceOrnamentalMotion
          ? Duration.zero
          : baseAnimationDuration
      ..reverseDuration = context.reduceOrnamentalMotion
          ? Duration.zero
          : widget.reverseDuration ??
                ShadTheme.of(context).popoverTheme.reverseDuration;
    widget.controller._ownerView = View.of(context);
    _outsideTouchTapRecognizer.gestureSettings =
        MediaQuery.maybeGestureSettingsOf(context);
    _syncMenuScrollPosition();
    syncAxiSurfaceRegistration(notify: false);
  }

  @override
  void didUpdateWidget(covariant AxiPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      oldWidget.controller.hideForDetachedOwner();
      oldWidget.controller._detachFocusScope(_popoverFocusScopeNode);
      widget.controller
        .._attachFocusScope(_popoverFocusScopeNode)
        .._ownerView = View.of(context)
        ..addListener(_handleControllerChanged);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.preserveTextInputFocus != widget.preserveTextInputFocus ||
        oldWidget.avoidKeyboard != widget.avoidKeyboard ||
        (oldWidget.layoutDelegate == null) != (widget.layoutDelegate == null) ||
        oldWidget.scrollableMenu != widget.scrollableMenu) {
      _inputPopoverAnimation.value = widget.controller.isOpen ? 1 : 0;
      _syncLayoutPortal(_inputPopoverAnimation.status);
    }
    _syncMenuScrollPosition();
    syncAxiSurfaceRegistration();
  }

  @override
  void deactivate() {
    _setMenuScrollPosition(null);
    super.deactivate();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    widget.controller.hideForDetachedOwner();
    widget.controller._detachFocusScope(_popoverFocusScopeNode);
    _outsideTouchTapRecognizer.dispose();
    _triggerFocus.dispose();
    _popoverFocusScopeNode.dispose();
    _inputPopoverAnimation.dispose();
    super.dispose();
    _localSurfaceController.dispose();
  }

  void _syncLayoutPortal(AnimationStatus status) {
    if (_usesLayoutPortal && status != AnimationStatus.dismissed) {
      if (!_layoutPortal.isShowing) _layoutPortal.show();
    } else if (_layoutPortal.isShowing) {
      _layoutPortal.hide();
    }
  }

  void _syncMenuScrollPosition() {
    _setMenuScrollPosition(
      widget.scrollableMenu &&
              widget.closeOnAnchorScroll &&
              widget.controller.isOpen
          ? Scrollable.maybeOf(context)?.position
          : null,
    );
  }

  void _setMenuScrollPosition(ScrollPosition? position) {
    if (identical(_menuScrollPosition, position)) return;
    _menuScrollPosition?.removeListener(_dismissScrolledMenu);
    _menuScrollPosition = position;
    position?.addListener(_dismissScrolledMenu);
  }

  void _dismissScrolledMenu() {
    widget.controller.dismiss(
      AxiPopoverDismissReason.anchorScrolled,
      restoreFocus: false,
    );
    _inputPopoverAnimation.value = 0;
  }

  void _handleControllerChanged() {
    if (!mounted) {
      return;
    }
    if (widget.controller.isOpen &&
        !widget.controller._openedWithKeyboard &&
        !widget.preserveTextInputFocus &&
        !_triggerFocus.hasFocus &&
        widget.controller._openerFocusNode != widget.associatedEditor &&
        widget.controller._openerFocusNode?.isTextInputFocused == true) {
      widget.controller._openerFocusNode =
          _triggerFocus.traversalDescendants.singleOrNull ?? _triggerFocus;
    }
    if (widget.preserveTextInputFocus || _usesLayoutPortal) {
      if (widget.controller.isOpen) {
        _inputPopoverAnimation.forward();
      } else {
        _inputPopoverAnimation.reverse();
      }
    }
    _syncMenuScrollPosition();
    syncAxiSurfaceRegistration();
    setState(() {});
  }

  KeyEventResult _handleEscape(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (!axiSurfaceController.hasOpenSurface) {
      final VoidCallback? dismiss = Actions.handler(
        context,
        const DismissIntent(),
      );
      if (dismiss == null) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent) {
        dismiss();
        return KeyEventResult.handled;
      }
      return event is KeyRepeatEvent
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      axiSurfaceController.dismissTopSurface();
      return KeyEventResult.handled;
    }
    return event is KeyRepeatEvent
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  Object get _groupId => widget.groupId ?? _surfaceGroupId;

  bool get _shouldRequestFocus =>
      widget.controller._openedWithKeyboard ||
      !widget.preserveTextInputFocus ||
      widget.controller._openerFocusNode?.isTextInputFocused != true;

  void _handleTapOutside(PointerDownEvent event) {
    if (!widget.controller.isOpen ||
        widget.controller.openedBy(event.pointer)) {
      return;
    }
    if (event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.trackpad ||
        AxiModalDismissRegion.containsPointer(event)) {
      _dismissFromOutside();
      return;
    }
    _outsideTouchTapRecognizer.addPointer(event);
  }

  void _dismissFromOutside() {
    if (!widget.controller.isOpen) {
      return;
    }
    widget.controller.dismiss(AxiPopoverDismissReason.outsideTap);
    widget.onTapOutside?.call();
  }

  @override
  Widget build(BuildContext context) {
    const effects = [AxiPopoverFadeEffect(duration: baseAnimationDuration)];
    final ancestorGroupIds =
        _AxiTransientSurfaceScope.maybeOf(context)?.groupIds ??
        const <Object>[];
    final surfaceGroupIds = <Object>[
      ...ancestorGroupIds,
      if (widget.avoidKeyboard) ?widget.areaGroupId,
      _groupId,
    ];
    final shouldWrapSurface =
        widget.padding == null &&
        widget.decoration == null &&
        widget.shadows == null;
    Widget resolvedPopoverBuilder(BuildContext popoverContext) {
      Widget built = AxiSurfaceScope(
        controller: axiSurfaceController,
        child: _AxiPopoverFocus(
          key: ValueKey(widget.controller.isOpen),
          focusScopeNode: _popoverFocusScopeNode,
          initialFocusNode: widget.initialFocusNode,
          isOpen: widget.controller.isOpen,
          requestFocus: _shouldRequestFocus,
          semanticsLabel: widget.semanticsLabel,
          onKeyEvent: _handleEscape,
          child: AxiMenuDismissScope(
            autofocus: widget.controller._openedWithKeyboard,
            requestFocus: _shouldRequestFocus,
            revealWithinMenu: widget.scrollableMenu,
            dismiss: widget.controller.hide,
            onTraverseOutside: widget.controller.traverseOutside,
            child: Builder(builder: widget.popover),
          ),
        ),
      );
      if (shouldWrapSurface) {
        built = AxiModalSurface(
          backgroundColor: context.colorScheme.popover,
          borderColor: context.colorScheme.border,
          padding: .all(context.spacing.m),
          child: built,
        );
      }
      return AxiPopoverRegion(
        groupIds: surfaceGroupIds,
        onTapOutside: widget.closeOnTapOutside ? _handleTapOutside : null,
        child: built,
      );
    }

    final childGroupIds = widget.useSameGroupIdForChild
        ? surfaceGroupIds
        : ancestorGroupIds;
    final trigger = Focus(
      focusNode: _triggerFocus,
      includeSemantics: false,
      skipTraversal: true,
      onKeyEvent: _handleEscape,
      child: AxiPopoverRegion(groupIds: childGroupIds, child: widget.child),
    );
    final Widget popoverWidget;
    if (widget.scrollableMenu) {
      popoverWidget = OverlayPortal.overlayChildLayoutBuilder(
        overlayLocation: OverlayChildLocation.rootOverlay,
        controller: _layoutPortal,
        child: EnvScope.maybeOf(context)?.isDesktopPlatform == true
            ? TooltipVisibility(
                visible:
                    TooltipVisibility.of(context) && !widget.controller.isOpen,
                child: trigger,
              )
            : trigger,
        overlayChildBuilder: (context, layout) => MediaQuery.fromView(
          view: View.of(context),
          child: Builder(
            builder: (context) {
              final media = MediaQuery.of(context);
              final overlay = Overlay.of(
                context,
                rootOverlay: true,
              ).context.findRenderObject();
              if (overlay is! RenderBox || !overlay.attached) {
                return const SizedBox.shrink();
              }
              final insets =
                  media.padding +
                  media.viewInsets +
                  (widget.anchor is ShadGlobalAnchor
                      ? EdgeInsets.all(context.spacing.s)
                      : EdgeInsets.symmetric(vertical: context.spacing.s));
              final origin = overlay.localToGlobal(Offset.zero);
              final bounds = insets
                  .deflateRect(Offset.zero & media.size)
                  .shift(-origin)
                  .intersect(Offset.zero & layout.overlaySize);
              final anchor = MatrixUtils.transformRect(
                layout.childPaintTransform,
                Offset.zero & layout.childSize,
              );
              if (!bounds.isFinite ||
                  bounds.isEmpty ||
                  !anchor.isFinite ||
                  anchor.isEmpty) {
                return const SizedBox.shrink();
              }
              return Stack(
                children: [
                  Positioned.fromRect(
                    rect: bounds,
                    child: CustomSingleChildLayout(
                      delegate: _ScrollableMenuLayout(
                        anchor: switch (widget.anchor) {
                          ShadGlobalAnchor(:final offset) =>
                            (offset - origin - bounds.topLeft) & Size.zero,
                          _ => anchor.shift(-bounds.topLeft),
                        },
                        allowOverlap: widget.anchor != null,
                        gap: context.spacing.xs,
                        textDirection: Directionality.of(context),
                      ),
                      child: AxiPopoverFade(
                        animation: _inputPopoverAnimation,
                        child: Builder(builder: resolvedPopoverBuilder),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    } else if (widget.avoidKeyboard || widget.layoutDelegate != null) {
      popoverWidget = OverlayPortal.overlayChildLayoutBuilder(
        controller: _layoutPortal,
        child: trigger,
        overlayChildBuilder: (context, layout) => MediaQuery.fromView(
          view: View.of(context),
          child: Builder(
            builder: (context) {
              final media = MediaQuery.of(context);
              final box =
                  Overlay.of(context).context.findRenderObject()! as RenderBox;
              final safeBounds = (media.padding + media.viewInsets)
                  .deflateRect(Offset.zero & media.size)
                  .shift(-box.localToGlobal(Offset.zero))
                  .intersect(Offset.zero & layout.overlaySize);
              if (safeBounds.isEmpty) return const SizedBox.shrink();
              final anchor = MatrixUtils.transformRect(
                layout.childPaintTransform,
                Offset.zero & layout.childSize,
              ).shift(-safeBounds.topLeft);
              return TapRegion(
                groupId: _groupId,
                behavior: HitTestBehavior.deferToChild,
                child: Overlay.wrap(
                  child: Stack(
                    children: [
                      Positioned.fromRect(
                        rect: safeBounds,
                        child: CustomSingleChildLayout(
                          delegate:
                              widget.layoutDelegate?.call(anchor) ??
                              _AboveAnchorLayout(
                                anchor: anchor,
                                gap: context.spacing.xs,
                              ),
                          child: AxiPopoverFade(
                            animation: _inputPopoverAnimation,
                            child: Builder(builder: resolvedPopoverBuilder),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    } else if (widget.preserveTextInputFocus) {
      popoverWidget = AnimatedBuilder(
        animation: _inputPopoverAnimation,
        builder: (context, _) => ShadPortal(
          visible: !_inputPopoverAnimation.isDismissed,
          anchor:
              widget.anchor ??
              ShadAnchorAuto(offset: Offset(0, context.spacing.xs)),
          portalBuilder: (_) => ShadAnimate(
            controller: _inputPopoverAnimation,
            effects: effects,
            autoPlay: false,
            child: Builder(builder: resolvedPopoverBuilder),
          ),
          child: trigger,
        ),
      );
    } else {
      popoverWidget = ShadPopover(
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
        child: trigger,
      );
    }
    if (AxiSurfaceScope.maybeControllerOf(context) != null) {
      return popoverWidget;
    }
    return ListenableBuilder(
      listenable: _localSurfaceController,
      builder: (_, _) {
        final canPop = !_localSurfaceController.hasOpenSurface;
        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || canPop) {
              return;
            }
            _localSurfaceController.dismissTopSurface();
          },
          child: AxiSurfaceScope(
            controller: _localSurfaceController,
            child: popoverWidget,
          ),
        );
      },
    );
  }
}

class _ScrollableMenuLayout extends SingleChildLayoutDelegate {
  const _ScrollableMenuLayout({
    required this.anchor,
    required this.allowOverlap,
    required this.gap,
    required this.textDirection,
  });

  final Rect anchor;
  final double gap;
  final TextDirection textDirection;
  final bool allowOverlap;

  double _heightBelow(double height) => height - anchor.bottom - gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    if (allowOverlap) return constraints.loosen();
    final height = constraints.maxHeight;
    return BoxConstraints.loose(
      Size(
        constraints.maxWidth,
        math.max(_heightBelow(height), anchor.top - gap).clamp(0.0, height),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final x = anchor.isEmpty
        ? anchor.left - childSize.width / 2
        : textDirection == TextDirection.ltr
        ? anchor.right - childSize.width
        : anchor.left;
    final y = childSize.height <= _heightBelow(size.height)
        ? anchor.bottom + gap
        : anchor.top - gap - childSize.height;
    return Offset(
      x.clamp(0.0, size.width - childSize.width),
      y.clamp(0.0, size.height - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_ScrollableMenuLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      gap != oldDelegate.gap ||
      textDirection != oldDelegate.textDirection ||
      allowOverlap != oldDelegate.allowOverlap;
}

class _AboveAnchorLayout extends SingleChildLayoutDelegate {
  const _AboveAnchorLayout({required this.anchor, required this.gap});
  final Rect anchor;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (anchor.center.dx - childSize.width / 2).clamp(
      0.0,
      size.width - childSize.width,
    ),
    (anchor.top - gap - childSize.height).clamp(
      0.0,
      size.height - childSize.height,
    ),
  );

  @override
  bool shouldRelayout(_AboveAnchorLayout oldDelegate) =>
      anchor != oldDelegate.anchor || gap != oldDelegate.gap;
}

class _AxiPopoverFocus extends StatefulWidget {
  const _AxiPopoverFocus({
    super.key,
    required this.focusScopeNode,
    required this.initialFocusNode,
    required this.isOpen,
    required this.requestFocus,
    required this.semanticsLabel,
    required this.onKeyEvent,
    required this.child,
  });

  final FocusScopeNode focusScopeNode;
  final FocusNode? initialFocusNode;
  final bool isOpen;
  final bool requestFocus;
  final String? semanticsLabel;
  final FocusOnKeyEventCallback onKeyEvent;
  final Widget child;

  @override
  State<_AxiPopoverFocus> createState() => _AxiPopoverFocusState();
}

class _AxiPopoverFocusState extends State<_AxiPopoverFocus> {
  @override
  void initState() {
    super.initState();
    if (widget.isOpen && widget.requestFocus) {
      widget.initialFocusNode?.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      node: widget.focusScopeNode,
      autofocus: widget.isOpen && widget.requestFocus,
      canRequestFocus: widget.isOpen,
      descendantsAreFocusable: widget.isOpen,
      descendantsAreTraversable: widget.isOpen,
      onKeyEvent: widget.onKeyEvent,
      child: ExcludeSemantics(
        excluding: !widget.isOpen,
        child: Semantics(
          scopesRoute: true,
          namesRoute: widget.semanticsLabel != null,
          label: widget.semanticsLabel,
          explicitChildNodes: true,
          child: BlockWindowShortcuts(child: widget.child),
        ),
      ),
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

final class _AxiOutsideTouchTapGestureRecognizer extends TapGestureRecognizer {
  _AxiOutsideTouchTapGestureRecognizer({super.debugOwner});

  @override
  void handlePrimaryPointer(PointerEvent event) {
    if (event is PointerUpEvent) {
      resolve(GestureDisposition.accepted);
    }
    super.handlePrimaryPointer(event);
  }
}
