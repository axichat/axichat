// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/startup/android_messaging_runtime.dart';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/flavor_prefix.dart';
import 'package:axichat/src/common/foreground_notification_snapshot.dart';
import 'package:axichat/src/common/foreground_task_messages.dart';
import 'package:axichat/src/common/notification_privacy.dart';
import 'package:axichat/src/common/policy.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/common/xml_safety.dart';
import 'package:axichat/src/email/transport/email_delta_transport.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:delta_ffi/delta_safe.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide ConnectionState;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    as local_notifications;
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart' as xml;

const join = foregroundTaskMessageSeparator;
const connectPrefix = 'Connect';
const securePrefix = 'Secure';
const String _foregroundSocketSendOperationName = 'ForegroundSocket.sendToTask';
const writePrefix = 'Write';
const closePrefix = 'Close';
const destroyPrefix = 'Destroy';
const dataPrefix = 'Data';
const mainAliveProbePrefix = 'MainAliveProbe';
const mainAliveAckPrefix = 'MainAliveAck';
const socketErrorPrefix = 'XmppSocketErrorEvent';
const socketClosurePrefix = 'XmppSocketClosureEvent';
const taskReadyPrefix = 'ForegroundTaskReady';
const taskProbePrefix = 'ForegroundTaskProbe';
const taskRestartedPrefix = 'ForegroundTaskRestarted';
const foregroundClientXmpp = 'xmpp_socket';

({String attemptId, String message})? _decodeSocketMessage(String data) {
  final typeEnd = data.indexOf(join);
  if (typeEnd == -1) return null;
  final attemptStart = typeEnd + join.length;
  final attemptEnd = data.indexOf(join, attemptStart);
  final attemptId = data.substring(
    attemptStart,
    attemptEnd == -1 ? data.length : attemptEnd,
  );
  if (attemptId.isEmpty) return null;
  return (
    attemptId: attemptId,
    message:
        data.substring(0, typeEnd) +
        (attemptEnd == -1 ? '' : data.substring(attemptEnd)),
  );
}

typedef ForegroundTaskMessageHandler = FutureOr<void> Function(String data);

class ForegroundServiceConfig {
  const ForegroundServiceConfig({
    required this.notificationTitle,
    required this.notificationText,
    required this.notificationIcon,
  });

  final String notificationTitle;
  final String notificationText;
  final NotificationIcon notificationIcon;
}

abstract class ForegroundTaskBridge {
  Future<void> acquire({
    required String clientId,
    ForegroundServiceConfig? config,
  });

  Future<void> release(String clientId);

  Future<bool> stopIfRunning();

  Future<bool> isRunning();

  Future<void> send(List<Object> parts);

  void registerListener(String clientId, ForegroundTaskMessageHandler handler);

  void unregisterListener(String clientId);
}

ForegroundTaskBridge _foregroundTaskBridge = FlutterForegroundTaskBridge();

ForegroundTaskBridge get foregroundTaskBridge => _foregroundTaskBridge;

@visibleForTesting
set foregroundTaskBridge(ForegroundTaskBridge bridge) {
  _foregroundTaskBridge = bridge;
}

final _foregroundNotificationShownController =
    StreamController<List<String>>.broadcast(sync: true);

Stream<List<String>> get foregroundNotificationShownStream =>
    _foregroundNotificationShownController.stream;

class FlutterForegroundTaskBridge implements ForegroundTaskBridge {
  FlutterForegroundTaskBridge({
    Future<bool> Function()? isRunningService,
    Future<void> Function(ForegroundServiceConfig config)?
    startForegroundService,
    Future<void> Function()? stopForegroundService,
    Duration? stopServiceTimeout,
    Future<void> Function()? waitForResume,
    void Function()? initCommunicationPort,
    void Function(Future<void> Function(dynamic))? addTaskDataCallback,
    void Function(Future<void> Function(dynamic))? removeTaskDataCallback,
    void Function(String data)? sendDataToTask,
  }) : _isRunningService = isRunningService ?? _defaultIsRunningService,
       _startForegroundService =
           startForegroundService ?? _defaultStartForegroundService,
       _stopForegroundService =
           stopForegroundService ?? _defaultStopForegroundService,
       _stopServiceTimeout = stopServiceTimeout ?? _defaultStopServiceTimeout,
       _waitUntilResumed = waitForResume ?? _waitForResume,
       _initCommunicationPort =
           initCommunicationPort ?? _defaultInitCommunicationPort,
       _addTaskDataCallback =
           addTaskDataCallback ?? _defaultAddTaskDataCallback,
       _removeTaskDataCallback =
           removeTaskDataCallback ?? _defaultRemoveTaskDataCallback,
       _sendDataToTask = sendDataToTask ?? _defaultSendDataToTask;

  final Map<String, int> _usageCounts = {};
  final Map<String, ForegroundTaskMessageHandler> _listeners = {};
  final Future<bool> Function() _isRunningService;
  final Future<void> Function(ForegroundServiceConfig config)
  _startForegroundService;
  final Future<void> Function() _stopForegroundService;
  final Duration _stopServiceTimeout;
  final Future<void> Function() _waitUntilResumed;
  final void Function() _initCommunicationPort;
  final void Function(Future<void> Function(dynamic)) _addTaskDataCallback;
  final void Function(Future<void> Function(dynamic)) _removeTaskDataCallback;
  final void Function(String data) _sendDataToTask;
  bool _callbackRegistered = false;
  bool _taskReady = false;
  Future<void>? _startFuture;
  Completer<void>? _taskReadyCompleter;
  String? _workerGeneration;
  String? _readyProbeToken;

  static const Duration _taskReadyTimeout = Duration(seconds: 15);
  static const Duration _defaultStopServiceTimeout = Duration(seconds: 15);
  static final Logger _log = Logger('ForegroundTaskBridge');

  int get _totalUsage =>
      _usageCounts.values.fold(0, (previous, element) => previous + element);

  @override
  void registerListener(String clientId, ForegroundTaskMessageHandler handler) {
    _listeners[clientId] = handler;
    _attachCallbackIfNeeded();
  }

  @override
  void unregisterListener(String clientId) {
    _listeners.remove(clientId);
    if (_listeners.isEmpty && _totalUsage == 0) {
      _detachCallbackIfUnused();
    }
  }

  Future<void> _handleTaskData(dynamic data) async {
    if (data is! String) {
      return;
    }
    if (data.startsWith('$taskReadyPrefix$join')) {
      final parts = data.split(join);
      if (parts.length < 2 || parts[1].isEmpty) return;
      final host = AndroidMessagingRuntime.instance;
      final expected = host.workerGeneration.value;
      if (host.isRetainedEngine && expected == null) return;
      if (expected != null && parts[1] != expected) return;
      final previous = _workerGeneration;
      _workerGeneration = parts[1];
      if (_readyProbeToken == null ||
          (parts.length == 3 && parts[2] == _readyProbeToken)) {
        _completeTaskReady();
      } else if (parts.length == 2) {
        _sendDataToTask([taskProbePrefix, _readyProbeToken!].join(join));
      }
      if (previous != null && previous != _workerGeneration) {
        for (final handler in List.of(_listeners.values)) {
          await handler(taskRestartedPrefix);
        }
      }
      return;
    }
    for (final handler in List.of(_listeners.values)) {
      await handler(data);
    }
  }

  @override
  Future<void> acquire({
    required String clientId,
    ForegroundServiceConfig? config,
  }) async {
    _attachCallbackIfNeeded();
    final addedClient = !_usageCounts.containsKey(clientId);
    final totalBefore = _totalUsage;
    if (addedClient) {
      _usageCounts[clientId] = 1;
    }
    if (totalBefore > 0) {
      final pendingStart = _startFuture;
      if (pendingStart != null) {
        try {
          await pendingStart;
        } on Exception {
          if (addedClient && _usageCounts.containsKey(clientId)) {
            _decrementUsage(clientId);
            if (_totalUsage == 0) await _stopService();
          }
          _detachCallbackIfUnused();
          rethrow;
        }
        return;
      }
    }
    try {
      await _startService(config ?? _defaultConfig());
    } on Exception {
      if (addedClient && _usageCounts.containsKey(clientId)) {
        _decrementUsage(clientId);
        if (_totalUsage == 0) await _stopService();
      }
      _detachCallbackIfUnused();
      rethrow;
    }
  }

  @override
  Future<void> release(String clientId) async {
    if (!_usageCounts.containsKey(clientId)) {
      _log.fine(
        'Foreground service release ignored for inactive client: '
        'clientId=$clientId totalUsage=$_totalUsage',
      );
      _detachCallbackIfUnused();
      return;
    }
    _log.info(
      'Foreground service release requested: '
      'clientId=$clientId totalUsageBefore=$_totalUsage',
    );
    _decrementUsage(clientId);
    if (_totalUsage != 0) {
      _log.info(
        'Foreground service release retained active leases: '
        'clientId=$clientId totalUsageAfter=$_totalUsage',
      );
      return;
    }
    final pendingStart = _startFuture;
    final startupWasInFlight = pendingStart != null;
    if (pendingStart != null) {
      _log.info(
        'Foreground service release waiting for pending start: '
        'clientId=$clientId',
      );
      try {
        await pendingStart;
      } on Exception {}
      if (_totalUsage != 0) {
        _log.info(
          'Foreground service release retained lease after pending start: '
          'clientId=$clientId totalUsageAfter=$_totalUsage',
        );
        return;
      }
    }
    await _stopService(forceStop: startupWasInFlight);
    _log.info(
      'Foreground service release completed: '
      'clientId=$clientId totalUsageAfter=$_totalUsage',
    );
  }

  @override
  Future<bool> isRunning() => _isRunningService();

  @override
  Future<bool> stopIfRunning() async {
    final pendingStart = _startFuture;
    if (pendingStart != null) {
      try {
        await pendingStart;
      } on Exception {
        // Continue with cleanup; explicit teardown owns the final state.
      }
    }
    final running = await _isRunningService();
    if (!running) {
      _usageCounts.clear();
      _listeners.clear();
      _resetTaskReady();
      _detachCallbackIfUnused();
      return false;
    }
    _usageCounts.clear();
    try {
      await _stopService(forceStop: true);
    } finally {
      _listeners.clear();
      _detachCallbackIfUnused();
    }
    return true;
  }

  void _decrementUsage(String clientId) {
    final current = _usageCounts[clientId];
    if (current == null) {
      return;
    }
    if (current <= 1) {
      _usageCounts.remove(clientId);
    } else {
      _usageCounts[clientId] = current - 1;
    }
  }

  Future<void> _startService(ForegroundServiceConfig config) =>
      _startFuture ??= _startForegroundTask(config).whenComplete(() {
        _startFuture = null;
      });

  Future<void> _startForegroundTask(ForegroundServiceConfig config) async {
    _taskReady = false;
    _taskReadyCompleter = Completer<void>();
    initForegroundService();
    try {
      if (await _isRunningService()) {
        _taskReady = false;
        _taskReadyCompleter = Completer<void>();
        _readyProbeToken = const Uuid().v4();
        _sendDataToTask([taskProbePrefix, _readyProbeToken!].join(join));
        await _awaitTaskReady();
        return;
      }
      _readyProbeToken = null;
      await _waitUntilResumed();
      await _startForegroundService(config);
      await _awaitTaskReady();
    } on Exception {
      _resetTaskReady();
      rethrow;
    }
  }

