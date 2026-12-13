// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_editable_text.dart' as axi;
import 'package:material_ui/material_ui.dart';

abstract interface class AxiFormFieldFocus {
  FocusNode get focusNode;
}

extension AxiFormValidation on FormState {
  bool validateAndFocus() {
    final invalidFields = validateGranularly();
    if (invalidFields.isEmpty) return true;
    final nodes = invalidFields
        .whereType<AxiFormFieldFocus>()
        .map((field) => field.focusNode)
        .where((node) => node.canRequestFocus && node.context != null);
    final ordered = ReadingOrderTraversalPolicy().sortDescendants(
      nodes,
      FocusScope.of(context),
    );
    if (ordered.isNotEmpty) {
      ordered.first.revealInvalidInput();
    }
    return false;
  }
}

extension TextInputFocusManager on FocusManager {
  bool get isTextInputFocused {
    final FocusNode? focusNode = primaryFocus;
    return focusNode?.isTextInputFocused ?? false;
  }
}

extension TextInputFocusNode on FocusNode {
  void revealInvalidInput() {
    if (!canRequestFocus || context?.mounted != true) return;
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(this);
  }

  bool get isTextInputFocused {
    final focusContext = context;
    if (focusContext is! Element ||
        !focusContext.mounted ||
        focusContext.renderObject?.attached != true) {
      return false;
    }
    if (axi.isRegisteredEditableTextFocusNode(this)) return true;
    final widget = focusContext.widget;
    if (widget is EditableText || widget is axi.EditableText) return true;
    return widget is Focus &&
        identical(widget.focusNode, this) &&
        identical(
          focusContext
              .findAncestorStateOfType<EditableTextState>()
              ?.widget
              .focusNode,
          this,
        );
  }
}
