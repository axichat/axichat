// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart' show PlatformException;
import 'package:logging/logging.dart';

import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/storage/chat_calendar_storage.dart';
import 'package:axichat/src/calendar/storage/storage_builders.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_service.dart';

enum CalendarReminderSourceKind { authenticated, guest }

class CalendarReminderSource {
  CalendarReminderSource._(this.storageId, this.kind, this.account);

  final String storageId;
  final CalendarReminderSourceKind kind;
  final NotificationPayloadCodec? account;
  final _issues = StreamController<ReminderAlertIssue?>.broadcast();
  Stream<ReminderAlertIssue?> get issues => _issues.stream.distinct();

  late final String sourceId = switch (kind) {
    CalendarReminderSourceKind.guest => storageId,
    CalendarReminderSourceKind.authenticated => '${account!.token}:$storageId',
  };

  ({CalendarModel calendar, List<MeetingDetails>? meetings})? _snapshot;

  Iterable<_CalendarAlert> _alerts(DateTime now) sync* {
    final snapshot = _snapshot;
    if (snapshot == null) return;
    for (final reminder in snapshot.calendar.scheduledAlertsAfter(now)) {
      yield _CalendarAlert(this, reminder);
    }
    final meetings = snapshot.meetings;
    if (meetings == null) return;
    for (final meeting in meetings.remindersAfter(now)) {
      for (final reminder in meeting.scheduledRemindersAfter(now)) {
        yield _CalendarAlert(this, reminder);
      }
    }
  }
}

final class _CalendarAlert implements Comparable<_CalendarAlert> {
  _CalendarAlert(this.source, this.reminder);

  final CalendarReminderSource source;
  final ScheduledReminder reminder;
  late final int id = reminder.notificationIdFor(source.sourceId);
  late final int legacyId = reminder.legacyNotificationId;
  late final String payload = reminder.payloadFor(source.sourceId);

  static Map<String, List<_CalendarAlert>> indexByPayload(
    Iterable<_CalendarAlert> schedules, {
    required bool legacy,
  }) {
    final index = <String, List<_CalendarAlert>>{};
    for (final schedule in schedules) {
      final key = legacy ? schedule.reminder.legacyPayload : schedule.payload;
      index.putIfAbsent(key, () => <_CalendarAlert>[]).add(schedule);
    }
    return index;
  }

  @override
  int compareTo(_CalendarAlert other) {
    final priority = source.kind.index.compareTo(other.source.kind.index);
    if (priority != 0) return priority;
    final time = reminder.time.compareTo(other.reminder.time);
    return time != 0 ? time : id.compareTo(other.id);
  }
}

class CalendarReminderController {
  CalendarReminderController({
    required NotificationService notificationService,
    DateTime Function()? now,
  }) : _notificationService = notificationService,
       _now = now ?? DateTime.now;

  final NotificationService _notificationService;
  final DateTime Function() _now;
  final AsyncQueue _reconciliation = AsyncQueue();
  final _sources = <String, CalendarReminderSource>{};
  final _log = Logger('CalendarReminderController');
  Timer? _refreshTimer;
  AppLocalizations? _localizations;

  AppLocalizations get _l10n =>
      _localizations ?? lookupAppLocalizations(const Locale('en'));

  void updateLocalizations(AppLocalizations localizations) {
    _localizations = localizations;
  }

  Future<bool> requestReminderPermissions() async {
    return (await _notificationService.requestReminderPermissions()).isGranted;
  }

  CalendarReminderSource registerSource({
    required String sourceId,
    required CalendarReminderSourceKind kind,
    required String? accountJid,
  }) {
    if (sourceId.isEmpty) throw ArgumentError.value(sourceId, 'sourceId');
    final account = NotificationPayloadCodec.forAccount(accountJid);
    if ((kind == CalendarReminderSourceKind.authenticated) !=
        (account != null)) {
      throw ArgumentError('Invalid calendar reminder owner.');
    }
    final source = CalendarReminderSource._(sourceId, kind, account);
    _sources[source.sourceId] = source;
    return source;
  }

