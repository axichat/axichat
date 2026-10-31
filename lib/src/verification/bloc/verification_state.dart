// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'verification_cubit.dart';

@freezed
abstract class VerificationState with _$VerificationState {
  const VerificationState._();
  const factory VerificationState({
    LegacyOmemoDevices? devices,
    LegacyOmemoFailure? error,
    ({int revision, LegacyOmemoFailure? failure})? repairResult,
    @Default(VerificationAction.none) VerificationAction action,
    LegacyOmemoDeviceAddress? pendingDevice,
  }) = _VerificationState;

  bool get busy => action != VerificationAction.none;
  bool get hasNoPublishedPeerDevices =>
      devices?.peerDeviceList?.deviceIds.isEmpty == true;
  List<LegacyOmemoDevice> get ownDevices =>
      devices?.ownDevices
          .where((device) => device.active)
          .toList(growable: false) ??
      const [];
  List<LegacyOmemoDevice> get peerDevices =>
      devices?.peerDevices
          .where((device) => device.active)
          .toList(growable: false) ??
      const [];
  List<LegacyOmemoDevice> get inactiveDevices => [
    ...?devices?.ownDevices.where((device) => !device.active),
    ...?devices?.peerDevices.where((device) => !device.active),
  ];
}
