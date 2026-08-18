// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_meeting.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';

export 'package:axichat/src/calendar/models/calendar_meeting.dart';

enum MeetingMessageDisposition {
  applied,
  duplicate,
  stale,
  invalid;

  bool get appearsInChat =>
      this == MeetingMessageDisposition.applied ||
      this == MeetingMessageDisposition.duplicate;

  int get storageValue => switch (this) {
    MeetingMessageDisposition.applied => 0,
    MeetingMessageDisposition.duplicate => 1,
    MeetingMessageDisposition.stale => 2,
    MeetingMessageDisposition.invalid => 3,
  };

  static MeetingMessageDisposition fromStorage(int value) => switch (value) {
    0 => MeetingMessageDisposition.applied,
    1 => MeetingMessageDisposition.duplicate,
    2 => MeetingMessageDisposition.stale,
    3 => MeetingMessageDisposition.invalid,
    _ => throw ArgumentError.value(
      value,
      'value',
      'Unknown meeting message disposition',
    ),
  };
}

@immutable
class MeetingKey {
  const MeetingKey({
    required this.value,
    required this.deltaAccountId,
    required this.uid,
  });

  factory MeetingKey.create({
    required int deltaAccountId,
    required String uid,
  }) {
    final String normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'UID must not be empty');
    }
    final String source = <Object>[
      deltaAccountId,
      normalizedUid,
    ].join('\u001f');
    return MeetingKey(
      value: sha256.convert(utf8.encode(source)).toString(),
      deltaAccountId: deltaAccountId,
      uid: normalizedUid,
    );
  }

  final String value;
  final int deltaAccountId;
  final String uid;
}

@immutable
class MeetingDraft {
  const MeetingDraft({
    required this.componentId,
    required this.collectionId,
    required this.title,
    required this.start,
    required this.end,
    required this.reminders,
    this.description,
    this.location,
    this.url,
    this.collection,
  });

  final String componentId;
  final String collectionId;
  final String title;
  final String? description;
  final String? location;
  final String? url;
  final CalendarDateTime start;
  final CalendarDateTime end;
  final ReminderPreferences reminders;
  final CalendarCollection? collection;

  bool get allDay => start.isAllDay;

  String get timeZone => start.tzid?.trim() ?? '';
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
    this.localReminderOverride,
    this.sourceCalendarItemId,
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
  final ReminderPreferences? localReminderOverride;
  final String? sourceCalendarItemId;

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
    ReminderPreferences? localReminderOverride,
    bool clearLocalReminderOverride = false,
    String? sourceCalendarItemId,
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
      localReminderOverride: clearLocalReminderOverride
          ? null
          : localReminderOverride ?? this.localReminderOverride,
      sourceCalendarItemId: sourceCalendarItemId ?? this.sourceCalendarItemId,
    );
  }
}

@immutable
class MeetingDetails {
  const MeetingDetails({
    required this.record,
    this.participants = const <MeetingParticipantRecord>[],
    this.scheduling,
    this.localAccountAddress,
    this.sourceMessage,
  });

  final MeetingRecord record;
  final List<MeetingParticipantRecord> participants;
  final CalendarSchedulingMessage? scheduling;
  final String? localAccountAddress;
  final MeetingMessageRecord? sourceMessage;

  CalendarIcsCodec get _codec => const CalendarIcsCodec();

  DateTime _utcWallClock(DateTime value) => DateTime.utc(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
    value.second,
    value.millisecond,
    value.microsecond,
  );

  DateTime _localWallClock(DateTime value) => DateTime(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
    value.second,
    value.millisecond,
    value.microsecond,
  );

  CalendarDateTime _utcWallCalendarDateTime(CalendarDateTime value) =>
      value.copyWith(value: _utcWallClock(value.value));

