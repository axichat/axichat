// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';

class TaskTextField extends StatelessWidget {
  const TaskTextField({
    super.key,
    required this.controller,
    this.focusNode,
    this.labelText,
    this.labelStyle,
    this.hintText,
    this.hintStyle,
    this.minLines = 1,
    this.maxLines = 1,
    this.textInputAction,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.sentences,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
    this.prefix,
    this.suffix,
    this.trailingAction,
    this.contentPadding,
    this.variant = AxiInputVariant.ghost,
    this.textStyle,
    this.helperText,
    this.helperStyle,
    this.errorText,
    this.errorStyle,
    this.groupId,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? labelText;
  final TextStyle? labelStyle;
  final String? hintText;
  final TextStyle? hintStyle;
  final int minLines;
  final int? maxLines;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? prefix;
  final Widget? suffix;
  final Widget? trailingAction;
  final EdgeInsetsGeometry? contentPadding;
  final AxiInputVariant variant;
  final TextStyle? textStyle;
  final String? helperText;
  final TextStyle? helperStyle;
  final String? errorText;
  final TextStyle? errorStyle;
  final Object? groupId;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets? resolvedPadding = contentPadding?.resolve(
      Directionality.of(context),
    );
    final Widget field = AxiTextInput(
      semanticsLabel: labelText ?? hintText,
      controller: controller,
      focusNode: focusNode,
      minLines: minLines,
      maxLines: maxLines,
      enabled: enabled,
      readOnly: readOnly,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      inputFormatters: inputFormatters,
      variant: variant,
      decoration: errorText == null
          ? null
          : const ShadDecoration(hasError: true),
      style:
          textStyle ??
          (context.designMode.isRefined ? context.textTheme.fieldInput : null),
      placeholderStyle: hintStyle,
      placeholder:
          hintText == null ||
              (context.designMode.isRefined && hintText == labelText)
          ? null
          : Text(hintText!),
      padding: resolvedPadding,
      leading: prefix,
      trailing: suffix,
      groupId: groupId,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (labelText case final String label) ...[
          Text(
            label,
            style:
                labelStyle ??
                (context.designMode.isRefined
                    ? context.textTheme.fieldLabelSecondary
                    : context.textTheme.small.copyWith(
                        color: context.colorScheme.mutedForeground,
                      )),
          ),
          SizedBox(
            height: context.designMode.isRefined
                ? context.spacing.labelGap
                : context.spacing.xs,
          ),
        ],
        if (trailingAction case final Widget action)
          Row(
            children: [
              Expanded(child: field),
              SizedBox(width: context.spacing.xs),
              action,
            ],
          )
        else
          field,
        if (errorText case final String error)
          Padding(
            padding: variant == AxiInputVariant.outlined
                ? EdgeInsets.only(top: context.spacing.xs)
                : inputSubtextInsets,
            child: Text(
              error,
              style:
                  errorStyle ??
                  context.textTheme.small.copyWith(
                    color: context.colorScheme.destructive,
                  ),
            ),
          )
        else if (helperText case final String helper)
          Padding(
            padding: variant == AxiInputVariant.outlined
                ? EdgeInsets.only(top: context.spacing.xs)
                : inputSubtextInsets,
            child: Text(
              helper,
              style:
                  helperStyle ??
                  context.textTheme.small.copyWith(
                    color: context.colorScheme.mutedForeground,
                  ),
            ),
          ),
      ],
    );
  }
}