  Future<void> _stopService({bool forceStop = false}) async {
    final stopwatch = Stopwatch()..start();
    try {
      _log.info('Stopping foreground service: forceStop=$forceStop');
      final serviceRunning = forceStop ? true : await _isRunningService();
      if (!forceStop && _totalUsage != 0) return;
      if (!serviceRunning) {
        _log.fine(
          'Skipping foreground service stop because the service is not running.',
        );
        return;
      }
      await _stopForegroundService().timeout(_stopServiceTimeout);
    } on TimeoutException catch (error, stackTrace) {
      _log.warning(
        'Timed out while stopping the foreground service.',
        error,
        stackTrace,
      );
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Foreground task plugin unavailable while stopping the service.',
        error,
        stackTrace,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to stop the foreground service cleanly.',
        error,
        stackTrace,
      );
    } finally {
      _resetTaskReady();
      _detachCallbackIfUnused();
      stopwatch.stop();
      _log.info(
        'Foreground service stop finished: '
        'forceStop=$forceStop elapsedMs=${stopwatch.elapsedMilliseconds}',
      );
    }
  }

  ForegroundServiceConfig _defaultConfig() => buildForegroundServiceConfig(
    notificationText:
        toBeginningOfSentenceCase(ConnectionState.connecting.name) ??
        ConnectionState.connecting.name,
  );

  @override
  Future<void> send(List<Object> parts) async {
    final pendingStart = _startFuture;
    if (pendingStart != null) {
      await pendingStart;
    }
    _sendDataToTask(parts.join(join));
  }

  void _attachCallbackIfNeeded() {
    if (_callbackRegistered) {
      return;
    }
    _initCommunicationPort();
    _addTaskDataCallback(_handleTaskData);
    AndroidMessagingRuntime.instance.workerGeneration.addListener(
      _handleNativeWorkerChange,
    );
    _callbackRegistered = true;
  }

  void _detachCallbackIfUnused() {
    if (_callbackRegistered && _listeners.isEmpty && _totalUsage == 0) {
      _removeTaskDataCallback(_handleTaskData);
      AndroidMessagingRuntime.instance.workerGeneration.removeListener(
        _handleNativeWorkerChange,
      );
      _callbackRegistered = false;
    }
  }

  void _handleNativeWorkerChange() {
    if (_workerGeneration == null ||
        _workerGeneration ==
            AndroidMessagingRuntime.instance.workerGeneration.value) {
      return;
    }
    _workerGeneration = null;
    _resetTaskReady();
    for (final handler in List.of(_listeners.values)) {
      unawaited(Future<void>.sync(() => handler(taskRestartedPrefix)));
    }
  }

  Future<void> _awaitTaskReady() async {
    if (_taskReady) {
      return;
    }
    final completer = _taskReadyCompleter ??= Completer<void>();
    try {
      await completer.future.timeout(_taskReadyTimeout);
    } on TimeoutException catch (error) {
      throw ForegroundServiceUnavailableException(error);
    }
  }

  void _completeTaskReady() {
    _taskReady = true;
    final completer = _taskReadyCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void _resetTaskReady() {
    _taskReady = false;
    if (_taskReadyCompleter?.isCompleted == true) {
      _taskReadyCompleter = null;
    }
    _readyProbeToken = null;
  }

  static Future<bool> _defaultIsRunningService() =>
      FlutterForegroundTask.isRunningService;

  static Future<void> _defaultStartForegroundService(
    ForegroundServiceConfig config,
  ) async {
    final result = await FlutterForegroundTask.startService(
      serviceTypes: const [ForegroundServiceTypes.specialUse],
      serviceId: foregroundServiceNotificationId,
      notificationTitle: config.notificationTitle,
      notificationText:
          AndroidMessagingRuntime.instance.restoringText ??
          config.notificationText,
      notificationIcon: config.notificationIcon,
      callback: startCallback,
      notificationInitialRoute: '/',
    );
    if (result is ServiceRequestSuccess) {
      return;
    }
    final error = result is ServiceRequestFailure ? result.error : null;
    throw ForegroundServiceUnavailableException(
      error is Exception ? error : null,
    );
  }

  static Future<void> _defaultStopForegroundService() =>
      FlutterForegroundTask.stopService();

  static void _defaultInitCommunicationPort() {
    FlutterForegroundTask.initCommunicationPort();
  }

  static void _defaultAddTaskDataCallback(
    Future<void> Function(dynamic) callback,
  ) {
    FlutterForegroundTask.addTaskDataCallback(callback);
  }

  static void _defaultRemoveTaskDataCallback(
    Future<void> Function(dynamic) callback,
  ) {
    FlutterForegroundTask.removeTaskDataCallback(callback);
  }

  static void _defaultSendDataToTask(String data) {
    FlutterForegroundTask.sendDataToTask(data);
  }
}

Future<void> _waitForResume() async {
  final binding = WidgetsBinding.instance;
  final state = binding.lifecycleState;
  if (state == AppLifecycleState.resumed) {
    return;
  }
  final completer = Completer<void>();
  late final WidgetsBindingObserver observer;
  observer = _LifecycleResumeObserver(() {
    binding.removeObserver(observer);
    if (!completer.isCompleted) {
      completer.complete();
    }
  });
  binding.addObserver(observer);
  await completer.future.timeout(
    const Duration(seconds: 15),
    onTimeout: () {
      binding.removeObserver(observer);
    },
  );
}

class _LifecycleResumeObserver with WidgetsBindingObserver {
  _LifecycleResumeObserver(this.onResume);

  final VoidCallback onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onResume();
    }
  }
}

ForegroundServiceConfig buildForegroundServiceConfig({
  required String notificationText,
}) => ForegroundServiceConfig(
  notificationTitle: '${getFlavorPrefix()} Axichat Message Service',
  notificationText: notificationText,
  notificationIcon: const NotificationIcon(
    metaDataName: 'im.axi.axichat.APP_ICON',
  ),
);

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(ForegroundSocket());
}

enum _ForegroundEmailFetchState {
  available,
  claimingMain,
  mainOwned,
  destroyed,
}

class ForegroundSocket extends TaskHandler {
  ForegroundSocket({
    XmppSocketWrapper Function()? createSocket,
    ForegroundSocketNotificationResolver? notificationResolver,
    Future<bool> Function(ForegroundSocketNotificationRequest)?
    showNotification,
    Future<bool> Function()? isAppOnForeground,
    void Function(List<Object> strings)? sendToMain,
    Duration? mainAliveProbeTimeout,
    Duration? emailMainResponseTimeout,
    Duration? emailBackgroundFetchTimeout,
    CredentialStore? emailCredentialStore,
    DeltaSafe? emailDeltaSafe,
    Future<File> Function(String prefix)? emailDeltaDatabaseFileBuilder,
    Future<void> Function()? headlessEmailFetch,
    bool? canRunHeadlessEmailFetch,
  }) : _createSocket = createSocket ?? XmppSocketWrapper.new,
       _notificationResolver =
           notificationResolver ?? ForegroundSocketNotificationResolver(),
       _showNotification =
           showNotification ?? ForegroundSocketNotificationPresenter().show,
       _isAppOnForeground = isAppOnForeground ?? _defaultIsAppOnForeground,
       _sendToMainOverride = sendToMain,
       _mainAliveProbeTimeout =
           mainAliveProbeTimeout ?? const Duration(seconds: 5),
       _emailMainResponseTimeout =
           emailMainResponseTimeout ?? const Duration(seconds: 5),
       _emailBackgroundFetchTimeout =
           emailBackgroundFetchTimeout ?? const Duration(seconds: 25),
       _emailCredentialStore = emailCredentialStore,
       _emailDeltaSafe = emailDeltaSafe,
       _emailDeltaDatabaseFileBuilder = emailDeltaDatabaseFileBuilder,
       _headlessEmailFetchOverride = headlessEmailFetch,
       _canRunHeadlessEmailFetch =
           canRunHeadlessEmailFetch ?? Platform.isAndroid;

  static final _log = Logger('ForegroundSocket');
  static const String emailBackgroundFetchTickMessage =
      'EmailBackgroundFetchTick';
  static const String emailBackgroundFetchHandledMessage =
      'EmailBackgroundFetchHandled';
  static const String emailBackgroundFetchPauseMessage =
      'EmailBackgroundFetchPause';
  static const String emailBackgroundFetchIdleMessage =
      'EmailBackgroundFetchIdle';
  static const Duration emailBackgroundFetchInterval = Duration(minutes: 15);

  XmppSocketWrapper? _socket;
  final XmppSocketWrapper Function() _createSocket;
  String? _attemptId;
  final ForegroundSocketNotificationResolver _notificationResolver;
  final Future<bool> Function(ForegroundSocketNotificationRequest)
  _showNotification;
  final Future<bool> Function() _isAppOnForeground;
  final void Function(List<Object> strings)? _sendToMainOverride;
  final Duration _mainAliveProbeTimeout;
  final Duration _emailMainResponseTimeout;
  final Duration _emailBackgroundFetchTimeout;
  CredentialStore? _emailCredentialStore;
  DeltaSafe? _emailDeltaSafe;
  final Future<File> Function(String prefix)? _emailDeltaDatabaseFileBuilder;
  final Future<void> Function()? _headlessEmailFetchOverride;
  final bool _canRunHeadlessEmailFetch;
  final WindowRateLimiter _messageNotificationGlobalLimiter = WindowRateLimiter(
    messageNotificationGlobalRateLimit,
  );
  final KeyedWindowRateLimiter _messageNotificationPerThreadLimiter =
      KeyedWindowRateLimiter(
        limit: messageNotificationPerThreadRateLimit,
        cleanupInterval: messageNotificationRateLimitCleanupInterval,
      );
  final Map<String, Completer<bool>> _mainAliveProbeCompleters =
      <String, Completer<bool>>{};
  final AsyncQueue _emailBackgroundFetchQueue = AsyncQueue();
  StreamSubscription<String>? _dataSubscription;
  StreamSubscription<mox.XmppSocketEvent>? _eventSubscription;
  Future<void> _incomingDataQueue = Future<void>.value();
  DeltaAccountsHandle? _activeEmailAccounts;
  Completer<bool>? _mainEmailFetchHandled;
  _ForegroundEmailFetchState _emailFetchState =
      _ForegroundEmailFetchState.available;
  var _mainAliveProbeSequence = 0;
  var _foregroundCheckUnavailable = false;

  static void _sendToMain(List<Object> strings) {
    final data = strings.join(join);
    final type = strings.isEmpty ? 'Unknown' : strings.first.toString();
    final payloadLength = strings
        .skip(1)
        .fold<int>(0, (sum, part) => sum + part.toString().length);
    _log.fine(
      'Sending to main: type=$type parts=${strings.length} '
      'payloadLen=$payloadLength',
    );
    FlutterForegroundTask.sendDataToMain(data);
  }

  void _sendDataToMain(List<Object> strings) {
    final override = _sendToMainOverride;
    if (override != null) {
      override(strings);
      return;
    }
    _sendToMain(strings);
  }

