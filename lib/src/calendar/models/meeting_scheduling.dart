// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/scheduling/meeting_attendance_service.dart';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_meeting.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/storage/models/file_models.dart';
import 'package:axichat/src/storage/models/message_models.dart';

export 'package:axichat/src/calendar/models/calendar_meeting.dart';

@immutable
class MeetingAccount {
  const MeetingAccount({required this.deltaAccountId, required this.address});

  final int deltaAccountId;
  final String address;
}

@immutable
class MeetingGuestIntent {
  const MeetingGuestIntent({
    required this.recipient,
    required this.role,
    this.included = true,
  });

  final EmailRecipientIntent recipient;
  final CalendarParticipantRole role;
  final bool included;

  bool get hasEditableRole => role.isEditableGuestRole;
}

@immutable
class MeetingOrganizerReview {
  const MeetingOrganizerReview({
    required this.request,
    required this.recipientKeys,
  });

  final CalendarSchedulingMessage? request;
  final Set<ComposerRecipientKey> recipientKeys;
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
    if (deltaAccountId <= 0) {
      throw ArgumentError.value(
        deltaAccountId,
        'deltaAccountId',
        'Delta account ID must be positive',
      );
    }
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
    required this.deltaAccountId,
    required this.componentId,
    required this.collectionId,
    required this.title,
    required this.start,
    required this.end,
    required this.reminders,
    this.selectedStartInstant,
    this.selectedEndInstant,
    this.retainScheduleDuration = false,
    this.recurrence,
    this.requestResponses = true,
    this.description,
    this.location,
    this.url,
    this.collection,
    this.createdAt,
    this.icsMeta,
    this.occurrenceOverrides = const <String, TaskOccurrenceOverride>{},
  });

  final int deltaAccountId;
  final String componentId;
  final String collectionId;
  final String title;
  final String? description;
  final String? location;
  final String? url;
  final CalendarDateTime start;
  final CalendarDateTime end;
  final DateTime? selectedStartInstant;
  final DateTime? selectedEndInstant;
  final bool retainScheduleDuration;
  final ReminderPreferences reminders;
  final RecurrenceRule? recurrence;
  final bool requestResponses;
  final CalendarCollection? collection;
  final DateTime? createdAt;
  final CalendarIcsMeta? icsMeta;
  final Map<String, TaskOccurrenceOverride> occurrenceOverrides;

  bool get allDay => start.isAllDay;

  String get timeZone => start.tzid?.trim() ?? '';
}

extension MeetingSchedule on CalendarSchedulingMessage {
  CalendarDateTime? get sourceStart {
    final task = model?.tasks.values.firstOrNull;
    return task == null
        ? null
        : const CalendarIcsCodec().schedulingTaskStart(task, model?.collection);
  }
}

bool _usesZonedRecurrence(CalendarTask task, CalendarCollection? collection) =>
    const CalendarIcsCodec().schedulingRecurrenceSource(task, collection) !=
    null;

final _firstZonedMeetingRanges = Expando<({DateTime? start, DateTime? end})>();

({DateTime? start, DateTime? end})? _firstZonedMeetingRange(
  CalendarModel? model,
) {
  if (model == null) return null;
  final cached = _firstZonedMeetingRanges[model];
  if (cached != null) return cached;
  final task = model.tasks.values.firstOrNull;
  final collection = model.collection;
  if (task == null || !_usesZonedRecurrence(task, collection)) return null;
  final first = task.nextOccurrenceStartingAtOrAfter(
    DateTime.utc(1),
    collection: collection,
  );
  final range = (start: first?.scheduledTime, end: first?.effectiveEndDate);
  _firstZonedMeetingRanges[model] = range;
  return range;
}

@immutable
class MeetingMessage {
  MeetingMessage({
    required this.source,
    required this.attachment,
    required this.attachmentSortOrder,
    required CalendarSchedulingMimePart calendarPart,
    required this.scheduling,
    required this.localAccountAddress,
    CalendarIcsCodec codec = const CalendarIcsCodec(),
  }) : key = MeetingKey.create(
         deltaAccountId: source.requiredDeltaAccountId,
         uid: scheduling.uid,
       ),
       warnings = _meetingMessageWarnings(
         source: source,
         calendarPart: calendarPart,
         scheduling: scheduling,
         localAccountAddress: localAccountAddress,
         codec: codec,
       ) {
    if (source.chatId.trim().isEmpty || !isValidAddress(localAccountAddress)) {
      throw ArgumentError('Meeting message identity is invalid.');
    }
  }

  final Message source;
  final FileMetadataData attachment;
  final int attachmentSortOrder;
  final CalendarSchedulingMessage scheduling;
  final String localAccountAddress;
  final MeetingKey key;
  final Set<CalendarSchedulingWarning> warnings;

  String get sourceMessageId => _requiredStoredMessageId(source);

  DateTime get receivedAt => _requiredMessageTimestamp(source);

  bool get authoredLocally =>
      sameBareAddress(source.senderJid, localAccountAddress);

  bool get confirmedSent =>
      source.acked && source.received && source.error.isNone;

