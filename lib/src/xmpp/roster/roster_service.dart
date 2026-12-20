// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

mixin RosterService
    on
        XmppBase,
        BaseStreamService,
        MessageService,
        AvatarService,
        ChatsService {
  final Map<
    ({XmppConnection connection, String jid}),
    ({String title, Future<void> operation})
  >
  _pendingRosterRenames = {};

  @override
  void _setConnection(XmppConnection connection) {
    super._setConnection(connection);
    _pendingRosterRenames.removeWhere(
      (key, _) => !identical(key.connection, connection),
    );
  }

  Future<List<RosterItem>> loadRosterSnapshot() async {
    return _dbOpReturning<XmppDatabase, List<RosterItem>>(
      (db) => db.getRosterContacts(),
    );
  }

  Stream<List<RosterItem>> rosterStream() =>
      createPaginatedStream<RosterItem, XmppDatabase>(
        watchFunction: (db) async =>
            db.watchRoster(start: 0, end: basePageItemLimit),
        getFunction: (db) => db.getRosterContacts(),
      );

  Stream<List<Invite>> invitesStream({
    int start = 0,
    int end = basePageItemLimit,
  }) => createPaginatedStream<Invite, XmppDatabase>(
    watchFunction: (db) async => db.watchInvites(start: start, end: end),
    getFunction: (db) => db.getInvites(start: start, end: end),
  );

  final _rosterLog = Logger('RosterService');
  static const String _rosterFetchOnLoginOperationName =
      'RosterService.requestRosterOnLogin';

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: _rosterFetchOnLoginOperationName,
        priority: 0,
        lane: 'roster',
        triggers: const <XmppBootstrapTrigger>{
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: _rosterFetchOnLoginOperationName,
        run: () async {
          _rosterLog.info('Fetching roster...');
          await requestRoster();
        },
      ),
    );
    manager.registerHandler<mox.SubscriptionRequestReceivedEvent>((
      event,
    ) async {
      final accountJid = validatedBareAddress(myJid);
      if (accountJid == null) return;
      await _dbOp<XmppDatabase>(
        (db) => db.saveRosterSubscriptionRequest(
          accountJid: accountJid,
          requesterJid: event.from.toBare().toString(),
        ),
        awaitDatabase: true,
      );
    });
  }

  late final _rosterState = XmppRosterStateManager(owner: this);

  @override
  List<mox.XmppManagerBase> get featureManagers {
    final connection = _connection;
    return <mox.XmppManagerBase>[
      ...super.featureManagers,
      XmppRosterManager(
        _rosterState,
        isCurrent: () => identical(connection, _connection),
      ),
    ];
  }

  Future<bool> requestRoster() async {
    final epoch = lifecycleEpoch;
    final connection = _connection;
    final result = await connection.requestRoster(
      apply: (roster) async {
        if (epoch != lifecycleEpoch || !identical(connection, _connection)) {
          return;
        }
        await _rosterState.handleRosterFetch(roster);
      },
    );
    return epoch == lifecycleEpoch &&
        identical(connection, _connection) &&
        (result == null || result.isType<mox.RosterRequestResult>());
  }

  Future<void> addToRoster({required String jid, String? title}) async {
    if (!protocolActionsReady) throw XmppRosterException();
    final normalized = validatedBareAddress(jid);
    final account = validatedBareAddress(myJid);
    if (normalized == null || account == null) {
      throw XmppRosterException();
    }
    final epoch = lifecycleEpoch;
    final connection = _connection;
    if (await isRosterRoom(accountJid: account, peerJid: normalized)) {
      throw XmppRosterException();
    }
    _requireCurrentRosterEdit(account, epoch, connection);
    final trimmedTitle = title?.trim();
    _rosterLog.info('Requesting to add roster entry...');
    if (!await connection.addToRoster(normalized, title: trimmedTitle)) {
      throw XmppRosterException();
    }

    _rosterLog.info('Requesting roster subscription...');
    _requireCurrentRosterEdit(account, epoch, connection);
    Ask? ask;
    final preApproved = await connection.preApproveSubscription(normalized);
    if (!preApproved) {
      _requireCurrentRosterEdit(account, epoch, connection);
      final requested = await connection.requestSubscription(normalized);
      if (!requested) {
        _rosterLog.severe('Failed to request roster subscription.');
        throw XmppRosterException();
      }
      ask = Ask.subscribe;
    }
    fireAndForget(
      () => _refreshRosterAfterAdd(jid: normalized, ask: ask),
      operationName: 'RosterService.requestRosterAfterAdd',
      loggerName: 'RosterService',
    );
  }

  Future<void> renameRosterContact({
    required String jid,
    required String title,
  }) async {
    if (!protocolActionsReady) throw XmppRosterException();
    final epoch = lifecycleEpoch;
    final connection = _connection;
    final accountJid = validatedBareAddress(myJid);
    final normalized = validatedBareAddress(jid);
    final trimmedTitle = title.trim();
    if (accountJid == null ||
        normalized == null ||
        !connection.hasConnectionSettings ||
        connection.connectionSettings.jid.toBare().toString() != accountJid) {
      throw XmppRosterException();
    }
    final key = (connection: connection, jid: normalized);
    final existing = _pendingRosterRenames[key];
    if (existing != null) {
      await existing.operation;
      if (epoch != lifecycleEpoch || !identical(_connection, connection)) {
        throw XmppAbortedException();
      }
      if (existing.title == trimmedTitle) return;
      return renameRosterContact(jid: normalized, title: trimmedTitle);
    }

    late final Future<void> operation;
    operation = Future<void>.microtask(() async {
      try {
        if (epoch != lifecycleEpoch ||
            !identical(_connection, connection) ||
            myJid != accountJid) {
          throw XmppAbortedException();
        }
        if (!await connection.renameRosterItem(normalized, trimmedTitle)) {
          throw XmppRosterException();
        }
        if (epoch != lifecycleEpoch ||
            !identical(_connection, connection) ||
            myJid != accountJid) {
          throw XmppAbortedException();
        }
        await _dbOpReturning<XmppDatabase, void>(
          (db) => db.setRosterContactName(normalized, trimmedTitle),
        );
      } on TimeoutException {
        throw XmppRosterException();
      } on SocketException {
        throw XmppRosterException();
      } finally {
        if (identical(_pendingRosterRenames[key]?.operation, operation)) {
          _pendingRosterRenames.remove(key);
        }
      }
    });
    _pendingRosterRenames[key] = (title: trimmedTitle, operation: operation);
    await operation;
  }

  Future<void> _refreshRosterAfterAdd({
    required String jid,
    required Ask? ask,
  }) async {
    final retryDelays = _rosterRefreshRetryDelays();

    for (final delay in retryDelays) {
      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }

      final existingBeforeRefresh =
          await _dbOpReturning<XmppDatabase, RosterItem?>(
            (db) => db.getRosterItem(jid),
          );
      if (existingBeforeRefresh != null) {
        await _updateRosterAskIfNeeded(item: existingBeforeRefresh, ask: ask);
        return;
      }

      await requestRoster();

      final refreshedItem = await _dbOpReturning<XmppDatabase, RosterItem?>(
        (db) => db.getRosterItem(jid),
      );
      if (refreshedItem != null) {
        await _updateRosterAskIfNeeded(item: refreshedItem, ask: ask);
        return;
      }
    }
  }

  List<Duration> _rosterRefreshRetryDelays() {
    final zoneDelays = Zone.current['roster_refresh_retry_delays'];
    if (zoneDelays is List<Duration>) {
      return zoneDelays;
    }

    return <Duration>[
      Duration.zero,
      const Duration(milliseconds: 250),
      const Duration(seconds: 1),
      const Duration(seconds: 2),
      const Duration(seconds: 5),
      const Duration(seconds: 10),
    ];
  }

  Future<void> _updateRosterAskIfNeeded({
    required RosterItem item,
    required Ask? ask,
  }) async {
    if (ask == null || item.ask == ask) {
      return;
    }

    await _dbOp<XmppDatabase>(
      (db) => db.updateRosterAsk(jid: item.jid, ask: ask),
    );
  }

  Future<void> removeFromRoster({required String jid}) async {
    if (!protocolActionsReady) throw XmppRosterException();
    _rosterLog.info('Requesting to remove roster entry...');
    switch (await _connection.removeFromRoster(jid)) {
      case mox.RosterRemovalResult.okay:
        return;
      case mox.RosterRemovalResult.itemNotFound:
        await _dbOp<XmppDatabase>((db) => db.removeRosterItem(jid));
      case mox.RosterRemovalResult.error:
        throw XmppRosterException();
    }
  }

  final _rosterEdits = AsyncQueue();

  bool isRosterEditable(String accountJid) {
    final principal = validatedBareAddress(myJid);
    if (principal == null || validatedBareAddress(accountJid) != accountJid) {
      return false;
    }
    return _connectionForAccount(accountJid) != null &&
        (accountJid != principal || protocolActionsReady);
  }

  Future<RosterContactAddResult> addRosterContact({
    required String accountJid,
    required String jid,
    String? title,
    RosterContactAddAttempt? attempt,
  }) {
    final epoch = lifecycleEpoch;
    return _runRosterEdit(
      () => _addRosterContact(
        accountJid: accountJid,
        jid: jid,
        title: title,
        epoch: epoch,
        attempt: attempt,
      ),
    );
  }

  Future<RosterContactAddResult> _addRosterContact({
    required String accountJid,
    required String jid,
    required String? title,
    required int epoch,
    RosterContactAddAttempt? attempt,
  }) async {
    final peer = validatedAccountAddress(jid);
    if (peer == null || sameBareAddress(peer, accountJid)) {
      throw XmppRosterException();
    }
    final name = title?.trim() ?? '';
    final request = (epoch: epoch, account: accountJid, peer: peer);
    if (attempt?._acknowledged != request) attempt?._acknowledged = null;
    final connection = _rosterEditConnection(accountJid, epoch);
    if (await isRosterRoom(accountJid: accountJid, peerJid: peer)) {
      return RosterContactAddResult.room;
    }
    _requireCurrentRosterEdit(accountJid, epoch, connection);
    final roster = await connection.refreshServerRoster();
    _requireCurrentRosterEdit(accountJid, epoch, connection);
    var item = _rosterEntry(roster, peer);
    final retry = attempt?.membershipConfirmed == true;
    if (!retry) {
      if (item != null) return RosterContactAddResult.alreadyExists;
      await connection.writeRosterMembership(peerJid: peer, title: name);
      attempt?._acknowledged = request;
      _requireCurrentRosterEdit(accountJid, epoch, connection);
      final confirmed = await connection.refreshServerRoster();
      _requireCurrentRosterEdit(accountJid, epoch, connection);
      item = _rosterEntry(confirmed, peer);
    }
    if (item == null) {
      attempt?._acknowledged = null;
      throw XmppRosterException();
    }
    final savedName = item.name?.trim() ?? '';
    if ((name.isNotEmpty || retry) && savedName != name) {
      throw XmppRosterNameMismatchException(savedName);
    }
    await _requestRosterPresenceIfNeeded(connection, peer, item);
    _requireCurrentRosterEdit(accountJid, epoch, connection);
    attempt?._acknowledged = null;
    return RosterContactAddResult.added;
  }

  Future<bool> isRosterRoom({
    required String accountJid,
    required String peerJid,
  }) async =>
      isXmppMucServiceAddress(peerJid, accountJid: accountJid) ||
      await isKnownXmppRoom(accountJid: accountJid, peerJid: peerJid);

  Future<void> decideRosterInvitation(Invite invite, {required bool accept}) {
    final epoch = lifecycleEpoch;
    return _runRosterEdit(() async {
      final account = invite.accountJid;
      final peer = validatedBareAddress(invite.jid);
      if (peer == null || peer != invite.jid || peer == account) {
        throw XmppRosterException();
      }
      final connection = _rosterEditConnection(account, epoch);
      await connection.refreshServerRoster();
      _requireCurrentRosterEdit(account, epoch, connection);
      final pending = await _dbOpReturning<XmppDatabase, Invite?>(
        (db) => db.getInvite(accountJid: account, jid: peer),
      );
      _requireCurrentRosterEdit(account, epoch, connection);
      if (pending == null) return;

      final manager = connection.getRosterManager();
      if (manager is! XmppRosterManager) throw XmppRosterException();
      void requireCurrentDecision() {
        _requireCurrentRosterEdit(account, epoch, connection);
        if (manager._pendingDecisionPeer != peer ||
            !identical(manager, connection.getRosterManager())) {
          throw XmppRosterException();
        }
      }

      manager._pendingDecisionPeer = peer;
      try {
        await connection.sendRosterSubscription(
          peer,
          type: accept ? 'subscribed' : 'unsubscribed',
        );
        requireCurrentDecision();
        final confirmed = await connection.refreshServerRoster();
        requireCurrentDecision();
        if (accept) {
          final item = _rosterEntry(confirmed, peer);
          if (item == null ||
              !Subscription.fromString(item.subscription).grantsPresence) {
            throw XmppRosterException();
          }
          await _requestRosterPresenceIfNeeded(connection, peer, item);
        }
        await _dbOpReturning<XmppDatabase, void>((db) {
          requireCurrentDecision();
          return db.deleteInvite(accountJid: account, jid: peer);
        });
      } finally {
        manager._pendingDecisionPeer = null;
      }
    });
  }

  Future<T> _runRosterEdit<T>(Future<T> Function() action) =>
      _rosterEdits.run(() async {
        try {
          return await action();
        } on TimeoutException {
          throw XmppRosterException();
        } on SocketException {
          throw XmppRosterException();
        }
      });

  XmppConnection _rosterEditConnection(String account, int epoch) {
    if (epoch != lifecycleEpoch || !isRosterEditable(account)) {
      throw XmppRosterException();
    }
    final connection = _connectionForAccount(account);
    if (connection == null) throw XmppRosterException();
    return connection;
  }

  void _requireCurrentRosterEdit(
    String account,
    int epoch,
    XmppConnection connection,
  ) {
    if (!identical(_rosterEditConnection(account, epoch), connection)) {
      throw XmppRosterException();
    }
  }

  mox.XmppRosterItem? _rosterEntry(
    List<mox.XmppRosterItem> roster,
    String peer,
  ) => roster.where((item) => sameBareAddress(item.jid, peer)).firstOrNull;

  Future<void> _requestRosterPresenceIfNeeded(
    XmppConnection connection,
    String peer,
    mox.XmppRosterItem item,
  ) async {
    final subscription = Subscription.fromString(item.subscription);
    if (subscription.isTo || subscription.isBoth || item.ask == 'subscribe') {
      return;
    }
    await connection.sendRosterSubscription(peer, type: 'subscribe');
  }
}

