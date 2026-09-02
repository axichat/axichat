// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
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
    this.account,
    this.componentId,
    this.collectionId,
    this.title = '',
    this.description,
    this.location,
    this.meetingUrl,
    this.start,
    this.end,
    this.allDay = false,
    this.reminders,
    this.recurrence,
    this.requestResponses = true,
    this.collection,
    this.initialGuests = const <CalendarAttendee>[],
    this.createdAt,
    this.icsMeta,
    this.occurrenceOverrides = const <String, TaskOccurrenceOverride>{},
    this.existingMeetingKey,
    this.showTypeChoice = false,
  });

  factory MeetingEditorSeed.fromTask({
    required CalendarTask task,
    required CalendarCollection? collection,
  }) {
    final String timeZone = _newMeetingTimeZone(collection);
    return MeetingEditorSeed(
      title: task.title,
      description: task.description,
      location: task.location,
      meetingUrl: task.icsMeta?.url,
      start: task.scheduledTime == null
          ? null
          : CalendarDateTime(value: task.scheduledTime!, tzid: timeZone),
      end: task.effectiveEndDate == null
          ? null
          : CalendarDateTime(value: task.effectiveEndDate!, tzid: timeZone),
      reminders: task.reminders,
      recurrence: task.recurrence,
      requestResponses:
          task.icsMeta?.attendees.any((attendee) => attendee.rsvp) ?? true,
      collection: collection,
      createdAt: task.createdAt,
      icsMeta: task.icsMeta,
      occurrenceOverrides: task.occurrenceOverrides,
      showTypeChoice: true,
      initialGuests: task.icsMeta?.attendees ?? const <CalendarAttendee>[],
    );
  }

  factory MeetingEditorSeed.fromTaskDraft({
    required CalendarTask task,
    required CalendarCollection? collection,
  }) {
    final String timeZone = _newMeetingTimeZone(collection);
    return MeetingEditorSeed(
      title: task.title,
      description: task.description,
      location: task.location,
      meetingUrl: task.icsMeta?.url,
      start: task.scheduledTime == null
          ? null
          : CalendarDateTime(value: task.scheduledTime!, tzid: timeZone),
      end: task.effectiveEndDate == null
          ? null
          : CalendarDateTime(value: task.effectiveEndDate!, tzid: timeZone),
      reminders: task.reminders,
      recurrence: task.recurrence,
      requestResponses:
          task.icsMeta?.attendees.any((attendee) => attendee.rsvp) ?? true,
      collection: collection,
      createdAt: task.createdAt,
      icsMeta: task.icsMeta,
      occurrenceOverrides: task.occurrenceOverrides,
      initialGuests: task.icsMeta?.attendees ?? const <CalendarAttendee>[],
      showTypeChoice: true,
    );
  }

  factory MeetingEditorSeed.fromDayEvent({
    required DayEvent event,
    required CalendarCollection? collection,
  }) {
    final String timeZone = _newMeetingTimeZone(collection);
    return MeetingEditorSeed(
      title: event.title,
      description: event.description,
      location: event.location,
      meetingUrl: event.icsMeta?.url,
      start: CalendarDateTime(
        value: event.normalizedStart,
        tzid: timeZone,
        isAllDay: true,
      ),
      end: CalendarDateTime(
        value: event.normalizedEnd,
        tzid: timeZone,
        isAllDay: true,
      ),
      allDay: true,
      reminders: event.reminders,
      recurrence: event.recurrence,
      requestResponses:
          event.icsMeta?.attendees.any((attendee) => attendee.rsvp) ?? true,
      collection: collection,
      createdAt: event.createdAt,
      icsMeta: event.icsMeta,
      showTypeChoice: true,
      initialGuests: event.icsMeta?.attendees ?? const <CalendarAttendee>[],
    );
  }

  factory MeetingEditorSeed.fromMeeting({required MeetingDetails details}) {
    final model = details.scheduling?.model;
    final task = model?.tasks.values.firstOrNull;
    final dayEvent = model?.dayEvents.values.firstOrNull;
    final String? componentId = switch ((task, dayEvent)) {
      (final CalendarTask task, null) => task.id,
      (null, final DayEvent dayEvent) => dayEvent.id,
      (null, null) => null,
      _ => throw StateError('Meeting contains multiple calendar items'),
    };
    final attendees =
        details.scheduling?.attendees ?? const <CalendarAttendee>[];
    final String timeZone = _existingMeetingTimeZone(model: model, task: task);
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
      recurrence: task?.recurrence ?? dayEvent?.recurrence,
      requestResponses: attendees.any((attendee) => attendee.rsvp),
      collection: model?.collection,
      createdAt: task?.createdAt ?? dayEvent?.createdAt,
      icsMeta: task?.icsMeta ?? dayEvent?.icsMeta,
      occurrenceOverrides:
          task?.occurrenceOverrides ?? const <String, TaskOccurrenceOverride>{},
      initialGuests: attendees,
      existingMeetingKey: details.key.value,
      account: MeetingAccount(
        deltaAccountId: details.key.deltaAccountId,
        address: details.localAccountAddress,
      ),
      componentId: componentId,
      collectionId: model?.collection?.id,
    );
  }

  static String _newMeetingTimeZone(CalendarCollection? collection) {
    if (collection == null) {
      return tz.local.name;
    }
    final String? sourceTimeZone = collection.timeZone;
    if (sourceTimeZone == null) {
      throw StateError('Calendar collection time zone is missing');
    }
    final String timeZone = sourceTimeZone.trim();
    if (timeZone.isEmpty) {
      throw StateError('Calendar collection time zone is empty');
    }
    return timeZone;
  }

  static String _existingMeetingTimeZone({
    required CalendarModel? model,
    required CalendarTask? task,
  }) {
    final CalendarCollection? collection = model?.collection;
    if (collection != null) {
      final String? sourceTimeZone = collection.timeZone;
      if (sourceTimeZone == null) {
        throw StateError('Meeting time zone is missing');
      }
      final String timeZone = sourceTimeZone.trim();
      if (timeZone.isEmpty) {
        throw StateError('Meeting time zone is empty');
      }
      return timeZone;
    }
    if (task?.scheduledTime?.isUtc == true) {
      return tz.UTC.name;
    }
    return tz.local.name;
  }

  final MeetingAccount? account;
  final String? componentId;
  final String? collectionId;
  final String title;
  final String? description;
  final String? location;
  final String? meetingUrl;
  final CalendarDateTime? start;
  final CalendarDateTime? end;
  final bool allDay;
  final ReminderPreferences? reminders;
  final RecurrenceRule? recurrence;
  final bool requestResponses;
  final CalendarCollection? collection;
  final List<CalendarAttendee> initialGuests;
  final DateTime? createdAt;
  final CalendarIcsMeta? icsMeta;
  final Map<String, TaskOccurrenceOverride> occurrenceOverrides;
  final String? existingMeetingKey;
  final bool showTypeChoice;

  MeetingEditorSeed withAccount(MeetingAccount account) => MeetingEditorSeed(
    account: account,
    componentId: componentId,
    collectionId: collectionId,
    title: title,
    description: description,
    location: location,
    meetingUrl: meetingUrl,
    start: start,
    end: end,
    allDay: allDay,
    reminders: reminders,
    recurrence: recurrence,
    requestResponses: requestResponses,
    collection: collection,
    initialGuests: initialGuests,
    createdAt: createdAt,
    icsMeta: icsMeta,
    occurrenceOverrides: occurrenceOverrides,
    existingMeetingKey: existingMeetingKey,
    showTypeChoice: showTypeChoice,
  );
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

