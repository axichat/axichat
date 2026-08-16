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
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_recipient_status.dart';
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
  final AsyncQueue _outboundQueue = AsyncQueue();

  int? get activeDeltaAccountId => _emailService.activeDeltaAccountId;

  Stream<EmailCalendarAttachmentMessage> get incomingCalendarAttachments =>
      _emailService.calendarAttachmentMessages;

  Stream<void> get emailReadyTransitions => _emailService.readyTransitionStream;

  Stream<List<MeetingDetails>> watchMeetingPageDetails() {
    return _databaseBuilder()
        .asStream()
        .asyncExpand((database) => database.watchMeetingPageDetails())
        .map((records) => records.map(_meetingDetails).toList(growable: false));
  }

  Stream<Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>>
  watchMeetingSources() {
    return _databaseBuilder()
        .asStream()
        .asyncExpand((database) => database.watchMeetingSourceDetails())
        .map(
          (records) =>
              <({int deltaAccountId, String stanzaId}), List<MeetingDetails>>{
                for (final entry in records.entries)
                  entry.key: entry.value
                      .map(_meetingDetails)
                      .toList(growable: false),
              },
        );
  }

  Stream<Map<String, List<MeetingDetails>>> watchScheduledMeetings() {
    return _databaseBuilder()
        .asStream()
        .asyncExpand((database) => database.watchScheduledMeetingDetails())
        .map(
          (records) => <String, List<MeetingDetails>>{
            for (final entry in records.entries)
              entry.key: entry.value
                  .map(_meetingDetails)
                  .toList(growable: false),
          },
        );
  }

  Stream<List<MeetingDetails>> watchPendingCalendarMutations() async* {
    final database = await _databaseBuilder();
    yield* database.watchPendingMeetingCalendarMutations().map(
      (records) => records.map(_meetingDetails).toList(growable: false),
    );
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
        break;
      }
    }
    return true;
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
    final operationId = meeting.operationId;
    if (operationId != null && meeting.operationIcs == scheduling.rawIcs) {
      final deliveries = await database.getMeetingDeliveries(meeting.key.value);
      if (deliveries.any(
        (delivery) =>
            delivery.operationId == operationId &&
            delivery.method == scheduling.method &&
            delivery.sequence == scheduling.sequence,
      )) {
        return true;
      }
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
    await database.applyMeetingRevision(
      meeting: MeetingRecord(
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
        localProjectionIcs: _updatedLocalProjectionIcs(
          existing: existing,
          scheduling: scheduling,
        ),
        calendarAction: MeetingCalendarAction.upsert,
        itemOrigin: existing?.itemOrigin ?? MeetingItemOrigin.generated,
        projectionRevision: (existing?.projectionRevision ?? 0) + 1,
        appliedProjectionRevision: existing?.appliedProjectionRevision ?? 0,
        scheduledItemId: existing?.scheduledItemId ?? key.value,
        sourceStanzaId: message.stanzaID,
        sourceDeltaMsgId: message.deltaMsgId,
        sourceChatJid: message.chatJid,
        warnings: existing?.warnings ?? const <CalendarSchedulingWarning>{},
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
    final calendarAction = switch (status) {
      CalendarParticipantStatus.accepted ||
      CalendarParticipantStatus.tentative => MeetingCalendarAction.upsert,
      CalendarParticipantStatus.declined
          when existing.lifecycle.isScheduled &&
              existing.itemOrigin == MeetingItemOrigin.generated =>
        MeetingCalendarAction.remove,
      _ => MeetingCalendarAction.none,
    };
    await database.applyMeetingRevision(
      meeting: MeetingRecord(
        key: existing.key,
        organizerAddress: existing.organizerAddress,
        role: existing.role,
        lifecycle: lifecycle,
        responseStatus: status,
        method: stored.method,
        sequence: existing.sequence,
        dtStamp: stored.dtStamp,
        canonicalIcs: existing.canonicalIcs,
        localProjectionIcs: existing.localProjectionIcs,
        calendarAction: calendarAction,
        itemOrigin: existing.itemOrigin,
        projectionRevision: calendarAction.mutatesCalendar
            ? existing.projectionRevision + 1
            : existing.projectionRevision,
        appliedProjectionRevision: existing.appliedProjectionRevision,
        scheduledItemId: existing.scheduledItemId,
        sourceStanzaId: existing.sourceStanzaId,
        sourceDeltaMsgId: existing.sourceDeltaMsgId,
        sourceChatJid: existing.sourceChatJid,
        warnings: existing.warnings,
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
    final calendarAction = existing.lifecycle.isScheduled
        ? existing.itemOrigin == MeetingItemOrigin.generated
              ? MeetingCalendarAction.remove
              : MeetingCalendarAction.markCancelled
        : MeetingCalendarAction.none;
    await database.applyMeetingRevision(
      meeting: MeetingRecord(
        key: key,
        organizerAddress: existing.organizerAddress,
        role: MeetingRole.organizer,
        lifecycle: MeetingLifecycle.cancelled,
        responseStatus: existing.responseStatus,
        method: CalendarMethod.cancel,
        sequence: scheduling.sequence,
        dtStamp: scheduling.dtStamp.toUtc(),
        canonicalIcs: _canonicalRequestForCancellation(
          existing: existing,
          scheduling: scheduling,
        ),
        localProjectionIcs: existing.localProjectionIcs,
        calendarAction: calendarAction,
        itemOrigin: existing.itemOrigin,
        projectionRevision: calendarAction.mutatesCalendar
            ? existing.projectionRevision + 1
            : existing.projectionRevision,
        appliedProjectionRevision: existing.appliedProjectionRevision,
        scheduledItemId: existing.scheduledItemId,
        sourceStanzaId: message.stanzaID,
        sourceDeltaMsgId: message.deltaMsgId,
        sourceChatJid: message.chatJid,
        warnings: existing.warnings,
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
    required MeetingItemOrigin itemOrigin,
    required String subject,
    required String body,
    CalendarTask? dormantTask,
    String? existingMeetingKey,
    String? htmlBody,
  }) async {
    ({String meetingKey, FanOutSendReport report})? result;
    await _outboundQueue.run(() async {
      final deltaAccountId = activeDeltaAccountId;
      if (deltaAccountId == null) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
      final meeting = await _saveDraft(
        deltaAccountId: deltaAccountId,
        model: model,
        visibleRecipients: visibleRecipients,
        itemOrigin: itemOrigin,
        dormantTask: dormantTask,
        existingMeetingKey: existingMeetingKey,
      );
      result = (
        meetingKey: meeting.key.value,
        report: await _sendStoredRequest(
          meetingKey: meeting.key.value,
          visibleRecipients: visibleRecipients,
          subject: subject,
          body: body,
          htmlBody: htmlBody,
        ),
      );
    });
    return result!;
  }

  Future<({String meetingKey, FanOutSendReport report})> sendUpdate({
    required String meetingKey,
    required CalendarModel model,
    required List<EmailRecipientIntent> visibleRecipients,
    required List<EmailRecipientIntent> visibleRemovedRecipients,
    required String subject,
    required String body,
    CalendarTask? dormantTask,
    String? htmlBody,
  }) async {
    ({String meetingKey, FanOutSendReport report})? result;
    await _outboundQueue.run(() async {
      _validateMeetingModel(model);
      final database = await _databaseBuilder();
      var meeting = await database.getMeeting(meetingKey);
      if (meeting == null || !meeting.role.canManage) {
        throw const MeetingSchedulingNotFoundException();
      }
      if (_scheduledItemId(model) != meeting.scheduledItemId) {
        throw const MeetingSchedulingInvalidModelException();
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
      var retryingRequest =
          meeting.operationId != null && meeting.method.isRequest;
      Set<String> sentCancellationAddresses = const <String>{};
      if (retryingRequest) {
        sentCancellationAddresses =
            (await database.getMeetingDeliveries(meetingKey))
                .where(
                  (delivery) =>
                      delivery.method.isCancel &&
                      delivery.sequence == meeting!.sequence &&
                      delivery.state == MeetingDeliveryState.sent,
                )
                .map((delivery) => delivery.recipientAddress)
                .toSet();
        retryingRequest =
            previousAddresses.length == activeAddresses.length &&
            previousAddresses.containsAll(activeAddresses) &&
            sentCancellationAddresses.containsAll(removedAddresses);
      }
      var statuses = <FanOutRecipientStatus>[];
      if (retryingRequest) {
        statuses = <FanOutRecipientStatus>[
          for (final recipient in visibleRemovedRecipients)
            FanOutRecipientStatus(
              recipientKey: recipient.recipientKey,
              requestedTarget: FanOutRecipientTargetSnapshot.fromIntent(
                recipient,
              ),
              state: FanOutRecipientState.sent,
            ),
        ];
      } else if (previousAddresses.difference(activeAddresses).length !=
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
          result = (
            meetingKey: meetingKey,
            report: FanOutSendReport(
              shareId: cancellationReport.shareId,
              statuses: statuses,
            ),
          );
          return;
        }
        meeting =
            await database.getMeeting(meetingKey) ??
            (throw const MeetingSchedulingNotFoundException());
      }

      final draft = await _saveDraft(
        deltaAccountId: meeting.key.deltaAccountId,
        model: model,
        visibleRecipients: visibleRecipients,
        itemOrigin: meeting.itemOrigin,
        dormantTask: dormantTask,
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
      result = (
        meetingKey: meetingKey,
        report: FanOutSendReport(
          shareId: requestReport.shareId,
          statuses: statuses,
        ),
      );
    });
    return result!;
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
    final retrying = meeting.operationId != null && meeting.method.isCancel;
    final operationId = retrying ? meeting.operationId! : const Uuid().v4();
    final sequence = retrying ? meeting.sequence : meeting.sequence + 1;
    final now = retrying ? meeting.dtStamp : _now().toUtc();
    final attendees = _attendeesFromVisibleRecipients(visibleRemovedRecipients);
    final ics = retrying
        ? meeting.operationIcs ??
              (throw const MeetingSchedulingNotFoundException())
        : _codec.encodeScheduling(
            method: CalendarMethod.cancel,
            cancellationScope: CalendarCancellationScope.attendeeRemoval,
            uid: meeting.key.uid,
            sequence: sequence,
            dtStamp: now,
            organizer: CalendarOrganizer(address: meeting.organizerAddress),
            attendees: attendees,
            recurrenceId: stored.recurrenceId,
            recurrenceRange: stored.recurrenceRange,
          );
    if (retrying) {
      final pending = _codec.decodeScheduling(ics);
      final pendingAddresses = pending.attendees
          .map((attendee) => normalizedAddressKeyOrEmpty(attendee.address))
          .toSet();
      final visibleAddresses = visibleRemovedRecipients
          .map((recipient) => normalizedAddressKeyOrEmpty(recipient.address))
          .toSet();
      if (pendingAddresses.length != visibleAddresses.length ||
          !pendingAddresses.containsAll(visibleAddresses)) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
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
      localProjectionIcs: meeting.localProjectionIcs,
      calendarAction: meeting.calendarAction,
      itemOrigin: meeting.itemOrigin,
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
    final recipientsToSend = retrying
        ? await _remainingDeliveryRecipients(
            database: database,
            meeting: pendingMeeting,
            visibleRecipients: visibleRemovedRecipients,
          )
        : visibleRemovedRecipients;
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
    final combinedReport = retrying
        ? await _reportIncludingCompletedRecipients(
            database: database,
            meeting: pendingMeeting,
            visibleRecipients: visibleRemovedRecipients,
            report: report,
          )
        : report;
    if (!combinedReport.hasFailures) {
      await database.upsertMeeting(
        MeetingRecord(
          key: meeting.key,
          organizerAddress: meeting.organizerAddress,
          role: meeting.role,
          lifecycle: meeting.lifecycle,
          responseStatus: meeting.responseStatus,
          method: CalendarMethod.request,
          sequence: sequence,
          dtStamp: now,
          canonicalIcs: meeting.canonicalIcs,
          localProjectionIcs: meeting.localProjectionIcs,
          calendarAction: meeting.calendarAction,
          itemOrigin: meeting.itemOrigin,
          projectionRevision: meeting.projectionRevision,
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
    }
    return combinedReport;
  }

  Future<List<EmailRecipientIntent>> _remainingDeliveryRecipients({
    required XmppDatabase database,
    required MeetingRecord meeting,
    required List<EmailRecipientIntent> visibleRecipients,
  }) async {
    final sentAddresses =
        (await database.getMeetingDeliveries(meeting.key.value))
            .where(
              (delivery) =>
                  delivery.operationId == meeting.operationId &&
                  delivery.method == meeting.method &&
                  delivery.sequence == meeting.sequence &&
                  delivery.state == MeetingDeliveryState.sent,
            )
            .map((delivery) => delivery.recipientAddress)
            .toSet();
    return visibleRecipients
        .where(
          (recipient) => !sentAddresses.contains(
            normalizedAddressKeyOrEmpty(recipient.address),
          ),
        )
        .toList(growable: false);
  }

  Future<FanOutSendReport> _reportIncludingCompletedRecipients({
    required XmppDatabase database,
    required MeetingRecord meeting,
    required List<EmailRecipientIntent> visibleRecipients,
    required FanOutSendReport report,
  }) async {
    final completedAddresses =
        (await database.getMeetingDeliveries(meeting.key.value))
            .where(
              (delivery) =>
                  delivery.operationId == meeting.operationId &&
                  delivery.method == meeting.method &&
                  delivery.sequence == meeting.sequence &&
                  delivery.state == MeetingDeliveryState.sent,
            )
            .map((delivery) => delivery.recipientAddress)
            .toSet();
    final reportedAddresses = report.statuses
        .map((status) => status.requestedTarget.address)
        .map(normalizedAddressKeyOrEmpty)
        .toSet();
    return FanOutSendReport(
      shareId: report.shareId,
      statuses: <FanOutRecipientStatus>[
        ...report.statuses,
        for (final recipient in visibleRecipients)
          if (completedAddresses.contains(
                normalizedAddressKeyOrEmpty(recipient.address),
              ) &&
              !reportedAddresses.contains(
                normalizedAddressKeyOrEmpty(recipient.address),
              ))
            FanOutRecipientStatus(
              recipientKey: recipient.recipientKey,
              requestedTarget: FanOutRecipientTargetSnapshot.fromIntent(
                recipient,
              ),
              state: FanOutRecipientState.sent,
            ),
      ],
    );
  }

  Future<MeetingRecord> _saveDraft({
    required int deltaAccountId,
    required CalendarModel model,
    required List<EmailRecipientIntent> visibleRecipients,
    required MeetingItemOrigin itemOrigin,
    CalendarTask? dormantTask,
    String? existingMeetingKey,
    CalendarDateTime? recurrenceId,
    RecurrenceRange? recurrenceRange,
  }) async {
    _validateMeetingModel(model);
    _validatedRecipients(visibleRecipients);
    final canonicalModel = _codec.withSchedulingTimeZoneDefinition(model);
    if (!_codec.schedulingTimeZoneIsResolvable(canonicalModel)) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final organizerAddress = _requiredLocalAddress(deltaAccountId);
    final database = await _databaseBuilder();
    final scheduledItemId = _scheduledItemId(canonicalModel)!;
    var existing = existingMeetingKey == null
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
        _materialFingerprint(
              _decodeCanonicalRequest(existing),
              includeAttendees: false,
            ) ==
            _materialFingerprint(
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
          _materialFingerprint(_decodeCanonicalRequest(existing)) ==
              _materialFingerprint(candidate)) {
        return existing;
      }
      final sentDuringOperation =
          (await database.getMeetingDeliveries(existing.key.value)).any(
            (delivery) =>
                delivery.operationId == existing!.operationId &&
                delivery.state == MeetingDeliveryState.sent,
          );
      existing = MeetingRecord(
        key: existing.key,
        organizerAddress: existing.organizerAddress,
        role: existing.role,
        lifecycle: sentDuringOperation
            ? MeetingLifecycle.scheduled
            : MeetingLifecycle.draft,
        responseStatus: existing.responseStatus,
        method: CalendarMethod.request,
        sequence: existing.sequence,
        dtStamp: existing.dtStamp,
        canonicalIcs: existing.canonicalIcs,
        localProjectionIcs: existing.localProjectionIcs,
        calendarAction: existing.calendarAction,
        itemOrigin: existing.itemOrigin,
        projectionRevision: existing.projectionRevision,
        appliedProjectionRevision: existing.appliedProjectionRevision,
        scheduledItemId: existing.scheduledItemId,
        sourceStanzaId: existing.sourceStanzaId,
        sourceDeltaMsgId: existing.sourceDeltaMsgId,
        sourceChatJid: existing.sourceChatJid,
        warnings: existing.warnings,
        updatedAt: now,
      );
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
      localProjectionIcs: _codec.encodeLocalProjection(
        _codec.localSchedulingProjection(canonicalModel),
        dormantTask:
            dormantTask ??
            (existing == null
                ? null
                : _codec.decodeLocalProjectionDormantTask(
                    existing.localProjectionIcs,
                  )),
      ),
      calendarAction: existing?.calendarAction ?? MeetingCalendarAction.none,
      itemOrigin: existing?.itemOrigin ?? itemOrigin,
      projectionRevision: existing?.projectionRevision ?? 0,
      appliedProjectionRevision: existing?.appliedProjectionRevision ?? 0,
      scheduledItemId: existing?.scheduledItemId ?? scheduledItemId,
      sourceStanzaId: existing?.sourceStanzaId,
      sourceDeltaMsgId: existing?.sourceDeltaMsgId,
      sourceChatJid: existing?.sourceChatJid,
      operationIcs: null,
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

  Future<FanOutSendReport> _sendStoredRequest({
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
    bool revisionAlreadyAdvanced = false,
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
    final retryRecipients = await _retryRecipients(
      database: database,
      meeting: meeting,
      method: CalendarMethod.request,
      visibleRecipients: visibleRecipients,
    );
    final sequence = retryRecipients != null
        ? meeting.sequence
        : meeting.lifecycle == MeetingLifecycle.draft || revisionAlreadyAdvanced
        ? meeting.sequence
        : meeting.sequence + 1;
    final operationId = retryRecipients != null
        ? meeting.operationId!
        : const Uuid().v4();
    final now = retryRecipients != null ? meeting.dtStamp : _now().toUtc();
    final attendees = _attendeesFromParticipants(
      visibleRecipients,
      await database.getMeetingParticipants(meeting.key.value),
    );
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
      localProjectionIcs: meeting.localProjectionIcs,
      calendarAction: meeting.calendarAction,
      itemOrigin: meeting.itemOrigin,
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
    final combinedReport = retryRecipients == null
        ? report
        : await _reportIncludingCompletedRecipients(
            database: database,
            meeting: pendingMeeting,
            visibleRecipients: visibleRecipients,
            report: report,
          );
    if (!combinedReport.hasFailures) {
      await database.upsertMeeting(
        MeetingRecord(
          key: meeting.key,
          organizerAddress: organizerAddress,
          role: MeetingRole.organizer,
          lifecycle: MeetingLifecycle.scheduled,
          responseStatus: CalendarParticipantStatus.accepted,
          method: CalendarMethod.request,
          sequence: sequence,
          dtStamp: now,
          canonicalIcs: ics,
          localProjectionIcs: meeting.localProjectionIcs,
          calendarAction: MeetingCalendarAction.upsert,
          itemOrigin: meeting.itemOrigin,
          projectionRevision: meeting.projectionRevision + 1,
          appliedProjectionRevision: meeting.appliedProjectionRevision,
          scheduledItemId: meeting.scheduledItemId,
          operationId: null,
          updatedAt: now,
        ),
      );
    }
    return combinedReport;
  }

  Future<FanOutSendReport> respond({
    required String meetingKey,
    required CalendarParticipantStatus status,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    FanOutSendReport? result;
    await _outboundQueue.run(() async {
      result = await _respond(
        meetingKey: meetingKey,
        status: status,
        visibleRecipients: visibleRecipients,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
      );
    });
    return result!;
  }

  Future<FanOutSendReport> _respond({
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
      localProjectionIcs: meeting.localProjectionIcs,
      calendarAction: meeting.calendarAction,
      itemOrigin: meeting.itemOrigin,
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
    final combinedReport = retryRecipients == null
        ? report
        : await _reportIncludingCompletedRecipients(
            database: database,
            meeting: pendingMeeting,
            visibleRecipients: visibleRecipients,
            report: report,
          );
    if (!combinedReport.hasFailures) {
      final lifecycle = switch (status) {
        CalendarParticipantStatus.accepted => MeetingLifecycle.accepted,
        CalendarParticipantStatus.tentative => MeetingLifecycle.tentative,
        CalendarParticipantStatus.declined => MeetingLifecycle.declined,
        _ => throw const MeetingSchedulingInvalidResponseException(),
      };
      final calendarAction = switch (status) {
        CalendarParticipantStatus.accepted ||
        CalendarParticipantStatus.tentative => MeetingCalendarAction.upsert,
        CalendarParticipantStatus.declined
            when meeting.lifecycle.isScheduled &&
                meeting.itemOrigin == MeetingItemOrigin.generated =>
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
          localProjectionIcs: meeting.localProjectionIcs,
          calendarAction: calendarAction,
          itemOrigin: meeting.itemOrigin,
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
    return combinedReport;
  }

  Future<FanOutSendReport> cancel({
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    FanOutSendReport? result;
    await _outboundQueue.run(() async {
      result = await _cancel(
        meetingKey: meetingKey,
        visibleRecipients: visibleRecipients,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
      );
    });
    return result!;
  }

  Future<FanOutSendReport> _cancel({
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
        ? _attendeesFromParticipants(
            visibleRecipients,
            await database.getMeetingParticipants(meetingKey),
          )
        : null;
    final ics = retryRecipients != null
        ? meeting.operationIcs ??
              (throw const MeetingSchedulingNotFoundException())
        : _codec.encodeScheduling(
            method: CalendarMethod.cancel,
            cancellationScope: CalendarCancellationScope.entireEvent,
            uid: meeting.key.uid,
            sequence: sequence,
            dtStamp: now,
            organizer: CalendarOrganizer(address: organizerAddress),
            attendees: attendees!,
            recurrenceId: stored.recurrenceId,
            recurrenceRange: stored.recurrenceRange,
          );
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
      localProjectionIcs: meeting.localProjectionIcs,
      calendarAction: meeting.calendarAction,
      itemOrigin: meeting.itemOrigin,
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
    final combinedReport = retryRecipients == null
        ? report
        : await _reportIncludingCompletedRecipients(
            database: database,
            meeting: pendingMeeting,
            visibleRecipients: visibleRecipients,
            report: report,
          );
    if (!combinedReport.hasFailures) {
      final calendarAction = meeting.itemOrigin == MeetingItemOrigin.generated
          ? MeetingCalendarAction.remove
          : MeetingCalendarAction.markCancelled;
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
          localProjectionIcs: meeting.localProjectionIcs,
          calendarAction: calendarAction,
          itemOrigin: meeting.itemOrigin,
          projectionRevision: calendarAction.mutatesCalendar
              ? meeting.projectionRevision + 1
              : meeting.projectionRevision,
          appliedProjectionRevision: meeting.appliedProjectionRevision,
          scheduledItemId: meeting.scheduledItemId,
          operationId: null,
          warnings: meeting.warnings,
          updatedAt: now,
        ),
      );
    }
    return combinedReport;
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
        _materialFingerprint(_decodeCanonicalRequest(existing)) !=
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
      localProjectionIcs: _updatedLocalProjectionIcs(
        existing: existing,
        scheduling: scheduling,
      ),
      calendarAction: calendarAction,
      itemOrigin: existing?.itemOrigin ?? MeetingItemOrigin.generated,
      projectionRevision: projectionRevision,
      appliedProjectionRevision: existing?.appliedProjectionRevision ?? 0,
      scheduledItemId:
          existing?.scheduledItemId ??
          (role.canManage ? _scheduledItemId(scheduling.model) : key.value),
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
    final calendarAction = targetMeeting.lifecycle == MeetingLifecycle.draft
        ? targetMeeting.calendarAction
        : MeetingCalendarAction.upsert;
    await database.applyMeetingRevision(
      meeting: stale || duplicate
          ? null
          : MeetingRecord(
              key: targetMeeting.key,
              organizerAddress: targetMeeting.organizerAddress,
              role: targetMeeting.role,
              lifecycle: targetMeeting.lifecycle,
              responseStatus: targetMeeting.responseStatus,
              method: targetMeeting.method,
              sequence: targetMeeting.sequence,
              dtStamp: targetMeeting.dtStamp,
              canonicalIcs: targetMeeting.canonicalIcs,
              localProjectionIcs: targetMeeting.localProjectionIcs,
              calendarAction: calendarAction,
              itemOrigin: targetMeeting.itemOrigin,
              projectionRevision: calendarAction.mutatesCalendar
                  ? targetMeeting.projectionRevision + 1
                  : targetMeeting.projectionRevision,
              appliedProjectionRevision:
                  targetMeeting.appliedProjectionRevision,
              scheduledItemId: targetMeeting.scheduledItemId,
              sourceStanzaId: targetMeeting.sourceStanzaId,
              sourceDeltaMsgId: targetMeeting.sourceDeltaMsgId,
              sourceChatJid: targetMeeting.sourceChatJid,
              operationId: targetMeeting.operationId,
              operationIcs: targetMeeting.operationIcs,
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
    final calendarAction =
        existing.lifecycle.isScheduled &&
            existing.itemOrigin == MeetingItemOrigin.generated
        ? MeetingCalendarAction.remove
        : existing.lifecycle.isScheduled
        ? MeetingCalendarAction.markCancelled
        : MeetingCalendarAction.none;
    await database.applyMeetingRevision(
      meeting: disposition == MeetingRevisionDisposition.applied
          ? MeetingRecord(
              key: key,
              organizerAddress: normalizedAddressKeyOrEmpty(
                scheduling.organizer.address,
              ),
              role: existing.role,
              lifecycle: MeetingLifecycle.cancelled,
              responseStatus: existing.responseStatus,
              method: CalendarMethod.cancel,
              sequence: scheduling.sequence,
              dtStamp: scheduling.dtStamp.toUtc(),
              canonicalIcs: _canonicalRequestForCancellation(
                existing: existing,
                scheduling: scheduling,
              ),
              localProjectionIcs: existing.localProjectionIcs,
              calendarAction: calendarAction,
              itemOrigin: existing.itemOrigin,
              projectionRevision: calendarAction.mutatesCalendar
                  ? existing.projectionRevision + 1
                  : existing.projectionRevision,
              appliedProjectionRevision: existing.appliedProjectionRevision,
              scheduledItemId: existing.scheduledItemId,
              sourceStanzaId: message.stanzaID,
              sourceDeltaMsgId: message.deltaMsgId,
              sourceChatJid: message.chatJid,
              warnings: <CalendarSchedulingWarning>{
                ...existing.warnings,
                ...warnings,
              },
              updatedAt: receivedAt,
            )
          : inheritedFromSeries
          ? _inheritedOccurrenceMeeting(
              key: key,
              series: existing,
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
      localProjectionIcs: scheduling.rawIcs,
      calendarAction: MeetingCalendarAction.none,
      itemOrigin: MeetingItemOrigin.generated,
      projectionRevision: 0,
      appliedProjectionRevision: 0,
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
      localProjectionIcs: series.localProjectionIcs,
      calendarAction: MeetingCalendarAction.none,
      itemOrigin: series.itemOrigin,
      projectionRevision: 0,
      appliedProjectionRevision: 0,
      scheduledItemId: series.scheduledItemId,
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
      return null;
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
    final canonicalScheduling = _decodeCanonicalRequest(record.meeting);
    return MeetingDetails(
      meeting: record.meeting,
      participants: record.participants,
      deliveries: record.deliveries,
      pendingRemovedAttendees: _pendingRemovedAttendees(record.meeting),
      scheduling: scheduling == null
          ? null
          : _schedulingWithParticipantStatuses(scheduling, record.participants),
      canonicalScheduling: canonicalScheduling,
      localAccountAddress: _localAddress(record.meeting.key.deltaAccountId),
      sourceRevision: record.sourceRevision,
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
      final localModel =
          meeting.localProjectionIcs.isEmpty ||
              meeting.localProjectionIcs == meeting.canonicalIcs
          ? _codec.localSchedulingProjection(canonicalModel)
          : _codec.decodeLocalProjection(meeting.localProjectionIcs);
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

  String _updatedLocalProjectionIcs({
    required MeetingRecord? existing,
    required CalendarSchedulingMessage scheduling,
  }) {
    final incomingCanonicalModel = scheduling.model;
    try {
      if (incomingCanonicalModel == null) {
        return existing?.localProjectionIcs ?? scheduling.rawIcs;
      }
      final incomingModel = _codec.localSchedulingProjection(
        incomingCanonicalModel,
      );
      if (existing == null || existing.localProjectionIcs.isEmpty) {
        return _codec.encodeLocalProjection(incomingModel);
      }
      final localModel = _codec.decodeLocalProjection(
        existing.localProjectionIcs,
      );
      final dormantTask = _codec.decodeLocalProjectionDormantTask(
        existing.localProjectionIcs,
      );
      final incomingTask = incomingModel.tasks.values.firstOrNull;
      final localTask = localModel.tasks.values.firstOrNull;
      final localDayEvent = localModel.dayEvents.values.firstOrNull;
      if (incomingTask != null) {
        final occurrenceOverrides = <String, TaskOccurrenceOverride>{
          for (final entry in incomingTask.occurrenceOverrides.entries)
            entry.key: _updatedLocalOccurrenceOverride(
              incoming: entry.value,
              local: localTask?.occurrenceOverrides[entry.key],
            ),
        };
        final mergedTask = incomingTask.copyWith(
          priority: localTask?.priority,
          isCompleted: localTask?.isCompleted ?? false,
          deadline: localTask?.deadline,
          checklist: localTask?.checklist ?? const <TaskChecklistItem>[],
          reminders: localTask?.reminders ?? localDayEvent?.reminders,
          occurrenceOverrides: occurrenceOverrides,
          icsMeta: _updatedLocalIcsMeta(
            incoming: incomingTask.icsMeta,
            local: localTask?.icsMeta ?? localDayEvent?.icsMeta,
          ),
        );
        final updated = incomingModel.copyWith(
          tasks: <String, CalendarTask>{mergedTask.id: mergedTask},
          criticalPaths: localModel.criticalPaths,
          deletedCriticalPathIds: localModel.deletedCriticalPathIds,
        );
        return _codec.encodeLocalProjection(
          updated.copyWith(checksum: updated.calculateChecksum()),
          dormantTask: dormantTask,
        );
      }
      final incomingDayEvent = incomingModel.dayEvents.values.firstOrNull;
      if (incomingDayEvent != null) {
        final mergedDayEvent = incomingDayEvent.copyWith(
          reminders: localDayEvent?.reminders ?? localTask?.reminders,
          icsMeta: _updatedLocalIcsMeta(
            incoming: incomingDayEvent.icsMeta,
            local: localDayEvent?.icsMeta ?? localTask?.icsMeta,
          ),
        );
        final updated = incomingModel.copyWith(
          dayEvents: <String, DayEvent>{mergedDayEvent.id: mergedDayEvent},
        );
        return _codec.encodeLocalProjection(
          updated.copyWith(checksum: updated.calculateChecksum()),
          dormantTask: dormantTask,
        );
      }
    } on FormatException {
      if (incomingCanonicalModel == null) {
        return scheduling.rawIcs;
      }
      return _codec.encodeLocalProjection(
        _codec.localSchedulingProjection(incomingCanonicalModel),
      );
    }
    return scheduling.rawIcs;
  }

  TaskOccurrenceOverride _updatedLocalOccurrenceOverride({
    required TaskOccurrenceOverride incoming,
    required TaskOccurrenceOverride? local,
  }) {
    if (local == null) {
      return incoming;
    }
    return incoming.copyWith(
      priority: local.priority,
      isCompleted: local.isCompleted,
      checklist: local.checklist,
      rawProperties: local.rawProperties,
      rawComponents: local.rawComponents,
    );
  }

  CalendarIcsMeta? _updatedLocalIcsMeta({
    required CalendarIcsMeta? incoming,
    required CalendarIcsMeta? local,
  }) {
    if (local == null) {
      return incoming;
    }
    return (incoming ?? const CalendarIcsMeta()).copyWith(
      categories: local.categories,
      geo: local.geo,
      attachments: local.attachments,
      alarms: local.alarms,
      axi: local.axi,
      rawProperties: local.rawProperties,
      rawComponents: local.rawComponents,
    );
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

  String _materialFingerprint(
    CalendarSchedulingMessage? scheduling, {
    bool includeAttendees = true,
  }) {
    if (scheduling?.model == null) {
      return '';
    }
    final canonicalModel = scheduling!.model!;
    final model = _codec.localSchedulingProjection(canonicalModel);
    final CalendarTask? task = model.tasks.values.firstOrNull;
    final DayEvent? dayEvent = model.dayEvents.values.firstOrNull;
    final payload = <String, Object?>{
      'recurrenceId': _codec.schedulingRecurrenceIdentity(
        scheduling.recurrenceId,
        canonicalModel.collection,
      ),
      'recurrenceRange': scheduling.recurrenceRange?.icsValue,
      if (includeAttendees)
        'attendees':
            scheduling.attendees
                .map(
                  (attendee) => normalizedAddressKeyOrEmpty(attendee.address),
                )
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
