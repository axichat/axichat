// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:animations/animations.dart';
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
    this.fillColor,
  }) : _transitionType = SharedAxisTransitionType.horizontal;

  const AxiPageTransition.vertical({
    super.key,
    required this.platform,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
    this.fillColor,
  }) : _transitionType = SharedAxisTransitionType.vertical;

  final TargetPlatform platform;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;
  final Color? fillColor;
  final SharedAxisTransitionType _transitionType;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        (platform != TargetPlatform.android &&
            platform != TargetPlatform.iOS)) {
      return child;
    }
    if (platform == TargetPlatform.iOS) {
      if (_transitionType == SharedAxisTransitionType.vertical) {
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
    return SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      transitionType: _transitionType,
      fillColor: fillColor,
      child: child,
    );
  }
}

class AxiPageRoute<T> extends PageRouteBuilder<T> {
  AxiPageRoute.horizontal({
    required TargetPlatform platform,
    required WidgetBuilder builder,
    required Duration duration,
    super.settings,
    super.opaque,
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

  AxiPageRoute.vertical({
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
