// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:bloc/bloc.dart';

part 'meeting_event.dart';
part 'meeting_state.dart';

final class MeetingBloc extends Bloc<MeetingEvent, MeetingState> {
  MeetingBloc({required MeetingSchedulingService schedulingService})
    : _schedulingService = schedulingService,
      super(const MeetingState()) {
    on<MeetingStarted>(_onStarted);
    on<_MeetingRequestsUpdated>(_onRequestsUpdated);
    on<_MeetingSourcesUpdated>(_onSourcesUpdated);
    on<_MeetingCalendarAttachmentReceived>(_onCalendarAttachmentReceived);
    on<MeetingInvitationSendRequested>(_onInvitationSendRequested);
    on<MeetingUpdateSendRequested>(_onUpdateSendRequested);
    on<MeetingResponseSendRequested>(_onResponseSendRequested);
    on<MeetingCancellationSendRequested>(_onCancellationSendRequested);
  }

  final MeetingSchedulingService _schedulingService;
  StreamSubscription<List<MeetingDetails>>? _requestSubscription;
  StreamSubscription<Map<String, List<MeetingDetails>>>? _sourcesSubscription;
  StreamSubscription<EmailCalendarAttachmentMessage>?
  _calendarAttachmentSubscription;

  Future<void> _onStarted(
    MeetingStarted event,
    Emitter<MeetingState> emit,
  ) async {
    if (state.startup != MeetingStartup.initial) {
      return;
    }
    emit(state.copyWith(startup: MeetingStartup.loading));
    _requestSubscription = _schedulingService
        .watchActionableMeetingRequests()
        .listen((meetings) => add(_MeetingRequestsUpdated(meetings)));
    _sourcesSubscription = _schedulingService.watchMeetingSources().listen(
      (meetings) => add(_MeetingSourcesUpdated(meetings)),
    );
    _calendarAttachmentSubscription = _schedulingService
        .incomingCalendarAttachments
        .listen(
          (attachment) => add(_MeetingCalendarAttachmentReceived(attachment)),
        );
    await _schedulingService.scanHistoricalMessages();
    emit(state.copyWith(startup: MeetingStartup.ready));
  }

  void _onRequestsUpdated(
    _MeetingRequestsUpdated event,
    Emitter<MeetingState> emit,
  ) {
    emit(state.copyWith(requests: event.meetings));
  }

  void _onSourcesUpdated(
    _MeetingSourcesUpdated event,
    Emitter<MeetingState> emit,
  ) {
    emit(state.copyWith(meetingsBySourceStanzaId: event.meetings));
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

  Future<void> _onInvitationSendRequested(
    MeetingInvitationSendRequested event,
    Emitter<MeetingState> emit,
  ) async {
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

  @override
  Future<void> close() async {
    await _requestSubscription?.cancel();
    await _sourcesSubscription?.cancel();
    await _calendarAttachmentSubscription?.cancel();
    return super.close();
  }
}
