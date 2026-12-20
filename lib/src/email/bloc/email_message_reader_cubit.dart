// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/transport/email_delta_worker_runtime.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:delta_ffi/delta_safe.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:equatable/equatable.dart';
import 'package:sqlite3/common.dart' show SqliteException;

part 'email_message_reader_state.dart';

class EmailMessageReaderCubit extends Cubit<EmailMessageReaderState> {
  EmailMessageReaderCubit({
    required this.chatId,
    required this.stanzaId,
    required XmppService xmppService,
    required EmailService emailService,
    this.verifiedPartsOnly = false,
    this.allowRemoteActivity = true,
  }) : _xmppService = xmppService,
       _emailService = emailService,
       super(const EmailMessageReaderState()) {
    _subscription = _xmppService
        .emailMessageStream(chatId: chatId, stanzaId: stanzaId)
        .listen(_received, onError: _loadFailed);
  }

  final String chatId;
  final String stanzaId;
  final bool verifiedPartsOnly;
  final bool allowRemoteActivity;
  final XmppService _xmppService;
  final EmailService _emailService;
  final AsyncQueue _queue = AsyncQueue();
  late final StreamSubscription<EmailMessageView?> _subscription;
  final _pending = Queue<EmailReaderOperation>();
  bool _requestedMimeSectionRefresh = false;

  void _received(EmailMessageView? snapshot) {
    if (state.phase == EmailReaderPhase.deleted) return;
    final view = verifiedPartsOnly ? snapshot?.withVerifiedParts() : snapshot;
    if (view != null &&
        (view.message.chatId != chatId ||
            view.message.stanzaID != stanzaId ||
            view.chat.chatId != chatId)) {
      throw StateError('Email reader identity changed.');
    }
    emit(
      EmailMessageReaderState(
        view: view,
        phase: view == null ? EmailReaderPhase.missing : EmailReaderPhase.ready,
        pending: List.unmodifiable(_pending),
        failure: state.failure,
      ),
    );
    if (!allowRemoteActivity ||
        _requestedMimeSectionRefresh ||
        view == null ||
        (!view.needsLegacyMimeRepair &&
            (view.message.emailPartRoot == null ||
                !view.needsMimeSectionRefresh))) {
      return;
    }
    _requestedMimeSectionRefresh = true;
    unawaited(_emailService.refreshStoredEmailMime(view));
  }

  void _loadFailed(Object error, StackTrace stack) {
    if (error is! XmppException &&
        error is! IOException &&
        error is! EmailServiceException) {
      Error.throwWithStackTrace(error, stack);
    }
    emit(
      EmailMessageReaderState(
        view: state.view,
        phase: EmailReaderPhase.missing,
        pending: List.unmodifiable(_pending),
        failure: EmailReaderFailure.load,
      ),
    );
  }

  Future<void> _run(
    EmailReaderOperation operation,
    Future<bool> Function(EmailMessageView view) work,
  ) {
    _pending.addLast(operation);
    emit(state.withPending(_pending));
    return _queue.run(() async {
      EmailReaderFailure? failure;
      try {
        final view = state.view;
        if (view == null || state.phase != EmailReaderPhase.ready) return;
        if (!await work(view)) failure = _failureFor(operation);
      } on DriftRemoteException catch (error) {
        if (error.remoteCause is! SqliteException) rethrow;
        failure = _failureFor(operation);
      } on SqliteException {
        failure = _failureFor(operation);
      } on EmailServiceException {
        failure = _failureFor(operation);
      } on DeltaChatException {
        failure = _failureFor(operation);
      } on DeltaSafeException {
        failure = _failureFor(operation);
      } on EmailDeltaWorkerRuntimeException {
        failure = _failureFor(operation);
      } on XmppException {
        failure = _failureFor(operation);
      } on IOException {
        failure = _failureFor(operation);
      } on FormatException {
        failure = _failureFor(operation);
      } on TimeoutException {
        failure = _failureFor(operation);
      } finally {
        _pending.removeFirst();
        emit(state.withPending(_pending, failure: failure));
      }
    });
  }

  EmailReaderFailure _failureFor(EmailReaderOperation operation) =>
      switch (operation) {
        EmailReaderOperation.read => EmailReaderFailure.load,
        EmailReaderOperation.download => EmailReaderFailure.download,
        EmailReaderOperation.move => EmailReaderFailure.move,
        EmailReaderOperation.delete => EmailReaderFailure.delete,
        EmailReaderOperation.attachment => EmailReaderFailure.attachment,
      };

  Message replyMessage(EmailMessageView view) {
    final group = view.actionGroup;
    return group == null
        ? view.message
        : group.replyMessage((part) => part.htmlBody);
  }

