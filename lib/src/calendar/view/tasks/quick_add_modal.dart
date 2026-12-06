// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_time_zone_field.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_meta_utils.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/tasks/location_autocomplete.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/tasks/task_title_validation.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_draft_controller.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/view/tasks/task_field_character_hint.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_categories_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_link_geo_fields.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/sidebar/critical_path_panel.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';

enum QuickAddModalSurface { dialog, bottomSheet }

class QuickAddModal extends StatefulWidget {
  final DateTime? prefilledDateTime;
  final DateTime? prefilledInstant;
  final CalendarDisplayTimeZone displayTimeZone;
  final String? prefilledText;
  final VoidCallback? onDismiss;
  final Future<CalendarTaskCreationResult> Function(
    CalendarTask task,
    List<String> queuedCriticalPathIds,
  )
  onTaskAdded;
  final QuickAddModalSurface surface;
  final LocationAutocompleteHelper locationHelper;
  final String? initialValidationMessage;
  final bool hasCalendarBloc;

  const QuickAddModal({
    super.key,
    this.prefilledDateTime,
    this.prefilledInstant,
    this.displayTimeZone = const CalendarDisplayTimeZone.device(),
    this.prefilledText,
    this.onDismiss,
    required this.onTaskAdded,
    this.surface = QuickAddModalSurface.dialog,
    required this.locationHelper,
    this.initialValidationMessage,
    this.hasCalendarBloc = false,
  });

  @override
  State<QuickAddModal> createState() => _QuickAddModalState();
}

class _QuickAddModalState extends State<QuickAddModal> {
  final _taskNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  late final TaskChecklistController _checklistController;
  final _taskNameFocusNode = FocusNode();
  final List<String> _queuedCriticalPathIds = <String>[];
  final GlobalKey<ShadFormState> _formKey = GlobalKey<ShadFormState>();
  String? _initialTitleValidationMessage;

  late final TaskDraftController _formController;
  String? _formError;
  Future<CalendarTaskCreationResult>? _submission;
  bool _awaitingCriticalPathCreate = false;

  @override
  void initState() {
    super.initState();
    _initialTitleValidationMessage = widget.initialValidationMessage;
    _checklistController = TaskChecklistController();

    final prefilled = widget.prefilledDateTime;
    final instant = widget.prefilledInstant;
    final endInstant = instant?.add(calendarDefaultTaskDuration);
    _formController = TaskDraftController(
      initialStart: prefilled,
      initialEnd: endInstant == null
          ? prefilled?.add(calendarDefaultTaskDuration)
          : _inputClock(endInstant),
    );
    final seededText = widget.prefilledText?.trim();
    if (seededText != null && seededText.isNotEmpty) {
      _taskNameController.value = TextEditingValue(
        text: seededText,
        selection: TextSelection.collapsed(offset: seededText.length),
      );
      _initialTitleValidationMessage = null;
    }
  }

