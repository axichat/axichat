// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/common/attachment_import_source.dart';

final class CalendarTaskAttachmentImportSource
    implements AttachmentImportSource {
  CalendarTaskAttachmentImportSource({required this.task});

  static const String _attachmentFileName = 'calendar_task.ics';
  static const String _attachmentMimeType = 'text/calendar';

  final CalendarTask task;

  late final List<int> _contents = utf8.encode(
    const CalendarTransferService().encodeTaskIcs(task: task),
  );

  @override
  String get path => _attachmentFileName;

  @override
  String get fileName => _attachmentFileName;

  @override
  String get mimeType => _attachmentMimeType;

  @override
  Future<int> loadSizeBytes() async => _contents.length;

  @override
  Future<File> copyTo(File destination) async {
    try {
      await destination.parent.create(recursive: true);
      return await destination.writeAsBytes(_contents, flush: true);
    } on FileSystemException catch (error) {
      throw AttachmentImportException(error);
    }
  }
}
