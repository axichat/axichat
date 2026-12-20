// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models/message_models.dart';

enum ChatMessageKey {
  verificationRepairRequested,
  messageErrorServiceUnavailable,
  messageErrorServerNotFound,
  messageErrorServerTimeout,
  messageErrorUnknown,
  messageErrorNotEncryptedForDevice,
  messageErrorMalformedKey,
  messageErrorUnknownSignedPrekey,
  messageErrorNoDeviceSession,
  messageErrorSkippingTooManyKeys,
  messageErrorInvalidHmac,
  messageErrorMalformedCiphertext,
  messageErrorNoKeyMaterial,
  messageErrorNoDecryptionKey,
  messageErrorInvalidKex,
  messageErrorUnknownOmemo,
  messageErrorInvalidAffixElements,
  messageErrorEmptyDeviceList,
  messageErrorOmemoUnsupported,
  messageErrorEncryptionFailure,
  messageErrorInvalidEnvelope,
  messageErrorFileDownloadFailure,
  messageErrorFileUploadFailure,
  messageErrorFileDecryptionFailure,
  messageErrorFileEncryptionFailure,
  messageErrorPlaintextFileInOmemo,
  messageErrorEmailSendFailure,
  messageErrorEmailAttachmentTooLarge,
  messageErrorEmailRecipientRejected,
  messageErrorEmailAuthenticationFailed,
  messageErrorEmailBounced,
  messageErrorEmailThrottled,
  messageErrorNotDelivered,
  messageErrorOmemoOwnDeviceUnavailable,
  messageErrorOmemoRecipientUnavailable,
  messageErrorOmemoRecipientKeyUnavailable,
  messageErrorOmemoUntrustedDevice,
  messageErrorOmemoCompromisedDevice,
  messageErrorOmemoSessionRepairRequired,
  messageErrorOmemoTooManyDevices,
  messageErrorOmemoPreparationTimedOut,
  chatComposerEmptyMessage,
  chatComposerEmailUnavailable,
  externalSendingUnavailable,
  chatComposerFileUploadUnavailable,
  chatAttachmentTooLargeMessageDefault,
  chatComposerSelectRecipient,
  chatComposerEmailRecipientUnavailable,
  chatComposerAttachmentBundleFailed,
  chatComposerEmailAttachmentRecipientRequired,
  chatEmailOfflineRetryMessage,
  settingsSyncFailure,
  chatAttachmentSendFailed,
  chatComposerSendFailed,
  messageXmppContentTooLong,
  messageEmailSubjectTooLong,
  messageReactionLimitReached,
  chatAxichatInvitePreferenceFailed,
  draftConflictSendBlocked,
  draftSendInProgress,
  chatComposerPartialSendWarning,
  emailSubmissionUnknown,
  emailSubmissionLocalRecordFailed,
  chatEmailResendFailedDetails,
  chatDraftSaved,
  chatDraftSaveFailed,
  chatMembersLoading,
  chatInvitePermissionDenied,
  chatInviteDomainRestricted,
  chatInviteAlreadyMember,
  chatInviteSent,
  chatInviteSendFailed,
  chatInviteRevoked,
  chatInviteRevokeFailed,
  chatInviteJoinSuccess,
  chatInviteJoinFailed,
  chatNicknameUpdated,
  chatNicknameUpdateFailed,
  chatLeaveRoomFailed,
  chatDestroyRoomFailed,
  chatRoomAvatarPermissionDenied,
  chatRoomAvatarUpdated,
  chatRoomAvatarUpdateFailed,
  chatPinPermissionDenied,
  chatPinMessageUnavailable,
  chatPinnedMissingMessage,
  chatHistoryTargetUnavailable,
  chatMessageAlreadyPinned,
  chatMessagePinned,
  chatMessageUnpinned,
  chatForwardInviteForbidden,
  chatMessageSentAgain,
  chatMessageForwarded,
  chatMessageForwardFailed,
  emailReaderDownloadRequired,
  chatMessageAddedToFolder,
  chatMessageAddToFolderFailed,
  chatModerationRequested,
  chatModerationFailed,
  fanOutErrorNoRecipients,
  fanOutErrorResolveFailed,
  fanOutErrorTooManyRecipients,
  fanOutErrorEmptyMessage,
  calendarTaskShareSendFailed,
  chatSpamUpdateFailed,
  providerSpamMoveFailed,
}

