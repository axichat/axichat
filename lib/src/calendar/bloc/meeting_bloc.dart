// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/scheduling/meeting_scheduling_service.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:bloc/bloc.dart';

part 'meeting_event.dart';
part 'meeting_state.dart';

final class MeetingBloc extends Bloc<MeetingEvent, MeetingState> {
  MeetingBloc({required MeetingSchedulingService schedulingService})
    : _schedulingService = schedulingService,
      super(const MeetingState()) {
    on<MeetingStarted>(_onStarted);
    on<_MeetingInboxUpdated>(_onInboxUpdated);
    on<_MeetingSourcesUpdated>(_onSourcesUpdated);
    on<MeetingRequestSubmitted>(_onRequestSubmitted);
    on<MeetingResponseSubmitted>(_onResponseSubmitted);
    on<MeetingCancellationSubmitted>(_onCancellationSubmitted);
  }

  final MeetingSchedulingService _schedulingService;
  Future<void> _pendingSubmission = Future<void>.value();
  StreamSubscription<List<MeetingInvitationData>>? _inboxSubscription;
  StreamSubscription<Map<String, List<MeetingInvitationData>>>?
  _sourcesSubscription;

  Future<void> _onStarted(
    MeetingStarted event,
    Emitter<MeetingState> emit,
  ) async {
    if (state.startup != MeetingStartup.initial) {
      return;
    }
    emit(state.copyWith(startup: MeetingStartup.loading));
    await _schedulingService.start();
    _inboxSubscription = _schedulingService.watchInvitationInbox().listen(
      (meetings) => add(_MeetingInboxUpdated(meetings)),
    );
    _sourcesSubscription = _schedulingService.watchInvitationSources().listen(
      (meetings) => add(_MeetingSourcesUpdated(meetings)),
    );
    emit(state.copyWith(startup: MeetingStartup.ready));
  }

  void _onInboxUpdated(_MeetingInboxUpdated event, Emitter<MeetingState> emit) {
    emit(state.copyWith(inbox: event.meetings));
  }

  void _onSourcesUpdated(
    _MeetingSourcesUpdated event,
    Emitter<MeetingState> emit,
  ) {
    emit(state.copyWith(meetingsBySourceStanzaId: event.meetings));
  }

  Future<void> _onRequestSubmitted(
    MeetingRequestSubmitted event,
    Emitter<MeetingState> emit,
  ) async {
    await _enqueueSubmission(() async {
      var meetingKey = event.meetingKey;
      emit(
        state.copyWith(
          submission: MeetingSubmission.inProgress(
            id: event.submissionId,
            kind: MeetingSubmissionKind.request,
            meetingKey: meetingKey,
          ),
        ),
      );
      try {
        final deltaAccountId = _schedulingService.activeDeltaAccountId;
        if (deltaAccountId == null) {
          throw const MeetingSchedulingInvalidRecipientsException();
        }
        final meeting = await _schedulingService.saveDraft(
          deltaAccountId: deltaAccountId,
          model: event.model,
          visibleRecipients: event.visibleRecipients,
          existingMeetingKey: meetingKey,
        );
        meetingKey = meeting.key.value;
        emit(
          state.copyWith(
            submission: MeetingSubmission.inProgress(
              id: event.submissionId,
              kind: MeetingSubmissionKind.request,
              meetingKey: meetingKey,
            ),
          ),
        );
        final report = await _schedulingService.sendRequest(
          meetingKey: meetingKey,
          visibleRecipients: event.visibleRecipients,
          subject: event.subject,
          body: event.body,
          htmlBody: event.htmlBody,
        );
        emit(
          state.copyWith(
            submission: report.hasFailures
                ? MeetingSubmission.failure(
                    id: event.submissionId,
                    kind: MeetingSubmissionKind.request,
                    failure: MeetingFailure.sendFailed,
                    meetingKey: meetingKey,
                  )
                : MeetingSubmission.success(
                    id: event.submissionId,
                    kind: MeetingSubmissionKind.request,
                    meetingKey: meetingKey,
                  ),
          ),
        );
      } on MeetingSchedulingNotFoundException {
        emit(
          state.copyWith(
            submission: _requestFailure(
              event: event,
              failure: MeetingFailure.notFound,
              meetingKey: meetingKey,
            ),
          ),
        );
      } on MeetingSchedulingInvalidRecipientsException {
        emit(
          state.copyWith(
            submission: _requestFailure(
              event: event,
              failure: MeetingFailure.invalidRecipients,
              meetingKey: meetingKey,
            ),
          ),
        );
      } on MeetingSchedulingInvalidModelException {
        emit(
          state.copyWith(
            submission: _requestFailure(
              event: event,
              failure: MeetingFailure.invalidMeeting,
              meetingKey: meetingKey,
            ),
          ),
        );
      } on MeetingSchedulingSendException {
        emit(
          state.copyWith(
            submission: _requestFailure(
              event: event,
              failure: MeetingFailure.sendFailed,
              meetingKey: meetingKey,
            ),
          ),
        );
      }
    });
  }

