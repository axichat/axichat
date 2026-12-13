// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:flutter/services.dart';

import 'axi_input.dart';
import 'axi_input_form_field.dart';

class AxiTextFormField extends StatefulWidget {
  const AxiTextFormField({
    super.key,
    this.controller,
    this.focusNode,
    this.canRequestFocus = true,
    this.placeholder,
    this.label,
    this.semanticsLabel,
    this.variant = AxiInputVariant.ghost,
    this.keyboardType,
    this.enabled,
    this.readOnly = false,
    this.retainInputConnectionOnReadOnly = false,
    this.obscureText,
    this.validator,
    this.onChanged,
    this.onEditingComplete,
    this.onSubmitted,
    this.initialValue,
    this.description,
    this.inputFormatters,
    this.leading,
    this.trailing,
    this.expands,
    this.minLines,
    this.maxLines,
    this.autocorrect,
    this.smartDashesType,
    this.smartQuotesType,
    this.enableSuggestions = true,
    this.textInputAction,
    this.autofocus,
    this.style,
    this.placeholderStyle,
    this.placeholderAlignment,
    this.inputPadding,
    this.crossAxisAlignment,
    this.constraints,
    this.padding,
    this.groupId,
    this.autofillHints,
    this.scrollController,
    this.scrollPhysics,
    this.undoController,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool canRequestFocus;
  final Widget? placeholder;
  final String? label;
  final String? semanticsLabel;
  final AxiInputVariant variant;
  final TextInputType? keyboardType;
  final bool? enabled;
  final bool readOnly;
  final bool retainInputConnectionOnReadOnly;
  final bool? obscureText;
  final String? Function(String)? validator;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onSubmitted;
  final String? initialValue;
  final Widget? description;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? leading;
  final Widget? trailing;
  final bool? expands;
  final int? minLines;
  final int? maxLines;
  final bool? autocorrect;
  final SmartDashesType? smartDashesType;
  final SmartQuotesType? smartQuotesType;
  final bool enableSuggestions;
  final TextInputAction? textInputAction;
  final bool? autofocus;
  final TextStyle? style;
  final TextStyle? placeholderStyle;
  final Alignment? placeholderAlignment;
  final EdgeInsets? inputPadding;
  final CrossAxisAlignment? crossAxisAlignment;
  final BoxConstraints? constraints;
  final EdgeInsets? padding;
  final Object? groupId;
  final Iterable<String>? autofillHints;
  final ScrollController? scrollController;
  final ScrollPhysics? scrollPhysics;
  final UndoHistoryController? undoController;

  @override
  State<AxiTextFormField> createState() => _AxiTextFormFieldState();
}

class _AxiTextFormFieldState extends State<AxiTextFormField> {
  FocusNode? _internalFocusNode;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) _internalFocusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant AxiTextFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode == null) _internalFocusNode ??= FocusNode();
  }

  @override
  void dispose() {
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final input = AxiInputFormField(
      semanticsLabel: widget.semanticsLabel,
      controller: widget.controller,
      focusNode: _focusNode,
      canRequestFocus: widget.canRequestFocus,
      placeholder: widget.semanticsLabel != null && widget.placeholder != null
          ? ExcludeSemantics(child: widget.placeholder!)
          : widget.placeholder,
      variant: widget.variant,
      keyboardType: widget.keyboardType,
      enabled: widget.enabled ?? true,
      readOnly: widget.readOnly,
      retainInputConnectionOnReadOnly: widget.retainInputConnectionOnReadOnly,
      obscureText: widget.obscureText ?? false,
      validator: widget.validator,
      onChanged: widget.onChanged,
      onEditingComplete: widget.onEditingComplete,
      onSubmitted: widget.onSubmitted,
      initialValue: widget.initialValue,
      description: widget.description,
      inputFormatters: widget.inputFormatters,
      leading: widget.leading,
      trailing: widget.trailing,
      expands: widget.expands ?? false,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      autocorrect: widget.autocorrect ?? true,
      smartDashesType: widget.smartDashesType,
      smartQuotesType: widget.smartQuotesType,
      enableSuggestions: widget.enableSuggestions,
      textInputAction: widget.textInputAction,
      autofocus: widget.autofocus ?? false,
      style:
          widget.style ??
          (context.designMode.isRefined ? context.textTheme.fieldInput : null),
      placeholderStyle: widget.placeholderStyle,
      placeholderAlignment: widget.placeholderAlignment,
      inputPadding: widget.inputPadding,
      crossAxisAlignment: widget.crossAxisAlignment,
      constraints: widget.constraints,
      padding: widget.padding,
      groupId: widget.groupId,
      autofillHints: widget.autofillHints,
      scrollController: widget.scrollController,
      scrollPhysics: widget.scrollPhysics,
      undoController: widget.undoController,
    );
    if (widget.label == null) return input;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Offstage(
          offstage: !context.designMode.isRefined,
          child: Padding(
            padding: EdgeInsets.only(bottom: context.spacing.labelGap),
            child: Text(widget.label!, style: context.textTheme.fieldLabel),
          ),
        ),
        input,
      ],
    );
  }
}
