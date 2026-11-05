// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/export_file_saver.dart';

import 'package:axichat/src/email/service/email_contact_import_service.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'email_contact_import_state.dart';

class EmailContactImportCubit extends Cubit<EmailContactImportState> {
  EmailContactImportCubit({required EmailService emailService})
    : _importService = EmailContactImportService(emailService: emailService),
      super(const EmailContactImportInitial());

  final EmailContactImportService _importService;
  Future<void>? _importCompletion;

  @override
  Future<void> close() async {
    await _importCompletion;
    return super.close();
  }

  Future<void> importContacts({
    required File file,
    required EmailContactImportFormat format,
  }) => _importCompletion ??= _import(file: file, format: format);

  Future<void> _import({
    required File file,
    required EmailContactImportFormat format,
  }) async {
    emit(const EmailContactImportInProgress());
    try {
      final EmailContactImportSummary summary = await _importService
          .importContacts(
            file: file,
            format: format,
            onProgress: (stage, completed, total) => emit(
              EmailContactImportInProgress(
                stage: stage,
                completed: completed,
                total: total,
              ),
            ),
          );
      emit(EmailContactImportSuccess(summary));
    } on EmailContactImportException catch (error) {
      emit(EmailContactImportFailure(_failureReasonFor(error)));
    } finally {
      _importCompletion = null;
    }
  }

  void reset() {
    if (_importCompletion != null) return;
    emit(const EmailContactImportInitial());
  }

  EmailContactImportFailureReason _failureReasonFor(
    EmailContactImportException error,
  ) => switch (error) {
    EmailContactImportNoEmailAccountException() =>
      EmailContactImportFailureReason.noEmailAccount,
    EmailContactImportEmptyFileException() =>
      EmailContactImportFailureReason.emptyFile,
    EmailContactImportReadFailureException() =>
      EmailContactImportFailureReason.readFailure,
    EmailContactImportFileTooLargeException() =>
      EmailContactImportFailureReason.fileTooLarge,
    EmailContactImportUnsupportedFileTypeException() =>
      EmailContactImportFailureReason.unsupportedFileType,
    EmailContactImportNoContactsException() =>
      EmailContactImportFailureReason.noContacts,
    EmailContactImportTooManyContactsException() =>
      EmailContactImportFailureReason.tooManyContacts,
    EmailContactImportFailedException() =>
      EmailContactImportFailureReason.importFailed,
  };
}