enum RosterContactAddResult { added, alreadyExists, room }

final class RosterContactAddAttempt {
  ({int epoch, String account, String peer})? _acknowledged;

  bool get membershipConfirmed => _acknowledged != null;
}

final class XmppRosterNameMismatchException extends XmppRosterException {
  XmppRosterNameMismatchException(this.savedName);

  final String savedName;
}

final class _RosterIqDeadline implements mox.StanzaHandlerExtension {
  _RosterIqDeadline(this.limit);

  final Duration limit;
  final Stopwatch _elapsed = Stopwatch()..start();
  Duration get remaining => limit - _elapsed.elapsed;
}

class XmppRosterManager extends mox.RosterManager {
  XmppRosterManager(
    this._stateManager, {
    this.renameTimeout = const Duration(seconds: 15),
    this.isCurrent,
  }) : super(_stateManager);

  final Duration renameTimeout;
  String? _pendingDecisionPeer;
  final bool Function()? isCurrent;
  final _rosterReplies =
      <
        String,
        ({
          Completer<mox.Stanza?> reply,
          Future<void> Function(mox.Stanza)? receive,
        })
      >{};

  Future<mox.XMLNode?> _requestRosterIq(
    mox.Stanza stanza,
    _RosterIqDeadline deadline, {
    Future<void> Function(mox.Stanza)? receive,
  }) async {
    if (isCurrent?.call() == false) throw XmppAbortedException();
    final remaining = deadline.remaining;
    if (remaining <= Duration.zero) throw TimeoutException('Roster IQ');
    final id = uuid.v4();
    final reply = Completer<mox.Stanza?>();
    _rosterReplies[id] = (reply: reply, receive: receive);
    try {
      final sent = getAttributes().sendStanza(
        mox.StanzaDetails(
          stanza.copyWith(id: id),
          awaitable: false,
          shouldEncrypt: false,
          postSendExtensions: stanza.type == 'set'
              ? mox.TypedMap<mox.StanzaHandlerExtension>.fromList([
                  const StreamManagementData(true, null),
                ])
              : null,
          extensions: mox.TypedMap<mox.StanzaHandlerExtension>.fromList([
            deadline,
          ]),
        ),
      );
      final result = await Future.wait<mox.XMLNode?>([
        sent,
        reply.future,
      ], eagerError: true).timeout(remaining);
      if (deadline.remaining <= Duration.zero) {
        throw TimeoutException('Roster IQ');
      }
      return result.last;
    } finally {
      _rosterReplies.remove(id);
      if (!reply.isCompleted) reply.complete(null);
    }
  }

