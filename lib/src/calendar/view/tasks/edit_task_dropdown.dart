// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/calendar/constants.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_attachment.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/view/tasks/location_autocomplete.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/view/tasks/schedule_range_utils.dart';
import 'package:axichat/src/calendar/view/tasks/task_title_validation.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist_controller.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_time_zone_field.dart';
import 'package:axichat/src/calendar/view/sidebar/critical_path_panel.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_invitation_status_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_ics_diagnostics_section.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_categories_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_metadata_draft_controller.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_attachments_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_link_geo_fields.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/view/tasks/task_field_character_hint.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';

const List<String> _emptyCategories = <String>[];
const List<CalendarAttachment> _emptyAttachments = <CalendarAttachment>[];
const List<CalendarRawProperty> _emptyRawProperties = <CalendarRawProperty>[];
const List<TaskContextAction> _emptyInlineActions = <TaskContextAction>[];
const double _taskPopoverMinWidth = 320.0;
const int _initialPopoverRevision = 0;
const int _popoverRevisionStep = 1;

@immutable
class TaskContextAction {
  const TaskContextAction({
    required this.key,
    required this.icon,
    required this.label,
    required this.onSelected,
    this.destructive = false,
    this.isEnabled,
    this.enabledListenable,
  });

  final Object key;
  final IconData icon;
  final String label;
  final VoidCallback onSelected;
  final bool destructive;
  final bool Function()? isEnabled;
  final Listenable? enabledListenable;

  bool get enabled => isEnabled?.call() ?? true;
}

enum OccurrenceUpdateScope {
  thisInstance,
  thisAndFuture;

  bool get isThisInstance => this == OccurrenceUpdateScope.thisInstance;

  bool get isThisAndFuture => this == OccurrenceUpdateScope.thisAndFuture;

  RecurrenceRange? get range =>
      isThisAndFuture ? RecurrenceRange.thisAndFuture : null;

  String label(AppLocalizations l10n) => switch (this) {
    OccurrenceUpdateScope.thisInstance => l10n.calendarOccurrenceScopeInstance,
    OccurrenceUpdateScope.thisAndFuture => l10n.calendarOccurrenceScopeFuture,
  };
}

enum _TaskEditField {
  title,
  description,
  location,
  priority,
  completion,
  schedule,
  deadline,
  recurrence,
  checklist,
}

final class EditTaskCloseController {
  Future<bool> Function()? _requestHandler;
  Future<bool>? _pendingRequest;

  void _attach(Future<bool> Function() handler) {
    _requestHandler = handler;
  }

  void _detach() {
    _requestHandler = null;
    _pendingRequest = null;
  }

  Future<bool> requestPassiveClose() async {
    final pendingRequest = _pendingRequest;
    if (pendingRequest != null) {
      return pendingRequest;
    }
    final handler = _requestHandler;
    if (handler == null) {
      return true;
    }
    late final Future<bool> request;
    request = handler().whenComplete(() {
      if (identical(_pendingRequest, request)) {
        _pendingRequest = null;
      }
    });
    _pendingRequest = request;
    return request;
  }
}

enum _EditTaskCloseAction { save, discard, cancel }

enum EditTaskInitialFocus { title, schedule, deadline }

class EditTaskDropdown<B extends BaseCalendarBloc> extends StatefulWidget {
  const EditTaskDropdown({
    super.key,
    required this.task,
    required this.onClose,
    required this.onTaskUpdated,
    required this.onTaskDeleted,
    this.maxHeight = 520,
    this.onOccurrenceUpdated,
    this.scaffoldMessenger,
    this.isSheet = false,
    this.inlineActions = _emptyInlineActions,
    this.collectionMethod,
    required this.locationHelper,
    this.parentScrollController,
    this.closeController,
    this.initialFocus = EditTaskInitialFocus.title,
    this.collection,
    this.displayTimeZone = const CalendarDisplayTimeZone.device(),
  });

  final CalendarTask task;

  final VoidCallback onClose;
  final Future<CalendarFailure?> Function(CalendarTask task) onTaskUpdated;

  final void Function(String taskId) onTaskDeleted;
  final double maxHeight;
  final Future<CalendarFailure?> Function(
    CalendarTask task,
    OccurrenceUpdateScope scope, {
    required bool scheduleTouched,
    required bool checklistTouched,
    required bool completionTouched,
  })?
  onOccurrenceUpdated;
  final ScaffoldMessengerState? scaffoldMessenger;
  final bool isSheet;
  final List<TaskContextAction> inlineActions;
  final CalendarMethod? collectionMethod;
  final LocationAutocompleteHelper locationHelper;
  final ScrollController? parentScrollController;
  final EditTaskCloseController? closeController;
  final EditTaskInitialFocus initialFocus;
  final CalendarCollection? collection;
  final CalendarDisplayTimeZone displayTimeZone;

  @override
  State<EditTaskDropdown<B>> createState() => _EditTaskDropdownState<B>();
}

