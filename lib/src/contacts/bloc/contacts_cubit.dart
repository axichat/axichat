// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:equatable/equatable.dart';
import 'package:sqlite3/common.dart' show SqliteException;
import 'package:uuid/uuid.dart';

part 'contacts_state.dart';

class ContactsCubit extends Cubit<ContactsState> {
  ContactsCubit({required XmppService xmppService, EmailService? emailService})
    : _xmppService = xmppService,
      _emailService = emailService,
      super(const ContactsState()) {
    _contactsSubscription = _listenToContacts();
    _rosterAccountsSubscription = _xmppService
        .contactRosterAccountsStream()
        .listen((accounts) {
          _rosterAccounts = accounts;
          _resetWindow();
        });
  }

  final XmppService _xmppService;
  EmailService? _emailService;
  late StreamSubscription<List<ContactDirectoryEntry>> _contactsSubscription;
  late final StreamSubscription<Set<String>> _rosterAccountsSubscription;
  List<ContactDirectoryEntry>? _items;
  Set<String>? _rosterAccounts;
  var _criteria = const ContactsViewCriteria();
  final _contactAdds = <Future<ContactActionState>>{};

  static const _pageSize = 50;
  int _limit = _pageSize;
  final _openDetails = <Object, String>{};

  void Function() includeContactDetails(ContactDirectoryEntry contact) {
    final token = Object();
    _openDetails[token] = contact.address;
    if (state.directoryStatus.isFailure ||
        contact.hasUnloadedDetails ||
        _items?.any(
              (entry) =>
                  entry.address == contact.address &&
                  entry.linkedAccountJid == null &&
                  entry.hasUnloadedDetails,
            ) ==
            true) {
      _reloadContacts();
    }
    return () => _openDetails.remove(token);
  }

  StreamSubscription<List<ContactDirectoryEntry>> _listenToContacts() =>
      _xmppService
          .contactDirectoryStream(
            detailWindow: (entries) => {
              ..._openDetails.values,
              for (final entry in _applyCriteria(
                entries,
                _criteria,
              ).take(_limit))
                if (entry.linkedAccountJid == null) entry.address,
            },
          )
          .listen(
            _handleContacts,
            onError: _handleDirectoryError,
            onDone: () {
              if (state.directoryStatus.isNone ||
                  state.directoryStatus.isLoading) {
                emit(state.copyWith(directoryStatus: RequestStatus.failure));
              }
            },
          );

  void _handleDirectoryError(Object error, StackTrace stack) {
    if (error is! XmppException &&
        error is! SqliteException &&
        error is! DriftRemoteException &&
        error is! TimeoutException) {
      Error.throwWithStackTrace(error, stack);
    }
    emit(state.copyWith(directoryStatus: RequestStatus.failure));
  }

  void _resetWindow() {
    _limit = _pageSize;
    _emitViewState();
    _loadWindow();
  }

  void _loadWindow() {
    if (state.visibleItems?.any((item) => item.hasUnloadedDetails) == true) {
      _reloadContacts();
    }
  }

  void refreshFailedDirectory() {
    if (state.directoryStatus.isFailure) _reloadContacts();
  }

  void _reloadContacts() {
    emit(state.copyWith(directoryStatus: RequestStatus.loading));
    unawaited(_contactsSubscription.cancel());
    _contactsSubscription = _listenToContacts();
  }

  void loadMore() {
    if (!state.hasMore) return;
    _limit += _pageSize;
    _emitViewState();
    _loadWindow();
  }

  void updateEmailService(EmailService? emailService) {
    _emailService = emailService;
  }

  @override
  Future<void> close() async {
    await _contactsSubscription.cancel();
    await _rosterAccountsSubscription.cancel();
    await Future.wait(_contactAdds);
    return super.close();
  }

  void updateCriteria({
    required String query,
    SearchFilterId? filterId,
    String? accountJid,
  }) {
    final next = ContactsViewCriteria(
      query: query.trim().toLowerCase(),
      sort: _criteria.sort,
      filterId: filterId,
      accountJid: accountJid,
    );
    if (next == _criteria) {
      return;
    }
    _criteria = next;
    _resetWindow();
  }

