// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/localization/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum AppIconStyle {
  whiteOnBlack('white_on_black'),
  blackOnWhite('black_on_white');

  const AppIconStyle(this.platformValue);

  final String platformValue;

  static AppIconStyle fromPlatformValue(String value) => switch (value) {
    'white_on_black' => AppIconStyle.whiteOnBlack,
    'black_on_white' => AppIconStyle.blackOnWhite,
    _ => throw FormatException('Unknown Android app icon style: $value'),
  };

  String label(AppLocalizations l10n) => switch (this) {
    AppIconStyle.whiteOnBlack => l10n.settingsAppIconWhiteOnBlack,
    AppIconStyle.blackOnWhite => l10n.settingsAppIconBlackOnWhite,
  };
}

class AppIconService {
  AppIconService({
    MethodChannel? channel,
    TargetPlatform? platform,
    bool debugMode = kDebugMode,
  }) : _channel = channel ?? const MethodChannel(_channelName),
       _platform = platform ?? defaultTargetPlatform,
       _debugMode = debugMode;

  static const String _channelName = 'im.axi.axichat/app_icon';

  final MethodChannel _channel;
  final TargetPlatform _platform;
  final bool _debugMode;

  bool get isSupported =>
      !kIsWeb && !_debugMode && _platform == TargetPlatform.android;

  Future<AppIconStyle> getStyle() async {
    if (!isSupported) {
      throw UnsupportedError(
        'Alternate app icons are unavailable in this build.',
      );
    }
    final value = await _channel.invokeMethod<String>('getAppIcon');
    if (value == null) {
      throw PlatformException(
        code: 'app_icon_unavailable',
        message: 'Android did not return the active app icon style.',
      );
    }
    return AppIconStyle.fromPlatformValue(value);
  }

  Future<void> setStyle(AppIconStyle style) async {
    if (!isSupported) {
      throw UnsupportedError(
        'Alternate app icons are unavailable in this build.',
      );
    }
    await _channel.invokeMethod<void>('setAppIcon', <String, String>{
      'style': style.platformValue,
    });
  }
}
