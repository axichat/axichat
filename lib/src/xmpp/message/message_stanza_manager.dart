// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

const _calendarFragmentXmlns = 'urn:axichat:calendar-fragment:1';
const _calendarFragmentTag = 'calendar-fragment';
const _calendarFragmentPayloadTag = 'payload';
const _calendarTaskIcsXmlns = 'urn:axichat:calendar-task-ics:1';
const _calendarTaskIcsTag = 'calendar-task-ics';
const _calendarTaskIcsPayloadTag = 'payload';
const _calendarAvailabilityXmlns = 'urn:axichat:calendar-availability:1';
const _calendarAvailabilityTag = 'calendar-availability';
const _calendarAvailabilityPayloadTag = 'payload';
const _pinMutationXmlns = 'urn:axichat:pins:1';
const _pinMutationTag = 'pin';
const _pinMutationVersionAttr = 'version';
const _pinMutationVersionValue = '2';
const _pinMutationMessageIdAttr = 'message-id';
const _pinMutationPinnedAttr = 'pinned';
const _pinMutationScopeAttr = 'scope';
const _pinMutationTimestampAttr = 'timestamp';
const _mucUserXmlns = 'http://jabber.org/protocol/muc#user';
const _mucUserTag = 'x';
const _mucUserItemTag = 'item';
const _mucUserItemJidAttr = 'jid';
const _mailPushXmlns = 'urn:axichat:mail-push:0';
const _mailPushTag = 'x';
const _mailPushSenderLocalPart = 'mail-notify';
const _mucJoinXmlns = 'http://jabber.org/protocol/muc';
const _directInviteTag = 'x';
const _directInviteXmlns = 'jabber:x:conference';
const _directInviteRoomAttr = 'jid';
const _directInviteReasonAttr = 'reason';
const _directInvitePasswordAttr = 'password';
const _directInviteContinueAttr = 'continue';
const _axiInviteXmlns = 'urn:axichat:invite:1';
const _axiInviteTag = 'invite';
const _axiInviteRevokeTag = 'invite-revoke';
const _axiInviteAcceptedTag = 'invite-accepted';
const _axiInviteRoomAttr = 'room';
const _axiInviteTokenAttr = 'token';
const _axiInviteInviterAttr = 'inviter';
const _axiInviteInviteeAttr = 'invitee';
const _axiInviteRoomNameAttr = 'room_name';
const _axiInviteReasonAttr = 'reason';
const _axiInvitePasswordAttr = 'password';
const int _inviteFieldMaxLength = 512;
const int _inviteRoomJidMaxLength = 1024;
const int _calendarFragmentPayloadMaxLength = 200000;
const int _calendarTaskIcsPayloadMaxLength = 200000;
const int _calendarAvailabilityPayloadMaxLength = 200000;
const int _pinMutationMessageIdMaxLength = 1024;
const int _pinMutationTimestampMaxLength = 64;
const String _xmlNamespaceAttr = 'xmlns';
const String _messageTypeError = 'error';
const String _errorTypeAttr = 'type';
const String _errorTextTag = 'text';
const String _errorTypeModify = 'modify';
const String _errorTypeWait = 'wait';
const String _errorTypeCancel = 'cancel';
const String _errorConditionNotAcceptable = 'not-acceptable';
const String _errorConditionResourceConstraint = 'resource-constraint';
const String _errorConditionServiceUnavailable = 'service-unavailable';
const String _messageTag = 'message';
const String _messageRepliesManagerId = 'org.moxxmpp.messagerepliesmanager';
const String _replyXmlns = 'urn:xmpp:reply:0';
const String _fallbackXmlns = 'urn:xmpp:fallback:0';
const String _legacyFallbackXmlns = 'urn:xmpp:feature-fallback:0';
const int _outgoingMessageHandlerPriority = 120;

int _utf8ByteLength(String value) => utf8.encode(value).length;

final class DirectMucInviteData implements mox.StanzaHandlerExtension {
  const DirectMucInviteData({
    required this.roomJid,
    this.reason,
    this.password,
    this.continueFlag,
  });

  final String roomJid;
  final String? reason;
  final String? password;
  final bool? continueFlag;

  mox.XMLNode toXml() {
    final trimmedReason = _normalizeInviteText(
      reason,
      maxLength: _inviteFieldMaxLength,
    );
    final trimmedPassword = _normalizeInviteText(
      password,
      maxLength: _inviteFieldMaxLength,
    );
    return mox.XMLNode.xmlns(
      tag: _directInviteTag,
      xmlns: _directInviteXmlns,
      attributes: {
        _directInviteRoomAttr: roomJid,
        if (trimmedReason?.isNotEmpty == true)
          _directInviteReasonAttr: trimmedReason!,
        if (trimmedPassword?.isNotEmpty == true)
          _directInvitePasswordAttr: trimmedPassword!,
        if (continueFlag == true) _directInviteContinueAttr: 'true',
      },
    );
  }

