// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/view/shell/feedback_system.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/notifications/bloc/notification_request_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class CalendarSyncWarningFeedback {
  CalendarSyncWarningFeedback._();

  static void show(
    BuildContext context, {
    required CalendarSyncWarning warning,
  }) {
    final l10n = context.l10n;
    final (String title, String message) = switch (warning.type) {
      CalendarSyncWarningType.snapshotUnavailable => (
        l10n.calendarSyncWarningSnapshotTitle,
        l10n.calendarSyncWarningSnapshotMessage,
      ),
      CalendarSyncWarningType.archiveIncomplete => (
        l10n.calendarSyncWarningArchiveTitle,
        l10n.calendarSyncWarningArchiveMessage,
      ),
      CalendarSyncWarningType.reminderNotificationsDisabled => (
        l10n.calendarSyncedReminderNoticeTitle,
        l10n.calendarSyncedReminderNoticeMessage,
      ),
    };
    FeedbackSystem.showWarning(context, message, title: title);
  }
}

class CalendarReminderPermissionFeedback<B extends BaseCalendarBloc>
    extends StatelessWidget {
  const CalendarReminderPermissionFeedback({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      BlocListener<NotificationRequestCubit, NotificationRequestState>(
        listenWhen: (previous, current) =>
            previous.hasNotificationDisplayPermission !=
                current.hasNotificationDisplayPermission ||
            previous.hasReminderSchedulingPermission !=
                current.hasReminderSchedulingPermission,
        listener: (context, state) =>
            context.read<B>().add(const CalendarEvent.dataChanged()),
        child: BlocSelector<B, CalendarState, bool>(
          selector: (state) => state.reminderPermissionNeeded,
          builder: (context, blocked) =>
              _ReminderPermissionNotice<B>(blocked: blocked, child: child),
        ),
      );
}

class _ReminderPermissionNotice<B extends BaseCalendarBloc>
    extends StatefulWidget {
  const _ReminderPermissionNotice({required this.blocked, required this.child});

  final bool blocked;
  final Widget child;

  @override
  State<_ReminderPermissionNotice<B>> createState() =>
      _ReminderPermissionNoticeState<B>();
}

class _ReminderPermissionNoticeState<B extends BaseCalendarBloc>
    extends State<_ReminderPermissionNotice<B>> {
  bool _dismissed = false;

  @override
  void didUpdateWidget(covariant _ReminderPermissionNotice<B> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.blocked) _dismissed = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (widget.blocked && !_dismissed)
          PersistentFeedback(
            feedback: FeedbackMessage(
              tone: FeedbackTone.error,
              title: l10n.calendarSyncedReminderNoticeTitle,
              message: l10n.calendarSyncedReminderNoticeMessage,
            ),
            onDismiss: () => setState(() => _dismissed = true),
            action:
                BlocSelector<
                  NotificationRequestCubit,
                  NotificationRequestState,
                  bool
                >(
                  selector: (state) => state.isRequestingPermissions,
                  builder: (context, requesting) => AxiButton.outline(
                    size: AxiButtonSize.sm,
                    onPressed: requesting
                        ? null
                        : () async {
                            await context
                                .read<NotificationRequestCubit>()
                                .requestReminderPermissions();
                            if (!context.mounted) return;
                            context.read<B>().add(
                              const CalendarEvent.dataChanged(),
                            );
                          },
                    child: Text(l10n.calendarSyncedReminderEnableAction),
                  ),
                ),
          ),
      ],
    );
  }
}
