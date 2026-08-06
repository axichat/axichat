// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/task/task_share_formatter.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

Future<void> showMeetingRequestsSheet(BuildContext context) async {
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
        BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
      ],
      child: const MeetingRequestsSheet(),
    ),
  );
}

class MeetingCreationToggle extends StatelessWidget {
  const MeetingCreationToggle({
    super.key,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final bool selected;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AxiListButton(
      selected: selected,
      onPressed: enabled ? () => onChanged(!selected) : null,
      leading: Icon(
        Icons.groups_outlined,
        size: context.sizing.menuItemIconSize,
      ),
      trailing: Icon(
        selected ? Icons.check_circle : Icons.radio_button_unchecked,
        size: context.sizing.menuItemIconSize,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.meetingCreateToggleTitle,
            style: context.textTheme.label,
          ),
          SizedBox(height: context.spacing.xxs),
          Text(
            context.l10n.meetingCreateToggleSubtitle,
            style: context.textTheme.small,
          ),
        ],
      ),
    );
  }
}

Future<bool> showCalendarMeetingRequestSheet({
  required BuildContext context,
  required CalendarTask task,
  required CalendarCollection? collection,
  MeetingItemOrigin itemOrigin = MeetingItemOrigin.promotedPrivate,
  T Function<T>()? locate,
}) async {
  return _showMeetingRequestComposer(
    context: context,
    model: CalendarModel.empty().copyWith(collection: collection).addTask(task),
    title: task.title,
    defaultBody: task.toShareText(context.l10n),
    initialAttendees: task.icsMeta?.attendees ?? const <CalendarAttendee>[],
    hasSchedule: task.scheduledTime != null,
    itemOrigin: itemOrigin,
    locate: locate,
  );
}

Future<bool> showCalendarDayEventMeetingRequestSheet({
  required BuildContext context,
  required DayEvent event,
  required CalendarCollection? collection,
  MeetingItemOrigin itemOrigin = MeetingItemOrigin.promotedPrivate,
  T Function<T>()? locate,
}) async {
  return _showMeetingRequestComposer(
    context: context,
    model: CalendarModel.empty()
        .copyWith(collection: collection)
        .addDayEvent(event),
    title: event.title,
    defaultBody: event.description?.trim().isNotEmpty == true
        ? event.description!.trim()
        : event.title,
    initialAttendees: event.icsMeta?.attendees ?? const <CalendarAttendee>[],
    hasSchedule: true,
    itemOrigin: itemOrigin,
    locate: locate,
  );
}

Future<bool> _showMeetingRequestComposer({
  required BuildContext context,
  required CalendarModel model,
  required String title,
  required String defaultBody,
  required List<CalendarAttendee> initialAttendees,
  required bool hasSchedule,
  required MeetingItemOrigin itemOrigin,
  T Function<T>()? locate,
}) async {
  final BuildContext modalContext = context.calendarModalContext;
  final resolve = locate ?? context.read;
  final result = await showAdaptiveBottomSheet<bool>(
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>.value(value: resolve<SettingsCubit>()),
        BlocProvider<ProfileCubit>.value(value: resolve<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: resolve<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: resolve<ChatsCubit>()),
        BlocProvider<MeetingBloc>.value(value: resolve<MeetingBloc>()),
      ],
      child: MeetingRequestComposerSheet(
        model: model,
        title: title,
        defaultBody: defaultBody,
        initialAttendees: initialAttendees,
        hasSchedule: hasSchedule,
        itemOrigin: itemOrigin,
      ),
    ),
  );
  if (result == true && context.mounted) {
    FeedbackSystem.showSuccess(context, context.l10n.meetingRequestSent);
  }
  return result == true;
}

class MeetingRequestComposerSheet extends StatefulWidget {
  const MeetingRequestComposerSheet({
    super.key,
    required this.model,
    required this.title,
    required this.defaultBody,
    required this.initialAttendees,
    required this.hasSchedule,
    required this.itemOrigin,
    this.existingMeetingKey,
  });

  final CalendarModel model;
  final String title;
  final String defaultBody;
  final List<CalendarAttendee> initialAttendees;
  final bool hasSchedule;
  final MeetingItemOrigin itemOrigin;
  final String? existingMeetingKey;

  @override
  State<MeetingRequestComposerSheet> createState() =>
      _MeetingRequestComposerSheetState();
}