  static DirectMucInviteData? fromStanza(mox.Stanza stanza) {
    final invite = stanza.firstTag(_directInviteTag, xmlns: _directInviteXmlns);
    if (invite == null) return null;
    final roomJid = invite.attributes[_directInviteRoomAttr]?.toString().trim();
    if (roomJid == null ||
        roomJid.isEmpty ||
        roomJid.length > _inviteRoomJidMaxLength) {
      return null;
    }
    final reasonAttr = invite.attributes[_directInviteReasonAttr]
        ?.toString()
        .trim();
    final passwordAttr = invite.attributes[_directInvitePasswordAttr]
        ?.toString()
        .trim();
    final continueAttr = invite.attributes[_directInviteContinueAttr]
        ?.toString()
        .trim();
    final reason = _normalizeInviteText(
      reasonAttr ?? invite.innerText(),
      maxLength: _inviteFieldMaxLength,
    );
    final password = _normalizeInviteText(
      passwordAttr,
      maxLength: _inviteFieldMaxLength,
    );
    final continueFlag = _parseInviteBool(continueAttr);
    return DirectMucInviteData(
      roomJid: roomJid,
      reason: reason,
      password: password,
      continueFlag: continueFlag,
    );
  }
}

final class AxiMessageRepliesManager extends mox.XmppManagerBase {
  AxiMessageRepliesManager() : super(_messageRepliesManagerId);

  @override
  List<String> getDiscoFeatures() => const [_replyXmlns, _pinMutationXmlns];

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: _messageTag,
      tagName: 'reply',
      tagXmlns: _replyXmlns,
      callback: _onMessage,
      priority: -99,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  @visibleForTesting
  List<mox.XMLNode> messageSendingCallback(
    mox.TypedMap<mox.StanzaHandlerExtension> extensions,
  ) {
    final data = extensions.get<mox.ReplyData>();
    if (data == null) {
      return const [];
    }
    return [
      mox.XMLNode.xmlns(
        tag: 'reply',
        xmlns: _replyXmlns,
        attributes: {
          if (data.jid != null) 'to': data.jid!.toString(),
          'id': data.id,
        },
      ),
      if (data.body != null) mox.XMLNode(tag: 'body', text: data.body!),
      if (data.body != null && data.start != null && data.end != null)
        mox.XMLNode.xmlns(
          tag: 'fallback',
          xmlns: _fallbackXmlns,
          attributes: {'for': _replyXmlns},
          children: [
            mox.XMLNode(
              tag: 'body',
              attributes: {
                'start': data.start!.toString(),
                'end': data.end!.toString(),
              },
            ),
          ],
        ),
    ];
  }

  Future<mox.StanzaHandlerData> _onMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final reply = stanza.firstTag('reply', xmlns: _replyXmlns);
    final id = reply?.attributes['id']?.toString().trim();
    if (id == null || id.isEmpty) {
      return state;
    }
    final to = reply?.attributes['to']?.toString().trim();
    mox.XMLNode? fallback;
    for (final child in stanza.children) {
      if (child.tag == 'fallback' &&
          (child.xmlns == _fallbackXmlns ||
              child.xmlns == _legacyFallbackXmlns) &&
          child.attributes['for'] == _replyXmlns) {
        fallback = child;
        break;
      }
    }
    final fallbackBody = fallback?.firstTag('body');
    final start = int.tryParse(
      fallbackBody?.attributes['start']?.toString() ?? '',
    );
    final end = int.tryParse(fallbackBody?.attributes['end']?.toString() ?? '');
    return state
      ..extensions.set(
        mox.ReplyData(
          id,
          jid: to == null || to.isEmpty ? null : mox.JID.fromString(to),
          start: start,
          end: end,
          body: stanza.firstTag('body')?.innerText(),
        ),
      );
  }

  @override
  Future<void> postRegisterCallback() async {
    await super.postRegisterCallback();
    getAttributes()
        .getManagerById<mox.MessageManager>(mox.messageManager)
        ?.registerMessageSendingCallback(messageSendingCallback);
  }
}

enum AxiMucInvitePayloadKind {
  invite,
  revocation,
  acceptance;

  String get tag => switch (this) {
    AxiMucInvitePayloadKind.invite => _axiInviteTag,
    AxiMucInvitePayloadKind.revocation => _axiInviteRevokeTag,
    AxiMucInvitePayloadKind.acceptance => _axiInviteAcceptedTag,
  };

  bool get isRevocation => this == AxiMucInvitePayloadKind.revocation;

  bool get isAcceptance => this == AxiMucInvitePayloadKind.acceptance;
}

final class AxiMucInvitePayload implements mox.StanzaHandlerExtension {
  const AxiMucInvitePayload({
    required this.roomJid,
    this.token,
    this.inviter,
    this.invitee,
    this.roomName,
    this.reason,
    this.password,
    AxiMucInvitePayloadKind kind = AxiMucInvitePayloadKind.invite,
    bool revoked = false,
  }) : kind = revoked ? AxiMucInvitePayloadKind.revocation : kind;

  final String roomJid;
  final String? token;
  final String? inviter;
  final String? invitee;
  final String? roomName;
  final String? reason;
  final String? password;
  final AxiMucInvitePayloadKind kind;

  bool get revoked => kind.isRevocation;

