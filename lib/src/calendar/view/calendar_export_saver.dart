// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';
import 'package:flutter/widgets.dart';

Future<ExportSaveResult> saveCalendarExport({
  required BuildContext context,
  required Future<File> Function() prepare,
  String extension = 'ics',
}) {
  return saveExportWithProgress(
    context,
    filename:
        'axichat-calendar-${DateTime.now().microsecondsSinceEpoch}.$extension',
    format: extension.toUpperCase(),
    prepare: (report) async {
      report(ExportStage.encoding, null, null);
      return prepare();
    },
  );
}
