// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_adaptive_row.dart';
import 'package:axichat/src/common/ui/axi_progress_indicator.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/highlighted_substring_text.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class AxiSettingsLayout extends InheritedWidget {
  const AxiSettingsLayout({
    super.key,
    required this.singlePage,
    required super.child,
  });

  final bool singlePage;

  static bool isSinglePage(BuildContext context) {
    final layout = context
        .dependOnInheritedWidgetOfExactType<AxiSettingsLayout>();
    if (layout != null) return layout.singlePage;
    return EnvScope.maybeOf(context)?.isDesktopPlatform != true;
  }

  @override
  bool updateShouldNotify(AxiSettingsLayout oldWidget) =>
      singlePage != oldWidget.singlePage;
}

class AxiSettingsRow extends StatelessWidget {
  const AxiSettingsRow({
    super.key,
    required this.title,
    required this.control,
    this.description,
    this.descriptionHighlight,
    this.titleAccessory,
    this.status,
    this.loading = false,
  });

  final String title;
  final Widget control;
  final String? description;
  final String? descriptionHighlight;
  final Widget? titleAccessory;
  final Widget? status;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final description = this.description?.trim();
    final singlePage = AxiSettingsLayout.isSinglePage(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: context.sizing.listButtonHeight),
      child: MergeSemantics(
        child: AxiAdaptiveRow(
          wrapWhenNeeded: false,
          leading: Padding(
            padding: singlePage
                ? EdgeInsets.zero
                : EdgeInsets.symmetric(vertical: spacing.s),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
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
                          color: context.colorScheme.foreground,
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
                if (status != null) ...[
                  SizedBox(height: singlePage ? spacing.s : spacing.xs),
                  status!,
                ],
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
