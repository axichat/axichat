// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/startup/android_messaging_runtime.dart';

import 'dart:io';
import 'dart:math';

import 'package:app_settings/app_settings.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart'
    show ReminderRepeat, ScheduledReminder;
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/display_time_zone.dart';
import 'package:axichat/src/common/foreground_notification_snapshot.dart';
import 'package:axichat/src/common/foreground_task_messages.dart';
import 'package:axichat/src/common/notification_privacy.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart'
    hide NotificationVisibility;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: implementation_imports
import 'package:flutter_local_notifications_windows/src/details/notification_to_xml.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:logging/logging.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;

const String _androidIconPath = '@mipmap/ic_launcher';

class _TransferNotification {
  _TransferNotification(this.channelName);
  final String channelName;
  final AsyncQueue queue = AsyncQueue();
  Object? revision;
  bool terminal = false;
  bool displayed = false;
}

enum MessageNotificationChannel {
  chat,
  email;

  String notificationTitle(NotificationStrings strings) {
    return switch (this) {
      MessageNotificationChannel.chat => strings.newMessageTitle,
      MessageNotificationChannel.email => strings.newEmailTitle,
    };
  }
}

enum ReminderSchedulingPermissionRequestResult {
  granted,
  denied,
  unavailable,
  failed,
}

enum NotificationUrgency { normal, timeSensitive }

enum NotificationSchedulingResult { platform, inApp, skipped }

enum NotificationPermissionRequestResult {
  granted,
  denied,
  awaitingNotificationSettings,
  awaitingBatteryOptimizationSettings;

  bool get isGranted => this == NotificationPermissionRequestResult.granted;
}

class PendingNotificationReference {
  const PendingNotificationReference({
    required this.id,
    this.title,
    this.body,
    this.payload,
    this.awaitingSchedulingPermission = false,
    this.platformScheduled = true,
  });

  final int id;
  final String? title;
  final String? body;
  final String? payload;
  final bool awaitingSchedulingPermission;
  final bool platformScheduled;
}

class NotificationStrings {
  const NotificationStrings({
    required this.channelMessages,
    required this.newMessageTitle,
    required this.newEmailTitle,
    required this.openAction,
    required this.appTitle,
    required this.backgroundConnectionDisabledTitle,
    required this.backgroundConnectionDisabledBody,
  });

  const NotificationStrings.empty()
    : channelMessages = '',
      newMessageTitle = '',
      newEmailTitle = '',
      openAction = '',
      appTitle = '',
      backgroundConnectionDisabledTitle = '',
      backgroundConnectionDisabledBody = '';

  final String channelMessages;
  final String newMessageTitle;
  final String newEmailTitle;
  final String openAction;
  final String appTitle;
  final String backgroundConnectionDisabledTitle;
  final String backgroundConnectionDisabledBody;
}

extension ForegroundNotificationStringsFromNotificationStrings
    on NotificationStrings {
  ForegroundNotificationStrings toForegroundNotificationStrings() {
    return ForegroundNotificationStrings(
      channelMessages: channelMessages,
      newMessageTitle: newMessageTitle,
      newEmailTitle: newEmailTitle,
      openAction: openAction,
      appTitle: appTitle,
    );
  }
}

extension NotificationStringsFromL10n on AppLocalizations {
  NotificationStrings toNotificationStrings() {
    return NotificationStrings(
      channelMessages: notificationChannelMessages,
      newMessageTitle: notificationNewMessageTitle,
      newEmailTitle: notificationNewEmailTitle,
      openAction: notificationOpenAction,
      appTitle: appTitle,
      backgroundConnectionDisabledTitle:
          notificationBackgroundConnectionDisabledTitle,
      backgroundConnectionDisabledBody:
          notificationBackgroundConnectionDisabledBody,
    );
  }
}

final class _MessageNotificationEntry {
  const _MessageNotificationEntry({
    required this.senderName,
    required this.senderKey,
    required this.text,
    required this.timestamp,
  });

  final String senderName;
  final String senderKey;
  final String text;
  final DateTime timestamp;
}

@visibleForTesting
({String title, String? body}) resolveMessageNotificationPresentation({
  required NotificationStrings strings,
  required MessageNotificationChannel channel,
  required String conversationTitle,
  required String senderName,
  required bool isGroupConversation,
  required String? sanitizedBody,
  required bool useMessagingStyle,
}) {
  if (sanitizedBody != null) {
    return (
      title: isGroupConversation ? conversationTitle : senderName,
      body: useMessagingStyle
          ? sanitizedBody
          : _resolveMessageNotificationBody(
              sanitizedBody: sanitizedBody,
              senderName: senderName,
              conversationTitle: conversationTitle,
              isGroupConversation: isGroupConversation,
            ),
    );
  }

  return (
    title: _messageNotificationHeadline(
      categoryTitle: channel.notificationTitle(strings),
      label: isGroupConversation ? conversationTitle : senderName,
    ),
    body: isGroupConversation && senderName.trim() != conversationTitle.trim()
        ? senderName
        : null,
  );
}

String _messageNotificationHeadline({
  required String categoryTitle,
  required String label,
}) {
  final normalizedCategory = categoryTitle.trim();
  final normalizedLabel = label.trim();
  if (normalizedCategory.isEmpty) {
    return normalizedLabel;
  }
  if (normalizedLabel.isEmpty) {
    return normalizedCategory;
  }
  return '$normalizedCategory: $normalizedLabel';
}

String _resolveMessageNotificationBody({
  required String sanitizedBody,
  required String senderName,
  required String conversationTitle,
  required bool isGroupConversation,
}) {
  if (isGroupConversation && senderName != conversationTitle) {
    return '$senderName: $sanitizedBody';
  }
  return sanitizedBody;
}

