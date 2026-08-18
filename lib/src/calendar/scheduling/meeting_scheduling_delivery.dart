// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_scheduling_service.dart';

extension _MeetingSchedulingDelivery on MeetingSchedulingService {
  Future<FanOutSendReport> _sendSchedulingMessage({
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
    final List<EmailRecipientIntent> recipients = _recipientsForAccount(
      meeting.key.deltaAccountId,
      visibleRecipients,
    );
    FanOutSendReport failureReport(Object error) => FanOutSendReport(
      shareId: operationId,
      statuses: <FanOutRecipientStatus>[
        for (final EmailRecipientIntent recipient in recipients)
          FanOutRecipientStatus(
            recipientKey: recipient.recipientKey,
            requestedTarget: FanOutRecipientTargetSnapshot.fromIntent(
              recipient,
            ),
            state: FanOutRecipientState.failed,
            error: error,
          ),
      ],
    );
    Directory? directory;
    File? file;
    try {
      directory = await _tempDirectoryBuilder(operationId);
      file = File(
        p.join(directory.path, 'meeting-${method.icsValue.toLowerCase()}.ics'),
      );
      await directory.create(recursive: true);
      await file.writeAsString(ics, flush: true);
      return await _emailService.sendCalendarSchedulingMessage(
        deltaAccountId: meeting.key.deltaAccountId,
        targets: recipients,
        attachment: Attachment(
          path: file.path,
          fileName: p.basename(file.path),
          sizeBytes: await file.length(),
          mimeType: 'text/calendar',
        ),
        method: method,
        shareId: operationId,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
        quotedStanzaId: quotedStanzaId,
        quotedDeltaMsgId: quotedDeltaMsgId,
      );
    } on EmailServiceException catch (error) {
      return failureReport(error);
    } on EmailProvisioningException catch (error) {
      return failureReport(error);
    } on FanOutValidationException catch (error) {
      return failureReport(error);
    } on FileSystemException catch (error) {
      return failureReport(error);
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
}
