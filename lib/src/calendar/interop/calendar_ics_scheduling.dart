// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'calendar_ics_codec.dart';

extension CalendarIcsSchedulingCodec on CalendarIcsCodec {
  CalendarSchedulingMessage decodeScheduling(String data) {
    final CalendarRawComponent root = _IcsParser().parse(data);
    final CalendarRawComponent? calendar = _findComponent(
      root,
      _icsComponentVcalendar,
    );
    if (calendar == null) {
      throw const FormatException('Missing VCALENDAR component');
    }
    final CalendarMethod? method = CalendarMethod.fromIcsValue(
      _firstPropertyValue(
        calendar.properties,
        _icsPropertyMethod,
      )?.toUpperCase(),
    );
    if (method == null ||
        (!method.isRequest && !method.isReply && !method.isCancel)) {
      throw const FormatException('Unsupported scheduling METHOD');
    }
    final List<CalendarRawComponent> events = calendar.components
        .where((component) => component.name == _icsComponentVevent)
        .toList(growable: false);
    if (events.isEmpty) {
      throw const FormatException('Scheduling message has no VEVENT');
    }
    final List<String?> eventUids = events
        .map(
          (component) => _firstPropertyValue(
            component.properties,
            _icsPropertyUid,
          )?.trim(),
        )
        .toList(growable: false);
    if (eventUids.any((uid) => uid == null || uid.isEmpty) ||
        eventUids.whereType<String>().toSet().length != 1) {
      throw const FormatException(
        'Scheduling VEVENT components must share one UID',
      );
    }
    final CalendarRawComponent primary = _findBaseComponent(events);
    final CalendarIcsMeta meta = _parseMeta(primary);
    final CalendarOrganizer? organizer = meta.organizer;
    final String? organizerAddress = normalizedAddressKey(organizer?.address);
    if (organizer == null ||
        organizerAddress == null ||
        !isValidAddress(organizerAddress) ||
        (organizer.sentBy != null && !isValidAddress(organizer.sentBy))) {
      throw const FormatException('Scheduling message has no ORGANIZER');
    }
    if (meta.dtStamp == null) {
      throw const FormatException('Scheduling message has no DTSTAMP');
    }
    if ((meta.sequence ?? 0) < 0) {
      throw const FormatException('Scheduling SEQUENCE must not be negative');
    }
    if (meta.attendees.isEmpty) {
      throw const FormatException('Scheduling message has no ATTENDEE');
    }
    if (method.isReply && meta.attendees.length != 1) {
      throw const FormatException('A REPLY must contain one ATTENDEE');
    }
    if (method.isRequest &&
        _firstProperty(primary.properties, _icsPropertyDtStart) == null) {
      throw const FormatException('A REQUEST must contain DTSTART');
    }
    final List<String?> attendeeAddressList = meta.attendees
        .map((attendee) => normalizedAddressKey(attendee.address))
        .toList(growable: false);
    if (attendeeAddressList.any(
          (address) => address == null || !isValidAddress(address),
        ) ||
        meta.attendees.any(
          (attendee) =>
              (attendee.sentBy != null && !isValidAddress(attendee.sentBy)) ||
              (attendee.status != null && !attendee.status!.isEventStatus),
        ) ||
        attendeeAddressList.whereType<String>().toSet().length !=
            attendeeAddressList.length) {
      throw const FormatException('Scheduling message has invalid ATTENDEE');
    }
    final Set<String> attendeeAddresses = attendeeAddressList
        .whereType<String>()
        .toSet();
    for (final CalendarRawComponent event in events) {
      final CalendarIcsMeta eventMeta = _parseMeta(event);
      final CalendarOrganizer? eventOrganizer = eventMeta.organizer;
      if (eventOrganizer == null ||
          !sameBareAddress(eventOrganizer.address, organizer.address) ||
          (eventOrganizer.sentBy != null &&
              !isValidAddress(eventOrganizer.sentBy))) {
        throw const FormatException(
          'Scheduling VEVENT components must share one ORGANIZER',
        );
      }
      if (eventMeta.dtStamp == null ||
          (eventMeta.sequence ?? 0) != (meta.sequence ?? 0) ||
          !eventMeta.dtStamp!.isAtSameMomentAs(meta.dtStamp!)) {
        throw const FormatException(
          'Scheduling VEVENT components must share one revision',
        );
      }
      if (eventMeta.status != null && !eventMeta.status!.isEventStatus) {
        throw const FormatException(
          'Scheduling VEVENT component has an invalid STATUS',
        );
      }
      if (eventMeta.attendees.isEmpty ||
          (method.isReply && eventMeta.attendees.length != 1)) {
        throw const FormatException(
          'Scheduling VEVENT components have invalid attendees',
        );
      }
      final List<String?> eventAttendeeAddressList = eventMeta.attendees
          .map((attendee) => normalizedAddressKey(attendee.address))
          .toList(growable: false);
      final Set<String> eventAttendeeAddresses = eventAttendeeAddressList
          .whereType<String>()
          .toSet();
      if (eventAttendeeAddressList.any(
            (address) => address == null || !isValidAddress(address),
          ) ||
          eventMeta.attendees.any(
            (attendee) =>
                (attendee.sentBy != null && !isValidAddress(attendee.sentBy)) ||
                (attendee.status != null && !attendee.status!.isEventStatus),
          ) ||
          eventAttendeeAddresses.length != eventAttendeeAddressList.length ||
          eventAttendeeAddresses.length != attendeeAddresses.length ||
          !eventAttendeeAddresses.containsAll(attendeeAddresses)) {
        throw const FormatException(
          'Scheduling VEVENT components must share attendees',
        );
      }
    }
    final CalendarRawProperty? recurrenceProperty = _firstProperty(
      primary.properties,
      _icsPropertyRecurrenceId,
    );
    final CalendarDateTime? recurrenceId = recurrenceProperty == null
        ? null
        : _parseDateTime(recurrenceProperty);
    final String? rangeValue = recurrenceProperty?.parameters.firstValue(
      _icsParamRange,
    );
    return CalendarSchedulingMessage(
      method: method,
      uid: eventUids.first!,
      sequence: meta.sequence ?? 0,
      dtStamp: meta.dtStamp!,
      organizer: organizer,
      attendees: List<CalendarAttendee>.unmodifiable(meta.attendees),
      model: method.isRequest ? decode(data) : null,
      recurrenceId: recurrenceId,
      recurrenceRange: rangeValue == null
          ? null
          : RecurrenceRange.fromIcsValue(rangeValue),
      rawIcs: data,
    );
  }

