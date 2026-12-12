// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/authentication_validation.dart';
import 'package:axichat/src/common/ui/axi_text_form_field.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class AxiOtpFormField extends StatelessWidget {
  const AxiOtpFormField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.readOnly = false,
    this.length = defaultLength,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
  });

  static const int defaultLength = recoveryCodeLength;

  final TextEditingController controller;
  final bool enabled;
  final bool readOnly;
  final int length;
  final String? Function(String)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => AxiTextFormField(
    semanticsLabel: context.l10n.recoveryCodePlaceholder,
    controller: controller,
    focusNode: focusNode,
    autofocus: autofocus,
    enabled: enabled,
    readOnly: readOnly,
    autocorrect: false,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.oneTimeCode],
    placeholder: Text(context.l10n.recoveryCodePlaceholder),
    validator: (text) {
      if (text.trim().isEmpty) {
        return context.l10n.recoveryCodeRequired;
      }
      if (!recoveryCodeIsValid(text, length: length)) {
        return context.l10n.recoveryCodeIncomplete;
      }
      return validator?.call(text);
    },
    onChanged: onChanged,
    onEditingComplete: onSubmitted == null ? null : () {},
    onSubmitted: readOnly ? null : onSubmitted,
  );
}
