// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/service/email_service.dart';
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
    on<_MeetingClassificationBoundaryReached>(_onClassificationBoundaryReached);
    on<_MeetingSourcesUpdated>(_onSourcesUpdated);
    on<_MeetingCalendarAttachmentReceived>(_onCalendarAttachmentReceived);
    on<_MeetingEmailReady>(_onEmailReady);
    on<MeetingInvitationSendRequested>(_onInvitationSendRequested);
    on<MeetingUpdateSendRequested>(_onUpdateSendRequested);
    on<MeetingResponseSendRequested>(_onResponseSendRequested);
    on<MeetingCancellationSendRequested>(_onCancellationSendRequested);
    on<MeetingActionAcknowledged>(_onActionAcknowledged);
  }

  final MeetingSchedulingService _schedulingService;
  final DateTime Function() _now;
  StreamSubscription<List<MeetingDetails>>? _meetingPageSubscription;
  StreamSubscription<
    Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>
  >?
  _sourcesSubscription;
  StreamSubscription<EmailCalendarAttachmentMessage>?
  _calendarAttachmentSubscription;
  StreamSubscription<void>? _emailReadySubscription;
  Timer? _classificationTimer;
  List<MeetingDetails> _meetingPage = const <MeetingDetails>[];

  Future<void> _onConfigurationChanged(
    MeetingConfigurationChanged event,
    Emitter<MeetingState> emit,
  ) async {
    if (state.schedulingEnabled == event.schedulingEnabled) {
      return;
    }
    emit(state.copyWith(schedulingEnabled: event.schedulingEnabled));
    if (event.schedulingEnabled && state.startup != MeetingStartup.initial) {
      await _schedulingService.scanHistoricalMessages();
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
    _meetingPageSubscription = _schedulingService
        .watchMeetingPageDetails()
        .listen((meetings) => add(_MeetingPageUpdated(meetings)));
    _sourcesSubscription = _schedulingService.watchMeetingSources().listen(
      (meetings) => add(_MeetingSourcesUpdated(meetings)),
    );
    _calendarAttachmentSubscription = _schedulingService
        .incomingCalendarAttachments
        .listen(
          (attachment) => add(_MeetingCalendarAttachmentReceived(attachment)),
        );
    _emailReadySubscription = _schedulingService.emailReadyTransitions.listen(
      (_) => add(const _MeetingEmailReady()),
    );
    if (state.schedulingEnabled) {
      await _schedulingService.scanHistoricalMessages();
    }
    emit(state.copyWith(startup: MeetingStartup.ready));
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

  void _onSourcesUpdated(
    _MeetingSourcesUpdated event,
    Emitter<MeetingState> emit,
  ) {
    emit(state.copyWith(meetingsBySource: event.meetings));
  }

  Future<void> _onCalendarAttachmentReceived(
    _MeetingCalendarAttachmentReceived event,
    Emitter<MeetingState> emit,
  ) async {
    await _schedulingService.ingestMessage(
      event.attachmentMessage.message,
      event.attachmentMessage.calendarPart,
    );
  }

  Future<void> _onEmailReady(
    _MeetingEmailReady event,
    Emitter<MeetingState> emit,
  ) async {
    if (state.schedulingEnabled) {
      await _schedulingService.scanHistoricalMessages();
    }
  }

  Future<void> _onInvitationSendRequested(
    MeetingInvitationSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
    if (_rejectDisabledScheduling(
      emit,
      actionKey: event.actionKey,
      kind: MeetingActionKind.invitation,
    )) {
      return;
    }
    if (_actionIsSending(event.actionKey)) {
      return;
    }
    _emitSending(
      emit,
      actionKey: event.actionKey,
      kind: MeetingActionKind.invitation,
      visibleRecipients: event.visibleRecipients,
    );
    try {
      final result = await _schedulingService.sendRequest(
        model: event.model,
        visibleRecipients: event.visibleRecipients,
        itemOrigin: event.itemOrigin,
        subject: event.subject,
        body: event.body,
        dormantTask: event.dormantTask,
        existingMeetingKey: event.existingMeetingKey,
        htmlBody: event.htmlBody,
      );
      _emitReport(
        emit,
        actionKey: event.actionKey,
        kind: MeetingActionKind.invitation,
        meetingKey: result.meetingKey,
        visibleRecipients: event.visibleRecipients,
        report: result.report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.invitation,
        MeetingFailure.notFound,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.invitation,
        MeetingFailure.invalidRecipients,
      );
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.invitation,
        MeetingFailure.invalidMeeting,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        event.actionKey,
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
      actionKey: event.actionKey,
      kind: MeetingActionKind.update,
      meetingKey: event.meetingKey,
    )) {
      return;
    }
    if (_actionIsSending(event.actionKey)) {
      return;
    }
    final visibleRecipients = <EmailRecipientIntent>[
      ...event.visibleRecipients,
      ...event.visibleRemovedRecipients,
    ];
    _emitSending(
      emit,
      actionKey: event.actionKey,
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
        dormantTask: event.dormantTask,
        htmlBody: event.htmlBody,
      );
      _emitReport(
        emit,
        actionKey: event.actionKey,
        kind: MeetingActionKind.update,
        meetingKey: result.meetingKey,
        visibleRecipients: visibleRecipients,
        report: result.report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.update,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.update,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidModelException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.update,
        MeetingFailure.invalidMeeting,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        event.actionKey,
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
      actionKey: event.actionKey,
      kind: MeetingActionKind.response,
      meetingKey: event.meetingKey,
      responseStatus: event.status,
    )) {
      return;
    }
    if (_actionIsSending(event.actionKey)) {
      return;
    }
    _emitSending(
      emit,
      actionKey: event.actionKey,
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
        actionKey: event.actionKey,
        kind: MeetingActionKind.response,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
        visibleRecipients: event.visibleRecipients,
        report: report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.response,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.response,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    } on MeetingSchedulingInvalidResponseException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.response,
        MeetingFailure.invalidResponse,
        meetingKey: event.meetingKey,
        responseStatus: event.status,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        event.actionKey,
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
      actionKey: event.actionKey,
      kind: MeetingActionKind.cancellation,
      meetingKey: event.meetingKey,
    )) {
      return;
    }
    if (_actionIsSending(event.actionKey)) {
      return;
    }
    _emitSending(
      emit,
      actionKey: event.actionKey,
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
        actionKey: event.actionKey,
        kind: MeetingActionKind.cancellation,
        meetingKey: event.meetingKey,
        visibleRecipients: event.visibleRecipients,
        report: report,
      );
    } on MeetingSchedulingNotFoundException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.cancellation,
        MeetingFailure.notFound,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingInvalidRecipientsException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.cancellation,
        MeetingFailure.invalidRecipients,
        meetingKey: event.meetingKey,
      );
    } on MeetingSchedulingSendException {
      _emitFailure(
        emit,
        event.actionKey,
        MeetingActionKind.cancellation,
        MeetingFailure.sendFailed,
        meetingKey: event.meetingKey,
      );
    }
  }

  void _emitSending(
    Emitter<MeetingState> emit, {
    required String actionKey,
    required MeetingActionKind kind,
    required List<EmailRecipientIntent> visibleRecipients,
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) {
    _emitAction(
      emit,
      actionKey,
      MeetingActionState(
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
    );
  }

  bool _actionIsSending(String actionKey) =>
      state.actionFor(actionKey)?.status.isSending == true;

  bool _rejectDisabledScheduling(
    Emitter<MeetingState> emit, {
    required String actionKey,
    required MeetingActionKind kind,
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) {
    if (state.schedulingEnabled) {
      return false;
    }
    _emitFailure(
      emit,
      actionKey,
      kind,
      MeetingFailure.sendFailed,
      meetingKey: meetingKey,
      responseStatus: responseStatus,
    );
    return true;
  }

  void _emitReport(
    Emitter<MeetingState> emit, {
    required String actionKey,
    required MeetingActionKind kind,
    required String meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required FanOutSendReport report,
    CalendarParticipantStatus? responseStatus,
  }) {
    _emitAction(
      emit,
      actionKey,
      MeetingActionState(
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
                      (status) => status.recipientKey == recipient.recipientKey,
                    )
                    .firstOrNull
                    ?.state ??
                (report.hasFailures
                    ? FanOutRecipientState.queued
                    : FanOutRecipientState.sent),
        },
      ),
    );
  }

  void _emitFailure(
    Emitter<MeetingState> emit,
    String actionKey,
    MeetingActionKind kind,
    MeetingFailure failure, {
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) {
    _emitAction(
      emit,
      actionKey,
      MeetingActionState(
        kind: kind,
        status: MeetingActionStatus.failure,
        meetingKey: meetingKey,
        responseStatus: responseStatus,
        failure: failure,
      ),
    );
  }

  void _emitAction(
    Emitter<MeetingState> emit,
    String actionKey,
    MeetingActionState action,
  ) {
    final actions = Map<String, MeetingActionState>.of(state.actionsByKey)
      ..[actionKey] = action;
    emit(state.copyWith(actionsByKey: Map.unmodifiable(actions)));
  }

  void _onActionAcknowledged(
    MeetingActionAcknowledged event,
    Emitter<MeetingState> emit,
  ) {
    if (!state.actionsByKey.containsKey(event.actionKey)) {
      return;
    }
    final actions = Map<String, MeetingActionState>.of(state.actionsByKey)
      ..remove(event.actionKey);
    emit(state.copyWith(actionsByKey: Map.unmodifiable(actions)));
  }

  @override
  Future<void> close() async {
    _classificationTimer?.cancel();
    await _meetingPageSubscription?.cancel();
    await _sourcesSubscription?.cancel();
    await _calendarAttachmentSubscription?.cancel();
    await _emailReadySubscription?.cancel();
    return super.close();
  }
}
