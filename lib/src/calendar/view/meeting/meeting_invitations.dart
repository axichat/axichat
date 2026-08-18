// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_scheduling.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class MeetingCard extends StatelessWidget {
  const MeetingCard({
    super.key,
    required this.meetingDetails,
    this.compact = false,
    this.action,
    this.compactSourceText,
    this.actionsEnabled = false,
    this.onResponse,
    this.onCancel,
    this.onRetry,
    this.onOpen,
  });

  final MeetingDetails meetingDetails;
  final bool compact;
  final MeetingActionState? action;
  final String? compactSourceText;
  final bool actionsEnabled;
  final ValueChanged<CalendarParticipantStatus>? onResponse;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final details = meetingDetails;
    final meeting = details.record;
    final sourceMessage = details.sourceMessage;
    if (compact &&
        sourceMessage?.method.isReply == true &&
        sourceMessage?.replyingAttendeeAddress != null &&
        sourceMessage?.replyingAttendeeStatus != null) {
      return _MeetingReplySummaryCard(
        details: details,
        message: sourceMessage!,
      );
    }
    final String title = details.title?.trim().isNotEmpty == true
        ? details.title!.trim()
        : meeting.key.uid;
    final DateTime? start = details.start;
    final DateTime? end = details.end;
    final String? location = details.location?.trim();
    final String? meetingUrl = details.url?.trim();
    final String? description = details.description?.trim();
    final attendees =
        details.scheduling?.attendees ?? const <CalendarAttendee>[];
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
    final bool responding =
        action?.status.isSending == true &&
        action?.kind == MeetingActionKind.response;
    final bool canRespond =
        details.canSendResponse && actionsEnabled && onResponse != null;
    final bool canManage =
        details.canCancel && actionsEnabled && onCancel != null;
    final bool canRetry = details.canRetry && actionsEnabled && onRetry != null;
    if (compact) {
      return _CompactMeetingCard(
        title: compactSourceText?.trim() == title ? null : title,
        lifecycle: meeting.lifecycle,
        range: range,
        hasWarning: details.hasSenderIdentityWarning,
        action: action,
        canRespond: canRespond,
        canManage: canManage,
        canRetry: canRetry,
        onResponse: onResponse,
        onCancel: onCancel,
        onRetry: onRetry,
        onOpen: onOpen,
      );
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(title, style: context.textTheme.h4)),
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
        if (details.localAccountAddress != null) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            context.l10n.commonRangeLabel(
              context.l10n.settingsSectionAccount,
              details.localAccountAddress!,
            ),
            style: context.textTheme.small,
          ),
        ],
        if (attendeeLabels.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            context.l10n.meetingAttendeesLabel(attendeeLabels.join(', ')),
            style: context.textTheme.small,
          ),
        ],
        if (range != null) ...[
          SizedBox(height: context.spacing.xs),
          Text(range, style: context.textTheme.small),
        ],
        if (details.scheduling?.model?.collection?.timeZone
            case final timeZone?) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            context.l10n.commonRangeLabel(
              context.l10n.meetingTimeZoneLabel,
              timeZone,
            ),
            style: context.textTheme.small,
          ),
        ],
        if (location != null && location.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Text(
            context.l10n.meetingLocationLabel(location),
            style: context.textTheme.small,
          ),
        ],
        if (meetingUrl != null && meetingUrl.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.link_outlined,
                size: context.sizing.menuItemIconSize,
                color: context.colorScheme.mutedForeground,
              ),
              SizedBox(width: context.spacing.xs),
              Expanded(
                child: AxiLink(text: meetingUrl, link: meetingUrl),
              ),
            ],
          ),
        ],
        if (description != null && description.isNotEmpty) ...[
          SizedBox(height: context.spacing.xs),
          Text(description, style: context.textTheme.small),
        ],
        if (meeting.lifecycle == MeetingLifecycle.invalid ||
            details.scheduling == null) ...[
          SizedBox(height: context.spacing.s),
          Text(
            context.l10n.meetingInvitationUnsupported,
            style: context.textTheme.small,
          ),
        ],
        if (details.hasSenderIdentityWarning) ...[
          SizedBox(height: context.spacing.s),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                size: context.sizing.menuItemIconSize,
                color: context.colorScheme.mutedForeground,
              ),
              SizedBox(width: context.spacing.xs),
              Expanded(
                child: Text(
                  context.l10n.meetingRelayWarning,
                  style: context.textTheme.small,
                ),
              ),
            ],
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
                  loading: responding && action?.responseStatus == response,
                  disabled: action?.status.isSending == true,
                  onPressed: () => onResponse!(response),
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
                loading:
                    action?.status.isSending == true &&
                    action?.kind == MeetingActionKind.cancellation,
                disabled: action?.status.isSending == true,
                onPressed: onCancel!,
              ),
            ],
          ),
        ],
        if (canRetry) ...[
          SizedBox(height: context.spacing.m),
          AxiButton.outline(
            size: AxiButtonSize.sm,
            loading:
                action?.status.isSending == true &&
                action?.kind == MeetingActionKind.retry,
            onPressed: action?.status.isSending == true ? null : onRetry,
            child: Text(context.l10n.commonRetry),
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
    return content;
  }
}

