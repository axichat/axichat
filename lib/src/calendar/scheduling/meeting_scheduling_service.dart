// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/calendar/scheduling/meeting_attendance_service.dart';

import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/reminders/reminder_service.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:stream_transform/stream_transform.dart';
import 'package:uuid/uuid.dart';

part 'meeting_scheduling_send.dart';

sealed class MeetingSchedulingException implements Exception {
  const MeetingSchedulingException();

  @override
  String toString() => runtimeType.toString();
}

final class MeetingSchedulingNotFoundException
    extends MeetingSchedulingException {
  const MeetingSchedulingNotFoundException();
}

final class MeetingSchedulingInvalidRecipientsException
    extends MeetingSchedulingException {
  const MeetingSchedulingInvalidRecipientsException();
}

final class MeetingSchedulingInvalidResponseException
    extends MeetingSchedulingException {
  const MeetingSchedulingInvalidResponseException();
}

final class MeetingSchedulingInvalidModelException
    extends MeetingSchedulingException {
  const MeetingSchedulingInvalidModelException();
}

final class MeetingSchedulingPayloadTooLargeException
    extends MeetingSchedulingException {
  const MeetingSchedulingPayloadTooLargeException();
}

final class MeetingSchedulingService {
  MeetingSchedulingService({
    required Future<XmppDatabase> Function() databaseBuilder,
    required EmailService emailService,
    required ReminderService reminderService,
    required MeetingAttendanceService attendanceService,
    Storage? localStorage,
    CalendarIcsCodec codec = const CalendarIcsCodec(),
    DateTime Function()? now,
    Future<Directory> Function(String temporaryDirectoryId)?
    tempDirectoryBuilder,
    Logger? logger,
  }) : _databaseBuilder = databaseBuilder,
       _emailService = emailService,
       _reminderService = reminderService,
       _attendanceService = attendanceService,
       _localStorage = localStorage,
       _codec = codec,
       _now = now ?? DateTime.timestamp,
       _tempDirectoryBuilder =
           tempDirectoryBuilder ??
           ((temporaryDirectoryId) => appOwnedTemporaryDirectory(
             'meeting_requests',
             childDirectoryName: temporaryDirectoryId,
           )),
       _log = logger ?? Logger('MeetingSchedulingService') {
    _meetingDetailsController =
        StreamController<List<MeetingDetails>>.broadcast(
          sync: true,
          onListen: _startOrResumeMeetingDetails,
          onCancel: _pauseMeetingDetails,
        );
  }

  final Future<XmppDatabase> Function() _databaseBuilder;
  final EmailService _emailService;
  final ReminderService _reminderService;
  final MeetingAttendanceService _attendanceService;
  final Storage? _localStorage;
  final CalendarIcsCodec _codec;
  final DateTime Function() _now;
  final Future<Directory> Function(String temporaryDirectoryId)
  _tempDirectoryBuilder;
  final Logger _log;
  late final StreamController<List<MeetingDetails>> _meetingDetailsController;
  StreamSubscription<List<MeetingDetails>>? _meetingDetailsSubscription;

  List<MeetingDetails>? _latestMeetingDetails;
  late final Stream<List<MeetingDetails>> _meetingDetailsSource =
      _databaseBuilder()
          .asStream()
          .asyncExpand(
            (database) => database
                .watchStoredCalendarMessageAttachments()
                .distinct(_sameStoredCalendarAttachments),
          )
          .combineLatest(
            _emailService
                .watchConfiguredDeltaAccountIds()
                .map(_meetingAccounts)
                .distinct(_sameMeetingAccounts),
            (records, accounts) => (records: records, accounts: accounts),
          )
          .asyncMap(
            (snapshot) =>
                _readMeetingMessages(snapshot.records, snapshot.accounts),
          )
          .combineLatest(
            _reminderService.watchReminderRules(),
            (messages, reminders) => (messages, reminders),
          )
          .combineLatest(
            _attendanceService.watchMeetingAttendance(),
            (snapshot, attendance) =>
                _meetingsFromMessages(snapshot.$1, snapshot.$2, attendance),
          );

  void _startOrResumeMeetingDetails() {
    final StreamSubscription<List<MeetingDetails>>? subscription =
        _meetingDetailsSubscription;
    if (subscription != null) {
      subscription.resume();
      return;
    }
    _meetingDetailsSubscription = _meetingDetailsSource.listen(
      (meetings) {
        _latestMeetingDetails = meetings;
        _meetingDetailsController.add(meetings);
      },
      onError: _meetingDetailsController.addError,
      onDone: _meetingDetailsController.close,
    );
  }

  void _pauseMeetingDetails() {
    _meetingDetailsSubscription?.pause();
  }

  Stream<List<MeetingDetails>> get meetingDetailsStream =>
      Stream<List<MeetingDetails>>.multi((listener) {
        final List<MeetingDetails>? latest = _latestMeetingDetails;
        if (latest != null) {
          listener.add(latest);
        }
        final StreamSubscription<List<MeetingDetails>> subscription =
            _meetingDetailsController.stream.listen(
              listener.add,
              onError: listener.addError,
              onDone: listener.close,
            );
        listener
          ..onPause = subscription.pause
          ..onResume = subscription.resume
          ..onCancel = subscription.cancel;
      });

  static const String _localReminderPreferencesStorageKey =
      'meeting_reminder_preferences_v1';

  List<MeetingAccount> _meetingAccounts(List<int> accountIds) {
    final List<MeetingAccount> accounts = <MeetingAccount>[];
    for (final int deltaAccountId in accountIds) {
      final String? address = normalizedAddressKey(
        _emailService.addressForDeltaAccount(deltaAccountId),
      );
      if (deltaAccountId <= 0 || address == null || !isValidAddress(address)) {
        continue;
      }
      accounts.add(
        MeetingAccount(deltaAccountId: deltaAccountId, address: address),
      );
    }
    return List<MeetingAccount>.unmodifiable(accounts);
  }

  Stream<List<MeetingAccount>> watchConfiguredMeetingAccounts() =>
      _emailService.watchConfiguredDeltaAccountIds().map(
        (accountIds) => List<MeetingAccount>.unmodifiable(
          _meetingAccounts(accountIds).where(
            (account) => _emailService.canSendFromAddress(account.address),
          ),
        ),
      );

  bool _sameMeetingAccounts(
    List<MeetingAccount> previous,
    List<MeetingAccount> current,
  ) {
    if (previous.length != current.length) {
      return false;
    }
    for (var index = 0; index < previous.length; index++) {
      if (previous[index].deltaAccountId != current[index].deltaAccountId ||
          previous[index].address != current[index].address) {
        return false;
      }
    }
    return true;
  }

