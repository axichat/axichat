// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math';
import 'dart:ui' as ui;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_editable_text.dart' as axi;
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_spell_check.dart';
import 'package:axichat/src/common/ui/axi_system_context_menu.dart';
import 'package:axichat/src/common/ui/axi_text_selection.dart';
import 'package:axichat/src/common/ui/typing_text_input.dart';
import 'package:cupertino_ui/cupertino_ui.dart' hide SpellCheckConfiguration;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' hide SpellCheckConfiguration;
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const double _transparentCursorAlpha = 0.0;
const double _enabledOpacity = 1.0;
const int _singleLineCount = 1;

enum AxiInputVariant { outlined, underline, ghost, plain }

class AxiInput extends StatefulWidget {
  const AxiInput({
    super.key,
    this.initialValue,
    this.placeholder,
    this.semanticsLabel,
    this.controller,
    this.focusNode,
    this.decoration,
    this.variant = AxiInputVariant.ghost,
    this.undoController,
    TextInputType? keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.style,
    this.strutStyle,
    this.textAlign = TextAlign.start,
    this.textDirection,
    this.readOnly = false,
    this.canRequestFocus = true,
    this.retainInputConnectionOnReadOnly = false,
    this.showCursor,
    this.autofocus = false,
    this.obscuringCharacter = '•',
    this.obscureText = false,
    this.autocorrect = true,
    SmartDashesType? smartDashesType,
    SmartQuotesType? smartQuotesType,
    this.enableSuggestions = true,
    this.maxLines = _singleLineCount,
    this.minLines,
    this.expands = false,
    this.maxLength,
    this.maxLengthEnforcement,
    this.onChanged,
    this.onEditingComplete,
    this.onSubmitted,
    this.onAppPrivateCommand,
    this.inputFormatters,
    this.enabled = true,
    this.cursorWidth = 2.0,
    this.cursorHeight,
    this.cursorRadius,
    this.cursorOpacityAnimates,
    this.cursorColor,
    this.selectionHeightStyle = ui.BoxHeightStyle.tight,
    this.selectionWidthStyle = ui.BoxWidthStyle.tight,
    this.keyboardAppearance,
    this.scrollPadding = const EdgeInsets.all(20),
    this.dragStartBehavior = DragStartBehavior.start,
    bool? enableInteractiveSelection,
    this.selectionControls,
    this.onPressed,
    this.onPressedAlwaysCalled = false,
    this.onPressedOutside,
    this.mouseCursor,
    this.scrollController,
    this.scrollPhysics,
    this.autofillHints = const <String>[],
    this.contentInsertionConfiguration,
    this.clipBehavior = Clip.hardEdge,
    this.restorationId,
    this.enableIMEPersonalizedLearning = true,
    this.contextMenuBuilder,
    this.spellCheckConfiguration,
    this.magnifierConfiguration = TextMagnifierConfiguration.disabled,
    this.selectionColor,
    this.padding,
    this.leading,
    this.trailing,
    this.mainAxisAlignment,
    this.crossAxisAlignment,
    this.placeholderStyle,
    this.placeholderAlignment,
    this.inputPadding,
    this.gap,
    this.constraints,
    this.stylusHandwritingEnabled =
        axi.EditableText.defaultStylusHandwritingEnabled,
    this.groupId,
    this.scrollbarPadding,
  }) : smartDashesType =
           smartDashesType ??
           (obscureText ? SmartDashesType.disabled : SmartDashesType.enabled),
       smartQuotesType =
           smartQuotesType ??
           (obscureText ? SmartQuotesType.disabled : SmartQuotesType.enabled),
       keyboardType =
           keyboardType ??
           (maxLines == 1 ? TextInputType.text : TextInputType.multiline),
       enableInteractiveSelection =
           enableInteractiveSelection ?? (!readOnly || !obscureText),
       assert(
         initialValue == null || controller == null,
         'Either initialValue or controller must be specified',
       );

  final String? initialValue;

  final Widget? placeholder;

