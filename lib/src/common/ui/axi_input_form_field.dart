// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:ui' as ui;

import 'package:axichat/src/common/ui/focus_extensions.dart';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' hide SpellCheckConfiguration;
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'axi_editable_text.dart' as axi;
import 'axi_input.dart';
import 'axi_spell_check.dart';

class AxiInputFormField extends ShadFormBuilderField<String> {
  AxiInputFormField({
    super.id,
    super.key,
    super.onSaved,
    String? Function(String)? validator,
    String? initialValue,
    super.enabled,
    super.autovalidateMode,
    super.restorationId,
    this.controller,
    super.label,
    super.error,
    super.description,
    void Function(String)? onChanged,
    @Deprecated('Use toValueTransformer instead')
    ToValueTransformer<String?>? valueTransformer,
    ToValueTransformer<String?>? toValueTransformer,
    super.fromValueTransformer,
    super.onReset,
    super.focusNode,
    bool canRequestFocus = true,
    ShadDecoration? decoration,
    AxiInputVariant variant = AxiInputVariant.ghost,
    Widget? placeholder,
    String? semanticsLabel,
    TextMagnifierConfiguration magnifierConfiguration =
        TextMagnifierConfiguration.disabled,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    TextCapitalization textCapitalization = TextCapitalization.none,
    TextStyle? style,
    StrutStyle? strutStyle,
    TextAlign textAlign = TextAlign.start,
    TextDirection? textDirection,
    bool autofocus = false,
    String obscuringCharacter = '•',
    bool obscureText = false,
    bool autocorrect = true,
    SmartDashesType? smartDashesType,
    SmartQuotesType? smartQuotesType,
    bool enableSuggestions = true,
    int? maxLines = 1,
    int? minLines,
    bool expands = false,
    super.readOnly,
    bool retainInputConnectionOnReadOnly = false,
    bool? showCursor,
    int? maxLength,
    MaxLengthEnforcement? maxLengthEnforcement,
    VoidCallback? onEditingComplete,
    ValueChanged<String>? onSubmitted,
    AppPrivateCommandCallback? onAppPrivateCommand,
    List<TextInputFormatter>? inputFormatters,
    double cursorWidth = 2.0,
    double? cursorHeight,
    Radius? cursorRadius,
    bool? cursorOpacityAnimates,
    Color? cursorColor,
    ui.BoxHeightStyle selectionHeightStyle = ui.BoxHeightStyle.tight,
    ui.BoxWidthStyle selectionWidthStyle = ui.BoxWidthStyle.tight,
    Brightness? keyboardAppearance,
    EdgeInsets scrollPadding = const EdgeInsets.all(20),
    bool? enableInteractiveSelection,
    TextSelectionControls? selectionControls,
    DragStartBehavior dragStartBehavior = DragStartBehavior.start,
    GestureTapCallback? onPressed,
    bool onPressedAlwaysCalled = false,
    TapRegionCallback? onPressedOutside,
    MouseCursor? mouseCursor,
    ScrollPhysics? scrollPhysics,
    ScrollController? scrollController,
    Iterable<String>? autofillHints,
    Clip clipBehavior = Clip.hardEdge,
    bool enableIMEPersonalizedLearning = true,
    ContentInsertionConfiguration? contentInsertionConfiguration,
    axi.EditableTextContextMenuBuilder? contextMenuBuilder,
    UndoHistoryController? undoController,
    SpellCheckConfiguration? spellCheckConfiguration,
    Color? selectionColor,
    EdgeInsets? padding,
    Widget? leading,
    Widget? trailing,
    MainAxisAlignment? mainAxisAlignment,
    CrossAxisAlignment? crossAxisAlignment,
    TextStyle? placeholderStyle,
    Alignment? placeholderAlignment,
    EdgeInsets? inputPadding,
    double? gap,
    BoxConstraints? constraints,
    Object? groupId,
  }) : super(
         initialValue: controller != null ? controller.text : initialValue,
         validator: validator == null ? null : (v) => validator(v ?? ''),
         onChanged: onChanged == null ? null : (v) => onChanged(v ?? ''),
         decorationBuilder: (context) =>
             (ShadTheme.of(context).inputTheme.decoration ??
                     const ShadDecoration())
                 .merge(decoration),
         toValueTransformer: toValueTransformer ?? valueTransformer,
         builder: (field) {
           final state = field as _ShadFormBuilderInputState;
           return AxiInput(
             key: state.inputKey,
             controller: state.controller,
             semanticsLabel: semanticsLabel,
             restorationId: restorationId,
             enabled: state.enabled,
             focusNode: state.focusNode,
             canRequestFocus: canRequestFocus,
             decoration: state.decoration,
             variant: variant,
             style: style,
             cursorColor: cursorColor,
             selectionColor: selectionColor,
             keyboardType: keyboardType,
             textInputAction: textInputAction,
             textCapitalization: textCapitalization,
             autofocus: autofocus,
             obscureText: obscureText,
             autocorrect: autocorrect,
             magnifierConfiguration: magnifierConfiguration,
             smartDashesType: smartDashesType,
             smartQuotesType: smartQuotesType,
             enableSuggestions: enableSuggestions,
             maxLines: maxLines,
             minLines: minLines,
             expands: expands,
             onChanged: onChanged,
             onEditingComplete: onEditingComplete,
             onSubmitted: onSubmitted,
             onAppPrivateCommand: onAppPrivateCommand,
             inputFormatters: inputFormatters,
             cursorWidth: cursorWidth,
             cursorHeight: cursorHeight,
             cursorRadius: cursorRadius,
             selectionHeightStyle: selectionHeightStyle,
             selectionWidthStyle: selectionWidthStyle,
             scrollPadding: scrollPadding,
             dragStartBehavior: dragStartBehavior,
             scrollController: scrollController,
             scrollPhysics: scrollPhysics,
             autofillHints: autofillHints,
             clipBehavior: clipBehavior,
             enableIMEPersonalizedLearning: enableIMEPersonalizedLearning,
             contentInsertionConfiguration: contentInsertionConfiguration,
             contextMenuBuilder: contextMenuBuilder,
             selectionControls: selectionControls,
             mouseCursor: mouseCursor,
             enableInteractiveSelection: enableInteractiveSelection,
             undoController: undoController,
             spellCheckConfiguration: spellCheckConfiguration,
             placeholder: placeholder,
             onPressed: onPressed,
             onPressedAlwaysCalled: onPressedAlwaysCalled,
             onPressedOutside: onPressedOutside,
             keyboardAppearance: keyboardAppearance,
             cursorOpacityAnimates: cursorOpacityAnimates,
             readOnly: readOnly,
             retainInputConnectionOnReadOnly: retainInputConnectionOnReadOnly,
             strutStyle: strutStyle,
             textAlign: textAlign,
             textDirection: textDirection,
             obscuringCharacter: obscuringCharacter,
             showCursor: showCursor,
             maxLength: maxLength,
             maxLengthEnforcement: maxLengthEnforcement,
             padding: padding,
             leading: leading,
             trailing: trailing,
             mainAxisAlignment: mainAxisAlignment,
             crossAxisAlignment: crossAxisAlignment,
             placeholderStyle: placeholderStyle,
             placeholderAlignment: placeholderAlignment,
             inputPadding: inputPadding,
             gap: gap,
             constraints: constraints,
             groupId: groupId,
           );
         },
       );

