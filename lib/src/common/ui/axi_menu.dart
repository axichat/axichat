// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_collection_focus.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiMenuAction {
  const AxiMenuAction({
    required this.key,
    required this.label,
    this.child,
    this.icon,
    this.leading,
    this.trailing,
    this.onPressed,
    this.destructive = false,
    this.enabled = true,
    this.loading = false,
  });

  final Object key;
  final String label;
  final Widget? child;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool enabled;
  final bool loading;

  bool get canRequestFocus => loading || (enabled && onPressed != null);
}

class AxiMenuDismissScope extends InheritedWidget {
  const AxiMenuDismissScope({
    super.key,
    required this.dismiss,
    this.onTraverseOutside,
    required super.child,
  });

  final VoidCallback dismiss;
  final ValueChanged<bool>? onTraverseOutside;

  static AxiMenuDismissScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AxiMenuDismissScope>();

  @override
  bool updateShouldNotify(AxiMenuDismissScope oldWidget) =>
      dismiss != oldWidget.dismiss ||
      onTraverseOutside != oldWidget.onTraverseOutside;
}

class AxiMenuItemFocusScope extends InheritedWidget {
  const AxiMenuItemFocusScope({
    super.key,
    required this.register,
    required this.unregister,
    required super.child,
  });

  final void Function(AxiMenuAction action, FocusNode node) register;
  final void Function(Object actionKey, FocusNode node) unregister;

  static AxiMenuItemFocusScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AxiMenuItemFocusScope>();

  @override
  bool updateShouldNotify(AxiMenuItemFocusScope oldWidget) =>
      oldWidget.register != register || oldWidget.unregister != unregister;
}

class AxiMenu extends StatefulWidget {
  const AxiMenu({
    super.key,
    required this.actions,
    this.minWidth,
    this.maxWidth,
    this.maxHeight,
  });

  final List<AxiMenuAction> actions;
  final double? minWidth;
  final double? maxWidth;
  final double? maxHeight;

  @override
  State<AxiMenu> createState() => _AxiMenuState();
}

