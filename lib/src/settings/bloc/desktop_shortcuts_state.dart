// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

part of 'desktop_shortcuts_cubit.dart';

enum DesktopCommand {
  compose,
  search,
  calendar,
  actions,
  settings,
  today,
  previous,
  next,
  undo,
  redo,
  zoomIn,
  zoomOut,
  resetZoom,
  imageZoomIn,
  imageZoomOut,
  fitImage;

  static const bool actionsMenuEnabled = false;

  bool availableOn(TargetPlatform platform) => switch (this) {
    actions => actionsMenuEnabled,
    settings => platform == TargetPlatform.macOS,
    _ => true,
  };

  List<ShortcutKey> get defaults => switch (this) {
    compose => const [ShortcutKey(LogicalKeyboardKey.keyN)],
    search => const [ShortcutKey(LogicalKeyboardKey.keyF)],
    calendar => const [ShortcutKey(LogicalKeyboardKey.keyC, shift: true)],
    actions => const [ShortcutKey(LogicalKeyboardKey.keyK)],
    settings => const [ShortcutKey(LogicalKeyboardKey.comma)],
    today => const [ShortcutKey(LogicalKeyboardKey.keyT)],
    previous => const [ShortcutKey.plain(LogicalKeyboardKey.pageUp)],
    next => const [ShortcutKey.plain(LogicalKeyboardKey.pageDown)],
    undo => const [ShortcutKey(LogicalKeyboardKey.keyZ)],
    redo => const [
      ShortcutKey(LogicalKeyboardKey.keyZ, shift: true),
      ShortcutKey(LogicalKeyboardKey.keyY),
    ],
    zoomIn => const [
      ShortcutKey(LogicalKeyboardKey.equal),
      ShortcutKey(LogicalKeyboardKey.numpadAdd),
    ],
    zoomOut => const [
      ShortcutKey(LogicalKeyboardKey.minus),
      ShortcutKey(LogicalKeyboardKey.numpadSubtract),
    ],
    resetZoom => const [ShortcutKey(LogicalKeyboardKey.digit0)],
    imageZoomIn => const [
      ShortcutKey.plain(LogicalKeyboardKey.equal),
      ShortcutKey.plain(LogicalKeyboardKey.add),
      ShortcutKey.plain(LogicalKeyboardKey.numpadAdd),
      ShortcutKey.plain(LogicalKeyboardKey.equal, shift: true),
    ],
    imageZoomOut => const [
      ShortcutKey.plain(LogicalKeyboardKey.minus),
      ShortcutKey.plain(LogicalKeyboardKey.numpadSubtract),
    ],
    fitImage => const [
      ShortcutKey.plain(LogicalKeyboardKey.digit0),
      ShortcutKey.plain(LogicalKeyboardKey.numpad0),
    ],
  };
}

enum BindingError { reserved, duplicate }

class ShortcutKey {
  const ShortcutKey(this.trigger, {this.shift = false}) : modified = true;
  const ShortcutKey.plain(this.trigger, {this.shift = false})
    : modified = false;

  final LogicalKeyboardKey trigger;
  final bool shift;
  final bool modified;

  @override
  bool operator ==(Object other) =>
      other is ShortcutKey &&
      other.trigger == trigger &&
      other.modified == modified &&
      other.shift == shift;
  @override
  int get hashCode => Object.hash(trigger, modified, shift);
}

class DesktopShortcutsState {
  const DesktopShortcutsState({this.enabled, this.overrides = const {}});

  final bool? enabled;
  final Map<DesktopCommand, ShortcutKey?> overrides;

  List<ShortcutKey> keys(DesktopCommand command) {
    if (!overrides.containsKey(command)) return command.defaults;
    return [?overrides[command]];
  }

  BindingError? validate(
    DesktopCommand command,
    ShortcutKey key,
    TargetPlatform platform,
  ) {
    if (!command.availableOn(platform)) return BindingError.reserved;
    final trigger = key.trigger;
    final id = trigger.keyId;
    final letter =
        id >= LogicalKeyboardKey.keyA.keyId &&
        id <= LogicalKeyboardKey.keyZ.keyId;
    final digit =
        id >= LogicalKeyboardKey.digit0.keyId &&
        id <= LogicalKeyboardKey.digit9.keyId;
    if (!key.modified ||
        !(letter ||
            digit ||
            trigger == LogicalKeyboardKey.equal ||
            trigger == LogicalKeyboardKey.minus ||
            trigger == LogicalKeyboardKey.comma)) {
      return BindingError.reserved;
    }
    if (const [
          LogicalKeyboardKey.keyQ,
          LogicalKeyboardKey.keyW,
          LogicalKeyboardKey.keyH,
          LogicalKeyboardKey.keyM,
          LogicalKeyboardKey.keyV,
          LogicalKeyboardKey.keyX,
          LogicalKeyboardKey.keyA,
          LogicalKeyboardKey.keyZ,
          LogicalKeyboardKey.keyY,
        ].contains(trigger) ||
        (trigger == LogicalKeyboardKey.keyC && !key.shift)) {
      if (!command.defaults.contains(key)) return BindingError.reserved;
    }
    if (DesktopCommand.values.any(
      (other) =>
          other != command &&
          other.availableOn(platform) &&
          keys(other).contains(key),
    )) {
      return BindingError.duplicate;
    }
    return null;
  }
}
