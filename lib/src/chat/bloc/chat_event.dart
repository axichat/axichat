// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'chat_bloc.dart';

sealed class ChatEvent extends Equatable {
  const ChatEvent();
}

final class ChatProviderSpamRequested extends ChatEvent {
  const ChatProviderSpamRequested({
    required this.chatId,
    required this.stanzaId,
    required this.spam,
  });
  final String chatId;
  final String stanzaId;
  final bool spam;
  @override
  List<Object?> get props => [chatId, stanzaId, spam];
}

final class ChatRequestAccepted extends ChatEvent {
  const ChatRequestAccepted({
    required this.chatId,
    this.placement = ChatRequestPlacement.chats,
  });
  final ChatRequestPlacement placement;
  final String chatId;
  @override
  List<Object?> get props => [chatId, placement];
}

final class _ChatEmailTimelineBodiesRequested extends ChatEvent {
  const _ChatEmailTimelineBodiesRequested();

  @override
  List<Object?> get props => const [];
}

final class ChatAxichatInvitePromptDismissed extends ChatEvent {
  const ChatAxichatInvitePromptDismissed({required this.chatId});

  final String chatId;

  @override
  List<Object?> get props => [chatId];
}

final class _OpeningEmailUnreadRequested extends ChatEvent {
  const _OpeningEmailUnreadRequested(this.chat, this.localUnreadCount);
  final Chat chat;
  final int localUnreadCount;
  @override
  List<Object?> get props => [chat, localUnreadCount];
}

final class _ChatUpdated extends ChatEvent {
  const _ChatUpdated(this.chat);

  final Chat? chat;

  @override
  List<Object?> get props => [chat];
}

final class _ChatStarted extends ChatEvent {
  const _ChatStarted();

  @override
  List<Object?> get props => [];
}

final class _ChatMessagesUpdated extends ChatEvent {
  const _ChatMessagesUpdated(
    this.items,
    this.generation, {
    this.awaitPageEnrichment = false,
  });

  final List<Message> items;
  final int generation;
  final bool awaitPageEnrichment;

  @override
  List<Object?> get props => [items, generation, awaitPageEnrichment];
}

final class _ChatReferencedMessagesUpdated extends ChatEvent {
  const _ChatReferencedMessagesUpdated(
    this.messages,
    this.chatId,
    this.generation,
  );
  final List<Message> messages;
  final String chatId;
  final int generation;

  @override
  List<Object?> get props => [messages, chatId, generation];
}

final class _RelatedChatHistoryUpdated extends ChatEvent {
  const _RelatedChatHistoryUpdated(this.items);

  final List<RelatedChatHistoryPreview> items;

  @override
  List<Object?> get props => [items];
}

final class _ExternalEmailAccountsUpdated extends ChatEvent {
  const _ExternalEmailAccountsUpdated();

  @override
  List<Object?> get props => const <Object?>[];
}

final class _LinkedXmppAccountStatusUpdated extends ChatEvent {
  const _LinkedXmppAccountStatusUpdated({
    required this.accountJid,
    required this.status,
    required this.statusChanged,
  });

  final String accountJid;
  final LinkedXmppAccountStatus? status;
  final bool statusChanged;

  @override
  List<Object?> get props => [accountJid, status, statusChanged];
}

final class _ChatMessagePageEnrichmentRequested extends ChatEvent {
  _ChatMessagePageEnrichmentRequested({
    required Iterable<Message> sourceItems,
    required this.generation,
    required this.chatId,
    required this.limit,
    required this.filter,
    required this.pendingUnreadBoundaryCount,
  }) : sourceItems = List<Message>.unmodifiable(sourceItems);

  final List<Message> sourceItems;
  final int generation;
  final String chatId;
  final int limit;
  final MessageTimelineFilter filter;
  final int? pendingUnreadBoundaryCount;

  @override
  List<Object?> get props => [
    sourceItems,
    generation,
    chatId,
    limit,
    filter,
    pendingUnreadBoundaryCount,
  ];
}

final class _ChatPresentationHydrationRequested extends ChatEvent {
  const _ChatPresentationHydrationRequested({
    required this.messageReferenceIds,
    required this.deltaMessageIds,
    required this.missingQuoteIds,
    required this.metadataIds,
    this.renderedMessages = const <Message>[],
    required this.hydrateEmailContent,
    this.allowOffWindowEmailContentHydration = false,
    required this.syncFileMetadata,
  });

