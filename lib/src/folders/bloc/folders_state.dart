// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'folders_cubit.dart';

enum FoldersActionType { createFolder, removeMembership }

enum FoldersFailureReason { invalidName, createFailed, removeFailed }

sealed class FoldersActionState extends Equatable {
  const FoldersActionState();
}

final class FoldersActionIdle extends FoldersActionState {
  const FoldersActionIdle();

  @override
  List<Object?> get props => const [];
}

final class FoldersActionLoading extends FoldersActionState {
  const FoldersActionLoading({
    required this.action,
    this.collectionId,
    this.chatId,
    this.messageReferenceId,
  });

  final FoldersActionType action;
  final String? collectionId;
  final String? chatId;
  final String? messageReferenceId;

  @override
  List<Object?> get props => [action, collectionId, chatId, messageReferenceId];
}

final class FoldersActionSuccess extends FoldersActionState {
  const FoldersActionSuccess({
    required this.action,
    this.collectionId,
    this.chatId,
    this.messageReferenceId,
  });

  final FoldersActionType action;
  final String? collectionId;
  final String? chatId;
  final String? messageReferenceId;

  @override
  List<Object?> get props => [action, collectionId, chatId, messageReferenceId];
}

final class FoldersActionFailure extends FoldersActionState {
  const FoldersActionFailure({
    required this.action,
    required this.reason,
    this.collectionId,
    this.chatId,
    this.messageReferenceId,
    this.nameFailure,
  });

  final FoldersActionType action;
  final FoldersFailureReason reason;
  final String? collectionId;
  final String? chatId;
  final String? messageReferenceId;
  final MessageCollectionNameFailure? nameFailure;

  @override
  List<Object?> get props => [
    action,
    reason,
    collectionId,
    chatId,
    messageReferenceId,
    nameFailure,
  ];
}

class FoldersState extends Equatable {
  const FoldersState({
    required this.collectionId,
    required this.chatId,
    required this.collections,
    required this.memberships,
    required this.contactFolderRules,
    required this.items,
    this.unreadByFolder = const <String, int>{},
    this.canRefreshItems = false,
    this.hasMoreItems = false,
    this.hasMoreLocalItems = false,
    this.serverHistoryChecked = false,
    this.importStatus = RequestStatus.none,
    this.refreshingItems = false,
    this.itemsLoading = true,
    this.itemsFailed = false,
    this.query = '',
    this.sortOrder = SearchSortOrder.newestFirst,
    this.actionState = const FoldersActionIdle(),
    this.loadingActions = const <FoldersActionLoading>{},
    this.actionId = 0,
    this.recipientRules = const [],
    this.mailboxes = const [],
    this.ruleSaving = false,
    this.ruleFailed = false,
  });

  final String collectionId;
  final String? chatId;
  final List<MessageCollectionEntry>? collections;
  final List<MessageCollectionMembershipEntry>? memberships;
  final Map<String, String> contactFolderRules;
  final Map<String, int> unreadByFolder;
  final List<FolderMessageItem>? items;
  final bool canRefreshItems;
  final bool hasMoreItems;
  final bool hasMoreLocalItems;
  final bool serverHistoryChecked;
  final RequestStatus importStatus;
  final bool refreshingItems;
  final bool itemsLoading;
  final bool itemsFailed;
  final String query;
  final SearchSortOrder sortOrder;
  final FoldersActionState actionState;
  final Set<FoldersActionLoading> loadingActions;
  final int actionId;
  final List<RecipientFolderRule> recipientRules;
  final List<String> mailboxes;
  final bool ruleSaving;
  final bool ruleFailed;

  Map<String, String> activeCollectionTitles(AppLocalizations l10n) {
    final titles = <String, String>{};
    final entries = collections;
    if (entries == null) return titles;
    for (final collection in entries) {
      if (!collection.active) continue;
      titles.putIfAbsent(collection.id, () {
        final system = collection.systemCollection;
        return system == null ? collection.displayTitle : system.label(l10n);
      });
    }
    return titles;
  }

  List<MessageCollectionEntry> get customCollections {
    final entries = collections;
    if (entries == null) {
      return const <MessageCollectionEntry>[];
    }
    return entries
        .where((collection) => collection.isCustom && collection.active)
        .toList(growable: false);
  }

  List<MessageCollectionEntry> get activeCollections {
    final entries = collections;
    if (entries == null) {
      return const <MessageCollectionEntry>[];
    }
    return entries
        .where((collection) => collection.active)
        .toList(growable: false);
  }

  Set<String> explicitActiveCollectionIdsForMessage({
    required Chat chat,
    required Message message,
  }) {
    final reference = message.collectionReference(
      isGroupChat: chat.type == ChatType.groupChat,
    );
    if (reference == null) {
      return const <String>{};
    }
    final entries = memberships;
    if (entries == null) {
      return const <String>{};
    }
    final aliases = message.referenceIds;
    final chatId = chat.chatId.trim();
    return entries
        .where(
          (entry) =>
              entry.active &&
              entry.chatId.trim() == chatId &&
              (entry.messageReferenceId == reference.value ||
                  aliases.contains(entry.messageReferenceId)),
        )
        .map((entry) => entry.collectionId)
        .toSet();
  }