  bool _registered(CalendarReminderSource source) =>
      identical(_sources[source.sourceId], source);

  Future<void> releaseSource(CalendarReminderSource source) async {
    if (_registered(source)) _sources.remove(source.sourceId);
    if (_sources.isEmpty) _refreshTimer?.cancel();
    await source._issues.close();
  }

  Future<void> syncSource({
    required CalendarReminderSource source,
    required CalendarModel calendar,
    required List<MeetingDetails>? meetings,
  }) {
    if (!_registered(source)) return Future.value();
    source._snapshot = (calendar: calendar, meetings: meetings);
    return reconcile();
  }

  Future<void> activateAccount(String accountJid) {
    final token = NotificationPayloadCodec.accountToken(accountJid);
    if (token == null) throw ArgumentError('Missing reminder owner.');
    return _cancelSources(
      (id) =>
          id.indexOf(':') == token.length &&
          id.startsWith(':$authStoragePrefix:', token.length) &&
          !id.startsWith('$token:'),
    );
  }

  Future<void> cancelAccount(String accountJid) {
    final token = NotificationPayloadCodec.accountToken(accountJid);
    if (token == null) throw ArgumentError('Missing reminder owner.');
    return _cancelSources(
      (id) =>
          id.startsWith('$token:$authStoragePrefix:') ||
          id.startsWith('$authStoragePrefix:'),
    );
  }

  Future<void> _cancelSources(bool Function(String sourceId) matches) {
    _sources.removeWhere((id, _) => matches(id));
    if (_sources.isEmpty) _refreshTimer?.cancel();
    bool shouldCancel(String? payload) {
      final id = ScheduledReminder.payloadSource(payload);
      return id != null && matches(id);
    }

    _notificationService.cancelInAppReminders(shouldCancel);
    return _reconciliation.run(() async {
      try {
        final pending = await _notificationService
            .pendingNotificationRequests();
        await Future.wait([
          for (final request in pending)
            if (shouldCancel(request.payload))
              _notificationService.cancelNotification(request.id),
        ]);
      } finally {
        unawaited(reconcile());
      }
    });
  }

  Future<void> reconcile() => _reconciliation.run(() async {
    if (!_sources.values.any((source) => source._snapshot != null)) return;
    try {
      await _reconcile();
    } on PlatformException catch (error, stack) {
      _log.warning('Unable to schedule calendar reminders.', error, stack);
      for (final source in _sources.values) {
        if (source._snapshot != null) {
          source._issues.add(ReminderAlertIssue.unavailable);
        }
      }
    }
  });

  CalendarReminderSource? _sourceForPayload(String? payload, String? id) {
    if (id == null) return null;
    for (final source in _sources.values) {
      if (id != source.sourceId && id != source.storageId) continue;
      if (source.kind == CalendarReminderSourceKind.authenticated &&
          source._snapshot?.meetings == null &&
          ScheduledReminder.isMeetingPayload(payload, id)) {
        return null;
      }
      return source;
    }
    return null;
  }

