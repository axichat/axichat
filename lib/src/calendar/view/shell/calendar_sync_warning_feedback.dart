// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/bloc/base_calendar_bloc.dart';
import 'package:axichat/src/calendar/bloc/calendar_event.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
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
        listener: (context, _) =>
            context.read<B>().add(const CalendarEvent.dataChanged()),
        child: BlocSelector<B, CalendarState, ReminderAlertIssue?>(
          selector: (state) => state.reminderAlertIssue,
          builder: (_, issue) => _ReminderNotice<B>(issue: issue, child: child),
        ),
      );
}

class _ReminderNotice<B extends BaseCalendarBloc> extends StatefulWidget {
  const _ReminderNotice({required this.issue, required this.child});

  final ReminderAlertIssue? issue;
  final Widget child;

  @override
  State<_ReminderNotice<B>> createState() => _ReminderNoticeState<B>();
}

class _ReminderNoticeState<B extends BaseCalendarBloc>
    extends State<_ReminderNotice<B>> {
  bool _dismissed = false;

  @override
  void didUpdateWidget(covariant _ReminderNotice<B> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.issue != oldWidget.issue) _dismissed = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final issue = widget.issue;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (issue != null && !_dismissed)
          PersistentFeedback(
            feedback: FeedbackMessage(
              tone: issue == ReminderAlertIssue.notificationPermission
                  ? FeedbackTone.error
                  : FeedbackTone.warning,
              title: issue == ReminderAlertIssue.notificationPermission
                  ? l10n.calendarSyncedReminderNoticeTitle
                  : l10n.calendarReminderLimitedTitle,
              message: switch (issue) {
                ReminderAlertIssue.notificationPermission =>
                  l10n.calendarSyncedReminderNoticeMessage,
                ReminderAlertIssue.exactAlarmPermission =>
                  l10n.calendarReminderAlarmPermissionMessage,
                ReminderAlertIssue.capacity =>
                  l10n.calendarReminderCapacityMessage,
                ReminderAlertIssue.appOnly =>
                  l10n.calendarReminderAppOnlyMessage,
                ReminderAlertIssue.appOnlyCapacity =>
                  l10n.calendarReminderAppOnlyCapacityMessage,
                ReminderAlertIssue.unavailable =>
                  l10n.calendarReminderUnavailableMessage,
              },
            ),
            onDismiss: () => setState(() => _dismissed = true),
            action: !issue.requiresPermission
                ? null
                : BlocSelector<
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
