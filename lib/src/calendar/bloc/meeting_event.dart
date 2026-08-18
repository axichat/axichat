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

final class _MeetingSourceDetailsUpdated extends MeetingEvent {
  const _MeetingSourceDetailsUpdated(this.meetings);

  final List<MeetingDetails> meetings;
}

final class _MeetingClassificationBoundaryReached extends MeetingEvent {
  const _MeetingClassificationBoundaryReached();
}

final class MeetingActionAcknowledged extends MeetingEvent {
  const MeetingActionAcknowledged(this.operationKey);

  final String operationKey;
}

sealed class MeetingSendRequested extends MeetingEvent {
  const MeetingSendRequested();

  String get operationKey => switch (this) {
    MeetingInvitationSendRequested(:final existingMeetingKey, :final draft) =>
      existingMeetingKey ?? 'new:${draft.componentId}',
    MeetingUpdateSendRequested(:final meetingKey) => meetingKey,
    MeetingRescheduleSendRequested(:final meetingKey) => meetingKey,
    MeetingResponseSendRequested(:final meetingKey) => meetingKey,
    MeetingCancellationSendRequested(:final meetingKey) => meetingKey,
    MeetingRetrySendRequested(:final meetingKey) => meetingKey,
  };

  String? get targetMeetingKey => switch (this) {
    MeetingInvitationSendRequested(:final existingMeetingKey) =>
      existingMeetingKey,
    MeetingUpdateSendRequested(:final meetingKey) => meetingKey,
    MeetingRescheduleSendRequested(:final meetingKey) => meetingKey,
    MeetingResponseSendRequested(:final meetingKey) => meetingKey,
    MeetingCancellationSendRequested(:final meetingKey) => meetingKey,
    MeetingRetrySendRequested(:final meetingKey) => meetingKey,
  };

  MeetingActionKind get actionKind => switch (this) {
    MeetingInvitationSendRequested() => MeetingActionKind.invitation,
    MeetingUpdateSendRequested() => MeetingActionKind.update,
    MeetingRescheduleSendRequested() => MeetingActionKind.update,
    MeetingResponseSendRequested() => MeetingActionKind.response,
    MeetingCancellationSendRequested() => MeetingActionKind.cancellation,
    MeetingRetrySendRequested() => MeetingActionKind.retry,
  };

  CalendarParticipantStatus? get attendeeResponse => switch (this) {
    MeetingResponseSendRequested(:final status) => status,
    _ => null,
  };

  List<EmailRecipientIntent> get actionRecipients => switch (this) {
    MeetingUpdateSendRequested(:final visibleRecipients) => visibleRecipients,
    MeetingInvitationSendRequested(:final visibleRecipients) =>
      visibleRecipients,
    MeetingRescheduleSendRequested(:final visibleRecipients) =>
      visibleRecipients,
    MeetingResponseSendRequested(:final visibleRecipients) => visibleRecipients,
    MeetingCancellationSendRequested(:final visibleRecipients) =>
      visibleRecipients,
    MeetingRetrySendRequested(:final visibleRecipients) => visibleRecipients,
  };
}

final class MeetingInvitationSendRequested extends MeetingSendRequested {
  const MeetingInvitationSendRequested({
    required this.draft,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.sourceTask,
    this.sourceDayEvent,
    this.existingMeetingKey,
    this.htmlBody,
  });

  final MeetingDraft draft;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final CalendarTask? sourceTask;
  final DayEvent? sourceDayEvent;
  final String? existingMeetingKey;
  final String? htmlBody;
}

final class MeetingUpdateSendRequested extends MeetingSendRequested {
  const MeetingUpdateSendRequested({
    required this.meetingKey,
    required this.draft,
    required this.visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  });

  final String meetingKey;
  final MeetingDraft draft;
  final List<EmailRecipientIntent> visibleRecipients;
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

final class MeetingRetrySendRequested extends MeetingSendRequested {
  const MeetingRetrySendRequested({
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