class MeetingEditorPage extends StatelessWidget {
  const MeetingEditorPage({super.key, required this.seed, this.onSent});

  final MeetingEditorSeed seed;
  final VoidCallback? onSent;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      MeetingBloc,
      MeetingState,
      ({int deltaAccountId, String address})?
    >(
      selector: (state) {
        final MeetingAccount? account;
        if (seed.account != null) {
          account = seed.account;
        } else {
          account = state.accounts.firstOrNull;
        }
        return account == null
            ? null
            : (
                deltaAccountId: account.deltaAccountId,
                address: account.address,
              );
      },
      builder: (context, account) {
        final MeetingEditorSeed resolvedSeed =
            seed.account != null || account == null
            ? seed
            : seed.withAccount(
                MeetingAccount(
                  deltaAccountId: account.deltaAccountId,
                  address: account.address,
                ),
              );
        return _MeetingEditorForm(seed: resolvedSeed, onSent: onSent);
      },
    );
  }
}

class _MeetingEditorForm extends StatefulWidget {
  const _MeetingEditorForm({required this.seed, required this.onSent});

  final MeetingEditorSeed seed;
  final VoidCallback? onSent;

  @override
  State<_MeetingEditorForm> createState() => _MeetingEditorFormState();
}

class _MeetingEditorFormState extends State<_MeetingEditorForm> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _locationController;
  late final TextEditingController _meetingUrlController;
  late final TextEditingController _timeZoneController;
  late final String _collectionId;
  late final String _componentId;
  late List<ComposerRecipient> _guests;
  late List<ComposerRecipient> _removedGuests;
  late final Set<String> _originalGuestAddresses;
  late Map<String, CalendarParticipantRole> _guestRoles;
  late final String? _existingMeetingKey;
  late int? _deltaAccountId;
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late ReminderPreferences _reminders;
  late RecurrenceFormValue _recurrence;
  late bool _requestResponses;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ValueNotifier<bool> _confirmationPending = ValueNotifier<bool>(false);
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
    _timeZoneController = TextEditingController(text: _initialTimeZone());
    _collectionId = _initialCollectionId();
    _componentId = _initialComponentId();
    _existingMeetingKey = widget.seed.existingMeetingKey;
    _deltaAccountId = widget.seed.account?.deltaAccountId;
    _guests = widget.seed.initialGuests
        .map(_recipientFromAttendee)
        .toList(growable: false);
    _removedGuests = const <ComposerRecipient>[];
    _originalGuestAddresses = widget.seed.existingMeetingKey == null
        ? const <String>{}
        : widget.seed.initialGuests
              .map((attendee) => normalizedAddressKeyOrEmpty(attendee.address))
              .toSet();
    _guestRoles = <String, CalendarParticipantRole>{
      for (final attendee in widget.seed.initialGuests)
        normalizedAddressKeyOrEmpty(attendee.address):
            attendee.role ?? CalendarParticipantRole.requiredParticipant,
    };
    _start = widget.seed.start?.value ?? now;
    _end = widget.seed.end?.value ?? _start.add(const Duration(hours: 1));
    _allDay = widget.seed.allDay;
    _reminders = widget.seed.reminders ?? ReminderPreferences.defaults();
    _recurrence = RecurrenceFormValue.fromRule(widget.seed.recurrence);
    _requestResponses = widget.seed.requestResponses;
  }

  @override
  void didUpdateWidget(covariant _MeetingEditorForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_deltaAccountId == null && widget.seed.account != null) {
      _deltaAccountId = widget.seed.account!.deltaAccountId;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _meetingUrlController.dispose();
    _timeZoneController.dispose();
    _confirmationPending.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<MeetingBloc, MeetingState>(
      listenWhen: (previous, current) {
        final previousAction = _currentAction(previous);
        final currentAction = _currentAction(current);
        return previousAction != currentAction &&
            currentAction?.status.isTerminal == true;
      },
      listener: _handleAction,
      child: ValueListenableBuilder<bool>(
        valueListenable: _confirmationPending,
        builder: (context, confirmationPending, _) =>
            BlocSelector<
              MeetingBloc,
              MeetingState,
              ({
                MeetingActionState? action,
                bool canSend,
                String? effectiveMeetingKey,
                bool hasAccount,
                MeetingDetails? projectedMeeting,
              })
            >(
              selector: (state) {
                final String? effectiveMeetingKey = _effectiveMeetingKey(state);
                return (
                  action: _currentAction(state),
                  canSend: state.canCreateMeeting,
                  effectiveMeetingKey: effectiveMeetingKey,
                  hasAccount: _selectedAccount(state) != null,
                  projectedMeeting: effectiveMeetingKey == null
                      ? null
                      : state.meetingForKey(effectiveMeetingKey),
                );
              },
              builder: (context, presentation) {
                final bool interactionDisabled =
                    confirmationPending ||
                    presentation.action?.status.isSending == true;
                return PopScope(
                  canPop: !interactionDisabled,
                  onPopInvokedWithResult: (didPop, _) {
                    if (didPop &&
                        presentation.action?.status.isTerminal == true) {
                      context.read<MeetingBloc>().add(
                        MeetingActionAcknowledged(_actionKey()),
                      );
                    }
                  },
                  child: Scaffold(
                    backgroundColor: context.colorScheme.background,
                    body: SafeArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MeetingEditorHeader(
                            title: presentation.effectiveMeetingKey == null
                                ? context.l10n.meetingsNewAction
                                : context.l10n.meetingEditAction,
                            actionLabel:
                                presentation.effectiveMeetingKey == null
                                ? context.l10n.meetingSendInvitationAction
                                : context.l10n.meetingSendUpdateAction,
                            loading:
                                presentation.action?.status.isSending == true,
                            enabled:
                                presentation.canSend &&
                                presentation.hasAccount &&
                                !interactionDisabled,
                            onSend: _send,
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: context.sizing.dialogMaxWidth,
                                ),
                                child: Form(
                                  key: _formKey,
                                  child: ListView(
                                    padding: EdgeInsets.all(context.spacing.m),
                                    children: [
                                      _MeetingBasicsSection(
                                        titleController: _titleController,
                                        selectedDeltaAccountId: _deltaAccountId,
                                        retainedAccountAddress:
                                            widget.seed.account?.address,
                                        accountLocked:
                                            presentation.effectiveMeetingKey !=
                                            null,
                                        showTypeChoice:
                                            presentation.effectiveMeetingKey ==
                                                null &&
                                            widget.seed.showTypeChoice,
                                        autofocus: widget.seed.title.isEmpty,
                                        enabled: !interactionDisabled,
                                        onAccountChanged: (deltaAccountId) {
                                          _deltaAccountId = deltaAccountId;
                                        },
                                      ),
                                      SizedBox(height: context.spacing.l),
                                      _MeetingScheduleSection(
                                        initialStart: _start,
                                        initialEnd: _end,
                                        initialAllDay: _allDay,
                                        initialRecurrence: _recurrence,
                                        initialReminders: _reminders,
                                        timeZoneController: _timeZoneController,
                                        enabled: !interactionDisabled,
                                        onChanged:
                                            (
                                              start,
                                              end,
                                              allDay,
                                              recurrence,
                                              reminders,
                                            ) {
                                              _start = start;
                                              _end = end;
                                              _allDay = allDay;
                                              _recurrence = recurrence;
                                              _reminders = reminders;
                                            },
                                      ),
                                      SizedBox(height: context.spacing.l),
                                      _MeetingPeopleSection(
                                        initialGuests: _guests,
                                        initialRemovedGuests: _removedGuests,
                                        originalGuestAddresses:
                                            _participantBaseline(
                                              presentation.projectedMeeting,
                                            ),
                                        initialRoles: _guestRoles,
                                        requestResponses: _requestResponses,
                                        enabled: !interactionDisabled,
                                        tapRegionGroup: _guestInputGroup,
                                        onChanged:
                                            (
                                              guests,
                                              removedGuests,
                                              roles,
                                              requestResponses,
                                            ) {
                                              _guests = guests;
                                              _removedGuests = removedGuests;
                                              _guestRoles = roles;
                                              _requestResponses =
                                                  requestResponses;
                                            },
                                      ),
                                      SizedBox(height: context.spacing.l),
                                      _MeetingDetailsSection(
                                        locationController: _locationController,
                                        meetingUrlController:
                                            _meetingUrlController,
                                        descriptionController:
                                            _descriptionController,
                                        enabled: !interactionDisabled,
                                        groupId: _guestInputGroup,
                                      ),
                                      if (presentation
                                              .action
                                              ?.status
                                              .isFailure ==
                                          true) ...[
                                        SizedBox(height: context.spacing.m),
                                        MeetingActionFailure(
                                          action: presentation.action!,
                                          recipientLabels:
                                              meetingComposerRecipientLabels(
                                                <ComposerRecipient>[
                                                  ..._guests,
                                                  ..._removedGuests,
                                                ],
                                              ),
                                          message:
                                              presentation.action?.failure ==
                                                  MeetingFailure.invalidMeeting
                                              ? context
                                                    .l10n
                                                    .meetingScheduleRequired
                                              : null,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      ),
    );
  }

  List<MeetingGuestIntent>? _visibleGuests() {
    final emailDomain = context
        .read<SettingsCubit>()
        .state
        .endpointConfig
        .domain;
    final visible = <MeetingGuestIntent>[];
    for (final recipient in <ComposerRecipient>[
      ..._guests,
      ..._removedGuests,
    ]) {
      final intent = recipient.forcedEmailIntent(emailDomain: emailDomain);
      if (intent == null) {
        return null;
      }
      final String address = normalizedAddressKeyOrEmpty(intent.address);
      visible.add(
        MeetingGuestIntent(
          recipient: intent,
          role:
              _guestRoles[address] ??
              CalendarParticipantRole.requiredParticipant,
          included: recipient.included,
        ),
      );
    }
    return visible;
  }

  MeetingDraft _meetingDraft(int deltaAccountId) {
    return MeetingDraft(
      deltaAccountId: deltaAccountId,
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
      recurrence: _recurrence.toRule(start: _start),
      requestResponses: _requestResponses,
      collection: widget.seed.collection,
      createdAt: widget.seed.createdAt,
      icsMeta: widget.seed.icsMeta,
      occurrenceOverrides: widget.seed.occurrenceOverrides,
    );
  }

  Future<void> _send() async {
    if (_confirmationPending.value) {
      return;
    }
    final bool formIsValid = _formKey.currentState?.validate() ?? false;
    final title = _titleController.text.trim();
    final visibleGuests = _visibleGuests();
    final MeetingState meetingState = context.read<MeetingBloc>().state;
    final int? deltaAccountId = _selectedAccount(meetingState)?.deltaAccountId;
    final MeetingActionState? currentAction = _currentAction(meetingState);
    if (!formIsValid ||
        title.isEmpty ||
        deltaAccountId == null ||
        visibleGuests == null ||
        !visibleGuests.any((guest) => guest.included) ||
        !_timeZoneIsValid() ||
        (_allDay ? _end.isBefore(_start) : !_end.isAfter(_start))) {
      return;
    }
    final String? meetingKey = _effectiveMeetingKey(meetingState);
    final List<EmailRecipientIntent> requestRecipients = visibleGuests
        .where((guest) => guest.included)
        .map((guest) => guest.recipient)
        .toList(growable: false);
    final List<EmailRecipientIntent> cancellationRecipients = visibleGuests
        .where((guest) => !guest.included)
        .map((guest) => guest.recipient)
        .toList(growable: false);
    final body = _descriptionController.text.trim().isEmpty
        ? title
        : _descriptionController.text.trim();
    final String requestSubject = meetingKey == null
        ? context.l10n.meetingRequestSubject(title)
        : context.l10n.meetingUpdateSubject(title);
    final String cancellationSubject = context.l10n.meetingCancelSubject(title);
    final String cancellationBody = context.l10n.meetingCancelBody(title);
    final Set<ComposerRecipientKey>? initiallySelectedRecipientKeys;
    if (currentAction?.status.isFailure == true) {
      initiallySelectedRecipientKeys =
          <ComposerRecipientKey>{
                ...requestRecipients.map((recipient) => recipient.recipientKey),
                ...cancellationRecipients.map(
                  (recipient) => recipient.recipientKey,
                ),
              }
              .where(
                (recipientKey) =>
                    currentAction!.recipientOutcomes[recipientKey] !=
                    SendRecipientOutcome.completed,
              )
              .toSet();
    } else {
      initiallySelectedRecipientKeys = null;
    }
    _confirmationPending.value = true;
    late final ({
      List<EmailRecipientIntent> requestRecipients,
      List<EmailRecipientIntent> cancellationRecipients,
    })?
    selection;
    try {
      selection = await confirmMeetingChangeEmailSend(
        context,
        requestRecipients: requestRecipients,
        cancellationRecipients: cancellationRecipients,
        initiallySelectedRecipientKeys: initiallySelectedRecipientKeys,
        recipientOutcomes:
            currentAction?.recipientOutcomes ??
            const <ComposerRecipientKey, SendRecipientOutcome>{},
        requestSubject: requestSubject,
        requestBody: body,
        requestAttachmentName: title,
        cancellationSubject: cancellationSubject,
        cancellationBody: cancellationBody,
        cancellationAttachmentName: title,
      );
    } finally {
      _confirmationPending.value = false;
    }
    if (!mounted || selection == null) {
      return;
    }
    final List<EmailRecipientIntent> sendRecipients = <EmailRecipientIntent>[
      ...selection.requestRecipients,
      ...selection.cancellationRecipients,
    ];
    if (sendRecipients.isEmpty) {
      return;
    }
    final String? seededMeetingKey = _existingMeetingKey;
    if (seededMeetingKey == null) {
      context.read<MeetingBloc>().add(
        MeetingInvitationSendRequested(
          draft: _meetingDraft(deltaAccountId),
          visibleGuests: visibleGuests,
          sendRecipients: sendRecipients,
          subject: requestSubject,
          body: body,
          existingMeetingKey: meetingKey,
        ),
      );
      return;
    }
    context.read<MeetingBloc>().add(
      MeetingUpdateSendRequested(
        meetingKey: seededMeetingKey,
        draft: _meetingDraft(deltaAccountId),
        visibleGuests: visibleGuests,
        sendRecipients: sendRecipients,
        subject: requestSubject,
        body: body,
        removedGuestSubject: cancellationSubject,
        removedGuestBody: cancellationBody,
      ),
    );
  }

  bool _timeZoneIsValid() {
    final String timeZone = _timeZoneController.text.trim();
    if (timeZone.isEmpty) {
      return false;
    }
    try {
      tz.getLocation(timeZone);
      return true;
    } on tz.LocationNotFoundException {
      return false;
    }
  }

  MeetingAccount? _selectedAccount(MeetingState state) {
    final int? selectedDeltaAccountId = _deltaAccountId;
    return selectedDeltaAccountId == null
        ? null
        : state.accountFor(selectedDeltaAccountId);
  }

  void _handleAction(BuildContext context, MeetingState state) {
    final action = _currentAction(state);
    if (action?.status.isSuccess == true) {
      context.read<MeetingBloc>().add(MeetingActionAcknowledged(_actionKey()));
      FeedbackSystem.showSuccess(context, context.l10n.meetingRequestSent);
      Navigator.of(context).pop();
      widget.onSent?.call();
    }
  }

  MeetingActionState? _currentAction(MeetingState state) {
    final String actionKey = _actionKey();
    final action = state.actionFor(actionKey);
    if (_existingMeetingKey == null) {
      return action?.kind == MeetingActionKind.invitation ? action : null;
    }
    return action?.matches(
              actionKind: MeetingActionKind.update,
              meetingKey: actionKey,
            ) ==
            true
        ? action
        : null;
  }

  String? _effectiveMeetingKey(MeetingState state) {
    final String? seededMeetingKey = _existingMeetingKey;
    if (seededMeetingKey != null) {
      return seededMeetingKey;
    }
    final MeetingActionState? action = state.actionFor(_actionKey());
    if (action?.kind != MeetingActionKind.invitation) {
      return null;
    }
    final String? attemptedMeetingKey = action?.meetingKey;
    if (attemptedMeetingKey == null || attemptedMeetingKey.trim().isEmpty) {
      return null;
    }
    return attemptedMeetingKey;
  }

  Set<String> _participantBaseline(MeetingDetails? projectedMeeting) {
    if (projectedMeeting == null) {
      return _originalGuestAddresses;
    }
    return projectedMeeting.participants
        .map((participant) => normalizedAddressKeyOrEmpty(participant.address))
        .toSet();
  }

  String _actionKey() {
    final String? existingMeetingKey = _existingMeetingKey;
    if (existingMeetingKey != null) {
      return existingMeetingKey;
    }
    return 'new:$_componentId';
  }

  String _initialTimeZone() {
    final String? startTimeZone = widget.seed.start?.tzid;
    if (startTimeZone != null && startTimeZone.trim().isNotEmpty) {
      return startTimeZone;
    }
    final String? collectionTimeZone = widget.seed.collection?.timeZone;
    if (collectionTimeZone != null && collectionTimeZone.trim().isNotEmpty) {
      return collectionTimeZone;
    }
    return tz.local.name;
  }

  String _initialCollectionId() {
    if (widget.seed.existingMeetingKey == null) {
      return const Uuid().v4();
    }
    final String? sourceCollectionId = widget.seed.collectionId;
    if (sourceCollectionId == null) {
      throw StateError('Meeting collection ID is missing');
    }
    final String collectionId = sourceCollectionId.trim();
    if (collectionId.isEmpty) {
      throw StateError('Meeting collection ID is missing');
    }
    return collectionId;
  }

  String _initialComponentId() {
    if (widget.seed.existingMeetingKey == null) {
      return const Uuid().v4();
    }
    final String? sourceComponentId = widget.seed.componentId;
    if (sourceComponentId == null) {
      throw StateError('Meeting component ID is missing');
    }
    final String componentId = sourceComponentId.trim();
    if (componentId.isEmpty) {
      throw StateError('Meeting component ID is missing');
    }
    return componentId;
  }
}

class _MeetingBasicsSection extends StatelessWidget {
  const _MeetingBasicsSection({
    required this.titleController,
    required this.selectedDeltaAccountId,
    required this.retainedAccountAddress,
    required this.accountLocked,
    required this.showTypeChoice,
    required this.autofocus,
    required this.enabled,
    required this.onAccountChanged,
  });

  final TextEditingController titleController;
  final int? selectedDeltaAccountId;
  final String? retainedAccountAddress;
  final bool accountLocked;
  final bool showTypeChoice;
  final bool autofocus;
  final bool enabled;
  final ValueChanged<int> onAccountChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TaskSectionHeader(
          title: context.l10n.meetingBasicsLabel,
          uppercase: false,
        ),
        SizedBox(height: context.spacing.m),
        if (showTypeChoice) ...[
          TaskMeetingTypeChoice(
            value: CalendarComposerItemType.meeting,
            enabled: enabled,
            onChanged: (value) {
              if (value == CalendarComposerItemType.task) {
                Navigator.of(context).maybePop();
              }
            },
          ),
          SizedBox(height: context.spacing.m),
        ],
        TaskTitleField(
          controller: titleController,
          autofocus: autofocus,
          labelText: context.l10n.commonTitle,
          hintText: context.l10n.meetingTitleHint,
          enabled: enabled,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) => value?.trim().isEmpty == false
              ? null
              : context.l10n.calendarErrorTitleEmpty,
        ),
        SizedBox(height: context.spacing.m),
        _MeetingAccountField(
          selectedDeltaAccountId: selectedDeltaAccountId,
          retainedAddress: retainedAccountAddress,
          locked: accountLocked,
          enabled: enabled,
          onChanged: onAccountChanged,
        ),
      ],
    );
  }
}

class _MeetingPeopleSection extends StatefulWidget {
  const _MeetingPeopleSection({
    required this.initialGuests,
    required this.initialRemovedGuests,
    required this.originalGuestAddresses,
    required this.initialRoles,
    required this.requestResponses,
    required this.enabled,
    required this.tapRegionGroup,
    required this.onChanged,
  });

  final List<ComposerRecipient> initialGuests;
  final List<ComposerRecipient> initialRemovedGuests;
  final Set<String> originalGuestAddresses;
  final Map<String, CalendarParticipantRole> initialRoles;
  final bool requestResponses;
  final bool enabled;
  final Object tapRegionGroup;
  final void Function(
    List<ComposerRecipient> guests,
    List<ComposerRecipient> removedGuests,
    Map<String, CalendarParticipantRole> roles,
    bool requestResponses,
  )
  onChanged;

  @override
  State<_MeetingPeopleSection> createState() => _MeetingPeopleSectionState();
}

class _MeetingPeopleSectionState extends State<_MeetingPeopleSection> {
  late List<ComposerRecipient> _guests;
  late List<ComposerRecipient> _removedGuests;
  late Map<String, CalendarParticipantRole> _roles;
  late bool _requestResponses;
  bool _rolesExpanded = false;

  @override
  void initState() {
    super.initState();
    _guests = List<ComposerRecipient>.from(widget.initialGuests);
    _removedGuests = List<ComposerRecipient>.from(widget.initialRemovedGuests);
    _roles = Map<String, CalendarParticipantRole>.from(widget.initialRoles);
    _requestResponses = widget.requestResponses;
  }

  @override
  Widget build(BuildContext context) {
    return FormField<void>(
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (_) => _guestValidationError(),
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TaskSectionHeader(
            title: context.l10n.meetingPeopleLabel,
            uppercase: false,
          ),
          SizedBox(height: context.spacing.m),
          Text(context.l10n.meetingGuestsLabel, style: context.textTheme.label),
          SizedBox(height: context.spacing.xs),
          _MeetingRecipientSources(
            guests: _guests,
            enabled: widget.enabled,
            tapRegionGroup: widget.tapRegionGroup,
            onRecipientAdded: (target) => _addGuest(target, field),
            onRecipientRemoved: (key) => _removeGuest(key, field),
          ),
          if (field.errorText != null)
            Padding(
              padding: inputSubtextInsets,
              child: AxiErrorText(field.errorText!),
            ),
          if (_guests.isNotEmpty) ...[
            SizedBox(height: context.spacing.m),
            TaskSectionExpander(
              title: context.l10n.meetingGuestRolesLabel,
              isExpanded: _rolesExpanded,
              onToggle: () => setState(() => _rolesExpanded = !_rolesExpanded),
              enabled: widget.enabled,
              uppercase: false,
              child: _MeetingGuestRoles(
                guests: _guests,
                roles: _roles,
                enabled: widget.enabled,
                onChanged: _setGuestRole,
              ),
            ),
          ],
          if (_removedGuests.isNotEmpty) ...[
            SizedBox(height: context.spacing.m),
            _RemovedMeetingGuests(
              guests: _removedGuests,
              enabled: widget.enabled,
              onRestore: (key) => _restoreGuest(key, field),
            ),
          ],
          SizedBox(height: context.spacing.m),
          AxiListButton(
            selected: _requestResponses,
            onPressed: widget.enabled
                ? () {
                    setState(() => _requestResponses = !_requestResponses);
                    _notifyChanged();
                  }
                : null,
            leading: Icon(
              Icons.mark_email_read_outlined,
              size: context.sizing.menuItemIconSize,
            ),
            trailing: Icon(
              _requestResponses
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              size: context.sizing.menuItemIconSize,
            ),
            child: Text(context.l10n.meetingRequestResponsesLabel),
          ),
        ],
      ),
    );
  }

  bool _addGuest(Contact target, FormFieldState<void> field) {
    final ComposerRecipient recipient = ComposerRecipient(target: target);
    final String? address = _recipientAddress(recipient);
    if (address == null) {
      return false;
    }
    if (_guests.any((guest) => _recipientAddress(guest) == address)) {
      return true;
    }
    setState(() {
      final int removedIndex = _removedGuests.indexWhere(
        (guest) => _recipientAddress(guest) == address,
      );
      if (removedIndex >= 0) {
        final ComposerRecipient restored = _removedGuests[removedIndex]
            .withTarget(target)
            .withIncluded(true);
        _removedGuests = List<ComposerRecipient>.from(_removedGuests)
          ..removeAt(removedIndex);
        _guests = List<ComposerRecipient>.from(_guests)..add(restored);
        return;
      }
      _guests = List<ComposerRecipient>.from(_guests)..add(recipient);
      _roles[address] = CalendarParticipantRole.requiredParticipant;
    });
    field.didChange(null);
    _notifyChanged();
    return true;
  }

  void _removeGuest(String key, FormFieldState<void> field) {
    setState(() {
      final int index = _guests.indexWhere((guest) => guest.key == key);
      if (index < 0) {
        return;
      }
      final ComposerRecipient guest = _guests[index];
      final String? address = _recipientAddress(guest);
      _guests = List<ComposerRecipient>.from(_guests)..removeAt(index);
      if (address != null && widget.originalGuestAddresses.contains(address)) {
        _removedGuests = List<ComposerRecipient>.from(_removedGuests)
          ..add(guest.withIncluded(false));
      } else if (address != null) {
        _roles.remove(address);
      }
    });
    field.didChange(null);
    _notifyChanged();
  }

  void _restoreGuest(String key, FormFieldState<void> field) {
    setState(() {
      final int index = _removedGuests.indexWhere((guest) => guest.key == key);
      if (index < 0) {
        return;
      }
      final ComposerRecipient guest = _removedGuests[index];
      _removedGuests = List<ComposerRecipient>.from(_removedGuests)
        ..removeAt(index);
      _guests = List<ComposerRecipient>.from(_guests)
        ..add(guest.withIncluded(true));
    });
    field.didChange(null);
    _notifyChanged();
  }

  void _setGuestRole(ComposerRecipient guest, CalendarParticipantRole role) {
    final String? address = _recipientAddress(guest);
    if (address == null) {
      return;
    }
    setState(() => _roles[address] = role);
    _notifyChanged();
  }

  String? _recipientAddress(ComposerRecipient recipient) {
    final String emailDomain = context
        .read<SettingsCubit>()
        .state
        .endpointConfig
        .domain;
    final EmailRecipientIntent? intent = recipient.forcedEmailIntent(
      emailDomain: emailDomain,
    );
    return intent == null ? null : normalizedAddressKey(intent.address);
  }

  String? _guestValidationError() {
    if (!_guests.any((ComposerRecipient guest) => guest.included)) {
      return context.l10n.meetingGuestsRequired;
    }
    if (<ComposerRecipient>[
      ..._guests,
      ..._removedGuests,
    ].any((ComposerRecipient guest) => _recipientAddress(guest) == null)) {
      return context.l10n.calendarErrorInputInvalid;
    }
    return null;
  }

  void _notifyChanged() {
    widget.onChanged(
      List<ComposerRecipient>.unmodifiable(_guests),
      List<ComposerRecipient>.unmodifiable(_removedGuests),
      Map<String, CalendarParticipantRole>.unmodifiable(_roles),
      _requestResponses,
    );
  }
}

class _MeetingRecipientSources extends StatelessWidget {
  const _MeetingRecipientSources({
    required this.guests,
    required this.enabled,
    required this.tapRegionGroup,
    required this.onRecipientAdded,
    required this.onRecipientRemoved,
  });

  final List<ComposerRecipient> guests;
  final bool enabled;
  final Object tapRegionGroup;
  final bool Function(Contact target) onRecipientAdded;
  final ValueChanged<String> onRecipientRemoved;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      ChatsCubit,
      ChatsState,
      ({List<Chat> chats, List<String> suggestions})
    >(
      selector: (state) => (
        chats: state.recipientChats,
        suggestions: state.recipientAddressSuggestions,
      ),
      builder: (context, chatSources) =>
          BlocSelector<RosterCubit, RosterState, List<RosterItem>>(
            selector: (state) => state.items ?? const <RosterItem>[],
            builder: (context, rosterItems) =>
                BlocSelector<
                  ProfileCubit,
                  ProfileState,
                  ({String jid, String? avatarPath, bool avatarHydrating})
                >(
                  selector: (state) => (
                    jid: state.jid,
                    avatarPath: state.avatarPath,
                    avatarHydrating: state.avatarHydrating,
                  ),
                  builder: (context, profile) {
                    final String? selfJid = profile.jid.trim().isEmpty
                        ? null
                        : profile.jid.trim();
                    return RecipientChipsBar(
                      recipients: guests,
                      availableChats: chatSources.chats,
                      rosterItems: rosterItems,
                      databaseSuggestionAddresses: chatSources.suggestions,
                      selfJid: selfJid,
                      selfIdentity: SelfAvatar(
                        jid: selfJid,
                        avatar: Avatar.tryParse(
                          path: profile.avatarPath,
                          hash: null,
                        ),
                        hydrating: profile.avatarHydrating,
                      ),
                      latestStatuses: const {},
                      visibilityLabel: context.l10n.meetingGuestAddressHint,
                      collapsedByDefault: false,
                      allowAddressTargets: true,
                      showSuggestionsWhenEmpty: true,
                      readOnly: !enabled,
                      tapRegionGroup: tapRegionGroup,
                      onRecipientAdded: onRecipientAdded,
                      onRecipientRemoved: onRecipientRemoved,
                    );
                  },
                ),
          ),
    );
  }
}

class _MeetingScheduleSection extends StatefulWidget {
  const _MeetingScheduleSection({
    required this.initialStart,
    required this.initialEnd,
    required this.initialAllDay,
    required this.initialRecurrence,
    required this.initialReminders,
    required this.timeZoneController,
    required this.enabled,
    required this.onChanged,
  });

  final DateTime initialStart;
  final DateTime initialEnd;
  final bool initialAllDay;
  final RecurrenceFormValue initialRecurrence;
  final ReminderPreferences initialReminders;
  final TextEditingController timeZoneController;
  final bool enabled;
  final void Function(
    DateTime start,
    DateTime end,
    bool allDay,
    RecurrenceFormValue recurrence,
    ReminderPreferences reminders,
  )
  onChanged;

  @override
  State<_MeetingScheduleSection> createState() =>
      _MeetingScheduleSectionState();
}

class _MeetingScheduleSectionState extends State<_MeetingScheduleSection> {
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late RecurrenceFormValue _recurrence;
  late ReminderPreferences _reminders;

  @override
  void initState() {
    super.initState();
    _start = widget.initialStart;
    _end = widget.initialEnd;
    _allDay = widget.initialAllDay;
    _recurrence = widget.initialRecurrence;
    _reminders = widget.initialReminders;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TaskSectionHeader(
          title: context.l10n.calendarScheduleLabel,
          uppercase: false,
        ),
        SizedBox(height: context.spacing.m),
        AxiListButton(
          selected: _allDay,
          onPressed: widget.enabled ? _toggleAllDay : null,
          leading: Icon(
            Icons.today_outlined,
            size: context.sizing.menuItemIconSize,
          ),
          trailing: Icon(
            _allDay ? Icons.check_circle : Icons.radio_button_unchecked,
            size: context.sizing.menuItemIconSize,
          ),
          child: Text(context.l10n.meetingAllDayLabel),
        ),
        SizedBox(height: context.spacing.m),
        FormField<void>(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (_) =>
              _dateRangeIsValid ? null : context.l10n.meetingDateRangeInvalid,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScheduleRangeFields(
                start: _start,
                end: _end,
                showTimeSelectors: !_allDay,
                enabled: widget.enabled,
                onStartChanged: (value) => _setStart(value, field),
                onEndChanged: (value) => _setEnd(value, field),
              ),
              if (field.errorText != null)
                Padding(
                  padding: inputSubtextInsets,
                  child: AxiErrorText(field.errorText!),
                ),
            ],
          ),
        ),
        SizedBox(height: context.spacing.l),
        TaskRecurrenceSection(
          value: _recurrence,
          onChanged: (value) {
            setState(() => _recurrence = value);
            _notifyChanged();
          },
          title: context.l10n.calendarRepeatLabel,
          referenceStart: _start,
          fallbackWeekday: _start.weekday,
          enabled: widget.enabled,
        ),
        SizedBox(height: context.spacing.m),
        TaskTextFormField(
          controller: widget.timeZoneController,
          labelText: context.l10n.meetingTimeZoneLabel,
          enabled: widget.enabled,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: _timeZoneError,
        ),
        SizedBox(height: context.spacing.l),
        ReminderPreferencesField(
          value: _reminders,
          onChanged: (value) {
            setState(() => _reminders = value);
            _notifyChanged();
          },
          title: context.l10n.calendarRemindersSection,
          referenceStart: _start,
          enabled: widget.enabled,
        ),
      ],
    );
  }

  bool get _dateRangeIsValid =>
      _allDay ? !_end.isBefore(_start) : _end.isAfter(_start);

  void _setStart(DateTime? value, FormFieldState<void> field) {
    if (value == null) {
      return;
    }
    setState(() {
      final Duration duration = _end.difference(_start);
      _start = value;
      _end = value.add(duration);
    });
    field.didChange(null);
    _notifyChanged();
  }

  void _setEnd(DateTime? value, FormFieldState<void> field) {
    if (value == null) {
      return;
    }
    setState(() => _end = value);
    field.didChange(null);
    _notifyChanged();
  }

  void _toggleAllDay() {
    setState(() {
      _allDay = !_allDay;
      if (!_allDay && !_end.isAfter(_start)) {
        _end = _start.add(const Duration(hours: 1));
      }
    });
    _notifyChanged();
  }

  String? _timeZoneError(String? value) {
    final String timeZone = value?.trim() ?? '';
    if (timeZone.isEmpty) {
      return context.l10n.meetingTimeZoneInvalid;
    }
    try {
      tz.getLocation(timeZone);
      return null;
    } on tz.LocationNotFoundException {
      return context.l10n.meetingTimeZoneInvalid;
    }
  }

  void _notifyChanged() {
    widget.onChanged(_start, _end, _allDay, _recurrence, _reminders);
  }
}

