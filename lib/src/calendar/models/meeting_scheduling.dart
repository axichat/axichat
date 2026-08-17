// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';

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

enum MeetingRevisionDisposition {
  applied,
  duplicate,
  stale,
  invalid;

  bool get appearsForSourceMessage =>
      this == MeetingRevisionDisposition.applied ||
      this == MeetingRevisionDisposition.duplicate;

  int get storageValue => switch (this) {
    MeetingRevisionDisposition.applied => 0,
    MeetingRevisionDisposition.duplicate => 1,
    MeetingRevisionDisposition.stale => 2,
    MeetingRevisionDisposition.invalid => 3,
  };

  static MeetingRevisionDisposition fromStorage(int value) => switch (value) {
    0 => MeetingRevisionDisposition.applied,
    1 => MeetingRevisionDisposition.duplicate,
    2 => MeetingRevisionDisposition.stale,
    3 => MeetingRevisionDisposition.invalid,
    _ => throw ArgumentError.value(
      value,
      'value',
      'Unknown meeting revision disposition',
    ),
  };
}

@immutable
class MeetingKey {
  const MeetingKey({
    required this.value,
    required this.deltaAccountId,
    required this.uid,
    required this.recurrenceId,
  });

  factory MeetingKey.create({
    required int deltaAccountId,
    required String uid,
    String? recurrenceId,
  }) {
    final String normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'UID must not be empty');
    }
    final String normalizedRecurrenceId = recurrenceId?.trim() ?? '';
    final String source = <Object>[
      deltaAccountId,
      normalizedUid,
      normalizedRecurrenceId,
    ].join('\u001f');
    return MeetingKey(
      value: sha256.convert(utf8.encode(source)).toString(),
      deltaAccountId: deltaAccountId,
      uid: normalizedUid,
      recurrenceId: normalizedRecurrenceId,
    );
  }

  final String value;
  final int deltaAccountId;
  final String uid;
  final String recurrenceId;
}

@immutable
class MeetingRecord {
  const MeetingRecord({
    required this.key,
    required this.organizerAddress,
    required this.role,
    required this.lifecycle,
    required this.method,
    required this.sequence,
    required this.dtStamp,
    required this.canonicalIcs,
    required this.updatedAt,
    this.warnings = const <CalendarSchedulingWarning>{},
    this.responseStatus,
    this.sourceStanzaId,
    this.sourceDeltaMsgId,
    this.sourceChatJid,
    this.operationId,
    this.operationIcs,
    this.pendingRecipientAddresses = const <String>{},
    this.reminders,
    this.convertedTask,
    this.convertedDayEvent,
  });

  final MeetingKey key;
  final String organizerAddress;
  final MeetingRole role;
  final MeetingLifecycle lifecycle;
  final CalendarParticipantStatus? responseStatus;
  final CalendarMethod method;
  final int sequence;
  final DateTime dtStamp;
  final String canonicalIcs;
  final DateTime updatedAt;
  final Set<CalendarSchedulingWarning> warnings;
  final String? sourceStanzaId;
  final int? sourceDeltaMsgId;
  final String? sourceChatJid;
  final String? operationId;
  final String? operationIcs;
  final Set<String> pendingRecipientAddresses;
  final ReminderPreferences? reminders;
  final CalendarTask? convertedTask;
  final DayEvent? convertedDayEvent;

  String? get convertedItemId => convertedTask?.id ?? convertedDayEvent?.id;

