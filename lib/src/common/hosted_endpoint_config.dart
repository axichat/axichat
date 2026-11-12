// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:io';
import 'package:axichat/src/common/address_tools.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum HostedEnvironment {
  production,
  staging;

  Uri get apiBase => switch (this) {
    production => Uri.https('axi.im'),
    staging => Uri.https('stage.axi.im'),
  };

  static HostedEnvironment get current {
    const value = String.fromEnvironment(
      'AXICHAT_HOSTED_ENVIRONMENT',
      defaultValue: 'production',
    );
    final environment = switch (value) {
      'production' => production,
      'staging' => staging,
      _ => throw StateError('Invalid hosted API environment.'),
    };
    if (environment == staging &&
        (appFlavor == 'production' ||
            (kReleaseMode && appFlavor != 'development'))) {
      throw StateError('Staging configuration requires a development build.');
    }
    return environment;
  }
}

enum HostedTransport {
  xmpp,
  imap,
  smtp;

  ({String host, int port, bool directTls})? stagingEndpoint(
    String accountJid,
  ) {
    final principal = parseJid(validatedAccountAddress(accountJid));
    if (principal == null) {
      throw const FormatException('Invalid transport account.');
    }
    if (HostedEnvironment.current != HostedEnvironment.staging ||
        xmppDomainToAscii(principal.domain) != 'axi.im') {
      return null;
    }
    final (host, portValue, security) = switch (this) {
      xmpp => (
        const String.fromEnvironment('AXICHAT_STAGING_XMPP_HOST'),
        const String.fromEnvironment('AXICHAT_STAGING_XMPP_PORT'),
        const String.fromEnvironment('AXICHAT_STAGING_XMPP_SECURITY'),
      ),
      imap => (
        const String.fromEnvironment('AXICHAT_STAGING_IMAP_HOST'),
        const String.fromEnvironment('AXICHAT_STAGING_IMAP_PORT'),
        const String.fromEnvironment('AXICHAT_STAGING_IMAP_SECURITY'),
      ),
      smtp => (
        const String.fromEnvironment('AXICHAT_STAGING_SMTP_HOST'),
        const String.fromEnvironment('AXICHAT_STAGING_SMTP_PORT'),
        const String.fromEnvironment('AXICHAT_STAGING_SMTP_SECURITY'),
      ),
    };
    final port = int.tryParse(portValue);
    if (host.isEmpty ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        (security != 'tls' && security != 'starttls')) {
      throw const FormatException(
        'Administrator-approved staging transport settings are required.',
      );
    }
    return (
      host: xmppDomainToAscii(host),
      port: port,
      directTls: security == 'tls',
    );
  }
}

Duration? httpRetryAfter(String? value, DateTime now) {
  if (value == null) return null;
  final seconds = int.tryParse(value.trim());
  if (seconds != null) {
    return seconds >= 0 ? Duration(seconds: seconds) : null;
  }
  try {
    final delay = HttpDate.parse(value).difference(now.toUtc());
    return delay.isNegative ? Duration.zero : delay;
  } on HttpException {
    return null;
  } on FormatException {
    return null;
  }
}