  final Set<String> messageReferenceIds;
  final Set<int> deltaMessageIds;
  final Set<String> missingQuoteIds;
  final Set<String> metadataIds;
  final List<Message> renderedMessages;
  final bool hydrateEmailContent;
  final bool allowOffWindowEmailContentHydration;
  final bool syncFileMetadata;

  @override
  List<Object?> get props => [
    messageReferenceIds,
    deltaMessageIds,
    missingQuoteIds,
    metadataIds,
    renderedMessages,
    hydrateEmailContent,
    allowOffWindowEmailContentHydration,
    syncFileMetadata,
  ];
}

final class _ChatEmailContentPreparationUpdated extends ChatEvent {
  const _ChatEmailContentPreparationUpdated(this.snapshot);

  final EmailContentPreparationSnapshot snapshot;

  @override
  List<Object?> get props => [snapshot];
}

final class _ChatEmailOriginalContentUpdated extends ChatEvent {
  const _ChatEmailOriginalContentUpdated(this.snapshot);

  final EmailOriginalContentSnapshot snapshot;

  @override
  List<Object?> get props => [snapshot];
}

final class _ChatEmailFullMessageDownloaded extends ChatEvent {
  const _ChatEmailFullMessageDownloaded(this.messageId);

  final String messageId;

  @override
  List<Object?> get props => [messageId];
}

final class ChatRenderedMessagesHydrationRequested extends ChatEvent {
  ChatRenderedMessagesHydrationRequested(
    Iterable<Message> messages, {
    this.allowOffWindowEmailContentHydration = false,
  }) : messages = List<Message>.unmodifiable(messages);

  final List<Message> messages;
  final bool allowOffWindowEmailContentHydration;

  @override
  List<Object?> get props => [messages, allowOffWindowEmailContentHydration];
}

final class ChatUnreadDividerScrollCompleted extends ChatEvent {
  const ChatUnreadDividerScrollCompleted(this.requestId);

  final int requestId;

  @override
  List<Object?> get props => [requestId];
}

final class ChatUnreadDividerScrollAbandoned extends ChatEvent {
  const ChatUnreadDividerScrollAbandoned(this.requestId);

  final int requestId;

  @override
  List<Object?> get props => [requestId];
}

final class _PinnedMessagesUpdated extends ChatEvent {
  const _PinnedMessagesUpdated({required this.sourceKey, required this.items});

  final String? sourceKey;
  final List<PinnedMessageAggregate> items;

  @override
  List<Object?> get props => [sourceKey, items];
}

final class _PinnedMessagesLoadFailed extends ChatEvent {
  const _PinnedMessagesLoadFailed(this.sourceKey);

  final String? sourceKey;

  @override
  List<Object?> get props => [sourceKey];
}

final class _FileMetadataBatchUpdated extends ChatEvent {
  const _FileMetadataBatchUpdated({required this.metadataById});

  final Map<String, FileMetadataData?> metadataById;

  @override
  List<Object?> get props => [metadataById];
}

final class ChatPinnedMessagesOpened extends ChatEvent {
  const ChatPinnedMessagesOpened();

  @override
  List<Object?> get props => [];
}

final class ChatPinnedMessagesRetryRequested extends ChatEvent {
  const ChatPinnedMessagesRetryRequested();

  @override
  List<Object?> get props => [];
}

final class ChatPinnedMessageNoticeHidden extends ChatEvent {
  const ChatPinnedMessageNoticeHidden();

  @override
  List<Object?> get props => [];
}

final class ChatPinnedMessageSelected extends ChatEvent {
  const ChatPinnedMessageSelected(this.messageStanzaId);

  final String messageStanzaId;

  @override
  List<Object?> get props => [messageStanzaId];
}

final class ChatImportantMessageSelected extends ChatEvent {
  const ChatImportantMessageSelected(
    this.messageReferenceId, {
    this.exactStanzaId = false,
  });

  final String messageReferenceId;
  final bool exactStanzaId;

  @override
  List<Object?> get props => [messageReferenceId, exactStanzaId];
}

final class ChatHistoryJumpCancelled extends ChatEvent {
  const ChatHistoryJumpCancelled();

  @override
  List<Object?> get props => [];
}

final class ChatRoomMembersOpened extends ChatEvent {
  const ChatRoomMembersOpened();

