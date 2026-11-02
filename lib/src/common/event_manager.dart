// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

final class EventHandlerAbortedException implements Exception {}

class EventManager<E> {
  final _registry = <bool Function(E), List<FutureOr<void> Function(E)>>{};

  bool _match<T extends E>(E event) => event is T;

  void registerHandler<T extends E>(FutureOr<void> Function(T) handler) {
    (_registry[_match<T>] ??= []).add((event) => handler(event as T));
  }

  void registerHandlers<T extends E>(
    List<FutureOr<void> Function(T)> handlers,
  ) {
    final registeredHandlers = _registry[_match<T>] ??= [];
    for (final handler in handlers) {
      registeredHandlers.add((event) => handler(event as T));
    }
  }

  void unregisterHandlers<T extends E>() {
    _registry[_match<T>] = [];
  }

  void unregisterAllHandlers() {
    _registry.clear();
  }

  Future<void> executeHandlers(E event) async {
    final entries = _registry.entries.toList(growable: false);
    for (final entry in entries) {
      final match = entry.key;
      if (!match(event)) continue;
      final handlers = List<FutureOr<void> Function(E)>.of(
        entry.value,
        growable: false,
      );
      try {
        await Future.wait(
          handlers.map((handler) async => await handler(event)),
          eagerError: true,
        );
      } on EventHandlerAbortedException catch (_) {
        continue;
      }
    }
  }
}
