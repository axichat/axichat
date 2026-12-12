// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class _ConnectionDomainProvider {
  String? _domain;

  String? provide() => _domain;

  void updateFromJid(mox.JID jid) {
    final domain = jid.domain.trim();
    _domain = domain.isEmpty ? null : domain;
  }
}

final class _OrderedOmemoSend implements mox.StanzaHandlerExtension {
  const _OrderedOmemoSend({this.onSubmitted});

  final Future<void> Function()? onSubmitted;
}

class XmppConnection extends mox.XmppConnection {
  XmppConnection({
    XmppReconnectionPolicy? reconnectionPolicy,
    XmppConnectivityManager? connectivityManager,
    XmppClientNegotiator? negotiationsHandler,
    XmppSocketWrapper? socketWrapper,
  }) : this._internal(
         reconnectionPolicy:
             reconnectionPolicy ?? XmppReconnectionPolicy.exponential(),
         connectivityManager: connectivityManager,
         negotiationsHandler: negotiationsHandler ?? XmppClientNegotiator(),
         socketWrapper: socketWrapper ?? XmppSocketWrapper(),
         domainProvider: _ConnectionDomainProvider(),
       );

  XmppConnection._internal({
    required XmppReconnectionPolicy reconnectionPolicy,
    required XmppConnectivityManager? connectivityManager,
    required XmppClientNegotiator negotiationsHandler,
    required this.socketWrapper,
    required _ConnectionDomainProvider domainProvider,
  }) : _domainProvider = domainProvider,
       _reconnectionPolicy = reconnectionPolicy,
       super(
         reconnectionPolicy: reconnectionPolicy,
         connectivityManager:
             connectivityManager ??
             XmppConnectivityManager.forXmppConnection(
               domainProvider: domainProvider.provide,
               shouldContinue: reconnectionPolicy.getShouldReconnect,
             ),
         negotiationsHandler: negotiationsHandler,
         socket: socketWrapper,
       ) {
    negotiationsHandler.onEndpointAccepted =
        socketWrapper.acceptConnectedEndpoint;
  }

  final _ConnectionDomainProvider _domainProvider;
  final XmppSocketWrapper socketWrapper;
  final XmppReconnectionPolicy _reconnectionPolicy;

  @override
  XmppReconnectionPolicy get reconnectionPolicy => _reconnectionPolicy;

  bool get hasConnectionSettings => _hasConnectionSettings;
  bool _hasConnectionSettings = false;

  @override
  XmppConnectionSettings get connectionSettings =>
      super.connectionSettings as XmppConnectionSettings;

  @override
  set connectionSettings(covariant XmppConnectionSettings connectionSettings) {
    _hasConnectionSettings = true;
    _domainProvider.updateFromJid(connectionSettings.jid);
    socketWrapper.setExplicitEndpointSecurity(
      connectionSettings.endpointSecurity,
    );
    super.connectionSettings = connectionSettings;
  }

  void _replacePassword(String password) {
    final settings = connectionSettings;
    connectionSettings = XmppConnectionSettings._(
      jid: settings.jid,
      password: password,
      passwordPreHashed: false,
      host: settings.host,
      port: settings.port,
      endpointSecurity: settings.endpointSecurity,
    );
    getNegotiator<SaslScramNegotiator>()?._saltedPassword = null;
  }

  @override
  void sendRawXML(mox.XMLNode node) {
    super.sendRawXML(_sanitizeXmlNodeForMoxWire(node));
  }

  @override
  Future<void> handleError(mox.XmppError error) async {
    try {
      if (!isAuthenticated && error.isRecoverable()) {
        socketWrapper.rejectConnectedEndpointBeforeAuthentication();
      } else {
        socketWrapper.acceptConnectedEndpoint();
      }
      await super.handleError(error);
    } finally {
      XmppReconnectionPolicy.completeCurrentReconnectDispatch();
    }
  }

  @override
  Future<mox.XMLNode?> sendStanza(mox.StanzaDetails details) async {
    final extensions = details.extensions;
    final encryption = extensions?.get<LegacyOmemoEncryptionData>();
    final ordered = extensions?.get<_OrderedOmemoSend>() != null;
    if (encryption == null) {
      if (ordered) throw XmppMessageException();
      final body = extensions?.get<mox.MessageBodyData>();
      final stanza = details.stanza;
      if (body != null &&
          body.body?.isNotEmpty == true &&
          stanza.tag == _messageTag &&
          stanza.firstTag('body') == null &&
          (stanza.firstTag('file-sharing', xmlns: mox.sfsXmlns) != null ||
              stanza.firstTag('x', xmlns: mox.oobDataXmlns) != null)) {
        stanza.children = [...stanza.children, body.toXML()];
      }
      return super.sendStanza(details);
    }

    if (getManager<LegacyOmemoManager>()?.isInitialized != true) {
      throw XmppMessageException();
    }
    final waitForTransmission = ordered || encryption.protectAction;
    final transmission = LegacyOmemoTransmissionData();
    extensions!.set(transmission);
    final postSendExtensions =
        details.postSendExtensions ??
        mox.TypedMap<mox.StanzaHandlerExtension>();
    postSendExtensions.set(transmission);
    if (waitForTransmission &&
        await getConnectionState() != ConnectionState.connected) {
      throw XmppDisconnectedException();
    }
    final result = await super.sendStanza(
      mox.StanzaDetails(
        details.stanza,
        extensions: extensions,
        addId: details.addId,
        awaitable: details.awaitable,
        shouldEncrypt: details.shouldEncrypt,
        encrypted: details.encrypted,
        forceEncryption: details.forceEncryption,
        bypassQueue: waitForTransmission || details.bypassQueue,
        postSendExtensions: postSendExtensions,
      ),
    );
    if (waitForTransmission) {
      final transmitted = transmission.transmittedStanza;
      final protected =
          transmitted?.firstTag(
            'encrypted',
            xmlns: LegacyOmemoCodec.namespace,
          ) !=
          null;
      if (!protected ||
          await getConnectionState() != ConnectionState.connected) {
        throw XmppMessageException();
      }
    }
    return result;
  }