  @override
  List<Object?> get props => [];
}

final class _RoomStateUpdated extends ChatEvent {
  const _RoomStateUpdated(this.roomState);

  final RoomState roomState;

  @override
  List<Object?> get props => [roomState];
}

final class _RosterUpdated extends ChatEvent {
  const _RosterUpdated(this.items);

  final List<RosterItem> items;

  @override
  List<Object?> get props => [items];
}

final class _RoomChatsUpdated extends ChatEvent {
  const _RoomChatsUpdated();

  @override
  List<Object?> get props => [];
}

final class _RoomSelfAvatarUpdated extends ChatEvent {
  const _RoomSelfAvatarUpdated(this.avatar);

  final Avatar? avatar;

  @override
  List<Object?> get props => [avatar];
}

final class _EmailSyncStateChanged extends ChatEvent {
  const _EmailSyncStateChanged(this.state);

  final EmailSyncState state;

  @override
  List<Object?> get props => [state];
}

final class _XmppConnectionStateChanged extends ChatEvent {
  const _XmppConnectionStateChanged(this.state);

  final ConnectionState state;

  @override
  List<Object?> get props => [state];
}

final class ChatSettingsUpdated extends ChatEvent {
  const ChatSettingsUpdated(this.settings);

  final ChatSettingsSnapshot settings;

  @override
  List<Object?> get props => [settings];
}

final class ChatEmailServiceUpdated extends ChatEvent {
  const ChatEmailServiceUpdated(this.emailService);

  final EmailService? emailService;

  @override
  List<Object?> get props => [emailService];
}

final class ChatReadVisibilityChanged extends ChatEvent {
  const ChatReadVisibilityChanged({required this.visible});

  final bool visible;

  @override
  List<Object?> get props => [visible];
}

final class ChatReadThresholdChanged extends ChatEvent {
  const ChatReadThresholdChanged(
    this.messageIds, {
    this.exactEmailMessageIds = const {},
  });

  final List<String> messageIds;
  final Set<String> exactEmailMessageIds;

  @override
  List<Object?> get props => [messageIds, exactEmailMessageIds];
}

final class ChatMessageFocused extends ChatEvent {
  const ChatMessageFocused(this.messageID);

  final String? messageID;

  @override
  List<Object?> get props => [messageID];
}

final class ChatEmailHeadersRequested extends ChatEvent {
  const ChatEmailHeadersRequested(this.message);

  final Message message;

  @override
  List<Object?> get props => [message];
}

final class _ChatEmailOriginalContentRequested extends ChatEvent {
  _ChatEmailOriginalContentRequested(
    Iterable<Message> messages, {
    this.allowOffWindow = false,
  }) : messages = List<Message>.unmodifiable(messages);

  final List<Message> messages;
  final bool allowOffWindow;

  @override
  List<Object?> get props => [messages, allowOffWindow];
}

final class ChatEmailQuotedTextRequested extends ChatEvent {
  const ChatEmailQuotedTextRequested(
    this.message, {
    this.allowOffWindow = false,
  });

  final Message message;
  final bool allowOffWindow;

  @override
  List<Object?> get props => [message, allowOffWindow];
}

final class _ChatEmailQuotedTextBatchRequested extends ChatEvent {
  _ChatEmailQuotedTextBatchRequested(
    Iterable<Message> messages, {
    this.allowOffWindow = false,
  }) : messages = List<Message>.unmodifiable(messages);

  final List<Message> messages;
  final bool allowOffWindow;

  @override
  List<Object?> get props => [messages, allowOffWindow];
}

final class _ChatTypingStopped extends ChatEvent {
  const _ChatTypingStopped();

  @override
  List<Object?> get props => const [];
}

final class ChatTypingStarted extends ChatEvent {
  const ChatTypingStarted();

  @override
  List<Object?> get props => const [];
}

final class _TypingParticipantsUpdated extends ChatEvent {
  const _TypingParticipantsUpdated(this.participants);

  final List<String> participants;

  @override
  List<Object?> get props => [participants];
}

