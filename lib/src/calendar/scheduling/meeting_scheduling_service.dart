// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/async_queue.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

part 'meeting_scheduling_delivery.dart';

sealed class MeetingSchedulingException implements Exception {
  const MeetingSchedulingException();

  @override
  String toString() => runtimeType.toString();
}

final class MeetingSchedulingNotFoundException
    extends MeetingSchedulingException {
  const MeetingSchedulingNotFoundException();
}

final class MeetingSchedulingInvalidRecipientsException
    extends MeetingSchedulingException {
  const MeetingSchedulingInvalidRecipientsException();
}

final class MeetingSchedulingInvalidResponseException
    extends MeetingSchedulingException {
  const MeetingSchedulingInvalidResponseException();
}

final class MeetingSchedulingInvalidModelException
    extends MeetingSchedulingException {
  const MeetingSchedulingInvalidModelException();
}

final class MeetingSchedulingSendException extends MeetingSchedulingException {
  const MeetingSchedulingSendException();
}

final class MeetingSchedulingService {
  MeetingSchedulingService({
    required Future<XmppDatabase> Function() databaseBuilder,
    required EmailService emailService,
    CalendarIcsCodec codec = const CalendarIcsCodec(),
    DateTime Function()? now,
    Future<Directory> Function(String operationId)? tempDirectoryBuilder,
    Logger? logger,
  }) : _databaseBuilder = databaseBuilder,
       _emailService = emailService,
       _codec = codec,
       _now = now ?? DateTime.timestamp,
       _tempDirectoryBuilder =
           tempDirectoryBuilder ??
           ((operationId) => appOwnedTemporaryDirectory(
             'meeting_requests',
             childDirectoryName: operationId,
           )),
       _log = logger ?? Logger('MeetingSchedulingService');

  static const int historicalMessageBatchSize = 250;

  final Future<XmppDatabase> Function() _databaseBuilder;
  final EmailService _emailService;
  final CalendarIcsCodec _codec;
  final DateTime Function() _now;
  final Future<Directory> Function(String operationId) _tempDirectoryBuilder;
  final Logger _log;
  final EmailAsyncQueue _ingestQueue = EmailAsyncQueue();
  Object? _calendarSchedulingHandlerRegistration;

  int? get activeDeltaAccountId => _emailService.activeDeltaAccountId;

  Stream<List<MeetingInvitationData>> watchInvitationInbox() {
    return _databaseBuilder()
        .asStream()
        .asyncExpand((database) => database.watchMeetingInboxDetails())
        .map((records) => records.map(_invitationData).toList(growable: false));
  }

  Stream<Map<String, List<MeetingInvitationData>>> watchInvitationSources() {
    return _databaseBuilder()
        .asStream()
        .asyncExpand((database) => database.watchMeetingSourceDetails())
        .map(
          (records) => <String, List<MeetingInvitationData>>{
            for (final entry in records.entries)
              entry.key: entry.value
                  .map(_invitationData)
                  .toList(growable: false),
          },
        );
  }

  Stream<List<MeetingInvitationData>> watchPendingCalendarMutations() async* {
    final database = await _databaseBuilder();
    yield* database.watchPendingMeetingCalendarMutations().map(
      (records) => records.map(_invitationData).toList(growable: false),
    );
  }

  Future<void> start({
    int historicalBatchSize = historicalMessageBatchSize,
  }) async {
    _calendarSchedulingHandlerRegistration ??= _emailService
        .registerCalendarSchedulingMessageHandler(ingestMessage);
    final database = await _databaseBuilder();
    if (historicalBatchSize <= 0) {
      throw ArgumentError.value(
        historicalBatchSize,
        'historicalBatchSize',
        'must be positive',
      );
    }
    var offset = 0;
    while (true) {
      final messages = await database.getEmailMessagesForMeetingScan(
        limit: historicalBatchSize,
        offset: offset,
      );
      for (final message in messages) {
        final parts = await _emailService.getMessageCalendarParts(message);
        if (parts.isEmpty) {
          continue;
        }
        final senderAddress = await _emailService.getMessageSenderAddress(
          message,
        );
        final scannedMessage = senderAddress == null
            ? message
            : message.copyWith(senderJid: senderAddress);
        final localAddress = _localAddress(scannedMessage.deltaAccountId);
        if (localAddress == null) {
          continue;
        }
        await ingestMessage(scannedMessage, parts);
      }
      if (messages.length < historicalBatchSize) {
        break;
      }
      offset += messages.length;
    }
  }

  Future<void> close() async {
    final registration = _calendarSchedulingHandlerRegistration;
    if (registration != null) {
      _emailService.unregisterCalendarSchedulingMessageHandler(registration);
      _calendarSchedulingHandlerRegistration = null;
    }
    await _ingestQueue.pending;
  }

  Future<void> ingestMessage(
    Message message,
    List<CalendarSchedulingMimePart> calendarParts,
  ) {
    return _ingestQueue.run(() async {
      final localAddress = _localAddress(message.deltaAccountId);
      if (localAddress == null) {
        return;
      }
      for (final part in calendarParts) {
        if (sameBareAddress(message.senderJid, localAddress)) {
          await _ingestOutboundPart(message: message, part: part);
        } else {
          await _ingestPart(
            message: message,
            part: part,
            localAddress: localAddress,
          );
        }
      }
    });
  }

  Future<void> _ingestOutboundPart({
    required Message message,
    required CalendarSchedulingMimePart part,
  }) async {
    final deltaMsgId = message.deltaMsgId;
    if (deltaMsgId == null || deltaMsgId <= 0) {
      return;
    }
    CalendarSchedulingMessage scheduling;
    try {
      scheduling = _codec.decodeScheduling(part.body);
    } on FormatException {
      return;
    }
    final operationId = scheduling.operationId;
    if (operationId == null || operationId.isEmpty) {
      return;
    }
    final key = MeetingKey.create(
      deltaAccountId: message.deltaAccountId,
      uid: scheduling.uid,
      recurrenceId: _recurrenceKey(scheduling.recurrenceId),
    );
    final database = await _databaseBuilder();
    final meeting = await database.getMeeting(key.value);
    if (meeting == null) {
      return;
    }
    final deliveries = await database.getMeetingDeliveries(key.value);
    if (meeting.operationId != operationId &&
        !deliveries.any(
          (delivery) =>
              delivery.operationId == operationId &&
              delivery.method == scheduling.method &&
              delivery.sequence == scheduling.sequence,
        )) {
      return;
    }
    final contentHash = sha256.convert(utf8.encode(part.body)).toString();
    final sourceKey = sha256
        .convert(
          utf8.encode(
            <Object>[
              message.deltaAccountId,
              deltaMsgId,
              part.partIndex,
              contentHash,
            ].join('\u001f'),
          ),
        )
        .toString();
    if (await database.getMeetingRevision(sourceKey) != null) {
      return;
    }
    await database.upsertMeetingRevision(
      MeetingRevisionRecord(
        sourceKey: sourceKey,
        meetingKey: meeting.key.value,
        contentHash: contentHash,
        method: scheduling.method,
        sequence: scheduling.sequence,
        dtStamp: scheduling.dtStamp.toUtc(),
        disposition: MeetingRevisionDisposition.applied,
        receivedAt: _now().toUtc(),
        deltaAccountId: message.deltaAccountId,
        deltaMsgId: deltaMsgId,
        partIndex: part.partIndex,
        sourceStanzaId: message.stanzaID,
      ),
    );
  }