  MeetingRecord copyWith({
    MeetingKey? key,
    String? organizerAddress,
    MeetingRole? role,
    MeetingLifecycle? lifecycle,
    CalendarParticipantStatus? responseStatus,
    CalendarMethod? method,
    int? sequence,
    DateTime? dtStamp,
    String? canonicalIcs,
    DateTime? updatedAt,
    Set<CalendarSchedulingWarning>? warnings,
    String? sourceStanzaId,
    int? sourceDeltaMsgId,
    String? sourceChatJid,
    String? operationId,
    String? operationIcs,
    bool clearOperation = false,
    Set<String>? pendingRecipientAddresses,
    ReminderPreferences? reminders,
    CalendarTask? convertedTask,
    DayEvent? convertedDayEvent,
  }) {
    return MeetingRecord(
      key: key ?? this.key,
      organizerAddress: organizerAddress ?? this.organizerAddress,
      role: role ?? this.role,
      lifecycle: lifecycle ?? this.lifecycle,
      responseStatus: responseStatus ?? this.responseStatus,
      method: method ?? this.method,
      sequence: sequence ?? this.sequence,
      dtStamp: dtStamp ?? this.dtStamp,
      canonicalIcs: canonicalIcs ?? this.canonicalIcs,
      updatedAt: updatedAt ?? this.updatedAt,
      warnings: warnings ?? this.warnings,
      sourceStanzaId: sourceStanzaId ?? this.sourceStanzaId,
      sourceDeltaMsgId: sourceDeltaMsgId ?? this.sourceDeltaMsgId,
      sourceChatJid: sourceChatJid ?? this.sourceChatJid,
      operationId: clearOperation ? null : operationId ?? this.operationId,
      operationIcs: clearOperation ? null : operationIcs ?? this.operationIcs,
      pendingRecipientAddresses: clearOperation
          ? const <String>{}
          : pendingRecipientAddresses ?? this.pendingRecipientAddresses,
      reminders: reminders ?? this.reminders,
      convertedTask: convertedTask ?? this.convertedTask,
      convertedDayEvent: convertedDayEvent ?? this.convertedDayEvent,
    );
  }
}

@immutable
class MeetingDetails {
  const MeetingDetails({
    required this.meeting,
    this.participants = const <MeetingParticipantRecord>[],
    this.pendingRemovedAttendees = const <CalendarAttendee>[],
    this.scheduling,
    this.localAccountAddress,
    this.revisions = const <MeetingRevisionRecord>[],
    this.sourceRevision,
  });

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
  final List<CalendarAttendee> pendingRemovedAttendees;
  final CalendarSchedulingMessage? scheduling;
  final String? localAccountAddress;
  final List<MeetingRevisionRecord> revisions;
  final MeetingRevisionRecord? sourceRevision;

  MeetingDetails forSourceRevision(MeetingRevisionRecord revision) {
    return MeetingDetails(
      meeting: meeting,
      participants: participants,
      pendingRemovedAttendees: pendingRemovedAttendees,
      scheduling: scheduling,
      localAccountAddress: localAccountAddress,
      revisions: revisions,
      sourceRevision: revision,
    );
  }

  bool get hasPendingGuestRemoval =>
      pendingRemovedAttendees.isNotEmpty &&
      pendingRemovedAttendees.length < (scheduling?.attendees.length ?? 0);

  bool get hasPendingCancellation =>
      pendingRemovedAttendees.isNotEmpty &&
      pendingRemovedAttendees.length == (scheduling?.attendees.length ?? 0);

  bool get hasSenderIdentityWarning =>
      meeting.warnings.contains(
        CalendarSchedulingWarning.senderOrganizerMismatch,
      ) ||
      sourceRevision?.warnings.contains(
            CalendarSchedulingWarning.senderOrganizerMismatch,
          ) ==
          true;

  CalendarTask? get _presentedTask {
    final CalendarTask? task = scheduling?.model?.tasks.values.firstOrNull;
    final recurrenceId = scheduling?.recurrenceId;
    if (task == null || recurrenceId == null || !task.hasRecurrenceData) {
      return task;
    }
    final String occurrenceId =
        '${task.id}::${recurrenceId.value.microsecondsSinceEpoch}';
    return task.occurrenceForId(occurrenceId) ?? task;
  }

  DayEvent? get _presentedDayEvent {
    final DayEvent? event = scheduling?.model?.dayEvents.values.firstOrNull;
    final recurrenceId = scheduling?.recurrenceId;
    if (event == null || recurrenceId == null || event.recurrence == null) {
      return event;
    }
    return event
            .occurrencesWithin(recurrenceId.value, recurrenceId.value)
            .firstOrNull ??
        event;
  }

  String? get title {
    return _presentedTask?.title ?? _presentedDayEvent?.title;
  }

  DateTime? get start {
    return _presentedTask?.scheduledTime ?? _presentedDayEvent?.startDate;
  }

  DateTime? get end {
    final task = _presentedTask;
    return task?.effectiveEndDate ?? _presentedDayEvent?.endDate;
  }

  bool get isAllDay {
    final model = scheduling?.model;
    return model != null && model.tasks.isEmpty && model.dayEvents.isNotEmpty;
  }

