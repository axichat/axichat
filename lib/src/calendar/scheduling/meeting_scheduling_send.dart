// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_scheduling_service.dart';

extension _MeetingSchedulingSend on MeetingSchedulingService {
  Future<
    ({
      Map<ComposerRecipientKey, SendRecipientOutcome> outcomes,
      bool localPersistenceFailed,
    })
  >
  _sendSchedulingMessage({
    required MeetingKey meetingKey,
    required CalendarMethod method,
    required String ics,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
    String? quotedStanzaId,
    int? quotedDeltaMsgId,
  }) async {
    _validateSchedulingPayload(ics);
    _validateSchedulingSubject(subject);
    final String temporaryDirectoryId = const Uuid().v4();
    visibleRecipients = List.unmodifiable(visibleRecipients);
    var recipients = visibleRecipients;
    Directory? directory;
    File? file;
    try {
      recipients = await _recipientsForAccount(
        meetingKey.deltaAccountId,
        visibleRecipients,
      );
      directory = await _tempDirectoryBuilder(temporaryDirectoryId);
      file = File(p.join(directory.path, method.meetingAttachmentName));
      await directory.create(recursive: true);
      await file.writeAsString(ics, flush: true);
      final FanOutSendReport report = await _emailService
          .sendCalendarSchedulingMessage(
            accountAddress: _requiredLocalAddress(meetingKey.deltaAccountId),
            targets: recipients,
            attachment: Attachment(
              path: file.path,
              fileName: p.basename(file.path),
              sizeBytes: await file.length(),
              mimeType: 'text/calendar',
            ),
            method: method,
            subject: subject,
            body: body,
            htmlBody: htmlBody,
            quotedStanzaId: quotedStanzaId,
            quotedDeltaMsgId: quotedDeltaMsgId,
          );
      return (
        localPersistenceFailed: report.hasLocalPersistenceFailures,
        outcomes: Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable({
          for (final entry in report.statusesByTargetKey(recipients).entries)
            entry.key: switch (entry.value) {
              FanOutRecipientState.submitted => SendRecipientOutcome.completed,
              FanOutRecipientState.unknown => SendRecipientOutcome.unknown,
              FanOutRecipientState.notSubmitted => SendRecipientOutcome.failed,
              FanOutRecipientState.queued ||
              FanOutRecipientState.sending => SendRecipientOutcome.notAttempted,
            },
        }),
      );
    } on EmailServiceException {
      return _recipientOutcomes(recipients, SendRecipientOutcome.failed);
    } on EmailProvisioningException {
      return _recipientOutcomes(recipients, SendRecipientOutcome.notAttempted);
    } on FanOutValidationException {
      return _recipientOutcomes(recipients, SendRecipientOutcome.notAttempted);
    } on FileSystemException {
      return _recipientOutcomes(recipients, SendRecipientOutcome.notAttempted);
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

  ({
    Map<ComposerRecipientKey, SendRecipientOutcome> outcomes,
    bool localPersistenceFailed,
  })
  _recipientOutcomes(
    List<EmailRecipientIntent> recipients,
    SendRecipientOutcome outcome,
  ) => (
    outcomes: Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable({
      for (final EmailRecipientIntent recipient in recipients)
        recipient.recipientKey: outcome,
    }),
    localPersistenceFailed: false,
  );

  void _validateSchedulingPayload(String ics) {
    if (!isWithinUtf8ByteLimit(ics, maxBytes: maxMessageTextBytes)) {
      throw const MeetingSchedulingPayloadTooLargeException();
    }
  }

  void _validateSchedulingSubject(String subject) {
    if (!isEmailSubjectWithinLimit(
      stripSyntheticForwardSubjectMarker(subject),
    )) {
      throw const EmailServiceSubjectTooLongException();
    }
  }
}