  Future<void> setShouldReconnect(bool value) =>
      reconnectionPolicy.setShouldReconnect(value);

  Future<void> cancelPendingLogin() async {
    if (await getConnectionState() == ConnectionState.connecting) {
      await handleError(_CancelledLoginError());
    } else {
      await disconnect();
    }
  }

  @override
  Future<moxlib.Result<bool, mox.XmppError>> connect({
    bool? shouldReconnect,
    bool waitForConnection = false,
    bool waitUntilLogin = false,
    bool enableReconnectOnSuccess = true,
  }) async {
    while (true) {
      final result = await super.connect(
        shouldReconnect: shouldReconnect,
        waitForConnection: waitForConnection,
        waitUntilLogin: waitUntilLogin,
        enableReconnectOnSuccess: enableReconnectOnSuccess,
      );
      if (!waitUntilLogin || !socketWrapper.hasRetryEndpointCandidates) {
        return result;
      }
    }
  }

  Future<void> disableReconnectAndQuiesce() async {
    await reconnectionPolicy.quiesce();
    await socketWrapper.quiesceConnect();
    await reconnectionPolicy.drainReconnectAction();
    await socketWrapper.quiesceConnect();
  }

  Future<bool> isReconnecting() => _reconnectionPolicy.getIsReconnecting();

  T? getManager<T extends mox.XmppManagerBase>() {
    final pubSubHubManager = getManagerById<PubSubHubManager>(
      PubSubHubManager.managerId,
    );
    switch (T) {
      case == mox.MessageManager:
        return getManagerById(mox.messageManager);
      case == mox.OmemoManager:
        return getManagerById(mox.omemoManager);
      case == LegacyOmemoManager:
        return getManagerById(LegacyOmemoManager.managerId);
      case == mox.DiscoManager:
        return getManagerById(mox.discoManager);
      case == mox.PubSubManager:
        return getManagerById(mox.pubsubManager);
      case == PubSubManager:
        return getManagerById(mox.pubsubManager);
      case == XmppPresenceManager:
        return getManagerById(mox.presenceManager);
      case == XmppStreamManagementManager:
        return getManagerById(mox.smManager);
      case == mox.StreamManagementManager:
        return getManagerById(mox.smManager);
      case == XmppKeepAliveManager:
        return getManagerById(XmppKeepAliveManager.managerId);
      case == mox.ChatStateManager:
        return getManagerById(mox.chatStateManager);
      case == mox.CarbonsManager:
        return getManagerById(mox.carbonsManager);
      case == mox.MAMManager:
        return getManagerById(mox.mamManager);
      case == MUCManager:
        return getManagerById(mox.mucManager);
      case == mox.BlockingManager:
        return getManagerById(mox.blockingManager);
      case == mox.CSIManager:
        return getManagerById(mox.csiManager);
      case == XmppHttpFileUploadManager:
        return getManagerById(mox.httpFileUploadManager);
      case == mox.FileUploadNotificationManager:
        return getManagerById(mox.fileUploadNotificationManager);
      case == mox.UserAvatarManager:
        return getManagerById(mox.userAvatarManager);
      case == mox.VCardManager:
        return getManagerById(mox.vcardManager);
      case == PubSubHubManager:
        return pubSubHubManager as T?;
      case == BookmarksManager:
        return pubSubHubManager?.getDelegate<BookmarksManager>() as T?;
      case == ConversationIndexManager:
        return pubSubHubManager?.getDelegate<ConversationIndexManager>() as T?;
      case == ConversationAnnotationsManager:
        return pubSubHubManager?.getDelegate<ConversationAnnotationsManager>()
            as T?;
      case == DraftsPubSubManager:
        return pubSubHubManager?.getDelegate<DraftsPubSubManager>() as T?;
      case == MessageCollectionsPubSubManager:
        return pubSubHubManager?.getDelegate<MessageCollectionsPubSubManager>()
            as T?;
      case == ContactsPubSubManager:
        return pubSubHubManager?.getDelegate<ContactsPubSubManager>() as T?;
      case == AddressBlockPubSubManager:
        return pubSubHubManager?.getDelegate<AddressBlockPubSubManager>() as T?;
      default:
        return pubSubHubManager?.getDelegate<T>();
    }
  }

