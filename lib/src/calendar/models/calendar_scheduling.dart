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
}

enum CalendarSchedulingSource { rawMime, attachment, tnef }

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
    this.model,
    this.recurrenceId,
    this.recurrenceRange,
    this.operationId,
  });

  final CalendarMethod method;
  final String uid;
  final int sequence;
  final DateTime dtStamp;
  final CalendarOrganizer organizer;
  final List<CalendarAttendee> attendees;
  final CalendarModel? model;
  final CalendarDateTime? recurrenceId;
  final RecurrenceRange? recurrenceRange;
  final String? operationId;
  final String rawIcs;

  bool get isRequest => method.isRequest;
  bool get isReply => method.isReply;
  bool get isCancel => method.isCancel;
}

@immutable
class CalendarSchedulingMimePart {
  const CalendarSchedulingMimePart({
    required this.body,
    required this.partIndex,
    required this.source,
    this.mimeMethod,
    this.rawMimeMethod,
    this.charset,
    this.fileName,
  });

  final String body;
  final int partIndex;
  final CalendarSchedulingSource source;
  final CalendarMethod? mimeMethod;
  final String? rawMimeMethod;
  final String? charset;
  final String? fileName;
}
