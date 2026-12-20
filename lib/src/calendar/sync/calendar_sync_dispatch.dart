// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_sync_message.dart';

class CalendarSyncDispatch {
  CalendarSyncDispatch({required this.inbound});

  final CalendarSyncInbound inbound;
  final _completer = Completer<bool>();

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
