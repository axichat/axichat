// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:hive_ce/hive.dart';

part 'calendar_item.g.dart';

const int _calendarItemTypeTypeId = 79;
const int _calendarItemTypeEventField = 0;
const int _calendarItemTypeTaskField = 1;
const int _calendarItemTypeJournalField = 2;

@HiveType(typeId: _calendarItemTypeTypeId)
enum CalendarItemType {
  @HiveField(_calendarItemTypeEventField)
  event,
  @HiveField(_calendarItemTypeTaskField)
  task,
  @HiveField(_calendarItemTypeJournalField)
  journal,
}