  static Future<bool> _defaultIsAppOnForeground() async {
    if (!Platform.isAndroid) {
      return false;
    }
    return FlutterForegroundTask.isAppOnForeground;
  }

  Future<bool> _shouldHandleForegroundNotifications() async {
    try {
      return !await _isAppOnForeground();
    } on MissingPluginException catch (error, stackTrace) {
      if (!_foregroundCheckUnavailable) {
        _log.fine(
          'Foreground app-state check unavailable; allowing notifications.',
          error,
          stackTrace,
        );
        _foregroundCheckUnavailable = true;
      }
      return true;
    } on PlatformException catch (error, stackTrace) {
      if (!_foregroundCheckUnavailable) {
        _log.fine(
          'Foreground app-state check unavailable; allowing notifications.',
          error,
          stackTrace,
        );
        _foregroundCheckUnavailable = true;
      }
      return true;
    }
  }

  Future<void> _resolveAndForward(String data, String attemptId) async {
    if (attemptId != _attemptId) return;
    _sendDataToMain([dataPrefix, attemptId, data]);
    await _resolveNotifications(data, attemptId);
  }

  Future<void> _resolveNotifications(String data, String? attemptId) async {
    try {
      if (!await _shouldHandleForegroundNotifications() ||
          attemptId != _attemptId) {
        return;
      }
      final requests = _notificationResolver.resolve(data);
      if (requests.isNotEmpty) {
        _scheduleFallbackNotifications(requests);
      }
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Foreground notification resolution failed; forwarding socket data.',
        error,
        stackTrace,
      );
    }
  }

  void _scheduleFallbackNotifications(
    List<ForegroundSocketNotificationRequest> requests,
  ) {
    fireAndForget(
      () => _showFallbackNotificationsIfMainUnavailable(requests),
      operationName: 'ForegroundSocket.fallbackNotifications',
      loggerName: 'ForegroundSocket',
    );
  }

  Future<void> _showFallbackNotificationsIfMainUnavailable(
    List<ForegroundSocketNotificationRequest> requests,
  ) async {
    if (await _mainIsolateResponds()) {
      return;
    }
    if (!await _shouldHandleForegroundNotifications()) {
      return;
    }
    for (final request in requests) {
      if (!_allowMessageNotification(request)) {
        continue;
      }
      if (await _showNotification(request)) {
        _sendDataToMain([
          foregroundNotificationShownPrefix,
          jsonEncode(request.dedupeKeys),
        ]);
      }
    }
  }

  Future<bool> _mainIsolateResponds() async {
    final token = (++_mainAliveProbeSequence).toString();
    final ack = Completer<bool>();
    _mainAliveProbeCompleters[token] = ack;
    try {
      _sendDataToMain([mainAliveProbePrefix, token]);
      return await ack.future.timeout(
        _mainAliveProbeTimeout,
        onTimeout: () => false,
      );
    } on Exception catch (error, stackTrace) {
      _log.fine('Failed to probe main isolate.', error, stackTrace);
      return false;
    } finally {
      _mainAliveProbeCompleters.remove(token);
    }
  }

  bool _allowMessageNotification(ForegroundSocketNotificationRequest request) {
    final threadKey = request.payload.trim();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (threadKey.isNotEmpty &&
        !_messageNotificationPerThreadLimiter.allowEvent(
          threadKey,
          nowMs: nowMs,
        )) {
      return false;
    }
    return _messageNotificationGlobalLimiter.allowEvent(nowMs: nowMs);
  }

  @visibleForTesting
  Future<void> debugResolveAndForward(String data) {
    _sendDataToMain([dataPrefix, data]);
    return _resolveNotifications(data, _attemptId);
  }

  void _queueSocketData(String data, String attemptId) {
    _incomingDataQueue = _incomingDataQueue.then(
      (_) => _resolveAndForward(data, attemptId),
    );
  }

  Future<void> _drainIncomingDataQueue() async {
    try {
      await _incomingDataQueue.timeout(const Duration(seconds: 5));
    } on TimeoutException catch (error, stackTrace) {
      _log.warning(
        'Timed out draining foreground socket data before destroy.',
        error,
        stackTrace,
      );
    }
  }

  void _onEvent(mox.XmppSocketEvent event, String attemptId) {
    if (attemptId != _attemptId) return;
    if (event is mox.XmppSocketErrorEvent) {
      return _sendDataToMain([socketErrorPrefix, attemptId]);
    }
    if (event is mox.XmppSocketClosureEvent) {
      return _sendDataToMain([socketClosurePrefix, attemptId, event.expected]);
    }
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    WidgetsFlutterBinding.ensureInitialized();

    _configureLogging();

    _log.fine('onStart called.');
    if (Platform.isAndroid) {
      final generation = await AndroidMessagingRuntime.channel
          .invokeMethod<String>('workerGeneration');
      if (generation == null || generation.isEmpty) {
        throw StateError('Foreground worker has no native generation.');
      }
      _workerGeneration = generation;
    } else {
      _workerGeneration = const Uuid().v4();
    }
    _sendDataToMain([taskReadyPrefix, _workerGeneration!]);
  }

  String? _workerGeneration;

  @override
  void onReceiveData(covariant String data) async {
    if (_emailFetchState == _ForegroundEmailFetchState.destroyed) return;
    if (data.startsWith('$taskProbePrefix$join')) {
      final generation = _workerGeneration;
      if (generation != null) {
        _sendDataToMain([
          taskReadyPrefix,
          generation,
          data.substring('$taskProbePrefix$join'.length),
        ]);
      }
      return;
    }
    final separatorIndex = data.indexOf(join);
    final type = separatorIndex == -1
        ? data
        : data.substring(0, separatorIndex);
    final payloadLength = separatorIndex == -1
        ? 0
        : data.length - separatorIndex - join.length;
    _log.fine('Received task: type=$type payloadLen=$payloadLength');
    if (data == emailBackgroundFetchHandledMessage) {
      final handled = _mainEmailFetchHandled;
      if (handled != null && !handled.isCompleted) {
        handled.complete(true);
      }
      return;
    }
    if (data == emailBackgroundFetchPauseMessage) {
      await _pauseHeadlessEmailFetchForMain();
      return;
    }
    if (data.startsWith('$foregroundNotificationSnapshotPrefix$join')) {
      final payload = data.substring(
        '$foregroundNotificationSnapshotPrefix$join'.length,
      );
      final tokenSeparator = payload.indexOf(join);
      final token = tokenSeparator == -1
          ? null
          : payload.substring(0, tokenSeparator);
      final snapshotPayload = tokenSeparator == -1
          ? payload
          : payload.substring(tokenSeparator + join.length);
      final updated = _notificationResolver.updateSnapshot(snapshotPayload);
      if (updated && token != null && token.isNotEmpty) {
        _sendDataToMain([foregroundNotificationSnapshotAckPrefix, token]);
      }
      return;
    }
    if (data.startsWith('$mainAliveAckPrefix$join')) {
      final token = data.substring('$mainAliveAckPrefix$join'.length);
      _mainAliveProbeCompleters.remove(token)?.complete(true);
      return;
    }
    final message = _decodeSocketMessage(data);
    if (message == null) return;
    final attemptId = message.attemptId;
    data = message.message;
    if (data.startsWith('$connectPrefix$join')) {
      final split = data.split(join);
      if (split.length != 4) {
        throw const FormatException('Invalid foreground XMPP connect request.');
      }
      final endpoints = decodeXmppEndpoints(split[2]);
      final timeoutMilliseconds = int.tryParse(split[3]);
      if (timeoutMilliseconds == null || timeoutMilliseconds <= 0) {
        throw const FormatException(
          'Invalid foreground XMPP connect deadline.',
        );
      }
      _log.info(
        'Foreground task connecting XMPP socket through '
        '${endpoints.length} endpoint(s).',
      );
      final previousSocket = _socket;
      final previousDataSubscription = _dataSubscription;
      final previousEventSubscription = _eventSubscription;
      final socket = _createSocket();
      _attemptId = attemptId;
      _socket = socket;
      _notificationResolver.resetStream();
      _dataSubscription = socket.getDataStream().listen(
        (data) => _queueSocketData(data, attemptId),
      );
      _eventSubscription = socket.getEventStream().listen(
        (event) => _onEvent(event, attemptId),
      );
      await previousDataSubscription?.cancel();
      await previousEventSubscription?.cancel();
      await previousSocket?.closeStreams();
      if (attemptId != _attemptId) return;
      final result = await socket.connectToResolvedEndpoints(
        split[1],
        endpoints,
        timeout: Duration(milliseconds: timeoutMilliseconds),
      );
      if (attemptId != _attemptId) return;
      _log.info('Foreground task XMPP socket connect result: $result');
      return _sendDataToMain([
        connectPrefix,
        attemptId,
        result,
        socket.isSecure(),
        socket.connectedEndpointSecurity?.wireName ?? '',
        split[1],
        encodeXmppEndpoints(socket.remainingEndpointCandidates),
      ]);
    }
    if (attemptId != _attemptId) return;
    final socket = _socket;
    if (socket == null) return;
    if (data.startsWith('$securePrefix$join')) {
      final domain = data.substring('$securePrefix$join'.length);
      final result = await socket.secure(domain);
      if (attemptId != _attemptId) return;
      return _sendDataToMain([securePrefix, attemptId, result]);
    } else if (data.startsWith('$writePrefix$join')) {
      return socket.write(data.substring('$writePrefix$join'.length));
    } else if (data == closePrefix || data == destroyPrefix) {
      _attemptId = null;
      await socket.closeStreams();
    }
  }

  void _schedulePeriodicEmailBackgroundFetch() {
    fireAndForget(
      () => _emailBackgroundFetchQueue.run(_runPeriodicEmailBackgroundFetch),
      operationName: 'ForegroundSocket.periodicEmailBackgroundFetch',
      loggerName: 'ForegroundSocket',
    );
  }

  Future<void> _runPeriodicEmailBackgroundFetch() async {
    if (_emailFetchState == _ForegroundEmailFetchState.claimingMain ||
        _emailFetchState == _ForegroundEmailFetchState.destroyed) {
      return;
    }

    final handled = Completer<bool>();
    _mainEmailFetchHandled = handled;
    _sendDataToMain([emailBackgroundFetchTickMessage]);
    final handledByMain = await handled.future.timeout(
      _emailMainResponseTimeout,
      onTimeout: () => false,
    );
    if (identical(_mainEmailFetchHandled, handled)) {
      _mainEmailFetchHandled = null;
    }
    if (handledByMain || handled.isCompleted) {
      _emailFetchState = _ForegroundEmailFetchState.mainOwned;
      return;
    }
    if (_emailFetchState == _ForegroundEmailFetchState.claimingMain ||
        _emailFetchState == _ForegroundEmailFetchState.destroyed) {
      return;
    }

    _emailFetchState = _ForegroundEmailFetchState.available;
    await _performHeadlessEmailFetch();
  }

  Future<void> _pauseHeadlessEmailFetchForMain() async {
    if (_emailFetchState == _ForegroundEmailFetchState.destroyed) {
      return;
    }
    _emailFetchState = _ForegroundEmailFetchState.claimingMain;
    final handled = _mainEmailFetchHandled;
    if (handled != null && !handled.isCompleted) {
      handled.complete(true);
    }
    try {
      await _activeEmailAccounts?.cancelBackgroundFetch();
    } on DeltaSafeException catch (error, stackTrace) {
      _log.warning(
        'Failed to cancel headless email fetch for the main isolate.',
        error,
        stackTrace,
      );
    }
    await _emailBackgroundFetchQueue.pending;
    if (_emailFetchState == _ForegroundEmailFetchState.destroyed) {
      return;
    }
    _emailFetchState = _ForegroundEmailFetchState.mainOwned;
    _sendDataToMain([emailBackgroundFetchIdleMessage]);
  }

  Future<void> _performHeadlessEmailFetch() async {
    if (_emailFetchState != _ForegroundEmailFetchState.available) {
      return;
    }
    final override = _headlessEmailFetchOverride;
    if (override != null) {
      await override();
      return;
    }
    if (!_canRunHeadlessEmailFetch) {
      return;
    }

    final credentials = await _readHeadlessEmailCredentials();
    if (credentials == null ||
        _emailFetchState != _ForegroundEmailFetchState.available) {
      return;
    }
    final databaseFileBuilder = _emailDeltaDatabaseFileBuilder;
    final databaseFile = databaseFileBuilder == null
        ? await dbFileFor('${credentials.databasePrefix}_email')
        : await databaseFileBuilder(credentials.databasePrefix);
    final accountsDirectory = Directory('${databaseFile.path}.accounts');
    if (!await accountsDirectory.exists() ||
        !await ReleasedDeltaStorageMigration.isComplete(
          accountsDirectory,
          sourceDatabase: databaseFile,
        ) ||
        _emailFetchState != _ForegroundEmailFetchState.available) {
      return;
    }

    final DeltaAccountsHandle accounts;
    try {
      accounts = await _backgroundEmailDeltaSafe.createAccounts(
        directory: accountsDirectory.path,
      );
    } on DeltaAllocationException catch (error, stackTrace) {
      _log.fine(
        'Headless email fetch skipped because accounts storage is in use.',
        error,
        stackTrace,
      );
      return;
    }

    _activeEmailAccounts = accounts;
    final contexts = <DeltaContextHandle>[];
    final contextsByAccount = <int, DeltaContextHandle>{};
    StreamSubscription<DeltaCoreEvent>? eventSubscription;
    try {
      if (_emailFetchState != _ForegroundEmailFetchState.available) {
        return;
      }
      final accountIds = await accounts.accountIds();
      var principalAccountOpened = false;
      for (final accountId in accountIds) {
        if (_emailFetchState != _ForegroundEmailFetchState.available) {
          return;
        }
        try {
          final context = accounts.contextFor(accountId);
          contexts.add(context);
          await context.open(passphrase: credentials.databasePassphrase);
          await EmailDeltaRuntime.applyRequiredCoreConfig(context);
          contextsByAccount[accountId] = context;
          final address = normalizedAddressValue(
            await context.getConfig('addr'),
          );
          if (address != null &&
              sameBareAddress(address, credentials.principalJid)) {
            principalAccountOpened = true;
          }
        } on DeltaSafeException catch (error, stackTrace) {
          _log.warning(
            'Could not open an email account for headless fetch.',
            error,
            stackTrace,
          );
        }
      }
      if (_emailFetchState != _ForegroundEmailFetchState.available ||
          !principalAccountOpened) {
        return;
      }

      final incomingMessages = <({int accountId, int messageId})>{};
      final eventsDrained = Completer<void>();
      eventSubscription = accounts.events().listen((event) {
        final accountId = event.accountId;
        if (event.type == DeltaEventCode.incomingMsg &&
            accountId != null &&
            event.data2 > 0) {
          incomingMessages.add((accountId: accountId, messageId: event.data2));
        }
        if (event.type == DeltaEventCode.accountsBackgroundFetchDone &&
            !eventsDrained.isCompleted) {
          eventsDrained.complete();
        }
      });
      final fetched = await accounts.backgroundFetch(
        _emailBackgroundFetchTimeout,
      );
      if (fetched && !eventsDrained.isCompleted) {
        try {
          await eventsDrained.future.timeout(const Duration(seconds: 2));
        } on TimeoutException catch (error, stackTrace) {
          _log.fine(
            'Headless email events did not drain after background fetch.',
            error,
            stackTrace,
          );
        }
      }
      if (fetched && _emailFetchState == _ForegroundEmailFetchState.available) {
        for (final incoming in incomingMessages) {
          if (_emailFetchState != _ForegroundEmailFetchState.available) return;
          final context = contextsByAccount[incoming.accountId];
          if (context == null) continue;
          final spamState = await context.getProviderSpamState(
            incoming.messageId,
          );
          if (spamState['spam'] == true) continue;
          final message = await context.getMessage(incoming.messageId);
          final accountAddress = normalizedAddressValue(
            await context.getConfig('addr'),
          );
          final senderAddress = normalizedAddressValue(message?.senderAddress);
          if (message == null ||
              message.isOutgoing ||
              accountAddress == null ||
              senderAddress == null) {
            continue;
          }
          if (_notificationResolver._snapshot?.allowsEmailNotification(
                accountAddress: accountAddress,
                senderAddress: senderAddress,
              ) !=
              true) {
            continue;
          }
          await _showHeadlessEmailNotification();
          break;
        }
      }
    } finally {
      _activeEmailAccounts = null;
      try {
        await eventSubscription?.cancel();
      } finally {
        try {
          await Future.wait<void>(
            contexts.map((context) => context.close()),
            eagerError: false,
          );
        } finally {
          await accounts.dispose();
        }
      }
    }
  }

  Future<void> _showHeadlessEmailNotification() async {
    final request = _notificationResolver._headlessEmailFetchRequest();
    if (request == null ||
        !await _shouldHandleForegroundNotifications() ||
        !_allowMessageNotification(request)) {
      return;
    }
    if (await _showNotification(request)) {
      _sendDataToMain([
        foregroundNotificationShownPrefix,
        jsonEncode(request.dedupeKeys),
      ]);
    }
  }

  Future<
    ({String principalJid, String databasePrefix, String databasePassphrase})?
  >
  _readHeadlessEmailCredentials() async {
    final rememberMe = await _backgroundEmailCredentialStore.readResult(
      key: rememberMeChoiceCredentialKey(),
    );
    if (rememberMe is! CredentialReadValue ||
        rememberMe.value != true.toString()) {
      return null;
    }

    final storedJid = await _backgroundEmailCredentialStore.readResult(
      key: CredentialStore.registerKey('jid'),
    );
    if (storedJid is! CredentialReadValue) {
      return null;
    }
    final principalJid = normalizedAddressKey(storedJid.value);
    if (principalJid == null) {
      return null;
    }
    final storedPrefix = await _backgroundEmailCredentialStore.readResult(
      key: databasePrefixCredentialKey(principalJid),
    );
    if (storedPrefix is! CredentialReadValue) {
      return null;
    }
    final databasePrefix = tryNormalizeAppOwnedPathSegment(storedPrefix.value);
    if (databasePrefix == null) {
      return null;
    }
    final storedPassphrase = await _backgroundEmailCredentialStore.readResult(
      key: databasePassphraseCredentialKey(databasePrefix),
    );
    if (storedPassphrase is! CredentialReadValue ||
        storedPassphrase.value.isEmpty) {
      return null;
    }
    return (
      principalJid: principalJid,
      databasePrefix: databasePrefix,
      databasePassphrase: storedPassphrase.value,
    );
  }

  CredentialStore get _backgroundEmailCredentialStore =>
      _emailCredentialStore ??= CredentialStore(
        capability: const Capability(),
        policy: const Policy(),
      );

  DeltaSafe get _backgroundEmailDeltaSafe => _emailDeltaSafe ??= DeltaSafe();

  @visibleForTesting
  Future<void> debugDrainEmailBackgroundFetch() =>
      _emailBackgroundFetchQueue.pending;

  @override
  void onRepeatEvent(DateTime timestamp) {
    _schedulePeriodicEmailBackgroundFetch();
  }

  @override
  Future<void> onDestroy(DateTime timestamp, _) async {
    _emailFetchState = _ForegroundEmailFetchState.destroyed;
    _attemptId = null;
    final handled = _mainEmailFetchHandled;
    if (handled != null && !handled.isCompleted) {
      handled.complete(true);
    }
    try {
      await _activeEmailAccounts?.cancelBackgroundFetch();
    } on DeltaSafeException catch (error, stackTrace) {
      _log.warning(
        'Failed to cancel headless email fetch before task destruction.',
        error,
        stackTrace,
      );
    }
    await _socket?.closeStreams();
    _socket = null;
    await _dataSubscription?.cancel();
    await _eventSubscription?.cancel();
    await _emailBackgroundFetchQueue.pending;
    await _drainIncomingDataQueue();
  }
}

