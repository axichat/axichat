// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'chat_bloc.dart';

enum ChatCollectionActionFailureReason { unsupported, updateFailed }

enum ChatPinnedMessagesStatus {
  idle,
  loading,
  loaded,
  hydrating,
  failure;

  bool get hasSnapshot => this == loaded || this == hydrating;

  bool get showsPanelLoading => this == loading;

  bool get isHydrating => this == hydrating;

  bool get canAutoLoadOnOpen => this == idle;

  bool get canRetry => this == failure;
}

enum ChatHistoryPaginationSourceState {
  unavailable,
  temporarilyUnavailable,
  available,
  loading,
  exhausted;

  bool get canAttempt => this == available;
}

enum ChatInitialUnreadBootstrapStatus {
  idle,
  loading,
  ready,
  exhausted;

  bool get isLoading => this == loading;
}

enum ChatEncryptionControlAvailability {
  hidden,
  readOnly,
  configurable;

  bool get isVisible => this != hidden;

  bool get canConfigure => this == configurable;
}

final class ChatPinnedMessageNotice extends Equatable
    implements Comparable<ChatPinnedMessageNotice> {
  const ChatPinnedMessageNotice({
    required this.messageStanzaId,
    required this.chatId,
    required this.pinnedAt,
  });

  final String messageStanzaId;
  final String chatId;
  final DateTime pinnedAt;

  bool isAfter(ChatPinnedMessageNotice other) => compareTo(other) > 0;

  @override
  int compareTo(ChatPinnedMessageNotice other) {
    final timestampOrder = pinnedAt.compareTo(other.pinnedAt);
    if (timestampOrder != 0) {
      return timestampOrder;
    }
    final messageOrder = messageStanzaId.compareTo(other.messageStanzaId);
    if (messageOrder != 0) {
      return messageOrder;
    }
    return chatId.compareTo(other.chatId);
  }

  @override
  List<Object?> get props => [messageStanzaId, chatId, pinnedAt];
}

final class ChatForwardDraft extends Equatable {
  const ChatForwardDraft({required this.sources});

  final List<ChatForwardDraftSource> sources;

  List<DraftForwardedBlock> get forwardedBlocks => sources
      .map(
        (source) => DraftForwardedBlock(
          blockId: uuid.v4(),
          sourceMessageId: source.sourceMessageId,
          senderJid: source.senderJid,
          senderLabel: source.resolvedSenderLabel,
          timestamp: source.timestamp,
          originalSubject: source.originalSubject,
          originalPlainText: source.originalPlainTextBody,
          originalHtml: source.originalHtmlBody,
          quotedContext: source.quotedContext,
        ),
      )
      .toList(growable: false);

  List<String> get attachmentMetadataIds {
    final ids = <String>{};
    for (final source in sources) {
      for (final id in source.attachmentMetadataIds) {
        final trimmed = id.trim();
        if (trimmed.isEmpty) {
          continue;
        }
        ids.add(trimmed);
      }
    }
    return ids.toList(growable: false);
  }

  @override
  List<Object?> get props => [sources];
}

final class ChatForwardDraftSource extends Equatable {
  const ChatForwardDraftSource({
    required this.sourceMessageId,
    required this.senderJid,
    required this.resolvedSenderLabel,
    required this.timestamp,
    required this.originalSubject,
    required this.originalPlainTextBody,
    required this.originalHtmlBody,
    required this.attachmentMetadataIds,
    this.quotedContext,
  });

  final String sourceMessageId;
  final String senderJid;
  final String resolvedSenderLabel;
  final DateTime? timestamp;
  final String? originalSubject;
  final String originalPlainTextBody;
  final String? originalHtmlBody;
  final List<String> attachmentMetadataIds;
  final DraftForwardedQuoteContext? quotedContext;

  @override
  List<Object?> get props => [
    sourceMessageId,
    senderJid,
    resolvedSenderLabel,
    timestamp,
    originalSubject,
    originalPlainTextBody,
    originalHtmlBody,
    attachmentMetadataIds,
    quotedContext,
  ];
}

sealed class ChatCollectionActionState extends Equatable {
  const ChatCollectionActionState();
}

final class ChatCollectionActionIdle extends ChatCollectionActionState {
  const ChatCollectionActionIdle();

  @override
  List<Object?> get props => const [];
}