  mox.XMLNode toXml() {
    final trimmedToken = _normalizeInviteText(
      token,
      maxLength: _inviteFieldMaxLength,
    );
    final trimmedInviter = _normalizeInviteText(
      inviter,
      maxLength: _inviteFieldMaxLength,
    );
    final trimmedInvitee = _normalizeInviteText(
      invitee,
      maxLength: _inviteFieldMaxLength,
    );
    final trimmedRoomName = _normalizeInviteText(
      roomName,
      maxLength: _inviteFieldMaxLength,
    );
    final trimmedReason = _normalizeInviteText(
      reason,
      maxLength: _inviteFieldMaxLength,
    );
    final trimmedPassword = _normalizeInviteText(
      password,
      maxLength: _inviteFieldMaxLength,
    );
    return mox.XMLNode.xmlns(
      tag: kind.tag,
      xmlns: _axiInviteXmlns,
      attributes: {
        _axiInviteRoomAttr: roomJid,
        if (trimmedToken?.isNotEmpty == true)
          _axiInviteTokenAttr: trimmedToken!,
        if (trimmedInviter?.isNotEmpty == true)
          _axiInviteInviterAttr: trimmedInviter!,
        if (trimmedInvitee?.isNotEmpty == true)
          _axiInviteInviteeAttr: trimmedInvitee!,
        if (trimmedRoomName?.isNotEmpty == true)
          _axiInviteRoomNameAttr: trimmedRoomName!,
        if (!kind.isAcceptance && trimmedReason?.isNotEmpty == true)
          _axiInviteReasonAttr: trimmedReason!,
        if (!kind.isAcceptance && trimmedPassword?.isNotEmpty == true)
          _axiInvitePasswordAttr: trimmedPassword!,
      },
    );
  }

  static AxiMucInvitePayload? fromStanza(mox.Stanza stanza) {
    final invite = stanza.firstTag(_axiInviteTag, xmlns: _axiInviteXmlns);
    final revoke = stanza.firstTag(_axiInviteRevokeTag, xmlns: _axiInviteXmlns);
    final accepted = stanza.firstTag(
      _axiInviteAcceptedTag,
      xmlns: _axiInviteXmlns,
    );
    final node = invite ?? revoke ?? accepted;
    if (node == null) return null;
    final roomJid = node.attributes[_axiInviteRoomAttr]?.toString().trim();
    if (roomJid == null ||
        roomJid.isEmpty ||
        roomJid.length > _inviteRoomJidMaxLength) {
      return null;
    }
    final token = _normalizeInviteText(
      node.attributes[_axiInviteTokenAttr]?.toString(),
      maxLength: _inviteFieldMaxLength,
    );
    final inviter = _normalizeInviteText(
      node.attributes[_axiInviteInviterAttr]?.toString(),
      maxLength: _inviteFieldMaxLength,
    );
    final invitee = _normalizeInviteText(
      node.attributes[_axiInviteInviteeAttr]?.toString(),
      maxLength: _inviteFieldMaxLength,
    );
    final roomName = _normalizeInviteText(
      node.attributes[_axiInviteRoomNameAttr]?.toString(),
      maxLength: _inviteFieldMaxLength,
    );
    final reason = _normalizeInviteText(
      node.attributes[_axiInviteReasonAttr]?.toString(),
      maxLength: _inviteFieldMaxLength,
    );
    final password = _normalizeInviteText(
      node.attributes[_axiInvitePasswordAttr]?.toString(),
      maxLength: _inviteFieldMaxLength,
    );
    final kind = invite != null
        ? AxiMucInvitePayloadKind.invite
        : revoke != null
        ? AxiMucInvitePayloadKind.revocation
        : AxiMucInvitePayloadKind.acceptance;
    if (kind.isAcceptance &&
        (token == null || inviter == null || invitee == null)) {
      return null;
    }
    return AxiMucInvitePayload(
      roomJid: roomJid,
      token: token,
      inviter: inviter,
      invitee: invitee,
      roomName: roomName,
      reason: reason,
      password: password,
      kind: kind,
    );
  }
}

final class StanzaErrorConditionData implements mox.StanzaHandlerExtension {
  const StanzaErrorConditionData({required this.condition, this.type});

  final String condition;
  final String? type;
}

final class MessageSubjectData implements mox.StanzaHandlerExtension {
  const MessageSubjectData(this.subject);

  final String subject;

  static MessageSubjectData? fromStanza(mox.Stanza stanza) {
    final type = (stanza.type ?? stanza.attributes[_iqTypeAttr]?.toString())
        ?.trim();
    if (type == _messageTypeGroupchat &&
        stanza.firstTag('body') == null &&
        stanza.firstTag('thread') == null) {
      return null;
    }
    final subjectElement = stanza.firstTag(_subjectTag);
    if (subjectElement == null) return null;
    final rawSubject = subjectElement.innerText();
    if (rawSubject.trim().isEmpty) return const MessageSubjectData('');
    final subject = clampMessageText(rawSubject)?.trim();
    if (subject == null || subject.isEmpty) return null;
    return MessageSubjectData(subject);
  }
}

final class MailPushHintData implements mox.StanzaHandlerExtension {
  const MailPushHintData({required this.fromJid, this.toJid, this.stanzaId});