  @override
  void dispose() {
    _taskNameController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _checklistController.dispose();
    _taskNameFocusNode.dispose();
    _formController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _submission == null,
      child: CalendarDateInputClock(
        timeZone: widget.displayTimeZone,
        child: _QuickAddModalShell(
          formKey: _formKey,
          hasCalendarBloc: widget.hasCalendarBloc,
          onCalendarStateChanged: _handleCalendarStateChanged,
          contentBuilder: (context, state) => _QuickAddModalContent(
            isSheet: widget.surface == QuickAddModalSurface.bottomSheet,
            formController: _formController,
            isSubmitting: _submission != null,
            taskNameController: _taskNameController,
            descriptionController: _descriptionController,
            locationController: _locationController,
            checklistController: _checklistController,
            taskNameFocusNode: _taskNameFocusNode,
            locationHelper: widget.locationHelper,
            onTaskNameChanged: _handleTaskNameChanged,
            onTaskSubmit: _submitTask,
            onClose: _requestDismiss,
            onCancel: _requestDismiss,
            onStartChanged: _onUserStartChanged,
            onEndChanged: _onUserEndChanged,
            onScheduleCleared: _onUserScheduleCleared,
            onDeadlineChanged: _onUserDeadlineChanged,
            onRecurrenceChanged: _onUserRecurrenceChanged,
            onImportantChanged: _onUserImportantChanged,
            onUrgentChanged: _onUserUrgentChanged,
            onRemindersChanged: _onRemindersChanged,
            onReminderPermissionsRequested: _requestReminderPermissions,
            fallbackDate: widget.prefilledDateTime,
            onAddToCriticalPath: _queueCriticalPathForDraft,
            queuedPaths: _queuedPaths(state),
            onRemoveQueuedPath: _removeQueuedCriticalPath,
            hasCalendarBloc: widget.hasCalendarBloc,
            formError: _formError,
            titleValidator: _validateTaskTitle,
            titleAutovalidateMode: _titleAutovalidateMode,
          ),
        ),
      ),
    );
  }

  AutovalidateMode get _titleAutovalidateMode => AutovalidateMode.disabled;

  String? _validateTaskTitle(String? raw) {
    return _initialTitleValidationMessage ??
        TaskTitleValidation.validate(raw ?? '', context.l10n);
  }

  void _clearInitialValidationMessage() {
    if (_initialTitleValidationMessage == null) {
      return;
    }
    setState(() {
      _initialTitleValidationMessage = null;
    });
  }

  void _handleTaskNameChanged(String value) {
    _setFormError(null);
    _clearInitialValidationMessage();
  }

  void _onUserStartChanged(DateTime? value) {
    if (_submission != null) return;
    _formController.updateStart(value);
  }

  void _onUserEndChanged(DateTime? value) {
    if (_submission != null) return;
    _formController.updateEnd(value);
  }

  void _onUserScheduleCleared() {
    if (_submission != null) return;
    _formController.clearSchedule();
  }

  void _onUserDeadlineChanged(DateTime? value) {
    if (_submission != null) return;
    _formController.setDeadline(value);
  }

  void _onUserRecurrenceChanged(RecurrenceFormValue value) {
    if (_submission != null) return;
    _formController.setRecurrence(value);
  }

  void _onUserImportantChanged(bool value) {
    if (_submission != null) return;
    _formController.setImportant(value);
  }

  void _onUserUrgentChanged(bool value) {
    if (_submission != null) return;
    _formController.setUrgent(value);
  }

  void _onRemindersChanged(
    ReminderPreferences value,
    List<CalendarAlarm> alarms,
  ) {
    if (_submission != null) return;
    _formController.setReminders(value, alarms: alarms);
  }

  void _requestReminderPermissions() {
    if (_submission != null) return;
    if (widget.hasCalendarBloc) {
      context.read<BaseCalendarBloc>().add(
        const CalendarEvent.reminderPermissionsRequested(),
      );
    }
  }

  List<CalendarCriticalPath> _queuedPaths(CalendarState? state) {
    if (state == null) {
      return const [];
    }
    return _queuedCriticalPathIds
        .map((id) => state.model.criticalPaths[id])
        .whereType<CalendarCriticalPath>()
        .toList();
  }

  void _addQueuedCriticalPath(String pathId) {
    if (_submission != null) return;
    if (_queuedCriticalPathIds.contains(pathId)) {
      return;
    }
    setState(() {
      _queuedCriticalPathIds.add(pathId);
    });
  }

  void _removeQueuedCriticalPath(String pathId) {
    if (_submission != null) return;
    if (!_queuedCriticalPathIds.contains(pathId)) {
      return;
    }
    setState(() {
      _queuedCriticalPathIds.removeWhere((id) => id == pathId);
    });
  }

  void _handleCalendarStateChanged(BuildContext context, CalendarState state) {
    final l10n = context.l10n;
    if (!state.isCriticalPathMutating) {
      if (_awaitingCriticalPathCreate) {
        _awaitingCriticalPathCreate = false;
        final String? createdPathId = state.criticalPathMutationError == null
            ? state.lastCreatedCriticalPathId
            : null;
        if (createdPathId != null) {
          _addQueuedCriticalPath(createdPathId);
        } else if (state.criticalPathMutationError != null) {
          _setFormError(l10n.calendarCriticalPathCreateFailed);
        }
        return;
      }
    }
  }

  Future<void> _queueCriticalPathForDraft() async {
    if (_submission != null) return;
    _setFormError(null);
    if (!widget.hasCalendarBloc) {
      _setFormError(context.l10n.calendarCriticalPathUnavailable);
      return;
    }
    final List<CalendarCriticalPath> paths = context
        .read<BaseCalendarBloc>()
        .state
        .model
        .criticalPaths
        .values
        .toList(growable: false);
    await showCriticalPathPicker(
      context: context,
      paths: paths,
      bloc: context.read<BaseCalendarBloc>(),
      stayOpen: true,
      onPathSelected: (pickerContext, path) async {
        _addQueuedCriticalPath(path.id);
        return pickerContext.l10n.calendarCriticalPathQueuedAdd(path.name);
      },
      onCreateNewPath: (pickerContext) async {
        final String? name = await promptCriticalPathName(
          context: pickerContext,
          title: pickerContext.l10n.calendarCriticalPathsNew,
        );
        if (!mounted || !pickerContext.mounted || name == null) {
          return null;
        }
        _awaitingCriticalPathCreate = true;
        context.read<BaseCalendarBloc>().add(
          CalendarEvent.criticalPathCreated(name: name),
        );
        return null;
      },
    );
  }

  DateTime _inputClock(DateTime instant) {
    final zone = widget.displayTimeZone;
    final display = zone.display(instant);
    return zone.followsDevice ? display : display.copyWith(isUtc: true);
  }

  DateTime? _resolveInput(DateTime? value, {DateTime? initialInstant}) {
    if (value == null) return null;
    if (initialInstant != null && value == _inputClock(initialInstant)) {
      return initialInstant.toUtc();
    }
    return widget.displayTimeZone.resolveSlot(value)?.toUtc();
  }

  Future<void> _submitTask() async {
    if (_submission != null) return;
    _setFormError(null);
    _checklistController.commitPendingEntry();
    final bool isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      _taskNameFocusNode.requestFocus();
      return;
    }

    if (!_formController.metadata.validate()) return;
    if (!_formController.recurrenceInputsValid) return;

    final List<String> queuedPathIds = List<String>.from(
      _queuedCriticalPathIds,
    );
    final bool hasQueuedPaths = queuedPathIds.isNotEmpty;
    if (hasQueuedPaths && !widget.hasCalendarBloc) {
      _setFormError(context.l10n.calendarCriticalPathUnavailable);
      return;
    }

    final taskName = _taskNameController.text.trim();
    final taskTitle = taskName;
    final description = _descriptionController.text.trim();
    final scheduledTime = _formController.startTime;
    final recurrence = scheduledTime != null
        ? _formController.buildRecurrence(
            recurrenceTimeZone: widget.displayTimeZone.id,
          )
        : null;

    final instant = widget.prefilledInstant;
    final start = _resolveInput(scheduledTime, initialInstant: instant);
    final end = _resolveInput(
      _formController.endTime,
      initialInstant: instant?.add(calendarDefaultTaskDuration),
    );
    final deadline = _resolveInput(_formController.deadline);
    if ((scheduledTime != null && start == null) ||
        (_formController.endTime != null && end == null) ||
        (_formController.deadline != null && deadline == null) ||
        (start != null && end != null && !end.isAfter(start))) {
      _setFormError(context.l10n.calendarTimeZoneInvalidSlot);
      return;
    }
    final duration = start == null
        ? null
        : end?.difference(start) ?? calendarDefaultTaskDuration;
    final List<String>? categories = resolveCategoryOverride(
      base: null,
      categories: _formController.categories,
    );
    final List<CalendarAlarm> mergedAlarms = _formController.reminders
        .mergeWithAdvancedAlarms(_formController.advancedAlarms);
    final List<CalendarAlarm>? alarms = resolveAlarmOverride(
      base: null,
      alarms: mergedAlarms,
    );
    final CalendarIcsMeta? icsMeta = applyIcsMetaOverrides(
      base: null,
      status: _formController.status,
      transparency: _formController.transparency,
      categories: categories,
      url: _formController.url,
      geo: _formController.geo,
      alarms: alarms,
    );

    final task = CalendarTask(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: taskTitle,
      description: description.isNotEmpty ? description : null,
      scheduledTime: start,
      endDate: end ?? start?.add(duration!),
      duration: duration,
      priority: _formController.selectedPriority,
      isCompleted: false,
      createdAt: DateTime.now(),
      modifiedAt: DateTime.now(),
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      deadline: deadline,
      recurrence: recurrence,
      startHour: null,
      checklist: _checklistController.items.toList(),
      reminders: _formController.reminders.normalized(),
      icsMeta: icsMeta,
    );

    final dismiss = _captureDismiss();
    final submission = Completer<CalendarTaskCreationResult>();
    setState(() {
      _submission = submission.future;
    });
    try {
      String? sourceZone = widget.displayTimeZone.id;
      if (task.hasRecurrenceData &&
          scheduledTime != null &&
          sourceZone == null) {
        sourceZone = await resolveCalendarDeviceTimeZone(
          context,
          wallTime: scheduledTime,
        );
        if (!mounted || sourceZone == null) return;
      }
      final recurringTask = const CalendarIcsCodec().withNewTaskSchedule(
        task.hasRecurrenceData && sourceZone != widget.displayTimeZone.id
            ? task.copyWith(
                recurrence: _formController.buildRecurrence(
                  start: scheduledTime,
                  recurrenceTimeZone: sourceZone,
                ),
              )
            : task,
        recurrenceTimeZone: sourceZone,
      );
      submission.complete(widget.onTaskAdded(recurringTask, queuedPathIds));
      final result = await submission.future;
      if (!mounted) return;
      switch (result) {
        case CalendarTaskCreationRejected(:final error):
          _setFormError(error.resolve(context.l10n));
        case CalendarTaskCreationAccepted(:final criticalPathWarning):
          if (criticalPathWarning) {
            FeedbackSystem.showError(
              context,
              context.l10n.calendarCriticalPathAddAfterSaveFailed,
            );
          }
          dismiss();
      }
    } finally {
      if (mounted) setState(() => _submission = null);
    }
  }

  void _dismissModal() {
    if (!mounted) return;
    _captureDismiss()();
  }

  VoidCallback _captureDismiss() {
    final onDismiss = widget.onDismiss;
    if (onDismiss != null) return onDismiss;
    final navigator = Navigator.maybeOf(context);
    final route = ModalRoute.of(context);
    return () {
      if (navigator == null ||
          !navigator.mounted ||
          route is! PopupRoute<dynamic> ||
          !route.isActive) {
        return;
      }
      if (route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
    };
  }

  void _requestDismiss() {
    if (widget.surface == QuickAddModalSurface.bottomSheet) {
      closeSheetWithKeyboardDismiss(context, widget.onDismiss ?? () {});
      return;
    }
    _dismissModal();
  }

  void _setFormError(String? message) {
    if (_formError == message) {
      return;
    }
    setState(() {
      _formError = message;
    });
  }
}

