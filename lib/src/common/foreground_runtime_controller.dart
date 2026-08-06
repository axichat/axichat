// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/main.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/xmpp/connection/foreground_socket.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:logging/logging.dart';

enum ForegroundActivationResult {
  active,
  deferredUntilRestart,
  unavailable,
  failed;

  bool get shouldPersistPreference {
    switch (this) {
      case ForegroundActivationResult.active:
      case ForegroundActivationResult.deferredUntilRestart:
        return true;
      case ForegroundActivationResult.unavailable:
      case ForegroundActivationResult.failed:
        return false;
    }
  }
}

class ForegroundRuntimeController {
  ForegroundRuntimeController({
    required Capability capability,
    required NotificationService notificationService,
    required XmppService xmppService,
    required EmailService emailService,
    ForegroundTaskBridge? foregroundBridge,
  }) : _capability = capability,
       _notificationService = notificationService,
       _xmppService = xmppService,
       _emailService = emailService,
       _foregroundBridge = foregroundBridge;

  final Capability _capability;
  final NotificationService _notificationService;
  final XmppService _xmppService;
  final EmailService _emailService;
  final ForegroundTaskBridge? _foregroundBridge;
  final Logger _log = Logger('ForegroundRuntimeController');
  Future<void> _runtimeOperation = Future<void>.value();

  ForegroundTaskBridge get _bridge => _foregroundBridge ?? foregroundTaskBridge;

  bool get _usesPlatformForegroundService =>
      _capability.usesPlatformForegroundService;

  bool get isActive => foregroundServiceActive.value;

  Future<T> _serializeRuntimeOperation<T>(Future<T> Function() operation) {
    final previousOperation = _runtimeOperation;
    final operationCompleted = Completer<void>();
    _runtimeOperation = operationCompleted.future;

    return () async {
      await previousOperation;
      try {
        return await operation();
      } finally {
        operationCompleted.complete();
      }
    }();
  }

  Future<void> prepareForNextXmppConnection({required bool desired}) =>
      _serializeRuntimeOperation(
        () => _prepareForNextXmppConnection(desired: desired),
      );

  Future<void> _prepareForNextXmppConnection({required bool desired}) async {
    if (!desired ||
        !_capability.canBackgroundMessaging ||
        !await _notificationService.hasAllNotificationPermissions()) {
      _setForegroundIntent(false);
      if (_usesPlatformForegroundService) {
        await _setEmailKeepaliveStopped();
        await _refreshActualState(fallback: foregroundServiceActive.value);
      } else {
        _setRuntimeActive(false);
      }
      return;
    }
    _setForegroundIntent(true);
    await _setEmailKeepaliveStopped();
  }

  Future<bool> restoreIfPreferred({required bool desired}) =>
      _serializeRuntimeOperation(() => _restoreIfPreferred(desired: desired));

  Future<bool> _restoreIfPreferred({required bool desired}) async {
    if (!desired) {
      return _disableForUserToggle();
    }
    final result = await _activateForegroundRuntime(
      allowCurrentSessionMigration: true,
    );
    return result == ForegroundActivationResult.active;
  }

  Future<ForegroundActivationResult> enableForUserToggle({
    bool allowCurrentSessionMigration = false,
  }) => _serializeRuntimeOperation(
    () => _activateForegroundRuntime(
      allowCurrentSessionMigration: allowCurrentSessionMigration,
    ),
  );