class _CompactMeetingCard extends StatelessWidget {
  const _CompactMeetingCard({
    required this.title,
    required this.lifecycle,
    required this.range,
    required this.hasWarning,
    required this.action,
    required this.canRespond,
    required this.canManage,
    required this.canRetry,
    required this.onResponse,
    required this.onCancel,
    required this.onRetry,
    required this.onOpen,
  });

  final String? title;
  final MeetingLifecycle lifecycle;
  final String? range;
  final bool hasWarning;
  final MeetingActionState? action;
  final bool canRespond;
  final bool canManage;
  final bool canRetry;
  final ValueChanged<CalendarParticipantStatus>? onResponse;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return AxiModalSurface(
      padding: EdgeInsets.all(context.spacing.s),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.label,
                  ),
                ),
              ],
            ),
          Text(
            range == null
                ? _meetingStatusLabel(context, lifecycle)
                : context.l10n.commonRangeLabel(
                    range!,
                    _meetingStatusLabel(context, lifecycle),
                  ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.small,
          ),
          if (hasWarning)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.mutedForeground,
                ),
                SizedBox(width: context.spacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.meetingRelayWarning,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.small,
                  ),
                ),
              ],
            ),
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              if (onOpen != null)
                AxiButton.ghost(
                  size: AxiButtonSize.sm,
                  onPressed: onOpen,
                  child: Text(context.l10n.meetingDetailsTitle),
                ),
              if (canRespond)
                for (final response in const [
                  CalendarParticipantStatus.accepted,
                  CalendarParticipantStatus.tentative,
                  CalendarParticipantStatus.declined,
                ])
                  _MeetingResponseButton(
                    status: response,
                    loading:
                        action?.status.isSending == true &&
                        action?.kind == MeetingActionKind.response &&
                        action?.responseStatus == response,
                    disabled: action?.status.isSending == true,
                    onPressed: () => onResponse!(response),
                  ),
              if (canManage)
                _MeetingOrganizerButton(
                  loading:
                      action?.status.isSending == true &&
                      action?.kind == MeetingActionKind.cancellation,
                  disabled: action?.status.isSending == true,
                  onPressed: onCancel!,
                ),
              if (canRetry)
                AxiButton.outline(
                  size: AxiButtonSize.sm,
                  loading:
                      action?.status.isSending == true &&
                      action?.kind == MeetingActionKind.retry,
                  onPressed: action?.status.isSending == true ? null : onRetry,
                  child: Text(context.l10n.commonRetry),
                ),
            ],
          ),
          if (action?.status.isFailure == true)
            Text(
              _meetingFailureLabel(context, action?.failure),
              style: context.textTheme.small,
            ),
        ],
      ),
    );
  }
}

class MeetingActionCard extends StatelessWidget {
  const MeetingActionCard({
    super.key,
    required this.meetingDetails,
    this.compact = false,
    this.actionsEnabled = true,
    this.compactSourceText,
    this.onOpen,
  });