  String encodeScheduling({
    required CalendarMethod method,
    required String uid,
    required int sequence,
    required DateTime dtStamp,
    required CalendarOrganizer organizer,
    required List<CalendarAttendee> attendees,
    CalendarModel? model,
    CalendarDateTime? recurrenceId,
    RecurrenceRange? recurrenceRange,
  }) {
    if (!method.isRequest && !method.isReply && !method.isCancel) {
      throw ArgumentError.value(method, 'method', 'Unsupported iTIP method');
    }
    if (uid.trim().isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'UID must not be empty');
    }
    if (sequence < 0) {
      throw ArgumentError.value(
        sequence,
        'sequence',
        'SEQUENCE must not be negative',
      );
    }
    final String? organizerAddress = normalizedAddressKey(organizer.address);
    if (organizerAddress == null || !isValidAddress(organizerAddress)) {
      throw ArgumentError.value(
        organizer.address,
        'organizer',
        'Organizer address must not be empty',
      );
    }
    if (organizer.sentBy != null && !isValidAddress(organizer.sentBy)) {
      throw ArgumentError.value(
        organizer.sentBy,
        'organizer',
        'Organizer SENT-BY must be a valid address',
      );
    }
    if (attendees.isEmpty || (method.isReply && attendees.length != 1)) {
      throw ArgumentError.value(
        attendees,
        'attendees',
        method.isReply
            ? 'A REPLY requires exactly one attendee'
            : 'At least one attendee is required',
      );
    }
    final List<String?> attendeeAddresses = attendees
        .map((attendee) => normalizedAddressKey(attendee.address))
        .toList(growable: false);
    if (attendeeAddresses.any(
          (address) => address == null || !isValidAddress(address),
        ) ||
        attendees.any(
          (attendee) =>
              (attendee.sentBy != null && !isValidAddress(attendee.sentBy)) ||
              (attendee.status != null && !attendee.status!.isEventStatus),
        ) ||
        attendeeAddresses.whereType<String>().toSet().length !=
            attendeeAddresses.length) {
      throw ArgumentError.value(
        attendees,
        'attendees',
        'Attendees must be unique valid addresses',
      );
    }
    CalendarTask? task;
    for (final CalendarTask entry
        in model?.tasks.values ?? const <CalendarTask>[]) {
      task = entry;
      break;
    }
    DayEvent? dayEvent;
    for (final DayEvent entry
        in model?.dayEvents.values ?? const <DayEvent>[]) {
      dayEvent = entry;
      break;
    }
    if ((model?.tasks.length ?? 0) > 1 || (model?.dayEvents.length ?? 0) > 1) {
      throw ArgumentError.value(
        model,
        'model',
        'A scheduling envelope can contain one event series',
      );
    }
    if (method.isRequest && task == null && dayEvent == null) {
      throw ArgumentError.value(
        model,
        'model',
        'A REQUEST requires one VEVENT',
      );
    }
    if (task != null && dayEvent != null) {
      throw ArgumentError.value(
        model,
        'model',
        'A scheduling envelope can contain one event series',
      );
    }
    if (method.isRequest && task?.scheduledTime == null && dayEvent == null) {
      throw ArgumentError.value(
        model,
        'model',
        'A meeting request requires a scheduled start',
      );
    }
    final _IcsWriter writer = _IcsWriter(StringBuffer())
      ..beginComponent(_icsComponentVcalendar)
      ..writeProperty(_icsPropertyProdId, _icsDefaultProdId, escapeText: false)
      ..writeProperty(
        _icsPropertyVersion,
        _icsDefaultVersion,
        escapeText: false,
      )
      ..writeProperty(
        _icsPropertyCalScale,
        _icsValueGregorian,
        escapeText: false,
      )
      ..writeProperty(_icsPropertyMethod, method.icsValue, escapeText: false);
    for (final CalendarTimeZoneDefinition zone
        in model?.collection?.timeZones ??
            const <CalendarTimeZoneDefinition>[]) {
      writer.writeRawComponent(zone.component);
    }
    _writeSchedulingEvent(
      writer,
      method: method,
      uid: uid.trim(),
      sequence: sequence,
      dtStamp: dtStamp,
      organizer: organizer,
      attendees: attendees,
      task: task,
      dayEvent: dayEvent,
      recurrenceId: recurrenceId,
      recurrenceRange: recurrenceRange,
    );
    writer.endComponent(_icsComponentVcalendar);
    return writer.toString();
  }
}