  CalendarTask _recurrenceTaskOnUtcWallClock(
    CalendarTask task,
    String? timeZone,
  ) {
    final RecurrenceRule? recurrence = task.recurrence;
    DateTime? until = recurrence?.until;
    if (until != null &&
        recurrence?.untilIsDate == false &&
        until.isUtc &&
        timeZone != null) {
      until = _codec
          .schedulingWallTime(localInstant: until, timeZone: timeZone)
          .value;
    }
    final Map<String, TaskOccurrenceOverride> overrides =
        <String, TaskOccurrenceOverride>{};
    for (final MapEntry<String, TaskOccurrenceOverride> entry
        in task.occurrenceOverrides.entries) {
      final DateTime? originalStart =
          entry.value.recurrenceId?.value ??
          task.originalStartForOccurrenceKey(entry.key);
      final String key = originalStart == null
          ? entry.key
          : _utcWallClock(originalStart).microsecondsSinceEpoch.toString();
      overrides[key] = entry.value.copyWith(
        scheduledTime: entry.value.scheduledTime == null
            ? null
            : _utcWallClock(entry.value.scheduledTime!),
        endDate: entry.value.endDate == null
            ? null
            : _utcWallClock(entry.value.endDate!),
        recurrenceId: entry.value.recurrenceId == null
            ? null
            : _utcWallCalendarDateTime(entry.value.recurrenceId!),
      );
    }
    return task.copyWith(
      scheduledTime: task.scheduledTime == null
          ? null
          : _utcWallClock(task.scheduledTime!),
      endDate: task.endDate == null ? null : _utcWallClock(task.endDate!),
      recurrence: recurrence?.copyWith(
        until: until == null ? null : _utcWallClock(until),
        rDates: recurrence.rDates
            .map(_utcWallCalendarDateTime)
            .toList(growable: false),
        exDates: recurrence.exDates
            .map(_utcWallCalendarDateTime)
            .toList(growable: false),
      ),
      occurrenceOverrides: overrides,
    );
  }

  CalendarModel? get _localModel {
    final CalendarModel? canonical = scheduling?.model;
    if (canonical == null) {
      return null;
    }
    return _codec.localSchedulingProjection(canonical);
  }

  bool get hasSenderIdentityWarning =>
      record.warnings.contains(
        CalendarSchedulingWarning.senderOrganizerMismatch,
      ) ||
      sourceMessage?.warnings.contains(
            CalendarSchedulingWarning.senderOrganizerMismatch,
          ) ==
          true;

  bool get canEdit =>
      record.role.canManage &&
      record.operationId == null &&
      record.lifecycle != MeetingLifecycle.cancelled &&
      record.lifecycle != MeetingLifecycle.invalid;

  bool get canSendResponse =>
      record.role.canRespond &&
      record.operationId == null &&
      record.lifecycle != MeetingLifecycle.cancelled &&
      record.lifecycle != MeetingLifecycle.invalid &&
      scheduling != null;

  bool get canCancel =>
      record.role.canManage &&
      record.operationId == null &&
      record.lifecycle != MeetingLifecycle.draft &&
      record.lifecycle != MeetingLifecycle.cancelled &&
      record.lifecycle != MeetingLifecycle.invalid &&
      scheduling?.attendees.isNotEmpty == true;

  bool get canRetry => record.operationId != null;

  CalendarTask? get _presentedTask {
    return _localModel?.tasks.values.firstOrNull;
  }