  Future<MeetingRecord> saveDraft({
    required int deltaAccountId,
    required CalendarModel model,
    required List<EmailRecipientIntent> visibleRecipients,
    String? existingMeetingKey,
    CalendarDateTime? recurrenceId,
    RecurrenceRange? recurrenceRange,
  }) async {
    _validateMeetingModel(model);
    _validatedRecipients(visibleRecipients);
    final organizerAddress = _requiredLocalAddress(deltaAccountId);
    final database = await _databaseBuilder();
    final scheduledItemId = _scheduledItemId(model)!;
    final existing = existingMeetingKey == null
        ? await database.getPendingOrganizerMeetingForScheduledItem(
            deltaAccountId: deltaAccountId,
            scheduledItemId: scheduledItemId,
          )
        : await database.getMeeting(existingMeetingKey);
    if (existingMeetingKey != null && existing == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    if (existing != null && !existing.role.canManage) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    if (existing != null && existing.key.deltaAccountId != deltaAccountId) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    if (existing?.scheduledItemId != null &&
        existing!.scheduledItemId != scheduledItemId) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final uid = existing?.key.uid ?? const Uuid().v4();
    final resolvedRecurrenceId =
        recurrenceId ??
        (existing == null
            ? null
            : _decodeStoredRequest(existing)?.recurrenceId);
    final recurrenceKey = _recurrenceKey(resolvedRecurrenceId);
    final key = MeetingKey.create(
      deltaAccountId: deltaAccountId,
      uid: uid,
      recurrenceId: recurrenceKey,
    );
    final attendees = _attendeesFromVisibleRecipients(visibleRecipients);
    final now = _now().toUtc();
    final sequence = existing?.sequence ?? 0;
    final canonicalIcs = _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: uid,
      sequence: sequence,
      dtStamp: now,
      organizer: CalendarOrganizer(address: organizerAddress),
      attendees: attendees,
      model: model,
      recurrenceId: resolvedRecurrenceId,
      recurrenceRange: recurrenceRange,
    );
    if (existing?.operationId != null) {
      final candidate = _codec.decodeScheduling(canonicalIcs);
      if (existing!.method == CalendarMethod.request &&
          _materialFingerprint(_decodeStoredRequest(existing)) ==
              _materialFingerprint(candidate)) {
        return existing;
      }
      throw const MeetingSchedulingSendException();
    }
    final meeting = MeetingRecord(
      key: key,
      organizerAddress: organizerAddress,
      role: MeetingRole.organizer,
      lifecycle: existing?.lifecycle ?? MeetingLifecycle.draft,
      responseStatus:
          existing?.responseStatus ?? CalendarParticipantStatus.accepted,
      method: CalendarMethod.request,
      sequence: sequence,
      dtStamp: now,
      canonicalIcs: canonicalIcs,
      calendarAction: existing?.calendarAction ?? MeetingCalendarAction.none,
      projectionRevision: existing?.projectionRevision ?? 0,
      appliedProjectionRevision: existing?.appliedProjectionRevision ?? 0,
      scheduledItemId: existing?.scheduledItemId ?? scheduledItemId,
      sourceStanzaId: existing?.sourceStanzaId,
      sourceDeltaMsgId: existing?.sourceDeltaMsgId,
      sourceChatJid: existing?.sourceChatJid,
      operationIcs: existing?.operationIcs,
      warnings: existing?.warnings ?? const <CalendarSchedulingWarning>{},
      updatedAt: now,
    );
    await database.upsertMeeting(meeting);
    await database.replaceMeetingParticipants(
      key.value,
      _participantRecords(key.value, attendees),
    );
    return meeting;
  }

