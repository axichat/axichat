// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_scheduling_service.dart';

extension _MeetingSchedulingDelivery on MeetingSchedulingService {
  Future<FanOutSendReport> _sendSchedulingMessage({
    required MeetingRecord meeting,
    required CalendarMethod method,
    required int sequence,
    required String operationId,
    required String ics,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
    String? quotedStanzaId,
    int? quotedDeltaMsgId,
  }) async {
    final database = await _databaseBuilder();
    final recipients = _recipientsForAccount(
      meeting.key.deltaAccountId,
      visibleRecipients,
    );
    final now = _now().toUtc();
    for (final recipient in recipients) {
      await database.upsertMeetingDelivery(
        _delivery(
          meetingKey: meeting.key.value,
          operationId: operationId,
          method: method,
          sequence: sequence,
          recipientAddress: recipient.address,
          state: MeetingDeliveryState.pending,
          updatedAt: now,
        ),
      );
    }
    Directory? directory;
    File? file;
    try {
      final resolvedDirectory = await _tempDirectoryBuilder(operationId);
      directory = resolvedDirectory;
      final resolvedFile = File(
        p.join(
          resolvedDirectory.path,
          'meeting-${method.icsValue.toLowerCase()}.ics',
        ),
      );
      file = resolvedFile;
      await resolvedDirectory.create(recursive: true);
      await resolvedFile.writeAsString(ics, flush: true);
      final sendingAt = _now().toUtc();
      for (final recipient in recipients) {
        await database.upsertMeetingDelivery(
          _delivery(
            meetingKey: meeting.key.value,
            operationId: operationId,
            method: method,
            sequence: sequence,
            recipientAddress: recipient.address,
            state: MeetingDeliveryState.sending,
            updatedAt: sendingAt,
          ),
        );
      }
      final report = await _emailService.sendCalendarSchedulingMessage(
        deltaAccountId: meeting.key.deltaAccountId,
        targets: recipients,
        attachment: Attachment(
          path: resolvedFile.path,
          fileName: p.basename(resolvedFile.path),
          sizeBytes: await resolvedFile.length(),
          mimeType: 'text/calendar',
        ),
        method: method,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
        quotedStanzaId: quotedStanzaId,
        quotedDeltaMsgId: quotedDeltaMsgId,
      );
      final states = report.statusesByTargetKey(recipients);
      final completedAt = _now().toUtc();
      for (final recipient in visibleRecipients) {
        final state = states[recipient.recipientKey];
        final status = report.statuses
            .where((entry) => entry.recipientKey == recipient.recipientKey)
            .firstOrNull;
        await database.upsertMeetingDelivery(
          _delivery(
            meetingKey: meeting.key.value,
            operationId: operationId,
            method: method,
            sequence: sequence,
            recipientAddress: recipient.address,
            state: state == FanOutRecipientState.sent
                ? MeetingDeliveryState.sent
                : MeetingDeliveryState.failed,
            updatedAt: completedAt,
            deltaMsgId: status?.deltaMsgId,
            errorCode: status?.error?.runtimeType.toString(),
          ),
        );
      }
      return report;
    } on EmailServiceException {
      await _markDeliveriesFailed(
        database: database,
        meeting: meeting,
        operationId: operationId,
        method: method,
        sequence: sequence,
        visibleRecipients: visibleRecipients,
      );
      throw const MeetingSchedulingSendException();
    } on EmailProvisioningException {
      await _markDeliveriesFailed(
        database: database,
        meeting: meeting,
        operationId: operationId,
        method: method,
        sequence: sequence,
        visibleRecipients: visibleRecipients,
      );
      throw const MeetingSchedulingSendException();
    } on FanOutValidationException {
      await _markDeliveriesFailed(
        database: database,
        meeting: meeting,
        operationId: operationId,
        method: method,
        sequence: sequence,
        visibleRecipients: visibleRecipients,
      );
      throw const MeetingSchedulingSendException();
    } on FileSystemException {
      await _markDeliveriesFailed(
        database: database,
        meeting: meeting,
        operationId: operationId,
        method: method,
        sequence: sequence,
        visibleRecipients: visibleRecipients,
      );
      throw const MeetingSchedulingSendException();
    } finally {
      try {
        if (file != null) {
          await deleteAppOwnedFile(file: file, expectedPath: file.path);
        }
        if (directory != null) {
          await deleteAppOwnedDirectoryTree(
            directory: directory,
            expectedPath: directory.path,
          );
        }
      } on FileSystemException catch (error, stackTrace) {
        _log.fine(
          'Could not remove a meeting-request temporary file.',
          error,
          stackTrace,
        );
      }
    }
  }

  Future<void> _markDeliveriesFailed({
    required XmppDatabase database,
    required MeetingRecord meeting,
    required String operationId,
    required CalendarMethod method,
    required int sequence,
    required List<EmailRecipientIntent> visibleRecipients,
  }) async {
    final failedAt = _now().toUtc();
    for (final recipient in visibleRecipients) {
      await database.upsertMeetingDelivery(
        _delivery(
          meetingKey: meeting.key.value,
          operationId: operationId,
          method: method,
          sequence: sequence,
          recipientAddress: recipient.address,
          state: MeetingDeliveryState.failed,
          updatedAt: failedAt,
          errorCode: const MeetingSchedulingSendException().toString(),
        ),
      );
    }
  }

  MeetingDeliveryRecord _delivery({
    required String meetingKey,
    required String operationId,
    required CalendarMethod method,
    required int sequence,
    required String recipientAddress,
    required MeetingDeliveryState state,
    required DateTime updatedAt,
    int? deltaMsgId,
    String? errorCode,
  }) {
    final address = normalizedAddressKeyOrEmpty(recipientAddress);
    final deliveryKey = sha256
        .convert(utf8.encode('$operationId\u001f$address'))
        .toString();
    return MeetingDeliveryRecord(
      deliveryKey: deliveryKey,
      meetingKey: meetingKey,
      operationId: operationId,
      method: method,
      sequence: sequence,
      recipientAddress: address,
      state: state,
      updatedAt: updatedAt,
      deltaMsgId: deltaMsgId,
      errorCode: errorCode,
    );
  }
}
