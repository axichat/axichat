// Modified by Axichat Developers in 2026 to emit recurrence sets chronologically.

import 'package:time/time.dart';

import '../recurrence_rule.dart';
import '../utils.dart';
import 'date_set.dart';

Iterable<DateTime> buildSetPositionsList(
  RecurrenceRule rrule,
  DateSet dateSet,
  Iterable<Duration> timeSet,
) sync* {
  assert(timeSet.every((it) => it.isValidRruleTimeOfDay));

  final dateIndices = dateSet.start
      .until(dateSet.end)
      .where((it) => dateSet.isIncluded[it])
      .toList();
  if (dateIndices.isEmpty) return;

  final timeList = timeSet.toList(growable: false);
  if (timeList.isEmpty) return;

  final itemCount = dateIndices.length * timeList.length;
  final results = <DateTime>{};
  for (final setPosition in rrule.bySetPositions) {
    final itemPosition =
        setPosition < 0 ? itemCount + setPosition : setPosition - 1;
    if (itemPosition < 0 || itemPosition >= itemCount) {
      continue;
    }

    final datePosition = itemPosition ~/ timeList.length;
    final timePosition = itemPosition % timeList.length;
    final dateIndex = dateIndices[datePosition];
    final date = dateSet.firstDate.add(dateIndex.days);
    results.add(date + timeList[timePosition]);
  }
  yield* results.toList()..sort();
}