  final String fromJid;
  final String? toJid;
  final String? stanzaId;

  static MailPushHintData? fromStanza(mox.Stanza stanza) {
    final type = (stanza.type ?? stanza.attributes[_iqTypeAttr]?.toString())
        ?.trim();
    if (type != 'headline') return null;
    if (stanza.firstTag(_mailPushTag, xmlns: _mailPushXmlns) == null) {
      return null;
    }
    final from = fullAddress(stanza.from)?.trim();
    final to = fullAddress(stanza.to)?.trim();
    if (from == null || from.isEmpty) {
      return null;
    }
    if (addressLocalPart(from)?.toLowerCase() != _mailPushSenderLocalPart) {
      return null;
    }
    final fromBare = bareAddress(from);
    final toBare = to == null || to.isEmpty ? null : bareAddress(to);
    return MailPushHintData(
      fromJid: fromBare == null || fromBare.isEmpty ? from : fromBare,
      toJid: toBare == null || toBare.isEmpty ? to : toBare,
      stanzaId: stanza.id?.trim(),
    );
  }
}

final class MucUserItemData implements mox.StanzaHandlerExtension {
  const MucUserItemData({required this.jid});

  final String jid;

  static MucUserItemData? fromStanza(mox.Stanza stanza) {
    final mucUser = stanza.firstTag(_mucUserTag, xmlns: _mucUserXmlns);
    final item = mucUser?.firstTag(_mucUserItemTag);
    final jid = item?.attributes[_mucUserItemJidAttr]?.toString().trim();
    if (jid == null || jid.isEmpty || jid.length > _inviteRoomJidMaxLength) {
      return null;
    }
    return MucUserItemData(jid: jid);
  }
}

final class OutboundGroupchatStanzaEvent extends mox.XmppEvent {
  OutboundGroupchatStanzaEvent({required this.stanzaId, required this.roomJid});

  final String stanzaId;
  final String roomJid;
}

final class InboundGroupchatMucStanzaIdEvent extends mox.XmppEvent {
  InboundGroupchatMucStanzaIdEvent({
    required this.stanzaId,
    required this.sender,
    required this.occupantId,
    required this.senderRealJid,
    required this.originId,
    required this.mucStanzaId,
  });

  final String stanzaId;
  final mox.JID sender;
  final String? occupantId;
  final String? senderRealJid;
  final String? originId;
  final String mucStanzaId;
}

final class LegacyInboundCalendarFragmentData
    implements mox.StanzaHandlerExtension {
  const LegacyInboundCalendarFragmentData._({required this.fragment});

  final CalendarFragment fragment;

  static LegacyInboundCalendarFragmentData? _fromStanza(mox.Stanza stanza) {
    final node = stanza.firstTag(
      _calendarFragmentTag,
      xmlns: _calendarFragmentXmlns,
    );
    if (node == null) return null;
    final payloadNode = node.firstTag(_calendarFragmentPayloadTag);
    final payloadText =
        payloadNode?.innerText().trim() ?? node.innerText().trim();
    if (payloadText.isEmpty) {
      return null;
    }
    final int payloadLength = _utf8ByteLength(payloadText);
    if (payloadLength > _calendarFragmentPayloadMaxLength) {
      return null;
    }
    try {
      final decoded = jsonDecode(payloadText);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return LegacyInboundCalendarFragmentData._(
        fragment: CalendarFragment.fromJson(decoded),
      );
    } catch (_) {
      return null;
    }
  }
}

final class LegacyInboundCalendarTaskIcsData
    implements mox.StanzaHandlerExtension {
  const LegacyInboundCalendarTaskIcsData._({required this.ics});

  final String ics;

  static LegacyInboundCalendarTaskIcsData? _fromStanza(mox.Stanza stanza) {
    final node = stanza.firstTag(
      _calendarTaskIcsTag,
      xmlns: _calendarTaskIcsXmlns,
    );
    if (node == null) return null;
    final payloadNode = node.firstTag(_calendarTaskIcsPayloadTag);
    final payloadText =
        payloadNode?.innerText().trim() ?? node.innerText().trim();
    if (payloadText.isEmpty) {
      return null;
    }
    final int payloadLength = _utf8ByteLength(payloadText);
    if (payloadLength > _calendarTaskIcsPayloadMaxLength) {
      return null;
    }
    return LegacyInboundCalendarTaskIcsData._(ics: payloadText);
  }
}

final class LegacyInboundCalendarAvailabilityData
    implements mox.StanzaHandlerExtension {
  const LegacyInboundCalendarAvailabilityData._({required this.message});

  final CalendarAvailabilityMessage message;

  static LegacyInboundCalendarAvailabilityData? _fromStanza(mox.Stanza stanza) {
    final node = stanza.firstTag(
      _calendarAvailabilityTag,
      xmlns: _calendarAvailabilityXmlns,
    );
    if (node == null) return null;
    final payloadNode = node.firstTag(_calendarAvailabilityPayloadTag);
    final payloadText =
        payloadNode?.innerText().trim() ?? node.innerText().trim();
    if (payloadText.isEmpty) {
      return null;
    }
    final int payloadLength = _utf8ByteLength(payloadText);
    if (payloadLength > _calendarAvailabilityPayloadMaxLength) {
      return null;
    }
    try {
      final decoded = jsonDecode(payloadText);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return LegacyInboundCalendarAvailabilityData._(
        message: CalendarAvailabilityMessage.fromJson(decoded),
      );
    } catch (_) {
      return null;
    }
  }
}

