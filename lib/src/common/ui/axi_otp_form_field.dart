// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_text_form_field.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  static const int defaultLength = 6;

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
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(length),
    ],
    placeholder: Text(context.l10n.recoveryCodePlaceholder),
    validator: validator,
    onChanged: onChanged,
    onEditingComplete: onSubmitted == null ? null : () {},
    onSubmitted: readOnly ? null : onSubmitted,
  );
}
