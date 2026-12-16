// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/calendar/scheduling/meeting_attendance_service.dart';

import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/event_transform.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';

part 'meeting_event.dart';
part 'meeting_state.dart';

final class MeetingBloc extends Bloc<MeetingEvent, MeetingState> {
  MeetingBloc({
    required MeetingSchedulingService schedulingService,
    required bool schedulingEnabled,
    DisplayTimeZone displayTimeZone = const DisplayTimeZone.device(),
    DateTime Function()? now,
    Timer Function(Duration duration, void Function() callback)?
    classificationTimerBuilder,
  }) : _schedulingService = schedulingService,
       _displayTimeZone = displayTimeZone,
       _now = now ?? DateTime.timestamp,
       _classificationTimerBuilder =
           classificationTimerBuilder ??
           ((duration, callback) => Timer(duration, callback)),
       super(MeetingState(schedulingEnabled: schedulingEnabled)) {
    on<MeetingStarted>(_onStarted);
    on<MeetingConfigurationChanged>(_onConfigurationChanged);
    on<_MeetingsSubscriptionRequested>(
      _onMeetingsSubscriptionRequested,
      transformer: restartable(),
    );
    on<_MeetingAccountsSubscriptionRequested>(
      _onAccountsSubscriptionRequested,
      transformer: restartable(),
    );
    on<_MeetingClassificationBoundaryReached>(_onClassificationBoundaryReached);
    on<MeetingReminderPreferencesChanged>(_saveReminderPreferences);
    on<MeetingAttendanceChanged>(
      _saveAttendance,
      transformer: dedupeConcurrentBy(
        (MeetingAttendanceChanged event) => event.meetingKey,
      ),
    );
    on<MeetingSendRequested>(
      _onSendRequested,
      transformer: dedupeConcurrentBy(
        (MeetingSendRequested event) => event.actionKey,
      ),
    );
  }

  final MeetingSchedulingService _schedulingService;
  DisplayTimeZone _displayTimeZone;
  final DateTime Function() _now;
  final Timer Function(Duration duration, void Function() callback)
  _classificationTimerBuilder;
  Timer? _classificationTimer;
  final AsyncQueue _reminderWrites = AsyncQueue();

  void _onConfigurationChanged(
    MeetingConfigurationChanged event,
    Emitter<MeetingState> emit,
  ) {
    if (state.schedulingEnabled != event.schedulingEnabled) {
      emit(state.copyWith(schedulingEnabled: event.schedulingEnabled));
    }
    final zone = event.displayTimeZone;
    if (zone == null || zone == _displayTimeZone) return;
    _displayTimeZone = zone;
    if (state.startup == MeetingStartup.ready) {
      _emitMeetingPage(state.allMeetings, emit);
    }
  }

  Future<void> _onStarted(
    MeetingStarted event,
    Emitter<MeetingState> emit,
  ) async {
    if (state.startup != MeetingStartup.initial) {
      return;
    }
    emit(state.copyWith(startup: MeetingStartup.loading));
    add(const _MeetingsSubscriptionRequested());
    add(const _MeetingAccountsSubscriptionRequested());
  }

  Future<void> _onAccountsSubscriptionRequested(
    _MeetingAccountsSubscriptionRequested event,
    Emitter<MeetingState> emit,
  ) async {
    await emit.forEach<List<MeetingAccount>>(
      _schedulingService.watchConfiguredMeetingAccounts(),
      onData: (accounts) =>
          state.copyWith(accounts: List<MeetingAccount>.unmodifiable(accounts)),
    );
  }

  Future<void> _onMeetingsSubscriptionRequested(
    _MeetingsSubscriptionRequested event,
    Emitter<MeetingState> emit,
  ) async {
    final reminderSaves = emit.onEach(
      stream
          .map(
            (state) => (
              meetings: state.allMeetings,
              preferences: state.pendingReminderPreferences,
            ),
          )
          .distinct()
          .asyncMap((_) => _saveAvailableReminderPreferences(emit)),
      onData: (_) {},
    );
    await Future.wait([
      reminderSaves,
      emit.onEach<List<MeetingDetails>>(
        _schedulingService.meetingDetailsStream,
        onData: (meetings) => _emitMeetingPage(meetings, emit),
      ),
    ], eagerError: true);
  }

