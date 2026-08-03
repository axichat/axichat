// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:uuid/uuid.dart';

Future<void> showMeetingInvitationsSheet(BuildContext context) async {
  final BuildContext modalContext = context.calendarModalContext;
  final locate = context.read;
  await showAdaptiveBottomSheet<void>(
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
        BlocProvider<CalendarBloc>.value(value: locate<CalendarBloc>()),
        BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
      ],
      child: const MeetingInvitationsSheet(),
    ),
  );
}

class MeetingInvitationsButton extends StatelessWidget {
  const MeetingInvitationsButton({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, int>(
      selector: (state) => state.pendingInvitationCount,
      builder: (context, count) => AxiBadge(
        count: count,
        child: AxiIconButton.ghost(
          iconData: LucideIcons.calendarCheck,
          tooltip: context.l10n.meetingInvitationsTooltip,
          onPressed: () => showMeetingInvitationsSheet(context),
        ),
      ),
    );
  }
}

class MeetingInvitationsSheet extends StatelessWidget {
  const MeetingInvitationsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, List<MeetingInvitationData>>(
      selector: (state) => state.inbox,
      builder: (context, invitations) => AxiSheetScaffold.sections(
        header: AxiSheetHeader(
          title: Text(context.l10n.meetingInvitationsTitle),
          onClose: () => Navigator.of(context).maybePop(),
        ),
        sections: invitations.isEmpty
            ? [
                AxiSheetSection(
                  child: Text(
                    context.l10n.meetingInvitationsEmpty,
                    style: context.textTheme.muted,
                  ),
                ),
              ]
            : [
                for (final invitation in invitations)
                  AxiSheetSection(
                    child: MeetingInvitationCard(invitation: invitation),
                  ),
              ],
      ),
    );
  }
}

class MeetingInvitationCard extends StatelessWidget {
  const MeetingInvitationCard({
    super.key,
    required this.invitation,
    this.compact = false,
  });

