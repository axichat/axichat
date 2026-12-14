// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/view/calendar_export_saver.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/models/recurrence_utils.dart';
import 'package:axichat/src/calendar/models/calendar_exceptions.dart';
import 'package:axichat/src/calendar/task/task_share_formatter.dart';
import 'package:axichat/src/calendar/view/grid/task_interaction_controller.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/sidebar/critical_path_panel.dart';
import 'package:axichat/src/calendar/view/tasks/calendar_task_share_sheet.dart';
import 'package:axichat/src/calendar/view/tasks/edit_task_dropdown.dart';
import 'package:axichat/src/common/ui/feedback_toast.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class CalendarTaskSheetActions<B extends BaseCalendarBloc> {
  const CalendarTaskSheetActions({
    required this.context,
    required this.locate,
    required this.clipboardController,
  });

  final BuildContext context;
  final T Function<T>() locate;
  final CalendarTaskClipboardController clipboardController;

  List<TaskContextAction> selectionActions(
    CalendarTask task,
    CalendarState state, {
    ValueChanged<CalendarEvent>? onSelectionRequested,
  }) {
    void select(CalendarEvent event) {
      if (onSelectionRequested != null) {
        onSelectionRequested(event);
      } else {
        locate<B>().add(event);
      }
    }

    return [
      TaskContextAction(
        key: (task.id, 'select'),
        icon: state.selectedTaskIds.contains(task.id)
            ? Icons.check_box
            : Icons.check_box_outline_blank,
        label: state.selectedTaskIds.contains(task.id)
            ? context.l10n.calendarDeselectTask
            : state.isSelectionMode
            ? context.l10n.calendarAddToSelection
            : context.l10n.calendarSelectTask,
        onSelected: () => select(
          state.isSelectionMode
              ? CalendarEvent.selectionToggled(taskId: task.id)
              : CalendarEvent.selectionModeEntered(taskId: task.id),
        ),
      ),
      TaskContextAction(
        key: 'select-all',
        icon: Icons.select_all,
        label: context.l10n.calendarSelectAllTasks,
        onSelected: () => select(const CalendarEvent.selectionAllRequested()),
      ),
    ];
  }

  List<TaskContextAction> forTask(
    CalendarTask task,
    CalendarState state, {
    required VoidCallback onExport,
    required bool Function() isExportEnabled,
    required Listenable exportEnabledListenable,
    ValueChanged<CalendarEvent>? onSelectionRequested,
  }) => [
    ...selectionActions(
      task,
      state,
      onSelectionRequested: onSelectionRequested,
    ),
    if (!task.isOccurrence)
      TaskContextAction(
        key: (task.id, 'copy-template'),
        icon: Icons.copy_outlined,
        label: context.l10n.calendarCopyTemplate,
        onSelected: () {
          clipboardController.setTemplate(task.forClipboardTemplate());
          FeedbackSystem.showTaskCopiedForPaste(context);
        },
      ),
    TaskContextAction(
      key: (task.id, 'copy'),
      icon: Icons.copy_outlined,
      label: context.l10n.chatActionCopy,
      onSelected: () => copyForPaste(task),
    ),
    TaskContextAction(
      key: (task.id, 'share'),
      icon: LucideIcons.send,
      label: context.l10n.commonShare,
      onSelected: () => share(task),
    ),
    TaskContextAction(
      key: (task.id, 'copy-share-text'),
      icon: Icons.share_outlined,
      label: context.l10n.calendarCopyToClipboardAction,
      onSelected: () => copyShareText(task),
    ),
    TaskContextAction(
      key: (task.id, 'export-ics'),
      icon: Icons.file_download_outlined,
      label: context.l10n.calendarExportFormatIcsTitle,
      onSelected: onExport,
      isEnabled: isExportEnabled,
      enabledListenable: exportEnabledListenable,
    ),
    TaskContextAction(
      key: (task.id, 'add-to-path'),
      icon: Icons.route,
      label: context.l10n.calendarAddToCriticalPath,
      isEnabled: () => !task.hasRecurrenceData,
      onSelected: () => addToPath(task),
    ),
  ];

  void copyForPaste(CalendarTask task) {
    clipboardController.setTemplate(task.forClipboardInstance());
    FeedbackSystem.showTaskCopiedForPaste(context);
  }

  Future<void> copyShareText(CalendarTask task) async {
    final zone = context.read<SettingsCubit?>()?.state.displayTimeZone;
    final schedule = locate<B>().state.displayTask(task, zone: zone);
    await Clipboard.setData(
      ClipboardData(text: schedule.toShareText(context.l10n)),
    );
    if (context.mounted) {
      FeedbackSystem.showExplanation(
        context,
        context.l10n.calendarTaskCopiedClipboard,
        tone: FeedbackTone.success,
      );
    }
  }

  Future<void> share(CalendarTask task) =>
      showCalendarTaskShareSheet(context: context, task: task);

  Future<void> export(CalendarTask task) async {
    try {
      final export = locate<B>().exportSavedTasksIcs;
      await saveCalendarExport(
        context: context,
        prepare: () => export(taskIds: [task.id]),
      );
    } on CalendarException catch (error) {
      _showExportFailure(error);
    } on FileSystemException catch (error) {
      _showExportFailure(error);
    } on PlatformException catch (error) {
      _showExportFailure(error);
    } on MissingPlatformDirectoryException catch (error) {
      _showExportFailure(error);
    } on FormatException catch (error) {
      _showExportFailure(error);
    }
  }

  void _showExportFailure(Object error) {
    if (context.mounted) {
      FeedbackSystem.showError(
        context,
        calendarExportFailureMessage(error, context.l10n),
      );
    }
  }

  Future<void> addToPath(CalendarTask task) =>
      addTaskToCriticalPath(context: context, bloc: locate<B>(), task: task);
}