  @override
  List<mox.StanzaHandler> getOutgoingPreStanzaHandlers() => [
    ...super.getOutgoingPreStanzaHandlers(),
    mox.StanzaHandler(
      stanzaTag: 'iq',
      priority: -0x80000000,
      callback: (stanza, state) async {
        final deadline = state.extensions.get<_RosterIqDeadline>();
        if (deadline != null &&
            (deadline.remaining <= Duration.zero ||
                !_rosterReplies.containsKey(stanza.id))) {
          state.cancel = true;
        }
        return state;
      },
    ),
  ];

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.ConnectionStateChangedEvent &&
            event.state != mox.XmppConnectionState.connected ||
        event is mox.StreamNegotiationsDoneEvent) {
      _pendingDecisionPeer = null;
      for (final pending in _rosterReplies.values) {
        if (!pending.reply.isCompleted) pending.reply.complete(null);
      }
      _rosterReplies.clear();
    } else if (event is mox.SubscriptionRequestReceivedEvent &&
        sameBareAddress(event.from.toBare().toString(), _pendingDecisionPeer)) {
      _pendingDecisionPeer = null;
    } else if (event is mox.StanzaSendingCancelledEvent) {
      final reply = _rosterReplies.remove(event.data.stanza.id)?.reply;
      if (reply != null && !reply.isCompleted) reply.complete(null);
    }
    await super.onXmppEvent(event);
  }

  final mox.BaseRosterStateManager _stateManager;

  static mox.XmppRosterItem? _rosterItem(
    mox.XMLNode node, {
    required bool push,
  }) {
    if (node.tag != 'item' ||
        (node.attributes.containsKey('xmlns') &&
            node.attributes['xmlns'] != mox.rosterXmlns)) {
      return null;
    }
    final address = node.attributes['jid'];
    if (address is! String) return null;
    if (validatedRosterAddress(address) == null) return null;
    final subscription = node.attributes['subscription'] ?? 'none';
    if (subscription is! String ||
        !const {'none', 'to', 'from', 'both'}.contains(subscription) &&
            !(push && subscription == 'remove')) {
      return null;
    }
    return mox.XmppRosterItem(
      jid: address,
      subscription: subscription,
      ask: node.attributes['ask'] as String?,
      name: node.attributes['name'] as String?,
      groups: [for (final group in node.findTags('group')) group.innerText()],
    );
  }

  @override
  Future<bool> addToRoster(
    String jid,
    String title, {
    List<String>? groups,
  }) async {
    final response = await _writeMembership(jid, title, groups ?? const []);
    return response?.attributes['type'] == 'result';
  }

  @override
  Future<mox.RosterRemovalResult> removeFromRoster(String jid) async {
    final response = await _writeMembership(jid, null, const []);
    if (response?.attributes['type'] == 'result') {
      return mox.RosterRemovalResult.okay;
    }
    if (response?.firstTag('error')?.firstTag('item-not-found') != null) {
      return mox.RosterRemovalResult.itemNotFound;
    }
    return mox.RosterRemovalResult.error;
  }

  Future<mox.XMLNode?> _writeMembership(
    String jid,
    String? title,
    List<String> groups,
  ) async {
    try {
      return await _requestRosterIq(
        _rosterSet(jid, title, groups),
        _RosterIqDeadline(renameTimeout),
      );
    } on TimeoutException {
      return null;
    } on SocketException {
      return null;
    }
  }

  static mox.Stanza _rosterSet(
    String jid,
    String? title,
    List<String> groups,
  ) => mox.Stanza.iq(
    type: 'set',
    children: [
      mox.XMLNode.xmlns(
        tag: 'query',
        xmlns: mox.rosterXmlns,
        children: [
          mox.XMLNode(
            tag: 'item',
            attributes: {
              'jid': jid,
              if (title == null) 'subscription': 'remove' else 'name': title,
            },
            children: [
              for (final group in groups)
                mox.XMLNode(tag: 'group', text: group),
            ],
          ),
        ],
      ),
    ],
  );

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    mox.StanzaHandler(stanzaTag: 'iq', callback: _onRosterIq),
  ];

  Future<mox.StanzaHandlerData> _onRosterIq(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    if (stanza.type == 'result' || stanza.type == 'error') {
      final pending = _rosterReplies[stanza.id];
      if (pending == null) return state;
      final owner = getAttributes().getConnectionSettings().jid;
      if (stanza.from != null &&
              stanza.from != owner.toBare().toString() &&
              stanza.from != owner.domain ||
          stanza.to != null &&
              parseJid(stanza.to)?.toBare() != owner.toBare()) {
        return state;
      }
      try {
        if (isCurrent?.call() == false) throw XmppAbortedException();
        if (pending.receive case final receive?) await receive(stanza);
        if (!pending.reply.isCompleted) pending.reply.complete(stanza);
      } on XmppException catch (error, stackTrace) {
        if (!pending.reply.isCompleted) {
          pending.reply.completeError(error, stackTrace);
        }
      }
      return state..done = true;
    }
    if (stanza.type != 'set') return state;
    final query = stanza.firstTag('query', xmlns: mox.rosterXmlns);
    if (query == null) return state;
    if (isCurrent?.call() == false) return state..done = true;
    final attrs = getAttributes();
    final from = stanza.attributes['from'] as String?;
    final selfJid = attrs.getConnectionSettings().jid.toBare();

    logger.fine('Received roster push');

    if (from != null && mox.JID.fromString(from) != selfJid) {
      logger.warning(
        'Roster push invalid! Unexpected from attribute: ${stanza.toXml()}',
      );
      return state..done = true;
    }

    logger.fine('Roster push: ${query.toXml()}');
    final item = query.children.length == 1
        ? _rosterItem(query.children.single, push: true)
        : null;
    if (item == null) return state..done = true;
    await _stateManager.handleRosterPush(
      mox.RosterPushResult(item, query.attributes['ver'] as String?),
    );
    await reply(state, 'result', []);

    return state..done = true;
  }
}