final class ChatSendOutcome {
  ChatSendOutcome._({
    required this.status,
    List<PendingAttachment> pendingAttachments = const <PendingAttachment>[],
    List<ComposerRecipient> incompleteRecipients = const <ComposerRecipient>[],
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const <ComposerRecipientKey, SendRecipientOutcome>{},
    this.resendMayDuplicate = false,
    this.message,
    this.retryContext,
    this.draftCheckpoint,
  }) : pendingAttachments = List.unmodifiable(pendingAttachments),
       incompleteRecipients = List.unmodifiable(incompleteRecipients),
       recipientOutcomes = Map.unmodifiable(recipientOutcomes);

  factory ChatSendOutcome.completed({
    List<PendingAttachment> pendingAttachments = const <PendingAttachment>[],
    DraftSendCheckpoint? draftCheckpoint,
  }) => ChatSendOutcome._(
    status: ComposerSendOutcomeStatus.completed,
    pendingAttachments: pendingAttachments,
    draftCheckpoint: draftCheckpoint,
  );

  factory ChatSendOutcome.blocked({
    required ChatMessageKey message,
    List<PendingAttachment> pendingAttachments = const <PendingAttachment>[],
  }) => ChatSendOutcome._(
    status: ComposerSendOutcomeStatus.blocked,
    pendingAttachments: pendingAttachments,
    message: message,
  );

  factory ChatSendOutcome.incomplete({
    required List<ComposerRecipient> recipients,
    required List<PendingAttachment> pendingAttachments,
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const <ComposerRecipientKey, SendRecipientOutcome>{},
    bool resendMayDuplicate = false,
    ChatMessageKey? message,
    Object? retryContext,
    DraftSendCheckpoint? draftCheckpoint,
  }) => ChatSendOutcome._(
    status: ComposerSendOutcomeStatus.incomplete,
    pendingAttachments: pendingAttachments,
    incompleteRecipients: recipients,
    recipientOutcomes: recipientOutcomes,
    resendMayDuplicate: resendMayDuplicate,
    message: message,
    retryContext: retryContext,
    draftCheckpoint: draftCheckpoint,
  );

  final ComposerSendOutcomeStatus status;
  final List<PendingAttachment> pendingAttachments;
  final List<ComposerRecipient> incompleteRecipients;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;
  final bool resendMayDuplicate;
  final ChatMessageKey? message;
  final Object? retryContext;
  final DraftSendCheckpoint? draftCheckpoint;

  Draft? get remainingDraft => draftCheckpoint?.draft;

  bool get completed => status == ComposerSendOutcomeStatus.completed;
  bool get blocked => status == ComposerSendOutcomeStatus.blocked;
  bool get incomplete => status == ComposerSendOutcomeStatus.incomplete;

  ChatSendOutcome withDraftCheckpoint(
    DraftSendCheckpoint? checkpoint, {
    ChatMessageKey? message,
  }) => ChatSendOutcome._(
    status: status,
    pendingAttachments: pendingAttachments,
    incompleteRecipients: incompleteRecipients,
    recipientOutcomes: recipientOutcomes,
    resendMayDuplicate: resendMayDuplicate,
    message: message ?? this.message,
    retryContext: retryContext,
    draftCheckpoint: checkpoint,
  );
}

final class ChatMessageSent extends ChatEvent {
  ChatMessageSent({
    required this.chatId,
    required this.text,
    required List<ComposerRecipient> recipients,
    required List<PendingAttachment> pendingAttachments,
    this.subject,
    this.quotedDraft,
    this.roomState,
    this.draftId,
    this.draftCausalToken,
    this.completer,
    this.accepted,
  }) : recipients = List.unmodifiable(recipients),
       pendingAttachments = List.unmodifiable(pendingAttachments);

  final String chatId;
  final String text;
  final List<ComposerRecipient> recipients;
  final List<PendingAttachment> pendingAttachments;
  final String? subject;
  final Message? quotedDraft;
  final RoomState? roomState;
  final int? draftId;
  final DraftCausalToken? draftCausalToken;
  final Completer<ChatSendOutcome>? completer;
  final Completer<Draft?>? accepted;

  @override
  List<Object?> get props => [
    chatId,
    text,
    recipients,
    pendingAttachments,
    subject,
    quotedDraft,
    roomState,
    draftId,
    draftCausalToken,
    completer,
    accepted,
  ];
}

final class ChatMuted extends ChatEvent {
  const ChatMuted({required this.chatId, required this.muted});

  final String chatId;
  final bool muted;

  @override
  List<Object?> get props => [chatId, muted];
}