  void _onClassificationBoundaryReached(
    _MeetingClassificationBoundaryReached event,
    Emitter<MeetingState> emit,
  ) {
    _emitMeetingPage(state.allMeetings, emit);
  }

  void _emitMeetingPage(
    List<MeetingDetails> meetings,
    Emitter<MeetingState> emit,
  ) {
    final now = _now();
    final page = _meetingPageState(meetings, now);
    _classificationTimer?.cancel();
    final nextBoundary = page.nextBoundary;
    _classificationTimer = nextBoundary == null
        ? null
        : _classificationTimerBuilder(
            nextBoundary.difference(now),
            () => add(const _MeetingClassificationBoundaryReached()),
          );
    emit(page.state);
  }

  ({MeetingState state, DateTime? nextBoundary}) _meetingPageState(
    List<MeetingDetails> meetingPage,
    DateTime now,
  ) {
    final requests = <MeetingDetails>[];
    final upcoming = <MeetingDetails>[];
    final history = <MeetingDetails>[];
    final endedMeetingKeys = <String>{};
    final endedSources =
        <({String meeting, String chat, String message, String attachment})>{};
    final presentationStarts = <String, DateTime>{};
    final historyDates = <String, DateTime>{};
    DateTime? nextBoundary;
    void considerBoundary(DateTime? end) {
      if (end == null || !end.isAfter(now)) return;
      final next = nextBoundary;
      if (next == null || end.isBefore(next)) nextBoundary = end;
    }

    for (final meeting in meetingPage) {
      if (meeting.lifecycle == MeetingLifecycle.invalid) continue;
      final DateTime? boundary = meeting.historyBoundaryIn(_displayTimeZone);
      final bool hasEnded = boundary != null && !boundary.isAfter(now);
      if (hasEnded) endedMeetingKeys.add(meeting.key.value);
      final bool isHistory =
          hasEnded ||
          meeting.lifecycle == MeetingLifecycle.cancelled ||
          meeting.lifecycle == MeetingLifecycle.declined;
      if (isHistory) {
        history.add(meeting);
        final sortDate = boundary ?? meeting.start;
        if (sortDate != null) historyDates[meeting.key.value] = sortDate;
      } else if (meeting.role.canRespond &&
          meeting.lifecycle == MeetingLifecycle.needsAction) {
        requests.add(meeting);
      } else {
        upcoming.add(meeting);
      }
      final MeetingOccurrence? occurrence = isHistory
          ? null
          : meeting.nextOccurrenceAtOrAfter(
              meeting.isAllDay ? _displayTimeZone.display(now) : now,
            );
      final DateTime? presentationStart;
      if (isHistory && boundary != null && meeting.isRecurring) {
        presentationStart = meeting.isAllDay
            ? _displayTimeZone.dayStart(boundary, daysLater: -1)
            : boundary;
      } else {
        presentationStart = occurrence?.start ?? meeting.start;
      }
      if (presentationStart != null) {
        presentationStarts[meeting.key.value] = presentationStart;
      }
      considerBoundary(boundary);
      for (final source in meeting.messages) {
        if (source.method.isReply || source._hasUnsupportedTimeZone) continue;
        final end = identical(source.scheduling, meeting.scheduling)
            ? boundary
            : meeting.historyBoundaryIn(_displayTimeZone, source: source);
        if (end != null && !end.isAfter(now)) {
          endedSources.add(source._cardKey);
        }
        considerBoundary(end);
      }
      final DateTime? occurrenceBoundary = occurrence == null
          ? null
          : occurrence.isAllDay
          ? _displayTimeZone.dayStart(occurrence.end, daysLater: 1)
          : occurrence.end;
      considerBoundary(occurrenceBoundary);
    }
    requests.sort(
      (first, second) =>
          _compareMeetingStartAscending(first, second, presentationStarts),
    );
    upcoming.sort(
      (first, second) =>
          _compareMeetingStartAscending(first, second, presentationStarts),
    );
    history.sort(
      (first, second) =>
          -_compareMeetingStartAscending(first, second, historyDates),
    );
    return (
      state: state.copyWith(
        startup: MeetingStartup.ready,
        allMeetings: List<MeetingDetails>.unmodifiable(meetingPage),
        requests: List<MeetingDetails>.unmodifiable(requests),
        upcoming: List<MeetingDetails>.unmodifiable(upcoming),
        history: List<MeetingDetails>.unmodifiable(history),
        endedMeetingKeys: Set<String>.unmodifiable(endedMeetingKeys),
        endedSources: Set.unmodifiable(endedSources),
        presentationStarts: Map<String, DateTime>.unmodifiable(
          presentationStarts,
        ),
      ),
      nextBoundary: nextBoundary,
    );
  }