extension ChatMessageKeyL10n on ChatMessageKey {
  String label(
    AppLocalizations l10n, {
    String? moderationAction,
    String? moderationTarget,
  }) => switch (this) {
    ChatMessageKey.chatSpamUpdateFailed => l10n.chatSpamUpdateFailed,
    ChatMessageKey.providerSpamMoveFailed => l10n.providerSpamMoveFailed,
    ChatMessageKey.emailSubmissionUnknown => l10n.emailSubmissionUnknown,
    ChatMessageKey.emailSubmissionLocalRecordFailed =>
      l10n.emailSubmissionLocalRecordFailed,
    ChatMessageKey.verificationRepairRequested =>
      l10n.verificationRepairRequested,
    ChatMessageKey.messageErrorServiceUnavailable =>
      l10n.messageErrorServiceUnavailable,
    ChatMessageKey.messageErrorServerNotFound =>
      l10n.messageErrorServerNotFound,
    ChatMessageKey.messageErrorServerTimeout => l10n.messageErrorServerTimeout,
    ChatMessageKey.messageErrorUnknown => l10n.messageErrorUnknown,
    ChatMessageKey.messageErrorNotEncryptedForDevice =>
      l10n.messageErrorNotEncryptedForDevice,
    ChatMessageKey.messageErrorMalformedKey => l10n.messageErrorMalformedKey,
    ChatMessageKey.messageErrorUnknownSignedPrekey =>
      l10n.messageErrorUnknownSignedPrekey,
    ChatMessageKey.messageErrorNoDeviceSession =>
      l10n.messageErrorNoDeviceSession,
    ChatMessageKey.messageErrorSkippingTooManyKeys =>
      l10n.messageErrorSkippingTooManyKeys,
    ChatMessageKey.messageErrorInvalidHmac => l10n.messageErrorInvalidHmac,
    ChatMessageKey.messageErrorMalformedCiphertext =>
      l10n.messageErrorMalformedCiphertext,
    ChatMessageKey.messageErrorNoKeyMaterial => l10n.messageErrorNoKeyMaterial,
    ChatMessageKey.messageErrorNoDecryptionKey =>
      l10n.messageErrorNoDecryptionKey,
    ChatMessageKey.messageErrorInvalidKex => l10n.messageErrorInvalidKex,
    ChatMessageKey.messageErrorUnknownOmemo => l10n.messageErrorUnknownOmemo,
    ChatMessageKey.messageErrorInvalidAffixElements =>
      l10n.messageErrorInvalidAffixElements,
    ChatMessageKey.messageErrorEmptyDeviceList =>
      l10n.messageErrorEmptyDeviceList,
    ChatMessageKey.messageErrorOmemoUnsupported =>
      l10n.messageErrorOmemoUnsupported,
    ChatMessageKey.messageErrorEncryptionFailure =>
      l10n.messageErrorEncryptionFailure,
    ChatMessageKey.messageErrorInvalidEnvelope =>
      l10n.messageErrorInvalidEnvelope,
    ChatMessageKey.messageErrorFileDownloadFailure =>
      l10n.messageErrorFileDownloadFailure,
    ChatMessageKey.messageErrorFileUploadFailure =>
      l10n.messageErrorFileUploadFailure,
    ChatMessageKey.messageErrorFileDecryptionFailure =>
      l10n.messageErrorFileDecryptionFailure,
    ChatMessageKey.messageErrorFileEncryptionFailure =>
      l10n.messageErrorFileEncryptionFailure,
    ChatMessageKey.messageErrorPlaintextFileInOmemo =>
      l10n.messageErrorPlaintextFileInOmemo,
    ChatMessageKey.messageErrorEmailSendFailure =>
      l10n.messageErrorEmailSendFailure,
    ChatMessageKey.messageErrorEmailAttachmentTooLarge =>
      l10n.messageErrorEmailAttachmentTooLarge,
    ChatMessageKey.messageErrorEmailRecipientRejected =>
      l10n.messageErrorEmailRecipientRejected,
    ChatMessageKey.messageErrorEmailAuthenticationFailed =>
      l10n.messageErrorEmailAuthenticationFailed,
    ChatMessageKey.messageErrorEmailBounced => l10n.messageErrorEmailBounced,
    ChatMessageKey.messageErrorEmailThrottled =>
      l10n.messageErrorEmailThrottled,
    ChatMessageKey.messageErrorNotDelivered => l10n.messageErrorNotDelivered,
    ChatMessageKey.messageErrorOmemoOwnDeviceUnavailable =>
      l10n.messageErrorOmemoOwnDeviceUnavailable,
    ChatMessageKey.messageErrorOmemoRecipientUnavailable =>
      l10n.messageErrorOmemoRecipientUnavailable,
    ChatMessageKey.messageErrorOmemoRecipientKeyUnavailable =>
      l10n.messageErrorOmemoRecipientKeyUnavailable,
    ChatMessageKey.messageErrorOmemoUntrustedDevice =>
      l10n.messageErrorOmemoUntrustedDevice,
    ChatMessageKey.messageErrorOmemoCompromisedDevice =>
      l10n.messageErrorOmemoCompromisedDevice,
    ChatMessageKey.messageErrorOmemoSessionRepairRequired =>
      MessageError.omemoSessionRepairRequired.label(l10n),
    ChatMessageKey.messageErrorOmemoTooManyDevices =>
      MessageError.omemoTooManyDevices.label(l10n),
    ChatMessageKey.messageErrorOmemoPreparationTimedOut =>
      MessageError.omemoPreparationTimedOut.label(l10n),
    ChatMessageKey.chatComposerEmptyMessage => l10n.chatComposerEmptyMessage,
    ChatMessageKey.chatComposerEmailUnavailable =>
      l10n.chatComposerEmailUnavailable,
    ChatMessageKey.externalSendingUnavailable =>
      l10n.conversationAccountSendingDenied,
    ChatMessageKey.chatComposerFileUploadUnavailable =>
      l10n.chatComposerFileUploadUnavailable,
    ChatMessageKey.chatAttachmentTooLargeMessageDefault =>
      l10n.chatAttachmentTooLargeMessageDefault,
    ChatMessageKey.chatComposerSelectRecipient =>
      l10n.chatComposerSelectRecipient,
    ChatMessageKey.chatComposerEmailRecipientUnavailable =>
      l10n.chatComposerEmailRecipientUnavailable,
    ChatMessageKey.chatComposerAttachmentBundleFailed =>
      l10n.chatComposerAttachmentBundleFailed,
    ChatMessageKey.chatComposerEmailAttachmentRecipientRequired =>
      l10n.chatComposerEmailAttachmentRecipientRequired,
    ChatMessageKey.chatEmailOfflineRetryMessage =>
      l10n.chatEmailOfflineRetryMessage,
    ChatMessageKey.settingsSyncFailure => l10n.settingsSyncFailureMessage,
    ChatMessageKey.chatAttachmentSendFailed => l10n.chatAttachmentSendFailed,
    ChatMessageKey.chatComposerSendFailed => l10n.chatComposerSendFailed,
    ChatMessageKey.messageXmppContentTooLong => l10n.messageXmppContentTooLong,
    ChatMessageKey.messageEmailSubjectTooLong =>
      l10n.messageEmailSubjectTooLong,
    ChatMessageKey.messageReactionLimitReached =>
      l10n.messageReactionLimitReached,
    ChatMessageKey.chatAxichatInvitePreferenceFailed =>
      l10n.chatAxichatInvitePreferenceFailed,
    ChatMessageKey.draftConflictSendBlocked => l10n.draftConflictSendBlocked,
    ChatMessageKey.draftSendInProgress => l10n.draftSendInProgress,
    ChatMessageKey.chatComposerPartialSendWarning =>
      l10n.chatComposerPartialSendWarning,
    ChatMessageKey.chatEmailResendFailedDetails =>
      l10n.chatEmailResendFailedDetails,
    ChatMessageKey.chatDraftSaved => l10n.chatDraftSaved,
    ChatMessageKey.chatDraftSaveFailed => l10n.chatDraftSaveFailed,
    ChatMessageKey.chatMembersLoading => l10n.chatMembersLoading,
    ChatMessageKey.chatInvitePermissionDenied =>
      l10n.chatInvitePermissionDenied,
    ChatMessageKey.chatInviteDomainRestricted =>
      l10n.chatInviteDomainRestricted,
    ChatMessageKey.chatInviteAlreadyMember => l10n.chatInviteAlreadyMember,
    ChatMessageKey.chatInviteSent => l10n.chatInviteSent,
    ChatMessageKey.chatInviteSendFailed => l10n.chatInviteSendFailed,
    ChatMessageKey.chatInviteRevoked => l10n.chatInviteRevoked,
    ChatMessageKey.chatInviteRevokeFailed => l10n.chatInviteRevokeFailed,
    ChatMessageKey.chatInviteJoinSuccess => l10n.chatInviteJoinSuccess,
    ChatMessageKey.chatInviteJoinFailed => l10n.chatInviteJoinFailed,
    ChatMessageKey.chatNicknameUpdated => l10n.chatNicknameUpdated,
    ChatMessageKey.chatNicknameUpdateFailed => l10n.chatNicknameUpdateFailed,
    ChatMessageKey.chatLeaveRoomFailed => l10n.chatLeaveRoomFailed,
    ChatMessageKey.chatDestroyRoomFailed => l10n.chatDestroyRoomFailed,
    ChatMessageKey.chatRoomAvatarPermissionDenied =>
      l10n.chatRoomAvatarPermissionDenied,
    ChatMessageKey.chatRoomAvatarUpdated => l10n.chatRoomAvatarUpdated,
    ChatMessageKey.chatRoomAvatarUpdateFailed =>
      l10n.chatRoomAvatarUpdateFailed,
    ChatMessageKey.chatPinPermissionDenied => l10n.chatPinPermissionDenied,
    ChatMessageKey.chatPinMessageUnavailable => l10n.chatPinMessageUnavailable,
    ChatMessageKey.chatPinnedMissingMessage => l10n.chatPinnedMissingMessage,
    ChatMessageKey.chatHistoryTargetUnavailable =>
      l10n.chatHistoryTargetUnavailable,
    ChatMessageKey.chatMessageAlreadyPinned => l10n.chatMessageAlreadyPinned,
    ChatMessageKey.chatMessagePinned => l10n.chatMessagePinned,
    ChatMessageKey.chatMessageUnpinned => l10n.chatMessageUnpinned,
    ChatMessageKey.chatForwardInviteForbidden =>
      l10n.chatForwardInviteForbidden,
    ChatMessageKey.chatMessageSentAgain => l10n.chatMessageSentAgain,
    ChatMessageKey.chatMessageForwarded => l10n.chatMessageForwarded,
    ChatMessageKey.chatMessageForwardFailed => l10n.chatMessageForwardFailed,
    ChatMessageKey.emailReaderDownloadRequired =>
      l10n.emailReaderDownloadRequired,
    ChatMessageKey.chatMessageAddedToFolder => l10n.chatMessageAddedToFolder,
    ChatMessageKey.chatMessageAddToFolderFailed =>
      l10n.chatMessageAddToFolderFailed,
    ChatMessageKey.chatModerationRequested => l10n.chatModerationRequested(
      moderationAction ?? '',
      moderationTarget ?? '',
    ),
    ChatMessageKey.chatModerationFailed => l10n.chatModerationFailed,
    ChatMessageKey.fanOutErrorNoRecipients => l10n.fanOutErrorNoRecipients,
    ChatMessageKey.fanOutErrorResolveFailed => l10n.fanOutErrorResolveFailed,
    ChatMessageKey.fanOutErrorTooManyRecipients =>
      l10n.fanOutErrorTooManyRecipients(composeRecipientLimit),
    ChatMessageKey.fanOutErrorEmptyMessage => l10n.fanOutErrorEmptyMessage,
    ChatMessageKey.calendarTaskShareSendFailed =>
      l10n.calendarTaskShareSendFailed,
  };
}
