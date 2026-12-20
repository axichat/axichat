// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_action_icons.dart';
import 'package:axichat/src/common/ui/axi_menu.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_popover.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/axi_tooltip.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef AxiDropdownSelectedBuilder<T> =
    Widget Function(BuildContext context, T value);
typedef AxiDropdownOptionBuilder<T> =
    Widget Function(
      BuildContext context,
      AxiDropdownOption<T> option,
      bool selected,
    );

class AxiDropdownOption<T> {
  const AxiDropdownOption({
    required this.value,
    required this.label,
    this.child,
    this.selectedChild,
    this.sectionLabel,
    this.leading,
    this.trailing,
    this.enabled = true,
  });

  final T value;
  final String label;
  final Widget? child;
  final Widget? selectedChild;
  final String? sectionLabel;
  final Widget? leading;
  final Widget? trailing;
  final bool enabled;
}

class AxiDropdown<T> extends StatefulWidget {
  const AxiDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.allowReselect = false,
    this.enabled = true,
    this.busy = false,
    this.selectedBuilder,
    this.optionBuilder,
    this.buttonSize = AxiButtonSize.sm,
    this.widthBehavior = AxiButtonWidth.fit,
    this.minWidth,
    this.maxWidth,
    this.maxHeight,
    this.decoration,
    this.padding,
    this.trailing,
    this.closeOnTapOutside = true,
    this.tooltip,
    this.semanticLabel,
    this.groupId,
  });

  final T value;
  final List<AxiDropdownOption<T>> options;
  final ValueChanged<T>? onChanged;
  final bool allowReselect;
  final bool enabled;
  final bool busy;
  final AxiDropdownSelectedBuilder<T>? selectedBuilder;
  final AxiDropdownOptionBuilder<T>? optionBuilder;
  final AxiButtonSize buttonSize;
  final AxiButtonWidth widthBehavior;
  final double? minWidth;
  final double? maxWidth;
  final double? maxHeight;
  final ShadDecoration? decoration;
  final EdgeInsets? padding;
  final Widget? trailing;
  final bool closeOnTapOutside;
  final String? tooltip;
  final String? semanticLabel;
  final Object? groupId;

  @override
  State<AxiDropdown<T>> createState() => _AxiDropdownState<T>();
}

class _AxiDropdownState<T> extends State<AxiDropdown<T>> {
  final FocusNode _triggerFocus = FocusNode(debugLabel: 'Dropdown');
  late final AxiPopoverController _popoverController;
  final AxiTapBounceController _bounceController = AxiTapBounceController();
  final ValueNotifier<Set<WidgetState>> _triggerStates =
      ValueNotifier<Set<WidgetState>>(<WidgetState>{});

  @override
  void initState() {
    super.initState();
    _popoverController = AxiPopoverController();
  }

