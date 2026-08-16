// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/meeting_scheduling.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/reminders/alarm_reminder_bridge.dart';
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
import 'package:axichat/src/calendar/view/meeting/meeting_editor_page.dart';
import 'package:axichat/src/calendar/view/sidebar/critical_path_panel.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';

const bool _calendarUseRootNavigator = false;

enum QuickAddModalSurface { dialog, bottomSheet }

class QuickAddModal extends StatefulWidget {
  final DateTime? prefilledDateTime;
  final String? prefilledText;
  final VoidCallback? onDismiss;
  final void Function(CalendarTask task, List<String> queuedCriticalPathIds)
  onTaskAdded;
  final QuickAddModalSurface surface;
  final LocationAutocompleteHelper locationHelper;
  final String? initialValidationMessage;
  final bool hasCalendarBloc;
  final bool meetingSchedulingEnabled;
  final T Function<T>() locate;

  const QuickAddModal({
    super.key,
    this.prefilledDateTime,
    this.prefilledText,
    this.onDismiss,
    required this.onTaskAdded,
    this.surface = QuickAddModalSurface.dialog,
    required this.locationHelper,
    this.initialValidationMessage,
    this.hasCalendarBloc = false,
    this.meetingSchedulingEnabled = false,
    required this.locate,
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
  bool _awaitingTaskCreation = false;
  bool _awaitingCriticalPathCreate = false;

  @override
  void initState() {
    super.initState();
    _initialTitleValidationMessage = widget.initialValidationMessage;
    _checklistController = TaskChecklistController();

    final prefilled = widget.prefilledDateTime;

    _formController = TaskDraftController(
      initialStart: prefilled,
      initialEnd: prefilled?.add(calendarDefaultTaskDuration),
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
    return _QuickAddModalShell(
      formKey: _formKey,
      hasCalendarBloc: widget.hasCalendarBloc,
      onCalendarStateChanged: _handleCalendarStateChanged,
      contentBuilder: (context, isSubmitting, state) => _QuickAddModalContent(
        isSheet: widget.surface == QuickAddModalSurface.bottomSheet,
        formController: _formController,
        isSubmitting: isSubmitting,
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
        onAdvancedAlarmsChanged: _onAdvancedAlarmsChanged,
        onCategoriesChanged: _onCategoriesChanged,
        onUrlChanged: _onUrlChanged,
        onGeoChanged: _onGeoChanged,
        fallbackDate: widget.prefilledDateTime,
        onAddToCriticalPath: _queueCriticalPathForDraft,
        queuedPaths: _queuedPaths(state),
        onRemoveQueuedPath: _removeQueuedCriticalPath,
        hasCalendarBloc: widget.hasCalendarBloc,
        formError: _formError,
        titleValidator: _validateTaskTitle,
        titleAutovalidateMode: _titleAutovalidateMode,
        meetingSchedulingEnabled: widget.meetingSchedulingEnabled,
        onMeetingSelected: () => _openMeetingEditor(state?.model.collection),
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
    _formController.updateStart(value);
  }

  void _onUserEndChanged(DateTime? value) {
    _formController.updateEnd(value);
  }

  void _onUserScheduleCleared() {
    _formController.clearSchedule();
  }

  void _onUserDeadlineChanged(DateTime? value) {
    _formController.setDeadline(value);
  }

  void _onUserRecurrenceChanged(RecurrenceFormValue value) {
    _formController.setRecurrence(value);
  }

  void _onUserImportantChanged(bool value) {
    _formController.setImportant(value);
  }

  void _onUserUrgentChanged(bool value) {
    _formController.setUrgent(value);
  }

  void _onRemindersChanged(ReminderPreferences value) {
    _formController.setReminders(value);
  }

  void _requestReminderPermissions() {
    if (widget.hasCalendarBloc) {
      context.read<BaseCalendarBloc>().add(
        const CalendarEvent.reminderPermissionsRequested(),
      );
    }
  }

  void _onAdvancedAlarmsChanged(List<CalendarAlarm> value) {
    _formController.setAdvancedAlarms(value);
  }

  void _onCategoriesChanged(List<String> value) {
    _formController.setCategories(value);
  }

  void _onUrlChanged(String? value) {
    _formController.setUrl(value);
  }

  void _onGeoChanged(CalendarGeo? value) {
    _formController.setGeo(value);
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
    if (_queuedCriticalPathIds.contains(pathId)) {
      return;
    }
    setState(() {
      _queuedCriticalPathIds.add(pathId);
    });
  }

  void _removeQueuedCriticalPath(String pathId) {
    if (!_queuedCriticalPathIds.contains(pathId)) {
      return;
    }
    setState(() {
      _queuedCriticalPathIds.removeWhere((id) => id == pathId);
    });
  }

  void _handleCalendarStateChanged(BuildContext context, CalendarState state) {
    final l10n = context.l10n;
    if (_awaitingTaskCreation && !state.isTaskCreationSubmitting) {
      _awaitingTaskCreation = false;
      final String? error = state.taskCreationError;
      if (error != null) {
        _setFormError(error);
        return;
      }
      final String? createdTaskId = state.lastCreatedTaskId;
      if (createdTaskId == null) {
        _setFormError(l10n.calendarCriticalPathAddAfterSaveFailed);
        return;
      }
      if (_queuedCriticalPathIds.isNotEmpty) {
        setState(() => _queuedCriticalPathIds.clear());
      }
      if (state.criticalPathMutationError != null) {
        FeedbackSystem.showError(
          context,
          l10n.calendarCriticalPathAddAfterSaveFailed,
        );
      }
      _dismissModal();
      return;
    }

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

  Future<void> _submitTask() async {
    _setFormError(null);
    _checklistController.commitPendingEntry();
    final bool isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      _taskNameFocusNode.requestFocus();
      return;
    }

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
        ? _formController.buildRecurrence()
        : null;

    final duration =
        _formController.effectiveDuration ??
        (scheduledTime != null ? calendarDefaultTaskDuration : null);
    final List<String>? categories = resolveCategoryOverride(
      base: null,
      categories: _formController.categories,
    );
    final List<CalendarAlarm> mergedAlarms = mergeAdvancedAlarms(
      advancedAlarms: _formController.advancedAlarms,
      reminders: _formController.reminders,
    );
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
      scheduledTime: scheduledTime,
      duration: duration,
      priority: _formController.selectedPriority,
      isCompleted: false,
      createdAt: DateTime.now(),
      modifiedAt: DateTime.now(),
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      deadline: _formController.deadline,
      recurrence: recurrence,
      startHour: null,
      checklist: _checklistController.items.toList(),
      reminders: _formController.reminders.normalized(),
      icsMeta: icsMeta,
    );

    _awaitingTaskCreation = true;
    widget.onTaskAdded(task, queuedPathIds);
    if (!widget.hasCalendarBloc) {
      _dismissModal();
    }
  }

  void _openMeetingEditor(CalendarCollection? collection) {
    final String title = _taskNameController.text.trim();
    final String description = _descriptionController.text.trim();
    final DateTime? start = _formController.startTime;
    final DateTime now = DateTime.now();
    final List<CalendarAlarm> mergedAlarms = mergeAdvancedAlarms(
      advancedAlarms: _formController.advancedAlarms,
      reminders: _formController.reminders,
    );
    final CalendarIcsMeta? icsMeta = applyIcsMetaOverrides(
      base: null,
      status: _formController.status,
      transparency: _formController.transparency,
      categories: resolveCategoryOverride(
        base: null,
        categories: _formController.categories,
      ),
      url: _formController.url,
      geo: _formController.geo,
      alarms: resolveAlarmOverride(base: null, alarms: mergedAlarms),
    );
    showMeetingEditorPage(
      context,
      seed: MeetingEditorSeed.fromTask(
        task: CalendarTask(
          id: now.microsecondsSinceEpoch.toString(),
          title: title,
          description: description.isEmpty ? null : description,
          scheduledTime: start,
          duration:
              _formController.effectiveDuration ??
              (start == null ? null : calendarDefaultTaskDuration),
          priority: _formController.selectedPriority,
          isCompleted: false,
          createdAt: now,
          modifiedAt: now,
          location: _locationController.text.trim().isEmpty
              ? null
              : _locationController.text.trim(),
          deadline: _formController.deadline,
          recurrence: start == null ? null : _formController.buildRecurrence(),
          startHour: null,
          checklist: _checklistController.items.toList(),
          reminders: _formController.reminders.normalized(),
          icsMeta: icsMeta,
        ),
        collection: collection,
        itemOrigin: MeetingItemOrigin.generated,
      ),
      onSent: _dismissModal,
      locate: widget.locate,
    );
  }

  void _dismissModal() {
    if (!mounted) {
      return;
    }

    widget.onDismiss?.call();

    if (!mounted) {
      return;
    }
    final navigator = Navigator.maybeOf(context);
    final route = ModalRoute.of(context);
    if (navigator == null || !navigator.canPop()) {
      return;
    }
    if (route is! PopupRoute<dynamic> || !route.isCurrent) {
      return;
    }
    navigator.pop();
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
  final Widget Function(
    BuildContext context,
    bool isSubmitting,
    CalendarState? state,
  )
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
            ? contentBuilder(context, false, null)
            : BlocConsumer<BaseCalendarBloc, CalendarState>(
                listenWhen: (previous, current) =>
                    previous.isTaskCreationSubmitting !=
                        current.isTaskCreationSubmitting ||
                    previous.isCriticalPathMutating !=
                        current.isCriticalPathMutating,
                listener: onCalendarStateChanged,
                builder: (context, state) => contentBuilder(
                  context,
                  state.isTaskCreationSubmitting,
                  state,
                ),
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
    required this.onAdvancedAlarmsChanged,
    required this.onCategoriesChanged,
    required this.onUrlChanged,
    required this.onGeoChanged,
    required this.fallbackDate,
    required this.onAddToCriticalPath,
    required this.queuedPaths,
    required this.onRemoveQueuedPath,
    required this.hasCalendarBloc,
    required this.formError,
    required this.titleValidator,
    required this.titleAutovalidateMode,
    required this.meetingSchedulingEnabled,
    required this.onMeetingSelected,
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
  final ValueChanged<ReminderPreferences> onRemindersChanged;
  final VoidCallback onReminderPermissionsRequested;
  final ValueChanged<List<CalendarAlarm>> onAdvancedAlarmsChanged;
  final ValueChanged<List<String>> onCategoriesChanged;
  final ValueChanged<String?> onUrlChanged;
  final ValueChanged<CalendarGeo?> onGeoChanged;
  final DateTime? fallbackDate;
  final Future<void> Function() onAddToCriticalPath;
  final List<CalendarCriticalPath> queuedPaths;
  final ValueChanged<String> onRemoveQueuedPath;
  final bool hasCalendarBloc;
  final String? formError;
  final FormFieldValidator<String> titleValidator;
  final AutovalidateMode titleAutovalidateMode;
  final bool meetingSchedulingEnabled;
  final VoidCallback onMeetingSelected;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final Widget header = AxiSheetHeader(
      title: Text(context.l10n.calendarAddTaskTitle),
      onClose: onClose,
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
            if (meetingSchedulingEnabled)
              AxiSheetSection(
                child: TaskMeetingTypeChoice(
                  value: CalendarComposerItemType.task,
                  enabled: !isSubmitting,
                  onChanged: (value) {
                    if (value == CalendarComposerItemType.meeting) {
                      onMeetingSelected();
                    }
                  },
                ),
              ),
            AxiSheetSection(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedSwitcher(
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
                                    style: context.textTheme.label.strong
                                        .copyWith(color: calendarDangerColor),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  _QuickAddTaskNameField(
                    controller: taskNameController,
                    focusNode: taskNameFocusNode,
                    validator: titleValidator,
                    autovalidateMode: titleAutovalidateMode,
                    onChanged: onTaskNameChanged,
                  ),
                  SizedBox(height: spacing.m),
                  _QuickAddPriorityToggles(
                    formController: formController,
                    onImportantChanged: onImportantChanged,
                    onUrgentChanged: onUrgentChanged,
                  ),
                  SizedBox(height: spacing.m),
                  _QuickAddDescriptionField(controller: descriptionController),
                  SizedBox(height: spacing.m),
                  _QuickAddLocationField(
                    controller: locationController,
                    helper: locationHelper,
                  ),
                ],
              ),
            ),
            AxiSheetSection(
              child: TaskChecklist(
                controller: checklistController,
                showDivider: false,
              ),
            ),
            AxiSheetSection(
              child: _QuickAddScheduleSection(
                formController: formController,
                onStartChanged: onStartChanged,
                onEndChanged: onEndChanged,
                onClear: onScheduleCleared,
              ),
            ),
            AxiSheetSection(
              child: _QuickAddDeadlineSection(
                formController: formController,
                onChanged: onDeadlineChanged,
              ),
            ),
            if (formController.canHaveReminders)
              AxiSheetSection(
                child: ReminderPreferencesField(
                  value: formController.reminders,
                  onChanged: onRemindersChanged,
                  onPermissionRequested: onReminderPermissionsRequested,
                  advancedAlarms: formController.advancedAlarms,
                  onAdvancedAlarmsChanged: onAdvancedAlarmsChanged,
                  referenceStart: formController.startTime,
                  title: context.l10n.calendarRemindersSection,
                  anchor: formController.reminderAnchor,
                  showBothAnchors: formController.showBothReminderAnchors,
                ),
              ),
            AxiSheetSection(
              child: AnimatedBuilder(
                animation: formController,
                builder: (context, _) {
                  return TaskRecurrenceSection(
                    title: context.l10n.calendarRepeatLabel,
                    value: formController.recurrence,
                    onChanged: onRecurrenceChanged,
                    referenceStart: formController.startTime,
                    fallbackWeekday:
                        formController.startTime?.weekday ??
                        fallbackDate?.weekday ??
                        DateTime.now().weekday,
                    chipSpacing: spacing.s,
                    chipRunSpacing: spacing.s,
                    weekdaySpacing: spacing.s,
                    advancedSectionSpacing: spacing.m,
                    endSpacing: spacing.m,
                    fieldGap: spacing.m,
                  );
                },
              ),
            ),
            AxiSheetSection(
              child: AnimatedBuilder(
                animation: formController,
                builder: (context, _) {
                  return CalendarCategoriesField(
                    categories: formController.categories,
                    onChanged: onCategoriesChanged,
                    surfaceColor: context.colorScheme.card,
                  );
                },
              ),
            ),
            AxiSheetSection(
              child: AnimatedBuilder(
                animation: formController,
                builder: (context, _) {
                  return CalendarLinkGeoFields(
                    url: formController.url,
                    geo: formController.geo,
                    onUrlChanged: onUrlChanged,
                    onGeoChanged: onGeoChanged,
                  );
                },
              ),
            ),
            AxiSheetSection(
              child: CriticalPathMembershipControls(
                addButton: TaskSecondaryButton(
                  label: context.l10n.calendarAddToCriticalPath,
                  icon: Icons.route,
                  onPressed: isSubmitting || !hasCalendarBloc
                      ? null
                      : onAddToCriticalPath,
                ),
                paths: queuedPaths,
                onRemovePath: onRemoveQueuedPath,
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
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final FormFieldValidator<String> validator;
  final AutovalidateMode autovalidateMode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskTitleField(
          controller: controller,
          focusNode: focusNode,
          autofocus: false,
          onChanged: onChanged,
          validator: validator,
          autovalidateMode: autovalidateMode,
          hintText: l10n.calendarTaskNameHint,
          textInputAction: TextInputAction.done,
        ),
        TaskFieldCharacterHint(controller: controller),
      ],
    );
  }
}

class _QuickAddDescriptionField extends StatelessWidget {
  const _QuickAddDescriptionField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskDescriptionField(
      controller: controller,
      hintText: l10n.calendarDescriptionHint,
      textCapitalization: TextCapitalization.sentences,
    );
  }
}

class _QuickAddLocationField extends StatelessWidget {
  const _QuickAddLocationField({
    required this.controller,
    required this.helper,
  });

  final TextEditingController controller;
  final LocationAutocompleteHelper helper;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskLocationField(
      controller: controller,
      hintText: l10n.calendarLocationHint,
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
  });

  final TaskDraftController formController;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: formController,
      builder: (context, _) {
        return TaskPriorityToggles(
          isImportant: formController.isImportant,
          isUrgent: formController.isUrgent,
          spacing: context.spacing.s,
          onImportantChanged: onImportantChanged,
          onUrgentChanged: onUrgentChanged,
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
  });

  final TaskDraftController formController;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: formController,
      builder: (context, _) {
        return TaskScheduleSection(
          title: l10n.calendarScheduleLabel,
          headerSize: TaskSectionLabelSize.medium,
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
  });

  final TaskDraftController formController;
  final ValueChanged<DateTime?> onChanged;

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
              size: TaskSectionLabelSize.medium,
            ),
            SizedBox(height: context.spacing.s),
            CalendarDateTimeField(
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

// Helper function to show the modal
Future<void> showQuickAddModal({
  required BuildContext context,
  required T Function<T>() locate,
  DateTime? prefilledDateTime,
  String? prefilledText,
  required void Function(CalendarTask task, List<String> queuedCriticalPathIds)
  onTaskAdded,
  required LocationAutocompleteHelper locationHelper,
  String? initialValidationMessage,
  BaseCalendarBloc Function()? locateCalendarBloc,
  bool meetingSchedulingEnabled = false,
}) {
  final commandSurface = resolveCommandSurface(context);
  final bool useSheet = commandSurface == CommandSurface.sheet;
  final surface = useSheet
      ? QuickAddModalSurface.bottomSheet
      : QuickAddModalSurface.dialog;
  final responsive = ResponsiveHelper.spec(context);
  final BuildContext modalContext = context.calendarModalContext;
  return showAdaptiveBottomSheet<void>(
    context: modalContext,
    isScrollControlled: true,
    showDragHandle: useSheet,
    isDismissible: true,
    useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
    surfacePadding: EdgeInsets.zero,
    dialogMaxWidth:
        responsive.quickAddMaxWidth ?? calendarQuickAddModalMaxWidth,
    showCloseButton: false,
    useRootNavigator: _calendarUseRootNavigator,
    builder: (sheetContext) {
      final modal = QuickAddModal(
        surface: surface,
        prefilledDateTime: prefilledDateTime,
        prefilledText: prefilledText,
        onTaskAdded: onTaskAdded,
        locationHelper: locationHelper,
        initialValidationMessage: initialValidationMessage,
        hasCalendarBloc: locateCalendarBloc != null,
        meetingSchedulingEnabled: meetingSchedulingEnabled,
        locate: locate,
        onDismiss: () {
          if (Navigator.of(sheetContext).canPop()) {
            Navigator.of(sheetContext).maybePop();
          }
        },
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
}
