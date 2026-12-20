// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/axi_visibility_mixin.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/desktop_shortcuts_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

export 'package:axichat/src/settings/bloc/desktop_shortcuts_cubit.dart';

extension ShortcutKeyActivation on ShortcutKey {
  SingleActivator activator(TargetPlatform platform) => SingleActivator(
    trigger,
    control:
        modified &&
        platform != TargetPlatform.macOS &&
        platform != TargetPlatform.iOS,
    meta:
        modified &&
        (platform == TargetPlatform.macOS || platform == TargetPlatform.iOS),
    shift: shift,
    includeRepeats: false,
  );
}

class DesktopShortcutHost extends StatelessWidget {
  const DesktopShortcutHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<DesktopShortcutsCubit, DesktopShortcutsState>(
        builder: (context, state) => DesktopShortcuts(
          state: state,
          child: Actions(
            actions: {
              EnableShortcutIntent: CallbackAction<EnableShortcutIntent>(
                onInvoke: (intent) {
                  final target = FocusManager.instance.primaryFocus?.context;
                  if (target != null &&
                      target.mounted &&
                      Actions.maybeFind(target, intent: intent.command) !=
                          null) {
                    unawaited(
                      DesktopShortcuts._enable(
                        target,
                        () => Actions.maybeInvoke(target, intent.command),
                      ),
                    );
                  }
                  return null;
                },
              ),
            },
            child: child,
          ),
        ),
      );
}

class EnableShortcutIntent extends Intent {
  const EnableShortcutIntent(this.command);
  final Intent command;
}

class DesktopShortcuts extends InheritedWidget {
  const DesktopShortcuts({
    super.key,
    required this.state,
    required super.child,
  });
  final DesktopShortcutsState state;

  static DesktopShortcutsState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopShortcuts>()?.state;

  @override
  bool updateShouldNotify(DesktopShortcuts oldWidget) =>
      state != oldWidget.state;

  static SingleActivator? hint(BuildContext context, DesktopCommand command) {
    final state = maybeOf(context);
    if (state != null && state.enabled != true) return null;
    final keys = state == null ? command.defaults : state.keys(command);
    return keys.firstOrNull?.activator(
      EnvScope.maybeOf(context)?.platform ?? defaultTargetPlatform,
    );
  }

  static Map<ShortcutActivator, Intent> bindings(
    BuildContext context,
    Map<DesktopCommand, Intent> commands,
  ) {
    final state = maybeOf(context);
    if (state?.enabled == false) return const {};
    final platform =
        EnvScope.maybeOf(context)?.platform ?? defaultTargetPlatform;
    return {
      for (final entry in commands.entries)
        for (final key
            in state == null ? entry.key.defaults : state.keys(entry.key))
          _CommandActivator(
            key.activator(platform),
          ): state != null && state.enabled == null
              ? EnableShortcutIntent(entry.value)
              : entry.value,
    };
  }

  static bool handle(
    BuildContext context,
    KeyEvent event,
    Map<DesktopCommand, VoidCallback> commands,
  ) {
    final state = context
        .getInheritedWidgetOfExactType<DesktopShortcuts>()
        ?.state;
    if (state?.enabled == false ||
        event is! KeyDownEvent ||
        FocusManager.instance.isTextInputFocused) {
      return false;
    }
    final platform =
        EnvScope.maybeOf(context)?.platform ?? defaultTargetPlatform;
    for (final command in commands.entries) {
      if (!(state == null ? command.key.defaults : state.keys(command.key)).any(
        (key) =>
            key.activator(platform).accepts(event, HardwareKeyboard.instance),
      )) {
        continue;
      }
      if (state != null && state.enabled == null) {
        unawaited(_enable(context, command.value));
      } else {
        command.value();
      }
      return true;
    }
    return false;
  }

  static Future<void> _enable(BuildContext context, VoidCallback run) async {
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final l10n = context.l10n;
    TransitionRoute<bool>? prompt;
    final enabled = await confirm(
      context,
      onRouteCreated: (route) {
        if (route is TransitionRoute<bool>) prompt = route;
      },
      title: l10n.shortcutEnableTitle,
      message: l10n.shortcutEnableDescription,
      confirmLabel: l10n.shortcutEnable,
      cancelLabel: l10n.shortcutKeepOff,
      destructiveConfirm: false,
    );
    if (enabled == null || !context.mounted) return;
    context.read<DesktopShortcutsCubit>().setEnabled(enabled);
    if (!enabled) return;
    await prompt?.completed;
    if (context.mounted &&
        ModalRoute.of(context) == route &&
        AxiRouteVisibility.isInteractiveOf(context)) {
      run();
    }
  }
}

class _CommandActivator extends SingleActivator {
  _CommandActivator(SingleActivator key)
    : super(
        key.trigger,
        meta: key.meta,
        control: key.control,
        shift: key.shift,
        includeRepeats: false,
      );

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) {
    if (!super.accepts(event, state) ||
        FocusManager.instance.isTextInputFocused) {
      return false;
    }
    final target = FocusManager.instance.primaryFocus?.context;
    return target != null &&
        target.mounted &&
        ModalRoute.of(target) is! PopupRoute;
  }
}
