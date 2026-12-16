// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:sqlite3/common.dart' show SqliteException;
import 'package:stream_transform/stream_transform.dart';

part 'folders_state.dart';

class RecipientMessageFoldersCubit extends Cubit<Set<String>> {
  RecipientMessageFoldersCubit({
    required MessageService messageService,
    required String chatId,
    required String messageId,
  }) : super(const {}) {
    _subscription = messageService
        .recipientMessageFoldersStream(chatId: chatId, messageId: messageId)
        .listen(emit);
  }

  late final StreamSubscription<Set<String>> _subscription;

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}

class FoldersCubit extends Cubit<FoldersState> {
  FoldersCubit({
    required XmppService xmppService,
    EmailService? emailService,
    required String collectionId,
    String? chatId,
    this.allowMutations = true,
  }) : _xmppService = xmppService,
       _emailService = emailService,
       super(
         FoldersState(
           collectionId: collectionId,
           chatId: chatId,
           collections: null,
           memberships: null,
           contactFolderRules: const <String, String>{},
           items: null,
         ),
       ) {
    if (collectionId.isEmpty || collectionId != collectionId.trim()) {
      throw ArgumentError.value(collectionId, 'collectionId');
    }
    if (chatId != null && (chatId.isEmpty || chatId != chatId.trim())) {
      throw ArgumentError.value(chatId, 'chatId');
    }
    _itemsSubscription = _itemQueries.stream
        .switchMap(
          (request) => _watchItems(
            request,
          ).map((items) => (request: request, items: items)),
        )
        .listen((result) {
          if (result.request.query != state.query ||
              result.request.sortOrder != state.sortOrder ||
              result.request.limit != _itemLimit) {
            return;
          }
          _handleItems(result.items);
        }, onError: _handleItemsError);
    _pagingSupport = _xmppService.pubSubSupportStream.listen(
      (_) => _pagingChanged(),
    );
    _pagingChanges = Listenable.merge([
      _xmppService.syncedEditsReady,
      _xmppService.folderPagingRevision,
    ])..addListener(_pagingChanged);
    _pagingChanged();
    _requestItems();
    _collectionsSubscription = _xmppService.messageCollectionsStream().listen(
      _handleCollections,
    );
    _membershipsSubscription = _xmppService
        .allMessageCollectionMembershipsStream(chatId: chatId)
        .listen(_handleMemberships);
    _contactFolderRulesSubscription = _xmppService
        .contactFolderRulesStream()
        .listen(_handleContactFolderRules);
    if (chatId == null &&
        collectionId == SystemMessageCollection.important.id) {
      _unreadSubscription = _xmppService.folderUnreadCountsStream().listen(
        (counts) => emit(state.copyWith(unreadByFolder: counts)),
      );
    }
    _rulesSubscription = _xmppService.recipientFolderRulesStream().listen(
      (rules) => emit(state.copyWith(recipientRules: rules)),
    );
    _mailboxSubscription = emailService?.externalAccountsStream.listen(
      (_) => _updateMailboxes(),
    );
    _emailSyncSubscription = emailService?.syncStateStream.listen(
      (_) => _updateMailboxes(),
    );
    _updateMailboxes();
  }

  final XmppService _xmppService;
  final EmailService? _emailService;
  late final StreamSubscription<List<RecipientFolderRule>> _rulesSubscription;
  StreamSubscription<Map<String, int>>? _unreadSubscription;
  StreamSubscription<Object?>? _mailboxSubscription;
  StreamSubscription<Object?>? _emailSyncSubscription;
  int _ruleGeneration = 0;
  Future<bool>? _ruleSaveTask;

  void clearRuleFailure() {
    if (state.ruleFailed) emit(state.copyWith(ruleFailed: false));
  }

  void _updateMailboxes() {
    final addresses = <String>{};
    final primary = normalizedBareAddressValue(
      _emailService?.activeAccount?.address,
    );
    if (primary != null) addresses.add(primary);
    final external = _emailService?.externalAccounts;
    if (external != null) {
      for (final account in external.accounts) {
        final address = normalizedBareAddressValue(account.address);
        if (address != null) addresses.add(address);
      }
    }
    emit(state.copyWith(mailboxes: addresses.toList()..sort()));
  }

