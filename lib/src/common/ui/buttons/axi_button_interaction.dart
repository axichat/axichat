// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_snack_bar.dart';
import 'package:axichat/src/common/ui/axi_tap_bounce.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_haptics.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

extension AxiDisabledActionFeedback on BuildContext {
  void showDisabledActionFeedback({String? reason, bool busy = false}) {
    final l10n = AppLocalizations.of(this);
    final message = reason ?? (busy ? l10n?.commonActionInProgress : null);
    if (message == null) return;
    AxiSnackBar.showMessage(this, message);
  }
}

final class AxiButtonGestureController extends ValueNotifier<Set<WidgetState>> {
  AxiButtonGestureController() : super(<WidgetState>{});

  final bounce = AxiTapBounceController();

  void _update(WidgetState state, bool enabled) {
    final next = Set<WidgetState>.of(value);
    if (enabled) {
      next.add(state);
    } else {
      next.remove(state);
    }
    value = next;
  }

  void hoverChanged(bool hovered) => _update(WidgetState.hovered, hovered);

  void focusChanged(bool focused) => _update(WidgetState.focused, focused);

  void tapDown(TapDownDetails details) {
    _update(WidgetState.pressed, true);
    bounce.handleTapDown(details);
  }

  void tapUp(TapUpDetails details) {
    _update(WidgetState.pressed, false);
    bounce.handleTapUp(details);
  }

  void tapCancel() {
    _update(WidgetState.pressed, false);
    bounce.handleTapCancel();
  }

  void setLongPress(bool pressed) {
    _update(WidgetState.pressed, pressed);
    bounce.setPressed(pressed);
  }

  VoidCallback? longPressAction(VoidCallback? callback) {
    final action = withSelectionHaptic(callback);
    if (action == null) return null;
    return () {
      setLongPress(false);
      action();
    };
  }
}

class AxiButtonInteraction extends StatefulWidget {
  const AxiButtonInteraction({
    super.key,
    required this.enabled,
    required this.busy,
    required this.child,
    this.loading = false,
    this.onPressed,
    this.onLongPress,
    this.focusNode,
    this.autofocus = false,
    this.skipTraversal = false,
    this.onFocusChange,
    this.selected,
    this.semanticLabel,
    this.disabledReason,
    this.semanticLink,
    this.checked,
    this.toggled,
    this.mixed,
    this.inMutuallyExclusiveGroup,
    this.secondaryShortcuts = true,
  });

  final bool enabled;
  final bool busy;
  final bool loading;
  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool skipTraversal;
  final ValueChanged<bool>? onFocusChange;
  final bool? selected;
  final String? semanticLabel;
  final String? disabledReason;
  final Uri? semanticLink;
  final bool? checked;
  final bool? toggled;
  final bool? mixed;
  final bool? inMutuallyExclusiveGroup;
  final bool secondaryShortcuts;

  @override
  State<AxiButtonInteraction> createState() => _AxiButtonInteractionState();
}

class _AxiButtonInteractionState extends State<AxiButtonInteraction> {
  FocusNode? _internalFocusNode;

