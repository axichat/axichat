// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:equatable/equatable.dart';
import 'package:axichat/src/email/models/email_provider.dart';

class EmailAccount {
  const EmailAccount({required this.address, required this.password});

  final String address;
  final String password;
}

enum EmailSendingAvailability {
  available,
  subscriptionRequired,
  authenticationRequired,
  eligibilityUnknown,
  unavailable;

  bool get permitsConversationOpening => switch (this) {
    available || subscriptionRequired || eligibilityUnknown => true,
    authenticationRequired || unavailable => false,
  };
}

enum ExternalEmailAccountStatus {
  configured,
  connecting,
  connected,
  offline,
  authenticationRequired,
  error;

  String label(AppLocalizations l10n) => switch (this) {
    connected => l10n.externalEmailAccountStatusConnected,
    configured => l10n.emailAccountConfigured,
    connecting => l10n.emailAccountConnecting,
    offline => l10n.emailAccountOffline,
    error => l10n.emailAccountError,
    authenticationRequired =>
      l10n.externalEmailAccountStatusAuthenticationRequired,
  };
}

final class ExternalEmailAccountSummary extends Equatable {
  const ExternalEmailAccountSummary({
    required this.address,
    required this.status,
    this.connectionFailure,
    this.settings = const ExternalEmailSettings.unconfigured(),
  });

  final String address;
  final ExternalEmailAccountStatus status;
  final ExternalEmailAccountFailure? connectionFailure;
  final ExternalEmailSettings settings;

  String? connectionGuidance(AppLocalizations l10n) => switch (status) {
    ExternalEmailAccountStatus.offline => l10n.linkedAccountCheckInternet,
    ExternalEmailAccountStatus.error => switch (connectionFailure) {
      null ||
      ExternalEmailAccountFailure.network => l10n.linkedAccountCheckInternet,
      final failure => failure.resolve(l10n),
    },
    ExternalEmailAccountStatus.authenticationRequired =>
      connectionFailure == ExternalEmailAccountFailure.authentication
          ? l10n.externalEmailAccountAuthenticationFailed
          : l10n.linkedAccountReconnectPassword,
    ExternalEmailAccountStatus.configured ||
    ExternalEmailAccountStatus.connecting ||
    ExternalEmailAccountStatus.connected => null,
  };

  String? connectionMessage(AppLocalizations l10n) {
    return switch (status) {
      ExternalEmailAccountStatus.offline => l10n.emailProviderNotConnected(
        settings.provider.label(l10n),
        address,
      ),
      ExternalEmailAccountStatus.error => l10n.emailProviderConnectionError(
        settings.provider.label(l10n),
        address,
      ),
      ExternalEmailAccountStatus.authenticationRequired =>
        l10n.emailProviderSignInRequired(
          settings.provider.label(l10n),
          address,
        ),
      ExternalEmailAccountStatus.configured ||
      ExternalEmailAccountStatus.connecting ||
      ExternalEmailAccountStatus.connected => null,
    };
  }

  @override
  List<Object?> get props => <Object?>[
    address,
    status,
    settings,
    connectionFailure,
  ];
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
      if (sameNormalizedAddressValue(account.address, address)) return account;
    }
    return null;
  }

  @override
  List<Object?> get props => <Object?>[accounts];
}

enum ExternalEmailAccountFailure implements Exception {
  invalidAddress,
  providerDomainMismatch,
  missingPassword,
  missingOutgoingPassword,
  duplicate,
  principalAddress,
  axiImAddress,
  authentication,
  configuration,
  unsupported,
  invalidSettings,
  network,
  timeout,
  certificate,
  storage,
  busy,
  recoveryRequired,
  initialization,
  unavailable;

  String resolve(AppLocalizations l10n) => switch (this) {
    ExternalEmailAccountFailure.unsupported =>
      l10n.emailProviderMicrosoftUnsupported,
    ExternalEmailAccountFailure.invalidSettings =>
      l10n.emailSetupInvalidSettings,
    ExternalEmailAccountFailure.network => l10n.emailSetupNetworkError,
    ExternalEmailAccountFailure.timeout => l10n.emailSetupTimeout,
    ExternalEmailAccountFailure.certificate => l10n.emailSetupCertificateError,
    ExternalEmailAccountFailure.storage => l10n.emailSetupStorageError,
    ExternalEmailAccountFailure.initialization => l10n.emailInitializationError,
    ExternalEmailAccountFailure.busy => l10n.emailSetupBusy,
    ExternalEmailAccountFailure.recoveryRequired =>
      l10n.emailSetupRecoveryRequired,

    ExternalEmailAccountFailure.providerDomainMismatch =>
      l10n.emailPresetMismatch,
    ExternalEmailAccountFailure.invalidAddress =>
      l10n.externalEmailAccountInvalidAddress,
    ExternalEmailAccountFailure.missingPassword =>
      l10n.externalEmailAccountMissingPassword,
    ExternalEmailAccountFailure.missingOutgoingPassword =>
      l10n.emailSetupMissingOutgoingPassword,
    ExternalEmailAccountFailure.duplicate => l10n.externalEmailAccountDuplicate,
    ExternalEmailAccountFailure.principalAddress =>
      l10n.externalEmailAccountPrincipalAddress,
    ExternalEmailAccountFailure.axiImAddress => l10n.linkedAxiImAccountError,
    ExternalEmailAccountFailure.authentication =>
      l10n.externalEmailAccountAuthenticationFailed,
    ExternalEmailAccountFailure.configuration =>
      l10n.externalEmailAccountConfigurationFailed,
    ExternalEmailAccountFailure.unavailable =>
      l10n.externalEmailAccountUnavailable,
  };
}
