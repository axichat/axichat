// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AxiPage<T> extends Page<T> {
  const AxiPage({super.key, required this.child});

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => axiHorizontalPageRoute<T>(
    platform: defaultTargetPlatform,
    settings: this,
    builder: (context) =>
        (ModalRoute.of(context)!.settings as AxiPage<T>).child,
  );
}

bool axiMobilePageMotionEnabled({required TargetPlatform platform}) {
  if (kIsWeb) {
    return false;
  }
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

class AxiPageTransition extends StatefulWidget {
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
  State<AxiPageTransition> createState() => _AxiPageTransitionState();
}

class _AxiPageTransitionState extends State<AxiPageTransition> {
  CurvedAnimation? _androidAnimation;

  @override
  void initState() {
    super.initState();
    _updateAndroidAnimation();
  }

  @override
  void didUpdateWidget(covariant AxiPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.platform != widget.platform ||
        !identical(oldWidget.animation, widget.animation)) {
      _updateAndroidAnimation();
    }
  }

  void _updateAndroidAnimation() {
    _androidAnimation?.dispose();
    _androidAnimation = !kIsWeb && widget.platform == TargetPlatform.android
        ? CurvedAnimation(
            parent: widget.animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          )
        : null;
  }

  @override
  void dispose() {
    _androidAnimation?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform;
    if (kIsWeb ||
        (platform != TargetPlatform.android &&
            platform != TargetPlatform.iOS)) {
      return widget.child;
    }
    if (platform == TargetPlatform.iOS) {
      if (widget._axis == Axis.vertical) {
        return CupertinoFullscreenDialogTransition(
          primaryRouteAnimation: context.reduceOrnamentalMotion
              ? const AlwaysStoppedAnimation<double>(1)
              : widget.animation,
          secondaryRouteAnimation: context.reduceOrnamentalMotion
              ? const AlwaysStoppedAnimation<double>(0)
              : widget.secondaryAnimation,
          linearTransition: false,
          child: widget.child,
        );
      }
      return CupertinoPageTransition(
        primaryRouteAnimation: context.reduceOrnamentalMotion
            ? const AlwaysStoppedAnimation<double>(1)
            : widget.animation,
        secondaryRouteAnimation: context.reduceOrnamentalMotion
            ? const AlwaysStoppedAnimation<double>(0)
            : widget.secondaryAnimation,
        linearTransition: false,
        child: widget.child,
      );
    }
    final curvedAnimation = context.reduceOrnamentalMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : _androidAnimation!;
    final begin = widget._axis == Axis.horizontal
        ? context.motion.pageHorizontalSlideOffset
        : context.motion.pageVerticalSlideOffset;
    return SlideTransition(
      textDirection: Directionality.of(context),
      position: Tween<Offset>(
        begin: begin,
        end: Offset.zero,
      ).animate(curvedAnimation),
      child: FadeTransition(opacity: curvedAnimation, child: widget.child),
    );
  }
}

PageRoute<T> axiHorizontalPageRoute<T>({
  required TargetPlatform platform,
  required WidgetBuilder builder,
  Duration? duration,
  RouteSettings? settings,
}) {
  if (!kIsWeb && platform == TargetPlatform.iOS) {
    return CupertinoPageRoute<T>(builder: builder, settings: settings);
  }
  if (!kIsWeb && platform == TargetPlatform.android) {
    return _AndroidPageRoute<T>(
      builder: builder,
      settings: settings,
      duration: duration ?? baseAnimationDuration,
    );
  }
  return _AxiMaterialPageRoute<T>(
    builder: builder,
    duration: duration,
    settings: settings,
  );
}

class _AndroidPageRoute<T> extends _AxiMaterialPageRoute<T> {
  _AndroidPageRoute({
    required super.builder,
    required super.settings,
    required super.duration,
  });

  @override
  Duration get transitionDuration =>
      navigator?.context.reduceOrnamentalMotion == true
      ? Duration.zero
      : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => AxiPageTransition.horizontal(
    platform: TargetPlatform.android,
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
  );

  late final _gesture = _AndroidBackGesture(this);

  @override
  void install() {
    super.install();
    WidgetsBinding.instance.addObserver(_gesture);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_gesture);
    super.dispose();
  }
}

class _AndroidBackGesture with WidgetsBindingObserver {
  _AndroidBackGesture(this.route);
  final PageRoute<dynamic> route;

  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    if (event.isButtonEvent || !route.isCurrent || !route.popGestureEnabled) {
      return false;
    }
    for (
      var owner = route.navigator;
      owner != null;
      owner = ModalRoute.of(owner.context)?.navigator
    ) {
      if (!AxiRouteVisibility.isInteractiveOf(owner.context)) return false;
    }
    route.handleStartBackGesture(progress: 1 - event.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent event) =>
      route.handleUpdateBackGestureProgress(progress: 1 - event.progress);

  @override
  void handleCancelBackGesture() => route.handleCancelBackGesture();

  @override
  void handleCommitBackGesture() => route.handleCommitBackGesture();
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

class _AxiMaterialPageRoute<T> extends MaterialPageRoute<T> {
  _AxiMaterialPageRoute({
    required super.builder,
    this.duration,
    super.settings,
  });

  final Duration? duration;

  @override
  Duration get transitionDuration => duration ?? super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      duration ?? super.reverseTransitionDuration;
}

class _AxiPageRoute<T> extends PageRouteBuilder<T> {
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
         pageBuilder: (context, _, _) => builder(context),
         transitionsBuilder: (_, animation, secondaryAnimation, child) =>
             AxiPageTransition.vertical(
               platform: platform,
               animation: animation,
               secondaryAnimation: secondaryAnimation,
               child: child,
             ),
       );
}
