// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:axichat/src/calendar/storage/calendar_hive_adapters.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_manager.dart';
import 'package:axichat/src/calendar/storage/calendar_storage_registry.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/network_availability.dart';
import 'package:axichat/src/common/policy.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/startup/auth_bootstrap.dart';
import 'package:axichat/src/common/startup/android_messaging_runtime.dart';
import 'package:axichat/src/common/startup/first_frame_gate.dart';
import 'package:axichat/src/common/ui/ui.dart' show compactDeviceBreakpoint;
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/storage/app_storage.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Column, Table;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:logging/logging.dart';

import 'src/app.dart';

bool withForeground = false;
final ValueNotifier<bool> foregroundServiceActive = ValueNotifier(false);

Future<void> main(List<String> args) async {
  final WidgetsBinding binding = WidgetsFlutterBinding.ensureInitialized();
  _configureLogging();
  _installProfileErrorLogging();
  firstFrameGate.defer(binding);
  await AndroidMessagingRuntime.instance.initialize();
  await _applyPhoneOrientationPolicy(binding.platformDispatcher.views);
  await NetworkAvailabilityService.instance.start();

  const capability = Capability();
  const policy = Policy();
  final CredentialStore credentialStore = CredentialStore(
    capability: capability,
    policy: policy,
  );
  final Future<bool> credentialStorageAvailabilityFuture = credentialStore
      .verifyAvailability();

  _registerThirdPartyLicenses();

  final NotificationService notificationService = NotificationService();
  final Future<void> notificationInitFuture = notificationService.init();

  final Future<Directory> storageDirectoryFuture = prepareAppStorageDirectory();
  const bool isWeb = kIsWeb;

  final Directory storageDirectory = await storageDirectoryFuture;
  final HydratedStorage baseStorage = await HydratedStorage.build(
    storageDirectory: isWeb
        ? HydratedStorageDirectory.web
        : HydratedStorageDirectory(storageDirectory.path),
  );
  final Future<void> hiveInitFuture = () async {
    final String storagePath = storageDirectory.path;
    if (isWeb) {
      await Hive.initFlutter();
      return;
    }
    Hive.init(storagePath);
  }();
  final CalendarStorageRegistry storageRegistry = CalendarStorageRegistry(
    fallback: baseStorage,
  );
  final CalendarStorageManager storageManager = CalendarStorageManager(
    registry: storageRegistry,
  );
  HydratedBloc.storage = storageRegistry;

  await hiveInitFuture;
  registerCalendarHiveAdapters();
  await storageManager.ensureGuestStorage();

  await notificationInitFuture;

  final logoutBarrierStore = LogoutBarrierStore(baseStorage);
  final AuthBootstrap authBootstrap = await resolveAuthBootstrap(
    credentialStore,
    credentialStorageAvailable: await credentialStorageAvailabilityFuture,
    logoutBarrierStore: logoutBarrierStore,
  );
  if (!isWeb &&
      Platform.isLinux &&
      Platform.environment['AXICHAT_CHECK_KEYRING'] == '1') {
    stdout.writeln(
      'Axichat credential storage available: ${authBootstrap.credentialStorageAvailable}',
    );
  }
  if (!authBootstrap.canAttemptStoredLogin) {
    await AndroidMessagingRuntime.instance.rejectRestore();
  }
  final Widget app = _PhoneOrientationPolicy(
    child: capability.usesPlatformForegroundService
        ? WithForegroundTask(
            child: Material(
              child: Axichat(
                notificationService: notificationService,
                capability: capability,
                storageManager: storageManager,
              ),
            ),
          )
        : Axichat(
            notificationService: notificationService,
            capability: capability,
            storageManager: storageManager,
          ),
  );

  runApp(RepositoryProvider.value(value: authBootstrap, child: app));
  firstFrameGate.allow();
}

class _PhoneOrientationPolicy extends StatefulWidget {
  const _PhoneOrientationPolicy({required this.child});

  final Widget child;

  @override
  State<_PhoneOrientationPolicy> createState() =>
      _PhoneOrientationPolicyState();
}

