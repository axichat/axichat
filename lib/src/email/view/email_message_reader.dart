// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/email/bloc/email_recipient_search_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/draft/bloc/draft_cubit.dart';
import 'package:axichat/src/draft/bloc/compose_window_cubit.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/home/view/home_screen.dart'
    show HomeScreen, HomeDetailScope;
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/blocklist/bloc/blocklist_cubit.dart';
import 'package:axichat/src/attachments/view/attachment_gallery_view.dart';
import 'package:axichat/src/chat/view/composer/attachment_preview.dart';
import 'package:axichat/src/draft/view/compose_launcher.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/chat/view/message_actions.dart';
import 'package:axichat/src/chat/view/timeline/message/email_image_extension.dart'
    show EmailOriginalContentButton;
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/share_position.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/bloc/email_message_reader_cubit.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart' hide ConnectionState;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ProviderSpamMoveFeedback extends StatelessWidget {
  const ProviderSpamMoveFeedback({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => BlocListener<ChatsCubit, ChatsState>(
    listenWhen: (previous, current) =>
        previous.providerSpamMoveUpdate != current.providerSpamMoveUpdate &&
        current.providerSpamMoveUpdate != null,
    listener: (context, state) {
      if (!context
          .read<AuthenticationCubit>()
          .state
          .allowsAuthenticatedOperations) {
        return;
      }
      final update = state.providerSpamMoveUpdate;
      if (update == null) return;
      final message = switch (update.phase) {
        ProviderSpamMovePhase.queued => context.l10n.providerSpamMoveQueued,
        ProviderSpamMovePhase.failed => context.l10n.providerSpamMoveFailed,
        ProviderSpamMovePhase.confirmed =>
          update.spam
              ? context.l10n.providerSpamMovedToSpam
              : context.l10n.providerSpamMovedToInbox,
      };
      final toast = FeedbackToast(
        tone: switch (update.phase) {
          ProviderSpamMovePhase.queued => FeedbackTone.info,
          ProviderSpamMovePhase.failed => FeedbackTone.warning,
          ProviderSpamMovePhase.confirmed => FeedbackTone.success,
        },
        message: message,
        actionLabel: context.l10n.providerSpamPreview,
        onAction: () async {
          if (!context.mounted ||
              !context
                  .read<AuthenticationCubit>()
                  .state
                  .allowsAuthenticatedOperations) {
            return;
          }
          await showEmailMessageReader(
            context,
            chatId: update.message.chatId,
            stanzaId: update.message.stanzaID,
          );
        },
      );
      ShadToaster.maybeOf(context)?.show(toast);
    },
    child: child,
  );
}

enum _ReaderDraftAction { reply, replyAll, forward }

final class _ReaderDestination {
  const _ReaderDestination(this.message, {this.draft});
  final Message message;
  final ComposeDraftSeed? draft;
}

Future<void> showEmailMessageReader(
  BuildContext context, {
  HomeDetailScope? pane,
  required String chatId,
  required String stanzaId,
  ({bool allowRemoteActivity, bool imagesApproved, bool renderHtml})? original,
}) async {
  final locate = context.read;
  if (original?.renderHtml == true) {
    if (!await confirmOriginalEmailContent(context) || !context.mounted) {
      return;
    }
  }
  final reader = MultiBlocProvider(
    providers: [
      BlocProvider.value(value: locate<SettingsCubit>()),
      if (original == null) ...[
        BlocProvider.value(value: locate<ProfileCubit>()),
        BlocProvider.value(value: locate<DraftCubit>()),
        BlocProvider.value(value: locate<ChatsCubit>()),
        BlocProvider<EmailMessageRecipientsCubit>(
          create: (_) => EmailMessageRecipientsCubit(
            messageService: locate<XmppService>(),
            chatId: chatId,
            messageId: stanzaId,
          ),
        ),
      ] else
        BlocProvider.value(value: locate<BlocklistCubit>()),
      BlocProvider<EmailMessageReaderCubit>(
        create: (_) => EmailMessageReaderCubit(
          chatId: chatId,
          stanzaId: stanzaId,
          xmppService: locate<XmppService>(),
          emailService: locate<EmailService>(),
          verifiedPartsOnly: original != null,
          allowRemoteActivity: original?.allowRemoteActivity != false,
        ),
      ),
    ],
    child: EmailMessageReader(
      chatId: chatId,
      stanzaId: stanzaId,
      original: original,
    ),
  );
  final result = pane != null
      ? await pane.show<_ReaderDestination>(reader, itemKey: (chatId, stanzaId))
      : await showAdaptiveBottomSheet<_ReaderDestination>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          surfacePadding: EdgeInsets.zero,
          builder: (_) => reader,
        );
  if (result == null || !context.mounted) return;
  if (result.message.chatId != chatId || result.message.stanzaID != stanzaId) {
    throw StateError('Email reader returned another message.');
  }
  if (result.draft case final draft?) {
    openComposeDraft(context, seed: draft);
  } else {
    await locate<ChatsCubit>().openChat(jid: chatId);
    if (pane != null &&
        context.mounted &&
        locate<ChatsCubit>().state.openJid == chatId) {
      HomeScreen.revealChatsForIntent(context);
    }
  }
}

