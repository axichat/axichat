// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/notifications/view/operation_overlay.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/meeting_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/meeting/meetings_page.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/shell/calendar_navigation.dart';
import 'package:axichat/src/calendar/view/shell/calendar_modal_scope.dart';
import 'package:axichat/src/calendar/view/shell/calendar_sync_warning_feedback.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_search.dart';
import 'package:axichat/src/calendar/view/shell/calendar_experience_state.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/sync_controls.dart';
import 'package:axichat/src/calendar/view/sidebar/task_sidebar.dart';
import 'package:axichat/src/calendar/view/grid/calendar_hover_title_scope.dart';
import 'package:axichat/src/calendar/view/shell/calendar_mobile_tab_shell.dart';

@immutable
class CalendarBottomDragSession {
  const CalendarBottomDragSession({this.pointer, this.sourceTab});

  final Offset? pointer;
  final int? sourceTab;
}

class CalendarWidget extends StatefulWidget {
  const CalendarWidget({
    super.key,
    this.active = true,
    this.mobileTabIndex,
    this.animateMobileTabChanges = true,
    this.mobileTabChangeDuration = baseAnimationDuration,
    this.surfacePopEnabled = true,
    this.meetingSchedulingEnabled = false,
    this.onMobileTabIndexChanged,
    this.bottomDragSession,
  });

  final bool active;
  final int? mobileTabIndex;
  final bool animateMobileTabChanges;
  final Duration mobileTabChangeDuration;
  final bool surfacePopEnabled;
  final bool meetingSchedulingEnabled;
  final ValueChanged<int>? onMobileTabIndexChanged;
  final ValueNotifier<CalendarBottomDragSession?>? bottomDragSession;

  @override
  State<CalendarWidget> createState() => _CalendarWidgetState();
}

class CalendarNavSurface extends StatelessWidget {
  const CalendarNavSurface({super.key, required this.child});

  final Widget child;

  static Color backgroundColor(BuildContext context) {
    final scheme = context.colorScheme;
    return context.brightness == Brightness.dark
        ? scheme.card
        : calendarSidebarBackgroundColor;
  }

  @override
  Widget build(BuildContext context) {
    final Color color = backgroundColor(context);
    return ColoredBox(
      color: color,
      child: SizedBox(width: double.infinity, child: child),
    );
  }
}

const String _calendarSurfacePageId = 'calendar-surface';
const ValueKey<String> _calendarSurfacePageKey = ValueKey<String>(
  _calendarSurfacePageId,
);
const bool _calendarSurfacePopEnabledDefault = true;

