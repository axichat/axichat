// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_meta_utils.dart';
import 'package:axichat/src/calendar/view/calendar_export_saver.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:axichat/src/calendar/models/calendar_ics_raw.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_date_time.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_target.dart';
import 'package:axichat/src/calendar/view/grid/calendar_layout.dart';
import 'package:axichat/src/calendar/view/grid/calendar_task_title_hover_reporter.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/shell/calendar_navigation.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_drag_onboarding.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_search.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/sidebar/calendar_sidebar_controller.dart';
import 'package:axichat/src/calendar/view/sidebar/calendar_sidebar_draggable.dart';
import 'package:axichat/src/calendar/view/sidebar/critical_path_panel.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_categories_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_date_time_field.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_time_zone_field.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_link_geo_fields.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_task_list_tile.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_task_sheet_actions.dart';
import 'package:axichat/src/calendar/view/tasks/edit_task_dropdown.dart';
import 'package:axichat/src/calendar/view/tasks/location_autocomplete.dart';
import 'package:axichat/src/calendar/view/tasks/recurrence_editor.dart';
import 'package:axichat/src/calendar/view/tasks/reminder_preferences_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist.dart';
import 'package:axichat/src/calendar/view/tasks/task_checklist_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_draft_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_edit_session_tracker.dart';
import 'package:axichat/src/calendar/view/tasks/task_field_character_hint.dart';
import 'package:axichat/src/calendar/view/tasks/task_form_section.dart';
import 'package:axichat/src/calendar/view/tasks/task_popover_controller.dart';
import 'package:axichat/src/calendar/view/tasks/task_text_field.dart';
import 'package:axichat/src/calendar/view/tasks/task_tile_surface.dart';
import 'package:axichat/src/calendar/view/tasks/task_title_validation.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show
        ParentData,
        BoxHitTestResult,
        ContainerParentDataMixin,
        ContainerRenderObjectMixin,
        RenderBox,
        RenderObject,
        RenderProxySliver,
        RenderSliver,
        RenderSliverHelpers,
        RenderProxyBox,
        SliverConstraints,
        PipelineOwner,
        SliverLayoutDimensions,
        RendererBinding,
        SliverGeometry,
        SliverHitTestResult,
        SliverMultiBoxAdaptorParentData;
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class TaskSidebar<B extends BaseCalendarBloc> extends StatefulWidget {
  const TaskSidebar({
    super.key,
    this.bottomContentPadding = 0,
    this.onDragSessionStarted,
    this.onDragSessionEnded,
    this.onDragGlobalPositionChanged,
    this.onDragPayloadConsumed,
    this.onNonGridDragRegionHoverChanged,
    this.taskClipboardController,
    this.onFocusTask,
  });

  final double bottomContentPadding;
  final VoidCallback? onDragSessionStarted;
  final VoidCallback? onDragSessionEnded;
  final ValueChanged<Offset>? onDragGlobalPositionChanged;
  final ValueChanged<CalendarDragPayload>? onDragPayloadConsumed;
  final ValueChanged<bool>? onNonGridDragRegionHoverChanged;
  final CalendarTaskClipboardController? taskClipboardController;
  final ValueChanged<CalendarTask>? onFocusTask;

  @override
  State<TaskSidebar<B>> createState() => TaskSidebarState<B>();
}

class TaskSidebarSearchTaskTile<B extends BaseCalendarBloc>
    extends StatelessWidget {
  const TaskSidebarSearchTaskTile({
    super.key,
    required this.sidebar,
    required this.task,
    required this.visibleTask,
    this.metadata,
    this.trailing,
    this.requiresLongPress = false,
    this.onTap,
    this.onDragStart,
    this.allowContextMenu = false,
  });

  final TaskSidebarState<B> sidebar;
  final CalendarTask task;
  final CalendarTask visibleTask;
  final Widget? metadata;
  final Widget? trailing;
  final bool requiresLongPress;
  final VoidCallback? onTap;
  final VoidCallback? onDragStart;
  final bool allowContextMenu;

  @override
  Widget build(BuildContext context) {
    return _SidebarDraggableTaskTile<B>(
      host: sidebar,
      task: task,
      visibleTask: visibleTask,
      uiState: sidebar._sidebarController.state,
      metadata: metadata,
      trailing: trailing,
      requiresLongPress: requiresLongPress,
      enableInteraction: true,
      onTapOverride: onTap,
      allowContextMenu: allowContextMenu,
      onDragStart: onDragStart,
      compact: true,
    );
  }
}

enum _TaskFormResetPhase { idle, closingAdvanced, closingAdvancedForReset }

enum _TaskCreationOrigin { main, unscheduledInline, reminderInline }

enum _TaskCreationPhase { choosingTimeZone, dispatched, submitting }

enum _SelectionCloseAction { apply, discard, cancel }

final class _TaskEditPopoverController extends AxiPopoverController {
  _TaskEditPopoverController({required this.canHide, required this.section});

  final Future<bool> Function() canHide;
  final CalendarSidebarSection? section;
  bool _forceHide = false;

  @override
  void hide({bool restoreFocus = true}) {
    if (_forceHide) {
      super.hide(restoreFocus: restoreFocus);
      return;
    }
    unawaited(_hideWhenAllowed(restoreFocus: restoreFocus));
  }

  void hideNow({bool restoreFocus = true}) {
    _forceHide = true;
    super.hide(restoreFocus: restoreFocus);
    _forceHide = false;
  }

  Future<void> _hideWhenAllowed({required bool restoreFocus}) async {
    if (await canHide()) {
      hideNow(restoreFocus: restoreFocus);
    }
  }
}

