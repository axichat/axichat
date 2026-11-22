// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_modal_feedback.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

extension AxiDisabledActionFeedback on BuildContext {
  void showDisabledActionFeedback({String? reason, bool busy = false}) {
    final messenger = ScaffoldMessenger.maybeOf(this);
    final l10n = AppLocalizations.of(this);
    final message =
        reason ??
        (busy ? l10n?.commonActionInProgress : l10n?.commonActionUnavailable);
    if (message == null) return;
    if (AxiModalFeedback.showMessage(this, message)) return;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AxiSnackBar(
          content: Text(message),
          duration: motion.shortSnackBarDuration,
        ),
      );
  }
}

class AxiButtonInteraction extends StatefulWidget {
  const AxiButtonInteraction({
    super.key,
    required this.enabled,
    required this.busy,
    this.loading = false,
    required this.child,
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

  void _activate() {
    if (!_enabled) {
      context.showDisabledActionFeedback(
        reason: widget.disabledReason,
        busy: _busy,
      );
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
              widget.mixed != true,
          checked: widget.checked,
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
            builder: (context, focused, child) => child!,
            child: ShadGestureDetector(
              cursor: _enabled
                  ? MouseCursor.defer
                  : SystemMouseCursors.forbidden,
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTap: !_enabled ? _activate : null,
              child: ExcludeSemantics(
                excluding: widget.semanticLabel != null,
                child: SelectionContainer.disabled(child: widget.child),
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
