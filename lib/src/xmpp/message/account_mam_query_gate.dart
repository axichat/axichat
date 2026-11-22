// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

enum _PageIssue { unusable, expiredCursor }

final class _AccountMamRequest {
  String? stanzaId;
  _PageIssue? issue;
}

final class AccountMamQueryGate extends mox.XmppManagerBase {
  AccountMamQueryGate({
    required this.accountJid,
    this.allowOtherArchives = false,
  }) : super(managerId);

  static const managerId = 'axi.account.mam_result_gate';

  static const int _observerPriority = 0x7fffffff;

  final String? Function() accountJid;
  final bool allowOtherArchives;
  final _queries = <String, _AccountMamRequest>{};
  final _queryIdsByStanzaId = <String, String>{};

  void beginQuery(String id) => _queries[id] = _AccountMamRequest();

  bool isUnusable(String id) => _queries[id]?.issue == _PageIssue.unusable;

  bool isCursorNotFound(String id) =>
      _queries[id]?.issue == _PageIssue.expiredCursor;

  void finishQuery(String id) {
    final stanzaId = _queries.remove(id)?.stanzaId;
    if (stanzaId != null) _queryIdsByStanzaId.remove(stanzaId);
  }

  void reset() {
    _queries.clear();
    _queryIdsByStanzaId.clear();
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
    final stanzaId = stanza.id?.trim();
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
    final stanzaId = stanza.id?.trim();
    final queryId = _queryIdsByStanzaId[stanzaId];
    final request = _queries[queryId];
    if (request == null) {
      if (fin != null &&
          (!allowOtherArchives || _queries.containsKey(queryIdFromFin))) {
        state.done = true;
      }
      return state;
    }
    if (!_hasExpectedArchiveEnvelope(stanza)) return state..done = true;
    if (queryIdFromFin != null && queryIdFromFin != queryId) {
      request.issue = _PageIssue.unusable;
      return state..done = true;
    }
    final stable = fin?.attributes['stable'] as String?;
    if (stable == 'false' || stable == '0') {
      request.issue = _PageIssue.unusable;
    }
    final error = stanza.firstTag('error');
    if (stanza.type == 'error' &&
        error?.firstTag('item-not-found', xmlns: mox.fullStanzaXmlns) != null) {
      request.issue ??= _PageIssue.expiredCursor;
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
      if ((queryId == null || queryId.isEmpty) &&
          _hasExpectedArchiveEnvelope(stanza)) {
        for (final active in _queries.values) {
          active.issue = _PageIssue.unusable;
        }
        return state..done = true;
      }
      if (!allowOtherArchives ||
          (queryId?.startsWith('axi-history-') == true)) {
        state.done = true;
      }
      return state;
    }
    if (!_hasExpectedArchiveEnvelope(stanza)) return state..done = true;
    final archiveId = result?.attributes['id'] as String?;
    if (archiveId == null || archiveId.trim().isEmpty) {
      request.issue = _PageIssue.unusable;
      state.done = true;
    }
    return state;
  }

  bool _hasExpectedArchiveEnvelope(mox.Stanza stanza) {
    final accountAddress = accountJid();
    if (accountAddress == null) return false;
    final recipient = stanza.to?.trim();
    if (recipient != null &&
        recipient.isNotEmpty &&
        !sameBareAddress(recipient, accountAddress)) {
      return false;
    }
    final sender = stanza.from?.trim();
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
