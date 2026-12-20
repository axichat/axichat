// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/models/calendar_availability_message.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/chat/models/email_timeline_body.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/models/chat_models.dart' as chat_models;

extension ChatTimelineMessageStatus on Message {
  bool get hasDeliveryFailure =>
      hasTimelineError &&
      !(isUndecryptedOmemoPlaceholder &&
          (received || displayed) &&
          (omemoEnvelopeDigest != null ||
              (error != MessageError.omemoSessionRepairRequired &&
                  error != MessageError.omemoCompromisedDevice)));

  bool get hasTimelineError =>
      error.isNotNone &&
      !isUnavailableEncryptedHistory &&
      (isEmailBacked || error != MessageError.notEncryptedForDevice);
}

sealed class ChatTimelineItem {
  const ChatTimelineItem({required this.id, required this.createdAt});

  final String id;
  final DateTime createdAt;
}

sealed class ChatTimelineSpecialItem extends ChatTimelineItem {
  const ChatTimelineSpecialItem({required super.id, required super.createdAt});
}

final class ChatTimelineSystemStatusItem extends ChatTimelineSpecialItem {
  const ChatTimelineSystemStatusItem({
    required super.id,
    required super.createdAt,
    required this.label,
  });

  final String label;
}

final class ChatTimelineRelatedHistoryItem extends ChatTimelineSpecialItem {
  const ChatTimelineRelatedHistoryItem({
    required super.id,
    required super.createdAt,
    required this.sources,
  });

  final List<RelatedChatHistoryPreview> sources;
}

enum ChatTimelineMessageDelivery { none, pending, sent, received, read, failed }

enum ChatTimelineEmailVisualKind {
  none,
  plainText,
  html,
  attachment;

  bool get requiresEmailBoundary => this == attachment;
}

final class ChatTimelineEmailBodyBlock {
  const ChatTimelineEmailBodyBlock({
    required this.sourceMessageId,
    required this.sourceDeltaMsgId,
    required this.plainText,
    required this.resolvedHtmlBody,
    this.originalHtmlDerivation,
    this.emailDisplayBody,
  });

  final String sourceMessageId;
  final int? sourceDeltaMsgId;
  final String plainText;
  final String? resolvedHtmlBody;
  final EmailHtmlDerivation? originalHtmlDerivation;
  final EmailTimelineBody? emailDisplayBody;
}

final class ChatTimelineMeetingEmail {
  const ChatTimelineMeetingEmail({
    required this.source,
    required this.mailbox,
    required this.calendarAttachmentIds,
    required this.attachmentSources,
    required this.messages,
    required this.originalHtmlAvailability,
  });

  final Message source;
  final String mailbox;
  final Set<String> calendarAttachmentIds;
  final Map<String, Message> attachmentSources;
  final List<Message> messages;

  final EmailHtmlAvailability originalHtmlAvailability;

  bool get hasOriginalHtml =>
      originalHtmlAvailability == EmailHtmlAvailability.available;

  bool get hasUnloadedParts {
    if (originalHtmlAvailability == EmailHtmlAvailability.unchecked) {
      return true;
    }
    if (source.emailPartRoot == null) return false;
    final ids = messages
        .map((message) => message.storedEmailPartIds)
        .nonNulls
        .singleOrNull;
    if (ids == null) return true;
    return !messages
        .map((message) => message.deltaMsgId)
        .toSet()
        .containsAll(ids);
  }

  bool get needsDownload => messages.any(
    (part) =>
        part.needsEmailContentDownload &&
        (part.rfc822BodyStatus.isPendingDownload ||
            part.hasGeneratedEmailAttachmentCaption ||
            (part.body?.trim().isEmpty != false && !hasOriginalHtml)),
  );
}

final class ChatTimelineMessageItem extends ChatTimelineItem {
  const ChatTimelineMessageItem({
    required super.id,
    required super.createdAt,
    required this.messageModel,
    required this.authorId,
    required this.authorDisplayName,
    required this.authorAvatarKey,
    required this.authorAvatarPath,
    required this.delivery,
    required this.rowText,
    required this.isSelf,
    required this.isEmailMessage,
    required this.canSendAgain,
    required this.error,
    required this.trusted,
    required this.renderedText,
    required this.attachmentIds,
    required this.edited,
    required this.retracted,
    required this.calendarFragment,
    required this.calendarTaskIcs,
    required this.availabilityMessage,
    required this.quotedMessage,
    required this.reactions,
    required this.shareParticipants,
    required this.showSubject,
    required this.subjectLabel,
    required this.emailRfcGroupKey,
    required this.isEmailRfcGroupLeader,
    required this.emailVisualKind,
    required this.isForwarded,
    required this.forwardedFromJid,
    required this.forwardedOriginalSenderLabel,
    required this.forwardedSubjectSenderLabel,
    required this.isInvite,
    required this.isInviteRevocation,
    required this.inviteRevoked,
    required this.inviteAccepted,
    required this.inviteLabel,
    required this.inviteActionLabel,
    required this.inviteRoom,
    required this.inviteRoomName,
    required this.resolvedHtmlBody,
    required this.emailBodyBlocks,
    this.isEmailFullMessageLoading = false,
    this.originalHtmlDerivation,
    this.emailDisplayBody,
    this.meetingEmail,
  });

