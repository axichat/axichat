// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';

enum MeetingRole {
  organizer,
  attendee,
  informational;

  bool get canRespond => this == MeetingRole.attendee;
  bool get canManage => this == MeetingRole.organizer;
}

enum MeetingLifecycle {
  draft,
  needsAction,
  accepted,
  tentative,
  declined,
  cancelled,
  invalid;

  bool get needsResponse => this == MeetingLifecycle.needsAction;
  bool get isScheduled =>
      this == MeetingLifecycle.accepted || this == MeetingLifecycle.tentative;
  bool get disablesReminders =>
      this == MeetingLifecycle.declined ||
      this == MeetingLifecycle.cancelled ||
      this == MeetingLifecycle.invalid;
}

enum MeetingRevisionDisposition { applied, duplicate, stale, invalid }

enum MeetingDeliveryState {
  pending,
  sending,
  sent,
  failed;

  bool get canRetry => this == MeetingDeliveryState.failed;
}

enum MeetingCalendarAction {
  none,
  upsert,
  markCancelled,
  remove;

  bool get mutatesCalendar => this != MeetingCalendarAction.none;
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
    required this.calendarAction,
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
  final MeetingCalendarAction calendarAction;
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
class MeetingInvitationData {
  const MeetingInvitationData({
    required this.meeting,
    this.participants = const <MeetingParticipantRecord>[],
    this.scheduling,
  });

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
  final CalendarSchedulingMessage? scheduling;

  String? get title {
    final model = scheduling?.model;
    if (model == null) {
      return null;
    }
    for (final task in model.tasks.values) {
      return task.title;
    }
    for (final event in model.dayEvents.values) {
      return event.title;
    }
    return null;
  }

  DateTime? get start {
    final model = scheduling?.model;
    if (model == null) {
      return null;
    }
    for (final task in model.tasks.values) {
      return task.scheduledTime;
    }
    for (final event in model.dayEvents.values) {
      return event.startDate;
    }
    return null;
  }

  DateTime? get end {
    final model = scheduling?.model;
    if (model == null) {
      return null;
    }
    for (final task in model.tasks.values) {
      return task.endDate ??
          (task.scheduledTime != null && task.duration != null
              ? task.scheduledTime!.add(task.duration!)
              : null);
    }
    for (final event in model.dayEvents.values) {
      return event.endDate;
    }
    return null;
  }

  bool get isAllDay {
    final model = scheduling?.model;
    return model != null && model.tasks.isEmpty && model.dayEvents.isNotEmpty;
  }

  String? get location {
    final model = scheduling?.model;
    if (model == null) {
      return null;
    }
    for (final task in model.tasks.values) {
      return task.location;
    }
    return null;
  }

  String? get description {
    final model = scheduling?.model;
    if (model == null) {
      return null;
    }
    for (final task in model.tasks.values) {
      return task.description;
    }
    for (final event in model.dayEvents.values) {
      return event.description;
    }
    return null;
  }
}

@immutable
class MeetingReadRecord {
  const MeetingReadRecord({required this.meeting, required this.participants});

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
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
}
