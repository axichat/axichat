// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/event_transform.dart';
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';

part 'meeting_event.dart';
part 'meeting_state.dart';

final class MeetingBloc extends Bloc<MeetingEvent, MeetingState> {
  MeetingBloc({
    required MeetingSchedulingService schedulingService,
    required bool schedulingEnabled,
    DateTime Function()? now,
    Timer Function(Duration duration, void Function() callback)?
    classificationTimerBuilder,
  }) : _schedulingService = schedulingService,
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
    on<MeetingActionAcknowledged>(_onActionAcknowledged);
    on<MeetingSendRequested>(
      _onSendRequested,
      transformer: dedupeConcurrentBy(
        (MeetingSendRequested event) => event.actionKey,
      ),
    );
  }

  final MeetingSchedulingService _schedulingService;
  final DateTime Function() _now;
  final Timer Function(Duration duration, void Function() callback)
  _classificationTimerBuilder;
  Timer? _classificationTimer;

  void _onConfigurationChanged(
    MeetingConfigurationChanged event,
    Emitter<MeetingState> emit,
  ) {
    if (state.schedulingEnabled == event.schedulingEnabled) {
      return;
    }
    emit(state.copyWith(schedulingEnabled: event.schedulingEnabled));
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
    await emit.forEach<List<MeetingDetails>>(
      _schedulingService.meetingDetailsStream,
      onData: (meetings) {
        final List<MeetingDetails> visibleMeetings = meetings
            .where((meeting) => meeting.lifecycle != MeetingLifecycle.invalid)
            .toList(growable: false);
        return _meetingPageState(
          visibleMeetings,
        ).copyWith(allMeetings: List<MeetingDetails>.unmodifiable(meetings));
      },
    );
  }

  void _onClassificationBoundaryReached(
    _MeetingClassificationBoundaryReached event,
    Emitter<MeetingState> emit,
  ) {
    emit(
      _meetingPageState(<MeetingDetails>[
        ...state.requests,
        ...state.upcoming,
        ...state.history,
      ]),
    );
  }

  MeetingState _meetingPageState(List<MeetingDetails> meetingPage) {
    final requests = <MeetingDetails>[];
    final upcoming = <MeetingDetails>[];
    final history = <MeetingDetails>[];
    final presentationStarts = <String, DateTime>{};
    final now = _now();
    DateTime? nextBoundary;
    for (final meeting in meetingPage) {
      final bool isHistory = _isMeetingHistory(meeting, now);
      if (isHistory) {
        history.add(meeting);
      } else if (meeting.role.canRespond &&
          meeting.lifecycle == MeetingLifecycle.needsAction) {
        requests.add(meeting);
      } else {
        upcoming.add(meeting);
      }
      final MeetingOccurrence? occurrence = isHistory
          ? null
          : meeting.nextOccurrenceAtOrAfter(now);
      final DateTime? presentationStart = isHistory
          ? meeting.historyBoundary ?? meeting.start
          : occurrence?.start ?? meeting.start;
      if (presentationStart != null) {
        presentationStarts[meeting.key.value] = presentationStart;
      }
      final boundary = _historyBoundary(meeting);
      if (boundary != null && boundary.isAfter(now)) {
        if (nextBoundary == null || boundary.isBefore(nextBoundary)) {
          nextBoundary = boundary;
        }
      }
      final DateTime? occurrenceBoundary = occurrence == null
          ? null
          : occurrence.isAllDay
          ? DateTime(
              occurrence.end.year,
              occurrence.end.month,
              occurrence.end.day,
            ).add(const Duration(days: 1))
          : occurrence.end;
      if (occurrenceBoundary != null && occurrenceBoundary.isAfter(now)) {
        if (nextBoundary == null || occurrenceBoundary.isBefore(nextBoundary)) {
          nextBoundary = occurrenceBoundary;
        }
      }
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
          -_compareMeetingStartAscending(first, second, presentationStarts),
    );
    _classificationTimer?.cancel();
    _classificationTimer = nextBoundary == null
        ? null
        : _classificationTimerBuilder(
            nextBoundary.difference(now),
            () => add(const _MeetingClassificationBoundaryReached()),
          );
    return state.copyWith(
      startup: MeetingStartup.ready,
      requests: List<MeetingDetails>.unmodifiable(requests),
      upcoming: List<MeetingDetails>.unmodifiable(upcoming),
      history: List<MeetingDetails>.unmodifiable(history),
      presentationStarts: Map<String, DateTime>.unmodifiable(
        presentationStarts,
      ),
    );
  }

  bool _isMeetingHistory(MeetingDetails details, DateTime now) {
    final lifecycle = details.lifecycle;
    if (lifecycle == MeetingLifecycle.cancelled ||
        lifecycle == MeetingLifecycle.declined ||
        lifecycle == MeetingLifecycle.invalid) {
      return true;
    }
    final boundary = _historyBoundary(details);
    return boundary != null && !boundary.isAfter(now);
  }

  DateTime? _historyBoundary(MeetingDetails details) {
    return details.historyBoundary;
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

  void _onActionAcknowledged(
    MeetingActionAcknowledged event,
    Emitter<MeetingState> emit,
  ) {
    if (!state.actionsByKey.containsKey(event.actionKey)) {
      return;
    }
    final Map<String, MeetingActionState> actions =
        Map<String, MeetingActionState>.from(state.actionsByKey)
          ..remove(event.actionKey);
    emit(state.copyWith(actionsByKey: actions));
  }

  Future<void> _onSendRequested(
    MeetingSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (!state.schedulingEnabled) {
      _emitFailure(emit, event, MeetingFailure.sendFailed);
      return;
    }
    final int? deltaAccountId = _deltaAccountIdForSend(event);
    if (deltaAccountId != null && !state.canSendFromAccount(deltaAccountId)) {
      _emitFailure(emit, event, MeetingFailure.sendFailed);
      return;
    }
    _emitAction(
      emit,
      event.actionKey,
      MeetingActionState(
        kind: event.actionKind,
        status: MeetingActionStatus.sending,
        meetingKey: event.targetMeetingKey,
        responseStatus: event.attendeeResponse,
        recipientOutcomes: _recipientOutcomesForSending(event),
      ),
    );
    try {
      final result = await _performSend(event);
      _emitResult(emit, event, result);
    } on MeetingSchedulingNotFoundException {
      _emitFailure(emit, event, MeetingFailure.notFound);
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(emit, event, MeetingFailure.invalidRecipients);
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(emit, event, MeetingFailure.invalidMeeting);
    } on MeetingSchedulingInvalidResponseException {
      _emitFailure(emit, event, MeetingFailure.invalidResponse);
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
    })
    result,
  ) {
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
          ..._retainedRecipientOutcomes(event),
          ...sendProgress.outcomes,
        };
    final bool hasFailures = !sendProgress.allCompleted;
    final MeetingActionState action = MeetingActionState(
      kind: event.actionKind,
      status: hasFailures
          ? MeetingActionStatus.failure
          : MeetingActionStatus.success,
      meetingKey: result.meetingKey,
      responseStatus: event.attendeeResponse,
      failure: hasFailures ? MeetingFailure.sendFailed : null,
      recipientOutcomes: recipientOutcomes,
    );
    _emitAction(emit, event.actionKey, action);
  }

  void _emitFailure(
    Emitter<MeetingState> emit,
    MeetingSendRequested event,
    MeetingFailure failure, {
    String? meetingKey,
  }) {
    _emitAction(
      emit,
      event.actionKey,
      MeetingActionState(
        kind: event.actionKind,
        status: MeetingActionStatus.failure,
        meetingKey: _failureMeetingKey(
          explicitMeetingKey: meetingKey,
          event: event,
        ),
        responseStatus: event.attendeeResponse,
        failure: failure,
        recipientOutcomes: _recipientOutcomesForSending(event),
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
      outcomes[recipient.recipientKey] = SendRecipientOutcome.notAttempted;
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
    return previous.recipientOutcomes;
  }

  String? _failureMeetingKey({
    required String? explicitMeetingKey,
    required MeetingSendRequested event,
  }) {
    if (explicitMeetingKey != null) {
      return explicitMeetingKey;
    }
    return event.targetMeetingKey;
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
    return super.close();
  }
}