  int _compareMeetingStartAscending(
    MeetingDetails first,
    MeetingDetails second,
    Map<String, DateTime> presentationStarts,
  ) {
    final firstStart = presentationStarts[first.key.value];
    final secondStart = presentationStarts[second.key.value];
    if (firstStart == null) {
      return secondStart == null ? 0 : 1;
    }
    if (secondStart == null) {
      return -1;
    }
    return firstStart.compareTo(secondStart);
  }

  Future<void> _onSendRequested(
    MeetingSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    final recipientOutcomes = _recipientOutcomesForSending(event);
    _emitAction(
      emit,
      event.actionKey,
      MeetingActionState(
        kind: event.actionKind,
        status: MeetingActionStatus.sending,
        meetingKey: event.targetMeetingKey,
        responseStatus: event.attendeeResponse,
        reviewedResponseRequest: event is MeetingResponseSendRequested
            ? event.reviewedRequest
            : null,
        responseBeforeSendId: event is MeetingResponseSendRequested
            ? state
                  .meetingForKey(event.meetingKey)
                  ?.latestLocalReply
                  ?.sourceMessageId
            : null,
        recipientOutcomes: recipientOutcomes,
      ),
    );
    if (!state.schedulingEnabled) {
      _emitFailure(emit, event, MeetingFailure.sendFailed, recipientOutcomes);
      return;
    }
    final targetKey = event.targetMeetingKey;
    final meeting = targetKey == null ? null : state.meetingForKey(targetKey);
    if (meeting?.hasEndedAt(_now(), zone: _displayTimeZone) == true) {
      _emitFailure(
        emit,
        event,
        MeetingFailure.reviewOutdated,
        recipientOutcomes,
      );
      return;
    }
    if (event is MeetingResponseSendRequested) {
      final current = meeting?.requestSource?.scheduling;
      final reviewed = event.reviewedRequest;
      if (meeting == null ||
          meeting.lifecycle == MeetingLifecycle.cancelled ||
          meeting.lifecycle == MeetingLifecycle.invalid ||
          current == null ||
          !current.hasSameRevision(reviewed)) {
        _emitFailure(
          emit,
          event,
          MeetingFailure.reviewOutdated,
          recipientOutcomes,
        );
        return;
      }
    }
    if (event is MeetingInvitationSendRequested ||
        event is MeetingUpdateSendRequested) {
      final current = meeting?.scheduling;
      final reviewed = event.reviewedRequest;
      if (current?.sequence != reviewed?.sequence ||
          current?.dtStamp != reviewed?.dtStamp) {
        _emitFailure(
          emit,
          event,
          MeetingFailure.reviewOutdated,
          recipientOutcomes,
        );
        return;
      }
    }
    final int? deltaAccountId = _deltaAccountIdForSend(event);
    if (deltaAccountId != null && !state.canSendFromAccount(deltaAccountId)) {
      _emitFailure(emit, event, MeetingFailure.sendFailed, recipientOutcomes);
      return;
    }
    final ReminderPreferences? initialReminders = switch (event) {
      MeetingInvitationSendRequested(:final draft, :final existingMeetingKey)
          when existingMeetingKey == null ||
              state.meetingForKey(existingMeetingKey) == null =>
        draft.reminders,
      _ => null,
    };
    try {
      final result = await _performSend(event);
      if (emit.isDone) return;
      _emitResult(
        emit,
        event,
        result,
        initialReminders: initialReminders,
        retainedRecipientOutcomes: recipientOutcomes,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(emit, event, MeetingFailure.notFound, recipientOutcomes);
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        event,
        MeetingFailure.invalidRecipients,
        recipientOutcomes,
      );
    } on EmailServiceSubjectTooLongException {
      _emitFailure(
        emit,
        event,
        MeetingFailure.subjectTooLong,
        recipientOutcomes,
      );
    } on MeetingSchedulingPayloadTooLargeException {
      _emitFailure(
        emit,
        event,
        MeetingFailure.invitationTooLarge,
        recipientOutcomes,
      );
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(
        emit,
        event,
        MeetingFailure.invalidMeeting,
        recipientOutcomes,
      );
    } on MeetingSchedulingInvalidResponseException {
      _emitFailure(
        emit,
        event,
        MeetingFailure.invalidResponse,
        recipientOutcomes,
      );
    }
  }

