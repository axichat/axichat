// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:animations/animations.dart';
import 'package:axichat/src/common/ui/axi_motion.dart';
import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const Color defaultDialogBarrierColor = Color(0xcc000000);

Future<T?> showFadeScaleDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool useSafeArea = true,
  Duration? transitionDuration,
  bool? requestFocus,
  FocusNode? initialFocusNode,
  String? semanticsLabel,
}) {
  final Color? themeBarrierColor = Theme.of(context).dialogTheme.barrierColor;
  final Color resolvedBarrierColor =
      barrierColor ?? themeBarrierColor ?? defaultDialogBarrierColor;
  final String resolvedBarrierLabel =
      barrierLabel ??
      MaterialLocalizations.of(context).modalBarrierDismissLabel;
  final Duration resolvedDuration = transitionDuration ?? baseAnimationDuration;
  final ShadThemeData shadTheme = ShadTheme.of(context, listen: false);
  final bool shouldRequestFocus =
      requestFocus ??
      Navigator.of(
        context,
        rootNavigator: useRootNavigator,
      ).widget.requestFocus;
  final settingsCubit = context.read<SettingsCubit>();

  return showGeneralDialog<T>(
    context: context,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final Widget child = BlocProvider<SettingsCubit>.value(
        value: settingsCubit,
        child: ShadTheme(
          data: shadTheme,
          child: AxiModalFocusScope(
            initialFocusNode: initialFocusNode,
            requestFocus: shouldRequestFocus,
            semanticsLabel: semanticsLabel,
            child: Builder(
              builder: (context) => KeyboardPopScope(child: builder(context)),
            ),
          ),
        ),
      );
      if (!useSafeArea) return child;
      return SafeArea(child: child);
    },
    barrierColor: resolvedBarrierColor,
    barrierDismissible: barrierDismissible,
    barrierLabel: resolvedBarrierLabel,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    requestFocus: requestFocus,
    transitionDuration: resolvedDuration,
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeScaleTransition(animation: animation, child: child);
    },
  );
}