  DayEvent? get _presentedDayEvent {
    return _localModel?.dayEvents.values.firstOrNull;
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

  ReminderPreferences get effectiveReminders =>
      record.localReminderOverride ??
      _presentedTask?.effectiveReminders ??
      _presentedDayEvent?.effectiveReminders ??
      ReminderPreferences.defaults();

  DateTime? get historyBoundary {
    final DateTime? boundary;
    final CalendarTask? task = _presentedTask;
    final DayEvent? event = _presentedDayEvent;
    boundary = task?.hasRecurrenceData == true
        ? task!.finiteRecurrenceEnd
        : event?.recurrence != null
        ? event!.finiteRecurrenceEnd
        : end ?? start;
    if (boundary == null || !isAllDay) {
      return boundary;
    }
    return DateTime(
      boundary.year,
      boundary.month,
      boundary.day,
    ).add(const Duration(days: 1));
  }

  MeetingOccurrence? nextOccurrenceAtOrAfter(DateTime instant) =>
      _nextOccurrence(instant, includeOngoing: true);

  MeetingOccurrence? nextOccurrenceStartingAtOrAfter(DateTime instant) =>
      _nextOccurrence(instant, includeOngoing: false);

  MeetingOccurrence? _nextOccurrence(
    DateTime instant, {
    required bool includeOngoing,
  }) {
    if (!record.lifecycle.appearsOnCalendar) {
      return null;
    }
    final CalendarModel? canonicalModel = scheduling?.model;
    final CalendarTask? storedTask = canonicalModel?.tasks.values.firstOrNull;
    if (storedTask != null) {
      final String? timeZone = canonicalModel?.collection?.timeZone;
      final bool usesUtc =
          timeZone == null && storedTask.scheduledTime?.isUtc == true;
      final bool isFloating = timeZone == null && !usesUtc;
      final CalendarTask task = _recurrenceTaskOnUtcWallClock(
        storedTask,
        timeZone,
      );
      final DateTime wallInstant = _utcWallClock(
        timeZone == null
            ? usesUtc
                  ? instant.toUtc()
                  : instant
            : _codec
                  .schedulingWallTime(localInstant: instant, timeZone: timeZone)
                  .value,
      );
      final CalendarTask? occurrence = includeOngoing
          ? task.nextOccurrenceAtOrAfter(wallInstant)
          : task.nextOccurrenceStartingAtOrAfter(wallInstant);
      final DateTime? wallStart = occurrence?.scheduledTime;
      if (occurrence == null || wallStart == null) {
        return null;
      }
      final DateTime wallEnd = occurrence.effectiveEndDate ?? wallStart;
      final DateTime? resolvedStart = _codec.resolveSchedulingDateTime(
        CalendarDateTime(
          value: isFloating ? _localWallClock(wallStart) : wallStart,
          tzid: timeZone,
          isFloating: isFloating,
        ),
        canonicalModel?.collection,
      );
      final DateTime? resolvedEnd = _codec.resolveSchedulingDateTime(
        CalendarDateTime(
          value: isFloating ? _localWallClock(wallEnd) : wallEnd,
          tzid: timeZone,
          isFloating: isFloating,
        ),
        canonicalModel?.collection,
      );
      if (resolvedStart == null || resolvedEnd == null) {
        return null;
      }
      return MeetingOccurrence(
        details: this,
        id: '${record.key.value}:${occurrence.id}',
        recurrenceKey: occurrence.occurrenceKey,
        title: occurrence.title,
        start: resolvedStart.toLocal(),
        end: resolvedEnd.toLocal(),
        description: occurrence.description,
        location: occurrence.location,
        url: occurrence.icsMeta?.url,
        reminders: effectiveReminders,
        isAllDay: false,
      );
    }
    final DayEvent? dayEvent = _presentedDayEvent;
    if (dayEvent == null) {
      return null;
    }
    final DateTime calendarDay = DateTime(
      instant.year,
      instant.month,
      instant.day,
    );
    final DateTime day = !includeOngoing && instant.isAfter(calendarDay)
        ? calendarDay.add(const Duration(days: 1))
        : calendarDay;
    final DayEvent? occurrence = includeOngoing
        ? dayEvent.nextOccurrenceAtOrAfter(day)
        : dayEvent.nextOccurrenceStartingAtOrAfter(day);
    if (occurrence == null) {
      return null;
    }
    return MeetingOccurrence(
      details: this,
      id: '${record.key.value}:${occurrence.id}',
      recurrenceKey: occurrenceKeyFrom(occurrence.id),
      title: occurrence.title,
      start: occurrence.normalizedStart,
      end: occurrence.normalizedEnd,
      description: occurrence.description,
      location: occurrence.location,
      url: occurrence.icsMeta?.url,
      reminders: effectiveReminders,
      isAllDay: true,
    );
  }

  Iterable<MeetingOccurrence> occurrencesIntersecting(
    DateTime rangeStart,
    DateTime rangeEnd,
  ) sync* {
    if (!record.lifecycle.appearsOnCalendar) {
      return;
    }
    final CalendarModel? canonicalModel = scheduling?.model;
    final CalendarTask? storedTask = canonicalModel?.tasks.values.firstOrNull;
    CalendarTask? canonicalTask;
    if (storedTask != null) {
      canonicalTask = _recurrenceTaskOnUtcWallClock(
        storedTask,
        canonicalModel?.collection?.timeZone,
      );
    }
    if (canonicalTask != null) {
      final String? timeZone = canonicalModel?.collection?.timeZone;
      final bool usesUtc =
          timeZone == null && storedTask?.scheduledTime?.isUtc == true;
      final bool isFloating = timeZone == null && !usesUtc;
      final DateTime wallRangeStart = _utcWallClock(
        timeZone == null
            ? usesUtc
                  ? rangeStart.toUtc()
                  : rangeStart
            : _codec
                  .schedulingWallTime(
                    localInstant: rangeStart,
                    timeZone: timeZone,
                  )
                  .value,
      );
      final DateTime wallRangeEnd = _utcWallClock(
        timeZone == null
            ? usesUtc
                  ? rangeEnd.toUtc()
                  : rangeEnd
            : _codec
                  .schedulingWallTime(
                    localInstant: rangeEnd,
                    timeZone: timeZone,
                  )
                  .value,
      );
      final Iterable<CalendarTask> occurrences = canonicalTask.hasRecurrenceData
          ? canonicalTask.occurrencesIntersecting(wallRangeStart, wallRangeEnd)
          : <CalendarTask>[canonicalTask];
      for (final CalendarTask occurrence in occurrences) {
        final DateTime? wallStart = occurrence.scheduledTime;
        if (wallStart == null) {
          continue;
        }
        final DateTime wallEnd = occurrence.effectiveEndDate ?? wallStart;
        final DateTime? resolvedStart = _codec.resolveSchedulingDateTime(
          CalendarDateTime(
            value: isFloating ? _localWallClock(wallStart) : wallStart,
            tzid: timeZone,
            isFloating: isFloating,
          ),
          canonicalModel?.collection,
        );
        final DateTime? resolvedEnd = _codec.resolveSchedulingDateTime(
          CalendarDateTime(
            value: isFloating ? _localWallClock(wallEnd) : wallEnd,
            tzid: timeZone,
            isFloating: isFloating,
          ),
          canonicalModel?.collection,
        );
        if (resolvedStart == null || resolvedEnd == null) {
          continue;
        }
        final DateTime occurrenceStart = resolvedStart.toLocal();
        final DateTime occurrenceEnd = resolvedEnd.toLocal();
        final bool intersects = occurrenceStart.isAtSameMomentAs(occurrenceEnd)
            ? !occurrenceStart.isBefore(rangeStart) &&
                  occurrenceStart.isBefore(rangeEnd)
            : occurrenceStart.isBefore(rangeEnd) &&
                  occurrenceEnd.isAfter(rangeStart);
        if (!intersects) {
          continue;
        }
        yield MeetingOccurrence(
          details: this,
          id: '${record.key.value}:${occurrence.id}',
          recurrenceKey: occurrence.occurrenceKey,
          title: occurrence.title,
          start: occurrenceStart,
          end: occurrenceEnd,
          description: occurrence.description,
          location: occurrence.location,
          url: occurrence.icsMeta?.url,
          reminders: effectiveReminders,
          isAllDay: false,
        );
      }
      return;
    }
    final DayEvent? dayEvent = _presentedDayEvent;
    if (dayEvent == null) {
      return;
    }
    for (final DayEvent occurrence in dayEvent.occurrencesIntersecting(
      rangeStart,
      rangeEnd,
    )) {
      final String? recurrenceKey = occurrenceKeyFrom(occurrence.id);
      yield MeetingOccurrence(
        details: this,
        id: '${record.key.value}:${occurrence.id}',
        title: occurrence.title,
        start: occurrence.normalizedStart,
        end: occurrence.normalizedEnd,
        recurrenceKey: recurrenceKey,
        description: occurrence.description,
        location: occurrence.location,
        url: occurrence.icsMeta?.url,
        reminders: effectiveReminders,
        isAllDay: true,
      );
    }
  }
}

extension MeetingDetailsCollection on Iterable<MeetingDetails> {
  List<MeetingOccurrence> occurrencesIntersecting(
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final List<MeetingOccurrence> occurrences = expand(
      (MeetingDetails meeting) =>
          meeting.occurrencesIntersecting(rangeStart, rangeEnd),
    ).toList(growable: false);
    occurrences.sort((first, second) {
      final int startComparison = first.start.compareTo(second.start);
      return startComparison != 0
          ? startComparison
          : first.id.compareTo(second.id);
    });
    return List<MeetingOccurrence>.unmodifiable(occurrences);
  }

