// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/focus_extensions.dart';
import 'package:flutter/widgets.dart';

class AxiFormField<T> extends FormField<T> {
  const AxiFormField({
    super.key,
    required this.focusNode,
    required super.builder,
    super.initialValue,
    super.validator,
    super.onSaved,
    super.autovalidateMode,
    super.enabled,
  });

  final FocusNode focusNode;

  @override
  FormFieldState<T> createState() => _AxiFormFieldState<T>();
}

class _AxiFormFieldState<T> extends FormFieldState<T>
    implements AxiFormFieldFocus {
  @override
  FocusNode get focusNode => (widget as AxiFormField<T>).focusNode;
}