  bool get isRecurring {
    if (scheduling?.recurrenceId != null) {
      return false;
    }
    return _presentedTask?.hasRecurrenceData == true ||
        _presentedDayEvent?.recurrence != null;
  }

  String? get location {
    return _presentedTask?.location ?? _presentedDayEvent?.location;
  }

  String? get url {
    return _presentedTask?.icsMeta?.url ?? _presentedDayEvent?.icsMeta?.url;
  }

  String? get description {
    return _presentedTask?.description ?? _presentedDayEvent?.description;
  }

  DateTime? get historyBoundary {
    final DateTime? boundary;
    if (scheduling?.recurrenceId != null) {
      boundary = end ?? start;
    } else {
      final CalendarTask? task = _presentedTask;
      final DayEvent? event = _presentedDayEvent;
      boundary = task?.hasRecurrenceData == true
          ? task!.finiteRecurrenceEnd
          : event?.recurrence != null
          ? event!.finiteRecurrenceEnd
          : end ?? start;
    }
    if (boundary == null || !isAllDay) {
      return boundary;
    }
    return DateTime(
      boundary.year,
      boundary.month,
      boundary.day,
    ).add(const Duration(days: 1));
  }

  Iterable<MeetingOccurrence> occurrencesWithin(
    DateTime rangeStart,
    DateTime rangeEnd,
  ) sync* {
    if (!meeting.lifecycle.appearsOnCalendar) {
      return;
    }
    final CalendarTask? task = _presentedTask;
    if (task != null) {
      final Iterable<CalendarTask> occurrences =
          scheduling?.recurrenceId == null && task.hasRecurrenceData
          ? task.scheduledOccurrencesWithin(rangeStart, rangeEnd)
          : <CalendarTask>[task];
      for (final CalendarTask occurrence in occurrences) {
        final DateTime? occurrenceStart = occurrence.scheduledTime;
        if (occurrenceStart == null) {
          continue;
        }
        final DateTime occurrenceEnd =
            occurrence.effectiveEndDate ?? occurrenceStart;
        if (occurrenceEnd.isBefore(rangeStart) ||
            occurrenceStart.isAfter(rangeEnd)) {
          continue;
        }
        yield MeetingOccurrence(
          meeting: this,
          id: '${meeting.key.value}:${occurrence.id}',
          title: occurrence.title,
          start: occurrenceStart,
          end: occurrenceEnd,
          description: occurrence.description,
          location: occurrence.location,
          url: occurrence.icsMeta?.url,
          reminders: meeting.reminders,
          isAllDay: false,
        );
      }
      return;
    }
    final DayEvent? dayEvent = _presentedDayEvent;
    if (dayEvent == null) {
      return;
    }
    final Iterable<DayEvent> occurrences =
        scheduling?.recurrenceId == null && dayEvent.recurrence != null
        ? dayEvent.occurrencesWithin(rangeStart, rangeEnd)
        : <DayEvent>[dayEvent];
    for (final DayEvent occurrence in occurrences) {
      if (occurrence.normalizedEnd.isBefore(rangeStart) ||
          occurrence.normalizedStart.isAfter(rangeEnd)) {
        continue;
      }
      yield MeetingOccurrence(
        meeting: this,
        id: '${meeting.key.value}:${occurrence.id}',
        title: occurrence.title,
        start: occurrence.normalizedStart,
        end: occurrence.normalizedEnd,
        description: occurrence.description,
        location: occurrence.location,
        url: occurrence.icsMeta?.url,
        reminders: meeting.reminders,
        isAllDay: true,
      );
    }
  }
}