  Set<String> ruleDerivedCollectionIdsForMessage({
    required Chat chat,
    required Message message,
  }) {
    if (chat.type == ChatType.groupChat ||
        message.collectionReference(isGroupChat: false) == null) {
      return const <String>{};
    }
    final activeCollectionIds = activeCollections
        .map((collection) => collection.id)
        .toSet();
    if (activeCollectionIds.isEmpty) {
      return const <String>{};
    }
    final collectionIds = <String>{};
    for (final key in chat.contactFolderAddressKeys) {
      final collectionId = contactFolderRules[key]?.trim();
      if (collectionId != null &&
          collectionId.isNotEmpty &&
          activeCollectionIds.contains(collectionId)) {
        collectionIds.add(collectionId);
      }
    }
    return collectionIds;
  }

  FoldersState copyWith({
    List<MessageCollectionEntry>? collections,
    List<MessageCollectionMembershipEntry>? memberships,
    Map<String, String>? contactFolderRules,
    Map<String, int>? unreadByFolder,
    List<FolderMessageItem>? items,
    bool clearItems = false,
    bool? canRefreshItems,
    bool? hasMoreItems,
    bool? hasMoreLocalItems,
    bool? serverHistoryChecked,
    RequestStatus? importStatus,
    bool? refreshingItems,
    bool? itemsLoading,
    bool? itemsFailed,
    String? query,
    SearchSortOrder? sortOrder,
    FoldersActionState? actionState,
    Set<FoldersActionLoading>? loadingActions,
    int? actionId,
    List<RecipientFolderRule>? recipientRules,
    List<String>? mailboxes,
    bool? ruleSaving,
    bool? ruleFailed,
  }) {
    final nextActionState = actionState ?? this.actionState;
    return FoldersState(
      recipientRules: recipientRules ?? this.recipientRules,
      mailboxes: mailboxes ?? this.mailboxes,
      ruleSaving: ruleSaving ?? this.ruleSaving,
      ruleFailed: ruleFailed ?? this.ruleFailed,
      collectionId: collectionId,
      chatId: chatId,
      collections: collections ?? this.collections,
      memberships: memberships ?? this.memberships,
      contactFolderRules: contactFolderRules ?? this.contactFolderRules,
      unreadByFolder: unreadByFolder ?? this.unreadByFolder,
      items: clearItems ? null : items ?? this.items,
      canRefreshItems: canRefreshItems ?? this.canRefreshItems,
      hasMoreItems: hasMoreItems ?? this.hasMoreItems,
      hasMoreLocalItems: hasMoreLocalItems ?? this.hasMoreLocalItems,
      serverHistoryChecked: serverHistoryChecked ?? this.serverHistoryChecked,
      importStatus: importStatus ?? this.importStatus,
      refreshingItems: refreshingItems ?? this.refreshingItems,
      itemsLoading: itemsLoading ?? this.itemsLoading,
      itemsFailed: itemsFailed ?? this.itemsFailed,
      query: query ?? this.query,
      sortOrder: sortOrder ?? this.sortOrder,
      actionState: nextActionState,
      loadingActions: loadingActions ?? this.loadingActions,
      actionId:
          actionId ??
          (nextActionState is FoldersActionFailure &&
                  nextActionState != this.actionState
              ? this.actionId + 1
              : this.actionId),
    );
  }

  @override
  List<Object?> get props => [
    recipientRules,
    mailboxes,
    ruleSaving,
    ruleFailed,
    collectionId,
    chatId,
    collections,
    memberships,
    contactFolderRules,
    unreadByFolder,
    items,
    canRefreshItems,
    hasMoreItems,
    hasMoreLocalItems,
    serverHistoryChecked,
    importStatus,
    refreshingItems,
    itemsLoading,
    itemsFailed,
    query,
    sortOrder,
    actionState,
    loadingActions,
    actionId,
  ];
}

extension FoldersStateActionLoading on FoldersState {
  bool isFolderActionLoading(FoldersActionLoading action) {
    return loadingActions.contains(action);
  }

  FoldersState markFolderActionLoading(FoldersActionLoading action) {
    if (loadingActions.contains(action)) return this;
    return copyWith(
      actionState: action,
      loadingActions: Set<FoldersActionLoading>.unmodifiable({
        ...loadingActions,
        action,
      }),
    );
  }

  FoldersState clearFolderActionLoading(FoldersActionLoading action) {
    if (!loadingActions.contains(action)) return this;
    return copyWith(
      loadingActions: Set<FoldersActionLoading>.unmodifiable(
        Set<FoldersActionLoading>.from(loadingActions)..remove(action),
      ),
    );
  }
}
