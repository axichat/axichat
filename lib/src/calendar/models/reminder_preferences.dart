// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/common/foreground_notification_snapshot.dart';

import 'dart:math';

import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_attachment.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:crypto/crypto.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';

part 'reminder_preferences.freezed.dart';
part 'reminder_preferences.g.dart';

enum ReminderAlertIssue {
  permission,
  capacity,
  appOnly,
  appOnlyCapacity,
  unavailable,
}

enum ReminderRepeat { daily, weekly }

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
    final int totalMinutes = max((duration.inSeconds / 60).ceil(), 1);
    final int days = totalMinutes ~/ Duration.minutesPerDay;
    final int hours =
        (totalMinutes % Duration.minutesPerDay) ~/ Duration.minutesPerHour;
    final int minutes = totalMinutes % Duration.minutesPerHour;
    final List<String> parts = <String>[];

    if (days > 0) {
      parts.add(
        _localizedDurationUnit(l10n.calendarReminderDurationDays, days),
      );
    }
    if (hours > 0) {
      parts.add(
        _localizedDurationUnit(l10n.calendarReminderDurationHours, hours),
      );
    }
    if (minutes > 0 || parts.isEmpty) {
      parts.add(
        _localizedDurationUnit(l10n.calendarReminderDurationMinutes, minutes),
      );
    }
    return parts.join(' ');
  }

  String _localizedDurationUnit(String Function(num count) label, int count) =>
      label(count).replaceAll('#', count.toString());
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
    this.repeat,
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
  final ({ReminderRepeat frequency, String zone})? repeat;

  String payloadFor(String sourceId) =>
      'axichat-calendar-reminder-v2:${Uri.encodeComponent(sourceId)}:'
      '${kind.storageKey}:${Uri.encodeComponent(ownerId)}:'
      '${anchor.name}:${offset.inMicroseconds}';

  String get legacyPayload =>
      'axichat-calendar-reminder-v1:${kind.storageKey}:$ownerId';

  int get legacyNotificationId => _notificationId(null);

  int notificationIdFor(String sourceId) {
    final rule = repeat;
    if (rule == null) return _notificationId(sourceId);
    return _digestId(
      jsonEncode([
        'calendar-repeat-v1',
        sourceId,
        kind.storageKey,
        ownerId,
        anchor.name,
        offset.inMicroseconds,
        rule.frequency.name,
        rule.zone,
        if (rule.frequency == ReminderRepeat.weekly) time.weekday,
        time.hour,
        time.minute,
        time.second,
      ]),
    );
  }

  int _notificationId(String? sourceId) {
    final String input = <String>[
      if (sourceId == null) 'calendar-reminder-v1' else 'calendar-reminder-v2',
      ?sourceId,
      kind.storageKey,
      ownerId,
      anchor.name,
      anchorTime.toUtc().microsecondsSinceEpoch.toString(),
      offset.inMicroseconds.toString(),
      time.toUtc().microsecondsSinceEpoch.toString(),
    ].join('|');
    return _digestId(input);
  }

  static int _digestId(String input) {
    final Digest digest = sha256.convert(utf8.encode(input));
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

  static bool payloadHasSourcePrefix(String? payload, String prefix) =>
      payload?.startsWith(
        'axichat-calendar-reminder-v2:${Uri.encodeComponent(prefix)}',
      ) ??
      false;

  static bool payloadBelongsToSource(
    String? payload,
    String sourceId, {
    ReminderKind? kind,
  }) {
    final prefix =
        'axichat-calendar-reminder-v2:${Uri.encodeComponent(sourceId)}:';
    return payload?.startsWith(
          kind == null ? prefix : '$prefix${kind.storageKey}:',
        ) ==
        true;
  }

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
    if (!reminderActive) {
      return const <ScheduledReminder>[];
    }
    final ReminderPreferences preferences = activeReminderPreferences;
    if (!preferences.isEnabled) {
      return const <ScheduledReminder>[];
    }

    final List<ScheduledReminder> scheduled = <ScheduledReminder>[];
    final DateTime? deadline = reminderDeadline?.toLocal();
    if (deadline != null) {
      for (final Duration offset in preferences.deadlineOffsets) {
        final DateTime time = deadline.subtract(offset);
        if (time.isAfter(now)) {
          scheduled.add(
            ScheduledReminder(
              kind: reminderKind,
              ownerId: reminderId,
              ownerTitle: reminderTitle,
              time: time,
              anchor: ReminderAnchor.deadline,
              anchorTime: deadline,
              offset: offset,
              message: reminderKind.messageFor(ReminderAnchor.deadline, offset),
              body: reminderBody,
            ),
          );
        }
      }
    }

    final DateTime? start = reminderStart?.toLocal();
    if (start != null) {
      for (final Duration offset in preferences.startOffsets) {
        final DateTime time = start.subtract(offset);
        if (time.isAfter(now)) {
          scheduled.add(
            ScheduledReminder(
              kind: reminderKind,
              ownerId: reminderId,
              ownerTitle: reminderTitle,
              time: time,
              anchor: ReminderAnchor.start,
              anchorTime: start,
              offset: offset,
              message: reminderKind.messageFor(ReminderAnchor.start, offset),
              body: reminderBody,
            ),
          );
        }
      }
    }
    scheduled.sort(
      (ScheduledReminder first, ScheduledReminder second) =>
          first.time.compareTo(second.time),
    );
    return List<ScheduledReminder>.unmodifiable(scheduled);
  }

  bool hasScheduledReminderAfter(DateTime now) =>
      scheduledRemindersAfter(now).isNotEmpty;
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

  factory ReminderPreferences.defaults() => const ReminderPreferences(
    enabled: false,
    startOffsets: <Duration>[],
    deadlineOffsets: <Duration>[],
  );

  ReminderPreferences alignedTo(ReminderAnchor anchor) {
    final List<Duration> activeOffsets = anchor.isDeadline
        ? deadlineOffsets
        : startOffsets;
    final List<Duration> normalizedActive = _normalizeOffsets(activeOffsets);

    return copyWith(
      enabled: enabled && normalizedActive.isNotEmpty,
      startOffsets: anchor.isDeadline ? const <Duration>[] : normalizedActive,
      deadlineOffsets: anchor.isDeadline
          ? normalizedActive
          : const <Duration>[],
    );
  }

  ReminderPreferences normalized({bool? forceEnabled}) {
    final List<Duration> normalizedStart = _normalizeOffsets(startOffsets);
    final List<Duration> normalizedDeadline = _normalizeOffsets(
      deadlineOffsets,
    );
    final bool hasOffsets =
        normalizedStart.isNotEmpty || normalizedDeadline.isNotEmpty;
    final bool resolvedEnabled = (forceEnabled ?? enabled) && hasOffsets;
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

  List<Duration> get combinedOffsets {
    final Set<int> seen = <int>{};
    final List<Duration> offsets = <Duration>[];
    for (final Duration offset in <Duration>[
      ...startOffsets,
      ...deadlineOffsets,
    ]) {
      if (seen.add(offset.inMicroseconds)) {
        offsets.add(offset);
      }
    }
    offsets.sort((Duration first, Duration second) => first.compareTo(second));
    return List<Duration>.unmodifiable(offsets);
  }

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
      final Duration span = deadline.difference(scheduledTime);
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
    final List<Duration> startOffsets = <Duration>[];
    final List<Duration> deadlineOffsets = <Duration>[];
    final List<CalendarAlarm> advanced = <CalendarAlarm>[];
    for (final CalendarAlarm alarm in alarms) {
      final ReminderAnchor? anchor = alarm.reminderAnchor;
      final Duration? offset = alarm.reminderOffset;
      if (anchor == null || offset == null) {
        advanced.add(alarm);
      } else if (anchor.isDeadline) {
        deadlineOffsets.add(offset);
      } else {
        startOffsets.add(offset);
      }
    }
    final ReminderPreferences reminders = ReminderPreferences(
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
    final ReminderPreferences resolved = normalized();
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
    final List<CalendarAlarm> merged = <CalendarAlarm>[...advancedAlarms];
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

  List<Duration> _normalizeOffsets(List<Duration> offsets) {
    final Set<int> seen = <int>{};
    final List<Duration> normalized = <Duration>[];
    for (final Duration offset in offsets) {
      if (offset.isNegative) {
        continue;
      }
      final int micros = offset.inMicroseconds;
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
      absolute: null,
      offset: offset,
      relativeTo: anchor,
      offsetDirection: CalendarAlarmOffsetDirection.before,
    ),
    repeat: null,
    duration: null,
    description: null,
    summary: null,
    attachments: const <CalendarAttachment>[],
    acknowledged: null,
    recipients: const <CalendarAlarmRecipient>[],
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
