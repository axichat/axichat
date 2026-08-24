// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/interop/calendar_export_saver.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/shell/calendar_experience_state.dart';
import 'package:axichat/src/calendar/view/shell/calendar_navigation.dart';
import 'package:axichat/src/calendar/view/shell/calendar_sync_warning_feedback.dart';
import 'package:axichat/src/calendar/view/shell/calendar_widget.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/sync_controls.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_search.dart';
import 'package:axichat/src/calendar/view/sidebar/task_sidebar.dart';
import 'package:axichat/src/calendar/view/shell/calendar_loading_overlay.dart';
import 'package:axichat/src/calendar/view/shell/calendar_mobile_tab_shell.dart';
import 'package:axichat/src/calendar/view/grid/calendar_hover_title_scope.dart';
import 'package:axichat/src/calendar/view/shell/calendar_task_feedback_observer.dart';
import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/calendar/bloc/guest/guest_calendar_bloc.dart';

class GuestCalendarWidget extends StatefulWidget {
  const GuestCalendarWidget({
    super.key,
    this.showBackButton = true,
    this.showPreviewOverlay = false,
    bool? handleSystemBackToLogin,
  }) : handleSystemBackToLogin = handleSystemBackToLogin ?? showBackButton;

  final bool showBackButton;
  final bool showPreviewOverlay;
  final bool handleSystemBackToLogin;

  @override
  State<GuestCalendarWidget> createState() => _GuestCalendarWidgetState();
}