final class ChatCollectionActionLoading extends ChatCollectionActionState {
  const ChatCollectionActionLoading({
    required this.collectionId,
    required this.messageReferenceId,
    required this.active,
  });

  final String collectionId;
  final String messageReferenceId;
  final bool active;

  @override
  List<Object?> get props => [collectionId, messageReferenceId, active];
}

final class ChatCollectionActionSuccess extends ChatCollectionActionState {
  const ChatCollectionActionSuccess({
    required this.collectionId,
    required this.messageReferenceId,
    required this.active,
  });

  final String collectionId;
  final String messageReferenceId;
  final bool active;

  @override
  List<Object?> get props => [collectionId, messageReferenceId, active];
}

final class ChatCollectionActionFailure extends ChatCollectionActionState {
  const ChatCollectionActionFailure({
    required this.collectionId,
    required this.messageReferenceId,
    required this.active,
    required this.reason,
  });

  final String collectionId;
  final String messageReferenceId;
  final bool active;
  final ChatCollectionActionFailureReason reason;

  @override
  List<Object?> get props => [collectionId, messageReferenceId, active, reason];
}

@Freezed(toJson: false, fromJson: false)
abstract class ChatState with _$ChatState {
  const factory ChatState({
    required List<Message> items,
    @Default(ChatSessionMode.live) ChatSessionMode sessionMode,
    @Default(false) bool messagesLoaded,
    @Default(<String, List<String>>{})
    Map<String, List<String>> attachmentMetadataIdsByMessageId,
    @Default(<String, String>{})
    Map<String, String> attachmentGroupLeaderByMessageId,
    @Default(<PinnedMessageItem>[]) List<PinnedMessageItem> pinnedMessages,
    @Default(<RelatedChatHistoryPreview>[])
    List<RelatedChatHistoryPreview> relatedChatHistory,
    @Default(ChatPinnedMessagesStatus.idle)
    ChatPinnedMessagesStatus pinnedMessagesStatus,
    ChatPinnedMessageNotice? latestPinnedMessageNotice,
    DateTime? lastSeenPinnedMessageAt,
    @Default(<String, Message>{}) Map<String, Message> quotedMessagesById,
    Chat? chat,
    RoomState? roomState,
    @Default(<RoomMemberSection>[]) List<RoomMemberSection> roomMemberSections,
    Message? focused,
    @Default(false) bool typing,
    @Default(<String>[]) List<String> typingParticipants,
    @Default(true) bool showAlert,
    @Default(false) bool hasMoreLocalMessages,
    @Default(RequestStatus.none) RequestStatus loadEarlierStatus,
    @Default(ChatHistoryPaginationSourceState.unavailable)
    ChatHistoryPaginationSourceState emailHistoryPaginationState,
    @Default(ChatHistoryPaginationSourceState.unavailable)
    ChatHistoryPaginationSourceState xmppHistoryPaginationState,
    @Default(MessageTimelineFilter.allWithContact)
    MessageTimelineFilter viewFilter,
    @Default(<String, FanOutSendReport>{})
    Map<String, FanOutSendReport> fanOutReports,
    @Default(<String, FanOutDraft>{}) Map<String, FanOutDraft> fanOutDrafts,
    @Default(<String, ShareContext>{}) Map<String, ShareContext> shareContexts,
    @Default(_emptyShareReplies) Map<String, List<Chat>> shareReplies,
    @Default(<String>{}) Set<String> resendLoadingMessageIds,
    @Default(<int, String>{}) Map<int, String> emailRawHeadersByDeltaId,
    @Default(<int>{}) Set<int> emailRawHeadersLoading,
    @Default(<int>{}) Set<int> emailRawHeadersUnavailable,
    @Default(<int, String>{}) Map<int, String> emailFullHtmlByDeltaId,
    @Default(<int>{}) Set<int> emailFullHtmlLoading,
    @Default(<int>{}) Set<int> emailFullHtmlUnavailable,
    @Default(<int>{}) Set<int> emailFullMessageLoading,
    @Default(0) int emailContentPreparationRevision,
    @Default(<String, EmailTimelineBody>{})
    Map<String, EmailTimelineBody> emailTimelineBodies,
    @Default(<int, String>{}) Map<int, String> emailQuotedTextByDeltaId,
    @Default(<int>{}) Set<int> emailQuotedTextLoading,
    @Default(<int>{}) Set<int> emailQuotedTextUnavailable,
    @Default(<String, FileMetadataData?>{})
    Map<String, FileMetadataData?> fileMetadataById,
    ChatMessageKey? composerError,
    @Default(RequestStatus.none) RequestStatus composerSendStatus,
    @Default(0) int composerHydrationId,
    String? composerHydrationText,
    String? emailSubject,
    @Default(true) bool emailSubjectAutofillEligible,
    @Default(false) bool emailSubjectAutofilled,
    @Default(EmailSyncState.ready()) EmailSyncState emailSyncState,
    ExternalEmailAccountSummary? externalEmailAccount,
    @Default(mox.XmppConnectionState.notConnected)
    mox.XmppConnectionState xmppConnectionState,
    String? unreadBoundaryMessageId,
    @Default(ChatInitialUnreadBootstrapStatus.idle)
    ChatInitialUnreadBootstrapStatus initialUnreadBootstrapStatus,
    XmppPeerCapabilities? xmppCapabilities,
    @Default(false) bool xmppOmemoReady,
    @Default(false) bool emailServiceAvailable,
    @Default(EmailSendingAvailability.unavailable)
    EmailSendingAvailability emailSendingAvailability,
    String? emailSelfJid,
    @Default(RequestStatus.none) RequestStatus chatEncryptionStatus,
    LegacyOmemoDevices? encryptionDevices,
    LegacyOmemoFailure? encryptionFailure,
    String? encryptionRepairMessageId,
    @Default(false) bool canAddContact,
    @Default(RequestStatus.none) RequestStatus axichatInvitePromptStatus,
    @Default(RequestStatus.none) RequestStatus contactAddStatus,
    @Default(false) bool canReportSpam,
    @Default(false) bool canManageBlock,
    String? openChatJid,
    @Default(0) int openChatRequestId,
    String? scrollTargetMessageId,
    @Default(0) int scrollTargetRequestId,
    ChatForwardDraft? pendingForwardDraft,
    ChatToast? toast,
    @Default(0) int toastId,
    @Default(RequestStatus.none) RequestStatus roomAvatarUpdateStatus,
    @Default(<ChatSettingId, RequestStatus>{})
    Map<ChatSettingId, RequestStatus> chatSettingStatuses,
    @Default(ChatCollectionActionIdle())
    ChatCollectionActionState collectionActionState,
  }) = _ChatState;
}

