// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/calendar/models/calendar_availability_message.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_task_ics_message.dart';
import 'package:axichat/src/calendar/interop/calendar_task_ics_codec.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/message_links.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/util/delta_message_ids.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models/database_converters.dart';
import 'package:axichat/src/storage/models/chat_models.dart';
import 'package:axichat/src/storage/models/file_models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:drift/drift.dart' hide JsonKey;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:omemo_dart/omemo_dart.dart' as omemo;
import 'package:uuid/uuid.dart';
import 'package:uuid/validation.dart';

part 'message_models.freezed.dart';

const uuid = Uuid();

const multiDeviceSyncSubject = 'multi device synchronization';
const multiDeviceSyncBodyPrefix =
    'this message is used to synchronize data between your devices';

bool isMultiDeviceSyncMessage({
  required String? subject,
  required String? body,
}) {
  final normalizedSubject = subject?.trim().toLowerCase();
  if (normalizedSubject != multiDeviceSyncSubject) {
    return false;
  }
  final normalizedBody = body?.trim().toLowerCase();
  return normalizedBody?.startsWith(multiDeviceSyncBodyPrefix) == true;
}

bool isHiddenInternalMultiDeviceSyncMessage({
  required String? subject,
  required String? body,
  required String senderJid,
  required String peerJid,
  required String accountJid,
  required bool received,
}) {
  if (received) {
    return false;
  }
  if (!sameNormalizedAddressValue(senderJid, peerJid) ||
      !sameNormalizedAddressValue(senderJid, accountJid)) {
    return false;
  }
  return isMultiDeviceSyncMessage(subject: subject, body: body);
}

final class DeltaAccountDefaults {
  static const int legacyId = 0;
  static const int singleContextId = 1;
}

enum EmailTextSource {
  plain,
  html,
  mixed,
  unknown;

  static final _byName = values.asNameMap();

  static EmailTextSource? fromStoredName(Object? value) => _byName[value];

  static bool hasLegacyHtml(String text, EmailTextSource? source) =>
      (source == null || source == EmailTextSource.unknown) &&
      HtmlContentCodec.containsRecognizedHtml(text);

  static String displayBody(String? body, EmailTextSource? source) {
    final text = body?.trim() ?? '';
    if (hasLegacyHtml(text, source)) {
      return HtmlContentCodec.toEmailBodyDisplayText(text);
    }
    return text;
  }

  Map<String, dynamic> data({List<Map<String, String>>? sections}) => {
    'emailTextSource': name,
    'emailTextSections': ?sections,
  };
}

enum EmailRfc822BodyStatus {
  unknown,
  hydrated,
  unavailable,
  pendingDownload;

  bool get isHydrated => this == hydrated;

  bool get isUnavailable => this == unavailable;

  bool get isPendingDownload => this == pendingDownload;
}

// ENUMS WARNING: New values must only be added to the end of the list.
// If not, the database will break

enum MessageError {
  none,
  unknown,
  serviceUnavailable,
  serverNotFound,
  serverTimeout,
  invalidAffixElements,
  fileDownloadFailure,
  fileUploadFailure,
  omemoUnsupported,
  notEncryptedForDevice,
  malformedKey,
  malformedCiphertext,
  noDeviceSession,
  noKeyMaterial,
  noDecryptionKey,
  emptyDeviceList,
  invalidHMAC,
  invalidKEX,
  invalidEnvelope,
  encryptionFailure,
  skippingTooManyKeys,
  unknownSPK,
  unknownOmemoError,
  fileDecryptionFailure,
  fileEncryptionFailure,
  plaintextFileInOmemo,
  emailSendFailure,
  emailAttachmentTooLarge,
  emailRecipientRejected,
  emailAuthenticationFailed,
  emailBounced,
  emailThrottled,
  notDelivered,
  omemoOwnDeviceUnavailable,
  omemoRecipientUnavailable,
  omemoRecipientKeyUnavailable,
  omemoUntrustedDevice,
  omemoCompromisedDevice,
  omemoSessionRepairRequired,
  omemoTooManyDevices,
  omemoPreparationTimedOut,
  fileTooLarge;

  bool get isNone => this == none;

  bool get isNotNone => this != none;

  bool isSendFailure({required bool hasOmemoFingerprint}) => switch (this) {
    none ||
    fileDownloadFailure ||
    fileDecryptionFailure ||
    plaintextFileInOmemo ||
    notEncryptedForDevice => false,
    _ => !isOmemoDecryptionFailure || hasOmemoFingerprint,
  };

  String? encryptionExplanation(AppLocalizations l10n) => switch (this) {
    notEncryptedForDevice => l10n.chatEncryptionNotForDeviceExplanation,
    noDecryptionKey => l10n.chatEncryptionMissingKeyExplanation,
    noDeviceSession => l10n.chatEncryptionMissingSessionExplanation,
    omemoSessionRepairRequired => l10n.chatEncryptionRepairExplanation,
    omemoRecipientUnavailable => l10n.chatEncryptionRecipientExplanation,
    omemoRecipientKeyUnavailable => l10n.chatEncryptionRecipientKeyExplanation,
    omemoOwnDeviceUnavailable => l10n.chatEncryptionOwnDeviceExplanation,
    omemoTooManyDevices || omemoPreparationTimedOut => label(l10n),
    _ => null,
  };

  bool get isOmemoDecryptionFailure => switch (this) {
    notEncryptedForDevice ||
    malformedKey ||
    malformedCiphertext ||
    noDeviceSession ||
    noKeyMaterial ||
    noDecryptionKey ||
    invalidHMAC ||
    invalidKEX ||
    invalidEnvelope ||
    invalidAffixElements ||
    skippingTooManyKeys ||
    unknownSPK ||
    unknownOmemoError ||
    omemoCompromisedDevice ||
    omemoSessionRepairRequired => true,
    _ => false,
  };

  static MessageError fromOmemo(Object? error) => switch (error) {
    LegacyOmemoException(failure: LegacyOmemoFailure.sessionRepairRequired) =>
      omemoSessionRepairRequired,
    LegacyOmemoException(failure: LegacyOmemoFailure.malformedEnvelope) =>
      invalidEnvelope,
    LegacyOmemoException(failure: LegacyOmemoFailure.invalidBundle) =>
      malformedKey,
    LegacyOmemoException(failure: LegacyOmemoFailure.notEncryptedForDevice) =>
      notEncryptedForDevice,
    LegacyOmemoException(failure: LegacyOmemoFailure.missingSession) =>
      noDeviceSession,
    LegacyOmemoException(failure: LegacyOmemoFailure.duplicateMessage) =>
      noDecryptionKey,
    LegacyOmemoException(failure: LegacyOmemoFailure.noUsableRecipients) =>
      omemoRecipientUnavailable,
    LegacyOmemoException(failure: LegacyOmemoFailure.recipientKeyUnavailable) =>
      omemoRecipientKeyUnavailable,
    LegacyOmemoException(failure: LegacyOmemoFailure.tooManyDevices) =>
      omemoTooManyDevices,
    LegacyOmemoException(failure: LegacyOmemoFailure.preparationTimedOut) =>
      omemoPreparationTimedOut,
    LegacyOmemoException(
      failure: LegacyOmemoFailure.pepUnavailable ||
          LegacyOmemoFailure.cancelled,
    ) =>
      omemoOwnDeviceUnavailable,
    LegacyOmemoException(failure: LegacyOmemoFailure.untrustedDevice) =>
      omemoUntrustedDevice,
    LegacyOmemoException(failure: LegacyOmemoFailure.compromisedDevice) =>
      omemoCompromisedDevice,
    LegacyOmemoException(failure: LegacyOmemoFailure.decryptionFailed) =>
      malformedCiphertext,
    LegacyOmemoException() => unknownOmemoError,
    omemo.NotEncryptedForDeviceError _ => notEncryptedForDevice,
    omemo.MalformedEncryptedKeyError _ => malformedKey,
    omemo.UnknownSignedPrekeyError _ => unknownSPK,
    omemo.NoSessionWithDeviceError _ => noDeviceSession,
    omemo.SkippingTooManyKeysError _ => skippingTooManyKeys,
    omemo.InvalidMessageHMACError _ => invalidHMAC,
    omemo.MalformedCiphertextError _ => malformedCiphertext,
    omemo.NoKeyMaterialAvailableError _ => noKeyMaterial,
    omemo.InvalidKeyExchangeSignatureError _ => invalidKEX,
    mox.UnknownOmemoError _ => unknownOmemoError,
    mox.InvalidAffixElementsException _ => invalidAffixElements,
    mox.EmptyDeviceListException _ => emptyDeviceList,
    mox.OmemoNotSupportedForContactException _ => omemoUnsupported,
    mox.EncryptionFailedException _ => encryptionFailure,
    mox.InvalidEnvelopePayloadException _ => invalidEnvelope,
    _ => none,
  };
}

enum MessageWarning {
  none,
  fileIntegrityFailure,
  plaintextFileInOmemo,
  emailSpamQuarantined;

  bool get isNotNone => this != none;
}

extension MessageErrorLocalization on MessageError {
  String? tooltip(AppLocalizations l10n) {
    if (this == MessageError.serviceUnavailable) {
      return l10n.messageErrorServiceUnavailableTooltip;
    }
    return null;
  }

  String label(AppLocalizations l10n) => switch (this) {
    MessageError.serviceUnavailable => l10n.messageErrorServiceUnavailable,
    MessageError.serverNotFound => l10n.messageErrorServerNotFound,
    MessageError.serverTimeout => l10n.messageErrorServerTimeout,
    MessageError.unknown => l10n.messageErrorUnknown,
    MessageError.notEncryptedForDevice =>
      l10n.messageErrorNotEncryptedForDevice,
    MessageError.malformedKey => l10n.messageErrorMalformedKey,
    MessageError.unknownSPK => l10n.messageErrorUnknownSignedPrekey,
    MessageError.noDeviceSession => l10n.messageErrorNoDeviceSession,
    MessageError.skippingTooManyKeys => l10n.messageErrorSkippingTooManyKeys,
    MessageError.invalidHMAC => l10n.messageErrorInvalidHmac,
    MessageError.malformedCiphertext => l10n.messageErrorMalformedCiphertext,
    MessageError.noKeyMaterial => l10n.messageErrorNoKeyMaterial,
    MessageError.noDecryptionKey => l10n.messageErrorNoDecryptionKey,
    MessageError.invalidKEX => l10n.messageErrorInvalidKex,
    MessageError.unknownOmemoError => l10n.messageErrorUnknownOmemo,
    MessageError.invalidAffixElements => l10n.messageErrorInvalidAffixElements,
    MessageError.emptyDeviceList => l10n.messageErrorEmptyDeviceList,
    MessageError.omemoUnsupported => l10n.messageErrorOmemoUnsupported,
    MessageError.encryptionFailure => l10n.messageErrorEncryptionFailure,
    MessageError.invalidEnvelope => l10n.messageErrorInvalidEnvelope,
    MessageError.fileDownloadFailure => l10n.messageErrorFileDownloadFailure,
    MessageError.fileUploadFailure => l10n.messageErrorFileUploadFailure,
    MessageError.fileTooLarge => l10n.chatAttachmentTooLargeMessageDefault,
    MessageError.fileDecryptionFailure =>
      l10n.messageErrorFileDecryptionFailure,
    MessageError.fileEncryptionFailure =>
      l10n.messageErrorFileEncryptionFailure,
    MessageError.plaintextFileInOmemo => l10n.messageErrorPlaintextFileInOmemo,
    MessageError.emailSendFailure => l10n.messageErrorEmailSendFailure,
    MessageError.emailAttachmentTooLarge =>
      l10n.messageErrorEmailAttachmentTooLarge,
    MessageError.emailRecipientRejected =>
      l10n.messageErrorEmailRecipientRejected,
    MessageError.emailAuthenticationFailed =>
      l10n.messageErrorEmailAuthenticationFailed,
    MessageError.emailBounced => l10n.messageErrorEmailBounced,
    MessageError.emailThrottled => l10n.messageErrorEmailThrottled,
    MessageError.notDelivered => l10n.messageErrorNotDelivered,
    MessageError.omemoOwnDeviceUnavailable =>
      l10n.messageErrorOmemoOwnDeviceUnavailable,
    MessageError.omemoRecipientUnavailable =>
      l10n.messageErrorOmemoRecipientUnavailable,
    MessageError.omemoRecipientKeyUnavailable =>
      l10n.messageErrorOmemoRecipientKeyUnavailable,
    MessageError.omemoUntrustedDevice => l10n.messageErrorOmemoUntrustedDevice,
    MessageError.omemoSessionRepairRequired =>
      l10n.messageErrorOmemoSessionRepairRequired,
    MessageError.omemoCompromisedDevice =>
      l10n.messageErrorOmemoCompromisedDevice,
    MessageError.omemoTooManyDevices => l10n.messageErrorOmemoTooManyDevices(
      LegacyOmemoDeviceList.maxDevices,
    ),
    MessageError.omemoPreparationTimedOut =>
      l10n.messageErrorOmemoPreparationTimedOut,
    _ => l10n.messageErrorUnknown,
  };
}