class _GuestCalendarWidgetState
    extends CalendarExperienceState<GuestCalendarWidget, GuestCalendarBloc> {
  late final CalendarHoverTitleController _hoverTitleController =
      CalendarHoverTitleController();
  late final GlobalKey _calendarModalAnchorKey = GlobalKey(
    debugLabel: 'guest-calendar-modal-anchor',
  );
  late final GlobalKey<NavigatorState> _calendarNavigatorKey =
      GlobalKey<NavigatorState>();
  bool _previewOverlayDismissed = false;
  bool _showOverflowViewActions = false;
  bool _includeWeekViewAction = false;

  @override
  BuildContext get calendarModalContext {
    return _calendarModalAnchorKey.currentContext ??
        _calendarNavigatorKey.currentState?.overlay?.context ??
        _calendarNavigatorKey.currentContext ??
        context;
  }

  @override
  void dispose() {
    CalendarSyncWarningFeedback.dismissSyncedReminderNotice();
    _hoverTitleController.dispose();
    super.dispose();
  }

  @override
  String get dragLogTag => 'guest-calendar';

  @override
  EdgeInsets? navigationPadding(
    CalendarResponsiveSpec spec,
    bool usesDesktopLayout,
  ) => null;

  @override
  EdgeInsets? errorBannerMargin(
    CalendarResponsiveSpec spec,
    bool usesDesktopLayout,
  ) => spec.modalMargin;

  @override
  ValueChanged<CalendarNavigationLayoutState>?
  buildNavigationLayoutStateListener(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) {
    return _handleNavigationLayoutStateChanged;
  }

  void _handleNavigationLayoutStateChanged(
    CalendarNavigationLayoutState layoutState,
  ) {
    if (_showOverflowViewActions == layoutState.showOverflowViewActions &&
        _includeWeekViewAction == layoutState.includeWeekViewAction) {
      return;
    }
    setState(() {
      _showOverflowViewActions = layoutState.showOverflowViewActions;
      _includeWeekViewAction = layoutState.includeWeekViewAction;
    });
  }

  @override
  CalendarMobileTabShell buildMobileTabShell(
    BuildContext context,
    Widget tabSwitcher,
    Widget cancelBucket,
  ) {
    final colors = context.colorScheme;
    return CalendarMobileTabShell(
      tabBar: tabSwitcher,
      cancelBucket: cancelBucket,
      backgroundColor: colors.background,
      borderColor: context.borderSide.color,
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
    final children = <Widget>[];
    if (showingPrimary) {
      final Widget navContent = CalendarNavSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [navigation, ?errorBanner],
        ),
      );
      children.add(navContent);
    } else {
      children.add(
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
            transferMenu: _GuestTransferMenu(
              state: state,
              showViewActions: false,
              includeWeekViewAction: false,
            ),
            errorBanner: errorBanner,
          ),
        ),
      );
    }
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  @override
  Widget buildScaffoldBody(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
    Widget layout,
  ) {
    final Widget content = CalendarSurfaceNavigator(
      navigatorKey: _calendarNavigatorKey,
      modalAnchorKey: _calendarModalAnchorKey,
      useSheetBottomSafeArea: true,
      child: CalendarHoverTitleScope(
        controller: _hoverTitleController,
        child: SafeArea(
          top: true,
          bottom: false,
          child: Column(
            children: [
              _GuestBanner(
                onNavigateBack: _handleBannerBackNavigation,
                showBackButton: widget.showBackButton,
                transferMenu: _GuestTransferMenu(
                  state: state,
                  showViewActions: _showOverflowViewActions,
                  includeWeekViewAction: _includeWeekViewAction,
                ),
              ),
              Expanded(child: layout),
            ],
          ),
        ),
      ),
    );
    if (!widget.showPreviewOverlay || _previewOverlayDismissed) {
      return _GuestSystemBackScope(
        handleSystemBackToLogin: widget.handleSystemBackToLogin,
        onNavigateBack: _handleSystemBackNavigation,
        child: content,
      );
    }
    return _GuestSystemBackScope(
      handleSystemBackToLogin: widget.handleSystemBackToLogin,
      onNavigateBack: _handleSystemBackNavigation,
      child: Stack(
        children: [
          content,
          Positioned.fill(
            child: _GuestDesktopOverlay(
              onPressed: () {
                setState(() => _previewOverlayDismissed = true);
              },
            ),
          ),
        ],
      ),
    );
  }

  void _handleSystemBackNavigation() {
    if (_dismissCalendarSurfaceBack()) {
      return;
    }
    _navigateBackToLogin();
  }

  bool _dismissCalendarSurfaceBack() {
    final navigator = _calendarNavigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      unawaited(navigator.maybePop());
      return true;
    }
    final modalContext =
        _calendarModalAnchorKey.currentContext ??
        _calendarNavigatorKey.currentContext;
    final surfaceController = modalContext == null
        ? null
        : AxiSurfaceScope.maybeControllerOf(modalContext);
    if (surfaceController == null) {
      return false;
    }
    if (surfaceController.dismissActiveTextInput()) {
      return true;
    }
    return surfaceController.dismissTopSurface();
  }

  void _navigateBackToLogin() {
    FocusManager.instance.primaryFocus?.unfocus();
    context.go('/login');
  }

  @override
  Widget wrapWithTaskFeedback(BuildContext context, Widget child) {
    return Builder(
      builder: (context) {
        final locate = context.read;
        final initialTasks = context
            .select<GuestCalendarBloc, Map<String, CalendarTask>>(
              (bloc) => bloc.state.model.tasks,
            );
        return CalendarTaskFeedbackObserver<GuestCalendarBloc>(
          initialTasks: initialTasks,
          onEvent: (event) => locate<GuestCalendarBloc>().add(event),
          child: child,
        );
      },
    );
  }

  @override
  VoidCallback? buildNavigationSearchAction(
    BuildContext context,
    CalendarState state,
    bool usesDesktopLayout,
  ) {
    final locate = context.read;
    return () => _openTaskSearch(calendarBloc, locate: locate);
  }

  Future<void> _openTaskSearch(
    GuestCalendarBloc bloc, {
    T Function<T>()? locate,
  }) async {
    final TaskSidebarState<GuestCalendarBloc>? sidebarState =
        sidebarKey.currentState;
    await showCalendarTaskSearch(
      context: context,
      bloc: bloc,
      locate: locate,
      requiresLongPressForDrag: sidebarState?.requiresLongPressForDrag ?? false,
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
            }) => sidebarState.buildSearchTaskTile(
              task,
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
  Widget buildLoadingOverlay(BuildContext context) {
    const double guestLoadingScrimAlpha = 0.3;
    return CalendarLoadingOverlay(
      color: context.colorScheme.foreground.withValues(
        alpha: guestLoadingScrimAlpha,
      ),
    );
  }

  @override
  Color resolveSurfaceColor(BuildContext context) =>
      _calendarSurfaceColor(context);

  @override
  bool shouldUseDesktopLayout(
    CalendarSizeClass sizeClass,
    MediaQueryData mediaQuery,
  ) {
    return sizeClass == CalendarSizeClass.expanded;
  }

  @override
  void handleStateChanges(BuildContext context, CalendarState state) {
    if (state.error != null && mounted) {
      FeedbackSystem.showError(context, state.error!);
    }
    final warning = state.syncWarning;
    if (warning != null && mounted) {
      CalendarSyncWarningFeedback.show(
        context,
        warning: warning,
        onReminderPermissionsRequested: () => calendarBloc.add(
          const CalendarEvent.reminderPermissionsRequested(),
        ),
      );
      calendarBloc.add(const CalendarEvent.syncWarningCleared());
    }
  }

  Future<void> _handleBannerBackNavigation() async {
    final navigator = GoRouter.of(
      context,
    ).routerDelegate.navigatorKey.currentState;
    if (navigator != null && await navigator.maybePop()) {
      return;
    }
    if (!mounted) {
      return;
    }
    _navigateBackToLogin();
  }

  Color _calendarSurfaceColor(BuildContext context) {
    return context.brightness == Brightness.dark
        ? context.colorScheme.card
        : calendarSidebarBackgroundColor;
  }
}

