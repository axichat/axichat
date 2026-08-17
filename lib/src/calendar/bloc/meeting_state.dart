// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'meeting_bloc.dart';

enum MeetingStartup { initial, loading, ready }

enum MeetingActionStatus {
  sending,
  success,
  failure;

  bool get isSending => this == MeetingActionStatus.sending;
  bool get isSuccess => this == MeetingActionStatus.success;
  bool get isFailure => this == MeetingActionStatus.failure;
  bool get isTerminal => isSuccess || isFailure;
}

enum MeetingActionKind { invitation, update, response, cancellation }

enum MeetingFailure {
  notFound,
  invalidMeeting,
  invalidRecipients,
  invalidResponse,
  sendFailed,
}

final class MeetingActionState extends Equatable {
  const MeetingActionState({
    required this.kind,
    required this.status,
    this.meetingKey,
    this.responseStatus,
    this.failure,
    this.recipientStates = const <String, FanOutRecipientState>{},
  });

  final MeetingActionKind kind;
  final MeetingActionStatus status;
  final String? meetingKey;
  final CalendarParticipantStatus? responseStatus;
  final MeetingFailure? failure;
  final Map<String, FanOutRecipientState> recipientStates;

  bool matches({
    required MeetingActionKind actionKind,
    required String meetingKey,
    CalendarParticipantStatus? attendeeStatus,
  }) {
    return kind == actionKind &&
        this.meetingKey == meetingKey &&
        (attendeeStatus == null || responseStatus == attendeeStatus);
  }

  @override
  List<Object?> get props => [
    kind,
    status,
    meetingKey,
    responseStatus,
    failure,
    recipientStates,
  ];
}

final class MeetingState extends Equatable {
  const MeetingState({
    this.schedulingEnabled = false,
    this.startup = MeetingStartup.initial,
    this.requests = const <MeetingDetails>[],
    this.upcoming = const <MeetingDetails>[],
    this.history = const <MeetingDetails>[],
    this.action,
  });

  final bool schedulingEnabled;
  final MeetingStartup startup;
  final List<MeetingDetails> requests;
  final List<MeetingDetails> upcoming;
  final List<MeetingDetails> history;
  final MeetingActionState? action;

  int get pendingRequestCount => requests.length;

  MeetingDetails? meetingForKey(String meetingKey) {
    for (final meeting in <MeetingDetails>[
      ...requests,
      ...upcoming,
      ...history,
    ]) {
      if (meeting.meeting.key.value == meetingKey) {
        return meeting;
      }
    }
    return null;
  }

  List<MeetingDetails> meetingsForSource({
    required int deltaAccountId,
    required String stanzaId,
  }) {
    final matches = <MeetingDetails>[];
    for (final meeting in <MeetingDetails>[
      ...requests,
      ...upcoming,
      ...history,
    ]) {
      if (meeting.meeting.key.deltaAccountId != deltaAccountId) {
        continue;
      }
      for (final revision in meeting.revisions) {
        if (revision.disposition.appearsForSourceMessage &&
            revision.sourceStanzaId == stanzaId) {
          matches.add(meeting.forSourceRevision(revision));
        }
      }
    }
    return matches;
  }

  MeetingState copyWith({
    bool? schedulingEnabled,
    MeetingStartup? startup,
    List<MeetingDetails>? requests,
    List<MeetingDetails>? upcoming,
    List<MeetingDetails>? history,
    MeetingActionState? action,
  }) {
    return MeetingState(
      schedulingEnabled: schedulingEnabled ?? this.schedulingEnabled,
      startup: startup ?? this.startup,
      requests: requests ?? this.requests,
      upcoming: upcoming ?? this.upcoming,
      history: history ?? this.history,
      action: action ?? this.action,
    );
  }

  @override
  List<Object?> get props => [
    schedulingEnabled,
    startup,
    requests,
    upcoming,
    history,
    action,
  ];
}