  Future<OriginalEmailRead> readOriginalBody(EmailMessageView view) async {
    if (view.message.chatId != chatId || view.message.stanzaID != stanzaId) {
      throw StateError('Email reader identity changed.');
    }
    try {
      return OriginalEmailRead(await _emailService.readOriginalEmailBody(view));
    } on DriftRemoteException catch (error) {
      if (error.remoteCause is! SqliteException) rethrow;
      return const OriginalEmailRead.failed();
    } on SqliteException {
      return const OriginalEmailRead.failed();
    } on EmailServiceException {
      return const OriginalEmailRead.failed();
    } on DeltaChatException {
      return const OriginalEmailRead.failed();
    } on DeltaSafeException {
      return const OriginalEmailRead.failed();
    } on EmailDeltaWorkerRuntimeException {
      return const OriginalEmailRead.failed();
    } on XmppException {
      return const OriginalEmailRead.failed();
    } on IOException {
      return const OriginalEmailRead.failed();
    } on FormatException {
      return const OriginalEmailRead.failed();
    } on TimeoutException {
      return const OriginalEmailRead.failed();
    }
  }

  Future<({DraftForwardedBlock block, List<String> attachments})>
  prepareForward(EmailMessageView view) async {
    if (view.message.needsNativeForwardPreparation(view.chat) ||
        !view.canForwardContent) {
      final source = await _xmppService.pendingEmailForward(
        view.message,
        view.chat,
      );
      return (block: source, attachments: const <String>[]);
    }
    final stored = view.storedContent;
    if (view.message.emailPartRoot != null && stored == null) {
      throw const FormatException('Forwarded email content is incomplete.');
    }
    return (stored ?? view).prepareForward(
      blockId: uuid.v4(),
      requireAllParts: stored != null,
      loadAttachments: stored == null
          ? _xmppService.loadForwardAttachmentIds
          : null,
    );
  }

  Future<void> markRead() => _run(EmailReaderOperation.read, (view) async {
    if (!view.hasReadableContent ||
        !view.message.providerSpam ||
        view.parts.every((part) => part.displayed)) {
      return true;
    }
    await _emailService.markProviderSpamRead(
      chatId: chatId,
      stanzaId: stanzaId,
    );
    return true;
  });

  Future<void> download() => _run(EmailReaderOperation.download, (view) async {
    if (!allowRemoteActivity ||
        (verifiedPartsOnly && view.chat.isDetachedArchive)) {
      return false;
    }
    if (verifiedPartsOnly) {
      return _emailService.downloadOriginalEmailParts(view);
    }
    for (final part in view.partsNeedingContentDownload) {
      if (!await _emailService.requestEmailContentPreparation(
        part,
        priority: EmailContentPreparationPriority.manual,
      )) {
        return false;
      }
    }
    return true;
  });

  Future<void> move({required bool spam}) =>
      _run(EmailReaderOperation.move, (view) async {
        if (!view.message.providerSpamCanMove) return false;
        await _emailService.setProviderMessageSpam(
          chatId: chatId,
          stanzaId: stanzaId,
          spam: spam,
        );
        return true;
      });

  Stream<bool> watchMailboxDeletion(Message message) =>
      _emailService.watchMailboxDeletion(message);

  Future<void> delete() => _run(EmailReaderOperation.delete, (view) async {
    if (view.chat.isDetachedArchive) {
      await _xmppService.deleteMessagesForMe(
        chatId: chatId,
        messageIds: view.parts.map((part) => part.stanzaID).toList(),
      );
    } else if (!await _emailService.deleteMessages([view.message])) {
      return false;
    }
    emit(
      EmailMessageReaderState(
        phase: EmailReaderPhase.deleted,
        pending: List.unmodifiable(_pending),
      ),
    );
    return true;
  });

  Future<bool> downloadAttachment(String metadataId) async {
    var downloaded = false;
    await _run(EmailReaderOperation.attachment, (view) async {
      if (!view.attachments.containsKey(metadataId)) return false;
      final message = view.attachmentMessages[metadataId];
      if (message == null || message.chatId != chatId) return false;
      final resolution = resolveAttachmentDownloadResolution(
        message: message,
        metadataId: metadataId,
        chat: view.chat,
        isEmailChat: true,
      );
      if (resolution.usesFullEmailDownload) {
        downloaded = await _emailService.requestEmailContentPreparation(
          message,
          priority: EmailContentPreparationPriority.manual,
        );
      } else {
        final path = await _xmppService.downloadInboundAttachment(
          metadataId: metadataId,
          messageKey: (chatId: message.chatId, stanzaId: message.stanzaID),
        );
        downloaded = path != null && path.isNotEmpty;
      }
      return downloaded;
    });
    return downloaded;
  }

  Future<FileMetadataData?> reloadMetadata(String metadataId) async {
    if (state.view?.attachments.containsKey(metadataId) != true) return null;
    return _xmppService.loadFileMetadata(metadataId);
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await _queue.pending;
    await super.close();
  }
}
