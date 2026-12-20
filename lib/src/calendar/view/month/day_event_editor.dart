// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_attachment.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/day_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/calendar_export_saver.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_meta_utils.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_attachments_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_categories_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_metadata_draft_controller.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_ics_diagnostics_section.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_invitation_status_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_link_geo_fields.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_fields.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/bloc/notification_request_cubit.dart';
import 'package:material_ui/material_ui.dart';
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
    required this.reminders,
    this.description,
    this.icsMeta,
  });

  final String title;
  final DateTime startDate;
  final DateTime endDate;
  final String? description;
  final ReminderPreferences? reminders;
  final CalendarIcsMeta? icsMeta;

  DayEvent _applyTo(DayEvent existing) => existing.normalizedCopy(
    title: title,
    startDate: startDate,
    endDate: endDate,
    description: description,
    reminders: reminders,
    icsMeta: icsMeta,
    modifiedAt: DateTime.now(),
  );
}

class DayEventEditorResult {
  const DayEventEditorResult.save(DayEventDraft this.draft);

  const DayEventEditorResult.deleted() : draft = null;

  final DayEventDraft? draft;
  bool get deleted => draft == null;

  CalendarEvent? toCalendarEvent(DayEvent? existing) {
    final value = draft;
    if (value == null) {
      if (existing == null) return null;
      return CalendarEvent.dayEventDeleted(eventId: existing.id);
    }
    if (existing != null) {
      return CalendarEvent.dayEventUpdated(event: value._applyTo(existing));
    }
    return CalendarEvent.dayEventAdded(
      title: value.title,
      startDate: value.startDate,
      endDate: value.endDate,
      description: value.description,
      reminders: value.reminders,
      icsMeta: value.icsMeta,
    );
  }
}

Future<DayEventEditorResult?> showDayEventEditor<B extends BaseCalendarBloc>({
  required BuildContext context,
  required DateTime initialDate,
  DayEvent? existing,
  bool editSeries = false,
}) {
  if (existing?.recurrence?.isNone == false && !editSeries) {
    return Future<DayEventEditorResult?>.value();
  }
  final normalized = DateTime(
    initialDate.year,
    initialDate.month,
    initialDate.day,
  );
  final modalContext = context.calendarModalContext;
  final calendarBloc = context.read<B>();
  return showAdaptiveBottomSheet<DayEventEditorResult>(
    useRootNavigator: true,
    context: modalContext,
    isScrollControlled: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    dialogMaxWidth: context.sizing.dialogMaxWidth,
    surfacePadding: .zero,
    showCloseButton: false,
    builder: (BuildContext _) {
      return BlocProvider<B>.value(
        value: calendarBloc,
        child: _DayEventEditorForm<B>(
          initialDate: normalized,
          existing: existing,
          editSeries: editSeries,
        ),
      );
    },
  );
}

class _DayEventEditorForm<B extends BaseCalendarBloc> extends StatefulWidget {
  const _DayEventEditorForm({
    required this.initialDate,
    required this.editSeries,
    this.existing,
  });

  final DateTime initialDate;
  final DayEvent? existing;
  final bool editSeries;

  @override
  State<_DayEventEditorForm<B>> createState() => _DayEventEditorFormState<B>();
}

