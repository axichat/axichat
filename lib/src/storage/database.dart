// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

// ignore_for_file: avoid_renaming_method_parameters

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/calendar/interop/calendar_snapshot_metadata.dart';
import 'package:axichat/src/calendar/sync/calendar_snapshot_codec.dart';
import 'package:axichat/src/calendar/models/calendar_task_ics_message.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/draft_limits.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/src/common/app_owned_file_reference.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/delta_message_ids.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/storage/app_storage.dart';
import 'package:drift/drift.dart';
import 'package:drift/extensions/json1.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:omemo_dart/omemo_dart.dart' as omemo;
import 'package:path/path.dart' as p;
import 'package:stream_transform/stream_transform.dart';
import 'package:uuid/uuid.dart';

import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/database.steps.dart' as migrations;
import 'package:axichat/src/storage/database.releases.dart' as releases;

part 'database.g.dart';
part 'database/chat_archive_transitions.dart';
part 'database/chat_message_accessors.dart';
part 'database/contact_file_accessors.dart';
part 'database/email_safety_accessors.dart';
part 'database/email_recipient_queries.dart';
part 'database/folder_message_queries.dart';
part 'database/local_state_accessors.dart';
part 'database/migrations.dart';
part 'database/message_support_accessors.dart';
part 'database/omemo_accessors.dart';

abstract interface class Database {
  /// Must be idempotent.
  Future<void> close();
}

const String _databaseFileSuffix = '.axichat.drift';
const int _messageAttachmentMaxCount = 50;

String _requiredBareAccountJid(String value) {
  final accountJid = normalizedBareAddressValue(value);
  if (accountJid == null || accountJid.isEmpty) {
    throw const FormatException('Invalid principal XMPP account JID.');
  }
  return accountJid;
}

List<String> _emailOriginIdCandidates(String originID) {
  final trimmed = originID.trim();
  if (trimmed.isEmpty) {
    return const <String>[];
  }
  final normalized = normalizeEmailMessageId(trimmed);
  final candidates = <String>{trimmed};
  if (normalized != null && normalized.isNotEmpty && normalized.contains('@')) {
    candidates
      ..add(normalized)
      ..add('<$normalized>');
  }
  return candidates.toList(growable: false);
}

String _accountJidForUnreadMessage({
  required Message message,
  required Chat? chat,
  required String principalJid,
}) {
  if (chat == null) {
    throw StateError('Message ${message.stanzaID} has no owning chat.');
  }
  if (message.isEmailBacked) {
    final accountJid = MessageTransport.email.addressKey(chat.accountJid);
    if (accountJid == null) {
      throw StateError('Email chat ${chat.chatId} has no owning account.');
    }
    return accountJid;
  }
  final accountJid = chat.accountJid;
  if (accountJid != null) {
    return accountJid;
  }
  if (chat.isAxichatWelcomeThread || chat.type == ChatType.note) {
    final accountJid = principalJid.trim();
    if (accountJid.isEmpty) {
      throw StateError('Internal chat ${chat.chatId} has no account.');
    }
    return accountJid;
  }
  throw StateError('XMPP chat ${chat.chatId} has no owning account.');
}

String? _peerJidForUnreadMessage({
  required Message message,
  required Chat? chat,
}) {
  if (chat == null) {
    throw StateError('Message ${message.stanzaID} has no owning chat.');
  }
  final peerJid = chat.peerJid;
  if (peerJid == null || peerJid.trim().isEmpty) {
    throw StateError('Chat ${chat.chatId} has no protocol peer.');
  }
  return peerJid;
}

class ChatIdentityConflict extends FormatException {
  const ChatIdentityConflict()
    : super('Address belongs to another conversation.');
}

class MessageDeltaSnapshot {
  const MessageDeltaSnapshot({
    required this.messageId,
    required this.deltaMsgId,
    required this.displayed,
  });

  final String messageId;
  final int? deltaMsgId;
  final bool displayed;
}

final class RelatedChatHistoryMessagePreview {
  const RelatedChatHistoryMessagePreview({
    required this.stanzaId,
    required this.senderJid,
    required this.isOutgoing,
    required this.body,
    required this.subject,
    required this.timestamp,
    required this.hasAttachment,
    required this.error,
    this.attachments = const [],
  });

  final String stanzaId;
  final String senderJid;
  final bool isOutgoing;
  final String? body;
  final String? subject;
  final DateTime timestamp;
  final bool hasAttachment;
  final MessageError error;
  final List<FileMetadataData> attachments;
}

final class RelatedChatHistoryPreview {
  const RelatedChatHistoryPreview({
    required this.chatId,
    required this.accountJid,
    required this.unreadCount,
    required this.lastChangeTimestamp,
    required this.messages,
  });

  final String chatId;
  final String accountJid;
  final int unreadCount;
  final DateTime lastChangeTimestamp;
  final List<RelatedChatHistoryMessagePreview> messages;
}

final class _LegacyReplyReferenceMessage {
  const _LegacyReplyReferenceMessage({
    required this.stanzaId,
    required this.chatId,
    this.body,
    this.htmlBody,
    this.fileMetadataId,
    this.originId,
    this.mucStanzaId,
    this.deltaAccountId,
    this.deltaChatId,
  });

  final String stanzaId;
  final String chatId;
  final String? body;
  final String? htmlBody;
  final String? fileMetadataId;
  final String? originId;
  final String? mucStanzaId;
  final int? deltaAccountId;
  final int? deltaChatId;

  String? get trimmedStanzaId => _trimmedReferenceValue(stanzaId);

  String? get trimmedOriginId => _trimmedReferenceValue(originId);

  String? get trimmedMucStanzaId => _trimmedReferenceValue(mucStanzaId);

  bool get hasStableContent =>
      body?.trim().isNotEmpty == true ||
      htmlBody?.trim().isNotEmpty == true ||
      fileMetadataId?.trim().isNotEmpty == true;
}

enum MessageSaveChange { inserted, upserted, merged, unchanged, ignored }

final class MessageSaveResult {
  const MessageSaveResult({required this.change, required this.unreadDelta});

  final MessageSaveChange change;
  final int unreadDelta;

  bool get storedMessage =>
      change == MessageSaveChange.inserted ||
      change == MessageSaveChange.upserted ||
      change == MessageSaveChange.merged ||
      change == MessageSaveChange.unchanged;
}

final class EmailUnreadBoundaryResolution {
  const EmailUnreadBoundaryResolution({
    required this.boundaryMessage,
    required this.windowTarget,
  });

  final Message boundaryMessage;
  final Message windowTarget;
}

final class MdsDisplayedCursor {
  const MdsDisplayedCursor({
    required this.chatId,
    required this.serverStanzaId,
    required this.serverStanzaBy,
    required this.message,
  });

  final String chatId;
  final String serverStanzaId;
  final String serverStanzaBy;
  final Message message;
}

extension PendingRetractionEvidence on PendingMessageRetraction {
  static const discoveryPrefix = 'room-discovery:';
  bool get awaitsRoomDiscovery => authorEvidence.startsWith(discoveryPrefix);
}

abstract interface class XmppDatabase implements Database {
  Stream<
    List<
      ({Message message, FileMetadataData metadata, int attachmentSortOrder})
    >
  >
  watchStoredCalendarMessageAttachments();

  Future<String?> loadLegacyOmemoState({
    required String principalJid,
    required String accountJid,
  });

  Stream<String?> watchLegacyOmemoState({
    required String principalJid,
    required String accountJid,
  });

  Future<void> saveLegacyOmemoState({
    required String principalJid,
    required String accountJid,
    required String stateJson,
  });

  Future<void> deleteLegacyOmemoState({
    required String principalJid,
    required String accountJid,
  });

  Stream<List<LinkedXmppAccount>> watchLinkedXmppAccounts({
    required String principalJid,
  });

  Future<List<LinkedXmppAccount>> getLinkedXmppAccounts({
    required String principalJid,
  });

  Future<LinkedXmppAccount?> getLinkedXmppAccount({
    required String principalJid,
    required String accountJid,
  });

  Future<void> markLinkedXmppAccountAuthenticated({
    required String principalJid,
    required String accountJid,
  });
  Future<void> saveLinkedXmppAccount(LinkedXmppAccount account);

  Future<void> deleteLinkedXmppAccount({
    required String principalJid,
    required String accountJid,
  });

  Future<void> deleteLinkedXmppAccountAndEncryptionState({
    required String principalJid,
    required String accountJid,
  });

  Future<LinkedXmppMamSyncState?> getLinkedXmppMamSyncState({
    required String principalJid,
    required String accountJid,
  });

  Future<void> saveLinkedXmppMamSyncState(LinkedXmppMamSyncState state);

  Future<void> savePendingMessageRetraction(PendingMessageRetraction request);
  Future<List<PendingMessageRetraction>> pendingMessageRetractionsFor(
    Message message,
  );
  Future<List<PendingMessageRetraction>> roomRetractionsAwaitingDiscovery(
    String accountJid,
  );
  Future<bool> deletePendingMessageRetraction(PendingMessageRetraction request);

  Future<void> saveLinkedXmppPendingMutation(
    LinkedXmppPendingMutation mutation, {
    required int maxRetainedForAccount,
  });

  Future<List<LinkedXmppPendingMutation>> getLinkedXmppPendingMutations({
    required String principalJid,
    required String accountJid,
    required String chatId,
    required Iterable<String> referenceIds,
  });

  Future<void> deleteLinkedXmppPendingMutation(
    LinkedXmppPendingMutation mutation,
  );

  Stream<List<RelatedChatHistoryPreview>> watchRelatedChatHistoryPreviews({
    required String principalChatId,
    required String principalAccountJid,
  });

  Future<List<RelatedChatHistoryPreview>> getRelatedChatHistoryPreviews({
    required String principalChatId,
    required String principalAccountJid,
  });

  Stream<List<Message>> watchChatMessages(
    String jid, {
    required int start,
    required int end,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<List<Message>> getOwnedEmailExportPage(
    String chatId,
    int offset,
    int limit,
  );
  Future<int> countOwnedEmailExportRows(String chatId);

  Future<List<Message>> getChatMessages(
    String jid, {
    required int start,
    required int end,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<List<Message>> getChatMessagesBefore(
    String jid, {
    required DateTime beforeTimestamp,
    required String beforeMessageId,
    int? beforeDeltaMsgId,
    required int limit,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<int> countChatMessages(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    bool includePseudoMessages = true,
  });

  Future<bool> hasSentXmppMessage({
    required String accountJid,
    required String peerJid,
  });

  Future<bool> hasDisplayableMessagesForChat(String jid);

  Future<int> countEmailBackedChatMessages(
    String jid, {
    int? deltaAccountId,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    bool includePseudoMessages = true,
  });

  Future<int> countChatMessagesThrough(
    String jid, {
    required DateTime throughTimestamp,
    required String throughMessageId,
    int? throughDeltaMsgId,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Stream<int> watchConversationMessageCount();

  Stream<int> watchStoredHistoryCount(
    String account,
    MessageTransport transport,
  );

  Future<int> getConversationMessageCount();

  Future<List<Message>> getAllMessagesForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<Message?> getLastMessageForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<List<MessageDeltaSnapshot>> getMessageDeltaSnapshot(
    String jid, {
    int? deltaAccountId,
  });

  Future<void> deleteMessagesByStanzaIds(
    Iterable<String> stanzaIds, {
    required String chatId,
  });

  Future<Set<String>> applyNativeEmailChatDeletion(
    int accountId,
    int nativeChatId, {
    required Future<String?> Function() detachMappedChat,
  });

  Future<ChatDeletionSelection> captureChatDeletion(String chatId);
  Future<void> deleteMessagesLocally({
    required ChatDeletionSelection selection,
    bool removeChat = false,
  });
  Future<bool> isConversationDeleted({
    required String accountJid,
    required String peerJid,
  });
  Future<bool> isMessageDeleted(Message message, {required Chat chat});
  Future<bool> isDeletedMessageReference({
    required String chatId,
    required String senderJid,
    required String referenceId,
  });
  Future<bool> discardEmptyChatForDeletedReplay(
    Message message, {
    required Chat chat,
    Iterable<String> mutationTargetIds = const [],
  });

  Future<List<Message>> searchChatMessages({
    required String chatId,
    String? query,
    String? subject,
    bool excludeSubject = false,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    String? collectionId,
    EmailRecipientFilter? recipient,
    EmailRecipientFilter? sender,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
    int limit,
    bool ascending,
  });

  Stream<List<Message>> watchSearchChatMessages({
    required String chatId,
    String? query,
    String? subject,
    bool excludeSubject = false,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    String? collectionId,
    EmailRecipientFilter? recipient,
    EmailRecipientFilter? sender,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
    int limit = 200,
    bool ascending = false,
  });

  Future<List<String>> subjectsForChat(String chatId);

  Future<Message?> getMessageByStanzaID(
    String stanzaID, {
    required String chatId,
  });

  Future<Message?> getMessageByAccountStanzaId({
    required String accountJid,
    required String stanzaId,
  });

  Future<Message?> getMessageByStanzaId({
    required String chatId,
    required String stanzaId,
    String? senderJid,
  });

  Future<Message?> getMessageByOriginID(
    String originID, {
    required String chatId,
    String? senderJid,
  });

  Future<List<Message>> getMessagesByOriginID(
    String originID, {
    String? chatId,
    String? senderJid,
  });

  Future<Message?> getEmailMessageByWireIdentity({
    required String accountJid,
    required String emailMessageId,
  });

  Future<Message?> getMessageByProtocolReferenceId(
    String messageId, {
    required String chatId,
    String? senderJid,
  });

  Future<Message?> getMessageByServerStanzaId({
    required String chatId,
    required String serverStanzaId,
    required String serverStanzaBy,
  });

  Future<Message?> getLatestDisplayedInboundMdsFrontier({
    required String chatId,
    required String senderJid,
  });

  Future<MdsDisplayedCursor?> getMdsDisplayedCursor(String chatId);

  Future<void> upsertMdsDisplayedCursor({
    required String chatId,
    required String serverStanzaId,
    required String serverStanzaBy,
    required String messageStanzaId,
  });

  Future<int?> compareChatMessageTimelineOrder({
    required String chatId,
    required String leftMessageId,
    required String rightMessageId,
  });

  Future<Message?> getNewestIncomingReadTarget({
    required String chatId,
    required String peerJid,
    required Iterable<String> stanzaIds,
    required bool includeEmailBacked,
  });

  Future<Message?> getUnreadXmppThrough({
    required String accountJid,
    required String chatId,
    required String peerJid,
    required String stanzaId,
  });

  Future<Message?> getMessageByDeltaId(
    int deltaMsgId, {
    int? deltaAccountId,
    String? chatId,
  });

  Future<List<Message>> getRecoverableOutgoingDeltaMessages({
    required int deltaAccountId,
    required String senderJid,
    required DateTime since,
    required int limit,
  });

  Future<Set<int>> getMissingDeltaMessageIds(
    Set<int> ids, {
    required int deltaAccountId,
  });

  Future<List<Message>> getMessagesByDeltaIds(
    Iterable<int> deltaMsgIds, {
    int? deltaAccountId,
    String? chatId,
  });

  Future<List<Message>> getMessagesByDeltaChat({
    required int deltaAccountId,
    required int deltaChatId,
  });

  Future<List<Message>> getUndisplayedMessagesByDeltaChat({
    required int deltaAccountId,
    required int deltaChatId,
    int? limit,
  });

  Future<Message?> getOldestUnreadEmailBackedMessageForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<EmailUnreadBoundaryResolution?>
  getOldestUnreadEmailBackedBoundaryForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    ({int accountId, Set<int> ids})? openingUnread,
    Set<String> displayedDuringOpening = const {},
  });

  Future<Message?> getOldestUnreadMessageForChat(
    String jid, {
    String? selfJid,
    String? emailSelfJid,
    bool isGroupChat = false,
    String? myOccupantJid,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  });

  Future<List<Message>> getDisplayedEmailMessagesPendingDeltaSeen({
    Iterable<String> chatJids = const <String>[],
    int limit = 100,
  });

  Stream<List<Message>> watchPendingProviderSpamMoves();

  Future<int> markDeltaMessagesSeenSynced({
    required int deltaAccountId,
    required Iterable<int> deltaMsgIds,
  });

  Future<void> clearMessageDeltaHandles(
    String messageId, {
    required String chatId,
  });

  Future<Message?> rehomeDeltaMessage({
    required int deltaMsgId,
    required int deltaAccountId,
    required int deltaChatId,
    required String chatId,
    required String senderJid,
    String? selfJid,
    required String emailSelfJid,
  });

  Future<void> clearChatDeltaChatId(String jid);

  Future<void> updateMessageOriginId({
    required String chatId,
    required String messageId,
    required String originID,
  });

  Future<void> rebindMessageCollectionMembershipReferences({
    required String chatId,
    required String oldReferenceId,
    required String newReferenceId,
  });

  Future<List<Message>> getMessagesByIds(
    Iterable<String> messageIds, {
    required String chatId,
  });

  Future<List<Message>> getEmailMessagesWithDeltaAccountNotIn(
    List<int> validAccountIds,
  );

  Future<int> collapseLegacyDeltaAccountDuplicates({
    required List<int> activeAccountIds,
  });

  Future<int> normalizeDeltaAccountsForSingleContext();

  Future<List<Message>> getMessagesByProtocolReferenceIds(
    Iterable<String> messageIds, {
    required String chatId,
    String? senderJid,
  });

  Stream<List<Message>> watchMessagesByProtocolReferenceIds(
    Iterable<String> messageIds, {
    required String chatId,
  });

  Stream<EmailMessageView?> watchEmailMessage({
    required String chatId,
    required String stanzaId,
  });

  Future<List<Message>> getEmailMessagesByRfcGroup({
    required String chatId,
    required String originID,
  });

  Future<bool> reconcileReconnectedEmailRfcGroup({
    required String chatId,
    required String senderJid,
    required String originID,
    required int currentDeltaAccountId,
    required Iterable<int> currentDeltaMsgIds,
  });

  Stream<List<Reaction>> watchReactionsForChat(String jid);

  Future<List<Reaction>> getReactionsForChat(String jid);

  Stream<List<Reaction>> watchReactionsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  });

  Future<List<Reaction>> getReactionsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  });

  Future<List<Reaction>> getReactionsForMessageSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  });

  Future<ReactionState?> getReactionState({
    required String chatId,
    required String messageId,
    required String senderJid,
  });

  Future<void> clearReactionsForMessageSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  });

  Future<void> replaceReactions({
    required String chatId,
    required String messageId,
    required String senderJid,
    required List<String> emojis,
    required DateTime updatedAt,
    required bool identityVerified,
  });

  Future<MessageSaveResult> saveMessage(
    Message message, {
    ChatType chatType = ChatType.chat,
    String? selfJid,
    String? correctionTargetId,
  });

  Future<void> updateMessage(Message message);

  Future<void> ensureEmailEncryptionStatusMarkerForChat(String chatId);

  Future<int> countUnreadMessagesForChat(
    String jid, {
    bool activeEmailSourcesOnly = false,
    ({int accountId, int chatId})? excludeNativeChat,
  });

  Future<int> repairUnreadCountForChat(String jid);

  Future<void> hydrateMessageMucIdentity({
    required String chatId,
    required String messageId,
    String? senderRealJid,
    String? occupantID,
    String? mucStanzaId,
  });

  Future<void> replacePendingOutboundMucIdentity({
    required String chatId,
    required String messageId,
    required String senderJid,
    String? senderRealJid,
    String? occupantID,
  });

  Future<void> saveMessageMucStanzaId({
    required String chatId,
    required String messageId,
    required String mucStanzaId,
  });

  Future<void> saveMessageServerStanzaId({
    required String chatId,
    required String messageId,
    String? serverStanzaId,
    String? serverStanzaBy,
  });

  Future<void> saveMessageError({
    required String chatId,
    required String messageId,
    required MessageError error,
  });

  Future<void> saveMessageDevice({
    required String chatId,
    required String messageId,
    required int deviceID,
    required String to,
  });

  Future<void> saveMessageEdit({
    required String chatId,
    required String messageId,
    required String? body,
    Value<String?> subject = const Value.absent(),
    EncryptionProtocol? encryptionProtocol,
    String? correctionStanzaId,
  });

  Future<bool> hasProcessedMessageCorrection({
    required String accountJid,
    required String chatId,
    required String senderJid,
    required String stanzaId,
  });

  Future<void> updateMessageAttachment({
    required String chatId,
    required String messageId,
    FileMetadataData? metadata,
    String? body,
  });

  Future<void> clearMessageAttachment(
    String messageId, {
    required String chatId,
  });

  Future<void> addMessageAttachment({
    required String chatId,
    required String messageId,
    required String fileMetadataId,
    String? transportGroupId,
    int? sortOrder,
    String? groupQuotedStanzaId,
  });

  Future<void> replaceMessageAttachments({
    required String chatId,
    required String messageId,
    required List<String> fileMetadataIds,
    String? transportGroupId,
    String? groupQuotedStanzaId,
  });

  Future<List<MessageAttachmentData>> getMessageAttachments(
    String messageId, {
    required String chatId,
  });

  Future<Map<String, List<MessageAttachmentData>>>
  getMessageAttachmentsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  });

  Future<List<MessageAttachmentData>> getMessageAttachmentsForGroup(
    String transportGroupId, {
    required String chatId,
  });

  Future<List<String>> deleteMessageAttachments(
    String messageId, {
    required String chatId,
  });

  Future<void> seedSystemMessageCollections();

  Future<void> storeEmailOriginalFrom(
    String chatId,
    String stanzaId,
    int accountId,
    String address,
  );

  Future<void> storeEmailRecipients({
    List<String>? from,
    required String accountJid,
    required String chatId,
    required String messageId,
    required List<String> to,
    required List<String> cc,
    ({String? fromName, List<String> subaddresses})? displayMetadata,
  });

  Future<List<({Chat chat, Message message})>>
  getEmailMessagesMissingRecipients({
    required String accountJid,
    required int deltaAccountId,
    int? afterMessageId,
    int limit = 32,
  });

  Stream<List<EmailRecipientEntry>> watchEmailRecipients({
    required String chatId,
    required String messageId,
  });

  Stream<List<EmailRecipientSuggestion>> watchEmailRecipientSuggestions({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? accountJid,
    bool bySender = false,
  });

  Stream<List<EmailRecipientSearchResult>> watchEmailRecipientSearch({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? address,
    EmailRecipientFilter? sender,
    String? accountJid,
    String? chatId,
    String? collectionId,
    String query = '',
    bool ascending = false,
    int? limit,
  });

  Stream<List<RecipientFolderRule>> watchRecipientFolderRules();
  Stream<Set<String>> watchRecipientMessageFolders({
    required String chatId,
    required String messageId,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  });
  Stream<Map<String, int>> watchFolderUnreadCounts({
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  });

  Future<List<RecipientFolderRule>> getRecipientFolderRules({
    bool includeDeleted = false,
  });

  Future<void> saveRecipientFolderRule(RecipientFolderRule rule);

  Stream<List<MessageCollectionEntry>> watchMessageCollections({
    bool includeInactive = false,
    bool includeSystem = true,
  });

  Future<List<MessageCollectionEntry>> getMessageCollections({
    bool includeInactive = false,
    bool includeSystem = true,
  });

  Future<MessageCollectionEntry?> getMessageCollection(String collectionId);

  Future<void> applyMessageCollectionDefinitionMutation({
    required String collectionId,
    required DateTime updatedAt,
    required bool active,
  });

  Stream<List<MessageCollectionMembershipEntry>>
  watchMessageCollectionMemberships(String collectionId, {String? chatId});

  Stream<List<FolderMessageItem>> watchFolderMessageItems(
    String collectionId, {
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? chatId,
    String query = '',
    bool ascending = false,
    int? limit,
  });

  Future<List<MessageCollectionMembershipEntry>>
  getMessageCollectionMemberships(
    String collectionId, {
    String? chatId,
    bool includeInactive = false,
  });

  Future<List<FolderMessageItem>> getFolderMessageItems(
    String collectionId, {
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? chatId,
    bool includeInactive = false,
  });

  Future<List<MessageCollectionMembershipEntry>>
  getAllMessageCollectionMemberships({bool includeInactive = false});

  Stream<List<MessageCollectionMembershipEntry>>
  watchAllMessageCollectionMemberships({
    bool includeInactive = false,
    String? chatId,
  });

  Future<MessageCollectionMembershipEntry?> getMessageCollectionMembership({
    required String collectionId,
    required String chatId,
    required String messageReferenceId,
  });

  Future<void> applyMessageCollectionMembershipMutation({
    required String collectionId,
    required String chatId,
    required String messageReferenceId,
    required String? messageStanzaId,
    required String? messageOriginId,
    required String? messageMucStanzaId,
    required int? deltaAccountId,
    required int? deltaMsgId,
    required DateTime addedAt,
    required bool active,
  });

  Future<void> normalizeMessageCollectionMembershipAliases({
    required String collectionId,
    required String chatId,
    required String canonicalMessageReferenceId,
    required Iterable<String> aliases,
    required String? messageStanzaId,
    required String? messageOriginId,
    required String? messageMucStanzaId,
    required int? deltaAccountId,
    required int? deltaMsgId,
  });

  Stream<List<PinnedMessageEntry>> watchPinnedMessages(String chatId);

  Future<List<PinnedMessageEntry>> getPinnedMessages(String chatId);

  Stream<List<PinnedMessageAggregate>> watchPinnedMessageAggregates({
    required String chatId,
    required String selfPinnerJid,
  });

  Future<List<PinnedMessageAggregate>> getPinnedMessageAggregates({
    required String chatId,
    required String selfPinnerJid,
  });

  Future<PinEntry?> getMessagePin({
    required String chatId,
    required String messageReferenceId,
    required String pinnerJid,
  });

  Future<DateTime?> getPinnedMessageClearAllTimestamp({
    required String chatId,
    required String messageReferenceId,
  });

  Future<PinnedMessageEntry?> getPinnedMessage({
    required String chatId,
    required String messageStanzaId,
  });

  Future<void> upsertPinnedMessage(PinnedMessageEntry entry);

  Future<void> applyPinnedMessageMutation({
    required String chatId,
    required String messageStanzaId,
    required DateTime pinnedAt,
    required bool active,
  });

  Future<void> applyMessagePinMutation({
    required String chatId,
    required String messageReferenceId,
    String? messageStanzaId,
    String? messageOriginId,
    String? messageMucStanzaId,
    required String pinnerJid,
    required DateTime pinnedAt,
    required bool active,
    required bool identityVerified,
  });

  Future<void> clearMessagePins({
    required String chatId,
    required String messageReferenceId,
    required DateTime pinnedAt,
  });

  Future<void> copyLegacyPinnedMessagesToPinRows({required String pinnerJid});

  Future<void> normalizePinnedMessageAliases({
    required String chatId,
    required String canonicalMessageStanzaId,
    required Iterable<String> aliases,
  });

  Future<void> deletePinnedMessage({
    required String chatId,
    required String messageStanzaId,
  });

  Future<void> markMessageRetracted(String messageId, {required String chatId});

  Future<void> markMessageAcked(String messageId, {required String chatId});

  Future<void> markDraftPartSubmitted(
    String messageId, {
    required String chatId,
    required MessageError? previousError,
  });

  Future<void> markMessageReceived(String messageId, {required String chatId});

  Future<void> markMessageDisplayed(String messageId, {required String chatId});

  Future<int> markMessagesNotDelivered(
    Iterable<String> messageIds, {
    required String chatId,
  });

  Future<void> markMessageManualSendAgain({
    required String chatId,
    required String stanzaId,
    required String sendAgainStanzaId,
  });

  Future<int> markMessagesStatusThrough({
    required String messageId,
    required String chatId,
    required String senderJid,
    bool acked = false,
    bool received = false,
    bool displayed = false,
    bool includeEmailBacked = true,
  });

  Future<void> markOutgoingMessagesDisplayedThrough({
    required String messageId,
    required String chatId,
    required String senderJid,
  });

  Future<void> deleteMessage(
    String messageId, {
    required String chatId,
    String? selfJid,
    String? emailSelfJid,
  });

  Future<void> replaceDeltaPlaceholderSelfJids({
    required int deltaAccountId,
    required String resolvedAddress,
    required List<String> placeholderJids,
    String? selfJid,
    String? emailSelfJid,
  });

  Future<void> clearMessageHistory();

  Future<void> storeSharedSentEnvelope(
    Message message,
    Chat owner,
    List<String> peers,
  );

  Future<void> createMessageShare({
    required MessageShareData share,
    required List<MessageParticipantData> participants,
  });

  Future<void> insertMessageCopy({
    required String shareId,
    required int dcMsgId,
    required int dcChatId,
    int dcAccountId = DeltaAccountDefaults.legacyId,
  });

  Future<void> assignShareOriginator({
    required String shareId,
    required int originatorDcAccountId,
    required int originatorDcMsgId,
  });

  Future<void> saveMessageShareSubject({
    required String shareId,
    required String? subject,
  });

  Future<bool> nativeChatHasOtherConversations(
    int accountId,
    int nativeChatId,
    String localChatId,
  );
  Future<MessageShareData?> getMessageShareById(String shareId);

  Future<List<MessageParticipantData>> getParticipantsForShare(String shareId);

  Future<List<MessageCopyData>> getMessageCopiesForShare(String shareId);

  Future<String?> getShareIdForDeltaMessage(
    int deltaMsgId, {
    required int deltaAccountId,
  });

  Future<void> removeChatMessages(String jid);

  Stream<List<Draft>> watchDrafts({required int start, required int end});

  Future<List<Draft>> getDrafts({required int start, required int end});

  Future<List<Draft>> getDraftsWithCalendarTaskIcs();

  Future<Draft?> getDraft(int id);

  Future<Draft?> getDraftBySyncId(String syncId);

  Future<DraftReplicaValue?> getDraftReplicaValue(String itemId);

  Future<List<DraftReplicaValue>> getDraftReplicaValues(String syncId);

  Future<List<DraftReplicaValue>> getAllDraftReplicaValues();
  Stream<Map<String, String>> watchPendingDraftQuoteWithdrawals();

  Future<bool> draftCausalTokenIsCurrent({
    required int id,
    required DraftCausalToken token,
  });

  Future<List<DraftReplicaValue>> getDraftReplicaValuesNeedingPublication();

  Future<List<DraftReplicaValue>> getDraftReplicaSyncIssues();

  Stream<List<DraftSyncIssueEntry>> watchDraftReplicaSyncIssues();

  Future<({Draft draft, DraftReplicaValue value})> saveDraftReplicaValue({
    bool preparingSend = false,
    int? id,
    required String draftSyncId,
    required String itemId,
    required String actorId,
    required DraftCausalToken? observedToken,
    required DateTime createdAt,
    required DraftDocument document,
    required List<FileMetadataData> attachmentMetadata,
    required bool autosaveEnabled,
  });

  Future<bool> applyDraftReplicaValue({
    required DraftReplicaValue value,
    required List<FileMetadataData> attachmentMetadata,
  });

  Future<bool> applyLegacyDraftReplicaValue({
    required DraftReplicaValue value,
    required List<FileMetadataData> attachmentMetadata,
  });

  Future<({Draft? draft, DraftReplicaValue value})?>
  removeDraftWithReplicaValue({
    required int id,
    required String draftSyncId,
    required String itemId,
    required String actorId,
    required DateTime createdAt,
    required DraftReplicaKind kind,
    DraftCausalToken? observedToken,
  });

  Future<({Draft? draft, DraftReplicaValue value})?> resolveDraftConflict({
    required int id,
    required String selectedItemId,
    required Map<String, int> expectedHeads,
    required String localItemId,
    required DateTime createdAt,
    required String actorId,
  });

  Future<void> markDraftReplicaValuePublished(String itemId, int counter);

  Future<void> markDraftReplicaSyncIssue({
    required String itemId,
    required int counter,
    required String? issue,
  });

  Future<bool> saveDraftReplicaFileMetadata({
    required String itemId,
    required int counter,
    required FileMetadataData metadata,
  });

  Future<void> updateDraftSyncMetadata({
    required int id,
    required String draftSyncId,
    required DateTime draftUpdatedAt,
    required String draftSourceId,
  });

  Future<void> updateDraftAutosaveEnabled({
    required int id,
    required bool enabled,
  });

  Future<Draft?> removeDraft(int id);

  Future<OmemoDevice?> getOmemoDevice(String jid);

  Future<void> saveOmemoDevice(OmemoDevice device);

  Future<void> deleteOmemoDevice(String jid);

  Future<OmemoDeviceList?> getOmemoDeviceList(String jid);

  Future<void> saveOmemoDeviceList(OmemoDeviceList data);

  Future<void> deleteOmemoDeviceList(String jid);

  Future<List<OmemoTrust>> getOmemoTrusts(String jid);

  Future<List<OmemoTrust>> getAllOmemoTrusts();

  Future<OmemoTrust?> getOmemoTrust(String jid, int device);

  Future<void> setOmemoTrust(OmemoTrust trust);

  Future<void> setOmemoTrustLabel({
    required String jid,
    required int device,
    required String? label,
  });

  Future<void> resetOmemoTrust(String jid);

  Future<List<OmemoRatchet>> getOmemoRatchets(String jid);

  Future<void> saveOmemoRatchet(OmemoRatchet ratchet);

  Future<void> saveOmemoRatchets(List<OmemoRatchet> ratchets);

  Future<void> removeOmemoRatchets(List<(String, int)> ratchets);

  Future<OmemoBundleCache?> getOmemoBundleCache(String jid, int device);

  Future<void> saveOmemoBundleCache(OmemoBundleCache cache);

  Future<void> removeOmemoBundleCache(String jid, int device);

  Future<void> clearOmemoBundleCache();

  Future<DateTime?> getLastPreKeyRotationTime(String jid);

  Future<void> setLastPreKeyRotationTime(String jid, DateTime time);

  Future<void> saveFileMetadata(FileMetadataData metadata);

  Future<void> relocateFileMetadataPaths(Map<String, String> paths);

  Future<bool> hasDecryptedOmemoEnvelope({
    required String chatId,
    required String senderJid,
    required String digest,
  });

  Future<FileMetadataData?> getFileMetadata(String id);

  Future<T> transaction<T>(
    Future<T> Function() action, {
    bool requireNew = false,
  });

  Future<List<FileMetadataData>> getFileMetadataForIds(Iterable<String> ids);

  Future<List<FileMetadataData>> getFileMetadataReferencedByDeltaAccount(
    int deltaAccountId,
  );

  Stream<FileMetadataData?> watchFileMetadata(String id);

  Future<void> deleteFileMetadata(String id);

  Future<List<Chat>> getChats({required int start, required int end});

  Stream<List<Chat>> watchHomeChats({
    int? archiveLimit,
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  });

  Future<List<Chat>> getHomeChats({
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  });

  Stream<List<Chat>> watchMessageRequests({
    int? limit,
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  });

  Stream<Map<String, ChatMessagePreview>> watchRequestPreviews(
    Stream<Set<String>> chatIds,
  );

  Stream<ChatUnreadCounts> watchChatUnreadCounts({
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  });

  Stream<List<Chat>> watchAllChats({bool includePreviews = true});

  Stream<List<String>> watchChatAccountJids();

  Future<List<String>> getChatAccountJids();

  Stream<List<String>> watchConversationChatIds();

  Future<List<Chat>> getAllChats();
  Stream<List<SpamListEntry>> watchSpamEntries();
  Stream<SpamPage> watchSpamPage({int? limit, bool newestFirst = true});

  Stream<List<Chat>> watchBlocklistCandidateChats();

  Future<List<Chat>> getChatsByIds(Iterable<String> chatIds);

  Future<List<Chat>> getDeltaChats({int? accountId});

  Stream<List<String>> watchRecipientAddressSuggestions({int? limit});

  Future<List<String>> getRecipientAddressSuggestions({int? limit});

  Future<Chat?> getChat(String chatId);

  Future<Chat?> getStoredChat(String chatId);

  Future<Chat?> getDirectChat({
    required String accountJid,
    required String peerJid,
  });

  Future<Chat?> getAccountChat({
    required String accountJid,
    required String peerJid,
    ChatType? type,
  });

  Future<Chat?> getOpenChat();

  Future<Chat?> getChatByDeltaChatId(int deltaChatId, {required int accountId});

  Stream<Chat?> watchChatByDeltaChatId(
    int deltaChatId, {
    required int accountId,
  });

  Future<void> upsertEmailChatAccount({
    required String chatId,
    required int deltaAccountId,
    required int deltaChatId,
  });

  Future<List<EmailChatAccountData>> getEmailChatAccountsForAccount(
    int deltaAccountId,
  );

  Future<List<int>> getDeltaChatIdsForAccount({
    required String chatId,
    required int deltaAccountId,
  });

  Future<List<int>> getMessageDeltaChatIdsForAccount({
    required String chatId,
    required int deltaAccountId,
  });

  Future<int?> getDeltaChatIdForAccount({
    required String chatId,
    required int deltaAccountId,
  });

  Future<void> deleteEmailChatAccount({
    required String chatId,
    required int deltaAccountId,
    required int deltaChatId,
  });

  Future<void> deleteEmailChatAccountsForDeltaChat({
    required int deltaAccountId,
    required int deltaChatId,
  });

  Future<void> deleteEmailChatAccountsForAccount(int deltaAccountId);

  Future<int> countEmailChatAccounts(String chatId);

  Future<EmailTrustedContactKeyData?> getEmailTrustedContactKey({
    required int deltaAccountId,
    required String address,
  });

  Future<void> upsertEmailTrustedContactKey(EmailTrustedContactKeyData key);

  Future<void> deleteEmailTrustedContactKey({
    required int deltaAccountId,
    required String address,
  });

  Future<void> createChat(Chat chat);

  Future<bool> hasAccountConversations(
    String address,
    MessageTransport transport,
  );
  Future<MailboxHistory?> readMailboxHistory(
    int id,
    String address, {
    bool background = false,
  });
  Future<List<String>> confirmedHistoryAliases(int id, String address);
  Future<List<String>> pendingHistoryAliases(MailboxHistory state);
  Future<void> flagHistoryAlias(MailboxHistory state, int uid, String alias);
  Future<void> confirmHistoryAlias(MailboxHistory state, String alias);
  Future<void> writeMailboxHistory(MailboxHistory state);
  Future<int?> oldestLoadedEmail(int id, String address);
  Future<void> indexSentEntries(List<SentHistoryEntry> entries);
  Future<int?> olderSentBoundary(MailboxHistory s, int n);
  Future<List<SentHistoryEntry>> nextSentEntries(MailboxHistory s, int n);
  Future<int> countSentEntries(MailboxHistory s);
  Future<void> finishSentEntries(MailboxHistory s, List<int> uids);
  Future<void> configurePrincipalSelfChatTransport({
    required String accountJid,
    required MessageTransport transport,
  });

  Future<Chat> ensureDirectChat({
    required String accountJid,
    required String peerJid,
    required MessageTransport transport,
    DateTime? lastChangeTimestamp,
    bool provisional = false,
    bool includeListDetails = true,
  });

  Future<Chat> ensureXmppChat({
    required String accountJid,
    required String peerJid,
    DateTime? lastChangeTimestamp,
    bool provisional = false,
  });

  Future<void> updateChat({
    required String chatId,
    required ChatsCompanion changes,
  });

  Future<bool> dismissChatInvitePrompt({required String chatId});

  Future<void> updateChatContactDisplayName({
    required String jid,
    required String? displayName,
  });

  Future<void> markDirectChatXmppCapable(String jid);

  Future<void> updateConversationIndexChatMeta({
    required String jid,
    required DateTime lastChangeTimestamp,
    required bool muted,
    bool? favorited,
    bool? hidden,
    String? contactJid,
    String? title,
    bool replaceLastChangeTimestamp = false,
    bool markDirectXmppCapable = true,
  });

  Future<void> repairChatSummaryFromMessages(
    String jid, {
    bool allowEarlierTimestamp = false,
  });

  Future<void> clearChatsEmailFromAddress(String address);

  Stream<Chat?> watchChat(String jid);

  Future<Chat?> openChat(String jid);

  Future<Chat?> closeChat();

  Future<void> markChatFavorited({
    required String jid,
    required bool favorited,
  });

  Future<Chat?> markChatArchived({required String jid, required bool archived});

  Future<void> markChatHidden({required String jid, required bool hidden});

  Future<void> markChatSpam({
    required String jid,
    required bool spam,
    DateTime? spamUpdatedAt,
  });

  Future<void> markEmailChatsSpam({
    required String address,
    required bool spam,
    DateTime? spamUpdatedAt,
  });

  Future<void> updateChatAvatar({
    required String jid,
    required String? avatarPath,
    required String? avatarHash,
  });

  Future<void> clearAvatarReferencesForPath({required String path});

  Future<void> replaceAvatarReferencesForPath({
    required String oldPath,
    required String newPath,
  });

  Future<void> updateChatState({
    required String chatId,
    required mox.ChatState state,
  });

  Future<void> updateChatEncryption({
    required String chatId,
    required EncryptionProtocol protocol,
  });

  Future<void> updateChatAlert({
    required String chatId,
    required String? alert,
  });

  Future<void> removeChat(String jid);

  Stream<List<RosterItem>> watchRoster({required int start, required int end});

  Future<List<RosterItem>> getRoster();

  Future<List<RosterItem>> getRosterContacts();

  Future<RosterItem?> getRosterItem(String jid);

  Future<RosterItem?> getRosterContact(String jid);

  Future<bool> hasRosterRoom({
    required String accountJid,
    required String peerJid,
  });

  Future<List<LinkedXmppRosterEntry>> getLinkedXmppRoster(String accountJid);

  Future<void> applyLinkedXmppRoster(
    String accountJid,
    List<mox.XmppRosterItem> items, {
    required bool full,
  });

  Future<void> saveRosterItem(RosterItem item);

  Future<void> saveRosterItemOnly(RosterItem item);

  Future<mox.RosterUpdatedEvent> applyServerRoster(
    List<mox.XmppRosterItem> items, {
    required bool full,
  });

  Future<void> saveRosterItemsOnly(List<RosterItem> items);

  Future<void> setRosterContactName(String jid, String title);

  Future<void> saveRosterItems(List<RosterItem> items);

  Future<void> updateRosterItem(RosterItem item);

  Future<void> updateRosterItems(List<RosterItem> items);

  Future<void> removeRosterItem(String jid);

  Future<void> removeRosterItems(List<String> jids);

  Future<void> updatePresence({
    required String jid,
    required Presence presence,
    String? status,
  });

  Future<void> updateRosterSubscription({
    required String jid,
    required Subscription subscription,
  });

  Future<void> updateRosterAsk({required String jid, Ask? ask});

  Future<void> updateRosterAvatar({
    required String jid,
    required String? avatarPath,
    required String? avatarHash,
  });

  Future<void> markSubscriptionBoth(String jid);

  Stream<List<Invite>> watchInvites({required int start, required int end});

  Future<List<Invite>> getInvites({required int start, required int end});

  Future<void> saveRosterSubscriptionRequest({
    required String accountJid,
    required String requesterJid,
  });

  Future<void> saveInvite(Invite invite);

  Future<Invite?> getInvite({required String accountJid, required String jid});

  Future<void> deleteInvite({required String accountJid, required String jid});

  Stream<List<BlocklistData>> watchBlocklist({
    required int start,
    required int end,
  });

  Future<List<BlocklistData>> getBlocklist({
    required int start,
    required int end,
  });

  Stream<List<XmppPeerBlock>> watchAccountBlocklist();

  Future<void> replaceLinkedXmppBlocks(String accountJid, Set<String> jids);

  Future<bool> isLinkedXmppPeerBlocked(String accountJid, String peerJid);

  Future<bool> isJidBlocked(String jid);

  Future<void> blockJid(String jid);

  Future<void> blockJids(List<String> jids);

  Future<void> unblockJid(String jid);

  Future<void> unblockJids(List<String> jids);

  Future<void> replaceBlocklist(List<String> blocks);

  Future<void> deleteBlocklist();

  Stream<List<Contact>> watchSavedEmailContacts();

  Future<List<Contact>> getSavedEmailContacts();

  Future<void> replaceContacts(Iterable<Contact> contacts);

  Stream<List<ContactDirectoryEntry>> watchContactDirectoryEntries({
    Iterable<String> Function(List<ContactDirectoryEntry>)? detailWindow,
  });

  Future<List<ContactDirectoryEntry>> getContactDirectoryEntries({
    Iterable<String> Function(List<ContactDirectoryEntry>)? detailWindow,
  });

  Stream<List<ContactPreference>> watchContactPreferences();

  Future<List<ContactPreference>> getContactPreferences();

  Future<List<PrivateContactRecord>> getPrivateContactRecords({
    bool includeInactive = false,
  });

  Future<PrivateContactRecord?> getPrivateContactRecord(String addressKey);

  Future<List<ContactPreference>> getContactFolderRulePreferences({
    bool includeInactive = false,
  });

  Stream<Map<String, String>> watchActiveContactFolderRules();

  Future<Map<String, String>> getActiveContactFolderRules();

  Future<ContactPreference?> getContactPreference(String addressKey);

  Future<void> setContactFavorited({
    required String addressKey,
    required bool favorited,
  });

  Future<void> setContactDisplayNameOverride({
    required String addressKey,
    required String? displayName,
  });

  Future<void> setContactFolderRule({
    required String addressKey,
    required String collectionId,
  });

  Future<void> clearContactFolderRule({required String addressKey});

  Future<void> applyContactFolderRuleMutation({
    required String addressKey,
    required String? collectionId,
    required DateTime updatedAt,
    required bool active,
  });

  Future<PrivateContactRecord?> upsertManualPrivateContact({
    required String addressKey,
    String? displayName,
  });

  Future<PrivateContactRecord?> deactivateManualPrivateContact({
    required String addressKey,
  });

  Future<PrivateContactRecord?> applyPrivateContactMutation({
    required String addressKey,
    required bool active,
    required bool manual,
    required bool favorited,
    required String? displayNameOverride,
    required String? folderCollectionId,
    required DateTime updatedAt,
    required DateTime? activeUpdatedAt,
    required DateTime? manualUpdatedAt,
    required DateTime? favoriteUpdatedAt,
    required DateTime? displayNameUpdatedAt,
    required DateTime? folderRuleUpdatedAt,
    String? sourceId,
  });

  Future<List<PrivateContactDetailFieldEntry>> getPrivateContactDetailFields(
    String addressKey, {
    bool includeInactive = false,
  });

  Future<PrivateContactDetailFieldEntry?>
  applyPrivateContactDetailFieldMutation({
    required String addressKey,
    required String fieldId,
    required ContactDetailFieldKind kind,
    required String? label,
    required String value,
    required int sortOrder,
    required bool active,
    required DateTime updatedAt,
    String? sourceId,
  });

  Stream<List<EmailBlocklistEntry>> watchEmailBlocklist();

  Future<List<EmailBlocklistEntry>> getEmailBlocklist();

  Future<EmailBlocklistEntry?> getEmailBlocklistEntry(String address);

  Future<void> addEmailBlock(
    String address, {
    DateTime? blockedAt,
    String? sourceId,
  });

  Future<void> removeEmailBlock(String address);
  Future<Map<String, String>> pendingEmailUnblocks();
  Future<void> confirmEmailUnblock(String address, String revision);

  Future<bool> isEmailAddressBlocked(String address);

  Future<bool> isEmailChatBlocked(String chatId);

  Future<void> incrementEmailChatBlockCount(String chatId);

  Stream<List<EmailSpamEntry>> watchEmailSpamlist();

  Future<List<EmailSpamEntry>> getEmailSpamlist();

  Future<EmailSpamEntry?> getEmailSpamEntry(String address);

  Future<void> addEmailSpam(
    String address, {
    DateTime? flaggedAt,
    String? sourceId,
  });

  Future<void> removeEmailSpam(String address);

  Future<bool> isEmailAddressSpam(String address);

  Future<bool> isEmailChatSpam(String chatId);

  Future<void> deleteAll();

  Future<void> deleteFile();
}

abstract interface class LocalPromptStateStore {
  Future<String?> getLocalPromptState({
    required String accountJid,
    required String promptId,
  });

  Future<void> saveLocalPromptState({
    required String accountJid,
    required String promptId,
    required String status,
  });
}

final class EmailHistoryImportJournal {
  const EmailHistoryImportJournal({
    required this.accountJid,
    required this.deltaAccountId,
    required this.status,
    required this.watermarkDeltaMsgId,
    required this.targetDeltaMsgId,
    required this.lastProjectedDeltaMsgId,
    required this.fetchCompleted,
    required this.updatedAt,
  });

  final String accountJid;
  final int deltaAccountId;
  final String status;
  final int watermarkDeltaMsgId;
  final int targetDeltaMsgId;
  final int lastProjectedDeltaMsgId;
  final bool fetchCompleted;
  final DateTime updatedAt;
}

abstract interface class EmailHistoryImportJournalStore {
  Future<EmailHistoryImportJournal?> getEmailHistoryImportJournal({
    required String accountJid,
    required int deltaAccountId,
  });

  Future<void> saveEmailHistoryImportJournal({
    required String accountJid,
    required int deltaAccountId,
    required String status,
    required int watermarkDeltaMsgId,
    required int targetDeltaMsgId,
    required int lastProjectedDeltaMsgId,
    required bool fetchCompleted,
  });

  Future<void> deleteEmailHistoryImportJournal({
    required String accountJid,
    required int deltaAccountId,
  });
}

abstract class BaseAccessor<D, T extends TableInfo<Table, D>>
    extends DatabaseAccessor<XmppDrift> {
  BaseAccessor(super.attachedDatabase);

  T get table;

  Stream<List<D>> watchAll() => select(table).watch();

  Future<List<D>> selectAll() => select(table).get();

  Future<D?> selectOne(covariant Object value);

  Future<void> insertOne(Insertable<D> data) =>
      into(table).insert(data, mode: InsertMode.insertOrIgnore);

  Future<int> insertOrUpdateOne(Insertable<D> data) =>
      into(table).insertOnConflictUpdate(data);

  Future<void> updateOne(Insertable<D> data) =>
      (update(table)..whereSamePrimaryKey(data)).write(data);

  Future<void> deleteOne(covariant Object value);
}

extension AddressBlockXmppDatabase on XmppDatabase {
  Stream<List<AddressBlockEntry>> watchAddressBlocks() => watchEmailBlocklist();

  Future<List<AddressBlockEntry>> getAddressBlocks() => getEmailBlocklist();

  Future<AddressBlockEntry?> getAddressBlockEntry(String address) =>
      getEmailBlocklistEntry(address);

  Future<void> addAddressBlock(
    String address, {
    DateTime? blockedAt,
    String? sourceId,
  }) => addEmailBlock(address, blockedAt: blockedAt, sourceId: sourceId);

  Future<void> removeAddressBlock(String address) => removeEmailBlock(address);
}

extension SpamXmppDatabase on XmppDatabase {
  Stream<List<SpamEntry>> watchSpamlist() => watchEmailSpamlist();

  Future<List<SpamEntry>> getSpamlist() => getEmailSpamlist();

  Future<SpamEntry?> getSpamEntry(String address) => getEmailSpamEntry(address);

  Future<void> addSpam(
    String address, {
    DateTime? flaggedAt,
    String? sourceId,
  }) => addEmailSpam(address, flaggedAt: flaggedAt, sourceId: sourceId);

  Future<void> removeSpam(String address) => removeEmailSpam(address);
}

@DriftDatabase(
  include: {'database/email_chat_previews.drift'},
  tables: [
    LegacyOmemoStates,
    LinkedXmppAccounts,
    LinkedXmppBlocks,
    LinkedXmppRosterEntries,
    LinkedXmppMamSyncStates,
    LinkedXmppPendingMutations,
    Messages,
    MessageDeletions,
    MdsDisplayedCursors,
    MessageCollections,
    MessageCollectionMemberships,
    EmailRecipients,
    RecipientFolderRules,
    PinnedMessages,
    MessagePins,
    MessageAttachments,
    MessageShares,
    MessageParticipants,
    MessageCopies,
    Drafts,
    DraftReplicaValues,
    DraftAttachmentRefs,
    DraftReplicaAttachmentRefs,
    OmemoDevices,
    OmemoTrusts,
    OmemoDeviceLists,
    OmemoRatchets,
    OmemoBundleCaches,
    Reactions,
    ReactionStates,
    Notifications,
    FileMetadata,
    Roster,
    Invites,
    Chats,
    RecipientAddresses,
    EmailChatAccounts,
    EmailTrustedContactKeys,
    Contacts,
    ContactPreferences,
    PrivateContactRecords,
    PrivateContactDetailFields,
    Blocklist,
    Stickers,
    StickerPacks,
    EmailBlocklist,
    EmailBlockRetractions,
    EmailSpamlist,
    LocalPromptStates,
    EmailHistoryImportJournalRows,
    MailboxHistories,
    MailboxHistoryAliases,
    SentHistoryEntries,
    Meetings,
    MeetingParticipants,
    MeetingMessages,
    MeetingScanCursors,
    PendingMessageRetractions,
  ],
  daos: [
    MessagesAccessor,
    MessageAttachmentsAccessor,
    MessageSharesAccessor,
    MessageParticipantsAccessor,
    MessageCopiesAccessor,
    ReactionsAccessor,
    DraftsAccessor,
    OmemoDevicesAccessor,
    OmemoTrustsAccessor,
    OmemoDeviceListsAccessor,
    OmemoRatchetsAccessor,
    OmemoBundleCachesAccessor,
    FileMetadataAccessor,
    ChatsAccessor,
    RosterAccessor,
    InvitesAccessor,
    ContactsAccessor,
    BlocklistAccessor,
    EmailBlocklistAccessor,
    EmailSpamlistAccessor,
    LocalPromptStatesAccessor,
    EmailHistoryImportJournalAccessor,
  ],
)
class XmppDrift extends _$XmppDrift
    with
        _RosterChatProjection,
        _EmailRecipientQueries,
        _FolderMessageQueries,
        _MailboxHistoryQueries
    implements
        XmppDatabase,
        LocalPromptStateStore,
        EmailHistoryImportJournalStore {
  static const String _pinnedMessageClearAllMarkerPinnerJid =
      'urn:axi:pinned-message:clear-all';

  XmppDrift._(
    this._file,
    String principalAccountJid,
    super.e, {
    bool inMemory = false,
    Future<void> Function(List<ChatSettingsSyncState>)?
    legacyChatSettingsImporter,
  }) : principalAccountJid = _requiredBareAccountJid(principalAccountJid),
       _releasedFileOwnerJid = principalAccountJid,
       _inMemory = inMemory,
       _legacyChatSettingsImporter = legacyChatSettingsImporter,
       super();

  factory XmppDrift.inMemory({
    required String principalAccountJid,
    QueryExecutor? executor,
  }) => XmppDrift._(
    File(''),
    principalAccountJid,
    executor ?? _openInMemoryDatabase(),
    inMemory: true,
  );

  static XmppDrift? _instance;

  factory XmppDrift({
    required File file,
    required String passphrase,
    required String principalAccountJid,
    QueryExecutor? executor,
    Future<void> Function(List<ChatSettingsSyncState>)?
    legacyChatSettingsImporter,
  }) => _instance ??= XmppDrift._(
    file,
    principalAccountJid,
    executor ?? _openDatabase(file, passphrase),
    legacyChatSettingsImporter: legacyChatSettingsImporter,
  );

  final _log = Logger('XmppDrift');
  final File _file;
  final bool _inMemory;
  @override
  final String principalAccountJid;
  @override
  MessageTransport? _principalSelfChatTransport;
  final String _releasedFileOwnerJid;
  final Future<void> Function(List<ChatSettingsSyncState>)?
  _legacyChatSettingsImporter;

  bool get isInMemory => _inMemory;
  String _normalizeEmail(String address) =>
      normalizedAddressValueOrEmpty(address);
  String _normalizeXmppAccountJid(String jid) {
    final bareJid = validatedBareAddress(jid);
    if (bareJid == null) {
      throw const FormatException('Invalid XMPP account JID');
    }
    return normalizedAddressKeyOrEmpty(bareJid);
  }

  String _requiredDirectChatAddress(
    String address,
    MessageTransport transport,
  ) {
    final normalized = transport.addressKey(address);
    if (normalized == null) {
      throw const FormatException('Invalid direct chat address.');
    }
    return normalized;
  }

  String? _normalizeBlocklistJid(String jid) =>
      normalizedBlockJid(jid)?.toString();

  @override
  int get schemaVersion => 77;

  @override
  MigrationStrategy get migration => _databaseMigrationStrategy;
  @override
  Stream<
    List<
      ({Message message, FileMetadataData metadata, int attachmentSortOrder})
    >
  >
  watchStoredCalendarMessageAttachments() {
    final query =
        select(messages).join([
            innerJoin(
              messageAttachments,
              (messageAttachments.chatId.equalsExp(messages.chatId) &
                  messageAttachments.messageId.equalsExp(messages.stanzaID)),
            ),
            innerJoin(
              fileMetadata,
              fileMetadata.id.equalsExp(messageAttachments.fileMetadataId),
            ),
          ])
          ..where(
            messages.deltaAccountId.isBiggerThanValue(0) &
                fileMetadata.mimeType.lower().like('text/calendar%'),
          )
          ..orderBy([
            OrderingTerm.asc(messages.timestamp),
            OrderingTerm.asc(messages.rowId),
            OrderingTerm.asc(messageAttachments.sortOrder),
            OrderingTerm.asc(fileMetadata.id),
          ]);
    return query.watch().asyncMap(
      (rows) => Future.wait(
        rows.map(
          (row) async => (
            message: row.readTable(messages),
            metadata: await _resolveFileMetadata(row.readTable(fileMetadata)),
            attachmentSortOrder: row.readTable(messageAttachments).sortOrder,
          ),
        ),
      ),
    );
  }

  Selectable<LinkedXmppAccount> _linkedXmppAccountsQuery(String principalJid) {
    final normalizedPrincipalJid = _normalizeXmppAccountJid(principalJid);
    return select(linkedXmppAccounts)
      ..where((row) => row.principalJid.equals(normalizedPrincipalJid))
      ..orderBy([
        (row) => OrderingTerm.asc(row.linkedAt),
        (row) => OrderingTerm.asc(row.accountJid),
      ]);
  }

  @override
  Future<String?> loadLegacyOmemoState({
    required String principalJid,
    required String accountJid,
  }) async {
    final row =
        await (select(legacyOmemoStates)..where(
              (state) =>
                  state.principalJid.equals(
                    _normalizeXmppAccountJid(principalJid),
                  ) &
                  state.accountJid.equals(_normalizeXmppAccountJid(accountJid)),
            ))
            .getSingleOrNull();
    return row?.stateJson;
  }

  @override
  Stream<String?> watchLegacyOmemoState({
    required String principalJid,
    required String accountJid,
  }) =>
      (select(legacyOmemoStates)..where(
            (row) =>
                row.principalJid.equals(
                  _normalizeXmppAccountJid(principalJid),
                ) &
                row.accountJid.equals(_normalizeXmppAccountJid(accountJid)),
          ))
          .watchSingleOrNull()
          .map((row) => row?.stateJson)
          .distinct();

  @override
  Future<void> saveLegacyOmemoState({
    required String principalJid,
    required String accountJid,
    required String stateJson,
  }) async {
    if (stateJson.isEmpty) {
      throw ArgumentError.value(
        stateJson,
        'stateJson',
        'Legacy OMEMO state must not be empty',
      );
    }
    await into(legacyOmemoStates).insertOnConflictUpdate(
      LegacyOmemoState(
        principalJid: _normalizeXmppAccountJid(principalJid),
        accountJid: _normalizeXmppAccountJid(accountJid),
        stateJson: stateJson,
        updatedAt: DateTime.timestamp(),
      ),
    );
  }

  @override
  Future<void> deleteLegacyOmemoState({
    required String principalJid,
    required String accountJid,
  }) {
    return (delete(legacyOmemoStates)..where(
          (row) =>
              row.principalJid.equals(_normalizeXmppAccountJid(principalJid)) &
              row.accountJid.equals(_normalizeXmppAccountJid(accountJid)),
        ))
        .go();
  }

  @override
  Stream<List<LinkedXmppAccount>> watchLinkedXmppAccounts({
    required String principalJid,
  }) => _linkedXmppAccountsQuery(principalJid).watch();

  @override
  Future<List<LinkedXmppAccount>> getLinkedXmppAccounts({
    required String principalJid,
  }) => _linkedXmppAccountsQuery(principalJid).get();

  @override
  Future<LinkedXmppAccount?> getLinkedXmppAccount({
    required String principalJid,
    required String accountJid,
  }) {
    final normalizedPrincipalJid = _normalizeXmppAccountJid(principalJid);
    final normalizedAccountJid = _normalizeXmppAccountJid(accountJid);
    return (select(linkedXmppAccounts)..where(
          (row) =>
              row.principalJid.equals(normalizedPrincipalJid) &
              row.accountJid.equals(normalizedAccountJid),
        ))
        .getSingleOrNull();
  }

  @override
  Future<void> markLinkedXmppAccountAuthenticated({
    required String principalJid,
    required String accountJid,
  }) async {
    await (update(linkedXmppAccounts)..where(
          (row) =>
              row.principalJid.equals(principalJid) &
              row.accountJid.equals(accountJid) &
              row.authenticatedAt.isNull(),
        ))
        .write(
          LinkedXmppAccountsCompanion(
            authenticatedAt: Value(DateTime.timestamp()),
          ),
        );
  }

  @override
  Future<void> saveLinkedXmppAccount(LinkedXmppAccount account) async {
    final hostOverride = account.hostOverride?.trim();
    final portOverride = account.portOverride;
    final hasEndpointOverride = hostOverride?.isNotEmpty == true;
    if (hasEndpointOverride !=
            (portOverride != null && account.endpointSecurity != null) ||
        (!hasEndpointOverride &&
            (portOverride != null || account.endpointSecurity != null))) {
      throw ArgumentError(
        'Linked XMPP endpoint host, port, and security must be set together.',
      );
    }
    if (portOverride != null && (portOverride < 1 || portOverride > 65535)) {
      throw RangeError.range(portOverride, 1, 65535, 'portOverride');
    }
    await into(linkedXmppAccounts).insertOnConflictUpdate(
      LinkedXmppAccount(
        principalJid: _normalizeXmppAccountJid(account.principalJid),
        accountJid: _normalizeXmppAccountJid(account.accountJid),
        enabled: account.enabled,
        hostOverride: hostOverride?.isEmpty == true ? null : hostOverride,
        portOverride: portOverride,
        endpointSecurity: account.endpointSecurity,
        linkedAt: account.linkedAt.toUtc(),
        authenticatedAt: account.authenticatedAt,
      ),
    );
  }

  @override
  Future<void> deleteLinkedXmppAccount({
    required String principalJid,
    required String accountJid,
  }) async {
    final normalizedPrincipalJid = _normalizeXmppAccountJid(principalJid);
    final normalizedAccountJid = _normalizeXmppAccountJid(accountJid);
    await transaction(() async {
      final deleted =
          await (delete(linkedXmppAccounts)..where(
                (row) =>
                    row.principalJid.equals(normalizedPrincipalJid) &
                    row.accountJid.equals(normalizedAccountJid),
              ))
              .go();
      if (deleted > 0) {
        await (delete(
          invites,
        )..where((row) => row.accountJid.equals(normalizedAccountJid))).go();
      }
    });
  }

  @override
  Future<void> deleteLinkedXmppAccountAndEncryptionState({
    required String principalJid,
    required String accountJid,
  }) async {
    final normalizedPrincipalJid = _normalizeXmppAccountJid(principalJid);
    final normalizedAccountJid = _normalizeXmppAccountJid(accountJid);
    await transaction(() async {
      await deleteLegacyOmemoState(
        principalJid: normalizedPrincipalJid,
        accountJid: normalizedAccountJid,
      );
      await deleteLinkedXmppAccount(
        principalJid: normalizedPrincipalJid,
        accountJid: normalizedAccountJid,
      );
    });
  }

  @override
  Future<LinkedXmppMamSyncState?> getLinkedXmppMamSyncState({
    required String principalJid,
    required String accountJid,
  }) {
    final normalizedPrincipalJid = _normalizeXmppAccountJid(principalJid);
    final normalizedAccountJid = _normalizeXmppAccountJid(accountJid);
    return (select(linkedXmppMamSyncStates)..where(
          (row) =>
              row.principalJid.equals(normalizedPrincipalJid) &
              row.accountJid.equals(normalizedAccountJid),
        ))
        .getSingleOrNull();
  }

  @override
  Future<void> saveLinkedXmppMamSyncState(LinkedXmppMamSyncState state) async {
    final archiveCursor = state.archiveCursor;
    if (archiveCursor?.isEmpty == true) {
      throw ArgumentError.value(
        state.archiveCursor,
        'archiveCursor',
        'MAM archive cursors must be null or non-empty',
      );
    }
    final catchUpCursor = state.catchUpCursor;
    if (catchUpCursor?.isEmpty == true) {
      throw ArgumentError.value(
        state.catchUpCursor,
        'catchUpCursor',
        'MAM catch-up cursors must be null or non-empty',
      );
    }
    await into(linkedXmppMamSyncStates).insertOnConflictUpdate(
      LinkedXmppMamSyncState(
        principalJid: _normalizeXmppAccountJid(state.principalJid),
        accountJid: _normalizeXmppAccountJid(state.accountJid),
        archiveCursor: archiveCursor,
        catchUpCursor: catchUpCursor,
        phase: state.phase,
        catchUpSince: state.catchUpSince?.toUtc(),
        updatedAt: state.updatedAt.toUtc(),
      ),
    );
  }

  @override
  Future<void> savePendingMessageRetraction(
    PendingMessageRetraction request,
  ) async {
    await transaction(() async {
      await into(
        pendingMessageRetractions,
      ).insert(request, mode: InsertMode.insertOrIgnore);
      await customUpdate(
        'DELETE FROM pending_message_retractions WHERE rowid IN ('
        'SELECT r.rowid FROM pending_message_retractions r JOIN chats c ON c.jid = r.chat_id '
        'WHERE c.account_jid IS (SELECT account_jid FROM chats WHERE jid = ?) '
        'ORDER BY r.rowid DESC LIMIT -1 OFFSET 256)',
        variables: [Variable.withString(request.chatId)],
        updates: {pendingMessageRetractions},
      );
    });
  }

  @override
  Future<List<PendingMessageRetraction>> pendingMessageRetractionsFor(
    Message message,
  ) =>
      (select(pendingMessageRetractions)..where(
            (row) =>
                row.chatId.equals(message.chatId) &
                row.referenceId.isIn(message.referenceIds),
          ))
          .get();

  @override
  Future<List<PendingMessageRetraction>> roomRetractionsAwaitingDiscovery(
    String accountJid,
  ) async {
    final rows =
        await (select(pendingMessageRetractions).join([
              innerJoin(
                chats,
                chats.chatId.equalsExp(pendingMessageRetractions.chatId),
                useColumns: false,
              ),
            ])..where(
              chats.accountJid.equals(accountJid) &
                  pendingMessageRetractions.authorEvidence.like(
                    '${PendingRetractionEvidence.discoveryPrefix}%',
                  ),
            ))
            .get();
    return [for (final row in rows) row.readTable(pendingMessageRetractions)];
  }

  @override
  Future<bool> deletePendingMessageRetraction(
    PendingMessageRetraction request,
  ) async => await delete(pendingMessageRetractions).delete(request) != 0;

  @override
  Future<void> saveLinkedXmppPendingMutation(
    LinkedXmppPendingMutation mutation, {
    required int maxRetainedForAccount,
  }) async {
    if (maxRetainedForAccount < 1) {
      throw ArgumentError.value(
        maxRetainedForAccount,
        'maxRetainedForAccount',
        'Pending linked XMPP mutation retention must be positive.',
      );
    }
    final principalJid = _normalizeXmppAccountJid(mutation.principalJid);
    final accountJid = _normalizeXmppAccountJid(mutation.accountJid);
    final chatId = mutation.chatId.trim();
    final senderJid = normalizedBareAddressValue(mutation.senderJid);
    final referenceId = mutation.referenceId.trim();
    final mutationId = mutation.mutationId.trim();
    final stanzaId = normalizeWireMessageReferenceValue(mutation.stanzaId);
    final omemoFingerprint = mutation.omemoFingerprint?.trim();
    if (chatId.isEmpty ||
        senderJid == null ||
        referenceId.isEmpty ||
        mutationId.isEmpty ||
        (mutation.stanzaId != null && stanzaId == null)) {
      throw const FormatException('Invalid linked XMPP mutation.');
    }
    final normalizedMutation = mutation.copyWith(
      principalJid: principalJid,
      accountJid: accountJid,
      chatId: chatId,
      mutationId: mutationId,
      stanzaId: Value(stanzaId),
      referenceId: referenceId,
      senderJid: senderJid,
      omemoFingerprint: Value(
        omemoFingerprint == null || omemoFingerprint.isEmpty
            ? null
            : omemoFingerprint,
      ),
      occurredAt: mutation.occurredAt.toUtc(),
      delayedAt: Value(mutation.delayedAt?.toUtc()),
    );
    await transaction(() async {
      await into(
        linkedXmppPendingMutations,
      ).insertOnConflictUpdate(normalizedMutation);
      final countExpression = linkedXmppPendingMutations.rowId.count();
      final countRow =
          await (selectOnly(linkedXmppPendingMutations)
                ..addColumns([countExpression])
                ..where(
                  linkedXmppPendingMutations.principalJid.equals(principalJid) &
                      linkedXmppPendingMutations.accountJid.equals(accountJid),
                ))
              .getSingle();
      final excess =
          (countRow.read(countExpression) ?? 0) - maxRetainedForAccount;
      if (excess <= 0) {
        return;
      }
      final staleMutations =
          await (select(linkedXmppPendingMutations)
                ..where(
                  (row) =>
                      row.principalJid.equals(principalJid) &
                      row.accountJid.equals(accountJid),
                )
                ..orderBy([(row) => OrderingTerm.asc(row.rowId)])
                ..limit(excess))
              .get();
      for (final staleMutation in staleMutations) {
        await deleteLinkedXmppPendingMutation(staleMutation);
      }
    });
  }

  @override
  Future<List<LinkedXmppPendingMutation>> getLinkedXmppPendingMutations({
    required String principalJid,
    required String accountJid,
    required String chatId,
    required Iterable<String> referenceIds,
  }) {
    final references = referenceIds
        .map((referenceId) => referenceId.trim())
        .where((referenceId) => referenceId.isNotEmpty)
        .toSet();
    if (references.isEmpty) {
      return Future<List<LinkedXmppPendingMutation>>.value(
        const <LinkedXmppPendingMutation>[],
      );
    }
    return (select(linkedXmppPendingMutations)
          ..where(
            (row) =>
                row.principalJid.equals(
                  _normalizeXmppAccountJid(principalJid),
                ) &
                row.accountJid.equals(_normalizeXmppAccountJid(accountJid)) &
                row.chatId.equals(chatId.trim()) &
                row.referenceId.isIn(references),
          )
          ..orderBy([
            (row) => OrderingTerm.asc(row.occurredAt),
            (row) => OrderingTerm.asc(row.mutationId),
          ]))
        .get();
  }

  @override
  Future<void> deleteLinkedXmppPendingMutation(
    LinkedXmppPendingMutation mutation,
  ) =>
      (delete(linkedXmppPendingMutations)..where(
            (row) =>
                row.principalJid.equals(mutation.principalJid) &
                row.accountJid.equals(mutation.accountJid) &
                row.chatId.equals(mutation.chatId) &
                row.mutationId.equals(mutation.mutationId),
          ))
          .go();

  Future<({String? stanzaId, String? originId, String? mucStanzaId})?>
  _replyFieldsForLegacyQuoting({
    required String legacyValue,
    required String chatId,
    int? legacyType,
  }) async {
    final value = legacyValue.trim();
    if (value.isEmpty) {
      return null;
    }
    if (isLegacyWireMessageReferenceValue(value)) {
      return _stableReplyFieldsForLegacyWireReference(
        await _messageForLegacyWireReference(value, chatId: chatId),
      );
    }
    final referencedMessage = await getMessageByProtocolReferenceId(
      value,
      chatId: chatId,
    );
    if (referencedMessage?.trimmedMucStanzaId == value) {
      return (stanzaId: null, originId: null, mucStanzaId: value);
    }
    if (referencedMessage?.trimmedOriginId == value) {
      return (stanzaId: null, originId: value, mucStanzaId: null);
    }
    if (referencedMessage?.trimmedStanzaId == value) {
      return (stanzaId: value, originId: null, mucStanzaId: null);
    }
    const legacyOriginIdType = 1;
    const legacyMucStanzaIdType = 2;
    if (legacyType == legacyOriginIdType) {
      return (stanzaId: null, originId: value, mucStanzaId: null);
    }
    if (legacyType == legacyMucStanzaIdType) {
      return (stanzaId: null, originId: null, mucStanzaId: value);
    }
    return (stanzaId: value, originId: null, mucStanzaId: null);
  }

  Future<void> _updateMessageReplyFields(
    String stanzaId,
    ({String? stanzaId, String? originId, String? mucStanzaId})? fields, {
    required String chatId,
  }) =>
      (update(messages)..where(
            (tbl) => tbl.chatId.equals(chatId) & tbl.stanzaID.equals(stanzaId),
          ))
          .write(
            MessagesCompanion(
              replyStanzaId: Value(fields?.stanzaId),
              replyOriginId: Value(fields?.originId),
              replyMucStanzaId: Value(fields?.mucStanzaId),
            ),
          );

  Future<_LegacyReplyReferenceMessage?> _messageForLegacyWireReference(
    String value, {
    required String chatId,
  }) async {
    final deltaMsgId = deltaMsgIdFromDeviceLocalStanzaId(value);
    if (deltaMsgId != null) {
      final rows = await _legacyReplyReferenceMessagesByDeltaMsgId(
        chatId: chatId,
        deltaMsgId: deltaMsgId,
      );
      if (rows.length == 1) {
        return rows.single;
      }
      if (rows.length > 1) {
        return await _preferredLegacyReplyReferenceDeltaMessage(rows);
      }
    }
    return _legacyReplyReferenceMessageByReferenceId(value, chatId: chatId);
  }

  ({String? stanzaId, String? originId, String? mucStanzaId})?
  _stableReplyFieldsForLegacyWireReference(
    _LegacyReplyReferenceMessage? message,
  ) {
    if (message == null) {
      return null;
    }
    final originId = genuineEmailMessageId(message.originId);
    if (originId != null) {
      return (stanzaId: null, originId: originId, mucStanzaId: null);
    }
    final mucStanzaId = message.trimmedMucStanzaId;
    if (mucStanzaId != null &&
        !isLegacyWireMessageReferenceValue(mucStanzaId)) {
      return (stanzaId: null, originId: null, mucStanzaId: mucStanzaId);
    }
    final stanzaId = message.trimmedStanzaId;
    if (stanzaId != null && !isLegacyWireMessageReferenceValue(stanzaId)) {
      return (stanzaId: stanzaId, originId: null, mucStanzaId: null);
    }
    return null;
  }

  Future<List<_LegacyReplyReferenceMessage>>
  _legacyReplyReferenceMessagesByDeltaMsgId({
    required String chatId,
    required int deltaMsgId,
  }) async {
    final rows = await customSelect(
      '''
SELECT stanza_i_d, chat_jid, body, html_body,
       file_metadata_i_d, origin_i_d, muc_stanza_id, delta_account_id,
       delta_chat_id
FROM messages
WHERE chat_jid = ? AND delta_msg_id = ?
ORDER BY timestamp ASC, stanza_i_d ASC
''',
      variables: [Variable<String>(chatId), Variable<int>(deltaMsgId)],
      readsFrom: {messages},
    ).get();
    return rows
        .map(_legacyReplyReferenceMessageFromRow)
        .toList(growable: false);
  }

  Future<_LegacyReplyReferenceMessage?>
  _legacyReplyReferenceMessageByReferenceId(
    String value, {
    required String chatId,
  }) async {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      return null;
    }
    final rows = await customSelect(
      '''
SELECT stanza_i_d, chat_jid, body, html_body,
       file_metadata_i_d, origin_i_d, muc_stanza_id, delta_account_id,
       delta_chat_id
FROM messages
WHERE chat_jid = ?
  AND (stanza_i_d = ? OR origin_i_d = ? OR muc_stanza_id = ?)
ORDER BY timestamp ASC, stanza_i_d ASC
LIMIT 1
''',
      variables: [
        Variable<String>(chatId),
        Variable<String>(normalized),
        Variable<String>(normalized),
        Variable<String>(normalized),
      ],
      readsFrom: {messages},
    ).get();
    return rows.firstOrNull == null
        ? null
        : _legacyReplyReferenceMessageFromRow(rows.first);
  }

  _LegacyReplyReferenceMessage _legacyReplyReferenceMessageFromRow(
    QueryRow row,
  ) {
    return _LegacyReplyReferenceMessage(
      stanzaId: row.read<String>('stanza_i_d'),
      chatId: row.read<String>('chat_jid'),
      body: row.read<String?>('body'),
      htmlBody: row.read<String?>('html_body'),
      fileMetadataId: row.read<String?>('file_metadata_i_d'),
      originId: row.read<String?>('origin_i_d'),
      mucStanzaId: row.read<String?>('muc_stanza_id'),
      deltaAccountId: row.read<int?>('delta_account_id'),
      deltaChatId: row.read<int?>('delta_chat_id'),
    );
  }

  Future<_LegacyReplyReferenceMessage?>
  _preferredLegacyReplyReferenceDeltaMessage(
    List<_LegacyReplyReferenceMessage> rows,
  ) async {
    return await _preferredLegacyReplyReferenceDeltaMessageBy(
          rows,
          _legacyReplyReferenceMatchesStoredChatAccount,
        ) ??
        await _preferredLegacyReplyReferenceDeltaMessageBy(
          rows,
          _legacyReplyReferenceMatchesSingleContextChatAccount,
        ) ??
        await _preferredLegacyReplyReferenceDeltaMessageBy(
          rows,
          _legacyReplyReferenceChatDeltaIdMatchesMessage,
        ) ??
        _uniqueLegacyReplyReferenceMessageBy(
          rows,
          (row) => row.deltaAccountId == DeltaAccountDefaults.singleContextId,
        ) ??
        _uniqueLegacyReplyReferenceMessageBy(
          rows,
          (row) => genuineEmailMessageId(row.originId) != null,
        );
  }

  Future<_LegacyReplyReferenceMessage?>
  _preferredLegacyReplyReferenceDeltaMessageBy(
    List<_LegacyReplyReferenceMessage> rows,
    Future<bool> Function(_LegacyReplyReferenceMessage row) predicate,
  ) async {
    final matches = <_LegacyReplyReferenceMessage>[];
    for (final row in rows) {
      if (await predicate(row)) {
        matches.add(row);
      }
    }
    if (matches.isEmpty) {
      return null;
    }
    return _preferredDuplicateLegacyReplyReferenceRow(matches);
  }

  _LegacyReplyReferenceMessage? _uniqueLegacyReplyReferenceMessageBy(
    List<_LegacyReplyReferenceMessage> rows,
    bool Function(_LegacyReplyReferenceMessage row) predicate,
  ) {
    _LegacyReplyReferenceMessage? match;
    for (final row in rows) {
      if (!predicate(row)) {
        continue;
      }
      if (match != null) {
        return null;
      }
      match = row;
    }
    return match;
  }

  _LegacyReplyReferenceMessage _preferredDuplicateLegacyReplyReferenceRow(
    List<_LegacyReplyReferenceMessage> rows,
  ) {
    return _uniqueLegacyReplyReferenceMessageBy(
          rows,
          (row) => row.deltaAccountId == DeltaAccountDefaults.singleContextId,
        ) ??
        _uniqueLegacyReplyReferenceMessageBy(
          rows,
          (row) => genuineEmailMessageId(row.originId) != null,
        ) ??
        _uniqueLegacyReplyReferenceMessageBy(
          rows,
          (row) => row.hasStableContent,
        ) ??
        rows.first;
  }

  Future<bool> _legacyReplyReferenceMatchesStoredChatAccount(
    _LegacyReplyReferenceMessage row,
  ) async {
    final deltaChatId = row.deltaChatId;
    final deltaAccountId = row.deltaAccountId;
    if (deltaChatId == null || deltaAccountId == null) {
      return false;
    }
    final mapped = await _emailChatAccountJid(
      deltaAccountId: deltaAccountId,
      deltaChatId: deltaChatId,
    );
    return mapped == row.chatId;
  }

  Future<bool> _legacyReplyReferenceMatchesSingleContextChatAccount(
    _LegacyReplyReferenceMessage row,
  ) async {
    final deltaChatId = row.deltaChatId;
    if (deltaChatId == null) {
      return false;
    }
    final mapped = await _emailChatAccountJid(
      deltaAccountId: DeltaAccountDefaults.singleContextId,
      deltaChatId: deltaChatId,
    );
    return mapped == row.chatId;
  }

  Future<bool> _legacyReplyReferenceChatDeltaIdMatchesMessage(
    _LegacyReplyReferenceMessage row,
  ) async {
    final deltaChatId = row.deltaChatId;
    if (deltaChatId == null) {
      return false;
    }
    final chatRows = await customSelect(
      '''
SELECT delta_chat_id
FROM chats
WHERE jid = ?
LIMIT 1
''',
      variables: [Variable<String>(row.chatId)],
      readsFrom: {chats},
    ).get();
    return chatRows.firstOrNull?.read<int?>('delta_chat_id') == deltaChatId;
  }

  Future<void> _migrateEmailRfc822BodyStatusFromPseudoData() async {
    final rows = await customSelect(
      '''
SELECT stanza_i_d, chat_jid, pseudo_message_data
FROM messages
WHERE pseudo_message_data LIKE ?
''',
      variables: [Variable<String>('%emailRfc822Body%')],
      readsFrom: {messages},
    ).get();
    if (rows.isEmpty) {
      return;
    }
    const converter = MapStringDynamicConverter();
    for (final row in rows) {
      final stanzaId = row.read<String>('stanza_i_d');
      final rawPseudoMessageData = row.read<String?>('pseudo_message_data');
      if (rawPseudoMessageData == null || rawPseudoMessageData.trim().isEmpty) {
        continue;
      }
      final pseudoMessageData = converter.fromSql(rawPseudoMessageData);
      if (!pseudoMessageData.containsKey('emailRfc822Body')) {
        continue;
      }
      final status = pseudoMessageData['emailRfc822Body'] == true
          ? EmailRfc822BodyStatus.hydrated
          : EmailRfc822BodyStatus.unknown;
      final updatedPseudoMessageData = Map<String, dynamic>.from(
        pseudoMessageData,
      )..remove('emailRfc822Body');
      await customStatement(
        '''
UPDATE messages
SET rfc822_body_status = ?,
    pseudo_message_data = ?
WHERE chat_jid = ? AND stanza_i_d = ?
''',
        [
          status.index,
          updatedPseudoMessageData.isEmpty
              ? null
              : converter.toSql(updatedPseudoMessageData),
          row.read<String>('chat_jid'),
          stanzaId,
        ],
      );
    }
  }

  Future<int> clearXmppErrorsFromEmailMessages() {
    const xmppErrors = [MessageError.serviceUnavailable, MessageError.unknown];
    final query = update(messages)
      ..where(
        (tbl) =>
            (tbl.deltaMsgId.isNotNull() | tbl.deltaChatId.isNotNull()) &
            tbl.error.isInValues(xmppErrors),
      );
    return query.write(
      const MessagesCompanion(error: Value(MessageError.none)),
    );
  }

  @override
  Future<void> seedSystemMessageCollections() async {
    final now = DateTime.timestamp().toUtc();
    final collections = SystemMessageCollection.values.map(
      (collection) => MessageCollectionEntry(
        id: collection.id,
        title: null,
        isSystem: true,
        sortOrder: collection.sortOrder,
        createdAt: now,
        updatedAt: now,
        active: true,
      ),
    );
    for (final entry in collections) {
      await into(messageCollections).insertOnConflictUpdate(entry);
    }
  }

  Future<void> _migrateContactPreferencesToPrivateContacts() async {
    final preferences = await select(contactPreferences).get();
    if (preferences.isEmpty) {
      return;
    }
    await batch((batch) {
      for (final preference in preferences) {
        final key = contactDirectoryAddressKey(preference.addressKey);
        if (key.isEmpty) {
          continue;
        }
        final updatedAt = preference.updatedAt.toUtc();
        batch.insert(
          privateContactRecords,
          PrivateContactRecordsCompanion.insert(
            addressKey: key,
            active: const Value(true),
            manual: const Value(false),
            favorited: Value(preference.favorited),
            displayNameOverride: Value(preference.displayNameOverride),
            folderCollectionId: Value(preference.folderCollectionId),
            favoriteUpdatedAt: Value(updatedAt),
            displayNameUpdatedAt: Value(updatedAt),
            folderRuleUpdatedAt: Value(preference.folderRuleUpdatedAt),
            createdAt: Value(updatedAt),
            updatedAt: Value(updatedAt),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  @override
  Stream<List<MessageCollectionEntry>> watchMessageCollections({
    bool includeInactive = false,
    bool includeSystem = true,
  }) {
    return _messageCollectionsQuery(
      includeInactive: includeInactive,
      includeSystem: includeSystem,
    ).watch().map(_sortMessageCollections).distinct(listEquals);
  }

  @override
  Future<List<MessageCollectionEntry>> getMessageCollections({
    bool includeInactive = false,
    bool includeSystem = true,
  }) async => _sortMessageCollections(
    await _messageCollectionsQuery(
      includeInactive: includeInactive,
      includeSystem: includeSystem,
    ).get(),
  );

  SimpleSelectStatement<$MessageCollectionsTable, MessageCollectionEntry>
  _messageCollectionsQuery({
    required bool includeInactive,
    required bool includeSystem,
  }) {
    final query = select(messageCollections);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    if (!includeSystem) {
      query.where((tbl) => tbl.isSystem.equals(false));
    }
    return query;
  }

  List<MessageCollectionEntry> _sortMessageCollections(
    List<MessageCollectionEntry> entries,
  ) {
    final sorted = List<MessageCollectionEntry>.of(entries)
      ..sort((a, b) {
        final systemOrder = (b.isSystem ? 1 : 0).compareTo(a.isSystem ? 1 : 0);
        if (systemOrder != 0) {
          return systemOrder;
        }
        final sortOrder = a.sortOrder.compareTo(b.sortOrder);
        if (sortOrder != 0) {
          return sortOrder;
        }
        final titleOrder = a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        );
        if (titleOrder != 0) {
          return titleOrder;
        }
        return a.id.compareTo(b.id);
      });
    return List<MessageCollectionEntry>.unmodifiable(sorted);
  }

  @override
  Future<MessageCollectionEntry?> getMessageCollection(String collectionId) {
    final normalizedCollectionId = collectionId.trim();
    if (normalizedCollectionId.isEmpty) {
      return Future<MessageCollectionEntry?>.value();
    }
    final query = select(messageCollections)
      ..where((tbl) => tbl.id.equals(normalizedCollectionId));
    return query.getSingleOrNull();
  }

  @override
  Future<void> applyMessageCollectionDefinitionMutation({
    required String collectionId,
    required DateTime updatedAt,
    required bool active,
  }) async {
    final normalizedCollectionId = normalizeCustomMessageCollectionId(
      collectionId,
    );
    if (normalizedCollectionId == null ||
        SystemMessageCollection.isSystemId(normalizedCollectionId)) {
      return;
    }
    final normalizedUpdatedAt = updatedAt.toUtc();
    await transaction(() async {
      final existing = await getMessageCollection(normalizedCollectionId);
      if (existing != null &&
          (normalizedUpdatedAt.isBefore(existing.updatedAt.toUtc()) ||
              (normalizedUpdatedAt == existing.updatedAt.toUtc() &&
                  (!existing.active || active)))) {
        return;
      }
      await into(messageCollections).insertOnConflictUpdate(
        MessageCollectionEntry(
          id: normalizedCollectionId,
          title: null,
          isSystem: false,
          sortOrder: existing?.sortOrder ?? 0,
          createdAt: existing?.createdAt.toUtc() ?? normalizedUpdatedAt,
          updatedAt: normalizedUpdatedAt,
          active: active,
        ),
      );
    });
  }

  @override
  Stream<List<Message>> watchChatMessages(
    String jid, {
    required int start,
    required int end,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) {
    return _chatMessagesSelectable(
      jid: jid,
      filter: filter,
      limit: end,
      offset: start,
    ).watch().map(_filterMessagesForDisplay);
  }

  Expression<bool> _emailExportOwner(String chatId) =>
      messages.chatId.equals(chatId) &
      _timelineDisplayableMessageExpression(messages);

  @override
  Future<List<Message>> getOwnedEmailExportPage(
    String chatId,
    int offset,
    int limit,
  ) =>
      (select(messages)
            ..where((_) => _emailExportOwner(chatId))
            ..orderBy(_timelineMessageOrdering(newestFirst: true))
            ..limit(limit, offset: offset))
          .get();

  @override
  Future<int> countOwnedEmailExportRows(String chatId) async {
    final count = messages.rowId.count();
    final row =
        await (selectOnly(messages)
              ..addColumns([count])
              ..where(_emailExportOwner(chatId)))
            .getSingle();
    return row.read(count)!;
  }

  @override
  Future<List<Message>> getChatMessages(
    String jid, {
    required int start,
    required int end,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final items = await _chatMessagesSelectable(
      jid: jid,
      filter: filter,
      limit: end,
      offset: start,
    ).get();
    return _filterMessagesForDisplay(items);
  }

  Selectable<QueryRow> _relatedChatHistoryPreviewRows({
    required String principalChatId,
    required String principalAccountJid,
  }) {
    const attachmentPresentSql = '''
(messages.file_metadata_i_d IS NOT NULL OR EXISTS (
  SELECT 1 FROM message_attachments
  WHERE message_attachments.chat_jid = messages.chat_jid
    AND message_attachments.message_id = messages.stanza_i_d
))''';
    final attachmentColumns = fileMetadata.$columns
        .map(
          (column) =>
              'preview_file.${column.$name} AS "preview_file.${column.$name}"',
        )
        .join(', ');
    return customSelect(
      '''
WITH principal_chat AS (
  SELECT peer_jid
  FROM chats
  WHERE jid = ?
    AND type = ?
    AND lower(account_jid) = lower(?)
    AND peer_jid IS NOT NULL
), ranked_messages AS (
  SELECT
    chats.jid AS source_chat_id,
    chats.account_jid,
    chats.unread_count,
    chats.last_change_timestamp,
    messages.stanza_i_d AS message_stanza_id,
    messages.sender_jid AS message_sender_jid,
    messages.sender_real_jid AS message_sender_real_jid,
    messages.body AS message_body,
    messages.subject AS message_subject,
    messages.timestamp AS message_timestamp,
    $attachmentPresentSql AS message_has_attachment,
    messages.file_metadata_i_d AS message_file_metadata_id,
    messages.error AS message_error,
    row_number() OVER (
      PARTITION BY chats.jid
      ${_timelineOrderSql(messages, newestFirst: true)}
    ) AS message_rank
  FROM chats
  INNER JOIN messages ON messages.chat_jid = chats.jid
  INNER JOIN principal_chat
    ON lower(chats.peer_jid) = lower(principal_chat.peer_jid)
  WHERE chats.jid <> ?
    AND chats.type = ?
    AND chats.spam = 0
    AND chats.account_jid IS NOT NULL
    AND lower(chats.account_jid) <> lower(?)
    AND messages.provider_spam = 0
    AND ${_visibleMessageSqlPredicate('messages')}
    AND (
      trim(coalesce(messages.body, '')) <> ''
      OR trim(coalesce(messages.subject, '')) <> ''
      OR $attachmentPresentSql
      OR messages.error <> 0
    )
)
SELECT ranked_messages.*, $attachmentColumns
FROM ranked_messages
LEFT JOIN message_attachments AS preview_link
  ON preview_link.chat_jid = ranked_messages.source_chat_id
    AND preview_link.message_id = ranked_messages.message_stanza_id
LEFT JOIN file_metadata AS preview_file
  ON preview_file.id = ranked_messages.message_file_metadata_id
    OR preview_file.id = preview_link.file_metadata_id
WHERE message_rank <= 3
ORDER BY
  CASE WHEN unread_count > 0 THEN 0 ELSE 1 END,
  last_change_timestamp DESC,
  source_chat_id ASC,
  message_rank DESC,
  CASE WHEN preview_file.id = message_file_metadata_id THEN 0 ELSE 1 END,
  preview_link.sort_order ASC,
  preview_file.id ASC
''',
      variables: <Variable<Object>>[
        Variable<String>(principalChatId),
        Variable<int>(ChatType.chat.index),
        Variable<String>(principalAccountJid),
        Variable<String>(principalChatId),
        Variable<int>(ChatType.chat.index),
        Variable<String>(principalAccountJid),
      ],
      readsFrom: {chats, messages, messageAttachments, fileMetadata},
    );
  }

  List<RelatedChatHistoryPreview> _relatedChatHistoryPreviewsFromRows(
    List<QueryRow> rows,
  ) {
    final previews = <String, RelatedChatHistoryPreview>{};
    final rowsByMessage = <(String, String), List<QueryRow>>{};
    for (final row in rows) {
      final key = (
        row.read<String>('source_chat_id'),
        row.read<String>('message_stanza_id'),
      );
      rowsByMessage.putIfAbsent(key, () => []).add(row);
    }
    for (final messageRows in rowsByMessage.values) {
      final row = messageRows.first;
      final chatId = row.read<String>('source_chat_id');
      final accountJid = row.read<String>('account_jid');
      final senderJid = row.read<String>('message_sender_jid');
      final attachments = <String, FileMetadataData>{};
      for (final attachmentRow in messageRows) {
        final attachmentId = attachmentRow.readNullable<String>(
          'preview_file.id',
        );
        if (attachmentId != null && !attachments.containsKey(attachmentId)) {
          attachments[attachmentId] = fileMetadata.map(
            attachmentRow.data,
            tablePrefix: 'preview_file',
          );
        }
      }
      final messageErrorIndex = row.read<int>('message_error');
      final message = RelatedChatHistoryMessagePreview(
        stanzaId: row.read<String>('message_stanza_id'),
        senderJid: senderJid,
        isOutgoing: Message(
          stanzaID: row.read<String>('message_stanza_id'),
          chatId: chatId,
          senderJid: senderJid,
          senderRealJid: row.read<String?>('message_sender_real_jid'),
        ).isFromAccount(accountJid),
        body: row.read<String?>('message_body'),
        subject: row.read<String?>('message_subject'),
        timestamp: row.read<DateTime>('message_timestamp').toUtc(),
        hasAttachment: row.read<bool>('message_has_attachment'),
        error:
            messageErrorIndex >= 0 &&
                messageErrorIndex < MessageError.values.length
            ? MessageError.values[messageErrorIndex]
            : MessageError.unknown,
        attachments: List<FileMetadataData>.unmodifiable(attachments.values),
      );
      final existing = previews[chatId];
      if (existing == null) {
        previews[chatId] = RelatedChatHistoryPreview(
          chatId: chatId,
          accountJid: accountJid,
          unreadCount: row.read<int>('unread_count'),
          lastChangeTimestamp: row
              .read<DateTime>('last_change_timestamp')
              .toUtc(),
          messages: <RelatedChatHistoryMessagePreview>[message],
        );
        continue;
      }
      existing.messages.add(message);
    }
    return previews.values
        .map(
          (preview) => RelatedChatHistoryPreview(
            chatId: preview.chatId,
            accountJid: preview.accountJid,
            unreadCount: preview.unreadCount,
            lastChangeTimestamp: preview.lastChangeTimestamp,
            messages: List<RelatedChatHistoryMessagePreview>.unmodifiable(
              preview.messages,
            ),
          ),
        )
        .toList(growable: false);
  }

  @override
  Stream<List<RelatedChatHistoryPreview>> watchRelatedChatHistoryPreviews({
    required String principalChatId,
    required String principalAccountJid,
  }) {
    return _relatedChatHistoryPreviewRows(
      principalChatId: principalChatId,
      principalAccountJid: principalAccountJid,
    ).watch().map(_relatedChatHistoryPreviewsFromRows);
  }

  @override
  Future<List<RelatedChatHistoryPreview>> getRelatedChatHistoryPreviews({
    required String principalChatId,
    required String principalAccountJid,
  }) async {
    final rows = await _relatedChatHistoryPreviewRows(
      principalChatId: principalChatId,
      principalAccountJid: principalAccountJid,
    ).get();
    return _relatedChatHistoryPreviewsFromRows(rows);
  }

  @override
  Future<List<Message>> getChatMessagesBefore(
    String jid, {
    required DateTime beforeTimestamp,
    required String beforeMessageId,
    int? beforeDeltaMsgId,
    required int limit,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final beforeRowId = await _chatMessageCursorRowId(
      jid: jid,
      filter: filter,
      beforeMessageId: beforeMessageId,
      beforeDeltaMsgId: beforeDeltaMsgId,
    );
    final items = await _chatMessagesBeforeSelectable(
      jid: jid,
      filter: filter,
      limit: limit,
      beforeTimestamp: beforeTimestamp,
      beforeRowId: beforeRowId,
    ).get();
    return _filterMessagesForDisplay(items);
  }

  @override
  Future<int> countChatMessages(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    bool includePseudoMessages = true,
  }) async {
    final countExpression = messages.rowId.count(distinct: true);
    final query = _chatMessagesCountJoin(jid: jid, filter: filter)
      ..addColumns([countExpression]);
    if (!includePseudoMessages) {
      query.where(messages.pseudoMessageType.isNull());
    }
    final row = await query.getSingle();
    return row.read(countExpression) ?? 0;
  }

  @override
  Future<bool> hasSentXmppMessage({
    required String accountJid,
    required String peerJid,
  }) async {
    final account = _normalizeXmppAccountJid(accountJid);
    final peer = _normalizeXmppAccountJid(peerJid);
    final query = selectOnly(messages)
      ..addColumns([messages.rowId])
      ..join([
        innerJoin(
          chats,
          chats.chatId.equalsExp(messages.chatId),
          useColumns: false,
        ),
      ])
      ..where(
        chats.accountJid.equals(account) &
            chats.peerJid.equals(peer) &
            chats.type.equalsValue(ChatType.chat) &
            messages.senderJid.equals(account) &
            messages.deltaMsgId.isNull() &
            messages.deltaChatId.isNull() &
            messages.pseudoMessageType.isNull(),
      )
      ..limit(1);
    return await query.getSingleOrNull() != null;
  }

  @override
  Future<bool> hasDisplayableMessagesForChat(String jid) async {
    final countExpression = messages.rowId.count();
    final query = selectOnly(messages)
      ..addColumns([countExpression])
      ..where(
        messages.chatId.equals(jid) &
            _timelineDisplayableMessageExpression(messages),
      );
    final row = await query.getSingle();
    return (row.read(countExpression) ?? 0) > 0;
  }

  @override
  Future<int> countEmailBackedChatMessages(
    String jid, {
    int? deltaAccountId,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    bool includePseudoMessages = true,
  }) async {
    final countExpression = messages.rowId.count(distinct: true);
    final query = _chatMessagesCountJoin(jid: jid, filter: filter)
      ..addColumns([countExpression])
      ..where(
        messages.deltaChatId.isNotNull() | messages.deltaMsgId.isNotNull(),
      );
    if (!includePseudoMessages) {
      query.where(messages.pseudoMessageType.isNull());
    }
    if (deltaAccountId != null) {
      query.where(messages.deltaAccountId.equals(deltaAccountId));
    }
    final row = await query.getSingle();
    return row.read(countExpression) ?? 0;
  }

  String _providerSpamVisibleSql(String alias) =>
      '($alias.provider_spam = 0 OR EXISTS (SELECT 1 FROM chats '
      'WHERE chats.jid = $alias.chat_jid AND chats.spam = 1))';

  String _visibleMessageSqlPredicate(String alias) =>
      '''
    NOT (
      $alias.received = 0
      AND lower(trim(COALESCE($alias.subject, ''))) =
          'multi device synchronization'
      AND lower(trim(COALESCE($alias.body, ''))) LIKE
          'this message is used to synchronize data between your devices%'
      AND EXISTS (
        SELECT 1
        FROM chats c
        WHERE c.jid = $alias.chat_jid
          AND (
            (
              c.account_jid IS NOT NULL
              AND c.peer_jid IS NOT NULL
              AND lower(trim($alias.sender_jid)) = lower(trim(c.account_jid))
              AND lower(trim($alias.sender_jid)) = lower(trim(c.peer_jid))
            )
            OR (
              $alias.delta_msg_id IS NOT NULL
              AND c.email_address IS NOT NULL
              AND lower(trim($alias.sender_jid)) = lower(trim(c.email_address))
            )
          )
      )
    )
  ''';

  bool _shouldDisplayMessage(Message message, [Chat? chat]) {
    if (chat == null) {
      return true;
    }
    if (message.isEmailBacked) {
      if (message.received) {
        return true;
      }
      return !(sameNormalizedAddressValue(
            message.senderJid,
            chat.emailAddress,
          ) &&
          isMultiDeviceSyncMessage(
            subject: message.subject,
            body: message.body,
          ));
    }
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid != null &&
        peerJid != null &&
        message.isHiddenMultiDeviceSyncMessage(
          accountJid: accountJid,
          peerJid: peerJid,
        )) {
      return false;
    }
    return true;
  }

  String _timelineOrderSql($MessagesTable table, {required bool newestFirst}) {
    final context = GenerationContext.fromDb(this)..hasMultipleTables = true;
    OrderBy(
      _timelineOrdering(table, newestFirst: newestFirst),
    ).writeInto(context);
    return context.sql;
  }

  List<OrderingTerm> _timelineOrdering(
    $MessagesTable table, {
    required bool newestFirst,
  }) => [
    for (final term in _timelineMessageOrdering(newestFirst: newestFirst))
      term(table),
  ];

  List<OrderingTerm Function($MessagesTable)> _timelineMessageOrdering({
    required bool newestFirst,
  }) {
    final mode = newestFirst ? OrderingMode.desc : OrderingMode.asc;
    return [
      (table) => OrderingTerm(expression: table._instantMicros, mode: mode),
      (table) => OrderingTerm(expression: table.rowId, mode: mode),
    ];
  }

  List<Message> _filterMessagesForDisplay(Iterable<Message> messages) {
    return messages.where(_shouldDisplayMessage).toList(growable: false);
  }

  @override
  Future<int> countChatMessagesThrough(
    String jid, {
    required DateTime throughTimestamp,
    required String throughMessageId,
    int? throughDeltaMsgId,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final throughRowId = await _chatMessageCursorRowId(
      jid: jid,
      filter: filter,
      beforeMessageId: throughMessageId,
      beforeDeltaMsgId: throughDeltaMsgId,
    );
    final instant = throughTimestamp.microsecondsSinceEpoch;
    final sameTimestampThrough = throughRowId == null
        ? const Constant(false)
        : messages.rowId.isBiggerOrEqualValue(throughRowId);
    final countExpression = messages.rowId.count(distinct: true);
    final query = _chatMessagesCountJoin(jid: jid, filter: filter)
      ..addColumns([countExpression])
      ..where(
        messages._instantMicros.isBiggerThanValue(instant) |
            (messages._instantMicros.equals(instant) & sameTimestampThrough),
      );
    final row = await query.getSingle();
    return row.read(countExpression) ?? 0;
  }

  Expression<bool> _timelineConversation(
    String jid,
    MessageTimelineFilter filter, {
    required $MessagesTable table,
  }) {
    final own = table.chatId.equals(jid);
    if (filter.isDirect) return own;
    return own | table.rowId.isInQuery(_sharedSentRowIds(Variable(jid)));
  }

  JoinedSelectStatement<HasResultSet, dynamic> _sharedSentRowIds(
    Expression<String> chatId,
  ) {
    final sent = alias(messages, 'shared_sent');
    return _sharedSentRows(chatId, sent)..addColumns([sent.rowId]);
  }

  JoinedSelectStatement<HasResultSet, dynamic> _sharedSentRows(
    Expression<String> chatId,
    $MessagesTable sent,
  ) {
    final viewer = alias(chats, 'shared_viewer');
    return selectOnly(messageParticipants).join([
      innerJoin(
        messageShares,
        messageShares.shareId.equalsExp(messageParticipants.shareId),
        useColumns: false,
      ),
      innerJoin(
        sent,
        sent.deltaAccountId.equalsExp(messageShares.originatorDcAccountId) &
            sent.deltaMsgId.equalsExp(messageShares.originatorDcMsgId),
        useColumns: false,
      ),
      innerJoin(
        viewer,
        viewer.chatId.equalsExp(messageParticipants.contactJid) &
            viewer.type.equals(ChatType.chat.index) &
            viewer.accountJid.equalsExp(sent.senderJid),
        useColumns: false,
      ),
    ])..where(
      messageParticipants.contactJid.equalsExp(chatId) &
          messageParticipants.role.equalsValue(
            MessageParticipantRole.recipient,
          ) &
          messageShares.shareId.like('mailbox:%') &
          sent.providerSpam.equals(false),
    );
  }

  GenerationContext _timelineConversationSql(
    String jid,
    MessageTimelineFilter filter,
  ) {
    final context = GenerationContext.fromDb(this)..hasMultipleTables = true;
    _timelineConversation(
      jid,
      filter,
      table: alias(messages, 'm'),
    ).writeInto(context);
    return context;
  }

  Selectable<Message> _chatMessagesSelectable({
    required String jid,
    required MessageTimelineFilter filter,
    required int limit,
    required int offset,
  }) {
    final conversation = _timelineConversationSql(jid, filter);
    final query = customSelect(
      '''
      SELECT m.*
      FROM messages m
      $_timelineCopyJoinSql
      LEFT JOIN message_shares ms ON ms.share_id = mc.share_id
      LEFT JOIN message_participants mp
        ON mp.share_id = mc.share_id AND mp.contact_jid = ?
      WHERE (${conversation.sql})
        AND ${_visibleMessageSqlPredicate('m')}
        AND ${_providerSpamVisibleSql('m')}
        AND (
          CASE WHEN ? = 0 THEN
            (mc.share_id IS NULL OR COALESCE(ms.participant_count, 0) <= 2)
          ELSE
            (mc.share_id IS NULL OR mp.contact_jid IS NOT NULL)
          END
        )
      ${_timelineOrderSql(alias(messages, 'm'), newestFirst: true)}
      LIMIT ?
      OFFSET ?
      ''',
      variables: [
        Variable<String>(jid),
        ...conversation.introducedVariables,
        Variable<int>(filter.index),
        Variable<int>(limit),
        Variable<int>(offset),
      ],
      readsFrom: {
        messages,
        messageCopies,
        messageShares,
        messageParticipants,
        messageAttachments,
        chats,
      },
    );
    return query.map((row) => messages.map(row.data));
  }

  JoinedSelectStatement<HasResultSet, dynamic> _chatMessagesCountJoin({
    required String jid,
    required MessageTimelineFilter filter,
  }) {
    final query = selectOnly(messages).join(_chatMessageShareJoins(jid))
      ..where(
        _timelineConversation(jid, filter, table: messages) &
            _timelineDisplayableMessageExpression(messages) &
            _timelineShareFilterExpression(filter),
      );
    return query;
  }

  Selectable<Message> _chatMessagesBeforeSelectable({
    required String jid,
    required MessageTimelineFilter filter,
    required int limit,
    required DateTime beforeTimestamp,
    required int? beforeRowId,
  }) {
    final instant = beforeTimestamp.microsecondsSinceEpoch;
    final Expression<bool> sameTimestampBefore;
    if (beforeRowId != null) {
      sameTimestampBefore = messages.rowId.isSmallerThanValue(beforeRowId);
    } else {
      sameTimestampBefore = const Constant(false);
    }
    final query = _chatMessagesJoin(jid: jid, filter: filter)
      ..where(
        messages._instantMicros.isSmallerThanValue(instant) |
            (messages._instantMicros.equals(instant) & sameTimestampBefore),
      )
      ..orderBy(_timelineOrdering(messages, newestFirst: true))
      ..limit(limit);
    return query.map((row) => row.readTable(messages));
  }

  JoinedSelectStatement<HasResultSet, dynamic> _chatMessagesJoin({
    required String jid,
    required MessageTimelineFilter filter,
  }) {
    final query = select(messages).join(_chatMessageShareJoins(jid))
      ..where(
        _timelineConversation(jid, filter, table: messages) &
            _timelineDisplayableMessageExpression(messages) &
            _timelineShareFilterExpression(filter),
      );
    return query;
  }

  Expression<bool> _copyLocator(
    $MessageCopiesTable copy,
    $MessagesTable message,
  ) =>
      copy.dcMsgId.equalsExp(message.deltaMsgId) &
      copy.dcAccountId.equalsExp(message.deltaAccountId);

  Expression<bool> _sentByChatAccount($MessagesTable message) => existsQuery(
    selectOnly(chats)
      ..addColumns([chats.chatId])
      ..where(
        chats.chatId.equalsExp(message.chatId) &
            chats.accountJid.trim().equalsExp(const Constant('')).not() &
            chats.accountJid.trim().lower().equalsExp(
              message.senderJid.trim().lower(),
            ),
      ),
  );

  Expression<bool> _sentMessageCopy(
    $MessageCopiesTable copy,
    $MessagesTable message,
  ) => _copyLocator(copy, message) & _sentByChatAccount(message);

  String get _timelineCopyJoinSql {
    final context = GenerationContext.fromDb(this)..hasMultipleTables = true;
    _sentMessageCopy(
      alias(messageCopies, 'mc'),
      alias(messages, 'm'),
    ).writeInto(context);
    return 'LEFT JOIN message_copies mc ON ${context.sql}';
  }

  List<Join> _chatMessageShareJoins(String jid) {
    return [
      leftOuterJoin(messageCopies, _sentMessageCopy(messageCopies, messages)),
      leftOuterJoin(
        messageShares,
        messageShares.shareId.equalsExp(messageCopies.shareId),
      ),
      leftOuterJoin(
        messageParticipants,
        messageParticipants.shareId.equalsExp(messageCopies.shareId) &
            messageParticipants.contactJid.equals(jid),
      ),
    ];
  }

  Expression<bool> _timelineDisplayableMessageExpression(
    $MessagesTable messageTable,
  ) {
    return _timelineVisibleSyncMessageExpression(messageTable) &
        (messageTable.providerSpam.equals(false) |
            existsQuery(
              selectOnly(chats)
                ..addColumns([const Constant(1)])
                ..where(
                  chats.chatId.equalsExp(messageTable.chatId) &
                      chats.spam.equals(true),
                ),
            ));
  }

  Expression<bool> _timelineVisibleSyncMessageExpression(
    $MessagesTable messageTable,
  ) {
    final normalizedSender = coalesce<String>([
      messageTable.senderJid,
      const Constant(''),
    ]).trim().lower();
    final normalizedChat = coalesce<String>([
      messageTable.chatId,
      const Constant(''),
    ]).trim().lower();
    final normalizedSubject = coalesce<String>([
      messageTable.subject,
      const Constant(''),
    ]).trim().lower();
    final normalizedBody = coalesce<String>([
      messageTable.body,
      const Constant(''),
    ]).trim().lower();
    final hiddenSyncMessage =
        messageTable.received.equals(false) &
        normalizedSender.equalsExp(normalizedChat) &
        normalizedSubject.equals('multi device synchronization') &
        normalizedBody.like(
          'this message is used to synchronize data between your devices%',
        );
    return hiddenSyncMessage.not();
  }

  Expression<bool> _timelineShareFilterExpression(
    MessageTimelineFilter filter,
  ) {
    if (filter.isDirect) {
      return messageCopies.shareId.isNull() |
          coalesce<int>([
            messageShares.participantCount,
            const Constant(0),
          ]).isSmallerOrEqualValue(2);
    }
    return messageCopies.shareId.isNull() |
        messageParticipants.contactJid.isNotNull();
  }

  Future<int?> _chatMessageCursorRowId({
    required String jid,
    required MessageTimelineFilter filter,
    required String beforeMessageId,
    int? beforeDeltaMsgId,
  }) async {
    if (beforeMessageId.trim().isNotEmpty) {
      final row =
          await (_chatMessagesCountJoin(jid: jid, filter: filter)
                ..addColumns([messages.rowId])
                ..where(messages.stanzaID.equals(beforeMessageId)))
              .getSingleOrNull();
      final rowId = row?.read(messages.rowId);
      if (rowId != null) {
        return rowId;
      }
    }
    if (beforeDeltaMsgId == null || beforeDeltaMsgId <= 0) {
      return null;
    }
    final row =
        await (_chatMessagesCountJoin(jid: jid, filter: filter)
              ..addColumns([messages.rowId])
              ..where(messages.deltaMsgId.equals(beforeDeltaMsgId))
              ..orderBy([
                OrderingTerm(
                  expression: messages.rowId,
                  mode: OrderingMode.desc,
                ),
              ]))
            .getSingleOrNull();
    return row?.read(messages.rowId);
  }

  @override
  Future<List<Message>> getAllMessagesForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    if (!filter.isDirect) {
      final query = _chatMessagesJoin(jid: jid, filter: filter)
        ..orderBy(_timelineOrdering(messages, newestFirst: false));
      return _filterMessagesForDisplay(
        await query.map((r) => r.readTable(messages)).get(),
      );
    }
    final query = select(messages)
      ..where((tbl) => tbl.chatId.equals(jid))
      ..orderBy(_timelineMessageOrdering(newestFirst: false));
    final rows = await query.get();
    return _filterMessagesForDisplay(rows);
  }

  @override
  Future<List<MessageDeltaSnapshot>> getMessageDeltaSnapshot(
    String jid, {
    int? deltaAccountId,
  }) async {
    final query = selectOnly(messages)
      ..addColumns([messages.stanzaID, messages.deltaMsgId, messages.displayed])
      ..where(messages.chatId.equals(jid));
    if (deltaAccountId != null) {
      query.where(messages.deltaAccountId.equals(deltaAccountId));
    }
    final rows = await query.get();
    final snapshots = <MessageDeltaSnapshot>[];
    for (final row in rows) {
      final messageId = row.read(messages.stanzaID);
      if (messageId == null || messageId.isEmpty) {
        throw StateError('Stored message has no stanza ID.');
      }
      snapshots.add(
        MessageDeltaSnapshot(
          messageId: messageId,
          deltaMsgId: row.read(messages.deltaMsgId),
          displayed: row.read(messages.displayed) ?? false,
        ),
      );
    }
    return snapshots;
  }

  @override
  Future<void> deleteMessagesByStanzaIds(
    Iterable<String> stanzaIds, {
    required String chatId,
  }) async {
    final metadataIds = await transaction(() async {
      final selected = await _messagesForDeletion(chatId, stanzaIds);
      return _deleteMessageRows(chatId, selected);
    });
    for (final id in metadataIds) {
      await _deleteFileMetadataIfOrphaned(id);
    }
  }

  @override
  Future<Set<String>> applyNativeEmailChatDeletion(
    int accountId,
    int nativeChatId, {
    required Future<String?> Function() detachMappedChat,
  }) async {
    final affected = <String>{};
    final orphanIds = await transaction(() async {
      final metadata = <String>{};
      final ids = await customSelect(
        'SELECT DISTINCT chat_jid FROM messages WHERE delta_account_id = ? AND delta_chat_id = ?',
        variables: [
          Variable.withInt(accountId),
          Variable.withInt(nativeChatId),
        ],
        readsFrom: {messages},
      ).get();
      for (final row in ids) {
        final chatId = row.read<String>('chat_jid');
        affected.add(chatId);
        while (true) {
          final selected =
              await (select(messages)
                    ..where(
                      (m) =>
                          m.chatId.equals(chatId) &
                          m.deltaAccountId.equals(accountId) &
                          m.deltaChatId.equals(nativeChatId) &
                          const CustomExpression<int>(
                            r"json_extract(pseudo_message_data, '$.emailNativeGroupId')",
                          ).equals(nativeChatId),
                    )
                    ..limit(100))
                  .get();
          if (selected.isEmpty) break;
          metadata.addAll(await _deleteMessageRows(chatId, selected));
        }
      }
      final detached = await detachMappedChat();
      if (detached != null) affected.add(detached);
      return metadata;
    });
    for (final id in orphanIds) {
      await _deleteFileMetadataIfOrphaned(id);
    }
    return affected;
  }

  @override
  Future<ChatDeletionSelection> captureChatDeletion(String chatId) =>
      transaction(() async {
        final chat = await getChat(chatId);
        if (chat == null) {
          throw const FormatException('Missing conversation for deletion.');
        }
        final selected = await (select(
          messages,
        )..where((row) => row.chatId.equals(chatId))).get();
        DateTime? archiveBefore;
        for (final message in selected) {
          final timestamp = message.archiveTimestamp;
          if (timestamp != null &&
              (archiveBefore == null || timestamp.isAfter(archiveBefore))) {
            archiveBefore = timestamp;
          }
        }
        return ChatDeletionSelection(
          chatId: chatId,
          messageIds: selected.map((message) => message.stanzaID).toList(),
          archiveBefore: archiveBefore,
          deletesFromMailbox:
              !chat.isDetachedArchive &&
              selected.any((message) => message.deltaMsgId != null),
        );
      });

  @override
  Future<void> deleteMessagesLocally({
    required ChatDeletionSelection selection,
    bool removeChat = false,
  }) async {
    final metadataIds = await transaction(() async {
      final chat = await getChat(selection.chatId);
      if (chat == null) return <String>{};
      final scope = _messageDeletionScope(chat);
      final selected = await _messagesForDeletion(
        chat.chatId,
        selection.messageIds,
      );
      if (!chat.isDetachedArchive &&
          selected.any(
            (message) =>
                message.isEmailBacked &&
                !message.isLocalPendingEmailFailureForChat(chat),
          )) {
        throw const FormatException('Email deletion requires Core acceptance.');
      }
      if (scope != null) {
        for (final message in selected) {
          if (message.isEmailBacked) continue;
          await into(messageDeletions).insert(
            MessageDeletionsCompanion.insert(
              accountJid: scope.accountJid,
              peerJid: scope.peerJid,
              senderJid: Value(_messageDeletionSenderKey(message.senderJid)),
              stanzaId: Value(message.stanzaID),
              omemoEnvelopeDigest: Value(
                message.omemoFingerprint == null
                    ? null
                    : message.omemoEnvelopeDigest,
              ),
              originId: Value(message.trimmedOriginId),
              mucStanzaId: Value(message.trimmedMucStanzaId),
              serverStanzaId: Value(message.serverStanzaId),
              serverStanzaBy: Value(message.serverStanzaBy),
            ),
          );
        }
        if (removeChat) {
          await into(messageDeletions).insert(
            MessageDeletionsCompanion.insert(
              accountJid: scope.accountJid,
              peerJid: scope.peerJid,
              beforeArchiveTime: Value(selection.archiveBefore),
              removeChat: const Value(true),
            ),
          );
        }
      }
      final retired = await _deleteMessageRows(chat.chatId, selected);
      if (removeChat) await _removeEmptyDeletedChat(chat.chatId);
      return retired;
    });
    for (final id in metadataIds) {
      await _deleteFileMetadataIfOrphaned(id);
    }
  }

  @override
  Future<bool> isConversationDeleted({
    required String accountJid,
    required String peerJid,
  }) async =>
      await (select(messageDeletions)
            ..where(
              (row) =>
                  row.accountJid.equals(accountJid) &
                  row.peerJid.equals(peerJid) &
                  row.removeChat.equals(true),
            )
            ..limit(1))
          .getSingleOrNull() !=
      null;

  String _messageDeletionSenderKey(String senderJid) {
    final parsed = parseJid(senderJid);
    if (parsed == null) {
      throw const FormatException('Invalid deletion sender identity.');
    }
    xmppDomainToAscii(parsed.domain);
    final bare = parsed.toBare().toString().toLowerCase();
    return parsed.resource.isEmpty ? bare : '$bare/${parsed.resource}';
  }

  ({String accountJid, String peerJid})? _messageDeletionScope(Chat chat) {
    if (chat.isDetachedArchive ||
        chat.isAxichatWelcomeThread ||
        chat.type == ChatType.note) {
      return null;
    }
    final accountJid = chat.transport.isEmail
        ? MessageTransport.email.addressKey(chat.accountJid)
        : validatedAccountAddress(chat.accountJid);
    final peerJid = chat.transport.addressKey(chat.peerJid);
    if (accountJid == null || peerJid == null) {
      throw const FormatException('Missing deletion conversation identity.');
    }
    return (accountJid: accountJid, peerJid: peerJid);
  }

  @override
  Future<bool> isDeletedMessageReference({
    required String chatId,
    required String senderJid,
    required String referenceId,
  }) async {
    final reference = normalizeWireMessageReferenceValue(referenceId);
    final chat = await getChat(chatId);
    if (reference == null || chat == null) {
      throw const FormatException('Missing mutation target identity.');
    }
    final scope = _messageDeletionScope(chat);
    if (scope == null) return false;
    return await (select(messageDeletions)
              ..where(
                (row) =>
                    row.accountJid.equals(scope.accountJid) &
                    row.peerJid.equals(scope.peerJid) &
                    row.senderJid.equals(_messageDeletionSenderKey(senderJid)) &
                    (row.stanzaId.equals(reference) |
                        row.originId.equals(reference) |
                        row.mucStanzaId.equals(reference) |
                        (row.serverStanzaId.equals(reference) &
                            row.serverStanzaBy.equals(scope.accountJid))),
              )
              ..limit(1))
            .getSingleOrNull() !=
        null;
  }

  @override
  Future<bool> isMessageDeleted(Message message, {required Chat chat}) async {
    if (message.isEmailBacked) return false;
    final scope = _messageDeletionScope(chat);
    if (scope == null) return false;
    return await (select(messageDeletions)
              ..where((row) {
                Expression<bool> reference = row.stanzaId.equals(
                  message.stanzaID,
                );
                final digest = message.omemoEnvelopeDigest;
                if (digest != null && digest.isNotEmpty) {
                  reference =
                      reference | row.omemoEnvelopeDigest.equals(digest);
                }
                final originId = message.trimmedOriginId;
                if (originId != null) {
                  reference = reference | row.originId.equals(originId);
                }
                final mucId = message.trimmedMucStanzaId;
                if (mucId != null) {
                  reference = reference | row.mucStanzaId.equals(mucId);
                }
                final serverId = message.serverStanzaId;
                final serverBy = message.serverStanzaBy;
                if (serverId != null && serverBy != null) {
                  reference =
                      reference |
                      (row.serverStanzaId.equals(serverId) &
                          row.serverStanzaBy.equals(serverBy));
                }
                var match =
                    row.senderJid.equals(
                      _messageDeletionSenderKey(message.senderJid),
                    ) &
                    reference;
                final archiveTimestamp = message.archiveTimestamp;
                if (archiveTimestamp != null) {
                  match =
                      match |
                      (row.removeChat.equals(true) &
                          row.beforeArchiveTime.isBiggerThanValue(
                            archiveTimestamp,
                          ));
                }
                return row.accountJid.equals(scope.accountJid) &
                    row.peerJid.equals(scope.peerJid) &
                    match;
              })
              ..limit(1))
            .getSingleOrNull() !=
        null;
  }

  @override
  Future<bool> discardEmptyChatForDeletedReplay(
    Message message, {
    required Chat chat,
    Iterable<String> mutationTargetIds = const [],
  }) => transaction(() async {
    var deleted = await isMessageDeleted(message, chat: chat);
    for (final referenceId in mutationTargetIds) {
      if (deleted) break;
      deleted = await isDeletedMessageReference(
        chatId: chat.chatId,
        senderJid: message.senderJid,
        referenceId: referenceId,
      );
    }
    if (!deleted) return false;
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid == null || peerJid == null) {
      throw const FormatException('Missing replay conversation identity.');
    }
    if (await isConversationDeleted(accountJid: accountJid, peerJid: peerJid)) {
      await _removeEmptyDeletedChat(chat.chatId);
    }
    return true;
  });

  Future<void> _removeEmptyDeletedChat(String chatId) async {
    if (await (select(messages)
              ..where((row) => row.chatId.equals(chatId))
              ..limit(1))
            .getSingleOrNull() !=
        null) {
      return;
    }
    await (delete(
      emailChatAccounts,
    )..where((row) => row.chatId.equals(chatId))).go();
    await (delete(chats)..where((row) => row.chatId.equals(chatId))).go();
  }

  Iterable<List<T>> _messageDeletionBatches<T>(Iterable<T> values) sync* {
    const batchSize = 100;
    final items = values.toList(growable: false);
    for (var start = 0; start < items.length; start += batchSize) {
      final end = start + batchSize;
      yield items.sublist(start, end < items.length ? end : items.length);
    }
  }

  Future<List<Message>> _messagesForDeletion(
    String chatId,
    Iterable<String> messageIds,
  ) async {
    final selected = <Message>[];
    for (final batch in _messageDeletionBatches(messageIds.toSet())) {
      selected.addAll(
        await (select(messages)..where(
              (row) => row.chatId.equals(chatId) & row.stanzaID.isIn(batch),
            ))
            .get(),
      );
    }
    return selected;
  }

  Future<Set<String>> _deleteMessageRows(
    String chatId,
    List<Message> selected,
  ) async {
    if (selected.isEmpty) return const <String>{};
    final metadataIds = <String>{};
    final shareIds = <String>{};
    final affectedChats = {chatId};
    for (final batch in _messageDeletionBatches(selected)) {
      final ids = batch.map((message) => message.stanzaID).toList();
      final references = batch
          .expand((message) => message.referenceIds)
          .toSet();
      metadataIds.addAll(
        batch.map((message) => message.fileMetadataID).whereType<String>(),
      );
      final attachments =
          await (select(messageAttachments)..where(
                (row) => row.chatId.equals(chatId) & row.messageId.isIn(ids),
              ))
              .get();
      metadataIds.addAll(
        attachments.map((attachment) => attachment.fileMetadataId),
      );
      await reactionsAccessor.deleteByMessages(ids, chatId: chatId);
      await reactionsAccessor.deleteStatesByMessages(ids, chatId: chatId);
      await (delete(messageCollectionMemberships)..where(
            (row) => row.chatId.equals(chatId) & row.messageStanzaId.isIn(ids),
          ))
          .go();
      final xmppReferences = <String>{};
      final nativeIdsByAccount = <int, Set<int>>{};
      final emailReferencesByAccount = <int, Set<String>>{};
      for (final message in batch) {
        if (!message.isEmailBacked) {
          xmppReferences.addAll(message.referenceIds);
          continue;
        }
        final accountId = message.deltaAccountId;
        final nativeId = message.deltaMsgId;
        if (accountId == null || nativeId == null) {
          continue;
        }
        nativeIdsByAccount.putIfAbsent(accountId, () => {}).add(nativeId);
        final references = emailReferencesByAccount.putIfAbsent(
          accountId,
          () => {},
        );
        final reference = message.collectionReference(isGroupChat: false);
        if (reference != null) {
          references.add(reference.value);
        }
      }
      if (xmppReferences.isNotEmpty) {
        await (delete(messageCollectionMemberships)..where(
              (row) =>
                  row.chatId.equals(chatId) &
                  row.messageStanzaId.isNull() &
                  row.deltaAccountId.isNull() &
                  row.messageReferenceId.isIn(xmppReferences),
            ))
            .go();
      }
      for (final entry in nativeIdsByAccount.entries) {
        final emailReferences = emailReferencesByAccount[entry.key]!;
        await (delete(messageCollectionMemberships)..where((row) {
              var match =
                  row.deltaAccountId.equals(entry.key) &
                  row.deltaMsgId.isIn(entry.value);
              if (emailReferences.isNotEmpty) {
                match =
                    match |
                    (row.deltaMsgId.isNull() &
                        (row.deltaAccountId.equals(entry.key) |
                            row.deltaAccountId.isNull()) &
                        (row.messageOriginId.isIn(emailReferences) |
                            row.messageReferenceId.isIn(emailReferences)));
              }
              return row.chatId.equals(chatId) &
                  row.messageStanzaId.isNull() &
                  match;
            }))
            .go();
      }
      await (delete(messageAttachments)..where(
            (row) => row.chatId.equals(chatId) & row.messageId.isIn(ids),
          ))
          .go();
      await (delete(messagePins)..where(
            (row) =>
                row.chatId.equals(chatId) &
                row.messageReferenceId.isIn(references),
          ))
          .go();
      await (delete(pinnedMessages)..where(
            (row) =>
                row.chatId.equals(chatId) &
                row.messageStanzaId.isIn(references),
          ))
          .go();
      await (delete(mdsDisplayedCursors)..where(
            (row) => row.chatId.equals(chatId) & row.messageStanzaId.isIn(ids),
          ))
          .go();
      await (delete(
            messages,
          )..where((row) => row.chatId.equals(chatId) & row.stanzaID.isIn(ids)))
          .go();
      for (final message in batch) {
        final accountId = message.deltaAccountId;
        final nativeId = message.deltaMsgId;
        if (accountId == null || nativeId == null) continue;
        if (await (select(messages)
                  ..where(
                    (row) =>
                        row.deltaAccountId.equals(accountId) &
                        row.deltaMsgId.equals(nativeId),
                  )
                  ..limit(1))
                .getSingleOrNull() !=
            null) {
          continue;
        }
        final copies =
            await (select(messageCopies)..where(
                  (row) =>
                      row.dcAccountId.equals(accountId) &
                      row.dcMsgId.equals(nativeId),
                ))
                .get();
        shareIds.addAll(copies.map((copy) => copy.shareId));
        await (delete(messageCopies)..where(
              (row) =>
                  row.dcAccountId.equals(accountId) &
                  row.dcMsgId.equals(nativeId),
            ))
            .go();
      }
    }
    for (final batch in _messageDeletionBatches(shareIds)) {
      final remaining = await (select(
        messageCopies,
      )..where((row) => row.shareId.isIn(batch))).get();
      final expired = batch.toSet().difference(
        remaining.map((copy) => copy.shareId).toSet(),
      );
      final projected =
          await (select(messageParticipants)..where(
                (p) =>
                    p.shareId.isIn(
                      expired.where((id) => id.startsWith('mailbox:')),
                    ) &
                    p.role.equalsValue(MessageParticipantRole.recipient),
              ))
              .get();
      affectedChats.addAll(projected.map((p) => p.contactJid));
      await (delete(
        messageParticipants,
      )..where((row) => row.shareId.isIn(expired))).go();
      await (delete(
        messageShares,
      )..where((row) => row.shareId.isIn(expired))).go();
    }
    for (final id in affectedChats) {
      await _refreshChatSummaryAfterMessageRemoval(jid: id);
    }
    return metadataIds;
  }

  @override
  Stream<List<Message>> watchSearchChatMessages({
    required String chatId,
    String? query,
    String? subject,
    bool excludeSubject = false,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    String? collectionId,
    EmailRecipientFilter? recipient,
    EmailRecipientFilter? sender,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
    int limit = 200,
    bool ascending = false,
  }) =>
      tableUpdates(
            TableUpdateQuery.allOf([
              TableUpdateQuery.onTable(messages),
              TableUpdateQuery.onTable(messageCopies),
              TableUpdateQuery.onTable(messageShares),
              TableUpdateQuery.onTable(messageParticipants),
              TableUpdateQuery.onTable(messageCollectionMemberships),
              TableUpdateQuery.onTable(chats),
              TableUpdateQuery.onTable(privateContactRecords),
              TableUpdateQuery.onTable(messageCollections),
              TableUpdateQuery.onTable(emailRecipients),
              TableUpdateQuery.onTable(recipientFolderRules),
              TableUpdateQuery.onTable(blocklist),
              TableUpdateQuery.onTable(emailBlocklist),
              TableUpdateQuery.onTable(roster),
            ]),
          )
          .startWith(const <TableUpdate>{})
          .asyncMap(
            (_) => searchChatMessages(
              chatId: chatId,
              query: query,
              subject: subject,
              excludeSubject: excludeSubject,
              filter: filter,
              collectionId: collectionId,
              recipient: recipient,
              sender: sender,
              unknownSenderPolicy: unknownSenderPolicy,
              ownedSenderAddresses: ownedSenderAddresses,
              requestPlacements: requestPlacements,
              limit: limit,
              ascending: ascending,
            ),
          );

  @override
  Future<List<Message>> searchChatMessages({
    required String chatId,
    String? query,
    String? subject,
    bool excludeSubject = false,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    String? collectionId,
    EmailRecipientFilter? recipient,
    EmailRecipientFilter? sender,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
    int limit = 200,
    bool ascending = false,
  }) async {
    final normalizedQuery = query?.trim().toLowerCase() ?? '';
    final normalizedSubject = subject?.trim().toLowerCase() ?? '';
    final normalizedCollectionId = collectionId?.trim() ?? '';
    final hasAddressFilter = recipient != null || sender != null;
    final hasQuery = normalizedQuery.isNotEmpty;
    final hasSubject = normalizedSubject.isNotEmpty;
    final hasCollectionFilter = normalizedCollectionId.isNotEmpty;
    if (!hasQuery && !hasSubject && !hasCollectionFilter && !hasAddressFilter) {
      return const [];
    }
    final ruleChat = hasCollectionFilter ? await getChat(chatId) : null;
    final ruleAddressKeys = ruleChat == null
        ? const <String>{}
        : ruleChat.contactFolderAddressKeys;
    final contactRules = ruleAddressKeys.isEmpty
        ? const <PrivateContactRecord>[]
        : await _activeContactFolderRuleRecords(
            collectionId: normalizedCollectionId,
          );
    final matchesContactRule = contactRules.any(
      (record) => ruleAddressKeys.contains(
        contactDirectoryAddressKey(record.addressKey),
      ),
    );
    const subjectExpression =
        "COALESCE(NULLIF(TRIM(m.subject), ''), ms.subject)";
    final ftsQuery = hasQuery ? _escapeFtsQuery(normalizedQuery) : '';
    final filterValue = filter.index;
    final orderClause = ascending ? 'ASC' : 'DESC';
    final subjectPattern = hasSubject
        ? '%${_escapeLikePattern(normalizedSubject)}%'
        : '%';
    final ftsJoin = hasQuery
        ? 'JOIN messages_fts ON messages_fts.rowid = m.rowid'
        : '';
    final ftsClause = hasQuery ? 'AND messages_fts MATCH ?' : '';
    final recipientContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    if (hasAddressFilter) {
      existsQuery(
        _recipientMessages(
          chatId: chatId,
          address: recipient?.address,
          accountJid: recipient?.accountJid,
          bySender: recipient == null,
          sender: sender,
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
        )..where(
          messages.stanzaID.equalsExp(
            const CustomExpression<String>('m.stanza_i_d'),
          ),
        ),
      ).writeInto(recipientContext);
    }
    final ruleContext = GenerationContext.fromDb(this)
      ..hasMultipleTables = true;
    if (hasCollectionFilter) {
      existsQuery(
        _recipientMessages(
          includeFrom: true,
          chatId: chatId,
          unknownSenderPolicy: unknownSenderPolicy,
          ownedSenderAddresses: ownedSenderAddresses,
          requestPlacements: requestPlacements,
        )..where(
          messages.stanzaID.equalsExp(
                const CustomExpression<String>('m.stanza_i_d'),
              ) &
              _recipientRuleMembership(Variable(normalizedCollectionId)),
        ),
      ).writeInto(ruleContext);
    }
    final collectionClause = hasCollectionFilter
        ? '''
        AND (EXISTS (
          SELECT 1
          FROM message_collection_memberships mcm
          WHERE mcm.collection_id = ?
            AND mcm.chat_id = m.chat_jid
            AND mcm.active = 1
            AND (
              mcm.message_reference_id = m.stanza_i_d OR
              mcm.message_reference_id = m.origin_i_d OR
              mcm.message_reference_id = m.muc_stanza_id OR
              (
                mcm.message_stanza_id IS NOT NULL AND
                mcm.message_stanza_id = m.stanza_i_d
              ) OR
              (
                mcm.message_origin_id IS NOT NULL AND
                mcm.message_origin_id = m.origin_i_d
              ) OR
              (
                mcm.message_muc_stanza_id IS NOT NULL AND
                mcm.message_muc_stanza_id = m.muc_stanza_id
              ) OR
              (
                mcm.delta_msg_id IS NOT NULL AND
                mcm.delta_account_id IS NOT NULL AND
                m.delta_msg_id = mcm.delta_msg_id AND
                m.delta_account_id = mcm.delta_account_id
              )
            )
        ) OR (? = 1 AND m.retracted = 0 AND m.timestamp IS NOT NULL)
          OR (${ruleContext.sql}))
        '''
        : '';
    final conversation = _timelineConversationSql(chatId, filter);
    final selectedColumns = hasAddressFilter
        ? 'm.chat_jid AS chat_id, m.stanza_i_d AS message_id, '
              'm.origin_i_d AS raw_origin, m.sender_jid AS raw_sender'
        : 'm.*';
    final sql =
        '''
      SELECT $selectedColumns
      FROM messages m
      $ftsJoin
      $_timelineCopyJoinSql
      LEFT JOIN message_shares ms ON ms.share_id = mc.share_id
      LEFT JOIN message_participants mp
        ON mp.share_id = mc.share_id AND mp.contact_jid = ?
      WHERE (${conversation.sql})
        $ftsClause
        AND m.retracted = 0
        $collectionClause
        ${!hasAddressFilter ? '' : 'AND (${recipientContext.sql})'}
        AND ${_providerSpamVisibleSql('m')}
        AND (
          CASE WHEN ? = 0 THEN
            (mc.share_id IS NULL OR COALESCE(ms.participant_count, 0) <= 2)
          ELSE
            (mc.share_id IS NULL OR mp.contact_jid IS NOT NULL)
          END
        )
        AND (
          CASE WHEN ? = 0 THEN 1
               WHEN ? = 1 THEN
                 COALESCE(LOWER(TRIM($subjectExpression)), '') NOT LIKE ? ESCAPE '\\'
               ELSE
                 LOWER(TRIM($subjectExpression)) LIKE ? ESCAPE '\\'
          END
        )
      ${hasAddressFilter ? '' : 'ORDER BY ${alias(messages, 'm')._instantMicros.content} $orderClause, m.stanza_i_d $orderClause LIMIT ?'}
      ''';
    final variables = <Variable>[
      Variable<String>(chatId),
      ...conversation.introducedVariables,
      if (hasQuery) Variable<String>(ftsQuery),
      if (hasCollectionFilter) Variable<String>(normalizedCollectionId),
      if (hasCollectionFilter) Variable<int>(matchesContactRule ? 1 : 0),
      ...ruleContext.introducedVariables,
      ...recipientContext.introducedVariables,
      Variable<int>(filterValue),
      Variable<int>(hasSubject ? 1 : 0),
      Variable<int>(excludeSubject ? 1 : 0),
      Variable<String>(subjectPattern),
      Variable<String>(subjectPattern),
      if (!hasAddressFilter) Variable<int>(limit),
    ];
    if (hasAddressFilter) {
      if (limit < 0) throw RangeError.value(limit, 'limit');
      if (limit == 0) return const [];
      final rows = await _loadAddressSearchPage(
        sql,
        variables: variables,
        ascending: ascending,
        messageIdAscending: ascending,
        limit: limit,
      );
      return rows
          .map((row) => messages.map(row.data, tablePrefix: 'messages'))
          .toList(growable: false);
    }
    final selectable = customSelect(
      sql,
      variables: variables,
      readsFrom: {
        messages,
        messageCopies,
        messageShares,
        messageParticipants,
        messageCollectionMemberships,
        chats,
        emailRecipients,
        recipientFolderRules,
        privateContactRecords,
        messageCollections,
        blocklist,
        emailBlocklist,
        roster,
      },
    );
    final items = await selectable.map((row) => messages.map(row.data)).get();
    return _filterMessagesForDisplay(items);
  }

  @override
  Future<List<String>> subjectsForChat(String chatId) async {
    const subjectExpression =
        "COALESCE(NULLIF(TRIM(m.subject), ''), ms.subject)";
    final conversation = _timelineConversationSql(
      chatId,
      MessageTimelineFilter.allWithContact,
    );
    final selectable = customSelect(
      '''
      SELECT DISTINCT TRIM($subjectExpression) AS subject
      FROM messages m
      $_timelineCopyJoinSql
      LEFT JOIN message_shares ms ON ms.share_id = mc.share_id
      WHERE (${conversation.sql})
        AND m.retracted = 0
        AND $subjectExpression IS NOT NULL
        AND TRIM($subjectExpression) <> ''
      ORDER BY LOWER(TRIM($subjectExpression)) ASC
      ''',
      variables: conversation.introducedVariables,
      readsFrom: {
        messageShares,
        messageCopies,
        messages,
        messageParticipants,
        chats,
      },
    );
    final rows = await selectable.get();
    return rows
        .map((row) => row.data['subject'] as String?)
        .whereType<String>()
        .toList();
  }

  @override
  Future<Message?> getLastMessageForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    const int startOffset = 0;
    const int pageSize = 25;
    int offset = startOffset;
    while (true) {
      final messages = await getChatMessages(
        jid,
        start: offset,
        end: pageSize,
        filter: filter,
      );
      if (messages.isEmpty) {
        return null;
      }
      for (final message in messages) {
        if (_messageExcludedFromChatSummary(message)) {
          continue;
        }
        final bool isInternalSync = await _isInternalSyncMessage(
          subject: message.subject,
          body: message.body,
          fileMetadataId: message.fileMetadataID,
        );
        if (!isInternalSync) {
          return message;
        }
      }
      if (messages.length < pageSize) {
        return null;
      }
      offset += pageSize;
    }
  }

  Expression<bool> _messageSenderPredicate(
    $MessagesTable table,
    String? senderJid,
  ) {
    if (senderJid == null) {
      return const Constant(true);
    }
    final normalizedSenderJid = validatedBareAddress(senderJid);
    if (normalizedSenderJid == null) {
      return const Constant(false);
    }
    return table.senderJid.equals(normalizedSenderJid);
  }

  @override
  Future<Message?> getMessageByStanzaID(
    String stanzaID, {
    required String chatId,
  }) {
    if (stanzaID.trim().isEmpty) {
      return Future<Message?>.value();
    }
    return messagesAccessor.selectOne((chatId: chatId, stanzaId: stanzaID));
  }

  @override
  Future<Message?> getMessageByAccountStanzaId({
    required String accountJid,
    required String stanzaId,
  }) async {
    final account = validatedBareAddress(accountJid);
    if (account == null || stanzaId.trim().isEmpty) return null;
    final matches =
        await (select(messages).join([
                innerJoin(chats, chats.chatId.equalsExp(messages.chatId)),
              ])
              ..where(
                chats.accountJid.equals(account) &
                    messages.stanzaID.equals(stanzaId),
              )
              ..limit(2))
            .get();
    return matches.length == 1 ? matches.single.readTable(messages) : null;
  }

  @override
  Future<Message?> getMessageByStanzaId({
    required String chatId,
    required String stanzaId,
    String? senderJid,
  }) {
    final normalizedChatId = chatId.trim();
    final normalizedStanzaId = stanzaId.trim();
    if (normalizedChatId.isEmpty || normalizedStanzaId.isEmpty) {
      return Future<Message?>.value();
    }
    final query = select(messages)
      ..where(
        (table) =>
            table.chatId.equals(normalizedChatId) &
            table.stanzaID.equals(normalizedStanzaId) &
            _messageSenderPredicate(table, senderJid),
      )
      ..orderBy(_timelineMessageOrdering(newestFirst: false))
      ..limit(1);
    return query.getSingleOrNull();
  }

  @override
  Future<Message?> getMessageByOriginID(
    String originID, {
    required String chatId,
    String? senderJid,
  }) async {
    final matches = await getMessagesByOriginID(
      originID,
      chatId: chatId,
      senderJid: senderJid,
    );
    return matches.firstOrNull;
  }

  @override
  Future<List<Message>> getMessagesByOriginID(
    String originID, {
    String? chatId,
    String? senderJid,
  }) async {
    final originIds = _emailOriginIdCandidates(originID);
    if (originIds.isEmpty) {
      return const <Message>[];
    }
    final normalizedChatJid = chatId?.trim();
    final query = select(messages)
      ..where(
        (table) =>
            table.originID.isIn(originIds) &
            _messageSenderPredicate(table, senderJid),
      )
      ..orderBy([
        (tbl) => OrderingTerm.asc(tbl.timestamp),
        (tbl) => OrderingTerm.asc(tbl.deltaMsgId),
        (tbl) => OrderingTerm.asc(tbl.stanzaID),
      ]);
    if (normalizedChatJid != null && normalizedChatJid.isNotEmpty) {
      query.where((tbl) => tbl.chatId.equals(normalizedChatJid));
    }
    return query.get();
  }

  @override
  Future<Message?> getEmailMessageByWireIdentity({
    required String accountJid,
    required String emailMessageId,
  }) async {
    final normalizedAccountJid = validatedEmailAddress(accountJid);
    final normalizedEmailMessageId = genuineEmailMessageId(emailMessageId);
    if (normalizedAccountJid == null || normalizedEmailMessageId == null) {
      return null;
    }
    final matchingGroups = <String, List<Message>>{};
    final candidates = await getMessagesByOriginID(normalizedEmailMessageId);
    for (final message in candidates) {
      if (genuineEmailMessageId(message.originID) != normalizedEmailMessageId) {
        continue;
      }
      final rfcGroupKey = message.emailRfcGroupKey;
      if (rfcGroupKey == null) {
        continue;
      }
      final chat = await getChat(message.chatId);
      if (!sameNormalizedAddressValue(chat?.accountJid, normalizedAccountJid)) {
        continue;
      }
      matchingGroups.putIfAbsent(rfcGroupKey, () => <Message>[]).add(message);
    }
    return matchingGroups.length == 1
        ? matchingGroups.values.single.first
        : null;
  }

  @override
  Future<Message?> getMessageByProtocolReferenceId(
    String messageId, {
    required String chatId,
    String? senderJid,
  }) {
    final referenceId = messageId.trim();
    final normalizedChatId = chatId.trim();
    if (referenceId.isEmpty || normalizedChatId.isEmpty) {
      return Future<Message?>.value();
    }
    return (select(messages)
          ..where((table) {
            final protocolReference =
                table.stanzaID.equals(referenceId) |
                table.originID.equals(referenceId) |
                table.mucStanzaId.equals(referenceId) |
                table.serverStanzaId.equals(referenceId);
            return table.chatId.equals(normalizedChatId) &
                _messageSenderPredicate(table, senderJid) &
                protocolReference;
          })
          ..orderBy(_timelineMessageOrdering(newestFirst: false))
          ..limit(1))
        .getSingleOrNull();
  }

  @override
  Future<Message?> getMessageByServerStanzaId({
    required String chatId,
    required String serverStanzaId,
    required String serverStanzaBy,
  }) {
    final normalizedChatJid = chatId.trim();
    final normalizedServerStanzaId = serverStanzaId.trim();
    final normalizedServerStanzaBy = validatedBareAddress(serverStanzaBy);
    if (normalizedChatJid.isEmpty ||
        normalizedServerStanzaId.isEmpty ||
        normalizedServerStanzaBy == null) {
      return Future<Message?>.value();
    }
    final query = select(messages)
      ..where(
        (tbl) =>
            tbl.chatId.equals(normalizedChatJid) &
            tbl.serverStanzaId.equals(normalizedServerStanzaId) &
            tbl.serverStanzaBy.equals(normalizedServerStanzaBy) &
            tbl.deltaChatId.isNull() &
            tbl.deltaMsgId.isNull(),
      )
      ..orderBy(_timelineMessageOrdering(newestFirst: false))
      ..limit(1);
    return query.getSingleOrNull();
  }

  @override
  Future<Message?> getLatestDisplayedInboundMdsFrontier({
    required String chatId,
    required String senderJid,
  }) {
    final normalizedChatId = chatId.trim();
    final normalizedSenderJid = validatedBareAddress(senderJid);
    if (normalizedChatId.isEmpty || normalizedSenderJid == null) {
      return Future<Message?>.value();
    }
    final query = select(messages)
      ..where(
        (tbl) =>
            tbl.chatId.equals(normalizedChatId) &
            _messageSenderPredicate(tbl, normalizedSenderJid) &
            tbl.displayed.equals(true) &
            tbl.serverStanzaId.isNotNull() &
            tbl.serverStanzaId.isBiggerThanValue('') &
            tbl.serverStanzaBy.isNotNull() &
            tbl.serverStanzaBy.isBiggerThanValue('') &
            tbl.deltaChatId.isNull() &
            tbl.deltaMsgId.isNull(),
      )
      ..orderBy(_timelineMessageOrdering(newestFirst: true))
      ..limit(1);
    return query.getSingleOrNull();
  }

  @override
  Future<MdsDisplayedCursor?> getMdsDisplayedCursor(String chatId) async {
    final normalizedChatJid = chatId.trim();
    if (normalizedChatJid.isEmpty) {
      return null;
    }
    final query =
        select(mdsDisplayedCursors).join([
          innerJoin(
            messages,
            (messages.chatId.equalsExp(mdsDisplayedCursors.chatId) &
                messages.stanzaID.equalsExp(
                  mdsDisplayedCursors.messageStanzaId,
                )),
          ),
        ])..where(
          mdsDisplayedCursors.chatId.equals(normalizedChatJid) &
              messages.chatId.equals(normalizedChatJid) &
              messages.deltaChatId.isNull() &
              messages.deltaMsgId.isNull(),
        );
    final row = await query.getSingleOrNull();
    if (row == null) {
      return null;
    }
    final cursor = row.readTable(mdsDisplayedCursors);
    return MdsDisplayedCursor(
      chatId: cursor.chatId,
      serverStanzaId: cursor.serverStanzaId,
      serverStanzaBy: cursor.serverStanzaBy,
      message: row.readTable(messages),
    );
  }

  @override
  Future<void> upsertMdsDisplayedCursor({
    required String chatId,
    required String serverStanzaId,
    required String serverStanzaBy,
    required String messageStanzaId,
  }) async {
    final normalizedChatJid = chatId.trim();
    final normalizedServerStanzaId = serverStanzaId.trim();
    final normalizedServerStanzaBy = validatedBareAddress(serverStanzaBy);
    final normalizedMessageStanzaId = messageStanzaId.trim();
    if (normalizedChatJid.isEmpty ||
        normalizedServerStanzaId.isEmpty ||
        normalizedServerStanzaBy == null ||
        normalizedMessageStanzaId.isEmpty) {
      return;
    }
    await into(mdsDisplayedCursors).insertOnConflictUpdate(
      MdsDisplayedCursorsCompanion.insert(
        chatId: normalizedChatJid,
        serverStanzaId: normalizedServerStanzaId,
        serverStanzaBy: normalizedServerStanzaBy,
        messageStanzaId: normalizedMessageStanzaId,
        updatedAt: Value(DateTime.timestamp().toUtc()),
      ),
    );
  }

  @override
  Future<int?> compareChatMessageTimelineOrder({
    required String chatId,
    required String leftMessageId,
    required String rightMessageId,
  }) async {
    final normalizedChatJid = chatId.trim();
    final normalizedLeftMessageId = leftMessageId.trim();
    final normalizedRightMessageId = rightMessageId.trim();
    if (normalizedChatJid.isEmpty ||
        normalizedLeftMessageId.isEmpty ||
        normalizedRightMessageId.isEmpty) {
      return null;
    }
    if (normalizedLeftMessageId == normalizedRightMessageId) {
      return 0;
    }
    final rows = await customSelect(
      '''
SELECT stanza_i_d
FROM messages
WHERE chat_jid = ?
  AND stanza_i_d IN (?, ?)
${_timelineOrderSql(messages, newestFirst: false)}
''',
      variables: [
        Variable<String>(normalizedChatJid),
        Variable<String>(normalizedLeftMessageId),
        Variable<String>(normalizedRightMessageId),
      ],
      readsFrom: {messages},
    ).get();
    if (rows.length != 2) {
      return null;
    }
    final first = rows.first.read<String>('stanza_i_d');
    return first == normalizedLeftMessageId ? -1 : 1;
  }

  @override
  Future<Message?> getNewestIncomingReadTarget({
    required String chatId,
    required String peerJid,
    required Iterable<String> stanzaIds,
    required bool includeEmailBacked,
  }) {
    final query = select(messages)
      ..where(
        (row) =>
            row.chatId.equals(chatId) &
            _messageSenderPredicate(row, peerJid) &
            row.stanzaID.isIn(stanzaIds) &
            row.retracted.equals(false) &
            _timelineDisplayableMessageExpression(row),
      );
    if (!includeEmailBacked) {
      query.where((row) => row.deltaChatId.isNull() & row.deltaMsgId.isNull());
    }
    query
      ..orderBy(_timelineMessageOrdering(newestFirst: true))
      ..limit(1);
    return query.getSingleOrNull();
  }

  @override
  Future<Message?> getUnreadXmppThrough({
    required String accountJid,
    required String chatId,
    required String peerJid,
    required String stanzaId,
  }) async {
    final target = alias(messages, 'target');
    final through = selectOnly(target)
      ..addColumns([target.rowId])
      ..where(
        target.chatId.equals(chatId) &
            target.stanzaID.equals(stanzaId) &
            CustomExpression<bool>(_throughTargetMessageSql),
      );
    final query = select(messages)
      ..where(
        (row) =>
            row.chatId.equals(chatId) &
            _messageSenderPredicate(row, peerJid) &
            row.deltaChatId.isNull() &
            row.deltaMsgId.isNull() &
            row.pseudoMessageType.isNull() &
            row.retracted.equals(false) &
            _timelineDisplayableMessageExpression(row) &
            row.displayed.equals(false) &
            existsQuery(through),
      )
      ..orderBy(_timelineMessageOrdering(newestFirst: true));
    const pageSize = 16;
    for (var offset = 0; ; offset += pageSize) {
      final rows = await (query..limit(pageSize, offset: offset)).get();
      for (final message in rows) {
        if (message.trimmedStanzaId != null &&
            message.countsTowardUnread(
              accountJid: accountJid,
              peerJid: peerJid,
              isGroupChat: false,
              myOccupantJid: null,
            )) {
          return message;
        }
      }
      if (rows.length < pageSize) return null;
    }
  }

  @override
  Future<Message?> getMessageByDeltaId(
    int deltaMsgId, {
    int? deltaAccountId,
    String? chatId,
  }) {
    final query = select(messages)
      ..where((tbl) => tbl.deltaMsgId.equals(deltaMsgId))
      ..orderBy([
        (tbl) => OrderingTerm.asc(tbl.timestamp),
        (tbl) => OrderingTerm.asc(tbl.stanzaID),
      ])
      ..limit(1);
    if (deltaAccountId != null) {
      query.where((tbl) => tbl.deltaAccountId.equals(deltaAccountId));
    }
    if (chatId != null) {
      query.where((tbl) => tbl.chatId.equals(chatId));
    }
    return query.getSingleOrNull();
  }

  @override
  Future<List<Message>> getRecoverableOutgoingDeltaMessages({
    required int deltaAccountId,
    required String senderJid,
    required DateTime since,
    required int limit,
  }) {
    final query = select(messages)
      ..where(
        (tbl) =>
            tbl.deltaAccountId.equals(deltaAccountId) &
            tbl.deltaMsgId.isNotNull() &
            tbl.deltaChatId.isNotNull() &
            tbl.senderJid.equals(senderJid) &
            tbl.displayed.equals(false) &
            tbl.timestamp.isBiggerOrEqualValue(since),
      )
      ..orderBy([(tbl) => OrderingTerm.desc(tbl.timestamp)])
      ..limit(limit);
    return query.get();
  }

  @override
  Future<Set<int>> getMissingDeltaMessageIds(
    Set<int> ids, {
    required int deltaAccountId,
  }) async {
    final missing = {...ids};
    for (final batch in _chunked(ids.toList(), batchSize: 900)) {
      final query = selectOnly(messages)
        ..addColumns([messages.deltaMsgId])
        ..where(
          messages.deltaAccountId.equals(deltaAccountId) &
              messages.deltaMsgId.isIn(batch),
        );
      for (final row in await query.get()) {
        missing.remove(row.read(messages.deltaMsgId));
      }
    }
    return missing;
  }

  @override
  Future<List<Message>> getMessagesByDeltaIds(
    Iterable<int> deltaMsgIds, {
    int? deltaAccountId,
    String? chatId,
  }) async {
    final normalized = deltaMsgIds
        .where((id) => id > 0)
        .toSet()
        .toList(growable: false);
    if (normalized.isEmpty) {
      return const <Message>[];
    }
    final rows = <Message>[];
    for (final batch in _chunked(normalized, batchSize: 900)) {
      final query = select(messages)
        ..where((tbl) => tbl.deltaMsgId.isIn(batch));
      if (deltaAccountId != null) {
        query.where((tbl) => tbl.deltaAccountId.equals(deltaAccountId));
      }
      if (chatId != null) {
        query.where((tbl) => tbl.chatId.equals(chatId));
      }
      rows.addAll(await query.get());
    }
    return rows;
  }

  @override
  Future<List<Message>> getMessagesByDeltaChat({
    required int deltaAccountId,
    required int deltaChatId,
  }) {
    if (deltaAccountId <= 0 || deltaChatId <= 0) {
      return Future.value(const <Message>[]);
    }
    return (select(messages)
          ..where(
            (tbl) =>
                tbl.deltaAccountId.equals(deltaAccountId) &
                tbl.deltaChatId.equals(deltaChatId) &
                tbl.deltaMsgId.isNotNull(),
          )
          ..orderBy([
            (tbl) => OrderingTerm.asc(tbl.timestamp),
            (tbl) => OrderingTerm.asc(tbl.deltaMsgId),
            (tbl) => OrderingTerm.asc(tbl.stanzaID),
          ]))
        .get();
  }

  @override
  Future<List<Message>> getUndisplayedMessagesByDeltaChat({
    required int deltaAccountId,
    required int deltaChatId,
    int? limit,
  }) {
    if (deltaAccountId <= 0 ||
        deltaChatId <= 0 ||
        (limit != null && limit <= 0)) {
      return Future.value(const <Message>[]);
    }
    final query = (select(messages)
      ..where(
        (tbl) =>
            tbl.deltaAccountId.equals(deltaAccountId) &
            tbl.deltaChatId.equals(deltaChatId) &
            tbl.deltaMsgId.isNotNull() &
            tbl.displayed.equals(false),
      )
      ..orderBy([
        (tbl) => OrderingTerm.asc(tbl.timestamp),
        (tbl) => OrderingTerm.asc(tbl.deltaMsgId),
        (tbl) => OrderingTerm.asc(tbl.stanzaID),
      ]));
    if (limit != null) query.limit(limit);
    return query.get();
  }

  @override
  Future<Message?> getOldestUnreadEmailBackedMessageForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final resolution = await getOldestUnreadEmailBackedBoundaryForChat(
      jid,
      filter: filter,
    );
    return resolution?.boundaryMessage;
  }

  @override
  Future<EmailUnreadBoundaryResolution?>
  getOldestUnreadEmailBackedBoundaryForChat(
    String jid, {
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
    ({int accountId, Set<int> ids})? openingUnread,
    Set<String> displayedDuringOpening = const {},
  }) async {
    final normalizedJid = jid.trim();
    if (normalizedJid.isEmpty || openingUnread?.ids.isEmpty == true) {
      return null;
    }
    final chat = await getChat(normalizedJid);
    final owner = MessageTransport.email.addressKey(chat?.accountJid);
    var unread = messages.displayed.equals(false);
    if (openingUnread != null && displayedDuringOpening.isNotEmpty) {
      final ids = Variable.withString(
        jsonEncode(displayedDuringOpening.toList(growable: false)),
      ).jsonEach(this);
      unread =
          unread |
          messages.stanzaID.isInQuery(selectOnly(ids)..addColumns([ids.value]));
    }
    const pageSize = 128;
    var offset = 0;
    while (true) {
      final rows =
          await (_chatMessagesJoin(jid: normalizedJid, filter: filter)
                ..where(
                  (messages.deltaChatId.isNotNull() |
                          messages.deltaMsgId.isNotNull()) &
                      unread &
                      (owner == null
                          ? const Constant(true)
                          : messages.senderJid
                                .trim()
                                .lower()
                                .equals(owner)
                                .not()),
                )
                ..orderBy(_timelineOrdering(messages, newestFirst: false))
                ..limit(pageSize, offset: offset))
              .map((row) => row.readTable(messages))
              .get();
      if (rows.isEmpty) {
        return null;
      }
      for (final message in rows) {
        if (openingUnread != null &&
            (message.deltaAccountId != openingUnread.accountId ||
                !openingUnread.ids.contains(message.deltaMsgId))) {
          continue;
        }
        if (message.countsTowardUnread(
          accountJid: _accountJidForUnreadMessage(
            message: message,
            chat: chat,
            principalJid: principalAccountJid,
          ),
          peerJid: _peerJidForUnreadMessage(message: message, chat: chat),
          isGroupChat: false,
          myOccupantJid: null,
        )) {
          return EmailUnreadBoundaryResolution(
            boundaryMessage: message,
            windowTarget: await _emailUnreadWindowTargetForBoundary(message),
          );
        }
      }
      if (rows.length < pageSize) {
        return null;
      }
      offset += rows.length;
    }
  }

  Future<Message> _emailUnreadWindowTargetForBoundary(Message boundary) async {
    final originId = boundary.originID?.trim();
    if (boundary.emailRfcGroupKey == null ||
        originId == null ||
        originId.isEmpty) {
      return boundary;
    }
    final normalizedChatJid = boundary.chatId.trim();
    if (normalizedChatJid.isEmpty) {
      return boundary;
    }
    final chat = await getChat(normalizedChatJid);
    final originIds = _emailOriginIdCandidates(originId);
    if (originIds.isEmpty) {
      return boundary;
    }
    final deltaAccountId = boundary.deltaAccountId;
    if (deltaAccountId == null) {
      return boundary;
    }
    final siblings =
        await (select(messages)
              ..where(
                (tbl) =>
                    tbl.chatId.equals(normalizedChatJid) &
                    tbl.originID.isIn(originIds) &
                    tbl.deltaAccountId.equals(deltaAccountId) &
                    _timelineDisplayableMessageExpression(tbl),
              )
              ..orderBy(_timelineMessageOrdering(newestFirst: false)))
            .get();
    for (final sibling in siblings) {
      if (!boundary.hasSameEmailRfcGroup(sibling) ||
          !_shouldDisplayMessage(sibling, chat)) {
        continue;
      }
      if (sibling.timestamp != null) {
        return sibling;
      }
    }
    return boundary;
  }

  @override
  Future<Message?> getOldestUnreadMessageForChat(
    String jid, {
    String? selfJid,
    String? emailSelfJid,
    bool isGroupChat = false,
    String? myOccupantJid,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final normalizedJid = jid.trim();
    if (normalizedJid.isEmpty) {
      return null;
    }
    final chat = await getChat(normalizedJid);
    const pageSize = 128;
    var offset = 0;
    while (true) {
      final rows =
          await (_chatMessagesJoin(jid: normalizedJid, filter: filter)
                ..where(messages.displayed.equals(false))
                ..orderBy(_timelineOrdering(messages, newestFirst: false))
                ..limit(pageSize, offset: offset))
              .map((row) => row.readTable(messages))
              .get();
      if (rows.isEmpty) {
        return null;
      }
      for (final message in rows) {
        if (message.countsTowardUnread(
          accountJid: _accountJidForUnreadMessage(
            message: message,
            chat: chat,
            principalJid: principalAccountJid,
          ),
          peerJid: _peerJidForUnreadMessage(message: message, chat: chat),
          isGroupChat: !message.isEmailBacked && isGroupChat,
          myOccupantJid: message.isEmailBacked ? null : myOccupantJid,
        )) {
          return message;
        }
      }
      if (rows.length < pageSize) {
        return null;
      }
      offset += rows.length;
    }
  }

  @override
  Stream<List<Message>> watchPendingProviderSpamMoves() =>
      (select(messages)..where(
            (message) =>
                message.deltaAccountId.isNotNull() &
                message.deltaMsgId.isNotNull() &
                message.providerSpamMoveTarget.isNotNull(),
          ))
          .watch();

  @override
  Future<List<Message>> getDisplayedEmailMessagesPendingDeltaSeen({
    Iterable<String> chatJids = const <String>[],
    int limit = 100,
  }) {
    if (limit <= 0) {
      return Future.value(const <Message>[]);
    }
    final scopedChatJids = chatJids
        .map((jid) => jid.trim())
        .where((jid) => jid.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final query = select(messages)
      ..where(
        (tbl) =>
            tbl.deltaMsgId.isNotNull() &
            tbl.displayed.equals(true) &
            tbl.deltaSeenSynced.equals(false) &
            _sentByChatAccount(tbl).not(),
      );
    if (scopedChatJids.isNotEmpty) {
      query.where((tbl) => tbl.chatId.isIn(scopedChatJids));
    }
    query
      ..orderBy([
        (tbl) => OrderingTerm.asc(tbl.timestamp),
        (tbl) => OrderingTerm.asc(tbl.deltaMsgId),
        (tbl) => OrderingTerm.asc(tbl.stanzaID),
      ])
      ..limit(limit);
    return query.get();
  }

  @override
  Future<int> markDeltaMessagesSeenSynced({
    required int deltaAccountId,
    required Iterable<int> deltaMsgIds,
  }) {
    final ids = deltaMsgIds.where((id) => id > 0).toSet().toList();
    if (deltaAccountId <= 0 || ids.isEmpty) {
      return Future.value(0);
    }
    return (update(messages)..where(
          (tbl) =>
              tbl.deltaAccountId.equals(deltaAccountId) &
              tbl.deltaMsgId.isIn(ids) &
              tbl.deltaSeenSynced.equals(false),
        ))
        .write(const MessagesCompanion(deltaSeenSynced: Value(true)));
  }

  @override
  Future<List<Message>> getEmailMessagesWithDeltaAccountNotIn(
    List<int> validAccountIds,
  ) {
    final query = select(messages)
      ..where(
        (tbl) =>
            tbl.deltaMsgId.isNotNull() &
            tbl.deltaAccountId.isNotIn(validAccountIds),
      );
    return query.get();
  }

  @override
  Future<void> clearMessageDeltaHandles(
    String messageId, {
    required String chatId,
  }) async {
    await (update(messages)..where(
          (tbl) => (tbl.chatId.equals(chatId) & tbl.stanzaID.equals(messageId)),
        ))
        .write(
          const MessagesCompanion(
            deltaChatId: Value(null),
            deltaMsgId: Value(null),
          ),
        );
  }

  @override
  Future<void> updateMessageOriginId({
    required String chatId,
    required String messageId,
    required String originID,
  }) async {
    await (update(messages)..where(
          (tbl) => (tbl.chatId.equals(chatId) & tbl.stanzaID.equals(messageId)),
        ))
        .write(MessagesCompanion(originID: Value(originID)));
  }

  @override
  Future<void> clearChatDeltaChatId(String jid) async {
    await (update(chats)..where((tbl) => tbl.chatId.equals(jid))).write(
      const ChatsCompanion(deltaChatId: Value(null)),
    );
  }

  @override
  Future<void> rebindMessageCollectionMembershipReferences({
    required String chatId,
    required String oldReferenceId,
    required String newReferenceId,
  }) async {
    final entries =
        await (select(messageCollectionMemberships)..where(
              (tbl) =>
                  tbl.chatId.equals(chatId) &
                  tbl.messageReferenceId.equals(oldReferenceId),
            ))
            .get();
    for (final entry in entries) {
      await _rebindMembershipEntryReference(
        entry: entry,
        chatId: chatId,
        oldReferenceId: oldReferenceId,
        newReferenceId: newReferenceId,
      );
    }
  }

  @override
  Future<Message?> rehomeDeltaMessage({
    required int deltaMsgId,
    required int deltaAccountId,
    required int deltaChatId,
    required String chatId,
    required String senderJid,
    String? selfJid,
    required String emailSelfJid,
  }) async {
    return transaction(() async {
      final existing = await getMessageByDeltaId(
        deltaMsgId,
        deltaAccountId: deltaAccountId,
      );
      if (existing == null) {
        return null;
      }
      final destination = await getChat(chatId);
      if (destination == null ||
          destination.type != ChatType.chat ||
          destination.isDetachedArchive ||
          !destination.supportsEmail ||
          !sameNormalizedAddressValue(destination.accountJid, emailSelfJid) ||
          !(sameNormalizedAddressValue(senderJid, emailSelfJid) ||
              sameNormalizedAddressValue(senderJid, destination.peerJid))) {
        return null;
      }
      if (existing.chatId != chatId) {
        final owner = await getChat(existing.chatId);
        if (owner == null ||
            !sameNormalizedAddressValue(owner.accountJid, emailSelfJid)) {
          return null;
        }
      }
      if (existing.chatId == chatId &&
          existing.deltaChatId == deltaChatId &&
          sameNormalizedAddressValue(existing.senderJid, senderJid)) {
        return existing;
      }
      final fromChatJid = existing.chatId;
      final changedToOutgoing =
          sameNormalizedAddressValue(senderJid, emailSelfJid) &&
          !existing.isFromAccount(emailSelfJid);
      final updated = existing.copyWith(
        chatId: chatId,
        deltaChatId: deltaChatId,
        senderJid: senderJid,
        displayed: changedToOutgoing ? false : existing.displayed,
        deltaSeenSynced: changedToOutgoing ? false : existing.deltaSeenSynced,
      );
      await (update(messages)..where(
            (row) =>
                row.chatId.equals(fromChatJid) &
                row.stanzaID.equals(existing.stanzaID),
          ))
          .write(
            MessagesCompanion(
              chatId: Value(chatId),
              deltaChatId: Value(deltaChatId),
              senderJid: Value(senderJid),
              displayed: Value(updated.displayed),
              deltaSeenSynced: Value(updated.deltaSeenSynced),
            ),
          );
      await (update(chats)..where(
            (row) => row.chatId.equals(chatId) & row.provisional.equals(true),
          ))
          .write(const ChatsCompanion(provisional: Value(false)));
      if (fromChatJid == chatId) {
        await repairUnreadCountForChat(chatId);
        return updated;
      }
      await (update(messageAttachments)..where(
            (row) =>
                row.chatId.equals(fromChatJid) &
                row.messageId.equals(existing.stanzaID),
          ))
          .write(MessageAttachmentsCompanion(chatId: Value(chatId)));
      await (delete(mdsDisplayedCursors)..where(
            (row) =>
                row.chatId.equals(fromChatJid) &
                row.messageStanzaId.equals(existing.stanzaID),
          ))
          .go();
      await _migrateMembershipChatJid(
        message: existing,
        fromChatJid: fromChatJid,
        toChatJid: chatId,
      );
      await _migratePinChatJid(
        message: existing,
        fromChatJid: fromChatJid,
        toChatJid: chatId,
      );
      await repairUnreadCountForChat(fromChatJid);
      await repairUnreadCountForChat(chatId);
      await repairChatSummaryFromMessages(
        fromChatJid,
        allowEarlierTimestamp: true,
      );
      await repairChatSummaryFromMessages(chatId);
      return updated;
    });
  }

  Future<void> _migratePinChatJid({
    required Message message,
    required String fromChatJid,
    required String toChatJid,
  }) async {
    final stanzaId = message.trimmedStanzaId;
    if (stanzaId == null) {
      return;
    }
    final pinnedRows =
        await (select(pinnedMessages)..where(
              (tbl) =>
                  tbl.chatId.equals(fromChatJid) &
                  tbl.messageStanzaId.equals(stanzaId),
            ))
            .get();
    for (final row in pinnedRows) {
      await (delete(pinnedMessages)..where(
            (tbl) =>
                tbl.chatId.equals(fromChatJid) &
                tbl.messageStanzaId.equals(row.messageStanzaId),
          ))
          .go();
      await into(pinnedMessages).insert(
        row.copyWith(chatId: toChatJid),
        mode: InsertMode.insertOrIgnore,
      );
    }
    final references = message.referenceIds;
    if (references.isEmpty) {
      return;
    }
    final pinRows =
        await (select(messagePins)..where(
              (tbl) =>
                  tbl.chatId.equals(fromChatJid) &
                  tbl.messageReferenceId.isIn(references),
            ))
            .get();
    for (final row in pinRows) {
      await (delete(messagePins)..where(
            (tbl) =>
                tbl.chatId.equals(fromChatJid) &
                tbl.messageReferenceId.equals(row.messageReferenceId) &
                tbl.pinnerJid.equals(row.pinnerJid),
          ))
          .go();
      await into(messagePins).insert(
        row.copyWith(chatId: toChatJid),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<void> _migratePinsToKeeper({
    required Message extra,
    required Message keeper,
  }) async {
    final extraStanzaId = extra.trimmedStanzaId;
    final keeperStanzaId = keeper.trimmedStanzaId;
    if (extraStanzaId == null || keeperStanzaId == null) {
      return;
    }
    final pinnedRows =
        await (select(pinnedMessages)..where(
              (tbl) =>
                  tbl.chatId.equals(extra.chatId) &
                  tbl.messageStanzaId.equals(extraStanzaId),
            ))
            .get();
    for (final row in pinnedRows) {
      await (delete(pinnedMessages)..where(
            (tbl) =>
                tbl.chatId.equals(extra.chatId) &
                tbl.messageStanzaId.equals(row.messageStanzaId),
          ))
          .go();
      await into(pinnedMessages).insert(
        row.copyWith(chatId: keeper.chatId, messageStanzaId: keeperStanzaId),
        mode: InsertMode.insertOrIgnore,
      );
    }
    final references = extra.referenceIds;
    if (references.isEmpty) {
      return;
    }
    final pinRows =
        await (select(messagePins)..where(
              (tbl) =>
                  tbl.chatId.equals(extra.chatId) &
                  tbl.messageReferenceId.isIn(references),
            ))
            .get();
    for (final row in pinRows) {
      await (delete(messagePins)..where(
            (tbl) =>
                tbl.chatId.equals(extra.chatId) &
                tbl.messageReferenceId.equals(row.messageReferenceId) &
                tbl.pinnerJid.equals(row.pinnerJid),
          ))
          .go();
      final mappedReference = row.messageReferenceId == extraStanzaId
          ? keeperStanzaId
          : row.messageReferenceId;
      await into(messagePins).insert(
        row.copyWith(
          chatId: keeper.chatId,
          messageReferenceId: mappedReference,
          messageStanzaId: Value(keeperStanzaId),
          messageOriginId: Value(keeper.originID),
          messageMucStanzaId: Value(keeper.mucStanzaId),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<void> _migrateAttachmentsToKeeper({
    required Message extra,
    required Message keeper,
  }) async {
    final keeperId = keeper.stanzaID;
    final attachmentOwnerIds = <String>{};
    void addAttachmentOwnerId(String? value) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        attachmentOwnerIds.add(trimmed);
      }
    }

    addAttachmentOwnerId(extra.stanzaID);
    final attachments = await messageAttachmentsAccessor.selectForMessages(
      attachmentOwnerIds,
      chatId: extra.chatId,
    );
    for (final attachment in attachments) {
      await into(messageAttachments).insert(
        MessageAttachmentsCompanion.insert(
          chatId: keeper.chatId,
          messageId: keeperId,
          fileMetadataId: attachment.fileMetadataId,
          sortOrder: Value(attachment.sortOrder),
          transportGroupId: Value(attachment.transportGroupId),
          groupQuotedReference: Value(attachment.groupQuotedReference),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<void> _migrateReactionsToKeeper({
    required Message extra,
    required Message keeper,
  }) async {
    final reactionRows =
        await (select(reactions)..where(
              (tbl) =>
                  (tbl.chatId.equals(extra.chatId) &
                  tbl.messageID.equals(extra.stanzaID)),
            ))
            .get();
    for (final row in reactionRows) {
      await into(reactions).insert(
        ReactionsCompanion.insert(
          chatId: keeper.chatId,
          messageID: keeper.stanzaID,
          senderJid: row.senderJid,
          emoji: row.emoji,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
    final reactionStateRows =
        await (select(reactionStates)..where(
              (tbl) =>
                  (tbl.chatId.equals(extra.chatId) &
                  tbl.messageID.equals(extra.stanzaID)),
            ))
            .get();
    for (final row in reactionStateRows) {
      final existing =
          await (select(reactionStates)..where(
                (tbl) =>
                    (tbl.chatId.equals(keeper.chatId) &
                        tbl.messageID.equals(keeper.stanzaID)) &
                    tbl.senderJid.equals(row.senderJid),
              ))
              .getSingleOrNull();
      if (existing != null && !row.updatedAt.isAfter(existing.updatedAt)) {
        continue;
      }
      await into(reactionStates).insertOnConflictUpdate(
        ReactionStatesCompanion.insert(
          chatId: keeper.chatId,
          messageID: keeper.stanzaID,
          senderJid: row.senderJid,
          updatedAt: row.updatedAt,
          identityVerified: Value(row.identityVerified),
        ),
      );
    }
  }

  Future<void> _migrateMembershipChatJid({
    required Message message,
    required String fromChatJid,
    required String toChatJid,
  }) async {
    final references = message.referenceIds;
    final deltaMsgId = message.deltaMsgId;
    final deltaAccountId = message.deltaAccountId;
    Expression<bool> referencePredicate(
      $MessageCollectionMembershipsTable tbl,
    ) {
      var predicate = tbl.messageReferenceId.isIn(references);
      if (deltaMsgId != null && deltaAccountId != null) {
        predicate =
            predicate |
            (tbl.deltaMsgId.equals(deltaMsgId) &
                tbl.deltaAccountId.equals(deltaAccountId));
      }
      return tbl.chatId.equals(fromChatJid) & predicate;
    }

    final entries = await (select(
      messageCollectionMemberships,
    )..where(referencePredicate)).get();
    final tombstonedAt = DateTime.timestamp().toUtc();
    for (final entry in entries) {
      final occupied = await getMessageCollectionMembership(
        collectionId: entry.collectionId,
        chatId: toChatJid,
        messageReferenceId: entry.messageReferenceId,
      );
      if (occupied == null) {
        await into(messageCollectionMemberships).insert(
          entry.copyWith(chatId: toChatJid),
          mode: InsertMode.insertOrIgnore,
        );
      }
      await (update(messageCollectionMemberships)..where(
            (tbl) =>
                tbl.collectionId.equals(entry.collectionId) &
                tbl.chatId.equals(fromChatJid) &
                tbl.messageReferenceId.equals(entry.messageReferenceId),
          ))
          .write(
            MessageCollectionMembershipsCompanion(
              active: const Value(false),
              addedAt: Value(tombstonedAt),
            ),
          );
    }
  }

  Future<void> _migrateDeltaDuplicateMemberships({
    required Message extra,
    required Message keeper,
  }) async {
    final references = extra.referenceIds;
    final deltaMsgId = extra.deltaMsgId;
    final deltaAccountId = extra.deltaAccountId;
    if (references.isEmpty && deltaMsgId == null) {
      return;
    }

    Expression<bool> referencePredicate(
      $MessageCollectionMembershipsTable tbl,
    ) {
      var predicate = references.isEmpty
          ? const Constant(false)
          : tbl.messageReferenceId.isIn(references);
      if (deltaMsgId != null && deltaAccountId != null) {
        predicate =
            predicate |
            (tbl.deltaMsgId.equals(deltaMsgId) &
                tbl.deltaAccountId.equals(deltaAccountId));
      }
      return tbl.chatId.equals(extra.chatId) & predicate;
    }

    final entries = await (select(
      messageCollectionMemberships,
    )..where(referencePredicate)).get();
    for (final entry in entries) {
      final mappedReference = _membershipReferenceForKeeper(
        entry: entry,
        extra: extra,
        keeper: keeper,
      );
      final samePrimaryKey =
          entry.chatId == keeper.chatId &&
          entry.messageReferenceId == mappedReference;
      if (samePrimaryKey) {
        await _updateMembershipMessageLocator(entry: entry, keeper: keeper);
        continue;
      }
      final occupied = await getMessageCollectionMembership(
        collectionId: entry.collectionId,
        chatId: keeper.chatId,
        messageReferenceId: mappedReference,
      );
      if (occupied == null) {
        await into(messageCollectionMemberships).insert(
          MessageCollectionMembershipsCompanion.insert(
            collectionId: entry.collectionId,
            chatId: keeper.chatId,
            messageReferenceId: mappedReference,
            messageStanzaId: Value(keeper.trimmedStanzaId),
            messageOriginId: Value(keeper.originID),
            messageMucStanzaId: Value(keeper.mucStanzaId),
            deltaAccountId: Value(keeper.deltaAccountId),
            deltaMsgId: Value(keeper.deltaMsgId),
            addedAt: entry.addedAt,
            active: Value(entry.active),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      } else {
        await _mergeMembershipIntoOccupied(
          occupied: occupied,
          incoming: entry,
          keeper: keeper,
        );
      }
      await _deleteMembershipEntry(entry);
    }
  }

  String _membershipReferenceForKeeper({
    required MessageCollectionMembershipEntry entry,
    required Message extra,
    required Message keeper,
  }) {
    if (keeper.referenceIds.contains(entry.messageReferenceId)) {
      return entry.messageReferenceId;
    }
    if (entry.messageReferenceId == extra.trimmedStanzaId) {
      final keeperStanzaId = keeper.trimmedStanzaId;
      if (keeperStanzaId != null) {
        return keeperStanzaId;
      }
    }
    if (entry.messageReferenceId == extra.originID && keeper.originID != null) {
      return keeper.originID!;
    }
    final reference = keeper.collectionReference(isGroupChat: false);
    if (reference == null) {
      throw StateError('Keeper message has no collection reference');
    }
    return reference.value;
  }

  Future<void> _updateMembershipMessageLocator({
    required MessageCollectionMembershipEntry entry,
    required Message keeper,
  }) async {
    await (update(messageCollectionMemberships)..where(
          (tbl) =>
              tbl.collectionId.equals(entry.collectionId) &
              tbl.chatId.equals(entry.chatId) &
              tbl.messageReferenceId.equals(entry.messageReferenceId),
        ))
        .write(
          MessageCollectionMembershipsCompanion(
            messageStanzaId: Value(keeper.trimmedStanzaId),
            messageOriginId: Value(keeper.originID),
            messageMucStanzaId: Value(keeper.mucStanzaId),
            deltaAccountId: Value(keeper.deltaAccountId),
            deltaMsgId: Value(keeper.deltaMsgId),
          ),
        );
  }

  Future<void> _mergeMembershipIntoOccupied({
    required MessageCollectionMembershipEntry occupied,
    required MessageCollectionMembershipEntry incoming,
    required Message keeper,
  }) async {
    await (update(messageCollectionMemberships)..where(
          (tbl) =>
              tbl.collectionId.equals(occupied.collectionId) &
              tbl.chatId.equals(occupied.chatId) &
              tbl.messageReferenceId.equals(occupied.messageReferenceId),
        ))
        .write(
          MessageCollectionMembershipsCompanion(
            messageStanzaId: Value(keeper.stanzaID),
            messageOriginId: Value(keeper.originID),
            messageMucStanzaId: Value(keeper.mucStanzaId),
            deltaAccountId: Value(keeper.deltaAccountId),
            deltaMsgId: Value(keeper.deltaMsgId),
            active: Value(occupied.active || incoming.active),
            addedAt: incoming.active && !occupied.active
                ? Value(incoming.addedAt)
                : const Value.absent(),
          ),
        );
  }

  Future<void> _deleteMembershipEntry(
    MessageCollectionMembershipEntry entry,
  ) async {
    await (delete(messageCollectionMemberships)..where(
          (tbl) =>
              tbl.collectionId.equals(entry.collectionId) &
              tbl.chatId.equals(entry.chatId) &
              tbl.messageReferenceId.equals(entry.messageReferenceId),
        ))
        .go();
  }

  Future<void> _rebindMembershipEntryReference({
    required MessageCollectionMembershipEntry entry,
    required String chatId,
    required String oldReferenceId,
    required String newReferenceId,
  }) async {
    final occupied = await getMessageCollectionMembership(
      collectionId: entry.collectionId,
      chatId: chatId,
      messageReferenceId: newReferenceId,
    );
    if (occupied != null) {
      await (delete(messageCollectionMemberships)..where(
            (tbl) =>
                tbl.collectionId.equals(entry.collectionId) &
                tbl.chatId.equals(chatId) &
                tbl.messageReferenceId.equals(oldReferenceId),
          ))
          .go();
      return;
    }
    await (update(messageCollectionMemberships)..where(
          (tbl) =>
              tbl.collectionId.equals(entry.collectionId) &
              tbl.chatId.equals(chatId) &
              tbl.messageReferenceId.equals(oldReferenceId),
        ))
        .write(
          MessageCollectionMembershipsCompanion(
            messageReferenceId: Value(newReferenceId),
            messageOriginId: Value(newReferenceId),
          ),
        );
  }

  @override
  Future<List<Message>> getMessagesByIds(
    Iterable<String> messageIds, {
    required String chatId,
  }) async {
    final normalized = messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (normalized.isEmpty) {
      return const <Message>[];
    }
    return (select(messages)..where(
          (tbl) => (tbl.chatId.equals(chatId) & tbl.stanzaID.isIn(normalized)),
        ))
        .get();
  }

  @override
  Future<List<Message>> getMessagesByProtocolReferenceIds(
    Iterable<String> messageIds, {
    required String chatId,
    String? senderJid,
  }) async {
    final ids = messageIds.toSet().toList(growable: false);
    return transaction(() async {
      final result = <String, Message>{};
      for (final batch in _chunked(ids, batchSize: 100)) {
        final matches = await _messagesByProtocolReferencesQuery(
          batch,
          chatId: chatId,
          senderJid: senderJid,
        ).get();
        for (final message in matches) {
          result[message.stanzaID] = message;
        }
      }
      return result.values.toList(growable: false);
    });
  }

  @override
  Stream<List<Message>> watchMessagesByProtocolReferenceIds(
    Iterable<String> messageIds, {
    required String chatId,
  }) {
    final ids = messageIds.toSet().toList(growable: false);
    return tableUpdates(TableUpdateQuery.onTable(messages))
        .startWith(const <TableUpdate>{})
        .asyncMap(
          (_) => getMessagesByProtocolReferenceIds(ids, chatId: chatId),
        );
  }

  Selectable<Message> _messagesByProtocolReferencesQuery(
    Iterable<String> messageIds, {
    required String chatId,
    String? senderJid,
  }) {
    final normalized = messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final normalizedChatId = chatId.trim();
    if (normalized.isEmpty || normalizedChatId.isEmpty) {
      return select(messages)..where((_) => const Constant(false));
    }
    final query = select(messages)
      ..where((tbl) {
        final protocolReferences =
            tbl.stanzaID.isIn(normalized) |
            tbl.originID.isIn(normalized) |
            tbl.mucStanzaId.isIn(normalized) |
            tbl.serverStanzaId.isIn(normalized);
        return tbl.chatId.equals(normalizedChatId) &
            _messageSenderPredicate(tbl, senderJid) &
            protocolReferences;
      });
    return query;
  }

  @override
  Stream<EmailMessageView?> watchEmailMessage({
    required String chatId,
    required String stanzaId,
  }) {
    if (chatId.trim().isEmpty || stanzaId.trim().isEmpty) {
      throw const FormatException(
        'An email requires exact conversation and message identities.',
      );
    }
    final selected = alias(messages, 'selected_email');
    final origin = FunctionCallExpression<String>('trim', [
      selected.originID,
      const Constant<String>(' <>'),
    ]);
    final partOrigin = FunctionCallExpression<String>('trim', [
      messages.originID,
      const Constant<String>(' <>'),
    ]);
    final selectedRoot = FunctionCallExpression<String>('json_extract', [
      selected.pseudoMessageData,
      const Constant(r'$.emailPartRoot'),
    ]);
    final partRoot = FunctionCallExpression<String>('json_extract', [
      messages.pseudoMessageData,
      const Constant(r'$.emailPartRoot'),
    ]);
    final knownSender = chatsAccessor._knownSender;
    final savedContact = chatsAccessor._savedContact;
    final query =
        select(selected).join([
            innerJoin(chats, chats.chatId.equalsExp(selected.chatId)),
            innerJoin(
              messages,
              messages.chatId.equalsExp(selected.chatId) &
                  (messages.stanzaID.equalsExp(selected.stanzaID) |
                      (selectedRoot.isNotNull() &
                          messages.deltaAccountId.equalsExp(
                            selected.deltaAccountId,
                          ) &
                          messages.deltaChatId.equalsExp(selected.deltaChatId) &
                          messages.senderJid.equalsExp(selected.senderJid) &
                          selectedRoot.equalsExp(partRoot)) |
                      (selected.originID.isNotNull() &
                          origin.equalsExp(partOrigin))),
            ),
            leftOuterJoin(
              messageAttachments,
              messageAttachments.chatId.equalsExp(messages.chatId) &
                  messageAttachments.messageId.equalsExp(messages.stanzaID),
            ),
            leftOuterJoin(
              fileMetadata,
              fileMetadata.id.equalsExp(messages.fileMetadataID) |
                  fileMetadata.id.equalsExp(messageAttachments.fileMetadataId),
            ),
          ])
          ..addColumns([knownSender, savedContact])
          ..where(
            selected.chatId.equals(chatId) & selected.stanzaID.equals(stanzaId),
          )
          ..orderBy([
            OrderingTerm.asc(messages.timestamp),
            OrderingTerm.asc(messages.deltaMsgId),
            OrderingTerm.asc(messages.stanzaID),
            OrderingTerm.asc(messageAttachments.sortOrder),
          ]);
    return query.watch().asyncMap((rows) async {
      if (rows.isEmpty) return null;
      final message = rows.first.readTable(selected);
      if (!message.isEmailBacked) return null;
      final chat = rows.first
          .readTable(chats)
          .copyWith(
            knownSender: rows.first.read(knownSender) == true,
            savedContact: rows.first.read(savedContact) == true,
          );
      final parts = <String, Message>{};
      final attachments = <String, FileMetadataData>{};
      final attachmentMessages = <String, Message>{};
      for (final row in rows) {
        final part = row.readTable(messages);
        if (part.stanzaID != message.stanzaID &&
            !message.hasSameEmailRfcGroup(part) &&
            !message.hasSameStoredEmailParts(part)) {
          continue;
        }
        parts[part.stanzaID] = part;
        final metadata = row.readTableOrNull(fileMetadata);
        if (metadata != null && !attachments.containsKey(metadata.id)) {
          attachments[metadata.id] = await _resolveFileMetadata(metadata);
          attachmentMessages[metadata.id] = part;
        }
      }
      return EmailMessageView(
        chat: chat,
        message: message,
        parts: parts.values,
        attachments: attachments,
        attachmentMessages: attachmentMessages,
      );
    });
  }

  @override
  Future<List<Message>> getEmailMessagesByRfcGroup({
    required String chatId,
    required String originID,
  }) {
    final normalizedChatJid = chatId.trim();
    final originIds = _emailOriginIdCandidates(originID);
    if (normalizedChatJid.isEmpty || originIds.isEmpty) {
      return Future.value(const <Message>[]);
    }
    return (select(messages)
          ..where(
            (tbl) =>
                tbl.chatId.equals(normalizedChatJid) &
                tbl.originID.isIn(originIds),
          )
          ..orderBy([
            (tbl) => OrderingTerm.asc(tbl.timestamp),
            (tbl) => OrderingTerm.asc(tbl.deltaMsgId),
            (tbl) => OrderingTerm.asc(tbl.stanzaID),
          ]))
        .get();
  }

  @override
  Future<bool> reconcileReconnectedEmailRfcGroup({
    required String chatId,
    required String senderJid,
    required String originID,
    required int currentDeltaAccountId,
    required Iterable<int> currentDeltaMsgIds,
  }) {
    final normalizedChatId = chatId.trim();
    final normalizedSenderJid = MessageTransport.email.addressKey(senderJid);
    final normalizedOriginId = genuineEmailMessageId(originID);
    final expectedDeltaMsgIds = currentDeltaMsgIds
        .where((id) => id > 0)
        .toSet();
    if (normalizedChatId.isEmpty ||
        normalizedSenderJid == null ||
        normalizedOriginId == null ||
        currentDeltaAccountId <= DeltaAccountDefaults.legacyId ||
        expectedDeltaMsgIds.isEmpty) {
      return Future.value(false);
    }
    return transaction(() async {
      final groupRows = await getEmailMessagesByRfcGroup(
        chatId: normalizedChatId,
        originID: normalizedOriginId,
      );
      final exactGroupRows = groupRows
          .where(
            (message) =>
                message.isEmailBacked &&
                message.chatId == normalizedChatId &&
                sameNormalizedAddressValue(
                  message.senderJid,
                  normalizedSenderJid,
                ) &&
                genuineEmailMessageId(message.originID) == normalizedOriginId,
          )
          .toList(growable: false);
      final currentRows = exactGroupRows
          .where(
            (message) =>
                message.deltaAccountId == currentDeltaAccountId &&
                message.deltaMsgId != null,
          )
          .toList(growable: false);
      final currentRowIds = currentRows
          .map((message) => message.deltaMsgId)
          .whereType<int>()
          .toSet();
      if (currentRows.length != expectedDeltaMsgIds.length ||
          currentRowIds.length != expectedDeltaMsgIds.length ||
          !currentRowIds.containsAll(expectedDeltaMsgIds) ||
          currentRows.any(
            (message) =>
                message.deltaChatId == null || message.deltaChatId! <= 0,
          )) {
        return false;
      }
      final retainedRows = exactGroupRows
          .where((message) => message.deltaAccountId != currentDeltaAccountId)
          .toList(growable: false);
      if (retainedRows.isEmpty) {
        return false;
      }
      if (retainedRows.any(
        (message) =>
            message.deltaAccountId == null ||
            message.deltaAccountId! <= DeltaAccountDefaults.legacyId ||
            message.deltaChatId == null ||
            message.deltaChatId! <= 0 ||
            message.deltaMsgId == null ||
            message.deltaMsgId! <= 0,
      )) {
        return false;
      }
      if (!_reconnectedEmailProjectionIsLossless(
        retainedRows: retainedRows,
        currentRows: currentRows,
      )) {
        return false;
      }

      var keeper = _reconnectedEmailGroupKeeper(currentRows);
      if (!await _reconnectedEmailMessageCopiesCanMove(
        retainedRows: retainedRows,
        keeper: keeper,
      )) {
        return false;
      }
      if (retainedRows.any((message) => message.displayed)) {
        for (final current in currentRows) {
          if (!current.displayed) {
            await updateMessage(current.copyWith(displayed: true));
            if (current.stanzaID == keeper.stanzaID) {
              keeper = keeper.copyWith(displayed: true);
            }
          }
        }
      }
      final retainedAttachmentIds = await _emailGroupAttachmentIds(currentRows);
      final retainedAttachmentMetadata = <String, FileMetadataData>{
        for (final metadata in await fileMetadataAccessor.selectForIds(
          retainedAttachmentIds.toList(growable: false),
        ))
          metadata.id: metadata,
      };
      for (final retained in retainedRows) {
        keeper = await _mergeReconnectedEmailProjection(
          retained: retained,
          current: keeper,
        );
        await _migrateDeltaDuplicateMemberships(
          extra: retained,
          keeper: keeper,
        );
        await _migrateReconnectedEmailMessageCopies(
          retained: retained,
          keeper: keeper,
        );
        await _migratePinsToKeeper(extra: retained, keeper: keeper);
        await _migrateReconnectedEmailAttachments(
          extra: retained,
          keeper: keeper,
          retainedAttachmentIds: retainedAttachmentIds,
          retainedAttachmentMetadata: retainedAttachmentMetadata,
        );
        await _migrateReactionsToKeeper(extra: retained, keeper: keeper);
        await _rebindReconnectedEmailReferences(
          extra: retained,
          keeper: keeper,
        );
        await _deleteMessageRowWithDependents(retained);
      }
      await repairUnreadCountForChat(normalizedChatId);
      await repairChatSummaryFromMessages(normalizedChatId);
      return true;
    });
  }

  Future<Message> _mergeReconnectedEmailProjection({
    required Message retained,
    required Message current,
  }) async {
    final merged = current.copyWith(
      body: _preferPresentString(current.body, retained.body),
      htmlBody: _preferPresentString(current.htmlBody, retained.htmlBody),
      subject: _preferPresentString(current.subject, retained.subject),
      displayed: current.displayed || retained.displayed,
      rfc822BodyStatus: _bestRfc822BodyStatus(
        current.rfc822BodyStatus,
        retained.rfc822BodyStatus,
      ),
    );
    if (merged == current) {
      return current;
    }
    await updateMessage(merged);
    return merged;
  }

  Future<bool> _reconnectedEmailMessageCopiesCanMove({
    required List<Message> retainedRows,
    required Message keeper,
  }) async {
    final keeperCopy = await messageCopiesAccessor.selectByDeltaMsgId(
      keeper.requiredDeltaMsgId,
      deltaAccountId: keeper.requiredDeltaAccountId,
    );
    String? retainedShareId;
    for (final retained in retainedRows) {
      final retainedCopy = await messageCopiesAccessor.selectByDeltaMsgId(
        retained.requiredDeltaMsgId,
        deltaAccountId: retained.requiredDeltaAccountId,
      );
      if (retainedCopy == null) {
        continue;
      }
      if (retainedShareId != null && retainedShareId != retainedCopy.shareId) {
        return false;
      }
      retainedShareId = retainedCopy.shareId;
      if (keeperCopy != null && keeperCopy.shareId != retainedCopy.shareId) {
        return false;
      }
    }
    return true;
  }

  Future<void> _migrateReconnectedEmailMessageCopies({
    required Message retained,
    required Message keeper,
  }) async {
    final retainedAccountId = retained.requiredDeltaAccountId;
    final retainedMessageId = retained.requiredDeltaMsgId;
    final keeperAccountId = keeper.requiredDeltaAccountId;
    final keeperMessageId = keeper.requiredDeltaMsgId;
    final retainedCopy = await messageCopiesAccessor.selectByDeltaMsgId(
      retainedMessageId,
      deltaAccountId: retainedAccountId,
    );
    if (retainedCopy != null) {
      final keeperCopy = await messageCopiesAccessor.selectByDeltaMsgId(
        keeperMessageId,
        deltaAccountId: keeperAccountId,
      );
      if (keeperCopy == null) {
        await (update(
          messageCopies,
        )..where((table) => table.id.equals(retainedCopy.id))).write(
          MessageCopiesCompanion(
            dcAccountId: Value(keeperAccountId),
            dcChatId: Value(keeper.requiredDeltaChatId),
            dcMsgId: Value(keeperMessageId),
          ),
        );
      } else {
        await messageCopiesAccessor.deleteOne(retainedCopy.id);
      }
    }
    await (update(messageShares)..where(
          (table) =>
              table.originatorDcAccountId.equals(retainedAccountId) &
              table.originatorDcMsgId.equals(retainedMessageId),
        ))
        .write(
          MessageSharesCompanion(
            originatorDcAccountId: Value(keeperAccountId),
            originatorDcMsgId: Value(keeperMessageId),
          ),
        );
  }

  bool _reconnectedEmailProjectionIsLossless({
    required List<Message> retainedRows,
    required List<Message> currentRows,
  }) {
    if (!_reconnectedEmailStringsAreRepresentable(
          retainedRows: retainedRows,
          currentRows: currentRows,
          value: (message) => message.body,
        ) ||
        !_reconnectedEmailStringsAreRepresentable(
          retainedRows: retainedRows,
          currentRows: currentRows,
          value: (message) => message.htmlBody,
        ) ||
        !_reconnectedEmailStringsAreRepresentable(
          retainedRows: retainedRows,
          currentRows: currentRows,
          value: (message) => message.subject,
        )) {
      return false;
    }
    for (final retained in retainedRows) {
      final pseudoMessageType = retained.pseudoMessageType;
      if (pseudoMessageType != null &&
          !currentRows.any(
            (current) => current.pseudoMessageType == pseudoMessageType,
          )) {
        return false;
      }
      final pseudoMessageData = retained.pseudoMessageData;
      if (pseudoMessageData != null &&
          !currentRows.any(
            (current) =>
                mapEquals(current.pseudoMessageData, pseudoMessageData),
          )) {
        return false;
      }
      if (!_reconnectedEmailReplyIsRepresented(
        retained: retained,
        currentRows: currentRows,
      )) {
        return false;
      }
    }
    return true;
  }

  bool _reconnectedEmailStringsAreRepresentable({
    required List<Message> retainedRows,
    required List<Message> currentRows,
    required String? Function(Message message) value,
  }) {
    final currentValues = currentRows
        .map(value)
        .map((item) => item?.trim())
        .whereType<String>()
        .where((item) => item.isNotEmpty)
        .toSet();
    final missingRetainedValues = retainedRows
        .map(value)
        .map((item) => item?.trim())
        .whereType<String>()
        .where((item) => item.isNotEmpty && !currentValues.contains(item))
        .toSet();
    if (missingRetainedValues.isEmpty) {
      return true;
    }
    return currentValues.isEmpty && missingRetainedValues.length == 1;
  }

  bool _reconnectedEmailReplyIsRepresented({
    required Message retained,
    required List<Message> currentRows,
  }) {
    final retainedWireReplyId = genuineEmailMessageId(retained.replyOriginId);
    if (retainedWireReplyId != null) {
      return currentRows.any(
        (current) =>
            genuineEmailMessageId(current.replyOriginId) == retainedWireReplyId,
      );
    }
    final retainedStanzaReplyId = retained.replyStanzaId?.trim();
    final retainedMucReplyId = retained.replyMucStanzaId?.trim();
    if (retainedStanzaReplyId?.isNotEmpty != true &&
        retainedMucReplyId?.isNotEmpty != true) {
      return true;
    }
    return currentRows.any(
      (current) =>
          (retainedStanzaReplyId?.isNotEmpty == true &&
              current.replyStanzaId?.trim() == retainedStanzaReplyId) ||
          (retainedMucReplyId?.isNotEmpty == true &&
              current.replyMucStanzaId?.trim() == retainedMucReplyId),
    );
  }

  Message _reconnectedEmailGroupKeeper(List<Message> currentRows) {
    var keeper = currentRows.first;
    var keeperRank = keeper.emailContentCompletenessRank;
    for (final candidate in currentRows.skip(1)) {
      final candidateRank = candidate.emailContentCompletenessRank;
      if (candidateRank > keeperRank) {
        keeper = candidate;
        keeperRank = candidateRank;
      }
    }
    return keeper;
  }

  Future<Set<String>> _emailGroupAttachmentIds(Iterable<Message> group) async {
    final attachmentIds = <String>{
      for (final message in group)
        if (message.fileMetadataID?.trim().isNotEmpty == true)
          message.fileMetadataID!.trim(),
    };
    final messageIdsByChat = <String, List<String>>{};
    for (final message in group) {
      messageIdsByChat
          .putIfAbsent(message.chatId, () => [])
          .add(message.stanzaID);
    }
    for (final entry in messageIdsByChat.entries) {
      final attachments = await messageAttachmentsAccessor.selectForMessages(
        entry.value,
        chatId: entry.key,
      );
      attachmentIds.addAll(
        attachments.map((attachment) => attachment.fileMetadataId),
      );
    }
    return attachmentIds;
  }

  Future<void> _migrateReconnectedEmailAttachments({
    required Message extra,
    required Message keeper,
    required Set<String> retainedAttachmentIds,
    required Map<String, FileMetadataData> retainedAttachmentMetadata,
  }) async {
    final attachments = await messageAttachmentsAccessor.selectForMessage(
      extra.stanzaID,
      chatId: extra.chatId,
    );
    final linkedAttachmentIds = attachments
        .map((attachment) => attachment.fileMetadataId)
        .toSet();
    final directAttachmentId = extra.fileMetadataID?.trim();
    final candidateIds = <String>[
      ...linkedAttachmentIds,
      if (directAttachmentId != null &&
          directAttachmentId.isNotEmpty &&
          !linkedAttachmentIds.contains(directAttachmentId))
        directAttachmentId,
    ];
    final candidateMetadata = <String, FileMetadataData>{
      for (final metadata in await fileMetadataAccessor.selectForIds(
        candidateIds,
      ))
        metadata.id: metadata,
    };
    var sortOrder = await messageAttachmentsAccessor.nextSortOrder(
      keeper.stanzaID,
      chatId: keeper.chatId,
    );
    for (final candidateId in candidateIds) {
      if (retainedAttachmentIds.contains(candidateId)) {
        continue;
      }
      final metadata = candidateMetadata[candidateId];
      if (metadata == null) {
        continue;
      }
      if (retainedAttachmentMetadata.values.any(
        (retained) =>
            _fileMetadataHasSameCryptographicContent(metadata, retained),
      )) {
        continue;
      }
      final source = attachments
          .where((attachment) => attachment.fileMetadataId == candidateId)
          .firstOrNull;
      await into(messageAttachments).insert(
        MessageAttachmentsCompanion.insert(
          chatId: keeper.chatId,
          messageId: keeper.stanzaID,
          fileMetadataId: candidateId,
          sortOrder: Value(sortOrder),
          transportGroupId: Value(source?.transportGroupId),
          groupQuotedReference: Value(source?.groupQuotedReference),
        ),
        mode: InsertMode.insertOrIgnore,
      );
      sortOrder += 1;
      retainedAttachmentIds.add(candidateId);
      retainedAttachmentMetadata[candidateId] = metadata;
    }
  }

  bool _fileMetadataHasSameCryptographicContent(
    FileMetadataData left,
    FileMetadataData right,
  ) {
    return _hashesProveSameContent(
          left.plainTextHashes,
          right.plainTextHashes,
        ) ||
        _hashesProveSameContent(left.cipherTextHashes, right.cipherTextHashes);
  }

  bool _hashesProveSameContent(
    Map<mox.HashFunction, String>? left,
    Map<mox.HashFunction, String>? right,
  ) {
    if (left == null || right == null) {
      return false;
    }
    for (final entry in left.entries) {
      final leftHash = entry.value.trim().toLowerCase();
      final rightHash = right[entry.key]?.trim().toLowerCase();
      if (leftHash.isNotEmpty && rightHash != null && leftHash == rightHash) {
        return true;
      }
    }
    return false;
  }

  Future<void> _rebindReconnectedEmailReferences({
    required Message extra,
    required Message keeper,
  }) async {
    await (update(messages)..where(
          (tbl) =>
              tbl.chatId.equals(extra.chatId) &
              tbl.replyStanzaId.equals(extra.stanzaID),
        ))
        .write(MessagesCompanion(replyStanzaId: Value(keeper.stanzaID)));
    await (update(mdsDisplayedCursors)..where(
          (tbl) =>
              (tbl.chatId.equals(extra.chatId) &
              tbl.messageStanzaId.equals(extra.stanzaID)),
        ))
        .write(
          MdsDisplayedCursorsCompanion(messageStanzaId: Value(keeper.stanzaID)),
        );
  }

  @override
  Stream<List<Reaction>> watchReactionsForChat(String jid) =>
      reactionsAccessor.watchChat(jid);

  @override
  Future<List<Reaction>> getReactionsForChat(String jid) =>
      reactionsAccessor.selectByChat(jid);

  @override
  Stream<List<Reaction>> watchReactionsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) {
    final ids = messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) {
      return Stream.value(const <Reaction>[]);
    }
    return (select(reactions)..where(
          (tbl) => (tbl.chatId.equals(chatId) & tbl.messageID.isIn(ids)),
        ))
        .watch();
  }

  @override
  Future<List<Reaction>> getReactionsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) async {
    final ids = messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) {
      return const <Reaction>[];
    }
    return (select(reactions)..where(
          (tbl) => (tbl.chatId.equals(chatId) & tbl.messageID.isIn(ids)),
        ))
        .get();
  }

  @override
  Future<List<Reaction>> getReactionsForMessageSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) => reactionsAccessor.selectByMessageAndSender(
    messageId: messageId,
    senderJid: senderJid,
    chatId: chatId,
  );

  @override
  Future<ReactionState?> getReactionState({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) => reactionsAccessor.selectStateByMessageAndSender(
    messageId: messageId,
    senderJid: senderJid,
    chatId: chatId,
  );

  @override
  Future<void> clearReactionsForMessageSender({
    required String chatId,
    required String messageId,
    required String senderJid,
  }) async {
    await transaction(() async {
      await reactionsAccessor.deleteByMessageAndSender(
        messageId: messageId,
        senderJid: senderJid,
        chatId: chatId,
      );
      await reactionsAccessor.deleteStateByMessageAndSender(
        messageId: messageId,
        senderJid: senderJid,
        chatId: chatId,
      );
    });
  }

  @override
  Future<void> replaceReactions({
    required String chatId,
    required String messageId,
    required String senderJid,
    required List<String> emojis,
    required DateTime updatedAt,
    required bool identityVerified,
  }) async {
    await transaction(() async {
      final owner = await messagesAccessor.selectOne((
        chatId: chatId,
        stanzaId: messageId,
      ));
      if (owner?.retracted == true) return;
      await reactionsAccessor.deleteByMessageAndSender(
        messageId: messageId,
        senderJid: senderJid,
        chatId: chatId,
      );
      for (final emoji in emojis) {
        await into(reactions).insert(
          ReactionsCompanion.insert(
            chatId: chatId,
            messageID: messageId,
            senderJid: senderJid,
            emoji: emoji,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
      await reactionsAccessor.upsertState(
        messageId: messageId,
        senderJid: senderJid,
        updatedAt: updatedAt,
        identityVerified: identityVerified,
        chatId: chatId,
      );
    });
  }

  Future<bool> _isInternalSyncMessage({
    required String? subject,
    required String? body,
    required String? fileMetadataId,
  }) async {
    if (isMultiDeviceSyncMessage(subject: subject, body: body)) {
      return true;
    }
    final String? trimmedMetadataId = fileMetadataId?.trim();
    if (trimmedMetadataId == null || trimmedMetadataId.isEmpty) {
      return false;
    }
    final FileMetadataData? metadata = await fileMetadataAccessor.selectOne(
      trimmedMetadataId,
    );
    if (metadata == null) {
      return false;
    }
    return metadata.isCalendarSnapshot;
  }

  @override
  Future<MessageSaveResult> saveMessage(
    Message message, {
    ChatType chatType = ChatType.chat,
    String? selfJid,
    String? correctionTargetId,
  }) => transaction(() async {
    if (message.retracted) message = message.retractedCopy;
    message.requireValidDeltaLocator();
    _log.fine('Persisting message');
    final messageId = message.stanzaID;
    if (messageId.trim().isEmpty) {
      throw ArgumentError.value(
        message.stanzaID,
        'message.stanzaID',
        'Must not be empty.',
      );
    }
    final normalizedMetadataId = _normalizedFileMetadataId(
      message.fileMetadataID,
    );
    final bool isInternalSync = await _isInternalSyncMessage(
      subject: message.subject,
      body: message.body,
      fileMetadataId: normalizedMetadataId,
    );
    final currentChat = await getStoredChat(message.chatId);
    if (currentChat == null) {
      throw const FormatException('Message has no canonical owning chat.');
    }
    final bool updatesChatActivity =
        !isInternalSync &&
        !_messageExcludedFromChatSummary(message) &&
        (!message.providerSpam || currentChat.spam);
    if (correctionTargetId != null) {
      if (message.isEmailBacked) {
        throw const FormatException(
          'Email message has an XMPP correction target.',
        );
      }
      final deleted = await isDeletedMessageReference(
        chatId: currentChat.chatId,
        senderJid: message.senderJid,
        referenceId: correctionTargetId,
      );
      final targets = await getMessagesByProtocolReferenceIds(
        [correctionTargetId],
        chatId: currentChat.chatId,
        senderJid: message.senderJid,
      );
      if (deleted || targets.any((target) => target.retracted)) {
        return const MessageSaveResult(
          change: MessageSaveChange.ignored,
          unreadDelta: 0,
        );
      }
    }
    if (await isMessageDeleted(message, chat: currentChat)) {
      return const MessageSaveResult(
        change: MessageSaveChange.ignored,
        unreadDelta: 0,
      );
    }
    final existingMessage = await messagesAccessor.selectOne((
      chatId: message.chatId,
      stanzaId: messageId,
    ));
    if (existingMessage != null &&
        currentChat.type == ChatType.groupChat &&
        !message.isEmailBacked &&
        !existingMessage.canMergeRoomMessage(message)) {
      return const MessageSaveResult(
        change: MessageSaveChange.ignored,
        unreadDelta: 0,
      );
    }
    if (existingMessage == null && message.deltaMsgId != null) {
      final existingDeltaMessage = await getMessageByDeltaId(
        message.deltaMsgId!,
        deltaAccountId: message.deltaAccountId,
      );
      if (existingDeltaMessage != null) {
        _log.fine(
          'Message save ignored because the Delta locator is already stored.',
        );
        return const MessageSaveResult(
          change: MessageSaveChange.ignored,
          unreadDelta: 0,
        );
      }
    }
    final int unreadIncrement = existingMessage == null
        ? await _unreadIncrementForIncomingMessage(
            message: message,
            updatesChatActivity: updatesChatActivity,
            selfJid: selfJid,
          )
        : 0;
    final messageTimestamp =
        existingMessage?.timestamp ?? message.timestamp ?? DateTime.timestamp();
    final unreadCount =
        currentChat.open && !currentChat.defaultTransport.isEmail
        ? 0
        : currentChat.unreadCount + unreadIncrement;
    final updated =
        await (update(
          chats,
        )..where((row) => row.chatId.equals(currentChat.chatId))).write(
          ChatsCompanion(
            type: Value(chatType),
            provisional: updatesChatActivity
                ? const Value(false)
                : const Value.absent(),
            unreadCount: Value(unreadCount),
            lastChangeTimestamp:
                updatesChatActivity &&
                    messageTimestamp.isAfter(currentChat.lastChangeTimestamp)
                ? Value(messageTimestamp)
                : const Value.absent(),
            title:
                currentChat.isSelfChat &&
                    currentChat.title != ChatLabelExtension.defaultSelfTitle
                ? Value(ChatLabelExtension.defaultSelfTitle)
                : const Value.absent(),
            favorited:
                currentChat.isAxiImServerAnnouncementThread &&
                    !currentChat.favorited
                ? const Value(true)
                : const Value.absent(),
          ),
        );
    if (updated != 1) {
      throw const FormatException('Message has no canonical owning chat.');
    }
    if (chatType == ChatType.groupChat &&
        currentChat.defaultTransport.isXmpp &&
        !currentChat.isXmppRoom) {
      await _markRosterRoom(currentChat);
    }
    var trust = message.trust;
    var trusted = message.trusted;
    final deviceID = message.deviceID;
    if (trust == null && trusted == null && deviceID != null) {
      final trustData = await omemoTrustsAccessor.selectOne(
        OmemoTrust(jid: message.senderJid, device: deviceID),
      );
      trust = trustData?.state;
      trusted = trustData?.trusted;
    }
    final messageToSave = message.copyWith(
      timestamp: messageTimestamp,
      fileMetadataID: normalizedMetadataId,
      trust: trust,
      trusted: trusted,
    );
    await messagesAccessor.insertOne(messageToSave);

    MessageSaveResult result(MessageSaveChange change) => MessageSaveResult(
      change: change,
      unreadDelta: unreadCount - currentChat.unreadCount,
    );

    final persisted = await messagesAccessor.selectOne((
      chatId: message.chatId,
      stanzaId: messageId,
    ));
    if (persisted == null) {
      if (messageToSave.deltaMsgId != null) {
        final locatorOwner = await getMessageByDeltaId(
          messageToSave.deltaMsgId!,
          deltaAccountId: messageToSave.deltaAccountId,
        );
        if (locatorOwner != null) {
          _log.fine(
            'Message insert ignored because the Delta locator is claimed.',
          );
          return result(MessageSaveChange.ignored);
        }
      }
      _log.warning('Message insert ignored; retrying with upsert');
      await into(messages).insertOnConflictUpdate(messageToSave);
      return result(MessageSaveChange.upserted);
    }

    if (persisted.retracted) {
      return result(MessageSaveChange.unchanged);
    }

    final persistedMessageId = persisted.stanzaID;
    final incomingMetadataId = messageToSave.fileMetadataID;
    final hasIncomingMetadataId = incomingMetadataId != null;
    if (incomingMetadataId != null) {
      await addMessageAttachment(
        messageId: persistedMessageId,
        fileMetadataId: incomingMetadataId,
        chatId: message.chatId,
      );
    }

    final incomingBody = messageToSave.body?.trim();
    final hasIncomingBody = incomingBody?.isNotEmpty == true;
    final persistedBody = persisted.body?.trim();
    final hasPersistedBody = persistedBody?.isNotEmpty == true;

    final incomingHtml = messageToSave.htmlBody?.trim();
    final hasIncomingHtml = incomingHtml?.isNotEmpty == true;
    final persistedHtml = persisted.htmlBody?.trim();
    final hasPersistedHtml = persistedHtml?.isNotEmpty == true;

    final persistedMetadataId = persisted.fileMetadataID?.trim();
    final hasPersistedMetadataId = persistedMetadataId?.isNotEmpty == true;
    final incomingMucStanzaId = messageToSave.mucStanzaId?.trim();
    final hasIncomingMucStanzaId = incomingMucStanzaId?.isNotEmpty == true;
    final persistedMucStanzaId = persisted.mucStanzaId?.trim();
    final hasPersistedMucStanzaId = persistedMucStanzaId?.isNotEmpty == true;
    final incomingServerStanzaId = messageToSave.serverStanzaId?.trim();
    final hasIncomingServerStanzaId =
        incomingServerStanzaId?.isNotEmpty == true;
    final persistedServerStanzaId = persisted.serverStanzaId?.trim();
    final hasPersistedServerStanzaId =
        persistedServerStanzaId?.isNotEmpty == true;
    final incomingServerStanzaBy = messageToSave.serverStanzaBy?.trim();
    final hasIncomingServerStanzaBy =
        incomingServerStanzaBy?.isNotEmpty == true;
    final persistedServerStanzaBy = persisted.serverStanzaBy?.trim();
    final hasPersistedServerStanzaBy =
        persistedServerStanzaBy?.isNotEmpty == true;
    final incomingSenderRealJid = messageToSave.effectiveSenderRealJid;
    final persistedSenderRealJid = persisted.effectiveSenderRealJid;
    final hasIncomingSenderRealJid = incomingSenderRealJid?.isNotEmpty == true;
    final hasPersistedSenderRealJid =
        persistedSenderRealJid?.isNotEmpty == true;
    final incomingOccupantID = messageToSave.occupantID?.trim();
    final hasIncomingOccupantID = incomingOccupantID?.isNotEmpty == true;
    final persistedOccupantID = persisted.occupantID?.trim();
    final hasPersistedOccupantID = persistedOccupantID?.isNotEmpty == true;

    final shouldMergeBody = hasIncomingBody && !hasPersistedBody;
    final shouldMergeHtml = hasIncomingHtml && !hasPersistedHtml;
    final shouldMergeMetadataId =
        hasIncomingMetadataId && !hasPersistedMetadataId;
    final shouldMergeMucStanzaId =
        hasIncomingMucStanzaId && !hasPersistedMucStanzaId;
    final shouldMergeServerStanzaId =
        hasIncomingServerStanzaId && !hasPersistedServerStanzaId;
    final shouldMergeServerStanzaBy =
        hasIncomingServerStanzaBy && !hasPersistedServerStanzaBy;
    final shouldMergeSenderRealJid =
        hasIncomingSenderRealJid && !hasPersistedSenderRealJid;
    final shouldMergeOccupantID =
        hasIncomingOccupantID && !hasPersistedOccupantID;
    if (!shouldMergeBody &&
        !shouldMergeHtml &&
        !shouldMergeMetadataId &&
        !shouldMergeMucStanzaId &&
        !shouldMergeServerStanzaId &&
        !shouldMergeServerStanzaBy &&
        !shouldMergeSenderRealJid &&
        !shouldMergeOccupantID) {
      return result(
        existingMessage == null
            ? MessageSaveChange.inserted
            : MessageSaveChange.unchanged,
      );
    }

    await (update(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(message.chatId) &
              tbl.stanzaID.equals(messageId)),
        ))
        .write(
          MessagesCompanion(
            body: shouldMergeBody
                ? Value(messageToSave.body)
                : const Value.absent(),
            htmlBody: shouldMergeHtml
                ? Value(messageToSave.htmlBody)
                : const Value.absent(),
            fileMetadataID: shouldMergeMetadataId
                ? Value(incomingMetadataId)
                : const Value.absent(),
            mucStanzaId: shouldMergeMucStanzaId
                ? Value(incomingMucStanzaId)
                : const Value.absent(),
            serverStanzaId: shouldMergeServerStanzaId
                ? Value(incomingServerStanzaId)
                : const Value.absent(),
            serverStanzaBy: shouldMergeServerStanzaBy
                ? Value(incomingServerStanzaBy)
                : const Value.absent(),
            senderRealJid: shouldMergeSenderRealJid
                ? Value(incomingSenderRealJid)
                : const Value.absent(),
            occupantID: shouldMergeOccupantID
                ? Value(incomingOccupantID)
                : const Value.absent(),
          ),
        );
    return result(
      existingMessage == null
          ? MessageSaveChange.inserted
          : MessageSaveChange.merged,
    );
  });

  Future<int> _unreadIncrementForIncomingMessage({
    required Message message,
    required bool updatesChatActivity,
    required String? selfJid,
  }) async {
    if (!updatesChatActivity ||
        !message.hasUnreadContent ||
        message.displayed ||
        message.isFromAccount(selfJid)) {
      return 0;
    }
    final originId = message.originID?.trim();
    if (message.emailRfcGroupKey == null ||
        originId == null ||
        originId.isEmpty) {
      return 1;
    }
    final siblings = await getEmailMessagesByRfcGroup(
      chatId: message.chatId,
      originID: originId,
    );
    for (final sibling in siblings) {
      if (sibling.stanzaID == message.stanzaID) {
        continue;
      }
      if (!message.hasSameEmailRfcGroup(sibling)) {
        continue;
      }
      if (sibling.displayed ||
          !sibling.hasUnreadContent ||
          sibling.isFromAccount(selfJid)) {
        continue;
      }
      return 0;
    }
    return 1;
  }

  bool _messageExcludedFromChatSummary(Message message) {
    return message.pseudoMessageType?.isSystemStatus == true ||
        message.pseudoMessageType?.isHiddenInviteLifecycle == true;
  }

  @override
  Future<void> saveMessageError({
    required String chatId,
    required String messageId,
    required MessageError error,
  }) async {
    _log.info('Updating message error');
    await messagesAccessor.updateOne(
      MessagesCompanion(
        chatId: Value(chatId),
        stanzaID: Value(messageId),
        error: Value(error),
      ),
    );
  }

  @override
  Future<void> saveMessageDevice({
    required String chatId,
    required String messageId,
    required int deviceID,
    required String to,
  }) async {
    _log.info('Updating message device');
    await messagesAccessor.updateOne(
      MessagesCompanion(
        chatId: Value(chatId),
        stanzaID: Value(messageId),
        deviceID: Value(deviceID),
        trusted: const Value(true),
      ),
    );
  }

  @override
  Future<void> saveMessageEdit({
    required String chatId,
    required String messageId,
    required String? body,
    Value<String?> subject = const Value.absent(),
    EncryptionProtocol? encryptionProtocol,
    String? correctionStanzaId,
  }) async {
    _log.fine('Editing message');
    final correctionId = normalizeWireMessageReferenceValue(correctionStanzaId);
    if (correctionStanzaId != null && correctionId == null) {
      throw const FormatException('Invalid correction stanza ID.');
    }
    await transaction(() async {
      final message = await messagesAccessor.selectOne((
        chatId: chatId,
        stanzaId: messageId,
      ));
      if (message == null || message.retracted) return;
      final original = message.readableParts;
      final updatedSubject = subject.present
          ? subject.value?.trim()
          : original.subject;
      await messagesAccessor.updateOne(
        MessagesCompanion(
          chatId: Value(chatId),
          stanzaID: Value(messageId),
          edited: const Value(true),
          correctionStanzaIds: Value([
            ...message.correctionStanzaIds,
            if (correctionId != null &&
                !message.correctionStanzaIds.contains(correctionId))
              correctionId,
          ]),
          body: Value(body),
          subject: Value(
            updatedSubject?.isEmpty == true ? null : updatedSubject,
          ),
          encryptionProtocol: encryptionProtocol == null
              ? const Value.absent()
              : Value(encryptionProtocol),
        ),
      );
    });
  }

  @override
  Future<bool> hasProcessedMessageCorrection({
    required String accountJid,
    required String chatId,
    required String senderJid,
    required String stanzaId,
  }) async {
    final account = _normalizeXmppAccountJid(accountJid);
    final reference = normalizeWireMessageReferenceValue(stanzaId);
    if (reference == null ||
        chatId.trim().isEmpty ||
        !mox.JID.isValidJID(senderJid)) {
      throw const FormatException('Invalid correction identity.');
    }
    final chat = await getChat(chatId);
    if (chat == null || chat.accountJid != account) {
      throw const FormatException('Correction account does not own the chat.');
    }
    final match = await customSelect(
      '''
SELECT 1 FROM messages m
WHERE m.chat_jid = ? AND m.sender_jid = ? AND m.edited = 1
  AND EXISTS (
    SELECT 1 FROM json_each(m.correction_stanza_ids) WHERE value = ?
  )
UNION ALL
SELECT 1 FROM linked_xmpp_pending_mutations
WHERE principal_jid = ? AND account_jid = ? AND chat_id = ?
  AND sender_jid = ? AND stanza_id = ? AND kind = ?
LIMIT 1
''',
      variables: [
        Variable<String>(chatId),
        Variable<String>(senderJid),
        Variable<String>(reference),
        Variable<String>(principalAccountJid),
        Variable<String>(account),
        Variable<String>(chatId),
        Variable<String>(senderJid),
        Variable<String>(reference),
        Variable<String>(LinkedXmppPendingMutationKind.correction.name),
      ],
      readsFrom: {messages, linkedXmppPendingMutations},
    ).getSingleOrNull();
    return match != null;
  }

  @override
  Future<void> updateMessageAttachment({
    required String chatId,
    required String messageId,
    FileMetadataData? metadata,
    String? body,
  }) async {
    await transaction(() async {
      final existing = await messagesAccessor.selectOne((
        chatId: chatId,
        stanzaId: messageId,
      ));
      if (existing == null || existing.retracted) return;
      final normalizedMetadata = metadata == null
          ? null
          : _normalizedFileMetadataData(metadata);
      if (normalizedMetadata != null) {
        await saveFileMetadata(normalizedMetadata);
        await addMessageAttachment(
          messageId: existing.stanzaID,
          fileMetadataId: normalizedMetadata.id,
          chatId: chatId,
        );
      }
      await (update(messages)..where(
            (tbl) =>
                (tbl.chatId.equals(chatId) & tbl.stanzaID.equals(messageId)),
          ))
          .write(
            MessagesCompanion(
              fileMetadataID: normalizedMetadata != null
                  ? Value(normalizedMetadata.id)
                  : const Value.absent(),
              body: body != null ? Value(body) : const Value.absent(),
            ),
          );
    });
  }

  @override
  Future<void> clearMessageAttachment(
    String messageId, {
    required String chatId,
  }) async {
    final existing = await messagesAccessor.selectOne((
      chatId: chatId,
      stanzaId: messageId,
    ));
    if (existing == null) return;
    final metadataIds = <String>{};
    final directMetadataId = existing.fileMetadataID?.trim();
    if (directMetadataId != null && directMetadataId.isNotEmpty) {
      metadataIds.add(directMetadataId);
    }
    await transaction(() async {
      await (update(messages)..where(
            (messages) =>
                (messages.chatId.equals(chatId) &
                messages.stanzaID.equals(messageId)),
          ))
          .write(const MessagesCompanion(fileMetadataID: Value(null)));
      metadataIds.addAll(
        await deleteMessageAttachments(existing.stanzaID, chatId: chatId),
      );
    });
    for (final metadataId in metadataIds) {
      await _deleteFileMetadataIfOrphaned(metadataId);
    }
  }

  @override
  Future<void> markMessageRetracted(
    String messageId, {
    required String chatId,
  }) async {
    _log.info('Retracting message');
    final metadataIds = <String>{};
    await transaction(() async {
      final existing = await messagesAccessor.selectOne((
        chatId: chatId,
        stanzaId: messageId,
      ));
      if (existing == null) return;
      final directMetadataId = existing.fileMetadataID;
      if (directMetadataId != null) metadataIds.add(directMetadataId);
      await update(messages).replace(existing.retractedCopy);
      metadataIds.addAll(
        await deleteMessageAttachments(existing.stanzaID, chatId: chatId),
      );
      await reactionsAccessor.deleteByMessage(messageId, chatId: chatId);
      await reactionsAccessor.deleteStatesByMessage(messageId, chatId: chatId);
      await _refreshChatSummaryAfterMessageRemoval(jid: chatId);
    });
    for (final metadataId in metadataIds) {
      await _deleteFileMetadataIfOrphaned(metadataId);
    }
  }

  Future<void> _clearNotDeliveredMessageError(
    String messageId, {
    required String chatId,
  }) async {
    final normalizedMessageId = messageId.trim();
    if (normalizedMessageId.isEmpty) {
      return;
    }
    final query = update(messages)
      ..where(
        (tbl) =>
            (tbl.chatId.equals(chatId) &
                tbl.stanzaID.equals(normalizedMessageId)) &
            tbl.error.isInValues(const [MessageError.notDelivered]),
      );
    final updatedRows = await query.write(
      const MessagesCompanion(error: Value(MessageError.none)),
    );
    if (updatedRows > 0) {
      _log.info('Cleared not-delivered message error');
    }
  }

  @override
  Future<void> markDraftPartSubmitted(
    String messageId, {
    required String chatId,
    required MessageError? previousError,
  }) async {
    await (update(messages)..where(
          (row) => row.chatId.equals(chatId) & row.stanzaID.equals(messageId),
        ))
        .write(
          MessagesCompanion.custom(
            draftPartSubmitted: const Constant(true),
            error: previousError == null || previousError.isNone
                ? null
                : Constant(MessageError.none.index).iif(
                    messages.error.equals(previousError.index),
                    messages.error,
                  ),
          ),
        );
  }

  @override
  Future<void> markMessageAcked(
    String messageId, {
    required String chatId,
  }) async {
    final query = update(messages)
      ..where(
        (tbl) =>
            (tbl.chatId.equals(chatId) & tbl.stanzaID.equals(messageId)) &
            tbl.acked.equals(false),
      );
    final updatedRows = await query.write(
      const MessagesCompanion(acked: Value(true)),
    );
    if (updatedRows > 0) {
      _log.info('Marking message acked');
    }
    await _clearNotDeliveredMessageError(messageId, chatId: chatId);
  }

  @override
  Future<void> markMessageReceived(
    String messageId, {
    required String chatId,
  }) async {
    final query = update(messages)
      ..where(
        (tbl) =>
            (tbl.chatId.equals(chatId) & tbl.stanzaID.equals(messageId)) &
            tbl.received.equals(false),
      );
    final updatedRows = await query.write(
      const MessagesCompanion(received: Value(true)),
    );
    if (updatedRows > 0) {
      _log.info('Marking message received');
    }
    await _clearNotDeliveredMessageError(messageId, chatId: chatId);
  }

  @override
  Future<void> markMessageDisplayed(
    String messageId, {
    required String chatId,
  }) async {
    final query = update(messages)
      ..where(
        (tbl) =>
            (tbl.chatId.equals(chatId) & tbl.stanzaID.equals(messageId)) &
            tbl.displayed.equals(false),
      );
    final updatedRows = await query.write(
      const MessagesCompanion(displayed: Value(true)),
    );
    if (updatedRows > 0) {
      _log.info('Marking message displayed');
    }
    await _clearNotDeliveredMessageError(messageId, chatId: chatId);
  }

  @override
  Future<int> markMessagesNotDelivered(
    Iterable<String> messageIds, {
    required String chatId,
  }) async {
    final normalizedChatJid = chatId.trim();
    final normalizedMessageIds = messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (normalizedChatJid.isEmpty || normalizedMessageIds.isEmpty) {
      return 0;
    }
    final query = update(messages)
      ..where(
        (tbl) =>
            tbl.chatId.equals(normalizedChatJid) &
            tbl.stanzaID.isIn(normalizedMessageIds) &
            tbl.acked.equals(false) &
            tbl.received.equals(false) &
            tbl.displayed.equals(false) &
            tbl.error.isInValues(const [MessageError.none]),
      );
    final updatedRows = await query.write(
      const MessagesCompanion(error: Value(MessageError.notDelivered)),
    );
    if (updatedRows > 0) {
      _log.info('Marked $updatedRows messages not delivered');
    }
    return updatedRows;
  }

  @override
  Future<void> markMessageManualSendAgain({
    required String chatId,
    required String stanzaId,
    required String sendAgainStanzaId,
  }) async {
    final normalizedStanzaId = stanzaId.trim();
    final normalizedSendAgainStanzaId = sendAgainStanzaId.trim();
    if (normalizedStanzaId.isEmpty || normalizedSendAgainStanzaId.isEmpty) {
      return;
    }
    await (update(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(chatId) &
                  tbl.stanzaID.equals(normalizedStanzaId)) &
              tbl.manualSendAgainStanzaID.isNull(),
        ))
        .write(
          MessagesCompanion(
            manualSendAgainStanzaID: Value(normalizedSendAgainStanzaId),
          ),
        );
  }

  String get _throughTargetMessageSql {
    final target = alias(messages, 'target');
    return '(${messages._instantMicros.content}, messages.rowid) <= '
        '(${target._instantMicros.content}, target.rowid)';
  }

  @override
  Future<int> markMessagesStatusThrough({
    required String messageId,
    required String chatId,
    required String senderJid,
    bool acked = false,
    bool received = false,
    bool displayed = false,
    bool includeEmailBacked = true,
  }) async {
    final normalizedMessageId = messageId.trim();
    final normalizedChatJid = chatId.trim();
    final normalizedSenderJid = senderJid.trim();
    final ackedFlag = acked ? 1 : 0;
    final receivedFlag = received ? 1 : 0;
    final displayedFlag = displayed ? 1 : 0;
    if (normalizedMessageId.isEmpty ||
        normalizedChatJid.isEmpty ||
        normalizedSenderJid.isEmpty ||
        !acked && !received && !displayed) {
      return 0;
    }

    final updatedRows = await customUpdate(
      '''
UPDATE messages
SET acked = CASE WHEN ? = 1 AND delta_chat_id IS NULL AND delta_msg_id IS NULL THEN 1 ELSE acked END,
    received = CASE WHEN ? = 1 AND delta_chat_id IS NULL AND delta_msg_id IS NULL THEN 1 ELSE received END,
    displayed = CASE WHEN ? = 1 THEN 1 ELSE displayed END
WHERE chat_jid = ?
  AND LOWER(sender_jid) = LOWER(?)
  AND ${_providerSpamVisibleSql('messages')}
  AND (
    error NOT IN (${MessageError.omemoCompromisedDevice.index}, ${MessageError.omemoSessionRepairRequired.index})
    OR omemo_envelope_digest IS NOT NULL
  )
  AND (
    ? = 1
    OR (delta_chat_id IS NULL AND delta_msg_id IS NULL)
  )
  AND (
    (delta_chat_id IS NULL AND delta_msg_id IS NULL AND
      ((? = 1 AND acked = 0) OR (? = 1 AND received = 0)))
    OR (? = 1 AND displayed = 0)
  )
  AND EXISTS (
    SELECT 1
    FROM messages target
    WHERE target.chat_jid = ?
      AND target.stanza_i_d = ?
      AND ${_providerSpamVisibleSql('target')}
      AND (
        ? = 1
        OR (target.delta_chat_id IS NULL AND target.delta_msg_id IS NULL)
      )
      AND $_throughTargetMessageSql
  )
''',
      variables: [
        Variable<int>(ackedFlag),
        Variable<int>(receivedFlag),
        Variable<int>(displayedFlag),
        Variable<String>(normalizedChatJid),
        Variable<String>(normalizedSenderJid),
        Variable<int>(includeEmailBacked ? 1 : 0),
        Variable<int>(ackedFlag),
        Variable<int>(receivedFlag),
        Variable<int>(displayedFlag),
        Variable<String>(normalizedChatJid),
        Variable<String>(normalizedMessageId),
        Variable<int>(includeEmailBacked ? 1 : 0),
      ],
      updates: {messages},
    );
    if (updatedRows > 0) {
      _log.info(
        'Marking messages through $normalizedMessageId '
        '(acked=$acked received=$received displayed=$displayed)',
      );
    }
    await _clearNotDeliveredMessagesStatusThrough(
      messageId: normalizedMessageId,
      chatId: normalizedChatJid,
      senderJid: normalizedSenderJid,
      includeEmailBacked: includeEmailBacked,
    );
    return updatedRows;
  }

  Future<int> _clearNotDeliveredMessagesStatusThrough({
    required String messageId,
    required String chatId,
    required String senderJid,
    required bool includeEmailBacked,
  }) async {
    final updatedRows = await customUpdate(
      '''
UPDATE messages
SET error = ?
WHERE chat_jid = ?
  AND LOWER(sender_jid) = LOWER(?)
  AND ${_providerSpamVisibleSql('messages')}
  AND error = ?
  AND (
    ? = 1
    OR (delta_chat_id IS NULL AND delta_msg_id IS NULL)
  )
  AND EXISTS (
    SELECT 1
    FROM messages target
    WHERE target.chat_jid = ?
      AND target.stanza_i_d = ?
      AND ${_providerSpamVisibleSql('target')}
      AND (
        ? = 1
        OR (target.delta_chat_id IS NULL AND target.delta_msg_id IS NULL)
      )
      AND $_throughTargetMessageSql
  )
''',
      variables: [
        Variable<int>(MessageError.none.index),
        Variable<String>(chatId),
        Variable<String>(senderJid),
        Variable<int>(MessageError.notDelivered.index),
        Variable<int>(includeEmailBacked ? 1 : 0),
        Variable<String>(chatId),
        Variable<String>(messageId),
        Variable<int>(includeEmailBacked ? 1 : 0),
      ],
      updates: {messages},
    );
    if (updatedRows > 0) {
      _log.info('Cleared $updatedRows not-delivered message errors');
    }
    return updatedRows;
  }

  @override
  Future<void> markOutgoingMessagesDisplayedThrough({
    required String messageId,
    required String chatId,
    required String senderJid,
  }) async {
    await markMessagesStatusThrough(
      messageId: messageId,
      chatId: chatId,
      senderJid: senderJid,
      displayed: true,
    );
  }

  @override
  Future<void> deleteMessage(
    String messageId, {
    required String chatId,
    String? selfJid,
    String? emailSelfJid,
  }) => deleteMessagesByStanzaIds([messageId], chatId: chatId);

  @override
  Future<void> replaceDeltaPlaceholderSelfJids({
    required int deltaAccountId,
    required String resolvedAddress,
    required List<String> placeholderJids,
    String? selfJid,
    String? emailSelfJid,
  }) async {
    const String sqlPlaceholderToken = '?';
    const String sqlPlaceholderSeparator = ', ';
    final normalizedAddress = normalizedAddressValue(resolvedAddress);
    if (normalizedAddress == null || normalizedAddress.isEmpty) {
      return;
    }
    final normalizedPlaceholders = placeholderJids
        .map(normalizedAddressValue)
        .whereType<String>()
        .where((jid) => jid.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (normalizedPlaceholders.isEmpty) {
      return;
    }
    final placeholderClause = List<String>.filled(
      normalizedPlaceholders.length,
      sqlPlaceholderToken,
      growable: false,
    ).join(sqlPlaceholderSeparator);
    final updateMessagesSql =
        '''
UPDATE messages
SET sender_jid = ?
WHERE delta_account_id = ?
  AND sender_jid IN ($placeholderClause)
''';
    final updateChatsSql =
        '''
UPDATE chats
SET email_from_address = ?
WHERE email_from_address IN ($placeholderClause)
  AND jid IN (
    SELECT chat_jid
    FROM email_chat_accounts
    WHERE delta_account_id = ?
  )
''';
    await transaction(() async {
      final affectedChatRows = await customSelect(
        '''
SELECT DISTINCT chat_jid
FROM messages
WHERE delta_account_id = ?
  AND sender_jid IN ($placeholderClause)
''',
        variables: [
          Variable<int>(deltaAccountId),
          ...normalizedPlaceholders.map(Variable<String>.new),
        ],
        readsFrom: {messages},
      ).get();
      final affectedChats = affectedChatRows
          .map((row) => row.read<String>('chat_jid'))
          .where((jid) => jid.trim().isNotEmpty)
          .toSet();
      await customUpdate(
        updateMessagesSql,
        variables: [
          Variable<String>(normalizedAddress),
          Variable<int>(deltaAccountId),
          ...normalizedPlaceholders.map(Variable<String>.new),
        ],
        updates: {messages},
      );
      await customUpdate(
        updateChatsSql,
        variables: [
          Variable<String>(normalizedAddress),
          ...normalizedPlaceholders.map(Variable<String>.new),
          Variable<int>(deltaAccountId),
        ],
        updates: {chats},
      );
      for (final chatId in affectedChats) {
        await repairUnreadCountForChat(chatId);
      }
    });
  }

  @override
  Future<void> clearMessageHistory() async {
    _log.info('Clearing message history...');
    final directMetadataRows =
        await (selectOnly(messages)
              ..addColumns([messages.fileMetadataID])
              ..where(messages.fileMetadataID.isNotNull()))
            .get();
    final joinedMetadataRows = await (selectOnly(
      messageAttachments,
    )..addColumns([messageAttachments.fileMetadataId])).get();
    final messageMetadataIds = <String>{
      ...directMetadataRows
          .map((row) => row.read(messages.fileMetadataID))
          .whereType<String>(),
      ...joinedMetadataRows.map(
        (row) => row.read(messageAttachments.fileMetadataId)!,
      ),
    };
    await customStatement('PRAGMA foreign_keys = OFF');
    try {
      await transaction(() async {
        await delete(reactions).go();
        await delete(reactionStates).go();
        await delete(messageParticipants).go();
        await delete(messageCopies).go();
        await delete(messageShares).go();
        await delete(messageAttachments).go();
        await delete(mdsDisplayedCursors).go();
        await delete(emailChatPreviews).go();
        await delete(messages).go();
        await delete(messagePins).go();
        await delete(pinnedMessages).go();
        await delete(notifications).go();
        await (update(chats)).write(
          ChatsCompanion(
            unreadCount: const Value(0),
            lastChangeTimestamp: Value(DateTime.fromMillisecondsSinceEpoch(0)),
          ),
        );
      });
    } finally {
      await customStatement('PRAGMA foreign_keys = ON');
    }
    for (final metadataId in messageMetadataIds) {
      await _deleteFileMetadataIfOrphaned(metadataId);
    }
  }

  @override
  Future<void> removeChatMessages(String jid) async {
    final metadataIds = await transaction(() async {
      final selected = await (select(
        messages,
      )..where((row) => row.chatId.equals(jid))).get();
      return _deleteMessageRows(jid, selected);
    });
    for (final id in metadataIds) {
      await _deleteFileMetadataIfOrphaned(id);
    }
  }

  Future<void> _refreshChatSummaryAfterMessageRemoval({
    required String jid,
  }) async {
    const int emptyUnreadCount = 0;
    final chat = await getChat(jid);
    if (chat == null) return;
    final lastMessage = chat.latestMessage;
    final DateTime nextTimestamp =
        lastMessage?.timestamp ?? Chat.emptyActivityTimestamp;
    final int nextUnreadCount = lastMessage == null
        ? emptyUnreadCount
        : await countUnreadMessagesForChat(jid);
    if (chat.lastChangeTimestamp != nextTimestamp ||
        chat.unreadCount != nextUnreadCount) {
      await (update(chats)..where((row) => row.chatId.equals(jid))).write(
        ChatsCompanion(
          lastChangeTimestamp: Value(nextTimestamp),
          unreadCount: Value(nextUnreadCount),
        ),
      );
    }
  }

  @override
  Future<void> storeSharedSentEnvelope(
    Message message,
    Chat owner,
    List<String> peers,
  ) async {
    final account = owner.accountJid;
    final accountId = message.deltaAccountId;
    final nativeMessage = message.deltaMsgId;
    final nativeChat = message.deltaChatId;
    if (account == null ||
        accountId == null ||
        nativeMessage == null ||
        nativeChat == null ||
        owner.type != ChatType.chat ||
        owner.chatId != message.chatId ||
        !owner.supportsEmail ||
        !message.isFromAccount(account) ||
        message.providerSpam ||
        peers.length < 2 ||
        !peers.contains(MessageTransport.email.addressKey(owner.peerJid))) {
      return;
    }
    await transaction(() async {
      final stored = await getMessageByDeltaId(
        nativeMessage,
        deltaAccountId: accountId,
      );
      if (stored == null ||
          stored.chatId != owner.chatId ||
          stored.stanzaID != message.stanzaID ||
          !stored.isFromAccount(account)) {
        return;
      }
      if (await getShareIdForDeltaMessage(
            nativeMessage,
            deltaAccountId: accountId,
          ) !=
          null) {
        return;
      }
      final shareId = 'mailbox:$accountId:$nativeMessage';
      final participants = <MessageParticipantData>[
        MessageParticipantData(
          shareId: shareId,
          contactJid: account,
          role: MessageParticipantRole.sender,
        ),
      ];
      for (final peer in peers) {
        final chat = await ensureDirectChat(
          accountJid: account,
          peerJid: peer,
          transport: MessageTransport.email,
          includeListDetails: false,
          lastChangeTimestamp: message.timestamp,
        );
        if (!chat.providerInboxHistory || chat.provisional) {
          await updateChat(
            chatId: chat.chatId,
            changes: const ChatsCompanion(
              providerInboxHistory: Value(true),
              provisional: Value(false),
            ),
          );
        }
        participants.add(
          MessageParticipantData(
            shareId: shareId,
            contactJid: chat.chatId,
            role: MessageParticipantRole.recipient,
          ),
        );
      }
      await createMessageShare(
        share: MessageShareData(
          shareId: shareId,
          originatorDcAccountId: accountId,
          originatorDcMsgId: nativeMessage,
          createdAt: message.timestamp ?? DateTime.timestamp(),
          participantCount: participants.length,
          subject: message.subject,
        ),
        participants: participants,
      );
      await insertMessageCopy(
        shareId: shareId,
        dcMsgId: nativeMessage,
        dcChatId: nativeChat,
        dcAccountId: accountId,
      );
      for (final participant in participants.where(
        (p) => p.role == MessageParticipantRole.recipient,
      )) {
        await repairChatSummaryFromMessages(participant.contactJid);
      }
    });
  }

  @override
  Future<void> createMessageShare({
    required MessageShareData share,
    required List<MessageParticipantData> participants,
  }) async {
    await transaction(() async {
      await messageSharesAccessor.insertOrUpdateOne(share);
      for (final participant in participants) {
        await messageParticipantsAccessor.insertOrUpdateOne(participant);
      }
    });
  }

  @override
  Future<void> updateMessage(Message message) async {
    _log.fine('Updating message');
    await transaction(() async {
      final existing = await messagesAccessor.selectOne((
        chatId: message.chatId,
        stanzaId: message.stanzaID,
      ));
      if (existing == null) return;
      if (existing.retracted || message.retracted) {
        await markMessageRetracted(message.stanzaID, chatId: message.chatId);
        await update(messages).replace(message.retractedCopy);
        return;
      }
      await update(messages).replace(
        message.copyWith(
          fileMetadataID: _normalizedFileMetadataId(message.fileMetadataID),
        ),
      );
    });
  }

  @override
  Future<void> ensureEmailEncryptionStatusMarkerForChat(String chatId) async {
    final normalizedChatJid = chatId.trim();
    if (normalizedChatJid.isEmpty) {
      return;
    }
    await transaction(() async {
      final firstOpenPgpEmail = await _firstOpenPgpEmailMessageForChat(
        normalizedChatJid,
      );
      if (firstOpenPgpEmail == null) {
        return;
      }
      final markerStanzaId = emailEncryptionStatusMarkerStanzaId(
        normalizedChatJid,
      );
      final anchorTimestamp =
          firstOpenPgpEmail.timestamp ?? DateTime.timestamp();
      final markerTimestamp = anchorTimestamp.microsecondsSinceEpoch <= 0
          ? anchorTimestamp
          : anchorTimestamp.subtract(const Duration(microseconds: 1));
      final markerData = emailEncryptionStatusMarkerData(
        anchorStanzaId: firstOpenPgpEmail.stanzaID,
        anchorTimestamp: anchorTimestamp,
      );
      final existing = await messagesAccessor.selectOne((
        chatId: normalizedChatJid,
        stanzaId: markerStanzaId,
      ));
      if (existing == null) {
        await into(messages).insert(
          Message(
            stanzaID: markerStanzaId,
            senderJid: normalizedChatJid,
            chatId: normalizedChatJid,
            timestamp: markerTimestamp,
            acked: true,
            received: true,
            displayed: true,
            pseudoMessageType: PseudoMessageType.emailEncryptionStatus,
            pseudoMessageData: markerData,
          ),
        );
        return;
      }

      final existingAnchorTimestampMicros =
          existing.emailEncryptionStatusAnchorTimestampMicros;
      final anchorTimestampMicros = anchorTimestamp.microsecondsSinceEpoch;
      if (existingAnchorTimestampMicros != null &&
          existingAnchorTimestampMicros <= anchorTimestampMicros) {
        return;
      }
      await (update(messages)..where(
            (tbl) =>
                (tbl.chatId.equals(normalizedChatJid) &
                tbl.stanzaID.equals(markerStanzaId)),
          ))
          .write(
            MessagesCompanion(
              senderJid: Value(normalizedChatJid),
              chatId: Value(normalizedChatJid),
              timestamp: Value(markerTimestamp),
              acked: const Value(true),
              received: const Value(true),
              displayed: const Value(true),
              pseudoMessageType: const Value(
                PseudoMessageType.emailEncryptionStatus,
              ),
              pseudoMessageData: Value(markerData),
            ),
          );
    });
  }

  Future<Message?> _firstOpenPgpEmailMessageForChat(String chatId) async {
    final row = await customSelect(
      '''
      SELECT m.*
      FROM messages m
      WHERE m.chat_jid = ?
        AND m.pseudo_message_type IS NULL
        AND m.retracted = 0
        AND m.encryption_protocol = ?
        AND (m.delta_chat_id IS NOT NULL OR m.delta_msg_id IS NOT NULL)
        AND ${_visibleMessageSqlPredicate('m')}
        AND ${_providerSpamVisibleSql('m')}
      ${_timelineOrderSql(alias(messages, 'm'), newestFirst: false)}
      LIMIT 1
      ''',
      variables: [
        Variable<String>(chatId),
        Variable<int>(EncryptionProtocol.openPgp.index),
      ],
      readsFrom: {messages},
    ).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return messages.map(row.data);
  }

  @override
  Future<int> countUnreadMessagesForChat(
    String jid, {
    bool activeEmailSourcesOnly = false,
    ({int accountId, int chatId})? excludeNativeChat,
  }) async {
    final normalizedJid = jid.trim();
    if (normalizedJid.isEmpty) {
      return 0;
    }
    final chat = await getStoredChat(normalizedJid);
    var scope =
        messages.chatId.equals(normalizedJid) &
        messages.displayed.equals(false) &
        (!activeEmailSourcesOnly
            ? const Constant(true)
            : existsQuery(
                    select(emailChatAccounts)..where(
                      (source) =>
                          source.chatId.equalsExp(messages.chatId) &
                          source.deltaAccountId.equalsExp(
                            messages.deltaAccountId,
                          ) &
                          source.deltaChatId.equalsExp(messages.deltaChatId),
                    ),
                  ) |
                  const CustomExpression<int>(
                    r"json_extract(pseudo_message_data, '$.emailNativeGroupId')",
                  ).equalsExp(messages.deltaChatId)) &
        (chat?.spam == true
            ? const Constant(true)
            : messages.providerSpam.equals(false));
    if (excludeNativeChat != null) {
      scope =
          scope &
          coalesce<bool>([
            messages.deltaAccountId.equals(excludeNativeChat.accountId) &
                messages.deltaChatId.equals(excludeNativeChat.chatId),
            const Constant(false),
          ]).not();
    }
    var unreadCount = 0;
    final unreadEmailGroups = <String>{};
    final owner = MessageTransport.email.addressKey(chat?.accountJid);
    if (owner != null && chat?.peerJid?.trim().isNotEmpty == true) {
      final email =
          messages.deltaMsgId.isNotNull() | messages.deltaChatId.isNotNull();
      final rowCount = messages.rowId.count();
      const whitespace =
          '\u0009\u000a\u000b\u000c\u000d\u0020\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000\ufeff';
      Expression<bool> hasText(Expression<String> column) =>
          FunctionCallExpression<String>('trim', [
            column,
            const Variable<String>(whitespace),
          ]).equals('').not();
      final emailCounts = selectOnly(messages)
        ..addColumns([messages.senderJid, messages.originID, rowCount])
        ..where(
          scope &
              email &
              messages.senderJid.trim().lower().equals(owner).not() &
              (messages.pseudoMessageType.isNull() |
                  messages.pseudoMessageType.isIn(
                    PseudoMessageType.values
                        .where((type) => type.isInvite)
                        .map((type) => type.index),
                  )) &
              (hasText(messages.body) |
                  hasText(messages.subject) |
                  hasText(messages.fileMetadataID)),
        )
        ..groupBy([messages.senderJid, messages.originID]);
      for (final row in await emailCounts.get()) {
        final sender = normalizedAddressValue(row.read(messages.senderJid));
        if (sender == owner) continue;
        final group = MessageContent.rfcGroupKey(
          chatId: normalizedJid,
          senderJid: sender,
          originID: row.read(messages.originID),
        );
        if (group == null) {
          unreadCount += row.read(rowCount)!;
        } else {
          unreadEmailGroups.add(group);
        }
      }
      scope = scope & email.not();
    }
    final candidates = await (select(messages)..where((_) => scope)).get();
    for (final message in candidates) {
      if (!message.hasUnreadContent) {
        continue;
      }
      final messageAccountJid = _accountJidForUnreadMessage(
        message: message,
        chat: chat,
        principalJid: principalAccountJid,
      );
      if (!message.countsTowardUnread(
        accountJid: messageAccountJid,
        peerJid: _peerJidForUnreadMessage(message: message, chat: chat),
        isGroupChat: !message.isEmailBacked && chat?.type == ChatType.groupChat,
        myOccupantJid: null,
      )) {
        continue;
      }
      final emailGroupKey = message.emailRfcGroupKey;
      if (emailGroupKey != null) {
        unreadEmailGroups.add(emailGroupKey);
        continue;
      }
      unreadCount += 1;
    }
    return unreadCount + unreadEmailGroups.length;
  }

  @override
  Future<int> repairUnreadCountForChat(String jid) async {
    final normalizedJid = jid.trim();
    if (normalizedJid.isEmpty) {
      return 0;
    }
    final stopwatch = Stopwatch()..start();
    final unreadCount = await countUnreadMessagesForChat(normalizedJid);
    final chat = await getStoredChat(normalizedJid);
    final previousUnreadCount = chat?.unreadCount;
    final changed = chat != null && previousUnreadCount != unreadCount;
    if (changed) {
      await (update(chats)..where((row) => row.chatId.equals(normalizedJid)))
          .write(ChatsCompanion(unreadCount: Value(unreadCount)));
    }
    SafeLogging.profileTrace(
      'chat.unreadRepair',
      'end',
      fields: <String, Object?>{
        'chatHash': SafeLogging.profileFingerprint(normalizedJid),
        'previousUnread': previousUnreadCount,
        'nextUnread': unreadCount,
        'changed': changed,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    return unreadCount;
  }

  @override
  Future<void> hydrateMessageMucIdentity({
    required String chatId,
    required String messageId,
    String? senderRealJid,
    String? occupantID,
    String? mucStanzaId,
  }) async {
    final normalizedMessageId = messageId.trim();
    if (normalizedMessageId.isEmpty) {
      return;
    }
    final normalizedRealJid = bareAddress(senderRealJid)?.trim();
    if (normalizedRealJid != null && normalizedRealJid.isNotEmpty) {
      await customUpdate(
        '''
UPDATE messages
SET sender_real_jid = ?
WHERE chat_jid = ? AND stanza_i_d = ?
  AND (sender_real_jid IS NULL OR trim(sender_real_jid) = '')
''',
        variables: [
          Variable<String>(normalizedRealJid),
          Variable<String>(chatId),
          Variable<String>(normalizedMessageId),
        ],
        updates: {messages},
      );
    }
    final normalizedOccupantID = occupantID?.trim();
    if (normalizedOccupantID != null && normalizedOccupantID.isNotEmpty) {
      await customUpdate(
        '''
UPDATE messages
SET occupant_i_d = ?
WHERE chat_jid = ? AND stanza_i_d = ?
  AND (occupant_i_d IS NULL OR trim(occupant_i_d) = '' OR occupant_i_d = sender_jid)
''',
        variables: [
          Variable<String>(normalizedOccupantID),
          Variable<String>(chatId),
          Variable<String>(normalizedMessageId),
        ],
        updates: {messages},
      );
    }
    final normalizedMucStanzaId = mucStanzaId?.trim();
    if (normalizedMucStanzaId != null && normalizedMucStanzaId.isNotEmpty) {
      await customUpdate(
        '''
UPDATE messages
SET muc_stanza_id = ?
WHERE chat_jid = ? AND stanza_i_d = ?
  AND (muc_stanza_id IS NULL OR trim(muc_stanza_id) = '')
''',
        variables: [
          Variable<String>(normalizedMucStanzaId),
          Variable<String>(chatId),
          Variable<String>(normalizedMessageId),
        ],
        updates: {messages},
      );
    }
  }

  @override
  Future<void> replacePendingOutboundMucIdentity({
    required String chatId,
    required String messageId,
    required String senderJid,
    String? senderRealJid,
    String? occupantID,
  }) async {
    final normalizedMessageId = messageId.trim();
    final normalizedSenderJid = senderJid.trim();
    if (normalizedMessageId.isEmpty || normalizedSenderJid.isEmpty) {
      return;
    }
    final normalizedRealJid = bareAddress(senderRealJid)?.trim();
    final normalizedOccupantID = occupantID?.trim();
    await (update(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(chatId) &
                  tbl.stanzaID.equals(normalizedMessageId)) &
              tbl.acked.equals(false) &
              tbl.received.equals(false) &
              tbl.displayed.equals(false),
        ))
        .write(
          MessagesCompanion(
            senderJid: Value(normalizedSenderJid),
            senderRealJid: Value(
              normalizedRealJid == null || normalizedRealJid.isEmpty
                  ? null
                  : normalizedRealJid,
            ),
            occupantID: Value(
              normalizedOccupantID == null || normalizedOccupantID.isEmpty
                  ? null
                  : normalizedOccupantID,
            ),
          ),
        );
  }

  @override
  Future<void> saveMessageMucStanzaId({
    required String chatId,
    required String messageId,
    required String mucStanzaId,
  }) async {
    final normalizedMessageId = messageId.trim();
    final normalizedMucStanzaId = mucStanzaId.trim();
    if (normalizedMessageId.isEmpty || normalizedMucStanzaId.isEmpty) {
      return;
    }
    await (update(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(chatId) &
              tbl.stanzaID.equals(normalizedMessageId)),
        ))
        .write(MessagesCompanion(mucStanzaId: Value(normalizedMucStanzaId)));
  }

  @override
  Future<void> saveMessageServerStanzaId({
    required String chatId,
    required String messageId,
    String? serverStanzaId,
    String? serverStanzaBy,
  }) async {
    final normalizedMessageId = messageId.trim();
    final normalizedServerStanzaId = serverStanzaId?.trim();
    String? normalizedServerStanzaBy;
    if (serverStanzaBy != null) {
      normalizedServerStanzaBy = validatedBareAddress(serverStanzaBy);
      if (normalizedServerStanzaBy == null) {
        return;
      }
    }
    if (normalizedMessageId.isEmpty ||
        (normalizedServerStanzaId == null ||
                normalizedServerStanzaId.isEmpty) &&
            (normalizedServerStanzaBy == null ||
                normalizedServerStanzaBy.isEmpty)) {
      return;
    }
    await (update(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(chatId) &
              tbl.stanzaID.equals(normalizedMessageId)),
        ))
        .write(
          MessagesCompanion(
            serverStanzaId:
                normalizedServerStanzaId == null ||
                    normalizedServerStanzaId.isEmpty
                ? const Value.absent()
                : Value(normalizedServerStanzaId),
            serverStanzaBy:
                normalizedServerStanzaBy == null ||
                    normalizedServerStanzaBy.isEmpty
                ? const Value.absent()
                : Value(normalizedServerStanzaBy),
          ),
        );
  }

  @override
  Future<void> insertMessageCopy({
    required String shareId,
    required int dcMsgId,
    required int dcChatId,
    int dcAccountId = DeltaAccountDefaults.legacyId,
  }) async {
    await messageCopiesAccessor.insertForDeltaMessage(
      MessageCopiesCompanion.insert(
        shareId: shareId,
        dcMsgId: dcMsgId,
        dcChatId: dcChatId,
        dcAccountId: dcAccountId,
      ),
    );
  }

  @override
  Future<void> storeEmailOriginalFrom(
    String chatId,
    String stanzaId,
    int accountId,
    String address,
  ) async {
    await customUpdate(
      """
      UPDATE messages SET pseudo_message_data = json_set(COALESCE(pseudo_message_data, '{}'), '\$.emailOriginalFrom', ?)
      WHERE chat_jid = ? AND stanza_i_d = ? AND delta_account_id = ?
    """,
      variables: [
        Variable<String>(address),
        Variable<String>(chatId),
        Variable<String>(stanzaId),
        Variable<int>(accountId),
      ],
      updates: {messages},
    );
  }

  @override
  Future<bool> nativeChatHasOtherConversations(
    int accountId,
    int nativeChatId,
    String localChatId,
  ) async =>
      await (selectOnly(messages)
            ..addColumns([messages.deltaMsgId])
            ..where(
              messages.deltaAccountId.equals(accountId) &
                  messages.deltaChatId.equals(nativeChatId) &
                  messages.chatId.equals(localChatId).not(),
            )
            ..limit(1))
          .getSingleOrNull() !=
      null;

  @override
  Future<void> assignShareOriginator({
    required String shareId,
    required int originatorDcAccountId,
    required int originatorDcMsgId,
  }) => messageSharesAccessor.updateOriginator(
    shareId,
    originatorDcAccountId: originatorDcAccountId,
    originatorDcMsgId: originatorDcMsgId,
  );

  @override
  Future<void> saveMessageShareSubject({
    required String shareId,
    required String? subject,
  }) => messageSharesAccessor.updateSubject(shareId, subject);

  @override
  Future<MessageShareData?> getMessageShareById(String shareId) =>
      messageSharesAccessor.selectOne(shareId);

  @override
  Future<List<MessageParticipantData>> getParticipantsForShare(
    String shareId,
  ) => messageParticipantsAccessor.selectByShare(shareId);

  @override
  Future<List<MessageCopyData>> getMessageCopiesForShare(String shareId) {
    final storedNonOutgoing = selectOnly(messages)
      ..addColumns([messages.rowId])
      ..where(
        _copyLocator(messageCopies, messages) &
            _sentByChatAccount(messages).not(),
      );
    return (select(messageCopies)..where(
          (copy) =>
              copy.shareId.equals(shareId) & notExistsQuery(storedNonOutgoing),
        ))
        .get();
  }

  @override
  Future<String?> getShareIdForDeltaMessage(
    int deltaMsgId, {
    required int deltaAccountId,
  }) {
    final query =
        selectOnly(messageCopies).join([
            innerJoin(
              messages,
              _sentMessageCopy(messageCopies, messages),
              useColumns: false,
            ),
          ])
          ..addColumns([messageCopies.shareId])
          ..where(
            messageCopies.dcMsgId.equals(deltaMsgId) &
                messageCopies.dcAccountId.equals(deltaAccountId),
          );
    return query
        .map((row) => row.read(messageCopies.shareId))
        .getSingleOrNull();
  }

  @override
  Stream<List<Draft>> watchDrafts({required int start, required int end}) {
    return draftsAccessor.watchAll();
  }

  @override
  Future<List<Draft>> getDrafts({required int start, required int end}) {
    return draftsAccessor.selectAll();
  }

  @override
  Future<List<Draft>> getDraftsWithCalendarTaskIcs() {
    return (select(drafts)
          ..where((draft) => draft.calendarTaskIcsMessage.isNotNull())
          ..orderBy([
            (draft) => OrderingTerm.asc(draft.draftUpdatedAt),
            (draft) => OrderingTerm.asc(draft.id),
          ]))
        .get();
  }

  @override
  Stream<int> watchConversationMessageCount() {
    final countExpression = messages.stanzaID.count();
    final query = selectOnly(messages)
      ..addColumns([countExpression])
      ..where(messages.pseudoMessageType.isNull());
    return query.watchSingle().map((row) => row.read(countExpression) ?? 0);
  }

  @override
  Stream<int> watchStoredHistoryCount(
    String account,
    MessageTransport transport,
  ) {
    final owner = normalizedAddressValue(account);
    if (owner == null) throw const FormatException('Missing history account.');
    final email =
        messages.deltaMsgId.isNotNull() | messages.deltaChatId.isNotNull();
    final parts = FunctionCallExpression<String>('json_extract', [
      messages.pseudoMessageData,
      const Constant(r'$.emailPartRoot'),
    ]);
    final count = transport.isEmail
        ? parts.count(distinct: true) +
              messages.rowId.count(filter: parts.isNull())
        : messages.rowId.count();
    final query = selectOnly(messages)
      ..addColumns([count])
      ..join([
        innerJoin(
          chats,
          chats.chatId.equalsExp(messages.chatId),
          useColumns: false,
        ),
      ])
      ..where(
        chats.accountJid.equals(owner) &
            chats.type.equalsValue(ChatType.note).not() &
            messages.pseudoMessageType.isNull() &
            messages.retracted.not() &
            (transport.isEmail ? email : email.not()),
      );
    return query.watchSingle().map((row) => row.read(count)!).distinct();
  }

  @override
  Future<int> getConversationMessageCount() async {
    final countExpression = messages.stanzaID.count();
    final query = selectOnly(messages)
      ..addColumns([countExpression])
      ..where(messages.pseudoMessageType.isNull());
    final row = await query.getSingle();
    return row.read(countExpression) ?? 0;
  }

  @override
  Future<Draft?> getDraft(int id) => draftsAccessor.selectOne(id);

  @override
  Future<Draft?> getDraftBySyncId(String syncId) {
    final normalized = syncId.trim();
    if (normalized.isEmpty) return Future.value(null);
    final query = select(drafts)
      ..where((tbl) => tbl.draftSyncId.equals(normalized));
    return query.getSingleOrNull();
  }

  @override
  Future<DraftReplicaValue?> getDraftReplicaValue(String itemId) {
    final normalized = itemId.trim();
    if (normalized.isEmpty) {
      return Future.value(null);
    }
    return (select(
      draftReplicaValues,
    )..where((row) => row.itemId.equals(normalized))).getSingleOrNull();
  }

  @override
  Future<List<DraftReplicaValue>> getDraftReplicaValues(String syncId) {
    final normalized = syncId.trim();
    if (normalized.isEmpty) {
      return Future.value(const <DraftReplicaValue>[]);
    }
    return (select(draftReplicaValues)
          ..where((row) => row.draftSyncId.equals(normalized))
          ..orderBy([
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.itemId),
          ]))
        .get();
  }

  @override
  Stream<Map<String, String>> watchPendingDraftQuoteWithdrawals() =>
      customSelect(
        'SELECT item_id, counter, draft_sync_id FROM draft_replica_values '
        "WHERE publication_state = 'pending' AND "
        r"json_extract(document, '$.quoteSnapshot.retracted') = 1",
        readsFrom: {draftReplicaValues},
      ).watch().map(
        (rows) => {
          for (final row in rows)
            '${row.read<String>('item_id')}:${row.read<int>('counter')}': row
                .read<String>('draft_sync_id'),
        },
      );

  @override
  Future<List<DraftReplicaValue>> getAllDraftReplicaValues() =>
      (select(draftReplicaValues)..orderBy([
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.itemId),
          ]))
          .get();

  @override
  Future<bool> draftCausalTokenIsCurrent({
    required int id,
    required DraftCausalToken token,
  }) {
    return transaction(() async {
      final draft = await getDraft(id);
      if (draft == null ||
          draft.syncMetadata.normalizedId != token.draftId ||
          draft.hasConflict) {
        return false;
      }
      final heads = await getDraftReplicaValues(token.draftId);
      final editable = heads
          .where((head) => head.kind != DraftReplicaKind.sent)
          .singleOrNull;
      return editable != null &&
          editable.kind == DraftReplicaKind.content &&
          token.headItemIds.length == 1 &&
          token.headItemIds.contains(editable.itemId) &&
          _draftReplicaContext(heads) == token.context;
    });
  }

  @override
  Future<List<DraftReplicaValue>> getDraftReplicaValuesNeedingPublication() {
    return (select(draftReplicaValues)
          ..where((row) => row.publicationState.equals('pending'))
          ..orderBy([
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.itemId),
          ]))
        .get();
  }

  @override
  Future<List<DraftReplicaValue>> getDraftReplicaSyncIssues() {
    return (select(draftReplicaValues)
          ..where((row) => row.publicationState.equals('blocked'))
          ..orderBy([
            (row) => OrderingTerm.desc(row.createdAt),
            (row) => OrderingTerm.asc(row.itemId),
          ]))
        .get();
  }

  @override
  Stream<List<DraftSyncIssueEntry>> watchDraftReplicaSyncIssues() {
    final query =
        select(draftReplicaValues).join([
            leftOuterJoin(
              drafts,
              drafts.draftSyncId.equalsExp(draftReplicaValues.draftSyncId),
              useColumns: false,
            ),
          ])
          ..addColumns([
            drafts.id,
            drafts.draftHeadItemIds,
            drafts.draftCausalContext,
          ])
          ..where(draftReplicaValues.publicationState.equals('blocked'))
          ..orderBy([
            OrderingTerm.desc(draftReplicaValues.createdAt),
            OrderingTerm.asc(draftReplicaValues.itemId),
          ]);
    return query.map((row) {
      final value = row.readTable(draftReplicaValues);
      final headIds = row.readWithConverter(drafts.draftHeadItemIds);
      final context = row.readWithConverter(drafts.draftCausalContext);
      final canOpenRevision =
          value.kind == DraftReplicaKind.content &&
          headIds?.singleOrNull == value.itemId &&
          context?.counters[value.actorId] == value.counter;
      return DraftSyncIssueEntry(
        value: value,
        editableDraftId: canOpenRevision ? row.read(drafts.id) : null,
      );
    }).watch();
  }

  @override
  Future<({Draft draft, DraftReplicaValue value})> saveDraftReplicaValue({
    bool preparingSend = false,
    int? id,
    required String draftSyncId,
    required String itemId,
    required String actorId,
    required DraftCausalToken? observedToken,
    required DateTime createdAt,
    required DraftDocument document,
    required List<FileMetadataData> attachmentMetadata,
    required bool autosaveEnabled,
  }) {
    return transaction(() async {
      final existing = id == null ? null : await getDraft(id);
      final syncId = draftSyncId.trim();
      if (syncId.isEmpty || actorId.trim().isEmpty || itemId.trim().isEmpty) {
        throw const FormatException('Invalid draft replica identity.');
      }
      if (existing != null && existing.syncMetadata.normalizedId != syncId) {
        throw const FormatException('Draft identity changed before saving.');
      }
      if (observedToken != null && observedToken.draftId != syncId) {
        throw const FormatException(
          'Draft causal token belongs to another draft.',
        );
      }
      if (existing != null && observedToken == null) {
        throw StateError('Existing draft save requires its causal token.');
      }
      final observedContext =
          observedToken?.context ?? const DraftCausalContext.empty();
      final heads = await getDraftReplicaValues(syncId);
      final currentContext = _draftReplicaContext(heads);
      final counter = observedContext.nextCounter(actorId);
      if (counter < currentContext.nextCounter(actorId)) {
        throw DraftMutationException.staleEditor;
      }
      DraftDot? lastSendAttempt = document.lastSendAttempt;
      if (preparingSend) {
        lastSendAttempt = DraftDot(actorId: actorId, counter: counter);
      } else if (document.mayHaveBeenSent &&
          observedToken?.mayHaveBeenSent == true) {
        final opened = observedToken!.headDot;
        if (opened == null) throw DraftMutationException.staleEditor;
        final attempts = heads
            .where((head) => head.fullContext.contains(opened))
            .map((head) => head.document?.lastSendAttempt)
            .whereType<DraftDot>()
            .where(observedContext.contains)
            .toSet();
        if (attempts.length == 1) {
          lastSendAttempt = attempts.single;
        }
      }
      document = document.withSendHistory(
        lastSendAttempt: lastSendAttempt,
        sentRevisions: _observedSentRevisions(heads, observedContext),
      );
      final value = DraftReplicaValue(
        itemId: itemId,
        draftSyncId: syncId,
        actorId: actorId,
        counter: counter,
        causalContext: observedContext,
        kind: DraftReplicaKind.content,
        createdAt: createdAt.toUtc(),
        document: document,
        attachmentMetadataIds: document.attachmentMetadataIds,
        publicationState: !preparingSend
            ? 'pending'
            : heads.every((head) => head.isLocalOnly)
            ? 'localOnly'
            : 'localCheckpoint',
        syncIssue: null,
      );
      await _storeDraftReplicaValue(
        value,
        attachmentMetadata: attachmentMetadata,
      );
      final projected = await _projectDraftReplicaValues(
        syncId: syncId,
        existingOverride: existing,
        requestedDraftId: id,
        autosaveEnabled: autosaveEnabled,
      );
      if (projected == null) {
        throw StateError('A content value must project to a draft.');
      }
      return (draft: projected, value: value);
    });
  }

  DraftCausalContext _observedSentRevisions(
    List<DraftReplicaValue> heads,
    DraftCausalContext observed,
  ) {
    final sent = <String, int>{};
    for (final head in heads) {
      for (final entry in head.sentRevisions.counters.entries) {
        final seen = observed.counters[entry.key];
        if (seen == null) continue;
        final counter = entry.value < seen ? entry.value : seen;
        if (counter > (sent[entry.key] ?? 0)) sent[entry.key] = counter;
      }
    }
    return DraftCausalContext(sent);
  }

  @override
  Future<bool> applyDraftReplicaValue({
    required DraftReplicaValue value,
    required List<FileMetadataData> attachmentMetadata,
  }) {
    return transaction(() async {
      final changed = await _storeDraftReplicaValue(
        value,
        attachmentMetadata: attachmentMetadata,
      );
      await _projectDraftReplicaValues(
        syncId: value.draftSyncId,
        replicasChanged: changed,
      );
      return changed;
    });
  }

  @override
  Future<bool> applyLegacyDraftReplicaValue({
    required DraftReplicaValue value,
    required List<FileMetadataData> attachmentMetadata,
  }) {
    return transaction(() async {
      final changed = await _storeLegacyDraftReplicaValue(
        value,
        attachmentMetadata: attachmentMetadata,
      );
      await _projectDraftReplicaValues(
        syncId: value.draftSyncId,
        replicasChanged: changed,
      );
      return changed;
    });
  }

  Future<bool> _storeLegacyDraftReplicaValue(
    DraftReplicaValue imported, {
    required List<FileMetadataData> attachmentMetadata,
  }) async {
    final document = imported.document;
    if (document == null) {
      throw const FormatException('A legacy draft must have content.');
    }
    final changed = await _storeDraftReplicaValue(
      imported,
      attachmentMetadata: attachmentMetadata,
    );
    final current = await _draftReplicaValueForActor(
      imported.draftSyncId,
      imported.actorId,
    );
    if (current?.counter != imported.counter) return false;
    final quote = await _legacyDraftEmailQuote(document);
    if (quote == null) return changed;
    final actorId = const Uuid().v5(
      Namespace.url.value,
      jsonEncode(<String, String>{
        'migration': 'axichat-schema-77-email-draft-quote',
        'importedItemId': imported.itemId,
        'accountJid': quote.accountJid,
        'messageId': quote.messageId,
      }),
    );
    final converted = imported.copyWith(
      itemId: DraftReplicaValue.itemIdFor(
        draftSyncId: imported.draftSyncId,
        actorId: actorId,
      ),
      actorId: actorId,
      causalContext: imported.fullContext,
      document: DraftDocument(
        recipients: document.authoritativeRecipients,
        body: document.body,
        subject: document.subject,
        quotingEmailMessageId: quote.messageId,
        quotingEmailAccountJid: quote.accountJid,
        attachmentMetadataIds: document.attachmentMetadataIds,
        calendarTaskIcsMessage: document.calendarTaskIcsMessage,
        forwardedBlocks: document.forwardedBlocks,
        mayHaveBeenSent: document.mayHaveBeenSent,
      ),
    );
    await _storeDraftReplicaValue(
      converted,
      attachmentMetadata: attachmentMetadata,
    );
    return true;
  }

  Future<({String accountJid, String messageId})?> _legacyDraftEmailQuote(
    DraftDocument document,
  ) async {
    final stanzaId = document.quotingStanzaId?.trim();
    final originId = document.quotingOriginId?.trim();
    final references = [
      stanzaId,
      originId,
      document.quotingMucStanzaId?.trim(),
    ].where((value) => value != null && value.isNotEmpty);
    if (references.length != 1) return null;
    final List<Message> candidates;
    if (stanzaId != null && stanzaId.isNotEmpty) {
      candidates = await (select(
        messages,
      )..where((row) => row.stanzaID.equals(stanzaId))).get();
      if (candidates.length != 1) return null;
    } else if (originId != null && originId.isNotEmpty) {
      candidates = await getMessagesByOriginID(originId);
    } else {
      return null;
    }
    if (candidates.isEmpty ||
        candidates.any(
          (message) =>
              !message.isEmailBacked ||
              message.deltaAccountId != DeltaAccountDefaults.singleContextId ||
              message.emailRfcGroupKey == null,
        ) ||
        candidates.map((message) => message.emailRfcGroupKey).toSet().length !=
            1) {
      return null;
    }
    final message = candidates.first;
    final chat = await getChat(message.chatId);
    if (chat == null || chat.type != ChatType.chat) return null;
    final accountJid = MessageTransport.email.addressKey(chat.accountJid);
    final messageId = genuineEmailMessageId(message.originID);
    if (accountJid == null ||
        accountJid.isDeltaPlaceholderJid ||
        messageId == null ||
        !sameNormalizedAddressValue(accountJid, chat.emailFromAddress)) {
      return null;
    }
    final scoped = await getEmailMessageByWireIdentity(
      accountJid: accountJid,
      emailMessageId: messageId,
    );
    if (scoped == null || !scoped.hasSameEmailRfcGroup(message)) return null;
    return (accountJid: accountJid, messageId: messageId);
  }

  @override
  Future<({Draft? draft, DraftReplicaValue value})?>
  removeDraftWithReplicaValue({
    required int id,
    required String draftSyncId,
    required String itemId,
    required String actorId,
    required DateTime createdAt,
    required DraftReplicaKind kind,
    DraftCausalToken? observedToken,
  }) {
    return transaction(() async {
      if (!kind.isDeletion) {
        throw ArgumentError.value(kind, 'kind', 'Terminal kind required.');
      }
      final existing = await getDraft(id);
      if (existing == null) {
        return null;
      }
      final syncId = existing.syncMetadata.normalizedId;
      if (syncId.isEmpty || syncId != draftSyncId) {
        throw const FormatException('Draft identity changed before deletion.');
      }
      if (observedToken != null && observedToken.draftId != syncId) {
        throw const FormatException(
          'Draft causal token belongs to another draft.',
        );
      }
      final current = await getDraftReplicaValues(syncId);
      final currentContext = _draftReplicaContext(current);
      final observedContext = observedToken?.context ?? currentContext;
      if (observedContext.nextCounter(actorId) <
          currentContext.nextCounter(actorId)) {
        throw DraftMutationException.staleEditor;
      }
      final value = DraftReplicaValue(
        itemId: itemId,
        draftSyncId: syncId,
        actorId: actorId,
        counter: observedContext.nextCounter(actorId),
        causalContext: observedContext,
        kind: kind,
        createdAt: createdAt.toUtc(),
        document: null,
        attachmentMetadataIds: const <String>[],
        publicationState:
            current.isNotEmpty && current.every((head) => head.isLocalOnly)
            ? 'localOnly'
            : 'pending',
        syncIssue: null,
      );
      await _storeDraftReplicaValue(
        value,
        attachmentMetadata: const <FileMetadataData>[],
      );
      final projected = await _projectDraftReplicaValues(
        syncId: syncId,
        existingOverride: existing,
      );
      return (draft: projected, value: value);
    });
  }

  @override
  Future<({Draft? draft, DraftReplicaValue value})?> resolveDraftConflict({
    required int id,
    required String selectedItemId,
    required Map<String, int> expectedHeads,
    required String localItemId,
    required DateTime createdAt,
    required String actorId,
  }) {
    return transaction(() async {
      final existing = await getDraft(id);
      if (existing == null) {
        return null;
      }
      final syncId = existing.syncMetadata.normalizedId;
      final current = await getDraftReplicaValues(syncId);
      final currentHeads = <String, int>{
        for (final value in current) value.itemId: value.counter,
      };
      final normalizedExpectedHeads = <String, int>{};
      for (final entry in expectedHeads.entries) {
        final itemId = entry.key.trim();
        if (itemId.isEmpty || entry.value <= 0) {
          return null;
        }
        normalizedExpectedHeads[itemId] = entry.value;
      }
      if (currentHeads.length != normalizedExpectedHeads.length ||
          currentHeads.entries.any(
            (entry) => normalizedExpectedHeads[entry.key] != entry.value,
          )) {
        return null;
      }
      final selected = current
          .where((value) => value.itemId == selectedItemId.trim())
          .firstOrNull;
      if (selected == null) {
        return null;
      }
      final context = _draftReplicaContext(current);
      final value = DraftReplicaValue(
        itemId: localItemId,
        draftSyncId: syncId,
        actorId: actorId,
        counter: context.nextCounter(actorId),
        causalContext: context,
        kind: selected.kind,
        createdAt: createdAt.toUtc(),
        document: selected.document?.withSendHistory(
          sentRevisions: _observedSentRevisions(current, context),
          lastSendAttempt: selected.document?.lastSendAttempt,
        ),
        attachmentMetadataIds: selected.attachmentMetadataIds,
        publicationState: 'pending',
        syncIssue: null,
      );
      final metadata = <FileMetadataData>[];
      for (final metadataId in value.attachmentMetadataIds) {
        final entry = await getFileMetadata(metadataId);
        if (entry == null) {
          throw StateError('Selected draft attachment is unavailable.');
        }
        metadata.add(entry);
      }
      await _storeDraftReplicaValue(value, attachmentMetadata: metadata);
      final draft = await _projectDraftReplicaValues(
        syncId: syncId,
        existingOverride: existing,
      );
      return (draft: draft, value: value);
    });
  }

  @override
  Future<void> markDraftReplicaValuePublished(
    String itemId,
    int counter,
  ) async {
    await (update(draftReplicaValues)..where(
          (row) => row.itemId.equals(itemId) & row.counter.equals(counter),
        ))
        .write(
          const DraftReplicaValuesCompanion(
            publicationState: Value('published'),
            syncIssue: Value(null),
          ),
        );
  }

  @override
  Future<void> markDraftReplicaSyncIssue({
    required String itemId,
    required int counter,
    required String? issue,
  }) async {
    await (update(draftReplicaValues)..where(
          (row) => row.itemId.equals(itemId) & row.counter.equals(counter),
        ))
        .write(
          DraftReplicaValuesCompanion(
            publicationState: Value(issue == null ? 'pending' : 'blocked'),
            syncIssue: Value(issue),
          ),
        );
  }

  @override
  Future<bool> saveDraftReplicaFileMetadata({
    required String itemId,
    required int counter,
    required FileMetadataData metadata,
  }) {
    return transaction(() async {
      final value = await getDraftReplicaValue(itemId);
      if (value == null ||
          value.counter != counter ||
          !value.attachmentMetadataIds.contains(metadata.id)) {
        return false;
      }
      final original = await getFileMetadata(metadata.id);
      if (metadata.hasEncryptedSource ||
          metadata.sourceUrls?.isNotEmpty != true) {
        return false;
      }
      if (original?.hasEncryptedSource == true) {
        await saveFileMetadata(
          original!.copyWith(draftSourceUrls: metadata.sourceUrls),
        );
      } else {
        await saveFileMetadata(
          metadata.copyWith(draftSourceUrls: metadata.sourceUrls),
        );
      }
      return true;
    });
  }

  Future<DraftReplicaValue?> _draftReplicaValueForActor(
    String syncId,
    String actorId,
  ) {
    return (select(draftReplicaValues)..where(
          (row) => row.draftSyncId.equals(syncId) & row.actorId.equals(actorId),
        ))
        .getSingleOrNull();
  }

  DraftCausalContext _draftReplicaContext(Iterable<DraftReplicaValue> values) {
    var context = const DraftCausalContext.empty();
    for (final value in values) {
      context = context.mergedWith(value.fullContext);
    }
    return context;
  }

  Future<bool> _storeDraftReplicaValue(
    DraftReplicaValue value, {
    required List<FileMetadataData> attachmentMetadata,
  }) async {
    _validateDraftReplicaValue(value);
    final metadataIds = attachmentMetadata
        .map((metadata) => metadata.id)
        .toList(growable: false);
    if (!_sameOrderedStrings(value.attachmentMetadataIds, metadataIds)) {
      throw const FormatException(
        'Draft replica attachment metadata is incomplete.',
      );
    }
    final existing = await _draftReplicaValueForActor(
      value.draftSyncId,
      value.actorId,
    );
    if (existing != null) {
      if (existing.itemId != value.itemId) {
        throw const FormatException(
          'Draft replica actor maps to a different item.',
        );
      }
      if (value.counter < existing.counter) {
        return false;
      }
      if (value.counter == existing.counter) {
        if (!_draftReplicaValuesHaveSameImmutableContent(existing, value)) {
          if (existing.fullContext.counters.length >=
                  draftSyncMaxCausalActors &&
              existing.document?.quoteSnapshot != null &&
              value.document?.quoteSnapshot != null) {
            if (value.document!.quoteSnapshot!.retracted &&
                _draftReplicaValuesHaveSameImmutableContent(
                  existing.copyWith(
                    document: existing.document!.withWithdrawnQuote(),
                  ),
                  value,
                )) {
              return false;
            }
            if (existing.document!.quoteSnapshot!.retracted &&
                _draftReplicaValuesHaveSameImmutableContent(
                  existing,
                  value.copyWith(
                    document: value.document!.withWithdrawnQuote(),
                  ),
                )) {
              return false;
            }
          }
          throw const FormatException(
            'Draft replica dot refers to different content.',
          );
        }
        for (final metadata in attachmentMetadata) {
          await _saveIncomingDraftMetadata(metadata);
        }
        if (value.publicationState == 'published') {
          await markDraftReplicaValuePublished(value.itemId, value.counter);
        } else if (value.isLocalCheckpoint && !existing.isLocalCheckpoint) {
          await (update(
            draftReplicaValues,
          )..where((row) => row.itemId.equals(value.itemId))).write(
            DraftReplicaValuesCompanion(
              publicationState: Value(value.publicationState),
              syncIssue: const Value(null),
            ),
          );
        }
        return false;
      }
      if (!value.causalContext.contains(existing.dot)) {
        throw const FormatException(
          'Draft replica actor advanced without observing its prior value.',
        );
      }
    }
    final otherValues = await getDraftReplicaValues(value.draftSyncId);
    for (final other in otherValues) {
      if (other.actorId != value.actorId &&
          value.dominates(other) &&
          other.dominates(value)) {
        throw const FormatException('Cyclic draft causal relationship.');
      }
    }
    for (final metadata in attachmentMetadata) {
      await _saveIncomingDraftMetadata(metadata);
    }
    if (existing != null) {
      await _deleteDraftReplicaValue(existing.itemId);
    }
    await into(draftReplicaValues).insert(value);
    await _replaceDraftReplicaAttachmentRefs(
      itemId: value.itemId,
      attachmentMetadataIds: value.attachmentMetadataIds,
    );
    final allValues = await getDraftReplicaValues(value.draftSyncId);
    final heads = allValues
        .where(
          (candidate) => !allValues.any(
            (other) =>
                other.itemId != candidate.itemId && other.dominates(candidate),
          ),
        )
        .toList(growable: false);
    if (heads.isEmpty) {
      throw const FormatException('Draft causal state has no current value.');
    }
    final headIds = heads.map((head) => head.itemId).toSet();
    for (final candidate in allValues) {
      if (!headIds.contains(candidate.itemId)) {
        await _deleteDraftReplicaValue(candidate.itemId);
      }
    }
    return headIds.contains(value.itemId);
  }

  void _validateDraftReplicaValue(DraftReplicaValue value) {
    if (value.itemId.isEmpty ||
        value.itemId.trim() != value.itemId ||
        value.draftSyncId.isEmpty ||
        value.draftSyncId.trim() != value.draftSyncId ||
        value.actorId.isEmpty ||
        value.actorId.trim() != value.actorId ||
        value.counter <= 0 ||
        value.causalContext.counters.length > draftSyncMaxCausalActors ||
        (value.causalContext.counters[value.actorId] ?? 0) >= value.counter) {
      throw const FormatException('Invalid draft replica identity.');
    }
    if (!DraftReplicaValue.validWithdrawnQuoteIds(value.withdrawnQuoteIds)) {
      throw const FormatException('Invalid withdrawn quote identities.');
    }
    if (value.document?.hasValidSendHistory(value.causalContext, value.dot) ==
        false) {
      throw const FormatException('Invalid draft send history.');
    }
    if (value.kind.hasDocument != (value.document != null)) {
      throw const FormatException('Invalid draft replica document kind.');
    }
    if (value.kind.isDeletion && value.attachmentMetadataIds.isNotEmpty) {
      throw const FormatException(
        'Terminal draft values cannot reference attachments.',
      );
    }
    if (value.document != null &&
        !_sameOrderedStrings(
          value.document!.attachmentMetadataIds,
          value.attachmentMetadataIds,
        )) {
      throw const FormatException(
        'Draft replica attachments do not match its document.',
      );
    }
    if (!value.isLocalCheckpoint &&
        value.publicationState != 'pending' &&
        value.publicationState != 'published' &&
        value.publicationState != 'blocked') {
      throw const FormatException('Invalid draft publication state.');
    }
    final syncIssue = value.syncIssue?.trim();
    if (value.isBlocked) {
      if (syncIssue == null ||
          !DraftSyncIssue.values.any((issue) => issue.name == syncIssue)) {
        throw const FormatException('Invalid draft sync issue.');
      }
    } else if (syncIssue != null && syncIssue.isNotEmpty) {
      throw const FormatException(
        'Unblocked draft value cannot carry a sync issue.',
      );
    }
  }

  bool _draftReplicaValuesHaveSameImmutableContent(
    DraftReplicaValue first,
    DraftReplicaValue second,
  ) {
    if (first.itemId != second.itemId ||
        first.draftSyncId != second.draftSyncId ||
        first.actorId != second.actorId ||
        first.counter != second.counter ||
        first.causalContext != second.causalContext ||
        first.kind != second.kind ||
        first.createdAt.toUtc() != second.createdAt.toUtc() ||
        !_sameOrderedStrings(
          first.attachmentMetadataIds,
          second.attachmentMetadataIds,
        )) {
      return false;
    }
    if (first.document == null || second.document == null) {
      return first.document == null && second.document == null;
    }
    return first.document!.hasSameContent(second.document!);
  }

  Future<void> _replaceDraftReplicaAttachmentRefs({
    required String itemId,
    required Iterable<String> attachmentMetadataIds,
  }) async {
    final normalizedIds = _normalizedFileMetadataIds(attachmentMetadataIds);
    await _ensureFileMetadataRowsExist(normalizedIds);
    await (delete(
      draftReplicaAttachmentRefs,
    )..where((row) => row.itemId.equals(itemId))).go();
    if (normalizedIds.isEmpty) {
      return;
    }
    await batch((batch) {
      batch.insertAll(
        draftReplicaAttachmentRefs,
        normalizedIds
            .map(
              (metadataId) => DraftReplicaAttachmentRefsCompanion.insert(
                itemId: itemId,
                fileMetadataId: metadataId,
              ),
            )
            .toList(growable: false),
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  Future<void> _deleteDraftReplicaValue(String itemId) async {
    await (delete(
      draftReplicaAttachmentRefs,
    )..where((row) => row.itemId.equals(itemId))).go();
    await (delete(
      draftReplicaValues,
    )..where((row) => row.itemId.equals(itemId))).go();
  }

  Future<Draft?> _projectDraftReplicaValues({
    required String syncId,
    bool replicasChanged = true,
    Draft? existingOverride,
    int? requestedDraftId,
    bool? autosaveEnabled,
  }) async {
    final values = await getDraftReplicaValues(syncId);
    final existing = existingOverride ?? await getDraftBySyncId(syncId);
    final contentValues = values
        .where((value) => value.kind.hasDocument && value.document != null)
        .toList(growable: false);
    if (contentValues.isEmpty) {
      if (existing != null) {
        await (delete(
          draftAttachmentRefs,
        )..where((row) => row.draftId.equals(existing.id))).go();
        await draftsAccessor.deleteOne(existing.id);
      }
      return null;
    }
    final selected = contentValues.reduce(
      (latest, value) =>
          value.createdAt.isBefore(latest.createdAt) ? latest : value,
    );
    final savedAt = selected.createdAt.toUtc();
    if (!replicasChanged &&
        existing?.draftSourceId == selected.actorId &&
        existing?.draftUpdatedAt.isAtSameMomentAs(savedAt) == true) {
      return existing;
    }
    final document = selected.document!;
    final documentRecipients = document.authoritativeRecipients;
    final companion = DraftsCompanion(
      id: Value.absentIfNull(existing?.id ?? requestedDraftId),
      jids: Value(
        documentRecipients
            .map((recipient) => recipient.displayAddress)
            .toList(growable: false),
      ),
      draftSyncId: Value(syncId),
      draftUpdatedAt: Value(savedAt),
      draftSourceId: Value(selected.actorId),
      draftCausalContext: Value(_draftReplicaContext(values)),
      draftHeadItemIds: Value(
        contentValues.length == 1 &&
                values.every((head) => head.kind != DraftReplicaKind.discarded)
            ? <String>[selected.itemId]
            : values.map((value) => value.itemId).toList(growable: false),
      ),
      draftConflictSearchText: Value(
        contentValues.map((value) => value.document!.searchableText).join('\n'),
      ),
      draftConflictHasAttachments: Value(
        contentValues.any((value) => value.document!.hasAttachments),
      ),
      draftRecipients: Value(documentRecipients),
      body: Value(document.body),
      subject: Value(document.subject),
      quotingStanzaId: Value(document.quotingStanzaId),
      quotingOriginId: Value(document.quotingOriginId),
      quotingMucStanzaId: Value(document.quotingMucStanzaId),
      quotingEmailMessageId: Value(document.quotingEmailMessageId),
      quotingEmailAccountJid: Value(document.quotingEmailAccountJid),
      quoteSnapshot: Value(document.quoteSnapshot),
      attachmentMetadataIds: Value(document.attachmentMetadataIds),
      calendarTaskIcsMessage: Value(document.calendarTaskIcsMessage),
      forwardedBlocks: Value(document.forwardedBlocks),
      mayHaveBeenSent: Value(document.mayHaveBeenSent),
      autosaveEnabled: Value(
        autosaveEnabled ?? existing?.autosaveEnabled ?? false,
      ),
    );
    final draftId = existing == null
        ? await into(drafts).insert(companion)
        : existing.id;
    if (existing != null) {
      await draftsAccessor.updateOne(companion);
    }
    await _replaceDraftAttachmentRefs(
      draftId: draftId,
      attachmentMetadataIds: document.attachmentMetadataIds,
    );
    return getDraft(draftId);
  }

  bool _sameOrderedStrings(List<String> first, List<String> second) {
    if (first.length != second.length) {
      return false;
    }
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) {
        return false;
      }
    }
    return true;
  }

  Future<void> _saveIncomingDraftMetadata(FileMetadataData incoming) async {
    final existing = await getFileMetadata(incoming.id);
    if (existing?.hasEncryptedSource == true && !incoming.hasEncryptedSource) {
      if (incoming.sourceUrls?.isNotEmpty == true) {
        await saveFileMetadata(
          existing!.copyWith(draftSourceUrls: incoming.sourceUrls),
        );
      }
      return;
    }
    final sameEncryption =
        (
          existing?.encryptionScheme,
          existing?.encryptionKey,
          existing?.encryptionIV,
        ) ==
        (
          incoming.encryptionScheme,
          incoming.encryptionKey,
          incoming.encryptionIV,
        );
    final sourceUrls = <String>{
      ...?incoming.sourceUrls,
      if (sameEncryption) ...?existing?.sourceUrls,
    }.toList(growable: false);
    final cipherTextHashes = <mox.HashFunction, String>{
      if (sameEncryption) ...?existing?.cipherTextHashes,
      ...?incoming.cipherTextHashes,
    };
    final plainTextHashes = <mox.HashFunction, String>{
      ...?existing?.plainTextHashes,
      ...?incoming.plainTextHashes,
    };
    await saveFileMetadata(
      incoming.copyWith(
        filename: incoming.filename.trim().isNotEmpty
            ? incoming.filename
            : existing?.filename ?? incoming.id,
        file: switch (incoming.file) {
          null => existing?.file,
          final file => file,
        },
        sourceUrls: sourceUrls.isEmpty ? null : sourceUrls,
        mimeType: incoming.mimeType ?? existing?.mimeType,
        sizeBytes: incoming.sizeBytes ?? existing?.sizeBytes,
        width: incoming.width ?? existing?.width,
        height: incoming.height ?? existing?.height,
        draftSourceUrls:
            !incoming.hasEncryptedSource &&
                incoming.sourceUrls?.isNotEmpty == true
            ? incoming.sourceUrls
            : incoming.draftSourceUrls ?? existing?.draftSourceUrls,
        encryptionKey: incoming.encryptionKey,
        encryptionIV: incoming.encryptionIV,
        encryptionScheme: incoming.encryptionScheme,
        cipherTextHashes: cipherTextHashes.isEmpty ? null : cipherTextHashes,
        plainTextHashes: plainTextHashes.isEmpty ? null : plainTextHashes,
        thumbnailType: incoming.thumbnailType ?? existing?.thumbnailType,
        thumbnailData: incoming.thumbnailData ?? existing?.thumbnailData,
      ),
    );
  }

  @override
  Future<void> updateDraftSyncMetadata({
    required int id,
    required String draftSyncId,
    required DateTime draftUpdatedAt,
    required String draftSourceId,
  }) {
    return draftsAccessor.updateOne(
      DraftsCompanion(
        id: Value(id),
        draftSyncId: Value(draftSyncId),
        draftUpdatedAt: Value(draftUpdatedAt),
        draftSourceId: Value(draftSourceId),
      ),
    );
  }

  @override
  Future<void> updateDraftAutosaveEnabled({
    required int id,
    required bool enabled,
  }) {
    return draftsAccessor.updateOne(
      DraftsCompanion(id: Value(id), autosaveEnabled: Value(enabled)),
    );
  }

  @override
  Future<Draft?> removeDraft(int id) {
    return transaction(() async {
      final draft = await getDraft(id);
      if (draft == null) {
        return null;
      }
      await (delete(
        draftAttachmentRefs,
      )..where((tbl) => tbl.draftId.equals(id))).go();
      await draftsAccessor.deleteOne(id);
      return draft;
    });
  }

  Future<void> _replaceDraftAttachmentRefs({
    required int draftId,
    required List<String> attachmentMetadataIds,
  }) async {
    final normalizedIds = _normalizedFileMetadataIds(attachmentMetadataIds);
    await _ensureFileMetadataRowsExist(normalizedIds);
    await (delete(
      draftAttachmentRefs,
    )..where((tbl) => tbl.draftId.equals(draftId))).go();
    if (normalizedIds.isEmpty) {
      return;
    }
    await batch((batch) {
      batch.insertAll(
        draftAttachmentRefs,
        normalizedIds
            .map(
              (id) => DraftAttachmentRefsCompanion.insert(
                draftId: draftId,
                fileMetadataId: id,
              ),
            )
            .toList(growable: false),
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  @override
  Future<OmemoDevice?> getOmemoDevice(String jid) =>
      omemoDevicesAccessor.selectOne(jid);

  @override
  Future<void> saveOmemoDevice(OmemoDevice device) async {
    _log.info('Saving OMEMO device');
    await omemoDevicesAccessor.insertOrUpdateOne(await device.toDb());
  }

  @override
  Future<void> deleteOmemoDevice(String jid) async {
    await (delete(omemoDevices)..where((t) => t.jid.equals(jid))).go();
  }

  @override
  Future<OmemoDeviceList?> getOmemoDeviceList(String jid) =>
      omemoDeviceListsAccessor.selectOne(jid);

  @override
  Future<void> saveOmemoDeviceList(OmemoDeviceList data) =>
      omemoDeviceListsAccessor.insertOrUpdateOne(data);

  @override
  Future<void> deleteOmemoDeviceList(String jid) async {
    await (delete(omemoDeviceLists)..where((t) => t.jid.equals(jid))).go();
  }

  @override
  Future<List<OmemoTrust>> getOmemoTrusts(String jid) =>
      omemoTrustsAccessor.selectByJid(jid);

  @override
  Future<List<OmemoTrust>> getAllOmemoTrusts() => select(omemoTrusts).get();

  @override
  Future<OmemoTrust?> getOmemoTrust(String jid, int device) =>
      omemoTrustsAccessor.selectOne(OmemoTrust(jid: jid, device: device));

  @override
  Future<void> setOmemoTrust(OmemoTrust trust) async {
    await transaction(() async {
      await messagesAccessor.updateTrust(
        trust.device,
        trust.state,
        trust.trusted,
      );
      return omemoTrustsAccessor.insertOrUpdateOne(
        OmemoTrust(
          device: trust.device,
          jid: trust.jid,
          trust: trust.state,
          enabled: trust.enabled,
          trusted: trust.trusted,
        ),
      );
    });
  }

  @override
  Future<void> setOmemoTrustLabel({
    required String jid,
    required int device,
    required String? label,
  }) => omemoTrustsAccessor.updateOne(
    OmemoTrustsCompanion(
      device: Value(device),
      jid: Value(jid),
      label: Value(label),
    ),
  );

  @override
  Future<void> resetOmemoTrust(String jid) async {
    await transaction(() async {
      final trusts = await (delete(
        omemoTrusts,
      )..where((table) => table.jid.equals(jid))).goAndReturn();
      for (final trust in trusts) {
        await messagesAccessor.updateTrust(
          trust.device,
          trust.state,
          trust.trusted,
        );
      }
    });
  }

  @override
  Future<List<OmemoRatchet>> getOmemoRatchets(String jid) =>
      omemoRatchetsAccessor.selectByJid(jid);

  @override
  Future<void> saveOmemoRatchet(OmemoRatchet ratchet) async {
    await omemoRatchetsAccessor.insertOrUpdateOne(ratchet.toDb());
  }

  @override
  Future<void> saveOmemoRatchets(List<OmemoRatchet> ratchets) async {
    await transaction(() async {
      for (final ratchet in ratchets) {
        await omemoRatchetsAccessor.insertOrUpdateOne(ratchet.toDb());
      }
    });
  }

  @override
  Future<void> removeOmemoRatchets(List<(String, int)> ratchets) async {
    await transaction(() async {
      for (final (jid, deviceID) in ratchets) {
        await (delete(omemoRatchets)..where(
              (omemoRatchets) =>
                  omemoRatchets.jid.equals(jid) &
                  omemoRatchets.device.equals(deviceID),
            ))
            .go();
      }
    });
  }

  @override
  Future<OmemoBundleCache?> getOmemoBundleCache(String jid, int device) =>
      omemoBundleCachesAccessor.selectByKey(jid, device);

  @override
  Future<void> saveOmemoBundleCache(OmemoBundleCache cache) async {
    await omemoBundleCachesAccessor.insertOrUpdateOne(cache.toDb());
  }

  @override
  Future<void> removeOmemoBundleCache(String jid, int device) async {
    await omemoBundleCachesAccessor.deleteOne((jid, device));
  }

  @override
  Future<void> clearOmemoBundleCache() async {
    await omemoBundleCachesAccessor.clear();
  }

  @override
  Future<DateTime?> getLastPreKeyRotationTime(String jid) async {
    // For now, we'll store this in the omemo_devices table
    // You may want to add a dedicated column or table for this
    // TODO: Add lastPreKeyRotation column to omemo_devices table
    // For now, return null to indicate no rotation time stored
    return null;
  }

  @override
  Future<void> setLastPreKeyRotationTime(String jid, DateTime time) async {
    // TODO: Add lastPreKeyRotation column to omemo_devices table
    // For now, this is a no-op
    // You'll need to update the database schema to properly store this
  }

  @override
  Future<void> saveFileMetadata(FileMetadataData metadata) async {
    var stored = _normalizedFileMetadataData(metadata);
    final file = stored.file;
    final scope = _fileScope;
    if (file != null && scope != null) {
      stored = stored.copyWith(
        file: AppOwnedFileLocation(
          reference: await scope.migrateReleasedReference(
            file.reference.storageValue,
            principalJid: _releasedFileOwnerJid,
          ),
          path: file.path,
        ),
      );
    }
    await fileMetadataAccessor.insertOrUpdateOne(stored);
  }

  late final AppOwnedFileScope? _fileScope = _buildFileScope();

  AppOwnedFileScope? _buildFileScope() {
    final prefix = _databasePrefixFromFilePath();
    if (_inMemory || prefix == null) return null;
    return AppOwnedFileScope(databasePrefix: prefix, root: _file.parent);
  }

  Future<FileMetadataData> _resolveFileMetadata(
    FileMetadataData metadata,
  ) async {
    final file = metadata.file;
    final scope = _fileScope;
    if (file == null || scope == null) return metadata;
    var resolved = await scope.resolve(file.reference);
    if (resolved.path == null && file.reference.legacyPath != null) {
      resolved = await scope.resolveReleasedReference(
        file.reference,
        principalJid: _releasedFileOwnerJid,
      );
    }
    return metadata.copyWith(file: resolved);
  }

  Set<String> _fileStorageAliases(String value) {
    final scope = _fileScope;
    return scope == null ? {value} : scope.storageAliases(value);
  }

  Future<String?> _storedFileValue(String? value) async {
    final scope = _fileScope;
    if (value == null || scope == null) return value;
    return (await scope.migrateReleasedReference(
      value,
      principalJid: _releasedFileOwnerJid,
    )).storageValue;
  }

  Future<RosterItem> _storedRosterFiles(RosterItem item) async => item.copyWith(
    avatarPath: await _storedFileValue(item.avatarPath),
    contactAvatarPath: await _storedFileValue(item.contactAvatarPath),
  );

  @override
  Future<void> relocateFileMetadataPaths(Map<String, String> paths) =>
      transaction(() async {
        for (final entry in paths.entries) {
          await (update(fileMetadata)
                ..where((row) => row.path.isIn(_fileStorageAliases(entry.key))))
              .write(
                FileMetadataCompanion(
                  path: Value(await _storedFileValue(entry.value)),
                ),
              );
        }
      });

  @override
  Future<bool> hasDecryptedOmemoEnvelope({
    required String chatId,
    required String senderJid,
    required String digest,
  }) async {
    final query = selectOnly(messages)
      ..addColumns([messages.stanzaID])
      ..where(
        messages.chatId.equals(chatId) &
            messages.senderJid.equals(senderJid) &
            messages.omemoEnvelopeDigest.equals(digest) &
            messages.omemoFingerprint.isNotNull(),
      )
      ..limit(1);
    return await query.getSingleOrNull() != null;
  }

  @override
  Future<FileMetadataData?> getFileMetadata(String id) {
    final normalizedId = _normalizedFileMetadataId(id);
    if (normalizedId == null) return Future.value(null);
    return fileMetadataAccessor.selectOne(normalizedId);
  }

  @override
  Future<List<FileMetadataData>> getFileMetadataForIds(Iterable<String> ids) {
    final normalizedIds = _normalizedFileMetadataIds(ids);
    if (normalizedIds.isEmpty) return Future.value(const <FileMetadataData>[]);
    return fileMetadataAccessor.selectForIds(normalizedIds);
  }

  @override
  Future<List<FileMetadataData>> getFileMetadataReferencedByDeltaAccount(
    int deltaAccountId,
  ) async {
    final metadataIds = <String>{};
    final directRows =
        await (selectOnly(messages)
              ..addColumns([messages.fileMetadataID])
              ..where(
                messages.deltaAccountId.equals(deltaAccountId) &
                    messages.fileMetadataID.isNotNull(),
              ))
            .get();
    for (final row in directRows) {
      final metadataId = row.read(messages.fileMetadataID)?.trim();
      if (metadataId != null && metadataId.isNotEmpty) {
        metadataIds.add(metadataId);
      }
    }
    final attachmentRows =
        await (selectOnly(messageAttachments).join([
                innerJoin(
                  messages,
                  (messages.chatId.equalsExp(messageAttachments.chatId) &
                      messages.stanzaID.equalsExp(
                        messageAttachments.messageId,
                      )),
                ),
              ])
              ..addColumns([messageAttachments.fileMetadataId])
              ..where(messages.deltaAccountId.equals(deltaAccountId)))
            .get();
    for (final row in attachmentRows) {
      final metadataId = row.read(messageAttachments.fileMetadataId)?.trim();
      if (metadataId != null && metadataId.isNotEmpty) {
        metadataIds.add(metadataId);
      }
    }
    return getFileMetadataForIds(metadataIds);
  }

  @override
  Stream<FileMetadataData?> watchFileMetadata(String id) {
    final normalizedId = _normalizedFileMetadataId(id);
    if (normalizedId == null) return Stream.value(null);
    return fileMetadataAccessor.watchOne(normalizedId);
  }

  @override
  Future<void> deleteFileMetadata(String id) async {
    final normalizedId = _normalizedFileMetadataId(id);
    if (normalizedId == null) return;
    await _deleteFileMetadataIfOrphaned(normalizedId);
  }

  @override
  Future<String?> getLocalPromptState({
    required String accountJid,
    required String promptId,
  }) async {
    final normalizedAccountJid = accountJid.trim();
    final normalizedPromptId = promptId.trim();
    if (normalizedAccountJid.isEmpty || normalizedPromptId.isEmpty) {
      return null;
    }
    final row = await localPromptStatesAccessor.selectOne(
      accountJid: normalizedAccountJid,
      promptId: normalizedPromptId,
    );
    return row?.status.trim();
  }

  @override
  Future<void> saveLocalPromptState({
    required String accountJid,
    required String promptId,
    required String status,
  }) async {
    final normalizedAccountJid = accountJid.trim();
    final normalizedPromptId = promptId.trim();
    final normalizedStatus = status.trim();
    if (normalizedAccountJid.isEmpty ||
        normalizedPromptId.isEmpty ||
        normalizedStatus.isEmpty) {
      return;
    }
    await localPromptStatesAccessor.upsert(
      LocalPromptStateRow(
        accountJid: normalizedAccountJid,
        promptId: normalizedPromptId,
        status: normalizedStatus,
        updatedAtMillis: DateTime.timestamp().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Future<EmailHistoryImportJournal?> getEmailHistoryImportJournal({
    required String accountJid,
    required int deltaAccountId,
  }) async {
    final normalizedAccountJid = accountJid.trim();
    if (normalizedAccountJid.isEmpty) {
      return null;
    }
    final row = await emailHistoryImportJournalAccessor.selectOne(
      accountJid: normalizedAccountJid,
      deltaAccountId: deltaAccountId,
    );
    if (row == null) {
      return null;
    }
    return EmailHistoryImportJournal(
      accountJid: row.accountJid,
      deltaAccountId: row.deltaAccountId,
      status: row.status.trim(),
      watermarkDeltaMsgId: row.watermarkDeltaMsgId,
      targetDeltaMsgId: row.targetDeltaMsgId,
      lastProjectedDeltaMsgId: row.lastProjectedDeltaMsgId,
      fetchCompleted: row.fetchCompletedValue != 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAtMillis),
    );
  }

  @override
  Future<void> saveEmailHistoryImportJournal({
    required String accountJid,
    required int deltaAccountId,
    required String status,
    required int watermarkDeltaMsgId,
    required int targetDeltaMsgId,
    required int lastProjectedDeltaMsgId,
    required bool fetchCompleted,
  }) async {
    final normalizedAccountJid = accountJid.trim();
    final normalizedStatus = status.trim();
    if (normalizedAccountJid.isEmpty || normalizedStatus.isEmpty) {
      return;
    }
    await emailHistoryImportJournalAccessor.upsert(
      EmailHistoryImportJournalRow(
        accountJid: normalizedAccountJid,
        deltaAccountId: deltaAccountId,
        status: normalizedStatus,
        watermarkDeltaMsgId: watermarkDeltaMsgId,
        targetDeltaMsgId: targetDeltaMsgId,
        lastProjectedDeltaMsgId: lastProjectedDeltaMsgId,
        fetchCompletedValue: fetchCompleted ? 1 : 0,
        updatedAtMillis: DateTime.timestamp().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Future<void> deleteEmailHistoryImportJournal({
    required String accountJid,
    required int deltaAccountId,
  }) async {
    final normalizedAccountJid = accountJid.trim();
    if (normalizedAccountJid.isEmpty) {
      return;
    }
    await emailHistoryImportJournalAccessor.deleteOne(
      accountJid: normalizedAccountJid,
      deltaAccountId: deltaAccountId,
    );
  }

  String? _normalizedFileMetadataId(String? id) {
    final normalized = id?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    return normalized;
  }

  String _requiredFileMetadataId(String id) {
    final normalized = _normalizedFileMetadataId(id);
    if (normalized == null) {
      throw const FormatException('File metadata id cannot be empty.');
    }
    return normalized;
  }

  FileMetadataData _normalizedFileMetadataData(FileMetadataData metadata) {
    final normalizedId = _requiredFileMetadataId(metadata.id);
    if (normalizedId == metadata.id) {
      return metadata;
    }
    return metadata.copyWith(id: normalizedId);
  }

  List<String> _normalizedFileMetadataIds(Iterable<String> ids) {
    final normalizedIds = <String>[];
    final seen = <String>{};
    for (final id in ids) {
      final normalized = _normalizedFileMetadataId(id);
      if (normalized == null || !seen.add(normalized)) {
        continue;
      }
      normalizedIds.add(normalized);
    }
    return normalizedIds;
  }

  Future<void> _ensureFileMetadataRowsExist(List<String> ids) async {
    if (ids.isEmpty) return;
    final rows = await fileMetadataAccessor.selectForIds(ids);
    if (rows.length == ids.length) return;
    throw const FormatException('Missing file metadata for attachment ref.');
  }

  Future<void> _deleteFileMetadataIfOrphaned(String id) async {
    final trimmedId = _normalizedFileMetadataId(id);
    if (trimmedId == null) return;
    final orphan = await transaction(() async {
      final metadata = await fileMetadataAccessor.selectOne(trimmedId);
      if (metadata == null || await _isFileMetadataReferenced(trimmedId)) {
        return null;
      }
      await fileMetadataAccessor.deleteOne(trimmedId);
      final file = metadata.file;
      final path = metadata.path;
      final scope = _fileScope;
      if (file == null || path == null || path.isEmpty || scope == null) {
        return null;
      }
      final aliases = {
        ...scope.releasedStorageAliases(
          file.reference.storageValue,
          principalJid: _releasedFileOwnerJid,
        ),
        ..._fileStorageAliases(path),
      };
      final sibling =
          await (selectOnly(fileMetadata)
                ..addColumns([fileMetadata.path])
                ..where(fileMetadata.path.isIn(aliases))
                ..limit(1))
              .getSingleOrNull();
      if (sibling != null) return null;
      final siblings =
          await (selectOnly(fileMetadata, distinct: true)
                ..addColumns([fileMetadata.path])
                ..where(
                  fileMetadata.path.isNotNull() &
                      fileMetadata.path.like(
                        '%${_escapeLikePattern(p.basename(path))}%',
                        escapeChar: '\\',
                      ),
                ))
              .get();
      for (final row in siblings) {
        final value = row.read(fileMetadata.path)!;
        final siblingAliases = scope.releasedStorageAliases(
          value,
          principalJid: _releasedFileOwnerJid,
        );
        if (siblingAliases.any(aliases.contains) ||
            siblingAliases
                .where(p.isAbsolute)
                .any(
                  (siblingPath) => aliases
                      .where(p.isAbsolute)
                      .any((path) => p.equals(siblingPath, path)),
                )) {
          return null;
        }
      }
      return metadata;
    });
    if (orphan != null) {
      await _deleteManagedAttachmentFile(orphan);
    }
  }

  Future<bool> _isFileMetadataReferenced(String id) async {
    final messageAttachmentRefs =
        await (selectOnly(messageAttachments)
              ..addColumns([messageAttachments.fileMetadataId])
              ..where(messageAttachments.fileMetadataId.equals(id)))
            .get();
    if (messageAttachmentRefs.isNotEmpty) return true;

    final draftAttachmentRows =
        await (selectOnly(draftAttachmentRefs)
              ..addColumns([draftAttachmentRefs.fileMetadataId])
              ..where(draftAttachmentRefs.fileMetadataId.equals(id)))
            .get();
    if (draftAttachmentRows.isNotEmpty) return true;

    final draftReplicaAttachmentRows =
        await (selectOnly(draftReplicaAttachmentRefs)
              ..addColumns([draftReplicaAttachmentRefs.fileMetadataId])
              ..where(draftReplicaAttachmentRefs.fileMetadataId.equals(id)))
            .get();
    if (draftReplicaAttachmentRows.isNotEmpty) return true;

    final messageRefs =
        await (selectOnly(messages)
              ..addColumns([messages.fileMetadataID])
              ..where(messages.fileMetadataID.equals(id)))
            .get();
    if (messageRefs.isNotEmpty) return true;

    final stickerRefs =
        await (selectOnly(stickers)
              ..addColumns([stickers.fileMetadataID])
              ..where(stickers.fileMetadataID.equals(id)))
            .get();
    if (stickerRefs.isNotEmpty) return true;

    return false;
  }

  Future<Directory> _attachmentRootDirectory() async {
    return appOwnedAttachmentRootDirectory();
  }

  Future<Directory> _attachmentDirectoryForPrefix(String prefix) async {
    final root = await _attachmentRootDirectory();
    final normalizedPrefix = normalizeAttachmentStoragePrefix(prefix);
    return Directory(p.join(root.path, normalizedPrefix));
  }

  String? _databasePrefixFromFilePath() {
    final path = _file.path;
    if (path.isEmpty) return null;
    final baseName = p.basename(path);
    if (!baseName.endsWith(_databaseFileSuffix)) {
      return null;
    }
    final prefix = baseName.substring(
      0,
      baseName.length - _databaseFileSuffix.length,
    );
    final trimmed = prefix.trim();
    if (trimmed.isEmpty || trimmed != prefix) {
      return null;
    }
    return prefix;
  }

  Future<bool> _isManagedAttachmentPath(String path) async {
    if (path.isEmpty) return false;
    final scope = _fileScope;
    if (scope == null) return false;
    final reference = scope.referenceForPath(path);
    if (reference?.area != AppOwnedStorageArea.attachments) return false;
    return (await scope.resolve(reference!)).path != null;
  }

  Future<void> _deleteManagedAttachmentFile(FileMetadataData metadata) async {
    final path = metadata.path;
    if (path == null || path.isEmpty) return;
    if (!await _isManagedAttachmentPath(path)) return;
    final file = File(path);
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on Exception {
      // Ignore deletion failures.
    }
  }

  Iterable<List<T>> _chunked<T>(List<T> items, {required int batchSize}) sync* {
    for (var index = 0; index < items.length; index += batchSize) {
      final end = index + batchSize;
      yield items.sublist(index, end > items.length ? items.length : end);
    }
  }

  @override
  Future<void> addMessageAttachment({
    required String chatId,
    required String messageId,
    required String fileMetadataId,
    String? transportGroupId,
    int? sortOrder,
    String? groupQuotedStanzaId,
  }) async {
    final normalizedMetadataId = _requiredFileMetadataId(fileMetadataId);
    await transaction(() async {
      final owner = await messagesAccessor.selectOne((
        chatId: chatId,
        stanzaId: messageId,
      ));
      if (owner?.retracted == true) return;
      await _ensureFileMetadataRowsExist(<String>[normalizedMetadataId]);
      final existing =
          await (select(messageAttachments)..where(
                (tbl) =>
                    (tbl.chatId.equals(chatId) &
                        tbl.messageId.equals(messageId)) &
                    tbl.fileMetadataId.equals(normalizedMetadataId),
              ))
              .getSingleOrNull();
      if (existing != null) {
        final shouldUpdateGroup =
            transportGroupId != null &&
            existing.transportGroupId != transportGroupId;
        final shouldUpdateOrder =
            sortOrder != null && existing.sortOrder != sortOrder;
        final shouldUpdateGroupQuote =
            groupQuotedStanzaId != null &&
            existing.groupQuotedReference != groupQuotedStanzaId;
        if (shouldUpdateGroup || shouldUpdateOrder || shouldUpdateGroupQuote) {
          await (update(
            messageAttachments,
          )..where((tbl) => tbl.id.equals(existing.id))).write(
            MessageAttachmentsCompanion(
              transportGroupId: shouldUpdateGroup
                  ? Value(transportGroupId)
                  : const Value.absent(),
              sortOrder: shouldUpdateOrder
                  ? Value(sortOrder)
                  : const Value.absent(),
              groupQuotedReference: shouldUpdateGroupQuote
                  ? Value(groupQuotedStanzaId)
                  : const Value.absent(),
            ),
          );
        }
        return;
      }
      final nextOrder =
          sortOrder ??
          await messageAttachmentsAccessor.nextSortOrder(
            messageId,
            chatId: chatId,
          );
      if (nextOrder >= _messageAttachmentMaxCount) {
        _log.warning('Skipping attachment insert after reaching max count.');
        return;
      }
      await into(messageAttachments).insert(
        MessageAttachmentsCompanion.insert(
          chatId: chatId,
          messageId: messageId,
          fileMetadataId: normalizedMetadataId,
          sortOrder: Value(nextOrder),
          transportGroupId: Value.absentIfNull(transportGroupId),
          groupQuotedReference: Value.absentIfNull(groupQuotedStanzaId),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  @override
  Future<void> replaceMessageAttachments({
    required String chatId,
    required String messageId,
    required List<String> fileMetadataIds,
    String? transportGroupId,
    String? groupQuotedStanzaId,
  }) async {
    final normalizedIds = _normalizedFileMetadataIds(fileMetadataIds);
    final limitedIds = normalizedIds.length > _messageAttachmentMaxCount
        ? normalizedIds.take(_messageAttachmentMaxCount).toList(growable: false)
        : normalizedIds;
    if (limitedIds.length < normalizedIds.length) {
      _log.warning('Dropping message attachments beyond max count.');
    }
    await transaction(() async {
      final owner = await messagesAccessor.selectOne((
        chatId: chatId,
        stanzaId: messageId,
      ));
      if (owner?.retracted == true) return;
      await _ensureFileMetadataRowsExist(limitedIds);
      await messageAttachmentsAccessor.deleteForMessage(
        messageId,
        chatId: chatId,
      );
      if (limitedIds.isEmpty) return;
      const attachmentSortOrderStart = 0;
      const attachmentSortOrderStep = 1;
      var order = attachmentSortOrderStart;
      for (final metadataId in limitedIds) {
        await into(messageAttachments).insert(
          MessageAttachmentsCompanion.insert(
            chatId: chatId,
            messageId: messageId,
            fileMetadataId: metadataId,
            sortOrder: Value(order),
            transportGroupId: Value.absentIfNull(transportGroupId),
            groupQuotedReference: Value.absentIfNull(groupQuotedStanzaId),
          ),
          mode: InsertMode.insertOrIgnore,
        );
        order += attachmentSortOrderStep;
      }
    });
  }

  @override
  Future<List<MessageAttachmentData>> getMessageAttachments(
    String messageId, {
    required String chatId,
  }) => messageAttachmentsAccessor.selectForMessage(messageId, chatId: chatId);

  @override
  Future<Map<String, List<MessageAttachmentData>>>
  getMessageAttachmentsForMessages(
    Iterable<String> messageIds, {
    required String chatId,
  }) async {
    final ids = messageIds.toList(growable: false);
    if (ids.isEmpty) return const {};
    final attachments = await messageAttachmentsAccessor.selectForMessages(
      ids,
      chatId: chatId,
    );
    final grouped = <String, List<MessageAttachmentData>>{};
    for (final attachment in attachments) {
      grouped.putIfAbsent(attachment.messageId, () => []).add(attachment);
    }
    return grouped;
  }

  @override
  Future<List<MessageAttachmentData>> getMessageAttachmentsForGroup(
    String transportGroupId, {
    required String chatId,
  }) => messageAttachmentsAccessor.selectForGroup(
    transportGroupId,
    chatId: chatId,
  );

  @override
  Future<List<String>> deleteMessageAttachments(
    String messageId, {
    required String chatId,
  }) async {
    final attachments = await messageAttachmentsAccessor.selectForMessage(
      messageId,
      chatId: chatId,
    );
    if (attachments.isEmpty) return const [];
    await messageAttachmentsAccessor.deleteForMessage(
      messageId,
      chatId: chatId,
    );
    return attachments.map((attachment) => attachment.fileMetadataId).toList();
  }

  @override
  Stream<List<MessageCollectionMembershipEntry>>
  watchMessageCollectionMemberships(String collectionId, {String? chatId}) {
    final query = select(messageCollectionMemberships)
      ..where(
        (tbl) =>
            tbl.collectionId.equals(collectionId) & tbl.active.equals(true),
      )
      ..orderBy([
        (tbl) => OrderingTerm(expression: tbl.addedAt, mode: OrderingMode.desc),
        (tbl) => OrderingTerm(
          expression: tbl.messageReferenceId,
          mode: OrderingMode.desc,
        ),
      ]);
    final normalizedChatJid = chatId?.trim();
    if (normalizedChatJid != null && normalizedChatJid.isNotEmpty) {
      query.where((tbl) => tbl.chatId.equals(normalizedChatJid));
    }
    return query.watch();
  }

  @override
  Stream<List<FolderMessageItem>> watchFolderMessageItems(
    String collectionId, {
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
    String? chatId,
    String query = '',
    bool ascending = false,
    int? limit,
  }) => _watchRecipientReadModel(
    () => _folderMessageItemsSnapshot(
      collectionId,
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
      chatId: chatId,
      query: query,
      ascending: ascending,
      limit: limit,
    ),
    alsoWatch: chatsAccessor._previewTables,
  ).distinct(listEquals);

  @override
  Future<List<MessageCollectionMembershipEntry>>
  getMessageCollectionMemberships(
    String collectionId, {
    String? chatId,
    bool includeInactive = false,
  }) {
    final query = select(messageCollectionMemberships)
      ..where((tbl) => tbl.collectionId.equals(collectionId))
      ..orderBy([
        (tbl) => OrderingTerm(expression: tbl.addedAt, mode: OrderingMode.desc),
        (tbl) => OrderingTerm(
          expression: tbl.messageReferenceId,
          mode: OrderingMode.desc,
        ),
      ]);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    final normalizedChatJid = chatId?.trim();
    if (normalizedChatJid != null && normalizedChatJid.isNotEmpty) {
      query.where((tbl) => tbl.chatId.equals(normalizedChatJid));
    }
    return query.get();
  }

  @override
  Future<List<FolderMessageItem>> getFolderMessageItems(
    String collectionId, {
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},

    String? chatId,
    bool includeInactive = false,
  }) async {
    if (!includeInactive) {
      return _folderMessageItemsSnapshot(
        collectionId,
        unknownSenderPolicy: unknownSenderPolicy,
        ownedSenderAddresses: ownedSenderAddresses,
        requestPlacements: requestPlacements,
        chatId: chatId,
      );
    }
    return _folderMessageItemsFromRows(
      await _folderMessageItemsQuery(
        collectionId,
        chatId: chatId,
        includeInactive: true,
        ordered: true,
      ).get(),
    );
  }

  @override
  Future<List<MessageCollectionMembershipEntry>>
  getAllMessageCollectionMemberships({bool includeInactive = false}) {
    final query = select(messageCollectionMemberships)
      ..orderBy([
        (tbl) => OrderingTerm(expression: tbl.addedAt, mode: OrderingMode.desc),
        (tbl) => OrderingTerm(
          expression: tbl.messageReferenceId,
          mode: OrderingMode.desc,
        ),
      ]);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    return query.get();
  }

  @override
  Stream<List<MessageCollectionMembershipEntry>>
  watchAllMessageCollectionMemberships({
    bool includeInactive = false,
    String? chatId,
  }) {
    final query = select(messageCollectionMemberships)
      ..orderBy([
        (tbl) => OrderingTerm(expression: tbl.addedAt, mode: OrderingMode.desc),
        (tbl) => OrderingTerm(
          expression: tbl.messageReferenceId,
          mode: OrderingMode.desc,
        ),
      ]);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    final normalizedChatJid = chatId?.trim();
    if (normalizedChatJid != null && normalizedChatJid.isNotEmpty) {
      query.where((tbl) => tbl.chatId.equals(normalizedChatJid));
    }
    return query.watch();
  }

  @override
  JoinedSelectStatement<HasResultSet, dynamic> _folderMessageItemsQuery(
    String collectionId, {
    String? chatId,
    required bool includeInactive,
    required bool ordered,
  }) {
    final memberships = messageCollectionMemberships;
    final query = select(memberships).join([
      leftOuterJoin(
        messages,
        _folderMessageJoinPredicate(memberships, messages),
      ),
      leftOuterJoin(chats, chats.chatId.equalsExp(memberships.chatId)),
      _joinChatRoster(chats),
    ]);
    query.where(memberships.collectionId.equals(collectionId));
    if (!includeInactive) {
      query.where(memberships.active.equals(true));
    }
    final normalizedChatJid = chatId?.trim();
    if (normalizedChatJid != null && normalizedChatJid.isNotEmpty) {
      query.where(memberships.chatId.equals(normalizedChatJid));
    }
    if (ordered) {
      query.orderBy([
        OrderingTerm.desc(memberships.addedAt),
        OrderingTerm.desc(memberships.messageReferenceId),
      ]);
    }
    return query;
  }

  Expression<bool> _folderMessageJoinPredicate(
    $MessageCollectionMembershipsTable memberships,
    $MessagesTable messages,
  ) {
    final sameChat = messages.chatId.equalsExp(memberships.chatId);
    return (sameChat &
            messages.stanzaID.equalsExp(memberships.messageReferenceId)) |
        (sameChat &
            messages.originID.equalsExp(memberships.messageReferenceId)) |
        (sameChat &
            messages.mucStanzaId.equalsExp(memberships.messageReferenceId)) |
        (sameChat &
            memberships.deltaMsgId.isNotNull() &
            memberships.deltaAccountId.isNotNull() &
            messages.deltaMsgId.equalsExp(memberships.deltaMsgId) &
            messages.deltaAccountId.equalsExp(memberships.deltaAccountId));
  }

  List<FolderMessageItem> _folderMessageItemsFromRows(List<TypedResult> rows) {
    final items = <FolderMessageItem>[];
    for (final row in rows) {
      final entry = row.readTable(messageCollectionMemberships);
      final message = row.readTableOrNull(messages);
      final item = FolderMessageItem(
        collectionId: entry.collectionId,
        chatId: entry.chatId,
        messageReferenceId: entry.messageReferenceId,
        messageStanzaId: entry.messageStanzaId,
        messageOriginId: entry.messageOriginId,
        messageMucStanzaId: entry.messageMucStanzaId,
        deltaAccountId: entry.deltaAccountId,
        deltaMsgId: entry.deltaMsgId,
        addedAt: entry.addedAt,
        active: entry.active,
        message: message,
        chat: _chatWithRoster(row, chats),
      );
      items.add(item);
    }
    return _groupFolderMessageItems(items).values.toList(growable: false);
  }

  Map<(String, String, String, String), FolderMessageItem>
  _groupFolderMessageItems(Iterable<FolderMessageItem> items) {
    final grouped = <(String, String, String, String), FolderMessageItem>{};
    for (final item in items) {
      final existing = grouped[item.itemKey];
      if (existing == null) {
        grouped[item.itemKey] = item;
        continue;
      }
      final message = item.message;
      final stored = existing.message;
      if (message != null &&
          stored != null &&
          message.emailContentCompletenessRank >
              stored.emailContentCompletenessRank) {
        grouped[item.itemKey] = item;
      }
    }
    return grouped;
  }

  @override
  Future<MessageCollectionMembershipEntry?> getMessageCollectionMembership({
    required String collectionId,
    required String chatId,
    required String messageReferenceId,
  }) {
    final query = select(messageCollectionMemberships)
      ..where((tbl) => tbl.collectionId.equals(collectionId))
      ..where((tbl) => tbl.chatId.equals(chatId))
      ..where((tbl) => tbl.messageReferenceId.equals(messageReferenceId));
    return query.getSingleOrNull();
  }

  (int?, int?) _collectionDeltaIdentity(int? accountId, int? messageId) {
    if ((accountId == null) != (messageId == null)) {
      throw const FormatException('Incomplete Delta collection identity.');
    }
    return (accountId, messageId);
  }

  @override
  Future<void> applyMessageCollectionMembershipMutation({
    required String collectionId,
    required String chatId,
    required String messageReferenceId,
    required String? messageStanzaId,
    required String? messageOriginId,
    required String? messageMucStanzaId,
    required int? deltaAccountId,
    required int? deltaMsgId,
    required DateTime addedAt,
    required bool active,
  }) async {
    final normalizedCollectionId = collectionId.trim();
    final normalizedChatJid = chatId.trim();
    final normalizedReferenceId = messageReferenceId.trim();
    if (normalizedCollectionId.isEmpty ||
        normalizedChatJid.isEmpty ||
        normalizedReferenceId.isEmpty) {
      return;
    }
    String? normalizeValue(String? value) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) {
        return null;
      }
      return trimmed;
    }

    final supplied = _collectionDeltaIdentity(deltaAccountId, deltaMsgId);
    final normalizedAddedAt = addedAt.toUtc();
    await transaction(() async {
      final existing = await getMessageCollectionMembership(
        collectionId: normalizedCollectionId,
        chatId: normalizedChatJid,
        messageReferenceId: normalizedReferenceId,
      );
      final (resolvedDeltaAccountId, resolvedDeltaMsgId) = deltaMsgId == null
          ? _collectionDeltaIdentity(
              existing?.deltaAccountId,
              existing?.deltaMsgId,
            )
          : supplied;
      if (existing != null) {
        final existingAddedAt = existing.addedAt.toUtc();
        if (existingAddedAt.isAfter(normalizedAddedAt)) {
          return;
        }
        final sameTimestamp = existingAddedAt.isAtSameMomentAs(
          normalizedAddedAt,
        );
        final aliasChanged =
            normalizeValue(existing.messageStanzaId) !=
                normalizeValue(messageStanzaId) ||
            normalizeValue(existing.messageOriginId) !=
                normalizeValue(messageOriginId) ||
            normalizeValue(existing.messageMucStanzaId) !=
                normalizeValue(messageMucStanzaId) ||
            existing.deltaAccountId != resolvedDeltaAccountId ||
            existing.deltaMsgId != resolvedDeltaMsgId;
        if (sameTimestamp &&
            ((!existing.active && active) ||
                (existing.active == active && !aliasChanged))) {
          return;
        }
      }
      await into(messageCollectionMemberships).insertOnConflictUpdate(
        MessageCollectionMembershipEntry(
          collectionId: normalizedCollectionId,
          chatId: normalizedChatJid,
          messageReferenceId: normalizedReferenceId,
          messageStanzaId: normalizeValue(messageStanzaId),
          messageOriginId: normalizeValue(messageOriginId),
          messageMucStanzaId: normalizeValue(messageMucStanzaId),
          deltaAccountId: resolvedDeltaAccountId,
          deltaMsgId: resolvedDeltaMsgId,
          addedAt: normalizedAddedAt,
          active: active,
        ),
      );
    });
  }

  @override
  Future<void> normalizeMessageCollectionMembershipAliases({
    required String collectionId,
    required String chatId,
    required String canonicalMessageReferenceId,
    required Iterable<String> aliases,
    required String? messageStanzaId,
    required String? messageOriginId,
    required String? messageMucStanzaId,
    required int? deltaAccountId,
    required int? deltaMsgId,
  }) async {
    final normalizedCollectionId = collectionId.trim();
    final normalizedChatJid = chatId.trim();
    final canonical = canonicalMessageReferenceId.trim();
    if (normalizedCollectionId.isEmpty ||
        normalizedChatJid.isEmpty ||
        canonical.isEmpty) {
      return;
    }
    final supplied = _collectionDeltaIdentity(deltaAccountId, deltaMsgId);
    String? normalizeValue(String? value) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) {
        return null;
      }
      return trimmed;
    }

    String? firstNonEmpty(Iterable<String?> values) {
      for (final value in values) {
        final normalized = normalizeValue(value);
        if (normalized != null) {
          return normalized;
        }
      }
      return null;
    }

    final normalizedAliases = <String>{
      canonical,
      for (final alias in aliases)
        if (alias.trim().isNotEmpty) alias.trim(),
    }.toList(growable: false);
    await transaction(() async {
      final existing =
          await (select(messageCollectionMemberships)
                ..where(
                  (tbl) => tbl.collectionId.equals(normalizedCollectionId),
                )
                ..where((tbl) => tbl.chatId.equals(normalizedChatJid))
                ..where(
                  (tbl) => tbl.messageReferenceId.isIn(normalizedAliases),
                ))
              .get();
      if (existing.isEmpty) {
        return;
      }

      MessageCollectionMembershipEntry latest = existing.first;
      for (final entry in existing.skip(1)) {
        final latestAddedAt = latest.addedAt.toUtc();
        final entryAddedAt = entry.addedAt.toUtc();
        if (entryAddedAt.isAfter(latestAddedAt)) {
          latest = entry;
          continue;
        }
        if (!entryAddedAt.isAtSameMomentAs(latestAddedAt)) {
          continue;
        }
        if (!entry.active && latest.active) {
          latest = entry;
          continue;
        }
        if (entry.messageReferenceId == canonical &&
            latest.messageReferenceId != canonical) {
          latest = entry;
        }
      }

      final resolvedStanzaId = firstNonEmpty([
        messageStanzaId,
        latest.messageStanzaId,
        for (final entry in existing) entry.messageStanzaId,
      ]);
      final resolvedOriginId = firstNonEmpty([
        messageOriginId,
        latest.messageOriginId,
        for (final entry in existing) entry.messageOriginId,
      ]);
      final resolvedMucStanzaId = firstNonEmpty([
        messageMucStanzaId,
        latest.messageMucStanzaId,
        for (final entry in existing) entry.messageMucStanzaId,
      ]);
      final (resolvedDeltaAccountId, resolvedDeltaMsgId) = deltaMsgId == null
          ? _collectionDeltaIdentity(latest.deltaAccountId, latest.deltaMsgId)
          : supplied;

      await (delete(messageCollectionMemberships)
            ..where((tbl) => tbl.collectionId.equals(normalizedCollectionId))
            ..where((tbl) => tbl.chatId.equals(normalizedChatJid))
            ..where((tbl) => tbl.messageReferenceId.isIn(normalizedAliases)))
          .go();
      await into(messageCollectionMemberships).insertOnConflictUpdate(
        MessageCollectionMembershipEntry(
          collectionId: normalizedCollectionId,
          chatId: normalizedChatJid,
          messageReferenceId: canonical,
          messageStanzaId: resolvedStanzaId,
          messageOriginId: resolvedOriginId,
          messageMucStanzaId: resolvedMucStanzaId,
          deltaAccountId: resolvedDeltaAccountId,
          deltaMsgId: resolvedDeltaMsgId,
          addedAt: latest.addedAt.toUtc(),
          active: latest.active,
        ),
      );
    });
  }

  @override
  Stream<List<PinnedMessageEntry>> watchPinnedMessages(String chatId) {
    final query = select(pinnedMessages)
      ..where((tbl) => tbl.chatId.equals(chatId) & tbl.active.equals(true))
      ..orderBy([
        (tbl) =>
            OrderingTerm(expression: tbl.pinnedAt, mode: OrderingMode.desc),
        (tbl) => OrderingTerm(
          expression: tbl.messageStanzaId,
          mode: OrderingMode.desc,
        ),
      ]);
    return query.watch();
  }

  @override
  Future<List<PinnedMessageEntry>> getPinnedMessages(String chatId) {
    final query = select(pinnedMessages)
      ..where((tbl) => tbl.chatId.equals(chatId) & tbl.active.equals(true))
      ..orderBy([
        (tbl) =>
            OrderingTerm(expression: tbl.pinnedAt, mode: OrderingMode.desc),
        (tbl) => OrderingTerm(
          expression: tbl.messageStanzaId,
          mode: OrderingMode.desc,
        ),
      ]);
    return query.get();
  }

  Selectable<QueryRow> _pinnedMessageAggregateRows({
    required String chatId,
    required String selfPinnerJid,
  }) {
    return customSelect(
      '''
SELECT
  p.chat_id,
  p.message_reference_id,
  CASE c.type
    WHEN ${ChatType.groupChat.index} THEN (
      SELECT min(m.stanza_i_d) FROM messages m
      WHERE m.chat_jid = p.chat_id AND m.muc_stanza_id = p.message_reference_id
        AND m.delta_chat_id IS NULL AND m.delta_msg_id IS NULL
      HAVING count(*) = 1
    )
    WHEN ${ChatType.chat.index} THEN (
      SELECT m.stanza_i_d FROM messages m
      WHERE m.chat_jid = p.chat_id AND m.stanza_i_d = p.message_reference_id
        AND m.delta_chat_id IS NULL AND m.delta_msg_id IS NULL
    )
  END AS message_stanza_id,
  max(p.message_origin_id) AS message_origin_id,
  max(p.message_muc_stanza_id) AS message_muc_stanza_id,
  max(p.pinned_at) AS pinned_at,
  count(*) AS pin_count,
  max(CASE WHEN p.pinner_jid = ? AND p.identity_verified = 1 THEN 1 ELSE 0 END) AS pinned_by_self
FROM message_pins p
LEFT JOIN chats c ON c.jid = p.chat_id
WHERE p.chat_id = ? AND p.active = 1
GROUP BY p.chat_id, p.message_reference_id
ORDER BY pinned_at DESC, p.message_reference_id DESC
''',
      variables: [Variable<String>(selfPinnerJid), Variable<String>(chatId)],
      readsFrom: {messagePins, messages, chats},
    );
  }

  PinnedMessageAggregate? _pinnedMessageAggregateFromRow(QueryRow row) {
    return PinnedMessageAggregate(
      chatId: row.read<String>('chat_id'),
      messageReferenceId: row.read<String>('message_reference_id'),
      messageStanzaId: row.read<String?>('message_stanza_id'),
      messageOriginId: row.read<String?>('message_origin_id'),
      messageMucStanzaId: row.read<String?>('message_muc_stanza_id'),
      pinnedAt: row.read<DateTime>('pinned_at').toUtc(),
      pinCount: row.read<int>('pin_count'),
      pinnedBySelf: row.read<int>('pinned_by_self') > 0,
    );
  }

  @override
  Stream<List<PinnedMessageAggregate>> watchPinnedMessageAggregates({
    required String chatId,
    required String selfPinnerJid,
  }) {
    return _pinnedMessageAggregateRows(
          chatId: chatId,
          selfPinnerJid: selfPinnerJid,
        )
        .watch()
        .map(
          (rows) => rows
              .map(_pinnedMessageAggregateFromRow)
              .nonNulls
              .toList(growable: false),
        )
        .distinct(listEquals);
  }

  @override
  Future<List<PinnedMessageAggregate>> getPinnedMessageAggregates({
    required String chatId,
    required String selfPinnerJid,
  }) async {
    final rows = await _pinnedMessageAggregateRows(
      chatId: chatId,
      selfPinnerJid: selfPinnerJid,
    ).get();
    return rows
        .map(_pinnedMessageAggregateFromRow)
        .nonNulls
        .toList(growable: false);
  }

  @override
  Future<PinEntry?> getMessagePin({
    required String chatId,
    required String messageReferenceId,
    required String pinnerJid,
  }) {
    final normalizedReference = messageReferenceId.trim();
    final query = select(messagePins)
      ..where((tbl) => tbl.chatId.equals(chatId))
      ..where((tbl) => tbl.messageReferenceId.equals(normalizedReference))
      ..where((tbl) => tbl.pinnerJid.equals(pinnerJid));
    return query.getSingleOrNull();
  }

  Future<PinEntry?> _getPinnedMessageClearAllMarker({
    required String chatId,
    required String messageReferenceId,
  }) {
    return getMessagePin(
      chatId: chatId,
      messageReferenceId: messageReferenceId,
      pinnerJid: _pinnedMessageClearAllMarkerPinnerJid,
    );
  }

  @override
  Future<DateTime?> getPinnedMessageClearAllTimestamp({
    required String chatId,
    required String messageReferenceId,
  }) async {
    final marker = await _getPinnedMessageClearAllMarker(
      chatId: chatId,
      messageReferenceId: messageReferenceId,
    );
    return marker?.pinnedAt.toUtc();
  }

  @override
  Future<PinnedMessageEntry?> getPinnedMessage({
    required String chatId,
    required String messageStanzaId,
  }) {
    final query = select(pinnedMessages)
      ..where((tbl) => tbl.chatId.equals(chatId))
      ..where((tbl) => tbl.messageStanzaId.equals(messageStanzaId));
    return query.getSingleOrNull();
  }

  @override
  Future<void> upsertPinnedMessage(PinnedMessageEntry entry) async {
    await into(pinnedMessages).insertOnConflictUpdate(
      PinnedMessageEntry(
        messageStanzaId: entry.messageStanzaId,
        chatId: entry.chatId,
        pinnedAt: entry.pinnedAt.toUtc(),
        active: true,
      ),
    );
  }

  @override
  Future<void> applyPinnedMessageMutation({
    required String chatId,
    required String messageStanzaId,
    required DateTime pinnedAt,
    required bool active,
  }) async {
    await transaction(() async {
      final normalizedPinnedAt = pinnedAt.toUtc();
      final existing = await getPinnedMessage(
        chatId: chatId,
        messageStanzaId: messageStanzaId,
      );
      if (existing != null) {
        final existingPinnedAt = existing.pinnedAt.toUtc();
        if (existingPinnedAt.isAfter(normalizedPinnedAt)) {
          return;
        }
        final sameTimestamp = existingPinnedAt.isAtSameMomentAs(
          normalizedPinnedAt,
        );
        if (sameTimestamp && (!existing.active || existing.active == active)) {
          return;
        }
      }
      await into(pinnedMessages).insertOnConflictUpdate(
        PinnedMessageEntry(
          messageStanzaId: messageStanzaId,
          chatId: chatId,
          pinnedAt: normalizedPinnedAt,
          active: active,
        ),
      );
    });
  }

  Future<void> _refreshPinnedMessageAggregate({
    required String chatId,
    required String messageReferenceId,
    required DateTime fallbackTimestamp,
    required bool writeTombstone,
  }) async {
    final normalizedReference = messageReferenceId.trim();
    final normalizedFallbackTimestamp = fallbackTimestamp.toUtc();
    final activePins =
        await (select(messagePins)
              ..where((tbl) => tbl.chatId.equals(chatId))
              ..where(
                (tbl) => tbl.messageReferenceId.equals(normalizedReference),
              )
              ..where((tbl) => tbl.active.equals(true))
              ..orderBy([
                (tbl) => OrderingTerm(
                  expression: tbl.pinnedAt,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    if (activePins.isEmpty) {
      final existingAggregate = await getPinnedMessage(
        chatId: chatId,
        messageStanzaId: normalizedReference,
      );
      if (!writeTombstone) {
        await deletePinnedMessage(
          chatId: chatId,
          messageStanzaId: normalizedReference,
        );
        return;
      }
      if (existingAggregate != null &&
          !existingAggregate.active &&
          existingAggregate.pinnedAt.toUtc().isAfter(
            normalizedFallbackTimestamp,
          )) {
        return;
      }
      await into(pinnedMessages).insertOnConflictUpdate(
        PinnedMessageEntry(
          messageStanzaId: normalizedReference,
          chatId: chatId,
          pinnedAt: normalizedFallbackTimestamp,
          active: false,
        ),
      );
      return;
    }
    final activePinnedAt = activePins.first.pinnedAt.toUtc();
    final clearAllMarker = await _getPinnedMessageClearAllMarker(
      chatId: chatId,
      messageReferenceId: normalizedReference,
    );
    if (clearAllMarker != null &&
        !clearAllMarker.pinnedAt.toUtc().isBefore(activePinnedAt)) {
      return;
    }
    await into(pinnedMessages).insertOnConflictUpdate(
      PinnedMessageEntry(
        messageStanzaId: normalizedReference,
        chatId: chatId,
        pinnedAt: activePinnedAt,
        active: true,
      ),
    );
  }

  @override
  Future<void> applyMessagePinMutation({
    required String chatId,
    required String messageReferenceId,
    String? messageStanzaId,
    String? messageOriginId,
    String? messageMucStanzaId,
    required String pinnerJid,
    required DateTime pinnedAt,
    required bool active,
    required bool identityVerified,
  }) async {
    final normalizedReference = messageReferenceId.trim();
    await transaction(() async {
      final normalizedPinnedAt = pinnedAt.toUtc();
      final clearAllMarker = await _getPinnedMessageClearAllMarker(
        chatId: chatId,
        messageReferenceId: normalizedReference,
      );
      if (clearAllMarker != null &&
          !clearAllMarker.pinnedAt.toUtc().isBefore(normalizedPinnedAt)) {
        return;
      }
      final existing = await getMessagePin(
        chatId: chatId,
        messageReferenceId: normalizedReference,
        pinnerJid: pinnerJid,
      );
      if (existing != null) {
        final existingPinnedAt = existing.pinnedAt.toUtc();
        if (existingPinnedAt.isAfter(normalizedPinnedAt)) {
          return;
        }
        final sameTimestamp = existingPinnedAt.isAtSameMomentAs(
          normalizedPinnedAt,
        );
        if (sameTimestamp && (!existing.active || existing.active == active)) {
          return;
        }
      }
      await into(messagePins).insertOnConflictUpdate(
        PinEntry(
          chatId: chatId,
          messageReferenceId: normalizedReference,
          messageStanzaId: messageStanzaId,
          messageOriginId: messageOriginId,
          messageMucStanzaId: messageMucStanzaId,
          pinnerJid: pinnerJid,
          pinnedAt: normalizedPinnedAt,
          active: active,
          identityVerified: identityVerified,
        ),
      );
      await _refreshPinnedMessageAggregate(
        chatId: chatId,
        messageReferenceId: normalizedReference,
        fallbackTimestamp: normalizedPinnedAt,
        writeTombstone: false,
      );
    });
  }

  @override
  Future<void> clearMessagePins({
    required String chatId,
    required String messageReferenceId,
    required DateTime pinnedAt,
  }) async {
    final normalizedReference = messageReferenceId.trim();
    await transaction(() async {
      final normalizedPinnedAt = pinnedAt.toUtc();
      final existingMarker = await _getPinnedMessageClearAllMarker(
        chatId: chatId,
        messageReferenceId: normalizedReference,
      );
      if (existingMarker == null ||
          existingMarker.pinnedAt.toUtc().isBefore(normalizedPinnedAt)) {
        await into(messagePins).insertOnConflictUpdate(
          PinEntry(
            chatId: chatId,
            messageReferenceId: normalizedReference,
            messageStanzaId: null,
            messageOriginId: null,
            messageMucStanzaId: null,
            pinnerJid: _pinnedMessageClearAllMarkerPinnerJid,
            pinnedAt: normalizedPinnedAt,
            active: false,
            identityVerified: true,
          ),
        );
      }
      final activePins =
          await (select(messagePins)
                ..where((tbl) => tbl.chatId.equals(chatId))
                ..where(
                  (tbl) => tbl.messageReferenceId.equals(normalizedReference),
                )
                ..where((tbl) => tbl.active.equals(true)))
              .get();
      for (final pin in activePins) {
        if (pin.pinnedAt.toUtc().isAfter(normalizedPinnedAt)) {
          continue;
        }
        await into(messagePins).insertOnConflictUpdate(
          pin.copyWith(pinnedAt: normalizedPinnedAt, active: false),
        );
      }
      await _refreshPinnedMessageAggregate(
        chatId: chatId,
        messageReferenceId: normalizedReference,
        fallbackTimestamp: normalizedPinnedAt,
        writeTombstone: true,
      );
    });
  }

  @override
  Future<void> copyLegacyPinnedMessagesToPinRows({
    required String pinnerJid,
  }) async {
    final normalizedPinner = pinnerJid.trim();
    if (normalizedPinner.isEmpty) {
      return;
    }
    await transaction(() async {
      final legacyRows =
          await (select(pinnedMessages)..where(
                (row) =>
                    row.active.equals(true) &
                    notExistsQuery(
                      select(messagePins)..where(
                        (pin) =>
                            pin.chatId.equalsExp(row.chatId) &
                            pin.messageReferenceId.equalsExp(
                              row.messageStanzaId,
                            ),
                      ),
                    ),
              ))
              .get();
      for (final legacy in legacyRows) {
        final messageId = legacy.messageStanzaId.trim();
        if (messageId.isEmpty) {
          continue;
        }
        final chat = await getChat(legacy.chatId);
        if (chat?.defaultTransport.isEmail == true) {
          continue;
        }
        final message = await getMessageByProtocolReferenceId(
          messageId,
          chatId: legacy.chatId,
        );
        if (message?.isEmailBacked == true) {
          continue;
        }
        String referenceId = messageId;
        String? messageStanzaId;
        String? messageOriginId;
        String? messageMucStanzaId;
        if (message != null) {
          final isGroupPin = message.trimmedMucStanzaId != null;
          final pinId = message.pinId(isGroupChat: isGroupPin);
          if (pinId != null) {
            referenceId = pinId;
          }
          messageStanzaId = message.trimmedStanzaId;
          messageOriginId = message.trimmedOriginId;
          messageMucStanzaId = message.trimmedMucStanzaId;
        }
        final existingPinRows =
            await (select(messagePins)
                  ..where((tbl) => tbl.chatId.equals(legacy.chatId))
                  ..where((tbl) => tbl.messageReferenceId.equals(referenceId)))
                .get();
        if (existingPinRows.isNotEmpty) {
          continue;
        }
        await into(messagePins).insert(
          PinEntry(
            chatId: legacy.chatId,
            messageReferenceId: referenceId,
            messageStanzaId: messageStanzaId,
            messageOriginId: messageOriginId,
            messageMucStanzaId: messageMucStanzaId,
            pinnerJid: normalizedPinner,
            pinnedAt: legacy.pinnedAt.toUtc(),
            active: true,
            identityVerified: true,
          ),
        );
      }
    });
  }

  @override
  Future<void> normalizePinnedMessageAliases({
    required String chatId,
    required String canonicalMessageStanzaId,
    required Iterable<String> aliases,
  }) async {
    final canonical = canonicalMessageStanzaId.trim();
    if (canonical.isEmpty) {
      return;
    }
    final normalizedAliases = <String>{
      canonical,
      for (final alias in aliases)
        if (alias.trim().isNotEmpty) alias.trim(),
    }.toList(growable: false);
    if (normalizedAliases.length < 2) {
      return;
    }
    await transaction(() async {
      final existing =
          await (select(pinnedMessages)
                ..where((tbl) => tbl.chatId.equals(chatId))
                ..where((tbl) => tbl.messageStanzaId.isIn(normalizedAliases)))
              .get();
      if (existing.isNotEmpty) {
        PinnedMessageEntry latest = existing.first;
        for (final entry in existing.skip(1)) {
          final latestPinnedAt = latest.pinnedAt.toUtc();
          final entryPinnedAt = entry.pinnedAt.toUtc();
          if (entryPinnedAt.isAfter(latestPinnedAt)) {
            latest = entry;
            continue;
          }
          if (!entryPinnedAt.isAtSameMomentAs(latestPinnedAt)) {
            continue;
          }
          if (!entry.active && latest.active) {
            latest = entry;
            continue;
          }
          if (entry.messageStanzaId == canonical &&
              latest.messageStanzaId != canonical) {
            latest = entry;
          }
        }

        final requiresRewrite =
            latest.messageStanzaId != canonical ||
            existing.any((entry) => entry.messageStanzaId != canonical);
        if (requiresRewrite) {
          await (delete(pinnedMessages)
                ..where((tbl) => tbl.chatId.equals(chatId))
                ..where((tbl) => tbl.messageStanzaId.isIn(normalizedAliases)))
              .go();
          await into(pinnedMessages).insertOnConflictUpdate(
            PinnedMessageEntry(
              messageStanzaId: canonical,
              chatId: chatId,
              pinnedAt: latest.pinnedAt.toUtc(),
              active: latest.active,
            ),
          );
        }
      }

      final message = await getMessageByProtocolReferenceId(
        canonical,
        chatId: chatId,
      );
      final canonicalReference = message == null
          ? canonical
          : message.pinId(isGroupChat: message.trimmedMucStanzaId != null);
      if (canonicalReference == null || canonicalReference.trim().isEmpty) {
        return;
      }
      final existingPins =
          await (select(messagePins)
                ..where((tbl) => tbl.chatId.equals(chatId))
                ..where(
                  (tbl) => tbl.messageReferenceId.isIn(normalizedAliases),
                ))
              .get();
      if (existingPins.isEmpty) {
        return;
      }
      final latestPinsByPinner = <String, PinEntry>{};
      for (final pin in existingPins) {
        final current = latestPinsByPinner[pin.pinnerJid];
        if (current == null) {
          latestPinsByPinner[pin.pinnerJid] = pin;
          continue;
        }
        final pinTimestamp = pin.pinnedAt.toUtc();
        final currentTimestamp = current.pinnedAt.toUtc();
        if (pinTimestamp.isAfter(currentTimestamp)) {
          latestPinsByPinner[pin.pinnerJid] = pin;
          continue;
        }
        if (!pinTimestamp.isAtSameMomentAs(currentTimestamp)) {
          continue;
        }
        if (current.active && !pin.active) {
          latestPinsByPinner[pin.pinnerJid] = pin;
          continue;
        }
        if (pin.active == current.active &&
            pin.messageReferenceId == canonical &&
            current.messageReferenceId != canonical) {
          latestPinsByPinner[pin.pinnerJid] = pin;
        }
      }
      await (delete(messagePins)
            ..where((tbl) => tbl.chatId.equals(chatId))
            ..where((tbl) => tbl.messageReferenceId.isIn(normalizedAliases)))
          .go();
      for (final pin in latestPinsByPinner.values) {
        await into(messagePins).insertOnConflictUpdate(
          PinEntry(
            chatId: pin.chatId,
            messageReferenceId: canonicalReference,
            messageStanzaId: message?.trimmedStanzaId,
            messageOriginId: message?.trimmedOriginId,
            messageMucStanzaId: message?.trimmedMucStanzaId,
            pinnerJid: pin.pinnerJid,
            pinnedAt: pin.pinnedAt.toUtc(),
            active: pin.active,
            identityVerified: pin.identityVerified,
          ),
        );
      }
      await _refreshPinnedMessageAggregate(
        chatId: chatId,
        messageReferenceId: canonicalReference,
        fallbackTimestamp: latestPinsByPinner.values
            .map((pin) => pin.pinnedAt.toUtc())
            .reduce((a, b) => a.isAfter(b) ? a : b),
        writeTombstone: latestPinsByPinner.values.every((pin) => !pin.active),
      );
    });
  }

  @override
  Future<void> deletePinnedMessage({
    required String chatId,
    required String messageStanzaId,
  }) async {
    await (delete(pinnedMessages)
          ..where((tbl) => tbl.chatId.equals(chatId))
          ..where((tbl) => tbl.messageStanzaId.equals(messageStanzaId)))
        .go();
  }

  @override
  Future<List<Chat>> getChats({required int start, required int end}) {
    return chatsAccessor.selectRange(start: start, end: end);
  }

  @override
  Stream<List<Chat>> watchHomeChats({
    int? archiveLimit,
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) {
    return chatsAccessor.watchHome(
      archiveLimit: archiveLimit,
      recentLimit: recentLimit,
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
    );
  }

  @override
  Future<List<Chat>> getHomeChats({
    required int recentLimit,
    UnknownSenderPolicy unknownSenderPolicy = UnknownSenderPolicy.requests,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    Map<({String accountJid, String peerJid}), ChatRequestPlacement>
        requestPlacements =
        const {},
  }) {
    return chatsAccessor.selectHome(
      recentLimit: recentLimit,
      unknownSenderPolicy: unknownSenderPolicy,
      ownedSenderAddresses: ownedSenderAddresses,
      requestPlacements: requestPlacements,
    );
  }

  @override
  Stream<List<Chat>> watchMessageRequests({
    int? limit,
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) => chatsAccessor.watchMessageRequests(
    limit: limit,
    unknownSenderPolicy: unknownSenderPolicy,
    ownedSenderAddresses: ownedSenderAddresses,
    requestPlacements: requestPlacements,
  );

  @override
  Stream<Map<String, ChatMessagePreview>> watchRequestPreviews(
    Stream<Set<String>> chatIds,
  ) => chatsAccessor.watchRequestPreviews(chatIds);

  @override
  Stream<ChatUnreadCounts> watchChatUnreadCounts({
    required UnknownSenderPolicy unknownSenderPolicy,
    Map<MessageTransport, Set<String>> ownedSenderAddresses = const {},
    required Map<({String accountJid, String peerJid}), ChatRequestPlacement>
    requestPlacements,
  }) => chatsAccessor.watchUnreadCounts(
    unknownSenderPolicy: unknownSenderPolicy,
    ownedSenderAddresses: ownedSenderAddresses,
    requestPlacements: requestPlacements,
  );

  @override
  Stream<List<Chat>> watchAllChats({bool includePreviews = true}) {
    return chatsAccessor.watchAll(includePreviews: includePreviews);
  }

  Selectable<String> _chatAccountJidsQuery() => customSelect(
    """
    SELECT account_jid FROM chats
    WHERE account_jid IS NOT NULL AND account_jid <> '' AND provisional = 0
    UNION SELECT account_jid FROM linked_xmpp_accounts WHERE principal_jid = ?
    UNION SELECT ?
    ORDER BY account_jid
    """,
    variables: [Variable(principalAccountJid), Variable(principalAccountJid)],
    readsFrom: {chats, linkedXmppAccounts},
  ).map((row) => row.read<String>('account_jid'));

  @override
  Stream<List<String>> watchChatAccountJids() =>
      _chatAccountJidsQuery().watch();

  @override
  Future<List<String>> getChatAccountJids() => _chatAccountJidsQuery().get();

  @override
  Stream<List<String>> watchConversationChatIds() {
    final query = selectOnly(chats)
      ..addColumns([chats.chatId])
      ..where(
        chats.type.isIn([ChatType.chat.index, ChatType.groupChat.index]) &
            chats.provisional.equals(false) &
            chats.accountJid.isNotNull() &
            chats.peerJid.isNotNull(),
      )
      ..orderBy([OrderingTerm.asc(chats.chatId)]);
    return query
        .map((row) => row.read(chats.chatId)!)
        .watch()
        .distinct(listEquals);
  }

  @override
  Stream<List<SpamListEntry>> watchSpamEntries() =>
      watchSpamPage().map((page) => page.entries);

  @override
  Stream<SpamPage> watchSpamPage({int? limit, bool newestFirst = true}) =>
      chatsAccessor.watchSpamPage(limit: limit, newestFirst: newestFirst);

  @override
  Future<List<Chat>> getAllChats() {
    return chatsAccessor.selectAll();
  }

  @override
  Stream<List<Chat>> watchBlocklistCandidateChats() {
    return (select(chats)
          ..where(
            (table) =>
                table.type.equals(ChatType.note.index).not() &
                table.provisional.equals(false),
          )
          ..orderBy([
            (table) => OrderingTerm(
              expression: table.lastChangeTimestamp,
              mode: OrderingMode.desc,
            ),
            (table) =>
                OrderingTerm(expression: table.chatId, mode: OrderingMode.asc),
          ]))
        .watch();
  }

  @override
  Future<List<Chat>> getChatsByIds(Iterable<String> chatIds) {
    return chatsAccessor.selectForJids(chatIds.toList(growable: false));
  }

  @override
  Future<List<Chat>> getDeltaChats({int? accountId}) {
    if (accountId == null) {
      return _mergeDeltaChats();
    }
    return _mergeDeltaChatsForAccount(accountId);
  }

  Future<List<Chat>> _mergeDeltaChats() async {
    final resolvedChatIds = <String>{};
    final legacy = await (select(
      chats,
    )..where((tbl) => tbl.deltaChatId.isNotNull())).get();
    for (final chat in legacy) {
      resolvedChatIds.add(chat.chatId);
    }
    final mapped = await (select(chats).join([
      innerJoin(
        emailChatAccounts,
        emailChatAccounts.chatId.equalsExp(chats.chatId),
      ),
    ])).get();
    for (final row in mapped) {
      resolvedChatIds.add(row.readTable(chats).chatId);
    }
    return chatsAccessor.selectForJids(resolvedChatIds.toList(growable: false));
  }

  Future<List<Chat>> _mergeDeltaChatsForAccount(int accountId) async {
    final resolvedChatIds = <String>{};
    if (accountId == DeltaAccountDefaults.legacyId) {
      final legacy = await (select(
        chats,
      )..where((tbl) => tbl.deltaChatId.isNotNull())).get();
      for (final chat in legacy) {
        resolvedChatIds.add(chat.chatId);
      }
    }
    final mapped = await (select(chats).join([
      innerJoin(
        emailChatAccounts,
        emailChatAccounts.chatId.equalsExp(chats.chatId),
      ),
    ])..where(emailChatAccounts.deltaAccountId.equals(accountId))).get();
    for (final row in mapped) {
      resolvedChatIds.add(row.readTable(chats).chatId);
    }
    return chatsAccessor.selectForJids(resolvedChatIds.toList(growable: false));
  }

  Selectable<String> _recipientAddressSuggestionsQuery({int? limit}) {
    final roomPeers = selectOnly(chats)
      ..addColumns([chats.peerJid.lower()])
      ..where(
        chats.type.equalsValue(ChatType.groupChat) &
            chats.transport.equalsValue(MessageTransport.xmpp) &
            chats.peerJid.isNotNull(),
      );
    final rosterRooms = selectOnly(roster)
      ..addColumns([roster.addressKey])
      ..where(roster.isRoom.equals(true));
    final linkedRooms = selectOnly(linkedXmppRosterEntries)
      ..addColumns([const Constant(1)])
      ..where(
        linkedXmppRosterEntries.principalJid.equals(principalAccountJid) &
            linkedXmppRosterEntries.isRoom.equals(true) &
            _linkedRosterPeerMatches(recipientAddresses.address),
      );
    final query = select(recipientAddresses)
      ..where(
        (row) =>
            row.address.lower().isNotInQuery(roomPeers) &
            row.address.lower().isNotInQuery(rosterRooms) &
            notExistsQuery(linkedRooms),
      )
      ..orderBy([
        (tbl) =>
            OrderingTerm(expression: tbl.lastSeen, mode: OrderingMode.desc),
      ]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.map((row) => row.address);
  }

  @override
  Stream<List<String>> watchRecipientAddressSuggestions({int? limit}) =>
      _recipientAddressSuggestionsQuery(limit: limit).watch();

  @override
  Future<List<String>> getRecipientAddressSuggestions({int? limit}) =>
      _recipientAddressSuggestionsQuery(limit: limit).get();

  @override
  Future<Chat?> getChat(String chatId) => chatsAccessor.selectOne(chatId);

  @override
  Future<Chat?> getStoredChat(String chatId) => (select(
    chats,
  )..where((row) => row.chatId.equals(chatId))).getSingleOrNull();

  @override
  Future<Chat?> getDirectChat({
    required String accountJid,
    required String peerJid,
  }) => getAccountChat(
    accountJid: accountJid,
    peerJid: peerJid,
    type: ChatType.chat,
  );

  @override
  Future<Chat?> getAccountChat({
    required String accountJid,
    required String peerJid,
    ChatType? type,
  }) {
    final account = normalizedAddressValue(accountJid);
    final peer = normalizedAddressValue(peerJid);
    if (account == null || peer == null) {
      throw const FormatException('Invalid account or peer address.');
    }
    return chatsAccessor.selectAccountChat(
      accountJid: account,
      peerJid: peer,
      type: type,
    );
  }

  @override
  Future<Chat?> getOpenChat() => chatsAccessor.selectOpen();

  @override
  Future<Chat?> getChatByDeltaChatId(
    int deltaChatId, {
    required int accountId,
  }) async {
    final query =
        select(chats).join([
          innerJoin(
            emailChatAccounts,
            emailChatAccounts.chatId.equalsExp(chats.chatId),
          ),
        ])..where(
          emailChatAccounts.deltaChatId.equals(deltaChatId) &
              emailChatAccounts.deltaAccountId.equals(accountId),
        );
    final row = await query.getSingleOrNull();
    return row == null ? null : _sessionChat(row.readTable(chats));
  }

  @override
  Stream<Chat?> watchChatByDeltaChatId(
    int deltaChatId, {
    required int accountId,
  }) {
    final query =
        select(chats).join([
          innerJoin(
            emailChatAccounts,
            emailChatAccounts.chatId.equalsExp(chats.chatId),
          ),
        ])..where(
          emailChatAccounts.deltaChatId.equals(deltaChatId) &
              emailChatAccounts.deltaAccountId.equals(accountId),
        );
    return query.watchSingleOrNull().map(
      (row) => row == null ? null : _sessionChat(row.readTable(chats)),
    );
  }

  @override
  Future<void> upsertEmailChatAccount({
    required String chatId,
    required int deltaAccountId,
    required int deltaChatId,
  }) async {
    await transaction(() async {
      await (delete(emailChatAccounts)..where(
            (tbl) =>
                tbl.deltaAccountId.equals(deltaAccountId) &
                tbl.deltaChatId.equals(deltaChatId) &
                tbl.chatId.isNotValue(chatId),
          ))
          .go();
      await into(emailChatAccounts).insertOnConflictUpdate(
        EmailChatAccountsCompanion.insert(
          chatId: chatId,
          deltaAccountId: Value(deltaAccountId),
          deltaChatId: deltaChatId,
        ),
      );
    });
  }

  @override
  Future<List<EmailChatAccountData>> getEmailChatAccountsForAccount(
    int deltaAccountId,
  ) {
    return (select(emailChatAccounts)
          ..where((tbl) => tbl.deltaAccountId.equals(deltaAccountId))
          ..orderBy([
            (tbl) => OrderingTerm.asc(tbl.chatId),
            (tbl) => OrderingTerm.desc(tbl.deltaChatId),
          ]))
        .get();
  }

  @override
  Future<List<int>> getDeltaChatIdsForAccount({
    required String chatId,
    required int deltaAccountId,
  }) async {
    final rows =
        await (select(emailChatAccounts)
              ..where(
                (tbl) =>
                    tbl.chatId.equals(chatId) &
                    tbl.deltaAccountId.equals(deltaAccountId),
              )
              ..orderBy([(tbl) => OrderingTerm.desc(tbl.deltaChatId)]))
            .get();
    return rows.map((row) => row.deltaChatId).toList(growable: false);
  }

  @override
  Future<List<int>> getMessageDeltaChatIdsForAccount({
    required String chatId,
    required int deltaAccountId,
  }) async {
    final normalizedJid = chatId.trim();
    if (normalizedJid.isEmpty || deltaAccountId <= 0) {
      return const <int>[];
    }
    final rows =
        await (selectOnly(messages)
              ..addColumns([messages.deltaChatId])
              ..where(
                messages.chatId.equals(normalizedJid) &
                    messages.deltaAccountId.equals(deltaAccountId) &
                    messages.deltaChatId.isNotNull(),
              )
              ..orderBy([OrderingTerm.desc(messages.deltaChatId)]))
            .get();
    return {
      for (final row in rows)
        if (row.read(messages.deltaChatId) case final int chatId) chatId,
    }.toList(growable: false);
  }

  @override
  Future<int?> getDeltaChatIdForAccount({
    required String chatId,
    required int deltaAccountId,
  }) async {
    final deltaChatIds = await getDeltaChatIdsForAccount(
      chatId: chatId,
      deltaAccountId: deltaAccountId,
    );
    return deltaChatIds.firstOrNull;
  }

  @override
  Future<void> deleteEmailChatAccount({
    required String chatId,
    required int deltaAccountId,
    required int deltaChatId,
  }) async {
    await (delete(emailChatAccounts)..where(
          (tbl) =>
              tbl.chatId.equals(chatId) &
              tbl.deltaAccountId.equals(deltaAccountId) &
              tbl.deltaChatId.equals(deltaChatId),
        ))
        .go();
  }

  @override
  Future<void> deleteEmailChatAccountsForDeltaChat({
    required int deltaAccountId,
    required int deltaChatId,
  }) async {
    await (delete(emailChatAccounts)..where(
          (tbl) =>
              tbl.deltaAccountId.equals(deltaAccountId) &
              tbl.deltaChatId.equals(deltaChatId),
        ))
        .go();
  }

  @override
  Future<void> deleteEmailChatAccountsForAccount(int deltaAccountId) async {
    await (delete(
      emailChatAccounts,
    )..where((tbl) => tbl.deltaAccountId.equals(deltaAccountId))).go();
    await (delete(
      emailTrustedContactKeys,
    )..where((tbl) => tbl.deltaAccountId.equals(deltaAccountId))).go();
  }

  @override
  Future<int> countEmailChatAccounts(String chatId) async {
    final countExpression = emailChatAccounts.chatId.count();
    final query = selectOnly(emailChatAccounts)
      ..addColumns([countExpression])
      ..where(emailChatAccounts.chatId.equals(chatId));
    final row = await query.getSingle();
    return row.read(countExpression) ?? 0;
  }

  @override
  Future<EmailTrustedContactKeyData?> getEmailTrustedContactKey({
    required int deltaAccountId,
    required String address,
  }) async {
    final normalizedAddress = _normalizeEmail(address);
    if (normalizedAddress.isEmpty) {
      return null;
    }
    return (select(emailTrustedContactKeys)..where(
          (tbl) =>
              tbl.deltaAccountId.equals(deltaAccountId) &
              tbl.address.equals(normalizedAddress),
        ))
        .getSingleOrNull();
  }

  @override
  Future<void> upsertEmailTrustedContactKey(
    EmailTrustedContactKeyData key,
  ) async {
    await into(emailTrustedContactKeys).insertOnConflictUpdate(key);
  }

  @override
  Future<void> deleteEmailTrustedContactKey({
    required int deltaAccountId,
    required String address,
  }) async {
    final normalizedAddress = _normalizeEmail(address);
    if (normalizedAddress.isEmpty) {
      return;
    }
    await (delete(emailTrustedContactKeys)..where(
          (tbl) =>
              tbl.deltaAccountId.equals(deltaAccountId) &
              tbl.address.equals(normalizedAddress),
        ))
        .go();
  }

  @override
  Future<void> configurePrincipalSelfChatTransport({
    required String accountJid,
    required MessageTransport transport,
  }) async {
    if (_requiredBareAccountJid(accountJid) != principalAccountJid) {
      throw const ChatIdentityConflict();
    }
    await transaction(() async {
      if (transport.isXmpp) {
        await _markDirectChatsXmppCapable([
          principalAccountJid,
        ], accountJid: principalAccountJid);
      }
      if (_principalSelfChatTransport != transport) {
        _principalSelfChatTransport = transport;
        markTablesUpdated({chats});
      }
    });
  }

  MessageTransport _storedDirectTransport(
    String? accountJid,
    String? peerJid,
    MessageTransport transport,
  ) {
    if (_principalSelfChatTransport == MessageTransport.xmpp &&
        accountJid == principalAccountJid &&
        peerJid == principalAccountJid) {
      return MessageTransport.xmpp;
    }
    return transport;
  }

  @override
  Future<void> createChat(Chat chat) async {
    const summaryFilter = MessageTimelineFilter.allWithContact;
    final lastMessage = await getLastMessageForChat(
      chat.chatId,
      filter: summaryFilter,
    );
    final desiredArchived = chat.archived;
    final prepared = _canonicalChatIdentity(chat).copyWith(
      archived: false,
      archiveSourceChatId: null,
      lastChangeTimestamp: lastMessage?.timestamp ?? chat.lastChangeTimestamp,
      avatarPath: await _storedFileValue(chat.avatarPath),
      contactAvatarPath: await _storedFileValue(chat.contactAvatarPath),
    );
    await transaction(() async {
      final transport = prepared.isSelfChat
          ? _storedDirectTransport(
              prepared.accountJid,
              prepared.peerJid,
              prepared.transport,
            )
          : prepared.transport;
      final resolvedChat = prepared.copyWith(
        transport: transport,
        encryptionProtocol:
            prepared.type == ChatType.chat &&
                transport.isXmpp &&
                !prepared.isAxichatWelcomeThread &&
                prepared.encryptionProtocol.isNone
            ? EncryptionProtocol.defaultDirectXmpp
            : prepared.encryptionProtocol,
      );
      final inserted = await into(
        chats,
      ).insertReturningOrNull(resolvedChat, mode: InsertMode.insertOrIgnore);
      if (inserted == null) {
        return;
      }
      if (inserted.isXmppRoom) await _markRosterRoom(inserted);
      await _transitionChatArchive(chat: inserted, archived: desiredArchived);
    });
  }

  @override
  Future<Chat> ensureDirectChat({
    required String accountJid,
    required String peerJid,
    required MessageTransport transport,
    DateTime? lastChangeTimestamp,
    bool provisional = false,
    bool includeListDetails = true,
  }) async {
    final normalizedAccountJid = _requiredDirectChatAddress(
      accountJid,
      transport,
    );
    final normalizedPeerJid = _requiredDirectChatAddress(peerJid, transport);
    return transaction(() async {
      if (transport.isXmpp) {
        await _markDirectChatsXmppCapable([
          normalizedPeerJid,
        ], accountJid: normalizedAccountJid);
      }
      final existing = await chatsAccessor.selectAccountChat(
        includeListDetails: includeListDetails,
        accountJid: normalizedAccountJid,
        peerJid: normalizedPeerJid,
      );
      if (existing != null) {
        if (existing.type != ChatType.chat || existing.isDetachedArchive) {
          throw const ChatIdentityConflict();
        }
        if (transport.isEmail && !existing.isEmailBacked) {
          final updated = existing.copyWith(
            emailAddress: normalizedPeerJid,
            emailFromAddress: normalizedAccountJid,
          );
          await (update(
            chats,
          )..where((tbl) => tbl.chatId.equals(existing.chatId))).write(
            ChatsCompanion(
              emailAddress: Value(normalizedPeerJid),
              emailFromAddress: Value(normalizedAccountJid),
            ),
          );
          return _sessionChat(updated);
        }
        return _sessionChat(existing);
      }
      final adopted = await _adoptLegacyPrincipalDirectChat(
        accountJid: normalizedAccountJid,
        peerJid: normalizedPeerJid,
        transport: transport,
        includeListDetails: includeListDetails,
      );
      if (adopted != null) {
        return _sessionChat(adopted);
      }

      final chat = Chat(
        chatId:
            sameNormalizedAddressValue(
              normalizedAccountJid,
              principalAccountJid,
            )
            ? normalizedPeerJid
            : const Uuid().v4(),
        title: normalizedAccountJid == normalizedPeerJid
            ? ChatLabelExtension.defaultSelfTitle
            : transport.isEmail
            ? addressAutocompleteParts(normalizedPeerJid)!.localPart
            : addressDisplayLabel(normalizedPeerJid) ??
                  mox.JID.fromString(normalizedPeerJid).local,
        type: ChatType.chat,
        lastChangeTimestamp: lastChangeTimestamp ?? DateTime.timestamp(),
        provisional: provisional,
        transport: transport,
        contactJid: normalizedPeerJid,
        accountJid: normalizedAccountJid,
        peerJid: normalizedPeerJid,
        emailAddress: transport.isEmail ? normalizedPeerJid : null,
        emailFromAddress: transport.isEmail ? normalizedAccountJid : null,
      );
      if (await getStoredChat(chat.chatId) != null) {
        throw const ChatIdentityConflict();
      }
      await createChat(chat);
      final persisted = await chatsAccessor.selectAccountChat(
        type: ChatType.chat,
        includeListDetails: includeListDetails,
        accountJid: normalizedAccountJid,
        peerJid: normalizedPeerJid,
      );
      if (persisted == null) {
        throw StateError(
          'Failed to persist the canonical direct chat identity.',
        );
      }
      return _sessionChat(persisted);
    });
  }

  Future<Chat?> _adoptLegacyPrincipalDirectChat({
    required String accountJid,
    required String peerJid,
    required MessageTransport transport,
    required bool includeListDetails,
  }) async {
    if (!sameNormalizedAddressValue(accountJid, principalAccountJid)) {
      return null;
    }
    final candidate = await getStoredChat(peerJid);
    if (candidate == null || candidate.isDetachedArchive) {
      return null;
    }
    final identity = _legacyEmailIdentity(candidate);
    if (identity == null ||
        identity.accountJid != accountJid ||
        identity.peerJid != peerJid) {
      return null;
    }
    await (update(
      chats,
    )..where((row) => row.chatId.equals(candidate.chatId))).write(
      ChatsCompanion(accountJid: Value(accountJid), peerJid: Value(peerJid)),
    );
    if (_storedDirectTransport(accountJid, peerJid, transport).isXmpp) {
      await _markDirectChatsXmppCapable([peerJid], accountJid: accountJid);
    }
    return chatsAccessor.selectAccountChat(
      accountJid: accountJid,
      peerJid: peerJid,
      type: ChatType.chat,
      includeListDetails: includeListDetails,
    );
  }

  @override
  Future<Chat> ensureXmppChat({
    required String accountJid,
    required String peerJid,
    DateTime? lastChangeTimestamp,
    bool provisional = false,
  }) => ensureDirectChat(
    accountJid: accountJid,
    peerJid: peerJid,
    transport: MessageTransport.xmpp,
    lastChangeTimestamp: lastChangeTimestamp,
    provisional: provisional,
  );

  Chat _canonicalChatIdentity(Chat chat) {
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid == null && peerJid == null) {
      if (chat.type == ChatType.chat &&
          (chat.transport.isXmpp || chat.transport.isEmail)) {
        throw StateError(
          'Direct chat ${chat.chatId} has no canonical identity.',
        );
      }
      return chat;
    }
    if (accountJid == null || peerJid == null) {
      throw const FormatException(
        'A direct chat requires both accountJid and peerJid.',
      );
    }
    return chat.copyWith(
      accountJid: _requiredDirectChatAddress(accountJid, chat.transport),
      peerJid: _requiredDirectChatAddress(peerJid, chat.transport),
    );
  }

  @override
  Future<void> updateChat({
    required String chatId,
    required ChatsCompanion changes,
  }) async {
    if (chatId.trim().isEmpty) {
      throw ArgumentError.value(chatId, 'chatId', 'Chat ID must not be empty.');
    }
    if (changes.chatId.present ||
        changes.rowid.present ||
        changes.accountJid.present ||
        changes.peerJid.present ||
        changes.archiveSourceChatId.present) {
      throw ArgumentError('Chat identity cannot be changed by a field update.');
    }
    final fields = changes.copyWith(
      archived: const Value.absent(),
      avatarPath: changes.avatarPath.present
          ? Value(await _storedFileValue(changes.avatarPath.value))
          : const Value.absent(),
      contactAvatarPath: changes.contactAvatarPath.present
          ? Value(await _storedFileValue(changes.contactAvatarPath.value))
          : const Value.absent(),
    );
    if (fields.toColumns(true).isEmpty && !changes.archived.present) {
      return;
    }
    await transaction(() async {
      final persisted = await getStoredChat(chatId);
      if (persisted == null) {
        return;
      }
      var updated = await _normalizeXmppChatStorageIdentity(persisted);
      if (fields.toColumns(true).isNotEmpty) {
        final rows =
            await (update(chats)..where((table) => table.chatId.equals(chatId)))
                .writeReturning(fields);
        updated = _canonicalChatIdentity(rows.single);
        if (updated.isXmppRoom && !persisted.isXmppRoom) {
          await _markRosterRoom(updated);
        }
      }
      final result = await _transitionChatArchive(
        chat: updated,
        archived: changes.archived.present
            ? changes.archived.value
            : updated.archived,
      );
      if (result == null) throw const ChatIdentityConflict();
    });
  }

  @override
  Future<bool> dismissChatInvitePrompt({required String chatId}) async {
    return await (update(chats)..where((table) => table.chatId.equals(chatId)))
            .write(const ChatsCompanion(invitePromptDismissed: Value(true))) ==
        1;
  }

  @override
  Future<void> updateChatContactDisplayName({
    required String jid,
    required String? displayName,
  }) {
    final trimmed = displayName?.trim();
    return (update(chats)..where((tbl) => tbl.chatId.equals(jid))).write(
      ChatsCompanion(
        contactDisplayName: Value(
          trimmed == null || trimmed.isEmpty ? null : trimmed,
        ),
      ),
    );
  }

  @override
  Future<void> markDirectChatXmppCapable(String chatId) async {
    final chat = await getChat(chatId);
    if (chat == null || chat.type != ChatType.chat) {
      return;
    }
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    if (accountJid == null || peerJid == null) {
      throw StateError('Chat has no canonical account and peer identity.');
    }
    await _markDirectChatsXmppCapable([peerJid], accountJid: accountJid);
  }

  Future<void> repairMixedChatTransports() async {
    final rosterItems = await getRosterContacts();
    if (rosterItems.isEmpty) {
      return;
    }
    final jids = rosterItems
        .map((item) => bareAddress(item.jid) ?? item.jid.trim())
        .where((jid) => jid.isNotEmpty)
        .toList(growable: false);
    await _markDirectChatsXmppCapable(jids, accountJid: principalAccountJid);
  }

  Future<int> _repairOverpromotedEmailChatTransports() {
    return customUpdate(
      '''
UPDATE chats
SET transport = ?
WHERE transport = ?
  AND type = ?
  AND (
    delta_chat_id IS NOT NULL
    OR EXISTS (
      SELECT 1
      FROM email_chat_accounts
      WHERE email_chat_accounts.chat_jid = chats.jid
    )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM roster
    WHERE lower(trim(roster.jid)) = lower(trim(chats.jid))
  )
  AND NOT EXISTS (
    SELECT 1
    FROM messages
    WHERE messages.chat_jid = chats.jid
      AND (
        (
          messages.muc_stanza_id IS NOT NULL
          AND trim(messages.muc_stanza_id) != ''
        )
        OR (
          messages.sender_real_jid IS NOT NULL
          AND trim(messages.sender_real_jid) != ''
        )
        OR (
          messages.occupant_i_d IS NOT NULL
          AND trim(messages.occupant_i_d) != ''
        )
        OR messages.device_i_d IS NOT NULL
        OR messages.trust IS NOT NULL
        OR messages.trusted IS NOT NULL
        OR messages.encryption_protocol IN (?, ?)
        OR messages.is_file_upload_notification = 1
      )
  )
''',
      variables: [
        Variable<int>(MessageTransport.email.index),
        Variable<int>(MessageTransport.xmpp.index),
        Variable<int>(ChatType.chat.index),
        Variable<int>(EncryptionProtocol.omemo.index),
        Variable<int>(EncryptionProtocol.mls.index),
      ],
      updates: {chats},
    );
  }

  Future<void> _markDirectChatsXmppCapable(
    Iterable<String> jids, {
    required String accountJid,
  }) async {
    final account = _normalizeXmppAccountJid(accountJid);
    final normalizedJids = jids
        .map(normalizedBareAddressValue)
        .whereType<String>()
        .toSet()
        .toList(growable: false);
    if (normalizedJids.isEmpty) return;

    for (final batch in _chunked(normalizedJids, batchSize: 900)) {
      final jidPlaceholders = List<String>.filled(batch.length, '?').join(',');
      await customUpdate(
        '''
UPDATE chats
SET transport = ?,
    encryption_protocol = CASE
      WHEN encryption_protocol = ? THEN ?
      ELSE encryption_protocol
    END
WHERE type = ?
  AND transport = ?
  AND account_jid = ?
  AND peer_jid IN ($jidPlaceholders)
''',
        variables: <Variable<Object>>[
          Variable<int>(MessageTransport.xmpp.index),
          Variable<int>(EncryptionProtocol.none.index),
          Variable<int>(EncryptionProtocol.defaultDirectXmpp.index),
          Variable<int>(ChatType.chat.index),
          Variable<int>(MessageTransport.email.index),
          Variable<String>(account),
          ...batch.map(Variable<String>.new),
        ],
        updates: {chats},
      );
    }
  }

  @override
  Future<void> updateConversationIndexChatMeta({
    required String jid,
    required DateTime lastChangeTimestamp,
    required bool muted,
    bool? favorited,
    bool? hidden,
    String? contactJid,
    String? title,
    bool replaceLastChangeTimestamp = false,
    bool markDirectXmppCapable = true,
  }) async {
    await transaction(() async {
      if (markDirectXmppCapable) {
        await markDirectChatXmppCapable(jid);
      }
      final timestampSql = replaceLastChangeTimestamp
          ? '?'
          : 'CASE WHEN last_change_timestamp IS NULL OR '
                'last_change_timestamp < ? THEN ? ELSE last_change_timestamp END';
      final favoritedSql = favorited == null ? '' : ',\n    favorited = ?';
      final hiddenSql = hidden == null ? '' : ',\n    hidden = ?';
      final contactJidSql = contactJid == null ? '' : ',\n    contact_jid = ?';
      final titleSql = title == null ? '' : ',\n    title = ?';
      final variables = <Variable>[
        Variable<DateTime>(lastChangeTimestamp),
        if (!replaceLastChangeTimestamp)
          Variable<DateTime>(lastChangeTimestamp),
        Variable<bool>(muted),
        if (favorited != null) Variable<bool>(favorited),
        if (hidden != null) Variable<bool>(hidden),
        if (contactJid != null) Variable<String>(contactJid),
        if (title != null) Variable<String>(title),
        Variable<String>(jid),
      ];
      await customUpdate(
        '''
UPDATE chats
SET last_change_timestamp = $timestampSql,
    muted = ?$favoritedSql$hiddenSql$contactJidSql$titleSql
WHERE jid = ?
''',
        variables: variables,
        updates: {chats},
      );
    });
  }

  Future<int> collapseDuplicateDeltaPairRows() async {
    final count = countAll();
    final duplicateGroups = selectOnly(messages)
      ..addColumns([messages.deltaAccountId, messages.deltaMsgId, count])
      ..where(messages.deltaMsgId.isNotNull())
      ..groupBy([
        messages.deltaAccountId,
        messages.deltaMsgId,
      ], having: count.isBiggerThanValue(1));
    final groups = await duplicateGroups.get();
    var removed = 0;
    final affectedChatJids = <String>{};
    for (final group in groups) {
      removed += await _deleteExtraDeltaPairRows(
        deltaAccountId: group.read(messages.deltaAccountId),
        deltaMsgId: group.read(messages.deltaMsgId),
        affectedChatJids: affectedChatJids,
      );
    }
    for (final chatId in affectedChatJids) {
      await repairUnreadCountForChat(chatId);
      await repairChatSummaryFromMessages(chatId);
    }
    return removed;
  }

  @override
  Future<int> collapseLegacyDeltaAccountDuplicates({
    required List<int> activeAccountIds,
  }) async {
    final canonicalAccountIds = activeAccountIds
        .where((id) => id != DeltaAccountDefaults.legacyId)
        .toSet()
        .toList(growable: false);
    if (canonicalAccountIds.isEmpty) {
      return 0;
    }
    return transaction(() async {
      final legacyRows =
          await (select(messages)
                ..where(
                  (tbl) =>
                      tbl.deltaAccountId.equals(DeltaAccountDefaults.legacyId) &
                      tbl.deltaMsgId.isNotNull(),
                )
                ..orderBy([
                  (tbl) => OrderingTerm.asc(tbl.timestamp),
                  (tbl) => OrderingTerm.asc(tbl.stanzaID),
                ]))
              .get();
      var removed = 0;
      final affectedChatJids = <String>{};
      for (final legacyRow in legacyRows) {
        final deltaMsgId = legacyRow.deltaMsgId;
        if (deltaMsgId == null) {
          continue;
        }
        final canonicalRows =
            await (select(messages)
                  ..where(
                    (tbl) =>
                        tbl.deltaMsgId.equals(deltaMsgId) &
                        tbl.deltaAccountId.isIn(canonicalAccountIds),
                  )
                  ..orderBy([
                    (tbl) => OrderingTerm.asc(tbl.timestamp),
                    (tbl) => OrderingTerm.asc(tbl.stanzaID),
                  ]))
                .get();
        final keeper = _legacyDeltaDuplicateKeeper(
          legacyRow: legacyRow,
          canonicalRows: canonicalRows,
        );
        if (keeper == null) {
          continue;
        }
        affectedChatJids
          ..add(legacyRow.chatId)
          ..add(keeper.chatId);
        await _migrateDeltaDuplicateMemberships(
          extra: legacyRow,
          keeper: keeper,
        );
        await _migratePinsToKeeper(extra: legacyRow, keeper: keeper);
        await _migrateAttachmentsToKeeper(extra: legacyRow, keeper: keeper);
        await _migrateReactionsToKeeper(extra: legacyRow, keeper: keeper);
        await _deleteMessageRowWithDependents(legacyRow);
        removed++;
      }
      for (final chatId in affectedChatJids) {
        await repairUnreadCountForChat(chatId);
        await repairChatSummaryFromMessages(chatId);
      }
      return removed;
    });
  }

  @override
  Future<int> normalizeDeltaAccountsForSingleContext() async {
    return transaction(() async {
      final affectedChatJids = <String>{};
      final changed = await _normalizeSingleContextDeltaRows(affectedChatJids);
      for (final chatId in affectedChatJids) {
        await repairUnreadCountForChat(chatId);
        await repairChatSummaryFromMessages(chatId);
      }
      return changed;
    });
  }

  Future<int> _normalizeSingleContextDeltaRows(
    Set<String> affectedChatIds,
  ) async {
    var changed = 0;
    changed += await _collapseLegacyDeltaStanzaDuplicates(affectedChatIds);
    changed += await _collapseDuplicateDeltaMessagesAcrossAccounts(
      affectedChatIds,
    );
    changed += await _normalizeMessageRowsForSingleContext(affectedChatIds);
    changed += await _normalizeMessageCollectionMembershipsForSingleContext();
    changed += await _normalizeMessageCopiesForSingleContext();
    changed += await _normalizeEmailChatAccountsForSingleContext();
    changed += await _normalizeEmailTrustedContactKeysForSingleContext();
    changed += await collapseDuplicateDeltaPairRows();
    return changed;
  }

  Future<int> _collapseLegacyDeltaStanzaDuplicates(
    Set<String> affectedChatJids,
  ) async {
    final legacyRows =
        await (select(messages)
              ..where(
                (tbl) =>
                    tbl.deltaMsgId.isNull() &
                    (tbl.stanzaID.like('dc-msg-%') |
                        tbl.stanzaID.like('dc-local-msg-%')),
              )
              ..orderBy([
                (tbl) => OrderingTerm.asc(tbl.timestamp),
                (tbl) => OrderingTerm.asc(tbl.stanzaID),
              ]))
            .get();
    var changed = 0;
    for (final legacyRow in legacyRows) {
      final legacyStanzaId = legacyRow.trimmedStanzaId;
      if (legacyStanzaId == null) {
        continue;
      }
      final parsedDeltaMsgId = deltaMsgIdFromDeviceLocalStanzaId(
        legacyStanzaId,
      );
      if (parsedDeltaMsgId == null) {
        continue;
      }
      final keeper = await _legacyDeltaStanzaDuplicateKeeper(
        legacyRow: legacyRow,
        deltaMsgId: parsedDeltaMsgId,
      );
      if (keeper == null) {
        continue;
      }
      affectedChatJids
        ..add(legacyRow.chatId)
        ..add(keeper.chatId);
      final mergedKeeper = await _mergeDeltaMessageStateIntoKeeper(
        extra: legacyRow,
        keeper: keeper,
      );
      await _migrateDeltaDuplicateMemberships(
        extra: legacyRow.copyWith(deltaMsgId: parsedDeltaMsgId),
        keeper: mergedKeeper,
      );
      await _migratePinsToKeeper(extra: legacyRow, keeper: mergedKeeper);
      await _migrateAttachmentsToKeeper(extra: legacyRow, keeper: mergedKeeper);
      await _migrateReactionsToKeeper(extra: legacyRow, keeper: mergedKeeper);
      await _deleteMessageRowWithDependents(legacyRow);
      changed++;
    }
    return changed;
  }

  Future<Message?> _legacyDeltaStanzaDuplicateKeeper({
    required Message legacyRow,
    required int deltaMsgId,
  }) async {
    final rows =
        await (select(messages)
              ..where((tbl) => tbl.deltaMsgId.equals(deltaMsgId))
              ..orderBy([
                (tbl) => OrderingTerm.asc(tbl.timestamp),
                (tbl) => OrderingTerm.asc(tbl.stanzaID),
              ]))
            .get();
    if (rows.isEmpty) {
      return null;
    }
    final keeper = rows.length == 1
        ? rows.single
        : await _preferredSingleContextDeltaMessage(rows);
    if (keeper == null ||
        !await _legacyDeltaStanzaRowMatchesKeeper(
          legacyRow: legacyRow,
          keeper: keeper,
          deltaMsgId: deltaMsgId,
        )) {
      return null;
    }
    return keeper;
  }

  Future<bool> _legacyDeltaStanzaRowMatchesKeeper({
    required Message legacyRow,
    required Message keeper,
    required int deltaMsgId,
  }) async {
    if (keeper.deltaMsgId != deltaMsgId) {
      return false;
    }
    if (legacyRow.chatId == keeper.chatId) {
      return true;
    }
    final legacyOrigin = genuineEmailMessageId(legacyRow.originID);
    return legacyOrigin != null &&
        legacyOrigin == genuineEmailMessageId(keeper.originID);
  }

  Future<int> _collapseDuplicateDeltaMessagesAcrossAccounts(
    Set<String> affectedChatJids,
  ) async {
    final count = countAll();
    final duplicateGroups = selectOnly(messages)
      ..addColumns([messages.deltaMsgId, count])
      ..where(messages.deltaMsgId.isNotNull())
      ..groupBy([messages.deltaMsgId], having: count.isBiggerThanValue(1));
    final groups = await duplicateGroups.get();
    var changed = 0;
    for (final group in groups) {
      final deltaMsgId = group.read(messages.deltaMsgId);
      if (deltaMsgId == null) {
        continue;
      }
      final rows =
          await (select(messages)
                ..where((tbl) => tbl.deltaMsgId.equals(deltaMsgId))
                ..orderBy([
                  (tbl) => OrderingTerm.asc(tbl.timestamp),
                  (tbl) => OrderingTerm.asc(tbl.stanzaID),
                ]))
              .get();
      if (rows.length < 2) {
        continue;
      }
      for (final row in rows) {
        affectedChatJids.add(row.chatId);
      }
      final initialKeeper = await _preferredSingleContextDeltaMessage(rows);
      if (initialKeeper == null) {
        for (final row in rows) {
          await _clearAmbiguousDuplicateDeltaLocator(row);
          changed++;
        }
        continue;
      }
      var keeper = initialKeeper;
      for (final extra in rows) {
        if (extra.chatId == keeper.chatId &&
            extra.stanzaID == keeper.stanzaID) {
          continue;
        }
        if (!await _singleContextDeltaRowsAreProvenDuplicates(
          first: extra,
          second: keeper,
        )) {
          await _clearAmbiguousDuplicateDeltaLocator(extra);
          changed++;
          continue;
        }
        keeper = await _mergeDeltaMessageStateIntoKeeper(
          extra: extra,
          keeper: keeper,
        );
        await _migrateDeltaDuplicateMemberships(extra: extra, keeper: keeper);
        await _migratePinsToKeeper(extra: extra, keeper: keeper);
        await _migrateAttachmentsToKeeper(extra: extra, keeper: keeper);
        await _migrateReactionsToKeeper(extra: extra, keeper: keeper);
        await _deleteMessageRowWithDependents(extra);
        changed++;
      }
    }
    return changed;
  }

  Future<Message?> _preferredSingleContextDeltaMessage(
    List<Message> rows,
  ) async {
    return await _preferredSingleContextDeltaMessageBy(
          rows,
          _deltaMessageMatchesStoredChatAccount,
        ) ??
        await _preferredSingleContextDeltaMessageBy(
          rows,
          _deltaMessageMatchesSingleContextChatAccount,
        ) ??
        await _preferredSingleContextDeltaMessageBy(
          rows,
          _chatDeltaIdMatchesMessage,
        ) ??
        _uniqueDeltaMessageBy(
          rows,
          (row) => row.deltaAccountId == DeltaAccountDefaults.singleContextId,
        ) ??
        _uniqueDeltaMessageBy(
          rows,
          (row) => genuineEmailMessageId(row.originID) != null,
        );
  }

  Future<Message?> _preferredSingleContextDeltaMessageBy(
    List<Message> rows,
    Future<bool> Function(Message row) predicate,
  ) async {
    final matches = <Message>[];
    for (final row in rows) {
      if (await predicate(row)) {
        matches.add(row);
      }
    }
    if (matches.isEmpty) {
      return null;
    }
    return _preferredDuplicateDeltaMessageRow(matches);
  }

  Message? _uniqueDeltaMessageBy(
    List<Message> rows,
    bool Function(Message row) predicate,
  ) {
    Message? match;
    for (final row in rows) {
      if (!predicate(row)) {
        continue;
      }
      if (match != null) {
        return null;
      }
      match = row;
    }
    return match;
  }

  Future<Message> _preferredDuplicateDeltaMessageRow(List<Message> rows) async {
    return _uniqueDeltaMessageBy(
          rows,
          (row) => row.deltaAccountId == DeltaAccountDefaults.singleContextId,
        ) ??
        _uniqueDeltaMessageBy(
          rows,
          (row) => genuineEmailMessageId(row.originID) != null,
        ) ??
        await _uniqueDeltaMessageByAsync(
          rows,
          _deltaMessageHasUserReferences,
        ) ??
        _uniqueDeltaMessageBy(
          rows,
          (row) => row.rfc822BodyStatus == EmailRfc822BodyStatus.hydrated,
        ) ??
        _uniqueDeltaMessageBy(
          rows,
          (row) =>
              row.body?.trim().isNotEmpty == true ||
              row.htmlBody?.trim().isNotEmpty == true ||
              row.fileMetadataID?.trim().isNotEmpty == true,
        ) ??
        rows.first;
  }

  Future<Message?> _uniqueDeltaMessageByAsync(
    List<Message> rows,
    Future<bool> Function(Message row) predicate,
  ) async {
    Message? match;
    for (final row in rows) {
      if (!await predicate(row)) {
        continue;
      }
      if (match != null) {
        return null;
      }
      match = row;
    }
    return match;
  }

  Future<bool> _deltaMessageHasUserReferences(Message row) async {
    final attachmentOwnerIds = <String>{row.stanzaID.trim()};
    final attachment =
        await (select(messageAttachments)
              ..where(
                (tbl) =>
                    (tbl.chatId.equals(row.chatId) &
                    tbl.messageId.isIn(attachmentOwnerIds)),
              )
              ..limit(1))
            .getSingleOrNull();
    if (attachment != null) {
      return true;
    }
    final legacyPin =
        await (select(pinnedMessages)
              ..where(
                (tbl) =>
                    tbl.chatId.equals(row.chatId) &
                    tbl.messageStanzaId.equals(row.stanzaID),
              )
              ..limit(1))
            .getSingleOrNull();
    if (legacyPin != null) {
      return true;
    }
    final references = row.referenceIds;
    if (references.isNotEmpty) {
      final pin =
          await (select(messagePins)
                ..where(
                  (tbl) =>
                      tbl.chatId.equals(row.chatId) &
                      tbl.messageReferenceId.isIn(references),
                )
                ..limit(1))
              .getSingleOrNull();
      if (pin != null) {
        return true;
      }
    }
    final deltaMsgId = row.deltaMsgId;
    final deltaAccountId = row.deltaAccountId;
    Expression<bool> membershipPredicate(
      $MessageCollectionMembershipsTable tbl,
    ) {
      var predicate = references.isEmpty
          ? const Constant(false)
          : tbl.messageReferenceId.isIn(references);
      if (deltaMsgId != null && deltaAccountId != null) {
        predicate =
            predicate |
            (tbl.deltaMsgId.equals(deltaMsgId) &
                tbl.deltaAccountId.equals(deltaAccountId));
      }
      return tbl.chatId.equals(row.chatId) & predicate;
    }

    final membership =
        await (select(messageCollectionMemberships)
              ..where(membershipPredicate)
              ..limit(1))
            .getSingleOrNull();
    if (membership != null) {
      return true;
    }
    final reaction =
        await (select(reactions)
              ..where(
                (tbl) =>
                    (tbl.chatId.equals(row.chatId) &
                    tbl.messageID.equals(row.stanzaID)),
              )
              ..limit(1))
            .getSingleOrNull();
    if (reaction != null) {
      return true;
    }
    final reactionState =
        await (select(reactionStates)
              ..where(
                (tbl) =>
                    (tbl.chatId.equals(row.chatId) &
                    tbl.messageID.equals(row.stanzaID)),
              )
              ..limit(1))
            .getSingleOrNull();
    return reactionState != null;
  }

  Future<bool> _deltaMessageHasStoredChatEvidence(Message row) async {
    return await _deltaMessageMatchesStoredChatAccount(row) ||
        await _deltaMessageMatchesSingleContextChatAccount(row) ||
        await _chatDeltaIdMatchesMessage(row);
  }

  Future<bool> _singleContextDeltaRowsAreProvenDuplicates({
    required Message first,
    required Message second,
  }) async {
    final firstOrigin = genuineEmailMessageId(first.originID);
    final secondOrigin = genuineEmailMessageId(second.originID);
    if (firstOrigin != null && firstOrigin == secondOrigin) {
      return true;
    }
    if (first.chatId != second.chatId) {
      return false;
    }
    final firstDeltaChatId = first.deltaChatId;
    if (firstDeltaChatId == null || firstDeltaChatId != second.deltaChatId) {
      return false;
    }
    return await _deltaMessageHasStoredChatEvidence(first) &&
        await _deltaMessageHasStoredChatEvidence(second);
  }

  Future<bool> _deltaMessageMatchesStoredChatAccount(Message row) async {
    final deltaChatId = row.deltaChatId;
    final deltaAccountId = row.deltaAccountId;
    if (deltaChatId == null || deltaAccountId == null) {
      return false;
    }
    final mapped = await _emailChatAccountJid(
      deltaAccountId: deltaAccountId,
      deltaChatId: deltaChatId,
    );
    return mapped == row.chatId;
  }

  Future<bool> _deltaMessageMatchesSingleContextChatAccount(Message row) async {
    final deltaChatId = row.deltaChatId;
    if (deltaChatId == null) {
      return false;
    }
    final mapped = await _emailChatAccountJid(
      deltaAccountId: DeltaAccountDefaults.singleContextId,
      deltaChatId: deltaChatId,
    );
    return mapped == row.chatId;
  }

  Future<bool> _chatDeltaIdMatchesMessage(Message row) async {
    final deltaChatId = row.deltaChatId;
    if (deltaChatId == null) {
      return false;
    }
    final chat = await getChat(row.chatId);
    return chat?.deltaChatId == deltaChatId;
  }

  Future<void> _clearAmbiguousDuplicateDeltaLocator(Message row) async {
    await (update(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(row.chatId) &
              tbl.stanzaID.equals(row.stanzaID)),
        ))
        .write(const MessagesCompanion(deltaMsgId: Value(null)));
    final deltaMsgId = row.deltaMsgId;
    if (deltaMsgId == null) {
      return;
    }
    final deltaAccountId = row.deltaAccountId;
    final references = row.referenceIds;
    Expression<bool> referencePredicate(
      $MessageCollectionMembershipsTable tbl,
    ) {
      var predicate = references.isEmpty
          ? const Constant(false)
          : tbl.messageReferenceId.isIn(references);
      if (deltaAccountId != null) {
        predicate =
            predicate |
            (tbl.deltaMsgId.equals(deltaMsgId) &
                tbl.deltaAccountId.equals(deltaAccountId));
      }
      return tbl.chatId.equals(row.chatId) & predicate;
    }

    final entries = await (select(
      messageCollectionMemberships,
    )..where(referencePredicate)).get();
    for (final entry in entries) {
      await _clearCollectionMembershipHandles(entry);
    }
  }

  Future<Message> _mergeDeltaMessageStateIntoKeeper({
    required Message extra,
    required Message keeper,
  }) async {
    final merged = keeper.copyWith(
      originID: _preferPresentString(keeper.originID, extra.originID),
      mucStanzaId: _preferPresentString(keeper.mucStanzaId, extra.mucStanzaId),
      serverStanzaId: _preferPresentString(
        keeper.serverStanzaId,
        extra.serverStanzaId,
      ),
      serverStanzaBy: _preferPresentString(
        keeper.serverStanzaBy,
        extra.serverStanzaBy,
      ),
      occupantID: _preferPresentString(keeper.occupantID, extra.occupantID),
      senderRealJid: _preferPresentString(
        keeper.senderRealJid,
        extra.senderRealJid,
      ),
      body: _preferPresentString(keeper.body, extra.body),
      htmlBody: _preferPresentString(keeper.htmlBody, extra.htmlBody),
      subject: _preferPresentString(keeper.subject, extra.subject),
      trust: keeper.trust ?? extra.trust,
      trusted: keeper.trusted ?? extra.trusted,
      deviceID: keeper.deviceID ?? extra.deviceID,
      noStore: keeper.noStore || extra.noStore,
      acked: keeper.acked || extra.acked,
      received: keeper.received || extra.received,
      displayed: keeper.displayed || extra.displayed,
      deltaSeenSynced: keeper.deltaSeenSynced || extra.deltaSeenSynced,
      edited: keeper.edited || extra.edited,
      retracted: keeper.retracted || extra.retracted,
      isFileUploadNotification:
          keeper.isFileUploadNotification || extra.isFileUploadNotification,
      fileDownloading: keeper.fileDownloading || extra.fileDownloading,
      fileUploading: keeper.fileUploading || extra.fileUploading,
      fileMetadataID: _preferPresentString(
        keeper.fileMetadataID,
        extra.fileMetadataID,
      ),
      replyStanzaId: _preferPresentString(
        keeper.replyStanzaId,
        extra.replyStanzaId,
      ),
      replyOriginId: _preferPresentString(
        keeper.replyOriginId,
        extra.replyOriginId,
      ),
      replyMucStanzaId: _preferPresentString(
        keeper.replyMucStanzaId,
        extra.replyMucStanzaId,
      ),
      stickerPackID: _preferPresentString(
        keeper.stickerPackID,
        extra.stickerPackID,
      ),
      pseudoMessageType: keeper.pseudoMessageType ?? extra.pseudoMessageType,
      pseudoMessageData: keeper.pseudoMessageData ?? extra.pseudoMessageData,
      rfc822BodyStatus: _bestRfc822BodyStatus(
        keeper.rfc822BodyStatus,
        extra.rfc822BodyStatus,
      ),
      manualSendAgainStanzaID: _preferPresentString(
        keeper.manualSendAgainStanzaID,
        extra.manualSendAgainStanzaID,
      ),
      deltaChatId: keeper.deltaChatId ?? extra.deltaChatId,
    );
    if (merged == keeper) {
      return keeper;
    }
    await updateMessage(merged);
    return merged;
  }

  String? _preferPresentString(String? preferred, String? fallback) {
    final preferredTrimmed = preferred?.trim();
    if (preferredTrimmed != null && preferredTrimmed.isNotEmpty) {
      return preferred;
    }
    final fallbackTrimmed = fallback?.trim();
    if (fallbackTrimmed != null && fallbackTrimmed.isNotEmpty) {
      return fallback;
    }
    return preferred ?? fallback;
  }

  EmailRfc822BodyStatus _bestRfc822BodyStatus(
    EmailRfc822BodyStatus preferred,
    EmailRfc822BodyStatus fallback,
  ) {
    if (_rfc822BodyStatusRank(fallback) > _rfc822BodyStatusRank(preferred)) {
      return fallback;
    }
    return preferred;
  }

  int _rfc822BodyStatusRank(EmailRfc822BodyStatus status) {
    return switch (status) {
      EmailRfc822BodyStatus.hydrated => 3,
      EmailRfc822BodyStatus.pendingDownload => 2,
      EmailRfc822BodyStatus.unavailable => 1,
      EmailRfc822BodyStatus.unknown => 0,
    };
  }

  Future<int> _normalizeMessageRowsForSingleContext(
    Set<String> affectedChatJids,
  ) async {
    final rows = await customSelect(
      '''
SELECT stanza_i_d, chat_jid
FROM messages
WHERE (delta_msg_id IS NOT NULL OR delta_chat_id IS NOT NULL)
  AND delta_account_id != ?
''',
      variables: [Variable<int>(DeltaAccountDefaults.singleContextId)],
      readsFrom: {messages},
    ).get();
    for (final row in rows) {
      final stanzaId = row.read<String>('stanza_i_d');
      final chatId = row.read<String>('chat_jid');
      affectedChatJids.add(chatId);
      await (update(messages)..where(
            (tbl) => tbl.chatId.equals(chatId) & tbl.stanzaID.equals(stanzaId),
          ))
          .write(
            const MessagesCompanion(
              deltaAccountId: Value(DeltaAccountDefaults.singleContextId),
            ),
          );
    }
    return rows.length;
  }

  Future<int> _normalizeMessageCollectionMembershipsForSingleContext() async {
    final rows =
        await (select(messageCollectionMemberships)..where(
              (tbl) =>
                  tbl.deltaMsgId.isNotNull() &
                  (tbl.deltaAccountId.isNull() |
                      tbl.deltaAccountId.isNotValue(
                        DeltaAccountDefaults.singleContextId,
                      )),
            ))
            .get();
    for (final row in rows) {
      await (update(messageCollectionMemberships)..where(
            (tbl) =>
                tbl.collectionId.equals(row.collectionId) &
                tbl.chatId.equals(row.chatId) &
                tbl.messageReferenceId.equals(row.messageReferenceId),
          ))
          .write(
            const MessageCollectionMembershipsCompanion(
              deltaAccountId: Value(DeltaAccountDefaults.singleContextId),
            ),
          );
    }
    return rows.length;
  }

  Future<int> _normalizeMessageCopiesForSingleContext() async {
    final count = countAll();
    final duplicateGroups = selectOnly(messageCopies)
      ..addColumns([messageCopies.dcMsgId, count])
      ..groupBy([messageCopies.dcMsgId], having: count.isBiggerThanValue(1));
    final groups = await duplicateGroups.get();
    var changed = 0;
    for (final group in groups) {
      final dcMsgId = group.read(messageCopies.dcMsgId);
      if (dcMsgId == null) {
        continue;
      }
      final rows =
          await (select(messageCopies)
                ..where((tbl) => tbl.dcMsgId.equals(dcMsgId))
                ..orderBy([
                  (tbl) => OrderingTerm.desc(
                    tbl.dcAccountId.equals(
                      DeltaAccountDefaults.singleContextId,
                    ),
                  ),
                  (tbl) => OrderingTerm.asc(tbl.id),
                ]))
              .get();
      final keeper = await _preferredSingleContextMessageCopy(rows);
      if (keeper == null) {
        continue;
      }
      for (final row in rows) {
        if (row.id == keeper.id) {
          continue;
        }
        await (delete(
          messageCopies,
        )..where((tbl) => tbl.id.equals(row.id))).go();
        changed++;
      }
    }
    final rows =
        await (select(messageCopies)..where(
              (tbl) => tbl.dcAccountId.isNotValue(
                DeltaAccountDefaults.singleContextId,
              ),
            ))
            .get();
    for (final row in rows) {
      await (update(
        messageCopies,
      )..where((tbl) => tbl.id.equals(row.id))).write(
        const MessageCopiesCompanion(
          dcAccountId: Value(DeltaAccountDefaults.singleContextId),
        ),
      );
    }
    return changed + rows.length;
  }

  Future<MessageCopyData?> _preferredSingleContextMessageCopy(
    List<MessageCopyData> rows,
  ) async {
    if (rows.isEmpty) {
      return null;
    }
    final messageBacked = <MessageCopyData>[];
    for (final row in rows) {
      if (await _messageCopyHasStoredMessage(row)) {
        messageBacked.add(row);
      }
    }
    return _uniqueMessageCopyBy(messageBacked, (_) => true) ??
        _uniqueMessageCopyBy(
          rows,
          (row) => row.dcAccountId == DeltaAccountDefaults.singleContextId,
        ) ??
        rows.first;
  }

  Future<bool> _messageCopyHasStoredMessage(MessageCopyData row) async {
    final messageCount = countAll();
    final query = selectOnly(messages)
      ..addColumns([messageCount])
      ..where(
        messages.deltaMsgId.equals(row.dcMsgId) &
            messages.deltaChatId.equals(row.dcChatId),
      );
    return ((await query.getSingle()).read(messageCount) ?? 0) > 0;
  }

  MessageCopyData? _uniqueMessageCopyBy(
    List<MessageCopyData> rows,
    bool Function(MessageCopyData row) predicate,
  ) {
    MessageCopyData? match;
    for (final row in rows) {
      if (!predicate(row)) {
        continue;
      }
      if (match != null) {
        return null;
      }
      match = row;
    }
    return match;
  }

  Future<int> _normalizeEmailChatAccountsForSingleContext() async {
    final count = countAll();
    final duplicateGroups = selectOnly(emailChatAccounts)
      ..addColumns([emailChatAccounts.deltaChatId, count])
      ..groupBy([
        emailChatAccounts.deltaChatId,
      ], having: count.isBiggerThanValue(1));
    final groups = await duplicateGroups.get();
    var changed = 0;
    for (final group in groups) {
      final deltaChatId = group.read(emailChatAccounts.deltaChatId);
      if (deltaChatId == null) {
        continue;
      }
      final rows =
          await (select(emailChatAccounts)
                ..where((tbl) => tbl.deltaChatId.equals(deltaChatId))
                ..orderBy([
                  (tbl) => OrderingTerm.desc(
                    tbl.deltaAccountId.equals(
                      DeltaAccountDefaults.singleContextId,
                    ),
                  ),
                  (tbl) => OrderingTerm.asc(tbl.chatId),
                ]))
              .get();
      final keeper = await _preferredSingleContextEmailChatAccount(rows);
      if (keeper == null) {
        continue;
      }
      for (final row in rows) {
        if (row == keeper) {
          continue;
        }
        await (delete(emailChatAccounts)..where(
              (tbl) =>
                  tbl.chatId.equals(row.chatId) &
                  tbl.deltaAccountId.equals(row.deltaAccountId) &
                  tbl.deltaChatId.equals(row.deltaChatId),
            ))
            .go();
        changed++;
      }
    }
    final rows =
        await (select(emailChatAccounts)..where(
              (tbl) => tbl.deltaAccountId.isNotValue(
                DeltaAccountDefaults.singleContextId,
              ),
            ))
            .get();
    for (final row in rows) {
      await (delete(emailChatAccounts)..where(
            (tbl) =>
                tbl.chatId.equals(row.chatId) &
                tbl.deltaAccountId.equals(row.deltaAccountId) &
                tbl.deltaChatId.equals(row.deltaChatId),
          ))
          .go();
      await into(emailChatAccounts).insert(
        row.copyWith(deltaAccountId: DeltaAccountDefaults.singleContextId),
        mode: InsertMode.insertOrIgnore,
      );
    }
    return changed + rows.length;
  }

  Future<EmailChatAccountData?> _preferredSingleContextEmailChatAccount(
    List<EmailChatAccountData> rows,
  ) async {
    if (rows.isEmpty) {
      return null;
    }
    final chatBacked = <EmailChatAccountData>[];
    for (final row in rows) {
      if (await _emailChatAccountMatchesChatRow(row)) {
        chatBacked.add(row);
      }
    }
    final messageBacked = <EmailChatAccountData>[];
    for (final row in rows) {
      if (await _emailChatAccountHasStoredMessages(row)) {
        messageBacked.add(row);
      }
    }
    return _uniqueEmailChatAccountBy(chatBacked, (_) => true) ??
        _uniqueEmailChatAccountBy(messageBacked, (_) => true) ??
        _uniqueEmailChatAccountBy(
          rows,
          (row) => row.deltaAccountId == DeltaAccountDefaults.singleContextId,
        ) ??
        rows.first;
  }

  Future<bool> _emailChatAccountMatchesChatRow(EmailChatAccountData row) async {
    final chat = await getChat(row.chatId);
    return chat?.deltaChatId == row.deltaChatId;
  }

  Future<bool> _emailChatAccountHasStoredMessages(
    EmailChatAccountData row,
  ) async {
    final messageCount = countAll();
    final query = selectOnly(messages)
      ..addColumns([messageCount])
      ..where(
        messages.chatId.equals(row.chatId) &
            messages.deltaChatId.equals(row.deltaChatId),
      );
    return ((await query.getSingle()).read(messageCount) ?? 0) > 0;
  }

  EmailChatAccountData? _uniqueEmailChatAccountBy(
    List<EmailChatAccountData> rows,
    bool Function(EmailChatAccountData row) predicate,
  ) {
    EmailChatAccountData? match;
    for (final row in rows) {
      if (!predicate(row)) {
        continue;
      }
      if (match != null) {
        return null;
      }
      match = row;
    }
    return match;
  }

  Future<int> _normalizeEmailTrustedContactKeysForSingleContext() async {
    final count = countAll();
    final duplicateGroups = selectOnly(emailTrustedContactKeys)
      ..addColumns([emailTrustedContactKeys.address, count])
      ..groupBy([
        emailTrustedContactKeys.address,
      ], having: count.isBiggerThanValue(1));
    final groups = await duplicateGroups.get();
    var changed = 0;
    for (final group in groups) {
      final address = group.read(emailTrustedContactKeys.address);
      if (address == null) {
        continue;
      }
      final rows =
          await (select(emailTrustedContactKeys)
                ..where((tbl) => tbl.address.equals(address))
                ..orderBy([
                  (tbl) => OrderingTerm.desc(
                    tbl.deltaAccountId.equals(
                      DeltaAccountDefaults.singleContextId,
                    ),
                  ),
                  (tbl) => OrderingTerm.desc(tbl.importedAt),
                ]))
              .get();
      final keeper = rows.firstOrNull;
      if (keeper == null) {
        continue;
      }
      for (final row in rows.skip(1)) {
        await (delete(emailTrustedContactKeys)..where(
              (tbl) =>
                  tbl.deltaAccountId.equals(row.deltaAccountId) &
                  tbl.address.equals(row.address),
            ))
            .go();
        changed++;
      }
    }
    final rows =
        await (select(emailTrustedContactKeys)..where(
              (tbl) => tbl.deltaAccountId.isNotValue(
                DeltaAccountDefaults.singleContextId,
              ),
            ))
            .get();
    for (final row in rows) {
      await (delete(emailTrustedContactKeys)..where(
            (tbl) =>
                tbl.deltaAccountId.equals(row.deltaAccountId) &
                tbl.address.equals(row.address),
          ))
          .go();
      await into(emailTrustedContactKeys).insert(
        row.copyWith(deltaAccountId: DeltaAccountDefaults.singleContextId),
        mode: InsertMode.insertOrIgnore,
      );
    }
    return changed + rows.length;
  }

  Message? _legacyDeltaDuplicateKeeper({
    required Message legacyRow,
    required List<Message> canonicalRows,
  }) {
    if (canonicalRows.isEmpty) {
      return null;
    }
    final exactMatches = canonicalRows
        .where(
          (row) =>
              row.chatId == legacyRow.chatId &&
              row.deltaChatId == legacyRow.deltaChatId,
        )
        .toList(growable: false);
    const singleMatchCount = 1;
    if (exactMatches.length == singleMatchCount) {
      return exactMatches.single;
    }
    if (canonicalRows.length == singleMatchCount) {
      final keeper = canonicalRows.single;
      if (_legacyDeltaDuplicateRowsMatch(
        legacyRow: legacyRow,
        keeper: keeper,
      )) {
        return keeper;
      }
    }
    return null;
  }

  bool _legacyDeltaDuplicateRowsMatch({
    required Message legacyRow,
    required Message keeper,
  }) {
    if (legacyRow.chatId == keeper.chatId) {
      return true;
    }
    final legacyDeltaChatId = legacyRow.deltaChatId;
    if (legacyDeltaChatId != null && legacyDeltaChatId == keeper.deltaChatId) {
      return true;
    }
    final legacyOrigin = normalizeEmailMessageId(legacyRow.originID);
    return legacyOrigin != null &&
        legacyOrigin == normalizeEmailMessageId(keeper.originID);
  }

  Future<int> _deleteExtraDeltaPairRows({
    required int? deltaAccountId,
    required int? deltaMsgId,
    required Set<String> affectedChatJids,
  }) async {
    if (deltaAccountId == null || deltaMsgId == null) {
      return 0;
    }
    final rows =
        await (select(messages)
              ..where(
                (tbl) =>
                    tbl.deltaAccountId.equals(deltaAccountId) &
                    tbl.deltaMsgId.equals(deltaMsgId),
              )
              ..orderBy([
                (tbl) => OrderingTerm.asc(tbl.timestamp),
                (tbl) => OrderingTerm.asc(tbl.stanzaID),
              ]))
            .get();
    if (rows.length < 2) {
      return 0;
    }
    for (final row in rows) {
      affectedChatJids.add(row.chatId);
    }
    final keeper = await _preferredSingleContextDeltaMessage(rows);
    var removed = 0;
    if (keeper == null) {
      for (final row in rows) {
        await _clearAmbiguousDuplicateDeltaLocator(row);
      }
      return rows.length;
    }
    for (final extra in rows) {
      if (extra.chatId == keeper.chatId && extra.stanzaID == keeper.stanzaID) {
        continue;
      }
      if (!await _singleContextDeltaRowsAreProvenDuplicates(
        first: extra,
        second: keeper,
      )) {
        await _clearAmbiguousDuplicateDeltaLocator(extra);
        removed++;
        continue;
      }
      if (extra.chatId != keeper.chatId) {
        await _migrateMembershipChatJid(
          message: extra,
          fromChatJid: extra.chatId,
          toChatJid: keeper.chatId,
        );
      } else {
        final keeperReference = keeper.collectionReference(isGroupChat: false);
        final extraReference = extra.collectionReference(isGroupChat: false);
        if (keeperReference == null || extraReference == null) {
          throw StateError('Email duplicate has no collection reference');
        }
        await rebindMessageCollectionMembershipReferences(
          chatId: keeper.chatId,
          oldReferenceId: extraReference.value,
          newReferenceId: keeperReference.value,
        );
      }
      await _migratePinsToKeeper(extra: extra, keeper: keeper);
      await _migrateAttachmentsToKeeper(extra: extra, keeper: keeper);
      await _migrateReactionsToKeeper(extra: extra, keeper: keeper);
      await _deleteMessageRowWithDependents(extra);
      removed++;
    }
    return removed;
  }

  Future<String?> _emailChatAccountJid({
    required int deltaAccountId,
    required int deltaChatId,
  }) async {
    final query = select(emailChatAccounts)
      ..where(
        (tbl) =>
            tbl.deltaAccountId.equals(deltaAccountId) &
            tbl.deltaChatId.equals(deltaChatId),
      )
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.chatId;
  }

  Future<void> _deleteMessageRowWithDependents(Message extra) async {
    await reactionsAccessor.deleteByMessage(
      extra.stanzaID,
      chatId: extra.chatId,
    );
    await reactionsAccessor.deleteStatesByMessage(
      extra.stanzaID,
      chatId: extra.chatId,
    );
    await (delete(mdsDisplayedCursors)..where(
          (tbl) =>
              (tbl.chatId.equals(extra.chatId) &
              tbl.messageStanzaId.equals(extra.stanzaID)),
        ))
        .go();
    final attachmentOwnerIds = <String>{extra.stanzaID};
    final metadataIds = <String>{};
    for (final ownerId in attachmentOwnerIds) {
      metadataIds.addAll(
        await deleteMessageAttachments(ownerId, chatId: extra.chatId),
      );
    }
    for (final metadataId in metadataIds) {
      await _deleteFileMetadataIfOrphaned(metadataId);
    }
    await (delete(messages)..where(
          (tbl) =>
              (tbl.chatId.equals(extra.chatId) &
              tbl.stanzaID.equals(extra.stanzaID)),
        ))
        .go();
  }

  Future<void> migrateMessageIdentityToLadder() async {
    final (scopedByMapping, ambiguousKeys) =
        await _backfillDeltaChatScopeFromAccountMappings();
    final scopedByChat = await _backfillDeltaChatScopeFromChatRows(
      ambiguousKeys,
    );
    final unresolvable = await _countUnscopedEmailMessageRows();
    final nonWireMembershipsRepaired =
        await _repairNonWireEmailMembershipRows();
    final rewritten = await _rewriteEmailOriginIdsToGenuine();
    final membershipsRepaired =
        nonWireMembershipsRepaired +
        await _repairForeignCollectionMembershipHandles();
    _log.info(
      'Message identity migration: scopedByMapping=$scopedByMapping '
      'scopedByChat=$scopedByChat unresolvable=$unresolvable '
      'originIdsRewritten=$rewritten '
      'membershipsRepaired=$membershipsRepaired',
    );
  }

  Future<int> _repairForeignCollectionMembershipHandles() async {
    final entries = await (select(
      messageCollectionMemberships,
    )..where((tbl) => tbl.deltaMsgId.isNotNull())).get();
    var repaired = 0;
    for (final entry in entries) {
      final matching = await getMessageByDeltaId(
        entry.deltaMsgId!,
        deltaAccountId: entry.deltaAccountId,
        chatId: entry.chatId,
      );
      if (matching != null &&
          (_membershipReferencesMessage(entry, matching) ||
              _membershipIsNonWireEmailReference(entry, matching))) {
        await _normalizeEmailMembershipIdentity(
          entry: entry,
          message: matching,
        );
        continue;
      }
      await _clearCollectionMembershipHandles(entry);
      repaired++;
    }
    return repaired;
  }

  bool _membershipIsNonWireEmailReference(
    MessageCollectionMembershipEntry entry,
    Message message,
  ) {
    final reference = entry.messageReferenceId.trim();
    return message.isEmailBacked &&
        (isDerivedEmailMessageKey(reference) ||
            isDeltaGeneratedMessageId(reference));
  }

  bool _membershipReferencesMessage(
    MessageCollectionMembershipEntry entry,
    Message message,
  ) {
    final candidates = <String>{
      ?message.originID?.trim(),
      ?message.trimmedStanzaId,
      ?message.mucStanzaId?.trim(),
    }..removeWhere((value) => value.isEmpty);
    if (candidates.contains(entry.messageReferenceId.trim())) {
      return true;
    }
    final entryOrigin = entry.messageOriginId?.trim();
    return entryOrigin != null &&
        entryOrigin.isNotEmpty &&
        candidates.contains(entryOrigin);
  }

  Future<bool> _normalizeEmailMembershipIdentity({
    required MessageCollectionMembershipEntry entry,
    required Message message,
  }) async {
    var normalized = false;
    if (entry.messageStanzaId != null) {
      await (update(messageCollectionMemberships)..where(
            (tbl) =>
                tbl.collectionId.equals(entry.collectionId) &
                tbl.chatId.equals(entry.chatId) &
                tbl.messageReferenceId.equals(entry.messageReferenceId),
          ))
          .write(
            const MessageCollectionMembershipsCompanion(
              messageStanzaId: Value(null),
            ),
          );
      normalized = true;
    }
    final origin = genuineEmailMessageId(message.originID);
    final reference = entry.messageReferenceId.trim();
    final referenceIsNonPortable =
        isDeviceLocalDeltaMessageKey(reference) ||
        isDeltaGeneratedMessageId(reference) ||
        isDerivedEmailMessageKey(reference);
    if (origin == null ||
        origin.isEmpty ||
        reference == origin ||
        !referenceIsNonPortable) {
      return normalized;
    }
    await _rebindMembershipEntryReference(
      entry: entry,
      chatId: entry.chatId,
      oldReferenceId: entry.messageReferenceId,
      newReferenceId: origin,
    );
    return true;
  }

  Future<void> _clearCollectionMembershipHandles(
    MessageCollectionMembershipEntry entry,
  ) async {
    final query = update(messageCollectionMemberships)
      ..where(
        (tbl) =>
            tbl.collectionId.equals(entry.collectionId) &
            tbl.chatId.equals(entry.chatId) &
            tbl.messageReferenceId.equals(entry.messageReferenceId),
      );
    await query.write(
      const MessageCollectionMembershipsCompanion(
        deltaAccountId: Value(null),
        deltaMsgId: Value(null),
        messageStanzaId: Value(null),
      ),
    );
  }

  Future<(int, Set<(String, int)>)>
  _backfillDeltaChatScopeFromAccountMappings() async {
    final mappings = await select(emailChatAccounts).get();
    final byKey = <(String, int), Set<int>>{};
    for (final mapping in mappings) {
      byKey
          .putIfAbsent((mapping.chatId, mapping.deltaAccountId), () => <int>{})
          .add(mapping.deltaChatId);
    }
    var updated = 0;
    final ambiguous = <(String, int)>{};
    for (final entry in byKey.entries) {
      if (entry.value.length != 1) {
        ambiguous.add(entry.key);
        continue;
      }
      updated += await _scopeUnscopedEmailRows(
        chatId: entry.key.$1,
        deltaAccountId: entry.key.$2,
        deltaChatId: entry.value.single,
      );
    }
    return (updated, ambiguous);
  }

  Future<int> _scopeUnscopedEmailRows({
    required String chatId,
    required int deltaAccountId,
    required int deltaChatId,
  }) {
    final query = update(messages)
      ..where(
        (tbl) =>
            tbl.chatId.equals(chatId) &
            tbl.deltaAccountId.equals(deltaAccountId) &
            tbl.deltaMsgId.isNotNull() &
            tbl.deltaChatId.isNull(),
      );
    return query.write(MessagesCompanion(deltaChatId: Value(deltaChatId)));
  }

  Future<int> _backfillDeltaChatScopeFromChatRows(
    Set<(String, int)> ambiguousKeys,
  ) async {
    final chatRows = await (select(
      chats,
    )..where((tbl) => tbl.deltaChatId.isNotNull())).get();
    var updated = 0;
    for (final chat in chatRows) {
      final mapped = chat.deltaChatId;
      if (mapped == null) {
        continue;
      }
      final accountIds = await _emailAccountIdsForChatJid(chat.chatId);
      if (accountIds.length != 1) {
        continue;
      }
      final accountId = accountIds.single;
      if (ambiguousKeys.contains((chat.chatId, accountId))) {
        continue;
      }
      final query = update(messages)
        ..where(
          (tbl) =>
              tbl.chatId.equals(chat.chatId) &
              tbl.deltaAccountId.equals(accountId) &
              tbl.deltaMsgId.isNotNull() &
              tbl.deltaChatId.isNull(),
        );
      updated += await query.write(
        MessagesCompanion(deltaChatId: Value(mapped)),
      );
    }
    return updated;
  }

  Future<List<int>> _emailAccountIdsForChatJid(String chatId) async {
    final query = selectOnly(messages, distinct: true)
      ..addColumns([messages.deltaAccountId])
      ..where(messages.chatId.equals(chatId) & messages.deltaMsgId.isNotNull());
    final rows = await query.get();
    return rows
        .map((row) => row.read(messages.deltaAccountId))
        .whereType<int>()
        .toList(growable: false);
  }

  Future<int> _countUnscopedEmailMessageRows() async {
    final count = countAll();
    final query = selectOnly(messages)
      ..addColumns([count])
      ..where(messages.deltaMsgId.isNotNull() & messages.deltaChatId.isNull());
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  Future<int> _rewriteEmailOriginIdsToGenuine() async {
    const int pageSize = 500;
    var rewritten = 0;
    String? lastStanzaId;
    while (true) {
      final rows = await _emailIdentityRewritePage(
        afterStanzaId: lastStanzaId,
        pageSize: pageSize,
      );
      if (rows.isEmpty) {
        break;
      }
      for (final row in rows) {
        if (await _rewriteEmailOriginIdRow(row)) {
          rewritten++;
        }
        lastStanzaId = row.read(messages.stanzaID);
      }
      if (rows.length < pageSize) {
        break;
      }
    }
    return rewritten;
  }

  Future<List<TypedResult>> _emailIdentityRewritePage({
    required String? afterStanzaId,
    required int pageSize,
  }) {
    Expression<bool> predicate = messages.deltaMsgId.isNotNull();
    if (afterStanzaId != null) {
      predicate =
          predicate & messages.stanzaID.isBiggerThanValue(afterStanzaId);
    }
    final query = selectOnly(messages)
      ..addColumns([messages.chatId, messages.stanzaID, messages.originID])
      ..where(predicate)
      ..orderBy([OrderingTerm.asc(messages.stanzaID)])
      ..limit(pageSize);
    return query.get();
  }

  Future<bool> _rewriteEmailOriginIdRow(TypedResult row) async {
    final stanzaId = row.read(messages.stanzaID);
    final chatId = row.read(messages.chatId);
    if (stanzaId == null || chatId == null) {
      return false;
    }
    final storedOrigin = row.read(messages.originID);
    final genuine = genuineEmailMessageId(storedOrigin);
    if (genuine == storedOrigin) {
      return false;
    }
    await (update(messages)..where(
          (tbl) => tbl.chatId.equals(chatId) & tbl.stanzaID.equals(stanzaId),
        ))
        .write(MessagesCompanion(originID: Value(genuine)));
    return true;
  }

  Future<void> retireDerivedEmailOriginIds() async {
    final repairedMemberships = await _repairNonWireEmailMembershipRows();
    final rewritten = await _rewriteEmailOriginIdsToGenuine();
    _log.info(
      'Retired derived email origins: originIdsRewritten=$rewritten '
      'membershipsRepaired=$repairedMemberships',
    );
  }

  Future<int> _repairNonWireEmailMembershipRows() async {
    final entries = await select(messageCollectionMemberships).get();
    var repaired = 0;
    for (final entry in entries) {
      final reference = entry.messageReferenceId.trim();
      if (!isDerivedEmailMessageKey(reference) &&
          !isDeltaGeneratedMessageId(reference)) {
        continue;
      }
      final message = await _emailMessageForNonWireMembership(entry);
      if (message == null) {
        continue;
      }
      if (await _repairNonWireEmailMembershipRow(
        entry: entry,
        message: message,
      )) {
        repaired++;
      }
    }
    return repaired;
  }

  Future<Message?> _emailMessageForNonWireMembership(
    MessageCollectionMembershipEntry entry,
  ) async {
    final deltaMsgId = entry.deltaMsgId;
    if (deltaMsgId != null) {
      final matching = await getMessageByDeltaId(
        deltaMsgId,
        deltaAccountId: entry.deltaAccountId ?? DeltaAccountDefaults.legacyId,
        chatId: entry.chatId,
      );
      if (matching?.isEmailBacked == true) {
        return matching;
      }
    }
    final rawReferences = <String>{
      entry.messageReferenceId.trim(),
      ?entry.messageStanzaId?.trim(),
      ?entry.messageOriginId?.trim(),
      ?entry.messageMucStanzaId?.trim(),
    }..removeWhere((value) => value.isEmpty);
    final references = <String>{};
    for (final reference in rawReferences) {
      references.add(reference);
      final normalized = normalizeEmailMessageId(reference);
      if (normalized != null) {
        references.add(normalized);
      }
    }
    if (references.isEmpty) {
      return null;
    }
    final query = select(messages)
      ..where(
        (tbl) =>
            tbl.chatId.equals(entry.chatId) &
            tbl.deltaMsgId.isNotNull() &
            (tbl.stanzaID.isIn(references) |
                tbl.originID.isIn(references) |
                tbl.mucStanzaId.isIn(references)),
      )
      ..orderBy([
        (tbl) => OrderingTerm.asc(tbl.timestamp),
        (tbl) => OrderingTerm.asc(tbl.stanzaID),
      ])
      ..limit(2);
    final matches = await query.get();
    if (matches.length != 1) {
      return null;
    }
    final matching = matches.single;
    return matching.isEmailBacked ? matching : null;
  }

  Future<bool> _repairNonWireEmailMembershipRow({
    required MessageCollectionMembershipEntry entry,
    required Message message,
  }) async {
    var repaired = false;
    final deltaMsgId = message.deltaMsgId;
    if (deltaMsgId != null &&
        (entry.deltaMsgId != deltaMsgId ||
            entry.deltaAccountId != message.deltaAccountId)) {
      await (update(messageCollectionMemberships)..where(
            (tbl) =>
                tbl.collectionId.equals(entry.collectionId) &
                tbl.chatId.equals(entry.chatId) &
                tbl.messageReferenceId.equals(entry.messageReferenceId),
          ))
          .write(
            MessageCollectionMembershipsCompanion(
              deltaAccountId: Value(message.deltaAccountId),
              deltaMsgId: Value(deltaMsgId),
            ),
          );
      repaired = true;
    }
    return await _normalizeEmailMembershipIdentity(
          entry: entry,
          message: message,
        ) ||
        repaired;
  }

  Future<void> repairGeneratedEmailAttachmentCaptionBodies() async {
    final candidates =
        await (select(messages)..where(
              (tbl) =>
                  tbl.fileMetadataID.isNotNull() &
                  tbl.pseudoMessageData.isNotNull(),
            ))
            .get();
    final chatJids = <String>{};
    for (final message in candidates) {
      if (!message.isEmailBacked) {
        continue;
      }
      if (!message.hasGeneratedEmailAttachmentCaption) {
        continue;
      }
      await (update(messages)..where(
            (tbl) =>
                (tbl.chatId.equals(message.chatId) &
                tbl.stanzaID.equals(message.stanzaID)),
          ))
          .write(
            MessagesCompanion(
              pseudoMessageData: Value(
                _pseudoMessageDataWithoutGeneratedEmailAttachmentCaption(
                  message.pseudoMessageData,
                ),
              ),
            ),
          );
      chatJids.add(message.chatId);
    }
    for (final chatId in chatJids) {
      await repairChatSummaryFromMessages(chatId);
    }
  }

  Map<String, dynamic>?
  _pseudoMessageDataWithoutGeneratedEmailAttachmentCaption(
    Map<String, dynamic>? pseudoMessageData,
  ) {
    if (pseudoMessageData?['emailAttachmentCaption'] != true) {
      return pseudoMessageData;
    }
    final updated = Map<String, dynamic>.from(pseudoMessageData!)
      ..remove('emailAttachmentCaption');
    return updated.isEmpty ? null : updated;
  }

  @override
  Future<void> repairChatSummaryFromMessages(
    String jid, {
    bool allowEarlierTimestamp = false,
  }) async {
    final latest = chatsAccessor._previewMessage.timestamp;
    final activity = chats.lastChangeTimestamp;
    final query = selectOnly(chats).join([chatsAccessor._joinPreviewMessage])
      ..addColumns([latest, activity])
      ..where(chats.chatId.equals(jid));
    final row = await query.getSingleOrNull();
    if (row == null) return;
    final timestamp = row.read(latest);
    final previous = row.read(activity)!;
    if (timestamp == null ||
        timestamp.isAtSameMomentAs(previous) ||
        (!allowEarlierTimestamp && timestamp.isBefore(previous))) {
      return;
    }
    await (update(chats)..where((row) => row.chatId.equals(jid))).write(
      ChatsCompanion(lastChangeTimestamp: Value(timestamp)),
    );
  }

  @override
  Future<void> clearChatsEmailFromAddress(String address) async {
    final normalizedAddress = _normalizeEmail(address);
    if (normalizedAddress.isEmpty) {
      return;
    }
    final query = update(chats)
      ..where((tbl) => tbl.emailFromAddress.equals(normalizedAddress));
    const clearedEmailFromAddress = ChatsCompanion(
      emailFromAddress: Value<String?>(null),
    );
    await query.write(clearedEmailFromAddress);
  }

  @override
  Stream<Chat?> watchChat(String jid) {
    return chatsAccessor.watchOne(jid);
  }

  @override
  Future<Chat?> openChat(String jid) async {
    final normalizedJid = jid.trim();
    final closed = await transaction(() async {
      final closed = await closeChat();
      final existing = await getChat(normalizedJid);
      if (existing == null) {
        throw StateError('Cannot open missing chat $normalizedJid.');
      }
      await (update(
        chats,
      )..where((row) => row.chatId.equals(normalizedJid))).write(
        ChatsCompanion(
          open: const Value(true),
          unreadCount: Value(
            existing.defaultTransport.isEmail ? existing.unreadCount : 0,
          ),
          chatState: const Value(mox.ChatState.active),
        ),
      );
      return closed;
    });
    try {
      await repairChatSummaryFromMessages(normalizedJid);
    } on Exception catch (error, stackTrace) {
      _log.fine(
        'Chat summary repair failed while opening chat.',
        error,
        stackTrace,
      );
    }
    return closed;
  }

  @override
  Future<Chat?> closeChat() async =>
      (await chatsAccessor.closeOpen()).map(_sessionChat).firstOrNull;

  @override
  Future<void> markChatFavorited({
    required String jid,
    required bool favorited,
  }) async {
    _log.info('Updating chat favorite state');
    await (update(chats)..where((chats) => chats.chatId.equals(jid))).write(
      ChatsCompanion(favorited: Value(favorited)),
    );
  }

  @override
  Future<Chat?> markChatArchived({
    required String jid,
    required bool archived,
  }) async {
    _log.info('Updating chat archived state');
    return transaction(() async {
      final chat = await chatsAccessor.selectOne(jid);
      if (chat == null) {
        return null;
      }
      return _transitionChatArchive(chat: chat, archived: archived);
    });
  }

  @override
  Future<void> markChatHidden({
    required String jid,
    required bool hidden,
  }) async {
    _log.info('Updating chat hidden state');
    await (update(chats)..where((chats) => chats.chatId.equals(jid))).write(
      ChatsCompanion(hidden: Value(hidden)),
    );
  }

  @override
  Future<void> markChatSpam({
    required String jid,
    required bool spam,
    DateTime? spamUpdatedAt,
  }) async {
    final resolvedUpdatedAt = spam
        ? (spamUpdatedAt ?? DateTime.timestamp())
        : null;
    await (update(chats)..where((tbl) => tbl.chatId.equals(jid))).write(
      ChatsCompanion(
        spam: Value(spam),
        spamUpdatedAt: Value(resolvedUpdatedAt),
      ),
    );
  }

  @override
  Future<void> markEmailChatsSpam({
    required String address,
    required bool spam,
    DateTime? spamUpdatedAt,
  }) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return;
    }
    final resolvedUpdatedAt = spam
        ? (spamUpdatedAt ?? DateTime.timestamp())
        : null;
    await (update(chats)..where(
          (tbl) =>
              (tbl.transport.equals(MessageTransport.email.index) |
                  tbl.deltaChatId.isNotNull() |
                  tbl.emailAddress.isNotNull() |
                  tbl.emailFromAddress.isNotNull()) &
              tbl.accountJid.equals(principalAccountJid) &
              tbl.peerJid.equals(normalized),
        ))
        .write(
          ChatsCompanion(
            spam: Value(spam),
            spamUpdatedAt: Value(resolvedUpdatedAt),
          ),
        );
  }

  @override
  Future<void> updateChatAvatar({
    required String jid,
    required String? avatarPath,
    required String? avatarHash,
  }) async {
    await (update(chats)
          ..where((tbl) => tbl.chatId.equals(jid) | tbl.contactJid.equals(jid)))
        .write(
          ChatsCompanion(
            avatarPath: Value(await _storedFileValue(avatarPath)),
            avatarHash: Value(avatarHash),
          ),
        );
  }

  @override
  Future<void> clearAvatarReferencesForPath({required String path}) async {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty) return;

    await transaction(() async {
      await (update(roster)..where(
            (tbl) => tbl.avatarPath.isIn(_fileStorageAliases(normalizedPath)),
          ))
          .write(
            const RosterCompanion(
              avatarPath: Value<String?>(null),
              avatarHash: Value<String?>(null),
            ),
          );
      await (update(roster)..where(
            (tbl) =>
                tbl.contactAvatarPath.isIn(_fileStorageAliases(normalizedPath)),
          ))
          .write(
            const RosterCompanion(contactAvatarPath: Value<String?>(null)),
          );
      await (update(chats)..where(
            (tbl) => tbl.avatarPath.isIn(_fileStorageAliases(normalizedPath)),
          ))
          .write(
            const ChatsCompanion(
              avatarPath: Value<String?>(null),
              avatarHash: Value<String?>(null),
            ),
          );
      await (update(chats)..where(
            (tbl) =>
                tbl.contactAvatarPath.isIn(_fileStorageAliases(normalizedPath)),
          ))
          .write(
            const ChatsCompanion(
              contactAvatarPath: Value<String?>(null),
              contactAvatarHash: Value<String?>(null),
            ),
          );
    });
  }

  @override
  Future<void> replaceAvatarReferencesForPath({
    required String oldPath,
    required String newPath,
  }) async {
    final normalizedOldPath = oldPath.trim();
    final normalizedNewPath = (await _storedFileValue(newPath.trim()))!;
    if (normalizedOldPath.isEmpty || normalizedNewPath.isEmpty) return;
    if (normalizedOldPath == normalizedNewPath) return;

    await transaction(() async {
      await (update(roster)..where(
            (tbl) =>
                tbl.avatarPath.isIn(_fileStorageAliases(normalizedOldPath)),
          ))
          .write(RosterCompanion(avatarPath: Value(normalizedNewPath)));
      await (update(roster)..where(
            (tbl) => tbl.contactAvatarPath.isIn(
              _fileStorageAliases(normalizedOldPath),
            ),
          ))
          .write(RosterCompanion(contactAvatarPath: Value(normalizedNewPath)));
      await (update(chats)..where(
            (tbl) =>
                tbl.avatarPath.isIn(_fileStorageAliases(normalizedOldPath)),
          ))
          .write(ChatsCompanion(avatarPath: Value(normalizedNewPath)));
      await (update(chats)..where(
            (tbl) => tbl.contactAvatarPath.isIn(
              _fileStorageAliases(normalizedOldPath),
            ),
          ))
          .write(ChatsCompanion(contactAvatarPath: Value(normalizedNewPath)));
    });
  }

  @override
  Future<void> updateChatState({
    required String chatId,
    required mox.ChatState state,
  }) async {
    _log.info('Updating chat state');
    await chatsAccessor.updateOne(
      ChatsCompanion(chatId: Value(chatId), chatState: Value(state)),
    );
  }

  @override
  Future<void> updateChatAlert({
    required String chatId,
    required String? alert,
  }) async {
    _log.info('Updating chat alert');
    await chatsAccessor.updateOne(
      ChatsCompanion(chatId: Value(chatId), alert: Value(alert)),
    );
  }

  @override
  Future<void> updateChatEncryption({
    required String chatId,
    required EncryptionProtocol protocol,
  }) async {
    _log.info('Updating chat encryption protocol');
    await chatsAccessor.updateOne(
      ChatsCompanion(
        chatId: Value(chatId),
        encryptionProtocol: Value(protocol),
      ),
    );
  }

  @override
  Future<void> removeChat(String jid) {
    return chatsAccessor.deleteOne(jid);
  }

  Future<void> _markRosterRoom(Chat room) async {
    final account = room.accountJid;
    final peer = room.peerJid;
    if (account == null || peer == null) return;
    final key = RosterItem.addressKeyFor(peer);
    if (account == principalAccountJid) {
      await (update(roster)..where((row) => row.addressKey.equals(key))).write(
        const RosterCompanion(isRoom: Value(true)),
      );
    } else {
      await (update(linkedXmppRosterEntries)..where(
            (row) =>
                row.principalJid.equals(principalAccountJid) &
                row.accountJid.equals(account) &
                _linkedRosterPeerMatches(Variable(key)),
          ))
          .write(const LinkedXmppRosterEntriesCompanion(isRoom: Value(true)));
    }
  }

  @override
  Future<bool> hasRosterRoom({
    required String accountJid,
    required String peerJid,
  }) async {
    final peer = validatedRosterAddress(peerJid);
    if (peer == null) return false;
    if (accountJid == principalAccountJid) {
      return (await getRosterItem(peer))?.isRoom == true;
    }
    return await (select(linkedXmppRosterEntries)..where(
              (row) =>
                  row.principalJid.equals(principalAccountJid) &
                  row.accountJid.equals(accountJid) &
                  row.isRoom.equals(true) &
                  _linkedRosterPeerMatches(Variable(peer)),
            ))
            .getSingleOrNull() !=
        null;
  }

  Future<bool Function(String)> _rosterRoomLookup(String accountJid) async {
    final rooms = selectOnly(chats)
      ..addColumns([chats.peerJid])
      ..where(
        chats.accountJid.equals(accountJid) &
            chats.type.equalsValue(ChatType.groupChat) &
            chats.transport.equalsValue(MessageTransport.xmpp) &
            chats.peerJid.isNotNull(),
      );
    final peers = (await rooms.map((row) => row.read(chats.peerJid)!).get())
        .toSet();
    return (peer) =>
        peers.contains(RosterItem.addressKeyFor(peer)) ||
        isXmppMucServiceAddress(peer, accountJid: accountJid);
  }

  SimpleSelectStatement<$RosterTable, RosterItem> _rosterContacts() =>
      select(roster)..where((row) => row.isRoom.equals(false));

  @override
  Future<RosterItem?> getRosterContact(String jid) =>
      (_rosterContacts()..where(
            (row) => row.addressKey.equals(RosterItem.addressKeyFor(jid)),
          ))
          .getSingleOrNull();

  @override
  Stream<List<RosterItem>> watchRoster({
    required int start,
    required int end,
  }) => _rosterContacts().watch().distinct(listEquals);

  @override
  Future<List<RosterItem>> getRosterContacts() => _rosterContacts().get();

  @override
  Future<List<RosterItem>> getRoster() async {
    _log.info('Loading roster from database...');
    return await rosterAccessor.selectAll();
  }

  @override
  Future<RosterItem?> getRosterItem(String jid) async {
    return rosterAccessor.selectOne(jid);
  }

  @override
  Future<List<LinkedXmppRosterEntry>> getLinkedXmppRoster(String accountJid) =>
      (select(linkedXmppRosterEntries)..where(
            (row) =>
                row.principalJid.equals(principalAccountJid) &
                row.accountJid.equals(accountJid),
          ))
          .get();

  @override
  Future<void> applyLinkedXmppRoster(
    String accountJid,
    List<mox.XmppRosterItem> items, {
    required bool full,
  }) => transaction(() async {
    if (await getLinkedXmppAccount(
          principalJid: principalAccountJid,
          accountJid: accountJid,
        ) ==
        null) {
      return;
    }
    final previous = {
      for (final row in await getLinkedXmppRoster(accountJid))
        RosterItem.addressKeyFor(row.peerJid): row,
    };
    final obsolete = <String>{
      if (full)
        for (final row in previous.values) row.peerJid,
    };
    final isRoom = await _rosterRoomLookup(accountJid);
    final updated = <String, LinkedXmppRosterEntry>{};
    for (final item in items) {
      final peer = validatedRosterAddress(item.jid);
      if (peer == null) continue;
      final key = RosterItem.addressKeyFor(peer);
      if (sameNormalizedAddressValue(key, accountJid)) continue;
      final existing = previous[key];
      if (existing != null && existing.peerJid != peer) {
        obsolete.add(existing.peerJid);
      }
      if (item.subscription == 'remove') {
        updated.remove(key);
        obsolete.add(peer);
        continue;
      }
      obsolete.remove(peer);
      updated[key] = LinkedXmppRosterEntry(
        principalJid: principalAccountJid,
        accountJid: accountJid,
        peerJid: peer,
        title: item.name?.trim() ?? '',
        subscription: item.subscription,
        addedAt: existing?.addedAt ?? DateTime.timestamp(),
        isRoom: existing?.isRoom == true || isRoom(peer),
      );
    }
    await batch((batch) {
      for (final block in _chunked(obsolete.toList(), batchSize: 900)) {
        batch.deleteWhere(
          linkedXmppRosterEntries,
          (row) =>
              row.principalJid.equals(principalAccountJid) &
              row.accountJid.equals(accountJid) &
              row.peerJid.isIn(block),
        );
      }
      for (final item in updated.values) {
        batch.insert(
          linkedXmppRosterEntries,
          item,
          mode: InsertMode.insertOrReplace,
        );
      }
    });
    await _markDirectChatsXmppCapable([
      for (final item in updated.values)
        if (!item.isRoom) item.peerJid,
    ], accountJid: accountJid);
    await _clearGrantedInvites(accountJid, [
      for (final item in updated.values)
        if (Subscription.fromString(item.subscription).grantsPresence)
          item.peerJid,
    ]);
  });

  Future<void> _openRosterContactChat(RosterItem item) async {
    await ensureXmppChat(
      accountJid: principalAccountJid,
      peerJid: item.jid,
      lastChangeTimestamp: Chat.emptyActivityTimestamp,
    );
  }

  Future<void> _ensureRosterContactChat(RosterItem item) async {
    final peerJid = _normalizeXmppAccountJid(item.jid);
    if (await isConversationDeleted(
          accountJid: principalAccountJid,
          peerJid: peerJid,
        ) &&
        await getDirectChat(
              accountJid: principalAccountJid,
              peerJid: peerJid,
            ) ==
            null) {
      return;
    }
    final chat = await ensureXmppChat(
      accountJid: principalAccountJid,
      peerJid: peerJid,
      lastChangeTimestamp: Chat.emptyActivityTimestamp,
    );
    if (chat.provisional) {
      await updateChat(
        chatId: chat.chatId,
        changes: const ChatsCompanion(provisional: Value(false)),
      );
    }
  }

  @override
  Future<mox.RosterUpdatedEvent> applyServerRoster(
    List<mox.XmppRosterItem> items, {
    required bool full,
  }) => transaction(() async {
    final previous = <String, RosterItem>{};
    if (full) {
      for (final item in await getRoster()) {
        previous[RosterItem.addressKeyFor(item.jid)] = item;
      }
    } else {
      for (final item in items) {
        final stored = await rosterAccessor.selectOne(item.jid);
        if (stored != null) {
          previous[RosterItem.addressKeyFor(item.jid)] = stored;
        }
      }
    }
    final added = <mox.XmppRosterItem>[];
    final modified = <mox.XmppRosterItem>[];
    final changed = <RosterItem>[];
    final directPeers = <String>[];
    final isRoom = await _rosterRoomLookup(principalAccountJid);
    for (final item in items) {
      if (item.subscription == 'remove') continue;
      final key = RosterItem.addressKeyFor(item.jid);
      final old = previous.remove(key);
      if (old == null) {
        added.add(item);
      } else {
        modified.add(item);
      }
      final next = RosterItem.fromMox(item).copyWith(
        addedAt: old == null ? DateTime.timestamp() : old.addedAt,
        isRoom: old?.isRoom == true || isRoom(item.jid),
      );
      changed.add(next);
      if (next.isRoom) continue;
      await _ensureRosterContactChat(next);
      directPeers.add(next.jid);
    }
    await batch((batch) {
      for (final item in changed) {
        batch.insert(
          roster,
          item,
          onConflict: DoUpdate(
            (_) => RosterCompanion(
              jid: Value(item.jid),
              isRoom: Value(item.isRoom),
              title: Value(item.title),
              subscription: Value(item.subscription),
              ask: Value(item.ask),
            ),
          ),
        );
      }
      for (final key in previous.keys) {
        batch.deleteWhere(roster, (row) => row.addressKey.equals(key));
      }
    });
    await _markDirectChatsXmppCapable(
      directPeers,
      accountJid: principalAccountJid,
    );
    await _clearPrincipalGrantedInvites(changed);
    return mox.RosterUpdatedEvent(
      [for (final item in previous.values) item.jid],
      modified,
      added,
    );
  });

  @override
  Future<void> setRosterContactName(String jid, String title) =>
      transaction(() async {
        final key = RosterItem.addressKeyFor(jid);
        final count =
            await (update(roster)..where((row) => row.addressKey.equals(key)))
                .write(RosterCompanion(title: Value(title)));
        if (count == 0) return;
        await (update(chats)..where(
              (row) => _principalRosterChat(row) & row.peerJid.equals(key),
            ))
            .write(const ChatsCompanion(contactDisplayName: Value(null)));
      });

  @override
  Future<void> saveRosterItem(RosterItem item) => _writeRosterItems(
    [item],
    ensureContact: _openRosterContactChat,
    writeSingle: rosterAccessor.insertOrUpdateOne,
  );

  @override
  Future<void> saveRosterItemOnly(RosterItem item) => _writeRosterItems(
    [item],
    ensureContact: _ensureRosterContactChat,
    writeSingle: rosterAccessor.insertOrUpdateOne,
  );

  @override
  Future<void> saveRosterItemsOnly(List<RosterItem> items) =>
      _writeRosterItems(items, ensureContact: _ensureRosterContactChat);

  @override
  Future<void> saveRosterItems(List<RosterItem> items) =>
      _writeRosterItems(items, ensureContact: _openRosterContactChat);

  @override
  Future<void> updateRosterItem(RosterItem item) =>
      _writeRosterItems([item], writeSingle: rosterAccessor.updateOne);

  @override
  Future<void> updateRosterItems(List<RosterItem> items) =>
      _writeRosterItems(items);

  Future<void> _writeRosterItems(
    List<RosterItem> items, {
    Future<void> Function(RosterItem)? ensureContact,
    Future<void> Function(RosterItem)? writeSingle,
  }) async {
    if (items.isEmpty) return;
    await transaction(() async {
      final isRoom = await _rosterRoomLookup(principalAccountJid);
      final existingRooms =
          await (selectOnly(roster)
                ..addColumns([roster.addressKey])
                ..where(roster.isRoom.equals(true)))
              .map((row) => row.read(roster.addressKey)!)
              .get();
      final cachedRooms = existingRooms.toSet();
      final stored = <RosterItem>[];
      final direct = <String>[];
      for (final item in items) {
        final room =
            item.isRoom ||
            isRoom(item.jid) ||
            cachedRooms.contains(RosterItem.addressKeyFor(item.jid));
        if (!room) {
          await ensureContact?.call(item);
          direct.add(item.jid);
        }
        stored.add(await _storedRosterFiles(item.copyWith(isRoom: room)));
      }
      if (writeSingle != null) {
        await writeSingle(stored.single);
      } else {
        await batch((batch) {
          batch.insertAll(roster, stored, mode: InsertMode.insertOrReplace);
        });
      }
      await _markDirectChatsXmppCapable(
        direct,
        accountJid: principalAccountJid,
      );
      await _clearPrincipalGrantedInvites(stored);
    });
  }

  @override
  Future<void> removeRosterItem(String jid) => rosterAccessor.deleteOne(jid);

  @override
  Future<void> removeRosterItems(List<String> jids) => transaction(() async {
    for (final jid in jids) {
      await rosterAccessor.deleteOne(jid);
    }
  });

  @override
  Future<void> updatePresence({
    required String jid,
    required Presence presence,
    String? status,
  }) async {
    _log.info('Updating presence');
    await rosterAccessor.updateOne(
      RosterCompanion(
        addressKey: Value(RosterItem.addressKeyFor(jid)),
        presence: Value(presence),
        status: Value(status),
      ),
    );
  }

  @override
  Future<void> updateRosterSubscription({
    required String jid,
    required Subscription subscription,
  }) async {
    _log.info('Updating roster subscription');
    await rosterAccessor.updateOne(
      RosterCompanion(
        addressKey: Value(RosterItem.addressKeyFor(jid)),
        subscription: Value(subscription),
      ),
    );
  }

  @override
  Future<void> updateRosterAsk({required String jid, Ask? ask}) async {
    _log.info('Updating roster ask state');
    await rosterAccessor.updateOne(
      RosterCompanion(
        addressKey: Value(RosterItem.addressKeyFor(jid)),
        ask: Value(ask),
      ),
    );
  }

  @override
  Future<void> updateRosterAvatar({
    required String jid,
    required String? avatarPath,
    required String? avatarHash,
  }) async {
    await rosterAccessor.updateOne(
      RosterCompanion(
        addressKey: Value(RosterItem.addressKeyFor(jid)),
        avatarPath: Value(await _storedFileValue(avatarPath)),
        avatarHash: Value(avatarHash),
      ),
    );
  }

  @override
  Future<void> markSubscriptionBoth(String jid) async {
    _log.info('Marking roster subscription as mutual');
    await transaction(() async {
      await rosterAccessor.updateOne(
        RosterCompanion(
          addressKey: Value(RosterItem.addressKeyFor(jid)),
          subscription: const Value(Subscription.both),
        ),
      );
      await _clearGrantedInvites(principalAccountJid, [jid]);
    });
  }

  @override
  Stream<List<Invite>> watchInvites({required int start, required int end}) {
    _log.info('Loading invites from database...');
    return invitesAccessor.watchAll();
  }

  @override
  Future<List<Invite>> getInvites({
    required int start,
    required int end,
  }) async {
    return await invitesAccessor.selectAll();
  }

  @override
  Future<void> saveRosterSubscriptionRequest({
    required String accountJid,
    required String requesterJid,
  }) async {
    final peer = validatedBareAddress(requesterJid);
    if (peer == null ||
        sameBareAddress(peer, accountJid) ||
        validatedBareAddress(accountJid) != accountJid) {
      return;
    }
    final title = addressDisplayLabel(peer);
    if (title == null) return;
    await saveInvite(Invite(accountJid: accountJid, jid: peer, title: title));
  }

  @override
  Future<void> saveInvite(Invite invite) => transaction(() async {
    final peer = _normalizeXmppAccountJid(invite.jid);
    if (invite.accountJid == principalAccountJid) {
      final item = await getRosterItem(peer);
      if (item?.subscription.grantsPresence == true ||
          await isJidBlocked(peer)) {
        return;
      }
    } else {
      final account = await getLinkedXmppAccount(
        principalJid: principalAccountJid,
        accountJid: invite.accountJid,
      );
      if (account?.enabled != true ||
          await isLinkedXmppPeerBlocked(invite.accountJid, peer)) {
        return;
      }
      final roster = await getLinkedXmppRoster(invite.accountJid);
      final rosterItem = roster
          .where((item) => sameBareAddress(item.peerJid, peer))
          .firstOrNull;
      if (rosterItem != null &&
          Subscription.fromString(rosterItem.subscription).grantsPresence) {
        return;
      }
    }
    await invitesAccessor.insertOne(invite.copyWith(jid: peer));
  });

  @override
  Future<Invite?> getInvite({
    required String accountJid,
    required String jid,
  }) => invitesAccessor.selectOne((accountJid, _normalizeXmppAccountJid(jid)));

  @override
  Future<void> deleteInvite({
    required String accountJid,
    required String jid,
  }) => invitesAccessor.deleteOne((accountJid, _normalizeXmppAccountJid(jid)));

  Future<void> _clearPrincipalGrantedInvites(List<RosterItem> items) =>
      _clearGrantedInvites(principalAccountJid, [
        for (final item in items)
          if (item.subscription.grantsPresence) item.jid,
      ]);

  Future<void> _clearGrantedInvites(
    String accountJid,
    List<String> jids,
  ) async {
    final peers = jids.map(_normalizeXmppAccountJid).toList(growable: false);
    for (final group in _chunked(peers, batchSize: 900)) {
      await (delete(invites)..where(
            (row) => row.accountJid.equals(accountJid) & row.jid.isIn(group),
          ))
          .go();
    }
  }

  @override
  Stream<List<BlocklistData>> watchBlocklist({
    required int start,
    required int end,
  }) {
    return blocklistAccessor.watchAll();
  }

  @override
  Future<List<BlocklistData>> getBlocklist({
    required int start,
    required int end,
  }) {
    return blocklistAccessor.selectAll();
  }

  @override
  Stream<List<XmppPeerBlock>> watchAccountBlocklist() =>
      customSelect(
            'SELECT ? AS account_jid, jid, blocked_at FROM blocklist '
            'UNION ALL SELECT account_jid, jid, blocked_at FROM linked_xmpp_blocks '
            'WHERE principal_jid = ?',
            variables: [
              Variable<String>(principalAccountJid),
              Variable<String>(principalAccountJid),
            ],
            readsFrom: {blocklist, linkedXmppBlocks, linkedXmppAccounts},
          )
          .map(
            (row) => XmppPeerBlock(
              accountJid: row.read<String>('account_jid'),
              jid: row.read<String>('jid'),
              blockedAt: row.read<DateTime>('blocked_at'),
            ),
          )
          .watch();

  @override
  Future<bool> isLinkedXmppPeerBlocked(
    String accountJid,
    String peerJid,
  ) async =>
      (await (select(linkedXmppBlocks)
            ..where(
              (row) =>
                  row.principalJid.equals(principalAccountJid) &
                  row.accountJid.equals(accountJid) &
                  row.jid.isIn(matchingXmppBlockRules(peerJid)),
            )
            ..limit(1))
          .getSingleOrNull()) !=
      null;

  @override
  Future<void> replaceLinkedXmppBlocks(String accountJid, Set<String> jids) =>
      transaction(() async {
        if (await getLinkedXmppAccount(
              principalJid: principalAccountJid,
              accountJid: accountJid,
            ) ==
            null) {
          return;
        }
        final existing =
            (await (select(linkedXmppBlocks)..where(
                      (row) =>
                          row.principalJid.equals(principalAccountJid) &
                          row.accountJid.equals(accountJid),
                    ))
                    .get())
                .map((row) => row.jid)
                .toSet();
        final removed = existing.difference(jids);
        await batch((batch) {
          for (final group in _chunked(removed.toList(), batchSize: 900)) {
            batch.deleteWhere(
              linkedXmppBlocks,
              (row) =>
                  row.principalJid.equals(principalAccountJid) &
                  row.accountJid.equals(accountJid) &
                  row.jid.isIn(group),
            );
          }
          for (final jid in jids.difference(existing)) {
            batch.insert(
              linkedXmppBlocks,
              LinkedXmppBlocksCompanion.insert(
                principalJid: principalAccountJid,
                accountJid: accountJid,
                jid: jid,
              ),
            );
          }
        });
      });

  @override
  Future<bool> isJidBlocked(String jid) async {
    final normalized = _normalizeBlocklistJid(jid);
    if (normalized == null) {
      return false;
    }
    return (await (select(blocklist)
              ..where(
                (entry) => entry.jid.isIn(matchingXmppBlockRules(normalized)),
              )
              ..limit(1))
            .getSingleOrNull()) !=
        null;
  }

  @override
  Future<void> blockJid(String jid) async {
    _log.info('Adding to blocklist');
    final normalized = _normalizeBlocklistJid(jid);
    if (normalized == null) {
      return;
    }
    await blocklistAccessor.insertOne(
      BlocklistCompanion.insert(
        jid: normalized,
        blockedAt: Value(DateTime.timestamp().toUtc()),
      ),
    );
  }

  @override
  Future<void> blockJids(List<String> jids) async {
    final normalizedJids = <String>{};
    for (final jid in jids) {
      final normalized = _normalizeBlocklistJid(jid);
      if (normalized != null) {
        normalizedJids.add(normalized);
      }
    }
    if (normalizedJids.isEmpty) {
      return;
    }
    await transaction(() async {
      for (final jid in normalizedJids) {
        _log.info('Adding to blocklist');
        await blocklistAccessor.insertOne(
          BlocklistCompanion.insert(
            jid: jid,
            blockedAt: Value(DateTime.timestamp().toUtc()),
          ),
        );
      }
    });
  }

  @override
  Future<void> unblockJid(String jid) async {
    _log.info('Removing from blocklist');
    final normalized = _normalizeBlocklistJid(jid);
    if (normalized == null) {
      return;
    }
    await blocklistAccessor.deleteOne(normalized);
  }

  @override
  Future<void> unblockJids(List<String> jids) async {
    final normalizedJids = <String>{};
    for (final jid in jids) {
      final normalized = _normalizeBlocklistJid(jid);
      if (normalized != null) {
        normalizedJids.add(normalized);
      }
    }
    if (normalizedJids.isEmpty) {
      return;
    }
    await transaction(() async {
      for (final jid in normalizedJids) {
        _log.info('Removing from blocklist');
        await blocklistAccessor.deleteOne(jid);
      }
    });
  }

  Future<Set<String>> _canonicalizeBlocklistKeys() async {
    final entries = await blocklistAccessor.selectAll();
    final earliest = <String, DateTime>{};
    final replacements = <String>{};
    final obsoleteKeys = <String>[];
    for (final entry in entries) {
      final key = _normalizeBlocklistJid(entry.jid);
      if (key == null) continue;
      final previous = earliest[key];
      if (previous == null || entry.blockedAt.isBefore(previous)) {
        earliest[key] = entry.blockedAt;
      }
      if (entry.jid != key) {
        replacements.add(key);
        obsoleteKeys.add(entry.jid);
      }
    }
    if (obsoleteKeys.isNotEmpty) {
      await batch((batch) {
        for (final key in replacements) {
          batch.insert(
            blocklist,
            BlocklistCompanion.insert(
              jid: key,
              blockedAt: Value(earliest[key]!),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
        for (final keys in _chunked(obsoleteKeys, batchSize: 900)) {
          batch.deleteWhere(blocklist, (row) => row.jid.isIn(keys));
        }
      });
    }
    return earliest.keys.toSet();
  }

  @override
  Future<void> replaceBlocklist(List<String> blocks) async {
    _log.info('Replacing blocklist...');
    final normalizedBlocks = <String>{};
    for (final blocked in blocks) {
      final normalized = _normalizeBlocklistJid(blocked);
      if (normalized != null) {
        normalizedBlocks.add(normalized);
      }
    }
    await transaction(() async {
      final existingKeys = await _canonicalizeBlocklistKeys();
      final toDelete = existingKeys.difference(normalizedBlocks).toList();
      if (toDelete.isNotEmpty) {
        for (final batch in _chunked(toDelete, batchSize: 900)) {
          await (delete(blocklist)..where((tbl) => tbl.jid.isIn(batch))).go();
        }
      }
      final toInsert = normalizedBlocks.difference(existingKeys);
      for (final blocked in toInsert) {
        await blocklistAccessor.insertOne(
          BlocklistCompanion.insert(jid: blocked),
        );
      }
    });
  }

  @override
  Future<void> deleteBlocklist() async {
    _log.info('Deleting blocklist...');
    await blocklistAccessor.deleteAll();
  }

  @override
  Stream<List<Contact>> watchSavedEmailContacts() =>
      contactsAccessor.watchAll();

  @override
  Future<List<Contact>> getSavedEmailContacts() => contactsAccessor.selectAll();

  @override
  Future<void> replaceContacts(Iterable<Contact> contacts) async {
    await transaction(() async {
      final existing = await select(this.contacts).get();
      final existingById = <String, String>{
        for (final entry in existing)
          if (entry.nativeID != null && entry.nativeID!.isNotEmpty)
            entry.nativeID!: entry.jid,
      };
      final existingDisplayNamesById = <String, String?>{
        for (final entry in existing)
          if (entry.nativeID != null && entry.nativeID!.isNotEmpty)
            entry.nativeID!: entry.providedDisplayName?.trim(),
      };
      final contactsByNativeId = <String, Contact>{
        for (final entry in contacts)
          if (entry.nativeID?.trim().isNotEmpty == true)
            entry.nativeID!.trim(): entry,
      };
      final toDelete = existingById.keys
          .where((id) => !contactsByNativeId.containsKey(id))
          .toList();
      if (toDelete.isNotEmpty) {
        for (final batch in _chunked(toDelete, batchSize: 900)) {
          await (delete(
            this.contacts,
          )..where((tbl) => tbl.nativeID.isIn(batch))).go();
        }
      }
      final upserts = <ContactsCompanion>[];
      for (final entry in contactsByNativeId.entries) {
        final value = entry.value;
        final existingJid = existingById[entry.key];
        final nextAddress = value.resolvedAddress;
        if (nextAddress == null || nextAddress.isEmpty) {
          continue;
        }
        final nextDisplayName = value.providedDisplayName?.trim();
        if (existingJid == nextAddress &&
            existingDisplayNamesById[entry.key] == nextDisplayName) {
          continue;
        }
        upserts.add(
          ContactsCompanion.insert(
            nativeID: entry.key,
            jid: nextAddress,
            displayName: Value(nextDisplayName),
          ),
        );
      }
      if (upserts.isNotEmpty) {
        await batch((batch) {
          batch.insertAll(
            this.contacts,
            upserts,
            mode: InsertMode.insertOrReplace,
          );
        });
      }
    });
  }

  @override
  Stream<List<ContactDirectoryEntry>> watchContactDirectoryEntries({
    Iterable<String> Function(List<ContactDirectoryEntry>)? detailWindow,
  }) =>
      tableUpdates(
            TableUpdateQuery.onAllTables([
              roster,
              linkedXmppRosterEntries,
              contacts,
              privateContactRecords,
              privateContactDetailFields,
              chats,
              messages,
            ]),
          )
          .startWith(const <TableUpdate>{})
          .asyncMapSample(
            (_) => getContactDirectoryEntries(detailWindow: detailWindow),
          )
          .distinct(listEquals);

  @override
  Future<List<ContactDirectoryEntry>> getContactDirectoryEntries({
    Iterable<String> Function(List<ContactDirectoryEntry>)? detailWindow,
  }) async {
    final activity = await _contactDirectoryActivity();
    final linkedRoster =
        await (select(linkedXmppRosterEntries)..where(
              (row) =>
                  row.principalJid.equals(principalAccountJid) &
                  row.isRoom.equals(false),
            ))
            .get();
    final fieldAddresses = detailWindow == null
        ? const <String>{}
        : (await (selectOnly(privateContactDetailFields, distinct: true)
                    ..addColumns([privateContactDetailFields.addressKey])
                    ..where(privateContactDetailFields.active.equals(true)))
                  .get())
              .map((row) => row.read(privateContactDetailFields.addressKey)!)
              .toSet();
    final entries = _mergeContactDirectoryEntries(
      principalAccountJid,
      await getRosterContacts(),
      await contactsAccessor.selectAll(),
      await getPrivateContactRecords(),
      detailWindow == null
          ? await _getPrivateContactDetailFieldsByAddress()
          : const {},
      fieldAddresses,
      await (select(chats)
            ..where((entry) => entry.provisional.equals(false))
            ..orderBy([
              (entry) => OrderingTerm.desc(entry.lastChangeTimestamp),
              (entry) => OrderingTerm.asc(entry.chatId),
            ]))
          .get(),
      linkedRoster,
      activity,
    );
    if (detailWindow == null || fieldAddresses.isEmpty) return entries;
    final selected = detailWindow(entries).toSet().intersection(fieldAddresses);
    if (selected.isEmpty) return entries;
    final fields = await _getPrivateContactDetailFieldsByAddress(
      addresses: selected,
    );
    return List.unmodifiable([
      for (final entry in entries)
        if (fields[entry.address] case final values?
            when entry.linkedAccountJid == null)
          entry.copyWith(
            details: values
                .map(_contactDetailFieldEntry)
                .toList(growable: false),
          )
        else
          entry,
    ]);
  }

  Future<Map<(String, String, MessageTransport), DateTime>>
  _contactDirectoryActivity() async {
    final latest = CustomExpression<DateTime>('''
      (SELECT timestamp FROM messages
       WHERE messages.chat_jid = chats.jid
         AND pseudo_message_type IS NULL AND retracted = 0
       ORDER BY ${Messages.timestampMicrosSql} DESC LIMIT 1)
    ''');
    final query = selectOnly(chats)
      ..addColumns([chats.accountJid, chats.peerJid, chats.transport, latest])
      ..where(
        chats.type.equals(ChatType.chat.index) &
            chats.provisional.equals(false) &
            chats.spam.equals(false),
      );
    final result = <(String, String, MessageTransport), DateTime>{};
    for (final row in await query.get()) {
      final account = row.read(chats.accountJid);
      final peer = row.read(chats.peerJid);
      final transport = row.readWithConverter(chats.transport);
      final timestamp = row.read(latest);
      if (account != null &&
          peer != null &&
          transport != null &&
          timestamp != null) {
        final key = (account, peer, transport);
        final previous = result[key];
        if (previous == null || timestamp.isAfter(previous)) {
          result[key] = timestamp;
        }
      }
    }
    return result;
  }

  @override
  Stream<List<ContactPreference>> watchContactPreferences() {
    final query = select(privateContactRecords)
      ..where((tbl) => tbl.active.equals(true));
    return query
        .watch()
        .map(_privateContactsAsPreferences)
        .distinct(listEquals);
  }

  @override
  Future<List<ContactPreference>> getContactPreferences() async =>
      _privateContactsAsPreferences(await getPrivateContactRecords());

  @override
  Future<List<PrivateContactRecord>> getPrivateContactRecords({
    bool includeInactive = false,
  }) {
    final query = select(privateContactRecords);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    return query.get();
  }

  @override
  Future<PrivateContactRecord?> getPrivateContactRecord(String addressKey) {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return Future<PrivateContactRecord?>.value();
    }
    return (select(
      privateContactRecords,
    )..where((tbl) => tbl.addressKey.equals(key))).getSingleOrNull();
  }

  @override
  Future<List<ContactPreference>> getContactFolderRulePreferences({
    bool includeInactive = false,
  }) async {
    final entries =
        _privateContactsAsPreferences(
              await getPrivateContactRecords(includeInactive: true),
            )
            .where((entry) {
              return entry.folderCollectionId != null ||
                  entry.folderRuleUpdatedAt != null;
            })
            .toList(growable: false);
    if (includeInactive) {
      return entries;
    }
    return entries
        .where((entry) => entry.folderCollectionId?.trim().isNotEmpty == true)
        .toList(growable: false);
  }

  @override
  Stream<Map<String, String>> watchActiveContactFolderRules() {
    final query =
        selectOnly(privateContactRecords).join([
            innerJoin(
              messageCollections,
              messageCollections.id.equalsExp(
                    privateContactRecords.folderCollectionId,
                  ) &
                  messageCollections.active.equals(true),
              useColumns: false,
            ),
          ])
          ..addColumns([
            privateContactRecords.addressKey,
            privateContactRecords.folderCollectionId,
          ])
          ..where(privateContactRecords.active.equals(true));
    return query
        .watch()
        .map(
          (rows) => Map<String, String>.unmodifiable({
            for (final row in rows)
              row.read(privateContactRecords.addressKey)!: row.read(
                privateContactRecords.folderCollectionId,
              )!,
          }),
        )
        .distinct(mapEquals);
  }

  @override
  Future<Map<String, String>> getActiveContactFolderRules() async {
    final rules = <String, String>{};
    for (final record in await _activeContactFolderRuleRecords()) {
      final key = contactDirectoryAddressKey(record.addressKey);
      final collectionId = record.folderCollectionId?.trim();
      if (key.isEmpty || collectionId == null || collectionId.isEmpty) {
        continue;
      }
      rules[key] = collectionId;
    }
    return Map<String, String>.unmodifiable(rules);
  }

  Future<List<PrivateContactRecord>> _activeContactFolderRuleRecords({
    String? collectionId,
  }) async {
    final normalizedCollectionId = collectionId?.trim();
    final activeCollections = (await getMessageCollections(
      includeInactive: false,
    )).map((entry) => entry.id);
    final activeCollectionIds = activeCollections.toSet();
    if (activeCollectionIds.isEmpty) {
      return const <PrivateContactRecord>[];
    }
    final query = select(privateContactRecords)
      ..where(
        (tbl) => tbl.active.equals(true) & tbl.folderCollectionId.isNotNull(),
      );
    if (normalizedCollectionId != null && normalizedCollectionId.isNotEmpty) {
      query.where(
        (tbl) => tbl.folderCollectionId.equals(normalizedCollectionId),
      );
    }
    final records = await query.get();
    return records
        .where((record) {
          final ruleCollectionId = record.folderCollectionId?.trim();
          return ruleCollectionId != null &&
              ruleCollectionId.isNotEmpty &&
              activeCollectionIds.contains(ruleCollectionId);
        })
        .toList(growable: false);
  }

  @override
  Future<ContactPreference?> getContactPreference(String addressKey) async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return null;
    }
    final record = await getPrivateContactRecord(key);
    return record == null ? null : _privateContactAsPreference(record);
  }

  List<ContactPreference> _privateContactsAsPreferences(
    List<PrivateContactRecord> records,
  ) {
    return records.map(_privateContactAsPreference).toList(growable: false);
  }

  ContactPreference _privateContactAsPreference(PrivateContactRecord record) {
    return ContactPreference(
      addressKey: record.addressKey,
      favorited: record.active && record.favorited,
      displayNameOverride: record.active ? record.displayNameOverride : null,
      folderCollectionId: record.active ? record.folderCollectionId : null,
      folderRuleUpdatedAt: record.folderRuleUpdatedAt,
      updatedAt: record.updatedAt,
    );
  }

  bool _privateContactShouldRemainActive({
    required bool manual,
    required bool favorited,
    required String? displayNameOverride,
    required String? folderCollectionId,
  }) {
    return manual ||
        favorited ||
        _trimmedContactValue(displayNameOverride) != null ||
        _trimmedContactValue(folderCollectionId) != null;
  }

  Future<PrivateContactRecord> _writePrivateContactRecord({
    required String addressKey,
    required bool active,
    required bool manual,
    required bool favorited,
    required String? displayNameOverride,
    required String? folderCollectionId,
    required DateTime updatedAt,
    required DateTime? activeUpdatedAt,
    required DateTime? manualUpdatedAt,
    required DateTime? favoriteUpdatedAt,
    required DateTime? displayNameUpdatedAt,
    required DateTime? folderRuleUpdatedAt,
    String? sourceId,
  }) async {
    final key = contactDirectoryAddressKey(addressKey);
    final existing = await getPrivateContactRecord(key);
    final normalizedUpdatedAt = updatedAt.toUtc();
    final record = PrivateContactRecord(
      addressKey: key,
      active: active,
      manual: manual,
      favorited: favorited,
      displayNameOverride: _trimmedContactValue(displayNameOverride),
      folderCollectionId: _trimmedContactValue(folderCollectionId),
      activeUpdatedAt: activeUpdatedAt?.toUtc() ?? existing?.activeUpdatedAt,
      manualUpdatedAt: manualUpdatedAt?.toUtc() ?? existing?.manualUpdatedAt,
      favoriteUpdatedAt:
          favoriteUpdatedAt?.toUtc() ?? existing?.favoriteUpdatedAt,
      displayNameUpdatedAt:
          displayNameUpdatedAt?.toUtc() ?? existing?.displayNameUpdatedAt,
      folderRuleUpdatedAt:
          folderRuleUpdatedAt?.toUtc() ?? existing?.folderRuleUpdatedAt,
      createdAt: existing?.createdAt.toUtc() ?? normalizedUpdatedAt,
      updatedAt: normalizedUpdatedAt,
      sourceId: _trimmedContactValue(sourceId ?? existing?.sourceId),
    );
    await into(
      privateContactRecords,
    ).insertOnConflictUpdate(record.toCompanion(false));
    return record;
  }

  @override
  Future<void> setContactFavorited({
    required String addressKey,
    required bool favorited,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return;
    }
    final now = DateTime.timestamp().toUtc();
    final existing = await getPrivateContactRecord(key);
    if (existing == null && !favorited) {
      return;
    }
    await _writePrivateContactRecord(
      addressKey: key,
      active: _privateContactShouldRemainActive(
        manual: existing?.manual ?? false,
        favorited: favorited,
        displayNameOverride: existing?.displayNameOverride,
        folderCollectionId: existing?.folderCollectionId,
      ),
      manual: existing?.manual ?? false,
      favorited: favorited,
      displayNameOverride: existing?.displayNameOverride,
      folderCollectionId: existing?.folderCollectionId,
      updatedAt: now,
      activeUpdatedAt: now,
      manualUpdatedAt: null,
      favoriteUpdatedAt: now,
      displayNameUpdatedAt: null,
      folderRuleUpdatedAt: null,
    );
  });

  @override
  Future<void> setContactDisplayNameOverride({
    required String addressKey,
    required String? displayName,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return;
    }
    final trimmed = displayName?.trim();
    final now = DateTime.timestamp().toUtc();
    final existing = await getPrivateContactRecord(key);
    if ((trimmed == null || trimmed.isEmpty) && existing == null) {
      return;
    }
    await _writePrivateContactRecord(
      addressKey: key,
      active: _privateContactShouldRemainActive(
        manual: existing?.manual ?? false,
        favorited: existing?.favorited ?? false,
        displayNameOverride: trimmed,
        folderCollectionId: existing?.folderCollectionId,
      ),
      manual: existing?.manual ?? false,
      favorited: existing?.favorited ?? false,
      displayNameOverride: trimmed,
      folderCollectionId: existing?.folderCollectionId,
      updatedAt: now,
      activeUpdatedAt: now,
      manualUpdatedAt: null,
      favoriteUpdatedAt: null,
      displayNameUpdatedAt: now,
      folderRuleUpdatedAt: null,
    );
  });

  @override
  Future<void> setContactFolderRule({
    required String addressKey,
    required String collectionId,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    final normalizedCollectionId = collectionId.trim();
    if (key.isEmpty || normalizedCollectionId.isEmpty) {
      return;
    }
    final now = DateTime.timestamp().toUtc();
    final existing = await getPrivateContactRecord(key);
    await _writePrivateContactRecord(
      addressKey: key,
      active: true,
      manual: existing?.manual ?? false,
      favorited: existing?.favorited ?? false,
      displayNameOverride: existing?.displayNameOverride,
      folderCollectionId: normalizedCollectionId,
      updatedAt: now,
      activeUpdatedAt: now,
      manualUpdatedAt: null,
      favoriteUpdatedAt: null,
      displayNameUpdatedAt: null,
      folderRuleUpdatedAt: now,
    );
  });

  @override
  Future<void> clearContactFolderRule({required String addressKey}) =>
      transaction(() async {
        final key = contactDirectoryAddressKey(addressKey);
        if (key.isEmpty) {
          return;
        }
        final existing = await getPrivateContactRecord(key);
        if (existing == null) {
          return;
        }
        final now = DateTime.timestamp().toUtc();
        await _writePrivateContactRecord(
          addressKey: key,
          active: _privateContactShouldRemainActive(
            manual: existing.manual,
            favorited: existing.favorited,
            displayNameOverride: existing.displayNameOverride,
            folderCollectionId: null,
          ),
          manual: existing.manual,
          favorited: existing.favorited,
          displayNameOverride: existing.displayNameOverride,
          folderCollectionId: null,
          updatedAt: now,
          activeUpdatedAt: now,
          manualUpdatedAt: null,
          favoriteUpdatedAt: null,
          displayNameUpdatedAt: null,
          folderRuleUpdatedAt: now,
        );
      });

  @override
  Future<void> applyContactFolderRuleMutation({
    required String addressKey,
    required String? collectionId,
    required DateTime updatedAt,
    required bool active,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return;
    }
    final normalizedUpdatedAt = updatedAt.toUtc();
    final normalizedCollectionId = collectionId?.trim();
    if (active) {
      if (normalizedCollectionId == null || normalizedCollectionId.isEmpty) {
        return;
      }
    }
    final existing = await getPrivateContactRecord(key);
    final existingRuleUpdatedAt =
        existing?.folderRuleUpdatedAt?.toUtc() ?? existing?.updatedAt.toUtc();
    if (existing != null &&
        existingRuleUpdatedAt != null &&
        !normalizedUpdatedAt.isAfter(existingRuleUpdatedAt)) {
      return;
    }
    final nextFolderCollectionId = active ? normalizedCollectionId : null;
    await _writePrivateContactRecord(
      addressKey: key,
      active:
          active ||
          _privateContactShouldRemainActive(
            manual: existing?.manual ?? false,
            favorited: existing?.favorited ?? false,
            displayNameOverride: existing?.displayNameOverride,
            folderCollectionId: nextFolderCollectionId,
          ),
      manual: existing?.manual ?? false,
      favorited: existing?.favorited ?? false,
      displayNameOverride: existing?.displayNameOverride,
      folderCollectionId: nextFolderCollectionId,
      updatedAt: normalizedUpdatedAt,
      activeUpdatedAt: normalizedUpdatedAt,
      manualUpdatedAt: null,
      favoriteUpdatedAt: null,
      displayNameUpdatedAt: null,
      folderRuleUpdatedAt: normalizedUpdatedAt,
    );
  });

  @override
  Future<PrivateContactRecord?> upsertManualPrivateContact({
    required String addressKey,
    String? displayName,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return null;
    }
    final now = DateTime.timestamp().toUtc();
    final existing = await getPrivateContactRecord(key);
    return _writePrivateContactRecord(
      addressKey: key,
      active: true,
      manual: true,
      favorited: existing?.favorited ?? false,
      displayNameOverride:
          _trimmedContactValue(displayName) ?? existing?.displayNameOverride,
      folderCollectionId: existing?.folderCollectionId,
      updatedAt: now,
      activeUpdatedAt: now,
      manualUpdatedAt: now,
      favoriteUpdatedAt: null,
      displayNameUpdatedAt: _trimmedContactValue(displayName) == null
          ? null
          : now,
      folderRuleUpdatedAt: null,
    );
  });

  @override
  Future<PrivateContactRecord?> deactivateManualPrivateContact({
    required String addressKey,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return null;
    }
    final existing = await getPrivateContactRecord(key);
    if (existing == null) {
      return null;
    }
    final now = DateTime.timestamp().toUtc();
    return _writePrivateContactRecord(
      addressKey: key,
      active: false,
      manual: false,
      favorited: existing.favorited,
      displayNameOverride: existing.displayNameOverride,
      folderCollectionId: existing.folderCollectionId,
      updatedAt: now,
      activeUpdatedAt: now,
      manualUpdatedAt: now,
      favoriteUpdatedAt: null,
      displayNameUpdatedAt: null,
      folderRuleUpdatedAt: null,
    );
  });

  @override
  Future<PrivateContactRecord?> applyPrivateContactMutation({
    required String addressKey,
    required bool active,
    required bool manual,
    required bool favorited,
    required String? displayNameOverride,
    required String? folderCollectionId,
    required DateTime updatedAt,
    required DateTime? activeUpdatedAt,
    required DateTime? manualUpdatedAt,
    required DateTime? favoriteUpdatedAt,
    required DateTime? displayNameUpdatedAt,
    required DateTime? folderRuleUpdatedAt,
    String? sourceId,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return null;
    }
    final remoteTime = updatedAt.toUtc();
    final existing = await getPrivateContactRecord(key);
    final newerRecord =
        existing == null || remoteTime.isAfter(existing.updatedAt);
    final sameRecordTime = remoteTime == existing?.updatedAt;
    bool useRemote(DateTime? remote, DateTime? local, bool valueChanged) {
      if (remote == local) {
        return newerRecord || (sameRecordTime && valueChanged);
      }
      if (remote == null) return false;
      return local == null || remote.isAfter(local);
    }

    final remoteNameTime =
        displayNameUpdatedAt ??
        (displayNameOverride == null ? null : remoteTime);
    final localNameTime =
        existing?.displayNameUpdatedAt ??
        (existing?.displayNameOverride == null ? null : existing!.updatedAt);
    final takeName = useRemote(
      remoteNameTime,
      localNameTime,
      displayNameOverride != existing?.displayNameOverride,
    );
    final takeFavorite = useRemote(
      favoriteUpdatedAt,
      existing?.favoriteUpdatedAt,
      favorited != existing?.favorited,
    );
    final takeFolder = useRemote(
      folderRuleUpdatedAt,
      existing?.folderRuleUpdatedAt,
      folderCollectionId != existing?.folderCollectionId,
    );
    final takeManual = useRemote(
      manualUpdatedAt,
      existing?.manualUpdatedAt,
      manual != existing?.manual,
    );
    final takeActive = useRemote(
      activeUpdatedAt ?? remoteTime,
      existing?.activeUpdatedAt,
      active != existing?.active,
    );
    if (!newerRecord &&
        !takeActive &&
        !takeName &&
        !takeFavorite &&
        !takeFolder &&
        !takeManual) {
      return existing;
    }
    return _writePrivateContactRecord(
      addressKey: key,
      active: takeActive ? active : existing!.active,
      manual: takeManual ? manual : existing!.manual,
      favorited: takeFavorite ? favorited : existing!.favorited,
      displayNameOverride: takeName
          ? displayNameOverride
          : existing!.displayNameOverride,
      folderCollectionId: takeFolder
          ? folderCollectionId
          : existing!.folderCollectionId,
      updatedAt: newerRecord ? remoteTime : existing.updatedAt,
      activeUpdatedAt: takeActive
          ? activeUpdatedAt ?? remoteTime
          : existing!.activeUpdatedAt,
      manualUpdatedAt: takeManual ? manualUpdatedAt : existing!.manualUpdatedAt,
      favoriteUpdatedAt: takeFavorite
          ? favoriteUpdatedAt
          : existing!.favoriteUpdatedAt,
      displayNameUpdatedAt: takeName ? remoteNameTime : localNameTime,
      folderRuleUpdatedAt: takeFolder
          ? folderRuleUpdatedAt
          : existing!.folderRuleUpdatedAt,
      sourceId: newerRecord || sameRecordTime ? sourceId : existing.sourceId,
    );
  });

  @override
  Future<List<PrivateContactDetailFieldEntry>> getPrivateContactDetailFields(
    String addressKey, {
    bool includeInactive = false,
  }) {
    final key = contactDirectoryAddressKey(addressKey);
    if (key.isEmpty) {
      return Future<List<PrivateContactDetailFieldEntry>>.value(
        const <PrivateContactDetailFieldEntry>[],
      );
    }
    final query = select(privateContactDetailFields)
      ..where((tbl) => tbl.addressKey.equals(key))
      ..orderBy([
        (tbl) => OrderingTerm(expression: tbl.sortOrder),
        (tbl) => OrderingTerm(expression: tbl.fieldId),
      ]);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    return query.get();
  }

  @override
  Future<PrivateContactDetailFieldEntry?>
  applyPrivateContactDetailFieldMutation({
    required String addressKey,
    required String fieldId,
    required ContactDetailFieldKind kind,
    required String? label,
    required String value,
    required int sortOrder,
    required bool active,
    required DateTime updatedAt,
    String? sourceId,
  }) => transaction(() async {
    final key = contactDirectoryAddressKey(addressKey);
    final normalizedFieldId = fieldId.trim();
    final normalizedValue = value.trim();
    if (key.isEmpty || normalizedFieldId.isEmpty || normalizedValue.isEmpty) {
      return null;
    }
    final normalizedUpdatedAt = updatedAt.toUtc();
    final existing =
        await (select(privateContactDetailFields)..where(
              (tbl) =>
                  tbl.addressKey.equals(key) &
                  tbl.fieldId.equals(normalizedFieldId),
            ))
            .getSingleOrNull();
    if (existing != null &&
        normalizedUpdatedAt.isBefore(existing.updatedAt.toUtc())) {
      return existing;
    }
    final entry = PrivateContactDetailFieldEntry(
      addressKey: key,
      fieldId: normalizedFieldId,
      kind: kind,
      label: _trimmedContactValue(label),
      value: normalizedValue,
      sortOrder: sortOrder,
      active: active,
      updatedAt: normalizedUpdatedAt,
      sourceId: _trimmedContactValue(sourceId),
    );
    if (entry == existing) return existing;
    await into(privateContactDetailFields).insertOnConflictUpdate(entry);
    final record = await getPrivateContactRecord(key);
    if (record == null) {
      await _writePrivateContactRecord(
        addressKey: key,
        active: true,
        manual: false,
        favorited: false,
        displayNameOverride: null,
        folderCollectionId: null,
        updatedAt: normalizedUpdatedAt,
        activeUpdatedAt: normalizedUpdatedAt,
        manualUpdatedAt: null,
        favoriteUpdatedAt: null,
        displayNameUpdatedAt: null,
        folderRuleUpdatedAt: null,
        sourceId: sourceId,
      );
    } else if (normalizedUpdatedAt.isAfter(record.updatedAt.toUtc())) {
      await _writePrivateContactRecord(
        addressKey: key,
        active: record.active || active,
        manual: record.manual,
        favorited: record.favorited,
        displayNameOverride: record.displayNameOverride,
        folderCollectionId: record.folderCollectionId,
        updatedAt: normalizedUpdatedAt,
        activeUpdatedAt: null,
        manualUpdatedAt: null,
        favoriteUpdatedAt: null,
        displayNameUpdatedAt: null,
        folderRuleUpdatedAt: null,
        sourceId: record.sourceId,
      );
    }
    return entry;
  });

  Future<Map<String, List<PrivateContactDetailFieldEntry>>>
  _getPrivateContactDetailFieldsByAddress({
    Set<String>? addresses,
    bool includeInactive = false,
  }) async {
    final query = select(privateContactDetailFields)
      ..orderBy([
        (tbl) => OrderingTerm(expression: tbl.addressKey),
        (tbl) => OrderingTerm(expression: tbl.sortOrder),
        (tbl) => OrderingTerm(expression: tbl.fieldId),
      ]);
    if (!includeInactive) {
      query.where((tbl) => tbl.active.equals(true));
    }
    if (addresses != null) query.where((tbl) => tbl.addressKey.isIn(addresses));
    final fields = await query.get();
    final byAddress = <String, List<PrivateContactDetailFieldEntry>>{};
    for (final field in fields) {
      final key = contactDirectoryAddressKey(field.addressKey);
      if (key.isEmpty) {
        continue;
      }
      byAddress
          .putIfAbsent(key, () => <PrivateContactDetailFieldEntry>[])
          .add(field);
    }
    return {
      for (final entry in byAddress.entries)
        entry.key: List<PrivateContactDetailFieldEntry>.unmodifiable(
          entry.value,
        ),
    };
  }

  @override
  Stream<List<EmailBlocklistEntry>> watchEmailBlocklist() =>
      emailBlocklistAccessor.watchEntries();

  @override
  Future<List<EmailBlocklistEntry>> getEmailBlocklist() =>
      emailBlocklistAccessor.selectEntries();

  @override
  Future<EmailBlocklistEntry?> getEmailBlocklistEntry(String address) {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return Future.value();
    }
    return emailBlocklistAccessor.selectOne(normalized);
  }

  @override
  Future<void> addEmailBlock(
    String address, {
    DateTime? blockedAt,
    String? sourceId,
  }) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return;
    }
    final resolvedBlockedAt = (blockedAt ?? DateTime.timestamp()).toUtc();
    await transaction(() async {
      await (delete(
        emailBlockRetractions,
      )..where((row) => row.address.equals(normalized))).go();
      await customUpdate(
        '''
INSERT INTO email_blocklist(address, blocked_at, source_id)
VALUES(?, ?, ?)
ON CONFLICT(address) DO UPDATE SET
  blocked_at = excluded.blocked_at,
  source_id = COALESCE(excluded.source_id, email_blocklist.source_id)
''',
        variables: [
          Variable<String>(normalized),
          Variable<String>(resolvedBlockedAt.toIso8601String()),
          Variable<String>(sourceId),
        ],
        updates: {emailBlocklist},
      );
    });
  }

  @override
  Future<void> removeEmailBlock(String address) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return;
    }
    await transaction(() async {
      await emailBlocklistAccessor.deleteOne(normalized);
      if (EmailBlockRule.fromId(normalized)?.sender.isValidEmailAddress ==
          true) {
        await into(emailBlockRetractions).insertOnConflictUpdate(
          EmailBlockRetractionsCompanion.insert(
            address: normalized,
            revision: const Uuid().v4(),
          ),
        );
      }
    });
  }

  @override
  Future<Map<String, String>> pendingEmailUnblocks() async => {
    for (final row in await select(emailBlockRetractions).get())
      row.address: row.revision,
  };

  @override
  Future<void> confirmEmailUnblock(String address, String revision) async {
    await (delete(emailBlockRetractions)..where(
          (row) => row.address.equals(address) & row.revision.equals(revision),
        ))
        .go();
  }

  @override
  Future<bool> isEmailAddressBlocked(String address) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return false;
    }
    final existing = await emailBlocklistAccessor.selectOne(normalized);
    return existing != null;
  }

  @override
  Future<bool> isEmailChatBlocked(String chatId) async {
    final rule = await _mailboxBlockForChat(chatId);
    return rule != null &&
        (await isEmailAddressBlocked(rule.id) ||
            await isEmailAddressBlocked(rule.sender));
  }

  Future<EmailBlockRule?> _mailboxBlockForChat(String chatId) async {
    final chat = await getStoredChat(chatId);
    if (chat == null) throw StateError('Email policy requires a stored chat.');
    if (chat.type != ChatType.chat || !chat.supportsEmail) return null;
    return EmailBlockRule.forMailbox(
      chat.accountJid,
      chat.antiAbuseTargetAddress,
    );
  }

  Future<String?> _emailPeerForChat(String chatId) async {
    final chat = await getStoredChat(chatId);
    if (chat == null) {
      throw StateError('Email policy requires a stored chat.');
    }
    if (chat.type != ChatType.chat ||
        !chat.supportsEmail ||
        validatedBareAddress(chat.accountJid) == null) {
      return null;
    }
    return chat.antiAbuseTargetAddress;
  }

  Future<String?> _principalEmailPeerForChat(String chatId) async {
    final chat = await getStoredChat(chatId);
    if (chat == null) throw StateError('Email policy requires a stored chat.');
    if (!sameBareAddress(chat.accountJid, principalAccountJid)) return null;
    return _emailPeerForChat(chatId);
  }

  @override
  Future<void> incrementEmailChatBlockCount(String chatId) async {
    final rule = await _mailboxBlockForChat(chatId);
    if (rule == null) return;
    await customUpdate(
      '''
UPDATE email_blocklist
SET blocked_message_count = blocked_message_count + 1,
    last_blocked_message_at = CURRENT_TIMESTAMP
WHERE address IN (?, ?)
''',
      variables: [Variable<String>(rule.id), Variable<String>(rule.sender)],
      updates: {emailBlocklist},
    );
  }

  @override
  Stream<List<EmailSpamEntry>> watchEmailSpamlist() =>
      emailSpamlistAccessor.watchEntries();

  @override
  Future<List<EmailSpamEntry>> getEmailSpamlist() =>
      emailSpamlistAccessor.selectEntries();

  @override
  Future<EmailSpamEntry?> getEmailSpamEntry(String address) {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return Future.value();
    }
    return emailSpamlistAccessor.selectOne(normalized);
  }

  @override
  Future<void> addEmailSpam(
    String address, {
    DateTime? flaggedAt,
    String? sourceId,
  }) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return;
    }
    final resolvedFlaggedAt = (flaggedAt ?? DateTime.timestamp()).toUtc();
    await customUpdate(
      '''
INSERT INTO email_spamlist(address, flagged_at, source_id)
VALUES(?, ?, ?)
ON CONFLICT(address) DO UPDATE SET
  flagged_at = excluded.flagged_at,
  source_id = COALESCE(excluded.source_id, email_spamlist.source_id)
''',
      variables: [
        Variable<String>(normalized),
        Variable<String>(resolvedFlaggedAt.toIso8601String()),
        Variable<String>(sourceId),
      ],
      updates: {emailSpamlist},
    );
  }

  @override
  Future<void> removeEmailSpam(String address) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return;
    }
    await emailSpamlistAccessor.deleteOne(normalized);
  }

  @override
  Future<bool> isEmailAddressSpam(String address) async {
    final normalized = _normalizeEmail(address);
    if (normalized.isEmpty) {
      return false;
    }
    final existing = await emailSpamlistAccessor.selectOne(normalized);
    return existing != null;
  }

  @override
  Future<bool> isEmailChatSpam(String chatId) async {
    final peer = await _principalEmailPeerForChat(chatId);
    return peer != null && await isEmailAddressSpam(peer);
  }

  Future<void> _resolveRebuiltMessageReplyFieldsFromLegacyQuoting() async {
    final rows = await customSelect(
      '''
SELECT stanza_i_d, chat_jid, reply_stanza_id
FROM messages
WHERE reply_stanza_id IS NOT NULL AND trim(reply_stanza_id) != ''
''',
      readsFrom: {messages},
    ).get();
    for (final row in rows) {
      final stanzaId = row.read<String>('stanza_i_d');
      final chatId = row.read<String>('chat_jid');
      final resolved = await _replyFieldsForLegacyQuoting(
        legacyValue: row.read<String>('reply_stanza_id'),
        chatId: chatId,
      );
      await _updateMessageReplyFields(stanzaId, resolved, chatId: chatId);
    }
  }

  Future<bool> _tableHasColumn(String tableName, String columnName) async {
    final rows = await customSelect('PRAGMA table_info("$tableName")').get();
    for (final row in rows) {
      final name = row.data['name']?.toString().trim();
      if (name == columnName) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _tableExists(String tableName) async {
    final rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable<String>(tableName)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<void> _migrateMessagePinsTable(Migrator m) async {
    final table = releases.Schema76(database: this).messagePins;
    final tableName = table.actualTableName;
    if (!await _tableExists(tableName)) {
      await m.createTable(table);
    }

    Future<void> copyOldRows({
      required String oldTableName,
      required String oldPinnerColumn,
    }) async {
      if (!await _tableExists(oldTableName)) {
        return;
      }
      final hasReferenceKind = await _tableHasColumn(
        oldTableName,
        'message_reference_kind',
      );
      final messageStanzaIdSelect = hasReferenceKind
          ? 'CASE WHEN message_reference_kind = 0 THEN message_reference_id ELSE NULL END'
          : 'message_reference_id';
      final messageOriginIdSelect = hasReferenceKind
          ? 'CASE WHEN message_reference_kind = 1 THEN message_reference_id ELSE NULL END'
          : 'NULL';
      final messageMucStanzaIdSelect = hasReferenceKind
          ? 'CASE WHEN message_reference_kind = 2 THEN message_reference_id ELSE NULL END'
          : 'NULL';
      await customStatement('''
INSERT OR REPLACE INTO message_pins (
  chat_jid,
  message_reference_id,
  message_stanza_id,
  message_origin_id,
  message_muc_stanza_id,
  pinner_jid,
  pinned_at,
  active,
  identity_verified
)
SELECT
  chat_jid,
  message_reference_id,
  $messageStanzaIdSelect,
  $messageOriginIdSelect,
  $messageMucStanzaIdSelect,
  $oldPinnerColumn,
  pinned_at,
  active,
  identity_verified
FROM $oldTableName
''');
      await customStatement('DROP TABLE $oldTableName');
    }

    await copyOldRows(
      oldTableName: 'pinned_message_actors',
      oldPinnerColumn: 'actor_jid',
    );
    await copyOldRows(
      oldTableName: 'pinned_message_pinners',
      oldPinnerColumn: 'pinner_jid',
    );
  }

  Future<void> _dropMessageSearchInfrastructure() async {
    for (final trigger in ['messages_ai', 'messages_ad', 'messages_au']) {
      await customStatement('DROP TRIGGER IF EXISTS $trigger');
    }
    await customStatement('DROP TABLE IF EXISTS messages_fts');
  }

  Future<void> _createMessageSearchInfrastructure() async {
    await _dropMessageSearchInfrastructure();
    await customStatement('''
CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts
USING fts5(
  body,
  subject,
  content='messages',
  content_rowid='rowid'
)
''');
    await customStatement('''
CREATE TRIGGER IF NOT EXISTS messages_ai
AFTER INSERT ON messages
BEGIN
  INSERT INTO messages_fts(rowid, body, subject)
  VALUES (new.rowid, new.body, new.subject);
END
''');
    await customStatement('''
CREATE TRIGGER IF NOT EXISTS messages_ad
AFTER DELETE ON messages
BEGIN
  INSERT INTO messages_fts(messages_fts, rowid, body, subject)
  VALUES ('delete', old.rowid, old.body, old.subject);
END
''');
    await customStatement('''
CREATE TRIGGER IF NOT EXISTS messages_au
AFTER UPDATE ON messages
BEGIN
  INSERT INTO messages_fts(messages_fts, rowid, body, subject)
  VALUES ('delete', old.rowid, old.body, old.subject);
  INSERT INTO messages_fts(rowid, body, subject)
  VALUES (new.rowid, new.body, new.subject);
END
''');
    await customStatement(
      "INSERT INTO messages_fts(messages_fts) VALUES('rebuild')",
    );
  }

  Future<void> _createRecipientAddressTriggers() async {
    const upsertClause =
        'ON CONFLICT(address) DO UPDATE SET last_seen = '
        'CASE WHEN excluded.last_seen > recipient_addresses.last_seen '
        'THEN excluded.last_seen ELSE recipient_addresses.last_seen END';
    final hasArchiveSourceJid = await _tableHasColumn(
      chats.actualTableName,
      'archive_source_jid',
    );
    final messageChatArchiveFilter = hasArchiveSourceJid
        ? '''
    AND NOT EXISTS (
      SELECT 1
      FROM chats
      WHERE chats.jid = new.chat_jid
        AND chats.archive_source_jid IS NOT NULL
    )'''
        : '';
    final chatArchiveFilter = hasArchiveSourceJid
        ? '\n    AND new.archive_source_jid IS NULL'
        : '';
    final chatUpdateColumns = hasArchiveSourceJid
        ? 'last_change_timestamp, jid, contact_jid, email_address, '
              'archive_source_jid'
        : 'last_change_timestamp, jid, contact_jid, email_address';
    for (final triggerName in <String>[
      'recipient_addresses_messages_ai',
      'recipient_addresses_chats_ai',
      'recipient_addresses_chats_au',
    ]) {
      await customStatement('DROP TRIGGER IF EXISTS $triggerName');
    }
    await customStatement('''
CREATE TRIGGER IF NOT EXISTS recipient_addresses_messages_ai
AFTER INSERT ON messages
BEGIN
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.sender_jid)), new.timestamp
  WHERE new.sender_jid IS NOT NULL
    AND trim(new.sender_jid) != ''
    AND instr(new.sender_jid, '@') > 0
  $upsertClause;
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.chat_jid)), new.timestamp
  WHERE new.chat_jid IS NOT NULL
    AND trim(new.chat_jid) != ''
    AND instr(new.chat_jid, '@') > 0$messageChatArchiveFilter
  $upsertClause;
END
''');
    await customStatement('''
CREATE TRIGGER IF NOT EXISTS recipient_addresses_chats_ai
AFTER INSERT ON chats
BEGIN
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.jid)), new.last_change_timestamp
  WHERE new.jid IS NOT NULL
    AND trim(new.jid) != ''
    AND instr(new.jid, '@') > 0$chatArchiveFilter
  $upsertClause;
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.contact_jid)), new.last_change_timestamp
  WHERE new.contact_jid IS NOT NULL
    AND trim(new.contact_jid) != ''
    AND instr(new.contact_jid, '@') > 0
  $upsertClause;
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.email_address)), new.last_change_timestamp
  WHERE new.email_address IS NOT NULL
    AND trim(new.email_address) != ''
    AND instr(new.email_address, '@') > 0
  $upsertClause;
END
''');
    await customStatement('''
CREATE TRIGGER IF NOT EXISTS recipient_addresses_chats_au
AFTER UPDATE OF $chatUpdateColumns ON chats
BEGIN
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.jid)), new.last_change_timestamp
  WHERE new.jid IS NOT NULL
    AND trim(new.jid) != ''
    AND instr(new.jid, '@') > 0$chatArchiveFilter
  $upsertClause;
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.contact_jid)), new.last_change_timestamp
  WHERE new.contact_jid IS NOT NULL
    AND trim(new.contact_jid) != ''
    AND instr(new.contact_jid, '@') > 0
  $upsertClause;
  INSERT INTO recipient_addresses(address, last_seen)
  SELECT lower(trim(new.email_address)), new.last_change_timestamp
  WHERE new.email_address IS NOT NULL
    AND trim(new.email_address) != ''
    AND instr(new.email_address, '@') > 0
  $upsertClause;
END
''');
  }

  Future<void> _backfillRecipientAddresses() async {
    await customStatement('''
INSERT INTO recipient_addresses(address, last_seen)
SELECT address, MAX(ts)
FROM (
  SELECT lower(trim(jid)) AS address, last_change_timestamp AS ts
  FROM chats
  WHERE jid IS NOT NULL AND jid != '' AND instr(jid, '@') > 0
  UNION ALL
  SELECT lower(trim(contact_jid)) AS address, last_change_timestamp AS ts
  FROM chats
  WHERE contact_jid IS NOT NULL AND contact_jid != '' AND instr(contact_jid, '@') > 0
  UNION ALL
  SELECT lower(trim(email_address)) AS address, last_change_timestamp AS ts
  FROM chats
  WHERE email_address IS NOT NULL AND email_address != '' AND instr(email_address, '@') > 0
  UNION ALL
  SELECT lower(trim(sender_jid)) AS address, timestamp AS ts
  FROM messages
  WHERE sender_jid IS NOT NULL AND sender_jid != '' AND instr(sender_jid, '@') > 0
  UNION ALL
  SELECT lower(trim(chat_jid)) AS address, timestamp AS ts
  FROM messages
  WHERE chat_jid IS NOT NULL AND chat_jid != '' AND instr(chat_jid, '@') > 0
)
GROUP BY address
ON CONFLICT(address) DO UPDATE SET last_seen =
  CASE WHEN excluded.last_seen > recipient_addresses.last_seen
       THEN excluded.last_seen ELSE recipient_addresses.last_seen END
''');
  }

  Future<void> _backfillDraftAttachmentRefs() async {
    await customStatement('''
INSERT INTO draft_attachment_refs(draft_id, file_metadata_id)
SELECT DISTINCT d.id, value
FROM drafts d, json_each(d.attachment_metadata_ids)
WHERE value IS NOT NULL AND trim(value) != ''
''');
  }

  @override
  Future<void> deleteAll() async {
    await customStatement('PRAGMA foreign_keys = OFF');
    try {
      await transaction(() async {
        for (final table in allTables) {
          await delete(table).go();
        }
      });
    } finally {
      await customStatement('PRAGMA foreign_keys = ON');
    }
  }

  @override
  Future<void> close() async {
    await chatsAccessor._stopPreviewWork();
    await super.close();
    if (!_inMemory) {
      _instance = null;
    }
  }

  @override
  Future<void> deleteFile() async {
    if (_inMemory || _file.path.isEmpty) {
      return;
    }
    const databaseWalSuffix = '-wal';
    const databaseShmSuffix = '-shm';
    const databaseJournalSuffix = '-journal';
    final prefix = _databasePrefixFromFilePath();
    if (prefix == null) {
      _log.warning(
        'Skipped database file cleanup for unexpected path ${_file.path}',
      );
      return;
    }
    final expectedDatabaseFile = await dbFileFor(prefix);
    final basePath = expectedDatabaseFile.path;
    if (!appOwnedPathsMatch(expectedPath: basePath, actualPath: _file.path)) {
      _log.warning(
        'Skipped database file cleanup for unexpected path ${_file.path}',
      );
      return;
    }
    final candidates = <File>[
      File(basePath),
      File('$basePath$databaseWalSuffix'),
      File('$basePath$databaseShmSuffix'),
      File('$basePath$databaseJournalSuffix'),
    ];
    for (final candidate in candidates) {
      try {
        final deleted = await deleteAppOwnedFile(
          file: candidate,
          expectedPath: candidate.path,
        );
        if (!deleted) {
          _log.warning(
            'Skipped database artifact cleanup for unexpected path ${candidate.path}',
          );
        }
      } on FileSystemException catch (error, stackTrace) {
        _log.warning(
          'Failed to delete database artifact ${candidate.path}',
          error,
          stackTrace,
        );
      }
    }
    await _deleteAttachmentRootDirectory();
  }

  Future<void> _deleteAttachmentRootDirectory() async {
    final String? prefix = _databasePrefixFromFilePath();
    if (prefix == null) {
      return;
    }
    final Directory directory = await _attachmentDirectoryForPrefix(prefix);
    try {
      final deleted = await deleteAppOwnedDirectoryTree(
        directory: directory,
        expectedPath: directory.path,
      );
      if (!deleted) {
        _log.warning(
          'Skipped attachment cleanup for unexpected path ${directory.path}',
        );
      }
    } on FileSystemException catch (error, stackTrace) {
      _log.warning(
        'Failed to delete attachment directory ${directory.path}',
        error,
        stackTrace,
      );
    }
  }
}

List<ContactDirectoryEntry> _mergeContactDirectoryEntries(
  String principalAccountJid,
  List<RosterItem> rosterItems,
  List<Contact> emailContacts,
  List<PrivateContactRecord> privateContacts,
  Map<String, List<PrivateContactDetailFieldEntry>> detailFieldsByAddress,
  Set<String> fieldAddresses,
  List<Chat> chats,
  List<LinkedXmppRosterEntry> linkedRoster,
  Map<(String, String, MessageTransport), DateTime> activity,
) {
  final rosterByAddress = <String, RosterItem>{};
  for (final item in rosterItems) {
    final key = contactDirectoryAddressKey(item.jid);
    if (key.isEmpty) {
      continue;
    }
    rosterByAddress[key] = item;
  }

  final emailByAddress = <String, _EmailContactAggregate>{};
  for (final contact in emailContacts) {
    final resolvedAddress = contact.resolvedAddress;
    final key = contactDirectoryAddressKey(resolvedAddress);
    if (key.isEmpty || resolvedAddress == null || resolvedAddress.isEmpty) {
      continue;
    }
    final aggregate = emailByAddress.putIfAbsent(
      key,
      () => _EmailContactAggregate(),
    );
    final nativeId = contact.nativeID?.trim();
    if (nativeId != null &&
        nativeId.isNotEmpty &&
        !aggregate.nativeIds.contains(nativeId)) {
      aggregate.nativeIds.add(nativeId);
    }
    final displayName = contact.providedDisplayName?.trim();
    if (displayName != null &&
        displayName.isNotEmpty &&
        aggregate.displayName == null) {
      aggregate.displayName = displayName;
    }
  }

  final emailPeers = <String>{};
  final chatAliases = <String, String>{};
  final avatarPathsByAddress = <String, String>{};
  for (final chat in chats) {
    if (chat.type != ChatType.chat) {
      continue;
    }
    final alias = _trimmedContactValue(chat.contactDisplayName);
    final peer = chat.peerJid;
    if (peer != null &&
        chat.transport.isEmail &&
        !chat.isDetachedArchive &&
        !chat.isSelfChat) {
      emailPeers.add(contactDirectoryAddressKey(peer));
    }
    if (peer != null &&
        alias != null &&
        chat.accountJid == principalAccountJid &&
        chat.transport.isXmpp &&
        !chat.isDetachedArchive &&
        !chat.isSelfChat) {
      chatAliases[peer] = alias;
    }
    final avatarPath = _preferredContactAvatarPath(chat);
    if (avatarPath == null) {
      continue;
    }
    for (final candidate in <String?>[
      chat.chatId,
      chat.emailAddress,
      chat.peerJid,
    ]) {
      final key = contactDirectoryAddressKey(candidate);
      if (key.isEmpty || avatarPathsByAddress.containsKey(key)) {
        continue;
      }
      avatarPathsByAddress[key] = avatarPath;
    }
  }

  final privateContactsByAddress = <String, PrivateContactRecord>{};
  for (final contact in privateContacts) {
    final key = contactDirectoryAddressKey(contact.addressKey);
    if (key.isEmpty) {
      continue;
    }
    privateContactsByAddress[key] = contact;
  }

  final addresses = <String>{
    ...privateContactsByAddress.keys,
    ...rosterByAddress.keys,
    ...emailByAddress.keys,
  }.toList(growable: false)..sort();

  final items = <ContactDirectoryEntry>[];
  final directoryActivity = <String, DateTime>{};
  for (final entry in activity.entries) {
    final (accountJid, peerJid, transport) = entry.key;
    if (transport.isXmpp && accountJid != principalAccountJid) continue;
    final current = directoryActivity[peerJid];
    if (current == null || entry.value.isAfter(current)) {
      directoryActivity[peerJid] = entry.value;
    }
  }
  for (final address in addresses) {
    final roster = rosterByAddress[address];
    final email = emailByAddress[address];
    final privateContact = privateContactsByAddress[address];
    final privateAddedAt = privateContact?.manual == true
        ? privateContact?.manualUpdatedAt
        : null;
    final rosterAddedAt = roster?.addedAt;
    items.add(
      ContactDirectoryEntry(
        address: address,
        hasPrivateContact: privateContact != null,
        hasXmppRoster: roster != null,
        hasEmailContact:
            email != null ||
            (privateContact?.manual == true && emailPeers.contains(address)),
        emailNativeIds: List<String>.unmodifiable(
          email?.nativeIds ?? const <String>[],
        ),
        isManualContact: privateContact?.manual ?? false,
        xmppTitle: roster == null
            ? null
            : RosterItem.displayTitleFor(
                roster.jid,
                roster.title,
                alias: chatAliases[address],
              ),
        emailDisplayName: email?.displayName,
        displayNameOverride: privateContact?.displayNameOverride,
        folderCollectionId: _trimmedContactValue(
          privateContact?.folderCollectionId,
        ),
        favorited: privateContact?.favorited ?? false,
        hasUnloadedDetails: fieldAddresses.contains(address),
        detailFields:
            detailFieldsByAddress[address]
                ?.map(_contactDetailFieldEntry)
                .toList(growable: false) ??
            const <ContactDetailFieldEntry>[],
        avatarPath:
            _trimmedContactValue(roster?.avatarPath) ??
            avatarPathsByAddress[address],
        subscription: roster?.subscription,
        rosterAccountJid: roster == null ? null : principalAccountJid,
        addedAt:
            rosterAddedAt == null ||
                (privateAddedAt != null &&
                    privateAddedAt.isBefore(rosterAddedAt))
            ? privateAddedAt
            : rosterAddedAt,
        lastMessageAt: directoryActivity[address],
      ),
    );
  }
  for (final row in linkedRoster) {
    items.add(
      ContactDirectoryEntry(
        address: row.peerJid,
        linkedAccountJid: row.accountJid,
        rosterAccountJid: row.accountJid,
        hasXmppRoster: true,
        hasEmailContact: false,
        emailNativeIds: const [],
        xmppTitle: RosterItem.displayTitleFor(row.peerJid, row.title),
        subscription: Subscription.fromString(row.subscription),
        addedAt: row.addedAt,
        lastMessageAt:
            activity[(
              row.accountJid,
              RosterItem.addressKeyFor(row.peerJid),
              MessageTransport.xmpp,
            )],
      ),
    );
  }
  items.sort(_compareContactDirectoryEntries);
  return List<ContactDirectoryEntry>.unmodifiable(items);
}

ContactDetailFieldEntry _contactDetailFieldEntry(
  PrivateContactDetailFieldEntry entry,
) {
  return ContactDetailFieldEntry(
    fieldId: entry.fieldId,
    kind: entry.kind,
    label: entry.label,
    value: entry.value,
    sortOrder: entry.sortOrder,
    active: entry.active,
    updatedAt: entry.updatedAt,
    sourceId: entry.sourceId,
  );
}

int _compareContactDirectoryEntries(
  ContactDirectoryEntry a,
  ContactDirectoryEntry b,
) {
  final aKey = a.displayName.toLowerCase();
  final bKey = b.displayName.toLowerCase();
  final byName = aKey.compareTo(bKey);
  if (byName != 0) {
    return byName;
  }
  return a.address.compareTo(b.address);
}

class _EmailContactAggregate {
  final List<String> nativeIds = <String>[];
  String? displayName;
}

String? _preferredContactAvatarPath(Chat chat) {
  return _trimmedContactValue(chat.avatarPath) ??
      _trimmedContactValue(chat.contactAvatarPath);
}

String? _trimmedContactValue(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

String? _trimmedReferenceValue(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

QueryExecutor _openDatabase(File file, String passphrase) {
  return LazyDatabase(
    () => NativeDatabase.createInBackground(
      file,
      setup: (rawDb) {
        final result = rawDb.select('PRAGMA cipher_version');
        if (result.isEmpty) {
          throw UnsupportedError('SQLCipher library unavailable');
        }

        final escapedKey = passphrase.replaceAll("'", "''");
        rawDb.execute("PRAGMA key = '$escapedKey'");
      },
    ),
  );
}

QueryExecutor _openInMemoryDatabase() => NativeDatabase.memory();

Future<File> dbFileFor(String prefix) async {
  final path = (await prepareAppStorageDirectory()).path;
  final trimmedPrefix = prefix.trim();
  final normalizedPrefix = trimmedPrefix.isEmpty
      ? trimmedPrefix
      : normalizeAppOwnedPathSegment(trimmedPrefix);
  return File(p.join(path, '$normalizedPrefix.axichat.drift'));
}

String _escapeLikePattern(String input) {
  return input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

String _escapeFtsQuery(String input) {
  final tokens = input.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  if (tokens.isEmpty) return '';
  return tokens.map(_escapeFtsToken).join(' ');
}

String _escapeFtsToken(String token) {
  final escaped = token.replaceAll('"', '""');
  final requiresQuotes = RegExp(r'[^\w]').hasMatch(token);
  final base = requiresQuotes ? '"$escaped"' : escaped;
  return '$base*';
}

typedef HashFunction = mox.HashFunction;