  final MeetingDetails meetingDetails;
  final bool compact;
  final bool actionsEnabled;
  final String? compactSourceText;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      ({MeetingActionState? action, bool schedulingEnabled})
    >(
      selector: (state) => (
        action:
            state
                    .actionFor(meetingDetails.record.key.value)
                    ?.status
                    .isSending ==
                true
            ? state.actionFor(meetingDetails.record.key.value)
            : null,
        schedulingEnabled: state.schedulingEnabled,
      ),
      builder: (context, presentation) {
        final requestModel = meetingDetails.scheduling?.model;
        final attendees =
            meetingDetails.scheduling?.attendees ?? const <CalendarAttendee>[];
        return MeetingCard(
          meetingDetails: meetingDetails,
          compact: compact,
          action: presentation.action,
          compactSourceText: compactSourceText,
          actionsEnabled: actionsEnabled && presentation.schedulingEnabled,
          onResponse: (status) => _showMeetingActionSheet(
            context,
            kind: MeetingActionKind.response,
            details: meetingDetails,
            responseStatus: status,
            initialRecipients: [
              ComposerRecipient(
                target: Contact.address(
                  address: meetingDetails.record.organizerAddress,
                  displayName:
                      meetingDetails.scheduling?.organizer.commonName ?? '',
                  transport: MessageTransport.email,
                ),
                pinned: true,
              ),
            ],
          ),
          onCancel: () => _showMeetingActionSheet(
            context,
            kind: MeetingActionKind.cancellation,
            details: meetingDetails,
            requestModel: requestModel,
            initialRecipients: attendees
                .map(_recipientFromAttendee)
                .toList(growable: false),
          ),
          onRetry: () => _showMeetingActionSheet(
            context,
            kind: MeetingActionKind.retry,
            details: meetingDetails,
            initialRecipients: meetingDetails.record.pendingRecipientAddresses
                .map(
                  (address) => ComposerRecipient(
                    target: Contact.address(
                      address: address,
                      displayName:
                          attendees
                              .where(
                                (attendee) =>
                                    sameBareAddress(attendee.address, address),
                              )
                              .firstOrNull
                              ?.commonName ??
                          '',
                      transport: MessageTransport.email,
                    ),
                    pinned: true,
                  ),
                )
                .toList(growable: false),
          ),
          onOpen: onOpen,
        );
      },
    );
  }
}

class MeetingSourceMessageCard extends StatelessWidget {
  const MeetingSourceMessageCard({
    super.key,
    required this.deltaAccountId,
    required this.sourceStanzaId,
    required this.fallback,
    required this.actionsEnabled,
    required this.sourceText,
    this.onOpen,
  });