List<mox.XmppRosterItem> _rosterChanges(
  List<String> removed,
  List<mox.XmppRosterItem> modified,
  List<mox.XmppRosterItem> added,
) => [
  for (final jid in removed)
    mox.XmppRosterItem(jid: jid, subscription: 'remove'),
  ...modified,
  ...added,
];

class LinkedXmppRosterStateManager extends mox.BaseRosterStateManager {
  LinkedXmppRosterStateManager({
    required this.accountJid,
    required this.database,
    required this.isCurrent,
  });

  final String accountJid;
  final XmppDatabase database;
  final bool Function() isCurrent;
  final _writes = AsyncQueue();
  int _streamEpoch = 0;
  int? _snapshotEpoch;
  bool get hasSnapshot => _snapshotEpoch == _streamEpoch;

  void resetSnapshot() => _streamEpoch++;

  @override
  Future<String?> getRosterVersion() async => null;

  @override
  Future<mox.RosterCacheLoadResult> loadRosterCache() async =>
      mox.RosterCacheLoadResult(null, [
        for (final item in await database.getLinkedXmppRoster(accountJid))
          mox.XmppRosterItem(
            jid: item.peerJid,
            name: item.title,
            subscription: item.subscription,
          ),
      ]);

  @override
  Future<void> handleRosterFetch(mox.RosterRequestResult result) =>
      _apply(result.items, full: true);

