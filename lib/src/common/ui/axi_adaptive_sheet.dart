// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_surface_scope.dart';
import 'package:axichat/src/common/ui/fade_scale_dialog.dart';
import 'package:axichat/src/common/ui/keyboard_pop_scope.dart';
import 'package:axichat/src/common/ui/modal_close_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<T?> showAdaptiveBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool useBottomSafeArea = true,
  bool preferDialogOnMobile = false,
  bool showDragHandle = false,
  bool enableDrag = true,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool showCloseButton = false,
  bool? requestFocus,
  FocusNode? initialFocusNode,
  String? semanticsLabel,
  Color? backgroundColor,
  Color? barrierColor,
  EdgeInsets? dialogInsetPadding,
  double? dialogMaxWidth,
  double? dialogMaxHeightFraction,
  EdgeInsetsGeometry? surfacePadding,
  AxiModalRouteGroup? routeGroup,
}) {
  final group =
      routeGroup ??
      context.getInheritedWidgetOfExactType<_AxiModalRouteGroupScope>()?.group;
  if (group?._dismissed == true) return Future<T?>.value();
  final WidgetBuilder routeBuilder = group == null
      ? builder
      : (_) => _AxiModalRouteGroupScope(
          group: group,
          child: Builder(builder: builder),
        );
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final route = createAdaptiveSheetRoute<T>(
    context: context,
    navigator: navigator,
    builder: routeBuilder,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    useBottomSafeArea: useBottomSafeArea,
    preferDialogOnMobile: preferDialogOnMobile,
    showDragHandle: showDragHandle,
    enableDrag: enableDrag,
    isDismissible: isDismissible,
    showCloseButton: showCloseButton,
    requestFocus: requestFocus,
    initialFocusNode: initialFocusNode,
    semanticsLabel: semanticsLabel,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor,
    dialogInsetPadding: dialogInsetPadding,
    dialogMaxWidth: dialogMaxWidth,
    dialogMaxHeightFraction: dialogMaxHeightFraction,
    surfacePadding: surfacePadding,
  );
  group?._track(route);
  return navigator.push(route);
}

Route<T> createAdaptiveSheetRoute<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool useBottomSafeArea = true,
  bool preferDialogOnMobile = false,
  bool showDragHandle = false,
  bool enableDrag = true,
  required NavigatorState navigator,
  bool isDismissible = true,
  bool showCloseButton = false,
  bool? requestFocus,
  FocusNode? initialFocusNode,
  String? semanticsLabel,
  Color? backgroundColor,
  Color? barrierColor,
  EdgeInsets? dialogInsetPadding,
  double? dialogMaxWidth,
  double? dialogMaxHeightFraction,
  EdgeInsetsGeometry? surfacePadding,
  RouteSettings? settings,
}) {
  final commandSurface = preferDialogOnMobile
      ? CommandSurface.menu
      : resolveCommandSurface(context);
  final colorScheme = ShadTheme.of(context).colorScheme;
  final spacing = context.spacing;
  final sizing = context.sizing;
  final containerRadius = context.radii.container;
  final EdgeInsetsGeometry resolvedSurfacePadding =
      surfacePadding ?? EdgeInsets.all(spacing.m);
  final Color resolvedBackground = backgroundColor ?? colorScheme.card;
  final BorderRadiusGeometry sheetRadius = BorderRadius.vertical(
    top: Radius.circular(containerRadius),
  );
  final EdgeInsets resolvedInsets =
      dialogInsetPadding ??
      EdgeInsets.symmetric(horizontal: spacing.l, vertical: spacing.l);
  final double resolvedDialogMaxWidth = dialogMaxWidth ?? sizing.dialogMaxWidth;
  final double resolvedDialogMaxHeightFraction =
      dialogMaxHeightFraction ?? sizing.dialogMaxHeightFraction;
  final bool shouldRequestFocus = requestFocus ?? navigator.widget.requestFocus;

  if (commandSurface == CommandSurface.sheet) {
    final localizations = MaterialLocalizations.of(context);
    return ModalBottomSheetRoute<T>(
      settings: settings,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: false,
      enableDrag: enableDrag,
      isDismissible: isDismissible,
      backgroundColor: Colors.transparent,
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      modalBarrierColor:
          barrierColor ??
          context.materialTheme.bottomSheetTheme.modalBarrierColor,
      requestFocus: requestFocus,
      builder: (sheetContext) {
        final bool transparentSurface = resolvedBackground.a == 0;
        final EdgeInsets baseSurfacePadding = resolvedSurfacePadding.resolve(
          Directionality.of(sheetContext),
        );
        final EdgeInsets resolvedSheetSurfacePadding = transparentSurface
            ? EdgeInsets.zero
            : baseSurfacePadding;
        final Widget child = _AxiSheetChrome(
          showDragHandle: showDragHandle,
          showCloseButton: showCloseButton,
          onClose: () => Navigator.of(sheetContext).maybePop(),
          child: Builder(builder: builder),
        );
        final Widget surface = SizedBox(
          width: double.infinity,
          child: AxiModalSurface(
            backgroundColor: resolvedBackground,
            borderColor: Colors.transparent,
            padding: resolvedSheetSurfacePadding,
            borderRadius: sheetRadius,
            shadows: transparentSurface ? const <BoxShadow>[] : null,
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              bottom: useSafeArea && useBottomSafeArea,
              child: child,
            ),
          ),
        );
        return AxiModalFocusScope(
          initialFocusNode: initialFocusNode,
          requestFocus: shouldRequestFocus,
          semanticsLabel: semanticsLabel,
          child: KeyboardPopScope(child: surface),
        );
      },
    );
  }

  return createFadeScaleDialogRoute<T>(
    context: context,
    barrierColor: barrierColor,
    navigator: navigator,
    barrierDismissible: isDismissible,
    useSafeArea: useSafeArea,
    requestFocus: requestFocus,
    initialFocusNode: initialFocusNode,
    semanticsLabel: semanticsLabel,
    routeSettings: settings,
    builder: (dialogContext) {
      final mediaQuery = MediaQuery.of(dialogContext);
      final Size size = mediaQuery.size;
      final Widget child = _AxiSheetChrome(
        showCloseButton: showCloseButton,
        showDragHandle: false,
        onClose: () => Navigator.of(dialogContext).maybePop(),
        child: builder(dialogContext),
      );
      final Widget constrainedChild = ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: resolvedDialogMaxWidth,
          maxHeight: size.height * resolvedDialogMaxHeightFraction,
        ),
        child: child,
      );
      return Dialog(
        insetPadding: resolvedInsets,
        backgroundColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        child: AxiModalSurface(
          backgroundColor: resolvedBackground,
          borderColor: colorScheme.border,
          padding: resolvedSurfacePadding,
          child: constrainedChild,
        ),
      );
    },
  );
}