  Future<ForegroundActivationResult> _activateForegroundRuntime({
    required bool allowCurrentSessionMigration,
  }) async {
    if (!_capability.canBackgroundMessaging) {
      await _disableForUserToggle();
      return ForegroundActivationResult.unavailable;
    }
    if (!await _notificationService.hasAllNotificationPermissions()) {
      await _disableForUserToggle();
      return ForegroundActivationResult.unavailable;
    }
    if (_xmppService.connected &&
        !_xmppService.usingForegroundSocket &&
        !allowCurrentSessionMigration) {
      _setForegroundIntent(false);
      return ForegroundActivationResult.deferredUntilRestart;
    }
    _setForegroundIntent(true);
    initForegroundService();
    if (await _refreshActualState(fallback: false)) {
      return await _refreshActiveRuntime(
            allowCurrentSessionMigration: allowCurrentSessionMigration,
          )
          ? ForegroundActivationResult.active
          : ForegroundActivationResult.failed;
    }

    try {
      if (!_xmppService.connected) {
        await _setEmailKeepaliveStopped();
        return await _isRuntimeReadyForCurrentTransport(
              allowPendingSocketStart: true,
            )
            ? ForegroundActivationResult.active
            : ForegroundActivationResult.failed;
      }
      final foregroundSocketActive = await _xmppService
          .ensureForegroundSocketIfActive();
      await _setEmailKeepaliveStopped();
      if (foregroundSocketActive &&
          await _isRuntimeReadyForCurrentTransport(
            requireNotificationSnapshot: true,
          )) {
        return ForegroundActivationResult.active;
      }
      _log.warning(
        'Foreground preference is enabled but runtime did not start.',
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to restore foreground runtime.', error, stackTrace);
    }
    await _reconcileFailedStart();
    return ForegroundActivationResult.failed;
  }

  Future<bool> disableForUserToggle() =>
      _serializeRuntimeOperation(_disableForUserToggle);

  Future<bool> _disableForUserToggle() async {
    if (!_usesPlatformForegroundService) {
      _setForegroundIntent(false);
      _setRuntimeActive(false);
      return true;
    }

    var migrationSucceeded = false;
    var emailKeepaliveStopped = false;
    try {
      migrationSucceeded = await _xmppService.disableForegroundSocketIfActive();
      if (migrationSucceeded) {
        emailKeepaliveStopped = await _setEmailKeepaliveStopped();
      }
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to stop foreground runtime.', error, stackTrace);
    }

    var stillRunning = await _refreshActualState(
      fallback: foregroundServiceActive.value,
    );
    if (migrationSucceeded && emailKeepaliveStopped && stillRunning) {
      await _forceStopForegroundService(
        reason: 'foreground runtime disabled by user',
      );
      stillRunning = await _refreshActualState(fallback: false);
    }
    final disabled =
        migrationSucceeded && emailKeepaliveStopped && !stillRunning;
    if (disabled) {
      _setForegroundIntent(false);
    }
    return disabled;
  }

  Future<bool> forceStopAfterExplicitSessionEnd() =>
      _serializeRuntimeOperation(_forceStopAfterExplicitSessionEnd);

  Future<bool> _forceStopAfterExplicitSessionEnd() async {
    if (!_usesPlatformForegroundService) {
      _setForegroundIntent(false);
      _setRuntimeActive(false);
      return true;
    }

    var emailKeepaliveStopped = false;
    try {
      emailKeepaliveStopped = await _setEmailKeepaliveStopped();
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to stop email keepalive after explicit session end.',
        error,
        stackTrace,
      );
    }
    var foregroundSocketReleased = false;
    try {
      foregroundSocketReleased = await _xmppService
          .disableForegroundSocketIfActive();
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to release foreground socket after explicit session end.',
        error,
        stackTrace,
      );
    }
    final wasRunning = await _forceStopForegroundService(
      reason: 'explicit session end',
    );
    final stillRunning = await _refreshActualState(fallback: false);
    if (!stillRunning) {
      _setForegroundIntent(false);
    }
    return (emailKeepaliveStopped &&
            foregroundSocketReleased &&
            !stillRunning) ||
        (wasRunning && !stillRunning);
  }

  Future<bool> refreshAfterSessionEnd() =>
      _serializeRuntimeOperation(_refreshAfterSessionEnd);

  Future<bool> _refreshAfterSessionEnd() async {
    final running = await _refreshActualState(
      fallback: foregroundServiceActive.value,
    );
    if (!running) {
      _setForegroundIntent(false);
    }
    return running;
  }

  Future<bool> _refreshActualState({bool fallback = false}) async {
    if (!_usesPlatformForegroundService) {
      _setRuntimeActive(false);
      return false;
    }

    var running = fallback;
    try {
      running = await _bridge.isRunning();
    } on Exception catch (error, stackTrace) {
      _log.finer(
        'Failed to inspect foreground runtime state.',
        error,
        stackTrace,
      );
    }
    _setRuntimeActive(running);
    return running;
  }

  Future<bool> _forceStopForegroundService({required String reason}) async {
    if (!_usesPlatformForegroundService) {
      _setRuntimeActive(false);
      return true;
    }

    try {
      final stopped = await _bridge.stopIfRunning();
      if (stopped) {
        _log.info('Force-stopped foreground service: reason=$reason');
      }
      return stopped;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to force-stop foreground service: reason=$reason',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<bool> _refreshActiveRuntime({
    required bool allowCurrentSessionMigration,
  }) async {
    if (!_usesPlatformForegroundService) {
      return true;
    }

    try {
      if (_xmppService.connected) {
        if (_xmppService.usingForegroundSocket ||
            allowCurrentSessionMigration) {
          if (await _xmppService.ensureForegroundSocketIfActive()) {
            await _setEmailKeepaliveStopped();
            if (await _isRuntimeReadyForCurrentTransport(
              requireNotificationSnapshot: true,
            )) {
              return true;
            }
          }
        }
      } else {
        await _setEmailKeepaliveStopped();
        if (await _isRuntimeReadyForCurrentTransport(
          allowPendingSocketStart: true,
        )) {
          return true;
        }
      }
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to refresh foreground runtime.', error, stackTrace);
    }
    await _reconcileFailedStart();
    return false;
  }

  Future<bool> _isRuntimeReadyForCurrentTransport({
    bool allowPendingSocketStart = false,
    bool requireNotificationSnapshot = false,
  }) async {
    final running = await _refreshActualState(
      fallback: foregroundServiceActive.value,
    );
    if (!_usesPlatformForegroundService) {
      return true;
    }
    if (!_xmppService.connected) {
      return allowPendingSocketStart || running;
    }
    if (!running || !_xmppService.usingForegroundSocket) {
      return false;
    }
    if (!requireNotificationSnapshot) {
      return true;
    }
    return _xmppService.ensureForegroundNotificationSnapshotReady();
  }

  Future<void> _reconcileFailedStart() async {
    if (_usesPlatformForegroundService) {
      try {
        await _emailService.setForegroundKeepalive(false);
      } on Exception catch (error, stackTrace) {
        _log.finer(
          'Failed to roll back email foreground keepalive.',
          error,
          stackTrace,
        );
      }
    }
    try {
      if (_usesPlatformForegroundService) {
        await _xmppService.disableForegroundSocketIfActive();
        await _forceStopForegroundService(
          reason: 'failed foreground runtime start',
        );
      } else {
        _setRuntimeActive(false);
      }
    } on Exception catch (error, stackTrace) {
      _log.finer('Failed to roll back foreground runtime.', error, stackTrace);
    }
    _setForegroundIntent(false);
    await _refreshActualState(fallback: false);
  }

  Future<bool> _setEmailKeepaliveStopped() async {
    try {
      await _emailService.setForegroundKeepalive(false);
      return true;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to stop email foreground keepalive.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  void _setRuntimeActive(bool active) {
    if (foregroundServiceActive.value != active) {
      foregroundServiceActive.value = active;
    }
  }

  void _setForegroundIntent(bool enabled) {
    withForeground = enabled;
  }
}
