// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

Future<ExportSaveResult> saveCalendarExport({
  required BuildContext context,
  required Future<File> Function() prepare,
  String extension = 'ics',
  String fileNamePrefix = 'axichat_calendar',
}) {
  final timestamp = DateTime.now()
      .toUtc()
      .toIso8601String()
      .replaceAll(':', '')
      .replaceAll('-', '');
  return saveExportWithProgress(
    context,
    filename: '$fileNamePrefix-$timestamp.$extension',
    format: extension.toUpperCase(),
    prepare: (report) async {
      report(ExportStage.encoding, null, null);
      return prepare();
    },
  );
}

String calendarExportFailureMessage(Object error, AppLocalizations l10n) =>
    switch (error) {
      CalendarIcsExportFailure failure => failure.message(l10n),
      CalendarException() => CalendarFailure.from(error).resolve(l10n),
      PlatformException(
        code: 'permission_denied' || 'destination_unavailable',
      ) =>
        l10n.calendarTransferFileAccessFailed,
      _ => l10n.transferFailed,
    };