  @override
  void didUpdateWidget(covariant AxiDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_popoverController.isOpen && !_enabled) {
      _popoverController.hide();
    }
  }

  @override
  void dispose() {
    _triggerFocus.dispose();
    _triggerStates.dispose();
    _popoverController.dispose();
    super.dispose();
  }

  bool get _enabled =>
      widget.enabled &&
      !widget.busy &&
      widget.onChanged != null &&
      widget.options.isNotEmpty;

  AxiDropdownOption<T>? get _selectedOption {
    for (final option in widget.options) {
      if (option.value == widget.value) {
        return option;
      }
    }
    return null;
  }

  void _updateTriggerState(WidgetState state, bool enabled) {
    final next = Set<WidgetState>.from(_triggerStates.value);
    if (enabled) {
      next.add(state);
    } else {
      next.remove(state);
    }
    _triggerStates.value = next;
  }

  void _select(AxiDropdownOption<T> option) {
    if (!_enabled || !option.enabled) {
      return;
    }
    _popoverController.hide();
    if (option.value != widget.value || widget.allowReselect) {
      widget.onChanged?.call(option.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedOption;
    final selectedChild =
        widget.selectedBuilder?.call(context, widget.value) ??
        selected?.selectedChild ??
        selected?.child ??
        Text(selected?.label ?? '');
    final trigger = _AxiDropdownTrigger(
      enabled: _enabled,
      busy: widget.busy,
      focusNode: _triggerFocus,
      bounceController: _bounceController,
      statesListenable: _triggerStates,
      onStateChanged: _updateTriggerState,
      onToggle: _popoverController.toggle,
      onActivate: () {
        if (_enabled) {
          _popoverController.toggle();
        }
      },
      buttonSize: widget.buttonSize,
      widthBehavior: widget.widthBehavior,
      minWidth: widget.minWidth,
      maxWidth: widget.maxWidth,
      decoration: widget.decoration,
      padding: widget.padding,
      trailing: widget.trailing,
      tooltip: widget.tooltip,
      semanticLabel: widget.semanticLabel,
      child: selectedChild,
    );
    return AxiPopover(
      controller: _popoverController,
      scrollableMenu: true,
      closeOnAnchorScroll: false,
      closeOnTapOutside: widget.closeOnTapOutside,
      padding: EdgeInsets.zero,
      decoration: ShadDecoration.none,
      shadows: const <BoxShadow>[],
      groupId: widget.groupId,
      popover: (context) {
        return AxiMenu(
          minWidth: widget.minWidth,
          maxWidth: widget.maxWidth,
          maxHeight: widget.maxHeight,
          initialItemKey: _enabled && selected != null && selected.enabled
              ? ValueKey<T>(selected.value)
              : null,
          actions: [
            for (final option in widget.options)
              AxiMenuAction(
                key: ValueKey<T>(option.value),
                label: option.label,
                sectionLabel: option.sectionLabel,
                child:
                    widget.optionBuilder?.call(
                      context,
                      option,
                      option.value == widget.value,
                    ) ??
                    option.child,
                leading: option.leading,
                trailing: option.value == widget.value
                    ? const Icon(LucideIcons.check)
                    : option.trailing,
                enabled: _enabled && option.enabled,
                selected: option.value == widget.value,
                onPressed: _enabled && option.enabled
                    ? () => _select(option)
                    : null,
              ),
          ],
        );
      },
      child: trigger,
    );
  }
}

class _AxiDropdownTrigger extends StatelessWidget {
  const _AxiDropdownTrigger({
    required this.child,
    required this.enabled,
    required this.busy,
    required this.focusNode,
    required this.bounceController,
    required this.statesListenable,
    required this.onStateChanged,
    required this.onToggle,
    required this.onActivate,
    required this.buttonSize,
    required this.widthBehavior,
    this.minWidth,
    this.maxWidth,
    this.decoration,
    this.padding,
    this.trailing,
    this.tooltip,
    this.semanticLabel,
  });

  final Widget child;
  final bool enabled;
  final bool busy;
  final FocusNode focusNode;
  final AxiTapBounceController bounceController;
  final ValueListenable<Set<WidgetState>> statesListenable;
  final void Function(WidgetState state, bool enabled) onStateChanged;
  final VoidCallback onToggle;
  final VoidCallback onActivate;
  final AxiButtonSize buttonSize;
  final AxiButtonWidth widthBehavior;
  final double? minWidth;
  final double? maxWidth;
  final ShadDecoration? decoration;
  final EdgeInsets? padding;
  final Widget? trailing;
  final String? tooltip;
  final String? semanticLabel;

  bool get _usesDecorator => decoration != null || padding != null;

  bool get _isFormField =>
      widthBehavior == AxiButtonWidth.expand &&
      buttonSize == AxiButtonSize.regular;

  bool get _canRequestFocus =>
      enabled ||
      (busy &&
          (focusNode.hasFocus ||
              focusNode.enclosingScope?.focusedChild == focusNode));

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
      valueListenable: statesListenable,
      child: Row(
        mainAxisSize: widthBehavior == AxiButtonWidth.expand
            ? MainAxisSize.max
            : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widthBehavior == AxiButtonWidth.expand)
            Expanded(child: child)
          else
            Flexible(child: child),
          SizedBox(width: buttonSize.gap(context.spacing)),
          if (trailing != null)
            context.actionIconSlot(trailing!)
          else
            Icon(
              context.actionIcon(LucideIcons.chevronDown),
              size: context.sizing.menuItemIconSize,
            ),
        ],
      ),
      builder: (context, states, contents) {
        final focused = states.contains(WidgetState.focused);
        final colors = context.colorScheme;
        final hovered = states.contains(WidgetState.hovered);
        final pressed = states.contains(WidgetState.pressed);
        final active = focused || (enabled && (hovered || pressed));
        final border = decoration?.border;
        final compact =
            (_isFormField || border != null) &&
            EnvScope.maybeOf(context)?.isDesktopPlatform == true;
        Widget trigger;
        if (_usesDecorator) {
          final foreground = enabled
              ? colors.foreground
              : colors.mutedForeground;
          final radius = BorderRadius.circular(context.radii.button);
          trigger = ShadDecorator(
            focused: focused,
            decoration: compact
                ? decoration?.copyWith(
                    color: active ? colors.accent : decoration?.color,
                    border: border?.copyWith(radius: radius),
                    focusedBorder: ShadBorder.all(
                      radius: radius,
                      color: colors.ring,
                      width: context.borderSide.width,
                    ),
                  )
                : decoration,
            child: Padding(
              padding: compact && border != null
                  ? AxiButtonSize.toolbar
                        .padding(context.spacing)
                        .subtract(border.toBorder().dimensions)
                        .clamp(EdgeInsets.zero, EdgeInsetsGeometry.infinity)
                  : padding ?? buttonSize.padding(context.spacing),
              child: contents,
            ),
          );
          trigger = IconTheme.merge(
            data: IconThemeData(color: foreground),
            child: DefaultTextStyle.merge(
              style: context.textTheme.small.copyWith(color: foreground),
              child: trigger,
            ),
          );
          if (compact) {
            trigger = ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: context.sizing.compactControlSize,
              ),
              child: trigger,
            );
          }
        } else {
          final background = active ? colors.accent : colors.secondary;
          final foreground = active
              ? colors.accentForeground
              : colors.secondaryForeground;
          final disabledForeground = colors.mutedForeground;
          final triggerForeground = enabled ? foreground : disabledForeground;
          Widget content = ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: compact
                  ? context.sizing.compactControlSize
                  : buttonSize.minHeight(context.sizing),
            ),
            child: Padding(
              padding: compact
                  ? AxiButtonSize.toolbar.padding(context.spacing)
                  : _isFormField
                  ? ShadTheme.of(context).inputTheme.padding ??
                        buttonSize.padding(context.spacing)
                  : buttonSize.padding(context.spacing),
              child: contents,
            ),
          );
          content = IconTheme.merge(
            data: IconThemeData(color: triggerForeground),
            child: DefaultTextStyle(
              style: _isFormField
                  ? context.textTheme.fieldInput.copyWith(
                      color: triggerForeground,
                    )
                  : context.textTheme.small.copyWith(color: triggerForeground),
              textAlign: widthBehavior == AxiButtonWidth.expand
                  ? TextAlign.start
                  : TextAlign.center,
              child: content,
            ),
          );
          trigger = Material(
            color: background,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(
                buttonSize.cornerRadius(context.radii),
              ),
              side: BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: content,
          );
        }
        if (compact) {
          trigger = Padding(
            padding: EdgeInsets.symmetric(
              vertical: context.sizing.compactInputInset,
            ),
            child: trigger,
          );
        }
        if (minWidth != null || maxWidth != null) {
          trigger = ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: minWidth ?? 0,
              maxWidth: maxWidth ?? double.infinity,
            ),
            child: trigger,
          );
        }
        trigger = ShadFocusable(
          focusNode: focusNode,
          canRequestFocus: _canRequestFocus,
          onFocusChange: (value) => onStateChanged(WidgetState.focused, value),
          builder: (context, focused, child) =>
              child ?? const SizedBox.shrink(),
          child: ShadGestureDetector(
            supportedDevices: enabled ? null : const {},
            excludeFromSemantics: true,
            cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
            behavior: HitTestBehavior.opaque,
            hoverStrategies: ShadTheme.of(context).hoverStrategies,
            onHoverChange: enabled
                ? (value) => onStateChanged(WidgetState.hovered, value)
                : null,
            onTap: enabled ? onToggle : null,
            onTapDown: enabled
                ? (details) {
                    onStateChanged(WidgetState.pressed, true);
                    bounceController.handleTapDown(details);
                  }
                : null,
            onTapUp: enabled
                ? (details) {
                    onStateChanged(WidgetState.pressed, false);
                    bounceController.handleTapUp(details);
                  }
                : null,
            onTapCancel: enabled
                ? () {
                    onStateChanged(WidgetState.pressed, false);
                    bounceController.handleTapCancel();
                  }
                : null,
            child: trigger,
          ),
        );
        if (_usesDecorator) {
          trigger = Material(color: Colors.transparent, child: trigger);
        }
        trigger = _AxiDropdownKeyboardActivation(
          onActivate: onActivate,
          child: trigger,
        );
        trigger = ExcludeFocusTraversal(
          excluding: busy,
          child: AxiTapBounce(
            enabled: enabled,
            controller: bounceController,
            scale: buttonSize == AxiButtonSize.sm
                ? context.motion.buttonCompactBounceScale
                : context.motion.buttonBounceScale,
            pressDuration: pressDuration,
            releaseDuration: releaseDuration,
            child: trigger,
          ),
        );
        trigger = Opacity(
          opacity: enabled ? 1 : ShadTheme.of(context).disabledOpacity,
          child: trigger,
        );
        if (tooltip != null) {
          trigger = AxiTooltip(
            builder: (context) =>
                Text(tooltip!, style: context.textTheme.muted),
            child: trigger,
          );
        }
        return Semantics(
          button: true,
          enabled: enabled,
          label: semanticLabel ?? tooltip,
          value: busy ? context.l10n.accessibilityLoadingLabel : null,
          onTap: enabled ? onToggle : null,
          child: trigger,
        );
      },
    );
  }
}

class _AxiDropdownKeyboardActivation extends StatelessWidget {
  const _AxiDropdownKeyboardActivation({
    required this.onActivate,
    required this.child,
  });

  final VoidCallback onActivate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onActivate();
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}
