// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/task/task_share_formatter.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/url_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/bloc/notification_request_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class MeetingStatusChip extends StatelessWidget {
  const MeetingStatusChip({super.key, required this.lifecycle});

  final MeetingLifecycle lifecycle;

  @override
  Widget build(BuildContext context) {
    return AxiStatusChip(
      label: meetingStatusLabel(context, lifecycle),
      tone: _meetingStatusTone(lifecycle),
    );
  }
}

class MeetingCard extends StatelessWidget {
  const MeetingCard({
    super.key,
    required this.meetingDetails,
    this.compact = false,
    this.action,
    this.compactSourceText,
    this.messageFooter,
    this.sourceMessage,
    this.responseRecipient,
    this.responseNotice,
    this.actionsEnabled = false,
    this.onResponse,
    this.onOpen,
    this.detailsActions,
    this.sourceAction,
    this.hasEnded = false,
  });

  final MeetingDetails meetingDetails;
  final bool compact;
  final MeetingActionState? action;
  final String? compactSourceText;
  final Widget? messageFooter;
  final MeetingMessage? sourceMessage;
  final ComposerRecipient? responseRecipient;
  final Widget? responseNotice;
  final bool actionsEnabled;
  final ValueChanged<CalendarParticipantStatus>? onResponse;
  final VoidCallback? onOpen;
  final Widget? detailsActions;
  final Widget? sourceAction;
  final bool hasEnded;

  @override
  Widget build(BuildContext context) {
    final details = meetingDetails;
    final sourceMessage = this.sourceMessage;
    if (compact &&
        sourceMessage?.method.isReply == true &&
        sourceMessage?.replyingAttendee?.status != null) {
      return _MeetingReplySummaryCard(
        message: sourceMessage!,
        footer: messageFooter,
        onOpen: onOpen,
      );
    }
    final source = compact ? sourceMessage : null;
    final schedule = source == null ? details.scheduling : source.scheduling;
    final sourceStart = schedule?.sourceStart;
    final zone = context.displayTimeZone;
    final rawStart = source == null ? details.start : source.start;
    final rawEnd = source == null ? details.end : source.end;
    final zoned =
        sourceStart != null && !sourceStart.isFloating && !sourceStart.isAllDay;
    final start = zoned && rawStart != null ? zone.display(rawStart) : rawStart;
    final end = zoned && rawEnd != null ? zone.display(rawEnd) : rawEnd;
    final String? location = details.location?.trim();
    final String? meetingUrl = details.url?.trim();
    final String? description = details.description?.trim();
    final attendees =
        details.scheduling?.attendees ?? const <CalendarAttendee>[];
    final bool responding =
        details.responseRequested &&
        action?.status.isSending == true &&
        action?.kind == MeetingActionKind.response;
    final bool canRespond =
        !hasEnded &&
        details.canSendResponse &&
        actionsEnabled &&
        onResponse != null;
    if (compact) {
      final meetingModel = sourceMessage?.scheduling.model;
      final sourceTask = meetingModel?.tasks.values.firstOrNull;
      final sourceEvent = meetingModel?.dayEvents.values.firstOrNull;
      final sourceMeta = sourceTask?.icsMeta ?? sourceEvent?.icsMeta;
      final String? compactDescription = sourceMessage == null
          ? description
          : sourceTask?.description ?? sourceEvent?.description;
      final String? presentedTitle = sourceMessage?.title ?? details.title;
      final String? title = presentedTitle?.trim().isNotEmpty == true
          ? presentedTitle!.trim()
          : sourceMessage == null
          ? context.l10n.meetingUntitledTitle
          : null;
      final currentRequest =
          source != null && details.isCurrentIncomingRequest(source);
      final lifecycle = source == null || currentRequest
          ? details.lifecycle
          : source.presentationLifecycle;
      return _CompactMeetingCard(
        footer: messageFooter,
        hasEnded: hasEnded,
        title: compactSourceText?.trim() == title ? null : title,
        lifecycle:
            source != null &&
                !currentRequest &&
                lifecycle == MeetingLifecycle.needsAction
            ? null
            : lifecycle,
        responseStatus: currentRequest ? details.responseStatus : null,
        range: start == null
            ? null
            : _meetingRangeLabel(
                context,
                start: start,
                end: end,
                allDay: source?.isAllDay ?? details.isAllDay,
              ),
        displayedTimeZone: zoned && start != null
            ? _meetingZoneLabel(context.l10n, start, end)
            : null,
        location: sourceMessage == null
            ? location
            : sourceTask?.location ?? sourceEvent?.location,
        description: compactSourceText?.trim() == compactDescription?.trim()
            ? null
            : compactDescription,
        conferences: sourceMessage == null
            ? details.conferences
            : sourceMeta?.attendeeConferences ?? const [],
        meetingUrl: sourceMessage == null ? meetingUrl : sourceMeta?.url,
        source: sourceMessage,
        latestLocalReply: currentRequest ? details.latestLocalReply : null,
        hasWarning:
            sourceMessage?.warnings.contains(
              CalendarSchedulingWarning.senderOrganizerMismatch,
            ) ??
            details.hasSenderIdentityWarning,
        action: action,
        responseRecipient: responseRecipient,
        responseNotice: source == null || currentRequest
            ? responseNotice
            : null,
        canRespond: canRespond,
        onResponse: onResponse,
        onOpen: onOpen,
      );
    }
    return _MeetingDetailsContent(
      details: details,
      start: start,
      end: end,
      sourceStart: sourceStart,
      location: location,
      meetingUrl: meetingUrl,
      description: description,
      attendees: attendees,
      action: action,
      responseRecipient: responseRecipient,
      responseNotice: responseNotice,
      canRespond: canRespond,
      responding: responding,
      onResponse: onResponse,
      detailsActions: detailsActions,
      sourceAction: sourceAction,
      hasEnded: hasEnded,
    );
  }
}

class CalendarAttachmentPreview extends StatelessWidget {
  const CalendarAttachmentPreview({super.key, required this.model});

  final CalendarModel model;

  @override
  Widget build(BuildContext context) {
    final zone = context.displayTimeZone;
    final schedules = model.tasks.values.map(
      (task) => model.resolveTaskSchedule(task).inDisplayTimeZone(zone),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.spacing.l,
      children: [
        for (final CalendarTask task in schedules)
          _CalendarAttachmentItem(
            title: task.title,
            description: task.description,
            start: task.scheduledTime,
            end: task.effectiveEndDate,
            endIsExclusive: task.icsMeta?.componentType?.isEvent == true,
            sourceStart: const CalendarIcsCodec().schedulingTaskStart(
              model.tasks[task.id]!,
              model.collection,
            ),
            collection: model.collection,
            allDay: false,
            location: task.location,
            meta: task.icsMeta,
            recurrence: task.effectiveRecurrence,
            deadline: task.deadline,
            checklist: task.checklist,
          ),
        for (final DayEvent event in model.dayEvents.values)
          _CalendarAttachmentItem(
            title: event.title,
            description: event.description,
            start: event.startDate,
            end: event.endDate,
            allDay: true,
            location: event.location,
            meta: event.icsMeta,
            recurrence: event.recurrence,
          ),
      ],
    );
  }
}

class _CalendarAttachmentItem extends StatelessWidget {
  const _CalendarAttachmentItem({
    required this.title,
    required this.description,
    required this.start,
    required this.end,
    required this.allDay,
    required this.location,
    required this.meta,
    required this.recurrence,
    this.sourceStart,
    this.collection,
    this.deadline,
    this.checklist = const [],
    this.endIsExclusive = false,
  });

  final String title;
  final String? description;
  final DateTime? start;
  final DateTime? end;
  final bool endIsExclusive;
  final bool allDay;
  final String? location;
  final CalendarIcsMeta? meta;
  final RecurrenceRule? recurrence;
  final CalendarDateTime? sourceStart;
  final CalendarCollection? collection;
  final DateTime? deadline;
  final List<TaskChecklistItem> checklist;

