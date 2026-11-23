// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

enum MamPageFailure implements Exception { invalid, expiredCursor }

final class _AccountMamRequest {
  _AccountMamRequest(this.room, this.limit);
  final int limit;
  final mox.JID? room;
  final seen = <String>{};
  final incomplete = <String>{};
  final failure = Completer<mox.MAMQueryResult?>();
  String? stanzaId;
  void reject(MamPageFailure reason) {
    if (!failure.isCompleted) failure.completeError(reason);
  }
}

final class AccountMamQueryGate extends mox.XmppManagerBase {
  AccountMamQueryGate({required this.accountJid}) : super(managerId);

  static const managerId = 'axi.account.mam_result_gate';

  static const int _observerPriority = 0x7fffffff;

  final String? Function() accountJid;

  final _queries = <String, _AccountMamRequest>{};
  final _queryIdsByStanzaId = <String, String>{};

  Future<mox.MAMQueryResult?> query(
    String id, {
    mox.JID? room,
    required int limit,
    required Future<mox.MAMQueryResult?> Function() fetch,
  }) async {
    if (_queries.containsKey(id)) throw MamPageFailure.invalid;
    final request = _AccountMamRequest(room, limit);
    _queries[id] = request;
    try {
      final result = await Future.any([
        request.failure.future,
        Future.sync(fetch),
      ]);
      if (result == null) return null;
      final ids = result.messages.map((entry) => entry.id).toSet();
      final first = result.rsm?.first;
      final last = result.rsm?.last;
      if (request.incomplete.isNotEmpty ||
          ids.length > limit ||
          ids.contains('') ||
          (first != null && (ids.isEmpty || first != ids.first)) ||
          (last != null && (ids.isEmpty || last != ids.last))) {
        throw MamPageFailure.invalid;
      }
      return result;
    } finally {
      _queries.remove(id);
      _queryIdsByStanzaId.remove(request.stanzaId);
    }
  }

  void reset() {
    for (final request in _queries.values) {
      request.reject(MamPageFailure.invalid);
    }
  }

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'iq',
      priority: _observerPriority,
      callback: _observeQuery,
    ),
  ];

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => <mox.StanzaHandler>[
    mox.StanzaHandler(
      stanzaTag: 'iq',
      priority: _observerPriority,
      callback: _observeQueryTerminal,
    ),
    mox.StanzaHandler(
      stanzaTag: 'message',
      tagName: 'result',
      tagXmlns: mox.mamXmlns,
      priority: _observerPriority,
      callback: _gateResult,
    ),
  ];

  @override
  Future<bool> isSupported() async => true;

  Future<mox.StanzaHandlerData> _observeQuery(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final query = stanza.firstTag('query', xmlns: mox.mamXmlns);
    final queryId = query?.attributes['queryid'] as String?;
    final stanzaId = stanza.id;
    final request = _queries[queryId];
    if (queryId == null ||
        request == null ||
        stanzaId == null ||
        stanzaId.isEmpty) {
      return state;
    }
    _queryIdsByStanzaId[stanzaId] = queryId;
    request.stanzaId = stanzaId;
    return state;
  }

  Future<mox.StanzaHandlerData> _observeQueryTerminal(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final fin = stanza.firstTag('fin', xmlns: mox.mamXmlns);
    final queryIdFromFin = fin?.attributes['queryid'] as String?;
    final stanzaId = stanza.id;
    final queryId = _queryIdsByStanzaId[stanzaId];
    final request = _queries[queryId];
    if (request == null) {
      if (fin != null) state.done = true;
      return state;
    }
    if (!_hasExpectedArchiveEnvelope(stanza, request.room)) {
      return state..done = true;
    }
    if (queryIdFromFin != null && queryIdFromFin != queryId) {
      request.reject(MamPageFailure.invalid);
      return state..done = true;
    }
    final stable = fin?.attributes['stable'];
    if (stable == 'false' || stable == '0') {
      request.reject(MamPageFailure.invalid);
    }
    if (stanza.type == 'error') {
      final error = stanza.firstTag('error');
      request.reject(
        error?.firstTag('item-not-found', xmlns: mox.fullStanzaXmlns) != null
            ? MamPageFailure.expiredCursor
            : MamPageFailure.invalid,
      );
    }
    return state;
  }

  Future<mox.StanzaHandlerData> _gateResult(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final result = stanza.firstTag('result', xmlns: mox.mamXmlns);
    final queryId = result?.attributes['queryid'] as String?;
    final request = _queries[queryId];
    if (request == null) {
      if (queryId == null || queryId.isEmpty) {
        for (final active in _queries.values) {
          if (_hasExpectedArchiveEnvelope(stanza, active.room)) {
            active.reject(MamPageFailure.invalid);
          }
        }
      }
      return state..done = true;
    }
    if (request.failure.isCompleted ||
        !_hasExpectedArchiveEnvelope(stanza, request.room)) {
      return state..done = true;
    }
    final archiveId = result?.attributes['id'] as String?;
    if (archiveId == null || archiveId.isEmpty) {
      request.reject(MamPageFailure.invalid);
      return state..done = true;
    }
    if (request.seen.contains(archiveId)) return state..done = true;
    final forwarded = result!.firstTag('forwarded', xmlns: mox.forwardedXmlns);
    final payload = forwarded?.children
        .where(
          (child) =>
              (child.tag == 'message' ||
                  child.tag == 'iq' ||
                  child.tag == 'presence') &&
              (child.attributes['xmlns'] == null ||
                  child.attributes['xmlns'] == mox.stanzaXmlns),
        )
        .singleOrNull;
    if (payload?.tag != 'message') {
      request.incomplete.add(archiveId);
      if (request.seen.length + request.incomplete.length > request.limit) {
        request.reject(MamPageFailure.invalid);
      }
      return state..done = true;
    }
    request.incomplete.remove(archiveId);
    request.seen.add(archiveId);
    if (request.seen.length + request.incomplete.length > request.limit) {
      request.reject(MamPageFailure.invalid);
      return state..done = true;
    }
    return state;
  }

  bool _hasExpectedArchiveEnvelope(mox.Stanza stanza, mox.JID? room) {
    final accountAddress = accountJid();
    if (accountAddress == null) return false;
    final recipient = stanza.to?.trim();
    if (recipient != null &&
        recipient.isNotEmpty &&
        !sameBareAddress(recipient, accountAddress)) {
      return false;
    }
    final sender = stanza.from?.trim();
    if (room != null) {
      return sender != null &&
          mox.JID.isValidJID(sender) &&
          parseJid(sender)?.isBare() == true &&
          sameBareAddress(sender, room.toBare().toString());
    }
    if (sender == null ||
        sender.isEmpty ||
        sameBareAddress(sender, accountAddress)) {
      return true;
    }
    final senderJid = parseJid(sender);
    final account = parseJid(accountAddress);
    return senderJid != null &&
        account != null &&
        senderJid.local.isEmpty &&
        senderJid.domain.toLowerCase() == account.domain.toLowerCase();
  }
}
