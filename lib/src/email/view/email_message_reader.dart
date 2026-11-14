// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/attachments/view/attachment_gallery_view.dart';
import 'package:axichat/src/chat/view/composer/attachment_preview.dart';
import 'package:axichat/src/chat/view/composer_handoff.dart';
import 'package:axichat/src/chat/view/message_actions.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/share_position.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/bloc/email_message_reader_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

final class _ReaderDestination {
  const _ReaderDestination(this.message, this.action);
  final Message message;
  final ComposerHandoffAction action;
}

Future<void> showEmailMessageReader(
  BuildContext context, {
  required String chatId,
  required String stanzaId,
}) async {
  final locate = context.read;
  final result = await showAdaptiveBottomSheet<_ReaderDestination>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: locate<SettingsCubit>()),
        BlocProvider.value(value: locate<ProfileCubit>()),
        BlocProvider.value(value: locate<DraftCubit>()),
        BlocProvider.value(value: locate<ComposeWindowCubit>()),
        BlocProvider<EmailMessageReaderCubit>(
          create: (_) => EmailMessageReaderCubit(
            chatId: chatId,
            stanzaId: stanzaId,
            xmppService: locate<XmppService>(),
            emailService: locate<EmailService>(),
          ),
        ),
      ],
      child: EmailMessageReader(chatId: chatId, stanzaId: stanzaId),
    ),
  );
  if (result == null || !context.mounted) return;
  if (result.message.chatId != chatId || result.message.stanzaID != stanzaId) {
    throw StateError('Email reader returned another message.');
  }
  if (result.action != ComposerHandoffAction.compose) {
    locate<ComposerHandoffQueue>().enqueue(
      chatId: chatId,
      body: '',
      attachments: const [],
      quotedMessage: result.message,
      action: result.action,
    );
  }
  await locate<ChatsCubit>().openChat(jid: chatId);
}

class EmailMessageReader extends StatefulWidget {
  const EmailMessageReader({
    super.key,
    required this.chatId,
    required this.stanzaId,
  });
  final String chatId;
  final String stanzaId;

  @override
  State<EmailMessageReader> createState() => _EmailMessageReaderState();
}

class _EmailMessageReaderState extends State<EmailMessageReader> {
  Future<void>? _sharing;
  Future<void>? _copyOperation;

  Future<void> _copyText(String text) async {
    final pending = _copyOperation;
    if (pending != null) {
      await pending;
      return;
    }
    final operation = Clipboard.setData(ClipboardData(text: text));
    setState(() {
      _copyOperation = operation;
    });
    try {
      await operation;
    } finally {
      if (mounted) {
        setState(() => _copyOperation = null);
      } else {
        _copyOperation = null;
      }
    }
  }

  void _navigate(Message message, ComposerHandoffAction action) =>
      Navigator.of(context).pop(_ReaderDestination(message, action));

