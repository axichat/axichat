// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_bloc.dart';

sealed class MeetingEvent {
  const MeetingEvent();
}

final class MeetingStarted extends MeetingEvent {
  const MeetingStarted();
}

final class MeetingConfigurationChanged extends MeetingEvent {
  const MeetingConfigurationChanged({required this.schedulingEnabled});

  final bool schedulingEnabled;
}

final class _MeetingPageUpdated extends MeetingEvent {
  const _MeetingPageUpdated(this.meetings);

  final List<MeetingDetails> meetings;
}

final class _MeetingClassificationBoundaryReached extends MeetingEvent {
  const _MeetingClassificationBoundaryReached();
}

sealed class MeetingSendRequested extends MeetingEvent {
  const MeetingSendRequested();
}

final class MeetingInvitationSendRequested extends MeetingSendRequested {
  const MeetingInvitationSendRequested({
    required this.model,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.convertedTask,
    this.convertedDayEvent,
    this.existingMeetingKey,
    this.htmlBody,
  });

  final CalendarModel model;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final CalendarTask? convertedTask;
  final DayEvent? convertedDayEvent;
  final String? existingMeetingKey;
  final String? htmlBody;
}

final class MeetingUpdateSendRequested extends MeetingSendRequested {
  const MeetingUpdateSendRequested({
    required this.meetingKey,
    required this.model,
    required this.visibleRecipients,
    required this.visibleRemovedRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String meetingKey;
  final CalendarModel model;
  final List<EmailRecipientIntent> visibleRecipients;
  final List<EmailRecipientIntent> visibleRemovedRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}

final class MeetingRescheduleSendRequested extends MeetingSendRequested {
  const MeetingRescheduleSendRequested({
    required this.meetingKey,
    required this.currentStart,
    required this.currentEnd,
    required this.newStart,
    required this.newEnd,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
  });

  final String meetingKey;
  final DateTime currentStart;
  final DateTime currentEnd;
  final DateTime newStart;
  final DateTime newEnd;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
}

final class MeetingResponseSendRequested extends MeetingSendRequested {
  const MeetingResponseSendRequested({
    required this.meetingKey,
    required this.status,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String meetingKey;
  final CalendarParticipantStatus status;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}

final class MeetingCancellationSendRequested extends MeetingSendRequested {
  const MeetingCancellationSendRequested({
    required this.meetingKey,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String meetingKey;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}
