// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'email_message_reader_cubit.dart';

final class OriginalEmailRead {
  const OriginalEmailRead(this.body) : failed = false;
  const OriginalEmailRead.failed() : body = null, failed = true;

  final DeltaMessageRfc822Body? body;
  final bool failed;
}

enum EmailReaderPhase { loading, ready, missing, deleted }

enum EmailReaderOperation { read, download, move, delete, attachment }

enum EmailReaderFailure {
  load,
  download,
  move,
  delete,
  attachment;

  String resolve(AppLocalizations l10n) => switch (this) {
    load => l10n.chatHistoryTargetUnavailable,
    download => l10n.emailHtmlPreparationFailed,
    move => l10n.chatSpamUpdateFailed,
    delete => l10n.chatDeletionFailed,
    attachment => l10n.chatAttachmentFailed,
  };
}

final class EmailMessageReaderState extends Equatable {
  const EmailMessageReaderState({
    this.view,
    this.phase = EmailReaderPhase.loading,
    this.pending = const [],
    this.failure,
  });

  final EmailMessageView? view;
  final EmailReaderPhase phase;
  final List<EmailReaderOperation> pending;
  final EmailReaderFailure? failure;

  bool get busy => pending.isNotEmpty;

  EmailMessageReaderState withPending(
    Iterable<EmailReaderOperation> pending, {
    EmailReaderFailure? failure,
  }) => EmailMessageReaderState(
    view: view,
    phase: phase,
    pending: List.unmodifiable(pending),
    failure: failure,
  );

  @override
  List<Object?> get props => [view, phase, pending, failure];
}
