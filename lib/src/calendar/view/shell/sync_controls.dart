// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:axichat/src/notifications/view/transfer_progress_notice.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';
import 'package:axichat/src/calendar/view/calendar_export_saver.dart';
import 'package:axichat/src/calendar/interop/calendar_ics_codec.dart';
import 'package:axichat/src/calendar/interop/calendar_transfer_service.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/shell/responsive_helper.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_time_zone_field.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';

const bool _defaultShowTransferMenu = true;
const bool _defaultTransferMenuGhost = false;
const List<CalendarView> _calendarTransferMenuViewOrder = <CalendarView>[
  CalendarView.day,
  CalendarView.week,
  CalendarView.month,
];
const List<CalendarView> _calendarCompactTransferMenuViewOrder = <CalendarView>[
  CalendarView.day,
  CalendarView.month,
];

bool calendarOverflowViewActionsIncludeWeek(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= compactDeviceBreakpoint;
}

bool calendarNavigationUsesCompactViewControls({
  required BuildContext context,
  required double maxWidth,
  required bool sidebarVisible,
}) {
  return _calendarNavigationAvailableWidth(
        context: context,
        maxWidth: maxWidth,
        sidebarVisible: sidebarVisible,
      ) <
      smallScreen;
}

bool calendarNavigationUsesHeaderDateControls({
  required BuildContext context,
  required double maxWidth,
  required bool sidebarVisible,
  required CalendarView viewMode,
}) {
  if (context.designMode.isRefined && viewMode == CalendarView.month) {
    return true;
  }
  return viewMode != CalendarView.week &&
      _calendarNavigationAvailableWidth(
            context: context,
            maxWidth: maxWidth,
            sidebarVisible: sidebarVisible,
          ) <
          compactDeviceBreakpoint;
}

bool calendarNavigationSupportsWeekView(BuildContext context) {
  return calendarOverflowViewActionsIncludeWeek(context);
}

double _calendarNavigationAvailableWidth({
  required BuildContext context,
  required double maxWidth,
  required bool sidebarVisible,
}) {
  final spec = ResponsiveHelper.spec(context);
  final double basePadding = sidebarVisible ? spec.gridHorizontalPadding : 0;
  final double horizontalPadding = basePadding > context.spacing.m
      ? basePadding
      : context.spacing.m;
  return (maxWidth - (horizontalPadding * 2)).clamp(0.0, double.infinity);
}

List<AxiMenuAction> calendarViewMenuActions({
  required BuildContext context,
  required CalendarView selectedView,
  required ValueChanged<CalendarView> onChanged,
  required bool includeWeek,
}) {
  final l10n = context.l10n;
  final views = includeWeek
      ? _calendarTransferMenuViewOrder
      : _calendarCompactTransferMenuViewOrder;
  return [
    for (final view in views)
      AxiMenuAction(
        key: view,
        sectionLabel: context.designMode.isRefined && view == views.first
            ? l10n.calendarViewLabel
            : null,
        icon: _calendarViewMenuIcon(view),
        label: _calendarViewMenuLabel(view, l10n),
        selected: context.designMode.isRefined ? view == selectedView : null,
        trailing: context.designMode.isRefined && view == selectedView
            ? const Icon(LucideIcons.check)
            : null,
        enabled: context.designMode.isRefined || view != selectedView,
        onPressed: context.designMode.isRefined
            ? () {
                if (view != selectedView) onChanged(view);
              }
            : view == selectedView
            ? null
            : () => onChanged(view),
      ),
  ];
}

String _calendarViewMenuLabel(CalendarView view, AppLocalizations l10n) {
  switch (view) {
    case CalendarView.day:
      return l10n.calendarViewDay;
    case CalendarView.week:
      return l10n.calendarViewWeek;
    case CalendarView.month:
      return l10n.calendarViewMonth;
  }
}

IconData _calendarViewMenuIcon(CalendarView view) {
  switch (view) {
    case CalendarView.day:
      return Icons.calendar_view_day;
    case CalendarView.week:
      return Icons.view_week;
    case CalendarView.month:
      return Icons.calendar_view_month;
  }
}

