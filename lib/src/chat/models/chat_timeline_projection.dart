// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/chat/models/chat_timeline.dart';
import 'package:axichat/src/chat/models/email_timeline_body.dart';
import 'package:axichat/src/common/display_time_zone.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/message_links.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/models/share_context.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/synthetic_forward_html.dart';
import 'package:axichat/src/chat/models/rfc_email_group.dart';
import 'package:axichat/src/xmpp/muc/occupant.dart';
import 'package:axichat/src/xmpp/muc/room_state.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/models/chat_models.dart' as chat_models;

({String? subject, String body}) displaySubjectAndBody(
  Message message, {
  required bool isEmailMessage,
}) {
  if (message.retracted) return (subject: null, body: '');
  if (isEmailMessage) {
    return ChatSubjectCodec.splitEmailBody(
      body: message.body,
      subject: message.subject,
    );
  }
  return ChatSubjectCodec.splitDisplayBody(
    body: message.body,
    subject: message.subject,
  );
}

String? previewTextForMessage(
  Message message, {
  String? attachmentPreviewFallback,
}) {
  if (message.retracted) return null;
  if (message.isEmailBacked) {
    return message.emailPreviewText ??
        _normalizedAttachmentPreviewFallback(attachmentPreviewFallback);
  }
  return ChatSubjectCodec.previewText(
        body: message.body,
        subject: message.subject,
      ) ??
      _normalizedAttachmentPreviewFallback(attachmentPreviewFallback);
}

String? _normalizedAttachmentPreviewFallback(String? fallback) {
  final normalized = fallback?.trim();
  if (normalized == null || normalized.isEmpty) {
    return null;
  }
  return normalized;
}

bool isMucSelfMessage({
  required Message message,
  required RoomState? roomState,
  String? selfJid,
  String? fallbackSelfNick,
}) {
  final realJid = message.effectiveSenderRealJid;
  if (realJid != null) {
    return sameBareAddress(
      realJid,
      roomState?.resolvedSelfJid(fallbackJid: selfJid) ?? selfJid,
    );
  }
  if (roomState != null) {
    if (roomState.isSelfOccupantId(message.occupantID)) {
      return true;
    }
    return roomState.isSelfSenderJid(
      message.senderJid,
      selfJid: selfJid,
      fallbackSelfNick: fallbackSelfNick,
    );
  }
  return false;
}

bool canTogglePinForMessage({
  required chat_models.Chat chat,
  required Message message,
  required RoomState? roomState,
  String? selfJid,
}) {
  if (chat.defaultTransport.isEmail || message.isEmailBacked) {
    return false;
  }
  if (chat.type != ChatType.groupChat) {
    return true;
  }
  return roomState?.canPinMessages ?? false;
}

bool looksForwardedMessage({
  required Message message,
  required String bodyText,
  String? subjectLabel,
}) {
  return message.isForwarded ||
      looksForwardedMessageText(body: bodyText, subject: subjectLabel);
}

Occupant? resolveRoomMessageOccupant({
  required Message message,
  required RoomState roomState,
}) {
  final senderJid = message.senderJid.trim();
  final occupantId = message.occupantID?.trim();
  if (occupantId != null && occupantId.isNotEmpty) {
    final matchedByOccupantId = roomState.matchingOccupant(occupantId);
    if (matchedByOccupantId != null) {
      return matchedByOccupantId;
    }
  }
  final occupantFromSenderJid = roomState.occupantForSenderJid(
    senderJid,
    preferRealJid: true,
  );
  if (occupantFromSenderJid != null) {
    return occupantFromSenderJid;
  }
  return roomState.occupantForRealJid(senderJid);
}

RoomMemberEntry? resolveRoomMemberEntryForMessage({
  required Message message,
  required List<RoomMemberSection> sections,
}) {
  final senderJid = message.senderJid.trim();
  final senderNick = addressResourcePart(senderJid)?.trim();
  final occupantId = message.occupantID?.trim();
  RoomMemberEntry? directMatch;
  RoomMemberEntry? realJidMatch;
  RoomMemberEntry? exactNickMatch;
  RoomMemberEntry? aliasNickMatch;
  for (final section in sections) {
    for (final member in section.members) {
      final memberOccupant = member.occupant;
      final matchesDirectOccupantId =
          occupantId != null &&
          occupantId.isNotEmpty &&
          _sameOccupantId(memberOccupant.occupantId, occupantId);
      final matchesSenderOccupantId = _sameOccupantId(
        memberOccupant.occupantId,
        senderJid,
      );
      if (matchesDirectOccupantId || matchesSenderOccupantId) {
        directMatch = _betterRoomMemberEntry(directMatch, member);
        continue;
      }
      if (memberOccupant.matchesRealJid(senderJid)) {
        realJidMatch = _betterRoomMemberEntry(realJidMatch, member);
        continue;
      }
      if (senderNick != null && senderNick.isNotEmpty) {
        if (_matchesExactRoomMemberSenderNick(
          memberOccupant: memberOccupant,
          senderNick: senderNick,
        )) {
          exactNickMatch = _betterRoomMemberEntry(exactNickMatch, member);
          continue;
        }
        if (_matchesDerivedRoomMemberSenderAlias(
          memberOccupant: memberOccupant,
          senderNick: senderNick,
        )) {
          aliasNickMatch = _betterRoomMemberEntry(aliasNickMatch, member);
        }
      }
    }
  }
  var resolved = directMatch;
  resolved = _betterRoomMemberEntry(resolved, realJidMatch);
  resolved = _betterRoomMemberEntry(resolved, exactNickMatch);
  resolved = _betterRoomMemberEntry(resolved, aliasNickMatch);
  return resolved;
}

RoomMemberEntry? resolveRoomMemberEntryForOccupant({
  required Occupant occupant,
  required List<RoomMemberSection> sections,
}) {
  final occupantRealJid = occupant.realJid?.trim();
  final occupantNick = occupant.nick.trim();
  final occupantId = occupant.occupantId.trim();
  RoomMemberEntry? directMatch;
  RoomMemberEntry? realJidMatch;
  RoomMemberEntry? exactNickMatch;
  RoomMemberEntry? aliasNickMatch;
  for (final section in sections) {
    for (final member in section.members) {
      final memberOccupant = member.occupant;
      if (_sameOccupantId(memberOccupant.occupantId, occupantId)) {
        directMatch = _betterRoomMemberEntry(directMatch, member);
        continue;
      }
      if (occupantRealJid != null &&
          occupantRealJid.isNotEmpty &&
          memberOccupant.matchesRealJid(occupantRealJid)) {
        realJidMatch = _betterRoomMemberEntry(realJidMatch, member);
        continue;
      }
      if (_matchesExactRoomMemberSenderNick(
        memberOccupant: memberOccupant,
        senderNick: occupantNick,
      )) {
        exactNickMatch = _betterRoomMemberEntry(exactNickMatch, member);
        continue;
      }
      if (_matchesDerivedRoomMemberSenderAlias(
        memberOccupant: memberOccupant,
        senderNick: occupantNick,
      )) {
        aliasNickMatch = _betterRoomMemberEntry(aliasNickMatch, member);
      }
    }
  }
  var resolved = directMatch;
  resolved = _betterRoomMemberEntry(resolved, realJidMatch);
  resolved = _betterRoomMemberEntry(resolved, exactNickMatch);
  resolved = _betterRoomMemberEntry(resolved, aliasNickMatch);
  return resolved;
}

RoomMemberEntry? _betterRoomMemberEntry(
  RoomMemberEntry? current,
  RoomMemberEntry? candidate,
) {
  if (current == null) {
    return candidate;
  }
  if (candidate == null) {
    return current;
  }
  final currentHasAvatar = _roomMemberEntryHasAvatar(current);
  final candidateHasAvatar = _roomMemberEntryHasAvatar(candidate);
  if (candidateHasAvatar != currentHasAvatar) {
    return candidateHasAvatar ? candidate : current;
  }
  final currentPresent = current.occupant.isPresent;
  final candidatePresent = candidate.occupant.isPresent;
  if (candidatePresent != currentPresent) {
    return candidatePresent ? candidate : current;
  }
  return current;
}

bool _roomMemberEntryHasAvatar(RoomMemberEntry entry) {
  return entry.avatarPath?.trim().isNotEmpty == true;
}

