// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/avatar/avatar_presentation.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_participant.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_invitations.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_time_zone_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/chats/bloc/chats_cubit.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/bloc/notification_request_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

class MeetingEditorSeed {
  const MeetingEditorSeed({
    this.collection,
    MeetingAccount? account,
    this.prefilledStart,
    this.prefilledDate,
    this.prefilledTimeZone,
  }) : _account = account,
       task = null,
       dayEvent = null,
       meeting = null;

  const MeetingEditorSeed._({
    required this.task,
    required this.dayEvent,
    required this.collection,
    required this.meeting,
  }) : _account = null,
       prefilledStart = null,
       prefilledDate = null,
       prefilledTimeZone = null;

  factory MeetingEditorSeed.fromMeeting({required MeetingDetails details}) {
    final model = details.scheduling?.model;
    if (model == null || model.tasks.length + model.dayEvents.length != 1) {
      throw StateError('A meeting editor requires exactly one calendar item.');
    }
    return MeetingEditorSeed._(
      task: model.tasks.values.firstOrNull,
      dayEvent: model.dayEvents.values.firstOrNull,
      collection: model.collection,
      meeting: details,
    );
  }

  static MeetingEditorSeed? scheduleAgain(
    MeetingDetails details,
    DateTime date,
  ) {
    if (!details.role.canManage || details.scheduling?.model == null) {
      return null;
    }
    final original = MeetingEditorSeed.fromMeeting(details: details);
    final start = original.start;
    final end = original.end;
    if (start == null || end == null) return null;
    final wall = start.value.copyWith(isUtc: true);
    final shifted = wall.addCalendarDays(date.calendarDaysSince(wall));
    final newStart = start.copyWith(value: shifted);
    final DateTime newEnd;
    if (start.isAllDay || start.isFloating) {
      newEnd = shifted.add(end.value.copyWith(isUtc: true).difference(wall));
    } else {
      const codec = CalendarIcsCodec();
      final oldStart = details.start;
      final oldEnd = details.end;
      final instant = codec.resolveSchedulingDateTime(
        newStart,
        original.collection,
      );
      if (oldStart == null || oldEnd == null || instant == null) return null;
      final finish = codec.schedulingWallTimeForSource(
        instant: instant.add(oldEnd.difference(oldStart)),
        source: newStart,
        collection: original.collection,
      );
      if (finish == null) return null;
      newEnd = finish.wallTime;
    }
    final shiftedEnd = newStart.copyWith(value: newEnd);
    if (const CalendarIcsCodec().resolveSchedulingRange(
          start: newStart,
          end: shiftedEnd,
          collection: original.collection,
        ) ==
        null) {
      return null;
    }
    final definitions = original.collection?.timeZones
        .where((definition) => definition.tzid == start.tzid)
        .toList();
    return _RepeatedMeetingSeed(
      account: original.account!,
      title: original.title,
      location: original.location,
      description: original.description,
      start: newStart,
      end: shiftedEnd,
      collection: definitions == null || definitions.isEmpty
          ? null
          : CalendarCollection(
              id: const Uuid().v4(),
              name: original.title,
              timeZone: start.tzid,
              timeZones: definitions,
            ),
      icsMeta: CalendarIcsMeta(
        url: original.meetingUrl,
        rawProperties: [for (final link in details.conferences) link.property],
        attendees: [
          for (final attendee in details.participants)
            CalendarAttendee(
              address: attendee.address,
              commonName: attendee.commonName,
              role: attendee.role,
              rsvp: true,
            ),
        ],
      ),
    );
  }

  final CalendarTask? task;
  final DayEvent? dayEvent;
  final CalendarCollection? collection;
  final MeetingDetails? meeting;
  final MeetingAccount? _account;
  final DateTime? prefilledStart;
  final DateTime? prefilledDate;
  final String? prefilledTimeZone;

  MeetingAccount? get account {
    final existing = meeting;
    if (existing == null) return _account;
    return MeetingAccount(
      deltaAccountId: existing.key.deltaAccountId,
      address: existing.localAccountAddress,
    );
  }

  String? get componentId => switch ((task, dayEvent)) {
    (final task?, null) => task.id,
    (null, final event?) => event.id,
    (null, null) => null,
    _ => throw StateError(
      'A meeting editor requires exactly one calendar item.',
    ),
  };
  String? get collectionId => collection?.id;
  String? get existingMeetingKey => meeting?.key.value;
  String get title => task?.title ?? dayEvent?.title ?? '';
  String? get description => task?.description ?? dayEvent?.description;
  String? get location => task?.location ?? dayEvent?.location;
  String? get meetingUrl => icsMeta?.url;
  CalendarIcsMeta? get icsMeta => task?.icsMeta ?? dayEvent?.icsMeta;
  DateTime? get createdAt => task?.createdAt ?? dayEvent?.createdAt;
  CalendarDateTime? get start {
    final source = task;
    if (source != null) {
      return const CalendarIcsCodec().schedulingTaskStart(source, collection);
    }
    if (prefilledStart case final start?) {
      final zone = prefilledTimeZone;
      return zone == null
          ? CalendarDateTime(value: start)
          : CalendarDateTime(
              value: CalendarDisplayTimeZone.named(
                zone,
              )!.display(start).copyWith(isUtc: true),
              tzid: zone,
            );
    }
    final event = dayEvent;
    return event == null
        ? null
        : CalendarDateTime(value: event.normalizedStart, isAllDay: true);
  }

  CalendarDateTime? get end {
    final source = task;
    if (source != null) {
      const codec = CalendarIcsCodec();
      final end = codec.schedulingTaskEnd(source, collection);
      final start = this.start;
      final generatedStart = foldSubstitution?.replacement.value;
      if (start != null && generatedStart != null) {
        final resolvedEnd = codec.resolveSchedulingTaskEnd(
          task: source,
          start: start,
          resolvedStart: generatedStart,
          collection: collection,
          end: end,
        );
        if (resolvedEnd != null) {
          final wall = codec.schedulingWallTimeForSource(
            instant: resolvedEnd,
            source: start,
            collection: collection,
          );
          if (wall != null) return start.copyWith(value: wall.wallTime);
        }
      }
      final duration = source.duration;
      if (start != null &&
          end != null &&
          duration != null &&
          duration > Duration.zero &&
          source.icsMeta?.rawProperties.any(
                (property) => property.name == 'DURATION',
              ) ==
              true &&
          !end.value
              .copyWith(isUtc: true)
              .isAfter(start.value.copyWith(isUtc: true))) {
        return start.copyWith(
          value: start.value.copyWith(isUtc: true).add(duration),
        );
      }
      return end;
    }
    final event = dayEvent;
    return event == null
        ? null
        : CalendarDateTime(value: event.normalizedEnd, isAllDay: true);
  }