  T? getNegotiator<T extends mox.XmppFeatureNegotiatorBase>() {
    switch (T) {
      case == mox.StreamManagementNegotiator:
        return getNegotiatorById(mox.streamManagementNegotiator);
      case == mox.FASTSaslNegotiator:
        return getNegotiatorById(mox.saslFASTNegotiator);
      case == mox.Sasl2Negotiator:
        return getNegotiatorById(mox.sasl2Negotiator);
      case == SaslScramNegotiator:
        return getNegotiatorById(mox.saslScramSha512Negotiator);
      default:
        return null;
    }
  }

  String? get saltedPassword =>
      getNegotiator<SaslScramNegotiator>()?.saltedPassword;

  Future<void>? loadStreamState() =>
      getManager<XmppStreamManagementManager>()?.loadState();

  Future<moxlib.Result<mox.StanzaError, mox.DiscoInfo>>? discoInfoQuery(
    String jid,
  ) => getManager<mox.DiscoManager>()?.discoInfoQuery(mox.JID.fromString(jid));

  bool? get carbonsEnabled => getManager<mox.CarbonsManager>()?.isEnabled;

  Future<bool> enableCarbons() async =>
      await (getManager<mox.CarbonsManager>()?.enableCarbons()) ?? false;

  Future<bool> sendMessage(mox.MessageEvent packet) async {
    if (getManager<mox.MessageManager>() case final mm?) {
      await mm.sendMessage(
        packet.to,
        packet.extensions,
        type: packet.type ?? 'chat',
      );
      return true;
    }

    return false;
  }

  Future<bool> sendChatMarker({
    required String to,
    required String stanzaID,
    required mox.ChatMarker marker,
    String messageType = 'chat',
    bool store = false,
  }) async {
    if (getManager<mox.MessageManager>() case final mm?) {
      await mm.sendMessage(
        mox.JID.fromString(to),
        mox.TypedMap<mox.StanzaHandlerExtension>.fromList([
          mox.ChatMarkerData(marker, stanzaID),
          if (store)
            const mox.MessageProcessingHintData([
              mox.MessageProcessingHint.store,
            ]),
        ]),
        type: messageType,
      );
      return true;
    }

    return false;
  }

  Future<void> sendPresence({
    Presence? presence,
    String? status,
    String? to,
    bool trackDirected = false,
  }) async {
    if (getManager<XmppPresenceManager>() case final pm?) {
      await pm.sendPresence(
        show: presence?.name,
        status: status,
        to: to != null ? mox.JID.fromString(to) : null,
        trackDirected: trackDirected,
      );
      return;
    }

    throw XmppPresenceException();
  }

  Future<void> sendChatState({
    required String jid,
    required mox.ChatState state,
    String messageType = 'chat',
  }) async {
    if (getManager<mox.ChatStateManager>() case final cm?) {
      return await cm.sendChatState(state, jid, messageType: messageType);
    }
  }

  Future<moxlib.Result<mox.RosterRequestResult, mox.RosterError>?>
  requestRoster({Future<void> Function(mox.RosterRequestResult)? apply}) async {
    final manager = getRosterManager();
    if (manager is! XmppRosterManager) return null;
    final version = manager.rosterVersioningAvailable()
        ? await manager._stateManager.getRosterVersion()
        : null;
    return _requestOrderedRoster(
      manager,
      version,
      apply: apply ?? manager._stateManager.handleRosterFetch,
    );
  }

  Future<List<mox.XmppRosterItem>> refreshLinkedRoster() =>
      refreshServerRoster();

  Future<List<mox.XmppRosterItem>> refreshServerRoster() async {
    final manager = getRosterManager();
    if (manager is! XmppRosterManager ||
        await getConnectionState() != ConnectionState.connected) {
      throw XmppRosterException();
    }
    final result = await _requestOrderedRoster(
      manager,
      null,
      apply: manager._stateManager.handleRosterFetch,
    );
    if (result == null || !result.isType<mox.RosterRequestResult>()) {
      throw XmppRosterException();
    }
    return result.get<mox.RosterRequestResult>().items;
  }

  Future<moxlib.Result<mox.RosterRequestResult, mox.RosterError>?>
  _requestOrderedRoster(
    XmppRosterManager manager,
    String? version, {
    required Future<void> Function(mox.RosterRequestResult) apply,
  }) {
    final deadline = _RosterIqDeadline(manager.renameTimeout);
    return _fetchRoster(
      version,
      request: (iq) => manager._requestRosterIq(
        iq,
        deadline,
        receive: (response) async {
          final result = _parseRosterResponse(response, version);
          if (result != null && result.isType<mox.RosterRequestResult>()) {
            await apply(result.get<mox.RosterRequestResult>());
          }
        },
      ),
    );
  }

  Future<void> writeLinkedRosterMembership({
    required String peerJid,
    required String? title,
  }) {
    final manager = getRosterManager();
    if (manager is! XmppRosterManager ||
        manager._stateManager is! LinkedXmppRosterStateManager) {
      throw XmppRosterException();
    }
    return writeRosterMembership(peerJid: peerJid, title: title);
  }

