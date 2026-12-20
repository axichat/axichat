// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/safe_logging.dart';

import 'package:axichat/src/xmpp/pubsub/chat_settings_pubsub_manager.dart'
    show chatSettingsPubSubNode;
import 'package:axichat/src/xmpp/pubsub/pubsub_error_extensions.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_events.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_forms.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_support.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxlib/moxlib.dart' as moxlib;
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:uuid/uuid.dart';

const String bookmarksNodeXmlns = 'urn:xmpp:bookmarks:1';
const String bookmarksNotifyFeature = 'urn:xmpp:bookmarks:1+notify';
const String bookmarks2CompatFeature = 'urn:xmpp:bookmarks:1#compat';
const String bookmarks2CompatPepFeature = 'urn:xmpp:bookmarks:1#compat-pep';
const String bookmarks2ConversionFeature = 'urn:xmpp:bookmarks-conversion:0';

enum PrivatePepNodeStatus { ready, retryable, rejected }

enum PrivateItemDisposition { alreadyPublished, replace, conflict }

enum CapabilityDecisionKind { allowed, unsupported, unknown, error }

class CapabilityDecision {
  const CapabilityDecision(this.kind, {this.error, this.stackTrace});

  final CapabilityDecisionKind kind;
  final Object? error;
  final StackTrace? stackTrace;

  bool get isAllowed => kind == CapabilityDecisionKind.allowed;
  bool get isUnsupported => kind == CapabilityDecisionKind.unsupported;
  bool get isUnknown => kind == CapabilityDecisionKind.unknown;
  bool get isError => kind == CapabilityDecisionKind.error;
}

class PubSubManager extends mox.PubSubManager {
  PubSubManager();

  static const int itemInventoryPageSize = 128;
  static const int _maxItemInventoryPages = 128;
  static const Duration itemRequestTimeout = Duration(seconds: 30);
  static const String _rsmXmlns = 'http://jabber.org/protocol/rsm';

  final Map<
    String,
    ({
      String host,
      String? node,
      String? itemId,
      Completer<mox.XMLNode?> response,
    })
  >
  _controlReplies = {};

  mox.XMLNode _privatePublication(
    String node,
    String itemId,
    mox.XMLNode payload, {
    required String maxItems,
    mox.PubSubPublishOptions? options,
  }) => mox.XMLNode.xmlns(
    tag: 'pubsub',
    xmlns: mox.pubsubXmlns,
    children: [
      mox.XMLNode(
        tag: 'publish',
        attributes: {'node': node},
        children: [
          mox.XMLNode(
            tag: 'item',
            attributes: {'id': itemId},
            children: [payload],
          ),
        ],
      ),
      mox.XMLNode(
        tag: 'publish-options',
        children: [
          (options ??
                  mox.PubSubPublishOptions(
                    accessModel: 'whitelist',
                    publishModel: 'publishers',
                    persistItems: true,
                    maxItems: maxItems,
                  ))
              .toXml(),
        ],
      ),
    ],
  );

  Future<T> _nodeRequest<T>(String? node, Future<T> request) =>
      node == chatSettingsPubSubNode || XmppPubSubOperation.isFolderNode(node)
      ? request.timeout(privateRequestTimeout)
      : request;

  Future<bool> publishControlItem(
    mox.JID host,
    String node,
    String itemId,
    mox.XMLNode payload, {
    int? maxItems,
    mox.PubSubPublishOptions? options,
  }) async {
    if (host != getAttributes().getConnectionSettings().jid.toBare() ||
        (options == null && (maxItems == null || maxItems <= 0))) {
      return false;
    }
    if (_controlReplies.values.any(
      (pending) =>
          pending.host == host.toString() &&
          pending.node == node &&
          pending.itemId == itemId,
    )) {
      return false;
    }
    final key = (host.toString(), node, itemId);
    if (_dispatchingPrivateWrites.containsKey(key) ||
        _hasUnacknowledgedPublish(host, node, itemId)) {
      return false;
    }
    final response = await _privateIq(
      host,
      mox.Stanza.iq(
        type: 'set',
        to: host.toString(),
        children: [
          _privatePublication(
            node,
            itemId,
            payload,
            maxItems: '$maxItems',
            options: options,
          ),
        ],
      ),
      write: key,
    );
    if (response == null || response.attributes['type'] != 'result') {
      return false;
    }
    if (response.children.isEmpty) return true;
    final pubsub = response.firstTag('pubsub', xmlns: mox.pubsubXmlns);
    final publish = pubsub?.firstTag('publish');
    return response.children.length == 1 &&
        pubsub?.children.length == 1 &&
        publish?.attributes['node'] == node &&
        publish?.children.length == 1 &&
        publish?.firstTag('item')?.attributes['id'] == itemId;
  }

  Future<mox.StanzaHandlerData> _onControlReply(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final pending = _controlReplies[stanza.id];
    if (pending == null ||
        (stanza.type != 'result' && stanza.type != 'error') ||
        (stanza.from != null && stanza.from != pending.host)) {
      return state;
    }
    if (!pending.response.isCompleted) pending.response.complete(stanza);
    return state..done = true;
  }

  bool _hasUnacknowledgedPublish(mox.JID host, String node, String itemId) {
    final stream = getAttributes().getManagerById<mox.StreamManagementManager>(
      mox.smManager,
    );
    return stream?.hasPendingStanza((stanza) {
          if (stanza.tag != 'iq' ||
              stanza.type != 'set' ||
              stanza.to != host.toString()) {
            return false;
          }
          final publish = stanza
              .firstTag('pubsub', xmlns: mox.pubsubXmlns)
              ?.firstTag('publish');
          return publish?.attributes['node'] == node &&
              publish?.firstTag('item')?.attributes['id'] == itemId;
        }) ==
        true;
  }

  int _privateSession = 0;
  final _privatePublications = <(String, String, String)>{};
  final _dispatchingPrivateWrites = <(String, String, String), Object>{};