@visibleForTesting
final class ForegroundSocketNotificationRequest {
  const ForegroundSocketNotificationRequest({
    required this.notificationId,
    required this.title,
    required this.body,
    required this.payload,
    required this.channelName,
    required this.showPreview,
    required this.dedupeKeys,
  });

  final int notificationId;
  final String title;
  final String? body;
  final String payload;
  final String channelName;
  final bool showPreview;
  final List<String> dedupeKeys;
}

@visibleForTesting
final class ForegroundSocketNotificationResolver {
  ForegroundSocketNotificationResolver({
    ForegroundMessageStanzaBuffer? buffer,
    ForegroundSocketMessageExtractor? extractor,
    DateTime Function()? now,
  }) : _buffer = buffer ?? ForegroundMessageStanzaBuffer(),
       _extractor = extractor ?? const ForegroundSocketMessageExtractor(),
       _now = now ?? DateTime.timestamp;

  static const Duration _dedupeTtl = Duration(seconds: 90);

  final ForegroundMessageStanzaBuffer _buffer;
  final ForegroundSocketMessageExtractor _extractor;
  final DateTime Function() _now;
  final Map<String, DateTime> _recentNotificationKeys = <String, DateTime>{};
  ForegroundNotificationSnapshot? _snapshot;

  void resetStream() => _buffer.clear();

  bool updateSnapshot(String raw) {
    final snapshot = ForegroundNotificationSnapshot.tryDecode(raw);
    if (snapshot == null) {
      return false;
    }
    _snapshot = snapshot;
    return true;
  }

  List<ForegroundSocketNotificationRequest> resolve(String socketData) {
    final snapshot = _snapshot;
    if (snapshot == null ||
        (!snapshot.strings.hasMessageLabels &&
            !snapshot.strings.hasEmailLabels)) {
      return const <ForegroundSocketNotificationRequest>[];
    }
    final requests = <ForegroundSocketNotificationRequest>[];
    for (final stanza in _buffer.add(socketData)) {
      final candidate = _extractor.extract(stanza, snapshot: snapshot);
      if (candidate == null) {
        continue;
      }
      final request = _requestFor(candidate, snapshot);
      if (request != null) {
        requests.add(request);
      }
    }
    return requests;
  }

