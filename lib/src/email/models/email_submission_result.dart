// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

sealed class EmailSubmissionResult {
  const EmailSubmissionResult();
}

final class EmailSubmissionAccepted extends EmailSubmissionResult {
  EmailSubmissionAccepted({
    required this.messageId,
    this.localPersistenceFailed = false,
  }) {
    if (messageId <= 0) {
      throw ArgumentError.value(messageId, 'messageId');
    }
  }

  final int messageId;
  final bool localPersistenceFailed;

  EmailSubmissionAccepted withLocalPersistenceFailure() =>
      EmailSubmissionAccepted(
        messageId: messageId,
        localPersistenceFailed: true,
      );
}

final class EmailSubmissionNotSubmitted extends EmailSubmissionResult {
  const EmailSubmissionNotSubmitted(this.error);

  final Exception error;
}

final class EmailSubmissionUnknown extends EmailSubmissionResult {
  const EmailSubmissionUnknown(this.error);

  final Exception error;
}
