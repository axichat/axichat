// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:async/async.dart';
import 'package:axichat/src/calendar/models/calendar_availability_message.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_task_ics_message.dart';
import 'package:axichat/src/calendar/interop/calendar_snapshot_metadata.dart';
import 'package:axichat/src/calendar/interop/calendar_task_attachment_import_source.dart';
import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/chat/models/chat_message.dart';
import 'package:axichat/src/chat/models/email_timeline_body.dart';
import 'package:axichat/src/chat/models/pending_attachment.dart';
import 'package:axichat/src/chat/models/pinned_message_item.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/event_transform.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/draft/draft_recipient_service.dart';
import 'package:axichat/src/common/attachment_import_source.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/message_links.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/demo/demo_chats.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/email/service/attachment_bundle.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/transport/email_delta_worker_runtime.dart';
import 'package:delta_ffi/delta_safe.dart'
    show DeltaMessageRfc822Body, DeltaSafeException;
import 'package:axichat/src/email/service/delta_error_mapper.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/models/share_context.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/xmpp/muc/occupant.dart';
import 'package:axichat/src/xmpp/muc/room_state.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:axichat/src/settings/app_language.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' hide ConnectionState;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:path/path.dart' as p;
import 'package:stream_transform/stream_transform.dart';

part 'chat_bloc.freezed.dart';

part 'chat_event.dart';

part 'chat_state.dart';

const int _emailAttachmentBundleMinimumCount = 2;
const _calendarTaskIcsAttachmentMimeType = 'text/calendar';
const _emptySignatureValue = '';
const int _deltaMessageIdUnset = 0;
const _bundledAttachmentSendFailureLogMessage =
    'Failed to send bundled email attachment';

const _pinSyncFailedLogMessage = 'Failed to sync pinned messages.';
const _roomAvatarUpdateFailedLogMessage = 'Failed to update room avatar.';
const _roomAffiliationRefreshFailedLogMessage =
    'Failed to refresh room affiliations.';
const _mamLoadFailedLogMessage = 'Failed to load older MAM page.';
const _mamCatchUpFailedLogMessage = 'Failed to catch up via MAM.';
const _viewFilterLoadFailedLogMessage = 'Failed to load view filter.';
const _mamHydrateFailedLogMessage = 'Failed to hydrate MAM for chat.';
const _mucMembershipFailedLogMessage = 'Failed to ensure membership.';
const _roomStateWarmFailedLogMessage = 'Failed to warm room state.';
const _contactRenameFailedLogMessage = 'Failed to rename contact.';
const _sendEmailMessageFailedLogMessage = 'Failed to send email message.';
const _sendMessageFailedLogMessage = 'Failed to send message.';
const _messageReactionFailedLogMessage = 'Failed to react to message.';
const _messageResendFailedLogMessage = 'Failed to resend message.';
const _emailResendFailedLogMessage = 'Failed to resend email message.';
const _attachmentSendFailedLogMessage = 'Failed to send attachment.';
const _xmppAttachmentSendFailedLogMessage = 'Failed to send XMPP attachment.';
const _xmppDraftSaveFailedLogMessage = 'Failed to save XMPP draft.';
const int _pinnedMessagesFetchPageLimit = 4;
const _emptyPinnedMessageItems = <PinnedMessageItem>[];
const _emptyPinnedAttachmentIds = <String>[];

EventTransformer<ChatMessageResendRequested> _dedupeConcurrentResendRequests() {
  final activeMessageIds = <String>{};
  return (events, mapper) => events
      .where((event) {
        final messageId = event.message.stanzaID;
        if (activeMessageIds.contains(messageId)) {
          return false;
        }
        activeMessageIds.add(messageId);
        return true;
      })
      .concurrentAsyncExpand((event) async* {
        final messageId = event.message.stanzaID;
        try {
          yield* mapper(event);
        } finally {
          activeMessageIds.remove(messageId);
        }
      });
}

EventTransformer<ChatMessageSent> _dedupeConcurrentChatMessageSends() {
  var sendInFlight = false;
  return (events, mapper) => events
      .where((event) {
        if (!sendInFlight) {
          sendInFlight = true;
          return true;
        }
        final completer = event.completer;
        final accepted = event.accepted;
        if (accepted != null && !accepted.isCompleted) accepted.complete(null);
        if (completer != null && !completer.isCompleted) {
          completer.complete(
            ChatSendOutcome.blocked(
              message: ChatMessageKey.chatComposerSendFailed,
              pendingAttachments: List<PendingAttachment>.from(
                event.pendingAttachments,
              ),
            ),
          );
        }
        return false;
      })
      .concurrentAsyncExpand((event) async* {
        try {
          yield* mapper(event);
        } finally {
          sendInFlight = false;
        }
      });
}

final class _ChatXmppSendResult {
  const _ChatXmppSendResult({required this.hasFailures, this.messageError});

  final bool hasFailures;
  final MessageError? messageError;
}

final class _ChatEmailSendUnitResult {
  const _ChatEmailSendUnitResult({
    required this.succeeded,
    this.recipientStatuses =
        const <ComposerRecipientKey, FanOutRecipientState>{},
  });

  final bool succeeded;
  final Map<ComposerRecipientKey, FanOutRecipientState> recipientStatuses;
}

final class _EmailQuotedTextHydrationResult {
  const _EmailQuotedTextHydrationResult({
    required this.message,
    required this.deltaMessageId,
    required this.stopwatch,
    required this.result,
    this.quotedText,
    this.unavailable = false,
  });

  final Message message;
  final int deltaMessageId;
  final Stopwatch stopwatch;
  final String result;
  final String? quotedText;
  final bool unavailable;
}

enum ChatToastVariant { info, warning, destructive }

enum ChatToastAction { restoreDraft }

class ChatToast extends Equatable {
  const ChatToast({
    this.title,
    this.message,
    this.messageText,
    this.messageActionLabel,
    this.messageTargetLabel,
    this.encryptionFailure,
    this.variant = ChatToastVariant.info,
    this.action,
    this.actionDraftId,
  });

  final String? title;
  final ChatMessageKey? message;
  final String? messageText;
  final String? messageActionLabel;
  final String? messageTargetLabel;
  final LegacyOmemoFailure? encryptionFailure;
  final ChatToastVariant variant;
  final ChatToastAction? action;
  final int? actionDraftId;

  bool get isDestructive => variant == ChatToastVariant.destructive;

  @override
  List<Object?> get props => [
    title,
    message,
    messageText,
    messageActionLabel,
    messageTargetLabel,
    encryptionFailure,
    variant,
    action,
    actionDraftId,
  ];
}

class ChatSettingsSnapshot extends Equatable {
  const ChatSettingsSnapshot({
    required this.language,
    required this.chatReadReceipts,
    required this.emailReadReceipts,
    this.autoLoadEmailImages = false,
    required this.autoDownloadImages,
    required this.autoDownloadVideos,
    required this.autoDownloadDocuments,
    required this.autoDownloadArchives,
  });

  final AppLanguage language;
  final bool chatReadReceipts;
  final bool emailReadReceipts;
  final bool autoLoadEmailImages;
  final bool autoDownloadImages;
  final bool autoDownloadVideos;
  final bool autoDownloadDocuments;
  final bool autoDownloadArchives;

  ChatSettingsSnapshot copyWith({
    AppLanguage? language,
    bool? chatReadReceipts,
    bool? emailReadReceipts,
    bool? autoLoadEmailImages,
    bool? autoDownloadImages,
    bool? autoDownloadVideos,
    bool? autoDownloadDocuments,
    bool? autoDownloadArchives,
  }) => ChatSettingsSnapshot(
    language: language ?? this.language,
    chatReadReceipts: chatReadReceipts ?? this.chatReadReceipts,
    emailReadReceipts: emailReadReceipts ?? this.emailReadReceipts,
    autoLoadEmailImages: autoLoadEmailImages ?? this.autoLoadEmailImages,
    autoDownloadImages: autoDownloadImages ?? this.autoDownloadImages,
    autoDownloadVideos: autoDownloadVideos ?? this.autoDownloadVideos,
    autoDownloadDocuments: autoDownloadDocuments ?? this.autoDownloadDocuments,
    autoDownloadArchives: autoDownloadArchives ?? this.autoDownloadArchives,
  );

  @override
  List<Object?> get props => [
    language,
    chatReadReceipts,
    emailReadReceipts,
    autoLoadEmailImages,
    autoDownloadImages,
    autoDownloadVideos,
    autoDownloadDocuments,
    autoDownloadArchives,
  ];
}

enum ChatSessionMode {
  live,
  archive;

  bool get allowsRemoteActivity => this == live;
}

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  static final Set<String> _seededDemoPendingAttachmentJids = <String>{};
  static const unreadDividerScrollTargetMessageId = '__unread_divider__';
  static const initialTimelineReadinessTimeout = Duration(seconds: 10);
  static const Duration _emailContentProfileTraceSlowThreshold = Duration(
    milliseconds: 50,
  );

  static List<Message> _messagesNewestFirst(Iterable<Message> messages) {
    final result = messages.toList();
    mergeSort(
      result,
      compare: (a, b) {
        final left = a.timestamp;
        final right = b.timestamp;
        if (left == null) return right == null ? 0 : 1;
        if (right == null) return -1;
        return right.compareTo(left);
      },
    );
    return result;
  }

  ChatBloc({
    required this.chatId,
    this.sessionMode = ChatSessionMode.live,
    required MessageService messageService,
    required ChatsService chatsService,
    required NotificationService notificationService,
    required MucService mucService,
    required ChatSettingsSnapshot settings,
    EmailService? emailService,
    OmemoService? omemoService,
    LinkedXmppAccountService? linkedXmppAccountService,
  }) : _messageService = messageService,
       _chatsService = chatsService,
       _notificationService = notificationService,
       _emailService = sessionMode.allowsRemoteActivity ? emailService : null,
       _linkedXmppAccountService = sessionMode.allowsRemoteActivity
           ? linkedXmppAccountService
           : null,
       _omemoService =
           omemoService ??
           (messageService is OmemoService ? messageService : null),
       _mucService = mucService,
       _chatArchiveSessionId = messageService.createChatArchiveSession(),
       _settingsSnapshot = settings,
       super(
         ChatState(
           items: const [],
           sessionMode: sessionMode,
           emailServiceAvailable:
               sessionMode.allowsRemoteActivity && emailService != null,
           emailSelfJid: sessionMode.allowsRemoteActivity
               ? emailService?.selfSenderJid
               : null,
         ),
       ) {
    on<_ChatUpdated>(_onChatUpdated, transformer: restartable());
    on<_OpeningEmailUnreadRequested>(_onOpeningEmailUnreadRequested);
    on<_ChatReferencedMessagesUpdated>((event, emit) {
      if (event.generation != _referencedMessagesGeneration ||
          state.chat?.chatId != event.chatId) {
        return;
      }
      final quoted = <String, Message>{};
      for (final message in event.messages) {
        _indexMessageByReference(quoted, message);
      }
      final focused = state.focused;
      emit(
        state.copyWith(
          quotedMessagesById: quoted,
          focused:
              focused != null &&
                  _referencedMessageIds.contains(focused.stanzaID)
              ? event.messages
                    .where((message) => message.stanzaID == focused.stanzaID)
                    .firstOrNull
              : focused,
        ),
      );
    });
    on<_ChatEncryptionDevicesUpdated>(
      (event, emit) => emit(
        state.copyWith(
          encryptionDevices: event.devices,
          encryptionFailure: null,
        ),
      ),
    );
    on<_ChatEncryptionFailed>(
      (event, emit) => emit(state.copyWith(encryptionFailure: event.failure)),
    );
    on<_ChatStarted>(_onChatStarted);
    on<_ChatMessagesUpdated>(
      _onChatMessagesUpdated,
      transformer: restartable(),
    );
    on<_ChatEmailTimelineBodiesRequested>(
      _onChatEmailTimelineBodiesRequested,
      transformer: sequential(),
    );
    on<_RelatedChatHistoryUpdated>(_onRelatedChatHistoryUpdated);
    on<_ExternalEmailAccountsUpdated>(_onExternalEmailAccountsUpdated);
    on<_LinkedXmppAccountStatusUpdated>(_onLinkedXmppAccountStatusUpdated);
    on<_ChatMessagePageEnrichmentRequested>(
      _onChatMessagePageEnrichmentRequested,
      transformer: restartable(),
    );
    on<_ChatPresentationHydrationRequested>(
      _onChatPresentationHydrationRequested,
      transformer: sequential(),
    );
    on<_ChatEmailContentPreparationUpdated>(
      _onChatEmailContentPreparationUpdated,
    );
    on<_ChatEmailOriginalContentUpdated>(_onChatEmailOriginalContentUpdated);
    on<_ChatEmailFullMessageDownloaded>(_onChatEmailFullMessageDownloaded);
    on<ChatRenderedMessagesHydrationRequested>(
      _onChatRenderedMessagesHydrationRequested,
    );
    on<ChatUnreadDividerScrollCompleted>(_onChatUnreadDividerScrollCompleted);
    on<ChatUnreadDividerScrollAbandoned>(_onChatUnreadDividerScrollAbandoned);
    on<_PinnedMessagesUpdated>(
      _onPinnedMessagesUpdated,
      transformer: restartable(),
    );
    on<_PinnedMessagesLoadFailed>(_onPinnedMessagesLoadFailed);
    on<_FileMetadataBatchUpdated>(
      _onFileMetadataBatchUpdated,
      transformer: restartable(),
    );
    on<ChatPinnedMessagesOpened>(
      _onChatPinnedMessagesOpened,
      transformer: sequential(),
    );
    on<ChatPinnedMessagesRetryRequested>(
      _onChatPinnedMessagesRetryRequested,
      transformer: sequential(),
    );
    on<ChatPinnedMessageNoticeHidden>(_onChatPinnedMessageNoticeHidden);
    on<ChatPinnedMessageSelected>(_onChatPinnedMessageSelected);
    on<ChatImportantMessageSelected>(_onChatImportantMessageSelected);
    on<ChatHistoryJumpCancelled>((event, emit) {
      _historyJumpRequest = null;
      _pendingScrollTargetMessageId = null;
    });
    on<_RoomStateUpdated>(_onRoomStateUpdated, transformer: restartable());
    on<_RosterUpdated>(_onRosterUpdated);
    on<_RoomChatsUpdated>(_onRoomChatsUpdated);
    on<_RoomSelfAvatarUpdated>(_onRoomSelfAvatarUpdated);
    on<_EmailSyncStateChanged>(_onEmailSyncStateChanged);
    on<_XmppConnectionStateChanged>(_onXmppConnectionStateChanged);
    on<ChatMessageFocused>(_onChatMessageFocused);
    on<ChatReadVisibilityChanged>(_onChatReadVisibilityChanged);
    on<ChatReadThresholdChanged>(_onChatReadThresholdChanged);
    on<ChatEmailHeadersRequested>(_onChatEmailHeadersRequested);
    on<_ChatEmailOriginalContentRequested>(
      _onChatEmailOriginalContentRequested,
      transformer: sequential(),
    );
    on<ChatEmailQuotedTextRequested>(_onChatEmailQuotedTextRequested);
    on<_ChatEmailQuotedTextBatchRequested>(
      _onChatEmailQuotedTextBatchRequested,
      transformer: sequential(),
    );
    on<ChatTypingStarted>(_onChatTypingStarted);
    on<_ChatTypingStopped>(_onChatTypingStopped);
    on<_TypingParticipantsUpdated>(_onTypingParticipantsUpdated);
    on<ChatSettingsUpdated>(_onChatSettingsUpdated);
    on<ChatEmailServiceUpdated>(_onChatEmailServiceUpdated);
    on<ChatMessageSent>(
      _onChatMessageSent,
      transformer: _dedupeConcurrentChatMessageSends(),
    );
    on<ChatMuted>(_onChatMuted);
    on<ChatAxichatInvitePromptDismissed>(
      _onAxichatInvitePromptDismissed,
      transformer: droppable(),
    );
    on<ChatNotificationPreviewSettingChanged>(
      _onChatNotificationPreviewSettingChanged,
    );
    on<ChatNotificationBehaviorChanged>(_onChatNotificationBehaviorChanged);
    on<ChatLoadEarlier>(_onChatLoadEarlier, transformer: droppable());
    on<ChatAttachmentAutoDownloadToggled>(_onChatAttachmentAutoDownloadToggled);
    on<ChatAttachmentAutoDownloadRequested>(
      _onChatAttachmentAutoDownloadRequested,
    );
    on<ChatResponsivityChanged>(_onChatResponsivityChanged);
    on<ChatTypingIndicatorsChanged>(_onChatTypingIndicatorsChanged);
    on<ChatEmailRemoteImagesChanged>(_onChatEmailRemoteImagesChanged);
    on<ChatEmailReadReceiptsChanged>(_onChatEmailReadReceiptsChanged);
    on<ChatEmailComposerWatermarkChanged>(_onChatEmailComposerWatermarkChanged);
    on<ChatEncryptionChanged>(_onChatEncryptionChanged);
    on<ChatRoomBookmarkRetried>(_onChatRoomBookmarkRetried);
    on<ChatEncryptionRepaired>(
      _onChatEncryptionRepaired,
      transformer: droppable(),
    );
    on<ChatCapabilitiesRequested>(_onChatCapabilitiesRequested);
    on<ChatAlertHidden>(_onChatAlertHidden);
    on<ChatContactChanged>(_onChatContactChanged, transformer: sequential());
    on<ChatContactBannerDismissed>(_onChatContactBannerDismissed);
    on<ChatRecipientEmailChatRequested>(_onChatRecipientEmailChatRequested);
    on<ChatMessagePinRequested>(
      _onChatMessagePinRequested,
      transformer: sequential(),
    );
    on<ChatMessageCollectionMembershipChanged>(
      _onChatMessageCollectionMembershipChanged,
      transformer: sequential(),
    );
    on<ChatMessageReactionToggled>(_onChatMessageReactionToggled);
    on<ChatMessageForwardRequested>(_onChatMessageForwardRequested);
    on<ChatForwardDraftConsumed>(_onChatForwardDraftConsumed);
    on<ChatMessageResendRequested>(
      _onChatMessageResendRequested,
      transformer: _dedupeConcurrentResendRequests(),
    );
    on<ChatInviteRequested>(_onChatInviteRequested);
    on<ChatModerationActionRequested>(_onChatModerationActionRequested);
    on<ChatMessageEditRequested>(_onChatMessageEditRequested);
    on<ChatComposerErrorCleared>(_onChatComposerErrorCleared);
    on<ChatAttachmentPicked>(_onChatAttachmentPicked);
    on<ChatPendingAttachmentMetadataDiscarded>(
      _onChatPendingAttachmentMetadataDiscarded,
    );
    on<ChatAttachmentRetryRequested>(_onChatAttachmentRetryRequested);
    on<ChatDemoPendingAttachmentsRequested>(
      _onChatDemoPendingAttachmentsRequested,
    );
    on<ChatViewFilterChanged>(_onChatViewFilterChanged);
    on<ChatRequestAccepted>(
      _onChatRequestAccepted,
      transformer: dedupeConcurrentBy((event) => event.chatId),
    );
    on<ChatProviderSpamRequested>(
      _onChatProviderSpamRequested,
      transformer: dedupeConcurrentBy(
        (event) => (event.chatId, event.stanzaId),
      ),
    );
    on<ChatInviteRevocationRequested>(_onInviteRevocationRequested);
    on<ChatInviteJoinRequested>(_onInviteJoinRequested);
    on<ChatLeaveRoomRequested>(_onLeaveRoomRequested);
    on<ChatDestroyRoomRequested>(_onDestroyRoomRequested);
    on<ChatNicknameChangeRequested>(_onNicknameChangeRequested);
    on<ChatRoomMembersOpened>(_onChatRoomMembersOpened);
    on<ChatRoomAvatarChangeRequested>(
      _onRoomAvatarChangeRequested,
      transformer: sequential(),
    );
    on<ChatContactRenameRequested>(_onContactRenameRequested);
    if (chatId != null) {
      final selectedChatId = _selectedChatId;
      if (selectedChatId == null) return;
      final threadKey =
          _notificationPayloadCodec.encodeChatId(selectedChatId) ??
          selectedChatId.trim();
      if (sessionMode.allowsRemoteActivity && threadKey.isNotEmpty) {
        _notificationService.dismissMessageNotification(threadKey: threadKey);
      }
      _chatSubscription = _chatsService.chatStream(selectedChatId).listen((
        chat,
      ) {
        if (chat == null && state.chat == null) {
          return;
        }
        add(_ChatUpdated(chat));
      });
      add(const _ChatStarted());
    }
    _emailSyncSubscription = _emailService?.syncStateStream.listen(
      (syncState) => add(_EmailSyncStateChanged(syncState)),
    );
    _externalEmailAccountsSubscription = _emailService?.externalAccountsStream
        .listen((_) => add(const _ExternalEmailAccountsUpdated()));
    final initialSyncState = _emailService?.syncState;
    if (initialSyncState != null) {
      add(_EmailSyncStateChanged(initialSyncState));
    }
    final initialContentPreparationSnapshot =
        _emailService?.contentPreparationSnapshot;
    if (initialContentPreparationSnapshot != null) {
      _emailContentPreparationSnapshot = initialContentPreparationSnapshot;
      add(
        _ChatEmailContentPreparationUpdated(initialContentPreparationSnapshot),
      );
    }
    _emailContentPreparationSubscription = _emailService
        ?.contentPreparationStream
        .listen(
          (snapshot) => add(_ChatEmailContentPreparationUpdated(snapshot)),
        );
    final initialOriginalContentSnapshot =
        _emailService?.originalContentSnapshot;
    if (initialOriginalContentSnapshot != null) {
      _emailOriginalContentSnapshot = initialOriginalContentSnapshot;
      add(_ChatEmailOriginalContentUpdated(initialOriginalContentSnapshot));
    }
    _emailOriginalContentSubscription = _emailService?.originalContentStream
        .listen((snapshot) => add(_ChatEmailOriginalContentUpdated(snapshot)));
    if (sessionMode.allowsRemoteActivity) {
      if (messageService case final XmppService xmppService) {
        _xmppService = xmppService;
        _rosterSubscription = xmppService.rosterStream().listen(
          (items) => add(_RosterUpdated(items)),
        );
        add(_XmppConnectionStateChanged(xmppService.connectionState));
        _connectivitySubscription = xmppService.connectivityStream.listen(
          (connectionState) =>
              add(_XmppConnectionStateChanged(connectionState)),
        );
      }
    }
    if (sessionMode.allowsRemoteActivity) {
      _lifecycleListener = AppLifecycleListener(
        onResume: () {
          fireAndForget(
            _handleLifecycleResumed,
            operationName: 'ChatBloc.handleLifecycleResumed',
            loggerName: 'ChatBloc',
          );
        },
      );
    }
  }

  static const messageBatchSize = 50;

  Stream<bool> watchMailboxDeletion(Message message) =>
      _emailService?.watchMailboxDeletion(message) ?? Stream.value(false);

  Future<Chat> _timelineActionOwner(Chat viewer, Message message) async {
    if (viewer.chatId == message.chatId) return viewer;
    final service = _emailService;
    if (service == null || !message.isEmailBacked) {
      throw const FormatException('Message is outside this conversation.');
    }
    return service.sharedSentMessageOwner(message, viewer);
  }

  Future<void> deleteMessageForMe({
    required String viewerId,
    required Message selected,
  }) async {
    final viewer = state.chat;
    if (viewer == null ||
        viewer.chatId != viewerId ||
        _selectedChatId != viewerId) {
      throw XmppMessageException();
    }
    final chat = await _timelineActionOwner(viewer, selected);
    final chatId = chat.chatId;
    final messageId = selected.stanzaID;
    final message = await _messageService.loadMessageByStanzaId(
      messageId,
      chatId: chatId,
    );
    if (state.chat?.chatId != viewerId ||
        message == null ||
        message.chatId != selected.chatId ||
        message.deltaAccountId != selected.deltaAccountId ||
        message.deltaMsgId != selected.deltaMsgId) {
      throw XmppMessageException();
    }
    if (message.isEmailBacked && !chat.isDetachedArchive) {
      final emailService = _emailService;
      if (emailService == null ||
          !await emailService.deleteMessages([message])) {
        throw XmppMessageException();
      }
      return;
    }
    await _messageService.deleteMessagesForMe(
      chatId: chatId,
      messageIds: [messageId],
    );
  }

  static const int _emailMessageBatchSize = 15;
  static const int _emailHydrationResultChunkSize = 4;
  static const int _emptyMessageCount = 0;
  static const NotificationPayloadCodec _notificationPayloadCodec =
      NotificationPayloadCodec();

  bool get _forceAllWithContactViewFilter {
    return _isEmailChat;
  }

  final String? chatId;
  final ChatSessionMode sessionMode;
  late final String? _selectedChatId = switch (chatId?.trim()) {
    final selectedChatId? when selectedChatId.isNotEmpty => selectedChatId,
    _ => null,
  };
  final MessageService _messageService;
  XmppService? _xmppService;
  final LinkedXmppAccountService? _linkedXmppAccountService;
  final ChatsService _chatsService;
  final NotificationService _notificationService;
  EmailService? _emailService;
  final OmemoService? _omemoService;
  final MucService _mucService;
  ChatSettingsSnapshot _settingsSnapshot;

  final Logger _log = Logger('ChatBloc');
  bool _preChatMessagesSeen = false;
  bool _initialStaleUnackedVerifyLaunched = false;
  bool _readViewVisible = false;
  Set<String> _readThresholdMessageIds = const <String>{};
  Set<String> _readThresholdExactEmailMessageIds = const <String>{};
  ({
    String chatId,
    Set<String> thresholdIds,
    Set<String> exactEmailMessageIds,
    bool allowSend,
    bool syncEmailSeen,
    bool deferForUnreadBootstrap,
  })?
  _pendingReadStateSyncRequest;
  Future<void> _readStateSyncQueue = Future<void>.value();

  StreamSubscription<Chat?>? _chatSubscription;
  StreamSubscription<LegacyOmemoDevices>? _encryptionDevicesSubscription;
  StreamSubscription<List<Message>>? _messageSubscription;
  StreamSubscription<List<Message>>? _referencedMessagesSubscription;
  Set<String> _referencedMessageIds = const {};
  int _referencedMessagesGeneration = 0;
  StreamSubscription<List<RelatedChatHistoryPreview>>?
  _relatedChatHistorySubscription;
  DraftCausalToken? _draftRevisionWithoutSubmission;
  String? _relatedChatHistoryPrincipalChatId;
  StreamSubscription<LinkedXmppAccountStatus?>?
  _linkedXmppAccountStatusSubscription;
  String? _linkedXmppAccountStatusJid;
  StreamSubscription<List<PinnedMessageAggregate>>? _pinnedSubscription;
  String? _pinnedMessagesSourceKey;
  String? _lastSeenPinnedMessageSourceKey;
  DateTime? _lastSeenPinnedMessageAt;
  StreamSubscription<RoomState>? _roomSubscription;
  StreamSubscription<List<RosterItem>>? _rosterSubscription;
  StreamSubscription<List<Chat>>? _roomChatsSubscription;
  StreamSubscription<Avatar?>? _roomSelfAvatarSubscription;
  StreamSubscription<List<String>>? _typingParticipantsSubscription;
  StreamSubscription<EmailSyncState>? _emailSyncSubscription;
  StreamSubscription<ExternalEmailAccountsSnapshot>?
  _externalEmailAccountsSubscription;
  StreamSubscription<EmailContentPreparationSnapshot>?
  _emailContentPreparationSubscription;
  StreamSubscription<EmailOriginalContentSnapshot>?
  _emailOriginalContentSubscription;
  StreamSubscription<ConnectionState>? _connectivitySubscription;
  StreamSubscription<Map<String, FileMetadataData?>>? _fileMetadataSubscription;
  Set<String> _trackedFileMetadataIds = const <String>{};
  final Map<String, ({PseudoMessageType type, Map<String, dynamic> data})>
  _calendarAttachmentProjectionsByMetadataId =
      <String, ({PseudoMessageType type, Map<String, dynamic> data})>{};
  var _fileMetadataRetryAttempts = _emptyMessageCount;
  var _fileMetadataSubscriptionCancelling = false;
  var _chatStarted = false;
  var _initialChatSideEffectsStarted = false;
  var _isClosing = false;
  final _chatSettingActionsDetached = Completer<void>();
  String? _retainedMucRoomJid;
  AppLifecycleListener? _lifecycleListener;
  var _currentMessageLimit = messageBatchSize;
  ChatMessageKey? _emailSyncComposerMessage;
  final Set<String> _autoDownloadAttemptedMetadataIds = <String>{};
  final Set<String> _shareContextAttemptedMessageIds = <String>{};
  final Set<String> _prefetchedPeerAvatarJids = <String>{};
  final Set<int> _queuedEmailQuotedTextDeltaIds = <int>{};
  EmailContentPreparationSnapshot _emailContentPreparationSnapshot =
      EmailContentPreparationSnapshot.empty;
  EmailOriginalContentSnapshot _emailOriginalContentSnapshot =
      EmailOriginalContentSnapshot.empty;
  Map<EmailContentJobKey, Message> _pendingUnreadDividerEmailContentMessages =
      const <EmailContentJobKey, Message>{};
  final _pendingUnreadEmailTimelineBodies =
      <
        String,
        ({
          List<Message> messages,
          Map<int, String> fullHtml,
          Future<Map<String, EmailTimelineBody>> preparation,
        })
      >{};
  Future<void> _autoDownloadQueue = Future<void>.value();
  int _messageSubscriptionGeneration = 0;
  List<RosterItem>? _rosterItems;
  Map<String, String>? _roomChatsAvatarSnapshot;
  String? _roomSelfAvatarPath;
  String? _unreadBoundaryMessageId;
  _OpeningEmailUnreadRequested? _openingEmailUnreadRequest;
  ({int accountId, Set<int> ids})? _openingUnreadEmailIds;
  final _emailMessagesDisplayedDuringOpening = <String>{};
  bool _needsUnreadBootstrap = false;
  int? _pendingUnreadBoundaryCount;
  int? _unreadBootstrapRefreshLimit;
  bool _sessionUnreadBoundaryResolved = false;
  bool _unreadBoundaryScrollRequested = false;
  String? _pendingScrollTargetMessageId;
  ChatEvent? _historyJumpRequest;
  final String _chatArchiveSessionId;

  RestartableTimer? _typingTimer;

  bool get encryptionAvailable => _omemoService != null;

  bool get _isEmailChat => state.chat?.defaultTransport.isEmail ?? false;

  int _timelineBatchSizeForChat(Chat chat) =>
      chat.isEmailBacked ? _emailMessageBatchSize : messageBatchSize;

  String? _bareJid(String? jid) {
    return bareAddress(jid);
  }

  Future<void> _handleLifecycleResumed() async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    await _syncEmailChatNoticeForActiveChat();
    await _queueReadStateSync(allowSend: true);
  }

  Future<void> _onChatReadVisibilityChanged(
    ChatReadVisibilityChanged event,
    Emitter<ChatState> _,
  ) async {
    if (_readViewVisible == event.visible) return;
    _readViewVisible = event.visible;
    if (_readViewVisible) await _syncEmailChatNoticeForActiveChat();
  }

  bool _canMarkEmailChatNoticed() =>
      !_isClosing &&
      _readViewVisible &&
      SchedulerBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      !_mustDeferAutomaticReadStateSync;

  Future<void> _syncEmailChatNoticeForActiveChat() async {
    final chat = state.chat;
    final emailService = _emailService;
    if (!sessionMode.allowsRemoteActivity ||
        !_chatStarted ||
        !_canMarkEmailChatNoticed() ||
        chat == null ||
        chat.isDetachedArchive ||
        emailService == null ||
        !emailService.hasInMemoryReconnectContext ||
        !_hasPendingEmailReadState(chat, state.items) ||
        kEnableDemoChats && _messageService.demoOfflineMode) {
      return;
    }
    final stopwatch = Stopwatch()..start();
    final result = await emailService.syncChatNoticeState(
      chat.chatId,
      canMarkNoticed: _canMarkEmailChatNoticed,
    );
    SafeLogging.profileTrace(
      'chat.emailNoticeReadState',
      'end',
      fields: <String, Object?>{
        'chatHash': SafeLogging.profileFingerprint(chat.chatId.trim()),
        'status': result.status.name,
        'requested': result.coreNoticeRequested,
        'accepted': result.coreNoticeAccepted,
        'noticeRequestCount': result.noticeRequestCount,
        'noticeAcceptedCount': result.noticeAcceptedCount,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
  }

  Future<void> _onChatReadThresholdChanged(
    ChatReadThresholdChanged event,
    Emitter<ChatState> _,
  ) async {
    final nextIds = event.messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (setEquals(nextIds, _readThresholdMessageIds) &&
        setEquals(
          event.exactEmailMessageIds,
          _readThresholdExactEmailMessageIds,
        )) {
      return;
    }
    _readThresholdMessageIds = nextIds;
    _readThresholdExactEmailMessageIds = Set.unmodifiable(
      event.exactEmailMessageIds,
    );
    await _queueReadStateSync(
      allowSend:
          SchedulerBinding.instance.lifecycleState == AppLifecycleState.resumed,
      deferForUnreadBootstrap: false,
    );
  }

  Future<void> _queueReadStateSync({
    required bool allowSend,
    bool syncEmailSeen = true,
    bool deferForUnreadBootstrap = true,
  }) {
    if (!sessionMode.allowsRemoteActivity) {
      return Future<void>.value();
    }
    final chat = state.chat;
    if (chat == null) {
      return Future<void>.value();
    }
    final previousRequest = _pendingReadStateSyncRequest;
    final shouldDeferForUnreadBootstrap =
        _readViewVisible &&
        deferForUnreadBootstrap &&
        (previousRequest == null ||
            previousRequest.chatId != chat.chatId ||
            previousRequest.deferForUnreadBootstrap);
    _pendingReadStateSyncRequest = (
      chatId: chat.chatId,
      thresholdIds: _readViewVisible ? _readThresholdMessageIds : const {},
      exactEmailMessageIds: _readViewVisible
          ? _readThresholdExactEmailMessageIds
          : const {},
      allowSend: allowSend,
      syncEmailSeen: syncEmailSeen,
      deferForUnreadBootstrap: shouldDeferForUnreadBootstrap,
    );
    final nextQueue = _readStateSyncQueue.then(
      (_) => _drainReadStateSyncQueue(),
    );
    _readStateSyncQueue = nextQueue.onError<Exception>((_, _) {});
    return nextQueue;
  }

  Future<void> _drainReadStateSyncQueue() async {
    while (true) {
      final request = _pendingReadStateSyncRequest;
      if (request == null) {
        return;
      }
      _pendingReadStateSyncRequest = null;
      await _syncReadStateForCurrentChat(
        chatId: request.chatId,
        thresholdIds: request.thresholdIds,
        exactEmailMessageIds: request.exactEmailMessageIds,
        allowSend: request.allowSend,
        syncEmailSeen: request.syncEmailSeen,
        deferForUnreadBootstrap: request.deferForUnreadBootstrap,
      );
    }
  }

  Future<void> _syncReadStateForCurrentChat({
    required String chatId,
    required Set<String> thresholdIds,
    required Set<String> exactEmailMessageIds,
    required bool allowSend,
    bool syncEmailSeen = true,
    bool deferForUnreadBootstrap = true,
  }) async {
    final chat = state.chat;
    if (!sessionMode.allowsRemoteActivity ||
        !_chatStarted ||
        chat == null ||
        chat.chatId != chatId ||
        _readViewVisible &&
            deferForUnreadBootstrap &&
            _mustDeferAutomaticReadStateSync) {
      return;
    }
    await _syncReadStateForActiveChat(
      chat: chat,
      items: state.items,
      thresholdIds: _readViewVisible ? thresholdIds : const {},
      exactEmailMessageIds: _readViewVisible ? exactEmailMessageIds : const {},
      allowSend: allowSend,
      syncEmailSeen: syncEmailSeen,
    );
  }

  Future<void> _syncReadStateForActiveChat({
    required Chat chat,
    required List<Message> items,
    required Set<String> thresholdIds,
    required Set<String> exactEmailMessageIds,
    required bool allowSend,
    required bool syncEmailSeen,
  }) async {
    if (chat.isDetachedArchive) return;
    final stopwatch = Stopwatch()..start();
    var result = 'completed';
    var scopedCount = 0;
    var unreadCount = 0;
    var thresholdVisibleCount = 0;
    var thresholdUnreadCount = 0;
    var xmppVisibleCount = 0;
    var xmppUpdatedRows = 0;
    var xmppMarkerStatus = XmppReadMarkerSyncStatus.notRequested.name;
    var emailUnreadCount = 0;
    var localEmailDisplayedCandidateCount = 0;
    var seenCandidateCount = 0;
    var seenRequested = false;
    var seenSkippedReason = 'none';
    var seenSyncStatus = 'notRequested';
    try {
      final thresholdMessageIds = thresholdIds;
      final scopedItems = items
          .where((message) => message.chatId == chat.chatId)
          .toList(growable: false);
      scopedCount = scopedItems.length;
      final unreadCandidates = scopedItems
          .where(_isUnreadCandidate)
          .toList(growable: false);
      unreadCount = unreadCandidates.length;
      final thresholdVisibleItems = scopedItems
          .where((message) => thresholdMessageIds.contains(message.stanzaID))
          .toList(growable: false);
      final thresholdOrderByMessageId = <String, int>{};
      var thresholdOrder = 0;
      for (final messageId in thresholdMessageIds) {
        thresholdOrderByMessageId[messageId] = thresholdOrder;
        thresholdOrder += 1;
      }
      thresholdVisibleCount = thresholdVisibleItems.length;
      final thresholdVisibleUnreadCandidates = unreadCandidates
          .where((message) => thresholdMessageIds.contains(message.stanzaID))
          .toList(growable: false);
      thresholdUnreadCount = thresholdVisibleUnreadCandidates.length;
      final xmppVisibleCandidates = chat.defaultTransport.isEmail
          ? const <Message>[]
          : (thresholdVisibleUnreadCandidates
                .where((message) => !message.isEmailBacked)
                .toList(growable: false)
              ..sort(
                (left, right) => _compareMessagesByThresholdOrder(
                  left,
                  right,
                  thresholdOrderByMessageId,
                ),
              ));
      final shouldSendChatReadReceipts =
          !chat.isMessageRequest &&
          (chat.markerResponsive ?? _settingsSnapshot.chatReadReceipts);
      if (_xmppAllowedForChat(chat) && xmppVisibleCandidates.isNotEmpty) {
        xmppVisibleCount = xmppVisibleCandidates.length;
        final xmppResult = await _messageService
            .markVisibleXmppMessagesDisplayed(
              messages: xmppVisibleCandidates,
              chatId: chat.chatId,
              chatType: chat.type,
              markerPolicy: _xmppDisplayedMarkerPolicy(
                chat: chat,
                allowSend: allowSend,
                sendReadReceipts: shouldSendChatReadReceipts,
              ),
              myOccupantJid: state.roomState?.myOccupantJid,
            );
        xmppUpdatedRows = xmppResult.updatedRows;
        xmppMarkerStatus = xmppResult.markerStatus.name;
      }
      final emailUnreadCandidates = unreadCandidates
          .where((message) => message.isEmailBacked)
          .toList(growable: false);
      emailUnreadCount = emailUnreadCandidates.length;
      final localEmailDisplayedCandidates =
          await _emailCandidatesWithRfcSiblings(
            thresholdVisibleItems
                .where((message) => message.isEmailBacked)
                .where(_isUnreadCandidate)
                .toList(growable: false),
            exactEmailMessageIds: exactEmailMessageIds,
          );
      localEmailDisplayedCandidateCount = localEmailDisplayedCandidates.length;
      final remoteEmailSeenCandidates = await _emailCandidatesWithRfcSiblings(
        thresholdVisibleItems
            .where((message) => message.isEmailBacked)
            .where(_countsTowardUnread)
            .toList(growable: false),
        exactEmailMessageIds: exactEmailMessageIds,
        includeAlreadyDisplayed: true,
      );
      final seenCandidates = _emailSeenCandidatesWithDeltaIds(
        remoteEmailSeenCandidates,
      );
      seenCandidateCount = seenCandidates.length;
      Future<void> markLocalEmailDisplayedCandidates() {
        return _messageService.markMessagesDisplayedLocally(
          messages: localEmailDisplayedCandidates,
          chatId: chat.chatId,
          selfJid: selfJid,
          emailSelfJid: state.emailSelfJid,
        );
      }

      if (localEmailDisplayedCandidates.isNotEmpty) {
        if (!_sessionUnreadBoundaryResolved &&
            (_openingEmailUnreadRequest != null ||
                state.initialUnreadBootstrapStatus.isLoading)) {
          _emailMessagesDisplayedDuringOpening.addAll(
            localEmailDisplayedCandidates.map((message) => message.stanzaID),
          );
        }
        await markLocalEmailDisplayedCandidates();
      }

      if (!allowSend) {
        result = 'localOnly';
        return;
      }
      if (!syncEmailSeen) {
        result = 'emailSeenSkipped';
        return;
      }
      final emailService = _emailService;
      if (emailService == null) {
        result = 'noEmailService';
        return;
      }
      if (kEnableDemoChats && _messageService.demoOfflineMode) {
        result = 'demoOffline';
        return;
      }
      if (!emailService.hasInMemoryReconnectContext) {
        seenSkippedReason = 'noReconnectContext';
        result = 'noReconnectContextLocalDisplayed';
        return;
      }
      seenRequested = true;
      final seenResult = await emailService.syncSeenMessages(
        seenCandidates,
        sendReadReceipts:
            !chat.isMessageRequest &&
            (chat.emailReadReceiptsEnabled ??
                _settingsSnapshot.emailReadReceipts),
        chatJidScope: chat.chatId,
      );
      seenSyncStatus = seenResult.status.name;
      if (seenCandidates.isEmpty) {
        result = 'storedSeenDebtDrain';
      }
    } finally {
      SafeLogging.profileTrace(
        'chat.readStateSync',
        'end',
        fields: <String, Object?>{
          'chatHash': SafeLogging.profileFingerprint(chat.chatId.trim()),
          'allowSend': allowSend,
          'result': result,
          'scopedCount': scopedCount,
          'unreadCount': unreadCount,
          'thresholdVisibleCount': thresholdVisibleCount,
          'thresholdUnreadCount': thresholdUnreadCount,
          'xmppVisibleCount': xmppVisibleCount,
          'xmppUpdatedRows': xmppUpdatedRows,
          'xmppMarkerStatus': xmppMarkerStatus,
          'emailUnreadCount': emailUnreadCount,
          'localEmailDisplayedCandidateCount':
              localEmailDisplayedCandidateCount,
          'seenCandidateCount': seenCandidateCount,
          'seenCandidateSource': 'thresholdVisible',
          'seenSkippedReason': seenSkippedReason,
          'seenSyncStatus': seenSyncStatus,
          'seenRequested': seenRequested,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    }
  }

  bool _hasPendingEmailReadState(Chat chat, Iterable<Message> messages) {
    if (messages.any(
      (message) => message.isEmailBacked && _isUnreadCandidate(message),
    )) {
      return true;
    }
    if (chat.defaultTransport.isEmail &&
        chat.unreadCount > _emptyMessageCount) {
      return true;
    }
    return false;
  }

  int _compareMessagesByThresholdOrder(
    Message left,
    Message right,
    Map<String, int> thresholdOrderByMessageId,
  ) {
    final leftOrder = thresholdOrderByMessageId[left.stanzaID];
    final rightOrder = thresholdOrderByMessageId[right.stanzaID];
    if (leftOrder != null && rightOrder != null) {
      final compared = leftOrder.compareTo(rightOrder);
      if (compared != 0) return compared;
    } else if (leftOrder == null && rightOrder != null) {
      return 1;
    } else if (leftOrder != null) {
      return -1;
    }
    return left.stanzaID.compareTo(right.stanzaID);
  }

  Future<List<Message>> _emailCandidatesWithRfcSiblings(
    List<Message> messages, {
    required Set<String> exactEmailMessageIds,
    bool includeAlreadyDisplayed = false,
  }) async {
    if (messages.isEmpty) {
      return const <Message>[];
    }
    final candidatesByMessageId = <String, Message>{};
    for (final message in messages) {
      candidatesByMessageId[message.stanzaID] = message;
      if (message.emailRfcGroupKey == null ||
          exactEmailMessageIds.contains(message.stanzaID)) {
        continue;
      }
      final rfcParts = await _messageService.loadEmailMessagesByRfcGroup(
        message,
      );
      final siblings = message.selectedEmailParts(
        rfcParts.where(message.hasSameEmailRfcGroup).toList(growable: false),
      );
      for (final sibling in siblings) {
        if (exactEmailMessageIds.contains(sibling.stanzaID)) continue;
        if (includeAlreadyDisplayed
            ? !_countsTowardUnread(sibling)
            : !_isUnreadCandidate(sibling)) {
          continue;
        }
        candidatesByMessageId[sibling.stanzaID] = sibling;
      }
    }
    return candidatesByMessageId.values.toList(growable: false);
  }

  List<Message> _emailSeenCandidatesWithDeltaIds(Iterable<Message> messages) {
    final candidatesByDeltaId = <int, Message>{};
    for (final message in messages) {
      final deltaId = message.deltaMsgId;
      if (deltaId == null || deltaId <= 0 || !_countsTowardUnread(message)) {
        continue;
      }
      candidatesByDeltaId.putIfAbsent(deltaId, () => message);
    }
    return candidatesByDeltaId.values.toList(growable: false);
  }

  bool get _mustDeferAutomaticReadStateSync =>
      _needsUnreadBootstrap ||
      _unreadBootstrapRefreshLimit != null ||
      state.initialUnreadBootstrapStatus.isLoading ||
      state.scrollTargetMessageId == unreadDividerScrollTargetMessageId;

  bool _isLinkedXmppChat(Chat chat) {
    final principalJid = normalizedBareAddressValue(_chatsService.myJid);
    return principalJid != null && chat.isLinkedXmppChat(principalJid);
  }

  ChatState _withChatActionAvailability(ChatState source, Chat chat) {
    final xmppService = _xmppService;
    final remoteActionsAvailable =
        sessionMode.allowsRemoteActivity && xmppService != null;
    return _withRosterContactAvailability(
      source.copyWith(
        canManageBlock:
            remoteActionsAvailable && xmppService.canManageChatBlock(chat),
      ),
      chat,
    );
  }

  Future<void> _onAxichatInvitePromptDismissed(
    ChatAxichatInvitePromptDismissed event,
    Emitter<ChatState> emit,
  ) async {
    if (!state.canInviteToAxichat ||
        state.chat?.chatId != event.chatId ||
        state.chat?.invitePromptDismissed == true) {
      return;
    }
    emit(
      state.copyWith(
        axichatInvitePromptStatus: RequestStatus.loading,
        composerError:
            state.composerError ==
                ChatMessageKey.chatAxichatInvitePreferenceFailed
            ? null
            : state.composerError,
      ),
    );
    try {
      await _chatsService.dismissAxichatInvitePrompt(chatId: event.chatId);
      emit(state.copyWith(axichatInvitePromptStatus: RequestStatus.success));
    } on XmppAbortedException {
      emit(
        state.copyWith(
          axichatInvitePromptStatus: RequestStatus.failure,
          composerError: ChatMessageKey.chatAxichatInvitePreferenceFailed,
        ),
      );
    } on XmppUnknownException {
      emit(
        state.copyWith(
          axichatInvitePromptStatus: RequestStatus.failure,
          composerError: ChatMessageKey.chatAxichatInvitePreferenceFailed,
        ),
      );
    }
  }

  ChatState _withRosterContactAvailability(ChatState source, Chat chat) {
    final xmppService = _xmppService;
    if (xmppService == null || !sessionMode.allowsRemoteActivity) {
      return source.copyWith(canAddContact: false, canRemoveContact: false);
    }
    return source.copyWith(
      canAddContact:
          !chat.savedContact && xmppService.canManageChatContact(chat),
      canRemoveContact:
          chat.savedContact && xmppService.canManageChatContact(chat),
    );
  }

  bool _xmppAllowedForChat(Chat chat) {
    if (!sessionMode.allowsRemoteActivity ||
        chat.archived ||
        chat.isDetachedArchive ||
        chat.defaultTransport.isEmail ||
        chat.isAxichatWelcomeThread) {
      return false;
    }
    return normalizedBareAddressValue(chat.accountJid) != null &&
        normalizedBareAddressValue(chat.peerJid) != null;
  }

  XmppDisplayedMarkerPolicy _xmppDisplayedMarkerPolicy({
    required Chat chat,
    required bool allowSend,
    required bool sendReadReceipts,
  }) {
    if (chat.type == ChatType.groupChat || !sendReadReceipts) {
      return XmppDisplayedMarkerPolicy.localOnly;
    }
    return allowSend
        ? XmppDisplayedMarkerPolicy.sendOrQueue
        : XmppDisplayedMarkerPolicy.defer;
  }

  bool _canPageXmppHistory(Chat chat) {
    if (!sessionMode.allowsRemoteActivity ||
        chat.archived ||
        chat.isDetachedArchive ||
        chat.isAxiImServerAnnouncementThread) {
      return false;
    }
    if (_isLinkedXmppChat(chat)) {
      return _linkedXmppAccountService != null &&
          chat.type == ChatType.chat &&
          normalizedBareAddressValue(chat.accountJid) != null &&
          normalizedBareAddressValue(chat.peerJid) != null;
    }
    return _xmppAllowedForChat(chat);
  }

  bool _isLocalOnlyXmppTarget({required String? chatId, Contact? target}) {
    return isAxichatWelcomeThreadJid(chatId) ||
        target?.chat?.isAxichatWelcomeThread == true;
  }

  ChatHistoryPaginationSourceState _xmppPaginationStateFor(
    Chat? chat, {
    ConnectionState? connectionState,
    ChatHistoryPaginationSourceState? previous,
    bool reset = false,
  }) {
    if (chat == null || !_canPageXmppHistory(chat)) {
      return ChatHistoryPaginationSourceState.unavailable;
    }
    if (_isLinkedXmppChat(chat)) {
      if (!reset && previous == ChatHistoryPaginationSourceState.exhausted) {
        return ChatHistoryPaginationSourceState.exhausted;
      }
      return ChatHistoryPaginationSourceState.available;
    }
    final xmppService = _xmppService;
    if (xmppService != null &&
        (connectionState ?? state.xmppConnectionState) !=
            ConnectionState.connected) {
      return ChatHistoryPaginationSourceState.temporarilyUnavailable;
    }
    if (!reset && previous == ChatHistoryPaginationSourceState.exhausted) {
      return ChatHistoryPaginationSourceState.exhausted;
    }
    return ChatHistoryPaginationSourceState.available;
  }

  int _messageProbeLimit(int visibleLimit) => visibleLimit + 1;

  Message resolveReplyTargetForMessage(Message message) {
    final group = _rfcEmailActionGroupFor(message);
    return _replyTargetForRfcEmailGroup(message: message, group: group);
  }

  Future<Message> resolveReplyTargetForMessageAsync(Message message) async {
    final group = await _loadRfcEmailActionGroupFor(message);
    return _replyTargetForRfcEmailGroup(message: message, group: group);
  }

  Future<DraftQuoteTarget?> draftQuoteTargetForMessage(Message message) async {
    final owningChat = await _messageService.loadChat(message.chatId);
    if (owningChat == null) {
      return null;
    }
    return DraftQuoteTarget.fromMessage(
      message: message,
      owningChat: owningChat,
    );
  }

  Message _replyTargetForRfcEmailGroup({
    required Message message,
    required RfcEmailGroup? group,
  }) {
    if (group == null) {
      final html = _resolvedEmailHtmlBodyForMessage(message);
      return html == null ||
              message.retracted ||
              message.chatId != state.chat?.chatId
          ? message
          : message.copyWith(htmlBody: html);
    }
    return group.replyMessage(_resolvedEmailHtmlBodyForMessage);
  }

  Future<void> _prefetchPeerAvatar(Chat chat) async {
    if (chat.type == ChatType.groupChat) return;
    if (!_xmppAllowedForChat(chat)) return;
    if (_isLinkedXmppChat(chat)) return;
    final xmppService = _xmppService;
    if (xmppService == null) return;
    final peerJid = chat.peerJid;
    if (peerJid == null) return;
    final peerKey = normalizedBareAddressValue(peerJid);
    if (peerKey == null || !_prefetchedPeerAvatarJids.add(peerKey)) {
      return;
    }
    try {
      await xmppService.prefetchAvatarForJid(peerJid);
    } on Exception {
      _prefetchedPeerAvatarJids.remove(peerKey);
      rethrow;
    }
  }

  Future<int> _archivedMessageCount(Chat chat) {
    return _messageService.countLocalMessages(
      jid: chat.chatId,
      filter: state.viewFilter,
      includePseudoMessages: false,
    );
  }

  String _nextPendingAttachmentId() => uuid.v4();

  String? _oldestLoadedXmppStanzaId() {
    for (final message in state.items.reversed) {
      if (message.isEmailBacked) {
        continue;
      }
      final stanzaId = message.trimmedStanzaId;
      if (stanzaId != null) {
        return stanzaId;
      }
    }
    return null;
  }

  Future<MamPageResult?> _loadEarlierFromMam() async {
    final chat = state.chat;
    if (chat == null) return null;
    try {
      if (_isLinkedXmppChat(chat)) {
        return await _linkedXmppAccountService
            ?.loadEarlierHistoryForChatSession(
              sessionId: _chatArchiveSessionId,
              chat: chat,
            );
      }
      return await _messageService.loadEarlierFromMamForChatSession(
        sessionId: _chatArchiveSessionId,
        chat: chat,
        fallbackBeforeId: _oldestLoadedXmppStanzaId(),
        filter: state.viewFilter,
        pageSize: messageBatchSize,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamLoadFailedLogMessage, error, stackTrace);
      return const MamPageResult(complete: false);
    }
  }

  Future<Message?> _ensureEmailMessageAvailableLocally({
    required Chat chat,
    required String messageId,
  }) => _messageService.loadMessageByProtocolReferenceId(
    messageId,
    chatId: chat.chatId,
  );

  bool _containsMessageId(Iterable<Message> messages, String messageId) {
    for (final message in messages) {
      if (message.stanzaID == messageId) {
        return true;
      }
    }
    return false;
  }

  Message? _messageForProtocolReference(
    Iterable<Message> messages,
    String messageReferenceId,
  ) {
    for (final message in messages) {
      if (message.referenceIds.contains(messageReferenceId.trim())) {
        return message;
      }
    }
    return null;
  }

  void _indexMessageByReference(Map<String, Message> target, Message message) {
    for (final referenceId in message.referenceIds) {
      target[referenceId] = message;
    }
  }

  String? _storedReplyId(Message message) {
    final value = message.storedReplyId;
    if (value == null || isLegacyWireMessageReferenceValue(value)) {
      return null;
    }
    return value;
  }

  void _emitScrollTargetRequest(Emitter<ChatState> emit, String messageId) {
    emit(
      state.copyWith(
        scrollTargetMessageId: messageId,
        scrollTargetRequestId: state.scrollTargetRequestId + 1,
      ),
    );
  }

  Future<Message?> _ensurePinnedMessageAvailableLocally({
    required Chat chat,
    required String messageId,
  }) async {
    var target = await _messageService.loadMessageByProtocolReferenceId(
      messageId,
      chatId: chat.chatId,
    );
    if (target != null) {
      await _refreshPinnedMessagesFromDatabase(chat);
      return target;
    }
    if (chat.isEmailBacked) {
      target = await _ensureEmailMessageAvailableLocally(
        chat: chat,
        messageId: messageId,
      );
      if (target != null) {
        await _refreshPinnedMessagesFromDatabase(chat);
        return target;
      }
      if (chat.defaultTransport.isEmail) {
        return null;
      }
    }
    if (!_xmppAllowedForChat(chat)) {
      return null;
    }
    try {
      target = await _messageService
          .ensureMessageAvailableFromMamForChatSession(
            sessionId: _chatArchiveSessionId,
            chat: chat,
            messageId: messageId,
            filter: state.viewFilter,
            visibleWindowEmpty: state.items.isEmpty,
            fallbackBeforeId: _oldestLoadedXmppStanzaId(),
            pageSize: messageBatchSize,
          );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamHydrateFailedLogMessage, error, stackTrace);
    }
    if (target != null) {
      await _refreshPinnedMessagesFromDatabase(chat);
    }
    return target;
  }

  Future<Message?> _ensureImportantMessageAvailableLocally({
    required Chat chat,
    required String messageId,
  }) async {
    var target = await _messageService.loadMessageByProtocolReferenceId(
      messageId,
      chatId: chat.chatId,
    );
    if (target != null) {
      return target;
    }
    if (chat.isEmailBacked) {
      target = await _ensureEmailMessageAvailableLocally(
        chat: chat,
        messageId: messageId,
      );
      if (target != null) {
        return target;
      }
      if (chat.defaultTransport.isEmail) {
        return null;
      }
    }
    if (!_xmppAllowedForChat(chat)) {
      return null;
    }
    try {
      return await _messageService.ensureMessageAvailableFromMamForChatSession(
        sessionId: _chatArchiveSessionId,
        chat: chat,
        messageId: messageId,
        filter: state.viewFilter,
        visibleWindowEmpty: state.items.isEmpty,
        fallbackBeforeId: _oldestLoadedXmppStanzaId(),
        pageSize: messageBatchSize,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamHydrateFailedLogMessage, error, stackTrace);
    }
    return null;
  }

  Future<bool> _subscribeThroughMessage({
    required Chat chat,
    required Message target,
    int? minLimit,
    int? maxLimit,
  }) async {
    final timestamp = target.timestamp;
    if (timestamp == null) {
      return false;
    }
    final throughCount = await _messageService.countChatMessagesThrough(
      chat.chatId,
      throughTimestamp: timestamp,
      throughMessageId: target.stanzaID,
      throughDeltaMsgId: target.deltaMsgId,
      filter: state.viewFilter,
    );
    var desiredLimit = throughCount > _currentMessageLimit
        ? throughCount
        : _currentMessageLimit;
    if (minLimit != null && desiredLimit < minLimit) {
      desiredLimit = minLimit;
    }
    if (maxLimit != null && desiredLimit > maxLimit) {
      desiredLimit = maxLimit;
    }
    await _subscribeToMessages(limit: desiredLimit, filter: state.viewFilter);
    return true;
  }

  Future<void> _ensureUnreadWindowLoaded({
    required Chat chat,
    required int desiredWindow,
    required int unreadTargetCount,
  }) async {
    if (unreadTargetCount <= _emptyMessageCount) {
      return;
    }
    if (chat.defaultTransport.isEmail || !_xmppAllowedForChat(chat)) {
      return;
    }
    try {
      await _messageService.ensureArchiveWindowFromMamForChatSession(
        sessionId: _chatArchiveSessionId,
        chat: chat,
        desiredWindow: desiredWindow,
        filter: state.viewFilter,
        visibleWindowEmpty: state.items.isEmpty,
        fallbackBeforeId: _oldestLoadedXmppStanzaId(),
        pageSize: messageBatchSize,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamHydrateFailedLogMessage, error, stackTrace);
    }
  }

  Future<void> _catchUpFromMam() async {
    final chat = state.chat;
    if (chat == null) return;
    try {
      await _messageService.catchUpChatFromMamOnConnectForSession(
        sessionId: _chatArchiveSessionId,
        chat: chat,
        filter: state.viewFilter,
        pageSize: messageBatchSize,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamCatchUpFailedLogMessage, error, stackTrace);
    }
  }

  Future<void> _initializeViewFilter(Emitter<ChatState> emit) async {
    final selectedChatId = _selectedChatId;
    if (selectedChatId == null) return;
    if (_forceAllWithContactViewFilter) return;
    try {
      final filter = await _chatsService.loadChatViewFilter(selectedChatId);
      const forcedFilter = MessageTimelineFilter.allWithContact;
      final effectiveFilter = _forceAllWithContactViewFilter
          ? forcedFilter
          : filter;
      await _applyViewFilter(
        effectiveFilter,
        emit: emit,
        persist: false,
        chatId: selectedChatId,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_viewFilterLoadFailedLogMessage, error, stackTrace);
    }
  }

  Future<void> _applyViewFilter(
    MessageTimelineFilter filter, {
    required Emitter<ChatState> emit,
    required String chatId,
    required bool persist,
  }) async {
    if (state.viewFilter == filter) {
      return;
    }
    final chat = state.chat;
    emit(
      state.copyWith(
        viewFilter: filter,
        hasMoreLocalMessages: false,
        xmppHistoryPaginationState: _xmppPaginationStateFor(chat, reset: true),
      ),
    );
    final resetChat = chat?.chatId == chatId ? chat : null;
    _messageService.resetChatArchiveSession(
      sessionId: _chatArchiveSessionId,
      chat: resetChat,
    );
    await _subscribeToMessages(limit: _currentMessageLimit, filter: filter);
    if (persist && !_forceAllWithContactViewFilter) {
      await _chatsService.saveChatViewFilter(jid: chatId, filter: filter);
    }
  }

  Future<void> _onChatStarted(
    _ChatStarted event,
    Emitter<ChatState> emit,
  ) async {
    if (_chatStarted || _isClosing || chatId == null) {
      return;
    }
    _chatStarted = true;
    await _initializeViewFilter(emit);
    if (_isClosing || emit.isDone) return;
    final chat = state.chat;
    if (chat == null) {
      return;
    }
    final nextViewFilter = chat.defaultTransport.isEmail
        ? MessageTimelineFilter.allWithContact
        : state.viewFilter;
    await _runStartedChatSideEffects(
      chat,
      emit,
      firstChatSideEffects: true,
      typingContextChanged: true,
      pinnedContextChanged: true,
      showXmppCapabilities: _xmppAllowedForChat(chat),
      nextViewFilter: nextViewFilter,
    );
  }

  void _assertOwnsChat(Chat chat) {
    final selectedChatId = _selectedChatId;
    if (selectedChatId == null || selectedChatId != chat.chatId) {
      throw StateError(
        'ChatBloc for $chatId received chat update for ${chat.chatId}',
      );
    }
  }

  Future<void> _hydrateLatestFromMam(Chat chat) async {
    if (_isClosing || !sessionMode.allowsRemoteActivity) return;
    try {
      if (_isLinkedXmppChat(chat)) {
        await _linkedXmppAccountService?.hydrateLatestHistoryForChatSession(
          sessionId: _chatArchiveSessionId,
          chat: chat,
        );
        return;
      }
      await _messageService.hydrateLatestFromMamForChatSessionIfNeeded(
        sessionId: _chatArchiveSessionId,
        chat: chat,
        desiredWindow: _currentMessageLimit,
        filter: state.viewFilter,
        visibleWindowEmpty: state.items.isEmpty,
        pageSize: messageBatchSize,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamHydrateFailedLogMessage, error, stackTrace);
    }
  }

  DateTime get _staleUnackedSendAgainCutoff => DateTime.timestamp().subtract(
    XmppStreamManagementManager.ackTimeoutDuration,
  );

  bool _isSelfMessageForSendAgain(Message message, Chat chat) {
    if (message.isFromAccount(chat.accountJid)) {
      return true;
    }
    if (chat.type == ChatType.groupChat) {
      final roomState =
          state.roomState ?? _mucService.roomStateFor(chat.chatId);
      if (roomState != null) {
        return roomState.isSelfOccupantId(message.senderJid);
      }
      final selfNick = chat.myNickname?.trim();
      final senderNick = addressResourcePart(message.senderJid)?.trim();
      return selfNick != null &&
          selfNick.isNotEmpty &&
          senderNick != null &&
          senderNick == selfNick;
    }
    return false;
  }

  bool _canMutatePinForMessage({
    required Message message,
    required Chat chat,
    required RoomState? roomState,
  }) {
    if (chat.defaultTransport.isEmail ||
        _isLinkedXmppChat(chat) ||
        message.isEmailBacked) {
      return false;
    }
    if (chat.type != ChatType.groupChat) {
      return chat.encryptionProtocol != EncryptionProtocol.omemo;
    }
    return roomState?.canPinMessages ?? false;
  }

  List<Message> _staleUnackedSendAgainCandidatesForMessages(
    Chat chat,
    Iterable<Message> messages,
  ) {
    final candidates = <Message>[];
    for (final message in messages) {
      if (message.isStaleUnackedXmppSendAgainCandidate(
        isSelf: _isSelfMessageForSendAgain(message, chat),
        isEmailChat: chat.defaultTransport.isEmail,
        staleBefore: _staleUnackedSendAgainCutoff,
      )) {
        candidates.add(message);
      }
    }
    return List<Message>.unmodifiable(candidates);
  }

  List<Message> _staleUnackedSendAgainCandidates(Chat chat) {
    return _staleUnackedSendAgainCandidatesForMessages(chat, state.items);
  }

  Future<void> _verifyStaleUnackedMessagesFromMam(
    Chat chat, {
    List<Message>? candidates,
  }) async {
    if (!_xmppAllowedForChat(chat) || _isLinkedXmppChat(chat)) {
      return;
    }
    final verificationCandidates =
        candidates ?? _staleUnackedSendAgainCandidates(chat);
    if (verificationCandidates.isEmpty) {
      return;
    }
    try {
      await _messageService.verifyUnackedMessagesFromMamForChat(
        chat: chat,
        candidates: verificationCandidates,
        pageSize: messageBatchSize,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mamHydrateFailedLogMessage, error, stackTrace);
    }
  }

  void _launchInitialStaleUnackedVerify(Chat chat) {
    if (_initialStaleUnackedVerifyLaunched) {
      return;
    }
    if (!_xmppAllowedForChat(chat)) {
      return;
    }
    final candidates = _staleUnackedSendAgainCandidates(chat);
    if (candidates.isEmpty) {
      return;
    }
    _initialStaleUnackedVerifyLaunched = true;
    unawaited(_verifyStaleUnackedMessagesFromMam(chat, candidates: candidates));
  }

  Future<void> _ensureMucMembership(Chat chat) async {
    if (chat.type != ChatType.groupChat) return;
    if (!_xmppAllowedForChat(chat)) return;
    try {
      await _mucService.ensureJoined(
        roomJid: chat.chatId,
        nickname: chat.myNickname,
        maxHistoryStanzas: 0,
        allowRejoin: true,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_mucMembershipFailedLogMessage, error, stackTrace);
    }
  }

  void _retainMucPresence(Chat chat) {
    if (chat.type != ChatType.groupChat) {
      _releaseRetainedMucPresence();
      return;
    }
    if (!_xmppAllowedForChat(chat)) return;
    final retained = _retainedMucRoomJid;
    if (retained == chat.chatId) return;
    _releaseRetainedMucPresence();
    _mucService.retainRoomPresence(chat.chatId);
    _retainedMucRoomJid = chat.chatId;
  }

  void _releaseRetainedMucPresence() {
    final retained = _retainedMucRoomJid;
    if (retained == null) return;
    _retainedMucRoomJid = null;
    _mucService.releaseRoomPresence(retained);
  }

  Future<void> _onChatRoomMembersOpened(
    ChatRoomMembersOpened event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final chat = state.chat;
    if (chat == null || chat.type != ChatType.groupChat) return;
    final chatId = _bareJid(chat.chatId);
    if (chatId == null) return;
    RoomState roomState =
        _mucService.roomStateFor(chat.chatId) ??
        _mucService.roomStateForOrEmpty(chat.chatId);
    if (_bareJid(state.chat?.chatId) != chatId) return;
    if (emit.isDone) return;
    emit(
      state.copyWith(
        roomState: roomState,
        roomMemberSections: _buildRoomMemberSections(roomState),
      ),
    );
    try {
      roomState = await _mucService.prepareRoomMemberState(
        roomJid: chat.chatId,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_roomStateWarmFailedLogMessage, error, stackTrace);
    }
    if (_bareJid(state.chat?.chatId) != chatId) return;
    if (emit.isDone) return;
    emit(
      state.copyWith(
        roomState: roomState,
        roomMemberSections: _buildRoomMemberSections(roomState),
      ),
    );
    if (emit.isDone) return;
    await _ensureMucMembership(chat);
    if (_bareJid(state.chat?.chatId) != chatId) return;
    if (emit.isDone) return;
    final latestRoomState = _mucService.roomStateFor(chat.chatId) ?? roomState;
    emit(
      state.copyWith(
        roomState: latestRoomState,
        roomMemberSections: _buildRoomMemberSections(latestRoomState),
      ),
    );
    if (emit.isDone) return;
    await _refreshRoomAffiliations(chat: chat, roomState: latestRoomState);
  }

  Future<void> _refreshRoomAffiliations({
    required Chat chat,
    required RoomState roomState,
  }) async {
    if (!roomState.hasSelfPresence) return;
    final roomJid = _bareJid(chat.chatId);
    if (roomJid == null || roomJid.isEmpty) return;
    final affiliation = roomState.myAffiliation;
    Future<void> refreshIfAllowed(
      OccupantAffiliation queriedAffiliation,
      Future<void> Function() refresh,
    ) async {
      if (!affiliation.canAuthoritativelyRefreshAffiliation(
        queriedAffiliation,
      )) {
        return;
      }
      try {
        await refresh();
      } on Exception catch (error, stackTrace) {
        _log.safeFine(
          _roomAffiliationRefreshFailedLogMessage,
          error,
          stackTrace,
        );
      }
    }

    await refreshIfAllowed(
      OccupantAffiliation.member,
      () => _mucService.fetchRoomMembers(roomJid: roomJid),
    );
    await refreshIfAllowed(
      OccupantAffiliation.owner,
      () => _mucService.fetchRoomOwners(roomJid: roomJid),
    );
    await refreshIfAllowed(
      OccupantAffiliation.admin,
      () => _mucService.fetchRoomAdmins(roomJid: roomJid),
    );
  }

  Future<void> _subscribeToMessages({
    required int limit,
    required MessageTimelineFilter filter,
    bool forceXmppFallback = false,
    int? generationOverride,
  }) async {
    final targetChatId = _selectedChatId;
    if (_isClosing ||
        targetChatId == null ||
        generationOverride != null &&
            generationOverride != _messageSubscriptionGeneration) {
      return;
    }
    final generation =
        generationOverride ?? (_messageSubscriptionGeneration += 1);
    final previousSubscription = _messageSubscription;
    _messageSubscription = null;
    await _detachAndCancelSubscription(previousSubscription);
    if (_isClosing || generation != _messageSubscriptionGeneration) {
      return;
    }
    _currentMessageLimit = limit;
    final chat = state.chat;
    final emailService = _emailService;
    final useEmailService =
        !forceXmppFallback && chat?.defaultTransport.isEmail == true;
    final queryLimit = _messageProbeLimit(limit);
    if (useEmailService && emailService != null) {
      _messageSubscription = emailService
          .messageStreamForChat(targetChatId, end: queryLimit, filter: filter)
          .listen(
            (items) => add(_ChatMessagesUpdated(items, generation)),
            onError: (Object error, StackTrace stackTrace) async {
              _log.fine('Email message stream failed', error, stackTrace);
              await _subscribeToMessages(
                limit: limit,
                filter: filter,
                forceXmppFallback: true,
                generationOverride: generation,
              );
            },
          );
      return;
    }
    _messageSubscription = _messageService
        .messageStreamForChat(targetChatId, end: queryLimit, filter: filter)
        .listen((items) => add(_ChatMessagesUpdated(items, generation)));
  }

  bool _readsStoredPinnedMessages(Chat chat) =>
      !sessionMode.allowsRemoteActivity ||
      chat.archived ||
      chat.isDetachedArchive;

  String? _resolvePinnedMessagesChatJid(Chat chat) {
    if (chat.defaultTransport.isEmail || _isLinkedXmppChat(chat)) {
      return null;
    }
    return normalizedBareAddressValue(
      _readsStoredPinnedMessages(chat) ? chat.chatId : chat.peerJid,
    );
  }

  Future<void> _subscribeToPinnedMessages(Chat chat) async {
    if (_isClosing || isClosed) {
      return;
    }
    final sourceKey = _resolvePinnedMessagesChatJid(chat);
    if (_pinnedMessagesSourceKey != sourceKey) {
      _clearLastSeenPinnedMessageCache();
    }
    if (sourceKey != null &&
        _pinnedMessagesSourceKey == sourceKey &&
        _pinnedSubscription != null) {
      return;
    }
    _pinnedMessagesSourceKey = sourceKey;
    final previousSubscription = _pinnedSubscription;
    _pinnedSubscription = null;
    await _detachAndCancelSubscription(previousSubscription);
    if (_isClosing || isClosed) return;
    if (sourceKey == null) {
      _pinnedSubscription = null;
      add(
        const _PinnedMessagesUpdated(
          sourceKey: null,
          items: <PinnedMessageAggregate>[],
        ),
      );
      return;
    }
    late final StreamSubscription<List<PinnedMessageAggregate>> subscription;
    final pinnedMessages = _readsStoredPinnedMessages(chat)
        ? _messageService.storedPinnedMessagesStream(sourceKey)
        : _messageService.pinnedMessagesStream(sourceKey);
    subscription = pinnedMessages.listen(
      (items) =>
          add(_PinnedMessagesUpdated(sourceKey: sourceKey, items: items)),
      onError: (Object error, StackTrace stackTrace) {
        _log.safeFine('Pinned messages stream failed.', error, stackTrace);
        add(_PinnedMessagesLoadFailed(sourceKey));
      },
      onDone: () {
        _log.safeFine('Pinned messages stream closed.');
        if (identical(_pinnedSubscription, subscription)) {
          _pinnedSubscription = null;
        }
      },
    );
    _pinnedSubscription = subscription;
    if (sessionMode.allowsRemoteActivity) {
      unawaited(_syncPinnedMessagesForChat(chat));
    }
  }

  Future<void> _subscribeToTypingParticipants(Chat chat) async {
    if (!_xmppAllowedForChat(chat)) {
      final previousSubscription = _typingParticipantsSubscription;
      _typingParticipantsSubscription = null;
      await _detachAndCancelSubscription(previousSubscription);
      _typingParticipantsSubscription = null;
      return;
    }
    final previousSubscription = _typingParticipantsSubscription;
    _typingParticipantsSubscription = null;
    await _detachAndCancelSubscription(previousSubscription);
    if (isClosed) return;
    _typingParticipantsSubscription = _chatsService
        .typingParticipantsStream(chat.chatId)
        .listen(
          (participants) => add(_TypingParticipantsUpdated(participants)),
        );
  }

  Future<void> _syncPinnedMessagesForChat(Chat chat) async {
    if (!sessionMode.allowsRemoteActivity ||
        chat.archived ||
        chat.isDetachedArchive) {
      return;
    }
    final chatId = normalizedBareAddressValue(chat.peerJid);
    if (chatId == null) {
      return;
    }
    if (chat.isAxichatWelcomeThread) {
      return;
    }
    try {
      await _messageService.syncPinnedMessagesForChat(chatId);
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_pinSyncFailedLogMessage, error, stackTrace);
    }
  }

  Future<void> _detachAndCancelSubscription<T>(
    StreamSubscription<T>? subscription,
  ) async {
    if (subscription == null) {
      return;
    }
    subscription
      ..onData(null)
      ..onError(null)
      ..onDone(null);
    await subscription.cancel();
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    _pendingUnreadEmailTimelineBodies.clear();
    _referencedMessagesGeneration += 1;
    await _detachAndCancelSubscription(_referencedMessagesSubscription);
    _referencedMessagesSubscription = null;
    _chatSettingActionsDetached.complete();
    _clearVisibleEmailContentMessagesForCurrentChat();
    _restageUnresolvedUnreadBoundarySeed();
    _releaseRetainedMucPresence();
    await _detachAndCancelSubscription(_chatSubscription);
    await _detachAndCancelSubscription(_encryptionDevicesSubscription);
    final messageSubscription = _messageSubscription;
    _messageSubscription = null;
    await _detachAndCancelSubscription(messageSubscription);
    final relatedChatHistorySubscription = _relatedChatHistorySubscription;
    _relatedChatHistorySubscription = null;
    await _detachAndCancelSubscription(relatedChatHistorySubscription);
    final linkedXmppAccountStatusSubscription =
        _linkedXmppAccountStatusSubscription;
    _linkedXmppAccountStatusSubscription = null;
    await _detachAndCancelSubscription(linkedXmppAccountStatusSubscription);
    final pinnedSubscription = _pinnedSubscription;
    _pinnedSubscription = null;
    await _detachAndCancelSubscription(pinnedSubscription);
    final roomSubscription = _roomSubscription;
    _roomSubscription = null;
    await _detachAndCancelSubscription(roomSubscription);
    final rosterSubscription = _rosterSubscription;
    _rosterSubscription = null;
    await _detachAndCancelSubscription(rosterSubscription);
    final roomChatsSubscription = _roomChatsSubscription;
    _roomChatsSubscription = null;
    await _detachAndCancelSubscription(roomChatsSubscription);
    final roomSelfAvatarSubscription = _roomSelfAvatarSubscription;
    _roomSelfAvatarSubscription = null;
    await _detachAndCancelSubscription(roomSelfAvatarSubscription);
    final typingParticipantsSubscription = _typingParticipantsSubscription;
    _typingParticipantsSubscription = null;
    await _detachAndCancelSubscription(typingParticipantsSubscription);
    final emailSyncSubscription = _emailSyncSubscription;
    _emailSyncSubscription = null;
    await _detachAndCancelSubscription(emailSyncSubscription);
    final externalEmailAccountsSubscription =
        _externalEmailAccountsSubscription;
    _externalEmailAccountsSubscription = null;
    await _detachAndCancelSubscription(externalEmailAccountsSubscription);
    final emailContentPreparationSubscription =
        _emailContentPreparationSubscription;
    _emailContentPreparationSubscription = null;
    await _detachAndCancelSubscription(emailContentPreparationSubscription);
    final emailOriginalContentSubscription = _emailOriginalContentSubscription;
    _emailOriginalContentSubscription = null;
    await _detachAndCancelSubscription(emailOriginalContentSubscription);
    final connectivitySubscription = _connectivitySubscription;
    _connectivitySubscription = null;
    await _detachAndCancelSubscription(connectivitySubscription);
    final metadataSubscription = _fileMetadataSubscription;
    _fileMetadataSubscription = null;
    _trackedFileMetadataIds = const <String>{};
    _fileMetadataRetryAttempts = _emptyMessageCount;
    _fileMetadataSubscriptionCancelling = true;
    try {
      await metadataSubscription?.cancel();
    } finally {
      _fileMetadataSubscriptionCancelling = false;
    }
    _typingTimer?.cancel();
    _typingTimer = null;
    _autoDownloadAttemptedMetadataIds.clear();
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    _linkedXmppAccountService?.disposeHistoryArchiveSession(
      _chatArchiveSessionId,
    );
    _messageService.disposeChatArchiveSession(_chatArchiveSessionId);
    return super.close();
  }

  void _restageUnresolvedUnreadBoundarySeed() {
    final pendingUnreadBoundaryCount = _pendingUnreadBoundaryCount;
    final chatId = state.chat?.chatId ?? _selectedChatId;
    if (pendingUnreadBoundaryCount == null ||
        pendingUnreadBoundaryCount <= _emptyMessageCount ||
        _sessionUnreadBoundaryResolved ||
        chatId == null ||
        chatId.isEmpty) {
      return;
    }
    _chatsService.stageOpenChatUnreadBoundarySeed(
      chatId: chatId,
      unreadCount: pendingUnreadBoundaryCount,
    );
  }

  Future<void> _onChatUpdated(
    _ChatUpdated event,
    Emitter<ChatState> emit,
  ) async {
    if (_isClosing || isClosed) {
      return;
    }
    final chat = event.chat;
    if (chat == null) {
      _pendingUnreadEmailTimelineBodies.clear();
      _openingEmailUnreadRequest = null;
      _openingUnreadEmailIds = null;
      _emailMessagesDisplayedDuringOpening.clear();
      _referencedMessagesGeneration += 1;
      final referencedSubscription = _referencedMessagesSubscription;
      _referencedMessagesSubscription = null;
      _referencedMessageIds = const {};
      final messageSubscription = _messageSubscription;
      _messageSubscription = null;
      _messageSubscriptionGeneration += 1;
      _clearVisibleEmailContentMessagesForCurrentChat();
      emit(
        state.copyWith(
          chat: null,
          items: const [],
          emailTimelineBodies: const {},
          messagesLoaded: false,
          attachmentMetadataIdsByMessageId: const {},
          attachmentGroupLeaderByMessageId: const {},
          quotedMessagesById: const {},
          pinnedMessages: const [],
          focused: null,
          typingParticipants: const [],
        ),
      );
      await referencedSubscription?.cancel();
      await messageSubscription?.cancel();
      return;
    }
    _assertOwnsChat(chat);
    if (_encryptionDevicesSubscription == null &&
        _omemoService != null &&
        sessionMode.allowsRemoteActivity &&
        chat.defaultTransport.isXmpp &&
        chat.type == ChatType.chat) {
      _encryptionDevicesSubscription = _omemoService
          .encryptionDevicesStream(chat.chatId)
          .listen(
            (devices) => add(_ChatEncryptionDevicesUpdated(devices)),
            onError: (Object error, StackTrace stack) {
              if (error is! LegacyOmemoException) {
                Error.throwWithStackTrace(error, stack);
              }
              add(_ChatEncryptionFailed(error.failure));
            },
          );
    }
    if (state.contactBannerVisible == null &&
        sessionMode.allowsRemoteActivity) {
      try {
        final visible = await _chatsService.chatContactBannerVisible(
          chatId: chat.chatId,
        );
        emit(state.copyWith(contactBannerVisible: visible));
      } on XmppException {
        emit(state.copyWith(contactBannerVisible: !chat.savedContact));
      }
    }
    final chatWasUninitialized = state.chat == null;
    if (chatWasUninitialized || state.chat?.chatId != chat.chatId) {
      if (!chatWasUninitialized) {
        _clearVisibleEmailContentMessagesForCurrentChat();
      }
      _clearPendingUnreadDividerEmailContentMessages();
      _readThresholdMessageIds = const <String>{};
      _readThresholdExactEmailMessageIds = const <String>{};
      _pendingReadStateSyncRequest = null;
      _unreadBoundaryMessageId = null;
    }
    final transportChanged =
        state.chat?.defaultTransport != chat.defaultTransport;
    final initialChatSideEffectsStarting =
        _chatStarted && !_initialChatSideEffectsStarted;
    final paginationContextChanged =
        chatWasUninitialized ||
        state.chat?.chatId != chat.chatId ||
        transportChanged ||
        state.chat?.isEmailBacked != chat.isEmailBacked;
    final previousPinnedSourceKey = state.chat == null
        ? null
        : _resolvePinnedMessagesChatJid(state.chat!);
    final nextPinnedSourceKey = _resolvePinnedMessagesChatJid(chat);
    final typingContextChanged =
        chatWasUninitialized ||
        transportChanged ||
        initialChatSideEffectsStarting;
    final pinnedSourceChanged =
        (_pinnedMessagesSourceKey ?? previousPinnedSourceKey) !=
        nextPinnedSourceKey;
    final pinnedContextChanged =
        chatWasUninitialized ||
        pinnedSourceChanged ||
        (nextPinnedSourceKey != null && _pinnedSubscription == null) ||
        initialChatSideEffectsStarting;
    final resetPinnedMessages =
        !chatWasUninitialized && previousPinnedSourceKey != nextPinnedSourceKey;
    final capabilitiesShouldReset = chatWasUninitialized || transportChanged;
    final showXmppCapabilities = _xmppAllowedForChat(chat);
    final typingShouldClear =
        typingContextChanged || !_xmppAllowedForChat(chat);
    const forcedViewFilter = MessageTimelineFilter.allWithContact;
    final nextViewFilter = chat.defaultTransport.isEmail
        ? forcedViewFilter
        : state.viewFilter;
    final nextRoomState =
        sessionMode.allowsRemoteActivity && chat.type == ChatType.groupChat
        ? state.roomState ?? _mucService.roomStateForOrEmpty(chat.chatId)
        : null;
    final nextRoomMemberSections = nextRoomState == null
        ? const <RoomMemberSection>[]
        : state.roomState == null
        ? _buildRoomMemberSections(nextRoomState)
        : state.roomMemberSections;
    final unreadCount = chat.unreadCount;
    final stagedUnreadCount = sessionMode.allowsRemoteActivity
        ? _initialChatSideEffectsStarted
              ? _chatsService.consumeOpenChatUnreadBoundarySeed(chat.chatId)
              : _chatsService.peekOpenChatUnreadBoundarySeed(chat.chatId)
        : null;
    if (chatWasUninitialized &&
        chat.defaultTransport.isEmail &&
        sessionMode.allowsRemoteActivity &&
        _emailService != null) {
      final request = _OpeningEmailUnreadRequested(
        chat,
        stagedUnreadCount != null && stagedUnreadCount > unreadCount
            ? stagedUnreadCount
            : unreadCount,
      );
      _openingEmailUnreadRequest = request;
      add(request);
    }
    final seededUnreadCount = _openingEmailUnreadRequest != null
        ? null
        : _pendingUnreadBoundaryCount ??
              (stagedUnreadCount != null &&
                      stagedUnreadCount > _emptyMessageCount
                  ? stagedUnreadCount
                  : chatWasUninitialized &&
                        _openingUnreadEmailIds == null &&
                        unreadCount > _emptyMessageCount
                  ? unreadCount
                  : null);
    if (chatWasUninitialized) {
      _needsUnreadBootstrap =
          seededUnreadCount != null && seededUnreadCount > _emptyMessageCount;
      _pendingUnreadBoundaryCount = seededUnreadCount;
    } else if (_openingEmailUnreadRequest == null &&
        !_sessionUnreadBoundaryResolved &&
        _pendingUnreadBoundaryCount == null &&
        stagedUnreadCount != null &&
        stagedUnreadCount > _emptyMessageCount) {
      _pendingUnreadBoundaryCount = stagedUnreadCount;
      _needsUnreadBootstrap = true;
    }
    if (resetPinnedMessages) {
      _clearLastSeenPinnedMessageCache();
    }
    var nextState = state.copyWith(
      chat: chat,
      showAlert: chat.alert != null && state.chat?.alert == null,
      roomState: nextRoomState,
      roomMemberSections: nextRoomState == null
          ? const <RoomMemberSection>[]
          : nextRoomMemberSections,
      xmppOmemoReady:
          chat.defaultTransport.isXmpp &&
          (!_isLinkedXmppChat(chat) ||
              _linkedXmppAccountService?.statuses[chat.accountJid] ==
                  LinkedXmppAccountStatus.connected),
      xmppCapabilities: capabilitiesShouldReset || !showXmppCapabilities
          ? null
          : state.xmppCapabilities,
      typingParticipants: typingShouldClear
          ? const []
          : state.typingParticipants,
      typing: chat.defaultTransport.isEmail ? false : state.typing,
      externalEmailAccount: _externalEmailAccountForChat(chat),
      viewFilter: nextViewFilter,
      hasMoreLocalMessages: paginationContextChanged
          ? false
          : state.hasMoreLocalMessages,
      xmppHistoryPaginationState: _xmppPaginationStateFor(
        chat,
        previous: state.xmppHistoryPaginationState,
        reset: paginationContextChanged,
      ),
      pinnedMessages: resetPinnedMessages
          ? const <PinnedMessageItem>[]
          : state.pinnedMessages,
      pinnedMessagesStatus: resetPinnedMessages
          ? ChatPinnedMessagesStatus.idle
          : state.pinnedMessagesStatus,
      latestPinnedMessageNotice: resetPinnedMessages
          ? null
          : state.latestPinnedMessageNotice,
      lastSeenPinnedMessageAt: resetPinnedMessages
          ? null
          : state.lastSeenPinnedMessageAt,
      unreadBoundaryMessageId: state.unreadBoundaryMessageId,
      initialUnreadBootstrapStatus:
          _openingEmailUnreadRequest != null ||
              (seededUnreadCount != null &&
                  seededUnreadCount > _emptyMessageCount)
          ? ChatInitialUnreadBootstrapStatus.loading
          : paginationContextChanged
          ? ChatInitialUnreadBootstrapStatus.idle
          : state.initialUnreadBootstrapStatus,
    );
    nextState = _withChatActionAvailability(nextState, chat);
    emit(_withEmailContentPreparationProjection(nextState));
    await _syncRelatedChatHistorySubscription(chat, emit);
    if (_isClosing || emit.isDone) return;
    await _syncEmailChatSendingAvailability(chat, emit);
    if (_isClosing || emit.isDone) return;
    await _syncLinkedXmppAccountStatusSubscription(chat, emit);
    if (_isClosing || emit.isDone) return;
    if (!_chatStarted) {
      return;
    }
    await _runStartedChatSideEffects(
      chat,
      emit,
      firstChatSideEffects:
          chatWasUninitialized || initialChatSideEffectsStarting,
      typingContextChanged: typingContextChanged,
      pinnedContextChanged: pinnedContextChanged,
      showXmppCapabilities: showXmppCapabilities,
      nextViewFilter: nextViewFilter,
    );
  }

  Future<void> _onOpeningEmailUnreadRequested(
    _OpeningEmailUnreadRequested event,
    Emitter<ChatState> emit,
  ) async {
    final snapshot = await _emailService?.openingUnreadEmailIds(
      event.chat,
      includeStoredUnread: event.localUnreadCount > 0,
    );
    if (_isClosing ||
        emit.isDone ||
        !identical(event, _openingEmailUnreadRequest) ||
        state.chat?.chatId != event.chat.chatId) {
      return;
    }
    _openingEmailUnreadRequest = null;
    _openingUnreadEmailIds = snapshot;
    final count = snapshot?.ids.length ?? event.localUnreadCount;
    _pendingUnreadBoundaryCount = count > 0 ? count : null;
    _needsUnreadBootstrap = count > 0;
    if (count == 0) {
      _emitInitialUnreadBootstrapStatus(
        ChatInitialUnreadBootstrapStatus.idle,
        emit,
      );
      await _syncEmailChatNoticeForActiveChat();
      return;
    }
    if (_initialChatSideEffectsStarted) {
      await _maybeBootstrapUnreadWindow(
        chat: event.chat,
        filteredOutCount: 0,
        pseudoCount: 0,
        emit: emit,
      );
    }
  }

  Future<void> _syncRelatedChatHistorySubscription(
    Chat chat,
    Emitter<ChatState> emit,
  ) async {
    final principalAccountJid = normalizedBareAddressValue(_chatsService.myJid);
    final accountJid = normalizedBareAddressValue(chat.accountJid);
    final peerJid = normalizedBareAddressValue(chat.peerJid);
    final principalChatId =
        chat.type == ChatType.chat &&
            principalAccountJid != null &&
            accountJid != null &&
            peerJid != null &&
            sameBareAddress(accountJid, principalAccountJid)
        ? chat.chatId
        : null;
    if (principalChatId == _relatedChatHistoryPrincipalChatId &&
        _relatedChatHistorySubscription != null) {
      return;
    }
    final previous = _relatedChatHistorySubscription;
    _relatedChatHistorySubscription = null;
    _relatedChatHistoryPrincipalChatId = principalChatId;
    await _detachAndCancelSubscription(previous);
    if (_isClosing || emit.isDone) return;
    if (principalChatId == null || principalAccountJid == null) {
      if (state.relatedChatHistory.isNotEmpty) {
        emit(state.copyWith(relatedChatHistory: const []));
      }
      return;
    }
    _relatedChatHistorySubscription = _messageService
        .relatedChatHistoryPreviewsStream(
          principalChatId: principalChatId,
          principalAccountJid: principalAccountJid,
        )
        .listen((items) => add(_RelatedChatHistoryUpdated(items)));
  }

  void _onRelatedChatHistoryUpdated(
    _RelatedChatHistoryUpdated event,
    Emitter<ChatState> emit,
  ) {
    if (_isClosing || emit.isDone) return;
    emit(state.copyWith(relatedChatHistory: event.items));
  }

  Future<void> _onExternalEmailAccountsUpdated(
    _ExternalEmailAccountsUpdated event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    if (chat == null) return;
    await _syncEmailChatSendingAvailability(chat, emit);
  }

  Future<void> _syncEmailChatSendingAvailability(
    Chat chat,
    Emitter<ChatState> emit,
  ) async {
    final emailService = _emailService;
    final availability =
        emailService != null &&
            chat.type == ChatType.chat &&
            (chat.supportsEmail ||
                chat.supportsEmailOutboundOverrideForDomain(
                  addressDomainPart(state.emailSelfJid),
                ))
        ? await emailService.sendingAvailabilityForChat(chat.chatId)
        : EmailSendingAvailability.unavailable;
    if (_isClosing || emit.isDone || state.chat?.chatId != chat.chatId) {
      return;
    }
    final account = _externalEmailAccountForChat(chat);
    if (state.emailSendingAvailability != availability ||
        state.externalEmailAccount != account) {
      emit(
        state.copyWith(
          emailSendingAvailability: availability,
          externalEmailAccount: account,
        ),
      );
    }
  }

  ExternalEmailAccountSummary? _externalEmailAccountForChat(Chat chat) {
    if (!chat.defaultTransport.isEmail) return null;
    final accountJid = chat.accountJid;
    if (accountJid == null) return null;
    return _emailService?.externalAccounts.accountFor(accountJid);
  }

  Future<void> _syncLinkedXmppAccountStatusSubscription(
    Chat chat,
    Emitter<ChatState> emit,
  ) async {
    final accountJid =
        sessionMode.allowsRemoteActivity && _isLinkedXmppChat(chat)
        ? normalizedBareAddressValue(chat.accountJid)
        : null;
    if (accountJid == _linkedXmppAccountStatusJid &&
        _linkedXmppAccountStatusSubscription != null) {
      return;
    }
    final previous = _linkedXmppAccountStatusSubscription;
    _linkedXmppAccountStatusSubscription = null;
    _linkedXmppAccountStatusJid = accountJid;
    await _detachAndCancelSubscription(previous);
    if (_isClosing || emit.isDone) return;
    final service = _linkedXmppAccountService;
    if (accountJid == null || service == null) {
      return;
    }
    LinkedXmppAccountStatus? previousStatus;
    _linkedXmppAccountStatusSubscription = service
        .watchStatus(accountJid)
        .listen((status) {
          add(
            _LinkedXmppAccountStatusUpdated(
              accountJid: accountJid,
              status: status,
              statusChanged: previousStatus != status,
            ),
          );
          previousStatus = status;
        });
  }

  Future<void> _onLinkedXmppAccountStatusUpdated(
    _LinkedXmppAccountStatusUpdated event,
    Emitter<ChatState> emit,
  ) async {
    if (_isClosing || emit.isDone || !sessionMode.allowsRemoteActivity) {
      return;
    }
    if (event.accountJid != _linkedXmppAccountStatusJid) {
      return;
    }
    final chat = state.chat;
    if (chat == null ||
        normalizedBareAddressValue(chat.accountJid) != event.accountJid) {
      return;
    }
    final omemoReady = event.status == LinkedXmppAccountStatus.connected;
    final sessionBecameAvailable =
        event.status == LinkedXmppAccountStatus.connected ||
        event.status == LinkedXmppAccountStatus.encryptionUnavailable;
    final canManageBlock = _xmppService?.canManageChatBlock(chat) == true;
    if (!event.statusChanged) {
      if (state.canManageBlock != canManageBlock) {
        emit(state.copyWith(canManageBlock: canManageBlock));
      }
      return;
    }
    if (state.canManageBlock != canManageBlock ||
        state.xmppOmemoReady != omemoReady ||
        sessionBecameAvailable &&
            state.xmppHistoryPaginationState ==
                ChatHistoryPaginationSourceState.temporarilyUnavailable) {
      emit(
        state.copyWith(
          canManageBlock: canManageBlock,
          xmppOmemoReady: omemoReady,
          xmppHistoryPaginationState: sessionBecameAvailable
              ? _xmppPaginationStateFor(
                  chat,
                  previous: state.xmppHistoryPaginationState,
                  reset: true,
                )
              : state.xmppHistoryPaginationState,
        ),
      );
    }
    if (sessionBecameAvailable && _chatStarted && !_isClosing && !emit.isDone) {
      await _hydrateLatestFromMam(chat);
    }
  }

  Future<void> _runStartedChatSideEffects(
    Chat chat,
    Emitter<ChatState> emit, {
    required bool firstChatSideEffects,
    required bool typingContextChanged,
    required bool pinnedContextChanged,
    required bool showXmppCapabilities,
    required MessageTimelineFilter nextViewFilter,
  }) async {
    final runFirstChatSideEffects =
        firstChatSideEffects && !_initialChatSideEffectsStarted;
    _retainMucPresence(chat);
    if (runFirstChatSideEffects) {
      _messageService.resetChatArchiveSession(
        sessionId: _chatArchiveSessionId,
        chat: chat,
      );
    }
    final roomSubscription = _roomSubscription;
    _roomSubscription = null;
    await _detachAndCancelSubscription(roomSubscription);
    final roomChatsSubscription = _roomChatsSubscription;
    _roomChatsSubscription = null;
    await _detachAndCancelSubscription(roomChatsSubscription);
    final roomSelfAvatarSubscription = _roomSelfAvatarSubscription;
    _roomSelfAvatarSubscription = null;
    await _detachAndCancelSubscription(roomSelfAvatarSubscription);
    if (_isClosing || emit.isDone) return;
    if (sessionMode.allowsRemoteActivity && chat.type == ChatType.groupChat) {
      _subscribeRoomMemberSources();
    } else {
      _roomChatsAvatarSnapshot = null;
      _roomSelfAvatarPath = null;
    }
    if (runFirstChatSideEffects) {
      await _subscribeToMessages(
        limit: _timelineBatchSizeForChat(chat),
        filter: nextViewFilter,
      );
      if (sessionMode.allowsRemoteActivity) {
        _chatsService.consumeOpenChatUnreadBoundarySeed(chat.chatId);
      }
      _initialChatSideEffectsStarted = true;
      if (_isClosing || emit.isDone) return;
      await _prefetchPeerAvatar(chat);
      if (_isClosing || emit.isDone) return;
    }
    final pendingUnreadBoundaryCount = _pendingUnreadBoundaryCount;
    if (pendingUnreadBoundaryCount != null &&
        pendingUnreadBoundaryCount > _emptyMessageCount) {
      await _resolveUnreadBoundaryMessageId(
        chat,
        unreadCount: pendingUnreadBoundaryCount,
      );
      if (_isClosing || emit.isDone) return;
    }
    if (state.items.isNotEmpty) {
      final rawBoundary = _resolveStickyUnreadBoundaryMessageId(
        chat: chat,
        messages: state.items,
        storedBoundaryMessageId: _unreadBoundaryMessageId,
        previousBoundaryMessageId: _sessionUnreadBoundaryResolved
            ? state.unreadBoundaryMessageId
            : null,
        pendingUnreadBoundaryCount: _pendingUnreadBoundaryCount,
      );
      final boundary = _resolveVisibleUnreadBoundaryMessageId(
        boundaryMessageId: rawBoundary,
        messages: state.items,
        groupLeaderByMessageId: state.attachmentGroupLeaderByMessageId,
        attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
        emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
        emailTimelineBodies: state.emailTimelineBodies,
      );
      _continueUnreadBootstrapIfNeeded(
        rawBoundaryMessageId: rawBoundary,
        visibleBoundaryMessageId: boundary,
      );
      final nextInitialUnreadBootstrapStatus =
          _nextInitialUnreadBootstrapStatus(
            rawBoundaryMessageId: rawBoundary,
            visibleBoundaryMessageId: boundary,
          );
      if (boundary != state.unreadBoundaryMessageId) {
        final shouldRequestUnreadScroll =
            boundary != null && !_unreadBoundaryScrollRequested;
        if (shouldRequestUnreadScroll) {
          _unreadBoundaryScrollRequested = true;
          _retainPendingUnreadDividerEmailContentMessages(
            _unreadDividerEmailContentMessages(
              messages: state.items,
              unreadBoundaryMessageId: boundary,
              groupLeaderByMessageId: state.attachmentGroupLeaderByMessageId,
              attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
              emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
              emailTimelineBodies: state.emailTimelineBodies,
            ),
          );
          _requestPendingUnreadDividerEmailContentPreparation();
        }
        emit(
          _withEmailContentPreparationProjection(
            state.copyWith(
              unreadBoundaryMessageId: boundary,
              scrollTargetMessageId: shouldRequestUnreadScroll
                  ? unreadDividerScrollTargetMessageId
                  : state.scrollTargetMessageId,
              scrollTargetRequestId: shouldRequestUnreadScroll
                  ? state.scrollTargetRequestId + 1
                  : state.scrollTargetRequestId,
              initialUnreadBootstrapStatus: nextInitialUnreadBootstrapStatus,
            ),
          ),
        );
      } else if (nextInitialUnreadBootstrapStatus !=
          state.initialUnreadBootstrapStatus) {
        emit(
          state.copyWith(
            initialUnreadBootstrapStatus: nextInitialUnreadBootstrapStatus,
          ),
        );
      }
      if (boundary != null) {
        _needsUnreadBootstrap = false;
        _pendingUnreadBoundaryCount = null;
        _sessionUnreadBoundaryResolved = true;
      }
    }
    if (typingContextChanged) {
      await _subscribeToTypingParticipants(chat);
      if (_isClosing || emit.isDone) return;
    }
    if (pinnedContextChanged) {
      await _subscribeToPinnedMessages(chat);
      if (_isClosing || emit.isDone) return;
    }
    if (_canPageXmppHistory(chat)) {
      await _hydrateLatestFromMam(chat);
      if (_isClosing || emit.isDone) return;
    }
    if (!state.messagesLoaded && _preChatMessagesSeen && !emit.isDone) {
      emit(state.copyWith(messagesLoaded: true));
      _launchInitialStaleUnackedVerify(chat);
    }
    if (showXmppCapabilities) {
      final capabilities = await _resolvePeerCapabilities(
        chat,
        forceRefresh: chat.type == ChatType.chat,
      );
      if (_isClosing || emit.isDone) return;
      if (capabilities != null) {
        emit(state.copyWith(xmppCapabilities: capabilities));
      }
    }
    if (_isClosing || emit.isDone) return;
    if (sessionMode.allowsRemoteActivity && chat.type == ChatType.groupChat) {
      final shouldPrimeRoomState =
          runFirstChatSideEffects || state.roomState == null;
      if (shouldPrimeRoomState) {
        await _primeRoomState(chat, emit);
        if (_isClosing || emit.isDone) return;
      }
      await _ensureMucMembership(chat);
      if (_isClosing || emit.isDone) return;
      if (runFirstChatSideEffects) {
        await _mucService.refreshRoomAvatar(chat.chatId);
      }
      if (_isClosing || emit.isDone) return;
      _roomSubscription = _mucService.roomStateStream(chat.chatId).listen((
        room,
      ) {
        add(_RoomStateUpdated(room));
      });
      if (_isClosing || emit.isDone) {
        final roomSubscription = _roomSubscription;
        _roomSubscription = null;
        await _detachAndCancelSubscription(roomSubscription);
        return;
      }
    }
    if (runFirstChatSideEffects) {
      await _syncEmailChatNoticeForActiveChat();
    }
  }

  Future<void> _onChatCapabilitiesRequested(
    ChatCapabilitiesRequested event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    if (chat == null || !_xmppAllowedForChat(chat)) {
      emit(state.copyWith(xmppCapabilities: null));
      return;
    }
    final capabilities = await _resolvePeerCapabilities(
      chat,
      forceRefresh: event.forceRefresh,
    );
    if (capabilities == null) {
      return;
    }
    emit(state.copyWith(xmppCapabilities: capabilities));
  }

  Future<XmppPeerCapabilities?> _resolvePeerCapabilities(
    Chat chat, {
    bool forceRefresh = false,
  }) async {
    if (!_xmppAllowedForChat(chat)) {
      return null;
    }
    try {
      return await _messageService.resolvePeerCapabilitiesForChat(
        chatId: chat.chatId,
        forceRefresh: forceRefresh,
      );
    } on Exception catch (error, stackTrace) {
      _log.safeFine('Failed to resolve peer capabilities', error, stackTrace);
      return null;
    }
  }

  Future<void> _onRoomStateUpdated(
    _RoomStateUpdated event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = _bareJid(state.chat?.chatId);
    if (chatId == null) return;
    if (chatId != _bareJid(event.roomState.roomJid)) return;
    final nextRoomSections = _buildRoomMemberSections(event.roomState);
    emit(
      state.copyWith(
        roomState: event.roomState,
        roomMemberSections: nextRoomSections,
      ),
    );
  }

  void _onRosterUpdated(_RosterUpdated event, Emitter<ChatState> emit) {
    _rosterItems = event.items;
    _refreshRoomMemberSections(emit);
    if (_isClosing || emit.isDone) return;
    final chat = state.chat;
    if (chat == null) return;
    final nextState = _withRosterContactAvailability(state, chat);
    if (nextState != state) {
      emit(nextState);
    }
  }

  void _onRoomChatsUpdated(_RoomChatsUpdated event, Emitter<ChatState> emit) {
    _refreshRoomMemberSections(emit);
  }

  void _onRoomSelfAvatarUpdated(
    _RoomSelfAvatarUpdated event,
    Emitter<ChatState> emit,
  ) {
    _roomSelfAvatarPath = event.avatar?.path;
    _refreshRoomMemberSections(emit);
  }

  void _subscribeRoomMemberSources() {
    final xmppService = _xmppService;
    if (xmppService == null) return;
    _roomChatsAvatarSnapshot = null;
    _roomChatsSubscription = _chatsService.allChatsStream().listen((items) {
      final avatarPaths = _chatAvatarPathsByBareJid(items);
      if (mapEquals(avatarPaths, _roomChatsAvatarSnapshot)) {
        return;
      }
      _roomChatsAvatarSnapshot = avatarPaths;
      add(const _RoomChatsUpdated());
    });
    _roomSelfAvatarSubscription = xmppService.selfAvatarStream.listen(
      (avatar) => add(_RoomSelfAvatarUpdated(avatar)),
    );
    final cachedSelfAvatar = xmppService.cachedSelfAvatar;
    if (cachedSelfAvatar != null) {
      add(_RoomSelfAvatarUpdated(cachedSelfAvatar));
    }
  }

  void _refreshRoomMemberSections(Emitter<ChatState> emit) {
    final roomState = state.roomState;
    if (roomState == null) return;
    emit(
      state.copyWith(roomMemberSections: _buildRoomMemberSections(roomState)),
    );
  }

  List<RoomMemberSection> _buildRoomMemberSections(RoomState roomState) {
    final avatarPathsByBareJid = _buildAvatarPathsByBareJid();
    final selfAvatarPath = _trimmedAvatarPath(
      _roomSelfAvatarPath ?? _xmppService?.cachedSelfAvatar?.path,
    );
    final seen = <String>{};
    final membersByKind = <RoomMemberSectionKind, List<RoomMemberEntry>>{
      RoomMemberSectionKind.owners: <RoomMemberEntry>[],
      RoomMemberSectionKind.admins: <RoomMemberEntry>[],
      RoomMemberSectionKind.moderators: <RoomMemberEntry>[],
      RoomMemberSectionKind.members: <RoomMemberEntry>[],
      RoomMemberSectionKind.participants: <RoomMemberEntry>[],
      RoomMemberSectionKind.visitors: <RoomMemberEntry>[],
    };

    for (final occupant in roomState.occupants.values) {
      if (!seen.add(occupant.occupantId)) continue;
      if (!occupant.hasResolvedMembershipState) continue;
      if (!occupant.isPresent && roomState.isPendingInvitee(occupant)) {
        continue;
      }
      final kind = occupant.memberSectionKind;
      membersByKind[kind]!.add(
        RoomMemberEntry(
          occupant: occupant,
          actions: roomState.moderationActionsFor(occupant),
          avatarPath: _avatarPathForOccupant(
            occupant: occupant,
            roomState: roomState,
            avatarPathsByBareJid: avatarPathsByBareJid,
            selfAvatarPath: selfAvatarPath,
          ),
          directChatJid: roomState.directChatJidForOccupant(occupant),
        ),
      );
    }

    for (final entries in membersByKind.values) {
      entries.sort(
        (a, b) =>
            a.occupant.normalizedNick.compareTo(b.occupant.normalizedNick),
      );
    }

    final sections = <RoomMemberSection>[];
    void addSection(RoomMemberSectionKind kind) {
      final members = membersByKind[kind];
      if (members == null || members.isEmpty) return;
      sections.add(RoomMemberSection(kind: kind, members: members));
    }

    addSection(RoomMemberSectionKind.owners);
    addSection(RoomMemberSectionKind.admins);
    addSection(RoomMemberSectionKind.moderators);
    addSection(RoomMemberSectionKind.members);
    addSection(RoomMemberSectionKind.participants);
    addSection(RoomMemberSectionKind.visitors);
    return sections;
  }

  String? _avatarPathForOccupant({
    required Occupant occupant,
    required RoomState roomState,
    required Map<String, String> avatarPathsByBareJid,
    required String? selfAvatarPath,
  }) {
    if (roomState.isSelfOccupant(occupant)) {
      return selfAvatarPath;
    }
    final bareJid = occupant.normalizedBareRealJid;
    if (bareJid == null) return null;
    return avatarPathsByBareJid[bareJid];
  }

  Map<String, String> _buildAvatarPathsByBareJid() {
    final avatarPaths = <String, String>{};
    for (final item in _rosterItems ?? const <RosterItem>[]) {
      final jid = _normalizedBareJid(item.jid);
      if (jid == null) continue;
      final path = _trimmedAvatarPath(item.avatarPath);
      if (path == null) continue;
      avatarPaths[jid] = path;
    }
    for (final entry in (_roomChatsAvatarSnapshot ?? const {}).entries) {
      avatarPaths.putIfAbsent(entry.key, () => entry.value);
    }
    return avatarPaths;
  }

  Map<String, String> _chatAvatarPathsByBareJid(List<Chat> chats) {
    final avatarPaths = <String, String>{};
    for (final chat in chats) {
      final jid = _normalizedBareJid(chat.peerJid);
      if (jid == null) continue;
      final path = _trimmedAvatarPath(
        chat.avatarPath ?? chat.contactAvatarPath,
      );
      if (path == null) continue;
      avatarPaths[jid] = path;
    }
    return avatarPaths;
  }

  String? _normalizedBareJid(String? jid) {
    final bareJid = _bareJid(jid);
    if (bareJid == null || bareJid.isEmpty) return null;
    return bareJid.trim().toLowerCase();
  }

  String? _trimmedAvatarPath(String? path) {
    final trimmed = path?.trim();
    return trimmed?.isNotEmpty == true ? trimmed : null;
  }

  Future<void> _primeRoomState(Chat chat, Emitter<ChatState> emit) async {
    if (chat.type == ChatType.groupChat) {
      await _mucService.seedDummyRoomData(chat.chatId);
    }
    final cachedRoom = _mucService.roomStateFor(chat.chatId);
    if (cachedRoom != null) {
      await _onRoomStateUpdated(_RoomStateUpdated(cachedRoom), emit);
    }
    try {
      final warmed = await _mucService.prepareRoomMemberState(
        roomJid: chat.chatId,
      );
      if (_bareJid(state.chat?.chatId) != _bareJid(chat.chatId)) return;
      await _onRoomStateUpdated(_RoomStateUpdated(warmed), emit);
    } on Exception catch (error, stackTrace) {
      _log.safeFine(_roomStateWarmFailedLogMessage, error, stackTrace);
    }
  }

  Future<List<PendingAttachment>> _demoPendingAttachmentsForChat({
    required Chat chat,
    required Set<String> existingFileNames,
  }) async {
    if (!kEnableDemoChats) return const <PendingAttachment>[];
    final chatId = _bareJid(chat.chatId);
    if (chatId == null || chatId != DemoChats.groupJid) {
      return const <PendingAttachment>[];
    }
    if (_seededDemoPendingAttachmentJids.contains(chatId)) {
      return const <PendingAttachment>[];
    }
    _seededDemoPendingAttachmentJids.add(chatId);
    final service = _messageService;
    if (service is! XmppService) {
      return const <PendingAttachment>[];
    }
    final pendingToAdd = <PendingAttachment>[];
    final demoAssets = <DemoAttachmentAsset>[
      ...DemoChats.composerAttachments,
      DemoChats.gmailDocAttachment,
      DemoChats.gmailDocAttachment2,
    ];
    for (final asset in demoAssets) {
      if (existingFileNames.contains(asset.fileName)) {
        continue;
      }
      final materialized = await service.materializeDemoAsset(
        assetPath: asset.assetPath,
        fileName: asset.fileName,
      );
      if (materialized == null) {
        continue;
      }
      pendingToAdd.add(
        PendingAttachment(
          id: 'demo-pending-${asset.fileName}',
          attachment: Attachment(
            path: materialized.path,
            fileName: asset.fileName,
            sizeBytes: materialized.sizeBytes,
            mimeType: asset.mimeType,
            width: materialized.width,
            height: materialized.height,
            metadataId: uuid.v4(),
          ),
        ),
      );
      existingFileNames.add(asset.fileName);
    }
    return pendingToAdd;
  }

  Future<void> _onChatMessagesUpdated(
    _ChatMessagesUpdated event,
    Emitter<ChatState> emit,
  ) async {
    if (event.generation != _messageSubscriptionGeneration) {
      return;
    }
    final stopwatch = Stopwatch()..start();
    var result = 'completed';
    var filteredCount = 0;
    var missingQuoteCount = 0;
    var metadataCount = 0;
    var emittedState = false;
    var hydrationQueued = false;
    void traceEnd() {
      SafeLogging.profileTrace(
        'chat.messagesUpdated',
        'end',
        fields: <String, Object?>{
          'chatHash': state.chat == null
              ? null
              : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
          'result': result,
          'inputCount': event.items.length,
          'filteredCount': filteredCount,
          'missingQuoteCount': missingQuoteCount,
          'metadataCount': metadataCount,
          'emittedState': emittedState,
          'hydrationQueued': hydrationQueued,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    }

    final readStateWasDeferred = _mustDeferAutomaticReadStateSync;
    SafeLogging.profileTrace(
      'chat.messagesUpdated',
      'start',
      fields: <String, Object?>{
        'chatHash': state.chat == null
            ? null
            : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
        'inputCount': event.items.length,
        'emailBacked': _emailBackedMessageCount(event.items),
        'undisplayed': _undisplayedMessageCount(event.items),
      },
    );
    _unreadBootstrapRefreshLimit = null;
    final chat = state.chat;
    final isFirstLoadForChat = chat != null && !state.messagesLoaded;
    final shouldAwaitPageEnrichment = event.awaitPageEnrichment;
    final pendingUnreadBoundaryCount = _pendingUnreadBoundaryCount;
    var prepared = await _prepareVisibleChatMessagePage(
      sourceItems: event.items,
      loadAttachmentEnrichment: false,
    );
    var filteredItems = _messagesWithCalendarAttachmentProjections(
      messages: prepared.items,
      attachmentMetadataIdsByMessageId: prepared.attachmentsByMessageId,
    );
    var hasMoreLocalMessages = prepared.hasMoreLocalMessages;
    var preparedSourceCount = prepared.sourceCount;
    filteredCount = filteredItems.length;
    if (emit.isDone) {
      result = 'emitDoneAfterPrepare';
      traceEnd();
      return;
    }
    if (event.generation != _messageSubscriptionGeneration) {
      result = 'staleGenerationAfterPrepare';
      traceEnd();
      return;
    }
    if (chat == null) {
      _preChatMessagesSeen = true;
    } else {
      _preChatMessagesSeen = false;
    }
    final updatedQuotedMessages = _quotedMessagesForPresentation(filteredItems);
    final missingQuoteIds = _quotedReferenceIdsForMessages(
      filteredItems,
    ).where((id) => !updatedQuotedMessages.containsKey(id)).toSet();
    missingQuoteCount = missingQuoteIds.length;
    final storedBoundaryMessageId = _unreadBoundaryMessageId;
    final rawUnreadBoundary = _resolveStickyUnreadBoundaryMessageId(
      chat: state.chat,
      messages: filteredItems,
      storedBoundaryMessageId: storedBoundaryMessageId,
      previousBoundaryMessageId: _sessionUnreadBoundaryResolved
          ? state.unreadBoundaryMessageId
          : null,
      pendingUnreadBoundaryCount: _pendingUnreadBoundaryCount,
    );
    final bodyPreparation = _prepareEmailTimelineBodiesForUnreadBoundary(
      rawUnreadBoundary,
      filteredItems,
    );
    final preparedBodies = bodyPreparation == null
        ? null
        : await bodyPreparation;
    if (bodyPreparation != null &&
        (emit.isDone || event.generation != _messageSubscriptionGeneration)) {
      result = 'staleAfterEmailTimelinePreparation';
      traceEnd();
      return;
    }
    final emailTimelineBodies = _mergeUnreadEmailTimelineBodies(preparedBodies);
    final unreadBoundary = _resolveVisibleUnreadBoundaryMessageId(
      boundaryMessageId: rawUnreadBoundary,
      messages: filteredItems,
      groupLeaderByMessageId: prepared.groupLeaderByMessageId,
      attachmentsByMessageId: prepared.attachmentsByMessageId,
      emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
      emailTimelineBodies: emailTimelineBodies,
    );
    _continueUnreadBootstrapIfNeeded(
      rawBoundaryMessageId: rawUnreadBoundary,
      visibleBoundaryMessageId: unreadBoundary,
    );
    final nextInitialUnreadBootstrapStatus = _nextInitialUnreadBootstrapStatus(
      rawBoundaryMessageId: rawUnreadBoundary,
      visibleBoundaryMessageId: unreadBoundary,
    );
    if (unreadBoundary != null) {
      _needsUnreadBootstrap = false;
      _pendingUnreadBoundaryCount = null;
      _sessionUnreadBoundaryResolved = true;
    }
    final shouldRequestUnreadScroll =
        unreadBoundary != null && !_unreadBoundaryScrollRequested;
    if (shouldRequestUnreadScroll) {
      _unreadBoundaryScrollRequested = true;
    }
    final nextMetadataIds = _metadataIdsForState(
      messages: filteredItems,
      attachmentsByMessageId: prepared.attachmentsByMessageId,
      pinnedMessages: state.pinnedMessages,
    );
    metadataCount = nextMetadataIds.length;
    if (emit.isDone) {
      result = 'emitDoneBeforeState';
      traceEnd();
      return;
    }
    final nextFileMetadataById = _pruneFileMetadataById(
      metadataIds: nextMetadataIds,
      existing: state.fileMetadataById,
    );
    final pendingScrollTargetMessageId = _pendingScrollTargetMessageId;
    final shouldEmitScrollTarget =
        pendingScrollTargetMessageId != null &&
        _containsMessageId(filteredItems, pendingScrollTargetMessageId);
    if (shouldEmitScrollTarget) {
      _pendingScrollTargetMessageId = null;
    }
    final nextScrollTargetMessageId = shouldEmitScrollTarget
        ? pendingScrollTargetMessageId
        : state.scrollTargetMessageId;
    if (shouldRequestUnreadScroll) {
      _retainPendingUnreadDividerEmailContentMessages(
        _unreadDividerEmailContentMessages(
          messages: filteredItems,
          unreadBoundaryMessageId: unreadBoundary,
          groupLeaderByMessageId: prepared.groupLeaderByMessageId,
          attachmentsByMessageId: prepared.attachmentsByMessageId,
          emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
          emailTimelineBodies: emailTimelineBodies,
        ),
      );
      _requestPendingUnreadDividerEmailContentPreparation();
    }
    final focused = state.focused;
    var focusedMessage = focused;
    if (focused != null &&
        focused.stanzaID.trim().isNotEmpty &&
        chat != null &&
        state.chat?.chatId == chat.chatId &&
        focused.chatId == chat.chatId) {
      for (final message in event.items) {
        if (message.chatId == chat.chatId &&
            message.stanzaID == focused.stanzaID) {
          focusedMessage = message;
          break;
        }
      }
    }
    final previousMessagesWithoutSpamFailure = {
      for (final message in state.items)
        if (!message.providerSpamMoveFailed)
          (chatId: message.chatId, stanzaId: message.stanzaID),
    };
    var nextMessageState = _withEmailContentPreparationProjection(
      state.copyWith(
        items: filteredItems,
        emailTimelineBodies: emailTimelineBodies,
        focused: focusedMessage,
        messagesLoaded:
            chat != null &&
            (state.messagesLoaded || !shouldAwaitPageEnrichment),
        hasMoreLocalMessages: hasMoreLocalMessages,
        attachmentMetadataIdsByMessageId: prepared.attachmentsByMessageId,
        attachmentGroupLeaderByMessageId: prepared.groupLeaderByMessageId,
        fileMetadataById: nextFileMetadataById,
        quotedMessagesById: updatedQuotedMessages,
        unreadBoundaryMessageId: unreadBoundary,
        scrollTargetMessageId: shouldRequestUnreadScroll
            ? unreadDividerScrollTargetMessageId
            : nextScrollTargetMessageId,
        scrollTargetRequestId:
            shouldRequestUnreadScroll || shouldEmitScrollTarget
            ? state.scrollTargetRequestId + 1
            : state.scrollTargetRequestId,
        initialUnreadBootstrapStatus: nextInitialUnreadBootstrapStatus,
      ),
    );
    if (chat != null &&
        filteredItems.any(
          (message) =>
              message.providerSpamMoveFailed &&
              previousMessagesWithoutSpamFailure.contains((
                chatId: message.chatId,
                stanzaId: message.stanzaID,
              )),
        )) {
      nextMessageState = _attachToast(
        nextMessageState,
        const ChatToast(
          message: ChatMessageKey.providerSpamMoveFailed,
          variant: ChatToastVariant.warning,
        ),
      );
    }
    emit(nextMessageState);
    emittedState = true;
    if (chat == null) {
      result = 'noChat';
      traceEnd();
      return;
    }
    if (emit.isDone) {
      result = 'emitDoneAfterState';
      traceEnd();
      return;
    }
    if (isFirstLoadForChat) {
      _launchInitialStaleUnackedVerify(chat);
    }
    if (shouldAwaitPageEnrichment) {
      hydrationQueued = await _applyChatMessagePageEnrichment(
        sourceItems: event.items,
        generation: event.generation,
        chatId: chat.chatId,
        limit: _currentMessageLimit,
        filter: state.viewFilter,
        pendingUnreadBoundaryCount: pendingUnreadBoundaryCount,
        emit: emit,
      );
      if (!emit.isDone &&
          event.awaitPageEnrichment &&
          state.loadEarlierStatus.isLoading) {
        emit(state.copyWith(loadEarlierStatus: RequestStatus.success));
      }
    } else {
      add(
        _ChatMessagePageEnrichmentRequested(
          sourceItems: event.items,
          generation: event.generation,
          chatId: chat.chatId,
          limit: _currentMessageLimit,
          filter: state.viewFilter,
          pendingUnreadBoundaryCount: pendingUnreadBoundaryCount,
        ),
      );
      _requestPresentationHydrationForMessages(
        filteredItems,
        missingQuoteIds: missingQuoteIds,
        metadataIds: nextMetadataIds,
        syncFileMetadata: true,
      );
      hydrationQueued = true;
    }
    await _maybeBootstrapUnreadWindow(
      chat: chat,
      filteredOutCount: preparedSourceCount - filteredItems.length,
      pseudoCount: filteredItems
          .where((message) => message.pseudoMessageType != null)
          .length,
      emit: emit,
    );
    if (readStateWasDeferred && !_mustDeferAutomaticReadStateSync) {
      await _syncEmailChatNoticeForActiveChat();
    }
    if (emit.isDone) {
      result = 'emitDoneAfterBootstrap';
      traceEnd();
      return;
    }
    traceEnd();
  }

  Future<void> _onChatMessagePageEnrichmentRequested(
    _ChatMessagePageEnrichmentRequested event,
    Emitter<ChatState> emit,
  ) async {
    await _applyChatMessagePageEnrichment(
      sourceItems: event.sourceItems,
      generation: event.generation,
      chatId: event.chatId,
      limit: event.limit,
      filter: event.filter,
      pendingUnreadBoundaryCount: event.pendingUnreadBoundaryCount,
      emit: emit,
    );
  }

  Future<bool> _applyChatMessagePageEnrichment({
    required List<Message> sourceItems,
    required int generation,
    required String chatId,
    required int limit,
    required MessageTimelineFilter filter,
    required int? pendingUnreadBoundaryCount,
    required Emitter<ChatState> emit,
  }) async {
    bool staleRequest() {
      return generation != _messageSubscriptionGeneration ||
          _currentMessageLimit != limit ||
          state.chat?.chatId != chatId ||
          state.viewFilter != filter;
    }

    if (staleRequest()) {
      return false;
    }
    if (state.chat == null) {
      return false;
    }
    final prepared = await _prepareVisibleChatMessagePage(
      sourceItems: sourceItems,
      loadAttachmentEnrichment: true,
    );
    if (emit.isDone || staleRequest()) {
      return false;
    }
    final filteredItems = _messagesWithCalendarAttachmentProjections(
      messages: prepared.items,
      attachmentMetadataIdsByMessageId: prepared.attachmentsByMessageId,
    );
    final updatedQuotedMessages = _quotedMessagesForPresentation(filteredItems);
    final missingQuoteIds = _quotedReferenceIdsForMessages(
      filteredItems,
    ).where((id) => !updatedQuotedMessages.containsKey(id)).toSet();
    final enrichmentPendingUnreadBoundaryCount = pendingUnreadBoundaryCount;
    final rawUnreadBoundary = _resolveStickyUnreadBoundaryMessageId(
      chat: state.chat,
      messages: filteredItems,
      storedBoundaryMessageId: _unreadBoundaryMessageId,
      previousBoundaryMessageId:
          enrichmentPendingUnreadBoundaryCount == null &&
              _sessionUnreadBoundaryResolved
          ? state.unreadBoundaryMessageId
          : null,
      pendingUnreadBoundaryCount:
          enrichmentPendingUnreadBoundaryCount ?? _pendingUnreadBoundaryCount,
    );
    final bodyPreparation = _prepareEmailTimelineBodiesForUnreadBoundary(
      rawUnreadBoundary,
      filteredItems,
    );
    final preparedBodies = bodyPreparation == null
        ? null
        : await bodyPreparation;
    if (bodyPreparation != null && (emit.isDone || staleRequest())) {
      return false;
    }
    final emailTimelineBodies = _mergeUnreadEmailTimelineBodies(preparedBodies);
    final unreadBoundary = _resolveVisibleUnreadBoundaryMessageId(
      boundaryMessageId: rawUnreadBoundary,
      messages: filteredItems,
      groupLeaderByMessageId: prepared.groupLeaderByMessageId,
      attachmentsByMessageId: prepared.attachmentsByMessageId,
      emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
      emailTimelineBodies: emailTimelineBodies,
    );
    _continueUnreadBootstrapIfNeeded(
      rawBoundaryMessageId: rawUnreadBoundary,
      visibleBoundaryMessageId: unreadBoundary,
    );
    final nextInitialUnreadBootstrapStatus = _nextInitialUnreadBootstrapStatus(
      rawBoundaryMessageId: rawUnreadBoundary,
      visibleBoundaryMessageId: unreadBoundary,
    );
    if (unreadBoundary != null) {
      _needsUnreadBootstrap = false;
      _pendingUnreadBoundaryCount = null;
      _sessionUnreadBoundaryResolved = true;
    }
    final shouldRequestUnreadScroll =
        unreadBoundary != null && !_unreadBoundaryScrollRequested;
    if (shouldRequestUnreadScroll) {
      _unreadBoundaryScrollRequested = true;
    }
    final nextMetadataIds = _metadataIdsForState(
      messages: filteredItems,
      attachmentsByMessageId: prepared.attachmentsByMessageId,
      pinnedMessages: state.pinnedMessages,
    );
    final nextFileMetadataById = _pruneFileMetadataById(
      metadataIds: nextMetadataIds,
      existing: state.fileMetadataById,
    );
    final pendingScrollTargetMessageId = _pendingScrollTargetMessageId;
    final shouldEmitScrollTarget =
        pendingScrollTargetMessageId != null &&
        _containsMessageId(filteredItems, pendingScrollTargetMessageId);
    if (shouldEmitScrollTarget) {
      _pendingScrollTargetMessageId = null;
    }
    final nextScrollTargetMessageId = shouldEmitScrollTarget
        ? pendingScrollTargetMessageId
        : state.scrollTargetMessageId;
    if (shouldRequestUnreadScroll) {
      _retainPendingUnreadDividerEmailContentMessages(
        _unreadDividerEmailContentMessages(
          messages: filteredItems,
          unreadBoundaryMessageId: unreadBoundary,
          groupLeaderByMessageId: prepared.groupLeaderByMessageId,
          attachmentsByMessageId: prepared.attachmentsByMessageId,
          emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
          emailTimelineBodies: emailTimelineBodies,
        ),
      );
      _requestPendingUnreadDividerEmailContentPreparation();
    }
    emit(
      _withEmailContentPreparationProjection(
        state.copyWith(
          items: filteredItems,
          emailTimelineBodies: emailTimelineBodies,
          messagesLoaded: true,
          hasMoreLocalMessages: prepared.hasMoreLocalMessages,
          attachmentMetadataIdsByMessageId: prepared.attachmentsByMessageId,
          attachmentGroupLeaderByMessageId: prepared.groupLeaderByMessageId,
          fileMetadataById: nextFileMetadataById,
          quotedMessagesById: updatedQuotedMessages,
          unreadBoundaryMessageId: unreadBoundary,
          scrollTargetMessageId: shouldRequestUnreadScroll
              ? unreadDividerScrollTargetMessageId
              : nextScrollTargetMessageId,
          scrollTargetRequestId:
              shouldRequestUnreadScroll || shouldEmitScrollTarget
              ? state.scrollTargetRequestId + 1
              : state.scrollTargetRequestId,
          initialUnreadBootstrapStatus: nextInitialUnreadBootstrapStatus,
        ),
      ),
    );
    if (emit.isDone || staleRequest()) {
      return true;
    }
    _requestPresentationHydrationForMessages(
      filteredItems,
      missingQuoteIds: missingQuoteIds,
      metadataIds: nextMetadataIds,
      syncFileMetadata: true,
    );
    return true;
  }

  bool _reportVisibleEmailContentMessages(Iterable<Message> messages) {
    final emailService = _emailService;
    if (emailService == null) {
      return false;
    }
    final chatId = state.chat?.chatId ?? _selectedChatId;
    if (chatId == null || chatId.trim().isEmpty) {
      return false;
    }
    final messagesByKey = <EmailContentJobKey, Message>{};
    final visible = _timelineVisibility();
    void addMessage(Message message) {
      if (!visible(message)) {
        return;
      }
      if (!_messageNeedsVisibleEmailContentPreparation(message)) {
        return;
      }
      final key = _emailContentJobKey(message);
      if (key != null) {
        messagesByKey[key] = message;
      }
    }

    for (final message in messages) {
      addMessage(message);
    }
    final visibleMessages = messagesByKey.values.toList(growable: false);
    emailService.reportVisibleEmailContentMessages(
      chatId: chatId,
      messages: visibleMessages,
    );
    return visibleMessages.isNotEmpty;
  }

  bool _messageNeedsVisibleEmailContentPreparation(Message message) {
    if (!message.isEmailBacked ||
        (message.rfc822BodyContentUnavailable &&
            message.hasCurrentEmailBodyProjection)) {
      return false;
    }
    if (!_messageHasProjectedAttachments(message)) {
      return true;
    }
    final hasReadableText =
        message.body?.trim().isNotEmpty == true ||
        message.subject?.trim().isNotEmpty == true;
    if (hasReadableText) {
      return true;
    }
    if (HtmlContentCodec.normalizeHtml(message.htmlBody) != null) {
      return true;
    }
    return false;
  }

  bool _messageHasProjectedAttachments(Message message) {
    final attachmentIds =
        state.attachmentMetadataIdsByMessageId[_messageKey(message)];
    if (attachmentIds?.any((id) => id.trim().isNotEmpty) == true) {
      return true;
    }
    final fallbackId = message.fileMetadataID?.trim();
    return fallbackId != null && fallbackId.isNotEmpty;
  }

  void _refreshEmailContentPreparationSnapshot() {
    final snapshot = _emailService?.contentPreparationSnapshot;
    if (snapshot != null) {
      _emailContentPreparationSnapshot = snapshot;
    }
  }

  void _continueUnreadBootstrapIfNeeded({
    required String? rawBoundaryMessageId,
    required String? visibleBoundaryMessageId,
  }) {
    if (visibleBoundaryMessageId != null ||
        state.initialUnreadBootstrapStatus ==
            ChatInitialUnreadBootstrapStatus.exhausted) {
      return;
    }
    final pendingCount = _pendingUnreadBoundaryCount;
    if ((pendingCount != null && pendingCount > _emptyMessageCount) ||
        rawBoundaryMessageId?.trim().isNotEmpty == true) {
      _needsUnreadBootstrap = true;
    }
  }

  ChatInitialUnreadBootstrapStatus _nextInitialUnreadBootstrapStatus({
    required String? rawBoundaryMessageId,
    required String? visibleBoundaryMessageId,
  }) {
    if (visibleBoundaryMessageId != null) {
      return ChatInitialUnreadBootstrapStatus.ready;
    }
    if (state.initialUnreadBootstrapStatus ==
        ChatInitialUnreadBootstrapStatus.exhausted) {
      return ChatInitialUnreadBootstrapStatus.exhausted;
    }
    final pendingCount = _pendingUnreadBoundaryCount;
    if (_needsUnreadBootstrap ||
        (pendingCount != null && pendingCount > _emptyMessageCount) ||
        rawBoundaryMessageId?.trim().isNotEmpty == true) {
      return ChatInitialUnreadBootstrapStatus.loading;
    }
    return state.initialUnreadBootstrapStatus;
  }

  void _emitInitialUnreadBootstrapStatus(
    ChatInitialUnreadBootstrapStatus status,
    Emitter<ChatState> emit,
  ) {
    final shouldClearUnreadDividerScroll =
        status == ChatInitialUnreadBootstrapStatus.exhausted &&
        state.scrollTargetMessageId == unreadDividerScrollTargetMessageId;
    if (emit.isDone ||
        (state.initialUnreadBootstrapStatus == status &&
            !shouldClearUnreadDividerScroll)) {
      return;
    }
    emit(
      state.copyWith(
        initialUnreadBootstrapStatus: status,
        scrollTargetMessageId: shouldClearUnreadDividerScroll
            ? null
            : state.scrollTargetMessageId,
      ),
    );
  }

  void _clearVisibleEmailContentMessagesForCurrentChat() {
    final chatId = state.chat?.chatId ?? _selectedChatId;
    if (chatId == null || chatId.trim().isEmpty) {
      return;
    }
    _emailService?.clearVisibleEmailContentMessages(chatId);
  }

  void _retainPendingUnreadDividerEmailContentMessages(
    Iterable<Message> messages,
  ) {
    final retained = <EmailContentJobKey, Message>{};
    for (final message in messages) {
      if (!_messageBelongsToCurrentChat(message)) {
        continue;
      }
      if (!_messageNeedsVisibleEmailContentPreparation(message)) {
        continue;
      }
      final key = _emailContentJobKey(message);
      if (key != null) {
        retained[key] = message;
      }
    }
    _pendingUnreadDividerEmailContentMessages =
        Map<EmailContentJobKey, Message>.unmodifiable(retained);
  }

  void _clearPendingUnreadDividerEmailContentMessages() {
    if (_pendingUnreadDividerEmailContentMessages.isEmpty) {
      return;
    }
    _pendingUnreadDividerEmailContentMessages =
        const <EmailContentJobKey, Message>{};
  }

  void _requestPendingUnreadDividerEmailContentPreparation() {
    final emailService = _emailService;
    if (emailService == null ||
        _pendingUnreadDividerEmailContentMessages.isEmpty) {
      return;
    }
    for (final message in _pendingUnreadDividerEmailContentMessages.values) {
      unawaited(
        emailService
            .requestEmailContentPreparation(
              message,
              priority: EmailContentPreparationPriority.manual,
            )
            .catchError((Object error, StackTrace stackTrace) {
              _log.fine(
                'Initial unread email content preparation failed.',
                error,
                stackTrace,
              );
              return false;
            }),
      );
    }
    _refreshEmailContentPreparationSnapshot();
  }

  List<Message> _unreadDividerEmailContentMessages({
    required List<Message> messages,
    required String? unreadBoundaryMessageId,
    required Map<String, String> groupLeaderByMessageId,
    required Map<String, List<String>> attachmentsByMessageId,
    required Map<int, String> emailFullHtmlByDeltaId,
    required Map<String, EmailTimelineBody> emailTimelineBodies,
  }) {
    if (unreadBoundaryMessageId == null) {
      return const <Message>[];
    }
    int? boundaryIndex;
    for (var index = 0; index < messages.length; index += 1) {
      if (messages[index].stanzaID == unreadBoundaryMessageId) {
        boundaryIndex = index;
        break;
      }
    }
    if (boundaryIndex == null) {
      return const <Message>[];
    }
    String? emailHtml(Message message) => EmailTimelineBody.resolvedHtmlFor(
      message: message,
      fullHtmlByDeltaId: emailFullHtmlByDeltaId,
      bodies: emailTimelineBodies,
    );
    final rfcEmailGroupsByMessageId = buildRfcEmailGroupsByMessageId(
      messages: messages,
      attachmentsForMessage: (message) =>
          attachmentsByMessageId[_messageKey(message)] ?? const <String>[],
      bodyTextForMessage: (message) => EmailTimelineBody.rfcBodyTextFor(
        message: message,
        resolvedHtmlBody: emailHtml(message),
        bodies: emailTimelineBodies,
      ),
      htmlForMessage: emailHtml,
      isAuthoritativeBody: (message) => message.hasRfc822BodyContent,
      requireMeaningfulBody: false,
    );
    final byMessageId = <String, Message>{};
    final groupLeaderIds = <String>{};
    final rfcGroupLeaderMessageIds = <String>{};
    void addTrackedMessage(Message message) {
      byMessageId[message.stanzaID] = message;
      final leaderId = groupLeaderByMessageId[_messageKey(message)];
      if (leaderId != null) {
        groupLeaderIds.add(leaderId);
      }
      final group = rfcEmailGroupsByMessageId[message.stanzaID];
      final groupLeaderMessageId = group?.leader.stanzaID;
      if (groupLeaderMessageId != null && groupLeaderMessageId.isNotEmpty) {
        rfcGroupLeaderMessageIds.add(groupLeaderMessageId);
      }
    }

    for (var index = 0; index <= boundaryIndex; index += 1) {
      addTrackedMessage(messages[index]);
    }
    if (groupLeaderIds.isNotEmpty || rfcGroupLeaderMessageIds.isNotEmpty) {
      for (final message in messages) {
        final leaderId = groupLeaderByMessageId[_messageKey(message)];
        final group = rfcEmailGroupsByMessageId[message.stanzaID];
        final groupLeaderMessageId = group?.leader.stanzaID;
        if ((leaderId != null && groupLeaderIds.contains(leaderId)) ||
            (groupLeaderMessageId != null &&
                rfcGroupLeaderMessageIds.contains(groupLeaderMessageId))) {
          addTrackedMessage(message);
        }
      }
    }
    return byMessageId.values
        .where((message) => _emailContentJobKey(message) != null)
        .toList(growable: false);
  }

  @override
  void onChange(Change<ChatState> change) {
    super.onChange(change);
    final next = change.nextState;
    if (EmailTimelineBody.sameSources(change.currentState.items, next.items) &&
        mapEquals(
          change.currentState.emailFullHtmlByDeltaId,
          next.emailFullHtmlByDeltaId,
        )) {
      return;
    }
    if (EmailTimelineBody.hasCurrentProjections(
      messages: next.items,
      fullHtml: next.emailFullHtmlByDeltaId,
      bodies: next.emailTimelineBodies,
    )) {
      return;
    }
    add(
      _ChatEmailTimelineBodiesRequested(
        messages: next.items,
        fullHtml: next.emailFullHtmlByDeltaId,
      ),
    );
  }

  Future<void> _onChatEmailTimelineBodiesRequested(
    _ChatEmailTimelineBodiesRequested event,
    Emitter<ChatState> emit,
  ) async {
    final messages = event.messages;
    final fullHtml = event.fullHtml;
    if (!EmailTimelineBody.sameSources(messages, state.items) ||
        !mapEquals(fullHtml, state.emailFullHtmlByDeltaId) ||
        EmailTimelineBody.hasCurrentProjections(
          messages: messages,
          fullHtml: fullHtml,
          bodies: state.emailTimelineBodies,
        )) {
      return;
    }
    final bodies = await _deriveEmailTimelineBodies(
      messages,
      fullHtml,
      previous: state.emailTimelineBodies,
    );
    if (emit.isDone ||
        !EmailTimelineBody.sameSources(messages, state.items) ||
        !mapEquals(fullHtml, state.emailFullHtmlByDeltaId)) {
      return;
    }
    emit(state.copyWith(emailTimelineBodies: bodies));
  }

  Future<Map<String, EmailTimelineBody>>?
  _prepareEmailTimelineBodiesForUnreadBoundary(
    String? boundaryMessageId,
    List<Message> messages,
  ) {
    if (boundaryMessageId == null) return null;
    final boundary = messages
        .where((message) => message.stanzaID == boundaryMessageId)
        .firstOrNull;
    if (boundary == null) return null;
    final groupKey = rfcEmailGroupKey(boundary);
    if (groupKey == null) return null;
    final fullHtml = state.emailFullHtmlByDeltaId;
    final bodies = state.emailTimelineBodies;
    final group = messages
        .where((message) => rfcEmailGroupKey(message) == groupKey)
        .toList(growable: false);
    if (group.length < 2) return null;
    final groupHtml = <int, String>{};
    final groupBodies = <String, EmailTimelineBody>{};
    for (final message in group) {
      final deltaId = message.deltaMsgId;
      if (deltaId != null) {
        final html = fullHtml[deltaId];
        if (html != null) groupHtml[deltaId] = html;
      }
      final body = bodies[message.stanzaID];
      if (body != null) groupBodies[message.stanzaID] = body;
    }
    final needsPreparation = group.any((message) {
      if (!EmailTimelineBody.canProjectSource(message)) return false;
      final full = groupHtml[message.deltaMsgId];
      return (message.htmlBody != null || full != null) &&
          EmailTimelineBody.canTranslate(message.body, message.htmlBody) &&
          EmailTimelineBody.canTranslate(message.body, full) &&
          groupBodies[message.stanzaID]?.matchesSource(message, full) != true;
    });
    if (!needsPreparation) return null;

    final pending = _pendingUnreadEmailTimelineBodies[groupKey];
    if (pending != null &&
        EmailTimelineBody.sameSources(pending.messages, group) &&
        mapEquals(pending.fullHtml, groupHtml)) {
      return pending.preparation;
    }

    late final Future<Map<String, EmailTimelineBody>> preparation;
    preparation =
        _deriveEmailTimelineBodies(
          group,
          groupHtml,
          previous: groupBodies,
        ).whenComplete(() {
          if (_pendingUnreadEmailTimelineBodies[groupKey]?.preparation ==
              preparation) {
            _pendingUnreadEmailTimelineBodies.remove(groupKey);
          }
        });
    _pendingUnreadEmailTimelineBodies[groupKey] = (
      messages: group,
      fullHtml: groupHtml,
      preparation: preparation,
    );
    return preparation;
  }

  Map<String, EmailTimelineBody> _mergeUnreadEmailTimelineBodies(
    Map<String, EmailTimelineBody>? prepared,
  ) {
    final current = state.emailTimelineBodies;
    if (prepared == null || prepared.isEmpty) return current;
    final fullHtml = state.emailFullHtmlByDeltaId;
    return {
      ...current,
      for (final entry in prepared.entries)
        if (entry.value.matchesSource(
          entry.value.source,
          fullHtml[entry.value.source.deltaMsgId],
        ))
          entry.key: entry.value,
    };
  }

  Future<Map<String, EmailTimelineBody>> _deriveEmailTimelineBodies(
    List<Message> messages,
    Map<int, String> fullHtml, {
    required Map<String, EmailTimelineBody> previous,
  }) async {
    return messages.any((message) => message.isEmailBacked)
        ? await compute(
            (input) => EmailTimelineBody.deriveAll((
              messages: input.messages,
              fullHtml: input.fullHtml,
            ), previous: input.previous),
            (messages: messages, fullHtml: fullHtml, previous: previous),
          )
        : const <String, EmailTimelineBody>{};
  }

  ChatState _withEmailContentPreparationProjection(ChatState base) {
    final originalProjected = _withEmailOriginalContentProjection(base);
    final loading = _emailFullMessageLoadingForState(base);
    if (setEquals(loading, originalProjected.emailFullMessageLoading) &&
        originalProjected.emailContentPreparationRevision ==
            _emailContentPreparationSnapshot.revision) {
      return originalProjected;
    }
    return originalProjected.copyWith(
      emailFullMessageLoading: loading,
      emailContentPreparationRevision:
          _emailContentPreparationSnapshot.revision,
    );
  }

  ChatState _withEmailOriginalContentProjection(ChatState base) {
    final keysByDeltaId = <int, EmailContentJobKey>{};
    for (final message in _emailContentMessagesForState(base)) {
      final deltaMessageId = message.deltaMsgId;
      final key = _emailContentJobKey(message);
      if (deltaMessageId != null && key != null) {
        keysByDeltaId[deltaMessageId] = key;
      }
    }
    if (keysByDeltaId.isEmpty) {
      if (base.emailFullHtmlByDeltaId.isEmpty &&
          base.emailFullHtmlLoading.isEmpty &&
          base.emailFullHtmlUnavailable.isEmpty) {
        return base;
      }
      return base.copyWith(
        emailFullHtmlByDeltaId: const <int, String>{},
        emailFullHtmlLoading: const <int>{},
        emailFullHtmlUnavailable: const <int>{},
      );
    }
    final htmlByDeltaId = <int, String>{};
    final loading = <int>{};
    final unavailable = <int>{};
    for (final entry in keysByDeltaId.entries) {
      final key = entry.value;
      final html = _emailOriginalContentSnapshot.htmlByKey[key];
      if (html != null) {
        htmlByDeltaId[entry.key] = html;
      }
      if (_emailOriginalContentSnapshot.loadingKeys.contains(key)) {
        loading.add(entry.key);
      }
      if (_emailOriginalContentSnapshot.unavailableKeys.contains(key)) {
        unavailable.add(entry.key);
      }
    }
    if (mapEquals(htmlByDeltaId, base.emailFullHtmlByDeltaId) &&
        setEquals(loading, base.emailFullHtmlLoading) &&
        setEquals(unavailable, base.emailFullHtmlUnavailable)) {
      return base;
    }
    return base.copyWith(
      emailFullHtmlByDeltaId: Map<int, String>.unmodifiable(htmlByDeltaId),
      emailFullHtmlLoading: Set<int>.unmodifiable(loading),
      emailFullHtmlUnavailable: Set<int>.unmodifiable(unavailable),
    );
  }

  Set<int> _emailFullMessageLoadingForState(ChatState base) {
    final activeKeys =
        _emailContentPreparationSnapshot.activeLoadingIndicatorKeys;
    if (activeKeys.isEmpty) {
      return const <int>{};
    }
    final loading = <int>{};
    for (final message in _emailContentMessagesForState(base)) {
      final key = _emailContentJobKey(message);
      final deltaMessageId = message.deltaMsgId;
      if (key != null && deltaMessageId != null && activeKeys.contains(key)) {
        loading.add(deltaMessageId);
      }
    }
    return Set<int>.unmodifiable(loading);
  }

  Iterable<Message> _emailContentMessagesForState(ChatState base) sync* {
    yield* base.items;
    final focused = base.focused;
    if (focused != null) {
      yield focused;
    }
    for (final item in base.pinnedMessages) {
      final message = item.message;
      if (message != null) {
        yield message;
      }
    }
  }

  EmailContentJobKey? _emailContentJobKey(Message message) {
    final deltaMessageId = message.deltaMsgId;
    final deltaAccountId = message.deltaAccountId;
    final deltaChatId = message.deltaChatId;
    if (!message.isEmailBacked ||
        deltaMessageId == null ||
        deltaAccountId == null ||
        deltaChatId == null ||
        deltaMessageId <= _deltaMessageIdUnset) {
      return null;
    }
    return EmailContentJobKey(
      deltaAccountId: deltaAccountId,
      deltaChatId: deltaChatId,
      deltaMsgId: deltaMessageId,
    );
  }

  Future<
    ({
      List<Message> items,
      int sourceCount,
      bool hasMoreLocalMessages,
      Map<String, List<String>> attachmentsByMessageId,
      Map<String, String> groupLeaderByMessageId,
    })
  >
  _prepareVisibleChatMessagePage({
    required List<Message> sourceItems,
    required bool loadAttachmentEnrichment,
  }) async {
    final attachmentMaps = loadAttachmentEnrichment
        ? await _loadAttachmentMaps(sourceItems)
        : _directAttachmentMaps(sourceItems);
    final filtered = loadAttachmentEnrichment
        ? await _filterInternalMessages(
            messages: sourceItems,
            attachmentsByMessageId: attachmentMaps.attachmentsByMessageId,
            groupLeaderByMessageId: attachmentMaps.groupLeaderByMessageId,
          )
        : (
            messages: sourceItems,
            attachmentsByMessageId: attachmentMaps.attachmentsByMessageId,
            groupLeaderByMessageId: attachmentMaps.groupLeaderByMessageId,
          );
    var filteredItems = _messagesWithAttachmentGroupQuoteFallback(
      messages: filtered.messages,
      groupQuotedReferenceByMessageId:
          attachmentMaps.groupQuotedReferenceByMessageId,
    );
    filteredItems = _messagesNewestFirst(filteredItems);
    final hasMoreLocalMessages =
        sourceItems.length > _currentMessageLimit ||
        filteredItems.length > _currentMessageLimit;
    if (filteredItems.length > _currentMessageLimit) {
      filteredItems = filteredItems
          .take(_currentMessageLimit)
          .toList(growable: false);
    }
    return (
      items: filteredItems,
      sourceCount: sourceItems.length,
      hasMoreLocalMessages: hasMoreLocalMessages,
      attachmentsByMessageId: filtered.attachmentsByMessageId,
      groupLeaderByMessageId: filtered.groupLeaderByMessageId,
    );
  }

  int _emailBackedMessageCount(Iterable<Message> messages) {
    var count = 0;
    for (final message in messages) {
      if (message.isEmailBacked) {
        count += 1;
      }
    }
    return count;
  }

  int _undisplayedMessageCount(Iterable<Message> messages) {
    var count = 0;
    for (final message in messages) {
      if (!message.displayed) {
        count += 1;
      }
    }
    return count;
  }

  Set<String> _quotedReferenceIdsForMessages(Iterable<Message> messages) {
    final ids = <String>{};
    for (final message in messages) {
      final quotedId = message.storedReplyId;
      if (quotedId == null || quotedId.isEmpty) {
        continue;
      }
      ids.add(quotedId);
    }
    return ids;
  }

  Set<String> _messageReferenceIdsForMessages(Iterable<Message> messages) {
    final ids = <String>{};
    for (final message in messages) {
      for (final referenceId in message.referenceIds) {
        final normalized = referenceId.trim();
        if (normalized.isNotEmpty) {
          ids.add(normalized);
        }
      }
    }
    return ids;
  }

  Set<int> _deltaMessageIdsForMessages(Iterable<Message> messages) {
    final ids = <int>{};
    for (final message in messages) {
      final deltaMessageId = message.deltaMsgId;
      if (deltaMessageId != null && deltaMessageId > _deltaMessageIdUnset) {
        ids.add(deltaMessageId);
      }
    }
    return ids;
  }

  bool Function(Message) _timelineVisibility() {
    final viewer = state.chat;
    final chatId = _selectedChatId;
    final items = state.items;
    (String, String, int?, int?) identity(Message m) =>
        (m.chatId, m.stanzaID, m.deltaAccountId, m.deltaMsgId);
    late final projected = items
        .where((m) => m.chatId != chatId)
        .map(identity)
        .toSet();
    return (message) =>
        message.chatId == chatId ||
        viewer != null &&
            viewer.chatId == chatId &&
            viewer.type == ChatType.chat &&
            viewer.supportsEmail &&
            message.deltaAccountId != null &&
            message.deltaMsgId != null &&
            message.isFromAccount(viewer.accountJid) &&
            projected.contains(identity(message));
  }

  bool _messageBelongsToCurrentChat(Message message) {
    final chatId = state.chat?.chatId ?? _selectedChatId;
    if (chatId == null || chatId.trim().isEmpty) {
      return false;
    }
    return message.chatId == chatId;
  }

  void _requestPresentationHydrationForMessages(
    Iterable<Message> messages, {
    Set<String> missingQuoteIds = const <String>{},
    Set<String> metadataIds = const <String>{},
    bool hydrateEmailContent = false,
    bool allowOffWindowEmailContentHydration = false,
    bool syncFileMetadata = false,
  }) {
    final renderedMessages = messages
        .where(_timelineVisibility())
        .toList(growable: false);
    if (renderedMessages.isEmpty &&
        missingQuoteIds.isEmpty &&
        metadataIds.isEmpty &&
        !syncFileMetadata) {
      return;
    }
    final messageReferenceIds = Set<String>.unmodifiable(
      _messageReferenceIdsForMessages(renderedMessages),
    );
    final deltaMessageIds = Set<int>.unmodifiable(
      _deltaMessageIdsForMessages(renderedMessages),
    );
    SafeLogging.profileTrace(
      'chat.presentationHydration',
      'queued',
      fields: <String, Object?>{
        'chatHash': state.chat == null
            ? null
            : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
        'renderedCount': renderedMessages.length,
        'referenceCount': messageReferenceIds.length,
        'deltaCount': deltaMessageIds.length,
        'missingQuoteCount': missingQuoteIds.length,
        'metadataCount': metadataIds.length,
        'hydrateEmailContent': hydrateEmailContent,
        'allowOffWindow': allowOffWindowEmailContentHydration,
        'syncFileMetadata': syncFileMetadata,
      },
    );
    add(
      _ChatPresentationHydrationRequested(
        messageReferenceIds: messageReferenceIds,
        deltaMessageIds: deltaMessageIds,
        missingQuoteIds: Set<String>.unmodifiable(missingQuoteIds),
        metadataIds: Set<String>.unmodifiable(metadataIds),
        renderedMessages: renderedMessages,
        hydrateEmailContent: hydrateEmailContent,
        allowOffWindowEmailContentHydration:
            allowOffWindowEmailContentHydration,
        syncFileMetadata: syncFileMetadata,
      ),
    );
  }

  Future<void> _onChatEmailContentPreparationUpdated(
    _ChatEmailContentPreparationUpdated event,
    Emitter<ChatState> emit,
  ) async {
    final previousBodyKeys =
        _emailContentPreparationSnapshot.activeBodyHydrationKeys;
    final completedBodyKeys = previousBodyKeys.difference(
      event.snapshot.activeBodyHydrationKeys,
    );
    if (completedBodyKeys.isNotEmpty) {
      await _refreshVisibleAttachmentProjection(emit);
      if (emit.isDone) {
        return;
      }
    }
    _emailContentPreparationSnapshot = event.snapshot;
    emit(_withEmailContentPreparationProjection(state));
  }

  void _onChatEmailOriginalContentUpdated(
    _ChatEmailOriginalContentUpdated event,
    Emitter<ChatState> emit,
  ) {
    _emailOriginalContentSnapshot = event.snapshot;
    emit(_withEmailContentPreparationProjection(state));
  }

  Future<void> _onChatEmailFullMessageDownloaded(
    _ChatEmailFullMessageDownloaded event,
    Emitter<ChatState> emit,
  ) async {
    if (event.messageId.trim().isEmpty) {
      return;
    }
    await _refreshVisibleAttachmentProjection(emit);
  }

  Future<void> _onChatRenderedMessagesHydrationRequested(
    ChatRenderedMessagesHydrationRequested event,
    Emitter<ChatState> _,
  ) async {
    final messages = _messagesForRenderedEmailContentHydration(event.messages);
    await _syncReferencedMessagesSubscription(
      _quotedReferenceIdsForMessages(messages),
    );
    SafeLogging.profileTrace(
      'chat.renderedHydration',
      'requested',
      fields: <String, Object?>{
        'chatHash': state.chat == null
            ? null
            : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
        'renderedCount': event.messages.length,
        'expandedCount': messages.length,
        'allowOffWindow': event.allowOffWindowEmailContentHydration,
      },
    );
    final emailContentReported = _reportVisibleEmailContentMessages(messages);
    final emailQuotedTextQueued = _maybeRequestVisibleEmailQuotedText(
      messages,
      allowOffWindow: event.allowOffWindowEmailContentHydration,
    );
    SafeLogging.profileTrace(
      'chat.renderedHydration',
      'end',
      fields: <String, Object?>{
        'chatHash': state.chat == null
            ? null
            : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
        'messageCount': messages.length,
        'emailContentReported': emailContentReported,
        'emailQuotedTextQueued': emailQuotedTextQueued,
        'allowOffWindow': event.allowOffWindowEmailContentHydration,
      },
    );
  }

  Future<void> _onChatUnreadDividerScrollCompleted(
    ChatUnreadDividerScrollCompleted event,
    Emitter<ChatState> emit,
  ) async {
    if (event.requestId != state.scrollTargetRequestId ||
        state.scrollTargetMessageId != unreadDividerScrollTargetMessageId) {
      return;
    }
    _clearPendingUnreadDividerEmailContentMessages();
    emit(
      state.copyWith(
        scrollTargetMessageId: null,
        initialUnreadBootstrapStatus: ChatInitialUnreadBootstrapStatus.idle,
      ),
    );
    await _syncEmailChatNoticeForActiveChat();
  }

  Future<void> _onChatUnreadDividerScrollAbandoned(
    ChatUnreadDividerScrollAbandoned event,
    Emitter<ChatState> emit,
  ) async {
    if (event.requestId != state.scrollTargetRequestId ||
        state.scrollTargetMessageId != unreadDividerScrollTargetMessageId) {
      return;
    }
    _clearPendingUnreadDividerEmailContentMessages();
    emit(
      state.copyWith(
        scrollTargetMessageId: null,
        initialUnreadBootstrapStatus: ChatInitialUnreadBootstrapStatus.idle,
      ),
    );
    await _syncEmailChatNoticeForActiveChat();
  }

  List<Message> _messagesForRenderedEmailContentHydration(
    List<Message> renderedMessages,
  ) {
    return renderedMessages
        .where(_timelineVisibility())
        .toList(growable: false);
  }

  List<Message> _messagesForPresentationHydration(
    _ChatPresentationHydrationRequested event,
  ) {
    final messages = <Message>{};
    final visible = _timelineVisibility();
    void addMessage(Message? message) {
      if (message == null) {
        return;
      }
      if (!visible(message)) {
        return;
      }
      if (_messageMatchesPresentationHydration(message, event)) {
        messages.add(message);
      }
    }

    for (final message in state.items) {
      addMessage(message);
    }
    addMessage(state.focused);
    for (final item in state.pinnedMessages) {
      addMessage(item.message);
    }
    for (final message in event.renderedMessages) {
      addMessage(message);
    }
    return messages.toList(growable: false);
  }

  bool _messageMatchesPresentationHydration(
    Message message,
    _ChatPresentationHydrationRequested event,
  ) {
    final deltaMessageId = message.deltaMsgId;
    if (deltaMessageId != null &&
        event.deltaMessageIds.contains(deltaMessageId)) {
      return true;
    }
    for (final referenceId in message.referenceIds) {
      if (event.messageReferenceIds.contains(referenceId.trim())) {
        return true;
      }
    }
    return false;
  }

  Future<void> _onChatPresentationHydrationRequested(
    _ChatPresentationHydrationRequested event,
    Emitter<ChatState> emit,
  ) async {
    final stopwatch = Stopwatch()..start();
    var result = 'completed';
    var messageCount = 0;
    var missingQuoteCount = 0;
    var loadedQuoteCount = 0;
    var metadataCount = 0;
    var emailContentReported = false;
    var emailQuotedTextQueued = 0;
    var shareHydrated = false;
    try {
      var messages = _messagesForPresentationHydration(event);
      messageCount = messages.length;

      final currentQuoteIds = _quotedReferenceIdsForMessages(messages);
      missingQuoteCount = currentQuoteIds
          .where((id) => !state.quotedMessagesById.containsKey(id))
          .length;
      await _syncReferencedMessagesSubscription(currentQuoteIds);
      loadedQuoteCount = state.quotedMessagesById.length;

      if (emit.isDone) {
        result = 'emitDoneBeforeMetadata';
        return;
      }
      if (event.syncFileMetadata) {
        final currentMetadataIds = _metadataIdsForState(
          messages: state.items,
          attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
          pinnedMessages: state.pinnedMessages,
        );
        final metadataIds = event.metadataIds
            .where(currentMetadataIds.contains)
            .toSet();
        metadataCount = metadataIds.length;
        await _syncFileMetadataSubscriptions(metadataIds);
        if (emit.isDone) {
          result = 'emitDoneAfterMetadata';
          return;
        }
      }

      messages = _messagesForPresentationHydration(event);
      messageCount = messages.length;
      if (messages.isEmpty) {
        result = 'noMessages';
        return;
      }
      if (event.hydrateEmailContent) {
        emailContentReported = _reportVisibleEmailContentMessages(messages);
        emailQuotedTextQueued = _maybeRequestVisibleEmailQuotedText(
          messages,
          allowOffWindow: event.allowOffWindowEmailContentHydration,
        );
      }

      if (messages.any((message) => message.deltaMsgId != null)) {
        await _hydrateShareContexts(messages, emit);
        shareHydrated = true;
        if (emit.isDone) {
          result = 'emitDoneAfterShareContexts';
          return;
        }
      }

      _queueAutoDownloadAttachments(
        messages: _messagesForPresentationHydration(event),
        attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
      );
    } finally {
      SafeLogging.profileTrace(
        'chat.presentationHydration',
        'end',
        fields: <String, Object?>{
          'chatHash': state.chat == null
              ? null
              : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
          'result': result,
          'messageCount': messageCount,
          'missingQuoteCount': missingQuoteCount,
          'loadedQuoteCount': loadedQuoteCount,
          'metadataCount': metadataCount,
          'hydrateEmailContent': event.hydrateEmailContent,
          'emailContentReported': emailContentReported,
          'emailQuotedTextQueued': emailQuotedTextQueued,
          'shareHydrated': shareHydrated,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    }
  }

  Set<String> _quoteReferenceIdsForPresentation(Iterable<Message> messages) =>
      _quotedReferenceIdsForMessages([
        ...messages,
        ...state.pinnedMessages
            .map((item) => item.message)
            .whereType<Message>(),
        ?state.focused,
      ]);

  Map<String, Message> _quotedMessagesForPresentation(
    Iterable<Message> messages,
  ) {
    final quoteIds = _quoteReferenceIdsForPresentation(messages);
    final result = <String, Message>{};
    for (final message in [...state.quotedMessagesById.values, ...messages]) {
      if (message.referenceIds.any(quoteIds.contains)) {
        _indexMessageByReference(result, message);
      }
    }
    return result;
  }

  Future<void> _syncReferencedMessagesSubscription(Set<String> quoteIds) async {
    if (_isClosing) return;
    final chatId = state.chat?.chatId;
    if (chatId == null) return;
    final ids = <String>{
      ..._quoteReferenceIdsForPresentation(state.items),
      ...quoteIds,
      if (state.focused case final focused?) focused.stanzaID,
    };
    if (setEquals(ids, _referencedMessageIds)) return;
    final generation = ++_referencedMessagesGeneration;
    _referencedMessageIds = ids;
    final previous = _referencedMessagesSubscription;
    _referencedMessagesSubscription = null;
    await previous?.cancel();
    if (generation != _referencedMessagesGeneration ||
        state.chat?.chatId != chatId) {
      return;
    }
    _referencedMessagesSubscription = _messageService
        .messagesByProtocolReferenceIdsStream(ids, chatId: chatId)
        .listen(
          (messages) =>
              add(_ChatReferencedMessagesUpdated(messages, chatId, generation)),
        );
  }

  String? _resolveStickyUnreadBoundaryMessageId({
    required Chat? chat,
    required List<Message> messages,
    required String? storedBoundaryMessageId,
    required String? previousBoundaryMessageId,
    required int? pendingUnreadBoundaryCount,
  }) {
    final previousBoundary = previousBoundaryMessageId?.trim();
    if (previousBoundary != null && previousBoundary.isNotEmpty) {
      return previousBoundary;
    }
    final pendingCount = pendingUnreadBoundaryCount;
    if (pendingCount == null || pendingCount <= _emptyMessageCount) {
      return null;
    }
    final storedBoundary = storedBoundaryMessageId?.trim();
    if (storedBoundary != null && storedBoundary.isNotEmpty) {
      return storedBoundary;
    }
    if (chat?.defaultTransport.isEmail == true && _emailService != null) {
      return null;
    }
    final countBoundary = _resolveUnreadBoundaryFromCount(
      messages: messages,
      unreadCount: pendingCount,
    );
    if (countBoundary != null && countBoundary.isNotEmpty) {
      return countBoundary;
    }
    return null;
  }

  String? _resolveUnreadBoundaryFromCount({
    required List<Message> messages,
    required int unreadCount,
  }) {
    if (unreadCount <= _emptyMessageCount) {
      return null;
    }
    var remaining = unreadCount;
    for (final message in messages) {
      if (!_isUnreadCandidate(message)) {
        continue;
      }
      remaining -= 1;
      if (remaining <= 0) {
        return message.stanzaID;
      }
    }
    return null;
  }

  String? _resolveVisibleUnreadBoundaryMessageId({
    required String? boundaryMessageId,
    required List<Message> messages,
    required Map<String, String> groupLeaderByMessageId,
    required Map<String, List<String>> attachmentsByMessageId,
    required Map<int, String> emailFullHtmlByDeltaId,
    required Map<String, EmailTimelineBody> emailTimelineBodies,
  }) {
    final boundary = boundaryMessageId?.trim();
    if (boundary == null || boundary.isEmpty) {
      return null;
    }
    Message? boundaryMessage;
    for (final message in messages) {
      if (message.stanzaID == boundary) {
        boundaryMessage = message;
        break;
      }
    }
    if (boundaryMessage == null) {
      return null;
    }
    String? emailHtml(Message message) => EmailTimelineBody.resolvedHtmlFor(
      message: message,
      fullHtmlByDeltaId: emailFullHtmlByDeltaId,
      bodies: emailTimelineBodies,
    );
    final rfcEmailGroup = buildRfcEmailGroupsByMessageId(
      messages: messages,
      attachmentsForMessage: (message) =>
          attachmentsByMessageId[_messageKey(message)] ?? const <String>[],
      bodyTextForMessage: (message) => EmailTimelineBody.rfcBodyTextFor(
        message: message,
        resolvedHtmlBody: emailHtml(message),
        bodies: emailTimelineBodies,
      ),
      htmlForMessage: emailHtml,
      isAuthoritativeBody: (message) => message.hasRfc822BodyContent,
      requireMeaningfulBody: false,
    )[boundary];
    final rfcEmailLeaderMessageId = rfcEmailGroup?.leader.stanzaID;
    if (rfcEmailLeaderMessageId != null && rfcEmailLeaderMessageId.isNotEmpty) {
      return rfcEmailLeaderMessageId;
    }
    final boundaryMessageKey = _messageKey(boundaryMessage);
    final leaderId = groupLeaderByMessageId[boundaryMessageKey];
    if (leaderId == null || leaderId == boundaryMessageKey) {
      return boundary;
    }
    for (final message in messages) {
      if (_messageKey(message) != leaderId) {
        continue;
      }
      return message.stanzaID;
    }
    return boundary;
  }

  bool _countsTowardUnread(Message message) {
    final chat = state.chat;
    if (chat == null ||
        message.isEmailBacked ||
        chat.defaultTransport.isEmail) {
      return message.hasUnreadContent;
    }
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid == null || peerJid == null) {
      throw StateError('XMPP unread classification requires chat identity.');
    }
    return message.countsTowardUnread(
      accountJid: accountJid,
      peerJid: peerJid,
      isGroupChat: chat.type == ChatType.groupChat,
      myOccupantJid: state.roomState?.myOccupantJid,
    );
  }

  bool _isUnreadCandidate(Message message) =>
      !message.displayed && _countsTowardUnread(message);

  Future<String?> _resolveUnreadBoundaryMessageId(
    Chat? chat, {
    int? unreadCount,
  }) async {
    if (chat == null) {
      return null;
    }
    final targetUnreadCount = unreadCount ?? chat.unreadCount;
    if (targetUnreadCount <= _emptyMessageCount) {
      _unreadBoundaryMessageId = null;
      return null;
    }
    if (chat.defaultTransport.isEmail) {
      final boundaryResolution = await _emailService
          ?.loadOldestUnreadEmailBackedBoundaryForChat(
            chat,
            unreadCount: targetUnreadCount,
            openingUnread: _openingUnreadEmailIds,
            displayedDuringOpening: _emailMessagesDisplayedDuringOpening,
            filter: state.viewFilter,
          );
      final oldestEmailUnread = boundaryResolution?.boundaryMessage;
      final oldestEmailMessageId = oldestEmailUnread?.stanzaID;
      _unreadBoundaryMessageId =
          oldestEmailMessageId == null || oldestEmailMessageId.isEmpty
          ? null
          : oldestEmailMessageId;
      return _unreadBoundaryMessageId;
    }
    final oldestUnread = await _messageService.loadOldestUnreadMessageForChat(
      chat,
      selfJid: selfJid,
      emailSelfJid: state.emailSelfJid,
      myOccupantJid: state.roomState?.myOccupantJid,
      filter: state.viewFilter,
    );
    final oldestMessageId = oldestUnread?.stanzaID;
    _unreadBoundaryMessageId =
        oldestMessageId == null || oldestMessageId.isEmpty
        ? null
        : oldestMessageId;
    return _unreadBoundaryMessageId;
  }

  Future<void> _maybeBootstrapUnreadWindow({
    required Chat chat,
    required int filteredOutCount,
    required int pseudoCount,
    required Emitter<ChatState> emit,
  }) async {
    if (!_needsUnreadBootstrap) {
      return;
    }
    final unreadTargetCount = _pendingUnreadBoundaryCount ?? chat.unreadCount;
    if (unreadTargetCount <= _emptyMessageCount) {
      _needsUnreadBootstrap = false;
      _emitInitialUnreadBootstrapStatus(
        ChatInitialUnreadBootstrapStatus.idle,
        emit,
      );
      return;
    }
    _needsUnreadBootstrap = false;
    _emitInitialUnreadBootstrapStatus(
      ChatInitialUnreadBootstrapStatus.loading,
      emit,
    );
    final desiredWindow = unreadTargetCount + filteredOutCount + pseudoCount;
    final batchSize = _timelineBatchSizeForChat(chat);
    final unboundedDesiredLimit = desiredWindow > batchSize
        ? desiredWindow
        : batchSize;
    final desiredLimit = unboundedDesiredLimit;
    final storedBoundaryMessageId = _unreadBoundaryMessageId;
    Message? boundaryMessage;
    if (storedBoundaryMessageId != null) {
      boundaryMessage = await _ensureImportantMessageAvailableLocally(
        chat: chat,
        messageId: storedBoundaryMessageId,
      );
    }
    if (chat.defaultTransport.isEmail) {
      final boundaryResolution = await _emailService
          ?.loadOldestUnreadEmailBackedBoundaryForChat(
            chat,
            unreadCount: unreadTargetCount,
            openingUnread: _openingUnreadEmailIds,
            displayedDuringOpening: _emailMessagesDisplayedDuringOpening,
            filter: state.viewFilter,
          );
      final boundary = boundaryResolution?.boundaryMessage;
      final boundaryMessageId = boundary?.stanzaID;
      if (boundary != null &&
          boundaryMessageId != null &&
          boundaryMessageId.isNotEmpty) {
        _unreadBoundaryMessageId = boundaryMessageId;
        final subscribed = await _subscribeThroughMessage(
          chat: chat,
          target: boundaryResolution?.windowTarget ?? boundary,
          minLimit: desiredLimit,
        );
        if (subscribed) {
          return;
        }
      }
      _pendingUnreadBoundaryCount = null;
      _clearPendingUnreadDividerEmailContentMessages();
      _emitInitialUnreadBootstrapStatus(
        ChatInitialUnreadBootstrapStatus.exhausted,
        emit,
      );
      return;
    }
    if (_xmppAllowedForChat(chat)) {
      await _ensureUnreadWindowLoaded(
        chat: chat,
        desiredWindow: desiredLimit,
        unreadTargetCount: unreadTargetCount,
      );
    }
    if (storedBoundaryMessageId != null) {
      boundaryMessage ??= await _ensureImportantMessageAvailableLocally(
        chat: chat,
        messageId: storedBoundaryMessageId,
      );
      if (boundaryMessage != null) {
        final subscribed = await _subscribeThroughMessage(
          chat: chat,
          target: boundaryMessage,
        );
        if (subscribed) {
          return;
        }
      }
    }
    if (desiredLimit != _currentMessageLimit) {
      _unreadBootstrapRefreshLimit = desiredLimit;
      await _subscribeToMessages(limit: desiredLimit, filter: state.viewFilter);
      return;
    }
    _pendingUnreadBoundaryCount = null;
    _clearPendingUnreadDividerEmailContentMessages();
    _emitInitialUnreadBootstrapStatus(
      ChatInitialUnreadBootstrapStatus.exhausted,
      emit,
    );
  }

  Future<void> _onPinnedMessagesUpdated(
    _PinnedMessagesUpdated event,
    Emitter<ChatState> emit,
  ) async {
    if (!_isCurrentPinnedMessagesSource(event.sourceKey)) {
      return;
    }
    try {
      await _applyPinnedMessagesUpdated(
        sourceKey: event.sourceKey,
        entries: event.items,
        emit: emit,
      );
    } on XmppException catch (error, stackTrace) {
      _log.safeFine('Failed to apply pinned messages.', error, stackTrace);
      if (!_isCurrentPinnedMessagesSource(event.sourceKey)) {
        return;
      }
      _emitPinnedMessagesLoadFailureIfRelevant(emit);
    }
  }

  void _onPinnedMessagesLoadFailed(
    _PinnedMessagesLoadFailed event,
    Emitter<ChatState> emit,
  ) {
    if (!_isCurrentPinnedMessagesSource(event.sourceKey)) {
      return;
    }
    _emitPinnedMessagesLoadFailureIfRelevant(emit);
  }

  void _emitPinnedMessagesLoadFailureIfRelevant(Emitter<ChatState> emit) {
    if (state.pinnedMessagesStatus.hasSnapshot) {
      return;
    }
    if (!state.pinnedMessagesStatus.showsPanelLoading) {
      return;
    }
    emit(
      state.copyWith(pinnedMessagesStatus: ChatPinnedMessagesStatus.failure),
    );
  }

  bool _isCurrentPinnedMessagesSource(String? sourceKey) {
    return sourceKey == _pinnedMessagesSourceKey;
  }

  Future<void> _applyPinnedMessagesUpdated({
    required String? sourceKey,
    required List<PinnedMessageAggregate> entries,
    required Emitter<ChatState> emit,
  }) async {
    var pinnedItems = _emptyPinnedMessageItems;
    if (entries.isNotEmpty) {
      final orderedIds = <String>{};
      for (final entry in entries) {
        final messageId = entry.messageReferenceId.trim();
        if (messageId.isEmpty) {
          continue;
        }
        orderedIds.add(messageId);
      }
      if (orderedIds.isNotEmpty) {
        final chatId = state.chat?.chatId;
        if (chatId == null) {
          return;
        }
        final messages = await _messageService
            .loadMessagesByProtocolReferenceIds(orderedIds, chatId: chatId);
        if (!_isCurrentPinnedMessagesSource(sourceKey)) return;
        final messageByReference = <String, Message>{};
        for (final message in state.items) {
          _indexMessageByReference(messageByReference, message);
        }
        for (final message in messages) {
          _indexMessageByReference(messageByReference, message);
        }
        final attachmentMaps = await _loadAttachmentMaps(messages);
        if (!_isCurrentPinnedMessagesSource(sourceKey)) return;
        pinnedItems = <PinnedMessageItem>[];
        for (final entry in entries) {
          final messageId = entry.messageReferenceId.trim();
          if (messageId.isEmpty) {
            continue;
          }
          final message = messageByReference[messageId];
          final attachmentIds = message == null
              ? _emptyPinnedAttachmentIds
              : attachmentMaps.attachmentsByMessageId[_messageKey(message)] ??
                    _emptyPinnedAttachmentIds;
          pinnedItems.add(
            PinnedMessageItem(
              messageStanzaId: messageId,
              chatId: entry.chatId,
              pinnedAt: entry.pinnedAt,
              pinCount: entry.pinCount,
              pinnedBySelf: entry.pinnedBySelf,
              message: message == null
                  ? null
                  : _messageWithCalendarAttachmentProjection(
                      message: message,
                      attachmentMetadataIds: attachmentIds,
                    ),
              attachmentMetadataIds: attachmentIds,
            ),
          );
        }
      }
    }
    final nextMetadataIds = _metadataIdsForState(
      messages: state.items,
      attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
      pinnedMessages: pinnedItems,
    );
    await _syncFileMetadataSubscriptions(nextMetadataIds);
    if (!_isCurrentPinnedMessagesSource(sourceKey)) return;
    var lastSeenPinnedMessageAt = await _loadLastSeenPinnedMessageAt(sourceKey);
    if (!_isCurrentPinnedMessagesSource(sourceKey)) return;
    final latestPinnedMessageNotice = _latestPinnedMessageNoticeForEntries(
      entries,
    );
    if ((state.pinnedMessagesStatus.showsPanelLoading ||
            state.pinnedMessagesStatus.isHydrating) &&
        latestPinnedMessageNotice != null) {
      lastSeenPinnedMessageAt = await _markPinnedMessageNoticeSeen(
        latest: latestPinnedMessageNotice,
        seenAt: lastSeenPinnedMessageAt,
        sourceKey: sourceKey,
      );
      if (!_isCurrentPinnedMessagesSource(sourceKey)) return;
    }
    final nextState = state.copyWith(
      pinnedMessages: pinnedItems,
      pinnedMessagesStatus: ChatPinnedMessagesStatus.loaded,
      latestPinnedMessageNotice: latestPinnedMessageNotice,
      lastSeenPinnedMessageAt: lastSeenPinnedMessageAt,
      fileMetadataById: _pruneFileMetadataById(
        metadataIds: nextMetadataIds,
        existing: state.fileMetadataById,
      ),
    );
    emit(nextState);
    await _syncReferencedMessagesSubscription(const {});
    if (!_isCurrentPinnedMessagesSource(sourceKey)) return;
    _requestPresentationHydrationForMessages(
      pinnedItems.map((item) => item.message).whereType<Message>(),
      hydrateEmailContent: true,
      allowOffWindowEmailContentHydration: true,
    );
  }

  Future<void> _onFileMetadataBatchUpdated(
    _FileMetadataBatchUpdated event,
    Emitter<ChatState> emit,
  ) async {
    if (event.metadataById.length != _trackedFileMetadataIds.length ||
        !event.metadataById.keys.every(_trackedFileMetadataIds.contains)) {
      return;
    }
    _fileMetadataRetryAttempts = _emptyMessageCount;
    final nextMetadataById = _pruneFileMetadataById(
      metadataIds: _trackedFileMetadataIds,
      existing: event.metadataById,
    );
    final projectionUpdates = await _calendarAttachmentProjectionUpdates(
      metadataById: nextMetadataById,
    );
    if (emit.isDone ||
        event.metadataById.length != _trackedFileMetadataIds.length ||
        !event.metadataById.keys.every(_trackedFileMetadataIds.contains)) {
      return;
    }
    final evictedProjections =
        <String, ({PseudoMessageType type, Map<String, dynamic> data})>{};
    for (final entry in projectionUpdates.entries) {
      final projection = entry.value;
      if (projection == null) {
        final previous = _calendarAttachmentProjectionsByMetadataId[entry.key];
        if (previous != null) {
          evictedProjections[entry.key] = previous;
        }
        _calendarAttachmentProjectionsByMetadataId.remove(entry.key);
      } else {
        _calendarAttachmentProjectionsByMetadataId[entry.key] = projection;
      }
    }
    final projectedItems = _messagesWithCalendarAttachmentProjections(
      messages: state.items,
      attachmentMetadataIdsByMessageId: state.attachmentMetadataIdsByMessageId,
      evictedProjectionsByMetadataId: evictedProjections,
    );
    final projectedPinnedMessages =
        _pinnedMessagesWithCalendarAttachmentProjections(
          pinnedMessages: state.pinnedMessages,
          evictedProjectionsByMetadataId: evictedProjections,
        );
    if (listEquals(projectedItems, state.items) &&
        listEquals(projectedPinnedMessages, state.pinnedMessages) &&
        mapEquals(nextMetadataById, state.fileMetadataById)) {
      return;
    }
    emit(
      state.copyWith(
        items: projectedItems,
        pinnedMessages: projectedPinnedMessages,
        fileMetadataById: nextMetadataById,
      ),
    );
  }

  Future<Map<String, ({PseudoMessageType type, Map<String, dynamic> data})?>>
  _calendarAttachmentProjectionUpdates({
    required Map<String, FileMetadataData?> metadataById,
  }) async {
    final updates =
        <String, ({PseudoMessageType type, Map<String, dynamic> data})?>{};
    for (final entry in metadataById.entries) {
      final metadata = entry.value;
      if (metadata == null || !_isCalendarAttachment(metadata)) {
        updates[entry.key] = null;
        continue;
      }
      updates[entry.key] = await _calendarProjectionFromAttachment(
        metadata,
        metadataId: entry.key,
      );
    }
    return updates;
  }

  List<Message> _messagesWithCalendarAttachmentProjections({
    required List<Message> messages,
    required Map<String, List<String>> attachmentMetadataIdsByMessageId,
    Map<String, ({PseudoMessageType type, Map<String, dynamic> data})>?
    evictedProjectionsByMetadataId,
  }) {
    return messages
        .map(
          (message) => _messageWithCalendarAttachmentProjection(
            message: message,
            attachmentMetadataIds: <String>{
              if (message.fileMetadataID case final String metadataId)
                metadataId,
              ...?attachmentMetadataIdsByMessageId[_messageKey(message)],
            },
            evictedProjectionsByMetadataId: evictedProjectionsByMetadataId,
          ),
        )
        .toList(growable: false);
  }

  List<PinnedMessageItem> _pinnedMessagesWithCalendarAttachmentProjections({
    required List<PinnedMessageItem> pinnedMessages,
    Map<String, ({PseudoMessageType type, Map<String, dynamic> data})>?
    evictedProjectionsByMetadataId,
  }) {
    return pinnedMessages
        .map((item) {
          final message = item.message;
          if (message == null) {
            return item;
          }
          final projectedMessage = _messageWithCalendarAttachmentProjection(
            message: message,
            attachmentMetadataIds: item.attachmentMetadataIds,
            evictedProjectionsByMetadataId: evictedProjectionsByMetadataId,
          );
          if (projectedMessage == message) {
            return item;
          }
          return PinnedMessageItem(
            messageStanzaId: item.messageStanzaId,
            chatId: item.chatId,
            pinnedAt: item.pinnedAt,
            pinCount: item.pinCount,
            pinnedBySelf: item.pinnedBySelf,
            message: projectedMessage,
            attachmentMetadataIds: item.attachmentMetadataIds,
          );
        })
        .toList(growable: false);
  }

  Message _messageWithCalendarAttachmentProjection({
    required Message message,
    required Iterable<String> attachmentMetadataIds,
    Map<String, ({PseudoMessageType type, Map<String, dynamic> data})>?
    evictedProjectionsByMetadataId,
  }) {
    for (final metadataId in attachmentMetadataIds) {
      final projection = _calendarAttachmentProjectionsByMetadataId[metadataId];
      if (projection != null) {
        return message.copyWith(
          pseudoMessageType: projection.type,
          pseudoMessageData: projection.data,
        );
      }
    }
    for (final metadataId in attachmentMetadataIds) {
      final projection = evictedProjectionsByMetadataId?[metadataId];
      if (projection != null &&
          message.pseudoMessageType == projection.type &&
          mapEquals(message.pseudoMessageData, projection.data)) {
        return message.copyWith(
          pseudoMessageType: null,
          pseudoMessageData: null,
        );
      }
    }
    return message;
  }

  bool _isCalendarAttachment(FileMetadataData metadata) {
    final mimeType = metadata.mimeType?.split(';').first.trim().toLowerCase();
    if (mimeType == _calendarTaskIcsAttachmentMimeType) {
      return true;
    }
    final String path = metadata.path?.trim() ?? '';
    return p.extension(metadata.filename).toLowerCase() == '.ics' ||
        (path.isNotEmpty && p.extension(path).toLowerCase() == '.ics');
  }

  Future<({PseudoMessageType type, Map<String, dynamic> data})?>
  _calendarProjectionFromAttachment(
    FileMetadataData metadata, {
    required String metadataId,
  }) async {
    final String path = metadata.path?.trim() ?? '';
    if (path.isEmpty) {
      return null;
    }
    final File file = File(path);
    try {
      if (!await file.exists()) {
        return null;
      }
      final CalendarImportResult result = await const CalendarTransferService()
          .importFromFile(file);
      final model = result.model;
      if (model == null ||
          model.collection?.method?.isMeetingSchedulingMethod == true ||
          model.journals.isNotEmpty ||
          model.availability.isNotEmpty ||
          model.deletedTaskIds.isNotEmpty ||
          model.deletedDayEventIds.isNotEmpty ||
          model.deletedJournalIds.isNotEmpty ||
          model.deletedCriticalPathIds.isNotEmpty ||
          model.collection?.rawComponents.isNotEmpty == true) {
        return null;
      }
      final tasks = model.tasks.values.toList(growable: false);
      final dayEvents = model.dayEvents.values.toList(growable: false);
      final criticalPaths = model.criticalPaths.values.toList(growable: false);
      final overlays = model.availabilityOverlays.values.toList(
        growable: false,
      );
      if (criticalPaths.length == 1 && dayEvents.isEmpty && overlays.isEmpty) {
        final path = criticalPaths.single;
        final pathTasks = path.orderedAvailableTasks(tasks);
        if (pathTasks.length != tasks.length ||
            pathTasks.length != path.taskIds.length ||
            pathTasks.length < 2) {
          return null;
        }
        final fragment = CalendarFragment.criticalPath(
          path: path,
          tasks: pathTasks,
        );
        return (
          type: PseudoMessageType.calendarFragment,
          data: fragment.toJson(),
        );
      }
      if (criticalPaths.isNotEmpty) {
        return null;
      }
      if (overlays.length == 1 && tasks.isEmpty && dayEvents.isEmpty) {
        final message = CalendarAvailabilityMessage.share(
          share: CalendarAvailabilityShare(
            id: metadataId,
            overlay: overlays.single,
          ),
        );
        return (
          type: PseudoMessageType.calendarAvailabilityShare,
          data: message.toJson(),
        );
      }
      if (overlays.isNotEmpty) {
        return null;
      }
      if (tasks.length == 1 && dayEvents.isEmpty) {
        return (
          type: PseudoMessageType.calendarTaskIcs,
          data: CalendarTaskIcsMessage(
            task: tasks.single,
            collection: model.collection,
          ).toJson(),
        );
      }
      if (tasks.isEmpty && dayEvents.length == 1) {
        final fragment = CalendarFragment.dayEvent(event: dayEvents.single);
        return (
          type: PseudoMessageType.calendarFragment,
          data: fragment.toJson(),
        );
      }
      return null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _refreshVisibleAttachmentProjection(
    Emitter<ChatState> emit,
  ) async {
    if (state.items.isEmpty) {
      return;
    }
    final attachmentMaps = await _loadAttachmentMaps(state.items);
    if (emit.isDone) {
      return;
    }
    final nextMetadataIds = _metadataIdsForState(
      messages: state.items,
      attachmentsByMessageId: attachmentMaps.attachmentsByMessageId,
      pinnedMessages: state.pinnedMessages,
    );
    await _syncFileMetadataSubscriptions(nextMetadataIds);
    if (emit.isDone) {
      return;
    }
    final metadataIdsToLoad = <String>{
      for (final id in nextMetadataIds)
        if (state.fileMetadataById[id] == null) id,
    };
    final loadedMetadata = metadataIdsToLoad.isEmpty
        ? const <FileMetadataData>[]
        : await _messageService.loadFileMetadataByIds(metadataIdsToLoad);
    if (emit.isDone) {
      return;
    }
    final loadedMetadataById = <String, FileMetadataData>{
      for (final metadata in loadedMetadata) metadata.id: metadata,
    };
    final nextFileMetadataById = _pruneFileMetadataById(
      metadataIds: nextMetadataIds,
      existing: <String, FileMetadataData?>{
        ...state.fileMetadataById,
        ...loadedMetadataById,
      },
    );
    if (_stringListMapEquals(
          state.attachmentMetadataIdsByMessageId,
          attachmentMaps.attachmentsByMessageId,
        ) &&
        mapEquals(
          state.attachmentGroupLeaderByMessageId,
          attachmentMaps.groupLeaderByMessageId,
        ) &&
        mapEquals(state.fileMetadataById, nextFileMetadataById)) {
      return;
    }
    emit(
      _withEmailContentPreparationProjection(
        state.copyWith(
          attachmentMetadataIdsByMessageId:
              attachmentMaps.attachmentsByMessageId,
          attachmentGroupLeaderByMessageId:
              attachmentMaps.groupLeaderByMessageId,
          fileMetadataById: nextFileMetadataById,
        ),
      ),
    );
    _reportVisibleEmailContentMessages(state.items);
  }

  Set<String> _metadataIdsForState({
    required List<Message> messages,
    required Map<String, List<String>> attachmentsByMessageId,
    required List<PinnedMessageItem> pinnedMessages,
  }) {
    final metadataIds = <String>{};
    for (final attachmentIds in attachmentsByMessageId.values) {
      for (final id in attachmentIds) {
        final trimmed = id.trim();
        if (trimmed.isEmpty) {
          continue;
        }
        metadataIds.add(trimmed);
      }
    }
    for (final message in messages) {
      final metadataId = message.fileMetadataID?.trim();
      if (metadataId == null || metadataId.isEmpty) {
        continue;
      }
      metadataIds.add(metadataId);
    }
    for (final item in pinnedMessages) {
      for (final id in item.attachmentMetadataIds) {
        final trimmed = id.trim();
        if (trimmed.isEmpty) {
          continue;
        }
        metadataIds.add(trimmed);
      }
    }
    return metadataIds;
  }

  Map<String, FileMetadataData?> _pruneFileMetadataById({
    required Set<String> metadataIds,
    required Map<String, FileMetadataData?> existing,
  }) {
    if (metadataIds.isEmpty || existing.isEmpty) {
      return const <String, FileMetadataData?>{};
    }
    final nextMetadataById = <String, FileMetadataData?>{};
    for (final id in metadataIds) {
      if (!existing.containsKey(id)) {
        continue;
      }
      nextMetadataById[id] = existing[id];
    }
    return nextMetadataById;
  }

  bool _stringListMapEquals(
    Map<String, List<String>> left,
    Map<String, List<String>> right,
  ) {
    if (left.length != right.length) {
      return false;
    }
    for (final entry in left.entries) {
      final rightValue = right[entry.key];
      if (rightValue == null || !listEquals(entry.value, rightValue)) {
        return false;
      }
    }
    return true;
  }

  Future<void> _syncFileMetadataSubscriptions(Set<String> metadataIds) async {
    if (isClosed) return;
    final normalizedIds = <String>{
      for (final id in metadataIds)
        if (id.trim().isNotEmpty) id.trim(),
    };
    final sameIds =
        normalizedIds.length == _trackedFileMetadataIds.length &&
        normalizedIds.containsAll(_trackedFileMetadataIds);
    if (sameIds && _fileMetadataSubscription != null) return;
    if (!sameIds) {
      _fileMetadataRetryAttempts = _emptyMessageCount;
    }
    _trackedFileMetadataIds = normalizedIds;
    final previous = _fileMetadataSubscription;
    _fileMetadataSubscription = null;
    if (previous != null) {
      _fileMetadataSubscriptionCancelling = true;
      try {
        await _detachAndCancelSubscription(previous);
      } finally {
        _fileMetadataSubscriptionCancelling = false;
      }
    }
    if (isClosed) return;
    if (normalizedIds.isEmpty) return;
    _fileMetadataSubscription = _messageService
        .fileMetadataByIdsStream(normalizedIds)
        .listen(
          (metadataById) =>
              add(_FileMetadataBatchUpdated(metadataById: metadataById)),
          onError: (Object error, StackTrace stackTrace) {
            _fileMetadataSubscription = null;
            _retryFileMetadataSubscription();
          },
          onDone: () {
            _fileMetadataSubscription = null;
            _retryFileMetadataSubscription();
          },
        );
  }

  void _retryFileMetadataSubscription() {
    if (isClosed ||
        _fileMetadataSubscriptionCancelling ||
        _trackedFileMetadataIds.isEmpty) {
      return;
    }
    if (_fileMetadataRetryAttempts >= 3) {
      return;
    }
    _fileMetadataRetryAttempts += 1;
    unawaited(_syncFileMetadataSubscriptions(_trackedFileMetadataIds));
  }

  Future<void> _onChatPinnedMessagesOpened(
    ChatPinnedMessagesOpened event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    if (chat == null) {
      return;
    }
    switch (state.pinnedMessagesStatus) {
      case ChatPinnedMessagesStatus.idle:
        emit(
          state.copyWith(
            pinnedMessagesStatus: ChatPinnedMessagesStatus.loading,
          ),
        );
        await _refreshPinnedMessagesFromDatabase(chat);
      case ChatPinnedMessagesStatus.loaded:
        await _hydratePinnedMessagesIfNeeded(chat, emit);
      case ChatPinnedMessagesStatus.loading:
      case ChatPinnedMessagesStatus.hydrating:
        await _markLatestPinnedMessageNoticeSeen(emit);
        return;
      case ChatPinnedMessagesStatus.failure:
        return;
    }
    await _markLatestPinnedMessageNoticeSeen(emit);
  }

  Future<void> _onChatPinnedMessagesRetryRequested(
    ChatPinnedMessagesRetryRequested event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    if (chat == null || !state.pinnedMessagesStatus.canRetry) {
      return;
    }
    emit(
      state.copyWith(pinnedMessagesStatus: ChatPinnedMessagesStatus.loading),
    );
    await _refreshPinnedMessagesFromDatabase(chat);
  }

  Future<void> _onChatPinnedMessageNoticeHidden(
    ChatPinnedMessageNoticeHidden event,
    Emitter<ChatState> emit,
  ) async {
    final latest = state.latestPinnedMessageNotice;
    final seenAt = state.lastSeenPinnedMessageAt;
    if (latest == null ||
        (seenAt != null && !latest.pinnedAt.isAfter(seenAt))) {
      return;
    }
    final sourceKey = _pinnedMessagesSourceKey;
    final markedAt = await _markPinnedMessageNoticeSeen(
      latest: latest,
      seenAt: seenAt,
      sourceKey: sourceKey,
    );
    if (sourceKey != _pinnedMessagesSourceKey) {
      return;
    }
    emit(state.copyWith(lastSeenPinnedMessageAt: markedAt));
  }

  Future<void> _markLatestPinnedMessageNoticeSeen(
    Emitter<ChatState> emit,
  ) async {
    final latest = state.latestPinnedMessageNotice;
    if (latest == null) {
      return;
    }
    final sourceKey = _pinnedMessagesSourceKey;
    final markedAt = await _markPinnedMessageNoticeSeen(
      latest: latest,
      seenAt: state.lastSeenPinnedMessageAt,
      sourceKey: sourceKey,
    );
    if (sourceKey != _pinnedMessagesSourceKey) {
      return;
    }
    emit(state.copyWith(lastSeenPinnedMessageAt: markedAt));
  }

  Future<DateTime?> _markPinnedMessageNoticeSeen({
    required ChatPinnedMessageNotice latest,
    required DateTime? seenAt,
    required String? sourceKey,
  }) async {
    if (!sessionMode.allowsRemoteActivity) {
      return seenAt;
    }
    if (seenAt != null && !latest.pinnedAt.isAfter(seenAt)) {
      return seenAt;
    }
    _lastSeenPinnedMessageSourceKey = sourceKey;
    _lastSeenPinnedMessageAt = latest.pinnedAt;
    try {
      await _messageService.saveLastSeenPinnedMessageAt(
        chatId: latest.chatId,
        seenAt: latest.pinnedAt,
      );
    } on XmppException catch (error, stackTrace) {
      _log.safeFine(
        'Failed to save latest seen pinned message timestamp.',
        error,
        stackTrace,
      );
    }
    return latest.pinnedAt;
  }

  Future<void> _hydratePinnedMessagesIfNeeded(
    Chat chat,
    Emitter<ChatState> emit,
  ) async {
    final sourceKey = _pinnedMessagesSourceKey;
    final missing = _missingPinnedMessageIds(state.pinnedMessages);
    if (missing.isEmpty) {
      return;
    }
    emit(
      state.copyWith(pinnedMessagesStatus: ChatPinnedMessagesStatus.hydrating),
    );
    if (chat.defaultTransport.isEmail) {
      await _pruneResolvedPinnedMessages(missing);
      await _refreshPinnedMessagesFromDatabase(chat);
    } else {
      await _hydratePinnedMessagesFromMam(chat, missing);
    }
    if (!_isCurrentPinnedMessagesSource(sourceKey)) {
      return;
    }
    emit(state.copyWith(pinnedMessagesStatus: ChatPinnedMessagesStatus.loaded));
  }

  Future<DateTime?> _loadLastSeenPinnedMessageAt(String? sourceKey) async {
    if (sourceKey == null) {
      return null;
    }
    if (_lastSeenPinnedMessageSourceKey == sourceKey) {
      return _lastSeenPinnedMessageAt;
    }
    try {
      final seenAt = await _messageService.loadLastSeenPinnedMessageAt(
        sourceKey,
      );
      _lastSeenPinnedMessageSourceKey = sourceKey;
      _lastSeenPinnedMessageAt = seenAt;
      return seenAt;
    } on XmppException catch (error, stackTrace) {
      _log.safeFine(
        'Failed to load latest seen pinned message timestamp.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  void _clearLastSeenPinnedMessageCache() {
    _lastSeenPinnedMessageSourceKey = null;
    _lastSeenPinnedMessageAt = null;
  }

  ChatPinnedMessageNotice? _latestPinnedMessageNoticeForEntries(
    List<PinnedMessageAggregate> entries,
  ) {
    final currentNotices = _pinnedMessageNoticesForEntries(entries);
    if (currentNotices.isEmpty) {
      return null;
    }
    return _latestPinnedMessageNotice(currentNotices);
  }

  Set<ChatPinnedMessageNotice> _pinnedMessageNoticesForEntries(
    List<PinnedMessageAggregate> entries,
  ) {
    if (entries.isEmpty) {
      return const <ChatPinnedMessageNotice>{};
    }
    final notices = <ChatPinnedMessageNotice>{};
    for (final entry in entries) {
      if (entry.pinnedBySelf) {
        continue;
      }
      final messageId = entry.messageReferenceId.trim();
      final chatId = entry.chatId.trim();
      if (messageId.isEmpty || chatId.isEmpty) {
        continue;
      }
      notices.add(
        ChatPinnedMessageNotice(
          messageStanzaId: messageId,
          chatId: chatId,
          pinnedAt: entry.pinnedAt,
        ),
      );
    }
    return Set<ChatPinnedMessageNotice>.unmodifiable(notices);
  }

  ChatPinnedMessageNotice _latestPinnedMessageNotice(
    Set<ChatPinnedMessageNotice> notices,
  ) {
    ChatPinnedMessageNotice? latest;
    for (final notice in notices) {
      final current = latest;
      if (current == null) {
        latest = notice;
        continue;
      }
      if (notice.isAfter(current)) {
        latest = notice;
      }
    }
    return latest!;
  }

  Future<void> _onChatPinnedMessageSelected(
    ChatPinnedMessageSelected event,
    Emitter<ChatState> emit,
  ) async {
    final messageId = event.messageStanzaId.trim();
    if (messageId.isEmpty) {
      return;
    }
    final chat = state.chat;
    if (chat == null) {
      return;
    }
    _beginHistoryJump(event);
    final currentMessage = _messageForProtocolReference(state.items, messageId);
    if (currentMessage != null) {
      _pendingScrollTargetMessageId = null;
      _emitScrollTargetRequest(emit, currentMessage.stanzaID);
      return;
    }
    if (!_forceAllWithContactViewFilter &&
        state.viewFilter == MessageTimelineFilter.directOnly) {
      await _applyViewFilter(
        MessageTimelineFilter.allWithContact,
        emit: emit,
        persist: false,
        chatId: chat.chatId,
      );
    }
    final sourceKey = _pinnedMessagesSourceKey;
    final showsLoading =
        state.pinnedMessagesStatus == ChatPinnedMessagesStatus.loaded;
    if (showsLoading) {
      emit(
        state.copyWith(
          pinnedMessagesStatus: ChatPinnedMessagesStatus.hydrating,
        ),
      );
    }
    final Message? target;
    try {
      target = await _ensurePinnedMessageAvailableLocally(
        chat: chat,
        messageId: messageId,
      );
    } finally {
      if (showsLoading &&
          _isCurrentPinnedMessagesSource(sourceKey) &&
          state.pinnedMessagesStatus.isHydrating) {
        emit(
          state.copyWith(pinnedMessagesStatus: ChatPinnedMessagesStatus.loaded),
        );
      }
    }
    if (!_isCurrentHistoryJump(event, chat)) return;
    if (target == null ||
        target.timestamp == null ||
        target.chatId != chat.chatId ||
        target.retracted) {
      _pendingScrollTargetMessageId = null;
      emit(
        _attachToast(
          state,
          const ChatToast(
            message: ChatMessageKey.chatPinnedMissingMessage,
            variant: ChatToastVariant.warning,
          ),
        ),
      );
      return;
    }
    _pendingScrollTargetMessageId = target.stanzaID;
    await _subscribeThroughMessage(chat: chat, target: target);
    if (!_isCurrentHistoryJump(event, chat)) return;
    if (_containsMessageId(state.items, target.stanzaID)) {
      _pendingScrollTargetMessageId = null;
      _emitScrollTargetRequest(emit, target.stanzaID);
    }
  }

  Future<void> _onChatImportantMessageSelected(
    ChatImportantMessageSelected event,
    Emitter<ChatState> emit,
  ) async {
    final messageId = event.exactStanzaId
        ? event.messageReferenceId
        : event.messageReferenceId.trim();
    if (messageId.trim().isEmpty) {
      return;
    }
    final chat = state.chat;
    if (chat == null) {
      return;
    }
    _beginHistoryJump(event);
    final currentMessage = event.exactStanzaId
        ? state.items.where((item) => item.stanzaID == messageId).firstOrNull
        : _messageForProtocolReference(state.items, messageId);
    if (currentMessage != null) {
      _pendingScrollTargetMessageId = null;
      _emitScrollTargetRequest(emit, currentMessage.stanzaID);
      return;
    }
    if (!_forceAllWithContactViewFilter &&
        state.viewFilter == MessageTimelineFilter.directOnly) {
      await _applyViewFilter(
        MessageTimelineFilter.allWithContact,
        emit: emit,
        persist: false,
        chatId: chat.chatId,
      );
    }
    final target = event.exactStanzaId
        ? await _messageService.loadMessageByStanzaId(
            messageId,
            chatId: chat.chatId,
          )
        : await _ensureImportantMessageAvailableLocally(
            chat: chat,
            messageId: messageId,
          );
    if (!_isCurrentHistoryJump(event, chat)) return;
    if (target == null || target.timestamp == null) {
      _pendingScrollTargetMessageId = null;
      return;
    }
    _pendingScrollTargetMessageId = target.stanzaID;
    await _subscribeThroughMessage(chat: chat, target: target);
    if (!_isCurrentHistoryJump(event, chat)) return;
    if (_containsMessageId(state.items, target.stanzaID)) {
      _pendingScrollTargetMessageId = null;
      _emitScrollTargetRequest(emit, target.stanzaID);
    }
  }

  void _beginHistoryJump(ChatEvent event) {
    _historyJumpRequest = event;
    _pendingScrollTargetMessageId = null;
    _unreadBoundaryScrollRequested = true;
  }

  bool _isCurrentHistoryJump(ChatEvent event, Chat chat) =>
      identical(event, _historyJumpRequest) &&
      state.chat?.chatId == chat.chatId;

  Set<String> _missingPinnedMessageIds(List<PinnedMessageItem> items) {
    final missing = <String>{};
    for (final item in items) {
      if (item.message != null) {
        continue;
      }
      final stanzaId = item.messageStanzaId.trim();
      if (stanzaId.isEmpty) {
        continue;
      }
      missing.add(stanzaId);
    }
    return missing;
  }

  bool _isPinnedMessageInChat({
    required Chat chat,
    required String messageReferenceId,
  }) {
    final sourceKey = _resolvePinnedMessagesChatJid(chat);
    if (sourceKey == null) {
      return false;
    }
    final messageId = messageReferenceId.trim();
    if (messageId.isEmpty) {
      return false;
    }
    for (final item in state.pinnedMessages) {
      if (item.messageStanzaId.trim() != messageId) {
        continue;
      }
      if (sameNormalizedAddressValue(item.chatId, sourceKey)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _hydratePinnedMessagesFromMam(
    Chat chat,
    Set<String> missingStanzaIds,
  ) async {
    if (!_xmppAllowedForChat(chat)) {
      return;
    }
    if (state.items.isEmpty) {
      await _hydrateLatestFromMam(chat);
      missingStanzaIds = await _pruneResolvedPinnedMessages(missingStanzaIds);
      await _refreshPinnedMessagesFromDatabase(chat);
    }
    for (
      var attempt = 0;
      attempt < _pinnedMessagesFetchPageLimit && missingStanzaIds.isNotEmpty;
      attempt += 1
    ) {
      final previousCount = await _archivedMessageCount(chat);
      await _loadEarlierFromMam();
      missingStanzaIds = await _pruneResolvedPinnedMessages(missingStanzaIds);
      await _refreshPinnedMessagesFromDatabase(chat);
      final nextCount = await _archivedMessageCount(chat);
      if (nextCount <= previousCount) {
        break;
      }
    }
  }

  Future<Set<String>> _pruneResolvedPinnedMessages(
    Set<String> missingStanzaIds,
  ) async {
    if (missingStanzaIds.isEmpty) {
      return missingStanzaIds;
    }
    final chatId = state.chat?.chatId;
    if (chatId == null) {
      return missingStanzaIds;
    }
    final resolvedMessages = await _messageService
        .loadMessagesByProtocolReferenceIds(missingStanzaIds, chatId: chatId);
    if (resolvedMessages.isEmpty) {
      return missingStanzaIds;
    }
    final resolvedIds = <String>{};
    for (final message in resolvedMessages) {
      resolvedIds.addAll(message.referenceIds);
    }
    missingStanzaIds.removeAll(resolvedIds);
    return missingStanzaIds;
  }

  Future<void> _refreshPinnedMessagesFromDatabase(Chat chat) async {
    final sourceKey = _resolvePinnedMessagesChatJid(chat);
    _pinnedMessagesSourceKey ??= sourceKey;
    if (!_isCurrentPinnedMessagesSource(sourceKey)) {
      return;
    }
    if (sourceKey == null) {
      add(
        const _PinnedMessagesUpdated(
          sourceKey: null,
          items: <PinnedMessageAggregate>[],
        ),
      );
      return;
    }
    try {
      final entries = await _messageService.loadPinnedMessages(sourceKey);
      add(_PinnedMessagesUpdated(sourceKey: sourceKey, items: entries));
    } on XmppException catch (error, stackTrace) {
      _log.safeFine('Failed to load pinned messages.', error, stackTrace);
      add(_PinnedMessagesLoadFailed(sourceKey));
    }
  }

  Future<void> _onChatInviteRequested(
    ChatInviteRequested event,
    Emitter<ChatState> emit,
  ) async {
    ChatMessageKey? failure = ChatMessageKey.chatInviteSendFailed;
    var variant = ChatToastVariant.destructive;
    try {
      if (!sessionMode.allowsRemoteActivity) return;
      final chat = event.chat;
      if (chat.type != ChatType.groupChat ||
          chat.accountJid != _chatsService.myJid ||
          chat.chatId != chat.peerJid) {
        return;
      }
      final roomState = event.roomState;
      if (roomState == null) {
        failure = ChatMessageKey.chatMembersLoading;
        variant = ChatToastVariant.warning;
        return;
      }
      if (!sameBareAddress(roomState.roomJid, chat.peerJid)) return;
      if (!roomState.myAffiliation.isOwner &&
          !roomState.myAffiliation.isAdmin &&
          !roomState.myRole.isModerator) {
        failure = ChatMessageKey.chatInvitePermissionDenied;
        variant = ChatToastVariant.warning;
        return;
      }
      final invitee = validatedBareAddress(event.jid);
      final accountDomain = addressDomainPart(chat.accountJid);
      if (invitee == null ||
          accountDomain == null ||
          addressDomainPart(invitee) != accountDomain) {
        failure = ChatMessageKey.chatInviteDomainRestricted;
        variant = ChatToastVariant.warning;
        return;
      }
      if (roomState.occupants.values.any(
        (occupant) => sameBareAddress(occupant.realJid, invitee),
      )) {
        failure = ChatMessageKey.chatInviteAlreadyMember;
        variant = ChatToastVariant.warning;
        return;
      }
      await _mucService.inviteUserToRoom(
        roomJid: chat.chatId,
        inviteeJid: invitee,
        reason: event.reason,
      );
      failure = null;
    } on XmppException catch (error, stackTrace) {
      _log.safeFine('Failed to send room invite.', error, stackTrace);
    } on TimeoutException catch (error, stackTrace) {
      _log.safeFine('Room invite timed out.', error, stackTrace);
    } finally {
      if (event.completer case final completer?) {
        completer.complete(failure);
      } else {
        emit(
          state.copyWith(
            toast: ChatToast(
              message: failure ?? ChatMessageKey.chatInviteSent,
              variant: failure == null ? ChatToastVariant.info : variant,
            ),
            toastId: state.toastId + 1,
          ),
        );
      }
    }
  }

  Future<void> _onInviteRevocationRequested(
    ChatInviteRevocationRequested event,
    Emitter<ChatState> emit,
  ) async {
    var revoked = false;
    try {
      if (!sessionMode.allowsRemoteActivity) return;
      final chat = state.chat;
      final accountJid = validatedBareAddress(_chatsService.myJid);
      final message = event.message;
      if (chat == null ||
          accountJid == null ||
          chat.accountJid != accountJid ||
          chat.type != ChatType.chat ||
          chat.chatId != chat.peerJid ||
          message.chatId != chat.chatId ||
          validatedBareAddress(message.senderJid) != accountJid ||
          message.pseudoMessageType != PseudoMessageType.mucInvite) {
        return;
      }
      final data = message.pseudoMessageData;
      if (data == null) return;
      final room = data['roomJid'];
      final recipient = data['invitee'];
      final inviter = data['inviter'];
      final token = data['token'];
      if (room is! String ||
          recipient is! String ||
          inviter is! String ||
          token is! String ||
          token.isEmpty ||
          token.trim() != token) {
        return;
      }
      final roomJid = validatedMucRoomAddress(room);
      final invitee = validatedBareAddress(recipient);
      if (roomJid == null ||
          invitee == null ||
          invitee != chat.peerJid ||
          validatedBareAddress(inviter) != accountJid) {
        return;
      }
      await _mucService.revokeInvite(
        roomJid: roomJid,
        inviteeJid: invitee,
        token: token,
      );
      revoked = true;
      if (state.chat?.chatId != message.chatId) return;
      emit(
        state.copyWith(
          toast: const ChatToast(message: ChatMessageKey.chatInviteRevoked),
          toastId: state.toastId + 1,
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.safeWarning('Failed to revoke room invitation.', error, stackTrace);
    } on TimeoutException catch (error, stackTrace) {
      _log.safeWarning(
        'Room invitation revocation timed out.',
        error,
        stackTrace,
      );
    } finally {
      if (!event.completer.isCompleted) {
        event.completer.complete(revoked);
      }
    }
  }

  Future<void> _onInviteJoinRequested(
    ChatInviteJoinRequested event,
    Emitter<ChatState> emit,
  ) async {
    var joined = false;
    try {
      if (!sessionMode.allowsRemoteActivity) return;
      final chat = state.chat;
      final accountJid = normalizedBareAddressValue(_chatsService.myJid);
      if (chat == null ||
          accountJid == null ||
          chat.accountJid != accountJid ||
          event.message.chatId != chat.chatId ||
          event.message.pseudoMessageType != PseudoMessageType.mucInvite) {
        return;
      }
      final data = event.message.pseudoMessageData;
      if (data == null) return;
      final rawRoom = data['roomJid'];
      final roomName = data['roomName'];
      final inviteToken = data['token'];
      final inviter = data['inviter'];
      final invitee = data['invitee'];
      final password = data['password'];
      if (rawRoom is! String ||
          (roomName != null && roomName is! String) ||
          (inviteToken != null && inviteToken is! String) ||
          (inviter != null && inviter is! String) ||
          (invitee != null && invitee is! String) ||
          (password != null && password is! String)) {
        return;
      }
      final roomJid = validatedMucRoomAddress(rawRoom);
      if (roomJid == null ||
          (inviteToken is String &&
              (inviteToken.isEmpty || inviteToken.trim() != inviteToken)) ||
          (invitee != null && !sameBareAddress(invitee, accountJid))) {
        return;
      }
      await _mucService.acceptRoomInvite(
        roomJid: roomJid,
        roomName: roomName as String?,
        inviteToken: inviteToken as String?,
        inviterJid: inviter as String?,
        inviteeJid: invitee as String?,
        password: password as String?,
      );
      if (_mucService.roomStateFor(roomJid)?.isReadyForMessaging != true) {
        return;
      }
      joined = true;
      emit(
        state.copyWith(
          toast: const ChatToast(message: ChatMessageKey.chatInviteJoinSuccess),
          toastId: state.toastId + 1,
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to join invited room', error, stackTrace);
    } on TimeoutException catch (error, stackTrace) {
      _log.warning('Timed out joining invited room', error, stackTrace);
    } finally {
      if (!event.completer.isCompleted) {
        event.completer.complete(joined);
      }
    }
  }

  Future<void> _onLeaveRoomRequested(
    ChatLeaveRoomRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      final completer = event.completer;
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
      return;
    }
    final chat = state.chat;
    final completer = event.completer;
    if (chat == null ||
        chat.type != ChatType.groupChat ||
        chat.accountJid == null ||
        chat.accountJid != _chatsService.myJid ||
        chat.peerJid != chat.chatId ||
        chat.chatId != event.chatId) {
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
      return;
    }
    final chatId = event.chatId;
    try {
      await _mucService.leaveRoom(chatId);
      if (state.chat?.chatId == chatId) {
        emit(
          state.copyWith(
            roomState: _mucService.roomStateFor(chatId) ?? state.roomState,
            roomMemberSections: const [],
          ),
        );
      }
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to leave room $chatId', error, stackTrace);
      emit(
        state.copyWith(
          toast: const ChatToast(
            message: ChatMessageKey.chatLeaveRoomFailed,
            variant: ChatToastVariant.destructive,
          ),
          toastId: state.toastId + 1,
        ),
      );
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
    } on TimeoutException catch (error, stackTrace) {
      _log.warning('Timed out leaving room $chatId', error, stackTrace);
      emit(
        state.copyWith(
          toast: const ChatToast(
            message: ChatMessageKey.chatLeaveRoomFailed,
            variant: ChatToastVariant.destructive,
          ),
          toastId: state.toastId + 1,
        ),
      );
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
    }
  }

  Future<void> _onDestroyRoomRequested(
    ChatDestroyRoomRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      final completer = event.completer;
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
      return;
    }
    final chat = state.chat;
    final completer = event.completer;
    if (chat == null ||
        chat.type != ChatType.groupChat ||
        chat.accountJid == null ||
        chat.accountJid != _chatsService.myJid ||
        chat.peerJid != chat.chatId ||
        chat.chatId != event.chatId) {
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
      return;
    }
    final chatId = event.chatId;
    try {
      await _mucService.destroyRoom(roomJid: chatId);
      if (state.chat?.chatId == chatId) {
        emit(
          state.copyWith(
            roomState: _mucService.roomStateFor(chatId) ?? state.roomState,
            roomMemberSections: const [],
          ),
        );
      }
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to destroy room $chatId', error, stackTrace);
      emit(
        state.copyWith(
          toast: const ChatToast(
            message: ChatMessageKey.chatDestroyRoomFailed,
            variant: ChatToastVariant.destructive,
          ),
          toastId: state.toastId + 1,
        ),
      );
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
    } on TimeoutException catch (error, stackTrace) {
      _log.warning('Timed out destroying room $chatId', error, stackTrace);
      emit(
        state.copyWith(
          toast: const ChatToast(
            message: ChatMessageKey.chatDestroyRoomFailed,
            variant: ChatToastVariant.destructive,
          ),
          toastId: state.toastId + 1,
        ),
      );
      if (completer != null && !completer.isCompleted) {
        completer.completeError(XmppMessageException());
      }
    }
  }

  Future<void> _onNicknameChangeRequested(
    ChatNicknameChangeRequested event,
    Emitter<ChatState> emit,
  ) async {
    ChatMessageKey? failure = ChatMessageKey.chatNicknameUpdateFailed;
    try {
      final chat = state.chat;
      final trimmed = event.nickname.trim();
      if (!sessionMode.allowsRemoteActivity ||
          chat == null ||
          chat.type != ChatType.groupChat ||
          chat.accountJid == null ||
          chat.accountJid != _chatsService.myJid ||
          chat.peerJid != chat.chatId ||
          chat.chatId != event.chatId ||
          trimmed.isEmpty) {
        return;
      }
      await _mucService.changeNickname(
        roomJid: event.chatId,
        nickname: trimmed,
      );
      final roomState = _mucService.roomStateFor(event.chatId);
      if (roomState == null ||
          roomState.roomJid != chat.peerJid ||
          !roomState.isReadyForMessaging ||
          roomState.selfNick != trimmed) {
        return;
      }
      failure = null;
      if (state.chat?.chatId != event.chatId) return;
      emit(
        state.copyWith(
          roomState: roomState,
          toast: const ChatToast(message: ChatMessageKey.chatNicknameUpdated),
          toastId: state.toastId + 1,
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.safeWarning(
        'Failed to change nickname for ${event.chatId}',
        error,
        stackTrace,
      );
    } on TimeoutException catch (error, stackTrace) {
      _log.safeWarning(
        'Timed out changing nickname for ${event.chatId}',
        error,
        stackTrace,
      );
    } finally {
      final completer = event.completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(failure);
      }
      if (failure != null && completer == null) {
        emit(
          state.copyWith(
            toast: ChatToast(
              message: failure,
              variant: ChatToastVariant.destructive,
            ),
            toastId: state.toastId + 1,
          ),
        );
      }
    }
  }

  Future<void> _onRoomAvatarChangeRequested(
    ChatRoomAvatarChangeRequested event,
    Emitter<ChatState> emit,
  ) async {
    ChatMessageKey? failure = ChatMessageKey.chatRoomAvatarUpdateFailed;
    try {
      final chat = event.chat;
      if (!sessionMode.allowsRemoteActivity ||
          chat.type != ChatType.groupChat ||
          chat.accountJid == null ||
          chat.accountJid != _chatsService.myJid ||
          chat.peerJid != chat.chatId ||
          event.roomState.roomJid != chat.peerJid ||
          state.chat?.chatId != chat.chatId ||
          event.avatar.bytes.isEmpty) {
        return;
      }
      final roomState = _mucService.roomStateFor(chat.chatId);
      if (roomState == null ||
          roomState.roomJid != chat.peerJid ||
          !roomState.canEditAvatar) {
        failure = ChatMessageKey.chatRoomAvatarPermissionDenied;
        return;
      }
      emit(state.copyWith(roomAvatarUpdateStatus: RequestStatus.loading));
      final updated = await _mucService.updateRoomAvatar(
        roomJid: chat.chatId,
        avatar: event.avatar,
      );
      if (!updated) return;
      failure = null;
      if (state.chat?.chatId != chat.chatId) return;
      emit(
        state.copyWith(
          roomAvatarUpdateStatus: RequestStatus.none,
          toast: const ChatToast(message: ChatMessageKey.chatRoomAvatarUpdated),
          toastId: state.toastId + 1,
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.safeWarning(_roomAvatarUpdateFailedLogMessage, error, stackTrace);
    } on TimeoutException catch (error, stackTrace) {
      _log.safeWarning(_roomAvatarUpdateFailedLogMessage, error, stackTrace);
    } on FileSystemException catch (error, stackTrace) {
      _log.safeWarning(_roomAvatarUpdateFailedLogMessage, error, stackTrace);
    } finally {
      final completer = event.completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(failure);
      }
      if (state.chat?.chatId == event.chat.chatId) {
        emit(state.copyWith(roomAvatarUpdateStatus: RequestStatus.none));
      }
      if (failure != null && completer == null) {
        emit(
          state.copyWith(
            toast: ChatToast(
              message: failure,
              variant: ChatToastVariant.destructive,
            ),
            toastId: state.toastId + 1,
          ),
        );
      }
    }
  }

  Future<void> _onContactRenameRequested(
    ChatContactRenameRequested event,
    Emitter<ChatState> emit,
  ) async {
    bool success = false;
    try {
      final chat = event.chat;
      if (!sessionMode.allowsRemoteActivity ||
          chat.type != ChatType.chat ||
          state.chat?.chatId != chat.chatId ||
          state.chat?.accountJid != chat.accountJid ||
          state.chat?.peerJid != chat.peerJid) {
        return;
      }
      await _chatsService.renameChatContact(
        jid: chat.chatId,
        displayName: event.displayName.trim(),
      );
      success = true;
      if (state.chat?.chatId != chat.chatId) return;
      emit(
        state.copyWith(
          toast: ChatToast(messageText: event.successMessage),
          toastId: state.toastId + 1,
        ),
      );
    } on XmppAbortedException {
    } on XmppContactDirectoryException catch (error, stackTrace) {
      _log.safeWarning(_contactRenameFailedLogMessage, error, stackTrace);
      if (event.completer == null && state.chat?.chatId == event.chat.chatId) {
        emit(
          state.copyWith(
            toast: ChatToast(
              messageText: event.failureMessage,
              variant: ChatToastVariant.destructive,
            ),
            toastId: state.toastId + 1,
          ),
        );
      }
    } finally {
      final completer = event.completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(success);
      }
    }
  }

  Future<void> _onChatModerationActionRequested(
    ChatModerationActionRequested event,
    Emitter<ChatState> emit,
  ) async {
    final completer = event.completer;
    ChatMessageKey? failure = ChatMessageKey.chatModerationFailed;
    try {
      final chat = event.chat;
      if (!sessionMode.allowsRemoteActivity ||
          chat.type != ChatType.groupChat ||
          chat.accountJid == null ||
          chat.accountJid != _chatsService.myJid ||
          chat.peerJid != chat.chatId ||
          state.chat?.chatId != chat.chatId) {
        return;
      }
      final roomState = _mucService.roomStateFor(chat.chatId);
      final occupant = roomState?.occupants[event.occupantId];
      if (roomState == null ||
          roomState.roomJid != chat.peerJid ||
          occupant == null ||
          !roomState.moderationActionsFor(occupant).contains(event.action)) {
        return;
      }
      switch (event.action) {
        case MucModerationAction.kick:
          await _mucService.kickOccupant(
            roomJid: chat.chatId,
            nick: occupant.nick,
            reason: event.reason,
          );
          break;
        case MucModerationAction.ban:
          final realJid = occupant.realJid;
          if (realJid == null || realJid.isEmpty) {
            throw XmppMessageException();
          }
          await _mucService.banOccupant(
            roomJid: chat.chatId,
            jid: realJid,
            reason: event.reason,
          );
          break;
        case MucModerationAction.member:
        case MucModerationAction.admin:
        case MucModerationAction.owner:
          final realJid = occupant.realJid;
          if (realJid == null || realJid.isEmpty) {
            throw XmppMessageException();
          }
          final nextAffiliation = switch (event.action) {
            MucModerationAction.owner => OccupantAffiliation.owner,
            MucModerationAction.admin => OccupantAffiliation.admin,
            MucModerationAction.member => OccupantAffiliation.member,
            _ => throw StateError('Expected an affiliation action.'),
          };
          await _mucService.changeAffiliation(
            roomJid: chat.chatId,
            jid: realJid,
            affiliation: nextAffiliation,
          );
          break;
        case MucModerationAction.moderator:
        case MucModerationAction.participant:
          final nextRole = event.action == MucModerationAction.moderator
              ? OccupantRole.moderator
              : OccupantRole.participant;
          await _mucService.changeRole(
            roomJid: chat.chatId,
            nick: occupant.nick,
            role: nextRole,
          );
          break;
      }
      failure = null;
      emit(
        state.copyWith(
          toast: ChatToast(
            message: ChatMessageKey.chatModerationRequested,
            messageActionLabel: event.actionLabel,
            messageTargetLabel: occupant.nick,
          ),
          toastId: state.toastId + 1,
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.fine(
        'Moderation action ${event.action.name} failed for ${event.occupantId}',
        error,
        stackTrace,
      );
    } on TimeoutException catch (error, stackTrace) {
      _log.fine(
        'Moderation action ${event.action.name} timed out for ${event.occupantId}',
        error,
        stackTrace,
      );
    } finally {
      if (completer != null && !completer.isCompleted) {
        completer.complete(failure);
      }
      if (failure != null && completer == null) {
        emit(
          state.copyWith(
            toast: ChatToast(
              message: failure,
              variant: ChatToastVariant.destructive,
            ),
            toastId: state.toastId + 1,
          ),
        );
      }
    }
  }

  void _onEmailSyncStateChanged(
    _EmailSyncStateChanged event,
    Emitter<ChatState> emit,
  ) {
    _applyEmailSyncState(event.state, emit);
  }

  void _applyEmailSyncState(EmailSyncState nextState, Emitter<ChatState> emit) {
    if (!_isEmailChat ||
        !sameBareAddress(state.chat?.accountJid, _chatsService.myJid)) {
      if (state.emailSyncState != nextState) {
        emit(state.copyWith(emailSyncState: nextState));
      }
      return;
    }
    var composerError = state.composerError;
    if (!nextState.requiresAttention) {
      if (composerError != null && composerError == _emailSyncComposerMessage) {
        composerError = null;
      }
      _emailSyncComposerMessage = null;
    } else {
      const message = ChatMessageKey.messageErrorServiceUnavailable;
      _emailSyncComposerMessage = message;
      composerError = message;
    }
    emit(
      state.copyWith(emailSyncState: nextState, composerError: composerError),
    );
  }

  Future<void> _onXmppConnectionStateChanged(
    _XmppConnectionStateChanged event,
    Emitter<ChatState> emit,
  ) async {
    if (_isClosing || isClosed) {
      return;
    }
    final stateChanged = state.xmppConnectionState != event.state;
    final nextXmppPaginationState = _xmppPaginationStateFor(
      state.chat,
      connectionState: event.state,
      previous: state.xmppHistoryPaginationState,
      reset:
          state.xmppConnectionState != ConnectionState.connected &&
          event.state == ConnectionState.connected,
    );
    if (stateChanged ||
        state.xmppHistoryPaginationState != nextXmppPaginationState) {
      emit(
        state.copyWith(
          xmppConnectionState: event.state,
          xmppHistoryPaginationState: nextXmppPaginationState,
        ),
      );
    }
    if (_isClosing || isClosed) {
      return;
    }
    final chat = state.chat;
    if (!_chatStarted ||
        event.state != ConnectionState.connected ||
        chat == null) {
      return;
    }
    if (chat.type == ChatType.groupChat) {
      await _ensureMucMembership(chat);
      if (_isClosing || isClosed) {
        return;
      }
    }
    if (_xmppAllowedForChat(chat) && _canPageXmppHistory(chat)) {
      await _catchUpFromMam();
      if (_isClosing || isClosed) {
        return;
      }
      unawaited(_verifyStaleUnackedMessagesFromMam(chat));
    }
    await _syncPinnedMessagesForChat(chat);
  }

  Future<void> _onChatSettingsUpdated(
    ChatSettingsUpdated event,
    Emitter<ChatState> emit,
  ) async {
    _settingsSnapshot = event.settings;
    _queueAutoDownloadAttachments(
      messages: state.items,
      attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
    );
  }

  Future<void> _onChatMessageFocused(
    ChatMessageFocused event,
    Emitter<ChatState> emit,
  ) async {
    final messageId = event.messageID;
    final chat = state.chat;
    if (messageId == null || chat == null) {
      emit(state.copyWith(focused: null));
      await _syncReferencedMessagesSubscription(const {});
      return;
    }
    var target = state.items
        .where((message) => message.stanzaID == messageId)
        .firstOrNull;
    if (target == null) {
      final fetched = await _messageService.loadMessageByStanzaId(
        messageId,
        chatId: chat.chatId,
      );
      if (fetched != null) {
        final updatedItems = _messagesNewestFirst([
          ...state.items.where(
            (message) => message.stanzaID != fetched.stanzaID,
          ),
          fetched,
        ]);
        emit(state.copyWith(items: updatedItems, focused: fetched));
        await _syncReferencedMessagesSubscription(const {});
        _reportVisibleEmailContentMessages([fetched]);
        _requestEmailOriginalContent(fetched);
        _maybeRequestEmailQuotedText(fetched);
        return;
      }
    }
    emit(state.copyWith(focused: target));
    await _syncReferencedMessagesSubscription(const {});
    if (target != null) {
      _reportVisibleEmailContentMessages([target]);
    }
    _requestEmailOriginalContent(target);
    _maybeRequestEmailQuotedText(target);
  }

  Future<void> _onChatEmailHeadersRequested(
    ChatEmailHeadersRequested event,
    Emitter<ChatState> emit,
  ) async {
    final message = event.message;
    final deltaMessageId = message.deltaMsgId;
    if (deltaMessageId == null || deltaMessageId <= _deltaMessageIdUnset) {
      return;
    }
    if (state.emailRawHeadersByDeltaId.containsKey(deltaMessageId)) {
      return;
    }
    if (state.emailRawHeadersLoading.contains(deltaMessageId)) {
      return;
    }
    final loading = Set<int>.from(state.emailRawHeadersLoading)
      ..add(deltaMessageId);
    final unavailable = Set<int>.from(state.emailRawHeadersUnavailable)
      ..remove(deltaMessageId);
    emit(
      state.copyWith(
        emailRawHeadersLoading: loading,
        emailRawHeadersUnavailable: unavailable,
      ),
    );
    final emailService = _emailService;
    if (emailService == null) {
      final updatedLoading = Set<int>.from(state.emailRawHeadersLoading)
        ..remove(deltaMessageId);
      final unavailable = Set<int>.from(state.emailRawHeadersUnavailable)
        ..add(deltaMessageId);
      emit(
        state.copyWith(
          emailRawHeadersLoading: updatedLoading,
          emailRawHeadersUnavailable: unavailable,
        ),
      );
      return;
    }
    String? headers;
    try {
      headers = await emailService.getMessageRawHeadersForMessage(message);
    } catch (_) {
      headers = null;
    }
    final updatedLoading = Set<int>.from(state.emailRawHeadersLoading)
      ..remove(deltaMessageId);
    if (headers == null || headers.trim().isEmpty) {
      final unavailable = Set<int>.from(state.emailRawHeadersUnavailable)
        ..add(deltaMessageId);
      emit(
        state.copyWith(
          emailRawHeadersLoading: updatedLoading,
          emailRawHeadersUnavailable: unavailable,
        ),
      );
      return;
    }
    final updatedHeaders = Map<int, String>.from(state.emailRawHeadersByDeltaId)
      ..[deltaMessageId] = headers;
    emit(
      state.copyWith(
        emailRawHeadersLoading: updatedLoading,
        emailRawHeadersByDeltaId: updatedHeaders,
      ),
    );
  }

  void _onChatEmailOriginalContentRequested(
    _ChatEmailOriginalContentRequested event,
    Emitter<ChatState> _,
  ) {
    final emailService = _emailService;
    if (emailService == null) {
      return;
    }
    final requestedDeltaIds = <int>{};
    for (final message in event.messages) {
      final deltaMessageId = message.deltaMsgId;
      if (deltaMessageId == null || deltaMessageId <= _deltaMessageIdUnset) {
        continue;
      }
      if (!_isEmailDeltaMessageRelevant(
        deltaMessageId,
        offWindowMessage: event.allowOffWindow ? message : null,
      )) {
        continue;
      }
      if (state.emailFullHtmlByDeltaId.containsKey(deltaMessageId) ||
          state.emailFullHtmlLoading.contains(deltaMessageId) ||
          state.emailFullHtmlUnavailable.contains(deltaMessageId) ||
          !requestedDeltaIds.add(deltaMessageId)) {
        continue;
      }
      unawaited(emailService.requestEmailOriginalContentPreparation(message));
    }
  }

  Future<void> _onChatEmailQuotedTextRequested(
    ChatEmailQuotedTextRequested event,
    Emitter<ChatState> emit,
  ) async {
    await _hydrateEmailQuotedTextBatch(
      [event.message],
      allowOffWindow: event.allowOffWindow,
      emit: emit,
    );
  }

  Future<void> _onChatEmailQuotedTextBatchRequested(
    _ChatEmailQuotedTextBatchRequested event,
    Emitter<ChatState> emit,
  ) async {
    await _hydrateEmailQuotedTextBatch(
      event.messages,
      allowOffWindow: event.allowOffWindow,
      emit: emit,
    );
  }

  Future<void> _hydrateEmailQuotedTextBatch(
    Iterable<Message> messages, {
    required bool allowOffWindow,
    required Emitter<ChatState> emit,
  }) async {
    final emailService = _emailService;
    final entries =
        <({Message message, int deltaMessageId, Stopwatch stopwatch})>[];
    final entryDeltaIds = <int>{};
    for (final message in messages) {
      final stopwatch = Stopwatch()..start();
      final deltaMessageId = message.deltaMsgId;
      if (deltaMessageId == null || deltaMessageId <= _deltaMessageIdUnset) {
        _traceEmailQuotedTextEnd(
          deltaMessageId: deltaMessageId,
          result: 'invalidDeltaMessageId',
          allowOffWindow: allowOffWindow,
          stopwatch: stopwatch,
        );
        continue;
      }
      if (!_isEmailDeltaMessageRelevant(
        deltaMessageId,
        offWindowMessage: allowOffWindow ? message : null,
      )) {
        _traceEmailQuotedTextEnd(
          deltaMessageId: deltaMessageId,
          result: 'notRelevant',
          allowOffWindow: allowOffWindow,
          stopwatch: stopwatch,
        );
        continue;
      }
      if (state.emailQuotedTextByDeltaId.containsKey(deltaMessageId)) {
        _traceEmailQuotedTextEnd(
          deltaMessageId: deltaMessageId,
          result: 'cached',
          allowOffWindow: allowOffWindow,
          stopwatch: stopwatch,
        );
        continue;
      }
      if (state.emailQuotedTextLoading.contains(deltaMessageId) ||
          !entryDeltaIds.add(deltaMessageId)) {
        _traceEmailQuotedTextEnd(
          deltaMessageId: deltaMessageId,
          result: 'alreadyLoading',
          allowOffWindow: allowOffWindow,
          stopwatch: stopwatch,
        );
        continue;
      }
      entries.add((
        message: message,
        deltaMessageId: deltaMessageId,
        stopwatch: stopwatch,
      ));
    }
    if (entries.isEmpty) {
      return;
    }
    final loading = Set<int>.from(state.emailQuotedTextLoading);
    final unavailable = Set<int>.from(state.emailQuotedTextUnavailable);
    for (final entry in entries) {
      loading.add(entry.deltaMessageId);
      unavailable.remove(entry.deltaMessageId);
    }
    emit(
      state.copyWith(
        emailQuotedTextLoading: loading,
        emailQuotedTextUnavailable: unavailable,
      ),
    );
    final acceptedDeltaIds = {
      for (final entry in entries) entry.deltaMessageId,
    };
    final pendingCleanupDeltaIds = Set<int>.from(acceptedDeltaIds);
    try {
      var nextEntryIndex = 0;
      var nextToken = 0;
      final active =
          <
            int,
            Future<({int token, _EmailQuotedTextHydrationResult result})>
          >{};

      void startNextEntry() {
        final entry = entries[nextEntryIndex];
        final token = nextToken;
        nextEntryIndex += 1;
        nextToken += 1;
        active[token] = _loadEmailQuotedText(
          message: entry.message,
          deltaMessageId: entry.deltaMessageId,
          stopwatch: entry.stopwatch,
          allowOffWindow: allowOffWindow,
          emailService: emailService,
        ).then((result) => (token: token, result: result));
      }

      void fillActiveQueue() {
        while (nextEntryIndex < entries.length &&
            active.length < _emailHydrationResultChunkSize) {
          startNextEntry();
        }
      }

      fillActiveQueue();
      while (active.isNotEmpty) {
        final completed = await Future.any(active.values);
        active.remove(completed.token);
        final result = completed.result;
        _emitEmailQuotedTextHydrationResults([result], emit);
        _traceEmailQuotedTextEnd(
          deltaMessageId: result.deltaMessageId,
          result: result.result,
          allowOffWindow: allowOffWindow,
          stopwatch: result.stopwatch,
        );
        pendingCleanupDeltaIds.remove(result.deltaMessageId);
        fillActiveQueue();
      }
    } finally {
      _queuedEmailQuotedTextDeltaIds.removeAll(acceptedDeltaIds);
      if (!emit.isDone && pendingCleanupDeltaIds.isNotEmpty) {
        final updatedLoading = Set<int>.from(state.emailQuotedTextLoading)
          ..removeAll(pendingCleanupDeltaIds);
        if (updatedLoading.length != state.emailQuotedTextLoading.length) {
          emit(state.copyWith(emailQuotedTextLoading: updatedLoading));
        }
      }
    }
  }

  void _emitEmailQuotedTextHydrationResults(
    List<_EmailQuotedTextHydrationResult> results,
    Emitter<ChatState> emit,
  ) {
    if (emit.isDone) {
      return;
    }
    final updatedLoading = Set<int>.from(state.emailQuotedTextLoading);
    final updatedUnavailable = Set<int>.from(state.emailQuotedTextUnavailable);
    final updatedQuotedText = Map<int, String>.from(
      state.emailQuotedTextByDeltaId,
    );
    for (final result in results) {
      updatedLoading.remove(result.deltaMessageId);
      final quotedText = result.quotedText;
      if (quotedText != null) {
        updatedQuotedText[result.deltaMessageId] = quotedText;
        updatedUnavailable.remove(result.deltaMessageId);
      } else if (result.unavailable) {
        updatedUnavailable.add(result.deltaMessageId);
      }
    }
    emit(
      state.copyWith(
        emailQuotedTextLoading: updatedLoading,
        emailQuotedTextUnavailable: updatedUnavailable,
        emailQuotedTextByDeltaId: updatedQuotedText,
      ),
    );
  }

  Future<_EmailQuotedTextHydrationResult> _loadEmailQuotedText({
    required Message message,
    required int deltaMessageId,
    required Stopwatch stopwatch,
    required bool allowOffWindow,
    required EmailService? emailService,
  }) async {
    if (emailService == null) {
      return _EmailQuotedTextHydrationResult(
        message: message,
        deltaMessageId: deltaMessageId,
        stopwatch: stopwatch,
        result: 'noEmailService',
        unavailable: true,
      );
    }
    String? quotedText;
    try {
      quotedText = (await emailService.getQuotedMessage(message))?.text?.trim();
    } on Exception {
      quotedText = null;
    }
    final sanitizedQuotedText = ChatSubjectCodec.previewBodyText(
      quotedText,
    ).trim();
    if (!_isEmailDeltaMessageRelevant(
      deltaMessageId,
      offWindowMessage: allowOffWindow ? message : null,
    )) {
      return _EmailQuotedTextHydrationResult(
        message: message,
        deltaMessageId: deltaMessageId,
        stopwatch: stopwatch,
        result: 'notRelevantAfterLoad',
      );
    }
    if (sanitizedQuotedText.isEmpty) {
      return _EmailQuotedTextHydrationResult(
        message: message,
        deltaMessageId: deltaMessageId,
        stopwatch: stopwatch,
        result: 'unavailable',
        unavailable: true,
      );
    }
    return _EmailQuotedTextHydrationResult(
      message: message,
      deltaMessageId: deltaMessageId,
      stopwatch: stopwatch,
      result: 'stored',
      quotedText: sanitizedQuotedText,
    );
  }

  void _traceEmailQuotedTextEnd({
    required int? deltaMessageId,
    required String result,
    required bool allowOffWindow,
    required Stopwatch stopwatch,
  }) {
    if (deltaMessageId != null) {
      _queuedEmailQuotedTextDeltaIds.remove(deltaMessageId);
    }
    final elapsedMs = stopwatch.elapsedMilliseconds;
    if (elapsedMs < _emailContentProfileTraceSlowThreshold.inMilliseconds &&
        (result == 'alreadyLoading' ||
            result == 'cached' ||
            result == 'notRelevant' ||
            result == 'notRelevantAfterLoad' ||
            result == 'stored')) {
      return;
    }
    SafeLogging.profileTrace(
      'chat.emailQuotedText',
      'end',
      fields: <String, Object?>{
        'deltaMessageId': deltaMessageId,
        'result': result,
        'allowOffWindow': allowOffWindow,
        'cached': deltaMessageId == null
            ? false
            : state.emailQuotedTextByDeltaId.containsKey(deltaMessageId),
        'loading': deltaMessageId == null
            ? false
            : state.emailQuotedTextLoading.contains(deltaMessageId),
        'unavailable': deltaMessageId == null
            ? false
            : state.emailQuotedTextUnavailable.contains(deltaMessageId),
        'elapsedMs': elapsedMs,
      },
    );
  }

  Message? _emailOriginalContentRequestMessage(Message? message) {
    final deltaMessageId = message?.deltaMsgId;
    if (deltaMessageId == null || deltaMessageId <= _deltaMessageIdUnset) {
      return null;
    }
    if (state.emailFullHtmlByDeltaId.containsKey(deltaMessageId)) {
      return null;
    }
    if (state.emailFullHtmlLoading.contains(deltaMessageId)) {
      return null;
    }
    if (state.emailFullHtmlUnavailable.contains(deltaMessageId)) {
      return null;
    }
    return message;
  }

  bool _requestEmailOriginalContent(
    Message? message, {
    bool allowOffWindow = false,
  }) {
    final requestMessage = _emailOriginalContentRequestMessage(message);
    if (requestMessage == null) {
      return false;
    }
    add(
      _ChatEmailOriginalContentRequested([
        requestMessage,
      ], allowOffWindow: allowOffWindow),
    );
    return true;
  }

  bool _isEmailDeltaMessageRelevant(
    int deltaMessageId, {
    Message? offWindowMessage,
  }) {
    for (final message in state.items) {
      if (message.deltaMsgId == deltaMessageId) {
        return true;
      }
    }
    if (state.focused?.deltaMsgId == deltaMessageId) {
      return true;
    }
    for (final message in state.pinnedMessages) {
      if (message.message?.deltaMsgId == deltaMessageId) {
        return true;
      }
    }
    final renderedMessage = offWindowMessage;
    if (renderedMessage != null &&
        renderedMessage.deltaMsgId == deltaMessageId &&
        _messageBelongsToCurrentChat(renderedMessage)) {
      return true;
    }
    return false;
  }

  Message? _queueEmailQuotedText(Message? message) {
    if (_emailService == null) {
      return null;
    }
    final deltaMessageId = message?.deltaMsgId;
    if (deltaMessageId == null || deltaMessageId <= _deltaMessageIdUnset) {
      return null;
    }
    final htmlBody = message?.htmlBody?.trim();
    if (htmlBody != null && htmlBody.isNotEmpty) {
      return null;
    }
    if (state.emailQuotedTextByDeltaId.containsKey(deltaMessageId)) {
      return null;
    }
    if (state.emailQuotedTextLoading.contains(deltaMessageId)) {
      return null;
    }
    if (_queuedEmailQuotedTextDeltaIds.contains(deltaMessageId)) {
      return null;
    }
    if (state.emailQuotedTextUnavailable.contains(deltaMessageId)) {
      return null;
    }
    _queuedEmailQuotedTextDeltaIds.add(deltaMessageId);
    return message;
  }

  bool _maybeRequestEmailQuotedText(
    Message? message, {
    bool allowOffWindow = false,
  }) {
    final queued = _queueEmailQuotedText(message);
    if (queued == null) {
      return false;
    }
    add(
      _ChatEmailQuotedTextBatchRequested([
        queued,
      ], allowOffWindow: allowOffWindow),
    );
    return true;
  }

  int _maybeRequestVisibleEmailQuotedText(
    List<Message> messages, {
    bool allowOffWindow = false,
  }) {
    final queuedMessages = <Message>[];
    for (final message in messages) {
      final queued = _queueEmailQuotedText(message);
      if (queued != null) {
        queuedMessages.add(queued);
      }
    }
    if (queuedMessages.isNotEmpty) {
      add(
        _ChatEmailQuotedTextBatchRequested(
          queuedMessages,
          allowOffWindow: allowOffWindow,
        ),
      );
      SafeLogging.profileTrace(
        'chat.emailQuotedTextQueue',
        'end',
        fields: <String, Object?>{
          'chatHash': state.chat == null
              ? null
              : SafeLogging.profileFingerprint(state.chat!.chatId.trim()),
          'messageCount': messages.length,
          'queued': queuedMessages.length,
          'allowOffWindow': allowOffWindow,
        },
      );
    }
    return queuedMessages.length;
  }

  Future<void> _onChatTypingStarted(
    ChatTypingStarted event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    if (chat == null) return;
    if (!_xmppAllowedForChat(chat) || chat.isMessageRequest) {
      return;
    }
    if (_typingTimer case final timer?) {
      if (timer.isActive) {
        timer.reset();
      }
      return;
    } else {
      _typingTimer = RestartableTimer(
        const Duration(seconds: 3),
        () => add(const _ChatTypingStopped()),
      );
    }
    await _chatsService.sendTyping(chatId: chat.chatId, typing: true);
    emit(state.copyWith(typing: true));
  }

  Future<void> _onChatTypingStopped(
    _ChatTypingStopped event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    if (chat == null) return;
    await _stopTyping(chat: chat);
    emit(state.copyWith(typing: false));
  }

  void _onTypingParticipantsUpdated(
    _TypingParticipantsUpdated event,
    Emitter<ChatState> emit,
  ) {
    if (_isEmailChat) {
      return;
    }
    emit(state.copyWith(typingParticipants: event.participants));
  }

  void _completeChatMessageSent(
    ChatMessageSent event, {
    required ChatSendOutcome outcome,
  }) {
    final accepted = event.accepted;
    if (accepted != null && !accepted.isCompleted) accepted.complete(null);
    final completer = event.completer;
    if (completer == null || completer.isCompleted) {
      return;
    }
    completer.complete(outcome);
  }

  Future<void> _deleteReleasedComposerStagedAttachments({
    required Iterable<PendingAttachment> submitted,
    required Iterable<PendingAttachment> retained,
  }) async {
    final retainedStagedPaths = retained
        .map((pending) => pending.stagedAttachment?.path)
        .whereType<String>()
        .toSet();
    for (final pending in submitted) {
      final staged = pending.stagedAttachment;
      if (staged == null || retainedStagedPaths.contains(staged.path)) {
        continue;
      }
      try {
        await deleteComposerStagedAttachment(staged);
      } on Exception catch (error, stackTrace) {
        _log.safeWarning(
          'Failed to delete released composer attachment staging file',
          error,
          stackTrace,
        );
      }
    }
  }

  Future<void> _onChatMessageSent(
    ChatMessageSent event,
    Emitter<ChatState> emit,
  ) async {
    if (state.composerSendStatus.isLoading) {
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
      return;
    }
    emit(state.copyWith(composerSendStatus: RequestStatus.loading));
    try {
      await _messageService.runDraftSend(
        draftId: event.draftId,
        operation: (operation) => _sendChatMessage(event, emit, operation),
      );
    } on DraftMutationException catch (error) {
      if (error != DraftMutationException.sendInProgress) rethrow;
      emit(state.copyWith(composerError: ChatMessageKey.draftSendInProgress));
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.draftSendInProgress,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
    } on XmppAbortedException {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
    } on XmppException {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
    } on EmailProvisioningException {
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerEmailUnavailable,
        ),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerEmailUnavailable,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
    } on EmailServiceException {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
    } finally {
      emit(state.copyWith(composerSendStatus: RequestStatus.none));
    }
  }

  Future<void> _sendChatMessage(
    ChatMessageSent event,
    Emitter<ChatState> emit,
    DraftMutationOperation sendOperation,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
      return;
    }
    final selectedChat = state.chat;
    if (selectedChat == null || selectedChat.chatId != event.chatId.trim()) {
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
      return;
    }
    unawaited(
      fireAndForget(
        () => _stopTyping(chat: selectedChat),
        operationName: 'send paused chat state before message',
        loggerName: 'ChatBloc',
      ),
    );
    emit(state.copyWith(typing: false));
    final chat = selectedChat;
    if (chat.isAxiImServerAnnouncementThread) {
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: List<PendingAttachment>.from(
            event.pendingAttachments,
          ),
        ),
      );
      return;
    }
    final subject = event.subject;
    final quotedDraft = event.quotedDraft;
    final attachments = List<PendingAttachment>.from(event.pendingAttachments);
    if (event.recipients.isEmpty) {
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerSelectRecipient,
        ),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSelectRecipient,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    final trimmedText = event.text.trim();
    final queuedAttachments = attachments
        .where(
          (attachment) =>
              attachment.status == PendingAttachmentStatus.queued &&
              !attachment.isPreparing,
        )
        .toList(growable: false);
    final hasQueuedAttachments = queuedAttachments.isNotEmpty;
    final hasSubject = subject?.trim().isNotEmpty == true;
    final hasBody = trimmedText.isNotEmpty;
    final emailBody = hasBody ? trimmedText : (hasSubject ? '' : null);
    final emailBodyTrimmed = emailBody?.trim();
    final syntheticEmailReply = _emailService?.syntheticEmailReplyEnvelope(
      body: trimmedText,
      subject: subject,
      quotedDraft: quotedDraft,
    );
    if (trimmedText.isEmpty &&
        !hasQueuedAttachments &&
        !hasSubject &&
        quotedDraft == null) {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerEmptyMessage),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerEmptyMessage,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    final forceEmail = state.forceEmailForSend(
      chat,
      recipients: event.recipients,
    );
    final split = await _prepareChatRecipientsForSend(
      chat: chat,
      recipients: event.recipients,
    );
    final draftRecipients = event.recipients.draftRecipientSelections();
    final isLocalOnlyChat = chat.isAxichatWelcomeThread;
    final emailRecipients = split.emailRecipients;
    final xmppRecipients = split.xmppRecipients;
    final attachmentsViaEmail =
        hasQueuedAttachments && emailRecipients.isNotEmpty;
    final attachmentsViaXmpp =
        hasQueuedAttachments && xmppRecipients.isNotEmpty;
    final requiresEmail = emailRecipients.isNotEmpty;
    final requiresXmpp = xmppRecipients.isNotEmpty;
    final xmppBody = trimmedText;
    final hasXmppBody = xmppBody.isNotEmpty || hasSubject;
    final hasXmppQuote = quotedDraft != null && xmppRecipients.isNotEmpty;
    final shouldAttemptXmppFanOut =
        !attachmentsViaXmpp &&
        xmppRecipients.isNotEmpty &&
        (hasXmppBody || hasXmppQuote);
    final shouldAttemptXmppDirect =
        !attachmentsViaXmpp &&
        !requiresEmail &&
        xmppRecipients.isEmpty &&
        hasXmppBody;
    final hasQueuedEmailAttachments = queuedAttachments.isNotEmpty;
    final shouldBundleEmailAttachments =
        attachmentsViaEmail && queuedAttachments.length > 1;
    final shouldSendEmailText = emailBody != null && !attachmentsViaEmail;
    final emailSendUnitCount =
        (shouldSendEmailText ? 1 : 0) +
        (attachmentsViaEmail && hasQueuedEmailAttachments
            ? (shouldBundleEmailAttachments ? 1 : queuedAttachments.length)
            : 0);
    final service = _emailService;
    if (requiresEmail && service == null) {
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerEmailUnavailable,
        ),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerEmailUnavailable,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    final invalidEmailRecipients = requiresEmail
        ? emailRecipients.where((recipient) {
            return !_recipientSupportsEmailSend(
              recipient: recipient,
              forceEmail: forceEmail,
            );
          })
        : const <ComposerRecipient>[];
    if (requiresEmail && emailRecipients.isEmpty) {
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerSelectRecipient,
        ),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSelectRecipient,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    if (requiresEmail && invalidEmailRecipients.isNotEmpty) {
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerEmailRecipientUnavailable,
        ),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerEmailRecipientUnavailable,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    ChatMessageKey? contentFailure;
    if (requiresEmail &&
        !isEmailSubjectWithinLimit(
          stripSyntheticForwardSubjectMarker(
            syntheticEmailReply?.subject ?? subject,
          ),
        )) {
      contentFailure = ChatMessageKey.messageEmailSubjectTooLong;
    }
    for (final recipient in xmppRecipients) {
      final intent = recipient.intent;
      if (intent is! XmppRecipientIntent) continue;
      final targetText = _xmppRecipientText(
        body: xmppBody,
        quotedDraft: quotedDraft,
        chatId: intent.chatId,
      );
      final quotedBody = quotedDraft?.chatId == intent.chatId
          ? quotedDraft?.readableText
          : null;
      if (!isXmppMessageContentWithinLimits(
        subject: subject,
        text: targetText,
        quotedBody: quotedBody,
      )) {
        contentFailure = ChatMessageKey.messageXmppContentTooLong;
        break;
      }
      for (var index = 0; index < queuedAttachments.length; index += 1) {
        final attachment = queuedAttachments[index].attachment;
        final appliesCaption = index == 0 && xmppBody.isNotEmpty;
        final content = _xmppAttachmentContent(
          attachment: appliesCaption
              ? attachment.copyWith(caption: xmppBody)
              : attachment,
          chatId: intent.chatId,
          quotedDraft: index == 0 ? quotedDraft : null,
          htmlCaption: null,
        );
        if (!isXmppMessageContentWithinLimits(
          subject: subject,
          text: content.attachment.caption?.trim() ?? '',
          htmlBody: content.htmlCaption,
          quotedBody: index == 0 ? quotedBody : null,
        )) {
          contentFailure = ChatMessageKey.messageXmppContentTooLong;
          break;
        }
      }
    }
    if (shouldAttemptXmppDirect &&
        !isXmppMessageContentWithinLimits(
          subject: subject,
          text: xmppBody,
          quotedBody: quotedDraft?.chatId == chat.chatId
              ? quotedDraft?.readableText
              : null,
        )) {
      contentFailure = ChatMessageKey.messageXmppContentTooLong;
    }
    if (contentFailure != null) {
      emit(state.copyWith(composerError: contentFailure));
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: contentFailure,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    late final DraftSendCheckpoint? preparedCheckpoint;
    final existingDraftId = event.draftId;
    final draftCausalToken = event.draftCausalToken;
    if (existingDraftId != null) {
      if (draftCausalToken == null) {
        emit(
          state.copyWith(
            composerError: ChatMessageKey.draftConflictSendBlocked,
          ),
        );
        _completeChatMessageSent(
          event,
          outcome: ChatSendOutcome.blocked(
            message: ChatMessageKey.draftConflictSendBlocked,
            pendingAttachments: attachments,
          ),
        );
        return;
      }
    } else if (draftCausalToken != null) {
      throw StateError('A draft causal token requires a draft id.');
    }
    final quoteTarget = quotedDraft == null
        ? null
        : await draftQuoteTargetForMessage(quotedDraft);
    if (quotedDraft != null && quoteTarget == null) {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    try {
      preparedCheckpoint = await _messageService.prepareDraftForSend(
        sendOperation: sendOperation,
        id: existingDraftId,
        baseCausalToken: draftCausalToken,
        recipients: draftRecipients,
        body: trimmedText,
        subject: subject,
        quotingStanzaId: quoteTarget?.stanzaId,
        quotingOriginId: quoteTarget?.originId,
        quotingMucStanzaId: quoteTarget?.mucStanzaId,
        quotingEmailMessageId: quoteTarget?.emailMessageId,
        quotingEmailAccountJid: quoteTarget?.emailAccountJid,
        quoteSnapshot: quoteTarget?.snapshot,
        attachments: queuedAttachments
            .map((pending) => pending.attachment)
            .toList(growable: false),
      );
    } on DraftMutationException {
      emit(
        state.copyWith(composerError: ChatMessageKey.draftConflictSendBlocked),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.draftConflictSendBlocked,
          pendingAttachments: attachments,
        ),
      );
      return;
    } on ComposerAttachmentStagingException {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: attachments,
        ),
      );
      return;
    } on FileSystemException {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: attachments,
        ),
      );
      return;
    } on XmppException {
      emit(
        state.copyWith(composerError: ChatMessageKey.chatComposerSendFailed),
      );
      _completeChatMessageSent(
        event,
        outcome: ChatSendOutcome.blocked(
          message: ChatMessageKey.chatComposerSendFailed,
          pendingAttachments: attachments,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        composerError: null,
        composerSendStatus: RequestStatus.loading,
      ),
    );
    final preparedDraft = preparedCheckpoint?.draft;
    var emailSendSucceeded = false;
    var xmppSendSucceeded = false;
    var emailBundleFailed = false;
    int? preparedXmppPartCount;
    var storedXmppAttachmentPart = false;
    final sendProgress = ComposerSendProgress(
      event.recipients.map((recipient) => recipient.recipientKey),
    );
    var retainedAttachments = List<PendingAttachment>.from(attachments);
    try {
      if (preparedDraft != null &&
          preparedDraft.attachmentMetadata.values.length !=
              queuedAttachments.length) {
        throw XmppMessageException();
      }
      if (chat.type == ChatType.groupChat) {
        await _ensureMucMembership(chat);
      }
      if (requiresEmail) {
        final EmailService emailService = service!;
        final sendSession = await emailService.beginComposerSend(
          ExistingSendConversation(chat.chatId),
        );
        var emailTextSent = false;
        var emailAttachmentsSent = !attachmentsViaEmail;
        Attachment? bundledEmailAttachment;
        if (shouldBundleEmailAttachments) {
          _markPendingAttachmentsPreparingInList(
            attachments,
            queuedAttachments,
            preparing: true,
          );
          try {
            bundledEmailAttachment = await _bundlePendingAttachments(
              attachments: queuedAttachments,
              caption: emailBodyTrimmed?.isNotEmpty == true ? emailBody : null,
            );
          } on EmailAttachmentBundleException catch (error, stackTrace) {
            emailBundleFailed = true;
            _log.warning(
              'Failed to bundle email attachments',
              error,
              stackTrace,
            );
            emit(
              state.copyWith(
                composerError:
                    ChatMessageKey.chatComposerAttachmentBundleFailed,
              ),
            );
            return;
          } finally {
            _markPendingAttachmentsPreparingInList(
              attachments,
              queuedAttachments,
              preparing: false,
            );
          }
        }
        if (shouldSendEmailText) {
          final shouldFanOut = _shouldFanOut(emailRecipients, chat);
          final effectiveEmailSubject = shouldFanOut
              ? (syntheticEmailReply?.subject ?? subject)
              : subject;
          final effectiveEmailBody = shouldFanOut
              ? (syntheticEmailReply?.body ?? emailBody)
              : emailBody;
          final effectiveEmailHtmlBody = shouldFanOut
              ? syntheticEmailReply?.htmlBody
              : null;
          if (shouldFanOut) {
            final unitRecipients = _emailRecipientsForNextSendUnit(
              recipients: emailRecipients,
              progress: sendProgress,
            );
            if (unitRecipients.isEmpty) {
              return;
            }
            final result = await _sendFanOut(
              sendSession: sendSession,
              recipients: unitRecipients,
              text: effectiveEmailBody,
              htmlBody: effectiveEmailHtmlBody,
              subject: effectiveEmailSubject,
              quotedMessage: quotedDraft,
              chat: chat,
              emit: emit,
            );
            _applyEmailSendUnitResult(
              progress: sendProgress,
              recipients: unitRecipients,
              result: result,
            );
            if (!result.succeeded) {
              return;
            }
          } else {
            final submission = quotedDraft != null
                ? await emailService.sendReply(
                    sendSession: sendSession,
                    chatId: chat.chatId,
                    body: trimmedText,
                    quotedMessage: quotedDraft,
                    subject: subject,
                  )
                : await emailService.sendMessage(
                    sendSession: sendSession,
                    chatId: chat.chatId,
                    body: emailBody,
                    subject: subject,
                  );
            if (submission is EmailSubmissionUnknown) {
              for (final recipient in emailRecipients) {
                sendProgress.markUnknown(recipient.recipientKey);
              }
            }
            if (!_acceptEmailSubmission(submission, emit)) return;
            _messageService.notifyDemoOutboundTextMessage(
              chatId: chat.chatId,
              body: trimmedText,
            );
            if (kEnableDemoChats && trimmedText.isNotEmpty) {
              await _messageService.updateDemoChatActivity(chatId: chat.chatId);
            }
          }
          emailTextSent = true;
        }
        if (attachmentsViaEmail) {
          final captionForAttachments = emailBodyTrimmed?.isNotEmpty == true
              ? emailBody
              : null;
          var queuedAttachmentsSent = !hasQueuedEmailAttachments;
          if (hasQueuedEmailAttachments) {
            final attachmentsSent = shouldBundleEmailAttachments
                ? await _sendBundledEmailAttachments(
                    sendSession: sendSession,
                    attachments: queuedAttachments,
                    pendingAttachments: attachments,
                    bundledAttachment: bundledEmailAttachment!,
                    chat: chat,
                    service: emailService,
                    recipients: emailRecipients,
                    emit: emit,
                    subject: subject,
                    quotedDraft: quotedDraft,
                    retainOnSuccess: attachmentsViaXmpp,
                    captionForBundle: captionForAttachments,
                    progress: sendProgress,
                  )
                : await _sendQueuedAttachments(
                    sendSession: sendSession,
                    attachments: queuedAttachments,
                    pendingAttachments: attachments,
                    chat: chat,
                    service: emailService,
                    recipients: emailRecipients,
                    emit: emit,
                    subject: subject,
                    quotedDraft: quotedDraft,
                    retainOnSuccess: attachmentsViaXmpp,
                    captionForFirstAttachment: captionForAttachments,
                    progress: sendProgress,
                  );
            if (!attachmentsSent) {
              return;
            }
            queuedAttachmentsSent = true;
          }
          emailAttachmentsSent = queuedAttachmentsSent;
          if (emailAttachmentsSent && hasQueuedEmailAttachments) {
            _messageService.notifyDemoOutboundAttachmentMessage(
              chatId: chat.chatId,
            );
            if (kEnableDemoChats) {
              await _messageService.updateDemoChatActivity(chatId: chat.chatId);
            }
          }
        }
        emailSendSucceeded =
            (!shouldSendEmailText || emailTextSent) && emailAttachmentsSent;
      }
      var xmppAttachmentsSent = !attachmentsViaXmpp;
      var xmppBodySent = !(shouldAttemptXmppFanOut || shouldAttemptXmppDirect);
      if (attachmentsViaXmpp) {
        final result = await _sendXmppAttachments(
          attachments: queuedAttachments,
          draft: preparedDraft,
          progress: sendProgress,
          pendingAttachments: attachments,
          chat: chat,
          recipients: xmppRecipients,
          emit: emit,
          subject: subject,
          quotedDraft: quotedDraft,
          saveFailureDraft: false,
          caption: xmppBody,
          onPrepared: (partCount) => preparedXmppPartCount = partCount,
          onLocalMessageStored: (_) => storedXmppAttachmentPart = true,
        );
        if (result.hasFailures) return;
        xmppAttachmentsSent = true;
        _messageService.notifyDemoOutboundAttachmentMessage(
          chatId: chat.chatId,
        );
      }
      if (shouldAttemptXmppFanOut) {
        final result = await _sendXmppFanOut(
          progress: sendProgress,
          recipients: xmppRecipients,
          body: xmppBody,
          subject: subject,
          quotedDraft: quotedDraft,
        );
        xmppBodySent = !result.hasFailures;
        if (result.hasFailures) {
          emit(
            state.copyWith(
              composerError: result.messageError == null
                  ? ChatMessageKey.chatComposerSendFailed
                  : _chatMessageKeyForMessageError(result.messageError!),
            ),
          );
        }
      } else if (shouldAttemptXmppDirect) {
        final sameChatQuote =
            quotedDraft != null && quotedDraft.chatId == chat.chatId
            ? quotedDraft
            : null;
        if (isLocalOnlyChat) {
          await _messageService.storeLocalMessage(
            chatId: chat.chatId,
            text: xmppBody,
            subject: subject,
            quotedMessage: sameChatQuote,
          );
        } else {
          await _messageService.sendMessage(
            chatId: chat.chatId,
            text: xmppBody,
            subject: subject,
            quotedMessage: sameChatQuote,
          );
        }
        xmppBodySent = true;
      }
      xmppSendSucceeded = xmppAttachmentsSent && xmppBodySent;
    } on DeltaChatException catch (error, stackTrace) {
      _log.safeWarning(_sendEmailMessageFailedLogMessage, error, stackTrace);
      if (requiresEmail) {
        final mappedError = DeltaErrorMapper.resolve(error.message);
        emit(
          state.copyWith(
            composerError: _chatMessageKeyForMessageError(mappedError),
          ),
        );
      }
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.safeWarning(_sendEmailMessageFailedLogMessage, error, stackTrace);
      if (requiresEmail) {
        emit(
          state.copyWith(
            composerError: ChatMessageKey.chatComposerEmailUnavailable,
          ),
        );
      }
    } on EmailServiceException catch (error, stackTrace) {
      _log.safeWarning(_sendEmailMessageFailedLogMessage, error, stackTrace);
      if (requiresEmail) {
        emit(
          state.copyWith(
            composerError: switch (error) {
              EmailServiceSubjectTooLongException() =>
                ChatMessageKey.messageEmailSubjectTooLong,
              EmailServiceExternalSendingUnavailableException() =>
                ChatMessageKey.externalSendingUnavailable,
              _ => ChatMessageKey.chatComposerSendFailed,
            },
          ),
        );
      }
    } on XmppMessageException catch (error, stackTrace) {
      _log.safeWarning(_sendMessageFailedLogMessage, error, stackTrace);
      if (error.wrapped case final MessageError messageError) {
        emit(
          state.copyWith(
            composerError: _chatMessageKeyForMessageError(messageError),
          ),
        );
      }
    } finally {
      final shouldClearComposer =
          (!requiresEmail || emailSendSucceeded) &&
          (!requiresXmpp || xmppSendSucceeded);
      if (shouldClearComposer && queuedAttachments.isNotEmpty) {
        _removePendingAttachmentsByIdsFromList(
          attachments,
          queuedAttachments.map((pending) => pending.id),
        );
      }
      if (requiresEmail) {
        if (emailSendSucceeded) {
          sendProgress.markCompletedAll(
            emailRecipients.map((recipient) => recipient.recipientKey),
          );
        } else if (!emailBundleFailed) {
          sendProgress.markMissingAs(
            emailRecipients.map((recipient) => recipient.recipientKey),
            SendRecipientOutcome.failed,
          );
        }
      }
      final resendMayDuplicate =
          !shouldClearComposer &&
          ((draftCausalToken?.mayHaveBeenSent == true &&
                  draftCausalToken != _draftRevisionWithoutSubmission) ||
              sendProgress.completedKeys.isNotEmpty ||
              sendProgress.outcomes.containsValue(
                SendRecipientOutcome.unknown,
              ) ||
              (requiresEmail && emailSendUnitCount > 1) ||
              ((preparedXmppPartCount ?? 0) > 1 && storedXmppAttachmentPart));
      _draftRevisionWithoutSubmission =
          (emailBundleFailed ||
                  (attachmentsViaXmpp &&
                      !requiresEmail &&
                      preparedXmppPartCount == null)) &&
              !resendMayDuplicate &&
              !shouldClearComposer
          ? preparedDraft?.causalToken
          : null;
      final outcomeMessage =
          state.composerError ?? ChatMessageKey.chatComposerSendFailed;
      final outcomePendingAttachments = shouldClearComposer
          ? attachments
          : retainedAttachments;
      var outcome = shouldClearComposer
          ? ChatSendOutcome.completed(
              pendingAttachments: outcomePendingAttachments,
            )
          : ChatSendOutcome.incomplete(
              recipients: event.recipients,
              pendingAttachments: outcomePendingAttachments,
              recipientOutcomes: sendProgress.outcomes,
              resendMayDuplicate: resendMayDuplicate,
              message: outcomeMessage,
              draftCheckpoint: preparedCheckpoint,
            );
      if (shouldClearComposer) {
        if (event.accepted != null) {
          event.accepted!.complete(preparedDraft);
        }
        try {
          if (preparedDraft != null) {
            await _messageService.markDraftSent(
              preparedDraft,
              sendOperation: sendOperation,
            );
          }
        } on XmppException {
          outcome = outcome.withDraftCheckpoint(preparedCheckpoint);
        }
      }
      await _deleteReleasedComposerStagedAttachments(
        submitted: event.pendingAttachments,
        retained: outcome.pendingAttachments,
      );
      if (state.composerSendStatus.isLoading) {
        emit(
          state.copyWith(
            composerSendStatus: RequestStatus.none,
            composerError: shouldClearComposer ? null : outcomeMessage,
          ),
        );
      }
      _completeChatMessageSent(event, outcome: outcome);
    }
  }

  Future<void> _onChatMuted(ChatMuted event, Emitter<ChatState> emit) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    await _chatsService.toggleChatMuted(jid: chatId, muted: event.muted);
  }

  Future<bool> _runChatSettingMutation({
    required Emitter<ChatState> emit,
    required ChatSettingId settingId,
    required Object? attempted,
    required Future<bool> Function() mutation,
  }) async {
    if (_chatSettingActionsDetached.isCompleted ||
        !sessionMode.allowsRemoteActivity) {
      return false;
    }
    if (state.isChatSettingLoading(settingId)) return false;
    emit(state.markChatSettingLoading(settingId));
    try {
      final saved = await Future.any([
        mutation(),
        _chatSettingActionsDetached.future.then((_) => false),
      ]);
      if (!saved && !_chatSettingActionsDetached.isCompleted && !emit.isDone) {
        emit(state.markChatSettingFailed(settingId, attempted));
      }
      return saved;
    } on XmppUnknownException catch (error) {
      if (error.wrapped is! FileSystemException) rethrow;
      if (!_chatSettingActionsDetached.isCompleted && !emit.isDone) {
        emit(state.markChatSettingFailed(settingId, attempted));
      }
    } on FileSystemException {
      if (!_chatSettingActionsDetached.isCompleted && !emit.isDone) {
        emit(state.markChatSettingFailed(settingId, attempted));
      }
    } finally {
      if (!_chatSettingActionsDetached.isCompleted &&
          !emit.isDone &&
          state.isChatSettingLoading(settingId)) {
        emit(state.clearChatSettingLoading(settingId));
      }
    }
    return false;
  }

  Future<void> _onChatNotificationPreviewSettingChanged(
    ChatNotificationPreviewSettingChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chat = event.chat;
    await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.notificationPreview,
      attempted: event.setting?.name,
      mutation: () => _chatsService.setChatNotificationPreviewSetting(
        jid: chat.chatId,
        setting: event.setting,
      ),
    );
  }

  Future<void> _onChatNotificationBehaviorChanged(
    ChatNotificationBehaviorChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chat = event.chat;
    await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.notificationBehavior,
      attempted: event.behavior?.name,
      mutation: () => _chatsService.setChatNotificationBehavior(
        jid: chat.chatId,
        behavior: event.behavior,
      ),
    );
  }

  Future<void> _onChatEmailServiceUpdated(
    ChatEmailServiceUpdated event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final emailService = event.emailService;
    if (identical(_emailService, emailService)) {
      return;
    }
    final emailSub = _emailSyncSubscription;
    _emailSyncSubscription = null;
    await _detachAndCancelSubscription(emailSub);
    final externalAccountsSub = _externalEmailAccountsSubscription;
    _externalEmailAccountsSubscription = null;
    await _detachAndCancelSubscription(externalAccountsSub);
    final contentPreparationSub = _emailContentPreparationSubscription;
    _emailContentPreparationSubscription = null;
    await _detachAndCancelSubscription(contentPreparationSub);
    final originalContentSub = _emailOriginalContentSubscription;
    _emailOriginalContentSubscription = null;
    await _detachAndCancelSubscription(originalContentSub);
    if (emit.isDone) return;
    _clearPendingUnreadDividerEmailContentMessages();
    _clearVisibleEmailContentMessagesForCurrentChat();
    _emailService = emailService;
    _emailContentPreparationSnapshot =
        emailService?.contentPreparationSnapshot ??
        EmailContentPreparationSnapshot.empty;
    _emailOriginalContentSnapshot =
        emailService?.originalContentSnapshot ??
        EmailOriginalContentSnapshot.empty;
    final shouldResetEmailAvailability = emailService != null;
    emit(
      _withEmailContentPreparationProjection(
        state.copyWith(
          emailServiceAvailable: emailService != null,
          emailSelfJid: emailService?.selfSenderJid,
          externalEmailAccount: null,
          emailRawHeadersUnavailable: shouldResetEmailAvailability
              ? const <int>{}
              : state.emailRawHeadersUnavailable,
          emailFullHtmlUnavailable: shouldResetEmailAvailability
              ? const <int>{}
              : state.emailFullHtmlUnavailable,
          emailQuotedTextUnavailable: shouldResetEmailAvailability
              ? const <int>{}
              : state.emailQuotedTextUnavailable,
        ),
      ),
    );
    if (emailService != null) {
      _emailSyncSubscription = emailService.syncStateStream.listen(
        (syncState) => add(_EmailSyncStateChanged(syncState)),
      );
      _externalEmailAccountsSubscription = emailService.externalAccountsStream
          .listen((_) => add(const _ExternalEmailAccountsUpdated()));
      _emailContentPreparationSubscription = emailService
          .contentPreparationStream
          .listen(
            (snapshot) => add(_ChatEmailContentPreparationUpdated(snapshot)),
          );
      _emailOriginalContentSubscription = emailService.originalContentStream
          .listen(
            (snapshot) => add(_ChatEmailOriginalContentUpdated(snapshot)),
          );
      _applyEmailSyncState(emailService.syncState, emit);
      _requestEmailOriginalContent(state.focused);
      _maybeRequestEmailQuotedText(state.focused);
      _requestPresentationHydrationForMessages(
        state.pinnedMessages.map((item) => item.message).whereType<Message>(),
        hydrateEmailContent: true,
        allowOffWindowEmailContentHydration: true,
      );
    } else {
      _applyEmailSyncState(const EmailSyncState.ready(), emit);
    }
    final chat = state.chat;
    if (chat == null) {
      return;
    }
    await _syncEmailChatSendingAvailability(chat, emit);
    if (emit.isDone) return;
    await _subscribeToMessages(
      limit: _currentMessageLimit,
      filter: state.viewFilter,
    );
    await _subscribeToPinnedMessages(chat);
  }

  Future<void> _onChatAttachmentAutoDownloadToggled(
    ChatAttachmentAutoDownloadToggled event,
    Emitter<ChatState> emit,
  ) async {
    final chat = event.chat;
    final saved = await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.attachmentAutoDownload,
      attempted: event.value?.name,
      mutation: () => _chatsService.toggleChatAttachmentAutoDownload(
        jid: chat.chatId,
        value: event.value,
      ),
    );
    if (saved && event.value == AttachmentAutoDownload.allowed) {
      _queueAutoDownloadAttachments(
        messages: state.items,
        attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
      );
    }
  }

  Future<void> _onChatAttachmentAutoDownloadRequested(
    ChatAttachmentAutoDownloadRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity ||
        event.chatId.isEmpty ||
        event.chatId != state.chat?.chatId) {
      return;
    }
    final messageId = event.messageId.trim();
    if (messageId.isEmpty) return;
    final message = state.items
        .where(
          (message) =>
              message.chatId == event.chatId && message.stanzaID == messageId,
        )
        .firstOrNull;
    if (message == null) return;
    final key = _messageKey(message);
    final attachmentIds = state.attachmentMetadataIdsByMessageId[key];
    if (attachmentIds == null || attachmentIds.isEmpty) return;
    _queueAutoDownloadAttachments(
      messages: [message],
      attachmentsByMessageId: {key: attachmentIds},
      force: true,
    );
  }

  Future<void> _onChatResponsivityChanged(
    ChatResponsivityChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.readReceipts,
      attempted: event.responsive,
      mutation: () => _chatsService.toggleChatMarkerResponsive(
        jid: chatId,
        responsive: event.responsive,
      ),
    );
  }

  Future<void> _onChatTypingIndicatorsChanged(
    ChatTypingIndicatorsChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.typingIndicators,
      attempted: event.enabled,
      mutation: () => _chatsService.setChatTypingIndicators(
        jid: chatId,
        enabled: event.enabled,
      ),
    );
  }

  Future<bool> allowSenderImages(Message message) async {
    if (!sessionMode.allowsRemoteActivity ||
        state.chat?.canRememberEmailImagesFor(message) != true) {
      return false;
    }
    if (!await _chatsService.allowEmailImagesFromSender(message)) return false;
    if (!_isClosing && state.chat?.chatId == message.chatId) {
      _queueAutoDownloadAttachments(
        messages: state.items
            .where((item) => item.stanzaID != message.stanzaID)
            .toList(),
        attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
      );
    }
    return true;
  }

  Future<void> _onChatEmailRemoteImagesChanged(
    ChatEmailRemoteImagesChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    final saved = await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.emailImageAutoload,
      attempted: event.enabled,
      mutation: () => _chatsService.setChatEmailRemoteImages(
        jid: chatId,
        enabled: event.enabled,
      ),
    );
    if (saved && (event.enabled ?? _settingsSnapshot.autoLoadEmailImages)) {
      _queueAutoDownloadAttachments(
        messages: state.items,
        attachmentsByMessageId: state.attachmentMetadataIdsByMessageId,
      );
    }
  }

  Future<void> _onChatEmailReadReceiptsChanged(
    ChatEmailReadReceiptsChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.emailReadReceipts,
      attempted: event.enabled,
      mutation: () => _chatsService.setChatEmailReadReceipts(
        jid: chatId,
        enabled: event.enabled,
      ),
    );
  }

  Future<void> _onChatEmailComposerWatermarkChanged(
    ChatEmailComposerWatermarkChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    await _runChatSettingMutation(
      emit: emit,
      settingId: ChatSettingId.emailComposerWatermark,
      attempted: event.enabled,
      mutation: () => _chatsService.setChatEmailComposerWatermark(
        jid: chatId,
        enabled: event.enabled,
      ),
    );
  }

  Future<void> _onChatEncryptionChanged(
    ChatEncryptionChanged event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final chat = state.chat;
    if (chat == null ||
        event.chatId != chat.chatId ||
        event.protocol == chat.encryptionProtocol ||
        !state.canSelectEncryptionProtocol(event.protocol) ||
        state.chatEncryptionStatus.isLoading) {
      return;
    }
    emit(state.copyWith(chatEncryptionStatus: RequestStatus.loading));
    try {
      await _chatsService.setChatEncryption(
        jid: chat.chatId,
        protocol: event.protocol,
      );
    } finally {
      emit(state.copyWith(chatEncryptionStatus: RequestStatus.none));
    }
  }

  Future<void> _onChatRoomBookmarkRetried(
    ChatRoomBookmarkRetried event,
    Emitter<ChatState> emit,
  ) async {
    if (state.chat?.chatId != event.chatId ||
        state.roomBookmarkRetryStatus.isLoading) {
      return;
    }
    emit(state.copyWith(roomBookmarkRetryStatus: RequestStatus.loading));
    try {
      await _mucService.retryRoomBookmark(event.chatId);
      emit(state.copyWith(roomBookmarkRetryStatus: RequestStatus.none));
    } on XmppException {
      emit(state.copyWith(roomBookmarkRetryStatus: RequestStatus.failure));
    }
  }

  Future<void> _onChatEncryptionRepaired(
    ChatEncryptionRepaired event,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    final omemo = _omemoService;
    if (!sessionMode.allowsRemoteActivity || chat == null || omemo == null) {
      return;
    }
    emit(state.copyWith(encryptionRepairMessageId: event.messageId));
    try {
      await omemo.repairMessageEncryption(
        chatId: chat.chatId,
        messageId: event.messageId,
      );
      emit(
        _attachToast(
          state,
          const ChatToast(message: ChatMessageKey.verificationRepairRequested),
        ),
      );
    } on LegacyOmemoException catch (error) {
      emit(
        _attachToast(
          state,
          ChatToast(
            encryptionFailure: error.failure,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
    } finally {
      emit(state.copyWith(encryptionRepairMessageId: null));
    }
  }

  Future<void> _onChatLoadEarlier(
    ChatLoadEarlier event,
    Emitter<ChatState> emit,
  ) async {
    if (state.loadEarlierStatus.isLoading) {
      return;
    }
    emit(state.copyWith(loadEarlierStatus: RequestStatus.loading));
    final status = await _enqueueLoadEarlier(emit);
    if (emit.isDone || !state.loadEarlierStatus.isLoading) {
      return;
    }
    emit(state.copyWith(loadEarlierStatus: status));
  }

  Future<RequestStatus> _enqueueLoadEarlier(Emitter<ChatState> emit) async {
    try {
      final chat = state.chat;
      if (chat == null) {
        return RequestStatus.success;
      }
      final chatId = chat.chatId;
      final hadMoreLocalMessages = state.hasMoreLocalMessages;
      final nextLimit = _currentMessageLimit + _timelineBatchSizeForChat(chat);
      _currentMessageLimit = nextLimit;
      _messageSubscriptionGeneration += 1;
      final generation = _messageSubscriptionGeneration;
      final loadedLocalWindow = await _loadLocalMessagesForCurrentWindow(
        chat: chat,
        generation: generation,
        limit: nextLimit,
        awaitPageEnrichment: hadMoreLocalMessages,
        emit: emit,
      );
      if (!loadedLocalWindow) {
        return RequestStatus.success;
      }
      unawaited(
        fireAndForget(
          () => _subscribeToMessages(
            limit: nextLimit,
            filter: state.viewFilter,
            generationOverride: generation,
          ),
          operationName: 'rebind load earlier message stream',
          loggerName: 'ChatBloc',
        ),
      );
      if (state.chat?.chatId != chatId) {
        return RequestStatus.success;
      }
      if (hadMoreLocalMessages) {
        return RequestStatus.success;
      }
      final canPageXmpp = _canPageXmppHistory(chat);
      if (!canPageXmpp) {
        return RequestStatus.success;
      }
      if (!state.xmppHistoryPaginationState.canAttempt) {
        return RequestStatus.success;
      }
      emit(
        state.copyWith(
          xmppHistoryPaginationState: ChatHistoryPaginationSourceState.loading,
        ),
      );
      final mamResult = await _loadEarlierFromMam();
      if (state.chat?.chatId != chatId) {
        return RequestStatus.success;
      }
      emit(
        state.copyWith(
          xmppHistoryPaginationState: mamResult == null || mamResult.complete
              ? ChatHistoryPaginationSourceState.exhausted
              : _xmppPaginationStateFor(chat),
        ),
      );
      return RequestStatus.success;
    } on Exception catch (error, stackTrace) {
      _log.safeFine('Failed to load earlier', error, stackTrace);
      return RequestStatus.failure;
    }
  }

  Future<bool> _loadLocalMessagesForCurrentWindow({
    required Chat chat,
    required int generation,
    required int limit,
    required bool awaitPageEnrichment,
    required Emitter<ChatState> emit,
  }) async {
    final items = await _messageService.loadChatMessagesPage(
      chat.chatId,
      start: 0,
      end: _messageProbeLimit(limit),
      filter: state.viewFilter,
    );
    if (state.chat?.chatId != chat.chatId ||
        generation != _messageSubscriptionGeneration) {
      return false;
    }
    await _onChatMessagesUpdated(
      _ChatMessagesUpdated(
        items,
        generation,
        awaitPageEnrichment: awaitPageEnrichment,
      ),
      emit,
    );
    return true;
  }

  Future<void> _onChatAlertHidden(
    ChatAlertHidden event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    emit(state.copyWith(showAlert: false));
    if (event.forever) {
      await _chatsService.clearChatAlert(jid: chatId);
    }
  }

  Future<void> _onChatContactChanged(
    ChatContactChanged event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity ||
        state.chat?.chatId != event.chatId) {
      return;
    }
    final xmppService = _xmppService;
    if (xmppService == null) return;
    emit(state.copyWith(contactAddStatus: RequestStatus.loading));
    try {
      await xmppService.setChatContact(
        chatId: event.chatId,
        contact: event.contact,
      );
      emit(state.copyWith(contactAddStatus: RequestStatus.success));
    } on XmppException {
      emit(
        _attachToast(
          state.copyWith(contactAddStatus: RequestStatus.failure),
          ChatToast(
            messageText: event.failureMessage,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
    }
  }

  Future<void> _onChatContactBannerDismissed(
    ChatContactBannerDismissed event,
    Emitter<ChatState> emit,
  ) async {
    if (state.chat?.chatId != event.chatId) return;
    emit(state.copyWith(contactBannerVisible: false));
    try {
      await _chatsService.hideChatContactBanner(chatId: event.chatId);
    } on XmppException {
      emit(state.copyWith(contactBannerVisible: true));
    }
  }

  Future<void> _onChatRecipientEmailChatRequested(
    ChatRecipientEmailChatRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      final completion = event.completion;
      if (completion != null && !completion.isCompleted) {
        completion.complete(false);
      }
      return;
    }
    final emailService = _emailService;
    if (emailService == null) {
      emit(
        _attachToast(
          state,
          ChatToast(
            messageText: event.failureMessage,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
      event.completion?.complete(false);
      return;
    }
    try {
      final ensured = await emailService.ensureChatForEmailChat(
        event.recipient.chatId,
      );
      emit(
        state.copyWith(
          openChatJid: ensured.chatId,
          openChatRequestId: state.openChatRequestId + 1,
        ),
      );
      event.completion?.complete(true);
    } on EmailServiceException catch (error, stackTrace) {
      _log.safeWarning('Failed to create email chat', error, stackTrace);
      emit(
        _attachToast(
          state,
          ChatToast(
            messageText: event.failureMessage,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
      event.completion?.complete(false);
    } on Exception catch (error, stackTrace) {
      _log.safeWarning('Failed to create email chat', error, stackTrace);
      emit(
        _attachToast(
          state,
          ChatToast(
            messageText: event.failureMessage,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
      event.completion?.complete(false);
    }
  }

  Future<void> _onChatMessagePinRequested(
    ChatMessagePinRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final chat = state.chat;
    if (chat == null ||
        chat.chatId != event.chat.chatId ||
        event.message.chatId != chat.chatId) {
      return;
    }
    final isEmailBacked =
        chat.defaultTransport.isEmail || event.message.isEmailBacked;
    if (isEmailBacked ||
        _isLinkedXmppChat(chat) ||
        (chat.type != ChatType.groupChat &&
            chat.encryptionProtocol == EncryptionProtocol.omemo) ||
        (chat.type != ChatType.groupChat &&
            !chat.isAxichatWelcomeThread &&
            state.xmppCapabilities?.supportsAxichatPins != true)) {
      emit(
        _attachToast(
          state,
          const ChatToast(
            message: ChatMessageKey.chatPinMessageUnavailable,
            variant: ChatToastVariant.warning,
          ),
        ),
      );
      return;
    }
    if (chat.type == ChatType.groupChat) {
      final roomState = event.roomState;
      if (roomState == null) {
        emit(
          _attachToast(
            state,
            const ChatToast(
              message: ChatMessageKey.chatMembersLoading,
              variant: ChatToastVariant.warning,
            ),
          ),
        );
        return;
      }
      if (roomState.myRole.isVisitor || roomState.myRole.isNone) {
        emit(
          _attachToast(
            state,
            const ChatToast(
              message: ChatMessageKey.chatPinPermissionDenied,
              variant: ChatToastVariant.warning,
            ),
          ),
        );
        return;
      }
    }
    if (!_canMutatePinForMessage(
      message: event.message,
      chat: chat,
      roomState: event.roomState,
    )) {
      emit(
        _attachToast(
          state,
          const ChatToast(
            message: ChatMessageKey.chatPinPermissionDenied,
            variant: ChatToastVariant.warning,
          ),
        ),
      );
      return;
    }
    final pinReference = event.message.pinId(
      isGroupChat: chat.type == ChatType.groupChat,
    );
    if (pinReference == null) {
      emit(
        _attachToast(
          state,
          const ChatToast(
            message: ChatMessageKey.chatPinMessageUnavailable,
            variant: ChatToastVariant.warning,
          ),
        ),
      );
      return;
    }
    if (event.pin &&
        _isPinnedMessageInChat(chat: chat, messageReferenceId: pinReference)) {
      emit(
        _attachToast(
          state,
          const ChatToast(message: ChatMessageKey.chatMessageAlreadyPinned),
        ),
      );
      return;
    }
    final successMessage = event.pin
        ? ChatMessageKey.chatMessagePinned
        : ChatMessageKey.chatMessageUnpinned;
    try {
      if (event.pin) {
        await _messageService.pinMessage(
          chatId: chat.chatId,
          message: event.message,
        );
      } else {
        await _messageService.unpinMessage(
          chatId: chat.chatId,
          message: event.message,
        );
      }
      emit(_attachToast(state, ChatToast(message: successMessage)));
    } on XmppPinPermissionException catch (error, stackTrace) {
      _log.safeFine('Rejected unauthorized XMPP pin.', error, stackTrace);
      emit(
        _attachToast(
          state,
          const ChatToast(
            message: ChatMessageKey.chatPinPermissionDenied,
            variant: ChatToastVariant.warning,
          ),
        ),
      );
    } on XmppPinAlreadyPinnedException catch (error, stackTrace) {
      _log.safeFine('Rejected duplicate XMPP pin.', error, stackTrace);
      emit(
        _attachToast(
          state,
          const ChatToast(message: ChatMessageKey.chatMessageAlreadyPinned),
        ),
      );
    } on XmppException catch (error, stackTrace) {
      _log.safeFine('Failed to update XMPP pin.', error, stackTrace);
      emit(
        _attachToast(
          state,
          const ChatToast(
            message: ChatMessageKey.chatPinMessageUnavailable,
            variant: ChatToastVariant.warning,
          ),
        ),
      );
    }
  }

  Future<void> _onChatMessageCollectionMembershipChanged(
    ChatMessageCollectionMembershipChanged event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final chat = state.chat;
    if (chat == null ||
        chat.chatId != event.chat.chatId ||
        event.message.chatId != chat.chatId ||
        (_isLinkedXmppChat(chat) && !event.message.isEmailBacked)) {
      return;
    }
    final collectionId = event.collectionId.trim();
    final messageReference = event.message.collectionReference(
      isGroupChat: chat.type == ChatType.groupChat,
    );
    final messageReferenceId = messageReference == null
        ? ''
        : messageReference.value.trim();
    if (event.message.awaitsMucReference(
          isGroupChat: chat.type == ChatType.groupChat,
          isEmailBacked:
              chat.defaultTransport.isEmail || event.message.isEmailBacked,
        ) ||
        collectionId.isEmpty ||
        chat.chatId.trim().isEmpty ||
        messageReferenceId.isEmpty) {
      emit(
        state.copyWith(
          collectionActionState: ChatCollectionActionFailure(
            collectionId: collectionId,
            messageReferenceId: messageReferenceId,
            active: event.active,
            reason: ChatCollectionActionFailureReason.unsupported,
          ),
        ),
      );
      return;
    }
    final collectionActionState = state.collectionActionState;
    if (collectionActionState is ChatCollectionActionLoading &&
        collectionActionState.collectionId == collectionId &&
        collectionActionState.messageReferenceId == messageReferenceId &&
        collectionActionState.active == event.active) {
      return;
    }
    emit(
      state.copyWith(
        collectionActionState: ChatCollectionActionLoading(
          collectionId: collectionId,
          messageReferenceId: messageReferenceId,
          active: event.active,
        ),
      ),
    );
    try {
      final changed = await _messageService.setMessageCollectionMembership(
        collectionId: collectionId,
        chatId: chat.chatId,
        messageId: event.message.stanzaID,
        active: event.active,
      );
      if (!changed) {
        emit(
          state.copyWith(
            collectionActionState: ChatCollectionActionFailure(
              collectionId: collectionId,
              messageReferenceId: messageReferenceId,
              active: event.active,
              reason: ChatCollectionActionFailureReason.updateFailed,
            ),
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          collectionActionState: ChatCollectionActionSuccess(
            collectionId: collectionId,
            messageReferenceId: messageReferenceId,
            active: event.active,
          ),
        ),
      );
    } on XmppMessageException {
      emit(
        state.copyWith(
          collectionActionState: ChatCollectionActionFailure(
            collectionId: collectionId,
            messageReferenceId: messageReferenceId,
            active: event.active,
            reason: ChatCollectionActionFailureReason.updateFailed,
          ),
        ),
      );
    }
  }

  Future<void> _onChatMessageReactionToggled(
    ChatMessageReactionToggled event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      final completer = event.completer;
      if (completer != null && !completer.isCompleted) {
        completer.complete(false);
      }
      return;
    }
    var success = false;
    try {
      final chat = state.chat;
      if (chat == null ||
          event.message.chatId != chat.chatId ||
          !event.message.canSendXmppReaction(
            chatDefaultTransport: chat.defaultTransport,
          )) {
        return;
      }
      if (event.message.awaitsMucReference(
        isGroupChat: chat.type == ChatType.groupChat,
        isEmailBacked:
            chat.defaultTransport.isEmail || event.message.isEmailBacked,
      )) {
        return;
      }
      success = chat.isAxichatWelcomeThread
          ? await _messageService.reactToMessageLocally(
              messageId: event.message.stanzaID,
              emoji: event.emoji,
              chatId: event.message.chatId,
            )
          : await _messageService.reactToMessage(
              chatId: chat.chatId,
              messageId: event.message.stanzaID,
              emoji: event.emoji,
            );
    } on XmppReactionLimitException {
      emit(
        _attachToast(
          state,
          const ChatToast(message: ChatMessageKey.messageReactionLimitReached),
        ),
      );
    } on Exception catch (error, stackTrace) {
      _log.fine(_messageReactionFailedLogMessage, error, stackTrace);
    } finally {
      event.completer?.complete(success);
    }
  }

  Future<void> _onChatMessageForwardRequested(
    ChatMessageForwardRequested event,
    Emitter<ChatState> emit,
  ) async {
    ChatForwardDraft? draft;
    final viewer = state.chat;
    bool current() =>
        viewer != null &&
        state.chat?.chatId == viewer.chatId &&
        _selectedChatId == viewer.chatId &&
        event.completer?.isCompleted != true;
    try {
      if (!current()) return;
      final message = event.message;
      if (message.pseudoMessageType != null) {
        emit(
          _attachToast(
            state,
            const ChatToast(message: ChatMessageKey.chatForwardInviteForbidden),
          ),
        );
        return;
      }

      if (viewer == null) return;
      final chat = await _timelineActionOwner(viewer, message);
      final prepareInDraft = message.needsNativeForwardPreparation(chat);
      final group = prepareInDraft || message.emailPartRoot != null
          ? null
          : await _loadRfcEmailActionGroupFor(message, forwarding: true);
      if (prepareInDraft ||
          group?.messages.any(
                (part) => part.needsNativeForwardPreparation(chat),
              ) ==
              true) {
        draft = ChatForwardDraft(
          forwardedBlocks: [
            await _messageService.pendingEmailForward(message, chat),
          ],
        );
      } else if (message.emailPartRoot != null) {
        final view = await _chatsService
            .emailMessageStream(chatId: chat.chatId, stanzaId: message.stanzaID)
            .first;
        final stored = view?.storedContent;
        if (stored == null) {
          throw const FormatException('Forwarded email content is incomplete.');
        }
        final forward = await stored.prepareForward(
          blockId: uuid.v4(),
          requireAllParts: true,
        );
        draft = ChatForwardDraft(
          forwardedBlocks: [forward.block],
          attachmentMetadataIds: forward.attachments,
        );
      } else {
        final sourceMessage = group?.leader ?? message;
        final content = forwardedMessageContent(
          sourceMessage,
          resolvedHtmlBody: _resolvedEmailHtmlBodyForMessage(sourceMessage),
        );
        final attachmentMetadataIds = group == null
            ? await _attachmentMetadataIdsForForwardDraft(message)
            : await _attachmentMetadataIdsForRfcEmailForwardDraft(group);
        draft = ChatForwardDraft(
          attachmentMetadataIds: attachmentMetadataIds,
          forwardedBlocks: [
            DraftForwardedBlock(
              blockId: uuid.v4(),
              sourceMessageId: sourceMessage.stanzaID,
              sourceAccount: chat.accountJid,
              senderJid: sourceMessage.senderJid,
              senderLabel:
                  sourceMessage.resolveForwardedOriginalSenderLabel() ??
                  sourceMessage.senderJid,
              timestamp: sourceMessage.timestamp,
              originalSubject: content.subject,
              originalPlainText: group == null
                  ? content.body
                  : group.forwardedPlainBody(_resolvedEmailHtmlBodyForMessage),
              originalHtml: group == null
                  ? content.htmlBody
                  : group.forwardedHtmlBody(_resolvedEmailHtmlBodyForMessage),
              quotedContext:
                  chat.defaultTransport.isEmail || sourceMessage.isEmailBacked
                  ? null
                  : _forwardedQuoteContext(sourceMessage),
            ),
          ],
        );
      }
      if (!current()) {
        draft = null;
        return;
      }
      if (event.completer == null) {
        emit(state.copyWith(pendingForwardDraft: draft));
      }
    } on Exception catch (error) {
      if (error is! FormatException && error is! XmppException) rethrow;
      if (current()) {
        emit(
          _attachToast(
            state,
            const ChatToast(message: ChatMessageKey.chatMessageForwardFailed),
          ),
        );
      }
    } finally {
      final completion = event.completer;
      if (completion != null && !completion.isCompleted) {
        completion.complete(draft);
      }
    }
  }

  RfcEmailGroup? _rfcEmailActionGroupFor(Message message) {
    return _rfcEmailActionGroupForMessages(
      message: message,
      messages: state.items,
    );
  }

  Future<RfcEmailGroup?> _loadRfcEmailActionGroupFor(
    Message message, {
    bool forwarding = false,
  }) async {
    if (message.emailRfcGroupKey == null) {
      return null;
    }
    final messagesByMessageId = <String, Message>{};
    for (final candidate in state.items) {
      if (candidate.emailRfcGroupKey == message.emailRfcGroupKey) {
        messagesByMessageId[candidate.stanzaID] = candidate;
      }
    }
    final loadedMessages = await _messageService.loadEmailMessagesByRfcGroup(
      message,
    );
    for (final candidate in loadedMessages) {
      if (candidate.emailRfcGroupKey == message.emailRfcGroupKey) {
        messagesByMessageId[candidate.stanzaID] = candidate;
      }
    }
    return _rfcEmailActionGroupForMessages(
      message: message,
      messages: messagesByMessageId.values,
      forwarding: forwarding,
    );
  }

  RfcEmailGroup? _rfcEmailActionGroupForMessages({
    required Message message,
    required Iterable<Message> messages,
    bool forwarding = false,
  }) {
    final groupsByMessageId = buildRfcEmailGroupsByMessageId(
      messages: messages.toList(growable: false),
      attachmentsForMessage: _stateAttachmentMetadataIdsForMessage,
      bodyTextForMessage: forwarding
          ? (part) => forwardedEmailBodyText(
              part,
              _resolvedEmailHtmlBodyForMessage(part),
            )
          : _rfcEmailMessagePlainBody,
      isAuthoritativeBody: (message) => message.hasRfc822BodyContent,
      requireMeaningfulBody: false,
    );
    return groupsByMessageId[message.stanzaID];
  }

  List<String> _stateAttachmentMetadataIdsForMessage(Message message) {
    final stateIds =
        state.attachmentMetadataIdsByMessageId[_messageKey(message)];
    if (stateIds != null && stateIds.isNotEmpty) {
      return _transferableAttachmentMetadataIds(stateIds);
    }
    final fallbackId = message.fileMetadataID?.trim();
    if (fallbackId == null || fallbackId.isEmpty) {
      return const <String>[];
    }
    return _transferableAttachmentMetadataIds([fallbackId]);
  }

  String? _resolvedEmailHtmlBodyForMessage(Message message) {
    return resolvedEmailHtmlBodyForMessage(
      message: message,
      emailFullHtmlByDeltaId: state.emailFullHtmlByDeltaId,
    );
  }

  String _rfcEmailMessagePlainBody(Message message) => rfcEmailBodyText(
    message: message,
    resolvedHtmlBody: _resolvedEmailHtmlBodyForMessage(message),
  );

  Future<List<String>> _attachmentMetadataIdsForRfcEmailForwardDraft(
    RfcEmailGroup group,
  ) async {
    final metadataIds = <String>[];
    for (final message in group.messages) {
      metadataIds.addAll(await _attachmentMetadataIdsForForwardDraft(message));
    }
    return _transferableAttachmentMetadataIds(metadataIds);
  }

  DraftForwardedQuoteContext? _forwardedQuoteContext(Message message) {
    final quotedReference = message.storedReplyId;
    if (quotedReference == null || quotedReference.isEmpty) {
      return null;
    }
    final quotedMessage = state.quotedMessagesById[quotedReference];
    if (quotedMessage == null || quotedMessage.retracted) {
      return null;
    }
    final plainText = quotedMessage.isEmailBacked
        ? quotedMessage.emailPreviewText
        : ChatSubjectCodec.previewText(
            body: quotedMessage.body,
            subject: quotedMessage.subject,
          );
    final normalizedPlainText = plainText?.trim();
    if (normalizedPlainText == null || normalizedPlainText.isEmpty) {
      return null;
    }
    final senderLabel = _forwardedQuoteSenderLabel(quotedMessage);
    if (senderLabel.isEmpty) {
      return null;
    }
    return DraftForwardedQuoteContext(
      senderLabel: senderLabel,
      plainText: normalizedPlainText,
    );
  }

  String _forwardedQuoteSenderLabel(Message quotedMessage) {
    if (state.chat?.type == ChatType.groupChat) {
      final nick = state.roomState?.senderNick(quotedMessage.senderJid);
      if (nick != null && nick.trim().isNotEmpty) {
        return nick.trim();
      }
    }
    return quotedMessage.senderJid.trim();
  }

  void _onChatForwardDraftConsumed(
    ChatForwardDraftConsumed event,
    Emitter<ChatState> emit,
  ) {
    if (state.pendingForwardDraft == null) return;
    emit(state.copyWith(pendingForwardDraft: null));
  }

  Future<List<String>> _attachmentMetadataIdsForForwardDraft(
    Message message,
  ) async {
    final stateIds =
        state.attachmentMetadataIdsByMessageId[_messageKey(message)];
    if (stateIds != null && stateIds.isNotEmpty) {
      return _transferableAttachmentMetadataIds(stateIds);
    }
    return _messageService.loadForwardAttachmentIds(message);
  }

  List<String> _transferableAttachmentMetadataIds(Iterable<String> ids) {
    final uniqueIds = <String>{};
    for (final id in ids) {
      final trimmed = id.trim();
      if (trimmed.isEmpty || isLinkMediaFileMetadata(trimmed)) {
        continue;
      }
      uniqueIds.add(trimmed);
    }
    return uniqueIds.toList(growable: false);
  }

  Future<void> _onChatMessageResendRequested(
    ChatMessageResendRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final message = event.message;
    final chat = state.chat;
    if (chat == null || chat.chatId != message.chatId) {
      return;
    }
    if (chat.defaultTransport.isXmpp &&
        (normalizedBareAddressValue(chat.accountJid) == null ||
            normalizedBareAddressValue(chat.peerJid) == null)) {
      return;
    }
    final chatType = chat.type;
    final resendMessageId = message.stanzaID.trim();
    if (state.isMessageResendLoading(resendMessageId)) return;
    final pseudoMessageType = message.pseudoMessageType;
    final isEmailMessage = message.deltaChatId != null;
    final isLocalOnlyChat = isAxichatWelcomeThreadJid(message.chatId);
    final shouldMarkManualSendAgain = message
        .isStaleUnackedXmppSendAgainCandidate(
          isSelf: _isSelfMessageForSendAgain(message, chat),
          isEmailChat: chat.defaultTransport.isEmail,
          staleBefore: _staleUnackedSendAgainCutoff,
        );
    String? manualSendAgainStanzaID;
    void captureManualSendAgainMessageId(String messageId) {
      final normalizedMessageId = messageId.trim();
      if (manualSendAgainStanzaID == null && normalizedMessageId.isNotEmpty) {
        manualSendAgainStanzaID = normalizedMessageId;
      }
    }

    var resendCompleted = false;
    var manualSendAgainMarked = false;
    ChatMessageKey? failureMessage;

    Future<void> performResend() async {
      if (isEmailMessage) {
        resendCompleted = await _resendEmailMessage(message, emit);
        return;
      }
      if (pseudoMessageType?.isInvite == true) {
        await _mucService.resendInvitePseudoMessage(
          chatId: chat.chatId,
          messageId: message.stanzaID,
          onLocalMessageStored: shouldMarkManualSendAgain
              ? captureManualSendAgainMessageId
              : null,
        );
        resendCompleted = true;
        return;
      }
      final attachments = await _attachmentsForMessage(
        message,
        includeTransportGroup:
            message.error.isNone && !shouldMarkManualSendAgain,
        requireAll: true,
      );
      if (attachments.isNotEmpty) {
        var allAccepted = true;
        final storedQuotedStanzaId = _storedReplyId(message);
        Message? quoted;
        if (storedQuotedStanzaId != null) {
          quoted = await _messageService.loadMessageByProtocolReferenceId(
            storedQuotedStanzaId,
            chatId: message.chatId,
          );
        }
        final caption = message.readableParts.body.trim();
        final subject = message.displaySubject;
        final htmlCaption = message.normalizedHtmlBody;
        final sendAttachmentContextSeparately =
            !isLocalOnlyChat &&
            chat.requiresSeparateAttachmentText(
              text: ChatSubjectCodec.readableText(
                subject: subject,
                body: caption,
              ),
              html: htmlCaption,
            );
        if (sendAttachmentContextSeparately) {
          final prepared = await _messageService
              .prepareCaptionedOmemoAttachments(
                chatId: chat.chatId,
                caption: caption,
                attachments: attachments,
                subject: subject,
                htmlCaption: htmlCaption,
                quotedMessage: quoted,
                quotedStanzaId: storedQuotedStanzaId,
                noStore: message.noStore,
                forwarded: message.isForwarded,
                forwardedFromJid: message.forwardedFromJid,
                forwardedOriginalSenderLabel:
                    message.forwardedOriginalSenderLabel,
                onLocalMessageStored: shouldMarkManualSendAgain
                    ? captureManualSendAgainMessageId
                    : null,
              );
          await prepared.send();
          resendCompleted = true;
          return;
        }
        final attachmentGroupId = attachments.length > 1 ? uuid.v4() : null;
        final resolvedQuotedStanzaId = quoted == null
            ? storedQuotedStanzaId
            : quoted.replyId(isGroupChat: chatType == ChatType.groupChat);
        final groupQuotedStanzaId =
            attachmentGroupId == null || resolvedQuotedStanzaId == null
            ? null
            : resolvedQuotedStanzaId;
        for (var index = 0; index < attachments.length; index += 1) {
          final attachment = attachments[index];
          final shouldApplyCaption =
              (caption.isNotEmpty || subject?.isNotEmpty == true) && index == 0;
          final resolvedAttachment = shouldApplyCaption
              ? attachment.copyWith(caption: caption)
              : attachment;
          if (isLocalOnlyChat) {
            await _messageService.sendLocalOnlyAttachment(
              chatId: message.chatId,
              attachment: resolvedAttachment,
              subject: index == 0 ? subject : null,
              quotedMessage: index == 0 ? quoted : null,
              quotedStanzaId: index == 0 ? resolvedQuotedStanzaId : null,
              groupQuotedStanzaId: groupQuotedStanzaId,
              htmlCaption: shouldApplyCaption ? htmlCaption : null,
              forwarded: message.isForwarded,
              forwardedFromJid: message.forwardedFromJid,
              forwardedOriginalSenderLabel:
                  message.forwardedOriginalSenderLabel,
              transportGroupId: attachmentGroupId,
              attachmentOrder: index,
              onLocalMessageStored: shouldMarkManualSendAgain
                  ? captureManualSendAgainMessageId
                  : null,
            );
          } else {
            final upload = await _messageService.sendAttachment(
              chatId: chat.chatId,
              attachment: resolvedAttachment,
              noStore: message.noStore,
              subject: index == 0 ? subject : null,
              quotedMessage: index == 0 ? quoted : null,
              quotedStanzaId: index == 0 ? resolvedQuotedStanzaId : null,
              groupQuotedStanzaId: groupQuotedStanzaId,
              htmlCaption: shouldApplyCaption ? htmlCaption : null,
              forwarded: message.isForwarded,
              forwardedFromJid: message.forwardedFromJid,
              forwardedOriginalSenderLabel:
                  message.forwardedOriginalSenderLabel,
              transportGroupId: attachmentGroupId,
              attachmentOrder: index,
              onLocalMessageStored: shouldMarkManualSendAgain
                  ? captureManualSendAgainMessageId
                  : null,
            );
            if (upload == null) allAccepted = false;
          }
        }
        resendCompleted = allAccepted;
        return;
      }
      final hasBody =
          message.readableText.isNotEmpty || message.normalizedHtmlBody != null;
      final storedReplyId = _storedReplyId(message);
      if (!hasBody && storedReplyId == null) return;
      if (isLocalOnlyChat) {
        Message? quoted;
        if (storedReplyId != null) {
          quoted = await _messageService.loadMessageByProtocolReferenceId(
            storedReplyId,
            chatId: message.chatId,
          );
        }
        if (!hasBody && quoted == null) return;
        await _messageService.storeLocalMessage(
          chatId: message.chatId,
          text: message.readableParts.body,
          subject: message.displaySubject,
          htmlBody: message.normalizedHtmlBody,
          quotedMessage: quoted,
          pseudoMessageType: message.pseudoMessageType,
          pseudoMessageData: message.pseudoMessageData,
          forwarded: message.isForwarded,
          forwardedFromJid: message.forwardedFromJid,
          forwardedOriginalSenderLabel: message.forwardedOriginalSenderLabel,
          onLocalMessageStored: shouldMarkManualSendAgain
              ? captureManualSendAgainMessageId
              : null,
        );
        resendCompleted = true;
      } else {
        if (shouldMarkManualSendAgain) {
          resendCompleted = await _messageService.resendMessage(
            message.stanzaID,
            chatId: chat.chatId,
            onLocalMessageStored: captureManualSendAgainMessageId,
          );
        } else {
          resendCompleted = await _messageService.resendMessage(
            message.stanzaID,
            chatId: chat.chatId,
          );
        }
      }
    }

    try {
      if (resendMessageId.isNotEmpty) {
        emit(state.markMessageResendLoading(resendMessageId));
      }
      await performResend();
      if (!resendCompleted && !isEmailMessage) {
        failureMessage = ChatMessageKey.chatComposerSendFailed;
      }
    } on XmppException catch (error, stackTrace) {
      _log.safeWarning(_messageResendFailedLogMessage, error, stackTrace);
      failureMessage = switch (error.wrapped) {
        final MessageError reason => _chatMessageKeyForMessageError(reason),
        _ => ChatMessageKey.chatComposerSendFailed,
      };
    } on FileSystemException catch (error, stackTrace) {
      _log.safeWarning(_messageResendFailedLogMessage, error, stackTrace);
      failureMessage = ChatMessageKey.chatAttachmentSendFailed;
    } on EmailServiceExternalSendingUnavailableException {
      failureMessage = ChatMessageKey.externalSendingUnavailable;
    } on EmailProvisioningAccountUnavailableException {
      failureMessage = ChatMessageKey.chatComposerEmailUnavailable;
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.safeWarning(_emailResendFailedLogMessage, error, stackTrace);
      failureMessage = ChatMessageKey.chatEmailResendFailedDetails;
    } finally {
      if (shouldMarkManualSendAgain && resendCompleted) {
        final sendAgainMessageId = manualSendAgainStanzaID;
        if (sendAgainMessageId != null) {
          try {
            await _messageService.markMessageManualSendAgain(
              stanzaId: message.stanzaID,
              sendAgainStanzaId: sendAgainMessageId,
              chatId: message.chatId,
            );
            manualSendAgainMarked = true;
          } on Exception catch (error, stackTrace) {
            _log.warning(_messageResendFailedLogMessage, error, stackTrace);
          }
        }
      }
      if (resendMessageId.isNotEmpty) {
        emit(state.clearMessageResendLoading(resendMessageId));
      }
    }
    if (state.chat?.chatId != chat.chatId) return;
    if (failureMessage != null) {
      emit(
        _attachToast(
          state,
          ChatToast(
            message: failureMessage,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
    } else if (resendCompleted &&
        (!shouldMarkManualSendAgain || manualSendAgainMarked)) {
      emit(
        _attachToast(
          state,
          const ChatToast(message: ChatMessageKey.chatMessageSentAgain),
        ),
      );
    }
  }

  Future<void> _onChatMessageEditRequested(
    ChatMessageEditRequested event,
    Emitter<ChatState> emit,
  ) async {
    try {
      final chat = state.chat;
      final message = event.message;
      if (!sessionMode.allowsRemoteActivity ||
          chat == null ||
          message.chatId != chat.chatId) {
        return;
      }
      if (message.error.isNotNone) {
        emit(
          state.copyWith(
            composerError: _chatMessageKeyForMessageError(message.error),
          ),
        );
      }
      String? subject;
      var body = message.plainText;
      if (message.deltaChatId != null) {
        final service = _emailService;
        if (service == null) return;
        final shareContext =
            state.shareContexts[message.stanzaID] ??
            await service.shareContextForMessage(message);
        subject = (shareContext?.subject ?? message.subject)?.trim();
      } else {
        final content = ChatSubjectCodec.splitDisplayBody(
          body: body,
          subject: message.subject,
        );
        body = content.body;
        subject = content.subject;
      }
      final attachments = await _rehydratedPendingAttachments(message);
      event.completer.complete((
        text: body,
        subject: subject,
        attachments: List<PendingAttachment>.unmodifiable(attachments),
      ));
    } finally {
      if (!event.completer.isCompleted) event.completer.complete(null);
    }
  }

  void _onChatComposerErrorCleared(
    ChatComposerErrorCleared event,
    Emitter<ChatState> emit,
  ) {
    if (state.composerError == null) return;
    emit(state.copyWith(composerError: null));
  }

  Future<void> _onChatAttachmentPicked(
    ChatAttachmentPicked event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      if (!event.completer.isCompleted) {
        event.completer.complete(null);
      }
      return;
    }
    final chat = state.chat;
    if (chat == null || chat.chatId != event.chat.chatId) {
      event.completer.complete(null);
      return;
    }
    final recipients = event.recipients.includedRecipients;
    if (recipients.isEmpty) {
      event.completer.complete(null);
      return;
    }
    final forceEmail = state.forceEmailForSend(chat, recipients: recipients);
    final shouldUseEmail = forceEmail || recipients.hasEmailRecipients;
    if (shouldUseEmail &&
        _emailService == null &&
        !recipients.hasXmppRecipients) {
      event.completer.complete(null);
      return;
    }
    if (shouldUseEmail &&
        !_hasEmailTarget(
          chat: chat,
          recipients: recipients,
          forceEmail: forceEmail,
        )) {
      const message =
          ChatMessageKey.chatComposerEmailAttachmentRecipientRequired;
      emit(
        _attachToast(
          state.copyWith(composerError: message),
          ChatToast(message: message, variant: ChatToastVariant.warning),
        ),
      );
      event.completer.complete(null);
      return;
    }
    final pendingId = event.pendingId;
    final ComposerAttachmentStage staged;
    try {
      staged = await stageComposerAttachment(
        source: event.source,
        sessionId: event.composerSessionId,
        fallbackId: pendingId,
      );
    } on ComposerAttachmentTooLargeException {
      var sizeBytes = 0;
      try {
        sizeBytes = await event.source.loadSizeBytes();
      } on AttachmentImportException {
        sizeBytes = 0;
      } on FileSystemException {
        sizeBytes = 0;
      }
      const message = ChatMessageKey.messageErrorFileUploadFailure;
      final pending = PendingAttachment(
        id: pendingId,
        attachment: Attachment(
          path: event.source.path,
          fileName: event.source.fileName,
          sizeBytes: sizeBytes,
          mimeType: event.source.mimeType,
        ),
        status: PendingAttachmentStatus.failed,
        errorMessage: message,
      );
      emit(state.copyWith(composerError: message));
      event.completer.complete(pending);
      return;
    } on ComposerAttachmentStagingException catch (error, stackTrace) {
      _log.fine('Failed to stage attachment', error, stackTrace);
      const message = ChatMessageKey.messageErrorFileUploadFailure;
      emit(state.copyWith(composerError: message));
      event.completer.complete(null);
      return;
    }
    var pending = PendingAttachment(
      id: pendingId,
      attachment: staged.attachment.copyWith(metadataId: pendingId),
      stagedAttachment: staged.staged,
    );
    event.completer.complete(pending.copyWith(isPreparing: false));
  }

  Future<void> _onChatPendingAttachmentMetadataDiscarded(
    ChatPendingAttachmentMetadataDiscarded event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    final metadataId = event.metadataId.trim();
    if (metadataId.isEmpty) {
      return;
    }
    try {
      await _messageService.deleteFileMetadata(metadataId);
    } on XmppException catch (error, stackTrace) {
      _log.safeWarning(
        'Failed to discard pending attachment metadata',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _onChatDemoPendingAttachmentsRequested(
    ChatDemoPendingAttachmentsRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      event.completer.complete(const <PendingAttachment>[]);
      return;
    }
    final attachments = await _demoPendingAttachmentsForChat(
      chat: event.chat,
      existingFileNames: {...event.existingFileNames},
    );
    event.completer.complete(attachments);
  }

  Future<
    ({
      List<ComposerRecipient> emailRecipients,
      List<ComposerRecipient> xmppRecipients,
    })
  >
  _prepareChatRecipientsForSend({
    required Chat chat,
    required List<ComposerRecipient> recipients,
  }) async {
    if (!recipients.includedRecipients.canSend) {
      throw XmppMessageException();
    }
    final resolved = await _messageService.resolveSendRecipients(
      recipients: recipients.includedRecipients,
      source: ExistingSendConversation(chat.chatId),
      emailService: _emailService,
    );
    return (
      emailRecipients: resolved.emailRecipients,
      xmppRecipients: resolved.xmppRecipients,
    );
  }

  Future<void> _onChatAttachmentRetryRequested(
    ChatAttachmentRetryRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (!sessionMode.allowsRemoteActivity) {
      if (!event.completer.isCompleted) {
        event.completer.complete(event.attachment);
      }
      return;
    }
    final pending = event.attachment;
    final chat = state.chat;
    if (chat == null || chat.chatId != event.chat.chatId) {
      event.completer.complete(pending);
      return;
    }
    if (pending.status != PendingAttachmentStatus.failed) {
      event.completer.complete(pending);
      return;
    }
    if (event.recipients.isEmpty) {
      event.completer.complete(pending);
      return;
    }
    final pendingAttachments = <PendingAttachment>[pending];
    ChatMessageKey? failureMessage;
    try {
      final split = await _prepareChatRecipientsForSend(
        chat: chat,
        recipients: event.recipients,
      );
      final emailRecipients = split.emailRecipients;
      final xmppRecipients = split.xmppRecipients;
      final requiresEmail = emailRecipients.isNotEmpty;
      final requiresXmpp = xmppRecipients.isNotEmpty;
      if (requiresEmail && state.emailSyncState.requiresAttention) {
        emit(
          _attachToast(
            state,
            const ChatToast(
              message: ChatMessageKey.chatEmailOfflineRetryMessage,
              variant: ChatToastVariant.warning,
            ),
          ),
        );
        return;
      }
      final updated = pending.copyWith(
        status: PendingAttachmentStatus.queued,
        clearErrorMessage: true,
      );
      pendingAttachments[0] = updated;
      if (requiresEmail) {
        final emailService = _emailService;
        if (emailService == null) {
          throw const EmailProvisioningAccountUnavailableException();
        }
        final emailResult = await _sendEmailAttachment(
          pending: updated,
          pendingAttachments: pendingAttachments,
          chat: chat,
          service: emailService,
          recipients: emailRecipients,
          emit: emit,
          subject: event.subject,
          quotedDraft: event.quotedDraft,
          retainOnSuccess: requiresXmpp,
        );
        if (!emailResult.succeeded || !requiresXmpp) return;
      }
      if (requiresXmpp) {
        final result = await _sendXmppAttachments(
          attachments: [updated],
          pendingAttachments: pendingAttachments,
          chat: chat,
          recipients: xmppRecipients,
          emit: emit,
          subject: event.subject,
          quotedDraft: event.quotedDraft,
        );
        if (result.hasFailures &&
            pendingAttachments.singleOrNull?.status ==
                PendingAttachmentStatus.queued) {
          _markPendingAttachmentFailedInList(
            pendingAttachments,
            pending.id,
            message: state.composerError,
          );
        }
      }
    } on XmppException catch (error, stackTrace) {
      failureMessage = _xmppAttachmentFailureMessage(error);
      if (_shouldLogXmppAttachmentFailure(error)) {
        _log.safeWarning(
          _xmppAttachmentSendFailedLogMessage,
          error,
          stackTrace,
        );
      }
    } on EmailProvisioningException {
      failureMessage = ChatMessageKey.chatComposerEmailUnavailable;
    } on EmailServiceException {
      failureMessage = ChatMessageKey.chatAttachmentSendFailed;
    } on DeltaChatException catch (error) {
      failureMessage = _chatMessageKeyForMessageError(
        DeltaErrorMapper.resolve(error.message),
      );
    } finally {
      if (failureMessage != null) {
        _markPendingAttachmentFailedInList(
          pendingAttachments,
          pending.id,
          message: failureMessage,
        );
        emit(state.copyWith(composerError: failureMessage));
      }
      try {
        await _deleteReleasedComposerStagedAttachments(
          submitted: [pending],
          retained: pendingAttachments,
        );
      } finally {
        if (!event.completer.isCompleted) {
          event.completer.complete(
            pendingAttachments.isEmpty ? null : pendingAttachments.single,
          );
        }
      }
    }
  }

  Future<void> _onChatProviderSpamRequested(
    ChatProviderSpamRequested event,
    Emitter<ChatState> emit,
  ) async {
    if (_isClosing || state.chat?.chatId != event.chatId) return;
    final key = (chatId: event.chatId, stanzaId: event.stanzaId);
    const failureToast = ChatToast(
      message: ChatMessageKey.chatSpamUpdateFailed,
      variant: ChatToastVariant.destructive,
    );
    emit(
      state.copyWith(
        providerSpamUpdating: {...state.providerSpamUpdating, key},
        providerSpamFailure: null,
      ),
    );
    try {
      final service = _emailService;
      if (service == null) throw const EmailServiceStoppingException();
      await service.setProviderMessageSpam(
        chatId: event.chatId,
        stanzaId: event.stanzaId,
        spam: event.spam,
      );
    } on EmailServiceException {
      emit(
        _attachToast(state.copyWith(providerSpamFailure: key), failureToast),
      );
    } on DeltaChatException {
      emit(
        _attachToast(state.copyWith(providerSpamFailure: key), failureToast),
      );
    } on DeltaSafeException {
      emit(
        _attachToast(state.copyWith(providerSpamFailure: key), failureToast),
      );
    } on EmailDeltaWorkerRuntimeException {
      emit(
        _attachToast(state.copyWith(providerSpamFailure: key), failureToast),
      );
    } finally {
      emit(
        state.copyWith(
          providerSpamUpdating: {...state.providerSpamUpdating}..remove(key),
        ),
      );
    }
  }

  Future<void> _onChatRequestAccepted(
    ChatRequestAccepted event,
    Emitter<ChatState> emit,
  ) async {
    if (state.chat?.chatId != event.chatId) return;
    emit(state.copyWith(requestAcceptanceStatus: RequestStatus.loading));
    try {
      await _chatsService.setChatRequestPlacement(
        chatId: event.chatId,
        placement: event.placement,
      );
      emit(state.copyWith(requestAcceptanceStatus: RequestStatus.success));
    } on XmppException {
      emit(state.copyWith(requestAcceptanceStatus: RequestStatus.failure));
    }
  }

  Future<void> _onChatViewFilterChanged(
    ChatViewFilterChanged event,
    Emitter<ChatState> emit,
  ) async {
    final chatId = event.chatId.trim();
    if (chatId.isEmpty) return;
    _clearPendingUnreadDividerEmailContentMessages();
    const forcedFilter = MessageTimelineFilter.allWithContact;
    final effectiveFilter = _forceAllWithContactViewFilter
        ? forcedFilter
        : event.filter;
    await _applyViewFilter(
      effectiveFilter,
      emit: emit,
      persist: sessionMode.allowsRemoteActivity && event.persist,
      chatId: chatId,
    );
  }

  Future<void> _stopTyping({required Chat chat}) async {
    _typingTimer?.cancel();
    _typingTimer = null;
    if (_xmppAllowedForChat(chat)) {
      await _chatsService.sendTyping(chatId: chat.chatId, typing: false);
    }
  }

  List<ComposerRecipient> _emailRecipientsForNextSendUnit({
    required List<ComposerRecipient> recipients,
    required ComposerSendProgress progress,
  }) {
    final outcomes = progress.outcomes;
    final hasAttemptedEmailUnit = recipients.any(
      (recipient) =>
          outcomes[recipient.recipientKey] != SendRecipientOutcome.notAttempted,
    );
    if (!hasAttemptedEmailUnit) {
      return recipients;
    }
    return recipients
        .where(
          (recipient) =>
              outcomes[recipient.recipientKey] ==
              SendRecipientOutcome.completed,
        )
        .toList(growable: false);
  }

  void _applyEmailSendUnitResult({
    required ComposerSendProgress progress,
    required List<ComposerRecipient> recipients,
    required _ChatEmailSendUnitResult result,
  }) {
    if (result.recipientStatuses.isEmpty) {
      if (result.succeeded) {
        progress.markCompletedAll(
          recipients.map((recipient) => recipient.recipientKey),
        );
      } else {
        progress.markFailedAll(
          recipients.map((recipient) => recipient.recipientKey),
        );
      }
      return;
    }
    for (final recipient in recipients) {
      final status = result.recipientStatuses[recipient.recipientKey];
      if (status?.isSubmitted == true) {
        progress.markCompleted(recipient.recipientKey);
      } else if (status == FanOutRecipientState.unknown) {
        progress.markUnknown(recipient.recipientKey);
      } else {
        progress.markFailed(recipient.recipientKey);
      }
    }
  }

  void _requirePreparedAttachmentRecipients(
    List<ComposerRecipient> recipients,
    MessageTransport transport,
  ) {
    if (recipients.isEmpty) throw XmppMessageException();
    for (final recipient in recipients) {
      final chat = recipient.target.chat;
      if (chat == null) throw XmppMessageException();
      if (switch ((transport, recipient.intent)) {
        (MessageTransport.email, EmailRecipientIntent(:final sourceChatId)) =>
          sourceChatId == chat.chatId,
        (MessageTransport.xmpp, XmppRecipientIntent(:final chatId)) =>
          chatId == chat.chatId,
        _ => false,
      }) {
        continue;
      }
      throw XmppMessageException();
    }
  }

  bool _acceptEmailSubmission(
    EmailSubmissionResult result,
    Emitter<ChatState> emit,
  ) {
    switch (result) {
      case EmailSubmissionAccepted(:final localPersistenceFailed):
        if (localPersistenceFailed) {
          emit(
            _attachToast(
              state,
              const ChatToast(
                message: ChatMessageKey.emailSubmissionLocalRecordFailed,
                variant: ChatToastVariant.warning,
              ),
            ),
          );
        }
        return true;
      case EmailSubmissionUnknown():
        emit(
          state.copyWith(composerError: ChatMessageKey.emailSubmissionUnknown),
        );
        return false;
      case EmailSubmissionNotSubmitted(:final error):
        emit(
          state.copyWith(
            composerError:
                error is EmailServiceExternalSendingUnavailableException
                ? ChatMessageKey.externalSendingUnavailable
                : ChatMessageKey.chatComposerSendFailed,
          ),
        );
        return false;
    }
  }

  Future<_ChatEmailSendUnitResult> _sendEmailAttachment({
    required PendingAttachment pending,
    required List<PendingAttachment> pendingAttachments,
    required Chat chat,
    required EmailService service,
    required List<ComposerRecipient> recipients,
    required Emitter<ChatState> emit,
    required String? subject,
    required Message? quotedDraft,
    EmailSubmissionSession? sendSession,
    bool retainOnSuccess = false,
    String? htmlCaption,
  }) async {
    _requirePreparedAttachmentRecipients(recipients, MessageTransport.email);
    var current = pending;
    if (current.status != PendingAttachmentStatus.uploading) {
      current = current.copyWith(
        status: PendingAttachmentStatus.uploading,
        clearErrorMessage: true,
      );
      _replacePendingAttachmentInList(pendingAttachments, current);
    }
    var captionText = current.attachment.caption?.trim() ?? '';
    if (captionText.isEmpty && htmlCaption?.trim().isNotEmpty == true) {
      captionText = HtmlContentCodec.toPlainText(htmlCaption!);
    }
    if (_shouldFanOut(recipients, chat)) {
      final syntheticAttachmentReply = service.syntheticEmailReplyEnvelope(
        body: captionText,
        subject: subject,
        quotedDraft: quotedDraft,
      );
      final effectiveSubject = syntheticAttachmentReply?.subject ?? subject;
      final effectiveHtmlCaption =
          syntheticAttachmentReply?.htmlBody ?? htmlCaption;
      final effectiveAttachment = syntheticAttachmentReply == null
          ? current.attachment
          : current.attachment.copyWith(
              caption: syntheticAttachmentReply.body.isEmpty
                  ? null
                  : syntheticAttachmentReply.body,
            );
      final result = await _sendFanOut(
        sendSession: sendSession,
        recipients: recipients,
        attachment: effectiveAttachment,
        htmlCaption: effectiveHtmlCaption,
        subject: effectiveSubject,
        quotedMessage: quotedDraft,
        chat: chat,
        emit: emit,
      );
      if (result.succeeded) {
        _handlePendingAttachmentSuccessInList(
          pendingAttachments,
          current,
          retainOnSuccess: retainOnSuccess,
        );
        return result;
      } else {
        _markPendingAttachmentFailedInList(
          pendingAttachments,
          current.id,
          message:
              state.composerError ?? ChatMessageKey.chatAttachmentSendFailed,
        );
      }
      return result;
    }
    try {
      final submission = await service.sendAttachment(
        sendSession: sendSession,
        chatId: chat.chatId,
        attachment: current.attachment,
        subject: subject,
        htmlCaption: htmlCaption,
        quotedDraft: quotedDraft,
      );
      if (!_acceptEmailSubmission(submission, emit)) {
        _markPendingAttachmentFailedInList(
          pendingAttachments,
          current.id,
          message:
              state.composerError ?? ChatMessageKey.chatAttachmentSendFailed,
        );
        return _ChatEmailSendUnitResult(
          succeeded: false,
          recipientStatuses: {
            for (final recipient in recipients)
              recipient.recipientKey: submission is EmailSubmissionUnknown
                  ? FanOutRecipientState.unknown
                  : FanOutRecipientState.notSubmitted,
          },
        );
      }
      _handlePendingAttachmentSuccessInList(
        pendingAttachments,
        current,
        retainOnSuccess: retainOnSuccess,
      );
      return const _ChatEmailSendUnitResult(succeeded: true);
    } on DeltaChatException catch (error, stackTrace) {
      _log.safeWarning(_attachmentSendFailedLogMessage, error, stackTrace);
      final mappedError = DeltaErrorMapper.resolve(error.message);
      final readableMessage = _chatMessageKeyForMessageError(mappedError);
      _markPendingAttachmentFailedInList(
        pendingAttachments,
        current.id,
        message: readableMessage,
      );
      emit(state.copyWith(composerError: readableMessage));
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.safeWarning(_attachmentSendFailedLogMessage, error, stackTrace);
      _markPendingAttachmentFailedInList(
        pendingAttachments,
        current.id,
        message: ChatMessageKey.chatComposerEmailUnavailable,
      );
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerEmailUnavailable,
        ),
      );
    } on EmailServiceException catch (error, stackTrace) {
      _log.safeWarning(_attachmentSendFailedLogMessage, error, stackTrace);
      _markPendingAttachmentFailedInList(
        pendingAttachments,
        current.id,
        message: ChatMessageKey.chatAttachmentSendFailed,
      );
      emit(
        state.copyWith(composerError: ChatMessageKey.chatAttachmentSendFailed),
      );
    }
    return const _ChatEmailSendUnitResult(succeeded: false);
  }

  Future<ComposerAttachmentStage> _buildCalendarTaskIcsAttachment(
    CalendarTask task,
  ) {
    return stageComposerAttachment(
      source: CalendarTaskAttachmentImportSource(task: task),
      sessionId: uuid.v4(),
      fallbackId: uuid.v4(),
    );
  }

  Future<Attachment> _bundlePendingAttachments({
    required List<PendingAttachment> attachments,
    required String? caption,
  }) async {
    return EmailAttachmentBundler.bundle(
      attachments: attachments.map((pending) => pending.attachment),
      caption: caption,
    );
  }

  Future<List<Attachment>> _bundleEmailAttachmentList({
    required List<Attachment> attachments,
    required String? caption,
  }) async {
    if (attachments.length < _emailAttachmentBundleMinimumCount) {
      return attachments;
    }
    final bundled = await EmailAttachmentBundler.bundle(
      attachments: attachments,
      caption: caption,
    );
    return [bundled];
  }

  Future<bool> _sendQueuedAttachments({
    required Iterable<PendingAttachment> attachments,
    required List<PendingAttachment> pendingAttachments,
    required Chat chat,
    required EmailService service,
    required List<ComposerRecipient> recipients,
    required Emitter<ChatState> emit,
    required String? subject,
    required Message? quotedDraft,
    required EmailSubmissionSession sendSession,
    bool retainOnSuccess = false,
    String? captionForFirstAttachment,
    String? htmlCaptionForFirstAttachment,
    ComposerSendProgress? progress,
    bool hasFollowingEmailUnits = false,
  }) async {
    final orderedAttachments = attachments.toList(growable: false);
    for (var index = 0; index < orderedAttachments.length; index += 1) {
      final unitRecipients = progress == null
          ? recipients
          : _emailRecipientsForNextSendUnit(
              recipients: recipients,
              progress: progress,
            );
      if (unitRecipients.isEmpty) {
        return false;
      }
      final attachment = orderedAttachments[index];
      final shouldApplyCaption =
          captionForFirstAttachment != null && index == 0;
      final shouldApplyHtmlCaption =
          htmlCaptionForFirstAttachment != null && index == 0;
      final pendingWithCaption = shouldApplyCaption
          ? attachment.copyWith(
              attachment: attachment.attachment.copyWith(
                caption: captionForFirstAttachment,
              ),
            )
          : attachment;
      final result = await _sendEmailAttachment(
        sendSession: sendSession,
        pending: pendingWithCaption,
        pendingAttachments: pendingAttachments,
        chat: chat,
        service: service,
        recipients: unitRecipients,
        emit: emit,
        subject: subject,
        quotedDraft: quotedDraft,
        retainOnSuccess: retainOnSuccess,
        htmlCaption: shouldApplyHtmlCaption
            ? htmlCaptionForFirstAttachment
            : null,
      );
      if (progress != null) {
        _applyEmailSendUnitResult(
          progress: progress,
          recipients: unitRecipients,
          result: result,
        );
      }
      if (!result.succeeded) {
        if (progress != null &&
            (hasFollowingEmailUnits || index < orderedAttachments.length - 1)) {
          progress.markNotAttemptedAll(
            _emailRecipientsForNextSendUnit(
              recipients: recipients,
              progress: progress,
            ).map((recipient) => recipient.recipientKey),
          );
        }
        return false;
      }
    }
    return true;
  }

  Future<bool> _sendBundledEmailAttachments({
    required List<PendingAttachment> attachments,
    required List<PendingAttachment> pendingAttachments,
    required Attachment bundledAttachment,
    required Chat chat,
    required EmailService service,
    required List<ComposerRecipient> recipients,
    required Emitter<ChatState> emit,
    required String? subject,
    required Message? quotedDraft,
    required EmailSubmissionSession sendSession,
    bool retainOnSuccess = false,
    String? captionForBundle,
    String? htmlCaptionForBundle,
    ComposerSendProgress? progress,
    bool hasFollowingEmailUnits = false,
  }) async {
    if (attachments.isEmpty) return true;
    try {
      _requirePreparedAttachmentRecipients(recipients, MessageTransport.email);
      _markPendingAttachmentsUploadingInList(pendingAttachments, attachments);
      if (_shouldFanOut(recipients, chat)) {
        final unitRecipients = progress == null
            ? recipients
            : _emailRecipientsForNextSendUnit(
                recipients: recipients,
                progress: progress,
              );
        if (unitRecipients.isEmpty) {
          return false;
        }
        final syntheticAttachmentReply = service.syntheticEmailReplyEnvelope(
          body: captionForBundle ?? '',
          subject: subject,
          quotedDraft: quotedDraft,
        );
        final resolvedAttachment = syntheticAttachmentReply == null
            ? (captionForBundle == null
                  ? bundledAttachment
                  : bundledAttachment.copyWith(caption: captionForBundle))
            : bundledAttachment.copyWith(
                caption: syntheticAttachmentReply.body.isEmpty
                    ? null
                    : syntheticAttachmentReply.body,
              );
        final effectiveSubject = syntheticAttachmentReply?.subject ?? subject;
        final effectiveHtmlCaption =
            syntheticAttachmentReply?.htmlBody ?? htmlCaptionForBundle;
        final result = await _sendFanOut(
          sendSession: sendSession,
          recipients: unitRecipients,
          attachment: resolvedAttachment,
          htmlCaption: effectiveHtmlCaption,
          subject: effectiveSubject,
          quotedMessage: quotedDraft,
          chat: chat,
          emit: emit,
        );
        if (progress != null) {
          _applyEmailSendUnitResult(
            progress: progress,
            recipients: unitRecipients,
            result: result,
          );
        }
        if (result.succeeded) {
          _handleBundledAttachmentSuccessInList(
            pendingAttachments,
            attachments,
            retainOnSuccess: retainOnSuccess,
          );
          return true;
        }
        if (progress != null && hasFollowingEmailUnits) {
          progress.markNotAttemptedAll(
            _emailRecipientsForNextSendUnit(
              recipients: recipients,
              progress: progress,
            ).map((recipient) => recipient.recipientKey),
          );
        }
        _markPendingAttachmentsFailedInList(
          pendingAttachments,
          attachments,
          message:
              state.composerError ?? ChatMessageKey.chatAttachmentSendFailed,
        );
        return false;
      }
      try {
        final submission = await service.sendAttachment(
          sendSession: sendSession,
          chatId: chat.chatId,
          attachment: captionForBundle == null
              ? bundledAttachment
              : bundledAttachment.copyWith(caption: captionForBundle),
          subject: subject,
          htmlCaption: htmlCaptionForBundle,
          quotedDraft: quotedDraft,
        );
        if (submission is EmailSubmissionUnknown && progress != null) {
          for (final recipient in recipients) {
            progress.markUnknown(recipient.recipientKey);
          }
        }
        if (!_acceptEmailSubmission(submission, emit)) {
          _markPendingAttachmentsFailedInList(
            pendingAttachments,
            attachments,
            message:
                state.composerError ?? ChatMessageKey.chatAttachmentSendFailed,
          );
          return false;
        }
        _handleBundledAttachmentSuccessInList(
          pendingAttachments,
          attachments,
          retainOnSuccess: retainOnSuccess,
        );
        return true;
      } on DeltaChatException catch (error, stackTrace) {
        _log.warning(
          _bundledAttachmentSendFailureLogMessage,
          error,
          stackTrace,
        );
        final mappedError = DeltaErrorMapper.resolve(error.message);
        final readableMessage = _chatMessageKeyForMessageError(mappedError);
        _markPendingAttachmentsFailedInList(
          pendingAttachments,
          attachments,
          message: readableMessage,
        );
        emit(state.copyWith(composerError: readableMessage));
      } on EmailProvisioningException catch (error, stackTrace) {
        _log.warning(
          _bundledAttachmentSendFailureLogMessage,
          error,
          stackTrace,
        );
        _markPendingAttachmentsFailedInList(
          pendingAttachments,
          attachments,
          message: ChatMessageKey.chatComposerEmailUnavailable,
        );
        emit(
          state.copyWith(
            composerError: ChatMessageKey.chatComposerEmailUnavailable,
          ),
        );
      } on EmailServiceException catch (error, stackTrace) {
        _log.warning(
          _bundledAttachmentSendFailureLogMessage,
          error,
          stackTrace,
        );
        _markPendingAttachmentsFailedInList(
          pendingAttachments,
          attachments,
          message: ChatMessageKey.chatAttachmentSendFailed,
        );
        emit(
          state.copyWith(
            composerError: ChatMessageKey.chatAttachmentSendFailed,
          ),
        );
      }
    } finally {
      EmailAttachmentBundler.scheduleCleanup(bundledAttachment);
    }
    return false;
  }

  void _handlePendingAttachmentSuccessInList(
    List<PendingAttachment> pendingAttachments,
    PendingAttachment pending, {
    required bool retainOnSuccess,
  }) {
    if (retainOnSuccess) {
      _replacePendingAttachmentInList(
        pendingAttachments,
        pending.copyWith(
          status: PendingAttachmentStatus.queued,
          clearErrorMessage: true,
        ),
      );
      return;
    }
    _removePendingAttachmentFromList(pendingAttachments, pending.id);
  }

  Future<_ChatXmppSendResult> _sendXmppAttachments({
    Draft? draft,
    ComposerSendProgress? progress,
    required Iterable<PendingAttachment> attachments,
    required List<PendingAttachment> pendingAttachments,
    required Chat chat,
    required List<ComposerRecipient> recipients,
    required Emitter<ChatState> emit,
    required String? subject,
    Message? quotedDraft,
    bool saveFailureDraft = true,
    String? caption,
    String? htmlCaption,
    void Function(int partCount)? onPrepared,
    void Function(String messageId)? onLocalMessageStored,
  }) async {
    final orderedAttachments = attachments.toList(growable: false);
    if (orderedAttachments.isEmpty) {
      return const _ChatXmppSendResult(hasFailures: false);
    }
    _requirePreparedAttachmentRecipients(recipients, MessageTransport.xmpp);
    final shouldGroupAttachments = orderedAttachments.length > 1;
    final targetsByChatId = <String, Contact>{};
    final recipientsByChatId = <String, List<ComposerRecipient>>{};
    for (final recipient in recipients) {
      final intent = recipient.intent as XmppRecipientIntent;
      if (!targetsByChatId.containsKey(intent.chatId)) {
        final recipientChat = await _messageService.prepareXmppRecipientChat(
          recipient.target.chat!,
        );
        targetsByChatId[intent.chatId] = Contact.chat(
          chat: recipientChat,
          transport: MessageTransport.xmpp,
        );
      }
      (recipientsByChatId[intent.chatId] ??= []).add(recipient);
    }
    Iterable<ComposerRecipientKey> keysFor(String chatId) =>
        recipientsByChatId[chatId]!.map((recipient) => recipient.recipientKey);

    void markInterrupted(String chatId) {
      for (final key in keysFor(chatId)) {
        progress?.markUnknown(key);
      }
    }

    final attachmentGroupIds = <String, String?>{};
    if (shouldGroupAttachments) {
      for (final entry in targetsByChatId.entries) {
        attachmentGroupIds[entry.key] = uuid.v4();
      }
    }
    Future<void> saveFailedAttachmentDraft({
      required String? storedMessageId,
      required PendingAttachment attachment,
      required Set<String> failedChatIds,
    }) async {
      if (!saveFailureDraft) {
        return;
      }
      if (storedMessageId != null) {
        return;
      }
      final failedRecipients = failedChatIds
          .expand(
            (chatId) =>
                recipientsByChatId[chatId] ?? const <ComposerRecipient>[],
          )
          .toList(growable: false);
      await _saveXmppDraft(
        chat: chat,
        recipients: failedRecipients.isEmpty ? recipients : failedRecipients,
        body: attachment.attachment.caption ?? _emptySignatureValue,
        attachments: [attachment],
        subject: subject,
        quotedDraft: quotedDraft,
        emit: emit,
      );
    }

    final successfulAttachmentCounts = <String, int>{
      for (final chatId in targetsByChatId.keys) chatId: 0,
    };
    final failedChatIds = <String>{};
    final captionedSends = <String, Future<void> Function()>{};
    var reusable = const <XmppAttachmentUpload?>[];
    final selection = [
      for (final pending in orderedAttachments) pending.attachment,
    ];
    final first = selection.first;
    for (final entry in targetsByChatId.entries) {
      final chatId = entry.key;
      if (_isLocalOnlyXmppTarget(chatId: chatId, target: entry.value)) continue;
      final content = _xmppAttachmentContent(
        attachment: caption?.isNotEmpty == true
            ? first.copyWith(caption: caption)
            : first,
        chatId: chatId,
        quotedDraft: quotedDraft,
        htmlCaption: htmlCaption,
      );
      if (!entry.value.chat!.requiresSeparateAttachmentText(
        text: content.attachment.caption,
        html: content.htmlCaption,
        subject: subject,
      )) {
        continue;
      }
      try {
        final prepared = await _messageService.prepareCaptionedOmemoAttachments(
          chatId: chatId,
          caption: content.attachment.caption ?? '',
          draft: draft,
          attachments: selection,
          subject: subject,
          htmlCaption: content.htmlCaption,
          quotedMessage: quotedDraft?.chatId == chatId ? quotedDraft : null,
          reusableUploads: reusable,
          onLocalMessageStored: onLocalMessageStored,
        );
        reusable = prepared.uploads;
        captionedSends[chatId] = prepared.send;
      } on XmppMessageException catch (error) {
        progress?.markFailedAll(keysFor(chatId));
        emit(
          state.copyWith(composerError: _xmppAttachmentFailureMessage(error)),
        );
        return const _ChatXmppSendResult(hasFailures: true);
      }
    }
    onPrepared?.call(
      orderedAttachments.length + (captionedSends.isEmpty ? 0 : 1),
    );
    var hasFailures = false;
    for (final entry in captionedSends.entries) {
      try {
        await entry.value();
        successfulAttachmentCounts[entry.key] = orderedAttachments.length;
        progress?.markCompletedAll(keysFor(entry.key));
      } on XmppAbortedException {
        markInterrupted(entry.key);
        rethrow;
      } on XmppMessageException catch (error) {
        progress?.markFailedAll(keysFor(entry.key));
        failedChatIds.add(entry.key);
        hasFailures = true;
        emit(
          state.copyWith(composerError: _xmppAttachmentFailureMessage(error)),
        );
      }
    }
    for (var index = 0; index < orderedAttachments.length; index += 1) {
      var current = orderedAttachments[index];
      String? storedMessageId;
      final shouldApplyCaption = caption?.isNotEmpty == true && index == 0;
      final updatedAttachment = shouldApplyCaption
          ? current.attachment.copyWith(caption: caption)
          : current.attachment;
      current = current.copyWith(
        attachment: updatedAttachment,
        status: PendingAttachmentStatus.uploading,
        clearErrorMessage: true,
      );
      _replacePendingAttachmentInList(pendingAttachments, current);
      XmppAttachmentUpload? localUpload;
      XmppAttachmentUpload? networkUpload;
      ChatMessageKey? failureMessage;
      var targetFailedThisAttachment = false;
      for (final entry in targetsByChatId.entries) {
        final chatId = entry.key;
        if (failedChatIds.contains(chatId) ||
            successfulAttachmentCounts[chatId] == orderedAttachments.length) {
          continue;
        }
        final target = entry.value;
        final targetIsLocalOnly = _isLocalOnlyXmppTarget(
          chatId: chatId,
          target: target,
        );
        final quotedStanzaId =
            quotedDraft != null && quotedDraft.chatId == chatId
            ? quotedDraft.replyId(
                isGroupChat: target.chat!.type == ChatType.groupChat,
              )
            : null;
        final quote = quotedStanzaId != null && index == 0 ? quotedDraft : null;
        final groupId = attachmentGroupIds[chatId];
        final groupQuotedStanzaId = groupId == null ? null : quotedStanzaId;
        final content = _xmppAttachmentContent(
          attachment: current.attachment,
          chatId: chatId,
          quotedDraft: index == 0 ? quotedDraft : null,
          htmlCaption: shouldApplyCaption ? htmlCaption : null,
        );
        final targetAttachment = content.attachment;
        final targetHtmlCaption = content.htmlCaption;
        try {
          if (targetIsLocalOnly) {
            localUpload = await _messageService.sendLocalOnlyAttachment(
              chatId: chatId,
              attachment: targetAttachment,
              subject: index == 0 ? subject : null,
              quotedMessage: quote,
              groupQuotedStanzaId: groupQuotedStanzaId,
              htmlCaption: targetHtmlCaption,
              transportGroupId: groupId,
              attachmentOrder: index,
              upload: localUpload,
              onLocalMessageStored: (messageId) {
                storedMessageId = messageId;
                onLocalMessageStored?.call(messageId);
              },
            );
          } else {
            String? targetMessageId;
            final uploaded = await _messageService.sendAttachment(
              chatId: chatId,
              subject: index == 0 ? subject : null,
              attachment: targetAttachment,
              quotedMessage: quote,
              groupQuotedStanzaId: groupQuotedStanzaId,
              htmlCaption: targetHtmlCaption,
              transportGroupId: groupId,
              attachmentOrder: index,
              upload: networkUpload,
              onLocalMessageStored: (messageId) {
                targetMessageId = messageId;
                storedMessageId = messageId;
                onLocalMessageStored?.call(messageId);
              },
            );
            if (uploaded == null) {
              final id = targetMessageId;
              final stored = id == null
                  ? null
                  : await _messageService.loadMessageByStanzaId(
                      id,
                      chatId: chatId,
                    );
              throw XmppMessageException(stored?.error);
            }
            networkUpload = uploaded;
          }
          successfulAttachmentCounts[chatId] =
              (successfulAttachmentCounts[chatId] ?? 0) + 1;
          if (successfulAttachmentCounts[chatId] == orderedAttachments.length) {
            progress?.markCompletedAll(keysFor(chatId));
          }
        } on XmppAbortedException {
          markInterrupted(chatId);
          rethrow;
        } on XmppMessageException catch (error, stackTrace) {
          progress?.markFailedAll(keysFor(chatId));
          failedChatIds.add(chatId);
          hasFailures = true;
          targetFailedThisAttachment = true;
          failureMessage ??= _xmppAttachmentFailureMessage(error);
          if (_shouldLogXmppAttachmentFailure(error)) {
            _log.safeWarning(
              _xmppAttachmentSendFailedLogMessage,
              error,
              stackTrace,
            );
          }
        }
      }
      if (targetFailedThisAttachment) {
        final message =
            failureMessage ?? ChatMessageKey.chatAttachmentSendFailed;
        _markPendingAttachmentFailedInList(
          pendingAttachments,
          current.id,
          message: message,
        );
        emit(state.copyWith(composerError: message));
        await saveFailedAttachmentDraft(
          storedMessageId: storedMessageId,
          attachment: current,
          failedChatIds: failedChatIds,
        );
      } else if (failedChatIds.isEmpty) {
        _removePendingAttachmentFromList(pendingAttachments, current.id);
      } else {
        _replacePendingAttachmentInList(
          pendingAttachments,
          current.copyWith(
            status: PendingAttachmentStatus.queued,
            clearErrorMessage: true,
          ),
        );
      }
      if (failedChatIds.length == targetsByChatId.length) {
        break;
      }
    }
    return _ChatXmppSendResult(hasFailures: hasFailures);
  }

  ChatMessageKey _xmppAttachmentFailureMessage(Exception error) {
    if (error is XmppMessageException) {
      final wrapped = error.wrapped;
      if (wrapped is MessageError) {
        return _chatMessageKeyForMessageError(wrapped);
      }
    }
    if (error is XmppUploadUnavailableException ||
        error is XmppUploadNotSupportedException) {
      return ChatMessageKey.chatComposerFileUploadUnavailable;
    }
    if (error is XmppFileTooBigException) {
      return ChatMessageKey.chatAttachmentTooLargeMessageDefault;
    }
    if (error is XmppUploadMisconfiguredException) {
      return ChatMessageKey.messageErrorFileUploadFailure;
    }
    return ChatMessageKey.chatAttachmentSendFailed;
  }

  bool _shouldLogXmppAttachmentFailure(Exception error) =>
      error is! XmppFileTooBigException &&
      error is! XmppUploadUnavailableException &&
      error is! XmppUploadNotSupportedException &&
      error is! XmppUploadMisconfiguredException &&
      error is! XmppMessageException;

  String _messageKey(Message message) => message.stanzaID;

  Future<bool> _isXmppChatBlockedForAutoDownload(Chat chat) async {
    if (chat.spam) return true;
    if (chat.type == ChatType.note) return false;
    final xmppService = _xmppService;
    if (xmppService == null) return false;
    return xmppService.isXmppChatPeerBlocked(chatId: chat.chatId);
  }

  Future<bool> _hasLocalAttachmentFile(FileMetadataData metadata) async {
    final path = metadata.path?.trim();
    if (path == null || path.isEmpty) return false;
    return File(path).exists();
  }

  Future<bool> _needsAttachmentDownload(FileMetadataData metadata) async {
    if (await _hasLocalAttachmentFile(metadata)) {
      return false;
    }
    final urls = metadata.sourceUrls;
    return urls != null && urls.isNotEmpty;
  }

  void _queueAutoDownloadAttachments({
    required List<Message> messages,
    required Map<String, List<String>> attachmentsByMessageId,
    bool force = false,
  }) {
    if (!sessionMode.allowsRemoteActivity) {
      return;
    }
    _autoDownloadQueue = _autoDownloadQueue.then((_) async {
      try {
        await _maybeAutoDownloadAttachments(
          messages: messages,
          attachmentsByMessageId: attachmentsByMessageId,
          force: force,
        );
      } on Exception catch (error, stackTrace) {
        _log.warning('Auto-download queue failed.', error, stackTrace);
      }
    });
  }

  Future<void> _maybeAutoDownloadAttachments({
    required List<Message> messages,
    required Map<String, List<String>> attachmentsByMessageId,
    bool force = false,
  }) async {
    if (messages.isEmpty || attachmentsByMessageId.isEmpty) return;
    final chat = state.chat;
    if (chat == null) return;
    if (!force && (chat.isMessageRequest || chat.spam)) return;
    final messageKeys = <String, List<String>>{};
    final metadataIds = <String>{};
    for (final message in messages) {
      final key = _messageKey(message);
      final ids = attachmentsByMessageId[key];
      if (ids == null || ids.isEmpty) continue;
      messageKeys[key] = ids;
      metadataIds.addAll(ids);
    }
    if (metadataIds.isEmpty) return;
    final metadataList = await _messageService.loadFileMetadataByIds(
      metadataIds,
    );
    final metadataById = <String, FileMetadataData>{
      for (final metadata in metadataList) metadata.id: metadata,
    };
    bool? xmppBlocked;

    for (final message in messages) {
      final key = _messageKey(message);
      final ids = messageKeys[key];
      if (ids == null || ids.isEmpty) continue;

      for (final metadataId in ids) {
        final metadata = metadataById[metadataId];
        if (metadata == null) continue;
        final resolution = resolveAttachmentDownloadResolution(
          chat: chat,
          message: message,
          metadataId: metadataId,
        );
        if (resolution != AttachmentDownloadResolution.attachment) {
          if (!_emailLinkMediaAutoDownloadAllowed(
            chat: chat,
            message: message,
            metadata: metadata,
            force: force,
          )) {
            continue;
          }
        } else if (!force &&
            !allowsAttachmentAutoDownload(
              chat: chat,
              metadata: metadata,
              imagesEnabled: _settingsSnapshot.autoDownloadImages,
              videosEnabled: _settingsSnapshot.autoDownloadVideos,
              documentsEnabled: _settingsSnapshot.autoDownloadDocuments,
              archivesEnabled: _settingsSnapshot.autoDownloadArchives,
              chatBlocked: xmppBlocked ??=
                  await _isXmppChatBlockedForAutoDownload(chat),
              requireKnownSize: false,
              maxBytes: maxAttachmentAutoDownloadBytes,
            )) {
          continue;
        }
        if (!force && _autoDownloadAttemptedMetadataIds.contains(metadataId)) {
          continue;
        }
        if (force && metadata.isHighRiskForAutoDownload) {
          continue;
        }
        if (force &&
            metadata.sizeBytes != null &&
            metadata.sizeBytes! > maxAttachmentAutoDownloadBytes) {
          continue;
        }
        final needsDownload = await _needsAttachmentDownload(metadata);
        if (!needsDownload) continue;
        try {
          if (resolution == AttachmentDownloadResolution.emailLinkMedia &&
              await _chatsService.isEmailContentBlocked(chat, message)) {
            continue;
          }
          if (!force) _autoDownloadAttemptedMetadataIds.add(metadataId);
          await downloadInboundAttachment(
            metadataId: metadataId,
            chatId: message.chatId,
            messageId: message.stanzaID,
            maxBytesOverride: maxAttachmentAutoDownloadBytes,
          );
        } on XmppException catch (error, stackTrace) {
          _log.warning('Auto-download attachment failed.', error, stackTrace);
        }
      }
    }
  }

  bool _emailLinkMediaAutoDownloadAllowed({
    required Chat chat,
    required Message message,
    required FileMetadataData metadata,
    required bool force,
  }) {
    if (!isLinkMediaFileMetadata(metadata.id)) return false;
    if (force) return true;
    if (!metadata.isImage) return false;
    if (message.isEmailBacked && (message.acked || !message.received)) {
      return true;
    }
    return !message.providerSpam &&
        chat.allowsEmailRemoteImages(
          globalEnabled: _settingsSnapshot.autoLoadEmailImages,
        );
  }

  Future<bool> downloadFullEmailMessage(Message message) async {
    final emailService = _emailService;
    if (emailService == null) return false;
    final downloaded = await emailService.requestEmailContentPreparation(
      message,
      priority: EmailContentPreparationPriority.manual,
    );
    if (downloaded && !_isClosing && state.chat?.chatId == message.chatId) {
      add(_ChatEmailFullMessageDownloaded(message.stanzaID));
    }
    return downloaded;
  }

  Future<DeltaMessageRfc822Body?> readOriginalMeetingEmail(
    Message message,
    Iterable<Message> parts,
  ) async {
    final service = _emailService;
    final viewer = state.chat;
    if (service == null || viewer == null || viewer.chatId != _selectedChatId) {
      return null;
    }
    await _timelineActionOwner(viewer, message);
    return service.readOriginalEmailBody(message, parts);
  }

  Future<bool> downloadInboundAttachment({
    required String chatId,
    required String metadataId,
    required String messageId,
    int? maxBytesOverride,
  }) async {
    final xmppService = _xmppService;
    if (xmppService == null) return false;
    final downloadedPath = await xmppService.downloadInboundAttachment(
      metadataId: metadataId,
      messageKey: (chatId: chatId, stanzaId: messageId),
      maxBytesOverride: maxBytesOverride,
    );
    return downloadedPath?.trim().isNotEmpty == true;
  }

  Future<FileMetadataData?> reloadFileMetadata(String metadataId) async {
    return _messageService.loadFileMetadata(metadataId);
  }

  String? get selfJid => _chatsService.myJid;

  List<String> _orderedUniqueAttachmentIds(
    Iterable<MessageAttachmentData> attachments,
  ) {
    final orderedIds = <String>{};
    for (final attachment in attachments) {
      final id = attachment.fileMetadataId;
      if (id.isEmpty) {
        continue;
      }
      orderedIds.add(id);
    }
    return orderedIds.toList(growable: false);
  }

  ({
    Map<String, List<String>> attachmentsByMessageId,
    Map<String, String> groupLeaderByMessageId,
    Map<String, String> groupQuotedReferenceByMessageId,
  })
  _directAttachmentMaps(List<Message> messages) {
    if (messages.isEmpty) {
      return (
        attachmentsByMessageId: const <String, List<String>>{},
        groupLeaderByMessageId: const <String, String>{},
        groupQuotedReferenceByMessageId: const <String, String>{},
      );
    }
    final attachmentByMessageId = <String, List<String>>{};
    for (final message in messages) {
      final fallback = message.fileMetadataID?.trim();
      if (fallback == null || fallback.isEmpty) {
        continue;
      }
      attachmentByMessageId[_messageKey(message)] = [fallback];
    }
    return (
      attachmentsByMessageId: attachmentByMessageId,
      groupLeaderByMessageId: const <String, String>{},
      groupQuotedReferenceByMessageId: const <String, String>{},
    );
  }

  Future<
    ({
      Map<String, List<String>> attachmentsByMessageId,
      Map<String, String> groupLeaderByMessageId,
      Map<String, String> groupQuotedReferenceByMessageId,
    })
  >
  _loadAttachmentMaps(List<Message> messages) async {
    if (messages.isEmpty) {
      return (
        attachmentsByMessageId: const <String, List<String>>{},
        groupLeaderByMessageId: const <String, String>{},
        groupQuotedReferenceByMessageId: const <String, String>{},
      );
    }
    final chatId = messages.first.chatId;
    if (messages.any((message) => message.chatId != chatId)) {
      final byChat = <String, List<Message>>{};
      for (final message in messages) {
        (byChat[message.chatId] ??= []).add(message);
      }
      final groups = await Future.wait(byChat.values.map(_loadAttachmentMaps));
      return (
        attachmentsByMessageId: {
          for (final group in groups) ...group.attachmentsByMessageId,
        },
        groupLeaderByMessageId: {
          for (final group in groups) ...group.groupLeaderByMessageId,
        },
        groupQuotedReferenceByMessageId: {
          for (final group in groups) ...group.groupQuotedReferenceByMessageId,
        },
      );
    }
    final messageIds = <String>[];
    final messageById = <String, Message>{};
    final messageIndex = <String, int>{};
    for (var index = 0; index < messages.length; index += 1) {
      final message = messages[index];
      final id = message.stanzaID;
      if (id.isEmpty) continue;
      messageIds.add(id);
      messageById[id] = message;
      messageIndex[id] = index;
    }
    final attachmentByMessageId = <String, List<String>>{};
    final groupLeaderByMessageId = <String, String>{};
    final groupQuotedReferenceByMessageId = <String, String>{};
    if (messageIds.isNotEmpty) {
      final attachments = await _messageService
          .loadMessageAttachmentsForMessages(messageIds, chatId: chatId);
      for (final entry in attachments.entries) {
        final sorted = entry.value.whereType<MessageAttachmentData>().toList(
          growable: false,
        )..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        attachmentByMessageId[entry.key] = _orderedUniqueAttachmentIds(sorted);
      }

      final grouped = <String, List<MessageAttachmentData>>{};
      for (final entry in attachments.entries) {
        for (final attachment
            in entry.value.whereType<MessageAttachmentData>()) {
          final groupId = attachment.transportGroupId;
          if (groupId == null || groupId.isEmpty) continue;
          grouped.putIfAbsent(groupId, () => []).add(attachment);
        }
      }

      for (final entry in grouped.entries) {
        final groupEntries = entry.value;
        if (groupEntries.isEmpty) continue;
        final messageIdsInGroup = groupEntries
            .map((attachment) => attachment.messageId)
            .toSet();
        if (messageIdsInGroup.any((messageId) {
          final message = messageById[messageId];
          if (message == null) return false;
          if (!message.error.isNone) return true;
          final chat = state.chat;
          return chat != null &&
              message.isStaleUnackedXmppSendAgainCandidate(
                isSelf: _isSelfMessageForSendAgain(message, chat),
                isEmailChat: chat.defaultTransport.isEmail,
                staleBefore: _staleUnackedSendAgainCutoff,
              );
        })) {
          final groupQuotedReference = _attachmentGroupQuotedReference(
            attachments: groupEntries,
            messageById: messageById,
          );
          if (groupQuotedReference != null) {
            for (final messageId in messageIdsInGroup) {
              groupQuotedReferenceByMessageId[messageId] = groupQuotedReference;
            }
          }
          continue;
        }
        final leaderId = _selectGroupLeader(
          attachments: groupEntries,
          messageById: messageById,
          messageIndex: messageIndex,
        );
        if (leaderId == null) continue;
        final groupQuotedReference = _attachmentGroupQuotedReference(
          attachments: groupEntries,
          messageById: messageById,
        );
        if (groupQuotedReference != null) {
          groupQuotedReferenceByMessageId[leaderId] = groupQuotedReference;
        }
        for (final messageId in messageIdsInGroup) {
          groupLeaderByMessageId[messageId] = leaderId;
          if (messageId != leaderId) {
            attachmentByMessageId.remove(messageId);
          }
        }
        final orderedGroup = List<MessageAttachmentData>.from(groupEntries)
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        attachmentByMessageId[leaderId] = _orderedUniqueAttachmentIds(
          orderedGroup,
        );
      }
    }

    for (final message in messages) {
      final key = _messageKey(message);
      final leaderId = groupLeaderByMessageId[key];
      if (leaderId != null && leaderId != key) continue;
      if (attachmentByMessageId.containsKey(key)) continue;
      final fallback = message.fileMetadataID;
      if (fallback != null && fallback.isNotEmpty) {
        attachmentByMessageId[key] = [fallback];
      }
    }
    return (
      attachmentsByMessageId: attachmentByMessageId,
      groupLeaderByMessageId: groupLeaderByMessageId,
      groupQuotedReferenceByMessageId: groupQuotedReferenceByMessageId,
    );
  }

  Future<Set<String>> _snapshotMetadataIdsFor(
    Map<String, List<String>> attachmentsByMessageId,
  ) async {
    if (attachmentsByMessageId.isEmpty) {
      return const <String>{};
    }
    final allIds = <String>{};
    for (final entry in attachmentsByMessageId.values) {
      allIds.addAll(entry);
    }
    if (allIds.isEmpty) {
      return const <String>{};
    }
    final metadataRows = await _messageService.loadFileMetadataByIds(allIds);
    final snapshotIds = <String>{};
    for (final metadata in metadataRows) {
      if (metadata.isCalendarSnapshot) {
        snapshotIds.add(metadata.id);
      }
    }
    return snapshotIds;
  }

  Future<
    ({
      List<Message> messages,
      Map<String, List<String>> attachmentsByMessageId,
      Map<String, String> groupLeaderByMessageId,
    })
  >
  _filterInternalMessages({
    required List<Message> messages,
    required Map<String, List<String>> attachmentsByMessageId,
    required Map<String, String> groupLeaderByMessageId,
  }) async {
    if (messages.isEmpty) {
      return (
        messages: messages,
        attachmentsByMessageId: attachmentsByMessageId,
        groupLeaderByMessageId: groupLeaderByMessageId,
      );
    }
    final snapshotIds = await _snapshotMetadataIdsFor(attachmentsByMessageId);
    final blockedKeys = <String>{};
    for (final entry in attachmentsByMessageId.entries) {
      if (entry.value.any(snapshotIds.contains)) {
        blockedKeys.add(entry.key);
      }
    }
    final filteredMessages = <Message>[];
    if (blockedKeys.isNotEmpty) {
      for (final entry in groupLeaderByMessageId.entries) {
        if (blockedKeys.contains(entry.value)) {
          blockedKeys.add(entry.key);
        }
      }
    }
    for (final message in messages) {
      final key = _messageKey(message);
      if (blockedKeys.contains(key)) {
        continue;
      }
      filteredMessages.add(message);
    }
    if (blockedKeys.isEmpty) {
      return (
        messages: messages,
        attachmentsByMessageId: attachmentsByMessageId,
        groupLeaderByMessageId: groupLeaderByMessageId,
      );
    }
    if (filteredMessages.length == messages.length) {
      return (
        messages: messages,
        attachmentsByMessageId: attachmentsByMessageId,
        groupLeaderByMessageId: groupLeaderByMessageId,
      );
    }
    final retainedKeys = filteredMessages.map(_messageKey).toSet();
    final filteredAttachments = <String, List<String>>{};
    for (final entry in attachmentsByMessageId.entries) {
      if (retainedKeys.contains(entry.key)) {
        filteredAttachments[entry.key] = entry.value;
      }
    }
    final filteredLeaders = <String, String>{};
    for (final entry in groupLeaderByMessageId.entries) {
      if (!retainedKeys.contains(entry.key)) {
        continue;
      }
      final leaderId = entry.value;
      if (!retainedKeys.contains(leaderId)) {
        continue;
      }
      filteredLeaders[entry.key] = leaderId;
    }
    return (
      messages: filteredMessages,
      attachmentsByMessageId: filteredAttachments,
      groupLeaderByMessageId: filteredLeaders,
    );
  }

  String? _selectGroupLeader({
    required Iterable<MessageAttachmentData> attachments,
    required Map<String, Message> messageById,
    required Map<String, int> messageIndex,
  }) {
    final candidates = attachments
        .where((attachment) => messageById.containsKey(attachment.messageId))
        .toList(growable: false);
    if (candidates.isEmpty) return null;
    int compareCandidates(
      MessageAttachmentData left,
      MessageAttachmentData right,
    ) {
      final sortOrder = left.sortOrder.compareTo(right.sortOrder);
      if (sortOrder != 0) {
        return sortOrder;
      }
      final leftIndex = messageIndex[left.messageId] ?? 0;
      final rightIndex = messageIndex[right.messageId] ?? 0;
      return leftIndex.compareTo(rightIndex);
    }

    final ordered = List<MessageAttachmentData>.from(candidates)
      ..sort(compareCandidates);
    final withContent = ordered
        .where((attachment) {
          final message = messageById[attachment.messageId];
          return message != null && _hasRealAttachmentGroupContent(message);
        })
        .toList(growable: false);
    final prioritized = withContent.isNotEmpty ? withContent : ordered;
    return prioritized.first.messageId;
  }

  bool _hasRealAttachmentGroupContent(Message message) {
    final display = ChatSubjectCodec.splitDisplayBody(
      body: message.body,
      subject: message.subject,
    );
    return display.subject?.trim().isNotEmpty == true ||
        display.body.trim().isNotEmpty ||
        message.normalizedHtmlBody?.trim().isNotEmpty == true;
  }

  String? _attachmentGroupQuotedReference({
    required Iterable<MessageAttachmentData> attachments,
    required Map<String, Message> messageById,
  }) {
    for (final attachment in attachments) {
      final value = attachment.groupQuotedReference?.trim();
      if (value != null &&
          value.isNotEmpty &&
          !isLegacyWireMessageReferenceValue(value)) {
        return value;
      }
    }
    for (final attachment in attachments) {
      final message = messageById[attachment.messageId];
      final value = message?.storedReplyId;
      if (value != null &&
          value.isNotEmpty &&
          !isLegacyWireMessageReferenceValue(value)) {
        return value;
      }
    }
    return null;
  }

  List<Message> _messagesWithAttachmentGroupQuoteFallback({
    required List<Message> messages,
    required Map<String, String> groupQuotedReferenceByMessageId,
  }) {
    if (messages.isEmpty || groupQuotedReferenceByMessageId.isEmpty) {
      return messages;
    }
    var changed = false;
    final updated = messages
        .map((message) {
          if (message.storedReplyId?.trim().isNotEmpty == true) {
            return message;
          }
          final messageId = message.stanzaID;
          if (messageId.isEmpty) {
            return message;
          }
          final reference = groupQuotedReferenceByMessageId[messageId];
          if (reference == null) {
            return message;
          }
          changed = true;
          return message.copyWith(replyStanzaId: reference);
        })
        .toList(growable: false);
    return changed ? updated : messages;
  }

  ChatState _attachToast(ChatState base, ChatToast toast) =>
      base.copyWith(toast: toast, toastId: base.toastId + 1);

  bool _recipientSupportsEmailSend({
    required ComposerRecipient recipient,
    required bool forceEmail,
  }) {
    if (recipient.target.supportsEmail) {
      return true;
    }
    final targetChat = recipient.target.chat;
    return forceEmail &&
        targetChat != null &&
        targetChat.supportsEmailOutboundOverrideForDomain(
          addressDomainPart(state.emailSelfJid),
        );
  }

  bool _hasEmailTarget({
    required Chat chat,
    required List<ComposerRecipient> recipients,
    bool forceEmail = false,
  }) {
    if (forceEmail &&
        chat.supportsEmailOutboundOverrideForDomain(
          addressDomainPart(state.emailSelfJid),
        )) {
      return true;
    }
    return recipients.hasEmailRecipients;
  }

  bool _shouldFanOut(List<ComposerRecipient> recipients, Chat chat) =>
      recipients.shouldFanOut(chat);

  ChatMessageKey _chatMessageKeyForMessageError(
    MessageError error,
  ) => switch (error) {
    MessageError.serviceUnavailable =>
      ChatMessageKey.messageErrorServiceUnavailable,
    MessageError.serverNotFound => ChatMessageKey.messageErrorServerNotFound,
    MessageError.serverTimeout => ChatMessageKey.messageErrorServerTimeout,
    MessageError.unknown => ChatMessageKey.messageErrorUnknown,
    MessageError.notEncryptedForDevice =>
      ChatMessageKey.messageErrorNotEncryptedForDevice,
    MessageError.malformedKey => ChatMessageKey.messageErrorMalformedKey,
    MessageError.unknownSPK => ChatMessageKey.messageErrorUnknownSignedPrekey,
    MessageError.noDeviceSession => ChatMessageKey.messageErrorNoDeviceSession,
    MessageError.skippingTooManyKeys =>
      ChatMessageKey.messageErrorSkippingTooManyKeys,
    MessageError.invalidHMAC => ChatMessageKey.messageErrorInvalidHmac,
    MessageError.malformedCiphertext =>
      ChatMessageKey.messageErrorMalformedCiphertext,
    MessageError.noKeyMaterial => ChatMessageKey.messageErrorNoKeyMaterial,
    MessageError.noDecryptionKey => ChatMessageKey.messageErrorNoDecryptionKey,
    MessageError.invalidKEX => ChatMessageKey.messageErrorInvalidKex,
    MessageError.unknownOmemoError => ChatMessageKey.messageErrorUnknownOmemo,
    MessageError.invalidAffixElements =>
      ChatMessageKey.messageErrorInvalidAffixElements,
    MessageError.emptyDeviceList => ChatMessageKey.messageErrorEmptyDeviceList,
    MessageError.omemoUnsupported =>
      ChatMessageKey.messageErrorOmemoUnsupported,
    MessageError.encryptionFailure =>
      ChatMessageKey.messageErrorEncryptionFailure,
    MessageError.invalidEnvelope => ChatMessageKey.messageErrorInvalidEnvelope,
    MessageError.fileDownloadFailure =>
      ChatMessageKey.messageErrorFileDownloadFailure,
    MessageError.fileUploadFailure =>
      ChatMessageKey.messageErrorFileUploadFailure,
    MessageError.fileTooLarge =>
      ChatMessageKey.chatAttachmentTooLargeMessageDefault,
    MessageError.fileDecryptionFailure =>
      ChatMessageKey.messageErrorFileDecryptionFailure,
    MessageError.fileEncryptionFailure =>
      ChatMessageKey.messageErrorFileEncryptionFailure,
    MessageError.plaintextFileInOmemo =>
      ChatMessageKey.messageErrorPlaintextFileInOmemo,
    MessageError.emailSendFailure =>
      ChatMessageKey.messageErrorEmailSendFailure,
    MessageError.emailAttachmentTooLarge =>
      ChatMessageKey.messageErrorEmailAttachmentTooLarge,
    MessageError.emailRecipientRejected =>
      ChatMessageKey.messageErrorEmailRecipientRejected,
    MessageError.emailAuthenticationFailed =>
      ChatMessageKey.messageErrorEmailAuthenticationFailed,
    MessageError.emailBounced => ChatMessageKey.messageErrorEmailBounced,
    MessageError.emailThrottled => ChatMessageKey.messageErrorEmailThrottled,
    MessageError.notDelivered => ChatMessageKey.messageErrorNotDelivered,
    MessageError.omemoOwnDeviceUnavailable =>
      ChatMessageKey.messageErrorOmemoOwnDeviceUnavailable,
    MessageError.omemoRecipientUnavailable =>
      ChatMessageKey.messageErrorOmemoRecipientUnavailable,
    MessageError.omemoRecipientKeyUnavailable =>
      ChatMessageKey.messageErrorOmemoRecipientKeyUnavailable,
    MessageError.omemoUntrustedDevice =>
      ChatMessageKey.messageErrorOmemoUntrustedDevice,
    MessageError.omemoCompromisedDevice =>
      ChatMessageKey.messageErrorOmemoCompromisedDevice,
    _ => ChatMessageKey.messageErrorUnknown,
  };

  ChatMessageKey _chatMessageKeyForFanOutFailure(
    FanOutValidationException error,
  ) => switch (error) {
    FanOutNoRecipientsException() => ChatMessageKey.fanOutErrorNoRecipients,
    FanOutResolveFailedException() => ChatMessageKey.fanOutErrorResolveFailed,
    FanOutTooManyRecipientsException() =>
      ChatMessageKey.fanOutErrorTooManyRecipients,
    FanOutEmptyMessageException() => ChatMessageKey.fanOutErrorEmptyMessage,
  };

  ChatMessageKey _chatMessageKeyForFanOutReportFailure(
    FanOutSendReport report,
  ) {
    final failures = report.statuses.where((status) => status.isFailure);
    if (failures.any(
      (status) =>
          status.error is EmailServiceExternalSendingUnavailableException,
    )) {
      return ChatMessageKey.externalSendingUnavailable;
    }
    if (failures.isNotEmpty &&
        failures.every(
          (status) => status.error is FanOutResolveFailedException,
        )) {
      return ChatMessageKey.fanOutErrorResolveFailed;
    }
    return ChatMessageKey.chatComposerSendFailed;
  }

  String _xmppRecipientText({
    required String body,
    required Message? quotedDraft,
    required String chatId,
  }) {
    if (quotedDraft == null || quotedDraft.chatId == chatId) return body;
    final content = quotedDraft.replyQuoteParts;
    return composeSyntheticReplyBody(
      body: body,
      quotedText: syntheticReplyQuotedText(
        quotedSubject: content.subject,
        quotedBody: content.body,
      ),
    );
  }

  ({Attachment attachment, String? htmlCaption}) _xmppAttachmentContent({
    required Attachment attachment,
    required String chatId,
    required Message? quotedDraft,
    required String? htmlCaption,
  }) {
    if (quotedDraft == null || quotedDraft.chatId == chatId) {
      return (attachment: attachment, htmlCaption: htmlCaption);
    }
    final content = quotedDraft.replyQuoteParts;
    final quotedText = syntheticReplyQuotedText(
      quotedSubject: content.subject,
      quotedBody: content.body,
    );
    final caption = composeSyntheticReplyBody(
      body: attachment.caption ?? '',
      quotedText: quotedText,
    );
    return (
      attachment: attachment.copyWith(caption: caption),
      htmlCaption: syntheticReplyHtmlBody(
        authoredBody: attachment.caption ?? '',
        htmlBody: htmlCaption,
        quotedText: quotedText,
      ),
    );
  }

  Future<_ChatXmppSendResult> _sendXmppFanOut({
    required List<ComposerRecipient> recipients,
    required ComposerSendProgress progress,
    required String body,
    required String? subject,
    required Message? quotedDraft,
  }) async {
    final recipientsByChatId = <String, List<ComposerRecipient>>{};
    for (final recipient in recipients) {
      final intent = recipient.intent;
      if (intent is! XmppRecipientIntent) {
        continue;
      }
      final grouped = recipientsByChatId[intent.chatId];
      if (grouped == null) {
        recipientsByChatId[intent.chatId] = <ComposerRecipient>[recipient];
      } else {
        grouped.add(recipient);
      }
    }
    if (recipients.isNotEmpty && recipientsByChatId.isEmpty) {
      return const _ChatXmppSendResult(hasFailures: true);
    }
    var hasFailures = false;
    MessageError? messageError;
    for (final entry in recipientsByChatId.entries) {
      final chatId = entry.key;
      final recipient = entry.value.first;
      final quote = quotedDraft != null && quotedDraft.chatId == chatId
          ? quotedDraft
          : null;
      final text = _xmppRecipientText(
        body: body,
        quotedDraft: quotedDraft,
        chatId: chatId,
      );
      try {
        if (_isLocalOnlyXmppTarget(chatId: chatId, target: recipient.target)) {
          await _messageService.storeLocalMessage(
            chatId: chatId,
            text: text,
            subject: subject,
            quotedMessage: quote,
          );
        } else {
          await _messageService.prepareXmppRecipientChat(
            recipient.target.chat!,
          );
          await _messageService.submitMessage(
            chatId: chatId,
            text: text,
            subject: subject,
            quotedMessage: quote,
          );
        }
        progress.markCompletedAll(
          entry.value.map((recipient) => recipient.recipientKey),
        );
      } on XmppAbortedException {
        for (final recipient in entry.value) {
          progress.markUnknown(recipient.recipientKey);
        }
        hasFailures = true;
        break;
      } on XmppException catch (error, stackTrace) {
        progress.markFailedAll(
          entry.value.map((recipient) => recipient.recipientKey),
        );
        hasFailures = true;
        if (error.wrapped case final MessageError currentError) {
          messageError ??= currentError;
        }
        _log.safeWarning(_sendMessageFailedLogMessage, error, stackTrace);
      }
    }
    return _ChatXmppSendResult(
      hasFailures: hasFailures,
      messageError: messageError,
    );
  }

  Future<_ChatEmailSendUnitResult> _sendFanOut({
    required List<ComposerRecipient> recipients,
    EmailSubmissionSession? sendSession,
    String? text,
    String? htmlBody,
    Attachment? attachment,
    String? htmlCaption,
    String? subject,
    Message? quotedMessage,
    required Chat chat,
    required Emitter<ChatState> emit,
  }) async {
    final service = _emailService;
    if (service == null || recipients.isEmpty) {
      return const _ChatEmailSendUnitResult(succeeded: false);
    }
    final targets = <EmailRecipientIntent>[];
    for (final recipient in recipients) {
      final intent = recipient.forcedEmailIntent(
        emailDomain: addressDomainPart(state.emailSelfJid),
      );
      if (intent == null) {
        emit(
          state.copyWith(
            composerError: ChatMessageKey.chatComposerEmailRecipientUnavailable,
          ),
        );
        return const _ChatEmailSendUnitResult(succeeded: false);
      }
      targets.add(intent);
    }
    try {
      final report = await service.fanOutSend(
        sendSession: sendSession,
        source: ExistingSendConversation(chat.chatId),
        targets: targets,
        body: text,
        htmlBody: htmlBody,
        attachment: attachment,
        htmlCaption: htmlCaption,
        subject: subject,
        quotedMessage: quotedMessage,
      );
      final reports =
          LinkedHashMap<String, FanOutSendReport>.from(state.fanOutReports)
            ..remove(report.shareId)
            ..[report.shareId] = report;
      emit(
        state.copyWith(
          fanOutReports: reports,
          composerError: !report.allSubmitted
              ? _chatMessageKeyForFanOutReportFailure(report)
              : null,
        ),
      );
      if (report.hasLocalPersistenceFailures) {
        emit(
          _attachToast(
            state,
            const ChatToast(
              message: ChatMessageKey.emailSubmissionLocalRecordFailed,
              variant: ChatToastVariant.warning,
            ),
          ),
        );
      }
      return _ChatEmailSendUnitResult(
        succeeded: report.allSubmitted,
        recipientStatuses: report.statusesByTargetKey(targets),
      );
    } on FanOutValidationException catch (error) {
      final key = _chatMessageKeyForFanOutFailure(error);
      emit(state.copyWith(composerError: key));
      return const _ChatEmailSendUnitResult(succeeded: false);
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.warning('Failed to send fan-out message', error, stackTrace);
      emit(
        state.copyWith(
          composerError: ChatMessageKey.chatComposerEmailUnavailable,
        ),
      );
      return const _ChatEmailSendUnitResult(succeeded: false);
    } on EmailServiceException catch (error, stackTrace) {
      _log.warning('Failed to send fan-out message', error, stackTrace);
      emit(
        state.copyWith(
          composerError:
              error is EmailServiceExternalSendingUnavailableException
              ? ChatMessageKey.externalSendingUnavailable
              : ChatMessageKey.chatComposerSendFailed,
        ),
      );
      return const _ChatEmailSendUnitResult(succeeded: false);
    }
  }

  void _replacePendingAttachmentInList(
    List<PendingAttachment> attachments,
    PendingAttachment replacement,
  ) {
    final index = attachments.indexWhere(
      (pending) => pending.id == replacement.id,
    );
    if (index == -1) {
      attachments.add(replacement);
      return;
    }
    attachments[index] = replacement;
  }

  void _removePendingAttachmentFromList(
    List<PendingAttachment> attachments,
    String attachmentId,
  ) {
    attachments.removeWhere((pending) => pending.id == attachmentId);
  }

  void _removePendingAttachmentsByIdsFromList(
    List<PendingAttachment> attachments,
    Iterable<String> attachmentIds,
  ) {
    final ids = attachmentIds.toSet();
    if (ids.isEmpty) return;
    attachments.removeWhere((pending) => ids.contains(pending.id));
  }

  void _markPendingAttachmentFailedInList(
    List<PendingAttachment> attachments,
    String attachmentId, {
    ChatMessageKey? message,
  }) {
    final index = attachments.indexWhere(
      (pending) => pending.id == attachmentId,
    );
    if (index == -1) {
      return;
    }
    attachments[index] = attachments[index].copyWith(
      status: PendingAttachmentStatus.failed,
      errorMessage: message ?? ChatMessageKey.chatAttachmentSendFailed,
    );
  }

  void _markPendingAttachmentsFailedInList(
    List<PendingAttachment> pendingAttachments,
    Iterable<PendingAttachment> attachments, {
    ChatMessageKey? message,
  }) {
    final ids = attachments.map((attachment) => attachment.id).toSet();
    if (ids.isEmpty) return;
    final resolvedMessage = message ?? ChatMessageKey.chatAttachmentSendFailed;
    for (var index = 0; index < pendingAttachments.length; index += 1) {
      final pending = pendingAttachments[index];
      if (!ids.contains(pending.id)) {
        continue;
      }
      pendingAttachments[index] = pending.copyWith(
        status: PendingAttachmentStatus.failed,
        errorMessage: resolvedMessage,
      );
    }
  }

  void _markPendingAttachmentsUploadingInList(
    List<PendingAttachment> pendingAttachments,
    Iterable<PendingAttachment> attachments,
  ) {
    final ids = attachments.map((attachment) => attachment.id).toSet();
    if (ids.isEmpty) return;
    for (var index = 0; index < pendingAttachments.length; index += 1) {
      final pending = pendingAttachments[index];
      if (!ids.contains(pending.id)) {
        continue;
      }
      final shouldClearError = pending.errorMessage != null;
      if (pending.status == PendingAttachmentStatus.uploading &&
          !shouldClearError) {
        continue;
      }
      pendingAttachments[index] = pending.copyWith(
        status: PendingAttachmentStatus.uploading,
        clearErrorMessage: true,
      );
    }
  }

  void _markPendingAttachmentsPreparingInList(
    List<PendingAttachment> pendingAttachments,
    Iterable<PendingAttachment> attachments, {
    required bool preparing,
  }) {
    final ids = attachments.map((attachment) => attachment.id).toSet();
    if (ids.isEmpty) return;
    for (var index = 0; index < pendingAttachments.length; index += 1) {
      final pending = pendingAttachments[index];
      if (!ids.contains(pending.id) || pending.isPreparing == preparing) {
        continue;
      }
      pendingAttachments[index] = pending.copyWith(isPreparing: preparing);
    }
  }

  void _queuePendingAttachmentsInList(
    List<PendingAttachment> pendingAttachments,
    Iterable<PendingAttachment> attachments,
  ) {
    final ids = attachments.map((attachment) => attachment.id).toSet();
    if (ids.isEmpty) return;
    for (var index = 0; index < pendingAttachments.length; index += 1) {
      final pending = pendingAttachments[index];
      if (!ids.contains(pending.id)) {
        continue;
      }
      final shouldClearError = pending.errorMessage != null;
      if (pending.status == PendingAttachmentStatus.queued &&
          !shouldClearError) {
        continue;
      }
      pendingAttachments[index] = pending.copyWith(
        status: PendingAttachmentStatus.queued,
        clearErrorMessage: true,
      );
    }
  }

  void _handleBundledAttachmentSuccessInList(
    List<PendingAttachment> pendingAttachments,
    Iterable<PendingAttachment> attachments, {
    required bool retainOnSuccess,
  }) {
    if (retainOnSuccess) {
      _queuePendingAttachmentsInList(pendingAttachments, attachments);
      return;
    }
    _removePendingAttachmentsByIdsFromList(
      pendingAttachments,
      attachments.map((attachment) => attachment.id),
    );
  }

  Future<List<PendingAttachment>> _rehydratedPendingAttachments(
    Message message,
  ) async {
    final attachments = await _attachmentsForMessage(message);
    final pendingAttachments = <PendingAttachment>[];
    for (final attachment in attachments) {
      pendingAttachments.add(
        PendingAttachment(
          id: _nextPendingAttachmentId(),
          attachment: attachment,
        ),
      );
    }
    final calendarTask = message.calendarTaskIcsMessage?.task;
    if (calendarTask != null) {
      final staged = await _buildCalendarTaskIcsAttachment(calendarTask);
      final pendingId = _nextPendingAttachmentId();
      pendingAttachments.add(
        PendingAttachment(
          id: pendingId,
          attachment: staged.attachment.copyWith(metadataId: pendingId),
          stagedAttachment: staged.staged,
        ),
      );
    }
    return pendingAttachments;
  }

  Future<void> _saveXmppDraft({
    required Chat chat,
    required List<ComposerRecipient> recipients,
    required String body,
    required Iterable<PendingAttachment> attachments,
    required String? subject,
    required Message? quotedDraft,
    required Emitter<ChatState> emit,
  }) async {
    if (!sessionMode.allowsRemoteActivity || !recipients.canSaveDraft) {
      return;
    }
    final hasAttachments = attachments.isNotEmpty;
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty &&
        subject?.trim().isNotEmpty != true &&
        !hasAttachments &&
        quotedDraft == null) {
      return;
    }
    final draftRecipients = recipients.draftRecipientSelections();
    if (draftRecipients.isEmpty) return;
    final attachmentPayload = attachments
        .map((pending) => pending.attachment)
        .toList();
    final quoteTarget = quotedDraft == null
        ? null
        : await draftQuoteTargetForMessage(quotedDraft);
    if (quotedDraft != null && quoteTarget == null) {
      throw StateError('Draft quote has no exact protocol identity.');
    }
    void reportSaveFailure(Exception error, StackTrace stackTrace) {
      _log.safeFine(_xmppDraftSaveFailedLogMessage, error, stackTrace);
      emit(state.copyWith(composerError: ChatMessageKey.chatDraftSaveFailed));
    }

    try {
      await _messageService.saveDraft(
        id: null,
        recipients: draftRecipients,
        body: trimmedBody,
        subject: subject,
        quotingStanzaId: quoteTarget?.stanzaId,
        quotingOriginId: quoteTarget?.originId,
        quotingMucStanzaId: quoteTarget?.mucStanzaId,
        quotingEmailMessageId: quoteTarget?.emailMessageId,
        quotingEmailAccountJid: quoteTarget?.emailAccountJid,
        quoteSnapshot: quoteTarget?.snapshot,
        attachments: attachmentPayload,
      );
      emit(
        _attachToast(
          state,
          const ChatToast(message: ChatMessageKey.chatDraftSaved),
        ),
      );
    } on XmppException catch (error, stackTrace) {
      reportSaveFailure(error, stackTrace);
    } on ComposerAttachmentStagingException catch (error, stackTrace) {
      reportSaveFailure(error, stackTrace);
    } on FileSystemException catch (error, stackTrace) {
      reportSaveFailure(error, stackTrace);
    } on FormatException catch (error, stackTrace) {
      reportSaveFailure(error, stackTrace);
    } on DraftMutationException catch (error, stackTrace) {
      reportSaveFailure(error, stackTrace);
    }
  }

  Future<List<Attachment>> _attachmentsForMessage(
    Message message, {
    bool includeTransportGroup = true,
    bool requireAll = false,
  }) async {
    final messageId = message.stanzaID;
    final metadataIds = <String>[];
    if (messageId.isNotEmpty) {
      var attachments = await _messageService.loadMessageAttachments(
        messageId,
        chatId: message.chatId,
      );
      if (attachments.isNotEmpty) {
        final transportGroupId = attachments.first.transportGroupId?.trim();
        if (includeTransportGroup &&
            transportGroupId != null &&
            transportGroupId.isNotEmpty) {
          attachments = await _messageService.loadMessageAttachmentsForGroup(
            transportGroupId,
            chatId: message.chatId,
          );
        }
        final ordered = List<MessageAttachmentData>.from(attachments)
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        for (final attachment in ordered) {
          metadataIds.add(attachment.fileMetadataId);
        }
      }
    }
    if (metadataIds.isEmpty) {
      final fallbackId = message.fileMetadataID;
      if (fallbackId != null && fallbackId.isNotEmpty) {
        metadataIds.add(fallbackId);
      }
    }
    return _attachmentsFromMetadataIds(metadataIds, requireAll: requireAll);
  }

  Future<List<Attachment>> _attachmentsFromMetadataIds(
    Iterable<String> metadataIds, {
    bool requireAll = false,
  }) async {
    final orderedIds = <String>{};
    for (final metadataId in metadataIds) {
      final trimmed = metadataId.trim();
      if (trimmed.isEmpty || isLinkMediaFileMetadata(trimmed)) {
        continue;
      }
      orderedIds.add(trimmed);
    }
    if (orderedIds.isEmpty) return const [];
    final resolved = <Attachment>[];
    for (final metadataId in orderedIds) {
      final metadata = await _messageService.loadFileMetadata(metadataId);
      final path = metadata?.path;
      if (metadata == null || path == null || path.isEmpty) {
        if (requireAll) {
          throw FileSystemException(
            'Attachment metadata is unavailable for resend.',
            metadataId,
          );
        }
        continue;
      }
      final file = File(path);
      if (!await file.exists()) {
        if (requireAll) {
          throw FileSystemException(
            'Attachment file is unavailable for resend.',
            path,
          );
        }
        continue;
      }
      final size = metadata.sizeBytes ?? await file.length();
      resolved.add(
        Attachment(
          path: path,
          fileName: metadata.filename,
          sizeBytes: size,
          mimeType: metadata.mimeType,
          width: metadata.width,
          height: metadata.height,
          metadataId: metadata.id,
        ),
      );
    }
    return resolved;
  }

  Future<void> _hydrateShareContexts(
    List<Message> messages,
    Emitter<ChatState> emit,
  ) async {
    final emailService = _emailService;
    if (emailService == null) return;
    final pending = <String, ShareContext>{};
    for (final message in messages) {
      if (message.deltaMsgId == null) continue;
      if (state.shareContexts.containsKey(message.stanzaID)) {
        continue;
      }
      if (_shareContextAttemptedMessageIds.contains(message.stanzaID)) {
        continue;
      }
      final context = await emailService.shareContextForMessage(message);
      if (emit.isDone) {
        return;
      }
      if (!_messageBelongsToCurrentChat(message)) {
        continue;
      }
      _shareContextAttemptedMessageIds.add(message.stanzaID);
      if (context != null) {
        pending[message.stanzaID] = context;
      }
    }
    if (pending.isEmpty) return;
    final contexts = Map<String, ShareContext>.from(state.shareContexts)
      ..addAll(pending);
    if (emit.isDone) return;
    emit(state.copyWith(shareContexts: contexts));
  }

  Future<bool> _resendEmailMessage(
    Message message,
    Emitter<ChatState> emit,
  ) async {
    final chat = state.chat;
    final service = _emailService;
    if (chat == null || service == null) return false;
    final sendSession = await service.beginComposerSend(
      ExistingSendConversation(chat.chatId),
    );
    final resolvedBody = message.plainText;
    final normalizedHtml = message.normalizedHtmlBody;
    final hasBody = resolvedBody.trim().isNotEmpty;
    final attachments = await _attachmentsForMessage(message);
    final hasAttachment = attachments.isNotEmpty;
    if (!hasBody && !hasAttachment && message.subject?.isNotEmpty != true) {
      return false;
    }
    ShareContext? shareContext = state.shareContexts[message.stanzaID];
    shareContext ??= await service.shareContextForMessage(message);
    try {
      final resent = await service.resendMessages(
        sendSession: sendSession,
        chatId: chat.chatId,
        messages: [message],
      );
      if (resent) {
        return true;
      }
      if (message.deltaMsgId == null) return false;
      if (hasAttachment) {
        final caption = hasBody ? resolvedBody : null;
        final bool shouldBundle =
            attachments.length >= _emailAttachmentBundleMinimumCount;
        final bundled = await _bundleEmailAttachmentList(
          attachments: attachments,
          caption: caption,
        );
        if (bundled.isEmpty) {
          return false;
        }
        var allAccepted = true;
        try {
          for (var index = 0; index < bundled.length; index += 1) {
            final attachment = bundled[index];
            final captionedAttachment = index == 0 && caption != null
                ? attachment.copyWith(caption: caption)
                : attachment;
            final messageId = await service.sendAttachment(
              sendSession: sendSession,
              chatId: chat.chatId,
              attachment: captionedAttachment,
              subject: message.subject ?? shareContext?.subject,
              htmlCaption: index == 0 ? normalizedHtml : null,
              quotedStanzaId: message.replyStanzaId,
              forwarded: message.isForwarded,
              forwardedFromJid: message.forwardedFromJid,
              forwardedOriginalSenderLabel:
                  message.forwardedOriginalSenderLabel,
            );
            if (!_acceptEmailSubmission(messageId, emit)) allAccepted = false;
          }
        } finally {
          if (shouldBundle && bundled.isNotEmpty) {
            EmailAttachmentBundler.scheduleCleanup(bundled.first);
          }
        }
        return allAccepted;
      }
      if (hasBody || message.subject?.isNotEmpty == true) {
        final messageId = await service.sendMessage(
          sendSession: sendSession,
          chatId: chat.chatId,
          body: resolvedBody,
          subject: message.subject ?? shareContext?.subject,
          htmlBody: normalizedHtml,
          quotedStanzaId: message.replyStanzaId,
          forwarded: message.isForwarded,
          forwardedFromJid: message.forwardedFromJid,
          forwardedOriginalSenderLabel: message.forwardedOriginalSenderLabel,
        );
        return _acceptEmailSubmission(messageId, emit);
      }
    } on EmailServiceExternalSendingUnavailableException {
      rethrow;
    } on EmailProvisioningAccountUnavailableException {
      rethrow;
    } on DeltaChatException catch (error, stackTrace) {
      _log.warning(_emailResendFailedLogMessage, error, stackTrace);
      final mappedError = DeltaErrorMapper.resolve(error.message);
      emit(
        _attachToast(
          state.copyWith(
            composerError: _chatMessageKeyForMessageError(mappedError),
          ),
          ChatToast(
            message: ChatMessageKey.chatEmailResendFailedDetails,
            variant: ChatToastVariant.destructive,
          ),
        ),
      );
    } on Exception catch (error, stackTrace) {
      _log.warning(_emailResendFailedLogMessage, error, stackTrace);
    }
    return false;
  }
}