  bool get allDay => start?.isAllDay == true;
  ReminderPreferences? get reminders =>
      meeting?.effectiveReminders ?? task?.reminders ?? dayEvent?.reminders;

  ({CalendarDateTime excluded, CalendarDateTime replacement})?
  get foldSubstitution {
    final source = task;
    return source == null
        ? null
        : const CalendarIcsCodec().schedulingFoldSubstitution(
            source,
            collection,
          );
  }

  RecurrenceRule? get recurrence {
    final rule = task?.recurrence ?? dayEvent?.recurrence;
    final generated = foldSubstitution;
    if (rule == null || generated == null) return rule;
    return rule.copyWith(
      rDates: [...rule.rDates]..remove(generated.replacement),
      exDates: [...rule.exDates]..remove(generated.excluded),
    );
  }

  List<CalendarAttendee> get initialGuests =>
      meeting?.participants ?? icsMeta?.attendees ?? const [];
  bool get requestResponses =>
      initialGuests.isEmpty || initialGuests.any((attendee) => attendee.rsvp);
  Map<String, TaskOccurrenceOverride> get occurrenceOverrides =>
      task?.occurrenceOverrides ?? const {};
}

final class _RepeatedMeetingSeed extends MeetingEditorSeed {
  const _RepeatedMeetingSeed({
    required super.account,
    required super.collection,
    required this.title,
    required this.location,
    required this.description,
    required this.start,
    required this.end,
    required this.icsMeta,
  });

  @override
  final String title;
  @override
  final String? location;
  @override
  final String? description;
  @override
  final CalendarDateTime start;
  @override
  final CalendarDateTime end;
  @override
  final CalendarIcsMeta icsMeta;
}

void showMeetingEditorPage(
  BuildContext context, {
  MeetingEditorSeed seed = const MeetingEditorSeed(),
  VoidCallback? onSent,
  required T Function<T>() locate,
}) {
  final route = axiHorizontalPageRoute<void>(
    platform: defaultTargetPlatform,
    builder: (_) => _MeetingEditorProviders(
      locate: locate,
      child: MeetingEditorPage(seed: seed, onSent: onSent),
    ),
  );
  Navigator.of(
    context,
    rootNavigator: EnvScope.of(context).navPlacement == NavPlacement.bottom,
  ).push<void>(route);
}

Future<void> showMeetingQuickAddModal(
  BuildContext context, {
  required MeetingEditorSeed seed,
  required T Function<T>() locate,
}) => showAdaptiveBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  enableDrag: false,
  useRootNavigator: true,
  dialogMaxWidth: context.sizing.dialogMaxWidth,
  surfacePadding: EdgeInsets.zero,
  showCloseButton: false,
  builder: (_) => _MeetingEditorProviders(
    locate: locate,
    child: MeetingEditorPage(seed: seed, quickAdd: true),
  ),
);

class _MeetingEditorProviders extends StatelessWidget {
  const _MeetingEditorProviders({required this.locate, required this.child});

  final T Function<T>() locate;
  final Widget child;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider<MeetingBloc>.value(value: locate<MeetingBloc>()),
      BlocProvider<NotificationRequestCubit>.value(
        value: locate<NotificationRequestCubit>(),
      ),
      BlocProvider<SettingsCubit>.value(value: locate<SettingsCubit>()),
      BlocProvider<ProfileCubit>.value(value: locate<ProfileCubit>()),
      BlocProvider<ChatsCubit>.value(value: locate<ChatsCubit>()),
    ],
    child: child,
  );
}

class MeetingEditorPage extends StatelessWidget {
  const MeetingEditorPage({
    super.key,
    required this.seed,
    this.onSent,
    this.quickAdd = false,
  });

  final MeetingEditorSeed seed;
  final VoidCallback? onSent;
  final bool quickAdd;

  @override
  Widget build(BuildContext context) {
    return _MeetingEditorForm(seed: seed, onSent: onSent, quickAdd: quickAdd);
  }
}

class _MeetingEditorForm extends StatefulWidget {
  const _MeetingEditorForm({
    required this.seed,
    required this.onSent,
    required this.quickAdd,
  });

  final MeetingEditorSeed seed;
  final VoidCallback? onSent;
  final bool quickAdd;

  @override
  State<_MeetingEditorForm> createState() => _MeetingEditorFormState();
}

