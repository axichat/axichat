// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

final class AsyncQueue {
  Future<void>? _tail;

  Future<void> get pending => _tail ?? Future<void>.value();

  bool get isIdle => _tail == null;

  Future<T> run<T>(Future<T> Function() action) async {
    final previous = _tail;
    final completer = Completer<void>();
    _tail = completer.future;
    try {
      await previous;
      return await action();
    } finally {
      if (identical(_tail, completer.future)) _tail = null;
      completer.complete();
    }
  }

  void reset() {
    _tail = null;
  }
}
