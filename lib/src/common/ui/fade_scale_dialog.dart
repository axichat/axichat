// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:animations/animations.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const Color defaultDialogBarrierColor = Color(0xcc000000);

Future<T?> showFadeScaleDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool useSafeArea = true,
  Duration? transitionDuration,
  bool? requestFocus,
  FocusNode? initialFocusNode,
  String? semanticsLabel,
  void Function(Route<T>)? onRouteCreated,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final route = createFadeScaleDialogRoute<T>(
    context: context,
    navigator: navigator,
    builder: builder,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    useSafeArea: useSafeArea,
    transitionDuration: transitionDuration,
    requestFocus: requestFocus,
    initialFocusNode: initialFocusNode,
    semanticsLabel: semanticsLabel,
  );
  onRouteCreated?.call(route);
  return navigator.push(route);
}

Route<T> createFadeScaleDialogRoute<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required NavigatorState navigator,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool useSafeArea = true,
  Duration? transitionDuration,
  bool? requestFocus,
  FocusNode? initialFocusNode,
  String? semanticsLabel,
}) {
  final resolvedBarrierColor = barrierColor ?? context.dialogBarrierColor;
  final resolvedBarrierLabel =
      barrierLabel ??
      MaterialLocalizations.of(context).modalBarrierDismissLabel;
  final resolvedDuration = context.reduceOrnamentalMotion
      ? Duration.zero
      : transitionDuration ?? baseAnimationDuration;
  final shadTheme = ShadTheme.of(context, listen: false);
  final shouldRequestFocus = requestFocus ?? navigator.widget.requestFocus;
  final settingsCubit = context.read<SettingsCubit>();

  return RawDialogRoute<T>(
    pageBuilder: (dialogContext, _, _) {
      final Widget child = BlocProvider<SettingsCubit>.value(
        value: settingsCubit,
        child: ShadTheme(
          data: ShadTheme.maybeOf(dialogContext) ?? shadTheme,
          child: AxiModalFocusScope(
            initialFocusNode: initialFocusNode,
            requestFocus: shouldRequestFocus,
            semanticsLabel: semanticsLabel,
            child: KeyboardPopScope(child: Builder(builder: builder)),
          ),
        ),
      );
      if (!useSafeArea) return child;
      return SafeArea(child: child);
    },
    barrierColor: resolvedBarrierColor,
    barrierDismissible: barrierDismissible,
    barrierLabel: resolvedBarrierLabel,
    settings: routeSettings,
    anchorPoint: anchorPoint,
    requestFocus: requestFocus,
    transitionDuration: resolvedDuration,
    transitionBuilder: (context, animation, _, child) {
      return FadeScaleTransition(
        animation: context.reduceOrnamentalMotion
            ? const AlwaysStoppedAnimation<double>(1)
            : animation,
        child: child,
      );
    },
  );
}