class _QuickAddModalShell extends StatelessWidget {
  const _QuickAddModalShell({
    required this.formKey,
    required this.hasCalendarBloc,
    required this.onCalendarStateChanged,
    required this.contentBuilder,
  });

  final GlobalKey<ShadFormState> formKey;
  final bool hasCalendarBloc;
  final void Function(BuildContext context, CalendarState state)
  onCalendarStateChanged;
  final Widget Function(BuildContext context, CalendarState? state)
  contentBuilder;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: ShadForm(
        key: formKey,
        autovalidateMode: ShadAutovalidateMode.disabled,
        fieldIdSeparator: null,
        child: !hasCalendarBloc
            ? contentBuilder(context, null)
            : BlocConsumer<BaseCalendarBloc, CalendarState>(
                listenWhen: (previous, current) =>
                    previous.isCriticalPathMutating !=
                    current.isCriticalPathMutating,
                listener: onCalendarStateChanged,
                builder: (context, state) => contentBuilder(context, state),
              ),
      ),
    );
  }
}

class _QuickAddModalContent extends StatelessWidget {
  const _QuickAddModalContent({
    required this.isSheet,
    required this.formController,
    required this.isSubmitting,
    required this.taskNameController,
    required this.descriptionController,
    required this.locationController,
    required this.checklistController,
    required this.taskNameFocusNode,
    required this.locationHelper,
    required this.onTaskNameChanged,
    required this.onTaskSubmit,
    required this.onClose,
    required this.onCancel,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onScheduleCleared,
    required this.onDeadlineChanged,
    required this.onRecurrenceChanged,
    required this.onImportantChanged,
    required this.onUrgentChanged,
    required this.onRemindersChanged,
    required this.onReminderPermissionsRequested,
    required this.fallbackDate,
    required this.onAddToCriticalPath,
    required this.queuedPaths,
    required this.onRemoveQueuedPath,
    required this.hasCalendarBloc,
    required this.formError,
    required this.titleValidator,
    required this.titleAutovalidateMode,
  });