bool _sameOccupantId(String left, String right) {
  final trimmedLeft = left.trim();
  final trimmedRight = right.trim();
  if (trimmedLeft.isEmpty || trimmedRight.isEmpty) {
    return false;
  }
  final normalizedLeft = normalizedOccupantId(left);
  final normalizedRight = normalizedOccupantId(right);
  if (normalizedLeft != null &&
      normalizedRight != null &&
      normalizedLeft == normalizedRight) {
    return true;
  }
  return trimmedLeft.toLowerCase() == trimmedRight.toLowerCase();
}

({
  String authorId,
  String authorDisplayName,
  String authorAvatarKey,
  String? authorAvatarPath,
  bool isSelf,
})
resolveMainChatTimelineMessageAuthor({
  required Message message,
  String? meetingMailbox,
  required bool isGroupChat,
  required String? profileJid,
  required String? resolvedEmailSelfJid,
  required String selfUserId,
  required String selfDisplayName,
  required String? selfAvatarPath,
  required String? selfNick,
  required RoomState? roomState,
  required List<RoomMemberSection> roomMemberSections,
  required chat_models.Chat? chat,
  required String unknownLabel,
  required String? Function(String jid) avatarPathForBareJid,
}) {
  final normalizedSenderBare = normalizedAddressKey(message.senderJid);
  final isSelfXmpp = message.isFromAccount(chat?.accountJid);
  final isSelfEmail = message.isFromAccount(resolvedEmailSelfJid);
  final isDeltaPlaceholderSender =
      normalizedSenderBare != null &&
      normalizedSenderBare.isDeltaPlaceholderJid;
  final isMucSelf =
      isGroupChat &&
      isMucSelfMessage(
        message: message,
        roomState: roomState,
        selfJid: chat?.accountJid,
      );
  final isSelf = meetingMailbox == null
      ? isSelfXmpp || isSelfEmail || isMucSelf || isDeltaPlaceholderSender
      : message.isFromAccount(meetingMailbox);
  final occupant = !isGroupChat || roomState == null
      ? null
      : resolveRoomMessageOccupant(message: message, roomState: roomState);
  final senderNick = addressResourcePart(message.senderJid)?.trim();
  final senderBareAddress = bareAddress(message.senderJid)?.trim();
  final fallbackNick = isGroupChat
      ? roomState?.senderNick(message.senderJid) ??
            senderNick ??
            senderBareAddress ??
            ''
      : chat?.title ?? '';
  final authorDisplayName = isSelf
      ? selfDisplayName
      : (occupant?.nick ?? fallbackNick);
  final authorId = isSelf ? selfUserId : message.senderJid;
  if (!isGroupChat) {
    return (
      authorId: authorId,
      authorDisplayName: authorDisplayName,
      authorAvatarKey: authorId,
      authorAvatarPath: null,
      isSelf: isSelf,
    );
  }
  final messageMemberEntry = resolveRoomMemberEntryForMessage(
    message: message,
    sections: roomMemberSections,
  );
  final roomBareJid = chat == null ? null : normalizedAddressKey(chat.chatId);
  final avatarMemberEntry =
      messageMemberEntry ??
      (occupant == null
          ? null
          : resolveRoomMemberEntryForOccupant(
              occupant: occupant,
              sections: roomMemberSections,
            ));
  final avatarOccupant = avatarMemberEntry?.occupant ?? occupant;
  String? authorAvatarPath;
  if (isSelf) {
    final trimmedSelfAvatarPath = selfAvatarPath?.trim();
    if (trimmedSelfAvatarPath != null && trimmedSelfAvatarPath.isNotEmpty) {
      authorAvatarPath = trimmedSelfAvatarPath;
    }
  } else {
    final memberAvatarPath = avatarMemberEntry?.avatarPath?.trim();
    if (memberAvatarPath != null && memberAvatarPath.isNotEmpty) {
      authorAvatarPath = memberAvatarPath;
    } else {
      final occupantRealJid = avatarOccupant?.realJid?.trim();
      if (occupantRealJid != null && occupantRealJid.isNotEmpty) {
        final bareRealJid = bareAddress(occupantRealJid) ?? occupantRealJid;
        final normalizedBareRealJid = normalizedAddressKey(bareRealJid);
        final isRoomBareJidMatch =
            roomBareJid != null &&
            normalizedBareRealJid != null &&
            normalizedBareRealJid == roomBareJid;
        if (normalizedBareRealJid != null &&
            normalizedBareRealJid.isNotEmpty &&
            !isRoomBareJidMatch) {
          final resolvedAvatarPath = avatarPathForBareJid(bareRealJid)?.trim();
          if (resolvedAvatarPath != null && resolvedAvatarPath.isNotEmpty) {
            authorAvatarPath = resolvedAvatarPath;
          }
        }
      }
    }
  }
  final authorAvatarKey = authorAvatarPath != null && avatarOccupant != null
      ? avatarOccupant.avatarKey
      : _resolveTimelineMessageAvatarKey(
          message: message,
          occupant: avatarOccupant,
          unknownLabel: unknownLabel,
        );
  return (
    authorId: authorId,
    authorDisplayName: authorDisplayName,
    authorAvatarKey: authorAvatarKey,
    authorAvatarPath: authorAvatarPath,
    isSelf: isSelf,
  );
}

