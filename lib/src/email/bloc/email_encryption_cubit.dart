// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';
import 'dart:typed_data';

import 'package:async/async.dart';
import 'package:axichat/src/common/export_file_saver.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, listEquals;
import 'package:flutter/services.dart'
    show PlatformException, MissingPluginException;

part 'email_encryption_state.dart';

class EmailEncryptionCubit extends Cubit<EmailEncryptionState> {
  EmailEncryptionCubit({required EmailService emailService})
    : _emailService = emailService,
      super(const EmailEncryptionIdle());

  final EmailService _emailService;
  CancelableOperation<EmailEncryptionState>? _operation;

  Future<void> _run(Future<EmailEncryptionState> Function() action) async {
    final operation = CancelableOperation.fromFuture(action());
    _operation = operation;
    try {
      final result = await operation.valueOrCancellation();
      if (result != null) emit(result);
    } on EmailEncryptionKeyException catch (error) {
      emit(EmailEncryptionFailure(_failureReasonFor(error)));
    } finally {
      if (_operation == operation) _operation = null;
    }
  }

  @override
  Future<void> close() async {
    await _operation?.cancel();
    return super.close();
  }

  Future<EmailEncryptionIdle> _idle() async => EmailEncryptionIdle(
    account: await _emailService.activeEncryptionAccountInfo(),
  );

  Future<void> refreshActiveAccount() async {
    if (_operation != null) return;
    await _run(_idle);
  }

  Future<void> _runImport(
    Future<EmailEncryptionState> Function() action,
  ) async {
    emit(const EmailEncryptionImportRunning());
    await _run(action);
    if (state case EmailEncryptionFailure(
      reason: EmailEncryptionFailureReason.importFailed ||
          EmailEncryptionFailureReason.noActiveAccount,
    )) {
      await refreshActiveAccount();
    }
  }

  Future<void> importPrivateKey(
    File file,
    EmailEncryptionAccountInfo account,
  ) async {
    if (_operation != null) return;
    await _runImport(() async {
      final metadata = await _emailService.inspectEmailEncryptionPrivateKey(
        file,
        expectedAccount: account,
      );
      if (metadata.requiresIdentityConfirmation) {
        return EmailEncryptionSelfKeyConfirmationRequired(
          path: file.path,
          metadata: metadata,
          account: account,
        );
      }
      return _import(file.path, metadata, account);
    });
  }

  Future<void> confirmPrivateKeyImport({String? passphrase}) async {
    if (_operation != null) return;
    final pending = state;
    if (pending is! EmailEncryptionPendingImport) return;
    await _runImport(
      () => _import(
        pending.path,
        pending.metadata,
        pending.account,
        passphrase: passphrase,
      ),
    );
  }

  Future<EmailEncryptionState> _import(
    String path,
    EmailOpenPgpKeyMetadata metadata,
    EmailEncryptionAccountInfo account, {
    String? passphrase,
  }) async {
    if (metadata.isProtected && passphrase == null) {
      return EmailEncryptionPassphraseRequired(
        path: path,
        metadata: metadata,
        account: account,
      );
    }
    try {
      final imported = await _emailService.importEmailEncryptionPrivateKey(
        File(path),
        expectedAccount: account,
        expectedFingerprint: metadata.fingerprint,
        allowIdentityMismatch: metadata.requiresIdentityConfirmation,
        passphrase: passphrase ?? '',
      );
      return EmailEncryptionActivationReady(imported.normalizedAddress);
    } on EmailEncryptionUnlockFailedException {
      return EmailEncryptionPassphraseRequired(
        path: path,
        metadata: metadata,
        account: account,
        retry: true,
      );
    }
  }

  Future<void> cancelPrivateKeyImport() => refreshActiveAccount();