class _EditTaskDropdownState<B extends BaseCalendarBloc>
    extends State<EditTaskDropdown<B>> {
  final GlobalKey<ShadFormState> _formKey = GlobalKey<ShadFormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _locationController;
  late final TaskChecklistController _checklistController;
  final FocusNode _titleFocusNode = FocusNode(debugLabel: 'Task title');
  final FocusNode _scheduleFocusNode = FocusNode(debugLabel: 'Task schedule');
  final FocusNode _deadlineFocusNode = FocusNode(debugLabel: 'Task deadline');
  Future<bool>? _pendingSave;
  CalendarFailure? _saveFailure;
  bool _invalidTimeSlot = false;
  late final _inputTimeZone = widget.displayTimeZone;

  bool get _canClearSchedule =>
      !widget.task.isOccurrence || widget.onOccurrenceUpdated == null;
  final ScrollController _contentScrollController = ScrollController();
  final ValueNotifier<int> _popoverBodyRevision = ValueNotifier<int>(
    _initialPopoverRevision,
  );
  final AxiPopoverController _taskActionsController = AxiPopoverController();
  bool _suppressFieldTracking = false;
  final Set<_TaskEditField> _touchedFields = <_TaskEditField>{};
  bool _taskUnavailable = false;

  bool _isImportant = false;
  bool _isUrgent = false;
  bool _isCompleted = false;
  OccurrenceUpdateScope _occurrenceScope = OccurrenceUpdateScope.thisInstance;

  DateTime? _startTime;
  DateTime? _endTime;
  DateTime? _deadline;

  RecurrenceFormValue _recurrence = const RecurrenceFormValue();
  final CalendarMetadataDraftController _metadata =
      CalendarMetadataDraftController();
  List<CalendarAttachment> _attachments = _emptyAttachments;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _locationController = TextEditingController();
    _checklistController = TaskChecklistController()
      ..addListener(_refresh)
      ..addListener(_handleChecklistChanged);
    _hydrateFromTask(widget.task, rebuild: false);
    _metadata.addListener(_handleMetadataChanged);
    widget.closeController?._attach(_confirmPassiveClose);
    switch (widget.initialFocus) {
      case EditTaskInitialFocus.title:
        break;
      case EditTaskInitialFocus.schedule:
        _scheduleFocusNode.requestFocus();
      case EditTaskInitialFocus.deadline:
        _deadlineFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    widget.closeController?._detach();
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _metadata
      ..removeListener(_handleMetadataChanged)
      ..dispose();
    _contentScrollController.dispose();
    _taskActionsController.dispose();
    _checklistController
      ..removeListener(_refresh)
      ..removeListener(_handleChecklistChanged)
      ..dispose();
    _titleFocusNode.dispose();
    _scheduleFocusNode.dispose();
    _deadlineFocusNode.dispose();
    _popoverBodyRevision.dispose();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  void _handleMetadataChanged() {
    if (_suppressFieldTracking) return;
    _refresh();
  }

  void _bumpPopoverRevision() {
    _popoverBodyRevision.value += _popoverRevisionStep;
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _bumpPopoverRevision();
  }

  @override
  void didUpdateWidget(covariant EditTaskDropdown<B> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.closeController != widget.closeController) {
      oldWidget.closeController?._detach();
      widget.closeController?._attach(_confirmPassiveClose);
    }
    if (oldWidget.task.id != widget.task.id) {
      _hydrateFromTask(widget.task, rebuild: true);
    }
  }

  void _hydrateFromTask(CalendarTask task, {required bool rebuild}) {
    void apply() {
      if (_titleController.text != task.title) {
        _titleController.value = TextEditingValue(
          text: task.title,
          selection: TextSelection.collapsed(offset: task.title.length),
        );
      }

      final String descriptionText = task.description ?? '';
      if (_descriptionController.text != descriptionText) {
        _descriptionController.value = TextEditingValue(
          text: descriptionText,
          selection: TextSelection.collapsed(offset: descriptionText.length),
        );
      }

      final String locationText = task.location ?? '';
      if (_locationController.text != locationText) {
        _locationController.value = TextEditingValue(
          text: locationText,
          selection: TextSelection.collapsed(offset: locationText.length),
        );
      }

      _checklistController.setItems(task.checklist);

      _isImportant = task.isImportant || task.isCritical;
      _isUrgent = task.isUrgent || task.isCritical;
      _isCompleted = task.isCompleted;
      _occurrenceScope = OccurrenceUpdateScope.thisInstance;
      final displayTask = _taskForInput(task);
      _startTime = displayTask.scheduledTime;
      final Duration fallbackDuration =
          task.duration ?? calendarDefaultTaskDuration;
      _endTime =
          displayTask.effectiveEndDate ?? _startTime?.add(fallbackDuration);
      _deadline = displayTask.deadline;
      _recurrence = RecurrenceFormValue.fromRule(
        task.recurrence,
      ).normalizeLimitFields();
      _metadata.reset(
        categories: task.icsMeta?.categories ?? _emptyCategories,
        url: task.icsMeta?.url,
        geo: task.icsMeta?.geo,
      );
      _attachments = List<CalendarAttachment>.from(
        task.icsMeta?.attachments ?? _emptyAttachments,
      );
    }

    _touchedFields.clear();
    _suppressFieldTracking = true;
    if (rebuild && mounted) {
      setState(apply);
    } else {
      apply();
    }
    _suppressFieldTracking = false;
  }

  void _handleChecklistChanged() {
    _markTouched(_TaskEditField.checklist);
  }

  void _markTouched(_TaskEditField field) {
    if (_suppressFieldTracking) {
      return;
    }
    _touchedFields.add(field);
  }

  bool _isTouched(_TaskEditField field) => _touchedFields.contains(field);

  CalendarTask? _resolveLatestTaskSnapshot() {
    final task = context.read<B>().state.model.resolveTaskInstance(
      widget.task.id,
    );
    if (task == null || task.id != widget.task.id) return null;
    return task;
  }

  CalendarTask? _resolveLatestSeriesSnapshot() {
    final String baseId = baseTaskIdFrom(widget.task.id);
    final task = context.read<B>().state.model.tasks[baseId];
    if (task == null || task.id != baseId) {
      return null;
    }
    return task;
  }

  CalendarTask _withPendingOccurrenceOverride({
    required CalendarTask seriesTask,
    required CalendarTask occurrenceTask,
    required OccurrenceUpdateScope scope,
    required bool scheduleTouched,
    required bool checklistTouched,
    required bool completionTouched,
  }) {
    if (!scheduleTouched && !checklistTouched && !completionTouched) {
      return seriesTask;
    }
    final String? occurrenceKey = occurrenceKeyFrom(widget.task.id);
    if (occurrenceKey == null || occurrenceKey.isEmpty) {
      return seriesTask;
    }

    final overrides = Map<String, TaskOccurrenceOverride>.from(
      seriesTask.occurrenceOverrides,
    );
    final TaskOccurrenceOverride baseOverride =
        overrides[occurrenceKey] ?? const TaskOccurrenceOverride();
    final bool? completedOverride = completionTouched
        ? (occurrenceTask.isCompleted == seriesTask.isCompleted
              ? null
              : occurrenceTask.isCompleted)
        : baseOverride.isCompleted;
    final TaskOccurrenceOverride updatedOverride = baseOverride.copyWith(
      scheduledTime: scheduleTouched
          ? occurrenceTask.scheduledTime
          : baseOverride.scheduledTime,
      duration: scheduleTouched
          ? occurrenceTask.duration
          : baseOverride.duration,
      endDate: scheduleTouched ? occurrenceTask.endDate : baseOverride.endDate,
      isCompleted: completedOverride,
      checklist: checklistTouched
          ? occurrenceTask.checklist
          : baseOverride.checklist,
      range: scheduleTouched ? scope.range : baseOverride.range,
    );

    if (updatedOverride.isEmpty) {
      overrides.remove(occurrenceKey);
    } else {
      overrides[occurrenceKey] = updatedOverride;
    }

    return seriesTask.copyWith(occurrenceOverrides: overrides);
  }

  void _updateDraft(VoidCallback update) {
    if (!mounted) {
      update();
      return;
    }
    setState(update);
  }

  void _dismiss() {
    if (!mounted) return;
    unawaited(closeSheetWithKeyboardDismiss(context, widget.onClose));
  }

  Future<void> _handlePassiveClose() async {
    if (await _confirmPassiveClose()) {
      _dismiss();
    }
  }

  Future<bool> _confirmPassiveClose() async {
    if (_pendingSave != null) return false;
    if (!_hasUnsavedChanges) {
      return true;
    }
    final _EditTaskCloseAction? action = await _confirmCloseAction();
    if (!mounted) {
      return false;
    }
    return switch (action) {
      _EditTaskCloseAction.save => await _saveChanges(),
      _EditTaskCloseAction.discard => true,
      _EditTaskCloseAction.cancel || null => false,
    };
  }

  Future<_EditTaskCloseAction?> _confirmCloseAction() {
    return showFadeScaleDialog<_EditTaskCloseAction>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final pop = Navigator.of(dialogContext).pop;
        return AxiDialog(
          constraints: BoxConstraints(
            maxWidth: dialogContext.sizing.dialogMaxWidth,
          ),
          title: Text(
            context.l10n.calendarEditUnsavedChangesTitle,
            style: dialogContext.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton(
              variant: dialogContext.designMode.isRefined
                  ? AxiButtonVariant.destructiveGhost
                  : AxiButtonVariant.destructive,
              onPressed: () => pop(_EditTaskCloseAction.discard),
              child: Text(context.l10n.calendarEditDiscardChanges),
            ),
            const Spacer(),
            AxiButton.outline(
              onPressed: () => pop(_EditTaskCloseAction.cancel),
              child: Text(context.l10n.commonGoBack),
            ),
            AxiButton.primary(
              onPressed: () => pop(_EditTaskCloseAction.save),
              child: Text(context.l10n.commonSave),
            ),
          ],
          child: Text(
            context.l10n.calendarEditUnsavedChangesMessage,
            style: dialogContext.textTheme.small,
          ),
        );
      },
    );
  }

  bool get _hasUnsavedChanges {
    final CalendarTask? baseTask = _resolveLatestTaskSnapshot();
    if (baseTask == null) {
      return _touchedFields.isNotEmpty || _metadata.hasChanges;
    }
    if (_titleController.text.trim() != baseTask.title) {
      return true;
    }
    if (_optionalText(_descriptionController.text) != baseTask.description) {
      return true;
    }
    if (_optionalText(_locationController.text) != baseTask.location) {
      return true;
    }
    if (_draftPriority != (baseTask.priority ?? TaskPriority.none)) {
      return true;
    }
    if (_isCompleted != baseTask.isCompleted) {
      return true;
    }
    final inputTask = _taskForInput(baseTask);
    if (_startTime != inputTask.scheduledTime) {
      return true;
    }
    if (_endTime != _taskEndTime(inputTask)) {
      return true;
    }
    if (_deadline != inputTask.deadline) {
      return true;
    }
    if (_normalizedRule(_draftRecurrenceRule(baseTask)) !=
        _normalizedRule(baseTask.recurrence)) {
      return true;
    }
    if (_checklistController.hasPendingEntry ||
        !listEquals(_checklistController.items, baseTask.checklist)) {
      return true;
    }
    return _metadata.hasChanges;
  }

  CalendarTask _taskForInput(CalendarTask task) {
    final projected = const CalendarIcsCodec()
        .resolveRetainedTaskDates(task, widget.collection)
        .inDisplayTimeZone(_inputTimeZone);
    if (_inputTimeZone.followsDevice) return projected;
    return projected.copyWith(
      scheduledTime: task.hasFloatingSchedule
          ? projected.scheduledTime?.copyWith(isUtc: true)
          : projected.scheduledTime,
      endDate: task.hasFloatingSchedule
          ? projected.effectiveEndDate?.copyWith(isUtc: true)
          : projected.effectiveEndDate,
      deadline: task.hasFloatingDeadline
          ? projected.deadline?.copyWith(isUtc: true)
          : projected.deadline,
    );
  }

  DateTime? _resolveInput(DateTime? time, {required bool floating}) {
    if (time == null) return null;
    if (floating) {
      return const CalendarDisplayTimeZone.device().wallTime(time);
    }
    return _inputTimeZone.resolveSlot(time)?.toUtc();
  }

  String? _optionalText(String value) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  TaskPriority get _draftPriority {
    if (_isImportant && _isUrgent) return TaskPriority.critical;
    if (_isImportant) return TaskPriority.important;
    if (_isUrgent) return TaskPriority.urgent;
    return TaskPriority.none;
  }

  DateTime? _taskEndTime(CalendarTask task) {
    return task.effectiveEndDate ??
        task.scheduledTime?.add(task.duration ?? calendarDefaultTaskDuration);
  }

  RecurrenceRule? _draftRecurrenceRule(CalendarTask task) {
    if (!_recurrence.isActive) {
      return null;
    }
    return _recurrence.normalizeLimitFields().toRule(
      start: _recurrenceReferenceStart ?? task.scheduledTime ?? DateTime.now(),
    );
  }

  RecurrenceRule? _normalizedRule(RecurrenceRule? rule) {
    return rule == null || rule.isNone ? null : rule;
  }

  @override
  Widget build(BuildContext context) {
    final bool isSheet = widget.isSheet;
    final List<TaskContextAction> inlineActions = widget.inlineActions;
    final Widget popoverHeader = isSheet
        ? AxiSheetHeader(
            title: Text(context.l10n.calendarEditTaskTitle),
            onClose: _handleCancel,
            showCloseButton: false,
            actions: [
              if (inlineActions.isNotEmpty)
                _EditTaskActionsMenu(
                  controller: _taskActionsController,
                  actions: inlineActions,
                ),
            ],
          )
        : ValueListenableBuilder<TextEditingValue>(
            valueListenable: _titleController,
            builder: (context, value, _) {
              final bool canSave = _validateEditedTitle(value.text) == null;
              return AxiSheetHeader(
                title: Text(context.l10n.calendarEditTaskTitle),
                onClose: _handleCancel,
                showCloseButton: false,
                actions: [
                  AxiIconButton.outline(
                    iconData: Icons.check,
                    semanticLabel: context.l10n.commonSave,
                    tooltip: context.l10n.commonSave,
                    onPressed: canSave && _pendingSave == null
                        ? _handleSave
                        : null,
                    color: calendarPrimaryColor,
                  ),
                  AxiIconButton.outline(
                    iconData: Icons.close,
                    semanticLabel: context.l10n.calendarCloseTooltip,
                    tooltip: context.l10n.calendarCloseTooltip,
                    onPressed: _pendingSave == null ? _handleCancel : null,
                    color: calendarSubtitleColor,
                  ),
                ],
              );
            },
          );
    final double surfaceRadius = context.radii.container;
    final BorderRadius radius = isSheet
        ? BorderRadius.vertical(top: Radius.circular(surfaceRadius))
        : BorderRadius.circular(surfaceRadius);
    final Color background = context.colorScheme.card;
    final List<BoxShadow>? boxShadow = isSheet ? null : calendarElevation3;
    final CalendarMethod? method = widget.collectionMethod;
    final CalendarIcsMeta? icsMeta = widget.task.icsMeta;
    final List<CalendarRawProperty> rawProperties =
        icsMeta?.rawProperties ?? _emptyRawProperties;
    final int? sequence = icsMeta?.sequence;
    final bool showInvitationStatus = hasInvitationStatusData(
      method: method,
      sequence: sequence,
      rawProperties: rawProperties,
    );
    final bool showImportedParticipants =
        icsMeta?.organizer != null || icsMeta?.attendees.isNotEmpty == true;
    final bool showDiagnostics = hasIcsDiagnosticsData(icsMeta);
    Widget buildBody({required double keyboardInset}) {
      final double scrollTopPadding = isSheet
          ? context.spacing.s
          : context.spacing.m;
      final bool showOccurrenceScope =
          widget.task.isOccurrence && widget.onOccurrenceUpdated != null;
      Widget actionRow() {
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: _titleController,
          builder: (context, value, _) {
            final bool canSave = _validateEditedTitle(value.text) == null;
            return _EditTaskActionsRow(
              task: widget.task,
              onDelete: () {
                widget.onTaskDeleted(widget.task.id);
                _dismiss();
              },
              onCancel: _handleCancel,
              onSave: _handleSave,
              canSave: canSave && _pendingSave == null,
              saving: _pendingSave != null,
              showDelete: true,
            );
          },
        );
      }

      final Widget footerActionRow = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_invalidTimeSlot) ...[
            AxiErrorText(context.l10n.calendarTimeZoneInvalidSlot),
            SizedBox(height: context.spacing.s),
          ],
          if (_saveFailure case final failure?) ...[
            AxiErrorText(failure.resolve(context.l10n)),
            SizedBox(height: context.spacing.s),
          ],
          if (_taskUnavailable) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                context.l10n.calendarTaskUnavailable,
                style: context.textTheme.small.copyWith(
                  color: context.colorScheme.destructive,
                ),
              ),
            ),
            SizedBox(height: context.spacing.s),
          ],
          actionRow(),
        ],
      );
      final basicSections = <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _EditTaskTitleField(
              controller: _titleController,
              validator: _validateEditedTitle,
              onChanged: _handleTitleChanged,
              focusNode: _titleFocusNode,
              autovalidateMode: AutovalidateMode.disabled,
              enabled: true,
            ),
            SizedBox(height: context.spacing.s),
            _EditTaskCompletionToggle(
              value: _isCompleted,
              enabled: true,
              onChanged: (value) => _updateDraft(() {
                _markTouched(_TaskEditField.completion);
                _isCompleted = value;
              }),
            ),
          ],
        ),
        if (showOccurrenceScope)
          _EditTaskOccurrenceScopeSection(
            scope: _occurrenceScope,
            enabled: true,
            onChanged: (scope) => setState(() => _occurrenceScope = scope),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TaskSectionHeader(title: context.l10n.calendarPriorityLabel),
            SizedBox(height: context.spacing.s),
            _EditTaskPriorityRow(
              isImportant: _isImportant,
              isUrgent: _isUrgent,
              enabled: true,
              onImportantChanged: (value) => _updateDraft(() {
                _markTouched(_TaskEditField.priority);
                _isImportant = value;
              }),
              onUrgentChanged: (value) => _updateDraft(() {
                _markTouched(_TaskEditField.priority);
                _isUrgent = value;
              }),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TaskSectionHeader(title: context.l10n.calendarTaskDetailsSection),
            SizedBox(height: context.spacing.s),
            _EditTaskDescriptionField(
              controller: _descriptionController,
              onChanged: _handleDescriptionChanged,
              validator: _validateEditedDescription,
              enabled: true,
            ),
            SizedBox(height: context.spacing.m),
            _EditTaskLocationField(
              controller: _locationController,
              locationHelper: widget.locationHelper,
              onChanged: _handleLocationChanged,
              enabled: true,
            ),
          ],
        ),
      ];
      if (isSheet) {
        return ShadForm(
          key: _formKey,
          autovalidateMode: ShadAutovalidateMode.disabled,
          fieldIdSeparator: null,
          child: AxiSheetScaffold.sections(
            header: popoverHeader,
            footer: footerActionRow,
            sections: [
              if (context.designMode.isRefined)
                for (final section in basicSections)
                  AxiSheetSection(child: section)
              else ...[
                AxiSheetSection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _EditTaskTitleField(
                        controller: _titleController,
                        validator: _validateEditedTitle,
                        onChanged: _handleTitleChanged,
                        focusNode: _titleFocusNode,
                        autovalidateMode: AutovalidateMode.disabled,
                        enabled: true,
                      ),
                      if (showOccurrenceScope) ...[
                        SizedBox(height: context.spacing.m),
                        _EditTaskOccurrenceScopeSection(
                          scope: _occurrenceScope,
                          enabled: true,
                          onChanged: (scope) =>
                              setState(() => _occurrenceScope = scope),
                        ),
                      ] else ...[
                        SizedBox(height: context.spacing.s),
                        _EditTaskPriorityRow(
                          isImportant: _isImportant,
                          isUrgent: _isUrgent,
                          enabled: true,
                          onImportantChanged: (value) => _updateDraft(() {
                            _markTouched(_TaskEditField.priority);
                            _isImportant = value;
                          }),
                          onUrgentChanged: (value) => _updateDraft(() {
                            _markTouched(_TaskEditField.priority);
                            _isUrgent = value;
                          }),
                        ),
                        SizedBox(height: context.spacing.s),
                        _EditTaskCompletionToggle(
                          value: _isCompleted,
                          enabled: true,
                          onChanged: (value) => _updateDraft(() {
                            _markTouched(_TaskEditField.completion);
                            _isCompleted = value;
                          }),
                        ),
                        SizedBox(height: context.spacing.s),
                        _EditTaskDescriptionField(
                          controller: _descriptionController,
                          onChanged: _handleDescriptionChanged,
                          validator: _validateEditedDescription,
                          enabled: true,
                        ),
                        SizedBox(height: context.spacing.s),
                        _EditTaskLocationField(
                          controller: _locationController,
                          locationHelper: widget.locationHelper,
                          onChanged: _handleLocationChanged,
                          enabled: true,
                        ),
                      ],
                    ],
                  ),
                ),
                if (showOccurrenceScope)
                  AxiSheetSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _EditTaskPriorityRow(
                          isImportant: _isImportant,
                          isUrgent: _isUrgent,
                          enabled: true,
                          onImportantChanged: (value) => _updateDraft(() {
                            _markTouched(_TaskEditField.priority);
                            _isImportant = value;
                          }),
                          onUrgentChanged: (value) => _updateDraft(() {
                            _markTouched(_TaskEditField.priority);
                            _isUrgent = value;
                          }),
                        ),
                        SizedBox(height: context.spacing.s),
                        _EditTaskCompletionToggle(
                          value: _isCompleted,
                          enabled: true,
                          onChanged: (value) => _updateDraft(() {
                            _markTouched(_TaskEditField.completion);
                            _isCompleted = value;
                          }),
                        ),
                        SizedBox(height: context.spacing.s),
                        _EditTaskDescriptionField(
                          controller: _descriptionController,
                          onChanged: _handleDescriptionChanged,
                          validator: _validateEditedDescription,
                          enabled: true,
                        ),
                        SizedBox(height: context.spacing.s),
                        _EditTaskLocationField(
                          controller: _locationController,
                          locationHelper: widget.locationHelper,
                          onChanged: _handleLocationChanged,
                          enabled: true,
                        ),
                      ],
                    ),
                  ),
              ],
              AxiSheetSection(
                child: TaskChecklist(
                  controller: _checklistController,
                  enabled: true,
                  showDivider: false,
                ),
              ),
              AxiSheetSection(
                child: _EditTaskScheduleSection(
                  startFocusNode: _scheduleFocusNode,
                  allowClear: _canClearSchedule,
                  floating: widget.task.hasFloatingSchedule,
                  start: _startTime,
                  end: _endTime,
                  onStartChanged: _handleStartChanged,
                  onEndChanged: _handleEndChanged,
                  enabled: true,
                ),
              ),
              AxiSheetSection(
                child: _EditTaskDeadlineField(
                  focusNode: _deadlineFocusNode,
                  deadline: _deadline,
                  onChanged: _handleDeadlineChanged,
                  enabled: true,
                ),
              ),
              AxiSheetSection(
                child: CalendarItemReminderField<B>(
                  kind: ReminderKind.task,
                  itemId: widget.task.baseId,
                  start: _startTime,
                  deadline: _deadline,
                ),
              ),
              AxiSheetSection(
                child: TaskRecurrenceSection(
                  title: context.l10n.calendarRepeatLabel,
                  value: _recurrence,
                  onChanged: _handleRecurrenceChanged,
                  referenceStart: _recurrenceReferenceStart,
                  fallbackWeekday: _recurrenceFallbackWeekday,
                  spacing: context.spacing.xs,
                  chipSpacing: context.spacing.xs,
                  chipRunSpacing: context.spacing.xs,
                  weekdaySpacing: context.spacing.s,
                  advancedSectionSpacing: context.spacing.m,
                  endSpacing: context.spacing.m,
                  fieldGap: context.spacing.m,
                  enabled: true,
                ),
              ),
              AxiSheetSection(
                child: CalendarCategoriesField(
                  controller: _metadata,
                  enabled: true,
                ),
              ),
              AxiSheetSection(
                child: CalendarLinkGeoFields(
                  controller: _metadata,
                  enabled: true,
                ),
              ),
              if (showInvitationStatus || showImportedParticipants)
                AxiSheetSection(
                  child: CalendarInvitationStatusField(
                    method: method,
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
              AxiSheetSection(
                child: _TaskCriticalPathMembership<B>(task: widget.task),
              ),
            ],
          ),
        );
      }
      final EdgeInsets bodyHorizontalPadding = EdgeInsets.symmetric(
        horizontal: context.spacing.m,
      );

      final Widget form = ShadForm(
        key: _formKey,
        autovalidateMode: ShadAutovalidateMode.disabled,
        fieldIdSeparator: null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            popoverHeader,
            Flexible(
              fit: FlexFit.loose,
              child: ClipRect(
                child: ScrollNotificationObserver(
                  child: _EditTaskScrollBridge(
                    scrollController: _contentScrollController,
                    parentScrollController: widget.parentScrollController,
                    child: SingleChildScrollView(
                      controller: _contentScrollController,
                      padding: EdgeInsets.only(top: scrollTopPadding),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.manual,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final child in <Widget>[
                            if (context.designMode.isRefined) ...[
                              for (
                                var index = 0;
                                index < basicSections.length;
                                index++
                              ) ...[
                                if (index != 0) ...[
                                  SizedBox(height: context.spacing.m),
                                  const AxiSheetSectionDivider(),
                                  SizedBox(height: context.spacing.m),
                                ],
                                basicSections[index],
                              ],
                            ] else ...[
                              _EditTaskTitleField(
                                controller: _titleController,
                                validator: _validateEditedTitle,
                                onChanged: _handleTitleChanged,
                                focusNode: _titleFocusNode,
                                autovalidateMode: AutovalidateMode.disabled,
                                enabled: true,
                              ),
                              if (showOccurrenceScope) ...[
                                SizedBox(height: context.spacing.m),
                                _EditTaskOccurrenceScopeSection(
                                  scope: _occurrenceScope,
                                  enabled: true,
                                  onChanged: (scope) =>
                                      setState(() => _occurrenceScope = scope),
                                ),
                                SizedBox(height: context.spacing.m),
                                const AxiSheetSectionDivider(),
                                SizedBox(height: context.spacing.m),
                              ] else
                                SizedBox(height: context.spacing.s),
                              _EditTaskPriorityRow(
                                isImportant: _isImportant,
                                isUrgent: _isUrgent,
                                enabled: true,
                                onImportantChanged: (value) => _updateDraft(() {
                                  _markTouched(_TaskEditField.priority);
                                  _isImportant = value;
                                }),
                                onUrgentChanged: (value) => _updateDraft(() {
                                  _markTouched(_TaskEditField.priority);
                                  _isUrgent = value;
                                }),
                              ),
                              SizedBox(height: context.spacing.s),
                              _EditTaskCompletionToggle(
                                value: _isCompleted,
                                enabled: true,
                                onChanged: (value) => _updateDraft(() {
                                  _markTouched(_TaskEditField.completion);
                                  _isCompleted = value;
                                }),
                              ),
                              SizedBox(
                                height: context.designMode.isRefined
                                    ? context.spacing.m
                                    : context.spacing.s,
                              ),
                              _EditTaskDescriptionField(
                                controller: _descriptionController,
                                onChanged: _handleDescriptionChanged,
                                validator: _validateEditedDescription,
                                enabled: true,
                              ),
                              SizedBox(
                                height: context.designMode.isRefined
                                    ? context.spacing.m
                                    : context.spacing.s,
                              ),
                              _EditTaskLocationField(
                                controller: _locationController,
                                locationHelper: widget.locationHelper,
                                onChanged: _handleLocationChanged,
                                enabled: true,
                              ),
                            ],
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            TaskChecklist(
                              controller: _checklistController,
                              enabled: true,
                              showDivider: false,
                            ),
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            _EditTaskScheduleSection(
                              startFocusNode: _scheduleFocusNode,
                              allowClear: _canClearSchedule,
                              floating: widget.task.hasFloatingSchedule,
                              start: _startTime,
                              end: _endTime,
                              onStartChanged: _handleStartChanged,
                              onEndChanged: _handleEndChanged,
                              enabled: true,
                            ),
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            _EditTaskDeadlineField(
                              focusNode: _deadlineFocusNode,
                              deadline: _deadline,
                              onChanged: _handleDeadlineChanged,
                              enabled: true,
                            ),
                            ...[
                              SizedBox(height: context.spacing.m),
                              const AxiSheetSectionDivider(),
                              SizedBox(height: context.spacing.m),
                              CalendarItemReminderField<B>(
                                kind: ReminderKind.task,
                                itemId: widget.task.baseId,
                                start: _startTime,
                                deadline: _deadline,
                              ),
                            ],
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            TaskRecurrenceSection(
                              title: context.l10n.calendarRepeatLabel,
                              value: _recurrence,
                              onChanged: _handleRecurrenceChanged,
                              referenceStart: _recurrenceReferenceStart,
                              fallbackWeekday: _recurrenceFallbackWeekday,
                              spacing: context.spacing.xs,
                              chipSpacing: context.spacing.xs,
                              chipRunSpacing: context.spacing.xs,
                              weekdaySpacing: context.spacing.s,
                              advancedSectionSpacing: context.spacing.m,
                              endSpacing: context.spacing.m,
                              fieldGap: context.spacing.m,
                              enabled: true,
                            ),
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            CalendarCategoriesField(
                              controller: _metadata,
                              enabled: true,
                            ),
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            CalendarLinkGeoFields(
                              controller: _metadata,
                              enabled: true,
                            ),
                            if (showInvitationStatus ||
                                showImportedParticipants) ...[
                              SizedBox(height: context.spacing.m),
                              const AxiSheetSectionDivider(),
                              SizedBox(height: context.spacing.m),
                              CalendarInvitationStatusField(
                                method: method,
                                sequence: sequence,
                                rawProperties: rawProperties,
                                organizer: icsMeta?.organizer,
                                attendees: icsMeta?.attendees ?? const [],
                              ),
                            ],
                            if (_attachments.isNotEmpty) ...[
                              SizedBox(height: context.spacing.m),
                              const AxiSheetSectionDivider(),
                              SizedBox(height: context.spacing.m),
                              CalendarAttachmentsField(
                                attachments: _attachments,
                              ),
                            ],
                            if (showDiagnostics) ...[
                              SizedBox(height: context.spacing.m),
                              const AxiSheetSectionDivider(),
                              SizedBox(height: context.spacing.m),
                              CalendarIcsDiagnosticsSection(icsMeta: icsMeta),
                            ],
                            SizedBox(height: context.spacing.m),
                            const AxiSheetSectionDivider(),
                            SizedBox(height: context.spacing.m),
                            _TaskCriticalPathMembership<B>(task: widget.task),
                          ])
                            AxiSheetBodyItem(
                              horizontalPadding: bodyHorizontalPadding,
                              child: child,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: isSheet ? keyboardInset : 0),
              child: footerActionRow,
            ),
          ],
        ),
      );

      if (!isSheet) {
        return form;
      }

      return form;
    }

    final editor = LayoutBuilder(
      builder: (context, constraints) {
        final double resolvedMaxHeight = isSheet && constraints.hasBoundedHeight
            ? constraints.maxHeight
            : constraints.hasBoundedHeight &&
                  constraints.maxHeight < widget.maxHeight
            ? constraints.maxHeight
            : widget.maxHeight;
        final mediaQuery = MediaQuery.of(context);
        final double keyboardInset = mediaQuery.viewInsets.bottom;
        final BoxBorder? popoverBorder = isSheet
            ? null
            : Border.fromBorderSide(
                context.borderSide.copyWith(color: calendarBorderColor),
              );
        final Widget surfaceBody = ValueListenableBuilder<int>(
          valueListenable: _popoverBodyRevision,
          builder: (context, _, _) {
            return buildBody(keyboardInset: keyboardInset);
          },
        );
        final Widget surfaced = _TaskPopoverSurface(
          width: isSheet ? double.infinity : calendarTaskPopoverWidth,
          constraints: BoxConstraints(
            maxHeight: resolvedMaxHeight,
            minWidth: _taskPopoverMinWidth,
          ),
          radius: radius,
          background: background,
          border: popoverBorder,
          boxShadow: boxShadow ?? const <BoxShadow>[],
          child: surfaceBody,
        );

        if (isSheet) {
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: resolvedMaxHeight),
            child: surfaceBody,
          );
        }
        return surfaced;
      },
    );
    final surfaces = isSheet
        ? AxiSurfaceScope.maybeControllerOf(context)
        : null;
    return ListenableBuilder(
      listenable: Listenable.merge([surfaces?.canPopNotifier]),
      builder: (context, child) {
        final menuOpen = surfaces?.hasOpenSurface == true;
        return PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || menuOpen) return;
            unawaited(_handlePassiveClose());
          },
          child: child!,
        );
      },
      child: ExcludeFocus(
        excluding: _pendingSave != null,
        child: AbsorbPointer(
          absorbing: _pendingSave != null,
          child: CalendarDateInputClock(
            timeZone: _inputTimeZone,
            child: editor,
          ),
        ),
      ),
    );
  }

  void _handleTitleChanged(String value) {
    _markTouched(_TaskEditField.title);
  }

  void _handleDescriptionChanged(String value) {
    _markTouched(_TaskEditField.description);
  }

  void _handleLocationChanged(String value) {
    _markTouched(_TaskEditField.location);
  }

  CalendarDateTime? _recurrenceSource(CalendarTask task) {
    final source = const CalendarIcsCodec().schedulingTaskStart(
      task,
      widget.collection,
    );
    if (source == null || source.isAllDay || source.isFloating) return null;
    return source.tzid != null || (task.hasRecurrenceData && source.value.isUtc)
        ? source
        : null;
  }

  DateTime? _recurrenceClock(DateTime? instant, CalendarDateTime? source) {
    if (instant == null || source == null) return _startTime;
    return const CalendarIcsCodec()
            .schedulingWallTimeForSource(
              instant: instant,
              source: source,
              collection: widget.collection,
            )
            ?.wallTime ??
        _startTime;
  }

  DateTime? get _recurrenceReferenceStart => _recurrenceClock(
    _resolveInput(_startTime, floating: widget.task.hasFloatingSchedule),
    _recurrenceSource(widget.task),
  );

  int get _recurrenceFallbackWeekday =>
      _recurrenceReferenceStart?.weekday ?? DateTime.now().weekday;

  void _handleStartChanged(DateTime? value) {
    if (value == null && !_canClearSchedule) return;
    if (value?.copyWith(isUtc: true) == _startTime?.copyWith(isUtc: true)) {
      return;
    }
    if (value != null &&
        !widget.task.hasFloatingSchedule &&
        _inputTimeZone.resolveSlot(value) == null) {
      return;
    }
    _updateDraft(() {
      _markTouched(_TaskEditField.schedule);
      final DateTime? previousStart = _startTime;
      final DateTime? previousEnd = _endTime;
      _startTime = value;
      _endTime = shiftEndTimeWithStart(
        previousStart: previousStart,
        previousEnd: previousEnd,
        nextStart: value,
        timeZone: widget.task.hasFloatingSchedule ? null : _inputTimeZone,
      );
      if (value == null) {
        return;
      }
      _recurrence = _normalizeRecurrence(_recurrence);
    });
  }

  void _handleEndChanged(DateTime? value) {
    if (value?.copyWith(isUtc: true) == _endTime?.copyWith(isUtc: true)) {
      return;
    }
    _updateDraft(() {
      _markTouched(_TaskEditField.schedule);
      _endTime = clampEndTime(
        start: _startTime,
        end: value,
        timeZone: widget.task.hasFloatingSchedule ? null : _inputTimeZone,
      );
      if (_endTime == null) {
        return;
      }
      _recurrence = _normalizeRecurrence(_recurrence);
    });
  }

  void _handleDeadlineChanged(DateTime? value) {
    _updateDraft(() {
      _markTouched(_TaskEditField.deadline);
      _deadline = value;
    });
  }

  void _handleRecurrenceChanged(RecurrenceFormValue next) {
    _updateDraft(() {
      _markTouched(_TaskEditField.recurrence);
      _recurrence = _normalizeRecurrence(next);
    });
  }

  RecurrenceFormValue _normalizeRecurrence(RecurrenceFormValue value) {
    return value.normalizeLimitFields();
  }

  Future<void> _handleSave() async {
    if (await _saveChanges() && mounted) {
      _dismiss();
    }
  }

  Future<bool> _saveChanges() {
    final pending = _pendingSave;
    if (pending != null) return pending;
    late final Future<bool> operation;
    operation = _persistChanges().whenComplete(() {
      if (mounted && identical(_pendingSave, operation)) {
        setState(() => _pendingSave = null);
      }
    });
    setState(() {
      _pendingSave = operation;
      _saveFailure = null;
    });
    return operation;
  }

  bool _acceptSaveResult(CalendarFailure? failure) {
    if (!mounted) return false;
    if (failure == null) return true;
    setState(() => _saveFailure = failure);
    return false;
  }

  String? _validateEditedTitle(String? value) =>
      !_isTouched(_TaskEditField.title) || value == widget.task.title
      ? null
      : TaskTitleValidation.validate(value ?? '', context.l10n);

  String? _validateEditedDescription(String? value) =>
      !_isTouched(_TaskEditField.description) ||
          value == (widget.task.description ?? '')
      ? null
      : TaskTitleValidation.validateDescription(value, context.l10n);

  Future<bool> _persistChanges() async {
    _checklistController.commitPendingEntry();
    final bool isOccurrenceEdit =
        widget.task.isOccurrence && widget.onOccurrenceUpdated != null;
    if (!(_formKey.currentState?.validate() ?? false)) {
      _titleFocusNode.requestFocus();
      return false;
    }
    if (!_metadata.validate()) return false;
    if (!_hasUnsavedChanges && _saveFailure == null) return true;

    final CalendarTask? baseTask = _resolveLatestTaskSnapshot();
    if (baseTask == null ||
        (isOccurrenceEdit && _resolveLatestSeriesSnapshot() == null)) {
      setState(() => _taskUnavailable = true);
      return false;
    }
    final bool titleTouched = _isTouched(_TaskEditField.title);
    final String nextTitle = _titleController.text.trim();
    final String title = titleTouched ? nextTitle : baseTask.title;

    final bool priorityTouched = _isTouched(_TaskEditField.priority);
    final TaskPriority nextPriority = _draftPriority;
    final TaskPriority? priority = priorityTouched
        ? nextPriority
        : baseTask.priority;

    final inputTask = _taskForInput(baseTask);
    final bool scheduleTouched = _isTouched(_TaskEditField.schedule);
    final bool startChanged =
        scheduleTouched && _startTime != inputTask.scheduledTime;
    final bool endChanged =
        scheduleTouched && _endTime != _taskEndTime(inputTask);
    final bool deadlineTouched = _isTouched(_TaskEditField.deadline);
    final resolved = const CalendarIcsCodec().resolveRetainedTaskDates(
      baseTask,
      widget.collection,
    );
    final start = startChanged
        ? _resolveInput(_startTime, floating: baseTask.hasFloatingSchedule)
        : resolved.scheduledTime;
    final end = endChanged
        ? _resolveInput(_endTime, floating: baseTask.hasFloatingSchedule)
        : resolved.effectiveEndDate;
    final changedDeadline = deadlineTouched
        ? _resolveInput(_deadline, floating: baseTask.hasFloatingDeadline)
        : baseTask.deadline;
    if ((startChanged && _startTime != null && start == null) ||
        (endChanged && _endTime != null && end == null) ||
        (deadlineTouched && _deadline != null && changedDeadline == null) ||
        ((startChanged || endChanged) &&
            start != null &&
            end != null &&
            !end.isAfter(start))) {
      setState(() => _invalidTimeSlot = true);
      return false;
    }
    if (_invalidTimeSlot) setState(() => _invalidTimeSlot = false);
    final scheduledTime = startChanged || isOccurrenceEdit
        ? start
        : baseTask.scheduledTime;
    final endDate = endChanged || isOccurrenceEdit ? end : baseTask.endDate;
    final duration = startChanged || endChanged
        ? (start == null || end == null ? null : end.difference(start))
        : baseTask.duration;
    final bool recurrenceTouched = _isTouched(_TaskEditField.recurrence);
    final recurrenceSource = _recurrenceSource(baseTask);
    var authoringZone = recurrenceSource?.tzid;
    if (recurrenceSource != null &&
        recurrenceSource.value.isUtc &&
        authoringZone == null) {
      authoringZone = 'UTC';
    }
    final createZonedSeries =
        !isOccurrenceEdit &&
        recurrenceTouched &&
        _recurrence.isActive &&
        !baseTask.hasRecurrenceData &&
        !baseTask.hasFloatingSchedule &&
        start != null;
    if (createZonedSeries && authoringZone == null) {
      authoringZone =
          _inputTimeZone.id ??
          await resolveCalendarDeviceTimeZone(
            context,
            wallTime: _startTime ?? _inputTimeZone.display(start),
          );
      if (!mounted || authoringZone == null) return false;
    }
    final recurrenceAnchor =
        _recurrenceClock(start, recurrenceSource) ??
        inputTask.scheduledTime ??
        _inputTimeZone.display(DateTime.now());
    final RecurrenceRule? nextRecurrence =
        recurrenceTouched && _recurrence.isActive
        ? _recurrence.normalizeLimitFields().toRule(
            start: recurrenceAnchor,
            recurrenceTimeZone: authoringZone,
          )
        : null;
    final RecurrenceRule? recurrence = recurrenceTouched
        ? (nextRecurrence?.isNone == true ? null : nextRecurrence)
        : baseTask.recurrence;

    final bool descriptionTouched = _isTouched(_TaskEditField.description);
    final String descriptionText = _descriptionController.text.trim();
    final String? nextDescription = descriptionText.isEmpty
        ? null
        : descriptionText;
    final String? description = descriptionTouched
        ? nextDescription
        : baseTask.description;
    final bool locationTouched = _isTouched(_TaskEditField.location);
    final String locationText = _locationController.text.trim();
    final String? nextLocation = locationText.isEmpty ? null : locationText;
    final String? location = locationTouched ? nextLocation : baseTask.location;
    final deadline = changedDeadline;
    final bool completionTouched = _isTouched(_TaskEditField.completion);
    final bool nextIsCompleted = _isCompleted;
    final bool isCompleted = completionTouched
        ? nextIsCompleted
        : baseTask.isCompleted;
    final bool checklistTouched = _isTouched(_TaskEditField.checklist);
    final List<TaskChecklistItem> checklistItems = _checklistController.items
        .toList();
    final List<TaskChecklistItem> checklist = checklistTouched
        ? checklistItems
        : baseTask.checklist;

    final CalendarIcsMeta? icsMeta = _metadata.applyTo(baseTask.icsMeta);

    final CalendarTask updatedTask = baseTask.copyWith(
      title: title,
      description: description,
      location: location,
      scheduledTime: scheduledTime,
      duration: duration,
      endDate: endDate,
      deadline: deadline,
      priority: priority,
      isCompleted: isCompleted,
      recurrence: recurrence,
      checklist: checklist,
      reminders: baseTask.reminders,
      icsMeta: icsMeta,
    );

    if (isOccurrenceEdit) {
      if (scheduleTouched || checklistTouched || completionTouched) {
        final failure = await widget.onOccurrenceUpdated!(
          updatedTask,
          _occurrenceScope,
          scheduleTouched: scheduleTouched,
          checklistTouched: checklistTouched,
          completionTouched: completionTouched,
        );
        if (!_acceptSaveResult(failure)) return false;
      }

      if (!mounted) return false;
      final CalendarTask? seriesTask = _resolveLatestSeriesSnapshot();
      if (seriesTask != null) {
        final CalendarIcsMeta? seriesIcsMeta = _metadata.applyTo(
          seriesTask.icsMeta,
        );
        final CalendarTask seriesFieldsUpdate = seriesTask.copyWith(
          title: titleTouched ? nextTitle : seriesTask.title,
          description: descriptionTouched
              ? nextDescription
              : seriesTask.description,
          location: locationTouched ? nextLocation : seriesTask.location,
          deadline: deadlineTouched ? deadline : seriesTask.deadline,
          priority: priorityTouched ? nextPriority : seriesTask.priority,
          isCompleted: seriesTask.isCompleted,
          checklist: checklistTouched ? checklistItems : seriesTask.checklist,
          recurrence: recurrenceTouched
              ? (nextRecurrence?.isNone == true ? null : nextRecurrence)
              : seriesTask.recurrence,
          reminders: seriesTask.reminders,
          icsMeta: seriesIcsMeta,
        );

        if (seriesFieldsUpdate != seriesTask) {
          final CalendarTask seriesUpdate = _withPendingOccurrenceOverride(
            seriesTask: seriesFieldsUpdate,
            occurrenceTask: updatedTask,
            scope: _occurrenceScope,
            scheduleTouched: scheduleTouched,
            checklistTouched: checklistTouched,
            completionTouched: completionTouched,
          );
          if (!_acceptSaveResult(await widget.onTaskUpdated(seriesUpdate))) {
            return false;
          }
        }
      } else {
        setState(() => _taskUnavailable = true);
        return false;
      }
    } else {
      final taskToSave = createZonedSeries
          ? const CalendarIcsCodec()
                .withNewTaskSchedule(
                  updatedTask.copyWith(scheduledTime: start, endDate: end),
                  recurrenceTimeZone: authoringZone,
                  collection: widget.collection,
                )
                .copyWith(deadline: updatedTask.deadline)
          : updatedTask;
      if (!_acceptSaveResult(await widget.onTaskUpdated(taskToSave))) {
        return false;
      }
    }
    if (!mounted) return false;
    if (context.designMode.isRefined) {
      FeedbackSystem.showSuccess(context, context.l10n.transferSaved);
    }
    return true;
  }

  void _handleCancel() {
    if (_pendingSave != null) return;
    _dismiss();
  }
}

