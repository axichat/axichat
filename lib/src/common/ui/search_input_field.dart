// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/axi_input.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class SearchInputField extends StatelessWidget {
  const SearchInputField({
    super.key,
    required this.controller,
    required this.semanticsLabel,
    this.focusNode,
    this.leading,
    this.placeholder,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.autofocus = false,
    this.onClear,
    this.clearTooltip,
    this.clearButtonSize,
    this.clearIconSize,
  });

  final TextEditingController controller;
  final String semanticsLabel;
  final FocusNode? focusNode;
  final Widget? leading;
  final Widget? placeholder;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool autofocus;
  final VoidCallback? onClear;
  final String? clearTooltip;
  final double? clearButtonSize;
  final double? clearIconSize;

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = controller.text.trim();
    final VoidCallback? clearAction = trimmedQuery.isEmpty
        ? null
        : (onClear ?? controller.clear);
    final sizing = context.sizing;
    final resolvedButtonSize = clearButtonSize ?? sizing.inputSuffixButtonSize;
    final resolvedIconSize = clearIconSize ?? sizing.inputSuffixIconSize;
    return AxiInput(
      controller: controller,
      semanticsLabel: semanticsLabel,
      focusNode: focusNode,
      leading: leading,
      placeholder: placeholder,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      enabled: enabled,
      autofocus: autofocus,
      trailing: clearAction == null
          ? null
          : AxiIconButton.ghost(
              iconData: LucideIcons.x,
              semanticLabel: clearTooltip ?? context.l10n.commonClear,
              tooltip: clearTooltip,
              buttonSize: resolvedButtonSize,
              tapTargetSize: sizing.iconButtonTapTarget,
              iconSize: resolvedIconSize,
              onPressed: enabled ? clearAction : null,
            ),
    );
  }
}
