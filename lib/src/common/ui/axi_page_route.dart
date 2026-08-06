// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

bool axiMobilePageMotionEnabled({required TargetPlatform platform}) {
  if (kIsWeb) {
    return false;
  }
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

class AxiPageTransition extends StatelessWidget {
  const AxiPageTransition.horizontal({
    super.key,
    required this.platform,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  }) : _axis = Axis.horizontal;

  const AxiPageTransition.vertical({
    super.key,
    required this.platform,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  }) : _axis = Axis.vertical;

  final TargetPlatform platform;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;
  final Axis _axis;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        (platform != TargetPlatform.android &&
            platform != TargetPlatform.iOS)) {
      return child;
    }
    if (platform == TargetPlatform.iOS) {
      if (_axis == Axis.vertical) {
        return CupertinoFullscreenDialogTransition(
          primaryRouteAnimation: animation,
          secondaryRouteAnimation: secondaryAnimation,
          linearTransition: false,
          child: child,
        );
      }
      return CupertinoPageTransition(
        primaryRouteAnimation: animation,
        secondaryRouteAnimation: secondaryAnimation,
        linearTransition: false,
        child: child,
      );
    }
    final curvedAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final begin = _axis == Axis.horizontal
        ? context.motion.pageHorizontalSlideOffset
        : context.motion.pageVerticalSlideOffset;
    return SlideTransition(
      position: Tween<Offset>(
        begin: begin,
        end: Offset.zero,
      ).animate(curvedAnimation),
      child: FadeTransition(opacity: curvedAnimation, child: child),
    );
  }
}

PageRoute<T> axiHorizontalPageRoute<T>({
  required TargetPlatform platform,
  required WidgetBuilder builder,
  required Duration duration,
  RouteSettings? settings,
}) {
  if (!kIsWeb && platform == TargetPlatform.iOS) {
    return CupertinoPageRoute<T>(builder: builder, settings: settings);
  }
  return _AxiPageRoute<T>.horizontal(
    platform: platform,
    builder: builder,
    duration: duration,
    settings: settings,
  );
}

PageRoute<T> axiVerticalPageRoute<T>({
  required TargetPlatform platform,
  required WidgetBuilder builder,
  required Duration duration,
  RouteSettings? settings,
  bool opaque = true,
}) => _AxiPageRoute<T>.vertical(
  platform: platform,
  builder: builder,
  duration: duration,
  settings: settings,
  opaque: opaque,
);

class _AxiPageRoute<T> extends PageRouteBuilder<T> {
  _AxiPageRoute.horizontal({
    required TargetPlatform platform,
    required WidgetBuilder builder,
    required Duration duration,
    super.settings,
  }) : super(
         transitionDuration: axiMobilePageMotionEnabled(platform: platform)
             ? duration
             : Duration.zero,
         reverseTransitionDuration:
             axiMobilePageMotionEnabled(platform: platform)
             ? duration
             : Duration.zero,
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) =>
             AxiPageTransition.horizontal(
               platform: platform,
               animation: animation,
               secondaryAnimation: secondaryAnimation,
               child: child,
             ),
       );

  _AxiPageRoute.vertical({
    required TargetPlatform platform,
    required WidgetBuilder builder,
    required Duration duration,
    super.settings,
    super.opaque,
  }) : super(
         fullscreenDialog: true,
         transitionDuration: axiMobilePageMotionEnabled(platform: platform)
             ? duration
             : Duration.zero,
         reverseTransitionDuration:
             axiMobilePageMotionEnabled(platform: platform)
             ? duration
             : Duration.zero,
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) =>
             AxiPageTransition.vertical(
               platform: platform,
               animation: animation,
               secondaryAnimation: secondaryAnimation,
               child: child,
             ),
       );
}