  final bool isSheet;
  final TaskDraftController formController;
  final bool isSubmitting;
  final TextEditingController taskNameController;
  final TextEditingController descriptionController;
  final TextEditingController locationController;
  final TaskChecklistController checklistController;
  final FocusNode taskNameFocusNode;
  final LocationAutocompleteHelper locationHelper;
  final ValueChanged<String> onTaskNameChanged;
  final VoidCallback onTaskSubmit;
  final VoidCallback onClose;
  final VoidCallback onCancel;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onScheduleCleared;
  final ValueChanged<DateTime?> onDeadlineChanged;
  final ValueChanged<RecurrenceFormValue> onRecurrenceChanged;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;
  final void Function(ReminderPreferences, List<CalendarAlarm>)
  onRemindersChanged;
  final VoidCallback onReminderPermissionsRequested;
  final DateTime? fallbackDate;
  final Future<void> Function() onAddToCriticalPath;
  final List<CalendarCriticalPath> queuedPaths;
  final ValueChanged<String> onRemoveQueuedPath;
  final bool hasCalendarBloc;
  final String? formError;
  final FormFieldValidator<String> titleValidator;
  final AutovalidateMode titleAutovalidateMode;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final Widget header = AxiSheetHeader(
      title: Text(context.l10n.calendarAddTaskTitle),
      onClose: isSubmitting ? null : onClose,
    );
    final Widget actions = ValueListenableBuilder<TextEditingValue>(
      valueListenable: taskNameController,
      builder: (context, value, _) {
        final bool canSubmit = titleValidator(value.text) == null;
        return _QuickAddActions(
          isSubmitting: isSubmitting,
          onCancel: onCancel,
          onSubmit: onTaskSubmit,
          canSubmit: canSubmit,
        );
      },
    );