  final String? semanticsLabel;

  final TextEditingController? controller;

  final FocusNode? focusNode;

  final ShadDecoration? decoration;

  final AxiInputVariant variant;

  final UndoHistoryController? undoController;

  final TextInputType keyboardType;

  final TextInputAction? textInputAction;

  final TextCapitalization textCapitalization;

  final TextStyle? style;

  final StrutStyle? strutStyle;

  final TextAlign textAlign;

  final TextDirection? textDirection;

  final bool readOnly;
  final bool canRequestFocus;

  final bool retainInputConnectionOnReadOnly;

  final bool? showCursor;

  final bool autofocus;

  final String obscuringCharacter;

  final bool obscureText;

  final bool autocorrect;

  final SmartDashesType smartDashesType;

  final SmartQuotesType smartQuotesType;

  final bool enableSuggestions;

  final int? maxLines;

  final int? minLines;

  final bool expands;

  final int? maxLength;

  final MaxLengthEnforcement? maxLengthEnforcement;

  final ValueChanged<String>? onChanged;

  final VoidCallback? onEditingComplete;

  final ValueChanged<String>? onSubmitted;

  final AppPrivateCommandCallback? onAppPrivateCommand;

  final List<TextInputFormatter>? inputFormatters;

  final bool enabled;

  final double cursorWidth;

  final double? cursorHeight;

  final Radius? cursorRadius;

  final bool? cursorOpacityAnimates;

  final Color? cursorColor;

  final ui.BoxHeightStyle selectionHeightStyle;

  final ui.BoxWidthStyle selectionWidthStyle;

  final Brightness? keyboardAppearance;

  final EdgeInsets scrollPadding;

  final DragStartBehavior dragStartBehavior;

  final bool enableInteractiveSelection;

  final TextSelectionControls? selectionControls;

  final GestureTapCallback? onPressed;

  final bool onPressedAlwaysCalled;

  final TapRegionCallback? onPressedOutside;

  final MouseCursor? mouseCursor;

  final ScrollController? scrollController;

  final ScrollPhysics? scrollPhysics;

  final Iterable<String>? autofillHints;

  final ContentInsertionConfiguration? contentInsertionConfiguration;

  final Clip clipBehavior;

  final String? restorationId;

  final bool stylusHandwritingEnabled;

  final bool enableIMEPersonalizedLearning;

  final axi.EditableTextContextMenuBuilder? contextMenuBuilder;

  final SpellCheckConfiguration? spellCheckConfiguration;

  final TextMagnifierConfiguration magnifierConfiguration;

  final Color? selectionColor;

  final EdgeInsets? padding;

  final Widget? leading;

  final Widget? trailing;

  final MainAxisAlignment? mainAxisAlignment;

  final CrossAxisAlignment? crossAxisAlignment;

  final TextStyle? placeholderStyle;

  final Alignment? placeholderAlignment;

  final EdgeInsets? inputPadding;

  final double? gap;

  final BoxConstraints? constraints;

  final Object? groupId;

  final EdgeInsets? scrollbarPadding;

  static const int noMaxLength = -1;

  bool get selectionEnabled => enableInteractiveSelection;

  @override
  State<AxiInput> createState() => AxiInputState();
}

extension _SeparatedWidgets on List<Widget> {
  List<Widget> separatedBy(Widget separator) {
    if (isEmpty) {
      return this;
    }
    final List<Widget> separated = <Widget>[];
    final int lastIndex = length - 1;
    for (var index = 0; index < length; index += 1) {
      separated.add(this[index]);
      if (index != lastIndex) {
        separated.add(separator);
      }
    }
    return separated;
  }
}