enum PinMessageMutationScope {
  own,
  all;

  String get wireValue => switch (this) {
    PinMessageMutationScope.own => 'own',
    PinMessageMutationScope.all => 'all',
  };

  static PinMessageMutationScope fromWireValue(String? value) {
    final normalized = value?.trim();
    return switch (normalized) {
      'all' => PinMessageMutationScope.all,
      _ => PinMessageMutationScope.own,
    };
  }
}

final class PinMessageMutationData implements mox.StanzaHandlerExtension {
  PinMessageMutationData({
    required this.messageId,
    required this.pinned,
    required this.timestamp,
    this.scope = PinMessageMutationScope.own,
  });

  final String messageId;
  final bool pinned;
  final DateTime timestamp;
  final PinMessageMutationScope scope;

  mox.XMLNode toXml() {
    return mox.XMLNode.xmlns(
      tag: _pinMutationTag,
      xmlns: _pinMutationXmlns,
      attributes: {
        _pinMutationVersionAttr: _pinMutationVersionValue,
        _pinMutationMessageIdAttr: messageId,
        _pinMutationPinnedAttr: pinned.toString(),
        _pinMutationScopeAttr: scope.wireValue,
        _pinMutationTimestampAttr: timestamp.toUtc().toIso8601String(),
      },
    );
  }

  static PinMessageMutationData? fromStanza(mox.Stanza stanza) {
    final node = stanza.firstTag(_pinMutationTag, xmlns: _pinMutationXmlns);
    if (node == null) return null;
    final messageId = node.attributes[_pinMutationMessageIdAttr]
        ?.toString()
        .trim();
    if (messageId == null ||
        messageId.isEmpty ||
        isLegacyWireMessageReferenceValue(messageId) ||
        messageId.length > _pinMutationMessageIdMaxLength) {
      return null;
    }
    final pinned = _parseInviteBool(
      node.attributes[_pinMutationPinnedAttr]?.toString(),
    );
    if (pinned == null) {
      return null;
    }
    final scope = PinMessageMutationScope.fromWireValue(
      node.attributes[_pinMutationScopeAttr]?.toString(),
    );
    final rawTimestamp = node.attributes[_pinMutationTimestampAttr]
        ?.toString()
        .trim();
    if (rawTimestamp == null ||
        rawTimestamp.isEmpty ||
        rawTimestamp.length > _pinMutationTimestampMaxLength) {
      return null;
    }
    final timestamp = DateTime.tryParse(rawTimestamp);
    if (timestamp == null) {
      return null;
    }
    return PinMessageMutationData(
      messageId: messageId,
      pinned: pinned,
      scope: scope,
      timestamp: timestamp.toUtc(),
    );
  }
}

bool? _parseInviteBool(String? raw) {
  final normalized = raw?.trim().toLowerCase();
  return switch (normalized) {
    'true' || '1' || 'yes' => true,
    'false' || '0' || 'no' => false,
    _ => null,
  };
}

String? _normalizeInviteText(String? text, {required int maxLength}) {
  final trimmed = text?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.length > maxLength) return null;
  return trimmed;
}

String? _normalizeStanzaErrorType(String? rawType) {
  final trimmed = rawType?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed.toLowerCase();
}

@visibleForTesting
bool normalizeReactionNamespace(mox.Stanza stanza) {
  final reactionNode = stanza.firstTag('reactions');
  if (reactionNode == null) {
    return false;
  }
  final rawXmlns = reactionNode.attributes[_xmlNamespaceAttr]
      ?.toString()
      .trim();
  if (rawXmlns == mox.messageReactionsXmlns) {
    return false;
  }
  if (rawXmlns != null && rawXmlns.isNotEmpty) {
    return false;
  }
  reactionNode.attributes = <String, dynamic>{
    ...reactionNode.attributes,
    _xmlNamespaceAttr: mox.messageReactionsXmlns,
  };
  return true;
}

mox.XMLNode? _findStanzaErrorConditionNode(mox.XMLNode errorNode) {
  for (final child in errorNode.children) {
    final String? xmlns = child.attributes[_xmlNamespaceAttr]?.toString();
    if (xmlns != mox.fullStanzaXmlns) continue;
    final tag = child.tag.trim();
    if (tag.isEmpty) continue;
    if (tag == _errorTextTag) continue;
    return child;
  }
  return null;
}

StanzaErrorConditionData? _parseStanzaErrorCondition(mox.Stanza stanza) {
  final String? stanzaType = stanza.type?.trim();
  if (stanzaType != _messageTypeError) return null;
  final mox.XMLNode? errorNode = stanza.firstTag(_errorTag);
  if (errorNode == null) return null;
  final mox.XMLNode? conditionNode = _findStanzaErrorConditionNode(errorNode);
  final String? condition = conditionNode?.tag.trim();
  if (condition == null || condition.isEmpty) return null;
  final String? normalizedType = _normalizeStanzaErrorType(
    errorNode.attributes[_errorTypeAttr]?.toString(),
  );
  return StanzaErrorConditionData(condition: condition, type: normalizedType);
}