  Future<bool> saveRecipientRule({
    String? ruleId,
    required String accountJid,
    required String address,
    required String collectionId,
    required bool enabled,
    bool deleted = false,
    bool matchFrom = false,
    String? recipientAddress,
  }) {
    if (!allowMutations || _ruleSaveTask != null) return Future.value(false);
    late final Future<bool> task;
    task =
        _saveRecipientRule(
          ruleId: ruleId,
          accountJid: accountJid,
          address: address,
          collectionId: collectionId,
          enabled: enabled,
          matchFrom: matchFrom,
          recipientAddress: recipientAddress,
          deleted: deleted,
        ).whenComplete(() {
          if (identical(task, _ruleSaveTask)) _ruleSaveTask = null;
        });
    _ruleSaveTask = task;
    return task;
  }

  Future<bool> _saveRecipientRule({
    String? ruleId,
    required String accountJid,
    required String address,
    required String collectionId,
    required bool enabled,
    bool deleted = false,
    bool matchFrom = false,
    String? recipientAddress,
  }) async {
    final matchAddress = validatedEmailAddress(address)?.toLowerCase();
    if ((!deleted && enabled && !state.mailboxes.contains(accountJid)) ||
        matchAddress == null ||
        !matchAddress.isValidEmailAddress) {
      emit(state.copyWith(ruleFailed: true));
      return false;
    }
    final generation = ++_ruleGeneration;
    emit(state.copyWith(ruleSaving: true, ruleFailed: false));
    try {
      await _xmppService.saveRecipientFolderRule(
        ruleId: ruleId,
        accountJid: accountJid,
        address: matchAddress,
        collectionId: collectionId,
        enabled: enabled,
        matchFrom: matchFrom,
        recipientAddress: recipientAddress,
        deleted: deleted,
      );
      if (generation != _ruleGeneration) return false;
      emit(state.copyWith(ruleSaving: false, ruleFailed: false));
      return true;
    } on XmppException {
      if (generation != _ruleGeneration) return false;
      emit(state.copyWith(ruleSaving: false, ruleFailed: true));
      return false;
    } on FormatException {
      if (generation != _ruleGeneration) return false;
      emit(state.copyWith(ruleSaving: false, ruleFailed: true));
      return false;
    }
  }

  String get collectionId => state.collectionId;
  String? get chatId => state.chatId;
  final bool allowMutations;
  static const int _itemPageSize = 100;
  late final StreamSubscription<Object?> _pagingSupport;
  late final Listenable _pagingChanges;
  StreamSubscription<Chat?>? _historyChatSubscription;
  Chat? _historyChat;
  bool get _canReadHistory =>
      allowMutations &&
      _xmppService.protocolActionsReady &&
      _xmppService.pubSubSupport.canUsePepNodes &&
      (chatId == null || _xmppService.canReadCollectionHistory(_historyChat));
  bool get _hasRemoteItems =>
      _canReadHistory && _xmppService.hasOlderCollectionItems(collectionId);

  RequestStatus get _importStatus =>
      _canReadHistory ? _xmppService.folderImportStatus : RequestStatus.none;

  void _pagingChanged() {
    emit(
      state.copyWith(
        canRefreshItems: _canReadHistory,
        serverHistoryChecked: state.serverHistoryChecked && _canReadHistory,
        hasMoreItems: state.hasMoreLocalItems || _hasRemoteItems,
        importStatus: _importStatus,
      ),
    );
  }

  int _itemGeneration = 0;
  var _localItemsStatus = RequestStatus.loading;
  ({FolderHistoryRequest request, Future<bool> future})? _remotePage;
  Future<bool>? _itemsRefresh;
  bool Function()? _refreshActive;
  VoidCallback? _recordPageProgress;
  FolderHistoryRequest? _failedRead;
  String? _remoteSearch;
  bool get canPageAutomatically {
    if (state.hasMoreLocalItems) return !_localItemsStatus.isFailure;
    return !_itemsFailed &&
        (state.query.isEmpty || _remoteSearch == state.query);
  }