enum EncryptionProtocol {
  none,
  omemo,
  mls,
  openPgp;

  static const EncryptionProtocol defaultDirectXmpp = omemo;

  bool get isNone => this == none;

  bool get isNotNone => this != none;

  bool get isOmemo => this == omemo;

  bool get isMls => this == mls;

  bool get isOpenPgp => this == openPgp;
}

enum MessageTimelineFilter {
  directOnly,
  allWithContact;

  bool get isDirect => this == MessageTimelineFilter.directOnly;
}

enum MessageParticipantRole { sender, recipient }

enum PseudoMessageType {
  newDevice,
  changedDevice,
  unknown,
  mucInvite,
  mucInviteRevocation,
  calendarFragment,
  calendarTaskIcs,
  calendarAvailabilityShare,
  calendarAvailabilityRequest,
  calendarAvailabilityResponse,
  mucInviteAccepted,
  emailEncryptionStatus,
}

extension PseudoMessageTypeX on PseudoMessageType {
  bool get isInvite =>
      this == PseudoMessageType.mucInvite ||
      this == PseudoMessageType.mucInviteRevocation;

  bool get isCalendarFragment => this == PseudoMessageType.calendarFragment;

  bool get isCalendarTaskIcs => this == PseudoMessageType.calendarTaskIcs;

  bool get isCalendarAvailability =>
      this == PseudoMessageType.calendarAvailabilityShare ||
      this == PseudoMessageType.calendarAvailabilityRequest ||
      this == PseudoMessageType.calendarAvailabilityResponse;

  bool get isCalendarAvailabilityShare =>
      this == PseudoMessageType.calendarAvailabilityShare;

  bool get isCalendarAvailabilityRequest =>
      this == PseudoMessageType.calendarAvailabilityRequest;

  bool get isCalendarAvailabilityResponse =>
      this == PseudoMessageType.calendarAvailabilityResponse;

  bool get isSystemStatus => this == PseudoMessageType.emailEncryptionStatus;

  bool get isHiddenInviteLifecycle =>
      this == PseudoMessageType.mucInviteAccepted;
}

String emailEncryptionStatusMarkerStanzaId(String chatId) {
  final normalized = normalizedAddressValue(chatId);
  final fallback = chatId.trim().toLowerCase();
  final identifier = normalized?.isNotEmpty == true ? normalized! : fallback;
  return 'email-encryption-status:$identifier';
}

Map<String, dynamic> emailEncryptionStatusMarkerData({
  required String anchorStanzaId,
  required DateTime anchorTimestamp,
}) {
  return <String, dynamic>{
    'anchorStanzaId': anchorStanzaId,
    'anchorTimestampMicros': anchorTimestamp.microsecondsSinceEpoch,
  };
}

typedef BTBVTrustState = omemo.BTBVTrustState;

class ReactionPreview {
  const ReactionPreview({
    required this.emoji,
    required this.count,
    this.reactedBySelf = false,
  });

  final String emoji;
  final int count;
  final bool reactedBySelf;

  ReactionPreview copyWith({String? emoji, int? count, bool? reactedBySelf}) =>
      ReactionPreview(
        emoji: emoji ?? this.emoji,
        count: count ?? this.count,
        reactedBySelf: reactedBySelf ?? this.reactedBySelf,
      );

  @override
  int get hashCode => Object.hash(emoji, count, reactedBySelf);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReactionPreview &&
          other.emoji == emoji &&
          other.count == count &&
          other.reactedBySelf == reactedBySelf;

  @override
  String toString() =>
      'ReactionPreview(emoji: $emoji, count: $count, reactedBySelf: $reactedBySelf)';
}

class OmemoDeviceData {
  const OmemoDeviceData({required this.id});

  final int id;
}

@Freezed(toJson: false, fromJson: false)
abstract class Message with _$Message implements Insertable<Message> {
  const factory Message({
    required String stanzaID,
    required String senderJid,
    String? senderRealJid,
    required String chatId,
    DateTime? timestamp,
    DateTime? archiveTimestamp,
    String? originID,
    String? mucStanzaId,
    String? serverStanzaId,
    String? serverStanzaBy,
    String? occupantID,
    String? body,
    String? htmlBody,
    String? subject,
    @Default(MessageError.none) MessageError error,
    @Default(MessageWarning.none) MessageWarning warning,
    @Default(EncryptionProtocol.none) EncryptionProtocol encryptionProtocol,
    BTBVTrustState? trust,
    bool? trusted,
    int? deviceID,
    String? omemoFingerprint,
    String? omemoEnvelopeDigest,
    @Default(false) bool noStore,
    @Default(false) bool draftPartSubmitted,
    @Default(false) bool acked,
    @Default(false) bool received,
    @Default(false) bool displayed,
    @Default(false) bool deltaSeenSynced,
    @Default(false) bool providerSpam,
    bool? providerSpamMoveTarget,
    @Default(false) bool providerSpamMoveFailed,
    @Default(false) bool providerSpamCanMove,
    @Default(false) bool edited,
    @Default(<String>[]) List<String> correctionStanzaIds,
    @Default(false) bool retracted,
    @Default(false) bool isFileUploadNotification,
    @Default(false) bool fileDownloading,
    @Default(false) bool fileUploading,
    String? fileMetadataID,
    String? replyStanzaId,
    String? replyOriginId,
    String? replyMucStanzaId,
    String? stickerPackID,
    PseudoMessageType? pseudoMessageType,
    Map<String, dynamic>? pseudoMessageData,
    @Default(EmailRfc822BodyStatus.unknown)
    EmailRfc822BodyStatus rfc822BodyStatus,
    String? manualSendAgainStanzaID,
    @Default(<ReactionPreview>[]) List<ReactionPreview> reactionsPreview,
    int? deltaAccountId,
    int? deltaChatId,
    int? deltaMsgId,
  }) = _Message;

  const factory Message.fromDb({
    required String stanzaID,
    required String? originID,
    required String? mucStanzaId,
    required String? serverStanzaId,
    required String? serverStanzaBy,
    required String? occupantID,
    required String senderJid,
    required String? senderRealJid,
    required String chatId,
    required String? body,
    required String? htmlBody,
    required String? subject,
    required DateTime timestamp,
    DateTime? archiveTimestamp,
    required MessageError error,
    required MessageWarning warning,
    required EncryptionProtocol encryptionProtocol,
    required BTBVTrustState? trust,
    required bool? trusted,
    required int? deviceID,
    required String? omemoFingerprint,
    String? omemoEnvelopeDigest,
    required bool noStore,
    @Default(false) bool draftPartSubmitted,
    required bool acked,
    required bool received,
    required bool displayed,
    required bool deltaSeenSynced,
    required bool providerSpam,
    required bool? providerSpamMoveTarget,
    required bool providerSpamMoveFailed,
    required bool providerSpamCanMove,
    required bool edited,
    required List<String> correctionStanzaIds,
    required bool retracted,
    required bool isFileUploadNotification,
    required bool fileDownloading,
    required bool fileUploading,
    required String? fileMetadataID,
    required String? replyStanzaId,
    required String? replyOriginId,
    required String? replyMucStanzaId,
    required String? stickerPackID,
    required PseudoMessageType? pseudoMessageType,
    required Map<String, dynamic>? pseudoMessageData,
    required EmailRfc822BodyStatus rfc822BodyStatus,
    required String? manualSendAgainStanzaID,
    @Default(<ReactionPreview>[]) List<ReactionPreview> reactionsPreview,
    required int? deltaAccountId,
    required int? deltaChatId,
    required int? deltaMsgId,
  }) = _MessageFromDb;

  factory Message.fromMox(
    mox.MessageEvent event, {
    required String chatId,
    required String accountJid,
    String? senderRealJid,
  }) {
    final String storageKey;
    final stanzaId = event.id;
    if (event.isLocalServerAnnouncement(accountJid)) {
      storageKey = '$_localAnnouncementPrefix${uuid.v4()}';
    } else if (stanzaId != null &&
        normalizeWireMessageReferenceValue(stanzaId) != null) {
      storageKey = stanzaId;
    } else {
      throw const FormatException(
        'Inbound XMPP message has no valid stanza ID.',
      );
    }
    final get = event.extensions.get;
    final to = event.to.toBare().toString();
    final from = event.from.toBare().toString();
    final accountBareJid = validatedBareAddress(accountJid);
    if (accountBareJid == null) {
      throw const FormatException('Inbound XMPP account JID is invalid.');
    }
    final isGroupChat = event.type == 'groupchat';
    final invite = _ParsedInvite.fromEvent(event, to: to);
    final peerJid = _inboundMessagePeerJid(
      from: from,
      to: to,
      accountJid: accountBareJid,
      isGroupChat: isGroupChat,
      invitePeerJid: invite?.peerJidOverride,
    );
    final senderJid = isGroupChat ? event.from.toString() : from;
    final legacyFragment = get<LegacyInboundCalendarFragmentData>();
    final legacyTaskIcs = get<LegacyInboundCalendarTaskIcsData>();
    final taskIcsMessage = legacyTaskIcs == null
        ? null
        : _decodeLegacyCalendarTaskIcsData(legacyTaskIcs);
    final legacyAvailability = get<LegacyInboundCalendarAvailabilityData>();
    final availabilityType = _availabilityPseudoMessageType(legacyAvailability);
    final pseudoMessageType =
        invite?.type ??
        availabilityType ??
        (taskIcsMessage == null
            ? (legacyFragment == null
                  ? null
                  : PseudoMessageType.calendarFragment)
            : PseudoMessageType.calendarTaskIcs);
    final pseudoMessageData =
        invite?.data ??
        legacyAvailability?.message.toJson() ??
        (taskIcsMessage == null
            ? legacyFragment?.fragment.toJson()
            : taskIcsMessage.toJson());
    final htmlData = get<XhtmlImData>();
    final boundedHtml = clampMessageHtml(htmlData?.xhtmlBody);
    final normalizedHtml = HtmlContentCodec.normalizeHtml(boundedHtml);
    final htmlPlain = clampMessageText(htmlData?.plainText) ?? '';
    final fallbackText = htmlPlain.isNotEmpty
        ? htmlPlain
        : (normalizedHtml == null
              ? ''
              : HtmlContentCodec.toPlainText(normalizedHtml));
    final boundedText = clampMessageText(event.text) ?? '';
    final resolvedText = boundedText.isNotEmpty ? boundedText : fallbackText;
    final subjectText = get<MessageSubjectData>()?.subject.trim();
    final content = ChatSubjectCodec.splitDisplayBody(
      body: resolvedText,
      subject: event.encrypted ? null : subjectText,
    );
    final stableIdData = get<mox.StableIdData>();
    final stableStanzaIds = stableIdData?.stanzaIds;
    final accountServerStanzaId = !isGroupChat
        ? stableStanzaIds
              ?.where(
                (stanzaId) => sameNormalizedAddressValue(
                  stanzaId.by.toBare().toString(),
                  accountBareJid,
                ),
              )
              .firstOrNull
        : null;
    final String? accountServerStanzaBy;
    if (accountServerStanzaId == null) {
      accountServerStanzaBy = null;
    } else {
      accountServerStanzaBy = validatedBareAddress(
        accountServerStanzaId.by.toBare().toString(),
      );
      if (accountServerStanzaBy == null) {
        throw const FormatException('Inbound stanza-id by JID is invalid.');
      }
    }

    final rawOccupantId = isGroupChat
        ? get<RoomOccupantIdData>()?.id
        : get<mox.OccupantIdData>()?.id.trim();
    final occupantId = rawOccupantId == null || rawOccupantId.isEmpty
        ? null
        : rawOccupantId;
    final normalizedSenderRealJid = validatedBareAddress(senderRealJid);
    final legacyOmemoData = get<LegacyOmemoData>();
    final legacyOmemoFingerprint = legacyOmemoData?.fingerprint.trim();
    final replyId = get<mox.ReplyData>()?.id;
    return Message(
      stanzaID: storageKey,
      senderJid: senderJid,
      senderRealJid:
          normalizedSenderRealJid == null || normalizedSenderRealJid.isEmpty
          ? null
          : normalizedSenderRealJid,
      chatId: chatId,
      body: invite?.displayBody ?? (content.body.isEmpty ? null : content.body),
      htmlBody: normalizedHtml,
      subject: content.subject,
      timestamp: get<mox.DelayedDeliveryData>()?.timestamp,
      archiveTimestamp: get<mox.MAMContextData>()?.isFromMAM == true
          ? get<mox.MAMContextData>()?.delay?.timestamp.toUtc()
          : null,
      noStore:
          get<mox.MessageProcessingHintData>()?.hints.contains(
            mox.MessageProcessingHint.noStore,
          ) ??
          false,
      replyStanzaId: isGroupChat ? null : replyId,
      replyOriginId: null,
      replyMucStanzaId: isGroupChat ? replyId : null,
      originID: stableIdData?.originId,
      mucStanzaId: isGroupChat
          ? resolveRoomStanzaId(stableStanzaIds, peerJid).id
          : null,
      serverStanzaId:
          accountServerStanzaId == null ||
              accountServerStanzaId.id.trim().isEmpty
          ? null
          : accountServerStanzaId.id.trim(),
      serverStanzaBy:
          accountServerStanzaBy == null || accountServerStanzaBy.isEmpty
          ? null
          : accountServerStanzaBy,
      occupantID: occupantId,
      encryptionProtocol: event.encrypted
          ? EncryptionProtocol.omemo
          : EncryptionProtocol.none,
      deviceID: switch (event.encryptionError) {
        LegacyOmemoException(
          failure: LegacyOmemoFailure.sessionRepairRequired,
          :final address,
        ) =>
          address?.deviceId,
        _ =>
          legacyOmemoData == null
              ? get<OmemoDeviceData>()?.id
              : legacyOmemoData.sender.deviceId,
      },
      omemoEnvelopeDigest: get<LegacyOmemoEnvelopeDigest>()?.value,
      omemoFingerprint:
          legacyOmemoFingerprint == null || legacyOmemoFingerprint.isEmpty
          ? null
          : legacyOmemoFingerprint,
      trust: switch (legacyOmemoData?.trust.level) {
        LegacyOmemoTrustLevel.verified => omemo.BTBVTrustState.verified,
        LegacyOmemoTrustLevel.trusted => omemo.BTBVTrustState.blindTrust,
        LegacyOmemoTrustLevel.undecided ||
        LegacyOmemoTrustLevel.untrusted ||
        LegacyOmemoTrustLevel.compromised => omemo.BTBVTrustState.notTrusted,
        null => null,
      },
      trusted: legacyOmemoData?.trust.permitsEncryption,
      error: MessageError.fromOmemo(event.encryptionError),
      pseudoMessageType: pseudoMessageType,
      pseudoMessageData: pseudoMessageData,
    );
  }