  Iterable<Reminder> remindersAfter(DateTime now) sync* {
    for (final MeetingDetails meeting in this) {
      final int limit = meeting.effectiveReminders.maxRecurringInstances;
      if (limit == 0) {
        continue;
      }
      var cursor = now.subtract(meeting.effectiveReminders.maxOffset);
      var emitted = 0;
      while (emitted < limit) {
        final MeetingOccurrence? occurrence = meeting
            .nextOccurrenceStartingAtOrAfter(cursor);
        if (occurrence == null) {
          break;
        }
        if (occurrence.calendarTask.hasScheduledReminderAfter(now)) {
          yield occurrence.calendarTask;
          emitted += 1;
        }
        cursor = occurrence.isAllDay
            ? DateTime(
                occurrence.start.year,
                occurrence.start.month,
                occurrence.start.day,
              ).add(const Duration(days: 1))
            : occurrence.start.add(const Duration(microseconds: 1));
      }
    }
  }
}

@immutable
class MeetingOccurrence {
  const MeetingOccurrence({
    required this.details,
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.isAllDay,
    this.recurrenceKey,
    this.description,
    this.location,
    this.url,
    this.reminders,
  });

  final MeetingDetails details;
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool isAllDay;
  final String? recurrenceKey;
  final String? description;
  final String? location;
  final String? url;
  final ReminderPreferences? reminders;