  Future<void> _delete() async {
    final accepted = await showFadeScaleDialog<bool>(
      context: context,
      builder: (dialogContext) => AxiDialog(
        title: Text(dialogContext.l10n.chatDeleteEmail),
        actions: [
          AxiButton.secondary(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.l10n.commonCancel),
          ),
          AxiButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.l10n.chatDeleteEmail),
          ),
        ],
        child: Text(dialogContext.l10n.chatDeleteEmailConfirm),
      ),
    );
    if (accepted == true && mounted) {
      await context.read<EmailMessageReaderCubit>().delete();
    }
  }

  Future<void> _share(EmailMessageView view) async {
    final work = SharePlus.instance
        .share(
          shareParamsForContext(
            context,
            text: view.readableText,
            subject: view.message.subject,
          ),
        )
        .then<void>((_) {});
    setState(() {
      _sharing = work;
    });
    try {
      await work;
    } on PlatformException {
      if (mounted) {
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.error(message: context.l10n.chatShareNoText));
      }
    } finally {
      if (mounted) setState(() => _sharing = null);
    }
  }

  Future<void> _details(EmailMessageView view) => showFadeScaleDialog<void>(
    context: context,
    builder: (dialogContext) => AxiDialog(
      title: Text(dialogContext.l10n.chatActionDetails),
      actions: [
        AxiButton.secondary(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(dialogContext.l10n.commonClose),
        ),
      ],
      child: AxiSelectionArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              dialogContext.l10n.chatMessageDetailsSenderLabel,
              style: dialogContext.textTheme.muted,
            ),
            Text(view.message.senderJid),
            if (view.chat.accountJid case final String account)
              AccountAddressLabel(address: account),
            Text(view.message.subject ?? dialogContext.l10n.draftNoSubject),
            if (view.message.timestamp case final DateTime timestamp)
              Text(
                MaterialLocalizations.of(
                  dialogContext,
                ).formatFullDate(timestamp.toLocal()),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<EmailMessageReaderCubit, EmailMessageReaderState>(
        listenWhen: (previous, current) =>
            current.failure != null && previous.failure != current.failure,
        listener: (context, state) {
          if (state.failure case final failure?) {
            ShadToaster.maybeOf(context)?.show(
              FeedbackToast.error(message: failure.resolve(context.l10n)),
            );
          }
        },
      ),
      BlocListener<EmailMessageReaderCubit, EmailMessageReaderState>(
        listenWhen: (previous, current) =>
            previous.view?.message.providerSpamMoveFailed == false &&
            current.view?.message.providerSpamMoveFailed == true,
        listener: (context, state) => ShadToaster.maybeOf(context)?.show(
          FeedbackToast.warning(message: context.l10n.providerSpamMoveFailed),
        ),
      ),
    ],
    child: BlocConsumer<EmailMessageReaderCubit, EmailMessageReaderState>(
      listenWhen: (previous, current) =>
          current.view?.hasReadableContent == true &&
          current.view!.parts.any((part) => part.received && !part.displayed) &&
          previous.view?.hasReadableContent != true,
      listener: (context, state) =>
          context.read<EmailMessageReaderCubit>().markRead(),
      builder: (context, state) {
        final view = state.view;
        return AxiModalSurface(
          padding: EdgeInsets.all(context.spacing.m),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  MediaQuery.sizeOf(context).height *
                  context.sizing.dialogMaxHeightFraction,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.providerSpamPreview,
                        style: context.textTheme.h4,
                      ),
                    ),
                    ModalCloseButton(
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                SizedBox(height: context.spacing.m),
                Flexible(
                  child: state.phase == EmailReaderPhase.loading
                      ? const Center(child: AxiProgressIndicator())
                      : view == null || state.phase != EmailReaderPhase.ready
                      ? Center(
                          child: Text(
                            state.phase == EmailReaderPhase.deleted
                                ? context.l10n.chatDeletionSuccess
                                : context.l10n.chatHistoryTargetUnavailable,
                            style: context.textTheme.muted,
                          ),
                        )
                      : SingleChildScrollView(
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AxiSelectionArea(
                                child: Text(
                                  view.message.subject?.isNotEmpty == true
                                      ? view.message.subject!
                                      : context.l10n.draftNoSubject,
                                  style: context.textTheme.h3,
                                ),
                              ),
                              SizedBox(height: context.spacing.s),
                              Text(
                                view.message.senderJid,
                                style: context.textTheme.small.strong,
                              ),
                              if (view.chat.accountJid
                                  case final String account)
                                AccountAddressLabel(address: account),
                              if (view.message.timestamp
                                  case final DateTime timestamp)
                                Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatFullDate(timestamp.toLocal()),
                                  style: context.textTheme.metadata,
                                ),
                              if (view.message.providerSpam)
                                Text(
                                  context.l10n.spamSourceProvider,
                                  style: context.textTheme.muted,
                                ),
                              if (view.chat.spam)
                                Text(
                                  context.l10n.spamSourceAxichat,
                                  style: context.textTheme.muted,
                                ),
                              SizedBox(height: context.spacing.m),
                              if (!view.hasReadableContent)
                                Text(
                                  view.needsContentDownload
                                      ? context.l10n.emailReaderDownloadRequired
                                      : context
                                            .l10n
                                            .emailReaderContentUnavailable,
                                  style: context.textTheme.muted,
                                ),
                              if (view.needsContentDownload) ...[
                                SizedBox(height: context.spacing.s),
                                AxiButton.secondary(
                                  loading: state.pending.contains(
                                    EmailReaderOperation.download,
                                  ),
                                  onPressed: state.busy
                                      ? null
                                      : () => context
                                            .read<EmailMessageReaderCubit>()
                                            .download(),
                                  child: Text(
                                    state.failure == EmailReaderFailure.download
                                        ? context.l10n.commonRetry
                                        : context.l10n.commonDownload,
                                  ),
                                ),
                              ],
                              if (view.hasReadableContent &&
                                  view.html.isNotEmpty)
                                AxiEmailHtmlPreview(
                                  html: view.html,
                                  shouldLoadSafeRemoteImages: false,
                                  originalContentUnblocked: false,
                                  baseFontSize: context.textTheme.p.fontSize!,
                                  onLinkTap: (url) =>
                                      openAxiLink(context, link: url),
                                )
                              else if (view.hasReadableContent &&
                                  view.body.isNotEmpty)
                                SelectableText(
                                  view.body,
                                  style: context.textTheme.p,
                                )
                              else if (view.hasReadableContent)
                                Text(
                                  context.l10n.emailSendConfirmEmptyBody,
                                  style: context.textTheme.muted,
                                ),
                              for (final metadata in view.attachments.values)
                                Padding(
                                  key: ValueKey(metadata.id),
                                  padding: EdgeInsets.only(
                                    top: context.spacing.s,
                                  ),
                                  child: AttachmentGalleryTile(
                                    metadata: metadata,
                                    metadataPending: false,
                                    allowed: true,
                                    downloadDelegate:
                                        AttachmentDownloadDelegate(
                                          () => context
                                              .read<EmailMessageReaderCubit>()
                                              .downloadAttachment(metadata.id),
                                        ),
                                    metadataReloadDelegate:
                                        AttachmentMetadataReloadDelegate(
                                          () => context
                                              .read<EmailMessageReaderCubit>()
                                              .reloadMetadata(metadata.id),
                                        ),
                                    onAllowPressed: null,
                                    metaText: null,
                                  ),
                                ),
                              SizedBox(height: context.spacing.m),
                              AxiMenu.inline(
                                inlineAlignment: WrapAlignment.center,
                                actions: messageActions(
                                  context,
                                  message: view.message,
                                  detailId: (widget.chatId, widget.stanzaId),
                                  self: !view.message.received,
                                  deleteFromMailbox: true,
                                  canDelete: view.message.deltaMsgId != null,
                                  providerSpamUpdating: state.pending.contains(
                                    EmailReaderOperation.move,
                                  ),
                                  providerSpamFailed:
                                      state.failure == EmailReaderFailure.move,
                                  deletionPending: state.pending.contains(
                                    EmailReaderOperation.delete,
                                  ),
                                  onSpamRequested: ({required bool spam}) =>
                                      context
                                          .read<EmailMessageReaderCubit>()
                                          .move(spam: spam),
                                  onDelete: _delete,
                                  onReply: () => _navigate(
                                    view.message,
                                    ComposerHandoffAction.reply,
                                  ),
                                  onReplyAll: () => _navigate(
                                    view.message,
                                    ComposerHandoffAction.replyAll,
                                  ),
                                  onForward: () => _navigate(
                                    view.message,
                                    ComposerHandoffAction.forward,
                                  ),
                                  copyEnabled: _copyOperation == null,
                                  onCopySubject: () => _copyText(
                                    view.message.displaySubject ?? '',
                                  ),
                                  onCopy: view.readableText.isEmpty
                                      ? null
                                      : () => _copyText(view.readableText),
                                  onShare:
                                      _sharing == null &&
                                          view.readableText.isNotEmpty
                                      ? () => _share(view)
                                      : null,
                                  shareLoading: _sharing != null,
                                  onDetails: () => _details(view),
                                ),
                              ),
                              if (!view.message.providerSpam &&
                                  view.message.providerSpamMoveTarget == null)
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: context.spacing.s,
                                  ),
                                  child: AxiButton.secondary(
                                    onPressed: () => _navigate(
                                      view.message,
                                      ComposerHandoffAction.compose,
                                    ),
                                    child: Text(
                                      context.l10n.chatMessageOpenChat,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