  bool get _itemsFailed => _localItemsStatus.isFailure || _failedRead != null;
  bool get _itemsLoading =>
      _localItemsStatus.isLoading ||
      (_remotePage != null && !state.hasMoreLocalItems);
  int _itemLimit = _itemPageSize;
  final _itemQueries =
      StreamController<({String query, SearchSortOrder sortOrder, int limit})>(
        sync: true,
      );
  late final StreamSubscription<
    ({
      ({String query, SearchSortOrder sortOrder, int limit}) request,
      List<FolderMessageItem> items,
    })
  >
  _itemsSubscription;
  late final StreamSubscription<List<MessageCollectionEntry>>
  _collectionsSubscription;
  late final StreamSubscription<List<MessageCollectionMembershipEntry>>
  _membershipsSubscription;
  late final StreamSubscription<Map<String, String>>
  _contactFolderRulesSubscription;

  void _handleCollections(List<MessageCollectionEntry> collections) {
    emit(state.copyWith(collections: collections));
  }

  Future<void> refreshFolders() =>
      _xmppService.withFolderRefresh(_xmppService.refreshMessageCollections);

  void openItems({bool Function()? active}) {
    _failedRead = null;
    if (_localItemsStatus.isFailure) _requestItems();
    final id = chatId;
    if (allowMutations && id != null && _historyChatSubscription == null) {
      _historyChatSubscription = _xmppService.chatStream(id).listen((chat) {
        _historyChat = chat;
        _pagingChanged();
      });
    }
    if (_canReadHistory && _remotePage == null) {
      unawaited(
        _loadRemoteItems(request: FolderHistoryRequest.recent, active: active),
      );
    } else {
      emit(state.copyWith(itemsFailed: _itemsFailed));
    }
  }

  void _requireHistoryAccess() {
    if (!_xmppService.protocolActionsReady) throw XmppDisconnectedException();
    if (!_canReadHistory) throw XmppSyncIncompleteException();
  }

  void _clearRefresh() {
    _itemsRefresh = null;
    _refreshActive = null;
    _recordPageProgress = null;
  }

  Future<void> refreshItems({bool Function()? active}) async {
    _requireHistoryAccess();
    _refreshActive = active;
    if (_itemsRefresh case final pending?) {
      await pending;
      return;
    }
    final generation = _itemGeneration;
    bool current() =>
        generation == _itemGeneration && _refreshActive?.call() != false;
    final refresh = _xmppService.withFolderHistoryRefresh((recordProgress) {
      _recordPageProgress = recordProgress;
      return _refreshRecentItems(current);
    });
    _itemsRefresh = refresh;
    emit(state.copyWith(refreshingItems: true));
    try {
      await refresh;
    } finally {
      if (identical(_itemsRefresh, refresh)) {
        _clearRefresh();
        emit(state.copyWith(refreshingItems: false));
      }
    }
  }

  Future<bool> _refreshRecentItems(bool Function() current) async {
    for (var page = _remotePage; page != null; page = _remotePage) {
      if (page.request == FolderHistoryRequest.recent) {
        if (await page.future) return current();
      } else {
        try {
          await page.future;
        } on XmppException {
        }
      }
      if (!current()) return false;
      _requireHistoryAccess();
    }
    return _loadRemoteItems(
      request: FolderHistoryRequest.recent,
      manual: true,
      active: current,
    );
  }

  Stream<List<FolderMessageItem>> _watchItems(
    ({String query, SearchSortOrder sortOrder, int limit}) request,
  ) {
    var receivedSnapshot = false;
    return _xmppService
        .messageCollectionItemsStream(
          collectionId,
          chatId: chatId,
          query: request.query,
          ascending: !request.sortOrder.isNewestFirst,
          limit: request.limit + 1,
        )
        .transform(
          StreamTransformer.fromHandlers(
            handleData: (items, sink) {
              receivedSnapshot = true;
              sink.add(items);
            },
            handleError: (error, stackTrace, sink) {
              sink.addError(error, stackTrace);
            },
            handleDone: (sink) {
              if (!receivedSnapshot) sink.addError(XmppMessageException());
              sink.close();
            },
          ),
        );
  }

  void _handleItems(List<FolderMessageItem> items) {
    _localItemsStatus = RequestStatus.success;
    final hasMoreLocalItems = items.length > _itemLimit;
    emit(
      state.copyWith(
        items: List<FolderMessageItem>.unmodifiable(items.take(_itemLimit)),
        hasMoreLocalItems: hasMoreLocalItems,
        hasMoreItems: hasMoreLocalItems || _hasRemoteItems,
        importStatus: _importStatus,
        itemsLoading: _remotePage != null && !hasMoreLocalItems,
        itemsFailed: _itemsFailed,
      ),
    );
  }

