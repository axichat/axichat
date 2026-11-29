// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

final class AndroidMessagingRuntime {
  AndroidMessagingRuntime._();

  static final instance = AndroidMessagingRuntime._();
  static const channel = MethodChannel('im.axi.axichat/messaging_runtime');
  final clockRevision = ValueNotifier<int>(0);
  final activityAttached = ValueNotifier<bool>(true);
  final workerGeneration = ValueNotifier<String?>(null);
  String? _generation;
  bool _backgroundLaunch = false;
  String? restoringText;
  String? _cancellationReason;
  Future<bool> Function()? onShutdownRequested;
  Future<void> Function()? onShutdownCommitted;

  bool get isRetainedEngine => _generation != null;
  bool get requiresBackgroundAuthorization =>
      _backgroundLaunch && !activityAttached.value;

  void ensureRestoreCurrent() {
    if (_cancellationReason != null && !activityAttached.value) {
      throw const BackgroundRestoreCancelled();
    }
  }

  Future<void> initialize() async {
    if (kIsWeb || !Platform.isAndroid) return;
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'clockChanged':
          clockRevision.value++;
        case 'activity':
          activityAttached.value = call.arguments as bool;
          if (activityAttached.value) _cancellationReason = null;
        case 'worker':
          workerGeneration.value = call.arguments as String?;
        case 'cancelRestore':
          _cancellationReason = call.arguments as String;
        case 'shutdown':
          return await onShutdownRequested?.call() ?? false;
        case 'dispose':
          final dispose = onShutdownCommitted;
          if (dispose == null) return false;
          await dispose();
          return true;
      }
      return null;
    });
    final snapshot = await channel.invokeMapMethod<String, Object?>('snapshot');
    if (snapshot == null || snapshot['generation'] is! String) {
      throw StateError(
        'Android messaging host did not provide an engine generation.',
      );
    }
    _generation = snapshot['generation'] as String;
    _backgroundLaunch = snapshot['backgroundLaunch'] == true;
    activityAttached.value = snapshot['activityAttached'] == true;
    workerGeneration.value = snapshot['workerGeneration'] as String?;
    restoringText = snapshot['restoringText'] as String?;
  }

  Future<void> localSessionRestored() async {
    ensureRestoreCurrent();
    if (_generation == null) return;
    await channel.invokeMethod<void>('restored', {'generation': _generation});
  }

  Future<void> rejectRestore() async {
    if (_generation == null || activityAttached.value) return;
    await channel.invokeMethod<void>('rejectRestore', {
      'generation': _generation,
    });
  }

  Future<void> appReady() async {
    if (_generation == null) return;
    await channel.invokeMethod<void>('appReady');
  }

  Future<void> updateStatus(String text) async {
    final worker = workerGeneration.value;
    if (_generation == null || worker == null) return;
    await channel.invokeMethod<void>('status', {
      'generation': _generation,
      'workerGeneration': worker,
      'text': text,
    });
  }
}

final class BackgroundRestoreCancelled implements Exception {
  const BackgroundRestoreCancelled();
}