  bool get _busy => widget.busy || widget.loading;
  bool get _enabled => widget.enabled && !_busy;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _internalFocusNode = FocusNode(debugLabel: 'AxiButton');
    }
  }

  @override
  void didUpdateWidget(covariant AxiButtonInteraction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode == null) {
      _internalFocusNode ??= FocusNode(debugLabel: 'AxiButton');
    }
  }

  @override
  void dispose() {
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _showDisabledFeedback() {
    if (_enabled) return;
    context.showDisabledActionFeedback(
      reason: widget.disabledReason,
      busy: _busy,
    );
  }

  void _activate() {
    if (!_enabled) {
      _showDisabledFeedback();
      return;
    }
    final onPressed = widget.onPressed;
    if (onPressed != null) {
      onPressed();
      return;
    }
    widget.onLongPress?.call();
  }

  void _activateSecondary() {
    if (_enabled) {
      widget.onLongPress?.call();
    }
  }

  void _handleFocusChange(bool focused) {
    setState(() {});
    widget.onFocusChange?.call(focused);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyRepeatEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (!HardwareKeyboard.instance.isShiftPressed &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      return KeyEventResult.handled;
    }
    if (widget.secondaryShortcuts &&
        widget.onLongPress != null &&
        ((!HardwareKeyboard.instance.isShiftPressed &&
                event.logicalKey == LogicalKeyboardKey.contextMenu) ||
            (HardwareKeyboard.instance.isShiftPressed &&
                event.logicalKey == LogicalKeyboardKey.f10))) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    assert(
      widget.semanticLabel == null || widget.semanticLabel!.trim().isNotEmpty,
      'An explicit Axi accessible name must not be blank.',
    );
    final appleRadioSelection = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS
          when widget.inMutuallyExclusiveGroup == true =>
        widget.checked,
      _ => null,
    };
    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
            const ActivateIntent(),
        const SingleActivator(
          LogicalKeyboardKey.numpadEnter,
          includeRepeats: false,
        ): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.space, includeRepeats: false):
            const ActivateIntent(),
        if (widget.secondaryShortcuts &&
            widget.onLongPress != null) ...<ShortcutActivator, Intent>{
          const SingleActivator(
            LogicalKeyboardKey.contextMenu,
            includeRepeats: false,
          ): const _AxiButtonSecondaryIntent(),
          const SingleActivator(
            LogicalKeyboardKey.f10,
            shift: true,
            includeRepeats: false,
          ): const _AxiButtonSecondaryIntent(),
        },
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          _AxiButtonSecondaryIntent: CallbackAction<_AxiButtonSecondaryIntent>(
            onInvoke: (_) {
              _activateSecondary();
              return null;
            },
          ),
        },
        child: Semantics(
          button:
              widget.semanticLink == null &&
              widget.checked == null &&
              widget.toggled == null &&
              widget.mixed != true,
          checked: widget.checked,
          toggled: widget.toggled,
          mixed: widget.mixed,
          inMutuallyExclusiveGroup: widget.inMutuallyExclusiveGroup,
          link: widget.semanticLink != null,
          linkUrl: widget.semanticLink,
          enabled: _enabled,
          selected: appleRadioSelection ?? widget.selected,
          label: widget.semanticLabel,
          hint: !_enabled
              ? widget.disabledReason
              : appleRadioSelection == false
              ? WidgetsLocalizations.of(context).radioButtonUnselectedLabel
              : null,
          value: widget.loading
              ? AppLocalizations.of(context)?.accessibilityLoadingLabel
              : widget.busy
              ? AppLocalizations.of(context)?.commonWorking
              : null,
          onTap: _activate,
          onLongPress: _enabled ? widget.onLongPress : null,
          child: ShadFocusable(
            focusNode: _focusNode,
            canRequestFocus:
                _enabled ||
                widget.disabledReason != null ||
                (_busy &&
                    (_focusNode.hasFocus ||
                        _focusNode.enclosingScope?.focusedChild == _focusNode)),
            autofocus: widget.autofocus,
            skipTraversal:
                widget.skipTraversal ||
                (!_enabled && widget.disabledReason == null),
            onFocusChange: _handleFocusChange,
            onKeyEvent: _handleKeyEvent,
            builder: (_, _, child) => child!,
            child: MouseRegion(
              cursor: _enabled
                  ? MouseCursor.defer
                  : SystemMouseCursors.forbidden,
              child: GestureDetector(
                excludeFromSemantics: true,
                behavior: HitTestBehavior.opaque,
                onTap: _showDisabledFeedback,
                child: ExcludeSemantics(
                  excluding: widget.semanticLabel != null,
                  child: SelectionContainer.disabled(child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AxiButtonSecondaryIntent extends Intent {
  const _AxiButtonSecondaryIntent();
}
