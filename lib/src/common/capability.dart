// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:flutter/foundation.dart';

class Capability {
  const Capability();

  static bool get canOpenExternalAccountPages =>
      !kIsWeb &&
      allowsExternalAccountLinks(
        platform: defaultTargetPlatform,
        androidOptIn: const bool.fromEnvironment(
          'ALLOW_EXTERNAL_ACCOUNT_LINKS',
        ),
      );

  static bool allowsExternalAccountLinks({
    required TargetPlatform platform,
    required bool androidOptIn,
  }) => switch (platform) {
    TargetPlatform.android => androidOptIn,
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    TargetPlatform.iOS || TargetPlatform.fuchsia => false,
  };

  static bool canOpenHostedAccountPages(String? principalAccountJid) =>
      canOpenExternalAccountPages &&
      isAxiJid(validatedAccountAddress(principalAccountJid));

  bool get canFssBatchOperation => !Platform.isWindows;

  Uri? externalUpgradeUriFor(String principalAccountJid) =>
      canOpenHostedAccountPages(principalAccountJid)
      ? externalUpgradeUri
      : null;

  Uri? get externalUpgradeUri {
    if (!canOpenExternalAccountPages) return null;
    final uri = Uri.tryParse(
      const String.fromEnvironment('AXICHAT_UPGRADE_URL'),
    );
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    return uri;
  }

  String get discoClient {
    if (Platform.isAndroid) {
      return 'phone';
    }
    return 'pc';
  }

  bool get canBackgroundMessaging => canForegroundService;

  bool get canRequestNotificationPermission =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  bool get canForegroundService => Platform.isAndroid;

  bool get usesPlatformForegroundService => canForegroundService;

  bool get defaultsBackgroundMessagingEnabled => false;
}