  ForegroundSocketNotificationRequest? _headlessEmailFetchRequest() {
    final snapshot = _snapshot;
    if (snapshot == null ||
        !snapshot.backgroundMessageNotificationsEnabled ||
        !snapshot.strings.hasEmailLabels) {
      return null;
    }
    final payload = const NotificationPayloadCodec().emailInboxPayload;
    final dedupeKeys = <String>[payload];
    if (!_reserveDedupeKeys(dedupeKeys)) {
      return null;
    }
    return ForegroundSocketNotificationRequest(
      notificationId: foregroundNotificationStableId(payload),
      title: snapshot.strings.newEmailTitle.trim(),
      body: null,
      payload: payload,
      channelName: snapshot.strings.channelMessages,
      showPreview: false,
      dedupeKeys: dedupeKeys,
    );
  }

  ForegroundSocketNotificationRequest? _requestFor(
    ForegroundSocketMessageCandidate candidate,
    ForegroundNotificationSnapshot snapshot,
  ) {
    if (!snapshot.backgroundMessageNotificationsEnabled) {
      return null;
    }
    if (candidate.isMailPushHint) {
      return _mailPushRequestFor(candidate, snapshot);
    }
    if (!snapshot.strings.hasMessageLabels) {
      return null;
    }
    final policy = snapshot.policyFor(candidate.peerJid);
    if (policy?.allowsNotification(
          globalChatNotificationsMuted: snapshot.chatNotificationsMuted,
        ) ==
        false) {
      return null;
    }
    if (policy == null &&
        (snapshot.chatNotificationsMuted ||
            (snapshot.unknownSendersInRequests &&
                !snapshot.messageRequestNotificationsEnabled &&
                !snapshot.knownSenderAddresses.contains(
                  normalizedAddressKey(candidate.peerJid),
                )))) {
      return null;
    }
    final threadKey = _notificationThreadKey(policy, candidate.peerJid);
    if (threadKey.isEmpty) {
      return null;
    }
    final showPreview =
        policy?.resolvePreviews(snapshot.notificationPreviewsEnabled) ??
        snapshot.notificationPreviewsEnabled;
    final sanitizedBody = showPreview
        ? sanitizeNotificationPreview(candidate.preview)
        : null;
    final conversationTitle = _notificationLabel(
      policy?.title,
      fallback: candidate.conversationTitle,
    );
    final senderName = _notificationLabel(
      candidate.senderName,
      fallback: conversationTitle,
    );
    final presentation = _resolvePresentation(
      strings: snapshot.strings,
      conversationTitle: conversationTitle,
      senderName: senderName,
      isGroupConversation:
          policy?.isGroupConversation ?? candidate.isGroupConversation,
      sanitizedBody: sanitizedBody,
    );
    final dedupeKeys = candidate.dedupeKeys;
    if (dedupeKeys.isEmpty || !_reserveDedupeKeys(dedupeKeys)) {
      return null;
    }
    return ForegroundSocketNotificationRequest(
      notificationId: foregroundNotificationStableId(threadKey),
      title: presentation.title,
      body: presentation.body,
      payload: threadKey,
      channelName: snapshot.strings.channelMessages,
      showPreview: sanitizedBody != null,
      dedupeKeys: dedupeKeys,
    );
  }

  ForegroundSocketNotificationRequest? _mailPushRequestFor(
    ForegroundSocketMessageCandidate candidate,
    ForegroundNotificationSnapshot snapshot,
  ) {
    if (snapshot.emailNotificationsMuted || !snapshot.strings.hasEmailLabels) {
      return null;
    }
    final dedupeKeys = candidate.dedupeKeys;
    if (!_reserveDedupeKeys(dedupeKeys)) {
      return null;
    }
    final payload = const NotificationPayloadCodec().emailInboxPayload;
    return ForegroundSocketNotificationRequest(
      notificationId: foregroundNotificationStableId(payload),
      title: snapshot.strings.newEmailTitle.trim(),
      body: null,
      payload: payload,
      channelName: snapshot.strings.channelMessages,
      showPreview: false,
      dedupeKeys: dedupeKeys,
    );
  }

  bool _reserveDedupeKeys(List<String> dedupeKeys) {
    final now = _now();
    _recentNotificationKeys.removeWhere(
      (key, createdAt) => now.difference(createdAt) > _dedupeTtl,
    );
    for (final key in dedupeKeys) {
      if (_recentNotificationKeys.containsKey(key)) {
        return false;
      }
    }
    for (final key in dedupeKeys) {
      _recentNotificationKeys[key] = now;
    }
    return true;
  }

  ({String title, String? body}) _resolvePresentation({
    required ForegroundNotificationStrings strings,
    required String conversationTitle,
    required String senderName,
    required bool isGroupConversation,
    required String? sanitizedBody,
  }) {
    if (sanitizedBody != null) {
      return (
        title: isGroupConversation ? conversationTitle : senderName,
        body: isGroupConversation && senderName != conversationTitle
            ? '$senderName: $sanitizedBody'
            : sanitizedBody,
      );
    }
    final categoryTitle = strings.newMessageTitle.trim();
    final label = (isGroupConversation ? conversationTitle : senderName).trim();
    return (
      title: label.isEmpty ? categoryTitle : '$categoryTitle: $label',
      body: isGroupConversation && senderName.trim() != conversationTitle.trim()
          ? senderName
          : null,
    );
  }

  String _notificationLabel(String? value, {required String fallback}) {
    final normalized = value?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      return normalized;
    }
    return fallback.trim();
  }

  String _notificationThreadKey(
    ForegroundChatNotificationPolicy? policy,
    String chatId,
  ) {
    final policyThreadKey = policy?.threadKey.trim();
    if (policyThreadKey != null && policyThreadKey.isNotEmpty) {
      return policyThreadKey;
    }
    return const NotificationPayloadCodec().encodeChatId(chatId) ??
        chatId.trim();
  }
}

@visibleForTesting
final class ForegroundMessageStanzaBuffer {
  static const int _maxBufferCharacters = 128 * 1024;
  static const String _messageStartPrefix = '<message';

  String _buffer = '';

  void clear() => _buffer = '';

  List<String> add(String data) {
    if (data.isEmpty) {
      return const <String>[];
    }
    _buffer = '$_buffer$data';
    if (_buffer.length > _maxBufferCharacters) {
      _trimOversizedBuffer();
    }
    final stanzas = <String>[];
    while (_buffer.isNotEmpty) {
      final start = _findMessageStart(_buffer);
      if (start == -1) {
        _retainPossibleMessageStartPrefix();
        return stanzas;
      }
      if (start > 0) {
        _buffer = _buffer.substring(start);
      }
      final end = _findTopLevelMessageEnd(_buffer);
      if (end == null) {
        return stanzas;
      }
      stanzas.add(_buffer.substring(0, end));
      _buffer = _buffer.substring(end);
    }
    return stanzas;
  }

  void _trimOversizedBuffer() {
    final start = _findMessageStart(_buffer);
    if (start == -1) {
      _retainPossibleMessageStartPrefix();
      return;
    }
    _buffer = _buffer.substring(start);
    if (_buffer.length > _maxBufferCharacters) {
      _buffer = '';
    }
  }

  int _findMessageStart(String value) {
    var index = value.indexOf(_messageStartPrefix);
    while (index != -1) {
      final after = index + _messageStartPrefix.length;
      if (after >= value.length ||
          _isXmlNameBoundary(value.codeUnitAt(after))) {
        return index;
      }
      index = value.indexOf(_messageStartPrefix, index + 1);
    }
    return -1;
  }

  void _retainPossibleMessageStartPrefix() {
    final maxSuffixLength = _messageStartPrefix.length - 1;
    final suffixStart = _buffer.length > maxSuffixLength
        ? _buffer.length - maxSuffixLength
        : 0;
    final suffix = _buffer.substring(suffixStart);
    for (var length = suffix.length; length > 0; length--) {
      final candidate = suffix.substring(suffix.length - length);
      if (_messageStartPrefix.startsWith(candidate)) {
        _buffer = candidate;
        return;
      }
    }
    _buffer = '';
  }

  int? _findTopLevelMessageEnd(String value) {
    var index = 0;
    var depth = 0;
    while (index < value.length) {
      if (value.codeUnitAt(index) != 0x3c) {
        index++;
        continue;
      }
      if (value.startsWith('<!--', index)) {
        final end = value.indexOf('-->', index + 4);
        if (end == -1) return null;
        index = end + 3;
        continue;
      }
      if (value.startsWith('<![CDATA[', index)) {
        final end = value.indexOf(']]>', index + 9);
        if (end == -1) return null;
        index = end + 3;
        continue;
      }
      if (value.startsWith('<?', index)) {
        final end = value.indexOf('?>', index + 2);
        if (end == -1) return null;
        index = end + 2;
        continue;
      }
      if (value.startsWith('</', index)) {
        final tagEnd = _findTagEnd(value, index + 2);
        if (tagEnd == null) return null;
        if (_isMessageTagName(_readTagName(value, index + 2))) {
          depth--;
          if (depth <= 0) {
            return tagEnd + 1;
          }
        }
        index = tagEnd + 1;
        continue;
      }
      if (value.startsWith('<!', index)) {
        final end = value.indexOf('>', index + 2);
        if (end == -1) return null;
        index = end + 1;
        continue;
      }
      final tagEnd = _findTagEnd(value, index + 1);
      if (tagEnd == null) return null;
      if (_isMessageTagName(_readTagName(value, index + 1))) {
        if (_isSelfClosingTag(value, tagEnd)) {
          if (depth == 0) {
            return tagEnd + 1;
          }
        } else {
          depth++;
        }
      }
      index = tagEnd + 1;
    }
    return null;
  }

  int? _findTagEnd(String value, int start) {
    int? quote;
    var index = start;
    while (index < value.length) {
      final codeUnit = value.codeUnitAt(index);
      if (quote != null) {
        if (codeUnit == quote) {
          quote = null;
        }
      } else if (codeUnit == 0x22 || codeUnit == 0x27) {
        quote = codeUnit;
      } else if (codeUnit == 0x3e) {
        return index;
      }
      index++;
    }
    return null;
  }

  String _readTagName(String value, int start) {
    var index = start;
    while (index < value.length && value.codeUnitAt(index) <= 0x20) {
      index++;
    }
    final begin = index;
    while (index < value.length &&
        !_isXmlNameBoundary(value.codeUnitAt(index))) {
      index++;
    }
    return value.substring(begin, index);
  }

  bool _isMessageTagName(String rawName) {
    final name = rawName.trim();
    if (name.isEmpty) {
      return false;
    }
    final colonIndex = name.indexOf(':');
    final localName = colonIndex == -1 ? name : name.substring(colonIndex + 1);
    return localName == 'message';
  }

  bool _isSelfClosingTag(String value, int tagEnd) {
    var index = tagEnd - 1;
    while (index >= 0 && value.codeUnitAt(index) <= 0x20) {
      index--;
    }
    return index >= 0 && value.codeUnitAt(index) == 0x2f;
  }

  bool _isXmlNameBoundary(int codeUnit) {
    return codeUnit <= 0x20 || codeUnit == 0x2f || codeUnit == 0x3e;
  }
}