extension ChatStateEmailSending on ChatState {
  bool get emailChatSendingAvailable =>
      emailSendingAvailability == EmailSendingAvailability.available;
}

extension ChatStateAxichatInvitation on ChatState {
  bool get canInviteToAxichat {
    final chat = this.chat;
    if (chat == null ||
        !sessionMode.allowsRemoteActivity ||
        chat.type != ChatType.chat ||
        chat.spam ||
        chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread ||
        chat.isAxiImServerAnnouncementThread) {
      return false;
    }
    final accountJid = validatedBareAddress(chat.accountJid);
    final peerJid = validatedBareAddress(chat.peerJid);
    if (accountJid == null ||
        peerJid == null ||
        addressLocalPart(accountJid)?.isNotEmpty != true ||
        addressLocalPart(peerJid)?.isNotEmpty != true ||
        !sameFullAddress(accountJid, chat.accountJid) ||
        !sameFullAddress(peerJid, chat.peerJid)) {
      return false;
    }
    return !peerJid.isAxiJid && !sameBareAddress(accountJid, peerJid);
  }

  bool get showAxichatInvitePrompt =>
      canInviteToAxichat && chat?.invitePromptDismissed == false;
}

extension ChatStateHistoryPagination on ChatState {
  bool get canLoadEarlier {
    return messagesLoaded &&
        !loadEarlierStatus.isLoading &&
        (hasMoreLocalMessages || xmppHistoryPaginationState.canAttempt);
  }
}

extension ChatStateEncryptionPolicy on ChatState {
  Set<EncryptionProtocol> get selectableEncryptionProtocols {
    final currentChat = chat;
    if (currentChat == null ||
        !currentChat.defaultTransport.isXmpp ||
        currentChat.type != ChatType.chat ||
        currentChat.isAxichatWelcomeThread ||
        currentChat.accountJid == null ||
        currentChat.peerJid == null) {
      return const <EncryptionProtocol>{};
    }
    final protocols = <EncryptionProtocol>{EncryptionProtocol.none};
    if (xmppOmemoReady) protocols.add(EncryptionProtocol.omemo);
    return Set<EncryptionProtocol>.unmodifiable(protocols);
  }