class _AxiMenuState extends State<AxiMenu> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double maxHeight = widget.maxHeight ?? context.sizing.menuMaxHeight;
    final double minWidth = widget.minWidth ?? context.sizing.menuMinWidth;
    final double maxWidth = widget.maxWidth ?? context.sizing.menuMaxWidth;
    final surfacePadding = EdgeInsets.all(context.spacing.xs);
    final double menuHeight =
        widget.actions.length * context.sizing.menuItemHeight;
    final double availableMenuHeight = maxHeight - surfacePadding.vertical;
    final bool scrollable = menuHeight > availableMenuHeight;

    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: minWidth,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      child: IntrinsicWidth(
        child: AxiModalSurface(
          padding: surfacePadding,
          backgroundColor: context.colorScheme.popover,
          borderColor: context.colorScheme.border,
          child: AxiCollectionFocus(
            autofocus: true,
            itemKeys: <Object>[
              for (final action in widget.actions)
                if (action.canRequestFocus) action.key,
            ],
            onTraverseOutside: AxiMenuDismissScope.maybeOf(
              context,
            )?.onTraverseOutside,
            child: Scrollbar(
              controller: _scrollController,
              thumbVisibility: scrollable,
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: scrollable
                    ? const ClampingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final action in widget.actions)
                      AxiCollectionItem(
                        key: ValueKey(action.key),
                        itemKey: action.key,
                        builder: (context, focusNode) =>
                            AxiMenuItem(action: action, focusNode: focusNode),
                      ),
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

class AxiMenuItem extends StatefulWidget {
  const AxiMenuItem({
    super.key,
    required this.action,
    this.focusNode,
    this.autofocus = false,
  });

  final AxiMenuAction action;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<AxiMenuItem> createState() => _AxiMenuItemState();
}

class _AxiMenuItemState extends State<AxiMenuItem> {
  final AxiTapBounceController _bounceController = AxiTapBounceController();
  final ValueNotifier<Set<WidgetState>> _states =
      ValueNotifier<Set<WidgetState>>(<WidgetState>{});
  FocusNode? _focusNode;
  ({AxiMenuItemFocusScope scope, Object key, FocusNode node})? _registration;

  FocusNode get focusNode => widget.focusNode ?? (_focusNode ??= FocusNode());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registerFocus(AxiMenuItemFocusScope.maybeOf(context));
  }

  void _registerFocus(AxiMenuItemFocusScope? scope) {
    final previous = _registration;
    if (previous != null &&
        (previous.scope != scope ||
            previous.key != widget.action.key ||
            previous.node != focusNode)) {
      previous.scope.unregister(previous.key, previous.node);
    }
    if (scope == null) {
      _registration = null;
      return;
    }
    _registration = (scope: scope, key: widget.action.key, node: focusNode);
    scope.register(widget.action, focusNode);
  }

  @override
  void didUpdateWidget(covariant AxiMenuItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode == null && widget.focusNode != null) {
      _focusNode?.dispose();
      _focusNode = null;
    }
    _registerFocus(_registration?.scope);
  }

  void _updateState(WidgetState state, bool enabled) {
    final next = Set<WidgetState>.from(_states.value);
    if (enabled) {
      next.add(state);
    } else {
      next.remove(state);
    }
    _states.value = next;
  }

  @override
  void dispose() {
    final registration = _registration;
    if (registration != null) {
      registration.scope.unregister(registration.key, registration.node);
    }
    _states.dispose();
    _focusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration pressDuration = Duration(
      milliseconds:
          (baseAnimationDuration.inMilliseconds *
                  context.motion.buttonPressDurationFactor)
              .round(),
    );
    final Duration releaseDuration = Duration(
      milliseconds:
          (baseAnimationDuration.inMilliseconds *
                  context.motion.buttonReleaseDurationFactor)
              .round(),
    );
    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _states,
      builder: (context, states, _) {
        final bool enabled =
            widget.action.enabled &&
            widget.action.onPressed != null &&
            !widget.action.loading;
        final VoidCallback? onPressed = enabled
            ? () {
                AxiMenuDismissScope.maybeOf(context)?.dismiss();
                widget.action.onPressed?.call();
              }
            : null;
        final bool hovered = states.contains(WidgetState.hovered);
        final bool pressed = states.contains(WidgetState.pressed);
        final bool focused = states.contains(WidgetState.focused);
        final bool selected = hovered || pressed || focused;
        final Color baseForeground = widget.action.destructive
            ? context.colorScheme.destructive
            : context.colorScheme.foreground;
        final Color foreground = selected
            ? context.colorScheme.accentForeground
            : baseForeground;
        final Color background = selected
            ? context.colorScheme.accent
            : context.colorScheme.background.withValues(alpha: 0);
        final textStyle = context.textTheme.small.copyWith(color: foreground);
        final Widget leadingIcon = widget.action.loading
            ? Padding(
                padding: EdgeInsets.only(right: context.spacing.s),
                child: const AxiProgressIndicator(),
              )
            : widget.action.leading != null
            ? Padding(
                padding: EdgeInsets.only(right: context.spacing.s),
                child: IconTheme(
                  data: IconThemeData(
                    size: context.sizing.menuItemIconSize,
                    color: foreground,
                  ),
                  child: DefaultTextStyle(
                    style: context.textTheme.muted.copyWith(color: foreground),
                    child: widget.action.leading!,
                  ),
                ),
              )
            : widget.action.icon == null
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsets.only(right: context.spacing.s),
                child: Icon(
                  widget.action.icon,
                  size: context.sizing.menuItemIconSize,
                  color: foreground,
                ),
              );
        final Widget trailing = widget.action.trailing == null
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsets.only(left: context.spacing.s),
                child: IconTheme(
                  data: IconThemeData(
                    size: context.sizing.menuItemIconSize,
                    color: foreground,
                  ),
                  child: DefaultTextStyle(
                    style: context.textTheme.muted.copyWith(color: foreground),
                    child: widget.action.trailing!,
                  ),
                ),
              );

        Widget content = SizedBox(
          height: context.sizing.menuItemHeight,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.s),
            child: Row(
              children: [
                if (widget.action.loading ||
                    widget.action.leading != null ||
                    widget.action.icon != null)
                  leadingIcon,
                Expanded(
                  child: DefaultTextStyle(
                    style: textStyle,
                    child: ExcludeSemantics(
                      child: widget.action.child ?? Text(widget.action.label),
                    ),
                  ),
                ),
                if (widget.action.trailing != null) trailing,
              ],
            ),
          ),
        );

        content = Material(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(context.radii.squircle),
          ),
          clipBehavior: Clip.antiAlias,
          child: ShadFocusable(
            focusNode: focusNode,
            canRequestFocus: widget.action.canRequestFocus,
            autofocus: enabled && widget.autofocus,
            onKeyEvent: (node, event) {
              if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
                  (event.logicalKey != LogicalKeyboardKey.enter &&
                      event.logicalKey != LogicalKeyboardKey.numpadEnter &&
                      event.logicalKey != LogicalKeyboardKey.space)) {
                return KeyEventResult.ignored;
              }
              if (event is KeyDownEvent) onPressed?.call();
              return KeyEventResult.handled;
            },
            onFocusChange: widget.action.canRequestFocus
                ? (value) => _updateState(WidgetState.focused, value)
                : null,
            builder: (context, focused, child) =>
                child ?? const SizedBox.shrink(),
            child: ShadGestureDetector(
              excludeFromSemantics: true,
              cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
              behavior: HitTestBehavior.opaque,
              hoverStrategies: ShadTheme.of(context).hoverStrategies,
              onHoverChange: enabled
                  ? (value) => _updateState(WidgetState.hovered, value)
                  : null,
              onTap: onPressed,
              onTapDown: enabled
                  ? (details) {
                      _updateState(WidgetState.pressed, true);
                      _bounceController.handleTapDown(details);
                    }
                  : null,
              onTapUp: enabled
                  ? (details) {
                      _updateState(WidgetState.pressed, false);
                      _bounceController.handleTapUp(details);
                    }
                  : null,
              onTapCancel: enabled
                  ? () {
                      _updateState(WidgetState.pressed, false);
                      _bounceController.handleTapCancel();
                    }
                  : null,
              child: content,
            ),
          ),
        );

        if (enabled) {
          content = AxiTapBounce(
            controller: _bounceController,
            scale: context.motion.buttonBounceScale,
            pressDuration: pressDuration,
            releaseDuration: releaseDuration,
            child: content,
          );
        }

        content = Opacity(
          opacity: enabled ? 1 : ShadTheme.of(context).disabledOpacity,
          child: content,
        );

        return Semantics(
          button: true,
          enabled: enabled,
          label: widget.action.label,
          onTap: onPressed,
          child: content,
        );
      },
    );
  }
}
