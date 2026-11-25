// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class MucConfigurationChangedEvent extends mox.XmppEvent {
  MucConfigurationChangedEvent(this.roomJid);
  final String roomJid;
}

final class MucSelfPresenceEvent extends mox.XmppEvent {
  MucSelfPresenceEvent({
    required this.roomJid,
    required this.occupantJid,
    required this.nick,
    required this.affiliation,
    required this.role,
    required this.isAvailable,
    required this.isError,
    required this.isNickChange,
    required this.statusCodes,
    this.reason,
    this.errorCondition,
    this.errorText,
    this.newNick,
    this.isRoomDestroyed = false,
    this.destroyAlternateRoomJid,
  });

  final String roomJid;
  final String occupantJid;
  final String nick;
  final String affiliation;
  final String role;
  final bool isAvailable;
  final bool isError;
  final bool isNickChange;
  final Set<String> statusCodes;
  final String? reason;
  final String? errorCondition;
  final String? errorText;
  final String? newNick;
  final bool isRoomDestroyed;
  final String? destroyAlternateRoomJid;

  OccupantAffiliation get occupantAffiliation =>
      OccupantAffiliation.fromString(affiliation);

  OccupantRole get occupantRole => OccupantRole.fromString(role);

  MucJoinErrorCondition? get parsedErrorCondition =>
      MucJoinErrorCondition.fromString(errorCondition);

  bool get shouldLeaveRoom => !isAvailable && !isNickChange;

  String get nextNick {
    if (isNickChange && newNick?.isNotEmpty == true) {
      return newNick!.trim();
    }
    return nick.trim();
  }

  String get nextOccupantJid {
    if (isNickChange && newNick?.isNotEmpty == true) {
      return '$roomJid/${newNick!.trim()}';
    }
    return occupantJid;
  }

  bool hasStatus(MucStatusCode code) => statusCodes.contains(code.code);

  bool get shouldArchiveRoom =>
      isRoomDestroyed ||
      hasStatus(MucStatusCode.roomShutdown) ||
      hasStatus(MucStatusCode.removedByAffiliationChange) ||
      hasStatus(MucStatusCode.removedByMembersOnlyChange);
}

final class MucJoinBootstrapManager extends mox.XmppManagerBase {
  MucJoinBootstrapManager() : super(_mucJoinBootstrapManagerId);

  static const String _mucJoinBootstrapManagerId = 'axi_muc_join_bootstrap';

  static final int _handlerPriority =
      mox.PresenceManager.presenceHandlerPriority + 2;

  static const int _outgoingHandlerPriority = 120;
  static const String _presenceTag = 'presence';
  static const String _passwordTag = 'password';
  static const String _presenceTypeUnavailable = 'unavailable';
  static const String _presenceTypeError = 'error';