  int? _deltaAccountIdForSend(MeetingSendRequested event) {
    if (event case MeetingInvitationSendRequested(:final draft)) {
      return draft.deltaAccountId;
    }
    final String? meetingKey = event.targetMeetingKey;
    if (meetingKey == null) {
      return null;
    }
    return state.meetingForKey(meetingKey)?.key.deltaAccountId;
  }

  Future<
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
  >
  _performSend(MeetingSendRequested event) async {
    return switch (event) {
      MeetingInvitationSendRequested() => await _schedulingService.sendRequest(
        draft: event.draft,
        visibleGuests: event.visibleGuests,
        sendRecipients: event.sendRecipients,
        subject: event.subject,
        body: event.body,
        removedGuestSubject: event.removedGuestSubject,
        removedGuestBody: event.removedGuestBody,
        currentMeeting: event.existingMeetingKey == null
            ? null
            : state.meetingForKey(event.existingMeetingKey!),
        existingMeetingKey: event.existingMeetingKey,
        htmlBody: event.htmlBody,
      ),
      MeetingUpdateSendRequested() => await _schedulingService.sendUpdate(
        meeting: _meetingForSend(event.meetingKey),
        draft: event.draft,
        visibleGuests: event.visibleGuests,
        sendRecipients: event.sendRecipients,
        subject: event.subject,
        body: event.body,
        removedGuestSubject: event.removedGuestSubject,
        removedGuestBody: event.removedGuestBody,
        htmlBody: event.htmlBody,
      ),
      MeetingRescheduleSendRequested() => await _schedulingService.reschedule(
        meeting: _meetingForSend(event.meetingKey),
        currentStart: event.currentStart,
        currentEnd: event.currentEnd,
        currentSequence: event.currentSequence,
        newStart: event.newStart,
        newEnd: event.newEnd,
        visibleRecipients: event.visibleRecipients,
        sendRecipients: event.sendRecipients,
        subject: event.subject,
        body: event.body,
      ),
      MeetingResponseSendRequested() => await _schedulingService.respond(
        meeting: _meetingForSend(event.meetingKey),
        status: event.status,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      ),
      MeetingCancellationSendRequested() => await _schedulingService.cancel(
        meeting: _meetingForSend(event.meetingKey),
        visibleRecipients: event.visibleRecipients,
        sendRecipients: event.sendRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      ),
    };
  }

  MeetingDetails _meetingForSend(String meetingKey) {
    final MeetingDetails? meeting = state.meetingForKey(meetingKey);
    if (meeting == null) {
      throw const MeetingSchedulingNotFoundException();
    }
    return meeting;
  }

  void _emitResult(
    Emitter<MeetingState> emit,
    MeetingSendRequested event,
    ({
      String meetingKey,
      Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
      bool localPersistenceFailed,
    })
    result, {
    required ReminderPreferences? initialReminders,
    required Map<ComposerRecipientKey, SendRecipientOutcome>
    retainedRecipientOutcomes,
  }) {
    final ComposerSendProgress sendProgress = ComposerSendProgress(
      event.selectedRecipients.map((recipient) => recipient.recipientKey),
    );
    sendProgress
      ..applyOutcomes(result.recipientOutcomes)
      ..markMissingAs(
        event.selectedRecipients.map((recipient) => recipient.recipientKey),
        SendRecipientOutcome.failed,
      );
    final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        <ComposerRecipientKey, SendRecipientOutcome>{
          ...retainedRecipientOutcomes,
          ...sendProgress.outcomes,
        };
    final bool hasFailures = !sendProgress.allCompleted;
    if (initialReminders != null &&
        (state.meetingForKey(result.meetingKey) != null ||
            sendProgress.outcomes.values.any(
              (outcome) => outcome != SendRecipientOutcome.notAttempted,
            ))) {
      emit(
        state.copyWith(
          pendingReminderPreferences: Map.unmodifiable({
            ...state.pendingReminderPreferences,
            result.meetingKey: initialReminders,
          }),
        ),
      );
    }
    final MeetingActionState action = MeetingActionState(
      kind: event.actionKind,
      status: hasFailures
          ? MeetingActionStatus.failure
          : MeetingActionStatus.success,
      meetingKey: result.meetingKey,
      responseStatus: event.attendeeResponse,
      reviewedResponseRequest: event is MeetingResponseSendRequested
          ? event.reviewedRequest
          : null,
      responseBeforeSendId: state
          .actionFor(event.actionKey)
          ?.responseBeforeSendId,
      failure: hasFailures ? MeetingFailure.sendFailed : null,
      localPersistenceFailed: result.localPersistenceFailed,
      recipientOutcomes: recipientOutcomes,
    );
    _emitAction(emit, event.actionKey, action);
  }

