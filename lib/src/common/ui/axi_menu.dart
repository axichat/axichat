// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_sheet.dart';
import 'package:axichat/src/common/ui/axi_collection_focus.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/context_action_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AxiMenuAction {
  const AxiMenuAction({
    required this.key,
    required this.label,
    this.sectionLabel,
    this.description,
    this.disabledReason,
    this.primary = false,
    this.descriptionChild,
    this.child,
    this.icon,
    this.leading,
    this.trailing,
    this.onPressed,
    this.destructive = false,
    this.enabled = true,
    this.watchEnabled,
    this.loading = false,
    this.selected,
    this.toggled,
    this.dismissOnPressed = true,
    this.dimWhenDisabled = true,
  });

  final Object key;
  final String label;
  final String? sectionLabel;
  final String? description;
  final String? disabledReason;
  final bool primary;
  final Widget? descriptionChild;
  final Widget? child;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool enabled;

  final Stream<bool> Function()? watchEnabled;
  final bool loading;
  final bool? selected;
  final bool? toggled;

  final bool dismissOnPressed;
  final bool dimWhenDisabled;

  bool get canRequestFocus =>
      loading || disabledReason != null || (enabled && onPressed != null);
}

class AxiMenuDismissScope extends InheritedWidget {
  const AxiMenuDismissScope({
    super.key,
    required this.dismiss,
    this.onTraverseOutside,
    this.autofocus = true,
    this.requestFocus = true,
    this.revealWithinMenu = false,
    required super.child,
  });

  final VoidCallback dismiss;
  final bool autofocus;
  final bool requestFocus;
  final bool revealWithinMenu;
  final ValueChanged<bool>? onTraverseOutside;

  static AxiMenuDismissScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AxiMenuDismissScope>();

  @override
  bool updateShouldNotify(AxiMenuDismissScope oldWidget) =>
      autofocus != oldWidget.autofocus ||
      requestFocus != oldWidget.requestFocus ||
      revealWithinMenu != oldWidget.revealWithinMenu ||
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
    this.footer,
    this.initialItemKey,
  }) : isInline = false,
       inlineAlignment = WrapAlignment.start;

  const AxiMenu.inline({
    super.key,
    required this.actions,
    this.inlineAlignment = WrapAlignment.start,
  }) : isInline = true,
       minWidth = null,
       maxWidth = null,
       maxHeight = null,
       footer = null,
       initialItemKey = null;

  final bool isInline;
  final WrapAlignment inlineAlignment;
  final List<AxiMenuAction> actions;
  final double? minWidth;
  final double? maxWidth;
  final double? maxHeight;
  final Widget? footer;
  final Object? initialItemKey;

  @override
  State<AxiMenu> createState() => _AxiMenuState();
}

class _AxiMenuState extends State<AxiMenu> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _menuFocusNode = FocusNode(skipTraversal: true);
  final AxiCollectionFocusController _focusController =
      AxiCollectionFocusController();

  KeyEventResult _enterMenu(FocusNode node, KeyEvent event) {
    if (!_menuFocusNode.hasPrimaryFocus || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      final traverseOutside = AxiMenuDismissScope.maybeOf(
        context,
      )?.onTraverseOutside;
      if (traverseOutside == null) return KeyEventResult.ignored;
      traverseOutside(!HardwareKeyboard.instance.isShiftPressed);
      return KeyEventResult.handled;
    }
    final keys = _focusController.itemKeys;
    if (keys.isEmpty) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
        event.logicalKey == LogicalKeyboardKey.home) {
      unawaited(_focusController.focusItem(keys.first));
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
        event.logicalKey == LogicalKeyboardKey.end) {
      unawaited(_focusController.focusItem(keys.last));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _menuFocusNode.dispose();
    _focusController.dispose();
    super.dispose();
  }

  Future<bool> _revealItemInMenu(Object key) async {
    final item = _focusController.itemContext(key)?.findRenderObject();
    if (item == null || !item.attached || !_scrollController.hasClients) {
      return false;
    }
    await _scrollController.position.ensureVisible(item);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final dismissScope = AxiMenuDismissScope.maybeOf(context);
    final autofocus = !widget.isInline && (dismissScope?.autofocus ?? true);
    final items = <Widget>[
      for (final action in widget.actions) ...[
        if (!widget.isInline && action.sectionLabel != null)
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              context.spacing.s,
              action == widget.actions.first
                  ? context.spacing.s
                  : context.spacing.m,
              context.spacing.s,
              context.spacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Text(
                action.sectionLabel!,
                style: context.textTheme.menuSectionLabel,
              ),
            ),
          ),
        AxiCollectionItem(
          key: ValueKey(action.key),
          itemKey: action.key,
          builder: (context, focusNode) => action.watchEnabled == null
              ? _AxiMenuButton(
                  action: action,
                  focusNode: focusNode,
                  inline: widget.isInline,
                )
              : _AxiMenuControl(
                  action: action,
                  focusNode: focusNode,
                  inline: widget.isInline,
                ),
        ),
      ],
    ];
    final menu = AxiCollectionFocus(
      controller: _focusController,
      autofocus: autofocus,
      initialItemKey: widget.initialItemKey,
      itemKeys: <Object>[
        for (final action in widget.actions)
          if (action.canRequestFocus) action.key,
      ],
      onTraverseOutside: widget.isInline
          ? null
          : dismissScope?.onTraverseOutside,
      revealItem: !widget.isInline && dismissScope?.revealWithinMenu == true
          ? _revealItemInMenu
          : null,
      child: widget.isInline
          ? Wrap(
              alignment: widget.inlineAlignment,
              spacing: context.spacing.s,
              runSpacing: context.spacing.s,
              children: items,
            )
          : Scrollbar(
              controller: _scrollController,
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...items,
                    if (widget.footer != null) widget.footer!,
                  ],
                ),
              ),
            ),
    );
    if (widget.isInline) return menu;

    final double maxHeight =
        widget.maxHeight ?? context.sizing.popupMenuMaxHeight;
    final double minWidth = widget.minWidth ?? context.sizing.menuMinWidth;
    final double maxWidth = widget.maxWidth ?? context.sizing.menuMaxWidth;
    final surfacePadding = EdgeInsets.all(context.spacing.xs);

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
          child: Focus(
            focusNode: _menuFocusNode,
            autofocus: !autofocus && (dismissScope?.requestFocus ?? true),
            onKeyEvent: _enterMenu,
            onFocusChange: (focused) {
              if (!focused ||
                  !_menuFocusNode.hasPrimaryFocus ||
                  widget.initialItemKey == null) {
                return;
              }
              final itemContext = _focusController.itemContext(
                widget.initialItemKey!,
              );
              if (itemContext != null) {
                if (dismissScope?.revealWithinMenu == true) {
                  unawaited(_revealItemInMenu(widget.initialItemKey!));
                } else {
                  unawaited(Scrollable.ensureVisible(itemContext));
                }
              }
            },
            child: menu,
          ),
        ),
      ),
    );
  }
}