  final TextEditingController? controller;

  @override
  ShadFormBuilderFieldState<AxiInputFormField, String> createState() =>
      _ShadFormBuilderInputState();
}

class _ShadFormBuilderInputState
    extends ShadFormBuilderFieldState<AxiInputFormField, String>
    implements AxiFormFieldFocus {
  TextEditingController? _controller;
  Locale? _locale;

  TextEditingController get controller => widget.controller ?? _controller!;
  final GlobalKey<AxiInputState> inputKey = GlobalKey<AxiInputState>();

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _controller = TextEditingController(text: value);
    }
    controller.addListener(onControllerChanged);
  }

  @override
  void didChange(String? value) {
    super.didChange(value);
    if (controller.text != value) {
      controller.text = value ?? '';
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.maybeLocaleOf(context);
    if (hasError && locale != _locale) {
      validate();
    }
    _locale = locale;
  }

  @override
  void didUpdateWidget(covariant AxiInputFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.controller;
    if (identical(oldWidget.controller, next)) return;
    final previous = oldWidget.controller ?? _controller!;
    previous.removeListener(onControllerChanged);
    if (next == null) {
      _controller = TextEditingController.fromValue(previous.value);
    } else {
      _controller?.dispose();
      _controller = null;
      setValue(next.text);
      if (hasError) validate();
    }
    controller.addListener(onControllerChanged);
  }

  @override
  void reset() {
    super.reset();
    controller.text = initialValue ?? '';
    widget.onChanged?.call(controller.text);
  }

  @override
  void dispose() {
    controller.removeListener(onControllerChanged);
    _controller?.dispose();
    super.dispose();
  }

  void onControllerChanged() {
    if (controller.text != value) {
      didChange(controller.text);
      if (hasError) {
        validate();
      }
    }
  }
}
