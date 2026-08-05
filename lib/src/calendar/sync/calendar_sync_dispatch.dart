// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_sync_message.dart';

class CalendarSyncDispatch {
  CalendarSyncDispatch({required this.inbound, Completer<bool>? completer})
    : _completer = completer ?? Completer<bool>();

  final CalendarSyncInbound inbound;
  final Completer<bool> _completer;

  Future<bool> get result => _completer.future;

  void complete(bool applied) {
    if (_completer.isCompleted) {
      return;
    }
    _completer.complete(applied);
  }

  void completeError(Object error, StackTrace stackTrace) {
    if (_completer.isCompleted) {
      return;
    }
    _completer.completeError(error, stackTrace);
  }
}