class _MeetingRequestComposerSheetState
    extends State<MeetingRequestComposerSheet> {
  late List<ComposerRecipient> _recipients;
  final TextEditingController _bodyController = TextEditingController();
  final Object _recipientTextInputTapRegionGroup = Object();

  String get _actionKey => _scheduledItemId(widget.model);

  @override
  void initState() {
    super.initState();
    _recipients = widget.initialAttendees
        .map(_recipientFromAttendee)
        .toList(growable: false);
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final action = context.select<MeetingBloc, MeetingActionState?>(
      (bloc) => bloc.state.actionFor(_actionKey),
    );
    final smtpEnabled = context.select<SettingsCubit, bool>(
      (cubit) => cubit.state.endpointConfig.smtpEnabled,
    );
    final rosterItems =
        context.watch<RosterCubit>().state.items ??
        (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
            as List<RosterItem>?) ??
        const <RosterItem>[];
    final chatsSelfJid = context.watch<ChatsCubit>().selfJid;
    final availableChats = context.select<ChatsCubit, List<Chat>>(
      (cubit) => cubit.state.recipientChats,
    );
    final profileState = context.watch<ProfileCubit>().state;
    final String? selfJid = profileState.jid.trim().isEmpty
        ? null
        : profileState.jid.trim();
    final selfIdentity = SelfAvatar(
      jid: selfJid,
      avatar: Avatar.tryParseOrNull(path: profileState.avatarPath, hash: null),
      hydrating: profileState.avatarHydrating,
    );
    return BlocListener<MeetingBloc, MeetingState>(
      listenWhen: (previous, current) {
        final previousAction = previous.actionFor(_actionKey);
        final currentAction = current.actionFor(_actionKey);
        return previousAction != currentAction &&
            currentAction?.status.isTerminal == true;
      },
      listener: _handleAction,
      child: AxiSheetScaffold.sections(
        header: AxiSheetHeader(
          title: Text(l10n.meetingRequestComposerTitle),
          subtitle: Text(l10n.meetingRequestComposerSubtitle),
          onClose: () => Navigator.of(context).maybePop(),
        ),
        footer: AxiSheetActions(
          children: [
            AxiButton(
              variant: AxiButtonVariant.primary,
              loading: action?.status.isSending == true,
              onPressed:
                  action?.status.isSending == true ||
                      !smtpEnabled ||
                      !widget.hasSchedule
                  ? null
                  : _send,
              widthBehavior: AxiButtonWidth.fit,
              leading: Icon(
                Icons.send,
                size: context.sizing.iconButtonIconSize,
              ),
              child: Text(l10n.meetingSendInvitationAction),
            ),
          ],
        ),
        sections: [
          AxiSheetSection.edge(
            child: BlocSelector<ChatsCubit, ChatsState, List<String>>(
              selector: (state) => state.recipientAddressSuggestions,
              builder: (context, recipientAddressSuggestions) =>
                  RecipientChipsBar(
                    recipients: _recipients,
                    availableChats: availableChats,
                    rosterItems: rosterItems,
                    databaseSuggestionAddresses: recipientAddressSuggestions,
                    selfJid: chatsSelfJid,
                    selfIdentity: selfIdentity,
                    latestStatuses:
                        action?.recipientStates.map(
                          (key, value) =>
                              MapEntry(ComposerRecipientKey(key), value),
                        ) ??
                        const {},
                    collapsedByDefault: false,
                    allowAddressTargets: true,
                    showSuggestionsWhenEmpty: true,
                    tapRegionGroup: _recipientTextInputTapRegionGroup,
                    onRecipientAdded: _addRecipient,
                    onRecipientRemoved: _removeRecipient,
                  ),
            ),
          ),
          AxiSheetSection(
            child: TaskDescriptionField(
              controller: _bodyController,
              hintText: l10n.calendarDescriptionHint,
              minLines: 2,
              maxLines: 4,
              contentPadding: EdgeInsets.symmetric(
                horizontal: context.spacing.m,
                vertical: context.spacing.m,
              ),
              groupId: _recipientTextInputTapRegionGroup,
            ),
          ),
          if (!widget.hasSchedule)
            AxiSheetSection(
              child: Text(
                l10n.meetingScheduleRequired,
                style: context.textTheme.muted,
              ),
            ),
          if (action?.status.isFailure == true)
            AxiSheetSection(
              child: Text(
                _meetingFailureLabel(context, action?.failure),
                style: context.textTheme.small,
              ),
            ),
        ],
      ),
    );
  }

  bool _addRecipient(Contact target) {
    if (_recipients.any((recipient) => recipient.key == target.key)) {
      return true;
    }
    setState(() {
      _recipients = List<ComposerRecipient>.from(_recipients)
        ..add(ComposerRecipient(target: target));
    });
    return true;
  }

  void _removeRecipient(String key) {
    setState(() {
      _recipients = _recipients
          .where((recipient) => recipient.key != key)
          .toList(growable: false);
    });
  }

  Future<void> _send() async {
    final visibleRecipients = _visibleEmailRecipients(context, _recipients);
    if (visibleRecipients == null || visibleRecipients.isEmpty) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.calendarTaskShareMissingRecipient,
      );
      return;
    }
    final enteredBody = _bodyController.text.trim();
    final body = enteredBody.isEmpty ? widget.defaultBody : enteredBody;
    if (!await _confirmMeetingEmailSend(
      context,
      recipients: visibleRecipients
          .map((recipient) => recipient.address)
          .toList(growable: false),
      body: body,
      attachmentName: widget.title,
    )) {
      return;
    }
    if (!mounted) {
      return;
    }
    context.read<MeetingBloc>().add(
      MeetingInvitationSendRequested(
        actionKey: _actionKey,
        model: widget.model,
        visibleRecipients: visibleRecipients,
        itemOrigin: widget.itemOrigin,
        existingMeetingKey: widget.existingMeetingKey,
        subject: context.l10n.meetingRequestSubject(widget.title),
        body: body,
      ),
    );
  }

  void _handleAction(BuildContext context, MeetingState state) {
    final action = state.actionFor(_actionKey);
    if (action?.status.isSuccess == true) {
      Navigator.of(context).pop(true);
      return;
    }
    FeedbackSystem.showError(
      context,
      _meetingFailureLabel(context, action?.failure),
    );
  }
}

