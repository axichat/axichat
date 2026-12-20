// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

sealed class EmailServiceException implements Exception {
  const EmailServiceException();

  @override
  String toString() => runtimeType.toString();
}

final class EmailServiceMissingAddressException extends EmailServiceException {
  const EmailServiceMissingAddressException();
}

final class EmailServiceContactSaveException extends EmailServiceException {
  const EmailServiceContactSaveException();
}

final class EmailServiceSubjectTooLongException extends EmailServiceException {
  const EmailServiceSubjectTooLongException();
}

final class EmailServiceStoppingException extends EmailServiceException {
  const EmailServiceStoppingException();
}

final class EmailServiceChatPersistTimeoutException
    extends EmailServiceException {
  const EmailServiceChatPersistTimeoutException();
}

final class EmailServiceCoreBlockStateException extends EmailServiceException {
  const EmailServiceCoreBlockStateException();
}

final class EmailServiceMissingRecipientMetadataException
    extends EmailServiceException {
  const EmailServiceMissingRecipientMetadataException();
}

final class EmailServiceTrustedContactKeyUnavailableException
    extends EmailServiceException {
  const EmailServiceTrustedContactKeyUnavailableException();
}

final class EmailServiceExternalSendingUnavailableException
    extends EmailServiceException {
  const EmailServiceExternalSendingUnavailableException();
}

final class EmailServiceCrossAccountReplyUnavailableException
    extends EmailServiceException {
  const EmailServiceCrossAccountReplyUnavailableException();
}

final class EmailServiceExistingHistoryImportUnsupportedException
    extends EmailServiceException {
  const EmailServiceExistingHistoryImportUnsupportedException();
}

final class EmailServiceExistingHistoryImportFetchFailedException
    extends EmailServiceException {
  const EmailServiceExistingHistoryImportFetchFailedException();
}
