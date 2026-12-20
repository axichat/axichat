// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/reminders/calendar_reminder_controller.dart';
import 'package:axichat/src/calendar/storage/storage_builders.dart';
import 'package:axichat/src/common/safe_logging.dart';

class GuestCalendarBloc extends BaseCalendarBloc {
  GuestCalendarBloc({
    required super.storage,
    super.reminderController,
    super.initialDisplayTimeZone,
  }) : super(
         storagePrefix: guestStoragePrefix,
         reminderSourceKind: CalendarReminderSourceKind.guest,
       );

  @override
  void logError(String message, Object error) {
    SafeLogging.debugLog(message, name: 'GuestCalendarBloc');
  }
}
