// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_bloc.dart';

sealed class MeetingEvent {
  const MeetingEvent();
}

final class MeetingStarted extends MeetingEvent {
  const MeetingStarted();
}

final class _MeetingInboxUpdated extends MeetingEvent {
  const _MeetingInboxUpdated(this.meetings);

  final List<MeetingInvitationData> meetings;
}

final class _MeetingSourcesUpdated extends MeetingEvent {
  const _MeetingSourcesUpdated(this.meetings);

  final Map<String, List<MeetingInvitationData>> meetings;
}

final class MeetingRequestSubmitted extends MeetingEvent {
  const MeetingRequestSubmitted({
    required this.submissionId,
    required this.model,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.meetingKey,
    this.htmlBody,
  });

  final String submissionId;
  final CalendarModel model;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
  final String? meetingKey;
}

final class MeetingResponseSubmitted extends MeetingEvent {
  const MeetingResponseSubmitted({
    required this.submissionId,
    required this.meetingKey,
    required this.status,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String submissionId;
  final String meetingKey;
  final CalendarParticipantStatus status;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}

final class MeetingCancellationSubmitted extends MeetingEvent {
  const MeetingCancellationSubmitted({
    required this.submissionId,
    required this.meetingKey,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String submissionId;
  final String meetingKey;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}