  Future<void> _reconcile() async {
    await _notificationService.init();
    await _notificationService.refreshTimeZone();
    final pending = await _notificationService.pendingNotificationRequests();
    final display = await _notificationService
        .hasNotificationDisplayPermission();
    final exact = await _notificationService.hasReminderSchedulingPermission();
    final now = _now();
    final sources = _sources.values.where((s) => s._snapshot != null).toList();
    final schedules = [for (final source in sources) ...source._alerts(now)]
      ..sort();

    _refreshTimer?.cancel();
    DateTime? refreshAt;
    for (final schedule in schedules) {
      final time = schedule.reminder.time;
      if (refreshAt == null || time.isBefore(refreshAt)) refreshAt = time;
    }
    if (refreshAt != null) {
      _refreshTimer = Timer(
        refreshAt.difference(_now()) + const Duration(seconds: 1),
        () => unawaited(reconcile()),
      );
    }
    final issues = <CalendarReminderSource, ReminderAlertIssue>{};
    void reportIssues() {
      for (final source in sources) {
        if (!_registered(source)) continue;
        source._issues.add(switch (issues[source]) {
          ReminderAlertIssue.capacity
              when _notificationService.remindersRequireApp =>
            ReminderAlertIssue.appOnlyCapacity,
          final issue => issue,
        });
      }
    }

    final managedIds = <int>{};
    final unloadedGuestIds = <int>[];
    final adoptedIds = <int, int>{};
    final protectedSchedules = <int>{};
    late final legacySchedules = _CalendarAlert.indexByPayload(
      schedules,
      legacy: true,
    );
    final schedulesBySource =
        Map<
          CalendarReminderSource,
          Map<String, List<_CalendarAlert>>
        >.identity();
    final chatPrefix = '$authStoragePrefix:$chatCalendarStorageIdPrefix';
    var reserved = 0;
    for (final notification in pending) {
      if (ScheduledReminder.isLegacyPayload(notification.payload)) {
        final matches = [
          for (final schedule
              in legacySchedules[notification.payload] ??
                  const <_CalendarAlert>[])
            if (schedule.legacyId == notification.id) schedule,
        ];
        if (matches.length == 1 &&
            sources.any(
              (source) =>
                  source.kind == CalendarReminderSourceKind.authenticated,
            ) &&
            sources.length == _sources.length) {
          final match = matches.single;
          adoptedIds[match.id] = notification.id;
          managedIds.add(notification.id);
        } else {
          reserved++;
          for (final match in matches) {
            protectedSchedules.add(match.id);
          }
        }
        continue;
      }
      final id = ScheduledReminder.payloadSource(notification.payload);
      if (id != null &&
          (id.startsWith(chatPrefix) ||
              id.startsWith(chatPrefix, id.indexOf(':') + 1))) {
        managedIds.add(notification.id);
        continue;
      }
      final source = _sourceForPayload(notification.payload, id);
      if (source != null && source._snapshot != null) {
        managedIds.add(notification.id);
        final byPayload = schedulesBySource.putIfAbsent(
          source,
          () => _CalendarAlert.indexByPayload(
            schedules.where((schedule) => identical(schedule.source, source)),
            legacy: false,
          ),
        );
        for (final schedule
            in byPayload[notification.payload] ?? const <_CalendarAlert>[]) {
          if (schedule.id != notification.id &&
              schedule.legacyId == notification.id) {
            adoptedIds[schedule.id] = notification.id;
          }
        }
      } else if (source?.kind == CalendarReminderSourceKind.guest) {
        unloadedGuestIds.add(notification.id);
      } else {
        reserved++;
      }
    }
    final available = (ReminderPreferences.maxScheduledNotifications - reserved)
        .clamp(0, ReminderPreferences.maxScheduledNotifications);
    final desired = <int, _CalendarAlert>{};
    for (final schedule in schedules) {
      final id = schedule.id;
      if (protectedSchedules.contains(id)) continue;
      if (desired.length >= available) {
        issues[schedule.source] = ReminderAlertIssue.capacity;
        continue;
      }
      final notificationId = switch (adoptedIds[id]) {
        final legacyId? => legacyId,
        null => id,
      };
      desired[notificationId] = schedule;
    }
    final retainedGuestIds = unloadedGuestIds
        .take(available - desired.length)
        .toSet();
    if (!display || !exact) {
      final issue = display
          ? ReminderAlertIssue.exactAlarmPermission
          : ReminderAlertIssue.notificationPermission;
      for (final schedule in schedules) {
        issues[schedule.source] = issue;
      }
    }
    if (schedules.isNotEmpty && !display) {
      final retainedPayloads = {
        for (final schedule in schedules) schedule.payload,
      };
      final adoptedNotificationIds = adoptedIds.values.toSet();
      for (final notification in pending) {
        if (managedIds.contains(notification.id) &&
            !adoptedNotificationIds.contains(notification.id) &&
            !retainedPayloads.contains(notification.payload)) {
          await _notificationService.cancelNotification(notification.id);
        }
      }
      reportIssues();
      return;
    }

    final current = <int, PendingNotificationReference>{
      for (final PendingNotificationReference notification in pending)
        notification.id: notification,
    };
    late final platformPayloads = {
      for (final notification in pending)
        if (notification.platformScheduled) notification.payload,
    };
    managedIds.addAll(unloadedGuestIds);
    final obsolete = {
      for (final notification in pending)
        if (managedIds.contains(notification.id) &&
            !retainedGuestIds.contains(notification.id) &&
            !desired.containsKey(notification.id))
          notification.id: notification,
    };
    final desiredPayloads = {
      for (final schedule in desired.values) schedule.payload,
    };
    final incompletePayloads = <String>{};
    PendingNotificationReference? replacementFor(String payload) {
      PendingNotificationReference? samePayload;
      PendingNotificationReference? other;
      for (final notification in obsolete.values) {
        if (incompletePayloads.contains(notification.payload)) continue;
        if (notification.payload == payload) {
          if (samePayload == null || notification.id < samePayload.id) {
            samePayload = notification;
          }
        } else if (!desiredPayloads.contains(notification.payload) &&
            (other == null || notification.id < other.id)) {
          other = notification;
        }
      }
      return samePayload ?? other;
    }

    for (final entry in desired.entries) {
      final source = entry.value.source;
      if (!_registered(source)) return;
      final reminder = entry.value.reminder;
      final title = reminder.title(_l10n);
      final body = reminder.body == '' ? null : reminder.body;
      final payload = entry.value.payload;
      final existing = current[entry.key];
      if (existing?.title == title &&
          existing?.body == body &&
          existing?.payload == payload &&
          (existing?.platformScheduled != true || exact) &&
          !(existing?.awaitingSchedulingPermission == true && exact)) {
        if (existing?.platformScheduled == false) {
          issues.putIfAbsent(source, () => ReminderAlertIssue.appOnly);
        }
        continue;
      }
      final NotificationSchedulingResult result;
      try {
        if (existing?.platformScheduled == true &&
            (!exact || _notificationService.requiresRemovalBeforeReplacement)) {
          await _notificationService.cancelNotification(entry.key);
          if (!_registered(source)) return;
        }
        result = await _notificationService.scheduleNotification(
          id: entry.key,
          scheduledAt: reminder.time,
          exact: exact,
          groupKey: source.account?.messageGroup,
          title: title,
          body: body,
          payload: payload,
          urgency: NotificationUrgency.timeSensitive,
          preservePlatformSchedule:
              exact &&
              (existing?.platformScheduled == true ||
                  platformPayloads.contains(payload)),
        );
      } on PlatformException catch (error, stack) {
        _log.warning('Unable to schedule reminder.', error, stack);
        issues[source] = ReminderAlertIssue.unavailable;
        incompletePayloads.add(payload);
        continue;
      }
      if (!_registered(source)) return;
      if (result == NotificationSchedulingResult.inApp) {
        issues.putIfAbsent(source, () => ReminderAlertIssue.appOnly);
      }
      if (result == NotificationSchedulingResult.skipped) {
        issues[source] = ReminderAlertIssue.unavailable;
        incompletePayloads.add(payload);
      } else if (existing == null && obsolete.isNotEmpty) {
        final retired = replacementFor(payload);
        if (retired != null) {
          await _notificationService.cancelNotification(retired.id);
          obsolete.remove(retired.id);
        }
      }
    }

    for (final notification in obsolete.values) {
      if (!sources.every(_registered)) return;
      if (!incompletePayloads.contains(notification.payload)) {
        await _notificationService.cancelNotification(notification.id);
      }
    }

    reportIssues();
  }
}