List<ChatTimelineItem> buildMainChatTimelineItems({
  bool searchFiltering = false,
  DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
  Map<String, EmailTimelineBody> emailTimelineBodies = const {},
  required List<Message> messages,
  required bool loadingMessages,
  required String? unreadBoundaryMessageId,
  required DateTime emptyStateCreatedAt,
  required String unreadDividerItemId,
  required String unreadDividerLabel,
  required String emptyStateItemId,
  required String emptyStateLabel,
  String? unavailableEmailContentLabel,
  required String emailEncryptionStatusLabel,
  bool deriveEmailHtmlIfMissing = true,
  required bool isGroupChat,
  required bool isEmailChat,
  DateTime? staleUnackedCutoff,
  required String? profileJid,
  required String? resolvedEmailSelfJid,
  required String? currentUserId,
  required String selfUserId,
  required String selfDisplayName,
  required String? selfAvatarPath,
  required String? myOccupantJid,
  required String? selfNick,
  required RoomState? roomState,
  required List<RoomMemberSection> roomMemberSections,
  required chat_models.Chat? chat,
  required Map<String, Message> messageById,
  required Map<String, ShareContext> shareContexts,
  required Map<int, String> emailFullHtmlByDeltaId,
  required Set<int> emailFullHtmlUnavailable,
  Set<int> emailFullMessageLoading = const <int>{},
  required Set<String> revokedInviteTokens,
  required Set<String> acceptedInviteTokens,
  required String inviteRoomFallbackLabel,
  required String inviteBodyLabel,
  required String inviteRevokedBodyLabel,
  required String inviteAcceptedBodyLabel,
  required String unknownAuthorLabel,
  required String Function(String roomDisplayName) inviteActionLabel,
  required bool supportsMarkers,
  required bool supportsReceipts,
  required List<String> Function(Message message) attachmentsForMessage,
  String? Function(Message message, String attachmentId)?
  meetingMailboxForAttachment,
  FileMetadataData? Function(String metadataId)? metadataFor,
  required List<ReactionPreview> Function(Message message)
  reactionPreviewsForMessage,
  required List<chat_models.Chat> Function(
    ShareContext? context,
    String? chatId,
    String? selfJid,
  )
  participantsForBanner,
  required String? Function(String jid) avatarPathForBareJid,
  required String? Function(String shareId) ownerJidForShare,
  required String Function(MessageError error) errorLabel,
  required String Function(MessageError error, String body) errorLabelWithBody,
}) {
  final timelineItems = <ChatTimelineItem>[];
  final shownSubjectShares = <String>{};
  final loadedOpenPgpEmailStanzaIds = <String>{
    for (final message in messages)
      if (message.isEmailBackedOpenPgpContent) message.stanzaID,
  };
  final meetingProjection = meetingMailboxForAttachment == null
      ? (
          emails: const <String, ChatTimelineMeetingEmail>{},
          ambiguousIds: const <String>{},
        )
      : _meetingEmailsByMessageId(
          messages: messages,
          originalHtmlAvailability: (message) {
            if (message.hasGeneratedEmailAttachmentCaption ||
                message.htmlBody?.isNotEmpty != true) {
              return EmailHtmlAvailability.absent;
            }
            final body = emailTimelineBodies[message.stanzaID];
            if (body != null &&
                body.matchesSource(
                  message,
                  emailFullHtmlByDeltaId[message.deltaMsgId],
                )) {
              return body.originalHtmlAvailability;
            }
            return deriveEmailHtmlIfMissing
                ? EmailHtmlAvailability.inspect(message.htmlBody)
                : EmailHtmlAvailability.unchecked;
          },
          attachmentsForMessage: attachmentsForMessage,
          meetingMailboxForAttachment: meetingMailboxForAttachment,
        );
  String? emailHtml(Message message) => EmailTimelineBody.resolvedHtmlFor(
    message: message,
    bodies: emailTimelineBodies,
    fullHtmlByDeltaId: emailFullHtmlByDeltaId,
    deriveIfMissing: deriveEmailHtmlIfMissing,
  );

  String emailBodyText(Message message) => EmailTimelineBody.rfcBodyTextFor(
    message: message,
    resolvedHtmlBody: emailHtml(message),
    bodies: emailTimelineBodies,
    deriveIfMissing: deriveEmailHtmlIfMissing,
  );

  final meetingEmails = meetingProjection.emails;
  final rfcEmailGroupsByMessageId = buildRfcEmailGroupsByMessageId(
    messages: messages,
    groupKeyForMessage: (message) =>
        meetingProjection.ambiguousIds.contains(message.stanzaID)
        ? null
        : rfcEmailGroupKey(message),
    attachmentsForMessage: attachmentsForMessage,
    bodyTextForMessage: emailBodyText,
    htmlForMessage: emailHtml,
    isAuthoritativeBody: (message) => message.hasRfc822BodyContent,
    requireMeaningfulBody: false,
  );
  final visibleUnreadBoundary = _visibleUnreadBoundary(
    unreadBoundaryMessageId: searchFiltering ? null : unreadBoundaryMessageId,
    messages: messages,
    rfcEmailGroupsByMessageId: rfcEmailGroupsByMessageId,
  );
  final unreadTargetId = visibleUnreadBoundary.messageId;
  final meetingUnreadTarget = meetingEmails[unreadTargetId]?.source.stanzaID;
  var unreadDividerInserted = false;
  final renderedRfcEmailGroupKeys = <String>{};
  final renderedMeetingEmailIds = <String>{};
  ChatTimelineMessageItem? projectMessage(
    Message message,
    RfcEmailGroup? rfcEmailGroup, {
    ChatTimelineMeetingEmail? meetingEmail,
  }) {
    return buildMainChatTimelineMessageItem(
      displayTimeZone: displayTimeZone,
      emailTimelineBodies: emailTimelineBodies,
      message: message,
      meetingEmail: meetingEmail,
      rfcEmailGroup: rfcEmailGroup,
      includeRfcEmailBodyBlocks:
          meetingEmail != null || rfcEmailGroup?.isLeader(message) == true,
      suppressRfcEmailBody: meetingEmail == null
          ? rfcEmailGroup?.shouldSuppressTimelineText(message) == true
          : message.hasGeneratedEmailAttachmentCaption,
      shownSubjectShares: shownSubjectShares,
      isGroupChat: isGroupChat,
      isEmailChat: isEmailChat,
      staleUnackedCutoff: staleUnackedCutoff,
      profileJid: profileJid,
      resolvedEmailSelfJid: resolvedEmailSelfJid,
      currentUserId: currentUserId,
      selfUserId: selfUserId,
      selfDisplayName: selfDisplayName,
      selfAvatarPath: selfAvatarPath,
      myOccupantJid: myOccupantJid,
      selfNick: selfNick,
      roomState: roomState,
      roomMemberSections: roomMemberSections,
      chat: chat,
      messageById: messageById,
      shareContexts: shareContexts,
      emailFullHtmlByDeltaId: emailFullHtmlByDeltaId,
      emailFullHtmlUnavailable: emailFullHtmlUnavailable,
      emailFullMessageLoading: emailFullMessageLoading,
      revokedInviteTokens: revokedInviteTokens,
      acceptedInviteTokens: acceptedInviteTokens,
      inviteRoomFallbackLabel: inviteRoomFallbackLabel,
      inviteBodyLabel: inviteBodyLabel,
      inviteRevokedBodyLabel: inviteRevokedBodyLabel,
      inviteAcceptedBodyLabel: inviteAcceptedBodyLabel,
      unavailableEmailContentLabel: unavailableEmailContentLabel,
      unknownAuthorLabel: unknownAuthorLabel,
      inviteActionLabel: inviteActionLabel,
      deriveEmailHtmlIfMissing: deriveEmailHtmlIfMissing,
      supportsMarkers: supportsMarkers,
      supportsReceipts: supportsReceipts,
      metadataFor: metadataFor,
      attachmentsForMessage: attachmentsForMessage,
      reactionPreviewsForMessage: reactionPreviewsForMessage,
      participantsForBanner: participantsForBanner,
      avatarPathForBareJid: avatarPathForBareJid,
      ownerJidForShare: ownerJidForShare,
      errorLabel: errorLabel,
      errorLabelWithBody: errorLabelWithBody,
    );
  }

  void appendMessageItem(ChatTimelineMessageItem timelineItem) {
    timelineItems.add(timelineItem);
    if (!unreadDividerInserted &&
        visibleUnreadBoundary.shouldInsert &&
        timelineItem.id == (meetingUnreadTarget ?? unreadTargetId)) {
      unreadDividerInserted = true;
      timelineItems.add(
        ChatTimelineUnreadDividerItem(
          id: unreadDividerItemId,
          createdAt: timelineItem.createdAt,
          label: unreadDividerLabel,
        ),
      );
    }
  }

  Iterable<Message> orderedVisibleRfcEmailGroupMessages(RfcEmailGroup group) {
    final rows = [
      if (!group.shouldHideTimelineMessage(group.leader)) group.leader,
      for (final part in group.messages)
        if (part.stanzaID != group.leader.stanzaID &&
            !group.shouldHideTimelineMessage(part))
          part,
    ];
    return searchFiltering ? rows : rows.reversed;
  }

  for (final message in messages) {
    final meetingEmail = meetingEmails[message.stanzaID];
    if (meetingEmail != null) {
      if (renderedMeetingEmailIds.add(meetingEmail.source.stanzaID)) {
        final parts = buildRfcEmailGroupsByMessageId(
          messages: meetingEmail.messages,
          groupKeyForMessage: (part) => part.emailPartRoot,
          attachmentsForMessage: attachmentsForMessage,
          bodyTextForMessage: (part) => part.hasGeneratedEmailAttachmentCaption
              ? ''
              : emailBodyText(part),
          htmlForMessage: emailHtml,
          isAuthoritativeBody: (part) => part.hasRfc822BodyContent,
          requireMeaningfulBody: false,
        );
        final item = projectMessage(
          meetingEmail.source,
          parts[meetingEmail.source.stanzaID],
          meetingEmail: meetingEmail,
        );
        if (item != null) appendMessageItem(item);
      }
      continue;
    }
    if (message.pseudoMessageType?.isSystemStatus == true) {
      final systemStatusItem = buildSystemStatusTimelineItem(
        message,
        displayTimeZone: displayTimeZone,
        loadedOpenPgpEmailStanzaIds: loadedOpenPgpEmailStanzaIds,
        emailEncryptionStatusLabel: emailEncryptionStatusLabel,
      );
      if (systemStatusItem != null) {
        timelineItems.add(systemStatusItem);
      }
      continue;
    }
    final rfcEmailGroup = rfcEmailGroupsByMessageId[message.stanzaID];
    final rfcEmailGroupKey = message.emailRfcGroupKey;
    if (rfcEmailGroup != null && rfcEmailGroupKey != null) {
      if (!renderedRfcEmailGroupKeys.add(rfcEmailGroupKey)) {
        continue;
      }
      for (final groupMessage in orderedVisibleRfcEmailGroupMessages(
        rfcEmailGroup,
      )) {
        if (meetingEmails.containsKey(groupMessage.stanzaID)) continue;
        final timelineItem = projectMessage(groupMessage, rfcEmailGroup);
        if (timelineItem != null) {
          appendMessageItem(timelineItem);
        }
      }
      continue;
    }
    final timelineItem = projectMessage(message, rfcEmailGroup);
    if (timelineItem == null) {
      continue;
    }
    appendMessageItem(timelineItem);
  }
  if (!loadingMessages && timelineItems.isEmpty) {
    timelineItems.add(
      ChatTimelineEmptyStateItem(
        id: emptyStateItemId,
        createdAt: displayTimeZone.display(emptyStateCreatedAt),
        label: emptyStateLabel,
      ),
    );
  }
  return List<ChatTimelineItem>.unmodifiable(timelineItems);
}