  const Message._();

  Message get retractedCopy => copyWith(
    retracted: true,
    body: null,
    htmlBody: null,
    subject: null,
    fileMetadataID: null,
    fileDownloading: false,
    fileUploading: false,
    isFileUploadNotification: false,
    replyStanzaId: null,
    replyOriginId: null,
    replyMucStanzaId: null,
    stickerPackID: null,
    pseudoMessageType: null,
    pseudoMessageData: null,
    manualSendAgainStanzaID: null,
    reactionsPreview: const [],
    error: MessageError.none,
    warning: MessageWarning.none,
  );

  bool authorized(mox.JID jid) {
    final sender = senderJid.trim();
    if (sender.isEmpty) {
      return false;
    }
    try {
      return mox.JID.fromString(sender).toBare() == jid.toBare();
    } on Exception {
      return sender == jid.toString();
    }
  }

  bool isFromAuthorizedJid(String? jid) {
    final trimmedJid = jid?.trim();
    if (trimmedJid == null || trimmedJid.isEmpty) {
      return false;
    }
    if (isEmailBacked) {
      return sameNormalizedAddressValue(senderJid, trimmedJid);
    }
    final realJid = effectiveSenderRealJid;
    if (realJid != null) {
      return sameBareAddress(realJid, trimmedJid);
    }
    try {
      return authorized(mox.JID.fromString(trimmedJid));
    } on Exception {
      return sameBareAddress(senderJid, trimmedJid);
    }
  }

  String? get effectiveSenderRealJid =>
      isEmailBacked ? null : _realSender(senderRealJid);

  static String? _realSender(String? senderRealJid) {
    final jid = bareAddress(senderRealJid)?.trim();
    return jid == null || jid.isEmpty ? null : jid;
  }

  bool get isMucOccupantSender {
    if (isEmailBacked) return false;
    final parsedSender = parseJid(senderJid);
    return parsedSender != null && parsedSender.resource.trim().isNotEmpty;
  }

  bool conflictsWithRoomAuthor({String? occupantId, String? realJid}) =>
      (effectiveSenderRealJid != null &&
          realJid != null &&
          !sameBareAddress(effectiveSenderRealJid, realJid)) ||
      (occupantID != null &&
          occupantID != senderJid &&
          occupantId != null &&
          occupantID != occupantId);

  bool canMergeRoomMessage(Message incoming) =>
      senderJid == incoming.senderJid &&
      (trimmedMucStanzaId == null ||
          incoming.trimmedMucStanzaId == null ||
          trimmedMucStanzaId == incoming.trimmedMucStanzaId) &&
      (trimmedOriginId == null ||
          incoming.trimmedOriginId == null ||
          trimmedOriginId == incoming.trimmedOriginId) &&
      !conflictsWithRoomAuthor(
        occupantId: incoming.occupantID,
        realJid: incoming.effectiveSenderRealJid,
      );

  bool isFromAccount(String? accountJid) => senderIsAccount(
    accountJid: accountJid,
    senderJid: senderJid,
    senderRealJid: senderRealJid,
    email: isEmailBacked,
  );

  static bool senderIsAccount({
    required String? accountJid,
    required String senderJid,
    required String? senderRealJid,
    required bool email,
  }) {
    if (email) {
      return sameNormalizedAddressValue(senderJid, accountJid);
    }
    final realJid = _realSender(senderRealJid);
    if (realJid != null) {
      return sameBareAddress(realJid, accountJid);
    }
    return sameBareAddress(senderJid, accountJid);
  }

  bool get hasLocalAnnouncementKey =>
      stanzaID.startsWith(_localAnnouncementPrefix);

  bool isAxiImServerAnnouncementFor(String peerJid) =>
      isAxiImServerAnnouncementJid(senderJid) &&
      isAxiImServerAnnouncementJid(peerJid);

  bool senderMatchesClaimedJid(String claimedJid) {
    final trimmedClaimed = claimedJid.trim();
    if (trimmedClaimed.isEmpty) {
      return false;
    }
    if (isEmailBacked) {
      return sameNormalizedAddressValue(senderJid, trimmedClaimed);
    }
    final realJid = effectiveSenderRealJid;
    if (realJid != null) {
      return sameBareAddress(realJid, trimmedClaimed);
    }
    if (isMucOccupantSender) {
      return false;
    }
    return sameBareAddress(senderJid, trimmedClaimed);
  }

  bool authorizedForMutation({required mox.JID from, String? actorRealJid}) {
    final sender = senderJid.trim();
    if (sender.isEmpty) {
      return false;
    }
    final realJid = effectiveSenderRealJid;
    if (realJid != null) {
      final normalizedActorRealJid = bareAddress(actorRealJid)?.trim();
      if (normalizedActorRealJid != null && normalizedActorRealJid.isNotEmpty) {
        return sameBareAddress(realJid, normalizedActorRealJid);
      }
      if (isMucOccupantSender) {
        return false;
      }
      return sameBareAddress(realJid, from.toBare().toString());
    }
    try {
      final senderParsed = mox.JID.fromString(sender);
      if (senderParsed.resource.trim().isNotEmpty) {
        return sender == from.toString();
      }
      return senderParsed.toBare() == from.toBare();
    } on Exception {
      return sender == from.toString();
    }
  }

  bool get editable =>
      !retracted &&
      error.isNone &&
      (fileMetadataID == null || isLinkMediaFileMetadata(fileMetadataID)) &&
      !isFileUploadNotification &&
      !fileUploading &&
      !fileDownloading;

  bool get isPseudoMessage =>
      pseudoMessageType != null && pseudoMessageData != null;

  mox.MessageEvent toMox({
    required mox.JID toJid,
    String? replyId,
    String? quotedBody,
    mox.JID? quotedJid,
    List<mox.StanzaHandlerExtension> extraExtensions = const [],
    String? type,
  }) {
    if (retracted) {
      throw const FormatException('Retracted messages cannot be sent.');
    }
    if (normalizeWireMessageReferenceValue(stanzaID) == null) {
      throw const FormatException(
        'Outbound XMPP message has no valid stanza ID.',
      );
    }
    final isGroupChat = type == 'groupchat';
    final extensions = <mox.StanzaHandlerExtension>[
      if (encryptionProtocol == EncryptionProtocol.omemo)
        const LegacyOmemoEncryptionData(),
      const mox.MarkableData(true),
      if (!isGroupChat) const mox.MessageDeliveryReceiptData(true),
      mox.MessageIdData(stanzaID),
      mox.ChatState.active,
    ];

    final normalizedHtml = normalizedHtmlBody;
    final storedText = body;
    final outgoingText = storedText?.isNotEmpty == true
        ? storedText!
        : normalizedHtml == null
        ? ''
        : HtmlContentCodec.toCompletePlainText(normalizedHtml);
    if (outgoingText == null) {
      throw const FormatException(
        'Outbound HTML has no complete plain-text alternative.',
      );
    }
    final content = ChatSubjectCodec.splitDisplayBody(
      body: outgoingText,
      subject: subject,
    );
    final messageSubject = content.subject;
    if (messageSubject != null &&
        encryptionProtocol != EncryptionProtocol.omemo) {
      extensions.add(MessageSubjectData(messageSubject));
    }
    var outgoingBody = encryptionProtocol == EncryptionProtocol.omemo
        ? ChatSubjectCodec.composeXmppBody(
            body: content.body,
            subject: messageSubject,
          )
        : content.body;
    mox.ReplyData? replyData;
    if (replyId != null) {
      if (quotedBody != null) {
        final fallback = xmppReplyFallback(quotedBody);
        outgoingBody = '$fallback$outgoingBody';
        replyData = mox.ReplyData(
          replyId,
          body: outgoingBody,
          jid: quotedJid,
          start: 0,
          end: fallback.runes.length,
        );
      } else {
        replyData = mox.ReplyData(replyId, body: outgoingBody, jid: quotedJid);
      }
    }

    extensions.insert(0, mox.MessageBodyData(outgoingBody));
    if (normalizedHtml != null) {
      final xhtml = HtmlContentCodec.toXhtml(normalizedHtml);
      if (xhtml != null) {
        extensions.add(XhtmlImData(xhtmlBody: xhtml, plainText: outgoingBody));
      }
    }
    if (replyData != null) {
      extensions.add(replyData);
    }

    if (noStore) {
      final hints = <mox.MessageProcessingHint>{
        mox.MessageProcessingHint.noStore,
      };
      for (final extra in extraExtensions) {
        if (extra is mox.MessageProcessingHintData) {
          hints.addAll(
            extra.hints.where(
              (hint) => hint != mox.MessageProcessingHint.store,
            ),
          );
        } else {
          extensions.add(extra);
        }
      }
      extensions.add(mox.MessageProcessingHintData(hints.toList()));
    } else {
      extensions.addAll(extraExtensions);
    }

    final fromJid = mox.JID.fromString(senderJid);
    return mox.MessageEvent(
      fromJid,
      toJid,
      false,
      mox.TypedMap<mox.StanzaHandlerExtension>.fromList(extensions),
      id: stanzaID,
      type: type,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{
      'stanza_i_d': Variable<String>(stanzaID),
      'sender_jid': Variable<String>(senderJid),
      'chat_jid': Variable<String>(chatId),
      'error': Variable<int>(error.index),
      'warning': Variable<int>(warning.index),
      'encryption_protocol': Variable<int>(encryptionProtocol.index),
      'no_store': Variable<bool>(noStore),
      if (draftPartSubmitted) 'draft_part_submitted': const Constant(true),
      'acked': Variable<bool>(acked),
      'received': Variable<bool>(received),
      'displayed': Variable<bool>(displayed),
      'delta_seen_synced': Variable<bool>(deltaSeenSynced),
      'provider_spam': Variable<bool>(providerSpam),
      'provider_spam_move_target': Variable<bool>(providerSpamMoveTarget),
      'provider_spam_move_failed': Variable<bool>(providerSpamMoveFailed),
      'provider_spam_can_move': Variable<bool>(providerSpamCanMove),
      'edited': Variable<bool>(edited),
      'correction_stanza_ids': Variable<String>(
        ListConverter<String>().toSql(correctionStanzaIds),
      ),
      'retracted': Variable<bool>(retracted),
      'is_file_upload_notification': Variable<bool>(isFileUploadNotification),
      'file_downloading': Variable<bool>(fileDownloading),
      'file_uploading': Variable<bool>(fileUploading),
      'file_metadata_i_d': Variable<String>(fileMetadataID),
      'delta_account_id': Variable<int>(deltaAccountId),
    };
    if (originID != null) {
      map['origin_i_d'] = Variable<String>(originID);
    }
    final storedSenderRealJid = effectiveSenderRealJid;
    if (storedSenderRealJid != null) {
      map['sender_real_jid'] = Variable<String>(storedSenderRealJid);
    }
    if (mucStanzaId != null) {
      map['muc_stanza_id'] = Variable<String>(mucStanzaId);
    }
    if (serverStanzaId != null) {
      map['server_stanza_id'] = Variable<String>(serverStanzaId);
    }
    if (serverStanzaBy != null) {
      map['server_stanza_by'] = Variable<String>(serverStanzaBy);
    }
    if (occupantID != null) {
      map['occupant_i_d'] = Variable<String>(occupantID);
    }
    final writeProjectedBody =
        isEmailBacked &&
        hasCurrentEmailBodyProjection &&
        (hasRfc822BodyContent || rfc822BodyContentUnavailable);
    if (retracted || body != null || writeProjectedBody) {
      map['body'] = Variable<String>(retracted ? null : body);
    }
    if (retracted || htmlBody != null || writeProjectedBody) {
      map['html_body'] = Variable<String>(retracted ? null : htmlBody);
    }
    if (subject != null || retracted) {
      map['subject'] = Variable<String>(retracted ? null : subject);
    }
    if (timestamp != null) {
      map['timestamp'] = Variable<DateTime>(timestamp!);
    }
    if (archiveTimestamp != null) {
      map['archive_timestamp'] = Variable<DateTime>(archiveTimestamp!);
    }
    if (trust != null) {
      map['trust'] = Variable<int>(trust!.index);
    }
    if (trusted != null) {
      map['trusted'] = Variable<bool>(trusted!);
    }
    if (deviceID != null) {
      map['device_i_d'] = Variable<int>(deviceID);
    }
    if (omemoEnvelopeDigest != null) {
      map['omemo_envelope_digest'] = Variable<String>(omemoEnvelopeDigest);
    }
    if (omemoFingerprint != null) {
      map['omemo_fingerprint'] = Variable<String>(omemoFingerprint);
    }
    if (replyStanzaId != null || retracted) {
      map['reply_stanza_id'] = Variable<String>(
        retracted ? null : replyStanzaId,
      );
    }
    if (replyOriginId != null || retracted) {
      map['reply_origin_id'] = Variable<String>(
        retracted ? null : replyOriginId,
      );
    }
    if (replyMucStanzaId != null || retracted) {
      map['reply_muc_stanza_id'] = Variable<String>(
        retracted ? null : replyMucStanzaId,
      );
    }
    if (stickerPackID != null || retracted) {
      map['sticker_pack_i_d'] = Variable<String>(
        retracted ? null : stickerPackID,
      );
    }
    if (pseudoMessageType != null || retracted) {
      map['pseudo_message_type'] = Variable<int>(
        retracted ? null : pseudoMessageType!.index,
      );
    }
    if (pseudoMessageData != null || retracted) {
      map['pseudo_message_data'] = Variable<String>(
        retracted
            ? null
            : const MapStringDynamicConverter().toSql(pseudoMessageData!),
      );
    }
    map['rfc822_body_status'] = Variable<int>(rfc822BodyStatus.index);
    if (manualSendAgainStanzaID != null || retracted) {
      map['manual_send_again_stanza_i_d'] = Variable<String>(
        retracted ? null : manualSendAgainStanzaID,
      );
    }
    if (deltaChatId != null) {
      map['delta_chat_id'] = Variable<int>(deltaChatId);
    }
    if (deltaMsgId != null) {
      map['delta_msg_id'] = Variable<int>(deltaMsgId);
    }
    return map;
  }
}

extension MessageContent on Message {
  bool get isUnavailableEncryptedHistory =>
      isUndecryptedOmemoPlaceholder &&
      error == MessageError.notEncryptedForDevice;

