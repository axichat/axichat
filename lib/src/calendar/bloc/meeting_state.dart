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

enum MeetingActionKind {
  attendance,
  reminders,
  invitation,
  update,
  reschedule,
  response,
  cancellation;

  bool get isResponse => this == response || this == attendance;
}

enum MeetingFailure {
  reviewOutdated,
  reminderSaveFailed,
  attendanceSaveFailed,
  notFound,
  invalidMeeting,
  invitationTooLarge,
  subjectTooLong,
  invalidRecipients,
  invalidResponse,
  sendFailed;

  String resolve(AppLocalizations l10n) => switch (this) {
    subjectTooLong => l10n.meetingSubjectTooLong(
      emailHeaderMaxBytes,
      l10n.commonFileSizeUnitBytes,
    ),
    invitationTooLarge => l10n.meetingInvitationTooLarge(
      maxMessageTextBytes,
      l10n.commonFileSizeUnitBytes,
    ),
    invalidMeeting => l10n.meetingScheduleRequired,
    reviewOutdated => l10n.meetingReviewOutdated,
    reminderSaveFailed => l10n.meetingReminderSaveFailed,
    attendanceSaveFailed => l10n.meetingAttendanceSaveFailed,
    notFound ||
    invalidRecipients ||
    invalidResponse ||
    sendFailed => l10n.meetingSendFailed,
  };
}

sealed class MeetingReviewResult {
  const MeetingReviewResult();
}

final class MeetingReviewReady extends MeetingReviewResult {
  const MeetingReviewReady({
    required this.review,
    required this.recipientOutcomes,
  });

  final MeetingOrganizerReview review;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;
}

final class MeetingReviewFailed extends MeetingReviewResult {
  const MeetingReviewFailed(this.failure);

  final MeetingFailure failure;
}

final class MeetingActionState extends Equatable {
  MeetingActionState({
    required this.kind,
    required this.status,
    this.meetingKey,
    this.responseStatus,
    this.reviewedResponseRequest,
    this.responseBeforeSendId,
    this.rejectedResponseAttemptId,
    this.failure,
    this.reminders,
    this.localPersistenceFailed = false,
    Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes =
        const <ComposerRecipientKey, SendRecipientOutcome>{},
  }) : recipientOutcomes =
           Map<ComposerRecipientKey, SendRecipientOutcome>.unmodifiable(
             recipientOutcomes,
           );

  final MeetingActionKind kind;
  final MeetingActionStatus status;
  final String? meetingKey;
  final CalendarParticipantStatus? responseStatus;
  final CalendarSchedulingMessage? reviewedResponseRequest;
  final String? responseBeforeSendId;
  final Object? rejectedResponseAttemptId;
  final MeetingFailure? failure;
  final ReminderPreferences? reminders;
  final bool localPersistenceFailed;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;

  bool isForResponseRequest(CalendarSchedulingMessage? request) =>
      request != null &&
      reviewedResponseRequest?.hasSameRevision(request) == true;

  bool get hasUnknownResponseOutcome =>
      kind == MeetingActionKind.response &&
      recipientOutcomes.containsValue(SendRecipientOutcome.unknown);

  bool hasNewResponseReply(MeetingMessage reply) =>
      reply.sourceMessageId != responseBeforeSendId &&
      reply.replyingAttendee?.status == responseStatus;

  Set<ComposerRecipientKey> get incompleteRecipientKeys =>
      Set<ComposerRecipientKey>.unmodifiable(
        recipientOutcomes.entries
            .where((entry) => entry.value != SendRecipientOutcome.completed)
            .map((entry) => entry.key),
      );

  Set<ComposerRecipientKey> get defaultRetryRecipientKeys =>
      Set<ComposerRecipientKey>.unmodifiable(
        recipientOutcomes.entries
            .where(
              (entry) =>
                  entry.value != SendRecipientOutcome.completed &&
                  entry.value != SendRecipientOutcome.unknown,
            )
            .map((entry) => entry.key),
      );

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
    reviewedResponseRequest,
    responseBeforeSendId,
    rejectedResponseAttemptId,
    failure,
    reminders,
    localPersistenceFailed,
    recipientOutcomes,
  ];
}

extension on MeetingMessage {
  bool get _hasUnsupportedTimeZone =>
      warnings.contains(CalendarSchedulingWarning.unsupportedTimeZone);

  ({String meeting, String chat, String message, String attachment})
  get _cardKey => (
    meeting: key.value,
    chat: source.chatId,
    message: sourceMessageId,
    attachment: attachment.id,
  );
}

final class _MeetingSources {
  _MeetingSources(List<MeetingDetails> meetings) {
    for (final meeting in meetings) {
      for (final message in meeting.messages) {
        if (message._hasUnsupportedTimeZone) continue;
        final chatId = message.source.chatId;
        final accountId = message.key.deltaAccountId;
        final messageId = message.sourceMessageId;
        final attachmentId = message.attachment.id;
        final chat = mailboxes.putIfAbsent(chatId, () => {});
        chat[(
              accountId: accountId,
              messageId: messageId,
              attachmentId: attachmentId,
            )] =
            message.localAccountAddress;
        final key = (
          chatId: chatId,
          accountId: accountId,
          messageId: messageId,
          attachmentId: attachmentId,
        );
        matches.putIfAbsent(key, () => []).add((
          meeting: meeting,
          message: message,
        ));
      }
    }
    mailboxes.updateAll((_, entries) => Map.unmodifiable(entries));
    matches.updateAll((_, entries) {
      if (entries.length > 1) {
        entries.sort(
          (a, b) => b.message.receivedAt.compareTo(a.message.receivedAt),
        );
      }
      return List.unmodifiable(entries);
    });
  }