({Map<String, ChatTimelineMeetingEmail> emails, Set<String> ambiguousIds})
_meetingEmailsByMessageId({
  required List<Message> messages,
  required EmailHtmlAvailability Function(Message message)
  originalHtmlAvailability,
  required List<String> Function(Message message) attachmentsForMessage,
  required String? Function(Message message, String attachmentId)
  meetingMailboxForAttachment,
}) {
  final byRoot = <String, List<Message>>{};
  final byRfcId = <String, List<Message>>{};
  for (final message in messages) {
    if (message.retracted || message.deltaAccountId == null) continue;
    if (message.emailPartRoot case final root?) {
      (byRoot[root] ??= []).add(message);
    }
    if (message.emailRfcGroupKey case final key?) {
      (byRfcId[key] ??= []).add(message);
    }
  }

  final byMessageId = <String, ChatTimelineMeetingEmail>{};
  final ambiguousIds = <String>{};
  for (final source in messages) {
    if (!source.isEmailBacked ||
        source.retracted ||
        source.timestamp == null ||
        source.deltaAccountId == null ||
        byMessageId.containsKey(source.stanzaID)) {
      continue;
    }
    final mailbox = {
      ...attachmentsForMessage(source),
      ?source.fileMetadataID,
    }.map((id) => meetingMailboxForAttachment(source, id)).nonNulls.firstOrNull;
    if (mailbox == null) continue;
    final rfcParts = (byRfcId[source.emailRfcGroupKey] ?? const <Message>[])
        .where(
          (part) =>
              source.deltaAccountId == part.deltaAccountId &&
              source.deltaChatId == part.deltaChatId &&
              source.hasSameEmailRfcGroup(part),
        )
        .toList(growable: false);
    if (rfcParts.any(
      (part) =>
          part.stanzaID != source.stanzaID &&
          !source.hasSameStoredEmailParts(part),
    )) {
      ambiguousIds.addAll(rfcParts.map((part) => part.stanzaID));
    }
    final storedParts = byRoot[source.emailPartRoot];
    final group = storedParts == null
        ? [source]
        : source.selectedEmailParts(
            storedParts.where(source.hasSameStoredEmailParts).toList(),
          );
    if (group.any((part) => byMessageId.containsKey(part.stanzaID))) continue;
    final attachmentSources = <String, Message>{};
    final calendarIds = <String>{};
    var html = EmailHtmlAvailability.absent;
    for (final part in group) {
      if (html != EmailHtmlAvailability.available) {
        final availability = originalHtmlAvailability(part);
        if (availability != EmailHtmlAvailability.absent) html = availability;
      }
      for (final id in attachmentsForMessage(part)) {
        if (part.fileMetadataID == id) {
          attachmentSources[id] = part;
        } else {
          attachmentSources.putIfAbsent(id, () => part);
        }
      }
      for (final id in {...attachmentsForMessage(part), ?part.fileMetadataID}) {
        if (meetingMailboxForAttachment(part, id) != mailbox) continue;
        calendarIds.add(id);
        attachmentSources[id] = part;
      }
    }
    if (calendarIds.isEmpty) continue;
    final meetingEmail = ChatTimelineMeetingEmail(
      source: source,
      originalHtmlAvailability: html,
      mailbox: mailbox,
      calendarAttachmentIds: Set.unmodifiable(calendarIds),
      attachmentSources: Map.unmodifiable(attachmentSources),
      messages: List.unmodifiable(group),
    );
    for (final part in group) {
      byMessageId[part.stanzaID] = meetingEmail;
    }
  }
  return (emails: byMessageId, ambiguousIds: ambiguousIds);
}

({String? messageId, bool shouldInsert}) _visibleUnreadBoundary({
  required String? unreadBoundaryMessageId,
  required List<Message> messages,
  required Map<String, RfcEmailGroup> rfcEmailGroupsByMessageId,
}) {
  if (unreadBoundaryMessageId == null) {
    return (messageId: null, shouldInsert: false);
  }
  final boundaryMessage = messages
      .where((message) => message.stanzaID == unreadBoundaryMessageId)
      .firstOrNull;
  if (boundaryMessage == null) {
    return (messageId: unreadBoundaryMessageId, shouldInsert: false);
  }
  final group = rfcEmailGroupsByMessageId[unreadBoundaryMessageId];
  if (group == null) {
    return (messageId: unreadBoundaryMessageId, shouldInsert: true);
  }
  return (messageId: group.leader.stanzaID, shouldInsert: true);
}

ChatTimelineSystemStatusItem? buildSystemStatusTimelineItem(
  Message message, {
  DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
  required Set<String> loadedOpenPgpEmailStanzaIds,
  String? emailEncryptionStatusLabel,
}) {
  if (!message.isRenderableEmailEncryptionStatusMarker(
    loadedOpenPgpEmailStanzaIds: loadedOpenPgpEmailStanzaIds,
  )) {
    return null;
  }
  final timestamp = message.timestamp;
  final label = emailEncryptionStatusLabel?.trim().isNotEmpty == true
      ? emailEncryptionStatusLabel!.trim()
      : previewTextForMessage(message)?.trim();
  if (timestamp == null || label == null || label.isEmpty) {
    return null;
  }
  return ChatTimelineSystemStatusItem(
    id: message.stanzaID,
    createdAt: displayTimeZone.display(timestamp),
    label: label,
  );
}

({Set<String> revokedInviteTokens, Set<String> acceptedInviteTokens})
resolveInviteLifecycleTokens(Iterable<Message> messages) {
  final lifecycleMessages =
      <Message>[
        for (final message in messages)
          if (message.pseudoMessageType ==
                  PseudoMessageType.mucInviteRevocation ||
              message.pseudoMessageType == PseudoMessageType.mucInviteAccepted)
            message,
      ]..sort((a, b) {
        final leftTimestamp = a.timestamp;
        final rightTimestamp = b.timestamp;
        if (leftTimestamp == null && rightTimestamp == null) return 0;
        if (leftTimestamp == null) return -1;
        if (rightTimestamp == null) return 1;
        return leftTimestamp.compareTo(rightTimestamp);
      });
  final revokedInviteTokens = <String>{};
  final acceptedInviteTokens = <String>{};
  for (final message in lifecycleMessages) {
    if (message.error.isNotNone) {
      continue;
    }
    final token = message.pseudoMessageData?['token'];
    if (token is! String || token.isEmpty || token.trim() != token) {
      continue;
    }
    if (message.pseudoMessageType == PseudoMessageType.mucInviteRevocation) {
      revokedInviteTokens.add(token);
      acceptedInviteTokens.remove(token);
    } else if (message.pseudoMessageType ==
        PseudoMessageType.mucInviteAccepted) {
      acceptedInviteTokens.add(token);
      revokedInviteTokens.remove(token);
    }
  }
  return (
    revokedInviteTokens: Set<String>.unmodifiable(revokedInviteTokens),
    acceptedInviteTokens: Set<String>.unmodifiable(acceptedInviteTokens),
  );
}

({Set<String> revokedInviteTokens, Set<String> acceptedInviteTokens})
resolveActiveInviteLifecycleTokens({
  required Iterable<Message> messages,
  required Iterable<Message> searchResults,
  required bool searchFiltering,
}) {
  Iterable<Message> activeLifecycleMessages() sync* {
    yield* messages;
    if (searchFiltering) {
      yield* searchResults;
    }
  }

  return resolveInviteLifecycleTokens(activeLifecycleMessages());
}

