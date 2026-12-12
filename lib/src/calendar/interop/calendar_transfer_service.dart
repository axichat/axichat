// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/calendar/models/calendar_alarm.dart';

import 'dart:io';

import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/export_file_saver.dart';

import 'package:path/path.dart' as p;
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';

const String _taskIcsExportPrefix = 'calendar_task';
const String _dayEventIcsExportPrefix = 'calendar_event';
const String _availabilityIcsExportPrefix = 'calendar_availability';
const int _calendarImportMaxBytes = 20 * 1024 * 1024;
const String _calendarImportTooLargeError = 'Calendar import file too large.';

class CalendarImportResult {
  const CalendarImportResult({
    this.tasks = const [],
    this.dayEvents = const [],
    this.criticalPaths = const [],
    this.model,
    this.isFullModel = false,
  });

  final List<CalendarTask> tasks;

  final List<DayEvent> dayEvents;

  final List<CalendarCriticalPath> criticalPaths;

  final CalendarModel? model;

  final bool isFullModel;

  void validateImportedValues() {
    model?.validateImportedValues();
    for (final task in tasks) {
      task.validateImportedValues();
    }
    for (final event in dayEvents) {
      event.icsMeta?.validateCoordinates();
      event.icsMeta?.validateAlarms();
      event.recurrence?.validateImportedValues();
      RecurrenceRule.validateMetadata(event.icsMeta);
    }
  }
}

class CalendarTransferService {
  const CalendarTransferService({
    Future<Directory> Function()? tempDirectoryProvider,
  }) : _tempDirectoryProvider =
           tempDirectoryProvider ?? appOwnedTemporaryRootDirectory;

  final Future<Directory> Function() _tempDirectoryProvider;
  static const CalendarIcsCodec _icsCodec = CalendarIcsCodec();

  Future<File> exportTasksIcs({
    required Iterable<CalendarTask> tasks,
    CalendarCollection? sourceCollection,
    String? fileNamePrefix,
  }) async {
    final Directory directory = await _tempDirectoryProvider();
    final String prefix = fileNamePrefix ?? 'axichat_calendar';
    final String timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('-', '');
    final String path = p.join(directory.path, '$prefix-$timestamp.ics');
    final String contents = _icsCodec.encode(
      _modelFromTasks(tasks, sourceCollection: sourceCollection),
    );
    return _writeExport(path, contents);
  }

  Future<File> exportTaskIcs({
    required CalendarTask task,
    String? fileNamePrefix,
  }) async {
    return exportTasksIcs(
      tasks: <CalendarTask>[task],
      fileNamePrefix: fileNamePrefix ?? _taskIcsExportPrefix,
    );
  }

  Future<File> exportCriticalPathIcs({
    required CalendarCriticalPath path,
    required Iterable<CalendarTask> tasks,
    CalendarCollection? sourceCollection,
    String? fileNamePrefix,
  }) {
    return exportIcs(
      model: _modelFromTasks(
        tasks,
        criticalPath: path,
        sourceCollection: sourceCollection,
      ),
      fileNamePrefix: fileNamePrefix ?? 'calendar_critical_path',
    );
  }

  String encodeTaskIcs({required CalendarTask task}) =>
      _icsCodec.encode(_modelFromTasks(<CalendarTask>[task]));

  Future<File> exportDayEventIcs({
    required DayEvent event,
    String? fileNamePrefix,
  }) async {
    final CalendarModel model = _modelFromDayEvents(<DayEvent>[event]);
    return exportIcs(
      model: model,
      fileNamePrefix: fileNamePrefix ?? _dayEventIcsExportPrefix,
    );
  }