class _EditTaskScrollBridge extends StatelessWidget {
  const _EditTaskScrollBridge({
    required this.scrollController,
    required this.parentScrollController,
    required this.child,
  });

  final ScrollController scrollController;
  final ScrollController? parentScrollController;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: NotificationListener<OverscrollNotification>(
        onNotification: _handleOverscroll,
        child: child,
      ),
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) {
      return;
    }
    final ScrollController? parent = parentScrollController;
    if (parent == null || !parent.hasClients || !scrollController.hasClients) {
      return;
    }
    final ScrollPosition childPosition = scrollController.position;
    if (!childPosition.hasPixels || !childPosition.hasContentDimensions) {
      return;
    }
    final double delta = event.scrollDelta.dy;
    final bool pushingPastTop =
        delta < 0 && childPosition.pixels <= childPosition.minScrollExtent;
    final bool pushingPastBottom =
        delta > 0 && childPosition.pixels >= childPosition.maxScrollExtent;
    if (!pushingPastTop && !pushingPastBottom) {
      return;
    }
    _scrollParentBy(delta);
  }

  bool _handleOverscroll(OverscrollNotification notification) {
    if (notification.depth != 0 ||
        parentScrollController == null ||
        !scrollController.hasClients) {
      return false;
    }
    final ScrollPosition childPosition = scrollController.position;
    if (!childPosition.hasPixels || !childPosition.hasContentDimensions) {
      return false;
    }
    final bool pushingPastTop =
        notification.overscroll < 0 &&
        childPosition.pixels <= childPosition.minScrollExtent;
    final bool pushingPastBottom =
        notification.overscroll > 0 &&
        childPosition.pixels >= childPosition.maxScrollExtent;
    if (!pushingPastTop && !pushingPastBottom) {
      return false;
    }
    _scrollParentBy(notification.overscroll);
    return false;
  }

  void _scrollParentBy(double delta) {
    final ScrollController? parent = parentScrollController;
    if (parent == null || !parent.hasClients) {
      return;
    }
    final ScrollPosition parentPosition = parent.position;
    final double targetOffset = (parentPosition.pixels + delta).clamp(
      parentPosition.minScrollExtent,
      parentPosition.maxScrollExtent,
    );
    if (targetOffset == parentPosition.pixels) {
      return;
    }
    parent.jumpTo(targetOffset);
  }
}

