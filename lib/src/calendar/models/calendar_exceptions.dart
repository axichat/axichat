// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/localization/app_localizations.dart';

enum CalendarFailure {
  taskNotFound,
  titleEmpty,
  titleTooLong,
  descriptionTooLong,
  inputInvalid,
  criticalPathRepeatConflict,
  addFailed,
  updateFailed,
  deleteFailed,
  network,
  storage,
  unknown;

  static CalendarFailure from(
    Object error, {
    CalendarFailure fallback = CalendarFailure.unknown,
  }) => switch (error) {
    CalendarTaskNotFoundException() => CalendarFailure.taskNotFound,
    CalendarValidationException(:final failure) => failure,
    CalendarStorageException() => CalendarFailure.storage,
    CalendarSyncException() ||
    SocketException() ||
    HttpException() => CalendarFailure.network,
    FileSystemException() => CalendarFailure.storage,
    _ => fallback,
  };

  String resolve(AppLocalizations l10n) => switch (this) {
    CalendarFailure.taskNotFound => l10n.calendarErrorTaskNotFound,
    CalendarFailure.titleEmpty => l10n.calendarErrorTitleEmpty,
    CalendarFailure.titleTooLong => l10n.calendarTaskTitleTooLong(
      calendarTaskTitleMaxLength,
    ),
    CalendarFailure.descriptionTooLong => l10n.calendarErrorDescriptionTooLong,
    CalendarFailure.inputInvalid => l10n.calendarErrorInputInvalid,
    CalendarFailure.criticalPathRepeatConflict =>
      l10n.calendarCriticalPathRepeatConflict,
    CalendarFailure.addFailed => l10n.calendarErrorAddFailed,
    CalendarFailure.updateFailed => l10n.calendarErrorUpdateFailed,
    CalendarFailure.deleteFailed => l10n.calendarErrorDeleteFailed,
    CalendarFailure.network => l10n.calendarErrorNetwork,
    CalendarFailure.storage => l10n.calendarErrorStorage,
    CalendarFailure.unknown => l10n.calendarErrorUnknown,
  };
}

sealed class CalendarException implements Exception {
  const CalendarException();

  String get message;

  String? get context => null;

  @override
  String toString() =>
      'CalendarException: $message${context != null ? ' ($context)' : ''}';
}

final class CalendarStorageException extends CalendarException {
  const CalendarStorageException(this.message, [this.context]);

  @override
  final String message;

  @override
  final String? context;
}

final class CalendarSyncException extends CalendarException {
  const CalendarSyncException(this.message, [this.context]);

  @override
  final String message;

  @override
  final String? context;
}

final class CalendarValidationException extends CalendarException {
  const CalendarValidationException(
    String field,
    String reason, {
    this.failure = CalendarFailure.inputInvalid,
  }) : _field = field,
       _reason = reason;

  final String _field;
  final String _reason;
  final CalendarFailure failure;

  @override
  String get message => 'Validation failed';

  @override
  String get context => 'field=$_field reason=$_reason';
}

final class CalendarTaskNotFoundException extends CalendarException {
  const CalendarTaskNotFoundException(String taskId) : _taskId = taskId;

  final String _taskId;

  @override
  String get message => 'Task not found';

  @override
  String get context => 'taskId=$_taskId';
}

final class CalendarDayEventNotFoundException extends CalendarException {
  const CalendarDayEventNotFoundException(String eventId) : _eventId = eventId;

  final String _eventId;

  @override
  String get message => 'Day event not found';

  @override
  String get context => 'eventId=$_eventId';
}

final class CalendarConflictException extends CalendarException {
  const CalendarConflictException(this.message, [this.context]);

  @override
  final String message;

  @override
  final String? context;
}