Future<void> showMeetingDetailsSheet(
  BuildContext context, {
  required MeetingDetails meeting,
  T Function<T>()? locate,
}) async {
  final BuildContext modalContext = context.calendarModalContext;
  final resolve = locate ?? context.read;
  await showAdaptiveBottomSheet<void>(
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    surfacePadding: EdgeInsets.zero,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider<MeetingBloc>.value(value: resolve<MeetingBloc>()),
        BlocProvider<CalendarBloc>.value(value: resolve<CalendarBloc>()),
        BlocProvider<SettingsCubit>.value(value: resolve<SettingsCubit>()),
        BlocProvider<ProfileCubit>.value(value: resolve<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: resolve<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: resolve<ChatsCubit>()),
      ],
      child: AxiSheetScaffold.sections(
        header: AxiSheetHeader(
          title: Text(context.l10n.meetingDetailsTitle),
          onClose: () => Navigator.of(modalContext).maybePop(),
        ),
        sections: [
          AxiSheetSection(child: MeetingCard(meetingDetails: meeting)),
        ],
      ),
    ),
  );
}

class MeetingCalendarItemMarker extends StatelessWidget {
  const MeetingCalendarItemMarker({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CalendarBloc, CalendarState, bool>(
      selector: (state) => state.isMeetingCalendarItem(itemId),
      builder: (context, isMeeting) {
        if (!isMeeting) {
          return const SizedBox.shrink();
        }
        return AxiTooltip(
          builder: (_) => Text(context.l10n.meetingDetailsTitle),
          child: Icon(
            Icons.groups_outlined,
            size: context.sizing.menuItemIconSize,
            color: context.colorScheme.primary,
          ),
        );
      },
    );
  }
}

class MeetingRequestsSheet extends StatelessWidget {
  const MeetingRequestsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, List<MeetingDetails>>(
      selector: (state) => state.requests,
      builder: (context, requests) => AxiSheetScaffold.sections(
        header: AxiSheetHeader(
          title: Text(context.l10n.meetingRequestsTitle),
          onClose: () => Navigator.of(context).maybePop(),
        ),
        sections: requests.isEmpty
            ? [
                AxiSheetSection(
                  child: Text(
                    context.l10n.meetingRequestsEmpty,
                    style: context.textTheme.muted,
                  ),
                ),
              ]
            : [
                for (final request in requests)
                  AxiSheetSection(child: MeetingCard(meetingDetails: request)),
              ],
      ),
    );
  }
}

class MeetingCard extends StatelessWidget {
  const MeetingCard({
    super.key,
    required this.meetingDetails,
    this.compact = false,
  });

