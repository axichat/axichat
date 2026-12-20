// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

extension TargetPlatformExtension on TargetPlatform {
  bool get isApple =>
      this == TargetPlatform.macOS || this == TargetPlatform.iOS;

  bool get isMobile =>
      this == TargetPlatform.android || this == TargetPlatform.iOS;
}

enum FormFactor { handset, tablet, desktop }

enum NavPlacement { bottom, rail }

enum CommandSurface { sheet, menu }

CommandSurface resolveCommandSurface(BuildContext context) {
  final env = EnvScope.maybeOf(context);
  if (env != null) return env.commandSurface;
  final mediaQuery = MediaQuery.maybeOf(context);
  final platform = Theme.of(context).platform;
  final desktopPlatform =
      platform == TargetPlatform.macOS ||
      platform == TargetPlatform.linux ||
      platform == TargetPlatform.windows;
  final desktopWidth = (mediaQuery?.size.width ?? 0) >= smallScreen;
  return desktopPlatform || desktopWidth
      ? CommandSurface.menu
      : CommandSurface.sheet;
}

@immutable
class Env {
  Env({required Size size, required this.platform})
    : formFactor = _formFactorFor(size, platform);

  final TargetPlatform platform;
  final FormFactor formFactor;

  static FormFactor _formFactorFor(Size size, TargetPlatform platform) {
    if (_usesDesktopWidthBreakpoints(platform)) {
      if (size.width >= smallScreen) return FormFactor.desktop;
      if (size.width >= compactDeviceBreakpoint) return FormFactor.tablet;
      return FormFactor.handset;
    }
    if (size.shortestSide < compactDeviceBreakpoint) {
      return FormFactor.handset;
    }
    if (size.width >= smallScreen) return FormFactor.desktop;
    if (size.width >= compactDeviceBreakpoint) return FormFactor.tablet;
    return FormFactor.handset;
  }

  static bool _usesDesktopWidthBreakpoints(TargetPlatform platform) {
    if (kIsWeb) {
      return true;
    }
    return platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux ||
        platform == TargetPlatform.windows;
  }

  bool get isDesktopPlatform {
    if (kIsWeb) return formFactor == FormFactor.desktop;
    return _usesDesktopWidthBreakpoints(platform);
  }

  NavPlacement get navPlacement => formFactor == FormFactor.desktop
      ? NavPlacement.rail
      : NavPlacement.bottom;

  bool get usesMobileControls =>
      !isDesktopPlatform && navPlacement == NavPlacement.bottom;

  CommandSurface get commandSurface =>
      isDesktopPlatform ? CommandSurface.menu : CommandSurface.sheet;

  bool get supportsDesktopShortcuts => isDesktopPlatform;

  bool get usesDesktopMenu => isDesktopPlatform;

  @override
  int get hashCode => Object.hash(platform, formFactor);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Env &&
            runtimeType == other.runtimeType &&
            platform == other.platform &&
            formFactor == other.formFactor;
  }
}

class EnvScope extends StatelessWidget {
  const EnvScope({super.key, required this.child});

  final Widget child;

  static Env of(BuildContext context) {
    final env = context.dependOnInheritedWidgetOfExactType<_EnvInherited>();
    assert(env != null, 'EnvScope.of() called with no EnvScope in context');
    return env!.env;
  }

  static Env? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_EnvInherited>()?.env;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final platform = Theme.of(context).platform;
    final env = Env(size: size, platform: platform);
    return _EnvInherited(env: env, child: child);
  }
}

class _EnvInherited extends InheritedWidget {
  const _EnvInherited({required this.env, required super.child});

  final Env env;

  @override
  bool updateShouldNotify(_EnvInherited oldWidget) {
    return env != oldWidget.env;
  }
}
