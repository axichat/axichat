// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:equatable/equatable.dart';

enum ExternalEmailProvider {
  gmail('Gmail', 'https://support.google.com/accounts/answer/185833'),
  fastmail(
    'Fastmail',
    'https://www.fastmail.help/hc/en-us/articles/1500000278342-Server-names-and-ports',
  ),
  yahoo('Yahoo Mail', 'https://help.yahoo.com/kb/SLN15241.html'),
  aol(
    'AOL Mail',
    'https://help.aol.com/articles/Create-and-manage-app-password',
  ),
  gmx('GMX', 'https://hilfe.gmx.net/pop-imap/imap/imap-serverdaten.html'),
  mailCom('mail.com', 'https://support.mail.com/premium/imap/server.html'),
  webDe('WEB.DE', 'https://hilfe.web.de/pop-imap/imap/imap-serverdaten.html'),
  zoho('Zoho Mail', 'https://www.zoho.com/mail/help/imap-access.html'),
  yandex(
    'Yandex Mail',
    'https://yandex.com/support/yandex-360/customers/mail/en/mail-clients/others',
  ),
  mailRu('Mail.ru', 'https://help.mail.ru/mail/login/mailer/'),
  tOnline(
    'T-Online',
    'https://www.telekom.de/hilfe/apps-dienste/e-mail/posteingang-postausgang-server',
  ),
  mailbox(
    'mailbox.org',
    'https://kb.mailbox.org/en/private/e-mail/e-mail-configuration/',
  ),
  startMail(
    'StartMail',
    'https://support.startmail.com/hc/en-us/articles/360006596718-Server-addresses',
  ),
  runbox('Runbox', 'https://help.runbox.com/imap/'),
  purelymail('Purelymail', 'https://purelymail.com/docs/setup/technical'),
  microsoft(
    'Outlook / Microsoft 365',
    'https://support.microsoft.com/en-us/office/pop-imap-and-smtp-settings-for-outlook-com-d088b986-291d-42b8-9564-9c414e2aa040',
  ),
  other('', '');

  const ExternalEmailProvider(this.nameLabel, this.helpUrl);
  final String nameLabel;
  final String helpUrl;

  List<String> get addressDomainSuggestions => switch (this) {
    gmail => const ['gmail.com', 'googlemail.com'],
    fastmail => const ['fastmail.com'],
    yahoo => const ['yahoo.com'],
    aol => const ['aol.com'],
    gmx => const ['gmx.com', 'gmx.net', 'gmx.de'],
    mailCom => const ['mail.com'],
    webDe => const ['web.de'],
    zoho => const ['zoho.com'],
    yandex => const ['yandex.com'],
    mailRu => const ['mail.ru'],
    tOnline => const ['t-online.de'],
    mailbox => const ['mailbox.org'],
    startMail => const ['startmail.com'],
    runbox => const ['runbox.com'],
    purelymail => const [
      'purelymail.com',
      'cheapermail.com',
      'placeq.com',
      'rethinkmail.com',
      'worldofmail.com',
    ],
    microsoft || other => const [],
  };

  bool acceptsAddressDomain(String address) =>
      this == other ||
      addressDomainSuggestions.contains(
        addressDomainPart(address)?.toLowerCase(),
      );

  String validateAddress(String address) {
    final normalized = normalizedAddressValue(address);
    if (normalized == null || !normalized.isValidEmailAddress) {
      throw ExternalEmailAccountFailure.invalidAddress;
    }
    if (this == microsoft || isMicrosoftAddress(normalized)) {
      throw ExternalEmailAccountFailure.unsupported;
    }
    if (!acceptsAddressDomain(normalized)) {
      throw ExternalEmailAccountFailure.providerDomainMismatch;
    }
    return normalized;
  }

  static const configKey = 'ui.axichat.email_provider';
  static const modeConfigKey = 'ui.axichat.email_setup_mode';
  static const sharedCredentialsConfigKey =
      'ui.axichat.email_shared_credentials';
  static const correctionSourceConfigKey = 'ui.axichat.correction_source';
  static const correctedLinkConfigKey = 'ui.axichat.corrected_setup';
  static const pendingLinkConfigKey = 'ui.axichat.email_link_pending';

  String label(AppLocalizations l10n) =>
      this == other ? l10n.emailProviderOther : nameLabel;
  String setupLabel(AppLocalizations l10n) => this == microsoft
      ? l10n.emailProviderUnavailable(nameLabel)
      : label(l10n);

  String instructions(AppLocalizations l10n) => switch (this) {
    gmail => l10n.emailProviderGmailHelp,
    fastmail => l10n.emailProviderFastmailHelp,
    yahoo ||
    aol ||
    yandex ||
    mailRu ||
    startMail => l10n.emailProviderAppPasswordHelp,
    gmx || webDe => l10n.emailProviderEnableImapHelp,
    mailCom => l10n.emailProviderMailComHelp,
    zoho => l10n.emailProviderZohoHelp,
    tOnline => l10n.emailProviderTelekomHelp,
    mailbox || runbox || purelymail => l10n.emailProviderPasswordHelp,
    microsoft => l10n.emailProviderMicrosoftUnsupported,
    other => l10n.emailProviderOtherHelp,
  };

  static ExternalEmailProvider fromStored(String? value) {
    for (final provider in values) {
      if (provider.name == value) return provider;
    }
    return other;
  }

  static bool isMicrosoftAddress(String address) => const {
    'outlook.com',
    'hotmail.com',
    'live.com',
    'msn.com',
    'outlook.fr',
    'outlook.de',
    'hotmail.co.uk',
    'hotmail.fr',
    'hotmail.de',
    'live.co.uk',
  }.contains(addressDomainPart(address)?.toLowerCase());