class AxiInputState extends State<AxiInput>
    with RestorationMixin
    implements AxiTextSelectionGestureDetectorBuilderDelegate {
  static Widget _defaultContextMenuBuilder(
    BuildContext context,
    axi.EditableTextState editableState,
  ) => _AxiInputContextMenu(editableTextState: editableState);

  // ignore: use_late_for_private_fields_and_variables
  FocusNode? _focusNode;
  FocusNode get effectiveFocusNode =>
      widget.focusNode ?? (_focusNode ??= FocusNode());
  final hasFocus = ValueNotifier(false);
  RestorableTextEditingController? _controller;
  TextEditingController get _sourceController =>
      widget.controller ?? _controller!.value;
  TypingTextEditingController? _typingController;
  TextEditingController get effectiveController => _typingController!;
  bool _showSelectionHandles = false;
  final _groupId = UniqueKey();

  ScrollController? _scrollController;

  ScrollController get effectiveScrollController =>
      widget.scrollController ?? _scrollController!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _focusNode = FocusNode();
    }
    effectiveFocusNode.canRequestFocus =
        widget.enabled && widget.canRequestFocus;
    effectiveFocusNode.addListener(onFocusChange);
    FocusManager.instance.addHighlightModeListener(_onHighlightModeChanged);

    if (widget.controller == null) {
      _createLocalController(TextEditingValue(text: widget.initialValue ?? ''));
    }
    if (widget.scrollController == null) _scrollController = ScrollController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _typingController ??= TypingTextEditingController(
      source: _sourceController,
    );
  }

  @override
  void didUpdateWidget(AxiInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      (oldWidget.focusNode ?? _focusNode)?.removeListener(onFocusChange);
      effectiveFocusNode.addListener(onFocusChange);
    }
    if (widget.controller == null && oldWidget.controller != null) {
      _createLocalController(oldWidget.controller!.value);
    } else if (widget.controller != null && oldWidget.controller == null) {
      unregisterFromRestoration(_controller!);
      _controller!.dispose();
      _controller = null;
    }
    _typingController!.updateSource(_sourceController, null);

    if (widget.focusNode != oldWidget.focusNode ||
        widget.enabled != oldWidget.enabled ||
        widget.canRequestFocus != oldWidget.canRequestFocus ||
        widget.readOnly != oldWidget.readOnly) {
      final canRequestFocus = widget.enabled && widget.canRequestFocus;
      if (!canRequestFocus && effectiveFocusNode.hasFocus) {
        effectiveFocusNode.unfocus(disposition: UnfocusDisposition.scope);
      }
      effectiveFocusNode.canRequestFocus = canRequestFocus;
      if (effectiveFocusNode.hasFocus &&
          effectiveController.selection.isCollapsed) {
        _showSelectionHandles = widget.enabled && !widget.readOnly;
      }
    }
  }

  @override
  void dispose() {
    effectiveFocusNode.removeListener(onFocusChange);
    FocusManager.instance.removeHighlightModeListener(_onHighlightModeChanged);

    _focusNode?.dispose();
    hasFocus.dispose();
    _controller?.dispose();
    _typingController?.dispose();
    _scrollController?.dispose();
    super.dispose();
  }

  void _onHighlightModeChanged(FocusHighlightMode mode) {
    if (hasFocus.value) setState(() {});
  }

  void _registerController() {
    assert(_controller != null);
    registerForRestoration(_controller!, 'controller');
  }

  void _createLocalController([TextEditingValue? value]) {
    assert(_controller == null);
    _controller = value == null
        ? RestorableTextEditingController()
        : RestorableTextEditingController.fromValue(value);
    if (!restorePending) {
      _registerController();
    }
  }

  void onFocusChange() {
    hasFocus.value = effectiveFocusNode.hasFocus;
  }

  @override
  final GlobalKey<axi.EditableTextState> editableTextKey =
      GlobalKey<axi.EditableTextState>();

  late final _selectionGestureDetectorBuilder =
      _AxiInputSelectionGestureDetectorBuilder(state: this);

  @override
  bool get forcePressEnabled {
    return switch (Theme.of(context).platform) {
      TargetPlatform.iOS => true,
      _ => false,
    };
  }

  @override
  bool get selectionEnabled => widget.enableInteractiveSelection;

  @override
  String? get restorationId => widget.restorationId;

  axi.EditableTextState? get _editableText => editableTextKey.currentState;

  bool get isMultiline {
    final int? maxLines = widget.obscureText
        ? _singleLineCount
        : widget.maxLines;
    return maxLines != _singleLineCount;
  }

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    if (_controller != null) _registerController();
    _typingController?.updateSource(_sourceController, null);
  }

  void _handleSelectionChanged(
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    final willShowSelectionHandles = _shouldShowSelectionHandles(cause);
    if (willShowSelectionHandles != _showSelectionHandles) {
      setState(() {
        _showSelectionHandles = willShowSelectionHandles;
      });
    }

    switch (Theme.of(context).platform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
      case TargetPlatform.fuchsia:
      case TargetPlatform.android:
        if (cause == SelectionChangedCause.longPress) {
          _editableText?.bringIntoView(selection.extent);
        }
    }

    switch (Theme.of(context).platform) {
      case TargetPlatform.iOS:
      case TargetPlatform.fuchsia:
      case TargetPlatform.android:
        break;
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        if (cause == SelectionChangedCause.drag) {
          _editableText?.hideToolbar();
        }
    }
  }

  bool _shouldShowSelectionHandles(SelectionChangedCause? cause) {
    if (!_selectionGestureDetectorBuilder.shouldShowSelectionToolbar) {
      return false;
    }

    if (cause == SelectionChangedCause.keyboard) {
      return false;
    }

    if (widget.readOnly && effectiveController.selection.isCollapsed) {
      return false;
    }

    if (!widget.enabled) {
      return false;
    }

    if (cause == SelectionChangedCause.longPress ||
        // ignore: deprecated_member_use
        cause == SelectionChangedCause.scribble) {
      return true;
    }

    if (effectiveController.text.isNotEmpty) {
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final effectiveTextStyle = theme.textTheme.muted
        .merge(theme.inputTheme.style)
        .copyWith(color: theme.colorScheme.foreground)
        .merge(widget.style);

    final double borderWidth = context.borderSide.width;
    final compact =
        EnvScope.maybeOf(context)?.isDesktopPlatform == true &&
        (widget.variant == AxiInputVariant.outlined ||
            widget.variant == AxiInputVariant.ghost) &&
        !widget.expands &&
        (widget.minLines == null || widget.minLines == _singleLineCount);
    final radius = compact
        ? BorderRadius.circular(context.radii.button)
        : context.radius;
    final ShadBorder ghostBorder = ShadBorder(canMerge: false, radius: radius);
    final outlinedDecoration = ShadDecoration(
      border: ShadBorder.all(
        color: theme.colorScheme.border,
        width: borderWidth,
        radius: radius,
      ),
      focusedBorder: ShadBorder.all(
        color: theme.colorScheme.primary,
        width: borderWidth,
        radius: radius,
      ),
      errorBorder: ShadBorder.all(
        color: theme.colorScheme.destructive,
        width: borderWidth,
        radius: radius,
      ),
    );
    final effectiveDecoration = switch (widget.variant) {
      AxiInputVariant.outlined =>
        outlinedDecoration
            .merge(theme.inputTheme.decoration)
            .merge(widget.decoration),
      AxiInputVariant.underline =>
        (widget.decoration ?? const ShadDecoration()).copyWith(
          border: ShadBorder(
            canMerge: false,
            bottom: ShadBorderSide(
              color: theme.colorScheme.border,
              width: borderWidth,
            ),
          ),
          focusedBorder: ShadBorder(
            canMerge: false,
            bottom: ShadBorderSide(
              color: theme.colorScheme.primary,
              width: borderWidth,
            ),
          ),
          errorBorder: ShadBorder(
            canMerge: false,
            bottom: ShadBorderSide(
              color: theme.colorScheme.destructive,
              width: borderWidth,
            ),
          ),
          secondaryBorder: ShadBorder.none,
          secondaryFocusedBorder: ShadBorder.none,
          secondaryErrorBorder: ShadBorder.none,
          disableSecondaryBorder: true,
        ),
      AxiInputVariant.ghost => ShadDecoration(
        canMerge: false,
        color: theme.colorScheme.muted,
        border: ghostBorder,
        focusedBorder: ghostBorder,
        errorBorder: ShadBorder.all(
          color: theme.colorScheme.destructive,
          width: borderWidth,
          radius: radius,
        ),
        secondaryBorder: ShadBorder.none,
        secondaryFocusedBorder: ShadBorder.none,
        secondaryErrorBorder: ShadBorder.none,
        disableSecondaryBorder: true,
        hasError: widget.decoration?.hasError,
      ),
      AxiInputVariant.plain => ShadDecoration.none,
    };

    final fallbackPadding = switch (widget.variant) {
      AxiInputVariant.outlined =>
        theme.inputTheme.padding ??
            EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
      AxiInputVariant.underline => EdgeInsets.symmetric(
        horizontal: context.spacing.xs,
        vertical: context.spacing.s,
      ),
      AxiInputVariant.ghost => EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.s,
      ),
      AxiInputVariant.plain => EdgeInsets.zero,
    };
    final padding = (widget.padding ?? fallbackPadding).resolve(
      Directionality.of(context),
    );
    final effectivePadding = compact
        ? padding.copyWith(top: context.spacing.s, bottom: context.spacing.s)
        : padding;
    final padRow = !compact && (widget.padding != null || isMultiline);

    final effectiveInputPadding =
        widget.inputPadding ?? theme.inputTheme.inputPadding ?? EdgeInsets.zero;

    final effectivePlaceholderStyle = theme.textTheme.muted
        .merge(theme.inputTheme.placeholderStyle)
        .merge(widget.placeholderStyle);

    final effectivePlaceholderAlignment =
        widget.placeholderAlignment ??
        theme.inputTheme.placeholderAlignment ??
        Alignment.topLeft;

    final effectiveMainAxisAlignment =
        widget.mainAxisAlignment ??
        theme.inputTheme.mainAxisAlignment ??
        MainAxisAlignment.start;

    final effectiveCrossAxisAlignment =
        widget.crossAxisAlignment ??
        theme.inputTheme.crossAxisAlignment ??
        CrossAxisAlignment.center;
    final effectiveMouseCursor =
        widget.mouseCursor ?? WidgetStateMouseCursor.textable;

    final effectiveGap =
        widget.gap ?? theme.inputTheme.gap ?? context.spacing.s;

    final defaultSelectionControls = switch (Theme.of(context).platform) {
      TargetPlatform.iOS => cupertinoTextSelectionHandleControls,
      TargetPlatform.macOS => cupertinoDesktopTextSelectionHandleControls,
      TargetPlatform.android ||
      TargetPlatform.fuchsia => materialTextSelectionHandleControls,
      TargetPlatform.linux ||
      TargetPlatform.windows => desktopTextSelectionHandleControls,
    };
    final effectiveSelectionControls =
        widget.selectionControls ?? defaultSelectionControls;

    final effectiveContextMenuBuilder =
        widget.contextMenuBuilder ?? _defaultContextMenuBuilder;
    final Color resolvedCursorColor =
        widget.cursorColor ?? theme.colorScheme.primary;
    final Color transparentCursorColor = resolvedCursorColor.withValues(
      alpha: _transparentCursorAlpha,
    );

    final effectiveMaxLengthEnforcement =
        widget.maxLengthEnforcement ??
        LengthLimitingTextInputFormatter.getDefaultMaxLengthEnforcement(
          Theme.of(context).platform,
        );

    final effectiveInputFormatters = <TextInputFormatter>[
      ...?widget.inputFormatters,
      if (widget.maxLength != null)
        LengthLimitingTextInputFormatter(
          widget.maxLength,
          maxLengthEnforcement: effectiveMaxLengthEnforcement,
        ),
    ];
    final bool isObscured = widget.obscureText;
    final int? effectiveMaxLines = isObscured
        ? _singleLineCount
        : widget.maxLines;
    final int? effectiveMinLines = isObscured
        ? _singleLineCount
        : widget.minLines;
    final bool effectiveExpands = isObscured ? false : widget.expands;

    final textScaler = MediaQuery.textScalerOf(context);

    final maxFontSize = max(
      (effectivePlaceholderStyle.fontSize ?? 0) *
          (effectivePlaceholderStyle.height ?? 0),
      (effectiveTextStyle.fontSize ?? 0) * (effectiveTextStyle.height ?? 0),
    );
    final maxFontSizeScaled = textScaler.scale(maxFontSize);

    final effectiveConstraints =
        widget.constraints ?? BoxConstraints(minHeight: maxFontSizeScaled);

    final effectiveGroupId = widget.groupId ?? _groupId;

    final Widget
    inputBody = _selectionGestureDetectorBuilder.buildGestureDetector(
      behavior: HitTestBehavior.translucent,
      child: ValueListenableBuilder(
        valueListenable: hasFocus,
        builder: (context, focused, _) {
          return ValueListenableBuilder(
            valueListenable: effectiveController,
            builder: (context, textEditingValue, child) {
              final Widget decoratedInput = _AxiInputSurface(
                variant: widget.variant,
                radius: radius,
                compact: compact,
                decoration: effectiveDecoration,
                focused:
                    focused &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional,
                child: Container(
                  constraints:
                      compact ||
                          widget.variant == AxiInputVariant.outlined ||
                          (widget.padding == null &&
                              widget.variant != AxiInputVariant.plain)
                      ? BoxConstraints(minHeight: context.sizing.inputHeight)
                      : null,
                  padding: padRow
                      ? effectivePadding
                      : EdgeInsets.only(
                          left: effectivePadding.left,
                          right: effectivePadding.right,
                        ),
                  child: Row(
                    mainAxisAlignment: effectiveMainAxisAlignment,
                    crossAxisAlignment: effectiveCrossAxisAlignment,
                    children: [
                      if (widget.leading != null) widget.leading!,
                      Flexible(
                        child: Padding(
                          padding: padRow
                              ? EdgeInsets.zero
                              : EdgeInsets.only(
                                  top: effectivePadding.top,
                                  bottom: effectivePadding.bottom,
                                ),
                          child: Semantics(
                            label: widget.semanticsLabel,
                            child: ConstrainedBox(
                              constraints: effectiveConstraints,
                              child: Padding(
                                padding: effectiveInputPadding,
                                child: Stack(
                                  fit: effectiveExpands
                                      ? StackFit.passthrough
                                      : StackFit.loose,
                                  children: [
                                    if (textEditingValue.text.isEmpty &&
                                        widget.placeholder != null)
                                      IgnorePointer(
                                        child: Align(
                                          widthFactor: 1,
                                          heightFactor: 1,
                                          alignment:
                                              effectivePlaceholderAlignment,
                                          child: DefaultTextStyle(
                                            style: effectivePlaceholderStyle,
                                            child: ExcludeSemantics(
                                              excluding:
                                                  widget.semanticsLabel != null,
                                              child: widget.placeholder!,
                                            ),
                                          ),
                                        ),
                                      ),
                                    RepaintBoundary(
                                      child: UnmanagedRestorationScope(
                                        bucket: bucket,
                                        child: axi.EditableText(
                                          showSelectionHandles:
                                              _showSelectionHandles,
                                          key: editableTextKey,
                                          controller: effectiveController,
                                          obscuringCharacter:
                                              widget.obscuringCharacter,
                                          readOnly:
                                              widget.readOnly ||
                                              !widget.enabled,
                                          retainInputConnectionOnReadOnly:
                                              widget.enabled &&
                                              widget
                                                  .retainInputConnectionOnReadOnly,
                                          focusNode: effectiveFocusNode,
                                          onSelectionChanged:
                                              _handleSelectionChanged,
                                          selectionColor: focused
                                              ? widget.selectionColor ??
                                                    theme.colorScheme.selection
                                              : null,
                                          selectionHeightStyle:
                                              widget.selectionHeightStyle,
                                          selectionWidthStyle:
                                              widget.selectionWidthStyle,
                                          contextMenuBuilder:
                                              effectiveContextMenuBuilder,
                                          selectionControls:
                                              effectiveSelectionControls,
                                          mouseCursor: effectiveMouseCursor,
                                          enableInteractiveSelection:
                                              widget.enableInteractiveSelection,
                                          style: effectiveTextStyle,
                                          strutStyle: widget.strutStyle,
                                          cursorColor: transparentCursorColor,
                                          typingCaretColor: resolvedCursorColor,
                                          typingAnimationDuration:
                                              baseAnimationDuration,
                                          backgroundCursorColor:
                                              theme.colorScheme.mutedForeground,
                                          keyboardType: widget.keyboardType,
                                          keyboardAppearance:
                                              widget.keyboardAppearance ??
                                              theme.brightness,
                                          textInputAction:
                                              widget.textInputAction,
                                          textCapitalization:
                                              widget.textCapitalization,
                                          autofocus: widget.autofocus,
                                          obscureText: widget.obscureText,
                                          autocorrect: widget.autocorrect,
                                          magnifierConfiguration:
                                              widget.magnifierConfiguration,
                                          smartDashesType:
                                              widget.smartDashesType,
                                          smartQuotesType:
                                              widget.smartQuotesType,
                                          enableSuggestions:
                                              widget.enableSuggestions,
                                          maxLines: effectiveMaxLines,
                                          minLines: effectiveMinLines,
                                          expands: effectiveExpands,
                                          onChanged: widget.onChanged,
                                          onEditingComplete:
                                              widget.onEditingComplete,
                                          onSubmitted: widget.onSubmitted,
                                          onAppPrivateCommand:
                                              widget.onAppPrivateCommand,
                                          inputFormatters:
                                              effectiveInputFormatters,
                                          cursorWidth: widget.cursorWidth,
                                          cursorHeight: widget.cursorHeight,
                                          cursorRadius: widget.cursorRadius,
                                          scrollPadding: widget.scrollPadding,
                                          dragStartBehavior:
                                              widget.dragStartBehavior,
                                          scrollPhysics: widget.scrollPhysics,
                                          scrollController:
                                              effectiveScrollController,
                                          scrollBehavior:
                                              ScrollConfiguration.of(
                                                context,
                                              ).copyWith(
                                                scrollbars: isMultiline,
                                                overscroll: false,
                                              ),
                                          autofillHints: widget.autofillHints,
                                          clipBehavior: widget.clipBehavior,
                                          restorationId: 'editable',
                                          stylusHandwritingEnabled:
                                              widget.stylusHandwritingEnabled,
                                          // ignore: lines_longer_than_80_chars
                                          enableIMEPersonalizedLearning: widget
                                              .enableIMEPersonalizedLearning,
                                          // ignore: lines_longer_than_80_chars
                                          contentInsertionConfiguration: widget
                                              .contentInsertionConfiguration,
                                          undoController: widget.undoController,
                                          spellCheckConfiguration:
                                              widget.spellCheckConfiguration,
                                          textAlign: widget.textAlign,
                                          onTapOutside: widget.onPressedOutside,
                                          rendererIgnoresPointer: true,
                                          showCursor: widget.showCursor,
                                          groupId: effectiveGroupId,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.trailing != null) widget.trailing!,
                    ].separatedBy(SizedBox(width: effectiveGap)),
                  ),
                ),
              );
              if (!compact &&
                  widget.variant == AxiInputVariant.ghost &&
                  widget.padding != null &&
                  (!isMultiline ||
                      (widget.minLines == 1 &&
                          widget.maxLines == null &&
                          !widget.expands)) &&
                  widget.leading == null &&
                  widget.trailing == null) {
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: context.sizing.iconButtonTapTarget,
                  ),
                  child: Align(heightFactor: 1, child: decoratedInput),
                );
              }
              return decoratedInput;
            },
          );
        },
      ),
    );

    final double resolvedOpacity = widget.enabled
        ? _enabledOpacity
        : theme.disabledOpacity;

    return Semantics(
      enabled: widget.enabled,
      child: Opacity(
        opacity: resolvedOpacity,
        child: AbsorbPointer(absorbing: !widget.enabled, child: inputBody),
      ),
    );
  }
}

class _AxiInputSurface extends StatelessWidget {
  const _AxiInputSurface({
    required this.variant,
    required this.radius,
    required this.compact,
    required this.decoration,
    required this.focused,
    required this.child,
  });

  final AxiInputVariant variant;
  final BorderRadius radius;
  final bool compact;
  final ShadDecoration decoration;
  final bool focused;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final outlined = variant == AxiInputVariant.outlined;
    final border = decoration.hasError == true
        ? decoration.errorBorder
        : focused
        ? decoration.focusedBorder
        : decoration.border;
    final surface = DecoratedBox(
      decoration: ShapeDecoration(
        color: outlined ? decoration.color ?? colors.card : Colors.transparent,
        shape: RoundedSuperellipseBorder(borderRadius: radius),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: radius,
            side: outlined
                ? context.borderSide.copyWith(
                    width: compact ? border?.top?.width : null,
                    color: decoration.hasError == true
                        ? colors.destructive
                        : focused
                        ? colors.primary
                        : context.borderSide.color,
                  )
                : BorderSide.none,
          ),
        ),
        child: ShadDecorator(
          focused: focused,
          decoration: outlined
              ? decoration.copyWith(
                  border: ShadBorder.none,
                  focusedBorder: ShadBorder.none,
                  errorBorder: ShadBorder.none,
                  secondaryBorder: ShadBorder.none,
                  secondaryFocusedBorder: ShadBorder.none,
                  secondaryErrorBorder: ShadBorder.none,
                  disableSecondaryBorder: true,
                  color: Colors.transparent,
                )
              : decoration,
          child: compact ? const SizedBox.expand() : child,
        ),
      ),
    );
    if (!compact) return surface;
    final inset = context.sizing.compactInputInset;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(top: inset, bottom: inset, child: surface),
        child,
      ],
    );
  }
}

class _AxiInputContextMenu extends StatelessWidget {
  const _AxiInputContextMenu({required this.editableTextState});

  final axi.EditableTextState editableTextState;

  @override
  Widget build(BuildContext context) {
    if (AxiSystemContextMenu.isSupported(context) &&
        !editableTextState.widget.readOnly) {
      return AxiSystemContextMenu.editableText(
        editableTextState: editableTextState,
      );
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: editableTextState.contextMenuButtonItems,
    );
  }
}

class _AxiInputSelectionGestureDetectorBuilder
    extends AxiTextSelectionGestureDetectorBuilder {
  _AxiInputSelectionGestureDetectorBuilder({required AxiInputState state})
    : _state = state,
      super(delegate: state);

  final AxiInputState _state;

  @override
  void onForcePressStart(ForcePressDetails details) {
    super.onForcePressStart(details);
    if (delegate.selectionEnabled && shouldShowSelectionToolbar) {
      editableText.showToolbar();
    }
  }

  @override
  void onForcePressEnd(ForcePressDetails details) {}

  @override
  void onUserTap() {
    _state.widget.onPressed?.call();
  }

  @override
  bool get onUserTapAlwaysCalled => _state.widget.onPressedAlwaysCalled;

  @override
  void onSingleLongTapStart(LongPressStartDetails details) {
    super.onSingleLongTapStart(details);
    if (delegate.selectionEnabled) {
      switch (Theme.of(_state.context).platform) {
        case TargetPlatform.iOS:
        case TargetPlatform.macOS:
          break;
        case TargetPlatform.android:
        case TargetPlatform.fuchsia:
        case TargetPlatform.linux:
        case TargetPlatform.windows:
          Feedback.forLongPress(_state.context);
      }
    }
  }
}