class _CalendarWidgetState
    extends CalendarExperienceState<CalendarWidget, CalendarBloc> {
  @override
  bool get meetingSchedulingEnabled => widget.meetingSchedulingEnabled;

  @override
  VoidCallback get onOpenMeetings =>
      () => showMeetingsPage(context);

  bool _initialLayoutSyncDone = false;
  bool _mobileInitialScrollSynced = false;
  late final CalendarHoverTitleController _hoverTitleController =
      CalendarHoverTitleController();
  late final GlobalKey _calendarModalAnchorKey = GlobalKey(
    debugLabel: 'calendar-modal-anchor',
  );
  late final GlobalKey<NavigatorState> _calendarNavigatorKey =
      GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    mobileTabController.addListener(_handleMobileTabIndexChanged);
    _syncMobileTabController(animate: false);
  }

  @override
  void didUpdateWidget(covariant CalendarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMobileTabController(
      animate:
          widget.animateMobileTabChanges &&
          oldWidget.animateMobileTabChanges &&
          oldWidget.mobileTabIndex != null &&
          widget.mobileTabIndex != null,
    );
    if (!oldWidget.active && widget.active) {
      activateFocusedCriticalPathNotice();
    }
  }

  @override
  void dispose() {
    _clearHomeBottomDragState();
    mobileTabController.removeListener(_handleMobileTabIndexChanged);
    _hoverTitleController.dispose();
    super.dispose();
  }

  @override
  String? get calendarTaskDragTipAccountJid => calendarBloc.accountJid;

  @override
  bool get calendarTaskDragTipActive => widget.active;

  void _clearHomeBottomDragState() {
    final notifier = widget.bottomDragSession;
    if (notifier?.value != null) {
      notifier!.value = null;
    }
  }

  void _handleMobileTabIndexChanged() {
    if (mobileTabController.indexIsChanging) {
      return;
    }
    final targetIndex = widget.mobileTabIndex;
    if (targetIndex != null &&
        mobileTabController.index ==
            targetIndex.clamp(0, mobileTabController.length - 1)) {
      return;
    }
    widget.onMobileTabIndexChanged?.call(mobileTabController.index);
  }

  void _syncMobileTabController({required bool animate}) {
    final targetIndex = widget.mobileTabIndex;
    if (targetIndex == null) {
      return;
    }
    final int resolved = targetIndex.clamp(0, mobileTabController.length - 1);
    if (mobileTabController.index == resolved) {
      return;
    }
    if (animate && widget.mobileTabChangeDuration != Duration.zero) {
      mobileTabController.animateTo(
        resolved,
        duration: widget.mobileTabChangeDuration,
      );
      return;
    }
    mobileTabController.index = resolved;
  }

  @override
  void handleStateChanges(BuildContext context, CalendarState state) {
    if (state.error != null && mounted) {
      FeedbackSystem.showError(context, state.error!.resolve(context.l10n));
    }
    final warning = state.syncWarning;
    if (warning != null && mounted) {
      CalendarSyncWarningFeedback.show(context, warning: warning);
      calendarBloc.add(const CalendarEvent.syncWarningCleared());
    }
  }

  @override
  bool get focusedCriticalPathNoticeActive => widget.active;

  @override
  void onCalendarDragSessionStarted() {
    final notifier = widget.bottomDragSession;
    if (notifier != null) {
      notifier.value = CalendarBottomDragSession(
        sourceTab: _resolvedBottomDragSourceTab(),
      );
    }
  }

  @override
  void onCalendarDragPositionChanged(Offset globalPosition) {
    final notifier = widget.bottomDragSession;
    if (notifier != null) {
      notifier.value = CalendarBottomDragSession(
        pointer: globalPosition,
        sourceTab: _resolvedBottomDragSourceTab(),
      );
    }
  }

  @override
  void onCalendarDragSessionEnded() {
    _clearHomeBottomDragState();
  }

  int _resolvedBottomDragSourceTab() {
    return mobileTabController.index.clamp(0, 1);
  }

  @override
  BuildContext get calendarModalContext {
    return _calendarModalAnchorKey.currentContext ??
        _calendarNavigatorKey.currentState?.overlay?.context ??
        _calendarNavigatorKey.currentContext ??
        context;
  }

  @override
  void onLayoutModeResolved(CalendarState state, bool usesDesktopLayout) {
    if (_initialLayoutSyncDone) {
      return;
    }
    _initialLayoutSyncDone = true;
    if (!usesDesktopLayout) {
      _maybeSyncMobileInitialScroll();
    }
  }

  @override
  double resolveTabSwitcherBottomInset(
    BuildContext context,
    MediaQueryData mediaQuery,
    bool usesDesktopLayout,
  ) {
    final env = EnvScope.of(context);
    if (!usesDesktopLayout && env.navPlacement == NavPlacement.bottom) {
      return 0;
    }
    return super.resolveTabSwitcherBottomInset(
      context,
      mediaQuery,
      usesDesktopLayout,
    );
  }

  void _maybeSyncMobileInitialScroll() {
    if (_mobileInitialScrollSynced) {
      return;
    }
    _mobileInitialScrollSynced = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      calendarBloc.add(CalendarEvent.dateSelected(date: DateTime.now()));
    });
  }

  @override
  CalendarMobileTabShell buildMobileTabShell(
    BuildContext context,
    Widget tabSwitcher,
    Widget cancelBucket,
  ) {
    final env = EnvScope.of(context);
    if (env.navPlacement == NavPlacement.bottom) {
      return const CalendarMobileTabShell(
        tabBar: SizedBox.shrink(),
        cancelBucket: SizedBox.shrink(),
        showTopBorder: false,
        showDivider: false,
      );
    }
    final colors = context.colorScheme;
    return CalendarMobileTabShell(
      tabBar: tabSwitcher,
      cancelBucket: cancelBucket,
      backgroundColor: colors.background,
      borderColor: colors.border,
    );
  }

  @override
  Widget? buildDesktopTopHeader(Widget navigation, Widget? errorBanner) {
    return CalendarNavSurface(child: navigation);
  }

  @override
  Widget? buildDesktopBodyHeader(Widget navigation, Widget? errorBanner) {
    return errorBanner;
  }

  @override
  Widget buildMobileHeader(
    BuildContext context,
    CalendarState state,
    bool showingPrimary,
    Widget navigation,
    Widget? errorBanner,
  ) {
    final headerChildren = <Widget>[];
    if (showingPrimary) {
      Widget navContent = CalendarNavSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [navigation, ?errorBanner],
        ),
      );
      headerChildren.add(navContent);
    } else {
      headerChildren.add(
        CalendarNavSurface(
          child: CalendarTaskPageMobileHeader(
            state: state,
            onUndo: () => calendarBloc.add(const CalendarEvent.undoRequested()),
            onRedo: () => calendarBloc.add(const CalendarEvent.redoRequested()),
            onSearchRequested: buildNavigationSearchAction(
              context,
              state,
              false,
            ),
            transferMenu: CalendarTransferMenu<CalendarBloc>(state: state),
            errorBanner: errorBanner,
          ),
        ),
      );
    }
    if (headerChildren.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: headerChildren,
    );
  }

  @override
  Widget buildScaffoldBody(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
    Widget layout,
  ) {
    final Widget tintedLayout = CalendarNavSurface(child: layout);
    final Widget calendarBody = CalendarHoverTitleScope(
      controller: _hoverTitleController,
      child: tintedLayout,
    );
    return CalendarSurfaceNavigator(
      navigatorKey: _calendarNavigatorKey,
      modalAnchorKey: _calendarModalAnchorKey,
      enablePop: widget.surfacePopEnabled,
      operationNoticeSurfaceActive: widget.active,
      showCalendarSync: true,
      child: calendarBody,
    );
  }

  @override
  VoidCallback? buildNavigationSearchAction(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) {
    final locate = context.read;
    return () => _openTaskSearch(locate<CalendarBloc>(), locate: locate);
  }

  @override
  Widget? buildNavigationTrailingActions(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) {
    return Builder(
      builder: (context) {
        final settings = context.watch<SettingsCubit>().state;
        final overflowScope = CalendarNavigationOverflowScope.maybeOf(context);
        final bool showViewActions = overflowScope?.showViewActions ?? false;
        final bool includeWeekViewAction =
            overflowScope?.includeWeekViewAction ??
            calendarOverflowViewActionsIncludeWeek(context);
        return BlocSelector<MeetingBloc, MeetingState, int>(
          selector: (meetingState) => meetingState.pendingRequestCount,
          builder: (context, pendingMeetingRequestCount) =>
              CalendarTransferMenu<CalendarBloc>(
                state: state,
                additionalActions: [
                  if (showViewActions)
                    ...calendarViewMenuActions(
                      context: context,
                      selectedView: state.viewMode,
                      includeWeek: includeWeekViewAction,
                      onChanged: (view) => context.read<CalendarBloc>().add(
                        CalendarEvent.viewChanged(view: view),
                      ),
                    ),
                  AxiMenuAction(
                    key: 'meetings',
                    sectionLabel: context.designMode.isRefined
                        ? context.l10n.calendarActions
                        : null,
                    icon: Icons.calendar_today_outlined,
                    label: context.l10n.meetingsTitle,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (pendingMeetingRequestCount > 0) ...[
                          AxiCountBadge(count: pendingMeetingRequestCount),
                          SizedBox(width: context.spacing.s),
                        ],
                        Icon(
                          Icons.arrow_forward,
                          size: context.sizing.menuItemIconSize,
                          color: context.colorScheme.mutedForeground,
                        ),
                      ],
                    ),
                    onPressed: () => showMeetingsPage(context),
                  ),
                  AxiMenuAction(
                    key: 'toggle-completed',
                    icon: settings.hideCompletedScheduled
                        ? Icons.visibility
                        : Icons.visibility_off,
                    label: settings.hideCompletedScheduled
                        ? context.l10n.calendarShowCompleted
                        : context.l10n.calendarHideCompleted,
                    loading: settings.isGlobalSettingLoading(
                      GlobalSettingId.hideCompletedScheduled,
                    ),
                    onPressed: toggleCompletedScheduledVisibility,
                  ),
                ],
              ),
        );
      },
    );
  }

  Future<void> _openTaskSearch(
    CalendarBloc bloc, {
    T Function<T>()? locate,
  }) async {
    final TaskSidebarState<CalendarBloc>? sidebarState =
        sidebarKey.currentState;
    await showCalendarTaskSearch(
      clipboardController: taskClipboardController,
      context: calendarModalContext,
      bloc: bloc,
      locate: locate,
      requiresLongPressForDrag: sidebarState?.requiresLongPressForDrag ?? false,
      onTaskSelected: sidebarState?.showTaskEditor,
      taskTileBuilder: sidebarState == null
          ? null
          : (
              CalendarTask task, {
              Widget? metadata,
              Widget? trailing,
              bool requiresLongPress = false,
              VoidCallback? onTap,
              VoidCallback? onDragStart,
              bool allowContextMenu = false,
            }) => TaskSidebarSearchTaskTile<CalendarBloc>(
              key: ValueKey(task.id),
              sidebar: sidebarState,
              task: task,
              metadata: metadata,
              trailing: trailing,
              requiresLongPress: requiresLongPress,
              onTap: onTap,
              onDragStart: onDragStart,
              allowContextMenu: allowContextMenu,
            ),
    );
  }

  @override
  Color resolveSurfaceColor(BuildContext context) =>
      CalendarNavSurface.backgroundColor(context);

  @override
  String get dragLogTag => 'calendar';

  @override
  bool shouldUseDesktopLayout(
    CalendarSizeClass sizeClass,
    MediaQueryData mediaQuery,
  ) {
    return sizeClass == CalendarSizeClass.expanded;
  }
}

