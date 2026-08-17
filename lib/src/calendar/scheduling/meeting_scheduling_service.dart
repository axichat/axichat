// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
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
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/email/models/fan_out_recipient_status.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/service/email_service.dart';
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
  final AsyncQueue _ingestQueue = AsyncQueue();
  final AsyncQueue _historicalScanQueue = AsyncQueue();
  StreamSubscription<void>? _calendarAttachmentSubscription;
  StreamSubscription<void>? _emailReadySubscription;

  int? get activeDeltaAccountId => _emailService.activeDeltaAccountId;

  Future<void> start() async {
    _calendarAttachmentSubscription ??= _emailService.calendarAttachmentMessages
        .asyncMap((attachment) async {
          await ingestMessage(attachment.message, attachment.calendarPart);
        })
        .listen(null);
    _emailReadySubscription ??= _emailService.readyTransitionStream
        .asyncMap((_) => scanHistoricalMessages())
        .listen(null);
    await scanHistoricalMessages();
  }

  Future<void> close() async {
    await _calendarAttachmentSubscription?.cancel();
    _calendarAttachmentSubscription = null;
    await _emailReadySubscription?.cancel();
    _emailReadySubscription = null;
  }

  Stream<List<MeetingDetails>> watchMeetingPageDetails() {
    return _databaseBuilder()
        .asStream()
        .asyncExpand((database) => database.watchMeetingPageDetails())
        .map((records) => records.map(_meetingDetails).toList(growable: false));
  }

  Future<void> scanHistoricalMessages({
    int historicalBatchSize = historicalMessageBatchSize,
  }) => _historicalScanQueue.run(
    () => _scanHistoricalMessages(historicalBatchSize: historicalBatchSize),
  );

  Future<void> _scanHistoricalMessages({
    required int historicalBatchSize,
  }) async {
    if (historicalBatchSize <= 0) {
      throw ArgumentError.value(
        historicalBatchSize,
        'historicalBatchSize',
        'must be positive',
      );
    }
    final List<int> deltaAccountIds;
    try {
      deltaAccountIds = await _emailService.configuredDeltaAccountIds();
    } on EmailServiceException catch (error, stackTrace) {
      _log.fine(
        'Meeting history scan paused while email is unavailable.',
        error,
        stackTrace,
      );
      return;
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine(
        'Meeting history scan paused while email is unavailable.',
        error,
        stackTrace,
      );
      return;
    }
    final database = await _databaseBuilder();
    for (final deltaAccountId in deltaAccountIds) {
      if (!await _scanHistoricalMessagesForAccount(
        database: database,
        deltaAccountId: deltaAccountId,
        historicalBatchSize: historicalBatchSize,
      )) {
        return;
      }
    }
  }

  Future<bool> _scanHistoricalMessagesForAccount({
    required XmppDatabase database,
    required int deltaAccountId,
    required int historicalBatchSize,
  }) async {
    var cursor = await database.getMeetingScanCursor(deltaAccountId);
    while (true) {
      final messages = await database.getEmailMessagesForMeetingScan(
        deltaAccountId: deltaAccountId,
        afterDeltaMsgId: cursor,
        limit: historicalBatchSize,
      );
      for (final message in messages) {
        try {
          final part = await _emailService.getMessageCalendarAttachment(
            message,
          );
          if (part != null) {
            final senderAddress = await _emailService.getMessageSenderAddress(
              message,
            );
            await ingestMessage(
              senderAddress == null
                  ? message
                  : message.copyWith(senderJid: senderAddress),
              part,
            );
          }
        } on EmailServiceException catch (error, stackTrace) {
          _log.fine(
            'Meeting history scan paused while email is unavailable.',
            error,
            stackTrace,
          );
          return false;
        } on EmailProvisioningException catch (error, stackTrace) {
          _log.fine(
            'Meeting history scan paused while email is unavailable.',
            error,
            stackTrace,
          );
          return false;
        }
        cursor = message.deltaMsgId ?? cursor;
        await database.setMeetingScanCursor(
          deltaAccountId: deltaAccountId,
          lastDeltaMsgId: cursor,
        );
      }
      if (messages.length < historicalBatchSize) {
        return true;
      }
    }
  }

  Future<void> ingestMessage(
    Message message,
    CalendarSchedulingMimePart calendarPart,
  ) {
    return _ingestQueue.run(() async {
      final localAddress = _localAddress(message.deltaAccountId);
      if (localAddress == null) {
        return;
      }
      if (sameBareAddress(message.senderJid, localAddress)) {
        await _ingestOutboundPart(
          message: message,
          part: calendarPart,
          localAddress: localAddress,
        );
      } else {
        await _ingestPart(
          message: message,
          part: calendarPart,
          localAddress: localAddress,
        );
      }
    });
  }

  Future<void> _ingestOutboundPart({
    required Message message,
    required CalendarSchedulingMimePart part,
    required String localAddress,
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
    final rawMimeMethod = part.rawMimeMethod?.trim();
    final charset = part.charset?.trim().toLowerCase();
    if (rawMimeMethod == null ||
        rawMimeMethod.isEmpty ||
        part.mimeMethod != scheduling.method ||
        (charset != null &&
            charset.isNotEmpty &&
            charset != 'utf-8' &&
            charset != 'utf8' &&
            charset != 'us-ascii')) {
      return;
    }
    final database = await _databaseBuilder();
    final identity = await _meetingIdentity(
      database: database,
      deltaAccountId: message.deltaAccountId,
      scheduling: scheduling,
    );
    if (!identity.recurrenceResolvable ||
        (scheduling.isRequest &&
            !_codec.schedulingTimeZoneIsResolvable(scheduling.model))) {
      return;
    }
    final key = identity.key;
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
    final exactExisting = await database.getMeeting(key.value);
    MeetingRecord? inheritedSeries;
    if (exactExisting == null && scheduling.recurrenceId != null) {
      final series = identity.series;
      if (series != null && !scheduling.isReply) {
        inheritedSeries = series;
      }
    }
    final existing = exactExisting ?? inheritedSeries;
    if (existing != null &&
        await _outboundSchedulingAlreadyApplied(
          database: database,
          meeting: existing,
          scheduling: scheduling,
          localAddress: localAddress,
        )) {
      await database.upsertMeetingRevision(
        _revision(
          sourceKey: sourceKey,
          meetingKey: existing.key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.applied,
          message: message,
          partIndex: part.partIndex,
          receivedAt: _now().toUtc(),
        ),
      );
      return;
    }
    if (scheduling.isRequest) {
      await _applyOutboundRequest(
        database: database,
        exactExisting: exactExisting,
        inheritedSeries: inheritedSeries,
        key: key,
        scheduling: scheduling,
        message: message,
        sourceKey: sourceKey,
        contentHash: contentHash,
        partIndex: part.partIndex,
        localAddress: localAddress,
      );
      return;
    }
    if (scheduling.isReply) {
      await _applyOutboundReply(
        database: database,
        existing: exactExisting,
        key: key,
        scheduling: scheduling,
        message: message,
        sourceKey: sourceKey,
        contentHash: contentHash,
        partIndex: part.partIndex,
        localAddress: localAddress,
      );
      return;
    }
    await _applyOutboundCancel(
      database: database,
      exactExisting: exactExisting,
      inheritedSeries: inheritedSeries,
      key: key,
      scheduling: scheduling,
      message: message,
      sourceKey: sourceKey,
      contentHash: contentHash,
      partIndex: part.partIndex,
      localAddress: localAddress,
    );
  }

  Future<bool> _outboundSchedulingAlreadyApplied({
    required XmppDatabase database,
    required MeetingRecord meeting,
    required CalendarSchedulingMessage scheduling,
    required String localAddress,
  }) async {
    if (meeting.operationId != null &&
        meeting.operationIcs == scheduling.rawIcs) {
      return true;
    }
    if (scheduling.isRequest) {
      return meeting.role.canManage &&
          meeting.method.isRequest &&
          meeting.sequence == scheduling.sequence &&
          meeting.canonicalIcs == scheduling.rawIcs;
    }
    if (scheduling.isCancel) {
      return meeting.role.canManage &&
          meeting.lifecycle == MeetingLifecycle.cancelled &&
          meeting.method.isCancel &&
          meeting.sequence == scheduling.sequence &&
          meeting.dtStamp.isAtSameMomentAs(scheduling.dtStamp);
    }
    if (!meeting.role.canRespond || scheduling.attendees.length != 1) {
      return false;
    }
    final attendee = scheduling.attendees.single;
    if (!sameBareAddress(attendee.address, localAddress) ||
        meeting.responseStatus != attendee.status) {
      return false;
    }
    final participant =
        (await database.getMeetingParticipants(meeting.key.value))
            .where((entry) => sameBareAddress(entry.address, localAddress))
            .firstOrNull;
    return participant?.lastReplySequence == scheduling.sequence &&
        participant?.lastReplyDtStamp?.isAtSameMomentAs(scheduling.dtStamp) ==
            true;
  }

  Future<void> _applyOutboundRequest({
    required XmppDatabase database,
    required MeetingRecord? exactExisting,
    required MeetingRecord? inheritedSeries,
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required Message message,
    required String sourceKey,
    required String contentHash,
    required int partIndex,
    required String localAddress,
  }) async {
    if (!_senderMatchesParticipant(
      localAddress,
      scheduling.organizer.address,
      scheduling.organizer.sentBy,
    )) {
      return;
    }
    final existing = exactExisting ?? inheritedSeries;
    final disposition = _requestDisposition(
      existing: existing,
      scheduling: scheduling,
      contentHash: contentHash,
    );
    final receivedAt = _now().toUtc();
    if (disposition != MeetingRevisionDisposition.applied) {
      await database.applyMeetingRevision(
        meeting: exactExisting == null && inheritedSeries != null
            ? _inheritedOccurrenceMeeting(
                key: key,
                series: inheritedSeries,
                receivedAt: receivedAt,
                recurrenceScheduling: scheduling,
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
    final targetExisting =
        exactExisting ??
        (inheritedSeries == null
            ? null
            : _inheritedOccurrenceMeeting(
                key: key,
                series: inheritedSeries,
                receivedAt: receivedAt,
              ));
    await database.applyMeetingRevision(
      meeting:
          targetExisting?.copyWith(
            organizerAddress: normalizedAddressKeyOrEmpty(
              scheduling.organizer.address,
            ),
            role: MeetingRole.organizer,
            lifecycle: MeetingLifecycle.scheduled,
            responseStatus: CalendarParticipantStatus.accepted,
            method: CalendarMethod.request,
            sequence: scheduling.sequence,
            dtStamp: scheduling.dtStamp.toUtc(),
            canonicalIcs: scheduling.rawIcs,
            sourceStanzaId: message.stanzaID,
            sourceDeltaMsgId: message.deltaMsgId,
            sourceChatJid: message.chatJid,
            clearOperation: true,
            updatedAt: receivedAt,
          ) ??
          MeetingRecord(
            key: key,
            organizerAddress: normalizedAddressKeyOrEmpty(
              scheduling.organizer.address,
            ),
            role: MeetingRole.organizer,
            lifecycle: MeetingLifecycle.scheduled,
            responseStatus: CalendarParticipantStatus.accepted,
            method: CalendarMethod.request,
            sequence: scheduling.sequence,
            dtStamp: scheduling.dtStamp.toUtc(),
            canonicalIcs: scheduling.rawIcs,
            reminders: _meetingReminders(scheduling.model),
            sourceStanzaId: message.stanzaID,
            sourceDeltaMsgId: message.deltaMsgId,
            sourceChatJid: message.chatJid,
            updatedAt: receivedAt,
          ),
      participants: _participantRecords(key.value, scheduling.attendees),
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

  Future<void> _applyOutboundReply({
    required XmppDatabase database,
    required MeetingRecord? existing,
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required Message message,
    required String sourceKey,
    required String contentHash,
    required int partIndex,
    required String localAddress,
  }) async {
    if (existing == null ||
        !existing.role.canRespond ||
        !sameBareAddress(
          existing.organizerAddress,
          scheduling.organizer.address,
        )) {
      return;
    }
    final attendee = scheduling.attendees.single;
    final status = attendee.status;
    if (!sameBareAddress(attendee.address, localAddress) ||
        status == null ||
        (!status.isAccepted && !status.isTentative && !status.isDeclined)) {
      return;
    }
    final stored = _decodeCanonicalRequest(existing);
    if (stored == null) {
      return;
    }
    final participants = await database.getMeetingParticipants(key.value);
    final participantIndex = participants.indexWhere(
      (participant) => sameBareAddress(participant.address, localAddress),
    );
    if (participantIndex < 0 || scheduling.sequence > existing.sequence) {
      return;
    }
    final previous = participants[participantIndex];
    final stale =
        existing.lifecycle == MeetingLifecycle.cancelled ||
        scheduling.sequence < existing.sequence ||
        (previous.lastReplySequence != null &&
            (scheduling.sequence < previous.lastReplySequence! ||
                (scheduling.sequence == previous.lastReplySequence &&
                    previous.lastReplyDtStamp != null &&
                    !scheduling.dtStamp.isAfter(previous.lastReplyDtStamp!))));
    final receivedAt = _now().toUtc();
    if (stale) {
      await database.upsertMeetingRevision(
        _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.stale,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    participants[participantIndex] = MeetingParticipantRecord(
      meetingKey: previous.meetingKey,
      address: previous.address,
      role: previous.role,
      status: status,
      rsvp: false,
      lastReplySequence: scheduling.sequence,
      lastReplyDtStamp: scheduling.dtStamp.toUtc(),
    );
    final lifecycle = switch (status) {
      CalendarParticipantStatus.accepted => MeetingLifecycle.accepted,
      CalendarParticipantStatus.tentative => MeetingLifecycle.tentative,
      CalendarParticipantStatus.declined => MeetingLifecycle.declined,
      _ => throw const MeetingSchedulingInvalidResponseException(),
    };
    await database.applyMeetingRevision(
      meeting: existing.copyWith(
        lifecycle: lifecycle,
        responseStatus: status,
        method: stored.method,
        dtStamp: stored.dtStamp,
        clearOperation: true,
        updatedAt: receivedAt,
      ),
      participants: participants,
      revision: _revision(
        sourceKey: sourceKey,
        meetingKey: key.value,
        contentHash: contentHash,
        scheduling: scheduling,
        disposition: MeetingRevisionDisposition.applied,
        message: message,
        partIndex: partIndex,
        receivedAt: receivedAt,
      ),
    );
  }

  Future<void> _applyOutboundCancel({
    required XmppDatabase database,
    required MeetingRecord? exactExisting,
    required MeetingRecord? inheritedSeries,
    required MeetingKey key,
    required CalendarSchedulingMessage scheduling,
    required Message message,
    required String sourceKey,
    required String contentHash,
    required int partIndex,
    required String localAddress,
  }) async {
    final existing = exactExisting ?? inheritedSeries;
    if (existing == null ||
        !existing.role.canManage ||
        !_senderMatchesParticipant(
          localAddress,
          scheduling.organizer.address,
          scheduling.organizer.sentBy,
        )) {
      return;
    }
    final disposition = _cancelDisposition(
      existing: existing,
      scheduling: scheduling,
      contentHash: contentHash,
    );
    final receivedAt = _now().toUtc();
    if (disposition != MeetingRevisionDisposition.applied) {
      await database.applyMeetingRevision(
        meeting: exactExisting == null && inheritedSeries != null
            ? _inheritedOccurrenceMeeting(
                key: key,
                series: inheritedSeries,
                receivedAt: receivedAt,
                recurrenceScheduling: scheduling,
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
    if (scheduling.cancellationScope ==
        CalendarCancellationScope.attendeeRemoval) {
      await database.upsertMeetingRevision(
        _revision(
          sourceKey: sourceKey,
          meetingKey: existing.key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.applied,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
        ),
      );
      return;
    }
    final targetMeeting =
        exactExisting ??
        _inheritedOccurrenceMeeting(
          key: key,
          series: existing,
          receivedAt: receivedAt,
        );
    await database.applyMeetingRevision(
      meeting: targetMeeting.copyWith(
        role: MeetingRole.organizer,
        lifecycle: MeetingLifecycle.cancelled,
        method: CalendarMethod.cancel,
        sequence: scheduling.sequence,
        dtStamp: scheduling.dtStamp.toUtc(),
        canonicalIcs: _canonicalRequestForCancellation(
          existing: existing,
          scheduling: scheduling,
        ),
        sourceStanzaId: message.stanzaID,
        sourceDeltaMsgId: message.deltaMsgId,
        sourceChatJid: message.chatJid,
        clearOperation: true,
        updatedAt: receivedAt,
      ),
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

  Future<({String meetingKey, FanOutSendReport report})> sendRequest({
    required CalendarModel model,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    CalendarTask? convertedTask,
    DayEvent? convertedDayEvent,
    String? existingMeetingKey,
    String? htmlBody,
  }) async {
    final deltaAccountId = activeDeltaAccountId;
    if (deltaAccountId == null) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final meeting = await _saveDraft(
      deltaAccountId: deltaAccountId,
      model: model,
      visibleRecipients: visibleRecipients,
      convertedTask: convertedTask,
      convertedDayEvent: convertedDayEvent,
      existingMeetingKey: existingMeetingKey,
    );
    return (
      meetingKey: meeting.key.value,
      report: await _sendStoredRequest(
        meetingKey: meeting.key.value,
        visibleRecipients: visibleRecipients,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
      ),
    );
  }

  Future<({String meetingKey, FanOutSendReport report})> sendUpdate({
    required String meetingKey,
    required CalendarModel model,
    required List<EmailRecipientIntent> visibleRecipients,
    required List<EmailRecipientIntent> visibleRemovedRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    _validateMeetingModel(model);
    final database = await _databaseBuilder();
    var meeting = await database.getMeeting(meetingKey);
    if (meeting == null || !meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    final activeAddresses = _validatedRecipients(visibleRecipients).toSet();
    final removedAddresses = visibleRemovedRecipients.isEmpty
        ? const <String>{}
        : _validatedRecipients(visibleRemovedRecipients).toSet();
    if (activeAddresses.any(removedAddresses.contains)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final previousAddresses = (await database.getMeetingParticipants(
      meetingKey,
    )).map((participant) => participant.address).toSet();
    var statuses = <FanOutRecipientStatus>[];
    if (previousAddresses.difference(activeAddresses).length !=
            removedAddresses.length ||
        !previousAddresses
            .difference(activeAddresses)
            .containsAll(removedAddresses)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    } else if (removedAddresses.isNotEmpty) {
      final cancellationReport = await _sendAttendeeRemovalCancellation(
        meeting: meeting,
        visibleRemovedRecipients: visibleRemovedRecipients,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
      );
      statuses = <FanOutRecipientStatus>[
        ...statuses,
        ...cancellationReport.statuses,
      ];
      if (cancellationReport.hasFailures) {
        return (
          meetingKey: meetingKey,
          report: FanOutSendReport(
            shareId: cancellationReport.shareId,
            statuses: statuses,
          ),
        );
      }
      meeting =
          await database.getMeeting(meetingKey) ??
          (throw const MeetingSchedulingNotFoundException());
    }

    final draft = await _saveDraft(
      deltaAccountId: meeting.key.deltaAccountId,
      model: model,
      visibleRecipients: visibleRecipients,
      existingMeetingKey: meetingKey,
    );
    final requestReport = await _sendStoredRequest(
      meetingKey: draft.key.value,
      visibleRecipients: visibleRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
      revisionAlreadyAdvanced: removedAddresses.isNotEmpty,
    );
    statuses.addAll(requestReport.statuses);
    return (
      meetingKey: meetingKey,
      report: FanOutSendReport(
        shareId: requestReport.shareId,
        statuses: statuses,
      ),
    );
  }

  Future<({String meetingKey, FanOutSendReport report})> reschedule({
    required String meetingKey,
    required DateTime currentStart,
    required DateTime currentEnd,
    required DateTime newStart,
    required DateTime newEnd,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
  }) async {
    if (!currentEnd.isAfter(currentStart) || !newEnd.isAfter(newStart)) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final database = await _databaseBuilder();
    final meeting = await database.getMeeting(meetingKey);
    if (meeting == null || !meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    if (meeting.operationId != null && meeting.method.isRequest) {
      final report = await _sendStoredRequest(
        meetingKey: meetingKey,
        visibleRecipients: visibleRecipients,
        subject: subject,
        body: body,
        allowPendingCanonicalMismatch: true,
      );
      if (report.hasFailures) {
        final pending = await database.getMeeting(meetingKey);
        if (pending != null && pending.operationId != null) {
          await database.upsertMeeting(
            pending.copyWith(
              canonicalIcs: meeting.canonicalIcs,
              reminders: meeting.reminders,
              updatedAt: _now(),
            ),
          );
        }
      }
      return (meetingKey: meetingKey, report: report);
    }
    final scheduling = _decodeStoredRequest(meeting);
    final model = scheduling?.model;
    if (model == null) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final delta = newStart.difference(currentStart);
    final duration = newEnd.difference(newStart);
    final task = model.tasks.values.firstOrNull;
    final CalendarModel updated;
    if (task != null) {
      final shiftedStart = task.scheduledTime?.add(delta);
      final shiftedEnd = task.effectiveEndDate?.add(delta);
      final updatedTask = task.copyWith(
        scheduledTime: shiftedStart,
        duration: duration,
        endDate: shiftedStart == null ? shiftedEnd : shiftedStart.add(duration),
        modifiedAt: _now(),
      );
      updated = model.copyWith(
        tasks: <String, CalendarTask>{updatedTask.id: updatedTask},
        lastModified: _now(),
      );
    } else {
      final event = model.dayEvents.values.firstOrNull;
      if (event == null) {
        throw const MeetingSchedulingInvalidModelException();
      }
      final updatedEvent = event.copyWith(
        startDate: event.startDate.add(delta),
        endDate: event.endDate?.add(delta),
        modifiedAt: _now(),
      );
      updated = model.copyWith(
        dayEvents: <String, DayEvent>{updatedEvent.id: updatedEvent},
        lastModified: _now(),
      );
    }
    final rescheduled = updated.copyWith(checksum: updated.calculateChecksum());
    final result = await sendUpdate(
      meetingKey: meetingKey,
      model: rescheduled,
      visibleRecipients: visibleRecipients,
      visibleRemovedRecipients: const <EmailRecipientIntent>[],
      subject: subject,
      body: body,
    );
    if (result.report.hasFailures) {
      final pending = await database.getMeeting(meetingKey);
      if (pending != null && pending.operationId != null) {
        await database.upsertMeeting(
          pending.copyWith(
            canonicalIcs: meeting.canonicalIcs,
            reminders: meeting.reminders,
            updatedAt: _now(),
          ),
        );
      }
    }
    return result;
  }

  Future<FanOutSendReport> _sendAttendeeRemovalCancellation({
    required MeetingRecord meeting,
    required List<EmailRecipientIntent> visibleRemovedRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    final database = await _databaseBuilder();
    final stored = _decodeCanonicalRequest(meeting);
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final pending = _matchingPendingOperation(
      meeting: meeting,
      method: CalendarMethod.cancel,
      visibleRecipients: visibleRemovedRecipients,
      cancellationScope: CalendarCancellationScope.attendeeRemoval,
    );
    final operationId = pending == null
        ? const Uuid().v4()
        : meeting.operationId!;
    final sequence = pending?.sequence ?? meeting.sequence + 1;
    final attemptedAt = _now().toUtc();
    final dtStamp = pending?.dtStamp ?? attemptedAt;
    final attendees =
        pending?.attendees ??
        _attendeesFromVisibleRecipients(visibleRemovedRecipients);
    final ics =
        pending?.rawIcs ??
        _codec.encodeScheduling(
          method: CalendarMethod.cancel,
          cancellationScope: CalendarCancellationScope.attendeeRemoval,
          uid: meeting.key.uid,
          sequence: sequence,
          dtStamp: dtStamp,
          organizer: CalendarOrganizer(address: meeting.organizerAddress),
          attendees: attendees,
          recurrenceId: stored.recurrenceId,
          recurrenceRange: stored.recurrenceRange,
        );
    final pendingMeeting = meeting.copyWith(
      method: CalendarMethod.cancel,
      sequence: sequence,
      dtStamp: dtStamp,
      operationId: operationId,
      operationIcs: ics,
      pendingRecipientAddresses: pending == null
          ? _validatedRecipients(visibleRemovedRecipients).toSet()
          : meeting.pendingRecipientAddresses,
      updatedAt: attemptedAt,
    );
    final delivery = await _deliverOperation(
      database: database,
      meeting: pendingMeeting,
      method: CalendarMethod.cancel,
      operationId: operationId,
      ics: ics,
      visibleRecipients: visibleRemovedRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
    );
    if (delivery.meeting.pendingRecipientAddresses.isEmpty) {
      await database.upsertMeeting(
        delivery.meeting.copyWith(
          method: CalendarMethod.request,
          clearOperation: true,
          updatedAt: attemptedAt,
        ),
      );
    }
    return delivery.report;
  }

  Future<MeetingRecord> _saveDraft({
    required int deltaAccountId,
    required CalendarModel model,
    required List<EmailRecipientIntent> visibleRecipients,
    CalendarTask? convertedTask,
    DayEvent? convertedDayEvent,
    String? existingMeetingKey,
    CalendarDateTime? recurrenceId,
    RecurrenceRange? recurrenceRange,
  }) async {
    if (convertedTask != null && convertedDayEvent != null) {
      throw const MeetingSchedulingInvalidModelException();
    }
    _validateMeetingModel(model);
    _validatedRecipients(visibleRecipients);
    final canonicalModel = _codec.withSchedulingTimeZoneDefinition(model);
    if (!_codec.schedulingTimeZoneIsResolvable(canonicalModel)) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final organizerAddress = _requiredLocalAddress(deltaAccountId);
    final database = await _databaseBuilder();
    var existing = existingMeetingKey == null
        ? null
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
    final uid = existing?.key.uid ?? const Uuid().v4();
    final resolvedRecurrenceId =
        recurrenceId ??
        (existing == null
            ? null
            : _decodeCanonicalRequest(existing)?.recurrenceId);
    final recurrenceKey = _recurrenceKey(
      resolvedRecurrenceId,
      canonicalModel.collection,
    );
    final key = MeetingKey.create(
      deltaAccountId: deltaAccountId,
      uid: uid,
      recurrenceId: recurrenceKey,
    );
    var attendees = _attendeesFromVisibleRecipients(visibleRecipients);
    final now = _now().toUtc();
    final sequence = existing?.sequence ?? 0;
    var canonicalIcs = _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: uid,
      sequence: sequence,
      dtStamp: now,
      organizer: CalendarOrganizer(address: organizerAddress),
      attendees: attendees,
      model: canonicalModel,
      recurrenceId: resolvedRecurrenceId,
      recurrenceRange: recurrenceRange,
    );
    if (existing != null &&
        _codec.hasSameSchedulingContent(
          _decodeCanonicalRequest(existing),
          _codec.decodeScheduling(canonicalIcs),
          includeAttendees: false,
        )) {
      final previousParticipants = <String, MeetingParticipantRecord>{
        for (final participant in await database.getMeetingParticipants(
          existing.key.value,
        ))
          normalizedAddressKeyOrEmpty(participant.address): participant,
      };
      attendees = attendees
          .map((attendee) {
            final previous =
                previousParticipants[normalizedAddressKeyOrEmpty(
                  attendee.address,
                )];
            return previous == null
                ? attendee
                : attendee.copyWith(
                    status: previous.status,
                    rsvp: previous.rsvp,
                  );
          })
          .toList(growable: false);
      canonicalIcs = _codec.encodeScheduling(
        method: CalendarMethod.request,
        uid: uid,
        sequence: sequence,
        dtStamp: now,
        organizer: CalendarOrganizer(address: organizerAddress),
        attendees: attendees,
        model: canonicalModel,
        recurrenceId: resolvedRecurrenceId,
        recurrenceRange: recurrenceRange,
      );
    }
    if (existing?.operationId != null) {
      final candidate = _codec.decodeScheduling(canonicalIcs);
      if (existing!.method == CalendarMethod.request &&
          _codec.hasSameSchedulingContent(
            _decodeCanonicalRequest(existing),
            candidate,
          )) {
        return existing;
      }
      existing = existing.copyWith(
        method: CalendarMethod.request,
        updatedAt: now,
      );
    }
    final meeting =
        existing?.copyWith(
          key: key,
          organizerAddress: organizerAddress,
          role: MeetingRole.organizer,
          method: CalendarMethod.request,
          sequence: sequence,
          dtStamp: now,
          canonicalIcs: canonicalIcs,
          reminders: _meetingReminders(model),
          convertedTask: convertedTask,
          convertedDayEvent: convertedDayEvent,
          updatedAt: now,
        ) ??
        MeetingRecord(
          key: key,
          organizerAddress: organizerAddress,
          role: MeetingRole.organizer,
          lifecycle: MeetingLifecycle.draft,
          responseStatus: CalendarParticipantStatus.accepted,
          method: CalendarMethod.request,
          sequence: sequence,
          dtStamp: now,
          canonicalIcs: canonicalIcs,
          reminders: _meetingReminders(model),
          convertedTask: convertedTask,
          convertedDayEvent: convertedDayEvent,
          updatedAt: now,
        );
    await database.upsertMeeting(meeting);
    await database.replaceMeetingParticipants(
      key.value,
      _participantRecords(key.value, attendees),
    );
    return meeting;
  }

  Future<FanOutSendReport> _sendStoredRequest({
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
    bool revisionAlreadyAdvanced = false,
    bool allowPendingCanonicalMismatch = false,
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
    final stored = _decodeCanonicalRequest(meeting);
    if (stored?.model == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final pending = _matchingPendingOperation(
      meeting: meeting,
      method: CalendarMethod.request,
      visibleRecipients: visibleRecipients,
      requireCanonicalMatch: !allowPendingCanonicalMismatch,
    );
    final sequence =
        pending?.sequence ??
        ((meeting.lifecycle == MeetingLifecycle.draft &&
                    meeting.operationId == null) ||
                revisionAlreadyAdvanced
            ? meeting.sequence
            : meeting.sequence + 1);
    final operationId = pending == null
        ? const Uuid().v4()
        : meeting.operationId!;
    final attemptedAt = _now().toUtc();
    final dtStamp = pending?.dtStamp ?? attemptedAt;
    final attendees =
        pending?.attendees ??
        _attendeesFromParticipants(
          visibleRecipients,
          await database.getMeetingParticipants(meeting.key.value),
        );
    final ics =
        pending?.rawIcs ??
        _codec.encodeScheduling(
          method: CalendarMethod.request,
          uid: meeting.key.uid,
          sequence: sequence,
          dtStamp: dtStamp,
          organizer: CalendarOrganizer(address: organizerAddress),
          attendees: attendees,
          model: stored!.model,
          recurrenceId: stored.recurrenceId,
          recurrenceRange: stored.recurrenceRange,
        );
    await database.replaceMeetingParticipants(
      meeting.key.value,
      _participantRecords(meeting.key.value, attendees),
    );
    final pendingMeeting = meeting.copyWith(
      organizerAddress: organizerAddress,
      role: MeetingRole.organizer,
      method: CalendarMethod.request,
      sequence: sequence,
      dtStamp: dtStamp,
      canonicalIcs: ics,
      operationId: operationId,
      operationIcs: ics,
      pendingRecipientAddresses: pending == null
          ? _validatedRecipients(visibleRecipients).toSet()
          : meeting.pendingRecipientAddresses,
      updatedAt: attemptedAt,
    );
    final delivery = await _deliverOperation(
      database: database,
      meeting: pendingMeeting,
      method: CalendarMethod.request,
      operationId: operationId,
      ics: ics,
      visibleRecipients: visibleRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
    );
    if (delivery.meeting.pendingRecipientAddresses.isEmpty) {
      await database.upsertMeeting(
        delivery.meeting.copyWith(
          lifecycle: MeetingLifecycle.scheduled,
          responseStatus: CalendarParticipantStatus.accepted,
          canonicalIcs: allowPendingCanonicalMismatch
              ? ics
              : delivery.meeting.canonicalIcs,
          clearOperation: true,
          updatedAt: attemptedAt,
        ),
      );
    }
    return delivery.report;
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
    if (meeting == null ||
        !meeting.role.canRespond ||
        meeting.lifecycle == MeetingLifecycle.cancelled ||
        meeting.lifecycle == MeetingLifecycle.invalid) {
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
    final stored = _decodeCanonicalRequest(meeting);
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final pending = _matchingPendingOperation(
      meeting: meeting,
      method: CalendarMethod.reply,
      visibleRecipients: visibleRecipients,
      replyingAttendeeAddress: localAddress,
      replyingAttendeeStatus: status,
    );
    final operationId = pending == null
        ? const Uuid().v4()
        : meeting.operationId!;
    final attemptedAt = _now().toUtc();
    final dtStamp = pending?.dtStamp ?? attemptedAt;
    final replyAttendee =
        pending?.attendees.single ??
        CalendarAttendee(
          address: localAddress,
          role: CalendarParticipantRole.requiredParticipant,
          status: status,
          rsvp: false,
        );
    final ics =
        pending?.rawIcs ??
        _codec.encodeScheduling(
          method: CalendarMethod.reply,
          uid: meeting.key.uid,
          sequence: meeting.sequence,
          dtStamp: dtStamp,
          organizer: CalendarOrganizer(address: meeting.organizerAddress),
          attendees: <CalendarAttendee>[replyAttendee],
          recurrenceId: stored.recurrenceId,
          recurrenceRange: stored.recurrenceRange,
        );
    final pendingMeeting = meeting.copyWith(
      method: CalendarMethod.reply,
      dtStamp: dtStamp,
      operationId: operationId,
      operationIcs: ics,
      pendingRecipientAddresses: pending == null
          ? _validatedRecipients(visibleRecipients).toSet()
          : meeting.pendingRecipientAddresses,
      updatedAt: attemptedAt,
    );
    final delivery = await _deliverOperation(
      database: database,
      meeting: pendingMeeting,
      method: CalendarMethod.reply,
      operationId: operationId,
      ics: ics,
      visibleRecipients: visibleRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
      quotedStanzaId: meeting.sourceStanzaId,
      quotedDeltaMsgId: meeting.sourceDeltaMsgId,
    );
    if (delivery.meeting.pendingRecipientAddresses.isEmpty) {
      final lifecycle = switch (status) {
        CalendarParticipantStatus.accepted => MeetingLifecycle.accepted,
        CalendarParticipantStatus.tentative => MeetingLifecycle.tentative,
        CalendarParticipantStatus.declined => MeetingLifecycle.declined,
        _ => throw const MeetingSchedulingInvalidResponseException(),
      };
      await database.upsertMeeting(
        delivery.meeting.copyWith(
          lifecycle: lifecycle,
          responseStatus: status,
          method: stored.method,
          dtStamp: stored.dtStamp,
          clearOperation: true,
          updatedAt: attemptedAt,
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
                      lastReplyDtStamp: dtStamp,
                    )
                  : participant,
            )
            .toList(growable: false),
      );
    }
    return delivery.report;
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
    final stored = _decodeCanonicalRequest(meeting);
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final pending = _matchingPendingOperation(
      meeting: meeting,
      method: CalendarMethod.cancel,
      visibleRecipients: visibleRecipients,
      cancellationScope: CalendarCancellationScope.entireEvent,
    );
    final sequence = pending?.sequence ?? meeting.sequence + 1;
    final operationId = pending == null
        ? const Uuid().v4()
        : meeting.operationId!;
    final attemptedAt = _now().toUtc();
    final dtStamp = pending?.dtStamp ?? attemptedAt;
    final attendees =
        pending?.attendees ??
        _attendeesFromParticipants(
          visibleRecipients,
          await database.getMeetingParticipants(meetingKey),
        );
    final ics =
        pending?.rawIcs ??
        _codec.encodeScheduling(
          method: CalendarMethod.cancel,
          cancellationScope: CalendarCancellationScope.entireEvent,
          uid: meeting.key.uid,
          sequence: sequence,
          dtStamp: dtStamp,
          organizer: CalendarOrganizer(address: organizerAddress),
          attendees: attendees,
          recurrenceId: stored.recurrenceId,
          recurrenceRange: stored.recurrenceRange,
        );
    final pendingMeeting = meeting.copyWith(
      method: CalendarMethod.cancel,
      sequence: sequence,
      dtStamp: dtStamp,
      operationId: operationId,
      operationIcs: ics,
      pendingRecipientAddresses: pending == null
          ? _validatedRecipients(visibleRecipients).toSet()
          : meeting.pendingRecipientAddresses,
      updatedAt: attemptedAt,
    );
    final delivery = await _deliverOperation(
      database: database,
      meeting: pendingMeeting,
      method: CalendarMethod.cancel,
      operationId: operationId,
      ics: ics,
      visibleRecipients: visibleRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
    );
    if (delivery.meeting.pendingRecipientAddresses.isEmpty) {
      await database.upsertMeeting(
        delivery.meeting.copyWith(
          lifecycle: MeetingLifecycle.cancelled,
          clearOperation: true,
          updatedAt: attemptedAt,
        ),
      );
    }
    return delivery.report;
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
    var role = _localRole(scheduling, localAddress);
    if (scheduling.isRequest && role == MeetingRole.informational) {
      warnings.add(CalendarSchedulingWarning.localAccountNotAttendee);
    }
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
    final identity = await _meetingIdentity(
      database: database,
      deltaAccountId: message.deltaAccountId,
      scheduling: scheduling,
    );
    if (!identity.recurrenceResolvable ||
        (scheduling.isRequest &&
            !_codec.schedulingTimeZoneIsResolvable(scheduling.model))) {
      warnings.add(CalendarSchedulingWarning.unsupportedTimeZone);
    }
    final key = identity.key;
    final exactExisting = await database.getMeeting(key.value);
    MeetingRecord? inheritedSeries;
    if (exactExisting == null && scheduling.recurrenceId != null) {
      final series = identity.series;
      if (series != null &&
          (!scheduling.isReply ||
              _isKnownRecurrenceIdentity(
                series: series,
                recurrenceId: scheduling.recurrenceId!,
              ))) {
        inheritedSeries = series;
      }
    }
    final existing = exactExisting ?? inheritedSeries;
    if (existing != null &&
        !sameBareAddress(
          existing.organizerAddress,
          scheduling.organizer.address,
        )) {
      warnings.add(CalendarSchedulingWarning.organizerChanged);
    }
    if (scheduling.isCancel &&
        role == MeetingRole.informational &&
        existing != null &&
        sameBareAddress(
          existing.organizerAddress,
          scheduling.organizer.address,
        )) {
      final storedParticipants = await database.getMeetingParticipants(
        existing.key.value,
      );
      if (storedParticipants.any(
        (participant) => sameBareAddress(participant.address, localAddress),
      )) {
        role = MeetingRole.attendee;
      }
    }
    final invalid =
        warnings.contains(CalendarSchedulingWarning.missingMimeMethod) ||
        warnings.contains(CalendarSchedulingWarning.mimeMethodMismatch) ||
        warnings.contains(CalendarSchedulingWarning.organizerChanged) ||
        warnings.contains(CalendarSchedulingWarning.unsupportedCharset) ||
        warnings.contains(CalendarSchedulingWarning.unsupportedTimeZone) ||
        (scheduling.isRequest && role == MeetingRole.informational) ||
        (scheduling.isCancel && role != MeetingRole.attendee) ||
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
          warnings: warnings,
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
        warnings: warnings,
        inheritedFromSeries: inheritedFromSeries,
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
                recurrenceScheduling: scheduling,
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
          warnings: warnings,
        ),
      );
      return;
    }
    final materialUpdate =
        existing != null &&
        !_codec.hasSameSchedulingContent(
          _decodeCanonicalRequest(existing),
          scheduling,
        );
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
    final targetExisting = inheritedFromSeries
        ? _inheritedOccurrenceMeeting(
            key: key,
            series: existing!,
            receivedAt: receivedAt,
          )
        : existing;
    final meeting =
        targetExisting?.copyWith(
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
          sourceStanzaId: message.stanzaID,
          sourceDeltaMsgId: message.deltaMsgId,
          sourceChatJid: message.chatJid,
          warnings: warnings,
          clearOperation: true,
          updatedAt: receivedAt,
        ) ??
        MeetingRecord(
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
          reminders: _meetingReminders(scheduling.model),
          sourceStanzaId: message.stanzaID,
          sourceDeltaMsgId: message.deltaMsgId,
          sourceChatJid: message.chatJid,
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
        warnings: warnings,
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
    required Set<CalendarSchedulingWarning> warnings,
    required bool inheritedFromSeries,
  }) async {
    if (existing == null || !existing.role.canManage) {
      await database.applyMeetingRevision(
        meeting: existing == null
            ? _invalidMeeting(
                key: key,
                scheduling: scheduling,
                role: MeetingRole.informational,
                warnings: warnings,
                message: message,
                receivedAt: receivedAt,
              )
            : null,
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: existing?.key.value ?? key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
          warnings: warnings,
        ),
      );
      return;
    }
    final attendee = scheduling.attendees.single;
    final targetMeeting = inheritedFromSeries
        ? _inheritedOccurrenceMeeting(
            key: key,
            series: existing,
            receivedAt: receivedAt,
            recurrenceScheduling: scheduling,
          )
        : existing;
    final participants =
        (await database.getMeetingParticipants(existing.key.value))
            .map((participant) {
              if (!inheritedFromSeries) {
                return participant;
              }
              return MeetingParticipantRecord(
                meetingKey: key.value,
                address: participant.address,
                role: participant.role,
                status: participant.status,
                rsvp: participant.rsvp,
              );
            })
            .toList(growable: false);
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
          meetingKey: existing.key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
          warnings: warnings,
        ),
      );
      return;
    }
    if (scheduling.sequence > existing.sequence) {
      await database.applyMeetingRevision(
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: existing.key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
          warnings: warnings,
        ),
      );
      return;
    }
    final previous = participants[participantIndex];
    final duplicate =
        previous.lastReplySequence == scheduling.sequence &&
        previous.lastReplyDtStamp?.isAtSameMomentAs(scheduling.dtStamp) ==
            true &&
        previous.status == attendee.status;
    final stale =
        !duplicate &&
        (existing.lifecycle == MeetingLifecycle.cancelled ||
            scheduling.sequence < existing.sequence ||
            (previous.lastReplySequence != null &&
                (scheduling.sequence < previous.lastReplySequence! ||
                    (scheduling.sequence == previous.lastReplySequence &&
                        previous.lastReplyDtStamp != null &&
                        !scheduling.dtStamp.isAfter(
                          previous.lastReplyDtStamp!,
                        )))));
    if (!stale && !duplicate) {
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
      meeting: stale || duplicate
          ? null
          : targetMeeting.copyWith(
              warnings: <CalendarSchedulingWarning>{
                ...targetMeeting.warnings,
                ...warnings,
              },
              updatedAt: receivedAt,
            ),
      participants: stale || duplicate ? null : participants,
      revision: _revision(
        sourceKey: sourceKey,
        meetingKey: stale || duplicate ? existing.key.value : key.value,
        contentHash: contentHash,
        scheduling: scheduling,
        disposition: duplicate
            ? MeetingRevisionDisposition.duplicate
            : stale
            ? MeetingRevisionDisposition.stale
            : MeetingRevisionDisposition.applied,
        message: message,
        partIndex: partIndex,
        receivedAt: receivedAt,
        warnings: warnings,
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
    if (existing == null) {
      await database.applyMeetingRevision(
        meeting: _invalidMeeting(
          key: key,
          scheduling: scheduling,
          role: role,
          warnings: warnings,
          message: message,
          receivedAt: receivedAt,
        ),
        revision: _revision(
          sourceKey: sourceKey,
          meetingKey: key.value,
          contentHash: contentHash,
          scheduling: scheduling,
          disposition: MeetingRevisionDisposition.invalid,
          message: message,
          partIndex: partIndex,
          receivedAt: receivedAt,
          warnings: warnings,
        ),
      );
      return;
    }
    final disposition = _cancelDisposition(
      existing: existing,
      scheduling: scheduling,
      contentHash: contentHash,
    );
    await database.applyMeetingRevision(
      meeting: disposition == MeetingRevisionDisposition.applied
          ? (inheritedFromSeries
                    ? _inheritedOccurrenceMeeting(
                        key: key,
                        series: existing,
                        receivedAt: receivedAt,
                      )
                    : existing)
                .copyWith(
                  organizerAddress: normalizedAddressKeyOrEmpty(
                    scheduling.organizer.address,
                  ),
                  lifecycle: MeetingLifecycle.cancelled,
                  method: CalendarMethod.cancel,
                  sequence: scheduling.sequence,
                  dtStamp: scheduling.dtStamp.toUtc(),
                  canonicalIcs: _canonicalRequestForCancellation(
                    existing: existing,
                    scheduling: scheduling,
                  ),
                  sourceStanzaId: message.stanzaID,
                  sourceDeltaMsgId: message.deltaMsgId,
                  sourceChatJid: message.chatJid,
                  warnings: <CalendarSchedulingWarning>{
                    ...existing.warnings,
                    ...warnings,
                  },
                  clearOperation: true,
                  updatedAt: receivedAt,
                )
          : inheritedFromSeries
          ? _inheritedOccurrenceMeeting(
              key: key,
              series: existing,
              receivedAt: receivedAt,
              recurrenceScheduling: scheduling,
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
        warnings: warnings,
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
    Set<CalendarSchedulingWarning> warnings =
        const <CalendarSchedulingWarning>{},
  }) {
    final attendee = scheduling.isReply ? scheduling.attendees.single : null;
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
      replyingAttendeeAddress: attendee == null
          ? null
          : normalizedAddressKeyOrEmpty(attendee.address),
      replyingAttendeeStatus: attendee?.status,
      warnings: warnings,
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
      sourceStanzaId: message.stanzaID,
      sourceDeltaMsgId: message.deltaMsgId,
      sourceChatJid: message.chatJid,
      warnings: warnings,
      updatedAt: receivedAt,
    );
  }

  MeetingRecord _inheritedOccurrenceMeeting({
    required MeetingKey key,
    required MeetingRecord series,
    required DateTime receivedAt,
    CalendarSchedulingMessage? recurrenceScheduling,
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
      canonicalIcs: recurrenceScheduling == null
          ? series.canonicalIcs
          : _canonicalRequestForOccurrence(
              series: series,
              recurrenceScheduling: recurrenceScheduling,
            ),
      reminders: series.reminders,
      warnings: series.warnings,
      updatedAt: receivedAt,
    );
  }

  String _canonicalRequestForOccurrence({
    required MeetingRecord series,
    required CalendarSchedulingMessage recurrenceScheduling,
  }) {
    final stored = _decodeCanonicalRequest(series);
    if (stored?.model == null || recurrenceScheduling.recurrenceId == null) {
      return series.canonicalIcs;
    }
    return _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: stored!.uid,
      sequence: series.sequence,
      dtStamp: series.dtStamp,
      organizer: stored.organizer,
      attendees: stored.attendees,
      model: stored.model,
      recurrenceId: recurrenceScheduling.recurrenceId,
      recurrenceRange: recurrenceScheduling.recurrenceRange,
    );
  }

  bool _isKnownRecurrenceIdentity({
    required MeetingRecord series,
    required CalendarDateTime recurrenceId,
  }) {
    final scheduling = _decodeCanonicalRequest(series);
    final canonicalModel = scheduling?.model;
    if (canonicalModel == null) {
      return false;
    }
    final recurrenceInstant = recurrenceId.isAllDay || recurrenceId.isFloating
        ? recurrenceId.value
        : _codec
              .resolveSchedulingDateTime(
                recurrenceId,
                canonicalModel.collection,
              )
              ?.toLocal();
    if (recurrenceInstant == null) {
      return false;
    }
    final localModel = _codec.localSchedulingProjection(canonicalModel);
    final task = localModel.tasks.values.firstOrNull;
    if (task != null) {
      return _taskContainsRecurrence(task, recurrenceInstant);
    }
    final event = localModel.dayEvents.values.firstOrNull;
    if (event == null || event.recurrence == null) {
      return false;
    }
    final recurrenceTask = CalendarTask.create(
      title: event.title,
      scheduledTime: event.normalizedStart,
      recurrence: event.recurrence,
    );
    return _taskContainsRecurrence(recurrenceTask, recurrenceInstant);
  }

  bool _taskContainsRecurrence(CalendarTask task, DateTime recurrenceId) {
    if (!task.hasRecurrenceData) {
      return false;
    }
    final occurrenceKey = recurrenceId.microsecondsSinceEpoch.toString();
    if (task.baseOccurrenceInstance()?.occurrenceKey == occurrenceKey) {
      return true;
    }
    final override = task.occurrenceOverrides[occurrenceKey];
    if (override != null) {
      return override.isCancelled != true;
    }
    return task
        .occurrencesWithin(recurrenceId, recurrenceId)
        .any((occurrence) => occurrence.occurrenceKey == occurrenceKey);
  }

  String _canonicalRequestForCancellation({
    required MeetingRecord? existing,
    required CalendarSchedulingMessage scheduling,
  }) {
    if (existing == null || scheduling.recurrenceId == null) {
      return existing?.canonicalIcs ?? scheduling.rawIcs;
    }
    final stored = _decodeCanonicalRequest(existing);
    if (stored?.model == null) {
      return existing.canonicalIcs;
    }
    return _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: scheduling.uid,
      sequence: scheduling.sequence,
      dtStamp: scheduling.dtStamp,
      organizer: scheduling.organizer,
      attendees: scheduling.attendees.isEmpty
          ? stored!.attendees
          : scheduling.attendees,
      model: stored!.model,
      recurrenceId: scheduling.recurrenceId,
      recurrenceRange: scheduling.recurrenceRange,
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
    if (existing != null && scheduling.sequence < existing.sequence) {
      return MeetingRevisionDisposition.stale;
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
    if ((existing.lifecycle == MeetingLifecycle.cancelled &&
            scheduling.sequence <= existing.sequence) ||
        scheduling.sequence < existing.sequence ||
        (scheduling.sequence == existing.sequence &&
            scheduling.dtStamp.isBefore(existing.dtStamp))) {
      return MeetingRevisionDisposition.stale;
    }
    if (scheduling.sequence == existing.sequence &&
        scheduling.dtStamp.isAtSameMomentAs(existing.dtStamp)) {
      return sha256.convert(utf8.encode(existing.canonicalIcs)).toString() ==
              contentHash
          ? MeetingRevisionDisposition.duplicate
          : MeetingRevisionDisposition.stale;
    }
    return MeetingRevisionDisposition.applied;
  }

  Future<({MeetingRecord meeting, FanOutSendReport report})> _deliverOperation({
    required XmppDatabase database,
    required MeetingRecord meeting,
    required CalendarMethod method,
    required String operationId,
    required String ics,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
    String? quotedStanzaId,
    int? quotedDeltaMsgId,
  }) async {
    final visibleAddresses = <String, EmailRecipientIntent>{
      for (final recipient in visibleRecipients)
        normalizedAddressKeyOrEmpty(recipient.address): recipient,
    };
    if (!visibleAddresses.keys.toSet().containsAll(
      meeting.pendingRecipientAddresses,
    )) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    await database.upsertMeeting(meeting);
    final recipients = <EmailRecipientIntent>[
      for (final address in meeting.pendingRecipientAddresses)
        visibleAddresses[address]!,
    ];
    final FanOutSendReport attemptedReport;
    if (recipients.isEmpty) {
      attemptedReport = FanOutSendReport(
        shareId: operationId,
        statuses: const <FanOutRecipientStatus>[],
      );
    } else {
      attemptedReport = await _sendSchedulingMessage(
        meeting: meeting,
        method: method,
        operationId: operationId,
        ics: ics,
        visibleRecipients: recipients,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
        quotedStanzaId: quotedStanzaId,
        quotedDeltaMsgId: quotedDeltaMsgId,
      );
    }
    final attemptedStates = attemptedReport.statusesByTargetKey(recipients);
    final remainingAddresses = meeting.pendingRecipientAddresses
        .where(
          (address) =>
              attemptedStates[visibleAddresses[address]!.recipientKey] !=
              FanOutRecipientState.sent,
        )
        .toSet();
    final updatedMeeting = meeting.copyWith(
      pendingRecipientAddresses: remainingAddresses,
    );
    await database.upsertMeeting(updatedMeeting);
    final statusesByKey = <ComposerRecipientKey, FanOutRecipientStatus>{
      for (final status in attemptedReport.statuses)
        status.recipientKey: status,
    };
    final statuses = <FanOutRecipientStatus>[
      for (final recipient in visibleRecipients)
        statusesByKey[recipient.recipientKey] ??
            FanOutRecipientStatus(
              recipientKey: recipient.recipientKey,
              requestedTarget: FanOutRecipientTargetSnapshot.fromIntent(
                recipient,
              ),
              state:
                  meeting.pendingRecipientAddresses.contains(
                    normalizedAddressKeyOrEmpty(recipient.address),
                  )
                  ? attemptedStates[recipient.recipientKey] ??
                        FanOutRecipientState.failed
                  : FanOutRecipientState.sent,
            ),
    ];
    return (
      meeting: updatedMeeting,
      report: FanOutSendReport(
        shareId: attemptedReport.shareId,
        statuses: statuses,
      ),
    );
  }

  CalendarSchedulingMessage? _matchingPendingOperation({
    required MeetingRecord meeting,
    required CalendarMethod method,
    required List<EmailRecipientIntent> visibleRecipients,
    CalendarCancellationScope? cancellationScope,
    String? replyingAttendeeAddress,
    CalendarParticipantStatus? replyingAttendeeStatus,
    bool requireCanonicalMatch = false,
  }) {
    final operationId = meeting.operationId;
    final operationIcs = meeting.operationIcs;
    if (operationId == null ||
        operationId.isEmpty ||
        operationIcs == null ||
        operationIcs.isEmpty ||
        meeting.method != method ||
        (requireCanonicalMatch && operationIcs != meeting.canonicalIcs)) {
      return null;
    }
    final CalendarSchedulingMessage scheduling;
    try {
      scheduling = _codec.decodeScheduling(operationIcs);
    } on FormatException {
      return null;
    }
    if (scheduling.method != method ||
        scheduling.uid != meeting.key.uid ||
        scheduling.sequence != meeting.sequence ||
        !scheduling.dtStamp.isAtSameMomentAs(meeting.dtStamp) ||
        !sameBareAddress(
          scheduling.organizer.address,
          meeting.organizerAddress,
        ) ||
        scheduling.cancellationScope != cancellationScope) {
      return null;
    }
    final visibleAddresses = _validatedRecipients(visibleRecipients).toSet();
    final encodedAddresses = method.isReply
        ? <String>{normalizedAddressKeyOrEmpty(scheduling.organizer.address)}
        : scheduling.attendees
              .map((attendee) => normalizedAddressKeyOrEmpty(attendee.address))
              .toSet();
    if (visibleAddresses.length != encodedAddresses.length ||
        !visibleAddresses.containsAll(encodedAddresses)) {
      return null;
    }
    if (method.isReply &&
        (scheduling.attendees.length != 1 ||
            !sameBareAddress(
              scheduling.attendees.single.address,
              replyingAttendeeAddress,
            ) ||
            scheduling.attendees.single.status != replyingAttendeeStatus)) {
      return null;
    }
    return scheduling;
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

  void _validateMeetingModel(CalendarModel model) {
    if (model.tasks.length + model.dayEvents.length != 1) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final task = model.tasks.values.firstOrNull;
    if (task != null) {
      final start = task.scheduledTime;
      final end = task.effectiveEndDate;
      if (start == null || end == null || !end.isAfter(start)) {
        throw const MeetingSchedulingInvalidModelException();
      }
      return;
    }
    final event = model.dayEvents.values.single;
    if (event.normalizedEnd.isBefore(event.normalizedStart)) {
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

  List<CalendarAttendee> _attendeesFromParticipants(
    List<EmailRecipientIntent> visibleRecipients,
    List<MeetingParticipantRecord> participants,
  ) {
    _validatedRecipients(visibleRecipients);
    final participantsByAddress = <String, MeetingParticipantRecord>{
      for (final participant in participants)
        normalizedAddressKeyOrEmpty(participant.address): participant,
    };
    return visibleRecipients
        .map((recipient) {
          final participant =
              participantsByAddress[normalizedAddressKeyOrEmpty(
                recipient.address,
              )];
          return CalendarAttendee(
            address: normalizedAddressKeyOrEmpty(recipient.address),
            commonName: recipient.displayName.trim().isEmpty
                ? null
                : recipient.displayName.trim(),
            role:
                participant?.role ??
                CalendarParticipantRole.requiredParticipant,
            status:
                participant?.status ?? CalendarParticipantStatus.needsAction,
            rsvp: participant?.rsvp ?? true,
          );
        })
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
    final address = _emailService.addressForDeltaAccount(deltaAccountId);
    final normalized = normalizedAddressKey(address);
    return normalized == null || !isValidAddress(normalized)
        ? null
        : normalized;
  }

  MeetingDetails _meetingDetails(MeetingReadRecord record) {
    final scheduling = _decodeStoredRequest(record.meeting);
    final sourceRevision = record.revisions
        .where(
          (revision) =>
              revision.sourceStanzaId == record.meeting.sourceStanzaId,
        )
        .firstOrNull;
    return MeetingDetails(
      meeting: record.meeting,
      participants: record.participants,
      pendingRemovedAttendees: _pendingRemovedAttendees(record.meeting),
      scheduling: scheduling == null
          ? null
          : _schedulingWithParticipantStatuses(scheduling, record.participants),
      localAccountAddress: _localAddress(record.meeting.key.deltaAccountId),
      revisions: record.revisions,
      sourceRevision: sourceRevision,
    );
  }

  List<CalendarAttendee> _pendingRemovedAttendees(MeetingRecord meeting) {
    final operationIcs = meeting.operationIcs;
    if (meeting.operationId == null ||
        !meeting.method.isCancel ||
        operationIcs == null) {
      return const <CalendarAttendee>[];
    }
    try {
      final operation = _codec.decodeScheduling(operationIcs);
      return operation.isCancel
          ? List<CalendarAttendee>.unmodifiable(operation.attendees)
          : const <CalendarAttendee>[];
    } on FormatException {
      return const <CalendarAttendee>[];
    }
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
      cancellationScope: scheduling.cancellationScope,
      rawIcs: scheduling.rawIcs,
      model: model,
      recurrenceId: scheduling.recurrenceId,
      recurrenceRange: scheduling.recurrenceRange,
    );
  }

  CalendarSchedulingMessage? _decodeCanonicalRequest(MeetingRecord meeting) {
    try {
      final decoded = _codec.decodeScheduling(meeting.canonicalIcs);
      return decoded.isRequest ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  CalendarSchedulingMessage? _decodeStoredRequest(MeetingRecord meeting) {
    try {
      final decoded = _decodeCanonicalRequest(meeting);
      final canonicalModel = decoded?.model;
      if (decoded == null || canonicalModel == null) {
        return null;
      }
      final localModel = _modelWithReminders(
        _codec.localSchedulingProjection(canonicalModel),
        meeting.reminders,
      );
      final recurrenceId = decoded.recurrenceId;
      CalendarDateTime? localRecurrenceId = recurrenceId;
      if (recurrenceId != null &&
          !recurrenceId.isAllDay &&
          !recurrenceId.isFloating) {
        final resolvedRecurrence = _codec.resolveSchedulingDateTime(
          recurrenceId,
          canonicalModel.collection,
        );
        if (resolvedRecurrence == null) {
          return null;
        }
        localRecurrenceId = recurrenceId.copyWith(
          value: resolvedRecurrence.toLocal(),
        );
      }
      return CalendarSchedulingMessage(
        method: decoded.method,
        uid: decoded.uid,
        sequence: decoded.sequence,
        dtStamp: decoded.dtStamp,
        organizer: decoded.organizer,
        attendees: decoded.attendees,
        cancellationScope: decoded.cancellationScope,
        rawIcs: decoded.rawIcs,
        model: localModel,
        recurrenceId: localRecurrenceId,
        recurrenceRange: decoded.recurrenceRange,
      );
    } on FormatException {
      return null;
    }
  }

  ReminderPreferences? _meetingReminders(CalendarModel? model) {
    return model?.tasks.values.firstOrNull?.reminders ??
        model?.dayEvents.values.firstOrNull?.reminders;
  }

  CalendarModel _modelWithReminders(
    CalendarModel model,
    ReminderPreferences? reminders,
  ) {
    final task = model.tasks.values.firstOrNull;
    if (task != null) {
      final updatedTask = task.copyWith(reminders: reminders);
      final updated = model.copyWith(
        tasks: <String, CalendarTask>{updatedTask.id: updatedTask},
      );
      return updated.copyWith(checksum: updated.calculateChecksum());
    }
    final event = model.dayEvents.values.firstOrNull;
    if (event == null) {
      return model;
    }
    final updatedEvent = event.copyWith(reminders: reminders);
    final updated = model.copyWith(
      dayEvents: <String, DayEvent>{updatedEvent.id: updatedEvent},
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }

  String _recurrenceKey(
    CalendarDateTime? recurrenceId,
    CalendarCollection? collection,
  ) {
    if (recurrenceId == null) {
      return '';
    }
    return _codec.schedulingRecurrenceIdentity(recurrenceId, collection) ??
        (throw const FormatException('Unsupported recurrence time zone'));
  }

  Future<({MeetingKey key, MeetingRecord? series, bool recurrenceResolvable})>
  _meetingIdentity({
    required XmppDatabase database,
    required int deltaAccountId,
    required CalendarSchedulingMessage scheduling,
  }) async {
    final seriesKey = MeetingKey.create(
      deltaAccountId: deltaAccountId,
      uid: scheduling.uid,
    );
    if (scheduling.recurrenceId == null) {
      return (key: seriesKey, series: null, recurrenceResolvable: true);
    }
    final series = await database.getMeeting(seriesKey.value);
    final collection =
        scheduling.model?.collection ??
        (series == null
            ? null
            : _decodeCanonicalRequest(series)?.model?.collection);
    final recurrenceIdentity = _codec.schedulingRecurrenceIdentity(
      scheduling.recurrenceId,
      collection,
    );
    return (
      key: MeetingKey.create(
        deltaAccountId: deltaAccountId,
        uid: scheduling.uid,
        recurrenceId:
            recurrenceIdentity ??
            'unresolved:${sha256.convert(utf8.encode(jsonEncode(scheduling.recurrenceId!.toJson())))}',
      ),
      series: series,
      recurrenceResolvable: recurrenceIdentity != null,
    );
  }
}