ChatTimelineMessageItem? buildMainChatTimelineMessageItem({
  DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
  Map<String, EmailTimelineBody> emailTimelineBodies = const {},
  required Message message,
  ChatTimelineMeetingEmail? meetingEmail,
  RfcEmailGroup? rfcEmailGroup,
  bool includeRfcEmailBodyBlocks = false,
  bool suppressRfcEmailBody = false,
  required Set<String> shownSubjectShares,
  required bool isGroupChat,
  required bool isEmailChat,
  DateTime? staleUnackedCutoff,
  required String? profileJid,
  required String? resolvedEmailSelfJid,
  required String? currentUserId,
  required String selfUserId,
  required String selfDisplayName,
  required String? selfAvatarPath,
  required String? myOccupantJid,
  required String? selfNick,
  required RoomState? roomState,
  required List<RoomMemberSection> roomMemberSections,
  required chat_models.Chat? chat,
  required Map<String, Message> messageById,
  required Map<String, ShareContext> shareContexts,
  required Map<int, String> emailFullHtmlByDeltaId,
  required Set<int> emailFullHtmlUnavailable,
  Set<int> emailFullMessageLoading = const <int>{},
  required Set<String> revokedInviteTokens,
  required Set<String> acceptedInviteTokens,
  required String inviteRoomFallbackLabel,
  required String inviteBodyLabel,
  required String inviteRevokedBodyLabel,
  required String inviteAcceptedBodyLabel,
  String? unavailableEmailContentLabel,
  required String unknownAuthorLabel,
  required String Function(String roomDisplayName) inviteActionLabel,
  bool deriveEmailHtmlIfMissing = true,
  required bool supportsMarkers,
  required bool supportsReceipts,
  required List<String> Function(Message message) attachmentsForMessage,
  FileMetadataData? Function(String metadataId)? metadataFor,
  required List<ReactionPreview> Function(Message message)
  reactionPreviewsForMessage,
  required List<chat_models.Chat> Function(
    ShareContext? context,
    String? chatId,
    String? selfJid,
  )
  participantsForBanner,
  required String? Function(String jid) avatarPathForBareJid,
  required String? Function(String shareId) ownerJidForShare,
  required String Function(MessageError error) errorLabel,
  required String Function(MessageError error, String body) errorLabelWithBody,
}) {
  if (message.retracted) {
    message = message.retractedCopy;
    rfcEmailGroup = null;
  }
  if (message.pseudoMessageType?.isHiddenInviteLifecycle == true) {
    return null;
  }
  final timestamp = message.timestamp;
  if (timestamp == null) {
    return null;
  }
  final author = resolveMainChatTimelineMessageAuthor(
    message: message,
    meetingMailbox: meetingEmail?.mailbox,
    isGroupChat: isGroupChat,
    profileJid: profileJid,
    resolvedEmailSelfJid: resolvedEmailSelfJid,
    selfUserId: selfUserId,
    selfDisplayName: selfDisplayName,
    selfAvatarPath: selfAvatarPath,
    selfNick: selfNick,
    roomState: roomState,
    roomMemberSections: roomMemberSections,
    chat: chat,
    unknownLabel: unknownAuthorLabel,
    avatarPathForBareJid: avatarPathForBareJid,
  );
  final isSelf = author.isSelf;
  final isEmailMessage = message.displayTransportFor(chat).isEmail;
  final replyId = message.storedReplyId;
  final quotedMessage = replyId == null ? null : messageById[replyId];
  final shareContext = message.retracted
      ? null
      : shareContexts[message.stanzaID];
  final bannerParticipants = List<chat_models.Chat>.of(
    participantsForBanner(shareContext, chat?.chatId, currentUserId),
  );
  bool showSubjectHeader = false;
  String? subjectLabel;
  String bodyText = message.body ?? '';
  final rawInviteToken = message.pseudoMessageData?['token'];
  final inviteToken =
      rawInviteToken is String &&
          rawInviteToken.isNotEmpty &&
          rawInviteToken.trim() == rawInviteToken
      ? rawInviteToken
      : null;
  final rawInviteRoom = message.pseudoMessageData?['roomJid'];
  final inviteRoom = rawInviteRoom is String ? rawInviteRoom : null;
  final rawInviteRoomName = message.pseudoMessageData?['roomName'];
  final inviteRoomName = rawInviteRoomName is String
      ? rawInviteRoomName.trim()
      : null;
  final isInvite = message.pseudoMessageType == PseudoMessageType.mucInvite;
  final isInviteRevocation =
      message.pseudoMessageType == PseudoMessageType.mucInviteRevocation;
  final inviteRoomDisplayName = inviteRoomName?.isNotEmpty == true
      ? inviteRoomName!
      : inviteRoomFallbackLabel;
  final inviteAction = inviteActionLabel(inviteRoomDisplayName);
  final inviteAccepted =
      isInvite &&
      inviteToken != null &&
      acceptedInviteTokens.contains(inviteToken);
  final inviteRevoked =
      !inviteAccepted &&
      inviteToken != null &&
      revokedInviteTokens.contains(inviteToken);
  final inviteLabel = inviteAccepted
      ? inviteAcceptedBodyLabel
      : inviteRevoked
      ? inviteRevokedBodyLabel
      : isInvite
      ? inviteBodyLabel
      : inviteRevokedBodyLabel;
  if (shareContext?.subject?.trim().isNotEmpty == true) {
    subjectLabel = shareContext!.subject!.trim();
    if (shownSubjectShares.add(shareContext.shareId)) {
      showSubjectHeader = true;
    }
  } else {
    final split = displaySubjectAndBody(
      message,
      isEmailMessage: isEmailMessage,
    );
    subjectLabel = split.subject;
    bodyText = split.body;
  }
  final rawSubjectLabel = subjectLabel;
  final rawBodyText = bodyText;
  final deltaMessageId = message.deltaMsgId;
  final resolvedForwardHtml = message.retracted
      ? null
      : EmailTimelineBody.resolvedHtmlFor(
          message: message,
          bodies: emailTimelineBodies,
          fullHtmlByDeltaId: emailFullHtmlByDeltaId,
          deriveIfMissing: deriveEmailHtmlIfMissing,
        );
  final emailFullHtmlIsUnavailable =
      deltaMessageId != null &&
      emailFullHtmlUnavailable.contains(deltaMessageId);
  final emailFullMessageIsLoading = _emailFullMessageIsLoading(
    message: message,
    rfcEmailGroup: rfcEmailGroup,
    emailFullMessageLoading: emailFullMessageLoading,
  );
  final candidateEmailDisplay = emailTimelineBodies[message.stanzaID];
  final originalHtmlDerivation =
      candidateEmailDisplay?.matches(message, resolvedForwardHtml) == true
      ? candidateEmailDisplay?.originalHtmlDerivation
      : null;
  final forwardedHtmlText = resolvedForwardHtml == null
      ? null
      : originalHtmlDerivation?.visibleBodyText ??
            emailHtmlVisibleBodyText(
              resolvedForwardHtml,
              deriveIfMissing: deriveEmailHtmlIfMissing,
            );
  final forward = forwardedMessageDisplay(
    subject: subjectLabel,
    body: bodyText,
    email: isEmailMessage,
    htmlMarker:
        isEmailMessage &&
        hasSyntheticForwardHtmlMarker(html: resolvedForwardHtml),
    htmlText: forwardedHtmlText,
  );
  if (forward.subject != subjectLabel ||
      forward.body != bodyText && !forward.inlineAttribution) {
    showSubjectHeader = forward.subject?.trim().isNotEmpty == true;
  }
  subjectLabel = forward.subject;
  bodyText = forward.body;
  late final emailSourceText = EmailTimelineBody.rfcBodyTextFor(
    message: message,
    resolvedHtmlBody: resolvedForwardHtml,
    bodies: emailTimelineBodies,
    deriveIfMissing: deriveEmailHtmlIfMissing,
  );
  if (isEmailMessage) {
    bodyText = message.emailBodyDisplayText(bodyText);
    if (message.hasRfc822BodyContent &&
        HtmlContentCodec.looksLikeCssBodyText(bodyText)) {
      bodyText = emailSourceText;
    }
  }
  if (suppressRfcEmailBody) {
    showSubjectHeader = false;
    subjectLabel = null;
    bodyText = '';
  }
  final attachmentIds = meetingEmail != null
      ? meetingEmail.attachmentSources.keys.toList(growable: false)
      : message.retracted
      ? const <String>[]
      : attachmentsForMessage(message);
  if (!isEmailMessage && bodyText.isNotEmpty && metadataFor != null) {
    for (final id in attachmentIds) {
      final metadata = metadataFor(id);
      if (metadata == null) continue;
      final caption = metadata.xmppAttachmentCaption(bodyText);
      if (caption != bodyText) {
        bodyText = caption ?? '';
        break;
      }
    }
  }
  final hasAttachment = attachmentIds.isNotEmpty;
  final hasRealEmailAttachment = attachmentIds.any(
    (id) => !isLinkMediaFileMetadata(id),
  );
  if (isEmailMessage &&
      !suppressRfcEmailBody &&
      !hasRealEmailAttachment &&
      bodyText.isEmpty) {
    bodyText = EmailTimelineBody.largeHtmlFallback(
      message.body,
      resolvedForwardHtml,
      deriveIfMissing: deriveEmailHtmlIfMissing,
    );
  }
  if (isEmailMessage &&
      hasRealEmailAttachment &&
      bodyText.trim().isNotEmpty &&
      emailSourceText.trim().isEmpty) {
    bodyText = '';
  }
  if (!showSubjectHeader &&
      shareContext == null &&
      subjectLabel?.isNotEmpty == true) {
    showSubjectHeader = true;
  }
  final subjectText = subjectLabel?.trim() ?? '';
  final bodyTextTrimmed = bodyText.trim();
  final isForwardedMessage = looksForwardedMessageText(
    body: rawBodyText,
    subject: rawSubjectLabel,
    markedForward: message.isForwarded,
    senderLabel: forward.senderLabel,
    htmlText: forwardedHtmlText,
  );
  final emailDisplayBody =
      !suppressRfcEmailBody &&
          candidateEmailDisplay != null &&
          candidateEmailDisplay.matches(message, resolvedForwardHtml) &&
          EmailTimelineBody.acceptsDisplay(
            isForwarded: isForwardedMessage,
            body: bodyText,
            hasHtml: resolvedForwardHtml != null,
            hasAttachment: hasRealEmailAttachment,
            original: candidateEmailDisplay.originalText,
            hasForwardEnvelope: candidateEmailDisplay.hasForwardEnvelope,
          )
      ? candidateEmailDisplay
      : null;
  final bodyDuplicatesSubjectBanner =
      meetingEmail == null &&
      showSubjectHeader &&
      subjectText.isNotEmpty &&
      bodyTextTrimmed == subjectText;
  final displayedBody = bodyDuplicatesSubjectBanner ? '' : bodyText;
  final shouldReplaceInviteBody = isInvite || isInviteRevocation;
  final normalizedUnavailableEmailContentLabel = unavailableEmailContentLabel
      ?.trim();
  late final hasRenderableEmailSourceContent =
      isEmailMessage && emailSourceText.trim().isNotEmpty;
  final shouldUseUnavailableEmailContentLabel =
      isEmailMessage &&
      message.error.isNone &&
      !message.retracted &&
      !hasAttachment &&
      deltaMessageId != null &&
      deltaMessageId > 0 &&
      emailFullHtmlIsUnavailable &&
      !hasRenderableEmailSourceContent &&
      bodyTextTrimmed.isEmpty &&
      normalizedUnavailableEmailContentLabel != null &&
      normalizedUnavailableEmailContentLabel.isNotEmpty;
  final emailSourceFallbackText =
      isEmailMessage &&
          emailFullHtmlIsUnavailable &&
          hasRenderableEmailSourceContent &&
          displayedBody.trim().isEmpty &&
          !hasAttachment &&
          !(showSubjectHeader && subjectText.isNotEmpty) &&
          !message.retracted &&
          !message.edited
      ? emailSourceText.trim()
      : '';
  final renderedText = shouldReplaceInviteBody
      ? inviteLabel
      : shouldUseUnavailableEmailContentLabel
      ? normalizedUnavailableEmailContentLabel
      : message.error.isNotNone
      ? bodyText.isNotEmpty
            ? errorLabelWithBody(message.error, bodyTextTrimmed)
            : errorLabel(message.error)
      : emailSourceFallbackText.isNotEmpty
      ? emailSourceFallbackText
      : emailDisplayBody?.text ?? displayedBody;
  final validatedAvailabilityMessage = message
      .validatedCalendarAvailabilityMessage(ownerJidForShare: ownerJidForShare);
  final emailBodyBlocks = !includeRfcEmailBodyBlocks || rfcEmailGroup == null
      ? const <ChatTimelineEmailBodyBlock>[]
      : _rfcEmailBodyBlocksForGroup(
          emailTimelineBodies: emailTimelineBodies,
          group: rfcEmailGroup,
          emailFullHtmlByDeltaId: emailFullHtmlByDeltaId,
          deriveHtmlIfMissing: deriveEmailHtmlIfMissing,
        );
  final resolvedRenderedText = emailBodyBlocks.isEmpty
      ? renderedText
      : emailBodyBlocks
            .map(
              (block) =>
                  (block.emailDisplayBody?.text ?? block.plainText).trim(),
            )
            .where((text) => text.isNotEmpty)
            .join('\n\n');
  final emailVisualKind = _emailVisualKindForTimelineItem(
    emailTimelineBodies: emailTimelineBodies,
    isEmailMessage: isEmailMessage,
    hasAttachments: hasAttachment,
    resolvedHtmlBody: resolvedForwardHtml,
    rfcEmailGroup: rfcEmailGroup,
    emailFullHtmlByDeltaId: emailFullHtmlByDeltaId,
    deriveHtmlIfMissing: deriveEmailHtmlIfMissing,
  );
  final hasRenderableSubjectHeader =
      showSubjectHeader && subjectText.isNotEmpty;
  final shouldForceRowText =
      resolvedRenderedText.trim().isEmpty &&
      (hasAttachment ||
          hasRenderableSubjectHeader ||
          message.retracted ||
          message.edited);
  return ChatTimelineMessageItem(
    id: message.stanzaID,
    createdAt: displayTimeZone.display(timestamp),
    messageModel: message,
    meetingEmail: meetingEmail,
    authorId: author.authorId,
    authorDisplayName: author.authorDisplayName,
    authorAvatarKey: author.authorAvatarKey,
    authorAvatarPath: author.authorAvatarPath,
    delivery: _messageDelivery(message, isEmailMessage: isEmailMessage),
    rowText: shouldForceRowText
        ? (hasRenderableSubjectHeader ? subjectText : ' ')
        : resolvedRenderedText,
    isSelf: isSelf,
    isEmailMessage: isEmailMessage,
    isEmailFullMessageLoading: emailFullMessageIsLoading,
    canSendAgain:
        staleUnackedCutoff != null &&
        message.isStaleUnackedXmppSendAgainCandidate(
          isSelf: isSelf,
          isEmailChat: isEmailChat,
          staleBefore: staleUnackedCutoff,
        ),
    error: message.error,
    trusted: message.trusted,
    renderedText: resolvedRenderedText,
    attachmentIds: attachmentIds,
    edited: message.edited,
    retracted: message.retracted,
    calendarFragment: message.calendarFragment,
    calendarTaskIcs: message.calendarTaskIcs,
    availabilityMessage: validatedAvailabilityMessage,
    quotedMessage: quotedMessage,
    reactions: message.retracted
        ? const []
        : reactionPreviewsForMessage(message),
    shareParticipants: bannerParticipants,
    showSubject: showSubjectHeader,
    subjectLabel: subjectLabel,
    emailRfcGroupKey: rfcEmailGroup == null ? null : message.emailRfcGroupKey,
    isEmailRfcGroupLeader:
        meetingEmail != null ||
        rfcEmailGroup == null ||
        rfcEmailGroup.isLeader(message),
    emailVisualKind: emailVisualKind,
    isForwarded:
        isForwardedMessage &&
        !forward.inlineAttribution &&
        (rfcEmailGroup == null || rfcEmailGroup.isLeader(message)),
    forwardedFromJid: message.forwardedFromJid,
    forwardedOriginalSenderLabel: message.forwardedOriginalSenderLabel,
    forwardedSubjectSenderLabel: forward.senderLabel,
    isInvite: isInvite,
    isInviteRevocation: isInviteRevocation,
    inviteRevoked: inviteRevoked,
    inviteAccepted: inviteAccepted,
    inviteLabel: inviteLabel,
    inviteActionLabel: inviteAction,
    inviteRoom: inviteRoom,
    inviteRoomName: inviteRoomName,
    resolvedHtmlBody: suppressRfcEmailBody ? null : resolvedForwardHtml,
    originalHtmlDerivation: suppressRfcEmailBody
        ? null
        : originalHtmlDerivation,
    emailBodyBlocks: emailBodyBlocks,
    emailDisplayBody: emailDisplayBody,
  );
}

