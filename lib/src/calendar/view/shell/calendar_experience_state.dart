// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/view/meeting/meeting_editor_page.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_acl.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/tasks/location_autocomplete.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/shell/calendar_navigation.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/grid/calendar_drag_payload.dart';
import 'package:axichat/src/calendar/view/tasks/quick_add_modal.dart';
import 'package:axichat/src/calendar/view/shell/calendar_drag_tab_mixin.dart';
import 'package:axichat/src/calendar/view/shell/calendar_error_banner.dart';
import 'package:axichat/src/calendar/view/grid/calendar_grid_host.dart';
import 'package:axichat/src/calendar/view/grid/calendar_grid.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/shell/calendar_keyboard_scope.dart';
import 'package:axichat/src/calendar/view/shell/calendar_loading_overlay.dart';
import 'package:axichat/src/calendar/view/shell/calendar_mobile_tab_shell.dart';
import 'package:axichat/src/calendar/view/month/calendar_month_host.dart';
import 'package:axichat/src/calendar/view/shell/calendar_scaffolds.dart';
import 'package:axichat/src/calendar/view/sidebar/calendar_sidebar_host.dart';
import 'package:axichat/src/calendar/view/sidebar/task_sidebar.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_off_grid_drag_controller.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_drag_onboarding.dart';

const bool _calendarLoadingOverlayEnabled = false;

abstract class CalendarExperienceState<
  W extends StatefulWidget,
  B extends BaseCalendarBloc