class _MeetingDetailsSection extends StatelessWidget {
  const _MeetingDetailsSection({
    required this.locationController,
    required this.meetingUrlController,
    required this.descriptionController,
    required this.enabled,
    required this.groupId,
  });

  final TextEditingController locationController;
  final TextEditingController meetingUrlController;
  final TextEditingController descriptionController;
  final bool enabled;
  final Object groupId;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TaskSectionHeader(
          title: context.l10n.calendarTaskDetailsSection,
          uppercase: false,
        ),
        SizedBox(height: context.spacing.m),
        TaskTextField(
          controller: locationController,
          labelText: context.l10n.meetingLocationFieldLabel,
          hintText: context.l10n.calendarLocationHint,
          enabled: enabled,
          groupId: groupId,
        ),
        SizedBox(height: context.spacing.m),
        TaskTextField(
          controller: meetingUrlController,
          labelText: context.l10n.meetingUrlFieldLabel,
          hintText: context.l10n.calendarLinkHint,
          keyboardType: TextInputType.url,
          textCapitalization: TextCapitalization.none,
          enabled: enabled,
          groupId: groupId,
        ),
        SizedBox(height: context.spacing.m),
        TaskDescriptionField(
          controller: descriptionController,
          labelText: context.l10n.meetingDescriptionFieldLabel,
          enabled: enabled,
          groupId: groupId,
        ),
      ],
    );
  }
}