class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const int _messageNotificationHistoryLimit = 8;
  static const String _windowsAppUserModelId = 'Im.Axi.Axichat';
  static const String _windowsTransferGroup = 'axi.transfers';
  static const MethodChannel _windowsNotificationChannel = MethodChannel(
    'im.axi.axichat/notifications',
  );
  static const MethodChannel _androidExportChannel = MethodChannel(
    'im.axi.axichat/exports',
  );
  static const int _firstTransferNotificationId = -0x7fffffff;
  static const int _lastTransferNotificationId = -0x40000000;
  static int _nextTransferId =
      _firstTransferNotificationId +
      Random().nextInt(
        _lastTransferNotificationId - _firstTransferNotificationId + 1,
      );
  final Map<int, _TransferNotification> _transfers = {};

  int beginTransferNotification({
    required String title,
    required String body,
    required String channelName,
  }) {
    final id = _nextTransferId;
    _nextTransferId = id == _lastTransferNotificationId
        ? _firstTransferNotificationId
        : id + 1;
    _transfers[id] = _TransferNotification(channelName);
    updateTransferNotification(id: id, title: title, body: body);
    return id;
  }

  void updateTransferNotification({
    required int id,
    required String title,
    required String body,
    int? completed,
    int? total,
  }) => _queueTransferNotification(
    id: id,
    title: title,
    body: body,
    completed: completed,
    total: total,
  );

  void completeTransferNotification({
    required int id,
    required String title,
    required String filename,
    required String destination,
    String? requestedFilename,
    String? openLabel,
    String? openFallback,
  }) => _queueTransferNotification(
    id: id,
    title: title,
    body: Uri.tryParse(destination)?.scheme == 'content'
        ? filename
        : '$filename\n$destination',
    terminal: true,
    openDocument:
        openLabel != null &&
            openFallback != null &&
            requestedFilename != null &&
            defaultTargetPlatform == TargetPlatform.android &&
            Uri.tryParse(destination)?.scheme == 'content'
        ? (
            location: destination,
            label: openLabel,
            fallback: openFallback,
            requestedFilename: requestedFilename,
          )
        : null,
  );

  void cancelTransferNotification(int id) => _queueTransferNotification(
    id: id,
    title: '',
    body: '',
    terminal: true,
    cancel: true,
  );

  Future<bool> _showAndroidCompletedTransfer({
    required int id,
    required String channelName,
    required String title,
    required String filename,
    required String requestedFilename,
    required String location,
    required String openLabel,
    required String openFallback,
  }) async {
    try {
      return await _androidExportChannel
              .invokeMethod<bool>('showCompletedTransfer', {
                'id': id,
                'channelName': channelName,
                'title': title,
                'filename': filename,
                'requestedFilename': requestedFilename,
                'location': location,
                'openLabel': openLabel,
                'openFallback': openFallback,
              }) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void _queueTransferNotification({
    required int id,
    required String title,
    required String body,
    int? completed,
    int? total,
    bool terminal = false,
    bool cancel = false,
    ({
      String location,
      String label,
      String fallback,
      String requestedFilename,
    })?
    openDocument,
  }) {
    final transfer = _transfers[id];
    if (transfer == null || transfer.terminal) return;
    transfer.terminal = terminal;
    final revision = Object();
    transfer.revision = revision;
    unawaited(
      transfer.queue.run(() async {
        if (!identical(transfer.revision, revision)) return;
        try {
          if (cancel || mute || !await hasNotificationDisplayPermission()) {
            await _clearTransferNotification(id);
            return;
          }
          await _ensureInitialized();
          if (!identical(transfer.revision, revision)) return;
          if (mute) {
            await _clearTransferNotification(id);
            return;
          }
          if (openDocument != null &&
              await _showAndroidCompletedTransfer(
                id: id,
                channelName: transfer.channelName,
                title: title,
                filename: body,
                requestedFilename: openDocument.requestedFilename,
                location: openDocument.location,
                openLabel: openDocument.label,
                openFallback: openDocument.fallback,
              )) {
            return;
          }
          final measured = total != null && total > 0 && completed != null;
          final windows = _plugin
              .resolvePlatformSpecificImplementation<
                FlutterLocalNotificationsWindows
              >();
          final windowsBindings = {'transferStatus': body};
          final windowsProgress = WindowsProgressBar(
            id: 'transfer',
            status: '{transferStatus}',
            value: measured ? (completed / total).clamp(0.0, 1.0) : null,
          );
          final windowsDetails = WindowsNotificationDetails(
            audio: WindowsNotificationAudio.silent(),
            progressBars: terminal ? const [] : [windowsProgress],
            bindings: terminal ? const {} : windowsBindings,
          );
          if (windows != null && !MsixUtils.hasPackageIdentity()) {
            final arguments = <String, Object>{
              'id': id,
              'appUserModelId': _windowsAppUserModelId,
              'group': _windowsTransferGroup,
              'bindings': terminal
                  ? <String, String>{}
                  : {...windowsBindings, ...windowsProgress.data},
            };
            if (transfer.displayed && !terminal) {
              final updated = await _windowsNotificationChannel
                  .invokeMethod<bool>('updateTransfer', arguments);
              if (updated != true) await _clearTransferNotification(id);
            } else {
              arguments['xml'] = notificationToXml(
                title: title,
                body: terminal ? body : null,
                notificationDetails: windowsDetails,
              );
              await _windowsNotificationChannel.invokeMethod<void>(
                'showTransfer',
                arguments,
              );
              transfer.displayed = true;
            }
            return;
          }
          if (windows != null && transfer.displayed && !terminal) {
            final statusResult = await windows.updateBindings(
              id: id,
              bindings: windowsBindings,
            );
            if (statusResult != NotificationUpdateResult.success) {
              await _clearTransferNotification(id);
              return;
            }
            final result = await windows.updateProgressBar(
              notificationId: id,
              progressBar: windowsProgress,
            );
            if (result != NotificationUpdateResult.success) {
              await _clearTransferNotification(id);
            }
            return;
          }
          final displayed = await _showNotification(
            id: id,
            title: title,
            body: windows != null && !terminal ? null : body,
            notificationDetails: NotificationDetails(
              android: AndroidNotificationDetails(
                'axichat.transfers',
                transfer.channelName,
                icon: _androidIconPath,
                importance: Importance.low,
                priority: Priority.low,
                playSound: false,
                enableVibration: false,
                onlyAlertOnce: true,
                ongoing: !terminal,
                autoCancel: terminal,
                showProgress: !terminal,
                indeterminate: !measured,
                maxProgress: 100,
                progress: measured
                    ? (completed * 100 ~/ total).clamp(0, 100)
                    : 0,
                visibility: NotificationVisibility.private,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: terminal,
                presentBanner: terminal,
                presentList: true,
                presentSound: false,
                presentBadge: false,
              ),
              macOS: DarwinNotificationDetails(
                presentAlert: terminal,
                presentBanner: terminal,
                presentList: true,
                presentSound: false,
                presentBadge: false,
              ),
              linux: LinuxNotificationDetails(
                suppressSound: true,
                resident: !terminal,
                timeout: terminal
                    ? const LinuxNotificationTimeout.systemDefault()
                    : const LinuxNotificationTimeout.expiresNever(),
              ),
              windows: windowsDetails,
            ),
          );
          transfer.displayed = displayed;
          if (!displayed) await _clearTransferNotification(id);
        } on PlatformException {
          if (!cancel) await _clearTransferNotification(id);
        } on MissingPluginException {
          if (!cancel) await _clearTransferNotification(id);
        } on DBusMethodResponseException {
          if (!cancel) await _clearTransferNotification(id);
        } on DBusClosedException {
          if (!cancel) await _clearTransferNotification(id);
        } on SocketException {
          if (!cancel) await _clearTransferNotification(id);
        } on Exception catch (error) {
          if (_plugin
                      .resolvePlatformSpecificImplementation<
                        FlutterLocalNotificationsWindows
                      >() ==
                  null ||
              error.toString() !=
                  'Exception: Flutter Local Notifications could not show notification') {
            rethrow;
          }
          if (!cancel) await _clearTransferNotification(id);
        } finally {
          if (terminal) _transfers.remove(id);
        }
      }),
    );
  }

  Future<void> _clearTransferNotification(int id) async {
    if (!_initialized) return;
    try {
      if (_plugin
                  .resolvePlatformSpecificImplementation<
                    FlutterLocalNotificationsWindows
                  >() !=
              null &&
          !MsixUtils.hasPackageIdentity()) {
        await _windowsNotificationChannel.invokeMethod<void>('cancelTransfer', {
          'id': id,
          'appUserModelId': _windowsAppUserModelId,
          'group': _windowsTransferGroup,
        });
        return;
      }
      await _plugin.cancel(id: id);
    } on PlatformException {
    } on MissingPluginException {
    } on DBusMethodResponseException {
    } on DBusClosedException {
    } on SocketException {
    }
  }

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _tzInitialized = false;
  String? _lastTimeZoneName;
  bool _schedulingUnsupported = false;
  bool _launchDetailsUnsupported = false;
  final Map<int, Timer> _inAppTimers = {};
  final Map<int, PendingNotificationReference> _inAppNotificationReferences =
      {};
  Future<void>? _initializationFuture;
  bool _foregroundCheckUnavailable = false;
  final WindowRateLimiter _messageNotificationGlobalLimiter = WindowRateLimiter(
    messageNotificationGlobalRateLimit,
  );
  final KeyedWindowRateLimiter _messageNotificationPerThreadLimiter =
      KeyedWindowRateLimiter(
        limit: messageNotificationPerThreadRateLimit,
        cleanupInterval: messageNotificationRateLimitCleanupInterval,
      );
  final Logger _log = Logger('NotificationService');
  PackageInfo? _packageInfo;
  Future<PackageInfo>? _packageInfoFuture;
  final Map<String, List<_MessageNotificationEntry>>
  _messageNotificationHistoryByThread =
      <String, List<_MessageNotificationEntry>>{};

  NotificationPayloadCodec? _messageAccount;
  final _linuxNotificationOwners = <int, String>{};

  bool mute = false;
  bool backgroundMessageNotificationsEnabled = false;
  bool chatNotificationsMuted = false;
  bool emailNotificationsMuted = false;
  bool notificationPreviewsEnabled = false;
  NotificationStrings? _strings;

  bool get needsPermissions =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  bool get _supportsPlatformScheduling =>
      Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isMacOS ||
      Platform.isWindows;

  bool get remindersRequireApp =>
      _schedulingUnsupported || !_supportsPlatformScheduling;

  bool get requiresRemovalBeforeReplacement => Platform.isWindows;

  Set<ReminderRepeat> get supportedReminderRepeats {
    if (_schedulingUnsupported) return const {};
    if (Platform.isAndroid || Platform.isIOS) {
      return const {ReminderRepeat.daily, ReminderRepeat.weekly};
    }
    if (Platform.isMacOS) return const {ReminderRepeat.weekly};
    return const {};
  }

  AndroidFlutterLocalNotificationsPlugin? get _androidNotificationsPlugin =>
      _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  static const String _unsupportedSchedulingMessage =
      'Scheduled notifications are unavailable on this platform; skipping reminder scheduling.';
  static const String _unsupportedLaunchDetailsMessage =
      'Notification launch details are unavailable on this platform; skipping notification launch handling.';

  NotificationStrings get _l10n =>
      _strings ?? const NotificationStrings.empty();

  void updateLocalizations(NotificationStrings strings) {
    _strings = strings;
  }

  void updateRuntimeSettings({
    required bool backgroundMessageNotificationsEnabled,
    required bool chatNotificationsMuted,
    required bool emailNotificationsMuted,
    required bool notificationPreviewsEnabled,
  }) {
    this.backgroundMessageNotificationsEnabled =
        backgroundMessageNotificationsEnabled;
    this.chatNotificationsMuted = chatNotificationsMuted;
    this.emailNotificationsMuted = emailNotificationsMuted;
    this.notificationPreviewsEnabled = notificationPreviewsEnabled;
  }

  Stream<String?> get notificationTapPayloads => notificationTapPayloadStream;

  String get channel => _l10n.channelMessages;

  String get _genericMessageNotificationTitle => _l10n.newMessageTitle;

  Future<void> init() => _ensureInitialized();

  Future<({String? payload})?> takeAppNotificationLaunch() async {
    await _ensureInitialized();
    if (launchedFromNotification) {
      return (payload: takeLaunchedNotificationPayload());
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _takeNotificationLaunch();
    }
    return null;
  }

  Future<void> _ensureInitialized() {
    if (_initialized) {
      return Future<void>.value();
    }
    return _initializationFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      if (Platform.isAndroid) {
        FlutterForegroundTask.initCommunicationPort();
      }
      ensureNotificationTapPortInitialized();
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings(_androidIconPath);
      const DarwinInitializationSettings initializationSettingsDarwin =
          DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          );
      final LinuxInitializationSettings initializationSettingsLinux =
          LinuxInitializationSettings(defaultActionName: _l10n.openAction);
      final WindowsInitializationSettings initializationSettingsWindows =
          WindowsInitializationSettings(
            appName: _l10n.appTitle,
            appUserModelId: _windowsAppUserModelId,
            guid: '24d51912-a1fd-4f78-a72a-fd3333feb675',
          );

      final InitializationSettings initializationSettings =
          InitializationSettings(
            android: initializationSettingsAndroid,
            iOS: initializationSettingsDarwin,
            macOS: initializationSettingsDarwin,
            linux: initializationSettingsLinux,
            windows: initializationSettingsWindows,
          );

      final initialized = await _plugin.initialize(
        settings: initializationSettings,
        onDidReceiveNotificationResponse: handleNotificationResponse,
        onDidReceiveBackgroundNotificationResponse:
            handleBackgroundNotificationResponse,
      );
      if (Platform.isWindows && initialized == false) {
        throw PlatformException(code: 'notification_initialization_failed');
      }

      await _ensureTimeZones(force: true);

      final launch = await _takeNotificationLaunch();
      if (launch != null) {
        recordNotificationLaunch(launch.payload);
      }

      _initialized = true;
    } finally {
      _initializationFuture = null;
    }
  }

  Future<bool> hasNotificationDisplayPermission() async {
    if (!needsPermissions) return true;

    try {
      if (Platform.isIOS || Platform.isMacOS) {
        await _ensureInitialized();
        final NotificationsEnabledOptions? permissions = Platform.isIOS
            ? await _plugin
                  .resolvePlatformSpecificImplementation<
                    IOSFlutterLocalNotificationsPlugin
                  >()
                  ?.checkPermissions()
            : await _plugin
                  .resolvePlatformSpecificImplementation<
                    MacOSFlutterLocalNotificationsPlugin
                  >()
                  ?.checkPermissions();
        return permissions?.isEnabled == true ||
            permissions?.isProvisionalEnabled == true;
      }
      if (!await Permission.notification.isGranted) {
        return false;
      }
      return true;
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Permission plugin unavailable; disabling notifications.',
        error,
        stackTrace,
      );
      mute = true;
      return false;
    }
  }

  Future<bool> hasAllNotificationPermissions() async {
    if (!await hasNotificationDisplayPermission()) {
      return false;
    }
    if (!Platform.isAndroid) {
      return true;
    }

    try {
      return await Permission.ignoreBatteryOptimizations.isGranted;
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Battery optimization permission plugin unavailable; disabling background messaging notifications.',
        error,
        stackTrace,
      );
      mute = true;
      return false;
    }
  }

  Future<NotificationPermissionRequestResult>
  requestNotificationDisplayPermission({
    bool openSettingsIfRequired = false,
  }) async {
    if (!needsPermissions) {
      return NotificationPermissionRequestResult.granted;
    }

    try {
      if (Platform.isIOS || Platform.isMacOS) {
        if (await hasNotificationDisplayPermission()) {
          return NotificationPermissionRequestResult.granted;
        }
        final bool? granted = Platform.isIOS
            ? await _plugin
                  .resolvePlatformSpecificImplementation<
                    IOSFlutterLocalNotificationsPlugin
                  >()
                  ?.requestPermissions(alert: true, badge: true, sound: true)
            : await _plugin
                  .resolvePlatformSpecificImplementation<
                    MacOSFlutterLocalNotificationsPlugin
                  >()
                  ?.requestPermissions(alert: true, badge: true, sound: true);
        if (granted == true) return NotificationPermissionRequestResult.granted;
        if (openSettingsIfRequired) {
          if (!await openNotificationSettings()) {
            return NotificationPermissionRequestResult.denied;
          }
          return NotificationPermissionRequestResult
              .awaitingNotificationSettings;
        }
        return NotificationPermissionRequestResult.denied;
      }
      final PermissionStatus status = await Permission.notification.status;
      if (status.isGranted) {
        return NotificationPermissionRequestResult.granted;
      }
      if (status.isPermanentlyDenied) {
        if (openSettingsIfRequired) {
          if (!await openNotificationSettings()) {
            return NotificationPermissionRequestResult.denied;
          }
        }
        return NotificationPermissionRequestResult.awaitingNotificationSettings;
      }
      if (status.isRestricted) {
        return NotificationPermissionRequestResult.denied;
      }

      final PermissionStatus requested = await Permission.notification
          .request();
      if (requested.isGranted) {
        return NotificationPermissionRequestResult.granted;
      }
      if (requested.isPermanentlyDenied) {
        if (openSettingsIfRequired) {
          if (!await openNotificationSettings()) {
            return NotificationPermissionRequestResult.denied;
          }
        }
        return NotificationPermissionRequestResult.awaitingNotificationSettings;
      }
      return NotificationPermissionRequestResult.denied;
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Permission plugin unavailable while requesting permissions.',
        error,
        stackTrace,
      );
      mute = true;
      return NotificationPermissionRequestResult.denied;
    }
  }

  Future<NotificationPermissionRequestResult>
  requestAllNotificationPermissions() async {
    final displayPermissionResult = await requestNotificationDisplayPermission(
      openSettingsIfRequired: true,
    );
    if (!displayPermissionResult.isGranted) {
      return displayPermissionResult;
    }

    try {
      if (Platform.isAndroid) {
        await Permission.ignoreBatteryOptimizations.request();
        if (!await _permissionStatusSettled(
          () => Permission.ignoreBatteryOptimizations.isGranted,
        )) {
          await AppSettings.openAppSettings(
            type: AppSettingsType.batteryOptimization,
          );
          if (!await Permission.ignoreBatteryOptimizations.isGranted) {
            return NotificationPermissionRequestResult
                .awaitingBatteryOptimizationSettings;
          }
        }
      }

      return NotificationPermissionRequestResult.granted;
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Permission plugin unavailable while requesting background notification permissions.',
        error,
        stackTrace,
      );
      mute = true;
      return NotificationPermissionRequestResult.denied;
    }
  }

  Future<bool> _permissionStatusSettled(Future<bool> Function() check) async {
    if (await check()) {
      return true;
    }
    const settleDelay = Duration(milliseconds: 250);
    const settleAttempts = 16;
    for (var attempt = 0; attempt < settleAttempts; attempt += 1) {
      await Future<void>.delayed(settleDelay);
      if (await check()) {
        return true;
      }
    }
    return false;
  }

  Future<bool> hasPermissionResolvedFor(
    NotificationPermissionRequestResult result,
  ) async {
    if (!needsPermissions) return true;

    try {
      switch (result) {
        case NotificationPermissionRequestResult.granted:
          return true;
        case NotificationPermissionRequestResult.denied:
          return false;
        case NotificationPermissionRequestResult.awaitingNotificationSettings:
          return await hasNotificationDisplayPermission();
        case NotificationPermissionRequestResult
            .awaitingBatteryOptimizationSettings:
          if (!Platform.isAndroid) return true;
          return await Permission.ignoreBatteryOptimizations.isGranted;
      }
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Permission plugin unavailable while checking requested permission.',
        error,
        stackTrace,
      );
      mute = true;
      return false;
    }
  }

  Future<bool> openNotificationSettings() async {
    try {
      await AppSettings.openAppSettings(type: AppSettingsType.notification);
      return true;
    } on MissingPluginException catch (error, stackTrace) {
      _log.fine(
        'App settings plugin unavailable while opening notification settings.',
        error,
        stackTrace,
      );
      return false;
    } on PlatformException catch (error, stackTrace) {
      _log.fine('Failed to open notification settings.', error, stackTrace);
      return false;
    }
  }

  Future<NotificationPermissionRequestResult>
  requestReminderPermissions() async {
    final display = await requestNotificationDisplayPermission(
      openSettingsIfRequired: true,
    );
    if (!await hasPermissionResolvedFor(display)) return display;
    if (await hasReminderSchedulingPermission()) {
      return NotificationPermissionRequestResult.granted;
    }
    await requestReminderSchedulingPermission(openSettingsFallback: true);
    return await hasReminderSchedulingPermission()
        ? NotificationPermissionRequestResult.granted
        : NotificationPermissionRequestResult.denied;
  }

  Future<bool> hasReminderSchedulingPermission() async {
    if (!Platform.isAndroid) {
      return true;
    }
    try {
      return await Permission.scheduleExactAlarm.isGranted;
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Exact alarm permission plugin unavailable; reminder scheduling may be degraded.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<ReminderSchedulingPermissionRequestResult>
  requestReminderSchedulingPermission({
    bool openSettingsFallback = false,
  }) async {
    if (!Platform.isAndroid) {
      return ReminderSchedulingPermissionRequestResult.granted;
    }
    try {
      if (await Permission.scheduleExactAlarm.isGranted) {
        return ReminderSchedulingPermissionRequestResult.granted;
      }

      final granted = await _androidNotificationsPlugin
          ?.requestExactAlarmsPermission();
      if (granted == true || await Permission.scheduleExactAlarm.isGranted) {
        return ReminderSchedulingPermissionRequestResult.granted;
      }

      if (!openSettingsFallback) {
        return ReminderSchedulingPermissionRequestResult.denied;
      }

      await AppSettings.openAppSettings(
        type: AppSettingsType.alarm,
        asAnotherTask: true,
      );
      return await Permission.scheduleExactAlarm.isGranted
          ? ReminderSchedulingPermissionRequestResult.granted
          : ReminderSchedulingPermissionRequestResult.denied;
    } on PlatformException catch (error, stackTrace) {
      _log.warning(
        'Exact alarm permission request failed; reminder scheduling may be degraded.',
        error,
        stackTrace,
      );
      return await Permission.scheduleExactAlarm.isGranted
          ? ReminderSchedulingPermissionRequestResult.granted
          : ReminderSchedulingPermissionRequestResult.failed;
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Exact alarm permission plugin unavailable while requesting reminder scheduling permission.',
        error,
        stackTrace,
      );
      return ReminderSchedulingPermissionRequestResult.unavailable;
    }
  }

  Future<void> sendNotification({
    required String title,
    String? body,
    List<FutureOr<bool>> extraConditions = const [],
    bool allowForeground = false,
    String? payload,
  }) async {
    if (mute) return;
    if (!await hasNotificationDisplayPermission()) return;
    final bool appInForeground = await _isAppOnForeground();
    if (!allowForeground && appInForeground) {
      return;
    }
    for (final condition in extraConditions) {
      if (!await condition) return;
    }

    await _ensureInitialized();
    final notificationDetails = await _notificationDetails();
    final String? sanitizedBody = sanitizeNotificationPreview(body);

    await _showNotification(
      id: reserveForegroundNotificationId(
        Random(DateTime.now().millisecondsSinceEpoch).nextInt(10000),
      ),
      title: title,
      body: sanitizedBody,
      notificationDetails: notificationDetails,
      payload: payload,
    );
  }

  void activateMessageAccount(String accountJid) {
    final account = NotificationPayloadCodec.forAccount(accountJid);
    if (account == null) throw ArgumentError('Missing notification owner.');
    if (_messageAccount?.token == account.token) return;
    _resetMessageSession();
    _messageAccount = account;
  }

  void _resetMessageSession() {
    _messageAccount = null;
    _messageNotificationHistoryByThread.clear();
    _messageNotificationPerThreadLimiter.reset();
    _messageNotificationGlobalLimiter.reset();
  }

  Future<void> dismissAccountNotifications(String accountJid) async {
    final account = NotificationPayloadCodec.forAccount(accountJid);
    if (account == null) throw ArgumentError('Missing notification owner.');
    if (_messageAccount?.token == account.token) _resetMessageSession();
    final ids = <int>{};
    if (Platform.isLinux) {
      for (final entry in _linuxNotificationOwners.entries) {
        if (entry.value == account.token) ids.add(entry.key);
      }
    } else if (Platform.isWindows) {
      await _ensureInitialized();
      for (final toast in await _windowsNotifications('activeNotifications')) {
        if (_ownedBy(account, toast.payload)) ids.add(toast.id);
      }
    } else if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      await _ensureInitialized();
      for (final notification in await _plugin.getActiveNotifications()) {
        final id = notification.id;
        if (id == null || id == foregroundServiceNotificationId) continue;
        if (notification.groupKey == account.messageGroup ||
            _ownedBy(account, notification.payload)) {
          ids.add(id);
        }
      }
    }
    await Future.wait(ids.map(cancelNotification));
  }

  bool _ownedBy(NotificationPayloadCodec account, String? payload) {
    return account.owns(payload) ||
        ScheduledReminder.payloadHasSourcePrefix(payload, '${account.token}:');
  }

  Future<void> sendMessageNotification({
    required String title,
    String? body,
    String? senderName,
    String? senderKey,
    String? conversationTitle,
    DateTime? sentAt,
    bool isGroupConversation = false,
    List<FutureOr<bool>> extraConditions = const [],
    bool allowForeground = false,
    required String threadKey,
    bool? showPreviewOverride,
    MessageNotificationChannel channel = MessageNotificationChannel.chat,
    bool ignoreChannelMute = false,
    required bool Function() isCurrent,
  }) async {
    final account = _messageAccount;
    if (account == null || !account.isChatPayload(threadKey) || !isCurrent()) {
      return;
    }
    if (mute || (!ignoreChannelMute && _isChannelMuted(channel))) return;
    if (!backgroundMessageNotificationsEnabled) return;
    if (!await hasNotificationDisplayPermission()) return;
    if (!identical(account, _messageAccount) || !isCurrent()) return;
    final bool appInForeground = await _isAppOnForeground();
    if (!allowForeground && appInForeground) {
      return;
    }
    for (final condition in extraConditions) {
      if (!await condition) return;
    }

    if (!identical(account, _messageAccount) || !isCurrent()) return;
    await _ensureInitialized();
    final packageInfo = await _resolvePackageInfo();
    if (!identical(account, _messageAccount) || !isCurrent()) return;
    if (!_allowMessageNotification(threadKey)) {
      return;
    }

    final showPreview = resolveNotificationPreviewEnabled(
      platform: defaultTargetPlatform,
      globalPreviewsEnabled: notificationPreviewsEnabled,
      previewOverride: showPreviewOverride,
    );
    final resolvedConversationTitle = _resolveMessageNotificationLabel(
      conversationTitle,
      fallback: title,
    );
    final resolvedSenderName = notificationSenderLabel(
      name: _resolveMessageNotificationLabel(senderName, fallback: title),
      sender: senderKey,
      isEmail: channel == MessageNotificationChannel.email,
      isGroupConversation: isGroupConversation,
    );
    final resolvedSenderKey = _resolveMessageNotificationSenderKey(
      senderKey,
      fallback: resolvedSenderName,
    );
    final notificationDetails = _messageNotificationDetails(
      packageInfo: packageInfo,
      groupKey: account.messageGroup,
      showPreview: showPreview,
      conversationTitle: isGroupConversation
          ? resolvedConversationTitle
          : resolvedSenderName,
      isGroupConversation: isGroupConversation,
      messages: _buildMessageNotificationHistory(
        threadKey: threadKey,
        showPreview: showPreview,
        senderName: resolvedSenderName,
        senderKey: resolvedSenderKey,
        body: body,
        sentAt: sentAt,
      ),
    );
    final notificationId = foregroundNotificationStableId(threadKey);
    final String? sanitizedBody = showPreview
        ? sanitizeNotificationPreview(body)
        : null;
    final bool useMessagingStyle =
        Platform.isAndroid && showPreview && sanitizedBody != null;
    final presentation = resolveMessageNotificationPresentation(
      strings: _l10n,
      channel: channel,
      conversationTitle: resolvedConversationTitle,
      senderName: resolvedSenderName,
      isGroupConversation: isGroupConversation,
      sanitizedBody: sanitizedBody,
      useMessagingStyle: useMessagingStyle,
    );

    if (!identical(account, _messageAccount) || !isCurrent()) return;
    await _showNotification(
      id: notificationId,
      title: presentation.title,
      body: presentation.body,
      notificationDetails: notificationDetails,
      payload: threadKey,
    );
  }

  bool _isChannelMuted(MessageNotificationChannel channel) {
    return switch (channel) {
      MessageNotificationChannel.chat => chatNotificationsMuted,
      MessageNotificationChannel.email => emailNotificationsMuted,
    };
  }

  Future<void> dismissMessageNotification({required String threadKey}) async {
    if (_messageAccount?.isChatPayload(threadKey) != true) return;
    _messageNotificationHistoryByThread.remove(threadKey);
    try {
      await cancelNotification(foregroundNotificationStableId(threadKey));
    } on PlatformException catch (error, stackTrace) {
      _log.warning(
        'Unable to dismiss message notification.',
        error,
        stackTrace,
      );
    } on MissingPluginException {
    } on DBusMethodResponseException {
    } on DBusClosedException {
    } on SocketException {
    }
  }

  Future<bool> _isAppOnForeground() async {
    if (!Platform.isAndroid) {
      return false;
    }
    try {
      return await FlutterForegroundTask.isAppOnForeground;
    } on MissingPluginException catch (error, stackTrace) {
      if (!_foregroundCheckUnavailable) {
        _log.warning(
          'Foreground task plugin unavailable; assuming app is backgrounded.',
          error,
          stackTrace,
        );
        _foregroundCheckUnavailable = true;
      }
      return false;
    }
  }

  Future<void> sendBackgroundConnectionDisabledNotification() async {
    await sendNotification(
      title: _l10n.backgroundConnectionDisabledTitle,
      body: _l10n.backgroundConnectionDisabledBody,
      allowForeground: true,
    );
  }

  Future<NotificationSchedulingResult> scheduleNotification({
    required int id,
    required DateTime scheduledAt,
    required String title,
    String? body,
    String? payload,
    NotificationUrgency urgency = NotificationUrgency.normal,
    required bool exact,
    required bool preservePlatformSchedule,
    ReminderRepeat? repeat,
    String? groupKey,
  }) async {
    if (mute) return NotificationSchedulingResult.skipped;
    NotificationSchedulingResult inApp() {
      if (preservePlatformSchedule) return NotificationSchedulingResult.skipped;
      _scheduleInAppTimer(
        id: id,
        groupKey: groupKey,
        scheduledAt: scheduledAt,
        title: title,
        body: body,
        payload: payload,
        urgency: urgency,
        awaitingSchedulingPermission: !exact,
      );
      return NotificationSchedulingResult.inApp;
    }

    if (!exact || remindersRequireApp) return inApp();
    final notificationDetails = await _notificationDetails(
      urgency: urgency,
      groupKey: groupKey,
    );
    if (repeat != null && scheduledAt is! tz.TZDateTime) {
      throw ArgumentError('A repeating alert requires its calendar time zone.');
    }
    final scheduled = repeat == null
        ? tz.TZDateTime.from(scheduledAt, tz.UTC)
        : scheduledAt as tz.TZDateTime;

    if (repeat == null && !scheduled.isAfter(DateTime.now())) {
      return NotificationSchedulingResult.skipped;
    }
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: scheduled,
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: title,
        body: body,
        payload: payload,
        matchDateTimeComponents: switch (repeat) {
          ReminderRepeat.daily => DateTimeComponents.time,
          ReminderRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
          null => null,
        },
      );
      _cancelInAppTimer(id);
      return NotificationSchedulingResult.platform;
    } on UnimplementedError catch (error, stackTrace) {
      _markSchedulingUnsupported(error: error, stackTrace: stackTrace);
      return inApp();
    }
  }

  Future<void> cancelNotification(int id) async {
    _cancelInAppTimer(id);
    await _ensureInitialized();
    if (Platform.isAndroid && id == foregroundServiceNotificationId) {
      await AndroidMessagingRuntime.channel.invokeMethod<void>(
        'cancelReservedReminder',
      );
      return;
    }
    if (Platform.isWindows) {
      await _windowsNotificationChannel.invokeMethod<void>(
        'cancelNotification',
        {..._windowsIdentity, 'id': id},
      );
      return;
    }
    if (Platform.isLinux) _linuxNotificationOwners.remove(id);
    await _plugin.cancel(id: id);
  }

  Map<String, String> get _windowsIdentity => {
    if (!MsixUtils.hasPackageIdentity())
      'appUserModelId': _windowsAppUserModelId,
  };

  Future<List<PendingNotificationRequest>> _windowsNotifications(
    String method,
  ) async {
    final rows = await _windowsNotificationChannel.invokeListMethod<Object?>(
      method,
      _windowsIdentity,
    );
    return [
      for (final row in rows ?? const [])
        if (row case [
          final String tag,
          final String title,
          final String body,
          final String payload,
        ])
          if (int.tryParse(tag) case final id?)
            PendingNotificationRequest(
              id,
              title,
              body.isEmpty ? null : body,
              payload,
            ),
    ];
  }

  Future<List<PendingNotificationReference>>
  pendingNotificationRequests() async {
    await _ensureInitialized();
    if (!_supportsPlatformScheduling) {
      return List.unmodifiable(_inAppNotificationReferences.values);
    }
    try {
      final requests = Platform.isWindows
          ? await _windowsNotifications('pendingNotifications')
          : await _plugin.pendingNotificationRequests();
      final pending = <int, PendingNotificationReference>{};
      for (final request in requests) {
        final duplicate = pending.containsKey(request.id);
        pending[request.id] = PendingNotificationReference(
          id: request.id,
          title: duplicate ? null : request.title,
          body: request.body == '' ? null : request.body,
          payload: request.payload,
        );
      }
      pending.addAll(_inAppNotificationReferences);
      return List<PendingNotificationReference>.unmodifiable(pending.values);
    } on UnimplementedError catch (error, stackTrace) {
      _log.warning(
        'Pending notification requests are unavailable on this platform.',
        error,
        stackTrace,
      );
      return List<PendingNotificationReference>.unmodifiable(
        _inAppNotificationReferences.values,
      );
    } on MissingPluginException catch (error, stackTrace) {
      _log.warning(
        'Pending notification requests plugin unavailable.',
        error,
        stackTrace,
      );
      return List<PendingNotificationReference>.unmodifiable(
        _inAppNotificationReferences.values,
      );
    }
  }

  Future<void> refreshTimeZone() => _ensureTimeZones(force: true);

  void _markSchedulingUnsupported({Object? error, StackTrace? stackTrace}) {
    if (_schedulingUnsupported) {
      return;
    }
    _schedulingUnsupported = true;
    _log.warning(_unsupportedSchedulingMessage, error, stackTrace);
  }

  Future<({String? payload})?> _takeNotificationLaunch() async {
    if (_launchDetailsUnsupported) {
      return null;
    }
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final launch = await AndroidMessagingRuntime.channel
            .invokeMapMethod<String, Object?>('takeNotificationLaunch');
        return launch == null ? null : (payload: launch['payload'] as String?);
      }
      final details = await _plugin.getNotificationAppLaunchDetails();
      return details?.didNotificationLaunchApp == true
          ? (payload: details?.notificationResponse?.payload)
          : null;
    } on UnimplementedError catch (error, stackTrace) {
      _markLaunchDetailsUnsupported(error: error, stackTrace: stackTrace);
      return null;
    }
  }

  void _markLaunchDetailsUnsupported({Object? error, StackTrace? stackTrace}) {
    if (_launchDetailsUnsupported) {
      return;
    }
    _launchDetailsUnsupported = true;
    _log.warning(_unsupportedLaunchDetailsMessage, error, stackTrace);
  }

  void _scheduleInAppTimer({
    required int id,
    required String? groupKey,
    required DateTime scheduledAt,
    required String title,
    required bool awaitingSchedulingPermission,
    String? body,
    String? payload,
    NotificationUrgency urgency = NotificationUrgency.normal,
  }) {
    _cancelInAppTimer(id);
    final delay = scheduledAt.difference(DateTime.now());
    if (delay <= Duration.zero) return;
    final request = PendingNotificationReference(
      id: id,
      title: title,
      body: body,
      payload: payload,
      awaitingSchedulingPermission: awaitingSchedulingPermission,
      platformScheduled: false,
    );
    _inAppNotificationReferences[id] = request;
    _inAppTimers[id] = Timer(delay, () async {
      final notificationDetails = await _notificationDetails(
        urgency: urgency,
        groupKey: groupKey,
      );
      if (!identical(_inAppNotificationReferences[id], request)) return;
      _cancelInAppTimer(id);
      await _showNotification(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
    });
  }

  void cancelInAppReminders(bool Function(String? payload) matches) {
    for (final entry in _inAppNotificationReferences.values.toList()) {
      if (matches(entry.payload)) _cancelInAppTimer(entry.id);
    }
  }

  void _cancelInAppTimer(int id) {
    _inAppTimers.remove(id)?.cancel();
    _inAppNotificationReferences.remove(id);
  }

  Future<void> _ensureTimeZones({bool force = false}) async {
    ensureTimeZonesInitialized();

    String? timeZoneName;
    try {
      timeZoneName = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {
      timeZoneName = null;
    }

    final String resolved = timeZoneName ?? 'UTC';
    if (_tzInitialized && !force && _lastTimeZoneName == resolved) {
      return;
    }

    try {
      tz.setLocalLocation(tz.getLocation(resolved));
      _lastTimeZoneName = resolved;
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
      _lastTimeZoneName = 'UTC';
    }

    _tzInitialized = true;
  }

  Future<NotificationDetails> _notificationDetails({
    String? groupKey,
    NotificationUrgency urgency = NotificationUrgency.normal,
  }) async {
    await _ensureInitialized();
    final packageInfo = await _resolvePackageInfo();

    final androidDetails = AndroidNotificationDetails(
      channel,
      channel,
      groupKey: groupKey ?? '${packageInfo.packageName}.MESSAGES',
      importance: Importance.max,
      priority: urgency == NotificationUrgency.timeSensitive
          ? Priority.max
          : Priority.high,
      icon: _androidIconPath,
      visibility: NotificationVisibility.private,
    );
    const windowsDetails = WindowsNotificationDetails();
    const linuxDetails = LinuxNotificationDetails();
    const darwinDetails = DarwinNotificationDetails();

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      windows: windowsDetails,
      linux: linuxDetails,
    );
  }

  NotificationDetails _messageNotificationDetails({
    required PackageInfo packageInfo,
    required String groupKey,
    required bool showPreview,
    required String conversationTitle,
    required bool isGroupConversation,
    required List<Message>? messages,
  }) {
    final styleInformation =
        Platform.isAndroid &&
            showPreview &&
            messages != null &&
            messages.isNotEmpty
        ? MessagingStyleInformation(
            Person(
              name: _l10n.appTitle,
              key: '${packageInfo.packageName}.self',
            ),
            conversationTitle: conversationTitle,
            groupConversation: isGroupConversation,
            messages: messages,
          )
        : null;

    final androidDetails = AndroidNotificationDetails(
      channel,
      channel,
      groupKey: groupKey,
      importance: Importance.max,
      priority: Priority.high,
      icon: _androidIconPath,
      category: AndroidNotificationCategory.message,
      styleInformation: styleInformation,
      visibility: showPreview
          ? NotificationVisibility.public
          : NotificationVisibility.private,
    );
    const windowsDetails = WindowsNotificationDetails();
    const linuxDetails = LinuxNotificationDetails();
    const darwinDetails = DarwinNotificationDetails();

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      windows: windowsDetails,
      linux: linuxDetails,
    );
  }

  Future<bool> _showNotification({
    required int id,
    required String title,
    String? body,
    required NotificationDetails notificationDetails,
    String? payload,
  }) async {
    final account = _messageAccount;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
      if (account != null && _ownedBy(account, payload)) {
        if (!identical(account, _messageAccount)) {
          await cancelNotification(id);
          return false;
        }
        if (Platform.isLinux) _linuxNotificationOwners[id] = account.token;
      }
      return true;
    } on Exception catch (error, stackTrace) {
      if (Platform.isLinux) {
        _log.warning('Failed to show Linux notification.', error, stackTrace);
        return false;
      }
      rethrow;
    }
  }

  bool _allowMessageNotification(String? threadKey) {
    final normalized = threadKey?.trim();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (normalized != null && normalized.isNotEmpty) {
      final threadAllowed = _messageNotificationPerThreadLimiter.allowEvent(
        normalized,
        nowMs: nowMs,
      );
      if (!threadAllowed) {
        return false;
      }
    }
    return _messageNotificationGlobalLimiter.allowEvent(nowMs: nowMs);
  }

  String _sanitizeMessageNotificationTitle(String title) {
    final normalized = title.trim();
    if (normalized.isEmpty) return _genericMessageNotificationTitle;
    final label = addressDisplayLabel(normalized)?.trim();
    if (label?.isNotEmpty == true) {
      return label!;
    }
    final safeAddress = displaySafeAddress(normalized)?.trim();
    if (safeAddress?.isNotEmpty == true) {
      return safeAddress!;
    }
    return normalized;
  }

  String _resolveMessageNotificationLabel(
    String? value, {
    required String fallback,
  }) {
    final normalized = value?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      return _sanitizeMessageNotificationTitle(normalized);
    }
    return _sanitizeMessageNotificationTitle(fallback);
  }

  String _resolveMessageNotificationSenderKey(
    String? value, {
    required String fallback,
  }) {
    final normalized = value?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      return normalized;
    }
    return fallback.toLowerCase();
  }

  List<Message>? _buildMessageNotificationHistory({
    required String? threadKey,
    required bool showPreview,
    required String senderName,
    required String senderKey,
    required String? body,
    required DateTime? sentAt,
  }) {
    if (!showPreview) {
      return null;
    }
    final sanitizedBody = sanitizeNotificationPreview(body);
    if (sanitizedBody == null) {
      return null;
    }
    final entry = _MessageNotificationEntry(
      senderName: senderName,
      senderKey: senderKey,
      text: sanitizedBody,
      timestamp: sentAt ?? DateTime.now(),
    );
    final normalizedThreadKey = threadKey?.trim();
    if (normalizedThreadKey == null || normalizedThreadKey.isEmpty) {
      return <Message>[entry._toAndroidMessage()];
    }
    final history = _messageNotificationHistoryByThread.putIfAbsent(
      normalizedThreadKey,
      () => <_MessageNotificationEntry>[],
    )..add(entry);
    final overflow = history.length - _messageNotificationHistoryLimit;
    if (overflow > 0) {
      history.removeRange(0, overflow);
    }
    return history
        .map((item) => item._toAndroidMessage())
        .toList(growable: false);
  }

  Future<PackageInfo> _resolvePackageInfo() async {
    final cached = _packageInfo;
    if (cached != null) {
      return cached;
    }
    final inflight = _packageInfoFuture;
    if (inflight != null) {
      return inflight;
    }
    final future = PackageInfo.fromPlatform();
    _packageInfoFuture = future;
    try {
      final resolved = await future;
      _packageInfo = resolved;
      _packageInfoFuture = null;
      return resolved;
    } on Exception catch (error, stackTrace) {
      _packageInfoFuture = null;
      _log.warning('Failed to resolve package info.', error, stackTrace);
      rethrow;
    }
  }
}

extension on _MessageNotificationEntry {
  Message _toAndroidMessage() =>
      Message(text, timestamp, Person(name: senderName, key: senderKey));
}