class SyncControls extends StatelessWidget {
  const SyncControls({
    super.key,
    required this.state,
    this.compact = false,
    this.showTransferMenu = _defaultShowTransferMenu,
    this.transferMenuGhost = _defaultTransferMenuGhost,
    this.transferMenuSelected = false,
  });

  final CalendarState state;
  final bool compact;
  final bool showTransferMenu;
  final bool transferMenuGhost;
  final bool transferMenuSelected;

  @override
  Widget build(BuildContext context) {
    final CalendarTransferMenu<CalendarBloc>? transferMenu = showTransferMenu
        ? CalendarTransferMenu<CalendarBloc>(
            state: state,
            ghost: transferMenuGhost,
            selected: transferMenuSelected,
          )
        : null;
    if (compact) {
      return _CompactSyncControls(state: state, transferMenu: transferMenu);
    }
    return _InlineSyncControls(state: state, transferMenu: transferMenu);
  }
}

class CalendarTransferMenu<B extends BaseCalendarBloc> extends StatefulWidget {
  const CalendarTransferMenu({
    super.key,
    required this.state,
    this.additionalActions,
    this.ghost = _defaultTransferMenuGhost,
    this.selected = false,
  });

  final CalendarState state;
  final List<AxiMenuAction>? additionalActions;
  final bool ghost;
  final bool selected;

  @override
  State<CalendarTransferMenu<B>> createState() =>
      _CalendarTransferMenuState<B>();
}

