// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/blocklist/view/blocklist_button.dart';
import 'package:axichat/src/blocklist/view/blocklist_list.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class BlocklistScreen extends StatelessWidget {
  const BlocklistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final inline = EnvScope.of(context).navPlacement == NavPlacement.rail;
    return Scaffold(
      backgroundColor: context.colorScheme.background,
      floatingActionButton: inline ? null : const _BlocklistActions(),
      body: SafeArea(
        child: Column(
          children: [
            AxiAppBar(
              showTitle: false,
              expandHeight: true,
              leading: Row(
                spacing: spacing.s,
                children: [
                  AxiIconButton.ghost(
                    iconData: Directionality.of(context) == TextDirection.ltr
                        ? LucideIcons.arrowLeft
                        : LucideIcons.arrowRight,
                    semanticLabel: context.l10n.commonBack,
                    tooltip: context.l10n.commonBack,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: spacing.m,
                      runSpacing: spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AxiSelectionArea(
                          child: Text(
                            context.l10n.profileBlocklistTitle,
                            style: context.pageTitleTextStyle,
                          ),
                        ),
                        if (inline) const _BlocklistActions(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Expanded(child: BlocklistList(bindHomeSearch: false)),
          ],
        ),
      ),
    );
  }
}

class _BlocklistActions extends StatelessWidget {
  const _BlocklistActions();

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return BlocSelector<BlocklistCubit, BlocklistState, bool>(
      selector: (state) => state.items?.isNotEmpty == true,
      builder: (context, hasEntries) {
        return Wrap(
          alignment: WrapAlignment.end,
          spacing: spacing.s,
          runSpacing: spacing.s,
          children: [
            if (hasEntries) const BlocklistUnblockAllFab(),
            const BlocklistAddButton(),
          ],
        );
      },
    );
  }
}
