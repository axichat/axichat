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

final class _MeetingSourcesUpdated extends MeetingEvent {
  const _MeetingSourcesUpdated(this.meetings);

  final Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>
  meetings;
}

final class _MeetingCalendarAttachmentReceived extends MeetingEvent {
  const _MeetingCalendarAttachmentReceived(this.attachmentMessage);

  final EmailCalendarAttachmentMessage attachmentMessage;
}

final class _MeetingEmailReady extends MeetingEvent {
  const _MeetingEmailReady();
}

final class MeetingInvitationSendRequested extends MeetingEvent {
  const MeetingInvitationSendRequested({
    required this.actionKey,
    required this.model,
    required this.visibleRecipients,
    required this.itemOrigin,
    required this.subject,
    required this.body,
    this.dormantTask,
    this.existingMeetingKey,
    this.htmlBody,
  });

  final String actionKey;
  final CalendarModel model;
  final List<EmailRecipientIntent> visibleRecipients;
  final MeetingItemOrigin itemOrigin;
  final String subject;
  final String body;
  final CalendarTask? dormantTask;
  final String? existingMeetingKey;
  final String? htmlBody;
}

final class MeetingUpdateSendRequested extends MeetingEvent {
  const MeetingUpdateSendRequested({
    required this.actionKey,
    required this.meetingKey,
    required this.model,
    required this.visibleRecipients,
    required this.visibleRemovedRecipients,
    required this.subject,
    required this.body,
    this.dormantTask,
    this.htmlBody,
  });

  final String actionKey;
  final String meetingKey;
  final CalendarModel model;
  final List<EmailRecipientIntent> visibleRecipients;
  final List<EmailRecipientIntent> visibleRemovedRecipients;
  final String subject;
  final String body;
  final CalendarTask? dormantTask;
  final String? htmlBody;
}

final class MeetingResponseSendRequested extends MeetingEvent {
  const MeetingResponseSendRequested({
    required this.actionKey,
    required this.meetingKey,
    required this.status,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String actionKey;
  final String meetingKey;
  final CalendarParticipantStatus status;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}

final class MeetingCancellationSendRequested extends MeetingEvent {
  const MeetingCancellationSendRequested({
    required this.actionKey,
    required this.meetingKey,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String actionKey;
  final String meetingKey;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}

final class MeetingActionAcknowledged extends MeetingEvent {
  const MeetingActionAcknowledged(this.actionKey);

  final String actionKey;
}