ChatTimelineMessageItem? buildPreviewChatTimelineMessageItem({
  DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
  required Message message,
  required String? messageIdPrefix,
  required Set<String> shownSubjectShares,
  required bool isGroupChat,
  required bool isEmailChat,
  DateTime? staleUnackedCutoff,
  required String? profileJid,
  required String? resolvedEmailSelfJid,
  required String? currentUserId,
  required String selfUserId,
  required String selfDisplayName,
  required String? selfAvatarPath,
  required String? myOccupantJid,
  required String? selfNick,
  required RoomState? roomState,
  required List<RoomMemberSection> roomMemberSections,
  required chat_models.Chat? chat,
  required Map<String, Message> messageById,
  required Map<String, ShareContext> shareContexts,
  required Map<int, String> emailFullHtmlByDeltaId,
  required Set<int> emailFullHtmlUnavailable,
  Set<int> emailFullMessageLoading = const <int>{},
  required Set<String> revokedInviteTokens,
  required Set<String> acceptedInviteTokens,
  required String inviteRoomFallbackLabel,
  required String inviteBodyLabel,
  required String inviteRevokedBodyLabel,
  required String inviteAcceptedBodyLabel,
  String? unavailableEmailContentLabel,
  required String unknownAuthorLabel,
  required String Function(String roomDisplayName) inviteActionLabel,
  bool deriveEmailHtmlIfMissing = true,
  required bool supportsMarkers,
  required bool supportsReceipts,
  required List<String> Function(Message message) attachmentsForMessage,
  FileMetadataData? Function(String metadataId)? metadataFor,
  required List<ReactionPreview> Function(Message message)
  reactionPreviewsForMessage,
  required List<chat_models.Chat> Function(
    ShareContext? context,
    String? chatId,
    String? selfJid,
  )
  participantsForBanner,
  required String? Function(String jid) avatarPathForBareJid,
  required String? Function(String shareId) ownerJidForShare,
  required String Function(MessageError error) errorLabel,
  required String Function(MessageError error, String body) errorLabelWithBody,
}) {
  final timelineItem = buildMainChatTimelineMessageItem(
    displayTimeZone: displayTimeZone,
    message: message,
    shownSubjectShares: shownSubjectShares,
    isGroupChat: isGroupChat,
    isEmailChat: isEmailChat,
    staleUnackedCutoff: staleUnackedCutoff,
    profileJid: profileJid,
    resolvedEmailSelfJid: resolvedEmailSelfJid,
    currentUserId: currentUserId,
    selfUserId: selfUserId,
    selfDisplayName: selfDisplayName,
    selfAvatarPath: selfAvatarPath,
    myOccupantJid: myOccupantJid,
    selfNick: selfNick,
    roomState: roomState,
    roomMemberSections: roomMemberSections,
    chat: chat,
    messageById: messageById,
    shareContexts: shareContexts,
    emailFullHtmlByDeltaId: emailFullHtmlByDeltaId,
    emailFullHtmlUnavailable: emailFullHtmlUnavailable,
    emailFullMessageLoading: emailFullMessageLoading,
    revokedInviteTokens: revokedInviteTokens,
    acceptedInviteTokens: acceptedInviteTokens,
    inviteRoomFallbackLabel: inviteRoomFallbackLabel,
    inviteBodyLabel: inviteBodyLabel,
    inviteRevokedBodyLabel: inviteRevokedBodyLabel,
    inviteAcceptedBodyLabel: inviteAcceptedBodyLabel,
    unavailableEmailContentLabel: unavailableEmailContentLabel,
    unknownAuthorLabel: unknownAuthorLabel,
    inviteActionLabel: inviteActionLabel,
    deriveEmailHtmlIfMissing: deriveEmailHtmlIfMissing,
    supportsMarkers: supportsMarkers,
    supportsReceipts: supportsReceipts,
    metadataFor: metadataFor,
    attachmentsForMessage: attachmentsForMessage,
    reactionPreviewsForMessage: reactionPreviewsForMessage,
    participantsForBanner: participantsForBanner,
    avatarPathForBareJid: avatarPathForBareJid,
    ownerJidForShare: ownerJidForShare,
    errorLabel: errorLabel,
    errorLabelWithBody: errorLabelWithBody,
  );
  if (timelineItem == null) {
    return null;
  }
  final idPrefix = messageIdPrefix?.trim() ?? '';
  if (idPrefix.isEmpty) {
    return timelineItem;
  }
  final previewId = '$idPrefix${message.stanzaID}';
  return _copyChatTimelineMessageItem(
    timelineItem,
    id: previewId,
    messageModel: message.copyWith(stanzaID: previewId),
  );
}

