// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_attachment.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/interop/calendar_export_saver.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_meta_utils.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_attachments_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_categories_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_ics_diagnostics_section.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_invitation_status_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_link_geo_fields.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_editor_page.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/bloc/notification_request_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const List<String> _emptyCategories = <String>[];
const List<CalendarAttachment> _emptyAttachments = <CalendarAttachment>[];
const List<CalendarRawProperty> _emptyRawProperties = <CalendarRawProperty>[];

class DayEventDraft {
  const DayEventDraft({
    required this.title,
    required this.startDate,
    required this.endDate,
    this.description,
    required this.reminders,
    this.icsMeta,
  });

  final String title;
  final DateTime startDate;
  final DateTime endDate;
  final String? description;
  final ReminderPreferences? reminders;
  final CalendarIcsMeta? icsMeta;
}

class DayEventEditorResult {
  const DayEventEditorResult.save(this.draft) : deleted = false;

  const DayEventEditorResult.deleted() : draft = null, deleted = true;

  final DayEventDraft? draft;
  final bool deleted;
}

Future<DayEventEditorResult?> showDayEventEditor<B extends BaseCalendarBloc>({
  required BuildContext context,
  required DateTime initialDate,
  DayEvent? existing,
  CalendarState? calendarState,
  bool meetingSchedulingEnabled = false,
  bool editSeries = false,
}) {
  if (existing != null &&
      existing.recurrence != null &&
      !existing.recurrence!.isNone &&
      !editSeries) {
    return Future<DayEventEditorResult?>.value();
  }
  final DateTime normalized = DateTime(
    initialDate.year,
    initialDate.month,
    initialDate.day,
  );
  final BuildContext modalContext = context.calendarModalContext;
  final locate = context.read;
  return showAdaptiveBottomSheet<DayEventEditorResult>(
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    dialogMaxWidth: context.sizing.dialogMaxWidth,
    surfacePadding: EdgeInsets.zero,
    showCloseButton: false,
    builder: (BuildContext sheetContext) {
      return BlocProvider<B>.value(
        value: locate<B>(),
        child: _DayEventEditorForm<B>(
          initialDate: normalized,
          existing: existing,
          editSeries: editSeries,
          meetingSchedulingEnabled: meetingSchedulingEnabled,
          calendarCollection: calendarState?.model.collection,
          locate: locate,
        ),
      );
    },
  );
}

class _DayEventEditorForm<B extends BaseCalendarBloc> extends StatefulWidget {
  const _DayEventEditorForm({
    required this.initialDate,
    required this.locate,
    required this.meetingSchedulingEnabled,
    required this.calendarCollection,
    required this.editSeries,
    this.existing,
  });

  final DateTime initialDate;
  final DayEvent? existing;
  final bool meetingSchedulingEnabled;
  final bool editSeries;
  final CalendarCollection? calendarCollection;
  final T Function<T>() locate;

  @override
  State<_DayEventEditorForm<B>> createState() => _DayEventEditorFormState<B>();
}