  CalendarMeeting get calendarMeeting => CalendarMeeting(
    key: details.record.key.value,
    role: details.record.role,
    lifecycle: details.record.lifecycle,
    responseStatus: details.record.responseStatus,
    hasPendingDelivery: details.record.operationId != null,
    occurrenceKey: recurrenceKey,
  );

  CalendarTask get calendarTask {
    return CalendarTask(
      id: 'meeting-grid-$id',
      title: title,
      description: description,
      scheduledTime: start,
      duration: end.difference(start),
      createdAt: details.record.updatedAt,
      modifiedAt: details.record.updatedAt,
      location: location,
      endDate: end,
      reminders: reminders,
      meeting: calendarMeeting,
    );
  }

  DayEvent get calendarDayEvent => DayEvent(
    id: 'meeting-grid-$id',
    title: title,
    startDate: start,
    endDate: end,
    description: description,
    reminders: reminders,
    createdAt: details.record.updatedAt,
    modifiedAt: details.record.updatedAt,
    location: location,
    meeting: calendarMeeting,
  );

  bool occursOn(DateTime date) {
    final DateTime dayStart = DateTime(date.year, date.month, date.day);
    if (isAllDay) {
      final DateTime firstDay = DateTime(start.year, start.month, start.day);
      final DateTime lastDay = DateTime(end.year, end.month, end.day);
      return !dayStart.isBefore(firstDay) && !dayStart.isAfter(lastDay);
    }
    final DateTime dayEnd = dayStart.add(const Duration(days: 1));
    if (end.isAtSameMomentAs(start)) {
      return !start.isBefore(dayStart) && start.isBefore(dayEnd);
    }
    return start.isBefore(dayEnd) && end.isAfter(dayStart);
  }
}

@immutable
class MeetingReadRecord {
  const MeetingReadRecord({
    required this.meeting,
    required this.participants,
    this.sourceMessage,
  });

  final MeetingRecord meeting;
  final List<MeetingParticipantRecord> participants;
  final MeetingMessageRecord? sourceMessage;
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
class MeetingMessageRecord {
  const MeetingMessageRecord({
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
  final MeetingMessageDisposition disposition;
  final DateTime receivedAt;
  final int deltaAccountId;
  final int deltaMsgId;
  final int partIndex;
  final String? sourceStanzaId;
  final String? replyingAttendeeAddress;
  final CalendarParticipantStatus? replyingAttendeeStatus;
  final Set<CalendarSchedulingWarning> warnings;
}
