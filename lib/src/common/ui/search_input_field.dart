// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_input.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/buttons/axi_button.dart';
import 'package:axichat/src/common/ui/buttons/axi_icon_button.dart';
import 'package:axichat/src/common/ui/highlighted_substring_text.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SearchPanelContent extends StatelessWidget {
  const SearchPanelContent({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.placeholder,
    required this.onClear,
    required this.onCancel,
    required this.filters,
    required this.showEmailHistoryHint,
    this.searching,
    this.status,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final String placeholder;
  final VoidCallback onClear;
  final VoidCallback onCancel;
  final List<Widget> filters;
  final bool showEmailHistoryHint;
  final bool? searching;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final historyLocation =
        '${l10n.settingsButtonLabel} > ${l10n.settingsSectionData}';
    return Padding(
      padding: .symmetric(horizontal: spacing.m, vertical: spacing.s),
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .start,
        spacing: spacing.s,
        children: [
          Row(
            spacing: spacing.s,
            children: [
              Expanded(
                child: SearchInputField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: autofocus,
                  semanticsLabel: placeholder,
                  placeholder: Text(
                    placeholder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  leading: switch (searching) {
                    null => null,
                    true => AxiProgressIndicator(
                      iconSize: context.sizing.inputSuffixIconSize,
                      semanticsLabel: l10n.chatSearchInProgress,
                    ),
                    false => Icon(
                      LucideIcons.search,
                      size: context.sizing.inputSuffixIconSize,
                      color: context.colorScheme.mutedForeground,
                    ),
                  },
                  clearTooltip: l10n.commonClear,
                  onClear: onClear,
                ),
              ),
              AxiButton.ghost(
                size: AxiButtonSize.lg,
                padding: AxiButtonSize.regular.padding(spacing),
                onPressed: onCancel,
                child: Text(l10n.commonCancel),
              ),
            ],
          ),
          if (filters.isNotEmpty)
            Wrap(
              crossAxisAlignment: EnvScope.of(context).isDesktopPlatform
                  ? WrapCrossAlignment.center
                  : WrapCrossAlignment.start,
              spacing: spacing.s,
              runSpacing: spacing.s,
              children: filters,
            ),
          ?status,
          if (showEmailHistoryHint)
            AxiHighlightedSubstringText(
              text: l10n.emailSearchOnDeviceHistoryHint(historyLocation),
              substring: historyLocation,
              style: context.textTheme.muted,
              highlightStyle: context.textTheme.muted.strong,
            ),
        ],
      ),
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = controller.text.trim();
    final VoidCallback? clearAction = trimmedQuery.isEmpty
        ? null
        : (onClear ?? controller.clear);
    final sizing = context.sizing;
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
              buttonSize: sizing.inputSuffixButtonSize,
              tapTargetSize: sizing.iconButtonTapTarget,
              iconSize: sizing.inputSuffixIconSize,
              onPressed: enabled ? clearAction : null,
            ),
    );
  }
}