class _GuestSystemBackScope extends StatelessWidget {
  const _GuestSystemBackScope({
    required this.handleSystemBackToLogin,
    required this.onNavigateBack,
    required this.child,
  });

  final bool handleSystemBackToLogin;
  final VoidCallback onNavigateBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!handleSystemBackToLogin) {
      return child;
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        onNavigateBack();
      },
      child: NotificationListener<NavigationNotification>(
        onNotification: (_) => true,
        child: child,
      ),
    );
  }
}

class _GuestBanner extends StatelessWidget {
  const _GuestBanner({
    required this.onNavigateBack,
    required this.showBackButton,
    required this.transferMenu,
  });

  final Future<void> Function() onNavigateBack;
  final bool showBackButton;
  final Widget transferMenu;

  @override
  Widget build(BuildContext context) {
    final responsive = ResponsiveHelper.spec(context);
    final EdgeInsets basePadding = responsive.contentPadding;
    final spacing = context.spacing;
    final EdgeInsets bannerPadding = EdgeInsets.fromLTRB(
      basePadding.left,
      spacing.s,
      basePadding.right,
      spacing.s,
    );
    final accent = calendarPrimaryColor;
    return Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.04),
        border: Border(
          bottom: BorderSide(
            color: calendarBorderColor,
            width: context.borderSide.width,
          ),
        ),
      ),
      padding: bannerPadding,
      child: Row(
        children: [
          if (showBackButton) ...[
            AxiIconButton(
              iconData: Icons.arrow_back,
              tooltip: context.l10n.calendarBackToLogin,
              onPressed: () {
                onNavigateBack();
              },
            ),
            SizedBox(width: spacing.s),
          ],
          Icon(
            Icons.info_outline_rounded,
            size: context.sizing.menuItemIconSize,
            color: accent,
          ),
          SizedBox(width: spacing.s),
          Expanded(
            child: Text(
              context.l10n.calendarGuestModeNotice,
              style: calendarBodyTextStyle.copyWith(
                color: calendarSubtitleColor,
                overflow: TextOverflow.ellipsis,
              ),
              maxLines: 1,
            ),
          ),
          SizedBox(width: spacing.s),
          transferMenu,
        ],
      ),
    );
  }
}

