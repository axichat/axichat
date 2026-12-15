// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';

class CalendarTaskFeedbackObserver<B extends BaseCalendarBloc>
    extends StatefulWidget {
  const CalendarTaskFeedbackObserver({
    super.key,
    required this.child,
    required this.onEvent,
  });

  final Widget child;
  final ValueChanged<CalendarEvent> onEvent;

  @override
  State<CalendarTaskFeedbackObserver<B>> createState() =>
      _CalendarTaskFeedbackObserverState<B>();
}

class _CalendarTaskFeedbackObserverState<B extends BaseCalendarBloc>
    extends State<CalendarTaskFeedbackObserver<B>> {
  final _undoFeedbackChanges = StreamController<void>.broadcast();
  Set<String> _undoableOperationIds = const {};

  Alignment? get _undoAlignment =>
      defaultTargetPlatform.isMobile ? null : Alignment.bottomRight;

  @override
  void dispose() {
    _undoFeedbackChanges.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<B, CalendarState>(
      listenWhen: (previous, current) =>
          previous.taskOperation != current.taskOperation ||
          !setEquals(
            previous.undoableTaskOperationIds,
            current.undoableTaskOperationIds,
          ),
      listener: (context, state) {
        _undoableOperationIds = state.undoableTaskOperationIds;
        _undoFeedbackChanges.add(null);
        final operation = state.taskOperation;
        if (operation == null) return;
        if (operation.addedTasks.isNotEmpty) {
          _showAddedFeedback(context, operation);
        }
        if (operation.removedTasks.isNotEmpty) {
          _showRemovedFeedback(context, operation);
        }
      },
      child: widget.child,
    );
  }

  void _showAddedFeedback(
    BuildContext context,
    CalendarModelOperation operation,
  ) {
    final l10n = context.l10n;
    final tasks = operation.addedTasks;
    final onEvent = widget.onEvent;
    final message = tasks.length == 1
        ? l10n.calendarTaskAddedMessage(tasks.first.title)
        : l10n.calendarTasksAddedMessage(tasks.length);
    FeedbackSystem.showSuccess(
      context,
      message,
      alignment: _undoAlignment,
      action: _CalendarUndoAction(
        changes: _undoFeedbackChanges.stream,
        isAvailable: () =>
            mounted && _undoableOperationIds.contains(operation.id),
        label: l10n.calendarUndo,
        onAction: () {
          onEvent(
            CalendarEvent.operationUndoRequested(operationId: operation.id),
          );
        },
      ),
    );
  }

  void _showRemovedFeedback(
    BuildContext context,
    CalendarModelOperation operation,
  ) {
    final l10n = context.l10n;
    final tasks = operation.removedTasks;
    final onEvent = widget.onEvent;

    final message = tasks.length == 1
        ? l10n.calendarTaskRemovedMessage(tasks.first.title)
        : l10n.calendarTasksRemovedMessage(tasks.length);

    FeedbackSystem.showWarning(
      context,
      message,
      title: l10n.calendarTaskRemovedTitle,
      alignment: _undoAlignment,
      action: _CalendarUndoAction(
        changes: _undoFeedbackChanges.stream,
        isAvailable: () =>
            mounted && _undoableOperationIds.contains(operation.id),
        label: l10n.calendarUndo,
        onAction: () {
          onEvent(
            CalendarEvent.operationUndoRequested(operationId: operation.id),
          );
        },
      ),
    );
  }
}

class _CalendarUndoAction extends StatelessWidget {
  const _CalendarUndoAction({
    required this.changes,
    required this.isAvailable,
    required this.label,
    required this.onAction,
  });

  final Stream<void> changes;
  final bool Function() isAvailable;
  final String label;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: changes,
    builder: (context, snapshot) =>
        snapshot.connectionState != ConnectionState.done && isAvailable()
        ? AxiButton.outline(
            size: AxiButtonSize.sm,
            onPressed: () {
              if (!isAvailable()) return;
              if (ShadToaster.maybeOf(context) == null) {
                ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
              } else {
                AxiToaster.dismiss(context);
              }
              onAction();
            },
            child: Text(label),
          )
        : const SizedBox.shrink(),
  );
}