  @override
  Widget build(BuildContext context) {
    final allDay = this.allDay || sourceStart?.isAllDay == true;
    final displayedEnd = allDay && endIsExclusive
        ? end?.addCalendarDays(-1)
        : end;
    final organizer = meta?.organizer;
    final conferences =
        meta?.attendeeConferences ?? const <CalendarConference>[];
    final attendees = meta?.attendees ?? const <CalendarAttendee>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectableText(
          title.trim().isEmpty ? context.l10n.meetingUntitledTitle : title,
          style: context.textTheme.pageTitle,
        ),
        if (meta?.status?.isCancelled == true) ...[
          SizedBox(height: context.spacing.s),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: MeetingStatusChip(lifecycle: MeetingLifecycle.cancelled),
          ),
        ],
        SizedBox(height: context.spacing.l),
        if (start != null)
          _MeetingSection(
            title: context.l10n.meetingWhenLabel,
            child: _MeetingScheduleSummary(
              range: _meetingRangeLabel(
                context,
                start: start!,
                end: displayedEnd,
                allDay: allDay,
              ),
              displayedStart: start!,
              displayedEnd: displayedEnd,
              sourceStart: sourceStart,
              collection: collection,
              allDay: allDay,
              recurring: recurrence != null && !recurrence!.isNone,
              recurrence: recurrence,
            ),
          ),
        if (location?.trim().isNotEmpty == true ||
            meta?.url?.trim().isNotEmpty == true ||
            conferences.isNotEmpty)
          _MeetingSection(
            title: context.l10n.meetingWhereLabel,
            child: _MeetingPlaceDetails(
              location: location,
              meetingUrl: meta?.url,
              conferences: conferences,
            ),
          ),
        if (description?.trim().isNotEmpty == true)
          _MeetingSection(
            title: context.l10n.meetingDescriptionFieldLabel,
            child: SelectableText(
              description!,
              style: context.textTheme.fieldInput,
            ),
          ),
        if (deadline != null)
          _MeetingSection(
            title: context.l10n.calendarFragmentDueLabel,
            child: SelectableText(
              TimeFormatter.formatFriendlyDateTime(context.l10n, deadline!),
              style: context.textTheme.fieldInput,
            ),
          ),
        if (checklist.isNotEmpty)
          _MeetingSection(
            title: context.l10n.calendarChecklistTitle,
            child: AxiSelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.spacing.s,
                children: [
                  for (final item in checklist)
                    Semantics(
                      checked: item.isCompleted,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            item.isCompleted
                                ? Icons.check_box_outlined
                                : Icons.check_box_outline_blank,
                            size: context.sizing.menuItemIconSize,
                            color: context.colorScheme.mutedForeground,
                          ),
                          SizedBox(width: context.spacing.s),
                          Expanded(
                            child: Text(
                              item.label,
                              style: context.textTheme.fieldInput,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (organizer != null) ...[
          _MeetingOrganizerSummary(
            organizer: organizer,
            address: organizer.address,
          ),
          SizedBox(height: context.spacing.m),
        ],
        if (attendees.isNotEmpty)
          _MeetingSection(
            title: context.l10n.meetingAttendeesTitle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.spacing.m,
              children: [
                for (final attendee in attendees)
                  _MeetingAttendeeSummary(
                    attendee: attendee,
                    showStatus: meta?.status?.isCancelled != true,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MeetingDetailsContent extends StatelessWidget {
  const _MeetingDetailsContent({
    required this.details,
    required this.start,
    required this.end,
    required this.sourceStart,
    required this.location,
    required this.meetingUrl,
    required this.description,
    required this.attendees,
    required this.action,
    required this.responseRecipient,
    required this.responseNotice,
    required this.canRespond,
    required this.responding,
    required this.onResponse,
    required this.detailsActions,
    required this.sourceAction,
    required this.hasEnded,
  });

  final MeetingDetails details;
  final DateTime? start;
  final DateTime? end;
  final CalendarDateTime? sourceStart;
  final String? location;
  final String? meetingUrl;
  final String? description;
  final List<CalendarAttendee> attendees;
  final MeetingActionState? action;
  final ComposerRecipient? responseRecipient;
  final Widget? responseNotice;
  final bool canRespond;
  final bool responding;
  final ValueChanged<CalendarParticipantStatus>? onResponse;
  final Widget? detailsActions;
  final Widget? sourceAction;
  final bool hasEnded;

  @override
  Widget build(BuildContext context) {
    final showLifecycle = details.lifecycle.showWithSchedule(
      hasEnded: hasEnded,
    );
    final model = details.scheduling?.model;
    final task = model?.tasks.values.firstOrNull;
    final Widget? failure =
        action?.status.isFailure == true && !action!.hasUnknownResponseOutcome
        ? MeetingActionFailure(
            action: action!,
            recipientLabels:
                action!.kind == MeetingActionKind.response &&
                    responseRecipient != null
                ? meetingComposerRecipientLabels(context.l10n, [
                    responseRecipient!,
                  ])
                : meetingComposerRecipientLabels(
                    context.l10n,
                    attendees.map(_recipientFromAttendee),
                  ),
          )
        : null;
    final Widget actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (details.lifecycle == MeetingLifecycle.invalid ||
            details.scheduling == null)
          _MeetingNotice(
            iconData: Icons.info_outline,
            message: context.l10n.meetingInvitationUnsupported,
          ),
        if (details.hasSenderIdentityWarning)
          _MeetingNotice(
            iconData: Icons.shield_outlined,
            message: context.l10n.meetingRelayWarning,
          ),
        if (canRespond)
          _MeetingSection(
            title: details.responseRequested
                ? context.l10n.meetingInvitationStatusLabel
                : context.l10n.meetingAttendanceTitle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.spacing.s,
              children: [
                _MeetingResponseControl(
                  reviewedRequest: details.requestSource?.scheduling,
                  responseStatus: details.responseStatus,
                  latestLocalReply: details.latestLocalReply,
                  action: action,
                  loading: responding,
                  busy: action?.status.isSending == true,
                  onResponse: onResponse!,
                ),
                ?responseNotice,
                _MeetingResponseFeedback(
                  reply: details.latestLocalReply,
                  action: action,
                  failure: failure,
                ),
              ],
            ),
          ),
        if (!canRespond &&
            details.canSendResponse &&
            (showLifecycle ||
                details.latestLocalReply != null ||
                action != null))
          _MeetingSection(
            title: details.responseRequested
                ? context.l10n.meetingInvitationStatusLabel
                : context.l10n.meetingAttendanceTitle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.spacing.s,
              children: [
                if (showLifecycle)
                  MeetingStatusChip(lifecycle: details.lifecycle),
                ?responseNotice,
                _MeetingResponseFeedback(
                  reply: details.latestLocalReply,
                  action: action,
                  failure: failure,
                ),
              ],
            ),
          ),
        if (!details.canSendResponse && failure != null)
          Padding(
            padding: EdgeInsets.only(bottom: context.spacing.m),
            child: failure,
          ),
      ],
    );
    final Widget? scheduleStatus = hasEnded || !details.canSendResponse
        ? Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hasEnded)
                Text(
                  context.l10n.meetingStatusPast,
                  style: context.textTheme.fieldLabel,
                ),
              if (hasEnded) ?detailsActions,
              if (!details.canSendResponse && showLifecycle)
                MeetingStatusChip(lifecycle: details.lifecycle),
            ],
          )
        : null;
    final summary = <Widget>[
      if (start case final displayedStart?)
        _MeetingScheduleSummary(
          range: _meetingRangeLabel(
            context,
            start: displayedStart,
            end: end,
            allDay: details.isAllDay,
          ),
          status: scheduleStatus,
          displayedStart: displayedStart,
          displayedEnd: end,
          sourceStart: sourceStart,
          collection: model?.collection,
          allDay: details.isAllDay,
          recurring: details.isRecurring,
          recurrence:
              task?.effectiveRecurrence ??
              model?.dayEvents.values.firstOrNull?.recurrence,
        )
      else if (scheduleStatus != null)
        _MeetingSummaryLine(child: scheduleStatus),
      if (location?.trim().isNotEmpty == true ||
          meetingUrl?.trim().isNotEmpty == true ||
          details.conferences.isNotEmpty)
        _MeetingPlaceDetails(
          location: location,
          meetingUrl: meetingUrl,
          conferences: details.conferences,
        ),
      if (detailsActions case final actions? when !hasEnded)
        _MeetingSummaryLine(child: actions),
    ];
    final reminders =
        details.lifecycle != MeetingLifecycle.invalid &&
            (details.role.canManage || details.role.canRespond)
        ? MeetingLocalReminders(
            key: ValueKey(details.key.value),
            meetingKey: details.key.value,
          )
        : null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.isNotEmpty) ...[
          AxiModalSurface(
            padding: EdgeInsets.all(context.spacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.spacing.m,
              children: summary,
            ),
          ),
          SizedBox(height: context.spacing.m),
        ],
        _MeetingSection(
          title: context.l10n.meetingPeopleLabel,
          child: _MeetingPeople(
            hasEnded: hasEnded,
            details: details,
            attendees: attendees,
            sourceAction: sourceAction,
          ),
        ),
        if (description?.trim().isNotEmpty == true)
          _MeetingSection(
            title: context.l10n.meetingDescriptionFieldLabel,
            child: AxiSelectionArea(
              child: Text(description!, style: context.textTheme.fieldInput),
            ),
          ),
        if (canRespond && reminders != null)
          _MeetingColumns(first: actions, second: reminders)
        else ...[
          actions,
          ?reminders,
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedHeight
          ? SingleChildScrollView(primary: false, child: content)
          : content,
    );
  }
}

class MeetingLocalReminders extends StatelessWidget {
  const MeetingLocalReminders({super.key, required this.meetingKey});

  final String meetingKey;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      ({MeetingDetails? meeting, MeetingActionState? action, bool ended})
    >(
      selector: (state) => (
        meeting: state.meetingForKey(meetingKey),
        ended: state.endedMeetingKeys.contains(meetingKey),
        action: state.actionFor('reminder:$meetingKey'),
      ),
      builder: (context, presentation) {
        final meeting = presentation.meeting;
        if (meeting == null) return const SizedBox.shrink();
        if (presentation.ended) {
          if (presentation.action?.status.isSending == true) {
            return const AxiProgressIndicator();
          }
          if (presentation.action?.status.isFailure == true) {
            return AxiErrorText(context.l10n.meetingReminderNotSaved);
          }
          return const SizedBox.shrink();
        }
        final preferences = presentation.action?.status.isFailure == true
            ? presentation.action!.reminders ?? meeting.effectiveReminders
            : meeting.effectiveReminders;
        return _MeetingSection(
          title: context.l10n.meetingLocalRemindersTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!meeting.canEdit && !meeting.canSendResponse) ...[
                Text(
                  meetingStatusLabel(context, meeting.lifecycle),
                  style: context.textTheme.supporting,
                ),
                SizedBox(height: context.spacing.s),
              ],
              ReminderPreferencesField(
                value: preferences,
                showHeader: false,
                referenceStart: meeting.start,
                startAvailable: meeting.start != null,
                deadlineAvailable: false,
                enabled:
                    (meeting.canEdit || meeting.canSendResponse) &&
                    presentation.action?.status.isSending != true,
                onPermissionRequested: () => context
                    .read<NotificationRequestCubit>()
                    .requestReminderPermissions(),
                onChanged: (value, _) => context.read<MeetingBloc>().add(
                  MeetingReminderPreferencesChanged(
                    meetingKey: meeting.key.value,
                    reminders: value,
                  ),
                ),
              ),
              if (presentation.action?.status.isFailure == true) ...[
                SizedBox(height: context.spacing.s),
                Text(
                  context.l10n.meetingReminderSaveFailed,
                  style: context.textTheme.small.copyWith(
                    color: context.colorScheme.destructive,
                  ),
                ),
                AxiButton.ghost(
                  onPressed: () => context.read<MeetingBloc>().add(
                    MeetingReminderPreferencesChanged(
                      meetingKey: meeting.key.value,
                      reminders: preferences,
                    ),
                  ),
                  child: Text(context.l10n.commonRetry),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MeetingSection extends StatelessWidget {
  const _MeetingSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AxiSelectionArea(
            child: Text(title, style: context.textTheme.fieldLabelSecondary),
          ),
          SizedBox(height: context.spacing.s),
          child,
        ],
      ),
    );
  }
}

class _MeetingPlaceDetails extends StatelessWidget {
  const _MeetingPlaceDetails({
    required this.location,
    required this.meetingUrl,
    required this.conferences,
  });

  final String? location;
  final String? meetingUrl;
  final List<CalendarConference> conferences;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.spacing.m,
      children: [
        if (location?.trim().isNotEmpty == true)
          _MeetingSummaryLine(
            iconData: Icons.location_on_outlined,
            heading: Text(
              context.l10n.meetingLocationFieldLabel,
              style: context.textTheme.metadata,
            ),
            child: SelectableText(
              location!,
              style: context.textTheme.fieldInput,
            ),
          ),
        if (conferences.isNotEmpty)
          _MeetingSummaryLine(
            iconData: Icons.videocam_outlined,
            heading: Text(
              context.l10n.meetingConferenceLabel,
              style: context.textTheme.metadata,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.spacing.s,
              children: [
                for (final conference in conferences)
                  MeetingConferenceLink(conference: conference),
              ],
            ),
          ),
        if (meetingUrl?.trim().isNotEmpty == true)
          _MeetingSummaryLine(
            iconData: Icons.link_outlined,
            heading: Text(
              context.l10n.meetingEventPageLabel,
              style: context.textTheme.metadata,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AxiLink(
                text: meetingUrl!,
                link: meetingUrl!,
                inline: true,
              ),
            ),
          ),
      ],
    );
  }
}

class _MeetingMissingDetail extends StatelessWidget {
  const _MeetingMissingDetail();

  @override
  Widget build(BuildContext context) =>
      Text(context.l10n.calendarNone, style: context.textTheme.supporting);
}

class MeetingConferenceLink extends StatefulWidget {
  const MeetingConferenceLink({super.key, required this.conference});

  final CalendarConference conference;

  @override
  State<MeetingConferenceLink> createState() => _MeetingConferenceLinkState();
}

class _MeetingConferenceLinkState extends State<MeetingConferenceLink> {
  Future<void>? _opening;

