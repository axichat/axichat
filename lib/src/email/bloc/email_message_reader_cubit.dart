// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/transport/email_delta_worker_runtime.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:delta_ffi/delta_safe.dart';
import 'package:equatable/equatable.dart';

part 'email_message_reader_state.dart';

class EmailMessageReaderCubit extends Cubit<EmailMessageReaderState> {
  EmailMessageReaderCubit({
    required this.chatId,
    required this.stanzaId,
    required XmppService xmppService,
    required EmailService emailService,
  }) : _xmppService = xmppService,
       _emailService = emailService,
       super(const EmailMessageReaderState()) {
    _subscription = _xmppService
        .emailMessageStream(chatId: chatId, stanzaId: stanzaId)
        .listen(_received, onError: _loadFailed);
  }

  final String chatId;
  final String stanzaId;
  final XmppService _xmppService;
  final EmailService _emailService;
  final AsyncQueue _queue = AsyncQueue();
  late final StreamSubscription<EmailMessageView?> _subscription;
  final List<EmailReaderOperation> _pending = [];

  void _received(EmailMessageView? view) {
    if (state.phase == EmailReaderPhase.deleted) return;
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
    _pending.add(operation);
    emit(state.withPending(_pending));
    return _queue.run(() async {
      EmailReaderFailure? failure;
      try {
        final view = state.view;
        if (view == null || state.phase != EmailReaderPhase.ready) return;
        if (!await work(view)) failure = _failureFor(operation);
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
        _pending.removeAt(0);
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

  RfcEmailGroup? _actionGroup(EmailMessageView view) =>
      buildRfcEmailGroupsByMessageId(
        messages: view.parts,
        attachmentsForMessage: (part) => [
          for (final entry in view.attachmentMessages.entries)
            if (entry.value.stanzaID == part.stanzaID) entry.key,
        ],
        bodyTextForMessage: (part) =>
            rfcEmailBodyText(message: part, resolvedHtmlBody: part.htmlBody),
        isAuthoritativeBody: (part) => part.hasRfc822BodyContent,
        requireMeaningfulBody: false,
      )[view.message.stanzaID];

  Message replyMessage(EmailMessageView view) {
    final group = _actionGroup(view);
    return group == null
        ? view.message
        : group.replyMessage((part) => part.htmlBody);
  }

  Future<({DraftForwardedBlock block, List<String> attachments})>
  prepareForward(EmailMessageView view) async {
    if (!view.canForwardContent) {
      throw const FormatException(
        'The email must finish downloading before forwarding.',
      );
    }
    final group = _actionGroup(view);
    final message = group == null ? view.message : group.leader;
    final content = forwardedMessageContent(
      message,
      resolvedHtmlBody: message.htmlBody,
    );
    final ids = <String>{};
    for (final part in group?.messages ?? [message]) {
      ids.addAll(await _xmppService.loadForwardAttachmentIds(part));
    }
    final reference = message.storedReplyId;
    final quoted = reference == null
        ? null
        : await _xmppService.loadMessageByProtocolReferenceId(
            reference,
            chatId: view.chat.chatId,
          );
    final quoteText = quoted == null || quoted.retracted
        ? null
        : ChatSubjectCodec.previewEmailText(
            body: quoted.body,
            subject: quoted.subject,
          );
    return (
      block: DraftForwardedBlock(
        blockId: uuid.v4(),
        sourceMessageId: message.stanzaID,
        senderJid: message.senderJid,
        senderLabel:
            message.resolveForwardedOriginalSenderLabel() ?? message.senderJid,
        timestamp: message.timestamp,
        originalSubject: content.subject,
        originalPlainText: group == null
            ? content.body
            : group.plainBody((part) => part.htmlBody),
        originalHtml: group == null
            ? content.htmlBody
            : group.singleHtmlBody((part) => part.htmlBody),
        quotedContext:
            quoted != null && quoteText != null && quoteText.trim().isNotEmpty
            ? DraftForwardedQuoteContext(
                senderLabel: quoted.senderJid,
                plainText: quoteText.trim(),
              )
            : null,
      ),
      attachments: ids.toList(growable: false),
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

  Future<void> delete() => _run(EmailReaderOperation.delete, (view) async {
    final deleted = await _emailService.deleteMessages(view.parts);
    if (deleted) {
      emit(
        EmailMessageReaderState(
          phase: EmailReaderPhase.deleted,
          pending: List.unmodifiable(_pending),
        ),
      );
    }
    return deleted;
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
