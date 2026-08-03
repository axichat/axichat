// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_bloc.dart';

enum MeetingStartup { initial, loading, ready }

enum MeetingSubmissionStatus {
  initial,
  inProgress,
  success,
  failure;

  bool get isInProgress => this == MeetingSubmissionStatus.inProgress;
  bool get isSuccess => this == MeetingSubmissionStatus.success;
  bool get isFailure => this == MeetingSubmissionStatus.failure;
  bool get isTerminal => isSuccess || isFailure;
}

enum MeetingSubmissionKind { request, response, cancellation }

enum MeetingFailure {
  notFound,
  invalidMeeting,
  invalidRecipients,
  invalidResponse,
  sendFailed,
}

final class MeetingSubmission {
  const MeetingSubmission._({
    required this.status,
    this.id,
    this.kind,
    this.meetingKey,
    this.responseStatus,
    this.failure,
  });

  const MeetingSubmission.initial()
    : this._(status: MeetingSubmissionStatus.initial);

  const MeetingSubmission.inProgress({
    required String id,
    required MeetingSubmissionKind kind,
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) : this._(
         status: MeetingSubmissionStatus.inProgress,
         id: id,
         kind: kind,
         meetingKey: meetingKey,
         responseStatus: responseStatus,
       );

  const MeetingSubmission.success({
    required String id,
    required MeetingSubmissionKind kind,
    required String meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) : this._(
         status: MeetingSubmissionStatus.success,
         id: id,
         kind: kind,
         meetingKey: meetingKey,
         responseStatus: responseStatus,
       );

  const MeetingSubmission.failure({
    required String id,
    required MeetingSubmissionKind kind,
    required MeetingFailure failure,
    String? meetingKey,
    CalendarParticipantStatus? responseStatus,
  }) : this._(
         status: MeetingSubmissionStatus.failure,
         id: id,
         kind: kind,
         meetingKey: meetingKey,
         responseStatus: responseStatus,
         failure: failure,
       );

  final MeetingSubmissionStatus status;
  final String? id;
  final MeetingSubmissionKind? kind;
  final String? meetingKey;
  final CalendarParticipantStatus? responseStatus;
  final MeetingFailure? failure;
}

final class MeetingState {
  const MeetingState({
    this.startup = MeetingStartup.initial,
    this.inbox = const <MeetingInvitationData>[],
    this.meetingsBySourceStanzaId =
        const <String, List<MeetingInvitationData>>{},
    this.submission = const MeetingSubmission.initial(),
  });

  final MeetingStartup startup;
  final List<MeetingInvitationData> inbox;
  final Map<String, List<MeetingInvitationData>> meetingsBySourceStanzaId;
  final MeetingSubmission submission;

  int get pendingInvitationCount => inbox
      .where(
        (entry) =>
            entry.meeting.role.canRespond &&
            entry.meeting.lifecycle.needsResponse,
      )
      .length;

  MeetingState copyWith({
    MeetingStartup? startup,
    List<MeetingInvitationData>? inbox,
    Map<String, List<MeetingInvitationData>>? meetingsBySourceStanzaId,
    MeetingSubmission? submission,
  }) {
    return MeetingState(
      startup: startup ?? this.startup,
      inbox: inbox ?? this.inbox,
      meetingsBySourceStanzaId:
          meetingsBySourceStanzaId ?? this.meetingsBySourceStanzaId,
      submission: submission ?? this.submission,
    );
  }
}
