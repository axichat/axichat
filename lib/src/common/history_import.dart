// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math';

import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:equatable/equatable.dart';

final class HistorySource extends Equatable {
  const HistorySource(this.transport, this.address);

  final MessageTransport transport;
  final String address;

  @override
  List<Object?> get props => [transport, address];
}

enum HistoryStage { queued, checking, saving, more, exhausted, failed }

final class HistoryProgress {
  const HistoryProgress(
    this.source,
    this.limit,
    this.stage,
    this.checked,
    this.added,
  );
  final HistorySource source;
  final int limit;
  final HistoryStage stage;
  final int checked;
  final int added;
  bool get busy => switch (stage) {
    HistoryStage.queued || HistoryStage.checking || HistoryStage.saving => true,
    _ => false,
  };
}

final class HistoryImportUnavailable implements Exception {
  const HistoryImportUnavailable();
}

final class HistoryPage {
  const HistoryPage(this.checked, this.added, this.complete);
  final int checked;
  final int added;
  final bool complete;
}

final class HistoryImports {
  static const limits = [50, 200, 1000];
  static const defaultLimit = 200;
  final _queue = AsyncQueue();
  final _active = <HistorySource, Future<void>>{};
  final _progress = <HistorySource, HistoryProgress>{};
  final _updates = StreamController<void>.broadcast();
  final _owners = <HistorySource, Object>{};

  Stream<void> get updates => _updates.stream;
  List<HistoryProgress> get progress => List.unmodifiable(_progress.values);

  void dismiss(HistorySource source) {
    if (_progress[source]?.busy != false) return;
    _progress.remove(source);
    _updates.add(null);
  }

  void forget(HistorySource source) {
    _owners.remove(source);
    _active.remove(source);
    _progress.remove(source);
    _updates.add(null);
  }

  void clear() {
    _owners.clear();
    _active.clear();
    _progress.clear();
    _updates.add(null);
  }

  Future<void> import({
    required HistorySource source,
    required int limit,
    int pageSize = defaultLimit,
    required Future<HistoryPage> Function(
      int size,
      void Function(int checked, int added) saving,
    )
    fetch,
  }) {
    RangeError.checkValueInInterval(pageSize, 1, defaultLimit, 'pageSize');
    if (!limits.contains(limit)) throw ArgumentError.value(limit, 'limit');
    final active = _active[source];
    if (active != null) return active;
    final owner = Object();
    _owners[source] = owner;
    var checked = 0;
    var added = 0;
    void publish(HistoryStage stage, [int pageChecked = 0, int pageAdded = 0]) {
      if (!identical(_owners[source], owner)) {
        throw const HistoryImportUnavailable();
      }
      _progress[source] = HistoryProgress(
        source,
        limit,
        stage,
        checked + pageChecked,
        added + pageAdded,
      );
      _updates.add(null);
    }

    publish(HistoryStage.queued);
    final task = _queue.run(() async {
      try {
        while (checked < limit) {
          publish(HistoryStage.checking);
          final size = min(pageSize, limit - checked);
          final page = await fetch(
            size,
            (c, a) => publish(HistoryStage.saving, c, a),
          );
          if (page.checked < 0 ||
              page.checked > size ||
              (!page.complete && page.checked == 0) ||
              page.added < 0 ||
              page.added > page.checked) {
            throw const HistoryImportUnavailable();
          }
          checked += page.checked;
          added += page.added;
          if (page.complete) {
            publish(HistoryStage.exhausted);
            return;
          }
        }
        publish(HistoryStage.more);
      } finally {
        if (identical(_owners[source], owner)) {
          _active.remove(source);
          _owners.remove(source);
          final last = _progress[source]!;
          if (last.busy) {
            _progress[source] = HistoryProgress(
              source,
              limit,
              HistoryStage.failed,
              last.checked,
              last.added,
            );
            _updates.add(null);
          }
        }
      }
    });
    _active[source] = task;
    return task;
  }
}
