// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models/message_collection_models.dart';

extension MessageCollectionEntryX on MessageCollectionEntry {
  bool get isCustom => !isSystem;

  SystemMessageCollection? get systemCollection =>
      SystemMessageCollection.fromId(id);

  String get displayTitle {
    if (isCustom) {
      return id;
    }
    final normalized = title?.trim();
    if (normalized == null || normalized.isEmpty) {
      return systemCollection?.id ?? id;
    }
    return normalized;
  }
}