class _TaskPopoverSurface extends StatelessWidget {
  const _TaskPopoverSurface({
    required this.child,
    required this.width,
    required this.radius,
    required this.background,
    required this.border,
    required this.boxShadow,
    this.constraints,
  });

  final Widget child;
  final double width;
  final BorderRadius radius;
  final Color background;
  final BoxBorder? border;
  final List<BoxShadow> boxShadow;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          border: border,
          boxShadow: boxShadow,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: constraints ?? const BoxConstraints(),
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    );
  }
}

class _EditTaskActionsMenu extends StatelessWidget {
  const _EditTaskActionsMenu({required this.controller, required this.actions});

  final AxiPopoverController controller;
  final List<TaskContextAction> actions;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
        actions.map((action) => action.enabledListenable).toList(),
      ),
      builder: (context, _) {
        final List<AxiMenuAction> menuActions = actions
            .map(
              (action) => AxiMenuAction(
                key: action.key,
                icon: action.icon,
                label: action.label,
                destructive: action.destructive,
                enabled: action.enabled,
                onPressed: !action.enabled
                    ? null
                    : () {
                        controller.hide();
                        action.onSelected();
                      },
              ),
            )
            .toList(growable: false);
        return AxiPopover(
          controller: controller,
          closeOnTapOutside: true,
          padding: EdgeInsets.zero,
          decoration: ShadDecoration.none,
          shadows: const <BoxShadow>[],
          popover: (context) => AxiMenu(actions: menuActions),
          child: AxiIconButton.outline(
            iconData: Icons.more_vert,
            semanticLabel: context.l10n.commonMoreOptions,
            tooltip: context.l10n.commonMoreOptions,
            onPressed: controller.toggle,
          ),
        );
      },
    );
  }
}