  final mailboxes =
      <
        String,
        Map<({int accountId, String messageId, String attachmentId}), String>
      >{};
  final matches =
      <
        ({String chatId, int accountId, String messageId, String attachmentId}),
        List<({MeetingDetails meeting, MeetingMessage message})>
      >{};
}

final class MeetingState extends Equatable {
  const MeetingState({
    this.schedulingEnabled = false,
    this.accounts = const <MeetingAccount>[],
    this.startup = MeetingStartup.initial,
    this.requests = const <MeetingDetails>[],
    this.upcoming = const <MeetingDetails>[],
    this.history = const <MeetingDetails>[],
    this.endedMeetingKeys = const <String>{},
    this.endedSources = const {},
    this.allMeetings = const <MeetingDetails>[],
    this.presentationStarts = const <String, DateTime>{},
    this.actionsByKey = const <String, MeetingActionState>{},
    this.pendingReminderPreferences = const <String, ReminderPreferences>{},
    this.pendingReminderSaves = const <String, int>{},
  });

  final bool schedulingEnabled;
  final List<MeetingAccount> accounts;
  final MeetingStartup startup;
  final List<MeetingDetails> requests;
  final List<MeetingDetails> upcoming;
  final List<MeetingDetails> history;
  final Set<String> endedMeetingKeys;
  final Set<({String meeting, String chat, String message, String attachment})>
  endedSources;
  final List<MeetingDetails> allMeetings;
  final Map<String, DateTime> presentationStarts;
  final Map<String, MeetingActionState> actionsByKey;
  final Map<String, ReminderPreferences> pendingReminderPreferences;
  final Map<String, int> pendingReminderSaves;

  bool sourceHasEnded(MeetingMessage source) =>
      endedSources.contains(source._cardKey);

  static final _sourcesByHistory = Expando<_MeetingSources>();

  _MeetingSources get _sources =>
      _sourcesByHistory[allMeetings] ??= _MeetingSources(allMeetings);

  Map<({int accountId, String messageId, String attachmentId}), String>
  attachmentMailboxesForChat(String? chatId) {
    if (chatId == null) return const {};
    return _sources.mailboxes[chatId] ?? const {};
  }

  bool get hasConfiguredAccount => accounts.isNotEmpty;

  bool get canCreateMeeting => schedulingEnabled && hasConfiguredAccount;

  bool canSendFromAccount(int deltaAccountId) =>
      schedulingEnabled && accountFor(deltaAccountId) != null;

  int get pendingRequestCount => requests.length;

  MeetingAccount? accountFor(int deltaAccountId) {
    for (final MeetingAccount account in accounts) {
      if (account.deltaAccountId == deltaAccountId) {
        return account;
      }
    }
    return null;
  }

  MeetingActionState? actionFor(String actionKey) => actionsByKey[actionKey];

  MeetingDetails? meetingForKey(String meetingKey) {
    for (final meeting in allMeetings) {
      if (meeting.key.value == meetingKey) {
        return meeting;
      }
    }
    return null;
  }

  DateTime? presentationStartFor(MeetingDetails meeting) =>
      presentationStarts[meeting.key.value];

  List<({MeetingDetails meeting, MeetingMessage message})> messagesForSource({
    required String chatId,
    required int deltaAccountId,
    required String messageId,
    required String attachmentId,
  }) {
    return _sources.matches[(
          chatId: chatId,
          accountId: deltaAccountId,
          messageId: messageId,
          attachmentId: attachmentId,
        )] ??
        const [];
  }

  MeetingState copyWith({
    bool? schedulingEnabled,
    List<MeetingAccount>? accounts,
    MeetingStartup? startup,
    List<MeetingDetails>? requests,
    List<MeetingDetails>? upcoming,
    List<MeetingDetails>? history,
    Set<String>? endedMeetingKeys,
    Set<({String meeting, String chat, String message, String attachment})>?
    endedSources,
    List<MeetingDetails>? allMeetings,
    Map<String, DateTime>? presentationStarts,
    Map<String, MeetingActionState>? actionsByKey,
    Map<String, ReminderPreferences>? pendingReminderPreferences,
    Map<String, int>? pendingReminderSaves,
  }) {
    return MeetingState(
      schedulingEnabled: schedulingEnabled ?? this.schedulingEnabled,
      accounts: accounts ?? this.accounts,
      startup: startup ?? this.startup,
      requests: requests ?? this.requests,
      upcoming: upcoming ?? this.upcoming,
      history: history ?? this.history,
      endedMeetingKeys: endedMeetingKeys ?? this.endedMeetingKeys,
      endedSources: endedSources ?? this.endedSources,
      allMeetings: allMeetings ?? this.allMeetings,
      presentationStarts: presentationStarts ?? this.presentationStarts,
      actionsByKey: actionsByKey ?? this.actionsByKey,
      pendingReminderPreferences:
          pendingReminderPreferences ?? this.pendingReminderPreferences,
      pendingReminderSaves: pendingReminderSaves ?? this.pendingReminderSaves,
    );
  }

  @override
  List<Object?> get props => [
    schedulingEnabled,
    accounts,
    startup,
    requests,
    upcoming,
    history,
    endedMeetingKeys,
    endedSources,
    allMeetings,
    presentationStarts,
    actionsByKey,
    pendingReminderPreferences,
    pendingReminderSaves,
  ];
}
