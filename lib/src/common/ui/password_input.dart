// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/authentication_validation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class PasswordInput extends StatefulWidget {
  const PasswordInput({
    super.key,
    required this.controller,
    this.placeholder,
    this.showLabel = true,
    this.enabled = true,
    this.readOnly = false,
    this.focusNode,
    this.textInputAction,
    this.onEditingComplete,
    this.onSubmitted,
    this.confirmValidator,
    this.validator,
    this.semanticsLabel,
    this.autofillHints,
    this.autofocus = false,
    this.maxLength = passwordMaxLength,
  });

  final bool enabled;
  final bool readOnly;
  final FocusNode? focusNode;
  final String? placeholder;
  final bool showLabel;
  final TextInputAction? textInputAction;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onSubmitted;
  final String? Function(String)? confirmValidator;
  final FormFieldValidator<String>? validator;
  final TextEditingController controller;
  final String? semanticsLabel;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final int? maxLength;

  @override
  State<PasswordInput> createState() => _PasswordInputState();
}

class _PasswordInputState extends State<PasswordInput> {
  bool obscure = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    final defaultLabel = widget.confirmValidator != null
        ? l10n.authPasswordConfirm
        : l10n.authPassword;
    final semanticsLabel =
        widget.semanticsLabel ?? widget.placeholder ?? defaultLabel;
    return AxiTextFormField(
      variant: context.designMode.isRefined
          ? AxiInputVariant.outlined
          : AxiInputVariant.ghost,
      semanticsLabel: semanticsLabel,
      label: widget.showLabel ? semanticsLabel : null,
      placeholder: context.designMode.isRefined
          ? null
          : Text(widget.placeholder ?? defaultLabel),
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      obscureText: obscure,
      maxLines: 1,
      autocorrect: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      enableSuggestions: false,
      controller: widget.controller,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onEditingComplete: widget.readOnly
          ? () {}
          : widget.onEditingComplete ??
                (widget.onSubmitted == null ? null : () {}),
      onSubmitted: widget.readOnly ? null : widget.onSubmitted,
      trailing: AxiIconButton.ghost(
        semanticLabel: obscure ? l10n.authShowPassword : l10n.authHidePassword,
        tooltip: obscure ? l10n.authShowPassword : l10n.authHidePassword,
        backgroundColor: context.designMode.isRefined
            ? Colors.transparent
            : context.colorScheme.muted,
        color: context.colorScheme.mutedForeground,
        borderColor: Colors.transparent,
        iconData: obscure ? LucideIcons.eyeOff : LucideIcons.eye,
        iconSize: sizing.inputSuffixIconSize,
        buttonSize: sizing.inputSuffixButtonSize,
        tapTargetSize: sizing.iconButtonTapTarget,
        onPressed: widget.enabled
            ? () {
                setState(() => obscure = !obscure);
              }
            : null,
      ),
      validator: (text) {
        final localizations = context.l10n;
        final confirmationValidator =
            widget.confirmValidator ??
            (value) => _defaultValidator(localizations, value);
        final baseResult = confirmationValidator(text);
        if (baseResult != null) {
          return baseResult;
        }
        if (widget.validator != null) {
          return widget.validator!(text);
        }
        return null;
      },
    );
  }

  String? _defaultValidator(AppLocalizations l10n, String text) {
    if (text.isEmpty) {
      return l10n.authPasswordRequired;
    }
    final maxLength = widget.maxLength;
    if (maxLength != null && text.length > maxLength) {
      return l10n.authPasswordMaxLength(maxLength);
    }
    return null;
  }
}