  final MeetingInvitationData invitation;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final meeting = invitation.meeting;
    final calendarModel = context.watch<CalendarBloc>().state.model;
    final requestModel = meeting.role.canManage
        ? meeting.lifecycle == MeetingLifecycle.draft
              ? invitation.scheduling?.model
              : _calendarModelForMeeting(meeting, calendarModel)
        : null;
    final requestTask = requestModel?.tasks.values.firstOrNull;
    final requestDayEvent = requestModel?.dayEvents.values.firstOrNull;
    final requestTitle = requestTask?.title ?? requestDayEvent?.title;
    final String title = requestTitle?.trim().isNotEmpty == true
        ? requestTitle!.trim()
        : invitation.title?.trim().isNotEmpty == true
        ? invitation.title!.trim()
        : meeting.key.uid;
    final DateTime? start =
        requestTask?.scheduledTime ??
        requestDayEvent?.startDate ??
        invitation.start;
    final DateTime? end =
        requestTask?.endDate ?? requestDayEvent?.endDate ?? invitation.end;
    final String? location = (requestTask?.location ?? invitation.location)
        ?.trim();
    final attendees = requestModel == null
        ? invitation.scheduling?.attendees ?? const <CalendarAttendee>[]
        : _meetingAttendees(requestModel);
    final attendeeLabels = attendees
        .map((attendee) {
          final participant = invitation.participants
              .where(
                (candidate) =>
                    sameBareAddress(candidate.address, attendee.address),
              )
              .firstOrNull;
          return participant == null
              ? attendee.address
              : context.l10n.commonRangeLabel(
                  attendee.address,
                  _meetingParticipantStatusLabel(context, participant.status),
                );
        })
        .toList(growable: false);
    final String? range = start == null
        ? null
        : _meetingRangeLabel(
            context,
            start: start,
            end: end,
            allDay: invitation.isAllDay,
          );
    final state = context.watch<MeetingBloc>().state;
    final smtpEnabled = context
        .watch<SettingsCubit>()
        .state
        .endpointConfig
        .smtpEnabled;
    final bool operationForMeeting =
        state.submission.meetingKey == meeting.key.value;
    final bool responding =
        operationForMeeting &&
        state.submission.status.isInProgress &&
        state.submission.kind == MeetingSubmissionKind.response;
    final bool canRespond =
        meeting.role.canRespond &&
        meeting.lifecycle != MeetingLifecycle.cancelled &&
        meeting.lifecycle != MeetingLifecycle.invalid &&
        invitation.scheduling != null &&
        smtpEnabled;
    final bool canManage =
        meeting.role.canManage &&
        meeting.lifecycle != MeetingLifecycle.cancelled &&
        attendees.isNotEmpty &&
        smtpEnabled;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: compact ? 2 : null,
                overflow: compact ? TextOverflow.ellipsis : null,
                style: context.textTheme.h4,
              ),
            ),
            SizedBox(width: context.spacing.s),
            AxiStatusChip(
              label: _meetingStatusLabel(context, meeting.lifecycle),
              tone: _meetingStatusTone(meeting.lifecycle),
            ),
          ],
        ),
        SizedBox(height: context.spacing.s),
        Text(
          context.l10n.meetingOrganizerLabel(meeting.organizerAddress),
          style: context.textTheme.small,
        ),
        if (attendeeLabels.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            context.l10n.meetingAttendeesLabel(attendeeLabels.join(', ')),
            maxLines: compact ? 2 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: context.textTheme.small,
          ),
        ],
        if (range != null) ...[
          SizedBox(height: context.spacing.xs),
          Text(range, style: context.textTheme.small),
        ],
        if (location != null && location.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            context.l10n.meetingLocationLabel(location),
            style: context.textTheme.small,
          ),
        ],
        if (meeting.lifecycle == MeetingLifecycle.invalid ||
            invitation.scheduling == null) ...[
          SizedBox(height: context.spacing.s),
          Text(
            context.l10n.meetingInvitationUnsupported,
            style: context.textTheme.small,
          ),
        ],
        if (canRespond) ...[
          SizedBox(height: context.spacing.m),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              _MeetingResponseButton(
                label: context.l10n.meetingAcceptAction,
                status: CalendarParticipantStatus.accepted,
                invitation: invitation,
                loading:
                    responding &&
                    state.submission.responseStatus ==
                        CalendarParticipantStatus.accepted,
                disabled: state.submission.status.isInProgress,
              ),
              _MeetingResponseButton(
                label: context.l10n.meetingTentativeAction,
                status: CalendarParticipantStatus.tentative,
                invitation: invitation,
                loading:
                    responding &&
                    state.submission.responseStatus ==
                        CalendarParticipantStatus.tentative,
                disabled: state.submission.status.isInProgress,
              ),
              _MeetingResponseButton(
                label: context.l10n.meetingDeclineAction,
                status: CalendarParticipantStatus.declined,
                invitation: invitation,
                loading:
                    responding &&
                    state.submission.responseStatus ==
                        CalendarParticipantStatus.declined,
                disabled: state.submission.status.isInProgress,
              ),
            ],
          ),
        ],
        if (canManage) ...[
          SizedBox(height: context.spacing.m),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              _MeetingOrganizerButton(
                label: meeting.lifecycle == MeetingLifecycle.draft
                    ? context.l10n.meetingSendInvitationAction
                    : context.l10n.meetingSendUpdateAction,
                action: _MeetingOrganizerAction.request,
                invitation: invitation,
                requestModel: requestModel,
                visibleAttendees: attendees,
                loading:
                    operationForMeeting &&
                    state.submission.status.isInProgress &&
                    state.submission.kind == MeetingSubmissionKind.request,
                disabled: state.submission.status.isInProgress,
              ),
              if (meeting.lifecycle != MeetingLifecycle.draft)
                _MeetingOrganizerButton(
                  label: context.l10n.meetingCancelAction,
                  action: _MeetingOrganizerAction.cancel,
                  invitation: invitation,
                  requestModel: requestModel,
                  visibleAttendees: attendees,
                  loading:
                      operationForMeeting &&
                      state.submission.status.isInProgress &&
                      state.submission.kind ==
                          MeetingSubmissionKind.cancellation,
                  disabled: state.submission.status.isInProgress,
                ),
            ],
          ),
        ],
        if (operationForMeeting && state.submission.status.isFailure) ...[
          SizedBox(height: context.spacing.s),
          Text(context.l10n.meetingSendFailed, style: context.textTheme.small),
        ],
      ],
    );
    if (!compact) {
      return content;
    }
    return AxiModalSurface(
      padding: EdgeInsets.all(context.spacing.m),
      child: content,
    );
  }
}

enum _MeetingOrganizerAction { request, cancel }

class _MeetingOrganizerButton extends StatelessWidget {
  const _MeetingOrganizerButton({
    required this.label,
    required this.action,
    required this.invitation,
    required this.requestModel,
    required this.visibleAttendees,
    required this.loading,
    required this.disabled,
  });