  final MeetingDetails meetingDetails;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final details = meetingDetails;
    final meeting = details.meeting;
    final calendarModel = context.watch<CalendarBloc>().state.model;
    final requestModel = meeting.role.canManage
        ? meeting.lifecycle == MeetingLifecycle.draft
              ? details.scheduling?.model
              : _calendarModelForMeeting(meeting, calendarModel)
        : null;
    final requestTask = requestModel?.tasks.values.firstOrNull;
    final requestDayEvent = requestModel?.dayEvents.values.firstOrNull;
    final requestTitle = requestTask?.title ?? requestDayEvent?.title;
    final String title = requestTitle?.trim().isNotEmpty == true
        ? requestTitle!.trim()
        : details.title?.trim().isNotEmpty == true
        ? details.title!.trim()
        : meeting.key.uid;
    final DateTime? start =
        requestTask?.scheduledTime ??
        requestDayEvent?.startDate ??
        details.start;
    final DateTime? end =
        requestTask?.endDate ?? requestDayEvent?.endDate ?? details.end;
    final String? location = (requestTask?.location ?? details.location)
        ?.trim();
    final String? description =
        (requestTask?.description ??
                requestDayEvent?.description ??
                details.description)
            ?.trim();
    final attendees = requestModel == null
        ? details.scheduling?.attendees ?? const <CalendarAttendee>[]
        : _meetingAttendees(requestModel);
    final attendeeLabels = attendees
        .map((attendee) {
          final participant = details.participants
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
            allDay: details.isAllDay,
          );
    final action = context.select<MeetingBloc, MeetingActionState?>(
      (bloc) => bloc.state.actionFor(_meetingActionKey(meeting)),
    );
    final smtpEnabled = context.select<SettingsCubit, bool>(
      (cubit) => cubit.state.endpointConfig.smtpEnabled,
    );
    final bool responding =
        action?.status.isSending == true &&
        action?.kind == MeetingActionKind.response;
    final bool canRespond =
        meeting.role.canRespond &&
        meeting.lifecycle != MeetingLifecycle.cancelled &&
        meeting.lifecycle != MeetingLifecycle.invalid &&
        details.scheduling != null &&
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
        if (description != null && description.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            description,
            maxLines: compact ? 3 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: context.textTheme.small,
          ),
        ],
        if (meeting.lifecycle == MeetingLifecycle.invalid ||
            details.scheduling == null) ...[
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
              for (final response in const [
                CalendarParticipantStatus.accepted,
                CalendarParticipantStatus.tentative,
                CalendarParticipantStatus.declined,
              ])
                _MeetingResponseButton(
                  status: response,
                  details: details,
                  loading: responding && action?.responseStatus == response,
                  disabled: action?.status.isSending == true,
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
                kind: meeting.lifecycle == MeetingLifecycle.draft
                    ? MeetingActionKind.invitation
                    : MeetingActionKind.update,
                details: details,
                requestModel: requestModel,
                visibleAttendees: attendees,
                loading:
                    action?.status.isSending == true &&
                    (action?.kind == MeetingActionKind.invitation ||
                        action?.kind == MeetingActionKind.update),
                disabled: action?.status.isSending == true,
              ),
              if (meeting.lifecycle != MeetingLifecycle.draft)
                _MeetingOrganizerButton(
                  kind: MeetingActionKind.cancellation,
                  details: details,
                  requestModel: requestModel,
                  visibleAttendees: attendees,
                  loading:
                      action?.status.isSending == true &&
                      action?.kind == MeetingActionKind.cancellation,
                  disabled: action?.status.isSending == true,
                ),
            ],
          ),
        ],
        if (action?.status.isFailure == true) ...[
          SizedBox(height: context.spacing.s),
          Text(
            _meetingFailureLabel(context, action?.failure),
            style: context.textTheme.small,
          ),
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

class _MeetingOrganizerButton extends StatelessWidget {
  const _MeetingOrganizerButton({
    required this.kind,
    required this.details,
    required this.requestModel,
    required this.visibleAttendees,
    required this.loading,
    required this.disabled,
  });

  final MeetingActionKind kind;
  final MeetingDetails details;
  final CalendarModel? requestModel;
  final List<CalendarAttendee> visibleAttendees;
  final bool loading;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final label = switch (kind) {
      MeetingActionKind.invitation => context.l10n.meetingSendInvitationAction,
      MeetingActionKind.update => context.l10n.meetingSendUpdateAction,
      MeetingActionKind.cancellation => context.l10n.meetingCancelAction,
      MeetingActionKind.response => throw StateError('Unexpected response'),
    };
    return AxiButton.outline(
      size: AxiButtonSize.sm,
      loading: loading,
      onPressed:
          disabled ||
              (kind != MeetingActionKind.cancellation && requestModel == null)
          ? null
          : () => _showMeetingActionSheet(
              context,
              kind: kind,
              details: details,
              requestModel: requestModel,
              initialRecipients: visibleAttendees
                  .map(_recipientFromAttendee)
                  .toList(growable: false),
            ),
      child: Text(label),
    );
  }
}

class _MeetingResponseButton extends StatelessWidget {
  const _MeetingResponseButton({
    required this.status,
    required this.details,
    required this.loading,
    required this.disabled,
  });

