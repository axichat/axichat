// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/foreground_notification_snapshot.dart';

import 'dart:math';

import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:crypto/crypto.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';

part 'reminder_preferences.freezed.dart';
part 'reminder_preferences.g.dart';

enum ReminderAlertIssue {
  notificationPermission,
  exactAlarmPermission,
  capacity,
  appOnly,
  appOnlyCapacity,
  unavailable;

  bool get requiresPermission =>
      this == notificationPermission || this == exactAlarmPermission;
}

enum ReminderAnchor {
  start,
  deadline;

  bool get isStart => this == start;

  bool get isDeadline => this == deadline;
}

enum ReminderKind {
  task,
  dayEvent,
  meeting;

  String get storageKey => switch (this) {
    ReminderKind.task => 'task',
    ReminderKind.dayEvent => 'day',
    ReminderKind.meeting => 'meeting',
  };

  ReminderMessage messageFor(ReminderAnchor anchor, Duration offset) {
    if (anchor.isDeadline) {
      return offset == Duration.zero
          ? ReminderMessage.deadlineNow
          : ReminderMessage.dueIn;
    }
    if (this == ReminderKind.dayEvent) {
      return offset == Duration.zero
          ? ReminderMessage.happeningToday
          : ReminderMessage.inFuture;
    }
    return offset == Duration.zero
        ? ReminderMessage.startingNow
        : ReminderMessage.startsIn;
  }
}

enum ReminderMessage {
  deadlineNow,
  dueIn,
  startingNow,
  startsIn,
  happeningToday,
  inFuture;

  String resolve(AppLocalizations l10n, Duration offset) => switch (this) {
    ReminderMessage.deadlineNow => l10n.calendarReminderDeadlineNow,
    ReminderMessage.dueIn => l10n.calendarReminderDueIn(
      _humanizeDuration(l10n, offset),
    ),
    ReminderMessage.startingNow => l10n.calendarReminderStartingNow,
    ReminderMessage.startsIn => l10n.calendarReminderStartsIn(
      _humanizeDuration(l10n, offset),
    ),
    ReminderMessage.happeningToday => l10n.calendarReminderHappeningToday,
    ReminderMessage.inFuture => l10n.calendarReminderIn(
      _humanizeDuration(l10n, offset),
    ),
  };

  String _humanizeDuration(AppLocalizations l10n, Duration duration) {
    final totalMinutes = max((duration.inSeconds / 60).ceil(), 1);
    final days = totalMinutes ~/ Duration.minutesPerDay;
    final hours =
        (totalMinutes % Duration.minutesPerDay) ~/ Duration.minutesPerHour;
    final minutes = totalMinutes % Duration.minutesPerHour;
    final parts = <String>[];

    if (days > 0) {
      parts.add(l10n.calendarReminderDurationDays(days));
    }
    if (hours > 0) {
      parts.add(l10n.calendarReminderDurationHours(hours));
    }
    if (minutes > 0 || parts.isEmpty) {
      parts.add(l10n.calendarReminderDurationMinutes(minutes));
    }
    return parts.join(' ');
  }
}

class ScheduledReminder {
  const ScheduledReminder({
    required this.kind,
    required this.ownerId,
    required this.ownerTitle,
    required this.time,
    required this.anchor,
    required this.anchorTime,
    required this.offset,
    required this.message,
    this.body,
  });

  final ReminderKind kind;
  final String ownerId;
  final String ownerTitle;
  final DateTime time;
  final ReminderAnchor anchor;
  final DateTime anchorTime;
  final Duration offset;
  final ReminderMessage message;
  final String? body;

  static const _payloadPrefix = 'axichat-calendar-reminder-v2:';

  String payloadFor(String sourceId) =>
      '$_payloadPrefix${Uri.encodeComponent(sourceId)}:'
      '${kind.storageKey}:${Uri.encodeComponent(ownerId)}:'
      '${anchor.name}:${offset.inMicroseconds}';

  String get legacyPayload =>
      'axichat-calendar-reminder-v1:${kind.storageKey}:$ownerId';

  int get legacyNotificationId => _notificationId(null);

  int notificationIdFor(String sourceId) => _notificationId(sourceId);