>
    extends State<W>
    with TickerProviderStateMixin, CalendarDragTabMixin {
  CalendarSizeClass? _previousLayoutSizeClass;
  late final TabController _mobileTabController;
  late final AnimationController _tasksTabPulseController;
  late final Animation<double> _tasksTabPulse;
  bool _usesMobileLayout = false;
  final GlobalKey<TaskSidebarState<B>> _sidebarKey =
      GlobalKey<TaskSidebarState<B>>();
  final CalendarTaskClipboardController _taskClipboardController =
      CalendarTaskClipboardController();
  final ValueNotifier<bool> _cancelBucketHoverNotifier = ValueNotifier<bool>(
    false,
  );
  final ValueNotifier<int> _gridDragCompletionRevision = ValueNotifier<int>(0);
  final Object _calendarShellHoverToken = Object();
  CalendarTaskOffGridDragController? _offGridDragController;
  bool _calendarShellOffGridHovering = false;
  bool _focusedCriticalPathNoticeScheduled = false;
  bool _focusedCriticalPathNoticeForceScheduled = false;
  CalendarState? _lastFocusedCriticalPathNoticeState;
  int? _lastFocusedCriticalPathNoticeTabIndex;
  String? _lastFocusedCriticalPathNoticePathId;
  String? _lastObservedFocusedCriticalPathId;
  int _calendarTaskDragTipMobileTabIndex = 0;
  CalendarTaskFocusRequest? _taskFocusRequest;
  final AxiPopoverController _quickAddController = AxiPopoverController();
  final ValueNotifier<bool> _quickAddOwnerActive = ValueNotifier(true);
  DateTime? _quickAddTime;
  Offset? _quickAddPosition;

  @protected
  CalendarSizeClass? get previousLayoutSizeClass => _previousLayoutSizeClass;

  bool get _hasMouseDevice =>
      RendererBinding.instance.mouseTracker.mouseIsConnected;

  @protected
  B get calendarBloc => context.read<B>();

  @protected
  Future<void> toggleCompletedScheduledVisibility() async {
    final hide = !context.read<SettingsCubit>().state.hideCompletedScheduled;
    final update = context.read<SettingsCubit>().setHideCompletedScheduled(
      hide,
    );
    if (context.designMode.isRefined &&
        context.read<SettingsCubit>().state.hideCompletedScheduled == hide) {
      FeedbackSystem.showExplanation(
        context,
        hide
            ? context.l10n.calendarCompletedTasksHidden
            : context.l10n.calendarCompletedTasksShown,
      );
    }
    await update;
  }

  @protected
  GlobalKey<TaskSidebarState<B>> get sidebarKey => _sidebarKey;

  @protected
  CalendarTaskClipboardController get taskClipboardController =>
      _taskClipboardController;

  @protected
  ValueNotifier<bool> get cancelBucketHoverNotifier =>
      _cancelBucketHoverNotifier;

  @protected
  ValueNotifier<int> get gridDragCompletionRevision =>
      _gridDragCompletionRevision;

  @protected
  ValueListenable<bool> get nonGridDragRegionHoverNotifier =>
      _offGridDragController ?? const AlwaysStoppedAnimation<bool>(false);

  @protected
  BuildContext get calendarModalContext;

  @protected
  bool get quickAddOwnerActive => true;

  @protected
  bool get usesCompactMonthGrid => false;

  @protected
  bool get meetingSchedulingEnabled => false;

  VoidCallback? get onOpenMeetings => null;

  @override
  void initState() {
    super.initState();
    _quickAddOwnerActive.value = quickAddOwnerActive;
    _mobileTabController = TabController(length: 2, vsync: this);
    _tasksTabPulseController = AnimationController(
      vsync: this,
      duration:
          authCompletionAnimationDuration + calendarViewTransitionDuration,
    );
    _tasksTabPulse = CurvedAnimation(
      parent: _tasksTabPulseController,
      curve: Curves.easeInOut,
    );
    _calendarTaskDragTipMobileTabIndex = _mobileTabController.index;
    _mobileTabController.addListener(_handleCalendarTaskDragTipTabChanged);
    _mobileTabController.addListener(_handleFocusedCriticalPathTabChanged);
    initCalendarDragTabMixin();
    activateFocusedCriticalPathNotice();
  }

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    _quickAddOwnerActive.value = quickAddOwnerActive;
  }

  @override
  void dispose() {
    _quickAddOwnerActive.value = false;
    _quickAddOwnerActive.dispose();
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.calendarShell,
      token: _calendarShellHoverToken,
      isActive: false,
    );
    disposeCalendarDragTabMixin();
    _mobileTabController.removeListener(_handleFocusedCriticalPathTabChanged);
    _mobileTabController.removeListener(_handleCalendarTaskDragTipTabChanged);
    _mobileTabController.dispose();
    _tasksTabPulseController.dispose();
    _taskClipboardController.dispose();
    _cancelBucketHoverNotifier.dispose();
    _gridDragCompletionRevision.dispose();
    _quickAddController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceOrnamentalMotion) {
      _updateTasksTabPulse(false);
    }
    final CalendarTaskOffGridDragController offGridDragController = context
        .read<CalendarTaskOffGridDragController>();
    if (_offGridDragController == offGridDragController) {
      return;
    }
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.calendarShell,
      token: _calendarShellHoverToken,
      isActive: false,
    );
    _offGridDragController = offGridDragController;
    if (_calendarShellOffGridHovering) {
      _offGridDragController?.setRegionActive(
        region: CalendarTaskOffGridDragRegion.calendarShell,
        token: _calendarShellHoverToken,
        isActive: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<B, CalendarState>(
      listener: (context, state) {
        handleStateChanges(context, state);
        _handleFocusedCriticalPathNoticeStateChanged(state);
      },
      builder: (context, state) {
        final CalendarResponsiveSpec spec = ResponsiveHelper.spec(context);
        final MediaQueryData mediaQuery = MediaQuery.of(context);
        final CalendarSizeClass sizeClass = resolveLayoutSizeClass(
          spec,
          mediaQuery,
        );
        _onLayoutSizeClassResolved(state, sizeClass);
        final bool usesDesktopLayout = shouldUseDesktopLayout(
          sizeClass,
          mediaQuery,
        );
        _usesMobileLayout = !usesDesktopLayout;
        onLayoutModeResolved(state, usesDesktopLayout);

        final bool highlightTasksTab =
            !usesDesktopLayout &&
            state.isSelectionMode &&
            _mobileTabController.index != 1;

        final Widget navigation = buildNavigation(
          context,
          state,
          spec,
          usesDesktopLayout,
        );
        final Widget? errorBanner = buildErrorBanner(
          context,
          state,
          spec,
          usesDesktopLayout,
        );
        final Widget sidebar = CalendarSidebarHost<B>(
          sidebarKey: _sidebarKey,
          bottomContentPadding: usesDesktopLayout || onOpenMeetings == null
              ? 0
              : context.sizing.buttonHeightRegular + context.spacing.l,
          onDragSessionStarted: _handleCalendarSidebarDragSessionStarted,
          onDragSessionEnded: _handleCalendarSidebarDragSessionEnded,
          onDragGlobalPositionChanged:
              _handleCalendarSidebarDragPositionChanged,
          onDragPayloadConsumed: _handleCalendarDragPayloadConsumed,
          onNonGridDragRegionHoverChanged:
              _handleCalendarNonGridDragRegionHoverChanged,
          taskClipboardController: _taskClipboardController,
          onFocusTask: _focusCalendarTask,
        );
        final bool isMonthView = state.viewMode == CalendarView.month;
        final Widget calendarSurface = isMonthView
            ? CalendarMonthHost<B>(
                state: state,
                compactGrid: usesCompactMonthGrid,
                onEvent: (event) => context.read<B>().add(event),
              )
            : CalendarGridHost<B>(
                meetingSchedulingEnabled: meetingSchedulingEnabled,
                state: state,
                focusRequest: _taskFocusRequest,
                onFocusRequestHandled: _clearTaskFocusRequest,
                onEvent: (event) => context.read<B>().add(event),
                onEmptySlotTapped: _onEmptySlotTapped,
                onQuickAddTask: _showQuickAddTask,
                onQuickAddMeeting: meetingSchedulingEnabled
                    ? _showQuickAddMeeting
                    : null,
                onTaskDragEnd: _onTaskDragEnd,
                onDragSessionStarted: _handleCalendarGridDragSessionStarted,
                onDragGlobalPositionChanged:
                    _handleCalendarGridDragPositionChanged,
                onDragSessionEnded: _handleCalendarGridDragSessionEnded,
                cancelBucketHoverNotifier: _cancelBucketHoverNotifier,
                nonGridDragRegionHoverNotifier: nonGridDragRegionHoverNotifier,
                composeWindowDragRegionHoverNotifier:
                    _offGridDragController?.listenableFor(
                      CalendarTaskOffGridDragRegion.composeWindow,
                    ) ??
                    const AlwaysStoppedAnimation<bool>(false),
                dragCompletionRevision: _gridDragCompletionRevision,
                taskClipboardController: _taskClipboardController,
              );
        final Widget dragTargets = isMonthView
            ? const SizedBox.shrink()
            : buildDragEdgeTargets();
        final double tabSwitcherBottomInset = resolveTabSwitcherBottomInset(
          context,
          mediaQuery,
          usesDesktopLayout,
        );
        final double cancelBucketBottomInset = resolveCancelBucketBottomInset(
          context,
          mediaQuery,
          usesDesktopLayout,
        );
        final Widget tabSwitcher = usesDesktopLayout
            ? const SizedBox.shrink()
            : buildDragAwareTabBar(
                context: context,
                bottomInset: tabSwitcherBottomInset,
                scheduleTabLabel: buildScheduleTabLabel(context),
                tasksTabLabel: buildTasksTabLabel(
                  context,
                  highlightTasksTab,
                  _tasksTabPulse,
                ),
              );
        final Widget cancelBucket = usesDesktopLayout
            ? const SizedBox.shrink()
            : buildDragCancelBucket(
                context: context,
                bottomInset: cancelBucketBottomInset,
              );
        final Widget mobileTabShell = usesDesktopLayout
            ? const SizedBox.shrink()
            : buildMobileTabShell(context, tabSwitcher, cancelBucket);
        final Widget? desktopTopHeader = buildDesktopTopHeader(
          navigation,
          errorBanner,
        );
        final Widget? desktopBodyHeader = buildDesktopBodyHeader(
          navigation,
          errorBanner,
        );
        final Widget layout = _CalendarExperienceLayout(
          usesDesktopLayout: usesDesktopLayout,
          desktopTopHeader: desktopTopHeader,
          desktopBodyHeader: desktopBodyHeader,
          sidebar: usesDesktopLayout || onOpenMeetings == null
              ? sidebar
              : Scaffold(
                  backgroundColor: context.colorScheme.background,
                  floatingActionButtonAnimator: context.reduceOrnamentalMotion
                      ? FloatingActionButtonAnimator.noAnimation
                      : const AxiFabAnimator(),
                  body: sidebar,
                  floatingActionButton:
                      context.designMode.isRefined &&
                          MediaQuery.viewInsetsOf(context).bottom > 0
                      ? null
                      : AxiFab(
                          text: context.l10n.meetingsTitle,
                          iconData: Icons.groups_outlined,
                          onPressed: onOpenMeetings,
                        ),
                ),
          calendarGrid: AxiContextMenu(
            controller: _quickAddController,
            anchor: _quickAddPosition == null
                ? null
                : ShadGlobalAnchor(_quickAddPosition!),
            items: [
              AxiMenu(
                actions: [
                  if (_quickAddTime case final time?) ...[
                    AxiMenuAction(
                      key: 'quick-add-task',
                      label: context.l10n.meetingTypeTask,
                      icon: Icons.check_box_outlined,
                      onPressed: () {
                        _quickAddController.hide();
                        _showQuickAddTask(time);
                      },
                    ),
                    if (meetingSchedulingEnabled)
                      AxiMenuAction(
                        key: 'quick-add-meeting',
                        label: context.l10n.meetingTypeMeeting,
                        icon: Icons.groups_outlined,
                        onPressed: () {
                          _quickAddController.hide();
                          _showQuickAddMeeting(time);
                        },
                      ),
                  ],
                ],
              ),
            ],
            child: calendarSurface,
          ),
          dragOverlay: dragTargets,
          mobileTabShell: mobileTabShell,
          tabController: _mobileTabController,
          safeAreaTop: useMobileSafeAreaTop,
          safeAreaBottom: useMobileSafeAreaBottom,
          headerBuilder: (context, showingPrimary) => buildMobileHeader(
            context,
            state,
            showingPrimary,
            navigation,
            errorBanner,
          ),
        );
        final String? taskDragTipAccountJid = calendarTaskDragTipAccountJid;
        final Set<CalendarTaskDragTipSource> taskDragTipSources =
            calendarTaskDragTipVisibleSources(
              usesDesktopLayout: usesDesktopLayout,
              mobileTabIndex: _calendarTaskDragTipMobileTabIndex,
            );
        final Object taskDragTipRescanIdentity =
            calendarTaskDragTipRescanIdentity(state, taskDragTipSources);
        final Widget onboardingLayout = CalendarTaskDragTipHost(
          accountJid: taskDragTipAccountJid,
          enabled:
              calendarTaskDragTipActive &&
              !isMonthView &&
              taskDragTipAccountJid != null,
          visibleSources: taskDragTipSources,
          rescanIdentity: taskDragTipRescanIdentity,
          dragActive: isAnyDragActive,
          alwaysShow: false,
          child: layout,
        );
        _updateTasksTabPulse(highlightTasksTab);
        final Color surfaceColor = resolveSurfaceColor(context);
        final bool resizeForKeyboard = shouldResizeForKeyboard(
          usesDesktopLayout,
        );

        return SizedBox.expand(
          child: ColoredBox(
            color: surfaceColor,
            child: CalendarKeyboardScope(
              autofocus: calendarKeyboardAutofocus,
              enabled: calendarKeyboardEnabled,
              canUndo: state.canUndo,
              canRedo: state.canRedo,
              onUndo: () =>
                  context.read<B>().add(const CalendarEvent.undoRequested()),
              onRedo: () =>
                  context.read<B>().add(const CalendarEvent.redoRequested()),
              onNavigatePrevious: () => _handleKeyboardNavigate(state, -1),
              onNavigateNext: () => _handleKeyboardNavigate(state, 1),
              onJumpToToday: () => _handleKeyboardJumpToToday(state),
              onCancelDrag: isAnyDragActive ? _handleKeyboardCancelDrag : null,
              child: wrapWithTaskFeedback(
                context,
                Scaffold(
                  backgroundColor: surfaceColor,
                  resizeToAvoidBottomInset: resizeForKeyboard,
                  body: Stack(
                    children: [
                      buildScaffoldBody(
                        context,
                        state,
                        usesDesktopLayout,
                        onboardingLayout,
                      ),
                      if (shouldShowLoadingOverlay(state))
                        buildLoadingOverlay(context),
                      if (showOperationOverlay)
                        const Material(
                          type: MaterialType.transparency,
                          child: OperationOverlay(),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @protected
  String? get calendarTaskDragTipAccountJid => null;

  @protected
  bool get calendarTaskDragTipActive => true;

  @protected
  Object calendarTaskDragTipRescanIdentity(
    CalendarState state,
    Set<CalendarTaskDragTipSource> visibleSources,
  ) {
    final sourceNames = visibleSources.map((source) => source.name).toList()
      ..sort();
    final gridTasks = switch (state.viewMode) {
      CalendarView.day => state.tasksForDate(
        DateTime(
          state.selectedDate.year,
          state.selectedDate.month,
          state.selectedDate.day,
        ),
      ),
      CalendarView.week => state.tasksForSelectedWeek,
      CalendarView.month => const <CalendarTask>[],
    };
    final gridTaskIds = gridTasks.map((task) => task.id).toList()..sort();
    final selectedDate = state.viewMode == CalendarView.week
        ? state.weekStart
        : DateTime(
            state.selectedDate.year,
            state.selectedDate.month,
            state.selectedDate.day,
          );
    return (
      viewMode: state.viewMode,
      selectedDate: selectedDate,
      selectedDayIndex: state.selectedDayIndex,
      focusedCriticalPathId: state.focusedCriticalPathId,
      visibleSources: sourceNames.join('|'),
      gridTaskIds: gridTaskIds.join('|'),
    );
  }

  @protected
  bool get focusedCriticalPathNoticeActive => true;

  @protected
  void activateFocusedCriticalPathNotice() {
    if (!focusedCriticalPathNoticeActive) {
      return;
    }
    final String? focusedPathId = calendarBloc.state.focusedCriticalPathId;
    _lastObservedFocusedCriticalPathId = focusedPathId;
    if (focusedPathId != null) {
      scheduleFocusedCriticalPathNotice(force: true);
    }
  }

  @protected
  void scheduleFocusedCriticalPathNotice({required bool force}) {
    if (!focusedCriticalPathNoticeActive) {
      return;
    }
    _focusedCriticalPathNoticeForceScheduled =
        _focusedCriticalPathNoticeForceScheduled || force;
    if (_focusedCriticalPathNoticeScheduled) {
      return;
    }
    _focusedCriticalPathNoticeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final bool scheduledForce = _focusedCriticalPathNoticeForceScheduled;
      _focusedCriticalPathNoticeScheduled = false;
      _focusedCriticalPathNoticeForceScheduled = false;
      _showFocusedCriticalPathNotice(force: scheduledForce);
    });
  }

  void _handleFocusedCriticalPathTabChanged() {
    if (_mobileTabController.indexIsChanging) {
      return;
    }
    scheduleFocusedCriticalPathNotice(force: false);
  }

  void _handleCalendarTaskDragTipTabChanged() {
    if (_mobileTabController.indexIsChanging) {
      return;
    }
    final int tabIndex = _mobileTabController.index;
    if (_calendarTaskDragTipMobileTabIndex == tabIndex) {
      return;
    }
    setState(() {
      _calendarTaskDragTipMobileTabIndex = tabIndex;
    });
  }

  void _handleFocusedCriticalPathNoticeStateChanged(CalendarState state) {
    final CalendarState? previousState = _lastFocusedCriticalPathNoticeState;
    _lastFocusedCriticalPathNoticeState = state;
    final String? focusedPathId = state.focusedCriticalPathId;
    if (_lastObservedFocusedCriticalPathId != focusedPathId) {
      _lastObservedFocusedCriticalPathId = focusedPathId;
      if (focusedPathId != null) {
        scheduleFocusedCriticalPathNotice(force: true);
      }
    }

    if (previousState?.isCriticalPathMutating == true &&
        !state.isCriticalPathMutating &&
        state.focusedCriticalPath != null &&
        state.criticalPathMutationError == null &&
        (state.lastCreatedCriticalPathId != null ||
            state.lastCriticalPathTaskAddedPathId != null)) {
      scheduleFocusedCriticalPathNotice(force: true);
    }
  }

  void _showFocusedCriticalPathNotice({required bool force}) {
    if (!focusedCriticalPathNoticeActive) {
      return;
    }
    final CalendarState state = calendarBloc.state;
    final CalendarCriticalPath? focusedPath = state.focusedCriticalPath;
    if (focusedPath == null) {
      _lastObservedFocusedCriticalPathId = state.focusedCriticalPathId;
      _lastFocusedCriticalPathNoticePathId = null;
      return;
    }
    _lastObservedFocusedCriticalPathId = focusedPath.id;
    final int tabIndex = _mobileTabController.index;
    if (!force &&
        _lastFocusedCriticalPathNoticePathId == focusedPath.id &&
        _lastFocusedCriticalPathNoticeTabIndex == tabIndex) {
      return;
    }
    _lastFocusedCriticalPathNoticePathId = focusedPath.id;
    _lastFocusedCriticalPathNoticeTabIndex = tabIndex;
    final void Function(CalendarEvent) dispatchCalendarEvent = calendarBloc.add;
    FeedbackSystem.showExplanation(
      context,
      context.l10n.calendarCriticalPathFocusedNotice(focusedPath.name),
      actionLabel: context.l10n.calendarCriticalPathUnfocus,
      onAction: () {
        if (!mounted) return;
        dispatchCalendarEvent(
          CalendarEvent.criticalPathUnfocused(pathId: focusedPath.id),
        );
      },
    );
  }

  Future<void> _onEmptySlotTapped(DateTime time, Offset position) async {
    if (!meetingSchedulingEnabled) {
      _showQuickAddTask(time);
      return;
    }
    if (resolveCommandSurface(context) == CommandSurface.sheet) {
      final choice = await showFadeScaleDialog<CalendarQuickAddKind>(
        context: calendarModalContext,
        useRootNavigator: true,
        builder: (_) => CalendarQuickAddDialog(time: time),
      );
      if (!mounted || choice == null) return;
      switch (choice) {
        case CalendarQuickAddKind.task:
          _showQuickAddTask(time);
        case CalendarQuickAddKind.meeting:
          _showQuickAddMeeting(time);
      }
      return;
    }
    setState(() {
      _quickAddTime = time;
      _quickAddPosition = position;
    });
    _quickAddController.show();
  }

  void _showQuickAddMeeting(DateTime time) {
    showMeetingQuickAddModal(
      calendarModalContext,
      seed: MeetingEditorSeed(
        prefilledStart: time,
        collection: calendarBloc.state.model.collection,
      ),
      locate: context.read,
    );
  }

  void _onTaskDragEnd(CalendarTask task, DateTime newTime) {
    final CalendarTask normalized = task.normalizedForInteraction(newTime);
    calendarBloc.commitTaskInteraction(normalized);
  }

  void _showQuickAddTask(DateTime prefilledTime) {
    final LocationAutocompleteHelper helper =
        LocationAutocompleteHelper.fromState(calendarBloc.state);
    showQuickAddModal(
      context: calendarModalContext,
      ownerActive: _quickAddOwnerActive,
      prefilledDateTime: prefilledTime,
      locationHelper: helper,
      locateCalendarBloc: () => calendarBloc,
      onTaskAdded: (task, queuedCriticalPathIds) => calendarBloc.createTask(
        task,
        queuedCriticalPathIds: queuedCriticalPathIds,
      ),
    );
  }

  void _handleCalendarGridDragSessionStarted() {
    _setCalendarShellOffGridHover(false);
    _handleCalendarDragSessionStarted();
    _sidebarKey.currentState?.handleExternalGridDragStarted(
      isTouchMode: !_hasMouseDevice,
    );
  }

  void _handleCalendarGridDragPositionChanged(Offset globalPosition) {
    _handleCalendarDragPositionChanged(globalPosition);
    _sidebarKey.currentState?.handleExternalGridDragPosition(globalPosition);
  }

  void _handleCalendarGridDragSessionEnded() {
    _setCalendarShellOffGridHover(false);
    _handleCalendarDragSessionEnded();
    _sidebarKey.currentState?.handleExternalGridDragEnded();
  }

  void _handleCalendarSidebarDragSessionStarted() {
    _setCalendarShellOffGridHover(false);
    _handleCalendarDragSessionStarted();
  }

  void _handleCalendarSidebarDragPositionChanged(Offset globalPosition) {
    _handleCalendarDragPositionChanged(globalPosition);
  }

  void _handleCalendarSidebarDragSessionEnded() {
    _setCalendarShellOffGridHover(false);
    _handleCalendarDragSessionEnded();
  }

  void _handleCalendarNonGridDragRegionHoverChanged(bool isHovering) {
    _setCalendarShellOffGridHover(isHovering);
  }

  void _handleCalendarDragPayloadConsumed(CalendarDragPayload payload) {
    _setCalendarShellOffGridHover(false);
    _gridDragCompletionRevision.value += 1;
  }

  void _setCalendarShellOffGridHover(bool isHovering) {
    _calendarShellOffGridHovering = isHovering;
    _offGridDragController?.setRegionActive(
      region: CalendarTaskOffGridDragRegion.calendarShell,
      token: _calendarShellHoverToken,
      isActive: isHovering,
    );
  }

  void _handleCalendarDragSessionStarted() {
    onCalendarDragSessionStarted();
    handleGridDragSessionStarted();
  }

  void _handleCalendarDragPositionChanged(Offset globalPosition) {
    onCalendarDragPositionChanged(globalPosition);
    handleGridDragPositionChanged(globalPosition);
  }

  void _handleCalendarDragSessionEnded() {
    onCalendarDragSessionEnded();
    handleGridDragSessionEnded();
  }

  void _handleKeyboardCancelDrag() {
    handleKeyboardCancelBucket();
  }

  void _focusCalendarTask(CalendarTask task) {
    final target = calendarBloc.state.model.resolveTaskInstance(task.id);
    final anchor = target?.scheduledTime;
    if (target == null || anchor == null) return;
    setState(() {
      _taskFocusRequest = CalendarTaskFocusRequest(
        taskId: target.id,
        anchor: anchor,
        origin: FocusManager.instance.primaryFocus,
      );
    });
    calendarBloc.add(CalendarEvent.dayViewSelected(date: anchor));
    if (_usesMobileLayout) _mobileTabController.index = 0;
  }

  void _clearTaskFocusRequest(CalendarTaskFocusRequest request) {
    if (!identical(_taskFocusRequest, request)) return;
    setState(() => _taskFocusRequest = null);
  }

  void _updateTasksTabPulse(bool shouldPulse) {
    if (shouldPulse && !context.reduceOrnamentalMotion) {
      if (!_tasksTabPulseController.isAnimating) {
        _tasksTabPulseController.repeat(reverse: true);
      }
    } else {
      if (_tasksTabPulseController.isAnimating ||
          _tasksTabPulseController.value != 0) {
        _tasksTabPulseController.stop();
        _tasksTabPulseController.reset();
      }
    }
  }

  @override
  TabController get mobileTabController => _mobileTabController;

  @override
  void onMobileCalendarTabSelected(int index) {
    final CalendarAlertBadgeBucket? bucket = switch (index) {
      0 => CalendarAlertBadgeBucket.scheduled,
      1 => CalendarAlertBadgeBucket.unscheduled,
      _ => null,
    };
    if (bucket == null) {
      return;
    }
    calendarBloc.add(
      CalendarEvent.alertBadgesAcknowledged(
        bucket: bucket,
        now: DateTime.now(),
      ),
    );
  }

  @override
  bool get isDragSwitcherEnabled => _usesMobileLayout;

  @override
  void onCancelBucketHoverChanged(bool isHovering) {
    _cancelBucketHoverNotifier.value = isHovering;
  }

  @override
  void onDragCancelRequested(CalendarDragPayload payload) {
    final CalendarTask restored = restoreTaskFromPayload(payload);
    calendarBloc.add(CalendarEvent.taskUpdated(task: restored));
    _handleCalendarDragPayloadConsumed(payload);
    FeedbackSystem.showInfo(context, context.l10n.calendarDragCanceled);
  }

  @override
  void onDragDayShiftRequested(int deltaDays) {
    final DateTime selected = calendarBloc.state.selectedDate;
    calendarBloc.add(
      CalendarEvent.dateSelected(date: selected.add(Duration(days: deltaDays))),
    );
  }

  @protected
  void onCalendarDragSessionStarted() {}

  @protected
  void onCalendarDragPositionChanged(Offset globalPosition) {}

  @protected
  void onCalendarDragSessionEnded() {}

  void handleStateChanges(BuildContext context, CalendarState state);

  void onLayoutModeResolved(CalendarState state, bool usesDesktopLayout) {}

  @protected
  bool get calendarKeyboardAutofocus => true;

  @protected
  bool get calendarKeyboardEnabled => true;

  @protected
  FocusNode? get navigationDateFocusNode => null;

  @protected
  Widget buildNavigation(
    BuildContext context,
    CalendarState state,
    CalendarResponsiveSpec spec,
    bool usesDesktopLayout,
  ) {
    final VoidCallback? searchAction = buildNavigationSearchAction(
      context,
      state,
      usesDesktopLayout,
    );
    final CalendarChatAcl? chatAcl = buildNavigationChatAcl(state);
    final String? chatTitle = buildNavigationChatTitle(state);
    final Widget base = CalendarNavigation(
      state: state,
      dateFocusNode: navigationDateFocusNode,
      sidebarVisible: usesDesktopLayout,
      leadingActions: buildNavigationLeadingActions(
        context,
        state,
        usesDesktopLayout,
      ),
      trailingActions: buildNavigationTrailingActions(
        context,
        state,
        usesDesktopLayout,
      ),
      onDateSelected: (date) =>
          calendarBloc.add(CalendarEvent.dateSelected(date: date)),
      onViewChanged: (view) =>
          calendarBloc.add(CalendarEvent.viewChanged(view: view)),
      onErrorCleared: () =>
          calendarBloc.add(const CalendarEvent.errorCleared()),
      onUndo: () => calendarBloc.add(const CalendarEvent.undoRequested()),
      onRedo: () => calendarBloc.add(const CalendarEvent.redoRequested()),
      canUndo: state.canUndo,
      canRedo: state.canRedo,
      onSearchRequested: searchAction,
      chatAcl: chatAcl,
      chatTitle: chatTitle,
      onLayoutStateChanged: buildNavigationLayoutStateListener(
        context,
        state,
        usesDesktopLayout,
      ),
    );
    final EdgeInsets? padding = navigationPadding(spec, usesDesktopLayout);
    if (padding == null) {
      return base;
    }
    return Padding(padding: padding, child: base);
  }

  EdgeInsets? navigationPadding(
    CalendarResponsiveSpec spec,
    bool usesDesktopLayout,
  ) => null;

  @protected
  CalendarChatAcl? buildNavigationChatAcl(CalendarState state) => null;

  @protected
  String? buildNavigationChatTitle(CalendarState state) => null;

  @protected
  Widget? buildNavigationLeadingActions(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) => null;

  @protected
  Widget? buildNavigationTrailingActions(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) => null;

  @protected
  VoidCallback? buildNavigationSearchAction(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) => null;

  @protected
  ValueChanged<CalendarNavigationLayoutState>?
  buildNavigationLayoutStateListener(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) => null;

  Widget? buildErrorBanner(
    BuildContext context,
    CalendarState state,
    CalendarResponsiveSpec spec,
    bool usesDesktopLayout,
  ) {
    if (state.error == null) {
      return null;
    }
    return CalendarErrorBanner(
      margin: errorBannerMargin(spec, usesDesktopLayout),
      error: state.error!,
      onRetry: () => calendarBloc.add(const CalendarEvent.errorCleared()),
      onDismiss: () => calendarBloc.add(const CalendarEvent.errorCleared()),
    );
  }

  EdgeInsets? errorBannerMargin(
    CalendarResponsiveSpec spec,
    bool usesDesktopLayout,
  ) => null;

  Widget buildScheduleTabLabel(BuildContext context) {
    return AxiNowTicker(
      interval: calendarClockTickInterval,
      builder: (context, nowListenable) {
        return ValueListenableBuilder<DateTime>(
          valueListenable: nowListenable,
          builder: (context, now, _) {
            final scheduledAlertsCount = context
                .watch<B>()
                .state
                .alertBadgeCounts(now)
                .scheduled;
            return _CalendarBottomNavBadgeIcon(
              iconData: LucideIcons.calendarClock,
              badgeCount: scheduledAlertsCount,
              iconSize: context.sizing.iconButtonIconSize + context.spacing.xxs,
            );
          },
        );
      },
    );
  }

  double resolveTabSwitcherBottomInset(
    BuildContext context,
    MediaQueryData mediaQuery,
    bool usesDesktopLayout,
  ) {
    return _keyboardAdjustedBottomInset(mediaQuery);
  }

  double resolveCancelBucketBottomInset(
    BuildContext context,
    MediaQueryData mediaQuery,
    bool usesDesktopLayout,
  ) {
    return _keyboardAdjustedBottomInset(mediaQuery);
  }

  double _keyboardAdjustedBottomInset(MediaQueryData mediaQuery) {
    return mediaQuery.viewInsets.bottom > 0 ? 0 : mediaQuery.viewPadding.bottom;
  }

  Widget buildTasksTabLabel(
    BuildContext context,
    bool highlight,
    Animation<double> animation,
  ) {
    return AxiNowTicker(
      interval: calendarClockTickInterval,
      builder: (context, nowListenable) {
        return ValueListenableBuilder<DateTime>(
          valueListenable: nowListenable,
          builder: (context, now, _) {
            final unscheduledAlertsCount = context
                .watch<B>()
                .state
                .alertBadgeCounts(now)
                .unscheduled;
            final colors = context.colorScheme;
            final iconSize =
                context.sizing.iconButtonIconSize + context.spacing.xxs;
            final baseIcon = _CalendarBottomNavBadgeIcon(
              iconData: LucideIcons.squareCheck,
              badgeCount: unscheduledAlertsCount,
              iconSize: iconSize,
            );
            if (!highlight) {
              return baseIcon;
            }
            return AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = animation.value;
                final iconColor = Color.lerp(
                  colors.foreground,
                  colors.primary,
                  t,
                )!;
                return Transform.scale(
                  scale: 1 + (0.12 * t),
                  child: IconTheme.merge(
                    data: IconThemeData(color: iconColor, size: iconSize),
                    child: baseIcon,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  CalendarMobileTabShell buildMobileTabShell(
    BuildContext context,
    Widget tabSwitcher,
    Widget cancelBucket,
  );

  Widget? buildDesktopTopHeader(Widget navigation, Widget? errorBanner);

  Widget? buildDesktopBodyHeader(Widget navigation, Widget? errorBanner);

  Widget buildMobileHeader(
    BuildContext context,
    CalendarState state,
    bool showingPrimary,
    Widget navigation,
    Widget? errorBanner,
  );

  Widget buildScaffoldBody(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
    Widget layout,
  );

  Widget buildLoadingOverlay(BuildContext context) =>
      const CalendarLoadingOverlay();

  bool get showOperationOverlay => false;

  bool shouldShowLoadingOverlay(CalendarState state) =>
      _calendarLoadingOverlayEnabled &&
      state.isLoading &&
      state.model.tasks.isEmpty &&
      state.model.dayEvents.isEmpty;

  Widget wrapWithTaskFeedback(BuildContext context, Widget child) => child;

  Color resolveSurfaceColor(BuildContext context);

  bool shouldResizeForKeyboard(bool usesDesktopLayout) => usesDesktopLayout;

  bool get useMobileSafeAreaTop => false;

  bool get useMobileSafeAreaBottom => false;

  String get dragLogTag;

  bool shouldUseDesktopLayout(
    CalendarSizeClass sizeClass,
    MediaQueryData mediaQuery,
  );

  CalendarSizeClass resolveLayoutSizeClass(
    CalendarResponsiveSpec spec,
    MediaQueryData mediaQuery,
  ) => _resolveSizeClass(spec, mediaQuery);

  CalendarSizeClass _resolveSizeClass(
    CalendarResponsiveSpec spec,
    MediaQueryData mediaQuery,
  ) {
    final CalendarSizeClass base = spec.sizeClass;
    final bool landscapeCompactDevice =
        mediaQuery.orientation == Orientation.landscape &&
        mediaQuery.size.shortestSide < compactDeviceBreakpoint;
    if (landscapeCompactDevice && base == CalendarSizeClass.expanded) {
      return CalendarSizeClass.medium;
    }
    return base;
  }

  void _handleKeyboardNavigate(CalendarState state, int steps) {
    final DateTime nextDate = _shiftedDate(state, steps);
    calendarBloc.add(CalendarEvent.dateSelected(date: nextDate));
  }

  void _handleKeyboardJumpToToday(CalendarState state) {
    calendarBloc.add(CalendarEvent.dateSelected(date: DateTime.now()));
  }

  void _onLayoutSizeClassResolved(
    CalendarState state,
    CalendarSizeClass sizeClass,
  ) {
    if (defaultTargetPlatform.isMobile) {
      _previousLayoutSizeClass = sizeClass;
      return;
    }
    final CalendarSizeClass? previousSizeClass = _previousLayoutSizeClass;
    final bool shouldPromoteDayToWeek = switch ((
      previousSizeClass,
      sizeClass,
    )) {
      (CalendarSizeClass.compact, CalendarSizeClass.medium) => true,
      (CalendarSizeClass.medium, CalendarSizeClass.expanded) => true,
      _ => false,
    };
    if (shouldPromoteDayToWeek &&
        state.viewMode == CalendarView.day &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || calendarBloc.state.viewMode != CalendarView.day) return;
        calendarBloc.add(
          const CalendarEvent.viewChanged(view: CalendarView.week),
        );
      });
    }
    _previousLayoutSizeClass = sizeClass;
  }

  DateTime _shiftedDate(CalendarState state, int steps) {
    final DateTime base = state.selectedDate;
    switch (state.viewMode) {
      case CalendarView.day:
        return base.add(Duration(days: steps));
      case CalendarView.week:
        return base.add(Duration(days: 7 * steps));
      case CalendarView.month:
        final DateTime targetMonth = DateTime(base.year, base.month + steps, 1);
        final int maxDay = DateTime(
          targetMonth.year,
          targetMonth.month + 1,
          0,
        ).day;
        final int clampedDay = base.day.clamp(1, maxDay).toInt();
        return DateTime(targetMonth.year, targetMonth.month, clampedDay);
    }
  }
}

enum CalendarQuickAddKind { task, meeting }

class CalendarQuickAddDialog extends StatelessWidget {
  const CalendarQuickAddDialog({super.key, required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) => AxiDialog(
    title: Text(context.l10n.calendarQuickAddTitle),
    description: Text(TimeFormatter.formatFriendlyDateTime(context.l10n, time)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AxiListButton(
          leading: Icon(
            Icons.check_box_outlined,
            size: context.sizing.menuItemIconSize,
          ),
          onPressed: () => Navigator.of(context).pop(CalendarQuickAddKind.task),
          child: Text(context.l10n.meetingTypeTask),
        ),
        SizedBox(height: context.spacing.xs),
        AxiListButton(
          leading: Icon(
            Icons.groups_outlined,
            size: context.sizing.menuItemIconSize,
          ),
          onPressed: () =>
              Navigator.of(context).pop(CalendarQuickAddKind.meeting),
          child: Text(context.l10n.meetingTypeMeeting),
        ),
      ],
    ),
  );
}

class _CalendarBottomNavBadgeIcon extends StatelessWidget {
  const _CalendarBottomNavBadgeIcon({
    required this.iconData,
    required this.badgeCount,
    required this.iconSize,
  });

  final IconData iconData;
  final int badgeCount;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final badgeDiameter = context.sizing.iconButtonIconSize;
    final Color iconColor =
        IconTheme.of(context).color ?? context.colorScheme.foreground;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(iconData, color: iconColor, size: iconSize),
        if (badgeCount > 0)
          PositionedDirectional(
            top: -spacing.s,
            end: -spacing.s,
            child: AxiCountBadge(count: badgeCount, diameter: badgeDiameter),
          ),
      ],
    );
  }
}

class _CalendarExperienceLayout extends StatelessWidget {
  const _CalendarExperienceLayout({
    required this.usesDesktopLayout,
    required this.desktopTopHeader,
    required this.desktopBodyHeader,
    required this.sidebar,
    required this.calendarGrid,
    required this.dragOverlay,
    required this.mobileTabShell,
    required this.tabController,
    required this.safeAreaTop,
    required this.safeAreaBottom,
    required this.headerBuilder,
  });

  final bool usesDesktopLayout;
  final Widget? desktopTopHeader;
  final Widget? desktopBodyHeader;
  final Widget sidebar;
  final Widget calendarGrid;
  final Widget dragOverlay;
  final Widget mobileTabShell;
  final TabController tabController;
  final bool safeAreaTop;
  final bool safeAreaBottom;
  final Widget Function(BuildContext context, bool showingPrimary)
  headerBuilder;

  @override
  Widget build(BuildContext context) {
    if (usesDesktopLayout) {
      return CalendarDesktopSplitScaffold(
        topHeader: desktopTopHeader,
        bodyHeader: desktopBodyHeader,
        sidebar: sidebar,
        content: calendarGrid,
      );
    }
    return CalendarMobileSplitScaffold(
      tabController: tabController,
      primaryPane: calendarGrid,
      secondaryPane: sidebar,
      dragOverlay: dragOverlay,
      tabBar: mobileTabShell,
      safeAreaTop: safeAreaTop,
      safeAreaBottom: safeAreaBottom,
      headerBuilder: headerBuilder,
    );
  }
}
