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
  static const Duration _rosterRenameWait = Duration(seconds: 15);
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

  @override
  List<mox.XmppManagerBase> get featureManagers => <mox.XmppManagerBase>[
    ...super.featureManagers,
    XmppRosterManager(XmppRosterStateManager(owner: this)),
  ];

  Future<void> requestRoster() async {
    final result = await _connection.requestRoster();
    if (result == null || !result.isType<mox.RosterRequestResult>()) {
      return;
    }

    final rosterResult = result.get<mox.RosterRequestResult>();
    final items = rosterResult.items.map(RosterItem.fromMox).toList();

    await _dbOp<XmppDatabase>(
      (db) => db.saveRosterItemsOnly(items),
      awaitDatabase: true,
    );

    final version = rosterResult.ver;
    if (version != null && version.isNotEmpty) {
      await _dbOp<XmppStateStore>(
        (ss) => ss.write(
          key: XmppRosterStateManager.versionStateKey,
          value: version,
        ),
        awaitDatabase: true,
      );
    }
  }

  Future<void> addToRoster({required String jid, String? title}) async {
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

  bool _hasPendingRosterRename(String jid) {
    final normalized = validatedBareAddress(jid);
    if (normalized == null) return false;
    return _pendingRosterRenames.containsKey((
      connection: _connection,
      jid: normalized,
    ));
  }

  Future<void> renameRosterContact({
    required String jid,
    required String title,
  }) async {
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
      await existing.operation.timeout(_rosterRenameWait);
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
        await _dbOpReturning<XmppDatabase, void>((db) async {
          final item = await db.getRosterItem(normalized);
          if (epoch != lifecycleEpoch ||
              !identical(_connection, connection) ||
              myJid != accountJid) {
            throw XmppAbortedException();
          }
          if (item != null) {
            await db.updateRosterItem(
              item.copyWith(
                title: trimmedTitle.isEmpty
                    ? RosterItem.fromJid(normalized).title
                    : trimmedTitle,
              ),
            );
          }
        });
      } finally {
        if (identical(_pendingRosterRenames[key]?.operation, operation)) {
          _pendingRosterRenames.remove(key);
        }
      }
    });
    _pendingRosterRenames[key] = (title: trimmedTitle, operation: operation);
    await operation.timeout(_rosterRenameWait);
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

class XmppRosterManager extends mox.RosterManager {
  XmppRosterManager(this._stateManager) : super(_stateManager);

  final mox.BaseRosterStateManager _stateManager;

  @override
  Future<bool> addToRoster(
    String jid,
    String title, {
    List<String>? groups,
  }) async {
    final response = await getAttributes().sendStanza(
      mox.StanzaDetails(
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
                    for (final group in groups ?? const <String>[])
                      mox.XMLNode(tag: 'group', text: group),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return response?.attributes['type'] == 'result';
  }

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() => [
    createIncomingStanzaHandler(
      'iq',
      xmlns: mox.rosterXmlns,
      tagName: 'query',
      callback: _onRosterPush,
    ),
  ];

  Future<mox.StanzaHandlerData> _onRosterPush(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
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

    final query = stanza.firstTag('query', xmlns: mox.rosterXmlns)!;
    logger.fine('Roster push: ${query.toXml()}');
    final item = query.firstTag('item');

    if (item == null) {
      logger.warning('Received empty roster push');
      return state..done = true;
    }

    unawaited(
      _stateManager.handleRosterPush(
        mox.RosterPushResult(
          mox.XmppRosterItem(
            jid: item.attributes['jid']! as String,
            subscription: item.attributes['subscription']! as String,
            ask: item.attributes['ask'] as String?,
            name: item.attributes['name'] as String?,
          ),
          query.attributes['ver'] as String?,
        ),
      ),
    );

    await reply(state, 'result', []);

    return state..done = true;
  }
}

class XmppRosterStateManager extends mox.BaseRosterStateManager {
  XmppRosterStateManager({required this.owner}) : super();

  final _log = Logger('XmppRosterStateManager');

  final XmppBase owner;

  static const keyPrefix = 'roster_state';
  static final versionStateKey = XmppStateStore.registerKey(
    '${keyPrefix}_last_version',
  );

  @override
  Future<void> commitRoster(
    String? version,
    List<String> removed,
    List<mox.XmppRosterItem> modified,
    List<mox.XmppRosterItem> added,
  ) async {
    await owner._dbOp<XmppDatabase>((db) async {
      for (final jid in removed) {
        await db.removeRosterItem(jid);
      }

      for (final item in added) {
        await db.saveRosterItemOnly(RosterItem.fromMox(item));
      }

      for (final item in modified) {
        await db.updateRosterItem(RosterItem.fromMox(item));
      }
    }, awaitDatabase: true);

    if (version != null) {
      _log.info('Saving roster version: $version...');
      await owner._dbOp<XmppStateStore>(
        (ss) => ss.write(key: versionStateKey, value: version),
        awaitDatabase: true,
      );
    }
  }

  @override
  Future<mox.RosterCacheLoadResult> loadRosterCache() async {
    String? version;
    version = await owner._dbOpReturning<XmppStateStore, String?>(
      (ss) => ss.read(key: versionStateKey) as String?,
    );
    _log.info('Loaded roster version: $version.');

    final rosterItems = await owner
        ._dbOpReturning<XmppDatabase, List<mox.XmppRosterItem>>(
          (db) async => (await db.getRoster())
              .map(
                (item) => mox.XmppRosterItem(
                  jid: item.jid,
                  name: item.title,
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
