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
  final List<DraftSyncIssueEntry> syncIssues;

  final Set<String> sendingOwnerIds;
  final Set<int> sendingDraftIds;
  final Set<(String, int)> retryingSyncItems;

  List<String> get accountJids => [
    ...{
      for (final draft in items ?? const <Draft>[])
        for (final recipient in draft.recipients.values) ?recipient._accountKey,
    },
  ]..sort();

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

extension on DraftRecipientData {
  MessageTransport? get _accountTransport => switch (kind) {
    DraftRecipientKind.xmpp => MessageTransport.xmpp,
    DraftRecipientKind.email => MessageTransport.email,
    DraftRecipientKind.address || DraftRecipientKind.legacy => null,
  };

  String? get _accountKey => switch (kind) {
    DraftRecipientKind.xmpp => MessageTransport.xmpp.addressKey(accountJid),
    DraftRecipientKind.email => MessageTransport.email.addressKey(
      accountAddress,
    ),
    DraftRecipientKind.address || DraftRecipientKind.legacy => null,
  };

  bool _matchesAccount(String account) {
    final selectedKey = _accountTransport?.addressKey(account);
    return selectedKey != null && _accountKey == selectedKey;
  }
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