  bool _sameStoredCalendarAttachments(
    List<
      ({Message message, FileMetadataData metadata, int attachmentSortOrder})
    >
    previous,
    List<
      ({Message message, FileMetadataData metadata, int attachmentSortOrder})
    >
    current,
  ) {
    if (previous.length != current.length) {
      return false;
    }
    for (var index = 0; index < previous.length; index++) {
      if (previous[index] != current[index]) {
        return false;
      }
    }
    return true;
  }

  Future<List<MeetingMessage>> _readMeetingMessages(
    List<
      ({Message message, FileMetadataData metadata, int attachmentSortOrder})
    >
    records,
    List<MeetingAccount> accounts,
  ) async {
    final Map<int, String> accountAddresses = <int, String>{
      for (final MeetingAccount account in accounts)
        account.deltaAccountId: account.address,
    };
    final List<MeetingMessage> messages = <MeetingMessage>[];
    for (final record in records) {
      final int? deltaAccountId = record.message.deltaAccountId;
      if (deltaAccountId == null || deltaAccountId <= 0) {
        continue;
      }
      final String? accountAddress = accountAddresses[deltaAccountId];
      if (accountAddress == null) {
        continue;
      }
      if (record.message.providerSpam ||
          record.message.warning == MessageWarning.emailSpamQuarantined) {
        continue;
      }
      final String? body = await _readSchedulingFile(record.metadata.path);
      if (body == null) {
        continue;
      }
      final CalendarSchedulingMimePart? calendarPart =
          _storedCalendarSchedulingPart(record.metadata.mimeType, body);
      if (calendarPart == null) {
        continue;
      }
      final CalendarSchedulingMessage scheduling;
      try {
        scheduling = _codec.decodeScheduling(
          body,
          incomingReplySender:
              sameBareAddress(record.message.senderJid, accountAddress)
              ? null
              : record.message.senderJid,
        );
      } on FormatException {
        continue;
      }
      if (!_isSupportedMeetingMethod(scheduling.method) ||
          calendarPart.mimeMethod != null &&
              calendarPart.mimeMethod != scheduling.method) {
        continue;
      }
      messages.add(
        MeetingMessage(
          source: record.message,
          attachment: record.metadata,
          attachmentSortOrder: record.attachmentSortOrder,
          calendarPart: calendarPart,
          scheduling: scheduling,
          localAccountAddress: accountAddress,
          codec: _codec,
        ),
      );
    }
    return List<MeetingMessage>.unmodifiable(messages);
  }

  CalendarSchedulingMimePart? _storedCalendarSchedulingPart(
    String? mimeType,
    String body,
  ) {
    final String? rawMimeType = mimeType?.trim();
    if (rawMimeType == null || rawMimeType.isEmpty) {
      return null;
    }
    final ContentType contentType;
    try {
      contentType = ContentType.parse(rawMimeType);
    } on FormatException {
      return null;
    } on HttpException {
      return null;
    }
    if (contentType.mimeType.toLowerCase() != 'text/calendar') {
      return null;
    }
    final String? component = contentType.parameters['component']?.trim();
    if (component != null &&
        component.isNotEmpty &&
        component.toUpperCase() != 'VEVENT') {
      return null;
    }
    final String? rawMethod = contentType.parameters['method']?.trim();
    CalendarMethod? method;
    if (contentType.parameters.containsKey('method')) {
      if (rawMethod == null || rawMethod.isEmpty) {
        return null;
      }
      method = CalendarMethod.fromIcsValue(rawMethod.toUpperCase());
      if (method == null || !_isSupportedMeetingMethod(method)) {
        return null;
      }
    }
    return CalendarSchedulingMimePart(
      body: body,
      partIndex: 0,
      mimeMethod: method,
      rawMimeMethod: rawMethod,
      charset: contentType.charset,
    );
  }

  bool _isSupportedMeetingMethod(CalendarMethod method) => switch (method) {
    CalendarMethod.request ||
    CalendarMethod.reply ||
    CalendarMethod.cancel => true,
    _ => false,
  };

