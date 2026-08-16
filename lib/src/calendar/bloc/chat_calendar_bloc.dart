// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/storage/chat_calendar_storage.dart';

class ChatCalendarBloc extends CalendarBloc {
  ChatCalendarBloc({
    required String chatJid,
    required super.storage,
    required super.xmppService,
    super.reminderController,
    super.availabilityCoordinator,
  }) : super(
         storageId: chatCalendarStorageId(chatJid),
         meetingSchedulingEnabled: false,
       );
}