  bool get isUndecryptedOmemoPlaceholder =>
      encryptionProtocol.isOmemo &&
      error.isOmemoDecryptionFailure &&
      omemoFingerprint == null &&
      body?.trim().isNotEmpty != true &&
      htmlBody?.trim().isNotEmpty != true &&
      fileMetadataID?.isNotEmpty != true;

  ({String? messageId})? get storedEmailReply {
    final data = pseudoMessageData;
    if (data == null || !data.containsKey('emailReplyMessageId')) return null;
    final value = data['emailReplyMessageId'];
    if (value == null) return (messageId: null);
    if (value is! String) {
      throw const FormatException('Invalid stored email reply identity.');
    }
    final messageId = genuineEmailMessageId(value);
    if (messageId == null) {
      throw const FormatException('Invalid stored email reply identity.');
    }
    return (messageId: messageId);
  }

  MessageTransport displayTransportFor(Chat? chat) =>
      isEmailBacked ||
          (chat != null && !chat.isSelfChat && chat.defaultTransport.isEmail)
      ? MessageTransport.email
      : MessageTransport.xmpp;

  MessageTransport? get replyTransportOverride =>
      isEmailBacked ? MessageTransport.email : null;

  int get requiredDeltaAccountId {
    final accountId = deltaAccountId;
    if (accountId == null || accountId <= DeltaAccountDefaults.legacyId) {
      throw StateError('The message has no Delta account locator.');
    }
    return accountId;
  }

  int get requiredDeltaMsgId {
    final messageId = deltaMsgId;
    if (messageId == null || messageId <= 0) {
      throw StateError('The message has no Delta message locator.');
    }
    return messageId;
  }

  int get requiredDeltaChatId {
    final chatId = deltaChatId;
    if (chatId == null || chatId <= 0) {
      throw StateError('The message has no Delta chat locator.');
    }
    return chatId;
  }

  void requireValidDeltaLocator() {
    if (deltaAccountId == null && deltaChatId == null && deltaMsgId == null) {
      return;
    }
    requiredDeltaAccountId;
    requiredDeltaChatId;
    if (deltaMsgId != null) {
      requiredDeltaMsgId;
    }
  }

  bool get isEmailBacked => deltaChatId != null || deltaMsgId != null;

  bool get isMailingListEmail =>
      isEmailBacked && pseudoMessageData?['emailMailingList'] == true;

  bool needsEmailBodyForForward(Chat chat) =>
      needsEmailAttachmentQuoteRefresh(chat) ||
      rfc822BodyStatus.isPendingDownload ||
      (rfc822BodyContentUnavailable && hasCurrentEmailBodyProjection);

  bool needsNativeForwardPreparation(Chat chat) =>
      needsEmailBodyForForward(chat) ||
      (!chat.isDetachedArchive &&
          deltaAccountId != null &&
          deltaMsgId != null &&
          deltaChatId != null &&
          (chat.deltaChatId != null ||
              pseudoMessageData?['emailNativeGroupId'] == deltaChatId));

  bool requiresMailboxDeletion(Chat chat) =>
      isEmailBacked &&
      !chat.isDetachedArchive &&
      !isLocalPendingEmailFailureForChat(chat);

  bool isLocalPendingEmailFailureForChat(Chat chat) {
    final accountId = deltaAccountId;
    final nativeChatId = deltaChatId;
    if (error != MessageError.emailSendFailure ||
        deltaMsgId != null ||
        accountId == null ||
        accountId <= 0 ||
        nativeChatId == null ||
        nativeChatId <= 9 ||
        chatId != chat.chatId ||
        !sameNormalizedAddressValue(senderJid, chat.accountJid)) {
      return false;
    }
    final prefix = 'dc-pending-$accountId-$nativeChatId-';
    return stanzaID.startsWith(prefix) &&
        UuidValidation.isValidUUID(
          fromString: stanzaID.substring(prefix.length),
        );
  }

  String? get emailRfcGroupKey {
    if (!isEmailBacked) {
      return null;
    }
    return rfcGroupKey(
      chatId: chatId,
      senderJid: senderJid,
      originID: originID,
    );
  }

  static String? rfcGroupKey({
    required String chatId,
    required String? senderJid,
    required String? originID,
  }) {
    final originId = genuineEmailMessageId(originID);
    if (originId == null || originId.isEmpty) {
      return null;
    }
    final chatKey = chatId.trim();
    if (chatKey.isEmpty) {
      return null;
    }
    final senderKey = normalizedAddressValue(senderJid);
    if (senderKey == null) {
      return null;
    }
    return '$chatKey\u0000$senderKey\u0000$originId';
  }

  bool hasSameEmailRfcGroup(Message other) =>
      emailRfcGroupKey != null && emailRfcGroupKey == other.emailRfcGroupKey;

  bool get hasGeneratedEmailAttachmentCaption =>
      pseudoMessageData?['emailAttachmentCaption'] == true;

  String? get emailPartRoot {
    final value = pseudoMessageData?['emailPartRoot'];
    return value is String ? value : null;
  }

  List<int>? get storedEmailPartIds {
    final ids = pseudoMessageData?['emailPartIds'];
    if (ids is! List || ids.any((id) => id is! int || id <= 0)) return null;
    return ids.cast<int>();
  }

  bool? get emailOriginalEnvelope =>
      switch (pseudoMessageData?['emailOriginalEnvelope']) {
        final bool value => value,
        _ => null,
      };

  bool hasSameStoredEmailParts(Message other) =>
      emailPartRoot != null &&
      other.emailPartRoot == emailPartRoot &&
      other.chatId == chatId &&
      other.deltaAccountId == deltaAccountId &&
      other.deltaChatId == deltaChatId &&
      other.senderJid == senderJid;

  List<Message> emailPartsWithoutConflictingRoots(List<Message> candidates) {
    final roots = {
      ?emailPartRoot,
      ...candidates.map((part) => part.emailPartRoot).nonNulls,
    };
    if (roots.length < 2) return candidates;
    return candidates
        .where(
          (part) => part.stanzaID == stanzaID || hasSameStoredEmailParts(part),
        )
        .toList(growable: false);
  }

  List<Message> selectedEmailParts(List<Message> candidates) {
    final unambiguous = emailPartsWithoutConflictingRoots(candidates);
    final root = emailPartRoot;
    final scoped = root == null
        ? unambiguous
        : unambiguous
              .where(
                (part) =>
                    part.emailPartRoot == null || hasSameStoredEmailParts(part),
              )
              .toList();
    final selected = emailPartsForSubject(scoped, subject);
    return selected.any((part) => part.stanzaID == stanzaID)
        ? selected
        : [this];
  }

  String _emailPartRoot(String mailbox, int root) =>
      jsonEncode([mailbox, deltaAccountId, deltaChatId, root]);

  Message withEmailParts({
    required String mailbox,
    required List<int> ids,
    required bool hasFile,
  }) => withEmailPartManifest(
    mailbox: mailbox,
    manifest: EmailPartManifest.fromIds(ids),
    hasFile: hasFile,
  );

  Message withEmailPartManifest({
    required String mailbox,
    required EmailPartManifest? manifest,
    required bool hasFile,
  }) {
    final data = {...?pseudoMessageData}
      ..remove('emailPartRoot')
      ..remove('emailPartIds')
      ..remove('emailPartHasFile');
    if (manifest != null && manifest.ids.contains(deltaMsgId)) {
      data['emailPartRoot'] = _emailPartRoot(mailbox, manifest.root);
      data['emailPartHasFile'] = hasFile;
      if (manifest.root == deltaMsgId) {
        data['emailPartIds'] = manifest.ids.toList(growable: false);
      }
    }
    return copyWith(pseudoMessageData: data.isEmpty ? null : data);
  }

  bool get hasRfc822BodyContent => rfc822BodyStatus.isHydrated;

  bool get needsEmailContentDownload =>
      !hasRfc822BodyContent && !rfc822BodyContentUnavailable;

  bool get hasCurrentEmailBodyProjection =>
      pseudoMessageData?['emailBodyProjectionVersion'] == 2 ||
      hasMimeSectionProjection;

  static const _currentEmailProjectionVersion = 8;

  bool get hasMimeSectionProjection =>
      switch (pseudoMessageData?['emailBodyProjectionVersion']) {
        5 || 6 || 7 || _currentEmailProjectionVersion => true,
        _ => false,
      };

  bool needsEmailAttachmentQuoteRefresh(Chat chat) {
    final version = pseudoMessageData?['emailBodyProjectionVersion'];
    if (!isEmailBacked || version == _currentEmailProjectionVersion) {
      return false;
    }

    final empty =
        (hasGeneratedEmailAttachmentCaption ||
            body?.trim().isNotEmpty != true) &&
        htmlBody?.trim().isNotEmpty != true;
    final hasFile =
        pseudoMessageData?['emailPartHasFile'] == true ||
        (fileMetadataID?.trim().isNotEmpty == true &&
            !isLinkMediaFileMetadata(fileMetadataID));
    final quote = emailAttachmentQuote;
    if (version == 7) {
      return isFromAccount(chat.accountJid) &&
          hasFile &&
          quote == null &&
          htmlBody?.trim().isNotEmpty != true &&
          pseudoMessageData?['emailMixedBody'] != true;
    }
    if (quote != null) {
      return !((version == 5 || version == 6) &&
          hasRfc822BodyContent &&
          empty &&
          emailPartRoot != null &&
          pseudoMessageData?['emailPartHasFile'] == true &&
          boundedQuotedEmailPlainText(quote) != null);
    }
    if (hasFile) return !(version == 6 && hasRfc822BodyContent && empty);
    return hasRfc822BodyContent && empty && version != 6;
  }