  MeetingReviewResult reviewOrganizerRequest(MeetingSendRequested submission) {
    final (draft, guests) = switch (submission) {
      MeetingInvitationSendRequested(:final draft, :final visibleGuests) ||
      MeetingUpdateSendRequested(
        :final draft,
        :final visibleGuests,
      ) => (draft, visibleGuests),
      _ => throw ArgumentError('Only organizer edits require this review'),
    };
    try {
      final String? meetingKey = submission.targetMeetingKey;
      final outcomes = _retainedRecipientOutcomes(submission);
      final review = _schedulingService.reviewOrganizerRequest(
        draft: draft,
        visibleGuests: guests,
        meeting: submission is MeetingInvitationSendRequested
            ? meetingKey == null
                  ? null
                  : state.meetingForKey(meetingKey)
            : _meetingForSend(meetingKey!),
        previousOutcomes: outcomes,
      );
      return MeetingReviewReady(review: review, recipientOutcomes: outcomes);
    } on MeetingSchedulingNotFoundException {
      return const MeetingReviewFailed(MeetingFailure.notFound);
    } on MeetingSchedulingInvalidRecipientsException {
      return const MeetingReviewFailed(MeetingFailure.invalidRecipients);
    } on MeetingSchedulingPayloadTooLargeException {
      return const MeetingReviewFailed(MeetingFailure.invitationTooLarge);
    } on MeetingSchedulingInvalidModelException {
      return const MeetingReviewFailed(MeetingFailure.invalidMeeting);
    }
  }

  Future<void> _saveAvailableReminderPreferences(
    Emitter<MeetingState> emit,
  ) async {
    final pending = Map<String, ReminderPreferences>.from(
      state.pendingReminderPreferences,
    );
    final edits = <MeetingReminderPreferencesChanged>[];
    for (final entry in state.pendingReminderPreferences.entries) {
      if (state.meetingForKey(entry.key) == null) continue;
      pending.remove(entry.key);
      edits.add(
        MeetingReminderPreferencesChanged(
          meetingKey: entry.key,
          reminders: entry.value,
        ),
      );
    }
    if (edits.isEmpty) return;
    emit(state.copyWith(pendingReminderPreferences: Map.unmodifiable(pending)));
    await Future.wait([
      for (final edit in edits) _saveReminderPreferences(edit, emit),
    ]);
  }

  Future<void> _saveAttendance(
    MeetingAttendanceChanged event,
    Emitter<MeetingState> emit,
  ) async {
    void update(MeetingActionStatus status) => emit(
      state.copyWith(
        actionsByKey: {
          ...state.actionsByKey,
          event.meetingKey: MeetingActionState(
            kind: MeetingActionKind.attendance,
            status: status,
            meetingKey: event.meetingKey,
            responseStatus: event.status,
            failure: status.isFailure
                ? MeetingFailure.attendanceSaveFailed
                : null,
          ),
        },
      ),
    );
    update(MeetingActionStatus.sending);
    var status = MeetingActionStatus.failure;
    try {
      final meeting = _meetingForSend(event.meetingKey);
      if (meeting.hasEndedAt(_now(), zone: _displayTimeZone)) return;
      await _schedulingService.saveAttendance(
        meeting: meeting,
        status: event.status,
      );
      status = MeetingActionStatus.success;
    } on FileSystemException {
    } on MeetingAttendanceSaveException {
    } on MeetingSchedulingException {
    } finally {
      if (!emit.isDone) update(status);
    }
  }

