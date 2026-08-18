// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

enum CalendarComposerItemType { task, meeting }

class TaskMeetingTypeChoice extends StatelessWidget {
  const TaskMeetingTypeChoice({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final CalendarComposerItemType value;
  final ValueChanged<CalendarComposerItemType> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AxiButton.outline(
            selected: value == CalendarComposerItemType.task,
            onPressed: enabled
                ? () => onChanged(CalendarComposerItemType.task)
                : null,
            leading: Icon(
              Icons.check_box_outlined,
              size: context.sizing.menuItemIconSize,
            ),
            widthBehavior: AxiButtonWidth.expand,
            child: Text(context.l10n.meetingTypeTask),
          ),
        ),
        SizedBox(width: context.spacing.s),
        Expanded(
          child: AxiButton.outline(
            selected: value == CalendarComposerItemType.meeting,
            onPressed: enabled
                ? () => onChanged(CalendarComposerItemType.meeting)
                : null,
            leading: Icon(
              Icons.groups_outlined,
              size: context.sizing.menuItemIconSize,
            ),
            widthBehavior: AxiButtonWidth.expand,
            child: Text(context.l10n.meetingTypeMeeting),
          ),
        ),
      ],
    );
  }
}

class MeetingEditorSeed {
  const MeetingEditorSeed({
    this.title = '',
    this.description,
    this.location,
    this.meetingUrl,
    this.start,
    this.end,
    this.allDay = false,
    this.reminders,
    this.collection,
    this.initialGuests = const <CalendarAttendee>[],
    this.sourceTask,
    this.sourceDayEvent,
    this.existingMeetingKey,
    this.showTypeChoice = false,
  });

  factory MeetingEditorSeed.fromTask({
    required CalendarTask task,
    required CalendarCollection? collection,
  }) {
    return MeetingEditorSeed(
      title: task.title,
      description: task.description,
      location: task.location,
      meetingUrl: task.icsMeta?.url,
      start: task.scheduledTime == null
          ? null
          : CalendarDateTime(
              value: task.scheduledTime!,
              tzid: collection?.timeZone ?? tz.local.name,
            ),
      end: task.effectiveEndDate == null
          ? null
          : CalendarDateTime(
              value: task.effectiveEndDate!,
              tzid: collection?.timeZone ?? tz.local.name,
            ),
      reminders: task.reminders,
      collection: collection,
      sourceTask: task,
      showTypeChoice: true,
      initialGuests: task.icsMeta?.attendees ?? const <CalendarAttendee>[],
    );
  }

  factory MeetingEditorSeed.fromTaskDraft({
    required CalendarTask task,
    required CalendarCollection? collection,
  }) {
    return MeetingEditorSeed(
      title: task.title,
      description: task.description,
      location: task.location,
      meetingUrl: task.icsMeta?.url,
      start: task.scheduledTime == null
          ? null
          : CalendarDateTime(
              value: task.scheduledTime!,
              tzid: collection?.timeZone ?? tz.local.name,
            ),
      end: task.effectiveEndDate == null
          ? null
          : CalendarDateTime(
              value: task.effectiveEndDate!,
              tzid: collection?.timeZone ?? tz.local.name,
            ),
      reminders: task.reminders,
      collection: collection,
      initialGuests: task.icsMeta?.attendees ?? const <CalendarAttendee>[],
      showTypeChoice: true,
    );
  }

  factory MeetingEditorSeed.fromDayEvent({
    required DayEvent event,
    required CalendarCollection? collection,
  }) {
    return MeetingEditorSeed(
      title: event.title,
      description: event.description,
      location: event.location,
      meetingUrl: event.icsMeta?.url,
      start: CalendarDateTime(
        value: event.normalizedStart,
        tzid: collection?.timeZone ?? tz.local.name,
        isAllDay: true,
      ),
      end: CalendarDateTime(
        value: event.normalizedEnd,
        tzid: collection?.timeZone ?? tz.local.name,
        isAllDay: true,
      ),
      allDay: true,
      reminders: event.reminders,
      collection: collection,
      sourceDayEvent: event,
      showTypeChoice: true,
      initialGuests: event.icsMeta?.attendees ?? const <CalendarAttendee>[],
    );
  }