  Future<void> _open() async {
    final pending = _opening;
    if (pending != null) return await pending;
    final uri = widget.conference.uri.toString();
    final report = assessLinkSafety(raw: uri, kind: LinkSafetyKind.message);
    final operation = report?.isSafe == true
        ? openAxiLink(context, link: uri)
        : Clipboard.setData(ClipboardData(text: uri));
    setState(() {
      _opening = operation;
    });
    try {
      await operation;
      if (mounted && report?.isSafe != true) {
        FeedbackSystem.showSuccess(
          context,
          context.l10n.chatCopySuccessMessage,
        );
      }
    } finally {
      if (mounted && identical(_opening, operation)) {
        setState(() => _opening = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conference = widget.conference;
    final report = assessLinkSafety(
      raw: conference.uri.toString(),
      kind: LinkSafetyKind.message,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (conference.label case final label?) ...[
          AxiSelectionArea(
            child: Text(label, style: context.textTheme.fieldLabel),
          ),
          SizedBox(height: context.spacing.xs),
        ],
        AxiButton.secondary(
          constrainChild: true,
          semanticLink: report?.isSafe == true ? conference.uri : null,
          leading: Icon(
            report?.isSafe != true
                ? Icons.copy_outlined
                : conference.isVideo
                ? Icons.videocam_outlined
                : Icons.open_in_new,
            size: context.sizing.menuItemIconSize,
          ),
          onPressed: _opening == null ? _open : null,
          child: Text(
            report?.isSafe == true
                ? context.l10n.meetingJoinConference
                : context.l10n.chatActionCopy,
          ),
        ),
        SizedBox(height: context.spacing.xs),
        if (conference.isPhone) ...[
          Text(
            context.l10n.meetingDialInLabel,
            style: context.textTheme.metadata,
          ),
          SizedBox(height: context.spacing.xs),
        ],
        SelectableText(
          conference.uri.toString(),
          style: context.textTheme.supporting,
        ),
      ],
    );
  }
}

class _MeetingColumns extends StatelessWidget {
  const _MeetingColumns({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minimum = MediaQuery.textScalerOf(
          context,
        ).scale(context.sizing.desktopPrimaryPaneMinWidth);
        final columnWidth = (constraints.maxWidth - spacing.l) / 2;
        final width = columnWidth >= minimum
            ? columnWidth
            : constraints.maxWidth;
        return Wrap(
          spacing: spacing.l,
          runSpacing: spacing.m,
          children: [
            SizedBox(width: width, child: first),
            SizedBox(width: width, child: second),
          ],
        );
      },
    );
  }
}

class _MeetingPeople extends StatefulWidget {
  const _MeetingPeople({
    required this.hasEnded,
    required this.details,
    required this.attendees,
    required this.sourceAction,
  });

  final MeetingDetails details;
  final List<CalendarAttendee> attendees;
  final Widget? sourceAction;
  final bool hasEnded;

  @override
  State<_MeetingPeople> createState() => _MeetingPeopleState();
}

class _MeetingPeopleState extends State<_MeetingPeople> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final int visibleCount = _expanded
        ? widget.attendees.length
        : widget.attendees.length > 5
        ? 5
        : widget.attendees.length;
    return _MeetingColumns(
      first: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MeetingOrganizerSummary(
            organizer: widget.details.scheduling?.organizer,
            address: widget.details.organizerAddress,
          ),
          if (widget.sourceAction case final sourceAction?)
            _MeetingSummaryLine(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: sourceAction,
              ),
            ),
          if (!widget.details.role.canManage) ...[
            SizedBox(height: context.spacing.m),
            _MeetingSummaryLine(
              iconData: Icons.alternate_email,
              heading: Text(
                context.l10n.meetingLocalAccountLabel,
                style: context.textTheme.metadata,
              ),
              child: SelectableText(
                widget.details.localAccountAddress,
                style: context.textTheme.accountLabel,
              ),
            ),
          ],
        ],
      ),
      second: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: context.sizing.menuItemIconSize + context.spacing.s,
            ),
            child: Text(
              context.l10n.meetingAttendeesTitle,
              style: context.textTheme.metadata,
            ),
          ),
          if (widget.attendees.isEmpty) ...[
            SizedBox(height: context.spacing.s),
            const _MeetingMissingDetail(),
          ],
          for (final (index, attendee)
              in widget.attendees.take(visibleCount).indexed) ...[
            SizedBox(
              height: index == 0 ? context.spacing.xxs : context.spacing.s,
            ),
            _MeetingAttendeeSummary(
              attendee: attendee,
              showStatus:
                  attendee.status != CalendarParticipantStatus.needsAction ||
                  (!widget.hasEnded &&
                      widget.details.lifecycle != MeetingLifecycle.cancelled),
            ),
          ],
          if (widget.attendees.length > 5) ...[
            SizedBox(height: context.spacing.s),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AxiButton.ghost(
                size: AxiButtonSize.sm,
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded
                      ? context.l10n.recipientsCollapse
                      : context.l10n.commonAndMoreLabel(
                          widget.attendees.length - visibleCount,
                        ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MeetingNotice extends StatelessWidget {
  const _MeetingNotice({required this.iconData, required this.message});

  final IconData iconData;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: context.spacing.m),
      child: _MeetingSummaryLine(
        iconData: iconData,
        foregroundColor: context.colorScheme.warning,
        child: Text(
          message,
          style: context.textTheme.small.copyWith(
            color: context.colorScheme.warning,
          ),
        ),
      ),
    );
  }
}

String _meetingZoneLabel(
  AppLocalizations l10n,
  DateTime start,
  DateTime? end,
) => end != null && end.timeZoneName != start.timeZoneName
    ? l10n.commonRangeLabel(start.timeZoneName, end.timeZoneName)
    : start.timeZoneName;

class _MeetingScheduleSummary extends StatelessWidget {
  const _MeetingScheduleSummary({
    required this.range,
    required this.displayedStart,
    required this.displayedEnd,
    required this.sourceStart,
    required this.collection,
    required this.allDay,
    required this.recurring,
    required this.recurrence,
    this.status,
  });

  final String range;
  final Widget? status;
  final DateTime displayedStart;
  final DateTime? displayedEnd;
  final CalendarDateTime? sourceStart;
  final CalendarCollection? collection;
  final bool allDay;
  final bool recurring;
  final RecurrenceRule? recurrence;

  @override
  Widget build(BuildContext context) {
    final rule = recurrence;
    final source = sourceStart;
    final invitationStart = source == null
        ? null
        : const CalendarIcsCodec().schedulingWallTimeForSource(
            instant: displayedStart,
            source: source,
            collection: collection,
          );
    final end = displayedEnd;
    final invitationEnd =
        end == null || source == null || invitationStart == null
        ? null
        : const CalendarIcsCodec().schedulingWallTimeForSource(
            instant: end,
            source: source,
            collection: collection,
          );
    final String? displayedZone = allDay || source == null || source.isFloating
        ? null
        : _meetingZoneLabel(context.l10n, displayedStart, end);
    final recurrenceLabel = rule == null
        ? null
        : TaskShareFormatter.describeRecurrence(
            context.l10n,
            rule,
            DateTime.now(),
          );
    final supportingDetails = <Widget>[
      if (allDay)
        Text(context.l10n.meetingAllDayLabel, style: context.textTheme.small),
      if (!allDay && source?.isFloating == true)
        Text(
          context.l10n.meetingFloatingTimeLabel,
          style: context.textTheme.small,
        ),
      if (!allDay &&
          source != null &&
          invitationStart != null &&
          (end == null || invitationEnd != null) &&
          (invitationStart.offset != displayedStart.timeZoneOffset ||
              (invitationEnd != null &&
                  end != null &&
                  invitationEnd.offset != end.timeZoneOffset)))
        Text(
          context.l10n.meetingInvitationTimeLabel(
            _meetingRangeLabel(
              context,
              start: invitationStart.wallTime,
              end: invitationEnd?.wallTime,
              startOffset: invitationStart.offset,
              endOffset: invitationEnd?.offset,
              allDay: false,
            ),
            source.tzid ?? invitationStart.wallTime.timeZoneName,
          ),
          style: context.textTheme.supporting,
        ),
      if (recurring)
        Text(
          recurrenceLabel == null
              ? context.l10n.calendarRepeatLabel
              : context.l10n.commonRangeLabel(
                  context.l10n.calendarRepeatLabel,
                  recurrenceLabel.trim(),
                ),
          style: context.textTheme.small,
        ),
      ?status,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.spacing.xxs,
      children: [
        _MeetingSummaryLine(
          iconData: Icons.event_outlined,
          child: Text(
            displayedZone == null ? range : '$range $displayedZone',
            style: context.textTheme.sectionTitle,
          ),
        ),
        if (supportingDetails.isNotEmpty)
          _MeetingSummaryLine(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.spacing.xxs,
              children: supportingDetails,
            ),
          ),
      ],
    );
  }
}

class _MeetingSummaryLine extends StatelessWidget {
  const _MeetingSummaryLine({
    required this.child,
    this.iconData,
    this.foregroundColor,
    this.heading,
  });

  final IconData? iconData;
  final Widget child;
  final Color? foregroundColor;
  final Widget? heading;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (iconData case final icon?)
          Icon(
            icon,
            size: context.sizing.menuItemIconSize,
            color: foregroundColor ?? context.colorScheme.mutedForeground,
          )
        else
          SizedBox.square(dimension: context.sizing.menuItemIconSize),
        SizedBox(width: context.spacing.s),
        Expanded(child: AxiSelectionArea(child: child)),
      ],
    );
    final heading = this.heading;
    if (heading == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.spacing.xxs,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: context.sizing.menuItemIconSize + context.spacing.s,
          ),
          child: heading,
        ),
        row,
      ],
    );
  }
}

class _MeetingOrganizerSummary extends StatelessWidget {
  const _MeetingOrganizerSummary({
    required this.organizer,
    required this.address,
  });

  final CalendarOrganizer? organizer;
  final String address;

  @override
  Widget build(BuildContext context) {
    final name = organizer?.commonName;

    return _MeetingSummaryLine(
      iconData: Icons.person_outlined,
      heading: Text(
        context.l10n.meetingOrganizerTitle,
        style: context.textTheme.metadata,
      ),
      child: Wrap(
        spacing: context.spacing.s,
        runSpacing: context.spacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (name != null && name.trim().isNotEmpty)
            Text(name, style: context.textTheme.fieldLabel),
          SelectableText(address, style: context.textTheme.accountLabel),
        ],
      ),
    );
  }
}

class _MeetingAttendeeSummary extends StatelessWidget {
  const _MeetingAttendeeSummary({
    required this.attendee,
    this.showStatus = true,
  });

