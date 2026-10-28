// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'folders_state.dart';

class FoldersCubit extends Cubit<FoldersState> {
  FoldersCubit({
    required XmppService xmppService,
    String collectionId = 'important',
    this.chatId,
    this.allowMutations = true,
  }) : _xmppService = xmppService,
       collectionId = collectionId.trim().isEmpty
           ? SystemMessageCollection.important.id
           : collectionId.trim(),
       super(
         FoldersState(
           collectionId: collectionId.trim().isEmpty
               ? SystemMessageCollection.important.id
               : collectionId.trim(),
           chatId: chatId,
           collections: null,
           memberships: null,
           contactFolderRules: const <String, String>{},
           unreadChats: null,
           items: null,
           visibleItems: null,
         ),
       ) {
    _itemsSubscription = _xmppService
        .messageCollectionItemsStream(this.collectionId, chatId: chatId)
        .listen(_handleItems);
    _collectionsSubscription = _xmppService.messageCollectionsStream().listen(
      _handleCollections,
    );
    _membershipsSubscription = _xmppService
        .allMessageCollectionMembershipsStream(chatId: chatId)
        .listen(_handleMemberships);
    _chatFolderRulesSubscription = _xmppService.chatFolderRulesStream().listen(
      (rules) => emit(state.copyWith(chatRules: rules)),
    );
    _contactFolderRulesSubscription = _xmppService
        .contactFolderRulesStream()
        .listen(_handleContactFolderRules);
    _unreadChatsSubscription = _xmppService
        .unreadChatsForFolderBadgesStream()
        .listen(_handleUnreadChats);
  }

  late final StreamSubscription<List<ChatFolderRule>>
  _chatFolderRulesSubscription;
  final XmppService _xmppService;
  final String collectionId;
  final String? chatId;
  final bool allowMutations;
  late final StreamSubscription<List<FolderMessageItem>> _itemsSubscription;
  late final StreamSubscription<List<MessageCollectionEntry>>
  _collectionsSubscription;
  late final StreamSubscription<List<MessageCollectionMembershipEntry>>
  _membershipsSubscription;
  late final StreamSubscription<Map<String, String>>
  _contactFolderRulesSubscription;
  late final StreamSubscription<List<Chat>> _unreadChatsSubscription;

  void _handleCollections(List<MessageCollectionEntry> collections) {
    emit(state.copyWith(collections: collections));
  }

  void _handleItems(List<FolderMessageItem> items) {
    emit(
      state.copyWith(
        items: items,
        visibleItems: _applyCriteria(
          items,
          query: state.query,
          sortOrder: state.sortOrder,
        ),
      ),
    );
  }

  void _handleMemberships(List<MessageCollectionMembershipEntry> memberships) {
    emit(state.copyWith(memberships: memberships));
  }

  void _handleContactFolderRules(Map<String, String> rules) {
    emit(state.copyWith(contactFolderRules: rules));
  }

  void _handleUnreadChats(List<Chat> chats) {
    emit(state.copyWith(unreadChats: chats));
  }

  void updateCriteria({
    required String query,
    required SearchSortOrder sortOrder,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    if (state.query == normalizedQuery && state.sortOrder == sortOrder) {
      return;
    }
    final items = state.items;
    emit(
      state.copyWith(
        query: normalizedQuery,
        sortOrder: sortOrder,
        visibleItems: items == null
            ? null
            : _applyCriteria(
                items,
                query: normalizedQuery,
                sortOrder: sortOrder,
              ),
      ),
    );
  }

  void clearActionState() {
    if (state.actionState is FoldersActionIdle) {
      return;
    }
    emit(state.copyWith(actionState: const FoldersActionIdle()));
  }

  List<FolderMessageItem> _applyCriteria(
    List<FolderMessageItem> items, {
    required String query,
    required SearchSortOrder sortOrder,
  }) {
    final filtered = items
        .where((item) {
          if (query.isEmpty) {
            return true;
          }
          final message = item.message;
          final chat = item.chat;
          final subject = message?.subject?.trim().toLowerCase() ?? '';
          final body = message?.body?.trim().toLowerCase() ?? '';
          final chatTitle = chat?.title.trim().toLowerCase() ?? '';
          final chatId = item.chatId.trim().toLowerCase();
          final referenceId = item.messageReferenceId.trim().toLowerCase();
          return subject.contains(query) ||
              body.contains(query) ||
              chatTitle.contains(query) ||
              chatId.contains(query) ||
              referenceId.contains(query);
        })
        .toList(growable: false);
    final ordered = List<FolderMessageItem>.of(filtered)
      ..sort((a, b) => a.markedAt.compareTo(b.markedAt));
    if (sortOrder.isNewestFirst) {
      return ordered.reversed.toList(growable: false);
    }
    return ordered;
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

  final _chatRuleOperations = <Future<void>>{};

  Future<void> setChatRule({
    required String chatId,
    required String collectionId,
    required bool active,
  }) {
    final operation = _setChatRule(
      chatId: chatId,
      collectionId: collectionId,
      active: active,
    );
    _chatRuleOperations.add(operation);
    return operation.whenComplete(() => _chatRuleOperations.remove(operation));
  }

  Future<void> _setChatRule({
    required String chatId,
    required String collectionId,
    required bool active,
  }) async {
    if (!allowMutations) return;
    final loading = FoldersActionLoading(
      action: FoldersActionType.setChatRule,
      chatId: chatId,
      collectionId: collectionId,
    );
    if (state.isFolderActionLoading(loading)) return;
    emit(state.markFolderActionLoading(loading));
    try {
      final applied = await _xmppService.setChatFolderRule(
        chatId: chatId,
        collectionId: collectionId,
        active: active,
      );
      emit(
        state.copyWith(
          actionState: applied
              ? FoldersActionSuccess(
                  action: FoldersActionType.setChatRule,
                  chatId: chatId,
                  collectionId: collectionId,
                )
              : FoldersActionFailure(
                  action: FoldersActionType.setChatRule,
                  reason: FoldersFailureReason.ruleFailed,
                  chatId: chatId,
                  collectionId: collectionId,
                ),
        ),
      );
    } on XmppException {
      emit(
        state.copyWith(
          actionState: FoldersActionFailure(
            action: FoldersActionType.setChatRule,
            reason: FoldersFailureReason.ruleFailed,
            chatId: chatId,
            collectionId: collectionId,
          ),
        ),
      );
    } finally {
      emit(state.clearFolderActionLoading(loading));
    }
  }

  Future<bool> removeItem(FolderMessageItem item) async {
    if (!allowMutations) {
      return false;
    }
    if (item.isRuleDerived) {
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
    await Future.wait(_chatRuleOperations);
    await _itemsSubscription.cancel();
    await _collectionsSubscription.cancel();
    await _membershipsSubscription.cancel();
    await _chatFolderRulesSubscription.cancel();
    await _contactFolderRulesSubscription.cancel();
    await _unreadChatsSubscription.cancel();
    return super.close();
  }
}
