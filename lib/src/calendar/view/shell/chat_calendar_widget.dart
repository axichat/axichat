// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/chat_calendar_bloc.dart';
import 'package:axichat/src/calendar/models/calendar_acl.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/shell/calendar_experience_state.dart';
import 'package:axichat/src/calendar/view/shell/calendar_navigation.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_search.dart';
import 'package:axichat/src/calendar/view/shell/calendar_widget.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/sidebar/task_sidebar.dart';
import 'package:axichat/src/calendar/view/shell/sync_controls.dart';
import 'package:axichat/src/calendar/view/grid/calendar_hover_title_scope.dart';
import 'package:axichat/src/calendar/view/shell/calendar_mobile_tab_shell.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:axichat/src/storage/models/chat_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ChatCalendarWidget extends StatefulWidget {
  const ChatCalendarWidget({
    super.key,
    required this.chat,
    required this.surfacePopEnabled,
    this.active = true,
    this.showHeader = true,
    this.onCanHandleBackChanged,
  });

  final Chat chat;
  final bool surfacePopEnabled;
  final bool active;
  final bool showHeader;
  final ValueChanged<bool>? onCanHandleBackChanged;

  @override
  State<ChatCalendarWidget> createState() => _ChatCalendarWidgetState();
}

class _ChatCalendarWidgetState
    extends CalendarExperienceState<ChatCalendarWidget, ChatCalendarBloc> {
  @override
  bool get usesCompactMonthGrid => true;

  bool _initialLayoutSyncDone = false;
  bool _mobileInitialScrollSynced = false;
  bool _desktopInitialViewSynced = false;
  late final CalendarHoverTitleController _hoverTitleController =
      CalendarHoverTitleController();
  late final GlobalKey _calendarModalAnchorKey = GlobalKey(
    debugLabel: 'chat-calendar-modal-anchor',
  );
  late final GlobalKey<NavigatorState> _calendarNavigatorKey =
      GlobalKey<NavigatorState>();

  @override
  CalendarChatAcl? buildNavigationChatAcl(CalendarState state) =>
      widget.chat.type.calendarDefaultAcl;

  @override
  String? buildNavigationChatTitle(CalendarState state) =>
      widget.chat.localizedDisplayName(context.l10n);

  @override
  void didUpdateWidget(covariant ChatCalendarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      activateFocusedCriticalPathNotice();
    }
  }

  @override
  void dispose() {
    _hoverTitleController.dispose();
    super.dispose();
  }

  @override
  bool get focusedCriticalPathNoticeActive => widget.active;

  @override
  bool get quickAddOwnerActive => widget.active;

  @override
  BuildContext get calendarModalContext {
    return _calendarModalAnchorKey.currentContext ??
        _calendarNavigatorKey.currentState?.overlay?.context ??
        _calendarNavigatorKey.currentContext ??
        context;
  }

  @override
  void handleStateChanges(BuildContext context, CalendarState state) {
    if (state.error != null && mounted) {
      FeedbackSystem.showError(context, state.error!.resolve(context.l10n));
    }
  }

  @override
  void onLayoutModeResolved(CalendarState state, bool usesDesktopLayout) {
    super.onLayoutModeResolved(state, usesDesktopLayout);
    if (_initialLayoutSyncDone) {
      return;
    }
    _initialLayoutSyncDone = true;
    if (usesDesktopLayout) {
      if (previousLayoutSizeClass != CalendarSizeClass.medium) {
        _maybeSyncDesktopInitialView(state);
      }
      return;
    }
    _maybeSyncMobileInitialScroll();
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

  void _maybeSyncDesktopInitialView(CalendarState state) {
    if (_desktopInitialViewSynced) {
      return;
    }
    _desktopInitialViewSynced = true;
    if (state.viewMode != CalendarView.day) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      calendarBloc.add(
        const CalendarEvent.viewChanged(view: CalendarView.week),
      );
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
            transferMenu: CalendarTransferMenu<ChatCalendarBloc>(state: state),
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
    return NotificationListener<NavigationNotification>(
      onNotification: (notification) {
        widget.onCanHandleBackChanged?.call(notification.canHandlePop);
        return false;
      },
      child: CalendarSurfaceNavigator(
        navigatorKey: _calendarNavigatorKey,
        modalAnchorKey: _calendarModalAnchorKey,
        enablePop: widget.surfacePopEnabled,
        operationNoticeSurfaceActive: widget.active,
        child: calendarBody,
      ),
    );
  }

  @override
  VoidCallback? buildNavigationSearchAction(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) {
    final locate = context.read;
    return () => _openTaskSearch(locate<ChatCalendarBloc>(), locate: locate);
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
        return CalendarTransferMenu<ChatCalendarBloc>(
          state: state,
          additionalActions: [
            if (showViewActions)
              ...calendarViewMenuActions(
                context: context,
                selectedView: state.viewMode,
                includeWeek: includeWeekViewAction,
                onChanged: (view) =>
                    calendarBloc.add(CalendarEvent.viewChanged(view: view)),
              ),
            AxiMenuAction(
              key: 'toggle-completed',
              sectionLabel: context.designMode.isRefined
                  ? context.l10n.calendarActions
                  : null,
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
        );
      },
    );
  }

  Future<void> _openTaskSearch(
    ChatCalendarBloc bloc, {
    T Function<T>()? locate,
  }) async {
    final TaskSidebarState<ChatCalendarBloc>? sidebarState =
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
            }) => TaskSidebarSearchTaskTile<ChatCalendarBloc>(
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
  String get dragLogTag => 'chat-calendar';

  @override
  bool shouldUseDesktopLayout(
    CalendarSizeClass sizeClass,
    MediaQueryData mediaQuery,
  ) {
    return sizeClass == CalendarSizeClass.expanded;
  }
}
