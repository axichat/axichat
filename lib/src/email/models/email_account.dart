// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:equatable/equatable.dart';

class EmailAccount {
  const EmailAccount({required this.address, required this.password});

  final String address;
  final String password;
}

enum EmailSendingAvailability {
  available,
  subscriptionRequired,
  authenticationRequired,
  unavailable,
}

enum ExternalEmailAccountStatus { connected, authenticationRequired }

final class ExternalEmailAccountSummary extends Equatable {
  const ExternalEmailAccountSummary({
    required this.address,
    required this.status,
  });

  final String address;
  final ExternalEmailAccountStatus status;

  @override
  List<Object?> get props => <Object?>[address, status];
}

final class ExternalEmailAccountsSnapshot extends Equatable {
  ExternalEmailAccountsSnapshot(Iterable<ExternalEmailAccountSummary> accounts)
    : accounts = List<ExternalEmailAccountSummary>.unmodifiable(accounts);

  static const ExternalEmailAccountsSnapshot empty =
      ExternalEmailAccountsSnapshot._(<ExternalEmailAccountSummary>[]);

  const ExternalEmailAccountsSnapshot._(this.accounts);

  final List<ExternalEmailAccountSummary> accounts;

  ExternalEmailAccountSummary? accountFor(String address) {
    for (final account in accounts) {
      if (sameBareAddress(account.address, address)) return account;
    }
    return null;
  }

  @override
  List<Object?> get props => <Object?>[accounts];
}

enum ExternalEmailAccountFailure implements Exception {
  invalidAddress,
  missingPassword,
  duplicate,
  principalAddress,
  authentication,
  configuration,
  unavailable;

  String resolve(AppLocalizations l10n) => switch (this) {
    ExternalEmailAccountFailure.invalidAddress =>
      l10n.externalEmailAccountInvalidAddress,
    ExternalEmailAccountFailure.missingPassword =>
      l10n.externalEmailAccountMissingPassword,
    ExternalEmailAccountFailure.duplicate => l10n.externalEmailAccountDuplicate,
    ExternalEmailAccountFailure.principalAddress =>
      l10n.externalEmailAccountPrincipalAddress,
    ExternalEmailAccountFailure.authentication =>
      l10n.externalEmailAccountAuthenticationFailed,
    ExternalEmailAccountFailure.configuration =>
      l10n.externalEmailAccountConfigurationFailed,
    ExternalEmailAccountFailure.unavailable =>
      l10n.externalEmailAccountUnavailable,
  };
}