void _writeSchedulingEvent(
  _IcsWriter writer, {
  required CalendarMethod method,
  required String uid,
  required int sequence,
  required DateTime dtStamp,
  required CalendarOrganizer organizer,
  required List<CalendarAttendee> attendees,
  required CalendarTask? task,
  required DayEvent? dayEvent,
  required CalendarDateTime? recurrenceId,
  required RecurrenceRange? recurrenceRange,
}) {
  final CalendarTask? effectiveTask = task == null || recurrenceId == null
      ? task
      : _schedulingTaskForOccurrence(task, recurrenceId);
  writer.beginComponent(_icsComponentVevent);
  writer.writeProperty(_icsPropertyUid, uid, escapeText: false);
  writer.writeProperty(
    _icsPropertyDtStamp,
    _formatDateTime(dtStamp.toUtc(), isUtc: true),
    escapeText: false,
  );
  writer.writeProperty(
    _icsPropertySequence,
    sequence.toString(),
    escapeText: false,
  );
  if (recurrenceId != null) {
    _writeDateTimeProperty(
      writer,
      _icsPropertyRecurrenceId,
      recurrenceId.value,
      rawProperty: null,
      isAllDay: recurrenceId.isAllDay,
      tzidOverride: recurrenceId.tzid,
      isFloatingOverride: recurrenceId.isFloating,
      rangeOverride: recurrenceRange,
    );
  }
  if (method.isCancel) {
    writer.writeProperty(
      _icsPropertyStatus,
      CalendarIcsStatus.cancelled.icsValue,
      escapeText: false,
    );
  }
  if (effectiveTask != null) {
    _writeSchedulingTaskFields(
      writer,
      effectiveTask,
      includeRecurrence: method.isRequest && recurrenceId == null,
    );
  } else if (dayEvent != null) {
    _writeSchedulingDayEventFields(writer, dayEvent);
  }
  _writeParticipants(
    writer,
    CalendarIcsMeta(organizer: organizer, attendees: attendees),
  );
  writer.endComponent(_icsComponentVevent);
  if (method.isRequest && task != null && recurrenceId == null) {
    _writeSchedulingOverrides(
      writer,
      task: task,
      uid: uid,
      sequence: sequence,
      dtStamp: dtStamp,
      organizer: organizer,
      attendees: attendees,
    );
  }
}