final class ChatNotificationPreviewSettingChanged extends ChatEvent {
  const ChatNotificationPreviewSettingChanged({
    required this.chat,
    required this.setting,
  });

  final Chat chat;
  final NotificationPreviewSetting? setting;

  @override
  List<Object?> get props => [chat, setting];
}

final class ChatNotificationBehaviorChanged extends ChatEvent {
  const ChatNotificationBehaviorChanged({
    required this.chat,
    required this.behavior,
  });

  final Chat chat;
  final ChatNotificationBehavior? behavior;

  @override
  List<Object?> get props => [chat, behavior];
}

final class ChatLoadEarlier extends ChatEvent {
  const ChatLoadEarlier();

  @override
  List<Object?> get props => [];
}

final class ChatAttachmentAutoDownloadToggled extends ChatEvent {
  const ChatAttachmentAutoDownloadToggled({
    required this.chat,
    required this.value,
  });

  final Chat chat;
  final AttachmentAutoDownload? value;

  @override
  List<Object?> get props => [chat, value];
}

final class ChatAttachmentAutoDownloadRequested extends ChatEvent {
  const ChatAttachmentAutoDownloadRequested({
    required this.chatId,
    required this.messageId,
  });

  final String chatId;
  final String messageId;

  @override
  List<Object?> get props => [chatId, messageId];
}

final class ChatResponsivityChanged extends ChatEvent {
  const ChatResponsivityChanged({
    required this.chatId,
    required this.responsive,
  });

  final String chatId;
  final bool? responsive;

  @override
  List<Object?> get props => [chatId, responsive];
}

final class ChatTypingIndicatorsChanged extends ChatEvent {
  const ChatTypingIndicatorsChanged({
    required this.chatId,
    required this.enabled,
  });

  final String chatId;
  final bool? enabled;

  @override
  List<Object?> get props => [chatId, enabled];
}

final class ChatEmailRemoteImagesChanged extends ChatEvent {
  const ChatEmailRemoteImagesChanged({
    required this.chatId,
    required this.enabled,
  });

  final String chatId;
  final bool? enabled;

  @override
  List<Object?> get props => [chatId, enabled];
}

final class ChatEmailReadReceiptsChanged extends ChatEvent {
  const ChatEmailReadReceiptsChanged({
    required this.chatId,
    required this.enabled,
  });

  final String chatId;
  final bool? enabled;

  @override
  List<Object?> get props => [chatId, enabled];
}

final class ChatEmailComposerWatermarkChanged extends ChatEvent {
  const ChatEmailComposerWatermarkChanged({
    required this.chatId,
    required this.enabled,
  });

  final String chatId;
  final bool? enabled;

  @override
  List<Object?> get props => [chatId, enabled];
}

final class ChatEncryptionChanged extends ChatEvent {
  const ChatEncryptionChanged({required this.chatId, required this.protocol});

  final String chatId;

  final EncryptionProtocol protocol;

  @override
  List<Object?> get props => [chatId, protocol];
}

final class ChatRoomBookmarkRetried extends ChatEvent {
  const ChatRoomBookmarkRetried(this.chatId);

  final String chatId;

  @override
  List<Object?> get props => [chatId];
}

final class ChatEncryptionRepaired extends ChatEvent {
  const ChatEncryptionRepaired({required this.messageId});
  final String messageId;

  @override
  List<Object?> get props => [messageId];
}

final class ChatCapabilitiesRequested extends ChatEvent {
  const ChatCapabilitiesRequested({this.forceRefresh = false});

  final bool forceRefresh;

  @override
  List<Object?> get props => [forceRefresh];
}

final class ChatAlertHidden extends ChatEvent {
  const ChatAlertHidden({required this.chatId, this.forever = false});

  final String chatId;
  final bool forever;

  @override
  List<Object?> get props => [chatId, forever];
}

final class ChatContactChanged extends ChatEvent {
  const ChatContactChanged({
    required this.chatId,
    required this.contact,
    required this.failureMessage,
  });

  final String chatId;
  final bool contact;
  final String failureMessage;

  @override
  List<Object?> get props => [chatId, contact, failureMessage];
}

final class ChatContactBannerDismissed extends ChatEvent {
  const ChatContactBannerDismissed({required this.chatId});
  final String chatId;
  @override
  List<Object?> get props => [chatId];
}