class _MeetingEditorFormState extends State<_MeetingEditorForm> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _locationController;
  late final TextEditingController _meetingUrlController;
  late final TextEditingController _conferenceController;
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
  final TextEditingController _guestInputController = TextEditingController();
  final FocusNode _guestInputFocus = FocusNode(debugLabel: 'Meeting guest');
  bool _guestInputError = false;
  bool _detailsExpanded = false;
  MeetingFailure? _reviewFailure;
  ModalRoute<dynamic>? _submittedRoute;
  late final Map<String, Object?> _initialValues;

  @override
  void initState() {
    super.initState();
    _guestInputController.addListener(_handleGuestInputChanged);
    final now = DateTime.now();
    _titleController = TextEditingController(text: widget.seed.title);
    _descriptionController = TextEditingController(
      text: widget.seed.description,
    );
    _locationController = TextEditingController(text: widget.seed.location);
    _meetingUrlController = TextEditingController(text: widget.seed.meetingUrl);
    _conferenceController = TextEditingController(
      text: widget.seed.icsMeta?.attendeeConferences.firstOrNull?.uri
          .toString(),
    );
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
    _start = (widget.seed.start?.value ?? now).copyWith(isUtc: true);
    _end =
        widget.seed.end?.value.copyWith(isUtc: true) ??
        _start.add(const Duration(hours: 1));
    _allDay = widget.seed.allDay;
    _reminders = widget.seed.reminders ?? ReminderPreferences.defaults();
    _recurrence = RecurrenceFormValue.fromRule(widget.seed.recurrence);
    _requestResponses = widget.seed.requestResponses;
    _initialValues = _formValues;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _meetingUrlController.dispose();
    _conferenceController.dispose();
    _timeZoneController.dispose();
    _confirmationPending.dispose();
    _guestInputController.dispose();
    _guestInputFocus.dispose();
    super.dispose();
  }

  void _handleGuestInputChanged() {
    setState(() {
      if (_guestInputController.text.trim().isEmpty) _guestInputError = false;
    });
  }

  bool _requireGuestResolution() {
    if (_guestInputController.text.trim().isEmpty) return false;
    setState(() => _guestInputError = true);
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(_guestInputFocus);
    return true;
  }

  Map<String, Object?> get _formValues => {
    'title': _titleController.text,
    'description': _descriptionController.text,
    'location': _locationController.text,
    'conference': _conferenceController.text,
    'url': _meetingUrlController.text,
    'timezone': _timeZoneController.text,
    'start': _start,
    'end': _end,
    'allDay': _allDay,
    'reminders': _reminders,
    'recurrence': _recurrence.toRule(start: _start),
    'responses': _requestResponses,
    for (var index = 0; index < _guests.length; index++)
      'guest:$index': (_guests[index].key, _guests[index].included),
    for (var index = 0; index < _removedGuests.length; index++)
      'removedGuest:$index': _removedGuests[index].key,
    for (final entry in _guestRoles.entries) 'role:${entry.key}': entry.value,
    'guestInput': _guestInputController.text,
  };

  Future<void> _requestClose() async {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    FocusScope.of(context).unfocus();
    if (!mapEquals(_initialValues, _formValues)) {
      _confirmationPending.value = true;
      final bool? discard;
      try {
        discard = await showFadeScaleDialog<bool>(
          context: context,
          builder: (dialogContext) => AxiDialog(
            title: Text(
              dialogContext.l10n.calendarEditUnsavedChangesTitle,
              style: dialogContext.modalHeaderTextStyle,
            ),
            actions: [
              AxiButton.destructive(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(dialogContext.l10n.calendarEditDiscardChanges),
              ),
              AxiButton.outline(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(dialogContext.l10n.commonGoBack),
              ),
            ],
          ),
        );
      } finally {
        if (mounted) _confirmationPending.value = false;
      }
      if (!mounted || discard != true) return;
    }
    if (route?.isCurrent == true) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<MeetingBloc, MeetingState>(
      listenWhen: (previous, current) {
        final previousAction = _currentAction(previous);
        final currentAction = _currentAction(current);
        return previousAction != currentAction;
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
                  canSend:
                      state.canCreateMeeting &&
                      !state.endedMeetingKeys.contains(effectiveMeetingKey),
                  effectiveMeetingKey: effectiveMeetingKey,
                  hasAccount:
                      effectiveMeetingKey == null && widget.seed.account == null
                      ? state.accounts.isNotEmpty
                      : _selectedAccount(state) != null,
                  projectedMeeting: effectiveMeetingKey == null
                      ? null
                      : state.meetingForKey(effectiveMeetingKey),
                );
              },
              builder: (context, presentation) {
                final bool interactionDisabled =
                    confirmationPending ||
                    presentation.action?.status.isSending == true;
                return ListenableBuilder(
                  listenable: Listenable.merge([
                    _titleController,
                    _descriptionController,
                    _locationController,
                    _meetingUrlController,
                    _conferenceController,
                    _timeZoneController,
                    _guestInputController,
                  ]),
                  builder: (context, child) => PopScope(
                    canPop:
                        !interactionDisabled &&
                        mapEquals(_initialValues, _formValues),
                    onPopInvokedWithResult: (didPop, _) {
                      if (!didPop && !interactionDisabled) {
                        _requestClose();
                      }
                    },
                    child: child!,
                  ),
                  child: _MeetingEditorSurface(
                    quickAdd: widget.quickAdd,
                    header: AxiSheetHeader(
                      title: Text(
                        presentation.effectiveMeetingKey == null
                            ? context.l10n.meetingsNewAction
                            : context.l10n.meetingEditAction,
                      ),
                      onClose: interactionDisabled ? null : _requestClose,
                    ),
                    footer: _MeetingEditorActions(
                      actionLabel: presentation.effectiveMeetingKey == null
                          ? context.l10n.meetingSendInvitationAction
                          : context.l10n.meetingSendUpdateAction,
                      loading: presentation.action?.status.isSending == true,
                      enabled:
                          presentation.canSend &&
                          presentation.hasAccount &&
                          !interactionDisabled,
                      onSend: _send,
                      onCancel: interactionDisabled ? null : _requestClose,
                    ),
                    body: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: context.sizing.dialogMaxWidth,
                        ),
                        child: Form(
                          key: _formKey,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: context.spacing.m,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.spacing.m,
                                  ),
                                  child: _MeetingBasicsSection(
                                    titleController: _titleController,
                                    selectedDeltaAccountId: _deltaAccountId,
                                    retainedAccountAddress:
                                        widget.seed.account?.address,
                                    accountLocked:
                                        widget.seed.account != null ||
                                        presentation.effectiveMeetingKey !=
                                            null,
                                    autofocus: false,
                                    enabled: !interactionDisabled,
                                  ),
                                ),
                                Divider(
                                  height: context.spacing.l,
                                  color: context.borderSide.color,
                                  thickness: context.borderSide.width,
                                ),
                                _MeetingPeopleSection(
                                  inputController: _guestInputController,
                                  inputFocusNode: _guestInputFocus,
                                  inputError: _guestInputError
                                      ? context
                                            .l10n
                                            .composerPendingRecipientRequired
                                      : null,
                                  initialGuests: _guests,
                                  initialRemovedGuests: _removedGuests,
                                  originalGuestAddresses: _participantBaseline(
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
                                        setState(() {
                                          _guests = guests;
                                          _removedGuests = removedGuests;
                                          _guestRoles = roles;
                                          _requestResponses = requestResponses;
                                        });
                                      },
                                ),
                                Divider(
                                  height: context.spacing.l,
                                  color: context.borderSide.color,
                                  thickness: context.borderSide.width,
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.spacing.m,
                                  ),
                                  child: _MeetingScheduleSection(
                                    showAdvanced:
                                        !widget.quickAdd || _detailsExpanded,
                                    initialStart: _start,
                                    quickAddDate: widget.seed.prefilledDate,
                                    initialEnd: _end,
                                    initialAllDay: _allDay,
                                    initialRecurrence: _recurrence,
                                    initialReminders: _reminders,
                                    showReminders:
                                        presentation.projectedMeeting == null,
                                    timeZoneController: _timeZoneController,
                                    collection: widget.seed.collection,
                                    isRangeValid: _isScheduleRangeValid,
                                    enabled: !interactionDisabled,
                                    onChanged:
                                        (
                                          start,
                                          end,
                                          allDay,
                                          recurrence,
                                          reminders,
                                        ) {
                                          setState(() {
                                            _start = start;
                                            _end = end;
                                            _allDay = allDay;
                                            _recurrence = recurrence;
                                            _reminders = reminders;
                                          });
                                        },
                                  ),
                                ),
                                Divider(
                                  height: context.spacing.l,
                                  color: context.borderSide.color,
                                  thickness: context.borderSide.width,
                                ),
                                if (presentation.projectedMeeting != null) ...[
                                  TaskSectionHeader(
                                    title:
                                        context.l10n.meetingLocalRemindersTitle,
                                  ),
                                  SizedBox(height: context.spacing.s),
                                  MeetingLocalReminders(
                                    key: ValueKey(
                                      presentation.projectedMeeting!.key.value,
                                    ),
                                    meetingKey: presentation
                                        .projectedMeeting!
                                        .key
                                        .value,
                                  ),
                                  Divider(
                                    height: context.spacing.l,
                                    color: context.borderSide.color,
                                    thickness: context.borderSide.width,
                                  ),
                                ],
                                if (widget.quickAdd) ...[
                                  if (context.designMode.isRefined)
                                    Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: context.spacing.m,
                                      ),
                                      child: AxiDisclosureButton(
                                        label:
                                            context.l10n.calendarAdvancedLabel,
                                        expanded: _detailsExpanded,
                                        onPressed: interactionDisabled
                                            ? null
                                            : () => setState(
                                                () => _detailsExpanded =
                                                    !_detailsExpanded,
                                              ),
                                      ),
                                    )
                                  else
                                    AxiButton.outline(
                                      selected: _detailsExpanded,
                                      onPressed: interactionDisabled
                                          ? null
                                          : () => setState(
                                              () => _detailsExpanded =
                                                  !_detailsExpanded,
                                            ),
                                      child: Text(
                                        context.l10n.calendarAdvancedLabel,
                                      ),
                                    ),
                                  SizedBox(height: context.spacing.m),
                                ],
                                Visibility(
                                  visible: !widget.quickAdd || _detailsExpanded,
                                  maintainState: true,
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: context.spacing.m,
                                    ),
                                    child: _MeetingDetailsSection(
                                      locationController: _locationController,
                                      meetingUrlController:
                                          _meetingUrlController,
                                      conferenceController:
                                          _conferenceController,
                                      conferences:
                                          widget
                                              .seed
                                              .icsMeta
                                              ?.attendeeConferences ??
                                          const [],
                                      descriptionController:
                                          _descriptionController,
                                      enabled: !interactionDisabled,
                                      groupId: _guestInputGroup,
                                    ),
                                  ),
                                ),
                                if (_reviewFailure case final failure?) ...[
                                  SizedBox(height: context.spacing.m),
                                  Semantics(
                                    liveRegion: true,
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: context.spacing.m,
                                      ),
                                      child: AxiErrorText(
                                        failure.resolve(context.l10n),
                                      ),
                                    ),
                                  ),
                                ] else if (presentation
                                        .action
                                        ?.status
                                        .isFailure ==
                                    true) ...[
                                  SizedBox(height: context.spacing.m),
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: context.spacing.m,
                                    ),
                                    child: MeetingActionFailure(
                                      action: presentation.action!,
                                      recipientLabels:
                                          meetingComposerRecipientLabels(
                                            context.l10n,
                                            <ComposerRecipient>[
                                              ..._guests,
                                              ..._removedGuests,
                                            ],
                                          ),
                                      message:
                                          presentation.action?.failure ==
                                              MeetingFailure.invalidMeeting
                                          ? context.l10n.meetingScheduleRequired
                                          : null,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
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
    final visible = <MeetingGuestIntent>[];
    for (final recipient in <ComposerRecipient>[
      ..._guests,
      ..._removedGuests,
    ]) {
      final intent = recipient.intent;
      if (intent is! EmailRecipientIntent) {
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
    final start = _formDateTime(_start, allDay: _allDay);
    final end = _formDateTime(_end, allDay: _allDay);
    final seed = widget.seed;
    return MeetingDraft(
      deltaAccountId: deltaAccountId,
      componentId: _componentId,
      collectionId: _collectionId,
      title: _titleController.text,
      description: _descriptionController.text,
      location: _locationController.text,
      url: _meetingUrlController.text,
      start: start,
      end: end,
      selectedStartInstant: _selectedStartInstant(start),
      retainScheduleDuration:
          seed.task != null &&
          _startUnchanged(start) &&
          end.value == seed.end?.value.copyWith(isUtc: true),
      reminders: _reminders,
      recurrence: _recurrence.toRule(start: _start),
      requestResponses: _requestResponses,
      collection: widget.seed.collection,
      createdAt: widget.seed.createdAt,
      icsMeta: (widget.seed.icsMeta ?? const CalendarIcsMeta())
          .withConferenceUri(_conferenceController.text),
      occurrenceOverrides: widget.seed.occurrenceOverrides,
    );
  }

  bool _startUnchanged(CalendarDateTime start) {
    final seededStart = widget.seed.start;
    return seededStart != null &&
        start ==
            seededStart.copyWith(
              value: seededStart.value.copyWith(isUtc: true),
            );
  }

  DateTime? _selectedStartInstant(CalendarDateTime start) {
    if (!_startUnchanged(start)) return null;
    final seed = widget.seed;
    return seed.foldSubstitution?.replacement.value ??
        (seed.prefilledTimeZone == null ? null : seed.prefilledStart);
  }

  bool _isScheduleRangeValid(DateTime start, DateTime end, bool allDay) {
    final proposedStart = _formDateTime(start, allDay: allDay);
    return const CalendarIcsCodec().resolveSchedulingRange(
          start: proposedStart,
          end: _formDateTime(end, allDay: allDay),
          collection: widget.seed.collection,
          selectedStartInstant: _selectedStartInstant(proposedStart),
        ) !=
        null;
  }

  Future<void> _send() async {
    if (_confirmationPending.value) {
      return;
    }
    if (_requireGuestResolution()) return;
    final bool timeZoneIsValid = _timeZoneIsValid();
    final bool conferenceIsValid =
        _conferenceController.text.trim().isEmpty ||
        CalendarConference.parseUri(_conferenceController.text) != null;
    if ((!timeZoneIsValid || !conferenceIsValid) &&
        widget.quickAdd &&
        !_detailsExpanded) {
      setState(() => _detailsExpanded = true);
    }
    final bool formIsValid = _formKey.currentState?.validateAndFocus() ?? false;
    final title = _titleController.text.trim();
    final visibleGuests = _visibleGuests();
    final MeetingState meetingState = context.read<MeetingBloc>().state;

    if (!formIsValid ||
        title.isEmpty ||
        visibleGuests == null ||
        !visibleGuests.any((guest) => guest.included) ||
        !timeZoneIsValid ||
        !conferenceIsValid ||
        !_isScheduleRangeValid(_start, _end, _allDay)) {
      return;
    }
    final String? meetingKey = _effectiveMeetingKey(meetingState);
    int? deltaAccountId;
    if (meetingKey != null || widget.seed.account != null) {
      deltaAccountId = _selectedAccount(meetingState)?.deltaAccountId;
    } else {
      _confirmationPending.value = true;
      try {
        final accounts = await context
            .read<ChatsCubit>()
            .conversationAccountChoices(transports: {MessageTransport.email});
        if (!mounted) return;
        final address = await showConversationAccountDialog(
          context,
          accounts: accounts,
          transport: MessageTransport.email,
        );
        if (!mounted || address == null) return;
        deltaAccountId = context
            .read<MeetingBloc>()
            .state
            .accounts
            .where((account) => account.address == address)
            .singleOrNull
            ?.deltaAccountId;
      } finally {
        if (mounted) _confirmationPending.value = false;
      }
    }
    if (deltaAccountId == null) {
      setState(() => _reviewFailure = MeetingFailure.sendFailed);
      return;
    }

    final List<EmailRecipientIntent> requestRecipients = visibleGuests
        .where((guest) => guest.included)
        .map((guest) => guest.recipient)
        .toList(growable: false);
    final List<EmailRecipientIntent> cancellationRecipients = visibleGuests
        .where((guest) => !guest.included)
        .map((guest) => guest.recipient)
        .toList(growable: false);
    final draft = _meetingDraft(deltaAccountId);
    final body = meetingInvitationEmailBody(context, draft: draft);
    final String requestSubject = _existingMeetingKey == null
        ? context.l10n.meetingRequestSubject(title)
        : context.l10n.meetingUpdateSubject(title);
    final String cancellationSubject = context.l10n.meetingCancelSubject(title);
    final String cancellationBody = context.l10n.meetingCancelBody(title);
    final MeetingSendRequested submission = _existingMeetingKey == null
        ? MeetingInvitationSendRequested(
            draft: draft,
            visibleGuests: visibleGuests,
            sendRecipients: [...requestRecipients, ...cancellationRecipients],
            subject: requestSubject,
            body: body,
            removedGuestSubject: cancellationSubject,
            removedGuestBody: cancellationBody,
            existingMeetingKey: meetingKey,
          )
        : MeetingUpdateSendRequested(
            meetingKey: _existingMeetingKey,
            draft: draft,
            visibleGuests: visibleGuests,
            sendRecipients: [...requestRecipients, ...cancellationRecipients],
            subject: requestSubject,
            body: body,
            removedGuestSubject: cancellationSubject,
            removedGuestBody: cancellationBody,
          );
    setState(() => _reviewFailure = null);
    final result = context.read<MeetingBloc>().reviewOrganizerRequest(
      submission,
    );
    switch (result) {
      case MeetingReviewFailed(:final failure):
        setState(() => _reviewFailure = failure);
      case MeetingReviewReady():
        _confirmationPending.value = true;
        try {
          await _confirmReviewedSend(submission, result);
        } finally {
          if (mounted) _confirmationPending.value = false;
        }
    }
  }

  Future<void> _confirmReviewedSend(
    MeetingSendRequested submission,
    MeetingReviewReady result,
  ) async {
    final review = result.review;
    final (draft, visibleGuests, requestSubject, body) = switch (submission) {
      MeetingInvitationSendRequested(
        :final draft,
        :final visibleGuests,
        :final subject,
        :final body,
      ) ||
      MeetingUpdateSendRequested(
        :final draft,
        :final visibleGuests,
        :final subject,
        :final body,
      ) => (draft, visibleGuests, subject, body),
      _ => throw StateError('Unexpected meeting editor submission'),
    };
    final requestRecipients = visibleGuests
        .where((guest) => guest.included)
        .map((guest) => guest.recipient)
        .toList(growable: false);
    final cancellationRecipients = visibleGuests
        .where((guest) => !guest.included)
        .map((guest) => guest.recipient)
        .toList(growable: false);
    final String cancellationSubject = context.l10n.meetingCancelSubject(
      draft.title,
    );
    final String cancellationBody = context.l10n.meetingCancelBody(draft.title);
    final selection = await confirmMeetingChangeEmailSend(
      context,
      requestRecipients: requestRecipients,
      cancellationRecipients: cancellationRecipients,
      requestRoles: {
        for (final guest in visibleGuests)
          if (guest.included) guest.recipient.recipientKey: guest.role,
      },
      initiallySelectedRecipientKeys: result.recipientOutcomes.isEmpty
          ? null
          : review.recipientKeys,
      recipientOutcomes: result.recipientOutcomes,
      requestSubject: requestSubject,
      requestBody: body,
      requestAttachmentName: CalendarMethod.request.meetingAttachmentName,
      cancellationSubject: cancellationSubject,
      cancellationBody: cancellationBody,
      cancellationAttachmentName: CalendarMethod.cancel.meetingAttachmentName,
    );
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
    if (widget.seed.account != null &&
        _selectedAccount(context.read<MeetingBloc>().state) == null) {
      setState(() => _reviewFailure = MeetingFailure.sendFailed);
      return;
    }
    _deltaAccountId = draft.deltaAccountId;
    _submittedRoute = ModalRoute.of(context);
    final String? seededMeetingKey = _existingMeetingKey;
    if (seededMeetingKey == null) {
      context.read<MeetingBloc>().add(
        MeetingInvitationSendRequested(
          draft: draft,
          visibleGuests: visibleGuests,
          sendRecipients: sendRecipients,
          subject: requestSubject,
          body: body,
          removedGuestSubject: cancellationSubject,
          removedGuestBody: cancellationBody,
          existingMeetingKey: submission.targetMeetingKey,
          reviewedRequest: review.request,
        ),
      );
      return;
    }
    context.read<MeetingBloc>().add(
      MeetingUpdateSendRequested(
        meetingKey: seededMeetingKey,
        draft: draft,
        visibleGuests: visibleGuests,
        sendRecipients: sendRecipients,
        subject: requestSubject,
        body: body,
        removedGuestSubject: cancellationSubject,
        removedGuestBody: cancellationBody,
        reviewedRequest: review.request,
      ),
    );
  }

  bool _timeZoneIsValid() {
    final String timeZone = _timeZoneController.text.trim();
    if (_allDay || timeZone.isEmpty) return true;
    return const CalendarIcsCodec().supportsSchedulingTimeZone(
      timeZone,
      widget.seed.collection,
    );
  }

  MeetingAccount? _selectedAccount(MeetingState state) {
    final int? selectedDeltaAccountId = _deltaAccountId;
    if (selectedDeltaAccountId == null) return null;
    final account = state.accountFor(selectedDeltaAccountId);
    final expected = widget.seed.account;
    if (expected != null &&
        (account == null ||
            !sameBareAddress(account.address, expected.address))) {
      return null;
    }
    return account;
  }

  void _handleAction(BuildContext context, MeetingState state) {
    final action = _currentAction(state);
    if (action?.status.isFailure == true) {
      _submittedRoute = null;
    }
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
    if (state.meetingForKey(attemptedMeetingKey) == null &&
        action!.recipientOutcomes.isNotEmpty &&
        action.recipientOutcomes.values.every(
          (outcome) => outcome == SendRecipientOutcome.notAttempted,
        )) {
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
    final CalendarDateTime? start = widget.seed.start;
    if (start != null) {
      if (start.isAllDay || start.isFloating) return '';
      if (start.tzid == null && start.value.isUtc) return tz.UTC.name;
    }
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

  CalendarDateTime _formDateTime(DateTime value, {required bool allDay}) {
    final String zone = _timeZoneController.text.trim();
    if (allDay) {
      return CalendarDateTime(
        value: DateTime(value.year, value.month, value.day),
        isAllDay: true,
      );
    }
    return CalendarDateTime(
      value: value.copyWith(isUtc: true),
      tzid: zone.isEmpty || zone == tz.UTC.name ? null : zone,
      isFloating: zone.isEmpty,
    );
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

class _MeetingEditorSurface extends StatelessWidget {
  const _MeetingEditorSurface({
    required this.quickAdd,
    required this.header,
    required this.body,
    required this.footer,
  });

  final bool quickAdd;
  final Widget header;
  final Widget body;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    if (quickAdd) {
      return AxiSheetScaffold.sections(
        header: header,
        footer: footer,
        sections: [AxiSheetSection.edge(child: body)],
      );
    }
    return Scaffold(
      backgroundColor: context.colorScheme.background,
      body: SafeArea(
        child: AxiSheetScaffold.sections(
          header: header,
          footer: footer,
          sections: [AxiSheetSection.edge(child: body)],
        ),
      ),
    );
  }
}

class _MeetingBasicsSection extends StatelessWidget {
  const _MeetingBasicsSection({
    required this.titleController,
    required this.selectedDeltaAccountId,
    required this.retainedAccountAddress,
    required this.accountLocked,
    required this.autofocus,
    required this.enabled,
  });

  final TextEditingController titleController;
  final int? selectedDeltaAccountId;
  final String? retainedAccountAddress;
  final bool accountLocked;
  final bool autofocus;
  final bool enabled;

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
        TaskTitleField(
          variant: context.designMode.isRefined
              ? AxiInputVariant.outlined
              : AxiInputVariant.ghost,
          contentPadding: EdgeInsets.symmetric(
            horizontal: context.spacing.m,
            vertical: context.spacing.s,
          ),
          controller: titleController,
          autofocus: autofocus,
          labelText: context.l10n.commonTitle,
          hintText: context.designMode.isRefined
              ? ''
              : context.l10n.meetingTitleHint,
          enabled: enabled,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) => value?.trim().isEmpty == false
              ? null
              : context.l10n.calendarErrorTitleEmpty,
        ),
        if (accountLocked) ...[
          SizedBox(height: context.spacing.m),
          _MeetingAccountField(
            selectedDeltaAccountId: selectedDeltaAccountId,
            retainedAddress: retainedAccountAddress,
          ),
        ],
      ],
    );
  }
}

