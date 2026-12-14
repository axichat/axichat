// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'contacts_cubit.dart';

enum ContactsSortOrder { alphabetical, recentlyAdded, recentlyMessaged }

final class ContactsViewCriteria extends Equatable {
  const ContactsViewCriteria({
    this.query = '',
    this.sort = ContactsSortOrder.alphabetical,
    this.filterId,
    this.accountJid,
  });

  final String query;
  final ContactsSortOrder sort;
  final SearchFilterId? filterId;
  final String? accountJid;

  @override
  List<Object?> get props => [query, sort, filterId, accountJid];
}

enum ContactActionType {
  addContact,
  removeContact,
  addManual,
  removeManual,
  addEmail,
  removeEmail,
  favorite,
  unfavorite,
  rename,
  resetRename,
  setContactField,
  removeContactField,
  setFolderRule,
  clearFolderRule,
}

enum ContactFailureReason {
  invalidAddress,
  room,
  alreadyInRoster,
  rosterNameMismatch,
  rosterAddIncomplete,
  rosterUnavailable,
  unavailable,
  addFailed,
  removeFailed,
  updateFailed,
}

sealed class ContactActionState extends Equatable {
  const ContactActionState();
}

final class ContactActionIdle extends ContactActionState {
  const ContactActionIdle();

  @override
  List<Object?> get props => const [];
}

final class ContactActionLoading extends ContactActionState {
  const ContactActionLoading({
    required this.action,
    required this.address,
    this.collectionId,
    this.accountJid,
  });

  final ContactActionType action;
  final String address;
  final String? collectionId;
  final String? accountJid;

  @override
  List<Object?> get props => [action, address, collectionId, accountJid];
}

final class ContactActionSuccess extends ContactActionState {
  const ContactActionSuccess({
    required this.action,
    required this.address,
    this.collectionId,
  });

  final ContactActionType action;
  final String address;
  final String? collectionId;

  @override
  List<Object?> get props => [action, address, collectionId];
}

final class ContactActionFailure extends ContactActionState {
  const ContactActionFailure({
    required this.action,
    required this.address,
    required this.reason,
    this.collectionId,
    this.savedRosterName,
  });

  final ContactActionType action;
  final String address;
  final ContactFailureReason reason;
  final String? collectionId;
  final String? savedRosterName;

  @override
  List<Object?> get props => [
    action,
    address,
    reason,
    collectionId,
    savedRosterName,
  ];
}

final class ContactsState extends Equatable {
  const ContactsState({
    this.items,
    this.hasMore = false,
    this.directoryStatus = RequestStatus.none,
    this.visibleItems,
    this.criteria = const ContactsViewCriteria(),
    this.actionState = const ContactActionIdle(),
    this.loadingActions = const <ContactActionLoading>{},
    this.actionId = 0,
  });

  final List<ContactDirectoryEntry>? items;
  final bool hasMore;
  final RequestStatus directoryStatus;
  final List<ContactDirectoryEntry>? visibleItems;
  final ContactsViewCriteria criteria;
  final ContactActionState actionState;
  final Set<ContactActionLoading> loadingActions;
  final int actionId;

  bool get isFiltered =>
      criteria.query.isNotEmpty ||
      (criteria.filterId != null && criteria.filterId != SearchFilterId.all);

  ContactDirectoryEntry? contactForDetails(ContactDirectoryEntry selected) {
    final key = selected.directoryKey;
    return items?.where((entry) => entry.directoryKey == key).firstOrNull;
  }

  String? folderCollectionForAddress(String address) {
    final addressKey = contactDirectoryAddressKey(address);
    if (addressKey.isEmpty) return null;
    for (final contact in items ?? const <ContactDirectoryEntry>[]) {
      if (contact.linkedAccountJid == null &&
          contactDirectoryAddressKey(contact.address) == addressKey) {
        return contact.folderCollectionId;
      }
    }
    return null;
  }

  ContactsState copyWith({
    List<ContactDirectoryEntry>? items,
    bool? hasMore,
    RequestStatus? directoryStatus,
    List<ContactDirectoryEntry>? visibleItems,
    ContactsViewCriteria? criteria,
    ContactActionState? actionState,
    Set<ContactActionLoading>? loadingActions,
    int? actionId,
  }) {
    final nextActionState = actionState ?? this.actionState;
    return ContactsState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      directoryStatus: directoryStatus ?? this.directoryStatus,
      visibleItems: visibleItems ?? this.visibleItems,
      criteria: criteria ?? this.criteria,
      actionState: nextActionState,
      loadingActions: loadingActions ?? this.loadingActions,
      actionId:
          actionId ??
          (nextActionState is ContactActionFailure &&
                  nextActionState != this.actionState
              ? this.actionId + 1
              : this.actionId),
    );
  }

  @override
  List<Object?> get props => [
    items,
    directoryStatus,
    hasMore,
    visibleItems,
    criteria,
    actionState,
    loadingActions,
    actionId,
  ];
}

extension ContactsStateActionLoading on ContactsState {
  bool isContactActionLoading({
    required ContactActionType action,
    required String address,
    String? collectionId,
    String? accountJid,
  }) {
    final addressKey = contactDirectoryAddressKey(address);
    return addressKey.isNotEmpty &&
        loadingActions.any(
          (loading) =>
              loading.action == action &&
              loading.accountJid == accountJid &&
              contactDirectoryAddressKey(loading.address) == addressKey &&
              (collectionId == null || loading.collectionId == collectionId),
        );
  }

  bool isContactAddressLoading(String address, {String? accountJid}) {
    final addressKey = contactDirectoryAddressKey(address);
    return addressKey.isNotEmpty &&
        loadingActions.any(
          (action) =>
              action.accountJid == accountJid &&
              contactDirectoryAddressKey(action.address) == addressKey,
        );
  }

  ContactsState markContactActionLoading(ContactActionLoading action) {
    if (loadingActions.contains(action)) return this;
    return copyWith(
      actionState: action,
      loadingActions: Set<ContactActionLoading>.unmodifiable({
        ...loadingActions,
        action,
      }),
    );
  }

  ContactsState clearContactActionLoading(ContactActionLoading action) {
    if (!loadingActions.contains(action)) return this;
    return copyWith(
      loadingActions: Set<ContactActionLoading>.unmodifiable(
        Set<ContactActionLoading>.from(loadingActions)..remove(action),
      ),
    );
  }
}