  Future<void> writeRosterMembership({
    required String peerJid,
    required String? title,
  }) async {
    final manager = getRosterManager();
    if (manager is! XmppRosterManager ||
        await getConnectionState() != ConnectionState.connected) {
      throw XmppRosterException();
    }
    final iq = title == null
        ? mox.Stanza.iq(
            type: 'set',
            children: [
              mox.XMLNode.xmlns(
                tag: 'query',
                xmlns: mox.rosterXmlns,
                children: [
                  mox.XMLNode(
                    tag: 'item',
                    attributes: {'jid': peerJid, 'subscription': 'remove'},
                  ),
                ],
              ),
            ],
          )
        : XmppRosterManager._rosterSet(peerJid, title, const []);
    final response = await manager._requestRosterIq(
      iq,
      _RosterIqDeadline(manager.renameTimeout),
    );
    if (response?.attributes['type'] != 'result') throw XmppRosterException();
  }

  Future<void> sendRosterSubscription(
    String peerJid, {
    required String type,
  }) async {
    if (await getConnectionState() != ConnectionState.connected) {
      throw XmppRosterException();
    }
    await sendStanza(
      mox.StanzaDetails(
        mox.Stanza.presence(type: type, to: peerJid),
        awaitable: false,
        bypassQueue: true,
        shouldEncrypt: false,
        postSendExtensions: mox.TypedMap<mox.StanzaHandlerExtension>.fromList([
          const StreamManagementData(true, null),
        ]),
      ),
    );
    if (await getConnectionState() != ConnectionState.connected) {
      throw XmppRosterException();
    }
  }

  Future<moxlib.Result<mox.RosterRequestResult, mox.RosterError>?> _fetchRoster(
    String? version, {
    Future<mox.XMLNode?> Function(mox.Stanza)? request,
  }) async {
    final iq = mox.Stanza.iq(
      type: 'get',
      children: [
        mox.XMLNode.xmlns(
          tag: 'query',
          xmlns: mox.rosterXmlns,
          attributes: {'ver': ?version},
        ),
      ],
    );
    final response = request == null
        ? await sendStanza(mox.StanzaDetails(iq))
        : await request(iq);
    return _parseRosterResponse(response, version);
  }

  moxlib.Result<mox.RosterRequestResult, mox.RosterError>? _parseRosterResponse(
    mox.XMLNode? response,
    String? version,
  ) {
    if (response?.attributes['type'] != 'result') {
      return moxlib.Result(mox.UnknownError());
    }
    if (response!.children.isEmpty && version != null) return null;
    if (response.children.length != 1) return moxlib.Result(mox.NoQueryError());
    final query = response.firstTag('query', xmlns: mox.rosterXmlns);
    if (query == null) return moxlib.Result(mox.NoQueryError());
    final items = <mox.XmppRosterItem>[];
    final keys = <String>{};
    for (final node in query.children) {
      final item = XmppRosterManager._rosterItem(node, push: false);
      if (item == null || !keys.add(RosterItem.addressKeyFor(item.jid))) {
        return moxlib.Result(mox.UnknownError());
      }
      items.add(item);
    }
    final result = mox.RosterRequestResult(
      items,
      query.attributes['ver'] as String?,
    );
    return moxlib.Result(result);
  }

  Future<bool> renameRosterItem(String jid, String name) async {
    final manager = getRosterManager();
    if (manager is! XmppRosterManager ||
        !hasConnectionSettings ||
        await getConnectionState() != ConnectionState.connected) {
      return false;
    }
    final owner = connectionSettings.jid.toBare();
    final deadline = _RosterIqDeadline(manager.renameTimeout);
    final response = await _fetchRoster(
      null,
      request: (iq) => manager._requestRosterIq(iq, deadline),
    );
    if (response == null ||
        !response.isType<mox.RosterRequestResult>() ||
        !hasConnectionSettings ||
        connectionSettings.jid.toBare() != owner ||
        !identical(manager, getRosterManager()) ||
        await getConnectionState() != ConnectionState.connected) {
      return false;
    }
    final key = RosterItem.addressKeyFor(jid);
    final match = response
        .get<mox.RosterRequestResult>()
        .items
        .where((item) => RosterItem.addressKeyFor(item.jid) == key)
        .firstOrNull;
    if (match == null) return false;
    if ((match.name ?? '') == name) return true;
    final result = await manager._requestRosterIq(
      XmppRosterManager._rosterSet(match.jid, name, match.groups),
      deadline,
    );
    return result?.attributes['type'] == 'result';
  }

  Future<bool> addToRoster(String jid, {String? title}) async {
    if (getRosterManager() case final rm?) {
      return await rm.addToRoster(
        jid,
        title ?? addressDisplayLabel(jid) ?? mox.JID.fromString(jid).local,
      );
    }

    return false;
  }

  Future<bool> preApproveSubscription(String jid) async {
    if (getPresenceManager() case final pm?) {
      final to = mox.JID.fromString(jid);
      return await pm.preApproveSubscription(to);
    }

    return false;
  }

  Future<bool> requestSubscription(String jid) async {
    if (getPresenceManager() case final pm?) {
      final to = mox.JID.fromString(jid);
      await pm.requestSubscription(to);
      return true;
    }

    return false;
  }

  Future<mox.RosterRemovalResult> removeFromRoster(String jid) async {
    if (getRosterManager() case final rm?) {
      return await rm.removeFromRoster(jid);
    }

    return mox.RosterRemovalResult.error;
  }

  Future<bool> acceptSubscriptionRequest(String jid) async {
    if (getPresenceManager() case final pm?) {
      final from = mox.JID.fromString(jid);
      await pm.acceptSubscriptionRequest(from);
      return true;
    }

    return false;
  }

