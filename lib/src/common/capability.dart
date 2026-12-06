// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:flutter/foundation.dart';

class Capability {
  const Capability();

  bool get canShowDonationRequest =>
      !kIsWeb &&
      allowsDonationRequest(
        platform: defaultTargetPlatform,
        distribution: const String.fromEnvironment('AXICHAT_DISTRIBUTION'),
      );

  static bool allowsDonationRequest({
    required TargetPlatform platform,
    required String distribution,
  }) => switch (platform) {
    TargetPlatform.android => distribution == 'fdroid',
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    TargetPlatform.iOS || TargetPlatform.fuchsia => false,
  };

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