  void _cancelControlReplies() {
    _privateSession++;
    for (final entry in _subscriptionAttempts.entries) {
      if (entry.value.events != null) _uncertainSubscriptions.add(entry.key);
    }
    _subscriptionAttempts.clear();
    _subscriptionChecks.clear();
    _unsupportedSubscriptionReads.clear();
    for (final pending in _controlReplies.values) {
      if (!pending.response.isCompleted) pending.response.complete(null);
    }
  }

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.StanzaSendingCancelledEvent) {
      final stanza = event.data.stanza;
      final pending = _controlReplies[stanza.id];
      if (stanza.tag == 'iq' &&
          (stanza.type == 'get' || stanza.type == 'set') &&
          pending != null &&
          stanza.to == pending.host &&
          !pending.response.isCompleted) {
        pending.response.complete(null);
      }
    } else if (event is mox.StreamNegotiationsDoneEvent ||
        (event is mox.ConnectionStateChangedEvent &&
            event.state != mox.XmppConnectionState.connected)) {
      _cancelControlReplies();
    }
    await super.onXmppEvent(event);
  }

  Future<({List<String> itemIds, bool isComplete, mox.PubSubError? error})>
  getItemIds(mox.JID jid, String node, {int? maxItems}) async {
    final result = await _getDiscoIdentifiers(
      jid,
      node: node,
      maxItems: maxItems,
    );
    return (
      itemIds: result.ids,
      isComplete: result.isComplete,
      error: result.error,
    );
  }

  Future<({List<String> nodeIds, bool isComplete, mox.PubSubError? error})>
  getNodeIds(mox.JID jid) async {
    final result = await _getDiscoIdentifiers(jid);
    return (
      nodeIds: result.ids,
      isComplete: result.isComplete,
      error: result.error,
    );
  }

  Future<({List<String> ids, bool isComplete, mox.PubSubError? error})>
  _getDiscoIdentifiers(mox.JID jid, {String? node, int? maxItems}) async {
    final ids = <String>[];
    final seenIds = <String>{};
    final cursors = <String>{};
    String? after;
    for (var page = 0; page <= _maxItemInventoryPages; page++) {
      final terminalProbe = page == _maxItemInventoryPages;
      final result = await readIdentifierPage(
        jid,
        node: node,
        after: after,
        limit: terminalProbe ? 1 : itemInventoryPageSize,
      );
      if (result.error != null) {
        return (ids: ids, isComplete: false, error: result.error);
      }
      if (terminalProbe && (result.ids.isNotEmpty || result.next != null)) {
        break;
      }
      XmppBootstrapActivity.current?.recordProgress();
      for (final id in result.ids) {
        if (!seenIds.add(id)) {
          return (
            ids: ids,
            isComplete: false,
            error: mox.MalformedResponseError(),
          );
        }
        ids.add(id);
        if (maxItems != null && ids.length >= maxItems) {
          return (ids: ids, isComplete: false, error: null);
        }
      }
      after = result.next;
      if (after == null) return (ids: ids, isComplete: true, error: null);
      if (!cursors.add(after)) break;
    }
    return (ids: ids, isComplete: false, error: mox.MalformedResponseError());
  }

  Future<({List<String> ids, String? next, mox.PubSubError? error})>
  readIdentifierPage(
    mox.JID jid, {
    String? node,
    String? after,
    int limit = itemInventoryPageSize,
  }) async {
    final ids = <String>[];
    final mox.XMLNode? response;
    try {
      response = await getAttributes()
          .sendStanza(
            mox.StanzaDetails(
              mox.Stanza.iq(
                type: _iqGet,
                to: jid.toString(),
                children: [
                  mox.XMLNode.xmlns(
                    tag: 'query',
                    xmlns: mox.discoItemsXmlns,
                    attributes: {_nodeAttr: ?node},
                    children: [
                      mox.XMLNode.xmlns(
                        tag: 'set',
                        xmlns: _rsmXmlns,
                        children: [
                          mox.XMLNode(tag: 'max', text: '$limit'),
                          if (after != null)
                            mox.XMLNode(tag: 'after', text: after),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              shouldEncrypt: false,
            ),
          )
          .timeout(itemRequestTimeout);
    } on TimeoutException {
      return (ids: ids, next: null, error: mox.UnknownPubSubError());
    }
    if (response == null || response.attributes['type'] != _iqResult) {
      return (
        ids: ids,
        next: null,
        error: response == null
            ? mox.UnknownPubSubError()
            : mox.getPubSubError(response),
      );
    }
    final query = response.firstTag('query', xmlns: mox.discoItemsXmlns);
    if (query == null || query.attributes[_nodeAttr] != node) {
      return (ids: ids, next: null, error: mox.MalformedResponseError());
    }
    final items = query.findTags(_itemTag);
    final pageIds = <String>{};
    for (final item in items) {
      final id = item.attributes[node == null ? _nodeAttr : 'name'];
      final host = item.attributes[_jidAttr];
      if (node == null &&
          !item.attributes.containsKey(_nodeAttr) &&
          host is String &&
          validatedBareAddress(host) == jid.toString()) {
        continue;
      }
      if (id is! String ||
          id.isEmpty ||
          host != jid.toString() ||
          (node != null && item.attributes.containsKey(_nodeAttr)) ||
          !pageIds.add(id)) {
        return (ids: ids, next: null, error: mox.MalformedResponseError());
      }
      ids.add(id);
    }
    final rsm = query.firstTag('set', xmlns: _rsmXmlns);
    if (rsm == null && after == null) {
      return (ids: ids, next: null, error: null);
    }
    if (rsm == null) {
      return (ids: ids, next: null, error: mox.MalformedResponseError());
    }
    if (items.isEmpty) return (ids: ids, next: null, error: null);
    final last = rsm.firstTag('last')?.innerText();
    if (last == null || last.isEmpty || last == after) {
      return (ids: ids, next: null, error: mox.MalformedResponseError());
    }
    return (ids: ids, next: last, error: null);
  }

  Future<bool> isItemSnapshotComplete(
    mox.JID jid,
    String node,
    List<mox.PubSubItem> items,
  ) async {
    final ids = <String>{};
    for (final item in items) {
      if (item.node != node || item.id.isEmpty || !ids.add(item.id)) {
        return false;
      }
    }
    final inventory = await getItemIds(jid, node);
    return inventory.error == null &&
        inventory.isComplete &&
        inventory.itemIds.length == ids.length &&
        ids.containsAll(inventory.itemIds);
  }

  Future<moxlib.Result<mox.PubSubError, mox.PubSubItem>> _requestItem(
    mox.JID jid,
    String node,
    String id, {
    bool privateRequest = false,
  }) async {
    final stanza = mox.Stanza.iq(
      type: _iqGet,
      to: jid.toString(),
      children: [
        mox.XMLNode.xmlns(
          tag: _pubsubTag,
          xmlns: mox.pubsubXmlns,
          children: [
            mox.XMLNode(
              tag: _itemsTag,
              attributes: {_nodeAttr: node, 'max_items': '1'},
              children: [
                mox.XMLNode(tag: _itemTag, attributes: {'id': id}),
              ],
            ),
          ],
        ),
      ],
    );
    final response = privateRequest
        ? await _privateIq(jid, stanza)
        : await getAttributes().sendStanza(
            mox.StanzaDetails(stanza, shouldEncrypt: false),
          );
    if (response == null) return moxlib.Result(mox.UnknownPubSubError());
    if (response.attributes['type'] != _iqResult) {
      return moxlib.Result(mox.getPubSubError(response));
    }
    final items = response
        .firstTag(_pubsubTag, xmlns: mox.pubsubXmlns)
        ?.firstTag(_itemsTag);
    if (items == null || items.attributes[_nodeAttr] != node) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    final matches = items.findTags(_itemTag);
    if (items.children.length != matches.length) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    if (matches.isEmpty) return moxlib.Result(mox.NoItemReturnedError());
    if (matches.length != 1 ||
        matches.single.attributes['id'] != id ||
        matches.single.children.length > 1) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    final publisher = matches.single.attributes['publisher'];
    if (publisher != null && publisher is! String) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    return moxlib.Result(
      mox.PubSubItem(
        id: id,
        node: node,
        payload: matches.single.children.isEmpty
            ? null
            : matches.single.children.single,
        publisher: publisher as String?,
      ),
    );
  }

  static const String _iqSet = 'set';
  static const String _iqGet = 'get';
  static const String _iqResult = 'result';
  static const String _messageTag = 'message';
  static const String _eventTag = 'event';
  static const String _itemsTag = 'items';
  static const String _itemTag = 'item';
  static const String _retractTag = 'retract';
  static const String _subscriptionTag = 'subscription';
  static const String _configurationTag = 'configuration';
  static const String _affiliationsTag = 'affiliations';
  static const String _affiliationTag = 'affiliation';
  static const String _nodeAttr = 'node';
  static const String _bookmarksNode = bookmarksNodeXmlns;
  static const String _conversationIndexNode = 'urn:axi:conversations';
  static const String _conversationAnnotationsNode =
      'urn:axi:conversation-annotations:1';
  static const String _draftsNode = 'urn:axi:drafts';
  static const String _spamNode = 'urn:axi:spam';
  static const String _addressBlockNode = 'urn:axi:address-blocklist';
  static const String _mailboxBlockNode = 'urn:axi:mailbox-blocklist';
  static const String _calendarSnapshotNode = 'urn:axi:calendar:personal';
  static const String _legacyOmemoDeviceListNode =
      'eu.siacs.conversations.axolotl.devicelist';
  static const String _legacyOmemoBundleNodePrefix =
      'eu.siacs.conversations.axolotl.bundles:';
  static const String _jidAttr = 'jid';
  static const String _subIdAttr = 'subid';
  static const String _subscriptionAttr = 'subscription';
  static const String _affiliationAttr = 'affiliation';
  static const String _dataFormTag = 'x';
  static const String _dataFormXmlns = 'jabber:x:data';
  static const String _pubsubEventXmlns =
      'http://jabber.org/protocol/pubsub#event';
  static const String _pubsubOwnerXmlns =
      'http://jabber.org/protocol/pubsub#owner';
  static const String _pubsubTag = 'pubsub';
  static const String _configureTag = 'configure';
  static const String _defaultTag = 'default';
  static const String _nodeUnknownLabel = '<unknown>';
  static const String _nodeRedactedLabel = '<redacted>';
  static const String _nodeJidMarker = '@';

  final _subscriptionCache =
      <_SubscriptionScope, Map<String?, _CachedSubscription>>{};
  final Map<_SendLastCacheKey, String?> _sendLastValueCache = {};
  final Map<_SendLastCacheKey, Future<String?>> _sendLastValueInFlight = {};
  final Map<String, String?> _sendLastDefaultCache = {};
  final StreamController<PubSubSupport> _supportController =
      StreamController<PubSubSupport>.broadcast();
  var _support = const PubSubSupport(
    pubSubSupported: false,
    pepSupported: false,
    bookmarks2Supported: false,
  );
  var _supportResolved = false;

  PubSubSupport get support => _support;

  Stream<PubSubSupport> get supportStream => _supportController.stream;

  CapabilityDecision decideSupport({
    required bool supported,
    required String featureLabel,
  }) {
    final decision = _supportResolved
        ? (supported
              ? const CapabilityDecision(CapabilityDecisionKind.allowed)
              : const CapabilityDecision(CapabilityDecisionKind.unsupported))
        : const CapabilityDecision(CapabilityDecisionKind.unknown);
    if (decision.isAllowed) return decision;
    if (decision.isUnknown) {
      logger.fine('Skipping $featureLabel (pubsub support unknown).');
    } else {
      logger.fine('Skipping $featureLabel (unsupported).');
    }
    return decision;
  }

  Future<PubSubSupport> refreshSupport({
    required mox.JID? selfJid,
    bool force = false,
    bool demoOffline = false,
  }) async {
    if (!force && _supportResolved) {
      return _support;
    }
    return _refreshSupport(selfJid: selfJid, demoOffline: demoOffline);
  }

  XmppOperationKind? _operationKindForNode(String? node) {
    final trimmed = node?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return XmppOperationKind.pubSubFetch;
    }
    if (_isOmemoPubSubNode(trimmed)) {
      return null;
    }
    return switch (trimmed) {
      _bookmarksNode => XmppOperationKind.pubSubBookmarks,
      _conversationIndexNode => XmppOperationKind.pubSubConversations,
      _conversationAnnotationsNode => XmppOperationKind.pubSubConversations,
      _draftsNode => XmppOperationKind.pubSubDrafts,
      _spamNode => XmppOperationKind.pubSubSpam,
      _addressBlockNode ||
      _mailboxBlockNode => XmppOperationKind.pubSubAddressBlock,
      _calendarSnapshotNode => XmppOperationKind.pubSubCalendarSnapshot,
      mox.userAvatarMetadataXmlns => XmppOperationKind.pubSubAvatarMetadata,
      mox.userAvatarDataXmlns => XmppOperationKind.pubSubAvatarMetadata,
      _ => XmppOperationKind.pubSubFetch,
    };
  }

  bool _isOmemoPubSubNode(String node) =>
      node == mox.omemoDevicesXmlns ||
      node == mox.omemoBundlesXmlns ||
      node == _legacyOmemoDeviceListNode ||
      node.startsWith(_legacyOmemoBundleNodePrefix);

  XmppOperationEvent _operationStartEvent(XmppOperationKind kind) =>
      XmppOperationEvent(kind: kind, stage: XmppOperationStage.start);

  XmppOperationEvent _operationEndEvent(
    XmppOperationKind kind, {
    required bool isSuccess,
  }) => XmppOperationEvent(
    kind: kind,
    stage: XmppOperationStage.end,
    isSuccess: isSuccess,
  );

  String _safeNodeLabel(String? node) {
    final trimmed = node?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return _nodeUnknownLabel;
    }
    if (trimmed.contains(_nodeJidMarker)) {
      return _nodeRedactedLabel;
    }
    return trimmed;
  }

  void _updateSupport(PubSubSupport support) {
    final unchanged = _supportResolved && _support == support;
    _support = support;
    _supportResolved = true;
    if (unchanged || _supportController.isClosed) return;
    _supportController.add(support);
  }

  Future<PubSubSupport> _refreshSupport({
    required mox.JID? selfJid,
    required bool demoOffline,
  }) async {
    if (demoOffline) {
      const support = PubSubSupport(
        pubSubSupported: true,
        pepSupported: true,
        bookmarks2Supported: true,
      );
      _updateSupport(support);
      return support;
    }
    final discoManager = getAttributes().getManagerById<mox.DiscoManager>(
      mox.discoManager,
    );
    if (discoManager == null) {
      return _support;
    }

    final selfBare = selfJid?.toBare();
    final host = selfJid?.domain;
    final hostJid = host == null ? null : mox.JID.fromString(host);
    final selfFeatures = await _discoFeaturesFor(
      discoManager: discoManager,
      jid: selfBare,
      demoOffline: demoOffline,
    );
    final hostFeatures = await _discoFeaturesFor(
      discoManager: discoManager,
      jid: hostJid,
      demoOffline: demoOffline,
    );
    if (selfFeatures == null || hostFeatures == null) {
      return _support;
    }

    final pubSubSupported =
        selfFeatures.contains(mox.pubsubXmlns) ||
        selfFeatures.contains(mox.pubsubOwnerXmlns) ||
        hostFeatures.contains(mox.pubsubXmlns) ||
        hostFeatures.contains(mox.pubsubOwnerXmlns);
    final pepSupported =
        selfFeatures.contains(mox.pubsubEventXmlns) ||
        selfFeatures.contains(mox.pubsubXmlns);
    final bookmarks2Supported =
        selfFeatures.contains(bookmarksNotifyFeature) ||
        selfFeatures.contains(_bookmarksNode) ||
        selfFeatures.contains(bookmarksNodeXmlns) ||
        selfFeatures.contains(bookmarks2CompatFeature) ||
        selfFeatures.contains(bookmarks2CompatPepFeature) ||
        selfFeatures.contains(bookmarks2ConversionFeature);

    final support = PubSubSupport(
      pubSubSupported: pubSubSupported,
      pepSupported: pepSupported,
      bookmarks2Supported: bookmarks2Supported,
    );
    _updateSupport(support);
    return support;
  }

  Future<Set<String>?> _discoFeaturesFor({
    required mox.DiscoManager discoManager,
    required mox.JID? jid,
    required bool demoOffline,
  }) async {
    if (demoOffline) {
      return const {};
    }
    if (jid == null) {
      return null;
    }
    try {
      final response = await discoManager.discoInfoQuery(jid);
      if (response.isType<mox.StanzaError>()) {
        return null;
      }
      return response.get<mox.DiscoInfo>().features.toSet();
    } on Exception {
      return null;
    }
  }

  @override
  List<mox.StanzaHandler> getIncomingStanzaHandlers() {
    return [
      mox.StanzaHandler(stanzaTag: 'iq', callback: _onControlReply),
      mox.StanzaHandler(
        stanzaTag: _messageTag,
        tagName: _eventTag,
        tagXmlns: _pubsubEventXmlns,
        priority: 1,
        callback: _onPubSubEvent,
      ),
      ...super.getIncomingStanzaHandlers(),
    ];
  }

  Future<moxlib.Result<mox.PubSubError, bool>> publishRaw(
    mox.JID jid,
    String node,
    mox.XMLNode payload, {
    String? id,
    mox.PubSubPublishOptions? options,
    bool autoCreate = false,
    mox.NodeConfig? createNodeConfig,
    bool emitOperationEvents = true,
  }) async {
    logger.fine('PubSub publish start. node=${_safeNodeLabel(node)}.');
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    try {
      final result = await super.publish(
        jid,
        node,
        payload,
        id: id,
        options: options,
        autoCreate: autoCreate,
        createNodeConfig: createNodeConfig,
      );
      if (result.isType<mox.PubSubError>()) {
        final error = result.get<mox.PubSubError>();
        final acceptedMalformed = error is mox.MalformedResponseError;
        success = acceptedMalformed;
        if (acceptedMalformed) {
          logger.fine(
            'PubSub publish accepted malformed response. '
            'node=${_safeNodeLabel(node)}.',
          );
        } else {
          logger.fine(
            'PubSub publish failed. node=${_safeNodeLabel(node)} '
            'error=${error.runtimeType}.',
          );
        }
      } else {
        success = true;
        logger.fine('PubSub publish succeeded. node=${_safeNodeLabel(node)}.');
      }
      return result;
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  @override
  Future<moxlib.Result<mox.PubSubError, bool>> publish(
    mox.JID jid,
    String node,
    mox.XMLNode payload, {
    String? id,
    mox.PubSubPublishOptions? options,
    bool autoCreate = false,
    mox.NodeConfig? createNodeConfig,
    bool emitOperationEvents = true,
  }) async {
    final result = await publishRaw(
      jid,
      node,
      payload,
      id: id,
      options: options,
      autoCreate: autoCreate,
      createNodeConfig: createNodeConfig,
      emitOperationEvents: emitOperationEvents,
    );
    if (result.isType<mox.PubSubError>() &&
        result.get<mox.PubSubError>() is mox.MalformedResponseError) {
      return const moxlib.Result(true);
    }
    return result;
  }

  Future<mox.SubscriptionState?> readOwnSubscriptionState(
    mox.JID host,
    String node,
  ) async {
    final owner = getAttributes().getConnectionSettings().jid.toBare();
    if (host != owner) return null;
    final scope = (host: host, node: node, owner: owner);
    final verified = await _verifySubscriptions(scope);
    if (verified == null || verified.isType<mox.PubSubError>()) return null;
    return _subscriptionState(scope).state;
  }

  mox.SubscriptionInfo _subscriptionState(
    _SubscriptionScope scope, {
    String? subId,
  }) {
    final entries = _subscriptionCache[scope]?.values
        .map((entry) => entry.info)
        .where((entry) => subId == null || entry.subId == subId);
    final current =
        entries?.where((entry) => entry.canReceiveEvents).firstOrNull ??
        entries?.firstOrNull;
    return current ??
        mox.SubscriptionInfo(
          jid: scope.owner.toString(),
          node: scope.node,
          subId: subId,
          state: mox.SubscriptionState.none,
        );
  }

  final _subscriptionChecks = <_SubscriptionScope, _SubscriptionCheck>{};
  final _unsupportedSubscriptionReads = <_SubscriptionScope>{};

  Future<_SubscriptionListResult?> _verifySubscriptions(
    _SubscriptionScope scope, {
    bool notify = false,
  }) {
    final pending = _subscriptionChecks[scope];
    if (pending != null) {
      if (notify) {
        pending.revision++;
        pending.notify = true;
      }
      return pending.result.future;
    }
    final check = _SubscriptionCheck()..notify = notify;
    _subscriptionChecks[scope] = check;
    check.result.complete(_verifySubscriptionList(scope, check));
    return check.result.future;
  }

  Future<_SubscriptionListResult?> _verifySubscriptionList(
    _SubscriptionScope scope,
    _SubscriptionCheck check,
  ) async {
    try {
      final clock = Stopwatch()..start();
      while (true) {
        final remaining = privateRequestTimeout - clock.elapsed;
        if (remaining <= Duration.zero) break;
        final revision = check.revision;
        final result = await _readSubscriptions(scope, remaining);
        if (!identical(_subscriptionChecks[scope], check)) return null;
        if (result.isType<mox.PubSubError>()) {
          if (result.get<mox.PubSubError>()
              is SubscriptionRetrievalUnsupported) {
            _unsupportedSubscriptionReads.add(scope);
          }
          return result;
        }
        if (revision != check.revision) continue;
        _replaceSubscriptions(
          scope,
          result.get<Map<String?, mox.SubscriptionInfo>>().map(
            (id, info) => MapEntry(id, _verifiedSubscription(scope, info)),
          ),
        );
        _uncertainSubscriptions.remove(scope);
        _unverifiedRemovals.remove(scope);
        if (check.notify) {
          _notifySubscription(scope.host, _subscriptionState(scope));
        }
        return result;
      }
      return moxlib.Result(mox.UnknownPubSubError());
    } finally {
      if (identical(_subscriptionChecks[scope], check)) {
        _subscriptionChecks.remove(scope);
      }
    }
  }

  Future<_SubscriptionListResult> _readSubscriptions(
    _SubscriptionScope scope,
    Duration timeout,
  ) async {
    if (_unsupportedSubscriptionReads.contains(scope)) {
      return moxlib.Result(SubscriptionRetrievalUnsupported());
    }
    final (:host, :node, :owner) = scope;
    final session = _privateSession;
    final reply = await _privateIq(
      host,
      mox.Stanza.iq(
        type: _iqGet,
        to: host.toString(),
        children: [
          mox.XMLNode.xmlns(
            tag: 'pubsub',
            xmlns: mox.pubsubXmlns,
            children: [
              mox.XMLNode(tag: 'subscriptions', attributes: {'node': node}),
            ],
          ),
        ],
      ),
      timeout: timeout,
    );
    if (session != _privateSession ||
        reply == null ||
        (host != owner &&
            parseJid(reply.attributes['from']?.toString()) != host)) {
      return moxlib.Result(mox.UnknownPubSubError());
    }
    if (reply.attributes['type'] == 'error') {
      final error = reply.firstTag('error');
      if (error?.firstTag(
                'feature-not-implemented',
                xmlns: 'urn:ietf:params:xml:ns:xmpp-stanzas',
              ) !=
              null ||
          error
                  ?.firstTag(
                    'unsupported',
                    xmlns: 'http://jabber.org/protocol/pubsub#errors',
                  )
                  ?.attributes['feature'] ==
              'retrieve-subscriptions') {
        return moxlib.Result(SubscriptionRetrievalUnsupported());
      }
      return moxlib.Result(mox.getPubSubError(reply));
    }
    if (reply.attributes['type'] != _iqResult) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    final list = reply
        .firstTag('pubsub', xmlns: mox.pubsubXmlns)
        ?.firstTag('subscriptions');
    if (list == null ||
        (list.attributes['node'] != null && list.attributes['node'] != node)) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    final entries = <String?, mox.SubscriptionInfo>{};
    for (final entry in list.children) {
      final subscriber = parseJid(entry.attributes['jid']?.toString());
      final state = mox.SubscriptionState.fromString(
        entry.attributes['subscription']?.toString(),
      );
      if (entry.tag != 'subscription' ||
          entry.attributes['node'] != node ||
          subscriber?.toBare() != owner ||
          state == null) {
        return moxlib.Result(mox.MalformedResponseError());
      }
      final id = entry.attributes['subid']?.toString();
      if (subscriber == owner && state != mox.SubscriptionState.none) {
        if (entries.containsKey(id)) {
          return moxlib.Result(mox.MalformedResponseError());
        }
        entries[id] = mox.SubscriptionInfo(
          jid: owner.toString(),
          node: node,
          state: state,
          subId: id,
        );
      }
    }
    return moxlib.Result(entries);
  }

  final _subscriptionAttempts = <_SubscriptionScope, _SubscribeAttempt>{};
  final _uncertainSubscriptions = <_SubscriptionScope>{};
  final _unverifiedRemovals = <_SubscriptionScope>{};

  bool _needsSubscriptionRead(_SubscriptionScope scope) =>
      _uncertainSubscriptions.contains(scope) ||
      _unverifiedRemovals.contains(scope);

  @override
  Future<moxlib.Result<mox.PubSubError, mox.SubscriptionInfo>> subscribe(
    mox.JID jid,
    String node, {
    bool emitOperationEvents = true,
  }) {
    final owner = getAttributes().getConnectionSettings().jid.toBare();
    final key = (host: jid, node: node, owner: owner);
    final pending = _subscriptionAttempts[key];
    if (pending != null) return pending.result.future;
    if (!_unverifiedRemovals.contains(key)) _subscriptionChecks.remove(key);
    final attempt = _SubscribeAttempt();
    _subscriptionAttempts[key] = attempt;
    attempt.result.complete(
      _subscribe(jid, node, owner, attempt, emitOperationEvents).whenComplete(
        () {
          if (identical(_subscriptionAttempts[key], attempt)) {
            _subscriptionAttempts.remove(key);
          }
        },
      ),
    );
    return attempt.result.future;
  }

  Future<moxlib.Result<mox.PubSubError, mox.SubscriptionInfo>> _subscribe(
    mox.JID jid,
    String node,
    mox.JID owner,
    _SubscribeAttempt attempt,
    bool emitOperationEvents,
  ) async {
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    final subscriberJid = owner.toString();
    final key = (host: jid, node: node, owner: owner);
    final session = _privateSession;
    var success = false;
    try {
      if (_needsSubscriptionRead(key)) {
        final clock = Stopwatch()..start();
        final verified = await _verifySubscriptions(key);
        var outcome = verified;
        while (outcome == null && session == _privateSession) {
          final replacement = _subscriptionChecks[key];
          final remaining = privateRequestTimeout - clock.elapsed;
          if (replacement == null || remaining <= Duration.zero) break;
          try {
            outcome = await replacement.result.future.timeout(remaining);
          } on TimeoutException {
            return moxlib.Result(mox.UnknownPubSubError());
          }
        }
        if (session != _privateSession) {
          return moxlib.Result(mox.UnknownPubSubError());
        }
        if (_needsSubscriptionRead(key)) {
          if (outcome != null && outcome.isType<mox.PubSubError>()) {
            return moxlib.Result(outcome.get<mox.PubSubError>());
          }
          return moxlib.Result(mox.UnknownPubSubError());
        }
        final stored = _subscriptionState(key);
        if (stored.state != mox.SubscriptionState.none) {
          success = stored.canReceiveEvents;
          return moxlib.Result(stored);
        }
        if (verified == null) return moxlib.Result(mox.UnknownPubSubError());
      }
      final events = attempt.events = <String?, mox.SubscriptionInfo>{};
      final request = attrs.sendStanza(
        mox.StanzaDetails(
          mox.Stanza.iq(
            type: _iqSet,
            to: jid.toString(),
            children: [
              (mox.XmlBuilder.withNamespace('pubsub', mox.pubsubXmlns)..child(
                    (mox.XmlBuilder('subscribe')
                          ..attr('jid', (subscriberJid))
                          ..attr('node', (node)))
                        .build(),
                  ))
                  .build(),
            ],
          ),
          bypassQueue: true,
          shouldEncrypt: false,
        ),
      );
      final mox.XMLNode? result;
      try {
        result = await request.timeout(privateRequestTimeout);
      } on TimeoutException {
        if (session == _privateSession) _uncertainSubscriptions.add(key);
        return moxlib.Result(mox.UnknownPubSubError());
      }
      if (session != _privateSession || result == null) {
        if (session == _privateSession) _uncertainSubscriptions.add(key);
        logger.fine('PubSub subscribe failed: null response.');
        return moxlib.Result(mox.UnknownPubSubError());
      }

      if (result.attributes['type'] != _iqResult) {
        logger.fine('PubSub subscribe failed: error response.');
        return moxlib.Result(mox.getPubSubError(result));
      }

      final pubsub = result.firstTag('pubsub', xmlns: mox.pubsubXmlns);
      if (pubsub == null) {
        _uncertainSubscriptions.add(key);
        logger.fine('PubSub subscribe failed: missing pubsub element.');
        return moxlib.Result(mox.UnknownPubSubError());
      }
      final subscription = pubsub.firstTag('subscription');
      if (subscription == null) {
        _uncertainSubscriptions.add(key);
        logger.fine('PubSub subscribe failed: missing subscription element.');
        return moxlib.Result(mox.UnknownPubSubError());
      }
      final state = mox.SubscriptionState.fromString(
        subscription.attributes['subscription'] as String?,
      );
      if (state == null ||
          (result.attributes['from'] != null &&
              parseJid(result.attributes['from']?.toString()) != jid) ||
          subscription.attributes['node'] != node ||
          parseJid(subscription.attributes['jid'] as String?) != owner) {
        _uncertainSubscriptions.add(key);
        return moxlib.Result(mox.MalformedResponseError());
      }
      final subId = subscription.attributes['subid'] as String?;
      final configurationRequired =
          subscription.attributes['subscription'] == 'unconfigured';

      final subscriptionInfo = mox.SubscriptionInfo(
        jid: subscriberJid,
        node: node,
        state: state,
        subId: subId,
        configurationRequired: configurationRequired,
      );
      final exact = events[subId];
      if (subId != null && exact != null) {
        final latest = events.keys.lastWhere((id) => id == subId || id == null);
        if (latest == subId) {
          final provisional = events[null];
          if (provisional != null &&
              identical(_subscriptionCache[key]?[null]?.info, provisional)) {
            _replaceSubscriptions(
              key,
              {...?_subscriptionCache[key]}..remove(null),
            );
            unawaited(_verifySubscriptions(key, notify: true));
          }
          success = exact.canReceiveEvents;
          return moxlib.Result(exact);
        }
      }
      if ((events.containsKey(null) &&
              (subId != null ||
                  events.length > 1 ||
                  _hasNamedSubscription(key))) ||
          (subId == null && events.keys.any((id) => id != null))) {
        final verified = await _verifySubscriptions(key, notify: true);
        if (verified == null || verified.isType<mox.PubSubError>()) {
          if (session == _privateSession) _uncertainSubscriptions.add(key);
          if (verified == null) return moxlib.Result(mox.UnknownPubSubError());
          return moxlib.Result(verified.get<mox.PubSubError>());
        }
        final current = _subscriptionState(key, subId: subId);
        success = current.canReceiveEvents;
        return moxlib.Result(current);
      }
      final current = events[subId];
      if (current != null) {
        success = current.canReceiveEvents;
        return moxlib.Result(current);
      }
      _recordSubscription(key, subscriptionInfo);
      if (events.isNotEmpty) _notifySubscription(jid, _subscriptionState(key));
      logger.fine('PubSub subscribe succeeded. node=${_safeNodeLabel(node)}.');
      success = true;
      return moxlib.Result(subscriptionInfo);
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  @override
  Future<moxlib.Result<mox.PubSubError, bool>> unsubscribe(
    mox.JID jid,
    String node, {
    String? subId,
  }) async {
    logger.fine('PubSub unsubscribe start. node=${_safeNodeLabel(node)}.');
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    final owner = attrs.getConnectionSettings().jid.toBare();
    final scope = (host: jid, node: node, owner: owner);
    final session = _privateSession;
    final before = _subscriptionCache[scope];
    var success = false;
    try {
      final result = await super.unsubscribe(jid, node, subId: subId);
      if (result.isType<mox.PubSubError>()) {
        final error = result.get<mox.PubSubError>();
        if (error is! mox.MalformedResponseError) return result;
      } else if (!result.get<bool>()) {
        return result;
      }
      if (session != _privateSession) {
        return moxlib.Result(mox.UnknownPubSubError());
      }
      _subscriptionChecks.remove(scope);
      final retained = {...?_subscriptionCache[scope]};
      var needsVerification = false;
      for (final id in retained.keys.toList()) {
        if (subId != null && subId != id) continue;
        final previous = before?[id];
        final current = retained[id]!;
        if (previous != null &&
            identical(current.revision, previous.revision)) {
          if (id == null && !identical(previous.info, current.info)) {
            needsVerification = true;
          }
          retained.remove(id);
        } else {
          needsVerification = true;
        }
      }
      _replaceSubscriptions(scope, retained);
      if (needsVerification) {
        _unverifiedRemovals.add(scope);
        unawaited(_verifySubscriptions(scope, notify: true));
      } else if (subId == null && retained.isEmpty) {
        _uncertainSubscriptions.remove(scope);
        _unverifiedRemovals.remove(scope);
      }
      logger.fine(
        'PubSub unsubscribe succeeded. node=${_safeNodeLabel(node)}.',
      );
      success = true;
      return const moxlib.Result(true);
    } finally {
      if (operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  Future<moxlib.Result<mox.PubSubError, bool>> configureNode(
    mox.JID jid,
    String node,
    AxiPubSubNodeConfig config, {
    bool emitOperationEvents = true,
  }) async {
    logger.fine('PubSub configure start. node=${_safeNodeLabel(node)}.');
    return configureNodeWithForm(
      jid,
      node,
      config.toForm(),
      emitOperationEvents: emitOperationEvents,
    );
  }

  Future<moxlib.Result<mox.PubSubError, bool>> configureNodeWithForm(
    mox.JID jid,
    String node,
    mox.XMLNode form, {
    bool emitOperationEvents = true,
  }) async {
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    try {
      final request = attrs.sendStanza(
        mox.StanzaDetails(
          mox.Stanza.iq(
            type: _iqSet,
            to: jid.toString(),
            children: [
              (mox.XmlBuilder.withNamespace(_pubsubTag, _pubsubOwnerXmlns)
                    ..child(
                      (mox.XmlBuilder(_configureTag)
                            ..attr(_nodeAttr, (node))
                            ..child(form))
                          .build(),
                    ))
                  .build(),
            ],
          ),
          shouldEncrypt: false,
        ),
      );
      final result = await _nodeRequest(node, request);
      if (result == null) {
        logger.fine('PubSub configure failed: null response.');
        return moxlib.Result(mox.UnknownPubSubError());
      }

      if (result.attributes['type'] != _iqResult) {
        final error = mox.getPubSubError(result);
        logger.fine(
          'PubSub configure failed. node=${_safeNodeLabel(node)} '
          'error=${error.runtimeType} '
          'condition=${_stanzaErrorLabel(result)} '
          'missingNode=${error.indicatesMissingNode}.',
        );
        return moxlib.Result(error);
      }

      logger.fine('PubSub configure succeeded. node=${_safeNodeLabel(node)}.');
      success = true;
      return const moxlib.Result(true);
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  String _stanzaErrorLabel(mox.XMLNode stanza) {
    final error = stanza.firstTag('error');
    if (error == null) {
      return 'none';
    }
    final type = error.attributes['type']?.toString().trim();
    final conditions = <String>[];
    for (final child in error.children) {
      if (child.tag == 'text') {
        continue;
      }
      final tag = child.tag.trim();
      if (tag.isNotEmpty) {
        conditions.add(tag);
      }
    }
    final condition = conditions.isEmpty ? 'unknown' : conditions.join(',');
    if (type == null || type.isEmpty) {
      return condition;
    }
    return '$type:$condition';
  }

  Future<String?> resolveSendLastPublishedItemForNode({
    required mox.JID host,
    required String node,
  }) async {
    final key = _SendLastCacheKey(host: host.toString(), node: node);
    if (_sendLastValueCache.containsKey(key)) {
      return _sendLastValueCache[key];
    }
    final inFlight = _sendLastValueInFlight[key];
    if (inFlight != null) {
      return inFlight;
    }
    final future = _resolveSendLastPublishedItemForNode(host: host, node: node);
    _sendLastValueInFlight[key] = future;
    try {
      final value = await future;
      _sendLastValueCache[key] = value;
      return value;
    } finally {
      _sendLastValueInFlight.remove(key);
    }
  }

  Future<mox.AccessModel?> resolveAccessModelForNode({
    required mox.JID host,
    required String node,
  }) async {
    final nodeForm = await _fetchNodeConfigForm(host: host, node: node);
    if (nodeForm == null) return null;
    return resolveAccessModelValue(nodeForm);
  }

  Duration get privateRequestTimeout => itemRequestTimeout;

  Future<mox.XMLNode?> _privateIq(
    mox.JID host,
    mox.Stanza stanza, {
    (String, String, String)? write,
    Duration? timeout,
  }) async {
    final id = const Uuid().v4();
    final response = Completer<mox.XMLNode?>();
    final token = Object();
    if (write != null) _dispatchingPrivateWrites[write] = token;
    _controlReplies[id] = (
      host: host.toString(),
      node: write?.$2,
      itemId: write?.$3,
      response: response,
    );
    Future<void> dispatch() async {
      try {
        await getAttributes().sendStanza(
          mox.StanzaDetails(
            stanza.copyWith(id: id),
            awaitable: false,
            addId: false,
            bypassQueue: true,
            shouldEncrypt: false,
          ),
        );
      } on Exception {
        if (!response.isCompleted) response.complete(null);
      } finally {
        if (identical(_dispatchingPrivateWrites[write], token)) {
          _dispatchingPrivateWrites.remove(write);
        }
      }
    }

    try {
      unawaited(dispatch());
      return await response.future.timeout(
        timeout ?? privateRequestTimeout,
        onTimeout: () => null,
      );
    } finally {
      _controlReplies.remove(id);
    }
  }

  Future<bool> retractPrivateItem(
    mox.JID host,
    String node,
    String itemId,
  ) async {
    if (host != getAttributes().getConnectionSettings().jid.toBare() ||
        itemId.isEmpty ||
        node.isEmpty) {
      return false;
    }
    final session = _privateSession;
    final reply = await _privateIq(
      host,
      mox.Stanza.iq(
        type: 'set',
        to: host.toString(),
        children: [
          mox.XMLNode.xmlns(
            tag: 'pubsub',
            xmlns: mox.pubsubXmlns,
            children: [
              mox.XMLNode(
                tag: _retractTag,
                attributes: {'node': node, 'notify': 'true'},
                children: [
                  mox.XMLNode(tag: _itemTag, attributes: {'id': itemId}),
                ],
              ),
            ],
          ),
        ],
      ),
      write: (host.toString(), node, itemId),
    );
    return session == _privateSession && reply?.attributes['type'] == 'result';
  }

  Future<PrivatePepNodeStatus> privatePepNodeStatus(
    mox.JID host,
    String node,
  ) async {
    final session = _privateSession;
    if (host != getAttributes().getConnectionSettings().jid.toBare()) {
      return PrivatePepNodeStatus.rejected;
    }

    Future<mox.XMLNode?> read(mox.XMLNode child) => _privateIq(
      host,
      mox.Stanza.iq(type: 'get', to: host.toString(), children: [child]),
    );
    PrivatePepNodeStatus failure(mox.XMLNode? iq) {
      final error = iq?.firstTag('error');
      if (iq?.attributes['type'] != 'error' || error == null) {
        return PrivatePepNodeStatus.retryable;
      }
      for (final condition in error.children) {
        if (condition.xmlns != 'urn:ietf:params:xml:ns:xmpp-stanzas' ||
            condition.tag == 'text') {
          continue;
        }
        SafeLogging.traceRefresh('draft privacy error=${condition.tag}');
        if (const {
          'feature-not-implemented',
          'forbidden',
          'not-allowed',
        }.contains(condition.tag)) {
          return PrivatePepNodeStatus.rejected;
        }
      }
      return PrivatePepNodeStatus.retryable;
    }

    final discovery = await read(
      mox.XMLNode.xmlns(tag: 'query', xmlns: mox.discoInfoXmlns),
    );
    if (session != _privateSession) return PrivatePepNodeStatus.retryable;
    SafeLogging.traceRefresh(
      'draft privacy discovery result=${discovery?.attributes['type']}',
    );
    if (discovery?.attributes['type'] != 'result') return failure(discovery);
    final info = discovery!.firstTag('query', xmlns: mox.discoInfoXmlns);
    if (info == null || info.attributes['node'] != null) {
      return PrivatePepNodeStatus.retryable;
    }
    if (!info
            .findTags('identity')
            .any(
              (id) =>
                  id.attributes['category'] == 'pubsub' &&
                  id.attributes['type'] == 'pep',
            ) ||
        !info
            .findTags('feature')
            .any((f) => f.attributes['var'] == mox.pubsubPublishOptionsXmlns)) {
      return PrivatePepNodeStatus.rejected;
    }
    for (final name in ['configure', 'affiliations']) {
      final response = await read(
        mox.XMLNode.xmlns(
          tag: 'pubsub',
          xmlns: mox.pubsubOwnerXmlns,
          children: [
            mox.XMLNode(tag: name, attributes: {'node': node}),
          ],
        ),
      );
      if (session != _privateSession) return PrivatePepNodeStatus.retryable;
      SafeLogging.traceRefresh(
        'draft privacy step=$name type=${response?.attributes['type']} error=${response?.attributes['type'] == 'error' ? mox.getPubSubError(response!).runtimeType : null}',
      );
      if (response?.attributes['type'] != 'result') return failure(response);
      final entries = response!
          .firstTag('pubsub', xmlns: mox.pubsubOwnerXmlns)
          ?.firstTag(name);
      SafeLogging.traceRefresh(
        'draft privacy step=$name container=${entries != null} nodeMatches=${entries?.attributes['node'] == node}',
      );
      if (entries == null || entries.attributes['node'] != node) {
        return PrivatePepNodeStatus.retryable;
      }
      if (name == 'configure') {
        final form = entries.firstTag(_dataFormTag, xmlns: _dataFormXmlns);
        final access = form == null ? null : resolveAccessModelValue(form);
        SafeLogging.traceRefresh('draft privacy access=${access?.name}');
        if (access == null) return PrivatePepNodeStatus.retryable;
        if (access != mox.AccessModel.whitelist) {
          return PrivatePepNodeStatus.rejected;
        }
        continue;
      }
      for (final entry in entries.children) {
        final jid = entry.attributes['jid'];
        final account = jid is String ? validatedBareAddress(jid) : null;
        if (entry.tag != 'affiliation' || account == null) {
          return PrivatePepNodeStatus.retryable;
        }
        if (account == host.toString()) continue;
        final state = entry.attributes['affiliation'];
        if (state != 'none' && state != 'outcast') {
          return PrivatePepNodeStatus.rejected;
        }
      }
    }
    return PrivatePepNodeStatus.ready;
  }

  Future<mox.PubSubError?> publishPrivateItem(
    mox.JID host,
    String node,
    String itemId,
    mox.XMLNode payload, {
    required String maxItems,
    required PrivateItemDisposition Function(mox.XMLNode) reconcile,
    required bool Function() stillCurrent,
  }) async {
    if (host != getAttributes().getConnectionSettings().jid.toBare()) {
      return mox.ItemForbiddenError();
    }
    final key = (host.toString(), node, itemId);
    final session = _privateSession;
    if (!_privatePublications.add(key)) return mox.UnknownPubSubError();
    try {
      final result = await _requestItem(
        host,
        node,
        itemId,
        privateRequest: true,
      );
      if (session != _privateSession || !stillCurrent()) {
        return mox.UnknownPubSubError();
      }
      if (result.isType<mox.PubSubError>()) {
        final error = result.get<mox.PubSubError>();
        if (error is! mox.ItemNotFoundError &&
            error is! mox.NoItemReturnedError) {
          return error;
        }
        final limit = int.tryParse(maxItems);
        if (limit == null) return mox.PreconditionsNotMetError();
        final count = await _readPrivateItemCount(host, node);
        if (session != _privateSession || !stillCurrent() || count == null) {
          return mox.UnknownPubSubError();
        }
        if (count >= limit) return PubSubNodeFullError();
      } else {
        final item = result.get<mox.PubSubItem>();
        if (!item.hasValidOwnerPublisher(host)) return mox.ItemForbiddenError();
        final current = item.payload;
        if (current == null) return mox.MalformedResponseError();
        switch (reconcile(current)) {
          case PrivateItemDisposition.alreadyPublished:
            return null;
          case PrivateItemDisposition.conflict:
            return mox.UnknownPubSubError();
          case PrivateItemDisposition.replace:
            break;
        }
      }
      if (_dispatchingPrivateWrites.containsKey(key) ||
          _hasUnacknowledgedPublish(host, node, itemId)) {
        return mox.UnknownPubSubError();
      }
      final response = await _privateIq(
        host,
        mox.Stanza.iq(
          type: 'set',
          to: host.toString(),
          children: [
            _privatePublication(node, itemId, payload, maxItems: maxItems),
          ],
        ),
        write: key,
      );
      if (response == null || session != _privateSession) {
        return mox.UnknownPubSubError();
      }
      if (response.attributes['type'] == 'error') {
        return mox.getPubSubError(response);
      }
      if (response.attributes['type'] != 'result') {
        return mox.MalformedResponseError();
      }
      if (response.children.isEmpty) return null;
      final pubsub = response.firstTag('pubsub', xmlns: mox.pubsubXmlns);
      final published = pubsub?.firstTag('publish');
      if (response.children.length != 1 ||
          pubsub?.children.length != 1 ||
          published == null ||
          published.attributes['node'] != node ||
          published.children.length != 1 ||
          published.firstTag('item')?.attributes['id'] != itemId) {
        return mox.MalformedResponseError();
      }
      return null;
    } finally {
      _privatePublications.remove(key);
    }
  }

  Future<int?> _readPrivateItemCount(mox.JID host, String node) async {
    int? count;
    final result = await _requestItems(
      host,
      node,
      null,
      privateRequest: true,
      pageRequest: mox.XMLNode.xmlns(
        tag: 'set',
        xmlns: _rsmXmlns,
        children: [mox.XMLNode(tag: 'max', text: '0')],
      ),
      onPage: (page) {
        final rawCount = page?.firstTag('count')?.innerText();
        if (rawCount != null) count = int.tryParse(rawCount);
      },
    );
    if (!result.isType<List<mox.PubSubItem>>() ||
        result.get<List<mox.PubSubItem>>().isNotEmpty ||
        (count != null && count! < 0)) {
      return null;
    }
    return count;
  }

  Future<String?> _resolveSendLastPublishedItemForNode({
    required mox.JID host,
    required String node,
  }) async {
    final nodeForm = await _fetchNodeConfigForm(host: host, node: node);
    if (nodeForm != null) {
      final value = resolveSendLastPublishedItemValue(nodeForm);
      if (value != null) {
        logger.fine(
          'PubSub send_last resolved. node=${_safeNodeLabel(node)} '
          'value=$value.',
        );
      }
      return value;
    }
    final defaultValue = await _nodeRequest(
      node,
      _resolveDefaultSendLastPublishedItem(host),
    );
    if (defaultValue != null) {
      logger.fine(
        'PubSub send_last resolved from default form. '
        'node=${_safeNodeLabel(node)} value=$defaultValue.',
      );
    }
    return defaultValue;
  }

  Future<String?> _resolveDefaultSendLastPublishedItem(mox.JID host) async {
    final cacheKey = host.toString();
    if (_sendLastDefaultCache.containsKey(cacheKey)) {
      return _sendLastDefaultCache[cacheKey];
    }
    final form = await _fetchDefaultNodeConfigForm(host: host);
    if (form == null) {
      return null;
    }
    final value = resolveSendLastPublishedItemValue(form);
    _sendLastDefaultCache[cacheKey] = value;
    return value;
  }

  Future<mox.XMLNode?> _fetchNodeConfigForm({
    required mox.JID host,
    required String node,
  }) async {
    final request = getAttributes().sendStanza(
      mox.StanzaDetails(
        mox.Stanza.iq(
          type: _iqGet,
          to: host.toString(),
          children: [
            (mox.XmlBuilder.withNamespace(_pubsubTag, _pubsubOwnerXmlns)..child(
                  (mox.XmlBuilder(
                    _configureTag,
                  )..attr(_nodeAttr, (node))).build(),
                ))
                .build(),
          ],
        ),
        shouldEncrypt: false,
      ),
    );
    final result = await _nodeRequest(node, request);
    if (result == null) {
      logger.fine(
        'PubSub config form fetch failed: null response. '
        'node=${_safeNodeLabel(node)}.',
      );
      return null;
    }
    if (result.attributes['type'] != _iqResult) {
      final error = mox.getPubSubError(result);
      logger.fine(
        'PubSub config form fetch failed. node=${_safeNodeLabel(node)} '
        'error=${error.runtimeType} missingNode=${error.indicatesMissingNode}.',
      );
      return null;
    }
    final pubsub = result.firstTag(_pubsubTag, xmlns: _pubsubOwnerXmlns);
    final configure = pubsub?.firstTag(_configureTag);
    final form = configure?.firstTag(_dataFormTag, xmlns: _dataFormXmlns);
    if (form == null) {
      logger.fine('PubSub config form missing. node=${_safeNodeLabel(node)}.');
    }
    return form;
  }

  Future<mox.XMLNode?> _fetchDefaultNodeConfigForm({
    required mox.JID host,
  }) async {
    final result = await getAttributes().sendStanza(
      mox.StanzaDetails(
        mox.Stanza.iq(
          type: _iqGet,
          to: host.toString(),
          children: [
            (mox.XmlBuilder.withNamespace(
              _pubsubTag,
              _pubsubOwnerXmlns,
            )..child(mox.XmlBuilder(_defaultTag).build())).build(),
          ],
        ),
        shouldEncrypt: false,
      ),
    );
    if (result == null) {
      logger.fine('PubSub default config form fetch failed: null response.');
      return null;
    }
    if (result.attributes['type'] != _iqResult) {
      final error = mox.getPubSubError(result);
      logger.fine(
        'PubSub default config form fetch failed. error=${error.runtimeType}.',
      );
      return null;
    }
    final pubsub = result.firstTag(_pubsubTag, xmlns: _pubsubOwnerXmlns);
    final defaults = pubsub?.firstTag(_defaultTag);
    final form = defaults?.firstTag(_dataFormTag, xmlns: _dataFormXmlns);
    if (form == null) {
      logger.fine('PubSub default config form missing.');
    }
    return form;
  }

  @override
  Future<moxlib.Result<mox.PubSubError, bool>> setAffiliations(
    mox.JID jid,
    String node,
    Map<String, mox.PubSubAffiliation> affiliations,
  ) async {
    if (affiliations.isEmpty) {
      return const moxlib.Result(true);
    }
    logger.fine(
      'PubSub setAffiliations start. node=${_safeNodeLabel(node)} '
      'count=${affiliations.length}.',
    );
    final affiliationNodes = <mox.XMLNode>[];
    for (final entry in affiliations.entries) {
      final targetJid = entry.key.trim();
      final affiliationValue = entry.value.value.trim();
      if (targetJid.isEmpty || affiliationValue.isEmpty) {
        continue;
      }
      affiliationNodes.add(
        mox.XMLNode(
          tag: _affiliationTag,
          attributes: {_jidAttr: targetJid, _affiliationAttr: affiliationValue},
        ),
      );
    }
    if (affiliationNodes.isEmpty) {
      return const moxlib.Result(true);
    }
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    final affiliationsBuilder = mox.XmlBuilder(_affiliationsTag)
      ..attr(_nodeAttr, (node));
    for (final node in affiliationNodes) {
      affiliationsBuilder.child(node);
    }
    try {
      final result = await attrs.sendStanza(
        mox.StanzaDetails(
          mox.Stanza.iq(
            type: _iqSet,
            to: jid.toString(),
            children: [
              (mox.XmlBuilder.withNamespace(
                _pubsubTag,
                _pubsubOwnerXmlns,
              )..child(affiliationsBuilder.build())).build(),
            ],
          ),
          shouldEncrypt: false,
        ),
      );

      if (result == null) {
        logger.fine('PubSub setAffiliations failed: null response.');
        return moxlib.Result(mox.UnknownPubSubError());
      }

      if (result.attributes['type'] != _iqResult) {
        logger.fine('PubSub setAffiliations failed: error response.');
        return moxlib.Result(mox.getPubSubError(result));
      }

      logger.fine(
        'PubSub setAffiliations succeeded. node=${_safeNodeLabel(node)}.',
      );
      success = true;
      return const moxlib.Result(true);
    } finally {
      if (operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  Future<
    ({
      List<mox.PubSubItem> items,
      String? first,
      String? last,
      mox.PubSubError? error,
    })
  >
  readItemPage(
    mox.JID host,
    String node, {
    required bool backwards,
    required int limit,
    String? cursor,
  }) async {
    mox.XMLNode? page;
    final result =
        await _requestItems(
          host,
          node,
          limit == 1 ? null : limit,
          pageRequest: mox.XMLNode.xmlns(
            tag: 'set',
            xmlns: _rsmXmlns,
            children: [
              mox.XMLNode(tag: 'max', text: '$limit'),
              if (backwards || cursor != null)
                mox.XMLNode(
                  tag: backwards ? 'before' : 'after',
                  text: cursor ?? '',
                ),
            ],
          ),
          onPage: (set) => page = set,
        ).timeout(
          itemRequestTimeout,
          onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
        );
    if (result.isType<mox.PubSubError>()) {
      return (
        items: const <mox.PubSubItem>[],
        first: null,
        last: null,
        error: result.get<mox.PubSubError>(),
      );
    }
    final items = result.get<List<mox.PubSubItem>>();
    final first = page?.firstTag('first')?.innerText();
    final last = page?.firstTag('last')?.innerText();
    if (items.length > limit ||
        (items.isEmpty && (first != null || last != null)) ||
        (page != null &&
            items.isNotEmpty &&
            (first == null ||
                first.isEmpty ||
                last == null ||
                last.isEmpty ||
                (items.length == 1 && first != last) ||
                (cursor != null && (first == cursor || last == cursor))))) {
      return (
        items: const <mox.PubSubItem>[],
        first: null,
        last: null,
        error: mox.MalformedResponseError(),
      );
    }
    return (items: items, first: first, last: last, error: null);
  }

  Future<moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>> _requestItems(
    mox.JID jid,
    String node,
    int? maxItems, {
    Set<String>? itemIds,
    mox.XMLNode? pageRequest,
    void Function(mox.XMLNode?)? onPage,
    bool privateRequest = false,
  }) async {
    final stanza = mox.Stanza.iq(
      type: _iqGet,
      to: jid.toString(),
      children: [
        mox.XMLNode.xmlns(
          tag: _pubsubTag,
          xmlns: mox.pubsubXmlns,
          children: [
            mox.XMLNode(
              tag: _itemsTag,
              attributes: {
                _nodeAttr: node,
                if (maxItems != null) 'max_items': maxItems.toString(),
              },
              children: [
                if (itemIds != null)
                  for (final id in itemIds)
                    mox.XMLNode(tag: _itemTag, attributes: {'id': id}),
              ],
            ),
            ?pageRequest,
          ],
        ),
      ],
    );
    final response = privateRequest
        ? await _privateIq(jid, stanza)
        : await getAttributes().sendStanza(
            mox.StanzaDetails(stanza, shouldEncrypt: false),
          );
    if (response == null) return moxlib.Result(mox.UnknownPubSubError());
    if (response.attributes['type'] != _iqResult) {
      if (pageRequest != null &&
          response
                  .firstTag('error')
                  ?.firstTag(
                    'feature-not-implemented',
                    xmlns: 'urn:ietf:params:xml:ns:xmpp-stanzas',
                  ) !=
              null) {
        return moxlib.Result(UnsupportedItemPaging());
      }
      return moxlib.Result(mox.getPubSubError(response));
    }
    final pubsub = response.firstTag(_pubsubTag, xmlns: mox.pubsubXmlns);
    onPage?.call(pubsub?.firstTag('set', xmlns: _rsmXmlns));
    if (pageRequest != null &&
        pubsub != null &&
        pubsub.children.every(
          (child) => child.tag == 'set' && child.xmlns == _rsmXmlns,
        )) {
      return moxlib.Result(<mox.PubSubItem>[]);
    }
    final containers = response
        .firstTag(_pubsubTag, xmlns: mox.pubsubXmlns)
        ?.findTags(_itemsTag);
    if (containers == null || containers.length != 1) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    final container = containers.single;
    if (container.attributes[_nodeAttr] != node ||
        (container.attributes['xmlns'] != null &&
            container.attributes['xmlns'] != mox.pubsubXmlns)) {
      return moxlib.Result(mox.MalformedResponseError());
    }
    final items = <mox.PubSubItem>[];
    final ids = <String>{};
    for (final item in container.children) {
      final id = item.attributes['id'];
      if (item.tag != _itemTag ||
          id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          (itemIds != null && !itemIds.contains(id)) ||
          (item.attributes['publisher'] != null &&
              item.attributes['publisher'] is! String) ||
          (item.attributes['xmlns'] != null &&
              item.attributes['xmlns'] != mox.pubsubXmlns) ||
          item.children.length > 1) {
        return moxlib.Result(mox.MalformedResponseError());
      }
      items.add(
        mox.PubSubItem(
          id: id,
          node: node,
          payload: item.children.firstOrNull,
          publisher: item.attributes['publisher'] as String?,
        ),
      );
    }
    return moxlib.Result(items);
  }

  Future<moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>> getItemsById(
    mox.JID host,
    String node,
    Set<String> ids, {
    required bool emitOperationEvents,
  }) async {
    if (ids.isEmpty || ids.contains('')) {
      return moxlib.Result(mox.InvalidPayloadError());
    }
    if (ids.length == 1) {
      final result = await getItem(
        host,
        node,
        ids.single,
        emitOperationEvents: emitOperationEvents,
      );
      if (result.isType<mox.PubSubError>()) {
        return moxlib.Result(result.get<mox.PubSubError>());
      }
      return moxlib.Result([result.get<mox.PubSubItem>()]);
    }
    return _getItems(
      host,
      node,
      itemIds: ids,
      emitOperationEvents: emitOperationEvents,
    );
  }

  @override
  Future<moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>> getItems(
    mox.JID jid,
    String node, {
    int? maxItems,
    bool emitOperationEvents = true,
  }) => _getItems(
    jid,
    node,
    maxItems: maxItems,
    emitOperationEvents: emitOperationEvents,
  );

  Future<moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>> _getItems(
    mox.JID jid,
    String node, {
    required bool emitOperationEvents,
    int? maxItems,
    Set<String>? itemIds,
  }) async {
    logger.fine('PubSub getItems start. node=${_safeNodeLabel(node)}.');
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    try {
      final request = _requestItems(jid, node, maxItems, itemIds: itemIds);
      final result = await (node == _calendarSnapshotNode
          ? request.timeout(itemRequestTimeout)
          : _nodeRequest(node, request));
      success = !result.isType<mox.PubSubError>();
      if (!success) {
        logger.fine(
          'PubSub getItems failed. node=${_safeNodeLabel(node)} '
          'error=${result.get<mox.PubSubError>().runtimeType}.',
        );
        return result;
      }
      final items = result.get<List<mox.PubSubItem>>();
      logger.fine(
        'PubSub getItems succeeded. node=${_safeNodeLabel(node)} '
        'count=${items.length}.',
      );
      return result;
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  @override
  Future<moxlib.Result<mox.PubSubError, mox.PubSubItem>> getItem(
    mox.JID jid,
    String node,
    String id, {
    bool emitOperationEvents = true,
  }) async {
    logger.fine('PubSub getItem start. node=${_safeNodeLabel(node)}.');
    final operationKind = _operationKindForNode(node);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    try {
      final result = await _requestItem(jid, node, id);
      success = !result.isType<mox.PubSubError>();
      if (!success) {
        logger.fine(
          'PubSub getItem failed. node=${_safeNodeLabel(node)} '
          'error=${result.get<mox.PubSubError>().runtimeType}.',
        );
      } else {
        logger.fine('PubSub getItem succeeded. node=${_safeNodeLabel(node)}.');
      }
      return result;
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  @override
  Future<String?> createNode(
    mox.JID jid, {
    String? nodeId,
    bool emitOperationEvents = true,
  }) async {
    logger.fine('PubSub createNode start. node=${_safeNodeLabel(nodeId)}.');
    final operationKind = _operationKindForNode(nodeId);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    try {
      final result = await _nodeRequest(
        nodeId,
        super.createNode(jid, nodeId: nodeId),
      );
      success = result != null;
      if (result == null) {
        logger.fine(
          'PubSub createNode failed. node=${_safeNodeLabel(nodeId)}.',
        );
      } else {
        logger.fine(
          'PubSub createNode succeeded. node=${_safeNodeLabel(nodeId)}.',
        );
      }
      return result;
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  @override
  Future<String?> createNodeWithConfig(
    mox.JID jid,
    mox.NodeConfig config, {
    String? nodeId,
    bool emitOperationEvents = true,
  }) async {
    logger.fine(
      'PubSub createNodeWithConfig start. node=${_safeNodeLabel(nodeId)}.',
    );
    final operationKind = _operationKindForNode(nodeId);
    final attrs = getAttributes();
    if (emitOperationEvents && operationKind != null) {
      attrs.sendEvent(_operationStartEvent(operationKind));
    }
    var success = false;
    try {
      final result = await _nodeRequest(
        nodeId,
        super.createNodeWithConfig(jid, config, nodeId: nodeId),
      );
      success = result != null;
      if (result == null) {
        logger.fine(
          'PubSub createNodeWithConfig failed. '
          'node=${_safeNodeLabel(nodeId)}.',
        );
      } else {
        logger.fine(
          'PubSub createNodeWithConfig succeeded. '
          'node=${_safeNodeLabel(nodeId)}.',
        );
      }
      return result;
    } finally {
      if (emitOperationEvents && operationKind != null) {
        attrs.sendEvent(_operationEndEvent(operationKind, isSuccess: success));
      }
    }
  }

  Future<mox.StanzaHandlerData> _onPubSubEvent(
    mox.Stanza message,
    mox.StanzaHandlerData state,
  ) async {
    final event = message.firstTag(_eventTag, xmlns: _pubsubEventXmlns);
    if (event == null) return state;

    final fromRaw = message.from;
    final from = fromRaw == null
        ? getAttributes().getConnectionSettings().jid.toBare()
        : parseJid(fromRaw);
    if (from == null || (fromRaw != null && fromRaw != fromRaw.trim())) {
      logger.warning('Ignoring PubSub event with an invalid sender.');
      return state..done = true;
    }

    final subscription = event.firstTag(_subscriptionTag);
    if (subscription != null) {
      await _handleSubscriptionEvent(
        subscription,
        from,
        delayed:
            message.firstTag('delay', xmlns: 'urn:xmpp:delay') != null ||
            message.firstTag('x', xmlns: 'jabber:x:delay') != null,
      );
    }

    final configuration = event.firstTag(_configurationTag);
    if (configuration != null) {
      _handleConfigurationEvent(configuration, from);
    }

    final items = event.firstTag(_itemsTag);
    if (items != null) {
      final hasItem = items.findTags(_itemTag).isNotEmpty;
      final hasRetract = items.findTags(_retractTag).isNotEmpty;
      if (!hasItem && !hasRetract) {
        final node = items.attributes[_nodeAttr]?.toString().trim();
        if (node != null && node.isNotEmpty) {
          logger.fine(
            'PubSub items refresh event. node=${_safeNodeLabel(node)}.',
          );
          getAttributes().sendEvent(
            PubSubItemsRefreshedEvent(from: from, node: node),
          );
        }
      }
    }

    return state;
  }

  Future<void> _handleSubscriptionEvent(
    mox.XMLNode subscription,
    mox.JID from, {
    required bool delayed,
  }) async {
    final node = subscription.attributes[_nodeAttr]?.toString().trim();
    if (node == null || node.isEmpty || node == _draftsNode) return;

    final subscriberJid = subscription.attributes[_jidAttr]?.toString();
    final owner = getAttributes().getConnectionSettings().jid.toBare();
    final state = mox.SubscriptionState.fromString(
      subscription.attributes[_subscriptionAttr]?.toString(),
    );
    final scope = (host: from, node: node, owner: owner);
    if (state == null ||
        parseJid(subscriberJid) != owner ||
        (from != owner &&
            !_subscriptionAttempts.containsKey(scope) &&
            !_subscriptionCache.containsKey(scope) &&
            !_needsSubscriptionRead(scope))) {
      return;
    }
    final subId = subscription.attributes[_subIdAttr]?.toString();
    final info = mox.SubscriptionInfo(
      jid: owner.toString(),
      node: node,
      state: state,
      subId: subId,
    );
    final events = _subscriptionAttempts[scope]?.events;
    if (!delayed && events != null) {
      events
        ..remove(subId)
        ..[subId] = info;
    }
    if (delayed || (subId == null && _hasNamedSubscription(scope))) {
      if (delayed && events != null) return;
      unawaited(_verifySubscriptions(scope, notify: true));
      return;
    }
    final check = _subscriptionChecks[scope];
    if (check != null) check.revision++;
    final confirmsRemoval =
        state == mox.SubscriptionState.none &&
        (subId == null ||
            _subscriptionCache[scope]?.containsKey(subId) == true);
    _recordSubscription(scope, info);
    if (confirmsRemoval && !_subscriptionCache.containsKey(scope)) {
      _unverifiedRemovals.remove(scope);
    }
    _notifySubscription(from, _subscriptionState(scope));
  }

  bool _hasNamedSubscription(_SubscriptionScope scope) =>
      _subscriptionCache[scope]?.keys.any((id) => id != null) == true;

  void _notifySubscription(mox.JID from, mox.SubscriptionInfo info) {
    getAttributes().sendEvent(
      PubSubSubscriptionChangedEvent(
        from: from,
        node: info.node,
        subscriberJid: info.jid,
        state: info.state,
        subId: info.subId,
      ),
    );
    logger.fine(
      'PubSub subscription event. node=${_safeNodeLabel(info.node)} '
      'state=${info.state.value}.',
    );
  }

  void _handleConfigurationEvent(mox.XMLNode configuration, mox.JID from) {
    final node = configuration.attributes[_nodeAttr]?.toString().trim();
    if (node == null || node.isEmpty) return;

    final form = configuration.firstTag(_dataFormTag, xmlns: _dataFormXmlns);

    getAttributes().sendEvent(
      PubSubSubscriptionConfigChangedEvent(
        from: from,
        node: node,
        dataForm: form,
      ),
    );
    logger.fine('PubSub configuration event. node=${_safeNodeLabel(node)}.');
  }

  void _recordSubscription(
    _SubscriptionScope scope,
    mox.SubscriptionInfo info,
  ) {
    final entries = {...?_subscriptionCache[scope]};
    if (info.state == mox.SubscriptionState.none) {
      entries.remove(info.subId);
    } else {
      entries[info.subId] = (info: info, revision: Object());
    }
    _replaceSubscriptions(scope, entries);
  }

  _CachedSubscription _verifiedSubscription(
    _SubscriptionScope scope,
    mox.SubscriptionInfo info,
  ) {
    final previous = _subscriptionCache[scope]?[info.subId];
    return (
      info: info,
      revision: previous != null && previous.info.state == info.state
          ? previous.revision
          : Object(),
    );
  }

  void _replaceSubscriptions(
    _SubscriptionScope scope,
    Map<String?, _CachedSubscription> entries,
  ) {
    if (entries.isEmpty) {
      _subscriptionCache.remove(scope);
    } else {
      _subscriptionCache[scope] = entries;
    }
    if (scope.host == scope.owner) {
      subscriptionManager.removeSubscription(
        scope.owner.toString(),
        scope.node,
      );
      for (final entry in entries.values) {
        subscriptionManager.addSubscription(entry.info);
      }
    }
  }

  Future<void> disposeSupport() async {
    _cancelControlReplies();
    if (!_supportController.isClosed) {
      await _supportController.close();
    }
  }
}

typedef _SubscriptionScope = ({mox.JID host, String node, mox.JID owner});
typedef _CachedSubscription = ({mox.SubscriptionInfo info, Object revision});
typedef _SubscriptionListResult =
    moxlib.Result<mox.PubSubError, Map<String?, mox.SubscriptionInfo>>;

final class _SubscriptionCheck {
  final result = Completer<_SubscriptionListResult?>();
  int revision = 0;
  bool notify = false;
}

final class _SubscribeAttempt {
  final result =
      Completer<moxlib.Result<mox.PubSubError, mox.SubscriptionInfo>>();
  Map<String?, mox.SubscriptionInfo>? events;
}

final class UnsupportedItemPaging extends mox.PubSubError {
  @override
  String get message => 'The service does not support item paging.';
}

final class PubSubNodeFullError extends mox.PubSubError {
  @override
  String get message => 'The PubSub node is full.';
}

final class SubscriptionRetrievalUnsupported extends mox.PubSubError {
  @override
  String get message =>
      'The service does not support retrieving subscriptions.';
  @override
  String get recoverySuggestion =>
      'Wait for a subscription notification or reconnect to check the service again.';
}

final class _SendLastCacheKey {
  const _SendLastCacheKey({required this.host, required this.node});

  final String host;
  final String node;

  @override
  bool operator ==(Object other) =>
      other is _SendLastCacheKey && other.host == host && other.node == node;

  @override
  int get hashCode => Object.hash(host, node);
}