Iterable<MeetingOccurrence> meetingOccurrencesForRanges(
  Iterable<MeetingDetails> meetings, {
  required DateTime Function(MeetingDetails meeting) rangeStartFor,
  required DateTime Function(MeetingDetails meeting) rangeEndFor,
}) sync* {
  final List<MeetingDetails> meetingList = meetings.toList(growable: false);
  final Map<({int deltaAccountId, String uid}), Set<int>> recurrenceExceptions =
      <({int deltaAccountId, String uid}), Set<int>>{};
  for (final MeetingDetails meeting in meetingList) {
    if (meeting.meeting.key.recurrenceId.isEmpty) {
      continue;
    }
    final CalendarDateTime? recurrenceId = meeting.scheduling?.recurrenceId;
    if (recurrenceId == null) {
      continue;
    }
    recurrenceExceptions
        .putIfAbsent((
          deltaAccountId: meeting.meeting.key.deltaAccountId,
          uid: meeting.meeting.key.uid,
        ), () => <int>{})
        .add(recurrenceId.value.microsecondsSinceEpoch);
  }

  for (final MeetingDetails meeting in meetingList) {
    final Set<int>? excludedOccurrenceStarts =
        meeting.meeting.key.recurrenceId.isEmpty
        ? recurrenceExceptions[(
            deltaAccountId: meeting.meeting.key.deltaAccountId,
            uid: meeting.meeting.key.uid,
          )]
        : null;
    for (final MeetingOccurrence occurrence in meeting.occurrencesWithin(
      rangeStartFor(meeting),
      rangeEndFor(meeting),
    )) {
      final String? occurrenceKey = occurrenceKeyFrom(occurrence.id);
      if (excludedOccurrenceStarts != null &&
          occurrenceKey != null &&
          excludedOccurrenceStarts.contains(int.tryParse(occurrenceKey))) {
        continue;
      }
      yield occurrence;
    }
  }
}

@immutable
class MeetingOccurrence {
  const MeetingOccurrence({
    required this.meeting,
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.isAllDay,
    this.description,
    this.location,
    this.url,
    this.reminders,
  });

  final MeetingDetails meeting;
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool isAllDay;
  final String? description;
  final String? location;
  final String? url;
  final ReminderPreferences? reminders;

  CalendarTask get calendarTask {
    return CalendarTask(
      id: 'meeting-grid-$id',
      title: title,
      description: description,
      scheduledTime: start,
      duration: end.difference(start),
      createdAt: meeting.meeting.updatedAt,
      modifiedAt: meeting.meeting.updatedAt,
      location: location,
      endDate: end,
      reminders: reminders,
    );
  }

  bool occursOn(DateTime date) {
    final DateTime dayStart = DateTime(date.year, date.month, date.day);
    if (isAllDay) {
      final DateTime firstDay = DateTime(start.year, start.month, start.day);
      final DateTime lastDay = DateTime(end.year, end.month, end.day);
      return !dayStart.isBefore(firstDay) && !dayStart.isAfter(lastDay);
    }
    final DateTime dayEnd = dayStart.add(const Duration(days: 1));
    return start.isBefore(dayEnd) && end.isAfter(dayStart);
  }
}

@immutable
class MeetingReadRecord {
  const MeetingReadRecord({
    required this.meeting,
    required this.participants,
    required this.revisions,
  });

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
  final List<MeetingRevisionRecord> revisions;
}

@immutable
class MeetingParticipantRecord {
  const MeetingParticipantRecord({
    required this.meetingKey,
    required this.address,
    required this.rsvp,
    this.role,
    this.status,
    this.lastReplySequence,
    this.lastReplyDtStamp,
  });

  final String meetingKey;
  final String address;
  final CalendarParticipantRole? role;
  final CalendarParticipantStatus? status;
  final bool rsvp;
  final int? lastReplySequence;
  final DateTime? lastReplyDtStamp;
}

@immutable
class MeetingRevisionRecord {
  const MeetingRevisionRecord({
    required this.sourceKey,
    required this.meetingKey,
    required this.contentHash,
    required this.method,
    required this.sequence,
    required this.dtStamp,
    required this.disposition,
    required this.receivedAt,
    required this.deltaAccountId,
    required this.deltaMsgId,
    required this.partIndex,
    this.sourceStanzaId,
    this.replyingAttendeeAddress,
    this.replyingAttendeeStatus,
    this.warnings = const <CalendarSchedulingWarning>{},
  });

  final String sourceKey;
  final String meetingKey;
  final String contentHash;
  final CalendarMethod method;
  final int sequence;
  final DateTime dtStamp;
  final MeetingRevisionDisposition disposition;
  final DateTime receivedAt;
  final int deltaAccountId;
  final int deltaMsgId;
  final int partIndex;
  final String? sourceStanzaId;
  final String? replyingAttendeeAddress;
  final CalendarParticipantStatus? replyingAttendeeStatus;
  final Set<CalendarSchedulingWarning> warnings;
}