class _MeetingPeopleSection extends StatefulWidget {
  const _MeetingPeopleSection({
    required this.inputController,
    required this.inputFocusNode,
    required this.inputError,
    required this.initialGuests,
    required this.initialRemovedGuests,
    required this.originalGuestAddresses,
    required this.initialRoles,
    required this.requestResponses,
    required this.enabled,
    required this.tapRegionGroup,
    required this.onChanged,
  });

  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final String? inputError;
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
    return AxiFormField<void>(
      focusNode: widget.inputFocusNode,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (_) => _guestValidationError(),
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
            child: TaskSectionHeader(
              title: context.designMode.isRefined
                  ? context.l10n.meetingGuestsLabel
                  : context.l10n.meetingPeopleLabel,
              uppercase: false,
            ),
          ),
          SizedBox(height: context.spacing.m),
          if (!context.designMode.isRefined) ...[
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
              child: Text(
                context.l10n.meetingGuestsLabel,
                style: context.textTheme.small.strong,
              ),
            ),
            SizedBox(height: context.spacing.xs),
          ],
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
            child: Text(
              context.l10n.meetingInvitationsUseEmail,
              style: context.textTheme.supporting,
            ),
          ),
          _MeetingRecipientSources(
            inputController: widget.inputController,
            inputFocusNode: widget.inputFocusNode,
            inputError: widget.inputError,
            guests: _guests,
            enabled: widget.enabled,
            tapRegionGroup: widget.tapRegionGroup,
            onRecipientAdded: (target) => _addGuest(
              Contact.address(
                address: target,
                transport: MessageTransport.email,
              ),
              field,
            ),
            onRecipientRemoved: (key) => _removeGuest(key, field),
          ),
          if (field.errorText != null)
            Padding(
              padding: EdgeInsets.only(
                left: context.spacing.m,
                right: context.spacing.m,
                top: context.spacing.xs,
              ),
              child: AxiErrorText(field.errorText!),
            ),
          if (_guests.isNotEmpty) ...[
            SizedBox(height: context.spacing.m),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
              child: TaskSectionExpander(
                title: context.l10n.meetingGuestRolesLabel,
                isExpanded: _rolesExpanded,
                onToggle: () =>
                    setState(() => _rolesExpanded = !_rolesExpanded),
                enabled: widget.enabled,
                uppercase: false,
                child: _MeetingGuestRoles(
                  guests: _guests,
                  roles: _roles,
                  enabled: widget.enabled,
                  onChanged: _setGuestRole,
                ),
              ),
            ),
          ],
          if (_removedGuests.isNotEmpty) ...[
            SizedBox(height: context.spacing.m),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
              child: _RemovedMeetingGuests(
                guests: _removedGuests,
                enabled: widget.enabled,
                onRestore: (key) => _restoreGuest(key, field),
              ),
            ),
          ],
          SizedBox(height: context.spacing.m),
          if (context.designMode.isRefined)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
              child: AxiCheckboxFormField(
                initialValue: _requestResponses,
                enabled: widget.enabled,
                onChanged: (value) {
                  setState(() => _requestResponses = value);
                  _notifyChanged();
                },
                inputLabel: Text(
                  context.l10n.meetingRequestResponsesLabel,
                  style: context.textTheme.secondaryControl,
                ),
              ),
            )
          else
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
          SizedBox(height: context.spacing.xs),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
            child: AxiSelectionArea(
              child: Text(
                context.l10n.meetingRequestResponsesDescription,
                style: context.textTheme.supporting,
              ),
            ),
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
    final intent = recipient.intent;
    return intent is EmailRecipientIntent
        ? normalizedAddressKey(intent.address)
        : null;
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
    required this.inputController,
    required this.inputFocusNode,
    required this.inputError,
    required this.guests,
    required this.enabled,
    required this.tapRegionGroup,
    required this.onRecipientAdded,
    required this.onRecipientRemoved,
  });

  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final String? inputError;
  final List<ComposerRecipient> guests;
  final bool enabled;
  final Object tapRegionGroup;
  final bool Function(String address) onRecipientAdded;
  final ValueChanged<String> onRecipientRemoved;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<ChatsCubit, ChatsState, List<Chat>>(
      selector: (state) => state.emailRecipientChats,
      builder: (context, emailChats) =>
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
                presentation: RecipientChipsBarPresentation.form,
                suggestionScope: RecipientSuggestionScope.emailGuests,
                deliveryMode: RecipientDeliveryMode.email,
                inputController: inputController,
                inputFocusNode: inputFocusNode,
                inputError: inputError,
                recipients: guests,
                availableChats: emailChats,
                rosterItems: const [],
                selfJid: selfJid,
                selfIdentity: SelfAvatar(
                  jid: selfJid,
                  avatar: Avatar.tryParse(path: profile.avatarPath, hash: null),
                  hydrating: profile.avatarHydrating,
                ),
                latestStatuses: const {},
                inputHint: context.l10n.externalEmailAccountAddressLabel,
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
    );
  }
}