  final CalendarAttendee attendee;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final role = attendee.role;
    final status = showStatus ? attendee.status : null;
    return _MeetingSummaryLine(
      iconData: Icons.person_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(attendee.displayName, style: (context.textTheme.fieldLabel)),
          if (attendee.displayName != attendee.address)
            Text(attendee.address, style: context.textTheme.supporting),
          if (role != null || status != null) ...[
            SizedBox(height: context.spacing.xs),
            Wrap(
              spacing: context.spacing.s,
              runSpacing: context.spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (role != null)
                  Text(
                    meetingParticipantRoleLabel(context, role),
                    style: context.textTheme.muted,
                  ),
                if (status != null)
                  AxiStatusChip(
                    label: _meetingParticipantStatusLabel(context, status),
                    tone: _meetingParticipantStatusTone(status),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactMeetingCard extends StatelessWidget {
  const _CompactMeetingCard({
    this.footer,
    required this.title,
    required this.lifecycle,
    required this.hasEnded,
    required this.responseStatus,
    required this.range,
    required this.displayedTimeZone,
    required this.location,
    required this.description,
    required this.conferences,
    required this.meetingUrl,
    required this.source,
    required this.latestLocalReply,
    required this.hasWarning,
    required this.action,
    required this.responseRecipient,
    required this.responseNotice,
    required this.canRespond,
    required this.onResponse,
    required this.onOpen,
  });

  final String? title;
  final Widget? footer;
  final MeetingLifecycle? lifecycle;
  final bool hasEnded;
  final CalendarParticipantStatus? responseStatus;
  final String? range;
  final String? displayedTimeZone;
  final String? location;
  final String? description;
  final List<CalendarConference> conferences;
  final String? meetingUrl;
  final MeetingMessage? source;
  final MeetingMessage? latestLocalReply;
  final bool hasWarning;
  final MeetingActionState? action;
  final ComposerRecipient? responseRecipient;
  final Widget? responseNotice;
  final bool canRespond;
  final ValueChanged<CalendarParticipantStatus>? onResponse;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      padding: EdgeInsets.all(context.spacing.m),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.spacing.s,
        children: [
          if (title != null)
            Row(
              children: [
                Icon(
                  Icons.groups_outlined,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.mutedForeground,
                ),
                SizedBox(width: context.spacing.s),
                Expanded(
                  child: Text(
                    title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.sectionTitle,
                  ),
                ),
              ],
            ),
          if (range case final schedule?)
            _MeetingSummaryLine(
              iconData: Icons.schedule_outlined,
              child: Text(
                displayedTimeZone == null
                    ? schedule
                    : context.l10n.commonRangeLabel(
                        schedule,
                        displayedTimeZone!,
                      ),
                style: context.textTheme.label,
              ),
            ),
          if (hasEnded)
            _MeetingSummaryLine(
              child: Text(
                context.l10n.meetingStatusPast,
                style: context.textTheme.fieldLabel,
              ),
            ),
          if (lifecycle case final status?
              when !canRespond && status.showWithSchedule(hasEnded: hasEnded))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                liveRegion: true,
                child: MeetingStatusChip(lifecycle: status),
              ),
            ),
          if (location case final place? when place.trim().isNotEmpty)
            _MeetingSummaryLine(
              iconData: Icons.location_on_outlined,
              child: Text(place, style: context.textTheme.small),
            ),
          if (description case final summary? when summary.trim().isNotEmpty)
            Text(
              summary.trim(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.small,
            ),
          for (final conference in conferences)
            MeetingConferenceLink(conference: conference),
          if (conferences.isEmpty)
            if (meetingUrl case final url? when url.trim().isNotEmpty)
              AxiLink(text: context.l10n.meetingEventPageLabel, link: url),
          if (source case final message? when message.authoredLocally)
            _MeetingEmailDeliveryNotice(message: message),
          if (hasWarning)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.warning,
                ),
                SizedBox(width: context.spacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.meetingRelayWarning,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.small.copyWith(
                      color: context.colorScheme.warning,
                    ),
                  ),
                ),
              ],
            ),
          ?responseNotice,
          if (source case final request? when request.method.isRequest)
            _MeetingOrganizerSummary(
              organizer: request.scheduling.organizer,
              address: request.scheduling.organizer.address,
            ),
          if (canRespond)
            _MeetingResponseControl(
              reviewedRequest: source?.scheduling,
              responseStatus: responseStatus,
              latestLocalReply: latestLocalReply,
              action: action,
              loading:
                  action?.kind == MeetingActionKind.response &&
                  action?.status.isSending == true,
              busy: action?.status.isSending == true,
              onResponse: onResponse!,
            ),
          if (canRespond || latestLocalReply != null || action != null)
            _MeetingResponseFeedback(
              reply: latestLocalReply,
              action: action,
              failure:
                  action?.status.isFailure == true &&
                      !action!.hasUnknownResponseOutcome
                  ? MeetingActionFailure(
                      action: action!,
                      recipientLabels: responseRecipient == null
                          ? const <ComposerRecipientKey, String>{}
                          : meetingComposerRecipientLabels(
                              context.l10n,
                              <ComposerRecipient>[responseRecipient!],
                            ),
                    )
                  : null,
            ),
          if (onOpen != null) _MeetingDetailsButton(onPressed: onOpen!),
          ?footer,
        ],
      ),
    );
  }
}

class MeetingActionCard extends StatefulWidget {
  const MeetingActionCard({
    super.key,
    required this.meetingDetails,
    this.compact = false,
    this.actionsEnabled = true,
    this.compactSourceText,
    this.messageFooter,
    this.sourceMessage,
    this.onOpen,
    this.detailsActions,
    this.sourceAction,
  });

  final MeetingDetails meetingDetails;
  final bool compact;
  final bool actionsEnabled;
  final String? compactSourceText;
  final Widget? messageFooter;
  final MeetingMessage? sourceMessage;
  final VoidCallback? onOpen;
  final Widget? detailsActions;
  final Widget? sourceAction;

  @override
  State<MeetingActionCard> createState() => _MeetingActionCardState();
}

class _MeetingActionCardState extends State<MeetingActionCard> {
  CalendarParticipantStatus? _confirmingResponse;
  Object? _responseAttemptId;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      ({
        MeetingActionState? action,
        bool canSend,
        bool responseInFlight,
        bool hasEnded,
        bool? sourceEnded,
      })
    >(
      selector: (state) {
        final action = state.actionFor(widget.meetingDetails.key.value);
        return (
          action: _relevantAction(action),
          canSend: state.canSendFromAccount(
            widget.meetingDetails.key.deltaAccountId,
          ),
          responseInFlight:
              action?.kind == MeetingActionKind.response &&
              action?.status.isSending == true,
          sourceEnded: widget.compact && widget.sourceMessage != null
              ? state.sourceHasEnded(widget.sourceMessage!)
              : null,
          hasEnded: state.endedMeetingKeys.contains(
            widget.meetingDetails.key.value,
          ),
        );
      },
      builder: (context, presentation) {
        final ComposerRecipient? responseRecipient =
            widget.meetingDetails.canSendResponse
            ? ComposerRecipient(
                target: Contact.address(
                  address: widget.meetingDetails.organizerAddress,
                  displayName:
                      widget.meetingDetails.scheduling?.organizer.commonName ??
                      '',
                  transport: MessageTransport.email,
                ),
                pinned: true,
              )
            : null;
        final card = MeetingCard(
          responseNotice: presentation.hasEnded
              ? null
              : widget.meetingDetails.canSendResponse &&
                    widget.meetingDetails.responseRequested &&
                    !presentation.canSend
              ? _MeetingNotice(
                  iconData: Icons.info_outline,
                  message: context.l10n.meetingExternalMailboxUnavailable(
                    widget.meetingDetails.localAccountAddress,
                  ),
                )
              : widget.meetingDetails.canSendResponse &&
                    !widget.meetingDetails.responseRequested
              ? Text(
                  widget.meetingDetails.privateAttendance == null
                      ? context.l10n.meetingPrivateAttendanceHint
                      : context.l10n.meetingOrganizerNotNotified,
                  style: context.textTheme.small,
                )
              : null,
          detailsActions: widget.detailsActions,
          sourceAction: widget.sourceAction,
          hasEnded: presentation.sourceEnded ?? presentation.hasEnded,
          meetingDetails: widget.meetingDetails,
          compact: widget.compact,
          messageFooter: widget.messageFooter,
          action: presentation.action,
          compactSourceText: widget.compactSourceText,
          sourceMessage: widget.sourceMessage,
          responseRecipient: responseRecipient,
          actionsEnabled:
              widget.actionsEnabled &&
              !presentation.hasEnded &&
              (presentation.canSend ||
                  (widget.meetingDetails.canSendResponse &&
                      !widget.meetingDetails.responseRequested)) &&
              (!presentation.responseInFlight ||
                  presentation.action?.status.isSending == true) &&
              _confirmingResponse == null,
          onResponse: responseRecipient == null
              ? null
              : (status) => _sendResponse(status, responseRecipient),
          onOpen: widget.onOpen,
        );
        return BlocListener<MeetingBloc, MeetingState>(
          listener: (context, state) {
            final attemptId = _responseAttemptId;
            if (attemptId == null ||
                state
                        .actionFor(widget.meetingDetails.key.value)
                        ?.rejectedResponseAttemptId !=
                    attemptId) {
              return;
            }
            _responseAttemptId = null;
            FeedbackSystem.showError(
              context,
              context.l10n.meetingReviewOutdated,
            );
          },
          child: card,
        );
      },
    );
  }

  MeetingActionState? _relevantAction(MeetingActionState? action) {
    if (action?.kind == MeetingActionKind.response &&
        action?.isForResponseRequest(
              widget.meetingDetails.requestSource?.scheduling,
            ) !=
            true) {
      return null;
    }
    if (widget.compact) {
      final MeetingMessage? sourceMessage = widget.sourceMessage;
      return sourceMessage != null &&
              widget.meetingDetails.isCurrentIncomingRequest(sourceMessage) &&
              action?.kind.isResponse == true
          ? action
          : null;
    }
    if (widget.meetingDetails.role.canRespond) {
      return action?.kind.isResponse == true ? action : null;
    }
    return action?.kind == MeetingActionKind.cancellation ? action : null;
  }

  Future<void> _sendResponse(
    CalendarParticipantStatus status,
    ComposerRecipient organizer,
  ) async {
    if (_confirmingResponse != null) {
      return;
    }
    if (!widget.meetingDetails.responseRequested) {
      context.read<MeetingBloc>().add(
        MeetingAttendanceChanged(
          meetingKey: widget.meetingDetails.key.value,
          status: status,
        ),
      );
      return;
    }
    final meeting = widget.meetingDetails;
    final reviewedRequest = meeting.requestSource?.scheduling;
    if (reviewedRequest == null) {
      FeedbackSystem.showError(context, context.l10n.meetingReviewOutdated);
      return;
    }
    final List<EmailRecipientIntent>? recipients = _visibleEmailRecipients(
      context,
      <ComposerRecipient>[organizer],
    );
    if (recipients == null || recipients.isEmpty) {
      return;
    }
    final String title = _meetingTitle(context, widget.meetingDetails, null);
    final String body = _meetingResponseBody(context, title, status);
    final action = context.read<MeetingBloc>().state.actionFor(
      meeting.key.value,
    );
    final previousReply = meeting.latestLocalReply;
    final warnAboutDuplicate =
        action?.isForResponseRequest(reviewedRequest) == true &&
        action?.responseStatus == status &&
        (action!.hasUnknownResponseOutcome || action.localPersistenceFailed) &&
        !(previousReply != null && action.hasNewResponseReply(previousReply));
    setState(() => _confirmingResponse = status);
    late final bool confirmed;
    try {
      confirmed = await confirmMeetingEmailSend(
        context,
        recipients: recipients
            .map((recipient) => recipient.address)
            .toList(growable: false),
        body: body,
        attachmentName: CalendarMethod.reply.meetingAttachmentName,
        possibleDuplicate: warnAboutDuplicate,
      );
    } finally {
      if (mounted) {
        setState(() => _confirmingResponse = null);
      }
    }
    if (!mounted || !confirmed) {
      return;
    }
    final attemptId = Object();
    _responseAttemptId = attemptId;
    context.read<MeetingBloc>().add(
      MeetingResponseSendRequested(
        meetingKey: meeting.key.value,
        reviewedRequest: reviewedRequest,
        status: status,
        visibleRecipients: recipients,
        subject: context.l10n.meetingResponseSubject(title),
        body: body,
        attemptId: attemptId,
      ),
    );
  }
}

class MeetingSourceMessageCard extends StatelessWidget {
  const MeetingSourceMessageCard({
    super.key,
    required this.chatId,
    required this.deltaAccountId,
    required this.sourceMessageId,
    required this.attachmentId,
    required this.fallback,
    required this.actionsEnabled,
    required this.sourceText,
    this.onOpen,
    this.messageFooter,
  });