    return AnimatedBuilder(
      animation: formController,
      builder: (context, _) {
        return AxiSheetScaffold.sections(
          header: header,
          footer: actions,
          sections: [
            AxiSheetSection.edge(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.all(spacing.m),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: AnimatedSwitcher(
                            duration: baseAnimationDuration,
                            child: formError == null
                                ? const SizedBox.shrink()
                                : Container(
                                    key: const ValueKey('quick-add-error'),
                                    margin: EdgeInsets.only(bottom: spacing.s),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: spacing.m,
                                      vertical: spacing.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: calendarDangerColor.withValues(
                                        alpha: context.motion.tapHoverAlpha,
                                      ),
                                      borderRadius: context.radius,
                                      border: Border.fromBorderSide(
                                        context.borderSide.copyWith(
                                          color: calendarDangerColor.withValues(
                                            alpha: context.motion.tapFocusAlpha,
                                          ),
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.error_outline,
                                          color: calendarDangerColor,
                                          size: context.sizing.menuItemIconSize,
                                        ),
                                        SizedBox(width: spacing.xxs),
                                        Expanded(
                                          child: Text(
                                            formError!,
                                            style: context
                                                .textTheme
                                                .label
                                                .strong
                                                .copyWith(
                                                  color: calendarDangerColor,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                        _QuickAddTaskNameField(
                          readOnly: isSubmitting,
                          controller: taskNameController,
                          focusNode: taskNameFocusNode,
                          validator: titleValidator,
                          autovalidateMode: titleAutovalidateMode,
                          onChanged: onTaskNameChanged,
                        ),
                      ],
                    ),
                  ),
                  TaskFormSection(
                    label: context.l10n.calendarPriorityLabel,
                    child: _QuickAddPriorityToggles(
                      enabled: !isSubmitting,
                      formController: formController,
                      onImportantChanged: onImportantChanged,
                      onUrgentChanged: onUrgentChanged,
                    ),
                  ),
                  TaskFormSection(
                    label: context.l10n.calendarTaskDetailsSection,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _QuickAddDescriptionField(
                          controller: descriptionController,
                          readOnly: isSubmitting,
                        ),
                        SizedBox(height: spacing.m),
                        _QuickAddLocationField(
                          readOnly: isSubmitting,
                          controller: locationController,
                          helper: locationHelper,
                        ),
                      ],
                    ),
                  ),
                  TaskFormSection(
                    label: context.l10n.calendarFragmentChecklistLabel,
                    child: TaskChecklist(
                      enabled: !isSubmitting,
                      controller: checklistController,
                      showDivider: false,
                      showHeader: false,
                    ),
                  ),
                  TaskFormSection(
                    label: context.l10n.calendarScheduleLabel,
                    trailing:
                        formController.startTime != null ||
                            formController.endTime != null
                        ? AxiButton.ghost(
                            size: AxiButtonSize.sm,
                            onPressed: isSubmitting ? null : onScheduleCleared,
                            child: Text(context.l10n.commonClear),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _QuickAddScheduleSection(
                          enabled: !isSubmitting,
                          formController: formController,
                          onStartChanged: onStartChanged,
                          onEndChanged: onEndChanged,
                          onClear: onScheduleCleared,
                        ),
                        SizedBox(height: spacing.m),
                        _QuickAddDeadlineSection(
                          enabled: !isSubmitting,
                          formController: formController,
                          onChanged: onDeadlineChanged,
                        ),
                      ],
                    ),
                  ),
                  if (formController.canHaveReminders)
                    TaskFormSection(
                      label: context.l10n.calendarRemindersSection,
                      child: ReminderPreferencesField(
                        enabled: !isSubmitting,
                        value: formController.reminders,
                        onChanged: onRemindersChanged,
                        onPermissionRequested: onReminderPermissionsRequested,
                        advancedAlarms: formController.advancedAlarms,
                        referenceStart: formController.startTime,
                        startAvailable: formController.startTime != null,
                        deadlineAvailable: formController.deadline != null,
                        title: context.l10n.calendarRemindersSection,
                        showHeader: false,
                        anchor: formController.reminderAnchor,
                        showBothAnchors: formController.showBothReminderAnchors,
                      ),
                    ),
                  TaskFormSection(
                    label: context.l10n.calendarRepeatLabel,
                    child: AnimatedBuilder(
                      animation: formController,
                      builder: (context, _) {
                        return TaskRecurrenceSection(
                          enabled: !isSubmitting,
                          title: context.l10n.calendarRepeatLabel,
                          showHeader: false,
                          value: formController.recurrence,
                          intervalController:
                              formController.recurrenceIntervalController,
                          countController:
                              formController.recurrenceCountController,
                          autovalidateMode: AutovalidateMode.always,
                          onChanged: onRecurrenceChanged,
                          referenceStart: formController.startTime,
                          fallbackWeekday:
                              formController.startTime?.weekday ??
                              fallbackDate?.weekday ??
                              DateTime.now().weekday,
                          chipSpacing: spacing.s,
                          chipRunSpacing: spacing.s,
                          weekdaySpacing: spacing.m,
                          advancedSectionSpacing: spacing.m,
                          endSpacing: spacing.m,
                          fieldGap: spacing.m,
                        );
                      },
                    ),
                  ),
                  TaskFormSection(
                    label: context.l10n.calendarOptionalDetails,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CalendarCategoriesField(
                          enabled: !isSubmitting,
                          controller: formController.metadata,
                          headerSize: TaskSectionLabelSize.small,
                        ),
                        SizedBox(height: spacing.m),
                        CalendarLinkGeoFields(
                          enabled: !isSubmitting,
                          controller: formController.metadata,
                          headerSize: TaskSectionLabelSize.small,
                          inputVariant: AxiInputVariant.ghost,
                        ),
                      ],
                    ),
                  ),
                  TaskFormSection(
                    label: context.l10n.calendarFragmentCriticalPathLabel,
                    child: CriticalPathMembershipControls(
                      addButton: TaskSecondaryButton(
                        label: context.l10n.calendarAddToCriticalPath,
                        icon: Icons.route,
                        widthBehavior: AxiButtonWidth.expand,
                        onPressed: isSubmitting || !hasCalendarBloc
                            ? null
                            : onAddToCriticalPath,
                      ),
                      paths: queuedPaths,
                      onRemovePath: isSubmitting ? null : onRemoveQueuedPath,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QuickAddTaskNameField extends StatelessWidget {
  const _QuickAddTaskNameField({
    required this.controller,
    required this.focusNode,
    required this.validator,
    required this.autovalidateMode,
    required this.onChanged,
    required this.readOnly,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final FormFieldValidator<String> validator;
  final AutovalidateMode autovalidateMode;
  final ValueChanged<String> onChanged;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskTitleField(
          readOnly: readOnly,
          controller: controller,
          focusNode: focusNode,
          autofocus: false,
          onChanged: onChanged,
          validator: validator,
          autovalidateMode: autovalidateMode,
          hintText: l10n.calendarTaskEntryHint,
          textInputAction: TextInputAction.done,
        ),
        TaskFieldCharacterHint(controller: controller),
      ],
    );
  }
}

class _QuickAddDescriptionField extends StatelessWidget {
  const _QuickAddDescriptionField({
    required this.controller,
    required this.readOnly,
  });

  final TextEditingController controller;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskDescriptionField(
      readOnly: readOnly,
      controller: controller,
      labelText: l10n.calendarDescriptionLabel,
      hintText: '',
      minLines: 2,
      maxLines: 4,
      variant: AxiInputVariant.outlined,
      validator: (value) =>
          TaskTitleValidation.validateDescription(value, l10n),
      textCapitalization: TextCapitalization.sentences,
    );
  }
}

class _QuickAddLocationField extends StatelessWidget {
  const _QuickAddLocationField({
    required this.controller,
    required this.helper,
    required this.readOnly,
  });

  final TextEditingController controller;
  final LocationAutocompleteHelper helper;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskLocationField(
      readOnly: readOnly,
      controller: controller,
      labelText: l10n.calendarLocationLabel,
      hintText: '',
      variant: AxiInputVariant.outlined,
      textCapitalization: TextCapitalization.words,
      autocomplete: helper,
    );
  }
}

class _QuickAddPriorityToggles extends StatelessWidget {
  const _QuickAddPriorityToggles({
    required this.formController,
    required this.onImportantChanged,
    required this.onUrgentChanged,
    required this.enabled,
  });

  final TaskDraftController formController;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: formController,
      builder: (context, _) {
        return TaskPriorityToggles(
          isImportant: formController.isImportant,
          isUrgent: formController.isUrgent,
          onImportantChanged: enabled ? onImportantChanged : null,
          onUrgentChanged: enabled ? onUrgentChanged : null,
        );
      },
    );
  }
}

class _QuickAddScheduleSection extends StatelessWidget {
  const _QuickAddScheduleSection({
    required this.formController,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onClear,
    required this.enabled,
  });