  Future<File> exportAvailabilityIcs({
    required CalendarAvailabilityOverlay overlay,
    List<CalendarTimeZoneDefinition> timeZones = const [],
    String? fileNamePrefix,
  }) {
    final DateTime now = DateTime.now();
    final Set<String> referencedTimeZones = <String>{
      ?overlay.rangeStart.tzid?.trim(),
      ?overlay.rangeEnd.tzid?.trim(),
      for (final interval in overlay.intervals) ...<String>{
        ?interval.start.tzid?.trim(),
        ?interval.end.tzid?.trim(),
      },
    }..removeWhere((timeZone) => timeZone.isEmpty);
    final List<CalendarTimeZoneDefinition> requiredTimeZones = timeZones
        .where((definition) => referencedTimeZones.contains(definition.tzid))
        .toList(growable: false);
    final CalendarModel model = CalendarModel(
      availabilityOverlays: <String, CalendarAvailabilityOverlay>{
        'freebusy-${now.toUtc().microsecondsSinceEpoch}': overlay,
      },
      collection: requiredTimeZones.isEmpty
          ? null
          : CalendarCollection(
              id: '',
              name: '',
              version: '2.0',
              timeZones: requiredTimeZones,
            ),
      lastModified: now,
      checksum: '',
    );
    return exportIcs(
      model: model.copyWith(checksum: model.calculateChecksum()),
      fileNamePrefix: fileNamePrefix ?? _availabilityIcsExportPrefix,
    );
  }

  Future<File> exportIcs({
    required CalendarModel model,
    String? fileNamePrefix,
  }) async {
    final Directory directory = await _tempDirectoryProvider();
    final String prefix = fileNamePrefix ?? 'axichat_calendar';
    final String timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('-', '');
    final String path = p.join(directory.path, '$prefix-$timestamp.ics');
    final String contents = _icsCodec.encode(model);
    return _writeExport(path, contents);
  }

  Future<File> exportModel({
    required CalendarModel model,
    String? fileNamePrefix,
  }) async {
    final CalendarModel backupModel = model.copyWith(
      checksum: model.calculateChecksum(),
    );
    final Directory directory = await _tempDirectoryProvider();
    final String prefix = fileNamePrefix ?? 'axichat_calendar_full';
    final String timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('-', '');
    final String path = p.join(directory.path, '$prefix-$timestamp.json');
    final String contents = jsonEncode(<String, Object>{
      'version': 2,
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'checksum': backupModel.checksum,
      'calendar_model': backupModel.toJson(),
    });
    return _writeExport(path, contents);
  }

  Future<File> _writeExport(String path, String contents) async {
    final file = File(path);
    await file.create(exclusive: true);
    try {
      await file.writeAsString(contents, flush: true);
      return file;
    } on FileSystemException {
      try {
        await file.delete();
      } on FileSystemException {
      }
      rethrow;
    }
  }

  CalendarModel _modelFromTasks(
    Iterable<CalendarTask> tasks, {
    CalendarCriticalPath? criticalPath,
    CalendarCollection? sourceCollection,
  }) {
    final List<CalendarTask> exportedTasks = criticalPath == null
        ? tasks.toList(growable: false)
        : criticalPath.orderedAvailableTasks(tasks);
    if (criticalPath != null && exportedTasks.length < 2) {
      throw CalendarIcsExportFailure.criticalPathRequiresTwoTasks;
    }
    final Map<String, CalendarTask> mapped =
        Map<String, CalendarTask>.fromEntries(
          exportedTasks.map((task) => MapEntry(task.id, task)),
        );
    final CalendarCriticalPath? exportedPath = criticalPath == null
        ? null
        : criticalPath.copyWith(
            taskIds: exportedTasks
                .map((task) => task.id)
                .toList(growable: false),
          );
    final DateTime now = DateTime.now();
    final CalendarModel model = CalendarModel(
      tasks: mapped,
      criticalPaths: exportedPath == null
          ? const <String, CalendarCriticalPath>{}
          : <String, CalendarCriticalPath>{exportedPath.id: exportedPath},
      collection: switch ((exportedPath, sourceCollection)) {
        (final path?, _) => CalendarCollection(
          id: path.id,
          name: path.name,
          version: '2.0',
          timeZones: sourceCollection?.timeZones ?? const [],
        ),
        (null, final source?) when source.timeZones.isNotEmpty =>
          CalendarCollection(
            id: source.id,
            name: '',
            version: '2.0',
            timeZones: source.timeZones,
          ),
        _ => null,
      },
      lastModified: now,
      checksum: '',
    );
    return model.copyWith(checksum: model.calculateChecksum());
  }

