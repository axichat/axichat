// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_participant.dart';

enum MeetingRole {
  organizer,
  attendee,
  informational;

  bool get canRespond => this == MeetingRole.attendee;
  bool get canManage => this == MeetingRole.organizer;

  int get storageValue => switch (this) {
    MeetingRole.organizer => 0,
    MeetingRole.attendee => 1,
    MeetingRole.informational => 2,
  };

  static MeetingRole fromStorage(int value) => switch (value) {
    0 => MeetingRole.organizer,
    1 => MeetingRole.attendee,
    2 => MeetingRole.informational,
    _ => throw ArgumentError.value(value, 'value', 'Unknown meeting role'),
  };
}

enum MeetingLifecycle {
  draft,
  scheduled,
  needsAction,
  accepted,
  tentative,
  declined,
  cancelled,
  invalid;

  bool get isScheduled =>
      this == MeetingLifecycle.scheduled ||
      this == MeetingLifecycle.accepted ||
      this == MeetingLifecycle.tentative;

  bool get appearsOnCalendar =>
      isScheduled || this == MeetingLifecycle.needsAction;

  int get storageValue => switch (this) {
    MeetingLifecycle.draft => 0,
    MeetingLifecycle.scheduled => 1,
    MeetingLifecycle.needsAction => 2,
    MeetingLifecycle.accepted => 3,
    MeetingLifecycle.tentative => 4,
    MeetingLifecycle.declined => 5,
    MeetingLifecycle.cancelled => 6,
    MeetingLifecycle.invalid => 7,
  };

  static MeetingLifecycle fromStorage(int value) => switch (value) {
    0 => MeetingLifecycle.draft,
    1 => MeetingLifecycle.scheduled,
    2 => MeetingLifecycle.needsAction,
    3 => MeetingLifecycle.accepted,
    4 => MeetingLifecycle.tentative,
    5 => MeetingLifecycle.declined,
    6 => MeetingLifecycle.cancelled,
    7 => MeetingLifecycle.invalid,
    _ => throw ArgumentError.value(value, 'value', 'Unknown meeting lifecycle'),
  };
}

@immutable
class CalendarMeeting {
  const CalendarMeeting({
    required this.key,
    required this.role,
    required this.lifecycle,
    required this.hasPendingDelivery,
    this.responseStatus,
    this.occurrenceKey,
  });

  final String key;
  final MeetingRole role;
  final MeetingLifecycle lifecycle;
  final CalendarParticipantStatus? responseStatus;
  final bool hasPendingDelivery;
  final String? occurrenceKey;

  bool get canReschedule =>
      role.canManage &&
      lifecycle.appearsOnCalendar &&
      !hasPendingDelivery &&
      occurrenceKey == null;
}
