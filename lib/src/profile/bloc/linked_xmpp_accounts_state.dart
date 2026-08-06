// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'linked_xmpp_accounts_cubit.dart';

enum LinkedXmppAccountOperation { idle, saving, changingEnabled, removing }

final class LinkedXmppAccountsState {
  const LinkedXmppAccountsState({
    required this.principalJid,
    required this.passwordPersistenceAvailable,
    this.accounts = const <LinkedXmppAccount>[],
    this.statuses = const <String, LinkedXmppAccountStatus>{},
    this.passwordPersistences = const <String, LinkedXmppPasswordPersistence>{},
    this.operation = LinkedXmppAccountOperation.idle,
    this.pendingAccountJid,
    this.failure,
    this.warning,
  });

  final String principalJid;
  final bool passwordPersistenceAvailable;
  final List<LinkedXmppAccount> accounts;
  final Map<String, LinkedXmppAccountStatus> statuses;
  final Map<String, LinkedXmppPasswordPersistence> passwordPersistences;
  final LinkedXmppAccountOperation operation;
  final String? pendingAccountJid;
  final LinkedXmppAccountFailure? failure;
  final LinkedXmppAccountWarning? warning;

  bool get busy => operation != LinkedXmppAccountOperation.idle;

  bool get hasCredentialStorageFailure => passwordPersistences.values.contains(
    LinkedXmppPasswordPersistence.unavailable,
  );

  bool operationIsFor(
    LinkedXmppAccountOperation expectedOperation,
    String accountJid,
  ) => operation == expectedOperation && pendingAccountJid == accountJid;

  LinkedXmppAccountsState copyWith({
    List<LinkedXmppAccount>? accounts,
    Map<String, LinkedXmppAccountStatus>? statuses,
    Map<String, LinkedXmppPasswordPersistence>? passwordPersistences,
    LinkedXmppAccountOperation? operation,
    String? pendingAccountJid,
    bool clearPendingAccountJid = false,
    LinkedXmppAccountFailure? failure,
    bool clearFailure = false,
    LinkedXmppAccountWarning? warning,
    bool clearWarning = false,
  }) => LinkedXmppAccountsState(
    principalJid: principalJid,
    passwordPersistenceAvailable: passwordPersistenceAvailable,
    accounts: List<LinkedXmppAccount>.unmodifiable(accounts ?? this.accounts),
    statuses: Map<String, LinkedXmppAccountStatus>.unmodifiable(
      statuses ?? this.statuses,
    ),
    passwordPersistences:
        Map<String, LinkedXmppPasswordPersistence>.unmodifiable(
          passwordPersistences ?? this.passwordPersistences,
        ),
    operation: operation ?? this.operation,
    pendingAccountJid: clearPendingAccountJid
        ? null
        : pendingAccountJid ?? this.pendingAccountJid,
    failure: clearFailure ? null : failure ?? this.failure,
    warning: clearWarning ? null : warning ?? this.warning,
  );
}