  Future<void> _onResponseSubmitted(
    MeetingResponseSubmitted event,
    Emitter<MeetingState> emit,
  ) async {
    await _enqueueSubmission(() async {
      emit(
        state.copyWith(
          submission: MeetingSubmission.inProgress(
            id: event.submissionId,
            kind: MeetingSubmissionKind.response,
            meetingKey: event.meetingKey,
            responseStatus: event.status,
          ),
        ),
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
        emit(
          state.copyWith(
            submission: report.hasFailures
                ? _responseFailure(event, MeetingFailure.sendFailed)
                : MeetingSubmission.success(
                    id: event.submissionId,
                    kind: MeetingSubmissionKind.response,
                    meetingKey: event.meetingKey,
                    responseStatus: event.status,
                  ),
          ),
        );
      } on MeetingSchedulingNotFoundException {
        emit(
          state.copyWith(
            submission: _responseFailure(event, MeetingFailure.notFound),
          ),
        );
      } on MeetingSchedulingInvalidRecipientsException {
        emit(
          state.copyWith(
            submission: _responseFailure(
              event,
              MeetingFailure.invalidRecipients,
            ),
          ),
        );
      } on MeetingSchedulingInvalidResponseException {
        emit(
          state.copyWith(
            submission: _responseFailure(event, MeetingFailure.invalidResponse),
          ),
        );
      } on MeetingSchedulingSendException {
        emit(
          state.copyWith(
            submission: _responseFailure(event, MeetingFailure.sendFailed),
          ),
        );
      }
    });
  }

  Future<void> _onCancellationSubmitted(
    MeetingCancellationSubmitted event,
    Emitter<MeetingState> emit,
  ) async {
    await _enqueueSubmission(() async {
      emit(
        state.copyWith(
          submission: MeetingSubmission.inProgress(
            id: event.submissionId,
            kind: MeetingSubmissionKind.cancellation,
            meetingKey: event.meetingKey,
          ),
        ),
      );
      try {
        final report = await _schedulingService.cancel(
          meetingKey: event.meetingKey,
          visibleRecipients: event.visibleRecipients,
          subject: event.subject,
          body: event.body,
          htmlBody: event.htmlBody,
        );
        emit(
          state.copyWith(
            submission: report.hasFailures
                ? _cancellationFailure(event, MeetingFailure.sendFailed)
                : MeetingSubmission.success(
                    id: event.submissionId,
                    kind: MeetingSubmissionKind.cancellation,
                    meetingKey: event.meetingKey,
                  ),
          ),
        );
      } on MeetingSchedulingNotFoundException {
        emit(
          state.copyWith(
            submission: _cancellationFailure(event, MeetingFailure.notFound),
          ),
        );
      } on MeetingSchedulingInvalidRecipientsException {
        emit(
          state.copyWith(
            submission: _cancellationFailure(
              event,
              MeetingFailure.invalidRecipients,
            ),
          ),
        );
      } on MeetingSchedulingSendException {
        emit(
          state.copyWith(
            submission: _cancellationFailure(event, MeetingFailure.sendFailed),
          ),
        );
      }
    });
  }

  MeetingSubmission _requestFailure({
    required MeetingRequestSubmitted event,
    required MeetingFailure failure,
    required String? meetingKey,
  }) {
    return MeetingSubmission.failure(
      id: event.submissionId,
      kind: MeetingSubmissionKind.request,
      failure: failure,
      meetingKey: meetingKey,
    );
  }

  MeetingSubmission _responseFailure(
    MeetingResponseSubmitted event,
    MeetingFailure failure,
  ) {
    return MeetingSubmission.failure(
      id: event.submissionId,
      kind: MeetingSubmissionKind.response,
      failure: failure,
      meetingKey: event.meetingKey,
      responseStatus: event.status,
    );
  }

  MeetingSubmission _cancellationFailure(
    MeetingCancellationSubmitted event,
    MeetingFailure failure,
  ) {
    return MeetingSubmission.failure(
      id: event.submissionId,
      kind: MeetingSubmissionKind.cancellation,
      failure: failure,
      meetingKey: event.meetingKey,
    );
  }

  Future<void> _enqueueSubmission(Future<void> Function() operation) {
    return _pendingSubmission = _pendingSubmission.then((_) => operation());
  }

  @override
  Future<void> close() async {
    await _pendingSubmission;
    await _inboxSubscription?.cancel();
    await _sourcesSubscription?.cancel();
    await _schedulingService.close();
    return super.close();
  }
}