  Future<FanOutSendReport> sendRequest({
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    final database = await _databaseBuilder();
    final meeting = await database.getMeeting(meetingKey);
    if (meeting == null || !meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    _validatedRecipients(visibleRecipients);
    final organizerAddress = _requiredLocalAddress(meeting.key.deltaAccountId);
    if (!sameBareAddress(organizerAddress, meeting.organizerAddress)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final stored = _decodeStoredRequest(meeting);
    if (stored?.model == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final retryRecipients = await _retryRecipients(
      database: database,
      meeting: meeting,
      method: CalendarMethod.request,
      visibleRecipients: visibleRecipients,
    );
    final sequence = retryRecipients != null
        ? meeting.sequence
        : meeting.lifecycle == MeetingLifecycle.draft
        ? meeting.sequence
        : meeting.sequence + 1;
    final operationId = retryRecipients != null
        ? meeting.operationId!
        : const Uuid().v4();
    final now = retryRecipients != null ? meeting.dtStamp : _now().toUtc();
    final attendees = _attendeesFromVisibleRecipients(visibleRecipients);
    final ics = retryRecipients != null
        ? meeting.operationIcs ?? meeting.canonicalIcs
        : _codec.encodeScheduling(
            method: CalendarMethod.request,
            uid: meeting.key.uid,
            sequence: sequence,
            dtStamp: now,
            organizer: CalendarOrganizer(address: organizerAddress),
            attendees: attendees,
            model: stored!.model,
            recurrenceId: stored.recurrenceId,
            recurrenceRange: stored.recurrenceRange,
            operationId: operationId,
          );
    await database.replaceMeetingParticipants(
      meeting.key.value,
      _participantRecords(meeting.key.value, attendees),
    );
    final pendingMeeting = MeetingRecord(
      key: meeting.key,
      organizerAddress: organizerAddress,
      role: MeetingRole.organizer,
      lifecycle: meeting.lifecycle,
      responseStatus: meeting.responseStatus,
      method: CalendarMethod.request,
      sequence: sequence,
      dtStamp: now,
      canonicalIcs: ics,
      calendarAction: meeting.calendarAction,
      projectionRevision: meeting.projectionRevision,
      appliedProjectionRevision: meeting.appliedProjectionRevision,
      scheduledItemId: meeting.scheduledItemId,
      sourceStanzaId: meeting.sourceStanzaId,
      sourceDeltaMsgId: meeting.sourceDeltaMsgId,
      sourceChatJid: meeting.sourceChatJid,
      operationId: operationId,
      operationIcs: ics,
      warnings: meeting.warnings,
      updatedAt: now,
    );
    await database.upsertMeeting(pendingMeeting);
    final recipientsToSend = retryRecipients ?? visibleRecipients;
    final report = recipientsToSend.isEmpty
        ? FanOutSendReport(shareId: operationId, statuses: const [])
        : await _sendSchedulingMessage(
            meeting: pendingMeeting,
            method: CalendarMethod.request,
            sequence: sequence,
            operationId: operationId,
            ics: ics,
            visibleRecipients: recipientsToSend,
            subject: subject,
            body: body,
            htmlBody: htmlBody,
          );
    if (!report.hasFailures) {
      await database.upsertMeeting(
        MeetingRecord(
          key: meeting.key,
          organizerAddress: organizerAddress,
          role: MeetingRole.organizer,
          lifecycle: MeetingLifecycle.accepted,
          responseStatus: CalendarParticipantStatus.accepted,
          method: CalendarMethod.request,
          sequence: sequence,
          dtStamp: now,
          canonicalIcs: ics,
          calendarAction: MeetingCalendarAction.upsert,
          projectionRevision: meeting.projectionRevision + 1,
          appliedProjectionRevision: meeting.appliedProjectionRevision,
          scheduledItemId: meeting.scheduledItemId,
          operationId: null,
          updatedAt: now,
        ),
      );
    }
    return report;
  }

  Future<FanOutSendReport> respond({
    required String meetingKey,
    required CalendarParticipantStatus status,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    if (!status.isAccepted && !status.isTentative && !status.isDeclined) {
      throw const MeetingSchedulingInvalidResponseException();
    }
    final database = await _databaseBuilder();
    final meeting = await database.getMeeting(meetingKey);
    if (meeting == null || !meeting.role.canRespond) {
      throw const MeetingSchedulingNotFoundException();
    }
    final recipients = _validatedRecipients(visibleRecipients);
    if (recipients.length != 1 ||
        !sameBareAddress(recipients.single, meeting.organizerAddress)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final localAddress = _requiredLocalAddress(meeting.key.deltaAccountId);
    final participants = await database.getMeetingParticipants(meetingKey);
    if (!participants.any(
      (participant) => sameBareAddress(participant.address, localAddress),
    )) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final stored = _decodeStoredRequest(meeting);
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    var retryRecipients = await _retryRecipients(
      database: database,
      meeting: meeting,
      method: CalendarMethod.reply,
      visibleRecipients: visibleRecipients,
    );
    if (retryRecipients != null) {
      CalendarSchedulingMessage? pendingReply;
      try {
        final operationIcs = meeting.operationIcs;
        pendingReply = operationIcs == null
            ? null
            : _codec.decodeScheduling(operationIcs);
      } on FormatException {
        pendingReply = null;
      }
      if (pendingReply == null ||
          !pendingReply.isReply ||
          pendingReply.attendees.length != 1 ||
          pendingReply.attendees.single.status != status) {
        retryRecipients = null;
      }
    }
    final operationId = retryRecipients != null
        ? meeting.operationId!
        : const Uuid().v4();
    final now = retryRecipients != null ? meeting.dtStamp : _now().toUtc();
    final replyAttendee = CalendarAttendee(
      address: localAddress,
      role: CalendarParticipantRole.requiredParticipant,
      status: status,
      rsvp: false,
    );
    final ics = retryRecipients != null
        ? meeting.operationIcs ??
              (throw const MeetingSchedulingNotFoundException())
        : _codec.encodeScheduling(
            method: CalendarMethod.reply,
            uid: meeting.key.uid,
            sequence: meeting.sequence,
            dtStamp: now,
            organizer: CalendarOrganizer(address: meeting.organizerAddress),
            attendees: <CalendarAttendee>[replyAttendee],
            recurrenceId: stored.recurrenceId,
            recurrenceRange: stored.recurrenceRange,
            operationId: operationId,
          );
    final pendingMeeting = MeetingRecord(
      key: meeting.key,
      organizerAddress: meeting.organizerAddress,
      role: meeting.role,
      lifecycle: meeting.lifecycle,
      responseStatus: meeting.responseStatus,
      method: CalendarMethod.reply,
      sequence: meeting.sequence,
      dtStamp: now,
      canonicalIcs: meeting.canonicalIcs,
      calendarAction: meeting.calendarAction,
      projectionRevision: meeting.projectionRevision,
      appliedProjectionRevision: meeting.appliedProjectionRevision,
      scheduledItemId: meeting.scheduledItemId,
      sourceStanzaId: meeting.sourceStanzaId,
      sourceDeltaMsgId: meeting.sourceDeltaMsgId,
      sourceChatJid: meeting.sourceChatJid,
      operationId: operationId,
      operationIcs: ics,
      warnings: meeting.warnings,
      updatedAt: now,
    );
    await database.upsertMeeting(pendingMeeting);
    final recipientsToSend = retryRecipients ?? visibleRecipients;
    final report = recipientsToSend.isEmpty
        ? FanOutSendReport(shareId: operationId, statuses: const [])
        : await _sendSchedulingMessage(
            meeting: pendingMeeting,
            method: CalendarMethod.reply,
            sequence: meeting.sequence,
            operationId: operationId,
            ics: ics,
            visibleRecipients: recipientsToSend,
            subject: subject,
            body: body,
            htmlBody: htmlBody,
            quotedStanzaId: meeting.sourceStanzaId,
            quotedDeltaMsgId: meeting.sourceDeltaMsgId,
          );
    if (!report.hasFailures) {
      final lifecycle = switch (status) {
        CalendarParticipantStatus.accepted => MeetingLifecycle.accepted,
        CalendarParticipantStatus.tentative => MeetingLifecycle.tentative,
        CalendarParticipantStatus.declined => MeetingLifecycle.declined,
        _ => throw const MeetingSchedulingInvalidResponseException(),
      };
      final calendarAction = switch (status) {
        CalendarParticipantStatus.accepted ||
        CalendarParticipantStatus.tentative => MeetingCalendarAction.upsert,
        CalendarParticipantStatus.declined when meeting.lifecycle.isScheduled =>
          MeetingCalendarAction.remove,
        _ => MeetingCalendarAction.none,
      };
      final projectionRevision = calendarAction.mutatesCalendar
          ? meeting.projectionRevision + 1
          : meeting.projectionRevision;
      await database.upsertMeeting(
        MeetingRecord(
          key: meeting.key,
          organizerAddress: meeting.organizerAddress,
          role: meeting.role,
          lifecycle: lifecycle,
          responseStatus: status,
          method: stored.method,
          sequence: meeting.sequence,
          dtStamp: stored.dtStamp,
          canonicalIcs: meeting.canonicalIcs,
          calendarAction: calendarAction,
          projectionRevision: projectionRevision,
          appliedProjectionRevision: meeting.appliedProjectionRevision,
          scheduledItemId: meeting.scheduledItemId,
          sourceStanzaId: meeting.sourceStanzaId,
          sourceDeltaMsgId: meeting.sourceDeltaMsgId,
          sourceChatJid: meeting.sourceChatJid,
          operationId: null,
          warnings: meeting.warnings,
          updatedAt: now,
        ),
      );
      await database.replaceMeetingParticipants(
        meeting.key.value,
        participants
            .map(
              (participant) =>
                  sameBareAddress(participant.address, localAddress)
                  ? MeetingParticipantRecord(
                      meetingKey: participant.meetingKey,
                      address: participant.address,
                      role: participant.role,
                      status: status,
                      rsvp: false,
                      lastReplySequence: meeting.sequence,
                      lastReplyDtStamp: now,
                    )
                  : participant,
            )
            .toList(growable: false),
      );
    }
    return report;
  }

  Future<FanOutSendReport> cancel({
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    final database = await _databaseBuilder();
    final meeting = await database.getMeeting(meetingKey);
    if (meeting == null || !meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    _validatedRecipients(visibleRecipients);
    final organizerAddress = _requiredLocalAddress(meeting.key.deltaAccountId);
    if (!sameBareAddress(organizerAddress, meeting.organizerAddress)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final stored = _decodeStoredRequest(meeting);
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final retryRecipients = await _retryRecipients(
      database: database,
      meeting: meeting,
      method: CalendarMethod.cancel,
      visibleRecipients: visibleRecipients,
    );
    final sequence = retryRecipients != null
        ? meeting.sequence
        : meeting.sequence + 1;
    final operationId = retryRecipients != null
        ? meeting.operationId!
        : const Uuid().v4();
    final now = retryRecipients != null ? meeting.dtStamp : _now().toUtc();
    final attendees = retryRecipients == null
        ? _attendeesFromVisibleRecipients(visibleRecipients)
        : null;
    final ics = retryRecipients != null
        ? meeting.operationIcs ??
              (throw const MeetingSchedulingNotFoundException())
        : _codec.encodeScheduling(
            method: CalendarMethod.cancel,
            uid: meeting.key.uid,
            sequence: sequence,
            dtStamp: now,
            organizer: CalendarOrganizer(address: organizerAddress),
            attendees: attendees!,
            recurrenceId: stored.recurrenceId,
            recurrenceRange: stored.recurrenceRange,
            operationId: operationId,
          );
    if (retryRecipients == null) {
      await database.replaceMeetingParticipants(
        meeting.key.value,
        _participantRecords(meeting.key.value, attendees!),
      );
    }
    final pendingMeeting = MeetingRecord(
      key: meeting.key,
      organizerAddress: meeting.organizerAddress,
      role: meeting.role,
      lifecycle: meeting.lifecycle,
      responseStatus: meeting.responseStatus,
      method: CalendarMethod.cancel,
      sequence: sequence,
      dtStamp: now,
      canonicalIcs: meeting.canonicalIcs,
      calendarAction: meeting.calendarAction,
      projectionRevision: meeting.projectionRevision,
      appliedProjectionRevision: meeting.appliedProjectionRevision,
      scheduledItemId: meeting.scheduledItemId,
      sourceStanzaId: meeting.sourceStanzaId,
      sourceDeltaMsgId: meeting.sourceDeltaMsgId,
      sourceChatJid: meeting.sourceChatJid,
      operationId: operationId,
      operationIcs: ics,
      warnings: meeting.warnings,
      updatedAt: now,
    );
    await database.upsertMeeting(pendingMeeting);
    final recipientsToSend = retryRecipients ?? visibleRecipients;
    final report = recipientsToSend.isEmpty
        ? FanOutSendReport(shareId: operationId, statuses: const [])
        : await _sendSchedulingMessage(
            meeting: pendingMeeting,
            method: CalendarMethod.cancel,
            sequence: sequence,
            operationId: operationId,
            ics: ics,
            visibleRecipients: recipientsToSend,
            subject: subject,
            body: body,
            htmlBody: htmlBody,
          );
    if (!report.hasFailures) {
      await database.upsertMeeting(
        MeetingRecord(
          key: meeting.key,
          organizerAddress: meeting.organizerAddress,
          role: meeting.role,
          lifecycle: MeetingLifecycle.cancelled,
          responseStatus: meeting.responseStatus,
          method: CalendarMethod.cancel,
          sequence: sequence,
          dtStamp: now,
          canonicalIcs: meeting.canonicalIcs,
          calendarAction: MeetingCalendarAction.markCancelled,
          projectionRevision: meeting.projectionRevision + 1,
          appliedProjectionRevision: meeting.appliedProjectionRevision,
          scheduledItemId: meeting.scheduledItemId,
          operationId: null,
          warnings: meeting.warnings,
          updatedAt: now,
        ),
      );
    }
    return report;
  }

  Future<void> acknowledgeCalendarMutation(MeetingRecord meeting) async {
    final database = await _databaseBuilder();
    await database.acknowledgeMeetingCalendarMutation(
      meetingKey: meeting.key.value,
      projectionRevision: meeting.projectionRevision,
    );
  }

  Future<void> _ingestPart({
    required Message message,
    required CalendarSchedulingMimePart part,
    required String localAddress,
  }) async {
    CalendarSchedulingMessage scheduling;
    try {
      scheduling = _codec.decodeScheduling(part.body);
    } on FormatException {
      return;
    }
    final warnings = <CalendarSchedulingWarning>{};
    final charset = part.charset?.trim().toLowerCase();
    if (charset != null &&
        charset.isNotEmpty &&
        charset != 'utf-8' &&
        charset != 'utf8' &&
        charset != 'us-ascii') {
      warnings.add(CalendarSchedulingWarning.unsupportedCharset);
    }
    final rawMimeMethod = part.rawMimeMethod?.trim();
    if (rawMimeMethod == null || rawMimeMethod.isEmpty) {
      warnings.add(CalendarSchedulingWarning.missingMimeMethod);
    } else if (part.mimeMethod != scheduling.method) {
      warnings.add(CalendarSchedulingWarning.mimeMethodMismatch);
    }
    final senderMatches = scheduling.isReply
        ? _senderMatchesParticipant(
            message.senderJid,
            scheduling.attendees.single.address,
            scheduling.attendees.single.sentBy,
          )
        : _senderMatchesParticipant(
            message.senderJid,
            scheduling.organizer.address,
            scheduling.organizer.sentBy,
          );
    if (!senderMatches) {
      warnings.add(CalendarSchedulingWarning.senderOrganizerMismatch);
    }
    final role = _localRole(scheduling, localAddress);
    if (scheduling.isRequest && role == MeetingRole.informational) {
      warnings.add(CalendarSchedulingWarning.localAccountNotAttendee);
    }
    final recurrenceKey = _recurrenceKey(scheduling.recurrenceId);
    final key = MeetingKey.create(
      deltaAccountId: message.deltaAccountId,
      uid: scheduling.uid,
      recurrenceId: recurrenceKey,
    );
    final contentHash = sha256.convert(utf8.encode(part.body)).toString();
    final sourceKey = sha256
        .convert(
          utf8.encode(
            <Object>[
              message.deltaAccountId,
              message.deltaMsgId ?? 0,
              part.partIndex,
              contentHash,
            ].join('\u001f'),
          ),
        )
        .toString();
    final database = await _databaseBuilder();
    if (await database.getMeetingRevision(sourceKey) != null) {
      return;
    }
    final exactExisting = await database.getMeeting(key.value);
    final inheritedSeries =
        exactExisting == null &&
            scheduling.recurrenceId != null &&
            !scheduling.isReply
        ? await database.getMeeting(
            MeetingKey.create(
              deltaAccountId: message.deltaAccountId,
              uid: scheduling.uid,
            ).value,
          )
        : null;
    final existing = exactExisting ?? inheritedSeries;
    if (existing != null &&
        !sameBareAddress(
          existing.organizerAddress,
          scheduling.organizer.address,
        )) {
      warnings.add(CalendarSchedulingWarning.organizerChanged);
    }
    final invalid =
        warnings.contains(CalendarSchedulingWarning.mimeMethodMismatch) ||
        warnings.contains(CalendarSchedulingWarning.senderOrganizerMismatch) ||
        warnings.contains(CalendarSchedulingWarning.organizerChanged) ||
        warnings.contains(CalendarSchedulingWarning.unsupportedCharset) ||
        (scheduling.isRequest && role == MeetingRole.informational) ||
        (scheduling.isReply && role != MeetingRole.organizer);
    final receivedAt = _now().toUtc();
    if (invalid) {
      await database.applyMeetingRevision(
        meeting: exactExisting == null
            ? _invalidMeeting(
                key: key,
                scheduling: scheduling,
                role: role,
                warnings: warnings,
                message: message,
                receivedAt: receivedAt,
              )
            : null,
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: part.partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    final inheritedFromSeries =
        exactExisting == null && inheritedSeries != null;
    if (scheduling.isRequest) {
      await _applyRequest(
        database: database,
        existing: existing,
        key: key,
        scheduling: scheduling,
        warnings: warnings,
        message: message,
        sourceKey: sourceKey,
        contentHash: contentHash,
        partIndex: part.partIndex,
        receivedAt: receivedAt,
        role: role,
        inheritedFromSeries: inheritedFromSeries,
      );
      return;
    }
    if (scheduling.isReply) {
      await _applyReply(
        database: database,
        existing: existing,
        key: key,
        scheduling: scheduling,
        message: message,
        sourceKey: sourceKey,
        contentHash: contentHash,
        partIndex: part.partIndex,
        receivedAt: receivedAt,
      );
      return;
    }
    await _applyCancel(
      database: database,
      existing: existing,
      key: key,
      scheduling: scheduling,
      warnings: warnings,
      message: message,
      sourceKey: sourceKey,
      contentHash: contentHash,
      partIndex: part.partIndex,
      receivedAt: receivedAt,
      role: role,
      inheritedFromSeries: inheritedFromSeries,
    );
  }

  Future<void> _applyRequest({
    required XmppDatabase database,
    required MeetingRecord? existing,
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required Set<CalendarSchedulingWarning> warnings,
    required Message message,
    required String sourceKey,
    required String contentHash,
    required int partIndex,
    required DateTime receivedAt,
    required MeetingRole role,
    required bool inheritedFromSeries,
  }) async {
    final disposition = _requestDisposition(
      existing: existing,
      scheduling: scheduling,
      contentHash: contentHash,
    );
    if (disposition != MeetingRevisionDisposition.applied) {
      await database.applyMeetingRevision(
        meeting: inheritedFromSeries
            ? _inheritedOccurrenceMeeting(
                key: key,
                series: existing!,
                receivedAt: receivedAt,
              )
            : null,
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: disposition,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    final materialUpdate =
        existing != null &&
        _materialFingerprint(_decodeStoredRequest(existing)) !=
            _materialFingerprint(scheduling);
    final lifecycle = switch ((existing?.lifecycle, role, materialUpdate)) {
      (_, MeetingRole.informational, _) => MeetingLifecycle.needsAction,
      (MeetingLifecycle.accepted, _, false) => MeetingLifecycle.accepted,
      (MeetingLifecycle.tentative, _, false) => MeetingLifecycle.tentative,
      (MeetingLifecycle.declined, _, false) => MeetingLifecycle.declined,
      _ => MeetingLifecycle.needsAction,
    };
    final responseStatus = switch (lifecycle) {
      MeetingLifecycle.accepted => CalendarParticipantStatus.accepted,
      MeetingLifecycle.tentative => CalendarParticipantStatus.tentative,
      MeetingLifecycle.declined => CalendarParticipantStatus.declined,
      _ => CalendarParticipantStatus.needsAction,
    };
    final calendarAction = existing?.lifecycle.isScheduled == true
        ? MeetingCalendarAction.upsert
        : MeetingCalendarAction.none;
    final projectionRevision = calendarAction.mutatesCalendar
        ? existing!.projectionRevision + 1
        : existing?.projectionRevision ?? 0;
    final meeting = MeetingRecord(
      key: key,
      organizerAddress: normalizedAddressKeyOrEmpty(
        scheduling.organizer.address,
      ),
      role: role,
      lifecycle: lifecycle,
      responseStatus: responseStatus,
      method: CalendarMethod.request,
      sequence: scheduling.sequence,
      dtStamp: scheduling.dtStamp.toUtc(),
      canonicalIcs: scheduling.rawIcs,
      calendarAction: calendarAction,
      projectionRevision: projectionRevision,
      appliedProjectionRevision: existing?.appliedProjectionRevision ?? 0,
      scheduledItemId:
          existing?.scheduledItemId ??
          (role.canManage ? _scheduledItemId(scheduling.model) : key.value),
      sourceStanzaId: message.stanzaID,
      sourceDeltaMsgId: message.deltaMsgId,
      sourceChatJid: message.chatJid,
      operationId: scheduling.operationId,
      warnings: warnings,
      updatedAt: receivedAt,
    );
    final participants = _participantRecords(key.value, scheduling.attendees);
    if (role.canRespond && !responseStatus.isNeedsAction) {
      final localAddress = _requiredLocalAddress(message.deltaAccountId);
      final previousLocalParticipant = existing == null
          ? null
          : (await database.getMeetingParticipants(existing.key.value))
                .where(
                  (participant) =>
                      sameBareAddress(participant.address, localAddress),
                )
                .firstOrNull;
      final localParticipantIndex = participants.indexWhere(
        (participant) => sameBareAddress(participant.address, localAddress),
      );
      if (localParticipantIndex >= 0) {
        final localParticipant = participants[localParticipantIndex];
        participants[localParticipantIndex] = MeetingParticipantRecord(
          meetingKey: localParticipant.meetingKey,
          address: localParticipant.address,
          role: localParticipant.role,
          status: responseStatus,
          rsvp: false,
          lastReplySequence: previousLocalParticipant?.lastReplySequence,
          lastReplyDtStamp: previousLocalParticipant?.lastReplyDtStamp,
        );
      }
    }
    await database.applyMeetingRevision(
      meeting: meeting,
      participants: participants,
      revision: _revision(
        sourceKey: sourceKey,
        meetingKey: key.value,
        contentHash: contentHash,
        scheduling: scheduling,
        disposition: disposition,
        message: message,
        partIndex: partIndex,
        receivedAt: receivedAt,
      ),
    );
  }

  Future<void> _applyReply({
    required XmppDatabase database,
    required MeetingRecord? existing,
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required Message message,
    required String sourceKey,
    required String contentHash,
    required int partIndex,
    required DateTime receivedAt,
  }) async {
    if (existing == null || !existing.role.canManage) {
      await database.applyMeetingRevision(
        meeting: existing == null
            ? _invalidMeeting(
                key: key,
                scheduling: scheduling,
                role: MeetingRole.informational,
                warnings: const <CalendarSchedulingWarning>{},
                message: message,
                receivedAt: receivedAt,
              )
            : null,
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    final attendee = scheduling.attendees.single;
    final participants = await database.getMeetingParticipants(key.value);
    final participantIndex = participants.indexWhere(
      (participant) => sameBareAddress(participant.address, attendee.address),
    );
    if (participantIndex < 0 ||
        attendee.status == null ||
        (!attendee.status!.isAccepted &&
            !attendee.status!.isTentative &&
            !attendee.status!.isDeclined)) {
      await database.applyMeetingRevision(
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    if (scheduling.sequence > existing.sequence) {
      await database.applyMeetingRevision(
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    final previous = participants[participantIndex];
    final stale =
        scheduling.sequence < existing.sequence ||
        (previous.lastReplySequence != null &&
            (scheduling.sequence < previous.lastReplySequence! ||
                (scheduling.sequence == previous.lastReplySequence &&
                    previous.lastReplyDtStamp != null &&
                    !scheduling.dtStamp.isAfter(previous.lastReplyDtStamp!))));
    if (!stale) {
      participants[participantIndex] = MeetingParticipantRecord(
        meetingKey: previous.meetingKey,
        address: previous.address,
        role: previous.role,
        status: attendee.status,
        rsvp: attendee.rsvp,
        lastReplySequence: scheduling.sequence,
        lastReplyDtStamp: scheduling.dtStamp.toUtc(),
      );
    }
    await database.applyMeetingRevision(
      meeting: stale
          ? null
          : MeetingRecord(
              key: existing.key,
              organizerAddress: existing.organizerAddress,
              role: existing.role,
              lifecycle: existing.lifecycle,
              responseStatus: existing.responseStatus,
              method: existing.method,
              sequence: existing.sequence,
              dtStamp: existing.dtStamp,
              canonicalIcs: existing.canonicalIcs,
              calendarAction: MeetingCalendarAction.upsert,
              projectionRevision: existing.projectionRevision + 1,
              appliedProjectionRevision: existing.appliedProjectionRevision,
              scheduledItemId: existing.scheduledItemId,
              sourceStanzaId: existing.sourceStanzaId,
              sourceDeltaMsgId: existing.sourceDeltaMsgId,
              sourceChatJid: existing.sourceChatJid,
              operationId: existing.operationId,
              operationIcs: existing.operationIcs,
              warnings: existing.warnings,
              updatedAt: receivedAt,
            ),
      participants: stale ? null : participants,
      revision: _revision(
        sourceKey: sourceKey,
        meetingKey: key.value,
        contentHash: contentHash,
        scheduling: scheduling,
        disposition: stale
            ? MeetingRevisionDisposition.stale
            : MeetingRevisionDisposition.applied,
        message: message,
        partIndex: partIndex,
        receivedAt: receivedAt,
      ),
    );
  }

  Future<void> _applyCancel({
    required XmppDatabase database,
    required MeetingRecord? existing,
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required Set<CalendarSchedulingWarning> warnings,
    required Message message,
    required String sourceKey,
    required String contentHash,
    required int partIndex,
    required DateTime receivedAt,
    required MeetingRole role,
    required bool inheritedFromSeries,
  }) async {
    final disposition = _cancelDisposition(
      existing: existing,
      scheduling: scheduling,
      contentHash: contentHash,
    );
    final calendarAction = existing?.lifecycle.isScheduled == true
        ? MeetingCalendarAction.markCancelled
        : MeetingCalendarAction.none;
    await database.applyMeetingRevision(
      meeting: disposition == MeetingRevisionDisposition.applied
          ? MeetingRecord(
              key: key,
              organizerAddress: normalizedAddressKeyOrEmpty(
                scheduling.organizer.address,
              ),
              role: existing?.role ?? role,
              lifecycle: MeetingLifecycle.cancelled,
              responseStatus: existing?.responseStatus,
              method: CalendarMethod.cancel,
              sequence: scheduling.sequence,
              dtStamp: scheduling.dtStamp.toUtc(),
              canonicalIcs: _canonicalRequestForCancellation(
                existing: existing,
                scheduling: scheduling,
              ),
              calendarAction: calendarAction,
              projectionRevision: calendarAction.mutatesCalendar
                  ? (existing?.projectionRevision ?? 0) + 1
                  : existing?.projectionRevision ?? 0,
              appliedProjectionRevision:
                  existing?.appliedProjectionRevision ?? 0,
              scheduledItemId: existing?.scheduledItemId,
              sourceStanzaId: message.stanzaID,
              sourceDeltaMsgId: message.deltaMsgId,
              sourceChatJid: message.chatJid,
              operationId: scheduling.operationId,
              warnings: warnings,
              updatedAt: receivedAt,
            )
          : inheritedFromSeries
          ? _inheritedOccurrenceMeeting(
              key: key,
              series: existing!,
              receivedAt: receivedAt,
            )
          : null,
      revision: _revision(
        sourceKey: sourceKey,
        meetingKey: key.value,
        contentHash: contentHash,
        scheduling: scheduling,
        disposition: disposition,
        message: message,
        partIndex: partIndex,
        receivedAt: receivedAt,
      ),
    );
  }

  MeetingRevisionRecord _revision({
    required String sourceKey,
    required String meetingKey,
    required String contentHash,
    required CalendarSchedulingMessage scheduling,
    required MeetingRevisionDisposition disposition,
    required Message message,
    required int partIndex,
    required DateTime receivedAt,
  }) {
    return MeetingRevisionRecord(
      sourceKey: sourceKey,
      meetingKey: meetingKey,
      contentHash: contentHash,
      method: scheduling.method,
      sequence: scheduling.sequence,
      dtStamp: scheduling.dtStamp.toUtc(),
      disposition: disposition,
      receivedAt: receivedAt,
      deltaAccountId: message.deltaAccountId,
      deltaMsgId: message.deltaMsgId ?? 0,
      partIndex: partIndex,
      sourceStanzaId: message.stanzaID,
    );
  }

  MeetingRecord _invalidMeeting({
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required MeetingRole role,
    required Set<CalendarSchedulingWarning> warnings,
    required Message message,
    required DateTime receivedAt,
  }) {
    return MeetingRecord(
      key: key,
      organizerAddress: normalizedAddressKeyOrEmpty(
        scheduling.organizer.address,
      ),
      role: role,
      lifecycle: MeetingLifecycle.invalid,
      method: scheduling.method,
      sequence: scheduling.sequence,
      dtStamp: scheduling.dtStamp.toUtc(),
      canonicalIcs: scheduling.rawIcs,
      calendarAction: MeetingCalendarAction.none,
      projectionRevision: 0,
      appliedProjectionRevision: 0,
      sourceStanzaId: message.stanzaID,
      sourceDeltaMsgId: message.deltaMsgId,
      sourceChatJid: message.chatJid,
      operationId: scheduling.operationId,
      warnings: warnings,
      updatedAt: receivedAt,
    );
  }

  MeetingRecord _inheritedOccurrenceMeeting({
    required MeetingKey key,
    required MeetingRecord series,
    required DateTime receivedAt,
  }) {
    return MeetingRecord(
      key: key,
      organizerAddress: series.organizerAddress,
      role: series.role,
      lifecycle: series.lifecycle,
      responseStatus: series.responseStatus,
      method: CalendarMethod.request,
      sequence: series.sequence,
      dtStamp: series.dtStamp,
      canonicalIcs: series.canonicalIcs,
      calendarAction: MeetingCalendarAction.none,
      projectionRevision: 0,
      appliedProjectionRevision: 0,
      scheduledItemId: series.scheduledItemId,
      warnings: series.warnings,
      updatedAt: receivedAt,
    );
  }

  String _canonicalRequestForCancellation({
    required MeetingRecord? existing,
    required CalendarSchedulingMessage scheduling,
  }) {
    if (existing == null || scheduling.recurrenceId == null) {
      return existing?.canonicalIcs ?? scheduling.rawIcs;
    }
    final stored = _decodeStoredRequest(existing);
    if (stored?.model == null) {
      return existing.canonicalIcs;
    }
    return _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: scheduling.uid,
      sequence: scheduling.sequence,
      dtStamp: scheduling.dtStamp,
      organizer: scheduling.organizer,
      attendees: scheduling.attendees,
      model: stored!.model,
      recurrenceId: scheduling.recurrenceId,
      recurrenceRange: scheduling.recurrenceRange,
      operationId: scheduling.operationId,
    );
  }

  MeetingRevisionDisposition _cancelDisposition({
    required MeetingRecord? existing,
    required CalendarSchedulingMessage scheduling,
    required String contentHash,
  }) {
    if (existing?.lifecycle == MeetingLifecycle.cancelled &&
        scheduling.sequence == existing!.sequence &&
        scheduling.dtStamp.isAtSameMomentAs(existing.dtStamp)) {
      return MeetingRevisionDisposition.duplicate;
    }
    return _requestDisposition(
      existing: existing,
      scheduling: scheduling,
      contentHash: contentHash,
    );
  }

  MeetingRevisionDisposition _requestDisposition({
    required MeetingRecord? existing,
    required CalendarSchedulingMessage scheduling,
    required String contentHash,
  }) {
    if (existing == null || existing.lifecycle == MeetingLifecycle.invalid) {
      return MeetingRevisionDisposition.applied;
    }
    if (scheduling.sequence < existing.sequence ||
        (scheduling.sequence == existing.sequence &&
            scheduling.dtStamp.isBefore(existing.dtStamp))) {
      return MeetingRevisionDisposition.stale;
    }
    if (scheduling.sequence == existing.sequence &&
        scheduling.dtStamp.isAtSameMomentAs(existing.dtStamp) &&
        sha256.convert(utf8.encode(existing.canonicalIcs)).toString() ==
            contentHash) {
      return MeetingRevisionDisposition.duplicate;
    }
    return MeetingRevisionDisposition.applied;
  }

  List<String> _validatedRecipients(
    List<EmailRecipientIntent> visibleRecipients,
  ) {
    if (visibleRecipients.isEmpty ||
        visibleRecipients.length > composeRecipientLimit) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final recipients = <String>[];
    final seen = <String>{};
    for (final recipient in visibleRecipients) {
      final normalized = normalizedAddressKey(recipient.address);
      if (normalized == null ||
          !isValidAddress(normalized) ||
          !seen.add(normalized)) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
      recipients.add(normalized);
    }
    return recipients;
  }

  Future<List<EmailRecipientIntent>?> _retryRecipients({
    required XmppDatabase database,
    required MeetingRecord meeting,
    required CalendarMethod method,
    required List<EmailRecipientIntent> visibleRecipients,
  }) async {
    final operationId = meeting.operationId;
    if (operationId == null || meeting.method != method) {
      return null;
    }
    final Iterable<String> participantAddresses;
    if (method.isReply) {
      participantAddresses = <String>[
        normalizedAddressKeyOrEmpty(meeting.organizerAddress),
      ];
    } else {
      participantAddresses = (await database.getMeetingParticipants(
        meeting.key.value,
      )).map((participant) => normalizedAddressKeyOrEmpty(participant.address));
    }
    final visibleAddresses = visibleRecipients.map(
      (recipient) => normalizedAddressKeyOrEmpty(recipient.address),
    );
    final participantSet = participantAddresses.toSet();
    final visibleSet = visibleAddresses.toSet();
    if (participantSet.length != visibleSet.length ||
        !participantSet.containsAll(visibleSet)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final sentAddresses =
        (await database.getMeetingDeliveries(meeting.key.value))
            .where(
              (delivery) =>
                  delivery.operationId == operationId &&
                  delivery.method == method &&
                  delivery.sequence == meeting.sequence &&
                  delivery.state == MeetingDeliveryState.sent,
            )
            .map(
              (delivery) =>
                  normalizedAddressKeyOrEmpty(delivery.recipientAddress),
            )
            .toSet();
    return visibleRecipients
        .where(
          (recipient) => !sentAddresses.contains(
            normalizedAddressKeyOrEmpty(recipient.address),
          ),
        )
        .toList(growable: false);
  }

  void _validateMeetingModel(CalendarModel model) {
    if (model.tasks.length + model.dayEvents.length != 1 ||
        (model.tasks.isNotEmpty &&
            model.tasks.values.single.scheduledTime == null)) {
      throw const MeetingSchedulingInvalidModelException();
    }
  }

  String _requiredLocalAddress(int deltaAccountId) {
    final address = normalizedAddressKey(_localAddress(deltaAccountId));
    if (address == null || !isValidAddress(address)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    return address;
  }

  List<EmailRecipientIntent> _recipientsForAccount(
    int deltaAccountId,
    List<EmailRecipientIntent> visibleRecipients,
  ) {
    final fromAddress = _requiredLocalAddress(deltaAccountId);
    return visibleRecipients
        .map(
          (recipient) => EmailRecipientIntent(
            address: recipient.address,
            displayName: recipient.displayName,
            shareSignatureEnabled: recipient.shareSignatureEnabled,
            recipientKey: recipient.recipientKey,
            sourceChatJid: recipient.sourceChatJid,
            fromAddress: fromAddress,
            nativeID: recipient.nativeID,
          ),
        )
        .toList(growable: false);
  }

  List<CalendarAttendee> _attendeesFromVisibleRecipients(
    List<EmailRecipientIntent> visibleRecipients,
  ) {
    _validatedRecipients(visibleRecipients);
    return visibleRecipients
        .map(
          (recipient) => CalendarAttendee(
            address: normalizedAddressKeyOrEmpty(recipient.address),
            commonName: recipient.displayName.trim().isEmpty
                ? null
                : recipient.displayName.trim(),
            role: CalendarParticipantRole.requiredParticipant,
            status: CalendarParticipantStatus.needsAction,
            rsvp: true,
          ),
        )
        .toList(growable: false);
  }

  List<MeetingParticipantRecord> _participantRecords(
    String meetingKey,
    List<CalendarAttendee> attendees,
  ) {
    return attendees
        .map(
          (attendee) => MeetingParticipantRecord(
            meetingKey: meetingKey,
            address: normalizedAddressKeyOrEmpty(attendee.address),
            role: attendee.role,
            status: attendee.status,
            rsvp: attendee.rsvp,
          ),
        )
        .toList(growable: false);
  }

  bool _senderMatchesParticipant(
    String senderAddress,
    String participantAddress,
    String? sentBy,
  ) {
    return sameBareAddress(senderAddress, participantAddress) ||
        (sentBy != null && sameBareAddress(senderAddress, sentBy));
  }

  MeetingRole _localRole(
    CalendarSchedulingMessage scheduling,
    String localAddress,
  ) {
    if (sameBareAddress(scheduling.organizer.address, localAddress)) {
      return MeetingRole.organizer;
    }
    if (scheduling.attendees.any(
      (attendee) => sameBareAddress(attendee.address, localAddress),
    )) {
      return MeetingRole.attendee;
    }
    return MeetingRole.informational;
  }

  String? _localAddress(int deltaAccountId) {
    final address =
        _emailService.addressForDeltaAccount(deltaAccountId) ??
        _emailService.activeAccount?.address;
    final normalized = normalizedAddressKey(address);
    return normalized == null || !isValidAddress(normalized)
        ? null
        : normalized;
  }

  MeetingInvitationData _invitationData(MeetingReadRecord record) {
    final scheduling = _decodeStoredRequest(record.meeting);
    return MeetingInvitationData(
      meeting: record.meeting,
      participants: record.participants,
      scheduling: scheduling == null
          ? null
          : _schedulingWithParticipantStatuses(scheduling, record.participants),
    );
  }

  CalendarSchedulingMessage _schedulingWithParticipantStatuses(
    CalendarSchedulingMessage scheduling,
    List<MeetingParticipantRecord> participants,
  ) {
    final participantsByAddress = <String, MeetingParticipantRecord>{
      for (final participant in participants)
        normalizedAddressKeyOrEmpty(participant.address): participant,
    };
    final attendees = scheduling.attendees
        .map((attendee) {
          final participant =
              participantsByAddress[normalizedAddressKeyOrEmpty(
                attendee.address,
              )];
          if (participant == null) {
            return attendee;
          }
          return attendee.copyWith(
            role: participant.role ?? attendee.role,
            status: participant.status ?? attendee.status,
            rsvp: participant.rsvp,
          );
        })
        .toList(growable: false);
    final storedModel = scheduling.model;
    CalendarModel? model = storedModel;
    if (storedModel != null && storedModel.tasks.isNotEmpty) {
      final tasks = <String, CalendarTask>{
        for (final entry in storedModel.tasks.entries)
          entry.key: entry.value.copyWith(
            icsMeta: (entry.value.icsMeta ?? const CalendarIcsMeta()).copyWith(
              attendees: attendees,
            ),
          ),
      };
      final updated = storedModel.copyWith(tasks: tasks);
      model = updated.copyWith(checksum: updated.calculateChecksum());
    } else if (storedModel != null && storedModel.dayEvents.isNotEmpty) {
      final dayEvents = <String, DayEvent>{
        for (final entry in storedModel.dayEvents.entries)
          entry.key: entry.value.copyWith(
            icsMeta: (entry.value.icsMeta ?? const CalendarIcsMeta()).copyWith(
              attendees: attendees,
            ),
          ),
      };
      final updated = storedModel.copyWith(dayEvents: dayEvents);
      model = updated.copyWith(checksum: updated.calculateChecksum());
    }
    return CalendarSchedulingMessage(
      method: scheduling.method,
      uid: scheduling.uid,
      sequence: scheduling.sequence,
      dtStamp: scheduling.dtStamp,
      organizer: scheduling.organizer,
      attendees: attendees,
      rawIcs: scheduling.rawIcs,
      model: model,
      recurrenceId: scheduling.recurrenceId,
      recurrenceRange: scheduling.recurrenceRange,
      operationId: scheduling.operationId,
    );
  }

  CalendarSchedulingMessage? _decodeStoredRequest(MeetingRecord meeting) {
    try {
      final decoded = _codec.decodeScheduling(meeting.canonicalIcs);
      return decoded.isRequest ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  String _recurrenceKey(CalendarDateTime? recurrenceId) {
    if (recurrenceId == null) {
      return '';
    }
    return jsonEncode(recurrenceId.toJson());
  }

  String? _scheduledItemId(CalendarModel? model) {
    if (model == null) {
      return null;
    }
    if (model.tasks.isNotEmpty) {
      return model.tasks.values.first.id;
    }
    if (model.dayEvents.isNotEmpty) {
      return model.dayEvents.values.first.id;
    }
    return null;
  }

  String _materialFingerprint(CalendarSchedulingMessage? scheduling) {
    if (scheduling?.model == null) {
      return '';
    }
    final model = scheduling!.model!;
    final CalendarTask? task = model.tasks.values.firstOrNull;
    final DayEvent? dayEvent = model.dayEvents.values.firstOrNull;
    final payload = <String, Object?>{
      'recurrenceId': scheduling.recurrenceId?.toJson(),
      'recurrenceRange': scheduling.recurrenceRange?.icsValue,
      'attendees':
          scheduling.attendees
              .map((attendee) => normalizedAddressKeyOrEmpty(attendee.address))
              .toList()
            ..sort(),
      if (task != null) ...<String, Object?>{
        'kind': 'task',
        'title': task.title,
        'description': task.description,
        'start': task.scheduledTime?.toUtc().toIso8601String(),
        'end': task.effectiveEndDate?.toUtc().toIso8601String(),
        'location': task.location,
        'recurrence': task.recurrence?.toJson(),
        'overrides': task.occurrenceOverrides.map(
          (key, value) => MapEntry<String, Object?>(key, <String, Object?>{
            'start': value.scheduledTime?.toUtc().toIso8601String(),
            'end': value.endDate?.toUtc().toIso8601String(),
            'duration': value.duration?.inMicroseconds,
            'cancelled': value.isCancelled,
            'title': value.title,
            'description': value.description,
            'location': value.location,
            'recurrenceId': value.recurrenceId?.toJson(),
            'range': value.range?.icsValue,
          }),
        ),
      },
      if (dayEvent != null) ...<String, Object?>{
        'kind': 'dayEvent',
        'title': dayEvent.title,
        'description': dayEvent.description,
        'start': dayEvent.startDate.toIso8601String(),
        'end': dayEvent.endDate?.toIso8601String(),
      },
    };
    return sha256.convert(utf8.encode(jsonEncode(payload))).toString();
  }
}