class _MeetingScheduleSection extends StatefulWidget {
  const _MeetingScheduleSection({
    required this.showAdvanced,
    required this.initialStart,
    required this.quickAddDate,
    required this.initialEnd,
    required this.initialAllDay,
    required this.initialRecurrence,
    required this.initialReminders,
    required this.showReminders,
    required this.timeZoneController,
    required this.collection,
    required this.isRangeValid,
    required this.enabled,
    required this.onChanged,
  });

  final bool showAdvanced;
  final DateTime initialStart;
  final DateTime? quickAddDate;
  final DateTime initialEnd;
  final bool initialAllDay;
  final RecurrenceFormValue initialRecurrence;
  final ReminderPreferences initialReminders;
  final bool showReminders;
  final TextEditingController timeZoneController;
  final CalendarCollection? collection;
  final bool Function(DateTime start, DateTime end, bool allDay) isRangeValid;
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
  late final DateTime _prefilledStart;
  late final int _prefilledDateShift;
  int? _appliedPrefillShift;

  @override
  void initState() {
    super.initState();
    _prefilledStart = widget.initialStart;
    _prefilledDateShift =
        widget.quickAddDate?.calendarDaysSince(_prefilledStart) ?? 0;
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
        if (context.designMode.isRefined)
          AxiCheckboxFormField(
            initialValue: _allDay,
            enabled: widget.enabled,
            onChanged: _setAllDay,
            inputLabel: Text(context.l10n.meetingAllDayLabel),
          )
        else
          Wrap(
            spacing: context.spacing.s,
            runSpacing: context.spacing.s,
            children: [
              AxiButton(
                variant: context.designMode.isRefined && _allDay
                    ? AxiButtonVariant.primary
                    : AxiButtonVariant.outline,
                selected: _allDay,
                onPressed:
                    widget.enabled && (context.designMode.isRefined || !_allDay)
                    ? () => _setAllDay(true)
                    : null,
                leading: Icon(
                  Icons.today_outlined,
                  size: context.sizing.menuItemIconSize,
                ),
                child: Text(context.l10n.meetingAllDayLabel),
              ),
              AxiButton(
                variant: context.designMode.isRefined && !_allDay
                    ? AxiButtonVariant.primary
                    : AxiButtonVariant.outline,
                selected: !_allDay,
                onPressed:
                    widget.enabled && (context.designMode.isRefined || _allDay)
                    ? () => _setAllDay(false)
                    : null,
                leading: Icon(
                  Icons.schedule,
                  size: context.sizing.menuItemIconSize,
                ),
                child: Text(context.l10n.meetingTimedLabel),
              ),
            ],
          ),
        SizedBox(height: context.spacing.m),
        FormField<void>(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (_) => widget.isRangeValid(_start, _end, _allDay)
              ? null
              : context.l10n.meetingDateRangeInvalid,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.timeZoneController,
                builder: (context, value, child) => CalendarDateInputClock(
                  timeZone:
                      CalendarDisplayTimeZone.named(value.text.trim()) ??
                      CalendarDisplayTimeZone.named(tz.UTC.name)!,
                  child: child!,
                ),
                child: ScheduleRangeFields(
                  start: _start,
                  end: _end,
                  allowClear: false,
                  timeSelectionEnabled: !_allDay,
                  enabled: widget.enabled,
                  onStartChanged: (value) => _setStart(value, field),
                  onEndChanged: (value) => _setEnd(value, field),
                ),
              ),
              if (field.errorText != null)
                Padding(
                  padding: EdgeInsets.only(top: context.spacing.xs),
                  child: AxiErrorText(field.errorText!),
                ),
            ],
          ),
        ),
        Visibility(
          visible: widget.showAdvanced,
          maintainState: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              ...[
                SizedBox(height: context.spacing.m),
                if (context.designMode.isRefined)
                  CalendarTimeZoneField(
                    controller: widget.timeZoneController,
                    wallTime: _start,
                    enabled: widget.enabled && !_allDay,
                    validator: _timeZoneError,
                  )
                else ...[
                  TaskTextFormField(
                    controller: widget.timeZoneController,
                    labelText: context.l10n.meetingTimeZoneLabel,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.spacing.m,
                      vertical: context.spacing.s,
                    ),
                    enabled: widget.enabled && !_allDay,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: _timeZoneError,
                  ),
                  if (context.designMode.isRefined)
                    SizedBox(height: context.spacing.xs),
                  Text(
                    context.l10n.meetingFloatingTimeZoneHint,
                    style: context.designMode.isRefined
                        ? context.textTheme.supporting
                        : context.textTheme.small,
                  ),
                ],
              ],
              if (widget.showReminders) ...[
                SizedBox(height: context.spacing.l),
                ReminderPreferencesField(
                  value: _reminders,
                  onPermissionRequested: () => context
                      .read<NotificationRequestCubit>()
                      .requestReminderPermissions(),
                  onChanged: (value, _) {
                    setState(() => _reminders = value);
                    _notifyChanged();
                  },
                  title: context.l10n.calendarRemindersSection,
                  referenceStart: _start,
                  deadlineAvailable: false,
                  enabled: widget.enabled,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  void _setStart(DateTime? value, FormFieldState<void> field) {
    if (value == null) {
      return;
    }
    setState(() {
      _appliedPrefillShift = null;
      final Duration duration = _end.difference(_start);
      _start = _allDay
          ? DateTime.utc(
              value.year,
              value.month,
              value.day,
              _start.hour,
              _start.minute,
            )
          : value;
      _end = _start.add(duration);
    });
    field.didChange(null);
    _notifyChanged();
  }

  void _setEnd(DateTime? value, FormFieldState<void> field) {
    if (value == null) {
      return;
    }
    setState(
      () => _end = _allDay
          ? DateTime.utc(
              value.year,
              value.month,
              value.day,
              _end.hour,
              _end.minute,
            )
          : value,
    );
    field.didChange(null);
    _notifyChanged();
  }

  void _setAllDay(bool allDay) {
    if (_allDay == allDay) return;
    setState(() {
      _allDay = allDay;
      if (allDay && _prefilledDateShift != 0 && _start == _prefilledStart) {
        _start = _start.addCalendarDays(_prefilledDateShift);
        _end = _end.addCalendarDays(_prefilledDateShift);
        _appliedPrefillShift = _prefilledDateShift;
      } else if (!allDay && _appliedPrefillShift != null) {
        _start = _start.addCalendarDays(-_appliedPrefillShift!);
        _end = _end.addCalendarDays(-_appliedPrefillShift!);
        _appliedPrefillShift = null;
      }
      if (!_allDay && !_end.isAfter(_start)) {
        _end = _start.add(const Duration(hours: 1));
      }
    });
    _notifyChanged();
  }

  String? _timeZoneError(String? value) {
    final String timeZone = value?.trim() ?? '';
    if (_allDay || timeZone.isEmpty) {
      return null;
    }
    return const CalendarIcsCodec().supportsSchedulingTimeZone(
          timeZone,
          widget.collection,
        )
        ? null
        : context.l10n.meetingTimeZoneInvalid;
  }

  void _notifyChanged() {
    widget.onChanged(_start, _end, _allDay, _recurrence, _reminders);
  }
}

class _MeetingDetailsSection extends StatelessWidget {
  const _MeetingDetailsSection({
    required this.locationController,
    required this.meetingUrlController,
    required this.conferenceController,
    required this.conferences,
    required this.descriptionController,
    required this.enabled,
    required this.groupId,
  });

  final TextEditingController locationController;
  final TextEditingController meetingUrlController;
  final TextEditingController conferenceController;
  final List<CalendarConference> conferences;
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
        if (context.designMode.isRefined ||
            conferenceController.text.isNotEmpty) ...[
          TaskTextFormField(
            controller: conferenceController,
            labelText: context.l10n.meetingConferenceLinkLabel,
            variant: AxiInputVariant.outlined,
            contentPadding: EdgeInsets.symmetric(
              horizontal: context.spacing.m,
              vertical: context.spacing.s,
            ),
            keyboardType: TextInputType.url,
            textCapitalization: TextCapitalization.none,
            enabled: enabled,
            groupId: groupId,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (value) =>
                value == null ||
                    value.trim().isEmpty ||
                    CalendarConference.parseUri(value) != null
                ? null
                : context.l10n.meetingConferenceInvalid,
          ),
          SizedBox(height: context.spacing.m),
          for (var index = 1; index < conferences.length; index++)
            Padding(
              padding: EdgeInsets.only(bottom: context.spacing.m),
              child: MeetingConferenceLink(conference: conferences[index]),
            ),
        ],
        TaskTextField(
          variant: context.designMode.isRefined
              ? AxiInputVariant.outlined
              : AxiInputVariant.ghost,
          contentPadding: EdgeInsets.symmetric(
            horizontal: context.spacing.m,
            vertical: context.spacing.s,
          ),
          controller: locationController,
          labelText: context.l10n.meetingLocationFieldLabel,
          hintText: context.designMode.isRefined
              ? null
              : context.l10n.calendarLocationHint,
          enabled: enabled,
          groupId: groupId,
        ),
        SizedBox(height: context.spacing.m),
        TaskTextField(
          variant: context.designMode.isRefined
              ? AxiInputVariant.outlined
              : AxiInputVariant.ghost,
          contentPadding: EdgeInsets.symmetric(
            horizontal: context.spacing.m,
            vertical: context.spacing.s,
          ),
          controller: meetingUrlController,
          labelText: context.designMode.isRefined
              ? context.l10n.meetingEventPageLabel
              : context.l10n.meetingUrlFieldLabel,
          hintText: context.designMode.isRefined
              ? null
              : context.l10n.calendarLinkHint,
          keyboardType: TextInputType.url,
          textCapitalization: TextCapitalization.none,
          enabled: enabled,
          groupId: groupId,
        ),
        SizedBox(height: context.spacing.m),
        TaskDescriptionField(
          variant: context.designMode.isRefined
              ? AxiInputVariant.outlined
              : AxiInputVariant.ghost,
          controller: descriptionController,
          labelText: context.l10n.meetingDescriptionFieldLabel,
          enabled: enabled,
          groupId: groupId,
        ),
      ],
    );
  }
}