  @override
  Future<void> handleRosterPush(mox.RosterPushResult event) =>
      _apply([event.item], full: false);

  @override
  Future<void> commitRoster(
    String? version,
    List<String> removed,
    List<mox.XmppRosterItem> modified,
    List<mox.XmppRosterItem> added,
  ) => _apply(_rosterChanges(removed, modified, added), full: false);

  Future<void> _apply(List<mox.XmppRosterItem> items, {required bool full}) {
    final epoch = _streamEpoch;
    return _writes.run(() async {
      if (!isCurrent() || epoch != _streamEpoch) return;
      await database.applyLinkedXmppRoster(accountJid, items, full: full);
      if (full) _snapshotEpoch = epoch;
    });
  }
}

class XmppRosterStateManager extends mox.BaseRosterStateManager {
  XmppRosterStateManager({required this.owner}) : super();

  final _log = Logger('XmppRosterStateManager');

  final XmppBase owner;

  static const keyPrefix = 'roster_state';
  static final versionStateKey = XmppStateStore.registerKey(
    '${keyPrefix}_v77_last_version',
  );

  final _writes = AsyncQueue();
  void Function(mox.XmppEvent)? _sendEvent;

  @override
  void register(void Function(mox.XmppEvent) sendEvent) {
    super.register(sendEvent);
    _sendEvent = sendEvent;
  }