  int _notificationId(String? sourceId) {
    final input = <String>[
      if (sourceId == null) 'calendar-reminder-v1' else 'calendar-reminder-v2',
      ?sourceId,
      kind.storageKey,
      ownerId,
      anchor.name,
      anchorTime.toUtc().microsecondsSinceEpoch.toString(),
      offset.inMicroseconds.toString(),
      time.toUtc().microsecondsSinceEpoch.toString(),
    ].join('|');
    final digest = sha256.convert(utf8.encode(input));
    return reserveForegroundNotificationId(
      ((digest.bytes[0] << 24) |
              (digest.bytes[1] << 16) |
              (digest.bytes[2] << 8) |
              digest.bytes[3]) &
          0x7fffffff,
    );
  }

  static bool isLegacyPayload(String? payload) =>
      payload?.startsWith('axichat-calendar-reminder-v1:') ?? false;

  static String? payloadSource(String? payload) {
    if (payload == null || !payload.startsWith(_payloadPrefix)) return null;
    final end = payload.indexOf(':', _payloadPrefix.length);
    if (end <= _payloadPrefix.length) return null;
    try {
      return Uri.decodeComponent(payload.substring(_payloadPrefix.length, end));
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  static bool isMeetingPayload(String? payload, String sourceId) =>
      payload?.startsWith(
        '$_payloadPrefix${Uri.encodeComponent(sourceId)}:${ReminderKind.meeting.storageKey}:',
      ) ==
      true;

  String title(AppLocalizations l10n) =>
      '$ownerTitle — ${message.resolve(l10n, offset)}';
}

mixin Reminder {
  String get reminderId;

  ReminderKind get reminderKind;

  String get reminderTitle;

  String? get reminderBody;

  ReminderPreferences get reminderPreferences;

  DateTime? get reminderStart;

  DateTime? get reminderDeadline;

  bool get reminderActive;

  ReminderPreferences get activeReminderPreferences => reminderPreferences
      .forAnchors(scheduledTime: reminderStart, deadline: reminderDeadline);

  List<ScheduledReminder> scheduledRemindersAfter(DateTime now) {
    final scheduled = _unsortedRemindersAfter(now);
    if (scheduled == null) {
      return const <ScheduledReminder>[];
    }
    scheduled.sort((first, second) => first.time.compareTo(second.time));
    return List<ScheduledReminder>.unmodifiable(scheduled);
  }

  bool hasScheduledReminderAfter(DateTime now) =>
      _unsortedRemindersAfter(now)?.isNotEmpty ?? false;

  List<ScheduledReminder>? _unsortedRemindersAfter(DateTime now) {
    if (!reminderActive) return null;
    final preferences = activeReminderPreferences;
    if (!preferences.isEnabled) return null;

    final scheduled = <ScheduledReminder>[];
    void addFor(
      ReminderAnchor anchor,
      DateTime anchorTime,
      List<Duration> offsets,
    ) {
      for (final offset in offsets) {
        final time = anchorTime.subtract(offset);
        if (time.isAfter(now)) {
          scheduled.add(
            ScheduledReminder(
              kind: reminderKind,
              ownerId: reminderId,
              ownerTitle: reminderTitle,
              time: time,
              anchor: anchor,
              anchorTime: anchorTime,
              offset: offset,
              message: reminderKind.messageFor(anchor, offset),
              body: reminderBody,
            ),
          );
        }
      }
    }

    final deadline = reminderDeadline?.toLocal();
    if (deadline != null) {
      addFor(ReminderAnchor.deadline, deadline, preferences.deadlineOffsets);
    }
    final start = reminderStart?.toLocal();
    if (start != null) {
      addFor(ReminderAnchor.start, start, preferences.startOffsets);
    }
    return scheduled;
  }
}

@freezed
@HiveType(typeId: 39)
abstract class ReminderPreferences with _$ReminderPreferences {
  const factory ReminderPreferences({
    @HiveField(0) @Default(true) bool enabled,
    @HiveField(1) @Default(<Duration>[]) List<Duration> startOffsets,
    @HiveField(2) @Default(<Duration>[]) List<Duration> deadlineOffsets,
  }) = _ReminderPreferences;

  const ReminderPreferences._();

  static const int maxScheduledNotifications = 48;
  static const List<CalendarAlarm> emptyAlarms = <CalendarAlarm>[];

  factory ReminderPreferences.defaults() =>
      const ReminderPreferences(enabled: false);

  ReminderPreferences alignedTo(ReminderAnchor anchor) {
    final activeOffsets = anchor.isDeadline ? deadlineOffsets : startOffsets;
    final normalizedActive = _normalizeOffsets(activeOffsets);

    return copyWith(
      enabled: enabled && normalizedActive.isNotEmpty,
      startOffsets: anchor.isDeadline ? const <Duration>[] : normalizedActive,
      deadlineOffsets: anchor.isDeadline
          ? normalizedActive
          : const <Duration>[],
    );
  }

  ReminderPreferences normalized({bool? forceEnabled}) {
    final normalizedStart = _normalizeOffsets(startOffsets);
    final normalizedDeadline = _normalizeOffsets(deadlineOffsets);
    final hasOffsets =
        normalizedStart.isNotEmpty || normalizedDeadline.isNotEmpty;
    final resolvedEnabled = (forceEnabled ?? enabled) && hasOffsets;
    return copyWith(
      enabled: resolvedEnabled,
      startOffsets: normalizedStart,
      deadlineOffsets: normalizedDeadline,
    );
  }

  ReminderPreferences withOffsets(
    Map<ReminderAnchor, List<Duration>> offsets,
  ) => offsets.isEmpty
      ? this
      : copyWith(
          startOffsets: offsets[ReminderAnchor.start] ?? startOffsets,
          deadlineOffsets: offsets[ReminderAnchor.deadline] ?? deadlineOffsets,
        ).normalized(forceEnabled: true);

  bool get isEnabled =>
      enabled && (startOffsets.isNotEmpty || deadlineOffsets.isNotEmpty);

  static bool supportsAnchors({
    required DateTime? scheduledTime,
    required DateTime? deadline,
  }) => scheduledTime != null || deadline != null;

  static bool showsBothAnchors({
    required DateTime? scheduledTime,
    required DateTime? deadline,
  }) => scheduledTime != null && deadline != null;

  static ReminderAnchor anchorFor({
    required DateTime? scheduledTime,
    required DateTime? deadline,
  }) => deadline != null && scheduledTime == null
      ? ReminderAnchor.deadline
      : ReminderAnchor.start;

  ReminderPreferences forAnchors({
    required DateTime? scheduledTime,
    required DateTime? deadline,
  }) => copyWith(
    startOffsets: scheduledTime == null ? const <Duration>[] : startOffsets,
    deadlineOffsets: deadline == null ? const <Duration>[] : deadlineOffsets,
  ).normalized();

  List<Duration> get combinedOffsets => List<Duration>.unmodifiable(
    _sortedUniqueOffsets([...startOffsets, ...deadlineOffsets]),
  );

  int get maxRecurringInstances =>
      isEnabled ? maxScheduledNotifications + 1 : 0;

  Duration get maxOffset {
    var result = Duration.zero;
    for (final Duration offset in <Duration>[
      ...startOffsets,
      ...deadlineOffsets,
    ]) {
      if (offset > result) {
        result = offset;
      }
    }
    return result;
  }

  Duration lookback({
    required DateTime? scheduledTime,
    required DateTime? deadline,
  }) {
    var result = maxOffset;
    if (scheduledTime != null &&
        deadline != null &&
        deadlineOffsets.isNotEmpty) {
      final span = deadline.difference(scheduledTime);
      if (span > result) {
        result = span;
      }
    }
    return result;
  }

  static ({ReminderPreferences reminders, List<CalendarAlarm> advancedAlarms})
  splitAlarms(List<CalendarAlarm> alarms, {ReminderPreferences? fallback}) {
    if (alarms.isEmpty) {
      return (
        reminders: fallback?.normalized() ?? ReminderPreferences.defaults(),
        advancedAlarms: emptyAlarms,
      );
    }
    final startOffsets = <Duration>[];
    final deadlineOffsets = <Duration>[];
    final advanced = <CalendarAlarm>[];
    for (final CalendarAlarm alarm in alarms) {
      final anchor = alarm.reminderAnchor;
      final offset = alarm.reminderOffset;
      if (anchor == null || offset == null) {
        advanced.add(alarm);
      } else if (anchor.isDeadline) {
        deadlineOffsets.add(offset);
      } else {
        startOffsets.add(offset);
      }
    }
    final reminders = ReminderPreferences(
      enabled: startOffsets.isNotEmpty || deadlineOffsets.isNotEmpty,
      startOffsets: startOffsets,
      deadlineOffsets: deadlineOffsets,
    ).normalized();
    return (
      reminders: reminders.isEnabled
          ? reminders
          : fallback?.normalized() ?? reminders,
      advancedAlarms: advanced.isEmpty
          ? emptyAlarms
          : List<CalendarAlarm>.unmodifiable(advanced),
    );
  }

  List<CalendarAlarm> toAlarms() {
    final resolved = normalized();
    if (!resolved.isEnabled) {
      return emptyAlarms;
    }
    return List<CalendarAlarm>.unmodifiable(<CalendarAlarm>[
      for (final Duration offset in resolved.startOffsets)
        _relativeAlarm(offset, CalendarAlarmRelativeTo.start),
      for (final Duration offset in resolved.deadlineOffsets)
        _relativeAlarm(offset, CalendarAlarmRelativeTo.end),
    ]);
  }

  List<CalendarAlarm> mergeWithAdvancedAlarms(
    List<CalendarAlarm> advancedAlarms,
  ) {
    final merged = <CalendarAlarm>[...advancedAlarms];
    for (final CalendarAlarm alarm in toAlarms()) {
      if (!merged.contains(alarm)) {
        merged.add(alarm);
      }
    }
    return List<CalendarAlarm>.unmodifiable(merged);
  }

  ({ReminderPreferences reminders, List<CalendarAlarm> advancedAlarms})
  normalizedWithAlarms(List<CalendarAlarm> alarms) =>
      splitAlarms(mergeWithAdvancedAlarms(alarms), fallback: normalized());

  static List<CalendarAlarm> resolveAlarmsForExport({
    required List<CalendarAlarm> alarms,
    required ReminderPreferences? reminders,
    required DateTime? scheduledTime,
    required DateTime? endTime,
  }) {
    final value = splitAlarms(alarms, fallback: reminders);
    return value.reminders
        .forAnchors(scheduledTime: scheduledTime, deadline: endTime)
        .mergeWithAdvancedAlarms(value.advancedAlarms);
  }

  factory ReminderPreferences.fromJson(Map<String, dynamic> json) =>
      _$ReminderPreferencesFromJson(json);

  List<Duration> _normalizeOffsets(List<Duration> offsets) =>
      _sortedUniqueOffsets(offsets.where((offset) => !offset.isNegative));

  static List<Duration> _sortedUniqueOffsets(Iterable<Duration> offsets) {
    final seen = <int>{};
    final normalized = <Duration>[];
    for (final Duration offset in offsets) {
      final micros = offset.inMicroseconds;
      if (seen.add(micros)) {
        normalized.add(offset);
      }
    }
    normalized.sort((Duration a, Duration b) => a.compareTo(b));
    return normalized;
  }

  static CalendarAlarm _relativeAlarm(
    Duration offset,
    CalendarAlarmRelativeTo anchor,
  ) => CalendarAlarm(
    action: CalendarAlarmAction.display,
    trigger: CalendarAlarmTrigger(
      type: CalendarAlarmTriggerType.relative,
      offset: offset,
      relativeTo: anchor,
      offsetDirection: CalendarAlarmOffsetDirection.before,
    ),
  );
}

extension CalendarAlarmReminder on CalendarAlarm {
  bool get isReminderCompatible =>
      action == CalendarAlarmAction.display &&
      repeat == null &&
      duration == null &&
      description == null &&
      summary == null &&
      acknowledged == null &&
      attachments.isEmpty &&
      recipients.isEmpty &&
      trigger.type == CalendarAlarmTriggerType.relative &&
      trigger.offset != null &&
      trigger.offsetDirection == CalendarAlarmOffsetDirection.before;

  ReminderAnchor? get reminderAnchor {
    if (!isReminderCompatible) {
      return null;
    }
    return (trigger.relativeTo ?? CalendarAlarmRelativeTo.start) ==
            CalendarAlarmRelativeTo.end
        ? ReminderAnchor.deadline
        : ReminderAnchor.start;
  }

  Duration? get reminderOffset => isReminderCompatible ? trigger.offset : null;
}