  Future<bool> rejectSubscriptionRequest(String jid) async {
    if (getPresenceManager() case final pm?) {
      final from = mox.JID.fromString(jid);
      await pm.rejectSubscriptionRequest(from);
      return true;
    }

    return false;
  }

  Future<List<String>?> requestBlocklist() async {
    if (getManager<mox.BlockingManager>() == null) return null;
    final response = await _sendBlockIq(
      sendStanza,
      mox.Stanza.iq(
        type: 'get',
        children: [mox.XMLNode.xmlns(tag: 'blocklist', xmlns: _blockingXmlns)],
      ),
    );
    final list = response.firstTag('blocklist', xmlns: _blockingXmlns);
    final jids = list == null
        ? null
        : LinkedXmppBlockingManager._blockItems(list);
    if (jids == null) throw XmppBlocklistException();
    return jids.toList(growable: false);
  }

  Future<void> block(String jid) => _changeBlocks({jid}, blocked: true);

  Future<void> unblock(String jid) => _changeBlocks({jid}, blocked: false);

  Future<void> unblockAll() => _changeBlocks({}, blocked: false);

  Future<void> _changeBlocks(Set<String> jids, {required bool blocked}) async {
    if (getManager<mox.BlockingManager>() == null) {
      throw XmppBlockUnsupportedException();
    }
    if (await getConnectionState() != ConnectionState.connected) {
      throw XmppBlocklistException();
    }
    try {
      await _sendBlockIq(sendStanza, _blockCommand(jids, blocked: blocked));
    } on TimeoutException {
      throw XmppBlockUnconfirmedException();
    } on SocketException {
      throw XmppBlockUnconfirmedException();
    }
  }

  void setFastToken(String? value) =>
      getNegotiator<mox.FASTSaslNegotiator>()?.fastToken = value;

  void setUserAgent(mox.UserAgent value) =>
      getNegotiator<mox.Sasl2Negotiator>()?.userAgent = value;

  Future<void> reset() async {
    if (socketWrapper case final ForegroundSocketWrapper socket) {
      await socket.reset();
    }
  }

  Future<ReconnectRequestOutcome> requestReconnect(ReconnectTrigger trigger) =>
      _reconnectionPolicy.requestReconnect(trigger);

  Future<void> completeReconnect() => _reconnectionPolicy.completeReconnect();
}

final class _CancelledLoginError extends mox.XmppError {
  @override
  bool isRecoverable() => false;
}

class XmppConnectionSettings extends mox.ConnectionSettings {
  factory XmppConnectionSettings({
    required mox.JID jid,
    required String password,
    bool passwordPreHashed = false,
    String? host,
    int? port,
    XmppEndpointSecurity? endpointSecurity,
  }) {
    final staging = HostedTransport.xmpp.stagingEndpoint(
      jid.toBare().toString(),
    );
    return XmppConnectionSettings._(
      jid: jid,
      password: password,
      passwordPreHashed: passwordPreHashed,
      host: staging == null ? host : staging.host,
      port: staging == null ? port : staging.port,
      endpointSecurity: staging == null
          ? endpointSecurity
          : (staging.directTls
                ? XmppEndpointSecurity.directTls
                : XmppEndpointSecurity.startTls),
    );
  }

  XmppConnectionSettings._({
    required super.jid,
    required super.password,
    required this.passwordPreHashed,
    super.host,
    super.port,
    this.endpointSecurity,
  });

  final bool passwordPreHashed;
  final XmppEndpointSecurity? endpointSecurity;

  XmppConnectionSettings _withResource(String? resource) =>
      XmppConnectionSettings._(
        jid: resource == null
            ? jid.toBare()
            : jid.toBare().withResource(resource),
        password: password,
        passwordPreHashed: passwordPreHashed,
        host: host,
        port: port,
        endpointSecurity: endpointSecurity,
      );
}

enum ReconnectTrigger {
  resume,
  immediateRetry,
  foregroundMigration,
  networkAvailable,
  autoFailure;

  bool get shouldBypassBackoff => switch (this) {
    ReconnectTrigger.resume => true,
    ReconnectTrigger.immediateRetry => true,
    ReconnectTrigger.foregroundMigration => true,
    ReconnectTrigger.networkAvailable => true,
    ReconnectTrigger.autoFailure => false,
  };

  bool get shouldResetAttemptCounter => switch (this) {
    ReconnectTrigger.resume => true,
    ReconnectTrigger.immediateRetry => true,
    ReconnectTrigger.foregroundMigration => true,
    ReconnectTrigger.networkAvailable => true,
    ReconnectTrigger.autoFailure => false,
  };

  bool get keepsAutomaticReconnectPaused => switch (this) {
    ReconnectTrigger.networkAvailable => true,
    ReconnectTrigger.autoFailure => true,
    ReconnectTrigger.resume => false,
    ReconnectTrigger.immediateRetry => false,
    ReconnectTrigger.foregroundMigration => false,
  };

  bool get clearsAutomaticReconnectPause => switch (this) {
    ReconnectTrigger.resume => true,
    ReconnectTrigger.immediateRetry => true,
    ReconnectTrigger.foregroundMigration => true,
    ReconnectTrigger.networkAvailable => false,
    ReconnectTrigger.autoFailure => false,
  };
}