  Future<void> _saveReminderPreferences(
    MeetingReminderPreferencesChanged event,
    Emitter<MeetingState> emit,
  ) async {
    emit(
      state.copyWith(
        pendingReminderSaves: {
          ...state.pendingReminderSaves,
          event.actionKey:
              (state.pendingReminderSaves[event.actionKey] ?? 0) + 1,
        },
        actionsByKey: {
          ...state.actionsByKey,
          event.actionKey: MeetingActionState(
            kind: MeetingActionKind.reminders,
            status: MeetingActionStatus.sending,
            meetingKey: event.meetingKey,
            reminders: event.reminders,
          ),
        },
      ),
    );
    var status = MeetingActionStatus.failure;
    try {
      await _reminderWrites.run(() async {
        final meeting = _meetingForSend(event.meetingKey);
        if (meeting.hasEndedAt(_now(), zone: _displayTimeZone)) return;
        await _schedulingService.setReminderPreferences(
          meeting: meeting,
          reminders: event.reminders,
        );
        status = MeetingActionStatus.success;
      });
    } on MeetingSchedulingNotFoundException {
    } on FileSystemException {
    } finally {
      final remaining = state.pendingReminderSaves[event.actionKey]! - 1;
      emit(
        state.copyWith(
          pendingReminderSaves: {
            for (final entry in state.pendingReminderSaves.entries)
              if (entry.key != event.actionKey) entry.key: entry.value,
            if (remaining > 0) event.actionKey: remaining,
          },
          actionsByKey: {
            ...state.actionsByKey,
            if (remaining == 0)
              event.actionKey: MeetingActionState(
                kind: MeetingActionKind.reminders,
                status: status,
                meetingKey: event.meetingKey,
                reminders: event.reminders,
                failure: status.isFailure
                    ? MeetingFailure.reminderSaveFailed
                    : null,
              ),
          },
        ),
      );
    }
  }

  void _emitFailure(
    Emitter<MeetingState> emit,
    MeetingSendRequested event,
    MeetingFailure failure,
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
  ) {
    _emitAction(
      emit,
      event.actionKey,
      MeetingActionState(
        kind: event.actionKind,
        status: MeetingActionStatus.failure,
        meetingKey: event.targetMeetingKey,
        responseStatus: event.attendeeResponse,
        reviewedResponseRequest: event is MeetingResponseSendRequested
            ? event.reviewedRequest
            : null,
        responseBeforeSendId: state
            .actionFor(event.actionKey)
            ?.responseBeforeSendId,
        rejectedResponseAttemptId:
            failure == MeetingFailure.reviewOutdated &&
                event is MeetingResponseSendRequested
            ? event.attemptId
            : null,
        failure: failure,
        recipientOutcomes: recipientOutcomes,
      ),
    );
  }

  Map<ComposerRecipientKey, SendRecipientOutcome> _recipientOutcomesForSending(
    MeetingSendRequested event,
  ) {
    final Map<ComposerRecipientKey, SendRecipientOutcome> outcomes =
        <ComposerRecipientKey, SendRecipientOutcome>{
          ..._retainedRecipientOutcomes(event),
        };
    for (final EmailRecipientIntent recipient in event.selectedRecipients) {
      outcomes.putIfAbsent(
        recipient.recipientKey,
        () => SendRecipientOutcome.notAttempted,
      );
    }
    return Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable(
      outcomes,
    );
  }

  Map<ComposerRecipientKey, SendRecipientOutcome> _retainedRecipientOutcomes(
    MeetingSendRequested event,
  ) {
    final MeetingActionState? previous = state.actionFor(event.actionKey);
    if (previous == null ||
        previous.kind != event.actionKind ||
        previous.responseStatus != event.attendeeResponse) {
      return const <ComposerRecipientKey, SendRecipientOutcome>{};
    }
    if (event is MeetingResponseSendRequested &&
        !previous.isForResponseRequest(event.reviewedRequest)) {
      return const <ComposerRecipientKey, SendRecipientOutcome>{};
    }
    return previous.recipientOutcomes;
  }

  void _emitAction(
    Emitter<MeetingState> emit,
    String actionKey,
    MeetingActionState action,
  ) {
    emit(
      state.copyWith(
        actionsByKey: <String, MeetingActionState>{
          ...state.actionsByKey,
          actionKey: action,
        },
      ),
    );
  }

  @override
  Future<void> close() async {
    _classificationTimer?.cancel();
    try {
      await super.close();
      await _reminderWrites.pending;
    } finally {
      _classificationTimer?.cancel();
    }
  }
}
