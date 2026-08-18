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

enum MeetingActionKind { invitation, update, response, cancellation, retry }

enum MeetingFailure {
  notFound,
  invalidMeeting,
  invalidRecipients,
  invalidResponse,
  sendFailed,
}

final class MeetingActionState extends Equatable {
  const MeetingActionState({
    required this.operationKey,
    required this.kind,
    required this.status,
    this.meetingKey,
    this.responseStatus,
    this.failure,
    this.recipientStates = const <String, FanOutRecipientState>{},
  });

  final String operationKey;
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
    operationKey,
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
    this.presentationStarts = const <String, DateTime>{},
    this.sourceMeetings =
        const <({int deltaAccountId, String stanzaId}), List<MeetingDetails>>{},
    this.actionsByKey = const <String, MeetingActionState>{},
  });

  final bool schedulingEnabled;
  final MeetingStartup startup;
  final List<MeetingDetails> requests;
  final List<MeetingDetails> upcoming;
  final List<MeetingDetails> history;
  final Map<String, DateTime> presentationStarts;
  final Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>
  sourceMeetings;
  final Map<String, MeetingActionState> actionsByKey;

  int get pendingRequestCount => requests.length;

  MeetingActionState? actionFor(String operationKey) =>
      actionsByKey[operationKey];

  MeetingDetails? meetingForKey(String meetingKey) {
    for (final meeting in <MeetingDetails>[
      ...requests,
      ...upcoming,
      ...history,
    ]) {
      if (meeting.record.key.value == meetingKey) {
        return meeting;
      }
    }
    return null;
  }

  DateTime? presentationStartFor(MeetingDetails meeting) =>
      presentationStarts[meeting.record.key.value] ?? meeting.start;

  List<MeetingDetails> meetingsForSource({
    required int deltaAccountId,
    required String stanzaId,
  }) {
    return sourceMeetings[(
          deltaAccountId: deltaAccountId,
          stanzaId: stanzaId,
        )] ??
        const <MeetingDetails>[];
  }

  MeetingState copyWith({
    bool? schedulingEnabled,
    MeetingStartup? startup,
    List<MeetingDetails>? requests,
    List<MeetingDetails>? upcoming,
    List<MeetingDetails>? history,
    Map<String, DateTime>? presentationStarts,
    Map<({int deltaAccountId, String stanzaId}), List<MeetingDetails>>?
    sourceMeetings,
    Map<String, MeetingActionState>? actionsByKey,
  }) {
    return MeetingState(
      schedulingEnabled: schedulingEnabled ?? this.schedulingEnabled,
      startup: startup ?? this.startup,
      requests: requests ?? this.requests,
      upcoming: upcoming ?? this.upcoming,
      history: history ?? this.history,
      presentationStarts: presentationStarts ?? this.presentationStarts,
      sourceMeetings: sourceMeetings ?? this.sourceMeetings,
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
    presentationStarts,
    sourceMeetings,
    actionsByKey,
  ];
}
