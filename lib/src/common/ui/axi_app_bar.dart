// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_adaptive_row.dart';
import 'package:axichat/src/common/ui/axi_modal_scaffold.dart';
import 'package:axichat/src/common/ui/axi_selection_area.dart';
import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:material_ui/material_ui.dart';

class AxiAppBar extends StatelessWidget {
  const AxiAppBar({
    super.key,
    this.trailing,
    this.showTitle = true,
    this.leading,
    this.startInset,
    this.endInset,
    this.expandHeight = false,
  });

  final Widget? trailing;
  final bool showTitle;
  final Widget? leading;
  final double? startInset;
  final double? endInset;
  final bool expandHeight;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final Widget title = Row(
      mainAxisSize: .min,
      children: [
        if (leading != null) ...[
          Flexible(child: leading!),
          SizedBox(width: spacing.s),
        ],
        Flexible(
          child: AxiSelectionArea(
            child: Text(appDisplayName, style: context.pageTitleTextStyle),
          ),
        ),
      ],
    );
    final content = showTitle
        ? trailing != null
              ? AxiAdaptiveRow(leading: title, trailing: trailing!)
              : OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: spacing.s,
                  overflowSpacing: spacing.s,
                  children: [title, ?trailing],
                )
        : leading != null && trailing != null
        ? Row(
            children: [
              Expanded(child: leading!),
              SizedBox(width: spacing.s),
              trailing!,
            ],
          )
        : Stack(
            alignment: Alignment.center,
            children: [
              if (leading != null)
                Align(alignment: Alignment.centerLeft, child: leading!),
              if (trailing != null)
                Align(alignment: Alignment.centerRight, child: trailing!),
            ],
          );
    final canGrow =
        expandHeight || showTitle || (leading != null && trailing != null);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: context.sizing.appBarHeight,
        maxHeight: canGrow ? double.infinity : context.sizing.appBarHeight,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: startInset ?? spacing.m,
            end: endInset ?? spacing.m,
          ),
          child: canGrow ? Align(heightFactor: 1, child: content) : content,
        ),
      ),
    );
  }
}