  Future<String?> _readSchedulingFile(String? path) async {
    final String? resolvedPath = path?.trim();
    if (resolvedPath == null || resolvedPath.isEmpty) {
      return null;
    }
    final File file = File(resolvedPath);
    final int fileLength;
    try {
      fileLength = await file.length();
    } on FileSystemException {
      return null;
    }
    if (fileLength <= 0 || fileLength > maxMessageTextBytes) {
      return null;
    }
    try {
      return await file.readAsString();
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  DateTime _responseTimestamp(MeetingDetails meeting, {bool forEmail = false}) {
    var stamp = _now().toUtc();
    final privateChoice = meeting.privateAttendance;
    if (privateChoice != null && !stamp.isAfter(privateChoice.updatedAt)) {
      stamp = privateChoice.updatedAt.add(const Duration(microseconds: 1));
    }
    for (final message in meeting.messages) {
      if (message.method.isReply &&
          message.authoredLocally &&
          message.sequence == meeting.sequence &&
          !stamp.isAfter(message.dtStamp)) {
        stamp = message.dtStamp.add(const Duration(microseconds: 1));
      }
    }
    if (forEmail) {
      return DateTime.fromMicrosecondsSinceEpoch(
        ((stamp.microsecondsSinceEpoch + Duration.microsecondsPerSecond - 1) ~/
                Duration.microsecondsPerSecond) *
            Duration.microsecondsPerSecond,
        isUtc: true,
      );
    }
    return stamp;
  }

  Future<void> saveAttendance({
    required MeetingDetails meeting,
    required CalendarParticipantStatus status,
  }) async {
    if ((!status.isAccepted && !status.isTentative && !status.isDeclined) ||
        !meeting.canSendResponse ||
        meeting.responseRequested ||
        meeting.requestSource?.hasBlockingWarning == true) {
      throw const MeetingSchedulingInvalidResponseException();
    }
    await _attendanceService.saveMeetingAttendance(
      MeetingAttendanceChoice(
        accountAddress: meeting.localAccountAddress,
        uid: meeting.key.uid,
        sequence: meeting.sequence,
        status: status,
        updatedAt: _responseTimestamp(meeting),
      ),
    );
  }

  Future<void> setReminderPreferences({
    required MeetingDetails meeting,
    required ReminderPreferences reminders,
  }) => _reminderService.setReminderRule(
    target: ReminderTarget(
      kind: ReminderKind.meeting,
      accountAddress: meeting.localAccountAddress,
      itemId: meeting.key.uid,
    ),
    preferences: reminders,
  );

  Map<String, ReminderPreferences> _readLocalReminderPreferences() {
    final Object? raw = _localStorage?.read(
      _localReminderPreferencesStorageKey,
    );
    if (raw is! Map) {
      return <String, ReminderPreferences>{};
    }
    final Map<String, ReminderPreferences> preferences =
        <String, ReminderPreferences>{};
    for (final MapEntry<Object?, Object?> entry in raw.entries) {
      if (entry.key is! String || entry.value is! Map) {
        continue;
      }
      preferences[entry.key! as String] = ReminderPreferences.fromJson(
        Map<String, dynamic>.from(entry.value! as Map),
      ).normalized();
    }
    return preferences;
  }

  List<MeetingDetails> _meetingsFromMessages(
    List<MeetingMessage> messages,
    Map<ReminderTarget, ReminderRule> reminderRules,
    Map<String, MeetingAttendanceChoice> attendance,
  ) {
    final Map<String, List<MeetingMessage>> histories =
        <String, List<MeetingMessage>>{};
    for (final MeetingMessage message in messages) {
      histories
          .putIfAbsent(message.key.value, () => <MeetingMessage>[])
          .add(message);
    }
    final legacyPreferences = _readLocalReminderPreferences();
    return List<MeetingDetails>.unmodifiable(
      histories.values.map((history) {
        final source = history.first;
        final rule =
            reminderRules[ReminderTarget(
              kind: ReminderKind.meeting,
              accountAddress: source.localAccountAddress,
              itemId: source.key.uid,
            )];
        return MeetingDetails.fromMessages(
          messages: history,
          attendance: attendance,
          localReminderPreferences: rule == null
              ? legacyPreferences[source.key.value]
              : rule.preferences,
        );
      }),
    );
  }

  Future<void> close() async {
    await _meetingDetailsSubscription?.cancel();
    await _meetingDetailsController.close();
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  sendRequest({
    required MeetingDraft draft,
    required List<MeetingGuestIntent> visibleGuests,
    required List<EmailRecipientIntent> sendRecipients,
    required String subject,
    required String body,
    required String removedGuestSubject,
    required String removedGuestBody,
    MeetingDetails? currentMeeting,
    String? existingMeetingKey,
    String? htmlBody,
  }) async {
    final int deltaAccountId = draft.deltaAccountId;
    if (deltaAccountId <= 0) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final CalendarModel model;
    try {
      model = _calendarModelFromDraft(draft);
    } on FormatException {
      throw const MeetingSchedulingInvalidModelException();
    }
    return _prepareAndSendOrganizerRequest(
      deltaAccountId: deltaAccountId,
      model: model,
      visibleGuests: visibleGuests,
      sendRecipients: sendRecipients,
      requestResponses: draft.requestResponses,
      currentMeeting: currentMeeting,
      existingMeetingKey: existingMeetingKey,
      subject: subject,
      body: body,
      removedGuestSubject: removedGuestSubject,
      removedGuestBody: removedGuestBody,
      htmlBody: htmlBody,
    );
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  sendUpdate({
    required MeetingDetails meeting,
    required MeetingDraft draft,
    required List<MeetingGuestIntent> visibleGuests,
    required List<EmailRecipientIntent> sendRecipients,
    required String subject,
    required String body,
    required String removedGuestSubject,
    required String removedGuestBody,
    String? htmlBody,
  }) async {
    if (!meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    if (draft.deltaAccountId != meeting.key.deltaAccountId) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final CalendarModel model;
    try {
      model = _calendarModelFromDraft(draft);
    } on FormatException {
      throw const MeetingSchedulingInvalidModelException();
    }
    return await _sendUpdateModel(
      meeting: meeting,
      model: model,
      visibleGuests: visibleGuests,
      sendRecipients: sendRecipients,
      requestResponses: draft.requestResponses,
      subject: subject,
      body: body,
      removedGuestSubject: removedGuestSubject,
      removedGuestBody: removedGuestBody,
      htmlBody: htmlBody,
    );
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  reschedule({
    required MeetingDetails meeting,
    required DateTime currentStart,
    required DateTime currentEnd,
    required int currentSequence,
    required DateTime newStart,
    required DateTime newEnd,
    required List<EmailRecipientIntent> visibleRecipients,
    required List<EmailRecipientIntent> sendRecipients,
    required String subject,
    required String body,
  }) async {
    if (!currentEnd.isAfter(currentStart) || !newEnd.isAfter(newStart)) {
      throw const MeetingSchedulingInvalidModelException();
    }
    if (!meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    if (currentSequence < 0 ||
        meeting.sequence != currentSequence &&
            meeting.sequence != currentSequence + 1) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final CalendarSchedulingMessage? scheduling = meeting.scheduling;
    final model = scheduling?.model;
    if (model == null) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final CalendarModel updated;
    final task = model.tasks.values.firstOrNull;
    if (meeting.sequence == currentSequence + 1) {
      final MeetingOccurrence? rescheduledOccurrence = meeting
          .nextOccurrenceStartingAtOrAfter(newStart);
      if (rescheduledOccurrence == null ||
          !rescheduledOccurrence.start.isAtSameMomentAs(newStart) ||
          !rescheduledOccurrence.end.isAtSameMomentAs(newEnd)) {
        throw const MeetingSchedulingInvalidModelException();
      }
      updated = model;
    } else {
      final MeetingOccurrence? currentOccurrence = meeting
          .nextOccurrenceStartingAtOrAfter(currentStart);
      if (currentOccurrence == null ||
          !currentOccurrence.start.isAtSameMomentAs(currentStart) ||
          !currentOccurrence.end.isAtSameMomentAs(currentEnd)) {
        throw const MeetingSchedulingInvalidModelException();
      }
      if (task != null) {
        final sourceStart = _codec.schedulingTaskStart(task, model.collection);
        final String? timeZone = sourceStart?.isFloating == true
            ? null
            : model.collection?.timeZone;
        DateTime wallClock(DateTime instant) => sourceStart?.isFloating == true
            ? instant.copyWith(isUtc: true)
            : instant;
        final DateTime wallCurrentStart = timeZone == null
            ? wallClock(currentStart)
            : _codec
                  .schedulingWallTime(
                    localInstant: currentStart,
                    timeZone: timeZone,
                  )
                  .value;
        final DateTime wallNewStart = timeZone == null
            ? wallClock(newStart)
            : _codec
                  .schedulingWallTime(
                    localInstant: newStart,
                    timeZone: timeZone,
                  )
                  .value;
        final DateTime wallNewEnd = timeZone == null
            ? wallClock(newEnd)
            : _codec
                  .schedulingWallTime(localInstant: newEnd, timeZone: timeZone)
                  .value;
        final Duration delta = wallNewStart.difference(wallCurrentStart);
        final Duration duration = wallNewEnd.difference(wallNewStart);
        final start = task.scheduledTime;
        final end = task.effectiveEndDate;
        final DateTime? shiftedStart = start == null
            ? null
            : wallClock(start).add(delta);
        final DateTime? shiftedEnd = end == null
            ? null
            : wallClock(end).add(delta);
        var updatedTask = task.copyWith(
          scheduledTime: shiftedStart,
          duration: duration,
          endDate: shiftedStart == null
              ? shiftedEnd
              : shiftedStart.add(duration),
          modifiedAt: _now(),
        );
        if (sourceStart?.isFloating == true &&
            shiftedStart != null &&
            updatedTask.endDate != null) {
          final end = updatedTask.endDate!;
          final meta = _codec.withSchedulingDates(
            meta: task.icsMeta ?? const CalendarIcsMeta(),
            start: CalendarDateTime(value: shiftedStart, isFloating: true),
            end: CalendarDateTime(value: end, isFloating: true),
          );
          updatedTask = updatedTask
              .copyWith(icsMeta: meta)
              .withImportedDateReferences(
                readImportedDate: (property) => switch (property.name) {
                  'DTSTART' => shiftedStart,
                  'DTEND' => end,
                  _ => null,
                },
              );
        }
        updated = model.copyWith(
          tasks: <String, CalendarTask>{updatedTask.id: updatedTask},
          lastModified: _now(),
        );
      } else {
        final Duration delta = newStart.difference(currentStart);
        final event = model.dayEvents.values.firstOrNull;
        if (event == null) {
          throw const MeetingSchedulingInvalidModelException();
        }
        final updatedEvent = event.copyWith(
          startDate: event.startDate.add(delta),
          endDate: event.endDate?.add(delta),
          modifiedAt: _now(),
        );
        updated = model.copyWith(
          dayEvents: <String, DayEvent>{updatedEvent.id: updatedEvent},
          lastModified: _now(),
        );
      }
    }
    final rescheduled = updated.copyWith(checksum: updated.calculateChecksum());
    final List<CalendarAttendee> participants = meeting.participants;
    return _sendUpdateModel(
      meeting: meeting,
      model: rescheduled,
      visibleGuests: _guestIntentsFromVisibleRecipients(
        visibleRecipients,
        participants,
      ),
      sendRecipients: sendRecipients,
      requestResponses: participants.any((participant) => participant.rsvp),
      subject: subject,
      body: body,
      removedGuestSubject: subject,
      removedGuestBody: body,
    );
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  _sendUpdateModel({
    required MeetingDetails meeting,
    required CalendarModel model,
    required List<MeetingGuestIntent> visibleGuests,
    required List<EmailRecipientIntent> sendRecipients,
    required bool requestResponses,
    required String subject,
    required String body,
    required String removedGuestSubject,
    required String removedGuestBody,
    String? htmlBody,
  }) async {
    _validateMeetingModel(model);
    if (!meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    return _prepareAndSendOrganizerRequest(
      deltaAccountId: meeting.key.deltaAccountId,
      model: model,
      visibleGuests: visibleGuests,
      sendRecipients: sendRecipients,
      requestResponses: requestResponses,
      currentMeeting: meeting,
      existingMeetingKey: meeting.key.value,
      subject: subject,
      body: body,
      removedGuestSubject: removedGuestSubject,
      removedGuestBody: removedGuestBody,
      htmlBody: htmlBody,
    );
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  _prepareAndSendOrganizerRequest({
    required int deltaAccountId,
    required CalendarModel model,
    required List<MeetingGuestIntent> visibleGuests,
    required List<EmailRecipientIntent> sendRecipients,
    required bool requestResponses,
    required String subject,
    required String body,
    required String removedGuestSubject,
    required String removedGuestBody,
    MeetingDetails? currentMeeting,
    String? existingMeetingKey,
    String? htmlBody,
  }) async {
    final revision = _prepareOrganizerRevision(
      deltaAccountId: deltaAccountId,
      model: model,
      visibleGuests: visibleGuests,
      requestResponses: requestResponses,
      currentMeeting: currentMeeting,
      existingMeetingKey: existingMeetingKey,
    );
    final Map<ComposerRecipientKey, MeetingGuestIntent> visibleGuestsByKey =
        <ComposerRecipientKey, MeetingGuestIntent>{
          for (final MeetingGuestIntent guest in visibleGuests)
            guest.recipient.recipientKey: guest,
        };
    _validatedRecipients(sendRecipients);
    final List<EmailRecipientIntent> requestRecipients =
        <EmailRecipientIntent>[];
    final List<EmailRecipientIntent> removedRecipients =
        <EmailRecipientIntent>[];
    for (final EmailRecipientIntent recipient in sendRecipients) {
      final MeetingGuestIntent? guest =
          visibleGuestsByKey[recipient.recipientKey];
      if (guest == null ||
          !sameBareAddress(guest.recipient.address, recipient.address)) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
      if (guest.included) {
        requestRecipients.add(recipient);
      } else {
        removedRecipients.add(recipient);
      }
    }
    if (requestRecipients.isNotEmpty) {
      _validateSchedulingSubject(subject);
    }
    if (removedRecipients.isNotEmpty) {
      _validateSchedulingSubject(removedGuestSubject);
    }
    final ComposerSendProgress sendProgress = ComposerSendProgress(
      sendRecipients.map((recipient) => recipient.recipientKey),
    );
    var localPersistenceFailed = false;
    if (removedRecipients.isNotEmpty) {
      final String cancellationIcs = _codec.encodeScheduling(
        method: CalendarMethod.cancel,
        cancellationScope: CalendarCancellationScope.attendeeRemoval,
        uid: revision.key.uid,
        sequence: revision.request.sequence,
        dtStamp: revision.request.dtStamp,
        organizer: revision.request.organizer,
        attendees: _attendeesFromGuestIntents(<MeetingGuestIntent>[
          for (final EmailRecipientIntent recipient in removedRecipients)
            visibleGuestsByKey[recipient.recipientKey]!,
        ], requestResponses: requestResponses),
        model: revision.previousRequest?.model,
        recurrenceId: revision.previousRequest?.recurrenceId,
        recurrenceRange: revision.previousRequest?.recurrenceRange,
      );
      final cancellation = await _sendSchedulingMessage(
        meetingKey: revision.key,
        method: CalendarMethod.cancel,
        ics: cancellationIcs,
        visibleRecipients: removedRecipients,
        subject: removedGuestSubject,
        body: removedGuestBody,
      );
      sendProgress.applyOutcomes(cancellation.outcomes);
      localPersistenceFailed |= cancellation.localPersistenceFailed;
    }
    if (requestRecipients.isNotEmpty) {
      final request = await _sendSchedulingMessage(
        meetingKey: revision.key,
        method: CalendarMethod.request,
        ics: revision.request.rawIcs,
        visibleRecipients: requestRecipients,
        subject: subject,
        body: body,
        htmlBody: htmlBody,
      );
      sendProgress.applyOutcomes(request.outcomes);
      localPersistenceFailed |= request.localPersistenceFailed;
    }
    return (
      meetingKey: revision.key.value,
      recipientOutcomes: sendProgress.outcomes,
      localPersistenceFailed: localPersistenceFailed,
    );
  }

  MeetingOrganizerReview reviewOrganizerRequest({
    required MeetingDraft draft,
    required List<MeetingGuestIntent> visibleGuests,
    required MeetingDetails? meeting,
    required Map<ComposerRecipientKey, SendRecipientOutcome> previousOutcomes,
  }) {
    final revision = _prepareOrganizerRevision(
      deltaAccountId: draft.deltaAccountId,
      model: _calendarModelFromDraft(draft),
      visibleGuests: visibleGuests,
      requestResponses: draft.requestResponses,
      currentMeeting: meeting,
      existingMeetingKey: meeting?.key.value,
    );
    final bool changed =
        meeting == null ||
        revision.request.sequence != meeting.sequence ||
        !_codec.hasSameSchedulingContent(meeting.scheduling, revision.request);
    return MeetingOrganizerReview(
      request: meeting?.scheduling,
      recipientKeys: Set<ComposerRecipientKey>.unmodifiable(
        visibleGuests
            .map((guest) => guest.recipient.recipientKey)
            .where(
              (key) =>
                  changed ||
                  (previousOutcomes[key] != SendRecipientOutcome.completed &&
                      previousOutcomes[key] != SendRecipientOutcome.unknown),
            ),
      ),
    );
  }

  CalendarModel _calendarModelFromDraft(MeetingDraft draft) {
    final range = _codec.resolveSchedulingRange(
      start: draft.start,
      end: draft.end,
      collection: draft.collection,
      selectedStartInstant: draft.selectedStartInstant,
    );
    if (draft.title.trim().isEmpty || range == null) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final (:nominalStart, :start, :end) = range;
    var wireStart = draft.start;
    CalendarDateTime? wireEnd = draft.end;
    Duration? elapsedDuration;
    DateTime? foldStart;
    final draftMeta = draft.icsMeta ?? const CalendarIcsMeta();
    if (draft.retainScheduleDuration &&
        draftMeta.rawProperties.any(
          (property) => property.name == 'DURATION',
        )) {
      wireEnd = null;
    }
    var recurrence = draft.recurrence;
    if (!start.isAtSameMomentAs(nominalStart)) {
      final selectedStart = CalendarDateTime(value: start);
      if (recurrence == null || recurrence.isNone) {
        wireStart = selectedStart;
        wireEnd = CalendarDateTime(value: end.toUtc());
      } else {
        recurrence = recurrence.copyWith(
          exDates: [
            ...recurrence.exDates,
            CalendarDateTime(value: nominalStart.toUtc()),
          ],
          rDates: [...recurrence.rDates, selectedStart],
        );
        foldStart = start;
        elapsedDuration = end.difference(start);
        wireEnd = null;
      }
    }
    final DateTime now = _now();
    final String title = draft.title.trim();
    final String? description = _nonEmpty(draft.description);
    final String? location = _nonEmpty(draft.location);
    final CalendarIcsMeta meta = _codec.withSchedulingDates(
      meta: _codec.withSchedulingFoldStart(
        draftMeta.copyWith(url: _nonEmpty(draft.url)),
        foldStart,
      ),
      start: wireStart,
      end: wireEnd,
      elapsedDuration: elapsedDuration,
    );
    final CalendarCollection collection = _calendarCollectionForDraft(
      draft: draft,
      title: title,
    );
    final DateTime createdAt = draft.createdAt ?? now;
    final CalendarModel base = CalendarModel.empty().copyWith(
      collection: collection,
    );
    if (draft.allDay) {
      final DayEvent dayEvent = DayEvent(
        id: draft.componentId,
        title: title,
        startDate: draft.start.value,
        endDate: draft.end.value,
        description: description,
        reminders: draft.reminders.normalized(),
        createdAt: createdAt,
        modifiedAt: now,
        icsMeta: meta,
        location: location,
        recurrence: draft.recurrence,
      ).normalizedCopy();
      return base.addDayEvent(dayEvent);
    }
    final CalendarTask task = CalendarTask(
      id: draft.componentId,
      title: title,
      description: description,
      scheduledTime: wireStart.value,
      duration: end.difference(start),
      endDate: wireEnd?.value,
      isCompleted: false,
      createdAt: createdAt,
      modifiedAt: now,
      location: location,
      recurrence: recurrence,
      occurrenceOverrides: draft.occurrenceOverrides,
      reminders: draft.reminders.normalized(),
      icsMeta: meta,
    );
    return base.addTask(
      task.withImportedDateReferences(
        readImportedDate: (property) => switch (property.name) {
          'DTSTART' => wireStart.tzid == 'UTC' ? null : wireStart.value,
          'DTEND' => wireEnd?.tzid == 'UTC' ? null : wireEnd?.value,
          _ => null,
        },
      ),
    );
  }

  CalendarCollection _calendarCollectionForDraft({
    required MeetingDraft draft,
    required String title,
  }) {
    final String collectionId = draft.collectionId.trim();
    if (collectionId.isEmpty) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final CalendarCollection? sourceCollection = draft.collection;
    if (sourceCollection == null) {
      return CalendarCollection(
        id: collectionId,
        name: title,
        timeZone: _nonEmpty(draft.timeZone),
      );
    }
    return sourceCollection.copyWith(
      id: collectionId,
      name: title,
      timeZone: _nonEmpty(draft.timeZone),
    );
  }

  String? _nonEmpty(String? value) {
    final String? trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  ({
    MeetingKey key,
    CalendarSchedulingMessage request,
    CalendarSchedulingMessage? previousRequest,
  })
  _prepareOrganizerRevision({
    required int deltaAccountId,
    required CalendarModel model,
    required List<MeetingGuestIntent> visibleGuests,
    required bool requestResponses,
    MeetingDetails? currentMeeting,
    String? existingMeetingKey,
  }) {
    _validateMeetingModel(model);
    _validatedMeetingGuests(visibleGuests);
    final CalendarModel wireModel = _modelWithoutLocalReminders(model);
    final canonicalModel = _codec.withSchedulingTimeZoneDefinition(wireModel);
    if (!_codec.schedulingTimeZoneIsResolvable(canonicalModel)) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final organizerAddress = _requiredLocalAddress(deltaAccountId);
    final MeetingDetails? existing = currentMeeting;
    if (existingMeetingKey == null && existing != null ||
        existingMeetingKey != null &&
            existing != null &&
            existing.key.value != existingMeetingKey) {
      throw const MeetingSchedulingInvalidModelException();
    }
    if (existing != null && !existing.role.canManage) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    if (existing != null && existing.key.deltaAccountId != deltaAccountId) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    if (existing?.lifecycle == MeetingLifecycle.cancelled ||
        existing?.lifecycle == MeetingLifecycle.invalid) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final List<CalendarAttendee> previousParticipants =
        existing?.participants ?? const <CalendarAttendee>[];
    final Map<String, CalendarAttendee> previousByAddress =
        <String, CalendarAttendee>{
          for (final CalendarAttendee participant in previousParticipants)
            normalizedAddressKeyOrEmpty(participant.address): participant,
        };
    final Set<String> knownParticipantAddresses = <String>{
      ...previousByAddress.keys,
      for (final MeetingMessage message
          in existing?.messages ?? const <MeetingMessage>[])
        for (final CalendarAttendee attendee in message.scheduling.attendees)
          normalizedAddressKeyOrEmpty(attendee.address),
    };
    final Map<String, MeetingGuestIntent> visibleByAddress =
        <String, MeetingGuestIntent>{
          for (final MeetingGuestIntent guest in visibleGuests)
            normalizedAddressKeyOrEmpty(guest.recipient.address): guest,
        };
    if (existing == null && visibleGuests.any((guest) => !guest.included) ||
        existing != null &&
            !visibleByAddress.keys.toSet().containsAll(
              previousByAddress.keys,
            )) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    for (final MeetingGuestIntent guest in visibleGuests) {
      final String address = normalizedAddressKeyOrEmpty(
        guest.recipient.address,
      );
      final CalendarAttendee? previous = previousByAddress[address];
      if (!guest.included && !knownParticipantAddresses.contains(address) ||
          !guest.hasEditableRole && previous?.role != guest.role) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
    }
    final List<MeetingGuestIntent> activeGuests = visibleGuests
        .where((guest) => guest.included)
        .toList(growable: false);
    if (activeGuests.isEmpty) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final CalendarSchedulingMessage? previousRequest = existing?.scheduling;
    if (existing != null && previousRequest?.model == null) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final String uid = _organizerRevisionUid(existing: existing, model: model);
    final MeetingKey key = _organizerRevisionKey(
      existing: existing,
      deltaAccountId: deltaAccountId,
      uid: uid,
    );
    if (existingMeetingKey != null && existingMeetingKey != key.value) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final DateTime now = _now().toUtc();
    final List<CalendarAttendee> candidateAttendees =
        _attendeesFromVisibleGuests(
          activeGuests,
          requestResponses: requestResponses,
        );
    final String candidateIcs = _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: uid,
      sequence: existing?.sequence ?? 0,
      dtStamp: now,
      organizer: CalendarOrganizer(address: organizerAddress),
      attendees: candidateAttendees,
      model: canonicalModel,
    );
    final CalendarSchedulingMessage candidate = _codec.decodeScheduling(
      candidateIcs,
    );
    final bool modelChanged =
        existing != null &&
        !_codec.hasSameSchedulingContent(
          previousRequest,
          candidate,
          includeAttendees: false,
        );
    final Map<String, CalendarAttendee> previousAttendeesByAddress =
        <String, CalendarAttendee>{
          for (final CalendarAttendee attendee
              in previousRequest?.attendees ?? const <CalendarAttendee>[])
            normalizedAddressKeyOrEmpty(attendee.address): attendee,
        };
    final bool participantSettingsChanged =
        existing != null &&
        activeGuests.any((guest) {
          final CalendarAttendee? previous =
              previousAttendeesByAddress[normalizedAddressKeyOrEmpty(
                guest.recipient.address,
              )];
          return previous != null &&
              (previous.role != guest.role ||
                  previous.rsvp != requestResponses);
        });
    final bool notifyAllActive =
        existing == null || modelChanged || participantSettingsChanged;
    final int sequence = existing == null || !notifyAllActive
        ? existing?.sequence ?? 0
        : existing.sequence + 1;
    final List<CalendarAttendee> attendees = candidateAttendees
        .map((attendee) {
          final CalendarAttendee? previous =
              previousByAddress[normalizedAddressKeyOrEmpty(attendee.address)];
          return attendee.copyWith(
            status: notifyAllActive
                ? CalendarParticipantStatus.needsAction
                : previous?.status ?? CalendarParticipantStatus.needsAction,
          );
        })
        .toList(growable: false);
    final String canonicalIcs = _codec.encodeScheduling(
      method: CalendarMethod.request,
      uid: uid,
      sequence: sequence,
      dtStamp: now,
      organizer: CalendarOrganizer(address: organizerAddress),
      attendees: attendees,
      model: canonicalModel,
    );
    _validateSchedulingPayload(canonicalIcs);
    final CalendarSchedulingMessage request = _codec.decodeScheduling(
      canonicalIcs,
    );
    return (key: key, request: request, previousRequest: previousRequest);
  }

  String _organizerRevisionUid({
    required MeetingDetails? existing,
    required CalendarModel model,
  }) {
    if (existing != null) {
      return existing.key.uid;
    }
    final String? taskId = model.tasks.keys.firstOrNull;
    if (taskId != null && taskId.trim().isNotEmpty) {
      return taskId;
    }
    final String? dayEventId = model.dayEvents.keys.singleOrNull;
    if (dayEventId == null || dayEventId.trim().isEmpty) {
      throw const MeetingSchedulingInvalidModelException();
    }
    return dayEventId;
  }

  MeetingKey _organizerRevisionKey({
    required MeetingDetails? existing,
    required int deltaAccountId,
    required String uid,
  }) {
    if (existing != null) {
      if (existing.key.deltaAccountId != deltaAccountId ||
          existing.key.uid != uid) {
        throw const MeetingSchedulingInvalidModelException();
      }
      return existing.key;
    }
    return MeetingKey.create(deltaAccountId: deltaAccountId, uid: uid);
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  respond({
    required MeetingDetails meeting,
    required CalendarParticipantStatus status,
    required List<EmailRecipientIntent> visibleRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    if (!status.isAccepted && !status.isTentative && !status.isDeclined) {
      throw const MeetingSchedulingInvalidResponseException();
    }
    if (!meeting.role.canRespond ||
        meeting.lifecycle == MeetingLifecycle.cancelled ||
        meeting.lifecycle == MeetingLifecycle.invalid) {
      throw const MeetingSchedulingNotFoundException();
    }
    if (!meeting.responseRequested) {
      throw const MeetingSchedulingInvalidResponseException();
    }
    final recipients = _validatedRecipients(visibleRecipients);
    if (recipients.length != 1 ||
        !sameBareAddress(recipients.single, meeting.organizerAddress)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final localAddress = _requiredLocalAddress(meeting.key.deltaAccountId);
    final List<CalendarAttendee> participants = meeting.participants;
    final int localParticipantIndex = participants.indexWhere(
      (participant) => sameBareAddress(participant.address, localAddress),
    );
    if (localParticipantIndex < 0) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final CalendarSchedulingMessage? stored = meeting.scheduling;
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final CalendarAttendee? requestedAttendee = stored.attendees
        .where((attendee) => sameBareAddress(attendee.address, localAddress))
        .firstOrNull;
    if (requestedAttendee == null) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final DateTime respondedAt = _responseTimestamp(meeting, forEmail: true);
    final CalendarAttendee replyAttendee = CalendarAttendee(
      address: localAddress,
      role:
          requestedAttendee.role ?? CalendarParticipantRole.requiredParticipant,
      status: status,
      rsvp: false,
    );
    final String ics = _codec.encodeScheduling(
      method: CalendarMethod.reply,
      uid: meeting.key.uid,
      sequence: meeting.sequence,
      dtStamp: respondedAt,
      organizer: CalendarOrganizer(address: meeting.organizerAddress),
      attendees: <CalendarAttendee>[replyAttendee],
      recurrenceId: stored.recurrenceId,
      recurrenceRange: stored.recurrenceRange,
    );
    final result = await _sendSchedulingMessage(
      meetingKey: meeting.key,
      method: CalendarMethod.reply,
      ics: ics,
      visibleRecipients: visibleRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
      quotedStanzaId: meeting.requestSource?.source.stanzaID,
      quotedDeltaMsgId: meeting.requestSource?.source.deltaMsgId,
    );
    return (
      meetingKey: meeting.key.value,
      recipientOutcomes: result.outcomes,
      localPersistenceFailed: result.localPersistenceFailed,
    );
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  cancel({
    required MeetingDetails meeting,
    required List<EmailRecipientIntent> visibleRecipients,
    required List<EmailRecipientIntent> sendRecipients,
    required String subject,
    required String body,
    String? htmlBody,
  }) async {
    if (!meeting.role.canManage) {
      throw const MeetingSchedulingNotFoundException();
    }
    final Set<String> visibleRecipientAddresses = _validatedRecipients(
      visibleRecipients,
    ).toSet();
    _validatedRecipients(sendRecipients);
    final Map<ComposerRecipientKey, EmailRecipientIntent>
    visibleRecipientsByKey = <ComposerRecipientKey, EmailRecipientIntent>{
      for (final EmailRecipientIntent recipient in visibleRecipients)
        recipient.recipientKey: recipient,
    };
    for (final EmailRecipientIntent recipient in sendRecipients) {
      final EmailRecipientIntent? visibleRecipient =
          visibleRecipientsByKey[recipient.recipientKey];
      if (visibleRecipient == null ||
          !sameBareAddress(visibleRecipient.address, recipient.address)) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
    }
    final organizerAddress = _requiredLocalAddress(meeting.key.deltaAccountId);
    if (!sameBareAddress(organizerAddress, meeting.organizerAddress)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final CalendarSchedulingMessage? stored = meeting.scheduling;
    if (stored == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    final List<CalendarAttendee> participants = meeting.participants;
    final Set<String> participantAddresses = participants
        .map((participant) => normalizedAddressKeyOrEmpty(participant.address))
        .toSet();
    if (participantAddresses.length != visibleRecipientAddresses.length ||
        !participantAddresses.containsAll(visibleRecipientAddresses)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final int sequence = meeting.sequence + 1;
    final DateTime cancelledAt = _now().toUtc();
    final String ics = _codec.encodeScheduling(
      method: CalendarMethod.cancel,
      cancellationScope: CalendarCancellationScope.entireEvent,
      uid: meeting.key.uid,
      sequence: sequence,
      dtStamp: cancelledAt,
      organizer: CalendarOrganizer(address: organizerAddress),
      attendees: _attendeesFromParticipants(visibleRecipients, participants),
      model: stored.model,
      recurrenceId: stored.recurrenceId,
      recurrenceRange: stored.recurrenceRange,
    );
    final result = await _sendSchedulingMessage(
      meetingKey: meeting.key,
      method: CalendarMethod.cancel,
      ics: ics,
      visibleRecipients: sendRecipients,
      subject: subject,
      body: body,
      htmlBody: htmlBody,
    );
    return (
      meetingKey: meeting.key.value,
      recipientOutcomes: result.outcomes,
      localPersistenceFailed: result.localPersistenceFailed,
    );
  }

  List<String> _validatedRecipients(
    List<EmailRecipientIntent> visibleRecipients,
  ) {
    if (visibleRecipients.isEmpty ||
        visibleRecipients.length > composeRecipientLimit) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    final recipients = <String>[];
    final seen = <String>{};
    final seenRecipientKeys = <ComposerRecipientKey>{};
    for (final recipient in visibleRecipients) {
      final normalized = normalizedAddressKey(recipient.address);
      if (normalized == null ||
          !isValidAddress(normalized) ||
          !seen.add(normalized) ||
          recipient.recipientKey.isEmpty ||
          !seenRecipientKeys.add(recipient.recipientKey)) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
      recipients.add(normalized);
    }
    return recipients;
  }

  void _validateMeetingModel(CalendarModel model) {
    if (model.tasks.length + model.dayEvents.length != 1) {
      throw const MeetingSchedulingInvalidModelException();
    }
    final CalendarModel resolved;
    try {
      resolved = _codec.toLocalSchedulingModel(model);
    } on FormatException {
      throw const MeetingSchedulingInvalidModelException();
    }
    final task = resolved.tasks.values.firstOrNull;
    if (task != null) {
      final start = task.scheduledTime;
      final end = task.effectiveEndDate;
      if (task.title.trim().isEmpty ||
          start == null ||
          end == null ||
          !end.isAfter(start)) {
        throw const MeetingSchedulingInvalidModelException();
      }
      return;
    }
    final event = model.dayEvents.values.single;
    if (event.title.trim().isEmpty ||
        event.normalizedEnd.isBefore(event.normalizedStart)) {
      throw const MeetingSchedulingInvalidModelException();
    }
  }

  String _requiredLocalAddress(int deltaAccountId) {
    final String? address = normalizedAddressKey(
      _emailService.addressForDeltaAccount(deltaAccountId),
    );
    if (address == null || !isValidAddress(address)) {
      throw const MeetingSchedulingInvalidRecipientsException();
    }
    return address;
  }

  Future<List<EmailRecipientIntent>> _recipientsForAccount(
    int deltaAccountId,
    List<EmailRecipientIntent> visibleRecipients,
  ) async {
    final accountAddress = _requiredLocalAddress(deltaAccountId);
    final database = await _databaseBuilder();
    final recipients = <EmailRecipientIntent>[];
    for (final recipient in visibleRecipients) {
      final peerAddress = normalizedAddressValue(recipient.address);
      if (peerAddress == null || !isValidAddress(peerAddress)) {
        throw const MeetingSchedulingInvalidRecipientsException();
      }
      final chat = await database.ensureDirectChat(
        accountJid: accountAddress,
        peerJid: peerAddress,
        transport: MessageTransport.email,
        provisional: true,
      );
      if (!await _emailService.canSendInChat(chat.chatId)) {
        throw const EmailServiceExternalSendingUnavailableException();
      }
      recipients.add(
        EmailRecipientIntent(
          address: recipient.address,
          displayName: recipient.displayName,
          recipientKey: recipient.recipientKey,
          sourceChatId: chat.chatId,
          nativeID: recipient.nativeID,
        ),
      );
    }
    return List<EmailRecipientIntent>.unmodifiable(recipients);
  }

  void _validatedMeetingGuests(List<MeetingGuestIntent> visibleGuests) {
    _validatedRecipients(
      visibleGuests.map((guest) => guest.recipient).toList(growable: false),
    );
  }

  List<CalendarAttendee> _attendeesFromVisibleGuests(
    List<MeetingGuestIntent> visibleGuests, {
    required bool requestResponses,
  }) {
    _validatedMeetingGuests(visibleGuests);
    return _attendeesFromGuestIntents(
      visibleGuests.where((guest) => guest.included),
      requestResponses: requestResponses,
    );
  }

  List<CalendarAttendee> _attendeesFromGuestIntents(
    Iterable<MeetingGuestIntent> guests, {
    required bool requestResponses,
  }) => guests
      .map(
        (guest) => CalendarAttendee(
          address: normalizedAddressKeyOrEmpty(guest.recipient.address),
          commonName: guest.recipient.displayName.trim().isEmpty
              ? null
              : guest.recipient.displayName.trim(),
          role: guest.role,
          status: CalendarParticipantStatus.needsAction,
          rsvp: requestResponses,
        ),
      )
      .toList(growable: false);

  List<MeetingGuestIntent> _guestIntentsFromVisibleRecipients(
    List<EmailRecipientIntent> visibleRecipients,
    List<CalendarAttendee> participants,
  ) {
    _validatedRecipients(visibleRecipients);
    final Map<String, CalendarAttendee> participantsByAddress =
        <String, CalendarAttendee>{
          for (final CalendarAttendee participant in participants)
            normalizedAddressKeyOrEmpty(participant.address): participant,
        };
    return visibleRecipients
        .map((EmailRecipientIntent recipient) {
          final CalendarAttendee? participant =
              participantsByAddress[normalizedAddressKeyOrEmpty(
                recipient.address,
              )];
          if (participant == null) {
            throw const MeetingSchedulingInvalidRecipientsException();
          }
          final CalendarParticipantRole role =
              participant.role ?? CalendarParticipantRole.requiredParticipant;
          return MeetingGuestIntent(recipient: recipient, role: role);
        })
        .toList(growable: false);
  }

  List<CalendarAttendee> _attendeesFromParticipants(
    List<EmailRecipientIntent> visibleRecipients,
    List<CalendarAttendee> participants,
  ) {
    _validatedRecipients(visibleRecipients);
    final participantsByAddress = <String, CalendarAttendee>{
      for (final participant in participants)
        normalizedAddressKeyOrEmpty(participant.address): participant,
    };
    return visibleRecipients
        .map((recipient) {
          final participant =
              participantsByAddress[normalizedAddressKeyOrEmpty(
                recipient.address,
              )];
          return CalendarAttendee(
            address: normalizedAddressKeyOrEmpty(recipient.address),
            commonName: recipient.displayName.trim().isEmpty
                ? null
                : recipient.displayName.trim(),
            role:
                participant?.role ??
                CalendarParticipantRole.requiredParticipant,
            status:
                participant?.status ?? CalendarParticipantStatus.needsAction,
            rsvp: participant?.rsvp ?? true,
          );
        })
        .toList(growable: false);
  }

  CalendarModel _modelWithoutLocalReminders(CalendarModel model) {
    final CalendarTask? task = model.tasks.values.firstOrNull;
    if (task != null) {
      final CalendarTask updatedTask = task.copyWith(reminders: null);
      final CalendarModel updated = model.copyWith(
        tasks: <String, CalendarTask>{updatedTask.id: updatedTask},
      );
      return updated.copyWith(checksum: updated.calculateChecksum());
    }
    final DayEvent? event = model.dayEvents.values.firstOrNull;
    if (event == null) {
      return model;
    }
    final DayEvent updatedEvent = event.copyWith(reminders: null);
    final CalendarModel updated = model.copyWith(
      dayEvents: <String, DayEvent>{updatedEvent.id: updatedEvent},
    );
    return updated.copyWith(checksum: updated.calculateChecksum());
  }
}