  ChatEncryptionControlAvailability get encryptionControlAvailability {
    final currentChat = chat;
    if (currentChat == null ||
        !currentChat.defaultTransport.isXmpp ||
        currentChat.type != ChatType.chat ||
        currentChat.isAxichatWelcomeThread) {
      return ChatEncryptionControlAvailability.hidden;
    }
    return selectableEncryptionProtocols.any(
          (protocol) => protocol != currentChat.encryptionProtocol,
        )
        ? ChatEncryptionControlAvailability.configurable
        : ChatEncryptionControlAvailability.readOnly;
  }

  bool canSelectEncryptionProtocol(EncryptionProtocol protocol) {
    return encryptionControlAvailability.canConfigure &&
        selectableEncryptionProtocols.contains(protocol);
  }
}

extension ChatStatePinnedMessageNoticeVisibility on ChatState {
  bool get showPinnedMessageBanner {
    final latest = latestPinnedMessageNotice;
    if (latest == null) {
      return false;
    }
    final seenAt = lastSeenPinnedMessageAt;
    return seenAt == null || latest.pinnedAt.isAfter(seenAt);
  }
}

extension ChatStateSettingsSync on ChatState {
  MessageTransport activeTransportForSend(Chat chat, {Message? quotedMessage}) {
    final replyTransport = quotedMessage?.replyTransportOverride;
    if (replyTransport != null) {
      return replyTransport;
    }
    return chat.defaultTransport;
  }

  bool get canReplyByEmail {
    final currentChat = chat;
    return emailServiceAvailable &&
        currentChat != null &&
        currentChat.supportsEmailOutboundOverrideForDomain(
          addressDomainPart(emailSelfJid),
        );
  }

  bool forceEmailForSend(
    Chat chat, {
    Message? quotedMessage,
    List<ComposerRecipient> recipients = const [],
  }) {
    if (!canReplyByEmail) return false;
    final replyTransport = quotedMessage?.replyTransportOverride;
    if (replyTransport != null) return replyTransport.isEmail;
    for (final recipient in recipients.includedRecipients) {
      if (recipient.target.matchesChatId(chat.chatId)) {
        return recipient.target.configuredTransport?.isEmail == true;
      }
    }
    return chat.defaultTransport.isEmail;
  }

  ({
    List<ComposerRecipient> emailRecipients,
    List<ComposerRecipient> xmppRecipients,
  })
  recipientsForSend({
    required Chat chat,
    required List<ComposerRecipient> recipients,
    Message? quotedMessage,
  }) {
    final includedRecipients = recipients.includedRecipients.map((recipient) {
      if (!recipient.target.matchesChatId(chat.chatId)) return recipient;
      final transport =
          quotedMessage?.replyTransportOverride ??
          recipient.target.configuredTransport;
      if (transport == null) throw XmppMessageException();
      return recipient.withTarget(
        Contact.chat(
          chat: chat,
          shareSignatureEnabled: recipient.target.shareSignatureEnabled,
          transport: transport,
        ),
      );
    });
    return (
      emailRecipients: includedRecipients.emailRecipients,
      xmppRecipients: includedRecipients.xmppRecipients,
    );
  }

  List<DraftRecipientSelection> draftRecipientsForSend({
    required Chat chat,
    required List<ComposerRecipient> recipients,
    Message? quotedMessage,
  }) {
    final emailKeys = recipientsForSend(
      chat: chat,
      recipients: recipients,
      quotedMessage: quotedMessage,
    ).emailRecipients.map((recipient) => recipient.recipientKey).toSet();
    return recipients.map((recipient) {
      if (!emailKeys.contains(recipient.recipientKey)) return recipient;
      final target = recipient.target;
      final targetChat = target.chat;
      return recipient.withTarget(
        targetChat == null
            ? target.withTransport(MessageTransport.email)
            : Contact.chat(
                chat: targetChat,
                shareSignatureEnabled: target.shareSignatureEnabled,
                transport: MessageTransport.email,
              ),
      );
    }).draftRecipientSelections();
  }

  bool isChatSettingLoading(ChatSettingId settingId) {
    return chatSettingStatuses[settingId]?.isLoading ?? false;
  }