class AxiModalRouteGroup {
  final List<Route<dynamic>> _routes = [];
  Route<dynamic>? _rootRoute;
  bool _dismissed = false;

  void _track(Route<dynamic> route) {
    _rootRoute ??= route;
    _routes.add(route);
    route.popped.then<void>((_) => _routes.remove(route));
  }

  void dismiss() {
    if (_dismissed) return;
    _dismissed = true;
    for (final route in _routes.reversed.toList()) {
      final navigator = route.navigator;
      if (navigator == null || !navigator.mounted || !route.isActive) continue;
      if (identical(route, _rootRoute) && route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
    }
    _rootRoute = null;
  }
}

class _AxiModalRouteGroupScope extends InheritedWidget {
  const _AxiModalRouteGroupScope({required this.group, required super.child});

  final AxiModalRouteGroup group;

  @override
  bool updateShouldNotify(_AxiModalRouteGroupScope oldWidget) =>
      group != oldWidget.group;
}

class _AxiSheetChrome extends StatelessWidget {
  const _AxiSheetChrome({
    required this.child,
    required this.onClose,
    required this.showCloseButton,
    required this.showDragHandle,
  });

  final Widget child;
  final VoidCallback onClose;
  final bool showCloseButton;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    if (!showCloseButton && !showDragHandle) {
      return child;
    }

    final EdgeInsets dragHandlePadding = EdgeInsets.only(
      top: context.spacing.s,
      bottom: context.spacing.xs,
    );
    final EdgeInsets closeButtonPadding = EdgeInsets.only(
      top: context.spacing.xs,
      right: context.spacing.xs,
      bottom: context.spacing.s,
    );
    final Widget closeButton = ModalCloseButton(
      onPressed: () => closeSheetWithKeyboardDismiss(context, onClose),
      color: ShadTheme.of(context).colorScheme.mutedForeground,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
    );
    final dragHandle = Center(
      child: Container(
        width: context.sizing.sheetDragHandleWidth,
        height: context.sizing.sheetDragHandleHeight,
        decoration: BoxDecoration(
          color: ShadTheme.of(context).colorScheme.border,
          borderRadius: BorderRadius.circular(context.spacing.xxl),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDragHandle)
          Padding(padding: dragHandlePadding, child: dragHandle),
        if (showCloseButton)
          Padding(
            padding: closeButtonPadding,
            child: Align(alignment: Alignment.centerRight, child: closeButton),
          ),
        Flexible(fit: FlexFit.loose, child: child),
      ],
    );
  }
}

class AxiModalSurface extends StatelessWidget {
  const AxiModalSurface({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.backgroundColor,
    this.borderColor,
    this.cornerRadius,
    this.borderRadius,
    this.shadows,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? cornerRadius;
  final BorderRadiusGeometry? borderRadius;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final BorderRadiusGeometry resolvedRadius =
        borderRadius ??
        (cornerRadius == null
            ? context.radius
            : BorderRadius.circular(cornerRadius!));
    final Color resolvedBackground =
        backgroundColor ?? ShadTheme.of(context).colorScheme.card;
    final BorderSide resolvedBorderSide = switch (borderColor) {
      final Color color when color.a == 0 => BorderSide.none,
      final Color color => context.borderSide.copyWith(color: color),
      null => context.borderSide,
    };
    final RoundedRectangleBorder shape = RoundedRectangleBorder(
      borderRadius: resolvedRadius,
      side: resolvedBorderSide,
    );
    final Widget surface = Material(
      color: resolvedBackground,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );

    final List<BoxShadow> resolvedShadows = shadows ?? const <BoxShadow>[];
    if (resolvedShadows.isEmpty) {
      return surface;
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        shadows: resolvedShadows,
        shape: RoundedRectangleBorder(borderRadius: resolvedRadius),
      ),
      child: surface,
    );
  }
}