class _CalendarTransferMenuState<B extends BaseCalendarBloc>
    extends State<CalendarTransferMenu<B>> {
  final CalendarTransferService _transferService =
      const CalendarTransferService();
  bool _exporting = false;
  Future<void>? _importRequest;
  ({int? taskCount, bool isFullModel})? _pendingImport;
  final ValueNotifier<String> _importProgress = ValueNotifier('');
  VoidCallback? _importNotice;

  @override
  void dispose() {
    _dismissImportNotice();
    _importProgress.dispose();
    super.dispose();
  }

  void _dismissImportNotice() {
    _importNotice?.call();
    _importNotice = null;
  }

  CalendarState get state => widget.state;

  bool get _busy =>
      state.isSyncing ||
      state.isLoading ||
      _exporting ||
      _importRequest != null ||
      _pendingImport != null;

  @override
  Widget build(BuildContext context) {
    final bool hasCalendarData = state.model.hasCalendarData;
    final zone = context.watch<SettingsCubit>().state.calendarDisplayTimeZone;
    final zoneName =
        zone.id?.replaceAll('_', ' ') ?? context.l10n.calendarUseDeviceTimeZone;
    return BlocListener<B, CalendarState>(
      listenWhen: (previous, current) =>
          previous.isLoading != current.isLoading,
      listener: _handleCalendarStateChanged,
      child: CalendarTransferMenuButton(
        hasCalendarData: hasCalendarData,
        onExport: _handleExportAll,
        onBackup: _handleBackupAll,
        onImport: _handleImportCalendar,
        additionalActions: [
          ...?widget.additionalActions,
          AxiMenuAction(
            key: 'calendar-time-zone',
            icon: Icons.public,
            label: context.l10n.meetingTimeZoneLabel,
            description: '$zoneName · ${zone.offsetLabel(state.selectedDate)}',
            onPressed: () => showCalendarTimeZonePreference(
              context,
              date: state.selectedDate,
            ),
          ),
        ],
        busy: _busy,
        ghost: widget.ghost,
        selected: widget.selected,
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
    setState(() => _pendingImport = null);
    _dismissImportNotice();
    final int? taskCount = pendingImport.taskCount;
    final bool importedFullModel = pendingImport.isFullModel;
    if (state.importError != null) {
      FeedbackSystem.showError(
        context,
        context.l10n.calendarTransferImportFailed,
      );
      return;
    }
    if (importedFullModel) {
      FeedbackSystem.showSuccess(
        context,
        context.l10n.calendarTransferImportSuccess,
      );
      return;
    }
    if (taskCount != null) {
      FeedbackSystem.showSuccess(
        context,
        context.l10n.calendarTransferImportTasksSuccess(taskCount),
      );
    }
  }

  Future<void> _handleExportAll() async {
    if (_busy) return;
    await _exportAll();
  }

  Future<void> _handleBackupAll() async {
    if (_busy) return;
    await _backupAll();
  }

  Future<void> _handleImportCalendar() async {
    if (_busy) return;
    final request = _importCalendar();
    setState(() {
      _importRequest = request;
    });
    try {
      await request;
    } finally {
      if (mounted && identical(_importRequest, request)) {
        setState(() => _importRequest = null);
      }
    }
  }

  Future<void> _exportAll() async {
    final l10n = context.l10n;
    final exportState = state;
    if (!exportState.model.hasCalendarData) {
      FeedbackSystem.showInfo(context, l10n.calendarTransferNoDataExport);
      return;
    }
    setState(() => _exporting = true);
    try {
      await saveCalendarExport(
        context: context,
        prepare: () =>
            _transferService.exportIcs(model: exportState.modelForExport),
      );
    } on CalendarIcsExportFailure catch (failure) {
      if (!mounted) return;
      FeedbackSystem.showError(context, failure.message(l10n));
    } on FileSystemException catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        calendarExportFailureMessage(error, l10n),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        calendarExportFailureMessage(error, l10n),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _backupAll() async {
    final l10n = context.l10n;
    final exportState = state;
    if (!exportState.model.hasCalendarData) {
      FeedbackSystem.showInfo(context, l10n.calendarTransferNoDataExport);
      return;
    }
    setState(() => _exporting = true);
    try {
      await saveCalendarExport(
        context: context,
        extension: 'json',
        fileNamePrefix: 'axichat_calendar_full',
        prepare: () =>
            _transferService.exportModel(model: exportState.modelForExport),
      );
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        calendarExportFailureMessage(error, l10n),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _importCalendar() async {
    final l10n = context.l10n;
    final shouldImport = await confirm(
      context,
      title: l10n.calendarImportCalendar,
      message: l10n.calendarTransferImportWarning,
      confirmLabel: l10n.calendarTransferImportConfirm,
    );
    if (!mounted || shouldImport != true) {
      return;
    }
    final FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: const ['ics', 'json'],
      );
    } on PlatformException {
      if (!mounted) return;
      FeedbackSystem.showError(context, l10n.calendarTransferFileAccessFailed);
      return;
    }
    if (result == null || result.files.isEmpty) {
      return;
    }
    if (!mounted) return;
    final path = result.files.single.path;
    if (path == null) {
      if (!mounted) return;
      FeedbackSystem.showError(context, l10n.calendarTransferFileAccessFailed);
      return;
    }
    final file = File(path);
    final format = path.toLowerCase().endsWith('.ics') ? 'ICS' : 'JSON';
    _importProgress.value = '$format · ${l10n.transferStageReading}';
    _importNotice = showTransferProgressNotice(context, _importProgress);
    try {
      final result = await _transferService.importFromFile(
        file,
        onStage: (stage) {
          if (mounted) _importProgress.value = '$format · ${stage.label(l10n)}';
        },
      );
      if (result.isFullModel && result.model != null) {
        final importedModel = result.model!;
        if (!importedModel.hasCalendarData) {
          if (!mounted) return;
          FeedbackSystem.showInfo(context, l10n.calendarTransferNoDataImport);
          return;
        }
        if (!mounted) return;
        _pendingImport = (taskCount: null, isFullModel: true);
        _importProgress.value = '$format · ${l10n.transferStageWriting}';
        context.read<B>().add(
          CalendarEvent.modelImported(model: importedModel),
        );
        return;
      }
      final tasks = result.tasks;
      if (tasks.isEmpty) {
        if (!mounted) return;
        FeedbackSystem.showInfo(context, l10n.calendarTransferNoTasksDetected);
        return;
      }
      if (!mounted) return;
      _pendingImport = (taskCount: tasks.length, isFullModel: false);
      _importProgress.value = '$format · ${l10n.transferStageWriting}';
      context.read<B>().add(CalendarEvent.tasksImported(tasks: tasks));
    } catch (error) {
      if (!mounted) return;
      FeedbackSystem.showError(
        context,
        l10n.calendarTransferImportFailedWithError(error.toString()),
      );
    } finally {
      if (_pendingImport == null) _dismissImportNotice();
    }
  }
}

class SyncStatusIndicator extends StatelessWidget {
  const SyncStatusIndicator({super.key, required this.state});

  final CalendarState state;

  @override
  Widget build(BuildContext context) {
    final (String label, Widget indicator) = _resolveVisual(context);
    return AxiTooltip(
      builder: (_) => Text(label),
      child: Semantics(label: label, child: indicator),
    );
  }

  (String, Widget) _resolveVisual(BuildContext context) {
    final l10n = context.l10n;
    final sizing = context.sizing;
    if (state.isSyncing) {
      return (l10n.calendarSyncStatusSyncing, const AxiProgressIndicator());
    }
    if (state.snapshotPublishStatus == CalendarSnapshotPublishStatus.blocked) {
      return (
        l10n.calendarSyncStatusFailed,
        Icon(
          LucideIcons.cloudAlert,
          size: sizing.menuItemIconSize,
          color: calendarDangerColor,
        ),
      );
    }
    if (state.snapshotPublishStatus == CalendarSnapshotPublishStatus.pending) {
      return (
        l10n.settingsSyncStatusNotSynced,
        Icon(
          LucideIcons.cloudAlert,
          size: sizing.menuItemIconSize,
          color: calendarWarningColor,
        ),
      );
    }
    if (state.syncError != null) {
      return (
        l10n.calendarSyncStatusFailed,
        Icon(
          LucideIcons.cloudAlert,
          size: sizing.menuItemIconSize,
          color: calendarDangerColor,
        ),
      );
    }
    if (state.lastSyncTime != null) {
      return (
        l10n.calendarSyncStatusSynced,
        Icon(
          LucideIcons.cloudCheck,
          size: sizing.menuItemIconSize,
          color: calendarSuccessColor,
        ),
      );
    }
    final Color fallbackColor = context.colorScheme.mutedForeground;
    return (
      l10n.calendarSyncStatusIdle,
      Icon(
        LucideIcons.cloud,
        size: sizing.menuItemIconSize,
        color: fallbackColor,
      ),
    );
  }
}

class _InlineSyncControls extends StatelessWidget {
  const _InlineSyncControls({required this.state, this.transferMenu});

  final CalendarState state;
  final Widget? transferMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final TextStyle statusStyle = context.textTheme.small.strong;
    final TextStyle secondaryStyle = context.textTheme.small.copyWith(
      color: context.colorScheme.mutedForeground,
    );
    final statusText = _statusTextFor(state, l10n);
    final lastSyncTime = state.lastSyncTime;
    final statusColor = _statusColorFor(context, state);
    final List<Widget> children = [
      ?transferMenu,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(statusText, style: statusStyle.copyWith(color: statusColor)),
          if (lastSyncTime != null && !state.isSyncing) ...[
            SizedBox(width: spacing.xs),
            Text(
              TimeFormatter.formatSyncTime(l10n, lastSyncTime),
              style: secondaryStyle,
            ),
          ],
          SizedBox(width: spacing.xs),
          SyncStatusIndicator(state: state),
        ],
      ),
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: _withSyncControlSpacing(children, context.spacing.s),
    );
  }
}