@visibleForTesting
final class ForegroundSocketMessageCandidate {
  const ForegroundSocketMessageCandidate.chat({
    required this.peerJid,
    required this.senderJid,
    required this.senderName,
    required this.conversationTitle,
    required this.preview,
    required this.isGroupConversation,
    required this.dedupeKeys,
  }) : isMailPushHint = false;

  const ForegroundSocketMessageCandidate.mailPushHint({
    required this.dedupeKeys,
  }) : peerJid = '',
       senderJid = '',
       senderName = '',
       conversationTitle = '',
       preview = null,
       isGroupConversation = false,
       isMailPushHint = true;

  final String peerJid;
  final String senderJid;
  final String senderName;
  final String conversationTitle;
  final String? preview;
  final bool isGroupConversation;
  final bool isMailPushHint;
  final List<String> dedupeKeys;
}

@visibleForTesting
final class ForegroundSocketMessageExtractor {
  const ForegroundSocketMessageExtractor();

  static const XmlParseLimits _parseLimits = XmlParseLimits(
    maxBytes: 64 * 1024,
    maxNodes: 512,
    maxDepth: 32,
    maxDuration: Duration(milliseconds: 50),
  );
  static const Set<String> _mamNamespaces = <String>{
    'urn:xmpp:mam:0',
    'urn:xmpp:mam:1',
    'urn:xmpp:mam:2',
    'urn:xmpp:mam:tmp',
  };
  static const String _carbonsNamespace = 'urn:xmpp:carbons:2';
  static const String _messageCorrectionNamespace =
      'urn:xmpp:message-correct:0';
  static const String _messageRetractionNamespace =
      'urn:xmpp:message-retract:1';
  static const String _receiptsNamespace = 'urn:xmpp:receipts';
  static const String _chatMarkersNamespace = 'urn:xmpp:chat-markers:0';
  static const String _mailPushNamespace = 'urn:axichat:mail-push:0';
  static const String _mailPushSenderLocalPart = 'mail-notify';

  ForegroundSocketMessageCandidate? extract(
    String raw, {
    required ForegroundNotificationSnapshot snapshot,
  }) {
    final document = tryParseXml(raw, _parseLimits);
    if (document == null) {
      return null;
    }
    final root = document.rootElement;
    if (root.name.local != 'message') {
      return null;
    }
    final mailPushHint = _mailPushHintCandidate(root, snapshot);
    if (mailPushHint != null) {
      return mailPushHint;
    }
    if (_suppressedMessageType(root)) {
      return null;
    }
    if (_hasSuppressedWrapper(root) || _hasSuppressedMutation(root)) {
      return null;
    }

    final from = fullAddress(root.getAttribute('from'))?.trim();
    if (from == null || from.isEmpty) {
      return null;
    }
    final body = _directChildText(root, 'body');
    final subject = _directChildText(root, 'subject');
    final type = root.getAttribute('type')?.trim();
    final isGroupConversation = type == 'groupchat';
    final peerJid = bareAddress(from)?.trim();
    if (peerJid == null || peerJid.isEmpty) {
      return null;
    }
    if (_isSelfDirectMessage(
      from: from,
      isGroupConversation: isGroupConversation,
      accountJid: snapshot.accountJid,
    )) {
      return null;
    }
    if (!isGroupConversation && snapshot.blocksInboundSender(from)) {
      return null;
    }

    final policy = snapshot.policyFor(peerJid);
    final senderResource = addressResourcePart(from);
    if (isGroupConversation &&
        _isOwnGroupEcho(senderResource, policy?.myNickname)) {
      return null;
    }

    final preview = ChatSubjectCodec.previewText(
      body: body,
      subject: isGroupConversation ? null : subject,
    );
    final encrypted = _hasDirectChild(
      root,
      'encrypted',
      namespace: mox.omemoXmlns,
    );
    final fileUpload = _hasDirectChild(
      root,
      'file-upload',
      namespace: mox.fileUploadNotificationXmlns,
    );
    if (preview == null && !encrypted && !fileUpload) {
      return null;
    }
    final senderName = isGroupConversation
        ? _displayName(
            senderResource,
            fallback: displaySafeAddress(from, includeResource: true) ?? from,
          )
        : _displayName(
            policy?.title,
            fallback:
                addressDisplayLabel(from) ?? displaySafeAddress(from) ?? from,
          );
    final conversationTitle = _displayName(
      policy?.title,
      fallback: isGroupConversation
          ? addressDisplayLabel(peerJid) ??
                displaySafeAddress(peerJid) ??
                peerJid
          : senderName,
    );
    final dedupeKeys = <String>{
      ?foregroundNotificationStanzaDedupeKey(root.getAttribute('id')),
    }.toList(growable: false);
    return ForegroundSocketMessageCandidate.chat(
      peerJid: peerJid,
      senderJid: from,
      senderName: senderName,
      conversationTitle: conversationTitle,
      preview: preview,
      isGroupConversation: isGroupConversation,
      dedupeKeys: dedupeKeys,
    );
  }

  ForegroundSocketMessageCandidate? _mailPushHintCandidate(
    xml.XmlElement root,
    ForegroundNotificationSnapshot snapshot,
  ) {
    if (root.getAttribute('type')?.trim() != 'headline') {
      return null;
    }
    final accountJid = snapshot.accountJid?.trim();
    if (accountJid == null || accountJid.isEmpty) {
      return null;
    }
    final from = fullAddress(root.getAttribute('from'))?.trim();
    if (from == null || from.isEmpty) {
      return null;
    }
    if (addressLocalPart(from)?.trim().toLowerCase() !=
        _mailPushSenderLocalPart) {
      return null;
    }
    final accountBare = bareAddress(accountJid) ?? accountJid;
    final fromBare = bareAddress(from) ?? from;
    final accountDomain = addressDomainPart(accountBare)?.toLowerCase();
    final fromDomain = addressDomainPart(fromBare)?.toLowerCase();
    if (accountDomain == null || fromDomain != accountDomain) {
      return null;
    }
    final to = fullAddress(root.getAttribute('to'))?.trim();
    if (to != null && to.isNotEmpty && !sameBareAddress(to, accountJid)) {
      return null;
    }
    if (!_hasDirectChild(root, 'x', namespace: _mailPushNamespace)) {
      return null;
    }
    final dedupeKeys = <String>{
      ?foregroundNotificationMailPushDedupeKey(root.getAttribute('id')),
    }.toList(growable: false);
    return ForegroundSocketMessageCandidate.mailPushHint(
      dedupeKeys: dedupeKeys,
    );
  }

  bool _suppressedMessageType(xml.XmlElement root) {
    final type = root.getAttribute('type')?.trim();
    return type == 'error' || type == 'headline';
  }

  bool _hasSuppressedWrapper(xml.XmlElement root) {
    return _hasDirectChild(root, 'result', namespaces: _mamNamespaces) ||
        _hasDirectChild(root, 'sent', namespace: _carbonsNamespace) ||
        _hasDirectChild(root, 'received', namespace: _carbonsNamespace);
  }

  bool _hasSuppressedMutation(xml.XmlElement root) {
    return _hasDirectChild(
          root,
          'replace',
          namespace: _messageCorrectionNamespace,
        ) ||
        _hasDirectChild(
          root,
          'retract',
          namespace: _messageRetractionNamespace,
        ) ||
        _hasDirectChild(
          root,
          'retracted',
          namespace: _messageRetractionNamespace,
        ) ||
        _hasDirectChild(root, 'received', namespace: _receiptsNamespace) ||
        _hasDirectChild(root, 'displayed', namespace: _chatMarkersNamespace) ||
        _hasDirectChild(root, 'acknowledged', namespace: _chatMarkersNamespace);
  }

  bool _hasDirectChild(
    xml.XmlElement root,
    String localName, {
    String? namespace,
    Set<String> namespaces = const <String>{},
  }) {
    for (final child in root.children.whereType<xml.XmlElement>()) {
      if (child.name.local != localName) {
        continue;
      }
      final childNamespace = _namespaceFor(child);
      if (namespace != null) {
        if (childNamespace == namespace) {
          return true;
        }
        continue;
      }
      if (namespaces.isNotEmpty) {
        if (childNamespace != null && namespaces.contains(childNamespace)) {
          return true;
        }
        continue;
      }
      return true;
    }
    return false;
  }

  String? _directChildText(xml.XmlElement root, String localName) {
    for (final child in root.children.whereType<xml.XmlElement>()) {
      if (child.name.local != localName) {
        continue;
      }
      final text = child.innerText.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
    return null;
  }

  String? _namespaceFor(xml.XmlElement element) {
    final namespace = element.name.namespaceUri?.trim();
    if (namespace != null && namespace.isNotEmpty) {
      return namespace;
    }
    final defaultNamespace = element.getAttribute('xmlns')?.trim();
    if (defaultNamespace != null && defaultNamespace.isNotEmpty) {
      return defaultNamespace;
    }
    return null;
  }

  bool _isSelfDirectMessage({
    required String from,
    required bool isGroupConversation,
    required String? accountJid,
  }) {
    if (isGroupConversation) {
      return false;
    }
    final account = accountJid?.trim();
    return account != null &&
        account.isNotEmpty &&
        sameBareAddress(from, account);
  }

  bool _isOwnGroupEcho(String? resource, String? myNickname) {
    final normalizedResource = resource?.trim().toLowerCase();
    final normalizedNickname = myNickname?.trim().toLowerCase();
    return normalizedResource != null &&
        normalizedResource.isNotEmpty &&
        normalizedNickname != null &&
        normalizedNickname.isNotEmpty &&
        normalizedResource == normalizedNickname;
  }

  String _displayName(String? value, {required String fallback}) {
    final normalized = value?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      return normalized;
    }
    return fallback.trim();
  }
}