  ChatState markChatSettingLoading(ChatSettingId settingId) {
    final statuses = Map<ChatSettingId, RequestStatus>.from(chatSettingStatuses)
      ..[settingId] = RequestStatus.loading;
    return copyWith(
      chatSettingStatuses: Map<ChatSettingId, RequestStatus>.unmodifiable(
        statuses,
      ),
    );
  }

  ChatState clearChatSettingLoading(ChatSettingId settingId) {
    final statuses = Map<ChatSettingId, RequestStatus>.from(chatSettingStatuses)
      ..remove(settingId);
    return copyWith(
      chatSettingStatuses: Map<ChatSettingId, RequestStatus>.unmodifiable(
        statuses,
      ),
    );
  }

  ChatState markChatSettingFailed(ChatSettingId settingId) => copyWith(
    chatSettingStatuses: Map<ChatSettingId, RequestStatus>.unmodifiable({
      ...chatSettingStatuses,
      settingId: RequestStatus.failure,
    }),
  );
}

extension ChatStateResendLoading on ChatState {
  bool canResendMessage(Message message) {
    final currentChat = chat;
    if (currentChat == null ||
        message.chatId != currentChat.chatId ||
        !sessionMode.allowsRemoteActivity) {
      return false;
    }
    return message.isEmailBacked
        ? emailChatSendingAvailable
        : currentChat.defaultTransport.isXmpp;
  }

  bool isMessageResendLoading(String stanzaId) {
    final trimmedStanzaId = stanzaId.trim();
    return trimmedStanzaId.isNotEmpty &&
        resendLoadingMessageIds.contains(trimmedStanzaId);
  }

  ChatState markMessageResendLoading(String stanzaId) {
    final trimmedStanzaId = stanzaId.trim();
    if (trimmedStanzaId.isEmpty ||
        resendLoadingMessageIds.contains(trimmedStanzaId)) {
      return this;
    }
    return copyWith(
      resendLoadingMessageIds: Set<String>.unmodifiable(<String>{
        ...resendLoadingMessageIds,
        trimmedStanzaId,
      }),
    );
  }

  ChatState clearMessageResendLoading(String stanzaId) {
    final trimmedStanzaId = stanzaId.trim();
    if (trimmedStanzaId.isEmpty ||
        !resendLoadingMessageIds.contains(trimmedStanzaId)) {
      return this;
    }
    return copyWith(
      resendLoadingMessageIds: Set<String>.unmodifiable(
        Set<String>.from(resendLoadingMessageIds)..remove(trimmedStanzaId),
      ),
    );
  }
}

extension ChatStateEncryption on ChatState {
  bool isUnexpectedPlaintext(Message message) {
    final currentChat = chat;
    return currentChat != null &&
        message.chatId == currentChat.chatId &&
        currentChat.defaultTransport.isXmpp &&
        currentChat.encryptionProtocol.isNotNone &&
        !message.isEmailBacked &&
        message.encryptionProtocol.isNone;
  }

  bool isMessageVerified(Message message) {
    final devices = encryptionDevices;
    final currentChat = chat;
    final id = message.deviceID;
    final fingerprint = message.omemoFingerprint;
    if (devices == null ||
        currentChat == null ||
        id == null ||
        fingerprint == null ||
        message.chatId != currentChat.chatId ||
        currentChat.accountJid != devices.accountJid ||
        currentChat.peerJid != devices.peerJid ||
        !currentChat.defaultTransport.isXmpp) {
      return false;
    }
    return devices.isVerified(
      senderJid: message.senderJid,
      deviceId: id,
      fingerprint: fingerprint,
    );
  }

  bool canRepairMessageEncryption(Message message) =>
      sessionMode.allowsRemoteActivity &&
      message.chatId == chat?.chatId &&
      message.error == MessageError.omemoSessionRepairRequired &&
      message.deviceID != null;

  bool canRetryFailedEncryptionMessage(Message message) =>
      canResendMessage(message) &&
      message.senderJid == chat?.accountJid &&
      message.error == MessageError.omemoRecipientUnavailable;

  bool canSwitchFailedMessageToPlaintext(Message message) =>
      canRetryFailedEncryptionMessage(message) &&
      chat?.encryptionProtocol.isOmemo == true &&
      canSelectEncryptionProtocol(EncryptionProtocol.none);
}