  CalendarModel _modelFromDayEvents(Iterable<DayEvent> events) {
    final Map<String, DayEvent> mapped = Map<String, DayEvent>.fromEntries(
      events.map((event) => MapEntry(event.id, event)),
    );
    final DateTime now = DateTime.now();
    final CalendarModel model = CalendarModel(
      dayEvents: mapped,
      lastModified: now,
      checksum: '',
    );
    return model.copyWith(checksum: model.calculateChecksum());
  }

  Future<CalendarImportResult> importFromFile(
    File file, {
    void Function(ExportStage)? onStage,
  }) async {
    onStage?.call(ExportStage.reading);
    final String extension = p.extension(file.path).toLowerCase();
    final int sizeBytes = await file.length();
    if (sizeBytes > _calendarImportMaxBytes) {
      throw const FormatException(_calendarImportTooLargeError);
    }
    final String data = await file.readAsString();
    onStage?.call(ExportStage.decoding);

    if (extension == '.ics') {
      final CalendarModel model = _icsCodec.decode(
        data,
        validateInput: true,
        preserveImportedDates: true,
      );
      return CalendarImportResult(
        tasks: model.tasks.values.toList(),
        dayEvents: model.dayEvents.values.toList(),
        criticalPaths: model.criticalPaths.values.toList(),
        model: model,
        isFullModel: true,
      );
    }

    if (extension == '.json') {
      return _decodeJson(data)..validateImportedValues();
    }

    throw const FormatException('Unsupported calendar format');
  }

  Future<List<CalendarTask>> importTasksFromFile(File file) async {
    final result = await importFromFile(file);
    if (result.isFullModel && result.model != null) {
      return result.model!.tasks.values.toList();
    }
    return result.tasks;
  }

  void _validateItemJson(
    Map<String, dynamic> item, {
    bool includesRecurrence = true,
  }) {
    if (includesRecurrence && item['recurrence'] is Map<String, dynamic>) {
      RecurrenceRule.validateJsonNumbers(
        item['recurrence'] as Map<String, dynamic>,
      );
    }
    if (item['ics_meta'] case final Map<String, dynamic> metadata) {
      if (metadata['alarms'] case final List<dynamic> alarms) {
        for (final alarm in alarms.whereType<Map<String, dynamic>>()) {
          CalendarAlarm.validateJsonNumbers(alarm);
        }
      }
    }
  }

  CalendarImportResult _decodeJson(String input) {
    final dynamic decoded = jsonDecode(input);

    if (decoded is Map<String, dynamic>) {
      final version = decoded['version'] as int?;

      if (version != null &&
          version >= 2 &&
          decoded['calendar_model'] != null) {
        final modelJson = decoded['calendar_model'] as Map<String, dynamic>;
        for (final field in [
          'tasks',
          'day_events',
          'journals',
          'availability',
        ]) {
          if (modelJson[field] case final Map<String, dynamic> values) {
            for (final value
                in values.values.whereType<Map<String, dynamic>>()) {
              _validateItemJson(
                value,
                includesRecurrence: field == 'tasks' || field == 'day_events',
              );
            }
          }
        }
        final model = CalendarModel.fromJson(modelJson);
        return CalendarImportResult(
          tasks: model.tasks.values.toList(),
          dayEvents: model.dayEvents.values.toList(),
          criticalPaths: model.criticalPaths.values.toList(),
          model: model,
          isFullModel: true,
        );
      }

      if (decoded['tasks'] is List) {
        final List<dynamic> tasks = decoded['tasks'] as List<dynamic>;
        return CalendarImportResult(
          tasks: tasks.whereType<Map<String, dynamic>>().map((value) {
            _validateItemJson(value);
            return CalendarTask.fromJson(value);
          }).toList(),
        );
      }
    }

    if (decoded is List) {
      return CalendarImportResult(
        tasks: decoded.whereType<Map<String, dynamic>>().map((value) {
          _validateItemJson(value);
          return CalendarTask.fromJson(value);
        }).toList(),
      );
    }

    throw const FormatException('Invalid calendar JSON');
  }
}
