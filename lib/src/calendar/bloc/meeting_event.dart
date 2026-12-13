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
  const MeetingConfigurationChanged({
    required this.schedulingEnabled,
    this.displayTimeZone,
  });

  final bool schedulingEnabled;
  final DisplayTimeZone? displayTimeZone;
}

final class _MeetingsSubscriptionRequested extends MeetingEvent {
  const _MeetingsSubscriptionRequested();
}

final class _MeetingAccountsSubscriptionRequested extends MeetingEvent {
  const _MeetingAccountsSubscriptionRequested();
}

final class _MeetingClassificationBoundaryReached extends MeetingEvent {
  const _MeetingClassificationBoundaryReached();
}

final class MeetingReminderPreferencesChanged extends MeetingEvent {
  const MeetingReminderPreferencesChanged({
    required this.meetingKey,
    required this.reminders,
  });

  final String meetingKey;
  final ReminderPreferences reminders;

  String get actionKey => 'reminder:$meetingKey';
}

sealed class MeetingSendRequested extends MeetingEvent {
  const MeetingSendRequested();

  CalendarSchedulingMessage? get reviewedRequest => null;

  String get actionKey => switch (this) {
    MeetingInvitationSendRequested(:final draft) => 'new:${draft.componentId}',
    MeetingUpdateSendRequested(:final meetingKey) => meetingKey,
    MeetingRescheduleSendRequested(:final meetingKey) => meetingKey,
    MeetingResponseSendRequested(:final meetingKey) => meetingKey,
    MeetingCancellationSendRequested(:final meetingKey) => meetingKey,
  };

  String? get targetMeetingKey => switch (this) {
    MeetingInvitationSendRequested(:final existingMeetingKey) =>
      existingMeetingKey,
    MeetingUpdateSendRequested(:final meetingKey) => meetingKey,
    MeetingRescheduleSendRequested(:final meetingKey) => meetingKey,
    MeetingResponseSendRequested(:final meetingKey) => meetingKey,
    MeetingCancellationSendRequested(:final meetingKey) => meetingKey,
  };

  MeetingActionKind get actionKind => switch (this) {
    MeetingInvitationSendRequested() => MeetingActionKind.invitation,
    MeetingUpdateSendRequested() => MeetingActionKind.update,
    MeetingRescheduleSendRequested() => MeetingActionKind.reschedule,
    MeetingResponseSendRequested() => MeetingActionKind.response,
    MeetingCancellationSendRequested() => MeetingActionKind.cancellation,
  };

  CalendarParticipantStatus? get attendeeResponse => switch (this) {
    MeetingResponseSendRequested(:final status) => status,
    _ => null,
  };

  List<EmailRecipientIntent> get selectedRecipients => switch (this) {
    MeetingInvitationSendRequested(:final sendRecipients) => sendRecipients,
    MeetingUpdateSendRequested(:final sendRecipients) => sendRecipients,
    MeetingRescheduleSendRequested(:final sendRecipients) => sendRecipients,
    MeetingResponseSendRequested(:final visibleRecipients) => visibleRecipients,
    MeetingCancellationSendRequested(:final sendRecipients) => sendRecipients,
  };
}

final class MeetingInvitationSendRequested extends MeetingSendRequested {
  MeetingInvitationSendRequested({
    required this.draft,
    required List<MeetingGuestIntent> visibleGuests,
    required List<EmailRecipientIntent> sendRecipients,
    required this.subject,
    required this.body,
    required this.removedGuestSubject,
    required this.removedGuestBody,
    this.existingMeetingKey,
    this.htmlBody,
    this.reviewedRequest,
  }) : visibleGuests = List.unmodifiable(visibleGuests),
       sendRecipients = List.unmodifiable(sendRecipients);

  final MeetingDraft draft;
  final List<MeetingGuestIntent> visibleGuests;
  final List<EmailRecipientIntent> sendRecipients;
  final String subject;
  final String body;
  final String removedGuestSubject;
  final String removedGuestBody;
  final String? existingMeetingKey;
  final String? htmlBody;
  @override
  final CalendarSchedulingMessage? reviewedRequest;
}

final class MeetingUpdateSendRequested extends MeetingSendRequested {
  MeetingUpdateSendRequested({
    required this.meetingKey,
    required this.draft,
    required List<MeetingGuestIntent> visibleGuests,
    required List<EmailRecipientIntent> sendRecipients,
    required this.subject,
    required this.body,
    required this.removedGuestSubject,
    required this.removedGuestBody,
    this.htmlBody,
    this.reviewedRequest,
  }) : visibleGuests = List.unmodifiable(visibleGuests),
       sendRecipients = List.unmodifiable(sendRecipients);

  final String meetingKey;
  final MeetingDraft draft;
  final List<MeetingGuestIntent> visibleGuests;
  final List<EmailRecipientIntent> sendRecipients;
  final String subject;
  final String body;
  final String removedGuestSubject;
  final String removedGuestBody;
  final String? htmlBody;
  @override
  final CalendarSchedulingMessage? reviewedRequest;
}

final class MeetingRescheduleSendRequested extends MeetingSendRequested {
  MeetingRescheduleSendRequested({
    required this.meetingKey,
    required this.currentStart,
    required this.currentEnd,
    required this.currentSequence,
    required this.newStart,
    required this.newEnd,
    required List<EmailRecipientIntent> visibleRecipients,
    required List<EmailRecipientIntent> sendRecipients,
    required this.subject,
    required this.body,
  }) : visibleRecipients = List.unmodifiable(visibleRecipients),
       sendRecipients = List.unmodifiable(sendRecipients);

  final String meetingKey;
  final DateTime currentStart;
  final DateTime currentEnd;
  final int currentSequence;
  final DateTime newStart;
  final DateTime newEnd;
  final List<EmailRecipientIntent> visibleRecipients;
  final List<EmailRecipientIntent> sendRecipients;
  final String subject;
  final String body;
}

final class MeetingResponseSendRequested extends MeetingSendRequested {
  MeetingResponseSendRequested({
    required this.meetingKey,
    required this.reviewedRequest,
    required this.status,
    required List<EmailRecipientIntent> visibleRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
    this.attemptId,
  }) : visibleRecipients = List.unmodifiable(visibleRecipients);

  final String meetingKey;
  @override
  final CalendarSchedulingMessage reviewedRequest;
  final CalendarParticipantStatus status;
  final List<EmailRecipientIntent> visibleRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
  final Object? attemptId;
}

final class MeetingCancellationSendRequested extends MeetingSendRequested {
  MeetingCancellationSendRequested({
    required this.meetingKey,
    required List<EmailRecipientIntent> visibleRecipients,
    required List<EmailRecipientIntent> sendRecipients,
    required this.subject,
    required this.body,
    this.htmlBody,
  }) : visibleRecipients = List.unmodifiable(visibleRecipients),
       sendRecipients = List.unmodifiable(sendRecipients);

  final String meetingKey;
  final List<EmailRecipientIntent> visibleRecipients;
  final List<EmailRecipientIntent> sendRecipients;
  final String subject;
  final String body;
  final String? htmlBody;
}

final class MeetingAttendanceChanged extends MeetingEvent {
  const MeetingAttendanceChanged({
    required this.meetingKey,
    required this.status,
  });
  final String meetingKey;
  final CalendarParticipantStatus status;
}