class TaskSidebarState<B extends BaseCalendarBloc> extends State<TaskSidebar<B>>
    with
        TickerProviderStateMixin,
        AutomaticKeepAliveClientMixin,
        WidgetsBindingObserver {
  CalendarLayoutTheme get _layoutTheme =>
      CalendarLayoutTheme.fromContext(context);
  late final CalendarSidebarController _sidebarController;
  bool _sidebarControllerInitialized = false;
  late final TaskDraftController _draftController;
  late final TaskChecklistController _checklistController;
  late final CalendarTaskClipboardController _fallbackTaskClipboardController;
  final GlobalKey<ShadFormState> _addTaskFormKey = GlobalKey<ShadFormState>();
  final GlobalKey<FormState> _selectionFormKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final FocusNode _titleFocusNode = FocusNode(debugLabel: 'sidebarTitleInput');
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  final _unscheduledInlineTitleController = TextEditingController();
  final _unscheduledInlineTitleFocusNode = FocusNode(
    debugLabel: 'unscheduledInlineTitleInput',
  );
  final _reminderInlineTitleController = TextEditingController();
  final _reminderInlineTitleFocusNode = FocusNode(
    debugLabel: 'reminderInlineTitleInput',
  );
  DateTime? _reminderInlineDeadline;
  bool _reminderInlineDeadlineMissing = false;
  late final Listenable _formActivityListenable;
  final TextEditingController _selectionTitleController =
      TextEditingController();
  final TextEditingController _selectionDescriptionController =
      TextEditingController();
  final TextEditingController _selectionLocationController =
      TextEditingController();
  late final TaskChecklistController _selectionChecklistController;
  static const Duration _selectionTimeStep = Duration(minutes: 15);
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _scrollViewportKey = GlobalKey();
  final Map<CalendarSidebarSection, GlobalKey> _sectionKeys = {
    CalendarSidebarSection.unscheduled: GlobalKey(
      debugLabel: 'sidebar-unscheduled-section',
    ),
    CalendarSidebarSection.reminders: GlobalKey(
      debugLabel: 'sidebar-reminders-section',
    ),
  };
  late final _SidebarDropHover _dropHover = _SidebarDropHover(
    onExit: () {
      final externalSection = _externalGridHoverSection;
      if (externalSection != null &&
          _sectionKeys[externalSection]?.currentContext == null) {
        _externalGridHoverSection = null;
      }
      widget.onNonGridDragRegionHoverChanged?.call(
        _externalGridHoverSection != null,
      );
      _stopSidebarAutoScroll();
    },
  );
  Ticker? _sidebarAutoScrollTicker;
  double _sidebarAutoScrollOffsetPerFrame = 0;
  static const double _autoScrollHorizontalSlop = 32.0;
  bool _criticalPathsExpanded = false;
  String? _activeCriticalPathId;
  List<String> _unscheduledOrder = <String>[];
  List<String> _reminderOrder = <String>[];
  final Map<CalendarSidebarSection, List<String>> _pendingTaskOrders = {};
  final List<String> _queuedCriticalPathIds = <String>[];

  String _selectionRecurrenceSignature = '';
  late final ValueNotifier<RecurrenceFormValue> _selectionRecurrenceNotifier;
  late final ValueNotifier<bool> _selectionRecurrenceMixedNotifier;
  final Map<ReminderAnchor, List<Duration>> _selectionReminderOffsets = {};
  CalendarSelectionRemindersChanged? _submittedReminderEdit;
  bool _closeSelectionAfterReminders = false;
  String? _selectionMessage;
  Timer? _selectionMessageTimer;

  String? _quickTaskError;
  bool _hasAttemptedQuickTaskSubmit = false;
  ({
    _TaskCreationOrigin origin,
    _TaskCreationPhase phase,
    bool restoreTitleFocus,
    String submittedTitleText,
  })?
  _pendingTaskCreation;
  bool _awaitingCriticalPathCreate = false;
  _TaskFormResetPhase _taskFormResetPhase = _TaskFormResetPhase.idle;
  bool _restoreTitleFocusAfterReset = false;
  String? _titleTextAfterReset;
  String? _pendingCriticalPathName;

  RecurrenceFormValue get _advancedRecurrence => _draftController.recurrence;

  bool get _isTaskFormActionLocked =>
      _taskFormResetPhase != _TaskFormResetPhase.idle ||
      _pendingTaskCreation != null;

  RecurrenceFormValue get _selectionRecurrence =>
      _selectionRecurrenceNotifier.value;
  final Map<TaskPopoverAnchorToken, AxiPopoverController>
  _popoverControllersByAnchor =
      <TaskPopoverAnchorToken, AxiPopoverController>{};
  final Map<String, EditTaskCloseController> _editCloseControllersByTaskId =
      <String, EditTaskCloseController>{};
  AxiPopoverController? _activePopoverController;
  bool _selectionTitleDirty = false;
  bool _selectionDescriptionDirty = false;
  bool _selectionLocationDirty = false;
  bool _selectionChecklistDirty = false;
  bool _selectionRecurrenceDirty = false;
  bool _choosingSelectionZone = false;
  bool get _selectionRemindersDirty => _selectionReminderOffsets.isNotEmpty;
  TaskPriority? _selectionPendingPriority;
  bool? _selectionPendingCompletion;
  Duration _selectionPendingStartDelta = Duration.zero;
  Duration _selectionPendingEndDelta = Duration.zero;
  String _selectionFieldsSignature = '';
  String _selectionTitleInitialValue = '';
  String _selectionDescriptionInitialValue = '';
  String _selectionLocationInitialValue = '';
  List<TaskChecklistItem> _selectionChecklistInitialValue = const [];
  bool _isUpdatingSelectionTitle = false;
  bool _isUpdatingSelectionDescription = false;
  bool _isUpdatingSelectionLocation = false;
  bool _isUpdatingSelectionChecklist = false;
  int? _activeResizePointerId;

  bool get _hasPendingSelectionEdits =>
      _selectionTitleDirty ||
      _selectionDescriptionDirty ||
      _selectionLocationDirty ||
      _selectionChecklistDirty ||
      _selectionRecurrenceDirty ||
      _selectionRemindersDirty ||
      _selectionPendingPriority != null ||
      _selectionPendingCompletion != null ||
      _selectionPendingStartDelta != Duration.zero ||
      _selectionPendingEndDelta != Duration.zero;

  bool _externalGridDragActive = false;
  CalendarSidebarSection? _externalGridHoverSection;

  bool get _hasPrecisePointerInput =>
      RendererBinding.instance.mouseTracker.mouseIsConnected;

  bool get _isTouchOnlyInput => !_hasPrecisePointerInput;

  CalendarTaskClipboardController get _taskClipboardController =>
      widget.taskClipboardController ?? _fallbackTaskClipboardController;

  bool get _hasSidebarFormValues =>
      _titleController.text.trim().isNotEmpty ||
      _descriptionController.text.trim().isNotEmpty ||
      _locationController.text.trim().isNotEmpty ||
      _checklistController.hasItems ||
      _checklistController.hasPendingEntry ||
      _draftController.startTime != null ||
      _draftController.endTime != null ||
      _draftController.deadline != null ||
      _draftController.recurrence.isActive ||
      _draftController.isImportant ||
      _draftController.isUrgent ||
      _draftController.reminders != ReminderPreferences.defaults() ||
      _draftController.status != null ||
      _draftController.transparency != null ||
      _draftController.metadata.hasValues;

  void handleExternalGridDragStarted({required bool isTouchMode}) {
    if (_externalGridDragActive) {
      return;
    }
    _externalGridDragActive = true;
    if (!isTouchMode) {
      return;
    }
    final CalendarSidebarSection? current =
        _sidebarController.state.expandedSection;
    if (current == CalendarSidebarSection.unscheduled) {
      return;
    }
    _expandSectionForDrag(CalendarSidebarSection.unscheduled);
  }

  void handleExternalGridDragPosition(Offset globalPosition) {
    if (!_externalGridDragActive) {
      return;
    }
    final hoveredSection = _isTouchOnlyInput
        ? _gridDropSectionAt(globalPosition)
        : null;
    _externalGridHoverSection = hoveredSection;
    widget.onNonGridDragRegionHoverChanged?.call(
      hoveredSection != null || _dropHover.value != null,
    );
    if (hoveredSection != null) {
      _expandSectionForDrag(hoveredSection);
    }
  }

  void handleExternalGridDragEnded() {
    if (!_externalGridDragActive) {
      return;
    }
    _externalGridDragActive = false;
    _externalGridHoverSection = null;
    _dropHover.clear();
    _stopSidebarAutoScroll();
    widget.onNonGridDragRegionHoverChanged?.call(false);
  }

  CalendarSidebarSection? _gridDropSectionAt(Offset globalPosition) {
    for (final MapEntry<CalendarSidebarSection, GlobalKey> entry
        in _sectionKeys.entries) {
      if (!entry.key.acceptsTaskDrop(isScheduled: true)) continue;
      final BuildContext? context = entry.value.currentContext;
      if (context == null) {
        continue;
      }
      final renderObject = context.findRenderObject();
      if (renderObject is! RenderSliver ||
          renderObject.geometry?.visible != true) {
        continue;
      }
      final Rect rect = MatrixUtils.transformRect(
        renderObject.getTransformTo(null),
        renderObject.paintBounds,
      );
      if (rect.contains(globalPosition)) {
        return entry.key;
      }
    }
    return null;
  }

  void _handleQuickTaskInputChanged(String value, {bool validate = true}) {
    if (_quickTaskError != null) {
      setState(() {
        _quickTaskError = null;
      });
    }
    if (validate && _shouldValidateQuickTask) {
      _addTaskFormKey.currentState?.validate();
    }
  }

  void _handleTaskFormActivity() {
    if (_quickTaskError == null) {
      return;
    }
    setState(() => _quickTaskError = null);
  }

  void _handleAdvancedToggle() {
    if (_isTaskFormActionLocked) {
      return;
    }
    if (_sidebarController.state.showAdvancedOptions) {
      setState(() {
        _taskFormResetPhase = _TaskFormResetPhase.closingAdvanced;
      });
    }
    _sidebarController.toggleAdvancedOptions();
  }

  void _closeAdvancedOptionsForReset({
    required bool restoreTitleFocus,
    required String? titleTextAfterReset,
  }) {
    if (_taskFormResetPhase == _TaskFormResetPhase.closingAdvancedForReset) {
      return;
    }
    setState(() {
      _taskFormResetPhase = _TaskFormResetPhase.closingAdvancedForReset;
      _restoreTitleFocusAfterReset = restoreTitleFocus;
      _titleTextAfterReset = titleTextAfterReset;
    });
    _sidebarController.setAdvancedOptionsVisible(false);
  }

  void _handleAdvancedOptionsClosed() {
    if (!mounted) {
      return;
    }
    final bool shouldReset =
        _taskFormResetPhase == _TaskFormResetPhase.closingAdvancedForReset;
    if (shouldReset) {
      _resetForm(
        restoreTitleFocus: _restoreTitleFocusAfterReset,
        titleTextAfterReset: _titleTextAfterReset,
      );
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _taskFormResetPhase = _TaskFormResetPhase.idle;
    });
  }

  void _onUserStartChanged(DateTime? value) {
    _draftController.updateStart(value);
  }

  void _onUserEndChanged(DateTime? value) {
    _draftController.updateEnd(value);
  }

  void _onUserScheduleCleared() {
    _draftController.clearSchedule();
  }

  void _onUserDeadlineChanged(DateTime? value) {
    _draftController.setDeadline(value);
  }

  void _onUserRecurrenceChanged(RecurrenceFormValue value) {
    _draftController.setRecurrence(value);
  }

  void _onUserImportantChanged(bool value) {
    _draftController.setImportant(value);
  }

  void _onUserUrgentChanged(bool value) {
    _draftController.setUrgent(value);
  }

  void _onRemindersChanged(ReminderPreferences value) {
    _draftController.setReminders(value);
  }

  void _pruneTaskPopovers(CalendarState state) {
    final String? activeId = _sidebarController.state.activePopoverTaskId;
    if (activeId == null) {
      return;
    }
    final CalendarTask? directTask = state.model.tasks[activeId];
    if (directTask != null) {
      return;
    }
    final String baseId = baseTaskIdFrom(activeId);
    final CalendarTask? baseTask = state.model.tasks[baseId];
    if (baseTask?.occurrenceForId(
          activeId,
          collection: state.model.collection,
        ) !=
        null) {
      return;
    }
    _closeTaskPopover(activeId);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _draftController = TaskDraftController();
    _checklistController = TaskChecklistController();
    _fallbackTaskClipboardController = CalendarTaskClipboardController();
    _selectionChecklistController = TaskChecklistController();
    _formActivityListenable = Listenable.merge([
      _titleController,
      _descriptionController,
      _locationController,
      _draftController,
      _checklistController,
    ]);
    _formActivityListenable.addListener(_handleTaskFormActivity);
    _selectionRecurrenceNotifier = ValueNotifier<RecurrenceFormValue>(
      const RecurrenceFormValue(),
    );
    _selectionRecurrenceMixedNotifier = ValueNotifier<bool>(false);
    _selectionChecklistController.addListener(_handleSelectionChecklistChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _taskExports.dispose();
    _formActivityListenable.removeListener(_handleTaskFormActivity);
    TaskEditSessionTracker.instance.endForOwner(this);
    _titleController.dispose();
    _titleFocusNode.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _unscheduledInlineTitleController.dispose();
    _unscheduledInlineTitleFocusNode.dispose();
    _reminderInlineTitleController.dispose();
    _reminderInlineTitleFocusNode.dispose();
    _checklistController.dispose();
    _fallbackTaskClipboardController.dispose();

    _selectionTitleController.dispose();
    _selectionDescriptionController.dispose();
    _selectionLocationController.dispose();
    _selectionChecklistController
      ..removeListener(_handleSelectionChecklistChanged)
      ..dispose();
    _scrollController.dispose();
    _draftController.dispose();
    _selectionRecurrenceNotifier.dispose();
    _selectionRecurrenceMixedNotifier.dispose();
    _dropHover.dispose();
    _sidebarAutoScrollTicker?.dispose();
    for (final controller in _popoverControllersByAnchor.values.toList(
      growable: false,
    )) {
      controller.dispose();
    }
    _popoverControllersByAnchor.clear();
    _editCloseControllersByTaskId.clear();
    _sidebarController.dispose();
    _selectionMessageTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final sidebarDimensions = ResponsiveHelper.sidebarDimensions(context);

    return FocusRegion(
      role: FocusRegionRole.collection,
      label: context.l10n.focusRegionList,
      child: AnimatedBuilder(
        animation: _sidebarController,
        builder: (context, _) {
          final CalendarSidebarState uiState = _sidebarController.state;
          final mediaQuery = MediaQuery.of(context);
          final double keyboardInset = mediaQuery.viewInsets.bottom;
          final EdgeInsetsGeometry scrollPadding = EdgeInsets.only(
            bottom: context.spacing.l + widget.bottomContentPadding,
          ).add(EdgeInsets.only(bottom: keyboardInset));
          return Container(
            width: uiState.width,
            decoration: BoxDecoration(color: sidebarBackgroundColor),
            child: Stack(
              children: [
                Positioned.fill(
                  child: BlocListener<B, CalendarState>(
                    listenWhen: (previous, current) =>
                        _submittedReminderEdit != null &&
                        previous
                            .reminderEditsForTaskIds(
                              _submittedReminderEdit!.taskIds,
                            )
                            .saving &&
                        !current
                            .reminderEditsForTaskIds(
                              _submittedReminderEdit!.taskIds,
                            )
                            .saving,
                    listener: (context, state) {
                      if (_submittedReminderEdit case final submitted?) {
                        final result = state.reminderEditsForTaskIds(
                          submitted.taskIds,
                        );
                        if (!result.saving && result.failures.isEmpty) {
                          setState(() {
                            _selectionReminderOffsets.clear();
                            _submittedReminderEdit = null;
                          });
                          _setSelectionMessage(
                            context.l10n.calendarSelectionChangesApplied,
                          );
                          if (_closeSelectionAfterReminders) {
                            _closeSelectionAfterReminders = false;
                            context.read<B>().add(
                              const CalendarEvent.selectionCleared(),
                            );
                          }
                        }
                      }
                    },
                    child: BlocListener<B, CalendarState>(
                      listenWhen: (previous, current) => !setEquals(
                        previous.selectedTaskIds,
                        current.selectedTaskIds,
                      ),
                      listener: (context, state) => setState(() {
                        _selectionReminderOffsets.clear();
                        _closeSelectionAfterReminders = false;
                      }),
                      child: BlocConsumer<B, CalendarState>(
                        listener: _handleCalendarStateChanged,
                        builder: (context, state) {
                          final Set<String> reminderFeedbackTaskIds;
                          if (_submittedReminderEdit case final submitted?) {
                            reminderFeedbackTaskIds = submitted.taskIds;
                          } else {
                            reminderFeedbackTaskIds = state.selectedTaskIds;
                          }
                          final locationHelper =
                              LocationAutocompleteHelper.fromState(state);
                          final SettingsState settingsState = context
                              .watch<SettingsCubit>()
                              .state;
                          final CalendarTaskListSortMode taskListSortMode =
                              settingsState.calendarTaskListSortMode;
                          List<CalendarTask> selectionTasks = const [];
                          if (state.isSelectionMode) {
                            selectionTasks = state.selectedTasks;
                            _syncSelectionFieldControllers(selectionTasks);
                            _syncSelectionRecurrenceState(selectionTasks);
                            selectionTasks = selectionTasks.where((task) {
                              if (!state.isTaskInFocusedPath(task)) {
                                return false;
                              }
                              if (settingsState.hideCompletedCriticalPaths &&
                                  _isTaskOnlyInCompletedPaths(task, state)) {
                                return false;
                              }
                              if (task.scheduledTime != null &&
                                  settingsState.hideCompletedScheduled &&
                                  task.isCompleted) {
                                return false;
                              }
                              if (task.scheduledTime == null &&
                                  task.deadline != null &&
                                  settingsState.hideCompletedReminders &&
                                  task.isCompleted) {
                                return false;
                              }
                              if (task.scheduledTime == null &&
                                  task.deadline == null &&
                                  settingsState.hideCompletedUnscheduled &&
                                  task.isCompleted) {
                                return false;
                              }
                              return true;
                            }).toList();
                          }
                          final String? activeOrderingPathId =
                              state
                                      .model
                                      .criticalPaths[_activeCriticalPathId] !=
                                  null
                              ? _activeCriticalPathId
                              : null;
                          final bool showAddTaskSection =
                              !_criticalPathsExpanded;
                          final Widget criticalPathsPanel = CriticalPathPanel(
                            paths: state.criticalPaths,
                            tasks: state.model.tasks,
                            focusedPathId: state.focusedCriticalPathId,
                            orderingPathId: activeOrderingPathId,
                            onCreatePath: _handleCreateCriticalPath,
                            onRenamePath: _handleRenameCriticalPath,
                            onDeletePath: _handleDeleteCriticalPath,
                            onFocusPath: _handleFocusCriticalPath,
                            onOpenPath: _handleOpenCriticalPath,
                            onReorderPath: _handleCriticalPathReorder,
                            taskTileBuilder:
                                (
                                  task,
                                  trailing, {
                                  bool requiresLongPress = false,
                                  bool enableInteraction = true,
                                }) => _SidebarDraggableTaskTile<B>(
                                  host: this,
                                  task: task,
                                  visibleTask: state.displayTask(
                                    task,
                                    zone: settingsState.displayTimeZone,
                                  ),
                                  uiState: uiState,
                                  trailing: trailing,
                                  requiresLongPress: requiresLongPress,
                                  enableInteraction: enableInteraction,
                                  compact: true,
                                ),
                            isExpanded: _criticalPathsExpanded,
                            onToggleExpanded: _toggleCriticalPathsExpanded,
                            requiresLongPressForReorder: _isTouchOnlyInput,
                            hideCompleted:
                                settingsState.hideCompletedCriticalPaths,
                            onToggleHideCompleted: (value) => context
                                .read<SettingsCubit>()
                                .setHideCompletedCriticalPaths(value),
                            onCloseOrdering: _closeActiveCriticalPath,
                            onAddTaskToFocusedPath: _openCriticalPathSearch,
                            onAddTaskToPath: _openCriticalPathSearchForPath,
                          );

                          List<CalendarTask> unscheduledTasks = const [];
                          List<CalendarTask> reminderTasks = const [];
                          List<CalendarTask> orderedUnscheduled = const [];
                          List<CalendarTask> orderedReminders = const [];
                          final List<CalendarCriticalPath> queuedCriticalPaths =
                              _queuedPathsForState(state);
                          Widget contentSliver;
                          if (state.isSelectionMode) {
                            final selection = _SelectionPanel<B>(
                              tasks: [
                                for (final task in selectionTasks)
                                  state.displayTask(
                                    task,
                                    zone: context.displayTimeZone,
                                  ),
                              ],
                              uiState: uiState,
                              locationHelper: locationHelper,
                              selectionMessage: _selectionMessage,
                              onExitSelection: () => unawaited(
                                _requestClearSelection(
                                  selectionTasks
                                      .map((task) => task.baseId)
                                      .toSet(),
                                ),
                              ),
                              onClearSelection: () => unawaited(
                                _requestClearSelection(
                                  selectionTasks
                                      .map((task) => task.baseId)
                                      .toSet(),
                                ),
                              ),
                              onExportSelected: _selectionExport != null
                                  ? null
                                  : () => _exportSelectedTasks(selectionTasks),
                              onDeleteSelected: () => context.read<B>().add(
                                const CalendarEvent.selectionDeleted(),
                              ),
                              selectionTitleController:
                                  _selectionTitleController,
                              selectionDescriptionController:
                                  _selectionDescriptionController,
                              selectionLocationController:
                                  _selectionLocationController,
                              selectionChecklistController:
                                  _selectionChecklistController,
                              onSelectionTitleChanged:
                                  _handleSelectionTitleChanged,
                              onSelectionDescriptionChanged:
                                  _handleSelectionDescriptionChanged,
                              onSelectionLocationChanged:
                                  _handleSelectionLocationChanged,
                              hasPendingSelectionEdits:
                                  _hasPendingSelectionEdits,
                              onApplySelectionChanges:
                                  _choosingSelectionZone ||
                                      state
                                          .reminderEditsForTaskIds(
                                            reminderFeedbackTaskIds,
                                          )
                                          .saving
                                  ? null
                                  : () => _applySelectionBatchChanges(
                                      reminderTaskIds: selectionTasks
                                          .map((task) => task.baseId)
                                          .toSet(),
                                    ),
                              timeAdjustCallbacks:
                                  _SelectionTimeAdjustCallbacks(
                                    onStartMinus: () => _shiftSelectionTime(
                                      startDelta: -_selectionTimeStep,
                                    ),
                                    onStartPlus: () => _shiftSelectionTime(
                                      startDelta: _selectionTimeStep,
                                    ),
                                    onEndMinus: () => _shiftSelectionTime(
                                      endDelta: -_selectionTimeStep,
                                    ),
                                    onEndPlus: () => _shiftSelectionTime(
                                      endDelta: _selectionTimeStep,
                                    ),
                                  ),
                              pendingPriority: _selectionPendingPriority,
                              onPriorityChanged: _stageSelectionPriority,
                              pendingCompleted: _selectionPendingCompletion,
                              onCompletionChanged: _stageSelectionCompletion,
                              reminders: state
                                  .reminderSelectionForTaskIds(
                                    selectionTasks.map((task) => task.id),
                                  )
                                  .preferences
                                  .withOffsets(_selectionReminderOffsets),
                              remindersMixed: state
                                  .reminderSelectionForTaskIds(
                                    selectionTasks.map((task) => task.id),
                                  )
                                  .mixedAnchors
                                  .difference(
                                    _selectionReminderOffsets.keys.toSet(),
                                  ),
                              reminderTaskIds: reminderFeedbackTaskIds,
                              remindersSaving: state
                                  .reminderEditsForTaskIds(
                                    reminderFeedbackTaskIds,
                                  )
                                  .saving,
                              onRemindersChanged:
                                  _handleSelectionRemindersChanged,
                              onReminderPermissionsRequested: () =>
                                  context.read<B>().add(
                                    const CalendarEvent.reminderPermissionsRequested(),
                                  ),
                              recurrenceNotifier: _selectionRecurrenceNotifier,
                              recurrenceMixedNotifier:
                                  _selectionRecurrenceMixedNotifier,
                              recurrenceReferenceStart:
                                  _selectionReferenceStart(selectionTasks),
                              fallbackWeekday: _defaultSelectionWeekday(
                                selectionTasks,
                              ),
                              onRecurrenceChanged:
                                  _handleSelectionRecurrenceChanged,
                              scheduleLabelBuilder: _selectionScheduleLabel,
                              onFocusTask: _focusTask,
                              onRemoveTask: (task) => context.read<B>().add(
                                CalendarEvent.selectionIdsRemoved(
                                  taskIds: {task.id},
                                ),
                              ),
                              onToggleCompletion: _toggleSidebarTaskCompletion,
                            );
                            contentSliver = SliverToBoxAdapter(
                              child: Form(
                                key: _selectionFormKey,
                                child: selection,
                              ),
                            );
                          } else {
                            final List<CalendarTask> allUnscheduledTasks =
                                _sortTasksByDeadline(
                                  state
                                      .tasksInFocusedPath(
                                        state.unscheduledTasks,
                                      )
                                      .toList(),
                                );
                            unscheduledTasks = allUnscheduledTasks.where((
                              task,
                            ) {
                              if (settingsState.hideCompletedUnscheduled &&
                                  task.isCompleted) {
                                return false;
                              }
                              return true;
                            }).toList();
                            if (taskListSortMode.allowsManualReorder) {
                              final unscheduledOrder = _deriveOrder(
                                allUnscheduledTasks,
                                _pendingTaskOrders[CalendarSidebarSection
                                        .unscheduled] ??
                                    settingsState.unscheduledSidebarOrder,
                              );
                              _unscheduledOrder = unscheduledOrder;
                              orderedUnscheduled = _orderedTasksFromOrder(
                                unscheduledTasks,
                                unscheduledOrder,
                              );
                            } else {
                              orderedUnscheduled = _sortTaskList(
                                unscheduledTasks,
                                taskListSortMode,
                              );
                            }
                            final List<CalendarTask> allReminderTasks =
                                _sortTasksByDeadline(
                                  state
                                      .tasksInFocusedPath(state.reminderTasks)
                                      .toList(),
                                );
                            reminderTasks = allReminderTasks.where((task) {
                              if (settingsState.hideCompletedReminders &&
                                  task.isCompleted) {
                                return false;
                              }
                              return true;
                            }).toList();
                            if (taskListSortMode.allowsManualReorder) {
                              final reminderOrder = _deriveOrder(
                                allReminderTasks,
                                _pendingTaskOrders[CalendarSidebarSection
                                        .reminders] ??
                                    settingsState.reminderSidebarOrder,
                              );
                              _reminderOrder = reminderOrder;
                              orderedReminders = _orderedTasksFromOrder(
                                reminderTasks,
                                reminderOrder,
                              );
                            } else {
                              orderedReminders = _sortTaskList(
                                reminderTasks,
                                taskListSortMode,
                              );
                            }
                            unscheduledTasks = orderedUnscheduled;
                            reminderTasks = orderedReminders;
                            contentSliver = _UnscheduledSidebarContent(
                              uiState: uiState,
                              locationHelper: locationHelper,
                              formActivityListenable: _formActivityListenable,
                              hasSidebarFormValues: () => _hasSidebarFormValues,
                              onClearFieldsPressed: _handleClearFieldsPressed,
                              titleController: _titleController,
                              titleFocusNode: _titleFocusNode,
                              addTaskFormKey: _addTaskFormKey,
                              quickTaskValidator: _validateQuickTaskTitle,
                              quickTaskAutovalidateMode:
                                  _quickTaskAutovalidateMode,
                              onQuickTaskChanged: _handleQuickTaskInputChanged,
                              draftController: _draftController,
                              onImportantChanged: _onUserImportantChanged,
                              onUrgentChanged: _onUserUrgentChanged,
                              sidebarController: _sidebarController,
                              onAdvancedToggle: _handleAdvancedToggle,
                              onAdvancedOptionsClosed:
                                  _handleAdvancedOptionsClosed,
                              descriptionController: _descriptionController,
                              locationController: _locationController,
                              checklistController: _checklistController,
                              onDeadlineChanged: _onUserDeadlineChanged,
                              onStartChanged: _onUserStartChanged,
                              onEndChanged: _onUserEndChanged,
                              onScheduleCleared: _onUserScheduleCleared,
                              onRecurrenceChanged: _onUserRecurrenceChanged,
                              onRemindersChanged: _onRemindersChanged,
                              onReminderPermissionsRequested: () =>
                                  context.read<B>().add(
                                    const CalendarEvent.reminderPermissionsRequested(),
                                  ),
                              queuedCriticalPaths: queuedCriticalPaths,
                              onRemoveQueuedCriticalPath:
                                  _removeQueuedCriticalPath,
                              onAddTask: (restoreTitleFocus) => _addTask(
                                restoreTitleFocus: restoreTitleFocus,
                              ),
                              isTaskFormActionLocked: _isTaskFormActionLocked,
                              isTaskCreationSubmitting:
                                  _pendingTaskCreation?.origin ==
                                  _TaskCreationOrigin.main,
                              onAddToCriticalPath: _queueCriticalPathForDraft,
                              onShowAddTaskSection: _showAddTaskSection,
                              onHideAddTaskSection: _hideAddTaskSection,
                              showAddTaskSection: showAddTaskSection,
                              unscheduledTasks: orderedUnscheduled,
                              reminderTasks: orderedReminders,
                              unscheduledInlineTitleController:
                                  _unscheduledInlineTitleController,
                              unscheduledInlineTitleFocusNode:
                                  _unscheduledInlineTitleFocusNode,
                              reminderInlineTitleController:
                                  _reminderInlineTitleController,
                              reminderInlineTitleFocusNode:
                                  _reminderInlineTitleFocusNode,
                              reminderInlineDeadline: _reminderInlineDeadline,
                              reminderInlineDeadlineMissing:
                                  _reminderInlineDeadlineMissing,
                              onReminderInlineDeadlineChanged:
                                  _updateReminderInlineDeadline,
                              onAddUnscheduledInline: (restoreTitleFocus) =>
                                  _addInlineTask(
                                    _TaskCreationOrigin.unscheduledInline,
                                    restoreTitleFocus: restoreTitleFocus,
                                  ),
                              onAddReminderInline: (restoreTitleFocus) =>
                                  _addInlineTask(
                                    _TaskCreationOrigin.reminderInline,
                                    restoreTitleFocus: restoreTitleFocus,
                                  ),
                              inlineAddLocked:
                                  _pendingTaskCreation != null ||
                                  state.isTaskCreationSubmitting,
                              unscheduledInlineSubmitting:
                                  _pendingTaskCreation?.origin ==
                                  _TaskCreationOrigin.unscheduledInline,
                              reminderInlineSubmitting:
                                  _pendingTaskCreation?.origin ==
                                  _TaskCreationOrigin.reminderInline,
                              hideCompletedUnscheduled:
                                  settingsState.hideCompletedUnscheduled,
                              hideCompletedReminders:
                                  settingsState.hideCompletedReminders,
                              taskListSortMode: taskListSortMode,
                              onTaskListSortModeChanged: (mode) => context
                                  .read<SettingsCubit>()
                                  .updateCalendarTaskListSortMode(mode),
                              onToggleHideCompletedUnscheduled: (value) =>
                                  context
                                      .read<SettingsCubit>()
                                      .setHideCompletedUnscheduled(value),
                              onToggleHideCompletedReminders: (value) => context
                                  .read<SettingsCubit>()
                                  .setHideCompletedReminders(value),
                              sectionKeys: _sectionKeys,
                              dropHover: _dropHover,
                              onToggleSection: _toggleSection,
                              onSectionDragEnter:
                                  _handleSidebarSectionDragEnter,
                              onTaskListHover: _handleSidebarDragTargetHover,
                              onTaskListDrop: _handleSidebarDrop,
                              onUnscheduledReorder: (oldIndex, newIndex) {
                                _handleTaskListReorder(
                                  visibleTasks: orderedUnscheduled,
                                  allTasks: allUnscheduledTasks,
                                  cache: _unscheduledOrder,
                                  section: CalendarSidebarSection.unscheduled,
                                  oldIndex: oldIndex,
                                  newIndex: newIndex,
                                );
                              },
                              onReminderReorder: (oldIndex, newIndex) {
                                _handleTaskListReorder(
                                  visibleTasks: orderedReminders,
                                  allTasks: allReminderTasks,
                                  cache: _reminderOrder,
                                  section: CalendarSidebarSection.reminders,
                                  oldIndex: oldIndex,
                                  newIndex: newIndex,
                                );
                              },
                              requiresLongPressForReorder: _isTouchOnlyInput,
                              taskTileBuilder:
                                  (
                                    task,
                                    trailing, {
                                    bool requiresLongPress = false,
                                    bool enableInteraction = true,
                                  }) => _SidebarDraggableTaskTile<B>(
                                    host: this,
                                    task: task,
                                    visibleTask: state.displayTask(
                                      task,
                                      zone: settingsState.displayTimeZone,
                                    ),
                                    uiState: uiState,
                                    trailing: trailing,
                                    requiresLongPress: requiresLongPress,
                                    enableInteraction: enableInteraction,
                                    compact: true,
                                  ),
                            );
                          }

                          final Widget header = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (ResponsiveHelper.isExpanded(context))
                                _SidebarWidthControl(
                                  controller: _sidebarController,
                                  defaultWidth: sidebarDimensions.defaultWidth,
                                ),
                              ValueListenableBuilder<TaskClipboardState>(
                                valueListenable: _taskClipboardController,
                                builder: (context, clipboard, _) =>
                                    clipboard.template == null
                                    ? const SizedBox.shrink()
                                    : Padding(
                                        padding: EdgeInsets.only(
                                          bottom: context.spacing.s,
                                        ),
                                        child: AxiButton.outline(
                                          leading: const Icon(
                                            Icons.content_paste_outlined,
                                          ),
                                          onPressed: _showPasteDestination,
                                          child: Text(
                                            context.l10n.calendarPasteTask,
                                          ),
                                        ),
                                      ),
                              ),
                              criticalPathsPanel,
                            ],
                          );

                          return Scrollbar(
                            controller: _scrollController,
                            radius: const Radius.circular(
                              calendarSidebarScrollbarRadius,
                            ),
                            thickness: _layoutTheme.sidebarScrollbarThickness,
                            child: CustomScrollView(
                              key: _scrollViewportKey,
                              controller: _scrollController,
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.manual,
                              physics: const ClampingScrollPhysics(),
                              slivers: [
                                SliverToBoxAdapter(child: header),
                                SliverPadding(
                                  padding: scrollPadding,
                                  sliver: contentSliver,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if (ResponsiveHelper.isExpanded(context))
                  _SidebarResizeHandle(
                    uiState: uiState,
                    onPointerDown: _handleResizePointerDown,
                    onPointerMove: _handleResizePointerMove,
                    onPointerUp: _handleResizePointerUp,
                    onPointerCancel: _handleResizePointerCancel,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draftController.timeZone = context.displayTimeZone;
    final CalendarLayoutTheme layoutTheme = CalendarLayoutTheme.fromContext(
      context,
    );
    if (!_sidebarControllerInitialized) {
      _sidebarController = CalendarSidebarController(
        width: layoutTheme.sidebarMinWidth,
        minWidth: layoutTheme.sidebarMinWidth,
        maxWidth: layoutTheme.sidebarMinWidth,
      );
      _sidebarControllerInitialized = true;
    }
    final sidebarDimensions = ResponsiveHelper.sidebarDimensions(context);
    _sidebarController.syncBounds(
      minWidth: sidebarDimensions.minWidth,
      maxWidth: sidebarDimensions.maxWidth,
      defaultWidth: sidebarDimensions.defaultWidth,
    );
  }

  @override
  bool get wantKeepAlive => true;

  final _taskExports = ValueNotifier<Map<String, Future<void>>>({});
  Future<void>? _selectionExport;

  Future<void> _exportSelectedTasks(List<CalendarTask> tasks) {
    if (!mounted) return Future<void>.value();
    if (_selectionExport case final pending?) return pending;
    if (tasks.isEmpty) {
      FeedbackSystem.showExplanation(
        context,
        context.l10n.calendarSelectionNone,
      );
      return Future<void>.value();
    }
    final operation = _completeSelectionExport(List.of(tasks));
    setState(() {
      _selectionExport = operation;
    });
    return operation;
  }

  Future<void> _completeSelectionExport(List<CalendarTask> tasks) async {
    final l10n = context.l10n;
    try {
      final export = context.read<B>().exportSavedTasksIcs;
      await saveCalendarExport(
        context: context,
        prepare: () => export(
          taskIds: tasks.map((task) => task.id),
          fileNamePrefix: l10n.calendarExportTasksFilePrefix,
        ),
        fileNamePrefix: l10n.calendarExportTasksFilePrefix,
      );
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        calendarExportFailureMessage(error, l10n),
      );
    } finally {
      if (mounted) setState(() => _selectionExport = null);
    }
  }

  Future<void> _exportTaskIcs(CalendarTask task) {
    if (!mounted) return Future<void>.value();
    if (_taskExports.value[task.id] case final pending?) return pending;
    final operation = _completeTaskExport(task);
    _taskExports.value = {..._taskExports.value, task.id: operation};
    return operation;
  }

  Future<void> _completeTaskExport(CalendarTask task) async {
    try {
      await _taskSheetActions.export(task);
    } finally {
      if (mounted) {
        _taskExports.value = {..._taskExports.value}..remove(task.id);
      }
    }
  }

  DateTime? _seriesStart(CalendarTask task, DisplayTimeZone zone) {
    final model = context.read<B>().state.model;
    final source = const CalendarIcsCodec().schedulingTaskStart(
      task,
      model.collection,
    );
    if (source?.tzid != null || task.hasFloatingSchedule) return source?.value;
    return zone.displayOptional(task.scheduledTime);
  }

  void _applySelectionRecurrence(DisplayTimeZone zone) {
    final state = context.read<B>().state;
    final rules = <String, RecurrenceRule>{};
    if (_selectionRecurrence.isActive) {
      for (final id in state.selectedTaskIds.map(baseTaskIdFrom).toSet()) {
        final task = state.model.tasks[id];
        if (task == null) continue;
        final source = const CalendarIcsCodec().schedulingTaskStart(
          task,
          state.model.collection,
        );
        final rule = _selectionRecurrence.toRule(
          start: _seriesStart(task, zone) ?? state.selectedDate,
          recurrenceTimeZone: task.hasFloatingSchedule
              ? null
              : source?.tzid ?? zone.id,
        );
        if (rule != null) rules[id] = rule;
      }
    }
    context.read<B>().add(
      CalendarEvent.selectionRecurrenceChanged(
        rulesByTaskId: _selectionRecurrence.isActive ? rules : null,
        timeZone: zone.id,
      ),
    );
    setState(() => _selectionRecurrenceDirty = false);
  }

  RecurrenceFormValue _normalizeSelectionRecurrence(RecurrenceFormValue value) {
    return value.normalizeLimitFields();
  }

  void _handleSelectionRecurrenceChanged(RecurrenceFormValue next) {
    final normalized = _normalizeSelectionRecurrence(next);
    _selectionRecurrenceNotifier.value = normalized;
    if (_selectionRecurrenceMixedNotifier.value) {
      _selectionRecurrenceMixedNotifier.value = false;
    }
    setState(() {
      _selectionRecurrenceDirty = true;
    });
  }

  void _syncSelectionRecurrenceState(List<CalendarTask> tasks) {
    if (_selectionRecurrenceDirty) {
      return;
    }
    final signature = tasks
        .map((task) => '${task.id}:${_recurrenceSignature(task.recurrence)}')
        .join('|');

    if (signature == _selectionRecurrenceSignature) {
      return;
    }

    _selectionRecurrenceSignature = signature;

    if (tasks.isEmpty) {
      _selectionRecurrenceNotifier.value = const RecurrenceFormValue();
      _selectionRecurrenceMixedNotifier.value = false;
      return;
    }

    final firstRule = tasks.first.recurrence ?? RecurrenceRule.none;
    final allSame = tasks.every((task) {
      final rule = task.recurrence ?? RecurrenceRule.none;
      return _recurrenceEquals(firstRule, rule);
    });

    final effectiveRule = allSame ? firstRule : RecurrenceRule.none;
    var nextValue = _formValueFromRule(
      effectiveRule == RecurrenceRule.none ? null : effectiveRule,
    );

    if (nextValue.frequency == RecurrenceFrequency.weekly &&
        nextValue.weekdays.isEmpty) {
      nextValue = nextValue.copyWith(
        weekdays: {_defaultSelectionWeekday(tasks)},
      );
    }
    nextValue = _normalizeSelectionRecurrence(nextValue);

    final currentValue = _selectionRecurrenceNotifier.value;
    if (!_formValuesEqual(currentValue, nextValue)) {
      _selectionRecurrenceNotifier.value = nextValue;
    }

    final shouldFlagMixed = !allSame;
    if (_selectionRecurrenceMixedNotifier.value != shouldFlagMixed) {
      _selectionRecurrenceMixedNotifier.value = shouldFlagMixed;
    }
  }

  bool _applySelectionReminders(Set<String> taskIds) {
    if (taskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    setState(() {
      _submittedReminderEdit = CalendarSelectionRemindersChanged(
        taskIds: Set.unmodifiable(taskIds),
        offsets: Map.unmodifiable({
          for (final entry in _selectionReminderOffsets.entries)
            entry.key: List<Duration>.unmodifiable(entry.value),
        }),
      );
    });
    context.read<B>().add(_submittedReminderEdit!);
    return true;
  }

  void _handleSelectionRemindersChanged(
    ReminderAnchor anchor,
    List<Duration> offsets,
  ) {
    setState(() {
      _selectionReminderOffsets[anchor] = offsets;
      _submittedReminderEdit = null;
    });
  }

  void _handleSelectionTitleChanged(String value) {
    if (_isUpdatingSelectionTitle) {
      _isUpdatingSelectionTitle = false;
      return;
    }
    setState(() {
      final normalized = value.trim();
      final baseline = _selectionTitleInitialValue.trim();
      _selectionTitleDirty = normalized.isNotEmpty && normalized != baseline;
    });
  }

  void _handleSelectionDescriptionChanged(String value) {
    if (_isUpdatingSelectionDescription) {
      _isUpdatingSelectionDescription = false;
      return;
    }
    setState(() {
      final normalized = value.trim();
      final baseline = _selectionDescriptionInitialValue.trim();
      _selectionDescriptionDirty = normalized != baseline;
    });
  }

  void _handleSelectionLocationChanged(String value) {
    if (_isUpdatingSelectionLocation) {
      _isUpdatingSelectionLocation = false;
      return;
    }
    setState(() {
      final normalized = value.trim();
      final baseline = _selectionLocationInitialValue.trim();
      _selectionLocationDirty = normalized != baseline;
    });
  }

  void _handleSelectionChecklistChanged() {
    if (_isUpdatingSelectionChecklist) {
      _isUpdatingSelectionChecklist = false;
      return;
    }
    setState(() {
      final String normalized = _checklistSignature(
        _selectionChecklistController.items,
      );
      final String baseline = _checklistSignature(
        _selectionChecklistInitialValue,
      );
      _selectionChecklistDirty =
          _selectionChecklistController.hasPendingEntry ||
          normalized != baseline;
    });
  }

  Future<void> _requestClearSelection(Set<String> reminderTaskIds) async {
    if (!_hasPendingSelectionEdits) {
      context.read<B>().add(const CalendarEvent.selectionCleared());
      return;
    }
    final _SelectionCloseAction? action = await _confirmSelectionCloseAction();
    if (!mounted) {
      return;
    }
    switch (action) {
      case _SelectionCloseAction.apply:
        _closeSelectionAfterReminders = _selectionRemindersDirty;
        if (await _applySelectionBatchChanges(
              reminderTaskIds: reminderTaskIds,
            ) &&
            mounted &&
            !_closeSelectionAfterReminders) {
          context.read<B>().add(const CalendarEvent.selectionCleared());
        }
        return;
      case _SelectionCloseAction.discard:
        context.read<B>().add(const CalendarEvent.selectionCleared());
        return;
      case _SelectionCloseAction.cancel:
      case null:
        return;
    }
  }

  Future<_SelectionCloseAction?> _confirmSelectionCloseAction() {
    return showFadeScaleDialog<_SelectionCloseAction>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final pop = Navigator.of(dialogContext).pop;
        return AxiDialog(
          constraints: BoxConstraints(
            maxWidth: dialogContext.sizing.dialogMaxWidth,
          ),
          title: Text(
            context.l10n.calendarSelectionUnsavedChangesTitle,
            style: dialogContext.modalHeaderTextStyle,
          ),
          actions: [
            AxiButton.destructive(
              onPressed: () => pop(_SelectionCloseAction.discard),
              child: Text(context.l10n.calendarSelectionDiscardChanges),
            ),
            const Spacer(),
            AxiButton.outline(
              onPressed: () => pop(_SelectionCloseAction.cancel),
              child: Text(context.l10n.commonGoBack),
            ),
            AxiButton.primary(
              onPressed: () => pop(_SelectionCloseAction.apply),
              child: Text(context.l10n.calendarApplyChanges),
            ),
          ],
          child: Text(
            context.l10n.calendarSelectionUnsavedChangesMessage,
            style: dialogContext.textTheme.small,
          ),
        );
      },
    );
  }

  Future<bool> _applySelectionBatchChanges({
    required Set<String> reminderTaskIds,
  }) async {
    if (!(_selectionFormKey.currentState?.validate() ?? false)) return false;
    final String? titleError = _selectionTitleDirty
        ? TaskTitleValidation.validate(
            _selectionTitleController.text,
            context.l10n,
          )
        : null;
    final String? descriptionError = _selectionDescriptionDirty
        ? TaskTitleValidation.validateDescription(
            _selectionDescriptionController.text,
            context.l10n,
          )
        : null;
    if (titleError != null || descriptionError != null) {
      _setSelectionMessage(titleError ?? descriptionError!);
      return false;
    }

    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    if (!_hasPendingSelectionEdits) {
      _setSelectionMessage(context.l10n.calendarSelectionNoPending);
      return false;
    }
    var zone = context.read<SettingsCubit>().state.displayTimeZone;
    if (_selectionRecurrenceDirty &&
        _selectionRecurrence.isActive &&
        zone.followsDevice) {
      final state = context.read<B>().state;
      for (final task in state.selectedTasks) {
        final start = task.scheduledTime;
        if (start == null ||
            task.hasFloatingSchedule ||
            task.hasRecurrenceData ||
            const CalendarIcsCodec()
                    .schedulingTaskStart(task, state.model.collection)
                    ?.tzid !=
                null) {
          continue;
        }
        setState(() => _choosingSelectionZone = true);
        try {
          final id = await resolveCalendarDeviceTimeZone(
            context,
            wallTime: zone.display(start),
          );
          if (!mounted ||
              id == null ||
              !setEquals(
                state.selectedTaskIds,
                context.read<B>().state.selectedTaskIds,
              )) {
            return false;
          }
          zone = DisplayTimeZone.named(id)!;
        } finally {
          if (mounted) setState(() => _choosingSelectionZone = false);
        }
        break;
      }
    }

    bool applied = false;

    if (_selectionTitleDirty && _applySelectionTitle()) {
      applied = true;
    }

    if (_selectionDescriptionDirty && _applySelectionDescription()) {
      applied = true;
    }

    if (_selectionLocationDirty && _applySelectionLocation()) {
      applied = true;
    }

    if (_selectionChecklistDirty && _applySelectionChecklist()) {
      applied = true;
    }

    if (_selectionPendingPriority != null && _applySelectionPriority()) {
      applied = true;
    }

    if (_selectionPendingCompletion != null && _applySelectionCompletion()) {
      applied = true;
    }

    if ((_selectionPendingStartDelta != Duration.zero ||
            _selectionPendingEndDelta != Duration.zero) &&
        _applySelectionTimeShift()) {
      applied = true;
    }

    if (_selectionRemindersDirty && _applySelectionReminders(reminderTaskIds)) {
      applied = true;
    }

    if (_selectionRecurrenceDirty) {
      _applySelectionRecurrence(zone);
      applied = true;
    }

    if (applied) {
      if (_submittedReminderEdit == null) {
        _setSelectionMessage(context.l10n.calendarSelectionChangesApplied);
      }
      return true;
    } else {
      _setSelectionMessage(context.l10n.calendarSelectionNoPending);
      return false;
    }
  }

  bool _applySelectionTitle() {
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    final title = _selectionTitleController.text.trim();
    if (title.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionTitleBlank);
      return false;
    }
    context.read<B>().add(CalendarEvent.selectionTitleChanged(title: title));
    setState(() {
      _selectionTitleDirty = false;
      _selectionTitleInitialValue = title;
    });
    return true;
  }

  bool _applySelectionDescription() {
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    final raw = _selectionDescriptionController.text.trim();
    final description = raw.isEmpty ? null : raw;
    context.read<B>().add(
      CalendarEvent.selectionDescriptionChanged(description: description),
    );
    setState(() {
      _selectionDescriptionDirty = false;
      _selectionDescriptionInitialValue = description ?? '';
    });
    return true;
  }

  bool _applySelectionLocation() {
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    final raw = _selectionLocationController.text.trim();
    final location = raw.isEmpty ? null : raw;
    context.read<B>().add(
      CalendarEvent.selectionLocationChanged(location: location),
    );
    setState(() {
      _selectionLocationDirty = false;
      _selectionLocationInitialValue = location ?? '';
    });
    return true;
  }

  bool _applySelectionChecklist() {
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    _selectionChecklistController.commitPendingEntry();
    final List<TaskChecklistItem> checklist = List<TaskChecklistItem>.from(
      _selectionChecklistController.items,
    );
    context.read<B>().add(
      CalendarEvent.selectionChecklistChanged(checklist: checklist),
    );
    setState(() {
      _selectionChecklistDirty = false;
      _selectionChecklistInitialValue = checklist;
    });
    return true;
  }

  void _stageSelectionPriority(TaskPriority priority) {
    setState(() {
      _selectionPendingPriority = priority;
    });
  }

  bool _applySelectionPriority() {
    final TaskPriority? priority = _selectionPendingPriority;
    if (priority == null) {
      return false;
    }
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    context.read<B>().add(
      CalendarEvent.selectionPriorityChanged(priority: priority),
    );
    setState(() {
      _selectionPendingPriority = null;
    });
    return true;
  }

  void _stageSelectionCompletion(bool completed) {
    setState(() {
      _selectionPendingCompletion = completed;
    });
  }

  bool _applySelectionCompletion() {
    final bool? completed = _selectionPendingCompletion;
    if (completed == null) {
      return false;
    }
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    context.read<B>().add(
      CalendarEvent.selectionCompletedToggled(completed: completed),
    );
    setState(() {
      _selectionPendingCompletion = null;
    });
    return true;
  }

  void _shiftSelectionTime({
    Duration startDelta = Duration.zero,
    Duration endDelta = Duration.zero,
  }) {
    if (startDelta == Duration.zero && endDelta == Duration.zero) {
      return;
    }
    setState(() {
      _selectionPendingStartDelta += startDelta;
      _selectionPendingEndDelta += endDelta;
    });
  }

  bool _applySelectionTimeShift() {
    if (context.read<B>().state.selectedTaskIds.isEmpty) {
      _setSelectionMessage(context.l10n.calendarSelectionRequired);
      return false;
    }
    if (_selectionPendingStartDelta == Duration.zero &&
        _selectionPendingEndDelta == Duration.zero) {
      return false;
    }
    context.read<B>().add(
      CalendarEvent.selectionTimeShifted(
        startDelta: _selectionPendingStartDelta,
        endDelta: _selectionPendingEndDelta,
      ),
    );
    setState(() {
      _selectionPendingStartDelta = Duration.zero;
      _selectionPendingEndDelta = Duration.zero;
    });
    return true;
  }

  void _setSelectionMessage(String message) {
    _selectionMessageTimer?.cancel();
    setState(() {
      _selectionMessage = message;
    });
    _selectionMessageTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() {
        _selectionMessage = null;
      });
    });
  }

  void _syncSelectionFieldControllers(List<CalendarTask> tasks) {
    final signature = _selectionFieldsSignatureFor(tasks);
    final bool selectionChanged = signature != _selectionFieldsSignature;
    if (selectionChanged) {
      _selectionFieldsSignature = signature;
      final sharedTitle = _sharedRequiredField(tasks, (task) => task.title);
      final sharedDescription = _sharedOptionalField(
        tasks,
        (task) => task.description,
      );
      final sharedLocation = _sharedOptionalField(
        tasks,
        (task) => task.location,
      );
      final List<TaskChecklistItem>? sharedChecklist = _sharedChecklist(tasks);
      _selectionTitleInitialValue = sharedTitle ?? '';
      _selectionDescriptionInitialValue = sharedDescription ?? '';
      _selectionLocationInitialValue = sharedLocation ?? '';
      if (_selectionTitleDirty ||
          _selectionDescriptionDirty ||
          _selectionLocationDirty ||
          _selectionChecklistDirty ||
          _selectionRecurrenceDirty ||
          _selectionPendingPriority != null ||
          _selectionPendingCompletion != null ||
          _selectionPendingStartDelta != Duration.zero ||
          _selectionPendingEndDelta != Duration.zero) {
        _selectionTitleDirty = false;
        _selectionDescriptionDirty = false;
        _selectionLocationDirty = false;
        _selectionChecklistDirty = false;
        _selectionRecurrenceDirty = false;
        _selectionPendingPriority = null;
        _selectionPendingCompletion = null;
        _selectionPendingStartDelta = Duration.zero;
        _selectionPendingEndDelta = Duration.zero;
      }
      _selectionChecklistInitialValue = sharedChecklist ?? const [];
    }

    _updateSelectionController(
      controller: _selectionTitleController,
      nextValue: _selectionTitleInitialValue,
      isDirty: _selectionTitleDirty,
      setUpdating: (value) => _isUpdatingSelectionTitle = value,
      forceUpdate: selectionChanged,
    );
    _updateSelectionController(
      controller: _selectionDescriptionController,
      nextValue: _selectionDescriptionInitialValue,
      isDirty: _selectionDescriptionDirty,
      setUpdating: (value) => _isUpdatingSelectionDescription = value,
      forceUpdate: selectionChanged,
    );
    _updateSelectionController(
      controller: _selectionLocationController,
      nextValue: _selectionLocationInitialValue,
      isDirty: _selectionLocationDirty,
      setUpdating: (value) => _isUpdatingSelectionLocation = value,
      forceUpdate: selectionChanged,
    );

    if (selectionChanged || !_selectionChecklistDirty) {
      _isUpdatingSelectionChecklist = true;
      _selectionChecklistController.setItems(_selectionChecklistInitialValue);
      _isUpdatingSelectionChecklist = false;
    }
  }

  void _updateSelectionController({
    required TextEditingController controller,
    required String nextValue,
    required bool isDirty,
    required ValueChanged<bool> setUpdating,
    bool forceUpdate = false,
  }) {
    final target = nextValue;
    if (!forceUpdate && isDirty) {
      return;
    }
    if (controller.text == target) {
      return;
    }
    setUpdating(true);
    controller.value = TextEditingValue(
      text: target,
      selection: TextSelection.collapsed(offset: target.length),
    );
  }

  String _selectionFieldsSignatureFor(List<CalendarTask> tasks) {
    if (tasks.isEmpty) {
      return '';
    }
    final buffer = StringBuffer();
    for (final task in tasks) {
      buffer
        ..write(task.id)
        ..write('|')
        ..write(task.modifiedAt.microsecondsSinceEpoch)
        ..write('|')
        ..write(task.title.trim())
        ..write('|')
        ..write((task.description ?? '').trim())
        ..write('|')
        ..write((task.location ?? '').trim())
        ..write('|')
        ..write(_checklistSignature(task.checklist))
        ..write(';');
    }
    return buffer.toString();
  }

  String _checklistSignature(List<TaskChecklistItem> items) {
    final StringBuffer buffer = StringBuffer();
    for (final TaskChecklistItem item in items) {
      final String label = item.label.trim();
      if (label.isEmpty) {
        continue;
      }
      buffer
        ..write(label)
        ..write('-')
        ..write(item.isCompleted ? '1' : '0')
        ..write(';');
    }
    return buffer.toString();
  }

  String? _sharedRequiredField(
    List<CalendarTask> tasks,
    String Function(CalendarTask task) resolver,
  ) {
    if (tasks.isEmpty) {
      return null;
    }
    final first = resolver(tasks.first).trim();
    final allMatch = tasks.every((task) => resolver(task).trim() == first);
    return allMatch ? first : null;
  }

  String? _sharedOptionalField(
    List<CalendarTask> tasks,
    String? Function(CalendarTask task) resolver,
  ) {
    if (tasks.isEmpty) {
      return null;
    }
    final first = (resolver(tasks.first) ?? '').trim();
    final allMatch = tasks.every(
      (task) => (resolver(task) ?? '').trim() == first,
    );
    return allMatch ? first : null;
  }

  List<TaskChecklistItem>? _sharedChecklist(List<CalendarTask> tasks) {
    if (tasks.isEmpty) {
      return null;
    }
    final List<TaskChecklistItem> baseline = TaskChecklistController.normalize(
      tasks.first.checklist,
    );
    for (final CalendarTask task in tasks.skip(1)) {
      final List<TaskChecklistItem> candidate =
          TaskChecklistController.normalize(task.checklist);
      if (!_checklistsEqual(baseline, candidate)) {
        return null;
      }
    }
    return baseline;
  }

  bool _checklistsEqual(List<TaskChecklistItem> a, List<TaskChecklistItem> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      final TaskChecklistItem left = a[i];
      final TaskChecklistItem right = b[i];
      if (left.label.trim() != right.label.trim() ||
          left.isCompleted != right.isCompleted) {
        return false;
      }
    }
    return true;
  }

  bool _formValuesEqual(RecurrenceFormValue a, RecurrenceFormValue b) {
    return _formValueSignature(a) == _formValueSignature(b);
  }

  RecurrenceFormValue _formValueFromRule(RecurrenceRule? rule) {
    return RecurrenceFormValue.fromRule(rule);
  }

  String _formValueSignature(RecurrenceFormValue value) {
    final RecurrenceFormValue normalized = value.normalizeLimitFields();
    return <String>[
      normalized.frequency.name,
      normalized.interval.toString(),
      normalized.resolvedLimitMode.name,
      _dateSignature(normalized.until),
      normalized.count?.toString() ?? '',
      _intListSignature(normalized.weekdays),
      _recurrenceWeekdayListSignature(normalized.byDays),
      _intListSignature(normalized.byMonthDays),
      _intListSignature(normalized.byYearDays),
      _intListSignature(normalized.byWeekNumbers),
      _intListSignature(normalized.byMonths),
      _intListSignature(normalized.bySetPositions),
      _calendarDateTimeListSignature(normalized.rDates),
      _calendarDateTimeListSignature(normalized.exDates),
      _intListSignature(normalized.byHours),
      _intListSignature(normalized.byMinutes),
      _intListSignature(normalized.bySeconds),
    ].join('|');
  }

  int _defaultSelectionWeekday(List<CalendarTask> tasks) {
    for (final task in tasks) {
      final scheduled = _seriesStart(
        task,
        context.read<SettingsCubit>().state.displayTimeZone,
      );
      if (scheduled != null) {
        return scheduled.weekday;
      }
    }
    return DateTime.monday;
  }

  DateTime? _selectionReferenceStart(List<CalendarTask> tasks) {
    DateTime? referenceStart;
    for (final task in tasks) {
      final scheduled = _seriesStart(
        task,
        context.read<SettingsCubit>().state.displayTimeZone,
      );
      if (scheduled == null) {
        return null;
      }
      if (referenceStart == null) {
        referenceStart = scheduled;
        continue;
      }
      if (referenceStart != scheduled) {
        return null;
      }
    }
    return referenceStart;
  }

  String _recurrenceSignature(RecurrenceRule? rule) {
    final effective = rule ?? RecurrenceRule.none;
    return <String>[
      effective.frequency.name,
      effective.interval.toString(),
      _intListSignature(effective.byWeekdays ?? const <int>[]),
      _dateSignature(effective.until),
      effective.untilIsDate.toString(),
      effective.count?.toString() ?? '',
      _intListSignature(effective.bySeconds ?? const <int>[]),
      _intListSignature(effective.byMinutes ?? const <int>[]),
      _intListSignature(effective.byHours ?? const <int>[]),
      _recurrenceWeekdayListSignature(
        effective.byDays ?? const <RecurrenceWeekday>[],
      ),
      _intListSignature(effective.byMonthDays ?? const <int>[]),
      _intListSignature(effective.byYearDays ?? const <int>[]),
      _intListSignature(effective.byWeekNumbers ?? const <int>[]),
      _intListSignature(effective.byMonths ?? const <int>[]),
      _intListSignature(effective.bySetPositions ?? const <int>[]),
      effective.weekStart?.icsValue ?? '',
      _calendarDateTimeListSignature(effective.rDates),
      _calendarDateTimeListSignature(effective.exDates),
      _rawPropertiesSignature(effective.rawProperties),
    ].join('|');
  }

  bool _recurrenceEquals(RecurrenceRule a, RecurrenceRule b) {
    return _recurrenceSignature(a) == _recurrenceSignature(b);
  }

  String _dateSignature(DateTime? value) {
    return value?.toIso8601String() ?? '';
  }

  String _intListSignature(Iterable<int> values) {
    final List<int> sorted = List<int>.from(values)..sort();
    return sorted.join(',');
  }

  String _recurrenceWeekdayListSignature(Iterable<RecurrenceWeekday> values) {
    final List<String> sorted = values.map((entry) {
      final String position = entry.position?.toString() ?? '';
      return '${entry.weekday.icsValue}:$position';
    }).toList()..sort();
    return sorted.join(',');
  }

  String _calendarDateTimeListSignature(Iterable<CalendarDateTime> values) {
    final List<String> sorted = values.map((entry) {
      return <String>[
        entry.value.toIso8601String(),
        entry.tzid ?? '',
        entry.isAllDay.toString(),
        entry.isFloating.toString(),
      ].join(':');
    }).toList()..sort();
    return sorted.join(',');
  }

  String _rawPropertiesSignature(Iterable<CalendarRawProperty> values) {
    final List<String> sorted = values.map((property) {
      final List<String> parameters = property.parameters.map((parameter) {
        final List<String> parameterValues = List<String>.from(parameter.values)
          ..sort();
        return '${parameter.name}=${parameterValues.join('&')}';
      }).toList()..sort();
      return '${property.name}=${property.value}[${parameters.join(';')}]';
    }).toList()..sort();
    return sorted.join(',');
  }

  void _focusTask(CalendarTask task) {
    widget.onFocusTask?.call(task);
  }

  String _selectionScheduleLabel(CalendarTask task) {
    final DateTime? start = task.scheduledTime;
    if (start == null) {
      return context.l10n.draftTaskNoSchedule;
    }

    final DateTime? end = task.effectiveEndDate;
    if (end != null && end.isAfter(start)) {
      if (DateUtils.isSameDay(start, end)) {
        final String dateLabel = TimeFormatter.formatFriendlyDate(start);
        final String startTime = TimeFormatter.formatTime(start);
        final String endTime = TimeFormatter.formatTime(end);
        return '$dateLabel · $startTime – $endTime';
      }
      final String startLabel = TimeFormatter.formatFriendlyDate(start);
      final String endLabel = TimeFormatter.formatFriendlyDate(end);
      return '$startLabel → $endLabel';
    }

    return TimeFormatter.formatFriendlyDateTime(context.l10n, start);
  }

  bool _isCriticalPathCompleted(
    CalendarCriticalPath path,
    CalendarState state,
  ) {
    if (path.taskIds.isEmpty) {
      return false;
    }
    for (final String id in path.taskIds) {
      final CalendarTask? task = state.model.tasks[id];
      if (task == null || !task.isCompleted) {
        return false;
      }
    }
    return true;
  }

  bool _isTaskOnlyInCompletedPaths(CalendarTask task, CalendarState state) {
    final List<CalendarCriticalPath> paths = state.criticalPathsForTask(task);
    if (paths.isEmpty) {
      return false;
    }
    return paths.every((path) => _isCriticalPathCompleted(path, state));
  }

  void _handleSidebarSectionDragEnter(CalendarSidebarSection section) {
    widget.onNonGridDragRegionHoverChanged?.call(true);
    _stopSidebarAutoScroll();
    _expandSectionForDrag(section);
  }

  CalendarSidebarSection? get _activeEditorSection {
    final controller = _activePopoverController;
    return controller is _TaskEditPopoverController ? controller.section : null;
  }

  void _expandSectionForDrag(CalendarSidebarSection section) {
    final editorSection = _activeEditorSection;
    if (editorSection != null && editorSection != section) return;
    _sidebarController.expandSection(section);
  }

  Future<void> _toggleSection(CalendarSidebarSection section) async {
    final state = _sidebarController.state;
    final taskId = state.activePopoverTaskId;
    final editorSection = _activeEditorSection;
    if (taskId != null &&
        editorSection != null &&
        state.expandedSection == editorSection) {
      if (!await _canCloseTaskPopover(taskId) || !mounted) return;
      final current = _sidebarController.state;
      final anchor = current.activePopoverAnchorToken;
      if (current.expandedSection != state.expandedSection ||
          (anchor != null && anchor != state.activePopoverAnchorToken)) {
        return;
      }
      _closeTaskPopover(taskId);
    }
    _sidebarController.toggleSection(section);
  }

  void _handleSidebarDrop(
    CalendarSidebarSection section,
    CalendarDropDetails details,
  ) {
    _externalGridHoverSection = null;
    _dropHover.clear();
    _stopSidebarAutoScroll();
    widget.onNonGridDragRegionHoverChanged?.call(false);
    _handleTaskDroppedIntoSidebar(section, details.payload.task);
    widget.onDragPayloadConsumed?.call(details.payload);
  }

  void _handleTaskDroppedIntoSidebar(
    CalendarSidebarSection section,
    CalendarTask dropped,
  ) {
    final CalendarTask? source = context
        .read<B>()
        .state
        .model
        .tasks[dropped.id];
    if (source == null) {
      FeedbackSystem.showError(context, context.l10n.calendarTaskNotFound);
      return;
    }
    if (!section.acceptsTaskDrop(isScheduled: source.isScheduled)) return;
    final CalendarTask unscheduled = source.copyWith(
      scheduledTime: null,
      duration: null,
      endDate: null,
      startHour: null,
      modifiedAt: DateTime.now(),
    );
    context.read<B>().add(CalendarEvent.taskUpdated(task: unscheduled));
  }

  void _handleSidebarDragSessionStarted() {
    widget.onNonGridDragRegionHoverChanged?.call(false);
    if (_isTouchOnlyInput) {
      _expandSectionForDrag(CalendarSidebarSection.unscheduled);
    }
    widget.onDragSessionStarted?.call();
  }

  void _handleSidebarDragSessionEnded() {
    if (!mounted) return;
    _dropHover.clear();
    widget.onNonGridDragRegionHoverChanged?.call(false);
    _stopSidebarAutoScroll();
    widget.onDragSessionEnded?.call();
  }

  void _forwardSidebarGlobalPosition(
    Offset globalPosition, {
    bool notifyParent = true,
  }) {
    if (!mounted) return;
    _handleSidebarAutoScroll(globalPosition);
    if (notifyParent) {
      widget.onDragGlobalPositionChanged?.call(globalPosition);
    }
  }

  void _handleSidebarDragTargetHover(CalendarDropDetails details) {
    widget.onNonGridDragRegionHoverChanged?.call(true);
    _forwardSidebarGlobalPosition(details.globalPosition, notifyParent: false);
  }

  void _handleSidebarAutoScroll(Offset globalPosition) {
    if (!_scrollController.hasClients) {
      _stopSidebarAutoScroll();
      return;
    }
    final ScrollPosition position = _scrollController.position;
    if (!position.hasPixels ||
        (position.maxScrollExtent - position.minScrollExtent).abs() <= 0.5) {
      _stopSidebarAutoScroll();
      return;
    }
    final BuildContext? viewportContext = _scrollViewportKey.currentContext;
    final RenderBox? viewport =
        viewportContext?.findRenderObject() as RenderBox?;
    if (viewport == null || !viewport.hasSize) {
      _stopSidebarAutoScroll();
      return;
    }
    final Size viewportSize = viewport.size;
    final double height = viewportSize.height;
    if (!height.isFinite || height <= 0) {
      _stopSidebarAutoScroll();
      return;
    }
    final double width = viewportSize.width;
    if (!width.isFinite || width <= 0) {
      _stopSidebarAutoScroll();
      return;
    }
    final Offset local = viewport.globalToLocal(globalPosition);
    final double pointerX = local.dx;
    final bool isPointerWithinSidebar =
        pointerX >= -_autoScrollHorizontalSlop &&
        pointerX <= width + _autoScrollHorizontalSlop;
    if (!isPointerWithinSidebar) {
      _stopSidebarAutoScroll();
      return;
    }
    if (local.dy < 0 || local.dy > height) {
      _stopSidebarAutoScroll();
      return;
    }

    final double fastBandHeight = math.min(
      _layoutTheme.edgeScrollFastBandHeight,
      height / 2,
    );
    final double slowBandHeight = math.min(
      _layoutTheme.edgeScrollSlowBandHeight,
      height / 2,
    );
    final double fastSpeed = _layoutTheme.edgeScrollFastOffsetPerFrame;
    final double slowSpeed = _layoutTheme.edgeScrollSlowOffsetPerFrame;

    double? offsetPerFrame;
    if (local.dy <= fastBandHeight || local.dy < 0) {
      offsetPerFrame = -fastSpeed;
    } else if (local.dy <= fastBandHeight + slowBandHeight) {
      offsetPerFrame = -slowSpeed;
    } else if (local.dy >= height - fastBandHeight || local.dy > height) {
      offsetPerFrame = fastSpeed;
    } else if (local.dy >= height - (fastBandHeight + slowBandHeight)) {
      offsetPerFrame = slowSpeed;
    }

    if (offsetPerFrame == null) {
      _stopSidebarAutoScroll();
      return;
    }

    final double currentOffset = position.pixels;
    if ((offsetPerFrame < 0 &&
            currentOffset <= position.minScrollExtent + 0.5) ||
        (offsetPerFrame > 0 &&
            currentOffset >= position.maxScrollExtent - 0.5)) {
      _stopSidebarAutoScroll();
      return;
    }

    _startSidebarAutoScroll(offsetPerFrame);
  }

  void _startSidebarAutoScroll(double offsetPerFrame) {
    _sidebarAutoScrollOffsetPerFrame = offsetPerFrame;
    _sidebarAutoScrollTicker ??= createTicker(_onSidebarAutoScrollTick);
    if (!(_sidebarAutoScrollTicker!.isActive)) {
      _sidebarAutoScrollTicker!.start();
    }
  }

  void _onSidebarAutoScrollTick(Duration elapsed) {
    if (_sidebarAutoScrollOffsetPerFrame.abs() < 0.01 ||
        !_scrollController.hasClients) {
      _stopSidebarAutoScroll();
      return;
    }
    final ScrollPosition position = _scrollController.position;
    if (!position.hasPixels) {
      _stopSidebarAutoScroll();
      return;
    }
    final double currentOffset = _scrollController.offset;
    final double nextOffset = (currentOffset + _sidebarAutoScrollOffsetPerFrame)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((nextOffset - currentOffset).abs() <= 0.1) {
      _stopSidebarAutoScroll();
      return;
    }
    _scrollController.jumpTo(nextOffset);
  }

  void _stopSidebarAutoScroll() {
    _sidebarAutoScrollOffsetPerFrame = 0;
    if (_sidebarAutoScrollTicker?.isActive ?? false) {
      _sidebarAutoScrollTicker!.stop();
    }
  }

  void _handleResizePointerDown(PointerDownEvent event) {
    if (_activeResizePointerId != null) {
      return;
    }
    _activeResizePointerId = event.pointer;
    _sidebarController.beginResize();
  }

  void _handleResizePointerMove(PointerMoveEvent event) {
    if (_activeResizePointerId != event.pointer) {
      return;
    }
    final double deltaX = event.delta.dx;
    if (deltaX == 0) {
      return;
    }
    _sidebarController.adjustWidth(deltaX);
  }

  void _handleResizePointerUp(PointerUpEvent event) {
    if (_activeResizePointerId != event.pointer) {
      return;
    }
    _activeResizePointerId = null;
    _sidebarController.endResize();
  }

  void _handleResizePointerCancel(PointerCancelEvent event) {
    if (_activeResizePointerId != event.pointer) {
      return;
    }
    _activeResizePointerId = null;
    _sidebarController.endResize();
  }

  bool get requiresLongPressForDrag => _isTouchOnlyInput;

  CalendarTaskSheetActions<B> get _taskSheetActions =>
      CalendarTaskSheetActions<B>(
        context: context,
        locate: context.read,
        clipboardController: _taskClipboardController,
      );

  List<TaskContextAction> _sidebarInlineActions(
    CalendarTask task,
    CalendarState state, {
    ValueChanged<CalendarEvent>? onSelectionRequested,
  }) => _taskSheetActions.forTask(
    task,
    state,
    onExport: () => _exportTaskIcs(task),
    isExportEnabled: () => mounted && !_taskExports.value.containsKey(task.id),
    exportEnabledListenable: _taskExports,
    onSelectionRequested: onSelectionRequested,
  );

  void _copyTaskForPaste(CalendarTask task) =>
      _taskSheetActions.copyForPaste(task);

  Future<void> _showPasteDestination() async {
    final template = _taskClipboardController.template;
    if (template == null) return;
    final destination = await showAdaptiveBottomSheet<DateTime>(
      context: context.calendarModalContext,
      isScrollControlled: true,
      preferDialogOnMobile: true,
      surfacePadding: EdgeInsets.zero,
      useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
      builder: (_) => CalendarTaskPasteSheet(
        taskTitle: template.title,
        initialValue: context.read<B>().state.selectedDate,
      ),
    );
    if (!mounted || destination == null) return;
    context.read<B>().add(
      CalendarEvent.taskRepeated(
        template: template,
        scheduledTime: destination,
      ),
    );
  }

  @visibleForTesting
  void debugCopyTaskForPaste(CalendarTask task) {
    _copyTaskForPaste(task);
  }

  Future<void> _copyTaskShareText(CalendarTask task) =>
      _taskSheetActions.copyShareText(task);

  Future<void> _shareTaskIcs(CalendarTask task) =>
      _taskSheetActions.share(task);

  Future<void> _handleCreateCriticalPath({String? taskId}) async {
    await _promptForCriticalPathName(
      title: context.l10n.calendarCriticalPathsNew,
      onSubmit: (name) {
        context.read<B>().add(
          CalendarEvent.criticalPathCreated(name: name, taskId: taskId),
        );
      },
    );
  }

  Future<void> _handleRenameCriticalPath(CalendarCriticalPath path) async {
    await _promptForCriticalPathName(
      title: context.l10n.calendarCriticalPathRenameTitle,
      initialValue: path.name,
      onSubmit: (name) {
        context.read<B>().add(
          CalendarEvent.criticalPathRenamed(pathId: path.id, name: name),
        );
      },
    );
    if (!mounted) {
      return;
    }
  }

  Future<void> _handleDeleteCriticalPath(CalendarCriticalPath path) async {
    final bool confirmed = await _confirmCriticalPathDeletion(path);
    if (!mounted) {
      return;
    }
    if (!confirmed) {
      return;
    }
    if (_activeCriticalPathId == path.id) {
      setState(() {
        _activeCriticalPathId = null;
      });
    }
    context.read<B>().add(CalendarEvent.criticalPathDeleted(pathId: path.id));
  }

  void _handleFocusCriticalPath(CalendarCriticalPath? path) {
    context.read<B>().add(CalendarEvent.criticalPathFocused(pathId: path?.id));
  }

  void _handleOpenCriticalPath(CalendarCriticalPath path) {
    setState(() {
      if (_activeCriticalPathId == path.id) {
        _activeCriticalPathId = null;
        return;
      }
      _criticalPathsExpanded = true;
      _activeCriticalPathId = path.id;
    });
  }

  void _closeActiveCriticalPath() {
    if (_activeCriticalPathId == null) {
      return;
    }
    setState(() {
      _activeCriticalPathId = null;
    });
  }

  void _toggleCriticalPathsExpanded() {
    setState(() {
      _criticalPathsExpanded = !_criticalPathsExpanded;
      if (!_criticalPathsExpanded) {
        _activeCriticalPathId = null;
      }
    });
  }

  void _showAddTaskSection() {
    setState(() {
      _criticalPathsExpanded = false;
      _activeCriticalPathId = null;
    });
  }

  void _hideAddTaskSection() {
    if (_isTaskFormActionLocked) {
      return;
    }
    setState(() {
      _criticalPathsExpanded = true;
      _activeCriticalPathId = null;
    });
  }

  void _handleCriticalPathReorder(String pathId, List<String> orderedTaskIds) {
    context.read<B>().add(
      CalendarEvent.criticalPathReordered(
        pathId: pathId,
        orderedTaskIds: orderedTaskIds,
      ),
    );
  }

  Future<void> _openCriticalPathSearch() async {
    final CalendarCriticalPath? targetPath = _activeCriticalPathId != null
        ? context.read<B>().state.model.criticalPaths[_activeCriticalPathId!]
        : context.read<B>().state.focusedCriticalPath;
    if (targetPath == null) {
      return;
    }
    await showCalendarTaskSearch(
      context: context,
      bloc: context.read<B>(),
      locate: context.read,
      targetPath: targetPath,
      clipboardController: _taskClipboardController,
      requiresLongPressForDrag: requiresLongPressForDrag,
      taskTileBuilder:
          (
            CalendarTask task, {
            required CalendarTask visibleTask,
            Widget? metadata,
            Widget? trailing,
            bool requiresLongPress = false,
            VoidCallback? onTap,
            VoidCallback? onDragStart,
            bool allowContextMenu = false,
          }) => TaskSidebarSearchTaskTile<B>(
            key: ValueKey(task.id),
            sidebar: this,
            task: task,
            visibleTask: visibleTask,
            metadata: metadata,
            trailing: trailing,
            requiresLongPress: requiresLongPress,
            onTap: onTap,
            onDragStart: onDragStart,
            allowContextMenu: allowContextMenu,
          ),
    );
  }

  Future<void> _openCriticalPathSearchForPath(CalendarCriticalPath path) async {
    final Set<String> excludedTaskIds = <String>{}..addAll(path.taskIds);
    await showCalendarTaskSearch(
      context: context,
      bloc: context.read<B>(),
      locate: context.read,
      targetPath: path,
      clipboardController: _taskClipboardController,
      excludedTaskIds: excludedTaskIds,
      requiresLongPressForDrag: requiresLongPressForDrag,
      taskTileBuilder:
          (
            CalendarTask task, {
            required CalendarTask visibleTask,
            Widget? metadata,
            Widget? trailing,
            bool requiresLongPress = false,
            VoidCallback? onTap,
            VoidCallback? onDragStart,
            bool allowContextMenu = false,
          }) => TaskSidebarSearchTaskTile<B>(
            key: ValueKey(task.id),
            sidebar: this,
            task: task,
            visibleTask: visibleTask,
            metadata: metadata,
            trailing: trailing,
            requiresLongPress: requiresLongPress,
            onTap: onTap,
            onDragStart: onDragStart,
            allowContextMenu: allowContextMenu,
          ),
    );
  }

  Future<void> _showAddToCriticalPathPicker(CalendarTask task) =>
      _taskSheetActions.addToPath(task);

  void _toggleSidebarTaskCompletion(CalendarTask task, bool completed) {
    if (task.isOccurrence) {
      context.read<B>().add(
        CalendarEvent.taskOccurrenceUpdated(
          taskId: task.baseId,
          occurrenceId: task.id,
          isCompleted: completed,
        ),
      );
      return;
    }
    context.read<B>().add(
      CalendarEvent.taskCompleted(taskId: task.baseId, completed: completed),
    );
  }

  Future<void> _promptForCriticalPathName({
    required String title,
    String? initialValue,
    required ValueChanged<String> onSubmit,
  }) async {
    final String? name = await promptCriticalPathName(
      context: context,
      title: title,
      initialValue: initialValue,
    );
    if (name != null) {
      onSubmit(name);
    }
  }

  Future<bool> _confirmCriticalPathDeletion(CalendarCriticalPath path) async {
    final BuildContext modalContext = context.calendarModalContext;
    final result = await confirm(
      modalContext,
      title: context.l10n.calendarCriticalPathDeleteTitle,
      message: context.l10n.calendarRemovePathConfirm(path.name),
      confirmLabel: context.l10n.commonDelete,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: true,
    );
    return result ?? false;
  }

  void _deleteSidebarTask(CalendarTask task) {
    context.read<B>().add(CalendarEvent.taskDeleted(taskId: task.id));
    _closeTaskPopover(task.id);
  }

  List<AxiMenuAction> _sidebarContextMenuItems(
    CalendarTask task,
    CalendarState state,
  ) {
    return [
      for (final action in _taskSheetActions.selectionActions(task, state))
        AxiMenuAction(
          key: action.key,
          icon: action.icon,
          label: action.label,
          onPressed: action.onSelected,
        ),
      AxiMenuAction(
        key: (task.id, 'edit-schedule'),
        icon: Icons.event_outlined,
        label: context.l10n.calendarScheduleLabel,
        onPressed: () => _showTaskEditSheet(
          context,
          task,
          initialFocus: EditTaskInitialFocus.schedule,
        ),
      ),
      AxiMenuAction(
        key: (task.id, 'edit-deadline'),
        icon: Icons.timer_outlined,
        label: context.l10n.calendarDeadlineLabel,
        onPressed: () => _showTaskEditSheet(
          context,
          task,
          initialFocus: EditTaskInitialFocus.deadline,
        ),
      ),
      AxiMenuAction(
        key: (task.id, 'copy'),
        icon: Icons.copy_outlined,
        label: context.l10n.calendarCopyTask,
        onPressed: () => _copyTaskForPaste(task),
      ),
      AxiMenuAction(
        key: (task.id, 'share'),
        icon: LucideIcons.send,
        label: context.l10n.commonShare,
        onPressed: () => _shareTaskIcs(task),
      ),
      AxiMenuAction(
        key: (task.id, 'copy-share-text'),
        icon: Icons.share_outlined,
        label: context.l10n.calendarCopyToClipboardAction,
        onPressed: () => _copyTaskShareText(task),
      ),
      AxiMenuAction(
        key: (task.id, 'add-to-path'),
        icon: Icons.route,
        label: context.l10n.calendarCriticalPathAddToTitle,
        onPressed: () => _showAddToCriticalPathPicker(task),
      ),
      AxiMenuAction(
        key: (task.id, 'delete'),
        icon: Icons.delete_outline,
        label: context.l10n.calendarDeleteTask,
        destructive: true,
        onPressed: () => _deleteSidebarTask(task),
      ),
    ];
  }

  bool _shouldUseSheetMenus(BuildContext context) {
    final bool hasMouse =
        RendererBinding.instance.mouseTracker.mouseIsConnected;
    final commandSurface = resolveCommandSurface(context);
    if (commandSurface == CommandSurface.menu) {
      return false;
    }
    return ResponsiveHelper.isCompact(context) || !hasMouse;
  }

  Future<bool> showTaskEditor(CalendarTask task) =>
      _showTaskEditSheet(context, task);

  Future<bool> _showTaskEditSheet(
    BuildContext context,
    CalendarTask task, {
    EditTaskInitialFocus initialFocus = EditTaskInitialFocus.title,
  }) async {
    notifyCalendarTaskDragTipTaskPickedUp(context);
    final calendarBloc = context.read<B>();
    final calendarState = calendarBloc.state;
    final zone = context.read<SettingsCubit?>()?.state.displayTimeZone;
    final CalendarTask? displayTask = calendarState.model.resolveTaskInstance(
      task.id,
    );
    if (displayTask == null || displayTask.id != task.id) {
      FeedbackSystem.showError(context, context.l10n.calendarTaskNotFound);
      return false;
    }
    if (!TaskEditSessionTracker.instance.begin(task.id, this)) {
      return false;
    }
    final String baseId = displayTask.baseId;
    final bool shouldUpdateOccurrence =
        !calendarState.model.tasks.containsKey(task.id) &&
        displayTask.isOccurrence;
    final scaffoldMessenger = ScaffoldMessenger.maybeOf(context);
    final LocationAutocompleteHelper locationHelper =
        LocationAutocompleteHelper.fromState(calendarState);
    final CalendarMethod? collectionMethod =
        calendarState.model.collection?.method;
    final closeController = EditTaskCloseController();
    try {
      final FocusNode? focusedInput = FocusManager.instance.primaryFocus;
      if (focusedInput != null && focusedInput.isTextInputFocused) {
        focusedInput.unfocus();
      }
      final BuildContext modalContext = context.calendarModalContext;
      final selected = await showAdaptiveBottomSheet<bool>(
        context: modalContext,
        enableDrag: false,
        isScrollControlled: true,
        useBottomSafeArea: context.calendarUseSheetBottomSafeArea,
        surfacePadding: EdgeInsets.zero,
        showCloseButton: false,
        builder: (sheetContext) {
          final mediaQuery = MediaQuery.of(sheetContext);
          final double maxHeight =
              mediaQuery.size.height - mediaQuery.viewPadding.vertical;
          void closeSheet({bool selected = false}) {
            _sidebarController.setActivePopoverTaskId(null);
            TaskEditSessionTracker.instance.end(task.id, this);
            Navigator.of(sheetContext).pop(selected);
          }

          return BlocProvider.value(
            value: calendarBloc,
            child: BlocBuilder<B, CalendarState>(
              buildWhen: (previous, current) =>
                  previous.isSelectionMode != current.isSelectionMode ||
                  previous.selectedTaskIds != current.selectedTaskIds,
              builder: (context, state) => EditTaskDropdown<B>(
                task: displayTask,
                displayTimeZone: zone ?? state.displayTimeZone,
                collection: state.model.collection,
                initialFocus: initialFocus,
                maxHeight: maxHeight,
                isSheet: true,
                closeController: closeController,
                inlineActions: _sidebarInlineActions(
                  displayTask,
                  state,
                  onSelectionRequested: (event) async {
                    if (!await closeController.requestPassiveClose() ||
                        !sheetContext.mounted ||
                        ModalRoute.of(sheetContext)?.isCurrent != true) {
                      return;
                    }
                    if (!context.mounted) return;
                    context.read<B>().add(event);
                    await closeSheetWithKeyboardDismiss(
                      sheetContext,
                      () => closeSheet(selected: true),
                    );
                  },
                ),
                collectionMethod: collectionMethod,
                onClose: closeSheet,
                scaffoldMessenger: scaffoldMessenger,
                locationHelper: locationHelper,
                onTaskUpdated: (updatedTask) => context.read<B>().saveTaskEdit(
                  CalendarEvent.taskUpdated(task: updatedTask),
                ),
                onOccurrenceUpdated: shouldUpdateOccurrence
                    ? (
                        updatedTask,
                        scope, {
                        required bool scheduleTouched,
                        required bool checklistTouched,
                        required bool completionTouched,
                      }) async {
                        if (scheduleTouched ||
                            checklistTouched ||
                            completionTouched) {
                          return await context.read<B>().saveTaskEdit(
                            CalendarEvent.taskOccurrenceUpdated(
                              taskId: baseId,
                              occurrenceId: task.id,
                              scheduledTime: scheduleTouched
                                  ? updatedTask.scheduledTime
                                  : null,
                              duration: scheduleTouched
                                  ? updatedTask.duration
                                  : null,
                              endDate: scheduleTouched
                                  ? updatedTask.endDate
                                  : null,
                              isCompleted: completionTouched
                                  ? updatedTask.isCompleted
                                  : null,
                              checklist: checklistTouched
                                  ? updatedTask.checklist
                                  : null,
                              range: scheduleTouched ? scope.range : null,
                            ),
                          );
                        }
                        return null;
                      }
                    : null,
                onTaskDeleted: (taskId) {
                  context.read<B>().add(
                    CalendarEvent.taskDeleted(taskId: taskId),
                  );
                },
              ),
            ),
          );
        },
      );
      return selected == true;
    } finally {
      TaskEditSessionTracker.instance.end(task.id, this);
    }
  }

  @visibleForTesting
  CalendarSidebarState get debugSidebarState => _sidebarController.state;

  @visibleForTesting
  void debugReorderUnscheduledTasks({
    required List<CalendarTask> visibleTasks,
    required List<CalendarTask> allTasks,
    required int oldIndex,
    required int newIndex,
  }) {
    _handleTaskListReorder(
      visibleTasks: visibleTasks,
      allTasks: allTasks,
      cache: _unscheduledOrder,
      section: CalendarSidebarSection.unscheduled,
      oldIndex: oldIndex,
      newIndex: newIndex,
    );
  }

  List<CalendarTask> _sortTasksByDeadline(List<CalendarTask> tasks) {
    final model = context.read<B>().state.model;
    final deadlines = {
      for (final task in tasks)
        if (task.deadline != null)
          task.id: model.resolveTaskSchedule(task).deadline,
    };
    return [...tasks]..sort((a, b) {
      final first = deadlines[a.id];
      final second = deadlines[b.id];
      if (first == null && second == null) {
        return b.createdAt.compareTo(a.createdAt);
      }
      if (first == null) return 1;
      if (second == null) return -1;
      return first.compareTo(second);
    });
  }

  List<CalendarTask> _sortTaskList(
    List<CalendarTask> tasks,
    CalendarTaskListSortMode mode,
  ) {
    if (mode.allowsManualReorder) {
      return tasks;
    }
    final List<CalendarTask> sorted = List<CalendarTask>.from(tasks);
    sorted.sort(switch (mode) {
      CalendarTaskListSortMode.manual => _compareByDateAdded,
      CalendarTaskListSortMode.dateAdded => _compareByDateAdded,
      CalendarTaskListSortMode.oldestFirst => (a, b) {
        final byDate = a.createdAt.compareTo(b.createdAt);
        return byDate == 0 ? a.title.compareTo(b.title) : byDate;
      },
      CalendarTaskListSortMode.importance => _compareByImportance,
    });
    return sorted;
  }

  int _compareByDateAdded(CalendarTask a, CalendarTask b) {
    final int createdComparison = b.createdAt.compareTo(a.createdAt);
    if (createdComparison != 0) {
      return createdComparison;
    }
    return a.title.compareTo(b.title);
  }

  int _compareByImportance(CalendarTask a, CalendarTask b) {
    final int priorityComparison = a.effectivePriority.sidebarImportanceRank
        .compareTo(b.effectivePriority.sidebarImportanceRank);
    if (priorityComparison != 0) {
      return priorityComparison;
    }
    return _compareByDateAdded(a, b);
  }

  List<String> _deriveOrder(List<CalendarTask> tasks, List<String> cache) {
    final Set<String> presentIds = tasks.map((task) => task.id).toSet();
    final Set<String> seen = <String>{};
    final List<String> order = <String>[];
    for (final String id in cache) {
      if (presentIds.contains(id) && seen.add(id)) {
        order.add(id);
      }
    }
    for (final CalendarTask task in tasks) {
      if (seen.add(task.id)) {
        order.add(task.id);
      }
    }
    return order;
  }

  List<CalendarTask> _orderedTasksFromOrder(
    List<CalendarTask> tasks,
    List<String> order,
  ) {
    final tasksById = <String, CalendarTask>{
      for (final task in tasks) task.id: task,
    };
    return [for (final id in order) ?tasksById.remove(id), ...tasksById.values];
  }

  void _handleTaskListReorder({
    required List<CalendarTask> visibleTasks,
    required List<CalendarTask> allTasks,
    required List<String> cache,
    required CalendarSidebarSection section,
    required int oldIndex,
    required int newIndex,
  }) {
    if (visibleTasks.isEmpty) {
      return;
    }
    final List<String> fullOrder = _deriveOrder(allTasks, cache);
    final Set<String> allIds = allTasks.map((task) => task.id).toSet();
    final List<String> visibleOrder = [
      for (final CalendarTask task in visibleTasks)
        if (allIds.contains(task.id)) task.id,
    ];
    if (oldIndex < 0 || oldIndex >= visibleOrder.length) {
      return;
    }
    if (newIndex < 0 || newIndex >= visibleOrder.length) {
      return;
    }
    if (oldIndex == newIndex) return;
    final moved = visibleOrder.removeAt(oldIndex);
    visibleOrder.insert(newIndex, moved);
    final visibleIds = visibleOrder.toSet();
    final replacements = visibleOrder.iterator;
    final nextOrder = [
      for (final id in fullOrder)
        if (visibleIds.contains(id) && replacements.moveNext())
          replacements.current
        else
          id,
    ];
    unawaited(_saveTaskListOrder(section, nextOrder));
  }

  Future<void> _saveTaskListOrder(
    CalendarSidebarSection section,
    List<String> order,
  ) async {
    final saveInProgress = _pendingTaskOrders.containsKey(section);
    setState(() => _pendingTaskOrders[section] = order);
    if (saveInProgress) return;

    final settings = context.read<SettingsCubit>();
    final isReminder = section == CalendarSidebarSection.reminders;
    final save = isReminder
        ? settings.saveReminderSidebarOrder
        : settings.saveUnscheduledSidebarOrder;
    try {
      while (mounted) {
        final pending = _pendingTaskOrders[section]!;
        await save(pending);
        if (!mounted) return;
        final confirmed = isReminder
            ? settings.state.reminderSidebarOrder
            : settings.state.unscheduledSidebarOrder;
        if (!listEquals(confirmed, pending)) {
          FeedbackSystem.showExplanation(
            context,
            isReminder
                ? context.l10n.calendarReminderOrderSaveFailed
                : context.l10n.calendarTaskOrderSaveFailed,
            tone: FeedbackTone.warning,
          );
          return;
        }
        if (identical(_pendingTaskOrders[section], pending)) return;
      }
    } finally {
      if (mounted) setState(() => _pendingTaskOrders.remove(section));
    }
  }

  TaskPriority _currentPriority() {
    return _draftController.selectedPriority;
  }

  bool get _shouldValidateQuickTask =>
      _hasAttemptedQuickTaskSubmit || _quickTaskError != null;

  AutovalidateMode get _quickTaskAutovalidateMode => _shouldValidateQuickTask
      ? AutovalidateMode.always
      : AutovalidateMode.disabled;

  String? _validateQuickTaskTitle(String? raw) {
    if (_quickTaskError != null) {
      return _quickTaskError;
    }
    return TaskTitleValidation.validate(raw ?? '', context.l10n);
  }

  List<CalendarCriticalPath> _queuedPathsForState(CalendarState state) {
    final Map<String, CalendarCriticalPath> byId = state.model.criticalPaths;
    return _queuedCriticalPathIds
        .map((id) => byId[id])
        .whereType<CalendarCriticalPath>()
        .toList();
  }

  void _activateQuickTaskValidation() {
    if (_hasAttemptedQuickTaskSubmit) {
      return;
    }
    setState(() {
      _hasAttemptedQuickTaskSubmit = true;
    });
  }

  void _clearQuickTaskValidationState() {
    if (!_hasAttemptedQuickTaskSubmit && _quickTaskError == null) {
      return;
    }
    setState(() {
      _hasAttemptedQuickTaskSubmit = false;
      _quickTaskError = null;
    });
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

  void _clearQueuedCriticalPaths() {
    if (_queuedCriticalPathIds.isEmpty) {
      return;
    }
    setState(() => _queuedCriticalPathIds.clear());
  }

  void _handleCalendarStateChanged(BuildContext context, CalendarState state) {
    _pruneTaskPopovers(state);

    final pendingTaskCreation = _pendingTaskCreation;
    if (pendingTaskCreation != null) {
      if (state.isTaskCreationSubmitting &&
          pendingTaskCreation.phase == _TaskCreationPhase.dispatched) {
        _pendingTaskCreation = (
          origin: pendingTaskCreation.origin,
          phase: _TaskCreationPhase.submitting,
          restoreTitleFocus: pendingTaskCreation.restoreTitleFocus,
          submittedTitleText: pendingTaskCreation.submittedTitleText,
        );
        if (pendingTaskCreation.restoreTitleFocus) {
          switch (pendingTaskCreation.origin) {
            case _TaskCreationOrigin.main:
              _titleFocusNode.requestFocus();
            case _TaskCreationOrigin.unscheduledInline:
              _unscheduledInlineTitleFocusNode.requestFocus();
            case _TaskCreationOrigin.reminderInline:
              _reminderInlineTitleFocusNode.requestFocus();
          }
        }
      } else if (!state.isTaskCreationSubmitting &&
          pendingTaskCreation.phase != _TaskCreationPhase.choosingTimeZone &&
          (pendingTaskCreation.phase == _TaskCreationPhase.submitting ||
              state.taskCreationError != null)) {
        _pendingTaskCreation = null;
        final CalendarTaskCreationError? error = state.taskCreationError;
        if (error != null || state.lastCreatedTaskId == null) {
          if (pendingTaskCreation.origin == _TaskCreationOrigin.main) {
            setState(() {
              _quickTaskError =
                  error?.resolve(context.l10n) ??
                  context.l10n.calendarErrorAddFailed;
            });
            _addTaskFormKey.currentState?.validate();
          } else {
            FeedbackSystem.showError(
              context,
              error?.resolve(context.l10n) ??
                  context.l10n.calendarErrorAddFailed,
            );
          }
          return;
        }
        final created = state.model.tasks[state.lastCreatedTaskId];
        if (created != null && (created.isUnscheduled || created.isReminder)) {
          _placeCreatedTask(created, pendingTaskCreation.origin);
        }
        switch (pendingTaskCreation.origin) {
          case _TaskCreationOrigin.main:
            _clearQueuedCriticalPaths();
            _clearQuickTaskTitle(
              restoreTitleFocus: pendingTaskCreation.restoreTitleFocus,
              submittedTitleText: pendingTaskCreation.submittedTitleText,
            );
          case _TaskCreationOrigin.unscheduledInline:
            if (_unscheduledInlineTitleController.text ==
                pendingTaskCreation.submittedTitleText) {
              _unscheduledInlineTitleController.clear();
            }
            if (pendingTaskCreation.restoreTitleFocus) {
              _unscheduledInlineTitleFocusNode.requestFocus();
            }
          case _TaskCreationOrigin.reminderInline:
            setState(() {
              _reminderInlineDeadline = null;
              _reminderInlineDeadlineMissing = false;
            });
            if (_reminderInlineTitleController.text ==
                pendingTaskCreation.submittedTitleText) {
              _reminderInlineTitleController.clear();
            }
            if (pendingTaskCreation.restoreTitleFocus) {
              _reminderInlineTitleFocusNode.requestFocus();
            }
        }
        if (state.criticalPathMutationError != null) {
          FeedbackSystem.showError(
            context,
            context.l10n.calendarCriticalPathAddAfterSaveFailed,
          );
        }
        return;
      }
    }

    if (!state.isCriticalPathMutating && _awaitingCriticalPathCreate) {
      _awaitingCriticalPathCreate = false;
      final String? pendingName = _pendingCriticalPathName;
      _pendingCriticalPathName = null;
      final String? createdPathId = state.criticalPathMutationError == null
          ? state.lastCreatedCriticalPathId
          : null;
      if (createdPathId == null || pendingName == null) {
        if (state.criticalPathMutationError != null) {
          FeedbackSystem.showError(
            context,
            context.l10n.calendarCriticalPathCreateFailed,
          );
        }
      } else {
        _addQueuedCriticalPath(createdPathId);
        FeedbackSystem.showSuccess(
          context,
          context.l10n.calendarCriticalPathQueuedCreate(pendingName),
        );
      }
      return;
    }
  }

  Future<void> _queueCriticalPathForDraft() async {
    final locate = context.read;
    await showCriticalPathPicker(
      context: context,
      paths: locate<B>().state.criticalPaths,
      bloc: locate<B>(),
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
        _pendingCriticalPathName = name;
        _awaitingCriticalPathCreate = true;
        locate<B>().add(CalendarEvent.criticalPathCreated(name: name));
        return null;
      },
    );
  }

  Future<void> _addTask({required bool restoreTitleFocus}) async {
    if (_isTaskFormActionLocked) {
      return;
    }
    _activateQuickTaskValidation();
    _checklistController.commitPendingEntry();
    final bool isValid = _addTaskFormKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }

    if (!_draftController.metadata.validate()) {
      if (!_sidebarController.state.showAdvancedOptions) {
        _sidebarController.toggleAdvancedOptions();
      }
      return;
    }

    if (!_draftController.recurrenceInputsValid) {
      _sidebarController.setAdvancedOptionsVisible(true);
      return;
    }

    final rawTitle = _titleController.text.trim();
    if (rawTitle.isEmpty) return;
    if (_quickTaskError != null) {
      setState(() {
        _quickTaskError = null;
      });
      _addTaskFormKey.currentState?.validate();
    }
    final title = rawTitle;

    final priority = _currentPriority();
    final hasLocation = _locationController.text.trim().isNotEmpty;
    final hasSchedule =
        _draftController.startTime != null && _draftController.endTime != null;
    final hasRecurrence = _advancedRecurrence.isActive;
    final List<String>? categories = resolveCategoryOverride(
      base: null,
      categories: _draftController.categories,
    );
    final bool hasIcsMetaFields =
        _draftController.status != null ||
        _draftController.transparency != null ||
        (categories?.isNotEmpty ?? false) ||
        _draftController.url != null ||
        _draftController.geo != null ||
        _draftController.advancedAlarms.isNotEmpty;
    final List<CalendarAlarm> mergedAlarms = _draftController.reminders
        .mergeWithAdvancedAlarms(_draftController.advancedAlarms);
    final List<CalendarAlarm>? alarms = hasIcsMetaFields
        ? resolveAlarmOverride(base: null, alarms: mergedAlarms)
        : null;
    final CalendarIcsMeta? icsMeta = applyIcsMetaOverrides(
      base: null,
      status: _draftController.status,
      transparency: _draftController.transparency,
      categories: categories,
      url: _draftController.url,
      geo: _draftController.geo,
      alarms: alarms,
    );
    final bool hasIcsMeta = icsMeta != null;

    final List<String> queuedPathIds = List<String>.from(
      _queuedCriticalPathIds,
    );
    final locate = context.read;
    setState(() {
      _pendingTaskCreation = (
        origin: _TaskCreationOrigin.main,
        phase: _TaskCreationPhase.dispatched,
        restoreTitleFocus: restoreTitleFocus,
        submittedTitleText: _titleController.text,
      );
    });
    if (restoreTitleFocus) {
      _titleFocusNode.requestFocus();
    }

    var zone = locate<SettingsCubit>().state.displayTimeZone;
    final wallStart = _draftController.startTime;
    if (hasRecurrence && wallStart != null && zone.followsDevice) {
      _setTaskCreationPhase(_TaskCreationPhase.choosingTimeZone);
      String? id;
      try {
        id = await resolveCalendarDeviceTimeZone(context, wallTime: wallStart);
      } finally {
        if (mounted && id == null) setState(() => _pendingTaskCreation = null);
      }
      if (!mounted || id == null) return;
      zone = DisplayTimeZone.named(id)!;
      _setTaskCreationPhase(_TaskCreationPhase.dispatched);
    }
    final schedule = _draftController.resolveSchedule(zone);
    if (schedule == null) {
      setState(() => _pendingTaskCreation = null);
      FeedbackSystem.showError(
        context,
        context.l10n.calendarTimeZoneInvalidSlot,
      );
      return;
    }
    final (:start, :end, :deadline, :duration) = schedule;
    if (!hasLocation && !hasSchedule && !hasRecurrence && !hasIcsMeta) {
      locate<B>().add(
        CalendarEvent.quickTaskAdded(
          text: title,
          description: _descriptionController.text.trim().isNotEmpty
              ? _descriptionController.text.trim()
              : null,
          deadline: deadline == null ? null : zone.forStorage(deadline),
          priority: priority,
          checklist: _checklistController.items.toList(),
          queuedCriticalPathIds: queuedPathIds,
          reminders: _draftController.reminders,
        ),
      );
    } else {
      final recurrence = hasRecurrence
          ? _advancedRecurrence.toRule(
              start: start ?? zone.display(DateTime.now()),
              recurrenceTimeZone: zone.id,
            )
          : null;
      final task = CalendarTask.create(
        title: title,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        scheduledTime: start,
        endDate: end,
        duration: duration,
        deadline: deadline,
        location: hasLocation ? _locationController.text.trim() : null,
        priority: priority,
        recurrence: recurrence,
        checklist: _checklistController.items.toList(),
        reminders: _draftController.reminders,
        icsMeta: icsMeta,
      );

      final scheduled = const CalendarIcsCodec().withNewTaskSchedule(
        task,
        recurrenceTimeZone: zone.id,
      );
      await locate<B>().createTask(
        scheduled,
        queuedCriticalPathIds: queuedPathIds,
      );
    }
  }

  void _setTaskCreationPhase(_TaskCreationPhase phase) {
    final pending = _pendingTaskCreation;
    if (pending == null) return;
    setState(() {
      _pendingTaskCreation = (
        origin: pending.origin,
        phase: phase,
        restoreTitleFocus: pending.restoreTitleFocus,
        submittedTitleText: pending.submittedTitleText,
      );
    });
  }

  void _placeCreatedTask(CalendarTask task, _TaskCreationOrigin origin) {
    final settings = context.read<SettingsCubit>().state;
    if (!settings.calendarTaskListSortMode.allowsManualReorder) return;
    final section = task.isReminder
        ? CalendarSidebarSection.reminders
        : CalendarSidebarSection.unscheduled;
    final savedOrder = task.isReminder
        ? settings.reminderSidebarOrder
        : settings.unscheduledSidebarOrder;
    final taskOrder = task.isReminder ? _reminderOrder : _unscheduledOrder;
    final order = <String>{
      ...(_pendingTaskOrders[section] ?? savedOrder),
      ...taskOrder,
    }..remove(task.id);
    final nextOrder = [
      if (origin == _TaskCreationOrigin.main) task.id,
      ...order,
      if (origin != _TaskCreationOrigin.main) task.id,
    ];
    unawaited(_saveTaskListOrder(section, nextOrder));
  }

  void _addInlineTask(
    _TaskCreationOrigin origin, {
    required bool restoreTitleFocus,
  }) {
    if (_pendingTaskCreation != null ||
        context.read<B>().state.isTaskCreationSubmitting) {
      return;
    }
    final bool isReminder = origin == _TaskCreationOrigin.reminderInline;
    final TextEditingController titleController = isReminder
        ? _reminderInlineTitleController
        : _unscheduledInlineTitleController;
    final FocusNode titleFocusNode = isReminder
        ? _reminderInlineTitleFocusNode
        : _unscheduledInlineTitleFocusNode;
    final String title = titleController.text.trim();
    if (title.isEmpty) {
      titleFocusNode.requestFocus();
      return;
    }
    final zone = context.read<SettingsCubit>().state.displayTimeZone;
    final deadline = isReminder
        ? zone.resolveSlot(_reminderInlineDeadline)
        : null;
    if (isReminder && _reminderInlineDeadline != null && deadline == null) {
      FeedbackSystem.showError(
        context,
        context.l10n.calendarTimeZoneInvalidSlot,
      );
      return;
    }
    if (isReminder && deadline == null) {
      setState(() => _reminderInlineDeadlineMissing = true);
      return;
    }
    _pendingTaskCreation = (
      origin: origin,
      phase: _TaskCreationPhase.dispatched,
      restoreTitleFocus: restoreTitleFocus,
      submittedTitleText: titleController.text,
    );
    setState(() {});
    if (isReminder) {
      context.read<B>().add(const CalendarEvent.reminderPermissionsRequested());
    }
    context.read<B>().add(
      CalendarEvent.quickTaskAdded(
        text: title,
        deadline: deadline == null ? null : zone.forStorage(deadline),
        reminders: isReminder
            ? const ReminderPreferences(
                enabled: true,
                deadlineOffsets: <Duration>[Duration.zero],
              )
            : null,
      ),
    );
  }

  void _updateReminderInlineDeadline(DateTime? value) {
    setState(() {
      _reminderInlineDeadline = value;
      if (value != null) {
        _reminderInlineDeadlineMissing = false;
      }
    });
  }

  void _clearQuickTaskTitle({
    required bool restoreTitleFocus,
    required String submittedTitleText,
  }) {
    final String? titleTextAfterReset =
        _titleController.text == submittedTitleText
        ? null
        : _titleController.text;
    if (_sidebarController.state.showAdvancedOptions ||
        _isTaskFormActionLocked) {
      _closeAdvancedOptionsForReset(
        restoreTitleFocus: restoreTitleFocus,
        titleTextAfterReset: titleTextAfterReset,
      );
      return;
    }
    _resetForm(
      restoreTitleFocus: restoreTitleFocus,
      titleTextAfterReset: titleTextAfterReset,
    );
  }

  void _handleClearFieldsPressed() {
    if (_isTaskFormActionLocked) {
      return;
    }
    _resetForm();
  }

  void _resetForm({
    bool restoreTitleFocus = false,
    String? titleTextAfterReset,
  }) {
    _clearQuickTaskValidationState();
    _clearQueuedCriticalPaths();
    _draftController.reset();
    _addTaskFormKey.currentState?.reset();
    _titleController.clear();
    _descriptionController.clear();
    _locationController.clear();
    _checklistController.clear();
    if (titleTextAfterReset != null) {
      _titleController.value = TextEditingValue(
        text: titleTextAfterReset,
        selection: TextSelection.collapsed(offset: titleTextAfterReset.length),
      );
    }
    _restoreTitleFocusAfterReset = false;
    _titleTextAfterReset = null;
    if (mounted && restoreTitleFocus) {
      FocusScope.of(context).requestFocus(_titleFocusNode);
    }
  }

  AxiPopoverController _popoverControllerFor(
    TaskPopoverAnchorToken anchorToken,
    String taskId,
    CalendarSidebarSection? section,
  ) {
    final AxiPopoverController? existing =
        _popoverControllersByAnchor[anchorToken];
    if (existing != null) {
      return existing;
    }
    final AxiPopoverController controller = _TaskEditPopoverController(
      canHide: () => _canCloseTaskPopover(taskId),
      section: section,
    );
    controller.addListener(() {
      if (!mounted) return;
      if (!controller.isOpen) {
        _handlePopoverClosed(taskId: taskId, anchorToken: anchorToken);
      }
    });
    _popoverControllersByAnchor[anchorToken] = controller;
    return controller;
  }

  void _handlePopoverClosed({
    required String taskId,
    TaskPopoverAnchorToken? anchorToken,
  }) {
    final CalendarSidebarState uiState = _sidebarController.state;
    if (uiState.activePopoverTaskId != taskId) {
      return;
    }
    if (anchorToken != null &&
        uiState.activePopoverAnchorToken != anchorToken) {
      return;
    }
    _activePopoverController = null;
    _sidebarController.setActivePopoverTaskId(null, anchorToken: null);
    TaskEditSessionTracker.instance.end(taskId, this);
    _editCloseControllersByTaskId.remove(taskId);
  }

  void _toggleTaskPopover({
    required String taskId,
    required TaskPopoverAnchorToken anchorToken,
    required AxiPopoverController controller,
  }) {
    notifyCalendarTaskDragTipTaskPickedUp(context);
    if (controller.isOpen) {
      unawaited(_requestCloseTaskPopover(taskId));
      return;
    }
    _openTaskPopover(
      taskId: taskId,
      anchorToken: anchorToken,
      controller: controller,
    );
  }

  void _openTaskPopover({
    required String taskId,
    required TaskPopoverAnchorToken anchorToken,
    required AxiPopoverController controller,
  }) {
    final String? activeId = _sidebarController.state.activePopoverTaskId;
    if (activeId != null && activeId != taskId) {
      unawaited(
        _replaceTaskPopover(
          activeId: activeId,
          taskId: taskId,
          anchorToken: anchorToken,
          controller: controller,
        ),
      );
      return;
    }
    _showTaskPopover(
      taskId: taskId,
      anchorToken: anchorToken,
      controller: controller,
    );
  }

  Future<void> _replaceTaskPopover({
    required String activeId,
    required String taskId,
    required TaskPopoverAnchorToken anchorToken,
    required AxiPopoverController controller,
  }) async {
    if (!await _canCloseTaskPopover(activeId) || !mounted) {
      return;
    }
    _closeTaskPopover(activeId);
    _showTaskPopover(
      taskId: taskId,
      anchorToken: anchorToken,
      controller: controller,
    );
  }

  void _showTaskPopover({
    required String taskId,
    required TaskPopoverAnchorToken anchorToken,
    required AxiPopoverController controller,
  }) {
    if (!TaskEditSessionTracker.instance.begin(taskId, this)) {
      return;
    }
    _activePopoverController = controller;
    controller.show();
    _sidebarController.setActivePopoverTaskId(taskId, anchorToken: anchorToken);
  }

  void _closeTaskPopover([String? taskId]) {
    final CalendarSidebarState uiState = _sidebarController.state;
    final String? activeId = uiState.activePopoverTaskId;
    if (activeId == null) {
      return;
    }
    if (taskId != null && activeId != taskId) {
      return;
    }
    final AxiPopoverController? controller = _activePopoverController;
    if (controller == null) {
      _handlePopoverClosed(
        taskId: activeId,
        anchorToken: uiState.activePopoverAnchorToken,
      );
      return;
    }
    if (controller is _TaskEditPopoverController) {
      controller.hideNow();
      return;
    }
    controller.hide();
  }

  EditTaskCloseController _editCloseControllerFor(String taskId) {
    return _editCloseControllersByTaskId.putIfAbsent(
      taskId,
      EditTaskCloseController.new,
    );
  }

  Future<bool> _canCloseTaskPopover(String taskId) async {
    if (!mounted) {
      return true;
    }
    final EditTaskCloseController? controller =
        _editCloseControllersByTaskId[taskId];
    return controller == null || await controller.requestPassiveClose();
  }

  Future<void> _requestCloseTaskPopover([String? taskId]) async {
    final CalendarSidebarState uiState = _sidebarController.state;
    final String? activeId = uiState.activePopoverTaskId;
    if (activeId == null) {
      return;
    }
    if (taskId != null && activeId != taskId) {
      return;
    }
    if (await _canCloseTaskPopover(activeId) && mounted) {
      _closeTaskPopover(activeId);
    }
  }

  void _releaseTaskPopoverAnchor(
    TaskPopoverAnchorToken anchorToken,
    String taskId,
  ) {
    final AxiPopoverController? controller = _popoverControllersByAnchor.remove(
      anchorToken,
    );
    if (controller == null) {
      _handlePopoverClosed(taskId: taskId, anchorToken: anchorToken);
      return;
    }
    if (controller.isOpen) {
      if (controller is _TaskEditPopoverController) {
        controller.hideNow();
      } else {
        controller.hide();
      }
    } else {
      _handlePopoverClosed(taskId: taskId, anchorToken: anchorToken);
    }
    controller.dispose();
  }
}

extension _TaskPrioritySidebarSort on TaskPriority {
  int get sidebarImportanceRank {
    return switch (this) {
      TaskPriority.critical => 0,
      TaskPriority.important => 1,
      TaskPriority.urgent => 2,
      TaskPriority.none => 3,
    };
  }
}

class _SelectionAdjustButton extends StatelessWidget {
  const _SelectionAdjustButton({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TaskSecondaryButton(label: label, onPressed: onPressed);
  }
}

class _SelectionPanel<B extends BaseCalendarBloc> extends StatelessWidget {
  const _SelectionPanel({
    required this.tasks,
    required this.uiState,
    required this.locationHelper,
    required this.onExitSelection,
    required this.onClearSelection,
    required this.onExportSelected,
    required this.onDeleteSelected,
    required this.selectionTitleController,
    required this.selectionDescriptionController,
    required this.selectionLocationController,
    required this.selectionChecklistController,
    required this.onSelectionTitleChanged,
    required this.onSelectionDescriptionChanged,
    required this.onSelectionLocationChanged,
    required this.hasPendingSelectionEdits,
    required this.onApplySelectionChanges,
    required this.timeAdjustCallbacks,
    required this.pendingPriority,
    required this.onPriorityChanged,
    required this.pendingCompleted,
    required this.onCompletionChanged,
    required this.reminders,
    required this.remindersMixed,
    required this.onRemindersChanged,
    required this.onReminderPermissionsRequested,
    required this.recurrenceNotifier,
    required this.recurrenceMixedNotifier,
    required this.recurrenceReferenceStart,
    required this.fallbackWeekday,
    required this.onRecurrenceChanged,
    required this.scheduleLabelBuilder,
    required this.onFocusTask,
    required this.onRemoveTask,
    required this.onToggleCompletion,
    required this.reminderTaskIds,
    required this.remindersSaving,
    this.selectionMessage,
  });

  final List<CalendarTask> tasks;
  final CalendarSidebarState uiState;
  final LocationAutocompleteHelper locationHelper;
  final VoidCallback onExitSelection;
  final VoidCallback onClearSelection;
  final VoidCallback? onExportSelected;
  final VoidCallback onDeleteSelected;
  final TextEditingController selectionTitleController;
  final TextEditingController selectionDescriptionController;
  final TextEditingController selectionLocationController;
  final TaskChecklistController selectionChecklistController;
  final ValueChanged<String> onSelectionTitleChanged;
  final ValueChanged<String> onSelectionDescriptionChanged;
  final ValueChanged<String> onSelectionLocationChanged;
  final bool hasPendingSelectionEdits;
  final VoidCallback? onApplySelectionChanges;
  final _SelectionTimeAdjustCallbacks timeAdjustCallbacks;
  final TaskPriority? pendingPriority;
  final ValueChanged<TaskPriority> onPriorityChanged;
  final bool? pendingCompleted;
  final ValueChanged<bool> onCompletionChanged;
  final ReminderPreferences reminders;
  final Set<ReminderAnchor> remindersMixed;
  final void Function(ReminderAnchor, List<Duration>) onRemindersChanged;
  final VoidCallback onReminderPermissionsRequested;
  final ValueListenable<RecurrenceFormValue> recurrenceNotifier;
  final ValueListenable<bool> recurrenceMixedNotifier;
  final DateTime? recurrenceReferenceStart;
  final int fallbackWeekday;
  final ValueChanged<RecurrenceFormValue> onRecurrenceChanged;
  final String Function(CalendarTask task) scheduleLabelBuilder;
  final ValueChanged<CalendarTask> onFocusTask;
  final ValueChanged<CalendarTask> onRemoveTask;
  final void Function(CalendarTask task, bool completed) onToggleCompletion;
  final Set<String> reminderTaskIds;
  final bool remindersSaving;
  final String? selectionMessage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final total = tasks.length;
    final hasTasks = total > 0;
    final bool allCompleted =
        hasTasks && tasks.every((task) => task.isCompleted);
    final bool anyCompleted = tasks.any((task) => task.isCompleted);
    final bool completionIndeterminate =
        hasTasks && anyCompleted && !allCompleted;
    final bool hasReminderCapableTasks = tasks.any(
      (task) => ReminderPreferences.supportsAnchors(
        scheduledTime: task.scheduledTime,
        deadline: task.deadline,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: baseAnimationDuration,
          child: selectionMessage == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.spacing.m,
                    0,
                    context.spacing.m,
                    context.spacing.s,
                  ),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.m,
                      vertical: context.spacing.s,
                    ),
                    decoration: BoxDecoration(
                      color: calendarPrimaryColor.withValues(alpha: 0.08),
                      borderRadius: context.radius,
                      border: Border.all(
                        color: calendarPrimaryColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: context.sizing.menuItemIconSize,
                          color: calendarPrimaryColor,
                        ),
                        SizedBox(width: context.spacing.s),
                        Expanded(
                          child: Text(
                            selectionMessage!,
                            style: context.textTheme.small.strong.copyWith(
                              color: calendarPrimaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: context.spacing.m,
            vertical: context.spacing.m,
          ),
          decoration: BoxDecoration(
            color: calendarContainerColor,
            border: Border(
              bottom: BorderSide(
                color: calendarBorderColor,
                width: calendarBorderStroke,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TaskSectionHeader(
                title: l10n.calendarSelectionMode,
                padding: EdgeInsets.only(bottom: context.spacing.s),
                trailing: AxiButton.outline(
                  onPressed: onExitSelection,
                  child: Text(l10n.calendarExit),
                ),
              ),
              Text(
                l10n.calendarTasksSelected(total).replaceAll('#', '$total'),
                style: calendarSubtitleTextStyle,
              ),
              TaskSectionDivider(verticalPadding: context.spacing.m),
              TaskSectionHeader(title: l10n.calendarActions),
              SizedBox(height: context.spacing.s),
              _SelectionActionsRow<B>(
                hasTasks: hasTasks,
                tasks: tasks,
                onClearSelection: onClearSelection,
                onExportSelected: onExportSelected,
                onDeleteSelected: onDeleteSelected,
              ),
              TaskSectionDivider(verticalPadding: context.spacing.m),
              _SelectionBatchEditSection(
                hasTasks: hasTasks,
                titleController: selectionTitleController,
                descriptionController: selectionDescriptionController,
                locationController: selectionLocationController,
                checklistController: selectionChecklistController,
                locationHelper: locationHelper,
                onTitleChanged: onSelectionTitleChanged,
                onDescriptionChanged: onSelectionDescriptionChanged,
                onLocationChanged: onSelectionLocationChanged,
                hasPendingSelectionEdits: hasPendingSelectionEdits,
                onApplyChanges: onApplySelectionChanges,
                timeAdjustCallbacks: timeAdjustCallbacks,
              ),
              TaskSectionDivider(verticalPadding: context.spacing.m),
              TaskSectionHeader(title: l10n.calendarPriorityLabel),
              SizedBox(height: context.spacing.s),
              _SelectionPriorityControls(
                tasks: tasks,
                pendingPriority: pendingPriority,
                onPriorityChanged: onPriorityChanged,
              ),
              SizedBox(height: context.spacing.m),
              _SelectionCompletionToggle(
                hasTasks: hasTasks,
                allCompleted: allCompleted,
                isIndeterminate: completionIndeterminate,
                pendingCompleted: pendingCompleted,
                onChanged: onCompletionChanged,
              ),
              TaskSectionDivider(verticalPadding: context.spacing.m),
              _SelectionReminderAndRepeatSections(
                hasTasks: hasTasks,
                reminders: reminders,
                remindersMixed: remindersMixed,
                remindersSaving: remindersSaving,
                onChanged: onRemindersChanged,
                onReminderPermissionsRequested: onReminderPermissionsRequested,
                hasReminderCapableTasks:
                    hasReminderCapableTasks ||
                    tasks.any((task) => task.effectiveReminders.isEnabled),
                fallbackWeekday: fallbackWeekday,
                recurrenceListenable: recurrenceNotifier,
                recurrenceMixedListenable: recurrenceMixedNotifier,
                recurrenceReferenceStart: recurrenceReferenceStart,
                onRecurrenceChanged: onRecurrenceChanged,
              ),
              _SelectionReminderSaveFeedback<B>(taskIds: reminderTaskIds),
            ],
          ),
        ),
        SizedBox(height: context.spacing.m),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
          child: _SelectedTaskList(
            tasks: tasks,
            uiState: uiState,
            scheduleLabelBuilder: scheduleLabelBuilder,
            onFocusTask: onFocusTask,
            onRemoveTask: onRemoveTask,
            onToggleCompletion: onToggleCompletion,
          ),
        ),
      ],
    );
  }
}

class _SelectionActionsRow<B extends BaseCalendarBloc> extends StatelessWidget {
  const _SelectionActionsRow({
    required this.hasTasks,
    required this.tasks,
    required this.onClearSelection,
    required this.onExportSelected,
    required this.onDeleteSelected,
  });

  final bool hasTasks;
  final List<CalendarTask> tasks;
  final VoidCallback onClearSelection;
  final VoidCallback? onExportSelected;
  final VoidCallback onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskFormActionsRow(
      padding: EdgeInsets.zero,
      gap: context.spacing.s,
      children: [
        TaskDestructiveButton(
          label: l10n.calendarDeleteSelected,
          onPressed: hasTasks ? onDeleteSelected : null,
        ),
        const Spacer(),
        TaskSecondaryButton(
          label: l10n.calendarClearSelection,
          onPressed: hasTasks ? onClearSelection : null,
        ),
        AxiMore(
          actions: [
            AxiMenuAction(
              key: 'add-to-path',
              label: l10n.calendarAddToCriticalPath,
              icon: Icons.route,
              enabled: hasTasks,
              onPressed: hasTasks
                  ? () => addTasksToCriticalPath(
                      context: context,
                      bloc: context.read<B>(),
                      tasks: tasks,
                    )
                  : null,
            ),
            AxiMenuAction(
              key: 'export-selected',
              label: l10n.calendarExportSelected,
              icon: Icons.file_download_outlined,
              enabled: hasTasks && onExportSelected != null,
              onPressed: hasTasks ? onExportSelected : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _SelectionBatchEditSection extends StatelessWidget {
  const _SelectionBatchEditSection({
    required this.hasTasks,
    required this.titleController,
    required this.descriptionController,
    required this.locationController,
    required this.checklistController,
    required this.locationHelper,
    required this.onTitleChanged,
    required this.onDescriptionChanged,
    required this.onLocationChanged,
    required this.hasPendingSelectionEdits,
    required this.onApplyChanges,
    required this.timeAdjustCallbacks,
  });

  final bool hasTasks;
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController locationController;
  final TaskChecklistController checklistController;
  final LocationAutocompleteHelper locationHelper;
  final ValueChanged<String> onTitleChanged;
  final ValueChanged<String> onDescriptionChanged;
  final ValueChanged<String> onLocationChanged;
  final bool hasPendingSelectionEdits;
  final VoidCallback? onApplyChanges;
  final _SelectionTimeAdjustCallbacks timeAdjustCallbacks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskSectionHeader(title: l10n.calendarBatchEdit),
        SizedBox(height: context.spacing.s),
        _SelectionTextField(
          label: l10n.calendarBatchTitle,
          controller: titleController,
          hint: l10n.calendarBatchTitleHint,
          maxLines: null,
          textInputAction: TextInputAction.done,
          enabled: hasTasks,
          onChanged: onTitleChanged,
        ),
        SizedBox(height: context.spacing.s),
        _SelectionTextField(
          label: l10n.calendarBatchDescription,
          controller: descriptionController,
          hint: l10n.calendarBatchDescriptionHint,
          enabled: hasTasks,
          minLines: 2,
          maxLines: 3,
          onChanged: onDescriptionChanged,
        ),
        SizedBox(height: context.spacing.s),
        _SelectionLocationField(
          controller: locationController,
          helper: locationHelper,
          enabled: hasTasks,
          onChanged: onLocationChanged,
          label: l10n.calendarBatchLocation,
          hint: l10n.calendarBatchLocationHint,
        ),
        SizedBox(height: context.spacing.s),
        IgnorePointer(
          ignoring: !hasTasks,
          child: Opacity(
            opacity: hasTasks ? 1 : 0.6,
            child: TaskChecklist(controller: checklistController),
          ),
        ),
        SizedBox(height: context.spacing.m),
        Align(
          alignment: Alignment.centerLeft,
          child: TaskPrimaryButton(
            label: l10n.calendarApplyChanges,
            onPressed: hasTasks && hasPendingSelectionEdits
                ? onApplyChanges
                : null,
          ),
        ),
        SizedBox(height: context.spacing.m),
        TaskSectionDivider(verticalPadding: context.spacing.m),
        TaskSectionHeader(title: l10n.calendarAdjustTime),
        SizedBox(height: context.spacing.s),
        _SelectionTimeAdjustRow(
          enabled: hasTasks,
          callbacks: timeAdjustCallbacks,
        ),
      ],
    );
  }
}

class _SelectionTextField extends StatelessWidget {
  const _SelectionTextField({
    required this.label,
    required this.controller,
    required this.hint,
    required this.enabled,
    this.minLines = 1,
    this.maxLines = 1,
    this.textInputAction,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final bool enabled;
  final int minLines;
  final int? maxLines;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    if (context.designMode.isRefined) {
      return TaskTextField(
        controller: controller,
        labelText: label,
        hintText: hint,
        enabled: enabled,
        minLines: minLines,
        maxLines: maxLines,
        textInputAction: textInputAction,
        onChanged: onChanged,
        variant: AxiInputVariant.outlined,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: context.textTheme.labelSm.strong.copyWith(
            color: calendarSubtitleColor,
            letterSpacing: 0.6,
          ),
        ),
        SizedBox(height: context.spacing.xs),
        TaskTextField(
          controller: controller,
          hintText: hint,
          enabled: enabled,
          minLines: minLines,
          maxLines: maxLines,
          textInputAction: textInputAction,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _SelectionLocationField extends StatelessWidget {
  const _SelectionLocationField({
    required this.controller,
    required this.helper,
    required this.enabled,
    required this.onChanged,
    required this.label,
    required this.hint,
  });

  final TextEditingController controller;
  final LocationAutocompleteHelper helper;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    if (context.designMode.isRefined) {
      return TaskLocationField(
        controller: controller,
        labelText: label,
        hintText: hint,
        textCapitalization: TextCapitalization.words,
        enabled: enabled,
        onChanged: onChanged,
        autocomplete: helper,
        variant: AxiInputVariant.outlined,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: context.textTheme.labelSm.strong.copyWith(
            color: calendarSubtitleColor,
            letterSpacing: 0.6,
          ),
        ),
        SizedBox(height: context.spacing.xs),
        TaskLocationField(
          controller: controller,
          hintText: hint,
          textCapitalization: TextCapitalization.words,
          enabled: enabled,
          onChanged: onChanged,
          autocomplete: helper,
        ),
      ],
    );
  }
}

class _SelectionTimeAdjustRow extends StatelessWidget {
  const _SelectionTimeAdjustRow({
    required this.enabled,
    required this.callbacks,
  });

  final bool enabled;
  final _SelectionTimeAdjustCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: context.spacing.s,
      runSpacing: context.spacing.s,
      children: [
        _SelectionAdjustButton(
          label: l10n.calendarAdjustStartMinus,
          onPressed: enabled ? callbacks.onStartMinus : null,
        ),
        _SelectionAdjustButton(
          label: l10n.calendarAdjustStartPlus,
          onPressed: enabled ? callbacks.onStartPlus : null,
        ),
        _SelectionAdjustButton(
          label: l10n.calendarAdjustEndMinus,
          onPressed: enabled ? callbacks.onEndMinus : null,
        ),
        _SelectionAdjustButton(
          label: l10n.calendarAdjustEndPlus,
          onPressed: enabled ? callbacks.onEndPlus : null,
        ),
      ],
    );
  }
}

class _SelectionTimeAdjustCallbacks {
  const _SelectionTimeAdjustCallbacks({
    required this.onStartMinus,
    required this.onStartPlus,
    required this.onEndMinus,
    required this.onEndPlus,
  });

  final VoidCallback onStartMinus;
  final VoidCallback onStartPlus;
  final VoidCallback onEndMinus;
  final VoidCallback onEndPlus;
}

class _SelectionPriorityControls extends StatelessWidget {
  const _SelectionPriorityControls({
    required this.tasks,
    required this.pendingPriority,
    required this.onPriorityChanged,
  });

  final List<CalendarTask> tasks;
  final TaskPriority? pendingPriority;
  final ValueChanged<TaskPriority> onPriorityChanged;

  @override
  Widget build(BuildContext context) {
    final bool hasTasks = tasks.isNotEmpty;
    final bool allImportant =
        hasTasks && tasks.every((task) => task.isImportant || task.isCritical);
    final bool anyImportant = tasks.any(
      (task) => task.isImportant || task.isCritical,
    );

    final bool allUrgent =
        hasTasks && tasks.every((task) => task.isUrgent || task.isCritical);
    final bool anyUrgent = tasks.any(
      (task) => task.isUrgent || task.isCritical,
    );
    final bool displayedImportant = pendingPriority == null
        ? allImportant
        : pendingPriority == TaskPriority.important ||
              pendingPriority == TaskPriority.critical;
    final bool displayedUrgent = pendingPriority == null
        ? allUrgent
        : pendingPriority == TaskPriority.urgent ||
              pendingPriority == TaskPriority.critical;
    final bool importantIndeterminate =
        pendingPriority == null && anyImportant && !allImportant;
    final bool urgentIndeterminate =
        pendingPriority == null && anyUrgent && !allUrgent;

    TaskPriority targetPriority({
      required bool important,
      required bool urgent,
    }) {
      if (important && urgent) return TaskPriority.critical;
      if (important) return TaskPriority.important;
      if (urgent) return TaskPriority.urgent;
      return TaskPriority.none;
    }

    return TaskPriorityToggles(
      isImportant: displayedImportant,
      isUrgent: displayedUrgent,
      isImportantIndeterminate: importantIndeterminate,
      isUrgentIndeterminate: urgentIndeterminate,
      onImportantChanged: hasTasks
          ? (selected) => onPriorityChanged(
              targetPriority(important: selected, urgent: displayedUrgent),
            )
          : null,
      onUrgentChanged: hasTasks
          ? (selected) => onPriorityChanged(
              targetPriority(important: displayedImportant, urgent: selected),
            )
          : null,
    );
  }
}

class _SelectionCompletionToggle extends StatelessWidget {
  const _SelectionCompletionToggle({
    required this.hasTasks,
    required this.allCompleted,
    required this.isIndeterminate,
    required this.pendingCompleted,
    required this.onChanged,
  });

  final bool hasTasks;
  final bool allCompleted;
  final bool isIndeterminate;
  final bool? pendingCompleted;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return TaskCompletionToggle(
      value: pendingCompleted ?? allCompleted,
      isIndeterminate: pendingCompleted == null && isIndeterminate,
      enabled: hasTasks,
      onChanged: hasTasks ? onChanged : null,
    );
  }
}

class _SelectionReminderAndRepeatSections extends StatelessWidget {
  const _SelectionReminderAndRepeatSections({
    required this.hasTasks,
    required this.reminders,
    required this.remindersMixed,
    required this.remindersSaving,
    required this.onChanged,
    required this.onReminderPermissionsRequested,
    required this.hasReminderCapableTasks,
    required this.fallbackWeekday,
    required this.recurrenceListenable,
    required this.recurrenceMixedListenable,
    required this.recurrenceReferenceStart,
    required this.onRecurrenceChanged,
  });

  final bool hasTasks;
  final ReminderPreferences reminders;
  final Set<ReminderAnchor> remindersMixed;
  final bool remindersSaving;
  final void Function(ReminderAnchor, List<Duration>) onChanged;
  final VoidCallback onReminderPermissionsRequested;
  final bool hasReminderCapableTasks;
  final int fallbackWeekday;
  final ValueListenable<RecurrenceFormValue> recurrenceListenable;
  final ValueListenable<bool> recurrenceMixedListenable;
  final DateTime? recurrenceReferenceStart;
  final ValueChanged<RecurrenceFormValue> onRecurrenceChanged;

  @override
  Widget build(BuildContext context) {
    if (!hasTasks) {
      return Text(
        context.l10n.calendarSelectionNoneShort,
        style: context.textTheme.label.copyWith(color: calendarSubtitleColor),
      );
    }

    return ValueListenableBuilder<RecurrenceFormValue>(
      valueListenable: recurrenceListenable,
      builder: (context, recurrence, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: recurrenceMixedListenable,
          builder: (context, recurrenceMixed, _) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasReminderCapableTasks) ...[
                  ReminderPreferencesField(
                    value: reminders,
                    onChanged: (preferences, _) {
                      onChanged(ReminderAnchor.start, preferences.startOffsets);
                      onChanged(
                        ReminderAnchor.deadline,
                        preferences.deadlineOffsets,
                      );
                    },
                    onOffsetsChanged: onChanged,
                    onPermissionRequested: onReminderPermissionsRequested,
                    title: context.l10n.calendarRemindersSection,
                    mixedAnchors: remindersMixed,
                    showBothAnchors: true,
                    enabled: hasTasks && !remindersSaving,
                  ),
                  SizedBox(height: context.spacing.s),
                  Text(
                    context.l10n.calendarReminderSelectionInactive,
                    style: context.textTheme.muted,
                  ),
                  TaskSectionDivider(verticalPadding: context.spacing.m),
                ],
                if (recurrenceMixed) ...[
                  const _SelectionMixedRecurrenceNotice(),
                  SizedBox(height: context.spacing.s),
                ],
                TaskRecurrenceSection(
                  title: context.l10n.calendarRepeatLabel,
                  value: recurrence,
                  onChanged: onRecurrenceChanged,
                  referenceStart: recurrenceReferenceStart,
                  fallbackWeekday: fallbackWeekday,
                  chipSpacing: context.spacing.s,
                  chipRunSpacing: context.spacing.s,
                  weekdaySpacing: context.spacing.m,
                  advancedSectionSpacing: context.spacing.m,
                  endSpacing: context.spacing.m,
                  fieldGap: context.spacing.m,
                  intervalSelectWidth: calendarCompactDayColumnWidth,
                  enabled: hasTasks,
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SelectionReminderSaveFeedback<B extends BaseCalendarBloc>
    extends StatelessWidget {
  const _SelectionReminderSaveFeedback({required this.taskIds});
  final Set<String> taskIds;

  @override
  Widget build(BuildContext context) => BlocBuilder<B, CalendarState>(
    buildWhen: (previous, current) =>
        previous.failedReminderEdits != current.failedReminderEdits ||
        previous.pendingReminderSaves != current.pendingReminderSaves,
    builder: (context, state) {
      final result = state.reminderEditsForTaskIds(taskIds);
      if (result.failures.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: context.spacing.s),
          Text(
            context.l10n.meetingReminderSaveFailed,
            style: context.textTheme.small.copyWith(
              color: context.colorScheme.destructive,
            ),
          ),
          for (final failure in result.failures)
            Text(failure.title, style: context.textTheme.small),
        ],
      );
    },
  );
}

class _SelectionMixedRecurrenceNotice extends StatelessWidget {
  const _SelectionMixedRecurrenceNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.s,
      ),
      decoration: BoxDecoration(
        color: calendarWarningColor.withValues(
          alpha: context.motion.tapHoverAlpha,
        ),
        borderRadius: context.radius,
        border: Border.all(
          color: calendarWarningColor.withValues(
            alpha: context.motion.tapFocusAlpha,
          ),
          width: context.borderSide.width,
        ),
      ),
      child: Text(
        context.l10n.calendarSelectionMixedRecurrence,
        style: context.textTheme.label.copyWith(color: calendarSubtitleColor),
      ),
    );
  }
}

class _SelectedTaskList extends StatelessWidget {
  const _SelectedTaskList({
    required this.tasks,
    required this.uiState,
    required this.scheduleLabelBuilder,
    required this.onFocusTask,
    required this.onRemoveTask,
    required this.onToggleCompletion,
  });

  final List<CalendarTask> tasks;
  final CalendarSidebarState uiState;
  final String Function(CalendarTask task) scheduleLabelBuilder;
  final ValueChanged<CalendarTask> onFocusTask;
  final ValueChanged<CalendarTask> onRemoveTask;
  final void Function(CalendarTask task, bool completed) onToggleCompletion;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Container(
        padding: EdgeInsets.all(context.spacing.m),
        decoration: BoxDecoration(
          color: calendarContainerColor,
          borderRadius: context.radius,
          border: Border.all(color: calendarBorderColor),
        ),
        child: Text(
          context.l10n.calendarSelectionNoTasksHint,
          style: context.textTheme.label.copyWith(color: calendarSubtitleColor),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final task in tasks)
          _SelectionTaskTile(
            task: task,
            uiState: uiState,
            scheduleLabel: scheduleLabelBuilder(task),
            onFocusTask: onFocusTask,
            onRemoveTask: onRemoveTask,
            onToggleCompletion: onToggleCompletion,
          ),
      ],
    );
  }
}

class _SelectionTaskTile extends StatelessWidget {
  const _SelectionTaskTile({
    required this.task,
    required this.uiState,
    required this.scheduleLabel,
    required this.onFocusTask,
    required this.onRemoveTask,
    required this.onToggleCompletion,
  });

  final CalendarTask task;
  final CalendarSidebarState uiState;
  final String scheduleLabel;
  final ValueChanged<CalendarTask> onFocusTask;
  final ValueChanged<CalendarTask> onRemoveTask;
  final void Function(CalendarTask task, bool completed) onToggleCompletion;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final borderColor = task.priorityColor;
    final bool isActive = uiState.activePopoverTaskId == task.id;

    return CalendarTaskTitleHoverReporter(
      title: task.title,
      enabled: !isActive,
      child: TaskTileSurface(
        margin: EdgeInsets.only(bottom: spacing.s),
        decoration: BoxDecoration(
          color: isActive
              ? calendarSidebarBackgroundColor
              : calendarContainerColor,
          borderRadius: context.radius,
          border: Border.all(color: calendarBorderColor),
        ),
        leadingStripeColor: borderColor,
        leadingStripeWidth: context.spacing.xs,
        onTap: () => onFocusTask(task),
        child: Padding(
          padding: EdgeInsets.only(left: context.spacing.xs),
          child: CalendarTaskListTile(
            task: task,
            scheduleLabel: scheduleLabel,
            onToggleCompletion: (completed) =>
                onToggleCompletion(task, completed),
            trailing: AxiIconButton.ghost(
              semanticLabel: context.l10n.calendarSelectionRemove,
              tooltip: context.l10n.calendarSelectionRemove,
              iconData: Icons.close,
              onPressed: () => onRemoveTask(task),
              color: calendarSubtitleColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTaskSection extends StatelessWidget {
  const _AddTaskSection({
    required this.uiState,
    required this.locationHelper,
    required this.formActivityListenable,
    required this.hasSidebarFormValues,
    required this.onClearFieldsPressed,
    required this.onCollapse,
    required this.titleController,
    required this.titleFocusNode,
    required this.addTaskFormKey,
    required this.quickTaskValidator,
    required this.quickTaskAutovalidateMode,
    required this.onQuickTaskChanged,
    required this.draftController,
    required this.onImportantChanged,
    required this.onUrgentChanged,
    required this.sidebarController,
    required this.onAdvancedToggle,
    required this.onAdvancedOptionsClosed,
    required this.descriptionController,
    required this.locationController,
    required this.checklistController,
    required this.onDeadlineChanged,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onScheduleCleared,
    required this.onRecurrenceChanged,
    required this.addTask,
    required this.isTaskFormActionLocked,
    required this.isTaskCreationSubmitting,
    required this.onAddToCriticalPath,
    required this.onRemindersChanged,
    required this.onReminderPermissionsRequested,
    required this.queuedCriticalPaths,
    required this.onRemoveQueuedCriticalPath,
  });

  final CalendarSidebarState uiState;
  final LocationAutocompleteHelper locationHelper;
  final Listenable formActivityListenable;
  final ValueGetter<bool> hasSidebarFormValues;
  final VoidCallback onClearFieldsPressed;
  final VoidCallback onCollapse;
  final TextEditingController titleController;
  final FocusNode titleFocusNode;
  final GlobalKey<ShadFormState> addTaskFormKey;
  final FormFieldValidator<String> quickTaskValidator;
  final AutovalidateMode quickTaskAutovalidateMode;
  final ValueChanged<String> onQuickTaskChanged;
  final TaskDraftController draftController;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;
  final CalendarSidebarController sidebarController;
  final VoidCallback onAdvancedToggle;
  final VoidCallback onAdvancedOptionsClosed;
  final TextEditingController descriptionController;
  final TextEditingController locationController;
  final TaskChecklistController checklistController;
  final ValueChanged<DateTime?> onDeadlineChanged;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onScheduleCleared;
  final ValueChanged<RecurrenceFormValue> onRecurrenceChanged;
  final ValueChanged<bool> addTask;
  final bool isTaskFormActionLocked;
  final bool isTaskCreationSubmitting;
  final Future<void> Function() onAddToCriticalPath;
  final ValueChanged<ReminderPreferences> onRemindersChanged;
  final VoidCallback onReminderPermissionsRequested;
  final List<CalendarCriticalPath> queuedCriticalPaths;
  final ValueChanged<String> onRemoveQueuedCriticalPath;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: calendarContainerColor,
        border: Border(
          bottom: BorderSide(
            color: calendarBorderColor,
            width: calendarBorderStroke,
          ),
        ),
      ),
      child: ShadForm(
        key: addTaskFormKey,
        autovalidateMode: ShadAutovalidateMode.disabled,
        fieldIdSeparator: null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: context.spacing.m,
                top: context.spacing.m,
                end: context.spacing.m,
                bottom: uiState.showAdvancedOptions ? 0 : context.spacing.m,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    spacing: context.spacing.xxs,
                    overflowSpacing: context.spacing.xs,
                    children: [
                      IntrinsicWidth(
                        child: AxiPlainHeaderButton(
                          onPressed: isTaskFormActionLocked ? null : onCollapse,
                          backgroundColor: Colors.transparent,
                          hoverBackgroundColor: Colors.transparent,
                          pressedBackgroundColor: Colors.transparent,
                          padding: EdgeInsets.zero,
                          child: TaskSectionHeader(
                            title: l10n.calendarAddTaskAction,
                            size: TaskSectionLabelSize.medium,
                            leading: Icon(
                              Icons.keyboard_arrow_up,
                              size: context.sizing.menuItemIconSize,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: formActivityListenable,
                        builder: (context, _) {
                          final bool enabled =
                              hasSidebarFormValues() && !isTaskFormActionLocked;
                          final button = AxiButton(
                            variant: context.designMode.isRefined
                                ? AxiButtonVariant.ghost
                                : AxiButtonVariant.outline,
                            onPressed: enabled ? onClearFieldsPressed : null,
                            child: Text(l10n.commonClear),
                          );
                          return AnimatedOpacity(
                            duration: baseAnimationDuration,
                            opacity: enabled ? 1 : 0.5,
                            child: button,
                          );
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: context.spacing.m),
                  _QuickTaskInput(
                    controller: titleController,
                    focusNode: titleFocusNode,
                    onChanged: onQuickTaskChanged,
                    validator: quickTaskValidator,
                    autovalidateMode: quickTaskAutovalidateMode,
                    onAdd: addTask,
                    enabled:
                        !isTaskFormActionLocked || isTaskCreationSubmitting,
                    loading: isTaskCreationSubmitting,
                  ),
                  SizedBox(height: context.spacing.m),
                  _AdvancedToggle(
                    uiState: uiState,
                    onPressed: isTaskFormActionLocked ? null : onAdvancedToggle,
                  ),
                ],
              ),
            ),
            IgnorePointer(
              ignoring: isTaskFormActionLocked || !uiState.showAdvancedOptions,
              child: _AdvancedOptionsTransition(
                visible: uiState.showAdvancedOptions,
                duration: calendarSidebarAdvancedAnimationDuration,
                onClosed: onAdvancedOptionsClosed,
                child: _AdvancedOptions(
                  locationHelper: locationHelper,
                  descriptionController: descriptionController,
                  locationController: locationController,
                  checklistController: checklistController,
                  draftController: draftController,
                  onImportantChanged: onImportantChanged,
                  onUrgentChanged: onUrgentChanged,
                  onDeadlineChanged: onDeadlineChanged,
                  onStartChanged: onStartChanged,
                  onEndChanged: onEndChanged,
                  onScheduleCleared: onScheduleCleared,
                  onRecurrenceChanged: onRecurrenceChanged,
                  onAddToCriticalPath: onAddToCriticalPath,
                  onRemindersChanged: onRemindersChanged,
                  onReminderPermissionsRequested:
                      onReminderPermissionsRequested,
                  queuedPaths: queuedCriticalPaths,
                  onRemoveQueuedPath: onRemoveQueuedCriticalPath,
                ),
              ),
            ),
            if (uiState.showAdvancedOptions)
              Padding(
                padding: EdgeInsets.all(context.spacing.m),
                child: _AdvancedToggle(
                  uiState: uiState,
                  onPressed: isTaskFormActionLocked ? null : onAdvancedToggle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _CalendarDragDetailsCallback =
    void Function(CalendarDropDetails details);

class _UnscheduledSidebarContent extends StatelessWidget {
  const _UnscheduledSidebarContent({
    required this.uiState,
    required this.locationHelper,
    required this.formActivityListenable,
    required this.hasSidebarFormValues,
    required this.onClearFieldsPressed,
    required this.titleController,
    required this.titleFocusNode,
    required this.addTaskFormKey,
    required this.quickTaskValidator,
    required this.quickTaskAutovalidateMode,
    required this.onQuickTaskChanged,
    required this.draftController,
    required this.onImportantChanged,
    required this.onUrgentChanged,
    required this.sidebarController,
    required this.onAdvancedToggle,
    required this.onAdvancedOptionsClosed,
    required this.descriptionController,
    required this.locationController,
    required this.checklistController,
    required this.onDeadlineChanged,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onScheduleCleared,
    required this.onRecurrenceChanged,
    required this.onRemindersChanged,
    required this.onReminderPermissionsRequested,
    required this.onAddTask,
    required this.isTaskFormActionLocked,
    required this.isTaskCreationSubmitting,
    required this.onAddToCriticalPath,
    required this.queuedCriticalPaths,
    required this.onRemoveQueuedCriticalPath,
    required this.onShowAddTaskSection,
    required this.onHideAddTaskSection,
    required this.showAddTaskSection,
    required this.unscheduledTasks,
    required this.reminderTasks,
    required this.unscheduledInlineTitleController,
    required this.unscheduledInlineTitleFocusNode,
    required this.reminderInlineTitleController,
    required this.reminderInlineTitleFocusNode,
    required this.reminderInlineDeadline,
    required this.reminderInlineDeadlineMissing,
    required this.onReminderInlineDeadlineChanged,
    required this.onAddUnscheduledInline,
    required this.onAddReminderInline,
    required this.inlineAddLocked,
    required this.unscheduledInlineSubmitting,
    required this.reminderInlineSubmitting,
    required this.hideCompletedUnscheduled,
    required this.hideCompletedReminders,
    required this.onToggleHideCompletedUnscheduled,
    required this.onToggleHideCompletedReminders,
    required this.taskListSortMode,
    required this.onTaskListSortModeChanged,
    required this.sectionKeys,
    required this.dropHover,
    required this.onToggleSection,
    required this.onSectionDragEnter,
    required this.onTaskListHover,
    required this.onTaskListDrop,
    required this.onUnscheduledReorder,
    required this.onReminderReorder,
    required this.requiresLongPressForReorder,
    required this.taskTileBuilder,
  });

  final CalendarSidebarState uiState;
  final LocationAutocompleteHelper locationHelper;
  final Listenable formActivityListenable;
  final ValueGetter<bool> hasSidebarFormValues;
  final VoidCallback onClearFieldsPressed;
  final TextEditingController titleController;
  final FocusNode titleFocusNode;
  final GlobalKey<ShadFormState> addTaskFormKey;
  final FormFieldValidator<String> quickTaskValidator;
  final AutovalidateMode quickTaskAutovalidateMode;
  final ValueChanged<String> onQuickTaskChanged;
  final TaskDraftController draftController;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;
  final CalendarSidebarController sidebarController;
  final VoidCallback onAdvancedToggle;
  final VoidCallback onAdvancedOptionsClosed;
  final TextEditingController descriptionController;
  final TextEditingController locationController;
  final TaskChecklistController checklistController;
  final ValueChanged<DateTime?> onDeadlineChanged;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onScheduleCleared;
  final ValueChanged<RecurrenceFormValue> onRecurrenceChanged;
  final ValueChanged<ReminderPreferences> onRemindersChanged;
  final VoidCallback onReminderPermissionsRequested;
  final ValueChanged<bool> onAddTask;
  final bool isTaskFormActionLocked;
  final bool isTaskCreationSubmitting;
  final Future<void> Function() onAddToCriticalPath;
  final List<CalendarCriticalPath> queuedCriticalPaths;
  final ValueChanged<String> onRemoveQueuedCriticalPath;
  final VoidCallback onShowAddTaskSection;
  final VoidCallback onHideAddTaskSection;
  final bool showAddTaskSection;
  final List<CalendarTask> unscheduledTasks;
  final List<CalendarTask> reminderTasks;
  final TextEditingController unscheduledInlineTitleController;
  final FocusNode unscheduledInlineTitleFocusNode;
  final TextEditingController reminderInlineTitleController;
  final FocusNode reminderInlineTitleFocusNode;
  final DateTime? reminderInlineDeadline;
  final bool reminderInlineDeadlineMissing;
  final ValueChanged<DateTime?> onReminderInlineDeadlineChanged;
  final ValueChanged<bool> onAddUnscheduledInline;
  final ValueChanged<bool> onAddReminderInline;
  final bool inlineAddLocked;
  final bool unscheduledInlineSubmitting;
  final bool reminderInlineSubmitting;
  final bool hideCompletedUnscheduled;
  final bool hideCompletedReminders;
  final ValueChanged<bool> onToggleHideCompletedUnscheduled;
  final ValueChanged<bool> onToggleHideCompletedReminders;
  final CalendarTaskListSortMode taskListSortMode;
  final Future<void> Function(CalendarTaskListSortMode mode)
  onTaskListSortModeChanged;
  final Map<CalendarSidebarSection, GlobalKey> sectionKeys;
  final _SidebarDropHover dropHover;
  final ValueChanged<CalendarSidebarSection> onToggleSection;
  final ValueChanged<CalendarSidebarSection> onSectionDragEnter;
  final _CalendarDragDetailsCallback onTaskListHover;
  final void Function(CalendarSidebarSection, CalendarDropDetails)
  onTaskListDrop;
  final void Function(int oldIndex, int newIndex) onUnscheduledReorder;
  final void Function(int oldIndex, int newIndex) onReminderReorder;
  final bool requiresLongPressForReorder;
  final Widget Function(
    CalendarTask task,
    Widget? trailing, {
    bool requiresLongPress,
    bool enableInteraction,
  })
  taskTileBuilder;

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: AnimatedCrossFade(
            duration: calendarSidebarToggleDuration,
            crossFadeState: showAddTaskSection
                ? CrossFadeState.showFirst
                : CrossFadeState.showSecond,
            sizeCurve: Curves.easeInOut,
            firstChild: _AddTaskSection(
              uiState: uiState,
              locationHelper: locationHelper,
              formActivityListenable: formActivityListenable,
              hasSidebarFormValues: hasSidebarFormValues,
              onClearFieldsPressed: onClearFieldsPressed,
              onCollapse: onHideAddTaskSection,
              titleController: titleController,
              titleFocusNode: titleFocusNode,
              addTaskFormKey: addTaskFormKey,
              quickTaskValidator: quickTaskValidator,
              quickTaskAutovalidateMode: quickTaskAutovalidateMode,
              onQuickTaskChanged: onQuickTaskChanged,
              draftController: draftController,
              onImportantChanged: onImportantChanged,
              onUrgentChanged: onUrgentChanged,
              sidebarController: sidebarController,
              onAdvancedToggle: onAdvancedToggle,
              onAdvancedOptionsClosed: onAdvancedOptionsClosed,
              descriptionController: descriptionController,
              locationController: locationController,
              checklistController: checklistController,
              onDeadlineChanged: onDeadlineChanged,
              onStartChanged: onStartChanged,
              onEndChanged: onEndChanged,
              onScheduleCleared: onScheduleCleared,
              onRecurrenceChanged: onRecurrenceChanged,
              addTask: onAddTask,
              isTaskFormActionLocked: isTaskFormActionLocked,
              isTaskCreationSubmitting: isTaskCreationSubmitting,
              onAddToCriticalPath: onAddToCriticalPath,
              onRemindersChanged: onRemindersChanged,
              onReminderPermissionsRequested: onReminderPermissionsRequested,
              queuedCriticalPaths: queuedCriticalPaths,
              onRemoveQueuedCriticalPath: onRemoveQueuedCriticalPath,
            ),
            secondChild: _CollapsedAddTaskSection(
              onExpand: onShowAddTaskSection,
            ),
          ),
        ),
        if (!showAddTaskSection)
          SliverToBoxAdapter(child: SizedBox(height: context.spacing.xs)),
        _TaskSectionsPanel(
          unscheduledTasks: unscheduledTasks,
          reminderTasks: reminderTasks,
          unscheduledInlineTitleController: unscheduledInlineTitleController,
          unscheduledInlineTitleFocusNode: unscheduledInlineTitleFocusNode,
          reminderInlineTitleController: reminderInlineTitleController,
          reminderInlineTitleFocusNode: reminderInlineTitleFocusNode,
          reminderInlineDeadline: reminderInlineDeadline,
          reminderInlineDeadlineMissing: reminderInlineDeadlineMissing,
          onReminderInlineDeadlineChanged: onReminderInlineDeadlineChanged,
          onAddUnscheduledInline: onAddUnscheduledInline,
          onAddReminderInline: onAddReminderInline,
          inlineAddLocked: inlineAddLocked,
          unscheduledInlineSubmitting: unscheduledInlineSubmitting,
          reminderInlineSubmitting: reminderInlineSubmitting,
          hideCompletedUnscheduled: hideCompletedUnscheduled,
          hideCompletedReminders: hideCompletedReminders,
          onToggleHideCompletedUnscheduled: onToggleHideCompletedUnscheduled,
          onToggleHideCompletedReminders: onToggleHideCompletedReminders,
          taskListSortMode: taskListSortMode,
          onTaskListSortModeChanged: onTaskListSortModeChanged,
          uiState: uiState,
          sectionKeys: sectionKeys,
          dropHover: dropHover,
          onToggleSection: onToggleSection,
          onSectionDragEnter: onSectionDragEnter,
          onTaskListHover: onTaskListHover,
          onTaskListDrop: onTaskListDrop,
          onUnscheduledReorder: onUnscheduledReorder,
          onReminderReorder: onReminderReorder,
          requiresLongPressForReorder: requiresLongPressForReorder,
          taskTileBuilder: taskTileBuilder,
        ),
      ],
    );
  }
}

class _CollapsedAddTaskSection extends StatelessWidget {
  const _CollapsedAddTaskSection({required this.onExpand});

  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.zero,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: AxiPlainHeaderButton(
        onPressed: onExpand,
        backgroundColor: Colors.transparent,
        hoverBackgroundColor: Colors.transparent,
        pressedBackgroundColor: Colors.transparent,
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        ),
        child: SizedBox(
          width: double.infinity,
          child: ConstrainedBox(
            constraints: context.designMode.isRefined
                ? BoxConstraints(minHeight: context.sizing.menuItemHeight)
                : const BoxConstraints(),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              heightFactor: 1,
              child: TaskSectionHeader(
                title: l10n.calendarAddTaskAction,
                leading: Icon(
                  Icons.keyboard_arrow_down,
                  size: context.sizing.menuItemIconSize,
                  color: colors.mutedForeground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskSectionsPanel extends StatelessWidget {
  const _TaskSectionsPanel({
    required this.unscheduledTasks,
    required this.reminderTasks,
    required this.unscheduledInlineTitleController,
    required this.unscheduledInlineTitleFocusNode,
    required this.reminderInlineTitleController,
    required this.reminderInlineTitleFocusNode,
    required this.reminderInlineDeadline,
    required this.reminderInlineDeadlineMissing,
    required this.onReminderInlineDeadlineChanged,
    required this.onAddUnscheduledInline,
    required this.onAddReminderInline,
    required this.inlineAddLocked,
    required this.unscheduledInlineSubmitting,
    required this.reminderInlineSubmitting,
    required this.hideCompletedUnscheduled,
    required this.hideCompletedReminders,
    required this.onToggleHideCompletedUnscheduled,
    required this.onToggleHideCompletedReminders,
    required this.taskListSortMode,
    required this.onTaskListSortModeChanged,
    required this.uiState,
    required this.sectionKeys,
    required this.dropHover,
    required this.onToggleSection,
    required this.onSectionDragEnter,
    required this.onTaskListHover,
    required this.onTaskListDrop,
    required this.onUnscheduledReorder,
    required this.onReminderReorder,
    required this.requiresLongPressForReorder,
    required this.taskTileBuilder,
  });

  final List<CalendarTask> unscheduledTasks;
  final List<CalendarTask> reminderTasks;
  final TextEditingController unscheduledInlineTitleController;
  final FocusNode unscheduledInlineTitleFocusNode;
  final TextEditingController reminderInlineTitleController;
  final FocusNode reminderInlineTitleFocusNode;
  final DateTime? reminderInlineDeadline;
  final bool reminderInlineDeadlineMissing;
  final ValueChanged<DateTime?> onReminderInlineDeadlineChanged;
  final ValueChanged<bool> onAddUnscheduledInline;
  final ValueChanged<bool> onAddReminderInline;
  final bool inlineAddLocked;
  final bool unscheduledInlineSubmitting;
  final bool reminderInlineSubmitting;
  final bool hideCompletedUnscheduled;
  final bool hideCompletedReminders;
  final ValueChanged<bool> onToggleHideCompletedUnscheduled;
  final ValueChanged<bool> onToggleHideCompletedReminders;
  final CalendarTaskListSortMode taskListSortMode;
  final Future<void> Function(CalendarTaskListSortMode mode)
  onTaskListSortModeChanged;
  final CalendarSidebarState uiState;
  final Map<CalendarSidebarSection, GlobalKey> sectionKeys;
  final _SidebarDropHover dropHover;
  final ValueChanged<CalendarSidebarSection> onToggleSection;
  final ValueChanged<CalendarSidebarSection> onSectionDragEnter;
  final _CalendarDragDetailsCallback onTaskListHover;
  final void Function(CalendarSidebarSection, CalendarDropDetails)
  onTaskListDrop;
  final void Function(int oldIndex, int newIndex) onUnscheduledReorder;
  final void Function(int oldIndex, int newIndex) onReminderReorder;
  final bool requiresLongPressForReorder;
  final Widget Function(
    CalendarTask task,
    Widget? trailing, {
    bool requiresLongPress,
    bool enableInteraction,
  })
  taskTileBuilder;

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        if (ResponsiveHelper.isExpanded(context)) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(bottom: context.spacing.xs),
              child: _TaskListSortToolbar(
                mode: taskListSortMode,
                onChanged: onTaskListSortModeChanged,
              ),
            ),
          ),
        ],
        _SidebarAccordionSection(
          title: context.l10n.calendarUnscheduledTitle,
          section: CalendarSidebarSection.unscheduled,
          uiState: uiState,
          itemCount: unscheduledTasks.length,
          sectionKey: sectionKeys[CalendarSidebarSection.unscheduled],
          onToggleSection: onToggleSection,
          onSectionDragEnter: onSectionDragEnter,
          onDrop: onTaskListDrop,
          onDragHover: onTaskListHover,
          dropHover: dropHover,
          trailing: _HideCompletedToggle(
            key: const ValueKey('calendar-unscheduled-hide-completed'),
            value: hideCompletedUnscheduled,
            onChanged: onToggleHideCompletedUnscheduled,
          ),
          tasks: unscheduledTasks,
          expandedChild: _SidebarTaskList(
            tasks: unscheduledTasks,
            dragTipLocation: CalendarTaskDragTipLocation.unscheduled,
            emptyLabel: context.l10n.calendarUnscheduledEmptyLabel,
            emptyHint: context.l10n.calendarUnscheduledEmptyHint,
            reorderable: taskListSortMode.allowsManualReorder,
            onReorder: onUnscheduledReorder,
            requiresLongPressForReorder: requiresLongPressForReorder,
            showDragTipCandidates:
                uiState.expandedSection == CalendarSidebarSection.unscheduled,
            taskTileBuilder: taskTileBuilder,
            trailingAddForm: _InlineTaskAddForm(
              key: const ValueKey('calendar-unscheduled-inline-add'),
              titleController: unscheduledInlineTitleController,
              titleFocusNode: unscheduledInlineTitleFocusNode,
              enabled: !inlineAddLocked || unscheduledInlineSubmitting,
              loading: unscheduledInlineSubmitting,
              onSubmit: onAddUnscheduledInline,
            ),
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: context.spacing.xs)),
        _SidebarAccordionSection(
          title: context.l10n.calendarRemindersTitle,
          section: CalendarSidebarSection.reminders,
          uiState: uiState,
          itemCount: reminderTasks.length,
          sectionKey: sectionKeys[CalendarSidebarSection.reminders],
          onToggleSection: onToggleSection,
          onSectionDragEnter: onSectionDragEnter,
          onDrop: onTaskListDrop,
          onDragHover: onTaskListHover,
          dropHover: dropHover,
          trailing: _HideCompletedToggle(
            key: const ValueKey('calendar-reminders-hide-completed'),
            value: hideCompletedReminders,
            onChanged: onToggleHideCompletedReminders,
          ),
          tasks: reminderTasks,
          expandedChild: _SidebarTaskList(
            tasks: reminderTasks,
            dragTipLocation: CalendarTaskDragTipLocation.reminders,
            emptyLabel: context.l10n.calendarRemindersEmptyLabel,
            emptyHint: context.l10n.calendarRemindersEmptyHint,
            reorderable: taskListSortMode.allowsManualReorder,
            onReorder: onReminderReorder,
            requiresLongPressForReorder: requiresLongPressForReorder,
            showDragTipCandidates:
                uiState.expandedSection == CalendarSidebarSection.reminders,
            taskTileBuilder: taskTileBuilder,
            trailingAddForm: _InlineTaskAddForm(
              key: const ValueKey('calendar-reminder-inline-add'),
              titleController: reminderInlineTitleController,
              titleFocusNode: reminderInlineTitleFocusNode,
              enabled: !inlineAddLocked || reminderInlineSubmitting,
              loading: reminderInlineSubmitting,
              deadline: reminderInlineDeadline,
              deadlineMissing: reminderInlineDeadlineMissing,
              onDeadlineChanged: onReminderInlineDeadlineChanged,
              onSubmit: onAddReminderInline,
            ),
          ),
        ),
      ],
    );
  }
}

class _TaskListSortToolbar extends StatelessWidget {
  const _TaskListSortToolbar({required this.mode, required this.onChanged});

  final CalendarTaskListSortMode mode;
  final Future<void> Function(CalendarTaskListSortMode mode) onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: context.borderSide)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.m,
          vertical: context.spacing.s,
        ),
        child: Row(
          children: [
            Text(
              l10n.calendarTaskSortTooltip.toUpperCase(),
              style: context.textTheme.sectionLabelM,
            ),
            const Spacer(),
            CalendarTaskSortButton(mode: mode, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _SidebarAccordionSection extends StatelessWidget {
  const _SidebarAccordionSection({
    required this.title,
    required this.section,
    required this.itemCount,
    required this.expandedChild,
    required this.tasks,
    required this.uiState,
    required this.sectionKey,
    required this.dropHover,
    required this.onDrop,
    required this.onDragHover,
    required this.onToggleSection,
    required this.onSectionDragEnter,
    this.trailing,
  });

  final String title;
  final CalendarSidebarSection section;
  final int itemCount;
  final Widget expandedChild;
  final List<CalendarTask> tasks;
  final CalendarSidebarState uiState;
  final GlobalKey? sectionKey;
  final _SidebarDropHover dropHover;
  final void Function(CalendarSidebarSection, CalendarDropDetails) onDrop;
  final _CalendarDragDetailsCallback onDragHover;
  final ValueChanged<CalendarSidebarSection> onToggleSection;
  final ValueChanged<CalendarSidebarSection> onSectionDragEnter;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bool isExpanded = uiState.expandedSection == section;

    return ValueListenableBuilder<CalendarSidebarSection?>(
      valueListenable: dropHover,
      builder: (context, hoveredSection, child) {
        final isDropTarget = hoveredSection == section;
        final border = context.borderSide.copyWith(color: calendarBorderColor);
        return TweenAnimationBuilder<Decoration>(
          tween: DecorationTween(
            end: BoxDecoration(
              color: isDropTarget
                  ? Color.alphaBlend(
                      calendarPrimaryColor.withValues(
                        alpha: context.motion.tapHoverAlpha,
                      ),
                      sidebarBackgroundColor,
                    )
                  : sidebarBackgroundColor,
              border: isDropTarget
                  ? Border.fromBorderSide(
                      context.borderSide.copyWith(color: calendarPrimaryColor),
                    )
                  : Border(
                      bottom: section == CalendarSidebarSection.unscheduled
                          ? border
                          : BorderSide.none,
                    ),
            ),
          ),
          duration: context.reduceOrnamentalMotion
              ? Duration.zero
              : calendarSlotHoverAnimationDuration,
          builder: (context, decoration, child) => DecoratedSliver(
            key: sectionKey,
            decoration: decoration,
            sliver: child,
          ),
          child: child,
        );
      },
      child: _SidebarSectionScope(
        hover: dropHover,
        section: section,
        child: _SidebarSectionDropTarget(
          target: _SidebarDragTarget(
            key: ValueKey(section),
            section: section,
            hover: dropHover,
            onEnter: onSectionDragEnter,
            onMove: onDragHover,
            onDrop: (details) => onDrop(section, details),
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: AxiPlainHeaderButton(
                  onPressed: () => onToggleSection(section),
                  padding: EdgeInsets.symmetric(
                    horizontal: context.spacing.m,
                    vertical: context.spacing.s,
                  ),
                  backgroundColor: Colors.transparent,
                  hoverBackgroundColor: Colors.transparent,
                  pressedBackgroundColor: Colors.transparent,
                  child: SizedBox(
                    width: double.infinity,
                    child: OverflowBar(
                      alignment: MainAxisAlignment.spaceBetween,
                      spacing: context.spacing.xxs,
                      overflowSpacing: context.spacing.xxs,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedRotation(
                              turns: isExpanded ? -0.5 : 0,
                              duration: context.reduceOrnamentalMotion
                                  ? Duration.zero
                                  : baseAnimationDuration,
                              child: Icon(
                                Icons.keyboard_arrow_down,
                                size: context.sizing.menuItemIconSize,
                                color: context.colorScheme.mutedForeground,
                              ),
                            ),
                            SizedBox(width: context.spacing.xxs),
                            _SectionCountBadge(
                              count: itemCount,
                              isExpanded: isExpanded,
                            ),
                            SizedBox(width: context.spacing.xs),
                            Flexible(
                              child: Text(
                                title.toUpperCase(),
                                style: context.textTheme.sectionLabelM,
                              ),
                            ),
                          ],
                        ),
                        ?trailing,
                      ],
                    ),
                  ),
                ),
              ),
              _SidebarSectionTransition(
                expanded: isExpanded,
                expandedBody: SliverPadding(
                  padding: EdgeInsets.symmetric(vertical: context.spacing.xs),
                  sliver: expandedChild,
                ),
                preview: _CollapsedTaskPreview(
                  tasks: tasks,
                  onExpand: () => onToggleSection(section),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarSectionTransition extends StatelessWidget {
  const _SidebarSectionTransition({
    required this.expanded,
    required this.expandedBody,
    required this.preview,
  });

  final bool expanded;
  final Widget expandedBody;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final target = expanded ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: target),
      duration: context.reduceOrnamentalMotion
          ? Duration.zero
          : calendarSidebarToggleDuration,
      curve: Curves.easeInOut,
      builder: (context, progress, _) => SliverMainAxisGroup(
        slivers: [
          if (progress > 0)
            _SidebarSectionBody(
              key: const ValueKey(true),
              visibleFraction: progress,
              interactive: expanded,
              sliver: expandedBody,
            ),
          if (progress < 1)
            _SidebarSectionBody(
              key: const ValueKey(false),
              visibleFraction: 1 - progress,
              interactive: !expanded,
              sliver: preview,
            ),
        ],
      ),
    );
  }
}

class _SidebarSectionBody extends StatelessWidget {
  const _SidebarSectionBody({
    super.key,
    required this.visibleFraction,
    required this.interactive,
    required this.sliver,
  });

  final double visibleFraction;
  final bool interactive;
  final Widget sliver;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    excluding: !interactive,
    child: SliverSemantics(
      excludeSemantics: !interactive,
      sliver: SliverIgnorePointer(
        ignoring: !interactive,
        sliver: _SidebarSizeTransition(
          outgoing: !interactive,
          fraction: visibleFraction,
          child: SliverOpacity(opacity: visibleFraction, sliver: sliver),
        ),
      ),
    ),
  );
}

class _SidebarSizeTransition extends SingleChildRenderObjectWidget {
  const _SidebarSizeTransition({
    required this.fraction,
    required this.outgoing,
    required super.child,
  });
  final bool outgoing;
  final double fraction;

  @override
  _RenderSidebarSizeTransition createRenderObject(BuildContext context) =>
      _RenderSidebarSizeTransition(fraction, outgoing);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSidebarSizeTransition renderObject,
  ) {
    renderObject
      ..outgoing = outgoing
      ..fraction = fraction;
  }
}

class _RenderSidebarSizeTransition extends RenderProxySliver {
  _RenderSidebarSizeTransition(this._fraction, this.outgoing);
  bool outgoing;
  double? _outgoingOffset;
  double _fraction;
  set fraction(double value) {
    if (_fraction == value) return;
    _fraction = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    if (outgoing && child!.geometry != null) {
      _outgoingOffset ??= child!.constraints.scrollOffset;
      final offset = _outgoingOffset!;
      child!.layout(
        constraints.copyWith(
          scrollOffset: offset,
          cacheOrigin: math.max(-offset, constraints.cacheOrigin),
        ),
        parentUsesSize: true,
      );
      geometry = child!.geometry;
    } else {
      _outgoingOffset = null;
      super.performLayout();
    }
    final natural = geometry!;
    if (_fraction == 1 || natural.scrollOffsetCorrection != null) return;
    final extent = natural.scrollExtent * _fraction;
    final painted = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: painted,
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_fraction == 1) {
      super.paint(context, offset);
    } else if (geometry!.visible) {
      context.pushClipRect(needsCompositing, offset, paintBounds, super.paint);
    }
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _fraction == 1 ? super.describeApproximatePaintClip(child) : paintBounds;
}

class _HideCompletedToggle extends StatelessWidget {
  const _HideCompletedToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final bool hiding = value;
    final Color foreground = hiding ? colors.primary : colors.mutedForeground;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.spacing.xs),
      child: AxiButton.ghost(
        size: AxiButtonSize.sm,
        onPressed: () => onChanged(!value),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hiding ? Icons.visibility_off : Icons.visibility,
              size: context.sizing.menuItemIconSize,
              color: foreground,
            ),
            SizedBox(width: context.spacing.xs),
            Flexible(
              child: Text(
                context.l10n.calendarCompletedLabel,
                style: context.textTheme.label.strong.copyWith(
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsedTaskPreview extends StatelessWidget {
  const _CollapsedTaskPreview({required this.tasks, required this.onExpand});

  final List<CalendarTask> tasks;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: tasks.isEmpty ? 1 : tasks.length,
      itemBuilder: (context, index) => AxiPlainHeaderButton(
        skipTraversal: true,
        onPressed: onExpand,
        padding: EdgeInsets.fromLTRB(
          context.spacing.m,
          index == 0 ? context.spacing.s : 0,
          context.spacing.m,
          index + 1 >= tasks.length ? context.spacing.s : context.spacing.xxs,
        ),
        child: SizedBox(
          width: double.infinity,
          child: tasks.isEmpty
              ? Text(
                  context.l10n.calendarNothingHere,
                  style: context.textTheme.label.copyWith(
                    color: calendarSubtitleColor,
                  ),
                )
              : Text(
                  context.l10n.commonBulletLabel(tasks[index].title),
                  semanticsLabel: tasks[index].title,
                  style: context.designMode.isRefined
                      ? context.textTheme.compactBody
                      : context.textTheme.label.copyWith(
                          color: calendarSubtitleColor,
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
        ),
      ),
    );
  }
}

class _SidebarDropHover extends ValueNotifier<CalendarSidebarSection?> {
  _SidebarDropHover({required this.onExit}) : super(null);

  final VoidCallback onExit;
  Object? _owner;
  Object? _pendingExit;

  void enter(CalendarSidebarSection section, Object owner) {
    _owner = owner;
    _pendingExit = null;
    value = section;
  }

  void leave(Object owner) {
    if (!identical(_owner, owner)) return;
    final exit = Object();
    _pendingExit = exit;
    scheduleMicrotask(() {
      if (!identical(_pendingExit, exit)) return;
      clear();
      onExit();
    });
  }

  void clear() {
    _owner = null;
    _pendingExit = null;
    value = null;
  }

  @override
  void dispose() {
    _owner = null;
    _pendingExit = null;
    super.dispose();
  }
}

class _SidebarDragTarget extends StatefulWidget {
  const _SidebarDragTarget({
    super.key,
    required this.section,
    required this.hover,
    required this.onEnter,
    required this.onMove,
    required this.onDrop,
  });

  final CalendarSidebarSection section;
  final _SidebarDropHover hover;
  final ValueChanged<CalendarSidebarSection> onEnter;
  final _CalendarDragDetailsCallback onMove;
  final _CalendarDragDetailsCallback onDrop;

  @override
  State<_SidebarDragTarget> createState() => _SidebarDragTargetState();
}

class _SidebarDragTargetState extends State<_SidebarDragTarget> {
  @override
  void dispose() {
    widget.hover.leave(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CalendarDragTargetRegion(
    accepts: (payload) =>
        widget.section.acceptsTaskDrop(isScheduled: payload.task.isScheduled),
    onEnter: (_) {
      widget.hover.enter(widget.section, this);
      widget.onEnter(widget.section);
    },
    onMove: widget.onMove,
    onLeave: (_) => widget.hover.leave(this),
    onDrop: widget.onDrop,
    builder: (_, _, _) => const SizedBox.expand(),
  );
}

class _SidebarSectionScope extends InheritedWidget {
  const _SidebarSectionScope({
    required this.hover,
    required this.section,
    required super.child,
  });

  final _SidebarDropHover hover;
  final CalendarSidebarSection section;

  @override
  bool updateShouldNotify(_SidebarSectionScope oldWidget) =>
      hover != oldWidget.hover || section != oldWidget.section;
}

class _SidebarSectionDropTarget extends MultiChildRenderObjectWidget {
  _SidebarSectionDropTarget({required Widget sliver, required Widget target})
    : super(children: [sliver, target]);

  @override
  _RenderSidebarSectionDropTarget createRenderObject(BuildContext context) =>
      _RenderSidebarSectionDropTarget();
}

class _SidebarSectionDropParentData extends ParentData
    with ContainerParentDataMixin<RenderObject> {}

class _RenderSidebarSectionDropTarget extends RenderSliver
    with
        ContainerRenderObjectMixin<RenderObject, _SidebarSectionDropParentData>,
        RenderSliverHelpers {
  RenderSliver get _sliver => firstChild! as RenderSliver;
  RenderBox get _target => lastChild! as RenderBox;

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _SidebarSectionDropParentData) {
      child.parentData = _SidebarSectionDropParentData();
    }
  }

  @override
  void performLayout() {
    _sliver.layout(constraints, parentUsesSize: true);
    final sectionGeometry = _sliver.geometry!;
    geometry = sectionGeometry;
    _target.layout(
      constraints.asBoxConstraints(
        minExtent: sectionGeometry.hitTestExtent,
        maxExtent: sectionGeometry.hitTestExtent,
      ),
      parentUsesSize: true,
    );
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    final hitContent = _sliver.hitTest(
      result,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
    final hitTarget = hitTestBoxChild(
      BoxHitTestResult.wrap(result),
      _target,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
    return hitContent || hitTarget;
  }

  @override
  double childMainAxisPosition(RenderObject child) => 0;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    if (child == _target) applyPaintTransformForBoxChild(_target, transform);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_sliver.geometry!.visible) context.paintChild(_sliver, offset);
  }
}

class _SidebarRowExtents extends ChangeNotifier {
  List<String> _ids = const [];
  Map<String, int> _indexes = const {};
  List<double> _heights = const [];
  final _measurements = <int, double>{};
  bool _layingOutRows = false;
  double _total = 0;
  Object? _requestedEdge;

  void configure(List<String> ids, double estimate) {
    if (listEquals(_ids, ids)) return;
    _heights = [
      for (final id in ids)
        if (_indexes[id] case final index?) _heights[index] else estimate,
    ];
    _total = _heights.fold(0.0, (sum, height) => sum + height);
    _ids = ids;
    _indexes = {for (final (index, id) in ids.indexed) id: index};
    _measurements.clear();
  }

  int? indexForKey(Key key) =>
      key is ValueKey<String> ? _indexes[key.value] : null;

  double? extentAt(int index, SliverLayoutDimensions _) =>
      index < _heights.length ? _heights[index] : null;

  void reveal(Object key) {
    _requestedEdge = key;
    notifyListeners();
  }

  double applyMeasurements(double scrollOffset) {
    var leading = 0.0;
    var firstVisible = 0;
    while (firstVisible < _heights.length &&
        leading + _heights[firstVisible] <= scrollOffset) {
      leading += _heights[firstVisible++];
    }
    var correction = 0.0;
    for (final entry in _measurements.entries) {
      final delta = entry.value - _heights[entry.key];
      if (entry.key < firstVisible) correction += delta;
      _total += delta;
      _heights[entry.key] = entry.value;
    }
    _measurements.clear();
    return correction;
  }
}

class _SidebarMeasuredRow extends SingleChildRenderObjectWidget {
  _SidebarMeasuredRow({
    required this.extents,
    required this.taskId,
    required super.child,
  }) : super(key: ValueKey(taskId));
  final _SidebarRowExtents extents;
  final String taskId;

  @override
  _RenderSidebarMeasuredRow createRenderObject(BuildContext context) =>
      _RenderSidebarMeasuredRow(extents, taskId);
}

class _RenderSidebarMeasuredRow extends RenderProxyBox {
  _RenderSidebarMeasuredRow(this.extents, this.taskId);
  final _SidebarRowExtents extents;
  final String taskId;

  @override
  void markNeedsLayout() {
    super.markNeedsLayout();
    if (extents._layingOutRows || !attached) return;
    for (var node = parent; node != null; node = node.parent) {
      node.markNeedsLayout();
      if (node is _RenderSidebarListLayout) break;
    }
  }

  @override
  void performLayout() {
    child!.layout(
      BoxConstraints.tightFor(width: constraints.maxWidth),
      parentUsesSize: true,
    );
    final height = child!.size.height;
    size = constraints.constrain(child!.size);
    final index = extents._indexes[taskId];
    if (index != null && extents._heights[index] != height) {
      extents._measurements[index] = height;
    }
  }
}

class _SidebarListLayout extends SingleChildRenderObjectWidget {
  const _SidebarListLayout({required this.extents, required super.child});
  final _SidebarRowExtents extents;

  @override
  _RenderSidebarListLayout createRenderObject(BuildContext context) =>
      _RenderSidebarListLayout(extents, Scrollable.of(context).position);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSidebarListLayout render,
  ) {
    render.position = Scrollable.of(context).position;
    render.markNeedsLayout();
  }
}

class _RenderSidebarListLayout extends RenderProxySliver {
  _RenderSidebarListLayout(this.extents, this.position);
  final _SidebarRowExtents extents;
  ScrollPosition position;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    extents.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    extents.removeListener(markNeedsLayout);
    super.detach();
  }

  void _invalidateExtents(RenderObject node) {
    if (node is RenderSliver) {
      node.markNeedsLayout();
      node.visitChildren(_invalidateExtents);
    }
  }

  @override
  void performLayout() {
    final key = extents._requestedEdge;
    extents._requestedEdge = null;
    final ids = extents._ids;
    if (key != null &&
        ids.isNotEmpty &&
        position.hasPixels &&
        (key == ids.first || key == ids.last)) {
      final inset = key == ids.first
          ? 0.0
          : math.max(
              0.0,
              extents._total - constraints.viewportMainAxisExtent / 2,
            );
      final correction =
          constraints.precedingScrollExtent + inset - position.pixels;
      if (correction.abs() > precisionErrorTolerance) {
        geometry = SliverGeometry(scrollOffsetCorrection: correction);
        return;
      }
    }
    while (true) {
      extents._layingOutRows = true;
      try {
        super.performLayout();
      } finally {
        extents._layingOutRows = false;
      }
      if (geometry!.scrollOffsetCorrection != null) return;
      if (extents._measurements.isEmpty) break;
      final correction = extents.applyMeasurements(constraints.scrollOffset);
      invokeLayoutCallback<SliverConstraints>(
        (_) => _invalidateExtents(child!),
      );
      if (correction.abs() > precisionErrorTolerance) {
        geometry = SliverGeometry(scrollOffsetCorrection: correction);
        return;
      }
    }
    geometry = geometry!.copyWith(
      scrollExtent: extents._total,
      maxPaintExtent: extents._total,
    );
  }
}

class _SidebarTaskList extends StatefulWidget {
  const _SidebarTaskList({
    required this.tasks,
    required this.dragTipLocation,
    required this.emptyLabel,
    required this.emptyHint,
    this.reorderable = false,
    this.onReorder,
    this.requiresLongPressForReorder = false,
    required this.showDragTipCandidates,
    required this.taskTileBuilder,
    required this.trailingAddForm,
  });

  final List<CalendarTask> tasks;
  final CalendarTaskDragTipLocation dragTipLocation;
  final String emptyLabel;
  final String? emptyHint;
  final bool reorderable;
  final void Function(int oldIndex, int newIndex)? onReorder;
  final bool requiresLongPressForReorder;
  final bool showDragTipCandidates;
  final Widget trailingAddForm;
  final Widget Function(
    CalendarTask task,
    Widget? trailing, {
    bool requiresLongPress,
    bool enableInteraction,
  })
  taskTileBuilder;

  @override
  State<_SidebarTaskList> createState() => _SidebarTaskListState();
}

class _SidebarTaskListState extends State<_SidebarTaskList> {
  final _focus = AxiCollectionFocusController();
  final _extents = _SidebarRowExtents();
  final _rowFocusKeys = <String, GlobalKey>{};

  void _configureRows() => _extents.configure([
    for (final task in widget.tasks) task.id,
  ], context.sizing.listTileOneLineMinHeight);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configureRows();
  }

  @override
  void didUpdateWidget(covariant _SidebarTaskList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks != widget.tasks) _configureRows();
    if (!widget.reorderable) {
      _rowFocusKeys.clear();
    } else if (_rowFocusKeys.isNotEmpty && oldWidget.tasks != widget.tasks) {
      _rowFocusKeys.removeWhere((id, _) => !_extents._indexes.containsKey(id));
    }
  }

  @override
  void dispose() {
    _extents.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<bool> _revealTask(Object key) async {
    final keys = _focus.itemKeys;
    if (keys.isNotEmpty &&
        _focus.itemContext(key) == null &&
        (key == keys.first || key == keys.last)) {
      _extents.reveal(key);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          !_focus.isFocusRequestCurrent(key) ||
          _focus.itemContext(key) == null) {
        return false;
      }
    }
    return revealAxiCollectionItem(
      context: context,
      itemKey: key,
      collectionController: _focus,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tasks = widget.tasks;
    Widget taskRow(BuildContext context, int index) => _SidebarMeasuredRow(
      extents: _extents,
      taskId: tasks[index].id,
      child: _SidebarCollectionTask(
        focusKey: widget.reorderable
            ? _rowFocusKeys.putIfAbsent(tasks[index].id, GlobalKey.new)
            : null,
        owner: widget,
        index: index,
      ),
    );

    final onReorder = widget.onReorder;
    return SliverMainAxisGroup(
      slivers: [
        AxiCollectionFocus.sliver(
          controller: _focus,
          itemKeys: _extents._ids,
          emptyLabel: widget.emptyLabel,
          revealItem: _revealTask,
          child: tasks.isEmpty
              ? SliverToBoxAdapter(
                  child: Builder(
                    builder: (context) {
                      final scope = context
                          .dependOnInheritedWidgetOfExactType<
                            _SidebarSectionScope
                          >()!;
                      return ValueListenableBuilder<CalendarSidebarSection?>(
                        valueListenable: scope.hover,
                        builder: (context, hoveredSection, _) =>
                            _SidebarEmptyState(
                              label: widget.emptyLabel,
                              hint: widget.emptyHint,
                              isHovering: hoveredSection == scope.section,
                            ),
                      );
                    },
                  ),
                )
              : SliverPadding(
                  padding: EdgeInsets.symmetric(vertical: context.spacing.xxs),
                  sliver: _SidebarListLayout(
                    extents: _extents,
                    child: widget.reorderable && onReorder != null
                        ? SliverReorderableList(
                            itemExtentBuilder: _extents.extentAt,
                            itemCount: tasks.length,
                            onReorderItem: onReorder,
                            proxyDecorator: (_, index, _) => IgnorePointer(
                              child: Material(
                                color: Colors.transparent,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.spacing.s,
                                  ),
                                  child: widget.taskTileBuilder(
                                    tasks[index],
                                    TaskListReorderHandle(
                                      index: index,
                                      requiresLongPress:
                                          widget.requiresLongPressForReorder,
                                    ),
                                    enableInteraction: false,
                                  ),
                                ),
                              ),
                            ),
                            itemBuilder: taskRow,
                          )
                        : SliverVariedExtentList.builder(
                            itemBuilder: taskRow,
                            itemCount: tasks.length,
                            itemExtentBuilder: _extents.extentAt,
                            findChildIndexCallback: _extents.indexForKey,
                          ),
                  ),
                ),
        ),
        SliverToBoxAdapter(child: widget.trailingAddForm),
      ],
    );
  }
}

class _SidebarCollectionTask extends StatelessWidget {
  const _SidebarCollectionTask({
    this.focusKey,
    required this.owner,
    required this.index,
  });

  final _SidebarTaskList owner;
  final int index;
  final GlobalKey? focusKey;

  @override
  Widget build(BuildContext context) {
    final task = owner.tasks[index];
    final offlineReason = context.watch<SettingsCubit>().hasSettingsAccount
        ? context.settingOfflineReason
        : null;
    final onReorder = owner.onReorder;
    final actions = owner.reorderable && onReorder != null
        ? taskListReorderActions(
            context: context,
            listKey: owner.dragTipLocation,
            disabledReason: offlineReason,
            index: index,
            itemCount: owner.tasks.length,
            taskId: task.id,
            onReorder: onReorder,
          )
        : const <AxiMenuAction>[];
    return AxiCollectionItem(
      key: focusKey,
      itemKey: task.id,
      builder: (context, focusNode) => TaskTileFocus(
        focusNode: focusNode,
        actions: actions,
        child: CalendarTaskDragTipCandidate(
          source: CalendarTaskDragTipSource.sidebar,
          location: owner.dragTipLocation,
          taskId: task.id,
          order: index,
          enabled: owner.showDragTipCandidates,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.s),
            child: owner.taskTileBuilder(
              task,
              actions.isEmpty
                  ? null
                  : SyncedEditControl(
                      reason: offlineReason,
                      child: TaskListReorderHandle(
                        index: index,
                        requiresLongPress: owner.requiresLongPressForReorder,
                      ),
                    ),
              requiresLongPress: false,
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineTaskAddForm extends StatefulWidget {
  const _InlineTaskAddForm({
    super.key,
    required this.titleController,
    required this.titleFocusNode,
    required this.enabled,
    required this.loading,
    required this.onSubmit,
    this.deadline,
    this.deadlineMissing = false,
    this.onDeadlineChanged,
  });

  final TextEditingController titleController;
  final FocusNode titleFocusNode;
  final bool enabled;
  final bool loading;
  final ValueChanged<bool> onSubmit;
  final DateTime? deadline;
  final bool deadlineMissing;
  final ValueChanged<DateTime?>? onDeadlineChanged;

  @override
  State<_InlineTaskAddForm> createState() => _InlineTaskAddFormState();
}

class _InlineTaskAddFormState extends State<_InlineTaskAddForm> {
  bool? _titleFocusedAtPointerDown;

  void _submit() {
    final bool restoreTitleFocus =
        _titleFocusedAtPointerDown ?? widget.titleFocusNode.hasFocus;
    _titleFocusedAtPointerDown = null;
    widget.onSubmit(restoreTitleFocus);
    if (restoreTitleFocus) {
      widget.titleFocusNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bool requiresDeadline = widget.onDeadlineChanged != null;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.titleController,
            builder: (context, value, _) {
              final bool hasTitle =
                  TaskTitleValidation.validate(value.text, l10n) == null;
              return TaskTextFormField(
                controller: widget.titleController,
                focusNode: widget.titleFocusNode,
                hintText: context.designMode.isRefined
                    ? l10n.calendarTaskEntryHint
                    : l10n.calendarTaskTitleHint,
                minLines: 1,
                maxLines: null,
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                enabled: true,
                onFieldSubmitted: hasTitle && widget.enabled && !widget.loading
                    ? (_) => _submit()
                    : null,
                validator: (title) =>
                    TaskTitleValidation.validate(title ?? '', l10n),
                variant: context.designMode.isRefined
                    ? AxiInputVariant.outlined
                    : AxiInputVariant.ghost,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: context.spacing.m,
                  vertical: context.spacing.s,
                ),
                trailingAction: Listener(
                  onPointerDown: hasTitle && widget.enabled && !widget.loading
                      ? (_) {
                          _titleFocusedAtPointerDown =
                              widget.titleFocusNode.hasFocus;
                        }
                      : null,
                  onPointerCancel: (_) {
                    _titleFocusedAtPointerDown = null;
                  },
                  child: AxiIconButton(
                    key: ValueKey(
                      requiresDeadline
                          ? 'calendar-reminder-inline-add-button'
                          : 'calendar-unscheduled-inline-add-button',
                    ),
                    iconData: Icons.add,
                    semanticLabel: l10n.commonAdd,
                    tooltip: l10n.commonAdd,
                    busy: widget.loading,
                    onPressed: hasTitle && widget.enabled && !widget.loading
                        ? _submit
                        : null,
                  ),
                ),
              );
            },
          ),
          TaskFieldCharacterHint(controller: widget.titleController),
          if (requiresDeadline) ...[
            SizedBox(height: context.spacing.s),
            TaskSectionHeader(
              title: l10n.calendarDeadlineLabel,
              size: TaskSectionLabelSize.small,
            ),
            SizedBox(height: context.spacing.xs),
            CalendarDateTimeField(
              value: widget.deadline,
              placeholder: l10n.calendarDeadlineLabel,
              enabled: widget.enabled && !widget.loading,
              onChanged: widget.onDeadlineChanged!,
            ),
            if (widget.deadlineMissing) ...[
              SizedBox(height: context.spacing.xxs),
              Text(
                l10n.calendarInlineReminderDeadlineRequired,
                style: context.textTheme.label.copyWith(
                  color: context.colorScheme.destructive,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SidebarEmptyState extends StatelessWidget {
  const _SidebarEmptyState({
    required this.label,
    required this.hint,
    required this.isHovering,
  });

  final String label;
  final String? hint;
  final bool isHovering;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.m,
        vertical: context.spacing.m,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isHovering ? Icons.add_task : Icons.inbox_outlined,
              size: context.sizing.iconButtonTapTarget,
              color: isHovering ? calendarPrimaryColor : calendarTimeLabelColor,
            ),
            SizedBox(height: context.spacing.m),
            Text(
              label,
              style: context.textTheme.p.strong.copyWith(
                color: isHovering
                    ? calendarPrimaryColor
                    : calendarTimeLabelColor,
              ),
              textAlign: TextAlign.center,
            ),
            if (hint != null) ...[
              SizedBox(height: context.spacing.xxs),
              Text(
                hint!,
                style: context.textTheme.label.copyWith(
                  color: calendarSubtitleColor,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionCountBadge extends StatelessWidget {
  const _SectionCountBadge({required this.count, required this.isExpanded});

  final int count;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.s,
        vertical: context.spacing.xs,
      ),
      decoration: BoxDecoration(
        color: isExpanded
            ? calendarPrimaryColor
            : calendarPrimaryColor.withValues(alpha: 0.1),
        borderRadius: context.radius,
      ),
      child: Text(
        '$count',
        style: context.textTheme.label.strong.copyWith(
          color: isExpanded
              ? context.colorScheme.primaryForeground
              : calendarPrimaryColor,
        ),
      ),
    );
  }
}

class _SidebarDraggableTaskTile<B extends BaseCalendarBloc>
    extends StatelessWidget {
  const _SidebarDraggableTaskTile({
    required this.host,
    required this.task,
    required this.visibleTask,
    required this.uiState,
    this.metadata,
    this.trailing,
    this.requiresLongPress = false,
    this.enableInteraction = true,
    this.onTapOverride,
    this.allowContextMenu = true,
    this.onDragStart,
    this.compact = false,
  });

  final TaskSidebarState<B> host;
  final CalendarTask task;
  final CalendarTask visibleTask;
  final CalendarSidebarState uiState;
  final Widget? metadata;
  final Widget? trailing;
  final bool requiresLongPress;
  final bool enableInteraction;
  final VoidCallback? onTapOverride;
  final bool allowContextMenu;
  final VoidCallback? onDragStart;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Widget baseTile = _SidebarTaskTile<B>(
      host: host,
      task: task,
      visibleTask: visibleTask,
      uiState: uiState,
      metadata: metadata,
      trailing: trailing,
      enableInteraction: enableInteraction,
      onTapOverride: onTapOverride,
      allowContextMenu: allowContextMenu,
      compact: compact,
      onToggleCompletion: (completed) =>
          host._toggleSidebarTaskCompletion(task, completed),
    );
    final Widget fadedTile = Opacity(
      opacity: 0.3,
      child: _SidebarTaskTile<B>(
        host: host,
        task: task,
        visibleTask: visibleTask,
        uiState: uiState,
        metadata: metadata,
        trailing: trailing,
        enableInteraction: false,
        allowContextMenu: allowContextMenu,
        compact: compact,
        onToggleCompletion: (completed) =>
            host._toggleSidebarTaskCompletion(task, completed),
      ),
    );
    final Widget feedback = Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.8,
        child: SizedBox(
          width: uiState.width - 32,
          child: _SidebarTaskTile(
            host: host,
            task: task,
            visibleTask: visibleTask,
            uiState: uiState,
            metadata: metadata,
            trailing: trailing,
            enableInteraction: false,
            allowContextMenu: allowContextMenu,
            compact: compact,
            onToggleCompletion: (completed) =>
                host._toggleSidebarTaskCompletion(task, completed),
          ),
        ),
      ),
    );

    return CalendarSidebarDraggable(
      task: task,
      childWhenDragging: fadedTile,
      feedback: ShadTheme(data: ShadTheme.of(context), child: feedback),
      onDragSessionStarted: () {
        onDragStart?.call();
        host._handleSidebarDragSessionStarted();
      },
      onDragSessionEnded: host._handleSidebarDragSessionEnded,
      onDragGlobalPositionChanged: host._forwardSidebarGlobalPosition,
      requiresLongPress: requiresLongPress || host._isTouchOnlyInput,
      child: baseTile,
    );
  }
}

class _SidebarContextMenuWrapper extends StatelessWidget {
  const _SidebarContextMenuWrapper({
    required this.actions,
    required this.child,
  });

  final List<AxiMenuAction> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AxiContextMenuRegion(
      longPressEnabled: false,
      items: <Widget>[AxiMenu(actions: actions)],
      child: child,
    );
  }
}

class _SidebarTaskTile<B extends BaseCalendarBloc> extends StatefulWidget {
  const _SidebarTaskTile({
    required this.host,
    required this.task,
    required this.visibleTask,
    required this.uiState,
    this.enableInteraction = true,
    this.metadata,
    this.trailing,
    this.onToggleCompletion,
    this.onTapOverride,
    this.allowContextMenu = true,
    this.compact = false,
  });

  final TaskSidebarState<B> host;
  final CalendarTask task;
  final CalendarTask visibleTask;
  final CalendarSidebarState uiState;
  final bool enableInteraction;
  final Widget? metadata;
  final Widget? trailing;
  final ValueChanged<bool>? onToggleCompletion;
  final VoidCallback? onTapOverride;
  final bool allowContextMenu;
  final bool compact;

  @override
  State<_SidebarTaskTile<B>> createState() => _SidebarTaskTileState<B>();
}

class _SidebarTaskTileState<B extends BaseCalendarBloc>
    extends State<_SidebarTaskTile<B>>
    with AutomaticKeepAliveClientMixin<_SidebarTaskTile<B>> {
  late final TaskPopoverAnchorToken _anchorToken = TaskPopoverAnchorToken();

  @override
  bool get wantKeepAlive =>
      widget.uiState.activePopoverAnchorToken == _anchorToken;

  @override
  void didUpdateWidget(covariant _SidebarTaskTile<B> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uiState.activePopoverAnchorToken !=
        widget.uiState.activePopoverAnchorToken) {
      updateKeepAlive();
    }
  }

  @override
  void dispose() {
    widget.host._releaseTaskPopoverAnchor(_anchorToken, widget.task.id);
    super.dispose();
  }

  bool _hasRenderableLayout(RenderBox? box) {
    if (box == null || !box.attached || !box.hasSize) {
      return false;
    }

    RenderObject? current = box;
    bool foundSliverParent = false;
    while (current != null) {
      final ParentData? parentData = current.parentData;
      if (parentData is SliverMultiBoxAdaptorParentData) {
        foundSliverParent = true;
        return parentData.layoutOffset != null;
      }
      current = current.parent;
    }
    return !foundSliverParent;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final TaskSidebarState<B> host = widget.host;
    final CalendarTask task = widget.task;
    final CalendarSidebarState uiState = widget.uiState;
    final bool enableInteraction = widget.enableInteraction;
    final Widget? metadata = widget.metadata;
    final Widget? trailing = widget.trailing;
    final ValueChanged<bool>? onToggleCompletion = widget.onToggleCompletion;
    final VoidCallback? onTapOverride = widget.onTapOverride;
    final bool allowContextMenu = widget.allowContextMenu;
    final bool compact = widget.compact;
    final BorderSide borderSide = context.borderSide;
    final borderColor = task.priorityColor;
    final bool isActive = uiState.activePopoverAnchorToken == _anchorToken;

    final BoxDecoration tileDecoration = BoxDecoration(
      color: isActive ? calendarSidebarBackgroundColor : calendarContainerColor,
      border: Border.all(color: calendarBorderColor, width: borderSide.width),
    );

    final visibleTask = widget.visibleTask;
    Widget tile;
    if (!enableInteraction) {
      tile = CalendarTaskListTileSurface(
        task: visibleTask,
        decoration: tileDecoration,
        leadingStripeColor: borderColor,
        compact: compact,
        metadata: metadata,
        trailing: trailing,
        onToggleCompletion: onToggleCompletion,
      );
    } else {
      tile = Builder(
        builder: (tileContext) {
          final VoidCallback? customTap = onTapOverride;
          if (customTap != null) {
            return CalendarTaskListTileSurface(
              task: visibleTask,
              decoration: tileDecoration,
              leadingStripeColor: borderColor,
              compact: compact,
              metadata: metadata,
              trailing: trailing,
              onToggleCompletion: onToggleCompletion,
              onTap: customTap,
            );
          }

          if (host._shouldUseSheetMenus(tileContext)) {
            return CalendarTaskListTileSurface(
              task: visibleTask,
              decoration: tileDecoration,
              leadingStripeColor: borderColor,
              compact: compact,
              metadata: metadata,
              trailing: trailing,
              onToggleCompletion: onToggleCompletion,
              onTap: () => host._showTaskEditSheet(tileContext, task),
            );
          }

          final AxiPopoverController controller = host._popoverControllerFor(
            _anchorToken,
            task.id,
            tileContext
                .dependOnInheritedWidgetOfExactType<_SidebarSectionScope>()
                ?.section,
          );
          final scaffoldMessenger = ScaffoldMessenger.maybeOf(tileContext);
          final Widget tileChild = CalendarTaskListTileSurface(
            task: visibleTask,
            decoration: tileDecoration,
            leadingStripeColor: borderColor,
            compact: compact,
            metadata: metadata,
            trailing: trailing,
            onToggleCompletion: onToggleCompletion,
            onTap: () => host._toggleTaskPopover(
              taskId: task.id,
              anchorToken: _anchorToken,
              controller: controller,
            ),
          );

          return ListenableBuilder(
            listenable: Listenable.merge([
              host._scrollController,
              host._sidebarController,
            ]),
            child: tileChild,
            builder: (context, child) {
              final renderBox = tileContext.findRenderObject() as RenderBox?;
              final bool hasLayout = _hasRenderableLayout(renderBox);
              final Size tileSize = hasLayout ? renderBox!.size : Size.zero;
              Offset tileOrigin = Offset.zero;
              if (hasLayout) {
                try {
                  tileOrigin = renderBox!.localToGlobal(Offset.zero);
                } catch (_) {
                  tileOrigin = Offset.zero;
                }
              }

              final mediaQuery = MediaQuery.of(tileContext);
              final CalendarLayoutTheme layoutTheme =
                  CalendarLayoutTheme.fromContext(context);
              final TaskPopoverLayout layout = calculateTaskPopoverLayout(
                bounds: tileOrigin & tileSize,
                screenSize: mediaQuery.size,
                safePadding: mediaQuery.padding,
                screenMargin: context.spacing.m,
                popoverGap: layoutTheme.popoverGap,
                bottomInset: mediaQuery.viewInsets.bottom,
              );
              final ShadAnchor anchor = ShadAnchor(
                overlayAlignment: Alignment.topLeft,
                childAlignment: Alignment.topLeft,
                offset: layout.topLeft - tileOrigin,
              );

              return AxiPopover(
                controller: controller,
                closeOnTapOutside: true,
                anchor: anchor,
                padding: EdgeInsets.zero,
                popover: (context) {
                  return BlocBuilder<B, CalendarState>(
                    builder: (context, state) {
                      final CalendarTask? displayTask = state.model
                          .resolveTaskInstance(task.id);
                      if (displayTask == null || displayTask.id != task.id) {
                        return Text(context.l10n.calendarTaskNotFound);
                      }
                      final String baseId = displayTask.baseId;
                      final bool shouldUpdateOccurrence =
                          !state.model.tasks.containsKey(task.id) &&
                          displayTask.isOccurrence;
                      final List<TaskContextAction> inlineActions = host
                          ._sidebarInlineActions(
                            displayTask,
                            state,
                            onSelectionRequested: (event) async {
                              if (!await host._canCloseTaskPopover(task.id) ||
                                  !context.mounted ||
                                  !host.mounted ||
                                  !controller.isOpen ||
                                  host
                                          ._sidebarController
                                          .state
                                          .activePopoverAnchorToken !=
                                      _anchorToken) {
                                return;
                              }
                              context.read<B>().add(event);
                              host._closeTaskPopover(task.id);
                            },
                          );

                      return EditTaskDropdown<B>(
                        task: displayTask,
                        displayTimeZone:
                            context
                                .watch<SettingsCubit?>()
                                ?.state
                                .displayTimeZone ??
                            state.displayTimeZone,
                        collection: state.model.collection,
                        maxHeight: layout.maxHeight,
                        parentScrollController: host._scrollController,
                        inlineActions: inlineActions,
                        collectionMethod: state.model.collection?.method,
                        closeController: host._editCloseControllerFor(task.id),
                        onClose: () => host._closeTaskPopover(task.id),
                        scaffoldMessenger: scaffoldMessenger,
                        locationHelper: LocationAutocompleteHelper.fromState(
                          state,
                        ),
                        onTaskUpdated: (updatedTask) =>
                            context.read<B>().saveTaskEdit(
                              CalendarEvent.taskUpdated(task: updatedTask),
                            ),
                        onOccurrenceUpdated: shouldUpdateOccurrence
                            ? (
                                updatedTask,
                                scope, {
                                required bool scheduleTouched,
                                required bool checklistTouched,
                                required bool completionTouched,
                              }) async {
                                if (scheduleTouched ||
                                    checklistTouched ||
                                    completionTouched) {
                                  return await context.read<B>().saveTaskEdit(
                                    CalendarEvent.taskOccurrenceUpdated(
                                      taskId: baseId,
                                      occurrenceId: task.id,
                                      scheduledTime: scheduleTouched
                                          ? updatedTask.scheduledTime
                                          : null,
                                      duration: scheduleTouched
                                          ? updatedTask.duration
                                          : null,
                                      endDate: scheduleTouched
                                          ? updatedTask.endDate
                                          : null,
                                      isCompleted: completionTouched
                                          ? updatedTask.isCompleted
                                          : null,
                                      checklist: checklistTouched
                                          ? updatedTask.checklist
                                          : null,
                                      range: scheduleTouched
                                          ? scope.range
                                          : null,
                                    ),
                                  );
                                }
                                return null;
                              }
                            : null,
                        onTaskDeleted: (taskId) {
                          context.read<B>().add(
                            CalendarEvent.taskDeleted(taskId: taskId),
                          );
                        },
                      );
                    },
                  );
                },
                child: child!,
              );
            },
          );
        },
      );
    }

    if (enableInteraction && allowContextMenu) {
      tile = _SidebarContextMenuWrapper(
        actions: <AxiMenuAction>[
          ...host._sidebarContextMenuItems(task, context.watch<B>().state),
          ...?TaskTileFocus.maybeOf(context)?.actions,
        ],
        child: tile,
      );
    }

    return CalendarTaskTitleHoverReporter(
      title: task.title,
      enabled: enableInteraction && !isActive,
      child: tile,
    );
  }
}

class _SidebarWidthControl extends StatelessWidget {
  const _SidebarWidthControl({
    required this.controller,
    required this.defaultWidth,
  });

  final CalendarSidebarController controller;
  final double defaultWidth;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
    child: Row(
      children: [
        Expanded(
          child: Text(
            context.l10n.calendarSidebarWidth,
            style: context.textTheme.label,
          ),
        ),
        AxiMore(
          ghost: true,
          tooltip: context.l10n.calendarSidebarWidth,
          actions: [
            AxiMenuAction(
              key: const ('calendar-sidebar-width', 'narrow'),
              label: context.l10n.calendarSidebarWidthNarrow,
              onPressed: () => controller.adjustWidth(
                controller.state.minWidth - controller.state.width,
              ),
            ),
            AxiMenuAction(
              key: const ('calendar-sidebar-width', 'default'),
              label: context.l10n.calendarSidebarWidthDefault,
              onPressed: () => controller.resetWidth(defaultWidth),
            ),
            AxiMenuAction(
              key: const ('calendar-sidebar-width', 'wide'),
              label: context.l10n.calendarSidebarWidthWide,
              onPressed: () => controller.adjustWidth(
                controller.state.maxWidth - controller.state.width,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SidebarResizeHandle extends StatelessWidget {
  const _SidebarResizeHandle({
    required this.uiState,
    required this.onPointerDown,
    required this.onPointerMove,
    required this.onPointerUp,
    required this.onPointerCancel,
  });

  final CalendarSidebarState uiState;
  final PointerDownEventListener onPointerDown;
  final PointerMoveEventListener onPointerMove;
  final PointerUpEventListener onPointerUp;
  final PointerCancelEventListener onPointerCancel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 0,
      top: 0,
      bottom: 0,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: Listener(
          key: const ValueKey('calendar.sidebar.resizeHandle'),
          behavior: HitTestBehavior.translucent,
          onPointerDown: onPointerDown,
          onPointerMove: onPointerMove,
          onPointerUp: onPointerUp,
          onPointerCancel: onPointerCancel,
          child: AnimatedContainer(
            duration: calendarTaskSplitPreviewAnimationDuration,
            width: context.spacing.m,
            color: uiState.isResizing
                ? calendarPrimaryColor.withValues(alpha: 0.2)
                : Colors.transparent,
            child: Center(
              child: AnimatedContainer(
                duration: calendarTaskSplitPreviewAnimationDuration,
                width: uiState.isResizing
                    ? context.borderSide.width * 3
                    : context.borderSide.width * 2,
                height: uiState.isResizing
                    ? calendarTimeSlotHeight
                    : context.sizing.iconButtonTapTarget + context.spacing.xs,
                decoration: BoxDecoration(
                  color: uiState.isResizing
                      ? calendarPrimaryColor
                      : calendarBorderColor,
                  borderRadius: BorderRadius.circular(
                    context.borderSide.width * 2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickTaskInput extends StatefulWidget {
  const _QuickTaskInput({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.validator,
    required this.autovalidateMode,
    required this.onAdd,
    required this.enabled,
    required this.loading,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final FormFieldValidator<String> validator;
  final AutovalidateMode autovalidateMode;
  final ValueChanged<bool> onAdd;
  final bool enabled;
  final bool loading;

  @override
  State<_QuickTaskInput> createState() => _QuickTaskInputState();
}

class _QuickTaskInputState extends State<_QuickTaskInput> {
  bool? _titleFocusedAtPointerDown;

  void _submit({required bool restoreTitleFocus}) {
    _titleFocusedAtPointerDown = null;
    widget.onAdd(restoreTitleFocus);
  }

  void _submitFromKeyboard() {
    _submit(restoreTitleFocus: widget.focusNode.hasFocus);
  }

  void _submitFromButton() {
    _submit(
      restoreTitleFocus:
          _titleFocusedAtPointerDown ?? widget.focusNode.hasFocus,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final padding = EdgeInsets.symmetric(
      horizontal: context.spacing.m,
      vertical: context.spacing.s,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.controller,
          builder: (context, value, _) {
            final String? validationError = widget.validator(value.text);
            final bool canSubmit =
                TaskTitleValidation.validate(value.text, l10n) == null;
            final bool canAdd = canSubmit && widget.enabled && !widget.loading;
            final submitButton = Listener(
              onPointerDown: (_) {
                if (canAdd) {
                  _titleFocusedAtPointerDown = widget.focusNode.hasFocus;
                }
              },
              onPointerCancel: (_) => _titleFocusedAtPointerDown = null,
              child: context.designMode.isRefined
                  ? AxiButton.primary(
                      key: const ValueKey('calendar-main-add-task-button'),
                      loading: widget.loading,
                      onPressed: canAdd ? _submitFromButton : null,
                      trailing: widget.loading
                          ? null
                          : const TaskEnterKeyIndicator(),
                      child: Text(l10n.commonAdd),
                    )
                  : AxiIconButton(
                      key: const ValueKey('calendar-main-add-task-button'),
                      iconData: Icons.add,
                      semanticLabel: l10n.commonAdd,
                      tooltip: l10n.commonAdd,
                      loading: widget.loading,
                      onPressed: canAdd ? _submitFromButton : null,
                    ),
            );
            final field = TaskTextFormField(
              key: const ValueKey('calendar-main-task-title-input'),
              controller: widget.controller,
              focusNode: widget.focusNode,
              hintText: context.designMode.isRefined
                  ? l10n.calendarTaskEntryHint
                  : l10n.calendarTaskTitleHint,
              minLines: 1,
              maxLines: null,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              enabled: widget.enabled,
              onChanged: widget.onChanged,
              onFieldSubmitted: canAdd ? (_) => _submitFromKeyboard() : null,
              contentPadding: padding,
              validator: widget.validator,
              autovalidateMode: widget.autovalidateMode,
              errorText: widget.autovalidateMode == AutovalidateMode.always
                  ? validationError
                  : null,
              variant: context.designMode.isRefined
                  ? AxiInputVariant.outlined
                  : AxiInputVariant.ghost,
              trailingAction: context.designMode.isRefined
                  ? null
                  : submitButton,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                TaskFieldCharacterHint(controller: widget.controller),
                if (context.designMode.isRefined) ...[
                  SizedBox(height: context.spacing.s),
                  submitButton,
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PriorityToggles extends StatelessWidget {
  const _PriorityToggles({
    required this.draftController,
    required this.onImportantChanged,
    required this.onUrgentChanged,
  });

  final TaskDraftController draftController;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: draftController,
      builder: (context, _) {
        return TaskPriorityToggles(
          isImportant: draftController.isImportant,
          isUrgent: draftController.isUrgent,
          onImportantChanged: onImportantChanged,
          onUrgentChanged: onUrgentChanged,
        );
      },
    );
  }
}

class _AdvancedToggle extends StatelessWidget {
  const _AdvancedToggle({required this.uiState, required this.onPressed});

  final CalendarSidebarState uiState;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (context.designMode.isRefined) {
      return AxiDisclosureButton(
        label: l10n.calendarAdvancedLabel,
        expanded: uiState.showAdvancedOptions,
        onPressed: onPressed,
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: AxiButton.ghost(
        size: AxiButtonSize.sm,
        onPressed: onPressed,
        padding: EdgeInsets.symmetric(vertical: context.spacing.s),
        leading: Icon(
          uiState.showAdvancedOptions ? Icons.expand_less : Icons.expand_more,
          size: context.sizing.menuItemIconSize,
          color: context.colorScheme.mutedForeground,
        ),
        child: Text(
          l10n.calendarAdvancedLabel,
          style: context.textTheme.label.copyWith(
            color: context.colorScheme.mutedForeground,
          ),
        ),
      ),
    );
  }
}

class _AdvancedOptionsTransition extends StatefulWidget {
  const _AdvancedOptionsTransition({
    required this.visible,
    required this.duration,
    required this.onClosed,
    required this.child,
  });

  final bool visible;
  final Duration duration;
  final VoidCallback onClosed;
  final Widget child;

  @override
  State<_AdvancedOptionsTransition> createState() =>
      _AdvancedOptionsTransitionState();
}

class _AdvancedOptionsTransitionState extends State<_AdvancedOptionsTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  Widget? _retainedChild;
  bool _hasRetainedChild = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: widget.duration,
      reverseDuration: widget.duration,
      vsync: this,
    )..addStatusListener(_handleAnimationStatus);
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    if (widget.visible) {
      _retainedChild = widget.child;
      _hasRetainedChild = true;
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant _AdvancedOptionsTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller
      ..duration = widget.duration
      ..reverseDuration = widget.duration;

    if (widget.visible) {
      _retainedChild = widget.child;
      if (!_hasRetainedChild) {
        setState(() {
          _hasRetainedChild = true;
        });
      }
      _controller.forward();
      return;
    }

    if (oldWidget.visible) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_handleAnimationStatus)
      ..dispose();
    super.dispose();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || widget.visible) {
      return;
    }
    if (_hasRetainedChild || _retainedChild != null) {
      setState(() {
        _hasRetainedChild = false;
        _retainedChild = null;
      });
    }
    widget.onClosed();
  }

  @override
  Widget build(BuildContext context) {
    final Widget? child = _retainedChild;
    if (!_hasRetainedChild || child == null) {
      return const SizedBox.shrink();
    }
    return ClipRect(
      child: FadeTransition(
        opacity: _animation,
        child: SizeTransition(
          sizeFactor: _animation,
          alignment: AlignmentDirectional.topStart,
          child: child,
        ),
      ),
    );
  }
}

class _AdvancedOptions extends StatelessWidget {
  const _AdvancedOptions({
    required this.locationHelper,
    required this.descriptionController,
    required this.locationController,
    required this.checklistController,
    required this.draftController,
    required this.onImportantChanged,
    required this.onUrgentChanged,
    required this.onDeadlineChanged,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onScheduleCleared,
    required this.onRecurrenceChanged,
    required this.onAddToCriticalPath,
    required this.onRemindersChanged,
    required this.onReminderPermissionsRequested,
    required this.queuedPaths,
    required this.onRemoveQueuedPath,
  });

  final LocationAutocompleteHelper locationHelper;
  final TextEditingController descriptionController;
  final TextEditingController locationController;
  final TaskChecklistController checklistController;
  final TaskDraftController draftController;
  final ValueChanged<bool> onImportantChanged;
  final ValueChanged<bool> onUrgentChanged;
  final ValueChanged<DateTime?> onDeadlineChanged;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onScheduleCleared;
  final ValueChanged<RecurrenceFormValue> onRecurrenceChanged;
  final Future<void> Function() onAddToCriticalPath;
  final ValueChanged<ReminderPreferences> onRemindersChanged;
  final VoidCallback onReminderPermissionsRequested;
  final List<CalendarCriticalPath> queuedPaths;
  final ValueChanged<String> onRemoveQueuedPath;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: context.spacing.m),
        TaskFormSection(
          label: l10n.calendarPriorityLabel,
          child: _PriorityToggles(
            draftController: draftController,
            onImportantChanged: onImportantChanged,
            onUrgentChanged: onUrgentChanged,
          ),
        ),
        TaskFormSection(
          label: l10n.calendarTaskDetailsSection,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TaskDescriptionField(
                controller: descriptionController,
                labelText: context.designMode.isRefined
                    ? l10n.calendarDescriptionLabel
                    : null,
                hintText: context.designMode.isRefined
                    ? ''
                    : l10n.calendarDescriptionHint,
                validator: (value) =>
                    TaskTitleValidation.validateDescription(value, l10n),
                minLines: 2,
                maxLines: 4,
                variant: context.designMode.isRefined
                    ? AxiInputVariant.outlined
                    : AxiInputVariant.ghost,
              ),
              SizedBox(height: context.spacing.m),
              TaskLocationField(
                controller: locationController,
                labelText: context.designMode.isRefined
                    ? l10n.calendarLocationLabel
                    : null,
                hintText: context.designMode.isRefined
                    ? ''
                    : l10n.calendarLocationHint,
                variant: context.designMode.isRefined
                    ? AxiInputVariant.outlined
                    : AxiInputVariant.ghost,
                autocomplete: locationHelper,
              ),
            ],
          ),
        ),
        TaskFormSection(
          label: l10n.calendarFragmentChecklistLabel,
          child: TaskChecklist(
            controller: checklistController,
            label: l10n.calendarFragmentChecklistLabel,
            showDivider: false,
            showHeader: false,
            inputVariant: AxiInputVariant.ghost,
          ),
        ),
        AnimatedBuilder(
          animation: draftController,
          builder: (context, _) {
            return TaskFormSection(
              label: l10n.calendarScheduleLabel,
              trailing:
                  draftController.startTime != null ||
                      draftController.endTime != null
                  ? AxiButton.ghost(
                      size: AxiButtonSize.sm,
                      onPressed: onScheduleCleared,
                      child: Text(l10n.commonClear),
                    )
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AdvancedScheduleSection(
                    draftController: draftController,
                    onStartChanged: onStartChanged,
                    onEndChanged: onEndChanged,
                    onClear: onScheduleCleared,
                  ),
                  SizedBox(height: context.spacing.m),
                  TaskSectionHeader(
                    title: l10n.calendarDeadlineLabel,
                    size: TaskSectionLabelSize.small,
                  ),
                  SizedBox(height: context.spacing.s),
                  CalendarDateTimeField(
                    value: draftController.deadline,
                    onChanged: onDeadlineChanged,
                  ),
                ],
              ),
            );
          },
        ),
        AnimatedBuilder(
          animation: draftController,
          builder: (context, _) {
            if (!draftController.canHaveReminders) {
              return const SizedBox.shrink();
            }
            return TaskFormSection(
              label: l10n.calendarRemindersSection,
              child: ReminderPreferencesField(
                value: draftController.reminders,
                onChanged: (preferences, _) => onRemindersChanged(preferences),
                onPermissionRequested: onReminderPermissionsRequested,
                referenceStart: draftController.startTime,
                startAvailable: draftController.startTime != null,
                deadlineAvailable: draftController.deadline != null,
                showHeader: false,
                anchor: draftController.reminderAnchor,
                showBothAnchors: draftController.showBothReminderAnchors,
              ),
            );
          },
        ),
        TaskFormSection(
          label: l10n.calendarRepeatLabel,
          child: AnimatedBuilder(
            animation: draftController,
            builder: (context, _) {
              final referenceStart = draftController.startTime;
              return TaskRecurrenceSection(
                title: l10n.calendarRepeatLabel,
                showHeader: false,
                value: draftController.recurrence,
                intervalController:
                    draftController.recurrenceIntervalController,
                countController: draftController.recurrenceCountController,
                autovalidateMode: AutovalidateMode.always,
                onChanged: onRecurrenceChanged,
                referenceStart: referenceStart,
                fallbackWeekday:
                    referenceStart?.weekday ??
                    context.displayTimeZone.display(DateTime.now()).weekday,
                chipSpacing: context.spacing.s,
                chipRunSpacing: context.spacing.s,
                weekdaySpacing: context.spacing.m,
                advancedSectionSpacing: context.spacing.m,
                endSpacing: context.spacing.m,
                fieldGap: context.spacing.m,
                intervalSelectWidth: calendarCompactDayColumnWidth,
              );
            },
          ),
        ),
        TaskFormSection(
          label: l10n.calendarOptionalDetails,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CalendarCategoriesField(
                controller: draftController.metadata,
                headerSize: TaskSectionLabelSize.small,
              ),
              SizedBox(height: context.spacing.m),
              CalendarLinkGeoFields(
                controller: draftController.metadata,
                headerSize: TaskSectionLabelSize.small,
                inputVariant: AxiInputVariant.ghost,
              ),
            ],
          ),
        ),
        TaskFormSection(
          label: l10n.calendarFragmentCriticalPathLabel,
          child: CriticalPathMembershipControls(
            addButton: SizedBox(
              width: double.infinity,
              child: TaskSecondaryButton(
                label: l10n.calendarAddToCriticalPath,
                icon: Icons.route,
                widthBehavior: AxiButtonWidth.expand,
                onPressed: onAddToCriticalPath,
              ).withTapBounce(),
            ),
            paths: queuedPaths,
            onRemovePath: onRemoveQueuedPath,
          ),
        ),
      ],
    );
  }
}

class _AdvancedScheduleSection extends StatelessWidget {
  const _AdvancedScheduleSection({
    required this.draftController,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onClear,
  });

  final TaskDraftController draftController;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onClear;
  final TaskSectionLabelSize headerSize = TaskSectionLabelSize.small;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: draftController,
      builder: (context, _) {
        return TaskScheduleSection(
          spacing: context.spacing.s,
          headerSize: headerSize,
          showHeader: false,
          start: draftController.startTime,
          end: draftController.endTime,
          onStartChanged: onStartChanged,
          onEndChanged: onEndChanged,
          onClear: onClear,
        );
      },
    );
  }
}
