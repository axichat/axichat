// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

enum MamPageFailure implements Exception { invalid, expiredCursor }

final class AccountMamPage {
  AccountMamPage._(this.complete, this.rsm, this.queryId);
  final bool complete;
  final mox.ResultSetManagement? rsm;
  final String? queryId;

  final entries =
      <
        ({String id, DateTime? timestamp, mox.Stanza? message, bool rejected})
      >[];
}

Future<T> waitForMamIngestion<T>(
  Future<T> writes, {
  required int Function() checked,
  required Duration idleTimeout,
  required Future<T> Function(Future<T>) untilDisconnected,
}) async {
  var previous = checked();
  final stalled = Completer<T>();
  final timer = Timer.periodic(idleTimeout, (timer) {
    final current = checked();
    if (current > previous) {
      previous = current;
      return;
    }
    timer.cancel();
    stalled.completeError(
      TimeoutException('Archive ingestion stalled', idleTimeout),
    );
  });
  try {
    return await untilDisconnected(Future.any([writes, stalled.future]));
  } finally {
    timer.cancel();
  }
}

final class _AccountMamRequest {
  _AccountMamRequest(this.room, this.limit);
  final int limit;
  final mox.JID? room;
  final observed = <String, DateTime?>{};
  final incomplete = <String>{};
  final rejectedIds = <String>{};
  final failure = Completer<mox.MAMQueryResult?>();
  String? stanzaId;
  bool? numericCompletion;
  void reject(MamPageFailure reason) {
    if (!failure.isCompleted) failure.completeError(reason);
  }
}

extension ArchiveMessageRejection on mox.XmppManagerBase {
  mox.StanzaHandlerData rejectIncomingMessage(mox.StanzaHandlerData state) {
    if (state.extensions.get<mox.MAMContextData>() case mox.MAMContextData(
      isFromMAM: true,
      queryId: final queryId?,
      mamId: final id?,
    )) {
      final gate = getAttributes().getManagerById<AccountMamQueryGate>(
        AccountMamQueryGate.managerId,
      );
      gate?._queries[queryId]?.rejectedIds.add(id);
    }
    return state..done = true;
  }
}

final class AccountMamQueryGate extends mox.XmppManagerBase {
  AccountMamQueryGate({required this.accountJid}) : super(managerId);

  static const managerId = 'axi.account.mam_result_gate';

  static const int _observerPriority = 0x7fffffff;

  final String? Function() accountJid;

  final _queries = <String, _AccountMamRequest>{};
  final _queryIdsByStanzaId = <String, String>{};

  Future<AccountMamPage?> query(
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
      final payloads = <String, mox.MAMMessage>{};
      for (final message in result.messages) {
        payloads.putIfAbsent(message.id, () => message);
      }
      final observed = request.observed;
      final ids = observed.isEmpty ? payloads.keys : observed.keys;
      final first = result.rsm?.first;
      final last = result.rsm?.last;
      if (request.incomplete.isNotEmpty ||
          ids.length > limit ||
          ids.contains('') ||
          (observed.isNotEmpty &&
              payloads.keys.any((id) => !observed.containsKey(id))) ||
          (first != null && (ids.isEmpty || first != ids.first)) ||
          (last != null && (ids.isEmpty || last != ids.last))) {
        throw MamPageFailure.invalid;
      }
      final page = AccountMamPage._(
        request.numericCompletion ?? result.complete,
        result.rsm,
        result.queryId,
      );
      for (final id in ids) {
        final payload = payloads[id];
        final redactedAt = observed[id];
        if (redactedAt != null && payload == null) {
          page.entries.add((
            id: id,
            timestamp: redactedAt,
            message: null,
            rejected: false,
          ));
        } else if (redactedAt == null && payload != null) {
          page.entries.add((
            id: id,
            timestamp: payload.delay?.timestamp.toUtc(),
            message: payload.message,
            rejected: request.rejectedIds.contains(id),
          ));
        } else {
          throw MamPageFailure.invalid;
        }
      }
      return page;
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
    request.numericCompletion = switch (fin?.attributes['complete']) {
      '1' => true,
      '0' => false,
      _ => null,
    };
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
    final observed = request.observed;
    if (observed.containsKey(archiveId) && observed[archiveId] == null) {
      return state..done = true;
    }
    final forwarded = result!.children
        .where(
          (child) =>
              child.tag == 'forwarded' &&
              child.attributes['xmlns'] == mox.forwardedXmlns,
        )
        .singleOrNull;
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
    final hasMessage = payload?.tag == 'message';
    if (hasMessage) {
      request.incomplete.remove(archiveId);
      observed[archiveId] = null;
    } else if (!observed.containsKey(archiveId)) {
      final delay = forwarded?.children.singleOrNull;
      final stamp =
          delay?.tag == 'delay' &&
              delay?.attributes['xmlns'] == mox.delayedDeliveryXmlns
          ? delay?.attributes['stamp']
          : null;
      final time = stamp is String ? _redactionTime(stamp) : null;
      if (time != null) {
        request.incomplete.remove(archiveId);
        observed[archiveId] = time;
      } else {
        request.incomplete.add(archiveId);
      }
    }
    if (observed.length + request.incomplete.length > request.limit) {
      request.reject(MamPageFailure.invalid);
      return state..done = true;
    }
    if (!hasMessage) state.done = true;
    return state;
  }

  static final _delayStamp = RegExp(
    r'^([0-9]{4})-(0[1-9]|1[0-2])-([0-3][0-9])T'
    r'(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:\.[0-9]+)?'
    r'(?:Z|[+-](?:(?:0[0-9]|1[0-3]):[0-5][0-9]|14:00))$',
  );

  static DateTime? _redactionTime(String stamp) {
    final match = _delayStamp.firstMatch(stamp);
    if (match == null || match.end != stamp.length) return null;
    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    if (year == 0 ||
        day == 0 ||
        DateTime.utc(year, month, day).month != month) {
      return null;
    }
    return DateTime.tryParse(stamp);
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