  Future<void> activateExistingKey(EmailEncryptionAccountInfo expected) async {
    if (_operation != null) return;
    await _run(() async {
      final account = await _emailService.activeEncryptionAccountInfo();
      if (account == null ||
          account.deltaAccountId != expected.deltaAccountId ||
          account.normalizedAddress != expected.normalizedAddress) {
        return const EmailEncryptionFailure(
          EmailEncryptionFailureReason.noActiveAccount,
        );
      }
      if (!account.hasSelfKey) {
        return const EmailEncryptionFailure(
          EmailEncryptionFailureReason.noPrivateKeyFound,
        );
      }
      return EmailEncryptionActivationReady(account.normalizedAddress);
    });
  }

  Future<void> exportPrivateKey({
    required EmailEncryptionAccountInfo account,
    required String passphrase,
    required Future<bool> Function(Uint8List) save,
  }) async {
    if (_operation != null) return;
    emit(const EmailEncryptionExportRunning());
    await _run(() async {
      final bytes = await _emailService.exportEmailEncryptionPrivateKey(
        expectedAccount: account,
        passphrase: passphrase,
      );
      try {
        if (!await save(bytes)) return await _idle();
        final current = await _emailService.activeEncryptionAccountInfo();
        if (current == null ||
            current.deltaAccountId != account.deltaAccountId ||
            current.normalizedAddress != account.normalizedAddress ||
            !current.hasSelfKey) {
          return const EmailEncryptionFailure(
            EmailEncryptionFailureReason.noActiveAccount,
          );
        }
        if (account.hasSelfKey) return EmailEncryptionIdle(account: current);
        return EmailEncryptionActivationReady(current.normalizedAddress);
      } on ExportCancelledException {
        return _idle();
      } on FileSystemException {
        return const EmailEncryptionFailure(
          EmailEncryptionFailureReason.saveFailed,
        );
      } on PlatformException {
        return const EmailEncryptionFailure(
          EmailEncryptionFailureReason.saveFailed,
        );
      } on MissingPluginException {
        return const EmailEncryptionFailure(
          EmailEncryptionFailureReason.saveFailed,
        );
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
    });
  }

  Future<void> saveProtectedKey(
    String path,
    Uint8List bytes, {
    required Future<bool> Function(String path) confirmOverwrite,
  }) async {
    Future<void> verify(File file) async {
      if (await file.length() != bytes.length ||
          !listEquals(bytes, await file.readAsBytes())) {
        throw const FileSystemException('Incomplete key backup');
      }
    }

    Future<void> write(File file) async {
      await file.writeAsBytes(bytes, flush: true);
      await verify(file);
    }

    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final destination = await ExportDestination.select(
        filename: File(path).uri.pathSegments.last,
        platform: TargetPlatform.macOS,
        pickExportPath: (_) async => path,
      );
      if (destination == null) throw const ExportCancelledException();
      final directory = await Directory.systemTemp.createTemp('axichat-key-');
      try {
        final source = File.fromUri(directory.uri.resolve('backup.asc'));
        await write(source);
        final saved = await destination.write(source);
        await verify(File(saved.location));
      } finally {
        await directory.delete(recursive: true);
      }
      return;
    }
    await writeStagedExport(
      path,
      platform: defaultTargetPlatform,
      confirmOverwrite: confirmOverwrite,
      write: write,
    );
  }

  void disable(String normalizedAddress) {
    emit(EmailEncryptionDisableReady(normalizedAddress));
  }

  EmailEncryptionFailureReason _failureReasonFor(
    EmailEncryptionKeyException error,
  ) => switch (error) {
    EmailEncryptionNoActiveAccountException() =>
      EmailEncryptionFailureReason.noActiveAccount,
    EmailEncryptionUnsupportedKeyFormatException() =>
      EmailEncryptionFailureReason.unsupportedKeyFormat,
    EmailEncryptionNoPrivateKeyFoundException() =>
      EmailEncryptionFailureReason.noPrivateKeyFound,
    EmailEncryptionAmbiguousKeyArchiveException() =>
      EmailEncryptionFailureReason.ambiguousKeyArchive,
    EmailEncryptionExportFailedException() =>
      EmailEncryptionFailureReason.exportFailed,
    EmailEncryptionUnlockFailedException() ||
    EmailEncryptionImportFailedException() =>
      EmailEncryptionFailureReason.importFailed,
  };
}