class _GuestDesktopOverlay extends StatelessWidget {
  const _GuestDesktopOverlay({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final blurSigma = spacing.s / 2;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: ColoredBox(
          color: colorScheme.background.withValues(alpha: 0.82),
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(spacing.l),
              child: Center(
                child: IntrinsicWidth(
                  child: SizedBox(
                    height: sizing.buttonHeightRegular,
                    child: AxiButton.primary(
                      onPressed: onPressed,
                      child: Text(context.l10n.calendarGuestTryAction),
                    ),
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

class _GuestTransferMenu extends StatefulWidget {
  const _GuestTransferMenu({
    required this.state,
    required this.showViewActions,
    required this.includeWeekViewAction,
  });

  final CalendarState state;
  final bool showViewActions;
  final bool includeWeekViewAction;

  @override
  State<_GuestTransferMenu> createState() => _GuestTransferMenuState();
}

const String _guestCalendarExportFilePrefix = 'axichat_guest_calendar';

class _GuestTransferMenuState extends State<_GuestTransferMenu> {
  final CalendarTransferService _transferService =
      const CalendarTransferService();
  bool _exporting = false;
  ({int? taskCount, bool isFullModel})? _pendingImport;

  @override
  Widget build(BuildContext context) {
    final bool hasCalendarData = widget.state.model.hasCalendarData;
    final bool busy = _exporting || widget.state.isLoading;
    return BlocListener<GuestCalendarBloc, CalendarState>(
      listenWhen: (previous, current) =>
          previous.isLoading != current.isLoading,
      listener: _handleCalendarStateChanged,
      child: CalendarTransferMenuButton(
        hasCalendarData: hasCalendarData,
        onExport: _handleExportAll,
        onBackup: _handleBackupAll,
        onImport: _handleImportCalendar,
        additionalActions: widget.showViewActions
            ? calendarViewMenuActions(
                context: context,
                selectedView: widget.state.viewMode,
                includeWeek: widget.includeWeekViewAction,
                onChanged: (view) => context.read<GuestCalendarBloc>().add(
                  CalendarEvent.viewChanged(view: view),
                ),
              )
            : null,
        busy: busy,
      ),
    );
  }

  void _handleCalendarStateChanged(BuildContext _, CalendarState state) {
    final pendingImport = _pendingImport;
    if (pendingImport == null || state.isLoading) {
      return;
    }
    if (state.importError == null &&
        state.lastImportedTaskIds.isEmpty &&
        state.lastImportedModelChecksum == null) {
      return;
    }
    _pendingImport = null;
    final int? taskCount = pendingImport.taskCount;
    final bool importedFullModel = pendingImport.isFullModel;
    if (state.importError != null) {
      FeedbackSystem.showError(context, context.l10n.calendarGuestImportFailed);
      return;
    }
    if (importedFullModel) {
      FeedbackSystem.showSuccess(
        context,
        context.l10n.calendarGuestImportSuccess,
      );
      return;
    }
    if (taskCount != null) {
      FeedbackSystem.showSuccess(
        context,
        context.l10n.calendarGuestImportTasksSuccess(taskCount),
      );
    }
  }

  Future<void> _handleExportAll() async {
    if (_exporting || widget.state.isLoading) return;
    final l10n = context.l10n;
    setState(() => _exporting = true);
    try {
      final model = widget.state.model;
      if (!model.hasCalendarData) {
        FeedbackSystem.showInfo(context, l10n.calendarGuestExportNoData);
        return;
      }
      final File file = await _transferService.exportIcs(
        model: model,
        fileNamePrefix: _guestCalendarExportFilePrefix,
      );
      if (!mounted) return;
      final savePath = await saveCalendarExport(file: file);
      if (savePath == null || savePath.trim().isEmpty) return;
      if (!mounted) return;
      FeedbackSystem.showSuccess(context, l10n.calendarExportReady);
    } on CalendarIcsExportFailure catch (failure) {
      if (!mounted) return;
      FeedbackSystem.showError(context, failure.message(l10n));
    } on FileSystemException catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        l10n.calendarGuestExportFailed(error.toString()),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        l10n.calendarGuestExportFailed(error.toString()),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _handleBackupAll() async {
    if (_exporting || widget.state.isLoading) return;
    final l10n = context.l10n;
    setState(() => _exporting = true);
    try {
      final model = widget.state.model;
      if (!model.hasCalendarData) {
        FeedbackSystem.showInfo(context, l10n.calendarGuestExportNoData);
        return;
      }
      final File file = await _transferService.exportModel(
        model: model,
        fileNamePrefix: '${_guestCalendarExportFilePrefix}_full',
      );
      if (!mounted) return;
      final savePath = await saveCalendarExport(file: file);
      if (savePath == null || savePath.trim().isEmpty) return;
      if (!mounted) return;
      FeedbackSystem.showSuccess(context, l10n.calendarExportReady);
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        l10n.calendarGuestExportFailed(error.toString()),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _handleImportCalendar() async {
    if (_exporting || widget.state.isLoading) return;
    try {
      final shouldImport = await confirm(
        context,
        title: context.l10n.calendarGuestImportTitle,
        message: context.l10n.calendarGuestImportWarningMessage,
        confirmLabel: context.l10n.calendarGuestImportConfirmLabel,
      );
      if (shouldImport != true) {
        return;
      }
      final pickerResult = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: const ['ics', 'json'],
      );
      if (pickerResult == null || pickerResult.files.isEmpty) {
        return;
      }
      final path = pickerResult.files.single.path;
      if (path == null) {
        if (!mounted) return;
        FeedbackSystem.showError(
          context,
          context.l10n.calendarGuestImportFileAccessError,
        );
        return;
      }
      final file = File(path);
      final importResult = await _transferService.importFromFile(file);
      if (importResult.isFullModel && importResult.model != null) {
        final importedModel = importResult.model!;
        if (!importedModel.hasCalendarData) {
          if (!mounted) return;
          FeedbackSystem.showInfo(
            context,
            context.l10n.calendarGuestImportNoData,
          );
          return;
        }
        if (!mounted) return;
        _pendingImport = (taskCount: null, isFullModel: true);
        context.read<GuestCalendarBloc>().add(
          CalendarEvent.modelImported(model: importedModel),
        );
        return;
      }
      final tasks = importResult.tasks;
      if (tasks.isEmpty) {
        if (!mounted) return;
        FeedbackSystem.showInfo(
          context,
          context.l10n.calendarGuestImportNoTasks,
        );
        return;
      }
      if (!mounted) return;
      _pendingImport = (taskCount: tasks.length, isFullModel: false);
      context.read<GuestCalendarBloc>().add(
        CalendarEvent.tasksImported(tasks: tasks),
      );
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        context.l10n.calendarGuestImportError(error.toString()),
      );
    }
  }
}