  final Message messageModel;
  final String authorId;
  final String authorDisplayName;
  final String authorAvatarKey;
  final String? authorAvatarPath;
  final ChatTimelineMessageDelivery delivery;
  final String rowText;
  final bool isSelf;
  final bool isEmailMessage;
  final bool isEmailFullMessageLoading;
  final bool canSendAgain;
  final MessageError error;
  final bool? trusted;
  final String renderedText;
  final List<String> attachmentIds;
  final bool edited;
  final bool retracted;
  final CalendarFragment? calendarFragment;
  final CalendarTask? calendarTaskIcs;
  final CalendarAvailabilityMessage? availabilityMessage;
  final Message? quotedMessage;
  final List<ReactionPreview> reactions;
  final List<chat_models.Chat> shareParticipants;
  final bool showSubject;
  final String? subjectLabel;
  final String? emailRfcGroupKey;
  final bool isEmailRfcGroupLeader;
  final ChatTimelineEmailVisualKind emailVisualKind;
  final bool isForwarded;
  final String? forwardedFromJid;
  final String? forwardedOriginalSenderLabel;
  final String? forwardedSubjectSenderLabel;
  final bool isInvite;
  final bool isInviteRevocation;
  final bool inviteRevoked;
  final bool inviteAccepted;
  final String inviteLabel;
  final String inviteActionLabel;
  final String? inviteRoom;
  final String? inviteRoomName;
  final String? resolvedHtmlBody;
  final EmailHtmlDerivation? originalHtmlDerivation;
  final List<ChatTimelineEmailBodyBlock> emailBodyBlocks;
  final EmailTimelineBody? emailDisplayBody;
  final ChatTimelineMeetingEmail? meetingEmail;

  String? get groupedInvitationText {
    if (meetingEmail == null || emailBodyBlocks.isEmpty || retracted) {
      return null;
    }
    final body = emailBodyBlocks
        .map((block) => block.plainText.trim())
        .where((text) => text.isNotEmpty)
        .join('\n\n');
    if (body.isEmpty) return null;
    return ChatSubjectCodec.readableText(subject: subjectLabel, body: body);
  }

  bool get canRetry =>
      isSelf &&
      delivery == ChatTimelineMessageDelivery.failed &&
      !retracted &&
      !messageModel.isUndecryptedOmemoPlaceholder;

  bool get inviteJoinActionEnabled => isInvite && !inviteRevoked;

  bool get inviteRevokeActionEnabled =>
      isInvite && isSelf && !inviteRevoked && !inviteAccepted;
}

bool chatTimelineItemsShouldChain(
  ChatTimelineItem current,
  ChatTimelineItem? neighbor,
) {
  if (current is! ChatTimelineMessageItem ||
      neighbor is! ChatTimelineMessageItem) {
    return false;
  }
  if (neighbor.authorId != current.authorId) {
    return false;
  }
  if (neighbor.createdAt.year != current.createdAt.year ||
      neighbor.createdAt.month != current.createdAt.month ||
      neighbor.createdAt.day != current.createdAt.day) {
    return false;
  }
  if (!current.messageModel.isMailingListEmail &&
      !neighbor.messageModel.isMailingListEmail &&
      !current.emailVisualKind.requiresEmailBoundary &&
      !neighbor.emailVisualKind.requiresEmailBoundary) {
    return true;
  }
  final currentGroupKey = current.emailRfcGroupKey?.trim();
  final neighborGroupKey = neighbor.emailRfcGroupKey?.trim();
  return currentGroupKey != null &&
      currentGroupKey.isNotEmpty &&
      currentGroupKey == neighborGroupKey;
}

final class ChatTimelineUnreadDividerItem extends ChatTimelineSpecialItem {
  const ChatTimelineUnreadDividerItem({
    required super.id,
    required super.createdAt,
    required this.label,
  });

  final String label;
}

final class ChatTimelineEmptyStateItem extends ChatTimelineSpecialItem {
  const ChatTimelineEmptyStateItem({
    required super.id,
    required super.createdAt,
    required this.label,
  });

  final String label;
}
