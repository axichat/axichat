// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math';

import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/safe_logging.dart';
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
  failed;

  bool get _reportsSentFolders =>
      this == chooseFolder || this == sentUnavailable;
}

enum HistoryCoverage { unknown, more, exhausted }

final class HistoryProgress {
  const HistoryProgress(
    this.source,
    this.limit,
    this.stage,
    this.checked,
    this.added, {
    this.total,
    this.sentChecked = 0,
    this.sentTotal,
    this.sentIndex,
    this.cutoff,
    this.unplaced = 0,
    this.sentFolder,
    this.folders = const [],
    this.designatedSentFolders = const [],
    this.aliases = const [],
    this.live = false,
    this.inboxCoverage = HistoryCoverage.unknown,
    this.sentCoverage = HistoryCoverage.unknown,
  });
  final HistorySource source;
  final int limit;
  final HistoryStage stage;
  final int checked;
  final int added;
  final int? total;
  final int sentChecked;
  final int? sentTotal;
  final ({int checked, int total})? sentIndex;
  final DateTime? cutoff;
  final int unplaced;
  final String? sentFolder;
  final List<String> folders;
  final List<String> designatedSentFolders;
  final List<String> aliases;
  final bool live;
  final HistoryCoverage inboxCoverage;
  final HistoryCoverage sentCoverage;

  HistoryProgress atStage(HistoryStage next) => HistoryProgress(
    source,
    limit,
    next,
    checked,
    added,
    total: total,
    sentChecked: sentChecked,
    sentTotal: sentTotal,
    sentIndex: sentIndex,
    cutoff: cutoff,
    unplaced: unplaced,
    sentFolder: sentFolder,
    folders: folders,
    designatedSentFolders: designatedSentFolders,
    aliases: aliases,
    live: live,
    inboxCoverage: inboxCoverage,
    sentCoverage: sentCoverage,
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

final class HistoryImportPaused implements Exception {
  const HistoryImportPaused();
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

typedef HistorySaveProgress =
    void Function(
      int checked,
      int added, {
      ({int length, bool complete})? page,
    });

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
    _dismissed[source] = _progress[source]!;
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

  final _dismissed = <HistorySource, HistoryProgress>{};
  HistoryProgress? dismissedProgress(HistorySource source) =>
      _dismissed[source];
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
    void Function()? onAutomaticPause,
  }) {
    final active = _active[source];
    if (active != null && (live || !_liveSources.contains(source))) {
      return active;
    }
    final dismissed = live ? null : _dismissed.remove(source);
    final previous = _progress[source] ?? dismissed;
    if (live) {
      _liveSources.add(source);
    } else {
      _liveSources.remove(source);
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
      final hidden = _dismissed[source];
      if (live &&
          hidden != null &&
          !_progress.containsKey(source) &&
          next.stage._reportsSentFolders) {
        if (hidden.stage._reportsSentFolders) {
          _dismissed[source] = next;
          _updates.add(null);
        }
        return;
      }
      _progress[source] = next;
      _updates.add(null);
    }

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
        if (active != null) {
          try {
            await active;
          } on HistoryImportUnavailable {
          }
          if (!identical(_owners[source], owner)) {
            throw const HistoryImportUnavailable();
          }
        }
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
          if (!identical(_owners[source], owner)) return;
          if (!preserveProgress &&
              live &&
              next.live &&
              (next.aliases.isEmpty ||
                  (_dismissed[source]?.aliases.toSet().containsAll(
                            next.aliases,
                          ) ==
                          true &&
                      !_progress.containsKey(source))) &&
              next.added == 0 &&
              next.unplaced == 0 &&
              next.stage == HistoryStage.more) {
            if (previous != null && !identical(previous, _dismissed[source])) {
              publish(previous);
            } else {
              if (_dismissed[source]?.stage._reportsSentFolders == true &&
                  next.sentFolder != null) {
                _dismissed[source] = next;
              }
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
      } on HistoryImportPaused {
        if (!identical(_owners[source], owner)) return;
        if (!_pauseRequests.contains(source)) onAutomaticPause?.call();
        final last = _progress[source];
        if (last != null && last.busy) {
          publish(last.atStage(HistoryStage.paused));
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
    required Future<HistoryPage> Function(int size, HistorySaveProgress saving)
    fetch,
    int pageSize = defaultLimit,
  }) {
    RangeError.checkValueInInterval(pageSize, 1, defaultLimit, 'pageSize');
    if (!limits.contains(limit)) throw ArgumentError.value(limit, 'limit');
    final active = _active[source];
    if (active != null) return active;
    final owner = Object();
    _owners[source] = owner;
    _dismissed.remove(source);
    int? total;
    var checked = 0;
    var added = 0;
    void publish(HistoryStage stage, [int pageChecked = 0, int pageAdded = 0]) {
      if (!identical(_owners[source], owner)) {
        throw const HistoryImportUnavailable();
      }
      final current = checked + pageChecked;
      if (SafeLogging.historyDiagnosticsEnabled &&
          (stage != HistoryStage.saving ||
              current % 25 == 0 ||
              _progress[source]?.total != total)) {
        SafeLogging.traceHistory(
          'archive stage=${stage.name} checked=$current total=$total added=${added + pageAdded} limit=$limit',
        );
      }
      _progress[source] = HistoryProgress(
        source,
        limit,
        stage,
        current,
        added + pageAdded,
        total: total,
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
            return await fetch(size, (c, a, {page}) {
              if (page != null &&
                  (page.complete || checked + page.length == limit)) {
                total = checked + page.length;
              }
              publish(HistoryStage.saving, c, a);
            });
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
            total = checked;
            publish(HistoryStage.exhausted);
            return;
          }
        }
        total = checked;
        publish(HistoryStage.more);
      } finally {
        if (identical(_owners[source], owner)) {
          _active.remove(source);
          _owners.remove(source);
          final last = _progress[source]!;
          if (last.busy) {
            if (SafeLogging.historyDiagnosticsEnabled) {
              SafeLogging.traceHistory(
                'archive failed checked=${last.checked} total=${last.total} added=${last.added} limit=$limit',
              );
            }
            _progress[source] = last.atStage(HistoryStage.failed);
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
