// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:collection';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_node_session.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_error_extensions.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_events.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_forms.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:moxlib/moxlib.dart' as moxlib;

abstract class PepItemPubSubNodeManager<TPayload> extends mox.XmppManagerBase
    implements PubSubHubEventDelegate {
  PepItemPubSubNodeManager(super.managerId);

  static const String publishModelPublishers = 'publishers';
  static const bool notifyEnabled = true;
  static const bool deliverNotificationsEnabled = true;
  static const bool deliverPayloadsEnabled = true;
  static const bool persistItemsEnabled = true;
  static const bool presenceBasedDeliveryDisabled = false;

  final Map<String, TPayload> cache = <String, TPayload>{};
  final PubSubNodeSession nodeSession = PubSubNodeSession();
  mox.AccessModel accessModel = mox.AccessModel.whitelist;

  String get nodeId;
  String get maxItemsValue;
  String get defaultMaxItemsValue;
  Duration get ensureNodeBackoff;
  String get bootstrapOperationName;
  String get refreshOperationName;
  XmppOperationKind? get operationKind;
  SyncRateLimiter get rateLimiter;
  String? get sendLastPublishedItemValue => null;

  List<mox.AccessModel> get candidateAccessModels => const <mox.AccessModel>[
    mox.AccessModel.whitelist,
    mox.AccessModel.authorize,
  ];

  bool get allowReadableNodeFallback => true;
  bool get publishAutoCreate => false;
  bool get treatMissingNodeAsEmptySnapshot => false;
  bool get rebuildNodeOnPurge => true;
  bool get refreshOnRetractionEvent => false;
  bool get emitRetractionsOnClear => true;
  bool get emitRetractionsFromCompleteSnapshot => true;
  bool get receivesNotifications => true;
  bool get fetchInventoryFirst => false;
  bool get verifyPagedHistoryWithInventory => false;
  bool get fetchMissingItems => false;
  bool get failOnUnparsedItems => false;

  int get maxConcurrentItemRequests => 4;
  int get itemsPerRequest => 1;
  int get historyPageSize => 5;

  (int, int)? _snapshotCoverage;
  bool coversStream(int stream) =>
      nodeSession.configurationConfirmed &&
      nodeSession.subscriptionReady &&
      _snapshotCoverage == (stream, nodeSession.subscriptionRevision);
  void invalidateCoverage() => _snapshotCoverage = null;

  void recordCoverage(int stream, int revision) {
    if (nodeSession.configurationConfirmed &&
        nodeSession.subscriptionReady &&
        revision == nodeSession.subscriptionRevision) {
      _snapshotCoverage = (stream, revision);
    }
  }

  _PubSubPagePosition? _historyPage;
  final _unappliedPages =
      <bool, ({List<TPayload> items, bool isSuccess, bool isComplete})>{};
  bool get hasOlderItems =>
      _unappliedPages.isNotEmpty || (_historyPage?.hasMore ?? true);

  bool historyExhaustedFor(int epoch) =>
      _historyPage?.epoch == epoch &&
      _historyPage?.hasMore == false &&
      !_unappliedPages.containsKey(true);

  void invalidateHistory() {
    _historyPage = null;
    _unappliedPages.clear();
  }

  void acknowledgePage(List<TPayload> items) {
    _unappliedPages.removeWhere((_, page) => identical(page.items, items));
  }

  Future<({List<TPayload> items, bool isSuccess, bool isComplete})>
  readRecentPage({
    required bool older,
    required int epoch,
    bool restartIfExhausted = false,
    Duration? readTimeout,
    bool Function(String)? includeItemId,
  }) async {
    if (older && restartIfExhausted && historyExhaustedFor(epoch)) {
      _historyPage = _PubSubPagePosition(epoch);
    }
    final previous = _historyPage;
    if (previous?.epoch != epoch) _unappliedPages.clear();
    final pending = _unappliedPages[older];
    if (pending != null && previous != null) {
      final refreshed = await _readPage(
        previous,
        older: older,
        retryIds: pending.items.map(itemIdOf),
        readTimeout: readTimeout,
      );
      if (refreshed.isSuccess && _historyPage?.epoch == epoch) {
        _unappliedPages[older] = refreshed;
      }
      return refreshed;
    }
    final page = older && previous != null && previous.epoch == epoch
        ? previous
        : _PubSubPagePosition(epoch);
    if (previous == null || previous.epoch != epoch) _historyPage = page;
    final result = await _readPage(
      page,
      older: older,
      readTimeout: readTimeout,
      includeItemId: includeItemId,
    );
    if (result.isSuccess &&
        _historyPage?.epoch == epoch &&
        (older ||
            previous == null ||
            previous.epoch != epoch ||
            previous.headId != page.headId ||
            page.headId == null)) {
      _historyPage = page;
    }
    if (_historyPage?.epoch == epoch && result.items.isNotEmpty) {
      _unappliedPages[older] = result;
    }
    return result;
  }

  Future<({List<TPayload> items, bool isSuccess, bool isComplete})> _readPage(
    _PubSubPagePosition position, {
    required bool older,
    Iterable<String>? retryIds,
    required Duration? readTimeout,
    bool Function(String)? includeItemId,
  }) async {
    final pubsub = getAttributes().getManagerById<PubSubManager>(
      mox.pubsubManager,
    );
    final host = getAttributes().getConnectionSettings().jid.toBare();
    final imported = <TPayload>[];
    final failed = (items: imported, isSuccess: false, isComplete: false);
    final success = (items: imported, isSuccess: true, isComplete: false);
    if (pubsub == null) {
      _traceSync('read-page', 'manager-unavailable');
      return failed;
    }
    final readTimer = readTimeout == null ? null : (Stopwatch()..start());
    Duration remainingReadTime() {
      if (readTimeout == null) return PubSubManager.itemRequestTimeout;
      final remaining = readTimeout - readTimer!.elapsed;
      return remaining.isNegative ? Duration.zero : remaining;
    }

    Future<moxlib.Result<mox.PubSubError, mox.PubSubItem>> readItem(String id) {
      final timeout = remainingReadTime();
      if (timeout == Duration.zero) {
        return Future.value(moxlib.Result(mox.UnknownPubSubError()));
      }
      return pubsub
          .getItem(host, nodeId, id, emitOperationEvents: false)
          .timeout(
            timeout,
            onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
          );
    }

    Future<bool> accept(mox.PubSubItem item) async {
      if (item.node != nodeId || !item.hasValidOwnerPublisher(host)) {
        _traceSync('validate-item', 'unexpected-node-or-publisher');
        return false;
      }
      var payload = item.payload;
      if (payload == null) {
        final read = await readItem(item.id);
        if (read.isType<mox.PubSubError>()) {
          _traceSync('read-payload', read.get<mox.PubSubError>().runtimeType);
          return false;
        }
        final fetched = read.get<mox.PubSubItem>();
        if (fetched.id != item.id ||
            fetched.node != nodeId ||
            !fetched.hasValidOwnerPublisher(host)) {
          _traceSync('validate-item', 'unexpected-item-identity');
          return false;
        }
        payload = fetched.payload;
      }
      if (payload == null) {
        _traceSync('validate-item', 'missing-payload');
        return false;
      }
      final parsed = await parsePayload(payload, itemId: item.id);
      if (parsed != null) {
        recordPageItem(item.id, supported: true);
        imported.add(parsed);
        return true;
      }
      if (!ignoreUnparsedPayload(payload, itemId: item.id)) {
        _traceSync('validate-item', 'rejected-payload');
        return false;
      }
      recordPageItem(item.id, supported: false);
      return true;
    }

    Future<bool> readByIds(Queue<String> ids, int limit) async {
      while (limit > 0 && ids.isNotEmpty) {
        final requested = ids
            .take(limit)
            .take(maxConcurrentItemRequests)
            .toList();
        final reads = await Future.wait(requested.map(readItem));
        for (var index = 0; index < reads.length; index++) {
          final read = reads[index];
          if (read.isType<mox.PubSubError>()) {
            final error = read.get<mox.PubSubError>();
            if (error is! mox.ItemNotFoundError &&
                error is! mox.NoItemReturnedError) {
              _traceSync('read-item', error.runtimeType);
              return false;
            }
          } else {
            final item = read.get<mox.PubSubItem>();
            if (item.id != requested[index] || !await accept(item)) {
              return false;
            }
          }
          ids.removeFirst();
        }
        limit -= requested.length;
      }
      return true;
    }

    if (retryIds != null) {
      final ids = Queue.of(retryIds);
      if (!await readByIds(ids, ids.length)) {
        imported.clear();
        return failed;
      }
      return success;
    }
    if (!position.hasMore) return success;
    var remaining = historyPageSize;
    if (!older) {
      final recent = await pubsub
          .getItems(host, nodeId, maxItems: 1, emitOperationEvents: false)
          .timeout(
            PubSubManager.itemRequestTimeout,
            onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
          );
      if (recent.isType<mox.PubSubError>()) {
        final error = recent.get<mox.PubSubError>();
        if (error is! mox.ItemNotFoundError) {
          _traceSync('read-latest', error.runtimeType);
          return failed;
        }
        position.hasMore = false;
        return success;
      }
      final items = recent.get<List<mox.PubSubItem>>();
      if (items.isEmpty) {
        position.hasMore = false;
        return success;
      }
      if (items.length != 1) {
        _traceSync('read-latest', 'unexpected-item-count');
        return failed;
      }
      if (!await accept(items.single)) return failed;
      position.headId = items.single.id;
      position.seenItemIds.add(items.single.id);
      remaining--;
      final paging = await pubsub.supportsItemPaging(host, position.epoch);
      SafeLogging.traceRefresh('recent $nodeId paging=$paging');
      if (paging) {
        for (final backwards in [false, true]) {
          final edge = await pubsub.readSingleItemPage(
            host,
            nodeId,
            backwards: backwards,
          );
          if (edge.item?.id == items.single.id && edge.cursor != null) {
            position.cursor = edge.cursor;
            position.seenCursors.add(edge.cursor!);
            position.backwards = backwards;
            break;
          }
        }
      }
      if (position.cursor == null && !verifyPagedHistoryWithInventory) {
        return success;
      }
    }

    while (remaining > 0 && position.cursor != null) {
      final timeout = remainingReadTime();
      if (timeout == Duration.zero) return failed;
      final page = await pubsub
          .readSingleItemPage(
            host,
            nodeId,
            backwards: position.backwards,
            cursor: position.cursor,
          )
          .timeout(
            timeout,
            onTimeout: () =>
                (item: null, cursor: null, error: mox.UnknownPubSubError()),
          );
      final item = page.item;
      final error = page.error;
      if (error != null) {
        _traceSync('read-page', error.runtimeType);
        if (error is mox.ItemNotFoundError ||
            error is mox.MalformedResponseError) {
          position.cursor = null;
          if (verifyPagedHistoryWithInventory) break;
        }
        return failed;
      }
      if (item == null) {
        position.cursor = null;
        if (verifyPagedHistoryWithInventory) break;
        position.hasMore = false;
        return success;
      }
      if ((verifyPagedHistoryWithInventory &&
              position.seenItemIds.contains(item.id)) ||
          !position.seenCursors.add(page.cursor!)) {
        position.cursor = null;
        if (verifyPagedHistoryWithInventory) break;
        return failed;
      }
      if (!await accept(item)) {
        position.seenCursors.remove(page.cursor);
        return failed;
      }
      position.seenItemIds.add(item.id);
      position.cursor = page.cursor;
      remaining--;
    }
    if (remaining > 0 && position.cursor == null) {
      final ids = position.remainingIds;
      if (ids.isEmpty) {
        final timeout = remainingReadTime();
        if (timeout == Duration.zero) return failed;
        final inventory = await pubsub
            .readIdentifierPage(
              host,
              node: nodeId,
              after: position.inventoryCursor,
              limit: verifyPagedHistoryWithInventory
                  ? PubSubManager.itemInventoryPageSize
                  : remaining,
            )
            .timeout(
              timeout,
              onTimeout: () => (
                ids: const <String>[],
                next: null,
                error: mox.UnknownPubSubError(),
              ),
            );
        if (inventory.error case final error?) {
          if (treatMissingNodeAsEmptySnapshot &&
              error is mox.ItemNotFoundError) {
            position.hasMore = false;
            return success;
          }
          _traceSync('read-inventory', error.runtimeType);
          return failed;
        }
        if (inventory.next != null &&
            !position.seenInventoryCursors.add(inventory.next!)) {
          return failed;
        }
        position.inventoryCursor = inventory.next;
        ids.addAll(
          inventory.ids.where(
            (id) =>
                position.seenItemIds.add(id) &&
                (includeItemId?.call(id) ?? true),
          ),
        );
      }
      if (!await readByIds(ids, remaining)) return failed;
      position.hasMore = ids.isNotEmpty || position.inventoryCursor != null;
    }
    return success;
  }

  void recordPageItem(String id, {required bool supported}) {}

  void _traceSync(String step, Object outcome) {
    if (SafeLogging.refreshDiagnosticsEnabled) {
      SafeLogging.traceRefresh(
        'pubsub node=$nodeId step=$step outcome=$outcome',
      );
    }
  }

  FutureOr<TPayload?> parsePayload(mox.XMLNode payload, {String? itemId});
  bool ignoreUnparsedPayload(mox.XMLNode payload, {String? itemId}) => false;
  String itemIdOf(TPayload payload);
  FutureOr<mox.XMLNode> payloadToXml(TPayload payload);
  void emitUpdatePayload(TPayload payload);
  void emitRetractionId(String itemId);

  void emitRetraction(String itemId, {TPayload? previous}) {
    emitRetractionId(itemId);
  }

  TPayload? mergeIncomingNotification(TPayload incoming, {TPayload? cached}) =>
      incoming;

  TPayload mergeRefreshedItem(TPayload incoming, {TPayload? cached}) =>
      incoming;

  XmppPubSubOperation get syncOperation => XmppPubSubOperation(
    nodeId,
    operationKind ?? XmppOperationKind.pubSubFetch,
  );

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<void> close() async {}

  @override
  bool handlesPubSubEvent(mox.XmppEvent event) {
    if (!receivesNotifications) return false;
    final host = _selfPepHost();
    if (host == null) {
      return false;
    }
    return switch (event) {
      mox.PubSubNotificationEvent(:final item) =>
        item.node == nodeId && event.isFromPepOwner(host),
      mox.PubSubItemsRetractedEvent(:final node) =>
        node == nodeId && event.isFromPepOwner(host),
      PubSubItemsRefreshedEvent(:final node, :final from) =>
        node == nodeId && from == host,
      PubSubSubscriptionChangedEvent(
        :final node,
        :final from,
        :final subscriberJid,
      ) =>
        node == nodeId &&
            from == host &&
            _matchesSubscriberHost(subscriberJid: subscriberJid, host: host),
      mox.PubSubNodeDeletedEvent(:final node, :final from) =>
        node == nodeId && isOwnPepEventOrigin(from, host),
      mox.PubSubNodePurgedEvent(:final node, :final from) =>
        node == nodeId && isOwnPepEventOrigin(from, host),
      _ => false,
    };
  }

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (!receivesNotifications) return;
    if (event is mox.PubSubNotificationEvent) {
      fireAndForget(() => _handleNotification(event));
      return;
    }
    if (event is mox.PubSubItemsRetractedEvent) {
      fireAndForget(() => _handleRetractions(event));
      return;
    }
    if (event is PubSubItemsRefreshedEvent) {
      fireAndForget(() => _handleRefreshEvent(event));
      return;
    }
    if (event is PubSubSubscriptionChangedEvent) {
      fireAndForget(() => _handleSubscriptionChanged(event));
      return;
    }
    if (event is mox.PubSubNodeDeletedEvent) {
      fireAndForget(() => _handleNodeDeleted(event));
      return;
    }
    if (event is mox.PubSubNodePurgedEvent) {
      fireAndForget(() => _handleNodePurged(event));
      return;
    }
    return super.onXmppEvent(event);
  }

  Future<void> ensureNode({bool emitOperationEvents = true}) async {
    final pubsub = _pubSub();
    final host = _selfPepHost();
    if (pubsub == null || host == null || nodeSession.nodeReady) {
      return;
    }
    final activeEnsure = nodeSession.activeEnsure;
    if (activeEnsure != null) {
      await activeEnsure;
      XmppBootstrapActivity.current?.recordReadiness(
        syncOperation,
        nodeSession.nodeReady,
      );
      return;
    }
    if (!nodeSession.shouldAttemptEnsure(ensureNodeBackoff)) {
      XmppBootstrapActivity.current?.recordReadiness(
        syncOperation,
        nodeSession.nodeReady,
      );
      return;
    }

    final completer = nodeSession.beginEnsure();
    try {
      await syncOperation.run(
        visible: emitOperationEvents,
        emit: getAttributes().sendEvent,
        succeeded: (ready) => ready,
        action: () async {
          final sendLastPublishedItem =
              sendLastPublishedItemValue ??
              await _resolveSendLastPublishedItem(pubsub, host);
          final configs = <mox.AccessModel, AxiPubSubNodeConfig>{
            for (final candidate in candidateAccessModels)
              candidate: _nodeConfig(
                candidate,
                sendLastPublishedItem: sendLastPublishedItem,
              ),
          };
          final errors = <mox.AccessModel, mox.PubSubError>{};
          for (final candidate in candidateAccessModels) {
            final error = await _configureNodeWithFallback(
              pubsub,
              host,
              nodeId,
              configs[candidate]!,
              emitOperationEvents: false,
            );
            if (error == null) {
              _setAccessModel(candidate);
              return true;
            }
            _traceSync('configure-node', error.runtimeType);
            errors[candidate] = error;
          }
          final shouldCreateNode = errors.values.any(
            (error) => error.indicatesMissingNode,
          );
          if (!shouldCreateNode) {
            if (allowReadableNodeFallback &&
                await canReadExistingNode(
                  pubsub,
                  host,
                  emitOperationEvents: false,
                )) {
              nodeSession.markNodeUsableWithoutConfig();
              return true;
            }
            return false;
          }

          for (final candidate in candidateAccessModels) {
            try {
              await pubsub.createNodeWithConfig(
                host,
                configs[candidate]!.toNodeConfig(),
                nodeId: nodeId,
                emitOperationEvents: false,
              );
              final appliedError = await _configureNodeWithFallback(
                pubsub,
                host,
                nodeId,
                configs[candidate]!,
                emitOperationEvents: false,
              );
              if (appliedError == null) {
                _setAccessModel(candidate);
                return true;
              }
            } on Exception catch (error) {
              _traceSync('create-node', error.runtimeType);
              // ignore and retry below
            }
          }

          try {
            await pubsub.createNode(
              host,
              nodeId: nodeId,
              emitOperationEvents: false,
            );
          } on Exception catch (error) {
            _traceSync('create-node', error.runtimeType);
            return false;
          }
          for (final candidate in candidateAccessModels) {
            final appliedError = await _configureNodeWithFallback(
              pubsub,
              host,
              nodeId,
              configs[candidate]!,
              emitOperationEvents: false,
            );
            if (appliedError == null) {
              _setAccessModel(candidate);
              return true;
            }
          }
          return false;
        },
      );
    } finally {
      nodeSession.completeEnsure(completer);
      if (nodeSession.takePendingRetry()) {
        fireAndForget(_bootstrap, operationName: bootstrapOperationName);
      }
    }
  }

  Future<void> subscribe({bool emitOperationEvents = true}) async {
    if (!receivesNotifications) return;
    final pubsub = _pubSub();
    final host = _selfPepHost();
    if (pubsub == null || host == null || nodeSession.subscriptionReady) {
      return;
    }
    final operation = syncOperation;
    final activity = XmppBootstrapActivity.current;
    final activeSubscribe = nodeSession.activeSubscribe;
    if (activeSubscribe != null) {
      await activeSubscribe;
      activity?.recordReadiness(operation, nodeSession.subscriptionReady);
      return;
    }
    final completer = nodeSession.beginSubscribe();
    try {
      await operation.run(
        visible:
            emitOperationEvents &&
            (activity?.groups(operation) == true ||
                nodeSession.subscriptionState == mox.SubscriptionState.none ||
                XmppManualRefreshReport.current != null),
        emit: getAttributes().sendEvent,
        succeeded: (ready) => ready,
        action: () async {
          if (nodeSession.subscriptionState != mox.SubscriptionState.none) {
            final revision = nodeSession.subscriptionRevision;
            final current = await pubsub.readOwnSubscriptionState(host, nodeId);
            if (revision == nodeSession.subscriptionRevision) {
              if (current == null) {
                _traceSync('read-subscription', 'missing-subscription-state');
                return false;
              }
              nodeSession.subscriptionState = current;
            }
            if (nodeSession.subscriptionState != mox.SubscriptionState.none) {
              return nodeSession.subscriptionReady;
            }
          }
          final revision = nodeSession.subscriptionRevision;
          final result = await pubsub.subscribe(
            host,
            nodeId,
            emitOperationEvents: false,
          );
          if (result.isType<mox.PubSubError>()) {
            _traceSync('subscribe', result.get<mox.PubSubError>().runtimeType);
            return false;
          }
          if (revision != nodeSession.subscriptionRevision) {
            return nodeSession.subscriptionReady;
          }
          nodeSession.subscriptionState = result
              .get<mox.SubscriptionInfo>()
              .state;
          _traceSync('subscribe', nodeSession.subscriptionState.name);
          return nodeSession.subscriptionReady;
        },
      );
    } finally {
      nodeSession.finishSubscribe(completer);
    }
  }

  Future<({List<TPayload> items, bool isSuccess, bool isComplete})>
  fetchAllWithStatus({bool emitOperationEvents = true}) => syncOperation.run(
    visible: emitOperationEvents,
    emit: getAttributes().sendEvent,
    action: fetchSnapshot,
    succeeded: (snapshot) => snapshot.isSuccess,
  );

  Future<({List<TPayload> items, bool isSuccess, bool isComplete})>
  fetchSnapshot() =>
      readItemSnapshot(emitOperationEvents: false, parseItem: parsePayload);

  Future<({bool success, TPayload? item})> readItem(
    String id, {
    bool emitOperationEvents = true,
  }) => syncOperation.run(
    visible: emitOperationEvents,
    emit: getAttributes().sendEvent,
    action: () => _readItem(id),
    succeeded: (read) => read.success,
  );

  Future<({bool success, TPayload? item})> readLatestItem({
    required Duration timeout,
    String? expectedItemId,
  }) async {
    final pubsub = _pubSub();
    final host = _selfPepHost();
    const failed = (success: false, item: null);
    if (pubsub == null || host == null) return failed;
    final elapsed = Stopwatch()..start();
    final response = await pubsub
        .getItems(host, nodeId, maxItems: 1, emitOperationEvents: false)
        .timeout(
          timeout,
          onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
        );
    if (response.isType<mox.PubSubError>()) {
      final error = response.get<mox.PubSubError>();
      _traceSync('read-latest', error.runtimeType);
      if (treatMissingNodeAsEmptySnapshot && error.indicatesMissingNode) {
        return (success: true, item: null);
      }
      return failed;
    }
    final items = response.get<List<mox.PubSubItem>>();
    if (items.isEmpty) return (success: true, item: null);
    if (items.length != 1) return failed;
    final item = items.single;
    final payload = item.payload;
    if (item.id.trim().isEmpty ||
        (expectedItemId != null && item.id != expectedItemId) ||
        item.node != nodeId ||
        !item.hasValidOwnerPublisher(host)) {
      return failed;
    }
    if (payload == null) {
      final remaining = timeout - elapsed.elapsed;
      if (remaining <= Duration.zero) return failed;
      return _readItem(item.id, timeout: remaining);
    }
    final parsed = await parsePayload(payload, itemId: item.id);
    return (success: parsed != null, item: parsed);
  }

  Future<({bool success, TPayload? item})> _readItem(
    String id, {
    Duration timeout = PubSubManager.itemRequestTimeout,
  }) async {
    final pubsub = _pubSub();
    final host = _selfPepHost();
    if (pubsub == null || host == null) return (success: false, item: null);
    final result = await pubsub
        .getItem(host, nodeId, id, emitOperationEvents: false)
        .timeout(
          timeout,
          onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
        );
    if (result.isType<mox.PubSubError>()) {
      final error = result.get<mox.PubSubError>();
      _traceSync('read-item', error.runtimeType);
      return (
        success:
            error is mox.ItemNotFoundError || error is mox.NoItemReturnedError,
        item: null,
      );
    }
    final item = result.get<mox.PubSubItem>();
    if (item.id != id ||
        item.node != nodeId ||
        !item.hasValidOwnerPublisher(host) ||
        item.payload == null) {
      _traceSync('validate-item', 'invalid-item-envelope');
      return (success: false, item: null);
    }
    final parsed = await parsePayload(item.payload!, itemId: id);
    if (parsed == null) _traceSync('validate-item', 'rejected-payload');
    return (success: parsed != null, item: parsed);
  }

  Future<({List<TPayload> items, bool isSuccess, bool isComplete})>
  readItemSnapshot({
    required bool emitOperationEvents,
    required FutureOr<TPayload?> Function(mox.XMLNode, {String? itemId})
    parseItem,
    bool clearCacheOnMissingNode = true,
    void Function(Set<String> rejectedIds)? onVerifiedInventory,
    Future<Map<String, TPayload>> Function(Set<String> ids)? recoverRejected,
    bool Function(String)? includeItemId,
  }) async {
    final pubsub = _pubSub();
    final host = _selfPepHost();
    if (pubsub == null || host == null) {
      return (items: <TPayload>[], isSuccess: false, isComplete: false);
    }

    final retention = _resolveFetchLimit();
    final fetchLimit = retention == null || retention > 32 ? 32 : retention;
    if (fetchLimit <= 0) {
      return (items: <TPayload>[], isSuccess: true, isComplete: true);
    }

    final timer = SafeLogging.refreshDiagnosticsEnabled
        ? (Stopwatch()..start())
        : null;
    final result = await _fetchItems(
      pubsub,
      host,
      maxItems: fetchLimit,
      emitOperationEvents: emitOperationEvents,
      includeItemId: includeItemId,
    );
    if (result.error != null && result.items.isEmpty) {
      if (result.nodeMissing && treatMissingNodeAsEmptySnapshot) {
        if (clearCacheOnMissingNode) cache.clear();
        return (items: <TPayload>[], isSuccess: true, isComplete: true);
      }
      return (items: <TPayload>[], isSuccess: false, isComplete: false);
    }

    final fetchMs = timer?.elapsedMilliseconds;
    timer?.reset();
    final items = result.items;
    final rejectedIds = <String>{};
    final invalidPayloadIds = <String>{};
    final parsed = <TPayload>[];
    for (final item in items) {
      final payload = item.payload;
      if (payload == null ||
          item.node != nodeId ||
          !item.hasValidOwnerPublisher(host)) {
        rejectedIds.add(item.id);
        SafeLogging.traceRefresh(
          'snapshot $nodeId rejected item envelope '
          'hasPayload=${payload != null} nodeMatches=${item.node == nodeId} '
          'ownerMatches=${item.hasValidOwnerPublisher(host)}',
        );
        continue;
      }
      final parsedPayload = await parseItem(payload, itemId: item.id);
      if (parsedPayload == null) {
        if (!ignoreUnparsedPayload(payload, itemId: item.id)) {
          rejectedIds.add(item.id);
          invalidPayloadIds.add(item.id);
        }
        continue;
      }
      parsed.add(parsedPayload);
    }
    if (recoverRejected != null &&
        result.isComplete &&
        invalidPayloadIds.isNotEmpty) {
      final recovered = await recoverRejected(invalidPayloadIds);
      rejectedIds.removeAll(recovered.keys);
      parsed.addAll(recovered.values);
    }
    final hadParseFailure = rejectedIds.isNotEmpty;
    if (onVerifiedInventory != null && result.isComplete) {
      onVerifiedInventory(Set.unmodifiable(rejectedIds));
    }

    SafeLogging.traceRefresh(
      'snapshot $nodeId count=${parsed.length} parseFailure=$hadParseFailure '
      'complete=${result.isComplete} error=${result.error.runtimeType} '
      'fetchMs=$fetchMs parseMs=${timer?.elapsedMilliseconds}',
    );
    return (
      items: List<TPayload>.unmodifiable(parsed),
      isSuccess:
          result.error == null && (!failOnUnparsedItems || !hadParseFailure),
      isComplete: result.error == null && !hadParseFailure && result.isComplete,
    );
  }

  Future<
    ({
      List<mox.PubSubItem> items,
      bool isComplete,
      bool nodeMissing,
      mox.PubSubError? error,
    })
  >
  _fetchItems(
    PubSubManager pubsub,
    mox.JID host, {
    required int? maxItems,
    required bool emitOperationEvents,
    required bool Function(String)? includeItemId,
  }) async {
    final items = <mox.PubSubItem>[];
    if (!fetchInventoryFirst && includeItemId == null) {
      final request = pubsub.getItems(
        host,
        nodeId,
        maxItems: maxItems,
        emitOperationEvents: emitOperationEvents,
      );
      final result = await request.timeout(
        PubSubManager.itemRequestTimeout,
        onTimeout: () => moxlib.Result(mox.UnknownPubSubError()),
      );
      if (result.isType<mox.PubSubError>()) {
        final error = result.get<mox.PubSubError>();
        return (
          items: <mox.PubSubItem>[],
          isComplete: false,
          nodeMissing:
              error is mox.ItemNotFoundError ||
              error is mox.NoItemReturnedError,
          error: error,
        );
      }
      items.addAll(result.get<List<mox.PubSubItem>>());
      if (!fetchMissingItems && maxItems == 1) {
        return (
          items: items,
          isComplete: await pubsub.isItemSnapshotComplete(host, nodeId, items),
          nodeMissing: false,
          error: null,
        );
      }
    }
    final inventory = await pubsub.getItemIds(host, nodeId);
    if (inventory.isComplete && items.isNotEmpty) {
      final inventoryIds = inventory.itemIds.toSet();
      items.removeWhere((item) => !inventoryIds.contains(item.id));
    }
    final received = items
        .where(
          (item) =>
              item.node == nodeId &&
              item.payload != null &&
              item.hasValidOwnerPublisher(host),
        )
        .map((item) => item.id)
        .toSet();
    final missing = inventory.itemIds
        .where(
          (id) => !received.contains(id) && (includeItemId?.call(id) ?? true),
        )
        .toList();
    final groups = Queue<Set<String>>.of([
      for (var i = 0; i < missing.length; i += itemsPerRequest)
        missing.skip(i).take(itemsPerRequest).toSet(),
    ]);
    mox.PubSubError? error = inventory.error;
    var requestCount = 0;
    while (groups.isNotEmpty) {
      final batch = groups.take(maxConcurrentItemRequests).toList();
      for (var i = 0; i < batch.length; i++) {
        groups.removeFirst();
      }
      requestCount += batch.length;
      var timedOut = false;
      final results = await Future.wait(
        batch.map((ids) async {
          try {
            return await pubsub
                .getItemsById(
                  host,
                  nodeId,
                  ids,
                  emitOperationEvents: emitOperationEvents,
                )
                .timeout(PubSubManager.itemRequestTimeout);
          } on TimeoutException {
            timedOut = true;
            return moxlib.Result<mox.PubSubError, List<mox.PubSubItem>>(
              mox.UnknownPubSubError(),
            );
          }
        }),
      );
      for (var i = 0; i < batch.length; i++) {
        final result = results[i];
        if (result.isType<mox.PubSubError>()) {
          error = result.get<mox.PubSubError>();
          continue;
        }
        final expected = batch[i];
        final single = expected.length == 1;
        for (final item in result.get<List<mox.PubSubItem>>()) {
          if (item.node != nodeId || !expected.remove(item.id)) {
            error = mox.MalformedResponseError();
            continue;
          }
          items.add(item);
        }
        if (expected.isNotEmpty) {
          if (single) {
            error = mox.NoItemReturnedError();
          } else {
            groups.addAll(expected.map((id) => {id}));
          }
        }
      }
      if (timedOut) break;
      XmppBootstrapActivity.current?.recordProgress();
    }
    SafeLogging.traceRefresh(
      'inventory $nodeId ids=${inventory.itemIds.length} itemRequests=$requestCount',
    );
    return (
      items: items,
      isComplete: inventory.isComplete && error == null,
      nodeMissing:
          inventory.itemIds.isEmpty && inventory.error is mox.ItemNotFoundError,
      error: error,
    );
  }

  Future<List<TPayload>> fetchAll({bool emitOperationEvents = true}) async {
    final snapshot = await fetchAllWithStatus(
      emitOperationEvents: emitOperationEvents,
    );
    return snapshot.items;
  }

  Future<bool> publishConfirmedItem(TPayload payload) async {
    final pubsub = _pubSub();
    final host = _selfPepHost();
    if (pubsub == null || host == null) return false;
    final itemId = itemIdOf(payload);
    final accepted = await pubsub.publishControlItem(
      host,
      nodeId,
      itemId,
      await payloadToXml(payload),
      options: _publishOptions(),
    );
    if (!accepted) return false;
    cache[itemId] = payload;
    emitUpdatePayload(payload);
    return true;
  }

  Future<bool> publishItem(
    TPayload payload, {
    bool emitOperationEvents = true,
  }) async => (await publishItemWithStatus(
    payload,
    emitOperationEvents: emitOperationEvents,
  )).isSuccess;

  Future<({bool isSuccess, mox.PubSubError? error})> publishItemWithStatus(
    TPayload payload, {
    bool emitOperationEvents = true,
  }) async {
    return syncOperation.run(
      visible: emitOperationEvents,
      emit: getAttributes().sendEvent,
      succeeded: (result) => result.isSuccess,
      action: () async {
        final pubsub = _pubSub();
        final host = _selfPepHost();
        if (pubsub == null || host == null) {
          return (isSuccess: false, error: null);
        }
        final itemId = itemIdOf(payload);
        final payloadXml = await payloadToXml(payload);
        final result = await pubsub.publish(
          host,
          nodeId,
          payloadXml,
          id: itemId,
          options: _publishOptions(),
          autoCreate: publishAutoCreate,
          createNodeConfig: publishAutoCreate
              ? _nodeConfig(accessModel).toNodeConfig()
              : null,
          emitOperationEvents: false,
        );
        if (result.isType<mox.PubSubError>()) {
          final error = result.get<mox.PubSubError>();
          _traceSync('publish', error.runtimeType);
          if (sendLastPublishedItemValue == null ||
              error is! mox.PreconditionsNotMetError) {
            return (isSuccess: false, error: error);
          }
          final strippedResult = await pubsub.publish(
            host,
            nodeId,
            payloadXml,
            id: itemId,
            options: _publishOptions(includeSendLastPublishedItem: false),
            autoCreate: publishAutoCreate,
            createNodeConfig: publishAutoCreate
                ? _nodeConfig(accessModel).toNodeConfig()
                : null,
            emitOperationEvents: false,
          );
          if (strippedResult.isType<mox.PubSubError>()) {
            _traceSync(
              'publish-without-send-last',
              strippedResult.get<mox.PubSubError>().runtimeType,
            );
            return (
              isSuccess: false,
              error: strippedResult.get<mox.PubSubError>(),
            );
          }
          if (!strippedResult.get<bool>()) {
            return (isSuccess: false, error: null);
          }
        } else if (!result.get<bool>()) {
          return (isSuccess: false, error: null);
        }
        cache[itemId] = payload;
        emitUpdatePayload(payload);
        return (isSuccess: true, error: null);
      },
    );
  }

  Future<bool> retractItem(String itemId) async {
    final pubsub = _pubSub();
    final host = _selfPepHost();
    if (pubsub == null || host == null) {
      return false;
    }
    final normalized = itemId.trim();
    if (normalized.isEmpty) {
      return false;
    }
    final result = await pubsub.retract(
      host,
      nodeId,
      normalized,
      notify: notifyEnabled,
    );
    if (result.isType<mox.PubSubError>()) {
      return false;
    }
    final previous = cache.remove(normalized);
    emitRetraction(normalized, previous: previous);
    return true;
  }

  AxiPubSubNodeConfig _nodeConfig(
    mox.AccessModel accessModel, {
    String? sendLastPublishedItem,
  }) => AxiPubSubNodeConfig(
    accessModel: accessModel,
    publishModel: publishModelPublishers,
    deliverNotifications: deliverNotificationsEnabled,
    deliverPayloads: deliverPayloadsEnabled,
    maxItems: maxItemsValue,
    notifyRetract: notifyEnabled,
    notifyDelete: notifyEnabled,
    notifyConfig: notifyEnabled,
    notifySub: notifyEnabled,
    presenceBasedDelivery: presenceBasedDeliveryDisabled,
    persistItems: persistItemsEnabled,
    sendLastPublishedItem: sendLastPublishedItem,
  );

  Future<mox.PubSubError?> _configureNodeWithFallback(
    PubSubManager pubsub,
    mox.JID host,
    String node,
    AxiPubSubNodeConfig config, {
    required bool emitOperationEvents,
  }) async {
    final configured = await pubsub.configureNode(
      host,
      node,
      config,
      emitOperationEvents: emitOperationEvents,
    );
    if (!configured.isType<mox.PubSubError>()) {
      return null;
    }
    final error = configured.get<mox.PubSubError>();
    if (error.indicatesMissingNode || !config.hasSendLastPublishedItem) {
      return error;
    }
    final strippedResult = await pubsub.configureNode(
      host,
      node,
      config.withoutSendLastPublishedItem(),
      emitOperationEvents: emitOperationEvents,
    );
    if (!strippedResult.isType<mox.PubSubError>()) {
      return null;
    }
    return strippedResult.get<mox.PubSubError>();
  }

  Future<bool> canReadExistingNode(
    PubSubManager pubsub,
    mox.JID host, {
    required bool emitOperationEvents,
  }) async {
    final result = await pubsub.getItems(
      host,
      nodeId,
      maxItems: 1,
      emitOperationEvents: emitOperationEvents,
    );
    return !result.isType<mox.PubSubError>();
  }

  mox.PubSubPublishOptions _publishOptions({
    bool includeSendLastPublishedItem = true,
  }) => mox.PubSubPublishOptions(
    accessModel: accessModel.value,
    maxItems: maxItemsValue,
    persistItems: persistItemsEnabled,
    publishModel: publishModelPublishers,
    sendLastPublishedItem: includeSendLastPublishedItem
        ? sendLastPublishedItemValue
        : null,
  );

  Future<void> _bootstrap() async {
    try {
      await ensureNode();
      await subscribe();
    } on Exception {
      return;
    }
  }

  PubSubManager? _pubSub() =>
      getAttributes().getManagerById<PubSubManager>(mox.pubsubManager);

  mox.JID? _selfPepHost() {
    final accountJid = validatedBareAddress(
      getAttributes().getConnectionSettings().jid.toString(),
    );
    if (accountJid == null) return null;
    return mox.JID.fromString(accountJid);
  }

  Future<String?> _resolveSendLastPublishedItem(
    PubSubManager pubsub,
    mox.JID host,
  ) => pubsub.resolveSendLastPublishedItemForNode(host: host, node: nodeId);

  int? _parseMaxItems(String raw) {
    final normalized = raw.trim();
    if (normalized.isEmpty) {
      return null;
    }
    return int.tryParse(normalized);
  }

  int? _resolveFetchLimit() {
    for (final value in <String>[maxItemsValue, defaultMaxItemsValue]) {
      if (value.trim().toLowerCase() == 'max') {
        return null;
      }
      final parsed = _parseMaxItems(value);
      if (parsed != null) {
        return parsed;
      }
    }
    return null;
  }

  void _setAccessModel(mox.AccessModel accessModel) {
    this.accessModel = accessModel;
    nodeSession.markNodeReady();
  }

  bool _shouldProcessSyncEvent() {
    if (rateLimiter.allowEvent()) {
      return true;
    }
    if (rateLimiter.shouldRefreshNow()) {
      fireAndForget(_refreshFromServer, operationName: refreshOperationName);
    }
    return false;
  }

  Future<void> _handleNotification(mox.PubSubNotificationEvent event) async {
    if (event.item.node != nodeId) {
      return;
    }
    final host = _selfPepHost();
    if (host == null || !event.isFromPepOwner(host)) {
      return;
    }
    if (!_shouldProcessSyncEvent()) {
      return;
    }

    TPayload? parsed;
    if (event.item.payload case final payload?) {
      parsed = await parsePayload(payload, itemId: event.item.id);
    } else {
      final pubsub = _pubSub();
      final itemId = event.item.id.trim();
      if (itemId.isEmpty) {
        await _refreshFromServer();
        return;
      }
      if (pubsub != null) {
        final itemResult = await pubsub.getItem(host, nodeId, itemId);
        if (!itemResult.isType<mox.PubSubError>()) {
          final item = itemResult.get<mox.PubSubItem>();
          final payload = item.payload;
          if (payload != null &&
              item.id == itemId &&
              item.node == nodeId &&
              item.hasValidOwnerPublisher(host)) {
            parsed = await parsePayload(payload, itemId: itemId);
          }
        }
      }
    }

    if (parsed == null) {
      return;
    }
    final merged = mergeIncomingNotification(
      parsed,
      cached: cache[itemIdOf(parsed)],
    );
    if (merged == null) {
      return;
    }
    final itemId = itemIdOf(merged);
    final maxItems = _resolveFetchLimit();
    if (maxItems != null &&
        cache.length >= maxItems &&
        !cache.containsKey(itemId)) {
      await handleNotificationCacheOverflow(merged);
      return;
    }
    cache[itemId] = merged;
    emitUpdatePayload(merged);
  }

  FutureOr<void> handleNotificationCacheOverflow(TPayload payload) =>
      _refreshFromServer();

  Future<void> _handleRetractions(mox.PubSubItemsRetractedEvent event) async {
    if (event.node != nodeId) {
      return;
    }
    final host = _selfPepHost();
    if (host == null || !event.isFromPepOwner(host)) {
      return;
    }
    if (event.itemIds.isEmpty || !_shouldProcessSyncEvent()) {
      return;
    }
    await handleItemRetractions(event.itemIds);
  }

  Future<void> handleItemRetractions(Iterable<String> itemIds) async {
    if (refreshOnRetractionEvent) {
      await _refreshFromServer();
      return;
    }
    for (final itemId in itemIds) {
      final normalized = itemId.trim();
      if (normalized.isEmpty) {
        continue;
      }
      final previous = cache.remove(normalized);
      emitRetraction(normalized, previous: previous);
    }
  }

  Future<void> _handleRefreshEvent(PubSubItemsRefreshedEvent event) async {
    if (event.node != nodeId) {
      return;
    }
    final host = _selfPepHost();
    if (host == null || event.from != host) {
      return;
    }
    await _refreshFromServer();
  }

  Future<void> _handleSubscriptionChanged(
    PubSubSubscriptionChangedEvent event,
  ) async {
    if (event.node != nodeId) {
      return;
    }
    final host = _selfPepHost();
    if (host == null ||
        event.from != host ||
        !_matchesSubscriberHost(
          subscriberJid: event.subscriberJid,
          host: host,
        )) {
      return;
    }

    final previous = nodeSession.subscriptionState;
    nodeSession.subscriptionState = event.state;
    if (event.state == mox.SubscriptionState.none &&
        previous == mox.SubscriptionState.subscribed) {
      await subscribe();
    }
  }

  Future<void> _handleNodeDeleted(mox.PubSubNodeDeletedEvent event) async {
    if (event.node != nodeId) {
      return;
    }
    final host = _selfPepHost();
    if (host == null || !isOwnPepEventOrigin(event.from, host)) {
      return;
    }
    _clearCache();
    nodeSession.resetForNodeRebuild();
    if (!nodeSession.ensureInFlight) {
      fireAndForget(_bootstrap, operationName: bootstrapOperationName);
    }
  }

  Future<void> _handleNodePurged(mox.PubSubNodePurgedEvent event) async {
    if (event.node != nodeId) {
      return;
    }
    final host = _selfPepHost();
    if (host == null || !isOwnPepEventOrigin(event.from, host)) {
      return;
    }
    _clearCache();
    if (rebuildNodeOnPurge) {
      nodeSession.resetForNodeRebuild();
      if (!nodeSession.ensureInFlight) {
        fireAndForget(_bootstrap, operationName: bootstrapOperationName);
      }
      return;
    }
    await _refreshFromServer();
  }

  Future<void> _refreshFromServer() async {
    final snapshot = await fetchAllWithStatus();
    if (!snapshot.isSuccess && snapshot.items.isEmpty) {
      return;
    }
    final items = snapshot.items;
    final freshIds = items.map(itemIdOf).toSet();
    final previousCache = Map<String, TPayload>.from(cache);
    for (final item in items) {
      final itemId = itemIdOf(item);
      final merged = mergeRefreshedItem(item, cached: previousCache[itemId]);
      cache[itemId] = merged;
      emitUpdatePayload(merged);
    }
    if (!snapshot.isComplete || !emitRetractionsFromCompleteSnapshot) {
      return;
    }
    final removedIds = previousCache.keys
        .where((itemId) => !freshIds.contains(itemId))
        .toList(growable: false);
    for (final itemId in removedIds) {
      final verified = await _readItem(itemId);
      if (!verified.success || cache[itemId] != previousCache[itemId]) continue;
      final item = verified.item;
      if (item != null) {
        final merged = mergeRefreshedItem(item, cached: cache[itemId]);
        cache[itemId] = merged;
        emitUpdatePayload(merged);
      } else {
        cache.remove(itemId);
        emitRetraction(itemId, previous: previousCache[itemId]);
      }
    }
  }

  void _clearCache() {
    if (cache.isEmpty) {
      return;
    }
    if (!emitRetractionsOnClear) {
      cache.clear();
      return;
    }
    final previousCache = Map<String, TPayload>.from(cache);
    cache.clear();
    for (final entry in previousCache.entries) {
      emitRetraction(entry.key, previous: entry.value);
    }
  }

  bool _matchesSubscriberHost({
    required String? subscriberJid,
    required mox.JID host,
  }) {
    return parseJid(subscriberJid) == host;
  }
}

final class _PubSubPagePosition {
  _PubSubPagePosition(this.epoch);

  final int epoch;
  String? headId;
  String? cursor;
  final seenCursors = <String>{};
  bool backwards = false;
  final remainingIds = Queue<String>();
  String? inventoryCursor;
  final seenInventoryCursors = <String>{};
  final seenItemIds = <String>{};
  bool hasMore = true;
}