class _EditTaskTitleField extends StatelessWidget {
  const _EditTaskTitleField({
    required this.controller,
    required this.validator,
    required this.onChanged,
    this.focusNode,
    required this.autovalidateMode,
    required this.enabled,
  });

  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final AutovalidateMode autovalidateMode;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskTitleField(
          variant: context.designMode.isRefined
              ? AxiInputVariant.outlined
              : AxiInputVariant.ghost,
          labelText: context.designMode.isRefined
              ? context.l10n.commonTitle
              : null,
          controller: controller,
          focusNode: focusNode,
          autofocus: false,
          hintText: context.designMode.isRefined
              ? ''
              : context.l10n.calendarTaskTitleHint,
          onChanged: onChanged,
          validator: validator,
          autovalidateMode: autovalidateMode,
          textInputAction: TextInputAction.done,
          enabled: enabled,
        ),
        TaskFieldCharacterHint(controller: controller),
      ],
    );
  }
}

class _EditTaskDescriptionField extends StatelessWidget {
  const _EditTaskDescriptionField({
    required this.controller,
    required this.onChanged,
    required this.enabled,
    required this.validator,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) {
    return TaskDescriptionField(
      variant: context.designMode.isRefined
          ? AxiInputVariant.outlined
          : AxiInputVariant.ghost,
      labelText: context.designMode.isRefined
          ? context.l10n.calendarDescriptionLabel
          : null,
      controller: controller,
      onChanged: onChanged,
      hintText: context.designMode.isRefined
          ? ''
          : context.l10n.calendarDescriptionOptionalHint,
      minLines: 2,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      enabled: enabled,
      validator: validator,
    );
  }
}

class _EditTaskLocationField extends StatelessWidget {
  const _EditTaskLocationField({
    required this.controller,
    required this.locationHelper,
    required this.onChanged,
    required this.enabled,
  });