CalendarTask _schedulingTaskForOccurrence(
  CalendarTask task,
  CalendarDateTime recurrenceId,
) {
  TaskOccurrenceOverride? occurrenceOverride;
  for (final MapEntry<String, TaskOccurrenceOverride> entry
      in task.occurrenceOverrides.entries) {
    final CalendarDateTime? candidate =
        entry.value.recurrenceId ??
        _recurrenceIdFromOverrideKey(entry.key, task);
    if (candidate == recurrenceId) {
      occurrenceOverride = entry.value;
      break;
    }
  }
  if (occurrenceOverride == null) {
    return task.copyWith(
      recurrence: null,
      occurrenceOverrides: const <String, TaskOccurrenceOverride>{},
    );
  }
  final CalendarIcsMeta? meta = occurrenceOverride.isCancelled == true
      ? (task.icsMeta ?? const CalendarIcsMeta()).copyWith(
          status: CalendarIcsStatus.cancelled,
        )
      : task.icsMeta;
  return task.copyWith(
    title: occurrenceOverride.title ?? task.title,
    description: occurrenceOverride.description ?? task.description,
    scheduledTime: occurrenceOverride.scheduledTime ?? task.scheduledTime,
    duration: occurrenceOverride.duration ?? task.duration,
    endDate: occurrenceOverride.endDate ?? task.endDate,
    location: occurrenceOverride.location ?? task.location,
    recurrence: null,
    occurrenceOverrides: const <String, TaskOccurrenceOverride>{},
    icsMeta: meta,
  );
}

void _writeSchedulingTaskFields(
  _IcsWriter writer,
  CalendarTask task, {
  required bool includeRecurrence,
}) {
  writer.writeProperty(_icsPropertySummary, task.title);
  if (task.description?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyDescription, task.description!);
  }
  if (task.location?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyLocation, task.location!);
  }
  final CalendarIcsMeta? meta = task.icsMeta;
  if (meta?.url?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyUrl, meta!.url!, escapeText: false);
  }
  if (meta?.privacyClass != null) {
    writer.writeProperty(
      _icsPropertyClass,
      meta!.privacyClass!.icsValue,
      escapeText: false,
    );
  }
  if (meta?.transparency != null) {
    writer.writeProperty(
      _icsPropertyTransp,
      meta!.transparency!.icsValue,
      escapeText: false,
    );
  }
  if (meta?.status?.isEventStatus == true) {
    writer.writeProperty(
      _icsPropertyStatus,
      meta!.status!.icsValue,
      escapeText: false,
    );
  }
  final DateTime? start = task.scheduledTime;
  if (start != null) {
    _writeDateTimeProperty(
      writer,
      _icsPropertyDtStart,
      start,
      rawProperty: _rawProperty(meta, _icsPropertyDtStart),
      isAllDay: false,
    );
    if (task.endDate != null) {
      _writeDateTimeProperty(
        writer,
        _icsPropertyDtEnd,
        task.endDate!,
        rawProperty: _rawProperty(meta, _icsPropertyDtEnd),
        isAllDay: false,
      );
    } else if (task.duration != null) {
      writer.writeProperty(
        _icsPropertyDuration,
        _formatDuration(task.duration!),
        escapeText: false,
      );
    }
  }
  if (!includeRecurrence) {
    return;
  }
  final RecurrenceRule recurrence = task.effectiveRecurrence;
  if (!recurrence.isNone) {
    writer.writeProperty(
      _icsPropertyRrule,
      _formatRrule(recurrence),
      escapeText: false,
    );
  }
  _writeDateList(writer, _icsPropertyRdate, recurrence.rDates);
  _writeDateList(
    writer,
    _icsPropertyExdate,
    _mergeExDates(recurrence.exDates, task.occurrenceOverrides, task),
  );
}