  void _handleItemsError(Object error, StackTrace stackTrace) {
    if (error is! XmppException && error is! SqliteException) {
      Error.throwWithStackTrace(error, stackTrace);
    }
    _localItemsStatus = RequestStatus.failure;
    emit(
      state.copyWith(itemsLoading: _itemsLoading, itemsFailed: _itemsFailed),
    );
  }

  Future<void> loadMoreItems({
    bool automatic = false,
    bool Function()? active,
  }) async {
    if (!state.hasMoreItems ||
        _localItemsStatus.isLoading ||
        (automatic && !canPageAutomatically)) {
      return;
    }
    if (!state.hasMoreLocalItems) {
      if (!_hasRemoteItems || _remotePage != null) {
        return;
      }
      if (state.query.isNotEmpty) _remoteSearch = state.query;
      if (!await _loadRemoteItems(active: active)) return;
    }
    _itemLimit += _itemPageSize;
    _requestItems();
  }

  Future<bool> _loadRemoteItems({
    FolderHistoryRequest request = FolderHistoryRequest.older,
    bool Function()? active,
    bool manual = false,
  }) async {
    final generation = _itemGeneration;
    if (_failedRead == request) _failedRead = null;
    bool isCurrent() =>
        generation == _itemGeneration &&
        _canReadHistory &&
        active?.call() != false;
    Future<bool> read() async {
      await _xmppService.loadMessageCollectionPage(
        request: request,
        collectionId: collectionId,
        chatId: chatId,
        query: state.query,
        visibleCount: state.items?.length ?? 0,
        isCurrent: isCurrent,
        onPageRead: () {
          if (isCurrent()) _recordPageProgress?.call();
        },
      );
      return isCurrent();
    }

    final page = read();
    _remotePage = (request: request, future: page);
    emit(
      state.copyWith(itemsLoading: _itemsLoading, itemsFailed: _itemsFailed),
    );
    try {
      if (!await page) return false;
    } on XmppException {
      if (generation == _itemGeneration) _failedRead ??= request;
      if (manual) rethrow;
      return false;
    } finally {
      if (identical(_remotePage?.future, page)) _remotePage = null;
      if (generation == _itemGeneration) {
        emit(
          state.copyWith(
            itemsLoading: _itemsLoading,
            itemsFailed: _itemsFailed,
            serverHistoryChecked: _failedRead == null && isCurrent(),
            hasMoreItems: state.hasMoreLocalItems || _hasRemoteItems,
          ),
        );
      }
    }
    return manual || !_itemsFailed;
  }

  Future<void> retryItems({bool Function()? active}) async {
    if (_localItemsStatus.isLoading || _remotePage != null) return;
    if (_localItemsStatus.isFailure) {
      _requestItems();
      return;
    }
    if (_failedRead case final request? when _canReadHistory) {
      await _loadRemoteItems(request: request, active: active);
      return;
    }
    if (!_canReadHistory || !state.importStatus.isFailure) return;
    final generation = _itemGeneration;
    emit(state.copyWith(importStatus: RequestStatus.loading));
    try {
      await _xmppService.loadMessageCollectionPage(
        collectionId: collectionId,
        chatId: chatId,
        request: FolderHistoryRequest.resumeImport,
      );
    } on XmppException {
      if (generation == _itemGeneration) {
        emit(state.copyWith(importStatus: RequestStatus.failure));
      }
      return;
    }
    if (generation == _itemGeneration) _pagingChanged();
  }

  void _requestItems() {
    _localItemsStatus = RequestStatus.loading;
    emit(
      state.copyWith(itemsLoading: _itemsLoading, itemsFailed: _itemsFailed),
    );
    _itemQueries.add((
      query: state.query,
      sortOrder: state.sortOrder,
      limit: _itemLimit,
    ));
  }

  void _handleMemberships(List<MessageCollectionMembershipEntry> memberships) {
    emit(state.copyWith(memberships: memberships));
  }

  void _handleContactFolderRules(Map<String, String> rules) {
    emit(state.copyWith(contactFolderRules: rules));
  }

