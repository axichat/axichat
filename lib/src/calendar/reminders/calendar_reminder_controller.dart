// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:ui';

import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_service.dart';

enum CalendarReminderSourceKind { authenticated, guest }

class CalendarReminderSource {
  CalendarReminderSource._(this.sourceId, this.kind);

  final String sourceId;
  final CalendarReminderSourceKind kind;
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
  final Map<
    String,
    ({CalendarReminderSource source, List<Reminder>? reminders})
  >
  _sources = {};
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
  }) {
    if (sourceId.isEmpty) throw ArgumentError.value(sourceId, 'sourceId');
    final source = CalendarReminderSource._(sourceId, kind);
    _sources[sourceId] = (source: source, reminders: null);
    return source;
  }

  Future<void> releaseSource(CalendarReminderSource source) =>
      _reconciliation.run(() async {
        if (identical(_sources[source.sourceId]?.source, source)) {
          _sources.remove(source.sourceId);
        }
      });

  Future<({bool permissionNeeded, DateTime? refreshAt})> syncSource({
    required CalendarReminderSource source,
    required Iterable<Reminder> reminders,
  }) {
    final snapshot = List<Reminder>.unmodifiable(reminders);
    return _reconciliation.run(() async {
      if (!identical(_sources[source.sourceId]?.source, source)) {
        return (permissionNeeded: false, refreshAt: null);
      }
      _sources[source.sourceId] = (source: source, reminders: snapshot);
      final result = await _reconcile();
      final now = _now();
      final times = snapshot
          .expand((reminder) => reminder.scheduledRemindersAfter(now))
          .map((reminder) => reminder.time);
      DateTime? refreshAt;
      for (final time in times) {
        if (refreshAt == null || time.isBefore(refreshAt)) refreshAt = time;
      }
      return (
        permissionNeeded: refreshAt != null && result,
        refreshAt: refreshAt,
      );
    });
  }

  Future<void> reconcile() => _reconciliation.run(() async {
    await _reconcile();
  });

  CalendarReminderSource? _sourceForPayload(String? payload) {
    for (final entry in _sources.values) {
      if (ScheduledReminder.payloadBelongsToSource(
        payload,
        entry.source.sourceId,
      )) {
        return entry.source;
      }
    }
    return null;
  }

  Future<bool> _reconcile() async {
    await _notificationService.init();
    await _notificationService.refreshTimeZone();

    final DateTime now = _now();
    final schedules =
        [
          for (final entry in _sources.values)
            if (entry.reminders case final reminders?)
              for (final reminder in reminders)
                for (final scheduled in reminder.scheduledRemindersAfter(now))
                  (source: entry.source, reminder: scheduled),
        ]..sort((first, second) {
          final priority = first.source.kind.index.compareTo(
            second.source.kind.index,
          );
          if (priority != 0) return priority;
          final time = first.reminder.time.compareTo(second.reminder.time);
          return time != 0
              ? time
              : first.reminder
                    .notificationIdFor(first.source.sourceId)
                    .compareTo(
                      second.reminder.notificationIdFor(second.source.sourceId),
                    );
        });

    final List<PendingNotificationReference> pending =
        await _notificationService.pendingNotificationRequests();
    final managedIds = <int>{};
    final unloadedGuestIds = <int>[];
    final adoptedIds = <int, int>{};
    final protectedSchedules = <int>{};
    var reserved = 0;
    for (final notification in pending) {
      if (ScheduledReminder.isLegacyPayload(notification.payload)) {
        final matches = schedules
            .where(
              (schedule) =>
                  schedule.reminder.legacyNotificationId == notification.id &&
                  schedule.reminder.legacyPayload == notification.payload,
            )
            .toList();
        if (matches.length == 1 &&
            _sources.values.any(
              (entry) =>
                  entry.source.kind ==
                      CalendarReminderSourceKind.authenticated &&
                  entry.reminders != null,
            ) &&
            _sources.values.every((entry) => entry.reminders != null)) {
          final match = matches.single;
          adoptedIds[match.reminder.notificationIdFor(match.source.sourceId)] =
              notification.id;
          managedIds.add(notification.id);
        } else {
          reserved++;
          for (final match in matches) {
            protectedSchedules.add(
              match.reminder.notificationIdFor(match.source.sourceId),
            );
          }
        }
        continue;
      }
      final source = _sourceForPayload(notification.payload);
      if (source != null && _sources[source.sourceId]?.reminders != null) {
        managedIds.add(notification.id);
        for (final schedule in schedules) {
          if (identical(schedule.source, source) &&
              schedule.reminder.legacyNotificationId == notification.id &&
              schedule.reminder.payloadFor(source.sourceId) ==
                  notification.payload) {
            adoptedIds[schedule.reminder.notificationIdFor(source.sourceId)] =
                notification.id;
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
    final desired = {
      for (final schedule
          in schedules
              .where(
                (schedule) => !protectedSchedules.contains(
                  schedule.reminder.notificationIdFor(schedule.source.sourceId),
                ),
              )
              .take(available))
        switch (adoptedIds[schedule.reminder.notificationIdFor(
          schedule.source.sourceId,
        )]) {
          final existingId? => existingId,
          null => schedule.reminder.notificationIdFor(schedule.source.sourceId),
        }: schedule,
    };
    final retainedGuestIds = unloadedGuestIds
        .take(available - desired.length)
        .toSet();
    if (schedules.isNotEmpty &&
        !await _notificationService.hasNotificationDisplayPermission()) {
      final retainedPayloads = {
        for (final schedule in schedules)
          schedule.reminder.payloadFor(schedule.source.sourceId),
      };
      for (final notification in pending) {
        if (managedIds.contains(notification.id) &&
            !adoptedIds.containsValue(notification.id) &&
            !retainedPayloads.contains(notification.payload)) {
          await _notificationService.cancelNotification(notification.id);
        }
      }
      return true;
    }

    final Map<int, PendingNotificationReference> current =
        <int, PendingNotificationReference>{
          for (final PendingNotificationReference notification in pending)
            notification.id: notification,
        };
    final bool hasReminderSchedulingPermission = await _notificationService
        .hasReminderSchedulingPermission();
    final obsolete = {
      for (final notification in pending)
        if ((managedIds.contains(notification.id) ||
                unloadedGuestIds.contains(notification.id)) &&
            !retainedGuestIds.contains(notification.id) &&
            !desired.containsKey(notification.id))
          notification.id: notification,
    };
    final desiredPayloads = {
      for (final schedule in desired.values)
        schedule.reminder.payloadFor(schedule.source.sourceId),
    };
    final incompletePayloads = <String>{};
    for (final entry in desired.entries) {
      final source = entry.value.source;
      if (!identical(_sources[source.sourceId]?.source, source)) continue;
      final reminder = entry.value.reminder;
      final String title = reminder.title(_l10n);
      final String payload = reminder.payloadFor(source.sourceId);
      final PendingNotificationReference? existing = current[entry.key];
      if (existing?.title == title &&
          existing?.body == reminder.body &&
          existing?.payload == payload &&
          (existing?.platformScheduled != true ||
              hasReminderSchedulingPermission) &&
          !(existing?.awaitingSchedulingPermission == true &&
              hasReminderSchedulingPermission)) {
        continue;
      }
      final result = await _notificationService.scheduleNotification(
        id: entry.key,
        scheduledAt: reminder.time,
        title: title,
        body: reminder.body,
        payload: payload,
        urgency: NotificationUrgency.timeSensitive,
        preservePlatformSchedule:
            hasReminderSchedulingPermission &&
            (existing?.platformScheduled == true ||
                pending.any(
                  (notification) =>
                      notification.platformScheduled &&
                      notification.payload == payload,
                )),
      );
      if (result == NotificationSchedulingResult.skipped) {
        incompletePayloads.add(payload);
      } else if (existing == null && obsolete.isNotEmpty) {
        final replacements =
            obsolete.values
                .where(
                  (notification) =>
                      !incompletePayloads.contains(notification.payload) &&
                      (notification.payload == payload ||
                          !desiredPayloads.contains(notification.payload)),
                )
                .toList()
              ..sort((first, second) {
                if (first.payload == payload && second.payload != payload) {
                  return -1;
                }
                if (second.payload == payload && first.payload != payload) {
                  return 1;
                }
                return first.id.compareTo(second.id);
              });
        if (replacements.isNotEmpty) {
          final retired = replacements.first;
          await _notificationService.cancelNotification(retired.id);
          obsolete.remove(retired.id);
        }
      }
    }

    for (final notification in obsolete.values) {
      if (!incompletePayloads.contains(notification.payload)) {
        await _notificationService.cancelNotification(notification.id);
      }
    }

    return schedules.isNotEmpty && !hasReminderSchedulingPermission;
  }
}