class CalendarSurfaceNavigator extends StatefulWidget {
  const CalendarSurfaceNavigator({
    super.key,
    required this.navigatorKey,
    required this.modalAnchorKey,
    required this.child,
    this.enablePop = _calendarSurfacePopEnabledDefault,
    this.useSheetBottomSafeArea = false,
    this.requestFocus = true,
    this.operationNoticeSurfaceActive,
    this.showCalendarSync = false,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey modalAnchorKey;
  final Widget child;
  final bool enablePop;
  final bool useSheetBottomSafeArea;
  final bool requestFocus;
  final bool? operationNoticeSurfaceActive;
  final bool showCalendarSync;

  @override
  State<CalendarSurfaceNavigator> createState() =>
      _CalendarSurfaceNavigatorState();
}

final class _CalendarSurfaceNavigatorState
    extends State<CalendarSurfaceNavigator> {
  late final AxiSurfaceController _surfaceController = AxiSurfaceController();
  late final FocusScopeNode _focusScopeNode = FocusScopeNode(
    debugLabel: 'CalendarSurfaceScope',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  @override
  void initState() {
    super.initState();
    _surfaceController.attachFocusScope(_focusScopeNode);
  }

  @override
  void dispose() {
    _surfaceController.detachFocusScope(_focusScopeNode);
    _focusScopeNode.dispose();
    _surfaceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final operationNoticeSurfaceActive = widget.operationNoticeSurfaceActive;
    final scrollStorage = PageStorage.of(context);
    return CalendarModalScope(
      navigatorKey: widget.navigatorKey,
      modalAnchorKey: widget.modalAnchorKey,
      surfaceController: _surfaceController,
      useSheetBottomSafeArea: widget.useSheetBottomSafeArea,
      child: NavigatorPopHandler<void>(
        enabled: widget.enablePop,
        onPopWithResult: (_) {
          final NavigatorState? navigator = widget.navigatorKey.currentState;
          if (navigator == null || !navigator.canPop()) {
            return;
          }
          navigator.maybePop();
        },
        child: Navigator(
          key: widget.navigatorKey,
          requestFocus: widget.requestFocus,
          onDidRemovePage: (page) {},
          pages: [
            MaterialPage<void>(
              key: _calendarSurfacePageKey,
              child: Overlay.wrap(
                clipBehavior: Clip.none,
                child: AxiSurfaceScope(
                  controller: _surfaceController,
                  child: FocusScope(
                    node: _focusScopeNode,
                    child: _CalendarSurfacePageBackScope(
                      enablePop: widget.enablePop,
                      surfaceController: _surfaceController,
                      child: KeyedSubtree(
                        key: widget.modalAnchorKey,
                        child: PageStorage(
                          bucket: scrollStorage,
                          child: operationNoticeSurfaceActive == null
                              ? widget.child
                              : _CalendarSurfaceNotices(
                                  foreground: operationNoticeSurfaceActive,
                                  showCalendarSync: widget.showCalendarSync,
                                  child: widget.child,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarSurfaceNotices extends StatelessWidget {
  const _CalendarSurfaceNotices({
    required this.foreground,
    required this.showCalendarSync,
    required this.child,
  });

  final bool foreground;
  final bool showCalendarSync;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final modalTransition = route?.secondaryAnimation;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (foreground && showCalendarSync)
          const CalendarSyncOperationOverlay(),
        if (foreground && route != null && modalTransition != null)
          Positioned(
            top: 0,
            left: 0,
            child: AnimatedBuilder(
              animation: modalTransition,
              builder: (context, _) =>
                  route.isCurrent && modalTransition.isDismissed
                  ? const SizedBox.shrink()
                  : const MessageOperationOverlayObstruction(),
            ),
          ),
      ],
    );
  }
}

class _CalendarSurfacePageBackScope extends StatelessWidget {
  const _CalendarSurfacePageBackScope({
    required this.enablePop,
    required this.surfaceController,
    required this.child,
  });

  final bool enablePop;
  final AxiSurfaceController surfaceController;
  final Widget child;

  void _handleBack() {
    if (surfaceController.dismissActiveKeyboard()) {
      return;
    }
    surfaceController.dismissTopSurface();
  }

  @override
  Widget build(BuildContext context) {
    if (!enablePop) {
      return child;
    }
    return ListenableBuilder(
      listenable: Listenable.merge([surfaceController, FocusManager.instance]),
      builder: (context, _) {
        final bool shouldInterceptBack =
            surfaceController.hasVisibleKeyboard() ||
            surfaceController.hasOpenSurface;
        if (!shouldInterceptBack) {
          return child;
        }
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) {
              return;
            }
            _handleBack();
          },
          child: child,
        );
      },
    );
  }
}
