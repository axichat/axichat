// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_scheduling_service.dart';

extension _MeetingSchedulingSend on MeetingSchedulingService {
  Future<Map<ComposerRecipientKey, SendRecipientOutcome>>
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
    final String temporaryDirectoryId = const Uuid().v4();
    final List<EmailRecipientIntent> recipients = _recipientsForAccount(
      meetingKey.deltaAccountId,
      visibleRecipients,
    );
    Directory? directory;
    File? file;
    try {
      directory = await _tempDirectoryBuilder(temporaryDirectoryId);
      file = File(
        p.join(directory.path, 'meeting-${method.icsValue.toLowerCase()}.ics'),
      );
      await directory.create(recursive: true);
      await file.writeAsString(ics, flush: true);
      final FanOutSendReport report = await _emailService
          .sendCalendarSchedulingMessage(
            deltaAccountId: meetingKey.deltaAccountId,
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
      return Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable({
        for (final MapEntry<ComposerRecipientKey, FanOutRecipientState> entry
            in report.statusesByTargetKey(recipients).entries)
          entry.key: entry.value == FanOutRecipientState.sent
              ? SendRecipientOutcome.completed
              : SendRecipientOutcome.failed,
      });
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

  Map<ComposerRecipientKey, SendRecipientOutcome> _recipientOutcomes(
    List<EmailRecipientIntent> recipients,
    SendRecipientOutcome outcome,
  ) => Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable({
    for (final EmailRecipientIntent recipient in recipients)
      recipient.recipientKey: outcome,
  });
}