  final CalendarParticipantStatus status;
  final MeetingDetails details;
  final bool loading;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      CalendarParticipantStatus.accepted => context.l10n.meetingAcceptAction,
      CalendarParticipantStatus.tentative =>
        context.l10n.meetingTentativeAction,
      CalendarParticipantStatus.declined => context.l10n.meetingDeclineAction,
      _ => throw ArgumentError.value(status, 'status'),
    };
    return AxiButton.outline(
      size: AxiButtonSize.sm,
      loading: loading,
      onPressed: disabled
          ? null
          : () => _showMeetingActionSheet(
              context,
              kind: MeetingActionKind.response,
              details: details,
              responseStatus: status,
              initialRecipients: [
                ComposerRecipient(
                  target: Contact.address(
                    address: details.meeting.organizerAddress,
                    displayName: details.scheduling?.organizer.commonName ?? '',
                    transport: MessageTransport.email,
                  ),
                  pinned: true,
                ),
              ],
            ),
      child: Text(label),
    );
  }
}

Future<void> _showMeetingActionSheet(
  BuildContext context, {
  required MeetingActionKind kind,
  required MeetingDetails details,
  required List<ComposerRecipient> initialRecipients,
  CalendarModel? requestModel,
  CalendarParticipantStatus? responseStatus,
}) async {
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
        BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
        BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
      ],
      child: _MeetingActionSheet(
        kind: kind,
        details: details,
        requestModel: requestModel,
        responseStatus: responseStatus,
        initialRecipients: initialRecipients,
      ),
    ),
  );
}

class _MeetingActionSheet extends StatefulWidget {
  const _MeetingActionSheet({
    required this.kind,
    required this.details,
    required this.initialRecipients,
    this.requestModel,
    this.responseStatus,
  });

  final MeetingActionKind kind;
  final MeetingDetails details;
  final List<ComposerRecipient> initialRecipients;
  final CalendarModel? requestModel;
  final CalendarParticipantStatus? responseStatus;

  @override
  State<_MeetingActionSheet> createState() => _MeetingActionSheetState();
}

class _MeetingActionSheetState extends State<_MeetingActionSheet> {
  late List<ComposerRecipient> _recipients;
  late final List<ComposerRecipient> _originalRecipients;
  late final TextEditingController _titleController;
  final TextEditingController _bodyController = TextEditingController();
  late final TextEditingController _locationController;
  DateTime? _start;
  DateTime? _end;
  final Object _recipientTextInputTapRegionGroup = Object();

  String get _actionKey => _meetingActionKey(widget.details.meeting);

  bool get _recipientsAreEditable =>
      widget.kind == MeetingActionKind.invitation ||
      widget.kind == MeetingActionKind.update;

  bool get _meetingDetailsAreEditable => _recipientsAreEditable;