class _PhoneOrientationPolicyState extends State<_PhoneOrientationPolicy>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AndroidMessagingRuntime.instance.activityAttached.addListener(_apply);
    _apply();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AndroidMessagingRuntime.instance.activityAttached.removeListener(_apply);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    _apply();
  }

  void _apply() {
    unawaited(
      _applyPhoneOrientationPolicy(
        WidgetsBinding.instance.platformDispatcher.views,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

Future<void> _applyPhoneOrientationPolicy(
  Iterable<ui.FlutterView> views,
) async {
  if (kIsWeb || !_supportsPhoneOrientationLock(defaultTargetPlatform)) {
    return;
  }
  if (!AndroidMessagingRuntime.instance.activityAttached.value) return;
  if (kDebugMode) {
    await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    return;
  }
  ui.Display? display;
  for (final view in views) {
    display = view.display;
    break;
  }
  if (display == null) {
    return;
  }
  await SystemChrome.setPreferredOrientations(
    _isPhoneDisplay(display)
        ? const <DeviceOrientation>[DeviceOrientation.portraitUp]
        : const <DeviceOrientation>[],
  );
}

bool _supportsPhoneOrientationLock(TargetPlatform platform) {
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

bool _isPhoneDisplay(ui.Display display) {
  final logicalSize = Size(
    display.size.width / display.devicePixelRatio,
    display.size.height / display.devicePixelRatio,
  );
  return logicalSize.shortestSide < compactDeviceBreakpoint;
}

var _loggerConfigured = false;
var _profileErrorLoggingInstalled = false;

void _configureLogging() {
  if (_loggerConfigured) return;
  _loggerConfigured = true;

  if (SafeLogging.menuDiagnosticsEnabled) {
    Logger.root
      ..level = Level.FINE
      ..onRecord.listen((record) {
        if (record.loggerName == SafeLogging.menuDiagnosticsLoggerName) {
          print(SafeLogging.formatProfileRecord(record));
        }
      });
    return;
  }

  if (kDebugMode) {
    Logger.root
      ..level = Level.ALL
      ..onRecord.listen((record) {
        if (!SafeLogging.shouldEmitDebugRecord(record)) {
          return;
        }
        print(SafeLogging.formatRecord(record));
      });
    return;
  }

  if (kProfileMode) {
    Logger.root
      ..level = Level.ALL
      ..onRecord.listen((record) {
        if (!SafeLogging.shouldEmitProfileRecord(record)) {
          return;
        }
        print(SafeLogging.formatProfileRecord(record));
      });
    return;
  }

  Logger.root.level = Level.OFF;
}

void _installProfileErrorLogging() {
  if (!kProfileMode || _profileErrorLoggingInstalled) {
    return;
  }
  _profileErrorLoggingInstalled = true;
  final log = Logger('ProfileErrors');
  final previousFlutterErrorOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    log.severe(
      'Flutter framework error: ${details.exceptionAsString()}',
      details.exception,
      details.stack,
    );
    if (previousFlutterErrorOnError != null) {
      previousFlutterErrorOnError(details);
      return;
    }
    FlutterError.presentError(details);
  };
  final previousPlatformDispatcherOnError =
      ui.PlatformDispatcher.instance.onError;
  ui.PlatformDispatcher.instance.onError = (error, stackTrace) {
    log.severe('Uncaught platform error: $error', error, stackTrace);
    return previousPlatformDispatcherOnError?.call(error, stackTrace) ?? false;
  };
}

void _registerThirdPartyLicenses() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(
      'assets/licenses/geonames_cc_by.txt',
    );
    yield LicenseEntryWithLineBreaks(['GeoNames (CC BY 4.0)'], text);
  });
  const deltaLicenseAsset = 'assets/licenses/delta_chat_core_mpl.txt';
  const notoColorEmojiLicenseAsset = 'assets/licenses/noto_color_emoji_ofl.txt';
  const interLicenseAsset = 'assets/licenses/inter_ofl.txt';
  const dmSansLicenseAsset = 'assets/licenses/dmsans_ofl.txt';
  const flutterLicenseAsset = 'assets/licenses/flutter_bsd.txt';
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(deltaLicenseAsset);
    yield LicenseEntryWithLineBreaks(['Delta Chat Core (MPL-2.0)'], text);
  });
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(notoColorEmojiLicenseAsset);
    yield LicenseEntryWithLineBreaks(['Noto Color Emoji (OFL-1.1)'], text);
  });
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(interLicenseAsset);
    yield LicenseEntryWithLineBreaks(['Inter (OFL-1.1)'], text);
  });
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(dmSansLicenseAsset);
    yield LicenseEntryWithLineBreaks(['DM Sans (OFL-1.1)'], text);
  });
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(flutterLicenseAsset);
    yield LicenseEntryWithLineBreaks([
      'Flutter BSD-3-Clause (local source adaptations)',
    ], text);
  });
}