@visibleForTesting
final class ForegroundSocketNotificationPresenter {
  ForegroundSocketNotificationPresenter({
    local_notifications.FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin =
           plugin ?? local_notifications.FlutterLocalNotificationsPlugin();

  static const String _androidIconPath = '@mipmap/ic_launcher';
  static const String _androidGroupKey = 'im.axi.axichat.MESSAGES';

  final local_notifications.FlutterLocalNotificationsPlugin _plugin;
  var _initialized = false;
  Future<void>? _initialization;

  Future<bool> show(ForegroundSocketNotificationRequest request) async {
    if (!Platform.isAndroid) {
      return false;
    }
    try {
      await _ensureInitialized();
      final details = local_notifications.NotificationDetails(
        android: local_notifications.AndroidNotificationDetails(
          request.channelName,
          request.channelName,
          groupKey: _androidGroupKey,
          importance: local_notifications.Importance.max,
          priority: local_notifications.Priority.high,
          icon: _androidIconPath,
          category: local_notifications.AndroidNotificationCategory.message,
          visibility: request.showPreview
              ? local_notifications.NotificationVisibility.public
              : local_notifications.NotificationVisibility.private,
        ),
      );
      await _plugin.show(
        id: request.notificationId,
        title: request.title,
        body: request.body,
        notificationDetails: details,
        payload: request.payload,
      );
      return true;
    } on MissingPluginException catch (error, stackTrace) {
      ForegroundSocket._log.warning(
        'Foreground notification plugin unavailable.',
        error,
        stackTrace,
      );
      return false;
    } on PlatformException catch (error, stackTrace) {
      ForegroundSocket._log.warning(
        'Foreground notification failed.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<void> _ensureInitialized() {
    if (_initialized) {
      return Future<void>.value();
    }
    final pending = _initialization;
    if (pending != null) {
      return pending;
    }
    final initialization = _initialize();
    _initialization = initialization;
    return initialization;
  }

  Future<void> _initialize() async {
    const androidSettings = local_notifications.AndroidInitializationSettings(
      _androidIconPath,
    );
    const settings = local_notifications.InitializationSettings(
      android: androidSettings,
    );
    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: handleBackgroundNotificationResponse,
        onDidReceiveBackgroundNotificationResponse:
            handleBackgroundNotificationResponse,
      );
      _initialized = true;
    } finally {
      _initialization = null;
    }
  }
}

enum _ForegroundSocketConnectLifecycle { accepting, quiesced }

class ForegroundSocketWrapper implements XmppSocketWrapper {
  ForegroundSocketWrapper({
    ForegroundTaskBridge? bridge,
    Duration? connectTimeout,
    Duration? secureTimeout,
  }) : _bridge = bridge ?? foregroundTaskBridge,
       _connectTimeout = connectTimeout ?? _defaultTaskResponseTimeout,
       _secureTimeout = secureTimeout ?? _defaultTaskResponseTimeout;

  static final _log = Logger('ForegroundSocketWrapper');
  static const Duration _defaultTaskResponseTimeout = Duration(seconds: 20);
  final ForegroundTaskBridge _bridge;
  final AsyncQueue _leaseOperations = AsyncQueue();
  final Duration _connectTimeout;
  final Duration _secureTimeout;
  final StreamController<String> _dataStream = StreamController.broadcast();
  final StreamController<mox.XmppSocketEvent> _eventStream =
      StreamController.broadcast();
  void Function()? _onConnectSuccess;
  void Function(SocketException error)? _onConnectError;
  FutureOr<void> Function()? _onConnectFailure;

  var _connect = Completer<bool>();
  var _secure = Completer<bool>();
  var _secureResult = false;
  final Set<Completer<void>> _connectInvocations = <Completer<void>>{};
  ({String domain, List<XmppEndpoint> remaining})? _activeEndpointAttempt;
  ({String domain, List<XmppEndpoint> endpoints})? _retryEndpointCandidates;
  _ForegroundSocketConnectLifecycle _connectLifecycle =
      _ForegroundSocketConnectLifecycle.accepting;
  int _connectGeneration = 0;
  String? _attemptId;
  XmppEndpointSecurity? _explicitEndpointSecurity;
  XmppEndpointSecurity? _connectedEndpointSecurity;
  var _listenerRegistered = false;
  var _serviceAcquired = false;
  Stopwatch? _connectOperationElapsed;
  Duration? _activeConnectTimeout;
  DateTime? _lastIncomingAt;
  DateTime? _lastOutgoingAt;

  Future<void> _onReceiveTaskData(String data) async {
    if (_connectLifecycle == _ForegroundSocketConnectLifecycle.quiesced) {
      return;
    }
    if (data == taskRestartedPrefix) {
      _connectGeneration += 1;
      _attemptId = null;
      _cancelPendingTaskResponses();
      _secureResult = false;
      _eventStream.add(mox.XmppSocketClosureEvent(false));
      return;
    }
    final separatorIndex = data.indexOf(join);
    final type = separatorIndex == -1
        ? data
        : data.substring(0, separatorIndex);
    final payloadLength = separatorIndex == -1
        ? 0
        : data.length - separatorIndex - join.length;
    _log.fine('Received main: type=$type payloadLen=$payloadLength');
    if (data.startsWith('$mainAliveProbePrefix$join')) {
      final token = data.substring('$mainAliveProbePrefix$join'.length);
      try {
        await _bridge.send([mainAliveAckPrefix, token]);
      } on Exception catch (error, stackTrace) {
        _log.fine('Failed to acknowledge main-alive probe.', error, stackTrace);
      }
      return;
    } else if (data.startsWith('$foregroundNotificationShownPrefix$join')) {
      _recordForegroundNotificationShown(
        data.substring('$foregroundNotificationShownPrefix$join'.length),
      );
      return;
    }
    final message = _decodeSocketMessage(data);
    if (message == null || message.attemptId != _attemptId) return;
    data = message.message;
    if (data.startsWith('$dataPrefix$join')) {
      _recordIncomingTraffic();
      _dataStream.add(data.substring('$dataPrefix$join'.length));
    } else if (data == socketErrorPrefix) {
      _eventStream.add(mox.XmppSocketErrorEvent(''));
    } else if (data.startsWith('$socketClosurePrefix$join')) {
      _eventStream.add(mox.XmppSocketClosureEvent(_boolFromPayload(data)));
    } else if (data.startsWith('$connectPrefix$join')) {
      final parts = data.split(join);
      _completeConnect(
        _boolFromPayload(data),
        secure: parts.length > 2 && parts[2].toLowerCase() == 'true',
        endpointSecurity: parts.length > 3 && parts[3].isNotEmpty
            ? XmppEndpointSecurity.fromWireName(parts[3])
            : null,
        domain: parts.length > 4 ? parts[4] : null,
        remainingEndpointCandidates: parts.length > 5 && parts[5].isNotEmpty
            ? decodeXmppEndpoints(parts[5])
            : const <XmppEndpoint>[],
      );
    } else if (data.startsWith('$securePrefix$join')) {
      _completeSecure(_boolFromPayload(data));
    }
  }

  bool _boolFromPayload(String data) {
    final parts = data.split(join);
    if (parts.length < 2) return false;
    return parts[1].toLowerCase() == 'true';
  }

  void _recordForegroundNotificationShown(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! List) {
        return;
      }
      _foregroundNotificationShownController.add(
        decoded.whereType<String>().toList(growable: false),
      );
    } on FormatException {
      return;
    }
  }

  void _completeConnect(
    bool connected, {
    required bool secure,
    required XmppEndpointSecurity? endpointSecurity,
    required String? domain,
    required List<XmppEndpoint> remainingEndpointCandidates,
  }) {
    if (_connect.isCompleted) return;
    _secureResult = connected && secure;
    if (connected) {
      _connectedEndpointSecurity = endpointSecurity;
      final normalizedDomain = domain == null
          ? null
          : xmppDomainToAscii(domain);
      _activeEndpointAttempt = normalizedDomain == null
          ? null
          : (
              domain: normalizedDomain,
              remaining: List<XmppEndpoint>.unmodifiable(
                remainingEndpointCandidates,
              ),
            );
      _retryEndpointCandidates = null;
    }
    _connect.complete(connected);
    if (!connected || secure) {
      _finishConnectOperation();
    }
    if (connected) {
      _onConnectSuccess?.call();
      return;
    }
    _onConnectError?.call(
      const SocketException('Foreground socket connection failed.'),
    );
  }

  void _completeSecure(bool secure) {
    if (_secure.isCompleted) return;
    _secureResult = secure;
    _finishConnectOperation();
    _secure.complete(secure);
  }

  void _sendToTask(List<Object> strings) {
    final attemptId = _attemptId;
    if (attemptId == null) return;
    final type = strings.isEmpty ? 'Unknown' : strings.first.toString();
    final payloadLength = strings
        .skip(1)
        .fold<int>(0, (sum, part) => sum + part.toString().length);
    _log.info(
      'Sending to task: type=$type parts=${strings.length} '
      'payloadLen=$payloadLength',
    );
    fireAndForget(() async {
      await _bridge.send([strings.first, attemptId, ...strings.skip(1)]);
    }, operationName: _foregroundSocketSendOperationName);
  }

  @override
  bool isSecure() => _secureResult;

  @override
  XmppEndpointSecurity? get connectedEndpointSecurity =>
      _connectedEndpointSecurity;

  @override
  void setExplicitEndpointSecurity(XmppEndpointSecurity? security) {
    _explicitEndpointSecurity = security;
  }

  @override
  void restoreConnectedEndpointSecurity(XmppEndpointSecurity? security) {
    _connectedEndpointSecurity = security;
  }

  @override
  List<XmppEndpoint> get remainingEndpointCandidates =>
      _activeEndpointAttempt?.remaining ?? const <XmppEndpoint>[];

  @override
  bool get hasRetryEndpointCandidates =>
      _retryEndpointCandidates?.endpoints.isNotEmpty ?? false;

  @override
  void rejectConnectedEndpointBeforeAuthentication() {
    final attempt = _activeEndpointAttempt;
    _activeEndpointAttempt = null;
    _retryEndpointCandidates = attempt == null || attempt.remaining.isEmpty
        ? null
        : (domain: attempt.domain, endpoints: attempt.remaining);
  }

  @override
  void acceptConnectedEndpoint() {
    _activeEndpointAttempt = null;
    _retryEndpointCandidates = null;
  }

  @override
  void registerConnectionCallbacks({
    void Function()? onConnectSuccess,
    void Function(SocketException error)? onConnectError,
    FutureOr<void> Function()? onConnectFailure,
  }) {
    _onConnectSuccess = onConnectSuccess;
    _onConnectError = onConnectError;
    _onConnectFailure = onConnectFailure;
  }

  @override
  bool managesKeepalives() => false;

  @override
  Stream<String> getDataStream() => _dataStream.stream;

  @override
  Stream<mox.XmppSocketEvent> getEventStream() => _eventStream.stream;

  @override
  Future<bool> secure(String domain) => _trackConnectInvocation(
    startsConnection: false,
    run: (generation) async {
      if (_attemptId == null) return false;
      _secure = Completer<bool>();
      _connectOperationElapsed ??= Stopwatch()..start();
      _sendToTask([securePrefix, domain]);
      final secured = await _awaitSecureResponse(domain, generation);
      return _connectInvocationIsCurrent(generation) && secured;
    },
  );

  @override
  bool whitespacePingAllowed() => true;

  @override
  DateTime? get lastIncomingAt => _lastIncomingAt;

  @override
  DateTime? get lastOutgoingAt => _lastOutgoingAt;

  void _recordIncomingTraffic() {
    _lastIncomingAt = DateTime.timestamp();
  }

  void _recordOutgoingTraffic() {
    _lastOutgoingAt = DateTime.timestamp();
  }

