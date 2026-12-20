// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

part 'desktop_shortcuts_state.dart';

class DesktopShortcutsCubit extends HydratedCubit<DesktopShortcutsState> {
  DesktopShortcutsCubit({super.storage, TargetPlatform? platform})
    : platform = platform ?? defaultTargetPlatform,
      super(const DesktopShortcutsState());

  final TargetPlatform platform;

  @override
  String get storagePrefix => 'desktop_shortcuts';

  void setEnabled(bool enabled) =>
      emit(DesktopShortcutsState(enabled: enabled, overrides: state.overrides));

  void restoreDefaults() => emit(DesktopShortcutsState(enabled: state.enabled));

  BindingError? assign(DesktopCommand command, ShortcutKey? binding) {
    if (binding != null) {
      final error = state.validate(command, binding, platform);
      if (error != null) return error;
    }
    final updated = {...state.overrides};
    if (binding == command.defaults.first) {
      updated.remove(command);
    } else {
      updated[command] = binding;
    }
    emit(
      DesktopShortcutsState(
        enabled: state.enabled,
        overrides: Map.unmodifiable(updated),
      ),
    );
    return null;
  }

  @override
  Map<String, dynamic> toJson(DesktopShortcutsState state) => {
    'enabled': state.enabled,
    'bindings': {
      for (final entry in state.overrides.entries)
        entry.key.name: switch (entry.value) {
          null => null,
          final key => {'key': key.trigger.keyId, 'shift': key.shift},
        },
    },
  };

  @override
  DesktopShortcutsState? fromJson(Map<String, dynamic> json) {
    final overrides = <DesktopCommand, ShortcutKey?>{};
    if (json['bindings'] case final Map<Object?, Object?> bindings) {
      for (final command in DesktopCommand.values) {
        if (!command.availableOn(platform) ||
            !bindings.containsKey(command.name)) {
          continue;
        }
        switch (bindings[command.name]) {
          case null:
            overrides[command] = null;
          case {'key': final int id, 'shift': final bool shift}:
            final key = LogicalKeyboardKey.findKeyByKeyId(id);
            if (key != null) {
              overrides[command] = ShortcutKey(key, shift: shift);
            }
        }
      }
    }
    final enabled = json['enabled'];
    final restored = DesktopShortcutsState(
      enabled: enabled is bool ? enabled : null,
      overrides: Map.unmodifiable(overrides),
    );
    for (final entry in overrides.entries) {
      if (entry.value case final key?) {
        if (restored.validate(entry.key, key, platform) != null) {
          return DesktopShortcutsState(enabled: restored.enabled);
        }
      }
    }
    return restored;
  }
}
