// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'draft_cubit.dart';

sealed class DraftState extends Equatable {
  const DraftState({
    required this.items,
    required this.visibleItems,
    required this.syncIssues,
    this.sendingOwnerIds = const <String>{},
    this.sendingDraftIds = const <int>{},
    this.retryingSyncItems = const <(String, int)>{},
  });

  final List<Draft>? items;
  final List<Draft>? visibleItems;
  final List<DraftReplicaValue> syncIssues;

  Iterable<DraftReplicaValue> syncIssuesForDraft(Draft draft) =>
      syncIssues.where(
        (issue) =>
            issue.kind == DraftReplicaKind.content &&
            issue.draftSyncId == draft.draftSyncId &&
            draft.draftHeadItemIds.contains(issue.itemId),
      );

  Iterable<DraftReplicaValue> get syncIssuesWithoutDraft => syncIssues.where(
    (issue) => !(items ?? const <Draft>[]).any(
      (draft) =>
          issue.kind == DraftReplicaKind.content &&
          issue.draftSyncId == draft.draftSyncId &&
          draft.draftHeadItemIds.contains(issue.itemId),
    ),
  );
  final Set<String> sendingOwnerIds;
  final Set<int> sendingDraftIds;
  final Set<(String, int)> retryingSyncItems;

  bool isSendingOwner(String ownerId) => sendingOwnerIds.contains(ownerId);

  @override
  List<Object?> get props => [
    items,
    visibleItems,
    syncIssues,
    sendingOwnerIds,
    sendingDraftIds,
    retryingSyncItems,
  ];
}

final class DraftsAvailable extends DraftState {
  const DraftsAvailable({
    required super.items,
    required super.visibleItems,
    required super.syncIssues,
    super.sendingOwnerIds,
    super.sendingDraftIds,
    super.retryingSyncItems,
  });
}

final class DraftSaveComplete extends DraftState {
  const DraftSaveComplete({
    required super.items,
    required super.visibleItems,
    required super.syncIssues,
    super.sendingOwnerIds,
    super.sendingDraftIds,
    super.retryingSyncItems,
    this.autoSaved = false,
  });

  final bool autoSaved;

  @override
  List<Object?> get props => [...super.props, autoSaved];
}

final class DraftSending extends DraftState {
  const DraftSending({
    required super.items,
    required super.visibleItems,
    required super.syncIssues,
    super.sendingOwnerIds,
    super.sendingDraftIds,
    super.retryingSyncItems,
    this.ownerId,
    this.preparing = false,
  });

  final String? ownerId;
  final bool preparing;

  @override
  List<Object?> get props => [...super.props, ownerId, preparing];
}

final class DraftSendComplete extends DraftState {
  const DraftSendComplete({
    required super.items,
    required super.visibleItems,
    required super.syncIssues,
    super.sendingOwnerIds,
    super.sendingDraftIds,
    super.retryingSyncItems,
    this.ownerId,
    this.remainingDraft,
    this.localPersistenceFailed = false,
  });

  final String? ownerId;
  final Draft? remainingDraft;
  final bool localPersistenceFailed;

  @override
  List<Object?> get props => [
    ...super.props,
    ownerId,
    remainingDraft,
    localPersistenceFailed,
  ];
}

final class DraftFailure extends DraftState {
  const DraftFailure(
    this.type, {
    required super.items,
    required super.visibleItems,
    required super.syncIssues,
    super.sendingOwnerIds,
    super.sendingDraftIds,
    super.retryingSyncItems,
    this.ownerId,
    this.remainingDraft,
    this.partialSend = false,
  });

  final DraftSendFailureType type;
  final String? ownerId;
  final Draft? remainingDraft;
  final bool partialSend;

  @override
  List<Object?> get props => [
    type,
    ...super.props,
    ownerId,
    remainingDraft,
    partialSend,
  ];
}
