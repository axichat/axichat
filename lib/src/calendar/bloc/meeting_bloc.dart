// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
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
  }) : _schedulingService = schedulingService,
       _now = now ?? DateTime.timestamp,
       super(MeetingState(schedulingEnabled: schedulingEnabled)) {
    on<MeetingStarted>(_onStarted);
    on<MeetingConfigurationChanged>(_onConfigurationChanged);
    on<_MeetingPageUpdated>(_onMeetingPageUpdated);
    on<_MeetingClassificationBoundaryReached>(_onClassificationBoundaryReached);
    on<MeetingSendRequested>(_onSendRequested, transformer: sequential());
  }

  final MeetingSchedulingService _schedulingService;
  final DateTime Function() _now;
  StreamSubscription<List<MeetingDetails>>? _meetingPageSubscription;
  Timer? _classificationTimer;
  List<MeetingDetails> _meetingPage = const <MeetingDetails>[];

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
    await _schedulingService.start();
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
    final requests = <MeetingDetails>[];
    final upcoming = <MeetingDetails>[];
    final history = <MeetingDetails>[];
    final now = _now();
    DateTime? nextBoundary;
    for (final meeting in _meetingPage) {
      if (_isMeetingHistory(meeting, now)) {
        history.add(meeting);
      } else if (meeting.meeting.role.canRespond &&
          meeting.meeting.lifecycle == MeetingLifecycle.needsAction) {
        requests.add(meeting);
      } else {
        upcoming.add(meeting);
      }
      final boundary = _historyBoundary(meeting);
      if (boundary != null && boundary.isAfter(now)) {
        if (nextBoundary == null || boundary.isBefore(nextBoundary)) {
          nextBoundary = boundary;
        }
      }
    }
    requests.sort(_compareMeetingStartAscending);
    upcoming.sort(_compareMeetingStartAscending);
    history.sort(_compareMeetingStartDescending);
    emit(
      state.copyWith(
        startup: MeetingStartup.ready,
        requests: List<MeetingDetails>.unmodifiable(requests),
        upcoming: List<MeetingDetails>.unmodifiable(upcoming),
        history: List<MeetingDetails>.unmodifiable(history),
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
    final lifecycle = details.meeting.lifecycle;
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
  ) {
    final firstStart = first.start;
    final secondStart = second.start;
    if (firstStart == null) {
      return secondStart == null ? 0 : 1;
    }
    if (secondStart == null) {
      return -1;
    }
    return firstStart.compareTo(secondStart);
  }

  int _compareMeetingStartDescending(
    MeetingDetails first,
    MeetingDetails second,
  ) => -_compareMeetingStartAscending(first, second);

  Future<void> _onSendRequested(
    MeetingSendRequested event,
    Emitter<MeetingState> emit,
  ) {
    return switch (event) {
      MeetingInvitationSendRequested() => _onInvitationSendRequested(
        event,
        emit,
      ),
      MeetingUpdateSendRequested() => _onUpdateSendRequested(event, emit),
      MeetingRescheduleSendRequested() => _onRescheduleSendRequested(
        event,
        emit,
      ),
      MeetingResponseSendRequested() => _onResponseSendRequested(event, emit),
      MeetingCancellationSendRequested() => _onCancellationSendRequested(
        event,
        emit,
      ),
    };
  }

  Future<void> _onInvitationSendRequested(
    MeetingInvitationSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (_rejectDisabledScheduling(emit, kind: MeetingActionKind.invitation)) {
      return;
    }
    _emitSending(
      emit,
      kind: MeetingActionKind.invitation,
      visibleRecipients: event.visibleRecipients,
    );
    try {
      final result = await _schedulingService.sendRequest(
        model: event.model,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        convertedTask: event.convertedTask,
        convertedDayEvent: event.convertedDayEvent,
        existingMeetingKey: event.existingMeetingKey,
        htmlBody: event.htmlBody,
      );
      _emitReport(
        emit,
        kind: MeetingActionKind.invitation,
        meetingKey: result.meetingKey,
        visibleRecipients: event.visibleRecipients,
        report: result.report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(emit, MeetingActionKind.invitation, MeetingFailure.notFound);
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        MeetingActionKind.invitation,
        MeetingFailure.invalidRecipients,
      );
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(
        emit,
        MeetingActionKind.invitation,
        MeetingFailure.invalidMeeting,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        MeetingActionKind.invitation,
        MeetingFailure.sendFailed,
      );
    }
  }

  Future<void> _onUpdateSendRequested(
    MeetingUpdateSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (_rejectDisabledScheduling(
      emit,
      kind: MeetingActionKind.update,
      meetingKey: event.meetingKey,
    )) {
      return;
    }
    final visibleRecipients = <EmailRecipientIntent>[
      ...event.visibleRecipients,
      ...event.visibleRemovedRecipients,
    ];
    _emitSending(
      emit,
      kind: MeetingActionKind.update,
      meetingKey: event.meetingKey,
      visibleRecipients: visibleRecipients,
    );
    try {
      final result = await _schedulingService.sendUpdate(
        meetingKey: event.meetingKey,
        model: event.model,
        visibleRecipients: event.visibleRecipients,
        visibleRemovedRecipients: event.visibleRemovedRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      );
      _emitReport(
        emit,
        kind: MeetingActionKind.update,
        meetingKey: result.meetingKey,
        visibleRecipients: visibleRecipients,
        report: result.report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.invalidMeeting,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.sendFailed,
        meetingKey: event.meetingKey,
      );
    }
  }

  Future<void> _onRescheduleSendRequested(
    MeetingRescheduleSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (_rejectDisabledScheduling(
      emit,
      kind: MeetingActionKind.update,
      meetingKey: event.meetingKey,
    )) {
      return;
    }
    _emitSending(
      emit,
      kind: MeetingActionKind.update,
      meetingKey: event.meetingKey,
      visibleRecipients: event.visibleRecipients,
    );
    try {
      final result = await _schedulingService.reschedule(
        meetingKey: event.meetingKey,
        currentStart: event.currentStart,
        currentEnd: event.currentEnd,
        newStart: event.newStart,
        newEnd: event.newEnd,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
      );
      _emitReport(
        emit,
        kind: MeetingActionKind.update,
        meetingKey: result.meetingKey,
        visibleRecipients: event.visibleRecipients,
        report: result.report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.invalidMeeting,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        MeetingActionKind.update,
        MeetingFailure.sendFailed,
        meetingKey: event.meetingKey,
      );
    }
  }

  Future<void> _onResponseSendRequested(
    MeetingResponseSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (_rejectDisabledScheduling(
      emit,
      kind: MeetingActionKind.response,
      meetingKey: event.meetingKey,
      responseStatus: event.status,
    )) {
      return;
    }
    _emitSending(
      emit,
      kind: MeetingActionKind.response,
      meetingKey: event.meetingKey,
      responseStatus: event.status,
      visibleRecipients: event.visibleRecipients,
    );
    try {
      final report = await _schedulingService.respond(
        meetingKey: event.meetingKey,
        status: event.status,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      );
      _emitReport(
        emit,
        kind: MeetingActionKind.response,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
        visibleRecipients: event.visibleRecipients,
        report: report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        MeetingActionKind.response,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        MeetingActionKind.response,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    } on MeetingSchedulingInvalidResponseException {
      _emitFailure(
        emit,
        MeetingActionKind.response,
        MeetingFailure.invalidResponse,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        MeetingActionKind.response,
        MeetingFailure.sendFailed,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    }
  }

  Future<void> _onCancellationSendRequested(
    MeetingCancellationSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (_rejectDisabledScheduling(
      emit,
      kind: MeetingActionKind.cancellation,
      meetingKey: event.meetingKey,
    )) {
      return;
    }
    _emitSending(
      emit,
      kind: MeetingActionKind.cancellation,
      meetingKey: event.meetingKey,
      visibleRecipients: event.visibleRecipients,
    );
    try {
      final report = await _schedulingService.cancel(
        meetingKey: event.meetingKey,
        visibleRecipients: event.visibleRecipients,
        subject: event.subject,
        body: event.body,
        htmlBody: event.htmlBody,
      );
      _emitReport(
        emit,
        kind: MeetingActionKind.cancellation,
        meetingKey: event.meetingKey,
        visibleRecipients: event.visibleRecipients,
        report: report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        MeetingActionKind.cancellation,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        MeetingActionKind.cancellation,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        MeetingActionKind.cancellation,
        MeetingFailure.sendFailed,
        meetingKey: event.meetingKey,
      );
    }
  }

  void _emitSending(
    Emitter<MeetingState> emit, {
    required MeetingActionKind kind,
    required List<EmailRecipientIntent> visibleRecipients,
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) {
    emit(
      state.copyWith(
        action: MeetingActionState(
          kind: kind,
          status: MeetingActionStatus.sending,
          meetingKey: meetingKey,
          responseStatus: responseStatus,
          recipientStates: <String, FanOutRecipientState>{
            for (final recipient in visibleRecipients)
              normalizedAddressKeyOrEmpty(recipient.address):
                  FanOutRecipientState.sending,
          },
        ),
      ),
    );
  }

  bool _rejectDisabledScheduling(
    Emitter<MeetingState> emit, {
    required MeetingActionKind kind,
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) {
    if (state.schedulingEnabled) {
      return false;
    }
    _emitFailure(
      emit,
      kind,
      MeetingFailure.sendFailed,
      meetingKey: meetingKey,
      responseStatus: responseStatus,
    );
    return true;
  }

  void _emitReport(
    Emitter<MeetingState> emit, {
    required MeetingActionKind kind,
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required FanOutSendReport report,
    CalendarParticipantStatus? responseStatus,
  }) {
    emit(
      state.copyWith(
        action: MeetingActionState(
          kind: kind,
          status: report.hasFailures
              ? MeetingActionStatus.failure
              : MeetingActionStatus.success,
          meetingKey: meetingKey,
          responseStatus: responseStatus,
          failure: report.hasFailures ? MeetingFailure.sendFailed : null,
          recipientStates: <String, FanOutRecipientState>{
            for (final recipient in visibleRecipients)
              normalizedAddressKeyOrEmpty(recipient.address):
                  report.statuses
                      .where(
                        (status) =>
                            status.recipientKey == recipient.recipientKey,
                      )
                      .firstOrNull
                      ?.state ??
                  (report.hasFailures
                      ? FanOutRecipientState.queued
                      : FanOutRecipientState.sent),
          },
        ),
      ),
    );
  }

  void _emitFailure(
    Emitter<MeetingState> emit,
    MeetingActionKind kind,
    MeetingFailure failure, {
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) {
    emit(
      state.copyWith(
        action: MeetingActionState(
          kind: kind,
          status: MeetingActionStatus.failure,
          meetingKey: meetingKey,
          responseStatus: responseStatus,
          failure: failure,
        ),
      ),
    );
  }

  @override
  Future<void> close() async {
    _classificationTimer?.cancel();
    await _meetingPageSubscription?.cancel();
    return super.close();
  }
}