  final TextEditingController controller;
  final LocationAutocompleteHelper locationHelper;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TaskLocationField(
      variant: context.designMode.isRefined
          ? AxiInputVariant.outlined
          : AxiInputVariant.ghost,
      labelText: context.designMode.isRefined
          ? context.l10n.calendarLocationLabel
          : null,
      controller: controller,
      hintText: context.designMode.isRefined
          ? ''
          : context.l10n.calendarLocationOptionalHint,
      textCapitalization: TextCapitalization.words,
      autocomplete: locationHelper,
      onChanged: onChanged,
      enabled: enabled,
    );
  }
}

class _EditTaskScheduleSection extends StatelessWidget {
  const _EditTaskScheduleSection({
    required this.startFocusNode,
    required this.allowClear,
    required this.floating,
    required this.start,
    required this.end,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.enabled,
  });

  final FocusNode startFocusNode;
  final bool allowClear;
  final bool floating;
  final DateTime? start;
  final DateTime? end;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TaskScheduleSection(
      startFocusNode: startFocusNode,
      allowClear: allowClear,
      floating: floating,
      spacing: context.spacing.s,
      start: start,
      end: end,
      onStartChanged: onStartChanged,
      onEndChanged: onEndChanged,
      enabled: enabled,
    );
  }
}

