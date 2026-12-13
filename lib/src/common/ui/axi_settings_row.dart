// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class AxiSettingsRow extends StatelessWidget {
  const AxiSettingsRow({
    super.key,
    required this.title,
    required this.control,
    this.description,
    this.descriptionHighlight,
    this.titleAccessory,
    this.titleColor,
    this.status,
    this.loading = false,
  });

  final String title;
  final Widget control;
  final String? description;
  final String? descriptionHighlight;
  final Widget? titleAccessory;
  final Color? titleColor;
  final Widget? status;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final description = this.description?.trim();
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: context.sizing.listButtonHeight),
      child: MergeSemantics(
        child: AxiAdaptiveRow(
          wrapWhenNeeded: false,
          leading: Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.s),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AxiSelectionArea(
                  child: Wrap(
                    spacing: spacing.s,
                    runSpacing: spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style: context.textTheme.small.strong.copyWith(
                          color: titleColor ?? context.colorScheme.foreground,
                        ),
                      ),
                      ?titleAccessory,
                    ],
                  ),
                ),
                if (description != null && description.isNotEmpty) ...[
                  SizedBox(height: spacing.xs),
                  AxiSelectionArea(
                    child: descriptionHighlight == null
                        ? Text(description, style: context.textTheme.muted)
                        : AxiHighlightedSubstringText(
                            text: description,
                            substring: descriptionHighlight!,
                            style: context.textTheme.muted,
                            highlightStyle: context.textTheme.muted.strong,
                          ),
                  ),
                ],
                if (status != null) ...[SizedBox(height: spacing.xs), status!],
              ],
            ),
          ),
          trailing: ExcludeFocusTraversal(
            excluding: loading,
            child: Stack(
              alignment: AlignmentDirectional.centerEnd,
              children: [
                Visibility(
                  visible: !loading,
                  maintainSize: true,
                  maintainState: true,
                  maintainAnimation: true,
                  maintainFocusability: true,
                  child: control,
                ),
                if (loading)
                  SizedBox.square(
                    dimension: context.sizing.iconButtonSize,
                    child: Center(
                      child: AxiProgressIndicator(
                        semanticsLabel: context.l10n.settingsSyncStatusSyncing,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
