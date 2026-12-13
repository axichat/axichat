// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';

class DraftModifiedTime extends StatelessWidget {
  const DraftModifiedTime({
    super.key,
    required this.timestamp,
    this.compactLabel,
    this.compactOnOverflow = false,
  });

  final DateTime timestamp;
  final String? compactLabel;
  final bool compactOnOverflow;

  @override
  Widget build(BuildContext context) {
    final local = context.displayTimeZone.display(timestamp);
    final material = MaterialLocalizations.of(context);
    final date = material.formatShortDate(local);
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final dateAndTime = '$date · $time';
    final label = context.l10n.draftLastModified(dateAndTime);

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: AxiTooltip(
        builder: (_) => Text(label),
        child: compactOnOverflow
            ? LayoutBuilder(
                builder: (context, constraints) {
                  var style = DefaultTextStyle.of(
                    context,
                  ).style.merge(context.textTheme.metadata);
                  if (MediaQuery.boldTextOf(context)) {
                    style = style.copyWith(fontWeight: FontWeight.bold);
                  }
                  final textScaler = MediaQuery.textScalerOf(context);
                  final textDirection = Directionality.of(context);
                  final compactDate = material.formatCompactDate(local);
                  final now = context.displayTimeZone.display(DateTime.now());
                  final shortDate = local.year == now.year
                      ? material.formatShortMonthDay(local)
                      : compactDate;
                  final visibleLabel =
                      [
                        label,
                        dateAndTime,
                        '$compactDate · $time',
                        if (shortDate != compactDate) '$shortDate · $time',
                      ].firstWhere(
                        (candidate) =>
                            TextPainter.computeWidth(
                              text: TextSpan(text: candidate, style: style),
                              textDirection: textDirection,
                              textScaler: textScaler,
                              maxLines: 1,
                            ) <=
                            constraints.maxWidth,
                        orElse: () =>
                            DateUtils.isSameDay(local, now) ? time : shortDate,
                      );
                  return _DraftModifiedTimeLabel(visibleLabel);
                },
              )
            : _DraftModifiedTimeLabel(compactLabel ?? label),
      ),
    );
  }
}

class _DraftModifiedTimeLabel extends StatelessWidget {
  const _DraftModifiedTimeLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: context.textTheme.metadata,
  );
}