class _CompactSyncControls extends StatelessWidget {
  const _CompactSyncControls({required this.state, this.transferMenu});

  final CalendarState state;
  final Widget? transferMenu;

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = [
      ?transferMenu,
      SyncStatusIndicator(state: state),
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: _withSyncControlSpacing(children, context.spacing.s),
    );
  }
}

List<Widget> _withSyncControlSpacing(List<Widget> children, double gap) {
  if (children.length < 2) {
    return children;
  }
  return [
    for (int index = 0; index < children.length; index++) ...[
      if (index > 0) SizedBox(width: gap),
      children[index],
    ],
  ];
}

String _statusTextFor(CalendarState state, AppLocalizations l10n) {
  if (state.isSyncing) return l10n.calendarSyncStatusSyncing;
  if (state.snapshotPublishStatus == CalendarSnapshotPublishStatus.blocked) {
    return l10n.calendarSyncStatusFailed;
  }
  if (state.snapshotPublishStatus == CalendarSnapshotPublishStatus.pending) {
    return l10n.settingsSyncStatusNotSynced;
  }
  if (state.syncError != null) return l10n.calendarSyncStatusFailed;
  if (state.lastSyncTime != null) return l10n.calendarSyncStatusSynced;
  return l10n.calendarSyncStatusIdle;
}