  final TaskDraftController formController;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onClear;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: formController,
      builder: (context, _) {
        return TaskScheduleSection(
          enabled: enabled,
          title: l10n.calendarScheduleLabel,
          headerSize: TaskSectionLabelSize.small,
          showHeader: false,
          spacing: context.spacing.s,
          start: formController.startTime,
          end: formController.endTime,
          onStartChanged: onStartChanged,
          onEndChanged: onEndChanged,
          onClear: onClear,
        );
      },
    );
  }
}

class _QuickAddDeadlineSection extends StatelessWidget {
  const _QuickAddDeadlineSection({
    required this.formController,
    required this.onChanged,
    required this.enabled,
  });

  final TaskDraftController formController;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: formController,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TaskSectionHeader(
              title: l10n.calendarDeadlineLabel,
              size: TaskSectionLabelSize.small,
            ),
            SizedBox(height: context.spacing.s),
            CalendarDateTimeField(
              enabled: enabled,
              value: formController.deadline,
              onChanged: onChanged,
            ),
          ],
        );
      },
    );
  }
}

class _QuickAddActions extends StatelessWidget {
  const _QuickAddActions({
    required this.isSubmitting,
    required this.onCancel,
    required this.onSubmit,
    required this.canSubmit,
  });

  final bool isSubmitting;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;
  final bool canSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bool disabled = isSubmitting || !canSubmit;
    return AxiSheetActions(
      gap: context.spacing.m,
      children: [
        Expanded(
          child: TaskSecondaryButton(
            label: l10n.calendarCancel,
            onPressed: isSubmitting ? null : onCancel,
            widthBehavior: AxiButtonWidth.expand,
          ),
        ),
        Expanded(
          child: TaskPrimaryButton(
            label: l10n.commonAdd,
            onPressed: disabled ? null : onSubmit,
            isBusy: isSubmitting,
            widthBehavior: AxiButtonWidth.expand,
          ),
        ),
      ],
    );
  }
}

