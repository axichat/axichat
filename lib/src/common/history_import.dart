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

enum HistoryStage {
  queued,
  checking,
  saving,
  indexingSent,
  importingSent,
  chooseFolder,
  sentUnavailable,
  paused,
  more,
  exhausted,
  failed,
}

final class HistoryProgress {
  const HistoryProgress(
    this.source,
    this.limit,
    this.stage,
    this.checked,
    this.added, {
    this.sentChecked = 0,
    this.sentTotal,
    this.sentIndex,
    this.cutoff,
    this.unplaced = 0,
    this.folders = const [],
    this.aliases = const [],
    this.live = false,
  });
  final HistorySource source;
  final int limit;
  final HistoryStage stage;
  final int checked;
  final int added;
  final int sentChecked;
  final int? sentTotal;
  final ({int checked, int total})? sentIndex;
  final DateTime? cutoff;
  final int unplaced;
  final List<String> folders;
  final List<String> aliases;
  final bool live;

  HistoryProgress atStage(HistoryStage next) => HistoryProgress(
    source,
    limit,
    next,
    checked,
    added,
    sentChecked: sentChecked,
    sentTotal: sentTotal,
    sentIndex: sentIndex,
    cutoff: cutoff,
    unplaced: unplaced,
    folders: folders,
    aliases: aliases,
    live: live,
  );

  bool get busy => switch (stage) {
    HistoryStage.queued ||
    HistoryStage.checking ||
    HistoryStage.saving ||
    HistoryStage.indexingSent ||
    HistoryStage.importingSent => true,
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
    _dismissed[source] = _progress[source]!.aliases.toSet();
    _progress.remove(source);
    _updates.add(null);
  }

  void forget(HistorySource source) {
    _dismissed.remove(source);
    _owners.remove(source);
    _liveSources.remove(source);
    _active.remove(source);
    _progress.remove(source);
    _updates.add(null);
  }

  void clear() {
    _dismissed.clear();
    _owners.clear();
    _liveSources.clear();
    _pauseRequests.clear();
    _active.clear();
    _progress.clear();
    _updates.add(null);
  }

  final _dismissed = <HistorySource, Set<String>>{};
  final _liveSources = <HistorySource>{};
  final _pauseRequests = <HistorySource>{};

  void restoreProgress(HistoryProgress progress) {
    if (_dismissed.containsKey(progress.source) ||
        _active.containsKey(progress.source) ||
        _progress.containsKey(progress.source)) {
      return;
    }
    _progress[progress.source] = progress;
    _updates.add(null);
  }

  void pause(HistorySource source) {
    if (_active.containsKey(source)) _pauseRequests.add(source);
  }

  Future<void> runMailbox(
    HistorySource source,
    int limit,
    Future<HistoryProgress> Function() step, {
    bool live = false,
    bool preserveProgress = false,
  }) {
    final active = _active[source];
    if (active != null) {
      if (!live && _liveSources.contains(source)) {
        return active.then(
          (_) => runMailbox(source, limit, step),
          onError: (Object error, StackTrace trace) {
            if (error is! HistoryImportUnavailable) {
              Error.throwWithStackTrace(error, trace);
            }
            return runMailbox(source, limit, step);
          },
        );
      }
      return active;
    }
    if (live) {
      _liveSources.add(source);
    } else {
      _dismissed.remove(source);
    }
    final owner = Object();
    _owners[source] = owner;
    _pauseRequests.remove(source);
    void publish(HistoryProgress next) {
      if (!identical(_owners[source], owner)) {
        throw const HistoryImportUnavailable();
      }
      if (preserveProgress ||
          (live && next.live && next.busy && next.added == 0)) {
        return;
      }
      if (live &&
          _dismissed.containsKey(source) &&
          !_progress.containsKey(source) &&
          (next.stage == HistoryStage.chooseFolder ||
              next.stage == HistoryStage.sentUnavailable)) {
        return;
      }
      _progress[source] = next;
      _updates.add(null);
    }

    final previous = _progress[source];
    if (!live) {
      final continuing =
          previous != null &&
          switch (previous.stage) {
            HistoryStage.paused ||
            HistoryStage.failed ||
            HistoryStage.chooseFolder => true,
            _ => false,
          };
      publish(
        continuing
            ? previous.atStage(HistoryStage.queued)
            : HistoryProgress(source, limit, HistoryStage.queued, 0, 0),
      );
    }
    Future<void> run() async {
      try {
        while (identical(_owners[source], owner)) {
          final next = await _queue.run(() async {
            if (!identical(_owners[source], owner)) {
              throw const HistoryImportUnavailable();
            }
            if (!live && _progress[source]?.stage == HistoryStage.queued) {
              publish(_progress[source]!.atStage(HistoryStage.checking));
            }
            return await step();
          });
          if (!preserveProgress &&
              live &&
              next.live &&
              (next.aliases.isEmpty ||
                  (_dismissed[source]?.containsAll(next.aliases) == true &&
                      previous == null)) &&
              next.added == 0 &&
              next.unplaced == 0 &&
              next.stage == HistoryStage.more) {
            if (previous != null) {
              publish(previous);
            } else {
              _progress.remove(source);
              _updates.add(null);
            }
          } else {
            publish(next);
          }
          if (!next.busy) return;
          if (_pauseRequests.remove(source)) {
            publish(next.atStage(HistoryStage.paused));
            return;
          }
        }
      } finally {
        if (identical(_owners[source], owner)) {
          final last = _progress[source];
          if (last != null && last.busy) {
            publish(last.atStage(HistoryStage.failed));
          }
          _owners.remove(source);
          _active.remove(source);
          _liveSources.remove(source);
          _pauseRequests.remove(source);
        }
      }
    }

    return _active[source] = run();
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
    Future<void> run() async {
      try {
        while (checked < limit) {
          final size = min(pageSize, limit - checked);
          final page = await _queue.run(() async {
            publish(HistoryStage.checking);
            return await fetch(
              size,
              (c, a) => publish(HistoryStage.saving, c, a),
            );
          });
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
    }

    final task = run();
    _active[source] = task;
    return task;
  }
}