class _MeetingAccountField extends StatelessWidget {
  const _MeetingAccountField({
    required this.selectedDeltaAccountId,
    required this.retainedAddress,
  });
  final int? selectedDeltaAccountId;
  final String? retainedAddress;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<MeetingBloc, MeetingState, MeetingAccount?>(
        selector: (state) => selectedDeltaAccountId == null
            ? null
            : state.accountFor(selectedDeltaAccountId!),
        builder: (context, account) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.chatMessageDetailsSendingFromLabel,
              style: context.designMode.isRefined
                  ? context.textTheme.fieldLabelSecondary
                  : context.textTheme.label,
            ),
            SizedBox(height: context.spacing.xs),
            if (account != null)
              Text(account.address, style: context.textTheme.accountLabel)
            else ...[
              if (retainedAddress != null)
                Text(retainedAddress!, style: context.textTheme.accountLabel),
              AxiErrorText(context.l10n.meetingAccountUnavailable),
            ],
          ],
        ),
      );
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
            guest.target.localizedDisplayName(context.l10n),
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
              guest.target.localizedDisplayName(context.l10n),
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

class _MeetingEditorActions extends StatelessWidget {
  const _MeetingEditorActions({
    required this.actionLabel,
    required this.loading,
    required this.enabled,
    required this.onSend,
    required this.onCancel,
  });

  final String actionLabel;
  final bool loading;
  final bool enabled;
  final VoidCallback onSend;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AxiSheetSectionDivider(),
        Align(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.sizing.dialogMaxWidth,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.spacing.m,
                vertical: context.spacing.s,
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                runSpacing: context.spacing.s,
                children: [
                  AxiButton.primary(
                    widthBehavior: AxiButtonWidth.expand,
                    loading: loading,
                    tooltip: actionLabel,
                    onPressed: enabled ? onSend : null,
                    leading: Icon(
                      LucideIcons.send,
                      size: context.sizing.menuItemIconSize,
                    ),
                    child: Text(actionLabel),
                  ),
                  AxiButton.outline(
                    onPressed: onCancel,
                    child: Text(context.l10n.commonCancel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