  Map<String, dynamic> get pseudoMessageDataWithoutEmailBodyProjection =>
      {...?pseudoMessageDataWithoutRfc822BodyStatus}
        ..remove('emailTextSource')
        ..remove('emailTextSections')
        ..remove('emailBodyProjectionVersion')
        ..remove('emailOriginalEnvelope')
        ..remove('emailMixedBody')
        ..remove('emailAttachmentQuote');

  bool get hasCurrentRfc822BodyContent =>
      hasRfc822BodyContent && hasCurrentEmailBodyProjection;

  String? get emailAttachmentQuote =>
      pseudoMessageData?['emailAttachmentQuote'] as String?;

  EmailTextSource? get emailTextSource =>
      EmailTextSource.fromStoredName(pseudoMessageData?['emailTextSource']);

  String emailBodyDisplayText(String? value) =>
      EmailTextSource.displayBody(value, emailTextSource);

  String? get emailPreviewText => ChatSubjectCodec.previewEmailDisplayText(
    body: emailBodyDisplayText(body),
    subject: subject,
  );

  String? get originalEmailSenderName =>
      switch (pseudoMessageData?['emailDisplayMetadata']) {
        {'fromName': final String name} when name.isNotEmpty => name,
        _ => null,
      };

  List<String> get addressedEmailSubaddresses =>
      switch (pseudoMessageData?['emailDisplayMetadata']) {
        {'subaddresses': final List<Object?> addresses} =>
          addresses.whereType<String>().toList(growable: false),
        _ => const [],
      };

  List<dynamic>? get emailTextSections =>
      pseudoMessageData?['emailTextSections'] as List?;

  bool hasSameEmailTextSource(Message other) =>
      emailTextSource == other.emailTextSource &&
      const DeepCollectionEquality().equals(
        emailTextSections,
        other.emailTextSections,
      );

  bool get needsEmailTextSource =>
      emailTextSource == null &&
      !retracted &&
      !edited &&
      hasRfc822BodyContent &&
      body?.isNotEmpty == true &&
      (htmlBody?.isNotEmpty == true ||
          HtmlContentCodec.containsRecognizedHtml(body!));

  Map<String, dynamic> emailBodyProjectionData({
    required bool mixedBody,
    bool? originalEnvelope,
    String? attachmentQuote,
  }) => {
    ...pseudoMessageDataWithoutEmailBodyProjection,
    'emailBodyProjectionVersion': _currentEmailProjectionVersion,
    'emailOriginalEnvelope': ?originalEnvelope,
    if (mixedBody) 'emailMixedBody': true,
    'emailAttachmentQuote': ?attachmentQuote,
  };

  Message withOversizedEmailBody(String? plainText, String? html) => copyWith(
    body: clampMessageText(plainText),
    htmlBody: HtmlContentCodec.normalizeHtml(html),
    rfc822BodyStatus: EmailRfc822BodyStatus.unavailable,
    pseudoMessageData: emailBodyProjectionData(mixedBody: false),
  );

  bool get rfc822BodyContentUnavailable => rfc822BodyStatus.isUnavailable;

  int get emailContentCompletenessRank {
    if (rfc822BodyStatus.isHydrated) {
      return 3;
    }
    if (htmlBody?.trim().isNotEmpty == true) {
      return 2;
    }
    if (body?.trim().isNotEmpty == true) {
      return 1;
    }
    return 0;
  }

  Map<String, dynamic>? get pseudoMessageDataWithoutRfc822BodyStatus {
    final data = pseudoMessageData;
    if (data == null || !data.containsKey('emailRfc822Body')) {
      return data;
    }
    final updated = Map<String, dynamic>.from(data)..remove('emailRfc822Body');
    return updated.isEmpty ? null : updated;
  }

  bool canSendXmppReaction({required MessageTransport chatDefaultTransport}) =>
      chatDefaultTransport.isXmpp &&
      !isEmailBacked &&
      !isAxiImServerAnnouncementJid(senderJid);

  bool isStaleUnackedXmppSendAgainCandidate({
    required bool isSelf,
    required bool isEmailChat,
    required DateTime staleBefore,
  }) {
    final messageTimestamp = timestamp;
    if (retracted || messageTimestamp == null) {
      return false;
    }
    final sendAgainStanzaId = manualSendAgainStanzaID?.trim();
    return !isEmailChat &&
        !isEmailBacked &&
        isSelf &&
        error.isNone &&
        !acked &&
        !received &&
        !displayed &&
        !fileUploading &&
        sendAgainStanzaId?.isNotEmpty != true &&
        !messageTimestamp.toUtc().isAfter(staleBefore.toUtc());
  }

  bool isHiddenMultiDeviceSyncMessage({
    required String peerJid,
    required String accountJid,
  }) => isHiddenInternalMultiDeviceSyncMessage(
    subject: subject,
    body: body,
    senderJid: senderJid,
    peerJid: peerJid,
    accountJid: accountJid,
    received: received,
  );

  bool get isMailPushNotifyMarker {
    if (isEmailBacked) {
      return false;
    }
    final senderKey = normalizedAddressKey(senderJid);
    if (senderKey == null) {
      return false;
    }
    if (senderKey == 'mail-notify') {
      return true;
    }
    return addressLocalPart(senderKey)?.toLowerCase() == 'mail-notify';
  }

  String? get normalizedHtmlBody =>
      retracted ? null : HtmlContentCodec.normalizeHtml(htmlBody);

  ({String? subject, String body}) get readableParts => retracted
      ? (subject: null, body: '')
      : isEmailBacked
      ? ChatSubjectCodec.splitEmailBody(body: plainText, subject: subject)
      : ChatSubjectCodec.splitDisplayBody(body: plainText, subject: subject);

  ({String? subject, String body}) get replyQuoteParts {
    final parts = readableParts;
    return isEmailBacked && !retracted
        ? (
            subject: parts.subject,
            body: emailReplyBody(
              body: body ?? '',
              htmlBody: normalizedHtmlBody,
            ),
          )
        : parts;
  }

  String? get displaySubject => readableParts.subject;

  String get readableText {
    final parts = readableParts;
    return ChatSubjectCodec.readableText(
      subject: parts.subject,
      body: parts.body,
    );
  }

  String get plainText {
    if (retracted) return '';
    final bodyText = body;
    if (bodyText?.isNotEmpty == true) return bodyText!;
    final html = normalizedHtmlBody;
    if (html == null) return '';
    return HtmlContentCodec.toPlainText(html);
  }
}

({bool valid, String? id}) resolveRoomStanzaId(
  List<mox.StanzaId>? references,
  String roomJid,
) {
  String? id;
  for (final reference in references ?? const <mox.StanzaId>[]) {
    if (reference.by.toBare().toString() != roomJid) continue;
    if (id != null ||
        reference.by.toString() != roomJid ||
        normalizeWireMessageReferenceValue(reference.id) != reference.id) {
      return (valid: false, id: null);
    }
    id = reference.id;
  }
  return (valid: true, id: id);
}

const _localAnnouncementPrefix = 'local:axi.im:announcement:';

String? normalizeWireMessageReferenceValue(String? raw) {
  const maxBytes = 1024;
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  if (trimmed.startsWith(_localAnnouncementPrefix) ||
      !isWithinUtf8ByteLimit(trimmed, maxBytes: maxBytes)) {
    return null;
  }
  return trimmed;
}

bool isLegacyWireMessageReferenceValue(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return false;
  }
  final normalized = trimmed.toLowerCase();
  return isDeviceLocalDeltaMessageKey(normalized) ||
      isDeltaGeneratedMessageId(normalized) ||
      isDerivedEmailMessageKey(normalized);
}

sealed class FolderMessageReference {
  const FolderMessageReference(this.value);

  final String value;
}

final class XmppFolderMessageReference extends FolderMessageReference {
  const XmppFolderMessageReference(super.value);
}

final class EmailFolderMessageReference extends FolderMessageReference {
  const EmailFolderMessageReference(super.value);
}

final class MucActorIdentity {
  const MucActorIdentity._({
    required this.senderJid,
    this.occupantJid,
    this.occupantId,
    this.senderRealJid,
  });

  const MucActorIdentity.direct({
    required String senderJid,
    String? senderRealJid,
  }) : this._(senderJid: senderJid, senderRealJid: senderRealJid);

  const MucActorIdentity.room({
    required String occupantJid,
    String? occupantId,
    String? senderRealJid,
  }) : this._(
         senderJid: occupantJid,
         occupantJid: occupantJid,
         occupantId: occupantId,
         senderRealJid: senderRealJid,
       );

  final String senderJid;
  final String? occupantJid;
  final String? occupantId;
  final String? senderRealJid;
}

extension MessageReferenceIds on Message {
  String? get trimmedStanzaId {
    final stanzaId = stanzaID.trim();
    if (stanzaId.isEmpty) {
      return null;
    }
    return stanzaId;
  }

  String? get trimmedOriginId {
    final originId = originID?.trim();
    if (originId == null || originId.isEmpty) {
      return null;
    }
    return originId;
  }

  String? get trimmedMucStanzaId {
    final mucId = mucStanzaId?.trim();
    if (mucId == null || mucId.isEmpty) {
      return null;
    }
    return mucId;
  }

  MucActorIdentity get mucActorIdentity {
    final trimmedSender = senderJid.trim();
    if (isEmailBacked) {
      return MucActorIdentity.direct(senderJid: trimmedSender);
    }
    final parsedSender = parseJid(trimmedSender);
    final occupantJid =
        parsedSender != null && parsedSender.resource.trim().isNotEmpty
        ? trimmedSender
        : null;
    if (occupantJid != null) {
      return MucActorIdentity.room(
        occupantJid: occupantJid,
        occupantId: occupantID,
        senderRealJid: effectiveSenderRealJid,
      );
    }
    return MucActorIdentity.direct(
      senderJid: trimmedSender,
      senderRealJid: effectiveSenderRealJid,
    );
  }

  bool get hasMucReference => trimmedMucStanzaId != null;

  bool awaitsMucReference({
    required bool isGroupChat,
    required bool isEmailBacked,
  }) => isGroupChat && !isEmailBacked && !hasMucReference;

  bool waitsForOwnMucReference({
    required bool isGroupChat,
    required bool isEmailBacked,
    required String? selfJid,
    required String? myOccupantJid,
  }) {
    if (!awaitsMucReference(
      isGroupChat: isGroupChat,
      isEmailBacked: isEmailBacked,
    )) {
      return false;
    }
    if (error.isNotNone || retracted) {
      return false;
    }
    final normalizedMyOccupantJid = myOccupantJid?.trim();
    if (normalizedMyOccupantJid != null && normalizedMyOccupantJid.isNotEmpty) {
      if (senderJid.trim() == normalizedMyOccupantJid) {
        return true;
      }
    }
    return sameNormalizedAddressValue(senderJid, selfJid);
  }

  bool get hasUnreadContent {
    final hasBody = body?.trim().isNotEmpty == true;
    final hasSubject = subject?.trim().isNotEmpty == true;
    final hasAttachment = fileMetadataID?.trim().isNotEmpty == true;
    final pseudoMessageType = this.pseudoMessageType;
    if (isMailPushNotifyMarker) {
      return false;
    }
    if (!(hasBody || hasSubject || hasAttachment)) {
      return false;
    }
    if (pseudoMessageType != null && !pseudoMessageType.isInvite) {
      return false;
    }
    return true;
  }

  bool countsTowardUnread({
    required String accountJid,
    required String? peerJid,
    required bool isGroupChat,
    required String? myOccupantJid,
  }) {
    if (accountJid.trim().isEmpty) {
      throw StateError('Unread classification requires an account JID.');
    }
    if (!hasUnreadContent ||
        peerJid != null &&
            isHiddenMultiDeviceSyncMessage(
              peerJid: peerJid,
              accountJid: accountJid,
            )) {
      return false;
    }
    final conversationAccountJid = accountJid;
    final realJid = effectiveSenderRealJid;
    if (realJid != null &&
        sameNormalizedAddressValue(realJid, conversationAccountJid)) {
      return false;
    }
    if (sameNormalizedAddressValue(senderJid, conversationAccountJid)) {
      return false;
    }
    final normalizedMyOccupantJid = myOccupantJid?.trim();
    if (isGroupChat &&
        normalizedMyOccupantJid != null &&
        normalizedMyOccupantJid.isNotEmpty &&
        senderJid.trim() == normalizedMyOccupantJid) {
      return false;
    }
    return true;
  }