class _EditTaskOccurrenceScopeSection extends StatelessWidget {
  const _EditTaskOccurrenceScopeSection({
    required this.scope,
    required this.onChanged,
    required this.enabled,
  });

  final OccurrenceUpdateScope scope;
  final ValueChanged<OccurrenceUpdateScope> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final TextStyle hintStyle = context.textTheme.muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskSectionHeader(title: context.l10n.calendarOccurrenceScopeTitle),
        SizedBox(height: context.spacing.xxs),
        Text(context.l10n.calendarOccurrenceSeriesScope, style: hintStyle),
        SizedBox(height: context.spacing.s),
        Wrap(
          spacing: context.spacing.s,
          runSpacing: context.spacing.s,
          children: OccurrenceUpdateScope.values
              .map(
                (option) => _OccurrenceScopeChip(
                  label: option.label(context.l10n),
                  isSelected: option == scope,
                  onPressed: enabled ? () => onChanged(option) : null,
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }
}

class _OccurrenceScopeChip extends StatelessWidget {
  const _OccurrenceScopeChip({
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final bool isSelected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AxiButton(
      variant: isSelected ? AxiButtonVariant.primary : AxiButtonVariant.outline,
      selected: isSelected,
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

class _EditTaskDeadlineField extends StatelessWidget {
  const _EditTaskDeadlineField({
    required this.focusNode,
    required this.deadline,
    required this.onChanged,
    required this.enabled,
  });

  final FocusNode focusNode;
  final DateTime? deadline;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskSectionHeader(title: l10n.calendarDeadlineLabel),
        SizedBox(height: context.spacing.xs),
        CalendarDateTimeField(
          focusNode: focusNode,
          value: deadline,
          onChanged: onChanged,
          enabled: enabled,
        ),
      ],
    );
  }
}

class _EditTaskPriorityRow extends StatelessWidget {
  const _EditTaskPriorityRow({
    required this.isImportant,
    required this.isUrgent,
    required this.onImportantChanged,
    required this.onUrgentChanged,
    required this.enabled,
  });

  final bool isImportant;
  final bool isUrgent;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TaskPriorityToggles(
      isImportant: isImportant,
      isUrgent: isUrgent,
      onImportantChanged: enabled ? onImportantChanged : null,
      onUrgentChanged: enabled ? onUrgentChanged : null,
    );
  }
}

class _EditTaskCompletionToggle extends StatelessWidget {
  const _EditTaskCompletionToggle({
    required this.value,
    required this.onChanged,
    required this.enabled,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TaskCompletionToggle(
      value: value,
      onChanged: onChanged,
      enabled: enabled,
    );
  }
}

class _TaskCriticalPathMembership<B extends BaseCalendarBloc>
    extends StatelessWidget {
  const _TaskCriticalPathMembership({required this.task});

  final CalendarTask task;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<B, CalendarState>(
      builder: (context, state) {
        final paths = state.criticalPathsForTask(task);
        return CriticalPathMembershipControls(
          addButton: TaskSecondaryButton(
            label: context.l10n.calendarAddToCriticalPath,
            icon: Icons.route,
            onPressed: () => addTaskToCriticalPath(
              context: context,
              bloc: context.read<B>(),
              task: task,
            ),
          ),
          paths: paths,
          onRemovePath: (pathId) => context.read<B>().add(
            CalendarEvent.criticalPathTaskRemoved(
              pathId: pathId,
              taskId: task.id,
            ),
          ),
        );
      },
    );
  }
}

class _EditTaskActionsRow extends StatelessWidget {
  const _EditTaskActionsRow({
    required this.task,
    required this.onDelete,
    required this.onCancel,
    required this.onSave,
    required this.canSave,
    required this.saving,
    required this.showDelete,
  });

  final CalendarTask task;
  final VoidCallback onDelete;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final bool canSave;
  final bool saving;
  final bool showDelete;

  @override
  Widget build(BuildContext context) {
    return AxiSheetActions(
      gap: context.spacing.s,
      children: [
        if (showDelete)
          TaskDestructiveButton(
            label: context.l10n.commonDelete,
            onPressed: saving ? null : onDelete,
          ),
        const Spacer(),
        TaskSecondaryButton(
          label: context.l10n.commonCancel,
          onPressed: saving ? null : onCancel,
        ),
        TaskPrimaryButton(
          label: context.l10n.commonSave,
          onPressed: canSave ? onSave : null,
        ),
      ],
    );
  }
}