  final int deltaAccountId;
  final String sourceStanzaId;
  final Widget fallback;
  final bool actionsEnabled;
  final String sourceText;
  final ValueChanged<MeetingDetails>? onOpen;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, List<MeetingDetails>>(
      selector: (state) => state.meetingsForSource(
        deltaAccountId: deltaAccountId,
        stanzaId: sourceStanzaId,
      ),
      builder: (context, meetings) {
        if (meetings.isEmpty) {
          return fallback;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < meetings.length; index++) ...[
              if (index > 0) SizedBox(height: context.spacing.s),
              MeetingActionCard(
                meetingDetails: meetings[index],
                compact: true,
                compactSourceText: sourceText,
                actionsEnabled: actionsEnabled,
                onOpen: onOpen == null ? null : () => onOpen!(meetings[index]),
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
    required this.details,
    required this.message,
  });

  final MeetingDetails details;
  final MeetingMessageRecord message;

  @override
  Widget build(BuildContext context) {
    final String address = message.replyingAttendeeAddress!;
    final String? commonName = details.scheduling?.attendees
        .where((attendee) => sameBareAddress(attendee.address, address))
        .firstOrNull
        ?.commonName
        ?.trim();
    final String attendeeLabel = commonName?.isNotEmpty == true
        ? commonName!
        : address;
    final status = message.replyingAttendeeStatus!;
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.textTheme.label),
                if (message.warnings.contains(
                  CalendarSchedulingWarning.senderOrganizerMismatch,
                )) ...[
                  SizedBox(height: context.spacing.xs),
                  Text(
                    context.l10n.meetingRelayWarning,
                    style: context.textTheme.small,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MeetingOrganizerButton extends StatelessWidget {
  const _MeetingOrganizerButton({
    required this.loading,
    required this.disabled,
    required this.onPressed,
  });

  final bool loading;
  final bool disabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiButton.outline(
      size: AxiButtonSize.sm,
      loading: loading,
      onPressed: disabled ? null : onPressed,
      child: Text(context.l10n.meetingCancelAction),
    );
  }
}

class _MeetingResponseButton extends StatelessWidget {
  const _MeetingResponseButton({
    required this.status,
    required this.loading,
    required this.disabled,
    required this.onPressed,
  });

  final CalendarParticipantStatus status;
  final bool loading;
  final bool disabled;
  final VoidCallback onPressed;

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
      onPressed: disabled ? null : onPressed,
      child: Text(label),
    );
  }
}

void _showMeetingActionSheet(
  BuildContext context, {
  required MeetingActionKind kind,
  required MeetingDetails details,
  required List<ComposerRecipient> initialRecipients,
  CalendarModel? requestModel,
  CalendarParticipantStatus? responseStatus,
}) {
  final locate = context.read;
  unawaited(
    showAdaptiveBottomSheet<void>(
      context: context,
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
  late final List<ComposerRecipient> _recipients;
  final TextEditingController _bodyController = TextEditingController();
  final Object _recipientTextInputTapRegionGroup = Object();
  bool _confirmationPending = false;

  @override
  void initState() {
    super.initState();
    _recipients = widget.initialRecipients;
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rosterItems =
        context.watch<RosterCubit>().state.items ??
        (context.watch<RosterCubit>()[RosterCubit.itemsCacheKey]
            as List<RosterItem>?) ??
        const <RosterItem>[];
    final String? selfJid =
        context.watch<ProfileCubit>().state.jid.trim().isEmpty
        ? null
        : context.watch<ProfileCubit>().state.jid.trim();
    final selfIdentity = SelfAvatar(
      jid: selfJid,
      avatar: Avatar.tryParseOrNull(
        path: context.watch<ProfileCubit>().state.avatarPath,
        hash: null,
      ),
      hydrating: context.watch<ProfileCubit>().state.avatarHydrating,
    );
    return BlocListener<MeetingBloc, MeetingState>(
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
            ({MeetingActionState? action, bool schedulingEnabled})
          >(
            selector: (state) => (
              action: _matchingAction(state),
              schedulingEnabled: state.schedulingEnabled,
            ),
            builder: (context, presentation) {
              final action = presentation.action;
              final bool sending = action?.status.isSending == true;
              final bool interactionDisabled = sending || _confirmationPending;
              return PopScope(
                canPop: !interactionDisabled,
                child: AxiSheetScaffold.sections(
                  header: AxiSheetHeader(
                    title: Text(_meetingActionLabel(context, widget.kind)),
                    subtitle: Text(context.l10n.meetingRequestComposerSubtitle),
                    onClose: () => Navigator.of(context).maybePop(),
                    showCloseButton: !interactionDisabled,
                  ),
                  footer: AxiSheetActions(
                    children: [
                      AxiButton(
                        variant: AxiButtonVariant.primary,
                        loading: sending,
                        onPressed:
                            interactionDisabled ||
                                !presentation.schedulingEnabled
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
                    AxiSheetSection.edge(
                      child: RecipientChipsBar(
                        recipients: _recipients,
                        availableChats: context
                            .watch<ChatsCubit>()
                            .state
                            .recipientChats,
                        rosterItems: rosterItems,
                        databaseSuggestionAddresses: context
                            .watch<ChatsCubit>()
                            .state
                            .recipientAddressSuggestions,
                        selfJid: selfJid,
                        selfIdentity: selfIdentity,
                        latestStatuses:
                            action?.recipientStates.map(
                              (key, value) =>
                                  MapEntry(ComposerRecipientKey(key), value),
                            ) ??
                            const {},
                        collapsedByDefault: false,
                        allowAddressTargets: false,
                        showSuggestionsWhenEmpty: false,
                        readOnly: true,
                        tapRegionGroup: _recipientTextInputTapRegionGroup,
                        onRecipientAdded: (_) => false,
                        onRecipientRemoved: (_) {},
                      ),
                    ),
                    AxiSheetSection(
                      child: TaskDescriptionField(
                        controller: _bodyController,
                        hintText: _defaultBody(context),
                        minLines: 2,
                        maxLines: 4,
                        enabled: !interactionDisabled,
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
            },
          ),
    );
  }

  Future<void> _send() async {
    if (_confirmationPending) {
      return;
    }
    final visibleRecipients = _visibleEmailRecipients(context, _recipients);
    if (visibleRecipients == null || visibleRecipients.isEmpty) {
      FeedbackSystem.showInfo(
        context,
        context.l10n.calendarTaskShareMissingRecipient,
      );
      return;
    }
    final title = _meetingTitle(widget.details, widget.requestModel);
    final enteredBody = _bodyController.text.trim();
    final body = enteredBody.isEmpty ? _defaultBody(context) : enteredBody;
    setState(() => _confirmationPending = true);
    late final bool confirmed;
    try {
      confirmed = await confirmMeetingEmailSend(
        context,
        recipients: visibleRecipients
            .map((recipient) => recipient.address)
            .toList(growable: false),
        body: body,
        attachmentName: title,
      );
    } finally {
      if (mounted) {
        setState(() => _confirmationPending = false);
      }
    }
    if (!mounted || !confirmed) {
      return;
    }
    final meeting = widget.details.record;
    switch (widget.kind) {
      case MeetingActionKind.invitation || MeetingActionKind.update:
        throw StateError('Meeting edits use the dedicated meeting editor');
      case MeetingActionKind.response:
        final status = widget.responseStatus;
        if (status == null) {
          return;
        }
        context.read<MeetingBloc>().add(
          MeetingResponseSendRequested(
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
            meetingKey: meeting.key.value,
            visibleRecipients: visibleRecipients,
            subject: context.l10n.meetingCancelSubject(title),
            body: body,
          ),
        );
      case MeetingActionKind.retry:
        context.read<MeetingBloc>().add(
          MeetingRetrySendRequested(
            meetingKey: meeting.key.value,
            visibleRecipients: visibleRecipients,
            subject: meeting.method.isCancel
                ? context.l10n.meetingCancelSubject(title)
                : meeting.method.isReply
                ? context.l10n.meetingResponseSubject(title)
                : context.l10n.meetingUpdateSubject(title),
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
      MeetingActionKind.retry =>
        widget.details.record.method.isCancel
            ? context.l10n.meetingCancelBody(title)
            : widget.details.record.method.isReply
            ? title
            : context.l10n.meetingUpdateBody(title),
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

  void _handleAction(BuildContext context, MeetingState state) {
    final action = _matchingAction(state);
    if (action != null) {
      context.read<MeetingBloc>().add(
        MeetingActionAcknowledged(action.operationKey),
      );
    }
    if (action?.status.isSuccess == true) {
      FeedbackSystem.showSuccess(context, context.l10n.meetingRequestSent);
      Navigator.of(context).pop();
      return;
    }
    FeedbackSystem.showError(
      context,
      _meetingFailureLabel(context, action?.failure),
    );
  }

  MeetingActionState? _matchingAction(MeetingState state) {
    final action = state.actionFor(widget.details.record.key.value);
    if (action?.matches(
          actionKind: widget.kind,
          meetingKey: widget.details.record.key.value,
          attendeeStatus: widget.responseStatus,
        ) ==
        true) {
      return action;
    }
    return null;
  }
}

Future<bool> confirmMeetingEmailSend(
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
    await context.read<SettingsCubit>().toggleEmailSendConfirmation(false);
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

String _meetingTitle(MeetingDetails details, CalendarModel? requestModel) {
  final task = requestModel?.tasks.values.firstOrNull;
  final event = requestModel?.dayEvents.values.firstOrNull;
  final title = task?.title ?? event?.title ?? details.title;
  return title?.trim().isNotEmpty == true
      ? title!.trim()
      : details.record.key.uid;
}

String _meetingActionLabel(BuildContext context, MeetingActionKind kind) {
  return switch (kind) {
    MeetingActionKind.invitation => context.l10n.meetingSendInvitationAction,
    MeetingActionKind.update => context.l10n.meetingSendUpdateAction,
    MeetingActionKind.response => context.l10n.meetingRespondAction,
    MeetingActionKind.cancellation => context.l10n.meetingCancelAction,
    MeetingActionKind.retry => context.l10n.commonRetry,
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