class _DayEventEditorFormState<B extends BaseCalendarBloc>
    extends State<_DayEventEditorForm<B>> {
  final GlobalKey<ShadFormState> _formKey = GlobalKey<ShadFormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  final FocusNode _titleFocusNode = FocusNode();
  late final DayEvent _eventIdentity;
  late DateTime _startDate;
  late DateTime _endDate;
  ReminderPreferences? _draftReminders;
  bool _exporting = false;
  CalendarIcsStatus? _status;
  CalendarTransparency? _transparency;
  List<String> _categories = _emptyCategories;
  String? _url;
  CalendarGeo? _geo;
  List<CalendarAttachment> _attachments = _emptyAttachments;
  List<CalendarAlarm>? _draftAlarms;

  @override
  void initState() {
    super.initState();
    _startDate = widget.existing?.normalizedStart ?? widget.initialDate;
    _endDate = widget.existing?.normalizedEnd ?? widget.initialDate;
    _eventIdentity =
        widget.existing ??
        DayEvent.create(title: '', startDate: _startDate, endDate: _endDate);
    if (widget.existing == null) {
      _draftReminders = ReminderPreferences.defaults();
      _draftAlarms = const [];
    }
    _status = widget.existing?.icsMeta?.status;
    _transparency = widget.existing?.icsMeta?.transparency;
    _categories = List<String>.from(
      widget.existing?.icsMeta?.categories ?? _emptyCategories,
    );
    _url = widget.existing?.icsMeta?.url;
    _geo = widget.existing?.icsMeta?.geo;
    _attachments = List<CalendarAttachment>.from(
      widget.existing?.icsMeta?.attachments ?? _emptyAttachments,
    );
    _titleController = TextEditingController(text: widget.existing?.title);
    _descriptionController = TextEditingController(
      text: widget.existing?.description,
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _titleFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bool isEditing = widget.existing != null;
    final colors = context.colorScheme;
    final CalendarIcsMeta? icsMeta = widget.existing?.icsMeta;
    final List<CalendarRawProperty> rawProperties =
        icsMeta?.rawProperties ?? _emptyRawProperties;
    final int? sequence = icsMeta?.sequence;
    final bool showInvitationStatus = hasInvitationStatusData(
      method: null,
      sequence: sequence,
      rawProperties: rawProperties,
    );
    final bool showImportedParticipants =
        icsMeta?.organizer != null || icsMeta?.attendees.isNotEmpty == true;
    final bool showDiagnostics = hasIcsDiagnosticsData(icsMeta);
    final Widget actions = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _titleController,
      builder: (context, value, _) {
        final bool canSubmit = value.text.trim().isNotEmpty;
        return AxiSheetActions(
          gap: context.spacing.s,
          children: [
            if (isEditing)
              TaskDestructiveButton(
                label: widget.editSeries
                    ? l10n.calendarDayEventDeleteSeries
                    : l10n.commonDelete,
                icon: Icons.delete_outline,
                onPressed: () => Navigator.of(
                  context,
                ).pop(const DayEventEditorResult.deleted()),
              ),
            TaskSecondaryButton(
              label: context.l10n.calendarExportFormatIcsTitle,
              icon: Icons.file_download_outlined,
              onPressed: canSubmit && !_exporting ? _exportIcs : null,
            ),
            TaskSecondaryButton(
              label: context.l10n.commonCancel,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            TaskPrimaryButton(
              label: widget.editSeries
                  ? l10n.calendarDayEventSaveSeries
                  : (isEditing ? l10n.commonSave : l10n.commonAdd),
              onPressed: canSubmit ? _submit : null,
            ),
          ],
        );
      },
    );

    return SafeArea(
      top: false,
      bottom: false,
      child: ShadForm(
        key: _formKey,
        autovalidateMode: ShadAutovalidateMode.disabled,
        fieldIdSeparator: null,
        child: AxiSheetScaffold.sections(
          header: AxiSheetHeader(
            title: Text(
              widget.editSeries
                  ? l10n.calendarDayEventEditSeries
                  : isEditing
                  ? l10n.calendarEditDayEventTitle
                  : l10n.calendarNewDayEventTitle,
            ),
            onClose: () => Navigator.of(context).maybePop(),
          ),
          footer: actions,
          sections: [
            if (widget.editSeries)
              AxiSheetSection(
                child: Text(
                  l10n.calendarDayEventSeriesScope,
                  style: context.textTheme.p,
                ),
              ),
            if (widget.meetingSchedulingEnabled)
              AxiSheetSection(
                child: TaskMeetingTypeChoice(
                  value: CalendarComposerItemType.task,
                  onChanged: (value) {
                    if (value != CalendarComposerItemType.meeting) {
                      return;
                    }
                    showMeetingEditorPage(
                      context,
                      seed: MeetingEditorSeed.fromDayEvent(
                        event: _currentEvent(),
                        collection: widget.calendarCollection,
                      ),
                      onSent: () => Navigator.of(context).maybePop(),
                      locate: widget.locate,
                    );
                  },
                ),
              ),
            AxiSheetSection(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TaskTitleField(
                    controller: _titleController,
                    autofocus: false,
                    labelText: l10n.commonTitle,
                    hintText: context.l10n.calendarDayEventHint,
                    focusNode: _titleFocusNode,
                    onChanged: _handleTitleChanged,
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? context.l10n.calendarErrorTitleEmptyFriendly
                        : null,
                    autovalidateMode: AutovalidateMode.disabled,
                  ),
                  SizedBox(height: context.spacing.m),
                  TaskDescriptionField(
                    controller: _descriptionController,
                    hintText: context.l10n.calendarOptionalDetails,
                    minLines: 3,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
            AxiSheetSection(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TaskSectionHeader(title: context.l10n.calendarDates),
                  SizedBox(height: context.spacing.s),
                  ScheduleRangeFields(
                    start: _startDate,
                    end: _endDate,
                    showTimeSelectors: false,
                    onStartChanged: (DateTime? date) {
                      if (date == null) {
                        return;
                      }
                      setState(() {
                        _startDate = date;
                        if (_endDate.isBefore(date)) {
                          _endDate = date;
                        }
                      });
                    },
                    onEndChanged: (DateTime? date) {
                      if (date == null) {
                        return;
                      }
                      setState(() {
                        _endDate = date.isBefore(_startDate)
                            ? _startDate
                            : date;
                      });
                    },
                  ),
                ],
              ),
            ),
            AxiSheetSection(
              child: widget.existing != null
                  ? CalendarItemReminderField<B>(
                      kind: ReminderKind.dayEvent,
                      itemId: widget.existing!.id,
                      start: _startDate,
                      deadline: null,
                    )
                  : ReminderPreferencesField(
                      value: _draftReminders!,
                      onPermissionRequested: () => widget
                          .locate<NotificationRequestCubit>()
                          .requestReminderPermissions(),
                      onChanged: (next, alarms) {
                        setState(() {
                          _draftReminders = next;
                          _draftAlarms = alarms;
                        });
                      },
                      advancedAlarms: _draftAlarms,
                      referenceStart: _startDate,
                      deadlineAvailable: false,
                      title: l10n.calendarReminderLabel,
                      anchor: ReminderAnchor.start,
                    ),
            ),
            AxiSheetSection(
              child: CalendarCategoriesField(
                categories: _categories,
                onChanged: (value) => setState(() => _categories = value),
                surfaceColor: colors.background,
              ),
            ),
            AxiSheetSection(
              child: CalendarLinkGeoFields(
                url: _url,
                geo: _geo,
                onUrlChanged: (value) => setState(() => _url = value),
                onGeoChanged: (value) => setState(() => _geo = value),
              ),
            ),
            if (showInvitationStatus || showImportedParticipants)
              AxiSheetSection(
                child: CalendarInvitationStatusField(
                  method: null,
                  sequence: sequence,
                  rawProperties: rawProperties,
                  organizer: icsMeta?.organizer,
                  attendees: icsMeta?.attendees ?? const [],
                ),
              ),
            if (_attachments.isNotEmpty)
              AxiSheetSection(
                child: CalendarAttachmentsField(attachments: _attachments),
              ),
            if (showDiagnostics)
              AxiSheetSection(
                child: CalendarIcsDiagnosticsSection(icsMeta: icsMeta),
              ),
          ],
        ),
      ),
    );
  }

  void _handleTitleChanged(String value) {}

  DayEventDraft _currentDraft() {
    final String title = _titleController.text.trim();
    final DateTime normalizedStart = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
    );
    final DateTime normalizedEnd = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
    );
    final List<String>? categories = resolveCategoryOverride(
      base: widget.existing?.icsMeta,
      categories: _categories,
    );
    final List<CalendarAlarm>? mergedAlarms = _draftReminders
        ?.mergeWithAdvancedAlarms(_draftAlarms!);
    final List<CalendarAlarm>? alarms = mergedAlarms == null
        ? null
        : resolveAlarmOverride(
            base: widget.existing?.icsMeta,
            alarms: mergedAlarms,
          );
    final CalendarIcsMeta? icsMeta = applyIcsMetaOverrides(
      base: widget.existing?.icsMeta,
      status: _status,
      transparency: _transparency,
      categories: categories,
      url: _url,
      geo: _geo,
      organizer: widget.existing?.icsMeta?.organizer,
      alarms: alarms,
    );
    return DayEventDraft(
      title: title,
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      startDate: normalizedStart,
      endDate: normalizedEnd,
      reminders: _draftReminders?.normalized(),
      icsMeta: icsMeta,
    );
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      _titleFocusNode.requestFocus();
      return;
    }
    final DayEventDraft draft = _currentDraft();
    Navigator.of(context).pop(DayEventEditorResult.save(draft));
  }

  DayEvent _currentEvent() {
    final draft = _currentDraft();
    return context.read<B>().dayEventForAction(
      _eventIdentity.normalizedCopy(
        title: draft.title,
        startDate: draft.startDate,
        endDate: draft.endDate,
        description: draft.description,
        reminders: draft.reminders,
        icsMeta: draft.icsMeta,
        modifiedAt: DateTime.now(),
      ),
      isNew: widget.existing == null,
    );
  }

  Future<void> _exportIcs() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      _titleFocusNode.requestFocus();
      return;
    }
    final l10n = context.l10n;
    setState(() => _exporting = true);
    try {
      final file = await context.read<B>().exportDayEventIcs(
        event: _currentEvent(),
        isNew: widget.existing == null,
      );
      if (!mounted) return;
      final savePath = await saveCalendarExport(file: file);
      if (savePath == null || savePath.trim().isEmpty) return;
      if (!mounted) return;
      FeedbackSystem.showSuccess(context, l10n.calendarExportReady);
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(context, l10n.calendarExportFailed('$error'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