final class RoomOccupantIdData implements mox.StanzaHandlerExtension {
  const RoomOccupantIdData(this.id, {required this.valid});

  factory RoomOccupantIdData.fromStanza(mox.Stanza stanza) {
    final elements = stanza.findTags('occupant-id', xmlns: mox.occupantIdXmlns);
    if (elements.isEmpty) return const RoomOccupantIdData(null, valid: true);
    final id = elements.singleOrNull?.attributes['id'];
    return id is String && id.trim().isNotEmpty && id == id.trim()
        ? RoomOccupantIdData(id, valid: true)
        : const RoomOccupantIdData(null, valid: false);
  }

  final String? id;
  final bool valid;
}

final class LegacyOriginRetraction implements mox.StanzaHandlerExtension {
  const LegacyOriginRetraction();
}

final class MessageRetractionTombstoneData
    implements mox.StanzaHandlerExtension {
  const MessageRetractionTombstoneData({this.legacyOriginId});

  final String? legacyOriginId;
}

final class MessageRetractionManager extends mox.XmppManagerBase {
  MessageRetractionManager() : super(mox.messageRetractionManager);

  static const xmlns = 'urn:xmpp:message-retract:1';

  static bool containsRetraction(mox.Stanza stanza) =>
      stanza.firstTag('retract', xmlns: xmlns) != null ||
      stanza.firstTag('retracted', xmlns: xmlns) != null ||
      stanza.firstTag('retracted', xmlns: mox.messageRetractionXmlns) != null ||
      stanza
          .findTags('apply-to', xmlns: mox.fasteningXmlns)
          .any(
            (node) =>
                node.firstTag('retract', xmlns: mox.messageRetractionXmlns) !=
                null,
          );

  @override
  List<String> getDiscoFeatures() => [xmlns, mox.messageRetractionXmlns];

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: 'message',
      priority: -99,
      callback: _onMessage,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  Future<mox.StanzaHandlerData> _onMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    if (stanza.type == 'error' || !containsRetraction(stanza)) return state;
    final current = stanza.findTags('retract', xmlns: xmlns);
    final legacy = stanza
        .findTags('apply-to', xmlns: mox.fasteningXmlns)
        .where(
          (node) =>
              node.firstTag('retract', xmlns: mox.messageRetractionXmlns) !=
              null,
        )
        .toList(growable: false);
    final tombstones = [
      ...stanza.findTags('retracted', xmlns: xmlns),
      ...stanza.findTags('retracted', xmlns: mox.messageRetractionXmlns),
    ];
    if (current.length + legacy.length + tombstones.length != 1 ||
        stanza.firstTag('replace', xmlns: mox.lmcXmlns) != null ||
        stanza.firstTag('reactions', xmlns: mox.messageReactionsXmlns) !=
            null) {
      return rejectIncomingMessage(state);
    }
    if (tombstones.isNotEmpty) {
      final tombstone = tombstones.single;
      if (tombstone.attributes['xmlns'] == xmlns) {
        if (_reference(tombstone) == null) return rejectIncomingMessage(state);
        state.extensions.set(const MessageRetractionTombstoneData());
      } else {
        final origin = tombstone.firstTag(
          'origin-id',
          xmlns: mox.stableIdXmlns,
        );
        final originId = origin == null ? null : _reference(origin);
        if (originId == null) return rejectIncomingMessage(state);
        state.extensions.set(
          MessageRetractionTombstoneData(legacyOriginId: originId),
        );
      }
      return state;
    }
    final mox.XMLNode referenceNode;
    if (current.isNotEmpty) {
      referenceNode = current.single;
    } else {
      referenceNode = legacy.single;
      if (referenceNode
              .findTags('retract', xmlns: mox.messageRetractionXmlns)
              .length !=
          1) {
        return rejectIncomingMessage(state);
      }
    }
    final referenceId = _reference(referenceNode);
    if (referenceId == null) return rejectIncomingMessage(state);
    if (legacy.isNotEmpty) state.extensions.set(const LegacyOriginRetraction());
    state.extensions.set(mox.MessageRetractionData(referenceId, null));
    return state;
  }

  String? _reference(mox.XMLNode node) {
    final raw = node.attributes['id'];
    if (raw is! String) return null;
    final reference = normalizeWireMessageReferenceValue(raw);
    return reference == raw ? reference : null;
  }

  List<mox.XMLNode> _messageSendingCallback(
    mox.TypedMap<mox.StanzaHandlerExtension> extensions,
  ) {
    final retraction = extensions.get<mox.MessageRetractionData>();
    if (retraction == null) return const [];
    final reference = normalizeWireMessageReferenceValue(retraction.id);
    if (reference == null || reference != retraction.id) {
      throw const FormatException('Retraction has no valid message reference.');
    }
    return [
      mox.XMLNode.xmlns(
        tag: 'retract',
        xmlns: xmlns,
        attributes: {'id': reference},
      ),
      if (retraction.fallback != null) ...[
        mox.XMLNode(tag: 'body', text: retraction.fallback),
        mox.XMLNode.xmlns(
          tag: 'fallback',
          xmlns: _fallbackXmlns,
          attributes: {'for': xmlns},
        ),
      ],
      mox.XMLNode.xmlns(tag: 'store', xmlns: 'urn:xmpp:hints'),
    ];
  }

  @override
  Future<void> postRegisterCallback() async {
    await super.postRegisterCallback();
    getAttributes()
        .getManagerById<mox.MessageManager>(mox.messageManager)
        ?.registerMessageSendingCallback(_messageSendingCallback);
  }
}