  void updateCriteria({
    required String query,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    if (state.query == normalizedQuery && state.sortOrder == sortOrder) {
      return;
    }
    _itemGeneration++;
    if (normalizedQuery != state.query) _remoteSearch = null;
    _remotePage = null;
    _clearRefresh();
    _failedRead = null;
    _itemLimit = _itemPageSize;
    emit(
      state.copyWith(
        query: normalizedQuery,
        sortOrder: sortOrder,
        clearItems: true,
        refreshingItems: false,
        hasMoreItems: false,
        hasMoreLocalItems: false,
        serverHistoryChecked: false,
      ),
    );
    _requestItems();
  }

  void clearActionState() {
    if (state.actionState is FoldersActionIdle) {
      return;
    }
    emit(state.copyWith(actionState: const FoldersActionIdle()));
  }

  Future<MessageCollectionEntry?> createFolder(String title) async {
    if (!allowMutations) {
      return null;
    }
    const loading = FoldersActionLoading(
      action: FoldersActionType.createFolder,
    );
    if (state.isFolderActionLoading(loading)) return null;
    emit(state.markFolderActionLoading(loading));
    try {
      final collection = await _xmppService.createMessageCollection(
        title: title,
        deferPublication: true,
      );
      emit(
        state
            .clearFolderActionLoading(loading)
            .copyWith(
              actionState: FoldersActionSuccess(
                action: FoldersActionType.createFolder,
                collectionId: collection.id,
              ),
            ),
      );
      return collection;
    } on MessageCollectionNameException catch (error) {
      emit(
        state
            .clearFolderActionLoading(loading)
            .copyWith(
              actionState: FoldersActionFailure(
                action: FoldersActionType.createFolder,
                reason: FoldersFailureReason.invalidName,
                nameFailure: error.failure,
              ),
            ),
      );
      return null;
    } on XmppMessageException {
      emit(
        state
            .clearFolderActionLoading(loading)
            .copyWith(
              actionState: const FoldersActionFailure(
                action: FoldersActionType.createFolder,
                reason: FoldersFailureReason.createFailed,
              ),
            ),
      );
      return null;
    }
  }

  Future<bool> removeItem(FolderMessageItem item) async {
    if (!allowMutations) {
      return false;
    }
    if (item.isContactRuleDerived) {
      return false;
    }
    final collectionId = item.collectionId.trim();
    final chatId = item.chatId.trim();
    final messageReferenceId = item.messageReferenceId.trim();
    final loading = FoldersActionLoading(
      action: FoldersActionType.removeMembership,
      collectionId: collectionId,
      chatId: chatId,
      messageReferenceId: messageReferenceId,
    );
    if (state.isFolderActionLoading(loading)) return false;
    emit(state.markFolderActionLoading(loading));
    try {
      final removed = await _xmppService.removeMessageCollectionMembership(
        item,
      );
      if (!removed) {
        emit(
          state
              .clearFolderActionLoading(loading)
              .copyWith(
                actionState: FoldersActionFailure(
                  action: FoldersActionType.removeMembership,
                  reason: FoldersFailureReason.removeFailed,
                  collectionId: collectionId,
                  chatId: chatId,
                  messageReferenceId: messageReferenceId,
                ),
              ),
        );
        return false;
      }
      emit(
        state
            .clearFolderActionLoading(loading)
            .copyWith(
              actionState: FoldersActionSuccess(
                action: FoldersActionType.removeMembership,
                collectionId: collectionId,
                chatId: chatId,
                messageReferenceId: messageReferenceId,
              ),
            ),
      );
      return true;
    } on XmppMessageException {
      emit(
        state
            .clearFolderActionLoading(loading)
            .copyWith(
              actionState: FoldersActionFailure(
                action: FoldersActionType.removeMembership,
                reason: FoldersFailureReason.removeFailed,
                collectionId: collectionId,
                chatId: chatId,
                messageReferenceId: messageReferenceId,
              ),
            ),
      );
      return false;
    }
  }

  @override
  Future<void> close() async {
    _itemGeneration++;
    _clearRefresh();
    _pagingChanges.removeListener(_pagingChanged);
    await _historyChatSubscription?.cancel();
    await _pagingSupport.cancel();
    _ruleGeneration++;
    await _rulesSubscription.cancel();
    await _mailboxSubscription?.cancel();
    await _emailSyncSubscription?.cancel();
    await _itemsSubscription.cancel();
    await _itemQueries.close();
    await _collectionsSubscription.cancel();
    await _membershipsSubscription.cancel();
    await _contactFolderRulesSubscription.cancel();
    await _unreadSubscription?.cancel();
    return super.close();
  }
}