  Set<String> get referenceIds {
    return <String>{
      ?trimmedStanzaId,
      ?trimmedOriginId,
      ?trimmedMucStanzaId,
      ?normalizeWireMessageReferenceValue(serverStanzaId),
    };
  }

  String? markerId({required bool isGroupChat}) {
    if (isGroupChat) {
      return trimmedMucStanzaId;
    }
    return normalizeWireMessageReferenceValue(stanzaID);
  }

  String? receiptId({required bool isGroupChat}) {
    if (isGroupChat) {
      return null;
    }
    return trimmedStanzaId;
  }

  String? replyId({required bool isGroupChat}) {
    if (isEmailBacked) {
      return null;
    }
    if (isGroupChat) {
      return trimmedMucStanzaId;
    }
    final originId = trimmedOriginId;
    if (originId != null) {
      return originId;
    }
    return trimmedStanzaId;
  }

  String? reactionId({required bool isGroupChat}) {
    if (isEmailBacked || isAxiImServerAnnouncementJid(senderJid)) {
      return null;
    }
    if (isGroupChat) {
      return trimmedMucStanzaId;
    }
    final originId = trimmedOriginId;
    if (originId != null) {
      return normalizeWireMessageReferenceValue(originId);
    }
    return normalizeWireMessageReferenceValue(stanzaID);
  }

  String? pinId({required bool isGroupChat}) {
    if (isEmailBacked) {
      return null;
    }
    if (isGroupChat) {
      return trimmedMucStanzaId;
    }
    return trimmedStanzaId;
  }

  String? retractionId({
    required bool isGroupChat,
    required bool mucSupportsStableIds,
  }) {
    if (!isGroupChat) {
      return trimmedStanzaId;
    }
    if (mucSupportsStableIds) {
      return trimmedMucStanzaId;
    }
    final originId = trimmedOriginId;
    if (originId != null) {
      return originId;
    }
    return null;
  }

  FolderMessageReference? collectionReference({required bool isGroupChat}) {
    if (isEmailBacked) {
      final messageId = genuineEmailMessageId(originID);
      if (messageId == null || messageId.isEmpty) {
        return null;
      }
      return EmailFolderMessageReference(messageId);
    }
    if (isGroupChat) {
      final mucStanzaId = trimmedMucStanzaId;
      if (mucStanzaId == null) {
        return null;
      }
      return XmppFolderMessageReference(mucStanzaId);
    }
    final stanzaId = trimmedStanzaId;
    if (stanzaId == null) {
      return null;
    }
    return XmppFolderMessageReference(stanzaId);
  }

  String? get storedReplyId {
    var replyId = replyMucStanzaId?.trim();
    if (replyId == null || replyId.isEmpty) {
      replyId = replyOriginId?.trim();
    }
    if (replyId == null || replyId.isEmpty) {
      replyId = replyStanzaId?.trim();
    }
    if (replyId == null || replyId.isEmpty) {
      return null;
    }
    return replyId;
  }
}

extension MessageForwardingX on Message {
  bool get isForwarded {
    final payload = pseudoMessageData;
    if (payload == null || payload.isEmpty) {
      return false;
    }
    return payload['forwarded'] == true;
  }

  String? get forwardedFromJid {
    final payload = pseudoMessageData;
    if (payload == null || payload.isEmpty) {
      return null;
    }
    final raw = payload['forwardedFromJid'];
    if (raw is! String) {
      return null;
    }
    final resolved = raw.trim();
    if (resolved.isEmpty) {
      return null;
    }
    return resolved;
  }

  String? get forwardedOriginalSenderLabel {
    final payload = pseudoMessageData;
    if (payload == null || payload.isEmpty) {
      return null;
    }
    final raw = payload['forwardedOriginalSenderLabel'];
    if (raw is! String) {
      return null;
    }
    final resolved = raw.trim();
    if (resolved.isEmpty) {
      return null;
    }
    return resolved;
  }

  String? resolveForwardedOriginalSenderLabel() {
    if (isEmailBacked) return senderJid;
    final storedOriginalSender = forwardedOriginalSenderLabel;
    if (storedOriginalSender != null) {
      return storedOriginalSender;
    }
    final markedSubject = syntheticForwardMarkedVisibleSubject(subject);
    final markedSubjectSender = syntheticForwardSenderLabel(markedSubject);
    if (markedSubjectSender != null && markedSubjectSender.isNotEmpty) {
      return markedSubjectSender;
    }
    final subjectSender = syntheticForwardSenderLabel(subject);
    if (subjectSender != null &&
        subjectSender.isNotEmpty &&
        validatedBareAddress(subjectSender) != null) {
      return subjectSender;
    }
    final bodySender = forwardedBodySenderLabel(body);
    if (bodySender != null && bodySender.isNotEmpty) {
      return bodySender;
    }
    final resource = parseJid(senderJid)?.resource.trim();
    if (resource != null && resource.isNotEmpty) {
      return resource;
    }
    final safeAddress = displaySafeAddress(senderJid)?.trim();
    if (safeAddress != null && safeAddress.isNotEmpty) {
      return safeAddress;
    }
    final sender = senderJid.trim();
    return sender.isEmpty ? null : sender;
  }

  Map<String, dynamic> pseudoMessageDataWithForwarded({
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
  }) {
    final resolvedForwardedFrom = forwardedFromJid?.trim();
    final resolvedOriginalSender = forwardedOriginalSenderLabel?.trim();
    return <String, dynamic>{
      ...(pseudoMessageData ?? const <String, dynamic>{}),
      'forwarded': true,
      if (resolvedForwardedFrom != null && resolvedForwardedFrom.isNotEmpty)
        'forwardedFromJid': resolvedForwardedFrom,
      if (resolvedOriginalSender != null && resolvedOriginalSender.isNotEmpty)
        'forwardedOriginalSenderLabel': resolvedOriginalSender,
    };
  }
}

extension MessageEmailEncryptionStatusX on Message {
  bool get isEmailBackedOpenPgpContent {
    if (pseudoMessageType != null || retracted) {
      return false;
    }
    return encryptionProtocol.isOpenPgp &&
        (deltaChatId != null || deltaMsgId != null);
  }

  bool get isEmailEncryptionStatusMarker {
    return pseudoMessageType == PseudoMessageType.emailEncryptionStatus &&
        stanzaID == emailEncryptionStatusMarkerStanzaId(chatId);
  }

  String? get emailEncryptionStatusAnchorStanzaId {
    final value = pseudoMessageData?['anchorStanzaId'];
    if (value is! String) {
      return null;
    }
    final anchor = value.trim();
    return anchor.isEmpty ? null : anchor;
  }

  int? get emailEncryptionStatusAnchorTimestampMicros {
    final value = pseudoMessageData?['anchorTimestampMicros'];
    if (value is int) {
      return value;
    }
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }

  bool isRenderableEmailEncryptionStatusMarker({
    required Set<String> loadedOpenPgpEmailStanzaIds,
  }) {
    final anchorStanzaId = emailEncryptionStatusAnchorStanzaId;
    return isEmailEncryptionStatusMarker &&
        anchorStanzaId != null &&
        loadedOpenPgpEmailStanzaIds.contains(anchorStanzaId);
  }
}

extension MessageCalendarFragmentX on Message {
  CalendarFragment? get calendarFragment {
    if (pseudoMessageType != PseudoMessageType.calendarFragment) {
      return null;
    }
    final payload = pseudoMessageData;
    if (payload == null || payload.isEmpty) {
      return null;
    }
    try {
      return CalendarFragment.fromJson(Map<String, dynamic>.from(payload));
    } catch (_) {
      return null;
    }
  }
}

extension MessageCalendarTaskIcsX on Message {
  CalendarTaskIcsMessage? get calendarTaskIcsMessage {
    if (pseudoMessageType != PseudoMessageType.calendarTaskIcs) {
      return null;
    }
    final payload = pseudoMessageData;
    if (payload == null || payload.isEmpty) {
      return null;
    }
    return CalendarTaskIcsMessage.tryParse(Map<String, dynamic>.from(payload));
  }

  CalendarTask? get calendarTaskIcs => calendarTaskIcsMessage?.task;
}

extension MessageCalendarAvailabilityX on Message {
  CalendarAvailabilityMessage? get calendarAvailabilityMessage {
    final type = pseudoMessageType;
    if (type == null || !type.isCalendarAvailability) {
      return null;
    }
    final payload = pseudoMessageData;
    if (payload == null || payload.isEmpty) {
      return null;
    }
    try {
      return CalendarAvailabilityMessage.fromJson(
        Map<String, dynamic>.from(payload),
      );
    } catch (_) {
      return null;
    }
  }

  CalendarAvailabilityMessage? validatedCalendarAvailabilityMessage({
    String? Function(String shareId)? ownerJidForShare,
  }) {
    final raw = calendarAvailabilityMessage;
    if (raw == null) {
      return null;
    }
    final isValid = raw.map(
      share: (value) => senderMatchesClaimedJid(value.share.overlay.owner),
      request: (value) {
        final request = value.request;
        if (!senderMatchesClaimedJid(request.requesterJid)) {
          return false;
        }
        final claimedOwner = request.ownerJid?.trim();
        if (claimedOwner == null || claimedOwner.isEmpty) {
          return true;
        }
        final knownOwner = ownerJidForShare?.call(request.shareId)?.trim();
        if (knownOwner == null || knownOwner.isEmpty) {
          return true;
        }
        return sameBareAddress(claimedOwner, knownOwner);
      },
      response: (value) {
        final ownerJid = ownerJidForShare?.call(value.response.shareId)?.trim();
        if (ownerJid == null || ownerJid.isEmpty) {
          return true;
        }
        return senderMatchesClaimedJid(ownerJid);
      },
    );
    return isValid ? raw : null;
  }
}

CalendarTaskIcsMessage? _decodeLegacyCalendarTaskIcsData(
  LegacyInboundCalendarTaskIcsData data,
) {
  final raw = data.ics.trim();
  if (raw.isEmpty) return null;
  const maxBytes = maxMessageHtmlBytes;
  if (!isWithinUtf8ByteLimit(raw, maxBytes: maxBytes)) {
    return null;
  }
  try {
    const calendarTaskIcsCodec = CalendarTaskIcsCodec();
    return calendarTaskIcsCodec.decodeMessage(raw);
  } on Exception {
    return null;
  }
}

String _inboundMessagePeerJid({
  required String from,
  required String to,
  required String accountJid,
  required bool isGroupChat,
  required String? invitePeerJid,
}) {
  if (isGroupChat) {
    return from;
  }
  if (invitePeerJid != null) {
    final normalizedInvitePeerJid = validatedBareAddress(invitePeerJid);
    if (normalizedInvitePeerJid == null) {
      throw const FormatException('Inbound invite peer JID is invalid.');
    }
    return normalizedInvitePeerJid;
  }
  if (sameBareAddress(from, accountJid)) {
    return to;
  }
  return from;
}

PseudoMessageType? _availabilityPseudoMessageType(
  LegacyInboundCalendarAvailabilityData? data,
) {
  final message = data?.message;
  if (message == null) {
    return null;
  }
  return message.map(
    share: (_) => PseudoMessageType.calendarAvailabilityShare,
    request: (_) => PseudoMessageType.calendarAvailabilityRequest,
    response: (_) => PseudoMessageType.calendarAvailabilityResponse,
  );
}

class _ParsedInvite {
  _ParsedInvite({
    required this.type,
    required this.data,
    required this.displayBody,
    this.peerJidOverride,
  });

  final PseudoMessageType type;
  final Map<String, dynamic> data;
  final String displayBody;
  final String? peerJidOverride;

  static const _invitePrefix = 'axc-invite:';
  static const _inviteRevokePrefix = 'axc-invite-revoke:';
  static const _inviteBodyLabel = 'You have been invited to a group chat';
  static const _inviteRevokedBodyLabel = 'Invite revoked';
  static const _inviteAcceptedBodyLabel = 'Invite accepted';
  static const _messageTypeGroupChat = 'groupchat';

  static String? _firstNonEmpty(Iterable<String?> values) {
    for (final value in values) {
      final trimmed = value?.trim();
      if (trimmed?.isNotEmpty == true) return trimmed;
    }
    return null;
  }

  static String? _normalizeBareJid(String? raw) {
    return validatedBareAddress(raw);
  }

  static bool _matchesBareJid(String candidate, String expectedBare) {
    return sameBareAddress(candidate, expectedBare);
  }