class EmailMessageReader extends StatefulWidget {
  const EmailMessageReader({
    super.key,
    required this.chatId,
    required this.stanzaId,
    this.original,
  });
  final String chatId;
  final String stanzaId;
  final ({bool allowRemoteActivity, bool imagesApproved, bool renderHtml})?
  original;

  @override
  State<EmailMessageReader> createState() => _EmailMessageReaderState();
}

class _EmailReaderDownload extends StatelessWidget {
  const _EmailReaderDownload({
    required this.state,
    required this.showExplanation,
  });

  final EmailMessageReaderState state;
  final bool showExplanation;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (showExplanation)
        Text(
          context.l10n.emailReaderDownloadRequired,
          style: context.textTheme.muted,
        ),
      SizedBox(height: context.spacing.s),
      AxiButton.secondary(
        loading: state.pending.contains(EmailReaderOperation.download),
        onPressed: state.busy
            ? null
            : () => context.read<EmailMessageReaderCubit>().download(),
        child: Text(context.l10n.commonDownload),
      ),
    ],
  );
}

class _StoredEmailReaderBody extends StatelessWidget {
  const _StoredEmailReaderBody({
    required this.view,
    required this.state,
    this.allowDownload = true,
    this.htmlPreview,
  });

  final EmailMessageView view;
  final EmailMessageReaderState state;
  final bool allowDownload;
  final Widget? htmlPreview;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (allowDownload && view.needsContentDownload)
        _EmailReaderDownload(
          state: state,
          showExplanation: !view.hasReadableContent,
        )
      else if (!view.hasReadableContent)
        Text(
          context.l10n.emailReaderContentUnavailable,
          style: context.textTheme.muted,
        ),
      if (htmlPreview != null)
        htmlPreview!
      else if (view.html.isNotEmpty)
        AxiEmailHtmlPreview(
          html: view.html,
          emptyFallback: view.body.isEmpty
              ? null
              : SelectableText(view.body, style: context.textTheme.p),
          shouldLoadSafeRemoteImages: false,
          originalContentUnblocked: false,
          baseFontSize: context.textTheme.p.fontSize!,
          onLinkTap: (url) => openAxiLink(context, link: url),
        )
      else if (view.hasReadableContent && view.body.isNotEmpty)
        SelectableText(view.body, style: context.textTheme.p)
      else if (view.hasReadableContent)
        Text(
          context.l10n.emailSendConfirmEmptyBody,
          style: context.textTheme.muted,
        ),
    ],
  );
}

