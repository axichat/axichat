// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:hive_ce/hive.dart';

import 'package:axichat/src/calendar/models/calendar_acl.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_attachment.dart';
import 'package:axichat/src/calendar/models/calendar_availability.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_item.dart';
import 'package:axichat/src/calendar/models/calendar_journal.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';

final Set<HiveInterface> _registeredAdapterTargets = <HiveInterface>{};

void registerCalendarHiveAdapters([HiveInterface? hive]) {
  final target = hive ?? Hive;
  if (_registeredAdapterTargets.contains(target)) {
    return;
  }

  void register<T>(TypeAdapter<T> adapter) {
    if (!target.isAdapterRegistered(adapter.typeId)) {
      target.registerAdapter<T>(adapter);
    }
  }

  register<CalendarDateTime>(CalendarDateTimeAdapter());
  register<CalendarWeekday>(CalendarWeekdayAdapter());
  register<RecurrenceWeekday>(RecurrenceWeekdayAdapter());
  register<RecurrenceRange>(RecurrenceRangeAdapter());
  register<CalendarPropertyParameter>(CalendarPropertyParameterAdapter());
  register<CalendarRawProperty>(CalendarRawPropertyAdapter());
  register<CalendarRawComponent>(CalendarRawComponentAdapter());
  register<CalendarTimeZoneDefinition>(CalendarTimeZoneDefinitionAdapter());
  register<CalendarAttachment>(CalendarAttachmentAdapter());
  register<CalendarGeo>(CalendarGeoAdapter());
  register<CalendarIcsStatus>(CalendarIcsStatusAdapter());
  register<CalendarPrivacyClass>(CalendarPrivacyClassAdapter());
  register<CalendarTransparency>(CalendarTransparencyAdapter());
  register<CalendarIcsComponentType>(CalendarIcsComponentTypeAdapter());
  register<CalendarAlarmAction>(CalendarAlarmActionAdapter());
  register<CalendarAlarmTriggerType>(CalendarAlarmTriggerTypeAdapter());
  register<CalendarAlarmRelativeTo>(CalendarAlarmRelativeToAdapter());
  register<CalendarAlarmOffsetDirection>(CalendarAlarmOffsetDirectionAdapter());
  register<CalendarAlarmTrigger>(CalendarAlarmTriggerAdapter());
  register<CalendarAlarmRecipient>(CalendarAlarmRecipientAdapter());
  register<CalendarAlarm>(CalendarAlarmAdapter());
  register<CalendarParticipantRole>(CalendarParticipantRoleAdapter());
  register<CalendarParticipantStatus>(CalendarParticipantStatusAdapter());
  register<CalendarParticipantType>(CalendarParticipantTypeAdapter());
  register<CalendarOrganizer>(CalendarOrganizerAdapter());
  register<CalendarAttendee>(CalendarAttendeeAdapter());
  register<CalendarCriticalPathLink>(CalendarCriticalPathLinkAdapter());
  register<CalendarAxiExtensions>(CalendarAxiExtensionsAdapter());
  register<CalendarIcsMeta>(CalendarIcsMetaAdapter());
  register<CalendarMethod>(CalendarMethodAdapter());
  register<CalendarSharingPolicy>(CalendarSharingPolicyAdapter());
  register<CalendarCollection>(CalendarCollectionAdapter());
  register<CalendarFreeBusyType>(CalendarFreeBusyTypeAdapter());
  register<CalendarFreeBusyInterval>(CalendarFreeBusyIntervalAdapter());
  register<CalendarAvailabilityWindow>(CalendarAvailabilityWindowAdapter());
  register<CalendarAvailability>(CalendarAvailabilityAdapter());
  register<CalendarAvailabilityOverlay>(CalendarAvailabilityOverlayAdapter());
  register<CalendarChatRole>(CalendarChatRoleAdapter());
  register<CalendarChatAcl>(CalendarChatAclAdapter());
  register<CalendarItemType>(CalendarItemTypeAdapter());
  register<TaskPriority>(TaskPriorityAdapter());
  register<TaskChecklistItem>(TaskChecklistItemAdapter());
  register<TaskOccurrenceOverride>(TaskOccurrenceOverrideAdapter());
  register<ReminderPreferences>(ReminderPreferencesAdapter());
  register<CalendarTask>(CalendarTaskAdapter());
  register<CalendarJournal>(CalendarJournalAdapter());
  register<RecurrenceRule>(RecurrenceRuleAdapter());
  register<RecurrenceFrequency>(RecurrenceFrequencyAdapter());
  register<CalendarCriticalPath>(CalendarCriticalPathAdapter());
  register<DayEvent>(DayEventAdapter());
  register<CalendarModel>(CalendarModelAdapter());

  _registeredAdapterTargets.add(target);
}