Future<void> showQuickAddModal({
  required BuildContext context,
  DateTime? prefilledDateTime,
  DateTime? prefilledInstant,
  CalendarDisplayTimeZone displayTimeZone =
      const CalendarDisplayTimeZone.device(),
  String? prefilledText,
  required Future<CalendarTaskCreationResult> Function(
    CalendarTask task,
    List<String> queuedCriticalPathIds,
  )
  onTaskAdded,
  required LocationAutocompleteHelper locationHelper,
  String? initialValidationMessage,
  BaseCalendarBloc Function()? locateCalendarBloc,
  ValueListenable<bool>? ownerActive,
}) async {
  if (ownerActive?.value == false) return;
  final commandSurface = resolveCommandSurface(context);
  final bool useSheet = commandSurface == CommandSurface.sheet;
  final surface = useSheet
      ? QuickAddModalSurface.bottomSheet
      : QuickAddModalSurface.dialog;
  final responsive = ResponsiveHelper.spec(context);
  final BuildContext modalContext = context.calendarModalContext;
  final routeGroup = AxiModalRouteGroup();
  var ownerBecameInactive = false;
  void handleOwnerActivityChanged() {
    if (ownerActive?.value != false) return;
    ownerBecameInactive = true;
    scheduleMicrotask(routeGroup.dismiss);
  }

  ownerActive?.addListener(handleOwnerActivityChanged);
  try {
    await showAdaptiveBottomSheet<void>(
      context: modalContext,
      enableDrag: false,
      isScrollControlled: true,
      isDismissible: true,
      surfacePadding: EdgeInsets.zero,
      dialogMaxWidth:
          responsive.quickAddMaxWidth ?? calendarQuickAddModalMaxWidth,
      showCloseButton: false,
      useRootNavigator: true,
      routeGroup: routeGroup,
      builder: (_) {
        if (ownerBecameInactive) {
          return const SizedBox.shrink();
        }
        final modal = QuickAddModal(
          surface: surface,
          prefilledDateTime: prefilledDateTime,
          prefilledInstant: prefilledInstant,
          displayTimeZone: displayTimeZone,
          prefilledText: prefilledText,
          onTaskAdded: onTaskAdded,
          locationHelper: locationHelper,
          initialValidationMessage: initialValidationMessage,
          hasCalendarBloc: locateCalendarBloc != null,
          onDismiss: routeGroup.dismiss,
        );
        if (locateCalendarBloc == null) {
          return modal;
        }
        return BlocProvider<BaseCalendarBloc>.value(
          value: locateCalendarBloc(),
          child: modal,
        );
      },
    );
  } finally {
    ownerActive?.removeListener(handleOwnerActivityChanged);
    routeGroup.dismiss();
  }
}