class _OriginalEmailReaderBody extends StatefulWidget {
  const _OriginalEmailReaderBody({
    required this.view,
    required this.allowRemoteActivity,
    required this.imagesApproved,
    required this.readOriginal,
    required this.renderHtml,
    required this.state,
  });

  final EmailMessageView view;
  final bool allowRemoteActivity;
  final bool imagesApproved;
  final Future<OriginalEmailRead> Function(EmailMessageView) readOriginal;
  final bool renderHtml;
  final EmailMessageReaderState state;

  @override
  State<_OriginalEmailReaderBody> createState() =>
      _OriginalEmailReaderBodyState();
}

class _OriginalEmailLoading extends StatelessWidget {
  const _OriginalEmailLoading();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: context.sizing.attachmentPreviewExtent,
    child: const Center(child: AxiProgressIndicator()),
  );
}

class _OriginalEmailReaderBodyState extends State<_OriginalEmailReaderBody> {
  AsyncSnapshot<OriginalEmailRead> _original = const AsyncSnapshot.nothing();
  bool _imagesApproved = false;

  @override
  void initState() {
    super.initState();
    if (widget.renderHtml) _startRead();
  }

  @override
  void didUpdateWidget(covariant _OriginalEmailReaderBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_original.data?.failed == false &&
        !listEquals(_mimeInputs(oldWidget.view), _mimeInputs(widget.view))) {
      _startRead();
    }
  }

  void _startRead() {
    _original = const AsyncSnapshot.waiting();
    unawaited(_readOriginal(widget.view));
  }

  Future<void> _readOriginal(EmailMessageView view) async {
    final result = await widget.readOriginal(view);
    if (!mounted) return;
    if (!result.failed &&
        !listEquals(_mimeInputs(view), _mimeInputs(widget.view))) {
      await _readOriginal(widget.view);
      return;
    }
    setState(() {
      _original = AsyncSnapshot.withData(ConnectionState.done, result);
    });
  }

  List<Record> _mimeInputs(EmailMessageView view) => [
    for (final part in view.parts)
      (
        part.chatId,
        part.stanzaID,
        part.senderJid,
        part.originID,
        part.deltaAccountId,
        part.deltaChatId,
        part.deltaMsgId,
        part.emailPartRoot,
        part.rfc822BodyStatus,
        part.retracted,
        part.body,
        part.htmlBody,
      ),
  ];

  Future<void> _viewOriginal() async {
    final inputs = _mimeInputs(widget.view);
    if (!await confirmOriginalEmailContent(context) ||
        !mounted ||
        !listEquals(inputs, _mimeInputs(widget.view))) {
      return;
    }
    setState(_startRead);
  }

  @override
  Widget build(BuildContext context) {
    if (_original.connectionState == ConnectionState.waiting) {
      return const _OriginalEmailLoading();
    }
    final view = widget.view;
    final result = _original.data;
    if (result?.failed == true) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: context.spacing.s,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              context.l10n.emailHtmlPreparationFailed,
              style: context.textTheme.muted,
            ),
          ),
          EmailOriginalContentButton(onTap: _viewOriginal),
        ],
      );
    }
    final allowDownload =
        widget.allowRemoteActivity && !view.chat.isDetachedArchive;
    final original = result != null;
    if (original &&
        result.body == null &&
        allowDownload &&
        view.needsContentDownload) {
      return _EmailReaderDownload(state: widget.state, showExplanation: true);
    }
    final html = original ? result.body?.htmlBody?.trim() : view.html;
    final text = original ? result.body?.plainText : view.body;
    final fallback = text != null && text.trim().isNotEmpty
        ? SelectableText(text, style: context.textTheme.p)
        : Text(
            original
                ? context.l10n.emailReaderContentUnavailable
                : context.l10n.emailSendConfirmEmptyBody,
            style: context.textTheme.muted,
          );
    if (html == null || html.isEmpty) {
      if (original) return fallback;
      return _StoredEmailReaderBody(
        view: view,
        state: widget.state,
        allowDownload: allowDownload,
      );
    }
    return BlocSelector<BlocklistCubit, BlocklistState, bool>(
      selector: (state) =>
          state.blocksEmailContent(view.chat, view.message) != false,
      builder: (context, blocked) {
        final canShow =
            widget.allowRemoteActivity &&
            !blocked &&
            view.chat.canShowEmailImagesFor(view.message);
        final autoLoadImages = context
            .watch<SettingsCubit>()
            .state
            .autoLoadEmailImages;
        final preview = AxiEmailHtmlPreview(
          html: html,
          viewOriginal: original,
          offerOriginal: !original,
          onOriginalContentUnblocked: original ? null : _viewOriginal,
          showFrame: false,
          originalPlainText: text,
          emptyFallback: fallback,
          shouldLoadSafeRemoteImages:
              canShow &&
              (_imagesApproved ||
                  widget.imagesApproved ||
                  view.chat.allowsEmailRemoteImages(
                    globalEnabled: autoLoadImages,
                  )),
          originalContentUnblocked: false,
          baseFontSize: context.textTheme.p.fontSize!,
          onLinkTap: (url) => openAxiLink(context, link: url),
          onRemoteImagesApproved: canShow
              ? () => setState(() => _imagesApproved = true)
              : null,
        );
        if (original) return preview;
        return _StoredEmailReaderBody(
          view: view,
          state: widget.state,
          allowDownload: allowDownload,
          htmlPreview: preview,
        );
      },
    );
  }
}