  factory MeetingEditorSeed.fromMeeting({
    required MeetingDetails details,
    required CalendarCollection? collection,
  }) {
    final model = details.scheduling?.model;
    final task = model?.tasks.values.firstOrNull;
    final dayEvent = model?.dayEvents.values.firstOrNull;
    final attendees =
        details.scheduling?.attendees ?? const <CalendarAttendee>[];
    final String timeZone =
        model?.collection?.timeZone ??
        (task?.scheduledTime?.isUtc == true ? tz.UTC.name : tz.local.name);
    return MeetingEditorSeed(
      title: details.title ?? '',
      description: details.description,
      location: details.location,
      meetingUrl: task?.icsMeta?.url ?? dayEvent?.icsMeta?.url,
      start: task?.scheduledTime != null
          ? CalendarDateTime(value: task!.scheduledTime!, tzid: timeZone)
          : dayEvent == null
          ? null
          : CalendarDateTime(
              value: dayEvent.normalizedStart,
              tzid: timeZone,
              isAllDay: true,
            ),
      end: task?.effectiveEndDate != null
          ? CalendarDateTime(value: task!.effectiveEndDate!, tzid: timeZone)
          : dayEvent == null
          ? null
          : CalendarDateTime(
              value: dayEvent.normalizedEnd,
              tzid: timeZone,
              isAllDay: true,
            ),
      allDay: details.isAllDay,
      reminders: details.effectiveReminders,
      collection: model?.collection ?? collection,
      initialGuests: attendees,
      existingMeetingKey: details.record.key.value,
    );
  }

  final String title;
  final String? description;
  final String? location;
  final String? meetingUrl;
  final CalendarDateTime? start;
  final CalendarDateTime? end;
  final bool allDay;
  final ReminderPreferences? reminders;
  final CalendarCollection? collection;
  final List<CalendarAttendee> initialGuests;
  final CalendarTask? sourceTask;
  final DayEvent? sourceDayEvent;
  final String? existingMeetingKey;
  final bool showTypeChoice;
}

void showMeetingEditorPage(
  BuildContext context, {
  MeetingEditorSeed seed = const MeetingEditorSeed(),
  VoidCallback? onSent,
  required T Function<T>() locate,
}) {
  final route = axiHorizontalPageRoute<void>(
    platform: defaultTargetPlatform,
    duration: baseAnimationDuration,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
        BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
        BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
        BlocProvider<RosterCubit>.value(value: locate<RosterCubit>()),
        BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
      ],
      child: MeetingEditorPage(seed: seed, onSent: onSent),
    ),
  );
  Navigator.of(context).push<void>(route);
}

class MeetingEditorPage extends StatefulWidget {
  const MeetingEditorPage({super.key, required this.seed, this.onSent});

  final MeetingEditorSeed seed;
  final VoidCallback? onSent;

  @override
  State<MeetingEditorPage> createState() => _MeetingEditorPageState();
}