final class ChatRecipientEmailChatRequested extends ChatEvent {
  const ChatRecipientEmailChatRequested({
    required this.recipient,
    required this.failureMessage,
    this.completion,
  });

  final Chat recipient;
  final String failureMessage;
  final Completer<bool>? completion;

  @override
  List<Object?> get props => [recipient, failureMessage];
}

final class ChatMessagePinRequested extends ChatEvent {
  const ChatMessagePinRequested({
    required Message this.message,
    required this.pin,
    required this.chat,
    this.roomState,
  }) : missingReference = null;

  const ChatMessagePinRequested.unpinMissing({
    required String this.missingReference,
    required this.chat,
    this.roomState,
  }) : pin = false,
       message = null;

  final Message? message;
  final String? missingReference;
  final bool pin;
  final Chat chat;
  final RoomState? roomState;

  @override
  List<Object?> get props => [message, missingReference, pin, chat, roomState];
}

final class ChatMessageCollectionMembershipChanged extends ChatEvent {
  const ChatMessageCollectionMembershipChanged({
    required this.message,
    required this.collectionId,
    required this.chat,
    required this.active,
  });

  final Message message;
  final String collectionId;
  final Chat chat;
  final bool active;

  @override
  List<Object?> get props => [message, collectionId, chat, active];
}

final class ChatMessageReactionToggled extends ChatEvent {
  const ChatMessageReactionToggled({
    required this.message,
    required this.emoji,
    this.completer,
  });

  final Message message;
  final String emoji;
  final Completer<bool>? completer;

  @override
  List<Object?> get props => [message, emoji, completer];
}

final class ChatMessageForwardRequested extends ChatEvent {
  const ChatMessageForwardRequested({required this.message, this.completer});

  final Message message;
  final Completer<ChatForwardDraft?>? completer;

  @override
  List<Object?> get props => [message, completer];
}

final class ChatForwardDraftConsumed extends ChatEvent {
  const ChatForwardDraftConsumed();

  @override
  List<Object?> get props => const [];
}

final class ChatMessageResendRequested extends ChatEvent {
  const ChatMessageResendRequested({required this.message});

  final Message message;

  @override
  List<Object?> get props => [message];
}

final class ChatMessageEditRequested extends ChatEvent {
  const ChatMessageEditRequested(this.message, {required this.completer});

  final Message message;
  final Completer<
    ({String text, String? subject, List<PendingAttachment> attachments})?
  >
  completer;

  @override
  List<Object?> get props => [message, completer];
}

final class ChatComposerErrorCleared extends ChatEvent {
  const ChatComposerErrorCleared();

  @override
  List<Object?> get props => const [];
}

final class ChatAttachmentPicked extends ChatEvent {
  ChatAttachmentPicked({
    required this.pendingId,
    required this.source,
    required this.composerSessionId,
    required List<ComposerRecipient> recipients,
    required this.chat,
    required this.quotedDraft,
    required this.completer,
  }) : recipients = List.unmodifiable(recipients);

  final String pendingId;
  final AttachmentImportSource source;
  final String composerSessionId;
  final List<ComposerRecipient> recipients;
  final Chat chat;
  final Message? quotedDraft;
  final Completer<PendingAttachment?> completer;

  @override
  List<Object?> get props => [
    pendingId,
    source,
    composerSessionId,
    recipients,
    chat,
    quotedDraft,
    completer,
  ];
}

final class ChatPendingAttachmentMetadataDiscarded extends ChatEvent {
  const ChatPendingAttachmentMetadataDiscarded(this.metadataId);

  final String metadataId;

  @override
  List<Object?> get props => [metadataId];
}

final class ChatAttachmentRetryRequested extends ChatEvent {
  ChatAttachmentRetryRequested({
    required this.attachment,
    required List<ComposerRecipient> recipients,
    required this.chat,
    required this.quotedDraft,
    required this.subject,
    required this.completer,
  }) : recipients = List.unmodifiable(recipients);

  final PendingAttachment attachment;
  final List<ComposerRecipient> recipients;
  final Chat chat;
  final Message? quotedDraft;
  final String? subject;
  final Completer<PendingAttachment?> completer;

  @override
  List<Object?> get props => [
    attachment,
    recipients,
    chat,
    quotedDraft,
    subject,
    completer,
  ];
}

final class ChatDemoPendingAttachmentsRequested extends ChatEvent {
  const ChatDemoPendingAttachmentsRequested({
    required this.chat,
    required this.existingFileNames,
    required this.completer,
  });

