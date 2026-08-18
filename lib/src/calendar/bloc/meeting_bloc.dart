// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/event_transform.dart';
import 'package:axichat/src/email/models/fan_out_recipient_status.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'meeting_event.dart';
part 'meeting_state.dart';

final class MeetingBloc extends Bloc<MeetingEvent, MeetingState> {
  MeetingBloc({
    required MeetingSchedulingService schedulingService,
    required bool schedulingEnabled,
    DateTime Function()? now,
  }) : _schedulingService = schedulingService,
       _now = now ?? DateTime.timestamp,
       super(MeetingState(schedulingEnabled: schedulingEnabled)) {
    on<MeetingStarted>(_onStarted);
    on<MeetingConfigurationChanged>(_onConfigurationChanged);
    on<_MeetingPageUpdated>(_onMeetingPageUpdated);
    on<_MeetingSourceDetailsUpdated>(_onMeetingSourceDetailsUpdated);
    on<_MeetingClassificationBoundaryReached>(_onClassificationBoundaryReached);
    on<MeetingActionAcknowledged>(_onActionAcknowledged);
    on<MeetingSendRequested>(
      _onSendRequested,
      transformer: dedupeConcurrentBy(
        (MeetingSendRequested event) => event.operationKey,
      ),
    );
  }

  final MeetingSchedulingService _schedulingService;
  final DateTime Function() _now;
  StreamSubscription<List<MeetingDetails>>? _meetingPageSubscription;
  StreamSubscription<List<MeetingDetails>>? _meetingSourceSubscription;
  Timer? _classificationTimer;
  List<MeetingDetails>? _meetingPage;
  List<MeetingDetails> _sourceDetails = const <MeetingDetails>[];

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
    _meetingPageSubscription = _schedulingService
        .watchMeetingPageDetails()
        .listen((meetings) => add(_MeetingPageUpdated(meetings)));
    _meetingSourceSubscription = _schedulingService
        .watchMeetingSourceDetails()
        .listen((meetings) => add(_MeetingSourceDetailsUpdated(meetings)));
    await _schedulingService.start();
  }

  void _onMeetingSourceDetailsUpdated(
    _MeetingSourceDetailsUpdated event,
    Emitter<MeetingState> emit,
  ) {
    _sourceDetails = List<MeetingDetails>.unmodifiable(event.meetings);
    if (_meetingPage != null) {
      _emitMeetingPage(emit);
    }
  }

  void _onMeetingPageUpdated(
    _MeetingPageUpdated event,
    Emitter<MeetingState> emit,
  ) {
    _meetingPage = List<MeetingDetails>.unmodifiable(event.meetings);
    _emitMeetingPage(emit);
  }

  void _onClassificationBoundaryReached(
    _MeetingClassificationBoundaryReached event,
    Emitter<MeetingState> emit,
  ) {
    _emitMeetingPage(emit);
  }

  void _emitMeetingPage(Emitter<MeetingState> emit) {
    final List<MeetingDetails> meetingPage =
        _meetingPage ?? const <MeetingDetails>[];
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
      } else if (meeting.record.role.canRespond &&
          meeting.record.lifecycle == MeetingLifecycle.needsAction) {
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
        presentationStarts[meeting.record.key.value] = presentationStart;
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
    final List<MeetingDetails> orderedMeetings = <MeetingDetails>[
      ...requests,
      ...upcoming,
      ...history,
    ];
    final Map<String, int> meetingOrder = <String, int>{
      for (final MapEntry<int, MeetingDetails> entry
          in orderedMeetings.asMap().entries)
        entry.value.record.key.value: entry.key,
    };
    final Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>
    sourceMeetings =
        <({int deltaAccountId, String stanzaId}), List<MeetingDetails>>{};
    for (final MeetingDetails meeting in _sourceDetails) {
      final String? stanzaId = meeting.sourceMessage?.sourceStanzaId;
      if (stanzaId == null ||
          !meeting.sourceMessage!.disposition.appearsInChat ||
          !meetingOrder.containsKey(meeting.record.key.value)) {
        continue;
      }
      sourceMeetings
          .putIfAbsent((
            deltaAccountId: meeting.record.key.deltaAccountId,
            stanzaId: stanzaId,
          ), () => <MeetingDetails>[])
          .add(meeting);
    }
    for (final List<MeetingDetails> sourceEntries in sourceMeetings.values) {
      sourceEntries.sort((first, second) {
        final int meetingComparison = meetingOrder[first.record.key.value]!
            .compareTo(meetingOrder[second.record.key.value]!);
        return meetingComparison != 0
            ? meetingComparison
            : second.sourceMessage!.receivedAt.compareTo(
                first.sourceMessage!.receivedAt,
              );
      });
    }
    emit(
      state.copyWith(
        startup: MeetingStartup.ready,
        requests: List<MeetingDetails>.unmodifiable(requests),
        upcoming: List<MeetingDetails>.unmodifiable(upcoming),
        history: List<MeetingDetails>.unmodifiable(history),
        presentationStarts: Map<String, DateTime>.unmodifiable(
          presentationStarts,
        ),
        sourceMeetings:
            <({int deltaAccountId, String stanzaId}), List<MeetingDetails>>{
              for (final entry in sourceMeetings.entries)
                entry.key: List<MeetingDetails>.unmodifiable(entry.value),
            },
      ),
    );
    _classificationTimer?.cancel();
    _classificationTimer = nextBoundary == null
        ? null
        : Timer(
            nextBoundary.difference(now),
            () => add(const _MeetingClassificationBoundaryReached()),
          );
  }

  bool _isMeetingHistory(MeetingDetails details, DateTime now) {
    final lifecycle = details.record.lifecycle;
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
    final firstStart = presentationStarts[first.record.key.value];
    final secondStart = presentationStarts[second.record.key.value];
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
    if (!state.actionsByKey.containsKey(event.operationKey)) {
      return;
    }
    final Map<String, MeetingActionState> actions =
        Map<String, MeetingActionState>.from(state.actionsByKey)
          ..remove(event.operationKey);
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
    _emitAction(
      emit,
      event.operationKey,
      MeetingActionState(
        operationKey: event.operationKey,
        kind: event.actionKind,
        status: MeetingActionStatus.sending,
        meetingKey: event.targetMeetingKey,
        responseStatus: event.attendeeResponse,
        recipientStates: <String, FanOutRecipientState>{
          for (final EmailRecipientIntent recipient in event.actionRecipients)
            normalizedAddressKeyOrEmpty(recipient.address):
                FanOutRecipientState.sending,
        },
      ),
    );
    try {
      final ({String meetingKey, FanOutSendReport report}) result =
          await _performSend(event);
      _emitReport(emit, event, result);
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

  Future<({String meetingKey, FanOutSendReport report})> _performSend(
    MeetingSendRequested event,
  ) async {
    return switch (event) {
      MeetingInvitationSendRequested() => await _schedulingService.sendRequest(
        draft: event.draft,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        sourceTask: event.sourceTask,
        sourceDayEvent: event.sourceDayEvent,
        existingMeetingKey: event.existingMeetingKey,
        htmlBody: event.htmlBody,
      ),
      MeetingUpdateSendRequested() => await _schedulingService.sendUpdate(
        meetingKey: event.meetingKey,
        draft: event.draft,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      ),
      MeetingRescheduleSendRequested() => await _schedulingService.reschedule(
        meetingKey: event.meetingKey,
        currentStart: event.currentStart,
        currentEnd: event.currentEnd,
        newStart: event.newStart,
        newEnd: event.newEnd,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
      ),
      MeetingResponseSendRequested() => (
        meetingKey: event.meetingKey,
        report: await _schedulingService.respond(
          meetingKey: event.meetingKey,
          status: event.status,
          visibleRecipients: event.visibleRecipients,
          subject: event.subject,
          body: event.body,
          htmlBody: event.htmlBody,
        ),
      ),
      MeetingCancellationSendRequested() => (
        meetingKey: event.meetingKey,
        report: await _schedulingService.cancel(
          meetingKey: event.meetingKey,
          visibleRecipients: event.visibleRecipients,
          subject: event.subject,
          body: event.body,
          htmlBody: event.htmlBody,
        ),
      ),
      MeetingRetrySendRequested() => await _schedulingService.retry(
        meetingKey: event.meetingKey,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      ),
    };
  }

  void _emitReport(
    Emitter<MeetingState> emit,
    MeetingSendRequested event,
    ({String meetingKey, FanOutSendReport report}) result,
  ) {
    _emitAction(
      emit,
      event.operationKey,
      MeetingActionState(
        operationKey: event.operationKey,
        kind: event.actionKind,
        status: result.report.hasFailures
            ? MeetingActionStatus.failure
            : MeetingActionStatus.success,
        meetingKey: result.meetingKey,
        responseStatus: event.attendeeResponse,
        failure: result.report.hasFailures ? MeetingFailure.sendFailed : null,
        recipientStates: <String, FanOutRecipientState>{
          for (final EmailRecipientIntent recipient in event.actionRecipients)
            normalizedAddressKeyOrEmpty(recipient.address):
                result.report.statuses
                    .where(
                      (FanOutRecipientStatus status) =>
                          status.recipientKey == recipient.recipientKey,
                    )
                    .firstOrNull
                    ?.state ??
                (result.report.hasFailures
                    ? FanOutRecipientState.queued
                    : FanOutRecipientState.sent),
        },
      ),
    );
  }

  void _emitFailure(
    Emitter<MeetingState> emit,
    MeetingSendRequested event,
    MeetingFailure failure,
  ) {
    _emitAction(
      emit,
      event.operationKey,
      MeetingActionState(
        operationKey: event.operationKey,
        kind: event.actionKind,
        status: MeetingActionStatus.failure,
        meetingKey: event.targetMeetingKey,
        responseStatus: event.attendeeResponse,
        failure: failure,
      ),
    );
  }

  void _emitAction(
    Emitter<MeetingState> emit,
    String operationKey,
    MeetingActionState action,
  ) {
    emit(
      state.copyWith(
        actionsByKey: <String, MeetingActionState>{
          ...state.actionsByKey,
          operationKey: action,
        },
      ),
    );
  }

  @override
  Future<void> close() async {
    _classificationTimer?.cancel();
    await _meetingPageSubscription?.cancel();
    await _meetingSourceSubscription?.cancel();
    return super.close();
  }
}
