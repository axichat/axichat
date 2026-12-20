// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

const Curve _fadePageCurve = Curves.easeInOutCubic;

class AxiFadePageRoute<T> extends PageRouteBuilder<T> {
  AxiFadePageRoute({
    required WidgetBuilder builder,
    required Duration duration,
    super.settings,
    super.fullscreenDialog,
    super.opaque,
  }) : super(
         transitionDuration: duration,
         reverseTransitionDuration: duration,
         pageBuilder: (context, _, _) => builder(context),
         transitionsBuilder: (_, animation, _, child) {
           final curved = CurvedAnimation(
             parent: animation,
             curve: _fadePageCurve,
             reverseCurve: _fadePageCurve,
           );
           return FadeTransition(opacity: curved, child: child);
         },
       );
}