ChatTimelineMessageItem _copyChatTimelineMessageItem(
  ChatTimelineMessageItem item, {
  required String id,
  required Message messageModel,
}) {
  return ChatTimelineMessageItem(
    id: id,
    createdAt: item.createdAt,
    messageModel: messageModel,
    authorId: item.authorId,
    authorDisplayName: item.authorDisplayName,
    authorAvatarKey: item.authorAvatarKey,
    authorAvatarPath: item.authorAvatarPath,
    delivery: item.delivery,
    rowText: item.rowText,
    isSelf: item.isSelf,
    isEmailMessage: item.isEmailMessage,
    isEmailFullMessageLoading: item.isEmailFullMessageLoading,
    canSendAgain: item.canSendAgain,
    error: item.error,
    trusted: item.trusted,
    renderedText: item.renderedText,
    attachmentIds: item.attachmentIds,
    edited: item.edited,
    retracted: item.retracted,
    calendarFragment: item.calendarFragment,
    calendarTaskIcs: item.calendarTaskIcs,
    availabilityMessage: item.availabilityMessage,
    quotedMessage: item.quotedMessage,
    reactions: item.reactions,
    shareParticipants: item.shareParticipants,
    showSubject: item.showSubject,
    subjectLabel: item.subjectLabel,
    emailRfcGroupKey: item.emailRfcGroupKey,
    isEmailRfcGroupLeader: item.isEmailRfcGroupLeader,
    emailVisualKind: item.emailVisualKind,
    isForwarded: item.isForwarded,
    forwardedFromJid: item.forwardedFromJid,
    forwardedOriginalSenderLabel: item.forwardedOriginalSenderLabel,
    forwardedSubjectSenderLabel: item.forwardedSubjectSenderLabel,
    isInvite: item.isInvite,
    isInviteRevocation: item.isInviteRevocation,
    inviteRevoked: item.inviteRevoked,
    inviteAccepted: item.inviteAccepted,
    inviteLabel: item.inviteLabel,
    inviteActionLabel: item.inviteActionLabel,
    inviteRoom: item.inviteRoom,
    inviteRoomName: item.inviteRoomName,
    resolvedHtmlBody: item.resolvedHtmlBody,
    originalHtmlDerivation: item.originalHtmlDerivation,
    emailBodyBlocks: item.emailBodyBlocks,
  );
}

ChatTimelineEmailVisualKind _emailVisualKindForTimelineItem({
  required Map<String, EmailTimelineBody> emailTimelineBodies,
  required bool isEmailMessage,
  required bool hasAttachments,
  required String? resolvedHtmlBody,
  required RfcEmailGroup? rfcEmailGroup,
  required Map<int, String> emailFullHtmlByDeltaId,
  required bool deriveHtmlIfMissing,
}) {
  if (!isEmailMessage) {
    return ChatTimelineEmailVisualKind.none;
  }
  if (hasAttachments || rfcEmailGroup?.hasAnyAttachments == true) {
    return ChatTimelineEmailVisualKind.attachment;
  }
  if (rfcEmailGroup != null &&
      _rfcEmailGroupHasHtml(
        emailTimelineBodies: emailTimelineBodies,
        group: rfcEmailGroup,
        emailFullHtmlByDeltaId: emailFullHtmlByDeltaId,
        deriveHtmlIfMissing: deriveHtmlIfMissing,
      )) {
    return ChatTimelineEmailVisualKind.html;
  }
  if (_emailBodyHasHtml(resolvedHtmlBody: resolvedHtmlBody)) {
    return ChatTimelineEmailVisualKind.html;
  }
  return ChatTimelineEmailVisualKind.plainText;
}

