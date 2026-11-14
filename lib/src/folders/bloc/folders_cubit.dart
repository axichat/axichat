// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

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
    String collectionId = 'important',
    this.chatId,
    this.allowMutations = true,
  }) : _xmppService = xmppService,
       _emailService = emailService,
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
    _contactFolderRulesSubscription = _xmppService
        .contactFolderRulesStream()
        .listen(_handleContactFolderRules);
    _unreadChatsSubscription = _xmppService
        .unreadChatsForFolderBadgesStream()
        .listen(_handleUnreadChats);
    _rulesSubscription = _xmppService.recipientFolderRulesStream().listen(
      (rules) => emit(state.copyWith(recipientRules: rules)),
    );
    _ruleChatsSubscription = _xmppService
        .recipientRuleFolderChatsStream()
        .listen((folders) => emit(state.copyWith(recipientRuleChats: folders)));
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
  late final StreamSubscription<Map<String, Set<String>>>
  _ruleChatsSubscription;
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
    Message? initialMessage,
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
          deleted: deleted,
          initialMessage: initialMessage,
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
    Message? initialMessage,
  }) async {
    final recipient = normalizedBareAddressValue(address);
    if ((!deleted && enabled && !state.mailboxes.contains(accountJid)) ||
        recipient == null ||
        !recipient.isValidEmailAddress) {
      emit(state.copyWith(ruleFailed: true));
      return false;
    }
    final generation = ++_ruleGeneration;
    emit(state.copyWith(ruleSaving: true, ruleFailed: false));
    try {
      await _xmppService.saveRecipientFolderRule(
        ruleId: ruleId,
        accountJid: accountJid,
        address: recipient,
        collectionId: collectionId,
        enabled: enabled,
        deleted: deleted,
        initialMessage: initialMessage,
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
    _ruleGeneration++;
    await _rulesSubscription.cancel();
    await _ruleChatsSubscription.cancel();
    await _mailboxSubscription?.cancel();
    await _emailSyncSubscription?.cancel();
    await _itemsSubscription.cancel();
    await _collectionsSubscription.cancel();
    await _membershipsSubscription.cancel();
    await _contactFolderRulesSubscription.cancel();
    await _unreadChatsSubscription.cancel();
    return super.close();
  }
}