  final String label;
  final _MeetingOrganizerAction action;
  final MeetingInvitationData invitation;
  final CalendarModel? requestModel;
  final List<CalendarAttendee> visibleAttendees;
  final bool loading;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return AxiButton.outline(
      size: AxiButtonSize.sm,
      loading: loading,
      onPressed:
          disabled ||
              (action == _MeetingOrganizerAction.request &&
                  requestModel == null)
          ? null
          : () => _send(context, requestModel),
      child: Text(label),
    );
  }

  Future<void> _send(BuildContext context, CalendarModel? requestModel) async {
    final meeting = invitation.meeting;
    final requestTask = requestModel?.tasks.values.firstOrNull;
    final requestDayEvent = requestModel?.dayEvents.values.firstOrNull;
    final requestTitle = requestTask?.title ?? requestDayEvent?.title;
    final String title = requestTitle?.trim().isNotEmpty == true
        ? requestTitle!.trim()
        : invitation.title?.trim().isNotEmpty == true
        ? invitation.title!.trim()
        : meeting.key.uid;
    final recipients = visibleAttendees
        .map(
          (attendee) => EmailRecipientIntent(
            address: attendee.address,
            displayName: attendee.commonName ?? '',
            shareSignatureEnabled: false,
            recipientKey: ComposerRecipientKey(
              'meeting:${meeting.key.value}:${attendee.address}',
            ),
          ),
        )
        .toList(growable: false);
    switch (action) {
      case _MeetingOrganizerAction.request:
        final model = requestModel;
        if (model == null) {
          return;
        }
        final subject = meeting.lifecycle == MeetingLifecycle.draft
            ? context.l10n.meetingRequestSubject(title)
            : context.l10n.meetingUpdateSubject(title);
        final body = meeting.lifecycle == MeetingLifecycle.draft
            ? requestTask?.description?.trim().isNotEmpty == true
                  ? requestTask!.description!.trim()
                  : requestDayEvent?.description?.trim().isNotEmpty == true
                  ? requestDayEvent!.description!.trim()
                  : invitation.description?.trim().isNotEmpty == true
                  ? invitation.description!.trim()
                  : title
            : context.l10n.meetingUpdateBody(title);
        if (!await _confirmMeetingEmailSend(
          context,
          recipients: recipients
              .map((recipient) => recipient.address)
              .toList(growable: false),
          body: body,
          attachmentName: title,
        )) {
          return;
        }
        if (!context.mounted) {
          return;
        }
        context.read<MeetingBloc>().add(
          MeetingRequestSubmitted(
            submissionId: const Uuid().v4(),
            meetingKey: meeting.key.value,
            model: model,
            visibleRecipients: recipients,
            subject: subject,
            body: body,
          ),
        );
      case _MeetingOrganizerAction.cancel:
        final body = context.l10n.meetingCancelBody(title);
        if (!await _confirmMeetingEmailSend(
          context,
          recipients: recipients
              .map((recipient) => recipient.address)
              .toList(growable: false),
          body: body,
          attachmentName: title,
        )) {
          return;
        }
        if (!context.mounted) {
          return;
        }
        context.read<MeetingBloc>().add(
          MeetingCancellationSubmitted(
            submissionId: const Uuid().v4(),
            meetingKey: meeting.key.value,
            visibleRecipients: recipients,
            subject: context.l10n.meetingCancelSubject(title),
            body: body,
          ),
        );
    }
  }
}

class _MeetingResponseButton extends StatelessWidget {
  const _MeetingResponseButton({
    required this.label,
    required this.status,
    required this.invitation,
    required this.loading,
    required this.disabled,
  });

  final String label;
  final CalendarParticipantStatus status;
  final MeetingInvitationData invitation;
  final bool loading;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return AxiButton.outline(
      size: AxiButtonSize.sm,
      loading: loading,
      onPressed: disabled ? null : () => _respond(context),
      child: Text(label),
    );
  }

  Future<void> _respond(BuildContext context) async {
    final meeting = invitation.meeting;
    final String title = invitation.title?.trim().isNotEmpty == true
        ? invitation.title!.trim()
        : meeting.key.uid;
    final body = switch (status) {
      CalendarParticipantStatus.accepted =>
        context.l10n.meetingResponseAcceptedBody(title),
      CalendarParticipantStatus.tentative =>
        context.l10n.meetingResponseTentativeBody(title),
      CalendarParticipantStatus.declined =>
        context.l10n.meetingResponseDeclinedBody(title),
      _ => throw ArgumentError.value(status, 'status'),
    };
    if (!await _confirmMeetingEmailSend(
      context,
      recipients: <String>[meeting.organizerAddress],
      body: body,
      attachmentName: title,
    )) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    context.read<MeetingBloc>().add(
      MeetingResponseSubmitted(
        submissionId: const Uuid().v4(),
        meetingKey: meeting.key.value,
        status: status,
        visibleRecipients: [
          EmailRecipientIntent(
            address: meeting.organizerAddress,
            displayName: invitation.scheduling?.organizer.commonName ?? '',
            shareSignatureEnabled: false,
            recipientKey: ComposerRecipientKey(
              'meeting:${meeting.key.value}:${meeting.organizerAddress}',
            ),
            sourceChatJid: meeting.sourceChatJid,
          ),
        ],
        subject: context.l10n.meetingResponseSubject(title),
        body: body,
      ),
    );
  }
}

