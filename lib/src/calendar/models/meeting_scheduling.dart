// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/common/address_tools.dart';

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

  int get storageValue => switch (this) {
    MeetingLifecycle.draft => 0,
    MeetingLifecycle.needsAction => 1,
    MeetingLifecycle.accepted => 2,
    MeetingLifecycle.tentative => 3,
    MeetingLifecycle.declined => 4,
    MeetingLifecycle.cancelled => 5,
    MeetingLifecycle.invalid => 6,
    MeetingLifecycle.scheduled => 7,
  };

  static MeetingLifecycle fromStorage(int value) => switch (value) {
    0 => MeetingLifecycle.draft,
    1 => MeetingLifecycle.needsAction,
    2 => MeetingLifecycle.accepted,
    3 => MeetingLifecycle.tentative,
    4 => MeetingLifecycle.declined,
    5 => MeetingLifecycle.cancelled,
    6 => MeetingLifecycle.invalid,
    7 => MeetingLifecycle.scheduled,
    _ => throw ArgumentError.value(value, 'value', 'Unknown meeting lifecycle'),
  };
}

enum MeetingItemOrigin {
  generated,
  promotedPrivate;

  int get storageValue => switch (this) {
    MeetingItemOrigin.generated => 0,
    MeetingItemOrigin.promotedPrivate => 1,
  };

  static MeetingItemOrigin fromStorage(int value) => switch (value) {
    0 => MeetingItemOrigin.generated,
    1 => MeetingItemOrigin.promotedPrivate,
    _ => throw ArgumentError.value(value, 'value', 'Unknown meeting origin'),
  };
}

enum MeetingRevisionDisposition {
  applied,
  duplicate,
  stale,
  invalid;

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

enum MeetingDeliveryState {
  pending,
  sending,
  sent,
  failed;

  int get storageValue => switch (this) {
    MeetingDeliveryState.pending => 0,
    MeetingDeliveryState.sending => 1,
    MeetingDeliveryState.sent => 2,
    MeetingDeliveryState.failed => 3,
  };

  static MeetingDeliveryState fromStorage(int value) => switch (value) {
    0 => MeetingDeliveryState.pending,
    1 => MeetingDeliveryState.sending,
    2 => MeetingDeliveryState.sent,
    3 => MeetingDeliveryState.failed,
    _ => throw ArgumentError.value(value, 'value', 'Unknown delivery state'),
  };
}

enum MeetingCalendarAction {
  none,
  upsert,
  markCancelled,
  remove;

  bool get mutatesCalendar => this != MeetingCalendarAction.none;

  int get storageValue => switch (this) {
    MeetingCalendarAction.none => 0,
    MeetingCalendarAction.upsert => 1,
    MeetingCalendarAction.markCancelled => 2,
    MeetingCalendarAction.remove => 3,
  };

  static MeetingCalendarAction fromStorage(int value) => switch (value) {
    0 => MeetingCalendarAction.none,
    1 => MeetingCalendarAction.upsert,
    2 => MeetingCalendarAction.markCancelled,
    3 => MeetingCalendarAction.remove,
    _ => throw ArgumentError.value(value, 'value', 'Unknown calendar action'),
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
    required this.localProjectionIcs,
    required this.calendarAction,
    required this.itemOrigin,
    required this.projectionRevision,
    required this.appliedProjectionRevision,
    required this.updatedAt,
    this.warnings = const <CalendarSchedulingWarning>{},
    this.responseStatus,
    this.scheduledItemId,
    this.sourceStanzaId,
    this.sourceDeltaMsgId,
    this.sourceChatJid,
    this.operationId,
    this.operationIcs,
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
  final String localProjectionIcs;
  final MeetingCalendarAction calendarAction;
  final MeetingItemOrigin itemOrigin;
  final int projectionRevision;
  final int appliedProjectionRevision;
  final DateTime updatedAt;
  final Set<CalendarSchedulingWarning> warnings;
  final String? scheduledItemId;
  final String? sourceStanzaId;
  final int? sourceDeltaMsgId;
  final String? sourceChatJid;
  final String? operationId;
  final String? operationIcs;

  bool get hasPendingCalendarMutation =>
      calendarAction.mutatesCalendar &&
      appliedProjectionRevision < projectionRevision;
}

@immutable
class MeetingDetails {
  const MeetingDetails({
    required this.meeting,
    this.participants = const <MeetingParticipantRecord>[],
    this.deliveries = const <MeetingDeliveryRecord>[],
    this.pendingRemovedAttendees = const <CalendarAttendee>[],
    this.scheduling,
    this.canonicalScheduling,
    this.localAccountAddress,
    this.sourceRevision,
  });

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
  final List<MeetingDeliveryRecord> deliveries;
  final List<CalendarAttendee> pendingRemovedAttendees;
  final CalendarSchedulingMessage? scheduling;
  final CalendarSchedulingMessage? canonicalScheduling;
  final String? localAccountAddress;
  final MeetingRevisionRecord? sourceRevision;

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

  MeetingDeliveryRecord? latestDeliveryFor({
    required String address,
    required CalendarMethod method,
    required int sequence,
  }) {
    MeetingDeliveryRecord? latest;
    for (final delivery in deliveries) {
      if (delivery.method != method ||
          delivery.sequence != sequence ||
          !sameBareAddress(delivery.recipientAddress, address)) {
        continue;
      }
      if (latest == null || delivery.updatedAt.isAfter(latest.updatedAt)) {
        latest = delivery;
      }
    }
    return latest;
  }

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
}

@immutable
class MeetingReadRecord {
  const MeetingReadRecord({
    required this.meeting,
    required this.participants,
    this.deliveries = const <MeetingDeliveryRecord>[],
    this.sourceRevision,
  });

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
  final List<MeetingDeliveryRecord> deliveries;
  final MeetingRevisionRecord? sourceRevision;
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
class MeetingDeliveryRecord {
  const MeetingDeliveryRecord({
    required this.deliveryKey,
    required this.meetingKey,
    required this.operationId,
    required this.method,
    required this.sequence,
    required this.recipientAddress,
    required this.state,
    required this.updatedAt,
    this.deltaMsgId,
    this.errorCode,
  });

  final String deliveryKey;
  final String meetingKey;
  final String operationId;
  final CalendarMethod method;
  final int sequence;
  final String recipientAddress;
  final MeetingDeliveryState state;
  final DateTime updatedAt;
  final int? deltaMsgId;
  final String? errorCode;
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
