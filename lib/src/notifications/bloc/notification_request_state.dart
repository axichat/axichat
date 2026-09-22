// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'notification_request_cubit.dart';

class NotificationRequestState {
  const NotificationRequestState({
    this.hasPermissions,
    this.hasNotificationDisplayPermission,
    this.hasReminderSchedulingPermission,
    this.isCheckingPermissions = false,
    this.isRequestingPermissions = false,
    this.permissionRequestFailed = false,
    this.isEnablingForeground = false,
    this.isDisablingForeground = false,
    this.backgroundMessagingPhase = NotificationBackgroundMessagingPhase.idle,
    this.foregroundActivationDeferredUntilRestart = false,
    required this.foregroundServiceActive,
  });

  final bool? hasPermissions;
  final bool? hasNotificationDisplayPermission;
  final bool? hasReminderSchedulingPermission;
  final bool isCheckingPermissions;
  final bool isRequestingPermissions;
  final bool permissionRequestFailed;
  final bool isEnablingForeground;
  final bool isDisablingForeground;
  final NotificationBackgroundMessagingPhase backgroundMessagingPhase;
  final bool foregroundActivationDeferredUntilRestart;
  final bool foregroundServiceActive;

  bool get isBusy =>
      isCheckingPermissions ||
      isRequestingPermissions ||
      isEnablingForeground ||
      isDisablingForeground ||
      backgroundMessagingPhase.isBusy;

  NotificationRequestState copyWith({
    bool? hasPermissions,
    bool? hasNotificationDisplayPermission,
    bool? hasReminderSchedulingPermission,
    bool? isCheckingPermissions,
    bool? isRequestingPermissions,
    bool? permissionRequestFailed,
    bool? isEnablingForeground,
    bool? isDisablingForeground,
    NotificationBackgroundMessagingPhase? backgroundMessagingPhase,
    bool? foregroundActivationDeferredUntilRestart,
    bool? foregroundServiceActive,
  }) {
    return NotificationRequestState(
      hasPermissions: hasPermissions ?? this.hasPermissions,
      hasNotificationDisplayPermission:
          hasNotificationDisplayPermission ??
          this.hasNotificationDisplayPermission,
      hasReminderSchedulingPermission:
          hasReminderSchedulingPermission ??
          this.hasReminderSchedulingPermission,
      isCheckingPermissions:
          isCheckingPermissions ?? this.isCheckingPermissions,
      isRequestingPermissions:
          isRequestingPermissions ?? this.isRequestingPermissions,
      permissionRequestFailed:
          permissionRequestFailed ?? this.permissionRequestFailed,
      isEnablingForeground: isEnablingForeground ?? this.isEnablingForeground,
      isDisablingForeground:
          isDisablingForeground ?? this.isDisablingForeground,
      backgroundMessagingPhase:
          backgroundMessagingPhase ?? this.backgroundMessagingPhase,
      foregroundActivationDeferredUntilRestart:
          foregroundActivationDeferredUntilRestart ??
          this.foregroundActivationDeferredUntilRestart,
      foregroundServiceActive:
          foregroundServiceActive ?? this.foregroundServiceActive,
    );
  }
}