void _writeSchedulingDayEventFields(_IcsWriter writer, DayEvent event) {
  writer.writeProperty(_icsPropertySummary, event.title);
  if (event.description?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyDescription, event.description!);
  }
  final CalendarIcsMeta? meta = event.icsMeta;
  if (meta?.url?.isNotEmpty == true) {
    writer.writeProperty(_icsPropertyUrl, meta!.url!, escapeText: false);
  }
  _writeDateTimeProperty(
    writer,
    _icsPropertyDtStart,
    event.normalizedStart,
    rawProperty: _rawProperty(meta, _icsPropertyDtStart),
    isAllDay: true,
  );
  _writeDateTimeProperty(
    writer,
    _icsPropertyDtEnd,
    event.normalizedEnd.add(const Duration(days: 1)),
    rawProperty: _rawProperty(meta, _icsPropertyDtEnd),
    isAllDay: true,
  );
}

void _writeSchedulingOverrides(
  _IcsWriter writer, {
  required CalendarTask task,
  required String uid,
  required int sequence,
  required DateTime dtStamp,
  required CalendarOrganizer organizer,
  required List<CalendarAttendee> attendees,
}) {
  for (final MapEntry<String, TaskOccurrenceOverride> entry
      in task.occurrenceOverrides.entries) {
    final TaskOccurrenceOverride occurrenceOverride = entry.value;
    final CalendarDateTime? recurrenceId =
        occurrenceOverride.recurrenceId ??
        _recurrenceIdFromOverrideKey(entry.key, task);
    if (recurrenceId == null) {
      continue;
    }
    writer.beginComponent(_icsComponentVevent);
    writer.writeProperty(_icsPropertyUid, uid, escapeText: false);
    writer.writeProperty(
      _icsPropertyDtStamp,
      _formatDateTime(dtStamp.toUtc(), isUtc: true),
      escapeText: false,
    );
    writer.writeProperty(
      _icsPropertySequence,
      sequence.toString(),
      escapeText: false,
    );
    _writeDateTimeProperty(
      writer,
      _icsPropertyRecurrenceId,
      recurrenceId.value,
      rawProperty: null,
      isAllDay: recurrenceId.isAllDay,
      tzidOverride: recurrenceId.tzid,
      isFloatingOverride: recurrenceId.isFloating,
      rangeOverride: occurrenceOverride.range,
    );
    if (occurrenceOverride.isCancelled == true) {
      writer.writeProperty(
        _icsPropertyStatus,
        CalendarIcsStatus.cancelled.icsValue,
        escapeText: false,
      );
    }
    if (occurrenceOverride.title != null) {
      writer.writeProperty(_icsPropertySummary, occurrenceOverride.title!);
    }
    if (occurrenceOverride.description != null) {
      writer.writeProperty(
        _icsPropertyDescription,
        occurrenceOverride.description!,
      );
    }
    if (occurrenceOverride.location != null) {
      writer.writeProperty(_icsPropertyLocation, occurrenceOverride.location!);
    }
    if (occurrenceOverride.scheduledTime != null) {
      _writeDateTimeProperty(
        writer,
        _icsPropertyDtStart,
        occurrenceOverride.scheduledTime!,
        rawProperty: null,
        isAllDay: false,
      );
    }
    if (occurrenceOverride.endDate != null) {
      _writeDateTimeProperty(
        writer,
        _icsPropertyDtEnd,
        occurrenceOverride.endDate!,
        rawProperty: null,
        isAllDay: false,
      );
    } else if (occurrenceOverride.duration != null) {
      writer.writeProperty(
        _icsPropertyDuration,
        _formatDuration(occurrenceOverride.duration!),
        escapeText: false,
      );
    }
    _writeParticipants(
      writer,
      CalendarIcsMeta(organizer: organizer, attendees: attendees),
    );
    writer.endComponent(_icsComponentVevent);
  }
}