bool _rfcEmailGroupHasHtml({
  required Map<String, EmailTimelineBody> emailTimelineBodies,
  required RfcEmailGroup group,
  required Map<int, String> emailFullHtmlByDeltaId,
  required bool deriveHtmlIfMissing,
}) {
  for (final source in group.bodySources) {
    final resolvedHtmlBody = EmailTimelineBody.resolvedHtmlFor(
      message: source,
      bodies: emailTimelineBodies,
      fullHtmlByDeltaId: emailFullHtmlByDeltaId,
      deriveIfMissing: deriveHtmlIfMissing,
    );
    if (_emailBodyHasHtml(resolvedHtmlBody: resolvedHtmlBody)) {
      return true;
    }
  }
  return false;
}

bool _emailBodyHasHtml({required String? resolvedHtmlBody}) {
  final normalizedHtmlBody = HtmlContentCodec.normalizeHtml(resolvedHtmlBody);
  return normalizedHtmlBody != null;
}

bool _emailFullMessageIsLoading({
  required Message message,
  required RfcEmailGroup? rfcEmailGroup,
  required Set<int> emailFullMessageLoading,
}) {
  if (_messageFullMessageIsLoading(message, emailFullMessageLoading)) {
    return true;
  }
  if (rfcEmailGroup == null) {
    return false;
  }
  return rfcEmailGroup.messages.any(
    (source) => _messageFullMessageIsLoading(source, emailFullMessageLoading),
  );
}

bool _messageFullMessageIsLoading(
  Message message,
  Set<int> emailFullMessageLoading,
) {
  final deltaMessageId = message.deltaMsgId;
  return message.isEmailBacked &&
      deltaMessageId != null &&
      emailFullMessageLoading.contains(deltaMessageId);
}

List<ChatTimelineEmailBodyBlock> _rfcEmailBodyBlocksForGroup({
  required Map<String, EmailTimelineBody> emailTimelineBodies,
  required RfcEmailGroup group,
  required Map<int, String> emailFullHtmlByDeltaId,
  required bool deriveHtmlIfMissing,
}) {
  final blocks = <ChatTimelineEmailBodyBlock>[];
  for (final source in group.bodySources) {
    final resolvedHtmlBody = EmailTimelineBody.resolvedHtmlFor(
      message: source,
      bodies: emailTimelineBodies,
      fullHtmlByDeltaId: emailFullHtmlByDeltaId,
      deriveIfMissing: deriveHtmlIfMissing,
    );
    final plainText = EmailTimelineBody.rfcBodyTextFor(
      message: source,
      resolvedHtmlBody: resolvedHtmlBody,
      bodies: emailTimelineBodies,
      deriveIfMissing: deriveHtmlIfMissing,
    );
    final candidateEmailDisplay = emailTimelineBodies[source.stanzaID];
    final originalHtmlDerivation =
        candidateEmailDisplay?.matches(source, resolvedHtmlBody) == true
        ? candidateEmailDisplay?.originalHtmlDerivation
        : null;
    final isForwarded =
        hasSyntheticForwardHtmlMarker(html: resolvedHtmlBody) ||
        hasForwardedBodyHeader(
          originalHtmlDerivation?.visibleBodyText ??
              emailHtmlVisibleBodyText(
                resolvedHtmlBody,
                deriveIfMissing: deriveHtmlIfMissing,
              ),
        ) ||
        looksForwardedMessage(
          message: source,
          bodyText: source.body ?? '',
          subjectLabel: source.subject,
        );
    final emailDisplayBody =
        plainText.trim().isNotEmpty &&
            (!isForwarded ||
                candidateEmailDisplay != null &&
                    EmailTimelineBody.matchesForwardText(
                      hasForwardEnvelope:
                          candidateEmailDisplay.hasForwardEnvelope,
                      original: candidateEmailDisplay.originalText,
                      body: plainText,
                    )) &&
            candidateEmailDisplay?.matches(source, resolvedHtmlBody) == true
        ? candidateEmailDisplay
        : null;
    if (plainText.trim().isEmpty &&
        HtmlContentCodec.normalizeHtml(resolvedHtmlBody) == null) {
      continue;
    }
    blocks.add(
      ChatTimelineEmailBodyBlock(
        sourceMessageId: source.stanzaID,
        sourceDeltaMsgId: source.deltaMsgId,
        plainText: emailDisplayBody?.originalText ?? plainText,
        resolvedHtmlBody: resolvedHtmlBody,
        originalHtmlDerivation: originalHtmlDerivation,
        emailDisplayBody: emailDisplayBody,
      ),
    );
  }
  return List<ChatTimelineEmailBodyBlock>.unmodifiable(blocks);
}

String _resolveTimelineMessageAvatarKey({
  required Message message,
  required Occupant? occupant,
  required String unknownLabel,
}) {
  final occupantNick = occupant?.nick.trim();
  if (occupantNick != null && occupantNick.isNotEmpty) {
    return occupantNick;
  }
  final senderNick = addressResourcePart(message.senderJid)?.trim();
  if (senderNick != null && senderNick.isNotEmpty) {
    return senderNick;
  }
  final unknown = unknownLabel.trim();
  if (unknown.isNotEmpty) {
    return unknown;
  }
  return '?';
}

ChatTimelineMessageDelivery _messageDelivery(
  Message message, {
  required bool isEmailMessage,
}) {
  if (message.hasDeliveryFailure) {
    return ChatTimelineMessageDelivery.failed;
  }
  if (isEmailMessage) {
    if (message.received || message.displayed) {
      return ChatTimelineMessageDelivery.received;
    }
    if (message.acked) {
      return ChatTimelineMessageDelivery.sent;
    }
    return ChatTimelineMessageDelivery.pending;
  }
  if (message.displayed) {
    return ChatTimelineMessageDelivery.read;
  }
  if (message.received) {
    return ChatTimelineMessageDelivery.received;
  }
  if (message.acked) {
    return ChatTimelineMessageDelivery.sent;
  }
  return ChatTimelineMessageDelivery.pending;
}

bool _sameOccupantNick(String left, String right) {
  final normalizedLeft = _normalizeMemberNickname(left);
  final normalizedRight = _normalizeMemberNickname(right);
  if (normalizedLeft.isEmpty || normalizedRight.isEmpty) {
    return false;
  }
  return normalizedLeft == normalizedRight;
}

bool _matchesExactRoomMemberSenderNick({
  required Occupant memberOccupant,
  required String senderNick,
}) {
  final candidates = <String>[
    memberOccupant.nick,
    _resourcePart(memberOccupant.occupantId),
  ];
  for (final candidate in candidates) {
    if (_sameOccupantNick(candidate, senderNick)) {
      return true;
    }
  }
  return false;
}

bool _matchesDerivedRoomMemberSenderAlias({
  required Occupant memberOccupant,
  required String senderNick,
}) {
  final occupantNickLocalPart = addressLocalPart(memberOccupant.nick);
  if (occupantNickLocalPart != null &&
      _sameOccupantNick(occupantNickLocalPart, senderNick)) {
    return true;
  }
  final realJidLocalPart = addressLocalPart(memberOccupant.realJid);
  if (realJidLocalPart != null &&
      _sameOccupantNick(realJidLocalPart, senderNick)) {
    return true;
  }
  return false;
}

String _normalizeMemberNickname(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  return trimmed
      .toLowerCase()
      .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _resourcePart(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return '';
  }
  final parsed = parseJid(trimmed);
  if (parsed != null && parsed.resource.trim().isNotEmpty) {
    return parsed.resource.trim();
  }
  final slashIndex = trimmed.indexOf('/');
  if (slashIndex == -1 || slashIndex == trimmed.length - 1) {
    return '';
  }
  return trimmed.substring(slashIndex + 1).trim();
}