  MeetingRole get localRole {
    if (sameBareAddress(scheduling.organizer.address, localAccountAddress)) {
      return MeetingRole.organizer;
    }
    if (scheduling.attendees.any(
      (attendee) => sameBareAddress(attendee.address, localAccountAddress),
    )) {
      return MeetingRole.attendee;
    }
    return MeetingRole.informational;
  }

  CalendarAttendee? get replyingAttendee =>
      scheduling.method.isReply ? scheduling.attendees.singleOrNull : null;

  CalendarMethod get method => scheduling.method;

  int get sequence => scheduling.sequence;

  DateTime get dtStamp => scheduling.dtStamp;

  bool get hasBlockingWarning =>
      warnings.contains(CalendarSchedulingWarning.mimeMethodMismatch) ||
      warnings.contains(CalendarSchedulingWarning.senderOrganizerMismatch) ||
      warnings.contains(CalendarSchedulingWarning.unsupportedCharset) ||
      warnings.contains(CalendarSchedulingWarning.unsupportedTimeZone);

  CalendarModel? get _localModel {
    final CalendarModel? model = scheduling.model;
    return model == null
        ? null
        : const CalendarIcsCodec().toLocalSchedulingModel(model);
  }

  CalendarTask? get _presentedTask => _localModel?.tasks.values.firstOrNull;

  DayEvent? get _presentedDayEvent => _localModel?.dayEvents.values.firstOrNull;

  String? get title => _presentedTask?.title ?? _presentedDayEvent?.title;

  DateTime? get start {
    final range = _firstZonedMeetingRange(scheduling.model);
    return range == null
        ? _presentedTask?.scheduledTime ?? _presentedDayEvent?.startDate
        : range.start?.toLocal();
  }

  DateTime? get end {
    final range = _firstZonedMeetingRange(scheduling.model);
    return range == null
        ? _presentedTask?.effectiveEndDate ?? _presentedDayEvent?.endDate
        : range.end?.toLocal();
  }

  bool get isAllDay {
    final CalendarModel? model = scheduling.model;
    return model != null && model.tasks.isEmpty && model.dayEvents.isNotEmpty;
  }

  MeetingLifecycle get presentationLifecycle => switch (method) {
    CalendarMethod.cancel => MeetingLifecycle.cancelled,
    CalendarMethod.request when localRole.canManage =>
      MeetingLifecycle.scheduled,
    CalendarMethod.request => MeetingLifecycle.needsAction,
    _ => MeetingLifecycle.invalid,
  };
}

@immutable
class MeetingDetails {
  const MeetingDetails({
    required this.key,
    required this.organizerAddress,
    required this.role,
    required this.lifecycle,
    required this.method,
    required this.sequence,
    required this.dtStamp,
    required this.updatedAt,
    required this.localAccountAddress,
    required this.messages,
    required this.participants,
    required this.warnings,
    this.responseStatus,
    this.latestLocalReply,
    this.scheduling,
    this.requestSource,
    this.localReminderPreferences,
    this.privateAttendance,
  });

