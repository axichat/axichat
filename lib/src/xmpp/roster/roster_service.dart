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
      (db) => db.getRoster(),
    );
  }

  Stream<List<RosterItem>> rosterStream({
    int start = 0,
    int end = basePageItemLimit,
  }) => createPaginatedStream<RosterItem, XmppDatabase>(
    watchFunction: (db) async => db.watchRoster(start: start, end: end),
    getFunction: (db) => db.getRoster(),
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
      final requester = event.from.toBare().toString();
      _rosterLog.info('Subscription request received');
      await _dbOp<XmppDatabase>((db) async {
        final item = await db.getRosterItem(requester);
        if (item != null) {
          _rosterLog.info('Accepting subscription request...');
          try {
            await _acceptSubscriptionRequest(item);
          } on XmppRosterException catch (error, stackTrace) {
            _rosterLog.severe(
              'Failed to auto-accept subscription request',
              error,
              stackTrace,
            );
          }
          return;
        }
        await db.saveInvite(
          Invite(
            jid: requester,
            title: addressDisplayLabel(requester) ?? event.from.local,
          ),
        );
      });
    });
  }

  late final _rosterState = XmppRosterStateManager(owner: this);

  @override
  List<mox.XmppManagerBase> get featureManagers => <mox.XmppManagerBase>[
    ...super.featureManagers,
    XmppRosterManager(_rosterState),
  ];

  Future<void> requestRoster() async {
    final epoch = lifecycleEpoch;
    final connection = _connection;
    final result = await connection.requestRoster();
    if (epoch != lifecycleEpoch || !identical(connection, _connection)) return;
    if (result != null && result.isType<mox.RosterRequestResult>()) {
      await _rosterState.handleRosterFetch(
        result.get<mox.RosterRequestResult>(),
      );
    }
  }

  Future<void> addToRoster({required String jid, String? title}) async {
    if (!protocolActionsReady) throw XmppRosterException();
    final normalized = bareAddress(jid) ?? jid.trim();
    if (normalized.isEmpty) {
      throw XmppRosterException();
    }
    final trimmedTitle = title?.trim();
    _rosterLog.info('Requesting to add roster entry...');
    if (!await _connection.addToRoster(normalized, title: trimmedTitle)) {
      throw XmppRosterException();
    }

    _rosterLog.info('Requesting roster subscription...');
    Ask? ask;
    final preApproved = await _connection.preApproveSubscription(normalized);
    if (!preApproved) {
      final requested = await _connection.requestSubscription(normalized);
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

  Future<bool> addXmppChatPeerToRoster({required String chatId}) async {
    final chat = await _principalXmppChatForAction(chatId);
    if (chat == null) return false;
    if (chat.type != ChatType.chat) {
      throw StateError('Chat ${chat.chatId} is not a direct conversation.');
    }
    final title = chat.contactDisplayName?.trim().isNotEmpty == true
        ? chat.contactDisplayName!.trim()
        : chat.title.trim();
    await addToRoster(jid: chat.peerJid!, title: title.isEmpty ? null : title);
    return true;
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

  Future<void> _acceptSubscriptionRequest(RosterItem item) async {
    try {
      final accepted = await _connection.acceptSubscriptionRequest(item.jid);
      if (!accepted) {
        throw XmppRosterException();
      }

      await _dbOp<XmppDatabase>((db) async {
        final subscription = switch (item.subscription) {
          Subscription.both => Subscription.both,
          Subscription.to => Subscription.both,
          Subscription.from => Subscription.from,
          Subscription.none => Subscription.from,
        };

        await db.updateRosterSubscription(
          jid: item.jid,
          subscription: subscription,
        );
        await db.updateRosterAsk(jid: item.jid, ask: null);
        await db.deleteInvite(item.jid);
      });

      final requested = await _connection.requestSubscription(item.jid);
      if (!requested) {
        _rosterLog.warning(
          'Subscription request failed; roster remains ${item.subscription.name}.',
        );
        return;
      }

      await _dbOp<XmppDatabase>(
        (db) => db.updateRosterAsk(jid: item.jid, ask: Ask.subscribe),
      );
    } catch (error, stackTrace) {
      _rosterLog.severe(
        'Failed to accept subscription request.',
        error,
        stackTrace,
      );
      throw XmppRosterException();
    }
  }

  Future<void> rejectSubscriptionRequest(String jid) async {
    _rosterLog.info('Requesting to reject subscription...');
    try {
      final rejected = await _connection.rejectSubscriptionRequest(jid);

      if (rejected) {
        await _dbOp<XmppDatabase>((db) => db.deleteInvite(jid));
        return;
      }

      throw XmppRosterException();
    } catch (error, stackTrace) {
      _rosterLog.severe('Failed to reject subscription.', error, stackTrace);
      throw XmppRosterException();
    }
  }
}

final class _RosterRenameDeadline implements mox.StanzaHandlerExtension {
  _RosterRenameDeadline(this.limit);

  final Duration limit;
  final Stopwatch _elapsed = Stopwatch()..start();
  Duration get remaining => limit - _elapsed.elapsed;
}

class XmppRosterManager extends mox.RosterManager {
  XmppRosterManager(
    this._stateManager, {
    this.renameTimeout = const Duration(seconds: 15),
  }) : super(_stateManager);

  final Duration renameTimeout;
  final _renameReplies = <String, Completer<mox.Stanza?>>{};

  Future<mox.XMLNode?> _requestRenameIq(
    mox.Stanza stanza,
    _RosterRenameDeadline deadline,
  ) async {
    final remaining = deadline.remaining;
    if (remaining <= Duration.zero) throw TimeoutException('Roster rename');
    final id = uuid.v4();
    final reply = Completer<mox.Stanza?>();
    _renameReplies[id] = reply;
    try {
      final sent = getAttributes().sendStanza(
        mox.StanzaDetails(
          stanza.copyWith(id: id),
          awaitable: false,
          shouldEncrypt: false,
          postSendExtensions:
              _stateManager is LinkedXmppRosterStateManager &&
                  stanza.type == 'set'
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
        throw TimeoutException('Roster rename');
      }
      return result.last;
    } finally {
      _renameReplies.remove(id);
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
        final deadline = state.extensions.get<_RosterRenameDeadline>();
        if (deadline != null &&
            (deadline.remaining <= Duration.zero ||
                !_renameReplies.containsKey(stanza.id))) {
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
      for (final reply in _renameReplies.values) {
        if (!reply.isCompleted) reply.complete(null);
      }
      _renameReplies.clear();
    } else if (event is mox.StanzaSendingCancelledEvent) {
      _renameReplies.remove(event.data.stanza.id)?.complete(null);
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
    final jid = parseJid(address);
    if (jid == null || jid.domain.isEmpty || jid.resource.isNotEmpty) {
      return null;
    }
    final subscription = node.attributes['subscription'] ?? 'none';
    if (subscription is! String ||
        !{'none', 'to', 'from', 'both'}.contains(subscription) &&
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
    final response = await getAttributes().sendStanza(
      mox.StanzaDetails(_rosterSet(jid, title, groups ?? const [])),
    );
    return response?.attributes['type'] == 'result';
  }

  static mox.Stanza _rosterSet(String jid, String title, List<String> groups) =>
      mox.Stanza.iq(
        type: 'set',
        children: [
          mox.XMLNode.xmlns(
            tag: 'query',
            xmlns: mox.rosterXmlns,
            children: [
              mox.XMLNode(
                tag: 'item',
                attributes: {'jid': jid, 'name': title},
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
      final reply = _renameReplies[stanza.id];
      if (reply == null) return state;
      final owner = getAttributes().getConnectionSettings().jid;
      if (stanza.from != null &&
              stanza.from != owner.toBare().toString() &&
              stanza.from != owner.domain ||
          stanza.to != null &&
              parseJid(stanza.to)?.toBare() != owner.toBare()) {
        return state;
      }
      _renameReplies.remove(stanza.id);
      reply.complete(stanza);
      return state..done = true;
    }
    if (stanza.type != 'set') return state;
    final query = stanza.firstTag('query', xmlns: mox.rosterXmlns);
    if (query == null) return state;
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
  ) => _apply([
    for (final jid in removed)
      mox.XmppRosterItem(jid: jid, subscription: 'remove'),
    ...modified,
    ...added,
  ], full: false);

  Future<void> _apply(List<mox.XmppRosterItem> items, {required bool full}) =>
      _writes.run(() async {
        if (isCurrent()) {
          await database.applyLinkedXmppRoster(accountJid, items, full: full);
        }
      });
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
  ) => _apply(
    [
      for (final jid in removed)
        mox.XmppRosterItem(jid: jid, subscription: 'remove'),
      ...modified,
      ...added,
    ],
    version,
    full: false,
  );

  Future<void> _apply(
    List<mox.XmppRosterItem> items,
    String? version, {
    required bool full,
  }) {
    final epoch = owner.lifecycleEpoch;
    return _writes.run(() async {
      if (epoch != owner.lifecycleEpoch) throw XmppAbortedException();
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