  @override
  Future<bool> connect(String domain, {String? host, int? port}) =>
      _trackConnectInvocation(
        startsConnection: true,
        run: (generation) async {
          if (!_connectInvocationIsCurrent(generation)) return false;
          _connect = Completer<bool>();
          _secure = Completer<bool>();
          _secureResult = false;

          late final String normalizedDomain;
          late final List<XmppEndpoint> endpoints;
          try {
            normalizedDomain = xmppDomainToAscii(domain);
            if (host == null || host.trim().isEmpty) {
              final retryEndpoints = _takeRetryEndpointCandidates(
                normalizedDomain,
              );
              if (retryEndpoints != null) {
                return await _connectToResolvedEndpoints(
                  normalizedDomain,
                  retryEndpoints,
                  timeout: _connectTimeout,
                  generation: generation,
                );
              }
            } else {
              acceptConnectedEndpoint();
            }
            endpoints = await resolveXmppEndpoints(
              normalizedDomain,
              host: host,
              port: port,
              explicitEndpointSecurity:
                  _explicitEndpointSecurity ??
                  _connectedEndpointSecurity ??
                  XmppEndpointSecurity.startTls,
            );
          } on FormatException catch (error) {
            if (!_connectInvocationIsCurrent(generation)) return false;
            _log.warning('XMPP endpoint discovery failed: $error');
            await _onConnectFailure?.call();
            return false;
          } on XmppEndpointResolutionException catch (error) {
            if (!_connectInvocationIsCurrent(generation)) return false;
            _log.warning('XMPP endpoint discovery failed: $error');
            await _onConnectFailure?.call();
            return false;
          }
          if (!_connectInvocationIsCurrent(generation)) return false;
          return _connectToResolvedEndpoints(
            normalizedDomain,
            endpoints,
            timeout: _connectTimeout,
            generation: generation,
          );
        },
      );

  @override
  Future<bool> connectToResolvedEndpoints(
    String domain,
    List<XmppEndpoint> endpoints, {
    Duration? timeout,
  }) => _trackConnectInvocation(
    startsConnection: true,
    run: (generation) async {
      if (!_connectInvocationIsCurrent(generation)) return false;
      _connect = Completer<bool>();
      _secure = Completer<bool>();
      _secureResult = false;
      acceptConnectedEndpoint();
      return _connectToResolvedEndpoints(
        domain,
        endpoints,
        timeout: timeout ?? _connectTimeout,
        generation: generation,
      );
    },
  );

  Future<bool> _connectToResolvedEndpoints(
    String domain,
    List<XmppEndpoint> endpoints, {
    required Duration timeout,
    required int generation,
  }) async {
    if (!_connectInvocationIsCurrent(generation)) return false;
    if (endpoints.isEmpty) {
      _log.warning('XMPP service is explicitly unavailable for this domain.');
      await _onConnectFailure?.call();
      return false;
    }

    if (!_listenerRegistered) {
      _bridge.registerListener(foregroundClientXmpp, _onReceiveTaskData);
      _listenerRegistered = true;
    }

    _activeConnectTimeout = timeout;
    _connectOperationElapsed = Stopwatch()..start();

    final notificationText = toBeginningOfSentenceCase(
      ConnectionState.connecting.name,
    );

    try {
      await _leaseOperations
          .run(() async {
            if (!_connectInvocationIsCurrent(generation)) return;
            await _bridge.acquire(
              clientId: foregroundClientXmpp,
              config: buildForegroundServiceConfig(
                notificationText: notificationText,
              ),
            );
            _serviceAcquired = true;
          })
          .timeout(_remainingConnectOperationTime());
      if (!_connectInvocationIsCurrent(generation)) return false;
      _log.info(
        'Foreground XMPP lease acquired. Connecting through '
        '${endpoints.length} discovered endpoint(s).',
      );
    } on TimeoutException {
      if (!_connectInvocationIsCurrent(generation)) return false;
      const error = SocketException(
        'Foreground task startup exceeded the XMPP connection deadline.',
      );
      _log.warning(error.message);
      _onConnectError?.call(error);
      _resetSocketAttempt();
      await _onConnectFailure?.call();
      return false;
    } on ForegroundServiceUnavailableException {
      if (!_connectInvocationIsCurrent(generation)) return false;
      _resetSocketAttempt();
      if (!XmppReconnectionPolicy.isReconnectDispatch) rethrow;
      await _onConnectFailure?.call();
      return false;
    } on Exception {
      if (_connectInvocationIsCurrent(generation)) _resetSocketAttempt();
      rethrow;
    }

    if (!_connectInvocationIsCurrent(generation)) return false;
    final remaining = _remainingConnectOperationTime();
    if (remaining.inMilliseconds <= 0) {
      const error = SocketException('Foreground task connect timed out.');
      _onConnectError?.call(error);
      _resetSocketAttempt();
      await _onConnectFailure?.call();
      return false;
    }
    _sendToTask([
      connectPrefix,
      domain,
      encodeXmppEndpoints(endpoints),
      remaining.inMilliseconds,
    ]);
    final connected = await _awaitConnectResponse(remaining, generation);
    if (!_connectInvocationIsCurrent(generation)) return false;
    if (!connected) {
      await _onConnectFailure?.call();
    }
    return connected;
  }

  @override
  void write(String data) {
    XmppReconnectionPolicy.completeCurrentReconnectDispatch();
    if (_connectLifecycle == _ForegroundSocketConnectLifecycle.quiesced) {
      return;
    }
    _recordOutgoingTraffic();
    _sendToTask([writePrefix, data]);
  }

  @override
  void close() {
    _connectGeneration += 1;
    _resetSocketAttempt();
  }

  @override
  void destroy() {
    _connectGeneration += 1;
    _resetSocketAttempt(closeCommand: destroyPrefix);
  }

  @override
  Future<void> closeStreams() async {
    await quiesceConnect();
    if (!_dataStream.isClosed) {
      await _dataStream.close();
    }
    if (!_eventStream.isClosed) {
      await _eventStream.close();
    }
  }

  @override
  void prepareDisconnect() {}

  void _resetSocketAttempt({String closeCommand = closePrefix}) {
    _sendToTask([closeCommand]);
    _attemptId = null;
    _cancelPendingTaskResponses();
    _finishConnectOperation();
    _secureResult = false;
  }

  Future<void> reset() async {
    _log.info(
      'Resetting foreground socket wrapper. '
      'serviceAcquired=$_serviceAcquired listenerRegistered=$_listenerRegistered',
    );
    _connectGeneration += 1;
    _resetSocketAttempt();
    _detachListener();
    await _releaseService();
  }

  @override
  Future<void> quiesceConnect() async {
    _connectLifecycle = _ForegroundSocketConnectLifecycle.quiesced;
    acceptConnectedEndpoint();
    while (true) {
      await reset();
      final pending = _connectInvocations
          .map((invocation) => invocation.future)
          .toList(growable: false);
      if (pending.isEmpty) return;
      await Future.wait(pending);
    }
  }

  void _cancelPendingTaskResponses() {
    if (!_connect.isCompleted) {
      _connect.complete(false);
    }
    if (!_secure.isCompleted) {
      _secure.complete(false);
    }
  }

  Future<void> _releaseService() => _leaseOperations.run(() async {
    if (!_serviceAcquired) {
      return;
    }
    await _bridge.release(foregroundClientXmpp);
    _serviceAcquired = false;
  });

  void _detachListener() {
    if (!_listenerRegistered) {
      return;
    }
    _bridge.unregisterListener(foregroundClientXmpp);
    _listenerRegistered = false;
  }

  Future<bool> _awaitConnectResponse(Duration timeout, int generation) async {
    try {
      return await _connect.future.timeout(timeout);
    } on TimeoutException {
      if (!_connectInvocationIsCurrent(generation)) return false;
      const error = SocketException('Foreground task connect timed out.');
      _log.warning('Timed out waiting for the foreground task connect result.');
      _onConnectError?.call(error);
      _resetSocketAttempt();
      return false;
    }
  }

  Future<bool> _awaitSecureResponse(String domain, int generation) async {
    final operationRemaining = _remainingConnectOperationTime();
    if (operationRemaining <= Duration.zero) {
      _log.warning('XMPP connection deadline elapsed before TLS completed.');
      _resetSocketAttempt();
      return false;
    }
    final responseTimeout = operationRemaining < _secureTimeout
        ? operationRemaining
        : _secureTimeout;
    try {
      return await _secure.future.timeout(responseTimeout);
    } on TimeoutException {
      if (!_connectInvocationIsCurrent(generation)) return false;
      _log.warning(
        'Timed out waiting for the foreground task secure result for $domain.',
      );
      _resetSocketAttempt();
      return false;
    }
  }

  void _finishConnectOperation() {
    _connectOperationElapsed?.stop();
    _connectOperationElapsed = null;
    _activeConnectTimeout = null;
  }

  Duration _remainingConnectOperationTime() {
    final operationElapsed = _connectOperationElapsed?.elapsed ?? Duration.zero;
    final operationRemaining =
        (_activeConnectTimeout ?? _connectTimeout) - operationElapsed;
    return operationRemaining.isNegative ? Duration.zero : operationRemaining;
  }

  Future<bool> _trackConnectInvocation({
    required bool startsConnection,
    required Future<bool> Function(int generation) run,
  }) async {
    if (_connectLifecycle == _ForegroundSocketConnectLifecycle.quiesced) {
      return false;
    }
    if (startsConnection) {
      _resetSocketAttempt();
      _connectGeneration += 1;
      _attemptId = const Uuid().v4();
    }
    final generation = _connectGeneration;
    final completion = Completer<void>();
    _connectInvocations.add(completion);
    try {
      return await run(generation);
    } finally {
      _connectInvocations.remove(completion);
      completion.complete();
    }
  }

  bool _connectInvocationIsCurrent(int generation) =>
      _connectLifecycle == _ForegroundSocketConnectLifecycle.accepting &&
      generation == _connectGeneration;

  List<XmppEndpoint>? _takeRetryEndpointCandidates(String domain) {
    final retry = _retryEndpointCandidates;
    acceptConnectedEndpoint();
    if (retry == null || retry.domain != domain) return null;
    return retry.endpoints;
  }
}

var _foregroundLoggerConfigured = false;

void _configureLogging() {
  if (_foregroundLoggerConfigured) return;
  _foregroundLoggerConfigured = true;

  SafeLogging.setVerboseXmppTraffic(
    enabled: kDebugMode && !SafeLogging.menuDiagnosticsEnabled,
  );
  SafeLogging.setRawXmppTraffic(
    enabled: kDebugMode && !SafeLogging.menuDiagnosticsEnabled,
  );

  if (SafeLogging.menuDiagnosticsEnabled) {
    Logger.root.level = Level.OFF;
    return;
  }

  if (kDebugMode) {
    Logger.root
      ..level = Level.ALL
      ..onRecord.listen((record) {
        if (!SafeLogging.shouldEmitDebugRecord(record)) {
          return;
        }
        // ignore: avoid_print
        print(SafeLogging.formatDebugRecord(record));
      });
    return;
  }

  Logger.root.level = Level.OFF;
}

void initForegroundService() => FlutterForegroundTask.init(
  androidNotificationOptions: AndroidNotificationOptions(
    channelId: 'foreground_service',
    channelName: 'Foreground Service Notification',
    channelDescription:
        'This notification appears when the foreground service is running.',
    visibility: NotificationVisibility.VISIBILITY_PRIVATE,
    priority: NotificationPriority.LOW,
  ),
  iosNotificationOptions: const IOSNotificationOptions(
    showNotification: true,
    playSound: false,
  ),
  foregroundTaskOptions: ForegroundTaskOptions(
    eventAction: ForegroundTaskEventAction.repeat(
      ForegroundSocket.emailBackgroundFetchInterval.inMilliseconds,
    ),
    autoRunOnBoot: true,
    autoRunOnMyPackageReplaced: true,
    allowWakeLock: true,
    allowWifiLock: true,
  ),
);