class _EmailReaderActions extends StatelessWidget {
  const _EmailReaderActions({required this.actions, required this.view});

  final List<AxiMenuAction> actions;
  final EmailMessageView view;

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatsCubit, ChatsState>(
    builder: (context, state) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              for (final action in actions)
                if (action.primary) _EmailReaderActionButton(action: action),
            ],
          ),
        ),
        SizedBox(width: context.spacing.s),
        AxiMore(
          ghost: true,
          actions: [...actions.where((action) => !action.primary)],
        ),
      ],
    ),
  );
}

class _EmailReaderActionButton extends StatelessWidget {
  const _EmailReaderActionButton({required this.action});

  final AxiMenuAction action;

  @override
  Widget build(BuildContext context) {
    final button = switch (action.key) {
      (_, 'provider-spam') => AxiButton.primary,
      _ => AxiButton.ghost,
    };
    return button(
      size: AxiButtonSize.regular,
      leading:
          action.leading ??
          (action.icon == null
              ? null
              : Icon(action.icon, size: context.sizing.menuItemIconSize)),
      loading: action.loading,
      disabledReason: action.disabledReason,
      onPressed: action.enabled && !action.loading ? action.onPressed : null,
      child: Text(action.label),
    );
  }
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

  _ReaderDraftAction? _pendingDraftAction;