class _MeetingAccountField extends StatefulWidget {
  const _MeetingAccountField({
    required this.selectedDeltaAccountId,
    required this.retainedAddress,
    required this.locked,
    required this.enabled,
    required this.onChanged,
  });

  final int? selectedDeltaAccountId;
  final String? retainedAddress;
  final bool locked;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  State<_MeetingAccountField> createState() => _MeetingAccountFieldState();
}

class _MeetingAccountFieldState extends State<_MeetingAccountField> {
  late int? _selectedDeltaAccountId = widget.selectedDeltaAccountId;
  late String? _retainedAddress = widget.retainedAddress;

  @override
  void didUpdateWidget(covariant _MeetingAccountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedDeltaAccountId == null &&
        widget.selectedDeltaAccountId != null) {
      _selectedDeltaAccountId = widget.selectedDeltaAccountId;
      _retainedAddress = widget.retainedAddress;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MeetingBloc, MeetingState, List<MeetingAccount>>(
      selector: (state) => state.accounts,
      builder: (context, accounts) {
        final MeetingAccount? effectiveAccount = _effectiveAccount(accounts);
        final String? selectedAddress;
        if (effectiveAccount != null) {
          selectedAddress = effectiveAccount.address;
        } else {
          selectedAddress = _retainedAddress;
        }
        return FormField<int>(
          initialValue: effectiveAccount?.deltaAccountId,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (_) => effectiveAccount == null
              ? context.l10n.meetingAccountRequired
              : null,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.chatMessageDetailsSendingFromLabel,
                style: context.textTheme.label,
              ),
              SizedBox(height: context.spacing.xs),
              if (effectiveAccount == null && selectedAddress != null) ...[
                Row(
                  children: [
                    Icon(
                      Icons.alternate_email,
                      size: context.sizing.menuItemIconSize,
                      color: context.colorScheme.mutedForeground,
                    ),
                    SizedBox(width: context.spacing.s),
                    Expanded(
                      child: Text(
                        selectedAddress,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.small,
                      ),
                    ),
                  ],
                ),
              ] else if (effectiveAccount == null)
                Text(
                  context.l10n.meetingInvitationUnsupported,
                  style: context.textTheme.small.copyWith(
                    color: context.colorScheme.warning,
                  ),
                )
              else
                AxiDropdown<int>(
                  value: effectiveAccount.deltaAccountId,
                  enabled: widget.enabled && !widget.locked,
                  onChanged: (deltaAccountId) {
                    final MeetingAccount selectedAccount = accounts.singleWhere(
                      (account) => account.deltaAccountId == deltaAccountId,
                    );
                    setState(() {
                      _selectedDeltaAccountId = deltaAccountId;
                      _retainedAddress = selectedAccount.address;
                    });
                    field.didChange(deltaAccountId);
                    widget.onChanged(deltaAccountId);
                  },
                  widthBehavior: AxiButtonWidth.expand,
                  options: accounts
                      .map(
                        (account) => AxiDropdownOption<int>(
                          value: account.deltaAccountId,
                          label: account.address,
                          leading: Icon(
                            Icons.alternate_email,
                            size: context.sizing.menuItemIconSize,
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              if (effectiveAccount == null &&
                  _selectedDeltaAccountId != null) ...[
                Padding(
                  padding: inputSubtextInsets,
                  child: AxiErrorText(context.l10n.meetingAccountUnavailable),
                ),
              ] else if (field.errorText != null) ...[
                Padding(
                  padding: inputSubtextInsets,
                  child: AxiErrorText(
                    widget.locked
                        ? context.l10n.meetingAccountUnavailable
                        : field.errorText!,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  MeetingAccount? _effectiveAccount(List<MeetingAccount> accounts) {
    final int? selectedDeltaAccountId = _selectedDeltaAccountId;
    if (selectedDeltaAccountId != null) {
      for (final MeetingAccount account in accounts) {
        if (account.deltaAccountId == selectedDeltaAccountId) {
          return account;
        }
      }
    }
    return null;
  }
}

class _MeetingGuestRoles extends StatelessWidget {
  const _MeetingGuestRoles({
    required this.guests,
    required this.roles,
    required this.enabled,
    required this.onChanged,
  });

  final List<ComposerRecipient> guests;
  final Map<String, CalendarParticipantRole> roles;
  final bool enabled;
  final void Function(ComposerRecipient guest, CalendarParticipantRole role)
  onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final ComposerRecipient guest in guests) ...[
          _MeetingGuestRoleRow(
            guest: guest,
            role: _meetingGuestRole(guest: guest, roles: roles),
            enabled: enabled,
            onChanged: (role) => onChanged(guest, role),
          ),
          if (guest != guests.last) SizedBox(height: context.spacing.xs),
        ],
      ],
    );
  }
}

CalendarParticipantRole _meetingGuestRole({
  required ComposerRecipient guest,
  required Map<String, CalendarParticipantRole> roles,
}) {
  final String? address = normalizedAddressKey(
    guest.target.preferredEmailAddress,
  );
  if (address == null) {
    throw StateError('Meeting guest address is unavailable');
  }
  return roles[address] ?? CalendarParticipantRole.requiredParticipant;
}

class _MeetingGuestRoleRow extends StatelessWidget {
  const _MeetingGuestRoleRow({
    required this.guest,
    required this.role,
    required this.enabled,
    required this.onChanged,
  });

  final ComposerRecipient guest;
  final CalendarParticipantRole role;
  final bool enabled;
  final ValueChanged<CalendarParticipantRole> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: Text(
            guest.target.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.small,
          ),
        ),
        SizedBox(width: context.spacing.s),
        AxiDropdown<CalendarParticipantRole>(
          value: role,
          enabled: enabled && (role.isRequired || role.isOptional),
          onChanged: onChanged,
          options: role.isRequired || role.isOptional
              ? <AxiDropdownOption<CalendarParticipantRole>>[
                  AxiDropdownOption<CalendarParticipantRole>(
                    value: CalendarParticipantRole.requiredParticipant,
                    label: l10n.calendarParticipantRoleRequired,
                  ),
                  AxiDropdownOption<CalendarParticipantRole>(
                    value: CalendarParticipantRole.optionalParticipant,
                    label: l10n.calendarParticipantRoleOptional,
                  ),
                ]
              : <AxiDropdownOption<CalendarParticipantRole>>[
                  AxiDropdownOption<CalendarParticipantRole>(
                    value: role,
                    label: switch (role) {
                      CalendarParticipantRole.chair =>
                        l10n.calendarParticipantRoleChair,
                      CalendarParticipantRole.requiredParticipant =>
                        l10n.calendarParticipantRoleRequired,
                      CalendarParticipantRole.optionalParticipant =>
                        l10n.calendarParticipantRoleOptional,
                      CalendarParticipantRole.nonParticipant =>
                        l10n.calendarParticipantRoleNonParticipant,
                    },
                  ),
                ],
        ),
      ],
    );
  }
}

class _RemovedMeetingGuests extends StatelessWidget {
  const _RemovedMeetingGuests({
    required this.guests,
    required this.enabled,
    required this.onRestore,
  });

  final List<ComposerRecipient> guests;
  final bool enabled;
  final ValueChanged<String> onRestore;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.meetingRemovedRecipientsLabel,
          style: context.textTheme.label,
        ),
        SizedBox(height: context.spacing.xs),
        Text(
          context.l10n.meetingRemovedRecipientsHelp,
          style: context.textTheme.small,
        ),
        SizedBox(height: context.spacing.s),
        for (final ComposerRecipient guest in guests) ...[
          AxiListButton(
            onPressed: enabled ? () => onRestore(guest.key) : null,
            leading: Icon(
              Icons.person_remove_outlined,
              size: context.sizing.menuItemIconSize,
            ),
            trailing: Text(context.l10n.commonUndo),
            child: Text(
              guest.target.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (guest != guests.last) SizedBox(height: context.spacing.xs),
        ],
      ],
    );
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
          if (ResponsiveHelper.isCompact(context))
            AxiIconButton(
              iconData: Icons.send,
              tooltip: actionLabel,
              loading: loading,
              onPressed: enabled ? onSend : null,
            )
          else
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