  static _ParsedInvite? fromEvent(
    mox.MessageEvent event, {
    required String to,
  }) {
    if (event.type == _messageTypeGroupChat) {
      return null;
    }
    final senderBare = _normalizeBareJid(event.from.toBare().toString());
    final recipientBare = _normalizeBareJid(to);
    if (senderBare == null || recipientBare == null) {
      return null;
    }
    final directInvite = event.get<DirectMucInviteData>();
    final axiInvite = event.get<AxiMucInvitePayload>();
    if (directInvite == null && axiInvite == null) {
      return fromBody(event.text, to: recipientBare, sender: senderBare);
    }

    final roomJidCandidate = _firstNonEmpty([
      axiInvite?.roomJid,
      directInvite?.roomJid,
    ]);
    final roomJid = _normalizeBareJid(roomJidCandidate);
    if (roomJid == null) {
      return fromBody(event.text, to: recipientBare, sender: senderBare);
    }

    final kind = axiInvite?.kind ?? AxiMucInvitePayloadKind.invite;
    final payloadInviter = _firstNonEmpty([axiInvite?.inviter]);
    final payloadInvitee = _firstNonEmpty([axiInvite?.invitee]);
    if (kind.isAcceptance) {
      if (payloadInvitee == null ||
          payloadInviter == null ||
          !_matchesBareJid(payloadInvitee, senderBare)) {
        return null;
      }
      if (!_matchesBareJid(payloadInviter, recipientBare) &&
          !_matchesBareJid(senderBare, recipientBare)) {
        return null;
      }
    } else {
      if (payloadInviter != null &&
          !_matchesBareJid(payloadInviter, senderBare)) {
        return null;
      }
      if (payloadInvitee != null &&
          !_matchesBareJid(payloadInvitee, recipientBare)) {
        return null;
      }
    }

    final inviterCandidate = kind.isAcceptance
        ? _firstNonEmpty([payloadInviter, recipientBare])
        : _firstNonEmpty([payloadInviter, senderBare]);
    final inviteeCandidate = kind.isAcceptance
        ? _firstNonEmpty([payloadInvitee, senderBare])
        : _firstNonEmpty([payloadInvitee, recipientBare]);
    final inviter = _normalizeBareJid(inviterCandidate);
    final invitee = _normalizeBareJid(inviteeCandidate);
    if (inviter == null || invitee == null) {
      return null;
    }
    final peerJidOverride =
        kind.isAcceptance && _matchesBareJid(senderBare, recipientBare)
        ? inviter
        : null;
    final roomName = _firstNonEmpty([axiInvite?.roomName]);
    final reason = kind.isAcceptance
        ? null
        : _firstNonEmpty([axiInvite?.reason, directInvite?.reason]);
    final password = kind.isAcceptance
        ? null
        : _firstNonEmpty([axiInvite?.password, directInvite?.password]);
    final token = _firstNonEmpty([axiInvite?.token]);
    if (kind.isAcceptance && token == null) {
      return null;
    }

    final payload = <String, dynamic>{
      'roomJid': roomJid,
      'inviter': inviter,
      'invitee': invitee,
      'roomName': ?roomName,
      'reason': ?reason,
      'password': ?password,
      'token': ?token,
      if (kind.isRevocation) 'revoked': true,
      if (kind.isAcceptance) 'accepted': true,
    };

    return _ParsedInvite(
      type: kind.isAcceptance
          ? PseudoMessageType.mucInviteAccepted
          : kind.isRevocation
          ? PseudoMessageType.mucInviteRevocation
          : PseudoMessageType.mucInvite,
      data: payload,
      displayBody: kind.isAcceptance
          ? _inviteAcceptedBodyLabel
          : kind.isRevocation
          ? _inviteRevokedBodyLabel
          : _inviteBodyLabel,
      peerJidOverride: peerJidOverride,
    );
  }