  Future<void> _compose(
    EmailMessageView view,
    _ReaderDraftAction action,
  ) async {
    if (_pendingDraftAction != null) return;
    setState(() => _pendingDraftAction = action);
    try {
      final ComposeDraftSeed seed;
      if (action == _ReaderDraftAction.forward) {
        final prefix = context.l10n.chatForwardPrefix.trim();
        final forward = await context
            .read<EmailMessageReaderCubit>()
            .prepareForward(view)
            .timeout(const Duration(seconds: 15));
        final subject = forward.block.originalSubject;
        seed = ComposeDraftSeed(
          subject: subject == null ? prefix : '$prefix $subject',
          forwardedBlocks: [forward.block],
          forwardedSourceAttachmentMetadataIds: forward.attachments,
        );
      } else {
        seed = await prepareMessageReplyDraft(
          context,
          message: context.read<EmailMessageReaderCubit>().replyMessage(view),
          chat: view.chat,
          replyAll: action == _ReaderDraftAction.replyAll,
        );
      }
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          context
                  .read<EmailMessageReaderCubit>()
                  .state
                  .view
                  ?.message
                  .stanzaID ==
              view.message.stanzaID) {
        Navigator.of(
          context,
        ).pop(_ReaderDestination(view.message, draft: seed));
      }
    } on Exception catch (error) {
      if (error is! FormatException &&
          error is! TimeoutException &&
          error is! EmailServiceException &&
          error is! XmppException) {
        rethrow;
      }
      if (mounted) {
        FeedbackSystem.showError(
          context,
          action == _ReaderDraftAction.forward
              ? context.l10n.chatMessageForwardFailed
              : context.l10n.chatReplyAllUnavailable,
        );
      }
    } finally {
      if (mounted) setState(() => _pendingDraftAction = null);
    }
  }

  Future<void> _delete({required bool fromMailbox}) async {
    final accepted = await showFadeScaleDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AxiDialog(
        title: Text(
          fromMailbox
              ? dialogContext.l10n.chatDeleteEmail
              : dialogContext.l10n.chatDeleteForMe,
        ),
        actions: [
          AxiButton.secondary(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.l10n.commonCancel),
          ),
          AxiButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.l10n.commonDelete),
          ),
        ],
        child: Text(
          fromMailbox
              ? dialogContext.l10n.chatDeleteEmailConfirm
              : dialogContext.l10n.chatDeleteForMeConfirm,
        ),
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
            text: view.plainText,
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

  Future<void> _details(EmailMessageView view) {
    final dialog = BlocProvider.value(
      value: context.read<EmailMessageRecipientsCubit>(),
      child: Builder(
        builder: (context) {
          final l10n = context.l10n;
          final groups = context.watch<EmailMessageRecipientsCubit>().groups;
          final material = MaterialLocalizations.of(context);
          final timestamp = context.displayTimeZone.displayOptional(
            view.message.timestamp,
          );
          final entries = <(String, String)>[
            (l10n.chatMessageDetailsSenderLabel, view.message.senderJid),
            if (!view.message.isFromAccount(view.chat.accountJid))
              for (final address in view.message.addressedEmailSubaddresses)
                (l10n.emailAddressedTo, address)
            else if (view.message.originalEmailSenderName case final name?)
              (l10n.emailSentAs, name),
            for (final group in groups.entries)
              if (group.value.isNotEmpty)
                (
                  group.key == EmailRecipientKind.to
                      ? l10n.emailRecipientTo
                      : l10n.emailRecipientCc,
                  group.value.map((entry) => entry.address).join('\n'),
                ),
            if (view.chat.accountJid case final String account)
              (l10n.emailRecipientMailbox, account),
            (
              l10n.chatMessageSubjectLabel,
              view.message.displaySubject ?? l10n.draftNoSubject,
            ),
            if (timestamp != null)
              (
                l10n.chatForwardedDateLabel,
                l10n.commonDateTimeLabel(
                  material.formatFullDate(timestamp),
                  material.formatTimeOfDay(
                    TimeOfDay.fromDateTime(timestamp),
                    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                      context,
                    ),
                  ),
                ),
              ),
            if (genuineEmailMessageId(view.message.originID)
                case final String messageId)
              (l10n.emailInternetMessageIdLabel, messageId),
            if (view.attachments.isNotEmpty)
              (
                l10n.draftAttachmentsLabel,
                view.attachments.values.map((file) => file.filename).join('\n'),
              ),
          ];
          return AxiDialog(
            title: Text(l10n.chatActionDetails),
            child: AxiSelectionArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.spacing.s,
                children: [
                  for (final (label, value) in entries)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: context.textTheme.fieldLabelSecondary,
                        ),
                        Text(value, style: context.textTheme.body),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
    return showFadeScaleDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => dialog,
    );
  }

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
    ],
    child: BlocConsumer<EmailMessageReaderCubit, EmailMessageReaderState>(
      listenWhen: (previous, current) =>
          widget.original == null &&
          current.view?.hasReadableContent == true &&
          current.view!.parts.any((part) => part.received && !part.displayed) &&
          previous.view?.hasReadableContent != true,
      listener: (context, state) =>
          context.read<EmailMessageReaderCubit>().markRead(),
      builder: (context, state) {
        final view = state.view;
        final original = widget.original;
        final fromMailbox =
            view != null && view.message.requiresMailboxDeletion(view.chat);
        return Padding(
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
                        original == null
                            ? context.l10n.providerSpamPreview
                            : original.renderHtml
                            ? context.l10n.meetingOriginalEmailTitle
                            : context.l10n.meetingEmailMessageLabel,
                        style: context.textTheme.sectionTitle,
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
                      ? original == null
                            ? const Center(child: AxiProgressIndicator())
                            : const _OriginalEmailLoading()
                      : view == null || state.phase != EmailReaderPhase.ready
                      ? Center(
                          heightFactor: original == null ? null : 1,
                          child: Text(
                            state.phase == EmailReaderPhase.deleted
                                ? context.l10n.chatDeletionSuccess
                                : context.l10n.chatHistoryTargetUnavailable,
                            style: context.textTheme.muted,
                          ),
                        )
                      : original != null
                      ? ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: context.sizing.attachmentPreviewExtent,
                          ),
                          child: SingleChildScrollView(
                            child: _OriginalEmailReaderBody(
                              view: view,
                              state: state,
                              renderHtml: original.renderHtml,
                              allowRemoteActivity: original.allowRemoteActivity,
                              imagesApproved: original.imagesApproved,
                              readOriginal: (view) => context
                                  .read<EmailMessageReaderCubit>()
                                  .readOriginalBody(view),
                            ),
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
                                  style: context.textTheme.pageTitle,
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
                                  ).formatFullDate(
                                    context.displayTimeZone.display(timestamp),
                                  ),
                                  style: context.textTheme.metadata,
                                ),
                              if (view.message.providerSpam)
                                Text(
                                  context.l10n.spamSourceProvider,
                                  style: context.textTheme.muted,
                                ),
                              SizedBox(height: context.spacing.m),
                              _StoredEmailReaderBody(view: view, state: state),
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
                              _EmailReaderActions(
                                view: view,
                                actions: messageActions(
                                  context,
                                  reader: true,
                                  message: view.message,
                                  detailId: (widget.chatId, widget.stanzaId),
                                  self: !view.message.received,
                                  watchMailboxDeletion: fromMailbox
                                      ? () => context
                                            .read<EmailMessageReaderCubit>()
                                            .watchMailboxDeletion(view.message)
                                      : null,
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
                                  onDelete: () =>
                                      _delete(fromMailbox: fromMailbox),
                                  replyLoading:
                                      _pendingDraftAction ==
                                          _ReaderDraftAction.reply ||
                                      _pendingDraftAction ==
                                          _ReaderDraftAction.replyAll,
                                  onReply: _pendingDraftAction == null
                                      ? () => _compose(
                                          view,
                                          _ReaderDraftAction.reply,
                                        )
                                      : null,
                                  onReplyAll: _pendingDraftAction == null
                                      ? () => _compose(
                                          view,
                                          _ReaderDraftAction.replyAll,
                                        )
                                      : null,
                                  onForward: _pendingDraftAction == null
                                      ? () => _compose(
                                          view,
                                          _ReaderDraftAction.forward,
                                        )
                                      : null,
                                  copyEnabled: _copyOperation == null,
                                  onCopySubject: () => _copyText(
                                    view.message.displaySubject ?? '',
                                  ),
                                  onCopy: view.readableText.isEmpty
                                      ? null
                                      : () => _copyText(view.readableText),
                                  onShare:
                                      _sharing == null &&
                                          view.plainText.isNotEmpty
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
                                    onPressed: () => Navigator.of(
                                      context,
                                    ).pop(_ReaderDestination(view.message)),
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