class _AxiMenuControl extends StatefulWidget {
  const _AxiMenuControl({
    required this.action,
    required this.focusNode,
    required this.inline,
  });

  final AxiMenuAction action;
  final FocusNode focusNode;
  final bool inline;

  @override
  State<_AxiMenuControl> createState() => _AxiMenuControlState();
}

class _AxiMenuControlState extends State<_AxiMenuControl> {
  late final Stream<bool> _availability = widget.action.watchEnabled!();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: _availability,
      builder: (context, snapshot) => _AxiMenuButton(
        action: widget.action,
        focusNode: widget.focusNode,
        inline: widget.inline,
        available: snapshot.data == true,
      ),
    );
  }
}

class _AxiMenuButton extends StatelessWidget {
  const _AxiMenuButton({
    required this.action,
    required this.focusNode,
    required this.inline,
    this.available = true,
  });

  final AxiMenuAction action;
  final FocusNode focusNode;
  final bool inline;
  final bool available;

  @override
  Widget build(BuildContext context) => inline
      ? ContextActionButton(
          focusNode: focusNode,
          icon: Icon(action.icon, size: context.sizing.menuItemIconSize),
          label: action.label,
          destructive: action.destructive,
          loading: action.loading,
          disabledReason: action.disabledReason,
          onPressed: action.enabled && available ? action.onPressed : null,
        )
      : AxiMenuItem(action: action, focusNode: focusNode, available: available);
}

class AxiMenuItem extends StatefulWidget {
  const AxiMenuItem({
    super.key,
    required this.action,
    this.focusNode,
    this.autofocus = false,
    this.available = true,
  });