  void setSort(ContactsSortOrder sort) {
    if (_criteria.sort == sort) return;
    _criteria = ContactsViewCriteria(
      query: _criteria.query,
      filterId: _criteria.filterId,
      accountJid: _criteria.accountJid,
      sort: sort,
    );
    _resetWindow();
  }

  Future<String> openLinkedRosterConversation(
    ContactDirectoryEntry contact,
  ) async {
    final accountJid = contact.linkedAccountJid;
    if (accountJid == null) throw XmppContactDirectoryException();
    final chat = await _xmppService.loadLinkedRosterConversation(
      accountJid: accountJid,
      peerJid: contact.address,
    );
    return chat.chatId;
  }

  Future<List<ConversationAccountChoice>> xmppRosterChoices() =>
      _xmppService.xmppConversationAccountChoices();

  Future<bool> isRosterRoom(String accountJid, String peerJid) =>
      _xmppService.isRosterRoom(accountJid: accountJid, peerJid: peerJid);

  Future<ContactActionState?> addContact({
    required String address,
    String? displayName,
    required MessageTransport transport,
    String? accountJid,
    RosterContactAddAttempt? attempt,
  }) async {
    final normalized = transport.acceptsContactAddress(address)
        ? transport.addressKey(address)
        : null;
    if (normalized == null) {
      final failure = ContactActionFailure(
        action: ContactActionType.addContact,
        address: address.trim(),
        reason: ContactFailureReason.invalidAddress,
      );
      emit(state.copyWith(actionState: failure));
      return failure;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.addContact,
      address: normalized,
      accountJid: accountJid,
    );
    if (state.isContactAddressLoading(normalized, accountJid: accountJid)) {
      return null;
    }
    emit(state.markContactActionLoading(loading));
    final operation = _saveContact(
      loading: loading,
      title: _trimmedText(displayName),
      transport: transport,
      attempt: attempt,
    );
    _contactAdds.add(operation);
    try {
      return await operation;
    } finally {
      _contactAdds.remove(operation);
    }
  }

  Future<ContactActionState> _saveContact({
    required ContactActionLoading loading,
    required String? title,
    required MessageTransport transport,
    required RosterContactAddAttempt? attempt,
  }) async {
    final address = loading.address;
    ContactActionState? result;
    ContactActionFailure failure(ContactFailureReason reason) =>
        ContactActionFailure(
          reason: reason,
          action: loading.action,
          address: address,
        );
    try {
      if (transport.isXmpp) {
        final account = loading.accountJid;
        if (account == null || !_xmppService.isRosterEditable(account)) {
          return result = failure(ContactFailureReason.rosterUnavailable);
        }
        final added = await _xmppService.addRosterContact(
          accountJid: account,
          jid: address,
          title: title,
          attempt: attempt,
        );
        switch (added) {
          case RosterContactAddResult.added:
            break;
          case RosterContactAddResult.alreadyExists:
            return result = failure(ContactFailureReason.alreadyInRoster);
          case RosterContactAddResult.room:
            return result = failure(ContactFailureReason.room);
        }
      } else {
        final emailService = _emailService;
        if (emailService == null) {
          return result = failure(ContactFailureReason.unavailable);
        }
        await emailService.addContactAddress(
          address: address,
          displayName: title,
        );
        if (title != null) {
          try {
            await _xmppService.setContactDisplayNameOverride(
              address: address,
              displayName: title,
            );
          } on XmppException {
            return result = failure(ContactFailureReason.updateFailed);
          }
        }
      }
      return result = ContactActionSuccess(
        action: loading.action,
        address: address,
      );
    } on XmppRosterNameMismatchException catch (error) {
      return result = ContactActionFailure(
        action: loading.action,
        address: address,
        reason: ContactFailureReason.rosterNameMismatch,
        savedRosterName: error.savedName,
      );
    } on XmppException {
      if (transport.isXmpp && attempt?.membershipConfirmed == true) {
        return result = failure(ContactFailureReason.rosterAddIncomplete);
      }
      return result = failure(ContactFailureReason.addFailed);
    } on EmailServiceException {
      return result = failure(ContactFailureReason.addFailed);
    } on EmailProvisioningException {
      return result = failure(ContactFailureReason.addFailed);
    } on DeltaChatException {
      return result = failure(ContactFailureReason.addFailed);
    } finally {
      emit(
        state.clearContactActionLoading(loading).copyWith(actionState: result),
      );
    }
  }