  final String chatId;
  final int deltaAccountId;
  final String sourceMessageId;
  final String attachmentId;
  final Widget fallback;
  final bool actionsEnabled;
  final String sourceText;
  final ValueChanged<MeetingDetails>? onOpen;
  final Widget? messageFooter;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      List<({MeetingDetails meeting, MeetingMessage message})>
    >(
      selector: (state) => state.messagesForSource(
        chatId: chatId,
        deltaAccountId: deltaAccountId,
        messageId: sourceMessageId,
        attachmentId: attachmentId,
      ),
      builder: (context, sources) {
        if (sources.isEmpty) {
          return fallback;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < sources.length; index++) ...[
              if (index > 0) SizedBox(height: context.spacing.s),
              MeetingActionCard(
                meetingDetails: sources[index].meeting,
                sourceMessage: sources[index].message,
                compact: true,
                compactSourceText: sourceText,
                messageFooter: index == sources.length - 1
                    ? messageFooter
                    : null,
                actionsEnabled:
                    actionsEnabled &&
                    sources[index].meeting.isCurrentIncomingRequest(
                      sources[index].message,
                    ),
                onOpen: onOpen == null
                    ? null
                    : () => onOpen!(sources[index].meeting),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MeetingReplySummaryCard extends StatelessWidget {
  const _MeetingReplySummaryCard({
    required this.message,
    this.footer,
    this.onOpen,
  });

  final MeetingMessage message;
  final Widget? footer;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final CalendarAttendee reply = message.replyingAttendee!;
    final String address = reply.address;
    final String? commonName = reply.commonName?.trim();
    final String attendeeLabel = commonName?.isNotEmpty == true
        ? commonName!
        : address;
    final CalendarParticipantStatus status = reply.status!;
    final label = switch (status) {
      CalendarParticipantStatus.accepted => context.l10n.meetingReplyAccepted(
        attendeeLabel,
      ),
      CalendarParticipantStatus.tentative => context.l10n.meetingReplyTentative(
        attendeeLabel,
      ),
      CalendarParticipantStatus.declined => context.l10n.meetingReplyDeclined(
        attendeeLabel,
      ),
      _ => context.l10n.meetingRespondAction,
    };
    return AxiModalSurface(
      padding: EdgeInsets.all(context.spacing.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            status.isDeclined
                ? Icons.event_busy_outlined
                : Icons.event_available_outlined,
            size: context.sizing.menuItemIconSize,
            color: context.colorScheme.mutedForeground,
          ),
          SizedBox(width: context.spacing.s),
          Expanded(
            child: ChatMessageFooterColumn(
              spacing: context.spacing.xs,
              footer: footer,
              children: [
                Text(label, style: context.textTheme.label),
                if (message.warnings.contains(
                  CalendarSchedulingWarning.senderOrganizerMismatch,
                )) ...[
                  Text(
                    context.l10n.meetingRelayWarning,
                    style: context.textTheme.small.copyWith(
                      color: context.colorScheme.warning,
                    ),
                  ),
                ],
                if (message.authoredLocally)
                  _MeetingEmailDeliveryNotice(message: message),
                if (onOpen != null) _MeetingDetailsButton(onPressed: onOpen!),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MeetingDetailsButton extends StatelessWidget {
  const _MeetingDetailsButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiListButton(
      onPressed: onPressed,
      trailing: const Icon(Icons.chevron_right),
      child: Text(context.l10n.meetingDetailsTitle),
    );
  }
}

class _MeetingResponseControl extends StatefulWidget {
  const _MeetingResponseControl({
    required this.reviewedRequest,
    required this.responseStatus,
    required this.latestLocalReply,
    required this.action,
    required this.loading,
    required this.busy,
    required this.onResponse,
  });

  final CalendarSchedulingMessage? reviewedRequest;
  final CalendarParticipantStatus? responseStatus;
  final MeetingMessage? latestLocalReply;
  final MeetingActionState? action;
  final bool loading;
  final bool busy;
  final ValueChanged<CalendarParticipantStatus> onResponse;

  @override
  State<_MeetingResponseControl> createState() =>
      _MeetingResponseControlState();
}

class _MeetingResponseControlState extends State<_MeetingResponseControl> {
  bool _choosing = false;

  CalendarParticipantStatus? get _pendingStatus {
    final reply = widget.latestLocalReply;
    if (reply != null && !reply.confirmedSent && reply.source.error.isNone) {
      return reply.replyingAttendee?.status;
    }
    return null;
  }

  CalendarParticipantStatus? get _repeatableStatus {
    final reply = widget.latestLocalReply;
    final action = widget.action;
    if (action?.kind == MeetingActionKind.response &&
        action?.status.isFailure == true &&
        (reply == null || !action!.hasNewResponseReply(reply))) {
      return action?.responseStatus;
    }
    return reply?.source.error.isNotNone == true
        ? reply?.replyingAttendee?.status
        : null;
  }

  Future<void> _choose() async {
    if (_choosing || widget.busy) return;
    final reviewedRequest = widget.reviewedRequest;
    final responseStatus = widget.responseStatus;
    final pendingStatus = _pendingStatus;
    final repeatableStatus = _repeatableStatus;
    setState(() => _choosing = true);
    CalendarParticipantStatus? choice;
    try {
      choice = await showAdaptiveBottomSheet<CalendarParticipantStatus>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        surfacePadding: EdgeInsets.zero,
        builder: (_) => _MeetingResponseSheet(
          responseStatus: responseStatus,
          pendingStatus: pendingStatus,
          repeatableStatus: repeatableStatus,
        ),
      );
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
    if (!mounted || widget.busy || choice == null) return;
    final currentRequest = widget.reviewedRequest;
    if (currentRequest == null
        ? reviewedRequest != null
        : reviewedRequest?.hasSameRevision(currentRequest) != true) {
      FeedbackSystem.showError(context, context.l10n.meetingReviewOutdated);
      return;
    }
    if ((choice != widget.responseStatus || choice == _repeatableStatus) &&
        choice != _pendingStatus) {
      widget.onResponse(choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = switch (widget.responseStatus) {
      CalendarParticipantStatus.accepted ||
      CalendarParticipantStatus.tentative ||
      CalendarParticipantStatus.declined => widget.responseStatus,
      _ => null,
    };
    return Semantics(
      liveRegion: true,
      hint: status == null ? null : context.l10n.meetingYourResponseTitle,
      child: AxiListButton(
        variant: AxiButtonVariant.outline,
        onPressed: widget.busy || _choosing ? null : _choose,
        loading: widget.loading,
        leading: status == CalendarParticipantStatus.accepted
            ? Icon(Icons.check, size: context.sizing.menuItemIconSize)
            : null,
        trailing: Icon(
          Icons.expand_more,
          size: context.sizing.menuItemIconSize,
        ),
        child: Text(
          status == null
              ? context.l10n.meetingYourResponseTitle
              : _meetingParticipantStatusLabel(context, status),
        ),
      ),
    );
  }
}

class _MeetingResponseSheet extends StatelessWidget {
  const _MeetingResponseSheet({
    required this.responseStatus,
    required this.pendingStatus,
    required this.repeatableStatus,
  });

  final CalendarParticipantStatus? responseStatus;
  final CalendarParticipantStatus? pendingStatus;
  final CalendarParticipantStatus? repeatableStatus;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AxiSheetHeader(
            title: Text(context.l10n.meetingYourResponseTitle),
            onClose: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: EdgeInsets.all(context.spacing.m),
            child: Column(
              children: [
                for (final (status, label) in [
                  (
                    CalendarParticipantStatus.accepted,
                    context.l10n.meetingAcceptAction,
                  ),
                  (
                    CalendarParticipantStatus.tentative,
                    context.l10n.meetingTentativeAction,
                  ),
                  (
                    CalendarParticipantStatus.declined,
                    context.l10n.meetingDeclineAction,
                  ),
                ])
                  AxiListButton(
                    radioSelected: status == responseStatus,
                    dimWhenDisabled: status != responseStatus,
                    trailing: status == responseStatus
                        ? Icon(
                            Icons.check,
                            size: context.sizing.menuItemIconSize,
                          )
                        : null,
                    onPressed:
                        (status == responseStatus &&
                                status != repeatableStatus) ||
                            status == pendingStatus
                        ? null
                        : () => Navigator.of(context).pop(status),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MeetingEmailDeliveryNotice extends StatelessWidget {
  const _MeetingEmailDeliveryNotice({required this.message});

  final MeetingMessage message;

  @override
  Widget build(BuildContext context) {
    if (message.confirmedSent) return const SizedBox.shrink();
    if (message.source.error.isNotNone) {
      return AxiErrorText(message.source.error.label(context.l10n));
    }
    return Text(
      context.l10n.meetingEmailAwaitingSend,
      style: context.textTheme.muted,
    );
  }
}

class _MeetingResponseFeedback extends StatelessWidget {
  const _MeetingResponseFeedback({
    required this.reply,
    required this.action,
    this.failure,
  });

  final MeetingMessage? reply;
  final MeetingActionState? action;
  final Widget? failure;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final reply = this.reply;
    final Widget feedback;
    if (action?.status.isSending == true) return const SizedBox.shrink();
    if (action?.kind == MeetingActionKind.response) {
      if (reply != null && action!.hasNewResponseReply(reply)) {
        feedback = _MeetingEmailDeliveryNotice(message: reply);
      } else if (action!.localPersistenceFailed) {
        feedback = Text(
          context.l10n.emailSubmissionLocalRecordFailed,
          style: context.textTheme.muted,
        );
      } else if (action.hasUnknownResponseOutcome) {
        feedback = Text(
          context.l10n.emailSubmissionUnknown,
          style: context.textTheme.muted,
        );
      } else if (action.status.isSuccess) {
        feedback = Text(
          context.l10n.meetingEmailAwaitingSend,
          style: context.textTheme.muted,
        );
      } else {
        feedback = failure ?? const SizedBox.shrink();
      }
    } else if (failure case final failure?) {
      feedback = failure;
    } else if (reply != null) {
      feedback = _MeetingEmailDeliveryNotice(message: reply);
    } else {
      return const SizedBox.shrink();
    }
    return Semantics(liveRegion: true, child: feedback);
  }
}

void showMeetingCancellationSheet(
  BuildContext context,
  MeetingDetails details,
) {
  final locate = context.read;
  final content = MultiBlocProvider(
    providers: [
      BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
      BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
    ],
    child: _MeetingCancellationSheet(
      details: details,
      requestModel: details.scheduling?.model,
      initialRecipients:
          details.scheduling?.attendees
              .map(_recipientFromAttendee)
              .toList(growable: false) ??
          const [],
    ),
  );
  unawaited(
    showAdaptiveBottomSheet<void>(
      context: context,
      enableDrag: false,
      isScrollControlled: true,
      useRootNavigator: true,
      surfacePadding: EdgeInsets.zero,
      builder: (_) => content,
    ),
  );
}

class _MeetingCancellationSheet extends StatefulWidget {
  const _MeetingCancellationSheet({
    required this.details,
    required this.initialRecipients,
    this.requestModel,
  });
  final MeetingDetails details;
  final List<ComposerRecipient> initialRecipients;
  final CalendarModel? requestModel;

  @override
  State<_MeetingCancellationSheet> createState() =>
      _MeetingCancellationSheetState();
}

class _MeetingCancellationSheetState extends State<_MeetingCancellationSheet> {
  final TextEditingController _bodyController = TextEditingController();
  String? _submittedBody;
  ModalRoute<dynamic>? _submittedRoute;
  late final List<EmailRecipientIntent> _visibleRecipients;
  late Set<ComposerRecipientKey> _selectedRecipientKeys;

  @override
  void initState() {
    super.initState();
    _visibleRecipients = widget.initialRecipients
        .map((recipient) {
          final RecipientIntent intent = recipient.intent;
          if (intent is! EmailRecipientIntent) {
            throw StateError('Meeting cancellation recipient is not email.');
          }
          return intent;
        })
        .toList(growable: false);
    _selectedRecipientKeys = _visibleRecipients
        .map((recipient) => recipient.recipientKey)
        .toSet();
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: BlocListener<MeetingBloc, MeetingState>(
        listenWhen: (previous, current) {
          final previousAction = _matchingAction(previous);
          final currentAction = _matchingAction(current);
          return previousAction != currentAction &&
              currentAction?.status.isTerminal == true;
        },
        listener: _handleAction,
        child:
            BlocSelector<
              MeetingBloc,
              MeetingState,
              ({MeetingActionState? action, bool canSend, bool hasEnded})
            >(
              selector: (state) => (
                action: _matchingAction(state),
                hasEnded: state.endedMeetingKeys.contains(
                  widget.details.key.value,
                ),
                canSend: state.canSendFromAccount(
                  widget.details.key.deltaAccountId,
                ),
              ),
              builder: (context, presentation) {
                final action = presentation.action;
                final bool sending = action?.status.isSending == true;
                return PopScope(
                  canPop: !sending,
                  child: AxiSheetScaffold.sections(
                    header: AxiSheetHeader(
                      title: Text(context.l10n.meetingCancelAction),
                      subtitle: Text(context.l10n.meetingEmailActionSubtitle),
                      onClose: () => Navigator.of(context).pop(),
                      showCloseButton: !sending,
                    ),
                    footer: AxiSheetActions(
                      children: [
                        AxiButton.destructive(
                          loading: sending,
                          onPressed:
                              sending ||
                                  presentation.hasEnded ||
                                  !presentation.canSend ||
                                  _selectedRecipientKeys.isEmpty
                              ? null
                              : _send,
                          widthBehavior: AxiButtonWidth.fit,
                          leading: Icon(
                            Icons.event_busy_outlined,
                            size: context.sizing.iconButtonIconSize,
                          ),
                          child: Text(context.l10n.meetingCancelAction),
                        ),
                        const Spacer(),
                        AxiModalDismissRegion(
                          enabled: !sending,
                          child: AxiButton.secondary(
                            onPressed: sending
                                ? null
                                : () => closeSheetWithKeyboardDismiss(
                                    context,
                                    () => Navigator.of(context).maybePop(),
                                  ),
                            child: Text(context.l10n.commonGoBack),
                          ),
                        ),
                      ],
                    ),
                    sections: [
                      AxiSheetSection(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              context.l10n.commonRecipients,
                              style: context.textTheme.label,
                            ),
                            SizedBox(height: context.spacing.s),
                            MeetingRecipientSelectionList(
                              recipients: _visibleRecipients,
                              selectedRecipientKeys: _selectedRecipientKeys,
                              recipientOutcomes:
                                  action?.recipientOutcomes ??
                                  const <
                                    ComposerRecipientKey,
                                    SendRecipientOutcome
                                  >{},
                              enabled:
                                  !sending &&
                                  !presentation.hasEnded &&
                                  action?.status.isFailure == true,
                              onRecipientToggled: _toggleRecipient,
                            ),
                          ],
                        ),
                      ),
                      if (presentation.hasEnded && !sending)
                        AxiSheetSection(
                          child: AxiErrorText(
                            context.l10n.meetingEndedReadOnly,
                          ),
                        ),
                      AxiSheetSection(
                        child: TaskDescriptionField(
                          controller: _bodyController,
                          onChanged: _bodyChanged,
                          labelText: context.l10n.meetingEmailMessageLabel,
                          hintText: _defaultBody(context),
                          enabled: !sending && !presentation.hasEnded,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: context.spacing.m,
                            vertical: context.spacing.m,
                          ),
                        ),
                      ),
                      if (action?.status.isFailure == true)
                        AxiSheetSection(
                          child: MeetingActionFailure(
                            action: action!,
                            recipientLabels: meetingRecipientLabels(
                              _visibleRecipients,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
      ),
    );
  }

  void _send() {
    final List<EmailRecipientIntent> sendRecipients = _visibleRecipients
        .where(
          (recipient) =>
              _selectedRecipientKeys.contains(recipient.recipientKey),
        )
        .toList(growable: false);
    if (sendRecipients.isEmpty) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.calendarTaskShareMissingRecipient,
      );
      return;
    }
    final title = _meetingTitle(context, widget.details, widget.requestModel);
    final enteredBody = _bodyController.text.trim();
    final body = enteredBody.isEmpty ? _defaultBody(context) : enteredBody;
    _submittedBody = body;
    _submittedRoute = ModalRoute.of(context);
    context.read<MeetingBloc>().add(
      MeetingCancellationSendRequested(
        meetingKey: widget.details.key.value,
        visibleRecipients: _visibleRecipients,
        sendRecipients: sendRecipients,
        subject: context.l10n.meetingCancelSubject(title),
        body: body,
      ),
    );
  }

  void _toggleRecipient(ComposerRecipientKey recipientKey) {
    setState(() {
      if (!_selectedRecipientKeys.remove(recipientKey)) {
        _selectedRecipientKeys.add(recipientKey);
      }
    });
  }

  void _bodyChanged(String value) {
    final action = _matchingAction(context.read<MeetingBloc>().state);
    if (action?.status.isFailure != true) return;
    final body = value.trim().isEmpty ? _defaultBody(context) : value.trim();
    setState(() {
      _selectedRecipientKeys = _visibleRecipients
          .map((recipient) => recipient.recipientKey)
          .where(
            (key) =>
                body != _submittedBody ||
                action!.defaultRetryRecipientKeys.contains(key),
          )
          .toSet();
    });
  }

  String _defaultBody(BuildContext context) {
    final title = _meetingTitle(context, widget.details, widget.requestModel);
    return context.l10n.meetingCancelBody(title);
  }

  void _handleAction(BuildContext context, MeetingState state) {
    final action = _matchingAction(state);
    if (action?.status.isSuccess == true) {
      final route = _submittedRoute;
      final navigator = route?.navigator;
      if (route == null || navigator == null || !route.isActive) return;
      _submittedRoute = null;
      FeedbackSystem.showInfo(context, context.l10n.meetingRequestSent);
      if (route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
      return;
    }
    if (action?.status.isFailure == true) {
      _submittedRoute = null;
      final Set<ComposerRecipientKey> visibleKeys = _visibleRecipients
          .map((recipient) => recipient.recipientKey)
          .toSet();
      setState(
        () => _selectedRecipientKeys = action!.defaultRetryRecipientKeys
            .where(visibleKeys.contains)
            .toSet(),
      );
    }
  }

  MeetingActionState? _matchingAction(MeetingState state) {
    final action = state.actionFor(widget.details.key.value);
    if (action?.matches(
          actionKind: MeetingActionKind.cancellation,
          meetingKey: widget.details.key.value,
        ) ==
        true) {
      return action;
    }
    return null;
  }
}

class MeetingActionFailure extends StatelessWidget {
  const MeetingActionFailure({
    super.key,
    required this.action,
    this.recipientLabels = const <ComposerRecipientKey, String>{},
    this.message,
  });

  final MeetingActionState action;
  final Map<ComposerRecipientKey, String> recipientLabels;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AxiErrorText(
            message ??
                (action.recipientOutcomes.values.contains(
                      SendRecipientOutcome.unknown,
                    )
                    ? context.l10n.emailSubmissionUnknown
                    : (action.failure ?? MeetingFailure.sendFailed).resolve(
                        context.l10n,
                      )),
          ),
          if (action.incompleteRecipientKeys.any(
            recipientLabels.containsKey,
          )) ...[
            SizedBox(height: context.spacing.s),
            Text(
              context.l10n.emailSendConfirmRecipientsLabel,
              style: context.textTheme.label.copyWith(
                color: context.colorScheme.destructive,
              ),
            ),
            SizedBox(height: context.spacing.xs),
            for (final ComposerRecipientKey recipientKey
                in action.incompleteRecipientKeys.where(
                  recipientLabels.containsKey,
                )) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: context.sizing.menuItemIconSize,
                    color: context.colorScheme.destructive,
                  ),
                  SizedBox(width: context.spacing.s),
                  Expanded(child: AxiErrorText(recipientLabels[recipientKey]!)),
                ],
              ),
              SizedBox(height: context.spacing.xs),
            ],
          ],
        ],
      ),
    );
  }
}

Map<ComposerRecipientKey, String> meetingRecipientLabels(
  Iterable<EmailRecipientIntent> recipients,
) => Map<ComposerRecipientKey, String>.unmodifiable({
  for (final EmailRecipientIntent recipient in recipients)
    recipient.recipientKey: recipient.displayName.trim().isEmpty
        ? recipient.address
        : '${recipient.displayName} <${recipient.address}>',
});

Map<ComposerRecipientKey, String> meetingComposerRecipientLabels(
  AppLocalizations l10n,
  Iterable<ComposerRecipient> recipients,
) => Map<ComposerRecipientKey, String>.unmodifiable({
  for (final ComposerRecipient recipient in recipients)
    recipient.recipientKey: switch ((
      recipient.target.localizedDisplayName(l10n).trim(),
      recipient.target.preferredEmailAddress?.trim(),
    )) {
      (final String name, final String? address)
          when address != null && address.isNotEmpty && name != address =>
        name.isEmpty ? address : '$name <$address>',
      (final String name, _) => name,
    },
});

class MeetingRecipientSelectionList extends StatelessWidget {
  const MeetingRecipientSelectionList({
    super.key,
    required this.recipients,
    required this.selectedRecipientKeys,
    required this.recipientOutcomes,
    required this.enabled,
    required this.onRecipientToggled,
    this.roles = const {},
  });

  final List<EmailRecipientIntent> recipients;
  final Set<ComposerRecipientKey> selectedRecipientKeys;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;
  final bool enabled;
  final ValueChanged<ComposerRecipientKey> onRecipientToggled;
  final Map<ComposerRecipientKey, CalendarParticipantRole> roles;

  @override
  Widget build(BuildContext context) {
    return AxiCollectionFocus(
      itemKeys: [
        for (final recipient in recipients) recipient.recipientKey.value,
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final EmailRecipientIntent recipient in recipients) ...[
            AxiCollectionItem(
              key: ValueKey(recipient.recipientKey.value),
              itemKey: recipient.recipientKey.value,
              builder: (context, focusNode) => AxiListButton(
                focusNode: focusNode,
                dimWhenDisabled: false,
                selected: selectedRecipientKeys.contains(
                  recipient.recipientKey,
                ),
                foregroundColor:
                    recipientOutcomes[recipient.recipientKey] ==
                        SendRecipientOutcome.failed
                    ? context.colorScheme.destructive
                    : recipientOutcomes[recipient.recipientKey] ==
                          SendRecipientOutcome.completed
                    ? context.colorScheme.mutedForeground
                    : null,
                onPressed: enabled
                    ? () => onRecipientToggled(recipient.recipientKey)
                    : null,
                leading: Icon(
                  selectedRecipientKeys.contains(recipient.recipientKey)
                      ? Icons.check_box_outlined
                      : recipientOutcomes[recipient.recipientKey] ==
                            SendRecipientOutcome.completed
                      ? Icons.check_circle_outline
                      : Icons.check_box_outline_blank,
                  size: context.sizing.menuItemIconSize,
                  color:
                      recipientOutcomes[recipient.recipientKey] ==
                          SendRecipientOutcome.failed
                      ? context.colorScheme.destructive
                      : recipientOutcomes[recipient.recipientKey] ==
                            SendRecipientOutcome.completed
                      ? context.colorScheme.primary
                      : context.colorScheme.mutedForeground,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipient.displayName.trim().isEmpty
                          ? recipient.address
                          : recipient.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (recipient.displayName.trim().isNotEmpty &&
                        recipient.displayName.trim() != recipient.address)
                      Text(
                        recipient.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.small,
                      ),
                    if (roles[recipient.recipientKey] case final role?)
                      Text(
                        meetingParticipantRoleLabel(context, role),
                        style: context.textTheme.muted,
                      ),
                    if (recipientOutcomes[recipient.recipientKey]
                        case final outcome?)
                      Text(
                        switch (outcome) {
                          SendRecipientOutcome.completed =>
                            context.l10n.meetingPreviousSendCompleted,
                          SendRecipientOutcome.failed =>
                            context.l10n.meetingPreviousSendFailed,
                          SendRecipientOutcome.unknown =>
                            context.l10n.emailSubmissionUnknown,
                          SendRecipientOutcome.notAttempted =>
                            context.l10n.meetingPreviousSendNotAttempted,
                        },
                        style: context.textTheme.small.copyWith(
                          color: outcome == SendRecipientOutcome.failed
                              ? context.colorScheme.destructive
                              : context.colorScheme.mutedForeground,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (recipient != recipients.last)
              SizedBox(height: context.spacing.xs),
          ],
        ],
      ),
    );
  }
}

Future<
  ({
    List<EmailRecipientIntent> requestRecipients,
    List<EmailRecipientIntent> cancellationRecipients,
  })?
>
confirmMeetingChangeEmailSend(
  BuildContext context, {
  required List<EmailRecipientIntent> requestRecipients,
  required List<EmailRecipientIntent> cancellationRecipients,
  required Map<ComposerRecipientKey, CalendarParticipantRole> requestRoles,
  required Set<ComposerRecipientKey>? initiallySelectedRecipientKeys,
  required Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes,
  required String requestSubject,
  required String requestBody,
  required String requestAttachmentName,
  required String cancellationSubject,
  required String cancellationBody,
  required String cancellationAttachmentName,
}) async {
  final bool confirmationEnabled = context
      .read<SettingsCubit>()
      .state
      .emailSendConfirmationEnabled;
  if (!confirmationEnabled && initiallySelectedRecipientKeys == null) {
    return (
      requestRecipients: List<EmailRecipientIntent>.unmodifiable(
        requestRecipients,
      ),
      cancellationRecipients: List<EmailRecipientIntent>.unmodifiable(
        cancellationRecipients,
      ),
    );
  }
  final decision =
      await showFadeScaleDialog<
        ({
          List<EmailRecipientIntent> requestRecipients,
          List<EmailRecipientIntent> cancellationRecipients,
          bool dontShowAgain,
        })
      >(
        context: context,
        builder: (_) => _MeetingSendConfirmationDialog(
          requestRecipients: requestRecipients,
          cancellationRecipients: cancellationRecipients,
          requestRoles: requestRoles,
          initiallySelectedRecipientKeys: initiallySelectedRecipientKeys,
          recipientOutcomes: recipientOutcomes,
          showDontShowAgain: confirmationEnabled,
          requestSubject: requestSubject,
          requestBody: requestBody,
          requestAttachmentName: requestAttachmentName,
          cancellationSubject: cancellationSubject,
          cancellationBody: cancellationBody,
          cancellationAttachmentName: cancellationAttachmentName,
        ),
      );
  if (!context.mounted || decision == null) {
    return null;
  }
  if (decision.dontShowAgain) {
    await context.read<SettingsCubit>().setEmailSendConfirmation(false);
  }
  if (!context.mounted) {
    return null;
  }
  return (
    requestRecipients: decision.requestRecipients,
    cancellationRecipients: decision.cancellationRecipients,
  );
}

class _MeetingSendConfirmationDialog extends StatefulWidget {
  const _MeetingSendConfirmationDialog({
    required this.requestRecipients,
    required this.cancellationRecipients,
    required this.requestRoles,
    required this.initiallySelectedRecipientKeys,
    required this.recipientOutcomes,
    required this.showDontShowAgain,
    required this.requestSubject,
    required this.requestBody,
    required this.requestAttachmentName,
    required this.cancellationSubject,
    required this.cancellationBody,
    required this.cancellationAttachmentName,
  });

  final List<EmailRecipientIntent> requestRecipients;
  final List<EmailRecipientIntent> cancellationRecipients;
  final Map<ComposerRecipientKey, CalendarParticipantRole> requestRoles;
  final Set<ComposerRecipientKey>? initiallySelectedRecipientKeys;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;
  final bool showDontShowAgain;
  final String requestSubject;
  final String requestBody;
  final String requestAttachmentName;
  final String cancellationSubject;
  final String cancellationBody;
  final String cancellationAttachmentName;

  @override
  State<_MeetingSendConfirmationDialog> createState() =>
      _MeetingSendConfirmationDialogState();
}

class _MeetingSendConfirmationDialogState
    extends State<_MeetingSendConfirmationDialog> {
  bool _dontShowAgain = false;
  late Set<ComposerRecipientKey> _selectedRecipientKeys;

  @override
  void initState() {
    super.initState();
    final Set<ComposerRecipientKey>? initialKeys =
        widget.initiallySelectedRecipientKeys;
    final Set<ComposerRecipientKey> candidateKeys = <ComposerRecipientKey>{
      ...widget.requestRecipients.map((recipient) => recipient.recipientKey),
      ...widget.cancellationRecipients.map(
        (recipient) => recipient.recipientKey,
      ),
    };
    _selectedRecipientKeys = initialKeys == null
        ? candidateKeys
        : initialKeys.where(candidateKeys.contains).toSet();
  }

  @override
  Widget build(BuildContext context) {
    final NavigatorState navigator = Navigator.of(context);
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: AxiDialog(
        constraints: BoxConstraints(maxWidth: context.sizing.dialogMaxWidth),
        title: Text(
          context.l10n.emailSendConfirmTitle,
          style: context.modalHeaderTextStyle,
        ),
        actions: [
          AxiButton.secondary(
            onPressed: navigator.pop,
            child: Text(context.l10n.commonGoBack),
          ),
          AxiButton.primary(
            leading: Icon(
              LucideIcons.send,
              size: context.sizing.menuItemIconSize,
            ),
            onPressed: _selectedRecipientKeys.isEmpty
                ? null
                : () => navigator.pop((
                    requestRecipients: List<EmailRecipientIntent>.unmodifiable(
                      widget.requestRecipients.where(
                        (recipient) => _selectedRecipientKeys.contains(
                          recipient.recipientKey,
                        ),
                      ),
                    ),
                    cancellationRecipients:
                        List<EmailRecipientIntent>.unmodifiable(
                          widget.cancellationRecipients.where(
                            (recipient) => _selectedRecipientKeys.contains(
                              recipient.recipientKey,
                            ),
                          ),
                        ),
                    dontShowAgain: _dontShowAgain,
                  )),
            child: Text(context.l10n.commonSend),
          ),
        ],
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.emailSendConfirmMessage,
                style: context.textTheme.small,
              ),
              SizedBox(height: context.spacing.s),
              _MeetingConfirmationMessage(
                label: context.l10n.meetingGuestsLabel,
                recipients: widget.requestRecipients,
                roles: widget.requestRoles,
                subject: widget.requestSubject,
                body: widget.requestBody,
                attachmentName: widget.requestAttachmentName,
                selectedRecipientKeys: _selectedRecipientKeys,
                recipientOutcomes: widget.recipientOutcomes,
                recipientSelectionEnabled:
                    widget.initiallySelectedRecipientKeys != null,
                onRecipientToggled: _toggleRecipient,
              ),
              if (widget.cancellationRecipients.isNotEmpty) ...[
                SizedBox(height: context.spacing.s),
                _MeetingConfirmationMessage(
                  label: context.l10n.meetingRemovedRecipientsLabel,
                  recipients: widget.cancellationRecipients,
                  subject: widget.cancellationSubject,
                  body: widget.cancellationBody,
                  attachmentName: widget.cancellationAttachmentName,
                  selectedRecipientKeys: _selectedRecipientKeys,
                  recipientOutcomes: widget.recipientOutcomes,
                  recipientSelectionEnabled:
                      widget.initiallySelectedRecipientKeys != null,
                  onRecipientToggled: _toggleRecipient,
                ),
              ],
              if (widget.showDontShowAgain) ...[
                SizedBox(height: context.spacing.s),
                AxiCheckboxFormField(
                  initialValue: _dontShowAgain,
                  inputLabel: Text(context.l10n.emailSendConfirmDontShowAgain),
                  onChanged: (bool value) {
                    setState(() => _dontShowAgain = value);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _toggleRecipient(ComposerRecipientKey recipientKey) {
    setState(() {
      if (!_selectedRecipientKeys.remove(recipientKey)) {
        _selectedRecipientKeys.add(recipientKey);
      }
    });
  }
}

class _MeetingConfirmationMessage extends StatefulWidget {
  const _MeetingConfirmationMessage({
    required this.label,
    required this.recipients,
    required this.subject,
    required this.body,
    required this.attachmentName,
    required this.selectedRecipientKeys,
    required this.recipientOutcomes,
    required this.recipientSelectionEnabled,
    required this.onRecipientToggled,
    this.roles = const {},
  });

  final String label;
  final List<EmailRecipientIntent> recipients;
  final String subject;
  final String body;
  final String attachmentName;
  final Set<ComposerRecipientKey> selectedRecipientKeys;
  final Map<ComposerRecipientKey, SendRecipientOutcome> recipientOutcomes;
  final bool recipientSelectionEnabled;
  final ValueChanged<ComposerRecipientKey> onRecipientToggled;
  final Map<ComposerRecipientKey, CalendarParticipantRole> roles;

  @override
  State<_MeetingConfirmationMessage> createState() =>
      _MeetingConfirmationMessageState();
}

class _MeetingConfirmationMessageState
    extends State<_MeetingConfirmationMessage> {
  bool _bodyExpanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: context.textTheme.label),
        SizedBox(height: context.spacing.xs),
        MeetingRecipientSelectionList(
          recipients: widget.recipients,
          selectedRecipientKeys: widget.selectedRecipientKeys,
          recipientOutcomes: widget.recipientOutcomes,
          roles: widget.roles,
          enabled: widget.recipientSelectionEnabled,
          onRecipientToggled: widget.onRecipientToggled,
        ),
        SizedBox(height: context.spacing.s),
        Text(
          context.l10n.chatMessageSubjectLabel,
          style: context.textTheme.label,
        ),
        SizedBox(height: context.spacing.xs),
        Text(widget.subject, style: context.textTheme.small),
        SizedBox(height: context.spacing.s),
        Text(
          context.l10n.draftAttachmentsLabel,
          style: context.textTheme.label,
        ),
        SizedBox(height: context.spacing.xs),
        Text(widget.attachmentName, style: context.textTheme.small),
        SizedBox(height: context.spacing.s),
        AxiDisclosureButton(
          label: context.l10n.emailSendConfirmBodyLabel,
          expanded: _bodyExpanded,
          onPressed: () => setState(() => _bodyExpanded = !_bodyExpanded),
        ),
        if (_bodyExpanded) Text(widget.body, style: context.textTheme.small),
      ],
    );
  }
}

Future<bool> confirmMeetingEmailSend(
  BuildContext context, {
  required List<String> recipients,
  required String body,
  required String attachmentName,
  bool possibleDuplicate = false,
}) async {
  if (!possibleDuplicate &&
      !context.read<SettingsCubit>().state.emailSendConfirmationEnabled) {
    return true;
  }
  final decision = await confirmEmailSend(
    context,
    recipients: recipients,
    body: body,
    attachmentNames: <String>[attachmentName],
    notice: possibleDuplicate ? context.l10n.emailSubmissionUnknown : null,
  );
  if (!context.mounted || decision == null || !decision.confirmed) {
    return false;
  }
  if (decision.dontShowAgain) {
    await context.read<SettingsCubit>().setEmailSendConfirmation(false);
  }
  return context.mounted;
}

List<EmailRecipientIntent>? _visibleEmailRecipients(
  BuildContext context,
  List<ComposerRecipient> recipients,
) {
  final emailDomain = context.read<SettingsCubit>().state.endpointConfig.domain;
  final visibleRecipients = <EmailRecipientIntent>[];
  for (final recipient in recipients.where((recipient) => recipient.included)) {
    final intent = recipient.forcedEmailIntent(emailDomain: emailDomain);
    if (intent == null) {
      FeedbackSystem.showError(context, context.l10n.meetingSendFailed);
      return null;
    }
    visibleRecipients.add(intent);
  }
  return visibleRecipients;
}

ComposerRecipient _recipientFromAttendee(CalendarAttendee attendee) {
  return ComposerRecipient(
    target: Contact.address(
      address: attendee.address,
      displayName: attendee.commonName,
      transport: MessageTransport.email,
    ),
  );
}

String _meetingTitle(
  BuildContext context,
  MeetingDetails details,
  CalendarModel? requestModel,
) {
  final task = requestModel?.tasks.values.firstOrNull;
  final event = requestModel?.dayEvents.values.firstOrNull;
  final title = task?.title ?? event?.title ?? details.title;
  return title?.trim().isNotEmpty == true
      ? title!.trim()
      : context.l10n.meetingUntitledTitle;
}

String _meetingResponseBody(
  BuildContext context,
  String title,
  CalendarParticipantStatus status,
) {
  return switch (status) {
    CalendarParticipantStatus.accepted =>
      context.l10n.meetingResponseAcceptedBody(title),
    CalendarParticipantStatus.tentative =>
      context.l10n.meetingResponseTentativeBody(title),
    CalendarParticipantStatus.declined =>
      context.l10n.meetingResponseDeclinedBody(title),
    _ => throw ArgumentError.value(status, 'status'),
  };
}

String meetingStatusLabel(BuildContext context, MeetingLifecycle lifecycle) {
  return switch (lifecycle) {
    MeetingLifecycle.draft => context.l10n.meetingStatusDraft,
    MeetingLifecycle.scheduled => context.l10n.meetingStatusScheduled,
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
    MeetingLifecycle.scheduled ||
    MeetingLifecycle.accepted => AxiStatusChipTone.success,
    MeetingLifecycle.needsAction ||
    MeetingLifecycle.tentative => AxiStatusChipTone.warning,
    MeetingLifecycle.invalid ||
    MeetingLifecycle.cancelled => AxiStatusChipTone.warning,
    MeetingLifecycle.draft ||
    MeetingLifecycle.declined => AxiStatusChipTone.neutral,
  };
}

String meetingParticipantRoleLabel(
  BuildContext context,
  CalendarParticipantRole role,
) {
  return switch (role) {
    CalendarParticipantRole.chair => context.l10n.calendarParticipantRoleChair,
    CalendarParticipantRole.requiredParticipant =>
      context.l10n.calendarParticipantRoleRequired,
    CalendarParticipantRole.optionalParticipant =>
      context.l10n.calendarParticipantRoleOptional,
    CalendarParticipantRole.nonParticipant =>
      context.l10n.calendarParticipantRoleNonParticipant,
  };
}

AxiStatusChipTone _meetingParticipantStatusTone(
  CalendarParticipantStatus status,
) {
  return switch (status) {
    CalendarParticipantStatus.accepted ||
    CalendarParticipantStatus.completed => AxiStatusChipTone.success,
    CalendarParticipantStatus.needsAction ||
    CalendarParticipantStatus.tentative ||
    CalendarParticipantStatus.declined => AxiStatusChipTone.warning,
    CalendarParticipantStatus.delegated ||
    CalendarParticipantStatus.inProcess => AxiStatusChipTone.neutral,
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

String meetingInvitationEmailBody(
  BuildContext context, {
  required MeetingDraft draft,
}) {
  final description = draft.description?.trim();
  return [
    ..._meetingInvitationFacts(
      context,
      start: draft.start,
      end: draft.end,
      collection: draft.collection,
      selectedStartInstant: draft.selectedStartInstant,
      selectedEndInstant: draft.selectedEndInstant,
      location: draft.location,
      url: draft.url,
      meta: draft.icsMeta,
    ),
    if (draft.recurrence case final recurrence?)
      if (!recurrence.isNone)
        TaskShareFormatter.describeRecurrence(
          context.l10n,
          recurrence,
          draft.start.value,
        )!,
    if (description?.isNotEmpty == true) ...['', description!],
  ].join('\n');
}

bool meetingSubjectRepeatsTitle(
  AppLocalizations l10n,
  MeetingMessage source,
  String subject,
) {
  if (!source.method.isRequest && !source.method.isCancel) return false;
  final model = source.scheduling.model;
  final title =
      (model?.tasks.values.firstOrNull?.title ??
              model?.dayEvents.values.firstOrNull?.title)
          ?.trim();
  if (title == null || title.isEmpty) return false;
  if (subject == title) return true;
  if (!source.authoredLocally) return false;
  if (source.method.isCancel) {
    return subject == l10n.meetingCancelSubject(title);
  }
  return subject == l10n.meetingRequestSubject(title) ||
      subject == l10n.meetingUpdateSubject(title);
}

String? meetingInvitationTimelineNote(
  BuildContext context, {
  required MeetingMessage source,
  required String body,
}) {
  if (!source.authoredLocally || !source.method.isRequest) return null;
  final model = source.scheduling.model;
  if (model == null || model.tasks.length + model.dayEvents.length != 1) {
    return null;
  }
  final task = model.tasks.values.singleOrNull;
  final event = model.dayEvents.values.singleOrNull;
  final recurrence = task?.effectiveRecurrence ?? event?.recurrence;
  if (recurrence != null && !recurrence.isNone) return null;
  const codec = CalendarIcsCodec();
  final start = task != null
      ? codec.schedulingTaskStart(task, model.collection)
      : event == null
      ? null
      : CalendarDateTime(value: event.normalizedStart, isAllDay: true);
  final selection = task == null
      ? null
      : codec.schedulingTaskEndSelection(task, model.collection);
  final end = task != null
      ? selection?.end
      : event == null
      ? null
      : CalendarDateTime(value: event.normalizedEnd, isAllDay: true);
  if (start == null || end == null) return null;
  final meta = task?.icsMeta ?? event?.icsMeta;
  final description = (task?.description ?? event?.description)?.trim();
  String generatedBody({required bool includeOffsets}) => [
    ..._meetingInvitationFacts(
      context,
      start: start,
      end: end,
      collection: model.collection,
      selectedEndInstant: selection?.selectedEndInstant,
      includeOffsets: includeOffsets,
      location: task?.location ?? event?.location,
      url: meta?.url,
      meta: meta,
    ),
    if (description?.isNotEmpty == true) ...['', description!],
  ].join('\n');
  final text = body.replaceAll('\r\n', '\n').trim();
  if (text == generatedBody(includeOffsets: true)) return description ?? '';
  if (!start.isAllDay &&
      !start.isFloating &&
      start.tzid != null &&
      text == generatedBody(includeOffsets: false)) {
    return description ?? '';
  }
  return null;
}

List<String> _meetingInvitationFacts(
  BuildContext context, {
  required CalendarDateTime start,
  required CalendarDateTime end,
  required CalendarCollection? collection,
  DateTime? selectedStartInstant,
  DateTime? selectedEndInstant,
  bool includeOffsets = true,
  required String? location,
  required String? url,
  required CalendarIcsMeta? meta,
}) {
  final l10n = context.l10n;
  final place = location?.trim();
  final eventUrl = url?.trim();
  final timeZone = start.tzid?.trim();
  final range =
      !includeOffsets || start.isAllDay || start.isFloating || timeZone == null
      ? null
      : const CalendarIcsCodec().resolveSchedulingRange(
          start: start,
          end: end,
          collection: collection,
          selectedStartInstant: selectedStartInstant,
          selectedEndInstant: selectedEndInstant,
        );
  final timeZoneLabel = timeZone?.isNotEmpty == true
      ? timeZone!
      : !start.isFloating && start.value.isUtc
      ? start.value.timeZoneName
      : '';
  final when = _meetingRangeLabel(
    context,
    start: start.value,
    end: end.value,
    allDay: start.isAllDay,
    startOffset: range == null
        ? null
        : start.value.copyWith(isUtc: true).difference(range.start),
    endOffset: range == null
        ? null
        : end.value.copyWith(isUtc: true).difference(range.end),
  );
  return [
    '${l10n.meetingWhenLabel}: $when',
    if (start.isAllDay) l10n.meetingAllDayLabel,
    if (!start.isAllDay && timeZoneLabel.isNotEmpty)
      '${l10n.meetingTimeZoneLabel}: $timeZoneLabel',
    if (place?.isNotEmpty == true) l10n.meetingLocationLabel(place!),
    for (final conference in meta?.attendeeConferences ?? const [])
      '${l10n.meetingConferenceLinkLabel}: ${conference.uri}',
    if (eventUrl?.isNotEmpty == true)
      '${l10n.meetingEventPageLabel}: $eventUrl',
  ];
}

String _meetingRangeLabel(
  BuildContext context, {
  required DateTime start,
  required DateTime? end,
  required bool allDay,
  Duration? startOffset,
  Duration? endOffset,
}) {
  final sameDay = !allDay && end != null && DateUtils.isSameDay(start, end);
  String label(DateTime date, Duration? offset) {
    if (allDay) return TimeFormatter.formatFriendlyDate(date);
    final clock = sameDay
        ? TimeFormatter.formatLocalTime(context, date)
        : TimeFormatter.formatFriendlyDateTime(context.l10n, date);
    if (offset == null ||
        startOffset == null ||
        endOffset == null ||
        startOffset == endOffset) {
      return clock;
    }
    final zone = DisplayTimeZone.formatOffset(offset);
    return '$clock $zone';
  }

  final startLabel = label(start, startOffset);
  if (end == null) return startLabel;
  final endLabel = label(end, endOffset);
  final range = startLabel == endLabel
      ? startLabel
      : context.l10n.commonRangeLabel(startLabel, endLabel);
  return sameDay
      ? context.l10n.commonDateTimeLabel(
          TimeFormatter.formatFriendlyDate(start),
          range,
        )
      : range;
}