  final bool available;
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
            widget.available &&
            widget.action.enabled &&
            widget.action.onPressed != null &&
            !widget.action.loading;
        final VoidCallback onPressed = enabled
            ? () {
                if (widget.action.dismissOnPressed) {
                  AxiMenuDismissScope.maybeOf(context)?.dismiss();
                  FocusManager.instance.applyFocusChangesIfNeeded();
                }
                widget.action.onPressed?.call();
              }
            : () => context.showDisabledActionFeedback(
                reason: widget.action.disabledReason,
                busy: widget.action.loading,
              );
        final bool hovered = states.contains(WidgetState.hovered);
        final bool pressed = states.contains(WidgetState.pressed);
        final bool focused = states.contains(WidgetState.focused);
        final bool highlighted =
            widget.action.selected == true || hovered || pressed;
        final Color baseForeground = widget.action.destructive
            ? context.colorScheme.destructive
            : context.colorScheme.foreground;
        final Color foreground = highlighted
            ? context.colorScheme.accentForeground
            : baseForeground;
        final Color background = highlighted
            ? context.colorScheme.accent
            : context.colorScheme.background.withValues(alpha: 0);
        final textStyle =
            (context.designMode.isRefined
                    ? context.textTheme.menuLabel
                    : context.textTheme.small)
                .copyWith(color: foreground);
        final titlePainter = TextPainter(
          text: TextSpan(text: widget.action.label, style: textStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        );
        final titleLineHeight = titlePainter.preferredLineHeight;
        titlePainter.dispose();
        final Widget leadingIcon = widget.action.loading
            ? Padding(
                padding: EdgeInsetsDirectional.only(end: context.spacing.s),
                child: AxiProgressIndicator(
                  color: foreground,
                  iconSize: switch (widget.action.leading) {
                    Icon(:final size) =>
                      size ?? context.sizing.popupMenuItemIconSize,
                    _ when widget.action.icon != null =>
                      context.sizing.popupMenuItemIconSize,
                    _ => null,
                  },
                ),
              )
            : widget.action.leading != null
            ? Padding(
                padding: EdgeInsetsDirectional.only(end: context.spacing.s),
                child: IconTheme(
                  data: IconThemeData(
                    size: context.sizing.popupMenuItemIconSize,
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
                padding: EdgeInsetsDirectional.only(end: context.spacing.s),
                child: Icon(
                  widget.action.icon,
                  size: context.sizing.popupMenuItemIconSize,
                  color: foreground,
                ),
              );
        final Widget trailing = widget.action.trailing == null
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsetsDirectional.only(start: context.spacing.s),
                child: IconTheme(
                  data: IconThemeData(
                    size: context.sizing.popupMenuItemIconSize,
                    color: foreground,
                  ),
                  child: DefaultTextStyle(
                    style: context.textTheme.muted.copyWith(color: foreground),
                    child: widget.action.trailing!,
                  ),
                ),
              );

        Widget content = ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: context.sizing.popupMenuItemHeight,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.spacing.s,
              vertical: context.spacing.s,
            ),
            child: Row(
              crossAxisAlignment:
                  widget.action.leading == null &&
                      (widget.action.description != null ||
                          widget.action.descriptionChild != null)
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                if (widget.action.loading ||
                    widget.action.leading != null ||
                    widget.action.icon != null)
                  if (widget.action.leading == null &&
                      (widget.action.description != null ||
                          widget.action.descriptionChild != null))
                    SizedBox(
                      height: titleLineHeight,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: leadingIcon,
                      ),
                    )
                  else
                    leadingIcon,
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: context.spacing.xxs,
                    children: [
                      DefaultTextStyle(
                        style: textStyle,
                        child: ExcludeSemantics(
                          child:
                              widget.action.child ?? Text(widget.action.label),
                        ),
                      ),
                      if (widget.action.description != null ||
                          widget.action.descriptionChild != null)
                        DefaultTextStyle(
                          style: context.textTheme.metadata,
                          child:
                              widget.action.descriptionChild ??
                              Text(widget.action.description!),
                        ),
                    ],
                  ),
                ),
                if (widget.action.trailing != null)
                  if (widget.action.leading == null &&
                      widget.action.trailing is Icon &&
                      (widget.action.description != null ||
                          widget.action.descriptionChild != null))
                    SizedBox(
                      height: titleLineHeight,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: trailing,
                      ),
                    )
                  else
                    trailing,
              ],
            ),
          ),
        );

        content = Material(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(context.radii.squircle),
            side: focused
                ? context.borderSide.copyWith(color: context.colorScheme.ring)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: ShadFocusable(
            focusNode: focusNode,
            canRequestFocus:
                enabled ||
                widget.action.disabledReason != null ||
                (widget.action.loading &&
                    (focusNode.hasFocus ||
                        focusNode.enclosingScope?.focusedChild == focusNode)),
            autofocus: enabled && widget.autofocus,
            onKeyEvent: (node, event) {
              if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
                  (event.logicalKey != LogicalKeyboardKey.enter &&
                      event.logicalKey != LogicalKeyboardKey.numpadEnter &&
                      event.logicalKey != LogicalKeyboardKey.space)) {
                return KeyEventResult.ignored;
              }
              if (event is KeyDownEvent) onPressed.call();
              return KeyEventResult.handled;
            },
            onFocusChange: (value) => _updateState(WidgetState.focused, value),
            builder: (context, focused, child) =>
                child ?? const SizedBox.shrink(),
            child: ShadGestureDetector(
              excludeFromSemantics: true,
              cursor: enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.forbidden,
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

        if (!widget.action.loading) {
          content = AxiTapBounce(
            enabled: enabled,
            controller: _bounceController,
            scale: context.motion.buttonBounceScale,
            pressDuration: pressDuration,
            releaseDuration: releaseDuration,
            child: content,
          );
        }

        content = Opacity(
          opacity: enabled || !widget.action.dimWhenDisabled
              ? 1
              : ShadTheme.of(context).disabledOpacity,
          child: content,
        );

        return Semantics(
          button: widget.action.toggled == null,
          enabled: enabled,
          selected: widget.action.selected,
          toggled: widget.action.toggled,
          label: widget.action.label,
          hint: !enabled ? widget.action.disabledReason : null,
          value: widget.action.loading
              ? context.l10n.accessibilityLoadingLabel
              : null,
          onTap: onPressed,
          child: content,
        );
      },
    );
  }
}