  Future<void> removeContact(ContactDirectoryEntry contact) async {
    final normalized = contactDirectoryAddressKey(contact.address);
    if (normalized.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.removeContact,
            address: contact.address,
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.removeContact,
      address: normalized,
      accountJid: contact.linkedAccountJid,
    );
    if (state.isContactAddressLoading(
      normalized,
      accountJid: contact.linkedAccountJid,
    )) {
      return;
    }
    emit(state.markContactActionLoading(loading));
    try {
      if (contact.linkedAccountJid case final accountJid?) {
        await _xmppService.setLinkedRosterContact(
          accountJid: accountJid,
          peerJid: normalized,
          contact: false,
        );
      } else {
        await _xmppService.removeSavedContact(address: normalized);
      }
    } on XmppException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.removeContact,
                address: normalized,
                reason: ContactFailureReason.removeFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.removeContact,
              address: normalized,
            ),
          ),
    );
  }

  Future<bool> addManualContact({
    required String address,
    String? displayName,
  }) async {
    final normalized = _normalizedContactAddress(address);
    if (normalized == null) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.addManual,
            address: address.trim(),
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return false;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.addManual,
      address: normalized,
    );
    if (state.isContactAddressLoading(normalized)) return false;
    emit(state.markContactActionLoading(loading));
    try {
      await _xmppService.addManualContact(
        address: normalized,
        displayName: displayName,
      );
    } on XmppContactDirectoryException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.addManual,
                address: normalized,
                reason: ContactFailureReason.addFailed,
              ),
            ),
      );
      return false;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.addManual,
              address: normalized,
            ),
          ),
    );
    return true;
  }

  Future<void> removeManualContact({
    required ContactDirectoryEntry contact,
  }) async {
    final addressKey = contactDirectoryAddressKey(contact.address);
    if (addressKey.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.removeManual,
            address: contact.address,
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.removeManual,
      address: addressKey,
    );
    if (state.isContactAddressLoading(addressKey)) return;
    emit(state.markContactActionLoading(loading));
    try {
      await _xmppService.deactivatePrivateContact(address: contact.address);
    } on XmppContactDirectoryException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.removeManual,
                address: contact.address,
                reason: ContactFailureReason.removeFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.removeManual,
              address: contact.address,
            ),
          ),
    );
  }

  Future<void> addEmailContact({
    required String address,
    String? displayName,
  }) async {
    final normalized = _normalizedContactAddress(address);
    if (normalized == null) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.addEmail,
            address: address.trim(),
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.addEmail,
      address: normalized,
    );
    if (state.isContactAddressLoading(normalized)) return;
    emit(state.markContactActionLoading(loading));
    final emailService = _emailService;
    if (emailService == null) {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.addEmail,
                address: normalized,
                reason: ContactFailureReason.unavailable,
              ),
            ),
      );
      return;
    }
    try {
      await emailService.addContactAddress(
        address: normalized,
        displayName: displayName,
      );
    } on EmailServiceException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.addEmail,
                address: normalized,
                reason: ContactFailureReason.addFailed,
              ),
            ),
      );
      return;
    } on EmailProvisioningException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.addEmail,
                address: normalized,
                reason: ContactFailureReason.addFailed,
              ),
            ),
      );
      return;
    } on DeltaChatException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.addEmail,
                address: normalized,
                reason: ContactFailureReason.addFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.addEmail,
              address: normalized,
            ),
          ),
    );
  }

  Future<void> setFavorited({
    required ContactDirectoryEntry contact,
    required bool favorited,
  }) async {
    if (contact.linkedAccountJid != null) return;
    final normalized = contactDirectoryAddressKey(contact.address);
    if (normalized.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: favorited
                ? ContactActionType.favorite
                : ContactActionType.unfavorite,
            address: normalized,
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return;
    }
    final action = favorited
        ? ContactActionType.favorite
        : ContactActionType.unfavorite;
    final loading = ContactActionLoading(action: action, address: normalized);
    if (state.isContactAddressLoading(normalized)) return;
    emit(state.markContactActionLoading(loading));
    final previous = _currentContact(contact.directoryKey);
    final optimistic = previous?.withFavorited(favorited);
    if (optimistic != null) _replaceContact(optimistic);
    try {
      await _xmppService.setContactFavorited(
        address: normalized,
        favorited: favorited,
      );
    } on XmppContactDirectoryException {
      if (previous != null &&
          _currentContact(previous.directoryKey) == optimistic) {
        _replaceContact(previous);
      }
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: action,
                address: normalized,
                reason: ContactFailureReason.updateFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: action,
              address: normalized,
            ),
          ),
    );
  }

  Future<bool> renameContact({
    required ContactDirectoryEntry contact,
    required String displayName,
  }) async {
    final trimmed = displayName.trim();
    final action = trimmed.isEmpty
        ? ContactActionType.resetRename
        : ContactActionType.rename;
    final normalized = contactDirectoryAddressKey(contact.address);
    if (normalized.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: action,
            address: normalized,
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return false;
    }
    final loading = ContactActionLoading(
      action: action,
      address: normalized,
      accountJid: contact.linkedAccountJid,
    );
    if (state.isContactAddressLoading(
      normalized,
      accountJid: contact.linkedAccountJid,
    )) {
      return false;
    }
    emit(state.markContactActionLoading(loading));
    try {
      if (contact.linkedAccountJid case final accountJid?) {
        await _xmppService.renameLinkedRosterContact(
          accountJid: accountJid,
          peerJid: normalized,
          title: trimmed,
        );
      } else if (contact.hasXmppRoster) {
        await _xmppService.renameRosterContact(jid: normalized, title: trimmed);
      } else {
        await _xmppService.setContactDisplayNameOverride(
          address: normalized,
          displayName: trimmed.isEmpty ? null : trimmed,
        );
      }
    } on XmppException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: action,
                address: normalized,
                reason: ContactFailureReason.updateFailed,
              ),
            ),
      );
      return false;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: action,
              address: normalized,
            ),
          ),
    );
    return true;
  }

  Future<bool> resetContactDisplayName({
    required ContactDirectoryEntry contact,
  }) => renameContact(contact: contact, displayName: '');

  Future<void> setContactFolderRule({
    required String address,
    required String collectionId,
  }) async {
    final normalized = contactDirectoryAddressKey(address);
    final trimmedCollectionId = collectionId.trim();
    if (normalized.isEmpty || trimmedCollectionId.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.setFolderRule,
            address: normalized,
            collectionId: trimmedCollectionId,
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.setFolderRule,
      address: normalized,
      collectionId: trimmedCollectionId,
    );
    if (state.isContactAddressLoading(normalized)) return;
    emit(state.markContactActionLoading(loading));
    try {
      await _xmppService.setContactFolderRule(
        address: normalized,
        collectionId: trimmedCollectionId,
      );
    } on XmppContactDirectoryException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.setFolderRule,
                address: normalized,
                collectionId: trimmedCollectionId,
                reason: ContactFailureReason.updateFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.setFolderRule,
              address: normalized,
              collectionId: trimmedCollectionId,
            ),
          ),
    );
  }

  Future<void> clearContactFolderRule({required String address}) async {
    final normalized = contactDirectoryAddressKey(address);
    final collectionId = state.folderCollectionForAddress(normalized);
    if (normalized.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.clearFolderRule,
            address: normalized,
            reason: ContactFailureReason.invalidAddress,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.clearFolderRule,
      address: normalized,
      collectionId: collectionId,
    );
    if (state.isContactAddressLoading(normalized)) return;
    emit(state.markContactActionLoading(loading));
    try {
      await _xmppService.clearContactFolderRule(address: normalized);
    } on XmppContactDirectoryException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.clearFolderRule,
                address: normalized,
                collectionId: collectionId,
                reason: ContactFailureReason.updateFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.clearFolderRule,
              address: normalized,
              collectionId: collectionId,
            ),
          ),
    );
  }

  Future<void> removeEmailContact({
    required String address,
    required List<String> nativeIds,
  }) async {
    final normalized = contactDirectoryAddressKey(address);
    final emailService = _emailService;
    if (emailService == null) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.removeEmail,
            address: normalized,
            reason: ContactFailureReason.unavailable,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.removeEmail,
      address: normalized,
    );
    if (state.isContactAddressLoading(normalized)) return;
    emit(state.markContactActionLoading(loading));
    try {
      await emailService.deleteContactsByNativeIds(nativeIds);
    } on EmailServiceException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.removeEmail,
                address: normalized,
                reason: ContactFailureReason.removeFailed,
              ),
            ),
      );
      return;
    } on EmailProvisioningException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.removeEmail,
                address: normalized,
                reason: ContactFailureReason.removeFailed,
              ),
            ),
      );
      return;
    } on DeltaChatException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.removeEmail,
                address: normalized,
                reason: ContactFailureReason.removeFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.removeEmail,
              address: normalized,
            ),
          ),
    );
  }

  void _handleContacts(List<ContactDirectoryEntry> items) {
    _items = List<ContactDirectoryEntry>.unmodifiable(items);
    _emitViewState(directoryStatus: RequestStatus.success);
  }

  void _emitViewState({RequestStatus? directoryStatus}) {
    final items = _items;
    final matches = items == null ? null : _applyCriteria(items, _criteria);
    emit(
      state.copyWith(
        items: items,
        directoryStatus: directoryStatus,
        visibleItems: matches?.take(_limit).toList(growable: false),
        hasMore: matches != null && matches.length > _limit,
        criteria: _criteria,
      ),
    );
  }

  Future<bool> saveContactDetailField({
    required ContactDirectoryEntry contact,
    ContactDetailFieldEntry? field,
    required ContactDetailFieldKind kind,
    required String value,
  }) async {
    final normalized = contactDirectoryAddressKey(contact.address);
    final trimmed = value.trim();
    if (normalized.isEmpty || trimmed.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.setContactField,
            address: normalized,
            reason: ContactFailureReason.updateFailed,
          ),
        ),
      );
      return false;
    }
    final fieldId = field?.fieldId ?? const Uuid().v4();
    final loading = ContactActionLoading(
      action: ContactActionType.setContactField,
      address: normalized,
      collectionId: fieldId,
    );
    if (state.isContactActionLoading(
      action: ContactActionType.setContactField,
      address: normalized,
      collectionId: fieldId,
    )) {
      return false;
    }
    emit(state.markContactActionLoading(loading));
    try {
      await _xmppService.setContactDetailField(
        address: normalized,
        fieldId: fieldId,
        kind: kind,
        label: field?.label,
        value: trimmed,
        sortOrder: field?.sortOrder ?? contact.detailFields.length,
      );
    } on XmppContactDirectoryException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.setContactField,
                address: normalized,
                reason: ContactFailureReason.updateFailed,
              ),
            ),
      );
      return false;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.setContactField,
              address: normalized,
              collectionId: fieldId,
            ),
          ),
    );
    return true;
  }

  Future<void> removeContactDetailField({
    required ContactDirectoryEntry contact,
    required ContactDetailFieldEntry field,
  }) async {
    final normalized = contactDirectoryAddressKey(contact.address);
    if (normalized.isEmpty) {
      emit(
        state.copyWith(
          actionState: ContactActionFailure(
            action: ContactActionType.removeContactField,
            address: normalized,
            reason: ContactFailureReason.updateFailed,
          ),
        ),
      );
      return;
    }
    final loading = ContactActionLoading(
      action: ContactActionType.removeContactField,
      address: normalized,
      collectionId: field.fieldId,
    );
    if (state.isContactActionLoading(
      action: ContactActionType.removeContactField,
      address: normalized,
      collectionId: field.fieldId,
    )) {
      return;
    }
    emit(state.markContactActionLoading(loading));
    try {
      await _xmppService.removeContactDetailField(
        address: normalized,
        field: field,
      );
    } on XmppContactDirectoryException {
      emit(
        state
            .clearContactActionLoading(loading)
            .copyWith(
              actionState: ContactActionFailure(
                action: ContactActionType.removeContactField,
                address: normalized,
                reason: ContactFailureReason.updateFailed,
              ),
            ),
      );
      return;
    }
    emit(
      state
          .clearContactActionLoading(loading)
          .copyWith(
            actionState: ContactActionSuccess(
              action: ContactActionType.removeContactField,
              address: normalized,
              collectionId: field.fieldId,
            ),
          ),
    );
  }

  ContactDirectoryEntry? _currentContact((String?, String) key) =>
      _items?.where((item) => item.directoryKey == key).firstOrNull;

  void _replaceContact(ContactDirectoryEntry contact) {
    final items = _items;
    if (items == null) return;
    _items = List<ContactDirectoryEntry>.unmodifiable(
      items.map(
        (item) => item.directoryKey == contact.directoryKey ? contact : item,
      ),
    );
    _emitViewState();
  }

  List<ContactDirectoryEntry> _applyCriteria(
    List<ContactDirectoryEntry> items,
    ContactsViewCriteria criteria,
  ) {
    Iterable<ContactDirectoryEntry> filtered = items.where(
      (item) => item.isSavedContact,
    );
    final rosterAccounts = _rosterAccounts;
    if (criteria.accountJid case final accountJid?) {
      if (rosterAccounts != null && !rosterAccounts.contains(accountJid)) {
        filtered = filtered.where((item) => item.hasEmailContact);
      } else if (accountJid == _xmppService.myJid) {
        filtered = filtered.where((item) => item.linkedAccountJid == null);
      } else {
        filtered = filtered.where(
          (item) => item.linkedAccountJid == accountJid,
        );
      }
    }
    filtered = switch (criteria.filterId ?? SearchFilterId.all) {
      SearchFilterId.favorites => filtered.where((item) => item.favorited),
      SearchFilterId.xmpp => filtered.where((item) => item.hasXmppRoster),
      SearchFilterId.email => filtered.where((item) => item.hasEmailContact),
      _ => filtered,
    };
    if (criteria.query.isNotEmpty) {
      filtered = filtered.where((item) => _matchesQuery(item, criteria.query));
    }
    final sorted = filtered.toList();
    sorted.sort((a, b) {
      final byDate = switch (criteria.sort) {
        ContactsSortOrder.alphabetical => 0,
        ContactsSortOrder.recentlyAdded => _compareContactDates(
          a.addedAt,
          b.addedAt,
        ),
        ContactsSortOrder.recentlyMessaged => _compareContactDates(
          a.lastMessageAt,
          b.lastMessageAt,
        ),
      };
      if (byDate != 0) return byDate;
      final byName = a.displayName.toLowerCase().compareTo(
        b.displayName.toLowerCase(),
      );
      if (byName != 0) return byName;
      final byAddress = a.address.compareTo(b.address);
      if (byAddress != 0) return byAddress;
      return switch ((a.linkedAccountJid, b.linkedAccountJid)) {
        (null, null) => 0,
        (null, _) => -1,
        (_, null) => 1,
        (final String first, final String second) => first.compareTo(second),
      };
    });
    return sorted;
  }

  int _compareContactDates(DateTime? a, DateTime? b) => switch ((a, b)) {
    (null, null) => 0,
    (null, _) => 1,
    (_, null) => -1,
    (final DateTime first, final DateTime second) => second.compareTo(first),
  };

  bool _matchesQuery(ContactDirectoryEntry item, String query) {
    final values = <String>[
      item.displayName,
      item.address,
      ?item.linkedAccountJid,
      if (item.displayNameOverride?.trim().isNotEmpty == true)
        item.displayNameOverride!,
      if (item.xmppTitle?.trim().isNotEmpty == true) item.xmppTitle!,
      if (item.emailDisplayName?.trim().isNotEmpty == true)
        item.emailDisplayName!,
    ];
    for (final value in values) {
      if (value.toLowerCase().contains(query)) {
        return true;
      }
    }
    return false;
  }
}

String? _trimmedText(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

extension ContactTransportSuggestions on ContactDirectoryEntry {
  bool supportsContactTransport(MessageTransport? transport) =>
      switch (transport) {
        MessageTransport.email => hasEmailContact || address.isAxiJid,
        MessageTransport.xmpp => hasXmppRoster || address.isAxiJid,
        null => false,
      };
}

String? _normalizedContactAddress(String address) {
  final bare = validatedRosterAddress(address);
  if (bare == null || bare.trim().isEmpty) {
    return null;
  }
  final local = addressLocalPart(bare);
  final domain = addressDomainPart(bare);
  if (local == null || local.isEmpty || domain == null || domain.isEmpty) {
    return null;
  }
  final normalized = normalizedAddressValue(bare);
  if (normalized == null || normalized.isEmpty) {
    return null;
  }
  if (!normalized.isValidEmailAddress) {
    return null;
  }
  return normalized;
}