  factory MeetingDetails.fromMessages({
    required List<MeetingMessage> messages,
    ReminderPreferences? localReminderPreferences,
    Map<String, MeetingAttendanceChoice> attendance = const {},
  }) {
    if (messages.isEmpty) {
      throw ArgumentError.value(messages, 'messages', 'History is empty.');
    }
    final List<MeetingMessage> history = List<MeetingMessage>.of(messages)
      ..sort(_compareMeetingMessageSources);
    final MeetingMessage first = history.first;
    for (final MeetingMessage message in history.skip(1)) {
      if (message.key.value != first.key.value ||
          !sameBareAddress(
            message.localAccountAddress,
            first.localAccountAddress,
          )) {
        throw ArgumentError('Meeting history contains multiple identities.');
      }
    }

    final Set<CalendarSchedulingWarning> warnings = <CalendarSchedulingWarning>{
      for (final MeetingMessage message in history) ...message.warnings,
    };
    final List<MeetingMessage> eligible = history
        .where(
          (message) =>
              !message.hasBlockingWarning &&
              message.scheduling.recurrenceId == null,
        )
        .toList(growable: false);
    final MeetingMessage? firstRequest = eligible
        .where((message) => message.method.isRequest)
        .firstOrNull;
    final String? organizerAddress = firstRequest == null
        ? null
        : normalizedAddressKey(firstRequest.scheduling.organizer.address);
    final List<MeetingMessage> organizerHistory = <MeetingMessage>[];
    for (final MeetingMessage message in eligible) {
      if (organizerAddress != null &&
          !sameBareAddress(
            message.scheduling.organizer.address,
            organizerAddress,
          )) {
        warnings.add(CalendarSchedulingWarning.organizerChanged);
        continue;
      }
      organizerHistory.add(message);
    }
    final List<MeetingMessage> requests =
        organizerHistory
            .where(
              (message) =>
                  message.method.isRequest &&
                  message.localRole != MeetingRole.informational,
            )
            .toList(growable: false)
          ..sort(_compareMeetingProtocolOrder);
    MeetingMessage? currentRequest;
    for (final MeetingMessage request in requests) {
      final MeetingMessage? applied = currentRequest;
      if (applied == null ||
          request.sequence > applied.sequence ||
          request.sequence == applied.sequence &&
              request.dtStamp.isAfter(applied.dtStamp)) {
        currentRequest = request;
      }
    }
    if (currentRequest == null) {
      final MeetingMessage fallback = history.last;
      final CalendarSchedulingMessage scheduling = fallback.scheduling;
      return MeetingDetails(
        key: fallback.key,
        organizerAddress: normalizedAddressKeyOrEmpty(
          scheduling.organizer.address,
        ),
        role: fallback.localRole,
        lifecycle: MeetingLifecycle.invalid,
        method: scheduling.method,
        sequence: scheduling.sequence,
        dtStamp: scheduling.dtStamp.toUtc(),
        updatedAt: fallback.receivedAt,
        localAccountAddress: fallback.localAccountAddress,
        messages: List<MeetingMessage>.unmodifiable(history),
        participants: List<CalendarAttendee>.unmodifiable(scheduling.attendees),
        warnings: Set<CalendarSchedulingWarning>.unmodifiable(warnings),
        scheduling: scheduling.isRequest ? scheduling : null,
        localReminderPreferences: localReminderPreferences?.normalized(),
      );
    }
    final MeetingMessage appliedRequest = currentRequest;

    final CalendarSchedulingMessage request = appliedRequest.scheduling;
    final MeetingRole role = appliedRequest.localRole;
    List<CalendarAttendee> participants = List<CalendarAttendee>.of(
      request.attendees,
    );
    DateTime updatedAt = appliedRequest.receivedAt;

    if (role.canManage) {
      final List<MeetingMessage> removals =
          organizerHistory
              .where(
                (message) =>
                    message.method.isCancel &&
                    message.authoredLocally &&
                    message.scheduling.cancellationScope ==
                        CalendarCancellationScope.attendeeRemoval &&
                    _meetingProtocolOrderAtLeast(message, appliedRequest),
              )
              .toList(growable: false)
            ..sort(_compareMeetingProtocolOrder);
      for (final MeetingMessage removal in removals) {
        final Set<String> removedAddresses = removal.scheduling.attendees
            .map((attendee) => normalizedAddressKeyOrEmpty(attendee.address))
            .toSet();
        participants = participants
            .where(
              (attendee) => !removedAddresses.contains(
                normalizedAddressKeyOrEmpty(attendee.address),
              ),
            )
            .toList(growable: false);
        if (removal.receivedAt.isAfter(updatedAt)) {
          updatedAt = removal.receivedAt;
        }
      }
    }

    final List<MeetingMessage> fullCancellations =
        organizerHistory
            .where(
              (message) =>
                  message.method.isCancel &&
                  (message.scheduling.cancellationScope !=
                          CalendarCancellationScope.attendeeRemoval ||
                      role.canRespond) &&
                  message.authoredLocally == role.canManage &&
                  _meetingProtocolOrderAtLeast(message, appliedRequest),
            )
            .toList(growable: false)
          ..sort(_compareMeetingProtocolOrder);
    final MeetingMessage? cancellation = fullCancellations.lastOrNull;

    final Map<String, MeetingMessage> repliesByAddress =
        <String, MeetingMessage>{};
    MeetingMessage? latestLocalReply;
    for (final MeetingMessage message in organizerHistory) {
      final CalendarAttendee? attendee = message.replyingAttendee;
      final CalendarParticipantStatus? status = attendee?.status;
      if (!message.method.isReply ||
          attendee == null ||
          status == null ||
          message.sequence != appliedRequest.sequence ||
          message.authoredLocally != role.canRespond ||
          (!status.isAccepted && !status.isTentative && !status.isDeclined) ||
          !participants.any(
            (participant) =>
                sameBareAddress(participant.address, attendee.address),
          )) {
        continue;
      }
      final String address = normalizedAddressKeyOrEmpty(attendee.address);
      if (role.canRespond &&
          sameBareAddress(address, appliedRequest.localAccountAddress)) {
        final previousLocalReply = latestLocalReply;
        if (previousLocalReply == null ||
            _compareMeetingProtocolOrder(previousLocalReply, message) < 0) {
          latestLocalReply = message;
        }
        if (!message.confirmedSent) continue;
      }
      final MeetingMessage? previous = repliesByAddress[address];
      if (previous == null ||
          _compareMeetingProtocolOrder(previous, message) < 0) {
        repliesByAddress[address] = message;
      }
    }
    CalendarParticipantStatus? responseStatus = role.canManage
        ? CalendarParticipantStatus.accepted
        : CalendarParticipantStatus.needsAction;
    for (final MapEntry<String, MeetingMessage> entry
        in repliesByAddress.entries) {
      final CalendarAttendee reply = entry.value.replyingAttendee!;
      final int participantIndex = participants.indexWhere(
        (participant) => sameBareAddress(participant.address, entry.key),
      );
      if (participantIndex < 0) {
        continue;
      }
      participants = List<CalendarAttendee>.of(participants)
        ..[participantIndex] = participants[participantIndex].copyWith(
          status: reply.status,
          rsvp: false,
        );
      if (role.canRespond &&
          sameBareAddress(entry.key, appliedRequest.localAccountAddress)) {
        responseStatus = reply.status;
      }
      if (entry.value.receivedAt.isAfter(updatedAt)) {
        updatedAt = entry.value.receivedAt;
      }
    }

    MeetingAttendanceChoice? privateAttendance;
    if (role.canRespond && cancellation == null) {
      final reply =
          repliesByAddress[normalizedAddressKeyOrEmpty(
            appliedRequest.localAccountAddress,
          )];
      final choice =
          attendance[MeetingAttendanceChoice.keyFor(
            accountAddress: appliedRequest.localAccountAddress,
            uid: appliedRequest.key.uid,
            sequence: appliedRequest.sequence,
          )];
      if (choice != null &&
          sameBareAddress(
            choice.accountAddress,
            appliedRequest.localAccountAddress,
          ) &&
          choice.uid == appliedRequest.key.uid &&
          choice.sequence == appliedRequest.sequence &&
          (reply == null || choice.updatedAt.isAfter(reply.dtStamp))) {
        privateAttendance = choice;
      }
      if (privateAttendance != null) {
        responseStatus = privateAttendance.status;
        participants = [
          for (final attendee in participants)
            if (sameBareAddress(
              attendee.address,
              appliedRequest.localAccountAddress,
            ))
              attendee.copyWith(status: privateAttendance.status)
            else
              attendee,
        ];
        if (privateAttendance.updatedAt.isAfter(updatedAt)) {
          updatedAt = privateAttendance.updatedAt;
        }
      }
    }

    final MeetingLifecycle lifecycle;
    final CalendarMethod method;
    final int sequence;
    final DateTime dtStamp;
    if (cancellation != null) {
      lifecycle = MeetingLifecycle.cancelled;
      method = CalendarMethod.cancel;
      sequence = cancellation.sequence;
      dtStamp = cancellation.dtStamp.toUtc();
      if (cancellation.receivedAt.isAfter(updatedAt)) {
        updatedAt = cancellation.receivedAt;
      }
    } else {
      lifecycle = role.canManage
          ? MeetingLifecycle.scheduled
          : switch (responseStatus) {
              CalendarParticipantStatus.accepted => MeetingLifecycle.accepted,
              CalendarParticipantStatus.tentative => MeetingLifecycle.tentative,
              CalendarParticipantStatus.declined => MeetingLifecycle.declined,
              _ => MeetingLifecycle.needsAction,
            };
      method = CalendarMethod.request;
      sequence = request.sequence;
      dtStamp = request.dtStamp.toUtc();
    }
    final CalendarSchedulingMessage resolvedScheduling =
        _schedulingWithMeetingState(
          scheduling: request,
          participants: participants,
          role: role,
          lifecycle: lifecycle,
        );
    return MeetingDetails(
      key: appliedRequest.key,
      organizerAddress: normalizedAddressKeyOrEmpty(request.organizer.address),
      role: role,
      lifecycle: lifecycle,
      responseStatus: responseStatus,
      latestLocalReply: latestLocalReply,
      privateAttendance: privateAttendance,
      method: method,
      sequence: sequence,
      dtStamp: dtStamp,
      updatedAt: updatedAt,
      warnings: Set<CalendarSchedulingWarning>.unmodifiable(warnings),
      participants: List<CalendarAttendee>.unmodifiable(participants),
      scheduling: resolvedScheduling,
      localAccountAddress: appliedRequest.localAccountAddress,
      messages: List<MeetingMessage>.unmodifiable(history),
      requestSource: appliedRequest,
      localReminderPreferences: localReminderPreferences?.normalized(),
    );
  }