enum ReconnectRequestOutcome {
  dispatched,
  joinedActiveCycle,
  ignored;

  bool get accepted => switch (this) {
    ReconnectRequestOutcome.dispatched ||
    ReconnectRequestOutcome.joinedActiveCycle => true,
    ReconnectRequestOutcome.ignored => false,
  };
}

enum XmppReconnectActivity {
  inactive,
  scheduledBackoff,
  dispatching,
  awaitingSocket,
  awaitingNegotiation;

  bool get shouldKeepConnectingWatchdogAlive => switch (this) {
    XmppReconnectActivity.dispatching => true,
    XmppReconnectActivity.inactive ||
    XmppReconnectActivity.scheduledBackoff ||
    XmppReconnectActivity.awaitingSocket ||
    XmppReconnectActivity.awaitingNegotiation => false,
  };

  bool get shouldClearStaleConnecting => switch (this) {
    XmppReconnectActivity.inactive ||
    XmppReconnectActivity.scheduledBackoff ||
    XmppReconnectActivity.awaitingSocket ||
    XmppReconnectActivity.awaitingNegotiation => true,
    XmppReconnectActivity.dispatching => false,
  };
}

class XmppReconnectionPolicy implements mox.ReconnectionPolicy {
  XmppReconnectionPolicy._(this.strategy);

  static final _log = Logger('XmppReconnectionPolicy');
  static final Object _reconnectDispatchZoneKey = Object();

  static _XmppReconnectDispatch? get _currentReconnectDispatch =>
      Zone.current[_reconnectDispatchZoneKey] as _XmppReconnectDispatch?;

  static bool get isReconnectDispatch => _currentReconnectDispatch != null;

  static void completeCurrentReconnectDispatch() {
    _currentReconnectDispatch?.complete();
  }

  final RetryOptions strategy;

  XmppReconnectionPolicy.exponential() : this._(const RetryOptions());

  bool _reconnectionInProgress = false;
  bool _shouldReconnect = false;

  int _reconnectionAttempts = 0;
  int _nextCycleId = 0;
  int? _activeCycleId;
  Timer? _backoffTimer;
  Future<void>? _reconnectAction;
  bool _socketConnectSucceeded = false;
  bool _quiesced = false;

  @override
  mox.PerformReconnectFunction? performReconnect;

  @override
  void register(mox.PerformReconnectFunction performReconnect) =>
      this.performReconnect = performReconnect;

  @override
  Future<bool> getIsReconnecting() async => _reconnectionInProgress;

  @override
  Future<bool> canTryReconnecting() async =>
      !_quiesced && !_reconnectionInProgress;

  @override
  Future<bool> getShouldReconnect() async => _shouldReconnect;

  XmppReconnectActivity get reconnectActivity {
    if (!_reconnectionInProgress) {
      return XmppReconnectActivity.inactive;
    }
    if (_backoffTimer != null) {
      return XmppReconnectActivity.scheduledBackoff;
    }
    if (_reconnectAction != null) {
      return XmppReconnectActivity.dispatching;
    }
    if (!_socketConnectSucceeded) {
      return XmppReconnectActivity.awaitingSocket;
    }
    return XmppReconnectActivity.awaitingNegotiation;
  }

  String _stateSummary() =>
      'shouldReconnect=$_shouldReconnect '
      'reconnectionInProgress=$_reconnectionInProgress '
      'attempts=$_reconnectionAttempts '
      'hasBackoff=${_backoffTimer != null} '
      'reconnectActionActive=${_reconnectAction != null} '
      'socketConnectSucceeded=$_socketConnectSucceeded '
      'activeCycleId=$_activeCycleId';

  bool _tryStartReconnectCycle({required String origin}) {
    if (!_shouldReconnect || _reconnectionInProgress) {
      _log.info('Reconnect cycle ignored: origin=$origin ${_stateSummary()}');
      return false;
    }
    _reconnectionInProgress = true;
    _socketConnectSucceeded = false;
    _activeCycleId = ++_nextCycleId;
    _log.info(
      'Reconnect cycle started: origin=$origin cycleId=$_activeCycleId '
      '${_stateSummary()}',
    );
    return true;
  }

  @override
  Future<void> setShouldReconnect(bool value) async {
    if (_quiesced) {
      if (value) {
        _log.info('Ignoring reconnect enable on a quiesced policy.');
      }
      return;
    }
    _shouldReconnect = value;
    _log.info('setShouldReconnect($value): ${_stateSummary()}');
    if (!value) {
      _clearReconnectCycle(resetAttempts: false);
      _log.info('Reconnect disabled and cycle cleared.');
    }
  }

  @override
  Future<bool> canTriggerFailure() async {
    final activity = reconnectActivity;
    if (_shouldReconnect &&
        !_quiesced &&
        (activity == XmppReconnectActivity.dispatching ||
            activity == XmppReconnectActivity.awaitingNegotiation)) {
      _socketConnectSucceeded = false;
      _log.info(
        'Reconnect failure joined the active cycle: activity=$activity '
        '${_stateSummary()}',
      );
      return true;
    }
    return _tryStartReconnectCycle(origin: 'canTriggerFailure');
  }

  @override
  Future<void> onFailure() async {
    if (!await getIsReconnecting()) {
      _log.info('onFailure ignored because no reconnect cycle is active.');
      return;
    }
    _scheduleReconnectBackoff();
  }

