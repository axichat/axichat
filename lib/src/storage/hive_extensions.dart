// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:io';

import 'package:hive_ce/hive.dart';
import 'package:logging/logging.dart';

bool isHiveLockUnavailable(Object error) {
  if (error is FileSystemException) {
    const lockUnavailableErrorCode = 11;
    final OSError? osError = error.osError;
    return osError != null && osError.errorCode == lockUnavailableErrorCode;
  }
  return false;
}

extension HiveInterfaceOpenBoxRetry on HiveInterface {
  Future<Box<T>> openBoxWithRetry<T>(
    String name, {
    HiveCipher? encryptionCipher,
    CompactionStrategy? compactionStrategy,
    Logger? logger,
    String? path,
    int lockRetryAttempts = 10,
    Duration lockRetryDelay = const Duration(milliseconds: 200),
  }) async {
    for (var attempt = 0; attempt < lockRetryAttempts; attempt++) {
      try {
        if (compactionStrategy != null) {
          return await openBox<T>(
            name,
            encryptionCipher: encryptionCipher,
            compactionStrategy: compactionStrategy,
            path: path,
          );
        }
        return await openBox<T>(
          name,
          encryptionCipher: encryptionCipher,
          path: path,
        );
      } catch (error, stackTrace) {
        final bool shouldRetry =
            isHiveLockUnavailable(error) && attempt < lockRetryAttempts - 1;
        if (!shouldRetry) {
          rethrow;
        }
        logger?.warning(
          'Hive box "$name" is locked. Retrying.',
          error,
          stackTrace,
        );
        await Future<void>.delayed(lockRetryDelay);
      }
    }
    const lockRetryFailureMessage = 'Hive lock retry attempts exhausted.';
    throw StateError(lockRetryFailureMessage);
  }
}
