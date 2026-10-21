// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/main.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/network_availability.dart';
import 'package:axichat/src/common/startup/android_messaging_runtime.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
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
    Future<void> Function(String)? updateStatus,
  }) : _capability = capability,
       _notificationService = notificationService,
       _xmppService = xmppService,
       _emailService = emailService,
       _foregroundBridge = foregroundBridge,
       _updateStatus =
           updateStatus ?? AndroidMessagingRuntime.instance.updateStatus {
    _connectivitySubscription = _xmppService.connectivityStream.listen((_) {
      _publishStatus();
    });
    _emailSubscription = _emailService.syncStateStream.listen(
      (_) => _publishStatus(),
    );
    _networkSubscription = NetworkAvailabilityService.instance.stream.listen(
      (_) => _publishStatus(),
    );
    AndroidMessagingRuntime.instance.workerGeneration.addListener(
      _handleWorkerChanged,
    );
    _xmppService.beforeTerminalForegroundRelease = _retainUsefulEmailRuntime;
  }

  final Capability _capability;
  final NotificationService _notificationService;
  final XmppService _xmppService;
  final EmailService _emailService;
  final ForegroundTaskBridge? _foregroundBridge;
  final Future<void> Function(String) _updateStatus;
  final Logger _log = Logger('ForegroundRuntimeController');
  Future<void> _runtimeOperation = Future<void>.value();
  late final StreamSubscription<ConnectionState> _connectivitySubscription;
  late final StreamSubscription<EmailSyncState> _emailSubscription;
  late final StreamSubscription<NetworkAvailability> _networkSubscription;
  bool _xmppEnabled = true;
  bool _emailEnabled = false;

  void updateConfiguration({
    required bool xmppEnabled,
    required bool emailEnabled,
  }) {
    _xmppEnabled = xmppEnabled;
    _emailEnabled = emailEnabled;
    _publishStatus();
  }

  void _handleWorkerChanged() {
    _publishStatus();
    _xmppService.scheduleForegroundNotificationSnapshotPublish();
  }

  void _publishStatus() {
    if (!_usesPlatformForegroundService || !withForeground) return;
    final strings = _xmppService.localizations;
    final xmppReady =
        _xmppEnabled &&
        _xmppService.connected &&
        _xmppService.negotiatedForegroundWorkerGeneration != null &&
        _xmppService.negotiatedForegroundWorkerGeneration ==
            AndroidMessagingRuntime.instance.workerGeneration.value;
    final emailReady =
        _emailEnabled &&
        _emailService.hasActiveSession &&
        _emailService.isRunning &&
        _emailService.syncState.status == EmailSyncStatus.ready;
    final String text;
    if (NetworkAvailabilityService.instance.current.isUnavailable) {
      text = strings.backgroundMessagingWaitingForNetwork;
    } else if ((_xmppEnabled || _emailEnabled) &&
        (!_xmppEnabled || xmppReady) &&
        (!_emailEnabled || emailReady)) {
      text = strings.connectivityStatusConnected;
    } else if (xmppReady || emailReady) {
      text = strings.backgroundMessagingPartiallyConnected;
    } else if (_xmppService.reconnectBlocked ||
        (_emailEnabled && _emailService.syncState.requiresAttention)) {
      text = strings.backgroundMessagingActionRequired;
    } else if (_xmppService.connectionState == ConnectionState.connecting) {
      text = strings.connectivityStatusConnecting;
    } else {
      text = strings.backgroundMessagingReconnecting;
    }
    unawaited(_updateStatus(text));
  }

  Future<void> _retainUsefulEmailRuntime() async {
    if (!withForeground ||
        !_emailEnabled ||
        !_emailService.hasActiveSession ||
        !await _notificationService.hasAllNotificationPermissions()) {
      return;
    }
    await _emailService.setForegroundKeepalive(true);
    _publishStatus();
  }

  Future<void> dispose() async {
    AndroidMessagingRuntime.instance.workerGeneration.removeListener(
      _handleWorkerChanged,
    );
    _xmppService.beforeTerminalForegroundRelease = null;
    await _connectivitySubscription.cancel();
    await _emailSubscription.cancel();
    await _networkSubscription.cancel();
  }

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
    return await _refreshActiveRuntime(
          allowCurrentSessionMigration: allowCurrentSessionMigration,
        )
        ? ForegroundActivationResult.active
        : ForegroundActivationResult.failed;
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
      if (_emailEnabled && _emailService.hasActiveSession) {
        await _emailService.setForegroundKeepalive(true);
      } else {
        await _setEmailKeepaliveStopped();
      }
      if (_xmppEnabled && _xmppService.connected) {
        if (_xmppService.usingForegroundSocket ||
            allowCurrentSessionMigration) {
          if (await _xmppService.ensureForegroundSocketIfActive() &&
              await _isRuntimeReadyForCurrentTransport(
                requireNotificationSnapshot: true,
              )) {
            _publishStatus();
            return true;
          }
        }
      } else if (await _isRuntimeReadyForCurrentTransport(
        allowPendingSocketStart: true,
      )) {
        _publishStatus();
        return true;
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
    if (_emailEnabled && _emailService.foregroundKeepaliveActive && running) {
      return true;
    }
    if (!_xmppEnabled || _xmppService.reconnectBlocked) {
      return false;
    }
    if (!_xmppService.connected) {
      return allowPendingSocketStart &&
          _xmppService.hasInMemoryReconnectContext;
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