  static bool isMicrosoftServer(String host) {
    final domain = host.trim().toLowerCase();
    return domain == 'outlook.office365.com' ||
        domain == 'smtp.office365.com' ||
        domain == 'imap-mail.outlook.com' ||
        domain == 'smtp-mail.outlook.com';
  }

  ExternalEmailSettings settingsFor(String address) {
    final normalized = validateAddress(address);
    if (this == other) return const ExternalEmailSettings.unconfigured();
    final (imapHost, smtpHost, smtpPort) = switch (this) {
      gmail => ('imap.gmail.com', 'smtp.gmail.com', 465),
      fastmail => ('imap.fastmail.com', 'smtp.fastmail.com', 465),
      yahoo => ('imap.mail.yahoo.com', 'smtp.mail.yahoo.com', 465),
      aol => ('imap.aol.com', 'smtp.aol.com', 465),
      gmx => ('imap.gmx.net', 'mail.gmx.net', 465),
      mailCom => ('imap.mail.com', 'smtp.mail.com', 465),
      webDe => ('imap.web.de', 'smtp.web.de', 465),
      zoho => ('imap.zoho.com', 'smtp.zoho.com', 465),
      yandex => ('imap.yandex.com', 'smtp.yandex.com', 465),
      mailRu => ('imap.mail.ru', 'smtp.mail.ru', 465),
      tOnline => ('secureimap.t-online.de', 'securesmtp.t-online.de', 465),
      mailbox => ('imap.mailbox.org', 'smtp.mailbox.org', 465),
      startMail => ('imap.startmail.com', 'smtp.startmail.com', 465),
      runbox => ('mail.runbox.com', 'mail.runbox.com', 465),
      purelymail => ('imap.purelymail.com', 'smtp.purelymail.com', 465),
      microsoft || other => throw ExternalEmailAccountFailure.unsupported,
    };
    return ExternalEmailSettings(
      provider: this,
      mode: ExternalEmailSetupMode.preset,
      incoming: EmailServerSettings(
        host: imapHost,
        port: 993,
        security: EmailServerSecurity.tls,
        username: normalized,
      ),
      outgoing: EmailServerSettings(
        host: smtpHost,
        port: smtpPort,
        security: EmailServerSecurity.tls,
        username: normalized,
      ),
    );
  }
}

enum ExternalEmailSetupMode {
  preset,
  manual;

  String label(AppLocalizations l10n) => switch (this) {
    preset => l10n.emailSetupPreset,
    manual => l10n.emailSetupManual,
  };
}

enum EmailServerSecurity {
  tls('1', 'TLS'),
  startTls('2', 'STARTTLS');

  const EmailServerSecurity(this.coreValue, this.label);
  final String coreValue;
  final String label;
  static EmailServerSecurity fromStored(String? value) => switch (value) {
    '1' || 'ssl' => tls,
    '2' || 'starttls' => startTls,
    _ => throw ExternalEmailAccountFailure.invalidSettings,
  };
}

final class EmailServerSettings extends Equatable {
  const EmailServerSettings({
    required this.host,
    required this.port,
    required this.security,
    required this.username,
  });
  final String host;
  final int port;
  final EmailServerSecurity security;
  final String username;

  void validate() {
    if (host.trim().isEmpty ||
        host.contains(RegExp(r'[\s/@:]')) ||
        port < 1 ||
        port > 65535 ||
        username.trim().isEmpty) {
      throw ExternalEmailAccountFailure.invalidSettings;
    }
    if (ExternalEmailProvider.isMicrosoftServer(host)) {
      throw ExternalEmailAccountFailure.unsupported;
    }
  }

  @override
  List<Object?> get props => [host, port, security, username];
}

final class ExternalEmailSettings extends Equatable {
  const ExternalEmailSettings({
    required this.provider,
    required this.mode,
    required this.incoming,
    required this.outgoing,
    this.sharedCredentials = true,
  });
  const ExternalEmailSettings.unconfigured({
    this.provider = ExternalEmailProvider.other,
  }) : mode = ExternalEmailSetupMode.manual,
       incoming = null,
       outgoing = null,
       sharedCredentials = true;
  final ExternalEmailProvider provider;
  final ExternalEmailSetupMode mode;
  final EmailServerSettings? incoming;
  final EmailServerSettings? outgoing;
  final bool sharedCredentials;

  Map<String, String> configuration({
    required String password,
    String? outgoingPassword,
  }) {
    if (provider == ExternalEmailProvider.microsoft) {
      throw ExternalEmailAccountFailure.unsupported;
    }
    if (password.isEmpty) {
      throw ExternalEmailAccountFailure.missingPassword;
    }
    if (!sharedCredentials &&
        (outgoingPassword == null || outgoingPassword.isEmpty)) {
      throw ExternalEmailAccountFailure.missingOutgoingPassword;
    }
    final result = <String, String>{
      'send_pw': sharedCredentials ? password : outgoingPassword!,
    };
    final imap = incoming;
    final smtp = outgoing;
    if (imap == null || smtp == null) {
      throw ExternalEmailAccountFailure.invalidSettings;
    }
    imap.validate();
    smtp.validate();
    result.addAll({
      'mail_server': imap.host.trim(),
      'mail_port': imap.port.toString(),
      'mail_security': imap.security.coreValue,
      'mail_user': imap.username,
      'send_server': smtp.host.trim(),
      'send_port': smtp.port.toString(),
      'send_security': smtp.security.coreValue,
      'send_user': smtp.username,
    });
    return result;
  }

  @override
  List<Object?> get props => [
    provider,
    mode,
    incoming,
    outgoing,
    sharedCredentials,
  ];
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
