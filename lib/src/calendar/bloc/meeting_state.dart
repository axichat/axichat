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
    this.meetingsBySource =
        const <({int deltaAccountId, String stanzaId}), List<MeetingDetails>>{},
    this.actionsByKey = const <String, MeetingActionState>{},
  });

  final bool schedulingEnabled;
  final MeetingStartup startup;
  final List<MeetingDetails> requests;
  final List<MeetingDetails> upcoming;
  final List<MeetingDetails> history;
  final Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>
  meetingsBySource;
  final Map<String, MeetingActionState> actionsByKey;

  int get pendingRequestCount => requests.length;

  MeetingActionState? actionFor(String actionKey) => actionsByKey[actionKey];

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

  MeetingState copyWith({
    bool? schedulingEnabled,
    MeetingStartup? startup,
    List<MeetingDetails>? requests,
    List<MeetingDetails>? upcoming,
    List<MeetingDetails>? history,
    Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>?
    meetingsBySource,
    Map<String, MeetingActionState>? actionsByKey,
  }) {
    return MeetingState(
      schedulingEnabled: schedulingEnabled ?? this.schedulingEnabled,
      startup: startup ?? this.startup,
      requests: requests ?? this.requests,
      upcoming: upcoming ?? this.upcoming,
      history: history ?? this.history,
      meetingsBySource: meetingsBySource ?? this.meetingsBySource,
      actionsByKey: actionsByKey ?? this.actionsByKey,
    );
  }

  @override
  List<Object?> get props => [
    schedulingEnabled,
    startup,
    requests,
    upcoming,
    history,
    meetingsBySource,
    actionsByKey,
  ];
}