  static _ParsedInvite? fromBody(
    String body, {
    required String to,
    required String sender,
  }) {
    if (body.isEmpty) return null;
    final recipientBare = _normalizeBareJid(to);
    final senderBare = _normalizeBareJid(sender);
    if (recipientBare == null || senderBare == null) {
      return null;
    }
    final lines = body.split('\n');
    final metaLine = lines.lastWhere(
      (line) =>
          line.trim().startsWith(_invitePrefix) ||
          line.trim().startsWith(_inviteRevokePrefix),
      orElse: () => '',
    );
    if (metaLine.isEmpty) return null;
    final isRevoke = metaLine.startsWith(_inviteRevokePrefix);
    final jsonString = metaLine.substring(
      isRevoke ? _inviteRevokePrefix.length : _invitePrefix.length,
    );
    Map<String, dynamic> payload = {};
    try {
      payload = jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
    final rawInviter = payload['inviter'] as String?;
    if (rawInviter != null && !_matchesBareJid(rawInviter, senderBare)) {
      return null;
    }
    final rawInvitee = payload['invitee'] as String?;
    if (rawInvitee != null && !_matchesBareJid(rawInvitee, recipientBare)) {
      return null;
    }
    payload['inviter'] ??= senderBare;
    payload['invitee'] ??= recipientBare;
    final displayBody = isRevoke ? _inviteRevokedBodyLabel : _inviteBodyLabel;
    return _ParsedInvite(
      type: isRevoke
          ? PseudoMessageType.mucInviteRevocation
          : PseudoMessageType.mucInvite,
      data: payload,
      displayBody: displayBody,
    );
  }
}

@UseRowClass(Message)
@TableIndex.sql(
  'CREATE INDEX idx_messages_omemo_envelope ON messages(chat_jid, sender_jid, omemo_envelope_digest) WHERE omemo_envelope_digest IS NOT NULL',
)
@TableIndex.sql(
  'CREATE INDEX idx_messages_pending_provider_moves ON messages(delta_account_id, delta_msg_id) WHERE provider_spam_move_target IS NOT NULL AND delta_account_id IS NOT NULL AND delta_msg_id IS NOT NULL',
)
@TableIndex(name: 'idx_messages_chat_timestamp', columns: {#chatId, #timestamp})
@TableIndex.sql(
  'CREATE INDEX idx_messages_chat_instant ON messages(chat_jid, ${Messages.timestampMicrosSql})',
)
@TableIndex(name: 'idx_messages_stanza_id', columns: {#stanzaID})
@TableIndex(
  name: 'idx_messages_chat_sender_pseudo',
  columns: {#chatId, #senderJid, #pseudoMessageType},
)
@TableIndex(name: 'idx_messages_chat_origin', columns: {#chatId, #originID})
@TableIndex(
  name: 'idx_messages_chat_muc_stanza',
  columns: {#chatId, #mucStanzaId},
)
@TableIndex(
  name: 'messages_delta_locator',
  columns: {#deltaAccountId, #deltaMsgId},
  unique: true,
)
@TableIndex.sql(
  'CREATE INDEX idx_messages_unread_folder ON messages(chat_jid, stanza_i_d) WHERE displayed = 0',
)
class Messages extends Table {
  static const timestampMicrosSql =
      "CAST(strftime('%s', substr(timestamp, 1, 19) || "
      "ltrim(substr(timestamp, 20), '.0123456789')) AS INTEGER) * 1000000 + "
      "CAST(round(CAST('0' || substr(timestamp, 20) AS REAL) * 1000000) AS INTEGER)";

  DateTimeColumn get archiveTimestamp => dateTime().nullable()();
  TextColumn get stanzaID => text()();

  TextColumn get originID => text().nullable()();

  TextColumn get mucStanzaId => text().nullable()();

  TextColumn get serverStanzaId => text().nullable()();

  TextColumn get serverStanzaBy => text().nullable()();

  TextColumn get occupantID => text().nullable()();

  TextColumn get senderJid => text()();

  TextColumn get senderRealJid => text().nullable()();

  TextColumn get chatId => text().named('chat_jid')();

  TextColumn get body => text().nullable()();

  TextColumn get subject => text().nullable()();

  TextColumn get htmlBody => text().nullable()();

  DateTimeColumn get timestamp =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  IntColumn get error =>
      intEnum<MessageError>().withDefault(const Constant(0))();

  IntColumn get warning =>
      intEnum<MessageWarning>().withDefault(const Constant(0))();

  IntColumn get encryptionProtocol =>
      intEnum<EncryptionProtocol>().withDefault(const Constant(0))();

  IntColumn get trust => intEnum<BTBVTrustState>().nullable()();

  BoolColumn get trusted => boolean().nullable()();

  IntColumn get deviceID => integer().nullable()();

  TextColumn get omemoEnvelopeDigest => text().nullable()();

  TextColumn get omemoFingerprint => text().nullable()();

  BoolColumn get noStore => boolean().withDefault(const Constant(false))();

  BoolColumn get acked => boolean().withDefault(const Constant(false))();

  BoolColumn get draftPartSubmitted =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get received => boolean().withDefault(const Constant(false))();

  BoolColumn get displayed => boolean().withDefault(const Constant(false))();

  BoolColumn get deltaSeenSynced =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get providerSpam => boolean().withDefault(const Constant(false))();
  BoolColumn get providerSpamMoveTarget => boolean().nullable()();
  BoolColumn get providerSpamMoveFailed =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get providerSpamCanMove =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get edited => boolean().withDefault(const Constant(false))();

  TextColumn get correctionStanzaIds =>
      text().map(ListConverter<String>()).withDefault(const Constant('[]'))();

  BoolColumn get retracted => boolean().withDefault(const Constant(false))();

  BoolColumn get isFileUploadNotification =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get fileDownloading =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get fileUploading =>
      boolean().withDefault(const Constant(false))();

  TextColumn get fileMetadataID => text().nullable()();

  TextColumn get replyStanzaId => text().nullable()();

  TextColumn get replyOriginId => text().nullable()();

  TextColumn get replyMucStanzaId => text().nullable()();

  TextColumn get stickerPackID => text().nullable()();

  IntColumn get pseudoMessageType => intEnum<PseudoMessageType>().nullable()();

  TextColumn get pseudoMessageData =>
      text().nullable().map(const MapStringDynamicConverter())();

  IntColumn get rfc822BodyStatus =>
      intEnum<EmailRfc822BodyStatus>().withDefault(const Constant(0))();

  TextColumn get manualSendAgainStanzaID => text().nullable()();

  IntColumn get deltaChatId => integer().nullable()();

  IntColumn get deltaMsgId => integer().nullable()();

  IntColumn get deltaAccountId => integer().nullable()();

  @override
  Set<Column<Object>>? get primaryKey => {chatId, stanzaID};
}

@DataClassName('MdsDisplayedCursorRow')
class MdsDisplayedCursors extends Table {
  TextColumn get chatId => text().named('chat_jid')();

  TextColumn get serverStanzaId => text()();

  TextColumn get serverStanzaBy => text()();

  TextColumn get messageStanzaId => text()();

  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  @override
  Set<Column<Object>>? get primaryKey => {chatId};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (chat_jid, message_stanza_id) REFERENCES messages (chat_jid, stanza_i_d) DEFERRABLE INITIALLY DEFERRED',
  ];
}

@DataClassName('MessageAttachmentData')
class MessageAttachments extends Table {
  TextColumn get chatId => text().named('chat_jid')();

  IntColumn get id => integer().autoIncrement()();

  TextColumn get messageId => text()();

  TextColumn get fileMetadataId => text()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  TextColumn get transportGroupId => text().nullable()();

  TextColumn get groupQuotedReference => text().nullable()();

  @override
  List<String> get customConstraints => const [
    'UNIQUE(chat_jid, message_id, file_metadata_id)',
  ];
}

@DataClassName('MessageShareData')
class MessageShares extends Table {
  TextColumn get shareId => text()();

  IntColumn get originatorDcAccountId => integer().nullable()();

  IntColumn get originatorDcMsgId => integer().nullable()();

  TextColumn get subjectToken => text().nullable()();

  TextColumn get subject => text().nullable()();

  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  IntColumn get participantCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {shareId};

  @override
  List<String> get customConstraints => const ['UNIQUE(subject_token)'];
}

@TableIndex(
  name: 'idx_message_participants_contact_role_share',
  columns: {#contactJid, #role, #shareId},
)
@DataClassName('MessageParticipantData')
class MessageParticipants extends Table {
  TextColumn get shareId => text().references(MessageShares, #shareId)();

  TextColumn get contactJid => text()();

  TextColumn get role => textEnum<MessageParticipantRole>()();

  @override
  Set<Column> get primaryKey => {shareId, contactJid};
}

@DataClassName('MessageCopyData')
class MessageCopies extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get shareId => text().references(MessageShares, #shareId)();

  IntColumn get dcMsgId => integer()();

  IntColumn get dcChatId => integer()();

  IntColumn get dcAccountId => integer()();

  @override
  List<String> get customConstraints => const [
    'UNIQUE(dc_msg_id, dc_account_id)',
  ];
}

@Freezed(toJson: false, fromJson: false)
abstract class Reaction with _$Reaction {
  const factory Reaction({
    required String chatId,
    required String messageID,
    required String senderJid,
    required String emoji,
  }) = _Reaction;
}

@UseRowClass(Reaction)
class Reactions extends Table {
  TextColumn get chatId => text().named('chat_jid')();

  TextColumn get messageID => text()();

  TextColumn get senderJid => text()();

  TextColumn get emoji => text()();

  @override
  Set<Column> get primaryKey => {chatId, messageID, senderJid, emoji};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (chat_jid, message_i_d) REFERENCES messages (chat_jid, stanza_i_d) ON UPDATE CASCADE',
  ];
}

@Freezed(toJson: false, fromJson: false)
abstract class ReactionState with _$ReactionState {
  const factory ReactionState({
    required String chatId,
    required String messageID,
    required String senderJid,
    required DateTime updatedAt,
    required bool identityVerified,
  }) = _ReactionState;
}

@UseRowClass(ReactionState)
class ReactionStates extends Table {
  TextColumn get chatId => text().named('chat_jid')();

  TextColumn get messageID => text()();

  TextColumn get senderJid => text()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get identityVerified =>
      boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {chatId, messageID, senderJid};

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (chat_jid, message_i_d) REFERENCES messages (chat_jid, stanza_i_d) ON UPDATE CASCADE',
  ];
}

@Freezed(toJson: false, fromJson: false)
abstract class Notification with _$Notification {
  const factory Notification({
    required int id,
    required String? senderJid,
    required String chatId,
    required String? senderName,
    required String body,
    required DateTime timestamp,
    required String? avatarPath,
    required String? mediaMimeType,
    required String? mediaPath,
  }) = _Notification;
}

@UseRowClass(Notification)
class Notifications extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get senderJid => text().nullable()();

  TextColumn get chatId => text().named('chat_jid')();

  TextColumn get senderName => text().nullable()();

  TextColumn get body => text()();

  DateTimeColumn get timestamp => dateTime()();

  TextColumn get avatarPath => text().nullable()();

  TextColumn get mediaMimeType => text().nullable()();

  TextColumn get mediaPath => text().nullable()();
}

final class SpamPage {
  const SpamPage(this.entries, this.unreadCount);
  final List<SpamListEntry> entries;
  final int unreadCount;
}

final class SpamListEntry {
  const SpamListEntry({required this.chat, this.messages = const <Message>[]});
  final Chat chat;
  final List<Message> messages;

  Message? get message => messages.firstOrNull;
  Message get providerSpamMessage => providerSpamRepresentative(messages);
  static Message providerSpamRepresentative(Iterable<Message> parts) =>
      parts.firstWhere((part) => part.providerSpam);
  int get unreadCount =>
      messages.any((message) => !message.displayed && message.received) ? 1 : 0;
  DateTime get timestamp => message?.timestamp ?? chat.lastChangeTimestamp;
  String get previewText => messages
      .map((message) => message.plainText.trim())
      .where((body) => body.isNotEmpty)
      .toSet()
      .join('\n\n');
}

Message? mixedEmailBodySource(List<Message> parts) {
  final source = parts
      .where(
        (part) =>
            part.pseudoMessageData?['emailMixedBody'] == true &&
            part.hasCurrentRfc822BodyContent &&
            !part.retracted,
      )
      .singleOrNull;
  if (source == null ||
      !parts.every(source.hasSameStoredEmailParts) ||
      !haveCompatibleRfcEmailSubjects(parts)) {
    return null;
  }
  return source;
}

final class EmailPartManifest {
  const EmailPartManifest._(this.ids, this.root);

  static EmailPartManifest? fromIds(Iterable<int> values) {
    final ids = <int>{};
    int? root;
    for (final id in values) {
      if (id <= 0 || !ids.add(id)) return null;
      if (root == null || id < root) root = id;
    }
    return root == null
        ? null
        : EmailPartManifest._(Set.unmodifiable(ids), root);
  }

  final Set<int> ids;
  final int root;
}

bool _compatibleEmailSubjects(Iterable<String?> subjects) {
  String? first;
  for (final value in subjects) {
    final subject = value?.trim().toLowerCase();
    if (subject == null || subject.isEmpty) continue;
    if (first != null && subject != first) return false;
    first = subject;
  }
  return true;
}

bool haveCompatibleRfcEmailSubjects(Iterable<Message> messages) =>
    _compatibleEmailSubjects(messages.map((row) => row.subject));

List<Message> emailPartsForSubject(
  List<Message> rows,
  String? selectedSubject,
) => selectEmailPartsBySubject(rows, selectedSubject, (row) => row.subject);

List<T> selectEmailPartsBySubject<T>(
  List<T> rows,
  String? selectedSubject,
  String? Function(T) subjectOf,
) {
  if (_compatibleEmailSubjects(rows.map(subjectOf))) return rows;
  final subject = selectedSubject?.trim().toLowerCase();
  if (subject == null ||
      subject.isEmpty ||
      rows.any((row) => subjectOf(row)?.trim().isNotEmpty != true)) {
    return [];
  }
  return rows
      .where((row) => subjectOf(row)!.trim().toLowerCase() == subject)
      .toList();
}

final class EmailMessageView {
  factory EmailMessageView({
    required Chat chat,
    required Message message,
    required Iterable<Message> parts,
    required Map<String, FileMetadataData> attachments,
    Map<String, Message> attachmentMessages = const {},
  }) {
    final candidates = List<Message>.unmodifiable(parts);
    final selected = message.selectedEmailParts(candidates);
    final selectedIds = selected.map((part) => part.stanzaID).toSet();
    final excluded = candidates.any(
      (part) => !selectedIds.contains(part.stanzaID),
    );
    final fileParts = {
      for (final entry in attachmentMessages.entries)
        if (selectedIds.contains(entry.value.stanzaID)) entry.key: entry.value,
    };
    return EmailMessageView._(
      chat: chat,
      message: message,
      partCandidates: candidates,
      parts: List.unmodifiable(selected),
      attachments: Map.unmodifiable({
        for (final entry in attachments.entries)
          if (!excluded || fileParts.containsKey(entry.key))
            entry.key: entry.value,
      }),
      attachmentMessages: Map.unmodifiable(fileParts),
    );
  }

  const EmailMessageView._({
    required this.chat,
    required this.message,
    required List<Message> partCandidates,
    required this.parts,
    required this.attachments,
    required this.attachmentMessages,
  }) : _partCandidates = partCandidates;

  final Chat chat;
  final Message message;
  final List<Message> _partCandidates;
  final List<Message> parts;
  final Map<String, FileMetadataData> attachments;
  final Map<String, Message> attachmentMessages;

  EmailMessageView withVerifiedParts() {
    final verified = parts
        .where(
          (part) =>
              part.stanzaID == message.stanzaID ||
              message.hasSameStoredEmailParts(part),
        )
        .toList(growable: false);
    final ids = verified.map((part) => part.stanzaID).toSet();
    final files = Map.of(attachmentMessages)
      ..removeWhere((_, part) => !ids.contains(part.stanzaID));
    return EmailMessageView._(
      chat: chat,
      message: message,
      partCandidates: _partCandidates,
      parts: List.unmodifiable(verified),
      attachments: Map.unmodifiable(
        Map.of(attachments)..removeWhere((id, _) => !files.containsKey(id)),
      ),
      attachmentMessages: Map.unmodifiable(files),
    );
  }

  EmailMessageView withChatSettings(Chat updatedChat) => EmailMessageView._(
    chat: updatedChat,
    message: message,
    partCandidates: _partCandidates,
    parts: parts,
    attachments: attachments,
    attachmentMessages: attachmentMessages,
  );

  EmailMessageView? get storedContent {
    final root = message.emailPartRoot;
    final mailbox = normalizedAddressValue(chat.accountJid);
    final accountId = message.deltaAccountId;
    if (root == null ||
        mailbox == null ||
        accountId == null ||
        accountId <= 0 ||
        message.chatId != chat.chatId ||
        message.retracted) {
      return null;
    }
    final members = _partCandidates
        .where(message.hasSameStoredEmailParts)
        .toList();
    final roots = members.where(
      (row) =>
          row.deltaMsgId != null &&
          row._emailPartRoot(mailbox, row.deltaMsgId!) == root,
    );
    if (roots.length != 1) return null;
    final ids = roots.single.storedEmailPartIds;
    if (ids == null) return null;
    final expected = ids.toSet();
    final present = members.map((row) => row.deltaMsgId).toSet();
    if (expected.length != ids.length ||
        present.length != members.length ||
        !present.containsAll(expected)) {
      return null;
    }

    final selected = emailPartsForSubject([
      ...members,
      for (final row in _partCandidates)
        if (!message.hasSameStoredEmailParts(row) &&
            row.deltaAccountId == accountId &&
            row.deltaChatId == message.deltaChatId &&
            message.hasSameEmailRfcGroup(row))
          row,
    ], message.subject);
    if (!selected.any((row) => row.stanzaID == message.stanzaID) ||
        selected.any(
          (row) =>
              !message.hasSameStoredEmailParts(row) ||
              !expected.contains(row.deltaMsgId),
        )) {
      return null;
    }
    final files = <String, FileMetadataData>{};
    final fileParts = <String, Message>{};
    for (final row in selected) {
      final hasFile = row.pseudoMessageData?['emailPartHasFile'];
      if (hasFile is! bool ||
          row.needsEmailAttachmentQuoteRefresh(chat) ||
          row.retracted ||
          !row.hasCurrentRfc822BodyContent) {
        return null;
      }
      if (!hasFile) {
        if (row.emailAttachmentQuote != null) return null;
        continue;
      }
      final id = deviceLocalDeltaFileMetadataId(
        accountId: accountId,
        messageId: row.deltaMsgId!,
      );
      final metadata = attachments[id];
      if (metadata == null ||
          attachmentMessages[id]?.stanzaID != row.stanzaID) {
        return null;
      }
      files[id] = metadata;
      fileParts[id] = row;
    }
    return EmailMessageView._(
      chat: chat,
      message: message,
      partCandidates: _partCandidates,
      parts: List.unmodifiable(selected),
      attachments: Map.unmodifiable(files),
      attachmentMessages: Map.unmodifiable(fileParts),
    );
  }

  bool get needsLegacyMimeRepair =>
      message.emailPartRoot == null &&
      message.emailRfcGroupKey != null &&
      parts.any((part) => part.hasRfc822BodyContent);

  bool get needsMimeSectionRefresh =>
      parts.any(
        (part) =>
            !part.hasMimeSectionProjection ||
            part.emailOriginalEnvelope == null,
      ) &&
      _readableParts
          .where(
            (part) =>
                part.body?.isNotEmpty == true ||
                part.htmlBody?.isNotEmpty == true,
          )
          .skip(1)
          .isNotEmpty;

  Iterable<Message> get _readableParts {
    final envelope = mixedEmailBodySource(parts);
    if (envelope != null) return [envelope];
    final original = parts
        .where(
          (part) =>
              part.hasCurrentRfc822BodyContent &&
              part.emailOriginalEnvelope == true &&
              (part.body?.isNotEmpty == true ||
                  part.htmlBody?.isNotEmpty == true),
        )
        .singleOrNull;
    return parts.where(
      (part) =>
          !part.rfc822BodyStatus.isPendingDownload &&
          !part.hasGeneratedEmailAttachmentCaption &&
          !(original != null &&
              part.emailOriginalEnvelope == false &&
              original.hasSameStoredEmailParts(part)),
    );
  }

  String _joinedText(
    String? Function(Message) read, {
    required String separator,
  }) {
    final unique = <String>{};
    for (final part in _readableParts) {
      final text = read(part)?.trim();
      if (text != null && text.isNotEmpty) unique.add(text);
    }
    return unique.join(separator);
  }

  String get plainText =>
      _joinedText((part) => part.plainText, separator: '\n\n');

  String get readableText => ChatSubjectCodec.readableText(
    subject: message.displaySubject,
    body: plainText,
  );

  String get body => _joinedText((part) => part.body, separator: '\n\n');

  String get html => _joinedText((part) => part.htmlBody, separator: '\n');

  bool get hasReadableContent =>
      body.isNotEmpty ||
      html.isNotEmpty ||
      parts.any((part) => part.hasRfc822BodyContent);

  Iterable<Message> get partsNeedingContentDownload =>
      parts.where((part) => part.needsEmailContentDownload);

  bool get needsContentDownload => partsNeedingContentDownload.isNotEmpty;

  bool get canForwardContent =>
      !parts.any((part) => part.needsEmailBodyForForward(chat)) &&
      (hasReadableContent || attachments.isNotEmpty);
}

@DataClassName('PendingMessageRetraction')
class PendingMessageRetractions extends Table {
  TextColumn get authorEvidence => text()();
  TextColumn get chatId =>
      text().references(Chats, #chatId, onDelete: KeyAction.cascade)();
  TextColumn get referenceId => text()();
  TextColumn get senderJid => text()();
  TextColumn get occupantId => text().nullable()();
  TextColumn get senderRealJid => text().nullable()();
  BoolColumn get nonAnonymous => boolean()();
  BoolColumn get legacyOrigin => boolean()();
  @override
  Set<Column<Object>> get primaryKey => {chatId, referenceId, authorEvidence};
}
