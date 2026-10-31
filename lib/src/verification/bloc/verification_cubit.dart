// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'verification_cubit.freezed.dart';
part 'verification_state.dart';

enum VerificationAction { none, refresh, trust, label, repair }

class VerificationCubit extends Cubit<VerificationState> {
  VerificationCubit({required this.chatId, required OmemoService omemoService})
    : _omemoService = omemoService,
      super(const VerificationState()) {
    _subscription = _omemoService
        .encryptionDevicesStream(chatId)
        .listen(
          (devices) => emit(state.copyWith(devices: devices)),
          onError: (Object error, StackTrace stack) {
            if (error is! LegacyOmemoException) {
              Error.throwWithStackTrace(error, stack);
            }
            emit(state.copyWith(error: error.failure));
          },
        );
    unawaited(refresh());
  }

  final String chatId;
  final OmemoService _omemoService;
  late final StreamSubscription<LegacyOmemoDevices> _subscription;
  Future<void>? _operation;

  Future<void> refresh() => _perform(
    VerificationAction.refresh,
    null,
    () => _omemoService.refreshEncryptionDevices(chatId),
  );

  Future<void> setDeviceTrust(
    LegacyOmemoTrust device,
    LegacyOmemoTrustLevel level,
  ) => _perform(
    VerificationAction.trust,
    device.address,
    () => _omemoService.updateEncryptionTrust(
      chatId: chatId,
      device: device,
      level: level,
    ),
  );

  Future<void> labelFingerprint(LegacyOmemoTrust device, String label) =>
      _perform(
        VerificationAction.label,
        device.address,
        () => _omemoService.updateEncryptionDeviceLabel(
          chatId: chatId,
          device: device,
          label: label,
        ),
      );

  Future<void> repair(LegacyOmemoTrust device) => _perform(
    VerificationAction.repair,
    device.address,
    () => _omemoService.repairEncryptionDevice(chatId: chatId, device: device),
  );

  Future<void> _perform(
    VerificationAction action,
    LegacyOmemoDeviceAddress? address,
    Future<void> Function() operation,
  ) async {
    final pending = _operation;
    if (pending != null) return pending;
    final work = _runAction(action, address, operation);
    _operation = work;
    try {
      await work;
    } finally {
      if (identical(_operation, work)) _operation = null;
    }
  }

  Future<void> _runAction(
    VerificationAction action,
    LegacyOmemoDeviceAddress? address,
    Future<void> Function() operation,
  ) async {
    emit(
      state.copyWith(
        action: action,
        pendingDevice: address,
        error: action == VerificationAction.repair ? state.error : null,
      ),
    );
    LegacyOmemoFailure? repairFailure;
    try {
      await operation();
    } on LegacyOmemoException catch (error) {
      if (action == VerificationAction.repair) {
        repairFailure = error.failure;
      } else {
        emit(state.copyWith(error: error.failure));
      }
    } finally {
      emit(
        state.copyWith(action: VerificationAction.none, pendingDevice: null),
      );
    }
    if (action == VerificationAction.repair) {
      emit(
        state.copyWith(
          repairResult: (
            revision: (state.repairResult?.revision ?? 0) + 1,
            failure: repairFailure,
          ),
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await _operation;
    await super.close();
  }
}

extension VerificationTrustLabel on LegacyOmemoTrustLevel {
  String label(AppLocalizations l10n) => switch (this) {
    LegacyOmemoTrustLevel.undecided => l10n.verificationNeedsReview,
    LegacyOmemoTrustLevel.trusted => l10n.verificationAllowed,
    LegacyOmemoTrustLevel.verified => l10n.verificationTrustVerified,
    LegacyOmemoTrustLevel.untrusted => l10n.verificationBlocked,
    LegacyOmemoTrustLevel.compromised => l10n.verificationCompromised,
  };
}

extension VerificationFailureLabel on LegacyOmemoFailure {
  String label(AppLocalizations l10n) => switch (this) {
    LegacyOmemoFailure.staleFingerprint => l10n.verificationFingerprintChanged,
    LegacyOmemoFailure.recipientKeyUnavailable ||
    LegacyOmemoFailure.invalidBundle =>
      l10n.messageErrorOmemoRecipientKeyUnavailable,
    LegacyOmemoFailure.untrustedDevice => l10n.messageErrorOmemoUntrustedDevice,
    LegacyOmemoFailure.compromisedDevice =>
      l10n.messageErrorOmemoCompromisedDevice,
    _ => l10n.verificationFailed,
  };
}