class MessageStanzaManager extends mox.XmppManagerBase {
  MessageStanzaManager() : super('axi.message.stanza');

  final _log = Logger('MessageStanzaManager');
  static const String _mucInviteTag = 'invite';

  @override
  List<mox.StanzaHandler> getIncomingPreStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: _messageTag,
      priority: 9997,
      callback: _onIncomingMessage,
    ),
  ];

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: _messageTag,
      priority: _outgoingMessageHandlerPriority,
      callback: _onOutgoingMessage,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<void> postRegisterCallback() async {
    await super.postRegisterCallback();
    getAttributes()
        .getManagerById<mox.MessageManager>(mox.messageManager)
        ?.registerMessageSendingCallback(_messageSendingCallback);
  }

  static bool _isMucInvite(mox.Stanza stanza) {
    final mucUser = stanza.firstTag(_mucUserTag, xmlns: _mucUserXmlns);
    if (mucUser == null) return false;
    return mucUser.firstTag(_mucInviteTag) != null;
  }

  static bool consumesArchiveMessage(
    mox.Stanza stanza, {
    required bool Function(String)? isMucJid,
  }) =>
      stanza.firstTag('event', xmlns: mox.pubsubEventXmlns) != null ||
      (stanza.from?.isNotEmpty == true && _isMucInvite(stanza)) ||
      const LegacyOmemoCodec().isProtocolOnlyArchiveStanza(
        stanza,
        isMucJid: isMucJid,
      );

  List<mox.XMLNode> _messageSendingCallback(
    mox.TypedMap<mox.StanzaHandlerExtension> extensions,
  ) {
    final nodes = <mox.XMLNode>[];
    final subject = extensions.get<MessageSubjectData>();
    if (subject != null &&
        extensions.get<LegacyOmemoEncryptionData>() == null) {
      nodes.add(mox.XMLNode(tag: _subjectTag, text: subject.subject));
    }
    final directInvite = extensions.get<DirectMucInviteData>();
    if (directInvite != null) {
      nodes.add(directInvite.toXml());
    }
    final axiInvite = extensions.get<AxiMucInvitePayload>();
    if (axiInvite != null) {
      nodes.add(axiInvite.toXml());
    }
    final pinMutation = extensions.get<PinMessageMutationData>();
    if (pinMutation != null) {
      nodes.add(pinMutation.toXml());
    }
    return nodes;
  }

  Future<mox.StanzaHandlerData> _onOutgoingMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final stanzaId = stanza.id?.trim();
    if (stanzaId == null || stanzaId.isEmpty) return state;
    final normalizedReactionNamespace = normalizeReactionNamespace(stanza);
    final reactionNode = stanza.firstTag(
      'reactions',
      xmlns: mox.messageReactionsXmlns,
    );
    if (reactionNode != null) {
      final emojis = reactionNode
          .findTags('reaction')
          .map((node) => node.innerText())
          .toList();
      _log.fine(
        'Outgoing raw reaction stanza id=$stanzaId to=${stanza.to ?? 'none'} '
        'type=${stanza.type ?? 'chat'} '
        'target=${reactionNode.attributes['id']?.toString() ?? 'none'} '
        'emojis=$emojis normalized=$normalizedReactionNamespace',
      );
    }
    final type = stanza.type?.trim();
    if (type != _messageTypeGroupchat) return state;
    final toRaw = stanza.to?.trim();
    if (toRaw == null || toRaw.isEmpty) return state;
    final roomJid = _normalizeMucRoomJidCandidate(toRaw);
    if (roomJid == null) return state;
    getAttributes().sendEvent(
      OutboundGroupchatStanzaEvent(stanzaId: stanzaId, roomJid: roomJid),
    );
    return state;
  }

  void _emitInboundGroupchatMucStanzaId(
    mox.Stanza stanza,
    MucUserItemData? item,
    RoomOccupantIdData occupant,
  ) {
    final stanzaId = stanza.id?.trim();
    if (stanzaId == null || stanzaId.isEmpty) return;
    if (stanza.type?.trim() != _messageTypeGroupchat) return;
    final fromAttr = stanza.from?.trim();
    if (fromAttr == null || fromAttr.isEmpty) return;
    late final String roomJid;
    late final mox.JID sender;
    try {
      sender = mox.JID.fromString(fromAttr);
      if (sender.resource.isEmpty) return;
      final normalizedRoom = _normalizeMucRoomJidCandidate(
        sender.toBare().toString(),
      );
      if (normalizedRoom == null) return;
      roomJid = normalizedRoom;
    } on Exception {
      return;
    }
    final references = <mox.StanzaId>[];
    for (final child in stanza.findTags(
      'stanza-id',
      xmlns: mox.stableIdXmlns,
    )) {
      final by = child.attributes['by'];
      if (by is! String || !sameBareAddress(by, roomJid)) continue;
      final id = child.attributes['id'];
      if (by != roomJid || id is! String) return;
      references.add(mox.StanzaId(id, mox.JID.fromString(by)));
    }
    final roomId = resolveRoomStanzaId(references, roomJid).id;
    if (roomId == null) return;
    if (!occupant.valid) return;
    final originIds = stanza.findTags('origin-id', xmlns: mox.stableIdXmlns);
    if (originIds.length > 1) return;
    final originId = originIds.singleOrNull?.attributes['id'];
    if (originId != null && (originId is! String || originId.isEmpty)) return;
    getAttributes().sendEvent(
      InboundGroupchatMucStanzaIdEvent(
        stanzaId: stanzaId,
        sender: sender,
        occupantId: occupant.id,
        senderRealJid: item?.jid,
        originId: originId as String?,
        mucStanzaId: roomId,
      ),
    );
  }

  Future<mox.StanzaHandlerData> _onIncomingMessage(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final hasFrom = stanza.from != null && stanza.from!.isNotEmpty;
    if (!hasFrom) {
      _log.warning('Dropping malformed message stanza missing required fields');
      return rejectIncomingMessage(state);
    }

    final StanzaErrorConditionData? errorCondition = _parseStanzaErrorCondition(
      stanza,
    );
    if (errorCondition != null) {
      state.extensions.set(errorCondition);
    }

    final mucUserItem = MucUserItemData.fromStanza(stanza);
    if (mucUserItem != null) {
      state.extensions.set(mucUserItem);
    }

    if (stanza.type == _messageTypeGroupchat) {
      final occupant = RoomOccupantIdData.fromStanza(stanza);
      state.extensions.set(occupant);
      _emitInboundGroupchatMucStanzaId(stanza, mucUserItem, occupant);
    }

    if (_isMucInvite(stanza)) {
      state.done = true;
      return state;
    }

    if (MessageRetractionManager.containsRetraction(stanza)) return state;

    final normalizedReactionNamespace = normalizeReactionNamespace(stanza);
    final reactionNode = stanza.firstTag(
      'reactions',
      xmlns: mox.messageReactionsXmlns,
    );
    if (reactionNode != null) {
      final emojis = reactionNode
          .findTags('reaction')
          .map((node) => node.innerText())
          .toList();
      _log.fine(
        'Incoming raw reaction stanza id=${stanza.id ?? 'none'} '
        'from=${stanza.from ?? 'none'} to=${stanza.to ?? 'none'} '
        'type=${stanza.type ?? 'chat'} '
        'target=${reactionNode.attributes['id']?.toString() ?? 'none'} '
        'emojis=$emojis normalized=$normalizedReactionNamespace',
      );
    }

    final directInvite = DirectMucInviteData.fromStanza(stanza);
    if (directInvite != null) {
      state.extensions.set(directInvite);
    }

    final axiInvite = AxiMucInvitePayload.fromStanza(stanza);
    if (axiInvite != null) {
      state.extensions.set(axiInvite);
    }

    final fragment = LegacyInboundCalendarFragmentData._fromStanza(stanza);
    if (fragment != null) {
      state.extensions.set(fragment);
    }
    final taskIcs = LegacyInboundCalendarTaskIcsData._fromStanza(stanza);
    if (taskIcs != null) {
      state.extensions.set(taskIcs);
    }
    final availability = LegacyInboundCalendarAvailabilityData._fromStanza(
      stanza,
    );
    if (availability != null) {
      state.extensions.set(availability);
    }
    final pinMutation = PinMessageMutationData.fromStanza(stanza);
    if (pinMutation != null) {
      state.extensions.set(pinMutation);
    }

    final mailPushHint = MailPushHintData.fromStanza(stanza);
    if (mailPushHint != null) {
      state.extensions.set(mailPushHint);
    }

    final subject = MessageSubjectData.fromStanza(stanza);
    if (subject != null) {
      state.extensions.set(subject);
    }

    final subjectNode = stanza.firstTag(_subjectTag);
    final type = stanza.type ?? stanza.attributes[_iqTypeAttr]?.toString();
    if (type == _messageTypeGroupchat &&
        subjectNode != null &&
        stanza.firstTag('body') == null &&
        stanza.firstTag('thread') == null) {
      final fromAttr = stanza.from?.trim();
      if (fromAttr?.isNotEmpty == true) {
        final subject = _normalizeInviteText(
          subjectNode.innerText(),
          maxLength: _inviteFieldMaxLength,
        );
        final roomJid = mox.JID.fromString(fromAttr!).toBare().toString();
        getAttributes().sendEvent(
          MucSubjectChangedEvent(roomJid: roomJid, subject: subject),
        );
      }
    }

    if (stanza.id == null || stanza.id!.isEmpty) {
      _log.fine('Allowing message stanza without id');
    }

    return state;
  }
}