  final MeetingKey key;
  final String organizerAddress;
  final MeetingRole role;
  final MeetingLifecycle lifecycle;
  final CalendarParticipantStatus? responseStatus;
  final CalendarMethod method;
  final int sequence;
  final DateTime dtStamp;
  final DateTime updatedAt;
  final Set<CalendarSchedulingWarning> warnings;
  final List<CalendarAttendee> participants;
  final CalendarSchedulingMessage? scheduling;
  final String localAccountAddress;
  final List<MeetingMessage> messages;
  final MeetingMessage? requestSource;
  final MeetingMessage? latestLocalReply;
  final ReminderPreferences? localReminderPreferences;
  final MeetingAttendanceChoice? privateAttendance;

  bool get responseRequested {
    final request = requestSource?.scheduling ?? scheduling;
    return request?.attendees.any(
          (attendee) =>
              sameBareAddress(attendee.address, localAccountAddress) &&
              attendee.rsvp,
        ) ==
        true;
  }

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
    CalendarCollection? collection,
  ) {
    final RecurrenceRule? recurrence = task.recurrence;
    DateTime? until = recurrence?.until;
    if (until != null &&
        recurrence?.untilIsDate == false &&
        until.isUtc &&
        _codec.schedulingTaskStart(task, collection)?.isFloating == false) {
      until = _wallTimeForTaskInstant(until, task, collection);
      if (until == null) {
        throw const FormatException('Unsupported recurrence time zone');
      }
    }
    final Map<String, TaskOccurrenceOverride> overrides =
        <String, TaskOccurrenceOverride>{};
    for (final MapEntry<String, TaskOccurrenceOverride> entry
        in task.resolvedOccurrenceOverrides.entries) {
      final DateTime? originalStart = _overrideOriginalStart(
        task: task,
        overrideKey: entry.key,
        override: entry.value,
      );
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

  DateTime? _wallTimeForTaskInstant(
    DateTime instant,
    CalendarTask task,
    CalendarCollection? collection,
  ) {
    final source = _codec.schedulingTaskStart(task, collection);
    if (source == null) return null;
    if (source.isFloating) return _utcWallClock(instant.toLocal());
    return _codec
        .schedulingWallTimeForSource(
          instant: instant,
          source: source,
          collection: collection,
        )
        ?.wallTime;
  }

  DateTime? _overrideOriginalStart({
    required CalendarTask task,
    required String overrideKey,
    required TaskOccurrenceOverride override,
  }) {
    final CalendarDateTime? recurrenceId = override.recurrenceId;
    if (recurrenceId != null) {
      return recurrenceId.value;
    }
    return task.originalStartForOccurrenceKey(overrideKey);
  }

  CalendarModel? get _localModel {
    final CalendarModel? canonical = scheduling?.model;
    if (canonical == null) {
      return null;
    }
    return _codec.toLocalSchedulingModel(canonical);
  }

  bool get hasSenderIdentityWarning =>
      warnings.contains(CalendarSchedulingWarning.senderOrganizerMismatch);

  bool get canEdit =>
      role.canManage &&
      lifecycle != MeetingLifecycle.cancelled &&
      lifecycle != MeetingLifecycle.invalid;

  bool get canSendResponse =>
      role.canRespond &&
      lifecycle != MeetingLifecycle.cancelled &&
      lifecycle != MeetingLifecycle.invalid &&
      scheduling != null;

  bool get canCancel =>
      role.canManage &&
      lifecycle != MeetingLifecycle.draft &&
      lifecycle != MeetingLifecycle.cancelled &&
      lifecycle != MeetingLifecycle.invalid &&
      scheduling?.attendees.isNotEmpty == true;

  bool isCurrentIncomingRequest(MeetingMessage message) {
    final MeetingMessage? currentRequest = requestSource;
    return currentRequest != null &&
        message.method.isRequest &&
        !message.authoredLocally &&
        message.source.deltaAccountId == currentRequest.source.deltaAccountId &&
        message.sourceMessageId == currentRequest.sourceMessageId &&
        message.attachment.id == currentRequest.attachment.id;
  }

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
    final range = _firstZonedMeetingRange(scheduling?.model);
    return range == null
        ? _presentedTask?.scheduledTime ?? _presentedDayEvent?.startDate
        : range.start?.toLocal();
  }

  DateTime? get end {
    final range = _firstZonedMeetingRange(scheduling?.model);
    return range == null
        ? _presentedTask?.effectiveEndDate ?? _presentedDayEvent?.endDate
        : range.end?.toLocal();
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

  List<CalendarConference> get conferences {
    final task = _presentedTask;
    if (task != null) {
      return task.icsMeta?.attendeeConferences ?? const [];
    }
    return _presentedDayEvent?.icsMeta?.attendeeConferences ?? const [];
  }

  String? get description {
    return _presentedTask?.description ?? _presentedDayEvent?.description;
  }

  ReminderPreferences get effectiveReminders =>
      localReminderPreferences ??
      _presentedTask?.effectiveReminders ??
      _presentedDayEvent?.effectiveReminders ??
      ReminderPreferences.defaults();

  bool hasEndedAt(
    DateTime now, {
    DisplayTimeZone zone = const DisplayTimeZone.device(),
  }) => historyBoundaryIn(zone)?.isAfter(now) == false;

  DateTime? get historyBoundary =>
      historyBoundaryIn(const DisplayTimeZone.device());

  DateTime? historyBoundaryIn(DisplayTimeZone zone, {MeetingMessage? source}) {
    final model = source == null ? scheduling?.model : source.scheduling.model;
    final CalendarTask? task = model?.tasks.values.firstOrNull;
    if (task != null && task.hasRecurrenceData) {
      final CalendarCollection? collection = model?.collection;
      final zoned = _usesZonedRecurrence(task, collection);
      final recurrenceTask = zoned
          ? task
          : _recurrenceTaskOnUtcWallClock(task, collection);
      return recurrenceTask.finiteRecurrenceEndIn(
        collection,
        projectEnd: (occurrence) => _projectTimedOccurrence(
          task: recurrenceTask,
          occurrence: occurrence,
          collection: collection,
          zoned: zoned,
        )?.end,
      );
    }
    final event = source == null
        ? _presentedDayEvent
        : source._presentedDayEvent;
    final DateTime? boundary = event?.recurrence != null
        ? event!.finiteRecurrenceEnd
        : source == null
        ? end ?? start
        : source.end ?? source.start;
    if (boundary == null || !(source?.isAllDay ?? isAllDay)) {
      return boundary;
    }
    return zone.dayStart(boundary, daysLater: 1);
  }

  MeetingOccurrence? nextOccurrenceAtOrAfter(DateTime instant) =>
      _nextOccurrence(instant, includeOngoing: true);

  MeetingOccurrence? nextOccurrenceStartingAtOrAfter(DateTime instant) =>
      _nextOccurrence(instant, includeOngoing: false);

  MeetingOccurrence? _projectTimedOccurrence({
    required CalendarTask task,
    required CalendarTask occurrence,
    required CalendarCollection? collection,
    required bool zoned,
  }) {
    final occurrenceKey = occurrence.occurrenceKey;
    final schedulingOverride = occurrenceKey == null
        ? null
        : task.resolvedSchedulingOverrideForOccurrenceKey(
            occurrenceKey,
            collection: collection,
          );
    final occurrenceOverride = schedulingOverride?.value;
    final startProperty = schedulingOverride?.startProperty;
    final sourceTask = startProperty == null
        ? occurrence
        : occurrence.copyWith(
            icsMeta: (occurrence.icsMeta ?? const CalendarIcsMeta()).copyWith(
              rawProperties: [
                startProperty,
                for (final property in schedulingOverride!.spanProperties)
                  if (property.name != 'DTSTART') property,
              ],
            ),
          );
    final sourceStart = _codec.schedulingTaskStart(sourceTask, collection);
    if (sourceStart == null) return null;
    final start = sourceStart.isFloating
        ? sourceStart.copyWith(value: _localWallClock(sourceStart.value))
        : sourceStart;
    final resolvedStart = zoned
        ? occurrence.scheduledTime
        : _codec.resolveSchedulingDateTime(start, collection);
    if (resolvedStart == null) return null;
    final sourceEnd = zoned
        ? null
        : _codec.schedulingTaskEnd(sourceTask, collection);
    final resolvedEnd = zoned
        ? occurrence.effectiveEndDate
        : _codec.resolveSchedulingTaskEnd(
            task: task,
            start: start,
            resolvedStart: resolvedStart,
            collection: collection,
            end: sourceEnd?.isFloating == true
                ? sourceEnd!.copyWith(value: _localWallClock(sourceEnd.value))
                : sourceEnd,
            occurrenceOverride: occurrenceOverride,
            occurrenceSpanProperties: schedulingOverride?.spanProperties,
            isOccurrence: occurrence.hasDerivedInstance,
          );
    if (sourceEnd != null && resolvedEnd == null) return null;
    return MeetingOccurrence(
      details: this,
      id: '${key.value}:${occurrence.id}',
      recurrenceKey: occurrenceKey,
      title: occurrence.title,
      start: resolvedStart.toLocal(),
      end: (resolvedEnd ?? resolvedStart).toLocal(),
      isFloating: sourceStart.isFloating,
      description: occurrence.description,
      location: occurrence.location,
      url: occurrence.icsMeta?.url,
      reminders: effectiveReminders,
      isAllDay: false,
    );
  }

  MeetingOccurrence? _nextOccurrence(
    DateTime instant, {
    required bool includeOngoing,
  }) {
    if (!lifecycle.appearsOnCalendar) {
      return null;
    }
    final CalendarModel? canonicalModel = scheduling?.model;
    final CalendarTask? storedTask = canonicalModel?.tasks.values.firstOrNull;
    if (storedTask != null) {
      final collection = canonicalModel?.collection;
      final zoned = _usesZonedRecurrence(storedTask, collection);
      final task = zoned
          ? storedTask
          : _recurrenceTaskOnUtcWallClock(storedTask, collection);
      final wallInstant = zoned
          ? instant
          : _wallTimeForTaskInstant(instant, task, collection);
      if (wallInstant == null) return null;
      CalendarTask? occurrence = includeOngoing
          ? task.nextOccurrenceAtOrAfter(
              wallInstant,
              collection: canonicalModel?.collection,
            )
          : task.nextOccurrenceStartingAtOrAfter(
              wallInstant,
              collection: canonicalModel?.collection,
            );
      while (occurrence != null) {
        final projected = _projectTimedOccurrence(
          task: task,
          occurrence: occurrence,
          collection: collection,
          zoned: zoned,
        );
        if (projected == null) return null;
        if (includeOngoing
            ? projected.end.isAfter(instant) ||
                  (projected.start == projected.end &&
                      !projected.start.isBefore(instant))
            : !projected.start.isBefore(instant)) {
          return projected;
        }
        final wallStart = occurrence.scheduledTime;
        if (wallStart == null) return null;
        occurrence = task.nextOccurrenceStartingAtOrAfter(
          wallStart.add(const Duration(microseconds: 1)),
          collection: canonicalModel?.collection,
        );
      }
      return null;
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
        ? calendarDay.addCalendarDays(1)
        : calendarDay;
    final DayEvent? occurrence = includeOngoing
        ? dayEvent.nextOccurrenceAtOrAfter(day)
        : dayEvent.nextOccurrenceStartingAtOrAfter(day);
    if (occurrence == null) {
      return null;
    }
    return MeetingOccurrence(
      details: this,
      id: '${key.value}:${occurrence.id}',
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
    if (!lifecycle.appearsOnCalendar) {
      return;
    }
    final CalendarModel? canonicalModel = scheduling?.model;
    final CalendarTask? storedTask = canonicalModel?.tasks.values.firstOrNull;
    if (storedTask != null) {
      final collection = canonicalModel?.collection;
      final zoned = _usesZonedRecurrence(storedTask, collection);
      final canonicalTask = zoned
          ? storedTask
          : _recurrenceTaskOnUtcWallClock(storedTask, collection);
      final wallRangeStart = zoned
          ? rangeStart
          : _wallTimeForTaskInstant(rangeStart, canonicalTask, collection);
      final wallRangeEnd = zoned
          ? rangeEnd
          : _wallTimeForTaskInstant(rangeEnd, canonicalTask, collection);
      if (wallRangeStart == null || wallRangeEnd == null) return;
      final Duration rollback =
          rangeEnd.difference(rangeStart) -
          wallRangeEnd.difference(wallRangeStart);
      final Duration expansion = rollback.isNegative ? Duration.zero : rollback;
      final Iterable<CalendarTask> occurrences = canonicalTask.hasRecurrenceData
          ? canonicalTask.occurrencesIntersecting(
              wallRangeStart.subtract(expansion),
              wallRangeEnd.add(expansion),
              collection: canonicalModel?.collection,
            )
          : <CalendarTask>[canonicalTask];
      for (final CalendarTask occurrence in occurrences) {
        final projected = _projectTimedOccurrence(
          task: canonicalTask,
          occurrence: occurrence,
          collection: collection,
          zoned: zoned,
        );
        if (projected == null) continue;
        final DateTime occurrenceStart = projected.start;
        final DateTime occurrenceEnd = projected.end;
        final bool intersects = occurrenceStart.isAtSameMomentAs(occurrenceEnd)
            ? !occurrenceStart.isBefore(rangeStart) &&
                  occurrenceStart.isBefore(rangeEnd)
            : occurrenceStart.isBefore(rangeEnd) &&
                  occurrenceEnd.isAfter(rangeStart);
        if (!intersects) {
          continue;
        }
        yield projected;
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
        id: '${key.value}:${occurrence.id}',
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

DateTime _requiredMessageTimestamp(Message message) {
  final DateTime? timestamp = message.timestamp;
  if (timestamp == null) {
    throw ArgumentError.value(
      message.stanzaID,
      'source',
      'Timestamp is required.',
    );
  }
  return timestamp.toUtc();
}

String _requiredStoredMessageId(Message message) {
  final String id = message.stanzaID.trim();
  if (id.isEmpty) {
    throw ArgumentError.value(
      message.stanzaID,
      'source',
      'Stored stanza ID is required.',
    );
  }
  return id;
}

Set<CalendarSchedulingWarning> _meetingMessageWarnings({
  required Message source,
  required CalendarSchedulingMimePart calendarPart,
  required CalendarSchedulingMessage scheduling,
  required String localAccountAddress,
  required CalendarIcsCodec codec,
}) {
  final Set<CalendarSchedulingWarning> warnings = <CalendarSchedulingWarning>{};
  final String? charset = calendarPart.charset?.trim().toLowerCase();
  if (charset != null &&
      charset.isNotEmpty &&
      charset != 'utf-8' &&
      charset != 'utf8' &&
      charset != 'us-ascii') {
    warnings.add(CalendarSchedulingWarning.unsupportedCharset);
  }
  final String? rawMimeMethod = calendarPart.rawMimeMethod?.trim();
  if (rawMimeMethod == null || rawMimeMethod.isEmpty) {
    warnings.add(CalendarSchedulingWarning.missingMimeMethod);
  } else if (calendarPart.mimeMethod != scheduling.method) {
    warnings.add(CalendarSchedulingWarning.mimeMethodMismatch);
  }
  final bool senderMatches;
  if (scheduling.method.isReply) {
    final CalendarAttendee? attendee = scheduling.attendees.singleOrNull;
    senderMatches =
        attendee != null && sameBareAddress(source.senderJid, attendee.address);
  } else {
    final organizer = scheduling.organizer;
    senderMatches =
        sameBareAddress(source.senderJid, organizer.address) ||
        organizer.sentBy != null &&
            sameBareAddress(source.senderJid, organizer.sentBy);
  }
  if (!senderMatches) {
    warnings.add(CalendarSchedulingWarning.senderOrganizerMismatch);
  }
  if (scheduling.isRequest &&
      !codec.schedulingTimeZoneIsResolvable(scheduling.model)) {
    warnings.add(CalendarSchedulingWarning.unsupportedTimeZone);
  }
  final bool localIsOrganizer = sameBareAddress(
    scheduling.organizer.address,
    localAccountAddress,
  );
  final bool localIsAttendee = scheduling.attendees.any(
    (attendee) => sameBareAddress(attendee.address, localAccountAddress),
  );
  if (scheduling.isRequest && !localIsOrganizer && !localIsAttendee) {
    warnings.add(CalendarSchedulingWarning.localAccountNotAttendee);
  }
  return Set<CalendarSchedulingWarning>.unmodifiable(warnings);
}

int _compareMeetingMessageSources(MeetingMessage first, MeetingMessage second) {
  final int timestamp = first.receivedAt.compareTo(second.receivedAt);
  if (timestamp != 0) {
    return timestamp;
  }
  final int messageId = first.sourceMessageId.compareTo(second.sourceMessageId);
  if (messageId != 0) {
    return messageId;
  }
  final int attachmentOrder = first.attachmentSortOrder.compareTo(
    second.attachmentSortOrder,
  );
  if (attachmentOrder != 0) {
    return attachmentOrder;
  }
  return first.attachment.id.compareTo(second.attachment.id);
}

int _compareMeetingProtocolOrder(MeetingMessage first, MeetingMessage second) {
  final int sequence = first.sequence.compareTo(second.sequence);
  if (sequence != 0) {
    return sequence;
  }
  final int stamp = first.dtStamp.compareTo(second.dtStamp);
  return stamp != 0 ? stamp : _compareMeetingMessageSources(first, second);
}

bool _meetingProtocolOrderAtLeast(
  MeetingMessage candidate,
  MeetingMessage baseline,
) =>
    candidate.sequence > baseline.sequence ||
    candidate.sequence == baseline.sequence &&
        !candidate.dtStamp.isBefore(baseline.dtStamp);

CalendarSchedulingMessage _schedulingWithMeetingState({
  required CalendarSchedulingMessage scheduling,
  required List<CalendarAttendee> participants,
  required MeetingRole role,
  required MeetingLifecycle lifecycle,
}) {
  final CalendarMeeting meeting = CalendarMeeting(
    role: role,
    lifecycle: lifecycle,
  );
  final CalendarModel? storedModel = scheduling.model;
  CalendarModel? model = storedModel;
  if (storedModel != null && storedModel.tasks.isNotEmpty) {
    final Map<String, CalendarTask> tasks = <String, CalendarTask>{
      for (final MapEntry<String, CalendarTask> entry
          in storedModel.tasks.entries)
        entry.key: entry.value.copyWith(
          icsMeta: (entry.value.icsMeta ?? const CalendarIcsMeta()).copyWith(
            attendees: participants,
          ),
          meeting: meeting,
        ),
    };
    final CalendarModel updated = storedModel.copyWith(tasks: tasks);
    model = updated.copyWith(checksum: updated.calculateChecksum());
  } else if (storedModel != null && storedModel.dayEvents.isNotEmpty) {
    final Map<String, DayEvent> events = <String, DayEvent>{
      for (final MapEntry<String, DayEvent> entry
          in storedModel.dayEvents.entries)
        entry.key: entry.value.copyWith(
          icsMeta: (entry.value.icsMeta ?? const CalendarIcsMeta()).copyWith(
            attendees: participants,
          ),
          meeting: meeting,
        ),
    };
    final CalendarModel updated = storedModel.copyWith(dayEvents: events);
    model = updated.copyWith(checksum: updated.calculateChecksum());
  }
  return _copyScheduling(scheduling, attendees: participants, model: model);
}

CalendarSchedulingMessage _copyScheduling(
  CalendarSchedulingMessage scheduling, {
  List<CalendarAttendee>? attendees,
  CalendarModel? model,
}) => CalendarSchedulingMessage(
  method: scheduling.method,
  uid: scheduling.uid,
  sequence: scheduling.sequence,
  dtStamp: scheduling.dtStamp,
  organizer: scheduling.organizer,
  attendees: attendees ?? scheduling.attendees,
  rawIcs: scheduling.rawIcs,
  cancellationScope: scheduling.cancellationScope,
  model: model ?? scheduling.model,
  recurrenceId: scheduling.recurrenceId,
  recurrenceRange: scheduling.recurrenceRange,
);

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
      final ReminderPreferences preferences = meeting.effectiveReminders
          .forAnchors(scheduledTime: meeting.start, deadline: null);
      final int limit = preferences.maxRecurringInstances;
      if (limit == 0) {
        continue;
      }
      var cursor = now.subtract(preferences.maxOffset);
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
              ).addCalendarDays(1)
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
    this.isFloating = false,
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
  final bool isFloating;
  final String? recurrenceKey;
  final String? description;
  final String? location;
  final String? url;
  final ReminderPreferences? reminders;

  CalendarMeeting get calendarMeeting => CalendarMeeting(
    role: details.role,
    lifecycle: details.lifecycle,
    occurrenceKey: recurrenceKey,
    isFloating: isFloating,
  );

  CalendarTask get calendarTask {
    return CalendarTask(
      id: 'meeting-grid-$id',
      title: title,
      description: description,
      scheduledTime: start,
      duration: end.difference(start),
      createdAt: details.updatedAt,
      modifiedAt: details.updatedAt,
      location: location,
      endDate: end,
      reminders: reminders,
      meeting: calendarMeeting,
    );
  }

  MeetingOccurrence inDisplayTimeZone(DisplayTimeZone zone) {
    if (zone.followsDevice || isAllDay || isFloating) return this;
    return MeetingOccurrence(
      details: details,
      id: id,
      title: title,
      start: zone.display(start),
      end: zone.display(end),
      isAllDay: isAllDay,
      recurrenceKey: recurrenceKey,
      description: description,
      location: location,
      url: url,
      reminders: reminders,
    );
  }

  bool occursOn(
    DateTime date, {
    DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
  }) {
    final DateTime dayStart = DateTime(date.year, date.month, date.day);
    if (isAllDay) {
      final DateTime firstDay = DateTime(start.year, start.month, start.day);
      final DateTime lastDay = DateTime(end.year, end.month, end.day);
      return !dayStart.isBefore(firstDay) && !dayStart.isAfter(lastDay);
    }
    final zone = isFloating ? const DisplayTimeZone.device() : displayTimeZone;
    final startOfDay = zone.wallTime(dayStart);
    final dayEnd = zone.wallTime(dayStart.addCalendarDays(1));
    if (end.isAtSameMomentAs(start)) {
      return !start.isBefore(startOfDay) && start.isBefore(dayEnd);
    }
    return start.isBefore(dayEnd) && end.isAfter(startOfDay);
  }
}