  void _scheduleReconnectBackoff() {
    _cancelBackoff();
    final Duration delay = strategy.delay(_reconnectionAttempts);
    _log.info(
      'Scheduling reconnect backoff: cycleId=$_activeCycleId '
      'delay=${delay.inMilliseconds}ms ${_stateSummary()}',
    );
    _backoffTimer = Timer(delay, () async {
      await _fireBackoffReconnect();
    });
  }

  Future<ReconnectRequestOutcome> requestReconnect(
    ReconnectTrigger trigger,
  ) async {
    _log.info('requestReconnect(trigger=$trigger) called: ${_stateSummary()}');
    if (!_shouldReconnect) {
      _log.info(
        'requestReconnect(trigger=$trigger) ignored because shouldReconnect is false.',
      );
      return ReconnectRequestOutcome.ignored;
    }
    if (trigger.shouldResetAttemptCounter) {
      _resetAttemptCounter();
    }
    if (trigger == ReconnectTrigger.autoFailure) {
      final startedReconnectCycle = await canTriggerFailure();
      if (startedReconnectCycle || await getIsReconnecting()) {
        await onFailure();
        return startedReconnectCycle
            ? ReconnectRequestOutcome.dispatched
            : ReconnectRequestOutcome.joinedActiveCycle;
      }
      return ReconnectRequestOutcome.ignored;
    }
    if (!trigger.shouldBypassBackoff) {
      _log.info(
        'requestReconnect(trigger=$trigger) ignored because trigger does not bypass backoff.',
      );
      return ReconnectRequestOutcome.ignored;
    }
    final hasBackoff = _backoffTimer != null;
    _cancelBackoff();
    if (hasBackoff) {
      _log.info(
        'requestReconnect(trigger=$trigger) consuming existing backoff. '
        '${_stateSummary()}',
      );
      return _fireBackoffReconnect();
    }

    if (!_tryStartReconnectCycle(origin: 'requestReconnect:$trigger')) {
      return ReconnectRequestOutcome.joinedActiveCycle;
    }
    var reconnectDispatched = false;
    try {
      await _reconnect();
      reconnectDispatched = true;
      return ReconnectRequestOutcome.dispatched;
    } finally {
      if (!reconnectDispatched) {
        _reconnectionInProgress = false;
        _activeCycleId = null;
        _log.info(
          'requestReconnect(trigger=$trigger) did not dispatch; cycle cleared.',
        );
      }
    }
  }

  void _cancelBackoff() {
    _backoffTimer?.cancel();
    _backoffTimer = null;
  }

  Future<void> _runReconnectAction(Future<void> Function() action) async {
    final existing = _reconnectAction;
    if (existing != null) {
      _log.info(
        'Waiting for existing reconnect action: cycleId=$_activeCycleId '
        '${_stateSummary()}',
      );
      await existing;
      return;
    }

    final completer = Completer<void>();
    _reconnectAction = completer.future;
    try {
      _log.info(
        'Starting reconnect action: cycleId=$_activeCycleId ${_stateSummary()}',
      );
      await action();
      if (!completer.isCompleted) {
        completer.complete();
      }
    } catch (error, stackTrace) {
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
      rethrow;
    } finally {
      _log.info(
        'Reconnect action finished: cycleId=$_activeCycleId ${_stateSummary()}',
      );
      _reconnectAction = null;
    }
  }

  Future<ReconnectRequestOutcome> _fireBackoffReconnect() async {
    _cancelBackoff();
    if (!_shouldReconnect) {
      _reconnectionInProgress = false;
      _activeCycleId = null;
      _log.info('Backoff reconnect aborted because shouldReconnect is false.');
      return ReconnectRequestOutcome.ignored;
    }
    if (!_reconnectionInProgress) {
      _log.info(
        'Backoff reconnect ignored because no reconnect cycle is active.',
      );
      return ReconnectRequestOutcome.ignored;
    }
    var reconnectDispatched = false;
    try {
      await _reconnect();
      reconnectDispatched = true;
      return ReconnectRequestOutcome.dispatched;
    } finally {
      if (!reconnectDispatched) {
        _reconnectionInProgress = false;
        _activeCycleId = null;
        _log.info('Backoff reconnect did not dispatch; cycle cleared.');
      }
    }
  }

  Future<void> _reconnect() async {
    await _runReconnectAction(() async {
      _socketConnectSucceeded = false;
      _reconnectionAttempts++;
      _log.info(
        'Dispatching performReconnect: cycleId=$_activeCycleId '
        'attempt=$_reconnectionAttempts ${_stateSummary()}',
      );
      final reconnect = performReconnect;
      if (reconnect == null) return;
      final dispatch = _XmppReconnectDispatch();
      await runZoned(
        () async {
          try {
            await reconnect();
          } on Exception {
            dispatch.complete();
            rethrow;
          }
          await dispatch.done;
        },
        zoneValues: {_reconnectDispatchZoneKey: dispatch},
        zoneSpecification: ZoneSpecification(
          handleUncaughtError: (self, parent, zone, error, stackTrace) {
            dispatch.complete();
            parent.handleUncaughtError(zone, error, stackTrace);
          },
        ),
      );
    });
  }

  void _resetAttemptCounter() {
    _reconnectionAttempts = 0;
  }

