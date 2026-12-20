// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/bloc/chat_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/models/calendar_critical_path.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_task.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/calendar/view/sidebar/critical_path_copy_sheet.dart';
import 'package:axichat/src/calendar/view/tasks/fragment_card.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

const List<InlineSpan> _emptyInlineSpans = <InlineSpan>[];

class ChatCalendarCriticalPathCard extends StatefulWidget {
  const ChatCalendarCriticalPathCard({
    super.key,
    required this.path,
    required this.tasks,
    required this.canAddToPersonal,
    required this.canAddToChat,
    this.onCopyToPersonalCalendar,
    this.footerDetails = _emptyInlineSpans,
  }) : assert(
         !canAddToPersonal || onCopyToPersonalCalendar != null,
         'Personal calendar access must be wired explicitly when enabled.',
       );

  final CalendarCriticalPath path;
  final List<CalendarTask> tasks;
  final List<InlineSpan> footerDetails;
  final bool canAddToPersonal;
  final bool canAddToChat;
  final Future<bool> Function(
    CalendarModel model,
    String pathId,
    Set<String> taskIds,
  )?
  onCopyToPersonalCalendar;

  @override
  State<ChatCalendarCriticalPathCard> createState() =>
      _ChatCalendarCriticalPathCardState();
}

class _ChatCalendarCriticalPathCardState
    extends State<ChatCalendarCriticalPathCard> {
  Completer<bool>? _pendingImportCompleter;

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChatCalendarBloc, CalendarState>(
      listenWhen: (previous, current) =>
          previous.isLoading != current.isLoading,
      listener: _handleCalendarStateChanged,
      child: CalendarFragmentCard(
        fragment: CalendarFragment.criticalPath(
          path: widget.path,
          tasks: widget.tasks,
        ),
        footerDetails: widget.footerDetails,
        onTap: () => _handleCopy(context),
      ),
    );
  }

  Future<void> _handleCopy(BuildContext context) async {
    if (!widget.canAddToPersonal && !widget.canAddToChat) {
      FeedbackSystem.showExplanation(
        context,
        context.l10n.chatCriticalPathCopyUnavailableMessage,
      );
      return;
    }

    final decision = await showCalendarCriticalPathCopySheet(
      context: context,
      path: widget.path,
      tasks: widget.tasks,
      canAddToPersonal: widget.canAddToPersonal,
      canAddToChat: widget.canAddToChat,
    );
    if (decision == null) {
      return;
    }
    if (!context.mounted) {
      return;
    }

    final importModel = _importModel();
    final importPath = importModel.criticalPaths[widget.path.id];
    final taskIds = <String>{}..addAll(importPath?.taskIds ?? const <String>[]);
    final onCopyToPersonalCalendar = widget.onCopyToPersonalCalendar;
    final canCopyToPersonal =
        widget.canAddToPersonal && onCopyToPersonalCalendar != null;
    final canCopyToChat = widget.canAddToChat;
    var didCopy = false;
    if (decision.addToPersonal && canCopyToPersonal) {
      final copied = await onCopyToPersonalCalendar(
        importModel,
        widget.path.id,
        taskIds,
      );
      didCopy = didCopy || copied;
    }
    if (decision.addToChat && canCopyToChat) {
      if (!context.mounted) {
        return;
      }
      final copied = await _copyCriticalPathToCalendar(
        bloc: context.read<ChatCalendarBloc>(),
        model: importModel,
      );
      didCopy = didCopy || copied;
    }

    if (!context.mounted) {
      return;
    }
    if (didCopy) {
      FeedbackSystem.showSuccess(
        context,
        context.l10n.chatCriticalPathCopySuccessMessage,
      );
    }
  }

  CalendarModel _importModel() {
    final availableIds = widget.tasks.map((task) => task.id).toSet();
    final orderedIds = widget.path.taskIds
        .where(availableIds.contains)
        .toList(growable: false);
    final resolvedPath = widget.path.copyWith(taskIds: orderedIds);
    final taskMap = <String, CalendarTask>{
      for (final task in widget.tasks) task.id: task,
    };
    final base = CalendarModel.empty();
    final withTasks = taskMap.isEmpty ? base : base.replaceTasks(taskMap);
    return withTasks.addCriticalPath(resolvedPath);
  }

  Future<bool> _copyCriticalPathToCalendar({
    required BaseCalendarBloc bloc,
    required CalendarModel model,
  }) async {
    if (_pendingImportCompleter != null || bloc.state.isLoading) {
      FeedbackSystem.showExplanation(
        context,
        context.l10n.chatCriticalPathCopyUnavailableMessage,
      );
      return false;
    }
    final completer = Completer<bool>();
    _pendingImportCompleter = completer;
    bloc.add(CalendarEvent.modelImported(model: model));
    try {
      return await completer.future.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _pendingImportCompleter = null;
      return false;
    }
  }

  void _handleCalendarStateChanged(BuildContext _, CalendarState state) {
    final completer = _pendingImportCompleter;
    if (completer == null || completer.isCompleted || state.isLoading) {
      return;
    }
    if (state.importError == null &&
        state.lastImportedTaskIds.isEmpty &&
        state.lastImportedModelChecksum == null) {
      return;
    }
    _pendingImportCompleter = null;
    completer.complete(state.importError == null);
  }
}