  @override
  void initState() {
    super.initState();
    _recipients = widget.initialRecipients;
    _originalRecipients = List<ComposerRecipient>.from(
      widget.initialRecipients,
    );
    final task = widget.requestModel?.tasks.values.firstOrNull;
    final event = widget.requestModel?.dayEvents.values.firstOrNull;
    _titleController = TextEditingController(
      text: task?.title ?? event?.title ?? widget.details.title,
    );
    _bodyController.text =
        task?.description ??
        event?.description ??
        widget.details.description ??
        '';
    _locationController = TextEditingController(text: task?.location);
    _start = task?.scheduledTime ?? event?.startDate ?? widget.details.start;
    _end = task?.effectiveEndDate ?? event?.endDate ?? widget.details.end;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = context.select<MeetingBloc, MeetingActionState?>(
      (bloc) => bloc.state.actionFor(_actionKey),
    );
    final smtpEnabled = context.select<SettingsCubit, bool>(
      (cubit) => cubit.state.endpointConfig.smtpEnabled,
    );
    final rosterItems =
        context.watch<RosterCubit>().state.items ??
        (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
            as List<RosterItem>?) ??
        const <RosterItem>[];
    final profileState = context.watch<ProfileCubit>().state;
    final String? selfJid = profileState.jid.trim().isEmpty
        ? null
        : profileState.jid.trim();
    final selfIdentity = SelfAvatar(
      jid: selfJid,
      avatar: Avatar.tryParseOrNull(path: profileState.avatarPath, hash: null),
      hydrating: profileState.avatarHydrating,
    );
    final removedRecipients = _removedRecipients();
    return BlocListener<MeetingBloc, MeetingState>(
      listenWhen: (previous, current) {
        final previousAction = previous.actionFor(_actionKey);
        final currentAction = current.actionFor(_actionKey);
        return previousAction != currentAction &&
            currentAction?.status.isTerminal == true;
      },
      listener: _handleAction,
      child: AxiSheetScaffold.sections(
        header: AxiSheetHeader(
          title: Text(_meetingActionLabel(context, widget.kind)),
          subtitle: Text(context.l10n.meetingRequestComposerSubtitle),
          onClose: () => Navigator.of(context).maybePop(),
        ),
        footer: AxiSheetActions(
          children: [
            AxiButton(
              variant: AxiButtonVariant.primary,
              loading: action?.status.isSending == true,
              onPressed: action?.status.isSending == true || !smtpEnabled
                  ? null
                  : _send,
              widthBehavior: AxiButtonWidth.fit,
              leading: Icon(
                widget.kind == MeetingActionKind.cancellation
                    ? Icons.event_busy_outlined
                    : Icons.send,
                size: context.sizing.iconButtonIconSize,
              ),
              child: Text(_meetingActionLabel(context, widget.kind)),
            ),
          ],
        ),
        sections: [
          if (_meetingDetailsAreEditable)
            AxiSheetSection(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TaskTitleField(
                    controller: _titleController,
                    autofocus: false,
                    labelText: context.l10n.commonTitle,
                    hintText: context.l10n.commonTitle,
                  ),
                  SizedBox(height: context.spacing.m),
                  TaskDescriptionField(
                    controller: _bodyController,
                    hintText: context.l10n.calendarDescriptionHint,
                    minLines: 2,
                    maxLines: 4,
                    groupId: _recipientTextInputTapRegionGroup,
                  ),
                  SizedBox(height: context.spacing.m),
                  TaskTextField(
                    controller: _locationController,
                    labelText: context.l10n.calendarBatchLocation,
                    hintText: context.l10n.calendarLocationHint,
                  ),
                ],
              ),
            ),
          if (_meetingDetailsAreEditable)
            AxiSheetSection(
              child: ScheduleRangeFields(
                start: _start,
                end: _end,
                showTimeSelectors:
                    widget.requestModel?.tasks.isNotEmpty == true,
                onStartChanged: (value) {
                  if (value == null) {
                    return;
                  }
                  setState(() {
                    _start = value;
                    if (_end?.isBefore(value) == true) {
                      _end = value;
                    }
                  });
                },
                onEndChanged: (value) {
                  setState(() => _end = value);
                },
              ),
            ),
          AxiSheetSection.edge(
            child: BlocSelector<ChatsCubit, ChatsState, List<String>>(
              selector: (state) => state.recipientAddressSuggestions,
              builder: (context, recipientAddressSuggestions) =>
                  RecipientChipsBar(
                    recipients: _recipients,
                    availableChats: context
                        .watch<ChatsCubit>()
                        .state
                        .recipientChats,
                    rosterItems: rosterItems,
                    databaseSuggestionAddresses: recipientAddressSuggestions,
                    selfJid: context.watch<ChatsCubit>().selfJid,
                    selfIdentity: selfIdentity,
                    latestStatuses:
                        action?.recipientStates.map(
                          (key, value) =>
                              MapEntry(ComposerRecipientKey(key), value),
                        ) ??
                        const {},
                    collapsedByDefault: false,
                    allowAddressTargets: _recipientsAreEditable,
                    showSuggestionsWhenEmpty: _recipientsAreEditable,
                    readOnly: !_recipientsAreEditable,
                    tapRegionGroup: _recipientTextInputTapRegionGroup,
                    onRecipientAdded: _addRecipient,
                    onRecipientRemoved: _removeRecipient,
                  ),
            ),
          ),
          if (widget.kind == MeetingActionKind.update &&
              removedRecipients.isNotEmpty)
            AxiSheetSection.edge(
              child: RecipientChipsBar(
                recipients: removedRecipients,
                availableChats: context
                    .watch<ChatsCubit>()
                    .state
                    .recipientChats,
                rosterItems: rosterItems,
                selfJid: context.watch<ChatsCubit>().selfJid,
                selfIdentity: selfIdentity,
                latestStatuses:
                    action?.recipientStates.map(
                      (key, value) =>
                          MapEntry(ComposerRecipientKey(key), value),
                    ) ??
                    const {},
                collapsedByDefault: false,
                visibilityLabel: context.l10n.meetingRemovedRecipientsLabel,
                allowAddressTargets: false,
                showSuggestionsWhenEmpty: false,
                readOnly: true,
                onRecipientAdded: (_) => false,
                onRecipientRemoved: (_) {},
              ),
            ),
          if (!_meetingDetailsAreEditable)
            AxiSheetSection(
              child: TaskDescriptionField(
                controller: _bodyController,
                hintText: _defaultBody(context),
                minLines: 2,
                maxLines: 4,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: context.spacing.m,
                  vertical: context.spacing.m,
                ),
                groupId: _recipientTextInputTapRegionGroup,
              ),
            ),
          if (action?.status.isFailure == true)
            AxiSheetSection(
              child: Text(
                _meetingFailureLabel(context, action?.failure),
                style: context.textTheme.small,
              ),
            ),
        ],
      ),
    );
  }

  bool _addRecipient(Contact target) {
    if (!_recipientsAreEditable ||
        _recipients.any((recipient) => recipient.key == target.key)) {
      return false;
    }
    setState(() {
      _recipients = List<ComposerRecipient>.from(_recipients)
        ..add(ComposerRecipient(target: target));
    });
    return true;
  }

  void _removeRecipient(String key) {
    if (!_recipientsAreEditable) {
      return;
    }
    setState(() {
      _recipients = _recipients
          .where((recipient) => recipient.key != key)
          .toList(growable: false);
    });
  }

  List<ComposerRecipient> _removedRecipients() {
    final currentAddresses = _recipients
        .map((recipient) => recipient.target.preferredEmailAddress)
        .whereType<String>()
        .toList(growable: false);
    return _originalRecipients
        .where(
          (recipient) => !currentAddresses.any(
            (address) => sameBareAddress(
              address,
              recipient.target.preferredEmailAddress,
            ),
          ),
        )
        .toList(growable: false);
  }

  Future<void> _send() async {
    final visibleRecipients = _visibleEmailRecipients(context, _recipients);
    if (visibleRecipients == null || visibleRecipients.isEmpty) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.calendarTaskShareMissingRecipient,
      );
      return;
    }
    final removedRecipients = _visibleEmailRecipients(
      context,
      _removedRecipients(),
    );
    if (removedRecipients == null) {
      return;
    }
    final String title = _meetingDetailsAreEditable
        ? _titleController.text.trim()
        : _meetingTitle(widget.details, widget.requestModel);
    if (_meetingDetailsAreEditable &&
        (title.isEmpty ||
            _start == null ||
            _end == null ||
            _end!.isBefore(_start!))) {
      FeedbackSystem.showError(context, context.l10n.meetingScheduleRequired);
      return;
    }
    final enteredBody = _bodyController.text.trim();
    final body = enteredBody.isEmpty ? _defaultBody(context) : enteredBody;
    if (!await _confirmMeetingEmailSend(
      context,
      recipients: <EmailRecipientIntent>[
        ...visibleRecipients,
        ...removedRecipients,
      ].map((recipient) => recipient.address).toList(growable: false),
      body: body,
      attachmentName: title,
    )) {
      return;
    }
    if (!mounted) {
      return;
    }
    final meeting = widget.details.meeting;
    switch (widget.kind) {
      case MeetingActionKind.invitation:
        final model = _updatedRequestModel();
        if (model == null) {
          return;
        }
        context.read<MeetingBloc>().add(
          MeetingInvitationSendRequested(
            actionKey: _actionKey,
            model: model,
            visibleRecipients: visibleRecipients,
            itemOrigin: meeting.itemOrigin,
            existingMeetingKey: meeting.key.value,
            subject: context.l10n.meetingRequestSubject(title),
            body: body,
          ),
        );
      case MeetingActionKind.update:
        final model = _updatedRequestModel();
        if (model == null) {
          return;
        }
        context.read<MeetingBloc>().add(
          MeetingUpdateSendRequested(
            actionKey: _actionKey,
            meetingKey: meeting.key.value,
            model: model,
            visibleRecipients: visibleRecipients,
            visibleRemovedRecipients: removedRecipients,
            subject: context.l10n.meetingUpdateSubject(title),
            body: body,
          ),
        );
      case MeetingActionKind.response:
        final status = widget.responseStatus;
        if (status == null) {
          return;
        }
        context.read<MeetingBloc>().add(
          MeetingResponseSendRequested(
            actionKey: _actionKey,
            meetingKey: meeting.key.value,
            status: status,
            visibleRecipients: visibleRecipients,
            subject: context.l10n.meetingResponseSubject(title),
            body: body,
          ),
        );
      case MeetingActionKind.cancellation:
        context.read<MeetingBloc>().add(
          MeetingCancellationSendRequested(
            actionKey: _actionKey,
            meetingKey: meeting.key.value,
            visibleRecipients: visibleRecipients,
            subject: context.l10n.meetingCancelSubject(title),
            body: body,
          ),
        );
    }
  }

  String _defaultBody(BuildContext context) {
    final title = _meetingTitle(widget.details, widget.requestModel);
    return switch (widget.kind) {
      MeetingActionKind.invitation =>
        widget.details.description?.trim().isNotEmpty == true
            ? widget.details.description!.trim()
            : title,
      MeetingActionKind.update => context.l10n.meetingUpdateBody(title),
      MeetingActionKind.cancellation => context.l10n.meetingCancelBody(title),
      MeetingActionKind.response => switch (widget.responseStatus) {
        CalendarParticipantStatus.accepted =>
          context.l10n.meetingResponseAcceptedBody(title),
        CalendarParticipantStatus.tentative =>
          context.l10n.meetingResponseTentativeBody(title),
        CalendarParticipantStatus.declined =>
          context.l10n.meetingResponseDeclinedBody(title),
        _ => throw ArgumentError.value(widget.responseStatus, 'responseStatus'),
      },
    };
  }

  CalendarModel? _updatedRequestModel() {
    final model = widget.requestModel;
    if (model == null || !_meetingDetailsAreEditable) {
      return model;
    }
    final start = _start;
    final end = _end;
    if (start == null || end == null) {
      return null;
    }
    final String? description = _bodyController.text.trim().isEmpty
        ? null
        : _bodyController.text.trim();
    final String? location = _locationController.text.trim().isEmpty
        ? null
        : _locationController.text.trim();
    final task = model.tasks.values.firstOrNull;
    if (task != null) {
      return CalendarModel.empty()
          .copyWith(collection: model.collection)
          .addTask(
            task.copyWith(
              title: _titleController.text.trim(),
              description: description,
              scheduledTime: start,
              duration: end.difference(start),
              endDate: end,
              location: location,
              modifiedAt: DateTime.now(),
            ),
          );
    }
    final event = model.dayEvents.values.firstOrNull;
    if (event == null) {
      return null;
    }
    return CalendarModel.empty()
        .copyWith(collection: model.collection)
        .addDayEvent(
          event.normalizedCopy(
            title: _titleController.text.trim(),
            description: description,
            startDate: start,
            endDate: end,
            modifiedAt: DateTime.now(),
          ),
        );
  }

  void _handleAction(BuildContext context, MeetingState state) {
    final action = state.actionFor(_actionKey);
    if (action?.status.isSuccess == true) {
      Navigator.of(context).pop();
      FeedbackSystem.showSuccess(context, context.l10n.meetingRequestSent);
      return;
    }
    FeedbackSystem.showError(
      context,
      _meetingFailureLabel(context, action?.failure),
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
    return CalendarModel.empty()
        .copyWith(collection: calendarModel.collection)
        .addTask(task);
  }
  final dayEvent = calendarModel.dayEvents[itemId];
  return dayEvent == null
      ? null
      : CalendarModel.empty()
            .copyWith(collection: calendarModel.collection)
            .addDayEvent(dayEvent);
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

String _scheduledItemId(CalendarModel model) {
  final task = model.tasks.values.firstOrNull;
  if (task != null) {
    return baseTaskIdFrom(task.id);
  }
  final event = model.dayEvents.values.firstOrNull;
  if (event != null) {
    return event.id;
  }
  throw StateError('Meeting model has no scheduled item');
}

String _meetingActionKey(MeetingRecord meeting) => meeting.key.value;

String _meetingTitle(MeetingDetails details, CalendarModel? requestModel) {
  final task = requestModel?.tasks.values.firstOrNull;
  final event = requestModel?.dayEvents.values.firstOrNull;
  final title = task?.title ?? event?.title ?? details.title;
  return title?.trim().isNotEmpty == true
      ? title!.trim()
      : details.meeting.key.uid;
}

List<CalendarAttendee> _meetingAttendees(CalendarModel model) {
  final task = model.tasks.values.firstOrNull;
  if (task != null) {
    return task.icsMeta?.attendees ?? const <CalendarAttendee>[];
  }
  return model.dayEvents.values.firstOrNull?.icsMeta?.attendees ??
      const <CalendarAttendee>[];
}

String _meetingActionLabel(BuildContext context, MeetingActionKind kind) {
  return switch (kind) {
    MeetingActionKind.invitation => context.l10n.meetingSendInvitationAction,
    MeetingActionKind.update => context.l10n.meetingSendUpdateAction,
    MeetingActionKind.response => context.l10n.meetingRespondAction,
    MeetingActionKind.cancellation => context.l10n.meetingCancelAction,
  };
}

String _meetingFailureLabel(BuildContext context, MeetingFailure? failure) {
  return failure == MeetingFailure.invalidMeeting
      ? context.l10n.meetingScheduleRequired
      : context.l10n.meetingSendFailed;
}

String _meetingStatusLabel(BuildContext context, MeetingLifecycle lifecycle) {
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
