// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';

enum CalendarSchedulingWarning {
  missingMimeMethod,
  mimeMethodMismatch,
  senderOrganizerMismatch,
  localAccountNotAttendee,
  unsupportedCharset,
  organizerChanged,
  unsupportedTimeZone;

  int get storageMask => switch (this) {
    CalendarSchedulingWarning.missingMimeMethod => 1 << 0,
    CalendarSchedulingWarning.mimeMethodMismatch => 1 << 1,
    CalendarSchedulingWarning.senderOrganizerMismatch => 1 << 2,
    CalendarSchedulingWarning.localAccountNotAttendee => 1 << 3,
    CalendarSchedulingWarning.unsupportedCharset => 1 << 4,
    CalendarSchedulingWarning.organizerChanged => 1 << 5,
    CalendarSchedulingWarning.unsupportedTimeZone => 1 << 6,
  };
}

enum CalendarCancellationScope { entireEvent, attendeeRemoval }

@immutable
class CalendarSchedulingMessage {
  const CalendarSchedulingMessage({
    required this.method,
    required this.uid,
    required this.sequence,
    required this.dtStamp,
    required this.organizer,
    required this.attendees,
    required this.rawIcs,
    this.cancellationScope,
    this.model,
    this.recurrenceId,
    this.recurrenceRange,
  });

  final CalendarMethod method;
  final String uid;
  final int sequence;
  final DateTime dtStamp;
  final CalendarOrganizer organizer;
  final List<CalendarAttendee> attendees;
  final CalendarCancellationScope? cancellationScope;
  final CalendarModel? model;
  final CalendarDateTime? recurrenceId;
  final RecurrenceRange? recurrenceRange;
  final String rawIcs;

  bool get isRequest => method.isRequest;
  bool get isReply => method.isReply;
  bool get isCancel => method.isCancel;

  bool hasSameRevision(CalendarSchedulingMessage other) =>
      uid == other.uid &&
      sequence == other.sequence &&
      dtStamp == other.dtStamp;
}

@immutable
class CalendarSchedulingMimePart {
  const CalendarSchedulingMimePart({
    required this.body,
    required this.partIndex,
    this.mimeMethod,
    this.rawMimeMethod,
    this.charset,
  });

  final String body;
  final int partIndex;
  final CalendarMethod? mimeMethod;
  final String? rawMimeMethod;
  final String? charset;
}