  final Chat chat;
  final Set<String> existingFileNames;
  final Completer<List<PendingAttachment>> completer;

  @override
  List<Object?> get props => [chat, existingFileNames, completer];
}

final class ChatInviteRequested extends ChatEvent {
  const ChatInviteRequested(
    this.jid, {
    required this.chat,
    required this.roomState,
    this.reason,
    this.completer,
  });

  final String jid;
  final Chat chat;
  final RoomState? roomState;
  final String? reason;
  final Completer<ChatMessageKey?>? completer;

  @override
  List<Object?> get props => [jid, chat, roomState, reason, completer];
}

final class ChatModerationActionRequested extends ChatEvent {
  const ChatModerationActionRequested({
    required this.occupantId,
    required this.action,
    required this.actionLabel,
    required this.chat,
    required this.roomState,
    this.reason,
    this.completer,
  });

  final String occupantId;
  final MucModerationAction action;
  final String actionLabel;
  final Chat chat;
  final RoomState? roomState;
  final String? reason;
  final Completer<ChatMessageKey?>? completer;

  @override
  List<Object?> get props => [
    occupantId,
    action,
    actionLabel,
    chat,
    roomState,
    reason,
    completer,
  ];
}

final class ChatViewFilterChanged extends ChatEvent {
  const ChatViewFilterChanged({
    required this.filter,
    required this.chatId,
    this.persist = true,
  });

  final MessageTimelineFilter filter;
  final String chatId;
  final bool persist;

  @override
  List<Object?> get props => [filter, chatId, persist];
}

final class ChatInviteRevocationRequested extends ChatEvent {
  const ChatInviteRevocationRequested({
    required this.message,
    required this.completer,
  });

  final Message message;
  final Completer<bool> completer;

  @override
  List<Object?> get props => [message, completer];
}

final class ChatInviteJoinRequested extends ChatEvent {
  const ChatInviteJoinRequested(this.message, {required this.completer});

  final Message message;
  final Completer<bool> completer;

  @override
  List<Object?> get props => [message, completer];
}

final class ChatLeaveRoomRequested extends ChatEvent {
  const ChatLeaveRoomRequested({required this.chatId, this.completer});

  final String chatId;
  final Completer<void>? completer;

  @override
  List<Object?> get props => [chatId, completer];
}

final class ChatDestroyRoomRequested extends ChatEvent {
  const ChatDestroyRoomRequested({required this.chatId, this.completer});

  final String chatId;
  final Completer<void>? completer;

  @override
  List<Object?> get props => [chatId, completer];
}

final class ChatNicknameChangeRequested extends ChatEvent {
  const ChatNicknameChangeRequested({
    required this.chatId,
    required this.nickname,
    this.completer,
  });

  final String chatId;
  final String nickname;
  final Completer<ChatMessageKey?>? completer;

  @override
  List<Object?> get props => [chatId, nickname, completer];
}

final class ChatRoomAvatarChangeRequested extends ChatEvent {
  const ChatRoomAvatarChangeRequested({
    required this.avatar,
    required this.chat,
    required this.roomState,
    this.completer,
  });

  final AvatarUploadPayload avatar;
  final Chat chat;
  final RoomState roomState;
  final Completer<ChatMessageKey?>? completer;

  @override
  List<Object?> get props => [avatar.hash, chat, roomState, completer];
}

final class ChatContactRenameRequested extends ChatEvent {
  const ChatContactRenameRequested(
    this.displayName, {
    required this.chat,
    required this.successMessage,
    required this.failureMessage,
    this.completer,
  });

  final String displayName;
  final Chat chat;
  final String successMessage;
  final String failureMessage;
  final Completer<bool>? completer;

  @override
  List<Object?> get props => [
    displayName,
    chat,
    successMessage,
    failureMessage,
    completer,
  ];
}

final class _ChatEncryptionDevicesUpdated extends ChatEvent {
  const _ChatEncryptionDevicesUpdated(this.devices);
  final LegacyOmemoDevices devices;
  @override
  List<Object?> get props => [devices];
}

final class _ChatEncryptionFailed extends ChatEvent {
  const _ChatEncryptionFailed(this.failure);
  final LegacyOmemoFailure failure;
  @override
  List<Object?> get props => [failure];
}