  void _clearReconnectCycle({required bool resetAttempts}) {
    _cancelBackoff();
    _reconnectionInProgress = false;
    _socketConnectSucceeded = false;
    _activeCycleId = null;
    if (resetAttempts) {
      _reconnectionAttempts = 0;
    }
  }

  @override
  Future<void> onSuccess() async {
    _log.info('onSuccess called: cycleId=$_activeCycleId ${_stateSummary()}');
    if (!_reconnectionInProgress) {
      _reconnectionAttempts = 0;
      return;
    }
    _log.info(
      'Reconnect socket connect succeeded; waiting for stream negotiations before clearing reconnect state.',
    );
    _socketConnectSucceeded = true;
  }

  @override
  Future<void> reset() async {
    _log.info('reset() called: ${_stateSummary()}');
    if (_quiesced) {
      _clearReconnectCycle(resetAttempts: false);
      return;
    }
    if (_reconnectionInProgress && _shouldReconnect) {
      _cancelBackoff();
      _log.info('reset() retaining active reconnect during connect handoff.');
      return;
    }
    _clearReconnectCycle(resetAttempts: false);
    // _shouldReconnect = false;
  }

  Future<void> completeReconnect() async {
    _log.info('completeReconnect() called: ${_stateSummary()}');
    _clearReconnectCycle(resetAttempts: true);
  }

  Future<void> drainReconnectAction() async {
    while (true) {
      final action = _reconnectAction;
      if (action == null) return;
      await action;
    }
  }

  Future<void> quiesce() async {
    _quiesced = true;
    _shouldReconnect = false;
    _clearReconnectCycle(resetAttempts: false);
  }
}

final class _XmppReconnectDispatch {
  final Completer<void> _completion = Completer<void>();

  Future<void> get done => _completion.future;

  void complete() {
    if (!_completion.isCompleted) {
      _completion.complete();
    }
  }
}

class IOEndpoint {
  const IOEndpoint(this.host, this.port);

  final String host;
  final int port;
}

class XmppConnectivityManager extends mox.ConnectivityManager {
  XmppConnectivityManager.forXmppConnection({
    required String? Function() domainProvider,
    required this.shouldContinue,
    Duration? pollInterval,
    Duration? waitTimeout,
    @visibleForTesting
    Future<bool> Function(List<IOEndpoint>)? connectivityProbe,
  }) : _domainProvider = domainProvider,
       _connectivityProbe = connectivityProbe,
       _pollInterval = pollInterval ?? _defaultPollInterval,
       _waitTimeout = waitTimeout ?? const Duration(seconds: 5);

  final String? Function() _domainProvider;
  final Future<bool> Function(List<IOEndpoint>)? _connectivityProbe;
  final Future<bool> Function()? shouldContinue;

  final Duration _pollInterval;
  final Duration? _waitTimeout;

  static final _log = Logger('XmppConnectivityManager');
  static const Duration _defaultPollInterval = Duration(seconds: 1);

  static const timeoutDuration = Duration(seconds: 2);
  static const _offlineErrnos = <int>{
    50,
    51,
    60,
    64,
    65,
    103,
    101,
    110,
    113,
    10050,
    10051,
    10060,
    10065,
  };

  @override
  Future<bool> hasConnection() {
    final endpoints = _resolveEndpoints();
    if (endpoints.isEmpty) {
      return Future.value(true);
    }
    final probe = _connectivityProbe;
    if (probe != null) {
      return probe(endpoints);
    }
    return _pingEndpoints(endpoints);
  }

  @override
  Future<void> waitForConnection() async {
    if (shouldContinue != null && !await shouldContinue!()) return;

    final stopwatch = Stopwatch()..start();
    while (true) {
      if (shouldContinue != null && !await shouldContinue!()) return;
      if (await hasConnection()) {
        return;
      }
      final timeout = _waitTimeout;
      if (timeout != null && stopwatch.elapsed >= timeout) {
        _log.warning(
          'Connectivity still unavailable after ${timeout.inSeconds} seconds. Continuing to XMPP socket attempt.',
        );
        return;
      }
      await Future.delayed(_pollInterval);
    }
  }

  List<IOEndpoint> _resolveEndpoints() {
    final domain = _domainProvider()?.trim().toLowerCase();
    if (domain == null || domain.isEmpty) {
      return const [];
    }
    return [IOEndpoint(domain, EndpointConfig.defaultXmppPort)];
  }

  bool _isOfflineSocketError(SocketException error) {
    final code = error.osError?.errorCode;
    if (code != null && _offlineErrnos.contains(code)) {
      return true;
    }
    final message = error.message.toLowerCase();
    return message.contains('network is unreachable') ||
        message.contains('no route to host') ||
        message.contains('not connected') ||
        message.contains('timed out') ||
        message.contains('connection abort');
  }

  Future<bool> _pingEndpoints(List<IOEndpoint> endpoints) async {
    for (final endpoint in endpoints) {
      Socket? socket;
      try {
        socket = await Socket.connect(
          endpoint.host,
          endpoint.port,
          timeout: timeoutDuration,
        );
        socket.destroy();
        return true;
      } on SocketException catch (error) {
        socket?.destroy();
        if (!_isOfflineSocketError(error)) {
          return true;
        }
      }
    }
    return false;
  }
}
