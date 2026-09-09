// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:ui';

import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_service.dart';

class CalendarReminderController {
  CalendarReminderController({
    required NotificationService notificationService,
    DateTime Function()? now,
  }) : _notificationService = notificationService,
       _now = now ?? DateTime.now;

  final NotificationService _notificationService;
  final DateTime Function() _now;
  final AsyncQueue _reconciliation = AsyncQueue();
  AppLocalizations? _localizations;

  AppLocalizations get _l10n =>
      _localizations ?? lookupAppLocalizations(const Locale('en'));

  void updateLocalizations(AppLocalizations localizations) {
    _localizations = localizations;
  }

  Future<bool> requestReminderPermissions() async {
    return (await _notificationService.requestReminderPermissions()).isGranted;
  }

  Future<({bool permissionNeeded, DateTime? refreshAt})> syncSource({
    required String sourceId,
    required Iterable<Reminder> reminders,
  }) => _reconciliation.run(
    () => _syncSource(sourceId: sourceId, reminders: reminders),
  );

  Future<({bool permissionNeeded, DateTime? refreshAt})> _syncSource({
    required String sourceId,
    required Iterable<Reminder> reminders,
  }) async {
    await _notificationService.init();
    await _notificationService.refreshTimeZone();

    final DateTime now = _now();
    final schedules =
        reminders
            .expand((reminder) => reminder.scheduledRemindersAfter(now))
            .toList()
          ..sort((first, second) {
            final time = first.time.compareTo(second.time);
            return time != 0
                ? time
                : first
                      .notificationIdFor(sourceId)
                      .compareTo(second.notificationIdFor(sourceId));
          });
    final Map<int, ScheduledReminder> desired = {
      for (final schedule in schedules.take(
        ReminderPreferences.maxScheduledNotifications,
      ))
        schedule.notificationIdFor(sourceId): schedule,
    };

    final List<PendingNotificationReference> pending =
        await _notificationService.pendingNotificationRequests();
    for (final PendingNotificationReference notification in pending) {
      if (ScheduledReminder.isLegacyPayload(notification.payload) ||
          ScheduledReminder.payloadBelongsToSource(
                notification.payload,
                sourceId,
              ) &&
              !desired.containsKey(notification.id)) {
        await _notificationService.cancelNotification(notification.id);
      }
    }

    DateTime? refreshAt;
    for (final ScheduledReminder reminder in desired.values) {
      if (refreshAt == null || reminder.time.isBefore(refreshAt)) {
        refreshAt = reminder.time;
      }
    }
    if (desired.isEmpty) {
      return (permissionNeeded: false, refreshAt: null);
    }
    if (!await _notificationService.hasNotificationDisplayPermission()) {
      return (permissionNeeded: true, refreshAt: refreshAt);
    }

    final Map<int, PendingNotificationReference> current =
        <int, PendingNotificationReference>{
          for (final PendingNotificationReference notification in pending)
            if (ScheduledReminder.payloadBelongsToSource(
              notification.payload,
              sourceId,
            ))
              notification.id: notification,
        };
    final bool hasReminderSchedulingPermission = await _notificationService
        .hasReminderSchedulingPermission();
    for (final MapEntry<int, ScheduledReminder> entry in desired.entries) {
      final String title = entry.value.title(_l10n);
      final String payload = entry.value.payloadFor(sourceId);
      final PendingNotificationReference? existing = current[entry.key];
      if (existing?.title == title &&
          existing?.body == entry.value.body &&
          existing?.payload == payload &&
          !(existing?.awaitingSchedulingPermission == true &&
              hasReminderSchedulingPermission)) {
        continue;
      }
      if (existing != null) {
        await _notificationService.cancelNotification(entry.key);
      }
      await _notificationService.scheduleNotification(
        id: entry.key,
        scheduledAt: entry.value.time,
        title: title,
        body: entry.value.body,
        payload: payload,
        urgency: NotificationUrgency.timeSensitive,
      );
    }

    return (
      permissionNeeded: !hasReminderSchedulingPermission,
      refreshAt: refreshAt,
    );
  }
}