  @override
  Future<bool> isSupported() async => true;

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: 'message',
      tagName: 'x',
      tagXmlns: _mucUserXmlns,
      priority: _handlerPriority,
      callback: (stanza, state) async {
        final from = stanza.from;
        if (from == null ||
            stanza.type != 'groupchat' ||
            validatedBareAddress(from) != from) {
          return state;
        }
        final statuses = stanza
            .firstTag('x', xmlns: _mucUserXmlns)
            ?.findTags('status');
        if (statuses?.any(
              (status) =>
                  status.attributes['code'] ==
                  MucStatusCode.configurationChanged.code,
            ) ==
            true) {
          getAttributes().sendEvent(MucConfigurationChangedEvent(from));
        }
        return state;
      },
    ),
    mox.StanzaHandler(
      stanzaTag: _presenceTag,
      priority: _handlerPriority,
      callback: _onPresence,
    ),
  ];

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => [
    mox.StanzaHandler(
      stanzaTag: _presenceTag,
      priority: _outgoingHandlerPriority,
      callback: _onOutgoingPresence,
    ),
  ];

  final Map<String, String> _roomPasswords = {};
  final Map<String, String> _roomNicknames = {};

  void rememberPassword({required String roomJid, required String password}) {
    final normalizedRoom = _normalizeRoomKey(roomJid);
    if (normalizedRoom == null || password.trim().isEmpty) return;
    _roomPasswords[normalizedRoom] = password.trim();
  }

  void forgetPassword(String roomJid) {
    final normalizedRoom = _normalizeRoomKey(roomJid);
    if (normalizedRoom == null) return;
    _roomPasswords.remove(normalizedRoom);
  }

  void rememberNickname({required String roomJid, required String nickname}) {
    final normalizedRoom = _normalizeRoomKey(roomJid);
    final normalizedNick = nickname.trim();
    if (normalizedRoom == null || normalizedNick.isEmpty) return;
    _roomNicknames[normalizedRoom] = normalizedNick;
  }

  void forgetNickname(String roomJid) {
    final normalizedRoom = _normalizeRoomKey(roomJid);
    if (normalizedRoom == null) return;
    _roomNicknames.remove(normalizedRoom);
  }

  String? passwordForRoom(String roomJid) {
    final normalizedRoom = _normalizeRoomKey(roomJid);
    if (normalizedRoom == null) return null;
    return _roomPasswords[normalizedRoom];
  }

  String? _nickForRoom(String roomJid) {
    final normalizedRoom = _normalizeRoomKey(roomJid);
    if (normalizedRoom == null) return null;
    return _roomNicknames[normalizedRoom];
  }

  String? _normalizeRoomKey(String roomJid) {
    final trimmed = roomJid.trim();
    if (trimmed.isEmpty) return null;
    try {
      return mox.JID.fromString(trimmed).toBare().toString();
    } on Exception {
      return null;
    }
  }

  String? _extractRoomNickname(String roomJid) {
    final trimmed = roomJid.trim();
    if (trimmed.isEmpty) return null;
    try {
      final jid = mox.JID.fromString(trimmed);
      final nickname = jid.resource.trim();
      if (nickname.isEmpty) return null;
      return nickname;
    } on Exception {
      return null;
    }
  }

  Future<mox.StanzaHandlerData> _onOutgoingPresence(
    mox.Stanza presence,
    mox.StanzaHandlerData state,
  ) async {
    if (presence.type == _presenceTypeUnavailable) return state;
    final mucJoin = presence.firstTag('x', xmlns: _mucJoinXmlns);
    if (mucJoin == null) return state;

    final toAttr = presence.attributes['to']?.toString().trim();
    if (toAttr == null || toAttr.isEmpty) return state;

    final normalizedRoom = _normalizeRoomKey(toAttr);
    if (normalizedRoom == null) return state;

    final nickname = _extractRoomNickname(toAttr);
    if (nickname != null) {
      _roomNicknames[normalizedRoom] = nickname;
    }

    final password = _roomPasswords[normalizedRoom];
    if (password == null || password.isEmpty) return state;
    if (mucJoin.firstTag(_passwordTag) != null) return state;

    mucJoin.addChild(mox.XMLNode(tag: _passwordTag, text: password));
    return state;
  }

  Future<mox.StanzaHandlerData> _onPresence(
    mox.Stanza presence,
    mox.StanzaHandlerData state,
  ) async {
    final fromAttr = presence.from;
    if (fromAttr == null || fromAttr.isEmpty) return state;
    final fromJid = mox.JID.fromString(fromAttr);
    final String? presenceType = presence.type;
    final bool isErrorPresence = presenceType == _presenceTypeError;
    final nick = fromJid.resource;
    if (nick.isEmpty && !isErrorPresence) return state;

    final mucUser = presence.firstTag('x', xmlns: _mucUserXmlns);
    final item = mucUser?.firstTag('item');
    if (mucUser == null || item == null) {
      if (!isErrorPresence) return state;
      final roomJid = fromJid.toBare().toString();
      final String? resolvedNick = _resolveSelfPresenceNick(
        roomJid: roomJid,
        stanzaNick: nick,
      );
      if (resolvedNick == null) return state;
      final Set<String> statuses =
          mucUser
              ?.findTags('status')
              .map((status) => status.attributes['code'])
              .whereType<String>()
              .toSet() ??
          const <String>{};
      if (!_isSelfPresenceForError(
        presence: presence,
        roomJid: roomJid,
        nick: resolvedNick,
        statusCodes: statuses,
      )) {
        return state;
      }
      final occupantJid = nick.isNotEmpty
          ? fromJid.toString()
          : '$roomJid/$resolvedNick';
      final errorNode = presence.firstTag(_errorTag);
      final conditionNode = errorNode == null
          ? null
          : _findStanzaErrorConditionNode(errorNode);
      final errorCondition = conditionNode?.tag.trim();
      final errorTextNode = errorNode?.firstTag(_errorTextTag);
      final errorTextRaw = errorTextNode?.innerText().trim();
      getAttributes().sendEvent(
        MucSelfPresenceEvent(
          roomJid: roomJid,
          occupantJid: occupantJid,
          nick: resolvedNick,
          affiliation: OccupantAffiliation.none.xmlValue,
          role: OccupantRole.none.xmlValue,
          isAvailable: false,
          isError: true,
          isNickChange: false,
          statusCodes: statuses,
          reason: null,
          errorCondition: errorCondition?.isNotEmpty == true
              ? errorCondition
              : null,
          errorText: errorTextRaw?.isNotEmpty == true ? errorTextRaw : null,
          newNick: null,
          isRoomDestroyed: false,
          destroyAlternateRoomJid: null,
        ),
      );
      return state;
    }

    final statuses = mucUser
        .findTags('status')
        .map((status) => status.attributes['code'])
        .whereType<String>()
        .toSet();
    final roomBare = fromJid.toBare();
    final roomJid = roomBare.toString();
    final storedNick = _nickForRoom(roomJid);
    final trimmedStoredNick = storedNick?.trim();
    final bool isSelfByStoredNick =
        trimmedStoredNick?.isNotEmpty == true &&
        trimmedStoredNick!.toLowerCase() == nick.toLowerCase();
    final isSelfPresence =
        statuses.contains(MucStatusCode.selfPresence.code) ||
        statuses.contains(MucStatusCode.nickAssigned.code) ||
        isSelfByStoredNick;
    if (!isSelfPresence) return state;
    final resolvedStatuses = statuses.contains(MucStatusCode.selfPresence.code)
        ? statuses
        : <String>{...statuses, MucStatusCode.selfPresence.code};
    final bool isError = presenceType == _presenceTypeError;
    final bool isUnavailable = presenceType == _presenceTypeUnavailable;
    final bool isAvailable = !isUnavailable && !isError;
    final newNickAttr = item.attributes['nick'];
    final newNick = newNickAttr is String ? newNickAttr.trim() : null;
    final isNickChange =
        statuses.contains(MucStatusCode.nickChange.code) &&
        newNick?.isNotEmpty == true;
    final affiliationAttr = item.attributes['affiliation'];
    final roleAttr = item.attributes['role'];
    final affiliation = affiliationAttr is String ? affiliationAttr : 'none';
    final role = roleAttr is String ? roleAttr : 'none';
    final reason = item.firstTag('reason')?.innerText().trim();
    final destroyNode = mucUser.firstTag(_destroyTag);
    final destroyReason = destroyNode?.firstTag(_reasonTag)?.innerText().trim();
    final destroyJidAttr = destroyNode?.attributes[_jidAttr];
    final destroyAlternateRoomJid =
        destroyJidAttr is String && destroyJidAttr.trim().isNotEmpty
        ? destroyJidAttr.trim()
        : null;
    final resolvedReason = reason?.isNotEmpty == true
        ? reason
        : destroyReason?.isNotEmpty == true
        ? destroyReason
        : null;

    getAttributes().sendEvent(
      MucSelfPresenceEvent(
        roomJid: roomJid,
        occupantJid: fromJid.toString(),
        nick: nick,
        affiliation: affiliation,
        role: role,
        isAvailable: isAvailable,
        isError: isError,
        isNickChange: isNickChange,
        statusCodes: resolvedStatuses,
        reason: resolvedReason,
        errorCondition: null,
        errorText: null,
        newNick: isNickChange ? newNick : null,
        isRoomDestroyed: destroyNode != null,
        destroyAlternateRoomJid: destroyAlternateRoomJid,
      ),
    );

    return state;
  }

  bool _matchesBareJid(String left, String right) {
    final normalizedLeft = _normalizeRoomKey(left);
    final normalizedRight = _normalizeRoomKey(right);
    if (normalizedLeft == null || normalizedRight == null) return false;
    return normalizedLeft == normalizedRight;
  }

  String? _resolveSelfPresenceNick({
    required String roomJid,
    required String stanzaNick,
  }) {
    if (stanzaNick.isNotEmpty) return stanzaNick;
    final storedNick = _nickForRoom(roomJid);
    if (storedNick == null || storedNick.isEmpty) return null;
    return storedNick;
  }

  bool _isSelfPresenceForError({
    required mox.Stanza presence,
    required String roomJid,
    required String nick,
    required Set<String> statusCodes,
  }) {
    if (statusCodes.contains(MucStatusCode.selfPresence.code) ||
        statusCodes.contains(MucStatusCode.nickAssigned.code)) {
      return true;
    }
    final String? toAttr = presence.to;
    final String ownBareJid = _ownBareJid();
    if (toAttr != null && toAttr.isNotEmpty) {
      if (_matchesBareJid(toAttr, ownBareJid)) return true;
    }
    final storedNick = _nickForRoom(roomJid);
    if (storedNick == null || storedNick.isEmpty) return false;
    return storedNick.toLowerCase() == nick.toLowerCase();
  }

  String _ownBareJid() {
    try {
      return getAttributes().getConnectionSettings().jid.toBare().toString();
    } on Exception {
      return getAttributes().getFullJID().toBare().toString();
    }
  }
}
