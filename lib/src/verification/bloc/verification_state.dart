// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'verification_cubit.dart';

@freezed
abstract class VerificationState with _$VerificationState {
  const factory VerificationState({
    @Default([]) List<OmemoFingerprint> fingerprints,
    @Default([]) List<OmemoFingerprint> myFingerprints,
    OmemoFingerprint? currentFingerprint,
    LegacyOmemoFailure? error,
    @Default(false) bool loading,
  }) = _VerificationState;
}