CalendarModel? _calendarModelForMeeting(
  MeetingRecord meeting,
  CalendarModel calendarModel,
) {
  final itemId = meeting.scheduledItemId;
  if (itemId == null) {
    return null;
  }
  final task = calendarModel.tasks[itemId];
  if (task != null) {
    return CalendarModel.empty().addTask(task);
  }
  final dayEvent = calendarModel.dayEvents[itemId];
  return dayEvent == null ? null : CalendarModel.empty().addDayEvent(dayEvent);
}

Future<bool> _confirmMeetingEmailSend(
  BuildContext context, {
  required List<String> recipients,
  required String body,
  required String attachmentName,
}) async {
  if (!context.read<SettingsCubit>().state.emailSendConfirmationEnabled) {
    return true;
  }
  final decision = await confirmEmailSend(
    context,
    recipients: recipients,
    body: body,
    attachmentNames: <String>[attachmentName],
  );
  if (!context.mounted || decision == null || !decision.confirmed) {
    return false;
  }
  if (decision.dontShowAgain) {
    unawaited(
      fireAndForget(
        () => context.read<SettingsCubit>().toggleEmailSendConfirmation(false),
        operationName: 'MeetingInvitations.disableEmailSendConfirmation',
      ),
    );
  }
  return context.mounted;
}

List<CalendarAttendee> _meetingAttendees(CalendarModel model) {
  final task = model.tasks.values.firstOrNull;
  if (task != null) {
    return task.icsMeta?.attendees ?? const <CalendarAttendee>[];
  }
  return model.dayEvents.values.firstOrNull?.icsMeta?.attendees ??
      const <CalendarAttendee>[];
}

String _meetingStatusLabel(BuildContext context, MeetingLifecycle lifecycle) {
  return switch (lifecycle) {
    MeetingLifecycle.draft => context.l10n.meetingStatusDraft,
    MeetingLifecycle.needsAction => context.l10n.meetingStatusNeedsAction,
    MeetingLifecycle.accepted => context.l10n.meetingStatusAccepted,
    MeetingLifecycle.tentative => context.l10n.meetingStatusTentative,
    MeetingLifecycle.declined => context.l10n.meetingStatusDeclined,
    MeetingLifecycle.cancelled => context.l10n.meetingStatusCancelled,
    MeetingLifecycle.invalid => context.l10n.meetingStatusInvalid,
  };
}

AxiStatusChipTone _meetingStatusTone(MeetingLifecycle lifecycle) {
  return switch (lifecycle) {
    MeetingLifecycle.accepted => AxiStatusChipTone.success,
    MeetingLifecycle.needsAction ||
    MeetingLifecycle.tentative => AxiStatusChipTone.warning,
    MeetingLifecycle.invalid ||
    MeetingLifecycle.cancelled => AxiStatusChipTone.warning,
    MeetingLifecycle.draft ||
    MeetingLifecycle.declined => AxiStatusChipTone.neutral,
  };
}

String _meetingParticipantStatusLabel(
  BuildContext context,
  CalendarParticipantStatus? status,
) {
  return switch (status) {
    CalendarParticipantStatus.accepted =>
      context.l10n.calendarParticipantStatusAccepted,
    CalendarParticipantStatus.declined =>
      context.l10n.calendarParticipantStatusDeclined,
    CalendarParticipantStatus.tentative =>
      context.l10n.calendarParticipantStatusTentative,
    CalendarParticipantStatus.delegated =>
      context.l10n.calendarParticipantStatusDelegated,
    CalendarParticipantStatus.completed =>
      context.l10n.calendarParticipantStatusCompleted,
    CalendarParticipantStatus.inProcess =>
      context.l10n.calendarParticipantStatusInProcess,
    CalendarParticipantStatus.needsAction ||
    null => context.l10n.calendarParticipantStatusNeedsAction,
  };
}

String _meetingRangeLabel(
  BuildContext context, {
  required DateTime start,
  required DateTime? end,
  required bool allDay,
}) {
  final String startLabel = allDay
      ? TimeFormatter.formatFriendlyDate(start)
      : TimeFormatter.formatFriendlyDateTime(context.l10n, start);
  if (end == null) {
    return startLabel;
  }
  final String endLabel = allDay
      ? TimeFormatter.formatFriendlyDate(end)
      : TimeFormatter.formatFriendlyDateTime(context.l10n, end);
  return startLabel == endLabel
      ? startLabel
      : context.l10n.commonRangeLabel(startLabel, endLabel);
}
