// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/sync/calendar_snapshot_codec.dart';
import 'package:axichat/src/storage/models/file_models.dart';

extension CalendarSnapshotMetadata on FileMetadataData {
  bool get isCalendarSnapshot {
    final normalizedMimeType = mimeType?.trim().toLowerCase();
    if (normalizedMimeType == CalendarSnapshotCodec.mimeType) {
      return true;
    }
    final snapshotExtension = CalendarSnapshotCodec.fileExtension.toLowerCase();
    if (_matchesSnapshotExtension(filename, snapshotExtension)) {
      return true;
    }
    final sources = sourceUrls;
    if (sources == null || sources.isEmpty) {
      return false;
    }
    for (final String source in sources) {
      final sourcePath = _snapshotSourcePath(source);
      if (_matchesSnapshotExtension(sourcePath, snapshotExtension)) {
        return true;
      }
    }
    return false;
  }
}

bool _matchesSnapshotExtension(String value, String snapshotExtension) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  return trimmed.toLowerCase().endsWith(snapshotExtension);
}

String _snapshotSourcePath(String source) {
  final trimmed = source.trim();
  if (trimmed.isEmpty) {
    return trimmed;
  }
  final uri = Uri.tryParse(trimmed);
  return (uri?.path ?? trimmed);
}
