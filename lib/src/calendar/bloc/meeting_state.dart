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

final class MeetingActionState {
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
}

final class MeetingState {
  const MeetingState({
    this.startup = MeetingStartup.initial,
    this.requests = const <MeetingDetails>[],
    this.meetingsBySourceStanzaId = const <String, List<MeetingDetails>>{},
    this.actionsByKey = const <String, MeetingActionState>{},
  });

  final MeetingStartup startup;
  final List<MeetingDetails> requests;
  final Map<String, List<MeetingDetails>> meetingsBySourceStanzaId;
  final Map<String, MeetingActionState> actionsByKey;

  int get pendingRequestCount => requests.length;

  MeetingActionState? actionFor(String actionKey) => actionsByKey[actionKey];

  MeetingState copyWith({
    MeetingStartup? startup,
    List<MeetingDetails>? requests,
    Map<String, List<MeetingDetails>>? meetingsBySourceStanzaId,
    Map<String, MeetingActionState>? actionsByKey,
  }) {
    return MeetingState(
      startup: startup ?? this.startup,
      requests: requests ?? this.requests,
      meetingsBySourceStanzaId:
          meetingsBySourceStanzaId ?? this.meetingsBySourceStanzaId,
      actionsByKey: actionsByKey ?? this.actionsByKey,
    );
  }
}