class _DayEventEditorFormState<B extends BaseCalendarBloc>
    extends State<_DayEventEditorForm<B>> {
  final GlobalKey<ShadFormState> _formKey = GlobalKey<ShadFormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  final FocusNode _titleFocusNode = FocusNode();
  late DateTime _startDate;
  late DateTime _endDate;
  ReminderPreferences? _draftReminders;
  bool _exporting = false;
  CalendarIcsStatus? _status;
  CalendarTransparency? _transparency;
  late final CalendarMetadataDraftController _metadata;
  List<CalendarAttachment> _attachments = _emptyAttachments;
  List<CalendarAlarm>? _draftAlarms;

  @override
  void initState() {
    super.initState();
    _startDate = widget.existing?.normalizedStart ?? widget.initialDate;
    _endDate = widget.existing?.normalizedEnd ?? widget.initialDate;
    if (widget.existing == null) {
      _draftReminders = ReminderPreferences.defaults();
      _draftAlarms = const [];
    }
    _status = widget.existing?.icsMeta?.status;
    _transparency = widget.existing?.icsMeta?.transparency;
    _metadata = CalendarMetadataDraftController(
      categories: widget.existing?.icsMeta?.categories ?? _emptyCategories,
      url: widget.existing?.icsMeta?.url,
      geo: widget.existing?.icsMeta?.geo,
    );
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
    _metadata.dispose();
    _titleFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isEditing = widget.existing != null;
    final icsMeta = widget.existing?.icsMeta;
    final rawProperties = icsMeta?.rawProperties ?? _emptyRawProperties;
    final sequence = icsMeta?.sequence;
    final showInvitationStatus = hasInvitationStatusData(
      method: null,
      sequence: sequence,
      rawProperties: rawProperties,
    );
    final showDiagnostics = hasIcsDiagnosticsData(icsMeta);
    final Widget actions = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _titleController,
      builder: (context, value, _) {
        final canSubmit = value.text.trim().isNotEmpty;
        final saveButton = TaskPrimaryButton(
          label: widget.editSeries
              ? l10n.calendarDayEventSaveSeries
              : (isEditing ? l10n.commonSave : l10n.commonAdd),
          onPressed: canSubmit ? _submit : null,
        );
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
            if (isEditing) const Spacer(),
            AxiModalDismissRegion(
              child: TaskSecondaryButton(
                label: context.l10n.commonCancel,
                onPressed: () => closeSheetWithKeyboardDismiss(
                  context,
                  () => Navigator.of(context).pop(),
                ),
              ),
            ),
            saveButton,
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
            onClose: () => Navigator.of(context).pop(),
            actions: [
              if (isEditing)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _titleController,
                  builder: (context, value, _) => AxiIconButton.ghost(
                    iconData: Icons.file_download_outlined,
                    semanticLabel: context.l10n.calendarExportFormatIcsTitle,
                    tooltip: context.l10n.calendarExportFormatIcsTitle,
                    onPressed: value.text.trim().isNotEmpty && !_exporting
                        ? _exportIcs
                        : null,
                  ),
                ),
            ],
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
            AxiSheetSection(
              child: Column(
                crossAxisAlignment: .stretch,
                children: [
                  TaskTitleField(
                    controller: _titleController,
                    autofocus: false,
                    labelText: l10n.commonTitle,
                    hintText: context.l10n.calendarDayEventHint,
                    focusNode: _titleFocusNode,
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? context.l10n.calendarErrorTitleEmptyFriendly
                        : null,
                    autovalidateMode: .disabled,
                  ),
                  SizedBox(height: context.spacing.m),
                  TaskDescriptionField(
                    controller: _descriptionController,
                    labelText: l10n.calendarOptionalDetails,
                    minLines: 3,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
            AxiSheetSection(
              child: Column(
                crossAxisAlignment: .stretch,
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
                      onPermissionRequested: () => context
                          .read<NotificationRequestCubit>()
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
              child: CalendarCategoriesField(controller: _metadata),
            ),
            AxiSheetSection(
              child: CalendarLinkGeoFields(controller: _metadata),
            ),
            if (showInvitationStatus)
              AxiSheetSection(
                child: CalendarInvitationStatusField(
                  method: null,
                  sequence: sequence,
                  rawProperties: rawProperties,
                ),
              ),
            if (icsMeta != null &&
                (icsMeta.organizer != null || icsMeta.attendees.isNotEmpty))
              AxiSheetSection(
                child: CalendarImportedParticipants(
                  organizer: icsMeta.organizer,
                  attendees: icsMeta.attendees,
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

  DayEventDraft _currentDraft() {
    final title = _titleController.text.trim();
    final normalizedStart = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
    );
    final normalizedEnd = DateTime(_endDate.year, _endDate.month, _endDate.day);
    final metadata = _metadata.applyTo(widget.existing?.icsMeta);
    final mergedAlarms = _draftReminders?.mergeWithAdvancedAlarms(
      _draftAlarms!,
    );
    final alarms = mergedAlarms == null
        ? null
        : resolveAlarmOverride(
            base: widget.existing?.icsMeta,
            alarms: mergedAlarms,
          );
    final icsMeta = applyIcsMetaOverrides(
      base: metadata,
      status: _status,
      transparency: _transparency,
      url: metadata?.url,
      geo: metadata?.geo,
      organizer: metadata?.organizer,
      alarms: alarms,
    );
    final description = _descriptionController.text.trim();
    return DayEventDraft(
      title: title,
      description: description.isEmpty ? null : description,
      startDate: normalizedStart,
      endDate: normalizedEnd,
      reminders: _draftReminders?.normalized(),
      icsMeta: icsMeta,
    );
  }

  bool _validate() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      _titleFocusNode.requestFocus();
      return false;
    }
    return _metadata.validate();
  }

  void _submit() {
    if (!_validate()) return;
    final draft = _currentDraft();
    Navigator.of(context).pop(DayEventEditorResult.save(draft));
  }

  Future<void> _exportIcs() async {
    final existing = widget.existing;
    if (existing == null || !_validate()) return;
    final l10n = context.l10n;
    setState(() => _exporting = true);
    try {
      final export = context.read<B>().exportDayEventIcs;
      final draft = _currentDraft();
      final event = context.read<B>().dayEventForAction(
        draft._applyTo(existing),
        isNew: false,
      );
      await saveCalendarExport(
        context: context,
        prepare: () => export(event: event, isNew: false),
        fileNamePrefix: 'calendar_event',
      );
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        calendarExportFailureMessage(error, l10n),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
