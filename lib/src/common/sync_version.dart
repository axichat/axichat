// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

const Duration syncTombstoneRetention = Duration(days: 30);

final class SyncVersion implements Comparable<SyncVersion> {
  SyncVersion({required DateTime updatedAt, required String sourceId})
    : updatedAt = updatedAt.toUtc(),
      sourceId = sourceId.trim();

  SyncVersion.secondPrecision({
    required DateTime updatedAt,
    required String sourceId,
  }) : updatedAt = _atSecondPrecision(updatedAt),
       sourceId = sourceId.trim();

  final DateTime updatedAt;
  final String sourceId;

  factory SyncVersion.nextLocal({
    required DateTime now,
    required String sourceId,
    SyncVersion? previous,
  }) {
    var updatedAt = now.toUtc();
    if (!canAdvance(updatedAt)) {
      updatedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }
    if (previous != null && !updatedAt.isAfter(previous.updatedAt)) {
      final advanced = _tryAdvance(
        previous.updatedAt,
        const Duration(microseconds: 1),
      );
      if (advanced != null && canAdvance(advanced)) {
        updatedAt = advanced;
      }
    }
    return SyncVersion(updatedAt: updatedAt, sourceId: sourceId);
  }

  factory SyncVersion.nextLocalSecondPrecision({
    required DateTime now,
    required String sourceId,
    SyncVersion? previous,
  }) {
    var updatedAt = _atSecondPrecision(now);
    if (!canAdvanceSecondPrecision(updatedAt)) {
      updatedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }
    if (previous != null && !updatedAt.isAfter(previous.updatedAt)) {
      final advanced = _tryAdvance(
        _atSecondPrecision(previous.updatedAt),
        const Duration(seconds: 1),
      );
      if (advanced != null && canAdvanceSecondPrecision(advanced)) {
        updatedAt = advanced;
      }
    }
    return SyncVersion.secondPrecision(
      updatedAt: updatedAt,
      sourceId: sourceId,
    );
  }

  static bool canAdvance(DateTime updatedAt) {
    return _tryAdvance(updatedAt.toUtc(), const Duration(microseconds: 1)) !=
        null;
  }

  static bool canAdvanceSecondPrecision(DateTime updatedAt) {
    return _tryAdvance(
          _atSecondPrecision(updatedAt),
          const Duration(seconds: 1),
        ) !=
        null;
  }

  static DateTime? _tryAdvance(DateTime updatedAt, Duration increment) {
    try {
      return updatedAt.add(increment);
    } on ArgumentError {
      return null;
    }
  }

  static DateTime _atSecondPrecision(DateTime value) {
    final utc = value.toUtc();
    return DateTime.fromMillisecondsSinceEpoch(
      utc.millisecondsSinceEpoch - utc.millisecond,
      isUtc: true,
    );
  }

  @override
  int compareTo(SyncVersion other) {
    final timestampComparison = updatedAt.microsecondsSinceEpoch.compareTo(
      other.updatedAt.microsecondsSinceEpoch,
    );
    if (timestampComparison != 0) {
      return timestampComparison;
    }
    return sourceId.compareTo(other.sourceId);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncVersion &&
          updatedAt == other.updatedAt &&
          sourceId == other.sourceId;

  @override
  int get hashCode => Object.hash(updatedAt, sourceId);
}