Color _statusColorFor(BuildContext context, CalendarState state) {
  if (state.isSyncing) return calendarWarningColor;
  if (state.snapshotPublishStatus == CalendarSnapshotPublishStatus.blocked) {
    return calendarDangerColor;
  }
  if (state.snapshotPublishStatus == CalendarSnapshotPublishStatus.pending) {
    return calendarWarningColor;
  }
  if (state.syncError != null) return calendarDangerColor;
  if (state.lastSyncTime != null) return calendarSuccessColor;
  return context.colorScheme.mutedForeground;
}

class CalendarTaskPageOverflowScope extends InheritedWidget {
  const CalendarTaskPageOverflowScope({
    super.key,
    required this.actions,
    required super.child,
  });

  final List<AxiMenuAction> actions;

  static CalendarTaskPageOverflowScope? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CalendarTaskPageOverflowScope>();

  @override
  bool updateShouldNotify(CalendarTaskPageOverflowScope oldWidget) =>
      actions != oldWidget.actions;
}

class CalendarTransferMenuButton extends StatelessWidget {
  const CalendarTransferMenuButton({
    super.key,
    required this.hasCalendarData,
    required this.onExport,
    required this.onBackup,
    required this.onImport,
    this.additionalActions,
    this.busy = false,
    this.ghost = _defaultTransferMenuGhost,
    this.selected = false,
  });

  final bool hasCalendarData;
  final VoidCallback onExport;
  final VoidCallback onBackup;
  final VoidCallback onImport;
  final List<AxiMenuAction>? additionalActions;
  final bool busy;
  final bool ghost;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bool canExport = hasCalendarData && !busy;
    final bool canImport = !busy;
    return AxiMore(
      actions: [
        ...?additionalActions,
        ...?CalendarTaskPageOverflowScope.maybeOf(context)?.actions,
        AxiMenuAction(
          key: 'import',
          sectionLabel: context.designMode.isRefined
              ? l10n.settingsSectionData
              : null,
          icon: LucideIcons.download,
          label: l10n.calendarImportCalendar,
          description: context.designMode.isRefined
              ? l10n.calendarImportFormatsDescription
              : null,
          child: context.designMode.isRefined
              ? null
              : _CalendarTransferLabel(
                  label: l10n.calendarImportCalendar,
                  description: l10n.calendarImportFormatsDescription,
                ),
          enabled: canImport,
          onPressed: canImport ? onImport : null,
        ),
        AxiMenuAction(
          key: 'export',
          icon: LucideIcons.upload,
          label: '${l10n.calendarExportCalendar} (.ics)',
          description: context.designMode.isRefined
              ? l10n.calendarExportIcsDescription
              : null,
          child: context.designMode.isRefined
              ? null
              : _CalendarTransferLabel(
                  label: '${l10n.calendarExportCalendar} (.ics)',
                  description: l10n.calendarExportIcsDescription,
                ),
          enabled: canExport,
          onPressed: canExport ? onExport : null,
        ),
        AxiMenuAction(
          key: 'backup',
          icon: LucideIcons.archive,
          label: '${l10n.calendarBackupCalendar} (.json)',
          description: context.designMode.isRefined
              ? l10n.calendarBackupJsonDescription
              : null,
          child: context.designMode.isRefined
              ? null
              : _CalendarTransferLabel(
                  label: '${l10n.calendarBackupCalendar} (.json)',
                  description: l10n.calendarBackupJsonDescription,
                ),
          enabled: canExport,
          onPressed: canExport ? onBackup : null,
        ),
      ],
      ghost: ghost,
      selected: selected,
    );
  }
}

class _CalendarTransferLabel extends StatelessWidget {
  const _CalendarTransferLabel({
    required this.label,
    required this.description,
  });
  final String label;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.textTheme.small),
      Text(description, style: context.textTheme.muted),
    ],
  );
}