class _MeetingEditorPageState extends State<MeetingEditorPage> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _locationController;
  late final TextEditingController _meetingUrlController;
  late final TextEditingController _timeZoneController;
  late final String _collectionId;
  late final String _componentId;
  late List<ComposerRecipient> _guests;
  late String? _existingMeetingKey;
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late ReminderPreferences _reminders;
  bool _confirmationPending = false;
  final Object _guestInputGroup = Object();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _titleController = TextEditingController(text: widget.seed.title);
    _descriptionController = TextEditingController(
      text: widget.seed.description,
    );
    _locationController = TextEditingController(text: widget.seed.location);
    _meetingUrlController = TextEditingController(text: widget.seed.meetingUrl);
    _timeZoneController = TextEditingController(
      text:
          widget.seed.start?.tzid ??
          widget.seed.collection?.timeZone ??
          tz.local.name,
    );
    _collectionId = widget.seed.collection?.id ?? const Uuid().v4();
    _componentId =
        widget.seed.sourceTask?.id ??
        widget.seed.sourceDayEvent?.id ??
        const Uuid().v4();
    _existingMeetingKey = widget.seed.existingMeetingKey;
    _guests = widget.seed.initialGuests
        .map(_recipientFromAttendee)
        .toList(growable: false);
    _start = widget.seed.start?.value ?? now;
    _end = widget.seed.end?.value ?? _start.add(const Duration(hours: 1));
    _allDay = widget.seed.allDay;
    _reminders = widget.seed.reminders ?? ReminderPreferences.defaults();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _meetingUrlController.dispose();
    _timeZoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = _currentAction(context.watch<MeetingBloc>().state);
    final bool interactionDisabled =
        _confirmationPending || action?.status.isSending == true;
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
        final previousAction = _currentAction(previous);
        final currentAction = _currentAction(current);
        return previousAction != currentAction &&
            currentAction?.status.isTerminal == true;
      },
      listener: _handleAction,
      child: PopScope(
        canPop: !interactionDisabled,
        child: Scaffold(
          backgroundColor: context.colorScheme.background,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MeetingEditorHeader(
                  title: _existingMeetingKey == null
                      ? context.l10n.meetingsNewAction
                      : context.l10n.meetingEditAction,
                  actionLabel: _existingMeetingKey == null
                      ? context.l10n.meetingSendInvitationAction
                      : context.l10n.meetingSendUpdateAction,
                  loading: action?.status.isSending == true,
                  enabled:
                      context.watch<MeetingBloc>().state.schedulingEnabled &&
                      !interactionDisabled,
                  onSend: _send,
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.m,
                      vertical: context.spacing.m,
                    ),
                    children: [
                      if (_existingMeetingKey == null &&
                          widget.seed.showTypeChoice) ...[
                        TaskMeetingTypeChoice(
                          value: CalendarComposerItemType.meeting,
                          enabled: !interactionDisabled,
                          onChanged: (value) {
                            if (value == CalendarComposerItemType.task) {
                              Navigator.of(context).maybePop();
                            }
                          },
                        ),
                        SizedBox(height: context.spacing.m),
                      ],
                      TaskTitleField(
                        controller: _titleController,
                        autofocus: widget.seed.title.isEmpty,
                        labelText: context.l10n.commonTitle,
                        hintText: context.l10n.commonTitle,
                        enabled: !interactionDisabled,
                      ),
                      SizedBox(height: context.spacing.m),
                      Text(
                        context.l10n.meetingGuestsLabel,
                        style: context.textTheme.label,
                      ),
                      SizedBox(height: context.spacing.xs),
                      RecipientChipsBar(
                        recipients: _guests,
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
                            const <
                              ComposerRecipientKey,
                              FanOutRecipientState
                            >{},
                        visibilityLabel: context.l10n.meetingGuestAddressHint,
                        collapsedByDefault: false,
                        allowAddressTargets: true,
                        showSuggestionsWhenEmpty: true,
                        readOnly:
                            interactionDisabled || _existingMeetingKey != null,
                        tapRegionGroup: _guestInputGroup,
                        onRecipientAdded: _addGuest,
                        onRecipientRemoved: _removeGuest,
                      ),
                      SizedBox(height: context.spacing.l),
                      AxiListButton(
                        selected: _allDay,
                        onPressed: interactionDisabled ? null : _toggleAllDay,
                        leading: Icon(
                          Icons.today_outlined,
                          size: context.sizing.menuItemIconSize,
                        ),
                        trailing: Icon(
                          _allDay
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: context.sizing.menuItemIconSize,
                        ),
                        child: Text(context.l10n.meetingAllDayLabel),
                      ),
                      SizedBox(height: context.spacing.m),
                      ScheduleRangeFields(
                        start: _start,
                        end: _end,
                        showTimeSelectors: !_allDay,
                        enabled: !interactionDisabled,
                        onStartChanged: _setStart,
                        onEndChanged: _setEnd,
                      ),
                      SizedBox(height: context.spacing.m),
                      TaskTextField(
                        controller: _timeZoneController,
                        labelText: context.l10n.meetingTimeZoneLabel,
                        enabled: !interactionDisabled,
                        errorText: _timeZoneIsValid()
                            ? null
                            : context.l10n.calendarErrorInputInvalid,
                        onChanged: (_) => setState(() {}),
                        groupId: _guestInputGroup,
                      ),
                      SizedBox(height: context.spacing.l),
                      TaskTextField(
                        controller: _locationController,
                        labelText: context.l10n.meetingLocationFieldLabel,
                        hintText: context.l10n.calendarLocationHint,
                        enabled: !interactionDisabled,
                        groupId: _guestInputGroup,
                      ),
                      SizedBox(height: context.spacing.m),
                      TaskTextField(
                        controller: _meetingUrlController,
                        labelText: context.l10n.meetingUrlFieldLabel,
                        hintText: context.l10n.calendarLinkHint,
                        keyboardType: TextInputType.url,
                        textCapitalization: TextCapitalization.none,
                        enabled: !interactionDisabled,
                        groupId: _guestInputGroup,
                      ),
                      SizedBox(height: context.spacing.m),
                      TaskDescriptionField(
                        controller: _descriptionController,
                        labelText: context.l10n.meetingDescriptionFieldLabel,
                        hintText: context.l10n.meetingDescriptionFieldLabel,
                        enabled: !interactionDisabled,
                        groupId: _guestInputGroup,
                      ),
                      SizedBox(height: context.spacing.l),
                      ReminderPreferencesField(
                        value: _reminders,
                        onChanged: (value) =>
                            setState(() => _reminders = value),
                        title: context.l10n.calendarRemindersSection,
                        referenceStart: _start,
                        enabled: !interactionDisabled,
                      ),
                      if (action?.status.isFailure == true) ...[
                        SizedBox(height: context.spacing.m),
                        Text(
                          action?.failure == MeetingFailure.invalidMeeting
                              ? context.l10n.meetingScheduleRequired
                              : context.l10n.meetingSendFailed,
                          style: context.textTheme.small,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _addGuest(Contact target) {
    if (_guests.any((guest) => guest.key == target.key)) {
      return true;
    }
    setState(() {
      _guests = List<ComposerRecipient>.from(_guests)
        ..add(ComposerRecipient(target: target));
    });
    return true;
  }

  void _removeGuest(String key) {
    setState(() {
      _guests = _guests
          .where((guest) => guest.key != key)
          .toList(growable: false);
    });
  }

  void _setStart(DateTime? value) {
    if (value == null) {
      return;
    }
    setState(() {
      final duration = _end.difference(_start);
      _start = value;
      _end = value.add(duration);
    });
  }

  void _setEnd(DateTime? value) {
    if (value == null || value.isBefore(_start)) {
      return;
    }
    setState(() => _end = value);
  }

  void _toggleAllDay() {
    setState(() {
      _allDay = !_allDay;
      if (!_allDay && !_end.isAfter(_start)) {
        _end = _start.add(const Duration(hours: 1));
      }
    });
  }

  List<EmailRecipientIntent>? _visibleRecipients(
    List<ComposerRecipient> recipients,
  ) {
    final emailDomain = context
        .read<SettingsCubit>()
        .state
        .endpointConfig
        .domain;
    final visible = <EmailRecipientIntent>[];
    for (final recipient in recipients.where((guest) => guest.included)) {
      final intent = recipient.forcedEmailIntent(emailDomain: emailDomain);
      if (intent == null) {
        return null;
      }
      visible.add(intent);
    }
    return visible;
  }

  MeetingDraft _meetingDraft() {
    return MeetingDraft(
      componentId: _componentId,
      collectionId: _collectionId,
      title: _titleController.text,
      description: _descriptionController.text,
      location: _locationController.text,
      url: _meetingUrlController.text,
      start: CalendarDateTime(
        value: _start,
        tzid: _timeZoneController.text.trim(),
        isAllDay: _allDay,
      ),
      end: CalendarDateTime(
        value: _end,
        tzid: _timeZoneController.text.trim(),
        isAllDay: _allDay,
      ),
      reminders: _reminders,
      collection: widget.seed.collection,
    );
  }

  Future<void> _send() async {
    if (_confirmationPending) {
      return;
    }
    final title = _titleController.text.trim();
    final visibleRecipients = _visibleRecipients(_guests);
    if (title.isEmpty ||
        visibleRecipients == null ||
        visibleRecipients.isEmpty ||
        !_timeZoneIsValid() ||
        (_allDay ? _end.isBefore(_start) : !_end.isAfter(_start))) {
      FeedbackSystem.showError(context, context.l10n.meetingScheduleRequired);
      return;
    }
    final meetingKey = _existingMeetingKey;
    final confirmedRecipientAddresses = <String>[];
    final confirmedRecipientKeys = <String>{};
    for (final recipient in visibleRecipients) {
      final recipientKey = normalizedAddressKeyOrEmpty(recipient.address);
      if (confirmedRecipientKeys.add(recipientKey)) {
        confirmedRecipientAddresses.add(recipient.address);
      }
    }
    final body = _descriptionController.text.trim().isEmpty
        ? title
        : _descriptionController.text.trim();
    setState(() => _confirmationPending = true);
    late final bool confirmed;
    try {
      confirmed = await confirmMeetingEmailSend(
        context,
        recipients: confirmedRecipientAddresses,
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
    if (meetingKey == null) {
      context.read<MeetingBloc>().add(
        MeetingInvitationSendRequested(
          draft: _meetingDraft(),
          visibleRecipients: visibleRecipients,
          subject: context.l10n.meetingRequestSubject(title),
          body: body,
          sourceTask: widget.seed.sourceTask,
          sourceDayEvent: widget.seed.sourceDayEvent,
          existingMeetingKey: meetingKey,
        ),
      );
      return;
    }
    context.read<MeetingBloc>().add(
      MeetingUpdateSendRequested(
        meetingKey: meetingKey,
        draft: _meetingDraft(),
        visibleRecipients: visibleRecipients,
        subject: context.l10n.meetingUpdateSubject(title),
        body: body,
      ),
    );
  }

  bool _timeZoneIsValid() {
    return _timeZoneController.text.trim().isNotEmpty;
  }

  void _handleAction(BuildContext context, MeetingState state) {
    final action = _currentAction(state);
    if (action != null) {
      context.read<MeetingBloc>().add(
        MeetingActionAcknowledged(action.operationKey),
      );
    }
    if (action?.status.isSuccess == true) {
      FeedbackSystem.showSuccess(context, context.l10n.meetingRequestSent);
      Navigator.of(context).pop();
      widget.onSent?.call();
      return;
    }
    if (action?.meetingKey != null) {
      setState(() => _existingMeetingKey = action!.meetingKey);
    }
    FeedbackSystem.showError(
      context,
      action?.failure == MeetingFailure.invalidMeeting
          ? context.l10n.meetingScheduleRequired
          : context.l10n.meetingSendFailed,
    );
  }

  MeetingActionState? _currentAction(MeetingState state) {
    final String operationKey = _existingMeetingKey ?? 'new:$_componentId';
    final action = state.actionFor(operationKey);
    if (_existingMeetingKey == null) {
      return action?.kind == MeetingActionKind.invitation ? action : null;
    }
    return action?.matches(
              actionKind: MeetingActionKind.update,
              meetingKey: operationKey,
            ) ==
            true
        ? action
        : null;
  }
}

class _MeetingEditorHeader extends StatelessWidget {
  const _MeetingEditorHeader({
    required this.title,
    required this.actionLabel,
    required this.loading,
    required this.enabled,
    required this.onSend,
  });

  final String title;
  final String actionLabel;
  final bool loading;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.s,
      ),
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: Row(
        children: [
          AxiIconButton.ghost(
            iconData: Icons.arrow_back,
            tooltip: context.l10n.commonBack,
            onPressed: loading ? null : () => Navigator.of(context).maybePop(),
          ),
          SizedBox(width: context.spacing.s),
          Expanded(child: Text(title, style: context.textTheme.h3)),
          SizedBox(width: context.spacing.s),
          AxiButton.primary(
            loading: loading,
            onPressed: enabled ? onSend : null,
            leading: Icon(Icons.send, size: context.sizing.menuItemIconSize),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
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