  @override
  Future<void> handleRosterFetch(mox.RosterRequestResult result) =>
      _apply(result.items, result.ver, full: true);

  @override
  Future<void> handleRosterPush(mox.RosterPushResult event) =>
      _apply([event.item], event.ver, full: false);

  @override
  Future<void> commitRoster(
    String? version,
    List<String> removed,
    List<mox.XmppRosterItem> modified,
    List<mox.XmppRosterItem> added,
  ) => _apply(_rosterChanges(removed, modified, added), version, full: false);

  Future<void> _apply(
    List<mox.XmppRosterItem> items,
    String? version, {
    required bool full,
  }) {
    final epoch = owner.lifecycleEpoch;
    return _writes.run(() async {
      if (epoch != owner.lifecycleEpoch) throw XmppAbortedException();
      if (validatedBareAddress(owner.myJid) == null) {
        throw XmppAbortedException();
      }
      final event = await owner
          ._dbOpReturning<XmppDatabase, mox.RosterUpdatedEvent>(
            (db) => db.applyServerRoster(items, full: full),
          );
      if (epoch != owner.lifecycleEpoch) throw XmppAbortedException();
      await owner._dbOpReturning<XmppStateStore, void>((ss) async {
        if (full || version != null && ss.read(key: versionStateKey) != null) {
          await ss.write(key: versionStateKey, value: version ?? '');
        }
      });
      _sendEvent?.call(event);
    });
  }

  @override
  Future<String?> getRosterVersion() =>
      owner._dbOpReturning<XmppStateStore, String?>(
        (ss) => ss.read(key: versionStateKey) as String?,
      );

  @override
  Future<mox.RosterCacheLoadResult> loadRosterCache() async {
    final version = await getRosterVersion();
    _log.info('Loaded roster version: $version.');

    final rosterItems = await owner
        ._dbOpReturning<XmppDatabase, List<mox.XmppRosterItem>>(
          (db) async => (await db.getRoster())
              .map(
                (item) => mox.XmppRosterItem(
                  jid: item.jid,
                  name: item.title.isEmpty ? null : item.title,
                  subscription: item.subscription.name,
                  ask: item.ask?.name,
                  groups: item.groups,
                ),
              )
              .toList(),
        );
    return mox.RosterCacheLoadResult(version, rosterItems);
  }
}
